class_name CheckpointBooth
extends Node3D
## Cabine telefónica — ponto de controlo de fundo.
## Puramente visual (sem colisao): o player atravessa-a livremente. Ao chegar
## perto, guarda o progresso sozinho (vida, municoes, posicao e nivel atual).

@export var save_message: String = "Progresso guardado!"
@export_range(0.5, 5.0, 0.1) var save_reach: float = 2.5

const COOLDOWN: float = 3.0

var _gm = null
var _player: Node3D = null
var _cooldown: float = 0.0
var _lamp_mat: StandardMaterial3D = null

const IDLE_COLOR := Color(0.2, 1.0, 0.4)
const SAVE_COLOR := Color(1.0, 0.9, 0.2)


func _ready() -> void:
	var scene := get_tree().current_scene
	if scene != null:
		_gm = scene.get_node_or_null("GameManager")
	if _gm == null:
		_gm = _find_manager(get_tree().root)
	var lamp := get_node_or_null("Lamp") as MeshInstance3D
	if lamp != null:
		var src := lamp.material_override
		if src == null and lamp.mesh != null:
			src = (lamp.mesh as BoxMesh).material
		if src is StandardMaterial3D:
			_lamp_mat = (src as StandardMaterial3D).duplicate()
			lamp.material_override = _lamp_mat
	_set_lamp(IDLE_COLOR)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
		if _cooldown <= 0.0:
			_set_lamp(IDLE_COLOR)
	var player := _find_player()
	if player == null:
		return
	if player.global_position.distance_to(global_position) <= save_reach and _cooldown <= 0.0:
		_save(player)


func _find_player() -> Node3D:
	for n in get_tree().get_nodes_in_group("player"):
		if n is Node3D:
			return n
	return null


func _save(player: Node3D) -> void:
	if _gm == null or not is_instance_valid(_gm):
		return
	_cooldown = COOLDOWN
	_set_lamp(SAVE_COLOR)
	if _gm.has_method("save_checkpoint"):
		_gm.call("save_checkpoint")
	GameFlow.haptic(40)
	Fx.sfx(get_tree(), "pickup", -4.0)


func _find_manager(n: Node) -> Node:
	if n.has_signal("game_won") and n.has_signal("game_over"):
		return n
	for c in n.get_children():
		var r := _find_manager(c)
		if r:
			return r
	return null


func _set_lamp(c: Color) -> void:
	if _lamp_mat == null:
		return
	_lamp_mat.albedo_color = c
	_lamp_mat.emission = c
	_lamp_mat.emission_energy_multiplier = 3.0