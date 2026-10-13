extends "res://scripts/enemy/enemy.gd"
# TATICO v2: herda tudo do enemy.gd.
#  - Nunca fica parado: faz strafe imprevisivel e saltinhos enquanto atira.
#  - Cobertura/emboscada: esconde-se (muro, teto, plataforma), espreita e dispara.
#  - Mira com antecipacao; se o player esta num angulo fora do cone de tiro, reposiciona-se.
#  - Desvia de balas do player (saltando) e foge de granadas do player.
#  - Nao gasta tiros no domo do pulso eletrico.
#  - Fica mais rapido e agressivo com pouca vida (furia).
#  - Esquadrao: alerta aliados proximos; mantem distancia dos aliados.
#  - Nunca sai do bordo das plataformas.

enum Tac { OPEN, TO_COVER, HOLD, PEEK }

@export var lead_aim: bool = true
@export var call_radius: float = 9.0
@export var dodge_chance: float = 0.75
@export var dodge_cooldown: float = 1.1
@export var jump_speed: float = 7.5
@export var cover_radius: float = 6.0
@export var cover_health_frac: float = 0.67
@export var cover_after_burst: float = 0.35
@export var hold_time_min: float = 0.7
@export var hold_time_max: float = 1.4
@export var peek_time: float = 1.6
@export var panic_range: float = 2.4
@export var strafe_speed_mul: float = 0.75
# furia: abaixo desta fracao de vida fica mais rapido e dispara mais depressa
@export var rage_health_frac: float = 0.5
@export var rage_cooldown_mul: float = 0.65
@export var rage_speed_mul: float = 1.3
@export var grenade_flee_radius: float = 6.0
@export var ally_spacing: float = 1.3
@export var scan_interval: float = 0.05

var tac: int = Tac.OPEN
var tac_timer: float = 0.0
var cover_x: float = 0.0
var think_timer: float = 0.0
var dodge_timer: float = 0.0
var hop_timer: float = 0.0
var want_cover: bool = false
var strafe_dir: float = 1.0
var strafe_timer: float = 0.0
var scan_timer: float = 0.0
var flee_timer: float = 0.0
var flee_dir: float = 1.0


func _ready() -> void:
	super._ready()
	strafe_dir = 1.0 if randf() < 0.5 else -1.0


func _physics_process(delta: float) -> void:
	dodge_timer = maxf(dodge_timer - delta, 0.0)
	hop_timer = maxf(hop_timer - delta, 0.0)
	think_timer = maxf(think_timer - delta, 0.0)
	flee_timer = maxf(flee_timer - delta, 0.0)
	_scan_threats(delta)
	super._physics_process(delta)


func _raging() -> bool:
	return float(health) / float(maxi(max_health, 1)) <= rage_health_frac


func _spd() -> float:
	return move_speed * (rage_speed_mul if _raging() else 1.0)


func _next_cooldown() -> float:
	return fire_cooldown * randf_range(0.75, 1.3) * (rage_cooldown_mul if _raging() else 1.0)


# ---------------------------------------------------------------- estados

func _enter_alert(time: float) -> void:
	super._enter_alert(time)
	tac = Tac.OPEN
	want_cover = false
	if is_instance_valid(player):
		last_seen_x = player.global_position.x
	_squad_call()


func _state_search(sees: bool) -> void:
	if sees:
		lost_timer = 0.0
		tac = Tac.OPEN
		state = State.COMBAT
		return
	var dx := last_seen_x - global_position.x
	if absf(dx) < 0.3:
		velocity.x = 0.0
		home_x = global_position.x
		state = State.IDLE
		return
	facing = signf(dx)
	_move(facing, _spd())


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		state = State.IDLE
		return
	var dx := player.global_position.x - global_position.x
	var dist := absf(dx)
	var dir := signf(dx)
	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
	_face_player()
	# granada do player a caminho: foge (tem prioridade sobre tudo, mas continua a atirar)
	if flee_timer > 0.0:
		_move(flee_dir, _spd() * 1.6)
		if sees and dist <= attack_range and not _player_shielded():
			_handle_fire(delta)
		return
	if want_cover and (tac == Tac.OPEN or tac == Tac.PEEK):
		want_cover = false
		_begin_cover()
	match tac:
		Tac.OPEN:
			_tac_open(delta, sees, dist, dir)
		Tac.TO_COVER:
			_tac_to_cover(delta, sees, dist, dir)
		Tac.HOLD:
			_tac_hold(delta, sees, dist, dir)
		Tac.PEEK:
			_tac_peek(delta, sees, dist, dir)


func _tac_open(delta: float, sees: bool, dist: float, dir: float) -> void:
	if not sees:
		shots_left = 0
		if lost_timer >= lose_sight_time:
			state = State.SEARCH
			return
		# sem linha de visao: se o ponto atual ja esconde, emboscada
		want_cover = true
	var lo := preferred_range - range_tolerance
	var hi := preferred_range + range_tolerance
	if dist > hi:
		_move(dir, _spd())
	elif dist < lo:
		_move(-dir, _spd())
		if dist < panic_range:
			_evasive_hop(dir)
	elif sees and _too_steep() and dist < attack_range - 0.5:
		# player em angulo fora do cone de tiro: afasta-se para o poder acertar
		_move(-dir, _spd())
	else:
		_strafe(delta)
	if sees and dist <= attack_range:
		if _player_shielded():
			shots_left = 0
			want_cover = true
		else:
			var before := shots_left
			_handle_fire(delta)
			if before > 0 and shots_left == 0:
				cooldown = _next_cooldown()
				if randf() < cover_after_burst:
					think_timer = 0.0
					want_cover = true
	_try_throw_grenade(dist, sees or lost_timer < 1.5)


# anda de um lado para o outro e salta de vez em quando: alvo dificil de acertar
func _strafe(delta: float) -> void:
	strafe_timer -= delta
	if strafe_timer <= 0.0:
		strafe_timer = randf_range(0.5, 1.4)
		strafe_dir = 1.0 if randf() < 0.5 else -1.0
		if randf() < 0.2 and is_on_floor() and hop_timer <= 0.0:
			hop_timer = 1.0
			velocity.y = jump_speed * 0.75
	if is_on_wall() or _ally_near(strafe_dir):
		strafe_dir = -strafe_dir
	_move(strafe_dir, _spd() * strafe_speed_mul)


func _too_steep() -> bool:
	if not is_instance_valid(player):
		return false
	var to := AutoAim.aim_point(player) - _muzzle_spawn()
	var ang := rad_to_deg(atan2(absf(to.y), maxf(absf(to.x), 0.01)))
	return ang > aim_max_angle * 0.85


func _ally_near(dirx: float) -> bool:
	for n in get_tree().get_nodes_in_group("enemy"):
		if n == self or not (n is Node3D):
			continue
		var ox: float = (n as Node3D).global_position.x - global_position.x
		if absf(ox) < ally_spacing and signf(ox) == signf(dirx) \
				and absf((n as Node3D).global_position.y - global_position.y) < 1.5:
			return true
	return false


func _tac_to_cover(delta: float, sees: bool, dist: float, dir: float) -> void:
	tac_timer -= delta
	if tac_timer <= 0.0:
		tac = Tac.OPEN
		return
	var dxc := cover_x - global_position.x
	if absf(dxc) < 0.25:
		velocity.x = 0.0
		shots_left = 0
		tac = Tac.HOLD
		tac_timer = randf_range(hold_time_min, hold_time_max)
		return
	_move(signf(dxc), _spd() * 1.35)
	if sees and dist <= attack_range and signf(dxc) != dir and not _player_shielded():
		_handle_fire(delta)


func _tac_hold(delta: float, sees: bool, dist: float, _dir: float) -> void:
	velocity.x = 0.0
	shots_left = 0
	tac_timer -= delta
	if sees:
		tac = Tac.OPEN
		think_timer = 0.0
		want_cover = true
		return
	_try_throw_grenade(dist, lost_timer < 2.5)
	if tac_timer <= 0.0:
		tac = Tac.PEEK
		tac_timer = peek_time
		cooldown = minf(cooldown, 0.15)


func _tac_peek(delta: float, sees: bool, dist: float, dir: float) -> void:
	tac_timer -= delta
	if sees and dist <= attack_range:
		velocity.x = 0.0
		if _player_shielded():
			shots_left = 0
			tac = Tac.OPEN
			want_cover = true
			return
		var before := shots_left
		_handle_fire(delta)
		if before > 0 and shots_left == 0:
			cooldown = _next_cooldown()
			tac = Tac.OPEN
			think_timer = 0.0
			want_cover = true
		return
	if tac_timer <= 0.0:
		tac = Tac.OPEN
		return
	_move(dir, _spd())
	if is_on_wall() and is_on_floor() and hop_timer <= 0.0:
		hop_timer = 1.0
		velocity.y = jump_speed


# ---------------------------------------------------------------- cobertura

func _begin_cover() -> void:
	if think_timer > 0.0:
		return
	think_timer = 1.2
	var x := _find_cover()
	if is_nan(x):
		think_timer = 2.0
		return
	cover_x = x
	tac = Tac.TO_COVER
	tac_timer = 3.0
	shots_left = 0


# x do ponto mais proximo que o player nao ve, com chao por baixo e alcancavel a pe.
func _find_cover() -> float:
	var ex := _ray_excludes()
	var y := global_position.y
	var from_p: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
	var self_chest := Vector3(global_position.x, y + 1.0, locked_z)
	var best := NAN
	var best_d := 1.0e9
	var n := int(cover_radius)
	for i in range(-n, n + 1):
		var d := absf(float(i))
		if d >= best_d:
			continue
		var x := global_position.x + float(i)
		var p := Vector3(x, y + 1.0, locked_z)
		if not _ray_hits(from_p, p, ex):
			continue
		if not _ray_hits(Vector3(x, y + 0.4, locked_z), Vector3(x, y - 1.2, locked_z), ex):
			continue
		if _ray_hits(self_chest, p, ex):
			continue
		if _ray_hits(self_chest - Vector3(0.0, 0.7, 0.0), p - Vector3(0.0, 0.7, 0.0), ex):
			continue
		best = x
		best_d = d
	return best


func _ray_excludes() -> Array[RID]:
	var ex: Array[RID] = [get_rid()]
	if player is CollisionObject3D:
		ex.append((player as CollisionObject3D).get_rid())
	for grp in ["enemy", "explosive", "hostage"]:
		for n in get_tree().get_nodes_in_group(grp):
			if n != self and n is CollisionObject3D:
				ex.append((n as CollisionObject3D).get_rid())
	return ex


func _ray_hits(a: Vector3, b: Vector3, ex: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = ex
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ---------------------------------------------------------------- movimento

func _move(dir: float, speed: float) -> void:
	if dir == 0.0:
		velocity.x = 0.0
		return
	if is_on_floor() and _edge_ahead(dir):
		velocity.x = 0.0
		return
	velocity.x = dir * speed


func _edge_ahead(dir: float) -> bool:
	var from := global_position + Vector3(dir * 0.7, 0.4, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -1.6, 0.0))
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _evasive_hop(dir: float) -> void:
	if hop_timer > 0.0 or not is_on_floor() or _edge_ahead(-dir):
		return
	hop_timer = 2.5
	velocity.y = jump_speed
	velocity.x = -dir * move_speed * 1.8


# ---------------------------------------------------------------- mira

func _aim_direction(spawn: Vector3) -> Vector3:
	var fallback := Vector3(facing, 0.0, 0.0)
	if not aim_at_player or not is_instance_valid(player):
		return fallback
	var target: Vector3 = AutoAim.aim_point(player)
	if lead_aim and not hitscan and "velocity" in player:
		var pv: Vector3 = player.velocity
		var t := clampf(spawn.distance_to(target) / maxf(bullet_speed, 1.0), 0.0, 0.6)
		target.x += pv.x * t * 0.85
	var to := target - spawn
	to.z = 0.0
	if to.x * facing <= 0.0 or to.length() < 0.01:
		return fallback
	if rad_to_deg(fallback.angle_to(to)) > aim_max_angle:
		return fallback
	return to.normalized()


func _player_shielded() -> bool:
	if not is_instance_valid(player) or not player.has_method("shield_block_point"):
		return false
	var spawn := _muzzle_spawn()
	var dir := _aim_direction(spawn)
	return player.shield_block_point(spawn, spawn + dir * vision_range) != null


# ---------------------------------------------------------------- reacoes

func take_damage(amount: int) -> void:
	super.take_damage(amount)
	if dead:
		return
	if state == State.COMBAT and float(health) / float(maxi(max_health, 1)) <= cover_health_frac:
		want_cover = true


func _squad_call() -> void:
	for n in get_tree().get_nodes_in_group("enemy"):
		if n == self or not is_instance_valid(n) or not (n is Node3D):
			continue
		if not ("state" in n) or not ("dead" in n) or n.dead:
			continue
		if "hitscan" in n and n.hitscan:
			continue
		if n.state != State.IDLE and n.state != State.SEARCH:
			continue
		if absf((n as Node3D).global_position.x - global_position.x) > call_radius:
			continue
		n.last_seen_x = last_seen_x
		n._enter_alert(n.reaction_time + randf_range(0.0, 0.3))


# Sensor por varrimento (sem depender de camadas de colisao): olha os filhos
# da cena a ~20 Hz, so balas do player e granadas do player perto de mim.
func _scan_threats(delta: float) -> void:
	scan_timer -= delta
	if scan_timer > 0.0 or state != State.COMBAT or dead:
		return
	scan_timer = scan_interval
	var scene := get_tree().current_scene
	if scene == null:
		return
	for n in scene.get_children():
		if not (n is Node3D) or n == self:
			continue
		var p := (n as Node3D).global_position
		if absf(p.x - global_position.x) > grenade_flee_radius:
			continue
		if n is Area3D and _is_player_bullet(n as Area3D):
			_consider_bullet(n as Area3D)
		elif n is RigidBody3D and _is_hostile_grenade(n):
			_consider_grenade(n as Node3D)


func _consider_bullet(b: Area3D) -> void:
	if dodge_timer > 0.0 or stun_timer > 0.0 or knock_timer > 0.0:
		return
	if not is_on_floor() or tac == Tac.HOLD or not is_instance_valid(player):
		return
	var bp := b.global_position
	var dx := bp.x - global_position.x
	if absf(dx) > 4.2 or absf(dx) < 0.15:
		return
	if bp.y > global_position.y + 2.0 or bp.y < global_position.y - 0.2:
		return
	var side := signf(player.global_position.x - global_position.x)
	if side != 0.0 and signf(dx) != side:
		return
	if randf() > dodge_chance:
		dodge_timer = 0.3
		return
	dodge_timer = dodge_cooldown
	velocity.y = jump_speed


func _consider_grenade(g: Node3D) -> void:
	var gx := g.global_position.x - global_position.x
	if absf(g.global_position.y - global_position.y) > 4.0:
		return
	flee_timer = 1.2
	flee_dir = -signf(gx) if gx != 0.0 else (1.0 if randf() < 0.5 else -1.0)
	if absf(gx) < 2.5 and is_on_floor() and hop_timer <= 0.0:
		hop_timer = 1.0
		velocity.y = jump_speed * 0.8


func _is_player_bullet(area: Area3D) -> bool:
	if area.is_in_group("player_bullet"):
		return true
	var s: Script = area.get_script()
	return s != null and s.resource_path.ends_with("/bullet/bullet.gd")


func _is_hostile_grenade(n: Node) -> bool:
	var s: Script = n.get_script()
	if s == null or not s.resource_path.ends_with("/grenade.gd"):
		return false
	if "source" in n:
		return n.source != Explosion.ENEMY
	return true
