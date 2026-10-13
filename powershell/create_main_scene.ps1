# =====================================================================
# Gera a cena principal (main.tscn) que junta Player, Enemy, chao e
# os controles de toque (TouchControls), alem da cena touch_controls.tscn.
# Execute na raiz do projeto, com o Godot FECHADO.
# =====================================================================

$ErrorActionPreference = "Stop"

function Write-NoBom($path, $content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($path, $content, $utf8NoBom)
}

Write-Host "Criando scenes/ui/touch_controls.tscn..." -ForegroundColor Cyan

$touchTscn = @'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/ui/touch_controls.gd" id="1"]

[node name="TouchControls" type="CanvasLayer"]
script = ExtResource("1")

[node name="LeftButton" type="TouchScreenButton" parent="."]
position = Vector2(80, 520)
shape = SubResource("CircleShape2D_left")

[node name="RightButton" type="TouchScreenButton" parent="."]
position = Vector2(220, 520)
shape = SubResource("CircleShape2D_right")

[node name="JumpButton" type="TouchScreenButton" parent="."]
position = Vector2(950, 520)
shape = SubResource("CircleShape2D_jump")

[node name="ShootButton" type="TouchScreenButton" parent="."]
position = Vector2(1090, 440)
shape = SubResource("CircleShape2D_shoot")
'@

# Nota: TouchScreenButton precisa de uma CircleShape2D como "shape".
# Vamos gerar a versao completa com os sub_resources corretamente declarados.
$touchTscnFull = @'
[gd_scene load_steps=6 format=3]

[ext_resource type="Script" path="res://scripts/ui/touch_controls.gd" id="1"]

[sub_resource type="CircleShape2D" id="CircleShape2D_left"]
radius = 60.0

[sub_resource type="CircleShape2D" id="CircleShape2D_right"]
radius = 60.0

[sub_resource type="CircleShape2D" id="CircleShape2D_jump"]
radius = 60.0

[sub_resource type="CircleShape2D" id="CircleShape2D_shoot"]
radius = 70.0

[node name="TouchControls" type="CanvasLayer"]
script = ExtResource("1")

[node name="LeftButton" type="TouchScreenButton" parent="."]
position = Vector2(80, 520)
shape = SubResource("CircleShape2D_left")

[node name="RightButton" type="TouchScreenButton" parent="."]
position = Vector2(220, 520)
shape = SubResource("CircleShape2D_right")

[node name="JumpButton" type="TouchScreenButton" parent="."]
position = Vector2(950, 520)
shape = SubResource("CircleShape2D_jump")

[node name="ShootButton" type="TouchScreenButton" parent="."]
position = Vector2(1090, 440)
shape = SubResource("CircleShape2D_shoot")
'@
Write-NoBom -path "scenes\ui\touch_controls.tscn" -content $touchTscnFull

Write-Host "Criando scenes/levels/main.tscn..." -ForegroundColor Cyan

$mainTscn = @'
[gd_scene load_steps=8 format=3]

[ext_resource type="PackedScene" path="res://scenes/player/player.tscn" id="1"]
[ext_resource type="PackedScene" path="res://scenes/enemy/enemy.tscn" id="2"]
[ext_resource type="PackedScene" path="res://scenes/ui/touch_controls.tscn" id="3"]

[sub_resource type="BoxShape3D" id="BoxShape3D_floor"]
size = Vector3(40, 1, 6)

[sub_resource type="BoxMesh" id="BoxMesh_floor"]
size = Vector3(40, 1, 6)

[sub_resource type="Environment" id="Environment_1"]
background_mode = 1
background_color = Color(0.35, 0.25, 0.45, 1)
ambient_light_source = 2
ambient_light_color = Color(1, 1, 1, 1)
ambient_light_energy = 0.6

[node name="Main" type="Node3D"]

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("Environment_1")

[node name="DirectionalLight3D" type="DirectionalLight3D" parent="."]
transform = Transform3D(0.8, -0.5, 0.33, 0, 0.55, 0.83, -0.6, -0.66, 0.44, 0, 5, 0)
shadow_enabled = true

[node name="Floor" type="StaticBody3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.5, 0)

[node name="CollisionShape3D" type="CollisionShape3D" parent="Floor"]
shape = SubResource("BoxShape3D_floor")

[node name="MeshInstance3D" type="MeshInstance3D" parent="Floor"]
mesh = SubResource("BoxMesh_floor")

[node name="Player" parent="." instance=ExtResource("1")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -5, 1, 0)

[node name="CameraRig" type="Node3D" parent="."]
script = null

[node name="Camera3D" type="Camera3D" parent="CameraRig"]
transform = Transform3D(1, 0, 0, 0, 0.9962, 0.0872, 0, -0.0872, 0.9962, 0, 2, 10)
current = true

[node name="Enemy" parent="." instance=ExtResource("2")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 6, 1, 0)

[node name="TouchControls" parent="." instance=ExtResource("3")]
'@
Write-NoBom -path "scenes\levels\main.tscn" -content $mainTscn

Write-Host ""
Write-Host "Cena principal criada!" -ForegroundColor Green
Write-Host "  scenes/ui/touch_controls.tscn"
Write-Host "  scenes/levels/main.tscn"
Write-Host ""
Write-Host "IMPORTANTE: apos abrir o projeto, va em Projeto > Configuracoes do Projeto" -ForegroundColor Yellow
Write-Host "  > aba Aplicativo > Execucao > Cena Principal, e selecione scenes/levels/main.tscn" -ForegroundColor Yellow
Write-Host ""
Write-Host "O CameraRig precisa do script camera_follow.gd anexado manualmente no editor," -ForegroundColor Yellow
Write-Host "com o campo 'target' apontando para o node Player. Isso o .tscn nao faz sozinho" -ForegroundColor Yellow
Write-Host "com seguranca (precisa da referencia de node resolvida no editor)." -ForegroundColor Yellow
