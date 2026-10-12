extends Node
# Pre-aquece recursos e efeitos no arranque do nivel, para o primeiro tiro
# nao compilar shaders nem carregar recursos em pleno jogo (Android).
# As instancias ficam com process_mode desativado (sem fisica nem logica) e uma
# cortina preta esconde o pre-aquecimento. Nada aqui causa dano, tremor ou som audivel.
# So corre uma vez por sessao: os shaders ficam em cache, entao os restarts nao repetem.

const SCENES := [
	"res://scenes/bullet/bullet.tscn",
	"res://scenes/bullet/homing_bullet.tscn",
	"res://scenes/enemy/enemy_bullet.tscn",
	"res://scenes/pickups/health_pickup.tscn",
	"res://scenes/pickups/ammo_pickup.tscn",
	"res://scenes/pickups/grenade_pickup.tscn",
]
const SFX_KINDS := ["shot", "hit", "boom", "death", "reload", "swing"]

static var _done: bool = false

@export var enabled: bool = true
# tempo da cortina preta, em segundos reais (as particulas do aquecimento vivem 0,15 s)
@export var cover_time: float = 0.35
# distancia a frente da camara onde os objetos sao desenhados
@export var distance: float = 8.0


func _ready() -> void:
	if enabled and not _done:
		_done = true
		_run()


func _run() -> void:
	# espera a camara e o player existirem
	await get_tree().process_frame
	await get_tree().process_frame

	var cam := get_viewport().get_camera_3d()
	if cam == null:
		push_warning("[Warmup] sem camara ativa; pre-aquecimento ignorado")
		return

	var t0 := Time.get_ticks_msec()

	# cortina preta por cima de tudo
	var layer := CanvasLayer.new()
	layer.layer = 100
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(cover)
	add_child(layer)

	var pos: Vector3 = cam.global_position - cam.global_transform.basis.z * distance
	var temp: Array = []

	# cenas: carregadas e desenhadas uma vez, sem logica nem fisica
	for path in SCENES:
		if not ResourceLoader.exists(path):
			continue
		var ps := load(path) as PackedScene
		if ps == null:
			continue
		var n := ps.instantiate()
		n.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(n)
		if n is Node3D:
			(n as Node3D).global_position = pos
		temp.append(n)

	# efeitos do Fx: flash de cano (esfera unshaded) e burst (CPUParticles3D + BoxMesh unshaded).
	# spark, death_burst e explosion usam exatamente estes dois caminhos, so mudam os numeros.
	# Nao chamamos Fx.explosion: toca o "boom" a 0 dB e treme a camara.
	Fx.muzzle_flash(get_tree(), pos)
	Fx.burst(get_tree(), pos, Color(1.0, 0.85, 0.3), 6, 1.0, 0.1, 0.15)

	# sons: inicializa o caminho de audio, praticamente inaudivel (-60 dB)
	for kind in SFX_KINDS:
		Fx.sfx(get_tree(), kind, -60.0, 1.0)

	# mantem a cortina com tempo real (ignora o time_scale)
	await get_tree().create_timer(cover_time, true, false, true).timeout

	for n in temp:
		if is_instance_valid(n):
			n.queue_free()
	layer.queue_free()
	print("[Warmup] concluido em %d ms" % (Time.get_ticks_msec() - t0))
