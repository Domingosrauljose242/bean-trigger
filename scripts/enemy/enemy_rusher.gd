extends "res://scripts/enemy/enemy.gd"
# Rusher (Perseguidor): baseado no gunner, mas rapido e agressivo de perto.
# Exports PROPRIOS (nao dependem de valores gravados na cena).
#  - Parado (ou patrulha curta) ate ver o player.
#  - Viu: ALERT -> COMBAT. Corre atras e cola ate approach_range.
#  - Longe (> catchup_dist) ganha um impulso de velocidade para fechar a distancia.
#  - Tiros simples e rapidos, mais fracos em pressao que o gunner.
#  - Se o player passa por ele, vira e continua a perseguir.
#  - Perdeu de vista: segue ate onde viu por chase_grace s; depois volta a
#    ficar parado/patrulhar ali (sem SEARCH).
#  - Desce de plataformas para perseguir, mas nao salta para o abismo.

@export var chase_speed: float = 6.0
# acima desta distancia ganha catchup_mult x velocidade
@export var catchup_dist: float = 7.0
@export var catchup_mult: float = 1.25
@export var sight_range: float = 12.0
@export var fire_range: float = 8.0
@export var approach_range: float = 2.5
@export var chase_grace: float = 1.5
@export var avoid_ledges: bool = true
@export var max_drop: float = 7.0
# disparo proprio: 1 tiro rapido de cada vez
@export var shots_per_burst: int = 1
@export var burst_gap: float = 0.1
@export var rest_time: float = 1.2
# imprime o estado a cada 0.5 s no painel Output
@export var debug_log: bool = false

var _dbg_t: float = 0.0
var _why: String = ""


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if debug_log and not dead:
		_dbg_t -= delta
		if _dbg_t <= 0.0:
			_dbg_t = 0.5
			var d := -1.0
			if is_instance_valid(player):
				d = absf(player.global_position.x - global_position.x)
			print("[RUSHER] ", State.keys()[state], " sees=", sees_player,
				" dist=", snappedf(d, 0.1), " vel.x=", snappedf(velocity.x, 0.1),
				" why=", _why, " knock=", snappedf(knock_timer, 0.01),
				" wall=", is_on_wall(), " floor=", is_on_floor())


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
		if dist > approach_range:
			var spd := chase_speed
			if dist > catchup_dist:
				spd *= catchup_mult
			_walk(signf(dx), spd)
		else:
			_why = "perto"
			velocity.x = 0.0
		if dist <= fire_range:
			_handle_fire(delta)
		return

	lost_timer += delta
	shots_left = 0
	if lost_timer >= chase_grace:
		_give_up()
		return
	var to_last := last_seen_x - global_position.x
	if absf(to_last) > 0.3:
		facing = signf(to_last)
		_walk(facing, chase_speed)
	else:
		_why = "chegou"
		velocity.x = 0.0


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


func _walk(dir: float, spd: float) -> void:
	if avoid_ledges and is_on_floor() and not _ground_ahead(dir):
		_why = "abismo"
		velocity.x = 0.0
		return
	_why = ""
	velocity.x = dir * spd


func _ground_ahead(dir: float) -> bool:
	var from := global_position + Vector3(dir * 0.6, 0.3, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -max_drop, 0.0))
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _give_up() -> void:
	velocity.x = 0.0
	home_x = global_position.x
	state = State.IDLE


func _state_search(_sees: bool) -> void:
	_give_up()
