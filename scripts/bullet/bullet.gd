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