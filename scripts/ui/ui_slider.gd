class_name UISlider
extends UIPointerControl
## Slider 0..1 com arrasto por toque (ScrollContainer/HSlider nao servem aqui).

signal value_changed(v: float)

var value := 0.9:
	set(v):
		value = clampf(v, 0.0, 1.0)
		queue_redraw()

const PAD := 22.0


func _init() -> void:
	super()
	hit_pad = Vector2(10.0, 22.0)


func _press(p: Vector2) -> void:
	GameFlow.sfx(&"tap")
	_set_from(p.x)


func _drag(p: Vector2) -> void:
	_set_from(p.x)


func _set_from(x: float) -> void:
	var t := clampf((x - global_position.x - PAD) / maxf(1.0, size.x - PAD * 2.0), 0.0, 1.0)
	if not is_equal_approx(t, value):
		value = t
		value_changed.emit(t)


func _draw() -> void:
	var cy := size.y * 0.5
	var x0 := PAD
	var x1 := size.x - PAD
	var xv := lerpf(x0, x1, value)
	draw_colored_polygon(UIKit.skew_poly(Rect2(x0 - 6.0, cy - 6.0, x1 - x0 + 12.0, 12.0), 6.0), Color(0.18, 0.12, 0.3, 1.0))
	if xv > x0:
		draw_colored_polygon(UIKit.skew_poly(Rect2(x0 - 6.0, cy - 6.0, xv - x0 + 6.0, 12.0), 6.0), UIKit.ACCENT)
	var d := 17.0 if _finger != -1 else 14.0
	var pts := PackedVector2Array([Vector2(xv, cy - d), Vector2(xv + d, cy), Vector2(xv, cy + d), Vector2(xv - d, cy)])
	draw_colored_polygon(pts, UIKit.PAPER)
	draw_polyline(UIKit.closed(pts), UIKit.INK, 2.0, true)
