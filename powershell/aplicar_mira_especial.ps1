# aplicar_mira_especial.ps1  (pacote 11)
# Mira manual do ESPECIAL (bullet time + ricochete) por arrasto, com preview dos ressaltos.
# - cria scripts/ui/special_aim_hud.gd
# - altera scripts/player/player.gd (8 patches exatos, tudo ou nada)
# - atualiza o PROJECT_OVERVIEW.md (opcional, nao bloqueia)
# Exige o pacote 10 (explosive_hud.gd). Fechar o Godot antes (ou usar -Force).
param(
	[string]$ProjectPath = (Get-Location).Path,
	[switch]$Force
)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Read-Lf([string]$path) {
	return ([System.IO.File]::ReadAllText($path)).Replace("`r`n", "`n")
}
function Write-Lf([string]$path, [string]$text) {
	[System.IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8)
}
function Lf([string]$s) { return $s.Replace("`r`n", "`n") }

if (-not $Force) {
	$g = Get-Process | Where-Object { $_.ProcessName -like 'Godot*' }
	if ($g) { Write-Error 'Feche o Godot antes de aplicar (ou use -Force).'; exit 1 }
}

$playerPath = Join-Path $ProjectPath 'scripts/player/player.gd'
$hudSrcPath = Join-Path $ProjectPath 'scripts/ui/explosive_hud.gd'
$hudPath    = Join-Path $ProjectPath 'scripts/ui/special_aim_hud.gd'
foreach ($f in @($playerPath, $hudSrcPath)) {
	if (-not (Test-Path $f)) { Write-Error "Ficheiro nao encontrado: $f (este pacote exige o pacote 10)"; exit 1 }
}

$specialHud = Lf (@'
extends CanvasLayer
# Mira manual do ESPECIAL (bullet time + ricochete) por arrasto.
# - Segurar o botao ESPECIAL: bullet time (como antes). Sem arrastar, o tiro usa a auto-mira.
# - Segurar e arrastar: mira manual. A direcao do arrasto e a direcao do tiro (nao e fisga).
#   Preview tracejado com os ressaltos e os inimigos atravessados; magnetismo em inimigos e barris.
# - Arrastar para fora e voltar ao ponto de toque (zona morta): cancela, nao gasta a barra.
# - Soltar dispara (o Player faz o disparo; aqui so se define a direcao).
# Criado por codigo pelo Player. Nao usa o botao: reivindica o dedo que acabou de apertar o
# ESPECIAL (player.touch_special_held), por isso nao depende da posicao do botao.

@export var arm_distance := 24.0
@export var dead_zone := 16.0
@export var max_drag := 120.0
@export var snap_angle_deg := 10.0
@export var snap_max_distance := 20.0
@export var preview_length := 30.0
@export var preview_spacing := 0.5
@export var preview_dots := 60
@export var claim_frames := 6

var player # untyped de proposito

var _finger := -1
var _origin := Vector2.ZERO
var _armed := false
var _cancel := false
var _drag := Vector2.ZERO
var _dir := Vector3.RIGHT
var _snapped := false

# toque que acabou de comecar e ainda pode ser o do botao ESPECIAL
var _pending := -1
var _pending_pos := Vector2.ZERO
var _pending_frames := 0

var _canvas: Control
var _root3d: Node3D
var _dots: Array[MeshInstance3D] = []
var _dot_mat: StandardMaterial3D


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	# corre antes do Player: ele le special_aim_holding no _process dele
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


func _exit_tree() -> void:
	_stop_holding()
	if _root3d != null and is_instance_valid(_root3d):
		_root3d.queue_free()


# ---------- entrada ----------

# Nao marca o evento como tratado: o botao ESPECIAL do touch_controls continua a funcionar.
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
	if not _armed and dist >= arm_distance:
		_armed = true
	if _armed:
		_cancel = dist < dead_zone


func _release() -> void:
	# O Player dispara (ou cancela) no proximo frame, ao ver o especial solto.
	_stop_holding()
	_finger = -1
	_armed = false
	_cancel = false
	_update_preview_visibility(false)
	_canvas.queue_redraw()


func _stop_holding() -> void:
	if player != null and is_instance_valid(player):
		player.special_aim_holding = false


# ---------- por frame ----------

func _process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return

	# O toque que acabou de apertar o ESPECIAL: o touch_controls pode levar alguns frames
	# a marcar touch_special_held, por isso espera um pouco antes de desistir.
	if _pending != -1 and _finger == -1:
		if player.touch_special_held:
			_finger = _pending
			_origin = _pending_pos
			_armed = false
			_cancel = false
			_drag = Vector2.ZERO
			player.clear_special_aim(false)
			_pending = -1
		else:
			_pending_frames += 1
			if _pending_frames > claim_frames:
				_pending = -1

	if _finger == -1:
		return

	# Mantem o especial "segurado" mesmo que o botao do touch_controls solte ao arrastar para fora.
	player.special_aim_holding = true

	var live: bool = _armed and player.special_active
	if live:
		if _cancel:
			player.clear_special_aim(true)
		else:
			var dir2 := Vector2(_drag.x, -_drag.y).normalized()
			var origin: Vector3 = player.muzzle.global_position
			dir2 = _snap(dir2, origin)
			_dir = Vector3(dir2.x, dir2.y, 0.0)
			player.set_special_aim(_dir)
			_simulate(origin)
	_update_preview_visibility(live and not _cancel)
	_canvas.queue_redraw()


# Magnetismo: se um inimigo ou barril estiver perto da direcao, aponta para o centro dele.
func _snap(dir: Vector2, origin: Vector3) -> Vector2:
	_snapped = false
	var best := deg_to_rad(snap_angle_deg)
	var out := dir
	for group in ["enemy", "explosive"]:
		for t in get_tree().get_nodes_in_group(group):
			if not (t is Node3D) or not is_instance_valid(t):
				continue
			if t.get("dead") == true:
				continue
			var tp: Vector3 = AutoAim.aim_point(t)
			var to := Vector2(tp.x - origin.x, tp.y - origin.y)
			var dist := to.length()
			if dist < 0.5 or dist > snap_max_distance:
				continue
			var diff := absf(dir.angle_to(to))
			if diff < best:
				best = diff
				out = to.normalized()
				_snapped = true
	return out


# Segue a mesma regra da bala: ricochete em paredes/chao, atravessa inimigos e barris.
func _simulate(origin: Vector3) -> void:
	if _root3d == null or _dots.is_empty():
		return
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var bounces: int = int(player.special_bounces)
	var pierces: int = int(player.special_pierces)
	var excl: Array[RID] = [player.get_rid()]
	var pts: Array[Vector3] = [origin]
	var p := origin
	var d := _dir
	var left := preview_length
	var guard := 16
	while left > 0.0 and guard > 0:
		guard -= 1
		var q := PhysicsRayQueryParameters3D.create(p, p + d * left)
		q.exclude = excl
		var r := space.intersect_ray(q)
		if r.is_empty():
			pts.append(p + d * left)
			break
		var hit: Vector3 = r.position
		left -= p.distance_to(hit)
		pts.append(hit)
		var col = r.collider
		if col != null and (col.is_in_group("enemy") or col.is_in_group("explosive")):
			if pierces > 0:
				pierces -= 1
				excl.append(r.rid)
				p = hit
				continue
			break
		if bounces > 0:
			bounces -= 1
			var n: Vector3 = r.normal
			d = d.bounce(n).normalized()
			p = hit + n * 0.02
			continue
		break

	# pontos espacados ao longo da linha quebrada
	var k := 0
	var carry := preview_spacing
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		if seg < 0.001:
			continue
		var t := carry
		while t <= seg and k < _dots.size():
			_dots[k].global_position = a.lerp(b, t / seg)
			_dots[k].visible = true
			k += 1
			t += preview_spacing
		carry = t - seg
	for j in range(k, _dots.size()):
		_dots[j].visible = false
	var col_c := Color(1.0, 0.9, 0.3) if _snapped else Color.WHITE
	_dot_mat.albedo_color = Color(col_c.r, col_c.g, col_c.b, 0.85)


func _update_preview_visibility(on: bool) -> void:
	if _root3d != null:
		_root3d.visible = on


# ---------- desenho do gesto (so enquanto mira) ----------

func _draw_pad() -> void:
	if _finger == -1 or not _armed:
		return
	var tip := _drag.limit_length(max_drag)
	_canvas.draw_arc(_origin, max_drag, 0.0, TAU, 64, Color(1, 1, 1, 0.2), 2.0)
	if _cancel:
		_canvas.draw_circle(_origin, 16.0, Color(0.8, 0.2, 0.2, 0.7))
		var font := ThemeDB.fallback_font
		_canvas.draw_string(font, _origin + Vector2(-5.0, 6.0), "X", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.9))
	else:
		_canvas.draw_line(_origin, _origin + tip, Color(1, 1, 1, 0.55), 3.0)
		_canvas.draw_circle(_origin + tip, 12.0, Color(1, 0.95, 0.5, 0.55) if _snapped else Color(1, 1, 1, 0.45))
'@) + "`n"

$patches = @(
	@{ Name = 'vars'; Old = (Lf (@'
var special_input_prev: bool = false
'@)) + "`n"; New = (Lf (@'
var special_input_prev: bool = false
# Mira manual do especial (special_aim_hud.gd). Vector3.ZERO = auto-mira.
var special_aim_dir: Vector3 = Vector3.ZERO
var special_aim_cancel: bool = false
var special_aim_holding: bool = false
'@)) + "`n" }

	@{ Name = 'hud no _ready'; Old = (Lf (@'
	add_child(preload("res://scripts/ui/explosive_hud.gd").new())
'@)) + "`n"; New = (Lf (@'
	add_child(preload("res://scripts/ui/explosive_hud.gd").new())
	add_child(preload("res://scripts/ui/special_aim_hud.gd").new())
'@)) + "`n" }

	@{ Name = 'entrada do especial'; Old = (Lf (@'
	var special_input: bool = Input.is_action_pressed("special") or touch_special_held
'@)) + "`n"; New = (Lf (@'
	var special_input: bool = Input.is_action_pressed("special") or touch_special_held or special_aim_holding
'@)) + "`n" }

	@{ Name = 'soltar = disparar ou cancelar'; Old = (Lf (@'
		special_active = false
		special_fire_requested = true
'@)) + "`n"; New = (Lf (@'
		special_active = false
		# mira manual cancelada (voltou a zona morta): nao dispara e nao gasta a barra
		special_fire_requested = not special_aim_cancel
		if special_aim_cancel:
			special_aim_dir = Vector3.ZERO
			special_aim_cancel = false
'@)) + "`n" }

	@{ Name = 'disparo do especial'; Old = (Lf (@'
		_spawn_bullet(current_weapon(), special_bounces, special_pierces)
'@)) + "`n"; New = (Lf (@'
		_spawn_bullet(current_weapon(), special_bounces, special_pierces, special_aim_dir)
		special_aim_dir = Vector3.ZERO
'@)) + "`n" }

	@{ Name = 'assinatura _spawn_bullet'; Old = (Lf (@'
func _spawn_bullet(weapon: WeaponData, bounces: int, pierces: int) -> void:
'@)) + "`n"; New = (Lf (@'
func _spawn_bullet(weapon: WeaponData, bounces: int, pierces: int, manual_dir: Vector3 = Vector3.ZERO) -> void:
'@)) + "`n" }

	@{ Name = 'direcao manual'; Old = (Lf (@'
	bullet.set_aim_direction(aim_dir)
'@)) + "`n"; New = (Lf (@'
	if manual_dir != Vector3.ZERO:
		aim_dir = manual_dir
	bullet.set_aim_direction(aim_dir)
'@)) + "`n" }

	@{ Name = 'funcoes da mira'; Old = (Lf (@'
# ---------- Vida e especial ----------
'@)) + "`n"; New = (Lf (@'
# ---------- Mira manual do especial ----------

func set_special_aim(dir: Vector3) -> void:
	# Chamado pelo special_aim_hud durante o arrasto. Vira o personagem para o lado da mira.
	var d := Vector3(dir.x, dir.y, 0.0)
	if d == Vector3.ZERO:
		return
	special_aim_cancel = false
	special_aim_dir = d.normalized()
	if special_aim_dir.x != 0.0:
		facing_right = special_aim_dir.x > 0.0
		model.rotation.y = PI / 2 if facing_right else -PI / 2


func clear_special_aim(cancel: bool = false) -> void:
	# cancel = true: ao soltar o especial nao dispara (o jogador voltou a zona morta)
	special_aim_dir = Vector3.ZERO
	special_aim_cancel = cancel


# ---------- Vida e especial ----------
'@)) + "`n" }

)

$player = Read-Lf $playerPath
if ($player.Contains('special_aim_holding')) {
	Write-Host 'player.gd ja tem a mira do especial (pacote 11 ja aplicado). Nada a fazer no player.gd.'
} else {
	$missing = @()
	foreach ($p in $patches) {
		$count = ([regex]::Matches($player, [regex]::Escape($p.Old))).Count
		if ($count -ne 1) { $missing += ("{0} (encontrado {1}x)" -f $p.Name, $count) }
	}
	if ($missing.Count -gt 0) {
		Write-Warning 'Trechos nao encontrados exatamente uma vez no player.gd. NADA foi alterado:'
		$missing | ForEach-Object { Write-Warning "  - $_" }
		exit 1
	}
	# backup ao lado do projeto (nao dentro, para o Godot nao importar copias)
	$parent = Split-Path -Parent (Resolve-Path $ProjectPath)
	$name = Split-Path -Leaf (Resolve-Path $ProjectPath)
	$backup = Join-Path $parent ("{0}_backup_mira_especial_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
	New-Item -ItemType Directory -Path $backup | Out-Null
	Copy-Item $playerPath (Join-Path $backup 'player.gd')
	foreach ($p in $patches) {
		$i = $player.IndexOf($p.Old)
		$player = $player.Substring(0, $i) + $p.New + $player.Substring($i + $p.Old.Length)
	}
	Write-Lf $playerPath $player
	Write-Host "player.gd atualizado. Backup em: $backup"
}

Write-Lf $hudPath $specialHud
Write-Host "Criado: scripts/ui/special_aim_hud.gd"

# ---- PROJECT_OVERVIEW.md (opcional) ----
$ovPath = Join-Path $ProjectPath 'PROJECT_OVERVIEW.md'
if (Test-Path $ovPath) {
	$ov = Read-Lf $ovPath
	if ($ov.Contains('special_aim_hud')) {
		Write-Host 'PROJECT_OVERVIEW.md ja menciona o pacote 11.'
	} else {
		$d17 = Lf (@'
17. **Mira manual do especial (pacote 11):** o ESPECIAL continua "segurar = bullet time, soltar = disparo". Sem arrastar, o tiro usa a auto-mira. Segurar e arrastar (a partir de onde o dedo tocou o botao) define a direcao do tiro (nao e fisga), com preview tracejado dos ressaltos e dos inimigos atravessados e magnetismo (10 graus) em inimigos e barris. Voltar a zona morta cancela: nao dispara nem gasta a barra. O tiro normal continua com auto-mira. Implementado em `scripts/ui/special_aim_hud.gd` (criado por codigo pelo Player; reivindica o dedo que apertou o ESPECIAL via `touch_special_held`, por isso nao depende da posicao do botao) e em `player.gd` (`special_aim_dir`, `special_aim_cancel`, `special_aim_holding`, `set_special_aim()`, `clear_special_aim()`; `_spawn_bullet` aceita direcao manual). Sem teste em Godot nem em dispositivo.
'@) + "`n"
		$marker = "`n---`n`n## Estrutura de pastas"
		$ok = $true
		if ($ov.Contains($marker)) {
			$ov = $ov.Replace($marker, "`n" + $d17 + $marker)
		} else { $ok = $false }
		$ov = $ov.Replace('**Exce' + [char]0x00E7 + [char]0x00E3 + 'o:** os explosivos arremess' + [char]0x00E1 + 'veis t' + [char]0x00EA + 'm mira manual opcional (decis' + [char]0x00E3 + 'o 15).', '**Exce' + [char]0x00E7 + [char]0x00E3 + 'o:** os explosivos arremess' + [char]0x00E1 + 'veis (decis' + [char]0x00E3 + 'o 15) e o tiro especial (decis' + [char]0x00E3 + 'o 17) t' + [char]0x00EA + 'm mira manual opcional por arrasto.')
		$row = '| 11 | `aplicar_mira_especial.ps1` | mira manual do especial por arrasto: `special_aim_hud.gd` novo e 8 patches no `player.gd`; **exige o 10** |'
		$ov = [regex]::Replace($ov, '(?m)^(\| 10 \|.*)$', ('$1' + "`n" + $row), 1)
		if ($ok) { Write-Lf $ovPath $ov; Write-Host 'PROJECT_OVERVIEW.md atualizado.' }
		else { Write-Warning 'PROJECT_OVERVIEW.md: ponto de insercao nao encontrado; nao foi alterado.' }
	}
}

Write-Host ''
Write-Host 'Feito. Abra o Godot e confira o painel Output. Teste: segure ESPECIAL, arraste, solte; arraste e volte ao ponto de toque para cancelar.'
