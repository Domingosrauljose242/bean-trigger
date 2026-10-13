extends "res://scripts/enemy/enemy.gd"
# Carneiro: mantem pressao com tiros simples e investe numa linha anunciada.
# O salto, a esquiva lateral e o pulso eletrico interrompem a jogada.

enum RamPhase { STALK, WINDUP, DASH, RECOVER }

@export_group("Investida")
@export var ram_trigger_range: float = 6.3
@export var ram_min_range: float = 1.2
@export var ram_distance: float = 6.8
@export var ram_windup_time: float = 0.72
@export var ram_speed: float = 12.0
@export var ram_recovery_time: float = 1.05
@export var ram_cooldown_time: float = 3.2
@export var ram_damage: int = 1
@export var ram_hit_distance: float = 0.95
@export var ram_level_tolerance: float = 1.35
@export var ram_knockback: float = 8.0
@export var ram_pop: float = 2.6

var ram_phase: RamPhase = RamPhase.STALK
var ram_phase_timer: float = 0.0
var ram_cooldown: float = 0.0
var ram_direction: float = 1.0
var ram_hit: bool = false
var ram_warning: MeshInstance3D
var ram_warning_mesh: BoxMesh
var ram_warning_material: StandardMaterial3D


func _ready() -> void:
	super._ready()
	_build_ram_warning()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not dead:
		_update_ram_warning()


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		_reset_ram()
		state = State.IDLE
		return

	ram_cooldown = maxf(ram_cooldown - delta, 0.0)
	var dx: float = player.global_position.x - global_position.x
	var dist: float = absf(dx)
	var dir: float = signf(dx)
	if dir == 0.0:
		dir = facing

	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
		shots_left = 0
		if lost_timer >= lose_sight_time:
			_reset_ram()
			state = State.SEARCH
			return

	_face_player()
	match ram_phase:
		RamPhase.STALK:
			_ram_stalk(delta, sees, dist, dir)
		RamPhase.WINDUP:
			_ram_windup(delta, sees)
		RamPhase.DASH:
			_ram_dash(delta)
		RamPhase.RECOVER:
			_ram_recover(delta)


func _ram_stalk(delta: float, sees: bool, dist: float, dir: float) -> void:
	if not sees:
		velocity.x = 0.0
		return

	var level_ok := absf(player.global_position.y - global_position.y) <= ram_level_tolerance
	if ram_cooldown <= 0.0 and level_ok \
			and dist >= ram_min_range and dist <= ram_trigger_range:
		_begin_ram(dir)
		return

	if dist <= attack_range:
		_handle_fire(delta)

	var preferred := maxf(preferred_range, ram_min_range)
	if dist > preferred + range_tolerance:
		_safe_move(dir, move_speed)
	elif dist < preferred - range_tolerance:
		_safe_move(-dir, move_speed * 0.55)
	else:
		velocity.x = 0.0


func _ram_windup(delta: float, sees: bool) -> void:
	velocity.x = 0.0
	if not sees:
		_finish_ram()
		return

	ram_phase_timer -= delta
	if ram_phase_timer <= 0.0:
		ram_phase = RamPhase.DASH
		ram_phase_timer = ram_distance / maxf(ram_speed, 0.1)
		ram_hit = false
		Fx.sfx(get_tree(), "heavy", -8.0, 0.72)


func _ram_dash(delta: float) -> void:
	if is_on_wall() or _edge_ahead(ram_direction) or ram_phase_timer <= 0.0:
		_finish_ram()
		return

	_try_ram_hit()
	velocity.x = ram_direction * ram_speed
	ram_phase_timer -= delta


func _ram_recover(delta: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, clampf(14.0 * delta, 0.0, 1.0))
	ram_phase_timer -= delta
	if ram_phase_timer <= 0.0:
		ram_phase = RamPhase.STALK
		velocity.x = 0.0


func _begin_ram(dir: float) -> void:
	ram_phase = RamPhase.WINDUP
	ram_phase_timer = ram_windup_time
	ram_direction = dir if dir != 0.0 else facing
	ram_cooldown = ram_cooldown_time
	ram_hit = false
	shots_left = 0
	burst_timer = 0.0
	velocity.x = 0.0
	Fx.sfx(get_tree(), "heavy", -13.0, 0.58)


func _finish_ram() -> void:
	ram_phase = RamPhase.RECOVER
	ram_phase_timer = ram_recovery_time
	ram_hit = true
	velocity.x = 0.0
	if ram_warning != null:
		ram_warning.visible = false


func _try_ram_hit() -> void:
	if ram_hit or not is_instance_valid(player):
		return
	var offset: Vector3 = player.global_position - global_position
	if absf(offset.x) > ram_hit_distance \
			or absf(offset.y) > ram_level_tolerance \
			or absf(offset.z) > 0.9:
		return

	ram_hit = true
	if player.has_method("take_damage"):
		player.take_damage(ram_damage)
	var player_body := player as CharacterBody3D
	if player_body != null:
		var away := signf(offset.x)
		if away == 0.0:
			away = ram_direction
		player_body.velocity.x += away * ram_knockback
		player_body.velocity.y = maxf(player_body.velocity.y, ram_pop)
	Fx.spark(get_tree(), Fx.center(player))
	Fx.sfx(get_tree(), "hit", -5.0, 0.8)
	Fx.shake(get_tree(), 0.1)


func _safe_move(dir: float, speed: float) -> void:
	if dir == 0.0 or (is_on_floor() and _edge_ahead(dir)):
		velocity.x = 0.0
		return
	velocity.x = dir * speed


func _edge_ahead(dir: float) -> bool:
	if dir == 0.0 or not is_on_floor():
		return false
	var from := global_position + Vector3(dir * 0.7, 0.4, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -1.8, 0.0))
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _build_ram_warning() -> void:
	ram_warning = MeshInstance3D.new()
	ram_warning.name = "RamWarning"
	ram_warning_mesh = BoxMesh.new()
	ram_warning_mesh.size = Vector3(ram_distance, 0.035, 0.08)
	ram_warning.mesh = ram_warning_mesh
	ram_warning_material = StandardMaterial3D.new()
	ram_warning_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ram_warning_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ram_warning_material.albedo_color = Color(1.0, 0.12, 0.035, 0.85)
	ram_warning_material.emission_enabled = true
	ram_warning_material.emission = Color(1.0, 0.08, 0.02)
	ram_warning_material.emission_energy_multiplier = 1.4
	ram_warning.material_override = ram_warning_material
	ram_warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ram_warning.top_level = true
	ram_warning.visible = false
	add_child(ram_warning)


func _update_ram_warning() -> void:
	if ram_warning == null:
		return
	if ram_phase != RamPhase.WINDUP:
		ram_warning.visible = false
		return

	ram_warning.visible = true
	ram_warning.global_position = global_position + Vector3(
		ram_direction * ram_distance * 0.5,
		-0.42,
		0.0
	)
	ram_warning.global_rotation = Vector3.ZERO
	var pulse := 0.55 + 0.4 * absf(sin(float(Time.get_ticks_msec()) * 0.018))
	ram_warning_material.albedo_color = Color(1.0, 0.12, 0.035, pulse)


func _reset_ram() -> void:
	ram_phase = RamPhase.STALK
	ram_phase_timer = 0.0
	ram_hit = false
	if ram_warning != null:
		ram_warning.visible = false


func _enter_alert(time: float) -> void:
	_reset_ram()
	super._enter_alert(time)


func stun(duration: float) -> void:
	if dead or duration <= 0.0:
		return
	super.stun(duration)
	if ram_phase == RamPhase.WINDUP or ram_phase == RamPhase.DASH:
		_finish_ram()