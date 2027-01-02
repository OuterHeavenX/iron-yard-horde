class_name Base
extends Node3D
## The Yard as a place of your own: what you have built there, who works in it, and what it does for you.
## The buildings come from Tools/build_base.py, one mesh for every level.

const ORDER := ["guns", "med", "shop", "garage", "kennel"]
const LIST := {
	"guns": {"name": "WALL GUNS", "most": 4, "cost": [450, 1100, 2600, 5200], "cores": [0, 2, 5, 10], "crew": "+8% damage each",
		"about": "They shoot whatever comes near the walls. When the shield fails you will want them.",
		"steps": ["Two guns, over the north and the south gate", "Two more, over the west and the east gate", "Six guns behind armour plates, and they fire faster", "Eight guns, and all of them fire rockets"]},
	"med": {"name": "MEDIC TENT", "most": 3, "cost": [350, 1300, 3200], "cores": [0, 3, 7], "crew": "+2% health each",
		"about": "Somebody who knows what they are doing patches you up before every wave.",
		"steps": ["10% more health", "20% more health, and you start to heal a second sooner", "30% more health, and one more second wind in every run"]},
	"shop": {"name": "WORKSHOP", "most": 3, "cost": [400, 1500, 3600], "cores": [0, 3, 8], "crew": "2% cheaper each",
		"about": "The gunsmith works here: sights, silencers, magazines and camos for your guns.",
		"steps": ["Opens the gunsmith. Weapon upgrades cost 8% less", "The best parts. Upgrades cost 16% less", "Guns you find have better odds of being rare. Upgrades cost 24% less"]},
	"garage": {"name": "GARAGE", "most": 4, "cost": [900, 1900, 3400, 5600], "cores": [0, 3, 6, 10], "crew": "+8% armour each",
		"about": "An old army truck. Get it running and drive it out through the gate.",
		"steps": ["Repairs the truck", "A plough and armour plates: ram your way through", "Twin machine guns on the roof", "Nitro: jump to use it"]},
	"kennel": {"name": "KENNEL", "most": 3, "cost": [700, 2100, 4200], "cores": [1, 4, 9], "crew": "+6% bite each",
		"about": "Home of Rusty, a robot dog. He fights next to you, fetches supplies and learns as he goes.",
		"steps": ["Rusty joins you", "A gun on his back", "Armour, and a collar that stuns whatever he bites"]},
}
const POSTS := [0, 2, 4, 6, 8]     # how many guns stand on the walls at each level
const BUILD_TIME := 3.6

class WallGun:
	var node: Node3D
	var head: Node3D
	var at := Vector3.ZERO
	var yaw := 0.0
	var target: Horde.Foe
	var look := 0.0
	var cool := 0.0
	var big := 4.0
	var heat := 0.0
	var side := 1.0
	var t := 0.0

var game: Node
var world: World
var info: Dictionary
var glow: ShaderMaterial
var plan: ShaderMaterial
var guns: Array[WallGun] = []
var _meshes := {}                  # "shop_2" -> MeshInstance3D
var _ghosts := {}                  # "shop" -> MeshInstance3D
var _bodies := {}
var _job := {}                     # what is going up right now
var _cam: Camera3D
var _was: Camera3D
var _smoke := 0.0
var _stamped := {}                 # the walking grid under the buildings, as it was
var _sample := false               # everything is on show, while the game loads


func setup(g: Node) -> void:
	game = g
	world = g.world
	info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/base/base.json"))
	glow = ShaderMaterial.new()
	glow.shader = load("res://shaders/glowing.gdshader")
	plan = ShaderMaterial.new()
	plan.shader = load("res://shaders/plan.gdshader")
	plan.set_shader_parameter("top", -9.0)          # nothing of it is finished
	for p: String in info:
		for i in info[p].levels.size():
			var key := "%s_%d" % [p, i + 1]
			var mi := MeshInstance3D.new()
			mi.mesh = load("res://assets/base/%s.res" % key)
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, world.mats["base"] if mi.mesh.surface_get_name(s) == "solid" else glow)
			mi.hide()
			add_child(mi)
			_meshes[key] = mi
	for id: String in ["med", "shop", "garage", "kennel"]:
		var mi := MeshInstance3D.new()
		mi.mesh = _meshes[id + "_1"].mesh
		mi.material_override = plan
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.hide()
		add_child(mi)
		_ghosts[id] = mi
	_cam = Camera3D.new()
	_cam.fov = 58.0
	_cam.far = 640.0
	add_child(_cam)
	refresh()


func rank(id: String) -> int:
	return game.progress.base_rank(id)


## Which plots of the ground, and how far built, for something in LIST
func _plots(id: String, r: int) -> Array:
	if id != "guns":
		return [[id, r]]
	var out := []
	for i in 8:
		out.append(["gun%d" % i, 0 if i >= int(POSTS[r]) else (2 if r >= 3 else 1)])
	return out


## Show what has been built, and make it solid.
func refresh() -> void:
	for id: String in ORDER:
		for p: Array in _plots(id, rank(id)):
			for i in info[p[0]].levels.size():
				_meshes["%s_%d" % [p[0], i + 1]].visible = i < int(p[1])
			_solid(str(p[0]), int(p[1]))
	_meshes["wall_1"].show()
	_solid("wall", 1)
	_arm()


func _solid(p: String, r: int) -> void:
	if int(_bodies.get(p, [null, -1])[1]) == r:
		return
	if _bodies.has(p) and _bodies[p][0]:
		(_bodies[p][0] as Node).queue_free()
	var b: StaticBody3D = null
	if r > 0:
		b = StaticBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		for i in r:
			for q: Array in info[p].levels[i].boxes:
				var cs := CollisionShape3D.new()
				var s := BoxShape3D.new()
				s.size = Vector3(q[3], q[4], q[5])
				cs.shape = s
				cs.transform = Transform3D(Basis(Vector3.UP, q[6]), Vector3(q[0], q[1], q[2]))
				b.add_child(cs)
				_stamp(q)
		add_child(b)
	_bodies[p] = [b, r]


## Nobody walks through a wall: raise the walking grid under it.
func _stamp(q: Array) -> void:
	var r := Vector2(q[3], q[5]).length() * 0.5 + 0.5
	var top := int((float(q[1]) + float(q[4]) * 0.5) * 100.0)
	if top < 60:
		return
	var cs := cos(q[6])
	var sn := sin(q[6])
	for j in range(int(q[2] - r + 256.0), int(q[2] + r + 257.0)):
		for i in range(int(q[0] - r + 256.0), int(q[0] + r + 257.0)):
			var dx := i + 0.5 - 256.0 - float(q[0])
			var dz := j + 0.5 - 256.0 - float(q[2])
			if absf(dx * cs - dz * sn) < float(q[3]) * 0.5 + 0.1 and absf(dx * sn + dz * cs) < float(q[5]) * 0.5 + 0.1:
				var o := (j * 512 + i) * 2
				if world.hgt.decode_s16(o) < top:
					world.hgt.encode_s16(o, top)


func clear() -> void:
	for g in guns:
		g.target = null


# ---------------------------------------------------------------- building

func cost(id: String) -> Array:
	var r := rank(id)
	var d: Dictionary = LIST[id]
	return [int(d.cost[r]), int(d.cores[r])] if r < int(d.most) else [0, 0]


func can(id: String) -> bool:
	var c := cost(id)
	return rank(id) < int(LIST[id].most) and game.progress.scrap >= int(c[0]) and game.progress.cores >= int(c[1])


## Pay for the next level, and watch it go up.
func raise(id: String) -> void:
	if not can(id) or not _job.is_empty():
		return
	var c := cost(id)
	var pr: Progress = game.progress
	pr.scrap -= int(c[0])
	pr.cores -= int(c[1])
	var was := rank(id)
	pr.base[id] = was + 1
	pr.recalc()
	pr.save()
	# What is new about it
	var fresh := []
	var before := _plots(id, was)
	var now := _plots(id, was + 1)
	for i in now.size():
		for k in range(int(before[i][1]), int(now[i][1])):
			fresh.append(_meshes["%s_%d" % [now[i][0], k + 1]])
	if fresh.is_empty():
		refresh()
		return
	var work := (world.mats["base"] as ShaderMaterial).duplicate() as ShaderMaterial
	var line := plan.duplicate() as ShaderMaterial
	line.set_shader_parameter("strength", 2.6)
	var box := AABB()
	var ghosts := []
	for mi: MeshInstance3D in fresh:
		box = mi.mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(mi.mesh.get_aabb())
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_name(s) == "solid":
				mi.set_surface_override_material(s, work)
		mi.show()
		var g := MeshInstance3D.new()
		g.mesh = mi.mesh
		g.material_override = line
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(g)
		ghosts.append(g)
	_job = {"id": id, "t": 0.0, "fresh": fresh, "ghosts": ghosts, "work": work, "line": line, "box": box, "clank": 0.2}
	for g: MeshInstance3D in _ghosts.values():
		g.hide()
	# A camera to see it from
	var at := box.get_center()
	var eye := Vector3.ZERO
	if id == "guns":
		at = Vector3(9.5, 6.0, -26.0) if was == 0 else (Vector3(-26.0, 6.0, -9.5) if was == 1 else (Vector3(-9.5, 6.0, -26.0) if was == 2 else Vector3(-26.0, 6.0, 9.5)))
		eye = at * Vector3(0.62, 0, 0.62) + Vector3(0, 3.4, 0)
	else:
		var fw := Vector3(sin(float(info[id].yaw)), 0, cos(float(info[id].yaw)))
		var rt := Vector3(fw.z, 0, -fw.x)
		at = Vector3(info[id].at[0], 1.9 + box.size.y * 0.16, info[id].at[2])
		eye = at + fw * (11.5 if id != "kennel" else 7.4) + rt * -3.6 + Vector3(0, 1.8, 0)
	_was = get_viewport().get_camera_3d()
	_cam.look_at_from_position(eye, at)
	_cam.make_current()
	game.watching = true
	game.hud.hide()
	if game.touch:
		game.touch.hide()
	game.sfx.play("build", 0.0, 0.0)


func busy() -> bool:
	return not _job.is_empty()


func _build(dt: float) -> void:
	_job.t += dt
	var box: AABB = _job.box
	var low := maxf(box.position.y, 0.0)
	var k := clampf((float(_job.t) - 0.35) / (BUILD_TIME - 1.1), 0.0, 1.0)
	var top := lerpf(low - 0.1, box.end.y + 0.15, k)
	(_job.work as ShaderMaterial).set_shader_parameter("top", top)
	(_job.line as ShaderMaterial).set_shader_parameter("top", top)
	_cam.position += _cam.global_basis.x * dt * 0.42
	if k > 0.0 and k < 1.0:
		for i in 3:
			var p := Vector3(randf_range(box.position.x, box.end.x), top, randf_range(box.position.z, box.end.z))
			if randf() < 0.5:
				p.x = box.position.x if randf() < 0.5 else box.end.x
			else:
				p.z = box.position.z if randf() < 0.5 else box.end.z
			game.fx.sparkle(p, Color(1.0, 0.75, 0.4), 2, 2.6)
		_job.clank -= dt
		if _job.clank <= 0.0:
			_job.clank = randf_range(0.16, 0.34)
			game.sfx.play("hammer", 0.0, 0.10)
	if _job.t < BUILD_TIME:
		return
	for mi: MeshInstance3D in _job.fresh:
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_name(s) == "solid":
				mi.set_surface_override_material(s, world.mats["base"])
	for g: Node in _job.ghosts:
		g.queue_free()
	var id: String = _job.id
	_job = {}
	if is_instance_valid(_was):
		_was.make_current()
	game.watching = false
	game.hud.show()
	if game.touch:
		game.touch.visible = not Settings.pad
	refresh()
	game.built(id)


# ---------------------------------------------------------------- who works where

## [where, which way they face] for everybody who has a job here, the first ones first
func posts() -> Array:
	var out := []
	for id: String in ["med", "shop", "garage", "kennel"]:
		var n := mini(rank(id), int(game.progress.crew(id)))
		if n > 0:
			for q: Array in info[id].levels[0].marks.Crew.slice(0, n):
				out.append([Vector3(q[0], q[1], q[2]), float(q[3])])
	return out


## The building whose counter you are standing at
func near(p: Vector3, reach := 5.6) -> String:
	for id: String in ["med", "shop", "garage", "kennel", "wall"]:
		var q: Array = info[id].levels[0].marks.Shop[0]
		if Vector2(p.x - q[0], p.z - q[2]).length() < reach:
			return id
	return ""


func mesh_of(key: String) -> Mesh:
	return (_meshes[key] as MeshInstance3D).mesh


func spot(id: String, mark: String, i := 0) -> Array:
	for l: Dictionary in info[id].levels:
		if l.marks.has(mark):
			return l.marks[mark][i]
	return []


## Everything at once, for the loading screen
func sample(on: bool) -> void:
	_sample = on
	for g: MeshInstance3D in _ghosts.values():
		g.visible = on
	if on:
		for m: MeshInstance3D in _meshes.values():
			m.show()
	else:
		refresh()


# ---------------------------------------------------------------- every frame

func tick(dt: float) -> void:
	if _sample:
		return
	if not _job.is_empty():
		_build(dt)
		return
	var home: bool = game.phase == game.Phase.YARD and game.player.in_yard
	for id: String in _ghosts:
		_ghosts[id].visible = home and rank(id) == 0
	_smoke -= dt
	if _smoke <= 0.0 and home:
		_smoke = 0.16
		if rank("shop") >= 3:
			var q := spot("shop", "Smoke")
			game.fx.part(Fx.SMOKE_A, Vector3(q[0], q[1], q[2]), Vector3(0.4, 1.5, 0.2), Vector2(0.4, 2.0), 2.4, Color(0.20, 0.19, 0.20, 0.5))
		if rank("shop") >= 2 and randf() < 0.30:
			var q := spot("shop", "Tip")
			game.fx.sparkle(Vector3(q[0], q[1], q[2]), Color(0.6, 0.85, 1.0), 5, 2.4)
			game.fx.light(Vector3(q[0], q[1] + 0.3, q[2] + 0.6), Color(0.5, 0.75, 1.0), 2.4, 5.0, 0.12)
	_shoot(dt)


# ---------------------------------------------------------------- the guns on the walls

func _arm() -> void:
	var want: int = POSTS[rank("guns")]
	while guns.size() > want:
		(guns.pop_back() as WallGun).node.queue_free()
	while guns.size() < want:
		var q: Array = info["gun%d" % guns.size()].levels[0].marks.Gun[0]
		var g := WallGun.new()
		g.at = Vector3(q[0], q[1], q[2])
		g.yaw = float(q[3]) + PI
		g.node = Props.make("turret")
		add_child(g.node)
		g.node.global_position = g.at
		g.node.rotation.y = g.yaw
		g.node.scale = Vector3.ONE * 1.25
		g.head = g.node.find_child("head", true, false)
		g.t = randf() * 9.0
		guns.append(g)


func _shoot(dt: float) -> void:
	if guns.is_empty() or game.phase == game.Phase.TITLE:
		return
	var lvl := rank("guns")
	var hp: float = game.horde.hp_scale
	var far: bool = game.player.global_position.distance_to(Vector3.ZERO) > 120.0
	for g in guns:
		g.t += dt
		g.cool -= dt
		g.big -= dt
		g.look -= dt
		g.heat = maxf(0.0, g.heat - dt * 6.0)
		var eye := g.at + Vector3(0, 1.1, 0)
		if g.look <= 0.0:
			g.look = 0.34
			g.target = _pick(eye)
		if g.target and (not g.target.alive or g.target.under):
			g.target = null
		if far:
			continue
		var want := g.yaw + sin(g.t * 0.5) * 0.9
		var pitch := -0.12
		if g.target:
			var to := g.target.body_pos() - eye
			want = atan2(-to.x, -to.z)
			pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.0, 0.7)
		var o := Vector3(0, 0.84, 0)
		var yaw := lerp_angle(g.head.rotation.y, want - g.yaw, minf(1.0, dt * 8.0))
		g.head.rotation = Vector3(0, yaw, 0)
		g.head.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		g.head.position = o - g.head.basis * o + g.head.basis * Vector3(0, 0, g.heat * 0.03)
		if g.target == null or g.cool > 0.0:
			continue
		g.cool = 0.19 if lvl < 3 else 0.14
		g.heat = 1.0
		g.side = -g.side
		var from: Vector3 = g.head.global_transform * Vector3(0.095 * g.side, 0.86, -1.10)
		var at := g.target.body_pos()
		game.fx.trail(from, at, Color(1.0, 0.78, 0.45, 0.9), 0.06, 0.09)
		game.fx.flash_star(from, Color(1.0, 0.75, 0.4), 0.6)
		if randf() < 0.34:
			game.sfx.play_at("turret", from, 0.0)
		var dir := (at - from).normalized()
		if randf() < 0.4:
			game.fx.hit_flesh(at, dir, g.target.kind.st.alien, false)
		game.horde.hurt(g.target, (5.5 + 2.5 * lvl) * pow(hp, 0.82) * (1.0 + 0.08 * game.progress.crew("guns")), "wall", false, dir, 0.4)
		if lvl >= 4 and g.big <= 0.0 and game.phase != game.Phase.YARD:
			g.big = randf_range(6.0, 9.0)
			game.missile(g.target.pos, 4.4, 150.0 * pow(hp, 0.9), "wall", from)


func _pick(eye: Vector3) -> Horde.Foe:
	var best: Horde.Foe
	var bd := 48.0 * 48.0
	var next: Horde.Foe
	for f: Horde.Foe in game.horde.foes:
		if f.alive and not f.under and f.state != Horde.SPAWN:
			var d := f.pos.distance_squared_to(eye)
			if d < bd:
				bd = d
				next = best
				best = f
	var space := get_world_3d().direct_space_state
	for f: Horde.Foe in [best, next]:
		if f and space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, f.body_pos(), 1)).is_empty():
			return f
	return null
