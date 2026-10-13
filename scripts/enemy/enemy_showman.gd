extends "res://scripts/enemy/enemy.gd"
# Fanfarrao: anuncia uma salva em leque e dispara cada tiro em sequencia.

@export var volley_charge_time: float = 0.75
@export var volley_gap: float = 0.13
@export var volley_bullets: int = 5
@export var volley_spread_degrees: float = 54.0
@export var tell_distance: float = 9.0

var volley_active: bool = false
var volley_firing: bool = false
var volley_timer: float = 0.0
var volley_index: int = 0
var volley_center: Vector3 = Vector3.RIGHT
var tell_elapsed: float = 0.0
var tell_lines: Array[MeshInstance3D] = []
var tell_material: StandardMaterial3D


func _ready() -> void:
	super._ready()
	_build_fan_telegraph()


func _state_combat(delta: float, sees: bool) -> void:
	if not sees or not is_instance_valid(player):
		_cancel_volley()
	elif absf(player.global_position.x - global_position.x) > attack_range:
		_cancel_volley()
	super._state_combat(delta, sees)


func _handle_fire(delta: float) -> void:
	if cooldown > 0.0:
		return
	if not volley_active:
		_begin_volley()
		return
	if not volley_firing:
		tell_elapsed += delta
		volley_timer -= delta
		_update_fan_telegraph()
		if volley_timer <= 0.0:
			volley_firing = true
			_hide_fan_telegraph()
			_fire_volley_shot()
		return
	volley_timer -= delta
	if volley_timer <= 0.0:
		_fire_volley_shot()


func _begin_volley() -> void:
	if not is_instance_valid(player):
		return
	volley_active = true
	volley_firing = false
	volley_timer = maxf(volley_charge_time, 0.1)
	volley_index = 0
	volley_center = _aim_direction(_muzzle_spawn()).normalized()
	if volley_center.length_squared() < 0.01:
		volley_center = Vector3(facing, 0.0, 0.0)
	tell_elapsed = 0.0
	_update_fan_telegraph()


func _fire_volley_shot() -> void:
	var count := maxi(volley_bullets, 1)
	var angle := _fan_angle(volley_index, count)
	var direction := Vector3(cos(angle), sin(angle), 0.0)
	_spawn_fan_bullet(_muzzle_spawn(), direction)
	if volley_index == 0:
		Fx.sfx(get_tree(), "heavy", -11.0, 0.85)
	volley_index += 1
	if volley_index >= count:
		volley_active = false
		volley_firing = false
		cooldown = fire_cooldown
		_hide_fan_telegraph()
	else:
		volley_timer = maxf(volley_gap, 0.04)


func _spawn_fan_bullet(spawn: Vector3, direction: Vector3) -> void:
	if bullet_scene == null:
		return
	var bullet := bullet_scene.instantiate()
	if bullet == null:
		return
	if "direction" in bullet:
		bullet.direction = 1.0 if direction.x >= 0.0 else -1.0
	if "damage" in bullet:
		bullet.damage = bullet_damage
	if "bullet_speed" in bullet:
		bullet.bullet_speed = bullet_speed
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = spawn
	if bullet.has_method("set_aim_direction"):
		bullet.set_aim_direction(direction)


func _fan_angle(index: int, count: int) -> float:
	var t := 0.0 if count <= 1 else float(index) / float(count - 1)
	var orientation := 1.0 if volley_center.x >= 0.0 else -1.0
	var offset := lerpf(0.5, -0.5, t) * deg_to_rad(volley_spread_degrees) * orientation
	return atan2(volley_center.y, volley_center.x) + offset


func _build_fan_telegraph() -> void:
	tell_material = StandardMaterial3D.new()
	tell_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tell_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tell_material.albedo_color = Color(1.0, 0.55, 0.08, 0.35)
	tell_material.emission_enabled = true
	tell_material.emission = Color(1.0, 0.24, 0.02)
	tell_material.emission_energy_multiplier = 1.5
	for _i in range(maxi(volley_bullets, 1)):
		var line := MeshInstance3D.new()
		var beam := BoxMesh.new()
		beam.size = Vector3(1.0, 0.045, 0.03)
		line.mesh = beam
		line.material_override = tell_material
		line.top_level = true
		line.visible = false
		add_child(line)
		tell_lines.append(line)


func _update_fan_telegraph() -> void:
	if tell_lines.is_empty():
		return
	var count := mini(tell_lines.size(), maxi(volley_bullets, 1))
	var pulse := 0.65 + 0.35 * absf(sin(tell_elapsed * 9.0))
	tell_material.albedo_color = Color(1.0, 0.55, 0.08, pulse * 0.4)
	tell_material.emission_energy_multiplier = 1.0 + pulse
	var spawn := _muzzle_spawn()
	for i in range(tell_lines.size()):
		var line := tell_lines[i]
		if i >= count:
			line.visible = false
			continue
		var angle := _fan_angle(i, count)
		var direction := Vector3(cos(angle), sin(angle), 0.0)
		line.global_position = spawn + direction * tell_distance * 0.5
		line.global_rotation = Vector3(0.0, 0.0, angle)
		line.scale = Vector3(tell_distance, 1.0, 1.0)
		line.visible = true


func _hide_fan_telegraph() -> void:
	for line in tell_lines:
		line.visible = false


func _cancel_volley() -> void:
	volley_active = false
	volley_firing = false
	volley_index = 0
	shots_left = 0
	_hide_fan_telegraph()


func _enter_alert(time: float) -> void:
	_cancel_volley()
	super._enter_alert(time)


func _state_search(sees: bool) -> void:
	_cancel_volley()
	super._state_search(sees)


func stun(duration: float) -> void:
	_cancel_volley()
	super.stun(duration)


func apply_knockback(dir: Vector3, force: float) -> void:
	_cancel_volley()
	super.apply_knockback(dir, force)


func take_damage(amount: int) -> void:
	if volley_active:
		_cancel_volley()
		cooldown = maxf(cooldown, 0.4)
	super.take_damage(amount)
