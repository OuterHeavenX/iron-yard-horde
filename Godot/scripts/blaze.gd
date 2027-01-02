class_name Blaze
extends Node3D
## Fires that start in the middle of a fight: wrecks, spilt fuel. They flicker, smoke, throw their light on the street
## (the nearest one does), and burn whoever walks through them. The dead carry the flames on to the others.

const MAX := 12
const TONGUES := 3             # flames in one fire
const TORCHES := 14            # the burning dead nearest to you

class Fire:
	var at := Vector3.ZERO
	var spots: Array[Vector3] = []
	var size := 1.0
	var r := 1.4               # burns whoever is this close
	var life := 20.0
	var left := 20.0
	var smoke := 0.0
	var spark := 0.0
	var heat := 0.0
	var bite := 0.0
	var yours := true          # your doing: what burns in it counts for you

var game: Node
var fires: Array[Fire] = []
var _mm: MultiMesh
var _lit: Fire
var _k := 0.0
var _t := 0.0


func setup(g: Node) -> void:
	game = g
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 2.2)
	quad.center_offset = Vector3(0, 0.95, 0)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = MAX * TONGUES + TORCHES
	_mm.visible_instance_count = 0
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/flame.gdshader")
	m.set_shader_parameter("strip", load("res://assets/fx/fire.png"))
	m.render_priority = 2
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-256, -20, -256), Vector3(512, 90, 512))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func clear() -> void:
	fires.clear()
	_lit = null
	_mm.visible_instance_count = 0
	RenderingServer.global_shader_parameter_set("pyre_col", Vector4.ZERO)


## size: how tall the flames are, in metres, more or less
func start(at: Vector3, size: float, seconds: float, r := 1.4, spots: Array[Vector3] = []) -> Fire:
	# One right next to another only feeds it
	for f in fires:
		if f.at.distance_squared_to(at) < 1.0:
			f.left = maxf(f.left, seconds)
			f.life = maxf(f.life, f.left)
			return f
	if fires.size() >= MAX:
		fires.pop_front()
	var f := Fire.new()
	f.at = at
	f.size = size
	f.life = seconds
	f.left = seconds
	f.r = r
	if spots.is_empty():
		for i in TONGUES:
			var a := TAU * i / TONGUES + randf()
			f.spots.append(at + Vector3(cos(a), 0.0, sin(a)) * r * (0.55 if i else 0.0))
	else:
		f.spots = spots
	fires.append(f)
	return f


func tick(dt: float) -> void:
	_t += dt
	var me: Vector3 = game.player.global_position
	var near: Fire
	var best := 70.0 * 70.0
	var n := 0
	for i in range(fires.size() - 1, -1, -1):
		var f := fires[i]
		f.left -= dt
		if f.left <= 0.0:
			fires.remove_at(i)
			continue
		var d := f.at.distance_squared_to(me)
		if d < best:
			best = d
			near = f
		_burn(f, dt, d)
	for f in fires:
		# It catches, burns, and dies down
		var low := maxf(1.0 - minf(1.0, (f.life - f.left) * 2.5), 1.0 - minf(1.0, f.left / 5.0))
		for j in f.spots.size():
			if n < MAX * TONGUES:
				var s := f.size * [1.0, 0.72, 0.58][j % 3] as float
				_mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * s), f.spots[j]))
				_mm.set_instance_custom_data(n, Color(fmod(f.at.x * 0.37 + j * 0.31, 1.0), low, 0, 0))
				n += 1
	n = _torches(n, me)
	_mm.visible_instance_count = n
	# Its light: one fire at a time, so the next takes over when the last has faded
	if near != _lit:
		_k = maxf(0.0, _k - dt * 3.0)
		if _k <= 0.0:
			_lit = near
	else:
		_k = minf(1.0, _k + dt * 3.0)
	if _lit and _lit.left > 0.0 and _k > 0.0:
		var e := _k * minf(1.0, _lit.left / 5.0) * (0.80 + 0.13 * sin(_t * 11.0) + 0.09 * sin(_t * 23.7) + 0.06 * sin(_t * 41.0)) * (0.55 + 0.45 * _lit.size)
		RenderingServer.global_shader_parameter_set("pyre", Vector4(_lit.at.x, _lit.at.y + 1.0 + _lit.size * 0.5, _lit.at.z, 13.0 + 3.0 * _lit.size))
		RenderingServer.global_shader_parameter_set("pyre_col", Vector4(3.6 * e, 1.40 * e, 0.38 * e, 0))
	else:
		RenderingServer.global_shader_parameter_set("pyre_col", Vector4.ZERO)


func _burn(f: Fire, dt: float, d2: float) -> void:
	if d2 < 4900.0:
		var k := minf(1.0, f.left / 5.0)
		f.smoke -= dt * game.fx.amount * (1.0 if d2 < 1600.0 else 0.5)
		if f.smoke <= 0.0:
			f.smoke = 0.24
			var p: Vector3 = f.spots[randi() % f.spots.size()]
			game.fx.part(Fx.SMOKE_A + randi() % 2, p + Vector3(randf_range(-0.2, 0.2), 1.3 * f.size, 0), Vector3(0.55, 1.9, 0.25), Vector2(0.7, 2.9) * (0.6 + 0.4 * f.size), randf_range(2.6, 3.8), Color(0.15, 0.14, 0.135, 0.50 * k), false, Vector3(-0.12, randf_range(-0.4, 0.4), 0), 0.25)
		if d2 < 1200.0:
			f.spark -= dt * game.fx.amount
			if f.spark <= 0.0:
				f.spark = randf_range(0.10, 0.30)
				game.fx.part(Fx.GLOW, f.at + Vector3(randf_range(-0.5, 0.5), 0.6, randf_range(-0.5, 0.5)) * f.size, Vector3(randf_range(-0.5, 0.9), randf_range(1.6, 3.4), randf_range(-0.6, 0.6)), Vector2(0.060, 0.015), randf_range(0.8, 1.8), Color(1.0, 0.50, 0.16, 1.0), true, Vector3(-0.6, 0, 0.0), 0.4)
			f.heat -= dt
			if f.heat <= 0.0:
				f.heat = 1.7
				game.fx.shock(f.at + Vector3(0, 1.9 * f.size, 0), 3.2 * f.size, 2.2, true)
	if f.r <= 0.0:
		return
	f.bite -= dt
	if f.bite > 0.0:
		return
	f.bite = 0.3
	for q: Horde.Foe in game.horde.around(f.at, f.r + 0.3):
		if q.alive and absf(q.pos.y - f.at.y) < 1.5 and q.ice <= 0.0:
			if q.burn <= 0.0 and q.kind.st.alien == false:
				q.burn_dps = 0.0
			q.burn = maxf(q.burn, 2.6)
			q.burn_dps = maxf(q.burn_dps, 16.0 * game.horde.hp_scale)
	if f.at.distance_to(game.player.global_position) < f.r and game.player.is_on_floor():
		game.player.take_hit(4.0, f.at, "fire")


## Whoever is on fire wears it
func _torches(n: int, me: Vector3) -> int:
	var all: Array[Horde.Foe] = []
	for q: Horde.Foe in game.horde.foes:
		if q.burn > 0.0 and not q.under and not q.gone and q.pos.distance_squared_to(me) < 3600.0:
			all.append(q)
	if all.size() > TORCHES:
		all.sort_custom(func(a, b): return a.pos.distance_squared_to(me) < b.pos.distance_squared_to(me))
		all.resize(TORCHES)
	for q in all:
		var tall := q.body_pos().y - q.pos.y
		_mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * clampf(tall * 0.95, 0.5, 2.4)), q.body_pos() - Vector3(0, tall * 0.55, 0)))
		_mm.set_instance_custom_data(n, Color(fmod(q.id * 0.37, 1.0), maxf(0.0, 0.55 - q.burn), 0, 0))
		n += 1
	return n
