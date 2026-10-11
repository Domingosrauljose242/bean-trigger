# aplicar_mira_granada.ps1
# Mira manual da granada por arrasto (toque rapido = automatico).
# - Substitui scripts/ui/grenade_hud.gd
# - Altera scripts/player/player.gd (6 patches exatos, idempotentes)
# Uso (na pasta do projeto, com o Godot FECHADO):
#   .\aplicar_mira_granada.ps1
#   .\aplicar_mira_granada.ps1 -ProjectPath "C:\caminho\bean-trigger"
#   .\aplicar_mira_granada.ps1 -Force      # ignora a verificacao do Godot aberto
# Backup: pasta ao lado do projeto (nao dentro, para o Godot nao importar copias).

param(
	[string]$ProjectPath = (Get-Location).Path,
	[switch]$Force
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)   # UTF-8 SEM BOM

function Read-Lf([string]$Path) {
	return ([System.IO.File]::ReadAllText($Path)) -replace "`r`n", "`n"
}
function Write-Lf([string]$Path, [string]$Text) {
	[System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $utf8)
}

# Aplica um patch exato: so se o trecho existir UMA vez. Devolve $true se aplicou.
function Apply-Patch([ref]$Text, [string]$Label, [string]$Old, [string]$New) {
	$ord = [System.StringComparison]::Ordinal
	$idx = $Text.Value.IndexOf($Old, $ord)
	if ($idx -lt 0) {
		Write-Warning "WARNING: trecho nao encontrado ($Label)."
		return $false
	}
	if ($Text.Value.IndexOf($Old, $idx + 1, $ord) -ge 0) {
		Write-Warning "WARNING: trecho aparece mais de uma vez ($Label)."
		return $false
	}
	$Text.Value = $Text.Value.Replace($Old, $New)
	Write-Host "  ok: $Label"
	return $true
}

# ---------- verificacoes ----------
$ProjectPath = (Resolve-Path $ProjectPath).Path
if (-not (Test-Path (Join-Path $ProjectPath 'project.godot'))) {
	throw "project.godot nao encontrado em $ProjectPath (use -ProjectPath)."
}
if (-not $Force) {
	$running = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'Godot*' }
	if ($running) { throw "O Godot esta aberto. Feche-o ou use -Force." }
}

$playerPath = Join-Path $ProjectPath 'scripts\player\player.gd'
$hudPath    = Join-Path $ProjectPath 'scripts\ui\grenade_hud.gd'
foreach ($p in @($playerPath, $hudPath)) {
	if (-not (Test-Path $p)) { throw "Ficheiro nao encontrado: $p" }
}

# ---------- backup ----------
$parent = Split-Path $ProjectPath -Parent
$name   = Split-Path $ProjectPath -Leaf
$backup = Join-Path $parent ("{0}_backup_mira_granada_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $playerPath (Join-Path $backup 'player.gd')
Copy-Item $hudPath (Join-Path $backup 'grenade_hud.gd')
Write-Host "Backup em: $backup"

# ---------- 1) grenade_hud.gd (substituicao completa) ----------
$hudNew = @'
extends CanvasLayer
# Botao de granada com mira por arrasto.
# - Toque rapido (soltar sem arrastar): lancamento automatico (request_grenade do player).
# - Segurar e arrastar: mira manual com bullet time leve, trajetoria tracejada e
#   circulo de impacto com o raio da explosao. Soltar lanca.
# - Arrastar para fora e voltar ao centro do botao: cancela (nao gasta granada).
# Substitui scripts/ui/grenade_hud.gd. Continua a ser criado por codigo pelo Player.

@export var anchor := Vector2(0.745, 0.62) # posicao relativa ao ecra (ajustar ao layout)
@export var button_radius := 46.0
@export var hit_scale := 1.3 # area de toque maior que o desenho
@export var arm_distance := 28.0 # a partir daqui conta como mira manual
@export var dead_zone := 18.0 # dentro disto, depois de armado, e cancelar
@export var max_drag := 130.0 # arrasto que da forca maxima
@export var min_speed := 5.0
@export var max_speed := 15.0
@export var grenade_gravity_scale := 1.0
@export var snap_angle_deg := 14.0 # magnetismo: tolerancia de angulo
@export var snap_max_distance := 20.0
@export var preview_steps := 40
@export var preview_dt := 0.05
@export var preview_dots := 22

var player # untyped de proposito (evita erros se o nome mudar)
var count := 0
var max_count := 3

var _finger := -1
var _armed := false
var _cancel := false
var _drag := Vector2.ZERO
var _vel := Vector3.ZERO
var _snapped := false
var _gravity := 9.8
var _blast_radius := 3.0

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
		if player.has_signal("grenades_changed"):
			player.grenades_changed.connect(_on_grenades_changed)
		count = int(player.get("grenade_count"))
		var m = player.get("max_grenades")
		if m != null:
			max_count = int(m)
		_read_blast_radius()
	_build_preview.call_deferred()
	_canvas.queue_redraw()


func _read_blast_radius() -> void:
	var scn = player.get("grenade_scene")
	if scn == null:
		return
	var tmp = scn.instantiate()
	var r = tmp.get("blast_radius")
	if r != null:
		_blast_radius = float(r)
	tmp.free()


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
		var d := MeshInstance3D.new()
		d.mesh = sphere
		d.material_override = _dot_mat
		_root3d.add_child(d)
		_dots.append(d)

	_marker_mat = StandardMaterial3D.new()
	_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_marker_mat.albedo_color = Color(1, 1, 1, 0.2)
	var disc := CylinderMesh.new()
	disc.top_radius = _blast_radius
	disc.bottom_radius = _blast_radius
	disc.height = 0.02
	disc.radial_segments = 32
	_marker = MeshInstance3D.new()
	_marker.mesh = disc
	_marker.material_override = _marker_mat
	_marker.rotation.x = PI / 2.0 # disco de frente para a camara lateral
	_root3d.add_child(_marker)


func _exit_tree() -> void:
	if _armed:
		_set_aiming(false)
	if _root3d != null and is_instance_valid(_root3d):
		_root3d.queue_free()


func _on_grenades_changed(c: int, m: int) -> void:
	count = c
	max_count = m
	_canvas.queue_redraw()


# ---------- entrada ----------

func _center() -> Vector2:
	return get_viewport().get_visible_rect().size * anchor


func _in_button(pos: Vector2) -> bool:
	return pos.distance_to(_center()) <= button_radius * hit_scale


func _input(event: InputEvent) -> void:
	if player == null or not is_instance_valid(player):
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _finger == -1 and count > 0 and _in_button(event.position):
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
			if player.has_method("throw_grenade_with_velocity"):
				player.throw_grenade_with_velocity(_vel)
			else:
				player.request_grenade()
	else:
		player.request_grenade() # toque rapido = automatico
	_update_preview_visibility()
	_canvas.queue_redraw()


func _set_aiming(on: bool) -> void:
	if player != null and is_instance_valid(player) and player.has_method("set_grenade_aiming"):
		player.set_grenade_aiming(on)


# ---------- calculo do arremesso ----------

func _origin() -> Vector3:
	if player.has_method("get_grenade_origin"):
		return player.get_grenade_origin()
	return player.global_position + Vector3(0.0, 1.2, 0.0)


# Centro do alvo: CollisionShape3D filho, senao 1 m acima da origem.
func _aim_point(body: Node3D) -> Vector3:
	for c in body.get_children():
		if c is CollisionShape3D:
			return c.global_position
	return body.global_position + Vector3(0.0, 1.0, 0.0)


func _compute_throw(dist: float) -> void:
	var dir := Vector2(_drag.x, -_drag.y).normalized()
	var power := clampf((dist - dead_zone) / (max_drag - dead_zone), 0.0, 1.0)
	var speed := lerpf(min_speed, max_speed, power)
	_vel = Vector3(dir.x * speed, dir.y * speed, 0.0)
	_snapped = false
	var origin := _origin()
	_try_snap(origin, speed)
	_simulate(origin)


# Magnetismo: se um inimigo/barril estiver perto da direcao, ajusta o angulo para
# a trajetoria (mesma velocidade) passar pelo centro dele.
func _try_snap(origin: Vector3, speed: float) -> void:
	var cur_angle := atan2(_vel.y, _vel.x)
	var best_diff := deg_to_rad(snap_angle_deg)
	var best_vel := Vector3.ZERO
	var g := _gravity * grenade_gravity_scale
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
	var g := Vector3(0.0, -_gravity * grenade_gravity_scale, 0.0)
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
	var c := _center()
	var has_ammo := count > 0
	var a := 1.0 if has_ammo else 0.35
	var base := Color(0.28, 0.6, 0.28, 0.85 * a)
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
	var font := ThemeDB.fallback_font
	var w := button_radius * 2.0
	var top := "X" if _cancel else "GRANADA"
	var top_size := 26 if _cancel else 13
	_label(font, top, c + Vector2(-button_radius, -2.0), w, top_size, a)
	if not _cancel:
		_label(font, "x%d" % count, c + Vector2(-button_radius, 16.0), w, 15, a)


func _label(font: Font, text: String, pos: Vector2, width: float, size: int, a: float) -> void:
	_canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, 4, Color(0, 0, 0, a))
	_canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color(1, 1, 1, a))
'@

$hudOld = Read-Lf $hudPath
if ($hudOld.Contains('mira por arrasto')) {
	Write-Host 'grenade_hud.gd: ja e a versao nova, ignorado.'
} else {
	Write-Lf $hudPath ($hudNew.TrimEnd("`n") + "`n")
	Write-Host 'grenade_hud.gd: substituido.'
}

# ---------- 2) player.gd (patches exatos) ----------
$player = Read-Lf $playerPath
if ($player.Contains('grenade_aiming')) {
	Write-Host 'player.gd: ja tem a mira de granada, ignorado.'
} else {
	$ok = $true

	$old = @'
@export var grenade_throw_up: float = 6.0
'@
	$new = @'
@export var grenade_throw_up: float = 6.0
# mira manual (grenade_hud.gd): escala de tempo enquanto o jogador mira
@export var grenade_aim_time_scale: float = 0.3
'@
	$ok = (Apply-Patch ([ref]$player) 'exports da granada' $old $new) -and $ok

	$old = @'
var grenade_cd: float = 0.0
'@
	$new = @'
var grenade_cd: float = 0.0
var grenade_aiming: bool = false
var grenade_manual_pending: bool = false
var grenade_manual_velocity: Vector3 = Vector3.ZERO
'@
	$ok = (Apply-Patch ([ref]$player) 'variaveis da mira' $old $new) -and $ok

	$old = @'
	var target_scale: float = bullet_time_scale if special_active else 1.0
'@
	$new = @'
	var target_scale: float = bullet_time_scale if special_active else 1.0
	if grenade_aiming and not special_active and not is_dead:
		target_scale = grenade_aim_time_scale
'@
	$ok = (Apply-Patch ([ref]$player) 'bullet time leve ao mirar' $old $new) -and $ok

	$old = @'
		throw_grenade()
'@
	$new = @'
		throw_grenade()
	grenade_manual_pending = false
'@
	$ok = (Apply-Patch ([ref]$player) 'limpar pedido manual' $old $new) -and $ok

	$old = @'
	var dir: float = 1.0 if facing_right else -1.0
	g.linear_velocity = Vector3(dir * grenade_throw_speed + velocity.x * 0.5, grenade_throw_up, 0.0)
'@
	$new = @'
	if grenade_manual_pending:
		# mira manual: velocidade escolhida no botao; vira o personagem para esse lado
		g.linear_velocity = Vector3(grenade_manual_velocity.x, grenade_manual_velocity.y, 0.0)
		if grenade_manual_velocity.x != 0.0:
			facing_right = grenade_manual_velocity.x > 0.0
			model.rotation.y = PI / 2 if facing_right else -PI / 2
	else:
		var dir: float = 1.0 if facing_right else -1.0
		g.linear_velocity = Vector3(dir * grenade_throw_speed + velocity.x * 0.5, grenade_throw_up, 0.0)
'@
	$ok = (Apply-Patch ([ref]$player) 'arremesso manual' $old $new) -and $ok

	$old = @'
func request_grenade() -> void:
	grenade_requested = true
'@
	$new = @'
func request_grenade() -> void:
	grenade_requested = true


# Origem do arremesso (usada tambem pelo preview da trajetoria).
func get_grenade_origin() -> Vector3:
	return muzzle.global_position + Vector3(0.0, 0.3, 0.0)


# Chamado pelo botao quando comeca/termina a mira manual.
func set_grenade_aiming(on: bool) -> void:
	grenade_aiming = on


# Arremesso com a velocidade escolhida pelo jogador (respeita cooldown e municao).
func throw_grenade_with_velocity(vel: Vector3) -> void:
	grenade_manual_velocity = vel
	grenade_manual_pending = true
	grenade_requested = true
'@
	$ok = (Apply-Patch ([ref]$player) 'funcoes da mira' $old $new) -and $ok

	if ($ok) {
		Write-Lf $playerPath $player
		Write-Host 'player.gd: atualizado.'
	} else {
		Write-Warning 'player.gd NAO foi alterado (algum patch falhou). Nada foi gravado nesse ficheiro.'
	}
}

Write-Host ''
Write-Host 'Pronto. Abra o Godot e teste:'
Write-Host '  - toque rapido no botao GRANADA = lancamento automatico'
Write-Host '  - segurar e arrastar = mira (bullet time leve); voltar ao centro cancela'
Write-Host 'Se o botao colidir com outro, ajuste "anchor" em scripts/ui/grenade_hud.gd.'
