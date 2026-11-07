@tool
extends EditorPlugin

var _dock: EnemyEventGraphDock

func _enter_tree() -> void:
	_dock = preload("res://addons/enemy_event_graph/enemy_event_graph_dock.gd").new()
	_dock.editor_interface = get_editor_interface()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)

func _exit_tree() -> void:
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()

func _handles(object: Object) -> bool:
	return object is EnemyEventGraph

func _edit(object: Object) -> void:
	if object is EnemyEventGraph and _dock != null:
		_dock.edit_resource(object)
