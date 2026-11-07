class_name EnemyEventRunner
extends Node
## Executor sem estado global: apenas caminha pelas ligacoes disparadas por um evento.

@export var graph: EnemyEventGraph
var _agent: EnemyEventAgent
var _timers: Dictionary = {}

func _ready() -> void:
	_agent = get_parent() as EnemyEventAgent
	if graph == null and _agent != null:
		graph = _agent.graph
	_setup_timers()

func _exit_tree() -> void:
	for timer in _timers.values():
		if is_instance_valid(timer):
			timer.queue_free()

func dispatch(event_name: String, payload := {}) -> void:
	if graph == null or _agent == null:
		return
	for node in graph.nodes:
		if str(node.get("kind", "")) == "event" and str(node.get("data", {}).get("event", "")) == event_name:
			_follow(str(node.get("id", "")), payload, {})

func _setup_timers() -> void:
	if graph == null:
		return
	for node in graph.nodes:
		if str(node.get("kind", "")) != "event" or str(node.get("data", {}).get("event", "")) != "timer":
			continue
		var timer := Timer.new()
		timer.wait_time = maxf(float(node.get("data", {}).get("seconds", 1.0)), 0.05)
		timer.one_shot = false
		timer.timeout.connect(func(): _follow(str(node.get("id", "")), {}, {}))
		add_child(timer)
		timer.start()
		_timers[str(node.get("id", ""))] = timer

func _follow(id: String, payload: Dictionary, visited: Dictionary) -> void:
	if visited.has(id) or graph == null:
		return
	visited[id] = true
	for next in graph.successors(id):
		if _execute(next, payload):
			_follow(str(next.get("id", "")), payload, visited.duplicate())

func _execute(node: Dictionary, payload: Dictionary) -> bool:
	var kind := str(node.get("kind", ""))
	var data: Dictionary = node.get("data", {})
	match kind:
		"move_to_target":
			_agent.move_towards_target(float(data.get("speed", 1.0)))
		"stop":
			_agent.stop()
		"set_speed":
			_agent.move_speed = maxf(float(data.get("value", _agent.move_speed)), 0.0)
		"damage_self":
			_agent.take_damage(float(data.get("amount", 1.0)))
		"despawn":
			_agent.queue_free()
		"emit":
			_agent.emit_event(str(data.get("event", "custom")), payload)
		"branch_target_exists":
			return _agent.target != null and is_instance_valid(_agent.target)
	return true
