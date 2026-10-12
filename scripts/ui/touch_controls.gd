extends CanvasLayer

# Raio base do botao (igual ao CircleShape2D e a metade da textura de 128px).
const BTN_RADIUS: float = 64.0
const MARGIN: float = 48.0
const GAP: float = 24.0

@onready var player: CharacterBody3D = get_node_or_null("../Player")
@onready var left_button: TouchScreenButton = $LeftButton
@onready var right_button: TouchScreenButton = $RightButton
@onready var jump_button: TouchScreenButton = $JumpButton
@onready var shoot_button: TouchScreenButton = $ShootButton
@onready var special_button: TouchScreenButton = get_node_or_null("SpecialButton")
@onready var reload_button: TouchScreenButton = get_node_or_null("ReloadButton")
@onready var melee_button: TouchScreenButton = get_node_or_null("MeleeButton")
@onready var melee_ring: Node2D = get_node_or_null("MeleeButton/CooldownRing")


const MELEE_READY := Color(1, 1, 1)
const MELEE_COOLING := Color(0.45, 0.45, 0.45)


func _process(_delta: float) -> void:
	# ATK: enquanto recarrega fica inativo e cinzento (o request_melee ja bloqueia
	# o toque); o anel mostra o progresso ate voltar.
	if melee_button != null and is_instance_valid(melee_button) and player != null and is_instance_valid(player):
		var cd: float = player.get("melee_cd")
		var total: float = player.get("melee_cooldown")
		var cooling: bool = cd > 0.0
		melee_button.modulate = MELEE_COOLING if cooling else MELEE_READY
		if melee_ring != null and is_instance_valid(melee_ring) and total > 0.0:
			melee_ring.set_ratio(1.0 - cd / total)

func _ready() -> void:
	# Sem Player irmao (ex.: cena aberta isolada com F6): posiciona botoes mas nao liga nada.
	if player == null or not is_instance_valid(player):
		push_warning("[TouchControls] sem no Player irmao; corre a main.tscn (F5), nao esta cena.")
		get_viewport().size_changed.connect(_layout)
		_layout()
		return
	left_button.pressed.connect(func(): player.set_move_direction(-1.0))
	left_button.released.connect(_update_move)
	right_button.pressed.connect(func(): player.set_move_direction(1.0))
	right_button.released.connect(_update_move)
	jump_button.pressed.connect(player.request_jump)

	# Tiro: enquanto segurar, o player dispara em rajada com a arma atual.
	shoot_button.pressed.connect(func(): player.touch_fire_held = true)
	shoot_button.released.connect(func(): player.touch_fire_held = false)

	# Especial: um toque abre o Pulso Eletrico (o player so reage ao toque novo e precisa da barra).
	if special_button:
		special_button.pressed.connect(func(): player.touch_special_held = true)
		special_button.released.connect(func(): player.touch_special_held = false)

	# Recarga manual (equivale ao R no PC; sem isto o touch so recarrega ao esvaziar).
	if reload_button:
		reload_button.pressed.connect(player.request_reload)

	# Ataque corpo a corpo: toque = golpe rapido a frente. Equivale ao V no PC.
	if melee_button:
		melee_button.pressed.connect(player.request_melee)

	# A troca de arma e feita tocando no circulo da arma (weapon_hud), nao aqui.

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
	_place(shoot_button, shoot_c)
	_place(jump_button, Vector2(shoot_c.x - shoot_r - BTN_RADIUS - GAP, floor_y))
	if special_button:
		_place(special_button, Vector2(shoot_c.x, shoot_c.y - shoot_r - BTN_RADIUS - GAP))
	# Recarga manual: pequena, a esquerda do circulo da arma (mesma margem 16 e raio 56).
	if reload_button:
		var reload_r: float = BTN_RADIUS * reload_button.scale.x
		_place(reload_button, Vector2(screen.x - 16.0 - 56.0 - 12.0 - reload_r, 16.0 + 56.0))
	# Ataque rapido: pequeno, a esquerda do SALTO (no lugar antigo da recarga).
	if melee_button:
		var melee_r: float = BTN_RADIUS * melee_button.scale.x
		var jump_cx: float = shoot_c.x - shoot_r - BTN_RADIUS - GAP
		_place(melee_button, Vector2(jump_cx - BTN_RADIUS - GAP - melee_r, floor_y))


func _place(button: TouchScreenButton, center: Vector2) -> void:
	# A textura do TouchScreenButton e desenhada a partir do canto superior esquerdo.
	button.position = center - Vector2(BTN_RADIUS, BTN_RADIUS) * button.scale


# PC: diz se um clique do rato comeca em cima de algum botao touch (para o LMB
# nao disparar junto quando o jogador clica na UI). Caixas generosas: cobrem o
# centro quer a origem seja o canto ou o centro do botao.
func claims_point(p: Vector2) -> bool:
	for b in [left_button, right_button, jump_button, shoot_button, special_button, reload_button, melee_button]:
		if b == null or not is_instance_valid(b):
			continue
		var size: Vector2 = Vector2(128.0, 128.0) * b.scale
		if Rect2(b.position, size).grow(14.0).has_point(p):
			return true
	return false


func _update_move() -> void:
	if left_button.is_pressed():
		player.set_move_direction(-1.0)
	elif right_button.is_pressed():
		player.set_move_direction(1.0)
	else:
		player.set_move_direction(0.0)
