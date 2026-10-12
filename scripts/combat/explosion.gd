class_name Explosion
extends RefCounted
# Dano em area generico. Granadas, barris (e no futuro foguetes) usam isto.
# "source" diz de que lado veio a explosao e decide quem leva dano:
#   PLAYER  -> inimigos e barris        (o player nao se fere)
#   ENEMY   -> player e barris          (inimigos nao se ferem)
#   NEUTRAL -> todos (ex: barril)
# O dano cai com a distancia (100% no centro, 50% na borda). Alvos precisam de take_damage(int).

const PLAYER: int = 0
const ENEMY: int = 1
const NEUTRAL: int = 2


static func detonate(tree: SceneTree, pos: Vector3, radius: float, damage: int, source: int) -> void:
	Fx.explosion(tree, pos, radius)
	# refens entram sempre: qualquer explosao os fere (fogo amigo = derrota)
	var groups: Array[String] = ["explosive", "hostage"]
	if source != ENEMY:
		groups.append("enemy")
	if source != PLAYER:
		groups.append("player")
	var already: Dictionary = {}
	for group in groups:
		for n in tree.get_nodes_in_group(group):
			var body := n as Node3D
			if body == null or already.has(body):
				continue
			var dist: float = Fx.center(body).distance_to(pos)
			if dist > radius:
				continue
			already[body] = true
			var falloff: float = 1.0 - 0.5 * (dist / radius)
			var amount: int = maxi(1, roundi(damage * falloff))
			if body.has_method("take_damage"):
				body.take_damage(amount)