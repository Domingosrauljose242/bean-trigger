extends CharacterBody3D
# IA do inimigo por estados:
#  IDLE   -> parado (ou patrulha curta se patrol_distance > 0)
#  ALERT  -> viu o player; pausa de reacao antes de agir
#  COMBAT -> mantem distancia preferida e atira em rajadas
#  SEARCH -> perdeu o player de vista; vai ate a ultima posicao conhecida

enum State { IDLE, ALERT, COMBAT, SEARCH }

@export var max_health: int = 3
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
# granadas: 0 = nao lanca. Lanca quando o player esta entre min e max (m)
@export var grenade_cooldown: float = 0.0
@export var grenade_min_range: float = 4.0
@export var grenade_max_range: float = 10.0
@export var grenade_scene: PackedScene
# chance (0 a 1) de largar um item ao morrer; vazio = vida e municao padrao
@export var drop_chance: float = 0.35
@export var drop_scenes: Array[PackedScene] = []
# mira no player (com altura) quando ele esta a frente, dentro deste cone (graus)
@export var aim_at_player: bool = true
@export var aim_max_angle: float = 35.0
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
var dead: bool = false
var mesh: MeshInstance3D
var original_override: Material
var flash_mat: StandardMaterial3D
var muzzle: Node3D
var muzzle_x: float = 0.6
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group("enemy")
	health = max_health
	grenade_timer = grenade_cooldown * 0.5
	if grenade_cooldown > 0.0 and grenade_scene == null:
		grenade_scene = load("res://scenes/weapons/grenade.tscn")
	locked_z = global_position.z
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
	if bullet_scene == null:
		bullet_scene = load("res://scenes/enemy/enemy_bullet.tscn")
	if drop_scenes.is_empty():
		for path in ["res://scenes/pickups/health_pickup.tscn", "res://scenes/pickups/ammo_pickup.tscn"]:
			if ResourceLoader.exists(path):
				drop_scenes.append(load(path) as PackedScene)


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

	var sees := _can_see_player()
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


func _shoot() -> void:
	if bullet_scene == null:
		return
	var bullet := bullet_scene.instantiate()
	if "direction" in bullet:
		bullet.direction = facing
	get_tree().current_scene.add_child(bullet)
	Fx.sfx(get_tree(), "shot", -14.0, 0.7)
	var y_off := 1.0
	if muzzle:
		y_off = muzzle.position.y
	var spawn := global_position + Vector3(facing * muzzle_x, y_off, 0.0)
	bullet.global_position = spawn
	if bullet.has_method("set_aim_direction"):
		bullet.set_aim_direction(_aim_direction(spawn))


func _aim_direction(spawn: Vector3) -> Vector3:
	var fallback := Vector3(facing, 0.0, 0.0)
	if not aim_at_player or not is_instance_valid(player):
		return fallback
	var to := AutoAim.aim_point(player) - spawn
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
	get_tree().current_scene.add_child(g)
	g.global_position = global_position + Vector3(facing * 0.5, 1.3, 0.0)
	# Arco calculado: tempo de voo t fixo; vx = dx/t; vy = dy/t + g*t/2.
	var target: Vector3 = Fx.center(player)
	var dx: float = target.x - g.global_position.x
	var dy: float = target.y - g.global_position.y
	var t: float = clampf(absf(dx) / 10.0 + 0.5, 0.6, 1.4)
	g.linear_velocity = Vector3(dx / t, dy / t + 0.5 * gravity * t, 0.0)

func take_damage(amount: int) -> void:
	if dead:
		return
	health -= amount
	flash_timer = 0.15
	if mesh:
		mesh.material_override = flash_mat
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