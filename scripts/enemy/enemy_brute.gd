extends "res://scripts/enemy/enemy.gd"
# Brute (Bruto): tanque lento. Dispara um LEQUE de balas lentas depois de um aviso
# ("!" vermelho), quase nao se deixa empurrar e entra em FURIA a rage_health_frac
# da vida (mais rapido, descansa menos, leque maior, cor mais quente).
# Mini-boss no nivel 2; mais tarde passa a ser o 3.o inimigo basico dos outros niveis.

@export_group("Brute")
# fracao do knockback que ele sofre (1 = normal; 0.35 = empurra-se pouco)
@export var knockback_resist: float = 0.35
# balas por disparo, abertas em leque (fan_spread_deg = desvio de cada ponta)
@export var fan_count: int = 3
@export var fan_spread_deg: float = 12.0
# tempo entre decidir atirar e o disparo (da chance de sair da linha)
@export var windup: float = 0.45

@export_group("Furia")
@export var rage_health_frac: float = 0.5
@export var rage_cooldown_mul: float = 0.65
@export var rage_speed_mul: float = 1.35
@export var rage_extra_bullets: int = 2
@export var rage_tint: Color = Color(0.85, 0.28, 0.1)

var _raged: bool = false
var _warn_left: float = 0.0


func _physics_process(delta: float) -> void:
	if _warn_left > 0.0:
		_warn_left -= delta
	super._physics_process(delta)


func _handle_fire(delta: float) -> void:
	var starting := shots_left <= 0 and cooldown <= 0.0
	super._handle_fire(delta)
	if starting and shots_left > 0:
		# a rajada so sai depois do aviso
		burst_timer = windup
		_warn_left = windup


func _shoot() -> void:
	if bullet_scene == null:
		return
	var spawn := _muzzle_spawn()
	var aim := _aim_direction(spawn)
	var n := maxi(fan_count + (rage_extra_bullets if _raged else 0), 1)
	for i in n:
		# t vai de -1 (uma ponta do leque) a +1 (a outra); 1 bala = reta
		var t := 0.0 if n == 1 else (float(i) / float(n - 1) - 0.5) * 2.0
		var dir := aim.rotated(Vector3.BACK, deg_to_rad(fan_spread_deg) * t)
		var bullet := bullet_scene.instantiate()
		if "direction" in bullet:
			bullet.direction = facing
		if "damage" in bullet:
			bullet.damage = bullet_damage
		if "bullet_speed" in bullet:
			bullet.bullet_speed = bullet_speed
		get_tree().current_scene.add_child(bullet)
		bullet.global_position = spawn
		if bullet.has_method("set_aim_direction"):
			bullet.set_aim_direction(dir)
	Fx.sfx(get_tree(), "heavy", -10.0, 0.75)
	Fx.shake(get_tree(), 0.08)


func apply_knockback(dir: Vector3, force: float) -> void:
	super.apply_knockback(dir, force * knockback_resist)
	# tanque: quase nao fica atordoado com o empurrao
	if not dead:
		knock_timer = minf(knock_timer, 0.06)


func take_damage(amount: int) -> void:
	super.take_damage(amount)
	if dead or _raged:
		return
	if float(health) <= float(max_health) * rage_health_frac:
		_enter_rage()


func _enter_rage() -> void:
	_raged = true
	fire_cooldown = maxf(fire_cooldown * rage_cooldown_mul, 0.5)
	move_speed *= rage_speed_mul
	windup *= 0.8
	if mesh != null:
		var m := StandardMaterial3D.new()
		m.albedo_color = rage_tint
		original_override = m
		mesh.material_override = m
	Fx.shake(get_tree(), 0.2)


# "!" vermelho durante o aviso do disparo; fora disso o comportamento normal
func _update_alert_mark() -> void:
	if alert_mark != null and not dead and _warn_left > 0.0:
		alert_mark.text = "!"
		alert_mark.modulate = Color(1.0, 0.2, 0.15)
		alert_mark.visible = true
		return
	super._update_alert_mark()
