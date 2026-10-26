extends Area3D
# Flecha da Bateria Tripla (trap_launcher.gd). Voa reta e rapida: fere o player ao
# tocar (e inimigos, se hurt_enemies). Prende-se em paredes e chao e fica uns segundos
# como decoracao. Enquanto voa esta no grupo "enemy_bullet": o pulso eletrico apaga-a.
# Sem cena: o corpo e desenhado por codigo (grey-box). Quem lanca configura os campos
# ANTES do add_child e define a posicao DEPOIS.

const STUCK_TIME: float = 3.0

static var _shaft_mesh: BoxMesh
static var _tip_mesh: CylinderMesh
static var _wing_mesh: BoxMesh
static var _wood_mat: StandardMaterial3D
static var _metal_mat: StandardMaterial3D

var dir: Vector3 = Vector3.LEFT
var speed: float = 26.0
var damage: int = 15
var lifetime: float = 2.4
var hurt_enemies: bool = false

var _done: bool = false


func _ready() -> void:
	add_to_group("enemy_bullet")
	collision_layer = 0
	collision_mask = 0xFFFFF
	dir.z = 0.0
	dir = dir.normalized()
	rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x))
	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.14
	shape.shape = sph
	add_child(shape)
	_build_visual()
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _done:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	var motion: Vector3 = dir * speed * delta
	# raycast a frente: a flecha e rapida e nao pode saltar muros finos entre ticks
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + motion + dir * 0.35)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		if _strike(hit.collider as Node, hit.position):
			return
	global_position += motion
	global_position.z = 0.0


func _on_body_entered(body: Node3D) -> void:
	if _done:
		return
	_strike(body, global_position)


# true = a flecha ficou "gasta" (acertou ou prendeu-se); false = atravessa.
func _strike(node: Node, pos: Vector3) -> bool:
	if node == null:
		return false
	if node.is_in_group("player"):
		if node.has_method("take_damage"):
			node.take_damage(damage)
		_finish(pos)
		return true
	# barris detonam; refem morre (fogo amigo = derrota, como qualquer explosao)
	if node.is_in_group("explosive") or node.is_in_group("hostage"):
		if node.has_method("take_damage"):
			node.take_damage(damage)
		_finish(pos)
		return true
	if node.is_in_group("enemy"):
		if not hurt_enemies or node.get("dead") == true:
			return false
		if node.has_method("apply_knockback"):
			node.apply_knockback(Vector3(dir.x, 0.0, 0.0).normalized(), 3.0)
		if node.has_method("take_damage"):
			node.take_damage(damage)
		_finish(pos)
		return true
	if node is StaticBody3D:
		_stick(pos)
		return true
	return false


func _finish(pos: Vector3) -> void:
	_done = true
	Fx.spark(get_tree(), pos)
	queue_free()


# Prende-se na parede/chao: deixa de ser perigosa e some passado STUCK_TIME.
func _stick(pos: Vector3) -> void:
	_done = true
	remove_from_group("enemy_bullet")
	set_deferred("monitoring", false)
	global_position = pos - dir * 0.3
	Fx.spark(get_tree(), pos)
	get_tree().create_timer(STUCK_TIME).timeout.connect(queue_free)


# Malhas e materiais partilhados por todas as flechas (poupa memoria no Android).
static func _init_shared() -> void:
	if _shaft_mesh != null:
		return
	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color(0.55, 0.38, 0.2)
	# emissao leve: a flecha continua visivel em niveis escuros
	_wood_mat.emission_enabled = true
	_wood_mat.emission = Color(0.9, 0.6, 0.3)
	_wood_mat.emission_energy_multiplier = 0.5
	_metal_mat = StandardMaterial3D.new()
	_metal_mat.albedo_color = Color(0.85, 0.85, 0.9)
	_metal_mat.emission_enabled = true
	_metal_mat.emission = Color(1.0, 0.8, 0.3)
	_metal_mat.emission_energy_multiplier = 0.9
	_shaft_mesh = BoxMesh.new()
	_shaft_mesh.size = Vector3(0.9, 0.05, 0.05)
	_tip_mesh = CylinderMesh.new()
	_tip_mesh.top_radius = 0.0
	_tip_mesh.bottom_radius = 0.09
	_tip_mesh.height = 0.24
	_wing_mesh = BoxMesh.new()
	_wing_mesh.size = Vector3(0.2, 0.2, 0.02)


# Modelo ao longo de +X: haste, ponta de metal (cone) e penas atras.
func _build_visual() -> void:
	_init_shared()
	var shaft := MeshInstance3D.new()
	shaft.mesh = _shaft_mesh
	shaft.material_override = _wood_mat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)
	var tip := MeshInstance3D.new()
	tip.mesh = _tip_mesh
	tip.material_override = _metal_mat
	tip.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	tip.position = Vector3(0.5, 0.0, 0.0)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tip)
	var wing := MeshInstance3D.new()
	wing.mesh = _wing_mesh
	wing.material_override = _metal_mat
	wing.position = Vector3(-0.4, 0.0, 0.0)
	wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wing)
