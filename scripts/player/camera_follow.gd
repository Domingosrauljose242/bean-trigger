extends Node3D
# Camera lateral que segue o player, com tremor (add_shake) para dar impacto.
# Para ajustar o zoom: camera_distance (menor = mais perto).

@export var target: Node3D
@export var camera_height: float = 1.8
@export var camera_distance: float = 7.0
@export var follow_speed: float = 6.0
# deslocamento maximo do tremor (m) e velocidade com que ele some (por segundo)
@export var shake_max_offset: float = 0.4
@export var shake_decay: float = 3.0

var base_position: Vector3 = Vector3.ZERO
var trauma: float = 0.0


func _ready() -> void:
	add_to_group("camera_rig")
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node3D
	base_position = _desired_position() if target else global_position
	global_position = base_position


func add_shake(strength: float) -> void:
	trauma = minf(trauma + strength, 1.0)


func _desired_position() -> Vector3:
	var p := target.global_position
	return Vector3(p.x, p.y + camera_height, p.z + camera_distance)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	# delta real: bullet time e hit-stop (Engine.time_scale) nao devem pesar a camera.
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	var t: float = 1.0 - exp(-follow_speed * real_delta)
	base_position = base_position.lerp(_desired_position(), t)

	var offset := Vector3.ZERO
	if trauma > 0.0:
		offset = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * trauma * shake_max_offset
		trauma = maxf(trauma - shake_decay * real_delta, 0.0)
	global_position = base_position + offset