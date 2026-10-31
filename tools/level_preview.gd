extends SceneTree
# Render de teste: Level 01 com a camara normal do jogo em varios pontos do percurso (nada e gravado no jogo).
func _initialize() -> void:
	var lvl = load("res://scenes/levels/level01.tscn").instantiate()
	root.add_child(lvl)
	current_scene = lvl
	await create_timer(3.0).timeout
	var p = get_first_node_in_group("player")
	var rig = get_first_node_in_group("camera_rig")
	var n := 0
	for x in [-2.0, 22.0, 40.0]:
		p.global_position = Vector3(x, 1.0, 0.0)
		p.velocity = Vector3.ZERO
		rig.snap()
		for i in 40:
			await process_frame
		root.get_texture().get_image().save_png("res://.preview/level01_%d.png" % n)
		n += 1
	print("BARN children=", lvl.get_node("BarnBackdrop").get_child_count())
	quit()

