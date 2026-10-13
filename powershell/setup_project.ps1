# =====================================================================
# Setup do projeto "Bean Trigger" - Godot 4.x (3D, estilo 2.5D mobile)
# Execute este script DENTRO da pasta raiz do seu projeto Godot
# (a pasta que contem o project.godot)
# =====================================================================

$ErrorActionPreference = "Stop"

Write-Host "Criando estrutura de pastas..." -ForegroundColor Cyan

$folders = @(
    "scenes",
    "scenes\player",
    "scenes\enemy",
    "scenes\bullet",
    "scenes\levels",
    "scenes\ui",
    "scripts",
    "scripts\player",
    "scripts\enemy",
    "scripts\bullet",
    "scripts\ui",
    "models",
    "models\player",
    "models\enemy",
    "models\environment",
    "textures",
    "audio",
    "audio\sfx",
    "audio\music"
)

foreach ($folder in $folders) {
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    Write-Host "  criado: $folder"
}

Write-Host ""
Write-Host "Criando scripts base (.gd)..." -ForegroundColor Cyan

# --- player.gd ---
$playerScript = @'
extends CharacterBody3D

@export var speed: float = 6.0
@export var jump_velocity: float = 8.0
@export var gravity: float = 20.0
@export var locked_z: float = 0.0

@onready var muzzle: Marker3D = $Muzzle
@onready var model: Node3D = $Model

var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")

var move_direction: float = 0.0
var jump_pressed: bool = false
var facing_right: bool = true

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	if jump_pressed and is_on_floor():
		velocity.y = jump_velocity
	jump_pressed = false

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


func set_move_direction(dir: float) -> void:
	move_direction = dir

func request_jump() -> void:
	jump_pressed = true
'@
Set-Content -Path "scripts\player\player.gd" -Value $playerScript -Encoding UTF8

# --- bullet.gd ---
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
Set-Content -Path "scripts\bullet\bullet.gd" -Value $bulletScript -Encoding UTF8

# --- camera_follow.gd ---
$cameraScript = @'
extends Node3D

@export var target: Node3D
@export var offset: Vector3 = Vector3(0, 2, 10)
@export var follow_speed: float = 5.0

func _process(delta: float) -> void:
	if target:
		var target_pos = Vector3(target.position.x, target.position.y, target.position.z) + offset
		position = position.lerp(target_pos, follow_speed * delta)
'@
Set-Content -Path "scripts\player\camera_follow.gd" -Value $cameraScript -Encoding UTF8

# --- touch_controls.gd ---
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
	shoot_button.pressed.connect(player.shoot)

func _update_move() -> void:
	if left_button.is_pressed():
		player.set_move_direction(-1.0)
	elif right_button.is_pressed():
		player.set_move_direction(1.0)
	else:
		player.set_move_direction(0.0)
'@
Set-Content -Path "scripts\ui\touch_controls.gd" -Value $touchScript -Encoding UTF8

# --- enemy.gd (placeholder basico) ---
$enemyScript = @'
extends CharacterBody3D

@export var max_health: int = 3
var current_health: int

func _ready() -> void:
	current_health = max_health
	add_to_group("enemy")

func take_damage(amount: int) -> void:
	current_health -= amount
	if current_health <= 0:
		queue_free()
'@
Set-Content -Path "scripts\enemy\enemy.gd" -Value $enemyScript -Encoding UTF8

Write-Host ""
Write-Host "Estrutura e scripts criados com sucesso!" -ForegroundColor Green
Write-Host ""
Write-Host "Proximos passos no editor do Godot:" -ForegroundColor Yellow
Write-Host "  1. Abra o projeto no Godot"
Write-Host "  2. Crie as cenas (.tscn) em scenes/player, scenes/bullet, scenes/enemy"
Write-Host "  3. Anexe cada script .gd ao respectivo node raiz da cena"
Write-Host "  4. Importe seus modelos 3D (.glb/.fbx) em models/"
Write-Host ""
