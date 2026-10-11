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