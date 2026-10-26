@tool
extends StaticBody3D
# Casco do bunker da Bateria Tripla (trap_launcher.gd). E um StaticBody3D normal (tapa
# projeteis, ninguem o atravessa) que reencaminha o dano ao lancador. Fica no grupo
# "trap_bunker" (posto pelo lancador) para balas, sniper, explosoes e golpes o encontrarem.
# Quem decide quanto dano conta (normal vs sobreaquecido) e o lancador: hit_bunker().

var trap: Node


func take_damage(amount: int) -> void:
	if trap != null and is_instance_valid(trap) and trap.has_method("hit_bunker"):
		trap.hit_bunker(amount)
