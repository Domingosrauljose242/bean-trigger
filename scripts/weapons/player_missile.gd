extends Node3D
# Missil do player (arma "Missil", nivel 11).
#  - Sai do Muzzle na direcao da mira manual (arrasto, como a sniper) e voa em linha reta.
#  - Um raycast por tick (do ponto anterior ao novo) detecta o primeiro obstaculo:
#      * helicoptero (corpo na layer 8, pai com take_missile_hit) -> tira missile_hit_damage de vida;
#      * inimigo / barril / parede / chao -> explode em area (Explosion.PLAYER: fere
#        inimigos e barris, nunca o player).
#  - Balas e sniper tambem ferem helicopteros, mas so na fase de ataque (ver heli_dropper.gd).
#  - Passado "lifetime" apaga-se sem explodir.

@export var missile_speed: float = 40.0
@export var blast_damage: int = 80
@export var blast_radius: float = 3.0
@export var lifetime: float = 1.8

# o Player define estes antes do add_child
var dir: Vector3 = Vector3.RIGHT
var owner_rid: RID

var _age: float = 0.0
var _exploded: bool = false
var _flame: MeshInstance3D


func _ready() -> void:
	dir.z = 0.0
	dir = dir.normalized()
	_build_visual()
	_orient()


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	_age += delta
	if _age >= lifetime:
		Fx.spark(get_tree(), global_position)
		queue_free()
		return
	var from: Vector3 = global_position
	var to: Vector3 = from + dir * missile_speed * delta
	var q := PhysicsRayQueryParameters3D.create(from, to + dir * 0.3)
	if owner_rid.is_valid():
		q.exclude = [owner_rid]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_impact(hit)
		return
	global_position = to
	global_position.z = 0.0
	_orient()
	if _flame != null:
		_flame.scale = Vector3.ONE * randf_range(0.8, 1.4)


func _impact(hit: Dictionary) -> void:
	_exploded = true
	var pos: Vector3 = (hit.position as Vector3) - dir * 0.1
	global_position = pos
	var col = hit.collider
	var heli: Node = null
	if col is Node:
		var p: Node = (col as Node).get_parent()
		if p != null and p.has_method("take_missile_hit"):
			heli = p
	if heli != null:
		heli.take_missile_hit()
		Fx.explosion(get_tree(), pos, 1.6)
	else:
		Explosion.detonate(get_tree(), pos, blast_radius, blast_damage, Explosion.PLAYER)
	queue_free()


func _orient() -> void:
	rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x))


func _build_visual() -> void:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.9, 0.9, 0.95)
	body_mat.emission_enabled = true
	body_mat.emission = Color(0.9, 0.9, 0.95)
	body_mat.emission_energy_multiplier = 0.6
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(0.2, 0.9, 0.3)
	nose_mat.emission_enabled = true
	nose_mat.emission = Color(0.2, 0.9, 0.3)
	nose_mat.emission_energy_multiplier = 1.2
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.6, 0.1)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.45, 0.05)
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

	_flame = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	_flame.mesh = sm
	_flame.material_override = fire_mat
	_flame.position = Vector3(-0.4, 0.0, 0.0)
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame)
