class_name WeaponData
extends Resource

@export var display_name: String = "Arma"
# Icone mostrado no circulo da HUD (branco, recebe cor por codigo).
@export var icon: Texture2D
# Municao total da arma. Valor negativo = ilimitada (so a pistola padrao).
@export var max_ammo: int = -1
@export var fire_cooldown: float = 0.3
@export var damage: int = 1
@export var bullet_speed: float = 20.0
# Inimigos extras que a bala atravessa antes de desaparecer.
@export var pierces: int = 0


func is_unlimited() -> bool:
	return max_ammo < 0
