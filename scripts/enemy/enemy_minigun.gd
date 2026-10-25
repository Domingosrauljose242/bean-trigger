extends "res://scripts/enemy/enemy.gd"
# Metralhadora pesada: plantado no chao, avisa e despeja uma rajada longa e densa.
#  - REST: reposiciona-se devagar (mantem preferred_range) e espera a pausa.
#  - WINDUP: para, vira-se para o player e o cano aquece (brilho a crescer + linha
#    laranja). E o aviso: a linha mostra para onde a mira esta a varrer.
#  - FIRE: dispara minigun_burst_time segundos, um tiro a cada minigun_shot_gap,
#    SEMPRE PARADO. A mira SEGUE o player a minigun_track_deg graus/s (nao e
#    instantanea) e cada tiro sai com desvio aleatorio: quem se mexe depressa
#    ou salta escapa da maior parte da rajada.
#  - Perder o player de vista corta a rajada (cobertura funciona).
#  - Pulso eletrico apaga as balas (grupo enemy_bullet) e atordoa.
#  - Fim da rajada: pausa (minigun_rest_time) = janela para atacar; abaixo de
#    rage_health_frac da vida a pausa encurta.
#  - Pesado: knockback_scale reduz o empurrao. Nao cai de bordas.

enum Phase { REST, WINDUP, FIRE }

@export_group("Metralhadora")
@export var minigun_windup_time: float = 0.8
@export var minigun_burst_time: float = 1.6
@export var minigun_shot_gap: float = 0.08
@export var minigun_rest_time: float = 1.8
# erro aleatorio de cada tiro (graus)
@export var minigun_spread_deg: float = 2.5
# velocidade com que a mira acompanha o player (graus/s)
@export var minigun_track_deg: float = 80.0
# fracao do knockback que ele sofre (1 = normal, 0 = imune)
@export var knockback_scale: float = 0.5
@export var rage_health_frac: float = 0.35
@export var rage_rest_mul: float = 0.7
@export var max_drop: float = 7.0

var _phase: Phase = Phase.REST
var _phase_timer: float = 0.0
var _fire_timer: float = 0.0
var _sweep_dir: Vector3 = Vector3.RIGHT
var _sweep_facing: float = 0.0
var _flash_timer: float = 0.0
var _glow: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _line: MeshInstance3D
var _line_mat: StandardMaterial3D


func _ready() -> void:
	super._ready()
	_build_glow()
	_build_line()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if dead:
		return
	_update_glow(delta)
	_update_line()


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		_end_burst(false)
		state = State.IDLE
		return

	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
		if _phase != Phase.REST:
			_end_burst(true)
		if lost_timer >= lose_sight_time:
			state = State.SEARCH
			return

	_face_player()
	var dx: float = player.global_position.x - global_position.x
	var dist: float = absf(dx)
	var dir: float = signf(dx)
	if dir == 0.0:
		dir = facing

	# plantado enquanto aquece e dispara; so anda na pausa
	if _phase != Phase.REST:
		velocity.x = 0.0
	elif not sees:
		var to_last: float = last_seen_x - global_position.x
		if absf(to_last) > 0.3:
			_safe_move(signf(to_last), move_speed)
		else:
			velocity.x = 0.0
	elif dist > preferred_range + range_tolerance:
		_safe_move(dir, move_speed)
	elif dist < preferred_range - range_tolerance:
		_safe_move(-dir, move_speed)
	else:
		velocity.x = 0.0

	_run_phases(delta, sees and dist <= attack_range)


func _run_phases(delta: float, can_start: bool) -> void:
	match _phase:
		Phase.REST:
			if can_start and cooldown <= 0.0:
				_begin_windup()
		Phase.WINDUP:
			_track_aim(delta)
			_phase_timer -= delta
			if _phase_timer <= 0.0:
				_phase = Phase.FIRE
				_phase_timer = minigun_burst_time
				_fire_timer = 0.0
		Phase.FIRE:
			_track_aim(delta)
			_phase_timer -= delta
			_fire_timer -= delta
			if _fire_timer <= 0.0:
				_shoot()
				_flash_timer = 0.04
				_fire_timer = minigun_shot_gap
			if _phase_timer <= 0.0:
				_end_burst(true)


func _begin_windup() -> void:
	_phase = Phase.WINDUP
	_phase_timer = minigun_windup_time
	# a mira comeca na horizontal e varre ate ao player (da tempo de reagir)
	_sweep_facing = facing
	_sweep_dir = Vector3(facing, 0.0, 0.0)
	Fx.sfx(get_tree(), "heavy", -10.0, 0.6)


func _end_burst(with_rest: bool) -> void:
	_phase = Phase.REST
	_phase_timer = 0.0
	_fire_timer = 0.0
	cooldown = _rest_time() if with_rest else 0.0


func _rest_time() -> float:
	if health <= int(float(max_health) * rage_health_frac):
		return minigun_rest_time * rage_rest_mul
	return minigun_rest_time


# Para onde o player esta (mira da base, ja limitada pelo cone aim_max_angle).
func _wanted_dir() -> Vector3:
	return super._aim_direction(_muzzle_spawn())


# A mira gira ate ao player a minigun_track_deg graus/s (nao salta instantaneamente).
func _track_aim(delta: float) -> void:
	if not is_equal_approx(_sweep_facing, facing):
		# virou-se (player passou por cima): recomeca na horizontal
		_sweep_facing = facing
		_sweep_dir = Vector3(facing, 0.0, 0.0)
	var want: Vector3 = _wanted_dir()
	var ang: float = _sweep_dir.angle_to(want)
	var step: float = deg_to_rad(minigun_track_deg) * delta
	if ang <= step:
		_sweep_dir = want
	else:
		_sweep_dir = _sweep_dir.slerp(want, step / ang)
	_sweep_dir.z = 0.0
	_sweep_dir = _sweep_dir.normalized()


# Aquecendo: mira a varrer (sem erro). A disparar: mira varrida + desvio aleatorio.
func _aim_direction(spawn: Vector3) -> Vector3:
	if _phase == Phase.REST:
		return super._aim_direction(spawn)
	var d: Vector3 = _sweep_dir
	if _phase == Phase.FIRE:
		var err: float = deg_to_rad(randf_range(-minigun_spread_deg, minigun_spread_deg))
		d = d.rotated(Vector3.BACK, err)
	return d.normalized()


func apply_knockback(dir: Vector3, force: float) -> void:
	super.apply_knockback(dir, force * knockback_scale)


func stun(duration: float) -> void:
	if dead or duration <= 0.0:
		return
	super.stun(duration)
	_end_burst(true)


func _state_search(sees: bool) -> void:
	if sees:
		lost_timer = 0.0
		state = State.COMBAT
		return
	var dx: float = last_seen_x - global_position.x
	if absf(dx) < 0.3:
		velocity.x = 0.0
		home_x = global_position.x
		state = State.IDLE
		return
	facing = signf(dx)
	_safe_move(facing, move_speed)


func _safe_move(dir: float, speed: float) -> void:
	if dir == 0.0 or (is_on_floor() and not _ground_ahead(dir)):
		velocity.x = 0.0
		return
	velocity.x = dir * speed


func _ground_ahead(dir: float) -> bool:
	var from := global_position + Vector3(dir * 0.6, 0.3, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -max_drop, 0.0))
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ---------------------------------------------------------------- visual

func _build_glow() -> void:
	_glow = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	_glow.mesh = sm
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.albedo_color = Color(1.0, 0.3, 0.05, 0.85)
	_glow.material_override = _glow_mat
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.top_level = true
	_glow.visible = false
	add_child(_glow)


# Aquecimento: o cano brilha cada vez mais. Disparo: clarao a cada tiro.
func _update_glow(delta: float) -> void:
	if _glow == null:
		return
	_flash_timer = maxf(_flash_timer - delta, 0.0)
	match _phase:
		Phase.WINDUP:
			var t: float = 1.0 - clampf(_phase_timer / maxf(minigun_windup_time, 0.01), 0.0, 1.0)
			_glow.visible = true
			_glow.global_position = _muzzle_spawn()
			_glow.scale = Vector3.ONE * lerpf(0.6, 2.4, t)
			_glow_mat.albedo_color = Color(1.0, lerpf(0.25, 0.85, t), lerpf(0.05, 0.4, t), 0.85)
		Phase.FIRE:
			_glow.visible = true
			_glow.global_position = _muzzle_spawn()
			_glow.scale = Vector3.ONE * (2.4 if _flash_timer > 0.0 else 1.5)
			_glow_mat.albedo_color = Color(1.0, 0.9, 0.35, 0.95)
		_:
			_glow.visible = false


func _build_line() -> void:
	_line = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.04, 0.04)
	_line.mesh = box
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.albedo_color = Color(0.95, 0.5, 0.12)
	_line.material_override = _line_mat
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line.top_level = true
	_line.visible = false
	add_child(_line)


# Linha de aviso so durante o aquecimento: mostra para onde a mira esta a varrer.
func _update_line() -> void:
	if _line == null:
		return
	if _phase != Phase.WINDUP or stun_timer > 0.0:
		_line.visible = false
		return
	var spawn: Vector3 = _muzzle_spawn()
	var dir: Vector3 = _sweep_dir
	var q := PhysicsRayQueryParameters3D.create(spawn, spawn + dir * attack_range)
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = r.position if not r.is_empty() else spawn + dir * attack_range
	var length: float = spawn.distance_to(end)
	if length < 0.05:
		_line.visible = false
		return
	var t: float = 1.0 - clampf(_phase_timer / maxf(minigun_windup_time, 0.01), 0.0, 1.0)
	_line_mat.albedo_color = Color(0.95, lerpf(0.55, 0.1, t), 0.1)
	_line.visible = true
	_line.global_position = (spawn + end) * 0.5
	_line.global_rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x))
	_line.scale = Vector3(length, 1.0, 1.0)
