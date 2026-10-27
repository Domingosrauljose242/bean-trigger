extends Node
## Diretor da horda (nivel 11). Cada helicoptero larga os SEUS inimigos de forma
## independente (fila e relogio proprios) quando passa por cima da acao.
##
## FASE 1: 25 inimigos (13 + 12). Quando morrem os 25 arranca a FASE FINAL:
##  - os helicopteros passam a atacar o player (metralhadora + misseis);
##  - largam os 5 inimigos finais (FINAL_POOL), 2 deles ao acaso sao PORTADORES
##    (fogem de ti com uma caixa e largam um pickup de missil ao morrer);
##  - o missil (4 por pickup) e a unica arma que afeta os helicopteros (3 acertos cada).
## MiG (opcional, mig_path): estritamente 2 passagens (1 no inicio, 1 a meio da fase 1; so passa, sem disparar);
## quando cai o ultimo helicoptero entra em combate e ronda o campo todo (scripts/enemy/mig_jet.gd).
## O MiG tambem conta para o contador (quota +1) e e o ultimo alvo do nivel.
## Os 2 helicopteros contam no contador do GameManager: o nivel so acaba quando os
## 25 + 5 inimigos E os 2 helicopteros estiverem destruidos (quota = 32).
## Liga cada inimigo ao GameManager (contador do HUD, combo e vitoria). Nao altera o GameManager.

const ENEMY_PATHS := {
	"gunner": "res://scenes/enemy/variants/enemy_gunner.tscn",
	"rusher": "res://scenes/enemy/variants/enemy_rusher.tscn",
	"ak": "res://scenes/enemy/variants/enemy_ak.tscn",
	"grenadier": "res://scenes/enemy/variants/enemy_grenadier.tscn",
	"detonator": "res://scenes/enemy/variants/enemy_detonator.tscn",
	"sentinel": "res://scenes/enemy/variants/enemy_sentinel.tscn",
	"bomber": "res://scenes/enemy/variants/enemy_bomber.tscn",
	"missileer": "res://scenes/enemy/variants/enemy_missileer.tscn",
	"brute": "res://scenes/enemy/variants/enemy_brute.tscn",
	"ramrunner": "res://scenes/enemy/variants/enemy_ramrunner.tscn",
	"carrier": "res://scenes/enemy/variants/enemy_carrier.tscn",
}

## FASE 1: 25 inimigos em 3 escaloes de dificuldade crescente. A ordem e sorteada
## DENTRO de cada escalao (muda a cada partida) mas os escaloes seguem sempre 1 -> 2 -> 3.
## A sequencia final e repartida a meias pelos 2 helicopteros (A = posicoes pares, 13; B = impares, 12).
const TIER_1: Array = ["gunner", "gunner", "gunner", "rusher", "rusher", "rusher", "rusher"]
const TIER_2: Array = [
	"ak", "ak", "ak", "grenadier", "grenadier", "bomber", "bomber",
	"detonator", "detonator", "sentinel", "sentinel",
]
const TIER_3: Array = ["missileer", "missileer", "ramrunner", "ramrunner", "brute", "ak", "ak"]
## Os 5 inimigos finais. Rusher e gunner viram portadores (ver FINAL_CARRIER_SLOTS).
const FINAL_POOL: Array = ["brute", "ramrunner", "ak", "rusher", "gunner"]
const FINAL_CARRIERS: int = 2
## so estes tipos podem virar portador: o brute e o ramrunner aparecem sempre
const FINAL_CARRIER_SLOTS: Array = ["rusher", "gunner"]

@export var heli_a_path: NodePath
@export var heli_b_path: NodePath
## MiG do nivel (opcional): passagens no inicio e a meio, combate depois dos helicopteros
@export var mig_path: NodePath
## atraso (s) ate a primeira passagem do inicio / a primeira da metade da fase 1
@export var mig_start_delay: float = 2.5
@export var mig_mid_delay: float = 1.0
## SO PARA TESTE: > 0 corta a fase 1 para este numero de inimigos (0 = normal, 25).
## Exemplo: 2 -> larga 2 inimigos, depois arranca logo a fase final dos helicopteros.
@export var test_phase1_count: int = 0
## tempo ate cada helicoptero poder largar o primeiro (B entra um pouco depois)
@export var first_delay_a: float = 5.0
@export var first_delay_b: float = 8.0
## intervalo entre largadas do MESMO helicoptero: comeca largo e aperta ate ao fim da fila
@export var gap_start_min: float = 4.0
@export var gap_start_max: float = 6.5
@export var gap_end_min: float = 2.5
@export var gap_end_max: float = 4.0
## intervalo entre largadas na fase final (os 5 finais chegam depressa)
@export var final_gap_min: float = 1.2
@export var final_gap_max: float = 2.0
## so larga quando esta a menos de isto (em x) do player; a horda corre ate ele (hunt)
@export var drop_range: float = 30.0
## maximo de inimigos vivos ao mesmo tempo (as largadas esperam)
@export var max_alive: int = 7
## de quanto em quanto tempo acorda os inimigos que ficaram parados
@export var hunt_interval: float = 0.8

var _gm: Node
var _helis: Array = []
var _queues: Array = []
var _sizes: Array[int] = []
var _timers: Array[float] = []
var _scenes: Dictionary = {}
var _alive: Array = []
var _hunt_t: float = 0.0
var _quota: int = 0
var _normal_total: int = 0
var _kills: int = 0
var _final_started: bool = false
var _started: bool = false
var _mig = null
var _mid_flybys_done: bool = false
var _mig_combat_started: bool = false


func _ready() -> void:
	_queues = _build_queues()
	_sizes = [_queues[0].size(), _queues[1].size()]
	_timers = [first_delay_a, first_delay_b]
	_normal_total = _queues[0].size() + _queues[1].size()
	# carrega tudo ja (evita soluco ao largar o primeiro de cada tipo)
	for key in ENEMY_PATHS:
		_scenes[key] = load(ENEMY_PATHS[key])
	var paths := [heli_a_path, heli_b_path]
	var heli_count := 0
	for i in paths.size():
		var h := get_node_or_null(paths[i]) as Node3D
		if h == null:
			push_warning("HordeDirector: helicoptero %d nao encontrado" % i)
		else:
			h.connect("dropped", _on_dropped)
			h.connect("crashing", _on_heli_crashing)
			heli_count += 1
		_helis.append(h)
	# 25 normais + 5 finais + helicopteros (a vitoria exige abate-los)
	# o MiG tambem conta: a vitoria exige abate-lo
	_mig = get_node_or_null(mig_path) if not mig_path.is_empty() else null
	var mig_count := 0
	if _mig != null:
		_mig.connect("flyby_incoming", _on_mig_flyby)
		_mig.connect("combat_started", _on_mig_combat)
		_mig.connect("nuke_incoming", _on_mig_nuke)
		mig_count = 1
	elif not mig_path.is_empty():
		push_warning("HordeDirector: MiG nao encontrado")
	_quota = _normal_total + FINAL_POOL.size() + heli_count + mig_count
	# o GameManager regista no frame 1 (e acha 0 inimigos no grupo): so depois defino a quota
	await get_tree().process_frame
	await get_tree().process_frame
	_gm = get_node_or_null("../GameManager")
	if _gm != null:
		_gm.total_enemies = _quota
		_gm.enemies_remaining = _quota
		_gm.enemy_count_changed.emit(_quota)
		# o GameManager conta por tree_exited: o helicoptero conta quando acaba de explodir
		for h in _helis:
			if is_instance_valid(h):
				h.tree_exited.connect(_gm._on_enemy_died)
		if _mig != null and is_instance_valid(_mig):
			_mig.tree_exited.connect(_gm._on_enemy_died)
	_started = true
	# 1a das 2 passagens do MiG (so 2 no total), logo no inicio
	if _mig != null and is_instance_valid(_mig):
		_mig.queue_flybys(1, mig_start_delay)


## Sorteia a ordem dentro de cada escalao e reparte a sequencia entre os 2 helicopteros.
func _build_queues() -> Array:
	var seq: Array = []
	for tier in [TIER_1, TIER_2, TIER_3]:
		var t: Array = tier.duplicate()
		t.shuffle()
		seq.append_array(t)
	if test_phase1_count > 0:
		seq = seq.slice(0, mini(test_phase1_count, seq.size()))
	var a: Array = []
	var b: Array = []
	for i in seq.size():
		if i % 2 == 0:
			a.append(seq[i])
		else:
			b.append(seq[i])
	return [a, b]


func _process(delta: float) -> void:
	if not _started or _gm == null:
		return
	if bool(_gm.get("game_ended")):
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	_alive = _alive.filter(func(e): return is_instance_valid(e) and not bool(e.get("dead")))
	# cada helicoptero decide sozinho: fila propria, relogio proprio
	for i in _helis.size():
		var h = _helis[i]
		if not is_instance_valid(h) or _queues[i].is_empty():
			continue
		_timers[i] = maxf(_timers[i] - delta, 0.0)
		if _timers[i] > 0.0 or not h.is_free_to_drop():
			continue
		if _alive.size() >= max_alive:
			continue
		if absf(h.global_position.x - player.global_position.x) > drop_range:
			continue
		var key: String = _queues[i].pop_front()
		h.request_drop(_scenes.get(key, _scenes["gunner"]))
		_timers[i] = _next_gap(i)
	# a horda nunca desiste: quem ficou parado volta a perseguir
	_hunt_t -= delta
	if _hunt_t <= 0.0:
		_hunt_t = hunt_interval
		for e in _alive:
			# State.IDLE == 0 (enemy.gd)
			if int(e.get("state")) == 0:
				e.set("last_seen_x", player.global_position.x)
				if e.has_method("_enter_alert"):
					e.call("_enter_alert", 0.3)


func _next_gap(i: int) -> float:
	if _final_started:
		return randf_range(final_gap_min, final_gap_max)
	var p := 1.0 - float(_queues[i].size()) / float(maxi(_sizes[i], 1))
	return randf_range(lerpf(gap_start_min, gap_end_min, p), lerpf(gap_start_max, gap_end_max, p))


## Liga o inimigo acabado de largar ao GameManager e acorda-o virado para o player.
func _on_dropped(e: Node) -> void:
	if _gm != null:
		# o GameManager conta por tree_exited (morte, explosao ou queda no abismo)
		e.tree_exited.connect(_gm._on_enemy_died)
	# so as mortes da fase 1 disparam a fase final (o bind congela em que fase nasceu)
	e.tree_exited.connect(_on_enemy_gone.bind(_final_started))
	_alive.append(e)
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p != null:
		e.set("last_seen_x", p.global_position.x)
	if e.has_method("_enter_alert"):
		e.call("_enter_alert", 0.4)


func _on_enemy_gone(was_final: bool) -> void:
	# fora da arvore (reload): saidas em cascata nao contam
	if was_final or _final_started or not is_inside_tree():
		return
	_kills += 1
	# a meio da fase 1: 2a e ultima passagem do MiG
	if not _mid_flybys_done and _kills >= ceili(_normal_total * 0.5):
		_mid_flybys_done = true
		if _mig != null and is_instance_valid(_mig):
			_mig.queue_flybys(1, mig_mid_delay)
	if _kills >= _normal_total:
		_start_final()


# ---------------------------------------------------------------- fase final
func _start_final() -> void:
	if _final_started:
		return
	_final_started = true
	# 5 finais, 2 ao acaso passam a portadores
	var keys: Array = FINAL_POOL.duplicate()
	var idx: Array = []
	for i in keys.size():
		if keys[i] in FINAL_CARRIER_SLOTS:
			idx.append(i)
	idx.shuffle()
	for n in mini(FINAL_CARRIERS, idx.size()):
		keys[idx[n]] = "carrier"
	keys.shuffle()
	# helicopteros vivos: passam a atacar e repartem as largadas finais
	var live: Array = []
	for i in _helis.size():
		var h = _helis[i]
		if is_instance_valid(h) and not bool(h.get("dead")):
			live.append(i)
			h.start_attack()
	# sem helicopteros vivos o MiG entra ja em combate
	if live.is_empty():
		_check_mig_trigger()
	for n in keys.size():
		if live.is_empty():
			_drop_direct(keys[n])
		else:
			_queues[live[n % live.size()]].append(keys[n])
	for k in live.size():
		var i: int = live[k]
		_sizes[i] = maxi(_queues[i].size(), 1)
		_timers[i] = 0.8 + 0.7 * k
	_announce("OS HELICOPTEROS ATACAM!\nCaca os portadores de caixa: o MISSIL e a unica arma que os derruba")


## Um helicoptero caiu: passa as largadas por fazer ao outro e, se foi o ultimo, chama o MiG.
func _on_heli_crashing(h: Node) -> void:
	_pass_queue_on(h)
	_check_mig_trigger()


## Um helicoptero caiu com largadas por fazer: passa-as ao outro (ou larga-as diretamente).
func _pass_queue_on(h: Node) -> void:
	var i := _helis.find(h)
	if i < 0 or _queues[i].is_empty():
		return
	var other := -1
	for j in _helis.size():
		if j != i and is_instance_valid(_helis[j]) and not bool(_helis[j].get("dead")):
			other = j
	if other >= 0:
		_queues[other].append_array(_queues[i])
		_sizes[other] = maxi(_queues[other].size(), 1)
	else:
		for key in _queues[i]:
			_drop_direct(key)
	_queues[i].clear()


## Sem helicoptero para o largar: cai do ceu por cima do player.
func _drop_direct(key: String) -> void:
	var scene: PackedScene = _scenes.get(key, _scenes["gunner"])
	var e := scene.instantiate() as Node3D
	if e == null:
		return
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var x := (p.global_position.x if p != null else 50.0) + randf_range(-8.0, 8.0)
	e.position = Vector3(clampf(x, 3.0, 97.0), 8.0, 0.0)
	if e is CharacterBody3D:
		(e as CharacterBody3D).velocity = Vector3(0.0, -3.0, 0.0)
	get_tree().current_scene.add_child(e)
	_on_dropped(e)


## Todos os helicopteros abatidos: o MiG acaba a passagem em curso e comeca as rondas de combate.
func _check_mig_trigger() -> void:
	if _mig_combat_started or _mig == null or not is_instance_valid(_mig):
		return
	for h in _helis:
		if is_instance_valid(h) and not bool(h.get("dead")):
			return
	_mig_combat_started = true
	_mig.start_combat()


func _on_mig_flyby() -> void:
	_announce("MIG A CAMINHO!")


func _on_mig_nuke() -> void:
	_announce("MISSIL NUCLEAR!\nFoge do raio vermelho ou esconde-te atras de uma cobertura")


func _on_mig_combat() -> void:
	_announce("O MIG VOLTA!\nRonda o campo todo: espera a seta vermelha, ele so passa por cima de ti")


func _announce(text: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var l := Label.new()
	l.text = text
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.offset_top = 90.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 8)
	layer.add_child(l)
	get_tree().create_timer(4.0, true, false, true).timeout.connect(layer.queue_free)
