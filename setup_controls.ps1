# =====================================================================
# 1) Substitui scripts/player/player.gd pela versao com suporte a
#    teclado (WASD/setas) + touch (Android) ao mesmo tempo.
# 2) Adiciona as Input Actions (move_left, move_right, jump, shoot)
#    ao final do project.godot, mapeadas para WASD/setas/espaco/clique.
# Execute na raiz do projeto, com o Godot FECHADO.
# =====================================================================

$ErrorActionPreference = "Stop"

function Write-NoBom($path, $content) {
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($path, $content, $utf8NoBom)
}

# --- 1) Atualiza player.gd ---
Write-Host "Atualizando scripts/player/player.gd..." -ForegroundColor Cyan

$playerScript = @'
extends CharacterBody3D

@export var speed: float = 6.0
@export var jump_velocity: float = 8.0
@export var gravity: float = 20.0
@export var locked_z: float = 0.0

@onready var muzzle: Marker3D = $Muzzle
@onready var model: Node3D = $Model

var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")

var touch_direction: float = 0.0
var jump_pressed: bool = false
var shoot_pressed: bool = false
var facing_right: bool = true

func _physics_process(delta: float) -> void:
	var keyboard_direction: float = Input.get_axis("move_left", "move_right")
	var move_direction: float = clamp(keyboard_direction + touch_direction, -1.0, 1.0)

	if not is_on_floor():
		velocity.y -= gravity * delta

	if (jump_pressed or Input.is_action_just_pressed("jump")) and is_on_floor():
		velocity.y = jump_velocity
	jump_pressed = false

	if shoot_pressed or Input.is_action_just_pressed("shoot"):
		shoot()
	shoot_pressed = false

	velocity.x = move_direction * speed
	velocity.z = (locked_z - position.z) * 10.0

	if move_direction > 0:
		facing_right = true
		model.rotation.y = PI / 2
	elif move_direction < 0:
		facing_right = false
		model.rotation.y = -PI / 2

	move_and_slide()


func shoot() -> void:
	var bullet = bullet_scene.instantiate()
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position
	bullet.direction = 1 if facing_right else -1


func set_move_direction(dir: float) -> void:
	touch_direction = dir

func request_jump() -> void:
	jump_pressed = true

func request_shoot() -> void:
	shoot_pressed = true
'@
Write-NoBom -path "scripts\player\player.gd" -content $playerScript

# --- 2) Atualiza touch_controls.gd para usar request_shoot (em vez de shoot direto) ---
Write-Host "Atualizando scripts/ui/touch_controls.gd..." -ForegroundColor Cyan

$touchScript = @'
extends CanvasLayer

@onready var player: CharacterBody3D = get_node("../Player")
@onready var left_button: TouchScreenButton = $LeftButton
@onready var right_button: TouchScreenButton = $RightButton
@onready var jump_button: TouchScreenButton = $JumpButton
@onready var shoot_button: TouchScreenButton = $ShootButton

func _ready() -> void:
	left_button.pressed.connect(func(): player.set_move_direction(-1.0))
	left_button.released.connect(_update_move)
	right_button.pressed.connect(func(): player.set_move_direction(1.0))
	right_button.released.connect(_update_move)
	jump_button.pressed.connect(player.request_jump)
	shoot_button.pressed.connect(player.request_shoot)

func _update_move() -> void:
	if left_button.is_pressed():
		player.set_move_direction(-1.0)
	elif right_button.is_pressed():
		player.set_move_direction(1.0)
	else:
		player.set_move_direction(0.0)
'@
Write-NoBom -path "scripts\ui\touch_controls.gd" -content $touchScript

# --- 3) Adiciona Input Actions ao project.godot ---
Write-Host "Configurando Input Actions no project.godot..." -ForegroundColor Cyan

$projectGodotPath = "project.godot"

if (-not (Test-Path $projectGodotPath)) {
    Write-Host "ERRO: project.godot nao encontrado nesta pasta. Rode o script na raiz do projeto." -ForegroundColor Red
    exit 1
}

$inputBlock = @'

[input]

move_left={
"deadzone": 0.2,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":65,"key_label":0,"unicode":0,"location":0,"echo":false,"script":null)
, Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":4194319,"key_label":0,"unicode":0,"location":0,"echo":false,"script":null)
]
}
move_right={
"deadzone": 0.2,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":68,"key_label":0,"unicode":0,"location":0,"echo":false,"script":null)
, Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":4194321,"key_label":0,"unicode":0,"location":0,"echo":false,"script":null)
]
}
jump={
"deadzone": 0.2,
"events": [Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":87,"key_label":0,"unicode":0,"location":0,"echo":false,"script":null)
, Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":4194320,"key_label":0,"unicode":0,"location":0,"echo":false,"script":null)
, Object(InputEventKey,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"pressed":false,"keycode":0,"physical_keycode":32,"key_label":0,"unicode":0,"location":0,"echo":false,"script":null)
]
}
shoot={
"deadzone": 0.2,
"events": [Object(InputEventMouseButton,"resource_local_to_scene":false,"resource_name":"","device":-1,"window_id":0,"alt_pressed":false,"shift_pressed":false,"ctrl_pressed":false,"meta_pressed":false,"button_mask":1,"position":Vector2(0, 0),"global_position":Vector2(0, 0),"factor":1.0,"button_index":1,"canceled":false,"pressed":false,"double_click":false,"script":null)
]
}
'@

$currentContent = Get-Content -Path $projectGodotPath -Raw

if ($currentContent -match '\[input\]') {
    Write-Host "Secao [input] ja existe no project.godot - pulei para evitar duplicar." -ForegroundColor Yellow
    Write-Host "Se quiser recriar, remova manualmente a secao [input] antiga primeiro." -ForegroundColor Yellow
} else {
    Add-Content -Path $projectGodotPath -Value $inputBlock -Encoding UTF8
    Write-Host "Input Actions adicionadas ao project.godot" -ForegroundColor Green
}

Write-Host ""
Write-Host "Controles configurados:" -ForegroundColor Green
Write-Host "  move_left  -> A / Seta esquerda"
Write-Host "  move_right -> D / Seta direita"
Write-Host "  jump       -> W / Seta cima / Espaco"
Write-Host "  shoot      -> Clique esquerdo do mouse"
Write-Host ""
Write-Host "Touch (Android) continua funcionando normalmente pelos botoes virtuais." -ForegroundColor Green
Write-Host "Abra o Godot e teste com Play (F5 ou botao de play)." -ForegroundColor Yellow
