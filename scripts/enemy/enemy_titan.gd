extends "res://scripts/enemy/enemy_minigun.gd"
# Titan: robo gigante (o dobro da altura do player: capsula 3,6 m vs 1,8 m).
# Usa SEMPRE a metralhadora do minigun (aviso, rajada longa, pausa) e, de vez em
# quando, em vez de comecar uma rajada, para e lanca misseis:
#  - A cada 3-4 rajadas (missile_every_min/max) o proximo ataque e uma salva de misseis.
#  - Aviso: para, "!!" vermelho e o lancador (ombro) acende durante missile_windup_time.
#    Perder o player de vista ou o alcance cancela a salva.
#  - Salva de missile_count misseis em leque pequeno, mirados no momento do disparo.
#  - Morto o Titan, os misseis ainda no ar desaparecem (sem explosao).
#  - Herda do minigun: pesado (pouco knockback), nao cai de bordas, pulso o atordoa.
# Visual grey-box criado por codigo (torso = mesh da cena; pernas, cabeca, visor,
# canhao e lancador sao adicionados em _build_rig).

@export_group("Missil")
@export var missile_scene: PackedScene
@export var missile_count: int = 2
@export var missile_windup_time: float = 0.9
# a cada quantas rajadas vem uma salva de misseis (sorteado entre min e max)
@export var missile_every_min: int = 3
@export var missile_every_max: int = 4
# pausa depois da salva (janela para atacar)
@export var missile_rest_time: float = 1.4
@export var missile_speed: float = 15.0
@export var missile_damage: int = 55
@export var missile_blast_radius: float = 2.6
@export var missile_lifetime: float = 3.0
# abertura do leque entre misseis (graus)
@export var missile_spread_deg: float = 9.0
# de onde sai o missil, relativo ao centro (x segue a direcao em que olha)
@export var missile_spawn_x: float = 0.5
@export var missile_spawn_y: float = 1.95

var _missile_windup: float = 0.0
var _bursts_since_missile: int = 0
var _missile_every: int = 3
var _missiles: Array[Node] = []
var _rig: Node3D
var _pod_mat: StandardMaterial3D


func _ready() -> void:
	super._ready()
	if missile_scene == null:
		missile_scene = load("res://scenes/enemy/enemy_missile.tscn")
	_missile_every = randi_range(missile_every_min, maxi(missile_every_max, missile_every_min))
	_build_rig()
	# barra de vida e marca de alerta acima da cabeca gigante
	if bar_root != null:
		bar_root.position = Vector3(0.0, 2.4, 0.0)
		bar_root.scale = Vector3(2.0, 2.0, 1.0)
	if alert_mark != null:
		alert_mark.position = Vector3(0.0, 3.0, 0.0)
		alert_mark.font_size = 140


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if dead:
		return
	_update_rig()


# Decide o proximo ataque: salva de misseis quando chega a vez, senao rajada normal.
func _run_phases(delta: float, can_start: bool) -> void:
	if _missile_windup > 0.0:
		velocity.x = 0.0
		if not can_start:
			# perdeu o player de vista ou de alcance: cancela a salva
			_missile_windup = 0.0
			cooldown = 0.6
			return
		_missile_windup -= delta
		if _missile_windup <= 0.0:
			_fire_missiles()
			cooldown = missile_rest_time
		return
	if _phase == Phase.REST and can_start and cooldown <= 0.0 and _bursts_since_missile >= _missile_every:
		_missile_windup = missile_windup_time
		_bursts_since_missile = 0
		_missile_every = randi_range(missile_every_min, maxi(missile_every_max, missile_every_min))
		Fx.sfx(get_tree(), "heavy", -8.0, 0.5)
		return
	super._run_phases(delta, can_start)


# Conta so as rajadas que chegaram a disparar (nao os cancelamentos no aquecimento).
func _end_burst(with_rest: bool) -> void:
	var was_fire: bool = _phase == Phase.FIRE
	super._end_burst(with_rest)
	if was_fire and with_rest:
		_bursts_since_missile += 1


func stun(duration: float) -> void:
	_missile_windup = 0.0
	super.stun(duration)


func _fire_missiles() -> void:
	if missile_scene == null:
		return
	var spawn: Vector3 = global_position + Vector3(facing * missile_spawn_x, missile_spawn_y, 0.0)
	# em REST (a salva acontece nele) devolve a mira normal da base, com cone aim_max_angle
	var base_dir: Vector3 = _aim_direction(spawn)
	var n: int = maxi(missile_count, 1)
	for i in n:
		var m = missile_scene.instantiate()
		var off: float = (float(i) - float(n - 1) * 0.5) * missile_spread_deg
		m.dir = base_dir.rotated(Vector3.BACK, deg_to_rad(off)).normalized()
		m.locked_z = locked_z
		m.missile_speed = missile_speed
		m.damage = missile_damage
		m.blast_radius = missile_blast_radius
		m.lifetime = missile_lifetime
		get_tree().current_scene.add_child(m)
		m.global_position = spawn
		_missiles.append(m)
	Fx.sfx(get_tree(), "heavy", -6.0, 1.0)
	Fx.shake(get_tree(), 0.1)


# "!!" vermelho durante o aviso da salva; fora disso o comportamento normal.
func _update_alert_mark() -> void:
	if alert_mark != null and not dead and _missile_windup > 0.0:
		alert_mark.text = "!!"
		alert_mark.modulate = Color(1.0, 0.2, 0.15)
		alert_mark.visible = true
		return
	super._update_alert_mark()


# Morto o Titan, os misseis ainda no ar desaparecem (sem explosao).
func _die() -> void:
	for m in _missiles:
		if is_instance_valid(m) and not m.is_queued_for_deletion():
			Fx.spark(get_tree(), (m as Node3D).global_position)
			m.queue_free()
	_missiles.clear()
	super._die()


# A capsula e grande e a origem fica no centro: o raio de chao parte mais a frente.
func _ground_ahead(dir: float) -> bool:
	var from := global_position + Vector3(dir * 1.2, 0.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -(max_drop + 1.8), 0.0))
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ---------------------------------------------------------------- visual

func _rig_mesh(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	_rig.add_child(mi)
	return mi


func _rig_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _rig_mesh(bm, mat, pos)


# O rig e modelado a olhar para +x e roda PI quando o Titan olha para -x.
func _build_rig() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.2, 0.21, 0.25)
	steel.metallic = 0.6
	steel.roughness = 0.5
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.1)
	var visor := StandardMaterial3D.new()
	visor.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	visor.albedo_color = Color(1.0, 0.1, 0.08)
	_pod_mat = StandardMaterial3D.new()
	_pod_mat.albedo_color = Color(0.35, 0.12, 0.1)
	_pod_mat.emission = Color(1.0, 0.3, 0.1)

	# pernas (chao em y = -1.8)
	_rig_box(Vector3(0.6, 1.1, 0.7), Vector3(0.35, -1.25, 0.0), steel)
	_rig_box(Vector3(0.6, 1.1, 0.7), Vector3(-0.35, -1.25, 0.0), steel)
	# cabeca e visor (topo em y = 1.8)
	_rig_box(Vector3(0.8, 0.5, 0.8), Vector3(0.1, 1.55, 0.0), steel)
	_rig_box(Vector3(0.12, 0.14, 0.5), Vector3(0.52, 1.58, 0.0), visor)
	# metralhadora: ombro, corpo e cano apontados a +x (a boca fica em x = 2,1)
	_rig_box(Vector3(0.5, 0.6, 0.5), Vector3(0.7, 0.7, 0.0), dark)
	_rig_box(Vector3(0.9, 0.45, 0.5), Vector3(0.9, 0.4, 0.0), dark)
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.13
	barrel.bottom_radius = 0.13
	barrel.height = 1.5
	var bi := _rig_mesh(barrel, steel, Vector3(1.3, 0.4, 0.0))
	bi.rotation = Vector3(0.0, 0.0, PI * 0.5)
	# lancador de misseis no ombro de tras, inclinado para a frente
	var pod := _rig_box(Vector3(0.9, 0.5, 0.7), Vector3(-0.5, 1.35, 0.0), _pod_mat)
	pod.rotation = Vector3(0.0, 0.0, deg_to_rad(20.0))


func _update_rig() -> void:
	if _rig == null:
		return
	_rig.rotation.y = 0.0 if facing >= 0.0 else PI
	if _pod_mat == null:
		return
	if _missile_windup > 0.0:
		var t: float = 1.0 - clampf(_missile_windup / maxf(missile_windup_time, 0.01), 0.0, 1.0)
		_pod_mat.emission_enabled = true
		_pod_mat.emission_energy_multiplier = lerpf(0.5, 3.0, t)
	else:
		_pod_mat.emission_enabled = false
