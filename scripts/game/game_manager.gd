extends Node

# Centraliza o estado do nivel: contagem de inimigos vivos,
# vida do player (via sinais) e decide quando o jogo acaba.

signal enemy_count_changed(remaining: int)
signal game_over
signal game_won

var total_enemies: int = 0
var enemies_remaining: int = 0
var game_ended: bool = false
# Refens: morrer qualquer um = derrota imediata; ganhar com refens = mensagem propria.
var total_hostages: int = 0
var end_message: String = ""
# Contador de FPS so em builds de debug (editor + APK debug). Na export release some.
var debug_fps_label: Label

func _ready() -> void:
	# Aguarda um frame para garantir que toda a cena (Player, Enemies) ja existe
	await get_tree().process_frame
	_register_enemies()
	_register_hostages()
	_connect_player()
	_build_debug_fps()
	_apply_mobile_quality()


# Telemoveis fracos (ex.: 2 GB RAM) nao aguentam 3D a resolucao cheia + sombras:
# o vsync cai de 60 para 30. No Android, renderiza o 3D a 70 % (a UI continua
# nitida), desliga sombras direcionais e corta particulas a metade. No PC nao muda nada.
func _apply_mobile_quality() -> void:
	if not OS.has_feature("android"):
		return
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 0.7
	Fx.low_quality = true
	var scene := get_tree().current_scene
	if scene != null:
		for light in scene.find_children("*", "DirectionalLight3D", true, false):
			(light as DirectionalLight3D).shadow_enabled = false


func _process(_delta: float) -> void:
	if debug_fps_label != null:
		debug_fps_label.text = "%d fps" % Engine.get_frames_per_second()


func _build_debug_fps() -> void:
	if not OS.has_feature("debug"):
		return
	var layer := CanvasLayer.new()
	layer.layer = 99
	add_child(layer)
	debug_fps_label = Label.new()
	debug_fps_label.position = Vector2(8, 8)
	debug_fps_label.add_theme_font_size_override("font_size", 28)
	debug_fps_label.add_theme_color_override("font_color", Color(0.2, 1.0, 0.2))
	debug_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	debug_fps_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(debug_fps_label)


func _register_enemies() -> void:
	var enemies = get_tree().get_nodes_in_group("enemy")
	total_enemies = enemies.size()
	enemies_remaining = total_enemies
	enemy_count_changed.emit(enemies_remaining)

	for enemy in enemies:
		# Cada enemy precisa emitir "tree_exited" quando morre (queue_free jÃ¡ faz isso)
		enemy.tree_exited.connect(_on_enemy_died)


func _connect_player() -> void:
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		players[0].died.connect(_on_player_died)


func _register_hostages() -> void:
	var hostages := get_tree().get_nodes_in_group("hostage")
	total_hostages = hostages.size()
	for h in hostages:
		if h.has_signal("died"):
			h.died.connect(_on_hostage_died)


func _on_hostage_died() -> void:
	if game_ended:
		return
	game_ended = true
	end_message = "Refem atingido!"
	game_over.emit()


func _on_enemy_died() -> void:
	if game_ended:
		return
	enemies_remaining -= 1
	enemy_count_changed.emit(enemies_remaining)
	if enemies_remaining <= 0:
		game_ended = true
		end_message = "Vitoria! Refem salvo!" if total_hostages > 0 else "Vitoria!"
		game_won.emit()


func _on_player_died() -> void:
	if game_ended:
		return
	game_ended = true
	game_over.emit()


func restart_level() -> void:
	get_tree().reload_current_scene()