class_name OptionsPanel
extends Control
## Definicoes reais (sem botoes de enfeite): volume geral, vibracao ao tocar,
## repor layout dos controlos touch e (so no menu) apagar progresso.
## Usado no menu principal e no menu de pausa.

signal info(text: String)

var _vol_label: Label
var _danger: UIButton
var _danger_armed := false
var _danger_timer: Timer
var _w := 560.0


func _init(width: float = 560.0, with_danger: bool = true) -> void:
	_w = width
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := 72.0
	# VOLUME
	_add_label("VOLUME", 0.0, row)
	var sl := UISlider.new()
	var sw_w := minf(250.0, width - 82.0 - 130.0)
	sl.size = Vector2(sw_w, 48)
	sl.position = Vector2(width - 82.0 - sw_w, 12.0)
	sl.value = GameFlow.volume
	sl.value_changed.connect(_on_volume)
	add_child(sl)
	_vol_label = UIKit.make_label("%d%%" % roundi(GameFlow.volume * 100.0), 22, UIKit.ACCENT)
	_vol_label.position = Vector2(width - 74.0, 20.0)
	add_child(_vol_label)
	# VIBRACAO
	_add_label("VIBRAÇÃO AO TOCAR", row, row)
	var sw := UIButton.make("", &"switch", Vector2(96, 48))
	sw.toggle = true
	sw.on = GameFlow.haptics
	sw.position = Vector2(width - 96.0, row + 12.0)
	sw.toggled.connect(_on_haptics)
	add_child(sw)
	# acoes
	var y := row * 2.0 + 28.0
	var reset := UIButton.make("REPOR CONTROLOS", &"secondary", Vector2(width, 64), &"", 22)
	reset.position = Vector2(0, y)
	reset.pressed.connect(_on_reset_controls)
	add_child(reset)
	y += 64.0 + 14.0
	if with_danger:
		_danger = UIButton.make("APAGAR PROGRESSO", &"danger", Vector2(width, 64), &"", 22)
		_danger.position = Vector2(0, y)
		_danger.pressed.connect(_on_danger)
		add_child(_danger)
		_danger_timer = Timer.new()
		_danger_timer.one_shot = true
		_danger_timer.timeout.connect(_disarm)
		add_child(_danger_timer)
		y += 64.0 + 14.0
	size = Vector2(width, y)
	custom_minimum_size = size
	tree_exiting.connect(GameFlow.save_settings)


func _add_label(t: String, y: float, row: float) -> void:
	var l := UIKit.make_label(t, 22, UIKit.PAPER)
	l.position = Vector2(0, y + (row - 34.0) * 0.5)
	add_child(l)


func _draw() -> void:
	for i in 2:
		var y := 72.0 * float(i + 1)
		draw_line(Vector2(0, y), Vector2(_w, y), Color(UIKit.PAPER, 0.14), 2.0)


func _on_volume(v: float) -> void:
	GameFlow.volume = v
	GameFlow.apply_volume()
	_vol_label.text = "%d%%" % roundi(v * 100.0)


func _on_haptics(on: bool) -> void:
	GameFlow.haptics = on
	if on:
		GameFlow.haptic(25)


func _on_reset_controls() -> void:
	GameFlow.reset_touch_layout()
	info.emit("Controlos repostos para o próximo nível")


func _on_danger() -> void:
	if not _danger_armed:
		_danger_armed = true
		_danger.text = "TOCA DE NOVO PARA CONFIRMAR"
		_danger_timer.start(2.5)
		return
	_disarm()
	GameFlow.reset_progress()
	info.emit("Progresso apagado")


func _disarm() -> void:
	_danger_armed = false
	if _danger:
		_danger.text = "APAGAR PROGRESSO"
