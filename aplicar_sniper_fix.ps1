# aplicar_sniper_fix.ps1 - correcoes da sniper (fogo continuo, cancelar, inimigo sniper falivel)
# Uso: na raiz do projeto Godot (onde esta o project.godot):  powershell -ExecutionPolicy Bypass -File .\aplicar_sniper_fix.ps1
# Feche o Godot antes (ou aceite 'recarregar' ao abrir). Faz .bak de cada ficheiro. Aborta sem tocar em nada se algum trecho nao bater.
$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
if (-not (Test-Path (Join-Path $root 'project.godot'))) { throw 'Corre isto na raiz do projeto (project.godot nao encontrado).' }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$patches = @()
function P($file, $old, $new) { $script:patches += ,@($file, ($old -replace "`r`n","`n"), ($new -replace "`r`n","`n")) }

$o = @'
@export var limit_fire_epsilon := 2.0

'@
$n = @'
@export var limit_fire_epsilon := 2.0
# histerese do fogo continuo: depois de entrar no aro, so sai abaixo desta fracao do aro
@export var limit_release_ratio := 0.85

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
	var was_live := _armed and not _in_dead_zone
	var shot_dir := _dir if was_live else Vector3.ZERO
	var manual := _is_manual()

'@
$n = @'
	var was_live := _armed and not _in_dead_zone
	# Armou e voltou ao centro = CANCELA (igual ao botao do explosivo): sem tiro.
	var cancelled := _armed and _in_dead_zone
	var was_limit := _limit_firing
	var shot_dir := _dir if was_live else Vector3.ZERO
	var manual := _is_manual()

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
		player.set_sniper_aiming(false)
		player.clear_fire_memory() # sniper nao tem "mira que fica"
		if not _limit_firing and not player.special_active:
			player.request_manual_shot(shot_dir)

'@
$n = @'
		player.set_sniper_aiming(false)
		player.sniper_rapid = false
		player.clear_fire_memory() # sniper nao tem "mira que fica"
		# toque seco (nunca armou) = horizontal; arrasto valido = na mira;
		# cancelado ou em fogo continuo = nenhum tiro extra ao soltar
		if not cancelled and not was_limit and not player.special_active:
			player.request_manual_shot(shot_dir)

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
		player.fire_aim_holding = false
		player.clear_fire_aim()

'@
$n = @'
		player.fire_aim_holding = false
		player.sniper_rapid = false
		player.clear_fire_aim()

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
			# Puxar ate ao limite dispara em continuo: o botao visual fica limitado
			# por max_drag, por isso aceitamos uma pequena margem perto do aro.
			var at_limit: bool = _drag.length() >= max_drag - limit_fire_epsilon
			_limit_firing = at_limit
			if at_limit and player.fire_timer <= 0.0:
				player.request_manual_shot(_dir)

'@
$n = @'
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

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
		else:
			_limit_firing = false
			player.remember_fire_aim(_dir)

'@
$n = @'
		else:
			_limit_firing = false
			player.sniper_rapid = false
			player.remember_fire_aim(_dir)

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
	else:
		_limit_firing = false
		player.clear_fire_aim()

'@
$n = @'
	else:
		_limit_firing = false
		player.sniper_rapid = false
		player.clear_fire_aim()

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
	_canvas.draw_arc(_origin, max_drag, 0.0, TAU, 64, Color(1, 1, 1, 0.2), 2.0)

'@
$n = @'
	# aro acende em fogo continuo (sniper no limite)
	var ring_col := Color(1.0, 0.85, 0.3, 0.85) if _limit_firing else Color(1, 1, 1, 0.2)
	_canvas.draw_arc(_origin, max_drag, 0.0, TAU, 64, ring_col, 4.0 if _limit_firing else 2.0)

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
		_canvas.draw_circle(_origin, 10.0, Color(1, 1, 1, 0.25))

'@
$n = @'
		# sniper: vermelho = soltar aqui CANCELA o tiro
		var cc := Color(1.0, 0.4, 0.35, 0.55) if _is_manual() else Color(1, 1, 1, 0.25)
		_canvas.draw_circle(_origin, 10.0, cc)

'@
P 'scripts/ui/fire_aim_hud.gd' $o $n

$o = @'
var sniper_aiming: bool = false
var manual_shot_requested: bool = false

'@
$n = @'
var sniper_aiming: bool = false
# fogo continuo da sniper (HUD no limite do arrasto): mantem mira e camera entre tiros
var sniper_rapid: bool = false
var manual_shot_requested: bool = false

'@
P 'scripts/player/player.gd' $o $n

$o = @'
		if manual_shot_requested:
			manual_shot_requested = false
			sniper_aiming = false
			_clear_scope_camera()

'@
$n = @'
		if manual_shot_requested:
			manual_shot_requested = false
			if not sniper_rapid:
				sniper_aiming = false
				_clear_scope_camera()

'@
P 'scripts/player/player.gd' $o $n

$o = @'
		manual_shot_requested = false
		manual_shot_dir = Vector3.ZERO
		if touch_held and not fire_touch_held_prev:

'@
$n = @'
		manual_shot_requested = false
		manual_shot_dir = Vector3.ZERO
		sniper_rapid = false
		if touch_held and not fire_touch_held_prev:

'@
P 'scripts/player/player.gd' $o $n

$o = @'
@export var aim_warn_time: float = 0.8

'@
$n = @'
@export var aim_warn_time: float = 0.8
# sniper: a mira VARRE ate ao player (graus/s), TRAVA aim_lock_time antes do tiro e sai com
# erro aleatorio (+-aim_error_deg). Quem se mexe depois da trava escapa.
@export var aim_turn_speed: float = 100.0
@export var aim_lock_time: float = 0.35
@export var aim_error_deg: float = 3.0

'@
P 'scripts/enemy/enemy.gd' $o $n

$o = @'
var telegraph: MeshInstance3D

'@
$n = @'
var telegraph: MeshInstance3D
var telegraph_mat: StandardMaterial3D
var scope_dir: Vector3 = Vector3.ZERO
var scope_ready: bool = false
var scope_locked: bool = false
var scope_facing: float = 0.0

'@
P 'scripts/enemy/enemy.gd' $o $n

$o = @'
	sees_player = sees
	_update_telegraph()

'@
$n = @'
	sees_player = sees
	_update_sniper_aim(delta)
	_update_telegraph()

'@
P 'scripts/enemy/enemy.gd' $o $n

$o = @'
	var dir := _aim_direction(spawn)
	# escudo do player (pulso eletrico): o raio morre no domo, sem dano

'@
$n = @'
	var dir := _sniper_dir(spawn)
	# escudo do player (pulso eletrico): o raio morre no domo, sem dano

'@
P 'scripts/enemy/enemy.gd' $o $n

$o = @'
	telegraph.material_override = mat

'@
$n = @'
	telegraph.material_override = mat
	telegraph_mat = mat

'@
P 'scripts/enemy/enemy.gd' $o $n

$o = @'
	var spawn := _muzzle_spawn()
	var dir := _aim_direction(spawn)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(spawn, spawn + dir * vision_range)
	q.exclude = [get_rid()]

'@
$n = @'
	var spawn := _muzzle_spawn()
	var dir := _sniper_dir(spawn)
	# laranja = ainda a seguir; vermelho = TRAVADA (hora de sair da linha)
	if telegraph_mat != null:
		telegraph_mat.albedo_color = Color(1.0, 0.1, 0.05) if scope_locked else Color(0.95, 0.55, 0.15)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(spawn, spawn + dir * vision_range)
	q.exclude = [get_rid()]

'@
P 'scripts/enemy/enemy.gd' $o $n

$o = @'
func _aim_direction(spawn: Vector3) -> Vector3:

'@
$n = @'
# Direcao do tiro da sniper: a mira travada (com erro) e nao a posicao atual do player.
func _sniper_dir(spawn: Vector3) -> Vector3:
	if scope_ready:
		return scope_dir
	return _aim_direction(spawn)


# Mira da sniper: varre ate ao player a aim_turn_speed, trava aim_lock_time antes do
# tiro (com erro aleatorio) e fica travada ate disparar. Sem ver o player, desliga.
func _update_sniper_aim(delta: float) -> void:
	if not hitscan:
		return
	if not sees_player or state != State.COMBAT:
		scope_ready = false
		scope_locked = false
		return
	var spawn := _muzzle_spawn()
	var want := _aim_direction(spawn)
	if not scope_ready or not is_equal_approx(scope_facing, facing):
		# (re)comeca na horizontal e garante um tempo minimo de varrimento antes de travar
		scope_ready = true
		scope_locked = false
		scope_facing = facing
		scope_dir = Vector3(facing, 0.0, 0.0)
		if shots_left <= 0:
			cooldown = maxf(cooldown, aim_lock_time + 0.45)
	if shots_left > 0 or cooldown <= aim_lock_time:
		if not scope_locked:
			scope_locked = true
			var err := deg_to_rad(randf_range(-aim_error_deg, aim_error_deg))
			scope_dir = scope_dir.rotated(Vector3.BACK, err).normalized()
		return
	scope_locked = false
	var ang := scope_dir.angle_to(want)
	var step := deg_to_rad(aim_turn_speed) * delta
	if ang <= step:
		scope_dir = want
	else:
		scope_dir = scope_dir.slerp(want, step / ang)


func _aim_direction(spawn: Vector3) -> Vector3:

'@
P 'scripts/enemy/enemy.gd' $o $n


$files = $patches | ForEach-Object { $_[0] } | Select-Object -Unique
$text = @{}
foreach ($f in $files) {
  $path = Join-Path $root $f
  if (-not (Test-Path $path)) { throw "Ficheiro nao encontrado: $f" }
  $text[$f] = ([System.IO.File]::ReadAllText($path, $utf8)) -replace "`r`n","`n"
}
$i = 0
foreach ($p in $patches) {
  $i++
  $f = $p[0]; $old = $p[1].TrimEnd("`n"); $new = $p[2].TrimEnd("`n")
  $n = ([regex]::Matches($text[$f], [regex]::Escape($old))).Count
  if ($n -ne 1) { throw "Patch $i em $f : trecho encontrado $n vezes (esperado 1). Nada foi alterado." }
  $text[$f] = $text[$f].Replace($old, $new)
}
foreach ($f in $files) {
  $path = Join-Path $root $f
  Copy-Item $path "$path.bak" -Force
  [System.IO.File]::WriteAllText($path, $text[$f], $utf8)
  Write-Host "OK  $f"
}
Write-Host "Feito: $($patches.Count) alteracoes em $($files.Count) ficheiros. Backups: .bak"
