@tool
extends Area3D
# Fio de detonacao: quando o player toca na zona, dispara os `targets` (caminhos
# para barris ou qualquer node com take_damage), com `step_delay` s entre eles.
# So reage ao player e so 1 vez. Saltar por cima do fio (zona baixa) nao dispara.
# O node fica no CENTRO da zona; o marcador visual e um poste vermelho.

@export var targets: Array = []
@export var step_delay: float = 0.0
@export var size: Vector3 = Vector3(0.5, 0.5, 6.0)

var _used: bool = false
var _mat: StandardMaterial3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0xFFFFF
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	add_child(shape)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(1.0, 0.15, 0.1)
	var post := BoxMesh.new()
	post.size = Vector3(size.x * 0.5, size.y, 0.3)
	var mi := MeshInstance3D.new()
	mi.mesh = post
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or _used or _mat == null:
		return
	# pisca devagar para se ver no escuro
	var on: bool = int(Time.get_ticks_msec() / 400) % 2 == 0
	_mat.albedo_color = Color(1.0, 0.15, 0.1) if on else Color(0.45, 0.05, 0.05)


func _on_body_entered(body: Node3D) -> void:
	if _used or not body.is_in_group("player"):
		return
	_used = true
	_mat.albedo_color = Color(1.0, 1.0, 1.0)
	for i in targets.size():
		if i > 0 and step_delay > 0.0:
			await get_tree().create_timer(step_delay).timeout
		var n: Node = get_node_or_null(NodePath(targets[i]))
		if n != null and is_instance_valid(n) and n.has_method("take_damage"):
			n.take_damage(9999)
