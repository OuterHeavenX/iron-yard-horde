class_name Support
extends Node3D
## Things that fight for you: field turret, sentry, helicopter, gunship.

var game: Node
var kind := ""
var left := 0.0
var total := 1.0
var model: Node3D
var head: Node3D
var rotor: Node3D
var tail: Node3D
var target: Horde.Foe
var look_wait := 0.0
var cool := 0.0
var big_cool := 2.0
var spin := 0.0
var angle := 0.0
var side := 1.0
var heat := 0.0
var centre := Vector3.ZERO


func setup(g: Node, k: String, seconds: float) -> void:
	game = g
	kind = k
	left = seconds
	total = seconds
	var file := "turret" if k in ["turret", "sentry"] else k
	model = Props.make(file)
	add_child(model)
	var p: Player = game.player
	if file == "turret":
		var fw := -p.global_basis.z
		var at := p.global_position + Vector3(fw.x, 0, fw.z).normalized() * 1.9
		if not game.world.can_stand(at.x, at.z) or absf(game.world.height(at.x, at.z) - p.global_position.y) > 1.2:
			at = p.global_position
		at.y = game.world.height(at.x, at.z)
		if at.y > p.global_position.y + 1.2:
			at.y = p.global_position.y
		global_position = at
		rotation.y = p.rotation.y
		head = model.find_child("head", true, false)
		game.sfx.play_at("deploy", at)
		game.fx.sparkle(at + Vector3(0, 0.5, 0), UI.CYAN, 10, 2.5)
	else:
		centre = p.global_position
		rotor = model.find_child("rotor", true, false)
		tail = model.find_child("tail", true, false)
		angle = randf() * TAU
		_fly(0.0)


func _exit_tree() -> void:
	game.sfx.stop_hum("air%d" % get_instance_id())


func tick(dt: float) -> void:
	left -= dt
	cool -= dt
	big_cool -= dt
	look_wait -= dt
	heat = maxf(0.0, heat - dt * 6.0)
	if left < 1.0 and kind in ["turret", "sentry"]:
		model.scale = Vector3.ONE * maxf(0.01, left)
	if kind in ["heli", "gunship"]:
		_fly(dt)
	var from := _gun()
	if look_wait <= 0.0:
		look_wait = 0.28
		target = _pick(from)
	if target and not target.alive:
		target = null
		look_wait = minf(look_wait, 0.05)
	if head:
		var want := rotation.y
		var pitch := 0.0
		if target:
			var to := target.body_pos() - (global_position + Vector3(0, 0.84, 0))
			want = atan2(-to.x, -to.z)
			pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.6)
		else:
			want += sin(left * 0.9) * 0.8
		var cur := head.rotation
		cur.y = lerp_angle(cur.y, want - rotation.y, minf(1.0, dt * 9.0))
		var o := Vector3(0, 0.84, 0)
		head.rotation = Vector3(0, cur.y, 0)
		head.basis = Basis(Vector3.UP, cur.y) * Basis(Vector3.RIGHT, pitch)
		head.position = o - head.basis * o + head.basis * Vector3(0, 0, heat * 0.03)
	if target and cool <= 0.0:
		_fire(from)
	if kind == "gunship" and big_cool <= 0.0:
		big_cool = 1.15
		var c: Vector3 = game.streaks.cluster(7.0)
		if c != Vector3.INF:
			game.sfx.play_at("cannon", global_position, 14.0)
			game.fx.trail(global_position, c, Color(1.0, 0.7, 0.35, 1.0), 0.35, 0.25)
			game.later(0.35, func(): game.blast(c, 7.0, 330.0 * game.horde.hp_scale, "streak"))
	elif kind == "heli" and big_cool <= 0.0:
		big_cool = 3.4
		var c: Vector3 = game.streaks.cluster(6.0)
		if c != Vector3.INF and c.distance_to(game.player.global_position) > 7.0:
			for i in 2:
				game.later(i * 0.18, func(): game.missile(c + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), 4.6, 180.0 * game.horde.hp_scale, "streak", global_position))
	if kind in ["heli", "gunship"]:
		game.sfx.hum("air%d" % get_instance_id(), "rotor", global_position, 5.0 if kind == "heli" else 12.0, 1.0 if kind == "heli" else 0.62)


func _fly(dt: float) -> void:
	var p: Vector3 = game.player.global_position
	centre = centre.lerp(p, minf(1.0, dt * 0.9))
	var far := 20.0 if kind == "heli" else 78.0
	var high := 17.0 if kind == "heli" else 66.0
	angle += dt * (0.42 if kind == "heli" else 0.24)
	var out := smoothstep(0.0, 3.0, total - left) * smoothstep(0.0, 3.5, left)
	far += (1.0 - out) * 160.0
	var at := centre + Vector3(cos(angle) * far, high + (1.0 - out) * 30.0, sin(angle) * far)
	if kind == "heli":
		at.y = maxf(at.y, game.world.height(at.x, at.z) + 9.0)
		at.y += sin(left * 1.7) * 0.5
	global_position = at if dt == 0.0 else global_position.lerp(at, minf(1.0, dt * 4.0))
	# Fly along the circle, nose a little inwards
	var ahead := Vector3(-sin(angle), 0, cos(angle))
	if kind == "heli":
		ahead = ahead.lerp((centre - at) * Vector3(1, 0, 1) / maxf(far, 1.0), 0.55)
	rotation = Vector3(0, atan2(-ahead.x, -ahead.z), 0)
	model.rotation = Vector3(-0.10 if kind == "heli" else 0.0, 0, -0.16 if kind == "heli" else -0.34)
	spin += dt
	if rotor:
		_turn(rotor, Vector3.UP, spin * 27.0, Vector3(0, 0, 0.3))
	if tail:
		_turn(tail, Vector3.RIGHT, spin * 31.0, Vector3(0.22, 2.0, 10.1))


## Spin a part about its own hub; the parts all share the aircraft's origin.
func _turn(part: Node3D, axis: Vector3, a: float, hub: Vector3) -> void:
	var b := Basis(axis, fmod(a, TAU))
	part.transform = Transform3D(b, hub - b * hub)


func _gun() -> Vector3:
	if head:
		side = -side
		return head.global_transform * Vector3(0.095 * side, 0.86, -1.10)
	return global_position + global_basis * (Vector3(0, -1.1, -6.6) if kind == "heli" else Vector3(-4.5, -0.6, -2.0))


func _pick(from: Vector3) -> Horde.Foe:
	var reach := 34.0 if head else (62.0 if kind == "heli" else 130.0)
	var best: Horde.Foe
	var bd := reach * reach
	var eye := from if not head else global_position + Vector3(0, 0.9, 0)
	var seen := 0
	var list := []
	for f: Horde.Foe in game.horde.foes:
		if f.alive and f.state != Horde.SPAWN:
			var d := f.pos.distance_squared_to(eye if head else game.player.global_position)
			if d < bd:
				list.append([d, f])
	list.sort_custom(func(a, b): return a[0] < b[0])
	var space := get_world_3d().direct_space_state
	for it: Array in list:
		seen += 1
		if seen > 4:
			break
		var f: Horde.Foe = it[1]
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, f.body_pos(), 1)).is_empty():
			best = f
			break
	return best


func _fire(from: Vector3) -> void:
	var at := target.body_pos()
	var dir := (at - from).normalized()
	var hp: float = game.horde.hp_scale
	var dmg := 17.0 * pow(hp, 0.85)
	match kind:
		"turret":
			cool = 0.13
			dmg = (9.0 + 3.0 * game.progress.rank("turret")) * pow(hp, 0.8)
		"sentry":
			cool = 0.10
		"heli":
			cool = 0.085
			dmg = 30.0 * pow(hp, 0.85)
		"gunship":
			cool = 0.07
			dmg = 34.0 * pow(hp, 0.85)
	heat = 1.0
	if kind in ["heli", "gunship"]:
		at += Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * 0.9
	game.fx.trail(from, at, Color(1.0, 0.78, 0.45, 0.9), 0.05 if head else 0.12, 0.09)
	if head:
		game.fx.flash_star(from, Color(1.0, 0.75, 0.4), 0.5)
	if randf() < 0.5:
		game.sfx.play_at("turret", from, 1.0 if head else 7.0)
	game.fx.hit_flesh(at, dir, target.kind.st.alien, false)
	game.horde.hurt(target, dmg, "turret" if kind == "turret" else "streak", false, dir, 0.5)
