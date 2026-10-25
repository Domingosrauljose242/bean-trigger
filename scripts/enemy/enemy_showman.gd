extends "res://scripts/enemy/enemy.gd"
# ATIRADOR DE TRUQUES (Showman): pistoleiro de revolver, cheio de pose.
#  - Revolver de 6 tiros. Cada ataque: GIRA a arma (aviso visual, ~0,7 s) e
#    dispara um leque rapido de 3 tiros. Os tiros QUICAM uma vez no chao/parede.
#  - Gastou os 6 tiros: recarrega, parado, com a arma apontada para baixo
#    (janela para o player o atacar).
#  - Cambalhota: leva dano (ou o player chega perto) -> salta para tras de costas,
#    com cooldown. Acertar nele enquanto gira a arma cancela o ataque.
#  - Sem linhas de mira: o aviso e o corpo (arma a girar), nao um risco no chao.

enum Duel { READY, TWIRL, FAN, RELOAD, FLIP }

@export_group("Revolver")
@export var cylinder_size: int = 6
@export var fan_shots: int = 3
@export var fan_gap: float = 0.11
# abertura total do leque (graus); os tiros baixos quicam no chao
@export var fan_spread_degrees: float = 20.0
@export var bullet_bounces: int = 1
# tempo a girar a arma antes de disparar (o aviso do ataque)
@export var twirl_time: float = 0.7
@export var reload_time: float = 1.8

@export_group("Cambalhota")
@export var flip_jump: float = 5.0
@export var flip_speed: float = 5.0
@export var flip_cooldown_time: float = 3.0
# se o player chegar mais perto que isto, tenta afastar-se com uma cambalhota
@export var flip_close_range: float = 2.4

var duel: int = Duel.READY
var rounds_left: int = 6
var phase_timer: float = 0.0
var fan_index: int = 0
var flip_cd: float = 0.0
var flip_elapsed: float = 0.0
var flip_duration: float = 0.5
var flip_dir: float = 1.0
var flip_facing: float = 1.0
var mesh_base_rot_z: float = 0.0
var gun_root: Node3D
var twirl_angle: float = 0.0
var gun_kick: float = 0.0
var _gun_angle: float = 0.0


func _ready() -> void:
	super._ready()
	rounds_left = cylinder_size
	if mesh:
		mesh_base_rot_z = mesh.rotation.z
	_build_gun()


func _physics_process(delta: float) -> void:
	flip_cd = maxf(flip_cd - delta, 0.0)
	gun_kick = maxf(gun_kick - delta * 3.0, 0.0)
	# a recarga corre sempre (tambem fora de combate)
	if duel == Duel.RELOAD and not dead:
		phase_timer -= delta
		if phase_timer <= 0.0:
			rounds_left = cylinder_size
			duel = Duel.READY
			cooldown = maxf(cooldown, 0.3)
	super._physics_process(delta)
	if not dead:
		_update_gun(delta)


# ---------------------------------------------------------------- combate

func _state_combat(delta: float, sees: bool) -> void:
	if duel == Duel.FLIP:
		_flip_step(delta)
		return
	if is_instance_valid(player):
		var dist := absf(player.global_position.x - global_position.x)
		if (duel == Duel.TWIRL or duel == Duel.FAN) and (not sees or dist > attack_range):
			_cancel_attack()
		elif sees and dist < flip_close_range and stun_timer <= 0.0 and _start_flip():
			return
	super._state_combat(delta, sees)


func _handle_fire(delta: float) -> void:
	match duel:
		Duel.READY:
			if cooldown <= 0.0 and rounds_left > 0:
				_begin_twirl()
		Duel.TWIRL:
			velocity.x = 0.0
			phase_timer -= delta
			if phase_timer <= 0.0:
				duel = Duel.FAN
				fan_index = 0
				phase_timer = 0.0
		Duel.FAN:
			velocity.x = 0.0
			phase_timer -= delta
			if phase_timer <= 0.0:
				_fire_fan_shot()
				fan_index += 1
				rounds_left -= 1
				if fan_index >= fan_shots or rounds_left <= 0:
					_end_fan()
				else:
					phase_timer = fan_gap
		Duel.RELOAD:
			velocity.x = 0.0


func _begin_twirl() -> void:
	duel = Duel.TWIRL
	phase_timer = twirl_time
	twirl_angle = _gun_angle
	Fx.sfx(get_tree(), "swing", -8.0, 1.2)


func _end_fan() -> void:
	cooldown = fire_cooldown
	if rounds_left <= 0:
		_begin_reload()
	else:
		duel = Duel.READY


func _begin_reload() -> void:
	duel = Duel.RELOAD
	phase_timer = reload_time
	Fx.sfx(get_tree(), "reload", -8.0)


func _cancel_attack() -> void:
	if duel == Duel.TWIRL or duel == Duel.FAN:
		duel = Duel.READY
	fan_index = 0
	shots_left = 0


func _fire_fan_shot() -> void:
	if bullet_scene == null:
		return
	var spawn := _muzzle_spawn()
	var center := _aim_direction(spawn)
	if center.length_squared() < 0.01:
		center = Vector3(facing, 0.0, 0.0)
	var count := maxi(fan_shots, 1)
	var t := 0.5 if count <= 1 else float(fan_index) / float(count - 1)
	var offset := lerpf(-0.5, 0.5, t) * deg_to_rad(fan_spread_degrees)
	var dir := center.normalized().rotated(Vector3.BACK, offset)
	var bullet := bullet_scene.instantiate()
	if bullet == null:
		return
	if "damage" in bullet:
		bullet.damage = bullet_damage
	if "bullet_speed" in bullet:
		bullet.bullet_speed = bullet_speed
	if "max_bounces" in bullet:
		bullet.max_bounces = bullet_bounces
	if "direction" in bullet:
		bullet.direction = 1.0 if dir.x >= 0.0 else -1.0
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = spawn
	if bullet.has_method("set_aim_direction"):
		bullet.set_aim_direction(dir)
	Fx.muzzle_flash(get_tree(), spawn)
	Fx.sfx(get_tree(), "shot", -12.0, 0.85)
	gun_kick = 0.35


# ---------------------------------------------------------------- cambalhota

# Salto para tras (longe do player) com rotacao completa do corpo.
# So acontece se houver chao e espaco livre; senao devolve false.
func _start_flip() -> bool:
	if not is_instance_valid(player) or duel == Duel.FLIP or flip_cd > 0.0 or not is_on_floor():
		return false
	var away := -signf(player.global_position.x - global_position.x)
	if away == 0.0:
		away = -facing
	if not _floor_at(away * 1.5) or not _floor_at(away * 3.0) or _wall_ahead(away):
		return false
	duel = Duel.FLIP
	shots_left = 0
	fan_index = 0
	flip_dir = away
	flip_facing = facing
	flip_elapsed = 0.0
	flip_duration = clampf(2.0 * flip_jump / maxf(gravity, 1.0), 0.3, 1.0)
	flip_cd = flip_cooldown_time
	velocity.y = flip_jump
	velocity.x = away * flip_speed
	Fx.sfx(get_tree(), "swing", -10.0, 1.4)
	return true


func _flip_step(delta: float) -> void:
	flip_elapsed += delta
	velocity.x = flip_dir * flip_speed
	if mesh:
		# de costas: a cabeca vai para tras (oposto ao lado para onde olha)
		mesh.rotation.z = mesh_base_rot_z + flip_facing * TAU * clampf(flip_elapsed / flip_duration, 0.0, 1.0)
	if (flip_elapsed >= 0.15 and is_on_floor()) or flip_elapsed > flip_duration + 0.4:
		_end_flip()


func _end_flip() -> void:
	if duel != Duel.FLIP:
		return
	duel = Duel.READY
	velocity.x = 0.0
	if mesh:
		mesh.rotation.z = mesh_base_rot_z
	cooldown = maxf(cooldown, 0.35)


func _floor_at(dx: float) -> bool:
	var from := global_position + Vector3(dx, 0.4, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -2.4, 0.0))
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _wall_ahead(dirx: float) -> bool:
	var from := global_position + Vector3(0.0, 0.8, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(dirx * 2.0, 0.0, 0.0))
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ---------------------------------------------------------------- reacoes

func take_damage(amount: int) -> void:
	super.take_damage(amount)
	if dead:
		return
	# acertar nele enquanto gira a arma cancela o ataque
	if duel == Duel.TWIRL:
		_cancel_attack()
		cooldown = maxf(cooldown, 0.5)
	if state == State.COMBAT and stun_timer <= 0.0 and duel != Duel.FLIP:
		_start_flip()


func apply_knockback(dir: Vector3, force: float) -> void:
	if duel == Duel.FLIP:
		_end_flip()
	_cancel_attack()
	super.apply_knockback(dir, force)


func stun(duration: float) -> void:
	if duel == Duel.FLIP:
		_end_flip()
	_cancel_attack()
	super.stun(duration)


func _enter_alert(time: float) -> void:
	_cancel_attack()
	super._enter_alert(time)


func _state_search(sees: bool) -> void:
	_cancel_attack()
	super._state_search(sees)


# ---------------------------------------------------------------- visual do revolver

func _build_gun() -> void:
	gun_root = Node3D.new()
	gun_root.name = "Revolver"
	add_child(gun_root)
	# cano, tambor e coronha: formas simples, no estilo de silhuetas do jogo
	_add_gun_part(Vector3(0.45, 0.09, 0.09), Vector3(0.225, 0.0, 0.0), 0.0, Color(0.14, 0.14, 0.18))
	_add_gun_part(Vector3(0.14, 0.17, 0.12), Vector3(0.04, 0.0, 0.0), 0.0, Color(0.8, 0.65, 0.2))
	_add_gun_part(Vector3(0.09, 0.22, 0.09), Vector3(-0.04, -0.13, 0.0), deg_to_rad(15.0), Color(0.35, 0.2, 0.1))


func _add_gun_part(size: Vector3, pos: Vector3, rot_z: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mi.material_override = mat
	mi.position = pos
	mi.rotation.z = rot_z
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gun_root.add_child(mi)


func _update_gun(delta: float) -> void:
	if gun_root == null:
		return
	gun_root.visible = duel != Duel.FLIP
	var y := 1.0
	if muzzle:
		y = muzzle.position.y
	gun_root.position = Vector3(facing * 0.3, y, 0.38)
	var d := Vector3(facing, 0.0, 0.0)
	if is_instance_valid(player):
		d = _aim_direction(_muzzle_spawn())
	_gun_angle = atan2(d.y, d.x)
	var ang := _gun_angle + gun_kick * facing
	var flip_y := facing
	match duel:
		Duel.TWIRL:
			# a girada: varias voltas completas, e o aviso do disparo
			twirl_angle += 26.0 * delta * -facing
			ang = twirl_angle
			flip_y = 1.0
		Duel.RELOAD:
			# arma apontada para baixo, a tremer: janela para o player atacar
			ang = -PI * 0.5 + sin(float(Time.get_ticks_msec()) * 0.03) * 0.08
	gun_root.rotation = Vector3(0.0, 0.0, ang)
	gun_root.scale = Vector3(1.0, flip_y, 1.0)
