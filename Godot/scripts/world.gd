class_name World
extends Node3D
## The 512 m map: chunk meshes, sky, light, collision, and the walking grid the horde uses.

const HALF := 256.0
const SUN := Vector3(-0.835, 0.335, -0.436)
const PAINTED: Array[String] = ["world", "facade", "floor", "ground", "litter", "plant", "grass", "skyline", "base", "small"]     # shaders that use the city's texture layers

var data: Dictionary
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var mats := {}
var alb: Texture2DArray
var nre: Texture2DArray
var tex_size := 0
var light_tex: Texture2D
var _kept: Array[Texture2D] = []
var sky_tex: Texture2D
var chunks: Array[MeshInstance3D] = []
var small: Array[MeshInstance3D] = []      # bins, crates, bags: not drawn from far away
var grass: Array[MultiMeshInstance3D] = []
var hgt: PackedByteArray        # 512 x 512 int16, centimetres
var reach: PackedByteArray      # 512 x 512, 1 where the horde can get to
var flows: PackedByteArray      # one 256 x 256 direction field for each anchor
var steps: PackedByteArray      # 512 x 512, one bit for each of the eight ways out of a cell
var soil: PackedByteArray
var puddles := PackedByteArray()    # how low the street lies, in squares of 2 m (Tools/bake_puddles.py)
var room: PackedByteArray           # how many half metres of clear ground there are around each 2 m square
var thunder: Callable
var lattice: PackedByteArray    # 129 x 129 int16 ground heights
var anchors: Array[Vector3] = []
var body: StaticBody3D
var shields: Array[ShaderMaterial] = []
var storm := 0.0
var storm_wait := 6.0
var weather: Weather
var cars: Cars
var air: Air
var _lens: MeshInstance3D         # soft shadows in every corner (ULTRA)


## Puts the map together. A coroutine: pass a function to hear how far along it is.
func build(collision := true, told := Callable()) -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/world.json"))
	var blob := FileAccess.get_file_as_bytes("res://assets/world/world.bin")
	if blob.size() < 2000000:
		blob = blob.slice(8).decompress(blob.decode_u32(0), FileAccess.COMPRESSION_ZSTD)
	var o := 0
	hgt = blob.slice(o, o + 512 * 512 * 2)
	o += 512 * 512 * 2
	reach = blob.slice(o, o + 512 * 512)
	o += 512 * 512
	var nf: int = data.anchors.size()
	flows = blob.slice(o, o + nf * 65536)
	o += nf * 65536
	lattice = blob.slice(o, o + 129 * 129 * 2)
	o += 129 * 129 * 2
	steps = blob.slice(o, o + 512 * 512)
	o += 512 * 512
	soil = blob.slice(o, o + 65536)
	puddles = FileAccess.get_file_as_bytes("res://assets/world/puddles.bin")
	o += 65536
	room = blob.slice(o)
	for a in data.anchors:
		anchors.append(Vector3(a[1], a[2], a[3]))
	await load_textures(Settings.level(), told)
	_materials()
	_light()
	await _chunks(told)
	_dress()
	cars = Cars.new()
	add_child(cars)
	cars.setup(self)
	apply_quality(Settings.level())
	air = Air.new()
	add_child(air)
	air.setup(self)
	weather = Weather.new()
	add_child(weather)
	weather.setup(self)
	weather.set_night(0)
	if collision:
		_collision()


## Unpack the city's texture layers at the size this device can hold: 1024, 768 or 512 pixels each.
## `told` is called after every layer, so a loading bar can move.
func load_textures(q: int, told := Callable()) -> void:
	# A phone's screen is too small to tell 768 from 1024, and that saves it 130 MB and a few seconds
	var size: int = [512, 768, 768 if Settings.is_phone() else 1024, 1024][q]
	if size == tex_size:
		return
	var f := FileAccess.open("res://assets/world/layers.bin", FileAccess.READ)
	var head: Dictionary = JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
	var n := int(head.layers)
	# One layer at a time, so a phone never holds more than one unpacked picture outside the graphics chip
	var arrays: Array[Texture2DArray] = [Texture2DArray.new(), Texture2DArray.new()]
	for i in n * 2:
		var im := Image.new()
		im.load_webp_from_buffer(f.get_buffer(int(head.sizes[i])))
		if im.get_format() != Image.FORMAT_RGBA8:
			im.convert(Image.FORMAT_RGBA8)
		var want := size if i < n else mini(512, int(size * 0.67))
		if im.get_width() > want:
			im.resize(want, want, Image.INTERPOLATE_BILINEAR if want * 2 == im.get_width() else Image.INTERPOLATE_CUBIC)
		im.generate_mipmaps()
		if i % n == 0:
			var same: Array[Image] = []
			same.resize(n)
			same.fill(im)
			arrays[i / n].create_from_images(same)
		else:
			arrays[i / n].update_layer(im, i % n)
		if told.is_valid():
			await told.call(float(i + 1) / (n * 2))
	alb = arrays[0]
	nre = arrays[1]
	tex_size = size
	for k: String in PAINTED + (["far", "mirror", "mirror_floor"] as Array[String]):
		if mats.has(k):
			mats[k].set_shader_parameter("albedo_arr", alb)
			mats[k].set_shader_parameter("nre_arr", nre)
	if cars:
		cars.repaint(self)


func _materials() -> void:
	var splat: Texture2D = load("res://assets/world/ground_splat.png")
	light_tex = load("res://assets/world/ground_light.png")
	RenderingServer.global_shader_parameter_set("light_grid", light_tex.get_rid())
	for k: String in ["lamp_map", "tall_map"]:
		_kept.append(load("res://assets/world/%s.png" % k))
		RenderingServer.global_shader_parameter_set(k, _kept[-1].get_rid())
	sky_tex = load("res://assets/world/sky_small.png")
	RenderingServer.global_shader_parameter_set("sky_small", sky_tex.get_rid())
	for n: String in PAINTED + (["wire"] as Array[String]):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % n)
		if n != "wire":
			m.set_shader_parameter("albedo_arr", alb)
			m.set_shader_parameter("nre_arr", nre)
		if n == "ground":
			m.set_shader_parameter("splat", splat)
		mats[n] = m
	mats["solid"] = mats["world"]
	mats["far"] = (mats["skyline"] as ShaderMaterial).duplicate()
	(mats["far"] as ShaderMaterial).set_shader_parameter("walls", 0.0)
	mats["decal"] = mats["litter"]
	mats["card"] = mats["plant"]
	(mats["litter"] as ShaderMaterial).render_priority = -1
	# What ULTRA draws over the street: see mirror.gdshader
	for n: String in ["mirror", "mirror_floor"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/mirror.gdshader")
		m.render_priority = -90
		m.set_shader_parameter("albedo_arr", alb)
		m.set_shader_parameter("nre_arr", nre)
		m.set_shader_parameter("splat", splat)
		m.set_shader_parameter("noise", load("res://assets/world/noise.png"))
		m.set_shader_parameter("paved", 1.0 if n == "mirror_floor" else 0.0)
		mats[n] = m
	_lens = MeshInstance3D.new()
	_lens.mesh = QuadMesh.new()
	_lens.extra_cull_margin = 16384.0
	_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := ShaderMaterial.new()
	l.shader = load("res://shaders/lens.gdshader")
	l.render_priority = -100
	l.set_shader_parameter("noise", load("res://assets/world/noise.png"))
	_lens.material_override = l
	add_child(_lens)
	_lens.hide()


func _light() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("panorama", load("res://assets/world/sky.jpg"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# My own shaders do their own ambient; this is for everything else
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.47, 0.66)
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.10
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -SUN)
	sun.light_color = Color(1.0, 0.71, 0.46)
	sun.light_energy = 2.8
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = false
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.6
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	apply_quality(Settings.level())      # before the first picture, so shaders are built once, for the right shadows


var _grades: Array[ImageTexture3D] = []

## Colour the finished picture the way a film lab would, one look for each night (Tools/make_grades.py).
func grade(night: int) -> void:
	if _grades.is_empty():
		var all := (load("res://assets/world/grades.png") as Texture2D).get_image()
		all.convert(Image.FORMAT_RGB8)
		for n in all.get_height() / 32:
			var layers: Array[Image] = []
			for i in 32:
				layers.append(all.get_region(Rect2i(i * 32, n * 32, 32, 32)))
			var t := ImageTexture3D.new()
			t.create(Image.FORMAT_RGB8, 32, 32, 32, false, layers)
			_grades.append(t)
	env.adjustment_enabled = true
	env.adjustment_color_correction = _grades[night % _grades.size()]


func _chunks(told := Callable()) -> void:
	for f: String in _names():
		var mi := MeshInstance3D.new()
		mi.name = f
		mi.mesh = load("res://assets/world/%s.res" % f)
		for i in mi.mesh.get_surface_count():
			var n: String = (mi.mesh as ArrayMesh).surface_get_name(i)
			mi.set_surface_override_material(i, mats["skyline" if f == "far" and n == "facade" else ("small" if n == "solid" and f.ends_with("d") else n)])
		if f == "far" or f.ends_with("g"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if f.ends_with("d"):
			small.append(mi)
		if f != "far":
			var a := int(f[1])
			var b := int(f[2])
			mi.position = Vector3(-HALF + a * 64 + 32, 0, -HALF + b * 64 + 32)
		add_child(mi)
		chunks.append(mi)
		if told.is_valid() and chunks.size() % 14 == 0:
			await told.call(1.0 + chunks.size() / 190.0)


func _names() -> Array:
	var out := ["far"]
	for a in 8:
		for b in 8:
			for k: String in ["", "d", "g"]:
				if ResourceLoader.exists("res://assets/world/c%d%d%s.res" % [a, b, k]):
					out.append("c%d%d%s" % [a, b, k])
	return out


func _collision() -> void:
	body = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var hm := HeightMapShape3D.new()
	hm.map_width = 129
	hm.map_depth = 129
	var hs := PackedFloat32Array()
	hs.resize(129 * 129)
	for i in hs.size():
		hs[i] = lattice.decode_s16(i * 2) * 0.01 * 0.25
	hm.map_data = hs
	var cs := CollisionShape3D.new()
	cs.shape = hm
	cs.scale = Vector3(4, 4, 4)
	body.add_child(cs)
	var shapes := {}
	for b in data.boxes:
		var key := "%.2f_%.2f_%.2f" % [b[3], b[4], b[5]]
		if not shapes.has(key):
			var s := BoxShape3D.new()
			s.size = Vector3(b[3], b[4], b[5]) * 2.0
			shapes[key] = s
		var id := body.create_shape_owner(body)
		body.shape_owner_add_shape(id, shapes[key])
		body.shape_owner_set_transform(id, Transform3D(Basis(Vector3.UP, b[6]), Vector3(b[0], b[1], b[2])))
		_owners.append(id)
		# What a truck can drive over, and the poles it knocks against
		var tall := float(b[4]) * 2.0
		var big := maxf(b[3], b[5]) * 2.0
		var slim := minf(b[3], b[5]) * 2.0
		if (tall < 1.45 and big < 3.9 and slim < 1.5 or big < 0.8) and maxf(absf(b[0]), absf(b[2])) > 27.0:
			var c := Vector2i(int(float(b[0]) + HALF) >> 3, int(float(b[2]) + HALF) >> 3)
			if not _soft.has(c):
				_soft[c] = []
			_soft[c].append(_owners.size() - 1)
	for r in data.ramps:
		var s := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for p in r:
			pts.append(Vector3(p[0], p[1], p[2]))
		s.points = pts
		var id := body.create_shape_owner(body)
		body.shape_owner_add_shape(id, s)
	for h in data.heaps:
		var s := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for k in 10:
			var a := TAU * k / 10.0
			pts.append(Vector3(cos(a) * h[3], -0.3, sin(a) * h[3]))
			pts.append(Vector3(cos(a) * h[3] * 0.5, h[4] * 0.75, sin(a) * h[3] * 0.5))
		pts.append(Vector3(0, h[4] * 0.95, 0))
		s.points = pts
		var id := body.create_shape_owner(body)
		body.shape_owner_add_shape(id, s)
		body.shape_owner_set_transform(id, Transform3D(Basis.IDENTITY, Vector3(h[0], h[1], h[2])))


var _owners := []                  # which collision shape belongs to which of data.boxes
var _opened := []                  # [shape, [square, height it had] ...]

## The box standing here (a parked car) is gone: nothing to bump into any more, and the walking grid lies flat.
func open_box(at: Vector3) -> void:
	for i in data.boxes.size():
		var b: Array = data.boxes[i]
		if absf(float(b[0]) - at.x) < 0.06 and absf(float(b[2]) - at.z) < 0.06 and i < _owners.size():
			var cells := []
			var r := Vector2(b[3], b[5]).length() + 1.0
			var cs := cos(b[6])
			var sn := sin(b[6])
			for z in range(int(at.z - r + HALF), int(at.z + r + HALF) + 1):
				for x in range(int(at.x - r + HALF), int(at.x + r + HALF) + 1):
					var dx := x + 0.5 - HALF - at.x
					var dz := z + 0.5 - HALF - at.z
					if absf(dx * cs - dz * sn) < float(b[3]) + 0.3 and absf(dx * sn + dz * cs) < float(b[5]) + 0.3:
						var o := (z * 512 + x) * 2
						var y := int(ground(x + 0.5 - HALF, z + 0.5 - HALF) * 100.0) + 2
						if hgt.decode_s16(o) > y and hgt.decode_s16(o) < y + 340:
							cells.append([o, hgt.decode_s16(o)])
							hgt.encode_s16(o, y)
			body.shape_owner_set_disabled(_owners[i], true)
			_opened.append([_owners[i], cells])
			return


var _soft := {}                    # 8 m squares -> which of data.boxes in them are light enough to drive through
var _smashed := {}
var _flat := PackedVector4Array()  # the last sixteen flattened, for the shader
var _flat_at := 0

## Drive through the light things around p that `inside` says are in the way. Returns where they stood, and how tall they were.
func plough(p: Vector3, inside: Callable) -> Array:
	var out := []
	var cx := int(p.x + HALF) >> 3
	var cz := int(p.z + HALF) >> 3
	for z in range(cz - 1, cz + 2):
		for x in range(cx - 1, cx + 2):
			for i: int in _soft.get(Vector2i(x, z), []):
				if _smashed.has(i):
					continue
				var b: Array = data.boxes[i]
				var at := Vector3(b[0], b[1], b[2])
				if not inside.call(at, maxf(b[3], b[5])):
					continue
				_smashed[i] = true
				open_box(at)
				if float(b[4]) < 0.75:
					var gone := Vector4(at.x, at.z, maxf(b[3], b[5]) + 0.12, at.y - float(b[4]))
					if _flat.size() < 16:
						_flat.append(gone)
					else:
						_flat[_flat_at] = gone
						_flat_at = (_flat_at + 1) % 16
					var all := _flat.duplicate()
					all.resize(16)
					mats["small"].set_shader_parameter("smash", all)
				out.append([at, float(b[4]) * 2.0])
	return out


func close_boxes() -> void:
	for i in _darkened:
		var o := i * 8
		_auras.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(_aura_at[o + 6], _aura_at[o + 7], 1)), Vector3(_aura_at[o], _aura_at[o + 1], _aura_at[o + 2])))
	_darkened.clear()
	_smashed.clear()
	_flat.clear()
	_flat_at = 0
	if mats.has("small"):
		var none := PackedVector4Array()
		none.resize(16)
		mats["small"].set_shader_parameter("smash", none)
	for q: Array in _opened:
		body.shape_owner_set_disabled(q[0], false)
		for c: Array in q[1]:
			hgt.encode_s16(c[0], c[1])
	_opened.clear()


func height(x: float, z: float) -> float:
	var i := clampi(int(x + HALF), 0, 511)
	var j := clampi(int(z + HALF), 0, 511)
	return hgt.decode_s16((j * 512 + i) * 2) * 0.01


## The bare ground, without anything that stands on it
func ground(x: float, z: float) -> float:
	var u := clampf((x + HALF) / 4.0, 0.0, 127.99)
	var v := clampf((z + HALF) / 4.0, 0.0, 127.99)
	var o := (int(v) * 129 + int(u)) * 2
	var a := lerpf(lattice.decode_s16(o), lattice.decode_s16(o + 2), u - int(u))
	var b := lerpf(lattice.decode_s16(o + 258), lattice.decode_s16(o + 260), u - int(u))
	return lerpf(a, b, v - int(v)) * 0.01


## What the ground here is made of: 0 hard, 1 earth, 2 wet alien growth
func soil_at(x: float, z: float) -> int:
	var i := clampi(int((x + HALF) * 0.5), 0, 255) + 256 * clampi(int((z + HALF) * 0.5), 0, 255)
	return soil[i] if i < soil.size() else 0


## Is there a puddle here tonight?
func wet_at(x: float, z: float) -> bool:
	if puddles.is_empty():
		return false
	var i := clampi(int((x + HALF) * 0.5), 0, 255) + 256 * clampi(int((z + HALF) * 0.5), 0, 255)
	return puddles[i] > int((0.73 - 0.125 * float(Weather.NIGHTS[weather.now].wet)) * 255.0)


func can_stand(x: float, z: float) -> bool:
	var i := int(x + HALF)
	var j := int(z + HALF)
	return i >= 0 and j >= 0 and i < 512 and j < 512 and reach[j * 512 + i] != 0


## Flames, lamp glow and the four gate shields
func _dress() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 2.2)
	quad.center_offset = Vector3(0, 0.95, 0)
	var fires := MultiMesh.new()
	fires.transform_format = MultiMesh.TRANSFORM_3D
	fires.use_custom_data = true
	fires.mesh = quad
	fires.instance_count = data.fires.size()
	for i in fires.instance_count:
		var f: Array = data.fires[i]
		fires.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * f[3]), Vector3(f[0], f[1], f[2])))
		fires.set_instance_custom_data(i, Color(fmod(i * 0.37, 1.0), 0, 0, 0))
	_crowd(fires, "flame").set_shader_parameter("strip", load("res://assets/fx/fire.png"))
	var hq := QuadMesh.new()
	hq.size = Vector2(3.2, 3.2)
	var halos := MultiMesh.new()
	halos.transform_format = MultiMesh.TRANSFORM_3D
	halos.use_colors = true
	halos.mesh = hq
	halos.instance_count = data.lamps.size() + data.glows.size()
	var n := 0
	for l in data.lamps:
		halos.set_instance_transform(n, Transform3D(Basis.IDENTITY, Vector3(l[0], l[1], l[2])))
		halos.set_instance_color(n, Color(l[3], l[4], l[5]) * 0.75)
		n += 1
	for l in data.glows:
		halos.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * 1.3), Vector3(l[0], l[1], l[2])))
		halos.set_instance_color(n, Color(l[3], l[4], l[5]) * 0.6)
		n += 1
	_crowd(halos, "halo")
	_signs()
	_steam()
	_cones()
	_grass()
	for g in data.gates:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/shield.gdshader")
		shields.append(m)
		var q := QuadMesh.new()
		q.size = Vector2(10.0, 5.4)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.position = Vector3(g[0], 2.7, g[2])
		mi.rotation.y = 0.0 if absf(g[2]) > absf(g[0]) else PI / 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## The light that hangs in the air round every neon sign
func _signs() -> void:
	var f := FileAccess.get_file_as_bytes("res://assets/world/signs.bin").to_float32_array()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = f.size() / 8
	for i in mm.instance_count:
		var o := i * 8
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(f[o + 6], f[o + 7], 1)), Vector3(f[o], f[o + 1], f[o + 2])))
		mm.set_instance_color(i, Color(f[o + 3], f[o + 4], f[o + 5]))
	_crowd(mm, "aura")
	_auras = mm
	_aura_at = f


var _auras: MultiMesh
var _aura_at := PackedFloat32Array()
var _darkened: Array[int] = []

## Lamps around `at` go out: the car they belonged to is gone.
func dark(at: Vector3, r: float) -> void:
	for i in _auras.instance_count:
		var o := i * 8
		if absf(_aura_at[o] - at.x) < r and absf(_aura_at[o + 2] - at.z) < r and _aura_at[o + 1] < at.y + 1.8:
			_auras.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -40, 0)))
			_darkened.append(i)


## Warm air rising from the drains, and smoke over the fires
func _steam() -> void:
	var f := FileAccess.get_file_as_bytes("res://assets/world/steam.bin").to_float32_array()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = f.size() / 5
	for i in mm.instance_count:
		var o := i * 5
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * f[o + 3]), Vector3(f[o], f[o + 1], f[o + 2])))
		mm.set_instance_custom_data(i, Color(fmod(i * 0.618, 1.0), f[o + 4], 0, 0))
	_crowd(mm, "steam")


## The beam under every street lamp that still works
func _cones() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = QuadMesh.new()
	var on := []
	for l in data.lamps:
		if l[1] - height(l[0], l[2]) < 7.0:
			on.append(l)
	mm.instance_count = on.size()
	for i in on.size():
		var l: Array = on[i]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(l[0], l[1], l[2])))
		mm.set_instance_color(i, Color(l[3], l[4], l[5]))
	_crowd(mm, "lampcone")


## Grass, weeds and reeds, one batch for each 64 m block so that far ones cost nothing
func _grass() -> void:
	var f := FileAccess.get_file_as_bytes("res://assets/world/grass.bin").to_float32_array()
	var plots := {}
	for i in f.size() / 6:
		var k := Vector2i(int((f[i * 6] + HALF) / 32.0), int((f[i * 6 + 2] + HALF) / 32.0))
		if not plots.has(k):
			plots[k] = []
		plots[k].append(i)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in 2:
		var x := Vector3(0.5, 0, 0) if q == 0 else Vector3(0.05, 0, 0.5)
		for v in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			st.set_uv(Vector2(v[0] * 0.5 + 0.5, 1.0 - v[1]))
			st.add_vertex(x * v[0] + Vector3(0, v[1], 0))
	var blade := st.commit()
	var splat := (load("res://assets/world/ground_splat.png") as Texture2D).get_image()
	if splat.is_compressed():
		splat.decompress()
	var g := splat.get_width() / 512.0
	for k: Vector2i in plots:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = blade
		mm.instance_count = plots[k].size()
		var at := Vector3(k.x * 32 - HALF + 16, 0, k.y * 32 - HALF + 16)
		for n in mm.instance_count:
			var o: int = plots[k][n] * 6
			var s := f[o + 4]
			var kind := f[o + 5]
			var wide := s * (0.7 if kind > 7.5 else 1.25)
			mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, f[o + 3]).scaled(Vector3(wide, s * (1.5 if kind > 7.5 else 1.0), wide)), Vector3(f[o], f[o + 1], f[o + 2]) - at))
			mm.set_instance_custom_data(n, Color((kind + 0.5) / 16.0, fmod(n * 0.618, 1.0), splat.get_pixel(clampi(int((f[o] + HALF) * g), 0, splat.get_width() - 1), clampi(int((f[o + 2] + HALF) * g), 0, splat.get_height() - 1)).a, 0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = at
		mi.material_override = mats["grass"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 66.0
		add_child(mi)
		grass.append(mi)


func _crowd(mm: MultiMesh, shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-HALF, -10, -HALF), Vector3(HALF * 2, 60, HALF * 2))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return m


var _light_img: Image

## Baked lamp and fire light at a point on the map.
func lamp_at(p: Vector3) -> Color:
	if _light_img == null:
		_light_img = light_tex.get_image()
		if _light_img.is_compressed():
			_light_img.decompress()
	var s := _light_img.get_width()
	var c := _light_img.get_pixel(clampi(int((p.x + HALF) / 512.0 * s), 0, s - 1), clampi(int((p.z + HALF) / 512.0 * s), 0, s - 1))
	return Color(c.r * c.r * 6.8, c.g * c.g * 6.8, c.b * c.b * 6.8, c.a)


var _cell_img: Image

## Which way the strongest lamp is from here (xyz), and how much of the light here is its alone (w).
func lamp_key(p: Vector3) -> Vector4:
	if _cell_img == null:
		_cell_img = (load("res://assets/world/lamp_cells.png") as Texture2D).get_image()
	var i := clampi(int((p.x + HALF) * 0.25), 0, 127)
	var j := clampi(int((p.z + HALF) * 0.25), 0, 127)
	var c := _cell_img.get_pixel(i, j)
	if c.a < 0.04:
		return Vector4(-0.30, 0.90, 0.30, 0.0)
	var at := Vector3(i * 4.0 + 2.0 - HALF + (c.r - 0.5) * 64.0, c.b * 16.0, j * 4.0 + 2.0 - HALF + (c.g - 0.5) * 64.0)
	var d := at - p
	d.y = maxf(d.y, 1.2)
	d = (d.normalized() + Vector3(0, 0.35, 0)).normalized()
	return Vector4(d.x, d.y, d.z, c.a)


func apply_quality(q: int) -> void:
	# Low has no real-time shadows at all: the baked ones reach right up to your feet
	sun.shadow_enabled = q > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q == 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [1.0, 42.0, 80.0, 90.0][q]
	RenderingServer.directional_shadow_atlas_set_size([256, 1536, 2560, 3584][q], true)
	RenderingServer.global_shader_parameter_set("shadow_reach", [0.0, 42.0, 80.0, 90.0][q])
	env.glow_enabled = q >= 2
	(mats["facade"] as ShaderMaterial).set_shader_parameter("rooms", 0.0 if q == 0 else 1.0)
	for k: String in ["ground", "floor"]:
		(mats[k] as ShaderMaterial).set_shader_parameter("mirrors", 0.0 if q == 0 else 1.0)
	for m: ShaderMaterial in (cars.mats.values() if cars else []):
		m.set_shader_parameter("mirrors", 0.0 if q == 0 else 1.0)
	(mats["grass"] as ShaderMaterial).set_shader_parameter("reach", [24.0, 42.0, 62.0, 78.0][q])
	for g in grass:
		g.visibility_range_end = [44.0, 62.0, 84.0, 100.0][q]
	for m in small:              # from the middle of a 64 m block, so nothing nearer than about 85 m ever goes missing
		m.visibility_range_end = [105.0, 130.0, 175.0, 210.0][q]
	mats["ground"].next_pass = mats["mirror"] if q == 3 else null
	mats["floor"].next_pass = mats["mirror_floor"] if q == 3 else null
	_lens.visible = q == 3
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	if air:
		air.size_up()
	if weather:
		weather.apply_quality()


## Lightning in the clouds
func flash(k: float) -> void:
	storm = maxf(storm, k)


func tick(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		cars.tick(cam)
	storm_wait -= dt
	if storm_wait <= 0.0:
		storm_wait = randf_range(weather.gap.x, weather.gap.y)
		storm = randf_range(0.4, 1.0)
		if thunder.is_valid():
			thunder.call(storm)
	if storm > 0.0:
		storm = maxf(0.0, storm - dt * 1.4)
		RenderingServer.global_shader_parameter_set("storm", storm * (0.6 + 0.4 * sin(storm * 60.0)))
