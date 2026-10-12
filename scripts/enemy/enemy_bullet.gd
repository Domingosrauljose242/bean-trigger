extends Area3D

@export var bullet_speed: float = 14.0
@export var damage: int = 1
# Direcao horizontal (compatibilidade): 1 direita, -1 esquerda.
var direction: float = 1.0
# Direcao completa com altura. Se definida, tem prioridade sobre "direction".
var aim: Vector3 = Vector3.ZERO
var lifetime: float = 3.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func set_aim_direction(dir: Vector3) -> void:
	aim = dir.normalized()

func _physics_process(delta: float) -> void:
	var dir: Vector3 = aim if aim != Vector3.ZERO else Vector3(direction, 0.0, 0.0)
	position += dir * bullet_speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		body.take_damage(damage)
		queue_free()