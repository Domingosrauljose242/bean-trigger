@tool
class_name EnemyEventGraphDock
extends VBoxContainer

var editor_interface: EditorInterface
var graph: EnemyEventGraph
var graph_edit := GraphEdit.new()
var _selected_id := ""
var _details := VBoxContainer.new()
var _visual_nodes: Array[GraphNode] = []
var _create_enemy_dialog := ConfirmationDialog.new()
var _enemy_name_input := LineEdit.new()

const ARCHETYPE_SCRIPT = preload("res://addons/enemy_event_graph/enemy_archetype.gd")
const GRAPH_SCRIPT = preload("res://addons/enemy_event_graph/enemy_event_graph.gd")
const BASE_ENEMY_SCENE = preload("res://scenes/enemy/event_agent.tscn")

const NODE_OPTIONS := {
	"Evento: Spawn": ["event", "Spawned", {"event": "spawned"}],
	"Evento: Dano": ["event", "Damaged", {"event": "damaged"}],
	"Evento: Viu alvo": ["event", "Target seen", {"event": "target_seen"}],
	"Evento: Morte": ["event", "Died", {"event": "died"}],
	"Evento: Temporizador": ["event", "Timer", {"event": "timer", "seconds": 1.0}],
	"Mover para alvo": ["move_to_target", "Move to target", {"speed": 1.0}],
	"Parar": ["stop", "Stop", {}],
	"Definir velocidade": ["set_speed", "Set speed", {"value": 3.0}],
	"Se alvo existir": ["branch_target_exists", "Target exists?", {}],
	"Emitir evento": ["emit", "Emit event", {"event": "custom"}],
	"Destruir": ["despawn", "Despawn", {}]
}

func _ready() -> void:
	name = "Enemy Events"
	var header := HBoxContainer.new()
	var create := Button.new()
	create.text = "Novo grafo"
	create.pressed.connect(_create_graph)
	header.add_child(create)
	var create_enemy := Button.new()
	create_enemy.text = "Criar inimigo"
	create_enemy.tooltip_text = "Cria uma variante reutilizavel com perfil e logica proprios."
	create_enemy.pressed.connect(_ask_enemy_name)
	header.add_child(create_enemy)
	var add := MenuButton.new()
	add.text = "+ Nó"
	var menu := add.get_popup()
	for label in NODE_OPTIONS:
		menu.add_item(label)
	menu.id_pressed.connect(_add_node_from_menu)
	header.add_child(add)
	add_child(header)
	graph_edit.custom_minimum_size = Vector2(440, 460)
	graph_edit.connection_request.connect(_connect)
	graph_edit.disconnection_request.connect(_disconnect)
	graph_edit.node_selected.connect(_on_node_selected)
	graph_edit.end_node_move.connect(_store_node_positions)
	add_child(graph_edit)
	add_child(_details)
	_create_enemy_dialog.title = "Criar inimigo"
	_create_enemy_dialog.ok_button_text = "Criar"
	_create_enemy_dialog.min_size = Vector2i(360, 0)
	var prompt := Label.new()
	prompt.text = "Nome da variante"
	_create_enemy_dialog.add_child(prompt)
	_enemy_name_input.placeholder_text = "Ex.: Atirador pesado"
	_create_enemy_dialog.add_child(_enemy_name_input)
	_create_enemy_dialog.confirmed.connect(_create_enemy_variant)
	add_child(_create_enemy_dialog)

func edit_resource(resource: Resource) -> void:
	if resource is EnemyEventGraph:
		graph = resource
		_rebuild()

func _create_graph() -> void:
	graph = EnemyEventGraph.new()
	var directory := "res://resources/enemy_events"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var path := "%s/new_enemy_graph.tres" % directory
	var suffix := 1
	while ResourceLoader.exists(path):
		path = "%s/new_enemy_graph_%d.tres" % [directory, suffix]
		suffix += 1
	ResourceSaver.save(graph, path)
	editor_interface.get_resource_filesystem().scan()
	editor_interface.edit_resource(graph)
	_rebuild()

func _ask_enemy_name() -> void:
	_enemy_name_input.text = ""
	_create_enemy_dialog.popup_centered()
	_enemy_name_input.grab_focus()

func _create_enemy_variant() -> void:
	var display_name := _enemy_name_input.text.strip_edges()
	var slug := _slugify(display_name)
	if slug.is_empty():
		push_warning("Enemy Events: indica um nome para a variante.")
		return
	var profile_dir := "res://resources/enemy_events/variants"
	var scene_dir := "res://scenes/enemy/variants"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(profile_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	var profile_path := "%s/%s.tres" % [profile_dir, slug]
	var logic_path := "%s/%s_logic.tres" % [profile_dir, slug]
	var scene_path := "%s/%s.tscn" % [scene_dir, slug]
	# Repetir o mesmo nome e uma forma util de voltar diretamente a uma variante.
	if ResourceLoader.exists(scene_path):
		_open_variant(scene_path)
		return
	var logic := _create_base_logic()
	var profile: Resource = ARCHETYPE_SCRIPT.new()
	profile.set("display_name", display_name)
	profile.set("description", "Variante criada pelo Enemy Event Graph.")
	profile.set("event_graph", logic)
	var save_logic := ResourceSaver.save(logic, logic_path)
	var save_profile := ResourceSaver.save(profile, profile_path)
	if save_logic != OK or save_profile != OK:
		push_error("Enemy Events: nao foi possivel guardar a variante.")
		return
	var instance := BASE_ENEMY_SCENE.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	instance.name = display_name
	instance.set("archetype", profile)
	var variant_scene := PackedScene.new()
	var pack_result := variant_scene.pack(instance)
	instance.free()
	if pack_result != OK or ResourceSaver.save(variant_scene, scene_path) != OK:
		push_error("Enemy Events: nao foi possivel guardar a cena da variante.")
		return
	editor_interface.get_resource_filesystem().scan()
	_open_variant(scene_path)

## O ponto de partida de TODA variante. O criador recebe um inimigo funcional,
## com eventos e comportamento de perseguicao prontos para apenas personalizar.
func _create_base_logic() -> Resource:
	var logic: Resource = GRAPH_SCRIPT.new()
	logic.set("nodes", [
		{"id": "spawn", "kind": "event", "title": "Spawned", "position": Vector2(40, 60), "data": {"event": "spawned"}},
		{"id": "timer", "kind": "event", "title": "Think (0.2 s)", "position": Vector2(40, 180), "data": {"event": "timer", "seconds": 0.2}},
		{"id": "seen", "kind": "event", "title": "Target seen", "position": Vector2(40, 300), "data": {"event": "target_seen"}},
		{"id": "damaged", "kind": "event", "title": "Damaged", "position": Vector2(40, 420), "data": {"event": "damaged"}},
		{"id": "died", "kind": "event", "title": "Died", "position": Vector2(40, 540), "data": {"event": "died"}},
		{"id": "has_target", "kind": "branch_target_exists", "title": "Target exists?", "position": Vector2(310, 180), "data": {}},
		{"id": "move", "kind": "move_to_target", "title": "Chase target", "position": Vector2(570, 180), "data": {"speed": 1.0}},
		{"id": "stop", "kind": "stop", "title": "Stop", "position": Vector2(310, 540), "data": {}},
		{"id": "despawn", "kind": "despawn", "title": "Despawn", "position": Vector2(570, 540), "data": {}}
	])
	logic.set("links", [
		{"from": "spawn", "to": "move"},
		{"from": "timer", "to": "has_target"},
		{"from": "has_target", "to": "move"},
		{"from": "seen", "to": "move"},
		{"from": "damaged", "to": "move"},
		{"from": "died", "to": "stop"},
		{"from": "stop", "to": "despawn"}
	])
	return logic

func _open_variant(scene_path: String) -> void:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("Enemy Events: nao foi possivel abrir a cena da variante.")
		return
	var agent := packed.instantiate()
	var profile := agent.get("archetype") as Resource
	var logic: Resource = null
	if profile != null:
		logic = profile.get("event_graph") as Resource
	agent.free()
	# A cena torna-se a cena ativa do Godot; o painel mostra a logica dela.
	editor_interface.open_scene_from_path(scene_path)
	if logic != null:
		edit_resource(logic)
		editor_interface.edit_resource(logic)

func _slugify(value: String) -> String:
	var normalized := value.to_lower().strip_edges()
	for source in ["á", "à", "ã", "â", "ä"]:
		normalized = normalized.replace(source, "a")
	for source in ["é", "è", "ê", "ë"]:
		normalized = normalized.replace(source, "e")
	for source in ["í", "ì", "î", "ï"]:
		normalized = normalized.replace(source, "i")
	for source in ["ó", "ò", "õ", "ô", "ö"]:
		normalized = normalized.replace(source, "o")
	for source in ["ú", "ù", "û", "ü"]:
		normalized = normalized.replace(source, "u")
	normalized = normalized.replace("ç", "c")
	var result := ""
	for character in normalized:
		if character.unicode_at(0) >= 97 and character.unicode_at(0) <= 122 or character.unicode_at(0) >= 48 and character.unicode_at(0) <= 57:
			result += character
		elif not result.ends_with("_"):
			result += "_"
	return result.strip_edges().trim_suffix("_")

func _add_node_from_menu(index: int) -> void:
	if graph == null:
		_create_graph()
	var key: String = str(NODE_OPTIONS.keys()[index])
	var option: Array = NODE_OPTIONS[key]
	var item := graph.add_node(option[0], option[1], graph_edit.scroll_offset + Vector2(120, 100))
	item["data"] = option[2].duplicate()
	_rebuild()

func _rebuild() -> void:
	for connection in graph_edit.get_connection_list():
		graph_edit.disconnect_node(connection["from_node"], connection["from_port"], connection["to_node"], connection["to_port"])
	# Nunca iterar os filhos de GraphEdit: ele possui GraphElements internos que
	# nao pertencem ao add-on. Gerimos exclusivamente os GraphNodes que criamos.
	for visual in _visual_nodes:
		if is_instance_valid(visual):
			visual.queue_free()
	_visual_nodes.clear()
	if graph == null:
		return
	for item in graph.nodes:
		var visual := GraphNode.new()
		visual.name = str(item.get("id", ""))
		visual.title = str(item.get("title", "Node"))
		visual.position_offset = item.get("position", Vector2.ZERO)
		visual.set_slot_enabled_left(0, true)
		visual.set_slot_enabled_right(0, true)
		var label := Label.new()
		label.text = str(item.get("kind", ""))
		visual.add_child(label)
		graph_edit.add_child(visual)
		_visual_nodes.append(visual)
	for link in graph.links:
		graph_edit.connect_node(str(link.get("from", "")), 0, str(link.get("to", "")), 0)

func _store_node_positions() -> void:
	if graph == null:
		return
	for item in graph.nodes:
		var visual := graph_edit.get_node_or_null(NodePath(str(item.get("id", "")))) as GraphNode
		if visual != null:
			item["position"] = visual.position_offset
	graph.emit_changed()

func _connect(from: StringName, _from_port: int, to: StringName, _to_port: int) -> void:
	if graph == null or from == to:
		return
	for link in graph.links:
		if str(link.get("from", "")) == str(from) and str(link.get("to", "")) == str(to):
			return
	graph.links.append({"from": str(from), "to": str(to)})
	graph.emit_changed()

func _disconnect(from: StringName, _from_port: int, to: StringName, _to_port: int) -> void:
	if graph == null:
		return
	graph.links = graph.links.filter(func(link): return not (str(link.get("from", "")) == str(from) and str(link.get("to", "")) == str(to)))
	graph.emit_changed()

func _on_node_selected(node: Node) -> void:
	_selected_id = node.name
	_show_details()

func _show_details() -> void:
	for child in _details.get_children():
		child.queue_free()
	if graph == null:
		return
	var item := graph.node_by_id(_selected_id)
	if item.is_empty():
		return
	var title := Label.new()
	title.text = "Propriedades: %s" % item.get("title", "")
	_details.add_child(title)
	for key in item.get("data", {}):
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = "%s:" % key
		row.add_child(label)
		var value := LineEdit.new()
		value.text = str(item["data"][key])
		value.text_submitted.connect(func(text): item["data"][key] = _parse_value(text); graph.emit_changed())
		row.add_child(value)
		_details.add_child(row)

func _parse_value(value: String) -> Variant:
	if value.is_valid_float():
		return value.to_float()
	return value
