extends CanvasLayer
# Botao de explosivo com mira por arrasto (orientado a dados: ExplosiveData).
# - Toque rapido: lancamento automatico (player.request_throw).
# - Segurar e arrastar: mira manual com bullet time leve, trajetoria tracejada e circulo
#   de impacto com o raio da explosao. Soltar lanca.
# - Arrastar para fora e voltar ao centro do botao: cancela (nao gasta o explosivo).
# - Chip pequeno ao lado do botao troca o tipo de explosivo (so com 2+ tipos).
# Criado por codigo pelo Player. Substitui grenade_hud.gd.

@export var anchor := Vector2(0.745, 0.62)
@export var button_radius := 46.0
@export var hit_scale := 1.3
@export var arm_distance := 28.0
@export var dead_zone := 18.0
@export var max_drag := 130.0
@export var snap_angle_deg := 14.0
@export var snap_max_distance := 20.0
@export var preview_steps := 40
@export var preview_dt := 0.05
@export var preview_dots := 22
@export var chip_radius := 17.0

var player # untyped de proposito
var data: ExplosiveData = null
var count := 0
var max_count := 0
var types := 1

# Modo Titan: o botao vira o botao de misseis (recarga em anel, mira em linha reta).
var _titan_on := false
var _titan_frac := 1.0
const TITAN_COL := Color(0.2, 0.85, 1.0)

var _finger := -1
var _armed := false
var _cancel := false
var _drag := Vector2.ZERO
var _vel := Vector3.ZERO
var _snapped := false
var _gravity := 9.8

var _canvas: Control
var _root3d: Node3D
var _dots: Array[MeshInstance3D] = []
var _marker: MeshInstance3D
var _dot_mat: StandardMaterial3D
var _marker_mat: StandardMaterial3D


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	if player == null:
		player = get_parent()
	if player == null:
		player = get_tree().get_first_node_in_group("player")
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))

	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_pad)
	add_child(_canvas)
	get_viewport().size_changed.connect(_canvas.queue_redraw)

	if player != null:
		if player.has_signal("explosives_changed"):
			player.explosives_changed.connect(_on_explosives_changed)
		if player.has_signal("titan_changed"):
			player.titan_changed.connect(_on_titan_changed)
		var d = player.current_explosive()
		if d != null:
			_on_explosives_changed(d, player.explosive_count(d), d.max_count, player.explosive_arsenal.size())
	_build_preview.call_deferred()
	_canvas.queue_redraw()


func _on_explosives_changed(d: ExplosiveData, c: int, m: int, t: int) -> void:
	data = d
	count = c
	max_count = m
	types = t
	_update_marker_radius()
	if _canvas != null:
		_canvas.queue_redraw()


func _on_titan_changed(active: bool, _current: int, _max_hp: int) -> void:
	# o sinal tambem sai a cada dano do Titan: so reage quando o modo muda
	if active == _titan_on:
		return
	_titan_on = active
	_titan_frac = 1.0
	# trocar de modo no meio de uma mira: cancela sem gastar nada
	if _armed:
		_set_aiming(false)
	_finger = -1
	_armed = false
	_cancel = false
	_update_preview_visibility()
	_update_marker_radius()
	if _canvas != null:
		_canvas.queue_redraw()


func _process(_delta: float) -> void:
	if not _titan_on or player == null or not is_instance_valid(player):
		return
	_titan_frac = player.titan_missile_frac()
	if _canvas != null:
		_canvas.queue_redraw()


# No Titan a salva tem recarga propria (o suit controla); fora dele conta a quantidade.
func _has_ammo() -> bool:
	return _titan_on or count > 0


func _blast_radius() -> float:
	if _titan_on and player != null and is_instance_valid(player) and player.titan != null and is_instance_valid(player.titan):
		return float(player.titan.missile_blast_radius)
	return data.blast_radius if data != null else 1.0


func _build_preview() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	_root3d = Node3D.new()
	_root3d.visible = false
	scene.add_child(_root3d)

	_dot_mat = StandardMaterial3D.new()
	_dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dot_mat.albedo_color = Color(1, 1, 1, 0.85)
	var sphere := SphereMesh.new()
	sphere.radius = 0.07
	sphere.height = 0.14
	sphere.radial_segments = 8
	sphere.rings = 4
	for i in preview_dots:
		var dot := MeshInstance3D.new()
		dot.mesh = sphere
		dot.material_override = _dot_mat
		_root3d.add_child(dot)
		_dots.append(dot)

	_marker_mat = StandardMaterial3D.new()
	_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_marker_mat.albedo_color = Color(1, 1, 1, 0.2)
	var disc := CylinderMesh.new()
	disc.height = 0.02
	disc.radial_segments = 32
	_marker = MeshInstance3D.new()
	_marker.mesh = disc
	_marker.material_override = _marker_mat
	_marker.rotation.x = PI / 2.0 # disco de frente para a camara lateral
	_root3d.add_child(_marker)
	_update_marker_radius()


func _update_marker_radius() -> void:
	if _marker == null or data == null:
		return
	var disc := _marker.mesh as CylinderMesh
	disc.top_radius = _blast_radius()
	disc.bottom_radius = _blast_radius()


func _exit_tree() -> void:
	if _armed:
		_set_aiming(false)
	if _root3d != null and is_instance_valid(_root3d):
		_root3d.queue_free()


# ---------- entrada ----------

func _center() -> Vector2:
	return get_viewport().get_visible_rect().size * anchor


func _chip_center() -> Vector2:
	return _center() + Vector2(button_radius * 0.85, -button_radius * 1.0)


func _in_button(pos: Vector2) -> bool:
	return pos.distance_to(_center()) <= button_radius * hit_scale


# PC: botao e chip de troca sao zona de UI (o clique nao deve disparar junto).
func claims_point(pos: Vector2) -> bool:
	if _in_button(pos):
		return true
	return pos.distance_to(_chip_center()) <= chip_radius * 1.4 + 10.0


func _input(event: InputEvent) -> void:
	if player == null or not is_instance_valid(player) or data == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if not _titan_on and types > 1 and event.position.distance_to(_chip_center()) <= chip_radius * 1.4:
				player.request_next_explosive()
				get_viewport().set_input_as_handled()
				return
			if _finger == -1 and _has_ammo() and _in_button(event.position):
				_finger = event.index
				_armed = false
				_cancel = false
				_drag = Vector2.ZERO
				get_viewport().set_input_as_handled()
				_canvas.queue_redraw()
		elif event.index == _finger:
			_release()
	elif event is InputEventScreenDrag and event.index == _finger:
		_update_drag(event.position)
		get_viewport().set_input_as_handled()


func _update_drag(pos: Vector2) -> void:
	_drag = pos - _center()
	var dist := _drag.length()
	if not _armed and dist >= arm_distance:
		_armed = true
		_set_aiming(true)
	if _armed:
		_cancel = dist < dead_zone
		if not _cancel:
			_compute_throw(dist)
		_update_preview_visibility()
	_canvas.queue_redraw()


func _release() -> void:
	var was_armed := _armed
	var was_cancel := _cancel
	_finger = -1
	_armed = false
	_cancel = false
	if was_armed:
		_set_aiming(false)
		if not was_cancel:
			player.throw_explosive_with_velocity(_vel)
	else:
		player.request_throw() # toque rapido = automatico
	_update_preview_visibility()
	_canvas.queue_redraw()


func _set_aiming(on: bool) -> void:
	if player != null and is_instance_valid(player):
		player.set_explosive_aiming(on)


# ---------- calculo do arremesso ----------

func _compute_throw(dist: float) -> void:
	var dir := Vector2(_drag.x, -_drag.y).normalized()
	var power := clampf((dist - dead_zone) / (max_drag - dead_zone), 0.0, 1.0)
	var origin: Vector3 = player.get_explosive_origin()
	if _titan_on:
		# misseis voam em linha reta: sem magnetismo nem gravidade
		var ms: float = float(player.titan_config.missile_speed) if player.titan_config != null else 15.0
		_vel = Vector3(dir.x * ms, dir.y * ms, 0.0)
		_snapped = false
		_simulate(origin)
		return
	var speed := lerpf(data.min_aim_speed, data.max_aim_speed, power)
	_vel = Vector3(dir.x * speed, dir.y * speed, 0.0)
	_snapped = false
	_try_snap(origin, speed)
	_simulate(origin)


# Centro do alvo: CollisionShape3D filho, senao 1 m acima da origem.
func _aim_point(body: Node3D) -> Vector3:
	for c in body.get_children():
		if c is CollisionShape3D:
			return c.global_position
	return body.global_position + Vector3(0.0, 1.0, 0.0)


# Magnetismo: se um inimigo/barril estiver perto da direcao, ajusta o angulo para
# a trajetoria (mesma velocidade) passar pelo centro dele.
func _try_snap(origin: Vector3, speed: float) -> void:
	var cur_angle := atan2(_vel.y, _vel.x)
	var best_diff := deg_to_rad(snap_angle_deg)
	var best_vel := Vector3.ZERO
	var g := _gravity * data.gravity_scale
	var v2 := speed * speed
	for group in ["enemy", "explosive"]:
		for t in get_tree().get_nodes_in_group(group):
			if not (t is Node3D) or not is_instance_valid(t):
				continue
			var tp: Vector3 = _aim_point(t)
			var dx := tp.x - origin.x
			var dy := tp.y - origin.y
			var d := absf(dx)
			if d < 0.5 or d > snap_max_distance:
				continue
			var disc := v2 * v2 - g * (g * d * d + 2.0 * dy * v2)
			if disc < 0.0:
				continue
			for s: float in [-1.0, 1.0]: # arco baixo e arco alto
				var th := atan((v2 + s * sqrt(disc)) / (g * d))
				var vel := Vector3(signf(dx) * speed * cos(th), speed * sin(th), 0.0)
				var diff := absf(angle_difference(cur_angle, atan2(vel.y, vel.x)))
				if diff < best_diff:
					best_diff = diff
					best_vel = vel
	if best_vel != Vector3.ZERO:
		_vel = best_vel
		_snapped = true


func _simulate(origin: Vector3) -> void:
	if _root3d == null:
		return
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var g := Vector3.ZERO if _titan_on else Vector3(0.0, -_gravity * data.gravity_scale, 0.0)
	var p := origin
	var v := _vel
	var pts: Array[Vector3] = [p]
	var excl: Array[RID] = []
	excl.append(player.get_rid())
	for i in preview_steps:
		var np := p + v * preview_dt + 0.5 * g * preview_dt * preview_dt
		var q := PhysicsRayQueryParameters3D.create(p, np)
		q.exclude = excl
		var r := space.intersect_ray(q)
		if not r.is_empty():
			np = r.position
			pts.append(np)
			break
		pts.append(np)
		v += g * preview_dt
		p = np
	var stride := maxi(1, int(ceil(float(pts.size()) / float(_dots.size()))))
	for k in _dots.size():
		var idx := k * stride + 1
		if idx < pts.size():
			_dots[k].global_position = pts[idx]
			_dots[k].visible = true
		else:
			_dots[k].visible = false
	_marker.global_position = pts[pts.size() - 1]
	var col := Color(1.0, 0.9, 0.3) if _snapped else Color.WHITE
	_dot_mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	_marker_mat.albedo_color = Color(col.r, col.g, col.b, 0.2)


func _update_preview_visibility() -> void:
	if _root3d != null:
		_root3d.visible = _armed and not _cancel


# ---------- desenho do botao ----------

func _draw_pad() -> void:
	if data == null:
		return
	var c := _center()
	var has_ammo := _has_ammo()
	var a := 1.0 if has_ammo else 0.35
	var base := Color(data.color.r, data.color.g, data.color.b, 0.85 * a)
	if _titan_on:
		a = 1.0 if _titan_frac >= 1.0 else 0.55
		base = Color(TITAN_COL.r, TITAN_COL.g, TITAN_COL.b, 0.85 * a)
	if _armed:
		var tip := _drag.limit_length(max_drag)
		_canvas.draw_arc(c, max_drag, 0.0, TAU, 64, Color(1, 1, 1, 0.22), 2.0)
		if _cancel:
			base = Color(0.8, 0.2, 0.2, 0.9)
		else:
			_canvas.draw_line(c, c + tip, Color(1, 1, 1, 0.6), 3.0)
			_canvas.draw_circle(c + tip, 14.0, Color(1, 0.95, 0.5, 0.55) if _snapped else Color(1, 1, 1, 0.5))
	_canvas.draw_circle(c, button_radius, base)
	_canvas.draw_arc(c, button_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.5 * a), 2.0)
	if _titan_on and _titan_frac < 1.0:
		# anel de recarga dos misseis (comeca no topo, sentido horario)
		_canvas.draw_arc(c, button_radius + 5.0, -PI * 0.5, -PI * 0.5 + TAU * _titan_frac, 48, TITAN_COL, 4.0)
	var font := ThemeDB.fallback_font
	var w := button_radius * 2.0
	var title := "X" if _cancel else ("MISSEIS" if _titan_on else data.display_name.to_upper())
	var size := 26 if _cancel else (13 if title.length() <= 8 else 10)
	_label(font, title, c + Vector2(-button_radius, -2.0), w, size, a)
	if not _cancel:
		var sub := ("%d%%" % int(_titan_frac * 100.0) if _titan_frac < 1.0 else "x%d" % player.titan_missiles_left()) if _titan_on else "x%d" % count
		_label(font, sub, c + Vector2(-button_radius, 16.0), w, 15, a)
	if types > 1 and not _titan_on:
		var cc := _chip_center()
		_canvas.draw_circle(cc, chip_radius, Color(0.1, 0.1, 0.12, 0.85))
		_canvas.draw_arc(cc, chip_radius, 0.0, TAU, 32, Color(1, 1, 1, 0.6), 2.0)
		_label(font, "<>", cc + Vector2(-chip_radius, 4.0), chip_radius * 2.0, 12, 1.0)


func _label(font: Font, text: String, pos: Vector2, width: float, size: int, a: float) -> void:
	_canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, 4, Color(0, 0, 0, a))
	_canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color(1, 1, 1, a))
