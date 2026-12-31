extends SceneTree
## build/import/*.bin (from export_world.py) -> assets/world/*.res chunk meshes.
## Run:  godot --headless --path Godot --script ../Tools/make_world.gd

const SRC := "../build/import/"
const DST := "res://assets/world/"


func _initialize() -> void:
	var root := ProjectSettings.globalize_path("res://")
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + SRC + "world.json"))
	for old in DirAccess.get_files_at(DST):
		if old.ends_with(".res"):
			DirAccess.remove_absolute(DST + old)
	# Three files per chunk: the big things (walls included), d: the small ones, g: what lies on the ground and casts no
	# shadow. Their surfaces are named by what they are.
	var chunks := {}
	for n: String in index:
		var bits := n.split("_")
		var key := bits[0]
		if not chunks.has(key):
			chunks[key] = ArrayMesh.new()
		var c: Dictionary = index[n]
		var blob := FileAccess.get_file_as_bytes(root + SRC + n + ".bin")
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
		var m: ArrayMesh = chunks[key]
		var flags := 0
		if c.parts.has("fac"):                 # walls with windows: bay, storey, style, seed
			a[Mesh.ARRAY_CUSTOM0] = part.call("fac").to_float32_array()
			flags = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
		m.surface_set_name(m.get_surface_count() - 1, bits[1] if bits.size() > 1 else "far")
	var total := 0
	for key: String in chunks:
		var p := DST + key + ".res"
		ResourceSaver.save(chunks[key], p, ResourceSaver.FLAG_COMPRESS)
		total += FileAccess.get_file_as_bytes(p).size()
	print("%d chunk files, %.1f MB" % [chunks.size(), total / 1048576.0])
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
