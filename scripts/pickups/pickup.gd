extends Area3D
# Item coletavel de vida ou municao. (Armas continuam no weapon_pickup.)
# So e consumido se o player realmente aproveitar: vida cheia ou sem arma
# com municao limitada deixa o item no chao para depois.

enum Kind { HEALTH, AMMO, GRENADE }

@export var kind: Kind = Kind.HEALTH
# HEALTH: pontos de vida curados. AMMO: fracao (0 a 1) da municao maxima de cada arma limitada.
@export var amount: float = 2.0
@export var bob_height: float = 0.15
@export var spin_speed: float = 2.0
# 0 = nunca some
@export var lifetime: float = 0.0

var base_y: float = 0.0
var time: float = 0.0


func _ready() -> void:
	base_y = position.y


func _process(delta: float) -> void:
	time += delta
	position.y = base_y + sin(time * 3.0) * bob_height
	rotation.y += spin_speed * delta
	if lifetime > 0.0:
		lifetime -= delta
		if lifetime <= 0.0:
			queue_free()


func _physics_process(_delta: float) -> void:
	# Checa quem esta dentro todo frame (e nao so na entrada), para o item poder ser
	# coletado depois, quando o player passar a precisar dele.
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and _collect(body):
			Fx.sfx(get_tree(), "pickup", -6.0)
			queue_free()
			return


func _collect(player: Node) -> bool:
	match kind:
		Kind.HEALTH:
			return player.has_method("heal") and player.heal(int(amount))
		Kind.AMMO:
			return player.has_method("add_ammo_fraction") and player.add_ammo_fraction(amount)
		Kind.GRENADE:
			return player.has_method("add_grenades") and player.add_grenades(int(amount))
	return false
