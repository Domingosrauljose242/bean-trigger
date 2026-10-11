extends CanvasLayer

# Raio base do botao (igual ao CircleShape2D e a metade da textura de 128px).
const BTN_RADIUS: float = 64.0
const MARGIN: float = 48.0
const GAP: float = 24.0

@onready var player: CharacterBody3D = get_node("../Player")
@onready var left_button: TouchScreenButton = $LeftButton
@onready var right_button: TouchScreenButton = $RightButton
@onready var jump_button: TouchScreenButton = $JumpButton
@onready var shoot_button: TouchScreenButton = $ShootButton
@onready var special_button: TouchScreenButton = get_node_or_null("SpecialButton")
@onready var switch_button: TouchScreenButton = get_node_or_null("SwitchButton")

func _ready() -> void:
	left_button.pressed.connect(func(): player.set_move_direction(-1.0))
	left_button.released.connect(_update_move)
	right_button.pressed.connect(func(): player.set_move_direction(1.0))
	right_button.released.connect(_update_move)
	jump_button.pressed.connect(player.request_jump)

	# Tiro: enquanto segurar, o player dispara em rajada com a arma atual.
	shoot_button.pressed.connect(func(): player.touch_fire_held = true)
	shoot_button.released.connect(func(): player.touch_fire_held = false)

	# Especial: segurar ativa bullet time, soltar dispara (se a barra permitir).
	if special_button:
		special_button.pressed.connect(func(): player.touch_special_held = true)
		special_button.released.connect(func(): player.touch_special_held = false)

	# Trocar de arma: um toque passa para a proxima arma do arsenal.
	if switch_button:
		switch_button.pressed.connect(player.request_next_weapon)

	# TouchScreenButton e um Node2D (sem ancoras), entao reposicionamos os botoes
	# pelo tamanho real do ecra: assim ficam nos cantos em qualquer proporcao de telemovel.
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var floor_y: float = screen.y - MARGIN - BTN_RADIUS

	# Canto inferior esquerdo: setas.
	_place(left_button, Vector2(MARGIN + BTN_RADIUS, floor_y))
	_place(right_button, Vector2(MARGIN + BTN_RADIUS * 3.0 + GAP, floor_y))

	# Canto inferior direito: tiro (maior), salto ao lado, especial acima do tiro.
	var shoot_r: float = BTN_RADIUS * shoot_button.scale.x
	var shoot_c := Vector2(screen.x - MARGIN - shoot_r, screen.y - MARGIN - shoot_r)
	var jump_c := Vector2(shoot_c.x - shoot_r - BTN_RADIUS - GAP, floor_y)
	_place(shoot_button, shoot_c)
	_place(jump_button, jump_c)
	if special_button:
		_place(special_button, Vector2(shoot_c.x, shoot_c.y - shoot_r - BTN_RADIUS - GAP))
	# Trocar de arma fica acima do salto.
	if switch_button:
		_place(switch_button, Vector2(jump_c.x, jump_c.y - BTN_RADIUS * 2.0 - GAP))


func _place(button: TouchScreenButton, center: Vector2) -> void:
	# A textura do TouchScreenButton e desenhada a partir do canto superior esquerdo.
	button.position = center - Vector2(BTN_RADIUS, BTN_RADIUS) * button.scale


func _update_move() -> void:
	if left_button.is_pressed():
		player.set_move_direction(-1.0)
	elif right_button.is_pressed():
		player.set_move_direction(1.0)
	else:
		player.set_move_direction(0.0)
