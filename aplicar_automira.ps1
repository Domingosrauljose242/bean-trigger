# aplicar_automira.ps1
# Liga a auto-mira em altura:
#  - scripts/player/auto_aim.gd   : helper (reescrito)
#  - scripts/bullet/bullet.gd     : novo set_aim_direction(Vector3)
#  - scripts/player/player.gd     : tiro normal e especial miram no inimigo mais proximo
#  - scripts/enemy/enemy_bullet.gd: aceita direcao com altura
#  - scripts/enemy/enemy.gd       : inimigo mira no player (dentro de um cone)
# Rodar na raiz do projeto, Godot FECHADO (ou -Force). Cada trecho e aplicado so se for
# encontrado exatamente como esperado; senao avisa e nao mexe naquele ficheiro.
param([switch]$Force)

$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
if (-not (Test-Path "$root\project.godot")) { throw "Rode este script na raiz do projeto." }
if ((Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue) -and -not $Force) { throw "Feche o Godot antes (ou use -Force)." }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$backup = Join-Path (Split-Path $root -Parent) "bean-trigger_backup_automira_$stamp"
New-Item -ItemType Directory -Path $backup | Out-Null
foreach ($f in 'scripts\player\player.gd', 'scripts\player\auto_aim.gd', 'scripts\bullet\bullet.gd', 'scripts\enemy\enemy.gd', 'scripts\enemy\enemy_bullet.gd') {
	if (Test-Path "$root\$f") { Copy-Item "$root\$f" "$backup\$(Split-Path $f -Leaf)" }
}
Write-Host "Backup em: $backup"

$utf8 = New-Object System.Text.UTF8Encoding($false)

function Read-Norm($p) { ([System.IO.File]::ReadAllText($p)) -replace "`r`n", "`n" }
function Write-Lf($p, $t) { [System.IO.File]::WriteAllText($p, ($t -replace "`r`n", "`n"), $utf8) }

function Apply-Patch($label, $path, $old, $new, $marker) {
	$src = Read-Norm $path
	if ($src.Contains($marker)) { Write-Host "[$label] ja aplicado."; return }
	if (-not $src.Contains($old)) { Write-Warning "[$label] trecho esperado nao encontrado. NAO aplicado."; return }
	Write-Lf $path $src.Replace($old, $new)
	Write-Host "[$label] ok"
}

# ---------- auto_aim.gd ----------
$aim = @'
class_name AutoAim
extends RefCounted
# Auto-mira leve em altura. Direcoes devolvidas sao Vector3 com z = 0.
# Sem alvo valido, devolve a direcao horizontal normal (facing, 0, 0).

# Centro do corpo: usa o CollisionShape3D filho; sem ele, 1 m acima da origem.
static func aim_point(body: Node3D) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D:
			return (child as Node3D).global_position
	return body.global_position + Vector3(0.0, 1.0, 0.0)


# Alvo valido = inimigo vivo, a frente, dentro do alcance e do cone de mira.
static func get_direction(tree: SceneTree, origin: Vector3, facing: float, max_range: float = 12.0, max_angle_deg: float = 35.0) -> Vector3:
	var fallback := Vector3(facing, 0.0, 0.0)
	var best := fallback
	var best_dist := INF
	for e in tree.get_nodes_in_group("enemy"):
		var n := e as Node3D
		if n == null or not is_instance_valid(n):
			continue
		if n.get("dead") == true:
			continue
		var to := aim_point(n) - origin
		to.z = 0.0
		if to.x * facing <= 0.0:
			continue
		var dist := to.length()
		if dist < 0.01 or dist > max_range:
			continue
		if rad_to_deg(fallback.angle_to(to)) > max_angle_deg:
			continue
		if dist < best_dist:
			best_dist = dist
			best = to.normalized()
	return best
'@
Write-Lf "$root\scripts\player\auto_aim.gd" $aim
Write-Host "[auto_aim.gd] escrito"

# ---------- bullet.gd ----------
Apply-Patch 'bullet.gd' "$root\scripts\bullet\bullet.gd" `
	"func set_initial_direction(dir: float) -> void:`n`tdirection = Vector3(dir, 0, 0)`n" `
	"func set_initial_direction(dir: float) -> void:`n`tdirection = Vector3(dir, 0, 0)`n`n`n# Direcao completa (com altura), usada pela auto-mira.`nfunc set_aim_direction(dir: Vector3) -> void:`n`tdirection = dir.normalized()`n" `
	'set_aim_direction'

# ---------- player.gd ----------
Apply-Patch 'player.gd (exports)' "$root\scripts\player\player.gd" `
	"@export_group(`"Armas`")`n" `
	"@export_group(`"Auto-mira`")`n@export var auto_aim_enabled: bool = true`n# alcance maximo (m) e abertura do cone (graus) para escolher alvo`n@export var auto_aim_range: float = 12.0`n@export var auto_aim_angle: float = 35.0`n`n@export_group(`"Armas`")`n" `
	'auto_aim_enabled'

Apply-Patch 'player.gd (tiro)' "$root\scripts\player\player.gd" `
	"`tbullet.set_initial_direction(1.0 if facing_right else -1.0)`n" `
	"`tvar facing: float = 1.0 if facing_right else -1.0`n`tvar aim_dir: Vector3 = Vector3(facing, 0.0, 0.0)`n`tif auto_aim_enabled:`n`t`taim_dir = AutoAim.get_direction(get_tree(), muzzle.global_position, facing, auto_aim_range, auto_aim_angle)`n`tbullet.set_aim_direction(aim_dir)`n" `
	'set_aim_direction'

# ---------- enemy_bullet.gd (reescrito, mesmo comportamento + altura) ----------
$eb = @'
extends Area3D

@export var bullet_speed: float = 14.0
# Direcao horizontal (compatibilidade): 1 direita, -1 esquerda.
var direction: float = 1.0
# Direcao completa com altura. Se definida, tem prioridade sobre "direction".
var aim: Vector3 = Vector3.ZERO
var lifetime: float = 3.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func set_aim_direction(dir: Vector3) -> void:
	aim = dir.normalized()

func _physics_process(delta: float) -> void:
	var dir: Vector3 = aim if aim != Vector3.ZERO else Vector3(direction, 0.0, 0.0)
	position += dir * bullet_speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		body.take_damage(1)
		queue_free()
'@
Write-Lf "$root\scripts\enemy\enemy_bullet.gd" $eb
Write-Host "[enemy_bullet.gd] escrito"

# ---------- enemy.gd ----------
$enemyPath = "$root\scripts\enemy\enemy.gd"

Apply-Patch 'enemy.gd (exports)' $enemyPath `
	"@export var bullet_scene: PackedScene`n" `
	"@export var bullet_scene: PackedScene`n# mira no player (com altura) quando ele esta a frente, dentro deste cone (graus)`n@export var aim_at_player: bool = true`n@export var aim_max_angle: float = 35.0`n" `
	'@export var aim_at_player'

Apply-Patch 'enemy.gd (tiro)' $enemyPath `
	"`tvar bullet := bullet_scene.instantiate()`n`tif bullet.has_method(`"set_initial_direction`"):`n`t`tbullet.set_initial_direction(facing)`n`telif `"direction`" in bullet:`n`t`tbullet.direction = facing`n`tget_tree().current_scene.add_child(bullet)`n`tvar y_off := 1.0`n`tif muzzle:`n`t`ty_off = muzzle.position.y`n`tbullet.global_position = global_position + Vector3(facing * muzzle_x, y_off, 0.0)`n" `
	"`tvar bullet := bullet_scene.instantiate()`n`tif `"direction`" in bullet:`n`t`tbullet.direction = facing`n`tget_tree().current_scene.add_child(bullet)`n`tvar y_off := 1.0`n`tif muzzle:`n`t`ty_off = muzzle.position.y`n`tvar spawn := global_position + Vector3(facing * muzzle_x, y_off, 0.0)`n`tbullet.global_position = spawn`n`tif bullet.has_method(`"set_aim_direction`"):`n`t`tbullet.set_aim_direction(_aim_direction(spawn))`n" `
	'set_aim_direction'

Apply-Patch 'enemy.gd (_aim_direction)' $enemyPath `
	"func take_damage(amount: int) -> void:`n" `
	"func _aim_direction(spawn: Vector3) -> Vector3:`n`tvar fallback := Vector3(facing, 0.0, 0.0)`n`tif not aim_at_player or not is_instance_valid(player):`n`t`treturn fallback`n`tvar to := AutoAim.aim_point(player) - spawn`n`tto.z = 0.0`n`tif to.x * facing <= 0.0 or to.length() < 0.01:`n`t`treturn fallback`n`tif rad_to_deg(fallback.angle_to(to)) > aim_max_angle:`n`t`treturn fallback`n`treturn to.normalized()`n`n`nfunc take_damage(amount: int) -> void:`n" `
	'func _aim_direction'

# add_special do player recebe int
$src = Read-Norm $enemyPath
if ($src.Contains('player.add_special(special_reward)')) {
	Write-Lf $enemyPath $src.Replace('player.add_special(special_reward)', 'player.add_special(int(special_reward))')
	Write-Host "[enemy.gd (add_special)] ok"
}

Write-Host "Pronto. Abra o Godot e confira o painel Output."
