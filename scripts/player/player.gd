extends CharacterBody3D

signal health_changed(current: int, max: int)
signal special_changed(current: int, max: int)
# ammo = -1 significa ilimitada (pistola padrao).
signal weapon_changed(weapon: WeaponData, ammo: int)
signal died

@export var speed: float = 6.0
@export var jump_velocity: float = 8.0
@export var max_jumps: int = 2
@export var gravity: float = 20.0
@export var locked_z: float = 0.0
@export var max_health: int = 5

@export_group("Auto-mira")
@export var auto_aim_enabled: bool = true
# alcance maximo (m) e abertura do cone (graus) para escolher alvo
@export var auto_aim_range: float = 12.0
@export var auto_aim_angle: float = 35.0

@export_group("Armas")
# Se ficar vazio, carrega res://resources/weapons/pistol.tres.
@export var default_weapon: WeaponData
# So para testes: armas que o player ja comeca a ter, com municao cheia.
@export var starting_extra_weapons: Array[WeaponData] = []

@export_group("Especial (Bullet Time)")
@export var bullet_time_scale: float = 0.3
@export var bullet_time_transition_speed: float = 6.0
@export var special_max: int = 100
@export var special_cost: int = 50
# Provisorio: recarga com o tempo. Depois trocar por add_special() ao matar inimigos.
@export var special_regen_per_second: float = 4.0
@export var special_bounces: int = 2
@export var special_pierces: int = 2

@onready var muzzle: Marker3D = $Muzzle
@onready var model: Node3D = $Model

var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")

# Entradas vindas do touch_controls.gd
var touch_direction: float = 0.0
var jump_pressed: bool = false
var touch_fire_held: bool = false
var touch_special_held: bool = false
var next_weapon_requested: bool = false

var facing_right: bool = true
var current_health: int
var is_dead: bool = false

var jumps_done: int = 0
var fire_timer: float = 0.0

# Arsenal: o indice 0 e sempre a pistola padrao (ilimitada, nunca sai).
var arsenal: Array[WeaponData] = []
var ammo: Dictionary = {}
var current_index: int = 0

var special_current: float = 0.0
var special_active: bool = false
var special_fire_requested: bool = false
var special_input_prev: bool = false
var last_emitted_special: int = -1

var current_time_scale: float = 1.0


func _ready() -> void:
	add_to_group("player")
	_ensure_actions()

	if default_weapon == null:
		default_weapon = load("res://resources/weapons/pistol.tres")
	arsenal.append(default_weapon)
	for extra in starting_extra_weapons:
		add_weapon(extra, false)

	current_health = max_health
	special_current = float(special_max)
	emit_hud_state()


func _ensure_actions() -> void:
	# Acoes registradas por codigo para nao depender de editar o project.godot.
	if not InputMap.has_action("special"):
		InputMap.add_action("special")
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("special", mouse)
		var key_q := InputEventKey.new()
		key_q.physical_keycode = KEY_Q
		InputMap.action_add_event("special", key_q)
	if not InputMap.has_action("next_weapon"):
		InputMap.add_action("next_weapon")
		var key_e := InputEventKey.new()
		key_e.physical_keycode = KEY_E
		InputMap.action_add_event("next_weapon", key_e)


func emit_hud_state() -> void:
	# A HUD chama isto ao conectar, porque os sinais iniciais saem antes dela existir.
	health_changed.emit(current_health, max_health)
	last_emitted_special = int(special_current)
	special_changed.emit(last_emitted_special, special_max)
	_emit_weapon()


func _process(delta: float) -> void:
	# O especial segue a logica "segurar para ativar bullet time, soltar para disparar".
	# So ativa na transicao de nao-pressionado para pressionado (evita ativar sozinho
	# se a barra encher enquanto o botao ja esta segurado).
	var special_input: bool = Input.is_action_pressed("special") or touch_special_held
	var just_pressed: bool = special_input and not special_input_prev
	special_input_prev = special_input

	if is_dead:
		special_active = false
	elif just_pressed and special_current >= special_cost:
		special_active = true
	elif not special_input and special_active:
		special_active = false
		special_fire_requested = true

	if not special_active:
		special_current = min(special_current + special_regen_per_second * delta, float(special_max))
	_emit_special_if_changed()

	var target_scale: float = bullet_time_scale if special_active else 1.0
	current_time_scale = lerp(current_time_scale, target_scale, bullet_time_transition_speed * delta)
	Engine.time_scale = current_time_scale

	# physics_ticks_per_second compensado para a fisica nao parecer "travada" no slow motion.
	Engine.physics_ticks_per_second = int(60.0 / max(current_time_scale, 0.05)) if current_time_scale < 1.0 else 60


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	var keyboard_direction: float = Input.get_axis("move_left", "move_right")
	var move_direction: float = clamp(keyboard_direction + touch_direction, -1.0, 1.0)

	if not is_on_floor():
		velocity.y -= gravity * delta

	# Salto duplo: no chao zera o contador. Cair de uma borda sem pular
	# gasta o primeiro salto (so sobra o salto extra no ar).
	if is_on_floor():
		jumps_done = 0
	elif jumps_done == 0:
		jumps_done = 1

	var wants_jump: bool = jump_pressed or Input.is_action_just_pressed("jump")
	jump_pressed = false
	if wants_jump and jumps_done < max_jumps:
		velocity.y = jump_velocity
		jumps_done += 1

	# Trocar de arma (tecla E ou botao touch).
	if next_weapon_requested or Input.is_action_just_pressed("next_weapon"):
		next_weapon()
	next_weapon_requested = false

	# Tiro da arma atual: segurar dispara em rajada. Fica bloqueado durante o especial.
	fire_timer -= delta
	var wants_fire: bool = Input.is_action_pressed("shoot") or touch_fire_held
	if wants_fire and not special_active and fire_timer <= 0.0:
		fire_timer = current_weapon().fire_cooldown
		_fire_current_weapon()

	# Especial: dispara ao soltar o botao, gasta a barra (nao gasta municao).
	if special_fire_requested:
		special_fire_requested = false
		special_current -= special_cost
		_emit_special_if_changed()
		_spawn_bullet(current_weapon(), special_bounces, special_pierces)

	velocity.x = move_direction * speed
	velocity.z = (locked_z - position.z) * 10.0

	if move_direction > 0:
		facing_right = true
		model.rotation.y = PI / 2
	elif move_direction < 0:
		facing_right = false
		model.rotation.y = -PI / 2

	move_and_slide()


# ---------- Armas ----------

func current_weapon() -> WeaponData:
	return arsenal[current_index]


func add_weapon(weapon: WeaponData, equip: bool = true) -> void:
	# Chamado pelos pickups. Pegar uma arma que ja tens reabastece a municao.
	if weapon == null or weapon.is_unlimited():
		return
	if not arsenal.has(weapon):
		arsenal.append(weapon)
	ammo[weapon] = weapon.max_ammo
	if equip:
		current_index = arsenal.find(weapon)
	_emit_weapon()


func next_weapon() -> void:
	if arsenal.size() <= 1:
		return
	current_index = (current_index + 1) % arsenal.size()
	_emit_weapon()


func request_next_weapon() -> void:
	next_weapon_requested = true


func _fire_current_weapon() -> void:
	var weapon: WeaponData = current_weapon()
	_spawn_bullet(weapon, 0, weapon.pierces)

	if weapon.is_unlimited():
		return
	ammo[weapon] -= 1
	if ammo[weapon] <= 0:
		_remove_weapon(weapon)
	else:
		_emit_weapon()


func _remove_weapon(weapon: WeaponData) -> void:
	# Municao acabou: a arma sai do arsenal e volta a pistola padrao.
	arsenal.erase(weapon)
	ammo.erase(weapon)
	current_index = 0
	_emit_weapon()


func _spawn_bullet(weapon: WeaponData, bounces: int, pierces: int) -> void:
	var bullet = bullet_scene.instantiate()
	# Configurar ANTES do add_child: o _ready da bala le estes valores.
	bullet.bullet_speed = weapon.bullet_speed
	bullet.damage = weapon.damage
	bullet.max_bounces = bounces
	bullet.max_pierces = pierces
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position
	var facing: float = 1.0 if facing_right else -1.0
	var aim_dir: Vector3 = Vector3(facing, 0.0, 0.0)
	if auto_aim_enabled:
		aim_dir = AutoAim.get_direction(get_tree(), muzzle.global_position, facing, auto_aim_range, auto_aim_angle)
	bullet.set_aim_direction(aim_dir)


func _emit_weapon() -> void:
	var weapon: WeaponData = current_weapon()
	var current_ammo: int = -1 if weapon.is_unlimited() else int(ammo[weapon])
	weapon_changed.emit(weapon, current_ammo)


# ---------- Vida e especial ----------

func take_damage(amount: int) -> void:
	if is_dead:
		return
	current_health -= amount
	health_changed.emit(current_health, max_health)
	if current_health <= 0:
		is_dead = true
		died.emit()


func heal(amount: int) -> bool:
	# Devolve false se nao curou nada (vida cheia ou morto), para o item nao ser gasto.
	if is_dead or current_health >= max_health:
		return false
	current_health = mini(current_health + amount, max_health)
	health_changed.emit(current_health, max_health)
	return true


func add_ammo_fraction(fraction: float) -> bool:
	# Reabastece cada arma limitada do arsenal (a pistola e ilimitada e nao conta).
	# Devolve false se nada mudou.
	var changed: bool = false
	for weapon in arsenal:
		if weapon.is_unlimited():
			continue
		var cap: int = weapon.max_ammo
		var before: int = ammo[weapon]
		if before >= cap:
			continue
		ammo[weapon] = mini(before + maxi(int(ceil(cap * fraction)), 1), cap)
		changed = true
	if changed:
		_emit_weapon()
	return changed


func add_special(amount: int) -> void:
	# Para o futuro: chamar ao matar inimigos ou fazer combos.
	special_current = min(special_current + amount, float(special_max))
	_emit_special_if_changed()


func _emit_special_if_changed() -> void:
	var value: int = int(special_current)
	if value != last_emitted_special:
		last_emitted_special = value
		special_changed.emit(value, special_max)


func set_move_direction(dir: float) -> void:
	touch_direction = dir


func request_jump() -> void:
	jump_pressed = true
