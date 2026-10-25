@tool
extends Area3D
# Armadilha periodica (espetos, chama ou laser). O node fica no CENTRO da zona de perigo.
# Ciclo de `period` s: armada em [0, active_time), aviso (amarelo a piscar) nos
# ultimos `warn_time` s antes de armar, recolhida no resto. `phase` desfasa o ciclo
# para criar ondas e sequencias. Fere o player a cada `hit_interval` s enquanto
# estiver dentro e armada. Visuais criados por codigo (grey-box, sem texturas).

enum Kind { SPIKES, FLAME, LASER }

@export var kind: Kind = Kind.SPIKES
@export var size: Vector3 = Vector3(3.0, 0.6, 6.0)
@export var damage: int = 25
@export var period: float = 3.0
@export var active_time: float = 1.0
@export var warn_time: float = 0.6
@export var phase: float = 0.0
@export var hit_interval: float = 0.6
@export var hurt_enemies: bool = false

const COL_IDLE := Color(0.22, 0.18, 0.2)
const COL_WARN := Color(1.0, 0.82, 0.12)
const COL_ACTIVE := Color(1.0, 0.16, 0.1)

var _clock: float = 0.0
var _next_hit_ms: int = 0
var _enemy_next: Dictionary = {}
var _beam: Node3D
var _mat: StandardMaterial3D
var _idle_scale: float = 0.2
var _warn_scale: float = 0.45


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0xFFFFF
	_build()
	_apply(0)
	if Engine.is_editor_hint():
		return
	add_to_group("trap")


func _mesh(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	add_child(shape)

	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = COL_IDLE
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.1, 0.09, 0.11)

	var floor_y: float = -size.y * 0.5
	match kind:
		Kind.SPIKES:
			_idle_scale = 0.2
			_warn_scale = 0.45
			var plate := BoxMesh.new()
			plate.size = Vector3(size.x, 0.1, size.z)
			add_child(_mesh(plate, base_mat, Vector3(0.0, floor_y + 0.05, 0.0)))
			_beam = Node3D.new()
			_beam.position = Vector3(0.0, floor_y + 0.1, 0.0)
			add_child(_beam)
			var n: int = maxi(int(size.x / 0.6), 1)
			var step: float = size.x / float(n)
			var h: float = maxf(size.y - 0.1, 0.1)
			for i in n:
				var pm := PrismMesh.new()
				pm.size = Vector3(step * 0.8, h, 0.6)
				_beam.add_child(_mesh(pm, _mat, Vector3(-size.x * 0.5 + step * (float(i) + 0.5), h * 0.5, 0.0)))
		Kind.FLAME:
			_idle_scale = 0.05
			_warn_scale = 0.25
			var emitter := BoxMesh.new()
			emitter.size = Vector3(size.x, 0.12, 0.8)
			add_child(_mesh(emitter, base_mat, Vector3(0.0, floor_y + 0.06, 0.0)))
			_beam = Node3D.new()
			_beam.position = Vector3(0.0, floor_y + 0.12, 0.0)
			add_child(_beam)
			var fh: float = maxf(size.y - 0.12, 0.1)
			var col := BoxMesh.new()
			col.size = Vector3(size.x * 0.7, fh, 0.5)
			_beam.add_child(_mesh(col, _mat, Vector3(0.0, fh * 0.5, 0.0)))
		Kind.LASER:
			_idle_scale = 0.0
			_warn_scale = 0.3
			var cap := BoxMesh.new()
			cap.size = Vector3(0.35, 0.25, 0.5)
			add_child(_mesh(cap, base_mat, Vector3(0.0, size.y * 0.5 - 0.125, 0.0)))
			add_child(_mesh(cap, base_mat, Vector3(0.0, -size.y * 0.5 + 0.125, 0.0)))
			var bm := BoxMesh.new()
			bm.size = Vector3(0.14, maxf(size.y - 0.5, 0.1), 0.14)
			_beam = _mesh(bm, _mat, Vector3.ZERO)
			add_child(_beam)


# 0 recolhida, 1 aviso, 2 armada
func _state_at(t: float) -> int:
	if period <= 0.01:
		return 0
	var c: float = fposmod(t, period)
	if c < active_time:
		return 2
	if c >= period - warn_time:
		return 1
	return 0


func _apply(state: int) -> void:
	if _beam == null or _mat == null:
		return
	var blink: bool = int(_clock * 10.0) % 2 == 0
	var f: float = _idle_scale
	match state:
		2:
			_mat.albedo_color = COL_ACTIVE
			f = 1.0
		1:
			_mat.albedo_color = COL_WARN if blink else COL_IDLE
			f = _warn_scale
		_:
			_mat.albedo_color = COL_IDLE
	if kind == Kind.LASER:
		_beam.visible = f > 0.01
		_beam.scale = Vector3(f, 1.0, f)
	else:
		_beam.scale = Vector3(1.0, maxf(f, 0.02), 1.0)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clock += delta
	var st: int = _state_at(_clock + phase)
	_apply(st)
	if st != 2:
		return
	var now: int = Time.get_ticks_msec()
	for b in get_overlapping_bodies():
		if not is_instance_valid(b):
			continue
		if b.is_in_group("player"):
			if now >= _next_hit_ms and b.has_method("take_damage"):
				_next_hit_ms = now + int(hit_interval * 1000.0)
				b.take_damage(damage)
		elif hurt_enemies and b.is_in_group("enemy") and b.get("dead") != true:
			var id: int = b.get_instance_id()
			if now >= int(_enemy_next.get(id, 0)) and b.has_method("take_damage"):
				_enemy_next[id] = now + int(hit_interval * 1000.0)
				b.take_damage(damage)
