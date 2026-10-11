class_name AutoAim
extends RefCounted
# Auto-mira leve em altura. Direcoes devolvidas sao Vector3 com z = 0.
# Sem alvo valido, devolve a direcao horizontal normal (facing, 0, 0).

# Centro do corpo: usa o CollisionShape3D filho; sem ele, 1 m acima da origem.
static func aim_point(body: Node3D) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D:
			return (child as Node3D).global_position
	return body.global_position + Vector3(0.0, 1.0, 0.0)


# Alvo valido = inimigo vivo, a frente, dentro do alcance e do cone de mira.
static func get_direction(tree: SceneTree, origin: Vector3, facing: float, max_range: float = 12.0, max_angle_deg: float = 35.0) -> Vector3:
	var fallback := Vector3(facing, 0.0, 0.0)
	var best := fallback
	var best_dist := INF
	for e in tree.get_nodes_in_group("enemy"):
		var n := e as Node3D
		if n == null or not is_instance_valid(n):
			continue
		if n.get("dead") == true:
			continue
		var to := aim_point(n) - origin
		to.z = 0.0
		if to.x * facing <= 0.0:
			continue
		var dist := to.length()
		if dist < 0.01 or dist > max_range:
			continue
		if rad_to_deg(fallback.angle_to(to)) > max_angle_deg:
			continue
		if dist < best_dist:
			best_dist = dist
			best = to.normalized()
	return best