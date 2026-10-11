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