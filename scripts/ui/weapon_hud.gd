extends CanvasLayer

@onready var weapon_label: Label = $WeaponLabel
@onready var special_bar: ProgressBar = $SpecialBar


func _ready() -> void:
	# Espera 1 frame: garante que o Player ja esta no grupo, qualquer que seja a ordem na arvore.
	await get_tree().process_frame
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return
	player.weapon_changed.connect(_on_weapon_changed)
	player.special_changed.connect(_on_special_changed)
	player.emit_hud_state()


func _on_weapon_changed(weapon_name: String, ammo: int, max_ammo: int) -> void:
	if ammo < 0:
		weapon_label.text = "%s  INF" % weapon_name
	else:
		weapon_label.text = "%s  %d/%d" % [weapon_name, ammo, max_ammo]


func _on_special_changed(current: int, max_value: int) -> void:
	special_bar.max_value = max_value
	special_bar.value = current
