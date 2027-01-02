class_name Titan
extends Node3D
## Something twenty metres tall walks through the city now and then. It follows the avenues from one end of the map to the
## other, flattens whatever it steps on, and throws cars at you. Nobody has to fight it. Whoever brings it down is paid well,
## and it takes half a street with it when it falls.

const SIZE := 9.0
const PACE := 0.30                 # a giant moves slowly, or it looks like a toy
const SPEED := 4.5
# Where nothing taller than a car stands in the way, in both directions (looked up in the height map)
const ALONG_Z: Array[float] = [-202.0, -178.0, -101.0, -54.0, 52.0, 174.0, 191.0, 225.0]
const ALONG_X: Array[float] = [-196.0, -152.0, -104.0, -57.0, 57.0, 73.0, 86.0, 117.0, 142.0, 184.0, 227.0]
const EDGE := 247.0

class Shot:
	var node: Node3D
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var t := 0.0
	var time := 2.3
	var high := 14.0
	var spin := Vector3.ZERO
	var puff := 0.0

var game: Node
var foe: Horde.Foe
var shots: Array[Shot] = []
var _mode := "walk"
var _dir := Vector3.ZERO
var _foot := 0
var _throw := 8.0
var _let_go := false
var _held: Node3D
var _fell := false
var _roar := 6.0
var _peaceful := false             # the first one only walks by
var _show := false                 # behind the title: down the avenue, and off round the corner


func setup(g: Node) -> void:
	game = g


func here() -> bool:
	return foe != null and foe.alive


## Fewer others come while it is about. They keep out of its way too.
func room() -> float:
	return 1.0 if not here() else (0.8 if _peaceful else 0.6)


func clear() -> void:
	for s in shots:
		s.node.queue_free()
	shots.clear()
	_drop_car()
	foe = null


## It comes down the avenue that passes you at a good distance: near enough to feel, far enough to run.
func come(peaceful := false) -> bool:
	if here():
		return false
	var me: Vector3 = game.player.global_position
	var ways := []
	for x in ALONG_Z:
		var d := absf(x - me.x)
		if d > 15.0 and d < 95.0:
			ways.append([absf(d - 36.0) + randf() * 16.0, Vector3(x, 0, 0), Vector3(0, 0, 1)])
	for z in ALONG_X:
		var d := absf(z - me.z)
		if d > 15.0 and d < 95.0:
			ways.append([absf(d - 36.0) + randf() * 16.0, Vector3(0, 0, z), Vector3(1, 0, 0)])
	if ways.is_empty():
		return false
	ways.sort_custom(func(a, b): return a[0] < b[0])
	var line: Vector3 = ways[0][1]
	_dir = ways[0][2]
	# In from the nearer end
	if me.dot(_dir) > 0.0:
		_dir = -_dir
	var at := line - _dir * EDGE
	# Not from the other side of the world, either
	var late := (me - at).dot(_dir) - 165.0
	if late > 0.0:
		at += _dir * late
	_peaceful = peaceful
	_make(at)
	game.hud.banner("THE TITAN", "It is only passing through. Keep out of its way" if peaceful else "It throws cars. Watch for the red rings", UI.RED, 3.4, true)
	game.sfx.play_at("boss_roar", foe.pos + Vector3(0, 18, 0), 16.0, 0.0, 0.52)
	game.player.shake = minf(1.0, game.player.shake + 0.4)
	game.world.flash(0.6)
	return true


## For the title picture
func parade() -> void:
	_dir = Vector3(0, 0, 1)
	_peaceful = true
	_make(Vector3(-2.0, 0, -226.0))
	_show = true


func _make(at: Vector3) -> void:
	_show = false
	at.y = game.world.ground(at.x, at.z)
	foe = game.horde.spawn("brute", at, {"instant": true})
	foe.pos = at
	foe.titan = true
	foe.size = SIZE
	foe.max_hp = 9000.0 * game.horde.hp_scale
	foe.hp = foe.max_hp
	foe.tint = Color(0.95, 0.24, 0.07)
	foe.alerted = true
	foe.yaw = atan2(_dir.x, _dir.z)
	_walk()
	foe.mixing = 0.0
	_throw = randf_range(8.0, 12.0)
	_roar = randf_range(9.0, 14.0)
	_fell = false


func _walk() -> void:
	_mode = "walk"
	foe.play(foe.kind.clips.walk)
	foe.rate *= PACE
	_foot = 0


func _ends(part: int) -> Vector3:
	return foe.pos + Basis(Vector3.UP, foe.yaw) * foe.kind.limb(int(foe.row_now()), part) * foe.size


## Called instead of everything the others think about.
func act(f: Horde.Foe, dt: float) -> void:
	f.t += dt
	f.flash = maxf(0.0, f.flash - dt * 7.0)
	f.mixing = maxf(0.0, f.mixing - dt * 1.6)
	f.frame += f.rate * dt
	f.burn = 0.0
	f.ice = 0.0
	var me: Vector3 = game.player.global_position
	match _mode:
		"walk":
			f.pos += _dir * SPEED * dt
			f.pos.y = lerpf(f.pos.y, game.world.ground(f.pos.x, f.pos.z), minf(1.0, dt * 1.5))
			f.yaw = lerp_angle(f.yaw, atan2(_dir.x, _dir.z), minf(1.0, dt * 0.9))
			var half := int(floorf(f.frame / (f.clip.n * 0.5)))
			if half != _foot:
				_foot = half
				_stomp(_ends(5 if half % 2 == 0 else 7))
			_roar -= dt
			if _roar <= 0.0:
				_roar = randf_range(14.0, 22.0)
				game.sfx.play_at("boss_roar", f.pos + Vector3(0, 18, 0), 12.0 if not _show else 4.0, 0.04, 0.5)
			_throw -= dt
			if _throw <= 0.0 and not _peaceful and game.player.alive and not game.player.in_yard and me.distance_to(f.pos) < 125.0 and me.distance_to(f.pos) > 18.0:
				_mode = "throw"
				_let_go = false
				f.play(f.kind.clips.attack2)
				f.rate *= PACE * 1.15
				_held = game.world.cars.loose(["sedan", "pickup", "burnt"][randi() % 3])
				add_child(_held)
				game.sfx.play_at("metal", _ends(7), 10.0, 0.05, 0.5)
			if _show:
				if _dir.z > 0.5 and f.pos.z > -106.0:
					_dir = Vector3(1.0 if randf() < 0.5 else -1.0, 0, 0)
				if absf(f.pos.x) > 105.0:
					game.horde.vanish(f)
					foe = null
					return
			if absf(f.pos.x) > 250.0 or absf(f.pos.z) > 250.0:
				game.horde.vanish(f)
				foe = null
				if not game.player.in_yard:
					game.hud.points("THE TITAN HAS MOVED ON", UI.DIM)
				return
		"throw":
			f.yaw = lerp_angle(f.yaw, atan2(me.x - f.pos.x, me.z - f.pos.z), minf(1.0, dt * 1.6))
			if _held:
				_held.global_transform = Transform3D(Basis(Vector3.UP, f.yaw + 0.7) * Basis(Vector3.RIGHT, f.frame * 0.10), _ends(3) + Vector3(0, -0.6, 0))
			if not _let_go and f.frame > f.clip.n * 0.44:
				_let_go = true
				_hurl(_ends(3), me)
			if f.done():
				_throw = randf_range(9.0, 14.0)
				_walk()


func _drop_car() -> void:
	if _held and is_instance_valid(_held):
		_held.queue_free()
	_held = null


func _hurl(from: Vector3, me: Vector3) -> void:
	if _held == null:
		return
	var s := Shot.new()
	s.node = _held
	_held = null
	s.from = from
	var v: Vector3 = game.player.velocity * Vector3(1, 0, 1)
	s.to = me + v * randf_range(0.2, 0.9) + Vector3(randf_range(-3.5, 3.5), 0, randf_range(-3.5, 3.5))
	s.to.y = game.world.height(s.to.x, s.to.z)
	s.time = clampf(from.distance_to(s.to) / 34.0, 1.7, 3.1)
	s.high = 7.0 + from.distance_to(s.to) * 0.10
	s.spin = Vector3(randf_range(1.5, 4.0), randf_range(-1.5, 1.5), randf_range(-3.0, 3.0))
	shots.append(s)
	game.missions.warn(s.to, 6.0, s.time)
	game.sfx.play_at("whoosh", from, 14.0, 0.05, 0.5)


## One foot comes down.
func _stomp(at: Vector3) -> void:
	at.y = game.world.ground(at.x, at.z)
	var me: Vector3 = game.player.global_position
	var d := me.distance_to(at)
	game.player.shake = minf(1.0, game.player.shake + clampf(0.62 - d / 190.0, 0.0, 0.5))
	game.sfx.play_at("slam", at, 13.0 if not _show else 7.0, 0.05, 0.46)
	if d < 110.0:
		game.fx.dust_ring(at, 6.0)
		game.fx.mark(at, 4.2, Fx.CRACKS, Color(0.5, 0.48, 0.46, 0.95), 50.0)
	for q: Horde.Foe in game.horde.around(at, 4.0):
		if not q.titan:
			game.horde.hurt(q, 9999.0, "crush", false, Vector3.ZERO, 0.0)
			if not q.alive and not q.gone and float(q.kind.st.mass) < 5.0:
				q.gone = true
				game.fx.gib(q.body_pos(), q.kind.st.alien, 1.3)
	for c in game.world.cars.around(at, 3.4):
		game.things.harm_car(c, 99999.0)
	game.things.blast(at, 2.6, 300.0)
	if d < 5.5 and game.player.alive and not game.player.in_yard:
		game.player.take_hit(64.0 * (1.0 - 0.6 * d / 5.5), at, "titan")
		game.player.velocity += (me - at).normalized() * 9.0 + Vector3(0, 4.0, 0)


func tick(dt: float) -> void:
	if foe and not game.horde.foes.has(foe) and foe.alive:
		foe = null                 # the field was cleared
		_drop_car()
	if foe and not foe.alive:
		_drop_car()
		if not _fell and foe.dissolve <= 0.0 and foe.frame > foe.clip.n * 0.62:     # not when the shield burnt it away
			_fell = true
			_falls(foe)
		if foe.gone:
			foe = null
	for i in range(shots.size() - 1, -1, -1):
		var s := shots[i]
		s.t += dt
		var k := minf(1.0, s.t / s.time)
		var p := s.from.lerp(s.to, k) + Vector3(0, s.high * 4.0 * k * (1.0 - k), 0)
		s.node.global_transform = Transform3D(Basis.from_euler(s.spin * s.t), p)
		s.puff -= dt
		if s.puff <= 0.0:
			s.puff = 0.06
			game.fx.part(Fx.SMOKE_A + randi() % 2, p, game.fx.rnd(0.5), Vector2(1.0, 3.4), 1.3, Color(0.30, 0.28, 0.27, 0.5), false, Vector3(-0.2, 0.5, 0), 0.5)
		if k >= 1.0:
			s.node.queue_free()
			shots.remove_at(i)
			_lands(s.to)


func _lands(at: Vector3) -> void:
	game.blast(at + Vector3(0, 0.8, 0), 6.0, 150.0 * game.horde.hp_scale, "crush")
	game.sfx.play_at("crash", at, 9.0, 0.05, 0.8)
	game.debris.car(at, Color(0.45, 0.16, 0.10), 1.15)
	game.blaze.start(at, 1.25, 13.0, 2.2)
	var d: float = game.player.global_position.distance_to(at)
	if d < 6.0:
		game.player.take_hit(38.0 * (1.0 - 0.65 * d / 6.0), at, "titan")


## The whole length of it hits the street.
func _falls(f: Horde.Foe) -> void:
	var back := Vector3(sin(f.yaw), 0, cos(f.yaw)) * (1.0 if f.clip == f.kind.clips.death2 else -1.0)
	game.player.shake = 1.0
	game.sfx.play_at("quake", f.pos, 16.0, 0.0, 0.8)
	game.sfx.play_at("blast", f.pos, 12.0, 0.0, 0.5)
	game.slow_down(0.3, 0.7)
	game.world.flash(0.7)
	for i in 5:
		var p := f.pos + back * (3.0 + i * 4.2)
		p.y = game.world.ground(p.x, p.z)
		game.fx.dust_ring(p, 9.0)
		for j in 7:
			var a := TAU * j / 7.0
			game.fx.part(Fx.DUST if j % 2 else Fx.SMOKE_B, p + Vector3(cos(a), 0.3, sin(a)) * 3.0, Vector3(cos(a) * 6.0, randf_range(1.0, 3.5), sin(a) * 6.0), Vector2(4.0, 13.0), randf_range(2.4, 4.0), Color(0.46, 0.42, 0.40, 0.55), false, Vector3(-0.1, 0.2, 0), 1.3)
		game.debris.rubble(p, 8.0)
		game.fx.shock(p + Vector3(0, 2, 0), 30.0, 0.6)
		for q: Horde.Foe in game.horde.around(p, 6.0):
			if not q.titan:
				game.horde.hurt(q, 9999.0, "blast", false, (q.pos - p).normalized(), 3.0)
		for c in game.world.cars.around(p, 5.0):
			game.things.harm_car(c, 99999.0)
		if game.player.global_position.distance_to(p) < 6.5 and not game.player.in_yard:
			game.player.take_hit(60.0, p, "titan")
