extends AnimationPlayer
## Escolhe animacoes do Mixamo a partir do estado do Player (nao altera a logica do player.gd).
## Fica em Player/Model/base/AnimationPlayer. Biblioteca: player_animations.res (default "").

const BLEND := 0.12
# Corrida com duas pistolas (feita no Blender): ciclo de 0.7 s, mais lento que o Sprint (0.5 s), por isso acelera-se para manter a cadencia.
const RUN_PISTOLS_SPEED := 1.4
# Salto (tools/add_jump_anims.gd): cambalhota do salto duplo mais rapida; aterragem curta so se esteve no ar um bocado.
const DOUBLE_JUMP_SPEED := 1.3
const LAND_SPEED := 2.0
const LAND_MS := 230
const LAND_MIN_AIR_MS := 250
# Mira das duas pistolas: os bracos (so a elevacao) seguem a mira do player. As animacoes *_pistols de tiro/salto
# apontam os antebracos a cerca de AIM_BASE_DEG acima da horizontal; o desvio ate a mira real e somado por cima.
const AIM_BASE_DEG := 10.0
const AIM_SMOOTH := 18.0
const AIM_BLEND_RATE := 8.0
# Quanto do angulo da mira vira inclinacao do tronco (0.2 = mira a 60 graus inclina o peito 12 graus).
const AIM_LEAN := 0.2
# Acoes de uma so vez: [animacao, velocidade]
const ACTIONS := {
	"reload": 1.0,
	"melee": 3.0,
	"grenade": 3.0,
	"grenade_throw": 2.2,
	"special": 2.5,
	"hit": 2.5,
}
# Mistura de entrada propria (a granada sai logo, por isso o gesto nao pode ser engolido pela mistura normal).
const ACTION_BLEND := {"grenade_throw": 0.03}

var _p: CharacterBody3D
var _lock: String = ""
var _prev_melee_cd: float = 0.0
var _prev_throw_cd: float = 0.0
var _prev_special: bool = false
var _prev_reloading: bool = false
var _prev_health: int = -1
var _dead_played: bool = false
var _was_air: bool = false
var _air_start_ms: int = 0
var _land_until_ms: int = 0
var _skel: Skeleton3D
var _aim_bones: Array[int] = []
var _lean_bones: Array[int] = []
var _head_bone: int = -1
var _aim_on: bool = false
var _aim_target: float = 0.0
var _aim_w: float = 0.0
var _aim_angle: float = 0.0

func _ready() -> void:
	_p = owner as CharacterBody3D
	if _p == null:
		set_physics_process(false)
		return
	animation_finished.connect(_on_finished)
	if _p.has_signal("health_changed"):
		_p.health_changed.connect(_on_health_changed)
	_play("idle", 1.0)
	_skel = _p.get_node_or_null("Model/base/Armature/Skeleton3D") as Skeleton3D
	if _skel != null:
		for bone_name in ["LeftArm", "RightArm"]:
			var bi := _skel.find_bone(bone_name)
			if bi >= 0:
				_aim_bones.append(bi)
		mixer_applied.connect(_apply_aim)
		for bone_name in ["Spine1", "Spine2"]:
			var ci := _skel.find_bone(bone_name)
			if ci >= 0:
				_lean_bones.append(ci)
		_head_bone = _skel.find_bone("Head")

# Elevacao da mira (rad, + = para cima) no plano de jogo, como o tiro a usa: mira arrastada, memoria ou horizontal.
func _aim_elevation() -> float:
	var d = _p.get("fire_aim_dir")
	if not (d is Vector3) or d == Vector3.ZERO:
		d = Vector3.ZERO
		if _p.has_method("has_fire_memory") and _p.has_fire_memory():
			var m = _p.get("fire_aim_memory")
			if m is Vector3:
				d = m
	if d == Vector3.ZERO:
		return 0.0
	return atan2(d.y, absf(d.x))

# Corre depois de a animacao escrever as poses: roda os dois bracos (em bloco, em torno do ombro) para a mira.
func _apply_aim() -> void:
	var dt := get_process_delta_time()
	_aim_w = move_toward(_aim_w, 1.0 if _aim_on else 0.0, dt * AIM_BLEND_RATE)
	_aim_angle = lerpf(_aim_angle, _aim_target, 1.0 - exp(-AIM_SMOOTH * dt))
	if _aim_w <= 0.001 or _skel == null:
		return
	# Tronco: inclina para tras ao mirar para cima (e para a frente ao mirar para baixo); a cabeca compensa metade.
	var lean := _aim_angle * AIM_LEAN * _aim_w
	for chest in _lean_bones:
		_rot_global(chest, Quaternion(Vector3.RIGHT, -lean * 0.5))
	if _head_bone >= 0:
		_rot_global(_head_bone, Quaternion(Vector3.RIGHT, lean * 0.5))
	# Os bracos acompanham o peito, por isso o desvio ate a mira desconta a inclinacao.
	var delta_rad := (_aim_angle - deg_to_rad(AIM_BASE_DEG)) * _aim_w - lean
	# Espaco do esqueleto: frente = -Y, cima = +Z. Levantar = rodar em X com angulo negativo.
	var r := Quaternion(Vector3.RIGHT, -delta_rad)
	for bi in _aim_bones:
		_rot_global(bi, r)

# Aplica R (espaco do esqueleto) a rotacao global do osso, mantendo os filhos presos a ele.
func _rot_global(bi: int, r: Quaternion) -> void:
	var bp := _skel.get_bone_parent(bi)
	var gp := Quaternion.IDENTITY
	if bp >= 0:
		gp = _skel.get_bone_global_pose(bp).basis.orthonormalized().get_rotation_quaternion()
	_skel.set_bone_pose_rotation(bi, (gp.inverse() * r * gp * _skel.get_bone_pose_rotation(bi)).normalized())

# Duas pistolas ativas = arma padrao equipada (mesma condicao do dual_pistols.gd).
func _use_pistols_run() -> bool:
	if not has_animation("run_pistols"):
		return false
	if _p.get("dual_pistols") != true or not _p.has_method("current_weapon"):
		return false
	return _p.current_weapon() == _p.get("default_weapon")

# Com as duas pistolas devolve a variante "<base>_pistols" (shoot_pistols, shoot_run_pistols); senao a animacao normal.
func _pistols_variant(base: String) -> String:
	var variant := base + "_pistols"
	if has_animation(variant) and _use_pistols_run():
		return variant
	return base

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
	play(name, ACTION_BLEND.get(name, BLEND), speed)

# Subida do salto: toca uma vez e fica na ultima pose (ate passar a queda). Se a animacao nova nao existir, usa a antiga do Mixamo.
func _play_air(new_name: String, old_name: String, speed: float) -> void:
	if not has_animation(new_name):
		_play(old_name, 1.6)
		return
	var name := _pistols_variant(new_name)
	if assigned_animation == name:
		return
	play(name, BLEND, speed)

func _physics_process(_delta: float) -> void:
	if _p == null:
		return
	_aim_on = false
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
		_start_action("grenade_throw" if has_animation("grenade_throw") else "grenade")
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
	var now := Time.get_ticks_msec()
	_aim_on = shooting and _use_pistols_run()
	if _aim_on:
		_aim_target = _aim_elevation()
	if not _p.is_on_floor():
		if not _was_air:
			_was_air = true
			_air_start_ms = now
		if v.y > 0.5:
			var jumps: int = int(_p.get("jumps_done") if _p.get("jumps_done") != null else 1)
			if jumps >= 2:
				_play_air("double_jump_air", "double_jump", DOUBLE_JUMP_SPEED)
			else:
				_play_air("jump_up", "jump", 1.0)
		else:
			_play(_pistols_variant("fall"), 1.0)
		return
	if _was_air:
		# Aterragem: so amortece se esteve no ar um bocado (nao em pequenos degraus).
		_was_air = false
		if now - _air_start_ms > LAND_MIN_AIR_MS and has_animation("land"):
			_land_until_ms = now + LAND_MS
	if now < _land_until_ms and absf(v.x) <= 0.3 and not shooting and has_animation("land"):
		_play(_pistols_variant("land"), LAND_SPEED)
		return
	if absf(v.x) > 0.3:
		var facing: float = 1.0 if _p.get("facing_right") != false else -1.0
		if shooting:
			_play(_pistols_variant("shoot_run"), 1.0)
		elif v.x * facing < 0.0:
			_play("run_back", 1.0)
		else:
			if _use_pistols_run():
				_play("run_pistols", RUN_PISTOLS_SPEED)
			else:
				_play("run", 1.0)
	else:
		_play(_pistols_variant("shoot") if shooting else _pistols_variant("idle"), 1.0)
