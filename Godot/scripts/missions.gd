class_name Missions
extends Node3D
## What there is to do out there. Every wave is one of these, never the same twice running, often with a twist.
## While it lasts things happen on the map: supply pods, looters, meteors, marked enemies.

const LIST := {
	"uplink": {"name": "UPLINK", "say": "Reach the relay and hold it", "icon": "relay", "color": UI.CYAN},
	"purge": {"name": "PURGE", "say": "Destroy every nest", "icon": "nest", "color": UI.VIOLET},
	"rescue": {"name": "RESCUE", "say": "Find the survivors and bring them home", "icon": "person", "color": UI.GREEN},
	"cells": {"name": "LIGHTNING TOWER", "say": "Carry the power cells to the tower", "icon": "cell", "color": UI.CYAN},
	"payload": {"name": "SPECIAL DELIVERY", "say": "Walk the bomb to their nest", "icon": "bomb", "color": UI.AMBER},
	"hunt": {"name": "HUNT", "say": "Three of them are marked. Kill all three", "icon": "skull", "color": UI.RED},
	"siege": {"name": "SIEGE", "say": "The shield is down. Defend the generator", "icon": "yard", "color": UI.RED},
	"lockout": {"name": "LOCKED OUT", "say": "The gates jam behind you. Stay alive", "icon": "yard", "color": UI.RED},
}
const FIRST := ["uplink", "purge", "rescue", "hunt", "uplink", "payload", "cells", "lockout", "purge", "uplink"]
const TWISTS := {
	"fog": ["THICK FOG", "You will hear them first"],
	"blackout": ["BLACKOUT", "No light but your own"],
	"meteors": ["METEOR SHOWER", "Watch for the rings on the ground"],
	"lowgrav": ["LOW GRAVITY", "The wreck is bending it. Jump!"],
	"frenzy": ["FRENZY", "All of them run, but they break easily"],
	"volatile": ["VOLATILE", "Some of them blow up when they die"],
	"skulls": ["HEADHUNTER", "Headshots hit twice as hard, bodies hardly feel it"],
	"giants": ["OVERSIZED", "Bigger, tougher, worth double"],
}
const AFFIX := {
	"armoured": ["ARMOURED", Color(0.75, 0.82, 0.95), "Only headshots and explosions get through"],
	"burning": ["BURNING", Color(1.0, 0.42, 0.10), "Do not let it get close"],
	"charged": ["CHARGED", Color(0.35, 0.80, 1.0), "It throws lightning"],
	"swift": ["SWIFT", Color(0.40, 1.0, 0.45), "Very fast"],
	"brood": ["BROODING", Color(0.85, 0.35, 1.0), "It keeps hatching more"],
	"volatile": ["VOLATILE", Color(1.0, 0.25, 0.20), "Stand back when it dies"],
}
const NAMES := ["THE BUTCHER", "OLD SMOKEY", "BIG MAMA", "THE POSTMAN", "MR. TEETH", "THE JANITOR", "GRANNY KNUCKLES", "THE LANDLORD", "SISTER RUST", "THE DENTIST", "UNCLE GRIM", "THE FOREMAN", "LUCKY SEVEN", "THE UNDERTAKER", "DIRTY HARRIET", "THE MAYOR"]

class Friend:
	var foe: Horde.Foe             # its body: drawn and animated with the crowd
	var hp := 100.0
	var state := "wait"            # wait, follow, ride, down, safe, dead
	var group := 0
	var trail := 0                 # how far along your footsteps it is
	var look := 0.0                # until it looks for a shorter way to you again
	var behind := 0.0              # for how long it has been far behind you
	var bleed := 0.0
	var help := 0.0
	var side := 0.0
	var since := 9.0
	var way := []                  # once it is home: where it is running to, the last one is its place
	var pose := "cower"

class Pod:
	var at := Vector3.ZERO
	var node: Node3D
	var lid: Node3D
	var beam: MeshInstance3D
	var fall := 0.0
	var age := 0.0
	var open := 0.0                # 0..1 being opened
	var done := false

class Rock:
	var at := Vector3.ZERO
	var from := Vector3.ZERO
	var left := 2.0
	var total := 2.0
	var cores := 0
	var ring := 0.0

var game: Node
var world: World
var id := "uplink"
var twist := ""
var active := false
var sites: Array[Vector3] = []
var done := 0
var need := 0
var clock := 0.0
var note := ""                     # what the top of the screen says
var _bag: Array = []
var _planned := 0
var _last_twist := ""
var _twist_ago := 1
var _spawn_wait := 0.0
var _recycle_wait := 0.0
var _budget := 0
var _pack_wait := {}

var friends: Array[Friend] = []
var found := 0                     # people who are out there in this mission
var _steps: PackedVector3Array = []    # where you have walked
var elites: Array[Horde.Foe] = []
var _elite_wait := {}
var _names: Array = []

var tower: Node3D
var tower_mat: ShaderMaterial
var cells: Array = []                  # {at, node, taken, home}
var _charge := -1.0
var _pulse := 0.0

var mule: Node3D
var mule_mat: ShaderMaterial
var path := PackedVector3Array()
var _path_len := PackedFloat32Array()
var gone := 0.0                        # metres driven
var moving := false
var _fuse := -1.0
var _beep := 0.0
var _mule_dir := Vector3.FORWARD

var pods: Array[Pod] = []
var rocks: Array[Rock] = []
var looter: Horde.Foe
var _looter_left := 0.0
var _event_wait := 40.0
var _last_event := ""
var _meteor_wait := 3.0
var _rock_mm: MultiMesh
var _ring_mm: MultiMesh
var _bars: Array[StaticBody3D] = []    # the shut gates
var _shut := false
var _people: Array[Horde.Foe] = []     # everybody you have brought home, in the Yard
var _new := {}                         # those of them who have only just come in -> where they are running to
var _astar := AStarGrid2D.new()


func setup(g: Node) -> void:
	game = g
	world = g.world
	_make_paths()
	tower = Props.make("pylon", "gadgets", true)
	tower_mat = tower.get_meta("mat")
	add_child(tower)
	mule = Props.make("mule", "gadgets", true)
	mule_mat = mule.get_meta("mat")
	mule_mat.set_shader_parameter("glow_power", 1.6)
	add_child(mule)
	for n: Node3D in [tower, mule]:
		n.hide()
	# Meteors and their warning rings: one draw call each
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 10
	ball.rings = 6
	_rock_mm = _many(ball, 12, Props.plain(Color(0.10, 0.08, 0.08), Color(1.0, 0.45, 0.15), 2.2))
	var disc := PlaneMesh.new()
	disc.size = Vector2(2, 2)
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/ring.gdshader")
	_ring_mm = _many(disc, 16, rm, true)
	for q: Array in world.data.gates:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.2, 9.0, 12.0) if absf(q[0]) > 1.0 else Vector3(12.0, 9.0, 1.2)
		cs.shape = box
		b.add_child(cs)
		b.collision_layer = 0
		b.collision_mask = 0
		add_child(b)
		b.global_position = Vector3(q[0], 3.5, q[2])
		_bars.append(b)


func _many(mesh: Mesh, n: int, m: Material, custom := false) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.use_colors = custom
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-300, -40, -300), Vector3(600, 260, 600))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm


# ---------------------------------------------------------------- what comes next

## Decided as soon as you are back in the Yard, so that you can shop for it.
func plan(wave: int) -> void:
	sites.clear()
	var boss := wave % 5 == 0
	var was := id
	if boss:
		id = "uplink"
	elif game.progress.best_wave < 5 and wave <= 5:
		id = FIRST[wave - 1]                  # the first time through they come in an order that teaches
	else:
		if _bag.is_empty():
			_bag = ["purge", "rescue", "cells", "payload", "hunt", "lockout", "uplink"]
			if wave >= 4:
				_bag.append("siege")
			_bag.shuffle()
		# Never the same twice running, and no relay right before a boss, who always fights over one
		var i := _bag.find_custom(func(k): return k != was and (k != "uplink" or wave % 5 != 4))
		_planned += 1
		if _planned == 2 and wave >= 4 and not game.progress.seen.has("siege") and was != "siege":
			i = _bag.find("siege")                # the first one does not keep you waiting
		id = _bag.pop_at(i) if i >= 0 else ["purge", "rescue", "cells", "payload", "hunt", "lockout"].filter(func(k): return k != was).pick_random()
	# A twist about every other wave, from the fourth on
	twist = ""
	_twist_ago += 1
	if wave >= 4 and not boss and (_twist_ago >= 3 or randf() < 0.55):
		var can: Array = TWISTS.keys().filter(func(k): return k != _last_twist)
		if world.weather.now == 2:
			can.erase("fog")
		if id == "hunt":
			can.erase("giants")
		twist = can[randi() % can.size()]
		_last_twist = twist
		_twist_ago = 0
	_place()


## This one, now: a run you take up again, or a test.
func force(which: String, with := "") -> void:
	id = which
	twist = with
	sites.clear()
	_place()


## Where it happens.
func _place() -> void:
	var w: int = game.wave
	var r := _relay_spots()
	match id:
		"purge":
			var mid: Vector3 = r[randi() % r.size()]
			for tries in 3:
				if mid.distance_to(game.player.global_position) > 100.0:
					break
				mid = r[randi() % r.size()]
			need = clampi(3 + int(w / 6.0), 3, 5)
			sites = _spread(mid, need, 34.0, 105.0, 2.1)
		"rescue":
			need = 0
			sites = _spread(_far_anchor(62.0, 105.0 if w < 8 else 130.0), 3, 50.0, 130.0, 1.4, 150.0 if w < 8 else 180.0)
		"cells":
			var i: int = game.relay_index
			sites = [_clear_spot(_relay(i), 6.0, 16.0, 1.9)]
			need = 3 if w < 6 else 4
			for k in need:
				var a := TAU * k / need + randf_range(-0.4, 0.4)
				var c := sites[0] + Vector3(cos(a), 0, sin(a)) * randf_range(30.0, 50.0)
				sites.append(_clear_spot(c, 0.0, 16.0, 1.0))
		"payload":
			var best := PackedVector3Array()
			r.shuffle()
			for p: Vector3 in r:
				var to := _clear_spot(p, 7.0, 20.0, 1.9)
				var g: Vector3 = game._gate_towards(to)
				var q := route(g * 1.42, to)
				if q.size() > 3 and _length(q) > 95.0 and _length(q) < 230.0:
					best = q
					break
			if best.is_empty():
				id = "purge"
				_place()
				return
			_set_path(best)
			sites = [path[0], path[path.size() - 1]]
			need = 1
		"hunt":
			need = 3
			sites = _spread(_far_anchor(80.0, 150.0), 3, 55.0, 190.0, 1.4)
		"siege":
			need = int(minf(62.0 + 2.5 * w, 110.0))
			sites = [Vector3(0, 0.35, 0)]
			twist = "" if twist in ["lowgrav", "meteors"] else twist
		"lockout":
			need = int(minf(70.0 + 2.5 * w, 105.0))
			sites = [game._gate_towards(Vector3(randf_range(-9, 9), 0, randf_range(-9, 9))) * 1.6]
		_:
			need = 1
			sites = [game.relay_pos]


func _relay(i: int) -> Vector3:
	var q: Array = world.data.relays[i]
	return Vector3(q[0], q[1], q[2])


func _relay_spots() -> Array:
	return range(world.data.relays.size()).map(_relay)


func _far_anchor(near: float, far: float) -> Vector3:
	var can := world.anchors.filter(func(a): return a.length() > near and a.length() < far)
	return can[randi() % can.size()]


## A few clear places around `mid`, not too close to each other, nearest to the Yard first.
func _spread(mid: Vector3, n: int, apart: float, far: float, r: float, rim := 1e9) -> Array[Vector3]:
	var out: Array[Vector3] = [_clear_spot(mid, 0.0, 22.0, r)]
	var can := world.anchors.filter(func(a): return a.distance_to(mid) < far and a.length() > 52.0 and a.length() < rim)
	can.shuffle()
	for relax in 4:
		for a: Vector3 in can:
			if out.size() >= n:
				break
			if out.all(func(o): return o.distance_to(a) > apart * (1.0 - relax * 0.22)):
				var p := _clear_spot(a, 0.0, 16.0, r)
				if p != Vector3.INF:
					out.append(p)
	out.sort_custom(func(a, b): return a.length() < b.length())
	return out


## Level ground with nothing on it for r metres around.
func _clear_spot(about: Vector3, near: float, far: float, r: float) -> Vector3:
	var c := _cell(about)
	var fall_back := Vector3(c.x * 2 - 255, 0, c.y * 2 - 255)      # always somewhere you can walk to
	fall_back.y = world.height(fall_back.x, fall_back.z)
	for i in 90:
		var a := randf() * TAU
		var d := randf_range(near, near + (far - near) * minf(1.0, 0.25 + i / 60.0))
		var p := Vector3(about.x + cos(a) * d, 0, about.z + sin(a) * d)
		if absf(p.x) < 36.0 and absf(p.z) < 36.0 or absf(p.x) > 236.0 or absf(p.z) > 236.0 or not world.can_stand(p.x, p.z):
			continue
		p.y = world.height(p.x, p.z)
		if p.y > world.ground(p.x, p.z) + 0.35 or world.room[int((p.z + 256.0) * 0.5) * 256 + int((p.x + 256.0) * 0.5)] < 3:
			continue
		var ok := true
		for k in 8:
			for q: float in [0.55, 1.0]:
				var x := p.x + cos(TAU * k / 8.0) * r * q
				var z := p.z + sin(TAU * k / 8.0) * r * q
				if not world.can_stand(x, z) or absf(world.height(x, z) - p.y) > 0.40:
					ok = false
					break
			if not ok:
				break
		if ok:
			return p
	return fall_back


## The first place to go, for the sign over the gate.
func first() -> Vector3:
	return game.relay_pos if id == "uplink" or sites.is_empty() else sites[0]


func title() -> String:
	return str(LIST[id].name) if id != "uplink" else game.relay_name


func color() -> Color:
	return LIST[id].color


# ---------------------------------------------------------------- driving routes

func _make_paths() -> void:
	_astar.region = Rect2i(0, 0, 256, 256)
	_astar.cell_size = Vector2(2, 2)
	_astar.offset = Vector2(-255, -255)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	for i in 65536:
		var room: int = world.room[i]
		if room < 3:
			_astar.set_point_solid(Vector2i(i % 256, i / 256))
		elif room < 7:
			_astar.set_point_weight_scale(Vector2i(i % 256, i / 256), 1.0 + (7 - room) * 0.35)


func _cell(p: Vector3) -> Vector2i:
	var c := Vector2i(clampi(int((p.x + 256.0) * 0.5), 0, 255), clampi(int((p.z + 256.0) * 0.5), 0, 255))
	for r in 9:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := c + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and _astar.region.has_point(q) and not _astar.is_point_solid(q):
					return q
	return c


## A smooth way for something on wheels from a to b; empty if there is none.
func route(a: Vector3, b: Vector3) -> PackedVector3Array:
	var pts := _astar.get_point_path(_cell(a), _cell(b))
	var out := PackedVector3Array()
	if pts.size() < 2:
		return out
	# Round the corners off, twice
	for n in 2:
		var q := PackedVector2Array([pts[0]])
		for i in range(1, pts.size() - 1):
			q.append((pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) * 0.25)
		q.append(pts[pts.size() - 1])
		pts = q
	for p in pts:
		out.append(Vector3(p.x, world.ground(p.x, p.y), p.y))
	return out


func _length(p: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, p.size()):
		l += p[i].distance_to(p[i - 1])
	return l


func _set_path(p: PackedVector3Array) -> void:
	path = p
	_path_len = PackedFloat32Array([0.0])
	for i in range(1, p.size()):
		_path_len.append(_path_len[i - 1] + p[i].distance_to(p[i - 1]))


func _along(d: float) -> Vector3:
	var i := clampi(_path_len.bsearch(d), 1, path.size() - 1)
	var k := inverse_lerp(_path_len[i - 1], _path_len[i], d)
	return path[i - 1].lerp(path[i], clampf(k, 0.0, 1.0))


# ---------------------------------------------------------------- a wave

func begin() -> void:
	active = true
	for p: Horde.Foe in _new:
		p.play(p.kind.clips.rest)
		p.speed_mul = 1.0
	_new.clear()
	done = 0
	clock = 0.0
	note = ""
	_spawn_wait = 6.0
	_budget = int(game.plan.total * 1.7)
	_event_wait = randf_range(26.0, 40.0) if game.wave > 1 else 9999.0
	next_event = ""
	_meteor_wait = 6.0
	_steps.clear()
	_charge = -1.0
	_fuse = -1.0
	gone = 0.0
	_pack_wait.clear()
	_apply_twist(true)
	game.jobs.start_wave()
	game.medals.start_wave()
	var hp: float = game.horde.hp_scale
	match id:
		"purge":
			for p in sites:
				game.things.nest(p, 620.0 * hp)
			_crate(sites[mini(1, sites.size() - 1)])
		"rescue":
			_free.resize(sites.size())
			_free.fill(0.0)
			_siege = 0
			var each := 2 if game.wave < 8 else 3
			for i in sites.size():
				for k in each:
					var a := TAU * k / each + i
					_add_friend(sites[i] + Vector3(cos(a), 0, sin(a)) * (0.9 if each == 2 else 1.15), i)
			need = friends.size()
			_came = 0
			_crate(sites[0])
		"cells":
			tower.show()
			tower.global_position = sites[0]
			tower.rotation.y = randf() * TAU
			tower_mat.set_shader_parameter("glow_power", 0.5)
			game.relay_pos = sites[0]
			game.relay_body.global_position = sites[0]
			game.relay_body.collision_layer = 1
			_crate(sites[0])
			for i in range(1, sites.size()):
				var n := Props.make("cell")
				(n.get_meta("mat") as ShaderMaterial).set_shader_parameter("glow_power", 1.3)
				add_child(n)
				n.global_position = sites[i]
				cells.append({"at": sites[i], "node": n, "taken": false, "in": -1})
		"payload":
			mule.show()
			game.things.nest(sites[1], 1e9)
			game.relay_pos = path[0]
			_place_mule(0.0)
		"hunt":
			_names = NAMES.duplicate()
			_names.shuffle()
			var a := AFFIX.keys()
			a.shuffle()
			_crate(sites[0])
			for i in sites.size():
				var kind: String = ["walker", "bloater", "runner"][i] if game.wave < 6 else (["brute", "stalker", "bloater"][i] if game.wave < 12 else ["brute", "stalker", "brute"][i])
				var f := elite(kind, sites[i], a[i])
				f.wander = true
		"siege":
			_siege_begins()
		"lockout":
			pass
	game.things.stock(_busy_places())


func _nearest(a: Array) -> Vector3:
	var me: Vector3 = game.player.global_position
	var best := me
	var bd := 1e9
	for q: Vector3 in a:
		if q.distance_to(me) < bd:
			bd = q.distance_to(me)
			best = q
	return best


func _busy_places() -> Array:
	if id == "payload":
		var o := []
		for i in range(0, path.size(), 9):
			o.append(path[i])
		return o
	return sites.duplicate() if id != "uplink" else [game.relay_pos, game.relay_pos, first().lerp(Vector3.ZERO, 0.4)]


func _crate(at: Vector3) -> void:
	var p := _clear_spot(at, 3.2, 9.0, 0.7)
	game.crate.show()
	game.crate.global_position = p
	game.crate_wait = 0.0


## The wave is over, one way or the other; `keep`: somebody is still following you home.
func over(keep := false) -> void:
	active = false
	game.jobs.stop()
	if not keep:
		_clear_up()


func _clear_up() -> void:
	for f in friends:
		if f.state == "safe" and game.player.alive:
			_new[f.foe] = f.way          # from now on they live here
			_people.append(f.foe)
		else:
			game.horde.friends.erase(f.foe)
	friends.clear()
	found = 0
	for c: Dictionary in cells:
		c.node.queue_free()
	cells.clear()
	_carry(false)
	tower.hide()
	mule.hide()
	game.sfx.stop_hum("mule")
	for p in pods:
		_drop_pod(p)
	pods.clear()
	rocks.clear()
	_warnings.clear()
	elites.clear()
	looter = null
	_gates(false)


func clear() -> void:
	active = false
	if game.siege:
		game.siege = false
		game.horde.open_yard(false)
		for s in world.shields:
			s.set_shader_parameter("down", 0.0)
	_clear_up()
	_apply_twist(false)
	twist = ""
	game.things.clear()
	game.blaze.clear()
	game.titan.clear()
	home([])


func _apply_twist(on: bool) -> void:
	var t := twist if on else ""
	world.weather.twist(t)
	game.player.lightness = 0.42 if t == "lowgrav" else 1.0


func tick(dt: float) -> void:
	if not friends.is_empty():
		_remember_steps()            # also on the run home: they come along your footsteps
		for f in friends:
			_live(f, dt)
		_greet(dt)
		if game.phase == game.Phase.FALLBACK:
			game.relay_up = _count(["follow"]) > 0
	_breathe(dt)
	_fly_pods(dt)
	_fall_rocks(dt)
	_tend_elites(dt)
	if not active:
		if mule.visible:
			game.sfx.stop_hum("mule")
		return
	clock += dt
	game.jobs.tick(dt)
	if twist == "meteors":
		_meteor_wait -= dt
		if _meteor_wait <= 0.0:
			_meteor_wait = randf_range(1.6, 4.2)
			var p: Vector3 = game._spot(game.player.global_position + game.player.velocity * 1.2, 0.0 if randf() < 0.35 else 6.0, 26.0)
			if p != Vector3.INF:
				meteor(p, 1 if randf() < 0.10 else 0)
	_events(dt)
	if game.phase != game.Phase.MISSION:
		return
	game._supplies(dt)
	match id:
		"purge": _purge(dt)
		"rescue": _rescue(dt)
		"cells": _cells(dt)
		"payload": _payload(dt)
		"hunt": _hunt(dt)
		"lockout": _lockout(dt)
		"siege": _defend(dt)


## Keeps them coming, from out of sight, near where you are. k: how hard, 0..1; share: how many go for the objective.
func _press(dt: float, k: float, share := 0.0, about := Vector3.INF) -> void:
	_recycle_wait -= dt
	if _recycle_wait <= 0.0:
		_recycle_wait = 1.5
		game.horde.recycle(game.player.global_position, 92.0)
	_spawn_wait -= dt
	if _spawn_wait > 0.0:
		return
	_spawn_wait = randf_range(2.0, 3.6)
	var h: Horde = game.horde
	var want: float = float(game.plan.floor) * lerpf(0.55, 1.2, clampf(k, 0.0, 1.0)) * (0.62 if twist == "giants" else 1.0) * (0.5 if _budget <= 0 else 1.0) * float(game.titan.room())
	var room := int(minf(want, h.cap * 0.82)) - h.alive_count
	if room <= 0:
		return
	var n := mini(clampi(int(ceil(room * 0.55)), 2, 16), h.cap - h.alive_count)
	_budget -= n
	var at: Vector3 = game.player.global_position if about == Vector3.INF else about
	if n > 8:
		game._pack(n / 2, at, 26.0, 58.0, share)
		n -= n / 2
	game._pack(n, at, 26.0, 62.0, share)


## Called for everything that steps out: this is where a twist changes it.
func change(f: Horde.Foe) -> void:
	match twist:
		"frenzy":
			if float(f.kind.st.mass) < 5.0:
				f.speed = maxf(f.speed, randf_range(3.8, 5.6))
				f.hp *= 0.55
				f.max_hp *= 0.55
		"giants":
			if not Horde.BOSSES.has(f.who()) and f.elite == "":
				f.size *= 1.36
				f.hp *= 1.8
				f.max_hp *= 1.8
				f.damage *= 1.2


func _win() -> void:
	game.sfx.play("relay_done", 0.0, 0.0)
	game.run.missions = int(game.run.get("missions", 0)) + 1
	game._fall_back(true)


# ---------------------------------------------------------------- purge

func _purge(dt: float) -> void:
	note = "NESTS  %d / %d" % [done, need]
	_press(dt, 0.25 + clock / 160.0 + 0.3 * done / need)
	var p: Vector3 = game.player.global_position
	for t: Things.Thing in game.things.nests:
		if not t.alive:
			continue
		var d := t.at.distance_to(p)
		if d > 52.0:
			continue
		t.wait -= dt
		if t.wait <= 0.0:
			t.wait = randf_range(4.2, 6.5)
			var n := mini(2 + int(game.wave / 4.0), 6)
			for i in n:
				if game.horde.alive_count < game.horde.cap:
					var a := randf() * TAU
					var q := t.at + Vector3(cos(a), 0, sin(a)) * 2.1
					var f: Horde.Foe = game.horde.spawn("skitter", q)
					f.alerted = true
					change(f)
					game.fx.rise(q, true)
			if game.wave >= 5 and d < 34.0 and d > 5.0 and game.player.alive:
				_spit(t)
	if done >= need:
		_win()


func _spit(t: Things.Thing) -> void:
	var from := t.at + Vector3(0, 2.1, 0)
	var aim: Vector3 = game.player.global_position + Vector3(0, 1.0, 0) + game.player.velocity * 0.4
	for i in 3:
		var dir := (aim - from).normalized().rotated(Vector3.UP, (i - 1) * 0.14)
		game.horde.bolts.append({"pos": from + dir * 1.2, "vel": dir * 14.0, "life": 5.0, "damage": 11.0 * game.horde.damage_scale, "seek": 0.0, "color": Color(0.95, 0.35, 1.0), "size": 0.95})
	game.sfx.play_at("plasma", from, 2.0)


func nest_down(_t: Things.Thing) -> void:
	if id == "purge" and active:
		done += 1
		game.hud.points("NEST DESTROYED", UI.VIOLET)
		game.give_xp(40 + 12 * game.wave)
		var pay := int((25 + 8 * game.wave) * float(game.progress.mods.scrap))
		game.progress.scrap += pay
		game.run.scrap += pay
		if done < need:
			game.hud.banner("%d TO GO" % (need - done), "", UI.VIOLET, 1.6)
			_crate(_nearest(game.things.nests.filter(func(t): return t.alive).map(func(t): return t.at)))


# ---------------------------------------------------------------- survivors

const BLEED := 24.0                # how long somebody who has fallen holds out
const LIFT := 1.0                  # how long you have to stand next to them
const LIFT_R := 3.2
const HOME := 24.5                 # inside these walls they are safe

func _add_friend(at: Vector3, group: int) -> void:
	found += 1
	var f := Friend.new()
	var p := Vector3(at.x, world.height(at.x, at.z), at.z)
	f.foe = game.horde.person(p, randf() * TAU, "cower" if randf() < 0.55 else "wave")
	f.pose = "cower"
	f.group = group
	f.hp = _tough()
	f.side = randf_range(-1.0, 1.0)
	friends.append(f)


func _tough() -> float:
	return 130.0 + 11.0 * game.wave


func _remember_steps() -> void:
	var p: Vector3 = game.player.global_position
	if _steps.is_empty() or _steps[_steps.size() - 1].distance_squared_to(p) > 1.4:
		_steps.append(p)


func _count(states: Array) -> int:
	return friends.reduce(func(n, f): return n + (1 if f.state in states else 0), 0)


func following() -> int:
	return _count(["follow", "down", "ride"])


var _free: Array[float] = []       # how far you are with getting each group out, 0..1
var _siege := 0                    # bits: the groups whose attackers have come
var _came := 0                     # how many have just come through the gate
var _came_wait := 0.0

func _rescue(dt: float) -> void:
	var here: Vector3 = game.player.global_position
	var near := 1e9
	for i in sites.size():
		if not friends.any(func(f): return f.group == i and f.state == "wait"):
			continue
		var d := sites[i].distance_to(here)
		near = minf(near, d)
		if d < 46.0 and _siege & (1 << i) == 0:
			# Whoever is still out here has company
			_siege |= 1 << i
			var n := 6 + int(game.wave * 0.8)
			game._pack(n / 2, sites[i], 7.0, 26.0, 0.0)
			game._pack(n - n / 2, sites[i], 7.0, 26.0, 0.0)
			if _siege == 1 << i:
				game.hud.banner("THEY ARE SURROUNDED", "Fight your way in, then stand in the green ring", UI.GREEN, 3.0)
		var was := _free[i]
		_free[i] = clampf(was + (dt / 2.4 if d < 4.5 and game.player.alive else -dt * 0.5), 0.0, 1.0)
		if was <= 0.0 and _free[i] > 0.0:
			game.sfx.play("crate_open", -6.0, 0.0)
		if _free[i] >= 1.0:
			_join(i)
	var waiting := _count(["wait"])
	var along := following()
	var fallen := _count(["down"])
	if fallen > 0:
		note = "HELP THEM UP!  STAND NEXT TO THEM"
	elif along > 0:
		note = "TAKE THEM HOME, OR GET THE OTHERS FIRST"
	elif near < 46.0:
		note = "STAND IN THE GREEN RING TO GET THEM OUT"
	else:
		note = "%s OUT THERE.  FOLLOW THE GREEN MARKERS" % ("%d PEOPLE" % waiting if waiting > 1 else "ONE PERSON")
	_press(dt, 0.2 + clock / 170.0 + 0.25 * along / maxi(1, need), minf(0.6, 0.32 + 0.012 * game.wave) if along > 0 else 0.0)
	game.relay_up = _count(["follow"]) > 0
	# A flare over everybody who is still waiting
	_pulse -= dt
	if _pulse <= 0.0:
		_pulse = 0.35
		for i in sites.size():
			if friends.any(func(f): return f.group == i and f.state == "wait") and sites[i].distance_to(game.player.global_position) < 140.0:
				game.fx.part(Fx.SMOKE_A, sites[i] + Vector3(0, 0.3, 0), Vector3(0.3, 2.6, 0.1), Vector2(0.5, 3.2), 3.4, Color(1.0, 0.24, 0.16, 0.55))
				game.fx.part(Fx.GLOW, sites[i] + Vector3(0, 0.3, 0), Vector3.ZERO, Vector2(1.8, 2.4), 0.45, Color(1.0, 0.25, 0.12, 0.8), true)
	if waiting > 0:
		return
	if along == 0:
		if _count(["safe"]) == 0:
			game.hud.banner("NOBODY LEFT TO SAVE", "Get yourself home", UI.RED, 2.6, true)
			game._fall_back(false)
		else:
			_well_done()
			game.all_home()
	elif fallen == 0:
		_well_done()
		game._fall_back(true)


## Whoever comes through the gate together is announced together.
func _greet(dt: float) -> void:
	if _came == 0:
		return
	_came_wait -= dt
	if _came_wait <= 0.0 and game.phase == game.Phase.MISSION:
		_came = 0
		var out := _count(["wait"])
		game.sfx.play("win", -5.0, 0.0)
		game.hud.banner("%d SAFE" % _count(["safe"]), "%d still out there" % out if out > 0 else "", UI.GREEN, 2.6, true)
		game.progress.save()             # they stay saved, whatever happens to you


func _well_done() -> void:
	game.sfx.play("relay_done", 0.0, 0.0)
	game.run.missions = int(game.run.get("missions", 0)) + 1


## A place in the back of the truck
func _seat(f: Friend) -> Vector3:
	var i := 0
	for q in friends:
		if q == f:
			break
		if q.state == "ride":
			i += 1
	return Vector3(-0.42 if i % 2 == 0 else 0.42, 0.96, 1.05 + 0.85 * int(i / 2.0))


## They get up and come with you.
func _join(group: int) -> void:
	var n := 0
	for o in friends:
		if o.group == group and o.state == "wait":
			o.state = "follow"
			o.trail = _steps.size()
			n += 1
	var rest := sites.filter(func(q): return friends.any(func(o): return o.state == "wait" and sites[o.group] == q))
	if not rest.is_empty():
		_crate(_nearest(rest))
	game.hud.banner("%d WITH YOU" % following(), "They run where you run. Any gate will do", UI.GREEN, 2.8, true)
	game.sfx.play("job", 0.0, 0.0)
	game.give_xp(25 * n)


## Nothing in the way for somebody on foot?
func _open_way(a: Vector3, b: Vector3) -> bool:
	var to := Vector2(b.x - a.x, b.z - a.z)
	var n := int(to.length() / 1.2) + 1
	var was: float = world.height(a.x, a.z)
	for i in range(1, n + 1):
		var x := a.x + to.x * i / n
		var z := a.z + to.y * i / n
		var h: float = world.height(x, z)
		if absf(h - was) > 0.8 or not world.can_stand(x, z):
			return false
		was = h
	return true


## The latest of your footsteps it can reach in a straight line: nobody runs your circles after you
func _shorten(f: Friend) -> void:
	var k := _steps.size() - 1
	for tries in 7:
		if k <= f.trail:
			return
		if _steps[k].distance_squared_to(f.foe.pos) < 780.0 and _open_way(f.foe.pos, _steps[k]):
			f.trail = k
			return
		k -= 2 + 3 * tries


func _in_sight(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(p) < 75.0 and cam.is_position_in_frustum(p + Vector3(0, 1.0, 0))


## Nobody gets lost: whoever fell far behind, and is out of your sight, turns up a few steps behind you.
func _catch_up(f: Friend) -> void:
	if _in_sight(f.foe.pos):
		return
	var me: Vector3 = game.player.global_position
	for k in range(_steps.size() - 1, maxi(-1, _steps.size() - 90), -1):
		var q := _steps[k]
		var d := q.distance_to(me)
		if d > 11.0 and d < 27.0 and not _in_sight(q):
			f.foe.pos = Vector3(q.x, game.horde.smooth_height(q.x, q.z), q.z)
			f.trail = k
			f.behind = 0.0
			return


## Through the gate: this one is safe, whatever happens now.
func _arrive(f: Friend) -> void:
	f.state = "safe"
	f.since = 0.0
	f.foe.cool = 0.0
	f.way = [_corner(f.foe.pos)]
	_came += 1
	_came_wait = 0.9
	game.progress.rescued += 1
	game.run.rescued = int(game.run.get("rescued", 0)) + 1
	game.progress.recalc()
	game.hud.points("SAFE", UI.GREEN)
	game.give_xp(30)


## Somewhere to stand in the Yard, not far from here and out of everybody's way
func _corner(from: Vector3) -> Vector3:
	var taken := friends.filter(func(o): return o.state == "safe" and not o.way.is_empty()).map(func(o): return o.way[-1]) + _people.map(func(p): return p.pos)
	for tries in 90:
		var a := atan2(-from.z, -from.x) + randf_range(-1.3, 1.3)
		var p := from + Vector3(cos(a), 0, sin(a)) * randf_range(5.0, 12.0 + tries * 0.15)
		if absf(p.x) < 21.0 and absf(p.z) < 21.0 and absf(p.x) > 3.4 and absf(p.z) > 3.4 and _level(p.x, p.z) and taken.all(func(o): return o.distance_to(p) > 1.5) and _open_way(from, p):
			return Vector3(p.x, world.height(p.x, p.z), p.z)
	return from


## The wave is over. Whoever is still behind you comes in after you, and everybody you saved is counted.
func come_in() -> int:
	var n := 0
	for f in friends:
		if f.state == "safe":
			n += 1
		elif f.state == "ride" or f.state in ["follow", "down"] and f.foe.pos.distance_to(game.player.global_position) < 60.0:
			n += 1
			var b := f.foe
			if f.state == "ride":
				b.pos = game.truck.global_transform * Vector3(2.2 * signf(f.side + 0.01), 0, 1.0)
			b.pos.y = game.horde.smooth_height(b.pos.x, b.pos.z)
			var inside := absf(b.pos.x) < HOME and absf(b.pos.z) < HOME
			var gate: Vector3 = game._gate_towards(b.pos) * 0.74
			_arrive(f)
			if not inside:
				f.way = [game._gate_towards(b.pos) * 1.12, gate, _corner(gate)]
	_came = 0
	return n


## On the way to a place in the Yard, and glad to be there
func _walk_in(b: Horde.Foe, way: Array, dt: float) -> void:
	if way.is_empty():
		b.speed_mul = 1.0
		if b.cool > 0.0:
			b.cool -= dt
			if b.cool <= 0.0:
				b.play(b.kind.clips.rest)
		return
	var to: Vector3 = way[0] - b.pos
	to.y = 0.0
	if to.length() < (0.5 if way.size() == 1 else 1.6):
		way.pop_front()
		if way.is_empty():
			b.cool = randf_range(3.0, 5.0)
			b.play(b.kind.clips.cheer)
		return
	var sp := 4.8 if way.size() == 1 else 8.5
	b.pos += to.normalized() * sp * dt
	b.yaw = lerp_angle(b.yaw, atan2(to.x, to.z), minf(1.0, dt * 9.0))
	b.play(b.kind.clips.run)
	b.speed_mul = clampf(sp / float(b.kind.clips.run.speed), 0.6, 1.7)
	_settle(b, dt)


## One survivor, every frame: waiting, running after you, down and bleeding, or home.
func _live(f: Friend, dt: float) -> void:
	var b := f.foe
	var me: Vector3 = game.player.global_position
	var d := b.pos.distance_to(me)
	b.frame += b.rate * dt * (b.speed_mul if b.clip.loop else 1.0)
	b.mixing = maxf(0.0, b.mixing - dt * 7.0)
	b.flash = maxf(0.0, b.flash - dt * 6.0)
	b.vel = Vector3.ZERO
	f.since += dt
	match f.state:
		"wait":
			if d < 24.0 and b.clip != b.kind.clips.wave:
				b.play(b.kind.clips.wave)
			if d < 30.0:
				game.horde._turn(b, me, dt * 6.0)
		"ride":
			var t: Truck = game.truck
			if not t.driven or not t.alive or (absf(t.global_position.x) < HOME - 4.0 and absf(t.global_position.z) < HOME - 4.0):
				f.state = "follow"
				b.pos = t.global_transform * Vector3(2.2 * signf(f.side + 0.01), 0, 1.0)
				f.trail = maxi(0, _steps.size() - 1)
				return
			b.pos = t.lean.global_transform * _seat(f)
			b.yaw = t.rotation.y + PI + (0.5 if f.side > 0.0 else -0.5)
			b.play(b.kind.clips.cower)
		"follow":
			if absf(b.pos.x) < HOME and absf(b.pos.z) < HOME and b.pos.y < 1.0 and not game.siege and world.can_stand(b.pos.x, b.pos.z):
				_arrive(f)
				return
			if game.player.ride == game.truck and absf(game.truck.speed) < 9.0 and d < 6.5 and not game.player.in_yard and _count(["ride"]) < 4:
				f.state = "ride"
				game.sfx.play_at("jump", b.pos, 3.0)
				game.hud.points("ON BOARD", UI.GREEN)
				return
			if f.since > 5.0:
				f.hp = minf(_tough(), f.hp + 14.0 * dt)
			var last := _steps.size() - 1
			var goal := me
			if d < 7.0 or last < 0:
				f.trail = last                  # right with you: wherever you ran before does not matter any more
				f.behind = 0.0
			else:
				f.trail = clampi(f.trail, 0, last)
				f.look -= dt
				if f.look <= 0.0:
					f.look = randf_range(0.25, 0.4)
					_shorten(f)
				if Vector2(_steps[f.trail].x - b.pos.x, _steps[f.trail].z - b.pos.z).length() < 1.5:
					f.trail = mini(f.trail + 1, last)
				goal = _steps[f.trail]
				f.behind = f.behind + dt if d > 30.0 else 0.0
				if f.behind > 1.0:
					f.behind = 0.5
					_catch_up(f)
			var stop := 2.6 + 1.3 * absf(f.side)
			var to := goal - b.pos
			to.y = 0.0
			if d > stop:
				_run(f, to, clampf(5.2 + (d - 5.0) * 0.55, 3.4, 12.5), 0.9 if d < 12.0 else 0.25, dt)
			elif d < 1.9 and game.player.ride == null:
				_make_room(f, me, dt)
			else:
				b.play(b.kind.clips.idle)
				b.speed_mul = 1.0
				game.horde._turn(b, b.pos - (me - b.pos), dt * 2.0)
			_settle(b, dt)
		"down":
			f.bleed -= dt
			if d < (LIFT_R if game.player.ride == null else 5.0) and game.player.alive:
				f.help += dt
				if f.help > LIFT:
					f.state = "follow"
					f.hp = _tough() * 0.6
					f.since = 0.0
					f.help = 0.0
					f.trail = maxi(0, _steps.size() - 1)
					b.play(b.kind.clips.idle)
					game.sfx.play("heal")
					game.hud.points("BACK ON THEIR FEET", UI.GREEN)
			else:
				f.help = maxf(0.0, f.help - dt)
			if f.bleed <= 0.0:
				f.state = "dead"
				game.hud.banner("YOU LOST ONE", "%d still with you" % following() if following() > 0 else "", UI.RED, 2.2, true)
				game.sfx.play("relay_hurt", 0.0, 0.0)
		"safe":
			_walk_in(b, f.way, dt)
		"dead":
			b.dissolve = minf(1.0, b.dissolve + dt * 0.25)


func _run(f: Friend, to: Vector3, sp: float, weave: float, dt: float) -> void:
	var b := f.foe
	var side := Vector3(to.z, 0, -to.x).normalized() * f.side * weave
	var v := (to.normalized() + side * 0.35).normalized() * sp
	for o in friends:
		if o != f and o.foe.pos.distance_squared_to(b.pos) < 1.0:
			v += (b.pos - o.foe.pos) * 2.0
	b.pos += v * dt
	b.vel = v
	b.yaw = lerp_angle(b.yaw, atan2(v.x, v.z), minf(1.0, dt * 9.0))
	b.play(b.kind.clips.run)
	b.speed_mul = clampf(sp / float(b.kind.clips.run.speed), 0.6, 1.7)


## Nobody stands in your face: a step or two out of the way
func _make_room(f: Friend, me: Vector3, dt: float) -> void:
	var b := f.foe
	var out := Vector3(b.pos.x - me.x, 0, b.pos.z - me.z)
	out = out.normalized() if out.length() > 0.05 else Vector3(cos(f.side * 9.0), 0, sin(f.side * 9.0))
	for turn: float in [0.0, 1.1, -1.1, 2.2, -2.2]:
		var v := out.rotated(Vector3.UP, turn)
		var p := b.pos + v * 0.7
		if world.can_stand(p.x, p.z) and absf(world.height(p.x, p.z) - world.height(b.pos.x, b.pos.z)) < 0.6:
			b.pos += v * 4.2 * dt
			b.play(b.kind.clips.run)
			b.speed_mul = 0.8
			b.yaw = lerp_angle(b.yaw, atan2(v.x, v.z), minf(1.0, dt * 8.0))
			return


func _settle(b: Horde.Foe, dt: float) -> void:
	var y: float = maxf(game.horde.smooth_height(b.pos.x, b.pos.z), -20.0)
	b.pos.y = lerpf(b.pos.y, y, minf(1.0, dt * 9.0))


func hurt_friend(f: Friend, dmg: float) -> void:
	if f.state != "follow":
		return
	# Next to you they keep their heads down
	f.hp -= dmg * (0.6 if f.foe.pos.distance_to(game.player.global_position) < 9.0 else 1.0)
	f.since = 0.0
	f.foe.flash = 0.7
	game.fx.hit_flesh(f.foe.body_pos(), Vector3.UP, false, false)
	if f.hp <= 0.0:
		f.hp = 0.0
		f.state = "down"
		f.bleed = BLEED
		f.help = 0.0
		f.foe.play(f.foe.kind.clips.death)
		game.sfx.play("hurt", 2.0, 0.02, 0.92)
		game.hud.banner("SURVIVOR DOWN", "Stand next to them to get them up", UI.RED, 2.2, true)


## Who the horde goes for when it is after the objective.
func goal_of(f: Horde.Foe) -> Vector3:
	if id != "rescue":
		return game.relay_pos
	var best: Vector3 = game.player.global_position
	var bd := 1e9
	for q in friends:
		if q.state == "follow":
			var d := q.foe.pos.distance_squared_to(f.pos)
			if d < bd:
				bd = d
				best = q.foe.pos
	return best


func strike_goal(f: Horde.Foe, dmg: float) -> void:
	if id != "rescue":
		game.hurt_relay(dmg)
		return
	for q in friends:
		if q.state == "follow" and Vector2(q.foe.pos.x - f.pos.x, q.foe.pos.z - f.pos.z).length() < float(f.kind.st.reach) + 1.2:
			hurt_friend(q, dmg)
			return


## Room to stand in the Yard: nothing on the ground, and not where something is going to be built
func _level(x: float, z: float) -> bool:
	for dx: float in [-1.0, 0.0, 1.0]:
		for dz: float in [-1.0, 0.0, 1.0]:
			if world.height(x + dx, z + dz) > 0.35:
				return false
	return (absf(x - 14.6) > 7.0 or absf(z + 21.2) > 3.6) and (absf(x + 16.6) > 5.6 or absf(z - 20.6) > 3.6) and (absf(x - 14.0) > 10.0 or absf(z - 13.6) > 6.4) and (absf(x + 19.6) > 4.4 or absf(z - 7.2) > 3.0)


## The people of the Yard: everybody you saved, up to a dozen of them on their feet.
func home(_a := []) -> void:
	for p in _people:
		if not _new.has(p):
			game.horde.friends.erase(p)
	_people.clear()
	for p: Horde.Foe in _new:            # the ones who have just come in stay where they are
		_people.append(p)
		if not game.horde.friends.has(p):
			game.horde.friends.append(p)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var n := mini(game.progress.rescued, 14)
	# First those who have a job, at their place of work
	for q: Array in (game.base.posts() if game.base else []):
		if _people.size() < n:
			_people.append(game.horde.person(q[0], q[1], "idle"))
	var tries := 0
	while _people.size() < n and tries < 500:
		tries += 1
		var x := r.randf_range(-20.0, 20.0)
		var z := r.randf_range(-20.0, 20.0)
		if Vector2(x, z).length() < 7.5 or absf(x) < 4.0 or absf(z) < 4.0:
			continue
		var ok := _level(x, z)
		for p in _people:
			ok = ok and p.pos.distance_to(Vector3(x, 0, z)) > 1.3
		if ok:
			var face := atan2(-x, -z) + r.randf_range(-0.8, 0.8)
			_people.append(game.horde.person(Vector3(x, world.height(x, z), z), face, "rest" if r.randf() < 0.75 else "idle"))


func _breathe(dt: float) -> void:
	for p in _people:
		p.frame += p.rate * dt * (p.speed_mul if p.clip.loop else 1.0)
		p.mixing = maxf(0.0, p.mixing - dt * 7.0)
	for p: Horde.Foe in _new:
		_walk_in(p, _new[p], dt)


func cheer() -> void:
	for p in _people:
		p.play(p.kind.clips.cheer)
	game.later(3.4, func():
		for p in _people:
			p.play(p.kind.clips.rest if randf() < 0.75 else p.kind.clips.idle))


# ---------------------------------------------------------------- power cells

func _carry(on: bool) -> void:
	if game.player.carrying != on:
		game.player.carry(on)


func _cells(dt: float) -> void:
	var p: Vector3 = game.player.global_position
	var held: bool = game.player.carrying
	game.relay_up = _charge < 0.0
	note = "BRING IT TO THE TOWER" if held else "POWER CELLS  %d / %d" % [done, need]
	_press(dt, 0.3 + clock / 170.0 + 0.3 * done / need, 0.35, p if randf() < 0.6 else sites[0])
	_pulse += dt
	for c: Dictionary in cells:
		if c["in"] < 0 and not c.taken:
			c.node.global_position = c.at + Vector3(0, 0.12 + 0.06 * sin(_pulse * 2.4), 0)
			c.node.rotation.y = _pulse * 0.8
			if fmod(_pulse, 0.5) < dt:
				game.fx.part(Fx.GLOW, c.at + Vector3(0, 0.4, 0), Vector3(0, 0.6, 0), Vector2(1.5, 1.0), 0.8, Color(0.3, 0.85, 1.0, 0.35), true)
			if not held and p.distance_to(c.at) < 2.4 and game.player.alive:
				c.taken = true
				c.node.hide()
				held = true
				_carry(true)
				game.sfx.play("cell", 0.0, 0.0)
				game.hud.points("POWER CELL", UI.CYAN)
				if done == 0:
					game.hud.hint("Your other hand is full: sidearm only until you set it down", 5.0)
	if held and p.distance_to(sites[0]) < 3.2:
		for c: Dictionary in cells:
			if c.taken and c["in"] < 0:
				c["in"] = done
				var s := tower.find_child("Socket%d" % done, true, false) as Node3D
				c.node.show()
				c.node.global_position = (s.global_position if s else sites[0] + Vector3(0, 0.2, 0))
				c.node.rotation.y = 0.0
				break
		done += 1
		_carry(false)
		game.sfx.play("cell_in", 0.0, 0.0)
		tower_mat.set_shader_parameter("glow_power", 0.5 + 1.2 * done / need)
		game.give_xp(30 + 8 * game.wave)
		# Every cell hits back
		game.later(1.45, func(): _shock(15.0, 260.0 * game.horde.hp_scale, 12))
		if done >= need:
			_charge = 4.2
			game.hud.banner("TOWER CHARGED", "Stay close to it", UI.CYAN, 2.6, true)
		else:
			game.hud.banner("%d MORE" % (need - done), "", UI.CYAN, 1.5)
	if _charge >= 0.0:
		note = "CHARGING"
		_charge -= dt
		if randf() < dt * 12.0:
			var top := sites[0] + Vector3(0, 3.5, 0)
			game.fx.trail(top, top + game.fx.rnd(4.0), Color(0.45, 0.9, 1.0, 1.0), 0.3, 0.08, 1.0 + randf())
		if _charge < 0.0:
			_shock(70.0, 1e6, 60)
			game.sfx.play("tesla", 0.0, 0.0)
			game.sfx.duck(1.0)
			game.hud.white = 0.75
			game.player.shake = 1.0
			world.flash(1.0)
			_win()


## Lightning out of the tower into everything near it.
func _shock(r: float, dmg: float, most: int) -> void:
	var top := sites[0] + Vector3(0, 3.5, 0)
	var hit: Array = game.horde.around(sites[0], r)
	hit.sort_custom(func(a, b): return a.pos.distance_squared_to(sites[0]) < b.pos.distance_squared_to(sites[0]))
	game.fx.light(top, Color(0.45, 0.85, 1.0), 10.0, r * 1.6, 0.6)
	game.fx.part(Fx.RING, sites[0] + Vector3(0, 0.6, 0), Vector3.ZERO, Vector2(1.0, r * 1.7), 0.55, Color(0.35, 0.85, 1.0, 0.9), true)
	if r < 40.0:
		game.sfx.play_at("arc", top, 9.0)
	for i in hit.size():
		var f: Horde.Foe = hit[i]
		if i < most:
			game.fx.trail(top, f.body_pos(), Color(0.45, 0.9, 1.0, 1.0), 0.45, 0.16, 1.0 + randf())
		var amount := dmg if f != game.horde.boss else minf(dmg, f.max_hp * 0.3)
		game.horde.hurt(f, amount, "arc", false, (f.pos - sites[0]).normalized(), 2.5)


# ---------------------------------------------------------------- the bomb

func _place_mule(dt: float) -> void:
	var at := _along(gone)
	var ahead := _along(minf(gone + 1.6, _path_len[_path_len.size() - 1]))
	var back := _along(maxf(gone - 0.8, 0.0))
	var dir := ahead - back
	if dir.length_squared() > 0.01:
		_mule_dir = _mule_dir.lerp(dir.normalized(), 1.0 if dt == 0.0 else minf(1.0, dt * 3.0)).normalized()
	at.y = world.ground(at.x, at.z)
	mule.global_position = at + Vector3(0, 0.012 * sin(clock * 21.0) if moving else 0.0, 0)
	mule.look_at(mule.global_position + _mule_dir, Vector3.UP)
	game.relay_pos = at


func _payload(dt: float) -> void:
	var total := _path_len[_path_len.size() - 1]
	var at: Vector3 = mule.global_position
	var d := at.distance_to(game.player.global_position)
	var p: Player = game.player
	game.relay_up = _fuse < 0.0
	_press(dt, 0.3 + 0.75 * gone / total, 0.45, at if randf() < 0.5 else Vector3.INF)
	game.crate.global_position = at
	if _fuse < 0.0:
		var close: Array = game.horde.around(at, 2.4)
		var was := moving
		moving = d < 15.0 and p.alive
		if moving:
			gone = minf(total, gone + dt * (2.5 if close.is_empty() else 1.1))
			if fmod(clock, 0.16) < dt:
				game.fx.part(Fx.DUST, at - _mule_dir * 0.9, -_mule_dir * 0.6 + Vector3(0, 0.3, 0), Vector2(0.2, 0.9), 0.8, Color(0.4, 0.36, 0.33, 0.4))
		if was != moving:
			game.sfx.play_at("beep", at, 4.0)
		game.sfx.hum("mule", "mule", at, 2.0 if moving else -6.0, 1.0 if moving else 0.7)
		_place_mule(dt)
		note = "DELIVERY  %d m TO GO" % int(total - gone) if moving else "IT IS WAITING FOR YOU"
		if close.is_empty() and game.relay_hp < game.relay_max:
			game.relay_hp = minf(game.relay_max, game.relay_hp + game.relay_max * 0.010 * dt)
		if gone >= total - 2.6:
			_fuse = 7.0
			game.sfx.stop_hum("mule")
			game.sfx.play("horn", 0.0, 0.0)
			game.hud.banner("GET CLEAR", "It goes off in seven seconds", UI.RED, 3.0, true)
	else:
		_fuse -= dt
		_beep -= dt
		note = "GET CLEAR   %d" % ceili(maxf(0.0, _fuse))
		if _beep <= 0.0:
			_beep = clampf(_fuse * 0.13, 0.07, 0.8)
			game.sfx.play_at("beep", at, 9.0, 0.0, 1.0 + 0.3 * (1.0 - _fuse / 7.0))
			game.fx.light(at + Vector3(0, 1.6, 0), Color(1.0, 0.1, 0.05), 3.0, 9.0, 0.12)
		if _fuse <= 0.0:
			mule.hide()
			game.things.nests.map(func(t): t.hp = 1.0)
			game.fx.explosion(at, 15.0)
			game.fx.explosion(sites[1], 9.0)
			game.blast(at, 21.0, 2600.0 * game.horde.hp_scale, "blast")
			game.sfx.play("boom", 0.0, 0.0)
			game.sfx.duck(1.0)
			game.hud.white = 0.9
			p.shake = 1.0
			if p.global_position.distance_to(at) < 12.0:
				p.take_hit(70.0 * (1.0 - p.global_position.distance_to(at) / 14.0), at, "blast")
			_win()


# ---------------------------------------------------------------- marked ones

## A bigger, tougher one with something special about it.
func elite(kind: String, at: Vector3, affix: String) -> Horde.Foe:
	var a: Array = AFFIX[affix]
	var f: Horde.Foe = game.horde.spawn(kind, at, {"instant": true})
	var heavy := float(f.kind.st.mass) > 5.0
	f.elite = affix
	if _names.is_empty():
		_names = NAMES.duplicate()
		_names.shuffle()
	f.title = _names.pop_back()
	f.size = 1.18 if heavy else 1.42
	f.max_hp = f.max_hp / float(f.kind.st.hp) * maxf(float(f.kind.st.hp) * (2.0 if heavy else 7.0), 620.0)
	f.hp = f.max_hp
	f.damage *= 1.35
	f.speed = maxf(f.speed, 3.4) * (1.45 if affix == "swift" else 1.0)
	f.tint = a[1]
	game.horde._walk(f)
	elites.append(f)
	return f


func _hunt(dt: float) -> void:
	note = "MARKED  %d / %d" % [done, need]
	_press(dt, 0.2 + clock / 170.0 + 0.25 * done / need)
	for f in elites:
		# Each has its own crowd, which steps out when you come near
		if f.alive and not _pack_wait.has(f.id) and f.pos.distance_to(game.player.global_position) < 58.0:
			_pack_wait[f.id] = true
			f.alerted = true
			f.wander = false
			game._pack(5 + int(game.wave * 0.7), f.pos, 4.0, 26.0, 0.0)
			game.hud.banner(f.title, "%s.  %s" % [str(AFFIX[f.elite][0]).capitalize(), AFFIX[f.elite][2]], AFFIX[f.elite][1], 2.8, true)
			game.sfx.play_at("elite", f.pos, 8.0)
	if done >= need:
		_win()


func _tend_elites(dt: float) -> void:
	var p: Player = game.player
	for i in range(elites.size() - 1, -1, -1):
		var f := elites[i]
		if not f.alive or f.gone:
			elites.remove_at(i)
			continue
		var d := f.pos.distance_to(p.global_position)
		if d > 60.0 or f.ice > 0.0:
			continue
		var w: float = float(_elite_wait.get(f.id, 1.0)) - dt
		match f.elite:
			"burning":
				if randf() < dt * 22.0:
					game.fx.part(Fx.FIRE_A if randf() < 0.5 else Fx.FIRE_B, f.pos + Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 1.7) * f.size, randf_range(-0.5, 0.5)), Vector3(0, 1.8, 0), Vector2(0.7, 1.2), 0.5, Color(1.0, 0.6, 0.28, 0.85), true)
				if w <= 0.0:
					w = 0.5
					if d < 3.4 and p.alive:
						p.take_hit(6.0 * game.horde.damage_scale, f.pos, "burn")
			"charged":
				if randf() < dt * 7.0:
					game.fx.part(Fx.ARC, f.body_pos() + game.fx.rnd(0.6), Vector3.ZERO, Vector2(0.9, 1.3), 0.12, Color(0.4, 0.85, 1.0, 1.0), true)
				if w <= 0.0:
					w = randf_range(2.6, 3.8)
					if d < 14.0 and p.alive and game.horde._sees_player(f):
						game.fx.trail(f.body_pos(), p.global_position + Vector3(0, 1.0, 0), Color(0.45, 0.9, 1.0, 1.0), 0.4, 0.14, 1.0 + randf())
						game.sfx.play_at("arc", f.pos, 5.0, 0.05, 0.8)
						p.take_hit(11.0 * game.horde.damage_scale, f.pos, "arc")
			"brood":
				if w <= 0.0:
					w = randf_range(6.0, 8.5)
					if d < 40.0:
						for k in 3:
							if game.horde.alive_count < game.horde.cap:
								var q: Vector3 = f.pos + game.fx.rnd(1.4) * Vector3(1, 0, 1)
								game.horde.spawn("skitter", q).alerted = true
								game.fx.rise(q, true)
			_:
				if randf() < dt * 5.0:
					game.fx.part(Fx.GLOW, f.body_pos() + game.fx.rnd(0.5), Vector3(0, 0.9, 0), Vector2(0.6, 0.2), 0.7, Color(AFFIX[f.elite][1], 0.5), true)
		_elite_wait[f.id] = w


func elite_down(f: Horde.Foe) -> void:
	var at := f.pos
	game.run.elites = int(game.run.get("elites", 0)) + 1
	game.hud.banner("%s IS DEAD" % f.title, "", AFFIX[f.elite][1], 2.0)
	game.sfx.play("job", 0.0, 0.0)
	game.fx.light(f.body_pos(), AFFIX[f.elite][1], 8.0, 16.0, 0.8)
	for i in (2 if game.wave >= 4 else 1):
		game.pickups.drop("core", at + game.fx.rnd(1.2) * Vector3(1, 0, 1))
	game.pickups.power(at)
	if f.elite == "volatile":
		game.later(0.5, func():
			game.blast(at + Vector3(0, 0.8, 0), 6.5, 420.0 * game.horde.hp_scale, "blast")
			if game.player.global_position.distance_to(at) < 6.5:
				game.player.take_hit(42.0, at, "blast"))
	if id == "hunt" and active:
		done += 1
		if done < need:
			_crate(_nearest(elites.filter(func(q): return q.alive and q != f).map(func(q): return q.pos)))


# ---------------------------------------------------------------- locked out

func _gates(shut: bool) -> void:
	_shut = shut
	for b in _bars:
		b.collision_layer = 1 if shut else 0
	for s in world.shields:
		s.set_shader_parameter("shut", 1.0 if shut else 0.0)


func _lockout(dt: float) -> void:
	var p: Player = game.player
	if not _shut:
		note = "LEAVE THE YARD"
		clock = 0.0
		if maxf(absf(p.global_position.x), absf(p.global_position.z)) > 31.0:
			_gates(true)
			game.sfx.play("gate_shut", 0.0, 0.0)
			p.shake = minf(1.0, p.shake + 0.4)
			game.hud.banner("THE GATES ARE JAMMED", "%d seconds. Keep moving" % need, UI.RED, 3.0, true)
			_event_wait = 9.0
		return
	var left := maxf(0.0, need - clock)
	note = "GATES OPEN IN  %d:%02d" % [int(left / 60.0), int(fmod(left, 60.0))]
	_press(dt, 0.55 + 0.6 * clock / need)
	if left <= 0.0:
		_gates(false)
		game.sfx.play("gate_shut", -4.0, 0.0, 1.25)
		_win()


# ---------------------------------------------------------------- the siege

const SIDES := ["NORTH", "SOUTH", "WEST", "EAST"]
var _rushes := []
var _side := 0

func _siege_begins() -> void:
	game.siege = true
	game.progress.seen["siege"] = 1
	game.horde.open_yard(true)
	game.relay_pos = Vector3(0, 0.35, 0)
	game.relay_max *= 1.9
	game.relay_hp = game.relay_max
	game.relay_up = true
	_rushes = [0.16, 0.42, 0.66, 0.84]
	_side = randi() % 4
	_spawn_wait = 2.0
	_event_wait = 9999.0
	for s in world.shields:
		s.set_shader_parameter("down", 1.0)
	game.sfx.play("power_down", 0.0, 0.0)
	game.later(0.9, func(): game.sfx.play("siren", 0.0, 0.0))
	world.flash(1.0)
	game.player.shake = 0.6


func _defend(dt: float) -> void:
	var k := clampf(clock / maxf(1.0, need), 0.0, 1.0)
	var left := maxf(0.0, need - clock)
	note = "SHIELD BACK IN  %d:%02d" % [int(left / 60.0), int(fmod(left, 60.0))]
	var h: Horde = game.horde
	_spawn_wait -= dt
	if _spawn_wait <= 0.0:
		_spawn_wait = randf_range(1.5, 2.6)
		var want := minf(float(game.plan.floor) * lerpf(0.75, 1.25, k), h.cap * 0.8) * float(game.titan.room())
		var room := int(want) - h.alive_count
		if room > 0:
			if randf() < 0.45:
				_side = randi() % 4
			_send(mini(clampi(int(ceil(room * 0.6)), 3, 12), h.cap - h.alive_count), _side)
	if not _rushes.is_empty() and k > float(_rushes[0]):
		_rushes.pop_front()
		_side = randi() % 4
		_send(mini(9 + int(game.wave * 1.1), 24), _side, 0.7)
		game.hud.banner("%s GATE" % SIDES[_side], "They are breaking in", UI.RED, 2.2, true)
		game.sfx.play("wave", 0.0, 0.0)
		if _rushes.size() == 1:
			var g: Array = world.data.gates[_side]
			var at: Vector3 = game._spot(Vector3(g[0], 0, g[2]) * 1.8, 2.0, 16.0)
			if at != Vector3.INF:
				elite("brute" if game.wave > 7 else "bloater", at, AFFIX.keys().pick_random()).hunts_relay = true
	if left <= 0.0:
		siege_over(true)


## A pack outside one of the gates; most of them go for the generator.
func _send(n: int, side: int, quick := 0.25) -> void:
	var g: Array = world.data.gates[side]
	var out := Vector3(g[0], 0, g[2])
	var along := Vector3(out.z, 0, -out.x).normalized()
	for i in n:
		var p := out * randf_range(1.55, 2.3) + along * randf_range(-11.0, 11.0)
		if not world.can_stand(p.x, p.z):
			p = out * 1.6 + along * randf_range(-4.0, 4.0)
		var kind: String = game._pick_kind(game.plan.mix)
		var f: Horde.Foe = game.horde.spawn(kind, p, {"relay": randf() < 0.62 and kind not in ["stalker", "drifter", "screamer", "burrower"], "angry": 0.6})
		f.alerted = true
		if f.name == "walker" and randf() < quick:
			f.speed = randf_range(3.2, 4.8)
		game.fx.rise(f.pos, f.kind.st.alien)


## The shield is back, or there is nothing left that could bring it back.
func siege_over(won: bool) -> void:
	if not game.siege:
		return
	game.siege = false
	game.relay_up = false
	active = false
	game.horde.open_yard(false)
	if won:
		game.progress.count("sieges")
		if game.relay_hp > game.relay_max * 0.9:
			game.later(1.4, func(): game.medals.award("wall"))
	for s in world.shields:
		s.set_shader_parameter("down", 0.0)
	game.plan.won = won
	if not won:
		game.fx.explosion(Vector3(0, 3.0, 0), 7.0, Color(0.5, 0.85, 1.0))
		game.sfx.play("relay_lost", 0.0, 0.0)
		game.player.shake = 1.0
		var toll := int(game.progress.scrap * 0.12)
		game.progress.scrap -= toll
		game.later(1.4, func(): game.hud.points("REPAIRS  -%s" % UI.n(toll), UI.RED))
	if not game.player.in_yard:
		var p := Vector3(0, 0.6, 7.5)
		if maxf(absf(game.player.global_position.x), absf(game.player.global_position.z)) > 26.0:
			game.player.global_position = p        # you were outside: the blast of light throws you home
		game.player.in_yard = true
	game._wave_done()


# ---------------------------------------------------------------- surprises

var next_event := ""                # somebody asked for this one

func _events(dt: float) -> void:
	_event_wait -= dt
	if next_event != "" and _event_wait > 4.0:
		_event_wait = 4.0
	if looter:
		_looter_left -= dt
		if not looter.alive:
			looter = null
		elif _looter_left <= 0.0:
			game.fx.dust_ring(looter.pos, 2.0)
			game.hud.points("IT GOT AWAY", UI.DIM)
			game.horde.vanish(looter)
			looter = null
	if _event_wait > 0.0:
		return
	var w: int = game.wave
	_event_wait = randf_range(20.0, 26.0) if id == "lockout" else randf_range(34.0, 52.0)
	var can := ["pod", "pod", "looter"]
	if w >= 3:
		can.append("meteor")
	if w >= 5 and id != "hunt" and game.horde.boss == null:
		can.append("elite")
	# The giant: once it has been seen, every few waves
	if w >= 5 and next_event == "" and game.horde.boss == null and not game.titan.here() and not id in ["lockout", "rescue"] and not game.player.in_yard:
		if w - int(game.progress.counts.get("titan_wave", -9)) >= 3 or not game.progress.counts.has("titan_wave"):
			next_event = "titan"
	can = can.filter(func(k): return k != _last_event or k == "pod" and id == "lockout")
	event(can[randi() % can.size()] if next_event == "" else next_event)
	next_event = ""


func event(what: String) -> void:
	_last_event = what
	var me: Vector3 = game.player.global_position
	match what:
		"titan":
			if game.titan.come(not game.progress.counts.has("titan_wave") and game.wave < 9):
				game.progress.counts["titan_wave"] = game.wave
		"pod":
			var p := _clear_spot(me, 20.0, 40.0, 1.2)
			drop_pod(p)
			game.hud.banner("SUPPLY POD", "Coming down %d m from here" % int(p.distance_to(me)), UI.GREEN, 2.0)
		"looter":
			var at: Vector3 = game._spot(me, 13.0, 24.0)
			if at == Vector3.INF:
				return
			looter = game.horde.spawn("runner", at, {"instant": true})
			looter.loot = true
			looter.alerted = true
			looter.size = 0.92
			looter.max_hp = 330.0 * game.horde.hp_scale
			looter.hp = looter.max_hp
			looter.speed = 6.1
			looter.tint = Color(1.0, 0.78, 0.2)
			_looter_left = 24.0
			game.hud.banner("LOOTER", "It has a bag full of scrap. Catch it!", UI.AMBER, 2.2)
			game.sfx.play_at("looter", at, 6.0)
		"meteor":
			var at := _clear_spot(me, 22.0, 38.0, 1.0)
			meteor(at, 3, 3.0)
			game.hud.banner("METEOR", "There are alien cores in it", UI.VIOLET, 2.0)
		"elite":
			var at: Vector3 = game._entrance(me, 34.0, 66.0)
			if at == Vector3.INF:
				return
			var a := AFFIX.keys()
			var f := elite(["walker", "bloater", "stalker"][randi() % 3] if game.wave < 9 else ["brute", "stalker", "bloater"][randi() % 3], at, a[randi() % a.size()])
			f.alerted = true
			game.hud.banner(f.title, "%s.  %s" % [str(AFFIX[f.elite][0]).capitalize(), AFFIX[f.elite][2]], AFFIX[f.elite][1], 2.6, true)
			game.sfx.play_at("elite", at, 10.0)


func looter_down(f: Horde.Foe) -> void:
	var pay := int((70 + 28 * game.wave) * float(game.progress.mods.scrap))
	game.progress.scrap += pay
	game.run.scrap += pay
	game.hud.points("LOOT  +%d SCRAP" % pay, UI.AMBER)
	game.sfx.play("job", 1.0, 0.0)
	game.fx.sparkle(f.body_pos(), UI.AMBER, 24, 5.0)
	game.pickups.power(f.pos)
	looter = null


func drop_pod(at: Vector3) -> void:
	var p := Pod.new()
	p.at = at
	p.fall = 2.6
	p.node = Props.make("pod", "gadgets", true)
	(p.node.get_meta("mat") as ShaderMaterial).set_shader_parameter("glow_power", 1.5)
	p.lid = p.node.find_child("lid", true, false)
	add_child(p.node)
	p.node.rotation.y = randf() * TAU
	p.node.global_position = at + Vector3(0, 200, 0)
	p.beam = game._beam(UI.GREEN)
	p.beam.global_position = at
	pods.append(p)
	game.sfx.play_at("incoming", at + Vector3(0, 6, 0), 2.0, 0.0, 0.8)


func _drop_pod(p: Pod) -> void:
	p.node.queue_free()
	p.beam.queue_free()


func _fly_pods(dt: float) -> void:
	for i in range(pods.size() - 1, -1, -1):
		var p := pods[i]
		if p.fall > 0.0:
			p.fall -= dt
			var k := maxf(0.0, p.fall)
			p.node.global_position = p.at + Vector3(0, k * k * 14.0 + k * 9.0, 0)
			game.fx.part(Fx.GLOW, p.node.global_position, Vector3(0, 4, 0), Vector2(2.4, 1.0), 0.22, Color(1.0, 0.65, 0.3, 0.9), true)
			if fmod(p.fall, 0.05) < dt:
				game.fx.part(Fx.SMOKE_A, p.node.global_position + Vector3(0, 1.5, 0), Vector3(0, 2, 0), Vector2(0.9, 2.6), 1.4, Color(0.55, 0.53, 0.5, 0.5))
			if p.fall <= 0.0:
				p.node.global_position = p.at
				game.fx.dust_ring(p.at, 5.0)
				game.sfx.play_at("crate_land", p.at, 9.0)
				game.player.shake = minf(1.0, game.player.shake + clampf(0.6 - p.at.distance_to(game.player.global_position) / 50.0, 0.0, 0.5))
				for f: Horde.Foe in game.horde.around(p.at, 3.6):
					game.horde.hurt(f, 400.0 * game.horde.hp_scale, "blast", false, (f.pos - p.at).normalized(), 4.0)
			continue
		p.age += dt
		if p.done:
			p.lid.position += Vector3(0.6, 3.4 - p.age * 9.0, 0.3) * dt
			p.lid.rotate_x(dt * 5.0)
			if p.age > 5.0:
				p.node.position.y -= dt * 0.8
			if p.age > 8.0:
				_drop_pod(p)
				pods.remove_at(i)
			continue
		var d := p.at.distance_to(game.player.global_position)
		p.open = clampf(p.open + (dt / 0.8 if d < 3.0 and game.player.alive else -dt), 0.0, 1.0)
		if p.open >= 1.0:
			p.done = true
			p.age = 0.0
			p.beam.hide()
			_open_pod(p)
		elif p.age > 55.0:
			_drop_pod(p)
			pods.remove_at(i)


func _open_pod(p: Pod) -> void:
	game.jobs.did("pod")
	game.sfx.play("crate_open", 0.0, 0.0)
	game.fx.sparkle(p.at + Vector3(0, 1.2, 0), UI.GREEN, 22, 4.5)
	game.player.add_ammo(1.0)
	game.player.grenades = maxi(game.player.grenades, int(game.progress.mods.nades))
	game.player.health = game.player.max_health
	var pay := int((20 + 9 * game.wave) * float(game.progress.mods.scrap))
	game.progress.scrap += pay
	game.run.scrap += pay
	game.hud.points("FULL AMMO AND HEALTH   +%d" % pay, UI.GREEN)
	game.pickups.power(p.at + (game.player.global_position - p.at).normalized() * 1.5)
	if game.wave >= 5 and randf() < 0.5:
		game.pickups.drop("core", p.at + game.fx.rnd(1.5) * Vector3(1, 0, 1))


func meteor(at: Vector3, cores := 0, seconds := 2.1) -> void:
	if rocks.size() >= 10:
		return
	var r := Rock.new()
	r.at = Vector3(at.x, world.height(at.x, at.z), at.z)
	r.from = r.at + Vector3(randf_range(-30, 30), 95.0, randf_range(-30, 30))
	r.left = seconds
	r.total = seconds
	r.cores = cores
	rocks.append(r)


## A warning ring without a meteor: something is about to land here.
func warn(at: Vector3, r: float, seconds: float) -> void:
	_warnings.append({"at": Vector3(at.x, world.height(at.x, at.z), at.z), "r": r, "left": seconds, "total": seconds})

var _warnings: Array = []


func _fall_rocks(dt: float) -> void:
	for i in range(_warnings.size() - 1, -1, -1):
		_warnings[i].left -= dt
		if _warnings[i].left <= 0.0:
			_warnings.remove_at(i)
	for i in range(rocks.size() - 1, -1, -1):
		var r := rocks[i]
		r.left -= dt
		if r.left <= 0.0:
			rocks.remove_at(i)
			var big := 1.5 if r.cores > 1 else 1.0
			game.blast(r.at + Vector3(0, 0.5, 0), 5.2 * big, 330.0 * game.horde.hp_scale, "streak")
			var d: float = game.player.global_position.distance_to(r.at)
			if d < 4.6 * big:
				game.player.take_hit(34.0 * (1.0 - 0.6 * d / (4.6 * big)), r.at, "meteor")
			for k in r.cores:
				game.later(0.3 + k * 0.15, func(): game.pickups.drop("core", r.at + game.fx.rnd(1.6) * Vector3(1, 0, 1)))
			continue
		var k := r.left / minf(r.total, 1.15)
		var q := r.at.lerp(r.from, clampf(k, 0.0, 1.0))
		_rock_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * (2.4 if r.cores > 1 else 1.6)).rotated(Vector3(0.6, 0.6, 0.5).normalized(), clock * 5.0 + i), q if k < 1.0 else Vector3(0, -60, 0)))
		if k < 1.0:
			game.fx.part(Fx.FIRE_A if randf() < 0.5 else Fx.FIRE_B, q + game.fx.rnd(0.5), Vector3.ZERO, Vector2(3.0, 0.8), 0.32, Color(1.0, 0.6, 0.3, 0.95), true)
			game.fx.part(Fx.SMOKE_B, q, Vector3.ZERO, Vector2(1.2, 3.4), 0.9, Color(0.22, 0.19, 0.18, 0.55))
	_rock_mm.visible_instance_count = mini(rocks.size(), 12)
	_draw_rings()


## Rings on the ground: where a meteor will hit, and round everything you can stand next to.
func _draw_rings() -> void:
	var n := 0
	for r in rocks:
		_ring(n, r.at, 4.6 * (1.5 if r.cores > 1 else 1.0), Color(1.0, 0.28, 0.12), 1.0 - r.left / r.total, 0.0)
		n += 1
	for q: Dictionary in _warnings:
		_ring(n, q.at, q.r, Color(1.0, 0.28, 0.12), 1.0 - q.left / q.total, 0.0)
		n += 1
	for p in pods:
		if p.fall > 0.0 or not p.done:
			_ring(n, p.at, 3.0, UI.GREEN, p.open, 1.0)
			n += 1
	if active and id == "payload" and _fuse < 0.0:
		_ring(n, game.relay_pos, 15.0, UI.AMBER if moving else UI.RED, 0.0, 2.0)
		n += 1
	if active and id == "cells":
		_ring(n, sites[0], 3.2, UI.CYAN, 0.0, 1.0)
		n += 1
	if active and id == "rescue":
		for i in sites.size():
			if friends.any(func(f): return f.group == i and f.state == "wait"):
				_ring(n, sites[i], 4.5, UI.GREEN, _free[i], 1.0)
				n += 1
	for f in friends:
		if f.state == "down":
			_ring(n, f.foe.pos, LIFT_R - 0.6, UI.RED, f.help / LIFT, 1.0)
			n += 1
	_ring_mm.visible_instance_count = mini(n, 16)


func _ring(n: int, at: Vector3, r: float, c: Color, k: float, style: float) -> void:
	if n < 16:
		_ring_mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(r, 1, r)), at + Vector3(0, 0.07, 0)))
		_ring_mm.set_instance_color(n, c)
		_ring_mm.set_instance_custom_data(n, Color(k, style, 0, 0))


# ---------------------------------------------------------------- for the screen

func markers() -> Array:
	var out := []
	var c: Color = LIST[id].color
	var me: Vector3 = game.player.global_position
	if id == "rescue" and not game.phase_safe():
		for f in friends:
			if f.state == "down":
				out.append({"at": f.foe.pos + Vector3(0, 0.9, 0), "icon": "cross", "color": UI.RED, "r": 20.0, "bar": f.bleed / BLEED})
			elif f.state == "follow" and (f.since < 1.5 or f.hp < _tough() * 0.5):
				out.append({"at": f.foe.pos + Vector3(0, 2.3, 0), "icon": "person", "color": UI.AMBER if f.hp > _tough() * 0.3 else UI.RED, "r": 11.0, "bar": f.hp / _tough(), "far": false, "edge": false})
		if active and following() > 0 and not game.player.in_yard:
			out.append({"at": game._gate_towards(me) + Vector3(0, 3.0, 0), "icon": "yard", "color": Color(0.55, 0.85, 1.0), "r": 18.0})
	if active and game.phase == game.Phase.MISSION:
		match id:
			"purge":
				for t: Things.Thing in game.things.nests:
					if t.alive:
						out.append({"at": t.at + Vector3(0, 3.0, 0), "icon": "nest", "color": c, "bar": t.hp / t.max_hp if t.hp < t.max_hp else -1.0})
			"rescue":
				for i in sites.size():
					if friends.any(func(f): return f.group == i and f.state == "wait"):
						out.append({"at": sites[i] + Vector3(0, 2.6, 0), "icon": "person", "color": c})
			"cells":
				if game.player.carrying or _charge >= 0.0:
					out.append({"at": sites[0] + Vector3(0, 4.2, 0), "icon": "bolt", "color": c})
				else:
					for q: Dictionary in cells:
						if not q.taken:
							out.append({"at": q.at + Vector3(0, 1.3, 0), "icon": "cell", "color": c})
					if game.relay_alarm > 0.0:
						out.append({"at": sites[0] + Vector3(0, 4.2, 0), "icon": "bolt", "color": UI.RED})
			"siege":
				if game.relay_alarm > 0.0:
					out.append({"at": Vector3(0, 6.6, 0), "icon": "yard", "color": UI.RED if int(clock * 5.0) % 2 == 0 else Color.WHITE})
			"payload":
				out.append({"at": mule.global_position + Vector3(0, 2.2, 0), "icon": "bomb", "color": c if game.relay_alarm <= 0.0 else UI.RED})
			"hunt":
				for f in elites:
					if f.alive:
						out.append({"at": f.head_pos() + Vector3(0, 0.9, 0), "icon": "skull", "color": AFFIX[f.elite][1]})
	for p in pods:
		if not p.done:
			out.append({"at": p.at + Vector3(0, 2.4, 0), "icon": "pod", "color": UI.GREEN})
	if looter and looter.alive:
		out.append({"at": looter.head_pos() + Vector3(0, 0.8, 0), "icon": "bag", "color": UI.AMBER})
	if id != "hunt":
		for f in elites:
			if f.alive and f.pos.distance_to(me) < 90.0:
				out.append({"at": f.head_pos() + Vector3(0, 0.9, 0), "icon": "skull", "color": AFFIX[f.elite][1], "r": 13.0})
	return out


## The one you are fighting, for the bar at the top.
func rival() -> Horde.Foe:
	var best: Horde.Foe = null
	var bd := 46.0
	for f in elites:
		if f.alive and f.alerted:
			var d := f.pos.distance_to(game.player.global_position)
			if d < bd:
				bd = d
				best = f
	return best


## 0..1, for the bar under the title; below zero: none.
func share() -> float:
	match id:
		"purge", "hunt", "cells": return float(done) / maxi(1, need)
		"payload": return gone / maxf(1.0, _path_len[_path_len.size() - 1]) if _path_len.size() > 1 else 0.0
		"lockout", "siege": return clampf(clock / maxf(1.0, need), 0.0, 1.0)
	return -1.0


## Where a player who knows what to do would go now (test driver).
func next_stop() -> Vector3:
	var me: Vector3 = game.player.global_position
	var near := _nearest
	for p in pods:
		if not p.done and p.fall <= 0.0 and p.at.distance_to(me) < 30.0:
			return p.at
	for f in friends:
		if f.state == "down" and f.foe.pos.distance_to(me) < 40.0:
			return f.foe.pos
	match id:
		"purge": return near.call(game.things.nests.filter(func(t): return t.alive).map(func(t): return t.at + (me - t.at).normalized() * 9.0))
		"rescue": return near.call(range(sites.size()).filter(func(i): return friends.any(func(f): return f.group == i and f.state == "wait")).map(func(i): return sites[i]))
		"cells":
			if game.player.carrying or _charge >= 0.0:
				return sites[0]
			return near.call(cells.filter(func(q): return not q.taken).map(func(q): return q.at))
		"payload": return mule.global_position + (Vector3(3.5, 0, 3.5) if _fuse < 0.0 else (me - mule.global_position).normalized() * 40.0)
		"hunt": return near.call(elites.filter(func(f): return f.alive).map(func(f): return f.pos + (me - f.pos).normalized() * 8.0))
		"siege": return Vector3(cos(clock * 0.2) * 7.0, 0, sin(clock * 0.2) * 7.0)
		"lockout": return sites[0] * 1.9 if not _shut else Vector3(cos(clock * 0.06) * 78.0, 0, sin(clock * 0.06) * 78.0)
	return me
