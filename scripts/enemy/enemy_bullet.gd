extends Area3D

@export var bullet_speed: float = 17.0
@export var damage: int = 10
# ricochetes em paredes e chao antes de desaparecer (0 = nenhum)
@export var max_bounces: int = 0
# Direcao horizontal (compatibilidade): 1 direita, -1 esquerda.
var direction: float = 1.0
# Direcao completa com altura. Se definida, tem prioridade sobre "direction".
var aim: Vector3 = Vector3.ZERO
var lifetime: float = 3.0
var bounces_left: int = 0

func _ready() -> void:
	add_to_group("enemy_bullet")
	bounces_left = max_bounces
	body_entered.connect(_on_body_entered)

func set_aim_direction(dir: Vector3) -> void:
	aim = dir.normalized()

func _physics_process(delta: float) -> void:
	var dir: Vector3 = aim if aim != Vector3.ZERO else Vector3(direction, 0.0, 0.0)
	var motion: Vector3 = dir * bullet_speed * delta
	# paredes/chao param a bala (antes atravessava tudo: so o player era testado).
	# Raycast a frente para balas rapidas nao saltarem muros finos entre ticks.
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + motion + dir * 0.1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and hit.collider is StaticBody3D:
		# barris detonam com fogo inimigo (grupo explosive antes do caso geral)
		if (hit.collider as Node).is_in_group("explosive") and hit.collider.has_method("take_damage"):
			hit.collider.take_damage(damage)
		elif bounces_left > 0:
			# ricochete: reflete na superficie e continua (truque do Showman)
			bounces_left -= 1
			var n: Vector3 = hit.normal
			var bounced: Vector3 = dir.bounce(n)
			bounced.z = 0.0
			aim = bounced.normalized()
			global_position = hit.position + n * 0.3
			Fx.spark(get_tree(), hit.position)
			return
		else:
			Fx.spark(get_tree(), hit.position)
		queue_free()
		return
	position += motion
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		body.take_damage(damage)
		queue_free()
	elif body is StaticBody3D:
		# reserva: o raycast apanha quase tudo; a sobreposicao cobre esquinas
		if bounces_left > 0 and not body.is_in_group("explosive"):
			return
		if body.is_in_group("explosive") and body.has_method("take_damage"):
			body.take_damage(damage)
		else:
			Fx.spark(get_tree(), global_position)
		queue_free()