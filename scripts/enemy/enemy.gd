extends CharacterBody3D
# IA do inimigo por estados:
#  IDLE   -> parado (ou patrulha curta se patrol_distance > 0)
#  ALERT  -> viu o player; pausa de reacao antes de agir
#  COMBAT -> mantem distancia preferida e atira em rajadas
#  SEARCH -> perdeu o player de vista; vai ate a ultima posicao conhecida

enum State { IDLE, ALERT, COMBAT, SEARCH }

@export var max_health: int = 30
@export var vision_range: float = 10.0
@export var attack_range: float = 9.0
# distancia que o inimigo tenta manter do player (e a margem aceita)
@export var preferred_range: float = 6.0
@export var range_tolerance: float = 1.5
@export var move_speed: float = 2.5
# 0 = fica parado quando ocioso
@export var patrol_distance: float = 0.0
# tempo entre ver o player e comecar a agir (da chance ao jogador)
@export var reaction_time: float = 0.45
@export var fire_cooldown: float = 1.5
@export var burst_count: int = 1
@export var burst_interval: float = 0.18
# tempo sem ver o player ate desistir e ir procurar
@export var lose_sight_time: float = 2.0
# barra de especial dada ao player ao morrer (0 = desligado)
@export var special_reward: float = 25.0
@export var bullet_scene: PackedScene
# dano e velocidade da bala desta variante (a sniper bate mais e mais rapido)
@export var bullet_damage: int = 10
@export var bullet_speed: float = 17.0
# sniper: tiro hitscan igual ao do player (raycast instantaneo em vez de projetil;
# para na primeira parede, atravessa barris ate hitscan_pierces para chegar ao player).
# Mostra linha de mira vermelha para dar chance de fuga.
@export var hitscan: bool = false
@export var hitscan_pierces: int = 0
# quanto tempo antes do tiro a linha de mira vermelha aparece (aviso de perigo)
@export var aim_warn_time: float = 0.8
# sniper: a mira VARRE ate ao player (graus/s), TRAVA aim_lock_time antes do tiro e sai com
# erro aleatorio (+-aim_error_deg). Quem se mexe depois da trava escapa.
@export var aim_turn_speed: float = 100.0
@export var aim_lock_time: float = 0.35
@export var aim_error_deg: float = 3.0
# granadas: 0 = nao lanca. Lanca quando o player esta entre min e max (m)
@export var grenade_cooldown: float = 0.0
@export var grenade_min_range: float = 4.0
@export var grenade_max_range: float = 10.0
@export var grenade_scene: PackedScene
# -1 = usa o dano da granada.tscn; >= 0 sobrepoe so para este inimigo
# (o player multiplica por damage_scale: 2 x 20 = 40 no centro).
@export var grenade_blast_damage: int = -1
# chance (0 a 1) de largar um item ao morrer; vazio = vida e municao padrao
@export var drop_chance: float = 0.35
@export var drop_scenes: Array[PackedScene] = []
# mira no player (com altura) quando ele esta a frente, dentro deste cone (graus)
@export var aim_at_player: bool = true
@export var aim_max_angle: float = 35.0
# Abismo: cair abaixo disto elimina em silencio (sem recompensa nem drop),
# mas conta para limpar o nivel (senao o jogo trancava sem vitoria possivel).
@export var kill_y: float = -10.0
# cor da variante (alfa 0 = usa o material original)
@export var tint: Color = Color(0, 0, 0, 0)

var health: int
var state: State = State.IDLE
var player: Node3D
var facing: float = -1.0
var locked_z: float = 0.0
var home_x: float = 0.0
var patrol_dir: float = 1.0
var alert_timer: float = 0.0
var cooldown: float = 0.0
var grenade_timer: float = 0.0
var shots_left: int = 0
var burst_timer: float = 0.0
var lost_timer: float = 0.0
var last_seen_x: float = 0.0
var flash_timer: float = 0.0
var knock_timer: float = 0.0
# Atordoamento (Pulso Eletrico do player): nao anda, nao atira, fica azulado.
var stun_timer: float = 0.0
var stun_mat: StandardMaterial3D
var dead: bool = false
var mesh: MeshInstance3D
var original_override: Material
var flash_mat: StandardMaterial3D
# Barra de vida sobre a cabeca: dois quads opacos com billboard (sempre de frente
# para a camara lateral). So aparece depois do primeiro dano; inimigos nao curam.
var bar_root: Node3D
var bar_fg: MeshInstance3D
var bar_fg_mat: StandardMaterial3D
const BAR_W := 1.0
const BAR_H := 0.12
const BAR_Y := 1.6
var muzzle: Node3D
var muzzle_x: float = 0.6
var sees_player: bool = false
var telegraph: MeshInstance3D
var telegraph_mat: StandardMaterial3D
var scope_dir: Vector3 = Vector3.ZERO
var scope_ready: bool = false
var scope_locked: bool = false
var scope_facing: float = 0.0
# Marca de alerta sobre a cabeca: "!" em ALERT (desconfiado), "?" em SEARCH.
# Label3D com tamanho fixo no ecra: legivel a qualquer distancia (sniper).
var alert_mark: Label3D
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _enter_tree() -> void:
	# Plano de jogo: balas, player e explosoes vivem em z = 0. Corre antes de qualquer
	# _ready() (mesmo de variantes que o sobreponham) e corrige Z mal posto no editor.
	global_position.z = 0.0


func _ready() -> void:
	add_to_group("enemy")
	health = max_health
	grenade_timer = grenade_cooldown * 0.5
	if grenade_cooldown > 0.0 and grenade_scene == null:
		grenade_scene = load("res://scenes/weapons/grenade.tscn")
	global_position.z = 0.0
	locked_z = 0.0
	home_x = global_position.x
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
	if hitscan:
		_build_telegraph()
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
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node3D
	if not is_on_floor():
		velocity.y -= gravity * delta
	cooldown = maxf(cooldown - delta, 0.0)
	grenade_timer = maxf(grenade_timer - delta, 0.0)
	_update_flash(delta)
	# Atordoamento do pulso eletrico: parado, sem atirar, sem linha de mira.
	if stun_timer > 0.0:
		stun_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		if telegraph != null:
			telegraph.visible = false
		if mesh and flash_timer <= 0.0:
			mesh.material_override = stun_mat if stun_timer > 0.0 else original_override
		if stun_timer <= 0.0:
			# ao acordar nao dispara na hora: volta a dar a reacao normal (e o aviso da sniper)
			cooldown = maxf(cooldown, reaction_time + (aim_warn_time if hitscan else 0.0))
			grenade_timer = maxf(grenade_timer, reaction_time)
		move_and_slide()
		global_position.z = locked_z
		return
	# Hit-stun do knockback: desliza e nao age (nao anda, nao atira) por instantes.
	if knock_timer > 0.0:
		knock_timer -= delta
		velocity.x = lerpf(velocity.x, 0.0, clampf(6.0 * delta, 0.0, 1.0))
		move_and_slide()
		global_position.z = locked_z
		return

	var sees := _can_see_player()
	sees_player = sees
	_update_sniper_aim(delta)
	_update_telegraph()
	_update_alert_mark()
	match state:
		State.IDLE:
			_state_idle(sees)
		State.ALERT:
			_state_alert(delta)
		State.COMBAT:
			_state_combat(delta, sees)
		State.SEARCH:
			_state_search(sees)

	move_and_slide()
	global_position.z = locked_z
	if global_position.y < kill_y and not dead:
		dead = true
		queue_free()


func _state_idle(sees: bool) -> void:
	if sees:
		_enter_alert(reaction_time)
		return
	if patrol_distance <= 0.0:
		velocity.x = 0.0
		return
	var target := home_x + patrol_dir * patrol_distance
	if absf(global_position.x - target) < 0.15:
		patrol_dir *= -1.0
	facing = patrol_dir
	velocity.x = patrol_dir * move_speed * 0.5


func _state_alert(delta: float) -> void:
	velocity.x = 0.0
	_face_player()
	alert_timer -= delta
	if alert_timer <= 0.0:
		lost_timer = 0.0
		state = State.COMBAT


func _state_combat(delta: float, sees: bool) -> void:
	if not is_instance_valid(player):
		state = State.IDLE
		return
	if sees:
		lost_timer = 0.0
		last_seen_x = player.global_position.x
	else:
		lost_timer += delta
		shots_left = 0
		if lost_timer >= lose_sight_time:
			state = State.SEARCH
			return

	_face_player()
	var dx := player.global_position.x - global_position.x
	var dist := absf(dx)
	var dir := signf(dx)
	if dist > preferred_range + range_tolerance:
		velocity.x = dir * move_speed
	elif dist < preferred_range - range_tolerance:
		velocity.x = -dir * move_speed
	else:
		velocity.x = 0.0

	if sees and dist <= attack_range:
		_handle_fire(delta)
	_try_throw_grenade(dist, sees)


func _state_search(sees: bool) -> void:
	if sees:
		lost_timer = 0.0
		state = State.COMBAT
		return
	var dx := last_seen_x - global_position.x
	if absf(dx) < 0.3:
		velocity.x = 0.0
		home_x = global_position.x
		state = State.IDLE
		return
	facing = signf(dx)
	velocity.x = facing * move_speed


func _handle_fire(delta: float) -> void:
	if shots_left > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			_shoot()
			shots_left -= 1
			burst_timer = burst_interval
			if shots_left == 0:
				cooldown = fire_cooldown
	elif cooldown <= 0.0:
		shots_left = maxi(burst_count, 1)
		burst_timer = 0.0


func _enter_alert(time: float) -> void:
	state = State.ALERT
	alert_timer = time
	velocity.x = 0.0


func _face_player() -> void:
	if is_instance_valid(player):
		var dx := player.global_position.x - global_position.x
		if absf(dx) > 0.05:
			facing = signf(dx)


func _can_see_player() -> bool:
	if not is_instance_valid(player):
		return false
	var from := global_position + Vector3(0, 1.0, 0)
	var to := player.global_position + Vector3(0, 1.0, 0)
	if from.distance_to(to) > vision_range:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var exclude: Array[RID] = [get_rid()]
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	query.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _muzzle_spawn() -> Vector3:
	var y_off := 1.0
	if muzzle:
		y_off = muzzle.position.y
	return global_position + Vector3(facing * muzzle_x, y_off, 0.0)


func _shoot() -> void:
	var spawn := _muzzle_spawn()
	if hitscan:
		_shoot_hitscan(spawn)
		return
	if bullet_scene == null:
		return
	var bullet := bullet_scene.instantiate()
	if "direction" in bullet:
		bullet.direction = facing
	if "damage" in bullet:
		bullet.damage = bullet_damage
	if "bullet_speed" in bullet:
		bullet.bullet_speed = bullet_speed
	get_tree().current_scene.add_child(bullet)
	Fx.sfx(get_tree(), "shot", -14.0, 0.7)
	bullet.global_position = spawn
	if bullet.has_method("set_aim_direction"):
		bullet.set_aim_direction(_aim_direction(spawn))


# Tiro hitscan igual ao da sniper do player: raycast instantaneo do muzzle na
# direcao da mira, atravessa barris ate hitscan_pierces, para na primeira parede.
# Atinge o player e barris (sem fogo amigo entre inimigos).
func _shoot_hitscan(spawn: Vector3) -> void:
	var dir := _sniper_dir(spawn)
	# escudo do player (pulso eletrico): o raio morre no domo, sem dano
	if is_instance_valid(player) and player.has_method("shield_block_point"):
		var bp = player.shield_block_point(spawn, spawn + dir * vision_range)
		if bp != null:
			Fx.spark(get_tree(), bp)
			Fx.sfx(get_tree(), "heavy", -10.0, 0.8)
			return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]
	var left := hitscan_pierces
	var p := spawn
	var guard := 8
	while guard > 0:
		guard -= 1
		var q := PhysicsRayQueryParameters3D.create(p, spawn + dir * vision_range)
		q.exclude = excl
		var r := space.intersect_ray(q)
		if r.is_empty():
			break
		var col = r.collider
		if col != null and col.is_in_group("player"):
			if col.has_method("take_damage"):
				col.take_damage(bullet_damage)
			Fx.spark(get_tree(), r.position)
			break
		if col != null and col.is_in_group("explosive"):
			if col.has_method("take_damage"):
				col.take_damage(bullet_damage)
			if left > 0:
				left -= 1
				excl.append(r.rid)
				p = (r.position as Vector3) + dir * 0.05
				continue
			break
		break
	Fx.sfx(get_tree(), "heavy", -10.0, 0.8)


func _build_telegraph() -> void:
	telegraph = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.05, 0.05)
	telegraph.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# sem billboard: a camara e lateral fixa, a rotacao em Z alinha a linha a mira
	mat.albedo_color = Color(0.95, 0.15, 0.1)
	telegraph.material_override = mat
	telegraph_mat = mat
	telegraph.visible = false
	# filho do inimigo mas posicionado em global: acompanha sem herdar rotacao do modelo
	telegraph.top_level = true
	add_child(telegraph)


func _update_telegraph() -> void:
	if telegraph == null or dead:
		return
	# linha SO na janela de perigo: em COMBAT, a ver o player e a menos de
	# aim_warn_time do proximo tiro (ou com rajada em curso). Fora disso, invisivel.
	if not hitscan or not sees_player or state != State.COMBAT:
		telegraph.visible = false
		return
	if shots_left <= 0 and cooldown > aim_warn_time:
		telegraph.visible = false
		return
	var spawn := _muzzle_spawn()
	var dir := _sniper_dir(spawn)
	# laranja = ainda a seguir; vermelho = TRAVADA (hora de sair da linha)
	if telegraph_mat != null:
		telegraph_mat.albedo_color = Color(1.0, 0.1, 0.05) if scope_locked else Color(0.95, 0.55, 0.15)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(spawn, spawn + dir * vision_range)
	q.exclude = [get_rid()]
	var r := space.intersect_ray(q)
	var end: Vector3 = r.position if not r.is_empty() else spawn + dir * vision_range
	var length := spawn.distance_to(end)
	if length < 0.05:
		telegraph.visible = false
		return
	telegraph.visible = true
	telegraph.global_position = (spawn + end) * 0.5
	telegraph.global_rotation = Vector3(0.0, 0.0, atan2(end.y - spawn.y, end.x - spawn.x))
	telegraph.scale = Vector3(length, 1.0, 1.0)


# Direcao do tiro da sniper: a mira travada (com erro) e nao a posicao atual do player.
func _sniper_dir(spawn: Vector3) -> Vector3:
	if scope_ready:
		return scope_dir
	return _aim_direction(spawn)


# Mira da sniper: varre ate ao player a aim_turn_speed, trava aim_lock_time antes do
# tiro (com erro aleatorio) e fica travada ate disparar. Sem ver o player, desliga.
func _update_sniper_aim(delta: float) -> void:
	if not hitscan:
		return
	if not sees_player or state != State.COMBAT:
		scope_ready = false
		scope_locked = false
		return
	var spawn := _muzzle_spawn()
	var want := _aim_direction(spawn)
	if not scope_ready or not is_equal_approx(scope_facing, facing):
		# (re)comeca na horizontal e garante um tempo minimo de varrimento antes de travar
		scope_ready = true
		scope_locked = false
		scope_facing = facing
		scope_dir = Vector3(facing, 0.0, 0.0)
		if shots_left <= 0:
			cooldown = maxf(cooldown, aim_lock_time + 0.45)
	if shots_left > 0 or cooldown <= aim_lock_time:
		if not scope_locked:
			scope_locked = true
			var err := deg_to_rad(randf_range(-aim_error_deg, aim_error_deg))
			scope_dir = scope_dir.rotated(Vector3.BACK, err).normalized()
		return
	scope_locked = false
	var ang := scope_dir.angle_to(want)
	var step := deg_to_rad(aim_turn_speed) * delta
	if ang <= step:
		scope_dir = want
	else:
		scope_dir = scope_dir.slerp(want, step / ang)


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


func _try_throw_grenade(dist: float, sees: bool) -> void:
	if not sees or grenade_cooldown <= 0.0 or grenade_timer > 0.0 or grenade_scene == null:
		return
	if dist < grenade_min_range or dist > grenade_max_range or not is_instance_valid(player):
		return
	grenade_timer = grenade_cooldown
	var g = grenade_scene.instantiate()
	g.source = Explosion.ENEMY
	g.thrower = self
	if grenade_blast_damage >= 0:
		g.blast_damage = grenade_blast_damage
	get_tree().current_scene.add_child(g)
	g.global_position = global_position + Vector3(facing * 0.5, 1.3, 0.0)
	# Arco calculado: tempo de voo t fixo; vx = dx/t; vy = dy/t + g*t/2.
	var target: Vector3 = Fx.center(player)
	var dx: float = target.x - g.global_position.x
	var dy: float = target.y - g.global_position.y
	var t: float = clampf(absf(dx) / 10.0 + 0.5, 0.6, 1.4)
	g.linear_velocity = Vector3(dx / t, dy / t + 0.5 * gravity * t, 0.0)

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


func _build_alert_mark() -> void:
	alert_mark = Label3D.new()
	alert_mark.text = "!"
	alert_mark.font_size = 96
	alert_mark.fixed_size = false
	alert_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	alert_mark.modulate = Color(1.0, 0.85, 0.2)
	alert_mark.outline_size = 12
	alert_mark.outline_modulate = Color(0.0, 0.0, 0.0)
	# cabeca da capsula no topo (0,9) + metade da altura do texto: assenta na cabeca
	alert_mark.position = Vector3(0.0, 1.15, 0.0)
	alert_mark.visible = false
	add_child(alert_mark)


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


# Atordoamento (Pulso Eletrico do player): congela a IA por duration segundos,
# cancela a rajada em curso e apaga a linha de mira da sniper.
func stun(duration: float) -> void:
	if dead or duration <= 0.0:
		return
	stun_timer = maxf(stun_timer, duration)
	shots_left = 0
	burst_timer = 0.0
	if telegraph != null:
		telegraph.visible = false

# Knockback (Anger of Stick): empurra na direcao do tiro com um pop para cima
# e atordoa por instantes. Chamado por balas e sniper do player.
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
