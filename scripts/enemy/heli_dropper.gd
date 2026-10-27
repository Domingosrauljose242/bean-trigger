extends Node3D
## Helicoptero largador (nivel 11). Patrulha a arena sozinho (waypoints ao acaso,
## com tendencia a passar por cima do player) a uma altitude propria, por isso dois
## helicopteros podem cruzar-se e sobrevoar um ao outro. Quando o HordeDirector
## pede, pisca a luz de largada e deixa cair um inimigo.
##
## FASE FINAL (start_attack, chamado pelo diretor): desce a altitude de ataque, persegue
## o player por cima e dispara — metralhadora na maior parte das vezes, missil de vez em
## quando (a luz pisca antes). Nesta fase tem vida (max_hp) e leva dano de todas as armas
## do player (take_hit, x normal_damage_mult); o missil (take_missile_hit) e o mais forte.
## Vida a 0: cai a arder e explode no chao com dano em area. Na fase 1 e invulneravel.
## Visual feito em codigo (formas primitivas escuras), sem modelos nem texturas.

signal dropped(enemy: Node)
## emitido quando o ultimo acerto o derruba (o diretor reaproveita a fila de largadas)
signal crashing(heli: Node)

## altitude de patrulha: cada helicoptero usa a sua (alturas diferentes = podem sobrevoar-se)
@export var hover_y: float = 11.5
## limites da arena em x (o helicoptero nao sai daqui)
@export var min_x: float = 3.0
@export var max_x: float = 97.0
@export var patrol_speed: float = 6.0
@export var accel: float = 4.0
## pausa (a pairar) ao chegar a cada waypoint
@export var wait_min: float = 0.4
@export var wait_max: float = 1.8
## probabilidade de o proximo waypoint ser por cima do player (o resto e aleatorio)
@export var player_bias: float = 0.3
## outro helicoptero: serve para NAO voarem juntos (afasta os waypoints) e para o cruzamento ocasional
@export var other_path: NodePath
## distancia minima (em x) a que os waypoints normais ficam do outro helicoptero
@export var separation: float = 16.0
## probabilidade de o proximo voo ser de proposito por cima do outro (sobrevoo)
@export var cross_chance: float = 0.2
@export var bob_amount: float = 0.25
## aviso (luz a piscar) entre o pedido e a largada: da tempo de olhar para cima
@export var telegraph_time: float = 0.7

@export_group("Combate (fase final)")
## altitude em ataque (mais baixo que a patrulha: da para os ver e eles ver-te)
@export var attack_hover_y: float = 8.0
## vida na fase de ataque (na fase 1 e invulneravel)
@export var max_hp: int = 900
## dano de cada missil do player (max_hp / isto = acertos de missil para o derrubar)
@export var missile_hit_damage: int = 300
## multiplicador do dano das outras armas (balas, shotgun, sniper) contra o helicoptero
## (pistola/SMG/pelete = 1 de dano base -> 3 de vida por tiro; sniper 40 -> 120)
@export var normal_damage_mult: float = 3.0
## so ataca com o player a menos disto (em x)
@export var attack_range_x: float = 24.0
## rajada da metralhadora
@export var burst_shots: int = 6
@export var burst_interval: float = 0.11
## aviso (luz a piscar) antes de cada rajada
@export var burst_warmup: float = 0.45
@export var bullet_damage: int = 8
@export var bullet_speed: float = 18.0
@export var bullet_spread_deg: float = 3.5
## pausa entre ataques
@export var attack_gap_min: float = 1.3
@export var attack_gap_max: float = 2.3
## chance de o ataque ser um missil (o resto e rajada)
@export var missile_chance: float = 0.25
@export var missile_windup: float = 0.8
@export var missile_damage: int = 40
@export var missile_speed: float = 14.0
@export var missile_blast_radius: float = 2.2
## em ataque patrulha mais devagar e fica por cima do player
@export var attack_speed_mult: float = 0.7
## queda: explosao no chao (NEUTRAL: fere player, inimigos e barris)
@export var crash_blast_radius: float = 5.0
@export var crash_blast_damage: int = 70

const ROTOR_SPEED := 28.0
const IDLE_GLOW := 0.4
## barra de vida: largura/altura do enchimento (m)
const BAR_W := 4.35
const BAR_H := 0.4
const DARK_COLOR := Color(0.05, 0.05, 0.07)
## layer propria do corpo do helicoptero (bitmask 8 = layer 4): o raycast/Area da bala (mask 1)
## nao o ve, por isso a bala faz uma query propria a esta layer (bullet.gd); o missil e o
## hitscan da sniper (raycast em todas as layers) acertam-no directamente
const HIT_LAYER := 8

## true a partir do primeiro frame da queda (a mira magnetica e o diretor ignoram-no)
var dead: bool = false
var hp: int = 900
var _sfx_cd: float = 0.0

var _player: Node3D
var _t: float = 0.0
var _phase: float = 0.0
var _vx: float = 0.0
var _target_x: float = 0.0
var _wait: float = 0.0
var _face: float = 0.0
var _speed: float = 6.0
var _other: Node3D
var _pending: PackedScene
var _telegraph: float = 0.0
var _tilt: Node3D
var _model: Node3D
var _rotor: Node3D
var _tail_rotor: Node3D
var _beacon_mat: StandardMaterial3D
var _dark_mat: StandardMaterial3D
var _hit_body: StaticBody3D
# ataque
var _attacking: bool = false
var _hover_now: float = 11.5
var _atk_timer: float = 0.0
var _burst_left: int = 0
var _burst_t: float = 0.0
var _warm: float = 0.0
var _windup: float = 0.0
var _bullet_scene: PackedScene
var _missile_scene: PackedScene
# dano / queda
var _flash: float = 0.0
var _smoke_t: float = 0.0
var _crash_vx: float = 0.0
var _crash_vy: float = 0.0
var _spin: float = 0.0
var _trail_t: float = 0.0
# barra de vida (so em ataque): fundo + barra de enchimento proporcional a vida
var _bar_root: Node3D
var _bar_fill: MeshInstance3D
var _bar_fill_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("helicopter")
	hp = max_hp
	_hover_now = hover_y
	_phase = randf() * TAU
	_target_x = global_position.x
	_speed = patrol_speed
	_bullet_scene = load("res://scenes/enemy/enemy_bullet.tscn")
	_missile_scene = load("res://scenes/enemy/enemy_missile.tscn")
	_build_visual()
	_build_hit_body()
	_build_bar()
	_pick_waypoint()


## O diretor pergunta isto antes de pedir uma largada.
func is_free_to_drop() -> bool:
	return _pending == null and not dead


func request_drop(scene: PackedScene) -> void:
	_pending = scene
	_telegraph = telegraph_time


## Fase final: passa a atacar o player e mostra a barra de vida.
func start_attack() -> void:
	if dead or _attacking:
		return
	_attacking = true
	_atk_timer = randf_range(0.9, 1.6)
	_bar_root.visible = true
	_refresh_bar()
	_wait = 0.0
	_pick_waypoint()


## true se o tiro normal/sniper do player o fere (so na fase de ataque; antes atravessa-o)
func is_vulnerable() -> bool:
	return _attacking and not dead


## Atalho para o hitscan da sniper (que chama take_damage nos alvos).
func take_damage(amount: int) -> void:
	take_hit(amount)


## Balas normais, shotgun e sniper do player. So ferem na fase de ataque: devolve true se o
## tiro foi absorvido (quem dispara gasta a bala); false = invulneravel, o tiro atravessa-o.
func take_hit(amount: int) -> bool:
	if dead or not _attacking:
		return false
	_apply_damage(maxi(int(round(float(amount) * normal_damage_mult)), 1), false)
	return true


## Chamado pelo missil do player (funciona sempre). Tira missile_hit_damage de vida.
func take_missile_hit() -> void:
	if dead:
		return
	_apply_damage(missile_hit_damage, true)


func _apply_damage(amount: int, heavy: bool) -> void:
	hp = maxi(hp - amount, 0)
	_flash = 0.12 if heavy else 0.05
	_dark_mat.albedo_color = Color(0.9, 0.15, 0.1)
	_refresh_bar()
	# tiro rapido (SMG): som com limite de cadencia para nao saturar
	if heavy or _sfx_cd <= 0.0:
		_sfx_cd = 0.12
		Fx.sfx(get_tree(), "hit", -4.0 if heavy else -12.0, 0.6)
	if hp <= 0:
		_begin_crash()


func _process(delta: float) -> void:
	_t += delta
	if dead:
		_crash(delta)
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	_patrol(delta)
	_hover_now = move_toward(_hover_now, attack_hover_y if _attacking else hover_y, 3.0 * delta)
	global_position.y = _hover_now + sin(_t * 1.6 + _phase) * bob_amount
	global_position.z = 0.0
	# nariz virado para onde voa; inclina na direcao do movimento
	_model.rotation.y = lerp_angle(_model.rotation.y, _face, clampf(4.0 * delta, 0.0, 1.0))
	var tilt := clampf(-_vx * 0.03, -0.25, 0.25)
	_tilt.rotation.z = lerpf(_tilt.rotation.z, tilt, clampf(5.0 * delta, 0.0, 1.0))
	_rotor.rotation.y += ROTOR_SPEED * delta
	_tail_rotor.rotation.z += ROTOR_SPEED * 1.4 * delta
	_update_drop(delta)
	_update_attack(delta)
	_update_damage_fx(delta)


func _patrol(delta: float) -> void:
	var desired := 0.0
	if _wait > 0.0:
		_wait -= delta
	else:
		var dx := _target_x - global_position.x
		if absf(dx) < 0.4:
			_wait = randf_range(wait_min, wait_max)
			_pick_waypoint()
		else:
			desired = signf(dx) * clampf(absf(dx) * 1.2, 1.2, _speed)
	_vx = move_toward(_vx, desired, accel * delta)
	global_position.x = clampf(global_position.x + _vx * delta, min_x, max_x)
	if absf(_vx) > 0.8:
		_face = 0.0 if _vx > 0.0 else PI


func _pick_waypoint() -> void:
	if not is_instance_valid(_other) and not other_path.is_empty():
		_other = get_node_or_null(other_path) as Node3D
	# cada voo tem a sua velocidade: os dois nunca ficam sincronizados
	_speed = patrol_speed * randf_range(0.7, 1.3) * (attack_speed_mult if _attacking else 1.0)
	# em ataque: fica sempre por cima do player (+-9 m) e aceita ficar perto do outro
	var bias := 1.0 if _attacking else player_bias
	var sep := 6.0 if _attacking else separation
	var min_step := 3.0 if _attacking else 8.0
	# de vez em quando voa de proposito por cima do outro (alturas diferentes: sobrevoam-se)
	if not _attacking and is_instance_valid(_other) and randf() < cross_chance:
		_target_x = clampf(_other.global_position.x + randf_range(-4.0, 4.0), min_x, max_x)
		return
	# nos restantes voos mantem-se afastado do outro e longe do ponto onde esta
	for _i in 8:
		if is_instance_valid(_player) and randf() < bias:
			var spread := 9.0 if _attacking else 10.0
			_target_x = clampf(_player.global_position.x + randf_range(-spread, spread), min_x, max_x)
		else:
			_target_x = randf_range(min_x, max_x)
		var far_enough := absf(_target_x - global_position.x) >= min_step
		var away := not is_instance_valid(_other) or absf(_target_x - _other.global_position.x) >= sep
		if far_enough and away:
			return


func _update_drop(delta: float) -> void:
	if _pending == null:
		_beacon_mat.emission_energy_multiplier = IDLE_GLOW
		return
	_telegraph -= delta
	var f := 1.0 - clampf(_telegraph / maxf(telegraph_time, 0.01), 0.0, 1.0)
	_beacon_mat.emission_energy_multiplier = IDLE_GLOW + 5.0 * absf(sin(f * TAU * 2.0))
	if _telegraph <= 0.0:
		_do_drop()


func _do_drop() -> void:
	var scene := _pending
	_pending = null
	if scene == null:
		return
	var e := scene.instantiate() as Node3D
	if e == null:
		return
	# posicao ANTES de entrar na arvore: o inimigo le o z/x no _ready (locked_z, home_x)
	e.position = Vector3(global_position.x, global_position.y - 1.6, 0.0)
	if e is CharacterBody3D:
		(e as CharacterBody3D).velocity = Vector3(0.0, -3.0, 0.0)
	get_tree().current_scene.add_child(e)
	Fx.sfx(get_tree(), "heavy", -12.0, 0.7)
	dropped.emit(e)


# ---------------------------------------------------------------- ataque
func _update_attack(delta: float) -> void:
	if not _attacking or not is_instance_valid(_player):
		return
	if bool(_player.get("is_dead")):
		_burst_left = 0
		_windup = 0.0
		return
	var glow := false
	if _burst_left > 0:
		glow = true
		if _warm > 0.0:
			_warm -= delta
		else:
			_burst_t -= delta
			if _burst_t <= 0.0:
				_fire_bullet()
				_burst_left -= 1
				_burst_t = burst_interval
				if _burst_left <= 0:
					_atk_timer = randf_range(attack_gap_min, attack_gap_max)
	elif _windup > 0.0:
		glow = true
		_windup -= delta
		if _windup <= 0.0:
			_fire_missile()
			_atk_timer = randf_range(attack_gap_min, attack_gap_max) + 0.6
	else:
		_atk_timer -= delta
		if _atk_timer <= 0.0 and absf(global_position.x - _player.global_position.x) <= attack_range_x:
			if randf() < missile_chance:
				_windup = missile_windup
			else:
				_burst_left = burst_shots
				_warm = burst_warmup
				_burst_t = 0.0
	if glow and _pending == null:
		_beacon_mat.emission_energy_multiplier = IDLE_GLOW + 4.0 * absf(sin(Time.get_ticks_msec() * 0.02))


# Canhao por baixo da barriga: fora do corpo de colisao, nunca bate no proprio helicoptero.
func _gun_pos() -> Vector3:
	return global_position + Vector3(0.0, -1.5, 0.0)


# Ponto para onde apontar: centro do player com um pouco de antecipacao horizontal.
func _aim_target(from: Vector3, speed: float) -> Vector3:
	var target: Vector3 = AimMath.aim_point(_player)
	if _player is CharacterBody3D:
		var lead: float = from.distance_to(target) / maxf(speed, 1.0) * 0.6
		target.x += (_player as CharacterBody3D).velocity.x * lead
	return target


func _fire_bullet() -> void:
	if _bullet_scene == null:
		return
	var spawn := _gun_pos()
	var dir: Vector3 = _aim_target(spawn, bullet_speed) - spawn
	dir.z = 0.0
	if dir.length() < 0.1:
		dir = Vector3.DOWN
	dir = dir.normalized().rotated(Vector3.BACK, deg_to_rad(randf_range(-bullet_spread_deg, bullet_spread_deg)))
	var b = _bullet_scene.instantiate()
	# configurar ANTES do add_child
	b.damage = bullet_damage
	b.bullet_speed = bullet_speed
	b.lifetime = 2.5
	get_tree().current_scene.add_child(b)
	b.global_position = spawn
	b.set_aim_direction(dir)
	Fx.muzzle_flash(get_tree(), spawn)
	Fx.sfx(get_tree(), "shot", -12.0, 0.6)


func _fire_missile() -> void:
	if _missile_scene == null:
		return
	var spawn := _gun_pos()
	var dir: Vector3 = _aim_target(spawn, missile_speed) - spawn
	dir.z = 0.0
	if dir.length() < 0.1:
		dir = Vector3.DOWN
	var m = _missile_scene.instantiate()
	# configurar ANTES do add_child (o missil le isto no _ready)
	m.dir = dir.normalized()
	m.locked_z = 0.0
	m.missile_speed = missile_speed
	m.damage = missile_damage
	m.blast_radius = missile_blast_radius
	m.lifetime = 2.5
	get_tree().current_scene.add_child(m)
	m.global_position = spawn
	Fx.sfx(get_tree(), "heavy", -8.0, 1.2)


# ---------------------------------------------------------------- dano e queda
func _update_damage_fx(delta: float) -> void:
	_sfx_cd = maxf(_sfx_cd - delta, 0.0)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_dark_mat.albedo_color = DARK_COLOR
	if hp >= max_hp:
		return
	# danificado: fumo; com 1/3 da vida ou menos, fogo
	_smoke_t -= delta
	if _smoke_t <= 0.0:
		var critical: bool = hp * 3 <= max_hp
		_smoke_t = 0.2 if critical else 0.35
		var p := global_position + Vector3(randf_range(-1.5, 1.0), randf_range(-0.6, 0.6), 0.0)
		if critical:
			Fx.burst(get_tree(), p, Color(1.0, 0.45, 0.1), 3, 1.5, 0.3, 0.5)
		else:
			Fx.burst(get_tree(), p, Color(0.2, 0.2, 0.2), 2, 1.2, 0.35, 0.7)


func _begin_crash() -> void:
	dead = true
	_attacking = false
	_pending = null
	_burst_left = 0
	_windup = 0.0
	if _hit_body != null:
		_hit_body.set_deferred("collision_layer", 0)
	_bar_root.visible = false
	_beacon_mat.emission_energy_multiplier = IDLE_GLOW
	# continua para onde ia (ou para onde olha) e roda a descontrolar
	_crash_vx = _vx * 0.7 + (3.0 if _face == 0.0 else -3.0)
	_crash_vy = 0.0
	_spin = 2.5 if randf() < 0.5 else -2.5
	Fx.sfx(get_tree(), "death", 0.0, 0.6)
	Fx.shake(get_tree(), 0.4)
	crashing.emit(self)


func _crash(delta: float) -> void:
	_rotor.rotation.y += ROTOR_SPEED * 0.6 * delta
	_tail_rotor.rotation.z += ROTOR_SPEED * 1.4 * delta
	_tilt.rotation.z += _spin * delta
	_crash_vy -= 16.0 * delta
	var from := global_position
	var to := from + Vector3(_crash_vx, _crash_vy, 0.0) * delta
	to.x = clampf(to.x, min_x - 2.0, max_x + 2.0)
	to.z = 0.0
	# rasto de fogo e fumo na queda
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = 0.08
		Fx.burst(get_tree(), from, Color(1.0, 0.45, 0.1), 3, 2.0, 0.35, 0.5)
		Fx.burst(get_tree(), from + Vector3(0.0, 0.4, 0.0), Color(0.15, 0.15, 0.15), 2, 1.5, 0.4, 0.8)
	# chao/plataforma/qualquer corpo (mask 1) a menos de ~1 m: explode
	var q := PhysicsRayQueryParameters3D.create(from, to + Vector3(0.0, -1.0, 0.0))
	q.collision_mask = 1
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_explode_on_ground((hit.position as Vector3) + Vector3(0.0, 0.6, 0.0))
		return
	global_position = to


func _explode_on_ground(pos: Vector3) -> void:
	global_position = pos
	Explosion.detonate(get_tree(), pos, crash_blast_radius, crash_blast_damage, Explosion.NEUTRAL)
	Fx.burst(get_tree(), pos, Color(0.15, 0.15, 0.15), 20, 6.0, 0.4, 1.0)
	queue_free()


# ---------------------------------------------------------------- barra de vida
func _build_bar() -> void:
	_bar_root = Node3D.new()
	_bar_root.position = Vector3(0.0, 2.3, 0.0)
	_bar_root.visible = false
	add_child(_bar_root)
	var bg := MeshInstance3D.new()
	var bgm := QuadMesh.new()
	bgm.size = Vector2(BAR_W + 0.2, 0.62)
	bg.mesh = bgm
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.albedo_color = Color(0.05, 0.05, 0.05)
	bg.material_override = bg_mat
	_bar_root.add_child(bg)
	_bar_fill = MeshInstance3D.new()
	_bar_fill.mesh = QuadMesh.new()
	_bar_fill_mat = StandardMaterial3D.new()
	_bar_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bar_fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_bar_fill_mat.albedo_color = Color(0.2, 0.9, 0.2)
	_bar_fill.material_override = _bar_fill_mat
	_bar_fill.position = Vector3(0.0, 0.0, 0.01)
	_bar_root.add_child(_bar_fill)
	_refresh_bar()


func _refresh_bar() -> void:
	if _bar_fill == null:
		return
	var frac := clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	var col := Color(0.2, 0.9, 0.2)
	if frac <= 0.34:
		col = Color(0.9, 0.2, 0.15)
	elif frac <= 0.67:
		col = Color(0.95, 0.85, 0.2)
	# a barra encolhe para a esquerda: muda o tamanho da malha (o billboard ignora a escala do no)
	(_bar_fill.mesh as QuadMesh).size = Vector2(maxf(BAR_W * frac, 0.001), BAR_H)
	_bar_fill.position.x = -BAR_W * 0.5 * (1.0 - frac)
	_bar_fill_mat.albedo_color = col


# ---------------------------------------------------------------- visual
func _build_hit_body() -> void:
	_hit_body = StaticBody3D.new()
	_hit_body.collision_layer = HIT_LAYER
	_hit_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4.4, 2.0, 2.0)
	cs.shape = bs
	_hit_body.add_child(cs)
	add_child(_hit_body)


func _build_visual() -> void:
	_dark_mat = _mat(DARK_COLOR, 0.0)
	var dark := _dark_mat
	var glass := _mat(Color(0.8, 0.15, 0.1), 0.9)
	_beacon_mat = _mat(Color(1.0, 0.25, 0.1), IDLE_GLOW)
	# _tilt inclina no plano do ecra; _model vira a frente (nariz em +x quando rotation.y = 0)
	_tilt = Node3D.new()
	add_child(_tilt)
	_model = Node3D.new()
	_tilt.add_child(_model)
	_box(_model, Vector3(3.0, 1.3, 1.5), Vector3(0.0, 0.0, 0.0), dark)
	_box(_model, Vector3(1.1, 0.9, 1.3), Vector3(1.7, -0.1, 0.0), glass)
	_box(_model, Vector3(3.2, 0.35, 0.35), Vector3(-3.0, 0.2, 0.0), dark)
	_box(_model, Vector3(0.35, 1.1, 0.2), Vector3(-4.5, 0.65, 0.0), dark)
	_box(_model, Vector3(0.2, 0.5, 0.2), Vector3(0.0, 0.9, 0.0), dark)
	# canhao por baixo da barriga
	_box(_model, Vector3(0.3, 0.35, 0.3), Vector3(0.0, -1.1, 0.0), dark)
	for z in [-0.6, 0.6]:
		_box(_model, Vector3(2.8, 0.08, 0.08), Vector3(0.1, -0.95, z), dark)
		_box(_model, Vector3(0.08, 0.4, 0.08), Vector3(-0.9, -0.75, z), dark)
		_box(_model, Vector3(0.08, 0.4, 0.08), Vector3(0.9, -0.75, z), dark)
	_rotor = Node3D.new()
	_rotor.position = Vector3(0.0, 1.25, 0.0)
	_model.add_child(_rotor)
	_box(_rotor, Vector3(6.4, 0.06, 0.28), Vector3.ZERO, dark)
	_box(_rotor, Vector3(0.28, 0.06, 6.4), Vector3.ZERO, dark)
	_tail_rotor = Node3D.new()
	_tail_rotor.position = Vector3(-4.65, 0.75, 0.22)
	_model.add_child(_tail_rotor)
	_box(_tail_rotor, Vector3(0.08, 1.1, 0.08), Vector3.ZERO, dark)
	# luz de largada/ataque na barriga: pisca durante o aviso
	var bm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	bm.mesh = sm
	bm.material_override = _beacon_mat
	bm.position = Vector3(0.0, -0.78, 0.0)
	_model.add_child(bm)


func _mat(c: Color, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
