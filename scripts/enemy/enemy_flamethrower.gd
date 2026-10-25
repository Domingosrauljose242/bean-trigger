extends "res://scripts/enemy/enemy.gd"
# Lanca-chamas: inimigo de MEDIA distancia. Mantem-se a preferred_range do player
# (faixa preferred_range +- range_tolerance) e queima-o num cone a frente.
# O jato nao chega de longe e, se te aproximas, ele recua para reabrir distancia.
#  - REST: avanca ou recua ate a faixa de distancia.
#  - WINDUP: a menos de ignite_range, para e acende (chama-piloto a crescer). Aviso.
#  - FLAME: jato continuo durante flame_burst_time. Continua a ajustar a distancia, devagar.
#    O dano sai em "ticks" (flame_tick_time): quem estiver dentro do cone, a menos
#    de flame_range e sem parede pelo meio, leva flame_tick_damage por tick.
#    Barris dentro do jato tambem levam dano (explodem).
#  - Fim do jato: pausa (flame_rest_time) = janela para atacar.
#  - O dominio do Pulso Eletrico bloqueia o jato (como bloqueia balas) e atordoa.
#  - Perder o player de vista corta o jato. Nao cai de bordas.

enum Phase { REST, WINDUP, FLAME }

@export_group("Lanca-chamas")
# alcance do jato (m) e meio-angulo do cone (graus)
@export var flame_range: float = 9.0
@export var flame_half_angle: float = 12.0
# distancia a que acende (m); tem de ser <= flame_range
@export var ignite_range: float = 8.0
@export var flame_windup_time: float = 0.4
@export var flame_burst_time: float = 1.5
@export var flame_rest_time: float = 1.6
# dano em ticks: flame_tick_damage a cada flame_tick_time
@export var flame_tick_time: float = 0.3
@export var flame_tick_damage: int = 10
@export var flame_barrel_damage: int = 10
@export var chase_speed: float = 3.4
# fracao da velocidade enquanto queima
@export var flaming_move_mul: float = 0.45
@export var max_drop: float = 7.0

var _phase: Phase = Phase.REST
var _phase_timer: float = 0.0
var _tick_timer: float = 0.0
var _flame_dir: Vector3 = Vector3.RIGHT
var _fire: CPUParticles3D
var _pilot: MeshInstance3D
var _pilot_mat: StandardMaterial3D


func _ready() -> void:
	super._ready()
	_build_fire()
	_build_pilot()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if dead:
		return
	_update_fx()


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

	match _phase:
		Phase.WINDUP:
			velocity.x = 0.0
		Phase.FLAME:
			# queima parado ou a ajustar a distancia devagar
			_keep_distance(dir, dist, chase_speed * flaming_move_mul)
		_:
			if not sees:
				var to_last: float = last_seen_x - global_position.x
				if absf(to_last) > 0.3:
					_safe_move(signf(to_last), chase_speed)
				else:
					velocity.x = 0.0
			else:
				_keep_distance(dir, dist, chase_speed)

	_run_phases(delta, sees and dist <= ignite_range)


# Mantem a faixa preferred_range +- range_tolerance: avanca se esta longe, recua se perto.
func _keep_distance(dir: float, dist: float, speed: float) -> void:
	if dist > preferred_range + range_tolerance:
		_safe_move(dir, speed)
	elif dist < preferred_range - range_tolerance:
		_safe_move(-dir, speed)
	else:
		velocity.x = 0.0


func _run_phases(delta: float, can_start: bool) -> void:
	match _phase:
		Phase.REST:
			if can_start and cooldown <= 0.0:
				_phase = Phase.WINDUP
				_phase_timer = flame_windup_time
				Fx.sfx(get_tree(), "heavy", -12.0, 1.6)
		Phase.WINDUP:
			_phase_timer -= delta
			if _phase_timer <= 0.0:
				_phase = Phase.FLAME
				_phase_timer = flame_burst_time
				_tick_timer = 0.12
		Phase.FLAME:
			_phase_timer -= delta
			_tick_timer -= delta
			if _tick_timer <= 0.0:
				_tick_timer = flame_tick_time
				_flame_hit()
			if _phase_timer <= 0.0:
				_end_burst(true)


func _end_burst(with_rest: bool) -> void:
	_phase = Phase.REST
	_phase_timer = 0.0
	_tick_timer = 0.0
	cooldown = flame_rest_time if with_rest else 0.0


# Um tick de dano: barris no jato central + player dentro do cone.
func _flame_hit() -> void:
	var spawn: Vector3 = _muzzle_spawn()
	var dir: Vector3 = _flame_dir
	Fx.sfx(get_tree(), "swing", -12.0, 0.5)

	var q := PhysicsRayQueryParameters3D.create(spawn, spawn + dir * flame_range)
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		var col = r.collider
		if col != null and col.is_in_group("explosive") and col.has_method("take_damage"):
			col.take_damage(flame_barrel_damage)

	if is_instance_valid(player) and _player_in_flame(spawn, dir):
		player.take_damage(flame_tick_damage)


func _player_in_flame(spawn: Vector3, dir: Vector3) -> bool:
	var target: Vector3 = Fx.center(player)
	var to: Vector3 = target - spawn
	to.z = 0.0
	var dist: float = to.length()
	if dist > flame_range:
		return false
	if dist > 0.01:
		# o corpo tem largura: perto do cano o cone aceita um angulo maior
		var slack: float = rad_to_deg(atan2(0.45, maxf(dist, 0.5)))
		if rad_to_deg(dir.angle_to(to)) > flame_half_angle + slack:
			return false
	# Pulso eletrico: o domo apaga o jato (sem dano)
	if player.has_method("shield_block_point") and player.shield_block_point(spawn, target) != null:
		return false
	# parede pelo meio tapa o jato
	var excl: Array[RID] = [get_rid()]
	if player is CollisionObject3D:
		excl.append((player as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(spawn, target)
	q.exclude = excl
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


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
	_safe_move(facing, chase_speed * 0.6)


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

# Jato: particulas em coordenadas do mundo (a chama fica para tras se ele andar),
# cor de amarelo a vermelho escuro e desvanece. Menos particulas em telemoveis fracos.
func _build_fire() -> void:
	_fire = CPUParticles3D.new()
	_fire.emitting = false
	_fire.local_coords = false
	_fire.top_level = true
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	sm.material = mat
	_fire.mesh = sm
	var amount: int = 48
	if Fx.tiny:
		amount = 9
	elif Fx.low_quality:
		amount = 18
	_fire.amount = amount
	_fire.lifetime = 0.5
	_fire.direction = Vector3.RIGHT
	_fire.spread = 7.0
	_fire.initial_velocity_min = flame_range * 0.85 / _fire.lifetime
	_fire.initial_velocity_max = flame_range * 1.05 / _fire.lifetime
	_fire.gravity = Vector3(0.0, 1.5, 0.0)
	_fire.scale_amount_min = 1.0
	_fire.scale_amount_max = 1.8
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.95, 0.5, 0.95))
	grad.set_color(1, Color(0.35, 0.1, 0.05, 0.0))
	grad.add_point(0.5, Color(1.0, 0.45, 0.08, 0.8))
	_fire.color_ramp = grad
	add_child(_fire)


# Chama-piloto: azul e pequena em repouso, cresce laranja ao acender.
func _build_pilot() -> void:
	_pilot = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	_pilot.mesh = sm
	_pilot_mat = StandardMaterial3D.new()
	_pilot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pilot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pilot_mat.albedo_color = Color(0.4, 0.7, 1.0, 0.9)
	_pilot.material_override = _pilot_mat
	_pilot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pilot.top_level = true
	add_child(_pilot)


func _update_fx() -> void:
	var spawn: Vector3 = _muzzle_spawn()
	if _phase != Phase.REST:
		_flame_dir = _aim_direction(spawn)
	if _fire != null:
		_fire.global_position = spawn
		_fire.direction = _flame_dir
		_fire.emitting = _phase == Phase.FLAME and stun_timer <= 0.0
	if _pilot == null:
		return
	_pilot.global_position = spawn
	match _phase:
		Phase.WINDUP:
			var t: float = 1.0 - clampf(_phase_timer / maxf(flame_windup_time, 0.01), 0.0, 1.0)
			_pilot.visible = true
			_pilot.scale = Vector3.ONE * lerpf(0.8, 2.4, t)
			_pilot_mat.albedo_color = Color(1.0, lerpf(0.35, 0.7, t), 0.1, 0.9)
		Phase.FLAME:
			_pilot.visible = false
		_:
			_pilot.visible = stun_timer <= 0.0
			_pilot.scale = Vector3.ONE * 0.8
			_pilot_mat.albedo_color = Color(0.4, 0.7, 1.0, 0.9)
