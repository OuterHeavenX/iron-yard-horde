class_name S9
extends Node3D
## Nine and a half metres of trouble. It falls out of the sky, kneels, opens its hatch and lets you in. For a minute the
## street belongs to you. While you sit in it, it moves you and the camera (Player.ride), like the truck does.

enum {AWAY, CALLED, FALL, WAIT, BOARD, BOOT, LIVE, LAST, PARKED, HOME}

const SECONDS := 60.0
const MOST := 90.0
const WALK := 5.2
const RUN := 8.0
const WIDE := 1.75                 # how far from the middle walls stop it
const POD := Vector3(2.32, 9.6, -1.15)

var game: Node
var world: World
var state := AWAY
var t := 0.0
var model: Node3D
var inside: Node3D
var j := {}                        # joints by name
var hull := 1000.0
var hull_max := 1000.0
var energy := SECONDS
var look := Vector2.ZERO           # yaw in the world, pitch
var vel := Vector3.ZERO
var legs := 0.0                    # yaw of the hips
var gait := 0.0
var spot := Vector3.ZERO           # where it comes down
var fire := 0.0                    # how fast the barrels turn, 0..1
var salvo := 0.0                   # until the rockets are ready again
var fist := 0.0                    # time left of a blow
var fist_wait := 0.0
var jet := 0.0                     # time in the air
var jet_wait := 0.0
var locks: Array = []              # [foe, time it was found]
var high := 0.0                    # how far off the ground
var rise := 0.0
var glass: Control
var kills := 0

var _mat: ShaderMaterial
var _in_mat: ShaderMaterial
var _screens: SubViewport
var _panel: Control
var _rest := {}
var _drop := 0.0
var _pitch := 0.0
var _feet := {"r": Vector3.ZERO, "l": Vector3.ZERO}
var _tilt := {"r": 0.0, "l": 0.0}
var _arm := {"ur": 0.0, "fr": 0.0, "ul": 0.0, "fl": 0.0}
var _hatch := 0.0
var _shot := 0.0
var _side := 0
var _beat := -1
var _sway := Vector3.ZERO
var _sway_v := Vector3.ZERO
var _duck := Vector2.ZERO
var _duck_v := Vector2.ZERO
var _from := Transform3D.IDENTITY
var _draw_wait := 0
var _solid: CollisionShape3D
var _wake := Vector2.ZERO          # the turn it makes when it wakes up: from, how far
var _cruise := 0.0
var _alarm := 0
var _queue: Array = []             # rockets still to leave
var _hurt := 0.0
var _near := 0.0


func setup(g: Node) -> void:
	game = g
	world = g.world
	model = Props.make("s9", "gadgets", true)
	_mat = model.get_meta("mat")
	_mat.set_shader_parameter("dim", 0.62)
	add_child(model)
	j.hips = Rig.joint(model, "hips", "Hips")
	j.body = Rig.joint(model, "body", "Body", j.hips)
	j.head = Rig.joint(model, "head", "Head", j.body)
	j.hatch = Rig.joint(model, "hatch", "Hatch", j.body)
	for s: String in ["r", "l"]:
		j["up_" + s] = Rig.joint(model, "up_" + s, "Up_" + s, j.body)
		j["fo_" + s] = Rig.joint(model, "fo_" + s, "Fo_" + s, j["up_" + s])
		j["th_" + s] = Rig.joint(model, "th_" + s, "Th_" + s, j.hips)
		j["sh_" + s] = Rig.joint(model, "sh_" + s, "Sh_" + s, j["th_" + s])
		j["ft_" + s] = Rig.joint(model, "ft_" + s, "Ft_" + s, j["sh_" + s])
		var hip := Rig.spot(model, "Th_" + s)
		var knee := Rig.spot(model, "Sh_" + s)
		var foot := Rig.spot(model, "Ft_" + s)
		_rest[s] = [hip, Vector2(-(knee.z - hip.z), knee.y - hip.y), Vector2(-(foot.z - knee.z), foot.y - knee.y), foot]
		_feet[s] = foot
	j.barrel = Rig.joint(model, "barrel", "Barrel", j.fo_r)
	_cockpit()
	var solid := StaticBody3D.new()         # while it stands there you cannot walk through it
	solid.collision_layer = 1
	solid.collision_mask = 0
	_solid = CollisionShape3D.new()
	var tube := CylinderShape3D.new()
	tube.radius = 1.9
	tube.height = 7.0
	_solid.shape = tube
	_solid.position.y = 3.5
	_solid.disabled = true
	solid.add_child(_solid)
	add_child(solid)
	glass = Control.new()
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.draw.connect(_draw_glass)
	glass.hide()
	hide()
	inside.hide()


## What you see from the seat: frame, sticks, three small screens and a duck
func _cockpit() -> void:
	inside = Node3D.new()
	add_child(inside)
	inside.top_level = true
	var m: Node3D = load("res://assets/gadgets/s9_in.glb").instantiate()
	inside.add_child(m)
	_in_mat = ShaderMaterial.new()
	_in_mat.shader = load("res://shaders/cockpit.gdshader")
	_in_mat.set_shader_parameter("albedo_tex", load("res://assets/gadgets/s9_in_albedo.png"))
	_in_mat.set_shader_parameter("nre_tex", load("res://assets/gadgets/s9_in_nre.png"))
	for c: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		c.material_override = _in_mat
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.extra_cull_margin = 6.0
	j.duck = Rig.joint(m, "duck", "Duck")
	j.stick_l = Rig.joint(m, "stick_l", "Stick_l")
	j.stick_r = Rig.joint(m, "stick_r", "Stick_r")
	_screens = SubViewport.new()
	_screens.size = Vector2i(704, 170)
	_screens.disable_3d = true
	_screens.transparent_bg = false
	_screens.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_screens)
	_panel = Control.new()
	_panel.size = Vector2(704, 114)
	_panel.scale = Vector2(1.0, 170.0 / 114.0)
	_panel.draw.connect(_draw_panel)
	_screens.add_child(_panel)
	for q: Array in [["Screen_L", Vector2(0.32, 0.172), 0.0, 0.2784], ["Screen_C", Vector2(0.448, 0.172), 0.2841, 0.4318], ["Screen_R", Vector2(0.32, 0.172), 0.7216, 0.2784]]:
		var mi := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = q[1]
		mi.mesh = mesh
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/screen.gdshader")
		sm.set_shader_parameter("tex", _screens.get_texture())
		sm.set_shader_parameter("part", Vector2(q[2], q[3]))
		mi.material_override = sm
		mi.position = Rig.spot(m, q[0]) + Vector3(0, 0.004, 0.012)
		mi.rotation.x = -deg_to_rad(22.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 6.0
		inside.add_child(mi)


## For the loading screen: draw it once, inside and out
func sample(at: Vector3) -> void:
	show()
	global_position = at
	inside.show()
	inside.global_position = at + Vector3(5, 1.5, 8)
	_screens.render_target_update_mode = SubViewport.UPDATE_ONCE
	glass.show()


func busy() -> bool:
	return not state in [AWAY, PARKED, HOME]


func riding() -> bool:
	return state in [BOARD, BOOT, LIVE, LAST]


func near(p: Vector3) -> bool:
	return state == WAIT and t > 1.7 and Vector2(p.x - global_position.x, p.z - global_position.z).length() < 6.2


## How far a button's weapon has recovered
func ready_share(id: String) -> float:
	match id:
		"grenade": return 1.0 - salvo / 5.5
		"melee": return 1.0 - fist_wait / 1.35
		"jump": return 1.0 - jet_wait / 6.5
	return 1.0


## Away with it, wherever it is
func clear() -> void:
	if riding():
		_let_go()
	state = AWAY
	_solid.disabled = true
	hide()
	inside.hide()
	glass.hide()
	_queue.clear()
	locks.clear()
	_screens.render_target_update_mode = SubViewport.UPDATE_DISABLED
	game.sfx.stop_hum("s9")
	game.sfx.stop_hum("s9_gun")


# ---------------------------------------------------------------- arrival

## Room to stand, for something this size
func _room(x: float, z: float, r := 3.0) -> bool:
	if absf(x) < 31.0 and absf(z) < 31.0 and not game.siege:
		return false
	var g := world.ground(x, z)
	for i in 9:
		var a := i * TAU / 8.0
		var k := 0.0 if i == 8 else r
		if world.height(x + cos(a) * k, z + sin(a) * k) - g > 2.7 or absf(x) > 238.0 or absf(z) > 238.0:
			return false
	for n: Things.Thing in game.things.nests:
		if n.alive and Vector2(n.at.x - x, n.at.z - z).length() < 7.0:
			return false
	return true


func call_down() -> void:
	clear()
	var pl: Player = game.player
	var fw := -pl.global_basis.z
	spot = Vector3.INF
	for d: float in [13.0, 11.0, 16.0, 9.0, 19.0, 23.0]:
		for a: float in [0.0, 0.35, -0.35, 0.75, -0.75, 1.3, -1.3, 2.2, -2.2, PI]:
			var p := pl.global_position + fw.rotated(Vector3.UP, a) * d
			if _room(p.x, p.z):
				spot = Vector3(p.x, world.ground(p.x, p.z), p.z)
				break
		if spot != Vector3.INF:
			break
	if spot == Vector3.INF:
		var p := pl.global_position + fw * 9.0
		spot = Vector3(p.x, world.ground(p.x, p.z), p.z)
	state = CALLED
	t = 0.0
	energy = SECONDS
	hull_max = 900.0 * maxf(1.0, game.horde.damage_scale) * (1.0 + 0.03 * game.progress.level)
	hull = hull_max
	kills = 0
	game.progress.seen["s9"] = 1
	game.sfx.play("siren", -4.0, 0.0)
	game.missions.warn(spot, 7.5, 2.7)


func _falling(k: float) -> void:
	# Out of the clouds behind the place, steep, burning
	var away: Vector3 = (game.player.global_basis.z * -1.0 + game.player.global_basis.x * 0.45).normalized()
	var h := (1.0 - k)
	var at := spot + Vector3(0, 190.0 * h, 0) + away * 62.0 * h
	global_position = at
	for i in 3:
		var p := at + Vector3(randf_range(-1.6, 1.6), randf_range(2, 9), randf_range(-1.6, 1.6))
		game.fx.part(Fx.FIRE_A if i % 2 == 0 else Fx.FIRE_B, p, Vector3(0, 8, 0), Vector2(4.5, 1.2), 0.45, Color(1.0, 0.8, 0.55, 1.0), true)
		game.fx.part(Fx.SMOKE_A, p + Vector3(0, 3, 0), Vector3(0, 2, 0), Vector2(3.0, 8.5), 1.9, Color(0.16, 0.14, 0.14, 0.75))
	game.fx.part(Fx.GLOW, at + Vector3(0, 2, 0), Vector3.ZERO, Vector2(16, 12), 0.09, Color(1.0, 0.55, 0.2, 0.9), true)


func _impact() -> void:
	global_position = spot
	legs = atan2(game.player.global_position.x - spot.x, game.player.global_position.z - spot.z) + PI     # it looks at you
	rotation.y = legs
	game.sfx.play("s9_land", 0.0, 0.0)
	game.sfx.duck(1.0)
	game.player.shake = 1.0
	game.hud.white = maxf(game.hud.white, 0.35)
	var d: float = game.player.global_position.distance_to(spot)
	if d < 5.0:
		game.player.velocity += (game.player.global_position - spot).normalized() * 9.0 + Vector3(0, 5, 0)
	game.fx.explosion(spot + Vector3(0, 0.6, 0), 9.0)
	game.fx.explosion(spot + Vector3(0, 2.6, 0), 6.0)
	for i in 3:
		game.fx.dust_ring(spot, 6.0 + 5.0 * i)
	game.fx.part(Fx.RING, spot + Vector3(0, 0.4, 0), Vector3.ZERO, Vector2(3.0, 34.0), 0.55, Color(1.0, 0.75, 0.45, 0.9), true)
	for i in 26:
		game.fx.part(Fx.CHUNK, spot + game.fx.rnd(2.0), game.fx.rnd(9.0) + Vector3(0, 13, 0), Vector2(0.55, 0.4), 2.0, Color(0.34, 0.33, 0.33, 1.0), false, Vector3(16, 6, 0))
	for i in 12:
		var a := i * TAU / 12.0
		game.fx.part(Fx.SMOKE_B, spot + Vector3(cos(a) * 2.0, 0.8, sin(a) * 2.0), Vector3(cos(a) * 5.0, 1.6, sin(a) * 5.0), Vector2(3.0, 8.0), 2.4, Color(0.52, 0.48, 0.44, 0.75), false, Vector3(1.5, 0, 0))
	_shock(spot, 8.0, 900.0, 11.0)
	_stamp(spot, 4.0)
	var n := 0
	for f: Horde.Foe in game.horde.foes:
		if not f.alive and f.t < 0.05 and f.pos.distance_to(spot) < 9.0:
			n += 1
	if n >= 3:
		game.medals.award("drop")


## Everything near `at` is thrown away from it.
func _shock(at: Vector3, r: float, dmg: float, lift: float) -> int:
	var n := 0
	for f: Horde.Foe in game.horde.around(at + Vector3(0, 1.0, 0), r):
		var to := f.pos - at
		to.y = 0.0
		var k := clampf(1.2 - to.length() / r, 0.25, 1.0)
		var boss: bool = Horde.BOSSES.has(f.who())
		game.horde.hurt(f, dmg * k * game.horde.hp_scale * (0.35 if boss else 1.0), "s9", false, to.normalized(), 6.0)
		if not f.alive:
			n += 1
			if not f.gone and float(f.kind.st.mass) < 50.0:
				game.horde.fling(f, to.normalized() * lift * k * randf_range(0.8, 1.3) + Vector3.UP * lift * k * randf_range(0.7, 1.1))
	game.things.blast(at + Vector3(0, 1.0, 0), r * 0.8, dmg * 0.7 * game.horde.hp_scale)
	game.horde.brood.shake(at, r, dmg)
	return n


## Flattens what stands under a foot, and kicks cars out of the way.
func _stamp(at: Vector3, r: float) -> void:
	var got := world.plough(at, func(p: Vector3, w: float) -> bool: return Vector2(p.x - at.x, p.z - at.z).length() < r + w * 0.5 and p.y < at.y + 4.0)
	for g: Array in got:
		for i in 4:
			game.fx.part(Fx.CHUNK, (g[0] as Vector3) + game.fx.rnd(0.5), game.fx.rnd(4.0) + Vector3(0, 5, 0), Vector2(0.24, 0.18), 1.1, Color(0.42, 0.40, 0.38, 1.0), false, Vector3(13, 5, 0))
	if not got.is_empty():
		game.sfx.play_at("crash", at, -2.0, 0.12, 1.1)
	for o: Vector3 in [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
		var c: Cars.Car = world.cars.at(at + o * 0.8 + Vector3(0, 0.6, 0))
		if c and not c.gone and not Cars.KINDS[c.kind] in ["bus", "truck"]:
			var away := (c.at.origin - at)
			away.y = 0.0
			game.truck.toss(c, away.normalized() * 9.0 + vel * 1.4, at)


# ---------------------------------------------------------------- climbing in

func enter() -> void:
	var pl: Player = game.player
	if state != WAIT or pl.ride or pl.carrying:
		return
	state = BOARD
	t = 0.0
	pl.ride = self
	pl.shape.disabled = true
	pl.visible_gun = false
	pl.velocity = Vector3.ZERO
	_from = pl.camera.global_transform
	pl.camera.top_level = true
	pl.camera.global_transform = _from
	look = Vector2(legs, 0.0)
	glass.show()
	game.sfx.play("s9_servo", 0.0, 0.0)
	_dim(true)


## Big pictures for a big machine, but not while it is away
func _dim(on: bool) -> void:
	inside.visible = on and state >= BOOT
	_screens.render_target_update_mode = SubViewport.UPDATE_ONCE if on else SubViewport.UPDATE_DISABLED


func _let_go() -> void:
	var pl: Player = game.player
	pl.ride = null
	pl.shape.disabled = false
	pl.camera.top_level = false
	pl.camera.transform = Transform3D.IDENTITY
	pl.visible_gun = true
	pl.head.rotation.x = 0.0
	pl.rotation = Vector3(0, look.x, 0)
	pl.camera.fov = 70.0
	inside.hide()
	glass.hide()
	_show_body(true)
	_screens.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if game.touch:
		game.touch.skin = {}
		game.touch.queue_redraw()


func _show_body(on: bool) -> void:
	for n: String in ["body", "head", "hatch"]:
		for c in (j[n] as Node3D).find_children("*", "MeshInstance3D", false, false):
			c.visible = on


func eye() -> Vector3:
	return (j.body as Node3D).global_transform * (Rig.spot(model, "Eye") - (j.body.get_meta("at") as Vector3))


## Which way to face when it wakes up: where most of them are, or the way you were looking
func _towards() -> float:
	var sum := Vector3.ZERO
	var me := global_position
	for f: Horde.Foe in game.horde.foes:
		var d := f.pos - me
		d.y = 0.0
		var far := d.length()
		if f.alive and far > 5.0 and far < 85.0:
			sum += d / far * (1.0 / (18.0 + far))
	if sum.length() < 0.02:
		sum = -_from.basis.z
	return atan2(-sum.x, -sum.z)


func _boarding(dt: float) -> void:
	var cam: Camera3D = game.player.camera
	var front := global_transform * Vector3(0, 5.2, -8.0)
	var over := global_transform * Vector3(0, 10.6 - 1.7, -2.6)
	var seat := eye()
	var k := clampf(t / 1.9, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var a := _from.origin.lerp(front, k)
	var b := front.lerp(over, k)
	var c := over.lerp(seat, k)
	var p := a.lerp(b, k).lerp(b.lerp(c, k), k)
	var face := global_transform * Vector3(0, 6.0, 0.6)
	var ahead := seat - global_basis.z * 10.0
	var q0 := _from.basis.get_rotation_quaternion()
	var to := (face - p)
	var q1 := Basis.looking_at(to.normalized() if to.length() > 0.3 else -global_basis.z, Vector3.UP).get_rotation_quaternion()
	var q2 := Basis.looking_at((ahead - seat).normalized(), Vector3.UP).get_rotation_quaternion()
	var q := q0.slerp(q1, smoothstep(0.0, 0.35, k)).slerp(q2, smoothstep(0.66, 0.97, k))
	cam.global_transform = Transform3D(Basis(q), p)
	if t >= 1.9:
		state = BOOT
		t = 0.0
		look = Vector2(legs, -0.12)
		_wake = Vector2(legs, angle_difference(legs, _towards()))
		_show_body(false)
		_dim(true)
		inside.show()
		game.sfx.play("s9_hatch", 0.0, 0.0)
		game.later(0.35, func(): game.sfx.play("s9_boot", 0.0, 0.0))
		if game.touch:
			game.touch.skin = {"grenade": "rocket", "melee": "fist", "jump": "arrows", "fire": "gun", "fire_left": "gun"}
			game.touch.queue_redraw()


# ---------------------------------------------------------------- every frame

func tick(dt: float) -> void:
	if state == AWAY:
		return
	t += dt
	_hurt = maxf(0.0, _hurt - dt * 2.0)
	var gone := not (state == PARKED or state == WAIT and t > 0.1)
	if _solid.disabled != gone:
		_solid.disabled = gone
	match state:
		CALLED:
			if t > 1.2:
				state = FALL
				t = 0.0
				show()
				_show_body(true)
				_drop = 1.9
				_pitch = -0.2
				rotation = Vector3(0, game.player.rotation.y + PI, 0)
				legs = rotation.y
				_mat.set_shader_parameter("glow_power", 0.4)
				game.sfx.play("s9_fall", 0.0, 0.0)
		FALL:
			if t < 1.5:
				_falling(pow(t / 1.5, 1.35))
			else:
				state = WAIT
				t = 0.0
				_impact()
			_pose(dt)
		WAIT:
			var on := smoothstep(0.9, 1.5, t)
			_mat.set_shader_parameter("glow_power", 0.3 + 2.3 * on * (1.0 if t > 1.7 or fmod(t, 0.13) > 0.05 else 0.2))
			if t - dt < 1.0 and t >= 1.0:
				game.sfx.play_at("s9_servo", spot + Vector3(0, 6, 0), 6.0)
				game.hud.banner("CLIMB IN", "It is waiting for you", UI.AMBER, 3.0, true)
			if t < 2.0 and fmod(t, 0.1) < dt:
				game.fx.part(Fx.MIST, global_transform * Vector3(randf_range(-2, 2), 6.0, 1.0), Vector3(0, 2.5, 0), Vector2(1.5, 4.0), 1.2, Color(0.9, 0.9, 0.95, 0.35))
			if t > 75.0:
				_blow_up()
				state = AWAY
				hide()
			_pose(dt)
		PARKED:
			_mat.set_shader_parameter("glow_power", 0.35)
			_pose(dt)
			if t > 2.0 and game.phase != game.Phase.YARD:      # the next wave: it is called back up
				state = HOME
				t = 0.0
				game.sfx.play_at("s9_jet", global_position + Vector3(0, 4, 0), 8.0, 0.0, 0.9)
				game.fx.dust_ring(global_position, 9.0)
		HOME:
			_mat.set_shader_parameter("glow_power", 2.4)
			high = 3.5 * t * t + 2.2 * t * t * t
			global_position.y = world.ground(global_position.x, global_position.z) + high
			_pose(dt)
			for x: float in [-0.7, 0.7]:
				var q := global_transform * Vector3(x, 4.2, 1.6)
				game.fx.part(Fx.FIRE_A, q, Vector3(0, -16, 0), Vector2(1.7, 0.5), 0.3, Color(0.6, 0.8, 1.0, 1.0), true)
				game.fx.part(Fx.SMOKE_B, q - Vector3(0, 2, 0), Vector3(0, -7, 0), Vector2(1.2, 4.0), 1.4, Color(0.6, 0.6, 0.62, 0.45))
			if t > 2.6:
				clear()
		_:
			pass                   # moved by the player's own tick (drive)
	for i in range(_queue.size() - 1, -1, -1):
		_queue[i][0] = float(_queue[i][0]) - dt
		if float(_queue[i][0]) <= 0.0:
			_rocket(_queue[i][1])
			_queue.remove_at(i)


## Called by the player instead of walking and shooting
func drive(dt: float) -> void:
	var pl: Player = game.player
	pl.spawn_guard = 0.0 if state == LIVE else 0.3
	if state == BOARD:
		_pose(dt)
		_boarding(dt)
	elif state == BOOT:
		# It wakes up, and turns to face them
		var far := absf(_wake.y)
		if far > 0.25:
			var k := smoothstep(1.35, 1.7 + far * 0.42, t)
			look.x = _wake.x + _wake.y * k
			legs = look.x
			rotation.y = legs
			if k > 0.0 and k < 1.0:
				_duck_v.x -= signf(_wake.y) * dt * 9.0
				if fmod(t, 0.52) < dt:
					game.sfx.play("s9_step", -5.0, 0.05)
					pl.shake = maxf(pl.shake, 0.34)
		_pose(dt)
		_view(dt, pl)
		if t > (2.2 if far <= 0.25 else 1.9 + far * 0.42):
			state = LIVE
			t = 0.0
			game.progress.count("s9")
			if not game.progress.seen.has("s9_how"):
				game.progress.seen["s9_how"] = 1
				game.hud.hint("Walk over them. Grenade: rockets. Knife: fist. Jump: jets" if game.touch else "Walk over them. %s: rockets. %s: fist. %s: jets" % [game.key_name("grenade"), game.key_name("melee"), game.key_name("jump")], 7.0)
	elif state in [LIVE, LAST]:
		_pilot(dt, pl)
	if riding():
		pl.global_position = Vector3(global_position.x, global_position.y - high + 0.25, global_position.z)
		pl.velocity = vel
		pl.sprinting = false
		pl.rotation.y = look.x
		_draw_wait -= 1
		if _draw_wait <= 0 and state >= BOOT:
			_draw_wait = 3
			_panel.queue_redraw()
			_screens.render_target_update_mode = SubViewport.UPDATE_ONCE
		glass.queue_redraw()


func _pilot(dt: float, pl: Player) -> void:
	var touch: Node = game.touch
	energy -= dt
	salvo = maxf(0.0, salvo - dt)
	fist_wait = maxf(0.0, fist_wait - dt)
	jet_wait = maxf(0.0, jet_wait - dt)
	# Looking
	pl.find_target()
	var turn := pl.take_turn()
	look.x -= turn.x
	look.y = clampf(look.y - turn.y, -0.85, 0.75)
	# Walking
	var input := Input.get_vector("left", "right", "forward", "back")
	if touch:
		input = (input + touch.move_vector).limit_length(1.0)
	var run: bool = Input.is_action_pressed("sprint") or (touch != null and touch.sprint)
	var wish := Basis(Vector3.UP, look.x) * Vector3(input.x, 0, input.y)
	var top := RUN if run and input.y < -0.3 else WALK
	if fist > 0.0:
		top *= 0.35
	var goal := wish * top
	if jet > 0.0:
		goal = vel
	vel.x = lerpf(vel.x, goal.x, minf(1.0, dt * (3.2 if wish.length() > 0.1 else 5.0)))
	vel.z = lerpf(vel.z, goal.z, minf(1.0, dt * (3.2 if wish.length() > 0.1 else 5.0)))
	_step(dt)
	# Hips follow the way it goes; backwards it walks backwards
	var flat := Vector2(vel.x, vel.z)
	if flat.length() > 0.5:
		var way := atan2(-flat.x, -flat.y)
		if absf(angle_difference(look.x, way)) > 1.9:
			way += PI
		legs = lerp_angle(legs, way, minf(1.0, dt * 3.4))
	var twist := angle_difference(legs, look.x)
	if absf(twist) > 1.15:
		legs = look.x - signf(twist) * 1.15
	elif flat.length() < 0.5 and absf(twist) > 0.75:
		legs = lerp_angle(legs, look.x, minf(1.0, dt * 2.2))
	rotation.y = legs
	_weapons(dt, pl)
	_pose(dt)
	_view(dt, pl)
	game.sfx.hum("s9", "s9_engine", global_position + Vector3(0, 5, 0), -5.0 + flat.length() * 0.5, 0.92 + flat.length() * 0.02)
	if pl.in_yard:
		_park()
		return
	# The end
	var low := energy < 4.0 or hull <= 0.0
	if low and state == LIVE:
		state = LAST
		energy = minf(energy, 4.0)
		_alarm = 5
	if state == LAST:
		var n := int(ceil(energy))
		if n < _alarm:
			_alarm = n
			game.sfx.play("s9_alarm", 0.0, 0.0, 1.0 + 0.06 * (4 - n))
			pl.shake = minf(1.0, pl.shake + 0.25)
		if randf() < dt * 9.0:
			game.fx.sparkle(eye() - Basis(Vector3.UP, look.x).z * 2.0 + game.fx.rnd(1.2), Color(1.0, 0.8, 0.5), 5, 5.0)
		if energy <= 0.0:
			_eject()


## In the middle of a wave it stays outside: walking home by accident would be the end of the ride
func _barred(x: float, z: float) -> bool:
	return absf(x) < 30.5 and absf(z) < 30.5 and not game.siege and not game.phase in [game.Phase.FALLBACK, game.Phase.YARD]


func _clear_at(x: float, z: float) -> bool:
	if absf(x) > 240.0 or absf(z) > 240.0 or _barred(x, z):
		return false
	var g := world.ground(global_position.x, global_position.z) + high
	for i in 8:
		var a := i * TAU / 8.0
		if world.height(x + cos(a) * WIDE, z + sin(a) * WIDE) - g > 3.1:
			return false
	return true


func _step(dt: float) -> void:
	var at := global_position
	var n := Vector3(at.x + vel.x * dt, 0, at.z + vel.z * dt)
	if _barred(n.x, n.z) and not _barred(at.x, at.z):
		game.hud.hint("It stays out here until the wave is over", 2.5)
	var was := Vector2(at.x, at.z)
	if _clear_at(n.x, n.z) or not _clear_at(at.x, at.z):
		at.x = n.x
		at.z = n.z
	elif _clear_at(n.x, at.z):
		at.x = n.x
		vel.z *= 0.6
	elif _clear_at(at.x, n.z):
		at.z = n.z
		vel.x *= 0.6
	else:
		vel *= 0.4
	_cruise = lerpf(_cruise, was.distance_to(Vector2(at.x, at.z)) / maxf(dt, 0.001), minf(1.0, dt * 8.0))
	if jet > 0.0:
		_jump(dt)
	at.y = world.ground(at.x, at.z) + high
	global_position = at
	# Cars and street furniture in the way of the shins
	_near -= dt
	if _near <= 0.0 and _cruise > 1.0 and high < 1.5:
		_near = 0.12
		_stamp(at + vel.normalized() * 1.6 - Vector3(0, high, 0), 1.5)


## How it stands: knees bent and one fist on the ground while it waits, upright with you in it
func _pose(dt: float) -> void:
	var down := 1.0
	if state == BOOT:
		down = 1.0 - smoothstep(0.9, 2.0, t)
	elif state in [LIVE, LAST]:
		down = 0.0
	elif state == PARKED:
		down = smoothstep(0.0, 1.2, t)
	var quick := minf(1.0, dt * (14.0 if down == 0.0 else 9.0))
	var flat := _cruise if state in [LIVE, LAST] else 0.0
	var back := 1.0
	if flat > 0.4 and absf(angle_difference(legs, atan2(-vel.x, -vel.z))) > PI * 0.5:
		back = -1.0
	var run := clampf((flat - WALK) / (RUN - WALK), 0.0, 1.0)
	var stride := lerpf(2.9, 3.9, run)
	var amp := clampf(flat / 2.2, 0.0, 1.0) * (1.0 - clampf(high, 0.0, 1.0))
	gait = fposmod(gait + back * flat * dt / (stride * 2.0) * 1.12, 1.0)
	# hips
	var bob := -0.16 * absf(cos(gait * TAU)) * amp + 0.035 * sin(t * 1.7) * (1.0 - amp)
	var crouch := 0.0
	if jet > 0.0 and high < 0.2:
		crouch = 0.9
	var drop := down * 1.75 + 0.16 * amp + crouch + (0.55 * sin(clampf(fist / 0.9, 0.0, 1.0) * PI) if fist > 0.0 else 0.0)
	_drop = lerpf(_drop, drop, quick)
	var hips: Node3D = j.hips
	hips.position = (hips.get_meta("at") as Vector3) + Vector3(0.10 * sin(gait * TAU) * amp, bob - _drop, 0.0)
	_pitch = lerpf(_pitch, -0.20 * down - 0.05 * amp * back - 0.10 * clampf(high * 0.3, 0.0, 1.0), quick)
	hips.rotation = Vector3(_pitch, 0.10 * sin(gait * TAU) * amp, 0.03 * sin(gait * TAU) * amp)
	# feet
	for s: String in ["r", "l"]:
		var r: Array = _rest[s]
		var home: Vector3 = r[3]
		var p := fposmod(gait + (0.0 if s == "r" else 0.5), 1.0)
		var on := 0.58
		var z := 0.0
		var y := 0.0
		var tip := 0.0
		if p < on:
			z = lerpf(-0.5, 0.5, p / on)
		else:
			var q := (p - on) / (1.0 - on)
			z = lerpf(0.5, -0.5, q * q * (3.0 - 2.0 * q))
			y = sin(q * PI) * lerpf(0.65, 0.95, run)
			tip = sin(q * TAU) * -0.35
		var goal := home + Vector3(0, y * amp, z * stride * amp)
		if down > 0.0:
			goal = goal.lerp(home + (Vector3(0.25, 0.0, -0.85) if s == "r" else Vector3(-0.10, 0.30, 1.75)), down)
			tip = lerpf(tip, 0.0 if s == "r" else -0.95, down)
		if high > 0.05:
			goal += Vector3(0, 0.25, 0.9) * clampf(high * 0.5, 0.0, 1.0)
			tip += 0.5 * clampf(high * 0.5, 0.0, 1.0)
		_feet[s] = (_feet[s] as Vector3).lerp(goal, minf(1.0, dt * 22.0))
		_tilt[s] = lerpf(_tilt[s], tip, minf(1.0, dt * 14.0))
		var l := hips.basis.inverse() * ((_feet[s] as Vector3) - hips.position)
		var a := Rig.leg((j["th_" + s] as Node3D).position, l, r[1], r[2], 1.0)
		(j["th_" + s] as Node3D).rotation.x = a.x
		(j["sh_" + s] as Node3D).rotation.x = a.y - a.x
		(j["ft_" + s] as Node3D).rotation.x = -a.y - hips.rotation.x + _tilt[s] * amp if down <= 0.0 else -a.y - hips.rotation.x + _tilt[s]
	# trunk, arms, hatch
	var body: Node3D = j.body
	var yaw := angle_difference(legs, look.x) if state in [LIVE, LAST, BOOT] else 0.0
	body.rotation = Vector3(-_pitch - 0.10 * down, yaw - hips.rotation.y, -hips.rotation.z)
	var aim := look.y if state in [LIVE, LAST] else 0.0
	# with you inside it holds its arms up, where you can see them
	var up_ := 1.0 if state in [LIVE, LAST] else (smoothstep(1.0, 2.1, t) if state == BOOT else 0.0)
	var ul := 0.55 * down + 1.02 * up_ + aim * 0.45
	var fl := -1.25 * down - 0.98 * up_ + aim * 0.55
	if fist > 0.0:
		var k := 1.0 - fist / 0.9
		var up := smoothstep(0.0, 0.32, k) * (1.0 - smoothstep(0.36, 0.52, k))
		var hit := smoothstep(0.36, 0.52, k) * (1.0 - smoothstep(0.70, 1.0, k))
		ul = lerpf(lerpf(ul, 2.3, up), 0.95, hit)
		fl = lerpf(lerpf(fl, 0.9, up), -0.85, hit)
	_arm.ur = lerpf(_arm.ur, -0.35 * down + 1.10 * up_ + aim * 0.45 + 0.05 * sin(gait * TAU) * amp, quick)
	_arm.fr = lerpf(_arm.fr, -0.45 * down - 1.12 * up_ + aim * 0.55, quick)
	_arm.ul = lerpf(_arm.ul, ul - 0.05 * sin(gait * TAU) * amp, minf(1.0, dt * 26.0))
	_arm.fl = lerpf(_arm.fl, fl, minf(1.0, dt * 26.0))
	(j.up_r as Node3D).rotation.x = _arm.ur
	(j.fo_r as Node3D).rotation = Vector3(_arm.fr + 0.012 * fire * randf_range(-1, 1), 0, 0)
	(j.fo_r as Node3D).position = (j.fo_r.get_meta("at") as Vector3) - (j.up_r.get_meta("at") as Vector3) + Vector3(0, 0, 0.09 * fire * randf())
	(j.up_l as Node3D).rotation.x = _arm.ul
	(j.fo_l as Node3D).rotation.x = _arm.fl
	(j.barrel as Node3D).rotation.z += fire * dt * 34.0
	var open_ := 0.0
	if state == WAIT:
		open_ = smoothstep(1.1, 1.8, t)
	elif state == BOARD:
		open_ = 1.0
	_hatch = lerpf(_hatch, open_, minf(1.0, dt * 7.0))
	(j.hatch as Node3D).rotation.x = 1.25 * _hatch
	(j.head as Node3D).rotation = Vector3(0.25 * down, 0.35 * sin(t * 0.8) * (1.0 if state == WAIT else 0.0), 0)
	# a foot comes down
	if amp > 0.35:
		var beat := 0 if gait < 0.5 else 1
		if beat != _beat:
			_beat = beat
			_footfall("r" if (beat == 0) == (back > 0.0) else "l", run)


func _footfall(s: String, run: float) -> void:
	var at := global_transform * ((_rest[s][3] as Vector3) * Vector3(1, 0, 1) + Vector3(0, 0, -1.35))
	at.y = world.ground(at.x, at.z)
	game.sfx.play_at("s9_step", at, 5.0 + 2.0 * run, 0.05)
	game.fx.dust_ring(at, 3.2)
	game.player.shake = minf(0.6, game.player.shake + 0.13 + 0.05 * run)
	_sway_v += Vector3(0.0, -0.75 - 0.3 * run, 0.0)
	_duck_v += Vector2(randf_range(-2.0, 2.0), randf_range(-3.6, 3.6))
	var n := 0
	for f: Horde.Foe in game.horde.around(at + Vector3(0, 0.8, 0), 2.3):
		var to := f.pos - at
		to.y = 0.0
		var big: bool = float(f.kind.st.mass) > 5.0
		game.horde.hurt(f, 420.0 * game.horde.hp_scale, "s9", false, to.normalized(), 4.0)
		if not f.alive and not big:
			n += 1
			if randf() < 0.6:
				f.gone = true
				game.fx.gib(f.body_pos(), f.kind.st.alien, 1.2)
			else:
				game.horde.fling(f, to.normalized() * 7.0 + Vector3.UP * 5.0)
	if n > 0:
		game.sfx.play_at("runover", at, 3.0, 0.1, 0.8)
	if n >= 3:
		game.medals.award("stomp")


# ---------------------------------------------------------------- weapons

func _aim() -> Array:
	var cam: Camera3D = game.player.camera
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var pl: Player = game.player
	if (game.touch or Settings.pad) and Settings.aim_assist and not pl.target.is_empty() and float(pl.target.angle) < 0.075:
		dir = dir.slerp(((pl.target.at as Vector3) - from).normalized(), 0.8)
	return [from, dir.normalized()]


func muzzle() -> Vector3:
	return (j.barrel as Node3D).global_transform * (Rig.spot(model, "Muzzle") - (j.barrel.get_meta("at") as Vector3))


func _weapons(dt: float, pl: Player) -> void:
	var touch: Node = game.touch
	for q: String in ["swap", "reload", "aim_toggle", "ability", "crouch"]:
		pl.pressed(q)
	pl.crouching = false
	# minigun
	var pull: bool = Input.is_action_pressed("fire") or (touch != null and touch.fire_held) or (touch != null and Settings.auto_fire and pl.target_clear and not pl.target.is_empty() and float(pl.target.angle) < 0.05)
	fire = move_toward(fire, 1.0 if pull and state in [LIVE, LAST] else 0.0, dt * (3.4 if pull else 1.6))
	if fire > 0.05:
		game.sfx.hum("s9_gun", "s9_gun", muzzle(), (3.0 if fire > 0.55 and pull else -10.0), 0.55 + 0.45 * fire)
	if fire > 0.55 and pull:
		_shot += dt * 24.0
		while _shot >= 1.0:
			_shot -= 1.0
			_round()
		pl.shake = maxf(pl.shake, 0.16)
		_sway_v += Vector3(randf_range(-0.05, 0.05), randf_range(-0.03, 0.05), 0.10) * dt * 30.0
	# rockets
	if pl.pressed("grenade") and salvo <= 0.0 and state in [LIVE, LAST]:
		_salvo(pl)
	# fist
	if pl.pressed("melee") and fist <= 0.0 and fist_wait <= 0.0 and jet <= 0.0:
		fist = 0.9
		fist_wait = 1.35
		game.sfx.play("s9_servo", -2.0, 0.05, 1.25)
	if fist > 0.0:
		var was := fist
		fist = maxf(0.0, fist - dt)
		if was > 0.45 and fist <= 0.45:
			var at := global_position + Basis(Vector3.UP, look.x) * Vector3(-0.6, 0, -4.6)
			at.y = world.ground(at.x, at.z)
			_slam(at, 8.0, 520.0, 9.0)
	# jets
	if pl.pressed("jump") and jet <= 0.0 and jet_wait <= 0.0 and fist <= 0.0:
		jet = 0.001
		jet_wait = 6.5
		rise = 0.0
		game.sfx.play("s9_jet", 0.0, 0.0)
		var way := vel.normalized() if vel.length() > 1.0 else -Basis(Vector3.UP, look.x).z
		vel = way * 13.0
	locks = locks.filter(func(q): return q[0].alive and t - float(q[1]) < 1.6)


func _round() -> void:
	var a := _aim()
	var from: Vector3 = a[0]
	var dir: Vector3 = (a[1] as Vector3)
	var s := 0.013
	var b := Basis.looking_at(dir, Vector3.UP)
	dir = (dir + b.x * randf_range(-s, s) + b.y * randf_range(-s, s)).normalized()
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 170.0, 1))
	var stop: float = from.distance_to(wall.position) if wall else 170.0
	var struck: Array = game.horde.ray(from, dir, stop, 3, 0.22)
	var end := from + dir * stop
	var o := muzzle()
	var dmg: float = 34.0 * game.horde.hp_scale * (1.0 + 0.015 * game.progress.level)
	for h: Dictionary in struck:
		var f: Horde.Foe = h.foe
		game.fx.hit_flesh(h.at, dir, f.kind.st.alien, h.head)
		var boss: bool = Horde.BOSSES.has(f.who())
		game.horde.hurt(f, dmg * (1.7 if h.head else 1.0) * (2.2 if h.core else 1.0) * (0.42 if boss else 1.0), "s9", h.head, dir, 3.0)
		game.horde.maim(f, int(h.get("limb", -1)), dmg * 2.0, dir)
		game.hud.hit_marker(h.head)
		if not f.alive and randf() < 0.4 and float(f.kind.st.mass) < 5.0 and not f.gone:
			game.horde.fling(f, dir * randf_range(5, 11) + Vector3.UP * randf_range(2, 5))
	if struck.size() >= 3:
		end = struck.back().at
	elif wall:
		game.things.shot(wall, dmg)
		_side += 1
		if _side % 5 == 0:
			game.pop(wall.position, 2.2, dmg)
		else:
			game.fx.hit_wall(wall.position, wall.normal, dir)
	game.fx.trail(o, end, Color(1.0, 0.74, 0.34, 1.0), 0.40, 0.10)
	game.fx.part(Fx.STAR_A if _side % 2 == 0 else Fx.STAR_B, o + dir * 0.4, vel, Vector2(2.4, 3.2) * randf_range(0.8, 1.2), 0.055, Color(1.0, 0.78, 0.45, 1.0), true)
	game.fx.part(Fx.GLOW, o, vel, Vector2(3.4, 2.4), 0.06, Color(1.0, 0.62, 0.28, 0.9), true)
	if randf() < 0.3:
		game.fx.part(Fx.SMOKE_A, o, Vector3(0, 1.5, 0) + vel, Vector2(0.5, 1.8), 0.6, Color(0.7, 0.68, 0.66, 0.35))
	game.fx.muzzle(Color(1.0, 0.72, 0.38), 1.6)
	if randf() < 0.5:
		game.fx.casing((j.fo_r as Node3D).global_position, (j.fo_r as Node3D).global_basis.x * randf_range(3, 5) + Vector3.UP * 3.0)


## Up to eight of them are marked, and each gets a rocket
func _salvo(pl: Player) -> void:
	salvo = 5.5
	locks.clear()
	var cam: Camera3D = pl.camera
	var from := cam.global_position
	var fw := -cam.global_basis.z
	var all := []
	for f: Horde.Foe in game.horde.foes:
		if not f.alive or f.under:
			continue
		var to := f.body_pos() - from
		var d := to.length()
		if d > 95.0 or d < 5.0:
			continue
		var c := to.dot(fw) / d
		if c < 0.80:
			continue
		all.append([(1.0 - c) * 60.0 + d * 0.25 - float(f.kind.st.mass) * 1.6, f])
	all.sort_custom(func(a, b): return a[0] < b[0])
	var picked := []
	for q: Array in all:
		var f: Horde.Foe = q[1]
		if picked.all(func(o): return o.pos.distance_to(f.pos) > 3.2):
			picked.append(f)
		if picked.size() >= 8:
			break
	var i := 0
	for f: Horde.Foe in picked:
		locks.append([f, t + i * 0.06])
		game.later(i * 0.06, func(): game.sfx.play("s9_lock", -4.0, 0.0, 1.0 + 0.04 * i))
		_queue.append([0.42 + i * 0.09, f])
		i += 1
	while i < 8:                    # the rest go where you look
		var p := from + fw * randf_range(28.0, 46.0) + Vector3(randf_range(-9, 9), 0, randf_range(-9, 9))
		p.y = world.height(p.x, p.z)
		_queue.append([0.42 + i * 0.09, p])
		i += 1


func _rocket(who: Variant) -> void:
	var at: Vector3
	if who is Horde.Foe:
		at = (who as Horde.Foe).body_pos() + (who as Horde.Foe).vel * 0.5
	else:
		at = who
	_side += 1
	var q := POD * Vector3(1.0 if _side % 2 == 0 else -1.0, 1, 1) + Vector3(randf_range(-0.4, 0.4), randf_range(-0.25, 0.25), 0)
	var from := (j.body as Node3D).global_transform * (q - (j.body.get_meta("at") as Vector3))
	game.missile(at, 5.2, 330.0 * game.horde.hp_scale, "s9", from)
	game.sfx.play_at("s9_rocket", from, 3.0, 0.08)
	game.fx.part(Fx.FIRE_B, from, (j.body as Node3D).global_basis.z * 6.0, Vector2(1.6, 0.6), 0.25, Color(1.0, 0.85, 0.6, 1.0), true)
	for i in 3:
		game.fx.part(Fx.SMOKE_A, from + (j.body as Node3D).global_basis.z * i * 0.6, (j.body as Node3D).global_basis.z * 4.0, Vector2(0.9, 2.6), 0.9, Color(0.8, 0.78, 0.75, 0.6))
	game.player.shake = minf(0.6, game.player.shake + 0.10)
	_duck_v += Vector2(randf_range(-1.0, 1.0), 2.2)


func _slam(at: Vector3, r: float, dmg: float, lift: float) -> void:
	game.sfx.play("s9_slam", 0.0, 0.04)
	game.player.shake = minf(1.0, game.player.shake + 0.6)
	_sway_v += Vector3(0, -2.0, -0.5)
	_duck_v += Vector2(randf_range(-6, 6), 7.0)
	game.fx.part(Fx.RING, at + Vector3(0, 0.35, 0), Vector3.ZERO, Vector2(2.0, r * 2.9), 0.42, Color(1.0, 0.72, 0.35, 0.95), true)
	game.fx.part(Fx.GLOW, at + Vector3(0, 0.8, 0), Vector3.ZERO, Vector2(r * 0.9, r * 1.6), 0.18, Color(1.0, 0.6, 0.25, 0.9), true)
	for i in 2:
		game.fx.dust_ring(at, r * (0.6 + 0.4 * i))
	for i in 14:
		game.fx.part(Fx.CHUNK, at + game.fx.rnd(1.6), game.fx.rnd(6.0) + Vector3(0, 9, 0), Vector2(0.42, 0.3), 1.5, Color(0.34, 0.33, 0.33, 1.0), false, Vector3(16, 6, 0))
	var n := _shock(at, r, dmg, lift)
	_stamp(at, r * 0.45)
	if n >= 3:
		game.medals.award("stomp")


## Off the ground on four jets, and down again on somebody
func _jump(dt: float) -> void:
	jet += dt
	if jet < 0.16:
		return
	if jet - dt < 0.16:
		rise = 15.5
		game.player.shake = 0.7
		_slam(global_position - Vector3(0, high, 0), 4.5, 260.0, 7.0)
	rise -= 26.0 * dt
	high += rise * dt
	if rise > -4.0:
		for x: float in [-0.7, 0.7]:
			var p := global_transform * Vector3(x, 4.2, 1.6)
			game.fx.part(Fx.FIRE_A, p, Vector3(0, -14, 0) + global_basis.z * 5.0, Vector2(1.5, 0.5), 0.26, Color(0.6, 0.8, 1.0, 1.0), true)
			game.fx.part(Fx.SMOKE_B, p - Vector3(0, 2, 0), Vector3(0, -6, 0), Vector2(1.0, 3.2), 0.8, Color(0.6, 0.6, 0.62, 0.4))
	if high <= 0.0 and rise < 0.0:
		high = 0.0
		jet = 0.0
		rise = 0.0
		vel *= 0.25
		_drop = 1.5
		var at := global_position
		at.y = world.ground(at.x, at.z)
		_slam(at, 10.0, 760.0, 12.0)


func harm(amount: float, from: Vector3, _by: String) -> void:
	if state != LIVE:
		return
	hull -= amount * 0.55
	_hurt = 1.0
	if amount > 6.0:
		_sway_v += (from - eye()).normalized() * -0.4
	if amount > 20.0:
		game.sfx.play("s9_hurt", -4.0, 0.1)
		game.player.shake = minf(0.7, game.player.shake + 0.2)


## Every kill puts a little back into the reactor.
func killed() -> void:
	kills += 1
	energy = minf(MOST, energy + 0.12) if state == LIVE else energy


# ---------------------------------------------------------------- the end

## Home: it kneels down just inside the gate, a little to one side, and lets you out
func _park() -> void:
	var p := global_position
	if maxf(absf(p.x), absf(p.z)) > 19.0:
		var into := Vector3(-signf(p.x), 0, 0) if absf(p.x) > absf(p.z) else Vector3(0, 0, -signf(p.z))
		var gate := into * -26.0
		var aside := Vector3(into.z, 0, -into.x)
		for q: Vector2 in [Vector2(8, 5.5), Vector2(8, -5.5), Vector2(10, 6.5), Vector2(10, -6.5), Vector2(7, 4), Vector2(7, -4), Vector2(9, 0)]:
			p = gate + into * q.x + aside * q.y
			if _bare(p, 2.4):
				break
		legs = atan2(-into.x, -into.z)
	global_position = Vector3(p.x, world.ground(p.x, p.z), p.z)
	rotation.y = legs
	vel = Vector3.ZERO
	_let_go()
	state = PARKED
	t = 0.0
	high = 0.0
	jet = 0.0
	fist = 0.0
	var pl: Player = game.player
	var out := p
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.7, -1.7]:
		out = p + Basis(Vector3.UP, legs + a) * Vector3(0, 0, -6.6)
		if world.can_stand(out.x, out.z):
			break
	pl.global_position = Vector3(out.x, world.height(out.x, out.z) + 0.3, out.z)
	pl.rotation.y = atan2(-(p.x - out.x), -(p.z - out.z))
	pl.head.rotation.x = 0.30
	game.sfx.play("power_down", 0.0, 0.0)
	game.sfx.stop_hum("s9")
	game.sfx.stop_hum("s9_gun")


func _bare(p: Vector3, r: float) -> bool:
	var g := world.ground(p.x, p.z)
	for i in 9:
		var a := i * TAU / 8.0
		var k := 0.0 if i == 8 else r
		if world.height(p.x + cos(a) * k, p.z + sin(a) * k) - g > 0.7:
			return false
	return true


func _eject() -> void:
	var pl: Player = game.player
	var at := eye() + Vector3(0, 2.0, 0)
	var back := Basis(Vector3.UP, look.x).z
	_let_go()
	pl.global_position = at
	pl.velocity = back * 7.5 + Vector3(0, 26.0, 0)
	pl.head.rotation.x = -1.10                      # you see it go from above
	pl.glide = 5.5
	pl.shake = 1.0
	state = AWAY
	game.sfx.stop_hum("s9")
	game.sfx.stop_hum("s9_gun")
	game.sfx.play("s9_jet", 0.0, 0.0, 1.3)
	game.hud.white = maxf(game.hud.white, 0.25)
	_mat.set_shader_parameter("glow_power", 6.0)
	state = WAIT
	t = -9.0
	game.later(0.75, func():
		_blow_up()
		state = AWAY
		hide()
		game.hud.banner("%d DOWN" % kills if kills > 0 else "OUT IN TIME", "What a ride", UI.AMBER, 3.0))


func _blow_up() -> void:
	var at := global_position + Vector3(0, 3.0, 0)
	game.sfx.play("s9_blast", 0.0, 0.0)
	game.sfx.duck(1.0)
	game.player.shake = 1.0
	world.flash(1.0)
	for i in 7:
		var p: Vector3 = at + game.fx.rnd(5.0) * Vector3(1, 0.6, 1)
		game.later(i * 0.07, func(): game.fx.explosion(p, 9.0 if i < 3 else 6.0))
	game.fx.part(Fx.RING, at, Vector3.ZERO, Vector2(4.0, 60.0), 0.8, Color(1.0, 0.7, 0.35, 0.95), true)
	for i in 34:
		game.fx.part(Fx.CHUNK, at + game.fx.rnd(2.5), game.fx.rnd(14.0) + Vector3(0, 15, 0), Vector2(0.8, 0.5), 2.6, Color(0.16, 0.15, 0.15, 1.0), false, Vector3(15, 7, 0))
	for i in 14:
		game.fx.part(Fx.FIRE_B, at + game.fx.rnd(3.0), game.fx.rnd(12.0) + Vector3(0, 9, 0), Vector2(1.8, 0.4), 1.4, Color(1.0, 0.7, 0.4, 1.0), true, Vector3(12, 0, 0))
	_shock(global_position, 17.0, 1500.0, 14.0)
	_stamp(global_position, 7.0)


# ---------------------------------------------------------------- what you see

func _view(dt: float, pl: Player) -> void:
	var cam := pl.camera
	# everything inside hangs on springs
	_sway_v += (-_sway * 150.0 - _sway_v * 13.0) * dt
	_sway += _sway_v * dt
	_duck_v += (-_duck * 210.0 - _duck_v * 5.0) * dt
	_duck += _duck_v * dt
	var sh := pl.shake * pl.shake
	pl.shake = maxf(0.0, pl.shake - dt * 1.7)
	var tilt := Vector3(look.y + _sway.y * 0.02 + randf_range(-1, 1) * sh * 0.020, look.x + randf_range(-1, 1) * sh * 0.016, sin(gait * TAU) * 0.012 * clampf(_cruise / 4.0, 0.0, 1.0) + randf_range(-1, 1) * sh * 0.014)
	cam.global_transform = Transform3D(Basis.from_euler(tilt), eye() + Vector3(0, _sway.y * 0.10, 0))
	cam.fov = lerpf(cam.fov, 74.0 + 6.0 * clampf(high * 0.3, 0.0, 1.0), minf(1.0, dt * 6.0))
	inside.global_transform = Transform3D(cam.global_basis * Basis.from_euler(Vector3(_sway.y * 0.035, -pl.turn_rate.x * 0.004, _sway.x * 0.05)), cam.global_position + cam.global_basis.y * (0.040 - _sway.y * 0.03) + cam.global_basis.z * _sway.z * 0.05)
	(j.duck as Node3D).rotation = Vector3(_duck.y * 0.16, 0, _duck.x * 0.18)
	(j.duck as Node3D).position = (j.duck.get_meta("at") as Vector3) + Vector3(0, absf(_duck.y) * 0.012, 0)
	var input := Input.get_vector("left", "right", "forward", "back")
	if game.touch:
		input = (input + game.touch.move_vector).limit_length(1.0)
	(j.stick_l as Node3D).rotation = Vector3(input.y * 0.30, 0, -input.x * 0.30).lerp((j.stick_l as Node3D).rotation, 0.8)
	(j.stick_r as Node3D).rotation = Vector3(clampf(pl.turn_rate.y * 0.10, -0.3, 0.3), 0, clampf(-pl.turn_rate.x * 0.10, -0.3, 0.3)).lerp((j.stick_r as Node3D).rotation, 0.8)
	var size_: Vector2 = game.get_viewport().get_visible_rect().size
	var on := 1.0 if state != BOOT else smoothstep(0.7, 1.3, t)
	RenderingServer.global_shader_parameter_set("cabin", Vector4(0.93, clampf(size_.x / maxf(1.0, size_.y) / 1.78, 0.78, 1.35) * 0.90, on, maxf(1.0 if state == LAST and fmod(t, 0.5) < 0.25 else 0.0, _hurt * 0.5)))


## The three screens: armour, reactor, weapons. Seen at a flat angle, so everything is drawn half as high again.
func _draw_panel() -> void:
	var c := _panel
	var teal := Color(0.35, 0.95, 1.0)
	var bad := Color(1.0, 0.32, 0.22)
	c.draw_rect(Rect2(0, 0, 704, 114), Color(0.010, 0.030, 0.045))
	var k := clampf(hull / hull_max, 0.0, 1.0)
	var col := teal if k > 0.35 else bad
	# left: hull
	UI.icon(c, "s9", Vector2(40, 58), 29.0, Color(col, 0.35 + 0.65 * k))
	UI.write(c, Vector2(187, 45), "%d%%" % int(ceil(k * 100.0)), 38, col, UI.head, HORIZONTAL_ALIGNMENT_RIGHT, false)
	UI.write(c, Vector2(92, 68), "HULL", 19, Color(col, 0.75), UI.bold, HORIZONTAL_ALIGNMENT_LEFT, false)
	for i in 10:
		c.draw_rect(Rect2(92 + i * 9.4, 78, 6.6, 24), Color(col, 0.95 if float(i) / 10.0 < k else 0.13))
	# middle: reactor
	var o := 200.0
	var e := clampf(energy / SECONDS, 0.0, 1.0)
	var warn := energy < 10.0
	var ec := bad if warn else Color(1.0, 0.76, 0.30)
	if not warn or fmod(t, 0.5) < 0.32:
		UI.write(c, Vector2(o + 292, 60), "%0.1f" % maxf(0.0, energy), 66, ec, UI.head, HORIZONTAL_ALIGNMENT_RIGHT, false)
	UI.write(c, Vector2(o + 14, 32), "REACTOR", 20, Color(ec, 0.85), UI.bold, HORIZONTAL_ALIGNMENT_LEFT, false)
	UI.write(c, Vector2(o + 14, 62), "%d" % kills, 34, Color(1, 1, 1, 0.92), UI.head, HORIZONTAL_ALIGNMENT_LEFT, false)
	UI.write(c, Vector2(o + 22 + UI.width(str(kills), 34, UI.head), 62), "DOWN", 18, Color(1, 1, 1, 0.55), UI.bold, HORIZONTAL_ALIGNMENT_LEFT, false)
	for i in 24:
		c.draw_rect(Rect2(o + 14 + i * 11.6, 80, 8, 22), Color(ec, 0.95 if float(i) / 24.0 < e else 0.12))
	# right: weapons
	o = 508.0
	for q: Array in [[0, "rocket", 1.0 - salvo / 5.5], [1, "fist", 1.0 - fist_wait / 1.35], [2, "arrows", 1.0 - jet_wait / 6.5]]:
		var y := 22.0 + int(q[0]) * 35.0
		var full: bool = float(q[2]) >= 0.999
		UI.icon(c, q[1], Vector2(o + 28, y), 14.5, teal if full else Color(teal, 0.35))
		c.draw_rect(Rect2(o + 58, y - 7, 122, 14), Color(teal, 0.13))
		c.draw_rect(Rect2(o + 58, y - 7, 122 * clampf(q[2], 0.0, 1.0), 14), Color(teal, 0.9 if full else 0.45))


const BOOT_WORDS := ["REACTOR", "GYROS", "WEAPONS", "NEURAL LINK"]

func _draw_glass() -> void:
	var c := glass
	var s := c.size
	var mid := s * 0.5
	if state == BOARD:
		var k := smoothstep(1.55, 1.9, t)
		c.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, k))
		return
	if state == BOOT:
		var dark := 1.0 - smoothstep(0.95, 1.25, t)
		if t > 0.9 and t < 1.3 and fmod(t, 0.09) < 0.04:
			dark = maxf(dark, 0.7)
		c.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, dark))
		var teal := Color(0.45, 1.0, 0.95, 1.0 - smoothstep(1.7, 2.1, t))
		for i in BOOT_WORDS.size():
			if t > 0.25 + i * 0.17:
				UI.write(c, Vector2(mid.x - 150, mid.y - 60 + i * 36), BOOT_WORDS[i], 28, teal, UI.bold)
				if t > 0.37 + i * 0.17:
					UI.write(c, Vector2(mid.x + 150, mid.y - 60 + i * 36), "OK", 28, teal, UI.head, HORIZONTAL_ALIGNMENT_RIGHT)
		if t > 1.15:
			UI.write(c, Vector2(mid.x, mid.y + 118), "IRONCLAD ONLINE", 46, Color(1.0, 0.76, 0.30, 1.0 - smoothstep(1.9, 2.2, t)), UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var cam: Camera3D = game.player.camera
	var col := Color(0.55, 1.0, 0.95, 0.9)
	var pl: Player = game.player
	if not pl.target.is_empty() and float(pl.target.angle) < 0.05:
		col = Color(1.0, 0.42, 0.30, 0.95)
	# the big reticle
	var r := 34.0 + 10.0 * fire
	for i in 4:
		c.draw_arc(mid, r, i * PI * 0.5 + 0.28, (i + 1) * PI * 0.5 - 0.28, 10, col, 3.0, true)
	UI.dot(c, mid, 2.6, col)
	for q: float in [-1.0, 1.0]:
		c.draw_line(mid + Vector2(q * (r + 8), 0), mid + Vector2(q * (r + 34), 0), Color(col, 0.6), 2.0)
	# where the rockets are going
	for q: Array in locks:
		var f: Horde.Foe = q[0]
		var age := t - float(q[1])
		if age < 0.0 or cam.is_position_behind(f.body_pos()):
			continue
		var p := cam.unproject_position(f.body_pos())
		var w := lerpf(70.0, 26.0, smoothstep(0.0, 0.18, age))
		var red := Color(1.0, 0.35, 0.22, 1.0 - smoothstep(1.1, 1.6, age))
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			c.draw_line(p + d * w, p + d * w - Vector2(d.x * 13.0, 0), red, 3.0)
			c.draw_line(p + d * w, p + d * w - Vector2(0, d.y * 13.0), red, 3.0)
	if state == LAST and fmod(t, 0.5) < 0.32:
		UI.write(c, Vector2(mid.x, s.y * 0.36), "REACTOR CRITICAL" if hull > 0.0 else "HULL BREACH", 48, Color(1.0, 0.30, 0.22), UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		UI.write(c, Vector2(mid.x, s.y * 0.36 + 58.0), "EJECTING IN %d" % maxi(1, int(ceil(energy))), 30, Color.WHITE, UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
