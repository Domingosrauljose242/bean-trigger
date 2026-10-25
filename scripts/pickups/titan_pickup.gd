extends "res://scripts/pickups/pickup.gd"
# Pickup do Titan: transforma o player num robo gigante com vida propria
# (ver scripts/player/titan_suit.gd). So e consumido se o player ainda nao for Titan
# (herda do pickup.gd a checagem continua: fica no chao ate poder ser usado).

@export var titan_health: int = 400


func _collect(player: Node) -> bool:
	return player.has_method("activate_titan") and player.activate_titan(titan_health)
