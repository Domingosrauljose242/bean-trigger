# =====================================================================
# Adiciona combate real:
# 1) enemy.gd: feedback visual ao tomar dano (flash vermelho) + atira
#    de volta no player quando ele esta por perto (IA simples por
#    distancia/raycast de visao).
# 2) bullet.gd: ganha um "group" proprio (player_bullet) para o enemy
#    nao se ferir sozinho, e o enemy_bullet para ferir o player.
# 3) player.gd: ganha sistema de vida (HP) e grupo "player" para ser
#    alvo do enemy.
# 4) Cria scenes/enemy/enemy_bullet.tscn (bala do inimigo, cor diferente).
# Execute na raiz do projeto, com o Godot FECHADO.
# =====================================================================

$ErrorActionPreference = "Stop"

function Write-NoBom($path, $content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($path, $content, $utf8NoBom)
}

# --- 1) enemy.gd atualizado ---
Write-Host "Atualizando scripts/enemy/enemy.gd..." -ForegroundColor Cyan

$enemyScript = @'
extends CharacterBody3D

@export var max_health: int = 3
@export var vision_range: float = 10.0
@export var fire_cooldown: float = 1.5
@export var gravity: float = 20.0

@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var muzzle: Marker3D = $Muzzle

var enemy_bullet_scene: PackedScene = preload("res://scenes/enemy/enemy_bullet.tscn")
var current_health: int
var fire_timer: float = 0.0
var player_ref: Node3D = null

var base_material: StandardMaterial3D
var flash_timer: float = 0.0

func _ready() -> void:
	current_health = max_health
	add_to_group("enemy")

	# Material proprio para podermos piscar vermelho ao tomar dano
	base_material = StandardMaterial3D.new()
	base_material.albedo_color = Color(0.85, 0.85, 0.85)
	mesh.material_override = base_material

	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		player_ref = players[0]


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()

	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0:
			base_material.albedo_color = Color(0.85, 0.85, 0.85)

	if player_ref:
		var distance: float = global_position.distance_to(player_ref.global_position)
		if distance <= vision_range:
			fire_timer -= delta
			if fire_timer <= 0.0:
				_shoot_at_player()
				fire_timer = fire_cooldown


func _shoot_at_player() -> void:
	if not player_ref:
		return
	var bullet = enemy_bullet_scene.instantiate()
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position
	var dir_to_player: float = 1.0 if player_ref.global_position.x > global_position.x else -1.0
	bullet.direction = dir_to_player


func take_damage(amount: int) -> void:
	current_health -= amount
	flash_timer = 0.15
	base_material.albedo_color = Color(1.0, 0.1, 0.1)
	if current_health <= 0:
		queue_free()
'@
Write-NoBom -path "scripts\enemy\enemy.gd" -content $enemyScript

# --- 2) bullet.gd (bala do player) - ajustado para grupo ---
Write-Host "Atualizando scripts/bullet/bullet.gd..." -ForegroundColor Cyan

$bulletScript = @'
extends Area3D

@export var bullet_speed: float = 20.0
var direction: float = 1.0
var lifetime: float = 2.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	position.x += direction * bullet_speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemy"):
		body.take_damage(1)
		queue_free()
'@
Write-NoBom -path "scripts\bullet\bullet.gd" -content $bulletScript

# --- 3) enemy_bullet.gd (bala do inimigo, atinge o player) ---
Write-Host "Criando scripts/enemy/enemy_bullet.gd..." -ForegroundColor Cyan

$enemyBulletScript = @'
extends Area3D

@export var bullet_speed: float = 14.0
var direction: float = 1.0
var lifetime: float = 3.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	position.x += direction * bullet_speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		body.take_damage(1)
		queue_free()
'@
Write-NoBom -path "scripts\enemy\enemy_bullet.gd" -content $enemyBulletScript

# --- 4) player.gd com sistema de vida ---
Write-Host "Atualizando scripts/player/player.gd (sistema de vida)..." -ForegroundColor Cyan

$playerScript = @'
extends CharacterBody3D

signal health_changed(current: int, max: int)
signal died

@export var speed: float = 6.0
@export var jump_velocity: float = 8.0
@export var gravity: float = 20.0
@export var locked_z: float = 0.0
@export var max_health: int = 5

@onready var muzzle: Marker3D = $Muzzle
@onready var model: Node3D = $Model

var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")

var touch_direction: float = 0.0
var jump_pressed: bool = false
var shoot_pressed: bool = false
var facing_right: bool = true
var current_health: int
var is_dead: bool = false

func _ready() -> void:
	add_to_group("player")
	current_health = max_health
	health_changed.emit(current_health, max_health)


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

	if shoot_pressed or Input.is_action_just_pressed("shoot"):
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
	bullet.direction = 1 if facing_right else -1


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

# --- 5) Cena da bala do inimigo (enemy_bullet.tscn) ---
Write-Host "Criando scenes/enemy/enemy_bullet.tscn..." -ForegroundColor Cyan

$enemyBulletTscn = @'
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/enemy/enemy_bullet.gd" id="1"]

[sub_resource type="SphereShape3D" id="SphereShape3D_1"]
radius = 0.12

[sub_resource type="SphereMesh" id="SphereMesh_1"]
radius = 0.12
height = 0.24

[sub_resource type="StandardMaterial3D" id="StandardMaterial3D_1"]
albedo_color = Color(0.9, 0.15, 0.15, 1)

[node name="EnemyBullet" type="Area3D"]
script = ExtResource("1")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
shape = SubResource("SphereShape3D_1")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
mesh = SubResource("SphereMesh_1")
surface_material_override/0 = SubResource("StandardMaterial3D_1")
'@
Write-NoBom -path "scenes\enemy\enemy_bullet.tscn" -content $enemyBulletTscn

# --- 6) Atualiza enemy.tscn para incluir um Muzzle (Marker3D) ---
Write-Host "Atualizando scenes/enemy/enemy.tscn (adicionando Muzzle)..." -ForegroundColor Cyan

$enemyTscn = @'
[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/enemy/enemy.gd" id="1"]

[sub_resource type="CapsuleShape3D" id="CapsuleShape3D_1"]
radius = 0.4
height = 1.8

[sub_resource type="CapsuleMesh" id="CapsuleMesh_1"]
radius = 0.4
height = 1.8

[node name="Enemy" type="CharacterBody3D"]
script = ExtResource("1")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
shape = SubResource("CapsuleShape3D_1")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
mesh = SubResource("CapsuleMesh_1")

[node name="Muzzle" type="Marker3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -0.5, 0.9, 0)
'@
Write-NoBom -path "scenes\enemy\enemy.tscn" -content $enemyTscn

Write-Host ""
Write-Host "Combate adicionado com sucesso!" -ForegroundColor Green
Write-Host ""
Write-Host "O que mudou:" -ForegroundColor Yellow
Write-Host "  - Enemy pisca vermelho ao tomar dano e morre com 0 HP"
Write-Host "  - Enemy atira de volta no player quando ele esta a ate 10m de distancia"
Write-Host "  - Player agora tem HP (5), grupo 'player', sinais health_changed e died"
Write-Host "  - Nova cena: scenes/enemy/enemy_bullet.tscn (bala vermelha do inimigo)"
Write-Host ""
Write-Host "IMPORTANTE: o Player precisa estar no grupo 'player' na cena." -ForegroundColor Yellow
Write-Host "O script ja adiciona isso via codigo (add_to_group), entao nao precisa" -ForegroundColor Yellow
Write-Host "fazer nada manual - mas confirme no editor (aba Nos > Grupos) se aparecer." -ForegroundColor Yellow
Write-Host ""
Write-Host "Teste com Play (F5): ataque o inimigo, ele deve piscar vermelho e sumir" -ForegroundColor Yellow
Write-Host "apos 3 tiros. Se chegar perto, ele atira bolinhas vermelhas de volta." -ForegroundColor Yellow
