extends SceneTree
## build/cars/*.bin (from build_cars.py) -> assets/cars/<name>_<lod>.res
## Run:  godot --headless --path Godot --script ../Tools/make_cars.gd

func _initialize() -> void:
	var src := ProjectSettings.globalize_path("res://") + "../build/cars/"
	DirAccess.make_dir_recursive_absolute("res://assets/cars")
	for f in DirAccess.get_files_at(src):
		if not f.ends_with(".bin"):
			continue
		var r := FileAccess.open(src + f, FileAccess.READ)
		for lod in 2:
			var n := r.get_32()
			var k := r.get_32()
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = _v3(r.get_buffer(n * 12).to_float32_array())
			a[Mesh.ARRAY_NORMAL] = _v3(r.get_buffer(n * 12).to_float32_array())
			a[Mesh.ARRAY_TANGENT] = r.get_buffer(n * 16).to_float32_array()
			var u := r.get_buffer(n * 8).to_float32_array()
			var uv := PackedVector2Array()
			for i in n:
				uv.append(Vector2(u[i * 2], u[i * 2 + 1]))
			a[Mesh.ARRAY_TEX_UV] = uv
			a[Mesh.ARRAY_INDEX] = r.get_buffer(k * 4).to_int32_array()
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if lod == 9 else 0)
			var p := "res://assets/cars/%s_%d.res" % [f.get_basename(), lod]
			ResourceSaver.save(m, p, ResourceSaver.FLAG_COMPRESS)
			print(p, " ", k / 3, " triangles, ", FileAccess.get_file_as_bytes(p).size() / 1024, " KB")
	quit()


func _v3(a: PackedFloat32Array) -> PackedVector3Array:
	var o := PackedVector3Array()
	o.resize(a.size() / 3)
	for i in o.size():
		o[i] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
	return o
