class_name AimMath
extends RefCounted
# Helpers de geometria de mira (o tiro do player e 100 % manual; sem auto-mira).
# aim_point: centro do corpo, usado pelos inimigos e pelo magnetismo da mira.

# Centro do corpo: usa o CollisionShape3D filho; sem ele, 1 m acima da origem.
static func aim_point(body: Node3D) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D:
			return (child as Node3D).global_position
	return body.global_position + Vector3(0.0, 1.0, 0.0)


# Camera de jogo (filha do rig no grupo camera_rig). Null se ainda nao existir.
static func gameplay_camera(tree: SceneTree) -> Camera3D:
	if tree == null:
		return null
	var rig = tree.get_first_node_in_group("camera_rig")
	if rig == null or not is_instance_valid(rig):
		return null
	var n := (rig as Node).get_node_or_null("Camera3D") as Camera3D
	if n != null:
		return n
	for c in (rig as Node).get_children():
		if c is Camera3D:
			return c as Camera3D
	return null


# Corta um ponto ao frustum da camera (com margem). Usado pela sniper para a mira
# nunca ultrapassar o ecra. Sem camera, devolve o ponto original.
static func clamp_to_view(cam: Camera3D, origin: Vector3, point: Vector3) -> Vector3:
	if cam == null or not is_instance_valid(cam):
		return point
	var p := point
	var guard := 16
	while guard > 0 and not cam.is_position_in_frustum(p):
		guard -= 1
		p = origin + (p - origin) * 0.9
	return origin + (p - origin) * 0.96


# Alcance util da sniper: aim_range cortado no limite do ecra. O Player (hitscan)
# e a HUD (linha) usam o mesmo helper, por isso a linha nunca mente.
static func scope_end(tree: SceneTree, origin: Vector3, dir: Vector3, max_range: float) -> Vector3:
	return clamp_to_view(gameplay_camera(tree), origin, origin + dir * max_range)


