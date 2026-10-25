extends "res://scripts/enemy/enemy.gd"
# Lancador de misseis: mantem distancia e dispara misseis retos e rapidos.
#  - O missil sai na direcao do player (mira no momento do disparo) e EXPLODE
#    ao toca-lo (ver enemy_missile.gd). Nao persegue.
#  - Ate max_missiles no ar ao mesmo tempo; novo lancamento a cada missile_cooldown.
#  - Matar o lancador apaga os misseis que ainda estao no ar (sem explodir).
#  - Pulso eletrico apaga os misseis que entram no domo e atordoa o lancador.
#  - Nao cai de bordas.

@export_group("Missil")
@export var missile_scene: PackedScene
@export var missile_cooldown: float = 3.2
@export var max_missiles: int = 2
@export var missile_speed: float = 16.0
@export var missile_damage: int = 50
@export var missile_blast_radius: float = 2.2
@export var missile_lifetime: float = 2.5
@export var max_drop: float = 7.0

@export_group("Curto alcance")
# Com o player a menos de close_range o lancador fica mais perigoso: dispara mais
# depressa e o missil bate mais forte e com explosao maior. Empurra o player para
# o longo alcance (onde vale os valores base acima).
@export var close_range: float = 5.0
@export var close_cooldown_mult: float = 0.65
@export var close_damage_mult: float = 1.3
@export var close_blast_mult: float = 1.3

var missile_timer: float = 0.0
var _missiles: Array[Node] = []


func _ready() -> void:
	super._ready()
	if missile_scene == null:
		missile_scene = load("res://scenes/enemy/enemy_missile.tscn")
	# o primeiro missil nao sai logo ao ver o player
	missile_timer = missile_cooldown * 0.5


func _physics_process(delta: float) -> void:
	missile_timer = maxf(missile_timer - delta, 0.0)
	super._physics_process(delta)


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		state = State.IDLE
		return

	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
		if lost_timer >= lose_sight_time:
			state = State.SEARCH
			return

	_face_player()
	var dx: float = player.global_position.x - global_position.x
	var dist: float = absf(dx)
	var dir: float = signf(dx)
	if dir == 0.0:
		dir = facing

	if dist > preferred_range + range_tolerance:
		_safe_move(dir, move_speed)
	elif dist < preferred_range - range_tolerance:
		_safe_move(-dir, move_speed)
	else:
		velocity.x = 0.0

	if sees and dist <= attack_range and missile_timer <= 0.0 and _missiles_in_air() < max_missiles:
		_launch_missile()


func _missiles_in_air() -> int:
	var alive: Array[Node] = []
	for m in _missiles:
		if is_instance_valid(m) and not m.is_queued_for_deletion():
			alive.append(m)
	_missiles = alive
	return _missiles.size()


func _launch_missile() -> void:
	if missile_scene == null:
		return
	var m = missile_scene.instantiate()
	var spawn: Vector3 = _muzzle_spawn()
	var close: bool = is_instance_valid(player) and absf(player.global_position.x - global_position.x) <= close_range
	m.dir = _aim_direction(spawn)
	m.locked_z = locked_z
	m.missile_speed = missile_speed
	m.damage = int(round(missile_damage * (close_damage_mult if close else 1.0)))
	m.blast_radius = missile_blast_radius * (close_blast_mult if close else 1.0)
	m.lifetime = missile_lifetime
	get_tree().current_scene.add_child(m)
	m.global_position = spawn
	_missiles.append(m)
	missile_timer = missile_cooldown * (close_cooldown_mult if close else 1.0)
	Fx.sfx(get_tree(), "heavy", -8.0, 1.2)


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


# Morto o lancador, os misseis ainda no ar desaparecem (sem explosao).
func _die() -> void:
	for m in _missiles:
		if is_instance_valid(m) and not m.is_queued_for_deletion():
			Fx.spark(get_tree(), (m as Node3D).global_position)
			m.queue_free()
	_missiles.clear()
	super._die()
