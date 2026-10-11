# =====================================================================
# Adiciona duas mecanicas do Johnny Trigger, mantendo o controle manual:
#
# 1) BULLET TIME: segurar o botao de atirar ativa camera lenta
#    (Engine.time_scale reduzido), soltar volta ao normal. Da a
#    sensacao de "mirar com calma" sem remover o controle do player.
#
# 2) RICOCHETE: a bala do player quebra em superficies (paredes/chao)
#    e pode acertar mais de um inimigo em sequencia, criando o efeito
#    de "tiro em cadeia" caracteristico do Johnny Trigger.
#
# Execute na raiz do projeto, com o Godot FECHADO.
# =====================================================================

$ErrorActionPreference = "Stop"

function Write-NoBom($path, $content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($path, $content, $utf8NoBom)
}

# --- 1) player.gd: adiciona Bullet Time ao segurar o botao de atirar ---
Write-Host "Atualizando scripts/player/player.gd (Bullet Time)..." -ForegroundColor Cyan

$playerScript = @'
extends CharacterBody3D

signal health_changed(current: int, max: int)
signal died

@export var speed: float = 6.0
@export var jump_velocity: float = 8.0
@export var gravity: float = 20.0
@export var locked_z: float = 0.0
@export var max_health: int = 5

@export_group("Bullet Time")
@export var bullet_time_scale: float = 0.3
@export var bullet_time_transition_speed: float = 6.0

@onready var muzzle: Marker3D = $Muzzle
@onready var model: Node3D = $Model

var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")

var touch_direction: float = 0.0
var jump_pressed: bool = false
var shoot_pressed: bool = false
var facing_right: bool = true
var current_health: int
var is_dead: bool = false

var is_aiming: bool = false
var touch_shoot_held: bool = false
var current_time_scale: float = 1.0

func _ready() -> void:
	add_to_group("player")
	current_health = max_health
	health_changed.emit(current_health, max_health)


func _process(delta: float) -> void:
	# Bullet Time funciona em tempo "real" (process), nao fisico,
	# para a transicao ficar suave mesmo com o jogo desacelerado.
	# is_aiming e atualizado aqui (nao no physics_process) para reagir
	# mais rapido tanto ao teclado/mouse quanto ao toque na tela.
	is_aiming = Input.is_action_pressed("shoot") or touch_shoot_held

	var target_scale: float = bullet_time_scale if is_aiming else 1.0
	current_time_scale = lerp(current_time_scale, target_scale, bullet_time_transition_speed * delta)
	Engine.time_scale = current_time_scale

	# physics_ticks_per_second compensado para o jogo nao ficar "travado"
	# visualmente quando o time_scale cai bastante.
	Engine.physics_ticks_per_second = int(60.0 / max(current_time_scale, 0.05)) if current_time_scale < 1.0 else 60


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	var keyboard_direction: float = Input.get_axis("move_left", "move_right")
	var move_direction: float = clamp(keyboard_direction + touch_direction, -1.0, 1.0)

	if not is_on_floor():
		velocity.y -= gravity * delta

	if (jump_pressed or Input.is_action_just_pressed("jump")) and is_on_floor():
		velocity.y = jump_velocity
	jump_pressed = false

	# is_aiming ja e atualizado em _process(); aqui so cuidamos do disparo.
	if shoot_pressed or Input.is_action_just_released("shoot"):
		shoot()
	shoot_pressed = false

	velocity.x = move_direction * speed
	velocity.z = (locked_z - position.z) * 10.0

	if move_direction > 0:
		facing_right = true
		model.rotation.y = PI / 2
	elif move_direction < 0:
		facing_right = false
		model.rotation.y = -PI / 2

	move_and_slide()


func shoot() -> void:
	var bullet = bullet_scene.instantiate()
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position
	bullet.set_initial_direction(1.0 if facing_right else -1.0)


func take_damage(amount: int) -> void:
	if is_dead:
		return
	current_health -= amount
	health_changed.emit(current_health, max_health)
	if current_health <= 0:
		is_dead = true
		died.emit()


func set_move_direction(dir: float) -> void:
	touch_direction = dir

func request_jump() -> void:
	jump_pressed = true

func request_shoot() -> void:
	shoot_pressed = true
'@
Write-NoBom -path "scripts\player\player.gd" -content $playerScript

# --- 2) bullet.gd: adiciona ricochete em paredes/chao ---
Write-Host "Atualizando scripts/bullet/bullet.gd (ricochete)..." -ForegroundColor Cyan

$bulletScript = @'
extends Area3D

@export var bullet_speed: float = 20.0
@export var max_bounces: int = 2

var direction: Vector3 = Vector3.RIGHT
var lifetime: float = 3.0
var bounces_left: int

@onready var ray: RayCast3D = $RayCast3D

func _ready() -> void:
	bounces_left = max_bounces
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
			else:
				queue_free()
				return

	position += motion

	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemy"):
		body.take_damage(1)
		# Nao destroi a bala automaticamente: ela pode continuar e
		# acertar outro inimigo na sequencia (efeito "tiro em cadeia").
		bounces_left -= 1
		if bounces_left < 0:
			queue_free()
'@
Write-NoBom -path "scripts\bullet\bullet.gd" -content $bulletScript

# --- 3) Atualiza bullet.tscn para incluir RayCast3D (necessario para ricochete) ---
Write-Host "Atualizando scenes/bullet/bullet.tscn (adicionando RayCast3D)..." -ForegroundColor Cyan

$bulletTscn = @'
[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/bullet/bullet.gd" id="1"]

[sub_resource type="SphereShape3D" id="SphereShape3D_1"]
radius = 0.1

[sub_resource type="SphereMesh" id="SphereMesh_1"]
radius = 0.1
height = 0.2

[node name="Bullet" type="Area3D"]
script = ExtResource("1")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
shape = SubResource("SphereShape3D_1")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
mesh = SubResource("SphereMesh_1")

[node name="RayCast3D" type="RayCast3D" parent="."]
exclude_parent = true
collide_with_areas = false
collide_with_bodies = true
'@
Write-NoBom -path "scenes\bullet\bullet.tscn" -content $bulletTscn

# --- 4) touch_controls.gd: shoot_button precisa suportar "segurar" para Bullet Time ---
Write-Host "Atualizando scripts/ui/touch_controls.gd (segurar para mirar)..." -ForegroundColor Cyan

$touchScript = @'
extends CanvasLayer

@onready var player: CharacterBody3D = get_node("../Player")
@onready var left_button: TouchScreenButton = $LeftButton
@onready var right_button: TouchScreenButton = $RightButton
@onready var jump_button: TouchScreenButton = $JumpButton
@onready var shoot_button: TouchScreenButton = $ShootButton

func _ready() -> void:
	left_button.pressed.connect(func(): player.set_move_direction(-1.0))
	left_button.released.connect(_update_move)
	right_button.pressed.connect(func(): player.set_move_direction(1.0))
	right_button.released.connect(_update_move)
	jump_button.pressed.connect(player.request_jump)

	# Segurar o botao de atirar ativa Bullet Time (is_aiming).
	# Soltar dispara o tiro, igual ao botao do mouse/teclado.
	shoot_button.pressed.connect(func(): player.touch_shoot_held = true)
	shoot_button.released.connect(func():
		player.touch_shoot_held = false
		player.request_shoot()
	)

func _update_move() -> void:
	if left_button.is_pressed():
		player.set_move_direction(-1.0)
	elif right_button.is_pressed():
		player.set_move_direction(1.0)
	else:
		player.set_move_direction(0.0)
'@
Write-NoBom -path "scripts\ui\touch_controls.gd" -content $touchScript

Write-Host ""
Write-Host "Mecanicas do Johnny Trigger adicionadas!" -ForegroundColor Green
Write-Host ""
Write-Host "O que mudou:" -ForegroundColor Yellow
Write-Host "  - BULLET TIME: segure o botao de atirar (mouse/touch) para o tempo" -ForegroundColor Yellow
Write-Host "    desacelerar (30% da velocidade normal). Solte para atirar e o tempo" -ForegroundColor Yellow
Write-Host "    volta ao normal suavemente."
Write-Host "  - RICOCHETE: a bala quica em paredes/chao (ate 2 vezes) e pode atingir" -ForegroundColor Yellow
Write-Host "    mais de um inimigo em sequencia antes de se destruir."
Write-Host ""
Write-Host "Teste: segure o botao de atirar/mouse perto de uma parede, mire, solte." -ForegroundColor Yellow
Write-Host "A bala deve ricochetear. Acerte o inimigo durante o ricochete para o combo." -ForegroundColor Yellow
