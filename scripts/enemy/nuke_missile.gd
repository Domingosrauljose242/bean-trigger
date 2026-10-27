extends Node3D
## Missil nuclear do MiG (nivel 11): arma rara, lenta e MUITO telegrafada.
##
## - Voa em linha reta (nao persegue) ate ao ponto marcado no momento do disparo (os pes do player)
##   e detona 1 m acima do chao.
## - Desde o lancamento mostra a zona de perigo: faixa vermelha no chao e cupula translucida com o
##   raio da explosao. Quem esta fora do raio, ou escondido atras de cobertura, nao leva dano
##   (Explosion tem linha de visao: muros e corpos tapam).
## - Explosao gigante (blast_radius), dano alto (queda ate 50% na borda), clarao no ecra, bola de fogo,
##   onda de choque e cogumelo. Explosion.ENEMY: fere player, refens e barris; os inimigos nao.
## Usa-se assim (o MiG): new(), definir as propriedades, add_child() e launch(origem, alvo).

var missile_speed: float = 10.0
var blast_radius: float = 20.0
var damage: int = 300
## seguranca: detona onde estiver passado este tempo
var max_lifetime: float = 9.0

var _target: Vector3 = Vector3.ZERO
var _ground_y: float = 0.0
var _dir: Vector3 = Vector3.DOWN
var _age: float = 0.0
var _smoke_t: float = 0.0
var _done: bool = false
var _launched: bool = false
var _flame: MeshInstance3D
var _dome_mat: StandardMaterial3D
var _band_mat: StandardMaterial3D


func _ready() -> void:
	_build_visual()


## Chamado depois do add_child: posiciona, fixa o alvo e mostra a zona de perigo.
func launch(from: Vector3, aim_feet: Vector3) -> void:
	global_position = from
	_ground_y = aim_feet.y
	_target = Vector3(aim_feet.x, aim_feet.y + 1.0, 0.0)
	_dir = (_target - from)
	_dir.z = 0.0
	if _dir.length() < 0.1:
		_dir = Vector3.DOWN
	_dir = _dir.normalized()
	rotation = Vector3(0.0, 0.0, atan2(_dir.y, _dir.x))
	_build_marker()
	_launched = true
	Fx.sfx(get_tree(), "heavy", -2.0, 0.4)


func _physics_process(delta: float) -> void:
	if _done or not _launched:
		return
	_age += delta
	var to: Vector3 = _target - global_position
	var step: float = missile_speed * delta
	if to.length() <= step + 0.05:
		global_position = _target
		_detonate()
		return
	if _age >= max_lifetime:
		_detonate()
		return
	global_position += to.normalized() * step
	global_position.z = 0.0
	if _flame != null:
		_flame.scale = Vector3.ONE * randf_range(0.8, 1.5)
	_smoke_t -= delta
	if _smoke_t <= 0.0:
		_smoke_t = 0.06
		Fx.burst(get_tree(), global_position - _dir * 1.5, Color(0.35, 0.35, 0.35), 2, 1.5, 0.35, 0.8)


func _process(_delta: float) -> void:
	if _done or _dome_mat == null:
		return
	# a zona de perigo pulsa
	var k: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
	_dome_mat.albedo_color = Color(1.0, 0.15, 0.1, 0.05 + 0.07 * k)
	_band_mat.albedo_color = Color(1.0, 0.15, 0.1, 0.25 + 0.3 * k)


func _detonate() -> void:
	if _done:
		return
	_done = true
	var tree := get_tree()
	var pos: Vector3 = global_position
	var scene: Node = tree.current_scene
	Explosion.detonate(tree, pos, blast_radius, damage, Explosion.ENEMY)
	Fx.shake(tree, 1.0)
	Fx.sfx(tree, "boom", 2.0, 0.45)
	Fx.sfx(tree, "death", 0.0, 0.4)
	if scene != null:
		_fx_fireball(scene, pos)
		_fx_ring(scene, pos)
		_fx_mushroom(scene, pos)
		_fx_flash(scene)
	queue_free()


# ---------------------------------------------------------------- efeitos da detonacao
func _fx_fireball(scene: Node, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	mi.mesh = sm
	var mat := _glow_mat(Color(1.0, 0.75, 0.3, 0.95))
	mi.material_override = mat
	scene.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * 0.5
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * blast_radius * 0.8, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.8)
	tw.chain().tween_callback(mi.queue_free)


# Anel de choque a expandir (vertical, virado para a camera).
func _fx_ring(scene: Node, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	mi.mesh = tm
	var mat := _glow_mat(Color(1.0, 0.95, 0.8, 0.9))
	mi.material_override = mat
	scene.add_child(mi)
	mi.global_position = pos
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	mi.scale = Vector3.ONE * 1.0
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * blast_radius * 1.3, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.9)
	tw.chain().tween_callback(mi.queue_free)


# Cogumelo: haste que sobe e capuz que cresce e sobe, a desvanecer.
func _fx_mushroom(scene: Node, pos: Vector3) -> void:
	var stem_mat := _glow_mat(Color(0.9, 0.45, 0.15, 0.85))
	var cap_mat := _glow_mat(Color(1.0, 0.55, 0.2, 0.85))
	var root := Node3D.new()
	scene.add_child(root)
	root.global_position = Vector3(pos.x, _ground_y, 0.0)
	root.scale = Vector3(blast_radius * 0.12, 0.1, blast_radius * 0.12)
	var stem := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	stem.mesh = cm
	stem.material_override = stem_mat
	stem.position = Vector3(0.0, 0.5, 0.0)
	root.add_child(stem)
	var cap := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	cap.mesh = sm
	cap.material_override = cap_mat
	scene.add_child(cap)
	cap.global_position = Vector3(pos.x, _ground_y + 1.0, 0.0)
	cap.scale = Vector3.ONE
	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(root, "scale:y", blast_radius * 0.9, 2.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(cap, "global_position:y", _ground_y + blast_radius * 0.9, 2.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(cap, "scale", Vector3(blast_radius * 0.55, blast_radius * 0.32, blast_radius * 0.55), 2.2).set_ease(Tween.EASE_OUT)
	tw.tween_property(stem_mat, "albedo_color:a", 0.0, 3.2).set_delay(0.6)
	tw.tween_property(cap_mat, "albedo_color:a", 0.0, 3.2).set_delay(0.6)
	tw.chain().tween_callback(root.queue_free)
	tw.tween_callback(cap.queue_free)


# Clarao branco no ecra inteiro.
func _fx_flash(scene: Node) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var rect := ColorRect.new()
	rect.color = Color(1.0, 1.0, 0.92, 0.85)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	scene.add_child(layer)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tw := rect.create_tween()
	tw.tween_property(rect, "color:a", 0.0, 1.4)
	tw.tween_callback(layer.queue_free)


func _glow_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	return m


# ---------------------------------------------------------------- zona de perigo
# Fica no mundo (top_level): nao anda com o missil.
func _build_marker() -> void:
	var root := Node3D.new()
	root.top_level = true
	add_child(root)
	root.global_position = Vector3(_target.x, _ground_y, 0.0)
	_dome_mat = _glow_mat(Color(1.0, 0.15, 0.1, 0.08))
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = blast_radius
	sm.height = blast_radius * 2.0
	dome.mesh = sm
	dome.material_override = _dome_mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dome)
	_band_mat = _glow_mat(Color(1.0, 0.15, 0.1, 0.4))
	var band := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(blast_radius * 2.0, 0.06, 5.0)
	band.mesh = bm
	band.material_override = _band_mat
	band.position = Vector3(0.0, 0.05, 0.0)
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(band)


# ---------------------------------------------------------------- visual do missil (+X = frente)
func _build_visual() -> void:
	var body_mat := _lit_mat(Color(0.55, 0.58, 0.5), 0.4)
	var band_mat := _lit_mat(Color(1.0, 0.85, 0.1), 1.2)
	var nose_mat := _lit_mat(Color(0.9, 0.15, 0.1), 1.0)
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.albedo_color = Color(1.0, 0.6, 0.1)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.45, 0.05)
	fire_mat.emission_energy_multiplier = 3.0
	_cyl(Vector3.ZERO, 0.32, 0.32, 2.6, body_mat)
	_cyl(Vector3(0.2, 0.0, 0.0), 0.34, 0.34, 0.4, band_mat)
	_cyl(Vector3(1.55, 0.0, 0.0), 0.0, 0.32, 0.7, nose_mat, true)
	var fin_a := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.6, 1.2, 0.08)
	fin_a.mesh = fm
	fin_a.material_override = body_mat
	fin_a.position = Vector3(-1.1, 0.0, 0.0)
	add_child(fin_a)
	var fin_b := MeshInstance3D.new()
	var fm2 := BoxMesh.new()
	fm2.size = Vector3(0.6, 0.08, 1.2)
	fin_b.mesh = fm2
	fin_b.material_override = body_mat
	fin_b.position = Vector3(-1.1, 0.0, 0.0)
	add_child(fin_b)
	_flame = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.45
	sph.height = 0.9
	_flame.mesh = sph
	_flame.material_override = fire_mat
	_flame.position = Vector3(-1.7, 0.0, 0.0)
	add_child(_flame)


func _lit_mat(c: Color, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = glow
	return m


# Cilindro deitado ao longo de +X (nose = cone a apontar para +X).
func _cyl(pos: Vector3, top_r: float, bottom_r: float, h: float, mat: Material, nose: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bottom_r
	cm.height = h
	mi.mesh = cm
	mi.material_override = mat
	mi.rotation_degrees = Vector3(0.0, 0.0, -90.0 if nose else 90.0)
	mi.position = pos
	add_child(mi)
