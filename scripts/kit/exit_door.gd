class_name ExitDoor
extends Node3D
## Porta de fim de nivel (peca KIT reutilizavel): o player entra na area e o
## nivel termina com vitoria. Com require_clear, a porta so abre depois de
## limpar os inimigos (lampada vermelha = trancada, verde = aberta). A HUD ja
## mostra quantos inimigos faltam, por isso a porta trancada so vibra e rosna.

@export var require_clear: bool = true
@export var win_message: String = "Nível completo!"
## Distancia (m) a que o player conta como "chegou" ao batente. A capsula do
## player tem raio 0,4, por isso 0,9 = o corpo dele a menos de 0,5 m da porta.
@export_range(0.3, 3.0, 0.05) var win_reach: float = 0.9

const LOCKED := Color(1.0, 0.16, 0.22)
const OPEN := Color(0.25, 1.0, 0.45)

var _gm = null
var _lamp_mat: StandardMaterial3D = null
# Ja avisou que a porta esta trancada nesta visita (evita rosnar a cada frame).
var _warned: bool = false


func _ready() -> void:
	# Duplica o material da lampada: a cor e por instancia, nao partilhada.
	var lamp := get_node_or_null("Lamp") as MeshInstance3D
	if lamp != null:
		var src: Material = lamp.material_override
		if src == null and lamp.mesh != null:
			src = (lamp.mesh as BoxMesh).material
		if src is StandardMaterial3D:
			_lamp_mat = (src as StandardMaterial3D).duplicate()
			lamp.material_override = _lamp_mat
	var scene := get_tree().current_scene
	if scene != null:
		_gm = scene.get_node_or_null("GameManager")
	if _gm == null:
		_gm = _find_manager(get_tree().root)
	if _gm != null and _gm.has_signal("enemy_count_changed"):
		_gm.enemy_count_changed.connect(_refresh_lamp)
	# O mesmo padrao do pickup.gd: sondamos get_overlapping_bodies() a cada
	# frame de fisica em vez de confiar no sinal body_entered (que falha quando
	# o player ja esta dentro no 1.o frame em que a area acorda).
	set_physics_process(true)
	_refresh_lamp()


## O player esta dentro da area agora? Area3D + get_overlapping_bodies(), como no
## pickup.gd. A area e larga de proposito: quem decide o limite de 0,5 m e a
## distancia abaixo, nao a caixa (assim nao depende de camadas de colisao).
func _player_inside() -> Node3D:
	var area := get_node_or_null("Trigger") as Area3D
	if area != null:
		for body in area.get_overlapping_bodies():
			if body.is_in_group("player"):
				return body
		return null
	# Sem area (instancia mal montada): cai para o grupo, para nunca falhar calado.
	for n in get_tree().get_nodes_in_group("player"):
		if n is Node3D:
			return n
	return null


## O player chegou ao batente? Distancia no eixo X (a porta e um plano lateral),
## medida do centro da porta ao centro do player: win_reach ja inclui o raio da
## capsula, por isso da para afinar o valor no Inspector sem mexer na geometria.
func _at_door(p: Node3D) -> bool:
	return absf((p as Node3D).global_position.x - global_position.x) <= win_reach


func _physics_process(_delta: float) -> void:
	var body := _player_inside()
	if body == null or not _at_door(body):
		_warned = false
		return
	if _gm == null or not is_instance_valid(_gm):
		return
	if _gm.get("game_ended") == true:
		return
	if _is_open():
		if _gm.has_method("finish_at_door"):
			_gm.call("finish_at_door", win_message)
	elif not _warned:
		# Uma so vez por visita: trancada faz "toc toc" e deixa andar.
		_warned = true
		GameFlow.haptic(30)
		Fx.sfx(get_tree(), "hit", -6.0)


func _find_manager(n: Node) -> Node:
	if n.has_signal("game_won") and n.has_signal("game_over"):
		return n
	for c in n.get_children():
		var r := _find_manager(c)
		if r:
			return r
	return null


func _is_open() -> bool:
	if _gm == null or not is_instance_valid(_gm):
		return true
	if not require_clear:
		return true
	return int(_gm.get("enemies_remaining")) <= 0


func _refresh_lamp(_remaining: int = -1) -> void:
	if _lamp_mat == null:
		return
	var c: Color = OPEN if _is_open() else LOCKED
	_lamp_mat.albedo_color = c
	_lamp_mat.emission = c
	_lamp_mat.emission_energy_multiplier = 2.0
