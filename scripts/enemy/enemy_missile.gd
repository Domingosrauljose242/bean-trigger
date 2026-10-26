extends Area3D
# Missil reto e rapido do inimigo lancador.
#  - Sai na direcao do player (mira no momento do disparo) e voa em linha reta,
#    sem perseguir: quem se mexe ou salta depois do disparo faz o missil falhar.
#  - Tocou no player: EXPLODE (dano em area, Explosion.ENEMY).
#  - Tocou em parede/chao/barril: tambem explode (a area ainda apanha o player
#    se estiver perto; cobertura tapa a explosao).
#  - Esta no grupo "enemy_bullet": o Pulso Eletrico apaga-o sem explodir.
#  - Passado "lifetime" apaga-se sem explodir.

@export var missile_speed: float = 16.0
@export var damage: int = 50
@export var blast_radius: float = 2.2
@export var lifetime: float = 2.5

# direcao (o lancador define antes do add_child)
var dir: Vector3 = Vector3.RIGHT
var locked_z: float = 0.0
var age: float = 0.0
var exploded: bool = false
var flame: MeshInstance3D
# Bateria Tripla (trap_launcher.gd): explosao NEUTRAL e explode tambem ao tocar inimigos.
# Os valores por omissao mantem o comportamento do missil dos inimigos lancadores.
var blast_source: int = Explosion.ENEMY
var hit_enemies: bool = false


func _ready() -> void:
	add_to_group("enemy_bullet")
	body_entered.connect(_on_body_entered)
	dir.z = 0.0
	dir = dir.normalized()
	_build_visual()
	_orient()


func set_aim_direction(d: Vector3) -> void:
	dir = d.normalized()


func _physics_process(delta: float) -> void:
	if exploded:
		return
	age += delta
	if age >= lifetime:
		Fx.spark(get_tree(), global_position)
		queue_free()
		return

	var motion: Vector3 = dir * missile_speed * delta
	# raycast a frente: paredes/chao/barris (StaticBody3D) fazem-no explodir
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + motion + dir * 0.2)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col = hit.collider
		if col != null and (col is StaticBody3D or col.is_in_group("player") or (hit_enemies and col.is_in_group("enemy"))):
			global_position = hit.position - dir * 0.1
			_explode()
			return

	global_position += motion
	global_position.z = locked_z
	_orient()
	if flame != null:
		flame.scale = Vector3.ONE * randf_range(0.8, 1.4)


func _on_body_entered(body: Node3D) -> void:
	if exploded:
		return
	if body.is_in_group("player") or body is StaticBody3D or (hit_enemies and body.is_in_group("enemy")):
		_explode()


func _explode() -> void:
	if exploded:
		return
	exploded = true
	Explosion.detonate(get_tree(), global_position, blast_radius, damage, blast_source)
	Fx.shake(get_tree(), 0.3)
	queue_free()


func _orient() -> void:
	rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x))


func _build_visual() -> void:
	# Modelo vem da cena (no "Visual"); o desenho em codigo abaixo e so reserva.
	if has_node("Visual"):
		flame = get_node_or_null("Visual/Flame") as MeshInstance3D
		return
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.75, 0.75, 0.8)
	# emissao leve: o missil continua visivel em niveis com pouca ou nenhuma luz
	body_mat.emission_enabled = true
	body_mat.emission = Color(0.75, 0.75, 0.8)
	body_mat.emission_energy_multiplier = 0.6
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(0.9, 0.15, 0.1)
	nose_mat.emission_enabled = true
	nose_mat.emission = Color(0.9, 0.15, 0.1)
	nose_mat.emission_energy_multiplier = 1.0
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.6, 0.1)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.45, 0.05)
	fire_mat.emission_energy_multiplier = 2.5

	# corpo: cilindro deitado ao longo de +X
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

	# ponta: cone a apontar para +X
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

	# chama: esfera laranja atras
	flame = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	flame.mesh = sm
	flame.material_override = fire_mat
	flame.position = Vector3(-0.38, 0.0, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)
