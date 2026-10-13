# aplicar_mira_tiro.ps1  (pacote 11)
# Mira manual do TIRO por arrasto (auto-mira por omissao), com preview da trajetoria.
# - cria scripts/ui/fire_aim_hud.gd
# - altera scripts/player/player.gd (7 patches exatos, tudo ou nada)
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
$hudPath    = Join-Path $ProjectPath 'scripts/ui/fire_aim_hud.gd'
foreach ($f in @($playerPath, $hudSrcPath)) {
	if (-not (Test-Path $f)) { Write-Error "Ficheiro nao encontrado: $f (este pacote exige o pacote 10)"; exit 1 }
}

$fireHud = Lf (@'
extends CanvasLayer
# Mira manual do TIRO por arrasto (auto-mira por omissao).
# - Segurar TIRO sem arrastar: rajada com a auto-mira de sempre.
# - Segurar e arrastar (a partir de onde o dedo tocou): a direcao do arrasto e a direcao do
#   tiro (nao e fisga). A rajada continua enquanto o dedo estiver em cima, e a mira acompanha
#   o dedo. Preview tracejado ate onde a bala vai (atravessando os inimigos que a arma atravessa).
# - Voltar o dedo ao ponto de toque (zona morta): volta a auto-mira.
# - Magnetismo em inimigos e barris perto da direcao.
# Criado por codigo pelo Player. Nao depende da posicao do botao: reivindica o dedo que acabou de
# apertar o TIRO (player.touch_fire_held). Nao muda o tempo (e rajada continua, sem bullet time).

@export var arm_distance := 20.0
@export var dead_zone := 14.0
@export var max_drag := 110.0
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
var _in_dead_zone := false
var _drag := Vector2.ZERO
var _dir := Vector3.RIGHT
var _snapped := false

# toque que acabou de comecar e ainda pode ser o do botao TIRO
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
	if not _armed and dist >= arm_distance:
		_armed = true
	if _armed:
		_in_dead_zone = dist < dead_zone


func _release() -> void:
	_stop_holding()
	_finger = -1
	_armed = false
	_in_dead_zone = false
	_update_preview_visibility(false)
	_canvas.queue_redraw()


func _stop_holding() -> void:
	if player != null and is_instance_valid(player):
		player.fire_aim_holding = false
		player.clear_fire_aim()


# ---------- por frame ----------

func _process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return

	# O toque que acabou de apertar o TIRO: o touch_controls pode levar alguns frames
	# a marcar touch_fire_held, por isso espera um pouco antes de desistir.
	if _pending != -1 and _finger == -1:
		if player.touch_fire_held:
			_finger = _pending
			_origin = _pending_pos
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
		return

	# Mantem a rajada mesmo que o botao do touch_controls solte ao arrastar para fora.
	player.fire_aim_holding = true

	var live: bool = _armed and not _in_dead_zone
	if live:
		var dir2 := Vector2(_drag.x, -_drag.y).normalized()
		var origin: Vector3 = player.muzzle.global_position
		dir2 = _snap(dir2, origin)
		_dir = Vector3(dir2.x, dir2.y, 0.0)
		player.set_fire_aim(_dir)
		_simulate(origin, int(player.current_weapon().pierces))
	else:
		player.clear_fire_aim()
	# durante o especial o tiro normal esta bloqueado: sem preview
	_update_preview_visibility(live and not player.special_active)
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


func _update_preview_visibility(on: bool) -> void:
	if _root3d != null:
		_root3d.visible = on


# ---------- desenho do gesto (so enquanto mira) ----------

func _draw_pad() -> void:
	if _finger == -1 or not _armed:
		return
	var tip := _drag.limit_length(max_drag)
	_canvas.draw_arc(_origin, max_drag, 0.0, TAU, 64, Color(1, 1, 1, 0.2), 2.0)
	if _in_dead_zone:
		# perto do ponto de toque: volta a auto-mira
		_canvas.draw_circle(_origin, 10.0, Color(1, 1, 1, 0.25))
	else:
		_canvas.draw_line(_origin, _origin + tip, Color(1, 1, 1, 0.55), 3.0)
		_canvas.draw_circle(_origin + tip, 12.0, Color(1, 0.95, 0.5, 0.55) if _snapped else Color(1, 1, 1, 0.45))
'@) + "`n"

$patches = @(	@{ Name = 'vars'; Old = (Lf (@'
var special_input_prev: bool = false
'@)) + "`n"; New = (Lf (@'
var special_input_prev: bool = false
# Mira manual do tiro (fire_aim_hud.gd). Vector3.ZERO = auto-mira.
var fire_aim_dir: Vector3 = Vector3.ZERO
var fire_aim_holding: bool = false
'@)) + "`n" }
	@{ Name = 'hud no _ready'; Old = (Lf (@'
	add_child(preload("res://scripts/ui/explosive_hud.gd").new())
'@)) + "`n"; New = (Lf (@'
	add_child(preload("res://scripts/ui/explosive_hud.gd").new())
	add_child(preload("res://scripts/ui/fire_aim_hud.gd").new())
'@)) + "`n" }
	@{ Name = 'entrada do tiro'; Old = (Lf (@'
	var wants_fire: bool = Input.is_action_pressed("shoot") or touch_fire_held
'@)) + "`n"; New = (Lf (@'
	var wants_fire: bool = Input.is_action_pressed("shoot") or touch_fire_held or fire_aim_holding
'@)) + "`n" }
	@{ Name = 'tiro normal com direcao manual'; Old = (Lf (@'
	_spawn_bullet(weapon, 0, weapon.pierces)
'@)) + "`n"; New = (Lf (@'
	_spawn_bullet(weapon, 0, weapon.pierces, fire_aim_dir)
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
# ---------- Mira manual do tiro ----------

func set_fire_aim(dir: Vector3) -> void:
	# Chamado pelo fire_aim_hud durante o arrasto. Vira o personagem para o lado da mira.
	var d := Vector3(dir.x, dir.y, 0.0)
	if d == Vector3.ZERO:
		return
	fire_aim_dir = d.normalized()
	if fire_aim_dir.x != 0.0:
		facing_right = fire_aim_dir.x > 0.0
		model.rotation.y = PI / 2 if facing_right else -PI / 2


func clear_fire_aim() -> void:
	# volta a auto-mira
	fire_aim_dir = Vector3.ZERO


# ---------- Vida e especial ----------
'@)) + "`n" }
)
$player = Read-Lf $playerPath
if ($player.Contains('special_aim_holding')) {
	Write-Error 'player.gd tem a versao antiga (mira no especial). Restaure o backup *_backup_mira_especial_* e rode de novo.'; exit 1
} elseif ($player.Contains('fire_aim_holding')) {
	Write-Host 'player.gd ja tem a mira do tiro (pacote 11 ja aplicado). Nada a fazer no player.gd.'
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
	$backup = Join-Path $parent ("{0}_backup_mira_tiro_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
	New-Item -ItemType Directory -Path $backup | Out-Null
	Copy-Item $playerPath (Join-Path $backup 'player.gd')
	foreach ($p in $patches) {
		$i = $player.IndexOf($p.Old)
		$player = $player.Substring(0, $i) + $p.New + $player.Substring($i + $p.Old.Length)
	}
	Write-Lf $playerPath $player
	Write-Host "player.gd atualizado. Backup em: $backup"
}

Write-Lf $hudPath $fireHud
Write-Host "Criado: scripts/ui/fire_aim_hud.gd"

# ---- PROJECT_OVERVIEW.md (opcional) ----
$ovPath = Join-Path $ProjectPath 'PROJECT_OVERVIEW.md'
if (Test-Path $ovPath) {
	$ov = Read-Lf $ovPath
	if ($ov.Contains('fire_aim_hud')) {
		Write-Host 'PROJECT_OVERVIEW.md ja menciona o pacote 11.'
	} else {
		$d17 = Lf (@'
17. **Mira manual do tiro (pacote 11):** o tiro normal usa a auto-mira por omissao. Segurar o TIRO e arrastar (a partir de onde o dedo tocou) define a direcao do tiro (nao e fisga) e a rajada continua enquanto o dedo estiver em cima, com preview tracejado ate a primeira parede (atravessando o que a arma atravessa) e magnetismo (10 graus) em inimigos e barris. Voltar a zona morta volta a auto-mira. Sem bullet time; o especial continua com auto-mira. Implementado em `scripts/ui/fire_aim_hud.gd` (criado por codigo pelo Player; reivindica o dedo que apertou o TIRO via `touch_fire_held`, por isso nao depende da posicao do botao) e em `player.gd` (`fire_aim_dir`, `fire_aim_holding`, `set_fire_aim()`, `clear_fire_aim()`; `_spawn_bullet` aceita direcao manual). Sem teste em Godot nem em dispositivo.
'@) + "`n"
		$marker = "`n---`n`n## Estrutura de pastas"
		$ok = $true
		if ($ov.Contains($marker)) {
			$ov = $ov.Replace($marker, "`n" + $d17 + $marker)
		} else { $ok = $false }
		$ov = $ov.Replace('**Exce' + [char]0x00E7 + [char]0x00E3 + 'o:** os explosivos arremess' + [char]0x00E1 + 'veis t' + [char]0x00EA + 'm mira manual opcional (decis' + [char]0x00E3 + 'o 15).', '**Exce' + [char]0x00E7 + [char]0x00E3 + 'o:** os explosivos arremess' + [char]0x00E1 + 'veis (decis' + [char]0x00E3 + 'o 15) e o tiro normal (decis' + [char]0x00E3 + 'o 17) t' + [char]0x00EA + 'm mira manual opcional por arrasto.')
		$row = '| 11 | `aplicar_mira_tiro.ps1` | mira manual do tiro por arrasto: `fire_aim_hud.gd` novo e 7 patches no `player.gd`; **exige o 10** |'
		$ov = [regex]::Replace($ov, '(?m)^(\| 10 \|.*)$', ('$1' + "`n" + $row), 1)
		if ($ok) { Write-Lf $ovPath $ov; Write-Host 'PROJECT_OVERVIEW.md atualizado.' }
		else { Write-Warning 'PROJECT_OVERVIEW.md: ponto de insercao nao encontrado; nao foi alterado.' }
	}
}

Write-Host ''
Write-Host 'Feito. Abra o Godot e confira o painel Output. Teste: segure TIRO e arraste: a rajada segue o dedo; volte ao ponto de toque para a auto-mira.'
