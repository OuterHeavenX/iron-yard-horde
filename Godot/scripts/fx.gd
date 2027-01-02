class_name Fx
extends Node3D
## Particles, trails, stains and flashes. A few ring buffers, each a single draw call, and one
## that only shows after a nuke, so that a busy fight cannot eat its cloud.

const PARTS := 1300
const MARKS := 110
const HOLES := 60
const TRAILS := 56
const PUFFS := 190
const BOOMS := 14
const SHOCKS := 12

enum {GLOW, STREAK, SMOKE_A, SMOKE_B, BLOOD, MIST, FIRE_A, FIRE_B, RING, STAR_A, STAR_B, CHUNK, DUST, ARC, GOO, CASING}
enum {POOL_A, POOL_B, SCORCH, SLIME, SPRAY, BURNT, HOLE, CRACKS}      # stains

var clock := 0.0
var _p: MultiMesh
var _p_mat: ShaderMaterial
var _p_next := 0
var _d: MultiMesh
var _d_mat: ShaderMaterial
var _d_next := 0
var _h: MultiMesh
var _h_mat: ShaderMaterial
var _h_next := 0
var _t: MultiMesh
var _t_mat: ShaderMaterial
var _t_next := 0
var _c: MultiMesh
var _c_mat: ShaderMaterial
var _c_node: MultiMeshInstance3D
var _c_next := 0
var _c_left := 0.0
var _b: MultiMesh
var _b_mat: ShaderMaterial
var _b_next := 0
var _w: MultiMesh
var _w_mat: ShaderMaterial
var _w_node: MultiMeshInstance3D
var _w_next := 0
var _mats: Array[ShaderMaterial] = []
var _pools: Array[MultiMesh] = []
var _born: Array[PackedFloat64Array] = []      # when each thing in each pool was made
var _sweep := 0
var _flash := [{"k": 0.0, "fade": 1.0, "c": Color.BLACK}, {"k": 0.0, "fade": 1.0, "c": Color.BLACK}]
var _flash_i := 0
var _gun := 0.0
var _gun_c := Color.WHITE
var _rng := RandomNumberGenerator.new()
var world: World
var amount := 1.0


func setup(w: World) -> void:
	world = w
	var sheet: Texture2D = load("res://assets/fx/particles.png")
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_p = _pool(quad, PARTS, "particles", sheet)
	_p_mat = _last
	var flat := PlaneMesh.new()
	flat.size = Vector2(1, 1)
	_d = _pool(flat, MARKS, "decal", load("res://assets/fx/decals.png"))
	_d_mat = _last
	_h = _pool(flat, HOLES, "decal", load("res://assets/fx/decals.png"))
	_h_mat = _last
	_t = _pool(quad, TRAILS, "tracer", sheet)
	_t_mat = _last
	_c = _pool(quad, PUFFS, "particles", sheet)
	_c_mat = _last
	_c_mat.set_shader_parameter("lit", 0.0)
	_c_node = get_child(get_child_count() - 1)
	_c_node.hide()
	var ball := QuadMesh.new()
	ball.size = Vector2(1, 1)
	ball.subdivide_width = 11
	ball.subdivide_depth = 7
	_b = _pool(ball, BOOMS, "boom", null)
	_b_mat = _last
	_b_mat.set_shader_parameter("strip", load("res://assets/fx/boom.png"))
	_b_mat.render_priority = 3
	_w = _pool(quad, SHOCKS, "shock", null)
	_w_mat = _last
	_w_mat.set_shader_parameter("noise", load("res://assets/world/noise.png"))
	_w_mat.render_priority = 1
	_w_node = get_child(get_child_count() - 1)
	_p_mat.render_priority = 2
	_t_mat.render_priority = 2
	_c_mat.render_priority = 2
	apply_quality()


var _last: ShaderMaterial
func _pool(mesh: Mesh, n: int, shader: String, sheet: Texture2D) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_custom_data(i, GONE)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	if sheet:
		m.set_shader_parameter("sheet", sheet)
	_mats.append(m)
	_pools.append(mm)
	var born := PackedFloat64Array()
	born.resize(n)
	_born.append(born)
	m.render_priority = 1 if shader != "decal" else 0
	_last = m
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-600, -40, -600), Vector3(1200, 260, 1200))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm


## Forget everything in the air and on the ground.
func clear() -> void:
	_c_left = 0.0
	_c_node.hide()
	for mm in _pools:
		for i in mm.instance_count:
			mm.set_instance_custom_data(i, GONE)


const GONE := Color(0, 0.0001, 0, 0)

## The moment something is born, in two parts: shaders/born.gdshaderinc says why
func _stamp(mm: MultiMesh, i: int, birth: float, y: float, z: float) -> void:
	_born[_pools.find(mm)][i] = birth
	mm.set_instance_custom_data(i, Color(float(int(birth) % 1024), y, z, birth - floorf(birth)))


## Seconds go round after 1024. What is long over must be gone by then, or it would happen again.
func _tidy() -> void:
	for k in _pools.size():
		for i in _born[k].size():
			if _born[k][i] > 0.0 and clock - _born[k][i] > 120.0:
				_born[k][i] = 0.0
				_pools[k].set_instance_custom_data(i, GONE)


func apply_quality() -> void:
	var q := Settings.level()
	amount = [0.45, 0.75, 1.0, 1.25][q]
	# ULTRA knows how far away everything is: smoke melts into walls, and blasts bend the air
	_p_mat.shader = load("res://shaders/particles_soft.gdshader" if q == 3 else "res://shaders/particles.gdshader")
	_b_mat.shader = load("res://shaders/boom_soft.gdshader" if q == 3 else "res://shaders/boom.gdshader")
	_w_node.visible = q == 3


func _process(dt: float) -> void:
	clock += dt
	var now := Vector2(float(int(clock) % 1024), clock - floorf(clock))
	for m in _mats:
		m.set_shader_parameter("now", now)
	if int(clock) / 300 != _sweep:
		_sweep = int(clock) / 300
		_tidy()
	if _c_left > 0.0:
		_c_left -= dt
		_c_node.visible = _c_left > 0.0
	# Flashes die away
	for i in 2:
		var f: Dictionary = _flash[i]
		if f.k > 0.0:
			f.k = maxf(0.0, f.k - dt * f.fade)
			var c: Color = f.c * f.k
			RenderingServer.global_shader_parameter_set(["flash_a_col", "flash_b_col"][i], Vector4(c.r, c.g, c.b, 0.0))
	if _gun > 0.0:
		_gun = maxf(0.0, _gun - dt * 17.0)
		RenderingServer.global_shader_parameter_set("flash_gun", Vector4(_gun_c.r * _gun, _gun_c.g * _gun, _gun_c.b * _gun, 15.0))


## size: start, end metres. extra: gravity, spin, stretch. add: glowing instead of solid.
func part(tile: int, at: Vector3, vel: Vector3, size: Vector2, life: float, color: Color, add := false, extra := Vector3.ZERO, drag := 0.0, wait := 0.0) -> void:
	var i := _p_next
	_p_next = (_p_next + 1) % PARTS
	_p.set_instance_transform(i, Transform3D(Basis(vel, Vector3(size.x, size.y, drag), extra), at))
	_p.set_instance_color(i, color)
	_stamp(_p, i, clock + wait, life, tile + (16 if add else 0))


func _puff(tile: int, at: Vector3, vel: Vector3, size: Vector2, life: float, color: Color, add := false, extra := Vector3.ZERO, drag := 0.0) -> void:
	if _c_next >= PUFFS:
		return
	_c.set_instance_transform(_c_next, Transform3D(Basis(vel, Vector3(size.x, size.y, drag), extra), at))
	_c.set_instance_color(_c_next, color)
	_stamp(_c, _c_next, clock, life, tile + (16 if add else 0))
	_c_next += 1


func rnd(r: float) -> Vector3:
	return Vector3(_rng.randf_range(-r, r), _rng.randf_range(-r, r), _rng.randf_range(-r, r))


## A flash that lights whatever stands around it.
func light(at: Vector3, color: Color, energy: float, reach: float, seconds: float) -> void:
	var f: Dictionary = _flash[_flash_i]
	f.k = energy * 0.30
	f.fade = f.k / seconds
	f.c = color
	RenderingServer.global_shader_parameter_set(["flash_a", "flash_b"][_flash_i], Vector4(at.x, at.y, at.z, reach))
	_flash_i = 1 - _flash_i


func mark(at: Vector3, size: float, tile: int, color: Color, life := 26.0, wet := 0.0) -> void:
	var y := world.height(at.x, at.z)
	if absf(y - at.y) > 2.5:
		return
	# Lie along the slope
	var hx := world.height(at.x + 1.0, at.z) - world.height(at.x - 1.0, at.z)
	var hz := world.height(at.x, at.z + 1.0) - world.height(at.x, at.z - 1.0)
	if absf(hx) > 1.2 or absf(hz) > 1.2:
		hx = 0.0
		hz = 0.0
	var up := Vector3(-hx, 2.0, -hz).normalized()
	var fw := Vector3(cos(at.x * 7.0 + at.z), 0, sin(at.x * 7.0 + at.z))
	var rt := up.cross(fw).normalized()
	var i := _d_next
	_d_next = (_d_next + 1) % MARKS
	_d.set_instance_transform(i, Transform3D(Basis(rt * size, up, rt.cross(up) * size), Vector3(at.x, y + 0.03 + i * 0.0002, at.z)))
	_d.set_instance_color(i, color)
	_stamp(_d, i, clock, tile + (8 if wet > 0.5 else 0), life)


## A stain on whatever has this normal: bullet holes, blood on a wall. turn: which way "up" in the picture points
func stain(at: Vector3, normal: Vector3, size: float, tile: int, color: Color, life := 20.0, wet := false, along := Vector3.ZERO, long := 1.0) -> void:
	var rt := along - normal * along.dot(normal)
	if rt.length_squared() < 0.001:
		rt = normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).rotated(normal, _rng.randf() * TAU)
	rt = rt.normalized()
	var mm := _h if tile == HOLE else _d
	var i := _h_next if tile == HOLE else _d_next
	if tile == HOLE:
		_h_next = (_h_next + 1) % HOLES
	else:
		_d_next = (_d_next + 1) % MARKS
	mm.set_instance_transform(i, Transform3D(Basis(rt * size * long, normal, rt.cross(normal) * size), at + normal * (0.012 + i * 0.0001)))
	mm.set_instance_color(i, color)
	_stamp(mm, i, clock, tile + (8 if wet else 0), life)


func trail(a: Vector3, b: Vector3, color: Color, width := 0.05, life := 0.09, style := 0.0) -> void:
	var i := _t_next
	_t_next = (_t_next + 1) % TRAILS
	_t.set_instance_transform(i, Transform3D(Basis(a, b, Vector3(width, 1, 0)), Vector3.ZERO))
	_t.set_instance_color(i, color)
	_stamp(_t, i, clock, life, style)


# ---------------------------------------------------------------- recipes

func blood_color(alien: bool) -> Color:
	return Color(0.20, 0.95, 0.62) if alien else Color(0.42, 0.015, 0.012)


func hit_flesh(at: Vector3, dir: Vector3, alien: bool, head: bool) -> void:
	var c := blood_color(alien)
	var big := 1.3 if head else 1.0
	part(MIST, at, dir * 1.8, Vector2(0.22, 1.0 * big), 0.34, Color(c, 0.70), false, Vector3(0, 2, 0), 4.0)
	part(GOO if alien else BLOOD, at, dir * 2.2, Vector2(0.10, 0.50 * big), 0.20, Color(c, 0.95), alien, Vector3(3, 0, 0.05), 2.0)
	# Drops, drawn out by their own speed
	for i in int((9 if head else 5) * amount + 1):
		part(CHUNK, at, dir * _rng.randf_range(1.0, 6.5) + rnd(2.0) + Vector3(0, 1.0, 0), Vector2(0.045, 0.03), _rng.randf_range(0.35, 0.7), Color(c, 1.0), false, Vector3(11, 0, 0.035), 0.5)
	if head:
		for i in int(5 * amount + 1):
			part(CHUNK, at, rnd(2.6) + Vector3(0, 2.8, 0) + dir * 2.0, Vector2(0.11, 0.09), 0.8, Color(c * 0.9, 1.0), false, Vector3(13, 9, 0))
	_spatter(at, dir, c, alien, big)


## What goes through someone lands on the wall behind, or on the ground.
func _spatter(at: Vector3, dir: Vector3, c: Color, alien: bool, big: float) -> void:
	if _spat > clock:
		return
	_spat = clock + 0.07 / amount
	var ink := Color(c.r * 0.62, c.g * 0.62, c.b * 0.62, 0.92)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + dir * 3.2, 1))
	if hit and absf((hit.normal as Vector3).y) < 0.4:
		stain(hit.position, hit.normal, _rng.randf_range(0.8, 1.5) * big, SLIME if alien else (POOL_A + _rng.randi() % 2), ink, 30.0, true)
	elif _rng.randf() < 0.6:
		var d := (dir * Vector3(1, 0, 1)).normalized()
		var p := at + d * _rng.randf_range(0.8, 1.5)
		var y := world.height(p.x, p.z)
		if absf(y - (at.y - 1.1)) < 1.2 and absf(world.height(p.x + d.x, p.z + d.z) - y) < 0.3:
			stain(Vector3(p.x, y + 0.018, p.z), Vector3.UP, _rng.randf_range(0.7, 1.1) * big, SPRAY, ink, 26.0, true, d, 1.5)


var _spat := 0.0

func bleed(at: Vector3, alien: bool, big := 1.0) -> void:
	var c := blood_color(alien)
	mark(at + rnd(0.3) * Vector3(1, 0, 1), _rng.randf_range(1.0, 1.7) * big, SLIME if alien else _rng.randi() % 2, Color(c.r * 0.55, c.g * 0.55, c.b * 0.55, 0.9), 30.0, 1.0)


func gib(at: Vector3, alien: bool, big: float) -> void:
	var c := blood_color(alien)
	part(MIST, at, Vector3.UP, Vector2(0.8, 3.0) * big, 0.5, Color(c, 0.9), false, Vector3(0, 1, 0), 2.0)
	part(BLOOD, at, Vector3.UP, Vector2(0.6, 2.4) * big, 0.35, Color(c, 1.0), false, Vector3(3, 1, 0), 2.0)
	for i in int(12 * amount) + 3:
		part(CHUNK, at, rnd(5.0) + Vector3(0, 4.5, 0), Vector2(0.24, 0.2) * big, _rng.randf_range(0.8, 1.4), Color(c * _rng.randf_range(0.7, 1.3), 1.0), false, Vector3(14, 8, 0))
	for i in int(8 * amount) + 2:
		part(GOO if alien else BLOOD, at, rnd(5.0) + Vector3(0, 3.0, 0), Vector2(0.2, 0.7) * big, 0.7, Color(c, 0.95), alien, Vector3(11, 3, 0), 0.5)
	bleed(at, alien, 1.9 * big)


## Where an arm or a leg was a moment ago
func stump(at: Vector3, vel: Vector3, alien: bool) -> void:
	var c := blood_color(alien)
	part(MIST, at, vel * 0.4, Vector2(0.3, 1.5), 0.45, Color(c, 0.9), false, Vector3(0, 2, 0), 3.0)
	part(GOO if alien else BLOOD, at, vel * 0.5, Vector2(0.25, 0.9), 0.28, Color(c, 1.0), alien, Vector3(4, 1, 0), 2.0)
	for i in int(12 * amount) + 3:
		part(CHUNK, at, vel * _rng.randf_range(0.3, 1.1) + rnd(2.4) + Vector3(0, 1.6, 0), Vector2(0.060, 0.035), _rng.randf_range(0.4, 0.9), Color(c * _rng.randf_range(0.8, 1.2), 1.0), false, Vector3(12, 0, 0.035), 0.3)
	# It goes on spurting for a moment
	for i in int(5 * amount):
		part(BLOOD, at, vel * 0.2 + rnd(0.6) + Vector3(0, 1.2, 0), Vector2(0.08, 0.30), 0.35, Color(c, 0.9), false, Vector3(9, 2, 0), 0.5, 0.08 + i * 0.09)


## Somebody drags himself along.
func smear(at: Vector3, yaw: float, alien: bool) -> void:
	var c := blood_color(alien)
	var y := world.height(at.x, at.z)
	stain(Vector3(at.x, y + 0.016, at.z), Vector3.UP, _rng.randf_range(0.34, 0.50), SLIME if alien else POOL_A, Color(c.r * 0.5, c.g * 0.5, c.b * 0.5, 0.75), 16.0, true, Vector3(sin(yaw), 0, cos(yaw)), 2.3)


func hit_wall(at: Vector3, normal: Vector3, dir: Vector3) -> void:
	part(DUST, at + normal * 0.06, normal * 1.6, Vector2(0.10, 0.75), 0.6, Color(0.62, 0.56, 0.53, 0.70), false, Vector3(-0.3, 1, 0), 3.0)
	part(GLOW, at + normal * 0.04, Vector3.ZERO, Vector2(0.28, 0.10), 0.05, Color(1.0, 0.75, 0.42, 0.9), true)
	var bounce := dir.bounce(normal)
	for i in int(4 * amount) + 1:
		part(STREAK, at, (bounce * 5.0 + normal * 3.0 + rnd(3.5)), Vector2(0.03, 0.015), _rng.randf_range(0.15, 0.40), Color(1.0, 0.72, 0.35, 1.0), true, Vector3(12, 0, 0.03), 0.5)
	for i in int(2 * amount):
		part(CHUNK, at, normal * _rng.randf_range(1.0, 2.6) + rnd(1.2), Vector2(0.07, 0.05), _rng.randf_range(0.4, 0.8), Color(0.55, 0.50, 0.47, 1.0), false, Vector3(12, 12, 0))
	stain(at, normal, _rng.randf_range(0.20, 0.30), HOLE, Color(0.72, 0.68, 0.66, 1.0), 24.0)


func muzzle(color: Color, size := 1.0) -> void:
	_gun = 1.15 * size
	_gun_c = color


func casing(at: Vector3, vel: Vector3) -> void:
	part(CASING, at, vel, Vector2(0.028, 0.028), 0.7, Color(1, 1, 1, 1), false, Vector3(11, 26, 0))


## A simulated blast `size` metres across, standing on the ground at `at`.
func boom(at: Vector3, size: float, color: Color, smoke := 1.0, seconds := 1.9) -> void:
	var i := _b_next
	_b_next = (_b_next + 1) % BOOMS
	_b.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	_b.set_instance_color(i, Color(color, smoke))
	_stamp(_b, i, clock, seconds, float(_rng.randi() % 2))


## Lightning, from the clouds to the ground: one thick way down, and a few that lead nowhere.
func sky_bolt(at: Vector3) -> void:
	var c := Color(0.72, 0.80, 1.0, 1.0)
	for again in 2:
		var p := at
		var lean := rnd(1.0) * Vector3(1, 0, 1)
		for i in 9:
			var q := p + Vector3(lean.x * 2.2, 7.5, lean.z * 2.2) + rnd(2.4) * Vector3(1, 0.3, 1)
			trail(q, p, c, 2.6 if again == 0 else 1.4, 0.26 if again == 0 else 0.42, 1.0 + _rng.randf())
			if i > 1 and _rng.randf() < 0.45 and again == 0:
				var e := p + rnd(1.0).normalized() * Vector3(9, 4, 9) - Vector3(0, 3, 0)
				trail(p, e, Color(c, 0.6), 0.9, 0.18, 1.0 + _rng.randf())
			p = q
	light(at + Vector3(0, 3.0, 0), c, 26.0, 46.0, 0.45)
	part(GLOW, at + Vector3(0, 0.8, 0), Vector3.ZERO, Vector2(5.0, 9.0), 0.22, Color(c, 1.0), true)
	shock(at + Vector3(0, 1.0, 0), 16.0, 0.4)
	for i in int(26 * amount) + 6:
		part(STREAK, at + Vector3(0, 0.2, 0), (rnd(1.0).normalized() + Vector3(0, 0.8, 0)) * _rng.randf_range(5, 16), Vector2(0.07, 0.02), _rng.randf_range(0.4, 1.1), Color(0.85, 0.90, 1.0, 1.0), true, Vector3(13, 0, 0.035), 0.4)
	for i in int(7 * amount) + 2:
		part(SMOKE_A + i % 2, at + rnd(0.8) * Vector3(1, 0, 1), Vector3(0.3, _rng.randf_range(0.8, 2.0), 0.1), Vector2(0.8, 3.2), _rng.randf_range(1.6, 2.8), Color(0.40, 0.40, 0.43, 0.45), false, Vector3(-0.1, 0.3, 0), 0.5)
	mark(at, 3.2, SCORCH, Color(0.30, 0.28, 0.28, 0.95), 40.0)


## Air being pushed out of the way (ULTRA). heat: the shimmer over a fire instead of a wave
func shock(at: Vector3, size: float, seconds: float, heat := false) -> void:
	if not _w_node.visible:
		return
	var i := _w_next
	_w_next = (_w_next + 1) % SHOCKS
	_w.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	_stamp(_w, i, clock, seconds, 1.0 if heat else 0.0)


func explosion(at: Vector3, r: float, color := Color(1.0, 0.42, 0.10)) -> void:
	var hot := color.b < color.r
	var smoke := 1.0 if hot else 0.35
	light(at + Vector3(0, 1.5, 0), color.lerp(Color(1.0, 0.75, 0.5), 0.30), 15.0, r * 5.5, 0.95)
	# The cloud stands on the ground, if there is any near
	var floor_ := world.ground(at.x, at.z)
	var low := at.y - floor_ < r * 0.75
	var foot := Vector3(at.x, floor_ if low else at.y - r * 0.35, at.z)
	var s := r * (2.7 if r < 9.0 else 2.3)
	boom(foot, s, color, smoke, clampf(0.66 * sqrt(s), 1.3, 4.0))
	if r >= 9.0:
		# A very big one is several big ones
		for i in 4:
			var a := TAU * i / 4.0 + _rng.randf()
			var s2 := r * _rng.randf_range(1.3, 1.8)
			boom(foot + Vector3(cos(a), 0.0, sin(a)) * r * _rng.randf_range(0.55, 0.85), s2, color, smoke, 0.69 * sqrt(s2))
	elif r > 5.0:
		boom(foot + rnd(r * 0.40) * Vector3(1, 0, 1), s * 0.58, color, smoke, clampf(0.54 * sqrt(s), 1.1, 3.0))
	part(GLOW, at + Vector3(0, 0.6, 0), Vector3.ZERO, Vector2(r * 1.6, r * 3.4), 0.13, Color(color.lerp(Color.WHITE, 0.25), 0.85), true)
	shock(at + Vector3(0, 0.5, 0), r * 5.0, 0.42)
	if low:
		# Dust running away over the ground, and what was torn out of it
		var n := int(11 * amount) + 5
		for i in n:
			var a := TAU * i / n + _rng.randf() * 0.4
			var d := Vector3(cos(a), 0.0, sin(a))
			part(DUST if i % 3 else SMOKE_B, foot + d * r * 0.30 + Vector3(0, r * 0.06, 0), d * r * _rng.randf_range(2.2, 3.4) + Vector3(0, r * 0.10, 0), Vector2(r * 0.35, r * 1.15), _rng.randf_range(1.2, 2.0), Color(0.44, 0.40, 0.38, 0.55), false, Vector3(-0.25, 0.3, 0), 2.6)
		mark(foot, r * 1.6, SCORCH, Color(0.30, 0.28, 0.28, 0.95), 45.0)
	for i in int(24 * amount) + 5:
		part(STREAK, at + Vector3(0, 0.2, 0), (rnd(1.0).normalized() + Vector3(0, 0.55, 0)) * _rng.randf_range(5, 19), Vector2(0.075, 0.02), _rng.randf_range(0.5, 1.5), Color(color.lerp(Color(1, 0.8, 0.5), 0.4), 1.0), true, Vector3(13, 0, 0.035), 0.5)
	if hot and r > 3.0:
		_streamers(at, r, color)
		# Black smoke that stays when the fire is out
		for i in int(6 * amount) + 2:
			part(SMOKE_A + i % 2, foot + Vector3(0, r * _rng.randf_range(0.5, 1.1), 0) + rnd(r * 0.35), Vector3(_rng.randf_range(0.2, 0.9), _rng.randf_range(0.9, 1.9), 0.2), Vector2(r * 0.8, r * 1.9), _rng.randf_range(3.2, 5.4), Color(0.13, 0.122, 0.118, 0.62), false, Vector3(-0.10, _rng.randf_range(-0.25, 0.25), 0), 0.35, _rng.randf_range(0.55, 1.2))


## Burning pieces on long arcs, each trailing smoke. Every puff is laid out now, and waits until its piece comes by.
func _streamers(at: Vector3, r: float, color: Color) -> void:
	for i in int(4 * amount) + 1:
		var a := _rng.randf() * TAU
		var v := Vector3(cos(a), _rng.randf_range(0.9, 1.9), sin(a)) * _rng.randf_range(0.8, 1.25) * (5.0 + r * 0.7)
		var life := _rng.randf_range(0.9, 1.5)
		const G := 12.0
		part(GLOW, at, v, Vector2(0.55, 0.16), life, Color(color.lerp(Color(1, 0.8, 0.5), 0.3), 1.0), true, Vector3(G, 0, 0.02))
		part(CHUNK, at, v, Vector2(0.26, 0.20), life * 1.25, Color(0.16, 0.15, 0.145, 1.0), false, Vector3(G, 11, 0))
		var n := int(8 * amount)
		for j in n:
			var t := life * (j + 0.6) / n
			var p := at + v * t + Vector3(0, -0.5 * G * t * t, 0)
			if p.y < world.ground(p.x, p.z):
				break
			part(SMOKE_A + j % 2, p, v * 0.06 + Vector3(0.1, 0.35, 0), Vector2(0.30, 1.05 - 0.45 * t / life) * (0.7 + r * 0.06), _rng.randf_range(0.9, 1.5), Color(0.20, 0.19, 0.185, 0.50), false, Vector3(-0.1, 0.4, 0), 0.6, t)


func _some(n: int) -> int:
	return int(n * (0.45 + 0.55 * amount))


## The big one: a cloud that climbs out of the ground and rolls over at the top. Every puff knows from the
## start where it will end up; the drag in the shader carries it there.
func mushroom(at: Vector3, from: Vector3) -> void:
	const TALL := 128.0
	const SUN := Vector3(-0.835, 0.335, -0.436)
	var dark := Color(0.15, 0.10, 0.12)
	var lit := Color(0.86, 0.60, 0.47)
	var puffs := []
	var fat := 1.0 + 0.35 * (1.0 - amount)
	for i in _some(56):
		var a := _rng.randf() * TAU
		var b := _rng.randf() * TAU
		var n := Vector3(cos(b) * cos(a), sin(b), cos(b) * sin(a))
		puffs.append([Vector3(cos(a) * 30.0, TALL * 0.80, sin(a) * 30.0) + n * Vector3(19, 13, 19), n, 40.0 * fat, maxf(0.0, -n.y) * 0.8])
	for i in _some(14):
		var n := (rnd(1.0) * Vector3(1, 0.3, 1) + Vector3(0, 0.9, 0)).normalized()
		puffs.append([Vector3(0, TALL * 0.84, 0) + n * Vector3(24, 18, 24), n, 40.0 * fat, 0.0])
	for i in _some(30):
		var h := float(i) / _some(30)
		var a := i * 2.4
		var n := Vector3(cos(a), 0.0, sin(a))
		puffs.append([n * lerpf(11.0, 6.0, sin(h * PI)) + Vector3(0, 4.0 + h * TALL * 0.70, 0), n, lerpf(30.0, 22.0, h) * fat, h * 0.9])
	for i in _some(24):
		var a := i * TAU / _some(24) + _rng.randf() * 0.2
		var n := Vector3(cos(a), 0.35, sin(a)).normalized()
		puffs.append([n * Vector3(1, 0, 1) * _rng.randf_range(26.0, 52.0) + Vector3(0, 5.0, 0), n, 27.0 * fat, 0.0])
	var away := ((at - from) * Vector3(1, 0, 1)).normalized()
	puffs.sort_custom(func(x, y): return (x[0] as Vector3).dot(away) > (y[0] as Vector3).dot(away))
	for i in PUFFS:
		_c.set_instance_custom_data(i, GONE)
	_c_next = 0
	_c_left = 13.0
	_c_node.show()
	for q: Array in puffs:
		var to: Vector3 = q[0]
		var c := dark.lerp(lit, clampf(0.42 + 0.58 * (q[1] as Vector3).dot(SUN), 0.0, 1.0))
		c = c.lerp(Color(1.0, 0.42, 0.14), float(q[3]) * 0.55)
		var birth := Vector3(to.x * 0.12, 3.0, to.z * 0.12)
		_puff(SMOKE_A + _rng.randi() % 2, at + birth, (to - birth) * 0.62, Vector2(q[2] * 0.35, q[2]), _rng.randf_range(10.0, 12.5), Color(c.r, c.g, c.b, 0.97), false, Vector3(-0.22, _rng.randf_range(-0.10, 0.10), 0), 0.62)
	# Fire inside, gone after a few seconds
	for i in _some(22):
		var a := _rng.randf() * TAU
		var to := Vector3(cos(a) * 24.0, TALL * _rng.randf_range(0.66, 0.84), sin(a) * 24.0) if i % 3 else Vector3(0, TALL * _rng.randf_range(0.1, 0.7), 0)
		_puff(FIRE_A + i % 2, at + Vector3(0, 4, 0), to * 0.62, Vector2(14, 34), _rng.randf_range(3.0, 5.0), Color(1.0, 0.72, 0.42, 0.9), true, Vector3(0, 0.15, 0), 0.62)
	_puff(GLOW, at + Vector3(0, 10, 0), Vector3(0, TALL * 0.5, 0), Vector2(90, 190), 5.5, Color(1.0, 0.50, 0.20, 0.75), true, Vector3.ZERO, 0.62)
	_puff(RING, at + Vector3(0, 20, 0), Vector3.ZERO, Vector2(30, 420), 1.9, Color(1.0, 0.88, 0.74, 0.30), true)
	light(from.lerp(at, 0.12) + Vector3(0, 24, 0), Color(1.0, 0.52, 0.24), 9.0, 130.0, 5.0)


## The blast wave: dust and grit rushing past, away from `at`.
func gust(at: Vector3, me: Vector3) -> void:
	var d := ((me - at) * Vector3(1, 0, 1)).normalized()
	var side := Vector3(-d.z, 0, d.x)
	for i in int(46 * amount) + 14:
		var o := me - d * _rng.randf_range(6.0, 34.0) + side * _rng.randf_range(-17.0, 17.0) + Vector3(0, _rng.randf_range(0.2, 5.0), 0)
		part(DUST if i % 3 else SMOKE_A, o, d * _rng.randf_range(22.0, 44.0) + Vector3(0, 1.0, 0), Vector2(2.0, 6.0), _rng.randf_range(0.7, 1.3), Color(0.62, 0.48, 0.38, 0.34), false, Vector3(0, 1.0, 0), 0.6, _rng.randf_range(0.0, 0.6))


## Splinters of ice
func ice_bits(at: Vector3, n: int, wide := 0.4) -> void:
	for i in n:
		part(STREAK, at + rnd(wide), rnd(2.2) + Vector3(0, 1.8, 0), Vector2(0.09, 0.05), _rng.randf_range(0.4, 0.9), Color(0.70, 0.90, 1.0, 1.0), true, Vector3(9, 0, 0.05), 0.4)
	part(MIST, at, Vector3(0, 0.4, 0), Vector2(0.5, 1.5), 0.6, Color(0.62, 0.80, 1.0, 0.35), false, Vector3(0, 1, 0), 1.5)


## A frozen body bursting into pieces
func shatter(at: Vector3, big: float) -> void:
	part(GLOW, at, Vector3.ZERO, Vector2(1.0, 2.2) * big, 0.14, Color(0.55, 0.85, 1.0, 0.9), true)
	part(MIST, at, Vector3(0, 0.5, 0), Vector2(1.0, 3.6) * big, 0.9, Color(0.66, 0.84, 1.0, 0.55), false, Vector3(0, 0.6, 0), 1.6)
	for i in int(16 * amount) + 6:
		part(CHUNK, at + rnd(0.5) * Vector3(0.6, 1.6, 0.6) * big, rnd(4.2) + Vector3(0, 2.4, 0), Vector2(0.22, 0.15) * big, _rng.randf_range(0.7, 1.3), Color(0.55, 0.85, 1.25, 0.9), i % 2 == 0, Vector3(12, 9, 0), 0.2)
	for i in int(14 * amount) + 5:
		part(STREAK, at + rnd(0.4), rnd(6.0) + Vector3(0, 3.0, 0), Vector2(0.10, 0.04), _rng.randf_range(0.4, 0.9), Color(0.75, 0.93, 1.0, 1.0), true, Vector3(11, 0, 0.04), 0.3)


## The moment the cold breaks loose
func freeze_ring(at: Vector3) -> void:
	light(at + Vector3(0, 2.0, 0), Color(0.35, 0.70, 1.0), 9.0, 40.0, 1.2)
	part(RING, at + Vector3(0, 0.6, 0), Vector3.ZERO, Vector2(2.0, 70.0), 0.85, Color(0.55, 0.85, 1.0, 0.8), true)
	part(GLOW, at + Vector3(0, 1.0, 0), Vector3.ZERO, Vector2(4.0, 16.0), 0.35, Color(0.55, 0.85, 1.0, 0.8), true)
	var n := int(26 * amount) + 10
	for i in n:
		var a := TAU * i / n + _rng.randf() * 0.2
		part(MIST, at + Vector3(cos(a), 0.2, sin(a)) * 1.5, Vector3(cos(a), 0.05, sin(a)) * _rng.randf_range(20.0, 34.0), Vector2(2.0, 6.5), _rng.randf_range(0.9, 1.5), Color(0.70, 0.86, 1.0, 0.38), false, Vector3(-0.1, 0.4, 0), 1.6)


func plasma_burst(at: Vector3, c: Color) -> void:
	part(GLOW, at, Vector3.ZERO, Vector2(0.6, 1.8), 0.22, Color(c, 1.0), true)
	part(RING, at, Vector3.ZERO, Vector2(0.2, 1.7), 0.28, Color(c, 0.9), true)
	for i in int(6 * amount) + 2:
		part(STREAK, at, rnd(6.0), Vector2(0.06, 0.02), 0.35, Color(c, 1.0), true, Vector3(6, 0, 0.03), 1.0)


func dust_ring(at: Vector3, r: float) -> void:
	part(RING, at + Vector3(0, 0.4, 0), Vector3.ZERO, Vector2(r * 0.5, r * 2.2), 0.35, Color(0.9, 0.75, 0.6, 0.14), true)
	var n := int(12 * amount) + 5
	for i in n:
		var a := TAU * i / n
		part(DUST, at + Vector3(cos(a), 0.15, sin(a)) * r * 0.4, Vector3(cos(a), 0.12, sin(a)) * r * 1.8, Vector2(r * 0.3, r * 0.8), 0.9, Color(0.42, 0.36, 0.34, 0.6), false, Vector3(-0.2, 0.5, 0), 3.0)


func rise(at: Vector3, alien: bool) -> void:
	for i in int(4 * amount) + 1:
		part(DUST, at + rnd(0.5) * Vector3(1, 0, 1), Vector3(0, 0.8, 0) + rnd(0.6), Vector2(0.5, 1.7), 1.1, Color(0.62, 0.22, 0.95, 0.5) if alien else Color(0.30, 0.25, 0.22, 0.65), false, Vector3(0, 0.6, 0), 1.0)


## Coins and glitter out of somebody made of gold
func coins(at: Vector3, n: int) -> void:
	for i in n:
		part(CHUNK, at + rnd(0.35), rnd(2.6) + Vector3(0, 3.2, 0), Vector2(0.11, 0.09), _rng.randf_range(0.7, 1.2), Color(1.6, 1.05, 0.30, 1.0), false, Vector3(13, 9, 0), 0.2)
	for i in n:
		part(GLOW, at + rnd(0.5), rnd(1.5) + Vector3(0, 1.0, 0), Vector2(0.22, 0.05), _rng.randf_range(0.3, 0.7), Color(1.0, 0.85, 0.45, 1.0), true)


func sparkle(at: Vector3, c: Color, n := 8, speed := 3.0) -> void:
	for i in n:
		part(GLOW, at + rnd(0.3), rnd(speed) + Vector3(0, speed * 0.6, 0), Vector2(0.14, 0.02), _rng.randf_range(0.4, 0.9), Color(c, 1.0), true, Vector3(3, 0, 0), 1.0)


func flash_star(at: Vector3, c: Color, size: float) -> void:
	part(STAR_A + _rng.randi() % 2, at, Vector3.ZERO, Vector2(size, size * 1.1), 0.05, Color(c, 1.0), true)
