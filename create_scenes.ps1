# =====================================================================
# Gera as cenas .tscn base (bullet, player, enemy) com nos, scripts
# anexados e formas primitivas de placeholder (capsula/esfera).
# Execute na raiz do projeto, com o Godot FECHADO.
# Depois abra o Godot normalmente - ele vai importar esses .tscn.
# =====================================================================

$ErrorActionPreference = "Stop"

function Write-NoBom($path, $content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($path, $content, $utf8NoBom)
}

Write-Host "Criando scenes/bullet/bullet.tscn..." -ForegroundColor Cyan

$bulletTscn = @'
[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/bullet/bullet.gd" id="1"]

[sub_resource type="SphereShape3D" id="SphereShape3D_1"]
radius = 0.1

[sub_resource type="SphereMesh" id="SphereMesh_1"]
radius = 0.1
height = 0.2

[node name="Bullet" type="Area3D"]
script = ExtResource("1")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
shape = SubResource("SphereShape3D_1")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
mesh = SubResource("SphereMesh_1")
'@
Write-NoBom -path "scenes\bullet\bullet.tscn" -content $bulletTscn

Write-Host "Criando scenes/player/player.tscn..." -ForegroundColor Cyan

$playerTscn = @'
[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/player/player.gd" id="1"]

[sub_resource type="CapsuleShape3D" id="CapsuleShape3D_1"]
radius = 0.4
height = 1.8

[sub_resource type="CapsuleMesh" id="CapsuleMesh_1"]
radius = 0.4
height = 1.8

[node name="Player" type="CharacterBody3D"]
script = ExtResource("1")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
shape = SubResource("CapsuleShape3D_1")

[node name="Model" type="Node3D" parent="."]

[node name="MeshInstance3D" type="MeshInstance3D" parent="Model"]
mesh = SubResource("CapsuleMesh_1")

[node name="Muzzle" type="Marker3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.5, 0.9, 0)
'@
Write-NoBom -path "scenes\player\player.tscn" -content $playerTscn

Write-Host "Criando scenes/enemy/enemy.tscn..." -ForegroundColor Cyan

$enemyTscn = @'
[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/enemy/enemy.gd" id="1"]

[sub_resource type="CapsuleShape3D" id="CapsuleShape3D_1"]
radius = 0.4
height = 1.8

[sub_resource type="CapsuleMesh" id="CapsuleMesh_1"]
radius = 0.4
height = 1.8

[node name="Enemy" type="CharacterBody3D"]
script = ExtResource("1")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
shape = SubResource("CapsuleShape3D_1")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
mesh = SubResource("CapsuleMesh_1")
'@
Write-NoBom -path "scenes\enemy\enemy.tscn" -content $enemyTscn

Write-Host ""
Write-Host "Cenas criadas com sucesso!" -ForegroundColor Green
Write-Host "  scenes/bullet/bullet.tscn"
Write-Host "  scenes/player/player.tscn"
Write-Host "  scenes/enemy/enemy.tscn"
Write-Host ""
Write-Host "Abra o Godot agora e os erros de preload devem desaparecer." -ForegroundColor Yellow
Write-Host "Falta ainda: criar a cena principal (level) que instancia Player, Enemy e TouchControls." -ForegroundColor Yellow
