class_name Loot
extends Node3D
## Special guns: they fall out of marked enemies and bosses, stand in a beam of their colour, and do things ordinary guns do not.

class Drop:
	var item: Dictionary
	var node: Node3D
	var beam: MeshInstance3D
	var at: Vector3
	var vel: Vector3
	var t := 0.0
	var down := false

class Hole:
	var at: Vector3
	var t := 0.0
	var node: MeshInstance3D
	var damage := 0.0
	var ate := 0

var game: Node
var drops: Array[Drop] = []
var holes: Array[Hole] = []
var fresh := {}                    # the one you have just picked up; you can take it into your hands at once
var fresh_left := 0.0
var perks: Array = []              # of the gun in your hands
var power := ""
var _kills := 0
var _busy := false                 # a perk is at work: what it does must not set off another
var _boom_wait := 0.0
var _mats: Array[ShaderMaterial] = []
var _hole_mat: ShaderMaterial
const BEAM := preload("res://shaders/lootbeam.gdshader")      # stays loaded, so that it is only built once


func setup(g: Node) -> void:
	game = g
	for r in Gunsmith.RARITY:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/trophy.gdshader")
		m.set_shader_parameter("tone", Vector3(r.color.r, r.color.g, r.color.b))
		_mats.append(m)
	_hole_mat = ShaderMaterial.new()
	_hole_mat.shader = load("res://shaders/hole.gdshader")


func clear() -> void:
	for d in drops:
		d.node.queue_free()
		d.beam.queue_free()
	drops.clear()
	for h in holes:
		h.node.queue_free()
	holes.clear()
	fresh = {}
	fresh_left = 0.0
	_kills = 0


func now_holding(id: String) -> void:
	var i: Dictionary = game.progress.item(id)
	perks = i.get("p", [])
	power = str(i.get("s", ""))


# ---------------------------------------------------------------- dropping

func luck() -> float:
	return clampf(0.02 * game.wave + (0.15 if game.progress.base_rank("shop") >= 3 else 0.0), 0.0, 1.0)


func drop(at: Vector3, least := 1, more := 0.0, sure := "") -> void:
	var item := Gunsmith.roll(luck() + more, least, game.progress.level, game.progress.weapons.keys(), sure)
	if drops.size() > 9:
		_take(drops[0])
	var d := Drop.new()
	d.item = item
	d.at = at + Vector3(0, 1.0, 0)
	var a := randf() * TAU
	d.vel = Vector3(cos(a) * 1.8, 6.2, sin(a) * 1.8)
	d.node = _model(item.id, int(item.r))
	add_child(d.node)
	d.beam = _beam(Gunsmith.color(item), int(item.r))
	add_child(d.beam)
	d.node.global_position = d.at
	d.beam.global_position = d.at
	drops.append(d)
	game.sfx.play_at("loot_drop", d.at, 2.0, 0.0, 1.0 + 0.08 * int(item.r))
	if int(item.r) >= 4:
		game.sfx.play("loot_4", -2.0, 0.0)
		game.hud.banner("LEGENDARY", "It fell over there", Gunsmith.color(item), 2.2)


## For the loading screen
func sample(at: Vector3) -> void:
	drop(at, 4, 1.0)
	_open(at + Vector3(2, 0, 0), 1.0)


func _model(id: String, r: int) -> Node3D:
	var n := Node3D.new()
	var g: Node3D = Props.scene("guns/" + id).instantiate()
	for c in g.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).material_override = _mats[r]
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(g)
	g.position = Vector3(0, 0.02, 0.18)
	n.scale = Vector3.ONE * (1.35 if id != "pistol" else 2.0)
	return n


func _beam(c: Color, r: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	var h: float = [4.0, 5.0, 7.0, 10.0, 26.0][r]
	q.size = Vector2(2.4, h)
	q.center_offset = Vector3(0, h * 0.5, 0)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = BEAM
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("strength", 0.55 + 0.16 * r)
	mi.material_override = m
	mi.extra_cull_margin = 30.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Chances of a gun falling out of somebody.
func from_kill(f: Horde.Foe) -> void:
	if Horde.BOSSES.has(f.who()):
		drop(f.pos, 3, 0.25)
		if game.wave >= 10:
			game.later(0.5, func(): drop(f.pos, 2, 0.1))
	elif f.elite != "":
		if randf() < 0.62 or int(game.progress.counts.get("finds", 0)) == 0:
			drop(f.pos, 1, 0.0)
	elif f.loot:
		drop(f.pos, 2, 0.1)
	elif randf() < 0.0022 * (1.0 + 0.2 * (float(f.kind.st.mass) - 1.0)):
		drop(f.pos, 1, -0.1)


# ---------------------------------------------------------------- picking up

func _take(d: Drop) -> void:
	drops.erase(d)
	d.node.queue_free()
	d.beam.queue_free()
	take(d.item)


func take(item: Dictionary) -> void:
	var pr: Progress = game.progress
	var c := Gunsmith.color(item)
	var was: Dictionary = pr.item(item.id)
	var got := pr.keep_find(item)
	pr.count("finds")
	pr.counts["best_find"] = maxi(int(pr.counts.get("best_find", 0)), int(item.r))
	game.sfx.play("loot_%d" % clampi(int(item.r), 1, 4), 0.0, 0.0)
	var words := []
	if item.has("s"):
		words.append(Gunsmith.POWERS[item.s][0])
	for p: String in item.p:
		words.append(Gunsmith.PERKS[p][0])
	var sold: bool = got.has("sold") and int(got.sold.u) == int(item.u)
	game.toasts.add({"gun": item.id, "title": Gunsmith.title(item), "sub": "Melted down: +%d scrap" % int(got.scrap) if sold else ", ".join(words), "color": c, "over": "NEW WEAPON" if got.new else ("" if int(item.r) < 4 else "LEGENDARY")})
	if game.player.alive:
		game.fx.sparkle(game.player.global_position + Vector3(0, 0.9, 0) - game.player.global_basis.z, c, 14, 3.0)
	if not sold:
		fresh = item
		fresh_left = 10.0
		# Better than the plain one you carry: no need to ask. It only jumps into your hands if you are holding that kind
		if was.is_empty() and game.player.slots.has(item.id):
			if game.player.weapon == item.id:
				hold_fresh()
			else:
				pr.use_find(item)
				game.player.mag_of.erase(item.id)


## Take the last find into your hands.
func hold_fresh() -> void:
	if fresh.is_empty():
		return
	var id: String = fresh.id
	game.progress.use_find(fresh)
	fresh = {}
	fresh_left = 0.0
	game.player.take_up(id)
	game.sfx.play("rack_r", -2.0)


func tick(dt: float) -> void:
	_boom_wait -= dt
	fresh_left = maxf(0.0, fresh_left - dt)
	if fresh_left <= 0.0:
		fresh = {}
	var p: Player = game.player
	var me := p.global_position
	for i in range(drops.size() - 1, -1, -1):
		var d := drops[i]
		d.t += dt
		if not d.down:
			d.vel.y -= 16.0 * dt
			var n := d.at + d.vel * dt
			if game.world.height(n.x, n.z) > d.at.y + 0.4:
				n.x = d.at.x
				n.z = d.at.z
			d.at = n
			var g: float = game.world.height(d.at.x, d.at.z)
			if d.at.y < g + 0.75 and d.vel.y < 0.0:
				d.at.y = g + 0.75
				d.down = true
				game.sfx.play_at("land", d.at, -2.0)
				game.fx.part(Fx.RING, d.at - Vector3(0, 0.6, 0), Vector3.ZERO, Vector2(0.4, 2.6), 0.5, Color(Gunsmith.color(d.item), 0.8), true)
		var bob := Vector3(0, 0.07 * sin(d.t * 2.4), 0) if d.down else Vector3.ZERO
		d.node.global_position = d.at + bob
		d.node.rotation = Vector3(0.0, d.t * 1.5, 0.16)
		d.beam.global_position = d.at - Vector3(0, 0.7, 0)
		if fmod(d.t, 0.16) < dt and d.at.distance_squared_to(me) < 2500.0:
			game.fx.part(Fx.GLOW, d.at + game.fx.rnd(0.5) - Vector3(0, 0.4, 0), Vector3(0, 1.2, 0), Vector2(0.10, 0.03), 1.1, Color(Gunsmith.color(d.item), 0.9), true)
		var reach := 1.9 if p.ride == null else 3.6
		if p.alive and d.t > 0.7 and Vector2(d.at.x - me.x, d.at.z - me.z).length() < reach and absf(d.at.y - me.y) < 3.0:
			_take(d)
	for i in range(holes.size() - 1, -1, -1):
		_swallow(holes[i], dt)


## The wave is over: whatever is still lying about is brought in for you.
func bring_in() -> void:
	var n := 0
	for d: Drop in drops.duplicate():
		n += 1
		game.later(1.2 + n * 0.7, func():
			if drops.has(d):
				_take(d))


# ---------------------------------------------------------------- what they do

func gilds(f: Horde.Foe) -> bool:
	return power == "midas" and not _busy and not Horde.BOSSES.has(f.who()) and f.ice <= 0.0 and game.player.ride == null


## A round of yours has hit. Returns nothing; may hurt others.
func hit(f: Horde.Foe, dmg: float, dir: Vector3, at: Vector3) -> void:
	if _busy or perks.is_empty():
		return
	var w: Dictionary = game.player.w
	var often: float = clampf(float(w.interval) / float(w.pellets), 0.05, 0.6)
	_busy = true
	if "explosive" in perks and _boom_wait <= 0.0 and randf() < 0.06 + often * 0.75:
		_boom_wait = 0.28
		game.pop(at, 2.7, dmg * 1.5)
	if "frost" in perks and f.alive and randf() < 0.04 + often * 0.45:
		if float(f.kind.st.mass) < 5.0 and f.elite == "" and not Horde.BOSSES.has(f.who()) and not f.state in [Horde.CLIMBING, Horde.SPAWN, Horde.AIR, Horde.LEAP]:
			f.ice = maxf(f.ice, 2.4)
			f.iced = true
			game.fx.ice_bits(f.body_pos(), 5)
			game.sfx.play_at("ice", f.pos, -6.0, 0.15)
		else:
			f.chill = maxf(f.chill, 2.5)
	if "ricochet" in perks and randf() < 0.55:
		var o := _next(at, 9.0, f)
		if o:
			var to := o.body_pos()
			game.fx.trail(at, to, Color(1.0, 0.85, 0.5, 0.9), 0.035, 0.10)
			game.sfx.play_at("ricochet", at, -7.0, 0.2)
			game.player.hit_foe(o, dmg * 0.7, false, (to - at).normalized(), to, "", false, true)
	_busy = false


func _next(at: Vector3, r: float, but: Horde.Foe) -> Horde.Foe:
	var best: Horde.Foe
	var bd := r
	for o: Horde.Foe in game.horde.around(at, r):
		var d := o.body_pos().distance_to(at)
		if o != but and d < bd:
			bd = d
			best = o
	return best


func killed(f: Horde.Foe, cause: String) -> void:
	if _busy or not cause in ["gun", "arc", "blast"] or game.player.ride:
		return
	if cause == "blast" and game.player.weapon != "launcher":
		return
	var p: Player = game.player
	var at := f.body_pos()
	var dmg: float = float(p.w.damage) * float(p.w.pellets) * (0.5 if p.weapon in ["shotgun", "sniper", "launcher"] else 1.0)
	_busy = true
	if "vampire" in perks and p.alive:
		p.health = minf(p.max_health, p.health + 2.0 + p.max_health * 0.022)
	if "splinter" in perks:
		var n := 0
		for o: Horde.Foe in game.horde.around(at, 6.5):
			if o != f and n < 4:
				n += 1
				game.fx.trail(at, o.body_pos(), Color(1.0, 0.95, 0.85, 0.8), 0.05, 0.09)
				game.horde.hurt(o, dmg * 0.8, "gun", false, (o.pos - f.pos).normalized(), 1.0)
		if n > 0:
			game.sfx.play_at("shatter", at, -9.0, 0.2, 1.5)
	match power:
		"thunder":
			game.chain(f, at, maxf(dmg * 1.4, 40.0 * game.horde.hp_scale), 3, Color(0.55, 0.85, 1.0))
			var top := at + Vector3(randf_range(-3, 3), 16.0, randf_range(-3, 3))
			for i in 3:
				game.fx.trail(top, at, Color(0.55, 0.82, 1.0, 1.0), [2.6, 1.3, 0.5][i], [0.10, 0.17, 0.24][i], 1.0 + randf())
			game.fx.part(Fx.GLOW, at, Vector3.ZERO, Vector2(3.4, 1.0), 0.22, Color(0.6, 0.85, 1.0, 1.0), true)
			game.fx.part(Fx.STAR_A, at, Vector3.ZERO, Vector2(1.6, 2.6), 0.16, Color(0.8, 0.93, 1.0, 1.0), true)
			game.fx.sparkle(at, Color(0.6, 0.88, 1.0), 6, 4.0)
		"inferno":
			game.fx.part(Fx.FIRE_A, at, Vector3(0, 1.0, 0), Vector2(1.0, 4.2), 0.42, Color(1.0, 0.75, 0.45, 0.95), true)
			game.fx.part(Fx.RING, f.pos + Vector3(0, 0.2, 0), Vector3.ZERO, Vector2(0.8, 7.0), 0.3, Color(1.0, 0.45, 0.12, 0.7), true)
			game.sfx.play_at("whoosh", at, -5.0, 0.15)
			for o: Horde.Foe in game.horde.around(at, 4.6):
				if o != f:
					o.burn = 4.0
					o.burn_dps = maxf(o.burn_dps, maxf(dmg * 0.6, 16.0 * game.horde.hp_scale))
		"hole":
			_kills += 1
			if _kills % 10 == 0 and holes.size() < 2:
				_open(f.pos, dmg)
		"midas":
			var more := int(ceil(float(f.kind.st.scrap) * 2.0 * float(game.progress.mods.scrap) * (1.0 + 0.04 * (game.wave - 1))))
			game.progress.scrap += more
			game.run.scrap += more
			game.fx.coins(at, 5)
			game.sfx.play_at("coin", f.pos, -5.0, 0.12)
	_busy = false


func _open(at: Vector3, dmg: float) -> void:
	var h := Hole.new()
	h.at = at + Vector3(0, 1.7, 0)
	h.damage = maxf(dmg * 5.0, 260.0 * game.horde.hp_scale)
	h.node = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(9, 9)
	h.node.mesh = q
	h.node.material_override = _hole_mat.duplicate()
	h.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.node.extra_cull_margin = 6.0
	add_child(h.node)
	h.node.global_position = h.at
	holes.append(h)
	game.sfx.play_at("hole", h.at, 4.0)


func _swallow(h: Hole, dt: float) -> void:
	h.t += dt
	var k := smoothstep(0.0, 0.35, h.t) * (1.0 - smoothstep(2.45, 2.7, h.t))
	(h.node.material_override as ShaderMaterial).set_shader_parameter("size", k)
	if h.t < 2.5:
		for f: Horde.Foe in game.horde.around(h.at, 11.0):
			if f == game.horde.boss or f.elite != "" and float(f.kind.st.mass) > 5.0 or f.state in [Horde.CLIMBING, Horde.AIR]:
				continue
			var to := h.at - f.pos
			to.y = 0.0
			var d := to.length()
			var pull := to.normalized() * 11.0 * dt * clampf(1.3 - d / 11.0, 0.2, 1.0) * 5.0 + Vector3(-to.z, 0, to.x).normalized() * dt * 16.0
			f.push = f.push * 0.9 + pull
			if d < 1.5 and float(f.kind.st.mass) < 5.0:
				h.ate += 1
				game.horde.hurt(f, h.damage, "blast", false, Vector3.UP, 0.0)
				if not f.alive:
					f.gone = true
		if fmod(h.t, 0.05) < dt:
			var a := randf() * TAU
			var o := Vector3(cos(a), randf_range(-0.2, 0.5), sin(a)) * randf_range(4.0, 8.0)
			game.fx.part(Fx.STREAK, h.at + o, -o * 1.9 + Vector3(-o.z, 0, o.x) * 0.8, Vector2(0.06, 0.02), 0.5, Color(0.8, 0.5, 1.0, 1.0), true, Vector3(0, 0, 0.05))
		return
	if h.t >= 2.5 and h.damage > 0.0:
		_busy = true
		game.blast(h.at, 6.5, h.damage, "blast")
		game.fx.part(Fx.RING, h.at, Vector3.ZERO, Vector2(1.0, 16.0), 0.45, Color(0.7, 0.4, 1.0, 0.9), true)
		_busy = false
		h.damage = 0.0
	if h.t > 2.75:
		h.node.queue_free()
		holes.erase(h)
