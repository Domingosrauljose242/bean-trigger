class_name UIKit
extends RefCounted
## Paleta, tipografia, geometria e icones desenhados por codigo (zero assets).
## Tudo estatico: nao se instancia.

# --- Paleta (noir: silhuetas simples sobre fundos coloridos) ---
const INK := Color("0d0817")
const BG_TOP := Color("1a1030")
const BG_MID := Color("4b2a6b")
const BG_HORIZON := Color("c9577a")
const SUN := Color("ffb44a")
const PAPER := Color("f6efe3")
const ACCENT := Color("ffc83d")
const DANGER := Color("ff4d5e")
const OK := Color("5be3a4")
const MUTED := Color("a99bc2")
const CARD := Color("1b1030")
const CARD_EDGE := Color("3a2760")
const SHADOW := Color(0.02, 0.0, 0.05, 0.55)

static var _font_bold: FontVariation


# --- Tipografia ---
static func font(bold: bool = true) -> Font:
	if not bold:
		return ThemeDB.fallback_font
	if _font_bold == null:
		_font_bold = FontVariation.new()
		_font_bold.base_font = ThemeDB.fallback_font
		_font_bold.variation_embolden = 0.85
	return _font_bold


static func label_settings(px: int, col: Color, bold: bool = true, shadow: Vector2 = Vector2.ZERO) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font = font(bold)
	ls.font_size = px
	ls.font_color = col
	if shadow != Vector2.ZERO:
		ls.shadow_color = INK
		ls.shadow_offset = shadow
		ls.shadow_size = 0
	return ls


static func make_label(text: String, px: int, col: Color, bold: bool = true, shadow: Vector2 = Vector2.ZERO) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = label_settings(px, col, bold, shadow)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func text_w(f: Font, s: String, px: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func draw_text_c(ci: CanvasItem, f: Font, s: String, center: Vector2, px: int, col: Color) -> void:
	var w := text_w(f, s, px)
	var y := center.y + (f.get_ascent(px) - f.get_descent(px)) * 0.5
	ci.draw_string(f, Vector2(center.x - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


# --- Geometria ---
static func skew_poly(r: Rect2, sk: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(r.position.x + sk, r.position.y), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x - sk, r.end.y), Vector2(r.position.x, r.end.y)])


static func closed(pts: PackedVector2Array) -> PackedVector2Array:
	var c := pts.duplicate()
	c.append(pts[0])
	return c


static func fmt_time(t: float) -> String:
	return "%02d:%04.1f" % [floori(t / 60.0), fmod(t, 60.0)]


## Margens seguras (entalhe/cantos arredondados) em unidades do viewport: x=esq, y=topo, z=dir, w=baixo.
static func safe_insets(vp: Viewport) -> Vector4:
	var win := DisplayServer.window_get_size()
	var vis := vp.get_visible_rect().size
	if win.x <= 0 or vis.x <= 0.0:
		return Vector4.ZERO
	var k := vis.x / float(win.x)
	var scr := DisplayServer.screen_get_size()
	var sa := DisplayServer.get_display_safe_area()
	if sa.size.x <= 0 or scr.x <= 0:
		return Vector4.ZERO
	var l := clampf(float(sa.position.x) * k, 0.0, 120.0)
	var t := clampf(float(sa.position.y) * k, 0.0, 120.0)
	var r := clampf(float(scr.x - (sa.position.x + sa.size.x)) * k, 0.0, 120.0)
	var b := clampf(float(scr.y - (sa.position.y + sa.size.y)) * k, 0.0, 120.0)
	return Vector4(l, t, r, b)


## Aviso curto em pilula no fundo do ecra. `host` deve cobrir o ecra.
static func toast(host: Control, text: String) -> void:
	var old := host.get_node_or_null("Toast")
	if old:
		old.name = "ToastOld"
		old.queue_free()
	var l := make_label(text, 22, PAPER)
	l.name = "Toast"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.02, 0.1, 0.95)
	sb.border_color = ACCENT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	l.add_theme_stylebox_override("normal", sb)
	l.modulate.a = 0.0
	host.add_child(l)
	l.reset_size()
	l.position = Vector2((host.size.x - l.size.x) * 0.5, host.size.y - 110.0)
	var tw := host.create_tween().set_ignore_time_scale(true)
	tw.tween_property(l, "modulate:a", 1.0, 0.12)
	tw.tween_interval(1.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.25)
	tw.tween_callback(l.queue_free)


# --- Icones (vetoriais, desenhados por codigo) ---
static func draw_icon(ci: CanvasItem, kind: StringName, c: Vector2, r: float, col: Color, bg: Color = INK) -> void:
	match kind:
		&"pause":
			ci.draw_rect(Rect2(c.x - r * 0.62, c.y - r * 0.72, r * 0.44, r * 1.44), col)
			ci.draw_rect(Rect2(c.x + r * 0.18, c.y - r * 0.72, r * 0.44, r * 1.44), col)
		&"play":
			ci.draw_colored_polygon(PackedVector2Array([
				Vector2(c.x - r * 0.45, c.y - r * 0.78), Vector2(c.x + r * 0.78, c.y),
				Vector2(c.x - r * 0.45, c.y + r * 0.78)]), col)
		&"restart":
			var rad := r * 0.68
			ci.draw_arc(c, rad, deg_to_rad(40.0), deg_to_rad(325.0), 28, col, r * 0.27, true)
			var a := deg_to_rad(325.0)
			var n := Vector2(cos(a), sin(a))
			var t := Vector2(-sin(a), cos(a))
			var p := c + n * rad
			ci.draw_colored_polygon(PackedVector2Array([
				p + t * (r * 0.62), p + n * (r * 0.5), p - n * (r * 0.5)]), col)
		&"home":
			ci.draw_colored_polygon(PackedVector2Array([
				Vector2(c.x - r, c.y - r * 0.02), Vector2(c.x, c.y - r * 0.95), Vector2(c.x + r, c.y - r * 0.02)]), col)
			ci.draw_rect(Rect2(c.x - r * 0.68, c.y - r * 0.05, r * 1.36, r * 0.95), col)
			ci.draw_rect(Rect2(c.x - r * 0.18, c.y + r * 0.38, r * 0.36, r * 0.52), bg)
		&"gear":
			var pts := PackedVector2Array()
			for i in 8:
				var a0 := TAU * float(i) / 8.0
				for pair in [[-0.30, 0.78], [-0.17, 1.0], [0.17, 1.0], [0.30, 0.78]]:
					var ang: float = a0 + pair[0]
					pts.append(c + Vector2(cos(ang), sin(ang)) * (r * pair[1]))
			ci.draw_colored_polygon(pts, col)
			ci.draw_circle(c, r * 0.36, bg)
		&"lock":
			ci.draw_arc(Vector2(c.x, c.y - r * 0.05), r * 0.42, PI, TAU, 14, col, r * 0.24, true)
			ci.draw_rect(Rect2(c.x - r * 0.66, c.y - r * 0.05, r * 1.32, r * 0.95), col)
			ci.draw_circle(Vector2(c.x, c.y + r * 0.38), r * 0.15, bg)
		&"back":
			ci.draw_polyline(PackedVector2Array([
				Vector2(c.x + r * 0.4, c.y - r * 0.72), Vector2(c.x - r * 0.38, c.y),
				Vector2(c.x + r * 0.4, c.y + r * 0.72)]), col, r * 0.3, true)
		&"next":
			ci.draw_polyline(PackedVector2Array([
				Vector2(c.x - r * 0.4, c.y - r * 0.72), Vector2(c.x + r * 0.38, c.y),
				Vector2(c.x - r * 0.4, c.y + r * 0.72)]), col, r * 0.3, true)
		&"check":
			ci.draw_polyline(PackedVector2Array([
				Vector2(c.x - r * 0.72, c.y + r * 0.02), Vector2(c.x - r * 0.2, c.y + r * 0.56),
				Vector2(c.x + r * 0.76, c.y - r * 0.6)]), col, r * 0.3, true)
