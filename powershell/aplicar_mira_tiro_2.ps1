# aplicar_mira_tiro_2.ps1  (pacote 12)
# Mira que fica (a ultima direcao arrastada vale para os toques seguintes) e atraso do primeiro tiro.
# - substitui scripts/ui/fire_aim_hud.gd (versao 2)
# - altera scripts/player/player.gd (6 patches exatos, tudo ou nada)
# - atualiza o PROJECT_OVERVIEW.md (opcional, nao bloqueia)
# Exige o pacote 11 (aplicar_mira_tiro.ps1). Fechar o Godot antes (ou usar -Force).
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
$hudPath    = Join-Path $ProjectPath 'scripts/ui/fire_aim_hud.gd'
foreach ($f in @($playerPath, $hudPath)) {
	if (-not (Test-Path $f)) { Write-Error "Ficheiro nao encontrado: $f (este pacote exige o pacote 11)"; exit 1 }
}

$fireHud = Lf (@'
extends CanvasLayer
# Mira manual do TIRO por arrasto (auto-mira por omissao).
# - Segurar TIRO sem arrastar: rajada com a auto-mira de sempre.
# - Segurar e arrastar (a partir de onde o dedo tocou): a direcao do arrasto e a direcao do
#   tiro (nao e fisga). A rajada continua enquanto o dedo estiver em cima, e a mira acompanha
#   o dedo. Preview tracejado ate onde a bala vai (atravessando os inimigos que a arma atravessa).
# - Voltar o dedo ao ponto de toque (zona morta): volta a auto-mira.
# - Mira que fica: a ultima direcao arrastada continua a valer para os toques seguintes durante
#   o tempo player.fire_aim_memory_time; uma linha curta mostra a direcao memorizada.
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
@export var memory_dots := 5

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
		_show_memory()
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
		player.remember_fire_aim(_dir)
		_simulate(origin, int(player.current_weapon().pierces))
	else:
		player.clear_fire_aim()
		if _armed and _in_dead_zone:
			player.clear_fire_memory() # voltou a zona morta: auto-mira de novo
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


# Linha curta com a direcao memorizada (so quando nao ha dedo a mirar).
func _show_memory() -> void:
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
	_canvas.draw_arc(_origin, max_drag, 0.0, TAU, 64, Color(1, 1, 1, 0.2), 2.0)
	if _in_dead_zone:
		# perto do ponto de toque: volta a auto-mira
		_canvas.draw_circle(_origin, 10.0, Color(1, 1, 1, 0.25))
	else:
		_canvas.draw_line(_origin, _origin + tip, Color(1, 1, 1, 0.55), 3.0)
		_canvas.draw_circle(_origin + tip, 12.0, Color(1, 0.95, 0.5, 0.55) if _snapped else Color(1, 1, 1, 0.45))
'@) + "`n"

$patches = @(
	@{ Name = 'exports'; Old = (Lf (@'
@export var special_pierces: int = 2
'@)) + "`n"; New = (Lf (@'
@export var special_pierces: int = 2

@export_group("Mira manual do tiro")
# atraso (s) do primeiro tiro de um toque novo: da tempo ao arrasto de definir a direcao
@export var fire_first_shot_delay: float = 0.08
# tempo (s) que a ultima direcao arrastada continua a valer para os toques seguintes (0 = desligado: ao largar volta a auto-mira)
@export var fire_aim_memory_time: float = 0.0
'@)) + "`n" }

	@{ Name = 'vars'; Old = (Lf (@'
var fire_aim_holding: bool = false
'@)) + "`n"; New = (Lf (@'
var fire_aim_holding: bool = false
var fire_aim_memory: Vector3 = Vector3.ZERO
var fire_aim_memory_until_ms: int = 0
var fire_hold_until_ms: int = 0
var fire_touch_held_prev: bool = false
var fire_touch_shot: bool = false
'@)) + "`n" }

	@{ Name = 'logica do tiro'; Old = (Lf (@'
	var wants_fire: bool = Input.is_action_pressed("shoot") or touch_fire_held or fire_aim_holding
	if wants_fire and not special_active and fire_timer <= 0.0:
		fire_timer = current_weapon().fire_cooldown
		_fire_current_weapon()
'@)) + "`n"; New = (Lf (@'
	var touch_held: bool = touch_fire_held or fire_aim_holding
	var now_ms: int = Time.get_ticks_msec()
	if touch_held and not fire_touch_held_prev:
		# toque novo: espera um pouco para o arrasto definir a direcao
		fire_hold_until_ms = now_ms + int(fire_first_shot_delay * 1000.0)
		fire_touch_shot = false
	var touch_ready: bool = touch_held and now_ms >= fire_hold_until_ms
	# toque curto, solto antes do atraso: dispara uma vez ao soltar
	var tap_release: bool = fire_touch_held_prev and not touch_held and not fire_touch_shot
	fire_touch_held_prev = touch_held
	var wants_fire: bool = Input.is_action_pressed("shoot") or touch_ready or tap_release
	if wants_fire and not special_active and fire_timer <= 0.0:
		fire_timer = current_weapon().fire_cooldown
		fire_touch_shot = true
		_fire_current_weapon()
'@)) + "`n" }

	@{ Name = 'direcao do tiro normal'; Old = (Lf (@'
	_spawn_bullet(weapon, 0, weapon.pierces, fire_aim_dir)
'@)) + "`n"; New = (Lf (@'
	_spawn_bullet(weapon, 0, weapon.pierces, _current_fire_dir())
'@)) + "`n" }

	@{ Name = 'trocar arma limpa a memoria'; Old = (Lf (@'
	current_index = (current_index + 1) % arsenal.size()
'@)) + "`n"; New = (Lf (@'
	current_index = (current_index + 1) % arsenal.size()
	fire_aim_memory = Vector3.ZERO
'@)) + "`n" }

	@{ Name = 'funcoes da memoria'; Old = (Lf (@'
func clear_fire_aim() -> void:
	# volta a auto-mira
	fire_aim_dir = Vector3.ZERO
'@)) + "`n"; New = (Lf (@'
func clear_fire_aim() -> void:
	# volta a auto-mira
	fire_aim_dir = Vector3.ZERO


func remember_fire_aim(dir: Vector3) -> void:
	# a ultima direcao arrastada continua a valer por fire_aim_memory_time
	fire_aim_memory = dir
	fire_aim_memory_until_ms = Time.get_ticks_msec() + int(fire_aim_memory_time * 1000.0)


func clear_fire_memory() -> void:
	fire_aim_memory = Vector3.ZERO


func has_fire_memory() -> bool:
	return fire_aim_memory != Vector3.ZERO and Time.get_ticks_msec() < fire_aim_memory_until_ms


func _current_fire_dir() -> Vector3:
	if fire_aim_dir != Vector3.ZERO:
		return fire_aim_dir
	if has_fire_memory():
		# cada tiro com a mira que ficou renova o tempo e vira o personagem para esse lado
		fire_aim_memory_until_ms = Time.get_ticks_msec() + int(fire_aim_memory_time * 1000.0)
		if fire_aim_memory.x != 0.0:
			facing_right = fire_aim_memory.x > 0.0
			model.rotation.y = PI / 2 if facing_right else -PI / 2
		return fire_aim_memory
	return Vector3.ZERO
'@)) + "`n" }

)

$player = Read-Lf $playerPath
if ($player.Contains('fire_aim_memory')) {
	Write-Host 'player.gd ja tem a mira que fica (pacote 12 ja aplicado). Nada a fazer.'
	exit 0
}
if (-not $player.Contains('fire_aim_holding')) {
	Write-Error 'player.gd nao tem o pacote 11 (mira do tiro). Rode primeiro aplicar_mira_tiro.ps1.'; exit 1
}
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
$backup = Join-Path $parent ("{0}_backup_mira_tiro_2_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $playerPath (Join-Path $backup 'player.gd')
Copy-Item $hudPath (Join-Path $backup 'fire_aim_hud.gd')
foreach ($p in $patches) {
	$i = $player.IndexOf($p.Old)
	$player = $player.Substring(0, $i) + $p.New + $player.Substring($i + $p.Old.Length)
}
Write-Lf $playerPath $player
Write-Lf $hudPath $fireHud
Write-Host "player.gd e fire_aim_hud.gd atualizados. Backup em: $backup"

# ---- PROJECT_OVERVIEW.md (opcional) ----
$ovPath = Join-Path $ProjectPath 'PROJECT_OVERVIEW.md'
if (Test-Path $ovPath) {
	$ov = Read-Lf $ovPath
	if ($ov.Contains('fire_aim_memory')) {
		Write-Host 'PROJECT_OVERVIEW.md ja menciona o pacote 12.'
	} else {
		$d18 = Lf (@'
18. **Mira que fica e primeiro tiro (pacote 12):** a ultima direcao arrastada no TIRO continua a valer para os toques seguintes durante `fire_aim_memory_time` (1,5 s; cada tiro renova o tempo), com uma linha curta a mostrar a direcao memorizada. Expira com o tempo, ao trocar de arma, ao usar o especial (sem preview) ou ao voltar o dedo a zona morta (auto-mira). Para o arrasto ter tempo de definir a direcao, o primeiro tiro de um toque novo espera `fire_first_shot_delay` (0,08 s); um toque mais curto dispara uma vez ao soltar. Ambos os valores sao `@export` no Player (grupo "Mira manual do tiro"). Sem teste em Godot nem em dispositivo.
'@) + "`n"
		$marker = "`n---`n`n## Estrutura de pastas"
		if ($ov.Contains($marker)) {
			$ov = $ov.Replace($marker, "`n" + $d18 + $marker)
			$row = '| 12 | `aplicar_mira_tiro_2.ps1` | mira que fica e atraso do primeiro tiro: `fire_aim_hud.gd` v2 e 6 patches no `player.gd`; **exige o 11** |'
			$ov = [regex]::Replace($ov, '(?m)^(\| 11 \|.*)$', ('$1' + "`n" + $row), 1)
			Write-Lf $ovPath $ov
			Write-Host 'PROJECT_OVERVIEW.md atualizado.'
		} else { Write-Warning 'PROJECT_OVERVIEW.md: ponto de insercao nao encontrado; nao foi alterado.' }
	}
}

Write-Host ''
Write-Host 'Feito. Teste: arraste no TIRO, solte e toque de novo (sem arrastar): os toques seguintes devem sair na direcao memorizada por ~1,5 s.'
