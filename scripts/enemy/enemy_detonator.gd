extends "res://scripts/enemy/enemy.gd"
# DETONADOR: nao atira. O corpo e a arma.
# Corre ate ao player e, ao chegar perto, arma um pavio curto (beep + pulso).
# Qualquer morte explode (NEUTRAL: fere player, inimigos, barris e o refem).
# Empurrar com knockback antes do tiro fatal muda ONDE explode.
# O pulso eletrico pausa o pavio (nao apaga): da tempo de fugir.
# Cair no abismo nao explode (kill_y do pai elimina em silencio).

@export var charge_speed_mul: float = 1.35
@export var fuse_range: float = 2.2
@export var fuse_time: float = 0.85
@export var blast_radius: float = 2.7
@export var blast_damage: int = 70
@export var hop_speed: float = 6.2

var fusing: bool = false
var fuse_left: float = 0.0
var exploded: bool = false
var beep_timer: float = 0.0
var _mesh_scale: Vector3 = Vector3.ONE


func _ready() -> void:
	super._ready()
	if mesh:
		_mesh_scale = mesh.scale


func _physics_process(delta: float) -> void:
	if fusing and not dead and not exploded:
		if stun_timer <= 0.0:
			fuse_left -= delta
			beep_timer -= delta
			if beep_timer <= 0.0:
				beep_timer = clampf(fuse_left * 0.28, 0.07, 0.22)
				Fx.sfx(get_tree(), "hit", -10.0, lerpf(1.6, 0.9, clampf(fuse_left / fuse_time, 0.0, 1.0)))
			if fuse_left <= 0.0:
				_die()
				return
	super._physics_process(delta)
	_update_fuse_visual()


func _enter_alert(time: float) -> void:
	super._enter_alert(time)
	if is_on_floor():
		velocity.y = hop_speed * 0.4


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		state = State.IDLE
		return
	var dx := player.global_position.x - global_position.x
	var dist := absf(dx)
	var dir := facing
	if absf(dx) > 0.05:
		dir = signf(dx)
	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
		if not fusing and lost_timer >= lose_sight_time:
			state = State.SEARCH
			velocity.x = 0.0
			return
	_face_player()
	shots_left = 0
	if sees and dist <= fuse_range and stun_timer <= 0.0:
		_arm()
	if sees or fusing:
		_rush(dir)
	else:
		var sx := last_seen_x - global_position.x
		_rush(signf(sx) if absf(sx) > 0.3 else 0.0)


func _state_search(sees: bool) -> void:
	if fusing and is_instance_valid(player):
		state = State.COMBAT
		return
	super._state_search(sees)


func _handle_fire(_delta: float) -> void:
	shots_left = 0


func _try_throw_grenade(_dist: float, _sees: bool) -> void:
	pass


func _arm() -> void:
	if fusing or dead or exploded:
		return
	fusing = true
	fuse_left = fuse_time
	beep_timer = 0.0
	if is_on_floor():
		velocity.y = maxf(velocity.y, hop_speed * 0.55)


func _rush(dir: float) -> void:
	if dir == 0.0:
		velocity.x = 0.0
		return
	if is_on_floor() and _edge_ahead(dir):
		velocity.x = 0.0
		return
	var mul := 1.18 if fusing else 1.0
	velocity.x = dir * move_speed * charge_speed_mul * mul


func _edge_ahead(dir: float) -> bool:
	var from := global_position + Vector3(dir * 0.65, 0.35, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -1.5, 0.0))
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func take_damage(amount: int) -> void:
	if exploded:
		return
	var was_fusing := fusing
	super.take_damage(amount)
	if dead or exploded:
		return
	if was_fusing:
		# tiro no pavio apressa a explosao — ou empurras, ou rebentas ja
		fuse_left = minf(fuse_left, 0.32)
		return
	if not is_instance_valid(player):
		return
	var dist := absf(player.global_position.x - global_position.x)
	if dist <= fuse_range * 1.6 or health <= 10:
		_arm()


func _die() -> void:
	if exploded:
		return
	exploded = true
	fusing = false
	if mesh:
		mesh.scale = _mesh_scale
	Explosion.detonate(
		get_tree(),
		global_position + Vector3(0.0, 0.75, 0.0),
		blast_radius,
		blast_damage,
		Explosion.NEUTRAL,
		[self]
	)
	super._die()


func _update_fuse_visual() -> void:
	if dead or exploded:
		return
	if not fusing:
		if mesh:
			mesh.scale = _mesh_scale
		return
	if mesh:
		var k := 1.0 + 0.2 * absf(sin((fuse_time - fuse_left) * 26.0))
		mesh.scale = _mesh_scale * k
	if alert_mark:
		alert_mark.text = "!"
		alert_mark.modulate = Color(1.0, 0.2, 0.05)
		alert_mark.visible = true
