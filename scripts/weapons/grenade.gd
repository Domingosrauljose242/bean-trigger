extends RigidBody3D
# Granada: projetil com arco (gravidade + quicar) que explode por pavio ou impacto.
# Quem lanca (player ou inimigo) configura source/thrower ANTES do add_child e
# define linear_velocity DEPOIS.

@export var fuse_time: float = 1.5
@export var blast_radius: float = 3.0
@export var blast_damage: int = 30
# explode ao tocar num alvo (do lado oposto) ou num barril, sem esperar o pavio
@export var impact_detonate: bool = true

var source: int = 0 # Explosion.PLAYER
var thrower: Node = null
var detonated: bool = false
# opcional: tipo de explosivo (ExplosiveData). Se definido, sobrepoe os exports acima.
var data: ExplosiveData = null


func _ready() -> void:
	add_to_group("grenade")
	if data != null:
		fuse_time = data.fuse_time
		blast_radius = data.blast_radius
		blast_damage = data.blast_damage
		impact_detonate = data.impact_detonate
		gravity_scale = data.gravity_scale
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	if thrower is PhysicsBody3D:
		add_collision_exception_with(thrower)


func _physics_process(delta: float) -> void:
	fuse_time -= delta
	if fuse_time <= 0.0:
		_detonate()


func _on_body_entered(body: Node) -> void:
	if not impact_detonate:
		return
	# granada do player pode ter source NEUTRAL (fogo amigo): ainda conta como do player
	var from_player: bool = source == Explosion.PLAYER or (thrower != null and thrower.is_in_group("player"))
	var hit_enemy: bool = from_player and body.is_in_group("enemy")
	var hit_player: bool = source == Explosion.ENEMY and body.is_in_group("player")
	if hit_enemy or hit_player or body.is_in_group("explosive"):
		_detonate()


func _detonate() -> void:
	if detonated:
		return
	detonated = true
	Explosion.detonate(get_tree(), global_position, blast_radius, blast_damage, source, [get_rid()])
	queue_free()