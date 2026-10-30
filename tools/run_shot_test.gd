extends SceneTree
# Teste: dispara parado e a correr (a favor e contra a mira); mostra balas, orientacao e animacao.
var count := 0
var anim: AnimationPlayer = null
func _on_child(n: Node) -> void:
	if n.get_script() != null and str(n.get_script().resource_path).contains("bullet"):
		count += 1
func _find_anim(n: Node) -> void:
	if n is AnimationPlayer and n.get_script() != null and str(n.get_script().resource_path).contains("player_animator"):
		anim = n
	for c in n.get_children():
		_find_anim(c)
func _run(p, label: String, action: String) -> void:
	count = 0
	if action != "":
		Input.action_press(action)
	Input.action_press("shoot")
	var vx := 0.0
	var last_anim := ""
	for i in 45:
		await physics_frame
		vx = maxf(vx, absf(p.velocity.x))
		if anim != null:
			last_anim = anim.current_animation
	print(label, " balas=", count, " vel_max=", snappedf(vx, 0.1), " aim=", snapped(p.fire_aim_dir.x, 0.1), " facing_right=", p.facing_right, " anim=", last_anim)
	Input.action_release("shoot")
	if action != "":
		Input.action_release(action)
	for i in 40:
		await physics_frame
func _initialize() -> void:
	var lvl = load("res://scenes/levels/level01.tscn").instantiate()
	root.add_child(lvl)
	await create_timer(4.0).timeout
	var p = get_first_node_in_group("player")
	_find_anim(p)
	print("ANIM_NODE ", anim)
	p.get_parent().child_entered_tree.connect(_on_child)
	await _run(p, "PARADO      ", "")
	await _run(p, "CORRE DIREITA", "move_right")
	await _run(p, "CORRE ESQUERDA", "move_left")
	quit()
