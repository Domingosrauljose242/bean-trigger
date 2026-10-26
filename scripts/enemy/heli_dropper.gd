extends Node3D
## Helicoptero largador (nivel 11). Patrulha a arena sozinho (waypoints ao acaso,
## com tendencia a passar por cima do player) a uma altitude propria, por isso dois
## helicopteros podem cruzar-se e sobrevoar um ao outro. Quando o HordeDirector
## pede, pisca a luz de largada e deixa cair um inimigo. Sem colisao e sem vida.
## Visual feito em codigo (formas primitivas escuras), sem modelos nem texturas.

signal dropped(enemy: Node)

## altitude de patrulha: cada helicoptero usa a sua (alturas diferentes = podem sobrevoar-se)
@export var hover_y: float = 11.5
## limites da arena em x (o helicoptero nao sai daqui)
@export var min_x: float = 3.0
@export var max_x: float = 97.0
@export var patrol_speed: float = 6.0
@export var accel: float = 4.0
## pausa (a pairar) ao chegar a cada waypoint
@export var wait_min: float = 0.4
@export var wait_max: float = 1.8
## probabilidade de o proximo waypoint ser por cima do player (o resto e aleatorio)
@export var player_bias: float = 0.3
## outro helicoptero: serve para NAO voarem juntos (afasta os waypoints) e para o cruzamento ocasional
@export var other_path: NodePath
## distancia minima (em x) a que os waypoints normais ficam do outro helicoptero
@export var separation: float = 16.0
## probabilidade de o proximo voo ser de proposito por cima do outro (sobrevoo)
@export var cross_chance: float = 0.2
@export var bob_amount: float = 0.25
## aviso (luz a piscar) entre o pedido e a largada: da tempo de olhar para cima
@export var telegraph_time: float = 0.7

const ROTOR_SPEED := 28.0
const IDLE_GLOW := 0.4

var _player: Node3D
var _t: float = 0.0
var _phase: float = 0.0
var _vx: float = 0.0
var _target_x: float = 0.0
var _wait: float = 0.0
var _face: float = 0.0
var _speed: float = 6.0
var _other: Node3D
var _pending: PackedScene
var _telegraph: float = 0.0
var _tilt: Node3D
var _model: Node3D
var _rotor: Node3D
var _tail_rotor: Node3D
var _beacon_mat: StandardMaterial3D


func _ready() -> void:
	_phase = randf() * TAU
	_target_x = global_position.x
	_speed = patrol_speed
	_build_visual()
	_pick_waypoint()


## O diretor pergunta isto antes de pedir uma largada.
func is_free_to_drop() -> bool:
	return _pending == null


func request_drop(scene: PackedScene) -> void:
	_pending = scene
	_telegraph = telegraph_time


func _process(delta: float) -> void:
	_t += delta
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_patrol(delta)
	global_position.y = hover_y + sin(_t * 1.6 + _phase) * bob_amount
	global_position.z = 0.0
	# nariz virado para onde voa; inclina na direcao do movimento
	_model.rotation.y = lerp_angle(_model.rotation.y, _face, clampf(4.0 * delta, 0.0, 1.0))
	var tilt := clampf(-_vx * 0.03, -0.25, 0.25)
	_tilt.rotation.z = lerpf(_tilt.rotation.z, tilt, clampf(5.0 * delta, 0.0, 1.0))
	_rotor.rotation.y += ROTOR_SPEED * delta
	_tail_rotor.rotation.z += ROTOR_SPEED * 1.4 * delta
	_update_drop(delta)


func _patrol(delta: float) -> void:
	var desired := 0.0
	if _wait > 0.0:
		_wait -= delta
	else:
		var dx := _target_x - global_position.x
		if absf(dx) < 0.4:
			_wait = randf_range(wait_min, wait_max)
			_pick_waypoint()
		else:
			desired = signf(dx) * clampf(absf(dx) * 1.2, 1.2, _speed)
	_vx = move_toward(_vx, desired, accel * delta)
	global_position.x = clampf(global_position.x + _vx * delta, min_x, max_x)
	if absf(_vx) > 0.8:
		_face = 0.0 if _vx > 0.0 else PI


func _pick_waypoint() -> void:
	if not is_instance_valid(_other) and not other_path.is_empty():
		_other = get_node_or_null(other_path) as Node3D
	# cada voo tem a sua velocidade: os dois nunca ficam sincronizados
	_speed = patrol_speed * randf_range(0.7, 1.3)
	# de vez em quando voa de proposito por cima do outro (alturas diferentes: sobrevoam-se)
	if is_instance_valid(_other) and randf() < cross_chance:
		_target_x = clampf(_other.global_position.x + randf_range(-4.0, 4.0), min_x, max_x)
		return
	# nos restantes voos mantem-se afastado do outro e longe do ponto onde esta
	for _i in 8:
		if is_instance_valid(_player) and randf() < player_bias:
			_target_x = clampf(_player.global_position.x + randf_range(-10.0, 10.0), min_x, max_x)
		else:
			_target_x = randf_range(min_x, max_x)
		var far_enough := absf(_target_x - global_position.x) >= 8.0
		var away := not is_instance_valid(_other) or absf(_target_x - _other.global_position.x) >= separation
		if far_enough and away:
			return


func _update_drop(delta: float) -> void:
	if _pending == null:
		_beacon_mat.emission_energy_multiplier = IDLE_GLOW
		return
	_telegraph -= delta
	var f := 1.0 - clampf(_telegraph / maxf(telegraph_time, 0.01), 0.0, 1.0)
	_beacon_mat.emission_energy_multiplier = IDLE_GLOW + 5.0 * absf(sin(f * TAU * 2.0))
	if _telegraph <= 0.0:
		_do_drop()


func _do_drop() -> void:
	var scene := _pending
	_pending = null
	if scene == null:
		return
	var e := scene.instantiate() as Node3D
	if e == null:
		return
	# posicao ANTES de entrar na arvore: o inimigo le o z/x no _ready (locked_z, home_x)
	e.position = Vector3(global_position.x, global_position.y - 1.3, 0.0)
	if e is CharacterBody3D:
		(e as CharacterBody3D).velocity = Vector3(0.0, -3.0, 0.0)
	get_tree().current_scene.add_child(e)
	Fx.sfx(get_tree(), "heavy", -12.0, 0.7)
	dropped.emit(e)


# ---------------------------------------------------------------- visual
func _build_visual() -> void:
	var dark := _mat(Color(0.05, 0.05, 0.07), 0.0)
	var glass := _mat(Color(0.8, 0.15, 0.1), 0.9)
	_beacon_mat = _mat(Color(1.0, 0.25, 0.1), IDLE_GLOW)
	# _tilt inclina no plano do ecra; _model vira a frente (nariz em +x quando rotation.y = 0)
	_tilt = Node3D.new()
	add_child(_tilt)
	_model = Node3D.new()
	_tilt.add_child(_model)
	_box(_model, Vector3(3.0, 1.3, 1.5), Vector3(0.0, 0.0, 0.0), dark)
	_box(_model, Vector3(1.1, 0.9, 1.3), Vector3(1.7, -0.1, 0.0), glass)
	_box(_model, Vector3(3.2, 0.35, 0.35), Vector3(-3.0, 0.2, 0.0), dark)
	_box(_model, Vector3(0.35, 1.1, 0.2), Vector3(-4.5, 0.65, 0.0), dark)
	_box(_model, Vector3(0.2, 0.5, 0.2), Vector3(0.0, 0.9, 0.0), dark)
	for z in [-0.6, 0.6]:
		_box(_model, Vector3(2.8, 0.08, 0.08), Vector3(0.1, -0.95, z), dark)
		_box(_model, Vector3(0.08, 0.4, 0.08), Vector3(-0.9, -0.75, z), dark)
		_box(_model, Vector3(0.08, 0.4, 0.08), Vector3(0.9, -0.75, z), dark)
	_rotor = Node3D.new()
	_rotor.position = Vector3(0.0, 1.25, 0.0)
	_model.add_child(_rotor)
	_box(_rotor, Vector3(6.4, 0.06, 0.28), Vector3.ZERO, dark)
	_box(_rotor, Vector3(0.28, 0.06, 6.4), Vector3.ZERO, dark)
	_tail_rotor = Node3D.new()
	_tail_rotor.position = Vector3(-4.65, 0.75, 0.22)
	_model.add_child(_tail_rotor)
	_box(_tail_rotor, Vector3(0.08, 1.1, 0.08), Vector3.ZERO, dark)
	# luz de largada na barriga: pisca durante o aviso
	var bm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	bm.mesh = sm
	bm.material_override = _beacon_mat
	bm.position = Vector3(0.0, -0.78, 0.0)
	_model.add_child(bm)


func _mat(c: Color, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
