extends SceneTree
# Teste (so leitura): quantos triangulos da a simplificacao para varios alvos.
func _initialize() -> void:
	var sc = load("res://models/player/character/base.fbx").instantiate()
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		print("MESH ", mi.name, " verts=", arr[Mesh.ARRAY_VERTEX].size(), " tris=", idx.size() / 3, " format=", mi.mesh.surface_get_format(0), " blend=", mi.mesh.get_blend_shape_count())
		var st := SurfaceTool.new()
		st.create_from_arrays(arr)
		for thr in [0.01, 0.05, 0.2, 1.0]:
			var out: PackedInt32Array = st.generate_lod(thr, 8000 * 3)
			print("  thr=", thr, " -> tris=", out.size() / 3)
	sc.free()
	quit()
