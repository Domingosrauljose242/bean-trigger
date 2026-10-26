extends Node2D

# Desenha o circulo da arma: fundo, icone, pente/reserva e a borda dinamica.
# A borda e o pente (um segmento por bala quando sao poucas); o texto mostra
# "INF" (pistola), "..." (a recarregar) ou "pente/reserva".

@export var radius: float = 56.0
@export var ring_width: float = 8.0
# Ate este numero de balas a borda e dividida em um segmento por bala.
@export var max_segments: int = 24

const COLOR_UNLIMITED := Color(0.4, 0.85, 1.0)
const COLOR_HIGH := Color(1.0, 0.85, 0.3)
const COLOR_MID := Color(1.0, 0.55, 0.2)
const COLOR_LOW := Color(1.0, 0.25, 0.25)

var icon: Texture2D = null
var weapon_name: String = ""
var ammo: int = -1
var max_ammo: int = -1
var reserve: int = -1
var reloading: bool = false
var no_reserve: bool = false
var display_ratio: float = 1.0
var target_ratio: float = 1.0


func set_weapon(weapon: WeaponData, new_mag: int, new_reserve: int, is_reloading: bool) -> void:
	var changed_weapon: bool = weapon.display_name != weapon_name
	weapon_name = weapon.display_name
	icon = weapon.icon
	ammo = new_mag
	reserve = new_reserve
	reloading = is_reloading
	# armas sem reserva (missil) mostram so as balas que restam
	no_reserve = weapon.max_ammo == 0 and weapon.mag_size > 0
	max_ammo = weapon.mag_size
	target_ratio = 1.0 if ammo < 0 else float(ammo) / float(max(max_ammo, 1))
	# Ao trocar de arma o anel muda direto; ao gastar balas ele anima.
	if changed_weapon:
		display_ratio = target_ratio
	queue_redraw()


func _process(delta: float) -> void:
	if is_equal_approx(display_ratio, target_ratio):
		return
	# delta real: a HUD nao deve desacelerar junto com o bullet time.
	var real_delta: float = delta / max(Engine.time_scale, 0.05)
	display_ratio = move_toward(display_ratio, target_ratio, real_delta * 2.5)
	queue_redraw()


func _draw() -> void:
	var ring_radius: float = radius - ring_width * 0.5 - 1.0
	var inner: float = radius - ring_width - 4.0

	# Fundo e trilho da borda.
	draw_circle(Vector2.ZERO, radius - 1.0, Color(0, 0, 0, 0.55))
	draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 64, Color(1, 1, 1, 0.15), ring_width, true)

	var color: Color = _ring_color()
	var unlimited: bool = ammo < 0
	var segmented: bool = (not unlimited) and max_ammo > 0 and max_ammo <= max_segments

	if unlimited:
		draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 64, color, ring_width, true)
	elif segmented:
		var seg_angle: float = TAU / float(max_ammo)
		var gap: float = deg_to_rad(5.0)
		for i in range(ammo):
			var start: float = -PI / 2.0 + seg_angle * i + gap * 0.5
			draw_arc(Vector2.ZERO, ring_radius, start, start + seg_angle - gap, 8, color, ring_width, true)
	elif display_ratio > 0.001:
		draw_arc(Vector2.ZERO, ring_radius, -PI / 2.0, -PI / 2.0 + TAU * display_ratio, 64, color, ring_width, true)

	# Icone da arma (subido um pouco para dar espaco ao numero).
	if icon:
		var icon_size: float = inner * 1.3
		var rect := Rect2(Vector2(-icon_size * 0.5, -icon_size * 0.5 - inner * 0.2), Vector2(icon_size, icon_size))
		draw_texture_rect(icon, rect, false, Color(1, 1, 1, 0.95))

	# Pente/reserva ("INF" na pistola, "..." a recarregar).
	var font: Font = ThemeDB.fallback_font
	var font_size: int = 18
	var text: String = "INF" if unlimited else ("..." if reloading else ("%d" % ammo if no_reserve else "%d/%d" % [ammo, reserve]))
	var pos := Vector2(-inner, inner * 0.78)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, inner * 2.0, font_size, 6, Color(0, 0, 0, 1))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, inner * 2.0, font_size, Color(1, 1, 1, 1))


func _ring_color() -> Color:
	if ammo < 0:
		return COLOR_UNLIMITED
	if target_ratio > 0.5:
		return COLOR_HIGH
	if target_ratio > 0.25:
		return COLOR_MID
	return COLOR_LOW
