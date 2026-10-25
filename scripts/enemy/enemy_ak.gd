extends "res://scripts/enemy/enemy.gd"
# Fuzileiro AK: rajadas longas de tiros repetidos, sempre em movimento.
#  - Longe (> far_range): avanca e dispara ao mesmo tempo.
#  - Perto (< near_range): recua e dispara ao mesmo tempo.
#  - Entre os dois: fica firme e dispara.
#  - Rajada de ak_burst_min a ak_burst_max tiros; a mira perde precisao a cada
#    tiro (recuo da arma), por isso o fim da rajada falha mais se te mexeres.
#  - Entre rajadas ha uma pausa (ak_rest_time): e a janela para atacar.
#  - Abaixo de rage_health_frac da vida fica em "furia": pausas mais curtas.
#  - Pulso eletrico corta a rajada (stun da base). Nao cai de bordas.

@export_group("AK")
@export var far_range: float = 7.5
@export var near_range: float = 4.0
@export var approach_speed: float = 3.6
@export var retreat_speed: float = 3.0
# velocidade a andar enquanto dispara (fracao da normal)
@export var firing_move_mul: float = 0.7
@export var ak_burst_min: int = 5
@export var ak_burst_max: int = 8
@export var ak_shot_gap: float = 0.09
@export var ak_rest_time: float = 1.1
# erro base de cada tiro (graus) + erro extra por cada tiro da rajada (recuo)
@export var ak_spread_deg: float = 1.8
@export var ak_recoil_deg: float = 0.7
@export var rage_health_frac: float = 0.4
@export var rage_rest_mul: float = 0.65
@export var max_drop: float = 7.0

var _burst_total: int = 0
var _shot_index: int = 0
var _flash: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _flash_timer: float = 0.0


func _ready() -> void:
	super._ready()
	_build_flash()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not dead:
		_update_flash(delta)


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		_reset_burst()
		state = State.IDLE
		return

	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
		_reset_burst()
		if lost_timer >= lose_sight_time:
			state = State.SEARCH
			return

	_face_player()
	var dx: float = player.global_position.x - global_position.x
	var dist: float = absf(dx)
	var dir: float = signf(dx)
	if dir == 0.0:
		dir = facing

	if not sees:
		# sem linha de visao: vai ate onde viu o player
		var to_last := last_seen_x - global_position.x
		if absf(to_last) > 0.3:
			_safe_move(signf(to_last), approach_speed)
		else:
			velocity.x = 0.0
		return

	var mul := firing_move_mul if shots_left > 0 else 1.0
	if dist > far_range:
		_safe_move(dir, approach_speed * mul)
	elif dist < near_range:
		_safe_move(-dir, retreat_speed * mul)
	else:
		velocity.x = 0.0

	if dist <= attack_range:
		_handle_fire(delta)


# Rajada propria: varios tiros seguidos e a pausa (rest).
func _handle_fire(delta: float) -> void:
	if shots_left > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			_shoot()
			_shot_index += 1
			shots_left -= 1
			burst_timer = ak_shot_gap
			if shots_left == 0:
				cooldown = _rest_time()
	elif cooldown <= 0.0:
		_burst_total = randi_range(mini(ak_burst_min, ak_burst_max), maxi(ak_burst_min, ak_burst_max))
		shots_left = _burst_total
		burst_timer = 0.0
		_shot_index = 0


func _rest_time() -> float:
	if health <= int(float(max_health) * rage_health_frac):
		return ak_rest_time * rage_rest_mul
	return ak_rest_time


# Mira normal da base com desvio aleatorio que cresce ao longo da rajada.
func _aim_direction(spawn: Vector3) -> Vector3:
	var d := super._aim_direction(spawn)
	var spread := ak_spread_deg + ak_recoil_deg * float(_shot_index)
	var err := deg_to_rad(randf_range(-spread, spread))
	return d.rotated(Vector3.BACK, err).normalized()


func _shoot() -> void:
	super._shoot()
	_flash_timer = 0.05
	Fx.sfx(get_tree(), "shot", -9.0, 1.15)


func _reset_burst() -> void:
	shots_left = 0
	_shot_index = 0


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


func _state_search(sees: bool) -> void:
	if sees:
		lost_timer = 0.0
		state = State.COMBAT
		return
	var dx := last_seen_x - global_position.x
	if absf(dx) < 0.3:
		velocity.x = 0.0
		home_x = global_position.x
		state = State.IDLE
		return
	facing = signf(dx)
	_safe_move(facing, approach_speed * 0.6)


func _enter_alert(time: float) -> void:
	_reset_burst()
	super._enter_alert(time)


func stun(duration: float) -> void:
	if dead or duration <= 0.0:
		return
	super.stun(duration)
	_reset_burst()


# ---------------------------------------------------------------- visual

func _build_flash() -> void:
	_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	_flash.mesh = sm
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.75, 0.2, 0.9)
	_flash.material_override = _flash_mat
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.top_level = true
	_flash.visible = false
	add_child(_flash)


# Tiro: clarao amarelo curto no cano.
func _update_flash(delta: float) -> void:
	if _flash == null:
		return
	_flash_timer = maxf(_flash_timer - delta, 0.0)
	if _flash_timer > 0.0:
		_flash.visible = true
		_flash.global_position = _muzzle_spawn()
		_flash.scale = Vector3.ONE * 2.2
		_flash_mat.albedo_color = Color(1.0, 0.9, 0.3, 0.95)
	else:
		_flash.visible = false
