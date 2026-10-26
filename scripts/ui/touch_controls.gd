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
@onready var pause_button: TouchScreenButton = get_node_or_null("PauseButton")


const MELEE_READY := Color(1, 1, 1)
const MELEE_COOLING := Color(0.45, 0.45, 0.45)

# Modo de edicao da HUD (no proprio telemovel): com edit_mode ligado, arrastar
# um botao muda o sitio dele e grava em user://touch_layout.cfg. Vale para os
# 7 botoes touch (circulo da arma e botao do explosivo ficam fixos, por agora).
const LAYOUT_PATH := "user://touch_layout.cfg"
var edit_mode: bool = false
var edit_toggle: Button
var edit_reset: Button
var layout_overrides: Dictionary = {}
var drag_button: TouchScreenButton
var drag_offset: Vector2 = Vector2.ZERO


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
	player.titan_changed.connect(_on_titan_changed)

	# Pausa: o botao e um TouchScreenButton (como os restantes) porque e o unico
	# caminho de UI que o Android mostra com fiabilidade. A PauseLayer e anexada
	# em diferido pelo GameFlow, por isso resolvemos a camada so no toque.
	if pause_button:
		pause_button.pressed.connect(_open_pause)

	# A troca de arma e feita tocando no circulo da arma (weapon_hud), nao aqui.

	_load_layout()
	_build_edit_buttons()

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

	# Pausa: topo-centro. Os cantos tem dono (FPS/vida a esquerda, circulo da arma
	# e barra do especial a direita) e o topo-centro so e cruzado pelo COMBO xN.
	if pause_button:
		var pause_r: float = BTN_RADIUS * pause_button.scale.x
		_place(pause_button, Vector2(screen.x * 0.5, MARGIN * 0.35 + pause_r))

	# Posicoes gravadas no telemovel vencem as omissas (limitadas ao ecra).
	for b in [left_button, right_button, jump_button, shoot_button, special_button, reload_button, melee_button]:
		if b == null or not is_instance_valid(b):
			continue
		if layout_overrides.has(b.name):
			_place(b, _clamp_center(b, layout_overrides[b.name], screen))


# Titan: sem golpe corpo a corpo, o botao ATK some enquanto o traje dura.
func _on_titan_changed(active: bool, _current: int, _max_hp: int) -> void:
	if melee_button != null and is_instance_valid(melee_button):
		melee_button.visible = not active


func _place(button: TouchScreenButton, center: Vector2) -> void:
	# A textura do TouchScreenButton e desenhada a partir do canto superior esquerdo.
	button.position = center - Vector2(BTN_RADIUS, BTN_RADIUS) * button.scale


## Abre a pausa. A camada e criada pelo GameFlow em diferido, por isso se ainda
## nao existir forcamos a criacao e voltamos a procura-la.
func _open_pause() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var layer := scene.get_node_or_null("PauseLayer") as PauseLayer
	if layer == null:
		GameFlow.ensure_pause_layer()
		layer = scene.get_node_or_null("PauseLayer") as PauseLayer
	if layer != null:
		layer.open_pause()
	else:
		push_warning("[TouchControls] PauseLayer nao encontrada; a pausa nao abre.")


func _button_center(b: TouchScreenButton) -> Vector2:
	return b.position + Vector2(BTN_RADIUS, BTN_RADIUS) * b.scale


func _clamp_center(b: TouchScreenButton, center: Vector2, screen: Vector2) -> Vector2:
	var r: float = BTN_RADIUS * maxf(b.scale.x, b.scale.y)
	return Vector2(clampf(center.x, r, maxf(screen.x - r, r)), clampf(center.y, r, maxf(screen.y - r, r)))


const EDIT_RECT := Rect2(8, 104, 76, 40)
const RST_RECT := Rect2(92, 104, 64, 40)


func _build_edit_buttons() -> void:
	# Botoes so visuais: com emulate_mouse_from_touch = false o Button nao recebe
	# toque no Android, por isso o toque e tratado a mao no _input (igual no PC).
	edit_toggle = Button.new()
	edit_toggle.text = "EDIT"
	edit_toggle.position = EDIT_RECT.position
	edit_toggle.size = EDIT_RECT.size
	edit_toggle.modulate = Color(1, 1, 1, 0.6)
	edit_toggle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edit_toggle.focus_mode = Control.FOCUS_NONE
	add_child(edit_toggle)
	edit_reset = Button.new()
	edit_reset.text = "RST"
	edit_reset.position = RST_RECT.position
	edit_reset.size = RST_RECT.size
	edit_reset.modulate = Color(1, 0.5, 0.5, 0.8)
	edit_reset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edit_reset.focus_mode = Control.FOCUS_NONE
	edit_reset.visible = false
	add_child(edit_reset)


func _toggle_edit_mode() -> void:
	edit_mode = not edit_mode
	drag_button = null
	edit_toggle.text = "OK" if edit_mode else "EDIT"
	edit_reset.visible = edit_mode


func _reset_layout() -> void:
	layout_overrides.clear()
	_save_layout()
	_layout()


func _load_layout() -> void:
	layout_overrides.clear()
	var cfg := ConfigFile.new()
	# get_value queixa-se no Output quando a chave nao existe, mesmo com omissao;
	# por isso verifica-se primeiro (primeira corrida ainda nao tem ficheiro).
	if cfg.load(LAYOUT_PATH) != OK or not cfg.has_section("pos"):
		return
	for b in [left_button, right_button, jump_button, shoot_button, special_button, reload_button, melee_button]:
		if b == null or not is_instance_valid(b):
			continue
		if not cfg.has_section_key("pos", b.name):
			continue
		var v = cfg.get_value("pos", b.name, null)
		if v is Vector2:
			layout_overrides[b.name] = v


func _save_layout() -> void:
	var cfg := ConfigFile.new()
	for k in layout_overrides.keys():
		cfg.set_value("pos", k, layout_overrides[k])
	cfg.save(LAYOUT_PATH)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		# EDIT/RST tratados a mao (Button nao recebe toque no Android).
		if EDIT_RECT.has_point(event.position):
			_toggle_edit_mode()
			_mark_handled()
			return
		if edit_mode and RST_RECT.has_point(event.position):
			_reset_layout()
			_mark_handled()
			return
	if not edit_mode:
		if event is InputEventScreenTouch and not event.pressed:
			drag_button = null
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			drag_button = _button_at(event.position)
			if drag_button != null:
				drag_offset = _button_center(drag_button) - event.position
				_mark_handled()
		else:
			if drag_button != null:
				layout_overrides[drag_button.name] = _button_center(drag_button)
				_save_layout()
			drag_button = null
	elif event is InputEventScreenDrag:
		if drag_button != null and is_instance_valid(drag_button):
			_place(drag_button, _clamp_center(drag_button, event.position + drag_offset, get_viewport().get_visible_rect().size))
			_mark_handled()


func _mark_handled() -> void:
	# null durante o reload da cena (evento atrasado com o no fora da arvore)
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _button_at(p: Vector2) -> TouchScreenButton:
	# botoes pequenos primeiro (areas sobrepostas: o especifico ganha ao generico)
	for b in [melee_button, reload_button, special_button, shoot_button, jump_button, right_button, left_button]:
		if b == null or not is_instance_valid(b):
			continue
		var size: Vector2 = Vector2(128.0, 128.0) * b.scale
		if Rect2(b.position, size).grow(14.0).has_point(p):
			return b
	return null


# PC: diz se um clique do rato comeca em cima de algum botao touch (para o LMB
# nao disparar junto quando o jogador clica na UI). Caixas generosas: cobrem o
# centro quer a origem seja o canto ou o centro do botao.
func claims_point(p: Vector2) -> bool:
	# EDIT/RST tambem sao UI (senao o clique que os alterna disparava junto no PC).
	if EDIT_RECT.has_point(p):
		return true
	if edit_mode and RST_RECT.has_point(p):
		return true
	for b in [left_button, right_button, jump_button, shoot_button, special_button, reload_button, melee_button]:
		if b == null or not is_instance_valid(b) or not b.visible:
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
