extends Node3D
# Camera lateral que segue o player. Funciona no CameraRig (Camera3D ou Node3D com camera filha).
# Para ajustar o zoom: mude camera_distance (menor = mais perto, personagens maiores).

@export var target: Node3D
@export var camera_height: float = 1.8
@export var camera_distance: float = 7.0
@export var follow_speed: float = 6.0


func _ready() -> void:
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node3D
	if target:
		global_position = _desired_position()


func _desired_position() -> Vector3:
	var p := target.global_position
	return Vector3(p.x, p.y + camera_height, p.z + camera_distance)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	# delta real: o bullet time (Engine.time_scale) nao deve deixar a camera pesada.
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	var t: float = 1.0 - exp(-follow_speed * real_delta)
	global_position = global_position.lerp(_desired_position(), t)