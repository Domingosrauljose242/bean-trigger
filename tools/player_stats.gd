extends SceneTree
# Estatisticas do modelo do player (so leitura): triangulos, materiais, texturas, ossos.
func _initialize() -> void:
	var lvl = load("res://scenes/levels/level01.tscn").instantiate()
	root.add_child(lvl)
	await create_timer(2.0).timeout
	var p = get_first_node_in_group("player")
	var tris := 0
	var surfs := 0
	var mats := {}
	var texs := {}
	for n in p.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var mt := 0
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			var c: int = idx.size() / 3 if idx != null and idx.size() > 0 else arr[Mesh.ARRAY_VERTEX].size() / 3
			mt += c
			surfs += 1
			var m = mi.get_active_material(s)
			if m:
				mats[m.resource_path + str(m.get_instance_id())] = m
				if m is BaseMaterial3D:
					for t in [m.albedo_texture, m.normal_texture, m.metallic_texture, m.roughness_texture, m.emission_texture, m.ao_texture]:
						if t:
							texs[t.resource_path] = Vector2i(t.get_width(), t.get_height())
		tris += mt
		print("MESH ", mi.name, " tris=", mt, " surfaces=", mi.mesh.get_surface_count(), " skin=", mi.skin != null)
	print("TOTAL tris=", tris, " surfaces=", surfs, " materiais=", mats.size(), " texturas=", texs.size())
	for k in texs:
		print("TEX ", k.get_file(), " ", texs[k])
	var sk = p.find_children("*", "Skeleton3D", true, false)
	for s in sk:
		print("OSSOS ", s.get_bone_count())
	print("PLAYER_SCALE ", p.get_node("Model").scale if p.has_node("Model") else "?")
	quit()
