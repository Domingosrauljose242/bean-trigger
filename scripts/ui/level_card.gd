class_name LevelCard
extends UIButton
## Cartao-cartaz de um nivel: cabecalho com sol + skyline proprios (semente = numero),
## nome, descricao, "rota" por zonas (com o refem marcado) e rodape de estado.

var data: Dictionary = {}
var state: StringName = &"new" # new | done | locked | soon
var best := -1.0


func _init() -> void:
	super()
	hit_pad = Vector2(4.0, 4.0)


func _draw() -> void:
	if data.is_empty():
		return
	var w := size.x
	var h := size.y - 6.0
	var dy := 4.0 if _down else 0.0
	var fb := UIKit.font(true)
	var fr := UIKit.font(false)
	var dead := state == &"locked" or state == &"soon"
	var accent: Color = data["accent"]
	if dead:
		accent = accent.lerp(Color(0.38, 0.35, 0.46), 0.82)
	var cut := 26.0
	var poly := PackedVector2Array([Vector2(0, dy), Vector2(w - cut, dy), Vector2(w, dy + cut), Vector2(w, dy + h), Vector2(0, dy + h)])
	var shadow := PackedVector2Array()
	for p in poly:
		shadow.append(p + Vector2(0.0, 6.0 - dy))
	draw_colored_polygon(shadow, UIKit.SHADOW)
	draw_colored_polygon(poly, UIKit.CARD)
	# cabecalho
	var hh := h * 0.30
	var top := accent.lightened(0.12)
	var bot := accent.darkened(0.35)
	draw_polygon(PackedVector2Array([Vector2(0, dy), Vector2(w - cut, dy), Vector2(w, dy + cut), Vector2(w, dy + hh), Vector2(0, dy + hh)]),
		PackedColorArray([top, top, top.lerp(bot, 0.2), bot, bot]))
	draw_circle(Vector2(w * 0.74, dy + hh * 0.62), hh * 0.3, accent.lightened(0.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data["number"]) * 13 + 5
	var x := 0.0
	while x < w:
		var bw := rng.randf_range(16.0, 36.0)
		var bh := rng.randf_range(10.0, hh * 0.52)
		draw_rect(Rect2(x, dy + hh - bh, bw, bh), Color(UIKit.INK, 0.88))
		x += bw + rng.randf_range(0.0, 3.0)
	var num := "%02d" % int(data["number"])
	draw_string_outline(fb, Vector2(16, dy + 82), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 80, 8, UIKit.INK)
	draw_string(fb, Vector2(16, dy + 82), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 80, Color(UIKit.PAPER, 0.55 if dead else 1.0))
	if state == &"locked":
		UIKit.draw_icon(self, &"lock", Vector2(w - 46, dy + 50), 19.0, Color(UIKit.PAPER, 0.92), accent.darkened(0.3))
	elif state == &"done":
		draw_circle(Vector2(w - 48, dy + 56), 17.0, UIKit.OK)
		UIKit.draw_icon(self, &"check", Vector2(w - 48, dy + 56), 10.0, UIKit.INK)
	# corpo
	var name_col := Color(UIKit.PAPER, 0.5 if dead else 1.0)
	draw_multiline_string(fb, Vector2(18, dy + hh + 44), String(data["name"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, w - 36.0, 27, 2, name_col)
	draw_multiline_string(fr, Vector2(18, dy + hh + 118), String(data["tagline"]), HORIZONTAL_ALIGNMENT_LEFT, w - 36.0, 18, 2, Color(UIKit.MUTED, 0.75 if dead else 1.0))
	var yb := dy + h
	# rota por zonas
	var zones := int(data["zones"])
	if zones > 0 and state != &"soon":
		var gap := 4.0
		var zw := (w - 36.0 - gap * float(zones - 1)) / float(zones)
		for i in zones:
			var zx := 18.0 + (zw + gap) * float(i)
			var hz := i == int(data["hostage_zone"])
			var zc := UIKit.PAPER if hz else Color(accent, 0.9)
			draw_rect(Rect2(zx, yb - 112.0, zw, 11.0), Color(zc, 0.45 if dead else 1.0))
			if hz:
				var cx := zx + zw * 0.5
				draw_circle(Vector2(cx, yb - 128.0), 4.5, UIKit.PAPER)
				draw_rect(Rect2(cx - 4.5, yb - 122.0, 9.0, 7.0), UIKit.PAPER)
		var stats := "%d inimigos" % int(data["enemies"])
		var hs := int(data["hostages"])
		if hs > 0:
			stats += " · %d %s" % [hs, "refém" if hs == 1 else "reféns"]
		draw_string(fr, Vector2(18, yb - 76), stats, HORIZONTAL_ALIGNMENT_LEFT, w - 36.0, 18, Color(UIKit.PAPER, 0.5 if dead else 0.9))
	# rodape
	var chip := Rect2(18, yb - 56, w - 36, 42)
	var cpoly := UIKit.skew_poly(chip, 9.0)
	var label := ""
	var ico: StringName = &""
	var cc := UIKit.INK
	match state:
		&"new":
			draw_colored_polygon(cpoly, UIKit.ACCENT)
			label = "JOGAR"
			ico = &"play"
		&"done":
			draw_polyline(UIKit.closed(cpoly), Color(UIKit.OK, 0.9), 2.0, true)
			cc = UIKit.OK
			label = "MELHOR  " + UIKit.fmt_time(best) if best >= 0.0 else "REJOGAR"
		&"locked":
			draw_polyline(UIKit.closed(cpoly), Color(UIKit.MUTED, 0.5), 2.0, true)
			cc = Color(UIKit.MUTED, 0.9)
			label = "BLOQUEADO"
			ico = &"lock"
		_:
			draw_polyline(UIKit.closed(cpoly), Color(UIKit.MUTED, 0.35), 2.0, true)
			cc = Color(UIKit.MUTED, 0.8)
			label = "EM BREVE"
	var fs := 20
	var tw := UIKit.text_w(fb, label, fs)
	var ir := 9.0
	var total := tw + (ir * 2.0 + 10.0 if ico != &"" else 0.0)
	var cx := chip.position.x + chip.size.x * 0.5 - total * 0.5
	var cy := chip.position.y + chip.size.y * 0.5
	if ico != &"":
		UIKit.draw_icon(self, ico, Vector2(cx + ir, cy), ir, cc, UIKit.ACCENT if state == &"new" else UIKit.CARD)
		cx += ir * 2.0 + 10.0
	UIKit.draw_text_c(self, fb, label, Vector2(cx + tw * 0.5, cy), fs, cc)
	# contorno
	var edge := UIKit.ACCENT if (hovered or _down) and not dead else Color(UIKit.CARD_EDGE, 1.0)
	draw_polyline(UIKit.closed(poly), edge, 2.5, true)
	if dead:
		draw_colored_polygon(poly, Color(UIKit.INK, 0.28))
