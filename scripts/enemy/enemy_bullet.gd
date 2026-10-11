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