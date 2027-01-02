class_name Brood
extends RefCounted
## What the newer enemies do that the others don't.
## The Screamer keeps back and calls the rest. The Burrower comes up through the ground under your feet.
## The Harbinger hunts from the air: it strafes, burns, throws cars, and has to be shot out of the sky.

const ANGRY := 9.0                 # seconds a scream drives the dead on
const HIGH := 10.0                 # how far over your head the Harbinger circles, at least
const RING := 22.0

var h: Horde
var game: Node
var world: World
var fx: Fx:
	get: return game.fx
var car: MultiMeshInstance3D       # what the Harbinger is carrying or has thrown
var _throw := {}
var _drops: Array = []             # plasma on its way down: [seconds, where, from]
var _gap := 0.0


func _init(p_horde: Horde) -> void:
	h = p_horde
	game = p_horde.game
	world = p_horde.world


func clear() -> void:
	_drops.clear()
	_throw = {}
	if car:
		car.queue_free()
		car = null


func tick(dt: float) -> void:
	for i in range(_drops.size() - 1, -1, -1):
		_drops[i][0] -= dt
		if _drops[i][0] <= 0.0:
			var d: Array = _drops[i]
			_drops.remove_at(i)
			_plasma(d[1], d[2])
	if not _throw.is_empty():
		_fly_car(dt)


func start(f: Horde.Foe) -> void:
	match f.name:
		"screamer":
			f.clock = randf_range(1.0, 3.0)
		"burrower":
			f.under = true
			f.state = Horde.UNDER
			f.clock = randf_range(0.4, 1.6)
			f.play(f.kind.clips.idle, 0.0)
		"harbinger":
			f.under = false
			f.state = Horde.AIR
			f.mode = "arrive"
			f.pos.y += 46.0
			f.quarter = 3
			f.side = 1.0 if randf() < 0.5 else -1.0
			f.play(f.kind.clips.run, 0.0)


## Something of its own to do in this state
func act(f: Horde.Foe, dt: float, dist: float) -> void:
	match f.state:
		Horde.SCREAM:
			_screaming(f, dt)
		Horde.UNDER:
			_tunnel(f, dt)
		Horde.RISE:
			if f.done():
				up(f)
		Horde.DIVE:
			if f.done():
				f.under = true
				f.state = Horde.UNDER
				f.stage = 0
				f.clock = randf_range(1.0, 2.6)
		Horde.AIR:
			_air(f, dt, dist)


# ---------------------------------------------------------------- the Screamer

## True while she has plans of her own. Otherwise she comes at you like any other of the dead.
func screamer(f: Horde.Foe, dt: float, dist: float) -> bool:
	f.clock -= dt
	var pl: Player = game.player
	if not pl.alive or pl.in_yard:
		return false
	if f.clock <= 0.0 and dist > 4.5 and dist < 38.0 and h.los_budget > 0:
		h.los_budget -= 1
		if dist < 15.0 or h.sees_player(f):
			f.state = Horde.SCREAM
			f.t = 0.0
			f.struck = false
			f.stage = 0
			f.play(f.kind.clips.scream, 0.12)
			return true
		f.clock = 0.7
	if dist < 3.6 or dist > 25.0 or f.clock < 1.0:
		return false
	if dist < 13.0:
		h.flee(f, dt)
	else:
		f.play(f.kind.clips.idle)
		f.speed_mul = 1.0
		h.turn(f, pl.global_position, dt * 5.0)
	return true


func _screaming(f: Horde.Foe, dt: float) -> void:
	h.turn(f, game.player.global_position, dt * 3.0)
	var k := f.frame / float(f.clip.n)
	if not f.struck and k > 0.34:
		f.struck = true
		game.sfx.play_at("scream", f.head_pos(), 9.0, 0.05)
		game.sfx.duck(0.35)
	if k > 0.36 and k < 0.86:
		_gap -= dt
		if _gap <= 0.0:
			_gap = 0.11
			var at := f.head_pos()
			fx.part(Fx.RING, at, Vector3(sin(f.yaw), 0.0, cos(f.yaw)) * 5.0, Vector2(0.5, 6.5), 0.5, Color(0.75, 0.95, 1.0, 0.5), true)
			var d: float = f.pos.distance_to(game.player.global_position)
			game.player.shake = maxf(game.player.shake, clampf(0.5 - d / 60.0, 0.0, 0.36))
	if k > 0.72 and f.stage == 0:
		f.stage = 1
		for o in h.foes:
			if o.alive and not o.kind.st.alien and o != f and o.pos.distance_squared_to(f.pos) < 1100.0:
				o.angry = ANGRY
				o.alerted = true
		game.called(f)
	if f.done():
		f.clock = randf_range(9.0, 13.0)
		h.walk(f)


# ---------------------------------------------------------------- the Burrower

func _tunnel(f: Horde.Foe, dt: float) -> void:
	var pl: Player = game.player
	var goal := pl.global_position
	f.clock -= dt
	if f.stage == 1:
		# Right below: the street bulges, and a moment later it is through
		f.pos.x = lerpf(f.pos.x, f.spot.x, minf(1.0, dt * 6.0))
		f.pos.z = lerpf(f.pos.z, f.spot.z, minf(1.0, dt * 6.0))
		f.pos.y = f.spot.y
		if randf() < dt * 40.0:
			fx.part(Fx.DUST, f.spot + fx.rnd(1.6) * Vector3(1, 0, 1), Vector3(0, randf_range(1.0, 3.0), 0), Vector2(0.4, 1.8), 0.6, Color(0.42, 0.36, 0.30, 0.6))
		if f.clock <= 0.0:
			_burst(f)
		return
	var gap := Vector2(goal.x - f.pos.x, goal.z - f.pos.z)
	var far := gap.length()
	if pl.in_yard or not pl.alive:
		gap = Vector2(-gap.y, gap.x) if far < 40.0 else gap      # goes round and round until you come out
	if (h.tick_no + f.id) % 4 == 0 or f.dir == Vector2.ZERO:
		f.dir = h.way(f, goal, gap, far) if not pl.in_yard else gap.normalized()
	var sp := f.speed * (1.0 if far > 5.0 else 0.6)
	f.vel = Vector3.ZERO
	if far > 1.6:
		var n := Vector2(f.pos.x, f.pos.z) + f.dir * sp * dt
		if not _dig(f, n.x, n.y) and not _dig(f, n.x, f.pos.z) and not _dig(f, f.pos.x, n.y):
			f.stuck += dt
			if f.stuck > 0.4:
				f.stuck = 0.0
				f.dir = f.dir.rotated(randf_range(-2.0, 2.0))
	# Earth thrown up along the way, and cracks left behind
	if f.pos.distance_squared_to(f.seen_at) > 0.75:
		f.seen_at = f.pos
		var near: bool = f.pos.distance_squared_to(goal) < 2200.0
		if near:
			fx.mark(f.pos, randf_range(0.8, 1.2), Fx.BURNT, Color(0.35, 0.32, 0.30, 0.85), 5.0)
			for i in 2:
				fx.part(Fx.DUST, f.pos + fx.rnd(0.5) * Vector3(1, 0, 1), Vector3(0, randf_range(0.8, 2.0), 0), Vector2(0.5, 1.7), 0.7, Color(0.40, 0.35, 0.30, 0.55))
				fx.part(Fx.CHUNK, f.pos + Vector3(0, 0.1, 0), fx.rnd(1.6) + Vector3(0, randf_range(2.4, 4.4), 0), Vector2(0.13, 0.10), 0.7, Color(0.16, 0.14, 0.12, 1.0), false, Vector3(1, 0, 0))
	if far < 34.0:
		game.sfx.hum("dig%d" % f.id, "rumble", f.pos, 2.0)
		if far < 9.0:
			pl.shake = maxf(pl.shake, 0.22 * (1.0 - far / 9.0))
	else:
		game.sfx.stop_hum("dig%d" % f.id)
	if far < 3.2 and f.clock <= 0.0 and pl.alive and not pl.in_yard and pl.global_position.y - f.pos.y < 1.7:
		# Just ahead of you, where you can see it come
		var ahead := pl.velocity * Vector3(1, 0, 1) * 0.35 - pl.global_basis.z * 2.3
		var at := goal + ahead
		if not world.can_stand(at.x, at.z) or absf(world.height(at.x, at.z) - f.pos.y) > 0.8:
			at = goal + pl.global_basis.z * 2.0
		if not world.can_stand(at.x, at.z):
			at = goal
		at.y = f.pos.y
		f.spot = at
		f.stage = 1
		f.clock = 0.80
		game.missions.warn(at, 3.0, 0.80)
		game.sfx.play_at("quake", at, 4.0)


func _dig(f: Horde.Foe, x: float, z: float) -> bool:
	if absf(x) < 27.2 and absf(z) < 27.2 and not h.yard_open or absf(x) > 250.0 or absf(z) > 250.0:
		return false
	var up := world.height(x, z) - f.pos.y
	if up > 0.9 or up < -3.0:
		return false
	f.pos.x = x
	f.pos.z = z
	f.pos.y = lerpf(f.pos.y, f.pos.y + up, 0.5)
	return true


func _burst(f: Horde.Foe) -> void:
	f.under = false
	f.state = Horde.RISE
	f.stage = 0
	f.t = 0.0
	f.above = 0.0
	var pl: Player = game.player
	f.yaw = atan2(pl.global_position.x - f.pos.x, pl.global_position.z - f.pos.z)
	f.play(f.kind.clips.spawn, 0.0)
	game.sfx.stop_hum("dig%d" % f.id)
	game.burst_up(f.pos, 3.0, float(f.kind.st.damage) * f.damage * 0.8)


## Out of the ground and looking about
func up(f: Horde.Foe) -> void:
	f.state = Horde.MOVE
	f.t = 0.0
	f.under = false
	f.play(f.kind.clips.idle)
	if f.clock <= 0.0:
		f.clock = randf_range(4.5, 7.0)


## It does not move about up here: it strikes, and goes down again to come up somewhere else.
func rooted(f: Horde.Foe, dt: float, dist: float) -> void:
	var pl: Player = game.player
	f.clock -= dt
	f.vel = Vector3.ZERO
	h.turn(f, pl.global_position, dt * 4.5)
	if f.clip != f.kind.clips.idle:
		f.play(f.kind.clips.idle)
	var can: bool = pl.alive and not pl.in_yard
	if can and dist < 4.6 and f.cool <= 0.0:
		f.state = Horde.ATTACK
		f.t = 0.0
		f.struck = false
		f.cool = float(f.kind.st.every) * randf_range(0.9, 1.3)
		f.play(f.kind.clips.attack if randf() < 0.6 else f.kind.clips.attack2, 0.1)
		game.voice(f, "attack")
		return
	if dist > 7.0:
		f.clock -= dt * 3.0
	if f.clock <= 0.0:
		f.state = Horde.DIVE
		f.t = 0.0
		f.play(f.kind.clips.dive, 0.12)
		game.sfx.play_at("dig", f.pos, 3.0)
		fx.dust_ring(f.pos, 2.2)


## An explosion over its head brings it up, and it does not like it.
func shake(at: Vector3, r: float, dmg: float) -> void:
	for f in h.foes:
		if f.alive and f.under and f.pos.distance_to(at) < r * 0.9:
			f.clock = 3.5
			_burst(f)
			h.hurt(f, dmg * 0.6, "blast", false, Vector3.UP, 0.0)


# ---------------------------------------------------------------- the Harbinger

func _floor(p: Vector3, ahead: Vector3) -> float:
	var y := maxf(world.height(p.x, p.z), world.height(p.x + 6.0, p.z))
	y = maxf(y, maxf(world.height(p.x - 6.0, p.z), world.height(p.x, p.z + 6.0)))
	var q := p + ahead * 1.1
	return maxf(maxf(y, world.height(p.x, p.z - 6.0)), world.height(clampf(q.x, -250, 250), clampf(q.z, -250, 250)))


func _glide(f: Horde.Foe, to: Vector3, speed: float, dt: float, face := Vector3.INF, quick := 1.7) -> void:
	var want := (to - f.pos)
	want = want.normalized() * minf(speed, want.length() * 1.4)
	f.go = f.go.lerp(want, minf(1.0, dt * quick))
	f.pos += f.go * dt
	f.pos.x = clampf(f.pos.x, -245.0, 245.0)
	f.pos.z = clampf(f.pos.z, -245.0, 245.0)
	f.vel = Vector3.ZERO
	var look := f.go if face == Vector3.INF else face - f.pos
	if Vector2(look.x, look.z).length_squared() > 0.5:
		f.yaw = lerp_angle(f.yaw, atan2(look.x, look.z), minf(1.0, dt * (2.4 if face == Vector3.INF else 3.6)))


func _begin(f: Horde.Foe, mode: String, clip: String, clock := 1.0) -> void:
	f.mode = mode
	f.stage = 0
	f.clock = clock
	f.struck = false
	f.play(f.kind.clips[clip], 0.25)


func _air(f: Horde.Foe, dt: float, dist: float) -> void:
	var pl: Player = game.player
	var pp := pl.global_position
	f.clock -= dt
	if randf() < dt * 5.0 and f.mode != "stun":
		fx.part(Fx.FIRE_A, f.head_pos() + fx.rnd(0.8), Vector3(0, -1.5, 0) + f.go * 0.3, Vector2(0.7, 0.2), 0.6, Color(1.0, 0.55, 0.2, 0.8), true)
	match f.mode:
		"arrive":
			var to := pp + Vector3(0, 15.0, 0)
			_glide(f, to, 26.0, dt)
			if dist < 26.0 or f.t > 7.0:
				_begin(f, "roar", "roar", 2.0)
		"roar":
			_glide(f, f.pos + f.go, 3.0, dt, pp)
			if not f.struck and f.frame > f.clip.n * 0.3:
				f.struck = true
				game.sfx.play_at("harbinger_roar", f.pos, 13.0)
				game.sfx.duck(0.8)
				pl.shake = minf(1.0, pl.shake + 0.55)
				world.flash(0.8)
			if f.done():
				_circle(f)
		"circle":
			_circling(f, dt, pp)
		"strafe":
			_strafe(f, dt, pp)
		"beam":
			_beam(f, dt, pl)
		"fetch":
			_fetch(f, dt, pl)
		"seed":
			_glide(f, pp + Vector3(0, 15.0, 0), 12.0, dt)
			if f.clock <= 0.0 and f.stage < 6:
				f.clock = 0.28
				f.stage += 1
				_hatch(f, pp)
			elif f.stage >= 6:
				_circle(f)
		"down":
			var g := world.height(f.spot.x, f.spot.z)
			var k := clampf(f.frame / float(f.clip.n), 0.0, 1.0)
			f.pos = f.pos.lerp(Vector3(f.spot.x, f.pos.y, f.spot.z), minf(1.0, dt * 3.0))
			f.pos.y = lerpf(f.pos.y, g, minf(1.0, dt * lerpf(1.5, 9.0, k)))
			f.go = Vector3.ZERO
			h.turn(f, pp, dt * 4.0)
			if not f.struck and k > 0.62:
				f.struck = true
				f.pos.y = g
				game.slam(f.pos, 9.0, 20.0 * f.damage)
				fx.explosion(f.pos + Vector3(0, 1, 0), 7.0, Color(1.0, 0.5, 0.15))
			if f.done():
				_begin(f, "stun", "stunned", 6.0)
				f.pos.y = g
				game.hud.banner("IT IS DOWN", "Shoot the furnace in its belly", UI.AMBER, 2.2, true)
		"stun":
			f.go = Vector3.ZERO
			if randf() < dt * 14.0:
				fx.part(Fx.ARC, f.body_pos() + fx.rnd(2.0), Vector3.ZERO, Vector2(1.6, 2.0), 0.14, Color(1.0, 0.7, 0.3, 1.0), true)
			if f.clock <= 0.0:
				_begin(f, "rise", "rise", 1.8)
				fx.dust_ring(f.pos, 11.0)
				game.sfx.play_at("wings", f.pos, 9.0, 0.05, 0.7)
				if dist < 11.0:
					pl.velocity += (pp - f.pos).normalized() * 13.0 + Vector3.UP * 3.0
		"rise":
			_glide(f, Vector3(f.pos.x, _floor(f.pos, Vector3.ZERO) + HIGH, f.pos.z), 9.0, dt, pp)
			if f.done():
				_circle(f)


func _circle(f: Horde.Foe) -> void:
	_begin(f, "circle", "walk", randf_range(2.2, 3.8) * (0.62 if f.enraged else 1.0))
	var pp: Vector3 = game.player.global_position
	f.angle = atan2(f.pos.z - pp.z, f.pos.x - pp.x)


func _circling(f: Horde.Foe, dt: float, pp: Vector3) -> void:
	var sp := 13.0 if not f.enraged else 17.0
	f.angle += dt * sp / RING * f.side
	var to := pp + Vector3(cos(f.angle + 0.3 * f.side), 0, sin(f.angle + 0.3 * f.side)) * RING
	if maxf(absf(to.x), absf(to.z)) < 36.0:
		to = pp + (pp * Vector3(1, 0, 1)).normalized() * RING          # not over the shield
	to.y = lerpf(f.pos.y, maxf(_floor(f.pos, f.go) + 7.0, pp.y + HIGH), 0.6)
	_glide(f, to, sp * 1.25, dt)
	if fmod(f.t, 1.15) < dt:
		game.sfx.play_at("wings", f.pos, 5.0, 0.08)
	if f.clock > 0.0 or not game.player.alive or game.player.in_yard:
		return
	var list := ["strafe", "beam", "fetch", "seed"]
	list.erase(f.last)
	if h.alive_count > h.cap * 0.8:
		list.erase("seed")
	f.last = list[randi() % list.size()]
	match f.last:
		"strafe":
			_begin(f, "strafe", "run", 9.0)
			var out := (f.pos - pp) * Vector3(1, 0, 1)
			f.spot = out.normalized()
		"beam":
			_begin(f, "beam", "walk", 5.0)
		"fetch":
			_begin(f, "fetch", "run", 2.4)
			f.spot = pp + ((f.pos - pp) * Vector3(1, 0, 1)).normalized() * 92.0 + Vector3(0, 34.0, 0)
			f.spot.x = clampf(f.spot.x, -235.0, 235.0)
			f.spot.z = clampf(f.spot.z, -235.0, 235.0)
		"seed":
			_begin(f, "seed", "walk", 0.8)


## Low over your head, laying plasma as it goes
func _strafe(f: Horde.Foe, dt: float, pp: Vector3) -> void:
	if f.stage == 0:
		# Out, and turn towards you
		var a := pp + f.spot * 44.0
		a.y = _floor(a, Vector3.ZERO) + 12.0
		_glide(f, a, 24.0, dt)
		if f.pos.distance_to(a) < 9.0 or f.clock < 5.0:
			f.stage = 1
			f.t = 0.0
			f.leap_from = f.pos
			var dir: Vector3 = ((pp + game.player.velocity * 0.5 - f.pos) * Vector3(1, 0, 1)).normalized()
			f.leap_to = pp + dir * 46.0
			f.go = dir
			f.play(f.kind.clips.attack, 0.2)
			game.sfx.play_at("harbinger_call", f.pos, 11.0)
			for i in 9:
				var p: Vector3 = pp + dir * (i - 4) * 4.3 + Vector3(-dir.z, 0, dir.x) * randf_range(-1.6, 1.6)
				p.y = world.height(p.x, p.z)
				var when := 1.15 + i * 0.105
				game.missions.warn(p, 2.5, when)
				_drops.append([when, p, f])
		return
	var k := f.t / 2.4
	var p := f.leap_from.lerp(f.leap_to, clampf(k, 0.0, 1.0))
	var low := maxf(_floor(p, f.go * 9.0) + 5.5, pp.y + 7.5)
	p.y = lerpf(low, maxf(f.leap_from.y, low), pow(absf(clampf(k, 0.0, 1.0) * 2.0 - 1.0), 2.0))
	f.pos = f.pos.lerp(p, minf(1.0, dt * 9.0))
	f.yaw = lerp_angle(f.yaw, atan2(f.go.x, f.go.z), minf(1.0, dt * 6.0))
	if k >= 1.0:
		f.go *= 18.0
		_circle(f)


func _plasma(at: Vector3, f: Horde.Foe) -> void:
	if f.alive:
		fx.trail(f.head_pos(), at + Vector3(0, 0.4, 0), Color(1.0, 0.55, 0.2, 0.9), 0.30, 0.12)
	fx.boom(at + Vector3(0, 0.5, 0), 3.4, Color(1.0, 0.45, 0.12), 0.35, 1.0)
	fx.light(at + Vector3(0, 1, 0), Color(1.0, 0.5, 0.2), 5.0, 11.0, 0.35)
	fx.mark(at, 2.2, Fx.BURNT, Color(0.25, 0.22, 0.20, 0.95), 9.0)
	game.sfx.play_at("plasma_hit", at, 4.0)
	_burn_here(at, 2.7, 17.0 * f.damage, "harbinger")


func _burn_here(at: Vector3, r: float, dmg: float, by: String) -> void:
	var pl: Player = game.player
	var d := Vector2(pl.global_position.x - at.x, pl.global_position.z - at.z).length()
	if d < r and absf(pl.global_position.y - at.y) < 3.0:
		pl.take_hit(dmg * (1.0 - 0.45 * d / r), at, by)
	for o in h.around(at, r):
		if o.name != "harbinger":
			h.hurt(o, 70.0 * h.hp_scale, "horde", false, (o.pos - at).normalized(), 2.0)


## Hangs in the air, draws breath, and burns a line through the street towards you
func _beam(f: Horde.Foe, dt: float, pl: Player) -> void:
	var pp := pl.global_position
	if f.stage == 0:
		var out := ((f.pos - pp) * Vector3(1, 0, 1)).normalized()
		var a := pp + out * 21.0
		a.y = maxf(_floor(a, Vector3.ZERO) + 6.0, pp.y + 11.0)
		_glide(f, a, 17.0, dt, pp)
		if f.pos.distance_to(a) < 5.0 or f.clock <= 0.0:
			f.stage = 1
			f.clock = 1.25
			f.play(f.kind.clips.shoot, 0.25)
			f.rate *= 0.55
			game.sfx.play_at("harbinger_charge", f.pos, 9.0, 0.0)
		return
	_glide(f, f.pos + f.go * 0.2, 1.0, dt, pp, 3.0)
	f.frame = minf(f.frame, f.clip.n * 0.62)
	var from := f.head_pos()
	if f.stage == 1:
		for i in 2:
			var r: Vector3 = fx.rnd(1.0).normalized() * 3.2
			fx.part(Fx.STAR_A, from + r, -r * 2.6, Vector2(0.5, 0.15), 0.36, Color(1.0, 0.72, 0.3, 1.0), true)
		if f.clock <= 0.0:
			f.stage = 2
			f.clock = 3.0 if not f.enraged else 3.8
			var side := Vector3(pp.z - f.pos.z, 0, f.pos.x - pp.x).normalized() * (7.5 if randf() < 0.5 else -7.5)
			f.spot = pp + side
			f.cool = 0.0
			game.sfx.play_at("harbinger_beam", f.pos, 11.0, 0.0)
		return
	var to := pp + pl.velocity * 0.12 - f.spot
	to.y = 0.0
	f.spot += to.normalized() * minf(to.length(), (4.4 if not f.enraged else 5.4) * dt)
	f.spot.y = pp.y + 0.05
	var end := f.spot
	var hit: Dictionary = h.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, f.spot + (f.spot - from).normalized() * 0.6, 1))
	if hit:
		end = hit.position
	fx.trail(from, end, Color(1.0, 0.62, 0.22, 1.0), 0.62, 0.05, 1.0 + randf())
	fx.trail(from, end, Color(1.0, 0.95, 0.75, 1.0), 0.20, 0.05)
	fx.light(end + Vector3(0, 0.6, 0), Color(1.0, 0.55, 0.2), 6.0, 12.0, 0.08)
	f.cool -= dt
	if f.cool <= 0.0:
		f.cool = 0.13
		fx.mark(end, 1.1, Fx.BURNT, Color(0.22, 0.20, 0.19, 0.95), 8.0)
		fx.part(Fx.FIRE_B, end, Vector3(randf_range(-1, 1), 2.2, randf_range(-1, 1)), Vector2(0.8, 1.7), 0.5, Color(1.0, 0.6, 0.25, 0.9), true)
		fx.sparkle(end, Color(1.0, 0.75, 0.35), 3, 5.0)
		_burn_here(end, 1.7, 6.2 * f.damage, "harbinger")
		var c: Cars.Car = world.cars.at(end)
		if c:
			game.things.harm_car(c, 60.0)
	if f.clock <= 0.0:
		_circle(f)


## Away over the roofs, and back with a car
func _fetch(f: Horde.Foe, dt: float, pl: Player) -> void:
	var pp := pl.global_position
	match f.stage:
		0:
			_glide(f, f.spot, 38.0, dt, Vector3.INF, 2.6)
			if f.clock <= 0.0:
				f.stage = 1
				f.clock = 6.0
				_make_car()
				f.play(f.kind.clips.lift, 0.3)
				game.sfx.play_at("metal", f.pos, 6.0, 0.05, 0.6)
		1:
			var out := ((f.pos - pp) * Vector3(1, 0, 1)).normalized()
			var a := pp + out * 24.0
			a.y = maxf(_floor(a, Vector3.ZERO) + 9.0, pp.y + 15.0)
			_glide(f, a, 30.0, dt, pp, 2.2)
			if f.pos.distance_to(a) < 7.0 or f.clock <= 0.0:
				f.stage = 2
				f.clock = 0.9
				game.sfx.play_at("harbinger_call", f.pos, 10.0)
		2:
			_glide(f, f.pos + Vector3(0, 0.6, 0), 2.0, dt, pp, 4.0)
			if f.clock <= 0.0:
				f.stage = 3
				var at := pp + pl.velocity * Vector3(1, 0, 1) * 0.75
				at.y = world.height(at.x, at.z)
				if at.y > pp.y + 2.0:
					at = pp
				_throw = {"t": 0.0, "for": 1.30, "from": _hands(f), "to": at, "dmg": 36.0 * f.damage}
				game.missions.warn(at, 5.0, 1.30)
				game.sfx.play_at("whoosh", f.pos, 9.0, 0.05, 0.7)
				_circle(f)
				return
	if car and _throw.is_empty():
		car.global_transform = Transform3D(Basis(Vector3.UP, f.yaw + 0.5) * Basis(Vector3.RIGHT, sin(f.t * 1.7) * 0.16) * Basis(Vector3.BACK, cos(f.t * 1.3) * 0.14), _hands(f))


func _hands(f: Horde.Foe) -> Vector3:
	return f.pos + Vector3(sin(f.yaw), 0, cos(f.yaw)) * 0.8 + Vector3(0, -0.9, 0)


func _make_car() -> void:
	if car:
		car.queue_free()
	var k: String = ["sedan", "sedan", "pickup", "van"][randi() % 4]
	var cars: Cars = world.cars
	car = cars.loose(k)
	h.add_child(car)


func _fly_car(dt: float) -> void:
	_throw.t += dt
	var k: float = clampf(_throw.t / _throw.for, 0.0, 1.0)
	if car == null:
		_throw = {}
		return
	var p: Vector3 = (_throw.from as Vector3).lerp(_throw.to, k)
	p.y += sin(k * PI) * 5.0
	car.global_transform = Transform3D(Basis(Vector3(0.4, 0.8, 0.45).normalized(), float(_throw.t) * 6.5), p)
	if k < 1.0:
		return
	var at: Vector3 = _throw.to
	var dmg: float = _throw.dmg
	_throw = {}
	car.queue_free()
	car = null
	game.blast(at + Vector3(0, 0.8, 0), 6.2, 260.0 * h.hp_scale, "horde")
	game.sfx.play_at("crash", at, 8.0)
	for i in 6:
		fx.part(Fx.CHUNK, at + Vector3(0, 1.0, 0), fx.rnd(7.0) + Vector3(0, 8.0, 0), Vector2(0.4, 0.34), 1.8, Color(0.07, 0.06, 0.055, 1.0), false, Vector3(1, 0, 0))
	var pl: Player = game.player
	var d := Vector2(pl.global_position.x - at.x, pl.global_position.z - at.z).length()
	if d < 5.2:
		pl.take_hit(dmg * (1.0 - 0.5 * d / 5.2), at, "harbinger")
		pl.velocity += (pl.global_position - at).normalized() * 8.0 + Vector3.UP * 3.0


func _hatch(f: Horde.Foe, pp: Vector3) -> void:
	var p := pp + fx.rnd(1.0) * Vector3(11, 0, 11)
	if not world.can_stand(p.x, p.z) or h.alive_count >= h.cap:
		return
	p.y = world.height(p.x, p.z)
	fx.trail(f.head_pos(), p, Color(1.0, 0.5, 0.2, 0.8), 0.22, 0.25)
	fx.plasma_burst(p + Vector3(0, 0.4, 0), Color(1.0, 0.5, 0.2))
	var s := h.spawn("skitter", p)
	s.alerted = true
	fx.rise(p, true)


## A quarter of its health gone: it comes down.
func wounded(f: Horde.Foe) -> void:
	if f.mode in ["down", "stun", "arrive"] or f.hp > f.max_hp * 0.25 * f.quarter:
		return
	f.quarter = int(ceil(f.hp / f.max_hp * 4.0)) - 1
	if car and _throw.is_empty():
		_throw = {"t": 0.0, "for": 0.9, "from": _hands(f), "to": Vector3(f.pos.x, world.height(f.pos.x, f.pos.z), f.pos.z), "dmg": 20.0}
	# Somewhere with room to lie
	var best := Vector3.INF
	var bd := 1e9
	var pp: Vector3 = game.player.global_position
	for i in 40:
		var q := f.pos + fx.rnd(1.0) * Vector3(26, 0, 26)
		if maxf(absf(q.x), absf(q.z)) < 34.0 or not world.can_stand(q.x, q.z):
			continue
		var room := 0
		for o: Vector2 in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
			if world.can_stand(q.x + o.x, q.z + o.y):
				room += 1
		var s := q.distance_to(f.pos) + absf(q.distance_to(pp) - 14.0) * 1.2 + (4 - room) * 12.0
		if s < bd:
			bd = s
			best = q
	f.spot = best if best != Vector3.INF else pp
	_begin(f, "down", "down", 2.0)
	game.sfx.play_at("harbinger_hurt", f.pos, 12.0)
	fx.explosion(f.body_pos(), 5.0, Color(1.0, 0.5, 0.15))
	game.player.shake = minf(1.0, game.player.shake + 0.4)
