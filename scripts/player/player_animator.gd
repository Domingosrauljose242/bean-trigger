extends AnimationPlayer
## Escolhe animacoes do Mixamo a partir do estado do Player (nao altera a logica do player.gd).
## Fica em Player/Model/base/AnimationPlayer. Biblioteca: player_animations.res (default "").

const BLEND := 0.12
# Corrida com duas pistolas (feita no Blender): ciclo de 0.7 s, mais lento que o Sprint (0.5 s), por isso acelera-se para manter a cadencia.
const RUN_PISTOLS_SPEED := 1.4
# Acoes de uma so vez: [animacao, velocidade]
const ACTIONS := {
	"reload": 1.0,
	"melee": 3.0,
	"grenade": 3.0,
	"special": 2.5,
	"hit": 2.5,
}

var _p: CharacterBody3D
var _lock: String = ""
var _prev_melee_cd: float = 0.0
var _prev_throw_cd: float = 0.0
var _prev_special: bool = false
var _prev_reloading: bool = false
var _prev_health: int = -1
var _dead_played: bool = false

func _ready() -> void:
	_p = owner as CharacterBody3D
	if _p == null:
		set_physics_process(false)
		return
	animation_finished.connect(_on_finished)
	if _p.has_signal("health_changed"):
		_p.health_changed.connect(_on_health_changed)
	_play("idle", 1.0)

# Duas pistolas ativas = arma padrao equipada (mesma condicao do dual_pistols.gd).
func _use_pistols_run() -> bool:
	if not has_animation("run_pistols"):
		return false
	if _p.get("dual_pistols") != true or not _p.has_method("current_weapon"):
		return false
	return _p.current_weapon() == _p.get("default_weapon")

func _on_health_changed(current: int, _max: int) -> void:
	if _prev_health >= 0 and current < _prev_health and current > 0:
		_start_action("hit")
	_prev_health = current

func _on_finished(anim: StringName) -> void:
	if String(anim) == _lock:
		_lock = ""

func _start_action(name: String, speed: float = -1.0) -> void:
	if _dead_played or not has_animation(name):
		return
	_lock = name
	_play(name, ACTIONS.get(name, 1.0) if speed < 0.0 else speed)

func _play(name: String, speed: float) -> void:
	if not has_animation(name):
		return
	if current_animation == name and is_playing():
		return
	play(name, BLEND, speed)

func _physics_process(_delta: float) -> void:
	if _p == null:
		return
	if _p.get("is_dead") == true:
		if not _dead_played:
			_dead_played = true
			_lock = ""
			play("death", BLEND, 1.0)
		return
	_dead_played = false

	# Deteta inicio de acoes (flancos).
	var melee_cd: float = _p.get("melee_cd") if _p.get("melee_cd") != null else 0.0
	var throw_cd: float = _p.get("throw_cd") if _p.get("throw_cd") != null else 0.0
	var special: bool = _p.get("special_active") == true
	var reloading: bool = _p.get("reloading") == true
	if reloading and not _prev_reloading:
		var left: float = _p.get("reload_left") if _p.get("reload_left") != null else 0.0
		var len: float = get_animation("reload").length if has_animation("reload") else 1.0
		_start_action("reload", clampf(len / maxf(left, 0.2), 0.6, 4.0))
	elif melee_cd > _prev_melee_cd and _prev_melee_cd <= 0.01:
		_start_action("melee")
	elif throw_cd > _prev_throw_cd and _prev_throw_cd <= 0.01:
		_start_action("grenade")
	elif special and not _prev_special:
		_start_action("special")
	_prev_melee_cd = melee_cd
	_prev_throw_cd = throw_cd
	_prev_special = special
	if _prev_reloading and not reloading and _lock == "reload":
		_lock = ""
	_prev_reloading = reloading

	if _lock != "":
		return

	# Locomocao.
	var v: Vector3 = _p.velocity
	var shooting: bool = _p.get("fire_aim_holding") == true or Time.get_ticks_msec() < int(_p.get("fire_hold_until_ms") if _p.get("fire_hold_until_ms") != null else 0) or Time.get_ticks_msec() - int(_p.get("last_shot_ms") if _p.get("last_shot_ms") != null else -100000) < 350
	if not _p.is_on_floor():
		if v.y > 0.5:
			var jumps: int = int(_p.get("jumps_done") if _p.get("jumps_done") != null else 1)
			_play("double_jump" if jumps >= 2 else "jump", 1.6)
		else:
			_play("fall", 1.0)
		return
	if absf(v.x) > 0.3:
		var facing: float = 1.0 if _p.get("facing_right") != false else -1.0
		if shooting:
			_play("shoot_run", 1.0)
		elif v.x * facing < 0.0:
			_play("run_back", 1.0)
		else:
			if _use_pistols_run():
				_play("run_pistols", RUN_PISTOLS_SPEED)
			else:
				_play("run", 1.0)
	else:
		_play("shoot" if shooting else "idle", 1.0)
