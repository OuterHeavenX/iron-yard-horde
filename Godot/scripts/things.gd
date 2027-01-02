class_name Things
extends Node3D
## Things in the city you can shoot: fuel barrels, cars, alien nests. Barrels and cars go up and take whatever
## stands next to them along, and one can set off the next.

const BARRELS := 34
# Kept for good, or the browser would build and unpack them again for every nest
const SKIN := preload("res://shaders/hive.gdshader")
const SKIN_A := preload("res://assets/gadgets/hive_albedo.png")
const SKIN_N := preload("res://assets/gadgets/hive_nre.png")
const CAR_HP := {"sedan": 210.0, "pickup": 240.0, "van": 280.0, "bus": 620.0, "truck": 420.0}

class Thing:
	var kind := ""                 # barrel, nest
	var at := Vector3.ZERO
	var hp := 1.0
	var max_hp := 1.0
	var r := 0.5                   # how wide, for hits
	var tall := 1.0
	var alive := true
	var hurt := 0.0
	var dying := 0.0
	var phase := 0.0
	var node: Node3D
	var body: StaticBody3D
	var mat: ShaderMaterial
	var wait := 2.0
	var slot := -1

var game: Node
var world: World
var barrels: Array[Thing] = []
var nests: Array[Thing] = []
var _mm: MultiMesh
var _burning: Array[Cars.Car] = []     # cars on fire, about to go
var _late: Array = []                  # [seconds, what] explosions on their way


func setup(g: Node) -> void:
	game = g
	world = g.world
	var src := Props.make("barrel")
	var mesh: Mesh = (src.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = mesh
	_mm.instance_count = BARRELS
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = src.get_meta("mat")
	mi.custom_aabb = AABB(Vector3(-256, -20, -256), Vector3(512, 90, 512))
	add_child(mi)
	src.free()


func clear() -> void:
	for b in barrels:
		b.body.queue_free()
	barrels.clear()
	for n in nests:
		_drop(n)
	nests.clear()
	_burning.clear()
	_late.clear()
	_mm.visible_instance_count = 0
	world.cars.restore()


func _solid(at: Vector3, r: float, tall: float, t: Thing) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = r
	cy.height = tall
	cs.shape = cy
	cs.position.y = tall * 0.5
	b.add_child(cs)
	b.set_meta("thing", t)
	add_child(b)
	b.global_position = at
	return b


# ---------------------------------------------------------------- barrels

## Fresh barrels for a new wave, against walls and wrecks where nobody walks, most of them where the fighting will be.
func stock(about: Array) -> void:
	for b in barrels:
		b.body.queue_free()
	barrels.clear()
	var tries := 0
	while barrels.size() < BARRELS and tries < 900:
		tries += 1
		var c: Vector3 = about[tries % about.size()] if tries % 4 != 0 and not about.is_empty() else Vector3(randf_range(-190, 190), 0, randf_range(-190, 190))
		var a := randf() * TAU
		var d := randf_range(5.0, 46.0)
		var x := floorf(c.x + cos(a) * d) + 0.5
		var z := floorf(c.z + sin(a) * d) + 0.5
		if not world.can_stand(x, z) or absf(x) < 34.0 and absf(z) < 34.0:
			continue
		var y := world.height(x, z)
		if y > world.ground(x, z) + 0.3 or Vector2(x - c.x, z - c.z).length() < 5.0:
			continue
		var wall := Vector2.ZERO
		var free := 0
		for o: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			if world.height(x + o.x, z + o.y) > y + 1.0:
				wall += o
			elif world.can_stand(x + o.x * 2.0, z + o.y * 2.0):
				free += 1
		if wall == Vector2.ZERO or free < 2:
			continue
		var at := Vector3(x + wall.x * 0.15, y, z + wall.y * 0.15)
		var near := 0
		for b in barrels:
			if b.at.distance_squared_to(at) < 0.7:
				near += 9
			elif b.at.distance_squared_to(at) < 90.0:
				near += 1
		if near > 2:
			continue
		var t := Thing.new()
		t.kind = "barrel"
		t.at = at
		t.max_hp = 30.0
		t.hp = 30.0
		t.r = 0.34
		t.tall = 0.92
		t.phase = randf() * TAU
		t.body = _solid(at, 0.31, 0.9, t)
		barrels.append(t)
	_show_barrels()


## One of them, for the loading screen
func sample(at: Vector3) -> void:
	_mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, at))
	_mm.visible_instance_count = 1


func _show_barrels() -> void:
	for i in barrels.size():
		var b := barrels[i]
		_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, b.phase), b.at))
	_mm.visible_instance_count = barrels.size()


# ---------------------------------------------------------------- nests

func nest(at: Vector3, hp: float) -> Thing:
	var t := Thing.new()
	t.kind = "nest"
	t.at = at
	t.max_hp = hp
	t.hp = hp
	t.r = 1.25
	t.tall = 2.3
	t.phase = randf() * TAU
	t.node = Props.make("hive", "gadgets", true)
	t.mat = ShaderMaterial.new()
	t.mat.shader = SKIN
	t.mat.set_shader_parameter("albedo_tex", SKIN_A)
	t.mat.set_shader_parameter("nre_tex", SKIN_N)
	t.mat.set_shader_parameter("phase", t.phase)
	for c in t.node.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).material_override = t.mat
	add_child(t.node)
	t.node.global_position = at
	t.node.rotation.y = t.phase
	t.body = _solid(at, 1.05, 2.0, t)
	nests.append(t)
	return t


func _drop(t: Thing) -> void:
	if t.node:
		t.node.queue_free()
	if t.body:
		t.body.queue_free()
	t.body = null
	game.sfx.stop_hum("nest%d" % t.get_instance_id())


# ---------------------------------------------------------------- being shot

## A bullet stopped at `at`. If that was something that can break, it takes the damage. True if it was.
func shot(wall: Dictionary, dmg: float) -> bool:
	var c: Object = wall.collider
	if c and c.has_meta("thing"):
		harm(c.get_meta("thing"), dmg, wall.position)
		return true
	var car: Cars.Car = world.cars.at(wall.position)
	if car:
		harm_car(car, dmg)
	return false


func harm(t: Thing, dmg: float, at: Vector3, quiet := false) -> void:
	if not t.alive:
		return
	t.hp -= dmg
	t.hurt = 1.0
	if t.kind == "nest" and not quiet:
		game.fx.hit_flesh(at, (t.at - at).normalized() * -1.0, true, false)
		game.sfx.strike("flesh", at)
		game.hud.number(at, dmg, false, false)
		game.hud.hit_marker(false)
	if t.hp > 0.0:
		return
	t.alive = false
	if t.kind == "barrel":
		_late.append([0.03, func(): _barrel_goes(t)])
	else:
		_nest_dies(t)


func harm_car(c: Cars.Car, dmg: float) -> void:
	if c.dead or c.burn >= 0.0:
		return
	c.hp -= dmg
	if c.hp <= 0.0:
		c.burn = 0.9
		_burning.append(c)
	elif c.hp < 90.0 and randf() < 0.5:
		game.fx.part(Fx.SMOKE_A, c.at * Vector3(0, 1.0, -1.5), Vector3(0, 1.4, 0), Vector2(0.5, 1.8), 1.2, Color(0.12, 0.11, 0.11, 0.7))


func _barrel_goes(t: Thing) -> void:
	if not barrels.has(t):
		return
	barrels.erase(t)
	t.body.queue_free()
	_show_barrels()
	game.jobs.did("barrel")
	_go_up(t.at + Vector3(0, 0.6, 0), 4.6, 170.0, 20.0)
	game.blaze.start(t.at, 0.95, 11.0, 1.7)


func _car_goes(c: Cars.Car) -> void:
	_burning.erase(c)
	world.cars.wreck(c)
	game.jobs.did("car")
	var big := 1.35 if Cars.KINDS[c.kind] in ["bus", "truck"] else 1.0
	_go_up(c.at.origin + Vector3(0, 0.9, 0), 5.8 * big, 300.0 * big, 26.0)
	game.sfx.play_at("metal", c.at.origin, 6.0, 0.05, 0.6)
	# What is left of it burns on for a while
	var long := 1.4 if big > 1.0 else 1.0
	game.blaze.start(c.at.origin, 1.45 * big, 34.0, 2.5 * big, [c.at * Vector3(0.1, 0.75, -1.45 * long), c.at * Vector3(-0.1, 0.95, 0.25), c.at * Vector3(0.15, 0.70, 1.75 * long)] as Array[Vector3])
	game.debris.car(c.at.origin, c.was[1] if not c.was.is_empty() else c.tint, big)


## Unlike your own grenades, these hurt you a little too.
func _go_up(at: Vector3, r: float, dmg: float, to_you: float) -> void:
	game.blast(at, r, dmg * game.horde.hp_scale * float(game.progress.mods.blast), "blast")
	var d: float = game.player.global_position.distance_to(at)
	if d < r:
		game.player.take_hit(to_you * (1.0 - 0.7 * d / r), at, "blast")


## An explosion reaches things as well. One sets off the next, a moment later.
func blast(at: Vector3, r: float, dmg: float) -> void:
	for b in barrels.duplicate():
		if b.alive and b.at.distance_to(at) < r + 0.6:
			b.alive = false
			_late.append([randf_range(0.10, 0.28), func(): _barrel_goes(b)])
	for n in nests:
		var d := (n.at + Vector3(0, 1, 0)).distance_to(at)
		if n.alive and d < r + 1.2:
			harm(n, dmg * clampf(1.1 - d / (r + 1.4), 0.2, 1.0), n.at + Vector3(0, 1.4, 0), true)
			game.hud.number(n.at + Vector3(0, 2.2, 0), dmg * clampf(1.1 - d / (r + 1.4), 0.2, 1.0), false, false)
	for c in world.cars.around(at, r):
		harm_car(c, dmg * 0.45 / game.horde.hp_scale)


func _nest_dies(t: Thing) -> void:
	game.sfx.play_at("hive_die", t.at + Vector3(0, 1, 0), 6.0)
	game.sfx.stop_hum("nest%d" % t.get_instance_id())
	game.sfx.duck(0.6)
	for i in 4:
		game.later(i * 0.13, func(): game.fx.gib(t.at + Vector3(randf_range(-0.8, 0.8), randf_range(0.5, 2.0), randf_range(-0.8, 0.8)), true, 1.8))
	game.fx.boom(t.at, 7.0, Color(0.75, 0.25, 1.0), 0.5, 1.8)
	game.fx.light(t.at + Vector3(0, 2, 0), Color(0.85, 0.35, 1.0), 9.0, 20.0, 1.0)
	game.player.shake = minf(1.0, game.player.shake + clampf(0.8 - t.at.distance_to(game.player.global_position) / 40.0, 0.0, 0.5))
	if t.body:
		t.body.queue_free()
		t.body = null
	for f: Horde.Foe in game.horde.around(t.at, 6.0):
		if f.kind.st.alien:
			game.horde.hurt(f, 9999.0, "blast", false, (f.pos - t.at).normalized(), 2.0)
	game.missions.nest_down(t)


func tick(dt: float) -> void:
	for i in range(_late.size() - 1, -1, -1):
		_late[i][0] -= dt
		if _late[i][0] <= 0.0:
			var c: Callable = _late[i][1]
			_late.remove_at(i)
			c.call()
	for c: Cars.Car in _burning.duplicate():
		c.burn -= dt
		var hood := c.at * Vector3(0, 1.0, -1.5)
		if randf() < dt * 26.0:
			game.fx.part(Fx.FIRE_A if randf() < 0.5 else Fx.FIRE_B, hood + game.fx.rnd(0.5), Vector3(0, 2.6, 0), Vector2(0.7, 1.4), 0.45, Color(1.0, 0.62, 0.3, 0.9), true)
		if c.burn <= 0.0:
			_car_goes(c)
	for t: Thing in nests:
		t.hurt = maxf(0.0, t.hurt - dt * 6.0)
		if t.alive:
			t.mat.set_shader_parameter("hurt", t.hurt)
			if t.at.distance_to(game.player.global_position) < 40.0:
				game.sfx.hum("nest%d" % t.get_instance_id(), "hive", t.at + Vector3(0, 1, 0), 2.0)
			else:
				game.sfx.stop_hum("nest%d" % t.get_instance_id())
		elif t.dying < 1.0:
			t.dying = minf(1.0, t.dying + dt / 1.6)
			t.mat.set_shader_parameter("hurt", t.hurt)
			t.mat.set_shader_parameter("dying", t.dying)
