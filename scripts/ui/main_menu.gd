extends Control
## Ecra inicial: TITULO -> NIVEIS -> OPCOES. Tudo construido por codigo
## (como o resto da UI do projeto) e reajustado em `resized` para qualquer ecra.

const SCREENS: Array[StringName] = [&"title", &"levels", &"options"]

class Slash extends Control:
	var col := UIKit.ACCENT
	var sk := 10.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_colored_polygon(UIKit.skew_poly(Rect2(Vector2.ZERO, size), sk), col)


class Slab extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var p := UIKit.skew_poly(Rect2(Vector2.ZERO, size - Vector2(0, 6)), 20.0)
		var sh := UIKit.skew_poly(Rect2(Vector2(0, 6), size - Vector2(0, 6)), 20.0)
		draw_colored_polygon(sh, UIKit.SHADOW)
		draw_colored_polygon(p, Color(UIKit.CARD, 0.94))
		draw_polyline(UIKit.closed(p), UIKit.CARD_EDGE, 2.5, true)


var _backdrop: MenuBackdrop
var _screens: Dictionary = {}
var _current: StringName = &"title"

# titulo
var _t_bar: Slash
var _t_bean: Label
var _t_trigger: Label
var _t_tag: Label
var _t_foot: Label
var _btn_play: UIButton
var _btn_levels: UIButton
var _btn_options: UIButton
var _btn_quit: UIButton
# niveis
var _lv_back: UIButton
var _lv_head: Label
var _lv_count: Label
var _lv_hint: Label
var _lv_prev: UIButton
var _lv_next: UIButton
var _page := 0
var _per_page := 1
var _cards: Array[LevelCard] = []
# opcoes
var _op_back: UIButton
var _op_head: Label
var _op_slab: Slab
var _op_panel: OptionsPanel


func _ready() -> void:
	GameFlow.reset_engine_state()
	_backdrop = MenuBackdrop.new()
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for n in SCREENS:
		var s := Control.new()
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(s)
		s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		s.visible = false
		_screens[n] = s
	_build_title()
	_build_levels()
	_build_options()
	resized.connect(_layout)
	get_window().go_back_requested.connect(_on_back)
	_layout()
	_show(&"title", false)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back()
	elif _current == &"levels":
		if event.is_action_pressed("ui_left"):
			_change_page(-1)
		elif event.is_action_pressed("ui_right"):
			_change_page(1)


# ------------------------------------------------------------------ construcao
func _build_title() -> void:
	var s: Control = _screens[&"title"]
	_t_bar = Slash.new()
	_t_bar.size = Vector2(150, 10)
	s.add_child(_t_bar)
	_t_bean = UIKit.make_label("BEAN", 84, UIKit.PAPER, true, Vector2(5, 6))
	s.add_child(_t_bean)
	_t_trigger = UIKit.make_label("TRIGGER", 128, UIKit.ACCENT, true, Vector2(7, 8))
	s.add_child(_t_trigger)
	_t_tag = UIKit.make_label("Mira tu. Dispara tu.", 26, UIKit.PAPER, false)
	s.add_child(_t_tag)
	_btn_play = UIButton.make("JOGAR", &"primary", Vector2(404, 90), &"play", 38)
	_btn_play.pressed.connect(_on_play)
	s.add_child(_btn_play)
	_btn_levels = UIButton.make("NÍVEIS", &"secondary", Vector2(195, 70), &"", 25)
	_btn_levels.pressed.connect(_goto.bind(&"levels"))
	s.add_child(_btn_levels)
	_btn_options = UIButton.make("OPÇÕES", &"secondary", Vector2(195, 70), &"", 25)
	_btn_options.pressed.connect(_goto.bind(&"options"))
	s.add_child(_btn_options)
	_btn_quit = UIButton.make("SAIR", &"ghost", Vector2(120, 56), &"", 22)
	_btn_quit.pressed.connect(GameFlow.quit_game)
	_btn_quit.visible = not OS.has_feature("mobile")
	s.add_child(_btn_quit)
	var ver := str(ProjectSettings.get_setting("application/config/version", ""))
	_t_foot = UIKit.make_label("v" + (ver if ver != "" else "0.1"), 17, UIKit.MUTED, false)
	s.add_child(_t_foot)


func _build_levels() -> void:
	var s: Control = _screens[&"levels"]
	_lv_back = UIButton.make("", &"icon", Vector2(72, 72), &"back")
	_lv_back.pressed.connect(_on_back)
	s.add_child(_lv_back)
	_lv_head = UIKit.make_label("NÍVEIS", 56, UIKit.PAPER, true, Vector2(4, 5))
	s.add_child(_lv_head)
	_lv_count = UIKit.make_label("", 22, UIKit.ACCENT)
	s.add_child(_lv_count)
	_lv_hint = UIKit.make_label("Conclui um nível para desbloquear o seguinte.", 19, UIKit.MUTED, false)
	s.add_child(_lv_hint)
	_lv_prev = UIButton.make("<", &"secondary", Vector2(72, 72), &"", 34)
	_lv_prev.pressed.connect(_change_page.bind(-1))
	s.add_child(_lv_prev)
	_lv_next = UIButton.make(">", &"secondary", Vector2(72, 72), &"", 34)
	_lv_next.pressed.connect(_change_page.bind(1))
	s.add_child(_lv_next)


func _build_options() -> void:
	var s: Control = _screens[&"options"]
	_op_back = UIButton.make("", &"icon", Vector2(72, 72), &"back")
	_op_back.pressed.connect(_on_back)
	s.add_child(_op_back)
	_op_head = UIKit.make_label("OPÇÕES", 56, UIKit.PAPER, true, Vector2(4, 5))
	s.add_child(_op_head)
	_op_slab = Slab.new()
	s.add_child(_op_slab)
	_op_panel = OptionsPanel.new(560.0, true)
	_op_panel.info.connect(func(t: String) -> void: UIKit.toast(self, t))
	s.add_child(_op_panel)


func _rebuild_cards() -> void:
	for c in _cards:
		c.hide()
		c.get_parent().remove_child(c)
		c.queue_free()
	_cards.clear()
	var s: Control = _screens[&"levels"]
	var lv := GameFlow.levels()
	for i in lv.size():
		var c := LevelCard.new()
		c.data = lv[i]
		c.state = GameFlow.level_state(i)
		c.best = GameFlow.best_time(lv[i]["id"])
		c.pressed.connect(_on_card.bind(c))
		s.add_child(c)
		_cards.append(c)
	_lv_count.text = "%d / %d CONCLUÍDOS" % [GameFlow.completed_count(), GameFlow.playable_count()]
	# abre na página do nível a jogar (o primeiro por concluir)
	_page = 0
	_layout()
	var ci := GameFlow.level_index(GameFlow.continue_id())
	if ci >= 0:
		_page = int(float(ci) / float(maxi(_per_page, 1)))
	_layout()


# ------------------------------------------------------------------ layout
func _layout() -> void:
	var sz := size
	var ins := UIKit.safe_insets(get_viewport())
	var m := maxf(ins.x, ins.z)
	var topm := maxf(20.0, ins.y + 14.0)
	_layout_title(sz, ins)
	# niveis
	_lv_back.position = Vector2(maxf(24.0, ins.x + 20.0), topm)
	_lv_head.reset_size()
	_lv_head.position = Vector2(_lv_back.position.x + 92.0, topm + 36.0 - _lv_head.size.y * 0.5)
	_lv_count.reset_size()
	_lv_count.position = Vector2(sz.x - maxf(40.0, m + 28.0) - _lv_count.size.x, topm + 24.0)
	var n := maxi(1, _cards.size())
	var margin := maxf(48.0, m + 32.0)
	var gap := 20.0
	var arrow := 72.0
	var avail := sz.x - margin * 2.0 - (arrow + 14.0) * 2.0
	_per_page = clampi(int((avail + gap) / (270.0 + gap)), 1, n)
	var pages := int(ceil(float(n) / float(_per_page)))
	_page = clampi(_page, 0, pages - 1)
	var cw := minf(270.0, (avail - gap * float(_per_page - 1)) / float(_per_page))
	var ch := minf(440.0, sz.y - 200.0)
	var total := cw * float(_per_page) + gap * float(_per_page - 1)
	var cy := 112.0 + maxf(0.0, (sz.y - 112.0 - 64.0 - ch) * 0.5)
	for i in _cards.size():
		var slot := i % _per_page
		_cards[i].visible = (i - slot) == _page * _per_page
		_cards[i].size = Vector2(cw, ch)
		_cards[i].position = Vector2((sz.x - total) * 0.5 + (cw + gap) * float(slot), cy)
	var arrow_y := cy + ch * 0.5 - arrow * 0.5
	_lv_prev.position = Vector2(margin, arrow_y)
	_lv_next.position = Vector2(sz.x - margin - arrow, arrow_y)
	var paged := pages > 1 and not _cards.is_empty()
	_lv_prev.visible = paged
	_lv_next.visible = paged
	_lv_prev.enabled = _page > 0
	_lv_next.enabled = _page < pages - 1
	var base_hint := "Todos os níveis estão abertos." if GameFlow.TEST_UNLOCK_ALL else "Conclui um nível para desbloquear o seguinte."
	_lv_hint.text = ("PÁGINA %d / %d  ·  " % [_page + 1, pages] if paged else "") + base_hint
	_lv_hint.reset_size()
	_lv_hint.position = Vector2((sz.x - _lv_hint.size.x) * 0.5, sz.y - 52.0)
	# opcoes
	_op_back.position = _lv_back.position
	_op_head.reset_size()
	_op_head.position = _lv_head.position
	var pw := 560.0
	var pad := Vector2(48.0, 38.0)
	_op_slab.size = Vector2(pw, _op_panel.size.y) + pad * 2.0
	_op_slab.position = Vector2((sz.x - _op_slab.size.x) * 0.5, 112.0 + maxf(0.0, (sz.y - 112.0 - _op_slab.size.y - 30.0) * 0.5))
	_op_panel.position = _op_slab.position + pad


func _layout_title(sz: Vector2, ins: Vector4) -> void:
	var x0 := maxf(72.0, ins.x + 56.0)
	for l in [_t_bean, _t_trigger, _t_tag, _t_foot]:
		l.reset_size()
	var bean_h := _t_bean.size.y * 0.66
	var trig_h := _t_trigger.size.y * 0.9
	var block := 24.0 + bean_h + trig_h + 14.0 + _t_tag.size.y + 30.0 + 90.0 + 14.0 + 70.0
	var y := maxf(30.0, (sz.y - block) * 0.5)
	_t_bar.position = Vector2(x0 + 4.0, y)
	y += 24.0
	_t_bean.position = Vector2(x0, y - _t_bean.size.y * 0.16)
	y += bean_h
	_t_trigger.position = Vector2(x0 - 4.0, y - _t_trigger.size.y * 0.1)
	y += trig_h + 14.0
	_t_tag.position = Vector2(x0 + 4.0, y)
	y += _t_tag.size.y + 30.0
	_btn_play.position = Vector2(x0, y)
	y += 90.0 + 14.0
	_btn_levels.position = Vector2(x0, y)
	_btn_options.position = Vector2(x0 + 209.0, y)
	_btn_quit.position = Vector2(sz.x - maxf(32.0, ins.z + 24.0) - 120.0, maxf(20.0, ins.y + 14.0))
	_t_foot.position = Vector2(x0 + 4.0, sz.y - 40.0)


# ------------------------------------------------------------------ navegacao
func _goto(name: StringName) -> void:
	if name == _current or GameFlow.is_busy():
		return
	GameFlow.sfx(&"tap")
	_show(name, true)


func _show(name: StringName, animate: bool) -> void:
	if name == &"levels":
		_rebuild_cards()
	_current = name
	for k in _screens:
		_screens[k].visible = (k == name)
	_backdrop.set_mode(&"title" if name == &"title" else &"dim")
	var s: Control = _screens[name]
	if name == &"title":
		_refresh_play()
	if not animate and name != &"title":
		return
	var items: Array = []
	match name:
		&"title":
			items = [_t_bar, _t_bean, _t_trigger, _t_tag, _btn_play, _btn_levels, _btn_options]
		&"levels":
			items = [_lv_back, _lv_head, _lv_count] + _visible_cards()
		_:
			items = [_op_back, _op_head, _op_slab, _op_panel]
	_animate_in(items, name == &"levels")


func _animate_in(items: Array, rise: bool) -> void:
	var i := 0
	for n: Control in items:
		var to := n.position
		n.modulate.a = 0.0
		n.position = to + (Vector2(0, 36) if rise else Vector2(-46, 0))
		var tw := create_tween().set_ignore_time_scale(true)
		tw.tween_interval(0.05 * float(i))
		tw.tween_property(n, "position", to, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(n, "modulate:a", 1.0, 0.22)
		i += 1


func _refresh_play() -> void:
	var id := GameFlow.continue_id()
	_btn_play.enabled = id != ""
	_btn_play.text = "CONTINUAR" if GameFlow.has_progress() else "JOGAR"


func _on_play() -> void:
	var id := GameFlow.continue_id()
	if id != "":
		GameFlow.start_level(id)


func _on_card(c: LevelCard) -> void:
	match c.state:
		&"new", &"done":
			GameFlow.start_level(c.data["id"])
		&"locked":
			GameFlow.sfx(&"deny")
			_shake(c)
			UIKit.toast(self, "Conclui o nível anterior para desbloquear")
		_:
			GameFlow.sfx(&"deny")
			_shake(c)
			UIKit.toast(self, "Em breve")


func _shake(c: Control) -> void:
	var x := c.position.x
	var tw := create_tween().set_ignore_time_scale(true)
	for d in [10.0, -8.0, 6.0, -3.0, 0.0]:
		tw.tween_property(c, "position:x", x + d, 0.045)


func _visible_cards() -> Array:
	var out: Array = []
	for c in _cards:
		if c.visible:
			out.append(c)
	return out


func _change_page(d: int) -> void:
	if _cards.is_empty() or GameFlow.is_busy():
		return
	var pages := int(ceil(float(_cards.size()) / float(maxi(_per_page, 1))))
	var np := clampi(_page + d, 0, maxi(pages - 1, 0))
	if np == _page:
		return
	GameFlow.sfx(&"tap")
	_page = np
	_layout()
	_animate_in(_visible_cards(), true)


func _on_back() -> void:
	if GameFlow.is_busy():
		return
	if _current == &"title":
		GameFlow.quit_game()
	else:
		GameFlow.sfx(&"tap")
		_show(&"title", true)
