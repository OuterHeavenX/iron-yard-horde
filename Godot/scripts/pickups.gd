class_name Pickups
extends Node3D
## Supplies and alien cores lying about. Walk near and they come to you.

# Kept for good: whatever nobody holds on to is thrown away, and the browser would have to build it again in mid-fight
const GLOW := preload("res://shaders/power.gdshader")
const SIGNS := preload("res://assets/fx/powers.png")
const MODELS := {"ammo": ["ammo", "gadgets"], "health": ["medkit", "gadgets"], "core": ["core", "gadgets"], "nade": ["frag", "guns"]}
const SIZE := {"ammo": 1.35, "health": 1.45, "core": 1.0, "nade": 2.4}
const KINDS := {"ammo": Color(0.55, 1.0, 0.45), "health": Color(1.0, 0.35, 0.35), "core": Color(0.82, 0.40, 1.0), "nade": Color(1.0, 0.72, 0.28)}

## Dropped now and then, and by anything special: [what the screen says, colour, seconds]
const POWERS := {
	"rage": ["TRIPLE DAMAGE", Color(1.0, 0.30, 0.18), 15.0],
	"double": ["DOUBLE PAY", Color(1.0, 0.76, 0.22), 25.0],
	"full": ["FULL AMMO", Color(0.50, 1.0, 0.45), 0.0],
	"wave": ["SHOCKWAVE", Color(0.40, 0.85, 1.0), 0.0],
	"rush": ["ADRENALINE", Color(0.90, 0.45, 1.0), 14.0],
}

class Item:
	var kind: String
	var node: Node3D
	var pos: Vector3
	var age := 0.0

var game: Node
var items: Array[Item] = []
var double := 0.0                  # seconds of double pay left
var _since_power := 0.0
var _last_power := ""


func setup(g: Node) -> void:
	game = g
	Props.material("gadgets/core").set_shader_parameter("glow_power", 0.9)
	Props.material("guns/frag").set_shader_parameter("glow_power", 2.0)


func clear() -> void:
	double = 0.0
	for i in items:
		i.node.queue_free()
	items.clear()


func drop(kind: String, at: Vector3) -> void:
	if items.size() >= 26:
		items[0].node.queue_free()
		items.pop_front()
	var i := Item.new()
	i.kind = kind
	i.pos = Vector3(at.x, game.world.height(at.x, at.z) + 0.5, at.z)
	var n := Props.make(MODELS[kind][0], MODELS[kind][1])
	for c in n.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	i.node = n
	n.scale = Vector3.ONE * float(SIZE[kind])
	n.global_position = i.pos
	items.append(i)


## A power-up, turning slowly in its own light. Walk into it.
func power(at: Vector3, which := "") -> void:
	if which == "":
		var can: Array = POWERS.keys().filter(func(k): return k != _last_power)
		which = can[randi() % can.size()]
	_last_power = which
	_since_power = 0.0
	var i := Item.new()
	i.kind = which
	i.pos = Vector3(at.x, game.world.height(at.x, at.z) + 1.0, at.z)
	var n := Node3D.new()
	for k in 2:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * (2.1 if k == 0 else 1.15)
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = GLOW
		m.set_shader_parameter("sheet", SIGNS)
		m.set_shader_parameter("tile", float(POWERS.keys().find(which)))
		m.set_shader_parameter("tone", POWERS[which][1])
		m.set_shader_parameter("halo", 1.0 if k == 0 else 0.0)
		m.render_priority = k
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	add_child(n)
	i.node = n
	n.global_position = i.pos
	items.append(i)
	game.sfx.play_at("cell", i.pos, 2.0, 0.0, 1.3)


## Now and then an ordinary kill leaves one behind.
func maybe_power(at: Vector3) -> void:
	if _since_power > 26.0 and randf() < 0.022:
		power(at)


func _use(kind: String) -> void:
	var p: Player = game.player
	var q: Array = POWERS[kind]
	game.hud.banner(q[0], {"rage": "Everything you shoot hits three times as hard", "double": "Scrap and XP count twice", "full": "Every weapon, and grenades", "wave": "", "rush": "Faster feet, faster gun"}[kind], q[1], 1.9)
	game.sfx.play("power", 0.0, 0.0)
	match kind:
		"rage": p.rage = float(q[2])
		"double": double = float(q[2])
		"full":
			p.add_ammo(1.0)
			p.ammo = maxi(p.ammo, int(p.w.mag))
			p.grenades = maxi(p.grenades, int(game.progress.mods.nades) + 1)
		"rush": p.overdrive = maxf(p.overdrive, float(q[2]))
		"wave":
			var at := p.global_position
			game.fx.dust_ring(at, 24.0)
			game.fx.part(Fx.RING, at + Vector3(0, 0.8, 0), Vector3.ZERO, Vector2(1.0, 52.0), 0.7, Color(q[1], 0.9), true)
			game.fx.light(at + Vector3(0, 2, 0), q[1], 9.0, 34.0, 0.7)
			game.sfx.play("slam", 4.0, 0.0, 0.8)
			p.shake = 0.8
			for f: Horde.Foe in game.horde.around(at, 26.0):
				var amount: float = 420.0 * game.horde.hp_scale
				game.horde.hurt(f, amount if f != game.horde.boss else minf(amount, f.max_hp * 0.1), "blast", false, (f.pos - at).normalized(), 5.0)


## Could you use one of these now?
func wanted(kind: String) -> bool:
	var p: Player = game.player
	match kind:
		"ammo": return p.needs_ammo()
		"health": return p.health < p.max_health - 1.0
		"nade": return p.grenades < int(game.progress.mods.nades)
		"core": return true
	return false


## The dog has brought it.
func fetch(i: Item) -> void:
	_take(i)
	i.node.queue_free()
	items.erase(i)


func tick(dt: float) -> void:
	_since_power += dt
	if double > 0.0:
		double = maxf(0.0, double - dt)
		if double == 0.0:
			game.sfx.play("power_end", 0.0, 0.0)
	var p: Player = game.player
	var chest := p.global_position + Vector3(0, 0.9, 0)
	for n in range(items.size() - 1, -1, -1):
		var i := items[n]
		i.age += dt
		var d := i.pos.distance_to(chest)
		var wanted := true
		if POWERS.has(i.kind):
			if p.alive and d < 1.7 and i.age > 0.3:
				_use(i.kind)
				i.node.queue_free()
				items.remove_at(n)
			elif i.age > 22.0:
				i.node.queue_free()
				items.remove_at(n)
			else:
				if p.alive and d < 4.0 and i.age > 0.3:
					i.pos = i.pos.move_toward(chest, dt * 7.0)
				i.node.global_position = i.pos + Vector3(0, sin(i.age * 2.2) * 0.10, 0)
				i.node.visible = i.age < 16.0 or fmod(i.age, 0.36) < 0.24
			continue
		match i.kind:
			"ammo": wanted = p.needs_ammo()
			"health": wanted = p.health < p.max_health - 1.0
			"nade": wanted = p.grenades < int(game.progress.mods.nades)
		if p.alive and wanted and d < (4.5 if i.kind != "core" else 9.0) and i.age > 0.35:
			i.pos = i.pos.move_toward(chest, dt * (6.0 + 22.0 / maxf(d, 0.8)))
			if d < 0.8:
				_take(i)
				i.node.queue_free()
				items.remove_at(n)
				continue
		i.node.global_position = i.pos + Vector3(0, sin(i.age * 2.6) * 0.08, 0)
		i.node.rotation = Vector3(0.18, i.age * 1.8, 0.0)
		if fmod(i.age, 0.5) < dt:
			game.fx.part(Fx.GLOW, i.node.global_position, Vector3(0, 0.3, 0), Vector2(1.1, 0.7), 0.7, Color(KINDS[i.kind], 0.35), true)
		if i.age > 45.0:
			i.node.queue_free()
			items.remove_at(n)


func _take(i: Item) -> void:
	var p: Player = game.player
	match i.kind:
		"ammo":
			p.add_ammo(0.18)
			game.hud.points("+ AMMO", KINDS.ammo)
			game.sfx.play("pickup")
		"health":
			p.health = minf(p.max_health, p.health + p.max_health * 0.3)
			game.hud.points("+ HEALTH", KINDS.health)
			game.sfx.play("heal")
		"nade":
			p.grenades += 1
			game.hud.points("+ GRENADE", KINDS.nade)
			game.sfx.play("pickup")
		"core":
			game.progress.cores += 1
			game.run.cores += 1
			game.hud.points("+1 ALIEN CORE", KINDS.core)
			game.sfx.play("core")
	game.fx.sparkle(p.global_position + Vector3(0, 0.9, 0) - p.global_basis.z, KINDS[i.kind], 5, 2.0)
