extends CanvasLayer

const MARGIN: float = 16.0

@onready var weapon_button: TouchScreenButton = $WeaponButton
@onready var ring: Node2D = $WeaponButton/Ring
@onready var special_bar: ProgressBar = $SpecialBar
@onready var heat_label: Label = $HeatLabel

var player: Node = null
var titan_active: bool = false
var _heat_fill: StyleBoxFlat


func _ready() -> void:
	# ProgressBar nao possui a propriedade tint_progress. O preenchimento e um
	# StyleBox, por isso mantemos um para poder trocar a cor sem erros em runtime.
	_heat_fill = StyleBoxFlat.new()
	_heat_fill.bg_color = Color(0.25, 0.85, 1.0)
	_heat_fill.corner_radius_top_left = 4
	_heat_fill.corner_radius_top_right = 4
	_heat_fill.corner_radius_bottom_left = 4
	_heat_fill.corner_radius_bottom_right = 4
	special_bar.add_theme_stylebox_override("fill", _heat_fill)

	# TouchScreenButton e Node2D (sem ancoras): posicionamos pelo tamanho real do ecra.
	get_viewport().size_changed.connect(_layout)
	_layout()

	# Espera 1 frame: garante que o Player ja esta no grupo, qualquer que seja a ordem na arvore.
	await get_tree().process_frame
	player = get_tree().get_first_node_in_group("player")
	if player == null:
		return

	# Tocar no circulo troca para a proxima arma do arsenal.
	weapon_button.pressed.connect(player.request_next_weapon)
	player.weapon_changed.connect(_on_weapon_changed)
	player.special_changed.connect(_on_special_changed)
	player.titan_changed.connect(_on_titan_changed)
	player.emit_hud_state()


func _layout() -> void:
	var screen: Vector2 = get_viewport().get_visible_rect().size
	weapon_button.position = Vector2(screen.x - MARGIN - ring.radius, MARGIN + ring.radius)


func _on_weapon_changed(weapon: WeaponData, mag: int, reserve: int, reloading: bool) -> void:
	ring.set_weapon(weapon, mag, reserve, reloading)


# Titan: a minigun fica fixa (trocar de arma e bloqueado), o circulo ganha tom ciano.
func _on_titan_changed(active: bool, _current: int, _max_hp: int) -> void:
	titan_active = active
	weapon_button.modulate = Color(0.55, 0.9, 1.0) if active else Color(1, 1, 1)
	heat_label.visible = active
	if active:
		special_bar.max_value = 1.0
		special_bar.value = 0.0
	else:
		_set_heat_color(Color(1, 1, 1))


func _process(_delta: float) -> void:
	if not titan_active or player == null:
		return
	var suit = player.get("titan")
	if suit == null or not is_instance_valid(suit):
		return
	var heat: float = suit.minigun_heat_frac()
	special_bar.max_value = 1.0
	special_bar.value = heat
	if suit.minigun_overheated():
		_set_heat_color(Color(1.0, 0.16, 0.08))
		heat_label.text = "SOBREAQUECIDA"
	elif heat >= 0.65:
		_set_heat_color(Color(1.0, 0.55, 0.08))
		heat_label.text = "CALOR"
	else:
		_set_heat_color(Color(0.25, 0.85, 1.0))
		heat_label.text = "CALOR"


func _set_heat_color(color: Color) -> void:
	if _heat_fill != null:
		_heat_fill.bg_color = color


func _on_special_changed(current: int, max_value: int) -> void:
	if titan_active:
		return
	special_bar.max_value = max_value
	special_bar.value = current


# PC: o circulo da arma (centro = weapon_button.position, raio 56) e zona de UI.
func claims_point(p: Vector2) -> bool:
	if weapon_button == null or not is_instance_valid(weapon_button):
		return false
	return Rect2(weapon_button.position - Vector2(70, 70), Vector2(140, 140)).has_point(p)
