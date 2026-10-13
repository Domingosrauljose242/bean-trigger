<#
  aplicar_armas.ps1
  Aplica o sistema de multi-armas ao projeto Bean Trigger:
    - cria/atualiza scripts, cenas e recursos (UTF-8 sem BOM, como o Godot exige)
    - faz backup dos ficheiros que vai substituir (numa pasta FORA do projeto)
    - instancia o WeaponHUD no main.tscn (opcional, com backup)

  Uso (na raiz do projeto, com o Godot FECHADO):
    powershell -ExecutionPolicy Bypass -File .\aplicar_armas.ps1

  Parametros:
    -ProjectPath   pasta do projeto (por defeito, a pasta atual)
    -SkipMainScene nao mexe no main.tscn
    -Force         continua mesmo com o Godot aberto
#>
param(
    [string]$ProjectPath = (Get-Location).Path,
    [switch]$SkipMainScene,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Utf8NoBom([string]$Path, [string]$Content) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Content, $utf8NoBom)
}

# --- Verificacoes ---
$ProjectPath = (Resolve-Path $ProjectPath).Path
if (-not (Test-Path (Join-Path $ProjectPath 'project.godot'))) {
    throw "project.godot nao encontrado em '$ProjectPath'. Corre o script na raiz do projeto ou usa -ProjectPath."
}

$godot = Get-Process | Where-Object { $_.ProcessName -like 'Godot*' }
if ($godot -and -not $Force) {
    throw "O Godot esta aberto. Fecha-o (ele pode sobrescrever as alteracoes) ou usa -Force."
}

# --- Backup fora do projeto (o Godot nao deve importar copias dos .gd/.tscn) ---
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$projectName = Split-Path -Leaf $ProjectPath
$backupRoot = Join-Path (Split-Path -Parent $ProjectPath) ("{0}_backup_armas_{1}" -f $projectName, $stamp)
$backedUp = 0

function Backup-File([string]$RelPath) {
    $src = Join-Path $ProjectPath $RelPath
    if (Test-Path $src) {
        $dst = Join-Path $backupRoot $RelPath
        $dstDir = Split-Path -Parent $dst
        if (-not (Test-Path $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
        Copy-Item $src $dst -Force
        $script:backedUp++
    }
}

# --- Conteudo dos ficheiros ---
$files = [ordered]@{
    'scripts/weapons/weapon_data.gd' = @'
class_name WeaponData
extends Resource

@export var display_name: String = "Arma"
# Municao total da arma. Valor negativo = ilimitada (so a pistola padrao).
@export var max_ammo: int = -1
@export var fire_cooldown: float = 0.3
@export var damage: int = 1
@export var bullet_speed: float = 20.0
# Inimigos extras que a bala atravessa antes de desaparecer.
@export var pierces: int = 0


func is_unlimited() -> bool:
	return max_ammo < 0
'@
    'scripts/weapons/weapon_pickup.gd' = @'
extends Area3D

# Arma que este item entrega. Escolher o .tres no Inspector.
@export var weapon: WeaponData


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if weapon and body.is_in_group("player"):
		body.add_weapon(weapon)
		queue_free()
'@
    'scenes/weapons/weapon_pickup.tscn' = @'
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/weapons/weapon_pickup.gd" id="1_wp"]

[sub_resource type="BoxShape3D" id="BoxShape3D_wp"]
size = Vector3(1.2, 1.2, 2)

[sub_resource type="BoxMesh" id="BoxMesh_wp"]
size = Vector3(0.5, 0.5, 0.5)

[sub_resource type="StandardMaterial3D" id="StandardMaterial3D_wp"]
albedo_color = Color(1, 0.85, 0.2, 1)

[node name="WeaponPickup" type="Area3D"]
script = ExtResource("1_wp")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
shape = SubResource("BoxShape3D_wp")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
mesh = SubResource("BoxMesh_wp")
surface_material_override/0 = SubResource("StandardMaterial3D_wp")
'@
    'resources/weapons/pistol.tres' = @'
[gd_resource type="Resource" script_class="WeaponData" load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/weapons/weapon_data.gd" id="1_wd"]

[resource]
script = ExtResource("1_wd")
display_name = "Pistola"
max_ammo = -1
fire_cooldown = 0.35
damage = 1
bullet_speed = 20.0
pierces = 0
'@
    'resources/weapons/metralhadora.tres' = @'
[gd_resource type="Resource" script_class="WeaponData" load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/weapons/weapon_data.gd" id="1_wd"]

[resource]
script = ExtResource("1_wd")
display_name = "Metralhadora"
max_ammo = 60
fire_cooldown = 0.09
damage = 1
bullet_speed = 24.0
pierces = 0
'@
    'resources/weapons/magnum.tres' = @'
[gd_resource type="Resource" script_class="WeaponData" load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/weapons/weapon_data.gd" id="1_wd"]

[resource]
script = ExtResource("1_wd")
display_name = "Magnum"
max_ammo = 12
fire_cooldown = 0.55
damage = 3
bullet_speed = 30.0
pierces = 1
'@
    'scripts/bullet/bullet.gd' = @'
extends Area3D

@export var bullet_speed: float = 20.0
@export var damage: int = 1
# Ricochetes em paredes/chao.
@export var max_bounces: int = 0
# Inimigos extras que a bala atravessa depois do primeiro (tiro em cadeia).
@export var max_pierces: int = 0

var direction: Vector3 = Vector3.RIGHT
var lifetime: float = 3.0
var bounces_left: int
var pierces_left: int

@onready var ray: RayCast3D = $RayCast3D

func _ready() -> void:
	# Os valores sao definidos pelo player (arma atual) ANTES do add_child,
	# por isso aqui ja estao corretos.
	bounces_left = max_bounces
	pierces_left = max_pierces
	body_entered.connect(_on_body_entered)
	ray.target_position = Vector3.ZERO


func set_initial_direction(dir: float) -> void:
	direction = Vector3(dir, 0, 0)


func _physics_process(delta: float) -> void:
	var motion: Vector3 = direction * bullet_speed * delta

	ray.target_position = direction.normalized() * (bullet_speed * delta + 0.15)
	ray.force_raycast_update()

	if ray.is_colliding():
		var collider = ray.get_collider()
		if collider and not collider.is_in_group("enemy") and not collider.is_in_group("player"):
			if bounces_left > 0:
				var normal: Vector3 = ray.get_collision_normal()
				direction = direction.bounce(normal).normalized()
				bounces_left -= 1
				# Recalcula o movimento com a nova direcao para nao entrar na parede.
				motion = direction * bullet_speed * delta
			else:
				queue_free()
				return

	position += motion

	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemy"):
		body.take_damage(damage)
		# Ricochetes (paredes) e acertos (inimigos) agora tem contadores separados.
		if pierces_left > 0:
			pierces_left -= 1
		else:
			queue_free()
'@
    'scripts/player/player.gd' = @'
extends CharacterBody3D

signal health_changed(current: int, max: int)
signal special_changed(current: int, max: int)
# ammo = -1 significa ilimitada (pistola padrao).
signal weapon_changed(weapon_name: String, ammo: int, max_ammo: int)
signal died

@export var speed: float = 6.0
@export var jump_velocity: float = 8.0
@export var max_jumps: int = 2
@export var gravity: float = 20.0
@export var locked_z: float = 0.0
@export var max_health: int = 5

@export_group("Armas")
# Se ficar vazio, carrega res://resources/weapons/pistol.tres.
@export var default_weapon: WeaponData
# So para testes: armas que o player ja comeca a ter, com municao cheia.
@export var starting_extra_weapons: Array[WeaponData] = []

@export_group("Especial (Bullet Time)")
@export var bullet_time_scale: float = 0.3
@export var bullet_time_transition_speed: float = 6.0
@export var special_max: int = 100
@export var special_cost: int = 50
# Provisorio: recarga com o tempo. Depois trocar por add_special() ao matar inimigos.
@export var special_regen_per_second: float = 4.0
@export var special_bounces: int = 2
@export var special_pierces: int = 2

@onready var muzzle: Marker3D = $Muzzle
@onready var model: Node3D = $Model

var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")

# Entradas vindas do touch_controls.gd
var touch_direction: float = 0.0
var jump_pressed: bool = false
var touch_fire_held: bool = false
var touch_special_held: bool = false
var next_weapon_requested: bool = false

var facing_right: bool = true
var current_health: int
var is_dead: bool = false

var jumps_done: int = 0
var fire_timer: float = 0.0

# Arsenal: o indice 0 e sempre a pistola padrao (ilimitada, nunca sai).
var arsenal: Array[WeaponData] = []
var ammo: Dictionary = {}
var current_index: int = 0

var special_current: float = 0.0
var special_active: bool = false
var special_fire_requested: bool = false
var special_input_prev: bool = false
var last_emitted_special: int = -1

var current_time_scale: float = 1.0


func _ready() -> void:
	add_to_group("player")
	_ensure_actions()

	if default_weapon == null:
		default_weapon = load("res://resources/weapons/pistol.tres")
	arsenal.append(default_weapon)
	for extra in starting_extra_weapons:
		add_weapon(extra, false)

	current_health = max_health
	special_current = float(special_max)
	emit_hud_state()


func _ensure_actions() -> void:
	# Acoes registradas por codigo para nao depender de editar o project.godot.
	if not InputMap.has_action("special"):
		InputMap.add_action("special")
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("special", mouse)
		var key_q := InputEventKey.new()
		key_q.physical_keycode = KEY_Q
		InputMap.action_add_event("special", key_q)
	if not InputMap.has_action("next_weapon"):
		InputMap.add_action("next_weapon")
		var key_e := InputEventKey.new()
		key_e.physical_keycode = KEY_E
		InputMap.action_add_event("next_weapon", key_e)


func emit_hud_state() -> void:
	# A HUD chama isto ao conectar, porque os sinais iniciais saem antes dela existir.
	health_changed.emit(current_health, max_health)
	last_emitted_special = int(special_current)
	special_changed.emit(last_emitted_special, special_max)
	_emit_weapon()


func _process(delta: float) -> void:
	# O especial segue a logica "segurar para ativar bullet time, soltar para disparar".
	# So ativa na transicao de nao-pressionado para pressionado (evita ativar sozinho
	# se a barra encher enquanto o botao ja esta segurado).
	var special_input: bool = Input.is_action_pressed("special") or touch_special_held
	var just_pressed: bool = special_input and not special_input_prev
	special_input_prev = special_input

	if is_dead:
		special_active = false
	elif just_pressed and special_current >= special_cost:
		special_active = true
	elif not special_input and special_active:
		special_active = false
		special_fire_requested = true

	if not special_active:
		special_current = min(special_current + special_regen_per_second * delta, float(special_max))
	_emit_special_if_changed()

	var target_scale: float = bullet_time_scale if special_active else 1.0
	current_time_scale = lerp(current_time_scale, target_scale, bullet_time_transition_speed * delta)
	Engine.time_scale = current_time_scale

	# physics_ticks_per_second compensado para a fisica nao parecer "travada" no slow motion.
	Engine.physics_ticks_per_second = int(60.0 / max(current_time_scale, 0.05)) if current_time_scale < 1.0 else 60


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	var keyboard_direction: float = Input.get_axis("move_left", "move_right")
	var move_direction: float = clamp(keyboard_direction + touch_direction, -1.0, 1.0)

	if not is_on_floor():
		velocity.y -= gravity * delta

	# Salto duplo: no chao zera o contador. Cair de uma borda sem pular
	# gasta o primeiro salto (so sobra o salto extra no ar).
	if is_on_floor():
		jumps_done = 0
	elif jumps_done == 0:
		jumps_done = 1

	var wants_jump: bool = jump_pressed or Input.is_action_just_pressed("jump")
	jump_pressed = false
	if wants_jump and jumps_done < max_jumps:
		velocity.y = jump_velocity
		jumps_done += 1

	# Trocar de arma (tecla E ou botao touch).
	if next_weapon_requested or Input.is_action_just_pressed("next_weapon"):
		next_weapon()
	next_weapon_requested = false

	# Tiro da arma atual: segurar dispara em rajada. Fica bloqueado durante o especial.
	fire_timer -= delta
	var wants_fire: bool = Input.is_action_pressed("shoot") or touch_fire_held
	if wants_fire and not special_active and fire_timer <= 0.0:
		fire_timer = current_weapon().fire_cooldown
		_fire_current_weapon()

	# Especial: dispara ao soltar o botao, gasta a barra (nao gasta municao).
	if special_fire_requested:
		special_fire_requested = false
		special_current -= special_cost
		_emit_special_if_changed()
		_spawn_bullet(current_weapon(), special_bounces, special_pierces)

	velocity.x = move_direction * speed
	velocity.z = (locked_z - position.z) * 10.0

	if move_direction > 0:
		facing_right = true
		model.rotation.y = PI / 2
	elif move_direction < 0:
		facing_right = false
		model.rotation.y = -PI / 2

	move_and_slide()


# ---------- Armas ----------

func current_weapon() -> WeaponData:
	return arsenal[current_index]


func add_weapon(weapon: WeaponData, equip: bool = true) -> void:
	# Chamado pelos pickups. Pegar uma arma que ja tens reabastece a municao.
	if weapon == null or weapon.is_unlimited():
		return
	if not arsenal.has(weapon):
		arsenal.append(weapon)
	ammo[weapon] = weapon.max_ammo
	if equip:
		current_index = arsenal.find(weapon)
	_emit_weapon()


func next_weapon() -> void:
	if arsenal.size() <= 1:
		return
	current_index = (current_index + 1) % arsenal.size()
	_emit_weapon()


func request_next_weapon() -> void:
	next_weapon_requested = true


func _fire_current_weapon() -> void:
	var weapon: WeaponData = current_weapon()
	_spawn_bullet(weapon, 0, weapon.pierces)

	if weapon.is_unlimited():
		return
	ammo[weapon] -= 1
	if ammo[weapon] <= 0:
		_remove_weapon(weapon)
	else:
		_emit_weapon()


func _remove_weapon(weapon: WeaponData) -> void:
	# Municao acabou: a arma sai do arsenal e volta a pistola padrao.
	arsenal.erase(weapon)
	ammo.erase(weapon)
	current_index = 0
	_emit_weapon()


func _spawn_bullet(weapon: WeaponData, bounces: int, pierces: int) -> void:
	var bullet = bullet_scene.instantiate()
	# Configurar ANTES do add_child: o _ready da bala le estes valores.
	bullet.bullet_speed = weapon.bullet_speed
	bullet.damage = weapon.damage
	bullet.max_bounces = bounces
	bullet.max_pierces = pierces
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position
	bullet.set_initial_direction(1.0 if facing_right else -1.0)


func _emit_weapon() -> void:
	var weapon: WeaponData = current_weapon()
	var current_ammo: int = -1 if weapon.is_unlimited() else int(ammo[weapon])
	weapon_changed.emit(weapon.display_name, current_ammo, weapon.max_ammo)


# ---------- Vida e especial ----------

func take_damage(amount: int) -> void:
	if is_dead:
		return
	current_health -= amount
	health_changed.emit(current_health, max_health)
	if current_health <= 0:
		is_dead = true
		died.emit()


func add_special(amount: int) -> void:
	# Para o futuro: chamar ao matar inimigos ou fazer combos.
	special_current = min(special_current + amount, float(special_max))
	_emit_special_if_changed()


func _emit_special_if_changed() -> void:
	var value: int = int(special_current)
	if value != last_emitted_special:
		last_emitted_special = value
		special_changed.emit(value, special_max)


func set_move_direction(dir: float) -> void:
	touch_direction = dir


func request_jump() -> void:
	jump_pressed = true
'@
    'scripts/ui/touch_controls.gd' = @'
extends CanvasLayer

# Raio base do botao (igual ao CircleShape2D e a metade da textura de 128px).
const BTN_RADIUS: float = 64.0
const MARGIN: float = 48.0
const GAP: float = 24.0

@onready var player: CharacterBody3D = get_node("../Player")
@onready var left_button: TouchScreenButton = $LeftButton
@onready var right_button: TouchScreenButton = $RightButton
@onready var jump_button: TouchScreenButton = $JumpButton
@onready var shoot_button: TouchScreenButton = $ShootButton
@onready var special_button: TouchScreenButton = get_node_or_null("SpecialButton")
@onready var switch_button: TouchScreenButton = get_node_or_null("SwitchButton")

func _ready() -> void:
	left_button.pressed.connect(func(): player.set_move_direction(-1.0))
	left_button.released.connect(_update_move)
	right_button.pressed.connect(func(): player.set_move_direction(1.0))
	right_button.released.connect(_update_move)
	jump_button.pressed.connect(player.request_jump)

	# Tiro: enquanto segurar, o player dispara em rajada com a arma atual.
	shoot_button.pressed.connect(func(): player.touch_fire_held = true)
	shoot_button.released.connect(func(): player.touch_fire_held = false)

	# Especial: segurar ativa bullet time, soltar dispara (se a barra permitir).
	if special_button:
		special_button.pressed.connect(func(): player.touch_special_held = true)
		special_button.released.connect(func(): player.touch_special_held = false)

	# Trocar de arma: um toque passa para a proxima arma do arsenal.
	if switch_button:
		switch_button.pressed.connect(player.request_next_weapon)

	# TouchScreenButton e um Node2D (sem ancoras), entao reposicionamos os botoes
	# pelo tamanho real do ecra: assim ficam nos cantos em qualquer proporcao de telemovel.
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var floor_y: float = screen.y - MARGIN - BTN_RADIUS

	# Canto inferior esquerdo: setas.
	_place(left_button, Vector2(MARGIN + BTN_RADIUS, floor_y))
	_place(right_button, Vector2(MARGIN + BTN_RADIUS * 3.0 + GAP, floor_y))

	# Canto inferior direito: tiro (maior), salto ao lado, especial acima do tiro.
	var shoot_r: float = BTN_RADIUS * shoot_button.scale.x
	var shoot_c := Vector2(screen.x - MARGIN - shoot_r, screen.y - MARGIN - shoot_r)
	var jump_c := Vector2(shoot_c.x - shoot_r - BTN_RADIUS - GAP, floor_y)
	_place(shoot_button, shoot_c)
	_place(jump_button, jump_c)
	if special_button:
		_place(special_button, Vector2(shoot_c.x, shoot_c.y - shoot_r - BTN_RADIUS - GAP))
	# Trocar de arma fica acima do salto.
	if switch_button:
		_place(switch_button, Vector2(jump_c.x, jump_c.y - BTN_RADIUS * 2.0 - GAP))


func _place(button: TouchScreenButton, center: Vector2) -> void:
	# A textura do TouchScreenButton e desenhada a partir do canto superior esquerdo.
	button.position = center - Vector2(BTN_RADIUS, BTN_RADIUS) * button.scale


func _update_move() -> void:
	if left_button.is_pressed():
		player.set_move_direction(-1.0)
	elif right_button.is_pressed():
		player.set_move_direction(1.0)
	else:
		player.set_move_direction(0.0)
'@
    'scenes/ui/touch_controls.tscn' = @'
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/ui/touch_controls.gd" id="1"]

[sub_resource type="CircleShape2D" id="CircleShape2D_btn"]
radius = 64.0

[sub_resource type="Gradient" id="Gradient_btn"]
offsets = PackedFloat32Array(0.85, 1)
colors = PackedColorArray(1, 1, 1, 0.5, 1, 1, 1, 0)

[sub_resource type="GradientTexture2D" id="GradientTexture2D_btn"]
gradient = SubResource("Gradient_btn")
width = 128
height = 128
fill = 1
fill_from = Vector2(0.5, 0.5)
fill_to = Vector2(1, 0.5)

[node name="TouchControls" type="CanvasLayer"]
script = ExtResource("1")

[node name="LeftButton" type="TouchScreenButton" parent="."]
self_modulate = Color(0.8, 0.8, 0.8, 1)
position = Vector2(48, 436)
texture_normal = SubResource("GradientTexture2D_btn")
shape = SubResource("CircleShape2D_btn")

[node name="RightButton" type="TouchScreenButton" parent="."]
self_modulate = Color(0.8, 0.8, 0.8, 1)
position = Vector2(232, 436)
texture_normal = SubResource("GradientTexture2D_btn")
shape = SubResource("CircleShape2D_btn")

[node name="JumpButton" type="TouchScreenButton" parent="."]
self_modulate = Color(0.4, 0.7, 1, 1)
position = Vector2(780, 436)
texture_normal = SubResource("GradientTexture2D_btn")
shape = SubResource("CircleShape2D_btn")

[node name="ShootButton" type="TouchScreenButton" parent="."]
self_modulate = Color(1, 0.35, 0.35, 1)
position = Vector2(930, 420)
scale = Vector2(1.25, 1.25)
texture_normal = SubResource("GradientTexture2D_btn")
shape = SubResource("CircleShape2D_btn")

[node name="SpecialButton" type="TouchScreenButton" parent="."]
self_modulate = Color(1, 0.85, 0.3, 1)
position = Vector2(964, 244)
texture_normal = SubResource("GradientTexture2D_btn")
shape = SubResource("CircleShape2D_btn")

[node name="Label" type="Label" parent="LeftButton"]
offset_right = 128.0
offset_bottom = 128.0
mouse_filter = 2
theme_override_colors/font_outline_color = Color(0, 0, 0, 1)
theme_override_constants/outline_size = 8
theme_override_font_sizes/font_size = 64
text = "<"
horizontal_alignment = 1
vertical_alignment = 1

[node name="Label" type="Label" parent="RightButton"]
offset_right = 128.0
offset_bottom = 128.0
mouse_filter = 2
theme_override_colors/font_outline_color = Color(0, 0, 0, 1)
theme_override_constants/outline_size = 8
theme_override_font_sizes/font_size = 64
text = ">"
horizontal_alignment = 1
vertical_alignment = 1

[node name="Label" type="Label" parent="JumpButton"]
offset_right = 128.0
offset_bottom = 128.0
mouse_filter = 2
theme_override_colors/font_outline_color = Color(0, 0, 0, 1)
theme_override_constants/outline_size = 8
theme_override_font_sizes/font_size = 24
text = "SALTO"
horizontal_alignment = 1
vertical_alignment = 1

[node name="Label" type="Label" parent="ShootButton"]
offset_right = 128.0
offset_bottom = 128.0
mouse_filter = 2
theme_override_colors/font_outline_color = Color(0, 0, 0, 1)
theme_override_constants/outline_size = 8
theme_override_font_sizes/font_size = 28
text = "TIRO"
horizontal_alignment = 1
vertical_alignment = 1

[node name="Label" type="Label" parent="SpecialButton"]
offset_right = 128.0
offset_bottom = 128.0
mouse_filter = 2
theme_override_colors/font_outline_color = Color(0, 0, 0, 1)
theme_override_constants/outline_size = 8
theme_override_font_sizes/font_size = 20
text = "ESPECIAL"
horizontal_alignment = 1
vertical_alignment = 1

[node name="SwitchButton" type="TouchScreenButton" parent="."]
self_modulate = Color(0.5, 0.9, 0.5, 1)
position = Vector2(780, 284)
texture_normal = SubResource("GradientTexture2D_btn")
shape = SubResource("CircleShape2D_btn")

[node name="Label" type="Label" parent="SwitchButton"]
offset_right = 128.0
offset_bottom = 128.0
mouse_filter = 2
theme_override_colors/font_outline_color = Color(0, 0, 0, 1)
theme_override_constants/outline_size = 8
theme_override_font_sizes/font_size = 28
text = "ARMA"
horizontal_alignment = 1
vertical_alignment = 1
'@
    'scripts/ui/weapon_hud.gd' = @'
extends CanvasLayer

@onready var weapon_label: Label = $WeaponLabel
@onready var special_bar: ProgressBar = $SpecialBar


func _ready() -> void:
	# Espera 1 frame: garante que o Player ja esta no grupo, qualquer que seja a ordem na arvore.
	await get_tree().process_frame
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return
	player.weapon_changed.connect(_on_weapon_changed)
	player.special_changed.connect(_on_special_changed)
	player.emit_hud_state()


func _on_weapon_changed(weapon_name: String, ammo: int, max_ammo: int) -> void:
	if ammo < 0:
		weapon_label.text = "%s  INF" % weapon_name
	else:
		weapon_label.text = "%s  %d/%d" % [weapon_name, ammo, max_ammo]


func _on_special_changed(current: int, max_value: int) -> void:
	special_bar.max_value = max_value
	special_bar.value = current
'@
    'scenes/ui/weapon_hud.tscn' = @'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/ui/weapon_hud.gd" id="1_wh"]

[node name="WeaponHUD" type="CanvasLayer"]
script = ExtResource("1_wh")

[node name="WeaponLabel" type="Label" parent="."]
anchors_preset = 1
anchor_left = 1.0
anchor_right = 1.0
offset_left = -320.0
offset_top = 16.0
offset_right = -16.0
offset_bottom = 48.0
grow_horizontal = 0
theme_override_colors/font_outline_color = Color(0, 0, 0, 1)
theme_override_constants/outline_size = 6
theme_override_font_sizes/font_size = 24
text = "Pistola  INF"
horizontal_alignment = 2

[node name="SpecialBar" type="ProgressBar" parent="."]
anchors_preset = 1
anchor_left = 1.0
anchor_right = 1.0
offset_left = -320.0
offset_top = 56.0
offset_right = -16.0
offset_bottom = 76.0
grow_horizontal = 0
show_percentage = false
'@
}

# --- Escrita ---
foreach ($rel in $files.Keys) {
    Backup-File $rel
    $target = Join-Path $ProjectPath $rel
    $content = ($files[$rel] -replace "`r`n", "`n").TrimEnd("`n") + "`n"
    Write-Utf8NoBom $target $content
    Write-Host ("  [ok] {0}" -f $rel) -ForegroundColor Green
}

# --- Instanciar o WeaponHUD no main.tscn ---
if (-not $SkipMainScene) {
    $mainRel = 'scenes/levels/main.tscn'
    $mainPath = Join-Path $ProjectPath $mainRel
    if (-not (Test-Path $mainPath)) {
        Write-Warning "main.tscn nao encontrado; instancia scenes/ui/weapon_hud.tscn manualmente."
    }
    else {
        $text = [System.IO.File]::ReadAllText($mainPath)
        if ($text -match 'weapon_hud\.tscn') {
            Write-Host "  [--] main.tscn ja tem o WeaponHUD." -ForegroundColor Yellow
        }
        elseif ($text -match '(?m)^\[connection') {
            Write-Warning "main.tscn tem sinais ligados ([connection]); nao editei. Instancia weapon_hud.tscn manualmente no editor."
        }
        else {
            Backup-File $mainRel
            $nl = if ($text -match "`r`n") { "`r`n" } else { "`n" }
            $extLine = '[ext_resource type="PackedScene" path="res://scenes/ui/weapon_hud.tscn" id="weapon_hud_1"]'
            $found = [regex]::Matches($text, '(?m)^\[ext_resource[^\r\n]*$')
            if ($found.Count -gt 0) {
                $last = $found[$found.Count - 1]
                $text = $text.Insert($last.Index + $last.Length, $nl + $extLine)
            }
            else {
                $header = [regex]::Match($text, '(?m)^\[gd_scene[^\r\n]*$')
                if (-not $header.Success) { throw "main.tscn com formato inesperado (sem cabecalho gd_scene)." }
                $text = $text.Insert($header.Index + $header.Length, $nl + $nl + $extLine)
            }
            $text = $text.TrimEnd() + $nl + $nl + '[node name="WeaponHUD" parent="." instance=ExtResource("weapon_hud_1")]' + $nl
            Write-Utf8NoBom $mainPath $text
            Write-Host "  [ok] main.tscn (WeaponHUD instanciado)" -ForegroundColor Green
        }
    }
}

Write-Host ""
Write-Host "Concluido: $($files.Count) ficheiros escritos." -ForegroundColor Cyan
if ($backedUp -gt 0) { Write-Host "Backup de $backedUp ficheiro(s) em: $backupRoot" -ForegroundColor Cyan }
Write-Host ""
Write-Host "Proximos passos:"
Write-Host "  1. Abre o Godot e espera a reimportacao terminar."
Write-Host "  2. Para testar: no no Player, preenche 'Starting Extra Weapons' com as .tres de resources/weapons,"
Write-Host "     ou instancia scenes/weapons/weapon_pickup.tscn no nivel e escolhe a arma no campo Weapon."
Write-Host "  3. Teclas: J atira, Q (ou botao direito) especial, E troca de arma."
