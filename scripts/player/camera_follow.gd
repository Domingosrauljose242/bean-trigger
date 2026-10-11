extends Node3D

@export var target: Node3D
@export var offset: Vector3 = Vector3(0, 2, 10)
@export var follow_speed: float = 5.0

func _process(delta: float) -> void:
	if target:
		var target_pos = Vector3(target.position.x, target.position.y, target.position.z) + offset
		position = position.lerp(target_pos, follow_speed * delta)
