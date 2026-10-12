extends Area3D
# Pickup de explosivo: entrega um ExplosiveData ao player (como weapon_pickup.gd).
# So e consumido se o player aproveitar (nao esta cheio).

@export var explosive: ExplosiveData
# -1 = usa data.pickup_amount
@export var amount: int = -1

@onready var mesh: MeshInstance3D = $Mesh

var base_y: float = 0.0
var time: float = 0.0


func _ready() -> void:
	base_y = position.y
	if explosive != null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = explosive.color
		mesh.material_override = mat


func _process(delta: float) -> void:
	time += delta
	position.y = base_y + sin(time * 3.0) * 0.12
	mesh.rotation.y += delta * 2.0


func _physics_process(_delta: float) -> void:
	if explosive == null:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and body.add_explosive(explosive, amount):
			Fx.sfx(get_tree(), "pickup", -6.0)
			queue_free()
			return
