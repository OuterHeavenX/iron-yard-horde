class_name Debris
extends MultiMeshInstance3D
## What an explosion leaves behind: doors, a bonnet, wheels, torn sheet metal, lumps of concrete. They fly, bounce once or
## twice, lie there for a while and sink away. All of it is one draw call, and each piece is written once, when it is thrown:
## where it is at any moment is worked out in shaders/debris.gdshader.

enum {DOOR, BONNET, WHEEL, BUMPER, SCRAP, LUMP}
const MANY := 70
const G := 14.0

var world: World
var game: Node
var _mat: ShaderMaterial
var _next := 0
var _born := PackedFloat64Array()
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func setup(g: Node) -> void:
	game = g
	world = g.world
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _shapes()
	mm.instance_count = MANY
	_born.resize(MANY)
	multimesh = mm
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/debris.gdshader")
	material_override = _mat
	custom_aabb = AABB(Vector3(-256, -20, -256), Vector3(512, 90, 512))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clear()


func clear() -> void:
	for i in MANY:
		_born[i] = -100.0
		multimesh.set_instance_custom_data(i, Color(0, 0.0001, 0, 0))
	hide()


func _process(dt: float) -> void:
	_clock += dt
	if visible:
		_mat.set_shader_parameter("now", Vector2(float(int(_clock) % 1024), _clock - floorf(_clock)))
		var any := false
		for i in MANY:
			if _clock - _born[i] < 30.0:
				any = true
				break
		if not any:
			clear()


## One piece. hot: how much it still glows
func throw(kind: int, at: Vector3, v: Vector3, tint: Color, size := 1.0, hot := 0.0, life := 22.0) -> float:
	# Not through the next wall
	var flat := Vector3(v.x, 0, v.z)
	var t1 := (v.y + sqrt(maxf(0.0, v.y * v.y + 2.0 * G * maxf(0.0, at.y - world.ground(at.x, at.z))))) / G
	var reach := flat.length() * t1 * 1.35
	if reach > 0.5:
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.8, 0), at + Vector3(0, 0.8, 0) + flat.normalized() * reach, 1))
		if hit:
			v *= Vector3(1, 0, 1) * maxf(0.1, (at.distance_to(hit.position) - 0.7) / reach) + Vector3(0, 1, 0)
	var land := at + Vector3(v.x, 0, v.z) * t1
	var y := world.height(land.x, land.z)
	if y > at.y + 2.5:
		y = world.ground(land.x, land.z)
	t1 = (v.y + sqrt(maxf(0.0, v.y * v.y + 2.0 * G * (at.y - y)))) / G
	var i := _next
	_next = (_next + 1) % MANY
	var axis := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized() * _rng.randf_range(4.0, 12.0)
	multimesh.set_instance_transform(i, Transform3D(Basis(v, axis, Vector3(y + 0.04, size, float(kind))), at))
	multimesh.set_instance_color(i, Color(tint, hot))
	multimesh.set_instance_custom_data(i, Color(float(int(_clock) % 1024), life * _rng.randf_range(0.8, 1.1), t1, _clock - floorf(_clock)))
	_born[i] = _clock
	show()
	return t1


## A car flies apart.
func car(at: Vector3, tint: Color, force := 1.0) -> void:
	var k := clampf(game.fx.amount, 0.5, 1.2)
	var paint := tint.lerp(Color(0.05, 0.045, 0.04), 0.45)
	var first := 9.0
	for q: Array in [[BONNET, 1], [DOOR, int(3 * k)], [WHEEL, int(2 * k) + 1], [BUMPER, 1], [SCRAP, int(8 * k)]]:
		for j in int(q[1]):
			var a := _rng.randf() * TAU
			var out := _rng.randf_range(2.5, 8.5) * force
			var t := throw(q[0], at + Vector3(cos(a), 0.9, sin(a)) * 0.9, Vector3(cos(a) * out, _rng.randf_range(6.0, 13.0) * sqrt(force), sin(a) * out), paint if q[0] != WHEEL else Color(0.36, 0.35, 0.34), _rng.randf_range(0.85, 1.1), 0.9 if q[0] == SCRAP else 0.35)
			first = minf(first, t)
	if first < 8.0:
		game.later(first, func(): game.sfx.play_at("metal", at, 1.0, 0.2, 0.9))
		game.later(first + 0.35, func(): game.sfx.play_at("metal", at, -3.0, 0.2, 1.25))


func rubble(at: Vector3, r: float) -> void:
	for j in int(r * 0.8 * clampf(game.fx.amount, 0.4, 1.2)):
		var a := _rng.randf() * TAU
		throw(LUMP if j % 4 else SCRAP, at + Vector3(0, 0.2, 0), Vector3(cos(a) * _rng.randf_range(1.5, 6.5), _rng.randf_range(4.0, 9.5), sin(a) * _rng.randf_range(1.5, 6.5)), Color(0.34, 0.32, 0.31), _rng.randf_range(0.6, 1.5), 0.3, 14.0)


# ---------------------------------------------------------------- the pieces, lying flat

func _shapes() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := FastNoiseLite.new()
	n.frequency = 0.9
	# Door: sheet metal with a hole for the window, bent
	_sheet(st, DOOR, 9, 8, func(u, v): return Vector3((u - 0.5) * 1.05, 0.10 * sin(u * 3.0) + 0.05 * n.get_noise_2d(u * 3.0, v * 3.0) + 0.05 * v * v, (v - 0.5) * 1.15), func(u, v): return not (v > 0.56 and v < 0.93 and u > 0.14 and u < 0.86), n)
	_sheet(st, BONNET, 8, 8, func(u, v): return Vector3((u - 0.5) * 1.35, 0.20 * absf(u - 0.5) + 0.20 * absf(v - 0.42) + 0.07 * n.get_noise_2d(u * 4.0 + 9.0, v * 4.0), (v - 0.5) * 1.15), func(_u, _v): return true, n)
	_sheet(st, SCRAP, 4, 4, func(u, v): return Vector3((u - 0.5) * 0.42 + 0.07 * n.get_noise_2d(v * 6.0, u * 5.0), 0.10 * n.get_noise_2d(u * 5.0 + 4.0, v * 5.0) + 0.10 * absf(u - 0.5), (v - 0.5) * 0.30 + 0.06 * n.get_noise_2d(u * 7.0, v * 3.0)), func(_u, _v): return true, n)
	# Wheel: a tyre round a bare rim
	for i in 14:
		for j in 7:
			var p := func(a: int, b: int) -> Vector3:
				var t := TAU * a / 14.0
				var s := TAU * b / 7.0
				var r := 0.245 + 0.085 * cos(s)
				return Vector3(cos(t) * r, 0.085 * sin(s) + 0.085, sin(t) * r)
			_quad(st, WHEEL, p.call(i, j), p.call(i + 1, j), p.call(i + 1, j + 1), p.call(i, j + 1), Color(0.13, 0.13, 0.14))
		var a0 := TAU * i / 14.0
		var a1 := TAU * (i + 1) / 14.0
		_tri(st, WHEEL, Vector3(0, 0.11, 0), Vector3(cos(a1) * 0.17, 0.085, sin(a1) * 0.17), Vector3(cos(a0) * 0.17, 0.085, sin(a0) * 0.17), Color.WHITE)
	# Bumper: a bent bar
	for i in 8:
		var p := func(k: int, y: float, z: float) -> Vector3: return Vector3(-0.75 + 1.5 * k / 8.0, y + 0.05 * sin(k * 0.9), z + 0.16 * pow(absf(k / 4.0 - 1.0), 2.0))
		for q: Array in [[0.02, 0.0, 0.02, 0.10], [0.02, 0.10, 0.16, 0.09], [0.16, 0.09, 0.16, 0.0], [0.16, 0.0, 0.02, 0.0]]:
			_quad(st, BUMPER, p.call(i, q[0], q[1]), p.call(i + 1, q[0], q[1]), p.call(i + 1, q[2], q[3]), p.call(i, q[2], q[3]), Color(0.8, 0.8, 0.8))
	# Lump of concrete: a dented ball with flat faces
	for i in 7:
		for j in 4:
			var p := func(a: int, b: int) -> Vector3:
				var t := TAU * (a % 7) / 7.0
				var s := PI * b / 4.0
				var d := Vector3(sin(s) * cos(t), cos(s) * 0.7, sin(s) * sin(t))
				return d * (0.15 + 0.07 * n.get_noise_3dv(d * 2.4)) + Vector3(0, 0.09, 0)
			_quad(st, LUMP, p.call(i, j), p.call(i, j + 1), p.call(i + 1, j + 1), p.call(i + 1, j), Color.WHITE)
	return st.commit()


func _tri(st: SurfaceTool, kind: int, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var nn := (c - a).cross(b - a)
	if nn.length_squared() < 1e-12:
		return
	nn = nn.normalized()
	for p: Vector3 in [a, b, c]:
		st.set_normal(nn)
		st.set_color(col)
		st.set_uv2(Vector2(kind, 0))
		st.add_vertex(p)


func _quad(st: SurfaceTool, kind: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, kind, a, b, c, col)
	_tri(st, kind, a, c, d, col)


## Painted sheet metal. The paint comes with the piece that is thrown; here only where it has burnt off
func _sheet(st: SurfaceTool, kind: int, w: int, h: int, at: Callable, there: Callable, n: FastNoiseLite) -> void:
	for i in w:
		for j in h:
			var u := (i + 0.5) / w
			var v := (j + 0.5) / h
			if not there.call(u, v):
				continue
			var c: Array[Vector2] = [Vector2(i, j), Vector2(i, j + 1), Vector2(i + 1, j + 1), Vector2(i, j), Vector2(i + 1, j + 1), Vector2(i + 1, j)]
			for k in 6:
				var q := Vector2(c[k].x / w, c[k].y / h)
				# Smooth, as sheet metal is: the normal from its neighbours, the burnt patches from noise
				var e := 0.02
				var nn: Vector3 = ((at.call(q.x, q.y + e) as Vector3) - (at.call(q.x, q.y - e) as Vector3)).cross((at.call(q.x + e, q.y) as Vector3) - (at.call(q.x - e, q.y) as Vector3)).normalized()
				st.set_normal(nn)
				st.set_color(Color.WHITE.lerp(Color(0.24, 0.17, 0.14), smoothstep(-0.12, 0.30, n.get_noise_2d(q.x * 2.6 + kind * 7.0, q.y * 2.6))))
				st.set_uv2(Vector2(kind, 0))
				st.add_vertex(at.call(q.x, q.y))
