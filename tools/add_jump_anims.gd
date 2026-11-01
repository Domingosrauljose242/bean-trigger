extends SceneTree
# Cria animacoes de salto melhoradas no player_animations.res (a partir de "jump", "double_jump" e "fall" do Mixamo):
#   jump_up / double_jump_air  -> so a fase de impulso/subida (sem o agachamento inicial que o Mixamo tem)
#   land                       -> amortecer a aterragem (agachar e levantar)
#   *_pistols                  -> mesmas animacoes com os dois bracos apontados a frente (para as duas pistolas)
#   fall_pistols               -> queda com os bracos das pistolas
# Tambem fixa a posicao X/Y da anca (o Mixamo "jump" avanca ~1.5x a altura da anca, o que faria o corpo deslizar para fora da colisao).
# Requer a "run_pistols" ja na biblioteca (tools/add_run_pistols.gd). Idempotente: pode correr-se varias vezes.
# Uso: Godot --headless --path <projeto> --script res://tools/add_jump_anims.gd

const LIB_PATH := "res://models/player/character/player_animations.res"
const HZ := 30.0
const REF_ANIM := "run_pistols"
const REF_TIME := 0.35
const NO_ARMS := 999.0

# [origem, destino, t0, t1, loop, levantar braco (graus), levantar antebraco (graus)]
const JOBS := [
	["jump", "jump_up", 0.84, 1.15, false, NO_ARMS, 0.0],
	["jump", "jump_up_pistols", 0.84, 1.15, false, 35.0, 3.0],
	["double_jump", "double_jump_air", 0.30, 0.85, false, NO_ARMS, 0.0],
	["double_jump", "double_jump_air_pistols", 0.30, 0.85, false, 35.0, 3.0],
	["jump", "land", 1.32, 1.80, false, NO_ARMS, 0.0],
	["jump", "land_pistols", 1.32, 1.80, false, 20.0, -4.0],
	["fall", "fall_pistols", 0.0, 1.0, true, 35.0, 3.0],
	# Granada: so o arremesso do Mixamo (braco ja atras -> largar a ~t=1.9 -> recuperar), sem apanhar a granada nem a armar.
	# A granada sai no mesmo instante em que a animacao comeca, por isso o gesto tem de comecar quase no momento de largar. Campo 7: parte da passada da anca que fica.
	["grenade", "grenade_throw", 1.78, 2.45, false, NO_ARMS, 0.0, 0.5],
]

var sk: Skeleton3D
var n: int
var hips_i: int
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

func _hips_pos(anim: Animation, t: float) -> Vector3:
	for tr in range(anim.get_track_count()):
		if anim.track_get_type(tr) == Animation.TYPE_POSITION_3D and sk.find_bone(String(anim.track_get_path(tr)).get_slice(":", 1)) == hips_i:
			return anim.position_track_interpolate(tr, t)
	return rest_p[hips_i]

func _dir(g: Array[Quaternion], a: String, b: String) -> Vector3:
	return (g[sk.find_bone(a)] * rest_p[sk.find_bone(b)]).normalized().snappedf(0.01)

func _init() -> void:
	var base := (load("res://models/player/character/base.fbx") as PackedScene).instantiate()
	sk = _find_sk(base)
	n = sk.get_bone_count()
	hips_i = sk.find_bone("Hips")
	for i in range(n):
		parent.append(sk.get_bone_parent(i))
		rest_p.append(sk.get_bone_rest(i).origin)
		rest_q.append(sk.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion())
	var lib := load(LIB_PATH) as AnimationLibrary
	for need in [REF_ANIM, "idle", "jump", "double_jump", "fall", "grenade"]:
		if not lib.has_animation(need):
			print("ERRO: falta a animacao ", need)
			quit(1)
			return

	var ref_g := _globals(_locals(lib.get_animation(REF_ANIM), REF_TIME))
	var idle_hips := _hips_pos(lib.get_animation("idle"), 0.0)
	var sides := {}
	for side in ["Left", "Right"]:
		sides[side] = {"a": sk.find_bone(side + "Arm"), "f": sk.find_bone(side + "ForeArm"), "h": sk.find_bone(side + "Hand")}

	for job in JOBS:
		var src := lib.get_animation(job[0])
		var t0: float = job[2]
		var t1: float = minf(job[3], src.length)
		var looped: bool = job[4]
		var rel_chest := String(job[1]).begins_with("double_jump")
		var chest := sk.find_bone("Spine2")
		var span := t1 - t0
		var steps := int(ceil(span * HZ))
		var step := span / float(steps)
		var count := steps if looped else steps + 1
		var dst := Animation.new()
		dst.length = span
		dst.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
		var rot_map := {}
		var other: Array = []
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
				other.append([tr, d, ty, sk.find_bone(String(path).get_slice(":", 1))])
		for kf in range(count):
			var tl := float(kf) * step
			var t := t0 + tl
			var q := _locals(src, t)
			if float(job[5]) != NO_ARMS:
				var g := _globals(q)
				for side in ["Left", "Right"]:
					var s: Dictionary = sides[side]
					var ga := Quaternion(Vector3.RIGHT, -deg_to_rad(float(job[5]))) * ref_g[s["a"]]
					var gf := Quaternion(Vector3.RIGHT, -deg_to_rad(float(job[6]))) * ref_g[s["f"]]
					var gh := Quaternion(Vector3.RIGHT, -deg_to_rad(float(job[6]))) * ref_g[s["h"]]
					if rel_chest:
						# Salto duplo = cambalhota: os bracos acompanham o peito em vez de ficarem fixos no espaco.
						var cg := g[chest]
						var ci := ref_g[chest].inverse()
						ga = cg * Quaternion(Vector3.RIGHT, -deg_to_rad(float(job[5]))) * (ci * ref_g[s["a"]])
						gf = cg * Quaternion(Vector3.RIGHT, -deg_to_rad(float(job[6]))) * (ci * ref_g[s["f"]])
						gh = cg * Quaternion(Vector3.RIGHT, -deg_to_rad(float(job[6]))) * (ci * ref_g[s["h"]])
					q[s["a"]] = (g[parent[s["a"]]].inverse() * ga).normalized()
					q[s["f"]] = (ga.inverse() * gf).normalized()
					q[s["h"]] = (gf.inverse() * gh).normalized()
			for bi in rot_map:
				dst.rotation_track_insert_key(rot_map[bi], tl, q[bi])
			for o in other:
				if o[2] == Animation.TYPE_POSITION_3D:
					var p := src.position_track_interpolate(o[0], t)
					if o[3] == hips_i:
						# So parte do deslocamento para a frente/lado da anca fica (job[7], por defeito 0): a altura vem sempre da animacao.
						var keep: float = float(job[7]) if job.size() > 7 else 0.0
						p = Vector3(idle_hips.x + (p.x - idle_hips.x) * keep, idle_hips.y + (p.y - idle_hips.y) * keep, p.z)
					dst.position_track_insert_key(o[1], tl, p)
				elif o[2] == Animation.TYPE_SCALE_3D:
					dst.scale_track_insert_key(o[1], tl, src.scale_track_interpolate(o[0], t))
		if lib.has_animation(job[1]):
			lib.remove_animation(job[1])
		lib.add_animation(job[1], dst)
		print("ADD ", job[1], " len=", snappedf(dst.length, 0.001), " loop=", dst.loop_mode, " keys=", count)

	print("SAVE err=", ResourceSaver.save(lib, LIB_PATH), " animacoes=", lib.get_animation_list().size())

	# Verificacao: altura da anca e direcao dos antebracos.
	for job in JOBS:
		var a := lib.get_animation(job[1])
		print("== ", job[1])
		for k in range(5):
			var t := a.length * float(k) / 4.0
			var g := _globals(_locals(a, minf(t, a.length)))
			var hp := _hips_pos(a, minf(t, a.length))
			print("  t=", snappedf(t, 0.01), " hips=", (hp * 1000.0).snappedf(0.01), " L.Fore=", _dir(g, "LeftForeArm", "LeftHand"), " R.Fore=", _dir(g, "RightForeArm", "RightHand"))
	base.free()
	quit()
