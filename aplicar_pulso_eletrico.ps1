<#
.SYNOPSIS
  Pacote 13: substitui o ESPECIAL (bullet time + chuva teleguiada) pelo PULSO ELETRICO.

.DESCRIPTION
  Um toque no botao ESPECIAL (ou Q / botao direito do rato) abre um domo de
  eletricidade a volta do player: expande em ~0,4 s, dura ~2,5 s, apaga as balas
  inimigas que o tocam, trava o tiro hitscan da sniper inimiga e atordoa 1 s cada
  inimigo que o anel alcanca. Custa a mesma barra de antes (50 de 100).

  Ficheiros novos:
    scripts/player/electric_pulse.gd

  Ficheiros alterados (patches exatos, tudo ou nada):
    scripts/player/player.gd          (tira bullet time e salva; liga o pulso)
    scripts/enemy/enemy.gd            (stun(), bloqueio do hitscan pelo domo)
    scripts/enemy/enemy_bullet.gd     (entra no grupo "enemy_bullet")
    scripts/ui/touch_controls.gd      (so um comentario)

  Nao apaga nada: homing_bullet.gd/.tscn ficam no disco sem uso.
  Faz backup dos 4 ficheiros numa pasta ao lado do projeto (nao dentro).
  Idempotente: se o marcador ja existe, o ficheiro e ignorado.
  Se algum trecho esperado nao for encontrado, avisa com WARNING e NAO escreve nada.

.PARAMETER Project
  Pasta do projeto Godot (onde esta o project.godot). Por omissao, a pasta atual.

.PARAMETER Force
  Corre mesmo com o Godot aberto (nao recomendado: o editor pode sobrescrever).

.PARAMETER DryRun
  So verifica os patches; nao escreve nem faz backup.

.EXAMPLE
  .\aplicar_pulso_eletrico.ps1 -Project "C:\Projetos\bean-trigger"
#>
param(
	[string]$Project = ".",
	[switch]$Force,
	[switch]$DryRun
)

$ErrorActionPreference = "Stop"
$utf8 = New-Object System.Text.UTF8Encoding($false)

# normaliza fim de linha para LF (here-strings seguem o fim de linha deste .ps1)
function N([string]$s) { return $s.Replace("`r`n", "`n") }

$script:Problems = New-Object System.Collections.Generic.List[string]

function Count-Occurrences([string]$Text, [string]$Needle) {
	$n = 0
	$i = $Text.IndexOf($Needle, [System.StringComparison]::Ordinal)
	while ($i -ge 0) {
		$n++
		$i = $Text.IndexOf($Needle, $i + 1, [System.StringComparison]::Ordinal)
	}
	return $n
}

# Troca um trecho exato que tem de existir UMA vez.
function Apply-Exact([string]$Text, [string]$Old, [string]$New, [string]$Label) {
	$c = Count-Occurrences $Text $Old
	if ($c -ne 1) {
		$script:Problems.Add("$Label : trecho encontrado $c vez(es), esperado 1")
		return $Text
	}
	return $Text.Replace($Old, $New)
}

# Troca a regiao [Start, End): do inicio de $Start ate antes de $End (que fica).
function Apply-Region([string]$Text, [string]$Start, [string]$End, [string]$New, [string]$Label) {
	$c = Count-Occurrences $Text $Start
	if ($c -ne 1) {
		$script:Problems.Add("$Label : marcador inicial encontrado $c vez(es), esperado 1")
		return $Text
	}
	$i = $Text.IndexOf($Start, [System.StringComparison]::Ordinal)
	$j = $Text.IndexOf($End, $i + $Start.Length, [System.StringComparison]::Ordinal)
	if ($j -lt 0) {
		$script:Problems.Add("$Label : marcador final nao encontrado depois do inicial")
		return $Text
	}
	return $Text.Substring(0, $i) + $New + $Text.Substring($j)
}

function Has([string]$Text, [string]$Marker) {
	return ($Text.IndexOf($Marker, [System.StringComparison]::Ordinal) -ge 0)
}

# ---------------------------------------------------------------- projeto

$root = (Resolve-Path -LiteralPath $Project).Path
if (-not (Test-Path -LiteralPath (Join-Path $root "project.godot"))) {
	Write-Host "ERRO: '$root' nao tem project.godot. Use -Project para apontar a pasta do projeto." -ForegroundColor Red
	exit 1
}

if (-not $Force) {
	$godot = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like "Godot*" }
	if ($godot) {
		Write-Host "ERRO: o Godot esta aberto. Feche-o (ou use -Force) e corra de novo." -ForegroundColor Red
		exit 1
	}
}

$pPlayer = Join-Path $root "scripts/player/player.gd"
$pEnemy = Join-Path $root "scripts/enemy/enemy.gd"
$pBullet = Join-Path $root "scripts/enemy/enemy_bullet.gd"
$pTouch = Join-Path $root "scripts/ui/touch_controls.gd"
$pPulse = Join-Path $root "scripts/player/electric_pulse.gd"

foreach ($f in @($pPlayer, $pEnemy, $pBullet, $pTouch)) {
	if (-not (Test-Path -LiteralPath $f)) {
		Write-Host "ERRO: ficheiro em falta: $f" -ForegroundColor Red
		exit 1
	}
}

function Read-Gd([string]$path) { return N ([System.IO.File]::ReadAllText($path, $utf8)) }

$player = Read-Gd $pPlayer
$enemy = Read-Gd $pEnemy
$bullet = Read-Gd $pBullet
$touch = Read-Gd $pTouch

# ------------------------------------------------------- electric_pulse.gd

$pulseSrc = @'
extends Node3D
# Pulso Eletrico (ESPECIAL). Domo de eletricidade que expande a volta do player:
#  - apaga as balas inimigas que o tocam (grupo "enemy_bullet");
#  - atordoa uma vez cada inimigo que o anel alcanca (enemy.stun);
#  - trava o tiro hitscan da sniper inimiga (block_point, chamado pelo enemy.gd).
# Criado por codigo pelo Player, como filho dele (acompanha-o). Sem assets: malhas
# simples e arcos aleatorios. Conta o tempo REAL (nao o do jogo), para o slow
# motion da mira de explosivo nao o alongar.

# Configurar ANTES do add_child (o Player faz isso).
var radius: float = 3.5
var expand_time: float = 0.4
var duration: float = 2.5
var stun_time: float = 1.0

const FADE_TIME: float = 0.35
const ARC_COUNT: int = 6
const ARC_REFRESH: float = 0.06
const MAX_REAL_DT: float = 0.05

var age: float = 0.0
var current_radius: float = 0.0
var stunned: Dictionary = {}
var dome: MeshInstance3D
var rim: MeshInstance3D
var dome_mat: StandardMaterial3D
var rim_mat: StandardMaterial3D
var arc_mat: StandardMaterial3D
var arcs: Array[MeshInstance3D] = []
var arc_timer: float = 0.0


func _ready() -> void:
	dome_mat = _make_mat(Color(0.45, 0.8, 1.0, 0.16))
	rim_mat = _make_mat(Color(0.85, 0.97, 1.0, 0.95))
	arc_mat = _make_mat(Color(0.9, 0.98, 1.0, 1.0))

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	dome = MeshInstance3D.new()
	dome.mesh = sphere
	dome.material_override = dome_mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)

	var torus := TorusMesh.new()
	torus.inner_radius = 0.97
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	rim = MeshInstance3D.new()
	rim.mesh = torus
	rim.material_override = rim_mat
	# o toro nasce deitado (plano XZ): levanta-o para ficar de frente para a camara lateral
	rim.rotation.x = PI / 2.0
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rim)

	for i in ARC_COUNT:
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 0.05, 0.05)
		var arc := MeshInstance3D.new()
		arc.mesh = box
		arc.material_override = arc_mat
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arc.visible = false
		add_child(arc)
		arcs.append(arc)

	global_position = _center()
	_update_visual(0.0)


func _make_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	return m


# Centro do domo: o centro do corpo do player (nao os pes).
func _center() -> Vector3:
	var host := get_parent()
	if host is Node3D:
		return AutoAim.aim_point(host)
	return global_position


func _physics_process(delta: float) -> void:
	var host := get_parent()
	if host == null or host.get("is_dead") == true:
		queue_free()
		return
	# tempo real: em _physics_process o delta e fixo e o time_scale muda o ritmo dos ticks.
	# O teto evita um salto grande durante o hit-stop (time_scale 0,05).
	var real_dt: float = minf(delta / maxf(Engine.time_scale, 0.001), MAX_REAL_DT)
	age += real_dt
	if age >= duration + FADE_TIME:
		queue_free()
		return

	var t: float = clampf(age / maxf(expand_time, 0.01), 0.0, 1.0)
	# expansao rapida no inicio e a abrandar (ease-out)
	current_radius = radius * (1.0 - pow(1.0 - t, 3.0))
	global_position = _center()

	if is_blocking():
		_block_bullets()
		_stun_enemies()
	_update_visual(real_dt)


# true enquanto o domo bloqueia e atordoa (depois de duration so se apaga).
func is_blocking() -> bool:
	return age <= duration and current_radius > 0.05


func _block_bullets() -> void:
	var c: Vector3 = global_position
	var blocked: bool = false
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		var bp: Vector3 = (b as Node3D).global_position
		if Vector2(bp.x - c.x, bp.y - c.y).length() <= current_radius:
			Fx.spark(get_tree(), bp)
			b.queue_free()
			blocked = true
	if blocked:
		Fx.sfx(get_tree(), "hit", -12.0, 1.6)


func _stun_enemies() -> void:
	var c: Vector3 = global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not (e is Node3D):
			continue
		var id: int = e.get_instance_id()
		if stunned.has(id) or e.get("dead") == true:
			continue
		var ep: Vector3 = AutoAim.aim_point(e)
		if Vector2(ep.x - c.x, ep.y - c.y).length() > current_radius:
			continue
		stunned[id] = true
		# pequeno empurrao para fora do domo, para o jogador ler o efeito
		if e.has_method("apply_knockback"):
			e.apply_knockback(Vector3(signf(ep.x - c.x), 0.0, 0.0), 4.0)
		if e.has_method("stun"):
			e.stun(stun_time)
		Fx.spark(get_tree(), ep)


# Ponto onde o segmento a->b toca o domo (so no plano XY); null se nao toca ou
# se o domo ja nao bloqueia. Usado pelo hitscan da sniper inimiga.
func block_point(a: Vector3, b: Vector3) -> Variant:
	if not is_blocking():
		return null
	var c: Vector3 = global_position
	var p := Vector2(a.x - c.x, a.y - c.y)
	var d := Vector2(b.x - a.x, b.y - a.y)
	var r: float = current_radius
	var aa: float = d.dot(d)
	if aa < 0.0001:
		return null
	if p.length() <= r:
		return a
	var bb: float = 2.0 * p.dot(d)
	var cc: float = p.dot(p) - r * r
	var disc: float = bb * bb - 4.0 * aa * cc
	if disc < 0.0:
		return null
	var t: float = (-bb - sqrt(disc)) / (2.0 * aa)
	if t < 0.0 or t > 1.0:
		return null
	return Vector3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z)


func _update_visual(real_dt: float) -> void:
	var r: float = maxf(current_radius, 0.01)
	dome.scale = Vector3.ONE * r
	rim.scale = Vector3.ONE * r
	var fade: float = 1.0
	if age > duration:
		fade = clampf(1.0 - (age - duration) / FADE_TIME, 0.0, 1.0)
	var flicker: float = 0.8 + 0.2 * sin(age * 55.0)
	dome_mat.albedo_color.a = 0.16 * fade * flicker
	rim_mat.albedo_color.a = 0.95 * fade
	arc_mat.albedo_color.a = fade
	# arcos: faiscas curtas encostadas ao domo, sorteadas de novo a cada ARC_REFRESH
	arc_timer -= real_dt
	if arc_timer > 0.0:
		return
	arc_timer = ARC_REFRESH
	for arc in arcs:
		var ang: float = randf() * TAU
		var length: float = randf_range(0.5, 1.1)
		var rr: float = r * randf_range(0.9, 1.0)
		arc.position = Vector3(cos(ang) * rr, sin(ang) * rr, 0.0)
		arc.rotation = Vector3(0.0, 0.0, ang + PI / 2.0 + randf_range(-0.6, 0.6))
		arc.scale = Vector3(length, 1.0, 1.0)
		arc.visible = r > 0.5
'@
$pulseSrc = (N $pulseSrc) + "`n"

# ------------------------------------------------------------- player.gd

$playerNew = $player
$playerDone = Has $playerNew "Pulso Eletrico (ESPECIAL)"
if ($playerDone) {
	Write-Host "player.gd: ja aplicado, ignorado."
} else {
	# 1) exports do especial
	$blk = @'
@export_group("Especial (Pulso Eletrico)")
@export var special_max: int = 100
@export var special_cost: int = 50
# recarga passiva; o grosso da barra vem de matar inimigos (add_special)
@export var special_regen_per_second: float = 1.0
# raio maximo do domo (m); o anel expande ate la em pulse_expand_time (s)
@export var pulse_radius: float = 3.5
@export var pulse_expand_time: float = 0.4
# tempo (s) que o escudo bloqueia balas inimigas depois de aberto
@export var pulse_duration: float = 2.5
# atordoamento (s) de cada inimigo que o anel alcanca
@export var pulse_stun_time: float = 1.0
# velocidade (1/s) da transicao do slow motion da mira de explosivo
@export var bullet_time_transition_speed: float = 6.0
'@
	$playerNew = Apply-Region $playerNew '@export_group("Especial (Bullet Time)")' '@export_group("Mira manual do tiro")' ((N $blk) + "`n`n") "player.gd [1 exports]"

	# 2) preload do missil teleguiado deixa de ser usado
	$playerNew = Apply-Exact $playerNew ('var homing_scene: PackedScene = preload("res://scenes/bullet/homing_bullet.tscn")' + "`n") "" "player.gd [2 homing_scene]"

	# 3) variaveis de estado do especial
	$blk = @'
var special_current: float = 0.0
var special_input_prev: bool = false
# Legado: o pulso nao bloqueia o tiro, por isso fica sempre false. Mantido porque
# o fire_aim_hud.gd (e outros) ainda podem ler player.special_active.
var special_active: bool = false
# Pulso eletrico em curso (electric_pulse.gd, filho do Player). null = inativo.
var pulse = null
'@
	$playerNew = Apply-Region $playerNew "var special_current: float = 0.0" "# Mira manual do tiro (fire_aim_hud.gd). Vector3.ZERO = auto-mira." ((N $blk) + "`n") "player.gd [3 variaveis]"

	# 4) logica do especial no _process
	$blk = @'
	# Especial: um toque (tecla Q, botao direito ou botao ESPECIAL) abre o Pulso
	# Eletrico se a barra chegar ao custo. So conta a transicao de nao-pressionado
	# para pressionado (nao repete sozinho se o botao ficar segurado).
	var special_input: bool = Input.is_action_pressed("special") or touch_special_held
	var just_pressed: bool = special_input and not special_input_prev
	special_input_prev = special_input

	if just_pressed and not is_dead and special_current >= special_cost and not _pulse_running():
		special_current -= special_cost
		_trigger_pulse()

	special_current = minf(special_current + special_regen_per_second * delta, float(special_max))
	_emit_special_if_changed()

'@
	$playerNew = Apply-Region $playerNew "`t# O especial segue a logica `"segurar para ativar bullet time, soltar para disparar`"." "`tif Time.get_ticks_msec() < hit_stop_until_ms:" (N $blk) "player.gd [4 _process especial]"

	# 5) escala de tempo: so a mira de explosivo abranda
	$old = @'
	var target_scale: float = bullet_time_scale if special_active else 1.0
	if explosive_aiming and not special_active and not is_dead:
		target_scale = minf(target_scale, explosive_aim_time_scale)
'@
	$new = @'
	var target_scale: float = 1.0
	if explosive_aiming and not is_dead:
		target_scale = explosive_aim_time_scale
'@
	$playerNew = Apply-Exact $playerNew ((N $old) + "`n") ((N $new) + "`n") "player.gd [5 target_scale]"

	# 6) disparo da salva no _physics_process (sai tudo)
	$playerNew = Apply-Region $playerNew "`t# Especial: dispara ao soltar o botao, gasta a barra (nao gasta municao)." "`tvelocity.x = move_direction * speed" "" "player.gd [6 salva no physics]"

	# 7) funcoes da chuva teleguiada -> funcoes do pulso
	$blk = @'
# ---------- Pulso Eletrico (ESPECIAL) ----------

func _pulse_running() -> bool:
	return pulse != null and is_instance_valid(pulse)


func _trigger_pulse() -> void:
	var p = preload("res://scripts/player/electric_pulse.gd").new()
	# Configurar ANTES do add_child: o _ready do pulso le estes valores.
	p.radius = pulse_radius
	p.expand_time = pulse_expand_time
	p.duration = pulse_duration
	p.stun_time = pulse_stun_time
	pulse = p
	add_child(p)
	Fx.sfx(get_tree(), "special", -2.0)
	Fx.shake(get_tree(), 0.4)


# Usado pelo tiro hitscan da sniper inimiga: ponto onde o raio a->b toca o domo
# (null se nao ha pulso ativo ou o raio nao o toca).
func shield_block_point(a: Vector3, b: Vector3) -> Variant:
	if not _pulse_running():
		return null
	return pulse.block_point(a, b)
'@
	$playerNew = Apply-Region $playerNew "# ---------- Chuva teleguiada (ESPECIAL) ----------" "func _emit_weapon() -> void:" ((N $blk) + "`n`n`n") "player.gd [7 funcoes]"
}

# -------------------------------------------------------------- enemy.gd

$enemyNew = $enemy
$enemyDone = Has $enemyNew "func stun(duration: float)"
if ($enemyDone) {
	Write-Host "enemy.gd: ja aplicado, ignorado."
} else {
	# 1) variaveis
	$new = @'
var knock_timer: float = 0.0
# Atordoamento (Pulso Eletrico do player): nao anda, nao atira, fica azulado.
var stun_timer: float = 0.0
var stun_mat: StandardMaterial3D
'@
	$enemyNew = Apply-Exact $enemyNew ("var knock_timer: float = 0.0`n") ((N $new) + "`n") "enemy.gd [1 variaveis]"

	# 2) material do atordoamento
	$new = @'
	flash_mat.albedo_color = Color(1, 0.1, 0.1)
	stun_mat = StandardMaterial3D.new()
	stun_mat.albedo_color = Color(0.45, 0.8, 1.0)
	stun_mat.emission_enabled = true
	stun_mat.emission = Color(0.3, 0.6, 1.0)
	stun_mat.emission_energy_multiplier = 1.5
'@
	$enemyNew = Apply-Exact $enemyNew "`tflash_mat.albedo_color = Color(1, 0.1, 0.1)`n" ((N $new) + "`n") "enemy.gd [2 stun_mat]"

	# 3) bloco do atordoamento no _physics_process (antes do hit-stun do knockback)
	$new = @'
	# Atordoamento do pulso eletrico: parado, sem atirar, sem linha de mira.
	if stun_timer > 0.0:
		stun_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		if telegraph != null:
			telegraph.visible = false
		if mesh and flash_timer <= 0.0:
			mesh.material_override = stun_mat if stun_timer > 0.0 else original_override
		if stun_timer <= 0.0:
			# ao acordar nao dispara na hora: volta a dar a reacao normal (e o aviso da sniper)
			cooldown = maxf(cooldown, reaction_time + (aim_warn_time if hitscan else 0.0))
			grenade_timer = maxf(grenade_timer, reaction_time)
		move_and_slide()
		global_position.z = locked_z
		return
'@
	$anchor = "`t# Hit-stun do knockback: desliza e nao age (nao anda, nao atira) por instantes.`n"
	$enemyNew = Apply-Exact $enemyNew $anchor ((N $new) + "`n" + $anchor) "enemy.gd [3 bloco stun]"

	# 4) funcao stun()
	$new = @'
# Atordoamento (Pulso Eletrico do player): congela a IA por duration segundos,
# cancela a rajada em curso e apaga a linha de mira da sniper.
func stun(duration: float) -> void:
	if dead or duration <= 0.0:
		return
	stun_timer = maxf(stun_timer, duration)
	shots_left = 0
	burst_timer = 0.0
	if telegraph != null:
		telegraph.visible = false


'@
	$anchor = "# Knockback (Anger of Stick): empurra na direcao do tiro com um pop para cima`n"
	$enemyNew = Apply-Exact $enemyNew $anchor ((N $new) + $anchor) "enemy.gd [4 funcao stun]"

	# 5) o domo trava o hitscan da sniper
	$old = @'
	var dir := _aim_direction(spawn)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]
'@
	$new = @'
	var dir := _aim_direction(spawn)
	# escudo do player (pulso eletrico): o raio morre no domo, sem dano
	if is_instance_valid(player) and player.has_method("shield_block_point"):
		var bp = player.shield_block_point(spawn, spawn + dir * vision_range)
		if bp != null:
			Fx.spark(get_tree(), bp)
			Fx.sfx(get_tree(), "heavy", -10.0, 0.8)
			return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]
'@
	$enemyNew = Apply-Exact $enemyNew ((N $old) + "`n") ((N $new) + "`n") "enemy.gd [5 hitscan x domo]"
}

# ------------------------------------------------------ enemy_bullet.gd

$bulletNew = $bullet
$bulletDone = Has $bulletNew 'add_to_group("enemy_bullet")'
if ($bulletDone) {
	Write-Host "enemy_bullet.gd: ja aplicado, ignorado."
} else {
	$old = "func _ready() -> void:`n`tbody_entered.connect(_on_body_entered)`n"
	$new = "func _ready() -> void:`n`tadd_to_group(`"enemy_bullet`")`n`tbody_entered.connect(_on_body_entered)`n"
	$bulletNew = Apply-Exact $bulletNew $old $new "enemy_bullet.gd [grupo]"
}

# ------------------------------------------------------ touch_controls.gd

$touchNew = $touch
$touchDone = Has $touchNew "um toque abre o Pulso Eletrico"
if ($touchDone) {
	Write-Host "touch_controls.gd: ja aplicado, ignorado."
} else {
	$old = "`t# Especial: segurar ativa bullet time, soltar dispara (se a barra permitir).`n"
	$new = "`t# Especial: um toque abre o Pulso Eletrico (o player so reage ao toque novo e precisa da barra).`n"
	$touchNew = Apply-Exact $touchNew $old $new "touch_controls.gd [comentario]"
}

# ------------------------------------------------------------- resultado

if ($script:Problems.Count -gt 0) {
	Write-Host ""
	foreach ($p in $script:Problems) { Write-Host "WARNING: $p" -ForegroundColor Yellow }
	Write-Host ""
	Write-Host "Nada foi escrito: algum trecho esperado nao existe no ficheiro atual." -ForegroundColor Red
	Write-Host "Envie o ficheiro indicado acima para ajustar o patch." -ForegroundColor Red
	exit 2
}

# o electric_pulse.gd so e escrito se nao existir ou se o player.gd ainda vai ser
# alterado (assim uma edicao sua nesse ficheiro nunca e apagada numa 2a execucao)
$writePulse = (-not (Test-Path -LiteralPath $pPulse)) -or (-not $playerDone)

if ($playerDone -and $enemyDone -and $bulletDone -and $touchDone -and (-not $writePulse)) {
	Write-Host "Nada a fazer: o pacote ja esta aplicado." -ForegroundColor Green
	exit 0
}

if ($DryRun) {
	Write-Host "DryRun: todos os patches encaixam. Nada foi escrito." -ForegroundColor Green
	exit 0
}

# backup numa pasta AO LADO do projeto (nao dentro: o Godot importaria as copias)
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$parent = Split-Path -Parent $root
$name = Split-Path -Leaf $root
$backup = Join-Path $parent ($name + "_backup_pulso_" + $stamp)
foreach ($f in @($pPlayer, $pEnemy, $pBullet, $pTouch, $pPulse)) {
	if (Test-Path -LiteralPath $f) {
		$relPath = $f.Substring($root.Length).TrimStart('\', '/')
		$dest = Join-Path $backup $relPath
		New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
		Copy-Item -LiteralPath $f -Destination $dest
	}
}
Write-Host "Backup em: $backup"

function Write-Gd([string]$path, [string]$text) {
	[System.IO.File]::WriteAllText($path, $text, $utf8)
}

# o electric_pulse.gd primeiro: o player.gd faz preload dele
if ($writePulse) {
	Write-Gd $pPulse $pulseSrc
	Write-Host "escrito: scripts/player/electric_pulse.gd"
}
if (-not $playerDone) { Write-Gd $pPlayer $playerNew; Write-Host "alterado: scripts/player/player.gd" }
if (-not $enemyDone) { Write-Gd $pEnemy $enemyNew; Write-Host "alterado: scripts/enemy/enemy.gd" }
if (-not $bulletDone) { Write-Gd $pBullet $bulletNew; Write-Host "alterado: scripts/enemy/enemy_bullet.gd" }
if (-not $touchDone) { Write-Gd $pTouch $touchNew; Write-Host "alterado: scripts/ui/touch_controls.gd" }

Write-Host ""
Write-Host "Pronto. Abra o Godot e confira o painel Output antes de testar." -ForegroundColor Green
Write-Host "Nao foi criado nenhum class_name novo, por isso nao precisa de limpar o cache de classes."
