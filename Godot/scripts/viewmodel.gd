class_name ViewModel
extends Node3D
## The weapon in your hands: posing, recoil, reloads, the knife and thrown grenades.
## Lives under the camera. Only the held gun, the right arm and one left arm are ever visible.

const VM_FOV := 60.0

var player: Node3D
var gun_nodes := {}            # id -> Node3D
var parts := {}                # id -> {group name: MeshInstance3D}
var marks := {}                # id -> {mark name: Vector3}
var mats := {}
var extras := {}               # id -> material of the parts bolted on
var arms := {}                 # pose name -> MeshInstance3D
var rig := Node3D.new()        # moves with sway, recoil, bob
var left := Node3D.new()
var knife: Node3D
var frag: Node3D
var cell: Node3D               # a power cell you carry
var _lift := 0.0
var reticle: MeshInstance3D
var held := ""
var w: Dictionary
var pos := Vector3.ZERO
var rot := Vector3.ZERO
var kick := 0.0
var kick_side := 0.0
var bob := 0.0
var sway := Vector2.ZERO
var flash := 0.0
var slide := 0.0               # pistol slide / shotgun pump / sniper bolt, 0..1
var slide_t := 99.0
var drum_turn := 0.0
var rest := {}                 # id -> {group: Transform3D}
var lamps := Vector4(0, 0, 0, 1)
var shade := 1.0
var _shade_wait := 0


func setup(p: Node3D) -> void:
	player = p
	add_child(rig)
	rig.add_child(left)
	var pack: Node3D = load("res://assets/guns/arms.glb").instantiate()
	var am := _material("res://assets/guns/arms", 0.0)
	am.set_shader_parameter("glow_scale", 0.0)
	for c in pack.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		mi.get_parent().remove_child(mi)
		mi.owner = null
		mi.transform = Transform3D.IDENTITY
		_dress(mi, am)
		arms[str(mi.name)] = mi
		(rig if str(mi.name).begins_with("R") else left).add_child(mi)
	pack.free()
	knife = _prop("knife")
	frag = _prop("frag")
	cell = _prop("cell", "gadgets")
	((cell.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("glow_scale", 0.34)
	for n: Node3D in [knife, frag, cell]:
		left.add_child(n)
		n.hide()
	reticle = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.021, 0.021)
	reticle.mesh = q
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/reticle.gdshader")
	rm.render_priority = 5
	reticle.material_override = rm
	reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(reticle)


func _material(path: String, _m: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/viewmodel.gdshader")
	m.set_shader_parameter("albedo_tex", load(path + "_albedo.png"))
	m.set_shader_parameter("nre_tex", load(path + "_nre.png"))
	m.set_shader_parameter("noise", load("res://assets/world/noise.png"))
	return m


func _dress(mi: MeshInstance3D, m: Material) -> void:
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0


func _load_gun(id: String) -> void:
	var g: Node3D = Props.scene("guns/" + id).instantiate()
	mats[id] = _material("res://assets/guns/" + id, 1.0)
	parts[id] = {}
	marks[id] = {}
	rest[id] = {}
	for c in g.find_children("*", "Node3D", true, false):
		if c is MeshInstance3D:
			_dress(c, mats[id])
			parts[id][str(c.name)] = c
			rest[id][str(c.name)] = c.transform
		else:
			marks[id][str(c.name)] = (c as Node3D).position
	rig.add_child(g)
	g.hide()
	gun_nodes[id] = g
	extras[id] = _material("res://assets/guns/parts", 1.0)
	dress_up(id)


## Parts and paint, as chosen in the shop.
func dress_up(id: String) -> void:
	var pr: Progress = player.game.progress
	Gunsmith.fit(gun_nodes[id], id, pr.fitted(id), parts[id], rest[id], marks[id], extras[id])
	for m: ShaderMaterial in [mats[id], extras[id]]:
		Gunsmith.coat(m, pr.camo(id))


func _prop(id: String, folder := "guns") -> Node3D:
	var n: Node3D = load("res://assets/%s/%s.glb" % [folder, id]).instantiate()
	var m := _material("res://assets/%s/%s" % [folder, id], 1.0)
	for c in n.find_children("*", "MeshInstance3D", true, false):
		_dress(c, m)
	return n


## Only what you carry stays in memory: weapon textures are big.
func keep(ids: Array) -> void:
	for id: String in gun_nodes.keys():
		if not ids.has(id):
			gun_nodes[id].queue_free()
			for d: Dictionary in [gun_nodes, parts, marks, rest, mats, extras]:
				d.erase(id)
	for id: String in ids:
		if not gun_nodes.has(id):
			_load_gun(id)
		else:
			dress_up(id)


func hold(id: String, tuned: Dictionary, element: String) -> void:
	if not gun_nodes.has(id):
		_load_gun(id)
	for k: String in gun_nodes:
		gun_nodes[k].visible = k == id
	held = id
	w = tuned
	var c := Color.BLACK
	if element != "":
		c = Arsenal.ELEMENTS[element].color
	elif int(player.game.progress.item(id).get("r", 0)) >= 3:
		c = Gunsmith.color(player.game.progress.item(id)) * 0.7        # the best ones have a gleam of their own
	for m: ShaderMaterial in [mats[id], extras[id]]:
		m.set_shader_parameter("element", Vector3(c.r, c.g, c.b))
	for k: String in arms:
		arms[k].visible = k == "R_grip" or k == w.left
	var sight: Vector3 = marks[id].get("Sight", Vector3(0, 0.08, 0))
	reticle.visible = id in ["rifle", "smg", "lmg", "launcher", "arc"]
	reticle.position = sight
	reticle.material_override.set_shader_parameter("color", Vector3(0.2, 0.9, 1.0) if id == "arc" else Vector3(1.0, 0.16, 0.06))
	slide_t = 99.0
	for g: String in rest[id]:
		parts[id][g].transform = rest[id][g]


func fired() -> void:
	kick = 1.0
	kick_side = randf_range(-1.0, 1.0)
	flash = 1.0
	slide_t = 0.0
	if held == "launcher":
		drum_turn += TAU / 6.0


func muzzle() -> Vector3:
	var m: Vector3 = marks[held].get("Muzzle", Vector3(0, 0, -0.6))
	return _in_view(rig.global_transform * m)


func eject_point() -> Vector3:
	return _in_view(rig.global_transform * (marks[held].get("Eject", Vector3(0.03, 0, 0)) as Vector3))


## The gun is drawn with its own field of view; find where a point on it appears in the world.
func _in_view(p: Vector3) -> Vector3:
	var cam: Camera3D = player.camera
	var l := cam.global_transform.affine_inverse() * p
	var k := _ratio()
	return cam.global_transform * Vector3(l.x * k, l.y * k, l.z)


func _ratio() -> float:
	return tan(deg_to_rad(player.camera.fov) * 0.5) / tan(deg_to_rad(VM_FOV) * 0.5)


func _process(dt: float) -> void:
	if held == "" or not player.visible_gun:
		visible = false
		return
	visible = true
	var p := player
	var ads: float = p.ads
	var sm := minf(1.0, dt * 16.0)
	var speed: float = Vector2(p.velocity.x, p.velocity.z).length()
	kick = move_toward(kick, 0.0, dt * (7.5 if kick > 0.4 else 5.0))
	flash = maxf(0.0, flash - dt * 16.0)
	slide_t += dt
	if p.is_on_floor() and speed > 0.6:
		bob += dt * (5.2 + speed * 0.62)
	var amt := clampf(speed / 9.0, 0.0, 1.2) * lerpf(1.0, 0.12, ads)
	var sight: Vector3 = marks[held].get("Sight", Vector3(0, 0.08, 0))
	var hip: Vector3 = w.hip
	var aim := Vector3(-sight.x, -sight.y, -float(w.relief) - sight.z)
	var e := ads * ads * (3.0 - 2.0 * ads)
	var goal := hip.lerp(aim, e)
	goal += Vector3(sin(bob) * 0.0065, -absf(cos(bob)) * 0.0075, 0.0) * amt
	goal.y += sin(Time.get_ticks_msec() * 0.0016) * 0.0013 * (1.0 - e)
	sway = sway.lerp(Vector2(clampf(p.turn_rate.x, -5, 5), clampf(p.turn_rate.y, -5, 5)), minf(1.0, dt * 9.0))
	goal += Vector3(sway.x * 0.0030, -sway.y * 0.0028, 0) * lerpf(1.0, 0.3, e)
	var r := Vector3(sway.y * 0.010, sway.x * 0.012, sway.x * 0.016) * lerpf(1.0, 0.25, e)
	r.z += sin(bob) * 0.012 * amt
	# falling and landing
	goal.y += clampf(-p.velocity.y * 0.0022, -0.02, 0.02) - p.land_dip * 0.035
	# sprint: tuck the gun across the body
	var sp: float = p.sprint_pose
	goal = goal.lerp(hip + Vector3(-0.030, -0.045, 0.045), sp)
	r += Vector3(-0.22, 0.62, 0.16) * sp + Vector3(sin(bob) * 0.03, cos(bob * 0.5) * 0.02, 0) * sp
	# swap: down and back up
	if p.switch_left > 0.0:
		var k: float = p.switch_left / p.switch_time
		var s := sin(clampf(k, 0, 1) * PI)
		goal += Vector3(0.02, -0.22, 0.05) * s
		r += Vector3(-0.55, 0.15, 0.25) * s
	pos = pos.lerp(goal, sm)
	rot = rot.lerp(r, sm)
	var kk := kick * kick
	var back := lerpf(0.032, 0.018, e) * (0.6 + float(w.kick) * 22.0)
	rig.position = pos + Vector3(kick_side * 0.0015, 0.002 * kk, minf(back, 0.075) * kk)
	rig.rotation = rot + Vector3(minf(float(w.kick) * lerpf(2.6, 0.7, e), 0.16) * kk, kick_side * 0.006 * kk, kick_side * 0.02 * kk)
	left.position = w.left_at
	left.rotation = Vector3.ZERO
	left.visible = true
	_moving_parts(dt)
	if p.reload_left > 0.0:
		_reload(1.0 - p.reload_left / p.reload_time)
	else:
		_mag(Transform3D.IDENTITY, true)
		_hand(w.left)
	_melee_and_throw()
	_carried(dt)
	_light(dt)
	_beam()
	# Keep the optic's dot on the target
	reticle.material_override.set_shader_parameter("strength", lerpf(0.45, 1.25, e))
	if p.scoped():
		visible = false


## The laser: a dot where it lands and a hint of the beam
func _beam() -> void:
	if not w.get("laser", false) or player.reload_left > 0.0 or player.switch_left > 0.0 or player.sprint_pose > 0.4 or player.in_yard or player.scoped():
		return
	var cam: Camera3D = player.camera
	var o := cam.global_position
	var d := -cam.global_basis.z
	var q := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + d * 70.0, 1))
	var end: Vector3 = q.position if q else o + d * 70.0
	if not player.target.is_empty() and float(player.target.angle) < 0.004 and float(player.target.dist) < o.distance_to(end):
		end = o + d * (float(player.target.dist) - 0.3)
	var from := _in_view(rig.global_transform * ((Gunsmith.PLACE[held].laser[0] as Vector3) + Vector3(-0.005, 0.004, -0.035)))
	var far := o.distance_to(end)
	var fx: Fx = player.game.fx
	fx.part(Fx.GLOW, end - d * 0.05, Vector3.ZERO, Vector2.ONE * (0.10 + far * 0.012), 0.034, Color(1.0, 0.10, 0.06, 1.0), true)
	fx.part(Fx.GLOW, end - d * 0.05, Vector3.ZERO, Vector2.ONE * (0.03 + far * 0.004), 0.034, Color(1.0, 0.75, 0.70, 1.0), true)
	fx.trail(from, end, Color(1.0, 0.07, 0.04, 0.16), 0.010 + far * 0.0005, 0.034)


func _hand(pose: String) -> void:
	for k: String in arms:
		if k != "R_grip":
			arms[k].visible = k == pose


func _moving_parts(_dt: float) -> void:
	var g: Dictionary = parts[held]
	var base: Dictionary = rest[held]
	if g.has("slide"):
		var k := clampf(1.0 - absf(slide_t - 0.03) / 0.05, 0.0, 1.0)
		if player.ammo == 0 and player.reload_left <= 0.0:
			k = 1.0
		g.slide.transform = base.slide.translated(Vector3(0, 0, 0.034 * k))
	if g.has("pump"):
		var t := slide_t - 0.22
		var k := sin(clampf(t / 0.34, 0.0, 1.0) * PI)
		g.pump.transform = base.pump.translated(Vector3(0, 0, 0.085 * k))
		left.position.z += 0.085 * k
		rig.rotation.z -= 0.05 * k
	if g.has("bolt"):
		var t := (slide_t - 0.32) / 0.5
		if t > 0.0 and t < 1.0:
			var turn := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.8, 1.0, t))
			var pull := smoothstep(0.2, 0.45, t) * (1.0 - smoothstep(0.5, 0.8, t))
			var o := Vector3(0, 0.030, 0)
			g.bolt.transform = Transform3D(Basis(Vector3(0, 0, 1), turn * 0.9), o - Basis(Vector3(0, 0, 1), turn * 0.9) * o + Vector3(0, 0, 0.075 * pull)) * base.bolt
			rig.rotation.z += 0.10 * turn
			rig.rotation.x += 0.03 * pull
		else:
			g.bolt.transform = base.bolt
	if g.has("drum"):
		var now: float = g.drum.rotation.z
		var o := Vector3(0, 0.0130, 0)
		var a := lerp_angle(now, fmod(drum_turn, TAU), minf(1.0, _dt * 14.0))
		g.drum.rotation = Vector3(0, 0, a)
		g.drum.position = o - Basis(Vector3(0, 0, 1), a) * o


func _mag(t: Transform3D, shown: bool) -> void:
	var g: Dictionary = parts[held]
	if g.has("mag"):
		g.mag.visible = shown
		g.mag.transform = t * rest[held].mag


## One motion for every magazine: tip the gun, strip the old one, bring up a new one, slap it home.
func _reload(k: float) -> void:
	var tip := smoothstep(0.0, 0.16, k) * (1.0 - smoothstep(0.84, 1.0, k))
	# roll the underside towards the middle of the screen, where the work can be seen
	rig.rotation += Vector3(0.20, -0.30, -0.52) * tip
	rig.position += Vector3(-0.055, 0.080, -0.030) * tip
	var at: Vector3 = marks[held].get("Mag", Vector3(0, -0.08, -0.09))
	if held == "shotgun":
		# thumb shells in one at a time
		var n := 4.0
		var c := fmod(clampf((k - 0.12) / 0.74, 0.0, 0.999) * n, 1.0)
		var up := sin(c * PI)
		_hand("L_hold" if k > 0.08 and k < 0.9 else w.left)
		if k > 0.08 and k < 0.9:
			left.position = Vector3(-0.01, -0.17 + 0.13 * up, -0.05)
			left.rotation = Vector3(0.2, 0, -0.25)
			if up > 0.95:
				rig.position.y += 0.004
		return
	if held == "launcher":
		_hand("L_hold" if k > 0.10 and k < 0.9 else w.left)
		if k > 0.1 and k < 0.9:
			var up := sin(fmod(clampf((k - 0.1) / 0.8, 0.0, 0.999) * 3.0, 1.0) * PI)
			left.position = Vector3(-0.045, -0.17 + 0.13 * up, -0.03)
			drum_turn += 0.05
		return
	var away := Vector3(-0.05, -0.30, 0.06)
	if k < 0.16:
		_mag(Transform3D.IDENTITY, true)
		_hand(w.left if k < 0.06 else "L_hold")
		left.position = left.position.lerp(at + Vector3(0, -0.02, 0), smoothstep(0.0, 0.16, k)) if k < 0.06 else at + Vector3(0, -0.02, 0)
	elif k < 0.40:
		var d := smoothstep(0.16, 0.40, k)
		var off := away * d
		_hand("L_hold")
		left.position = at + off + Vector3(0, -0.02, 0)
		left.rotation = Vector3(0.5, 0.2, -0.4) * d
		_mag(Transform3D(Basis.from_euler(left.rotation), off), d < 0.98)
	elif k < 0.70:
		var d := 1.0 - smoothstep(0.42, 0.70, k)
		var off := away * d
		_hand("L_hold")
		left.position = at + off + Vector3(0, -0.02, 0)
		left.rotation = Vector3(0.5, 0.2, -0.4) * d
		_mag(Transform3D(Basis.from_euler(left.rotation), off), true)
	else:
		_mag(Transform3D.IDENTITY, true)
		var slap := clampf(1.0 - absf(k - 0.72) / 0.05, 0.0, 1.0)
		rig.position.y += 0.012 * slap
		rig.rotation.x += 0.05 * slap
		if k < 0.78:
			_hand("L_hold")
			left.position = at + Vector3(0, -0.02, 0)
		else:
			_hand(w.left)
			left.position = Vector3(w.left_at).lerp(Vector3(w.left_at) + Vector3(-0.02, -0.05, 0.10), 1.0 - smoothstep(0.78, 0.93, k))


## Key poses for the left hand, seen from the eye: moment, position, turn.
const SLASH := [
	[0.00, Vector3(-0.30, -0.36, -0.30), Vector3(0.15, 0.20, 0.10)],
	[0.20, Vector3(-0.25, -0.095, -0.43), Vector3(0.10, 0.25, 0.25)],
	[0.44, Vector3(-0.04, -0.060, -0.54), Vector3(-0.05, -0.15, -0.10)],
	[0.62, Vector3(0.09, -0.125, -0.53), Vector3(-0.05, -0.50, -0.30)],
	[1.00, Vector3(-0.06, -0.48, -0.36), Vector3(0.00, -0.30, -0.20)]]
const LOB := [
	[0.00, Vector3(-0.26, -0.40, -0.30), Vector3(0.20, 0.10, 0.00)],
	[0.26, Vector3(-0.21, -0.080, -0.37), Vector3(0.30, 0.15, 0.15)],
	[0.40, Vector3(-0.20, -0.045, -0.36), Vector3(0.38, 0.15, 0.15)],
	[0.58, Vector3(-0.08, -0.055, -0.60), Vector3(-0.10, 0.00, -0.10)],
	[0.74, Vector3(-0.08, -0.170, -0.62), Vector3(-0.30, -0.05, -0.25)],
	[1.00, Vector3(-0.16, -0.50, -0.42), Vector3(-0.30, 0.00, -0.20)]]


func _pose_left(keys: Array, k: float) -> void:
	var i := 0
	while i < keys.size() - 2 and k > float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var t := smoothstep(float(a[0]), float(b[0]), k)
	var at := (a[1] as Vector3).lerp(b[1], t)
	var turn := (a[2] as Vector3).lerp(b[2], t)
	left.transform = rig.transform.affine_inverse() * Transform3D(Basis.from_euler(turn), at)


func _melee_and_throw() -> void:
	var stab: float = player.stab
	var toss: float = player.toss
	knife.visible = stab > 0.0
	frag.visible = toss > player.TOSS_TIME * 0.42
	if stab > 0.0:
		var k: float = 1.0 - stab / player.STAB_TIME
		var s := sin(clampf(k, 0, 1) * PI)
		_hand("L_hold")
		rig.position += Vector3(0.05, -0.09, 0.05) * s
		rig.rotation += Vector3(-0.2, -0.2, -0.3) * s
		_pose_left(SLASH, k)
		var cut := smoothstep(0.16, 0.60, k)
		knife.rotation = Vector3(lerpf(0.95, 0.30, cut), lerpf(0.35, -0.75, cut), 0.0)
		knife.position = Vector3(0, 0.012, -0.012)
		knife.scale = Vector3.ONE * 1.3
	elif toss > 0.0:
		var k: float = 1.0 - toss / player.TOSS_TIME
		_hand("L_hold")
		rig.position += Vector3(0.035, -0.05, 0.04) * sin(k * PI)
		rig.rotation += Vector3(0, -0.1, -0.22) * sin(k * PI)
		_pose_left(LOB, k)


## A power cell hangs from the left hand while you run it to the tower.
func _carried(dt: float) -> void:
	_lift = move_toward(_lift, 1.0 if player.carrying else 0.0, dt * 3.2)
	cell.visible = player.carrying and player.stab <= 0.0 and player.toss <= 0.0
	if not cell.visible:
		return
	_hand("L_hold")
	var k := 1.0 - _lift * _lift * (3.0 - 2.0 * _lift)
	left.transform = rig.transform.affine_inverse() * Transform3D(Basis.from_euler(CARRY[1] + Vector3(0.05 * sin(bob), 0, 0.06 * cos(bob * 0.5) + sway.x * 0.03)), CARRY[0] + Vector3(sin(bob) * 0.006 - sway.x * 0.004, -0.30 * k - absf(cos(bob)) * 0.010, 0))
	cell.transform = Transform3D(Basis.from_euler(CARRY[3]).scaled(Vector3.ONE * 0.42), CARRY[2])

const CARRY := [Vector3(-0.215, -0.085, -0.46), Vector3(0.10, 0.25, 0.10), Vector3(0.0, -0.225, 0.0), Vector3.ZERO]


## Pass the light where you stand to the shader.
func _light(dt: float) -> void:
	_shade_wait -= 1
	if _shade_wait <= 0:
		_shade_wait = 8
		var from: Vector3 = player.camera.global_position
		var q := PhysicsRayQueryParameters3D.create(from, from + World.SUN * 90.0, 1)
		shade = 0.0 if get_world_3d().direct_space_state.intersect_ray(q) else 1.0
		var c: Color = player.game.world.lamp_at(from)
		lamps = Vector4(c.r, c.g, c.b, c.a)
		_key = player.game.world.lamp_key(from)
		var ahead: Vector3 = -player.camera.global_basis.z
		ahead = Vector3(ahead.x, 0, ahead.z).normalized()
		var f := Color(0, 0, 0)
		for m: float in [4.0, 9.0, 16.0]:
			f += player.game.world.lamp_at(from + ahead * m) * (0.45 - m * 0.012)
		_front = Vector4(f.r, f.g, f.b, 0.0)
	var s: Vector4 = _state
	s.x = _ratio()
	s.y = lerpf(s.y, shade, minf(1.0, dt * 6.0))
	s.z = flash * float(w.flash)
	_state = s
	_lamps_now = _lamps_now.lerp(lamps, minf(1.0, dt * 5.0))
	RenderingServer.global_shader_parameter_set("vm_state", s)
	RenderingServer.global_shader_parameter_set("vm_lamps", _lamps_now)
	_key_now = _key_now.lerp(_key, minf(1.0, dt * 4.0))
	_front_now = _front_now.lerp(_front, minf(1.0, dt * 4.0))
	RenderingServer.global_shader_parameter_set("vm_key", _key_now)
	RenderingServer.global_shader_parameter_set("vm_front", _front_now)


var _state := Vector4(1, 1, 0, 0)
var _lamps_now := Vector4(0, 0, 0, 1)
var _key := Vector4(-0.3, 0.9, 0.3, 0)            # which way the strongest lamp is, and how much of the light is its
var _key_now := Vector4(-0.3, 0.9, 0.3, 0)
var _front := Vector4.ZERO                        # the light in the street ahead
var _front_now := Vector4.ZERO
