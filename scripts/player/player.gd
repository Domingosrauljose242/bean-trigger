extends CharacterBody3D

signal health_changed(current: int, max: int)
signal special_changed(current: int, max: int)
# MuniÃ§Ã£o em dois niveis: mag (pente, o que dispara) e ammo (reserva, com limite
# max_ammo). mag/reserva -1 = ilimitada (pistola padrao, sem recarga).
signal weapon_changed(weapon: WeaponData, mag: int, reserve: int, reloading: bool)
signal died
# Chances por nivel (renascer no mesmo sitio). current = chances que restam, contando a atual.
signal chances_changed(current: int, max: int)
# Explosivos arremessaveis: slot separado do arsenal de armas (nao usa o circulo da arma).
signal explosives_changed(data: ExplosiveData, count: int, max_count: int, types: int)
# Titan: active = entrou/saiu do traje; current/max_hp = vida do Titan. As HUDs trocam de modo.
signal titan_changed(active: bool, current: int, max_hp: int)

@export var speed: float = 7.5
@export var jump_velocity: float = 9.0

@export_group("Corpo a corpo")
@export var melee_range: float = 1.6
@export var melee_damage: int = 20
@export var melee_cooldown: float = 3.0
@export var melee_knockback: float = 6.0
@export var max_jumps: int = 2
@export var gravity: float = 20.0
@export var locked_z: float = 0.0
# Abismo: cair abaixo disto e morte direta (sem dano parcial, sem plataforma).
@export var kill_y: float = -10.0
@export var max_health: int = 200
# Multiplicador aplicado a TODO o dano que o player recebe. Agora 1: o dano de cada
# inimigo/explosao (bullet_damage, ram_damage, blast_damage...) ja e o valor real.
@export var damage_scale: int = 1

@export_group("Chances (renascer)")
@export var max_chances: int = 3
# tempo (s) sem levar dano depois de renascer
@export var respawn_invulnerability: float = 2.0

@export_group("Explosivos")
# Se ficar vazio, carrega res://resources/explosives/grenade.tres.
@export var default_explosive: ExplosiveData
# So para testes: explosivos que o player ja comeca a ter, com a quantidade maxima.
@export var starting_extra_explosives: Array[ExplosiveData] = []
# escala de tempo enquanto o jogador mira um arremesso (bullet time leve)
@export var explosive_aim_time_scale: float = 0.3

@export_group("Titan")
# Ajustes do traje Titan (velocidade/dano/recarga dos misseis, etc.). Se ficar vazio,
# carrega res://resources/titan/titan_default.tres.
@export var titan_config: TitanConfig

@export_group("Armas")
# Se ficar vazio, carrega res://resources/weapons/pistol.tres.
@export var default_weapon: WeaponData
# Pistola padrao em duas maos: cada disparo sai das duas pistolas (duas balas).
# So vale para a pistola padrao; as outras armas mantem-se como estao.
@export var dual_pistols: bool = true
# Afastamento (m) de cada bala em relacao ao Muzzle, perpendicular a mira. 0 = as duas balas saem da mesma posicao e direcao.
@export var dual_pistol_spacing: float = 0.0
# So para testes: armas que o player ja comeca a ter, com municao cheia.
@export var starting_extra_weapons: Array[WeaponData] = []

@export_group("Especial (Pulso Eletrico)")
@export var special_max: int = 100
@export var special_cost: int = 50
# recarga passiva; o grosso da barra vem de matar inimigos (add_special)
@export var special_regen_per_second: float = 1.0
# raio maximo do domo (m); o anel expande ate la em pulse_expand_time (s)
@export var pulse_radius: float = 3.5
@export var pulse_expand_time: float = 0.4
# tempo (s) que o escudo bloqueia balas inimigas depois de aberto
@export var pulse_duration: float = 2.5
# atordoamento (s) de cada inimigo que o anel alcanca
@export var pulse_stun_time: float = 1.0
# velocidade (1/s) da transicao do slow motion da mira de explosivo
@export var bullet_time_transition_speed: float = 6.0

@export_group("Mira manual do tiro")
# atraso (s) do primeiro tiro de um toque novo: da tempo ao arrasto de definir a direcao
@export var fire_first_shot_delay: float = 0.08
# tempo (s) que a ultima direcao arrastada continua a valer para os toques seguintes
# (sem auto-mira, e isto que mantem a mira vertical entre toques: 0 = sempre horizontal)
@export var fire_aim_memory_time: float = 1.5

@onready var muzzle: Marker3D = $Muzzle
@onready var model: Node3D = $Model

var bullet_scene: PackedScene = preload("res://scenes/bullet/bullet.tscn")

# Entradas vindas do touch_controls.gd
var touch_direction: float = 0.0
var jump_pressed: bool = false
var touch_fire_held: bool = false
var touch_special_held: bool = false
var next_weapon_requested: bool = false
var throw_requested: bool = false
var next_explosive_requested: bool = false
var throw_cd: float = 0.0
var explosive_aiming: bool = false
var throw_manual_pending: bool = false
var throw_manual_velocity: Vector3 = Vector3.ZERO

# Arsenal de explosivos: o indice 0 e sempre o explosivo padrao (nunca sai do arsenal).
var explosive_arsenal: Array[ExplosiveData] = []
var explosive_counts: Dictionary = {}
var explosive_index: int = 0

var facing_right: bool = true
var current_health: int
var is_dead: bool = false
var chances_left: int = 3
var invulnerable_until_ms: int = 0
var _blinking: bool = false
# Ultimo chao onde o player ficou parado >= 0,3 s (renascer apos cair no abismo).
var last_safe_pos: Vector3 = Vector3.ZERO
var _floor_time: float = 0.0
# Checkpoint (cabine): renascer aqui. Sem cabine ativada, renasce no inicio do nivel.
var checkpoint_pos: Vector3 = Vector3.ZERO
var has_checkpoint: bool = false
var spawn_pos: Vector3 = Vector3.ZERO
# Sequencia de morte (close + slow motion) antes de renascer: sem input nem dano.
var dying: bool = false

var jumps_done: int = 0
var fire_timer: float = 0.0
# Instante (ms) do ultimo tiro: o animator usa-o para a pose de tiro (tambem com teclado/rato).
var last_shot_ms: int = -100000
var melee_cd: float = 0.0

# Arsenal: o indice 0 e sempre a pistola padrao (ilimitada, nunca sai).
var arsenal: Array[WeaponData] = []
var ammo: Dictionary = {}
var mag: Dictionary = {}
var current_index: int = 0
var reloading: bool = false
var reload_left: float = 0.0

var special_current: float = 0.0
var special_input_prev: bool = false
# Legado: o pulso nao bloqueia o tiro, por isso fica sempre false. Mantido porque
# o fire_aim_hud.gd (e outros) ainda podem ler player.special_active.
var special_active: bool = false
# Pulso eletrico em curso (electric_pulse.gd, filho do Player). null = inativo.
var pulse = null
# Traje Titan em curso (titan_suit.gd, filho do Player). null = normal.
var titan = null
# Mira manual do tiro (fire_aim_hud.gd). Vector3.ZERO = auto-mira.
var fire_aim_dir: Vector3 = Vector3.ZERO
var fire_aim_holding: bool = false
# Sniper (arma com manual_aim): fica em mira enquanto segura, dispara ao soltar.
var sniper_aiming: bool = false
# fogo continuo da sniper (HUD no limite do arrasto): mantem mira e camera entre tiros
var sniper_rapid: bool = false
# HUD de tiro: dedo de volta ao centro do botao = cancela o toque (sem rajada nem tiro ao soltar)
var fire_cancel: bool = false
var manual_shot_requested: bool = false
var manual_shot_dir: Vector3 = Vector3.ZERO
# Mira de cursor (PC): segurar J e apontar com o rato. Usa o mesmo pipeline da
# mira por arrasto (fire_aim_dir, memoria, previews), sem tocar no gesto touch.
var pc_aiming: bool = false
var pc_aim_dir: Vector3 = Vector3.ZERO
# Rato (PC): LMB segurado dispara com mira de cursor. So arma se o clique comecar
# fora da UI (circulo da arma, botao do explosivo, botoes touch, Controls).
var mouse_held: bool = false
var mouse_held_prev: bool = false
var fire_aim_memory: Vector3 = Vector3.ZERO
var fire_aim_memory_until_ms: int = 0
var fire_hold_until_ms: int = 0
var fire_touch_held_prev: bool = false
var fire_touch_shot: bool = false
var last_emitted_special: int = -1

var current_time_scale: float = 1.0

# Hit-stop: congela o tempo por instantes ao matar (medido em tempo real).
var hit_stop_until_ms: int = 0


func _ready() -> void:
	add_to_group("player")
	Fx.warm_up()
	_ensure_actions()

	if default_weapon == null:
		default_weapon = load("res://resources/weapons/pistol.tres")
	arsenal.append(default_weapon)
	for extra in starting_extra_weapons:
		add_weapon(extra, false)

	if titan_config == null:
		titan_config = load("res://resources/titan/titan_default.tres")
	if default_explosive == null:
		default_explosive = load("res://resources/explosives/grenade.tres")
	explosive_arsenal.append(default_explosive)
	explosive_counts[default_explosive] = mini(default_explosive.start_count, default_explosive.max_count)
	for extra in starting_extra_explosives:
		add_explosive(extra, extra.max_count)
	explosive_index = 0
	var explosive_hud = preload("res://scripts/ui/explosive_hud.gd").new()
	explosive_hud.name = "ExplosiveHUD"
	add_child(explosive_hud)
	var fire_hud = preload("res://scripts/ui/fire_aim_hud.gd").new()
	fire_hud.name = "FireAimHUD"
	add_child(fire_hud)
	var dual_visual = preload("res://scripts/player/dual_pistols.gd").new()
	dual_visual.name = "DualPistols"
	dual_visual.player = self
	add_child(dual_visual)
	current_health = max_health
	chances_left = max_chances
	last_safe_pos = global_position
	spawn_pos = global_position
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
	if not InputMap.has_action("grenade"):
		InputMap.add_action("grenade")
		var key_g := InputEventKey.new()
		key_g.physical_keycode = KEY_G
		InputMap.action_add_event("grenade", key_g)
		var key_f := InputEventKey.new()
		key_f.physical_keycode = KEY_F
		InputMap.action_add_event("grenade", key_f)
	if not InputMap.has_action("next_explosive"):
		InputMap.add_action("next_explosive")
		var key_x := InputEventKey.new()
		key_x.physical_keycode = KEY_X
		InputMap.action_add_event("next_explosive", key_x)
	if not InputMap.has_action("next_weapon"):
		InputMap.add_action("next_weapon")
		var key_e := InputEventKey.new()
		key_e.physical_keycode = KEY_E
		InputMap.action_add_event("next_weapon", key_e)
	if not InputMap.has_action("reload"):
		InputMap.add_action("reload")
		var key_r := InputEventKey.new()
		key_r.physical_keycode = KEY_R
		InputMap.action_add_event("reload", key_r)
	if not InputMap.has_action("melee"):
		InputMap.add_action("melee")
		var key_v := InputEventKey.new()
		key_v.physical_keycode = KEY_V
		InputMap.action_add_event("melee", key_v)


func _input(event: InputEvent) -> void:
	if is_dead:
		mouse_held = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if not _mouse_over_ui(event.position):
				mouse_held = true
		else:
			mouse_held = false
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			next_weapon()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			next_weapon()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1:
				select_weapon_index(0)
			KEY_2:
				select_weapon_index(1)
			KEY_3:
				select_weapon_index(2)
			KEY_4:
				select_weapon_index(3)
			KEY_5:
				select_weapon_index(4)


# PC: o clique comeca em cima de UI? (circulo da arma, explosivo, botoes touch, Controls)
func _mouse_over_ui(pos: Vector2) -> bool:
	var vp := get_viewport()
	if vp != null and vp.gui_get_hovered_control() != null:
		return true
	var tc = get_parent().get_node_or_null("TouchControls")
	if tc != null and tc.has_method("claims_point") and tc.claims_point(pos):
		return true
	var whud = get_parent().get_node_or_null("WeaponHUD")
	if whud != null and whud.has_method("claims_point") and whud.claims_point(pos):
		return true
	var ehud = get_node_or_null("ExplosiveHUD")
	if ehud != null and ehud.has_method("claims_point") and ehud.claims_point(pos):
		return true
	return false


func select_weapon_index(i: int) -> void:
	# Teclas 1-5 (PC): equipa o slot i do arsenal, se existir.
	if is_dead or _titan_running() or i < 0 or i >= arsenal.size() or i == current_index:
		return
	current_index = i
	fire_aim_memory = Vector3.ZERO
	sniper_aiming = false
	manual_shot_requested = false
	manual_shot_dir = Vector3.ZERO
	reloading = false
	_clear_scope_camera()
	_emit_weapon()


func emit_hud_state() -> void:
	# A HUD chama isto ao conectar, porque os sinais iniciais saem antes dela existir.
	health_changed.emit(current_health, max_health)
	chances_changed.emit(chances_left, max_chances)
	last_emitted_special = int(special_current)
	special_changed.emit(last_emitted_special, special_max)
	_emit_weapon()


func _process(delta: float) -> void:
	# Pisca durante a invulnerabilidade do renascimento.
	if Time.get_ticks_msec() < invulnerable_until_ms:
		_blinking = true
		model.visible = (Time.get_ticks_msec() / 100) % 2 == 0
	elif _blinking:
		_blinking = false
		model.visible = true

	# Especial: um toque (tecla Q, botao direito ou botao ESPECIAL) abre o Pulso
	# Eletrico se a barra chegar ao custo. So conta a transicao de nao-pressionado
	# para pressionado (nao repete sozinho se o botao ficar segurado).
	var special_input: bool = Input.is_action_pressed("special") or touch_special_held
	var just_pressed: bool = special_input and not special_input_prev
	special_input_prev = special_input

	if just_pressed and not is_dead and not dying and special_current >= special_cost and not _pulse_running():
		special_current -= special_cost
		_trigger_pulse()

	special_current = minf(special_current + special_regen_per_second * delta, float(special_max))
	_emit_special_if_changed()
	if Time.get_ticks_msec() < hit_stop_until_ms:
		Engine.time_scale = 0.05
		return

	var target_scale: float = 1.0
	if dying:
		target_scale = 0.25
	elif explosive_aiming and not is_dead:
		target_scale = explosive_aim_time_scale
	# Sniper: sem slow motion de proposito (jogo de acao, ritmo sempre rapido).
	# sniper_aiming so serve para a camera com look_ahead e a linha de mira.
	current_time_scale = lerp(current_time_scale, target_scale, bullet_time_transition_speed * delta)
	Engine.time_scale = current_time_scale

	# physics_ticks_per_second compensado para a fisica nao parecer "travada" no slow motion.
	# Tetos nos 120 Hz: em slow motion total (0,3x) daria 200 ticks/s e derretia telemoveis fracos.
	if current_time_scale < 1.0:
		Engine.physics_ticks_per_second = mini(int(60.0 / max(current_time_scale, 0.05)), 120)
	else:
		Engine.physics_ticks_per_second = 60


func _physics_process(delta: float) -> void:
	if dying:
		velocity = Vector3.ZERO
		return
	if is_dead:
		sniper_aiming = false
		manual_shot_requested = false
		_clear_scope_camera()
		return
	# Abismo infinito: morte direta pelo caminho normal (som, tremor, died).
	if global_position.y < kill_y:
		take_damage(current_health, true)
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
	# Recarga manual (R no PC; no touch e automatica ao esvaziar).
	if Input.is_action_just_pressed("reload"):
		request_reload()
	# Golpe rapido (V no PC, botao ATK no touch).
	melee_cd = maxf(melee_cd - delta, 0.0)
	if Input.is_action_just_pressed("melee"):
		request_melee()

	_handle_explosives(delta)

	# Recarga em curso: transfere da reserva no fim; trocar de arma cancela (next_weapon).
	if reloading:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()

	# Tiro da arma atual. Fica bloqueado durante o especial.
	# Arma normal: segurar dispara em rajada. Arma manual (sniper): fica em mira
	# enquanto segura e dispara ao soltar (sem arrasto vai na horizontal) ou
	# sozinha ao puxar o arrasto ate ao limite.
	fire_timer -= delta
	var touch_held: bool = touch_fire_held or fire_aim_holding or mouse_held
	var now_ms: int = Time.get_ticks_msec()
	var weapon_now: WeaponData = current_weapon()
	var is_manual: bool = weapon_now != null and weapon_now.manual_aim
	# PC: J ou LMB + rato = mira de cursor (so quando o touch nao esta a mirar).
	pc_aiming = false
	if (Input.is_action_pressed("shoot") or mouse_held) and not fire_aim_holding and not is_dead and not special_active:
		var cdir := _cursor_aim_dir()
		if cdir != Vector3.ZERO:
			pc_aiming = true
			pc_aim_dir = cdir
			set_fire_aim(cdir)
			if not is_manual:
				remember_fire_aim(cdir)
	if is_manual:
		var keyboard_holding: bool = Input.is_action_pressed("shoot") or mouse_held
		var pc_released: bool = Input.is_action_just_released("shoot") or (mouse_held_prev and not mouse_held)
		# Teclado/rato: segurar J/LMB mira para o cursor (camera, sem slow-mo); soltar dispara.
		# Sem cursor valido (toque puro), cai na horizontal.
		if keyboard_holding and not touch_held and not special_active and not is_dead:
			sniper_aiming = true
			_update_scope_camera(pc_aim_dir if pc_aiming else Vector3(1.0 if facing_right else -1.0, 0.0, 0.0))
		if pc_released and not touch_held:
			if fire_aim_dir != Vector3.ZERO:
				manual_shot_dir = fire_aim_dir.normalized()
			elif pc_aim_dir != Vector3.ZERO:
				manual_shot_dir = pc_aim_dir.normalized()
			else:
				manual_shot_dir = Vector3(1.0 if facing_right else -1.0, 0.0, 0.0)
			manual_shot_requested = true
		# Touch: a HUD liga/desliga sniper_aiming e enfileira o tiro ao soltar.
		# Enquanto mira pelo touch, mantem a camera na direcao arrastada.
		if sniper_aiming and touch_held and fire_aim_dir != Vector3.ZERO:
			_update_scope_camera(fire_aim_dir)
		if special_active or is_dead:
			manual_shot_requested = false
			if special_active:
				sniper_aiming = false
				_clear_scope_camera()
		if manual_shot_requested:
			manual_shot_requested = false
			if not sniper_rapid:
				sniper_aiming = false
				_clear_scope_camera()
			if not special_active and not reloading and fire_timer <= 0.0:
				if _consume_shot(weapon_now):
					fire_timer = weapon_now.fire_cooldown
					last_shot_ms = now_ms
					_fire_manual_weapon(weapon_now, manual_shot_dir)
			manual_shot_dir = Vector3.ZERO
		# Consome o edge para o modo rajada nao disparar ao trocar de arma.
		fire_touch_held_prev = touch_held
		fire_touch_shot = true
	else:
		if sniper_aiming:
			sniper_aiming = false
			_clear_scope_camera()
		manual_shot_requested = false
		manual_shot_dir = Vector3.ZERO
		sniper_rapid = false
		if touch_held and not fire_touch_held_prev:
			# toque novo: espera um pouco para o arrasto definir a direcao
			fire_hold_until_ms = now_ms + int(fire_first_shot_delay * 1000.0)
			fire_touch_shot = false
		var touch_ready: bool = touch_held and now_ms >= fire_hold_until_ms
		# toque curto, solto antes do atraso: dispara uma vez ao soltar
		var tap_release: bool = fire_touch_held_prev and not touch_held and not fire_touch_shot
		fire_touch_held_prev = touch_held
		# cancelado (X): ignora o toque; o J/LMB do PC nao e afetado
		var wants_fire: bool = Input.is_action_pressed("shoot") or ((touch_ready or tap_release) and not fire_cancel)
		if not touch_held:
			fire_cancel = false
		# O Titan processa a sua M134 no titan_suit.gd; este caminho continua a
		# servir exclusivamente as armas normais do jogador.
		if titan == null and wants_fire and not special_active and not reloading and fire_timer <= 0.0:
			if _consume_shot(current_weapon()):
				fire_timer = current_weapon().fire_cooldown
				last_shot_ms = now_ms
				fire_touch_shot = true
				_fire_current_weapon()
	# Largar o J/LMB limpa a mira de cursor (a memoria de 1,5 s continua, como no toque).
	if (Input.is_action_just_released("shoot") or (mouse_held_prev and not mouse_held)) and not touch_held:
		clear_fire_aim()
	mouse_held_prev = mouse_held

	velocity.x = move_direction * speed
	velocity.z = (locked_z - position.z) * 10.0

	# A mirar (arrasto/cursor), o personagem fica virado para a mira: corre de frente ou de costas e dispara.
	if fire_aim_dir.x != 0.0:
		pass
	elif move_direction > 0:
		facing_right = true
		model.rotation.y = PI / 2
	elif move_direction < 0:
		facing_right = false
		model.rotation.y = -PI / 2

	move_and_slide()
	_separate_from_enemies()
	# Guarda o ultimo chao estavel (nao a borda por onde acabou de cair).
	if is_on_floor():
		_floor_time += delta
		if _floor_time >= 0.3:
			last_safe_pos = global_position
	else:
		_floor_time = 0.0


# Inimigos nunca prendem o player: empurra-OS (nao o contrario), inclusive de
# cima da cabeca. Efeito colateral honesto: encostar alguem ao abismo conta.
func _separate_from_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Node3D) or not is_instance_valid(e):
			continue
		if e.get("dead") == true:
			continue
		var d: Vector3 = (e as Node3D).global_position - global_position
		if absf(d.x) < 0.9 and absf(d.y) < 1.6:
			var s: float = signf(d.x) if d.x != 0.0 else (1.0 if facing_right else -1.0)
			(e as Node3D).global_position.x += s * maxf(0.9 - absf(d.x), 0.05)


# ---------- Armas ----------

func current_weapon() -> WeaponData:
	return arsenal[current_index]


func add_weapon(weapon: WeaponData, equip: bool = true) -> bool:
	# Chamado pelos pickups. Pegar uma arma que ja tens reabastece pente e reserva.
	# Durante o Titan o inventario normal fica guardado: so as armas do traje
	# podem estar equipadas. O pickup fica no mapa para ser recolhido depois.
	if weapon == null or weapon.is_unlimited() or _titan_running():
		return false
	var fresh: bool = not arsenal.has(weapon)
	if fresh:
		arsenal.append(weapon)
	if weapon.pickup_amount > 0:
		# Missil: cada pickup SOMA ao que ja tens (ate mag_size); a reserva nao muda.
		var have: int = 0 if fresh else _mag_of(weapon)
		mag[weapon] = mini(have + weapon.pickup_amount, weapon.mag_size)
		ammo[weapon] = weapon.max_ammo if fresh else _reserve_of(weapon)
	else:
		mag[weapon] = weapon.mag_size
		ammo[weapon] = weapon.max_ammo
	if equip:
		current_index = arsenal.find(weapon)
		reloading = false
	_emit_weapon()
	return true


func next_weapon() -> void:
	if arsenal.size() <= 1 or _titan_running():
		return
	current_index = (current_index + 1) % arsenal.size()
	fire_aim_memory = Vector3.ZERO
	sniper_aiming = false
	manual_shot_requested = false
	manual_shot_dir = Vector3.ZERO
	reloading = false
	_clear_scope_camera()
	_emit_weapon()


# ---------- Pente e recarga ----------

func _mag_of(weapon: WeaponData) -> int:
	if weapon.is_unlimited():
		return -1
	return int(mag.get(weapon, 0))


func _reserve_of(weapon: WeaponData) -> int:
	if weapon.is_unlimited():
		return -1
	return int(ammo.get(weapon, 0))


# Tenta gastar 1 do pente. Devolve false se nao pode disparar (a recarregar, ou
# pente vazio: nesse caso arranca a recarga se houver reserva, senao a arma sai).
func _consume_shot(weapon: WeaponData) -> bool:
	if weapon.is_unlimited():
		return true
	if reloading:
		return false
	if _mag_of(weapon) > 0:
		mag[weapon] = _mag_of(weapon) - 1
		if _mag_of(weapon) <= 0:
			if _reserve_of(weapon) > 0:
				_start_reload()
			elif weapon.projectile_scene != null:
				# Missil: este ultimo ainda dispara; a arma sai logo a seguir (_fire_projectile_weapon).
				pass
			else:
				_remove_weapon(weapon)
				return false
		_emit_weapon()
		return true
	if _reserve_of(weapon) > 0:
		_start_reload()
	else:
		_remove_weapon(weapon)
	return false


func request_reload() -> void:
	# R no PC (no touch a recarga e automatica ao esvaziar).
	if is_dead:
		return
	var weapon := current_weapon()
	if weapon.is_unlimited() or reloading:
		return
	if _mag_of(weapon) < weapon.mag_size and _reserve_of(weapon) > 0:
		_start_reload()


func _start_reload() -> void:
	var weapon := current_weapon()
	if weapon.is_unlimited():
		return
	reloading = true
	reload_left = weapon.reload_time
	Fx.sfx(get_tree(), "reload", -6.0)
	_emit_weapon()


func _finish_reload() -> void:
	reloading = false
	var weapon := current_weapon()
	if not weapon.is_unlimited():
		var need: int = weapon.mag_size - _mag_of(weapon)
		var take: int = mini(need, _reserve_of(weapon))
		mag[weapon] = _mag_of(weapon) + take
		ammo[weapon] = _reserve_of(weapon) - take
	_emit_weapon()


# Golpe corpo a corpo: arco curto a frente (sem mira, sem municao). Acerta
# inimigos e barris; empurra forte para abrir espaco quando te cercam.
func request_melee() -> void:
	if is_dead or melee_cd > 0.0 or _titan_running():
		return
	melee_cd = melee_cooldown
	var facing: float = 1.0 if facing_right else -1.0
	var hit_any := false
	for group in ["enemy", "explosive", "trap_bunker"]:
		for t in get_tree().get_nodes_in_group(group):
			if not (t is Node3D) or not is_instance_valid(t):
				continue
			if t.get("dead") == true:
				continue
			var to: Vector3 = AimMath.aim_point(t) - global_position
			if to.x * facing <= 0.0:
				continue
			if absf(to.x) > melee_range or absf(to.y) > 1.5:
				continue
			if t.has_method("take_damage"):
				t.take_damage(melee_damage)
			if t.has_method("apply_knockback"):
				t.apply_knockback(Vector3(facing, 0.35, 0.0).normalized(), melee_knockback)
			Fx.spark(get_tree(), AimMath.aim_point(t))
			hit_any = true
	_spawn_melee_arc(facing)
	Fx.sfx(get_tree(), "swing", -8.0)
	Fx.shake(get_tree(), 0.12)
	if hit_any:
		GameFlow.haptic(25)


func _spawn_melee_arc(facing: float) -> void:
	# Arco branco e rapido a frente do player (puramente visual, 0,08 s).
	var root := Node3D.new()
	get_tree().current_scene.add_child(root)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.9)
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.5, 0.1)
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	root.add_child(mi)
	mi.global_position = global_position + Vector3(facing * melee_range * 0.5, 1.0, 0.0)
	mi.scale = Vector3(melee_range, 1.0, 1.0)
	await get_tree().create_timer(0.08, true, false, true).timeout
	if is_instance_valid(root):
		root.queue_free()


func hit_stop(duration: float) -> void:
	hit_stop_until_ms = maxi(hit_stop_until_ms, Time.get_ticks_msec() + int(duration * 1000.0))


# ---------- Explosivos (sistema orientado a dados, como as armas) ----------

func current_explosive() -> ExplosiveData:
	if explosive_arsenal.is_empty():
		return null
	return explosive_arsenal[explosive_index]


func explosive_count(data: ExplosiveData) -> int:
	return int(explosive_counts.get(data, 0))


# Origem do arremesso (usada tambem pelo preview da trajetoria).
func get_explosive_origin() -> Vector3:
	return muzzle.global_position + Vector3(0.0, 0.3, 0.0)


func _handle_explosives(delta: float) -> void:
	throw_cd -= delta
	if next_explosive_requested or Input.is_action_just_pressed("next_explosive"):
		next_explosive()
	next_explosive_requested = false
	var wants: bool = throw_requested or Input.is_action_just_pressed("grenade")
	throw_requested = false
	# Titan: o botao do explosivo lanca a salva de misseis (arrastar = mira manual).
	if wants and _titan_running():
		titan.fire_missiles(throw_manual_pending, throw_manual_velocity)
		wants = false
	var data := current_explosive()
	if wants and data != null and explosive_count(data) > 0 and throw_cd <= 0.0:
		throw_cd = data.cooldown
		throw_explosive(data)
	throw_manual_pending = false


func throw_explosive(data: ExplosiveData) -> void:
	var scene: PackedScene = data.projectile_scene
	if scene == null:
		scene = load("res://scenes/weapons/grenade.tscn")
	var g = scene.instantiate()
	# Configurar ANTES do add_child: o _ready do projetil le estes valores.
	g.data = data
	g.source = Explosion.NEUTRAL if data.friendly_fire else Explosion.PLAYER
	g.thrower = self
	get_parent().add_child(g)
	g.global_position = get_explosive_origin()
	if throw_manual_pending:
		# mira manual: velocidade escolhida no botao; vira o personagem para esse lado
		g.linear_velocity = Vector3(throw_manual_velocity.x, throw_manual_velocity.y, 0.0)
		if throw_manual_velocity.x != 0.0:
			facing_right = throw_manual_velocity.x > 0.0
			model.rotation.y = PI / 2 if facing_right else -PI / 2
	else:
		var dir: float = 1.0 if facing_right else -1.0
		g.linear_velocity = Vector3(dir * data.throw_speed + velocity.x * 0.5, data.throw_up, 0.0)
	explosive_counts[data] = explosive_count(data) - 1
	if explosive_count(data) <= 0 and data != default_explosive:
		_remove_explosive(data)
	_emit_explosive()


# Arremesso com a velocidade escolhida pelo jogador (respeita cooldown e quantidade).
func throw_explosive_with_velocity(vel: Vector3) -> void:
	throw_manual_velocity = vel
	throw_manual_pending = true
	throw_requested = true


# Chamado pelo botao quando comeca/termina a mira manual.
func set_explosive_aiming(on: bool) -> void:
	explosive_aiming = on


func request_throw() -> void:
	throw_requested = true


func request_grenade() -> void:
	# compatibilidade com codigo antigo
	request_throw()


func request_next_explosive() -> void:
	next_explosive_requested = true


func next_explosive() -> void:
	if explosive_arsenal.size() <= 1:
		return
	explosive_index = (explosive_index + 1) % explosive_arsenal.size()
	_emit_explosive()


func add_explosive(data: ExplosiveData, amount: int = -1) -> bool:
	# Chamado pelos pickups. Devolve false se ja esta cheio (o item nao e gasto).
	if is_dead or data == null:
		return false
	var add: int = data.pickup_amount if amount < 0 else amount
	var have: int = explosive_count(data)
	if have >= data.max_count:
		return false
	if not explosive_arsenal.has(data):
		explosive_arsenal.append(data)
		explosive_index = explosive_arsenal.size() - 1 # tipo novo: equipa
	explosive_counts[data] = mini(have + add, data.max_count)
	_emit_explosive()
	return true


func add_grenades(amount: int) -> bool:
	# compatibilidade com pickup.gd (kind GRENADE): entrega o explosivo padrao
	return add_explosive(default_explosive, amount)


func _remove_explosive(data: ExplosiveData) -> void:
	explosive_arsenal.erase(data)
	explosive_counts.erase(data)
	explosive_index = 0


func _emit_explosive() -> void:
	var data := current_explosive()
	if data == null:
		return
	explosives_changed.emit(data, explosive_count(data), data.max_count, explosive_arsenal.size())


func request_next_weapon() -> void:
	next_weapon_requested = true


func _fire_current_weapon() -> void:
	# O pente ja foi gasto no _consume_shot; aqui so dispara.
	var weapon: WeaponData = current_weapon()
	var fire_dir: Vector3 = _current_fire_dir()
	if dual_pistols and weapon == default_weapon:
		# Duas pistolas: duas balas em paralelo (uma por mao), som/tremor so uma vez.
		var aim: Vector3 = fire_dir if fire_dir != Vector3.ZERO else Vector3(1.0 if facing_right else -1.0, 0.0, 0.0)
		var side: Vector3 = Vector3(-aim.y, aim.x, 0.0).normalized() * dual_pistol_spacing
		_spawn_bullet(weapon, 0, weapon.pierces, fire_dir, false, side)
		_spawn_bullet(weapon, 0, weapon.pierces, fire_dir, true, -side)
		Fx.muzzle_flash(get_tree(), muzzle.global_position - side)
		return
	_spawn_bullet(weapon, 0, weapon.pierces, fire_dir)


func _remove_weapon(weapon: WeaponData) -> void:
	# Pente e reserva a zero: a arma sai do arsenal e volta a pistola padrao.
	arsenal.erase(weapon)
	ammo.erase(weapon)
	mag.erase(weapon)
	current_index = 0
	reloading = false
	_emit_weapon()


func _spawn_bullet(weapon: WeaponData, bounces: int, pierces: int, manual_dir: Vector3 = Vector3.ZERO, silent: bool = false, origin_offset: Vector3 = Vector3.ZERO) -> void:
	# Mira 100 % manual: direcao arrastada (ou memorizada) ou horizontal.
	# Sem auto-mira no tiro do player desde a decisao de mira manual total.
	var facing: float = 1.0 if facing_right else -1.0
	var aim_dir: Vector3 = Vector3(facing, 0.0, 0.0)
	if manual_dir != Vector3.ZERO:
		aim_dir = manual_dir.normalized()
	if not silent:
		Fx.muzzle_flash(get_tree(), muzzle.global_position + origin_offset)
		Fx.sfx(get_tree(), "heavy" if weapon.damage >= 3 else "shot", -8.0)
	# A M134 despeja muitos tiros pequenos: treme de modo continuo, sem acumular
	# uma sacudida de arma pesada por projÃ©til.
	if not silent:
		Fx.shake(get_tree(), 0.03 + 0.02 * weapon.damage)
	# Shotgun: N projeteis em leque (1 municao por disparo, nao por projetil).
	var n := maxi(weapon.pellets, 1)
	for i in n:
		var d := aim_dir
		if n > 1:
			var off := deg_to_rad(lerpf(-weapon.spread_deg * 0.5, weapon.spread_deg * 0.5, float(i) / float(n - 1)))
			d = aim_dir.rotated(Vector3.FORWARD, off)
		elif weapon.spread_deg > 0.0:
			# bala unica com desvio aleatorio (minigun do Titan)
			d = aim_dir.rotated(Vector3.FORWARD, deg_to_rad(randf_range(-weapon.spread_deg, weapon.spread_deg)))
		var bullet = bullet_scene.instantiate()
		# Configurar ANTES do add_child: o _ready da bala le estes valores.
		bullet.bullet_speed = weapon.bullet_speed
		bullet.damage = weapon.damage
		bullet.knockback = weapon.knockback_force
		bullet.max_bounces = bounces
		bullet.max_pierces = pierces
		get_parent().add_child(bullet)
		bullet.global_position = muzzle.global_position + origin_offset
		bullet.set_aim_direction(d)


# ---------- Pulso Eletrico (ESPECIAL) ----------

func _pulse_running() -> bool:
	return pulse != null and is_instance_valid(pulse)


func _trigger_pulse() -> void:
	var p = preload("res://scripts/player/electric_pulse.gd").new()
	# Configurar ANTES do add_child: o _ready do pulso le estes valores.
	p.radius = pulse_radius
	p.expand_time = pulse_expand_time
	p.duration = pulse_duration
	p.stun_time = pulse_stun_time
	pulse = p
	add_child(p)
	Fx.sfx(get_tree(), "special", -2.0)
	Fx.shake(get_tree(), 0.4)
	GameFlow.haptic(50)


# Usado pelo tiro hitscan da sniper inimiga: ponto onde o raio a->b toca o domo
# (null se nao ha pulso ativo ou o raio nao o toca).
func shield_block_point(a: Vector3, b: Vector3) -> Variant:
	if not _pulse_running():
		return null
	return pulse.block_point(a, b)


# true enquanto o domo bloqueia (usado pelas explosoes: com o pulso ativo,
# o fogo amigo nao te derrota nem atravessa o campo de forca).
func is_shield_blocking() -> bool:
	return _pulse_running() and pulse.is_blocking()


func _emit_weapon() -> void:
	var weapon: WeaponData = current_weapon()
	weapon_changed.emit(weapon, _mag_of(weapon), _reserve_of(weapon), reloading)


# ---------- Mira manual do tiro ----------

func set_fire_aim(dir: Vector3) -> void:
	# Chamado pelo fire_aim_hud durante o arrasto. Vira o personagem para o lado da mira.
	# Sem oscilacao na mira: o tiro sai exatamente para onde aponta (o tremor da
	# sniper e so visual, depois do disparo, e estabiliza sozinho).
	var d := Vector3(dir.x, dir.y, 0.0)
	if d == Vector3.ZERO:
		return
	fire_aim_dir = d.normalized()
	if fire_aim_dir.x != 0.0:
		facing_right = fire_aim_dir.x > 0.0
		model.rotation.y = PI / 2 if facing_right else -PI / 2


func clear_fire_aim() -> void:
	# volta a horizontal (sem auto-mira)
	fire_aim_dir = Vector3.ZERO


func remember_fire_aim(dir: Vector3) -> void:
	# a ultima direcao arrastada continua a valer por fire_aim_memory_time
	fire_aim_memory = dir
	fire_aim_memory_until_ms = Time.get_ticks_msec() + int(fire_aim_memory_time * 1000.0)


func clear_fire_memory() -> void:
	fire_aim_memory = Vector3.ZERO


func has_fire_memory() -> bool:
	return fire_aim_memory != Vector3.ZERO and Time.get_ticks_msec() < fire_aim_memory_until_ms


func _current_fire_dir() -> Vector3:
	if fire_aim_dir != Vector3.ZERO:
		return fire_aim_dir
	if has_fire_memory():
		# cada tiro com a mira que ficou renova o tempo e vira o personagem para esse lado
		fire_aim_memory_until_ms = Time.get_ticks_msec() + int(fire_aim_memory_time * 1000.0)
		if fire_aim_memory.x != 0.0:
			facing_right = fire_aim_memory.x > 0.0
			model.rotation.y = PI / 2 if facing_right else -PI / 2
		return fire_aim_memory
	return Vector3.ZERO


# Direcao do cursor do rato no plano de jogo (z = 0), a partir do Muzzle.
# ZERO se a camera nao existir ou o raio for paralelo ao plano.
func _cursor_aim_dir() -> Vector3:
	var cam := AimMath.gameplay_camera(get_tree())
	if cam == null:
		return Vector3.ZERO
	var mp: Vector2 = get_viewport().get_mouse_position()
	var ro: Vector3 = cam.project_ray_origin(mp)
	var rn: Vector3 = cam.project_ray_normal(mp)
	if absf(rn.z) < 0.0001:
		return Vector3.ZERO
	var t: float = -ro.z / rn.z
	if t < 0.0:
		return Vector3.ZERO
	var world: Vector3 = ro + rn * t
	var d: Vector3 = Vector3(world.x - muzzle.global_position.x, world.y - muzzle.global_position.y, 0.0)
	if d.length() < 0.05:
		return Vector3.ZERO
	return d.normalized()


# ---------- Sniper (arma com manual_aim) ----------

func set_sniper_aiming(on: bool) -> void:
	# Chamado pelo fire_aim_hud durante o arrasto. Bloqueado durante o especial.
	if special_active or is_dead:
		sniper_aiming = false
		return
	sniper_aiming = on


func request_manual_shot(dir: Vector3) -> void:
	# Chamado pelo fire_aim_hud ao soltar com arrasto valido. O tiro sai no
	# _physics_process (respeita cooldown e especial; se nao estiver pronto, descarta).
	if special_active or is_dead:
		return
	var w: WeaponData = current_weapon()
	if w == null or not w.manual_aim:
		return
	manual_shot_dir = Vector3(dir.x, dir.y, 0.0)
	if manual_shot_dir == Vector3.ZERO:
		# sem arrasto: dispara para a frente (toque seco nunca e tempo perdido)
		manual_shot_dir = Vector3(1.0 if facing_right else -1.0, 0.0, 0.0)
	manual_shot_dir = manual_shot_dir.normalized()
	manual_shot_requested = true


func _fire_manual_weapon(weapon: WeaponData, dir: Vector3) -> void:
	# Hitscan: a bala rapida atravessaria inimigos finos (Area3D checada 1x por tick),
	# por isso a sniper resolve tudo num raycast do Muzzle na direcao da mira.
	var d := Vector3(dir.x, dir.y, 0.0)
	if d == Vector3.ZERO:
		# Fallback horizontal: sem direcao, a sniper dispara para a frente, nunca sozinha.
		d = Vector3(1.0 if facing_right else -1.0, 0.0, 0.0)
	d = d.normalized()
	if d.x != 0.0:
		facing_right = d.x > 0.0
		model.rotation.y = PI / 2 if facing_right else -PI / 2
	var origin: Vector3 = muzzle.global_position
	# Arma de projetil (Missil): lanca a cena em vez do hitscan.
	if weapon.projectile_scene != null:
		_fire_projectile_weapon(weapon, d, origin)
		if not arsenal.has(weapon):
			sniper_aiming = false
			_clear_scope_camera()
		return
	var scan := _hitscan_scope(origin, d, weapon.aim_range, weapon.pierces, weapon.damage)
	for target in scan["targets"]:
		if is_instance_valid(target) and target.has_method("take_damage"):
			target.take_damage(weapon.damage)
		if is_instance_valid(target) and target.has_method("apply_knockback"):
			target.apply_knockback(d, weapon.knockback_force)
	if not scan["targets"].is_empty():
		Fx.sfx(get_tree(), "hit", -10.0)
		Fx.spark(get_tree(), scan["targets_pos"][0])
	Fx.muzzle_flash(get_tree(), origin)
	Fx.sfx(get_tree(), "heavy", -8.0)
	Fx.shake(get_tree(), 0.03 + 0.02 * weapon.damage)
	_spawn_tracer(origin, scan["end"], scan["first_pos"])
	# O pente ja foi gasto no _consume_shot; se a arma saiu, limpa mira e camera.
	if not arsenal.has(weapon):
		sniper_aiming = false
		_clear_scope_camera()


# Missil do player: voa em linha reta na direcao da mira manual (ver player_missile.gd).
func _fire_projectile_weapon(weapon: WeaponData, dir: Vector3, origin: Vector3) -> void:
	var m = weapon.projectile_scene.instantiate()
	# Configurar ANTES do add_child: o _ready do missil le estes valores.
	m.dir = dir
	m.missile_speed = weapon.bullet_speed
	m.blast_damage = weapon.damage
	m.owner_rid = get_rid()
	get_parent().add_child(m)
	m.global_position = origin
	Fx.muzzle_flash(get_tree(), origin)
	Fx.sfx(get_tree(), "heavy", -4.0, 0.8)
	Fx.shake(get_tree(), 0.15)
	# Ultimo missil gasto e sem reserva: a arma sai agora (voltas a pistola).
	if _mag_of(weapon) <= 0 and _reserve_of(weapon) <= 0:
		_remove_weapon(weapon)


# Mesma logica da linha de mira (fire_aim_hud): raycast iterativo do Muzzle,
# atravessa inimigos/barris ate ao limite de pierces, para na primeira parede.
# Devolve {"end": Vector3, "targets": Array, "targets_pos": Array, "first_pos": Vector3, "points": Array}.
func _hitscan_scope(origin: Vector3, dir: Vector3, max_range: float, pierces: int, damage: int) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]
	var targets: Array = []
	var targets_pos: Array = []
	var first_pos := Vector3.ZERO
	# Alcance cortado no limite do ecra (mesmo helper da linha de mira).
	var far := AimMath.scope_end(get_tree(), origin, dir, max_range)
	var p := origin
	var end := far
	var guard := 8
	var left := pierces
	while guard > 0:
		guard -= 1
		var q := PhysicsRayQueryParameters3D.create(p, far)
		q.exclude = excl
		var r := space.intersect_ray(q)
		if r.is_empty():
			break
		var col = r.collider
		# refem: o tiro para aqui (fogo amigo = derrota); nunca atravessa
		if col != null and col.is_in_group("hostage"):
			if col.has_method("take_damage"):
				col.take_damage(damage)
			end = r.position
			break
		# bunker da Bateria Tripla: o casco para o tiro e leva dano (ver trap_launcher.gd)
		if col != null and col.is_in_group("trap_bunker"):
			if col.has_method("take_damage"):
				col.take_damage(damage)
			Fx.spark(get_tree(), r.position)
			Fx.sfx(get_tree(), "hit", -10.0, 0.7)
			end = r.position
			break
		# helicoptero (corpo na layer propria): so e alvo na fase de ataque; antes o tiro atravessa-o
		var heli: Node = _heli_of(col)
		if heli != null:
			if heli.has_method("is_vulnerable") and heli.is_vulnerable():
				if targets.is_empty():
					first_pos = r.position
				targets.append(heli)
				targets_pos.append(r.position)
				if left <= 0:
					end = r.position
					break
				left -= 1
			excl.append(r.rid)
			p = r.position + dir * 0.05
			continue
		if col != null and (col.is_in_group("enemy") or col.is_in_group("explosive")):
			if targets.is_empty():
				first_pos = r.position
			targets.append(col)
			targets_pos.append(r.position)
			if left > 0:
				left -= 1
				excl.append(r.rid)
				p = r.position + dir * 0.05
				continue
		end = r.position
		break
	return {"end": end, "targets": targets, "targets_pos": targets_pos, "first_pos": first_pos, "points": targets_pos}


# Helicoptero dono deste corpo de colisao (o StaticBody3D e filho do heli_dropper), ou null.
func _heli_of(col) -> Node:
	if col is Node:
		var p: Node = (col as Node).get_parent()
		if p != null and p.is_in_group("helicopter"):
			return p
	return null


func _spawn_tracer(origin: Vector3, end: Vector3, first_pos: Vector3) -> void:
	# Tracador fino e sem sombreamento, igual a linha de mira: forte ate ao
	# primeiro inimigo atravessado, mais fraco depois.
	var total := origin.distance_to(end)
	if total < 0.05:
		return
	var root := Node3D.new()
	get_tree().current_scene.add_child(root)
	var mat_strong := StandardMaterial3D.new()
	mat_strong.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_strong.albedo_color = Color(1.0, 0.95, 0.6, 0.95)
	var mat_weak := StandardMaterial3D.new()
	mat_weak.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_weak.albedo_color = Color(1.0, 0.95, 0.6, 0.35)
	var segs: Array = []
	if first_pos != Vector3.ZERO and first_pos.distance_to(origin) < total - 0.05:
		segs = [[origin, first_pos, mat_strong], [first_pos, end, mat_weak]]
	else:
		segs = [[origin, end, mat_strong]]
	for s in segs:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var length := a.distance_to(b)
		if length < 0.05:
			continue
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 0.06, 0.06)
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = s[2]
		root.add_child(mi)
		mi.global_position = (a + b) * 0.5
		var ang := atan2(b.y - a.y, b.x - a.x)
		mi.global_rotation = Vector3(0.0, 0.0, ang)
		mi.scale = Vector3(length, 1.0, 1.0)
	# Some rapido; ignora o time_scale para sumir mesmo em slow motion.
	await get_tree().create_timer(0.09, true, false, true).timeout
	if is_instance_valid(root):
		root.queue_free()


func _update_scope_camera(dir: Vector3) -> void:
	var rig = get_tree().get_first_node_in_group("camera_rig")
	if rig == null:
		return
	var w: WeaponData = current_weapon()
	if w == null or not w.manual_aim:
		return
	var d := Vector3(dir.x, dir.y, 0.0)
	if d != Vector3.ZERO:
		d = d.normalized()
	rig.look_ahead = Vector2(d.x, d.y) * w.scope_look_ahead
	rig.distance_offset = rig.camera_distance * (w.scope_zoom - 1.0)


func _clear_scope_camera() -> void:
	var rig = get_tree().get_first_node_in_group("camera_rig")
	if rig == null:
		return
	rig.look_ahead = Vector2.ZERO
	rig.distance_offset = 0.0


# ---------- Vida e especial ----------

func take_damage(amount: int, force: bool = false) -> void:
	if is_dead or dying:
		return
	# Invulneravel logo depois de renascer. force = abismo: ignora isto, senao o
	# player ficava a cair para sempre sem nunca morrer.
	if not force and Time.get_ticks_msec() < invulnerable_until_ms:
		return
	# Titan: o dano vai para a vida do Titan (a vida normal fica intacta). O abismo
	# (force) tira o traje em silencio e mata o player normalmente.
	if _titan_running():
		if not force:
			titan.absorb(amount * damage_scale)
			return
		titan.end_silent()
	# force (abismo) leva o valor exato; o resto passa pelo multiplicador.
	current_health -= amount if force else amount * damage_scale
	Fx.sfx(get_tree(), "hurt", -2.0)
	Fx.shake(get_tree(), 0.6)
	GameFlow.haptic(40)
	health_changed.emit(current_health, max_health)
	if current_health <= 0:
		_lose_chance()


# Vida a zero: gasta uma chance. Se sobrar alguma, renasce; senao morre (died).
func _lose_chance() -> void:
	var fell: bool = global_position.y < kill_y
	chances_left -= 1
	chances_changed.emit(chances_left, max_chances)
	if chances_left > 0:
		_death_sequence(fell)
		return
	is_dead = true
	reloading = false
	GameFlow.haptic(100)
	died.emit()


# Ativado pela cabine (checkpoint_booth.gd): proximo renascer acontece aqui.
func set_checkpoint(pos: Vector3) -> void:
	checkpoint_pos = pos
	has_checkpoint = true


# Morte com chances sobrando: close na personagem em slow motion, depois renasce.
# Queda no abismo salta o close (nao ha nada para ver la em baixo).
func _death_sequence(fell: bool) -> void:
	dying = true
	velocity = Vector3.ZERO
	explosive_aiming = false
	sniper_aiming = false
	manual_shot_requested = false
	reloading = false
	clear_fire_aim()
	var rig = get_tree().get_first_node_in_group("camera_rig")
	if not fell:
		if rig != null:
			rig.look_ahead = Vector2.ZERO
			rig.distance_offset = -4.2
			rig.add_shake(0.5)
		await get_tree().create_timer(1.3, true, false, true).timeout
		if not is_inside_tree():
			return
	_respawn(fell)
	if rig != null and is_instance_valid(rig):
		rig.distance_offset = 0.0
		if rig.has_method("snap"):
			rig.snap()
	dying = false


# Renasce na cabine ativada (ou no inicio do nivel). Inimigos, municao, armas e
# pickups ficam como estavam. Sem cabine, queda no abismo volta ao ultimo chao seguro.
func _respawn(fell: bool) -> void:
	current_health = max_health
	invulnerable_until_ms = Time.get_ticks_msec() + int(respawn_invulnerability * 1000.0)
	velocity = Vector3.ZERO
	jumps_done = 0
	if has_checkpoint:
		global_position = checkpoint_pos
	elif fell:
		global_position = last_safe_pos + Vector3(0.0, 0.2, 0.0)
	else:
		global_position = spawn_pos
	last_safe_pos = global_position
	_floor_time = 0.0
	explosive_aiming = false
	sniper_aiming = false
	manual_shot_requested = false
	clear_fire_aim()
	_clear_scope_camera()
	health_changed.emit(current_health, max_health)
	Fx.sfx(get_tree(), "special", -4.0)
	Fx.shake(get_tree(), 0.3)
	GameFlow.haptic(60)


func heal(amount: int) -> bool:
	# Devolve false se nao curou nada (vida cheia ou morto), para o item nao ser gasto.
	if is_dead or dying or current_health >= max_health:
		return false
	current_health = mini(current_health + amount, max_health)
	health_changed.emit(current_health, max_health)
	return true


func add_ammo_fraction(fraction: float) -> bool:
	# Reabastece a RESERVA de cada arma limitada (a pistola e ilimitada e nao conta).
	# O pente atual nao mexe; a recarga usa a reserva depois. Devolve false se nada mudou.
	var changed: bool = false
	for weapon in arsenal:
		if weapon.is_unlimited():
			continue
		var cap: int = weapon.max_ammo
		var before: int = _reserve_of(weapon)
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


# ---------- Titan ----------

func activate_titan(hp: int) -> bool:
	# Chamado pelo titan_pickup. Devolve false se ja e Titan (o item nao e gasto).
	if is_dead or dying or _titan_running():
		return false
	var t = preload("res://scripts/player/titan_suit.gd").new()
	# Configurar ANTES do add_child: o _ready do traje transforma o player.
	t.max_titan_health = hp
	t.config = titan_config
	titan = t
	add_child(t)
	return true


func _titan_running() -> bool:
	return titan != null and is_instance_valid(titan) and not titan.is_queued_for_deletion()


# 0..1 (1 = prontos): recarga dos misseis do Titan, lida pelo botao do explosivo.
func titan_missile_frac() -> float:
	return titan.missile_ready_frac() if _titan_running() else 1.0


# Misseis que restam no pente do Titan.
func titan_missiles_left() -> int:
	return titan.missiles_left() if _titan_running() else 0


func set_move_direction(dir: float) -> void:
	touch_direction = dir


func request_jump() -> void:
	jump_pressed = true

