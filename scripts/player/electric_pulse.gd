extends Node3D
# Pulso Eletrico (ESPECIAL). Domo de eletricidade que expande a volta do player:
#  - apaga as balas inimigas que o tocam (grupo "enemy_bullet");
#  - atordoa uma vez cada inimigo que o anel alcanca (enemy.stun);
#  - trava o tiro hitscan da sniper inimiga (block_point, chamado pelo enemy.gd).
# Criado por codigo pelo Player, como filho dele (acompanha-o). Sem assets: malhas
# simples e arcos aleatorios. Conta o tempo REAL (nao o do jogo), para o slow
# motion da mira de explosivo nao o alongar.

# Configurar ANTES do add_child (o Player faz isso).
var radius: float = 3.5
var expand_time: float = 0.4
var duration: float = 2.5
var stun_time: float = 1.0

const FADE_TIME: float = 0.35
const ARC_COUNT: int = 6
const ARC_REFRESH: float = 0.06
const MAX_REAL_DT: float = 0.05

var age: float = 0.0
var current_radius: float = 0.0
var stunned: Dictionary = {}
var dome: MeshInstance3D
var rim: MeshInstance3D
var dome_mat: StandardMaterial3D
var rim_mat: StandardMaterial3D
var arc_mat: StandardMaterial3D
var arcs: Array[MeshInstance3D] = []
var arc_timer: float = 0.0


func _ready() -> void:
	dome_mat = _make_mat(Color(0.45, 0.8, 1.0, 0.16))
	rim_mat = _make_mat(Color(0.85, 0.97, 1.0, 0.95))
	arc_mat = _make_mat(Color(0.9, 0.98, 1.0, 1.0))

	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	dome = MeshInstance3D.new()
	dome.mesh = sphere
	dome.material_override = dome_mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)

	var torus := TorusMesh.new()
	torus.inner_radius = 0.97
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	rim = MeshInstance3D.new()
	rim.mesh = torus
	rim.material_override = rim_mat
	# o toro nasce deitado (plano XZ): levanta-o para ficar de frente para a camara lateral
	rim.rotation.x = PI / 2.0
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rim)

	for i in ARC_COUNT:
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 0.05, 0.05)
		var arc := MeshInstance3D.new()
		arc.mesh = box
		arc.material_override = arc_mat
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arc.visible = false
		add_child(arc)
		arcs.append(arc)

	global_position = _center()
	_update_visual(0.0)


func _make_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	return m


# Centro do domo: o centro do corpo do player (nao os pes).
func _center() -> Vector3:
	var host := get_parent()
	if host is Node3D:
		return AimMath.aim_point(host)
	return global_position


func _physics_process(delta: float) -> void:
	var host := get_parent()
	if host == null or host.get("is_dead") == true:
		queue_free()
		return
	# tempo real: em _physics_process o delta e fixo e o time_scale muda o ritmo dos ticks.
	# O teto evita um salto grande durante o hit-stop (time_scale 0,05).
	var real_dt: float = minf(delta / maxf(Engine.time_scale, 0.001), MAX_REAL_DT)
	age += real_dt
	if age >= duration + FADE_TIME:
		queue_free()
		return

	var t: float = clampf(age / maxf(expand_time, 0.01), 0.0, 1.0)
	# expansao rapida no inicio e a abrandar (ease-out)
	current_radius = radius * (1.0 - pow(1.0 - t, 3.0))
	global_position = _center()

	if is_blocking():
		_block_bullets()
		_block_grenades()
		_stun_enemies()
	_update_visual(real_dt)


# true enquanto o domo bloqueia e atordoa (depois de duration so se apaga).
func is_blocking() -> bool:
	return age <= duration and current_radius > 0.05


func _block_bullets() -> void:
	var c: Vector3 = global_position
	var blocked: bool = false
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		var bp: Vector3 = (b as Node3D).global_position
		if Vector2(bp.x - c.x, bp.y - c.y).length() <= current_radius:
			Fx.spark(get_tree(), bp)
			b.queue_free()
			blocked = true
	if blocked:
		Fx.sfx(get_tree(), "hit", -12.0, 1.6)


# Granadas inimigas que entram no domo sao desarmadas (sem explosao).
# As tuas passam a vontade (atacar de dentro para fora continua a valer).
func _block_grenades() -> void:
	var c: Vector3 = global_position
	var blocked: bool = false
	for g in get_tree().get_nodes_in_group("grenade"):
		if not is_instance_valid(g) or (g as Node).is_queued_for_deletion():
			continue
		if int(g.get("source")) != Explosion.ENEMY:
			continue
		var gp: Vector3 = (g as Node3D).global_position
		if Vector2(gp.x - c.x, gp.y - c.y).length() <= current_radius:
			Fx.spark(get_tree(), gp)
			g.queue_free()
			blocked = true
	if blocked:
		Fx.sfx(get_tree(), "hit", -12.0, 1.6)


func _stun_enemies() -> void:
	var c: Vector3 = global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not (e is Node3D):
			continue
		var id: int = e.get_instance_id()
		if stunned.has(id) or e.get("dead") == true:
			continue
		var ep: Vector3 = AimMath.aim_point(e)
		if Vector2(ep.x - c.x, ep.y - c.y).length() > current_radius:
			continue
		stunned[id] = true
		# pequeno empurrao para fora do domo, para o jogador ler o efeito
		if e.has_method("apply_knockback"):
			e.apply_knockback(Vector3(signf(ep.x - c.x), 0.0, 0.0), 4.0)
		if e.has_method("stun"):
			e.stun(stun_time)
		Fx.spark(get_tree(), ep)


# Ponto onde o segmento a->b toca o domo (so no plano XY); null se nao toca ou
# se o domo ja nao bloqueia. Usado pelo hitscan da sniper inimiga.
func block_point(a: Vector3, b: Vector3) -> Variant:
	if not is_blocking():
		return null
	var c: Vector3 = global_position
	var p := Vector2(a.x - c.x, a.y - c.y)
	var d := Vector2(b.x - a.x, b.y - a.y)
	var r: float = current_radius
	var aa: float = d.dot(d)
	if aa < 0.0001:
		return null
	if p.length() <= r:
		return a
	var bb: float = 2.0 * p.dot(d)
	var cc: float = p.dot(p) - r * r
	var disc: float = bb * bb - 4.0 * aa * cc
	if disc < 0.0:
		return null
	var t: float = (-bb - sqrt(disc)) / (2.0 * aa)
	if t < 0.0 or t > 1.0:
		return null
	return Vector3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z)


func _update_visual(real_dt: float) -> void:
	var r: float = maxf(current_radius, 0.01)
	dome.scale = Vector3.ONE * r
	rim.scale = Vector3.ONE * r
	var fade: float = 1.0
	if age > duration:
		fade = clampf(1.0 - (age - duration) / FADE_TIME, 0.0, 1.0)
	var flicker: float = 0.8 + 0.2 * sin(age * 55.0)
	dome_mat.albedo_color.a = 0.16 * fade * flicker
	rim_mat.albedo_color.a = 0.95 * fade
	arc_mat.albedo_color.a = fade
	# arcos: faiscas curtas encostadas ao domo, sorteadas de novo a cada ARC_REFRESH
	arc_timer -= real_dt
	if arc_timer > 0.0:
		return
	arc_timer = ARC_REFRESH
	for arc in arcs:
		var ang: float = randf() * TAU
		var length: float = randf_range(0.5, 1.1)
		var rr: float = r * randf_range(0.9, 1.0)
		arc.position = Vector3(cos(ang) * rr, sin(ang) * rr, 0.0)
		arc.rotation = Vector3(0.0, 0.0, ang + PI / 2.0 + randf_range(-0.6, 0.6))
		arc.scale = Vector3(length, 1.0, 1.0)
		arc.visible = r > 0.5
