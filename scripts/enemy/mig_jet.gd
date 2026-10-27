extends Node3D
## MiG (nivel 11). Jato de combate que fecha o nivel depois dos helicopteros.
##
## 1) PASSAGENS (queue_flybys, pedido pelo HordeDirector): 1 no inicio e 1 a meio da fase 1
##    (estritamente 2 no total). Cruza o ecra de lado a lado a grande velocidade, invulneravel e
##    SEM DISPARAR. Entre passagens fica escondido e com o _process desligado (zero custo).
## 2) COMBATE (start_combat, quando cai o ultimo helicoptero): entra no ecra e RONDA-O de lado a
##    lado SEM NUNCA SAIR DA VISTA (os limites vem da camera), para o player o poder seguir.
##
## MOVIMENTO PROPRIO DE JATO: nao ha inversao de velocidade nem "flips". O MiG voa sempre para a
## frente a velocidade constante e o nariz aponta sempre para onde vai (_heading). Em voo nivelado
## sobe/desce inclinando o nariz (pitch suave). Nas pontas do ecra faz MEIO LOOP no plano do ecra:
##  - Immelmann (puxa para cima, sai invertido a rolar para voo normal, ganha 2 raios de altura);
##  - Split-S (rola e puxa para baixo, perde 2 raios de altura).
## Escolhe o que cabe no ecra. Ao atacar, mergulha por cima do player (rajada) ou lanca missil.
##
## ATAQUES (com aviso e pausas largas: chefe justo, nao bullet hell):
##  - rajada de balas; missil normal (heli-like);
##  - MISSIL NUCLEAR (nuke_missile.gd), raro: de nuke_every em nuke_every ataques, no maximo nuke_max
##    vezes. Avisa (signal nuke_incoming), mostra a zona de perigo e e lento: foge do raio ou esconde-te
##    atras de cobertura.
##
## Vulneravel so em combate: missil (missile_hit_damage) e as outras armas (x normal_damage_mult).
## Vida a 0: cai a arder e explode no chao. Conta para o contador do GameManager (tree_exited).
## Mesma interface do heli_dropper.gd (grupo "helicopter" so em combate, corpo na layer 8, take_hit,
## take_missile_hit, is_vulnerable, dead), por isso a bala, o missil e o hitscan da sniper do player
## funcionam sem mexer. Visual feito em codigo (formas primitivas escuras), sem modelos nem texturas.

signal flyby_incoming
signal combat_started
signal nuke_incoming
signal crashing(jet: Node)

const MODE_HIDDEN := 0
const MODE_FLYBY := 1
const MODE_COMBAT := 2

const NukeMissile = preload("res://scripts/enemy/nuke_missile.gd")

@export_group("Passagens")
## velocidade da passagem (m/s): atravessa o ecra em ~2 s
@export var flyby_speed: float = 38.0
## pausa entre passagens da mesma serie
@export var flyby_gap: float = 3.2
## aviso (s) antes da primeira passagem de cada serie
@export var flyby_warning: float = 1.6
## quanto sai do ecra (m) antes de entrar / depois de sair
@export var pass_margin: float = 14.0
## altitude da passagem: distancia abaixo do topo do ecra
@export var pass_below_top: float = 2.5

@export_group("Movimento (combate)")
@export var patrol_speed: float = 13.0
## raio do meio loop (m). Dura PI * raio / velocidade (~0.8 s)
@export var turn_radius: float = 3.2
## distancia (m) da borda do ecra ao nariz/cauda no ponto mais extremo (o jato tem ~10 m)
@export var edge_margin: float = 5.5
## altitude de ronda: distancia abaixo do topo do ecra (da folga para o Immelmann)
@export var cruise_below_top: float = 7.5
## altitude de ataque: acima do player
@export var dive_above_player: float = 6.5
## altitude minima das manobras (nao rasa o chao)
@export var ground_clear: float = 4.5
## folga ao topo do ecra para escolher o Immelmann
@export var headroom: float = 1.0
## inclinacao maxima do nariz em voo nivelado (rad) e rapidez da correcao
@export var max_pitch: float = 0.6
@export var pitch_gain: float = 0.3
@export var pitch_smooth: float = 4.0

@export_group("Combate")
@export var max_hp: int = 600
## dano de cada missil do player (max_hp / isto = acertos de missil para o derrubar)
@export var missile_hit_damage: int = 300
## multiplicador do dano das outras armas contra o jato
@export var normal_damage_mult: float = 3.0
## so ataca com o player a esta distancia (em x) e a voar na direcao dele
@export var attack_range_x: float = 22.0
@export var attack_min_dx: float = 6.0
## pausa entre ataques (mais larga que a dos helicopteros: o MiG e mais rapido)
@export var attack_gap_min: float = 2.8
@export var attack_gap_max: float = 4.2
@export var first_attack_delay: float = 3.0
@export var burst_shots: int = 4
@export var burst_interval: float = 0.12
## aviso (luz a piscar) antes da rajada
@export var burst_warmup: float = 0.5
@export var bullet_damage: int = 8
@export var bullet_speed: float = 20.0
@export var bullet_spread_deg: float = 3.5
## chance de o ataque ser um missil (o resto e rajada)
@export var missile_chance: float = 0.3
@export var missile_windup: float = 0.8
@export var missile_damage: int = 40
@export var missile_speed: float = 15.0
@export var missile_blast_radius: float = 2.2
## queda: explosao no chao (NEUTRAL: fere player, inimigos e barris)
@export var crash_blast_radius: float = 5.0
@export var crash_blast_damage: int = 70
## limites do mundo em x durante a queda (paredes do nivel 11 em -5 e 105)
@export var world_min_x: float = -3.0
@export var world_max_x: float = 103.0

@export_group("Missil nuclear")
## o N-esimo ataque de cada ciclo e nuclear (3 = 1 em cada 3)
@export var nuke_every: int = 3
## maximo de misseis nucleares por combate
@export var nuke_max: int = 3
## aviso (luz a piscar + mensagem) antes de lancar
@export var nuke_windup: float = 1.4
## pausa extra depois do lancamento
@export var nuke_recovery: float = 2.5
## so lanca com o player a menos disto (em x)
@export var nuke_range_x: float = 26.0
@export var nuke_speed: float = 10.0
## raio da explosao (m): quase o ecra inteiro; a cobertura tapa
@export var nuke_radius: float = 20.0
## dano no centro (50% na borda)
@export var nuke_damage: int = 300

const DARK_COLOR := Color(0.05, 0.05, 0.07)
const GLOW_IDLE := 0.4
const BAR_W := 4.35
const BAR_H := 0.4
## layer propria do corpo (igual ao heli_dropper.gd): so liga em combate
const HIT_LAYER := 8

## true a partir do primeiro frame da queda
var dead: bool = false
var hp: int = 600

var _mode: int = MODE_HIDDEN
var _player: Node3D
var _t: float = 0.0
# limites visiveis da camera no plano de jogo (z = 0)
var _left: float = 30.0
var _right: float = 70.0
var _top: float = 14.0
var _bottom: float = -2.0
# cinematica: o nariz aponta sempre para onde vai
var _heading: float = 0.0
var _speed: float = 0.0
var _roll: float = 0.0
var _vx: float = 0.0
var _vy: float = 0.0
# passagens
var _flyby_queue: int = 0
var _scheduled: bool = false
var _warned: bool = false
var _pass_dir: int = -1
var _pass_t: float = 0.0
var _boomed: bool = false
# combate
var _combat_pending: bool = false
var _inside: bool = false
var _dir: int = 1
var _turn_rem: float = 0.0
var _turn_sign: float = 1.0
var _diving: bool = false
var _atk_timer: float = 0.0
var _attacks: int = 0
var _nukes_left: int = 0
var _nuke_windup_t: float = 0.0
var _burst_left: int = 0
var _burst_t: float = 0.0
var _warm: float = 0.0
var _windup: float = 0.0
var _bullet_scene: PackedScene
var _missile_scene: PackedScene
# dano / queda
var _flash: float = 0.0
var _sfx_cd: float = 0.0
var _smoke_t: float = 0.0
var _crash_vx: float = 0.0
var _crash_vy: float = 0.0
var _spin: float = 0.0
var _trail_t: float = 0.0
# visual
var _tilt: Node3D
var _model: Node3D
var _beacon_mat: StandardMaterial3D
var _burner_mat: StandardMaterial3D
var _dark_mat: StandardMaterial3D
var _hit_body: StaticBody3D
var _bar_root: Node3D
var _bar_fill: MeshInstance3D
var _bar_fill_mat: StandardMaterial3D


func _ready() -> void:
	# o grupo "helicopter" so entra em combate (_enter_combat): nas passagens a mira magnetica
	# do missil e o hitscan nao o veem
	hp = max_hp
	_nukes_left = nuke_max
	_bullet_scene = load("res://scenes/enemy/enemy_bullet.tscn")
	_missile_scene = load("res://scenes/enemy/enemy_missile.tscn")
	_build_visual()
	_build_hit_body()
	_build_bar()
	_set_hittable(false)
	visible = false
	# escondido nao gasta nada: o _process so liga nas passagens e no combate
	set_process(false)


# ---------------------------------------------------------------- pedidos do diretor
## Agenda "count" passagens; a primeira (e o aviso) so depois de "delay" segundos.
func queue_flybys(count: int, delay: float = 2.0) -> void:
	if dead or _mode == MODE_COMBAT or _combat_pending:
		return
	_flyby_queue += count
	if _mode == MODE_HIDDEN and not _scheduled:
		_schedule_next(delay)


## Gatilho de combate: cancela passagens por fazer e comeca as rondas (se esta a meio de
## uma passagem, acaba-a primeiro).
func start_combat() -> void:
	if dead or _mode == MODE_COMBAT or _combat_pending:
		return
	_flyby_queue = 0
	_combat_pending = true
	if _mode == MODE_HIDDEN:
		_enter_combat()


## true se o tiro normal/sniper do player o fere (so em combate; nas passagens atravessa-o)
func is_vulnerable() -> bool:
	return _mode == MODE_COMBAT and not dead


## Atalho para o hitscan da sniper (que chama take_damage nos alvos).
func take_damage(amount: int) -> void:
	take_hit(amount)


## Balas normais, shotgun e sniper do player. Devolve true se o tiro foi absorvido.
func take_hit(amount: int) -> bool:
	if not is_vulnerable():
		return false
	_apply_damage(maxi(int(round(float(amount) * normal_damage_mult)), 1), false)
	return true


## Chamado pelo missil do player. So em combate (nas passagens o corpo nem existe).
func take_missile_hit() -> void:
	if not is_vulnerable():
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


# ---------------------------------------------------------------- ciclo
func _process(delta: float) -> void:
	_t += delta
	if dead:
		_crash(delta)
		return
	_update_view_rect()
	if _mode == MODE_FLYBY:
		_update_flyby(delta)
	else:
		_update_combat(delta)
	if _mode != MODE_HIDDEN:
		_update_visual(delta)
	_update_damage_fx(delta)


# Limites do ecra no plano z = 0, tirados da camera de jogo: o MiG nunca sai da vista nas rondas.
func _update_view_rect() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	var cam := AimMath.gameplay_camera(get_tree())
	if cam == null:
		if is_instance_valid(_player):
			_left = _player.global_position.x - 22.0
			_right = _player.global_position.x + 22.0
			_top = _player.global_position.y + 12.0
			_bottom = _player.global_position.y - 4.0
		return
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var p_tl := _plane_point(cam, Vector2(0.0, 0.0))
	var p_tr := _plane_point(cam, Vector2(size.x, 0.0))
	var p_bl := _plane_point(cam, Vector2(0.0, size.y))
	var p_br := _plane_point(cam, size)
	_left = maxf(p_tl.x, p_bl.x)
	_right = minf(p_tr.x, p_br.x)
	_top = minf(p_tl.y, p_tr.y)
	_bottom = maxf(p_bl.y, p_br.y)


func _plane_point(cam: Camera3D, p: Vector2) -> Vector2:
	var ro: Vector3 = cam.project_ray_origin(p)
	var rn: Vector3 = cam.project_ray_normal(p)
	if absf(rn.z) < 0.0001:
		return Vector2(ro.x, ro.y)
	var t: float = -ro.z / rn.z
	return Vector2(ro.x + rn.x * t, ro.y + rn.y * t)


func _player_x() -> float:
	if is_instance_valid(_player):
		return _player.global_position.x
	return (_left + _right) * 0.5


# ---------------------------------------------------------------- passagens
# Escondido nao corre _process: a espera entre passagens usa um timer de cena.
func _schedule_next(delay: float) -> void:
	if _flyby_queue <= 0:
		return
	_scheduled = true
	get_tree().create_timer(delay).timeout.connect(_on_schedule_timeout)


func _on_schedule_timeout() -> void:
	_scheduled = false
	if dead or _mode != MODE_HIDDEN or _combat_pending or _flyby_queue <= 0:
		return
	if _warned:
		_begin_pass()
	else:
		# primeira da serie: aviso (mensagem + ronco ao longe) antes de entrar
		_warned = true
		flyby_incoming.emit()
		Fx.sfx(get_tree(), "heavy", -10.0, 0.4)
		_schedule_next(flyby_warning)


func _begin_pass() -> void:
	_mode = MODE_FLYBY
	_pass_dir = -_pass_dir
	_pass_t = 0.0
	_boomed = false
	set_process(true)
	_update_view_rect()
	global_position = Vector3((_left - pass_margin) if _pass_dir > 0 else (_right + pass_margin), _top - pass_below_top, 0.0)
	_heading = 0.0 if _pass_dir > 0 else PI
	_roll = 0.0 if _pass_dir > 0 else PI
	_speed = flyby_speed
	_vx = float(_pass_dir) * flyby_speed
	_vy = 0.0
	_apply_pose()
	visible = true
	Fx.sfx(get_tree(), "heavy", -6.0, 0.5)


func _update_flyby(delta: float) -> void:
	_pass_t += delta
	global_position.x += _vx * delta
	global_position.y = lerpf(global_position.y, _top - pass_below_top, clampf(4.0 * delta, 0.0, 1.0))
	global_position.z = 0.0
	var px := _player_x()
	# estrondo quando passa por cima do player
	if not _boomed and (global_position.x - px) * float(_pass_dir) >= 0.0:
		_boomed = true
		Fx.shake(get_tree(), 0.35)
		Fx.sfx(get_tree(), "boom", -8.0, 1.5)
	var far_edge: float = _right if _pass_dir > 0 else _left
	var past: bool = (global_position.x - far_edge) * float(_pass_dir) > pass_margin
	if past or _pass_t > 6.0:
		_end_pass()


func _end_pass() -> void:
	_mode = MODE_HIDDEN
	visible = false
	_flyby_queue = maxi(_flyby_queue - 1, 0)
	if _flyby_queue <= 0:
		_warned = false
	if _combat_pending:
		_enter_combat()
		return
	# desaparece: sem _process ate a proxima passagem ou ao combate
	set_process(false)
	_schedule_next(flyby_gap)


# ---------------------------------------------------------------- combate: voo e manobras
func _enter_combat() -> void:
	_combat_pending = false
	_mode = MODE_COMBAT
	_inside = false
	set_process(true)
	_update_view_rect()
	# entra por um dos lados, a voar para dentro do ecra
	_dir = 1 if randf() < 0.5 else -1
	global_position = Vector3((_left - pass_margin) if _dir > 0 else (_right + pass_margin), _top - cruise_below_top, 0.0)
	_heading = 0.0 if _dir > 0 else PI
	_roll = 0.0 if _dir > 0 else PI
	_speed = patrol_speed
	_vx = float(_dir) * patrol_speed
	_vy = 0.0
	_turn_rem = 0.0
	_diving = false
	_burst_left = 0
	_windup = 0.0
	_nuke_windup_t = 0.0
	_attacks = 0
	_nukes_left = nuke_max
	_atk_timer = first_attack_delay
	hp = max_hp
	_bar_root.visible = true
	_refresh_bar()
	_apply_pose()
	_set_hittable(true)
	add_to_group("helicopter")
	visible = true
	Fx.sfx(get_tree(), "heavy", -4.0, 0.5)
	Fx.shake(get_tree(), 0.4)
	combat_started.emit()


func _update_combat(delta: float) -> void:
	var x: float = global_position.x
	var y: float = global_position.y
	if not _inside and x > _left + 1.5 and x < _right - 1.5:
		_inside = true
	if _turn_rem > 0.0:
		# meio loop em curso: roda o nariz a velocidade constante (raio = turn_radius)
		var step: float = minf(_speed / turn_radius * delta, _turn_rem)
		_heading += _turn_sign * step
		_turn_rem -= step
		if _turn_rem <= 0.0:
			_dir = -_dir
			_heading = 0.0 if _dir > 0 else PI
	else:
		# o loop ocupa um raio para o lado: comeca-o antes da ponta para o nariz nao sair do ecra
		var edge_x: float = (_right - edge_margin - turn_radius) if _dir > 0 else (_left + edge_margin + turn_radius)
		if _inside and (edge_x - x) * float(_dir) <= 0.0:
			_begin_turn(y)
		else:
			# voo nivelado: sobe e desce inclinando o nariz (ronda alto; mergulha ao atacar)
			var cruise: float = _top - cruise_below_top
			var target: float = cruise
			if _diving and is_instance_valid(_player):
				target = clampf(_player.global_position.y + dive_above_player, minf(ground_clear, cruise), cruise)
			var pitch: float = clampf((target - y) * pitch_gain, -max_pitch, max_pitch)
			var want: float = pitch if _dir > 0 else PI - pitch
			_heading = lerp_angle(_heading, want, clampf(pitch_smooth * delta, 0.0, 1.0))
	_vx = cos(_heading) * _speed
	_vy = sin(_heading) * _speed
	global_position.x = x + _vx * delta
	global_position.y = maxf(y + _vy * delta, ground_clear - 2.0)
	global_position.z = 0.0
	_update_attack(delta)


# Escolhe Immelmann (para cima) ou Split-S (para baixo) conforme o que cabe no ecra.
func _begin_turn(y: float) -> void:
	var up_ok: bool = y + 2.0 * turn_radius <= _top - headroom
	var down_ok: bool = y - 2.0 * turn_radius >= maxf(_bottom + 2.0, ground_clear)
	var up: bool = true
	if up_ok and down_ok:
		up = randf() < 0.5
	elif down_ok:
		up = false
	# inclinacao atual do nariz (para o loop acabar exatamente na horizontal)
	var p: float = _heading if _dir > 0 else (PI - _heading)
	p = wrapf(p, -PI, PI)
	# a subir para a direita o nariz roda no sentido anti-horario; para a esquerda, no horario
	_turn_sign = (1.0 if up else -1.0) * (1.0 if _dir > 0 else -1.0)
	_turn_rem = (PI - p) if up else (PI + p)
	_turn_rem = clampf(_turn_rem, 0.5, TAU)


# ---------------------------------------------------------------- ataques
func _update_attack(delta: float) -> void:
	if not is_instance_valid(_player) or bool(_player.get("is_dead")):
		_burst_left = 0
		_windup = 0.0
		_nuke_windup_t = 0.0
		_diving = false
		_beacon_mat.emission_energy_multiplier = GLOW_IDLE
		return
	var glow := false
	if _nuke_windup_t > 0.0:
		glow = true
		_diving = false
		_nuke_windup_t -= delta
		if _nuke_windup_t <= 0.0:
			_fire_nuke()
			_atk_timer = randf_range(attack_gap_min, attack_gap_max) + nuke_recovery
	elif _burst_left > 0:
		glow = true
		_diving = true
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
					_diving = false
	elif _windup > 0.0:
		glow = true
		_diving = true
		_windup -= delta
		if _windup <= 0.0:
			_fire_missile()
			_atk_timer = randf_range(attack_gap_min, attack_gap_max) + 0.6
			_diving = false
	else:
		_atk_timer -= delta
		if _atk_timer <= 0.0 and _inside and _turn_rem <= 0.0:
			var dx: float = _player.global_position.x - global_position.x
			var d: float = absf(dx)
			# so ataca quando vem na direcao do player (o jato passa por cima dele)
			if dx * float(_dir) > 0.0 and d <= nuke_range_x and d >= attack_min_dx:
				_attacks += 1
				if _nukes_left > 0 and nuke_every > 0 and _attacks % nuke_every == 0:
					_nukes_left -= 1
					_nuke_windup_t = nuke_windup
					nuke_incoming.emit()
				elif d > attack_range_x:
					_attacks -= 1
				elif randf() < missile_chance:
					_windup = missile_windup
				else:
					_burst_left = burst_shots
					_warm = burst_warmup
					_burst_t = 0.0
	if glow:
		var rate: float = 0.04 if _nuke_windup_t > 0.0 else 0.02
		_beacon_mat.emission_energy_multiplier = GLOW_IDLE + 4.0 * absf(sin(Time.get_ticks_msec() * rate))
	else:
		_beacon_mat.emission_energy_multiplier = GLOW_IDLE


# Canhao no nariz, a frente do corpo de colisao.
func _gun_pos() -> Vector3:
	return global_position + Vector3(cos(_heading), sin(_heading), 0.0) * 5.6


# Ponto para onde apontar: centro do player com um pouco de antecipacao horizontal.
func _aim_target(from: Vector3, speed: float) -> Vector3:
	var target: Vector3 = AimMath.aim_point(_player)
	if _player is CharacterBody3D:
		var lead: float = from.distance_to(target) / maxf(speed, 1.0) * 0.6
		target.x += (_player as CharacterBody3D).velocity.x * lead
	return target


func _fire_bullet() -> void:
	var spawn := _gun_pos()
	var dir: Vector3 = _aim_target(spawn, bullet_speed) - spawn
	dir.z = 0.0
	if dir.length() < 0.1:
		dir = Vector3.DOWN
	dir = dir.normalized().rotated(Vector3.BACK, deg_to_rad(randf_range(-bullet_spread_deg, bullet_spread_deg)))
	_spawn_bullet(spawn, dir, bullet_damage, bullet_speed)


func _spawn_bullet(spawn: Vector3, dir: Vector3, dmg: int, speed: float) -> void:
	if _bullet_scene == null:
		return
	var b = _bullet_scene.instantiate()
	# configurar ANTES do add_child
	b.damage = dmg
	b.bullet_speed = speed
	b.lifetime = 2.5
	get_tree().current_scene.add_child(b)
	b.global_position = spawn
	b.set_aim_direction(dir)
	Fx.muzzle_flash(get_tree(), spawn)
	Fx.sfx(get_tree(), "shot", -14.0, 0.55)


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


# Missil nuclear: lento, em linha reta ate onde o player estava ao lancar.
func _fire_nuke() -> void:
	var n := NukeMissile.new()
	# configurar ANTES do add_child
	n.missile_speed = nuke_speed
	n.blast_radius = nuke_radius
	n.damage = nuke_damage
	get_tree().current_scene.add_child(n)
	n.launch(_gun_pos(), _player.global_position)


# ---------------------------------------------------------------- visual em voo
# Poe o modelo na pose (heading + rolamento) sem animar: usado ao entrar em cena.
func _apply_pose() -> void:
	_tilt.rotation.z = _heading
	_model.rotation.x = _roll


func _update_visual(delta: float) -> void:
	# o nariz segue exatamente a trajetoria; ao rodar de cabeca para baixo rola para voo normal
	_tilt.rotation.z = _heading
	var upright: float = 0.0 if cos(_heading) >= 0.0 else PI
	_roll = lerp_angle(_roll, upright, clampf(9.0 * delta, 0.0, 1.0))
	_model.rotation.x = _roll
	_burner_mat.emission_energy_multiplier = 1.6 + 0.6 * sin(_t * 45.0) + _speed * 0.04


# ---------------------------------------------------------------- dano e queda
func _update_damage_fx(delta: float) -> void:
	_sfx_cd = maxf(_sfx_cd - delta, 0.0)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_dark_mat.albedo_color = DARK_COLOR
	if _mode != MODE_COMBAT or hp >= max_hp:
		return
	# danificado: fumo; com 1/3 da vida ou menos, fogo
	_smoke_t -= delta
	if _smoke_t <= 0.0:
		var critical: bool = hp * 3 <= max_hp
		_smoke_t = 0.2 if critical else 0.35
		var p := global_position + Vector3(randf_range(-2.0, 2.0), randf_range(-0.5, 0.6), 0.0)
		if critical:
			Fx.burst(get_tree(), p, Color(1.0, 0.45, 0.1), 3, 1.5, 0.3, 0.5)
		else:
			Fx.burst(get_tree(), p, Color(0.2, 0.2, 0.2), 2, 1.2, 0.35, 0.7)


func _begin_crash() -> void:
	dead = true
	_diving = false
	_burst_left = 0
	_windup = 0.0
	_nuke_windup_t = 0.0
	_set_hittable(false)
	_bar_root.visible = false
	_beacon_mat.emission_energy_multiplier = GLOW_IDLE
	var nose_sign: float = 1.0 if cos(_heading) > 0.0 else -1.0
	# continua na direcao em que ia e pica de nariz, a rodar
	_crash_vx = _vx * 0.9
	if absf(_crash_vx) < 6.0:
		_crash_vx = 6.0 * nose_sign
	_crash_vy = _vy * 0.5
	_spin = -2.2 * nose_sign
	Fx.sfx(get_tree(), "death", 0.0, 0.5)
	Fx.shake(get_tree(), 0.5)
	crashing.emit(self)


func _crash(delta: float) -> void:
	_tilt.rotation.z += _spin * delta
	_crash_vy -= 16.0 * delta
	var from := global_position
	var to := from + Vector3(_crash_vx, _crash_vy, 0.0) * delta
	to.x = clampf(to.x, world_min_x, world_max_x)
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


# ---------------------------------------------------------------- corpo e visual
func _set_hittable(on: bool) -> void:
	if _hit_body != null:
		_hit_body.set_deferred("collision_layer", HIT_LAYER if on else 0)


# O corpo vai dentro de _tilt: acompanha a inclinacao nos loops (a barra de vida nao).
func _build_hit_body() -> void:
	_hit_body = StaticBody3D.new()
	_hit_body.collision_layer = 0
	_hit_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(7.4, 1.6, 2.2)
	cs.shape = bs
	_hit_body.add_child(cs)
	_tilt.add_child(_hit_body)


func _build_visual() -> void:
	_dark_mat = _mat(DARK_COLOR, 0.0)
	var dark := _dark_mat
	var glass := _mat(Color(0.8, 0.15, 0.1), 0.9)
	_beacon_mat = _mat(Color(1.0, 0.25, 0.1), GLOW_IDLE)
	_burner_mat = _mat(Color(1.0, 0.55, 0.15), 2.0)
	# _tilt roda no plano do ecra (nariz = direcao do voo); _model rola sobre o eixo do nariz
	_tilt = Node3D.new()
	add_child(_tilt)
	_model = Node3D.new()
	_tilt.add_child(_model)
	# fuselagem, nariz e ponta (nariz em +x)
	_box(_model, Vector3(7.0, 0.9, 0.9), Vector3(0.0, 0.0, 0.0), dark)
	_box(_model, Vector3(1.8, 0.6, 0.6), Vector3(4.3, -0.05, 0.0), dark)
	_box(_model, Vector3(0.9, 0.35, 0.35), Vector3(5.5, -0.05, 0.0), dark)
	# cupula e entrada de ar
	_box(_model, Vector3(1.8, 0.4, 0.5), Vector3(1.6, 0.6, 0.0), glass)
	_box(_model, Vector3(1.6, 0.5, 1.4), Vector3(1.4, -0.55, 0.0), dark)
	# asas (largas em z: de lado veem-se finas, a camera olha ligeiramente de cima)
	_box(_model, Vector3(3.2, 0.12, 5.2), Vector3(-0.6, -0.1, 0.0), dark)
	# deriva e estabilizadores
	_box(_model, Vector3(1.5, 1.7, 0.12), Vector3(-3.0, 1.15, 0.0), dark)
	_box(_model, Vector3(1.6, 0.1, 2.6), Vector3(-3.4, 0.0, 0.0), dark)
	# tubeira com pos-combustao
	_box(_model, Vector3(0.8, 0.7, 0.7), Vector3(-3.9, 0.0, 0.0), _burner_mat)
	# luz de aviso na barriga: pisca antes de cada ataque
	var bm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	bm.mesh = sm
	bm.material_override = _beacon_mat
	bm.position = Vector3(0.0, -0.6, 0.0)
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
