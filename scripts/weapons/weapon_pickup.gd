extends Area3D

# Arma que este item entrega. Escolher o .tres no Inspector.
@export var weapon: WeaponData


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if weapon and body.is_in_group("player"):
		body.add_weapon(weapon)
		queue_free()
