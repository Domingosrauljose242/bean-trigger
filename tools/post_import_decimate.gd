@tool
extends EditorScenePostImport
# Reduz a malha do corpo do player para ~TARGET_TRIS triangulos ao importar o base.fbx.
# Mantem os vertices e os pesos do esqueleto (so reduz os indices), por isso as animacoes nao mudam.
# Para desfazer: por import_script/path="" no base.fbx.import e reimportar.
const TARGET_TRIS := 8000

func _log(s: String) -> void:
	var path := "res://.preview/decimate_log.txt"
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(s)

func _post_import(scene: Node) -> Object:
	_walk(scene)
	return scene

func _walk(n: Node) -> void:
	if n is MeshInstance3D and n.mesh is ArrayMesh:
		var nm := _decimate(n.mesh as ArrayMesh)
		if nm != null:
			n.mesh = nm
	for c in n.get_children():
		_walk(c)

func _decimate(m: ArrayMesh) -> ArrayMesh:
	# so uma superficie de triangulos grande (o corpo); malhas pequenas ficam como estao
	if m.get_surface_count() != 1 or m.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return null
	var arrays := m.surface_get_arrays(0)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if idx.size() / 3 <= TARGET_TRIS:
		return null
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	var reduced: PackedInt32Array = st.generate_lod(1.0, TARGET_TRIS * 3)
	if reduced.size() < 3:
		return null
	arrays[Mesh.ARRAY_INDEX] = reduced
	var out := ArrayMesh.new()
	var flags := m.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	out.surface_set_material(0, m.surface_get_material(0))
	out.surface_set_name(0, m.surface_get_name(0))
	out.resource_name = m.resource_name
	_log("decimate " + str(idx.size() / 3) + " -> " + str(reduced.size() / 3) + " triangulos")
	return out
