extends Node3D
## Efeito visual da explosao nuclear do MiG (so visual; o dano e do Explosion.detonate).
## Bola de fogo branca/amarela, onda de choque no chao, cogumelo (haste + chapeu) e um
## clarao branco no ecra. Tudo em codigo, animado no _process (sem tweens), apaga-se sozinho.

## raio da explosao (m): o mig_nuke.gd define-o antes do add_child
var radius: float = 14.0

const LIFE := 4.0

var _t: float = 0.0
var _fire: MeshInstance3D
var _fire_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _stem: MeshInstance3D
var _stem_mat: StandardMaterial3D
var _cap: MeshInstance3D
var _cap_mat: StandardMaterial3D
var _flash: ColorRect


func _ready() -> void:
	_fire_mat = _mat(Color(1.0, 0.92, 0.65, 0.95))
	_fire = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	_fire.mesh = sm
	_fire.material_override = _fire_mat
	_fire.scale = Vector3.ONE * 0.5
	add_child(_fire)

	_ring_mat = _mat(Color(1.0, 0.55, 0.15, 0.8))
	_ring = MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 1.0
	rm.bottom_radius = 1.0
	rm.height = 0.15
	_ring.mesh = rm
	_ring.material_override = _ring_mat
	_ring.scale = Vector3(0.5, 1.0, 0.5)
	add_child(_ring)

	_stem_mat = _mat(Color(0.45, 0.3, 0.2, 0.85))
	_stem = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	_stem.mesh = cm
	_stem.material_override = _stem_mat
	add_child(_stem)

	_cap_mat = _mat(Color(0.95, 0.5, 0.15, 0.9))
	_cap = MeshInstance3D.new()
	var capm := SphereMesh.new()
	capm.radius = 1.0
	capm.height = 2.0
	_cap.mesh = capm
	_cap.material_override = _cap_mat
	add_child(_cap)

	# clarao branco no ecra todo
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1.0, 1.0, 0.92, 0.85)
	layer.add_child(_flash)
	_update(0.0)


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	_update(_t)


func _update(t: float) -> void:
	# bola de fogo: cresce depressa e esvanece
	var f: float = 1.0 - pow(1.0 - clampf(t / 0.35, 0.0, 1.0), 2.0)
	_fire.scale = Vector3.ONE * (0.5 + radius * 0.6 * f)
	_set_alpha(_fire_mat, 0.95 * (1.0 - clampf((t - 0.35) / 0.7, 0.0, 1.0)))
	_fire.visible = t < 1.1
	# onda de choque no chao
	var rf: float = clampf(t / 0.6, 0.0, 1.0)
	var rs: float = lerpf(0.5, radius * 1.1, rf)
	_ring.scale = Vector3(rs, 1.0, rs)
	_set_alpha(_ring_mat, 0.8 * (1.0 - clampf(t / 0.7, 0.0, 1.0)))
	_ring.visible = t < 0.75
	# cogumelo: haste sobe e o chapeu abre-se; desvanece no fim
	var v: float = 1.0 - pow(1.0 - clampf(t / 2.2, 0.0, 1.0), 2.0)
	var h: float = radius * v
	var w_stem: float = radius * 0.12 * (0.6 + 0.4 * v)
	var w_cap: float = radius * 0.5 * v + 0.01
	_stem.scale = Vector3(w_stem, maxf(h, 0.01), w_stem)
	_stem.position = Vector3(0.0, h * 0.5, 0.0)
	_cap.position = Vector3(0.0, h, 0.0)
	_cap.scale = Vector3(w_cap, w_cap * 0.55 + 0.01, w_cap)
	var fade: float = 1.0 - clampf((t - 2.6) / 1.2, 0.0, 1.0)
	_set_alpha(_stem_mat, 0.85 * fade)
	_set_alpha(_cap_mat, 0.9 * fade)
	# clarao no ecra
	var c: Color = _flash.color
	c.a = 0.85 * (1.0 - clampf(t / 0.9, 0.0, 1.0))
	_flash.color = c


func _set_alpha(m: StandardMaterial3D, a: float) -> void:
	var c: Color = m.albedo_color
	c.a = a
	m.albedo_color = c


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	return m
