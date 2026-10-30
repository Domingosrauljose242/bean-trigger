extends SceneTree
# Gera res://models/player/character/player_animations.res a partir das FBX do Mixamo.
# Uso: Godot --headless --path <projeto> --script res://tools/build_anim_library.gd

const SRC := "res://models/characters/mixamo/"
const OUT := "res://models/player/character/player_animations.res"
const MAP := {
	"Rifle Idle": "idle",
	"Rifle Idle Looking Around": "idle_look",
	"Pistol Idle": "pistol_idle",
	"Sprint Forward": "run",
	"Run Backward": "run_back",
	"Rifle Jump": "jump",
	"Jump Loop": "fall",
	"Running Forward Flip": "double_jump",
	"Firing Rifle Standing": "shoot",
	"Firing Rifle Run": "shoot_run",
	"Shooting": "shoot_pistol",
	"Reloading": "reload",
	"Toss Grenade": "grenade",
	"Pistol Whip": "melee",
	"Wide Arm Spell Casting": "special",
	"Hit Reaction": "hit",
	"Rifle Death": "death",
	"Death From The Front": "death_front",
	"Standing React Large From Front": "stun",
}
const LOOPS := ["idle", "idle_look", "pistol_idle", "run", "run_back", "fall", "shoot_run"]

func _init() -> void:
	var lib := AnimationLibrary.new()
	for file_name in MAP.keys():
		var path: String = SRC + file_name + ".fbx"
		var ps := load(path) as PackedScene
		if ps == null:
			print("ERRO: nao carregou ", path)
			continue
		var inst := ps.instantiate()
		var ap := _find_player(inst)
		if ap == null:
			print("ERRO: sem AnimationPlayer em ", file_name)
			inst.free()
			continue
		var chosen: Animation = null
		for n in ap.get_animation_list():
			if n == "RESET":
				continue
			chosen = ap.get_animation(n)
			break
		if chosen == null:
			print("ERRO: sem animacao em ", file_name)
			inst.free()
			continue
		var anim: Animation = chosen.duplicate()
		var key: String = MAP[file_name]
		anim.loop_mode = Animation.LOOP_LINEAR if key in LOOPS else Animation.LOOP_NONE
		lib.add_animation(key, anim)
		print("OK ", key, " len=", snappedf(anim.length, 0.01), " tracks=", anim.get_track_count(), " ex=", anim.track_get_path(0))
		inst.free()
	var err := ResourceSaver.save(lib, OUT)
	print("SAVE ", OUT, " -> ", err, " animacoes=", lib.get_animation_list().size())
	quit()

func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_player(c)
		if r:
			return r
	return null
