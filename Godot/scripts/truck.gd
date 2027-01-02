class_name Truck
extends CharacterBody3D
## The old army truck from the garage. Drive it out through the gate, ram whatever is in the way, and shoot from the roof.
## While you drive, the truck moves you and the camera (Player.ride).

const TOP := 17.5                  # metres a second
const NITRO := 27.0
const BASE := 3.2                  # between the axles
const HALF := Vector2(1.12, 2.75)  # how far it reaches from the middle
const PAD := Vector3(9.5, 0.0, 12.5)
const WHEELS := ["fl", "fr", "rl", "rr"]

var game: Node
var world: World
var model: Node3D
var lean := Node3D.new()           # the body rolls and dips on its springs
var wheels := {}
var gun: Node3D
var level := 0
var driven := false
var alive := true
var hp := 400.0
var max_hp := 400.0
var speed := 0.0
var steer := 0.0
var going := Vector3.ZERO          # which way it really moves: it slides a little in the bends
var fall := 0.0
var boost := 0.0
var boost_wait := 0.0
var heat := 0.0
var hot := false
var cool := 0.0
var spin := 0.0
var look := Vector2.ZERO           # camera: yaw away from the nose, pitch
var idle_look := 0.0
var roll := Vector2.ZERO
var roll_v := Vector2.ZERO
var _cam_at := Vector3.ZERO
var _hit := {}                     # who was run over just now
var _side := 1.0
var _crash := 0.0
var _smoke := 0.0
var _flying: Array = []            # cars you sent through the air
var _mat: ShaderMaterial


func setup(g: Node) -> void:
	game = g
	world = g.world
	collision_layer = 0
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.98
	cap.height = 5.0
	cs.shape = cap
	cs.rotation.x = PI / 2.0
	cs.position.y = 1.50
	add_child(cs)
	add_child(lean)
	model = Props.make("truck", "gadgets", true)
	_mat = model.get_meta("mat")
	lean.add_child(model)
	for w: String in WHEELS:
		wheels[w] = Rig.joint(model, "wheel_" + w, "Wheel_" + w)
	gun = Rig.joint(model, "gun", "Gun")
	refresh()
	home()


## What the garage has fitted
func refresh() -> void:
	level = game.progress.base_rank("garage")
	for q: Array in [["plow", 2], ["plates", 2], ["nitro", 4]]:
		(model.find_child(q[0], true, false) as Node3D).visible = level >= int(q[1])
	gun.visible = level >= 3
	for w: String in WHEELS:
		wheels[w].visible = level >= 1
	max_hp = (420.0 if level < 2 else 700.0) * (1.0 + 0.08 * game.progress.crew("garage")) * (1.0 + 0.05 * game.progress.level)
	_mat.set_shader_parameter("glow_power", 1.8 if level >= 1 else 0.0)


## Back to its place by the garage, mended. If you are sitting in it, it stays where it is.
func home() -> void:
	refresh()
	hp = max_hp
	alive = true
	show()
	heat = 0.0
	hot = false
	boost = 0.0
	boost_wait = 0.0
	if driven:
		return
	speed = 0.0
	going = Vector3.ZERO
	velocity = Vector3.ZERO
	global_position = PAD
	rotation = Vector3(0, PI * 0.5 + 0.35, 0)
	lean.rotation = Vector3.ZERO if level >= 1 else Vector3(0.025, 0, 0.055)
	lean.position.y = 0.0 if level >= 1 else -0.36
	_settle(1.0)


func near(p: Vector3) -> bool:
	if not alive or level < 1 or driven or p.y - global_position.y > 2.4:
		return false
	var q := global_transform.affine_inverse() * p
	return absf(q.x) < HALF.x + 1.7 and absf(q.z) < HALF.y + 1.3


# ---------------------------------------------------------------- getting in and out

func enter() -> void:
	var pl: Player = game.player
	if driven or not alive or pl.ride:
		return
	driven = true
	pl.ride = self
	pl.shape.disabled = true
	pl.visible_gun = false
	pl.velocity = Vector3.ZERO
	pl.camera.top_level = true
	_cam_at = pl.camera.global_position
	look = Vector2(angle_difference(rotation.y, pl.rotation.y), -0.10)
	idle_look = 0.4
	_mat.set_shader_parameter("glow_power", 2.6)
	game.sfx.play("truck_start", 0.0, 0.0)
	game.sfx.play("truck_door", 0.0, 0.0)
	if not game.progress.seen.has("truck"):
		game.progress.seen["truck"] = 1
		game.hud.hint("Stick to drive, drag to look around. Run them over" if game.touch else "W A S D to drive, mouse to look around. Run them over", 6.0)


func leave(thrown := false) -> void:
	if not driven:
		return
	driven = false
	var pl: Player = game.player
	pl.ride = null
	pl.shape.disabled = false
	pl.camera.top_level = false
	pl.camera.transform = Transform3D.IDENTITY
	pl.visible_gun = true
	pl.rotation.y = rotation.y + look.x
	pl.head.rotation.x = 0.0
	# Out on the driver's side, or wherever there is room
	var at := global_position
	for o: Vector3 in [Vector3(-1.9, 0, -0.3), Vector3(1.9, 0, -0.3), Vector3(0, 0, 3.6), Vector3(0, 0, -3.8), Vector3(-1.9, 0, 2.0)]:
		var q := global_transform * o
		if world.can_stand(q.x, q.z) and absf(world.height(q.x, q.z) - global_position.y) < 1.2:
			at = q
			break
	at.y = maxf(world.height(at.x, at.z), global_position.y) + 0.15
	pl.global_position = at
	pl.velocity = Vector3.ZERO if not thrown else Vector3.UP * 7.0 - global_basis.z * 3.0
	game.sfx.play("truck_door", 0.0, 0.0)
	game.sfx.stop_hum("truck")
	_mat.set_shader_parameter("glow_power", 1.8)


# ---------------------------------------------------------------- driving

func drive(dt: float) -> void:
	var pl: Player = game.player
	var touch: Node = game.touch
	var input := Input.get_vector("left", "right", "forward", "back")
	if touch:
		input = (input + touch.move_vector).limit_length(1.0)
	var gas := clampf(-input.y * 1.35, -1.0, 1.0)
	if touch and absf(input.y) < 0.18:
		gas = 0.0
	boost_wait = maxf(0.0, boost_wait - dt)
	if pl.pressed("jump") and level >= 4 and boost_wait <= 0.0:
		boost = 2.3
		boost_wait = 8.0
		game.sfx.play("nitro", 0.0, 0.0)
		pl.shake = minf(1.0, pl.shake + 0.4)
	if pl.pressed("melee") or pl.pressed("reload"):
		game.sfx.play_at("horn", global_position + Vector3(0, 1.5, 0), 6.0, 0.02)
		for f: Horde.Foe in game.horde.around(global_position, 45.0):
			f.alerted = true
	for q: String in ["grenade", "swap", "aim_toggle", "ability"]:
		pl.pressed(q)
	var drift := pl.crouching or pl.pressed("crouch")
	pl.crouching = false
	var top := TOP
	if boost > 0.0:
		boost -= dt
		top = NITRO
		gas = 1.0
		for w: String in ["rl", "rr"]:
			var s := -1.0 if w == "rl" else 1.0
			var at := global_transform * Vector3(0.98 * s, 2.25, 0.6)
			game.fx.part(Fx.FIRE_A, at, global_basis.z * 5.0 + Vector3(0, 1.5, 0), Vector2(0.7, 0.2), 0.28, Color(0.55, 0.75, 1.0, 1.0), true)
	if gas > 0.0 and speed >= -0.3:
		speed = move_toward(speed, top * gas, dt * (26.0 if boost > 0.0 else 12.5 * (1.0 - 0.55 * speed / TOP)) if speed < top * gas else dt * 7.0)
	elif gas < 0.0 and speed > 0.4 or gas > 0.0 and speed < -0.3:
		speed = move_toward(speed, 0.0, dt * 26.0)
	elif gas < 0.0:
		speed = move_toward(speed, 7.5 * gas, dt * 9.0)
	else:
		speed = move_toward(speed, 0.0, dt * 5.5)
	steer = lerpf(steer, input.x, minf(1.0, dt * 7.0))
	var k := clampf(absf(speed) / 6.5, 0.0, 1.0)
	rotate_y(-steer * k * (1.72 - 0.62 * clampf(absf(speed) / TOP, 0.0, 1.3)) * signf(speed) * (1.45 if drift else 1.0) * dt)
	var fw := -global_basis.z
	going = going.lerp(fw * speed, minf(1.0, dt * (1.9 if drift else 6.5)))
	velocity = Vector3(going.x, 0, going.z)
	var want := velocity.length()
	if want > 2.5:
		_flatten()
	move_and_slide()
	_bumps(want)
	_settle(dt)
	if maxf(absf(global_position.x), absf(global_position.z)) > 245.0:
		global_position = Vector3(clampf(global_position.x, -244, 244), global_position.y, clampf(global_position.z, -244, 244))
		speed *= 0.5
	_run_over(dt)
	_gun(dt)
	_dress(dt, drift)
	# You sit in it
	pl.global_position = global_position + Vector3(0, 0.25, 0)
	pl.velocity = velocity
	pl.sprinting = false
	_camera(dt, pl)
	game.sfx.hum("truck", "truck_engine", global_position + Vector3(0, 1, 0), -4.0 + 5.0 * absf(gas) + (3.0 if boost > 0.0 else 0.0), clampf(0.62 + absf(speed) / TOP * 0.72 + absf(gas) * 0.14, 0.55, 1.75))


## Walls stop it. Parked cars don't.
func _bumps(want: float) -> void:
	_crash = maxf(0.0, _crash - get_physics_process_delta_time())
	if get_slide_collision_count() == 0:
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var at := c.get_position()
		var into := -c.get_normal()
		var thing: Object = c.get_collider()
		if thing and thing.has_meta("thing"):
			game.things.harm(thing.get_meta("thing"), 40.0 + want * 22.0 * game.horde.hp_scale, at)
			continue
		var car: Cars.Car = world.cars.at(at + into * 0.35)
		if car and not car.gone and want > 6.0 and Cars.KINDS[car.kind] not in ["bus", "truck"]:
			_throw(car, going)
			speed *= 0.80 if level >= 2 else 0.62
			harm(6.0 if level >= 2 else 24.0, at, "crash")
			game.player.shake = minf(1.0, game.player.shake + 0.45)
			return
	var now := Vector3(get_real_velocity().x, 0, get_real_velocity().z)
	var lost := want - now.length()
	speed = clampf(now.dot(-global_basis.z), -8.0, NITRO)
	going = now
	if lost > 4.0 and _crash <= 0.0:
		_crash = 0.5
		var at := get_slide_collision(0).get_position()
		game.sfx.play_at("crash", at, clampf(lost - 8.0, -6.0, 5.0))
		game.player.shake = minf(1.0, game.player.shake + lost * 0.05)
		game.fx.sparkle(at, Color(1.0, 0.8, 0.45), 9, 5.0)
		harm(lost * (0.9 if level >= 2 else 2.0), at, "crash")
		roll_v.x -= lost * 0.05


## Barriers, bins, benches: over them and on
func _flatten() -> void:
	var inv := global_transform.affine_inverse()
	var ahead := speed * 0.06
	var got := world.plough(global_position, func(at: Vector3, r: float) -> bool:
		var q := inv * at
		return absf(q.y) < 3.4 and absf(q.x) < 1.05 + r * 0.6 and absf(q.z + ahead) < 2.9 + r * 0.6 + absf(ahead))
	for g: Array in got:
		var at: Vector3 = g[0]
		game.sfx.play_at("crash", at, -4.0, 0.12, 1.25)
		game.fx.sparkle(at, Color(1.0, 0.8, 0.5), 7, 5.0)
		for i in 5:
			game.fx.part(Fx.CHUNK, at + game.fx.rnd(0.5), going * 0.7 + game.fx.rnd(3.0) + Vector3(0, 4.5, 0), Vector2(0.22, 0.16), 1.1, Color(0.42, 0.40, 0.38, 1.0), false, Vector3(1, 0, 0))
		game.fx.part(Fx.DUST, at, going * 0.2 + Vector3(0, 1.4, 0), Vector2(0.8, 2.6), 0.9, Color(0.5, 0.47, 0.43, 0.6))
		speed *= 0.965
		roll_v.x += 0.5
		game.player.shake = minf(0.6, game.player.shake + 0.16)
		hp -= 0.0 if level >= 2 else 3.0


func _throw(c: Cars.Car, v: Vector3) -> void:
	toss(c, v, global_position)


## Sends a car flying. Whatever it lands on is sorry, and at the end it blows up.
func toss(c: Cars.Car, v: Vector3, from: Vector3) -> void:
	var node := world.cars.knock(c)
	game.add_child(node)
	var at := c.at.origin + Vector3(0, 0.7, 0)
	var side := (at - from).normalized()
	_flying.append({"node": node, "at": at, "basis": c.at.basis, "v": v * 0.85 + side * 3.5 + Vector3(0, 6.5 + v.length() * 0.18, 0), "axis": (Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) + global_basis.x).normalized(), "turn": randf_range(2.6, 4.6), "a": 0.0, "bounce": 0, "t": 0.0})
	game.sfx.play_at("crash", at, 7.0)
	game.fx.sparkle(at, Color(1.0, 0.8, 0.45), 16, 8.0)
	game.jobs.did("car")
	game.progress.count("cars_thrown")


func _fly(dt: float) -> void:
	for i in range(_flying.size() - 1, -1, -1):
		var q: Dictionary = _flying[i]
		q.t += dt
		q.v.y -= 17.0 * dt
		q.at += q.v * dt
		q.a += float(q.turn) * dt
		(q.node as Node3D).global_transform = Transform3D(Basis(q.axis, q.a) * (q.basis as Basis), q.at) * Transform3D(Basis.IDENTITY, Vector3(0, -0.7, 0))
		var low := world.height(q.at.x, q.at.z) + 0.55
		if q.at.y < low and q.v.y < 0.0:
			q.at.y = low
			q.bounce += 1
			q.v = Vector3(q.v.x * 0.55, absf(q.v.y) * 0.34, q.v.z * 0.55)
			q.turn *= 0.6
			game.sfx.play_at("metal", q.at, 6.0, 0.08, 0.6)
			game.fx.dust_ring(q.at, 2.6)
			for f: Horde.Foe in game.horde.around(q.at, 2.6):
				game.horde.hurt(f, 260.0 * game.horde.hp_scale, "truck", false, (f.pos - q.at).normalized(), 4.0)
		if int(q.bounce) >= 2 or float(q.t) > 2.6:
			(q.node as Node).queue_free()
			_flying.remove_at(i)
			game.blast(q.at, 5.4, 240.0 * game.horde.hp_scale, "truck")
			for n in 5:
				game.fx.part(Fx.CHUNK, q.at, game.fx.rnd(6.0) + Vector3(0, 7.0, 0), Vector2(0.36, 0.3), 1.6, Color(0.06, 0.055, 0.05, 1.0), false, Vector3(1, 0, 0))


## Four wheels on the ground: how high it stands, and how it leans
func _settle(dt: float) -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return
	var y := {}
	var sum := 0.0
	for w: String in WHEELS:
		var o := Vector3(0.94 if w[1] == "r" else -0.94, 0, -1.6 if w[0] == "f" else 1.6)
		var p := global_transform * o
		var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), p + Vector3(0, -4.0, 0), 1))
		y[w] = r.position.y if r else global_position.y - 0.4
		sum += y[w]
	var floor_y := maxf(sum * 0.25, maxf(minf(y.fl, y.fr), minf(y.rl, y.rr)))
	if global_position.y > floor_y + 0.12:
		fall += 20.0 * dt
		global_position.y = maxf(floor_y, global_position.y - fall * dt)
		if global_position.y <= floor_y + 0.01 and fall > 4.0:
			roll_v.x += 0.8
			game.sfx.play_at("crash", global_position, -9.0)
			game.player.shake = minf(1.0, game.player.shake + 0.2)
	else:
		fall = 0.0
		global_position.y = lerpf(global_position.y, floor_y, minf(1.0, dt * 14.0))
	var pitch := clampf(atan2((float(y.fl) + float(y.fr) - float(y.rl) - float(y.rr)) * 0.5, BASE), -0.42, 0.42)
	var tilt := clampf(atan2((float(y.fl) + float(y.rl) - float(y.fr) - float(y.rr)) * 0.5, 1.88), -0.30, 0.30)
	if level >= 1:
		lean.rotation.x = lerpf(lean.rotation.x, pitch + roll.x, minf(1.0, dt * 10.0))
		lean.rotation.z = lerpf(lean.rotation.z, -tilt + roll.y, minf(1.0, dt * 10.0))


# ---------------------------------------------------------------- bodies

func _run_over(dt: float) -> void:
	for id: int in _hit.keys():
		_hit[id] -= dt
		if _hit[id] <= 0.0:
			_hit.erase(id)
	var inv := global_transform.affine_inverse()
	var fast := absf(speed)
	var plow := level >= 2
	for f: Horde.Foe in game.horde.around(global_position + Vector3(0, 0.9, 0), 3.6):
		var q := inv * f.pos
		var r := float(f.kind.st.radius) * f.size
		if absf(q.y) > 2.6 or absf(q.x) > HALF.x + r or absf(q.z) > HALF.y + r + (0.6 if plow else 0.0):
			continue
		var mass := float(f.kind.st.mass)
		if fast > 4.0 and not _hit.has(f.id) and (q.z * signf(speed) < 1.6):
			_hit[f.id] = 0.4
			var dmg: float = (30.0 + 11.0 * fast) * pow(game.horde.hp_scale, 0.9) * (1.8 if plow else 1.0) * (1.6 if boost > 0.0 else 1.0)
			var dir := (going.normalized() + global_basis.x * signf(q.x) * 0.6).normalized()
			f.push += dir * fast * 1.1 / maxf(1.0, mass * 0.7)
			game.fx.hit_flesh(f.body_pos(), dir, f.kind.st.alien, false)
			game.fx.bleed(f.pos, f.kind.st.alien, 0.8)
			game.sfx.play_at("runover", f.pos + Vector3(0, 1, 0), clampf(fast * 0.3, 0.0, 5.0), 0.12)
			game.horde.hurt(f, dmg, "truck", false, dir, 4.0)
			if not f.alive and mass < 9.0 and not f.gone:
				game.horde.fling(f, dir * fast * randf_range(0.65, 0.95) + Vector3.UP * (2.6 + fast * randf_range(0.20, 0.36)))
			speed *= 1.0 - clampf(mass * (0.010 if plow else 0.022), 0.0, 0.55)
			game.player.shake = minf(0.7, game.player.shake + 0.10 + mass * 0.02)
			if mass > 4.0:
				harm(mass * 3.5, f.pos, "crash")
		elif f.alive and mass < 60.0:
			# Too slow to hurt: they are pushed aside
			var out := HALF.x + r - absf(q.x)
			var n := f.pos + global_basis.x * signf(q.x) * minf(out, 5.0 * dt)
			if game.horde._open(f, n.x, n.z):
				f.pos.x = n.x
				f.pos.z = n.z


# ---------------------------------------------------------------- the roof gun

func _gun(dt: float) -> void:
	cool -= dt
	heat = maxf(0.0, heat - dt * (0.34 if not hot else 0.55))
	if hot and heat <= 0.05:
		hot = false
	if level < 3:
		if Input.is_action_just_pressed("fire") or game.touch and game.touch.fire_held:
			game.hud.hint("Three levels of garage put a gun on the roof", 2.0)
		return
	var pl: Player = game.player
	var cam := pl.camera
	var from := cam.global_position
	var dir := -cam.global_basis.z
	pl.find_target()
	var pull: bool = Input.is_action_pressed("fire") or (game.touch and game.touch.fire_held)
	var at := from + dir * 90.0
	if not pl.target.is_empty() and float(pl.target.angle) < 0.10:
		at = pl.target.at
	else:
		var w := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + dir * 9.0, at, 1))
		if w:
			at = w.position
	var o := gun.global_position
	var l := lean.global_transform.basis.inverse() * (at - o)
	gun.rotation = Vector3(0, atan2(-l.x, -l.z), 0)
	gun.basis = Basis(Vector3.UP, atan2(-l.x, -l.z)) * Basis(Vector3.RIGHT, clampf(atan2(l.y, Vector2(l.x, l.z).length()), -0.35, 1.1))
	if not pull or hot or cool > 0.0:
		return
	cool = 0.075
	heat += 0.021
	if heat >= 1.0:
		hot = true
		game.sfx.play("nitro", -10.0, 0.0, 1.5)
	_side = -_side
	var muzzle: Vector3 = gun.global_transform * Vector3(0.095 * _side, 0.02, -1.36)
	var aim: Vector3 = (at - muzzle).normalized() + game.fx.rnd(0.011)
	aim = aim.normalized()
	var end := muzzle + aim * 120.0
	var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, end, 1))
	if wall:
		end = wall.position
	var dmg: float = 27.0 * (1.0 + 0.045 * game.progress.level) * pow(game.horde.hp_scale, 0.35)
	var hit: Array = game.horde.ray(muzzle, aim, muzzle.distance_to(end), 2)
	for h: Dictionary in hit:
		pl.hit_foe(h.foe, dmg, h.head, aim, h.at, "", h.core, false, "truck")
		game.horde.maim(h.foe, int(h.get("limb", -1)), dmg, aim)
		end = h.at
	if hit.is_empty() and wall:
		game.fx.hit_wall(wall.position, wall.normal, aim)
		game.things.shot(wall, dmg)
	elif not hit.is_empty():
		game.hud.hit_marker(hit[0].head)
	game.fx.trail(muzzle, end, Color(1.0, 0.76, 0.42, 0.9), 0.06, 0.08)
	game.fx.flash_star(muzzle, Color(1.0, 0.75, 0.4), 0.55)
	game.sfx.play("lmg", -2.0, 0.03)
	pl.shake = minf(0.35, pl.shake + 0.05)


# ---------------------------------------------------------------- how it looks

func _dress(dt: float, drift: bool) -> void:
	spin = fmod(spin + speed * dt / 0.475, TAU)
	for w: String in WHEELS:
		var b := Basis(Vector3.UP, -steer * 0.52) if w[0] == "f" else Basis.IDENTITY
		(wheels[w] as Node3D).basis = b * Basis(Vector3.RIGHT, -spin)
	# Springs: it leans out of the bend and squats when it pulls away
	var want := Vector2(clampf((going.length() - absf(speed)) * 0.02, -0.05, 0.05), steer * clampf(absf(speed) / TOP, 0.0, 1.0) * 0.075)
	roll_v += ((want - roll) * 70.0 - roll_v * 7.0) * dt
	roll += roll_v * dt
	var slip := going.dot(global_basis.x)
	if absf(slip) > 3.0 or drift and absf(speed) > 5.0:
		for s: float in [-0.94, 0.94]:
			var p := global_transform * Vector3(s, 0.1, 1.6)
			game.fx.part(Fx.SMOKE_B, p, Vector3(0, 0.7, 0), Vector2(0.5, 1.9), 0.8, Color(0.55, 0.54, 0.55, 0.34))
		if fmod(spin, 1.0) < 0.12:
			game.sfx.play_at("skid", global_position, 0.0, 0.08)
	_smoke -= dt
	if _smoke <= 0.0:
		_smoke = 0.09
		for s: float in [-1.0, 1.0]:
			game.fx.part(Fx.SMOKE_A, global_transform * Vector3(0.98 * s, 2.26, 0.6), Vector3(0, 1.3, 0) + going * 0.3, Vector2(0.18, 0.8), 0.7, Color(0.16, 0.15, 0.15, 0.35))
		if hp < max_hp * 0.36:
			game.fx.part(Fx.SMOKE_B, global_transform * Vector3(randf_range(-0.4, 0.4), 1.5, -2.0), Vector3(0, 2.2, 0) + going * 0.4, Vector2(0.6, 2.4), 1.2, Color(0.07, 0.065, 0.06, 0.8))
			if hp < max_hp * 0.18:
				game.fx.part(Fx.FIRE_A, global_transform * Vector3(randf_range(-0.4, 0.4), 1.4, -2.0), Vector3(0, 2.0, 0) + going * 0.5, Vector2(0.6, 1.0), 0.4, Color(1.0, 0.6, 0.3, 0.9), true)


func _camera(dt: float, pl: Player) -> void:
	var d := pl.take_turn()
	if d.length() > 0.0004:
		idle_look = 1.3
	idle_look -= dt
	look.x = wrapf(look.x - d.x, -PI, PI)
	look.y = clampf(look.y - d.y, -0.95, 0.40)
	if idle_look <= 0.0 and absf(speed) > 2.0:
		var back := 0.0 if speed > -1.0 else PI
		look.x = lerp_angle(look.x, back, minf(1.0, dt * 2.6))
		look.y = lerpf(look.y, -0.10, minf(1.0, dt * 2.0))
	var yaw := rotation.y + look.x
	var dir := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, look.y) * Vector3.FORWARD
	var mid := global_position + Vector3(0, 2.35, 0)
	var far := 7.6 + clampf(absf(speed) * 0.05, 0.0, 1.3)
	var to := mid - dir * far + Vector3(0, 1.15, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(mid, to, 1))
	if hit:
		to = hit.position + hit.normal * 0.35
	to.y = maxf(to.y, world.height(to.x, to.z) + 0.5) if world.height(to.x, to.z) < global_position.y + 1.6 else to.y
	_cam_at = to if _cam_at.distance_to(to) > 14.0 else _cam_at.lerp(to, minf(1.0, dt * 13.0))
	var cam := pl.camera
	cam.global_position = _cam_at
	cam.look_at(mid + dir * 9.0 + Vector3(0, 0.55, 0))
	var a: float = pl.shake * pl.shake * Settings.shake
	pl.shake = move_toward(pl.shake, 0.0, dt * 1.9)
	cam.rotate_object_local(Vector3.RIGHT, randf_range(-1, 1) * 0.022 * a)
	cam.rotate_object_local(Vector3.BACK, randf_range(-1, 1) * 0.035 * a)
	var s := get_viewport().get_visible_rect().size
	cam.fov = lerpf(cam.fov, Player.vertical_fov(Settings.fov + 20.0, s.x / maxf(1.0, s.y)) + (9.0 if boost > 0.0 else absf(speed) * 0.22), minf(1.0, dt * 5.0))
	pl.rotation.y = yaw


# ---------------------------------------------------------------- damage

func harm(amount: float, from: Vector3, by: String) -> void:
	if not alive or game.phase_safe():
		return
	hp -= amount * (0.7 if level >= 2 else 1.0)
	if by != "crash":
		game.sfx.strike("metal", global_position + Vector3(0, 1.2, 0))
		if driven:
			game.hud.hurt(from)
			game.player.shake = minf(1.0, game.player.shake + 0.12)
	if hp <= 0.0:
		_blow_up()


func _blow_up() -> void:
	alive = false
	var was := driven
	if driven:
		leave(true)
		game.player.spawn_guard = 0.0
		game.player.take_hit(26.0, global_position, "blast")
		game.player.spawn_guard = 1.2
		game.hud.banner("TRUCK LOST", "They will have it mended when you are back", UI.RED, 2.6, true)
	hide()
	game.blast(global_position + Vector3(0, 1.0, 0), 8.5, 420.0 * game.horde.hp_scale, "truck")
	for i in 9:
		game.fx.part(Fx.CHUNK, global_position + Vector3(0, 1.4, 0), game.fx.rnd(8.0) + Vector3(0, 9.0, 0), Vector2(0.42, 0.34), 2.0, Color(0.10, 0.08, 0.06, 1.0), false, Vector3(1, 0, 0))
	if was:
		game.sfx.stop_hum("truck")


func clear() -> void:
	for q: Dictionary in _flying:
		(q.node as Node).queue_free()
	_flying.clear()
	if driven:
		leave()
	home()


## Every frame, whether somebody sits in it or not
func tick(dt: float) -> void:
	_fly(dt)
	if driven or not alive:
		return
	if absf(speed) > 0.05:
		speed = move_toward(speed, 0.0, dt * 9.0)
		going = going.lerp(-global_basis.z * speed, minf(1.0, dt * 5.0))
		velocity = Vector3(going.x, 0, going.z)
		move_and_slide()
		_settle(dt)
