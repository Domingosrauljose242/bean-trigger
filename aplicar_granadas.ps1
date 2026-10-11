# aplicar_granadas.ps1
# Fatia do core: dano em area + projetil com arco + item especial (granada) para player e inimigos.
#  - scripts/combat/explosion.gd    : Explosion.detonate() (dano em area com "equipa": PLAYER/ENEMY/NEUTRAL)
#  - scripts/weapons/grenade.gd + scenes/weapons/grenade.tscn : granada (RigidBody3D, arco, quica, pavio)
#  - scripts/props/explosive_barrel.gd + scenes/props/barrel.tscn : barril (reage a balas, granadas e outros barris)
#  - scripts/ui/grenade_hud.gd      : botao touch + contador (criado por codigo pelo Player)
#  - scenes/pickups/grenade_pickup.tscn + pickup.gd (Kind.GRENADE)
#  - scenes/enemy/variants/enemy_grenadier.tscn + enemy.gd (lanca granadas)
#  - player.gd, bullet.gd, fx.gd (Fx.explosion)
# Exige os scripts anteriores (incluindo aplicar_game_feel.ps1) ja aplicados.
# Rodar na raiz do projeto, Godot FECHADO (ou -Force).
param([switch]$Force)

$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
if (-not (Test-Path "$root\project.godot")) { throw "Rode este script na raiz do projeto." }
if ((Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue) -and -not $Force) { throw "Feche o Godot antes (ou use -Force)." }
if (-not (Test-Path "$root\scripts\fx\fx.gd")) { throw "scripts/fx/fx.gd nao existe. Rode aplicar_game_feel.ps1 antes." }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$backup = Join-Path (Split-Path $root -Parent) "bean-trigger_backup_granadas_$stamp"
New-Item -ItemType Directory -Path $backup | Out-Null
foreach ($f in 'scripts\player\player.gd', 'scripts\bullet\bullet.gd', 'scripts\enemy\enemy.gd', 'scripts\fx\fx.gd', 'scripts\pickups\pickup.gd') {
	if (Test-Path "$root\$f") { Copy-Item "$root\$f" "$backup\$(Split-Path $f -Leaf)" }
}
Write-Host "Backup em: $backup"

$utf8 = New-Object System.Text.UTF8Encoding($false)
function Norm($t) { $t -replace "`r`n", "`n" }
function Read-Norm($p) { Norm ([System.IO.File]::ReadAllText($p)) }
function Write-Lf($p, $t) { [System.IO.File]::WriteAllText($p, (Norm $t), $utf8) }
function Apply-Patch($label, $path, $old, $new, $marker) {
	if (-not (Test-Path $path)) { Write-Warning "[$label] ficheiro nao existe: $path"; return }
	$src = Read-Norm $path
	if ($src.Contains($marker)) { Write-Host "[$label] ja aplicado."; return }
	$old = Norm $old
	$new = Norm $new
	if (-not $src.Contains($old)) { Write-Warning "[$label] trecho esperado nao encontrado. NAO aplicado."; return }
	Write-Lf $path $src.Replace($old, $new)
	Write-Host "[$label] ok"
}

foreach ($d in 'scripts\combat', 'scripts\props', 'scripts\ui', 'scripts\weapons', 'scenes\weapons', 'scenes\props', 'scenes\pickups', 'scenes\enemy\variants') {
	New-Item -ItemType Directory -Force -Path "$root\$d" | Out-Null
}

# =====================================================================
# explosion.gd
# =====================================================================
$explosion = @'
class_name Explosion
extends RefCounted
# Dano em area generico. Granadas, barris (e no futuro foguetes) usam isto.
# "source" diz de que lado veio a explosao e decide quem leva dano:
#   PLAYER  -> inimigos e barris        (o player nao se fere)
#   ENEMY   -> player e barris          (inimigos nao se ferem)
#   NEUTRAL -> todos (ex: barril)
# O dano cai com a distancia (100% no centro, 50% na borda). Alvos precisam de take_damage(int).

const PLAYER: int = 0
const ENEMY: int = 1
const NEUTRAL: int = 2


static func detonate(tree: SceneTree, pos: Vector3, radius: float, damage: int, source: int) -> void:
	Fx.explosion(tree, pos, radius)
	var groups: Array[String] = ["explosive"]
	if source != ENEMY:
		groups.append("enemy")
	if source != PLAYER:
		groups.append("player")
	var already: Dictionary = {}
	for group in groups:
		for n in tree.get_nodes_in_group(group):
			var body := n as Node3D
			if body == null or already.has(body):
				continue
			var dist: float = Fx.center(body).distance_to(pos)
			if dist > radius:
				continue
			already[body] = true
			var falloff: float = 1.0 - 0.5 * (dist / radius)
			var amount: int = maxi(1, roundi(damage * falloff))
			if body.has_method("take_damage"):
				body.take_damage(amount)
'@
Write-Lf "$root\scripts\combat\explosion.gd" $explosion

# =====================================================================
# grenade.gd + grenade.tscn
# =====================================================================
$grenade = @'
extends RigidBody3D
# Granada: projetil com arco (gravidade + quicar) que explode por pavio ou impacto.
# Quem lanca (player ou inimigo) configura source/thrower ANTES do add_child e
# define linear_velocity DEPOIS.

@export var fuse_time: float = 1.5
@export var blast_radius: float = 3.0
@export var blast_damage: int = 3
# explode ao tocar num alvo (do lado oposto) ou num barril, sem esperar o pavio
@export var impact_detonate: bool = true

var source: int = 0 # Explosion.PLAYER
var thrower: Node = null
var detonated: bool = false


func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	if thrower is PhysicsBody3D:
		add_collision_exception_with(thrower)


func _physics_process(delta: float) -> void:
	fuse_time -= delta
	if fuse_time <= 0.0:
		_detonate()


func _on_body_entered(body: Node) -> void:
	if not impact_detonate:
		return
	var hit_enemy: bool = source == Explosion.PLAYER and body.is_in_group("enemy")
	var hit_player: bool = source == Explosion.ENEMY and body.is_in_group("player")
	if hit_enemy or hit_player or body.is_in_group("explosive"):
		_detonate()


func _detonate() -> void:
	if detonated:
		return
	detonated = true
	Explosion.detonate(get_tree(), global_position, blast_radius, blast_damage, source)
	queue_free()
'@
Write-Lf "$root\scripts\weapons\grenade.gd" $grenade

$grenadeScene = @'
[gd_scene load_steps=6 format=3]

[ext_resource type="Script" path="res://scripts/weapons/grenade.gd" id="1_gren"]

[sub_resource type="PhysicsMaterial" id="Phys_1"]
friction = 0.9
bounce = 0.45

[sub_resource type="SphereShape3D" id="Shape_1"]
radius = 0.18

[sub_resource type="StandardMaterial3D" id="Mat_1"]
albedo_color = Color(0.12, 0.2, 0.1, 1)
emission_enabled = true
emission = Color(1, 0.3, 0.1, 1)
emission_energy_multiplier = 0.4

[sub_resource type="SphereMesh" id="Mesh_1"]
material = SubResource("Mat_1")
radius = 0.18
height = 0.36

[node name="Grenade" type="RigidBody3D"]
physics_material_override = SubResource("Phys_1")
axis_lock_linear_z = true
axis_lock_angular_x = true
axis_lock_angular_y = true
continuous_cd = true
contact_monitor = true
max_contacts_reported = 4
linear_damp = 0.1
angular_damp = 2.0
script = ExtResource("1_gren")

[node name="Mesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Mesh_1")

[node name="Shape" type="CollisionShape3D" parent="."]
shape = SubResource("Shape_1")
'@
Write-Lf "$root\scenes\weapons\grenade.tscn" $grenadeScene

# =====================================================================
# barril explosivo
# =====================================================================
$barrel = @'
extends StaticBody3D
# Barril explosivo: explode quando leva dano (bala, granada ou outra explosao).
# O pequeno atraso (chain_delay) faz as reacoes em cadeia serem visiveis.

@export var health: int = 1
@export var blast_radius: float = 3.5
@export var blast_damage: int = 4
@export var chain_delay: float = 0.12

var triggered: bool = false


func _ready() -> void:
	add_to_group("explosive")


func take_damage(amount: int) -> void:
	if triggered:
		return
	health -= amount
	if health <= 0:
		triggered = true
		get_tree().create_timer(chain_delay).timeout.connect(_explode)


func _explode() -> void:
	Explosion.detonate(get_tree(), global_position, blast_radius, blast_damage, Explosion.NEUTRAL)
	queue_free()
'@
Write-Lf "$root\scripts\props\explosive_barrel.gd" $barrel

$barrelScene = @'
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/props/explosive_barrel.gd" id="1_barrel"]

[sub_resource type="CylinderShape3D" id="Shape_1"]
height = 1.0
radius = 0.4

[sub_resource type="StandardMaterial3D" id="Mat_1"]
albedo_color = Color(0.7, 0.12, 0.08, 1)

[sub_resource type="CylinderMesh" id="Mesh_1"]
material = SubResource("Mat_1")
top_radius = 0.4
bottom_radius = 0.4
height = 1.0

[node name="Barrel" type="StaticBody3D"]
script = ExtResource("1_barrel")

[node name="Mesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Mesh_1")

[node name="Shape" type="CollisionShape3D" parent="."]
shape = SubResource("Shape_1")
'@
Write-Lf "$root\scenes\props\barrel.tscn" $barrelScene

# =====================================================================
# HUD da granada (criada por codigo pelo Player)
# =====================================================================
$ghud = @'
extends CanvasLayer
# Botao touch + contador de granadas. O Player adiciona este no no _ready, assim nao
# e preciso mexer em touch_controls nem em main.tscn. Posicao: metade direita do ecra,
# a meia altura (ajuste "anchor" no codigo se colidir com outros botoes).

@export var radius: float = 45.0
# posicao do centro do botao como fracao do ecra (x, y)
@export var anchor: Vector2 = Vector2(0.93, 0.50)

var player: Node
var button: TouchScreenButton
var label: Label


func _ready() -> void:
	layer = 10
	player = get_parent()

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.93, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128

	button = TouchScreenButton.new()
	button.texture_normal = tex
	button.self_modulate = Color(0.3, 0.55, 0.25, 0.85)
	var shape := CircleShape2D.new()
	shape.radius = 64.0
	button.shape = shape
	button.scale = Vector2.ONE * (radius * 2.0 / 128.0)
	button.pressed.connect(_on_pressed)
	add_child(button)

	label = Label.new()
	label.size = Vector2(128, 128)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(label)

	get_viewport().size_changed.connect(_layout)
	_layout()

	if player.has_signal("grenades_changed"):
		player.grenades_changed.connect(_on_changed)
		_on_changed(player.grenade_count, player.max_grenades)


func _layout() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	button.position = Vector2(size.x * anchor.x, size.y * anchor.y) - Vector2(radius, radius)


func _on_pressed() -> void:
	if player and player.has_method("request_grenade"):
		player.request_grenade()


func _on_changed(count: int, _max_count: int) -> void:
	label.text = "GRANADA\nx%d" % count
	var c: Color = button.self_modulate
	c.a = 0.85 if count > 0 else 0.3
	button.self_modulate = c
'@
Write-Lf "$root\scripts\ui\grenade_hud.gd" $ghud

# =====================================================================
# pickup de granada
# =====================================================================
$gpick = @'
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/pickups/pickup.gd" id="1_pick"]

[sub_resource type="SphereShape3D" id="Shape_1"]
radius = 0.6

[sub_resource type="StandardMaterial3D" id="Mat_1"]
albedo_color = Color(0.25, 0.7, 0.2, 1)
emission_enabled = true
emission = Color(0.25, 0.7, 0.2, 1)
emission_energy_multiplier = 0.6

[sub_resource type="SphereMesh" id="Mesh_1"]
material = SubResource("Mat_1")
radius = 0.22
height = 0.44

[node name="GrenadePickup" type="Area3D"]
script = ExtResource("1_pick")
kind = 2
amount = 2.0

[node name="Mesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Mesh_1")

[node name="Shape" type="CollisionShape3D" parent="."]
shape = SubResource("Shape_1")
'@
Write-Lf "$root\scenes\pickups\grenade_pickup.tscn" $gpick

# =====================================================================
# variante: granadeiro
# =====================================================================
$grenadier = @'
[gd_scene load_steps=2 format=3]

[ext_resource type="PackedScene" path="res://scenes/enemy/enemy.tscn" id="1_enemy"]

[node name="EnemyGrenadier" instance=ExtResource("1_enemy")]
max_health = 3
move_speed = 1.5
vision_range = 12.0
attack_range = 10.0
preferred_range = 7.0
fire_cooldown = 2.2
grenade_cooldown = 4.0
tint = Color(0.55, 0.3, 0.05, 1)
'@
Write-Lf "$root\scenes\enemy\variants\enemy_grenadier.tscn" $grenadier

Write-Host "Ficheiros novos criados."

# =====================================================================
# fx.gd: som e efeito de explosao
# =====================================================================
$fxPath = "$root\scripts\fx\fx.gd"

Apply-Patch 'fx (som boom)' $fxPath `
	"`t`"pickup`": [0.15, 500.0, 1100.0, 0.00, 0.40],`n" `
	"`t`"pickup`": [0.15, 500.0, 1100.0, 0.00, 0.40],`n`t`"boom`": [0.50, 120.0, 30.0, 0.70, 0.90],`n" `
	'"boom": ['

$fxExplosion = @'
static func explosion(tree: SceneTree, pos: Vector3, radius: float) -> void:
	if tree.current_scene == null:
		return
	burst(tree, pos, Color(1.0, 0.5, 0.1), 28, radius * 1.6, 0.2, 0.7)
	burst(tree, pos, Color(0.25, 0.25, 0.25), 12, radius * 0.9, 0.3, 0.9)
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius * 0.5
	sphere.height = radius
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.7, 0.3)
	sphere.material = mat
	flash.mesh = sphere
	tree.current_scene.add_child(flash)
	flash.global_position = pos
	var tween := flash.create_tween()
	tween.tween_property(flash, "scale", Vector3.ONE * 1.8, 0.12)
	tween.tween_callback(flash.queue_free)
	sfx(tree, "boom", 0.0)
	shake(tree, 0.7)


'@
Apply-Patch 'fx (explosion)' $fxPath `
	"static func _get_sound(kind: String) -> AudioStreamWAV:`n" `
	($fxExplosion + "static func _get_sound(kind: String) -> AudioStreamWAV:`n") `
	'static func explosion'

# =====================================================================
# bullet.gd: barris sao alvos validos
# =====================================================================
$bp = "$root\scripts\bullet\bullet.gd"
Apply-Patch 'bullet (raycast)' $bp `
	"if collider and not collider.is_in_group(`"enemy`") and not collider.is_in_group(`"player`"):" `
	"if collider and not collider.is_in_group(`"enemy`") and not collider.is_in_group(`"player`") and not collider.is_in_group(`"explosive`"):" `
	'collider.is_in_group("explosive")'
Apply-Patch 'bullet (dano)' $bp `
	"`tif body.is_in_group(`"enemy`"):`n`t`tbody.take_damage(damage)`n" `
	"`tif body.is_in_group(`"enemy`") or body.is_in_group(`"explosive`"):`n`t`tbody.take_damage(damage)`n" `
	'body.is_in_group("explosive")'

# =====================================================================
# pickup.gd: Kind.GRENADE
# =====================================================================
$pk = "$root\scripts\pickups\pickup.gd"
Apply-Patch 'pickup (enum)' $pk `
	"enum Kind { HEALTH, AMMO }`n" `
	"enum Kind { HEALTH, AMMO, GRENADE }`n" `
	'GRENADE }'
Apply-Patch 'pickup (collect)' $pk `
	"`t`tKind.AMMO:`n`t`t`treturn player.has_method(`"add_ammo_fraction`") and player.add_ammo_fraction(amount)`n" `
	"`t`tKind.AMMO:`n`t`t`treturn player.has_method(`"add_ammo_fraction`") and player.add_ammo_fraction(amount)`n`t`tKind.GRENADE:`n`t`t`treturn player.has_method(`"add_grenades`") and player.add_grenades(int(amount))`n" `
	'Kind.GRENADE:'

# =====================================================================
# player.gd
# =====================================================================
$pl = "$root\scripts\player\player.gd"

Apply-Patch 'player (signal)' $pl `
	"signal died`n" `
	"signal died`n# Granadas: item especial separado do arsenal (nao usa o circulo da arma).`nsignal grenades_changed(count: int, max_count: int)`n" `
	'signal grenades_changed'

Apply-Patch 'player (exports)' $pl `
	"@export_group(`"Armas`")`n" `
	"@export_group(`"Granadas`")`n@export var grenade_scene: PackedScene`n@export var max_grenades: int = 3`n@export var start_grenades: int = 3`n@export var grenade_cooldown: float = 0.6`n# velocidade do arremesso: horizontal e para cima`n@export var grenade_throw_speed: float = 9.0`n@export var grenade_throw_up: float = 6.0`n`n@export_group(`"Armas`")`n" `
	'grenade_throw_speed'

Apply-Patch 'player (vars)' $pl `
	"var next_weapon_requested: bool = false`n" `
	"var next_weapon_requested: bool = false`nvar grenade_requested: bool = false`nvar grenade_count: int = 0`nvar grenade_cd: float = 0.0`n" `
	'var grenade_count'

Apply-Patch 'player (acao G)' $pl `
	"`tif not InputMap.has_action(`"next_weapon`"):`n" `
	"`tif not InputMap.has_action(`"grenade`"):`n`t`tInputMap.add_action(`"grenade`")`n`t`tvar key_g := InputEventKey.new()`n`t`tkey_g.physical_keycode = KEY_G`n`t`tInputMap.action_add_event(`"grenade`", key_g)`n`tif not InputMap.has_action(`"next_weapon`"):`n" `
	'has_action("grenade")'

Apply-Patch 'player (ready)' $pl `
	"`tcurrent_health = max_health`n" `
	"`tgrenade_count = mini(start_grenades, max_grenades)`n`tif grenade_scene == null:`n`t`tgrenade_scene = load(`"res://scenes/weapons/grenade.tscn`")`n`tadd_child(preload(`"res://scripts/ui/grenade_hud.gd`").new())`n`tcurrent_health = max_health`n" `
	'grenade_hud.gd'

Apply-Patch 'player (chamada)' $pl `
	"`t# Tiro da arma atual: segurar dispara em rajada. Fica bloqueado durante o especial.`n" `
	"`t_handle_grenade(delta)`n`n`t# Tiro da arma atual: segurar dispara em rajada. Fica bloqueado durante o especial.`n" `
	'_handle_grenade(delta)'

$plFuncs = @'
func _handle_grenade(delta: float) -> void:
	grenade_cd -= delta
	var wants: bool = grenade_requested or Input.is_action_just_pressed("grenade")
	grenade_requested = false
	if wants and grenade_count > 0 and grenade_cd <= 0.0:
		grenade_cd = grenade_cooldown
		throw_grenade()


func throw_grenade() -> void:
	if grenade_scene == null:
		return
	var g = grenade_scene.instantiate()
	# Configurar ANTES do add_child: o _ready da granada le estes valores.
	g.source = Explosion.PLAYER
	g.thrower = self
	get_parent().add_child(g)
	g.global_position = muzzle.global_position + Vector3(0.0, 0.3, 0.0)
	var dir: float = 1.0 if facing_right else -1.0
	g.linear_velocity = Vector3(dir * grenade_throw_speed + velocity.x * 0.5, grenade_throw_up, 0.0)
	grenade_count -= 1
	grenades_changed.emit(grenade_count, max_grenades)


func request_grenade() -> void:
	grenade_requested = true


func add_grenades(amount: int) -> bool:
	# Devolve false se ja esta cheio, para o item nao ser gasto.
	if is_dead or grenade_count >= max_grenades:
		return false
	grenade_count = mini(grenade_count + amount, max_grenades)
	grenades_changed.emit(grenade_count, max_grenades)
	return true


'@
Apply-Patch 'player (funcoes)' $pl `
	"func request_next_weapon() -> void:`n" `
	($plFuncs + "func request_next_weapon() -> void:`n") `
	'func throw_grenade'

# =====================================================================
# enemy.gd: granadeiro
# =====================================================================
$ep = "$root\scripts\enemy\enemy.gd"

Apply-Patch 'enemy (exports)' $ep `
	"@export var bullet_scene: PackedScene`n" `
	"@export var bullet_scene: PackedScene`n# granadas: 0 = nao lanca. Lanca quando o player esta entre min e max (m)`n@export var grenade_cooldown: float = 0.0`n@export var grenade_min_range: float = 4.0`n@export var grenade_max_range: float = 10.0`n@export var grenade_scene: PackedScene`n" `
	'@export var grenade_cooldown'

Apply-Patch 'enemy (var)' $ep `
	"var cooldown: float = 0.0`n" `
	"var cooldown: float = 0.0`nvar grenade_timer: float = 0.0`n" `
	'var grenade_timer'

Apply-Patch 'enemy (ready)' $ep `
	"`thealth = max_health`n" `
	"`thealth = max_health`n`tgrenade_timer = grenade_cooldown * 0.5`n`tif grenade_cooldown > 0.0 and grenade_scene == null:`n`t`tgrenade_scene = load(`"res://scenes/weapons/grenade.tscn`")`n" `
	'grenade_timer = grenade_cooldown'

Apply-Patch 'enemy (timer)' $ep `
	"`tcooldown = maxf(cooldown - delta, 0.0)`n" `
	"`tcooldown = maxf(cooldown - delta, 0.0)`n`tgrenade_timer = maxf(grenade_timer - delta, 0.0)`n" `
	'grenade_timer = maxf'

Apply-Patch 'enemy (chamada)' $ep `
	"`tif sees and dist <= attack_range:`n`t`t_handle_fire(delta)`n" `
	"`tif sees and dist <= attack_range:`n`t`t_handle_fire(delta)`n`t_try_throw_grenade(dist, sees)`n" `
	'_try_throw_grenade(dist, sees)'

$enFunc = @'
func _try_throw_grenade(dist: float, sees: bool) -> void:
	if not sees or grenade_cooldown <= 0.0 or grenade_timer > 0.0 or grenade_scene == null:
		return
	if dist < grenade_min_range or dist > grenade_max_range or not is_instance_valid(player):
		return
	grenade_timer = grenade_cooldown
	var g = grenade_scene.instantiate()
	g.source = Explosion.ENEMY
	g.thrower = self
	get_tree().current_scene.add_child(g)
	g.global_position = global_position + Vector3(facing * 0.5, 1.3, 0.0)
	# Arco calculado: tempo de voo t fixo; vx = dx/t; vy = dy/t + g*t/2.
	var target: Vector3 = Fx.center(player)
	var dx: float = target.x - g.global_position.x
	var dy: float = target.y - g.global_position.y
	var t: float = clampf(absf(dx) / 10.0 + 0.5, 0.6, 1.4)
	g.linear_velocity = Vector3(dx / t, dy / t + 0.5 * gravity * t, 0.0)


'@
Apply-Patch 'enemy (funcao)' $ep `
	"func take_damage(amount: int) -> void:`n" `
	($enFunc + "func take_damage(amount: int) -> void:`n") `
	'func _try_throw_grenade'

Write-Host "Pronto. Abra o Godot e confira o painel Output."
