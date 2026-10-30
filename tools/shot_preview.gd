extends SceneTree
# Render de teste: dispara um tiro na horizontal e guarda a imagem (nada e gravado no jogo).
func _initialize() -> void:
	var lvl = load("res://scenes/levels/level01.tscn").instantiate()
	root.add_child(lvl)
	await create_timer(4.0).timeout
	var rig = get_first_node_in_group("camera_rig")
	var p = get_first_node_in_group("player")
	var fv := float(OS.get_environment("CAMFOV")) if OS.get_environment("CAMFOV") != "" else 14.0
	for c in rig.get_children():
		if c is Camera3D:
			(c as Camera3D).fov = fv
	rig.camera_distance = float(OS.get_environment("CAMDIST")) if OS.get_environment("CAMDIST") != "" else 3.2
	rig.camera_height = float(OS.get_environment("CAMH")) if OS.get_environment("CAMH") != "" else -0.4
	var dir := Vector3(-1, 0, 0) if OS.get_environment("SHOTDIR") == "left" else Vector3(1, 0, 0)
	for i in 60:
		await process_frame
	p.set_fire_aim(dir)
	p._fire_current_weapon()
	for i in 3:
		await process_frame
	print("MUZZLE ", p.muzzle.global_position, " PLAYER ", p.global_position)
	for a in p.get_node("DualPistols")._pistols:
		print("PISTOL ", a.name, " ", a.global_position)
	for t in p.get_node("DualPistols")._tips:
		print("TIP ", t.global_position)
	for b in p.get_parent().get_children():
		if b is Node3D and b.get_script() != null and str(b.get_script().resource_path).contains("bullet"):
			print("BULLET ", b.global_position)
	await process_frame
	root.get_texture().get_image().save_png("res://.preview/shot_%s.png" % ("left" if dir.x < 0 else "right"))
	quit()

