class_name PauseLayer
extends CanvasLayer
## UI em jogo: botao de pausa no HUD, menu de pausa, opcoes, confirmacao,
## contagem 3-2-1 ao retomar e ecras de vitoria/derrota.
## O GameFlow adiciona isto sozinho a qualquer cena que tenha o grupo "player".

enum State { PLAYING, PAUSED, OPTIONS, CONFIRM, RESULT, COUNTDOWN }

const CW := 380.0 # largura util do conteudo da laje
const SLANT := 56.0
## Acoes do jogo largadas ao pausar/retomar: um dedo levantado durante a pausa
## nao chega ao touch_controls e deixava a personagem "presa" a andar.
const GAME_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"jump", &"shoot",
	&"special", &"grenade", &"next_explosive", &"next_weapon", &"reload", &"melee"]

class Slate extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var p := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w - SLANT, h), Vector2(0, h)])
		draw_colored_polygon(p, Color(UIKit.CARD, 0.97))
		draw_line(Vector2(w, 0), Vector2(w - SLANT, h), UIKit.ACCENT, 6.0, true)
		draw_line(Vector2(w - 16.0, 0), Vector2(w - SLANT - 16.0, h), Color(UIKit.ACCENT, 0.3), 2.0, true)

var state: State = State.PLAYING
var elapsed := 0.0

var _level_id := ""
var _ended := false
var _busy := false
var _enemies_total := 0
var _root: Control
var _dim: ColorRect
var _slate: Slate
var _content: Control
var _count: Label


func _init() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var scene := get_tree().current_scene
	if scene:
		_level_id = GameFlow.level_id_for_path(scene.scene_file_path)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim = ColorRect.new()
	_dim.color = Color(UIKit.INK, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	_root.add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slate = Slate.new()
	_slate.visible = false
	_root.add_child(_slate)
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slate.add_child(_content)
	_count = UIKit.make_label("3", 170, UIKit.ACCENT, true, Vector2(8, 9))
	_count.visible = false
	_root.add_child(_count)
	_root.resized.connect(_layout)
	get_window().go_back_requested.connect(_on_back)
	_layout()
	call_deferred("_hook")


func _process(delta: float) -> void:
	if state == State.PLAYING and not _ended:
		elapsed += delta / maxf(Engine.time_scale, 0.05)


## O botao de pausa vive no TouchControls (TouchScreenButton). Aqui so o
## escondemos quando o menu toma o ecrã, para ninguem abrir a pausa por cima.
func _set_pause_button(v: bool) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var tc := scene.get_node_or_null("TouchControls")
	if tc == null:
		return
	var b = tc.get("pause_button")
	if b != null and is_instance_valid(b):
		(b as CanvasItem).visible = v


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# Android: ecra bloqueado, app em segundo plano, gaveta de notificacoes...
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if state == State.PLAYING and not _ended and not GameFlow.is_busy():
			open_pause()


# ------------------------------------------------------------------ ligacao ao jogo
func _hook() -> void:
	_enemies_total = get_tree().get_nodes_in_group("enemy").size()
	var gm := _find_manager(get_tree().root)
	if gm == null:
		return
	gm.connect("game_won", _on_won)
	gm.connect("game_over", _on_lost)


func _find_manager(n: Node) -> Node:
	if n.has_signal("game_won") and n.has_signal("game_over"):
		return n
	for c in n.get_children():
		var r := _find_manager(c)
		if r:
			return r
	return null


func _on_won(..._args: Array) -> void:
	if _ended:
		return
	_ended = true
	_set_pause_button(false)
	var record := GameFlow.record_completion(_level_id, elapsed)
	await _wait(0.9)
	_show_result(true, record, "")


func _on_lost(...args: Array) -> void:
	if _ended:
		return
	_ended = true
	_set_pause_button(false)
	var reason := "Foste eliminado"
	if args.size() > 0 and args[0] is String and String(args[0]) != "":
		reason = String(args[0])
	await _wait(0.8)
	_show_result(false, false, reason)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


# ------------------------------------------------------------------ layout
func _layout() -> void:
	# Tamanho do viewport, nao do _root: nao depende do timing de layout do Control.
	var sz := get_viewport().get_visible_rect().size
	var ins := UIKit.safe_insets(get_viewport())
	_slate.size = Vector2(ins.x + 44.0 + CW + 44.0 + SLANT, sz.y)
	if state == State.PLAYING or not _slate.visible:
		_slate.position = Vector2(-_slate.size.x, 0.0)
	_content.position.x = ins.x + 44.0
	_count.reset_size()
	_count.position = (sz - _count.size) * 0.5


# ------------------------------------------------------------------ estados
func open_pause() -> void:
	if state != State.PLAYING or _ended or _busy or GameFlow.is_busy():
		return
	_release_actions()
	state = State.PAUSED
	get_tree().paused = true
	_set_pause_button(false)
	_show_pause_view()
	_overlay_in()


func _on_back() -> void:
	if _busy or GameFlow.is_busy():
		return
	match state:
		State.PLAYING:
			open_pause()
		State.PAUSED:
			_resume()
		State.OPTIONS, State.CONFIRM:
			state = State.PAUSED
			_show_pause_view()


func _resume() -> void:
	if _busy:
		return
	_busy = true
	GameFlow.sfx(&"go")
	await _overlay_out()
	state = State.COUNTDOWN
	_count.visible = true
	for n in [3, 2, 1]:
		_count.text = str(n)
		_layout()
		_count.pivot_offset = _count.size * 0.5
		_count.scale = Vector2(1.5, 1.5)
		_count.modulate.a = 0.0
		var tw := create_tween().set_ignore_time_scale(true).set_parallel(true)
		tw.tween_property(_count, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_count, "modulate:a", 1.0, 0.1)
		GameFlow.sfx(&"tap")
		await _wait(0.4)
	_count.visible = false
	_dim.visible = false
	_release_actions()
	get_tree().paused = false
	state = State.PLAYING
	_set_pause_button(true)
	_busy = false


func _show_result(won: bool, record: bool, reason: String) -> void:
	state = State.RESULT
	_release_actions()
	get_tree().paused = true
	var lv := GameFlow.level_index(_level_id)
	var d: Dictionary = GameFlow.levels()[lv] if lv >= 0 else {}
	var sub := ""
	if not d.is_empty():
		sub = "Nível %d · %s" % [int(d["number"]), d["name"]]
	var buttons: Array = []
	var cfg := {}
	if won:
		var nxt := GameFlow.next_id_after(_level_id)
		if nxt != "":
			buttons.append(["PRÓXIMO NÍVEL", &"next", &"primary", GameFlow.start_level.bind(nxt)])
			buttons.append(["REPETIR", &"restart", &"secondary", GameFlow.restart_level])
		else:
			buttons.append(["REPETIR", &"restart", &"primary", GameFlow.restart_level])
		buttons.append(["MENU", &"home", &"ghost", GameFlow.open_menu])
		var best := GameFlow.best_time(_level_id)
		var stats: Array = [["TEMPO", UIKit.fmt_time(elapsed)]]
		if best >= 0.0:
			stats.append(["MELHOR", UIKit.fmt_time(best)])
		cfg = {"title": "VITÓRIA", "title_col": UIKit.OK, "sub": sub, "stats": stats,
			"badge": "NOVO RECORDE" if record else "", "buttons": buttons}
	else:
		buttons.append(["TENTAR DE NOVO", &"restart", &"primary", GameFlow.restart_level])
		buttons.append(["MENU", &"home", &"ghost", GameFlow.open_menu])
		cfg = {"title": "DERROTA", "title_col": UIKit.DANGER, "sub": reason,
			"sub_col": UIKit.PAPER, "stats": _live_stats(), "buttons": buttons}
	_show_view(cfg)
	_overlay_in()


# ------------------------------------------------------------------ vistas
func _live_stats() -> Array:
	var stats: Array = [["TEMPO", UIKit.fmt_time(elapsed)]]
	if _enemies_total > 0:
		var left := get_tree().get_nodes_in_group("enemy").size()
		stats.append(["INIMIGOS", "%d / %d" % [maxi(0, _enemies_total - left), _enemies_total]])
	return stats


func _show_pause_view() -> void:
	var lv := GameFlow.level_index(_level_id)
	var sub := ""
	if lv >= 0:
		var d := GameFlow.levels()[lv]
		sub = "Nível %d · %s" % [int(d["number"]), d["name"]]
	_show_view({
		"title": "PAUSA", "sub": sub, "stats": _live_stats(),
		"buttons": [
			["CONTINUAR", &"play", &"primary", _resume],
			["REINICIAR", &"restart", &"secondary", GameFlow.restart_level],
			["OPÇÕES", &"gear", &"secondary", _open_options],
			["SAIR DO NÍVEL", &"home", &"ghost", _open_confirm],
		]})


func _open_options() -> void:
	state = State.OPTIONS
	var panel := OptionsPanel.new(CW, false)
	panel.info.connect(func(t: String) -> void: UIKit.toast(_root, t))
	_show_view({"title": "OPÇÕES", "title_size": 60, "panel": panel,
		"buttons": [["VOLTAR", &"back", &"secondary", _on_back]]})


func _open_confirm() -> void:
	state = State.CONFIRM
	_show_view({"title": "SAIR?", "sub": "O progresso deste nível perde-se.",
		"sub_col": UIKit.PAPER,
		"buttons": [
			["SAIR PARA O MENU", &"home", &"danger", GameFlow.open_menu],
			["CANCELAR", &"back", &"secondary", _on_back],
		]})


func _show_view(cfg: Dictionary) -> void:
	for c in _content.get_children():
		c.hide()
		_content.remove_child(c)
		c.queue_free()
	var f := UIKit.font(true)
	var y := 0.0
	var tl := UIKit.make_label(cfg["title"], int(cfg.get("title_size", 76)), cfg.get("title_col", UIKit.PAPER), true, Vector2(5, 6))
	tl.position = Vector2(-3, y)
	_content.add_child(tl)
	tl.reset_size()
	y += tl.size.y * 0.88
	if cfg.get("sub", "") != "":
		var txt := String(cfg["sub"]).to_upper()
		var px := 20
		while UIKit.text_w(f, txt, px) > CW and px > 12:
			px -= 1
		var sl := UIKit.make_label(txt, px, cfg.get("sub_col", UIKit.ACCENT))
		sl.position = Vector2(0, y)
		_content.add_child(sl)
		sl.reset_size()
		y += sl.size.y + 14.0
	if cfg.get("badge", "") != "":
		var b := UIKit.make_label(cfg["badge"], 17, UIKit.INK)
		var sb := StyleBoxFlat.new()
		sb.bg_color = UIKit.ACCENT
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 12.0
		sb.content_margin_right = 12.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		b.add_theme_stylebox_override("normal", sb)
		b.position = Vector2(0, y)
		_content.add_child(b)
		b.reset_size()
		y += b.size.y + 12.0
	if cfg.has("stats"):
		var i := 0
		for kv in cfg["stats"]:
			var kl := UIKit.make_label(kv[0], 15, UIKit.MUTED)
			kl.position = Vector2(float(i) * 190.0, y)
			_content.add_child(kl)
			var vl := UIKit.make_label(kv[1], 36, UIKit.PAPER)
			vl.position = Vector2(float(i) * 190.0, y + 16.0)
			_content.add_child(vl)
			i += 1
		y += 78.0
	if cfg.has("panel"):
		var p: Control = cfg["panel"]
		p.position = Vector2(0, y + 6.0)
		_content.add_child(p)
		y += p.size.y + 20.0
	for bd in cfg.get("buttons", []):
		var primary: bool = bd[2] == &"primary"
		var h := 76.0 if primary else 66.0
		var btn := UIButton.make(bd[0], bd[2], Vector2(CW, h), bd[1], 28 if primary else 25)
		btn.position = Vector2(0, y)
		btn.pressed.connect(bd[3])
		_content.add_child(btn)
		y += h + 14.0
	_content.position.y = maxf(24.0, (_root.size.y - y) * 0.5)
	var to_x := _content.position.x
	_content.modulate.a = 0.0
	_content.position.x = to_x + 26.0
	var tw := create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(_content, "position:x", to_x, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_content, "modulate:a", 1.0, 0.16)


# ------------------------------------------------------------------ animacoes
func _overlay_in() -> void:
	_dim.visible = true
	_slate.visible = true
	_dim.color.a = 0.0
	_slate.position.x = -_slate.size.x
	var tw := create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(_dim, "color:a", 0.62, 0.2)
	tw.tween_property(_slate, "position:x", 0.0, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _overlay_out() -> void:
	var tw := create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(_dim, "color:a", 0.22, 0.16)
	tw.tween_property(_slate, "position:x", -_slate.size.x, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tw.finished
	_slate.visible = false


func _release_actions() -> void:
	for a in GAME_ACTIONS:
		if InputMap.has_action(a):
			Input.action_release(a)
