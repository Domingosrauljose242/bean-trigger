class_name Fx
extends RefCounted
# Efeitos de "game feel": tremor de camera, faiscas, flash de cano e sons procedurais.
# Tudo estatico e gerado por codigo, sem assets (os sons sao sinteticos e provisorios).

# kind: [duracao s, freq inicial Hz, freq final Hz, mistura de ruido 0-1, volume 0-1]
const SOUND_DEFS: Dictionary = {
	"shot": [0.10, 900.0, 220.0, 0.50, 0.50],
	"heavy": [0.20, 500.0, 80.0, 0.60, 0.65],
	"minigun": [0.10, 180.0, 70.0, 0.95, 0.42],
	"special": [0.35, 1200.0, 100.0, 0.30, 0.60],
	"hit": [0.06, 300.0, 150.0, 0.80, 0.50],
	"death": [0.30, 220.0, 40.0, 0.70, 0.60],
	"hurt": [0.20, 150.0, 60.0, 0.50, 0.60],
	"pickup": [0.15, 500.0, 1100.0, 0.00, 0.40],
	"boom": [0.50, 120.0, 30.0, 0.70, 0.90],
	"reload": [0.18, 700.0, 300.0, 0.10, 0.40],
	"swing": [0.08, 600.0, 200.0, 0.30, 0.40],
}

static var _sounds: Dictionary = {}
# Modos de qualidade (telemoveis fracos, geridos pelo GameManager no Android).
# low_quality: metade das particulas. tiny: um quarto (ultimo recurso).
static var low_quality: bool = false
static var tiny: bool = false


# Centro do corpo: usa o CollisionShape3D filho; sem ele, 1 m acima da origem.
static func center(node: Node3D) -> Vector3:
	for child in node.get_children():
		if child is CollisionShape3D:
			return (child as Node3D).global_position
	return node.global_position + Vector3(0.0, 1.0, 0.0)


static func shake(tree: SceneTree, strength: float) -> void:
	for cam in tree.get_nodes_in_group("camera_rig"):
		if cam.has_method("add_shake"):
			cam.add_shake(strength)


static func warm_up() -> void:
	# Gera todos os sons de uma vez no inicio, para nao haver engasgo no primeiro uso.
	for kind in SOUND_DEFS:
		_get_sound(kind)


static func sfx(tree: SceneTree, kind: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStreamWAV = _get_sound(kind)
	if stream == null or tree.current_scene == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch * randf_range(0.93, 1.07)
	tree.current_scene.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


static func muzzle_flash(tree: SceneTree, pos: Vector3) -> void:
	if tree.current_scene == null:
		return
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.4)
	sphere.material = mat
	flash.mesh = sphere
	tree.current_scene.add_child(flash)
	flash.global_position = pos
	tree.create_timer(0.05, true, false, true).timeout.connect(flash.queue_free)


static func spark(tree: SceneTree, pos: Vector3) -> void:
	burst(tree, pos, Color(1.0, 0.85, 0.3), 5, 3.0, 0.07, 0.3)


static func death_burst(tree: SceneTree, pos: Vector3) -> void:
	burst(tree, pos, Color(1.0, 0.35, 0.1), 16, 4.5, 0.12, 0.6)


static func burst(tree: SceneTree, pos: Vector3, color: Color, amount: int, speed: float, size: float, life: float) -> void:
	if tree.current_scene == null:
		return
	if tiny:
		amount = maxi(int(amount / 4.0), 1)
	elif low_quality:
		amount = maxi(int(amount / 2.0), 2)
	var p := CPUParticles3D.new()
	# nasce parado e em coordenadas locais: so emite depois de posicionado (ver abaixo),
	# senao as particulas nascem na origem do mundo em vez de em "pos"
	p.emitting = false
	p.local_coords = true
	var box := BoxMesh.new()
	box.size = Vector3(size, size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	box.material = mat
	p.mesh = box
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -9.0, 0.0)
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	tree.create_timer(life + 0.3, true, false, true).timeout.connect(p.queue_free)


static func explosion(tree: SceneTree, pos: Vector3, radius: float) -> void:
	if tree.current_scene == null:
		return
	burst(tree, pos, Color(1.0, 0.5, 0.1), 28, radius * 1.6, 0.2, 0.7)
	burst(tree, pos, Color(0.25, 0.25, 0.25), 12, radius * 0.9, 0.3, 0.9)
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius * 0.5
	sphere.height = radius
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.7, 0.3)
	sphere.material = mat
	flash.mesh = sphere
	tree.current_scene.add_child(flash)
	flash.global_position = pos
	var tween := flash.create_tween()
	tween.tween_property(flash, "scale", Vector3.ONE * 1.8, 0.12)
	tween.tween_callback(flash.queue_free)
	sfx(tree, "boom", 0.0)
	shake(tree, 0.7)

static func _get_sound(kind: String) -> AudioStreamWAV:
	if not SOUND_DEFS.has(kind):
		return null
	if not _sounds.has(kind):
		var d: Array = SOUND_DEFS[kind]
		_sounds[kind] = _synth(d[0], d[1], d[2], d[3], d[4])
	return _sounds[kind]


static func _synth(duration: float, f0: float, f1: float, noise: float, volume: float) -> AudioStreamWAV:
	var rate: int = 22050
	var n: int = int(duration * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(n)
		phase += TAU * lerpf(f0, f1, t) / float(rate)
		var env: float = pow(1.0 - t, 2.0)
		var s: float = (sin(phase) * (1.0 - noise) + rng.randf_range(-1.0, 1.0) * noise) * env * volume
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
