# aplicar_variantes_automira.ps1
# 1) Adiciona @export tint ao enemy.gd (para distinguir variantes visualmente)
# 2) Cria 3 variantes de inimigo (cenas herdadas de enemy.tscn) em scenes/enemy/variants/
# 3) Cria scripts/player/auto_aim.gd (helper de auto-mira, ainda NAO ligado ao player/bala)
# Rodar na raiz do projeto, com o Godot FECHADO (ou -Force). Exige que aplicar_ia_inimigo.ps1 ja tenha rodado.
param([switch]$Force)

$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
if (-not (Test-Path "$root\project.godot")) { throw "Rode este script na raiz do projeto." }
if ((Get-Process -Name 'Godot*' -ErrorAction SilentlyContinue) -and -not $Force) { throw "Feche o Godot antes (ou use -Force)." }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$backup = Join-Path (Split-Path $root -Parent) "bean-trigger_backup_variantes_$stamp"
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item "$root\scripts\enemy\enemy.gd" "$backup\enemy.gd"
Write-Host "Backup em: $backup"

$utf8 = New-Object System.Text.UTF8Encoding($false)

# ---------- 1) patch do enemy.gd ----------
$path = "$root\scripts\enemy\enemy.gd"
$src = ([System.IO.File]::ReadAllText($path)) -replace "`r`n", "`n"

if ($src.Contains('export var tint')) {
	Write-Host "enemy.gd ja tem tint, pulando."
} else {
	$oldExport = "@export var bullet_scene: PackedScene`n"
	$newExport = "@export var bullet_scene: PackedScene`n# cor da variante (alfa 0 = usa o material original)`n@export var tint: Color = Color(0, 0, 0, 0)`n"
	$oldMesh = "`tif mesh:`n`t`toriginal_override = mesh.material_override`n"
	$newMesh = "`tif mesh and tint.a > 0.0:`n`t`tvar tint_mat := StandardMaterial3D.new()`n`t`ttint_mat.albedo_color = tint`n`t`tmesh.material_override = tint_mat`n`tif mesh:`n`t`toriginal_override = mesh.material_override`n"
	if ($src.Contains($oldExport) -and $src.Contains($oldMesh)) {
		$src = $src.Replace($oldExport, $newExport).Replace($oldMesh, $newMesh)
		[System.IO.File]::WriteAllText($path, $src, $utf8)
		Write-Host "enemy.gd: campo tint adicionado."
	} else {
		Write-Warning "enemy.gd foi editado e nao bate com o esperado. Nao apliquei o tint (as variantes sem cor continuam a funcionar apos remover a linha 'tint' das cenas)."
	}
}

# ---------- 2) variantes ----------
$varDir = "$root\scenes\enemy\variants"
New-Item -ItemType Directory -Force -Path $varDir | Out-Null

function New-Variant($file, $name, $props) {
	$text = "[gd_scene load_steps=2 format=3]`n`n"
	$text += "[ext_resource type=`"PackedScene`" path=`"res://scenes/enemy/enemy.tscn`" id=`"1_enemy`"]`n`n"
	$text += "[node name=`"$name`" instance=ExtResource(`"1_enemy`")]`n"
	foreach ($line in $props) { $text += "$line`n" }
	[System.IO.File]::WriteAllText("$varDir\$file", $text, $utf8)
	Write-Host "Criado: scenes/enemy/variants/$file"
}

# Atirador: parado, rajada de 3, longo alcance, pouca vida
New-Variant 'enemy_gunner.tscn' 'EnemyGunner' @(
	'max_health = 2', 'move_speed = 0.0', 'vision_range = 12.0', 'attack_range = 11.0',
	'burst_count = 3', 'burst_interval = 0.15', 'fire_cooldown = 2.2', 'reaction_time = 0.5',
	'tint = Color(0.35, 0.05, 0.05, 1)'
)

# Perseguidor: rapido, aproxima-se muito, tiro unico frequente
New-Variant 'enemy_rusher.tscn' 'EnemyRusher' @(
	'max_health = 2', 'move_speed = 4.5', 'vision_range = 9.0', 'attack_range = 5.0',
	'preferred_range = 2.5', 'range_tolerance = 1.0', 'burst_count = 1', 'fire_cooldown = 0.9',
	'reaction_time = 0.25', 'tint = Color(0.05, 0.15, 0.4, 1)'
)

# Sentinela: patrulha, aguenta mais, rajada de 2
New-Variant 'enemy_sentinel.tscn' 'EnemySentinel' @(
	'max_health = 4', 'move_speed = 2.0', 'patrol_distance = 4.0', 'burst_count = 2',
	'burst_interval = 0.2', 'fire_cooldown = 1.6', 'tint = Color(0.05, 0.3, 0.12, 1)'
)

# ---------- 3) helper de auto-mira ----------
$aim = @'
class_name AutoAim
extends RefCounted
# Auto-mira leve em altura. Devolve a direcao do tiro (Vector3, z = 0).
# Sem alvo valido, devolve a direcao horizontal normal (facing, 0, 0).
# Alvo valido = inimigo vivo, a frente, dentro do alcance e do cone de mira.

static func get_direction(tree: SceneTree, origin: Vector3, facing: float, max_range: float = 12.0, max_angle_deg: float = 35.0) -> Vector3:
	var fallback := Vector3(facing, 0.0, 0.0)
	var best := fallback
	var best_dist := INF
	for e in tree.get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not (e is Node3D):
			continue
		if e.get("dead") == true:
			continue
		var target: Vector3 = e.global_position + Vector3(0.0, 1.0, 0.0)
		var to := target - origin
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
[System.IO.File]::WriteAllText("$root\scripts\player\auto_aim.gd", ($aim -replace "`r`n", "`n"), $utf8)
Write-Host "Criado: scripts/player/auto_aim.gd"

Write-Host "Pronto. Abra o Godot e confira o painel Output."
