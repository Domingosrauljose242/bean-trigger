class_name MenuBackdrop
extends Control
## Cenario noir do menu, desenhado por codigo: ceu, sol, 3 camadas de skyline
## com parallax lento, e o Bean num telhado a disparar de vez em quando.
## Tudo estatico (cache de desenho); so as camadas deslizam e o flash pisca.

class Skyline extends Control:
	var col := Color.BLACK
	var seed_v := 1
	var base := 0.82
	var h_min := 60.0
	var h_max := 200.0
	var w_min := 38.0
	var w_max := 96.0
	var lit := 0.0
	var lit_col := Color("ffd27a")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_v
		var by := size.y * base
		var x := 0.0
		while x < size.x:
			var bw := rng.randf_range(w_min, w_max)
			var bh := rng.randf_range(h_min, h_max)
			draw_rect(Rect2(x, by - bh, bw, size.y - (by - bh)), col)
			if rng.randf() < 0.2:
				draw_rect(Rect2(x + bw * 0.5 - 1.5, by - bh - 28.0, 3.0, 28.0), col)
			if lit > 0.0 and bw > 52.0:
				var cx := x + 9.0
				while cx < x + bw - 12.0:
					var cy := by - bh + 14.0
					while cy < by - 16.0:
						if rng.randf() < lit:
							draw_rect(Rect2(cx, cy, 6.0, 9.0), lit_col)
						cy += 21.0
					cx += 17.0
			x += bw + rng.randf_range(0.0, 7.0)


class Stage extends Control:
	var flash := false:
		set(v):
			flash = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var s := clampf(h / 648.0, 0.85, 1.5)
		var roof_y := h * 0.80
		var x0 := w * 0.60
		var rim := Color(UIKit.SUN, 0.55)
		# predio do telhado
		draw_rect(Rect2(x0, roof_y, w - x0 + 60.0, h - roof_y + 20.0), UIKit.INK)
		draw_rect(Rect2(x0 - 12.0, roof_y - 11.0 * s, w - x0 + 72.0, 13.0 * s), UIKit.INK)
		draw_line(Vector2(x0 - 12.0, roof_y - 11.0 * s), Vector2(w + 60.0, roof_y - 11.0 * s), rim, 2.0)
		draw_rect(Rect2(w * 0.935, roof_y - 78.0 * s, 4.0 * s, 68.0 * s), UIKit.INK)
		draw_rect(Rect2(w * 0.86, roof_y - 38.0 * s, 58.0 * s, 28.0 * s), UIKit.INK)
		# bean (frente = esquerda, o sol esta atras, a direita)
		draw_set_transform(Vector2(w * 0.76, roof_y - 11.0 * s), deg_to_rad(-4.0), Vector2(s, s))
		var ink := UIKit.INK
		# lenco vermelho (unico toque de cor viva)
		draw_colored_polygon(PackedVector2Array([
			Vector2(24, -120), Vector2(96, -142), Vector2(78, -122),
			Vector2(124, -112), Vector2(70, -100), Vector2(26, -98)]), UIKit.DANGER)
		# corpo-feijao
		draw_circle(Vector2(0, -44), 44.0, ink)
		draw_circle(Vector2(0, -150), 44.0, ink)
		draw_rect(Rect2(-44, -150, 88, 106), ink)
		draw_rect(Rect2(-36, -12, 32, 14), ink)
		draw_rect(Rect2(6, -12, 34, 14), ink)
		# contraluz do sol
		draw_arc(Vector2(0, -150), 44.0, deg_to_rad(-80.0), deg_to_rad(25.0), 18, Color(UIKit.SUN, 0.9), 3.0, true)
		draw_line(Vector2(44, -150), Vector2(44, -48), Color(UIKit.SUN, 0.6), 3.0)
		# oculos
		draw_rect(Rect2(-40, -162, 56, 13), UIKit.ACCENT)
		draw_rect(Rect2(-40, -162, 18, 4), Color(1, 1, 1, 0.7))
		# braco + arma
		draw_line(Vector2(-28, -108), Vector2(-96, -118), ink, 16.0)
		draw_rect(Rect2(-158, -133, 66, 21), ink)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-112, -113), Vector2(-96, -113), Vector2(-101, -88), Vector2(-117, -88)]), ink)
		draw_line(Vector2(-158, -133), Vector2(-92, -133), Color(UIKit.SUN, 0.55), 2.0)
		if flash:
			var c := Vector2(-176, -122)
			var pts := PackedVector2Array()
			for i in 16:
				var a := TAU * float(i) / 16.0
				var rr := 40.0 if i % 2 == 0 else 14.0
				pts.append(c + Vector2(cos(a) * rr * 1.25, sin(a) * rr))
			draw_colored_polygon(pts, UIKit.ACCENT)
			draw_circle(c, 11.0, UIKit.PAPER)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class Veil extends Control:
	var dim := 0.0:
		set(v):
			dim = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var clear := Color(UIKit.INK, 0.0)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.68, 0), Vector2(w * 0.68, h), Vector2(0, h)]),
			PackedColorArray([Color(UIKit.INK, 0.74), clear, clear, Color(UIKit.INK, 0.74)]))
		draw_polygon(PackedVector2Array([Vector2(0, h * 0.72), Vector2(w, h * 0.72), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([clear, clear, Color(UIKit.INK, 0.5), Color(UIKit.INK, 0.5)]))
		if dim > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(UIKit.INK, dim))


var _stage: Stage
var _veil: Veil
var _timer: Timer
var _tweens: Array[Tween] = []
var _mode: StringName = &"title"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_flash)
	add_child(_timer)
	resized.connect(_rebuild)
	_rebuild()
	_timer.start(1.6)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var y1 := h * 0.58
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, y1), Vector2(0, y1)]),
		PackedColorArray([UIKit.BG_TOP, UIKit.BG_TOP, UIKit.BG_MID, UIKit.BG_MID]))
	draw_polygon(PackedVector2Array([Vector2(0, y1), Vector2(w, y1), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([UIKit.BG_MID, UIKit.BG_MID, UIKit.BG_HORIZON, UIKit.BG_HORIZON]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 46:
		var p := Vector2(rng.randf() * w, rng.randf() * h * 0.42)
		draw_circle(p, rng.randf_range(0.8, 1.7), Color(UIKit.PAPER, rng.randf_range(0.25, 0.7)))
	var sc := Vector2(w * 0.70, h * 0.56)
	var sr := h * 0.27
	draw_circle(sc, sr * 1.9, Color(UIKit.SUN, 0.07))
	draw_circle(sc, sr * 1.4, Color(UIKit.SUN, 0.13))
	draw_circle(sc, sr, UIKit.SUN)


func _rebuild() -> void:
	for t in _tweens:
		if t and t.is_valid():
			t.kill()
	_tweens.clear()
	for c in get_children():
		if c is Timer:
			continue
		remove_child(c)
		c.queue_free()
	queue_redraw()
	var pad := 44.0
	# seed, cor, base, h_min, h_max, w_min, w_max, janelas, amplitude, duracao
	var specs := [
		[11, Color("34204f"), 0.80, 70.0, 230.0, 44.0, 110.0, 0.10, 14.0, 9.0],
		[23, Color("1f1235"), 0.88, 60.0, 190.0, 40.0, 100.0, 0.07, 22.0, 7.0],
	]
	for sp in specs:
		var l := Skyline.new()
		l.seed_v = sp[0]
		l.col = sp[1]
		l.base = sp[2]
		l.h_min = sp[3]
		l.h_max = sp[4]
		l.w_min = sp[5]
		l.w_max = sp[6]
		l.lit = sp[7]
		l.size = Vector2(size.x + pad * 2.0, size.y)
		l.position = Vector2(-pad, 0.0)
		add_child(l)
		var tw := create_tween().set_loops().set_ignore_time_scale(true)
		tw.tween_property(l, "position:x", -pad + sp[8], sp[9]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(l, "position:x", -pad - sp[8], sp[9]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tweens.append(tw)
	_stage = Stage.new()
	_stage.size = size
	add_child(_stage)
	var near := Skyline.new()
	near.seed_v = 41
	near.col = UIKit.INK
	near.base = 0.97
	near.h_min = 26.0
	near.h_max = 80.0
	near.w_min = 50.0
	near.w_max = 120.0
	near.size = Vector2(size.x * 0.62, size.y)
	add_child(near)
	_veil = Veil.new()
	_veil.size = size
	add_child(_veil)
	_apply_mode(true)


func set_mode(mode: StringName) -> void:
	_mode = mode
	_apply_mode(false)


func _apply_mode(instant: bool) -> void:
	if _stage == null:
		return
	var title := _mode == &"title"
	var a := 1.0 if title else 0.0
	var d := 0.0 if title else 0.5
	if instant:
		_stage.modulate.a = a
		_veil.dim = d
		return
	var tw := create_tween().set_parallel(true).set_ignore_time_scale(true)
	tw.tween_property(_stage, "modulate:a", a, 0.3)
	tw.tween_property(_veil, "dim", d, 0.3)


func _flash() -> void:
	if is_instance_valid(_stage) and _stage.modulate.a > 0.5:
		_stage.flash = true
		var tw := create_tween().set_ignore_time_scale(true)
		tw.tween_property(_stage, "position:x", 5.0, 0.04)
		tw.tween_callback(_flash_off)
		tw.tween_property(_stage, "position:x", 0.0, 0.16).set_trans(Tween.TRANS_SINE)
	_timer.start(randf_range(2.2, 4.2))


func _flash_off() -> void:
	if is_instance_valid(_stage):
		_stage.flash = false
