extends Area3D

@export var bullet_speed: float = 20.0
@export var damage: int = 1
@export var knockback: float = 0.0
# Ricochetes em paredes/chao.
@export var max_bounces: int = 0
# Inimigos extras que a bala atravessa depois do primeiro (tiro em cadeia).
@export var max_pierces: int = 0

var direction: Vector3 = Vector3.RIGHT
var lifetime: float = 3.0
var bounces_left: int
var pierces_left: int

@onready var ray: RayCast3D = $RayCast3D

func _ready() -> void:
	# Grupo para o tático detetar balas do player (dodge); sem depender do caminho do script.
	add_to_group("player_bullet")
	# Os valores sao definidos pelo player (arma atual) ANTES do add_child,
	# por isso aqui ja estao corretos.
	bounces_left = max_bounces
	pierces_left = max_pierces
	body_entered.connect(_on_body_entered)
	ray.target_position = Vector3.ZERO


func set_initial_direction(dir: float) -> void:
	direction = Vector3(dir, 0, 0)


# Direcao completa (com altura), usada pela auto-mira.
func set_aim_direction(dir: Vector3) -> void:
	direction = dir.normalized()


func _physics_process(delta: float) -> void:
	var motion: Vector3 = direction * bullet_speed * delta

	ray.target_position = direction.normalized() * (bullet_speed * delta + 0.15)
	ray.force_raycast_update()

	if ray.is_colliding():
		var collider = ray.get_collider()
		# refem: nunca atravessa nem quica; qualquer toque mata (fogo amigo = derrota)
		if collider and (collider.is_in_group("hostage")):
			if collider.has_method("take_damage"):
				collider.take_damage(damage)
			Fx.spark(get_tree(), global_position)
			Fx.sfx(get_tree(), "hit", -10.0)
			queue_free()
			return
		# bunker da Bateria Tripla: o casco leva dano (pouco fora do sobreaquecimento, ver
		# trap_launcher.gd) e a bala segue a regra normal de parede (quica ou some)
		if collider and collider.is_in_group("trap_bunker") and collider.has_method("take_damage"):
			collider.take_damage(damage)
			Fx.spark(get_tree(), global_position)
			Fx.sfx(get_tree(), "hit", -12.0, 0.7)
		if collider and not collider.is_in_group("enemy") and not collider.is_in_group("player") and not collider.is_in_group("explosive"):
			if bounces_left > 0:
				var normal: Vector3 = ray.get_collision_normal()
				direction = direction.bounce(normal).normalized()
				bounces_left -= 1
				# Recalcula o movimento com a nova direcao para nao entrar na parede.
				motion = direction * bullet_speed * delta
			else:
				queue_free()
				return

	position += motion

	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("enemy") or body.is_in_group("explosive") or body.is_in_group("hostage"):
		if body.has_method("take_damage"):
			body.take_damage(damage)
		if body.has_method("apply_knockback"):
			body.apply_knockback(direction, knockback)
		Fx.spark(get_tree(), global_position)
		Fx.sfx(get_tree(), "hit", -10.0)
		# Ricochetes (paredes) e acertos (inimigos) agora tem contadores separados.
		if pierces_left > 0:
			pierces_left -= 1
		else:
			queue_free()
