extends Node
## Diretor da horda (nivel 11): cada helicoptero larga os SEUS inimigos de forma
## independente (fila e relogio proprios) quando passa por cima da acao, ate somar
## a quota (30). Liga cada inimigo ao GameManager (contador do HUD, combo e vitoria
## ao matar o ultimo) e mantem a horda a cacar o player. Nao altera o GameManager.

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
}

## Fila de cada helicoptero, na ordem em que larga (15 + 15 = 30). Edita a vontade.
const QUEUE_A: Array = [
	"rusher", "gunner", "rusher", "ak", "grenadier", "gunner", "bomber", "rusher",
	"detonator", "ak", "sentinel", "gunner", "grenadier", "brute", "ak",
]
const QUEUE_B: Array = [
	"gunner", "rusher", "ak", "gunner", "rusher", "bomber", "grenadier", "ak",
	"rusher", "detonator", "missileer", "gunner", "bomber", "ramrunner", "rusher",
]

@export var heli_a_path: NodePath
@export var heli_b_path: NodePath
## tempo ate cada helicoptero poder largar o primeiro (B entra um pouco depois)
@export var first_delay_a: float = 5.0
@export var first_delay_b: float = 8.0
## intervalo entre largadas do MESMO helicoptero: comeca largo e aperta ate ao fim da fila
@export var gap_start_min: float = 4.0
@export var gap_start_max: float = 6.5
@export var gap_end_min: float = 2.5
@export var gap_end_max: float = 4.0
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
var _started: bool = false


func _ready() -> void:
	_queues = [QUEUE_A.duplicate(), QUEUE_B.duplicate()]
	_sizes = [QUEUE_A.size(), QUEUE_B.size()]
	_timers = [first_delay_a, first_delay_b]
	_quota = QUEUE_A.size() + QUEUE_B.size()
	# carrega tudo ja (evita soluco ao largar o primeiro de cada tipo)
	for key in ENEMY_PATHS:
		_scenes[key] = load(ENEMY_PATHS[key])
	var paths := [heli_a_path, heli_b_path]
	for i in paths.size():
		var h := get_node_or_null(paths[i]) as Node3D
		if h == null:
			push_warning("HordeDirector: helicoptero %d nao encontrado" % i)
		else:
			h.connect("dropped", _on_dropped)
		_helis.append(h)
	# o GameManager regista no frame 1 (e acha 0 inimigos no grupo): so depois defino a quota
	await get_tree().process_frame
	await get_tree().process_frame
	_gm = get_node_or_null("../GameManager")
	if _gm != null:
		_gm.total_enemies = _quota
		_gm.enemies_remaining = _quota
		_gm.enemy_count_changed.emit(_quota)
	_started = true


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
		var h: Node3D = _helis[i]
		if h == null or _queues[i].is_empty():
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
	var p := 1.0 - float(_queues[i].size()) / float(maxi(_sizes[i], 1))
	return randf_range(lerpf(gap_start_min, gap_end_min, p), lerpf(gap_start_max, gap_end_max, p))


## Liga o inimigo acabado de largar ao GameManager e acorda-o virado para o player.
func _on_dropped(e: Node) -> void:
	if _gm != null:
		# o GameManager conta por tree_exited (morte, explosao ou queda no abismo)
		e.tree_exited.connect(_gm._on_enemy_died)
	_alive.append(e)
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p != null:
		e.set("last_seen_x", p.global_position.x)
	if e.has_method("_enter_alert"):
		e.call("_enter_alert", 0.4)
