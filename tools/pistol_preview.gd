extends SceneTree
# Render de teste no nivel real: so a camara de teste e aproximada (em runtime), nada e gravado nos ficheiros do jogo.
func _initialize() -> void:
	var lvl = load("res://scenes/levels/level01.tscn").instantiate()
	root.add_child(lvl)
	await create_timer(4.0).timeout
	var rig = get_first_node_in_group("camera_rig")
	var p = get_first_node_in_group("player")
	if rig == null or p == null:
		print("SEM rig/player")
		quit()
		return
	var fv := 18.0
	if OS.get_environment("CAMFOV") != "":
		fv = float(OS.get_environment("CAMFOV"))
	var dist := 3.2
	if OS.get_environment("CAMDIST") != "":
		dist = float(OS.get_environment("CAMDIST"))
	for c in rig.get_children():
		if c is Camera3D:
			(c as Camera3D).fov = fv
	rig.camera_distance = dist
	rig.camera_height = (float(OS.get_environment("CAMH")) if OS.get_environment("CAMH") != "" else 0.1)
	for i in 90:
		await process_frame
	await create_timer(0.5).timeout
	root.get_texture().get_image().save_png("res://.preview/game.png")
	print("PLAYER ", p.global_position)
	quit()

