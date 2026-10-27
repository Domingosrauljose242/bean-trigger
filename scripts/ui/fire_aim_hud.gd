extends CanvasLayer
# Mira manual do TIRO por arrasto (mira 100 % manual, sem auto-mira). Reutilizado pela sniper.
# Arma normal:
# - Segurar TIRO sem arrastar: rajada na horizontal (ou na ultima direcao memorizada).
# - Segurar e arrastar (a partir de onde o dedo tocou): a direcao do arrasto e a direcao do
#   tiro (nao e fisga). A rajada continua enquanto o dedo estiver em cima, e a mira acompanha
#   o dedo. Preview tracejado ate onde a bala vai (atravessando os inimigos que a arma atravessa).
# - Voltar o dedo ao ponto de toque (zona morta, 14 px; arma aos 20 px): volta a horizontal/memo.
# - Ao largar, a mira volta ao centro: o toque seguinte volta a disparar na horizontal ate haver
#   novo arrasto. Isto evita que uma direcao antiga fique presa entre rajadas.
# Sniper (arma com manual_aim = true): SEM gesto novo, mesmo arrasto.
# - Fica em mira enquanto segura (camera com look_ahead, SEM slow-mo); dispara ao
#   soltar (sem arrasto vai na horizontal) ou sozinha ao puxar ate ao limite.
# - Preview e linha solida (MeshInstance3D fino, sem sombreamento) do Muzzle ao primeiro
#   obstaculo, com tom mais fraco depois do primeiro inimigo; nunca some (flash no
#   disparo, esmaecida em cooldown).
#   Usa o mesmo raycast do hitscan do Player, por isso nunca mente.
# - Magnetismo em inimigos e barris perto da direcao (arma normal: 10 graus / 20 m;
#   sniper: weapon.aim_snap_deg / weapon.aim_range).
# Criado por codigo pelo Player. Nao depende da posicao do botao: reivindica o dedo que acabou de
# apertar o TIRO (player.touch_fire_held). Nenhuma mira do tiro muda o tempo.

@export var arm_distance := 20.0
@export var dead_zone := 14.0
@export var max_drag := 110.0
@export var snap_angle_deg := 10.0
@export var snap_max_distance := 20.0
@export var preview_length := 30.0
@export var preview_spacing := 0.5
@export var preview_dots := 60
@export var claim_frames := 6
@export var memory_dots := 5
@export var limit_fire_epsilon := 2.0
# histerese do fogo continuo: depois de entrar no aro, so sai abaixo desta fracao do aro
@export var limit_release_ratio := 0.85
# sniper: raio (px) em volta do CENTRO do botao TIRO onde soltar cancela (mostra o X)
@export var cancel_zone := 26.0

var player # untyped de proposito

var _finger := -1
var _origin := Vector2.ZERO
var _armed := false
var _in_dead_zone := false
var _drag := Vector2.ZERO
var _dir := Vector3.RIGHT
var _snapped := false
var _limit_firing := false
var _touch_start := Vector2.ZERO
var _origin_is_button := false

# toque que acabou de comecar e ainda pode ser o do botao TIRO
var _pending := -1
var _pending_pos := Vector2.ZERO
var _pending_frames := 0

var _canvas: Control
var _root3d: Node3D
var _dots: Array[MeshInstance3D] = []
var _dot_mat: StandardMaterial3D
# Linha da sniper (arma com manual_aim): MeshInstance3D fino e sem sombreamento do
# Muzzle ao primeiro obstaculo; tom mais fraco depois do primeiro inimigo atravessado.
# Usa exatamente a mesma logica do hitscan do Player, por isso a linha nunca mente.
# Nunca some: flash branco no disparo, esmaecida em cooldown.
var _line_strong: MeshInstance3D
var _line_weak: MeshInstance3D
var _line_mat_strong: StandardMaterial3D
var _line_mat_weak: StandardMaterial3D
const LINE_THICK := 0.06
# Flash de disparo da sniper (novo metodo de mostrar o tiro: a linha nunca some).
var _line_flash: float = 0.0
var _was_ready: bool = true
const FLASH_TIME := 0.12
# Tremor pos-disparo (como na vida real: treme logo apos o tiro e estabiliza).
var _tremble: float = 99.0
const TREMBLE_TIME := 0.45
const TREMBLE_AMP := 0.12


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	# corre antes do Player: ele le fire_aim_holding no _physics_process
	process_priority = -100
	if player == null:
		player = get_parent()
	if player == null:
		player = get_tree().get_first_node_in_group("player")

	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_pad)
	add_child(_canvas)
	_build_preview.call_deferred()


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
		dot.visible = false
		_root3d.add_child(dot)
		_dots.append(dot)

	_line_mat_strong = StandardMaterial3D.new()
	_line_mat_strong.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat_strong.albedo_color = Color(1.0, 0.95, 0.6, 0.95)
	_line_mat_weak = StandardMaterial3D.new()
	_line_mat_weak.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat_weak.albedo_color = Color(1.0, 0.95, 0.6, 0.35)
	var box := BoxMesh.new()
	box.size = Vector3(1.0, LINE_THICK, LINE_THICK)
	_line_strong = MeshInstance3D.new()
	_line_strong.mesh = box
	_line_strong.material_override = _line_mat_strong
	_line_strong.visible = false
	_root3d.add_child(_line_strong)
	_line_weak = MeshInstance3D.new()
	_line_weak.mesh = box
	_line_weak.material_override = _line_mat_weak
	_line_weak.visible = false
	_root3d.add_child(_line_weak)


func _exit_tree() -> void:
	_stop_holding()
	if _root3d != null and is_instance_valid(_root3d):
		_root3d.queue_free()


# ---------- entrada ----------

# Nao marca o evento como tratado: o botao TIRO do touch_controls continua a funcionar.
func _input(event: InputEvent) -> void:
	if player == null or not is_instance_valid(player):
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _finger == -1:
				_pending = event.index
				_pending_pos = event.position
				_pending_frames = 0
		else:
			if event.index == _pending:
				_pending = -1
			if event.index == _finger:
				_release()
	elif event is InputEventScreenDrag and event.index == _finger:
		_update_drag(event.position)


func _update_drag(pos: Vector2) -> void:
	_drag = pos - _origin
	var dist := _drag.length()
	# arma ao mover arm_distance a partir de onde o dedo tocou (toque seco nunca arma)
	if not _armed and (pos - _touch_start).length() >= arm_distance:
		_armed = true
	if _armed:
		_in_dead_zone = dist < (cancel_zone if _origin_is_button else dead_zone)


# Centro do botao TIRO no ecra (via TouchControls); ZERO se nao existir (PC, etc.).
func _shoot_button_center() -> Vector2:
	var scene := get_tree().current_scene
	if scene == null:
		return Vector2.ZERO
	var tc = scene.find_child("TouchControls", true, false)
	if tc == null or tc.get("shoot_button") == null or not tc.has_method("_button_center"):
		return Vector2.ZERO
	return tc._button_center(tc.shoot_button)


func _is_manual() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if not player.has_method("current_weapon"):
		return false
	var w = player.current_weapon()
	return w != null and w.manual_aim


func _release() -> void:
	# Sniper (manual_aim): dispara SEMPRE ao soltar; com arrasto vai na mira,
	# sem arrasto vai na horizontal (ZERO = frente). Sem tempo perdido.
	var was_live := _armed and not _in_dead_zone
	# Armou e voltou ao centro = CANCELA (igual ao botao do explosivo): sem tiro.
	var cancelled := _armed and _in_dead_zone
	var was_limit := _limit_firing
	var shot_dir := _dir if was_live else Vector3.ZERO
	var manual := _is_manual()
	_stop_holding()
	_finger = -1
	_armed = false
	_in_dead_zone = false
	if manual and player != null and is_instance_valid(player):
		player.set_sniper_aiming(false)
		player.sniper_rapid = false
		player.clear_fire_memory() # sniper nao tem "mira que fica"
		# toque seco (nunca armou) = horizontal; arrasto valido = na mira;
		# cancelado ou em fogo continuo = nenhum tiro extra ao soltar
		if not cancelled and not was_limit and not player.special_active:
			player.request_manual_shot(shot_dir)
	elif player != null and is_instance_valid(player):
		# O gesto acabou: a proxima rajada comeca no centro do botao.
		# Manter esta memoria fazia a mira parecer presa depois de largar o dedo.
		player.clear_fire_memory()
	_dir = Vector3.RIGHT
	_drag = Vector2.ZERO
	_limit_firing = false
	_hide_line()
	_update_preview_visibility(false)
	_canvas.queue_redraw()


func _stop_holding() -> void:
	if player != null and is_instance_valid(player):
		player.fire_aim_holding = false
		player.sniper_rapid = false
		player.clear_fire_aim()


# ---------- por frame ----------

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return

	# O toque que acabou de apertar o TIRO: o touch_controls pode levar alguns frames
	# a marcar touch_fire_held, por isso espera um pouco antes de desistir.
	if _pending != -1 and _finger == -1:
		if player.touch_fire_held:
			_finger = _pending
			_touch_start = _pending_pos
			_origin = _pending_pos
			_origin_is_button = false
			# todas as armas: o centro do botao TIRO e o ponto de cancelar (como na granada)
			var bc := _shoot_button_center()
			if bc != Vector2.ZERO:
				_origin = bc
				_origin_is_button = true
			_armed = false
			_in_dead_zone = false
			_drag = Vector2.ZERO
			player.clear_fire_aim()
			_pending = -1
		else:
			_pending_frames += 1
			if _pending_frames > claim_frames:
				_pending = -1

	if _finger == -1:
		# PC: mira de cursor (J + rato) com o mesmo preview do arrasto.
		if player.get("pc_aiming") == true:
			_preview_pc(delta)
			return
		if not _is_manual():
			_show_memory()
		else:
			_hide_line()
			_update_preview_visibility(false)
		return

	# Mantem a rajada mesmo que o botao do touch_controls solte ao arrastar para fora.
	player.fire_aim_holding = true
	# Voltou ao centro do botao (X): o player para de disparar e nao dispara ao soltar.
	player.fire_cancel = _armed and _in_dead_zone

	var manual := _is_manual()
	var live: bool = _armed and not _in_dead_zone
	if live:
		var dir2 := Vector2(_drag.x, -_drag.y).normalized()
		var origin: Vector3 = player.muzzle.global_position
		if manual:
			var w = player.current_weapon()
			dir2 = _snap(dir2, origin, w.aim_snap_deg, w.aim_range)
		else:
			dir2 = _snap(dir2, origin, snap_angle_deg, snap_max_distance)
		_dir = Vector3(dir2.x, dir2.y, 0.0)
		player.set_fire_aim(_dir)
		if manual:
			# Sniper: sem "mira que fica" e sem slow-mo, so linha solida.
			# Mesma logica do hitscan: a linha nunca mente.
			_dir = player.fire_aim_dir
			player.set_sniper_aiming(true)
			_hide_dots()
			_simulate_line(origin, _dir)
			# Fogo continuo no limite do arrasto, com histerese: entra ao tocar o aro
			# (max_drag - epsilon) e so sai ao recuar abaixo de limit_release_ratio do aro,
			# para o tremor do dedo no Android nao cortar a rajada. Recuar ate ao centro cancela.
			var dl := _drag.length()
			if _limit_firing:
				_limit_firing = dl >= max_drag * limit_release_ratio
			else:
				_limit_firing = dl >= max_drag - limit_fire_epsilon
			player.sniper_rapid = _limit_firing
			if _limit_firing and player.fire_timer <= 0.0 and not player.reloading:
				player.request_manual_shot(_dir)
		else:
			_limit_firing = false
			player.sniper_rapid = false
			player.remember_fire_aim(_dir)
			_hide_line()
			_simulate(origin, int(player.current_weapon().pierces))
	else:
		_limit_firing = false
		player.sniper_rapid = false
		player.clear_fire_aim()
		if manual:
			player.set_sniper_aiming(false)
			_hide_line()
			if _armed and _in_dead_zone:
				player.clear_fire_memory() # voltou a zona morta: cancela, sem tiro
		else:
			_hide_line()
			if _armed and _in_dead_zone:
				player.clear_fire_memory() # voltou a zona morta: horizontal de novo
	# durante o especial o tiro esta bloqueado: sem preview
	# "preview_on" e nao "show": CanvasLayer ja tem um metodo show()
	var preview_on: bool = live and not player.special_active
	if manual and live:
		# sniper: a linha NUNCA some; o estilo (flash/esmaecido) diz o estado
		_update_line_style(delta)
	_update_preview_visibility(preview_on)
	_canvas.queue_redraw()


# Magnetismo: se um inimigo ou barril estiver perto da direcao, aponta para o centro dele.
func _snap(dir: Vector2, origin: Vector3, angle_deg: float = -1.0, max_dist: float = -1.0) -> Vector2:
	_snapped = false
	var use_angle: float = snap_angle_deg if angle_deg < 0.0 else angle_deg
	var use_dist: float = snap_max_distance if max_dist < 0.0 else max_dist
	var best := deg_to_rad(use_angle)
	var out := dir
	# helicopteros so atraem a mira do missil (as outras armas nao os afetam)
	var snap_groups: Array[String] = ["enemy", "explosive"]
	var cw = player.current_weapon() if player != null and player.has_method("current_weapon") else null
	if cw != null and cw.projectile_scene != null:
		snap_groups.append("helicopter")
	for group in snap_groups:
		for t in get_tree().get_nodes_in_group(group):
			if not (t is Node3D) or not is_instance_valid(t):
				continue
			if t.get("dead") == true:
				continue
			var tp: Vector3 = AimMath.aim_point(t)
			var to := Vector2(tp.x - origin.x, tp.y - origin.y)
			var dist := to.length()
			if dist < 0.5 or dist > use_dist:
				continue
			var diff := absf(dir.angle_to(to))
			if diff < best:
				best = diff
				out = to.normalized()
				_snapped = true
	return out


# Linha reta ate a primeira parede (o tiro normal nao ricocheteia); atravessa inimigos e
# barris tantas vezes quanto a arma atravessa.
func _simulate(origin: Vector3, pierces_left: int) -> void:
	if _root3d == null or _dots.is_empty():
		return
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var excl: Array[RID] = [player.get_rid()]
	var p := origin
	var end := origin + _dir * preview_length
	var guard := 8
	while guard > 0:
		guard -= 1
		var q := PhysicsRayQueryParameters3D.create(p, origin + _dir * preview_length)
		q.exclude = excl
		var r := space.intersect_ray(q)
		if r.is_empty():
			break
		var hit: Vector3 = r.position
		var col = r.collider
		# refem: a linha para aqui (aviso visual; o preview nunca da dano)
		if col != null and col.is_in_group("hostage"):
			end = hit
			break
		if col != null and (col.is_in_group("enemy") or col.is_in_group("explosive")):
			if pierces_left > 0:
				pierces_left -= 1
				excl.append(r.rid)
				p = hit
				continue
		end = hit
		break

	var total := origin.distance_to(end)
	var k := 0
	var t := preview_spacing
	while t <= total and k < _dots.size():
		_dots[k].global_position = origin.lerp(end, t / total)
		_dots[k].visible = true
		k += 1
		t += preview_spacing
	for j in range(k, _dots.size()):
		_dots[j].visible = false
	var c := Color(1.0, 0.9, 0.3) if _snapped else Color.WHITE
	_dot_mat.albedo_color = Color(c.r, c.g, c.b, 0.85)


# Preview da mira de cursor no PC: mesma logica do arrasto, sem dedo.
# Le fire_aim_dir (direcao exata do tiro), nao o cursor cru.
func _preview_pc(delta: float) -> void:
	var manual := _is_manual()
	var origin: Vector3 = player.muzzle.global_position
	var dir2 := Vector2(player.fire_aim_dir.x, player.fire_aim_dir.y)
	if dir2.length() < 0.01:
		_hide_line()
		_update_preview_visibility(false)
		return
	dir2 = dir2.normalized()
	if manual:
		var w = player.current_weapon()
		dir2 = _snap(dir2, origin, w.aim_snap_deg, w.aim_range)
		_dir = Vector3(dir2.x, dir2.y, 0.0)
		_hide_dots()
		_simulate_line(origin, _dir)
	else:
		dir2 = _snap(dir2, origin, snap_angle_deg, snap_max_distance)
		_dir = Vector3(dir2.x, dir2.y, 0.0)
		_hide_line()
		_simulate(origin, int(player.current_weapon().pierces))
	var show_pc: bool = not player.special_active
	if manual:
		_update_line_style(delta)
	_update_preview_visibility(show_pc)
	_canvas.queue_redraw()


# Linha da sniper: mesmo raycast iterativo do hitscan do Player (atravessa inimigos e
# barris ate ao limite de pierces, para na primeira parede). Forte ate ao primeiro
# inimigo, fraca depois. O estilo (flash/esmaecido) e do _update_line_style.
func _simulate_line(origin: Vector3, dir: Vector3) -> void:
	if _root3d == null or _line_strong == null:
		return
	var w = player.current_weapon()
	var max_range: float = w.aim_range
	var pierces_left: int = int(w.pierces)
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var excl: Array[RID] = [player.get_rid()]
	# Mesmo corte do hitscan: a mira nunca ultrapassa o ecra.
	var far := AimMath.scope_end(get_tree(), origin, dir, max_range)
	var p := origin
	var end := far
	var first := Vector3.ZERO
	var guard := 8
	while guard > 0:
		guard -= 1
		var q := PhysicsRayQueryParameters3D.create(p, far)
		q.exclude = excl
		var r := space.intersect_ray(q)
		if r.is_empty():
			break
		var col = r.collider
		# refem: a linha para aqui (aviso visual; o preview nunca da dano)
		if col != null and col.is_in_group("hostage"):
			end = r.position
			break
		if col != null and (col.is_in_group("enemy") or col.is_in_group("explosive")):
			if first == Vector3.ZERO:
				first = r.position
			if pierces_left > 0:
				pierces_left -= 1
				excl.append(r.rid)
				p = (r.position as Vector3) + dir * 0.05
				continue
		end = r.position
		break
	_place_line(_line_strong, origin, first if first != Vector3.ZERO else end)
	if first != Vector3.ZERO and first.distance_to(end) > 0.05:
		_place_line(_line_weak, first, end)
	else:
		_line_weak.visible = false
	var c := Color(1.0, 0.9, 0.3) if _snapped else Color(1.0, 1.0, 1.0)
	_line_mat_strong.albedo_color = Color(c.r, c.g, c.b, 0.95)
	_line_mat_weak.albedo_color = Color(c.r, c.g, c.b, 0.35)


func _place_line(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 0.05:
		mi.visible = false
		return
	mi.visible = true
	mi.global_position = (a + b) * 0.5
	mi.global_rotation = Vector3(0.0, 0.0, atan2(b.y - a.y, b.x - a.x))
	mi.scale = Vector3(length, 1.0, 1.0)


func _hide_dots() -> void:
	for d in _dots:
		d.visible = false


func _hide_line() -> void:
	if _line_strong != null:
		_line_strong.visible = false
	if _line_weak != null:
		_line_weak.visible = false


# Estilo da linha da sniper (novo metodo de mostrar o tiro: a linha nunca some).
# Disparou agora = flash branco + tremor que estabiliza; em cooldown = esmaecida.
# Deteta o disparo pela subida do fire_timer (0 -> cooldown).
func _update_line_style(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	# "can_fire" e nao "ready": Node ja tem um sinal ready().
	var can_fire: bool = player.fire_timer <= 0.0
	if not can_fire and _was_ready:
		_line_flash = 0.0 # disparou agora: comeca o flash e o tremor
		_tremble = 0.0
	_was_ready = can_fire
	if _line_flash < FLASH_TIME:
		_line_flash = minf(_line_flash + delta, FLASH_TIME)
		_line_mat_strong.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		_line_mat_weak.albedo_color = Color(1.0, 1.0, 1.0, 0.7)
	elif not can_fire:
		var c := Color(1.0, 0.9, 0.3) if _snapped else Color(1.0, 1.0, 1.0)
		_line_mat_strong.albedo_color = Color(c.r, c.g, c.b, 0.25)
		var w := _line_mat_weak.albedo_color
		_line_mat_weak.albedo_color = Color(w.r, w.g, w.b, 0.1)
	_apply_tremble(delta)


# Tremor pos-disparo so na linha (visual): oscila perpendicular a mira e morre
# em TREMBLE_TIME. A mira e o tiro nao mexem (estaveis como na vida real).
func _apply_tremble(delta: float) -> void:
	if _tremble >= TREMBLE_TIME:
		return
	_tremble = minf(_tremble + delta, TREMBLE_TIME)
	if _line_strong == null:
		return
	var k: float = 1.0 - _tremble / TREMBLE_TIME
	var off: float = TREMBLE_AMP * sin(_tremble * 45.0) * k
	var perp := Vector2(-_dir.y, _dir.x)
	var shift := Vector3(perp.x, perp.y, 0.0) * off
	if _line_strong.visible:
		_line_strong.global_position += shift
	if _line_weak != null and _line_weak.visible:
		_line_weak.global_position += shift


# Linha curta com a direcao memorizada (so quando nao ha dedo a mirar; so arma normal).
func _show_memory() -> void:
	_hide_line()
	if _root3d == null or _dots.is_empty():
		return
	if player.has_fire_memory() and not player.special_active:
		var o: Vector3 = player.muzzle.global_position
		var dir: Vector3 = player.fire_aim_memory
		for k in _dots.size():
			if k < memory_dots:
				_dots[k].global_position = o + dir * (0.9 + 0.4 * k)
				_dots[k].visible = true
			else:
				_dots[k].visible = false
		_dot_mat.albedo_color = Color(1.0, 0.9, 0.3, 0.4)
		_root3d.visible = true
	else:
		_root3d.visible = false


func _update_preview_visibility(on: bool) -> void:
	if _root3d != null:
		_root3d.visible = on


# ---------- desenho do gesto (so enquanto mira) ----------

func _draw_pad() -> void:
	if _finger == -1 or not _armed:
		return
	var tip := _drag.limit_length(max_drag)
	# aro acende em fogo continuo (sniper no limite)
	var ring_col := Color(1.0, 0.85, 0.3, 0.85) if _limit_firing else Color(1, 1, 1, 0.2)
	_canvas.draw_arc(_origin, max_drag, 0.0, TAU, 64, ring_col, 4.0 if _limit_firing else 2.0)
	if _in_dead_zone:
		# perto do ponto de toque: volta a horizontal/memo (sem auto-mira)
		# X vermelho = soltar aqui CANCELA o tiro (todas as armas, como no botao do explosivo)
		var xc := Color(1.0, 0.3, 0.25, 0.9)
		_canvas.draw_arc(_origin, 18.0, 0.0, TAU, 32, Color(1.0, 0.3, 0.25, 0.5), 2.0)
		_canvas.draw_line(_origin + Vector2(-9, -9), _origin + Vector2(9, 9), xc, 4.0)
		_canvas.draw_line(_origin + Vector2(-9, 9), _origin + Vector2(9, -9), xc, 4.0)
	else:
		_canvas.draw_line(_origin, _origin + tip, Color(1, 1, 1, 0.55), 3.0)
		_canvas.draw_circle(_origin + tip, 12.0, Color(1, 0.95, 0.5, 0.55) if _snapped else Color(1, 1, 1, 0.45))
