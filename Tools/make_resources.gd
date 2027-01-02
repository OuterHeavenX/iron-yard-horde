extends SceneTree
## Turns build/import/*.bin (written by export_creatures.py) into Godot resources:
##   assets/horde/<kind>_lod<n>.res  meshes whose bone indices / weights ride in CUSTOM0 / CUSTOM1
##   assets/horde/<kind>_anim.res    one small texture holding every frame of every animation
##   assets/horde/creatures.json     clips, sizes and hit-test tracks
## Run:  godot --headless --path Godot --script ../Tools/make_resources.gd

const SRC := "../build/import/"
const DST := "res://assets/horde/"


func _initialize() -> void:
	var root := ProjectSettings.globalize_path("res://")
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root + SRC + "creatures.json"))
	var out := {}
	for kind: String in index:
		var c: Dictionary = index[kind]
		var blob := FileAccess.get_file_as_bytes(root + SRC + kind + ".bin")
		var part := func(n: String) -> PackedByteArray:
			var p: Array = c.parts[n]
			return blob.slice(int(p[0]), int(p[0]) + int(p[1]))
		for i in 3:
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = _v3(part.call("pos%d" % i).to_float32_array())
			a[Mesh.ARRAY_NORMAL] = _v3(part.call("nrm%d" % i).to_float32_array())
			a[Mesh.ARRAY_TANGENT] = part.call("tan%d" % i).to_float32_array()
			a[Mesh.ARRAY_TEX_UV] = _v2(part.call("uv%d" % i).to_float32_array())
			a[Mesh.ARRAY_CUSTOM0] = part.call("bone%d" % i).to_float32_array()
			a[Mesh.ARRAY_CUSTOM1] = part.call("wgt%d" % i).to_float32_array()
			a[Mesh.ARRAY_INDEX] = part.call("idx%d" % i).to_int32_array()
			var m := ArrayMesh.new()
			var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
			ResourceSaver.save(m, "%s%s_lod%d.res" % [DST, kind, i], ResourceSaver.FLAG_COMPRESS)
		var img := Image.create_from_data(int(c.bones) * 3, int(c.frames), false, Image.FORMAT_RGBAH, part.call("anim"))
		ResourceSaver.save(ImageTexture.create_from_image(img), "%s%s_anim.res" % [DST, kind], ResourceSaver.FLAG_COMPRESS)
		out[kind] = {"clips": c.clips, "height": c.height, "head_radius": c.head_radius, "head_bone": c.head_bone, "neck": c.head_rest, "frames": c.frames, "bones": c.bones,
			"head": _round(part.call("head").to_float32_array()), "body": _round(part.call("body").to_float32_array())}
		if not (c.joints as Array).is_empty():
			out[kind]["joints"] = c.joints
			out[kind]["limbs"] = c.limbs
		print(kind, " ok")
	var f := FileAccess.open(DST + "creatures.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit()


func _round(a: PackedFloat32Array) -> Array:
	var o := []
	for x in a:
		o.append(snappedf(x, 0.001))
	return o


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
