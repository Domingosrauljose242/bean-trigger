class_name EnemyEventAgent
extends CharacterBody3D
## Inimigo unico e leve. Todo o comportamento vem do EnemyEventGraph, nao de subclasses.

signal enemy_event(event_name: String, payload: Dictionary)
signal died

@export var archetype: Resource
## Usado apenas quando nao existe um archetype; facilita testes rapidos.
@export var graph: EnemyEventGraph
@export var max_health := 100.0
@export var move_speed := 3.0
@export var vision_range := 12.0
@export var gravity := 18.0

var health := 0.0
var target: Node3D
var _runner: EnemyEventRunner

func _ready() -> void:
	add_to_group("enemy")
	_apply_archetype()
	health = max_health
	_runner = EnemyEventRunner.new()
	_runner.graph = graph
	add_child(_runner)
	# O filho termina o seu _ready antes de receber o primeiro evento.
	call_deferred("emit_event", "spawned")

func _apply_archetype() -> void:
	if archetype == null:
		return
	max_health = float(archetype.get("max_health"))
	move_speed = float(archetype.get("move_speed"))
	vision_range = float(archetype.get("vision_range"))
	gravity = float(archetype.get("gravity"))
	graph = archetype.get("event_graph") as EnemyEventGraph
	var mesh := _find_mesh(self)
	if mesh != null:
		var material := StandardMaterial3D.new()
		var tint_value := archetype.get("tint")
		if tint_value is Color:
			material.albedo_color = tint_value
		mesh.material_override = material

func _find_mesh(node: Node) -> MeshInstance3D:
	for child in node.get_children():
		if child is MeshInstance3D:
			return child
		var found := _find_mesh(child)
		if found != null:
			return found
	return null

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	move_and_slide()
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group("player") as Node3D
	if target != null and global_position.distance_to(target.global_position) <= vision_range:
		emit_event("target_seen", {"target": target})

func emit_event(event_name: String, payload := {}) -> void:
	enemy_event.emit(event_name, payload)
	if _runner != null:
		_runner.dispatch(event_name, payload)

func take_damage(amount: float) -> void:
	if health <= 0.0:
		return
	health -= amount
	emit_event("damaged", {"amount": amount, "health": health})
	if health <= 0.0:
		emit_event("died")
		died.emit()
		queue_free()

func move_towards_target(speed_multiplier := 1.0) -> void:
	if target == null or not is_instance_valid(target):
		return
	var offset := target.global_position - global_position
	offset.y = 0.0
	if offset.length_squared() > 0.04:
		velocity.x = offset.normalized().x * move_speed * speed_multiplier
		velocity.z = offset.normalized().z * move_speed * speed_multiplier

func stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
