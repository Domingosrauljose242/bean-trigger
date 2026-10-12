# aplicar_cenario_teste.ps1  (pacote 13)
# Cria scenes/levels/test_arena.tscn (arena pequena de teste) e instancia-a no main.tscn.
# Nao mexe em scripts. Fechar o Godot antes (ou usar -Force).
param(
	[string]$ProjectPath = (Get-Location).Path,
	[switch]$Force
)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Read-Lf([string]$path) { return ([System.IO.File]::ReadAllText($path)).Replace("`r`n", "`n") }
function Write-Lf([string]$path, [string]$text) { [System.IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8) }
function Lf([string]$s) { return $s.Replace("`r`n", "`n") }

if (-not $Force) {
	$g = Get-Process | Where-Object { $_.ProcessName -like 'Godot*' }
	if ($g) { Write-Error 'Feche o Godot antes de aplicar (ou use -Force).'; exit 1 }
}

$mainPath  = Join-Path $ProjectPath 'scenes/levels/main.tscn'
$arenaPath = Join-Path $ProjectPath 'scenes/levels/test_arena.tscn'
if (-not (Test-Path $mainPath)) { Write-Error "Ficheiro nao encontrado: $mainPath"; exit 1 }

# todos os recursos que a arena usa precisam existir
$needed = @(
	'res://scenes/enemy/variants/enemy_gunner.tscn',
	'res://scenes/enemy/variants/enemy_rusher.tscn',
	'res://scenes/enemy/variants/enemy_sentinel.tscn',
	'res://scenes/enemy/variants/enemy_grenadier.tscn',
	'res://scenes/props/barrel.tscn',
	'res://scenes/pickups/health_pickup.tscn',
	'res://scenes/pickups/ammo_pickup.tscn',
	'res://scenes/pickups/explosive_pickup.tscn',
	'res://scenes/weapons/weapon_pickup.tscn',
	'res://resources/weapons/magnum.tres',
	'res://resources/weapons/metralhadora.tres'
)
$absent = @()
foreach ($r in $needed) {
	if ($r -ne 'res://scenes/levels/test_arena.tscn') {
		$f = Join-Path $ProjectPath ($r.Substring(6))
		if (-not (Test-Path $f)) { $absent += $r }
	}
}
if ($absent.Count -gt 0) {
	Write-Warning 'Faltam ficheiros que a arena usa. NADA foi alterado:'
	$absent | ForEach-Object { Write-Warning "  - $_" }
	exit 1
}

$arena = Lf (@'
[gd_scene format=3]

[ext_resource type="PackedScene" path="res://scenes/enemy/variants/enemy_gunner.tscn" id="gunner"]
[ext_resource type="PackedScene" path="res://scenes/enemy/variants/enemy_rusher.tscn" id="rusher"]
[ext_resource type="PackedScene" path="res://scenes/enemy/variants/enemy_sentinel.tscn" id="sentinel"]
[ext_resource type="PackedScene" path="res://scenes/enemy/variants/enemy_grenadier.tscn" id="grenadier"]
[ext_resource type="PackedScene" path="res://scenes/props/barrel.tscn" id="barrel"]
[ext_resource type="PackedScene" path="res://scenes/pickups/health_pickup.tscn" id="health"]
[ext_resource type="PackedScene" path="res://scenes/pickups/ammo_pickup.tscn" id="ammo"]
[ext_resource type="PackedScene" path="res://scenes/pickups/explosive_pickup.tscn" id="explosive"]
[ext_resource type="PackedScene" path="res://scenes/weapons/weapon_pickup.tscn" id="wpickup"]
[ext_resource type="Resource" path="res://resources/weapons/magnum.tres" id="magnum"]
[ext_resource type="Resource" path="res://resources/weapons/metralhadora.tres" id="smg"]

[sub_resource type="StandardMaterial3D" id="Mat_plat"]
albedo_color = Color(0.12, 0.12, 0.18, 1)

[sub_resource type="StandardMaterial3D" id="Mat_wall"]
albedo_color = Color(0.35, 0.22, 0.5, 1)

[sub_resource type="StandardMaterial3D" id="Mat_roof"]
albedo_color = Color(0.2, 0.45, 0.5, 1)

[sub_resource type="BoxShape3D" id="Shape_1"]
size = Vector3(4, 1.2, 6)

[sub_resource type="BoxMesh" id="Mesh_1"]
material = SubResource("Mat_plat")
size = Vector3(4, 1.2, 6)

[sub_resource type="BoxShape3D" id="Shape_2"]
size = Vector3(4, 0.4, 6)

[sub_resource type="BoxMesh" id="Mesh_2"]
material = SubResource("Mat_plat")
size = Vector3(4, 0.4, 6)

[sub_resource type="BoxShape3D" id="Shape_3"]
size = Vector3(4, 0.4, 6)

[sub_resource type="BoxMesh" id="Mesh_3"]
material = SubResource("Mat_plat")
size = Vector3(4, 0.4, 6)

[sub_resource type="BoxShape3D" id="Shape_4"]
size = Vector3(0.5, 8, 6)

[sub_resource type="BoxMesh" id="Mesh_4"]
material = SubResource("Mat_wall")
size = Vector3(0.5, 8, 6)

[sub_resource type="BoxShape3D" id="Shape_5"]
size = Vector3(0.5, 8, 6)

[sub_resource type="BoxMesh" id="Mesh_5"]
material = SubResource("Mat_wall")
size = Vector3(0.5, 8, 6)

[sub_resource type="BoxShape3D" id="Shape_6"]
size = Vector3(0.5, 3.5, 6)

[sub_resource type="BoxMesh" id="Mesh_6"]
material = SubResource("Mat_wall")
size = Vector3(0.5, 3.5, 6)

[sub_resource type="BoxShape3D" id="Shape_7"]
size = Vector3(9, 0.4, 6)

[sub_resource type="BoxMesh" id="Mesh_7"]
material = SubResource("Mat_roof")
size = Vector3(9, 0.4, 6)

[node name="TestArena" type="Node3D"]

[node name="PlatP1" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -8, 0.6, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="PlatP1"]
shape = SubResource("Shape_1")

[node name="MeshInstance3D" type="MeshInstance3D" parent="PlatP1"]
mesh = SubResource("Mesh_1")

[node name="PlatP2" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -2.0, 2.4, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="PlatP2"]
shape = SubResource("Shape_2")

[node name="MeshInstance3D" type="MeshInstance3D" parent="PlatP2"]
mesh = SubResource("Mesh_2")

[node name="PlatP3" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 4.0, 3.8, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="PlatP3"]
shape = SubResource("Shape_3")

[node name="MeshInstance3D" type="MeshInstance3D" parent="PlatP3"]
mesh = SubResource("Mesh_3")

[node name="WallLeft" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -15, 4.0, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="WallLeft"]
shape = SubResource("Shape_4")

[node name="MeshInstance3D" type="MeshInstance3D" parent="WallLeft"]
mesh = SubResource("Mesh_4")

[node name="WallRight" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 18, 4.0, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="WallRight"]
shape = SubResource("Shape_5")

[node name="MeshInstance3D" type="MeshInstance3D" parent="WallRight"]
mesh = SubResource("Mesh_5")

[node name="CoverWall" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 12, 1.75, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="CoverWall"]
shape = SubResource("Shape_6")

[node name="MeshInstance3D" type="MeshInstance3D" parent="CoverWall"]
mesh = SubResource("Mesh_6")

[node name="Roof" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 13, 8.2, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="Roof"]
shape = SubResource("Shape_7")

[node name="MeshInstance3D" type="MeshInstance3D" parent="Roof"]
mesh = SubResource("Mesh_7")

[node name="EnemyGunnerP2" parent="." instance=ExtResource("gunner")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -2, 3.6, 0)

[node name="EnemyGrenadierP3" parent="." instance=ExtResource("grenadier")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 4, 5.0, 0)

[node name="EnemyRusher" parent="." instance=ExtResource("rusher")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 10.5, 1, 0)

[node name="EnemySentinelFloor" parent="." instance=ExtResource("sentinel")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 8, 1, 0)

[node name="EnemyGunnerBehindCover" parent="." instance=ExtResource("gunner")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 14, 1, 0)

[node name="BarrelBehindCover" parent="." instance=ExtResource("barrel")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 16, 1, 0)

[node name="BarrelP1" parent="." instance=ExtResource("barrel")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -8, 2.2, 0)

[node name="HealthP1" parent="." instance=ExtResource("health")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -6.8, 1.9, 0)

[node name="AmmoP2" parent="." instance=ExtResource("ammo")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -3.2, 3.3, 0)

[node name="DynamiteP3" parent="." instance=ExtResource("explosive")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 2.8, 4.7, 0)

[node name="MagnumPickup" parent="." instance=ExtResource("wpickup")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -12, 1.0, 0)
weapon = ExtResource("magnum")

[node name="SmgPickup" parent="." instance=ExtResource("wpickup")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -13.3, 1.0, 0)
weapon = ExtResource("smg")

'@) + "`n"

$patches = @(
	@{ Name = 'ext_resource'; Old = (Lf (@'
[ext_resource type="Script" path="res://scripts/fx/warmup.gd" id="warmup_script"]
'@)) + "`n"; New = (Lf (@'
[ext_resource type="Script" path="res://scripts/fx/warmup.gd" id="warmup_script"]
[ext_resource type="PackedScene" path="res://scenes/levels/test_arena.tscn" id="arena_test"]
'@)) + "`n" }

	@{ Name = 'no'; Old = (Lf (@'
[node name="Warmup" type="Node" parent="."]
'@)) + "`n"; New = (Lf (@'
[node name="TestArena" parent="." instance=ExtResource("arena_test")]

[node name="Warmup" type="Node" parent="."]
'@)) + "`n" }

)

$main = Read-Lf $mainPath
if ($main.Contains('test_arena')) {
	Write-Host 'main.tscn ja instancia a arena. So o ficheiro da arena sera reescrito.'
	Write-Lf $arenaPath $arena
	Write-Host 'Atualizado: scenes/levels/test_arena.tscn'
	exit 0
}
$missing = @()
foreach ($p in $patches) {
	$count = ([regex]::Matches($main, [regex]::Escape($p.Old))).Count
	if ($count -ne 1) { $missing += ("{0} (encontrado {1}x)" -f $p.Name, $count) }
}
if ($missing.Count -gt 0) {
	Write-Warning 'Trechos nao encontrados exatamente uma vez no main.tscn. NADA foi alterado:'
	$missing | ForEach-Object { Write-Warning "  - $_" }
	exit 1
}
$parent = Split-Path -Parent (Resolve-Path $ProjectPath)
$name = Split-Path -Leaf (Resolve-Path $ProjectPath)
$backup = Join-Path $parent ("{0}_backup_cenario_teste_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item $mainPath (Join-Path $backup 'main.tscn')
foreach ($p in $patches) {
	$i = $main.IndexOf($p.Old)
	$main = $main.Substring(0, $i) + $p.New + $main.Substring($i + $p.Old.Length)
}
Write-Lf $arenaPath $arena
Write-Lf $mainPath $main
Write-Host "Criado: scenes/levels/test_arena.tscn"
Write-Host "main.tscn atualizado. Backup em: $backup"
Write-Host ''
Write-Host 'Feito. Abra o Godot e confira o painel Output. O Enemy e o Barrel antigos do main continuam la; pode apagar.'
