extends Node2D
# Anel de recarga de um botao touch (ex.: ATK): enche a medida que o cooldown
# acaba. Sem cooldown (ratio 1), some. Desenho simples, sem texturas.

@export var radius: float = 48.0
@export var width: float = 6.0

var ratio: float = 1.0


func set_ratio(v: float) -> void:
	var r := clampf(v, 0.0, 1.0)
	if is_equal_approx(r, ratio):
		return
	ratio = r
	queue_redraw()


func _draw() -> void:
	if ratio >= 1.0:
		return
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.15), width, true)
	if ratio > 0.001:
		draw_arc(Vector2.ZERO, radius, -PI / 2.0, -PI / 2.0 + TAU * ratio, 48, Color(1.0, 0.75, 0.3, 0.9), width, true)
