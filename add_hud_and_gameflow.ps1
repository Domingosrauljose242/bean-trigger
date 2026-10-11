# =====================================================================
# Adiciona:
# 3) HUD basico (barra de vida do player, contador de inimigos)
# 4) Loop de jogo: condicao de vitoria (todos inimigos mortos) e
#    derrota (player morre), com tela de fim e botao de reiniciar
# 5) (consequencia do 3+4): GameManager que orquestra tudo
# Execute na raiz do projeto, com o Godot FECHADO.
# =====================================================================

$ErrorActionPreference = "Stop"

function Write-NoBom($path, $content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($path, $content, $utf8NoBom)
}

New-Item -ItemType Directory -Force -Path "scripts\game" | Out-Null
New-Item -ItemType Directory -Force -Path "scenes\ui" | Out-Null

# --- 1) game_manager.gd: conta inimigos, escuta morte do player, decide vitoria/derrota ---
Write-Host "Criando scripts/game/game_manager.gd..." -ForegroundColor Cyan

$gameManagerScript = @'
extends Node

# Centraliza o estado do nivel: contagem de inimigos vivos,
# vida do player (via sinais) e decide quando o jogo acaba.

signal enemy_count_changed(remaining: int)
signal game_over
signal game_won

var total_enemies: int = 0
var enemies_remaining: int = 0
var game_ended: bool = false

func _ready() -> void:
	# Aguarda um frame para garantir que toda a cena (Player, Enemies) ja existe
	await get_tree().process_frame
	_register_enemies()
	_connect_player()


func _register_enemies() -> void:
	var enemies = get_tree().get_nodes_in_group("enemy")
	total_enemies = enemies.size()
	enemies_remaining = total_enemies
	enemy_count_changed.emit(enemies_remaining)

	for enemy in enemies:
		# Cada enemy precisa emitir "tree_exited" quando morre (queue_free já faz isso)
		enemy.tree_exited.connect(_on_enemy_died)


func _connect_player() -> void:
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		players[0].died.connect(_on_player_died)


func _on_enemy_died() -> void:
	if game_ended:
		return
	enemies_remaining -= 1
	enemy_count_changed.emit(enemies_remaining)
	if enemies_remaining <= 0:
		game_ended = true
		game_won.emit()


func _on_player_died() -> void:
	if game_ended:
		return
	game_ended = true
	game_over.emit()


func restart_level() -> void:
	get_tree().reload_current_scene()
'@
Write-NoBom -path "scripts\game\game_manager.gd" -content $gameManagerScript

# --- 2) hud.gd: barra de vida + contador de inimigos + telas de fim ---
Write-Host "Criando scripts/ui/hud.gd..." -ForegroundColor Cyan

$hudScript = @'
extends CanvasLayer

@onready var health_bar: ProgressBar = $HealthBar
@onready var health_label: Label = $HealthBar/HealthLabel
@onready var enemy_label: Label = $EnemyLabel
@onready var end_panel: Panel = $EndPanel
@onready var end_label: Label = $EndPanel/EndLabel
@onready var restart_button: Button = $EndPanel/RestartButton

@onready var game_manager: Node = get_node("../GameManager")
@onready var player: CharacterBody3D = get_node("../Player")

func _ready() -> void:
	end_panel.visible = false

	player.health_changed.connect(_on_health_changed)
	game_manager.enemy_count_changed.connect(_on_enemy_count_changed)
	game_manager.game_over.connect(_on_game_over)
	game_manager.game_won.connect(_on_game_won)
	restart_button.pressed.connect(_on_restart_pressed)

	_on_health_changed(player.current_health, player.max_health)
	_on_enemy_count_changed(game_manager.enemies_remaining)


func _on_health_changed(current: int, max_hp: int) -> void:
	health_bar.max_value = max_hp
	health_bar.value = current
	health_label.text = "%d / %d" % [current, max_hp]


func _on_enemy_count_changed(remaining: int) -> void:
	enemy_label.text = "Inimigos: %d" % remaining


func _on_game_over() -> void:
	end_label.text = "Voce morreu"
	end_panel.visible = true


func _on_game_won() -> void:
	end_label.text = "Vitoria!"
	end_panel.visible = true


func _on_restart_pressed() -> void:
	game_manager.restart_level()
'@
Write-NoBom -path "scripts\ui\hud.gd" -content $hudScript

# --- 3) hud.tscn ---
Write-Host "Criando scenes/ui/hud.tscn..." -ForegroundColor Cyan

$hudTscn = @'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/ui/hud.gd" id="1"]

[node name="HUD" type="CanvasLayer"]
script = ExtResource("1")

[node name="HealthBar" type="ProgressBar" parent="."]
offset_left = 24.0
offset_top = 24.0
offset_right = 324.0
offset_bottom = 54.0
show_percentage = false

[node name="HealthLabel" type="Label" parent="HealthBar"]
layout_mode = 1
anchors_preset = 8
anchor_left = 0.5
anchor_top = 0.5
anchor_right = 0.5
anchor_bottom = 0.5
offset_left = -30.0
offset_top = -12.0
offset_right = 30.0
offset_bottom = 12.0
text = "5 / 5"
horizontal_alignment = 1
vertical_alignment = 1

[node name="EnemyLabel" type="Label" parent="."]
offset_left = 24.0
offset_top = 64.0
offset_right = 224.0
offset_bottom = 94.0
text = "Inimigos: 0"

[node name="EndPanel" type="Panel" parent="."]
anchors_preset = 8
anchor_left = 0.5
anchor_top = 0.5
anchor_right = 0.5
anchor_bottom = 0.5
offset_left = -160.0
offset_top = -90.0
offset_right = 160.0
offset_bottom = 90.0

[node name="EndLabel" type="Label" parent="EndPanel"]
layout_mode = 1
anchors_preset = 8
anchor_left = 0.5
anchor_top = 0.3
anchor_right = 0.5
anchor_bottom = 0.3
offset_left = -100.0
offset_top = -20.0
offset_right = 100.0
offset_bottom = 20.0
text = "Fim de jogo"
horizontal_alignment = 1
vertical_alignment = 1

[node name="RestartButton" type="Button" parent="EndPanel"]
layout_mode = 1
anchors_preset = 8
anchor_left = 0.5
anchor_top = 0.65
anchor_right = 0.5
anchor_bottom = 0.65
offset_left = -70.0
offset_top = -20.0
offset_right = 70.0
offset_bottom = 20.0
text = "Reiniciar"
'@
Write-NoBom -path "scenes\ui\hud.tscn" -content $hudTscn

# --- 4) game_manager.tscn (cena simples so com o script) ---
Write-Host "Criando scenes/game_manager.tscn..." -ForegroundColor Cyan

$gameManagerTscn = @'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/game/game_manager.gd" id="1"]

[node name="GameManager" type="Node"]
script = ExtResource("1")
'@
Write-NoBom -path "scenes\game_manager.tscn" -content $gameManagerTscn

# --- 5) Atualiza main.tscn para incluir GameManager e HUD ---
Write-Host "Atualizando scenes/levels/main.tscn (adicionando GameManager e HUD)..." -ForegroundColor Cyan

$mainTscn = @'
[gd_scene load_steps=10 format=3]

[ext_resource type="PackedScene" path="res://scenes/player/player.tscn" id="1"]
[ext_resource type="PackedScene" path="res://scenes/enemy/enemy.tscn" id="2"]
[ext_resource type="PackedScene" path="res://scenes/ui/touch_controls.tscn" id="3"]
[ext_resource type="PackedScene" path="res://scenes/game_manager.tscn" id="4"]
[ext_resource type="PackedScene" path="res://scenes/ui/hud.tscn" id="5"]
[ext_resource type="Script" path="res://scripts/player/camera_follow.gd" id="6"]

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
script = ExtResource("6")

[node name="Camera3D" type="Camera3D" parent="CameraRig"]
transform = Transform3D(1, 0, 0, 0, 0.9962, 0.0872, 0, -0.0872, 0.9962, 0, 2, 10)
current = true

[node name="Enemy" parent="." instance=ExtResource("2")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 6, 1, 0)

[node name="TouchControls" parent="." instance=ExtResource("3")]

[node name="GameManager" parent="." instance=ExtResource("4")]

[node name="HUD" parent="." instance=ExtResource("5")]

[connection signal="ready" from="CameraRig" to="CameraRig" method="_ready"]
'@
Write-NoBom -path "scenes\levels\main.tscn" -content $mainTscn

Write-Host ""
Write-Host "HUD e loop de jogo adicionados!" -ForegroundColor Green
Write-Host ""
Write-Host "O que foi criado:" -ForegroundColor Yellow
Write-Host "  - GameManager: conta inimigos vivos, escuta morte do player"
Write-Host "  - HUD: barra de vida, contador de inimigos, tela de fim com botao Reiniciar"
Write-Host "  - main.tscn atualizado com GameManager e HUD instanciados"
Write-Host ""
Write-Host "IMPORTANTE - acao manual necessaria no editor:" -ForegroundColor Red
Write-Host "  O CameraRig precisa ter o campo 'target' (Inspector) apontando para o" -ForegroundColor Red
Write-Host "  node Player. Clique no CameraRig, va ao Inspector, campo Target," -ForegroundColor Red
Write-Host "  arraste o node Player da arvore da cena para la." -ForegroundColor Red
Write-Host ""
Write-Host "Teste com Play (F5): mate o inimigo = tela de Vitoria." -ForegroundColor Yellow
Write-Host "Deixe o inimigo te matar = tela de 'Voce morreu'. Botao Reiniciar recarrega o nivel." -ForegroundColor Yellow
