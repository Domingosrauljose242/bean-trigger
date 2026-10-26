class_name Explosion
extends RefCounted
# Dano em area generico. Granadas, barris (e no futuro foguetes) usam isto.
# "source" diz de que lado veio a explosao e decide quem leva dano:
#   PLAYER  -> inimigos, barris e bunkers  (o player nao se fere)
#   ENEMY   -> player e barris          (inimigos e bunkers nao se ferem)
#   NEUTRAL -> todos (ex: barril)
# Bunkers = casco da Bateria Tripla (grupo "trap_bunker", ver trap_launcher.gd).
# O dano cai com a distancia (100% no centro, 50% na borda). Alvos precisam de take_damage(int).

const PLAYER: int = 0
const ENEMY: int = 1
const NEUTRAL: int = 2


static func detonate(tree: SceneTree, pos: Vector3, radius: float, damage: int, source: int, ignore: Array = []) -> void:
	Fx.explosion(tree, pos, radius)
	# Pulso eletrico ativo: explosao nao derrota o player nem entra no domo.
	# (Refens e resto continuam a sofrer normalmente.)
	var shielded := false
	var pl := tree.get_first_node_in_group("player")
	if pl != null and pl.has_method("is_shield_blocking"):
		shielded = bool(pl.call("is_shield_blocking"))
	# Telemovel: a explosao treme na mao (so se o player estiver por perto).
	if pl is Node3D and (pl as Node3D).global_position.distance_to(pos) <= radius * 2.0:
		GameFlow.haptic(80)
	# refens entram sempre: qualquer explosao os fere (fogo amigo = derrota)
	var groups: Array[String] = ["explosive", "hostage"]
	if source != ENEMY:
		groups.append("enemy")
		groups.append("trap_bunker")
	if source != PLAYER and not shielded:
		groups.append("player")
	var space: PhysicsDirectSpaceState3D = tree.root.get_world_3d().direct_space_state
	var already: Dictionary = {}
	for group in groups:
		for n in tree.get_nodes_in_group(group):
			var body := n as Node3D
			if body == null or already.has(body):
				continue
			var aim: Vector3 = Fx.center(body)
			if aim.distance_to(pos) > radius:
				continue
			# linha de visao: muros e corpos tapam (cobertura vale contra explosao)
			var q := PhysicsRayQueryParameters3D.create(pos, aim)
			var excl: Array = ignore.duplicate()
			if body is CollisionObject3D:
				excl.append((body as CollisionObject3D).get_rid())
			q.exclude = excl
			if not space.intersect_ray(q).is_empty():
				continue
			already[body] = true
			var falloff: float = 1.0 - 0.5 * (aim.distance_to(pos) / radius)
			var amount: int = maxi(1, roundi(damage * falloff))
			if body.has_method("take_damage"):
				body.take_damage(amount)