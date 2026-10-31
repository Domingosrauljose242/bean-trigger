extends SceneTree
# Cria "shoot_pistols" (parado) e "shoot_run_pistols" (a correr) no player_animations.res, para as duas pistolas.
# Parte das animacoes "shoot" e "shoot_run" do Mixamo (pernas, tronco, ombros ficam iguais) e refaz so os bracos:
# os dois bracos esticados para a frente (pose da "run_pistols") com recuo alternado esquerda/direita.
# Requer a "run_pistols" ja na biblioteca (tools/add_run_pistols.gd).
# Uso: Godot --headless --path <projeto> --script res://tools/add_shoot_pistols.gd
# Se o build_anim_library.gd for corrido de novo, voltar a correr add_run_pistols.gd e depois este.

const LIB_PATH := "res://models/player/character/player_animations.res"
const SAMPLE_HZ := 60.0
# Pose de referencia dos bracos (rotacoes globais) tirada da run_pistols neste instante (ombros de frente).
const REF_ANIM := "run_pistols"
const REF_TIME := 0.35
# Levantar o braco (graus, a partir de "pendurado") e o antebraco (a partir da referencia, quase horizontal).
const ARM_RAISE_DEG := 50.0
const FORE_RAISE_DEG := 2.0
# Recuo: pico (graus) no antebraco; o braco leva 50% e a mao 130%.
const KICK_DEG := 14.0
const KICK_RISE := 0.02
const KICK_DECAY := 0.06

# [nome origem, nome destino, fase do tiro esquerda (s), fase direita (s)]
const JOBS := [
	["shoot", "shoot_pistols", 0.0, 0.1335, ARM_RAISE_DEG, FORE_RAISE_DEG, 1.0, SAMPLE_HZ, 0.0, TWIST_FIX, 1.0],
	["shoot_run", "shoot_run_pistols", 0.0, 0.2835, ARM_RAISE_DEG, FORE_RAISE_DEG, 1.0, SAMPLE_HZ, 0.0, TWIST_FIX, 1.0],
	# Idle: pistolas em baixo, antebracos para a frente e ligeiramente para baixo, sem recuo, com um leve balanco (4 ciclos no loop).
	["idle", "idle_pistols", 0.0, 0.0, 8.0, -15.0, 0.0, 30.0, 1.5, 0.0, 0.0],
]

# Tronco nas animacoes de tiro (campos 9 e 10 de JOBS): TWIST_FIX = quanto da torcao do tronco/ombros do Mixamo se corrige
# (1 = ombros de frente); o tronco anda com o recuo (inclina para tras e roda um pouco para o lado da pistola que dispara).
const TWIST_FIX := 0.7
const NECK_STRAIGHT := 0.4
const HEAD_STRAIGHT := 0.85
const LEAN_PER_KICK := 0.25
const TWIST_PER_KICK := 0.3

var sk: Skeleton3D
var n: int
var parent: Array[int] = []
var rest_p: Array[Vector3] = []
var rest_q: Array[Quaternion] = []

func _find_sk(nd: Node) -> Skeleton3D:
	if nd is Skeleton3D:
		return nd
	for c in nd.get_children():
		var r := _find_sk(c)
		if r:
			return r
	return null

func _locals(anim: Animation, t: float) -> Array[Quaternion]:
	var q: Array[Quaternion] = []
	q.resize(n)
	for i in range(n):
		q[i] = rest_q[i]
	for tr in range(anim.get_track_count()):
		if anim.track_get_type(tr) != Animation.TYPE_ROTATION_3D:
			continue
		var bi := sk.find_bone(String(anim.track_get_path(tr)).get_slice(":", 1))
		if bi >= 0:
			q[bi] = anim.rotation_track_interpolate(tr, t)
	return q

func _globals(q: Array[Quaternion]) -> Array[Quaternion]:
	var g: Array[Quaternion] = []
	g.resize(n)
	var done: Array[bool] = []
	done.resize(n)
	done.fill(false)
	for i in range(n):
		_g(i, q, g, done)
	return g

func _g(i: int, q: Array[Quaternion], g: Array[Quaternion], done: Array[bool]) -> void:
	if done[i]:
		return
	if parent[i] < 0:
		g[i] = q[i]
	else:
		_g(parent[i], q, g, done)
		g[i] = g[parent[i]] * q[i]
	done[i] = true

func _dir(g: Array[Quaternion], a: String, b: String) -> Vector3:
	return (g[sk.find_bone(a)] * rest_p[sk.find_bone(b)]).normalized().snappedf(0.01)

# Roda um osso em espaco do esqueleto (R aplicada a rotacao global do osso), mantendo os filhos presos a ele.
func _rot_global(q: Array[Quaternion], bone: int, r: Quaternion) -> void:
	var gp := Quaternion.IDENTITY
	if parent[bone] >= 0:
		gp = _globals(q)[parent[bone]]
	q[bone] = (gp.inverse() * r * gp * q[bone]).normalized()

func _slerp_short(a: Quaternion, b: Quaternion, w: float) -> Quaternion:
	var tgt := b if a.dot(b) >= 0.0 else -b
	return a.slerp(tgt, w).normalized()

# Endireita ombros/cabeca e da ao tronco um leve movimento com o recuo (kl/kr = recuo esquerdo/direito, rad).
func _torso(q: Array[Quaternion], ref_g: Array[Quaternion], head_ref: Array[Quaternion], fix: float, motion: float, kl: float, kr: float) -> void:
	var spine: Array[int] = [sk.find_bone("Spine"), sk.find_bone("Spine1"), sk.find_bone("Spine2")]
	# Torcao do peito (em torno de Z, cima) em relacao a pose de referencia (ombros de frente).
	var g := _globals(q)
	var rel := g[spine[2]] * ref_g[spine[2]].inverse()
	var twist := 2.0 * atan2(rel.z, rel.w)
	if twist > PI:
		twist -= TAU
	elif twist < -PI:
		twist += TAU
	var lean := (kl + kr) * LEAN_PER_KICK * motion
	var sway := (kl - kr) * TWIST_PER_KICK * motion
	for i in range(3):
		# Cada osso da coluna leva 1/3 da correcao da torcao; o recuo (inclinar para tras, rodar) so nos dois de cima.
		var yaw := -twist * fix / 3.0
		var pitch := 0.0
		if i > 0:
			yaw += sway * 0.5
			pitch = -lean * 0.5  # inclinar para tras = rodar em X com angulo negativo
		_rot_global(q, spine[i], Quaternion(Vector3.BACK, yaw) * Quaternion(Vector3.RIGHT, pitch))
	if fix > 0.0:
		var neck := sk.find_bone("Neck")
		var head := sk.find_bone("Head")
		if neck >= 0 and head >= 0:
			g = _globals(q)
			var gn := _slerp_short(g[neck], head_ref[neck], NECK_STRAIGHT)
			q[neck] = (g[parent[neck]].inverse() * gn).normalized()
			g = _globals(q)
			var gh := _slerp_short(g[head], head_ref[head], HEAD_STRAIGHT)
			q[head] = (g[neck].inverse() * gh).normalized()

func _kick(t: float, phase: float, length: float, looped: bool) -> float:
	var u := t - phase
	if u < 0.0:
		if looped:
			u += length
		else:
			return 0.0
	if u < KICK_RISE:
		return deg_to_rad(KICK_DEG) * u / KICK_RISE
	return deg_to_rad(KICK_DEG) * exp(-(u - KICK_RISE) / KICK_DECAY)

func _init() -> void:
	_run()

func _run() -> void:
	var base := (load("res://models/player/character/base.fbx") as PackedScene).instantiate()
	sk = _find_sk(base)
	n = sk.get_bone_count()
	for i in range(n):
		parent.append(sk.get_bone_parent(i))
		rest_p.append(sk.get_bone_rest(i).origin)
		rest_q.append(sk.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion())
	var lib := load(LIB_PATH) as AnimationLibrary
	if not lib.has_animation(REF_ANIM):
		print("ERRO: falta a animacao ", REF_ANIM, " (corre tools/add_run_pistols.gd primeiro)")
		quit(1)
		return

	var sides := {}
	var ref_g := _globals(_locals(lib.get_animation(REF_ANIM), REF_TIME))
	# Cabeca/pescoco endireitam-se para a pose em pe do idle (a corrida inclina-se para a frente).
	var idle_g := _globals(_locals(lib.get_animation("idle"), 0.0))
	for side in ["Left", "Right"]:
		sides[side] = {
			"a": sk.find_bone(side + "Arm"),
			"f": sk.find_bone(side + "ForeArm"),
			"h": sk.find_bone(side + "Hand"),
		}
		for k in ["a", "f", "h"]:
			if sides[side][k] < 0:
				print("ERRO: osso em falta ", side, k)
				quit(1)
				return

	for job in JOBS:
		var src := lib.get_animation(job[0])
		var looped := src.loop_mode != Animation.LOOP_NONE
		var steps := int(ceil(src.length * float(job[7])))
		var step := src.length / float(steps)
		var count := steps if looped else steps + 1
		var dst := Animation.new()
		dst.length = src.length
		dst.loop_mode = src.loop_mode
		var rot_map := {}  # indice do osso -> track destino
		var other: Array = []  # [track origem, track destino, tipo]
		for tr in range(src.get_track_count()):
			var ty := src.track_get_type(tr)
			var path := src.track_get_path(tr)
			var d := dst.add_track(ty)
			dst.track_set_path(d, path)
			if ty == Animation.TYPE_ROTATION_3D:
				var bi := sk.find_bone(String(path).get_slice(":", 1))
				if bi >= 0:
					rot_map[bi] = d
			else:
				other.append([tr, d, ty])
		# O Mixamo nao tem faixas para todos os ossos (ex.: pescoco/cabeca ficam na pose de repouso): cria as que o tronco precisa.
		if float(job[9]) > 0.0 or float(job[10]) > 0.0:
			var prefix := ""
			for tr in range(src.get_track_count()):
				if src.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
					prefix = String(src.track_get_path(tr)).get_slice(":", 0)
					break
			for bone_name in ["Spine", "Spine1", "Spine2", "Neck", "Head"]:
				var bi := sk.find_bone(bone_name)
				if bi >= 0 and not rot_map.has(bi):
					var d := dst.add_track(Animation.TYPE_ROTATION_3D)
					dst.track_set_path(d, NodePath(prefix + ":" + bone_name))
					rot_map[bi] = d
		for kf in range(count):
			var t := float(kf) * step
			var q := _locals(src, t)
			if float(job[9]) > 0.0 or float(job[10]) > 0.0:
				var kl := _kick(t, job[2], src.length, looped) * float(job[6])
				var kr := _kick(t, job[3], src.length, looped) * float(job[6])
				_torso(q, ref_g, idle_g, float(job[9]), float(job[10]), kl, kr)
			var g := _globals(q)
			for side in ["Left", "Right"]:
				var s: Dictionary = sides[side]
				var phase: float = job[2] if side == "Left" else job[3]
				var kick := _kick(t, phase, src.length, looped) * float(job[6])
				var sway := sin(TAU * 4.0 * t / src.length) * deg_to_rad(float(job[8]))
				var raise_a := deg_to_rad(float(job[4])) + kick * 0.5 + sway
				var raise_f := deg_to_rad(float(job[5])) + kick - sway
				var raise_h := deg_to_rad(float(job[5])) + kick * 1.3 - sway
				# Levantar = rodar em torno do eixo X do esqueleto (frente = -Y, cima = +Z) com angulo negativo.
				var ga := Quaternion(Vector3.RIGHT, -raise_a) * ref_g[s["a"]]
				var gf := Quaternion(Vector3.RIGHT, -raise_f) * ref_g[s["f"]]
				var gh := Quaternion(Vector3.RIGHT, -raise_h) * ref_g[s["h"]]
				var pa: int = parent[s["a"]]
				q[s["a"]] = (g[pa].inverse() * ga).normalized()
				q[s["f"]] = (ga.inverse() * gf).normalized()
				q[s["h"]] = (gf.inverse() * gh).normalized()
			for bi in rot_map:
				dst.rotation_track_insert_key(rot_map[bi], t, q[bi])
			for o in other:
				if o[2] == Animation.TYPE_POSITION_3D:
					dst.position_track_insert_key(o[1], t, src.position_track_interpolate(o[0], t))
				elif o[2] == Animation.TYPE_SCALE_3D:
					dst.scale_track_insert_key(o[1], t, src.scale_track_interpolate(o[0], t))
		if lib.has_animation(job[1]):
			lib.remove_animation(job[1])
		lib.add_animation(job[1], dst)
		print("ADD ", job[1], " len=", snappedf(dst.length, 0.001), " loop=", dst.loop_mode, " tracks=", dst.get_track_count(), " keys=", count)

	var err := ResourceSaver.save(lib, LIB_PATH)
	print("SAVE ", LIB_PATH, " err=", err, " animacoes=", lib.get_animation_list().size())

	# Verificacao: direcoes dos bracos (espaco do esqueleto: frente = -Y, cima = +Z).
	for job in JOBS:
		for nm in [job[0], job[1]]:
			var a := lib.get_animation(nm)
			print("== ", nm)
			for k in range(5):
				var t := a.length * float(k) / 5.0
				var g := _globals(_locals(a, t))
				print("  t=", snappedf(t, 0.01), " L.Fore=", _dir(g, "LeftForeArm", "LeftHand"), " R.Fore=", _dir(g, "RightForeArm", "RightHand"), " chestL=", _dir(g, "Spine2", "LeftShoulder"), " chestR=", _dir(g, "Spine2", "RightShoulder"), " head=", _dir(g, "Head", "HeadTop_End"))
	base.free()
	quit()
