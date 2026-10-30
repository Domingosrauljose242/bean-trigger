extends Node3D
# Camera lateral que segue o player, com tremor (add_shake) para dar impacto.
# Para ajustar o zoom: camera_distance (menor = mais perto).

@export var target: Node3D
@export var camera_height: float = 0.8
@export var camera_distance: float = 7.0
# FOV vertical. Menor = lente mais "longa": figura maior no ecra e perspetiva mais plana (menos esticada).
@export var fov: float = 55.0
@export var follow_speed: float = 6.0
# deslocamento maximo do tremor (m) e velocidade com que ele some (por segundo)
@export var shake_max_offset: float = 0.4
@export var shake_decay: float = 3.0
# Mira da sniper: o Player escreve aqui o quanto a camera deve avancar (mundo XY, em metros)
# e o recuo extra de distancia (m). Suavizado com delta real para nao pesar no slow motion.
# O limite mantem o player dentro do ecra.
@export var look_ahead_limit := Vector2(4.0, 2.0)
@export var look_smooth: float = 5.0

var base_position: Vector3 = Vector3.ZERO
var trauma: float = 0.0
var look_ahead := Vector2.ZERO
var distance_offset: float = 0.0
var _smooth_look := Vector2.ZERO
var _smooth_dist: float = 0.0


func _ready() -> void:
	add_to_group("camera_rig")
	for c in get_children():
		if c is Camera3D:
			(c as Camera3D).fov = fov
			break
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node3D
	base_position = _desired_position() if target else global_position
	global_position = base_position


func add_shake(strength: float) -> void:
	trauma = minf(trauma + strength, 1.0)


# Salta direto para a posicao desejada (renascer longe, sem a camera "voar").
func snap() -> void:
	if not is_instance_valid(target):
		return
	_smooth_look = Vector2.ZERO
	_smooth_dist = distance_offset
	base_position = _desired_position()
	global_position = base_position


func _desired_position() -> Vector3:
	var p := target.global_position
	var look := Vector2(clampf(_smooth_look.x, -look_ahead_limit.x, look_ahead_limit.x), clampf(_smooth_look.y, -look_ahead_limit.y, look_ahead_limit.y))
	return Vector3(p.x + look.x, p.y + camera_height + look.y, p.z + camera_distance + _smooth_dist)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	# delta real: bullet time e hit-stop (Engine.time_scale) nao devem pesar a camera.
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	var t: float = 1.0 - exp(-follow_speed * real_delta)
	var lt: float = 1.0 - exp(-look_smooth * real_delta)
	_smooth_look = _smooth_look.lerp(look_ahead, lt)
	_smooth_dist = lerpf(_smooth_dist, distance_offset, lt)
	base_position = base_position.lerp(_desired_position(), t)

	var offset := Vector3.ZERO
	if trauma > 0.0:
		offset = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * trauma * shake_max_offset
		trauma = maxf(trauma - shake_decay * real_delta, 0.0)
	global_position = base_position + offset