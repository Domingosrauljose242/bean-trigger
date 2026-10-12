extends StaticBody3D
# Refem do core v1: parado, do grupo "hostage", branco para se destacar.
# Qualquer dano (bala, sniper, explosao, missil) mata-o e derrota o player
# ("fogo amigo = derrota", Johnny Trigger). Vitoria exige refens vivos.

signal died

var dead: bool = false


func _ready() -> void:
	add_to_group("hostage")


func take_damage(_amount: int) -> void:
	if dead:
		return
	dead = true
	Fx.sfx(get_tree(), "hurt", -4.0)
	Fx.spark(get_tree(), global_position + Vector3(0.0, 1.0, 0.0))
	died.emit()
	queue_free()
