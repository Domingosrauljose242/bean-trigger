extends CharacterBody3D

signal health_changed(current: int, max: int)
signal special_changed(current: int, max: int)
signal died

@export var speed: float = 6.0
@export var jump_velocity: float = 8.0
@export var max_jumps: int = 2
@export var gravity: float = 20.0
@export var locked_z: float = 0.0
@export var max_health: int = 5

@export_group("Tiro Basico")
@export var fire_cooldown: float = 0.18

@export_group("Especial (Bullet Time)")
@export var bullet_time_scale: float = 0.3
@export var bullet_time_transition_speed: float = 6.0
@export var special_max: int = 100
@export var special_cost: int = 50
# Provisorio: recarga com o tempo. Depois trocar por add_special() ao matar inimigos.
@export var special_regen_per_second: float = 4.0

@onready var muzzle: Marker3D = $Muzzle
@onready var model: Node3D = $Model

var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")

# Entradas vindas do touch_controls.gd
var touch_direction: float = 0.0
var jump_pressed: bool = false
var touch_fire_held: bool = false
var touch_special_held: bool = false

var facing_right: bool = true
var current_health: int
var is_dead: bool = false

var jumps_done: int = 0
var fire_timer: float = 0.0

var special_current: float = 0.0
var special_active: bool = false
var special_fire_requested: bool = false
var special_input_prev: bool = false
var last_emitted_special: int = -1

var current_time_scale: float = 1.0


func _ready() -> void:
	add_to_group("player")
	_ensure_special_action()
	current_health = max_health
	special_current = float(special_max)
	health_changed.emit(current_health, max_health)
	_emit_special_if_changed()


func _ensure_special_action() -> void:
	# Registra a acao "special" por codigo (botao direito do mouse ou tecla Q)
	# para nao depender de editar o project.godot.
	if InputMap.has_action("special"):
		return
	InputMap.add_action("special")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("special", mouse)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_Q
	InputMap.action_add_event("special", key)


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

	# Tiro basico: segurar o botao dispara em rajada. Fica bloqueado durante o especial.
	fire_timer -= delta
	var wants_fire: bool = Input.is_action_pressed("shoot") or touch_fire_held
	if wants_fire and not special_active and fire_timer <= 0.0:
		shoot()
		fire_timer = fire_cooldown

	# Especial: dispara ao soltar o botao e gasta a barra.
	if special_fire_requested:
		special_fire_requested = false
		special_current -= special_cost
		_emit_special_if_changed()
		shoot()

	velocity.x = move_direction * speed
	velocity.z = (locked_z - position.z) * 10.0

	if move_direction > 0:
		facing_right = true
		model.rotation.y = PI / 2
	elif move_direction < 0:
		facing_right = false
		model.rotation.y = -PI / 2

	move_and_slide()


func shoot() -> void:
	var bullet = bullet_scene.instantiate()
	get_parent().add_child(bullet)
	bullet.global_position = muzzle.global_position
	bullet.set_initial_direction(1.0 if facing_right else -1.0)


func take_damage(amount: int) -> void:
	if is_dead:
		return
	current_health -= amount
	health_changed.emit(current_health, max_health)
	if current_health <= 0:
		is_dead = true
		died.emit()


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
