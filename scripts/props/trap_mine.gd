@tool
extends Area3D
# Mina de proximidade: quando o player (ou, se trigger_on_enemies, um inimigo) pisa na
# zona, a luz pisca durante arm_delay s e rebenta (explosao NEUTRAL: fere todos,
# o refem incluido; o pulso eletrico imuniza o player como em qualquer explosao).
# Zona baixa: saltar por cima nao dispara. So dispara 1 vez.
# O node fica no CENTRO da zona. Visual grey-box criado por codigo.

@export var size: Vector3 = Vector3(1.4, 0.5, 6.0)
@export var blast_radius: float = 2.8
@export var damage: int = 60
@export var arm_delay: float = 0.45
@export var trigger_on_enemies: bool = true

const COL_IDLE := Color(0.5, 0.08, 0.06)
const COL_FLASH := Color(1.0, 0.95, 0.4)

var _triggered: bool = false
var _led_mat: StandardMaterial3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0xFFFFF
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	add_child(shape)

	var disc_mat := StandardMaterial3D.new()
	disc_mat.albedo_color = Color(0.12, 0.12, 0.14)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.45
	disc.bottom_radius = 0.5
	disc.height = 0.12
	var disc_mi := MeshInstance3D.new()
	disc_mi.mesh = disc
	disc_mi.material_override = disc_mat
	disc_mi.position = Vector3(0.0, -size.y * 0.5 + 0.06, 0.0)
	disc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc_mi)

	_led_mat = StandardMaterial3D.new()
	_led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_led_mat.albedo_color = COL_IDLE
	var led := SphereMesh.new()
	led.radius = 0.1
	led.height = 0.2
	var led_mi := MeshInstance3D.new()
	led_mi.mesh = led
	led_mi.material_override = _led_mat
	led_mi.position = Vector3(0.0, -size.y * 0.5 + 0.17, 0.0)
	led_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(led_mi)

	if Engine.is_editor_hint():
		return
	add_to_group("trap")
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _triggered:
		return
	var is_player: bool = body.is_in_group("player")
	var is_enemy: bool = trigger_on_enemies and body.is_in_group("enemy") and body.get("dead") != true
	if not (is_player or is_enemy):
		return
	_triggered = true
	_arm_and_blow()


func _arm_and_blow() -> void:
	var flashes: int = maxi(int(arm_delay / 0.09), 1)
	for i in flashes:
		_led_mat.albedo_color = COL_FLASH if i % 2 == 0 else COL_IDLE
		await get_tree().create_timer(0.09, true, false, true).timeout
		if not is_inside_tree():
			return
	Explosion.detonate(get_tree(), global_position, blast_radius, damage, Explosion.NEUTRAL)
	Fx.shake(get_tree(), 0.4)
	queue_free()
