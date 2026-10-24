extends "res://scripts/enemy/enemy.gd"
# Medico (Enfermeiro): inimigo fraco e covarde que carrega um kit medico.
# SEMPRE larga vida ao morrer (recompensa por ir atras dele).
#  - Parado, passeia um pouco perto de onde esta.
#  - Viu o player: ALERT -> COMBAT. Nao ataca de perto: mantem distancia
#    (recua se chegares a menos de comfort_min, aproxima-se devagar se ficares
#    alem de comfort_max) e atira um tiro simples de vez em quando.
#  - Nunca cai de plataformas: se estiver encurralado na beirada, fica e leva.
#  - Visual: verde claro com um "+" verde sobre a cabeca (facil de reconhecer).
# Exports PROPRIOS (nao dependem de valores gravados na cena).
# Sugestao no Inspector: max_health = 2.

const MEDKIT_PATH := "res://scenes/pickups/medkit_pickup.tscn"
const HEALTH_PICKUP_PATH := "res://scenes/pickups/health_pickup.tscn"

@export var flee_speed: float = 3.2
@export var calm_speed: float = 2.0
@export var sight_range: float = 11.0
@export var fire_range: float = 9.0
@export var comfort_min: float = 5.0
@export var comfort_max: float = 8.0
@export var chase_grace: float = 1.5
# so pisa se houver chao a menos de edge_drop metros a frente (nao cai)
@export var edge_drop: float = 2.0
@export var wander_radius: float = 1.5
# disparo proprio: 1 tiro lento
@export var shots_per_burst: int = 1
@export var burst_gap: float = 0.1
@export var rest_time: float = 1.9
@export var tint_color: Color = Color(0.35, 0.9, 0.5)
# cena da vida largada (vazio = medkit_pickup.tscn, ou health_pickup.tscn se faltar)
@export var heal_drop: PackedScene

var _dt: float = 0.0
var _setup_done: bool = false
var _home: float = 0.0
var _wander_wait: float = 1.5
var _wander_left: float = 0.0
var _wander_dir: float = 1.0


func _physics_process(delta: float) -> void:
	_dt = delta
	if not _setup_done:
		_setup_visuals()
	super._physics_process(delta)


# Corre no 1.o frame (depois do _ready do enemy.gd): cor verde + "+" na cabeca
func _setup_visuals() -> void:
	_setup_done = true
	_home = global_position.x
	if mesh:
		var m := StandardMaterial3D.new()
		m.albedo_color = tint_color
		mesh.material_override = m
		original_override = m
	var plus := Label3D.new()
	plus.text = "+"
	plus.font_size = 120
	plus.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plus.modulate = Color(0.3, 1.0, 0.45)
	plus.outline_size = 14
	plus.outline_modulate = Color(0.0, 0.0, 0.0)
	plus.position = Vector3(0.0, 1.9, 0.0)
	add_child(plus)


func _can_see_player() -> bool:
	if not is_instance_valid(player):
		return false
	var from := global_position + Vector3(0, 1.0, 0)
	var to := player.global_position + Vector3(0, 1.0, 0)
	if from.distance_to(to) > sight_range:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var exclude: Array[RID] = [get_rid()]
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	query.exclude = exclude
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


# Parado com passeios curtos perto de casa (sem cair)
func _state_idle(sees: bool) -> void:
	if sees:
		_enter_alert(reaction_time)
		return
	if _wander_left > 0.0:
		_wander_left -= _dt
		var too_far := absf(global_position.x + _wander_dir * 0.5 - _home) > wander_radius
		if too_far or is_on_wall() or (is_on_floor() and not _safe_ahead(_wander_dir)):
			_wander_left = 0.0
			velocity.x = 0.0
		else:
			facing = _wander_dir
			velocity.x = _wander_dir * calm_speed * 0.6
		return
	velocity.x = 0.0
	_wander_wait -= _dt
	if _wander_wait <= 0.0:
		_wander_wait = randf_range(2.0, 5.0)
		_wander_dir = 1.0 if randf() < 0.5 else -1.0
		_wander_left = randf_range(0.5, 1.2)


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		state = State.IDLE
		return

	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
		_face_player()
		var dx := player.global_position.x - global_position.x
		var dist := absf(dx)
		if dist < comfort_min:
			_move(-signf(dx), flee_speed)
		elif dist > comfort_max:
			_move(signf(dx), calm_speed)
		else:
			velocity.x = 0.0
		if dist <= fire_range:
			_handle_fire(delta)
		return

	velocity.x = 0.0
	shots_left = 0
	lost_timer += delta
	if lost_timer >= chase_grace:
		_home = global_position.x
		state = State.IDLE


# Sem SEARCH: perdeu o player, volta a ficar tranquilo onde esta
func _state_search(_sees: bool) -> void:
	_home = global_position.x
	state = State.IDLE


func _handle_fire(delta: float) -> void:
	if shots_left > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			_shoot()
			shots_left -= 1
			burst_timer = burst_gap
			if shots_left == 0:
				cooldown = rest_time
	elif cooldown <= 0.0:
		shots_left = maxi(shots_per_burst, 1)
		burst_timer = 0.0


func _move(dir: float, spd: float) -> void:
	if is_on_floor() and not _safe_ahead(dir):
		velocity.x = 0.0
		return
	velocity.x = dir * spd


func _safe_ahead(dir: float) -> bool:
	var from := global_position + Vector3(dir * 0.6, 0.3, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -edge_drop, 0.0))
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# SEMPRE larga vida (ignora drop_chance e a lista de drops do enemy.gd).
# Usa o kit medico branco com cruz vermelha; se nao existir, usa o health_pickup
# (bolinha vermelha) com um "+" verde por cima para ser reconhecivel.
func _drop_loot() -> void:
	var scene: PackedScene = heal_drop
	var mark := false
	if scene == null:
		if ResourceLoader.exists(MEDKIT_PATH):
			scene = load(MEDKIT_PATH) as PackedScene
		elif ResourceLoader.exists(HEALTH_PICKUP_PATH):
			scene = load(HEALTH_PICKUP_PATH) as PackedScene
			mark = true
	if scene == null:
		super()
		return
	var loot := scene.instantiate() as Node3D
	if loot == null:
		return
	loot.position = global_position + Vector3(0.0, 0.6, 0.0)
	if mark:
		var plus := Label3D.new()
		plus.text = "+"
		plus.font_size = 80
		plus.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		plus.modulate = Color(0.3, 1.0, 0.45)
		plus.outline_size = 12
		plus.outline_modulate = Color(0.0, 0.0, 0.0)
		plus.position = Vector3(0.0, 0.8, 0.0)
		loot.add_child(plus)
	# diferido: a morte acontece dentro de um callback de fisica
	get_tree().current_scene.add_child.call_deferred(loot)
