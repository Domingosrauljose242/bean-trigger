extends Area3D
# Missil do Titan do player (espelho do enemy_missile.gd, mas contra inimigos).
#  - Voa em linha reta na direcao escolhida no disparo (sem perseguir).
#  - Tocou em inimigo, parede, chao ou barril: EXPLODE (dano em area, fonte PLAYER:
#    inimigos + barris; o player nao leva dano, o refem leva sempre, como em todas
#    as explosoes do jogo).
#  - Passado "lifetime" apaga-se sem explodir.
# Quem lanca configura os exports ANTES do add_child e a posicao DEPOIS.

@export var missile_speed: float = 15.0
@export var damage: int = 55
@export var blast_radius: float = 2.6
@export var lifetime: float = 3.0

var dir: Vector3 = Vector3.RIGHT
var locked_z: float = 0.0
var age: float = 0.0
var exploded: bool = false
var flame: MeshInstance3D
var _excl: Array[RID] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0xFFFFF
	# a cena ja traz o CollisionShape3D; so cria por codigo se faltar
	if get_node_or_null("CollisionShape3D") == null:
		var shape := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = 0.3
		shape.shape = sp
		add_child(shape)
	body_entered.connect(_on_body_entered)
	var p = get_tree().get_first_node_in_group("player")
	if p != null:
		_excl.append(p.get_rid())
	dir.z = 0.0
	dir = dir.normalized()
	_build_visual()
	_orient()


func _physics_process(delta: float) -> void:
	if exploded:
		return
	age += delta
	if age >= lifetime:
		Fx.spark(get_tree(), global_position)
		queue_free()
		return

	var motion: Vector3 = dir * missile_speed * delta
	# raycast a frente (anti-tunel): paredes, chao, barris e inimigos fazem-no explodir
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + motion + dir * 0.2)
	q.exclude = _excl
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var col = hit.collider
		if col != null and _hit_jet(col, hit.position):
			return
		if col != null and _is_target(col):
			global_position = hit.position - dir * 0.1
			_explode()
			return

	global_position += motion
	global_position.z = locked_z
	_orient()
	if flame != null:
		flame.scale = Vector3.ONE * randf_range(0.8, 1.4)


func _is_target(body: Node) -> bool:
	if body is StaticBody3D:
		return true
	return body.is_in_group("enemy") and body.get("dead") != true


# MiG / helicoptero (corpo na layer 8, pai com take_missile_hit): o missil fere-o em vez de so detonar
# (o corpo e um StaticBody3D e, sem isto, caia em _is_target e explodia sem lhe tirar vida).
func _hit_jet(col: Node, pos: Vector3) -> bool:
	var p: Node = col.get_parent()
	if p == null or not p.has_method("take_missile_hit"):
		return false
	exploded = true
	global_position = pos - dir * 0.1
	p.take_missile_hit()
	Fx.explosion(get_tree(), global_position, 1.6)
	Fx.shake(get_tree(), 0.3)
	queue_free()
	return true


func _on_body_entered(body: Node3D) -> void:
	if exploded:
		return
	if _hit_jet(body, global_position):
		return
	if _is_target(body):
		_explode()


func _explode() -> void:
	if exploded:
		return
	exploded = true
	Explosion.detonate(get_tree(), global_position, blast_radius, damage, Explosion.PLAYER)
	Fx.shake(get_tree(), 0.3)
	queue_free()


func _orient() -> void:
	rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x))


func _build_visual() -> void:
	# Modelo vem da cena titan_missile.tscn (no "Visual"); o desenho em codigo abaixo e so reserva.
	if has_node("Visual"):
		flame = get_node_or_null("Visual/Flame") as MeshInstance3D
		return
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.75, 0.8, 0.85)
	# emissao leve: o missil continua visivel em niveis com pouca ou nenhuma luz
	body_mat.emission_enabled = true
	body_mat.emission = Color(0.75, 0.8, 0.85)
	body_mat.emission_energy_multiplier = 0.6
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(0.1, 0.8, 1.0)
	nose_mat.emission_enabled = true
	nose_mat.emission = Color(0.1, 0.8, 1.0)
	nose_mat.emission_energy_multiplier = 1.0
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(0.4, 0.9, 1.0)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(0.2, 0.7, 1.0)
	fire_mat.emission_energy_multiplier = 2.5

	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.1
	cm.bottom_radius = 0.1
	cm.height = 0.6
	body.mesh = cm
	body.material_override = body_mat
	body.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)

	var nose := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.0
	nm.bottom_radius = 0.1
	nm.height = 0.25
	nose.mesh = nm
	nose.material_override = nose_mat
	nose.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	nose.position = Vector3(0.42, 0.0, 0.0)
	nose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(nose)

	flame = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	flame.mesh = sm
	flame.material_override = fire_mat
	flame.position = Vector3(-0.38, 0.0, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
