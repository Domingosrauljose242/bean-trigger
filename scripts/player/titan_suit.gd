extends Node3D
# Traje Titan do player (pickup titan_pickup.tscn). E filho do Player, como o electric_pulse.gd.
#  - Enquanto dura, TODO o dano que o player levaria vai para a vida do Titan
#    (`health`); a vida normal fica intacta. Dano em excesso e descartado.
#  - Armas = as do Titan inimigo: minigun (resources/weapons/titan_minigun.tres,
#    equipada no arsenal enquanto dura; trocar de arma fica bloqueado) e salva de
#    misseis no botao do explosivo (G/F ou botao do explosivo; arrastar mira).
#  - Termina SO quando a vida do Titan zera: explosao so com efeito visual e
#    knockback (sem dano), o player volta ao normal e fica 2 s invulneravel.
#  - Abismo (take_damage force) tira o traje em silencio e mata o player normalmente.
# Configurar max_titan_health ANTES do add_child (o _ready transforma o player).

@export var max_titan_health: int = 400
# Valores vindos do TitanConfig (aplicados no _ready). Nao editar aqui: editar o .tres.
var config: TitanConfig
var knock_radius: float = 7.0
var knock_force: float = 14.0
var end_invulnerability: float = 2.0
var missile_cooldown: float = 2.0
var missile_clip: int = 3
var missile_shot_delay: float = 0.25
var missile_count: int = 1
var missile_speed: float = 15.0
var missile_damage: int = 55
var missile_blast_radius: float = 2.6
var missile_lifetime: float = 3.0
var missile_spread_deg: float = 9.0
var m134_spin_up_time: float = 0.8
var m134_spin_down_time: float = 0.65
var m134_heat_per_second: float = 0.18
var m134_cool_per_second: float = 0.33
var m134_overheat_lock_time: float = 2.5

const MissileScript := preload("res://scripts/player/titan_missile.gd")
const MINIGUN_PATH := "res://resources/weapons/titan_minigun.tres"
const RIG_SCENE_PATH := "res://scenes/player/titan_rig.tscn"
const MISSILE_SCENE_PATH := "res://scenes/player/titan_missile.tscn"
const STEEL_COL := Color(0.16, 0.3, 0.45)
# O rotor da M134 chega a 6.000 RPM; 3.600 da uma leitura clara no jogo sem
# contrariar a cadencia configurada de 2.000 RPM (cada cano dispara alternado).
const M134_SPIN_RPS: float = 60.0
const M134_SHOTS_PER_SECOND: float = 60.0
const M134_SOUND_INTERVAL: float = 0.10

var health: int = 0
var player
var _rig: Node3D
var _barrel_cluster: Node3D
var _steel: StandardMaterial3D
var _steel_base: Color = STEEL_COL
var _flash_until_ms: int = 0
var _barrel_spin_speed: float = 0.0
var _m134_shot_timer: float = 0.0
var _m134_sound_timer: float = 0.0
var _m134_stream: MeshInstance3D
var _m134_heat: float = 0.0
var _m134_overheated: bool = false
var _m134_overheat_left: float = 0.0
var _ending: bool = false
var _restored: bool = false
var _weapon: WeaponData
var _prev_index: int = 0
var _stored_arsenal: Array[WeaponData] = []
var _stored_mag: Dictionary = {}
var _stored_ammo: Dictionary = {}
var _old_shape: Shape3D
var _old_shape_pos: Vector3 = Vector3.ZERO
var _old_muzzle_pos: Vector3 = Vector3.ZERO
var _missile_cd: float = 0.0 # tempo que falta para recarregar o pente
var _shot_cd: float = 0.0
var _missiles_left: int = 0


func _ready() -> void:
	player = get_parent()
	health = max_titan_health
	_apply_config()
	_missiles_left = missile_clip
	_weapon = load(MINIGUN_PATH)
	_equip_weapon()
	_swap_body()
	_build_rig()
	_build_m134_stream()
	player.model.visible = false
	# a HUD troca para o modo Titan (barra de vida do Titan + botao de misseis)
	player.titan_changed.emit(true, health, max_titan_health)
	Fx.sfx(get_tree(), "special", -2.0)
	Fx.shake(get_tree(), 0.6)
	GameFlow.haptic(60)


func _apply_config() -> void:
	if config == null:
		return
	knock_radius = config.knock_radius
	knock_force = config.knock_force
	end_invulnerability = config.end_invulnerability
	missile_cooldown = config.missile_cooldown
	missile_clip = config.missile_clip
	missile_shot_delay = config.missile_shot_delay
	missile_count = config.missile_count
	missile_speed = config.missile_speed
	missile_damage = config.missile_damage
	missile_blast_radius = config.missile_blast_radius
	missile_lifetime = config.missile_lifetime
	missile_spread_deg = config.missile_spread_deg
	m134_spin_up_time = config.m134_spin_up_time
	m134_spin_down_time = config.m134_spin_down_time
	m134_heat_per_second = config.m134_heat_per_second
	m134_cool_per_second = config.m134_cool_per_second
	m134_overheat_lock_time = config.m134_overheat_lock_time


func _physics_process(delta: float) -> void:
	if _ending:
		return
	_missile_cd = maxf(_missile_cd - delta, 0.0)
	_shot_cd = maxf(_shot_cd - delta, 0.0)
	if _missiles_left <= 0 and _missile_cd <= 0.0:
		_missiles_left = missile_clip
	var right: bool = player.facing_right
	_rig.rotation.y = 0.0 if right else PI
	_update_m134_spin(delta)
	# A linha de fogo cruza o centro dos inimigos normais (capsula de 1,8 m).
	# Em 1,3 m, a minigun passava por cima deles ao disparar reto.
	player.muzzle.position = Vector3(2.0 if right else -2.0, 0.9, 0.0)
	_update_m134_fire(delta)
	_steel.albedo_color = Color(1.0, 1.0, 1.0) if Time.get_ticks_msec() < _flash_until_ms else _steel_base


# O motor eletrico acelera os seis canos antes e durante o disparo; ao soltar,
# o conjunto perde rotacao gradualmente. Cada cano ocupa uma fase diferente do
# ciclo Gatling, distribuindo calor e permitindo a alta cadencia.
func _update_m134_spin(delta: float) -> void:
	if _barrel_cluster == null:
		return
	var max_speed: float = TAU * M134_SPIN_RPS
	var target_speed: float = max_speed if _m134_can_spin_up() else 0.0
	var duration: float = m134_spin_up_time if target_speed > _barrel_spin_speed else m134_spin_down_time
	var acceleration: float = max_speed / maxf(duration, 0.01)
	_barrel_spin_speed = move_toward(_barrel_spin_speed, target_speed, acceleration * delta)
	_barrel_cluster.rotation.x = fposmod(_barrel_cluster.rotation.x + _barrel_spin_speed * delta, TAU)


func _m134_wants_fire() -> bool:
	return (Input.is_action_pressed("shoot") or player.touch_fire_held or player.mouse_held) and not player.is_dead and not player.special_active


func _m134_can_spin_up() -> bool:
	return _m134_wants_fire() and not _m134_overheated


# A M134 e disparada aqui, separada por completo do temporizador das armas
# normais. Primeiro os canos aceleram; disparar continuamente enche a barra
# de calor e bloqueia a arma ate ela arrefecer.
func _update_m134_fire(delta: float) -> void:
	var wants_fire := _m134_wants_fire()
	if _m134_overheated:
		_m134_heat = maxf(_m134_heat - m134_cool_per_second * delta, 0.0)
		_m134_overheat_left = maxf(_m134_overheat_left - delta, 0.0)
		if _m134_heat <= 0.01 and _m134_overheat_left <= 0.0:
			_m134_overheated = false
		if _m134_stream != null:
			_m134_stream.visible = false
		return
	var spin_ready: bool = wants_fire and _barrel_spin_speed >= TAU * M134_SPIN_RPS * 0.95
	if _m134_stream != null:
		_m134_stream.visible = spin_ready
	if not spin_ready:
		_m134_heat = maxf(_m134_heat - m134_cool_per_second * delta, 0.0)
		_m134_shot_timer = 0.0
		_m134_sound_timer = 0.0
		return
	var aim: Vector3 = player._current_fire_dir()
	_update_m134_stream(aim)
	_m134_heat = minf(_m134_heat + m134_heat_per_second * delta, 1.0)
	if _m134_heat >= 1.0:
		_m134_overheated = true
		_m134_overheat_left = m134_overheat_lock_time
		_m134_shot_timer = 0.0
		_m134_stream.visible = false
		Fx.sfx(get_tree(), "hurt", -4.0, 0.65)
		Fx.shake(get_tree(), 0.18)
		GameFlow.haptic(80)
		return
	_m134_shot_timer -= delta
	_m134_sound_timer -= delta
	var shots: int = 0
	while _m134_shot_timer <= 0.0 and shots < 6:
		var spread := deg_to_rad(randf_range(-_weapon.spread_deg, _weapon.spread_deg))
		var shot_dir := aim.rotated(Vector3.FORWARD, spread).normalized()
		player._spawn_bullet(_weapon, 0, _weapon.pierces, shot_dir, true)
		_m134_shot_timer += 1.0 / M134_SHOTS_PER_SECOND
		shots += 1
	if _m134_sound_timer <= 0.0:
		Fx.sfx(get_tree(), "minigun", -8.0)
		Fx.muzzle_flash(get_tree(), player.muzzle.global_position)
		Fx.shake(get_tree(), 0.06)
		_m134_sound_timer = M134_SOUND_INTERVAL


func minigun_heat_frac() -> float:
	return _m134_heat


func minigun_overheated() -> bool:
	return _m134_overheated


func _build_m134_stream() -> void:
	_m134_stream = MeshInstance3D.new()
	var beam := BoxMesh.new()
	beam.size = Vector3(3.5, 0.055, 0.055)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.35, 0.9, 1.0, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(0.15, 0.72, 1.0)
	_m134_stream.mesh = beam
	_m134_stream.material_override = mat
	_m134_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_m134_stream.top_level = true
	_m134_stream.visible = false
	add_child(_m134_stream)


func _update_m134_stream(dir: Vector3) -> void:
	if _m134_stream == null or dir.length_squared() < 0.001:
		return
	var d := dir.normalized()
	_m134_stream.global_position = player.muzzle.global_position + d * 1.75
	_m134_stream.global_rotation = Vector3(0.0, 0.0, atan2(d.y, d.x))


# 0..1: progresso da recarga do pente (1 = pronto). Lido pelo botao da HUD.
func missile_ready_frac() -> float:
	if _missiles_left > 0:
		return 1.0
	return 1.0 - clampf(_missile_cd / maxf(missile_cooldown, 0.01), 0.0, 1.0)


# Misseis que restam no pente.
func missiles_left() -> int:
	return _missiles_left


# ---------------------------------------------------------------- dano e misseis

# Chamado pelo player.take_damage enquanto o Titan esta ativo.
func absorb(amount: int) -> void:
	if _ending:
		return
	health -= amount
	player.titan_changed.emit(true, maxi(health, 0), max_titan_health)
	_flash_until_ms = Time.get_ticks_msec() + 90
	Fx.sfx(get_tree(), "hurt", -2.0)
	Fx.shake(get_tree(), 0.4)
	GameFlow.haptic(30)
	if health <= 0:
		_ending = true
		# efeitos em callbacks de fisica: diferido
		call_deferred("_explode")


# Chamado pelo player quando o botao do explosivo e premido durante o Titan.
func fire_missiles(manual: bool, vel: Vector3) -> void:
	if _ending or _missile_cd > 0.0 or _shot_cd > 0.0 or _missiles_left <= 0:
		return
	_missiles_left -= 1
	_shot_cd = missile_shot_delay
	# pente vazio (a cada 3 misseis): recarrega
	if _missiles_left <= 0:
		_missile_cd = missile_cooldown
	var facing: float = 1.0 if player.facing_right else -1.0
	var dir := Vector3(facing, 0.0, 0.0)
	if manual and vel.length() > 0.1:
		dir = Vector3(vel.x, vel.y, 0.0).normalized()
		if dir.x != 0.0:
			player.facing_right = dir.x > 0.0
	elif player.fire_aim_dir != Vector3.ZERO:
		dir = player.fire_aim_dir
	var side: float = signf(dir.x) if dir.x != 0.0 else facing
	# Mesmo plano de tiro da minigun: um missil reto nao deve passar acima de
	# alvos normais so porque o modelo do Titan e maior.
	var spawn: Vector3 = player.global_position + Vector3(side * 1.6, 0.9, 0.0)
	var n: int = maxi(missile_count, 1)
	for i in n:
		var off: float = (float(i) - float(n - 1) * 0.5) * missile_spread_deg
		var m = _new_missile()
		# configurar ANTES do add_child
		m.dir = dir.rotated(Vector3.BACK, deg_to_rad(off)).normalized()
		m.locked_z = player.locked_z
		m.missile_speed = missile_speed
		m.damage = missile_damage
		m.blast_radius = missile_blast_radius
		m.lifetime = missile_lifetime
		get_tree().current_scene.add_child(m)
		m.global_position = spawn
	Fx.sfx(get_tree(), "heavy", -6.0)
	Fx.shake(get_tree(), 0.15)


# Missil a partir da cena (modelo editavel); sem a cena, cai no script puro (visual em codigo).
func _new_missile():
	if ResourceLoader.exists(MISSILE_SCENE_PATH):
		var scene := load(MISSILE_SCENE_PATH) as PackedScene
		if scene != null:
			return scene.instantiate()
	return MissileScript.new()


# ---------------------------------------------------------------- fim do Titan

func _explode() -> void:
	if not is_inside_tree():
		return
	var center: Vector3 = player.global_position + Vector3(0.0, 0.9, 0.0)
	# so knockback: nenhum dano (inimigos, barris e refem ficam intactos)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Node3D) or not is_instance_valid(e):
			continue
		if e.get("dead") == true:
			continue
		var d: Vector3 = (e as Node3D).global_position - center
		if d.length() > knock_radius:
			continue
		var sx: float = signf(d.x) if d.x != 0.0 else (1.0 if player.facing_right else -1.0)
		if e.has_method("apply_knockback"):
			e.apply_knockback(Vector3(sx, 0.7, 0.0).normalized(), knock_force)
	_spawn_blast(center)
	Fx.sfx(get_tree(), "boom", -2.0)
	Fx.shake(get_tree(), 1.0)
	GameFlow.haptic(120)
	player.invulnerable_until_ms = Time.get_ticks_msec() + int(end_invulnerability * 1000.0)
	_restore()
	queue_free()


# Abismo: tira o traje sem explosao (o player morre pelo caminho normal).
func end_silent() -> void:
	if _restored:
		return
	_ending = true
	_restore()
	queue_free()


func _restore() -> void:
	if _restored:
		return
	_restored = true
	if not is_instance_valid(player):
		return
	player.titan_changed.emit(false, 0, max_titan_health)
	player.model.visible = true
	# O Titan usa uma lista exclusiva de armas; devolve o arsenal original intacto.
	# `arsenal` e um Array[WeaponData] tipado no Player. Preencher a colecao
	# existente evita atribuir um Array generico em runtime.
	player.arsenal.clear()
	player.arsenal.append_array(_stored_arsenal)
	player.mag.clear()
	player.mag.merge(_stored_mag)
	player.ammo.clear()
	player.ammo.merge(_stored_ammo)
	player.current_index = clampi(_prev_index, 0, player.arsenal.size() - 1)
	player.reloading = false
	player.clear_fire_aim()
	player._emit_weapon()
	var cs = player.get_node_or_null("CollisionShape3D")
	if cs != null and _old_shape != null:
		cs.shape = _old_shape
		cs.position = _old_shape_pos
	player.muzzle.position = _old_muzzle_pos


func _spawn_blast(center: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.6, 0.15, 0.85)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(mi)
	mi.global_position = center
	mi.scale = Vector3.ONE * 0.6
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * knock_radius * 0.8, 0.4)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tw.finished.connect(mi.queue_free)
	for i in 6:
		Fx.spark(get_tree(), center + Vector3(randf_range(-1.2, 1.2), randf_range(-1.0, 1.5), 0.0))


# ---------------------------------------------------------------- setup

func _equip_weapon() -> void:
	_prev_index = player.current_index
	_stored_arsenal = player.arsenal.duplicate()
	_stored_mag = player.mag.duplicate()
	_stored_ammo = player.ammo.duplicate()
	# Nao acrescentar ao inventario normal: enquanto o traje durar, minigun e
	# misseis sao o unico arsenal possivel, em qualquer metodo de troca.
	player.arsenal.clear()
	player.arsenal.append(_weapon)
	player.mag.clear()
	player.ammo.clear()
	player.mag[_weapon] = _weapon.mag_size
	player.ammo[_weapon] = _weapon.max_ammo
	player.current_index = 0
	player.reloading = false
	player.sniper_aiming = false
	player._clear_scope_camera()
	player._emit_weapon()


# Hitbox maior (3,6 m, pes no mesmo sitio) e boca do cano mais a frente.
func _swap_body() -> void:
	var cs = player.get_node_or_null("CollisionShape3D")
	if cs != null:
		_old_shape = cs.shape
		_old_shape_pos = cs.position
		var cap := CapsuleShape3D.new()
		cap.radius = 0.7
		cap.height = 3.6
		cs.shape = cap
		cs.position = Vector3(0.0, 0.9, 0.0)
	_old_muzzle_pos = player.muzzle.position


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


# Mesmo desenho do Titan inimigo, em azul/ciano para se distinguir (olha para +x;
# roda PI quando o player olha para -x). Pes do rig em y = -0.9 do player.
func _build_rig() -> void:
	# Preferencia: modelo da cena titan_rig.tscn (editavel no editor). O desenho em codigo
	# abaixo e so reserva, caso a cena nao exista.
	if ResourceLoader.exists(RIG_SCENE_PATH):
		var scene := load(RIG_SCENE_PATH) as PackedScene
		if scene != null:
			_rig = scene.instantiate() as Node3D
			_rig.position = Vector3(0.0, 0.9, 0.0)
			add_child(_rig)
			_barrel_cluster = _rig.get_node_or_null("M134BarrelCluster") as Node3D
			for n in _rig.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi.is_in_group("titan_flash") and mi.material_override is StandardMaterial3D:
					_steel = mi.material_override
					_steel_base = _steel.albedo_color
					break
			if _steel == null:
				_steel = StandardMaterial3D.new() # sem peca de flash: o piscar nao afeta nada
			return
	_rig = Node3D.new()
	_rig.position = Vector3(0.0, 0.9, 0.0)
	add_child(_rig)
	_steel = StandardMaterial3D.new()
	_steel.albedo_color = STEEL_COL
	_steel.metallic = 0.6
	_steel.roughness = 0.5
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.08, 0.12)
	var visor := StandardMaterial3D.new()
	visor.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	visor.albedo_color = Color(0.2, 0.95, 1.0)
	var pod := StandardMaterial3D.new()
	pod.albedo_color = Color(0.1, 0.3, 0.4)
	pod.emission_enabled = true
	pod.emission = Color(0.2, 0.7, 1.0)

	# torso
	_rig_box(Vector3(1.4, 2.0, 1.0), Vector3(0.0, 0.1, 0.0), _steel)
	# pernas
	_rig_box(Vector3(0.6, 1.1, 0.7), Vector3(0.35, -1.25, 0.0), _steel)
	_rig_box(Vector3(0.6, 1.1, 0.7), Vector3(-0.35, -1.25, 0.0), _steel)
	# cabeca e visor
	_rig_box(Vector3(0.8, 0.5, 0.8), Vector3(0.1, 1.55, 0.0), _steel)
	_rig_box(Vector3(0.12, 0.14, 0.5), Vector3(0.52, 1.58, 0.0), visor)
	# M134: ombro, corpo e seis canos em torno de um eixo motorizado.
	_rig_box(Vector3(0.5, 0.6, 0.5), Vector3(0.7, 0.7, 0.0), dark)
	_rig_box(Vector3(0.9, 0.45, 0.5), Vector3(0.9, 0.4, 0.0), dark)
	_build_m134_fallback(dark)
	# lancador de misseis no ombro de tras
	var pod_mi := _rig_box(Vector3(0.9, 0.5, 0.7), Vector3(-0.5, 1.35, 0.0), pod)
	pod_mi.rotation = Vector3(0.0, 0.0, deg_to_rad(20.0))


func _build_m134_fallback(barrel_mat: Material) -> void:
	_barrel_cluster = Node3D.new()
	_barrel_cluster.name = "M134BarrelCluster"
	_barrel_cluster.position = Vector3(1.32, 0.4, 0.0)
	_rig.add_child(_barrel_cluster)
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.07
	barrel.bottom_radius = 0.07
	barrel.height = 1.45
	for i in 6:
		var angle := TAU * float(i) / 6.0
		var tube := MeshInstance3D.new()
		tube.mesh = barrel
		tube.material_override = barrel_mat
		tube.position = Vector3(0.0, cos(angle) * 0.19, sin(angle) * 0.19)
		tube.rotation.z = PI * 0.5
		_barrel_cluster.add_child(tube)
