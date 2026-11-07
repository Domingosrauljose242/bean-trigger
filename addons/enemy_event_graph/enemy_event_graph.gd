@tool
class_name EnemyEventGraph
extends Resource
## Grafo serializavel usado por EnemyEventAgent. Cada node e um Dictionary para que
## o ficheiro .tres continue simples e possa ser versionado no Git.

@export var nodes: Array[Dictionary] = []
@export var links: Array[Dictionary] = []

func add_node(kind: String, title: String, position := Vector2.ZERO) -> Dictionary:
	var item := {
		"id": _new_id(), "kind": kind, "title": title,
		"position": position, "data": {}
	}
	nodes.append(item)
	emit_changed()
	return item

func remove_node(id: String) -> void:
	nodes = nodes.filter(func(item): return str(item.get("id", "")) != id)
	links = links.filter(func(link): return str(link.get("from", "")) != id and str(link.get("to", "")) != id)
	emit_changed()

func node_by_id(id: String) -> Dictionary:
	for item in nodes:
		if str(item.get("id", "")) == id:
			return item
	return {}

func successors(id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for link in links:
		if str(link.get("from", "")) == id:
			var item := node_by_id(str(link.get("to", "")))
			if not item.is_empty():
				result.append(item)
	return result

func _new_id() -> String:
	return "%s_%s" % [Time.get_ticks_usec(), randi()]
