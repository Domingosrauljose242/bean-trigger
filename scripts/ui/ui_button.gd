class_name UIButton
extends UIPointerControl
## Botao "cartaz": paralelogramo com sombra solida que afunda ao premir.
## Estilos: primary, secondary, danger, ghost, icon (disco), switch (interruptor).

signal pressed
signal toggled(on: bool)

var text := "":
	set(v):
		text = v
		queue_redraw()
var icon: StringName = &"":
	set(v):
		icon = v
		queue_redraw()
var style: StringName = &"secondary":
	set(v):
		style = v
		queue_redraw()
var font_size := 30
var skew := 16.0
var toggle := false
var on := false:
	set(v):
		on = v
		_animate_knob()

var _down := false
var _knob := 0.0:
	set(v):
		_knob = v
		queue_redraw()
var _tw: Tween


static func make(txt: String, sty: StringName, sz: Vector2, ico: StringName = &"", fs: int = 30) -> UIButton:
	var b := UIButton.new()
	b.text = txt
	b.style = sty
	b.icon = ico
	b.font_size = fs
	b.custom_minimum_size = sz
	b.size = sz
	return b


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		pivot_offset = size * 0.5
		queue_redraw()


func _press(_p: Vector2) -> void:
	_down = true
	GameFlow.sfx(&"tap")
	_scale_to(0.95, 0.06)
	queue_redraw()


func _release(_p: Vector2, inside: bool) -> void:
	_down = false
	_scale_to(1.0, 0.12)
	queue_redraw()
	if not inside:
		return
	GameFlow.haptic()
	if toggle:
		on = not on
		toggled.emit(on)
	pressed.emit()


func _scale_to(s: float, t: float) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween().set_ignore_time_scale(true)
	_tw.tween_property(self, "scale", Vector2(s, s), t).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _animate_knob() -> void:
	if not is_inside_tree():
		_knob = 1.0 if on else 0.0
		return
	create_tween().set_ignore_time_scale(true).tween_property(self, "_knob", 1.0 if on else 0.0, 0.12)


func _draw() -> void:
	match style:
		&"switch":
			_draw_switch()
		&"icon":
			_draw_disc()
		_:
			_draw_slab()


func _draw_slab() -> void:
	var fill := Color(0.13, 0.08, 0.22, 0.94)
	var edge := Color(UIKit.PAPER, 0.55)
	var ink := UIKit.PAPER
	var lip := true
	match style:
		&"primary":
			fill = UIKit.ACCENT
			ink = UIKit.INK
			lip = false
		&"danger":
			fill = UIKit.DANGER
			ink = UIKit.INK
			lip = false
		&"ghost":
			fill = Color(0.0, 0.0, 0.0, 0.0)
			edge = Color(UIKit.PAPER, 0.3)
	if hovered and enabled:
		fill = fill.lightened(0.12)
	if not enabled:
		fill = fill.lerp(Color(0.3, 0.3, 0.35), 0.6)
		ink = Color(ink, 0.45)
	var h := size.y - 6.0
	var dy := 4.0 if _down else 0.0
	var body := Rect2(Vector2(0.0, dy), Vector2(size.x, h))
	var poly := UIKit.skew_poly(body, skew)
	if style != &"ghost":
		var sh := UIKit.skew_poly(Rect2(Vector2(0.0, 6.0), Vector2(size.x, h)), skew)
		draw_colored_polygon(sh, fill.darkened(0.55) if lip == false else Color(0.0, 0.0, 0.0, 0.45))
	if fill.a > 0.0:
		draw_colored_polygon(poly, fill)
	if lip:
		draw_polyline(UIKit.closed(poly), edge, 2.0, true)
	else:
		draw_line(Vector2(body.position.x + skew + 6.0, dy + 4.0), Vector2(body.end.x - 6.0, dy + 4.0), Color(1, 1, 1, 0.3), 2.0)
	# conteudo (icone + texto) centrado
	var f := UIKit.font(true)
	var tw := UIKit.text_w(f, text, font_size) if text != "" else 0.0
	var ir := font_size * 0.46
	var gap := 12.0
	var total := tw + (ir * 2.0 + gap if icon != &"" and text != "" else (ir * 2.0 if icon != &"" else 0.0))
	var cx := size.x * 0.5 - total * 0.5
	var cy := dy + h * 0.5
	if icon != &"":
		UIKit.draw_icon(self, icon, Vector2(cx + ir, cy), ir, ink, fill if fill.a > 0.2 else UIKit.INK)
		cx += ir * 2.0 + gap
	if text != "":
		UIKit.draw_text_c(self, f, text, Vector2(cx + tw * 0.5, cy), font_size, ink)


func _draw_disc() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 6.0
	draw_circle(c, r, Color(UIKit.INK, 0.66 if not hovered else 0.8))
	draw_arc(c, r - 1.0, 0.0, TAU, 40, Color(UIKit.PAPER, 0.85), 2.5, true)
	UIKit.draw_icon(self, icon, c, r * 0.46, UIKit.PAPER, UIKit.INK)


func _draw_switch() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var sb := StyleBoxFlat.new()
	sb.bg_color = UIKit.OK.darkened(0.15).lerp(Color("2a1d45"), 1.0 - _knob)
	sb.border_color = Color(UIKit.PAPER, 0.5)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(size.y * 0.5))
	draw_style_box(sb, r)
	var kr := size.y * 0.5 - 7.0
	var x := lerpf(size.y * 0.5, size.x - size.y * 0.5, _knob)
	draw_circle(Vector2(x, size.y * 0.5 + 2.0), kr, Color(0, 0, 0, 0.3))
	draw_circle(Vector2(x, size.y * 0.5), kr, UIKit.PAPER if _knob > 0.5 else UIKit.MUTED)
