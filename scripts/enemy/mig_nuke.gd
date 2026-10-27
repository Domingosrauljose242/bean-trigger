extends StaticBody3D
## Missil nuclear do MiG (nivel 11). Lento e enorme: voa em linha reta para onde o player
## estava ao ser lancado e, ao tocar em chao/parede/player, explode com um raio gigante.
##
## Como sobreviver (nenhum e obrigatorio, ha varias saidas):
##  - fugir para fora do raio (voa devagar e o aviso e longo);
##  - abrigar-se atras de cobertura/muro: a explosao respeita a linha de visao (Explosion.detonate);
##  - abrir o Pulso Eletrico a tempo: com o domo ativo a explosao nao fere o player;
##  - ABATE-LO ao longe: esta no grupo "explosive" (balas, sniper e explosoes ferem-no), tem `hp`
##    de vida e rebenta no ar sem chegar ao player (longe do player nao faz mal).
## Explosao ENEMY: fere o player e barris, nao os inimigos. Visual feito em codigo.

const NUKE_FX := preload("res://scripts/fx/nuke_fx.gd")

@export var speed: float = 8.0
## raio da explosao (m): o ecra tem ~45 m de largura, por isso apanha cerca de 1/3 dele
@export var blast_radius: float = 14.0
## dano no centro (cai a 50 % na borda; o player do nivel 11 tem 2000 de vida)
@export var damage: int = 500
## vida: quanto dano de tiro e preciso para o abater em voo
@export var hp: int = 30
@export var lifetime: float = 7.0

# o MiG define isto antes do add_child
var dir: Vector3 = Vector3.DOWN
## true depois de explodir (o resto do jogo ignora corpos com dead = true)
var dead: bool = false

var _age: float = 0.0
var _flame: MeshInstance3D
var _tag: Label3D


func _ready() -> void:
	add_to_group("explosive")
	collision_layer = 1
	collision_mask = 0
	dir.z = 0.0
	dir = dir.normalized()
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.7
	cs.shape = sh
	add_child(cs)
	_build_visual()
	_orient()


func _physics_process(delta: float) -> void:
	if dead:
		return
	_age += delta
	if _age >= lifetime:
		_explode(global_position)
		return
	var motion: Vector3 = dir * speed * delta
	# raycast a frente: chao, paredes, blocos e o proprio player (layer 1)
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + motion + dir * 0.7)
	q.exclude = [get_rid()]
	q.collision_mask = 1
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_explode((hit.position as Vector3) - dir * 0.2)
		return
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl != null and global_position.distance_to(AimMath.aim_point(pl)) < 1.4:
		_explode(global_position)
		return
	global_position += motion
	global_position.z = 0.0
	_orient()
	if _flame != null:
		_flame.scale = Vector3.ONE * randf_range(0.9, 1.5)
	if _tag != null:
		_tag.global_position = global_position + Vector3(0.0, 1.8, 0.0)
		_tag.visible = int(_age * 6.0) % 2 == 0


## Tiros, sniper e outras explosoes: abatem-no em voo.
func take_damage(amount: int) -> void:
	if dead:
		return
	hp -= amount
	Fx.spark(get_tree(), global_position)
	Fx.sfx(get_tree(), "hit", -8.0, 0.7)
	if hp <= 0:
		_explode(global_position)


func _explode(pos: Vector3) -> void:
	if dead:
		return
	dead = true
	global_position = pos
	# ignora o proprio corpo na linha de visao; dead = true impede que se fira a si mesmo
	Explosion.detonate(get_tree(), pos, blast_radius, damage, Explosion.ENEMY, [get_rid()])
	var fx := NUKE_FX.new()
	fx.radius = blast_radius
	get_tree().current_scene.add_child(fx)
	fx.global_position = pos
	Fx.shake(get_tree(), 1.0)
	GameFlow.haptic(150)
	queue_free()


func _orient() -> void:
	rotation = Vector3(0.0, 0.0, atan2(dir.y, dir.x))


func _build_visual() -> void:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.3, 0.32, 0.22)
	body_mat.emission_enabled = true
	body_mat.emission = Color(0.3, 0.32, 0.22)
	body_mat.emission_energy_multiplier = 0.5
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color(1.0, 0.85, 0.1)
	band_mat.emission_enabled = true
	band_mat.emission = Color(1.0, 0.85, 0.1)
	band_mat.emission_energy_multiplier = 1.2
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(0.95, 0.1, 0.08)
	nose_mat.emission_enabled = true
	nose_mat.emission = Color(0.95, 0.1, 0.08)
	nose_mat.emission_energy_multiplier = 2.0
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.6, 0.1)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.45, 0.05)
	fire_mat.emission_energy_multiplier = 3.0
	# corpo gordo: cilindro deitado ao longo de +X
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.38
	cm.bottom_radius = 0.38
	cm.height = 2.2
	body.mesh = cm
	body.material_override = body_mat
	body.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	# faixa de aviso amarela
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.4
	bm.bottom_radius = 0.4
	bm.height = 0.3
	band.mesh = bm
	band.material_override = band_mat
	band.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	band.position = Vector3(0.2, 0.0, 0.0)
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(band)
	# ponta vermelha
	var nose := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.0
	nm.bottom_radius = 0.38
	nm.height = 0.8
	nose.mesh = nm
	nose.material_override = nose_mat
	nose.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	nose.position = Vector3(1.5, 0.0, 0.0)
	nose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(nose)
	# patilhas
	for s in [1.0, -1.0]:
		var fin := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.6, 0.7, 0.08)
		fin.mesh = fm
		fin.material_override = body_mat
		fin.position = Vector3(-0.95, 0.0, 0.0)
		fin.rotation_degrees = Vector3(s * 90.0, 0.0, 0.0)
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fin)
	# chama
	_flame = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	_flame.mesh = sm
	_flame.material_override = fire_mat
	_flame.position = Vector3(-1.35, 0.0, 0.0)
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame)
	# aviso a piscar por cima (nao roda com o missil: billboard)
	_tag = Label3D.new()
	_tag.text = "!! NUKE !!"
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.pixel_size = 0.014
	_tag.font_size = 48
	_tag.outline_size = 10
	_tag.modulate = Color(1.0, 0.2, 0.15)
	_tag.top_level = true
	add_child(_tag)
