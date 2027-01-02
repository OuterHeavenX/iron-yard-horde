class_name Cars
extends Node3D
## Every vehicle in the city: about a hundred and fifty of them in a dozen draw calls. The near ones get the full model.

const KINDS := ["sedan", "burnt", "pickup", "van", "bus", "truck"]
const SIZE := {"sedan": Vector3(1.76, 1.42, 4.45), "burnt": Vector3(1.76, 1.40, 4.35), "pickup": Vector3(1.95, 1.75, 5.0), "van": Vector3(2.0, 2.25, 5.4), "bus": Vector3(2.55, 3.05, 11.5), "truck": Vector3(2.4, 2.9, 7.1)}
const NEAR := 34.0
const FAR := 210.0

class Car:
	var kind := 0
	var at := Transform3D.IDENTITY
	var tint := Color.WHITE
	var sun := Vector2.ONE
	var extra := 0            # 1 police, 2 ambulance, 3 taxi, 4 lamps on
	var hp := 260.0
	var burn := -1.0          # seconds left before it goes up; below zero: not burning
	var dead := false
	var phase := 0.0
	var was := []             # as it was parked, for the next run
	var gone := false         # somebody has sent it flying
	var under := -1           # its shadow on the street

var all: Array[Car] = []
var mats := {}
var _near: Array[MultiMeshInstance3D] = []
var _far: Array[MultiMeshInstance3D] = []
var _under: MultiMeshInstance3D
var _wait := 0
var _last := {}
var beacons: Array[Car] = []
var _lit := false
var _trims: Array = []            # [multimesh, cars]: light bars, lettering
var _glows: Array = []            # [multimesh, cars, transforms]


var world: World
var _shade: Array[Transform3D] = []


func setup(w: World) -> void:
	world = w
	var f := FileAccess.get_file_as_bytes("res://assets/world/cars.bin").to_float32_array()
	for i in f.size() / 13:
		var o := i * 13
		var c := Car.new()
		c.kind = int(f[o])
		c.at = Transform3D(Basis(Vector3.UP, f[o + 4]) * Basis(Vector3.RIGHT, f[o + 5]) * Basis(Vector3.BACK, f[o + 6]), Vector3(f[o + 1], f[o + 2], f[o + 3]))
		c.tint = Color(f[o + 7], f[o + 8], f[o + 9])
		c.extra = int(f[o + 10])
		c.sun = Vector2(f[o + 11], f[o + 12])
		c.dead = KINDS[c.kind] == "burnt"
		c.phase = fmod(i * 0.618, 1.0)
		all.append(c)
	for k: String in KINDS:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/car.gdshader")
		m.set_shader_parameter("page", float(w.data.layers["car_" + k]) if w.data.layers.has("car_" + k) else 31.0)
		m.set_shader_parameter("rusty", 1.0 if k == "burnt" else 0.0)
		mats[k] = m
		_near.append(_batch(load("res://assets/cars/%s_0.res" % k), m, 30))
		_far.append(_batch(load("res://assets/cars/%s_1.res" % k), m, 110))
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	var um := ShaderMaterial.new()
	um.shader = load("res://shaders/undercar.gdshader")
	um.render_priority = -1
	_under = _batch(q, um, 0)
	_under.multimesh.use_colors = false
	_under.multimesh.use_custom_data = false
	var flat: Array[Transform3D] = []
	for c in all:
		if c.at.origin.y < 0.6 + w.height(c.at.origin.x + 2.6, c.at.origin.z + 2.6) or KINDS[c.kind] == "bus":
			var s: Vector3 = SIZE[KINDS[c.kind]]
			c.under = flat.size()
			flat.append(Transform3D(c.at.basis.scaled_local(Vector3(s.x + 1.0, 1, s.z + 0.9)), c.at.origin + Vector3(0, 0.035, 0)))
	_shade = flat
	_under.multimesh.instance_count = flat.size()
	for i in flat.size():
		_under.multimesh.set_instance_transform(i, flat[i])


	_kits()
	repaint(w)


## Light bars, lettering and the taxi's roof sign. They ride along with their cars.
func _kits() -> void:
	var police: Array[Car] = []
	var medics: Array[Car] = []
	var taxis: Array[Car] = []
	for c in all:
		match c.extra:
			1: police.append(c)
			2: medics.append(c)
			3: taxis.append(c)
	var bar := ShaderMaterial.new()
	bar.shader = load("res://shaders/beacon.gdshader")
	var ink := ShaderMaterial.new()
	ink.shader = load("res://shaders/car.gdshader")
	ink.set_shader_parameter("page", 18.0)
	ink.set_shader_parameter("cut", 1.0)
	mats["ink"] = ink
	for set_: Array in [[police, 1.415, -0.22, 0.62, Vector3(0.885, 0.70, -0.55), 0.95, 0], [medics, 2.225, 0.45, 0.80, Vector3(1.012, 1.45, -1.20), 1.9, 1], [taxis, 1.40, -0.15, 0.24, Vector3(0.885, 0.70, -0.55), 0.6, 2]]:
		var cars: Array = set_[0]
		if cars.is_empty():
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var y: float = set_[1]
		var half: float = set_[3]
		if set_[6] == 2:
			_block(st, Vector3(0, y + 0.09, set_[2]), Vector3(0.34, 0.09, 0.09), Color(1.0, 0.72, 0.25, 0.0))
		else:
			_block(st, Vector3(0, y + 0.03, set_[2]), Vector3(half, 0.025, 0.13), Color(0.05, 0.05, 0.05, 0.5))
			_block(st, Vector3(-half * 0.52, y + 0.10, set_[2]), Vector3(half * 0.46, 0.055, 0.12), Color(1.0, 0.06, 0.03, 1.0))
			_block(st, Vector3(half * 0.52, y + 0.10, set_[2]), Vector3(half * 0.46, 0.055, 0.12), Color(0.05, 0.22, 1.0, 1.0) if set_[6] == 0 else Color(1.0, 0.06, 0.03, 1.0))
		_fixed(st.commit(), bar, cars)
		var t := SurfaceTool.new()
		t.begin(Mesh.PRIMITIVE_TRIANGLES)
		var at: Vector3 = set_[4]
		var w: float = set_[5]
		var u0 := float(set_[6]) * 0.25 + 0.004
		for s in [-1.0, 1.0]:
			var a := Vector3(at.x * s, at.y, at.z + w * s)
			var q := [a, a + Vector3(0, 0, -2.0 * w * s), a + Vector3(0, w * 0.42, -2.0 * w * s), a + Vector3(0, w * 0.42, 0)]
			var uv := [Vector2(u0, 0.997), Vector2(u0 + 0.242, 0.997), Vector2(u0 + 0.242, 0.949), Vector2(u0, 0.949)]
			for i in [0, 2, 1, 0, 3, 2]:
				t.set_normal(Vector3(s, 0, 0))
				t.set_tangent(Plane(Vector3(0, 0, -s), 1.0))
				t.set_uv(uv[i])
				t.add_vertex(q[i])
		_fixed(t.commit(), ink, cars)
		if set_[6] == 2:
			continue
		var glow := QuadMesh.new()
		var gm := ShaderMaterial.new()
		gm.shader = load("res://shaders/strobe.gdshader")
		var mi := _batch(glow, gm, cars.size() * 2)
		var where := []
		for i in cars.size() * 2:
			var c: Car = cars[i / 2]
			var s := -1.0 if i % 2 == 0 else 1.0
			where.append(Transform3D(Basis.IDENTITY, c.at * Vector3(s * half * 0.55, y + 0.14, set_[2])))
			mi.multimesh.set_instance_transform(i, where[i])
			mi.multimesh.set_instance_color(i, Color(1.0, 0.07, 0.04) if s < 0.0 or set_[6] == 1 else Color(0.06, 0.24, 1.0))
			mi.multimesh.set_instance_custom_data(i, Color(c.phase, 0.0 if s < 0.0 else 0.5, 0, 0))
		mi.multimesh.visible_instance_count = -1
		_glows.append([mi.multimesh, cars, where])
	beacons = police + medics


func _block(st: SurfaceTool, c: Vector3, h: Vector3, col: Color) -> void:
	for f: Array in [[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP], [Vector3.BACK, Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP], [Vector3.UP, Vector3.RIGHT, Vector3.BACK]]:
		var n: Vector3 = f[0]
		var a: Vector3 = f[1]
		var b: Vector3 = f[2]
		var o := c + n * h
		var p := [o - a * h - b * h, o + a * h - b * h, o + a * h + b * h, o - a * h + b * h]
		var order := [0, 1, 2, 0, 2, 3] if a.cross(b).dot(n) < 0.0 else [0, 2, 1, 0, 3, 2]
		for i: int in order:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(p[i])


func _fixed(mesh: Mesh, m: Material, cars: Array) -> void:
	var mi := _batch(mesh, m, cars.size())
	for i in cars.size():
		var c: Car = cars[i]
		mi.multimesh.set_instance_transform(i, c.at)
		mi.multimesh.set_instance_color(i, c.tint)
		mi.multimesh.set_instance_custom_data(i, Color(c.sun.x, c.sun.y, 0.0, c.phase))
	mi.multimesh.visible_instance_count = -1
	_trims.append([mi.multimesh, cars])


func repaint(w: World) -> void:
	for k: String in mats:
		mats[k].set_shader_parameter("albedo_arr", w.alb)
		mats[k].set_shader_parameter("nre_arr", w.nre)


func _batch(mesh: Mesh, m: Material, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	if n > 0:
		mm.use_colors = true
		mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0 if n > 0 else -1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-256, -10, -256), Vector3(512, 60, 512))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## One vehicle on its own, for whoever wants to throw it
func loose(kind: String) -> MultiMeshInstance3D:
	var mi := _batch(load("res://assets/cars/%s_0.res" % kind), mats[kind], 1)
	remove_child(mi)
	mi.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	mi.multimesh.set_instance_color(0, [Color(0.55, 0.10, 0.08), Color(0.10, 0.22, 0.42), Color(0.7, 0.68, 0.62), Color(0.75, 0.52, 0.10)][randi() % 4])
	mi.multimesh.set_instance_custom_data(0, Color(1, 1, 0, 0))
	mi.multimesh.visible_instance_count = 1
	return mi


## Which cars to draw, and how well. Every fourth frame is enough: the edges of the view have room to spare.
func tick(cam: Camera3D) -> void:
	_beacon(cam.global_position)
	_wait -= 1
	if _wait > 0:
		return
	_wait = 4
	draw(cam.global_position, -cam.global_basis.z, cam.fov * 1.25 + 30.0)


## The nearest police light sweeps over the street: one light, red and blue in turn
func _beacon(eye: Vector3) -> void:
	var best: Car = null
	var d := 58.0
	for c in beacons:
		var l := c.at.origin.distance_to(eye)
		if l < d and not c.dead:
			d = l
			best = c
	if best == null:
		if _lit:
			_lit = false
			RenderingServer.global_shader_parameter_set("beacon_col", Vector4.ZERO)
		return
	_lit = true
	var t := fmod(Time.get_ticks_msec() * 0.001 * 1.5 + best.phase, 1.0)
	var red := t < 0.5
	var k := pow(sin(fmod(t, 0.5) * TAU), 2.0) * 1.5 * (1.0 - smoothstep(40.0, 58.0, d))
	var tall := 2.6 if KINDS[best.kind] == "van" else 1.75
	var at := best.at * Vector3(-0.5 if red else 0.5, tall, 0.0)
	RenderingServer.global_shader_parameter_set("beacon", Vector4(at.x, at.y, at.z, 19.0))
	var c := Vector3(1.0, 0.05, 0.03) if red or best.extra == 2 else Vector3(0.05, 0.20, 1.0)
	RenderingServer.global_shader_parameter_set("beacon_col", Vector4(c.x * k, c.y * k, c.z * k, 0))


func draw(eye: Vector3, look: Vector3, wide: float) -> void:
	var lists := []
	for i in KINDS.size() * 2:
		lists.append([])
	var c0 := cos(deg_to_rad(minf(wide, 179.0) * 0.5 + 12.0))
	for i in all.size():
		var c := all[i]
		if c.gone:
			continue
		var d := c.at.origin + Vector3(0, 1, 0) - eye
		var l := d.length()
		if l > FAR or (l > 9.0 and d.dot(look) < c0 * l):
			continue
		lists[c.kind * 2 + (0 if l < NEAR + (8.0 if KINDS[c.kind] == "bus" else 0.0) else 1)].append(i)
	for j in lists.size():
		if _last.get(j) == lists[j]:
			continue
		_last[j] = lists[j]
		var mm: MultiMesh = (_near if j % 2 == 0 else _far)[j / 2].multimesh
		var n: int = mini(lists[j].size(), mm.instance_count)
		for i in n:
			var c := all[lists[j][i]]
			mm.set_instance_transform(i, c.at)
			mm.set_instance_color(i, c.tint)
			mm.set_instance_custom_data(i, Color(c.sun.x, c.sun.y, 0.0, 0.0))
		mm.visible_instance_count = n


## The car whose bodywork is at this point, if any
func at(p: Vector3) -> Car:
	for c in all:
		var o := c.at.origin
		if c.gone or absf(o.x - p.x) > 6.2 or absf(o.z - p.z) > 6.2 or absf(o.y - p.y) > 3.4:
			continue
		var q := c.at.affine_inverse() * p
		var s: Vector3 = SIZE[KINDS[c.kind]]
		if absf(q.x) < s.x * 0.5 + 0.25 and absf(q.z) < s.z * 0.5 + 0.25 and q.y > -0.1 and q.y < s.y + 0.3:
			return c
	return null


func around(p: Vector3, r: float) -> Array[Car]:
	var out: Array[Car] = []
	for c in all:
		if not c.dead and c.at.origin.distance_squared_to(p) < (r + 1.6) * (r + 1.6):
			out.append(c)
	return out


## Burnt out: black, no lamps, no blue light
func wreck(c: Car) -> void:
	if c.was.is_empty():
		c.was = [c.kind, c.tint, c.extra]
	c.dead = true
	c.burn = -1.0
	c.extra = 0
	if KINDS[c.kind] == "sedan":
		c.kind = KINDS.find("burnt")
		c.tint = Color(0.55, 0.5, 0.48)
	else:
		c.tint = Color(0.045, 0.040, 0.038)
	_last.clear()
	_trim(c, false)


## Off it goes: the car leaves its place in the street, and what stood in the way there with it. Returns it, to be thrown.
func knock(c: Car) -> MultiMeshInstance3D:
	if c.was.is_empty():
		c.was = [c.kind, c.tint, c.extra]
	var mi := loose(KINDS[c.kind])
	mi.multimesh.set_instance_color(0, c.tint)
	c.gone = true
	c.dead = true
	c.burn = -1.0
	_last.clear()
	_trim(c, false)
	world.open_box(c.at.origin)
	world.dark(c.at.origin, 3.6)
	if c.under >= 0:
		_under.multimesh.set_instance_transform(c.under, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -40, 0)))
	return mi


func restore() -> void:
	world.close_boxes()
	for c in all:
		if c.gone and c.under >= 0:
			_under.multimesh.set_instance_transform(c.under, _shade[c.under])
		c.gone = false
		c.hp = 1e9 if c.dead and c.was.is_empty() else float(Things.CAR_HP.get(KINDS[c.kind], 210.0))
		c.burn = -1.0
		if not c.was.is_empty():
			c.kind = c.was[0]
			c.tint = c.was[1]
			c.extra = c.was[2]
			c.dead = KINDS[c.kind] == "burnt"
			c.hp = float(Things.CAR_HP.get(KINDS[c.kind], 210.0)) if not c.dead else 1e9
			c.was = []
			_trim(c, true)
	_last.clear()


## Light bars and lettering go with the car
func _trim(c: Car, on: bool) -> void:
	for f: Array in _trims:
		var i: int = (f[1] as Array).find(c)
		if i >= 0:
			(f[0] as MultiMesh).set_instance_transform(i, c.at if on else c.at.scaled_local(Vector3.ONE * 0.001))
	for f: Array in _glows:
		var i: int = (f[1] as Array).find(c)
		if i >= 0:
			for s in 2:
				(f[0] as MultiMesh).set_instance_transform(i * 2 + s, (f[2] as Array)[i * 2 + s] if on else Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -40, 0)))


## What a bullet hitting something here sounds like
func sound_at(p: Vector3) -> String:
	var c := at(p)
	if c:
		return "metal" if randf() < 0.85 or p.y - c.at.origin.y < 0.8 else "window"
	return "concrete"
