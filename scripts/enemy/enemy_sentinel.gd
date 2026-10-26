extends CharacterBody3D
# Sentinela (Sentinel): guarda um posto. SCRIPT AUTONOMO: nao depende do enemy.gd.
#
# Comportamento:
#  - IDLE: fica no posto e faz passinhos curtos (wander_radius). Raramente
#    (sortie_min..sortie_max s) sai em BUSCA ("?") se o player estiver perto (hunt_range).
#  - Viu o player: ALERT ("!") -> COMBAT. FICA NO POSTO e atira. So raramente avanca
#    (pursuit_time s, ate approach_range, sem passar de leash m do posto) e recua.
#  - Perdeu de vista: volta ao posto e fica parado. Nao cai de plataformas.
#
# Arma (weapon): PISTOL = rajada de shots_per_burst tiros; SHOTGUN = leque curto de
# `pellets` balas de uma vez, com alcance limitado (shotgun_range).
#
# API publica mantida (usada por balas, explosoes, player e GameManager):
#   grupo "enemy", `dead`, `fire_cooldown` (a furia do GameManager acelera o descanso
#   entre rajadas a cada baixa), take_damage(int), apply_knockback(Vector3, float),
#   stun(float). O GameManager conta a morte por tree_exited (queue_free).

enum State { IDLE, ALERT, COMBAT, SEARCH }
enum Weapon { PISTOL, SHOTGUN }

@export_group("Corpo")
@export var max_health: int = 40
# barra de especial dada ao player ao morrer (0 = desligado)
@export var special_reward: float = 25.0
# chance (0 a 1) de largar um item ao morrer; vazio = vida e municao padrao
@export var drop_chance: float = 0.35
@export var drop_scenes: Array[PackedScene] = []
# Abismo: cair abaixo disto elimina em silencio (conta para limpar o nivel)
@export var kill_y: float = -10.0
# cor da variante (alfa 0 = usa o material original)
@export var tint: Color = Color(0, 0, 0, 0)

@export_group("Percecao e posto")
@export var reaction_time: float = 0.45
@export var sight_range: float = 11.0
@export var fire_range: float = 10.0
@export var approach_range: float = 6.5
@export var chase_speed: float = 3.0
@export var hunt_speed: float = 2.6
@export var chase_grace: float = 1.2
# distancia maxima que se afasta do posto (m)
@export var leash: float = 10.0
# busca rara: o player tem de estar a menos de hunt_range (m)
@export var hunt_range: float = 14.0
@export var hunt_time: float = 4.0
@export var sortie_min: float = 15.0
@export var sortie_max: float = 30.0
# em combate: por quanto tempo avanca quando decide sair do posto (raro)
@export var pursuit_time: float = 4.0

@export_group("Passos curtos")
@export var wander_radius: float = 2.5
@export var combat_radius: float = 3.5
@export var wander_speed: float = 1.6
@export var step_max: float = 2.0
@export var wait_min: float = 1.5
@export var wait_max: float = 4.0
# nos passos curtos so pisa se houver chao a menos de edge_drop metros
@export var edge_drop: float = 2.0
@export var avoid_ledges: bool = true
@export var max_drop: float = 7.0

@export_group("Arma")
@export var weapon: Weapon = Weapon.PISTOL
@export var bullet_scene: PackedScene
@export var bullet_damage: int = 10
@export var bullet_speed: float = 17.0
# descanso (s) entre rajadas; o GameManager reduz isto a cada baixa (furia)
@export var fire_cooldown: float = 1.4
# PISTOL: tiros por rajada e intervalo entre eles
@export var shots_per_burst: int = 2
@export var burst_gap: float = 0.18
# mira no player (com altura) quando ele esta a frente, dentro deste cone (graus)
@export var aim_at_player: bool = true
@export var aim_max_angle: float = 35.0

@export_group("Escopeta")
# balas por disparo, espalhadas em leque
@export var pellets: int = 3
# abertura do leque: a bala de cada ponta desvia-se spread_deg da mira
@export var spread_deg: float = 12.0
# alcance das balas (m): depois disto desaparecem (perigosa so de perto)
@export var shotgun_range: float = 6.5
# pausa antes do primeiro disparo depois de te ver (da chance de reagir)
@export var shotgun_first_delay: float = 0.5

@export_group("Debug")
@export var debug_log: bool = false

const BAR_W := 1.0
const BAR_H := 0.12
const BAR_Y := 1.6

var health: int
var state: State = State.IDLE
var player: Node3D
var facing: float = -1.0
var locked_z: float = 0.0
var alert_timer: float = 0.0
var cooldown: float = 0.0
var shots_left: int = 0
var burst_timer: float = 0.0
var lost_timer: float = 0.0
var last_seen_x: float = 0.0
var flash_timer: float = 0.0
var knock_timer: float = 0.0
var stun_timer: float = 0.0
var dead: bool = false
var sees_player: bool = false
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var mesh: MeshInstance3D
var original_override: Material
var flash_mat: StandardMaterial3D
var stun_mat: StandardMaterial3D
var muzzle: Node3D
var muzzle_x: float = 0.6
var bar_root: Node3D
var bar_fg: MeshInstance3D
var bar_fg_mat: StandardMaterial3D
var alert_mark: Label3D

var _post_x: float = 0.0
var _post_set: bool = false
var _returning: bool = false
var _sortie_timer: float = 0.0
var _hunt_left: float = 0.0
var _pursuit_left: float = 0.0
var _step_x: float = 0.0
var _has_step: bool = false
var _step_wait: float = 1.0
var _dbg_t: float = 0.0
var _why: String = ""


func _enter_tree() -> void:
	# Plano de jogo: balas, player e explosoes vivem em z = 0. Corre antes de qualquer
	# _ready() (inclusive do Warden, que herda desta classe) e corrige Z mal posto no editor.
	global_position.z = 0.0


func _ready() -> void:
	add_to_group("enemy")
	health = max_health
	global_position.z = 0.0
	locked_z = 0.0
	_sortie_timer = randf_range(sortie_min, sortie_max)
	muzzle = get_node_or_null("Muzzle") as Node3D
	if muzzle and absf(muzzle.position.x) > 0.01:
		muzzle_x = absf(muzzle.position.x)
	mesh = _find_mesh(self)
	if mesh and tint.a > 0.0:
		var tint_mat := StandardMaterial3D.new()
		tint_mat.albedo_color = tint
		mesh.material_override = tint_mat
	if mesh:
		original_override = mesh.material_override
	flash_mat = StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1, 0.1, 0.1)
	stun_mat = StandardMaterial3D.new()
	stun_mat.albedo_color = Color(0.45, 0.8, 1.0)
	stun_mat.emission_enabled = true
	stun_mat.emission = Color(0.3, 0.6, 1.0)
	stun_mat.emission_energy_multiplier = 1.5
	if bullet_scene == null:
		bullet_scene = load("res://scenes/enemy/enemy_bullet.tscn")
	if drop_scenes.is_empty():
		for path in ["res://scenes/pickups/health_pickup.tscn", "res://scenes/pickups/ammo_pickup.tscn"]:
			if ResourceLoader.exists(path):
				drop_scenes.append(load(path) as PackedScene)
	_build_health_bar()
	_build_alert_mark()


func _find_mesh(node: Node) -> MeshInstance3D:
	for child in node.get_children():
		if child is MeshInstance3D:
			return child
		var found := _find_mesh(child)
		if found:
			return found
	return null


func _physics_process(delta: float) -> void:
	if dead:
		return
	if not _post_set:
		_post_set = true
		_post_x = global_position.x
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node3D
	if not is_on_floor():
		velocity.y -= gravity * delta
	cooldown = maxf(cooldown - delta, 0.0)
	_update_flash(delta)

	# Atordoamento do pulso eletrico: parado e sem atirar.
	if stun_timer > 0.0:
		stun_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		if mesh and flash_timer <= 0.0:
			mesh.material_override = stun_mat if stun_timer > 0.0 else original_override
		if stun_timer <= 0.0:
			# ao acordar nao dispara na hora
			cooldown = maxf(cooldown, reaction_time)
		move_and_slide()
		global_position.z = locked_z
		return
	# Hit-stun do knockback: desliza e nao age por instantes.
	if knock_timer > 0.0:
		knock_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, clampf(6.0 * delta, 0.0, 1.0))
		move_and_slide()
		global_position.z = locked_z
		return

	var sees := _can_see_player()
	sees_player = sees
	_update_alert_mark()
	match state:
		State.IDLE:
			_state_idle(delta, sees)
		State.ALERT:
			_state_alert(delta)
		State.COMBAT:
			_state_combat(delta, sees)
		State.SEARCH:
			_state_search(delta, sees)

	move_and_slide()
	global_position.z = locked_z
	if global_position.y < kill_y and not dead:
		dead = true
		queue_free()
	if debug_log:
		_dbg_t -= delta
		if _dbg_t <= 0.0:
			_dbg_t = 0.5
			print("[SENTINEL] ", State.keys()[state], " sees=", sees_player,
				" vel.x=", snappedf(velocity.x, 0.1), " ret=", _returning,
				" sortie=", snappedf(_sortie_timer, 0.1), " why=", _why)


# ---------- Perceção ----------

func _can_see_player() -> bool:
	if not is_instance_valid(player):
		return false
	var from := global_position + Vector3(0, 1.0, 0)
	var to := player.global_position + Vector3(0, 1.0, 0)
	if from.distance_to(to) > sight_range:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var exclude: Array[RID] = [get_rid()]
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	query.exclude = exclude
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _player_near() -> bool:
	if not is_instance_valid(player):
		return false
	var d := player.global_position - global_position
	return absf(d.x) <= hunt_range and absf(d.y) <= 4.0


func _face_player() -> void:
	if is_instance_valid(player):
		var dx := player.global_position.x - global_position.x
		if absf(dx) > 0.05:
			facing = signf(dx)


func _enter_alert(time: float) -> void:
	state = State.ALERT
	alert_timer = time
	velocity.x = 0.0


# ---------- Estados ----------

# Parado no posto. Volta ao posto se estiver longe. Raramente sai em busca.
func _state_idle(delta: float, sees: bool) -> void:
	if sees:
		_returning = false
		_enter_alert(reaction_time)
		return
	if _returning:
		var dx := _post_x - global_position.x
		if absf(dx) < 0.3:
			_returning = false
			velocity.x = 0.0
		else:
			facing = signf(dx)
			_walk(facing, hunt_speed)
		return
	_mini_move(delta, 0.0, wander_radius, wander_speed)
	_sortie_timer -= delta
	if _sortie_timer <= 0.0 and _player_near():
		_sortie_timer = randf_range(sortie_min, sortie_max)
		_hunt_left = hunt_time
		state = State.SEARCH


func _state_alert(delta: float) -> void:
	velocity.x = 0.0
	_face_player()
	alert_timer -= delta
	if alert_timer <= 0.0:
		lost_timer = 0.0
		if weapon == Weapon.SHOTGUN:
			cooldown = maxf(cooldown, shotgun_first_delay)
		state = State.COMBAT


# SEARCH = busca rara: anda na direcao do player (sem o ver) por hunt_time s.
func _state_search(delta: float, sees: bool) -> void:
	if sees:
		_enter_alert(reaction_time)
		return
	_hunt_left -= delta
	if _hunt_left <= 0.0 or not is_instance_valid(player) \
			or absf(global_position.x - _post_x) > leash:
		_give_up()
		return
	var dx := player.global_position.x - global_position.x
	if absf(dx) > 0.05:
		facing = signf(dx)
	_walk(facing, hunt_speed)


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		_give_up()
		return
	_sortie_timer -= delta
	var off := global_position.x - _post_x

	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
		_face_player()
		var dx := player.global_position.x - global_position.x
		var dist := absf(dx)
		# RARAMENTE decide sair do posto para chegar mais perto
		if _pursuit_left <= 0.0 and _sortie_timer <= 0.0:
			_pursuit_left = pursuit_time
			_sortie_timer = randf_range(sortie_min, sortie_max)
		if _pursuit_left > 0.0:
			_pursuit_left -= delta
			var can_advance := absf(off) < leash or signf(dx) == -signf(off)
			if dist > approach_range and can_advance:
				_walk(signf(dx), chase_speed)
			else:
				_why = "firme"
				velocity.x = 0.0
		else:
			# nao esta em avanco grande: passos curtos (65% para o player)
			var toward := signf(dx) if dist > approach_range else 0.0
			_mini_move(delta, toward, combat_radius, wander_speed * 1.3)
		if dist <= fire_range:
			_handle_fire(delta)
		return

	# sem ver o player: fica firme um instante e depois volta ao posto
	velocity.x = 0.0
	shots_left = 0
	lost_timer += delta
	if lost_timer >= chase_grace:
		_give_up()


# Desiste e volta ao posto
func _give_up() -> void:
	velocity.x = 0.0
	shots_left = 0
	_returning = true
	_pursuit_left = 0.0
	_has_step = false
	state = State.IDLE


# ---------- Movimento ----------

# Passo curto: espera um pouco, escolhe um destino perto do posto (dentro de
# `radius`), anda ate la devagar. Aborta se nao houver chao firme ou houver parede.
# toward = direcao preferida (+1/-1), 0 = aleatoria.
func _mini_move(delta: float, toward: float, radius: float, spd: float) -> void:
	var off := global_position.x - _post_x
	if absf(off) > radius:
		# longe demais do posto: o proximo passo volta para dentro do raio
		_step_x = _post_x + signf(off) * radius * 0.5
		_has_step = true
		_step_wait = 0.0
	if _step_wait > 0.0:
		_step_wait -= delta
		velocity.x = 0.0
		_why = "espera"
		return
	if not _has_step:
		var dir := 1.0 if randf() < 0.5 else -1.0
		if toward != 0.0 and randf() < 0.65:
			dir = toward
		_step_x = clampf(global_position.x + dir * randf_range(0.8, step_max),
			_post_x - radius, _post_x + radius)
		_has_step = true
	var dx := _step_x - global_position.x
	if absf(dx) < 0.15:
		_has_step = false
		_step_wait = randf_range(wait_min, wait_max)
		velocity.x = 0.0
		return
	var d := signf(dx)
	if is_on_wall() or (is_on_floor() and not _ground_ahead(d, edge_drop)):
		# parede ou beirada: cancela o passo e espera
		_has_step = false
		_step_wait = randf_range(1.0, 2.0)
		velocity.x = 0.0
		_why = "bloqueado"
		return
	_why = "passo"
	facing = d if toward == 0.0 else facing
	velocity.x = d * spd


func _walk(dir: float, spd: float) -> void:
	if avoid_ledges and is_on_floor() and not _ground_ahead(dir):
		_why = "abismo"
		velocity.x = 0.0
		return
	_why = ""
	velocity.x = dir * spd


func _ground_ahead(dir: float, length: float = -1.0) -> bool:
	if length < 0.0:
		length = max_drop
	var from := global_position + Vector3(dir * 0.6, 0.3, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -length, 0.0))
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ---------- Arma ----------

func _handle_fire(delta: float) -> void:
	if shots_left > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			_shoot()
			shots_left -= 1
			burst_timer = burst_gap
			if shots_left == 0:
				cooldown = fire_cooldown
	elif cooldown <= 0.0:
		# escopeta: 1 disparo (que ja sai em leque); pistola: rajada
		shots_left = 1 if weapon == Weapon.SHOTGUN else maxi(shots_per_burst, 1)
		burst_timer = 0.0


func _muzzle_spawn() -> Vector3:
	var y_off := 1.0
	if muzzle:
		y_off = muzzle.position.y
	return global_position + Vector3(facing * muzzle_x, y_off, 0.0)


func _shoot() -> void:
	if bullet_scene == null:
		return
	var spawn := _muzzle_spawn()
	var aim := _aim_direction(spawn)
	if weapon == Weapon.SHOTGUN:
		var n := maxi(pellets, 1)
		var life := shotgun_range / maxf(bullet_speed, 0.1)
		for i in n:
			# t vai de -1 (uma ponta do leque) a +1 (a outra); 1 bala = reta
			var t := 0.0 if n == 1 else (float(i) / float(n - 1) - 0.5) * 2.0
			var dir := aim.rotated(Vector3.BACK, deg_to_rad(spread_deg) * t)
			_spawn_bullet(spawn, dir, life)
		Fx.sfx(get_tree(), "heavy", -10.0, 0.9)
		Fx.shake(get_tree(), 0.1)
	else:
		_spawn_bullet(spawn, aim, -1.0)
		Fx.sfx(get_tree(), "shot", -14.0, 0.7)


# life < 0 = vida normal da bala; senao limita o alcance (escopeta)
func _spawn_bullet(spawn: Vector3, dir: Vector3, life: float) -> void:
	var bullet := bullet_scene.instantiate()
	if "direction" in bullet:
		bullet.direction = facing
	if "damage" in bullet:
		bullet.damage = bullet_damage
	if "bullet_speed" in bullet:
		bullet.bullet_speed = bullet_speed
	if life > 0.0 and "lifetime" in bullet:
		bullet.lifetime = life
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = spawn
	if bullet.has_method("set_aim_direction"):
		bullet.set_aim_direction(dir)


func _aim_direction(spawn: Vector3) -> Vector3:
	var fallback := Vector3(facing, 0.0, 0.0)
	if not aim_at_player or not is_instance_valid(player):
		return fallback
	var to := AimMath.aim_point(player) - spawn
	to.z = 0.0
	if to.x * facing <= 0.0 or to.length() < 0.01:
		return fallback
	if rad_to_deg(fallback.angle_to(to)) > aim_max_angle:
		return fallback
	return to.normalized()


# ---------- Dano, atordoamento e morte ----------

# Pulso Eletrico do player: congela a IA e cancela a rajada em curso.
func stun(duration: float) -> void:
	if dead or duration <= 0.0:
		return
	stun_timer = maxf(stun_timer, duration)
	shots_left = 0
	burst_timer = 0.0


# Knockback: empurra na direcao do tiro com um pop para cima e atordoa por instantes.
func apply_knockback(dir: Vector3, force: float) -> void:
	if dead or force <= 0.0:
		return
	velocity.x += dir.x * force
	velocity.y += maxf(dir.y, 0.0) * force + force * 0.25
	knock_timer = 0.18


func take_damage(amount: int) -> void:
	if dead:
		return
	health -= amount
	flash_timer = 0.15
	if mesh:
		mesh.material_override = flash_mat
	_update_health_bar()
	# tomar tiro alerta o inimigo mesmo fora da visao
	if state == State.IDLE or state == State.SEARCH:
		_returning = false
		if is_instance_valid(player):
			last_seen_x = player.global_position.x
		_enter_alert(reaction_time * 0.5)
	if health <= 0:
		_die()


func _die() -> void:
	dead = true
	Fx.death_burst(get_tree(), Fx.center(self))
	Fx.sfx(get_tree(), "death", -4.0)
	Fx.shake(get_tree(), 0.25)
	if is_instance_valid(player) and player.has_method("hit_stop"):
		player.hit_stop(0.05)
	if special_reward > 0.0 and is_instance_valid(player) and player.has_method("add_special"):
		player.add_special(int(special_reward))
	_drop_loot()
	queue_free()


func _drop_loot() -> void:
	if drop_scenes.is_empty() or randf() > drop_chance:
		return
	var scene: PackedScene = drop_scenes[randi() % drop_scenes.size()]
	var loot := scene.instantiate() as Node3D
	if loot == null:
		return
	loot.position = global_position + Vector3(0.0, 0.6, 0.0)
	# diferido: a morte acontece dentro de um callback de fisica
	get_tree().current_scene.add_child.call_deferred(loot)


func _update_flash(delta: float) -> void:
	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0 and mesh:
			mesh.material_override = original_override


# ---------- Visual: barra de vida e marca de alerta ----------

func _build_health_bar() -> void:
	bar_root = Node3D.new()
	bar_root.position = Vector3(0.0, BAR_Y, 0.0)
	bar_root.visible = false
	add_child(bar_root)
	var bg := MeshInstance3D.new()
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(BAR_W, BAR_H)
	bg.mesh = bg_mesh
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.albedo_color = Color(0.05, 0.05, 0.05)
	bg.material_override = bg_mat
	bar_root.add_child(bg)
	bar_fg = MeshInstance3D.new()
	var fg_mesh := QuadMesh.new()
	fg_mesh.size = Vector2(BAR_W, BAR_H)
	bar_fg.mesh = fg_mesh
	bar_fg.position = Vector3(0.0, 0.0, 0.01)
	bar_fg_mat = StandardMaterial3D.new()
	bar_fg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar_fg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bar_fg_mat.albedo_color = Color(0.2, 0.9, 0.2)
	bar_fg.material_override = bar_fg_mat
	bar_root.add_child(bar_fg)


func _update_health_bar() -> void:
	if bar_root == null or bar_fg == null:
		return
	if health >= max_health:
		bar_root.visible = false
		return
	bar_root.visible = true
	var frac := clampf(float(health) / float(maxi(max_health, 1)), 0.0, 1.0)
	bar_fg.scale.x = maxf(frac, 0.001)
	if frac > 0.5:
		bar_fg_mat.albedo_color = Color(0.2, 0.9, 0.2)
	elif frac > 0.25:
		bar_fg_mat.albedo_color = Color(0.95, 0.85, 0.2)
	else:
		bar_fg_mat.albedo_color = Color(0.9, 0.2, 0.15)


func _build_alert_mark() -> void:
	alert_mark = Label3D.new()
	alert_mark.text = "!"
	alert_mark.font_size = 96
	alert_mark.fixed_size = false
	alert_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	alert_mark.modulate = Color(1.0, 0.85, 0.2)
	alert_mark.outline_size = 12
	alert_mark.outline_modulate = Color(0.0, 0.0, 0.0)
	alert_mark.position = Vector3(0.0, 1.15, 0.0)
	alert_mark.visible = false
	add_child(alert_mark)


# "!" em ALERT (desconfiado), "?" em SEARCH
func _update_alert_mark() -> void:
	if alert_mark == null or dead:
		return
	if state == State.ALERT:
		alert_mark.text = "!"
		alert_mark.modulate = Color(1.0, 0.85, 0.2)
		alert_mark.visible = true
	elif state == State.SEARCH:
		alert_mark.text = "?"
		alert_mark.modulate = Color(0.5, 0.8, 1.0)
		alert_mark.visible = true
	else:
		alert_mark.visible = false
