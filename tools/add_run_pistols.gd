extends SceneTree
# Adiciona a animacao "run_pistols" (corrida com duas pistolas, feita no Blender) ao player_animations.res.
# Os dados vem de res://tools/run_pistols_data.json (rotacoes globais por osso, relativas ao repouso, + posicao do Hips).
# Uso: Godot --headless --path <projeto> --script res://tools/add_run_pistols.gd
# Se o build_anim_library.gd for corrido de novo, volta a correr este script (ele recria a biblioteca so com as FBX do Mixamo).

const LIB_PATH := "res://models/player/character/player_animations.res"
const DATA_PATH := "res://tools/run_pistols_data.json"
const ANIM_NAME := "run_pistols"
# Unidades do esqueleto: 1 unidade do Blender (m) = 0.01 aqui (o Armature do Godot tem escala 100).
const POS_SCALE := 0.01
# O ultimo frame do Blender repete o primeiro: fica de fora para o loop nao ter um frame duplicado.
const SKIP_LAST_FRAME := true
const TRACK_PREFIX := "Armature/Skeleton3D:"

func _find_sk(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_sk(c)
		if r:
			return r
	return null

func _init() -> void:
	_run()

func _run() -> void:
	var txt := FileAccess.get_file_as_string(DATA_PATH)
	var data: Dictionary = JSON.parse_string(txt)
	if data.is_empty():
		print("ERRO: sem dados em ", DATA_PATH)
		quit(1)
		return
	var fps: float = float(data["fps"])
	var frames: int = int(data["frames"])
	if SKIP_LAST_FRAME:
		frames -= 1
	var bones: Dictionary = data["bones"]
	var hips_pos: Array = data["hips_pos"]

	var base := (load("res://models/player/character/base.fbx") as PackedScene).instantiate()
	var sk := _find_sk(base)
	var count := sk.get_bone_count()
	var rest_g: Array[Quaternion] = []
	var rest_l: Array[Quaternion] = []
	for i in range(count):
		rest_g.append(sk.get_bone_global_rest(i).basis.orthonormalized().get_rotation_quaternion())
		rest_l.append(sk.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion())

	var anim := Animation.new()
	anim.length = float(frames) / fps
	anim.loop_mode = Animation.LOOP_LINEAR
	var tracks := {}
	for i in range(count):
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, NodePath(TRACK_PREFIX + sk.get_bone_name(i)))
		tracks[i] = tr
	var hips_i := sk.find_bone("Hips")
	var hips_tr := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(hips_tr, NodePath(TRACK_PREFIX + "Hips"))

	var missing := 0
	for f in range(frames):
		var t := float(f) / fps
		var g: Array[Quaternion] = []
		g.resize(count)
		var done: Array[bool] = []
		done.resize(count)
		done.fill(false)
		# Calcula globais respeitando a hierarquia (pai antes do filho, qualquer ordem de indices).
		for i in range(count):
			_global_pose(sk, i, f, bones, rest_g, g, done)
		for i in range(count):
			var p := sk.get_bone_parent(i)
			var local: Quaternion
			if sk.get_bone_name(i) in bones:
				local = (g[p].inverse() * g[i]) if p >= 0 else g[i]
			else:
				local = rest_l[i]
				missing += 1
			anim.rotation_track_insert_key(tracks[i], t, local.normalized())
		var hp: Array = hips_pos[f]
		anim.position_track_insert_key(hips_tr, t, Vector3(hp[0], hp[1], hp[2]) * POS_SCALE)

	var lib := load(LIB_PATH) as AnimationLibrary
	if lib.has_animation(ANIM_NAME):
		lib.remove_animation(ANIM_NAME)
	lib.add_animation(ANIM_NAME, anim)
	var err := ResourceSaver.save(lib, LIB_PATH)
	print("SAVE ", LIB_PATH, " err=", err, " ", ANIM_NAME, " len=", snappedf(anim.length, 0.001), " tracks=", anim.get_track_count(), " ossos sem dados=", missing, " animacoes=", lib.get_animation_list().size())
	base.free()
	quit()

func _global_pose(sk: Skeleton3D, i: int, f: int, bones: Dictionary, rest_g: Array[Quaternion], g: Array[Quaternion], done: Array[bool]) -> void:
	if done[i]:
		return
	var name := sk.get_bone_name(i)
	if name in bones:
		var q: Array = bones[name][f]
		g[i] = (Quaternion(q[0], q[1], q[2], q[3]).normalized() * rest_g[i]).normalized()
	else:
		var p := sk.get_bone_parent(i)
		if p >= 0:
			_global_pose(sk, p, f, bones, rest_g, g, done)
			g[i] = g[p] * (rest_g[p].inverse() * rest_g[i])
		else:
			g[i] = rest_g[i]
	done[i] = true