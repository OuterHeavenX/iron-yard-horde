class_name Dog
extends Node3D
## Rusty. A robot, but nobody has told him. He runs next to you, bites what comes near, shoots from his back once somebody
## has given him a gun, fetches what is lying about, and gets better at all of it.

const LEGS := {"fl": Vector2(0.20, -0.34), "fr": Vector2(-0.20, -0.34), "bl": Vector2(0.185, 0.34), "br": Vector2(-0.185, 0.34)}
const FOOT := 0.04                 # where a paw's middle is when it stands
const MOST := 10

enum {FOLLOW, FIGHT, FETCH, DOWN, HOME, PET, RIDE}

var game: Node
var world: World
var model: Node3D
var body := Node3D.new()
var head: Node3D
var jaw: Node3D
var tail: Node3D
var gun: Node3D
var up := {}
var low := {}
var _rest := {}                    # leg -> [hip, upper as modelled, lower as modelled] (side view)
var rank := 0                      # of the kennel; 0: no dog yet
var state := HOME
var hp := 100.0
var max_hp := 100.0
var foe: Horde.Foe
var want: Object                   # what he is after
var bag := {"scrap": 0}
var at := Vector3.ZERO
var yaw := 0.0
var vel := Vector3.ZERO
var gait := 0.0
var t := 0.0
var bite := 0.0
var cool := 0.0
var shots := 0.0
var look := 0.0
var leap := 0.0                    # 0..1 while in the air
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var talk := 4.0
var wag := 0.3
var mend := 0.0
var stuck := 0.0
var _fall := 0.0
var _path := PackedVector3Array()
var _path_wait := 0.0
var _nod := 0.0
var _heat := 0.0
var _mat: ShaderMaterial


func setup(g: Node) -> void:
	game = g
	world = g.world
	add_child(body)
	model = Props.make("dog", "gadgets", true)
	_mat = model.get_meta("mat")
	body.add_child(model)
	head = Rig.joint(model, "head", "Neck")
	jaw = Rig.joint(model, "jaw", "Jaw", head)
	# whatever sits on the collar turns with the neck
	var collar := model.find_child("collar", true, false) as Node3D
	collar.get_parent().remove_child(collar)
	head.add_child(collar)
	collar.position = -(head.get_meta("at") as Vector3)
	tail = Rig.joint(model, "tail", "Tail")
	gun = Rig.joint(model, "gun", "Gun")
	for k: String in LEGS:
		var hip := Rig.spot(model, "Up_" + k)
		var knee := Rig.spot(model, "Lo_" + k)
		up[k] = Rig.joint(model, "up_" + k, "Up_" + k)
		low[k] = Rig.joint(model, "lo_" + k, "Lo_" + k, up[k])
		var foot := Vector3(knee.x, FOOT, knee.z + (0.13 if k[0] == "b" else -0.11))
		_rest[k] = [hip, Vector2(-(knee.z - hip.z), knee.y - hip.y), Vector2(-(foot.z - knee.z), foot.y - knee.y), foot]
	refresh()
	home()


func refresh() -> void:
	rank = game.progress.base_rank("kennel")
	visible = rank > 0
	gun.visible = rank >= 2
	(model.find_child("armor", true, false) as Node3D).visible = rank >= 3
	for c in head.get_children():
		if str(c.name).begins_with("collar"):
			c.visible = rank >= 3
	max_hp = (150.0 + 32.0 * lv()) * (1.7 if rank >= 3 else 1.0)


func lv() -> int:
	return clampi(int(game.progress.dog.get("level", 1)), 1, MOST)


static func need(l: int) -> int:
	return 70 + 60 * l + 32 * l * l


func learn(n: int) -> void:
	var d: Dictionary = game.progress.dog
	if int(d.get("level", 1)) >= MOST:
		return
	d["xp"] = int(d.get("xp", 0)) + n
	while int(d.get("level", 1)) < MOST and int(d.xp) >= need(int(d.get("level", 1))):
		d.xp = int(d.xp) - need(int(d.get("level", 1)))
		d["level"] = int(d.get("level", 1)) + 1
		refresh()
		hp = max_hp
		game.hud.banner("RUSTY   LEVEL %d" % int(d.level), "Bites harder, takes more", UI.CYAN, 2.4)
		game.sfx.play_at("dog_happy", at, 4.0)
		wag = 3.0


## In front of his house
func home() -> void:
	refresh()
	hp = max_hp
	if rank == 0:
		return
	var q: Array = game.base.spot("kennel", "Dog")
	at = Vector3(q[0], q[1], q[2])
	yaw = float(q[3]) + PI
	vel = Vector3.ZERO
	state = HOME
	foe = null
	want = null
	leap = 0.0
	_path.clear()
	_put()


func clear() -> void:
	home()


func near(p: Vector3) -> bool:
	return rank > 0 and visible and state in [HOME, FOLLOW, DOWN] and at.distance_to(p) < 2.3


## Good boy.
func pet() -> void:
	state = PET
	t = 0.0
	vel = Vector3.ZERO
	wag = 5.0
	game.sfx.play_at("dog_happy", at, 5.0)
	game.progress.count("pets")
	for i in 5:
		game.later(0.25 + i * 0.22, func(): game.fx.part(Fx.STAR_A, at + Vector3(randf_range(-0.3, 0.3), 1.0, randf_range(-0.3, 0.3)), Vector3(0, 0.9, 0), Vector2(0.25, 0.1), 0.8, Color(1.0, 0.45, 0.6, 1.0), true))


# ---------------------------------------------------------------- thinking

func tick(dt: float) -> void:
	if rank == 0:
		return
	t += dt
	cool -= dt
	shots -= dt
	look -= dt
	talk -= dt
	wag = maxf(0.0, wag - dt)
	bite = maxf(0.0, bite - dt * 3.2)
	_heat = maxf(0.0, _heat - dt * 7.0)
	var pl: Player = game.player
	var me := pl.global_position
	if game.phase == game.Phase.TITLE or game.phase == game.Phase.DEAD:
		return
	if state not in [DOWN, PET] and hp < max_hp:
		hp = minf(max_hp, hp + max_hp * 0.02 * dt)
	match state:
		HOME:
			# waits for you to go out
			if not pl.in_yard or me.distance_to(at) < 7.0 and me.distance_to(at) > 3.0 and pl.velocity.length() > 3.0:
				state = FOLLOW
			elif talk <= 0.0:
				talk = randf_range(9.0, 20.0)
				wag = 2.0
				game.sfx.play_at("dog_bark", at, -4.0)
			_go(at, 0.0, dt)
			if me.distance_to(at) < 9.0:
				yaw = lerp_angle(yaw, atan2(at.x - me.x, at.z - me.z), minf(1.0, dt * 3.0))
		PET:
			_go(at, 0.0, dt)
			yaw = lerp_angle(yaw, atan2(at.x - me.x, at.z - me.z), minf(1.0, dt * 6.0))
			if t > 1.7:
				state = FOLLOW
		RIDE:
			var truck: Truck = game.truck
			if not truck.driven or not truck.alive:
				state = FOLLOW
				at = truck.global_transform * Vector3(-2.2, 0, 1.6)
			else:
				at = truck.lean.global_transform * Vector3(0.0, 1.04, 1.78)
				yaw = truck.rotation.y
				vel = Vector3.ZERO
				gait = 0.0
				_hunt()
				_shoot(dt)
		DOWN:
			_down(dt, me)
		FOLLOW, FIGHT, FETCH:
			_out(dt, pl, me)
	_put()
	_pose(dt)


func _out(dt: float, pl: Player, me: Vector3) -> void:
	var far := at.distance_to(me)
	if pl.ride and game.truck.driven:
		if far < 5.5 and absf(game.truck.speed) < 10.0:
			state = RIDE
			game.sfx.play_at("dog_bark", at, 0.0)
			return
	if far > 46.0:
		_catch_up(me)
		return
	_hunt()
	if leap > 0.0:
		_jump(dt)
		return
	if foe and not (pl.ride and far > 14.0):
		state = FIGHT
		var to := foe.pos - at
		var d := Vector2(to.x, to.z).length()
		var reach := 1.5 + float(foe.kind.st.radius) * foe.size
		if d < reach + 0.2 and absf(to.y) < 2.2 and cool <= 0.0:
			_bite()
		elif d > 2.8 and d < 6.0 and cool <= 0.0 and absf(to.y) < 1.6 and float(foe.kind.st.mass) < 5.0:
			leap = 0.001            # he jumps at the small ones
			_from = at
			_to = foe.pos - Vector3(to.x, 0, to.z).normalized() * 0.7
			game.sfx.play_at("dog_attack", at, 2.0)
		_go(foe.pos, 9.0 if d > reach - 0.3 else 0.0, dt)
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z), minf(1.0, dt * 10.0))
		_shoot(dt)
		return
	_shoot(dt)
	var i: Pickups.Item = _nearest_item(me)
	if i:
		state = FETCH
		want = i
		if at.distance_to(i.pos) < 1.2:
			game.pickups.fetch(i)
			_nod = 1.0
			learn(2)
			game.progress.count("fetched")
			if randf() < 0.4:
				game.sfx.play_at("dog_happy", at, -2.0)
		else:
			_go(i.pos, 9.5, dt)
		return
	state = FOLLOW
	want = null
	# at your side, a little ahead
	var side := pl.global_basis.x * (1.9 if sin(float(get_instance_id() % 7)) > 0.0 else -1.9)
	var goal := me + side - pl.global_basis.z * 1.6
	if not world.can_stand(goal.x, goal.z) and not pl.in_yard:
		goal = me - pl.global_basis.z * 0.5
	var d := Vector2(goal.x - at.x, goal.z - at.z).length()
	_go(goal, 0.0 if d < 1.1 else clampf(1.6 + d * 1.7, 2.0, 12.5), dt)
	if d < 1.1:
		yaw = lerp_angle(yaw, pl.rotation.y, minf(1.0, dt * 2.0))
	if pl.in_yard and game.phase == game.Phase.YARD and far > 12.0 and pl.velocity.length() < 1.0 and me.distance_to(Vector3.ZERO) < 26.0:
		var q: Array = game.base.spot("kennel", "Dog")
		var house := Vector3(q[0], q[1], q[2])
		if at.distance_to(house) < 6.0:
			state = HOME


## The one that is nearest to you, or to him
func _hunt() -> void:
	if foe and (not foe.alive or foe.under or foe.pos.distance_to(at) > 24.0):
		foe = null
	if look > 0.0:
		return
	look = 0.32
	var me: Vector3 = game.player.global_position
	var bs := 17.0
	var best: Horde.Foe
	if game.player.in_yard:
		foe = null
		return
	for f: Horde.Foe in game.horde.foes:
		if not f.alive or f.under or f.state == Horde.SPAWN or f.pos.y - at.y > 3.2:
			continue
		var s := f.pos.distance_to(at) * 0.6 + f.pos.distance_to(me) * 0.55 + (4.0 if float(f.kind.st.mass) > 5.0 else 0.0) - (5.0 if f.name == "screamer" else 0.0) - (2.0 if f == foe else 0.0)
		if s < bs:
			bs = s
			best = f
	if best and best != foe and randf() < 0.3 and talk < 0.0:
		talk = randf_range(3.0, 7.0)
		game.sfx.play_at("dog_growl", at, 0.0)
	foe = best


func _power() -> float:
	return (1.0 + 0.16 * (lv() - 1)) * (1.0 + 0.06 * game.progress.crew("kennel")) * pow(game.horde.hp_scale, 0.92)


func _bite() -> void:
	bite = 1.0
	cool = 0.62
	var f := foe
	game.sfx.play_at("dog_bite", at, 2.0, 0.12)
	if randf() < 0.4:
		game.sfx.play_at("dog_attack", at, 0.0)
	game.later(0.12, func():
		if not f.alive or f.pos.distance_to(at) > 4.2:
			return
		var dir := (f.pos - at).normalized()
		game.fx.hit_flesh(f.body_pos(), dir, f.kind.st.alien, false)
		if rank >= 3 and f != game.horde.boss:
			f.chill = maxf(f.chill, 1.2)
			if float(f.kind.st.mass) < 5.0 and f.state != Horde.CLIMBING and not f.name in ["burrower", "harbinger"]:
				f.state = Horde.HIT
				f.t = 0.0
				f.play(f.kind.clips.hit, 0.08)
			game.chain(f, f.body_pos(), 12.0 * _power(), 2, Color(0.35, 0.85, 1.0))
		game.horde.hurt(f, 46.0 * _power(), "dog", false, dir, 2.0))


func _jump(dt: float) -> void:
	leap += dt / 0.42
	at = _from.lerp(_to, minf(leap, 1.0))
	at.y += sin(minf(leap, 1.0) * PI) * 0.95
	vel = (_to - _from) / 0.42
	if leap >= 1.0:
		leap = 0.0
		if foe and foe.alive:
			_bite()
			foe.push += (foe.pos - _from).normalized() * 4.0


func _shoot(dt: float) -> void:
	if rank < 2:
		return
	var aim: Horde.Foe = foe
	if aim == null or shots > 0.0:
		return
	var from := gun.global_transform * Vector3(0.025 if fmod(t, 0.3) < 0.15 else -0.025, 0.02, -0.36)
	var to := aim.body_pos()
	if from.distance_to(to) > 26.0 or from.distance_to(to) < 1.6:
		return
	if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty():
		shots = 0.35
		return
	shots = 0.16
	_heat = 1.0
	game.fx.trail(from, to, Color(0.55, 0.9, 1.0, 0.9), 0.04, 0.08)
	game.fx.flash_star(from, Color(0.6, 0.9, 1.0), 0.24)
	if randf() < 0.5:
		game.sfx.play_at("turret", from, -5.0, 0.08, 1.35)
	game.horde.hurt(aim, 9.0 * _power(), "dog", false, (to - from).normalized(), 0.3)


func _nearest_item(me: Vector3) -> Pickups.Item:
	var best: Pickups.Item
	var bd := 15.0 + 0.8 * lv()
	for i: Pickups.Item in game.pickups.items:
		if game.pickups.wanted(i.kind) and i.age > 0.7 and i.pos.distance_to(me) < 24.0 + lv():
			var d := i.pos.distance_to(at)
			if d < bd and absf(i.pos.y - at.y) < 1.6:
				bd = d
				best = i
	return best


## Too far behind: he finds his own way round, and is there when you look again.
func _catch_up(me: Vector3) -> void:
	for k in 24:
		var p: Vector3 = me + Vector3(randf_range(-9, 9), 0, randf_range(-9, 9)) + game.player.global_basis.z * 7.0
		if world.can_stand(p.x, p.z) and absf(world.height(p.x, p.z) - me.y) < 1.6 and not game.player.camera.is_position_in_frustum(p):
			at = Vector3(p.x, world.height(p.x, p.z), p.z)
			vel = Vector3.ZERO
			_path.clear()
			return


# ---------------------------------------------------------------- hurt

func harm(amount: float) -> void:
	if rank == 0 or state in [DOWN, HOME, PET, RIDE] or game.phase_safe():
		return
	hp -= amount
	if hp <= 0.0:
		hp = 0.0
		state = DOWN
		t = 0.0
		mend = 0.0
		foe = null
		game.sfx.play_at("dog_hurt", at, 5.0)
		game.hud.banner("RUSTY IS DOWN", "Stand next to him to get him going again", UI.RED, 2.4, true)
		game.fx.sparkle(at + Vector3(0, 0.5, 0), Color(1.0, 0.8, 0.4), 14, 4.0)
	elif randf() < 0.25:
		game.sfx.play_at("dog_hurt", at, -3.0)


func _down(dt: float, me: Vector3) -> void:
	vel = Vector3.ZERO
	if randf() < dt * 5.0:
		game.fx.sparkle(at + Vector3(0, 0.45, 0), Color(1.0, 0.8, 0.4), 2, 2.0)
	if at.distance_to(me) < 2.5 and game.player.alive:
		mend += dt / 1.5
		if mend >= 1.0:
			state = FOLLOW
			hp = max_hp * 0.6
			wag = 3.0
			game.sfx.play_at("dog_happy", at, 4.0)
			game.hud.points("GOOD BOY", UI.GREEN)
	else:
		mend = maxf(0.0, mend - dt * 0.5)
		if t > 34.0:                # after a while he starts up again by himself
			state = FOLLOW
			hp = max_hp * 0.4


# ---------------------------------------------------------------- getting about

func _go(goal: Vector3, sp: float, dt: float) -> void:
	var to := Vector2(goal.x - at.x, goal.z - at.z)
	var dir := to.normalized() if to.length() > 0.05 else Vector2.ZERO
	# Something in the way: ask for a route
	_path_wait -= dt
	if sp > 0.0 and to.length() > 3.0:
		if stuck > 0.35 and _path_wait <= 0.0:
			_path_wait = 1.2
			stuck = 0.0
			_path = game.missions.route(at, goal) if not game.player.in_yard else PackedVector3Array()
		while not _path.is_empty() and Vector2(_path[0].x - at.x, _path[0].z - at.z).length() < 1.4:
			_path.remove_at(0)
		if not _path.is_empty():
			dir = Vector2(_path[0].x - at.x, _path[0].z - at.z).normalized()
	else:
		_path.clear()
	var v := dir * sp
	vel.x = lerpf(vel.x, v.x, minf(1.0, dt * 9.0))
	vel.z = lerpf(vel.z, v.y, minf(1.0, dt * 9.0))
	var n := at + Vector3(vel.x, 0, vel.z) * dt
	var was := at
	if _open(n.x, n.z):
		at.x = n.x
		at.z = n.z
	elif _open(n.x, at.z):
		at.x = n.x
	elif _open(at.x, n.z):
		at.z = n.z
	if sp > 0.0 and was.distance_to(at) < sp * dt * 0.3:
		stuck += dt
	else:
		stuck = maxf(0.0, stuck - dt * 0.5)
	var g := _floor(at.x, at.z)
	if at.y > g + 0.3:
		_fall += 18.0 * dt
		at.y = maxf(g, at.y - _fall * dt)
	else:
		_fall = 0.0
		at.y = lerpf(at.y, g, minf(1.0, dt * 14.0))
	var flat := Vector2(vel.x, vel.z)
	if flat.length() > 0.6:
		yaw = lerp_angle(yaw, atan2(-flat.x, -flat.y), minf(1.0, dt * 11.0))


func _floor(x: float, z: float) -> float:
	if maxf(absf(x), absf(z)) < 26.0 and state in [HOME, PET]:
		var q: Array = game.base.spot("kennel", "Dog")
		if Vector2(x - float(q[0]), z - float(q[2])).length() < 1.0:
			return float(q[1])
	return game.horde.smooth_height(x, z)


func _open(x: float, z: float) -> bool:
	var up_ := world.height(x, z) - at.y
	return up_ < 0.85 and up_ > -4.0 and absf(x) < 250.0 and absf(z) < 250.0


func _put() -> void:
	global_position = at
	rotation = Vector3(0, yaw, 0)


# ---------------------------------------------------------------- the body

func _pose(dt: float) -> void:
	var flat := Vector2(vel.x, vel.z).length()
	var run := clampf((flat - 3.2) / 4.0, 0.0, 1.0)
	var stride := lerpf(0.46, 0.92, run)
	gait = fmod(gait + flat * dt / (stride * 2.0), 1.0)
	var down := 1.0 if state == DOWN else 0.0
	var sit := 1.0 if state in [HOME, PET] and flat < 0.4 else 0.0
	_mat.set_shader_parameter("glow_power", 1.6 if state != DOWN else 0.25 + 0.2 * sin(t * 9.0))
	# Trunk: breathes, bounds when he runs, lies on its side when he is down
	var bob := sin(gait * TAU * 2.0) * 0.022 * clampf(flat, 0.0, 1.0) * (1.0 - run) + absf(sin(gait * TAU)) * 0.075 * run + sin(t * 2.0) * 0.004
	var pitch := sin(gait * TAU + 0.7) * 0.11 * run + (0.30 * sit) + (0.42 * sin(leap * PI) - 0.2 if leap > 0.0 else 0.0)
	body.position = body.position.lerp(Vector3(0, bob - 0.19 * sit - 0.40 * down, 0.0), minf(1.0, dt * 14.0))
	body.rotation = Vector3(lerp_angle(body.rotation.x, pitch, minf(1.0, dt * 12.0)), 0, lerp_angle(body.rotation.z, 1.25 * down, minf(1.0, dt * 6.0)))
	var i := 0
	for k: String in LEGS:
		var r: Array = _rest[k]
		var hip: Vector3 = r[0]
		var foot: Vector3 = r[3]
		# trot: opposite legs together; gallop: front and hind pairs one after the other
		var trot := 0.0 if k in ["fl", "br"] else 0.5
		var gallop: float = {"fl": 0.0, "fr": 0.12, "bl": 0.52, "br": 0.62}[k]
		var p := fposmod(gait + lerpf(trot, gallop, run), 1.0)
		var on := lerpf(0.60, 0.42, run)
		var z := 0.0
		var y := 0.0
		if p < on:
			z = lerpf(-0.5, 0.5, p / on)
		else:
			var q := (p - on) / (1.0 - on)
			z = lerpf(0.5, -0.5, q * q * (3.0 - 2.0 * q))
			y = sin(q * PI) * lerpf(0.10, 0.20, run)
		var amp := clampf(flat / 1.2, 0.0, 1.0)
		var goal := Vector3(foot.x, foot.y + y * amp, foot.z + z * stride * amp * 0.72)
		if leap > 0.0:
			goal = Vector3(foot.x, foot.y + 0.18, foot.z + (-0.30 if k[0] == "f" else 0.34))
		if sit > 0.0 and k[0] == "b":
			goal = Vector3(foot.x, foot.y, foot.z - 0.16)
		if down > 0.0:
			goal = Vector3(foot.x, foot.y + 0.10 + 0.03 * sin(t * 13.0 + i), foot.z + (0.16 if k[0] == "f" else -0.10))
		# from standing on the street into the leaning trunk
		var b := body.basis.inverse() * (goal - body.position)
		var a := Rig.leg(hip, b, r[1], r[2], -1.0 if k[0] == "f" else 1.0)
		(up[k] as Node3D).rotation.x = lerp_angle((up[k] as Node3D).rotation.x, a.x, minf(1.0, dt * 26.0))
		(low[k] as Node3D).rotation.x = lerp_angle((low[k] as Node3D).rotation.x, a.y - a.x, minf(1.0, dt * 26.0))
		i += 1
	# Head: looks at what he is after, or at you
	_nod = maxf(0.0, _nod - dt * 2.4)
	var eye := Vector3.ZERO
	var goal_ := Vector3.INF
	if foe:
		goal_ = foe.body_pos()
	elif state == FETCH and want:
		goal_ = (want as Pickups.Item).pos
	elif state != DOWN and (flat < 2.0 or fmod(t, 7.0) < 0.7):      # on the move he only glances at you
		goal_ = game.player.global_position + Vector3(0, 1.4, 0)
	if goal_ != Vector3.INF:
		var l := body.global_transform.affine_inverse() * goal_ - (head.get_meta("at") as Vector3)
		eye = Vector3(clampf(atan2(l.y, Vector2(l.x, l.z).length()), -0.6, 0.7), clampf(atan2(-l.x, -l.z), -0.95, 0.95), 0)
	eye.x += -0.5 * sin(bite * PI) - 0.8 * sin(_nod * PI) + 0.05 * sin(t * 1.7)
	eye.z = 0.32 * sin(t * 2.2) if state == PET else 0.0
	head.rotation = head.rotation.lerp(eye, minf(1.0, dt * 9.0))
	jaw.rotation.x = -(0.62 * sin(clampf(bite * 1.4, 0.0, 1.0) * PI) + (0.12 + 0.05 * sin(t * 9.0) if flat > 5.0 or state in [HOME, PET] else 0.0))
	# Tail
	var glad := 1.0 if state == PET or wag > 0.0 else (0.45 if state in [HOME, FOLLOW] else 0.12)
	tail.rotation = Vector3(-0.2 * run + 0.5 * down, sin(t * (17.0 if glad > 0.9 else 9.0)) * 0.62 * glad, 0)
	if rank >= 2:
		var g := Vector3.ZERO
		if foe:
			var l := body.global_transform.affine_inverse() * foe.body_pos() - (gun.get_meta("at") as Vector3)
			g = Vector3(clampf(atan2(l.y, Vector2(l.x, l.z).length()), -0.35, 0.9), atan2(-l.x, -l.z), 0)
		gun.basis = Basis(Vector3.UP, lerp_angle(gun.rotation.y, g.y, minf(1.0, dt * 14.0))) * Basis(Vector3.RIGHT, g.x)
	if flat > 1.0 and game.player.global_position.distance_to(at) < 14.0:
		var beat := int(gait * 2.0)
		if beat != _beat:
			_beat = beat
			game.sfx.play_at("dog_step", at, -8.0 + 4.0 * run, 0.12)

var _beat := 0
