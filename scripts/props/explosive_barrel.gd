extends StaticBody3D
# Barril explosivo: explode quando leva dano (bala, granada ou outra explosao).
# Le raio/dano do ExplosiveData (barrel.tres); vida e chain_delay sao proprios
# (arremessaveis nao tem HP). Vazio = carrega barrel.tres.
# Durante o chain_delay pisca para a cadeia ser visivel antes de explodir.

@export var data: ExplosiveData
@export var health: int = 1
@export var blast_radius: float = 3.5
@export var blast_damage: int = 40
@export var chain_delay: float = 0.12

var triggered: bool = false

var _blink: float = 0.0
var _mesh: MeshInstance3D
var _orig_override: Material
var _flash_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("explosive")
	if data == null:
		data = load("res://resources/explosives/barrel.tres") as ExplosiveData
	if data != null:
		blast_radius = data.blast_radius
		blast_damage = data.blast_damage
	_mesh = get_node_or_null("Mesh") as MeshInstance3D
	if _mesh != null:
		_orig_override = _mesh.material_override
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.9, 0.9)


func _process(delta: float) -> void:
	if not triggered or _mesh == null or not is_instance_valid(_mesh):
		return
	_blink += delta
	_mesh.material_override = _flash_mat if int(_blink / 0.07) % 2 == 0 else _orig_override


func take_damage(amount: int) -> void:
	if triggered:
		return
	health -= amount
	if health <= 0:
		triggered = true
		_blink = 0.0
		get_tree().create_timer(chain_delay).timeout.connect(_explode)


func _explode() -> void:
	Explosion.detonate(get_tree(), global_position, blast_radius, blast_damage, Explosion.NEUTRAL, [get_rid()])
	queue_free()
