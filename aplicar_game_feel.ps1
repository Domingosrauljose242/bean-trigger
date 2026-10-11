# aplicar_game_feel.ps1
# Ponto 1 do roadmap: "game feel" + ciclo matar -> especial.
#  - scripts/fx/fx.gd            : efeitos estaticos (tremor, faiscas, flash de cano, sons procedurais)
#  - scripts/player/camera_follow.gd : reescrito, agora com tremor (add_shake)
#  - player.gd : hit-stop, flash/som/tremor ao atirar, tremor ao levar dano, regen por tempo reduzida
#  - bullet.gd : faisca + som ao acertar inimigo
#  - enemy.gd  : explosao, som, tremor e hit-stop ao morrer; recompensa de especial por kill (20)
#  - pickup.gd : som ao coletar
# Rodar na raiz do projeto, Godot FECHADO (ou -Force). Exige os scripts anteriores ja aplicados.
param([switch]$Force)

$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
if (-not (Test-Path "$root\project.godot")) { throw "Rode este script na raiz do projeto." }
if ((Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue) -and -not $Force) { throw "Feche o Godot antes (ou use -Force)." }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$backup = Join-Path (Split-Path $root -Parent) "bean-trigger_backup_gamefeel_$stamp"
New-Item -ItemType Directory -Path $backup | Out-Null
foreach ($f in 'scripts\player\camera_follow.gd', 'scripts\player\player.gd', 'scripts\bullet\bullet.gd', 'scripts\enemy\enemy.gd', 'scripts\pickups\pickup.gd') {
	if (Test-Path "$root\$f") { Copy-Item "$root\$f" "$backup\$(Split-Path $f -Leaf)" }
}
Write-Host "Backup em: $backup"

$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Norm($p) { ([System.IO.File]::ReadAllText($p)) -replace "`r`n", "`n" }
function Write-Lf($p, $t) { [System.IO.File]::WriteAllText($p, ($t -replace "`r`n", "`n"), $utf8) }
function Apply-Patch($label, $path, $old, $new, $marker) {
	if (-not (Test-Path $path)) { Write-Warning "[$label] ficheiro nao existe: $path"; return }
	$src = Read-Norm $path
	if ($src.Contains($marker)) { Write-Host "[$label] ja aplicado."; return }
	if (-not $src.Contains($old)) { Write-Warning "[$label] trecho esperado nao encontrado. NAO aplicado."; return }
	Write-Lf $path $src.Replace($old, $new)
	Write-Host "[$label] ok"
}

# ---------- fx.gd ----------
New-Item -ItemType Directory -Force -Path "$root\scripts\fx" | Out-Null
$fx = @'
class_name Fx
extends RefCounted
# Efeitos de "game feel": tremor de camera, faiscas, flash de cano e sons procedurais.
# Tudo estatico e gerado por codigo, sem assets (os sons sao sinteticos e provisorios).

# kind: [duracao s, freq inicial Hz, freq final Hz, mistura de ruido 0-1, volume 0-1]
const SOUND_DEFS: Dictionary = {
	"shot": [0.10, 900.0, 220.0, 0.50, 0.50],
	"heavy": [0.20, 500.0, 80.0, 0.60, 0.65],
	"special": [0.35, 1200.0, 100.0, 0.30, 0.60],
	"hit": [0.06, 300.0, 150.0, 0.80, 0.50],
	"death": [0.30, 220.0, 40.0, 0.70, 0.60],
	"hurt": [0.20, 150.0, 60.0, 0.50, 0.60],
	"pickup": [0.15, 500.0, 1100.0, 0.00, 0.40],
}

static var _sounds: Dictionary = {}


# Centro do corpo: usa o CollisionShape3D filho; sem ele, 1 m acima da origem.
static func center(node: Node3D) -> Vector3:
	for child in node.get_children():
		if child is CollisionShape3D:
			return (child as Node3D).global_position
	return node.global_position + Vector3(0.0, 1.0, 0.0)


static func shake(tree: SceneTree, strength: float) -> void:
	for cam in tree.get_nodes_in_group("camera_rig"):
		if cam.has_method("add_shake"):
			cam.add_shake(strength)


static func warm_up() -> void:
	# Gera todos os sons de uma vez no inicio, para nao haver engasgo no primeiro uso.
	for kind in SOUND_DEFS:
		_get_sound(kind)


static func sfx(tree: SceneTree, kind: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStreamWAV = _get_sound(kind)
	if stream == null or tree.current_scene == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch * randf_range(0.93, 1.07)
	tree.current_scene.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


static func muzzle_flash(tree: SceneTree, pos: Vector3) -> void:
	if tree.current_scene == null:
		return
	var flash := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.4)
	sphere.material = mat
	flash.mesh = sphere
	tree.current_scene.add_child(flash)
	flash.global_position = pos
	tree.create_timer(0.05, true, false, true).timeout.connect(flash.queue_free)


static func spark(tree: SceneTree, pos: Vector3) -> void:
	burst(tree, pos, Color(1.0, 0.85, 0.3), 5, 3.0, 0.07, 0.3)


static func death_burst(tree: SceneTree, pos: Vector3) -> void:
	burst(tree, pos, Color(1.0, 0.35, 0.1), 16, 4.5, 0.12, 0.6)


static func burst(tree: SceneTree, pos: Vector3, color: Color, amount: int, speed: float, size: float, life: float) -> void:
	if tree.current_scene == null:
		return
	var p := CPUParticles3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size, size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	box.material = mat
	p.mesh = box
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -9.0, 0.0)
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	tree.create_timer(life + 0.3, true, false, true).timeout.connect(p.queue_free)


static func _get_sound(kind: String) -> AudioStreamWAV:
	if not SOUND_DEFS.has(kind):
		return null
	if not _sounds.has(kind):
		var d: Array = SOUND_DEFS[kind]
		_sounds[kind] = _synth(d[0], d[1], d[2], d[3], d[4])
	return _sounds[kind]


static func _synth(duration: float, f0: float, f1: float, noise: float, volume: float) -> AudioStreamWAV:
	var rate: int = 22050
	var n: int = int(duration * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(n)
		phase += TAU * lerpf(f0, f1, t) / float(rate)
		var env: float = pow(1.0 - t, 2.0)
		var s: float = (sin(phase) * (1.0 - noise) + rng.randf_range(-1.0, 1.0) * noise) * env * volume
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
'@
Write-Lf "$root\scripts\fx\fx.gd" $fx
Write-Host "[fx.gd] escrito"

# ---------- camera_follow.gd (com tremor) ----------
$cam = @'
extends Node3D
# Camera lateral que segue o player, com tremor (add_shake) para dar impacto.
# Para ajustar o zoom: camera_distance (menor = mais perto).

@export var target: Node3D
@export var camera_height: float = 1.8
@export var camera_distance: float = 7.0
@export var follow_speed: float = 6.0
# deslocamento maximo do tremor (m) e velocidade com que ele some (por segundo)
@export var shake_max_offset: float = 0.4
@export var shake_decay: float = 3.0

var base_position: Vector3 = Vector3.ZERO
var trauma: float = 0.0


func _ready() -> void:
	add_to_group("camera_rig")
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node3D
	base_position = _desired_position() if target else global_position
	global_position = base_position


func add_shake(strength: float) -> void:
	trauma = minf(trauma + strength, 1.0)


func _desired_position() -> Vector3:
	var p := target.global_position
	return Vector3(p.x, p.y + camera_height, p.z + camera_distance)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	# delta real: bullet time e hit-stop (Engine.time_scale) nao devem pesar a camera.
	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	var t: float = 1.0 - exp(-follow_speed * real_delta)
	base_position = base_position.lerp(_desired_position(), t)

	var offset := Vector3.ZERO
	if trauma > 0.0:
		offset = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * trauma * shake_max_offset
		trauma = maxf(trauma - shake_decay * real_delta, 0.0)
	global_position = base_position + offset
'@
Write-Lf "$root\scripts\player\camera_follow.gd" $cam
Write-Host "[camera_follow.gd] reescrito com tremor"

# ---------- player.gd ----------
$pl = "$root\scripts\player\player.gd"

Apply-Patch 'player (warm_up)' $pl `
	"`tadd_to_group(`"player`")`n" `
	"`tadd_to_group(`"player`")`n`tFx.warm_up()`n" `
	'Fx.warm_up'

Apply-Patch 'player (regen)' $pl `
	"@export var special_regen_per_second: float = 4.0" `
	"@export var special_regen_per_second: float = 0.5" `
	'special_regen_per_second: float = 0.5'

Apply-Patch 'player (hit_stop var)' $pl `
	"var current_time_scale: float = 1.0`n" `
	"var current_time_scale: float = 1.0`n`n# Hit-stop: congela o tempo por instantes ao matar (medido em tempo real).`nvar hit_stop_until_ms: int = 0`n" `
	'hit_stop_until_ms: int'

Apply-Patch 'player (hit_stop func)' $pl `
	"func request_next_weapon() -> void:`n" `
	"func hit_stop(duration: float) -> void:`n`thit_stop_until_ms = maxi(hit_stop_until_ms, Time.get_ticks_msec() + int(duration * 1000.0))`n`n`nfunc request_next_weapon() -> void:`n" `
	'func hit_stop'

Apply-Patch 'player (hit_stop process)' $pl `
	"`tvar target_scale: float = bullet_time_scale if special_active else 1.0`n" `
	"`tif Time.get_ticks_msec() < hit_stop_until_ms:`n`t`tEngine.time_scale = 0.05`n`t`treturn`n`n`tvar target_scale: float = bullet_time_scale if special_active else 1.0`n" `
	'Engine.time_scale = 0.05'

Apply-Patch 'player (tiro fx)' $pl `
	"`tbullet.global_position = muzzle.global_position`n" `
	"`tbullet.global_position = muzzle.global_position`n`tFx.muzzle_flash(get_tree(), muzzle.global_position)`n`tFx.sfx(get_tree(), `"heavy`" if weapon.damage >= 3 else `"shot`", -8.0)`n`tFx.shake(get_tree(), 0.03 + 0.02 * weapon.damage)`n" `
	'Fx.muzzle_flash'

Apply-Patch 'player (especial fx)' $pl `
	"`t`t_spawn_bullet(current_weapon(), special_bounces, special_pierces)`n" `
	"`t`t_spawn_bullet(current_weapon(), special_bounces, special_pierces)`n`t`tFx.sfx(get_tree(), `"special`", -2.0)`n`t`tFx.shake(get_tree(), 0.4)`n" `
	'"special", -2.0'

Apply-Patch 'player (dano fx)' $pl `
	"`tcurrent_health -= amount`n" `
	"`tcurrent_health -= amount`n`tFx.sfx(get_tree(), `"hurt`", -2.0)`n`tFx.shake(get_tree(), 0.6)`n" `
	'"hurt"'

# ---------- bullet.gd ----------
Apply-Patch 'bullet (faisca)' "$root\scripts\bullet\bullet.gd" `
	"`t`tbody.take_damage(damage)`n" `
	"`t`tbody.take_damage(damage)`n`t`tFx.spark(get_tree(), global_position)`n`t`tFx.sfx(get_tree(), `"hit`", -10.0)`n" `
	'Fx.spark'

# ---------- enemy.gd ----------
$en = "$root\scripts\enemy\enemy.gd"

Apply-Patch 'enemy (recompensa de especial)' $en `
	"@export var special_reward: float = 0.0`n" `
	"@export var special_reward: float = 20.0`n" `
	'special_reward: float = 20.0'

Apply-Patch 'enemy (morte fx)' $en `
	"`tdead = true`n" `
	"`tdead = true`n`tFx.death_burst(get_tree(), Fx.center(self))`n`tFx.sfx(get_tree(), `"death`", -4.0)`n`tFx.shake(get_tree(), 0.25)`n`tif is_instance_valid(player) and player.has_method(`"hit_stop`"):`n`t`tplayer.hit_stop(0.05)`n" `
	'Fx.death_burst'

Apply-Patch 'enemy (som de tiro)' $en `
	"`tget_tree().current_scene.add_child(bullet)`n" `
	"`tget_tree().current_scene.add_child(bullet)`n`tFx.sfx(get_tree(), `"shot`", -14.0, 0.7)`n" `
	'"shot", -14.0'

# ---------- pickup.gd ----------
Apply-Patch 'pickup (som)' "$root\scripts\pickups\pickup.gd" `
	"`t`tif body.is_in_group(`"player`") and _collect(body):`n`t`t`tqueue_free()`n" `
	"`t`tif body.is_in_group(`"player`") and _collect(body):`n`t`t`tFx.sfx(get_tree(), `"pickup`", -6.0)`n`t`t`tqueue_free()`n" `
	'"pickup", -6.0'

Write-Host "Pronto. Abra o Godot e confira o painel Output."
