extends SceneTree
# Render de teste: lanca uma granada e guarda uma folha com 8 frames do gesto (nada e gravado no jogo).
# Env: THROWDIR=left|right, CAMFOV, CAMDIST, CAMH, EVERY (frames entre capturas)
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
	if OS.get_environment("THROWDIR") == "left":
		Input.action_press("move_left")
		for i in 3:
			await physics_frame
		Input.action_release("move_left")
	for i in 90:
		await physics_frame
	var every := int(OS.get_environment("EVERY")) if OS.get_environment("EVERY") != "" else 3
	p.request_throw()
	var frames: Array[Image] = []
	for i in 8:
		for k in every:
			await physics_frame
		await process_frame
		frames.append(root.get_texture().get_image())
	var w := frames[0].get_width()
	var h := frames[0].get_height()
	var cw := int(w * 0.5)
	var ch := int(h * 0.7)
	var x0 := int(w * 0.25)
	var y0 := int(h * 0.15)
	var sheet := Image.create(cw * 4, ch * 2, false, frames[0].get_format())
	for i in 8:
		sheet.blit_rect(frames[i], Rect2i(x0, y0, cw, ch), Vector2i((i % 4) * cw, (i / 4) * ch))
	sheet.save_png("res://.preview/grenade_sheet.png")
	print("ANIM ", p.get_node("Model/base/AnimationPlayer").current_animation, " SIZE ", w, "x", h)
	quit()
