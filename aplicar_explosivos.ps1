# aplicar_explosivos.ps1
# Sistema de explosivos arremessaveis orientado a dados (como o sistema de armas).
#  - ExplosiveData (Resource) + resources/explosives/granada.tres e dinamite.tres
#  - explosive_pickup (script + cena) para entregar um tipo ao player
#  - explosive_hud.gd (botao, mira por arrasto, chip de troca) substitui grenade_hud.gd
#  - player.gd: arsenal de explosivos (add_explosive, next_explosive, ...) no lugar do slot de granada
#  - grenade.gd: aceita `data` (ExplosiveData) e sobrepoe fuse/raio/dano/impacto/gravidade
# Requer: aplicar_mira_granada.ps1 ja aplicado. Compativel com aplicar_dano_proprio_granada.ps1
# (o friendly_fire passa a ser um campo do ExplosiveData).
# Uso (Godot FECHADO):
#   .\aplicar_explosivos.ps1
#   .\aplicar_explosivos.ps1 -AddTestPickup     # poe um pickup de dinamite no main.tscn
#   .\aplicar_explosivos.ps1 -ProjectPath "C:\caminho\bean-trigger" -Force

param(
	[string]$ProjectPath = (Get-Location).Path,
	[switch]$Force,
	[switch]$AddTestPickup
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)   # UTF-8 SEM BOM
$inv  = [System.Globalization.CultureInfo]::InvariantCulture
$ord  = [System.StringComparison]::Ordinal

function Read-Lf([string]$Path) {
	return ([System.IO.File]::ReadAllText($Path)) -replace "`r`n", "`n"
}
function Write-Lf([string]$Path, [string]$Text) {
	$dir = Split-Path $Path -Parent
	if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
	[System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $utf8)
}
function Apply-Patch([ref]$Text, [string]$Label, [string]$Old, [string]$New) {
	$idx = $Text.Value.IndexOf($Old, $ord)
	if ($idx -lt 0) { Write-Warning "WARNING: trecho nao encontrado ($Label)."; return $false }
	if ($Text.Value.IndexOf($Old, $idx + 1, $ord) -ge 0) { Write-Warning "WARNING: trecho repetido ($Label)."; return $false }
	$Text.Value = $Text.Value.Replace($Old, $New)
	Write-Host "  ok: $Label"
	return $true
}
# Troca tudo entre StartMarker (inclusive) e EndMarker (exclusivo).
function Replace-Region([ref]$Text, [string]$Label, [string]$StartMarker, [string]$EndMarker, [string]$New) {
	$a = $Text.Value.IndexOf($StartMarker, $ord)
	$b = $Text.Value.IndexOf($EndMarker, $ord)
	if ($a -lt 0 -or $b -lt 0 -or $b -le $a) { Write-Warning "WARNING: regiao nao encontrada ($Label)."; return $false }
	if ($Text.Value.IndexOf($StartMarker, $a + 1, $ord) -ge 0) { Write-Warning "WARNING: inicio repetido ($Label)."; return $false }
	$Text.Value = $Text.Value.Substring(0, $a) + $New + $Text.Value.Substring($b)
	Write-Host "  ok: $Label"
	return $true
}
function Get-NodePos([string]$Text, [string]$NodeName) {
	$m = [regex]::Match($Text, '(?m)^\[node name="' + [regex]::Escape($NodeName) + '"[^\n]*\]\n')
	if (-not $m.Success) { return $null }
	$start = $m.Index + $m.Length
	$next = $Text.IndexOf("`n[", $start - 1, $ord)
	if ($next -lt 0) { $next = $Text.Length }
	$body = $Text.Substring($start, $next - $start)
	$t = [regex]::Match($body, 'transform\s*=\s*Transform3D\(([^)]*)\)')
	if (-not $t.Success) { return @(0.0, 0.0, 0.0) }
	$nums = @()
	foreach ($s in $t.Groups[1].Value.Split(',')) { $nums += [double]::Parse($s.Trim(), $inv) }
	if ($nums.Count -lt 12) { return $null }
	return @($nums[9], $nums[10], $nums[11])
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

$playerPath  = Join-Path $ProjectPath 'scripts\player\player.gd'
$grenadePath = Join-Path $ProjectPath 'scripts\weapons\grenade.gd'
$oldHudPath  = Join-Path $ProjectPath 'scripts\ui\grenade_hud.gd'
$mainPath    = Join-Path $ProjectPath 'scenes\levels\main.tscn'
foreach ($p in @($playerPath, $grenadePath)) {
	if (-not (Test-Path $p)) { throw "Ficheiro nao encontrado: $p" }
}

$player = Read-Lf $playerPath
$gren   = Read-Lf $grenadePath
$playerDone = $player.Contains('explosive_arsenal')
$grenDone   = $gren.Contains('ExplosiveData')
if (-not $playerDone -and -not $player.Contains('grenade_aiming')) {
	throw 'player.gd sem a mira de granada. Rode primeiro aplicar_mira_granada.ps1.'
}

# ---------- backup (pasta ao lado do projeto) ----------
$parent = Split-Path $ProjectPath -Parent
$name   = Split-Path $ProjectPath -Leaf
$backup = Join-Path $parent ("{0}_backup_explosivos_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $playerPath (Join-Path $backup 'player.gd')
Copy-Item $grenadePath (Join-Path $backup 'grenade.gd')
if (Test-Path $oldHudPath) { Copy-Item $oldHudPath (Join-Path $backup 'grenade_hud.gd') }
if ($AddTestPickup -and (Test-Path $mainPath)) { Copy-Item $mainPath (Join-Path $backup 'main.tscn') }
Write-Host "Backup em: $backup"

# ---------- 1) ficheiros novos ----------
$newFiles = @{
	'scripts\explosives\explosive_data.gd'   = @'
class_name ExplosiveData
extends Resource
# Dados de um tipo de explosivo arremessavel (como WeaponData, mas para explosivos).
# Adicionar um explosivo novo = criar um .tres (resources/explosives/).

@export var display_name: String = "Granada"
@export var icon: Texture2D
# cor do botao na HUD e do pickup
@export var color: Color = Color(0.3, 0.6, 0.3)
# Cena do projetil. Vazia = scenes/weapons/grenade.tscn. O script da cena precisa de
# `data`, `source` e `thrower` (herde de grenade.gd).
@export var projectile_scene: PackedScene

@export_group("Quantidade")
@export var max_count: int = 3
# so vale para o explosivo padrao do player
@export var start_count: int = 3
# quantas unidades um pickup entrega
@export var pickup_amount: int = 1
@export var cooldown: float = 0.6

@export_group("Arremesso")
# lancamento automatico (toque rapido): horizontal e para cima
@export var throw_speed: float = 9.0
@export var throw_up: float = 6.0
# mira manual: velocidade minima e maxima conforme o arrasto
@export var min_aim_speed: float = 5.0
@export var max_aim_speed: float = 15.0
@export var gravity_scale: float = 1.0

@export_group("Explosao")
@export var fuse_time: float = 1.5
@export var blast_radius: float = 3.0
@export var blast_damage: int = 3
# explode ao tocar num alvo ou num barril, sem esperar o pavio
@export var impact_detonate: bool = true
# true: a explosao tambem fere o player (Explosion.NEUTRAL); false: poupa o player
@export var friendly_fire: bool = true
'@
	'scripts\explosives\explosive_pickup.gd' = @'
extends Area3D
# Pickup de explosivo: entrega um ExplosiveData ao player (como weapon_pickup.gd).
# So e consumido se o player aproveitar (nao esta cheio).

@export var explosive: ExplosiveData
# -1 = usa data.pickup_amount
@export var amount: int = -1

@onready var mesh: MeshInstance3D = $Mesh

var base_y: float = 0.0
var time: float = 0.0


func _ready() -> void:
	base_y = position.y
	if explosive != null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = explosive.color
		mesh.material_override = mat


func _process(delta: float) -> void:
	time += delta
	position.y = base_y + sin(time * 3.0) * 0.12
	mesh.rotation.y += delta * 2.0


func _physics_process(_delta: float) -> void:
	if explosive == null:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and body.add_explosive(explosive, amount):
			Fx.sfx(get_tree(), "pickup", -6.0)
			queue_free()
			return
'@
	'scripts\ui\explosive_hud.gd'            = @'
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
	disc.top_radius = data.blast_radius
	disc.bottom_radius = data.blast_radius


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


func _input(event: InputEvent) -> void:
	if player == null or not is_instance_valid(player) or data == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if types > 1 and event.position.distance_to(_chip_center()) <= chip_radius * 1.4:
				player.request_next_explosive()
				get_viewport().set_input_as_handled()
				return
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
	var speed := lerpf(data.min_aim_speed, data.max_aim_speed, power)
	_vel = Vector3(dir.x * speed, dir.y * speed, 0.0)
	_snapped = false
	var origin: Vector3 = player.get_explosive_origin()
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
	var g := Vector3(0.0, -_gravity * data.gravity_scale, 0.0)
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
	var has_ammo := count > 0
	var a := 1.0 if has_ammo else 0.35
	var base := Color(data.color.r, data.color.g, data.color.b, 0.85 * a)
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
	var title := "X" if _cancel else data.display_name.to_upper()
	var size := 26 if _cancel else (13 if title.length() <= 8 else 10)
	_label(font, title, c + Vector2(-button_radius, -2.0), w, size, a)
	if not _cancel:
		_label(font, "x%d" % count, c + Vector2(-button_radius, 16.0), w, 15, a)
	if types > 1:
		var cc := _chip_center()
		_canvas.draw_circle(cc, chip_radius, Color(0.1, 0.1, 0.12, 0.85))
		_canvas.draw_arc(cc, chip_radius, 0.0, TAU, 32, Color(1, 1, 1, 0.6), 2.0)
		_label(font, "<>", cc + Vector2(-chip_radius, 4.0), chip_radius * 2.0, 12, 1.0)


func _label(font: Font, text: String, pos: Vector2, width: float, size: int, a: float) -> void:
	_canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, 4, Color(0, 0, 0, a))
	_canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color(1, 1, 1, a))
'@
	'scenes\pickups\explosive_pickup.tscn'   = @'
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/explosives/explosive_pickup.gd" id="1_s"]
[ext_resource type="Resource" path="res://resources/explosives/dinamite.tres" id="2_d"]

[sub_resource type="SphereShape3D" id="Shape_1"]
radius = 0.7

[sub_resource type="CylinderMesh" id="Mesh_1"]
top_radius = 0.18
bottom_radius = 0.18
height = 0.6

[node name="ExplosivePickup" type="Area3D"]
script = ExtResource("1_s")
explosive = ExtResource("2_d")

[node name="Shape" type="CollisionShape3D" parent="."]
shape = SubResource("Shape_1")

[node name="Mesh" type="MeshInstance3D" parent="."]
mesh = SubResource("Mesh_1")
'@
	'resources\explosives\granada.tres'      = @'
[gd_resource type="Resource" script_class="ExplosiveData" load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/explosives/explosive_data.gd" id="1_data"]

[resource]
script = ExtResource("1_data")
display_name = "Granada"
color = Color(0.3, 0.6, 0.3, 1)
max_count = 3
start_count = 3
pickup_amount = 2
cooldown = 0.6
throw_speed = 9.0
throw_up = 6.0
min_aim_speed = 5.0
max_aim_speed = 15.0
fuse_time = 1.5
blast_radius = 3.0
blast_damage = 3
impact_detonate = true
friendly_fire = true
'@
	'resources\explosives\dinamite.tres'     = @'
[gd_resource type="Resource" script_class="ExplosiveData" load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/explosives/explosive_data.gd" id="1_data"]

[resource]
script = ExtResource("1_data")
display_name = "Dinamite"
color = Color(0.9, 0.5, 0.1, 1)
max_count = 2
start_count = 0
pickup_amount = 1
cooldown = 1.0
throw_speed = 7.0
throw_up = 4.5
min_aim_speed = 4.0
max_aim_speed = 12.0
fuse_time = 2.5
blast_radius = 4.5
blast_damage = 5
impact_detonate = false
friendly_fire = true
'@
}
foreach ($rel in $newFiles.Keys) {
	$full = Join-Path $ProjectPath $rel
	Write-Lf $full ($newFiles[$rel].TrimEnd("`n") + "`n")
	Write-Host "criado: $rel"
}

# ---------- 2) patches (tudo ou nada, player.gd + grenade.gd) ----------
$ok = $true

if ($playerDone) {
	Write-Host 'player.gd: ja tem o arsenal de explosivos, ignorado.'
} else {
	Write-Host 'player.gd:'
	$old = @'
# Granadas: item especial separado do arsenal (nao usa o circulo da arma).
signal grenades_changed(count: int, max_count: int)
'@
	$ok = (Apply-Patch ([ref]$player) 'sinal explosives_changed' $old @'
# Explosivos arremessaveis: slot separado do arsenal de armas (nao usa o circulo da arma).
signal explosives_changed(data: ExplosiveData, count: int, max_count: int, types: int)
'@) -and $ok

	$expNew = @'
@export_group("Explosivos")
# Se ficar vazio, carrega res://resources/explosives/granada.tres.
@export var default_explosive: ExplosiveData
# So para testes: explosivos que o player ja comeca a ter, com a quantidade maxima.
@export var starting_extra_explosives: Array[ExplosiveData] = []
# escala de tempo enquanto o jogador mira um arremesso (bullet time leve)
@export var explosive_aim_time_scale: float = 0.3
'@ + "`n`n"
	$ok = (Replace-Region ([ref]$player) 'exports (grupo Explosivos)' '@export_group("Granadas")' '@export_group("Armas")' $expNew) -and $ok

	$pat = 'var grenade_requested: bool = false\nvar grenade_count: int = 0\nvar grenade_cd: float = 0\.0\n(?:var grenade_aiming: bool = false\nvar grenade_manual_pending: bool = false\nvar grenade_manual_velocity: Vector3 = Vector3\.ZERO\n)?'
	$m = [regex]::Match($player, $pat)
	if ($m.Success) {
		$player = $player.Remove($m.Index, $m.Length).Insert($m.Index, @'
var throw_requested: bool = false
var next_explosive_requested: bool = false
var throw_cd: float = 0.0
var explosive_aiming: bool = false
var throw_manual_pending: bool = false
var throw_manual_velocity: Vector3 = Vector3.ZERO

# Arsenal de explosivos: o indice 0 e sempre o explosivo padrao (nunca sai do arsenal).
var explosive_arsenal: Array[ExplosiveData] = []
var explosive_counts: Dictionary = {}
var explosive_index: int = 0
'@ + "`n")
		Write-Host '  ok: variaveis de estado'
	} else {
		Write-Warning 'WARNING: variaveis de granada nao encontradas.'
		$ok = $false
	}

	$old = @'
	grenade_count = mini(start_grenades, max_grenades)
	if grenade_scene == null:
		grenade_scene = load("res://scenes/weapons/grenade.tscn")
	add_child(preload("res://scripts/ui/grenade_hud.gd").new())
'@
	$ok = (Apply-Patch ([ref]$player) 'inicializacao no _ready' $old @'
	if default_explosive == null:
		default_explosive = load("res://resources/explosives/granada.tres")
	explosive_arsenal.append(default_explosive)
	explosive_counts[default_explosive] = mini(default_explosive.start_count, default_explosive.max_count)
	for extra in starting_extra_explosives:
		add_explosive(extra, extra.max_count)
	explosive_index = 0
	add_child(preload("res://scripts/ui/explosive_hud.gd").new())
'@) -and $ok

	$old = @'
	if not InputMap.has_action("next_weapon"):
'@
	$ok = (Apply-Patch ([ref]$player) 'acao next_explosive (tecla X)' $old @'
	if not InputMap.has_action("next_explosive"):
		InputMap.add_action("next_explosive")
		var key_x := InputEventKey.new()
		key_x.physical_keycode = KEY_X
		InputMap.action_add_event("next_explosive", key_x)
	if not InputMap.has_action("next_weapon"):
'@) -and $ok

	$old = @'
	if grenade_aiming and not special_active and not is_dead:
		target_scale = grenade_aim_time_scale
'@
	$ok = (Apply-Patch ([ref]$player) 'bullet time leve ao mirar' $old @'
	if explosive_aiming and not special_active and not is_dead:
		target_scale = explosive_aim_time_scale
'@) -and $ok

	$old = @'
	_handle_grenade(delta)
'@
	$ok = (Apply-Patch ([ref]$player) 'chamada _handle_explosives' $old @'
	_handle_explosives(delta)
'@) -and $ok

	$regionNew = @'
# ---------- Explosivos (sistema orientado a dados, como as armas) ----------

func current_explosive() -> ExplosiveData:
	if explosive_arsenal.is_empty():
		return null
	return explosive_arsenal[explosive_index]


func explosive_count(data: ExplosiveData) -> int:
	return int(explosive_counts.get(data, 0))


# Origem do arremesso (usada tambem pelo preview da trajetoria).
func get_explosive_origin() -> Vector3:
	return muzzle.global_position + Vector3(0.0, 0.3, 0.0)


func _handle_explosives(delta: float) -> void:
	throw_cd -= delta
	if next_explosive_requested or Input.is_action_just_pressed("next_explosive"):
		next_explosive()
	next_explosive_requested = false
	var wants: bool = throw_requested or Input.is_action_just_pressed("grenade")
	throw_requested = false
	var data := current_explosive()
	if wants and data != null and explosive_count(data) > 0 and throw_cd <= 0.0:
		throw_cd = data.cooldown
		throw_explosive(data)
	throw_manual_pending = false


func throw_explosive(data: ExplosiveData) -> void:
	var scene: PackedScene = data.projectile_scene
	if scene == null:
		scene = load("res://scenes/weapons/grenade.tscn")
	var g = scene.instantiate()
	# Configurar ANTES do add_child: o _ready do projetil le estes valores.
	g.data = data
	g.source = Explosion.NEUTRAL if data.friendly_fire else Explosion.PLAYER
	g.thrower = self
	get_parent().add_child(g)
	g.global_position = get_explosive_origin()
	if throw_manual_pending:
		# mira manual: velocidade escolhida no botao; vira o personagem para esse lado
		g.linear_velocity = Vector3(throw_manual_velocity.x, throw_manual_velocity.y, 0.0)
		if throw_manual_velocity.x != 0.0:
			facing_right = throw_manual_velocity.x > 0.0
			model.rotation.y = PI / 2 if facing_right else -PI / 2
	else:
		var dir: float = 1.0 if facing_right else -1.0
		g.linear_velocity = Vector3(dir * data.throw_speed + velocity.x * 0.5, data.throw_up, 0.0)
	explosive_counts[data] = explosive_count(data) - 1
	if explosive_count(data) <= 0 and data != default_explosive:
		_remove_explosive(data)
	_emit_explosive()


# Arremesso com a velocidade escolhida pelo jogador (respeita cooldown e quantidade).
func throw_explosive_with_velocity(vel: Vector3) -> void:
	throw_manual_velocity = vel
	throw_manual_pending = true
	throw_requested = true


# Chamado pelo botao quando comeca/termina a mira manual.
func set_explosive_aiming(on: bool) -> void:
	explosive_aiming = on


func request_throw() -> void:
	throw_requested = true


func request_grenade() -> void:
	# compatibilidade com codigo antigo
	request_throw()


func request_next_explosive() -> void:
	next_explosive_requested = true


func next_explosive() -> void:
	if explosive_arsenal.size() <= 1:
		return
	explosive_index = (explosive_index + 1) % explosive_arsenal.size()
	_emit_explosive()


func add_explosive(data: ExplosiveData, amount: int = -1) -> bool:
	# Chamado pelos pickups. Devolve false se ja esta cheio (o item nao e gasto).
	if is_dead or data == null:
		return false
	var add: int = data.pickup_amount if amount < 0 else amount
	var have: int = explosive_count(data)
	if have >= data.max_count:
		return false
	if not explosive_arsenal.has(data):
		explosive_arsenal.append(data)
		explosive_index = explosive_arsenal.size() - 1 # tipo novo: equipa
	explosive_counts[data] = mini(have + add, data.max_count)
	_emit_explosive()
	return true


func add_grenades(amount: int) -> bool:
	# compatibilidade com pickup.gd (kind GRENADE): entrega o explosivo padrao
	return add_explosive(default_explosive, amount)


func _remove_explosive(data: ExplosiveData) -> void:
	explosive_arsenal.erase(data)
	explosive_counts.erase(data)
	explosive_index = 0


func _emit_explosive() -> void:
	var data := current_explosive()
	if data == null:
		return
	explosives_changed.emit(data, explosive_count(data), data.max_count, explosive_arsenal.size())
'@ + "`n`n`n"
	$ok = (Replace-Region ([ref]$player) 'funcoes de explosivos' 'func _handle_grenade(delta: float) -> void:' 'func request_next_weapon() -> void:' $regionNew) -and $ok
}

if ($grenDone) {
	Write-Host 'grenade.gd: ja aceita ExplosiveData, ignorado.'
} else {
	Write-Host 'grenade.gd:'
	$ok = (Apply-Patch ([ref]$gren) 'campo data' 'var detonated: bool = false' @'
var detonated: bool = false
# opcional: tipo de explosivo (ExplosiveData). Se definido, sobrepoe os exports acima.
var data: ExplosiveData = null
'@) -and $ok
	$gReady = @'
func _ready() -> void:
	if data != null:
		fuse_time = data.fuse_time
		blast_radius = data.blast_radius
		blast_damage = data.blast_damage
		impact_detonate = data.impact_detonate
		gravity_scale = data.gravity_scale
'@ + "`n"
	$ok = (Apply-Patch ([ref]$gren) 'aplicar data no _ready' "func _ready() -> void:`n" $gReady) -and $ok
	if (-not $gren.Contains('from_player')) {
		$oldFp = @'
	var hit_enemy: bool = source == Explosion.PLAYER and body.is_in_group("enemy")
'@
		$ok = (Apply-Patch ([ref]$gren) 'impacto em inimigos (friendly_fire)' $oldFp @'
	# granada do player pode ter source NEUTRAL (friendly_fire): ainda conta como do player
	var from_player: bool = source == Explosion.PLAYER or (is_instance_valid(thrower) and thrower.is_in_group("player"))
	var hit_enemy: bool = from_player and body.is_in_group("enemy")
'@) -and $ok
	}
}

if (-not $ok) {
	Write-Warning 'Algum patch falhou: player.gd e grenade.gd NAO foram alterados. Os ficheiros novos ja foram criados (inofensivos).'
	return
}
if (-not $playerDone) { Write-Lf $playerPath $player; Write-Host 'player.gd: atualizado.' }
if (-not $grenDone)   { Write-Lf $grenadePath $gren;  Write-Host 'grenade.gd: atualizado.' }

# o HUD antigo ja nao e usado: move para o backup (nao fica no projeto)
if (Test-Path $oldHudPath) {
	Remove-Item $oldHudPath
	$oldUid = $oldHudPath + '.uid'
	if (Test-Path $oldUid) { Remove-Item $oldUid }
	Write-Host 'grenade_hud.gd antigo removido (esta no backup).'
}

# registo de classes (ExplosiveData e nova)
$cache = Join-Path $ProjectPath '.godot\global_script_class_cache.cfg'
if (Test-Path $cache) { Remove-Item $cache; Write-Host 'cache de classes limpo (o Godot refaz ao abrir).' }

# ---------- 3) pickup de teste (opcional) ----------
if ($AddTestPickup) {
	$res = 'res://scenes/pickups/explosive_pickup.tscn'
	$main = Read-Lf $mainPath
	if ($main.Contains($res)) {
		Write-Host 'main.tscn: ja tem um explosive_pickup, ignorado.'
	} else {
		$pp = Get-NodePos $main 'Player'
		if ($pp) { $px = $pp[0] + 2.5; $py = $pp[1]; $pz = $pp[2] }
		else { Write-Warning 'WARNING: Player nao encontrado; usando (2, 0.5, 0).'; $px = 2.0; $py = 0.5; $pz = 0.0 }
		$pos = '{0}, {1}, {2}' -f $px.ToString('0.###', $inv), $py.ToString('0.###', $inv), $pz.ToString('0.###', $inv)
		$id = '9_explpickup'
		$extLine = "[ext_resource type=`"PackedScene`" path=`"$res`" id=`"$id`"]`n"
		$exts = [regex]::Matches($main, '(?m)^\[ext_resource[^\n]*\n')
		if ($exts.Count -gt 0) {
			$last = $exts[$exts.Count - 1]
			$main = $main.Insert($last.Index + $last.Length, $extLine)
		} else {
			$h = [regex]::Match($main, '(?m)^\[gd_scene[^\n]*\n')
			if (-not $h.Success) { throw 'Cabecalho [gd_scene] nao encontrado.' }
			$main = $main.Insert($h.Index + $h.Length, "`n" + $extLine)
		}
		$ls = [regex]::Match($main, 'load_steps=(\d+)')
		if ($ls.Success) {
			$n = [int]$ls.Groups[1].Value + 1
			$main = $main.Remove($ls.Index, $ls.Length).Insert($ls.Index, "load_steps=$n")
		}
		$block = "[node name=`"DynamitePickup`" parent=`".`" instance=ExtResource(`"$id`")]`ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, $pos)`n"
		$tail = [regex]::Match($main, '(?m)^\[(connection|editable)')
		if ($tail.Success) { $main = $main.Insert($tail.Index, $block + "`n") }
		else { $main = $main.TrimEnd("`n") + "`n`n" + $block }
		Write-Lf $mainPath $main
		Write-Host 'main.tscn: pickup de dinamite adicionado ao lado do player.'
	}
}

Write-Host ''
Write-Host 'Pronto. Abra o Godot e teste:'
Write-Host '  - G ou toque rapido no botao: lancamento automatico do explosivo atual'
Write-Host '  - segurar e arrastar o botao: mira manual (voltar ao centro cancela)'
Write-Host '  - X ou chip "<>": troca de tipo (aparece com 2+ tipos)'
Write-Host 'Novo explosivo = duplicar resources/explosives/granada.tres e ajustar os campos.'
