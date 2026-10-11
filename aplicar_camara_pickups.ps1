# aplicar_camara_pickups.ps1
# 1) Camera mais proxima: reescreve scripts/player/camera_follow.gd (distancia/altura exportadas)
# 2) Coleta de itens:
#    - scripts/pickups/pickup.gd + scenes/pickups/health_pickup.tscn e ammo_pickup.tscn
#    - player.gd: heal() e add_ammo_fraction()
#    - enemy.gd : drop opcional de itens ao morrer
# Rodar na raiz do projeto, Godot FECHADO (ou -Force). Faz backup ao lado do projeto.
param([switch]$Force)

$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
if (-not (Test-Path "$root\project.godot")) { throw "Rode este script na raiz do projeto." }
if ((Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue) -and -not $Force) { throw "Feche o Godot antes (ou use -Force)." }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$backup = Join-Path (Split-Path $root -Parent) "bean-trigger_backup_pickups_$stamp"
New-Item -ItemType Directory -Path $backup | Out-Null
foreach ($f in 'scripts\player\camera_follow.gd', 'scripts\player\player.gd', 'scripts\enemy\enemy.gd') {
	if (Test-Path "$root\$f") { Copy-Item "$root\$f" "$backup\$(Split-Path $f -Leaf)" }
}
Write-Host "Backup em: $backup"

$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Norm($p) { ([System.IO.File]::ReadAllText($p)) -replace "`r`n", "`n" }
function Write-Lf($p, $t) { [System.IO.File]::WriteAllText($p, ($t -replace "`r`n", "`n"), $utf8) }
function Apply-Patch($label, $path, $old, $new, $marker) {
	$src = Read-Norm $path
	if ($src.Contains($marker)) { Write-Host "[$label] ja aplicado."; return }
	if (-not $src.Contains($old)) { Write-Warning "[$label] trecho esperado nao encontrado. NAO aplicado."; return }
	Write-Lf $path $src.Replace($old, $new)
	Write-Host "[$label] ok"
}

# ---------- 1) camera ----------
$cam = @'
extends Node3D
# Camera lateral que segue o player. Funciona no CameraRig (Camera3D ou Node3D com camera filha).
# Para ajustar o zoom: mude camera_distance (menor = mais perto, personagens maiores).

@export var target: Node3D
@export var camera_height: float = 1.8
@export var camera_distance: float = 7.0
@export var follow_speed: float = 6.0


func _ready() -> void:
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node3D
	if target:
		global_position = _desired_position()


func _desired_position() -> Vector3:
	var p := target.global_position
	return Vector3(p.x, p.y + camera_height, p.z + camera_distance)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	# delta real: o bullet time (Engine.time_scale) nao deve deixar a camera pesada.
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	var t: float = 1.0 - exp(-follow_speed * real_delta)
	global_position = global_position.lerp(_desired_position(), t)
'@
Write-Lf "$root\scripts\player\camera_follow.gd" $cam
Write-Host "[camera_follow.gd] escrito (distancia 7, antes 10)"

# ---------- 2) pickups ----------
New-Item -ItemType Directory -Force -Path "$root\scripts\pickups" | Out-Null
New-Item -ItemType Directory -Force -Path "$root\scenes\pickups" | Out-Null

$pickup = @'
extends Area3D
# Item coletavel de vida ou municao. (Armas continuam no weapon_pickup.)
# So e consumido se o player realmente aproveitar: vida cheia ou sem arma
# com municao limitada deixa o item no chao para depois.

enum Kind { HEALTH, AMMO }

@export var kind: Kind = Kind.HEALTH
# HEALTH: pontos de vida curados. AMMO: fracao (0 a 1) da municao maxima de cada arma limitada.
@export var amount: float = 2.0
@export var bob_height: float = 0.15
@export var spin_speed: float = 2.0
# 0 = nunca some
@export var lifetime: float = 0.0

var base_y: float = 0.0
var time: float = 0.0


func _ready() -> void:
	base_y = position.y


func _process(delta: float) -> void:
	time += delta
	position.y = base_y + sin(time * 3.0) * bob_height
	rotation.y += spin_speed * delta
	if lifetime > 0.0:
		lifetime -= delta
		if lifetime <= 0.0:
			queue_free()


func _physics_process(_delta: float) -> void:
	# Checa quem esta dentro todo frame (e nao so na entrada), para o item poder ser
	# coletado depois, quando o player passar a precisar dele.
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and _collect(body):
			queue_free()
			return


func _collect(player: Node) -> bool:
	match kind:
		Kind.HEALTH:
			return player.has_method("heal") and player.heal(int(amount))
		Kind.AMMO:
			return player.has_method("add_ammo_fraction") and player.add_ammo_fraction(amount)
	return false
'@
Write-Lf "$root\scripts\pickups\pickup.gd" $pickup

$health = @'
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/pickups/pickup.gd" id="1_pick"]

[sub_resource type="SphereShape3D" id="Shape_1"]
radius = 0.6

[sub_resource type="StandardMaterial3D" id="Mat_1"]
albedo_color = Color(0.9, 0.1, 0.15, 1)
emission_enabled = true
emission = Color(0.9, 0.1, 0.15, 1)
emission_energy_multiplier = 0.6

[sub_resource type="SphereMesh" id="Mesh_1"]
material = SubResource("Mat_1")
radius = 0.3
height = 0.6

[node name="HealthPickup" type="Area3D"]
script = ExtResource("1_pick")
kind = 0
amount = 2.0

[node name="Mesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Mesh_1")

[node name="Shape" type="CollisionShape3D" parent="."]
shape = SubResource("Shape_1")
'@
Write-Lf "$root\scenes\pickups\health_pickup.tscn" $health

$ammo = @'
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/pickups/pickup.gd" id="1_pick"]

[sub_resource type="SphereShape3D" id="Shape_1"]
radius = 0.6

[sub_resource type="StandardMaterial3D" id="Mat_1"]
albedo_color = Color(1, 0.55, 0.05, 1)
emission_enabled = true
emission = Color(1, 0.55, 0.05, 1)
emission_energy_multiplier = 0.6

[sub_resource type="CylinderMesh" id="Mesh_1"]
material = SubResource("Mat_1")
top_radius = 0.2
bottom_radius = 0.2
height = 0.5

[node name="AmmoPickup" type="Area3D"]
script = ExtResource("1_pick")
kind = 1
amount = 0.5

[node name="Mesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Mesh_1")

[node name="Shape" type="CollisionShape3D" parent="."]
shape = SubResource("Shape_1")
'@
Write-Lf "$root\scenes\pickups\ammo_pickup.tscn" $ammo
Write-Host "[pickups] pickup.gd, health_pickup.tscn, ammo_pickup.tscn criados"

# ---------- player.gd: heal e municao ----------
Apply-Patch 'player.gd (coleta)' "$root\scripts\player\player.gd" `
	"func add_special(amount: int) -> void:`n" `
	"func heal(amount: int) -> bool:`n`t# Devolve false se nao curou nada (vida cheia ou morto), para o item nao ser gasto.`n`tif is_dead or current_health >= max_health:`n`t`treturn false`n`tcurrent_health = mini(current_health + amount, max_health)`n`thealth_changed.emit(current_health, max_health)`n`treturn true`n`n`nfunc add_ammo_fraction(fraction: float) -> bool:`n`t# Reabastece cada arma limitada do arsenal (a pistola e ilimitada e nao conta).`n`t# Devolve false se nada mudou.`n`tvar changed: bool = false`n`tfor weapon in arsenal:`n`t`tif weapon.is_unlimited():`n`t`t`tcontinue`n`t`tvar cap: int = weapon.max_ammo`n`t`tvar before: int = ammo[weapon]`n`t`tif before >= cap:`n`t`t`tcontinue`n`t`tammo[weapon] = mini(before + maxi(int(ceil(cap * fraction)), 1), cap)`n`t`tchanged = true`n`tif changed:`n`t`t_emit_weapon()`n`treturn changed`n`n`nfunc add_special(amount: int) -> void:`n" `
	'func heal'

# ---------- enemy.gd: drops ----------
$enemyPath = "$root\scripts\enemy\enemy.gd"

Apply-Patch 'enemy.gd (exports)' $enemyPath `
	"@export var bullet_scene: PackedScene`n" `
	"@export var bullet_scene: PackedScene`n# chance (0 a 1) de largar um item ao morrer; vazio = vida e municao padrao`n@export var drop_chance: float = 0.3`n@export var drop_scenes: Array[PackedScene] = []`n" `
	'@export var drop_chance'

Apply-Patch 'enemy.gd (_ready)' $enemyPath `
	"`t`tbullet_scene = load(`"res://scenes/enemy/enemy_bullet.tscn`")`n" `
	"`t`tbullet_scene = load(`"res://scenes/enemy/enemy_bullet.tscn`")`n`tif drop_scenes.is_empty():`n`t`tfor path in [`"res://scenes/pickups/health_pickup.tscn`", `"res://scenes/pickups/ammo_pickup.tscn`"]:`n`t`t`tif ResourceLoader.exists(path):`n`t`t`t`tdrop_scenes.append(load(path) as PackedScene)`n" `
	'health_pickup.tscn'

Apply-Patch 'enemy.gd (_die)' $enemyPath `
	"`tqueue_free()`n`n`nfunc _update_flash(delta: float) -> void:`n" `
	"`t_drop_loot()`n`tqueue_free()`n`n`nfunc _drop_loot() -> void:`n`tif drop_scenes.is_empty() or randf() > drop_chance:`n`t`treturn`n`tvar scene: PackedScene = drop_scenes[randi() % drop_scenes.size()]`n`tvar loot := scene.instantiate() as Node3D`n`tif loot == null:`n`t`treturn`n`tloot.position = global_position + Vector3(0.0, 0.6, 0.0)`n`t# diferido: a morte acontece dentro de um callback de fisica`n`tget_tree().current_scene.add_child.call_deferred(loot)`n`n`nfunc _update_flash(delta: float) -> void:`n" `
	'func _drop_loot'

Write-Host "Pronto. Abra o Godot e confira o painel Output."
