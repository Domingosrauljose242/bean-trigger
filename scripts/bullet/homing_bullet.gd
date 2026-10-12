extends Area3D
# Missil teleguiado do ESPECIAL (chuva teleguiada): persegue um inimigo com
# curva limitada; sem alvo valido, voa reto. Um acerto e some (sem ricochete,
# sem atravessar). Configurado pelo Player ANTES do add_child (speed, damage,
# turn_rate) e alvo via lock_on() DEPOIS de posicionado.

@export var speed: float = 20.0
@export var damage: int = 2
@export var knockback: float = 2.0
# curva maxima (rad/s): alto demais faz curvas impossiveis, baixo demais erra alvos moveis
@export var turn_rate: float = 6.0
@export var lifetime: float = 3.0

var direction: Vector3 = Vector3.RIGHT
var target: Node3D
var shooter_rid: RID


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func lock_on(t: Node3D) -> void:
	target = t


func _physics_process(delta: float) -> void:
	if is_instance_valid(target) and target.get("dead") != true and target is Node3D:
		var want: Vector3 = AutoAim.aim_point(target) - global_position
		want.z = 0.0
		if want.length() > 0.05:
			var w := want.normalized()
			# viragem limitada: interpola e renormaliza (nao vira de repente)
			direction = (direction + (w - direction) * clampf(turn_rate * delta, 0.0, 1.0)).normalized()
	var motion: Vector3 = direction * speed * delta
	# raycast a frente (mesma logica anti-tunelamento da bala normal)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + motion + direction * 0.1)
	if shooter_rid.is_valid():
		q.exclude = [shooter_rid]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		if _hit_collider(hit.collider, hit.position):
			return
	position += motion
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


# Devolve true se acertou em algo (e o missil deve sumir).
func _hit_collider(col: Object, at: Vector3) -> bool:
	if col == null:
		return false
	if col is Node and (col as Node).is_in_group("player"):
		return false
	if col is Node and ((col as Node).is_in_group("enemy") or (col as Node).is_in_group("explosive") or (col as Node).is_in_group("hostage")):
		if col.has_method("take_damage"):
			col.take_damage(damage)
		if col.has_method("apply_knockback"):
			col.apply_knockback(direction, knockback)
		Fx.spark(get_tree(), at)
		Fx.sfx(get_tree(), "hit", -10.0)
		queue_free()
		return true
	# parede/chao/teto: faisca e some (sem ping-pong)
	if col is PhysicsBody3D:
		Fx.spark(get_tree(), at)
		queue_free()
		return true
	return false


func _on_body_entered(body: Node3D) -> void:
	# reserva: o raycast apanha quase tudo, mas a sobreposicao cobre esquinas
	if body.is_in_group("player"):
		return
	if body.is_in_group("enemy") or body.is_in_group("explosive") or body.is_in_group("hostage"):
		if body.has_method("take_damage"):
			body.take_damage(damage)
		if body.has_method("apply_knockback"):
			body.apply_knockback(direction, knockback)
		Fx.spark(get_tree(), global_position)
		Fx.sfx(get_tree(), "hit", -10.0)
		queue_free()
