extends SceneTree
## build/import/base_*.bin (from build_base.py) -> assets/base/<building>_<level>.res: one mesh for each level of a building,
## with the solid part and the glowing part as two surfaces.
## Run:  godot --headless --path Godot --script ../Tools/make_base.gd

const SRC := "../build/import/"
const DST := "res://assets/base/"


func _initialize() -> void:
	var root := ProjectSettings.globalize_path("res://")
	if not FileAccess.file_exists(root + SRC + "base.json"):
		push_error("run build_base.py first")
		quit(1)
		return
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + SRC + "base.json"))
	for old in DirAccess.get_files_at(DST):
		if old.ends_with(".res"):
			DirAccess.remove_absolute(DST + old)
	var made := {}
	for n: String in index:
		var bits := n.rsplit("_", true, 1)
		if not made.has(bits[0]):
			made[bits[0]] = ArrayMesh.new()
		var c: Dictionary = index[n]
		var blob := FileAccess.get_file_as_bytes(root + SRC + "base_" + n + ".bin")
		var part := func(k: String) -> PackedByteArray:
			return blob.slice(int(c.parts[k][0]), int(c.parts[k][0]) + int(c.parts[k][1]))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _v3(part.call("pos").to_float32_array())
		a[Mesh.ARRAY_NORMAL] = _v3(part.call("nrm").to_float32_array())
		a[Mesh.ARRAY_TANGENT] = part.call("tan").to_float32_array()
		a[Mesh.ARRAY_TEX_UV] = _v2(part.call("uv").to_float32_array())
		a[Mesh.ARRAY_TEX_UV2] = _v2(part.call("uv2").to_float32_array())
		var cb: PackedByteArray = part.call("col")
		var col := PackedColorArray()
		col.resize(cb.size() / 4)
		for i in col.size():
			col[i] = Color8(cb[i * 4], cb[i * 4 + 1], cb[i * 4 + 2], cb[i * 4 + 3])
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_INDEX] = part.call("idx").to_int32_array()
		var m: ArrayMesh = made[bits[0]]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_name(m.get_surface_count() - 1, bits[1])
	var total := 0
	for key: String in made:
		ResourceSaver.save(made[key], DST + key + ".res", ResourceSaver.FLAG_COMPRESS)
		total += FileAccess.get_file_as_bytes(DST + key + ".res").size()
	print("%d base meshes, %.2f MB" % [made.size(), total / 1048576.0])
	quit()


func _v3(a: PackedFloat32Array) -> PackedVector3Array:
	var o := PackedVector3Array()
	o.resize(a.size() / 3)
	for i in o.size():
		o[i] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
	return o


func _v2(a: PackedFloat32Array) -> PackedVector2Array:
	var o := PackedVector2Array()
	o.resize(a.size() / 2)
	for i in o.size():
		o[i] = Vector2(a[i * 2], a[i * 2 + 1])
	return o
