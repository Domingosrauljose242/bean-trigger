extends Node3D
## Cenario do Level 01 (Celeiro Abandonado): silhuetas escuras de madeira sobre o fundo azul de crepusculo.
## So decoracao: sem colisao, sem luzes e sem sombras (60 fps em telemoveis fracos).
## Fica tudo atras do plano de jogo (z < 0): nunca tapa o player nem os inimigos.

@export var x_min: float = -6.0
@export var x_max: float = 56.0
# Vaos do celeiro (cada um leva uma trave de telhado).
@export var bays: int = 6
@export var plank_top: float = 11.0
@export var truss_base_y: float = 7.0
@export var truss_peak_y: float = 10.0
@export var seed_value: int = 7

const Z_PLANKS := -9.0
const Z_TRUSS := -5.0
const Z_LOFT := -4.5
const Z_PROPS := -3.0

var _wood_dark: StandardMaterial3D
var _wood_mid: StandardMaterial3D
var _hay: StandardMaterial3D
var _lamp: StandardMaterial3D


func _ready() -> void:
	_wood_dark = _flat(Color(0.07, 0.045, 0.04))
	_wood_mid = _flat(Color(0.13, 0.085, 0.06))
	_hay = _flat(Color(0.33, 0.24, 0.09))
	_lamp = _flat(Color(1.0, 0.78, 0.38))
	_lamp.emission_enabled = true
	_lamp.emission = Color(1.0, 0.65, 0.25)
	_lamp.emission_energy_multiplier = 1.4
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_build_planks(rng)
	_build_frame()
	_build_loft()
	_build_hay(rng)
	_build_cart()
	_build_lanterns()


# Parede do fundo: tabuas verticais com falhas (o azul do ceu passa entre elas). Um unico MultiMesh.
func _build_planks(rng: RandomNumberGenerator) -> void:
	var gaps: Array[Vector2] = [Vector2(8.0, 10.5), Vector2(27.0, 28.4), Vector2(44.0, 47.0)]
	var transforms: Array[Transform3D] = []
	var x := x_min
	while x <= x_max:
		var skip := rng.randf() < 0.1
		var h := plank_top + rng.randf_range(-1.6, 0.6)
		for g in gaps:
			if x >= g.x and x <= g.y:
				skip = true
		if not skip:
			transforms.append(Transform3D(Basis.from_scale(Vector3(1.0, h, 1.0)), Vector3(x, h * 0.5, Z_PLANKS)))
		x += 0.95
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var plank := BoxMesh.new()
	plank.size = Vector3(0.55, 1.0, 0.3)
	mm.mesh = plank
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _wood_dark
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# Estrutura: postes, tercas e tesouras do telhado (sem telhado: o ceu aparece, e um celeiro abandonado).
func _build_frame() -> void:
	var w := (x_max - x_min) / bays
	var rise := truss_peak_y - truss_base_y
	for i in bays + 1:
		_box(Vector3(x_min + w * i, truss_base_y * 0.5, Z_TRUSS), Vector3(0.5, truss_base_y, 0.5), _wood_dark)
	for i in bays:
		var x0 := x_min + w * i
		var half := w * 0.5
		var length := sqrt(half * half + rise * rise)
		var ang := rad_to_deg(atan2(rise, half))
		var cy := truss_base_y + rise * 0.5
		_box(Vector3(x0 + half * 0.5, cy, Z_TRUSS), Vector3(length, 0.38, 0.38), _wood_dark, ang)
		_box(Vector3(x0 + half * 1.5, cy, Z_TRUSS), Vector3(length, 0.38, 0.38), _wood_dark, -ang)
		_box(Vector3(x0 + half, cy, Z_TRUSS), Vector3(0.3, rise, 0.3), _wood_dark)
	var span := x_max - x_min
	_box(Vector3(x_min + span * 0.5, truss_base_y, Z_TRUSS), Vector3(span, 0.5, 0.5), _wood_dark)
	_box(Vector3(x_min + span * 0.5, truss_peak_y + 0.1, Z_TRUSS), Vector3(span, 0.4, 0.4), _wood_dark)


# Palheiro: laje de madeira com fardos e escada, no vao 4.
func _build_loft() -> void:
	var w := (x_max - x_min) / bays
	var x0 := x_min + w * 4.0
	_box(Vector3(x0 + w * 0.5, 4.6, Z_LOFT), Vector3(w, 0.35, 3.0), _wood_mid)
	for k in 3:
		_box(Vector3(x0 + 2.0 + k * 1.6, 5.35, Z_LOFT), Vector3(1.3, 0.85, 1.1), _hay)
	var lx := x0 + 0.7
	_box(Vector3(lx, 2.3, Z_LOFT + 0.5), Vector3(0.1, 4.6, 0.1), _wood_mid)
	_box(Vector3(lx + 0.6, 2.3, Z_LOFT + 0.5), Vector3(0.1, 4.6, 0.1), _wood_mid)
	for k in 9:
		_box(Vector3(lx + 0.3, 0.5 + k * 0.5, Z_LOFT + 0.5), Vector3(0.6, 0.08, 0.08), _wood_mid)


# Montes de fardos de palha no chao, atras do plano de jogo.
func _build_hay(rng: RandomNumberGenerator) -> void:
	for cx in [-3.0, 4.0, 21.0, 31.0, 46.5, 52.0]:
		for k in 2:
			_box(Vector3(cx + k * 1.35 + rng.randf_range(-0.12, 0.12), 0.4, Z_PROPS), Vector3(1.3, 0.8, 1.0), _hay, rng.randf_range(-2.0, 2.0))
		_box(Vector3(cx + 0.68 + rng.randf_range(-0.2, 0.2), 1.2, Z_PROPS), Vector3(1.3, 0.8, 1.0), _hay, rng.randf_range(-4.0, 4.0))


# Carroca abandonada: caixa, taipal, quatro rodas e lanca.
func _build_cart() -> void:
	var cx := 13.0
	var cz := Z_PROPS - 0.4
	_box(Vector3(cx, 1.15, cz), Vector3(3.2, 0.5, 1.6), _wood_mid)
	_box(Vector3(cx, 1.55, cz - 0.75), Vector3(3.2, 0.5, 0.12), _wood_mid)
	for sx in [-1.0, 1.0]:
		for sz in [-0.95, 0.95]:
			_cyl(Vector3(cx + sx, 0.7, cz + sz), 0.7, 0.14, _wood_dark)
	_box(Vector3(cx + 2.7, 0.55, cz), Vector3(2.4, 0.12, 0.12), _wood_mid, -22.0)


func _build_lanterns() -> void:
	var w := (x_max - x_min) / bays
	for bay in [1.5, 3.5]:
		var lx: float = x_min + w * bay
		_box(Vector3(lx, truss_base_y - 0.8, Z_TRUSS + 0.3), Vector3(0.03, 1.6, 0.03), _wood_dark)
		_box(Vector3(lx, truss_base_y - 1.85, Z_TRUSS + 0.3), Vector3(0.36, 0.5, 0.36), _lamp)


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _box(pos: Vector3, size: Vector3, mat: Material, rot_z_deg: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = Vector3(0.0, 0.0, rot_z_deg)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# Cilindro com o eixo ao longo de Z (roda vista de lado).
func _cyl(pos: Vector3, radius: float, thickness: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = thickness
	mesh.radial_segments = 16
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)