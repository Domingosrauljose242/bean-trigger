extends StaticBody3D
# Barril explosivo: explode quando leva dano (bala, granada ou outra explosao).
# O pequeno atraso (chain_delay) faz as reacoes em cadeia serem visiveis.

@export var health: int = 1
@export var blast_radius: float = 3.5
@export var blast_damage: int = 4
@export var chain_delay: float = 0.12

var triggered: bool = false


func _ready() -> void:
	add_to_group("explosive")


func take_damage(amount: int) -> void:
	if triggered:
		return
	health -= amount
	if health <= 0:
		triggered = true
		get_tree().create_timer(chain_delay).timeout.connect(_explode)


func _explode() -> void:
	Explosion.detonate(get_tree(), global_position, blast_radius, blast_damage, Explosion.NEUTRAL)
	queue_free()