class_name UIPointerControl
extends Control
## Base dos controlos de UI. O `Button` do Godot nao recebe toque neste projeto
## (emulate_mouse_from_touch = false), por isso o toque e tratado aqui, a mao.
## PC: o rato gera toque emulado (emulate_touch_from_mouse = true), tambem coberto.

var enabled := true:
	set(v):
		enabled = v
		queue_redraw()
## Area de toque extra (alem do desenho). Dedos nao tem pixel-perfect.
var hit_pad := Vector2(8.0, 8.0)
var hovered := false

var _finger := -1 # -1 nenhum, -2 rato, >=0 indice do toque


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


# Sobrepor nas subclasses
func _press(_p: Vector2) -> void:
	pass


func _drag(_p: Vector2) -> void:
	pass


func _release(_p: Vector2, _inside: bool) -> void:
	pass


func _hit(p: Vector2) -> bool:
	var r := Rect2(global_position, size)
	return r.grow_individual(hit_pad.x, hit_pad.y, hit_pad.x, hit_pad.y).has_point(p)


func _input(event: InputEvent) -> void:
	if not enabled or not is_visible_in_tree():
		if _finger != -1:
			_finger = -1
			_release(Vector2.ZERO, false)
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _finger == -1 and _hit(t.position):
				_finger = t.index
				_press(t.position)
				get_viewport().set_input_as_handled()
		elif t.index == _finger:
			_finger = -1
			get_viewport().set_input_as_handled() # antes: a acao pode remover este no
			_release(t.position, _hit(t.position))
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _finger:
			_drag(d.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		var h := _hit(m.position)
		if h != hovered:
			hovered = h
			queue_redraw()
		if _finger == -2:
			_drag(m.position)
	elif event is InputEventMouseButton and not Input.is_emulating_touch_from_mouse():
		var b := event as InputEventMouseButton
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		if b.pressed:
			if _finger == -1 and _hit(b.position):
				_finger = -2
				_press(b.position)
				get_viewport().set_input_as_handled()
		elif _finger == -2:
			_finger = -1
			get_viewport().set_input_as_handled()
			_release(b.position, _hit(b.position))
