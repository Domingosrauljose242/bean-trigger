extends CanvasLayer

@onready var health_bar: ProgressBar = $HealthBar
@onready var health_label: Label = $HealthBar/HealthLabel
@onready var enemy_label: Label = $EnemyLabel
@onready var end_panel: Panel = $EndPanel
@onready var end_label: Label = $EndPanel/EndLabel
@onready var restart_button: Button = $EndPanel/RestartButton

@onready var game_manager: Node = get_node("../GameManager")
@onready var player: CharacterBody3D = get_node("../Player")
var _restarting: bool = false
var combo_label: Label
var combo_fade: float = 0.0
var chances_label: Label
var _last_chances: int = -1
# Modo Titan: a barra de vida mostra a vida do Titan (ciano) enquanto o traje dura.
var _titan_on: bool = false

func _ready() -> void:
	end_panel.visible = false

	combo_label = Label.new()
	combo_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	combo_label.position = Vector2(-200, 90)
	combo_label.size = Vector2(400, 80)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combo_label.add_theme_font_size_override("font_size", 64)
	combo_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	combo_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	combo_label.add_theme_constant_override("outline_size", 10)
	combo_label.modulate.a = 0.0
	combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(combo_label)

	# Chances (renascer): texto por baixo da barra de vida. Ajusta a posicao se sobrepuser.
	chances_label = Label.new()
	chances_label.position = health_bar.position + Vector2(0.0, health_bar.size.y + 8.0)
	chances_label.add_theme_font_size_override("font_size", 32)
	chances_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	chances_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	chances_label.add_theme_constant_override("outline_size", 8)
	chances_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(chances_label)

	player.health_changed.connect(_on_health_changed)
	player.chances_changed.connect(_on_chances_changed)
	player.titan_changed.connect(_on_titan_changed)
	game_manager.enemy_count_changed.connect(_on_enemy_count_changed)
	game_manager.combo_changed.connect(_on_combo_changed)
	game_manager.game_over.connect(_on_game_over)
	game_manager.game_won.connect(_on_game_won)
	restart_button.pressed.connect(_on_restart_pressed)
	# area de toque maior para o dedo
	restart_button.offset_left = -100.0
	restart_button.offset_right = 100.0
	restart_button.offset_top = -32.0
	restart_button.offset_bottom = 32.0
	restart_button.add_theme_font_size_override("font_size", 24)

	_on_health_changed(player.current_health, player.max_health)
	_on_enemy_count_changed(game_manager.enemies_remaining)
	_on_chances_changed(player.chances_left, player.max_chances)


func _on_health_changed(current: int, max_hp: int) -> void:
	# durante o Titan a barra pertence a ele; a vida normal volta ao sair
	if _titan_on:
		return
	health_bar.max_value = max_hp
	health_bar.value = current
	health_label.text = "%d / %d" % [current, max_hp]


func _on_titan_changed(active: bool, current: int, max_hp: int) -> void:
	_titan_on = active
	chances_label.visible = not active
	if active:
		var base := health_bar.get_theme_stylebox("fill")
		var sb: StyleBoxFlat
		if base is StyleBoxFlat:
			sb = base.duplicate()
		else:
			sb = StyleBoxFlat.new()
		sb.bg_color = Color(0.2, 0.85, 1.0)
		health_bar.add_theme_stylebox_override("fill", sb)
		health_bar.max_value = max_hp
		health_bar.value = current
		health_label.text = "TITAN  %d / %d" % [current, max_hp]
	else:
		health_bar.remove_theme_stylebox_override("fill")
		_on_health_changed(player.current_health, player.max_health)


func _on_chances_changed(current: int, max_chances: int) -> void:
	chances_label.text = "VIDAS x%d" % current
	# avisa quando acabou de renascer (nao no arranque do nivel)
	if _last_chances != -1 and current < _last_chances and current > 0 and combo_label != null:
		combo_label.text = "RENASCEU!"
		combo_fade = 1.5
		combo_label.modulate.a = 1.0
	_last_chances = current


func _process(delta: float) -> void:
	if combo_fade > 0.0 and combo_label != null:
		combo_fade -= delta
		combo_label.modulate.a = clampf(combo_fade, 0.0, 1.0)


func _on_combo_changed(count: int) -> void:
	if combo_label == null:
		return
	if count >= 2:
		combo_label.text = "COMBO x%d!" % count
		combo_fade = 1.5
		combo_label.modulate.a = 1.0
	else:
		combo_fade = 0.0
		combo_label.modulate.a = 0.0


func _on_enemy_count_changed(remaining: int) -> void:
	enemy_label.text = "Inimigos: %d" % remaining


func _on_game_over() -> void:
	end_label.text = game_manager.end_message if game_manager.end_message != "" else "Voce morreu"
	end_panel.visible = true
	GameFlow.haptic(120)


func _on_game_won() -> void:
	end_label.text = game_manager.end_message if game_manager.end_message != "" else "Vitoria!"
	end_panel.visible = true
	GameFlow.haptic(80)


func _input(event: InputEvent) -> void:
	# O project.godot tem emulate_mouse_from_touch = false (para o toque num botao nao disparar
	# o tiro), e assim o Button nao recebe toque no Android. O toque e tratado aqui.
	if not end_panel.visible:
		return
	if event is InputEventScreenTouch and event.pressed:
		if restart_button.get_global_rect().grow(16.0).has_point(event.position):
			_on_restart_pressed()
			# null durante o reload da cena: o evento chega ja com o no fora da arvore
			var vp := get_viewport()
			if vp != null:
				vp.set_input_as_handled()


func _on_restart_pressed() -> void:
	if _restarting:
		return # no editor, o clique gera o pressed do botao e tambem o toque emulado
	_restarting = true
	# o time_scale e global e sobrevive ao reload (ex: morrer durante o bullet time)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	game_manager.restart_level()
