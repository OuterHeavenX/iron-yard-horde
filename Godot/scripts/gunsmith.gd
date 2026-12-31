class_name Gunsmith
extends RefCounted
## What can be done to a gun: parts bolted on, paint, and the special ones you find lying about.

# ---------------------------------------------------------------- parts

const SLOTS := {"optic": "SIGHT", "muzzle": "MUZZLE", "mag": "MAGAZINE", "side": "RAIL"}

## slot, name, what it does, price for the cheapest gun, model
const PARTS := {
	"magnifier": ["optic", "MAGNIFIER", "Sits behind the sight. Aiming brings them much closer", 420, "magnifier"],
	"thermal": ["optic", "THERMAL EYE", "Anything alive glows in the scope, even through fog and rain", 900, "thermal"],
	"silencer": ["muzzle", "SILENCER", "A soft cough, no flash, a quarter less recoil. Hits reach further", 380, "silencer"],
	"brake": ["muzzle", "COMPENSATOR", "Nearly half the recoil gone", 380, "brake"],
	"choke": ["muzzle", "CHOKE", "Keeps the pellets a third closer together", 380, "brake"],
	"extended": ["mag", "LONG MAGAZINE", "Half as many rounds again", 450, ""],
	"twin": ["mag", "TAPED MAGAZINES", "Two taped together: reload in two thirds of the time", 450, ""],
	"laser": ["side", "LASER", "Shoot from the hip and hit. Halves the spread", 340, "laser"],
	"grip": ["side", "FORE GRIP", "Aim a third faster, and the gun climbs less", 340, "grip"],
}

const FITS := {
	"pistol": ["silencer", "brake", "extended", "laser"],
	"rifle": ["magnifier", "silencer", "brake", "extended", "twin", "laser", "grip"],
	"smg": ["magnifier", "extended", "twin", "laser", "grip"],
	"shotgun": ["choke", "laser"],
	"sniper": ["thermal", "silencer", "brake", "extended"],
	"lmg": ["magnifier", "silencer", "brake", "extended", "laser", "grip"],
	"launcher": ["magnifier", "laser", "grip"],
	"arc": ["magnifier", "laser", "grip"],
}

## Where they go on each gun: [place, size]. The muzzle's own mark is used for what goes in front.
const PLACE := {
	"pistol": {"laser": [Vector3(0.004, -0.013, -0.135), 0.72], "silencer": 0.82, "brake": 0.86},
	"rifle": {"laser": [Vector3(-0.0245, 0.020, -0.415), 1.0], "grip": [Vector3(0, -0.022, -0.40), 1.0], "magnifier": [Vector3(0, 0.0, 0.066), 0.86], "silencer": 1.0, "brake": 1.12},
	"smg": {"laser": [Vector3(-0.0205, 0.026, -0.165), 0.86], "grip": [Vector3(0, -0.012, -0.205), 0.0], "magnifier": [Vector3(0, 0.0, 0.064), 0.86]},
	"shotgun": {"laser": [Vector3(-0.0165, 0.014, -0.505), 0.9], "choke": 1.28},
	"sniper": {"thermal": [Vector3(0, 0.0, -0.232), 1.0], "silencer": 1.12, "brake": 1.30},
	"lmg": {"laser": [Vector3(-0.0245, 0.016, -0.36), 1.0], "grip": [Vector3(0, -0.030, -0.42), 1.0], "magnifier": [Vector3(0, 0.0, 0.066), 0.86], "silencer": 1.05, "brake": 1.18},
	"launcher": {"laser": [Vector3(-0.030, 0.042, -0.36), 1.0], "grip": [Vector3(0, -0.057, -0.13), 0.0], "magnifier": [Vector3(0, 0.0, 0.066), 0.86]},
	"arc": {"laser": [Vector3(-0.036, 0.030, -0.26), 0.9], "grip": [Vector3(0, -0.044, -0.24), 0.0], "magnifier": [Vector3(0, 0.0, 0.064), 0.86]},
}
## How a longer magazine grows: [from this height downwards, sideways, down, along]
const LONG := {"pistol": [-0.045, 1.0, 1.42, 1.0], "rifle": [-0.062, 1.0, 1.42, 1.0], "smg": [-0.052, 1.0, 1.42, 1.0], "sniper": [-0.048, 1.0, 1.75, 1.0], "lmg": [-0.032, 1.22, 1.30, 1.16]}


static func price(gun: String, part: String, mods: Dictionary) -> int:
	return int(round(float(PARTS[part][3]) * (1.0 + float(Arsenal.LIST[gun].cost) / 3200.0) * float(mods.get("price", 1.0)) / 10.0)) * 10


static func alter(w: Dictionary, fitted: Dictionary) -> void:
	for slot: String in fitted:
		match str(fitted[slot]):
			"magnifier":
				w.ads_zoom = float(w.ads_zoom) * 1.65
				w.ads_time = float(w.ads_time) * 1.15
			"thermal": w.thermal = true
			"silencer":
				w.kick = float(w.kick) * 0.75
				w.flash = 0.06
				w.quiet = true
				w.falloff = [float(w.falloff[0]) * 1.25, float(w.falloff[1]) * 1.25, w.falloff[2]]
			"brake":
				w.kick = float(w.kick) * 0.56
				w.bloom = float(w.bloom) * 0.7
			"choke": w.cone = float(w.cone) * 0.66
			"extended": w.mag = int(round(w.mag * 1.5))
			"twin": w.reload = float(w.reload) * 0.67
			"laser":
				w.spread = float(w.spread) * 0.5
				w.cone = float(w.cone) * 0.9
				w.laser = true
			"grip":
				w.ads_time = float(w.ads_time) * 0.67
				w.kick = float(w.kick) * 0.8


# ---------------------------------------------------------------- paint

## name, kills with this gun, headshots with it, [pattern, fineness, shine, glow], four colours
const CAMOS := {
	"woodland": ["WOODLAND", 25, 0, [1, 4.6, 0, 0], ["2b3420", "5b6634", "6f5b3c", "15150f"]],
	"arctic": ["ARCTIC", 70, 0, [1, 5.2, 0, 0], ["dfe7ee", "95a5b4", "f2f6f8", "55626f"]],
	"hazard": ["HAZARD", 0, 25, [4, 15.0, 0, 0], ["e2a400", "15130e", "000000", "000000"]],
	"desert": ["DESERT GRID", 140, 0, [2, 4.2, 0, 0], ["b59a68", "7d6540", "d8c596", "4c3d28"]],
	"tiger": ["TIGER", 230, 0, [3, 4.4, 0, 0], ["c25a1c", "141110", "da8634", "1a1412"]],
	"blood": ["BLOODBATH", 0, 70, [1, 6.0, 0, 0], ["2a0203", "8c0a08", "b81a10", "4b4b50"]],
	"carbon": ["CARBON", 380, 0, [5, 26.0, 0, 0], ["15171a", "5c626b", "000000", "000000"]],
	"hive": ["THE HIVE", 0, 140, [6, 6.5, 0, 1.5], ["1a0a26", "08030d", "b83cff", "ff5cd0"]],
	"molten": ["MOLTEN", 650, 0, [7, 4.4, 0, 1.6], ["1c1210", "2e1f1a", "ff3a08", "ffb42a"]],
	"gold": ["GOLD", 1000, 200, [8, 5.0, 1, 1.0], ["ffd673", "f0ab2e", "000000", "000000"]],
	"galaxy": ["GALAXY", 1600, 320, [9, 4.0, 1, 1.7], ["0a0a2a", "3a18a8", "e0389a", "58d8ff"]],
}


## [kills, headshots] this gun needs for a camo. A few guns cannot aim for the head.
static func wants(gun: String, camo: String) -> Array:
	var c: Array = CAMOS[camo]
	if gun in ["launcher", "arc"]:
		return [int(c[1]) + int(c[2]) * 3, 0]
	if gun == "sniper":
		return [int(ceil(int(c[1]) * 0.6)), int(c[2])]
	return [int(c[1]), int(c[2])]


static func has_camo(p: Progress, gun: String, camo: String) -> bool:
	var q := wants(gun, camo)
	return int(p.counts.get("k_" + gun, 0)) >= int(q[0]) and int(p.counts.get("h_" + gun, 0)) >= int(q[1])


static func coat(m: ShaderMaterial, camo: String) -> void:
	if not CAMOS.has(camo):
		m.set_shader_parameter("camo", Vector4.ZERO)
		return
	var c: Array = CAMOS[camo]
	m.set_shader_parameter("camo", Vector4(c[3][0], c[3][1], c[3][2], c[3][3]))
	m.set_shader_parameter("camo_tex", load("res://assets/guns/camo.png"))
	for i in 4:
		var q := Color.html(c[4][i]).srgb_to_linear()
		m.set_shader_parameter("camo_" + "abcd"[i], Vector3(q.r, q.g, q.b))


# ---------------------------------------------------------------- putting it together

static var _pack: Node3D


static func _part(model: String) -> MeshInstance3D:
	if _pack == null:
		_pack = load("res://assets/guns/parts.glb").instantiate()
	var src := _pack.find_child(model, true, false) as MeshInstance3D
	var n := MeshInstance3D.new()
	n.mesh = src.mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 4.0
	n.set_meta("part", model)
	return n


## Fits `fitted` (slot -> part) to a gun that has just been loaded.
## groups: its moving pieces by name, rest: where they are at rest (a longer magazine changes that), marks: places on it.
static func fit(gun: Node3D, id: String, fitted: Dictionary, groups: Dictionary, rest: Dictionary, marks: Dictionary, mat: Material) -> void:
	for c in gun.find_children("*", "MeshInstance3D", true, false):
		if c.has_meta("part"):
			c.get_parent().remove_child(c)
			c.queue_free()
	if not marks.has("MuzzleBare"):
		marks["MuzzleBare"] = marks.get("Muzzle", Vector3(0, 0, -0.5))
	marks["Muzzle"] = marks["MuzzleBare"]
	if groups.has("mag"):
		rest["mag"] = Transform3D.IDENTITY
		groups.mag.transform = rest.mag
	for slot: String in fitted:
		var part := str(fitted[slot])
		if part == "" or not FITS[id].has(part):
			continue
		var at: Dictionary = PLACE[id]
		match part:
			"extended":
				var l: Array = LONG[id]
				var o := Vector3(0, l[0], (marks.get("Mag", Vector3.ZERO) as Vector3).z)
				if id == "lmg":
					o.x = -0.036
				var b := Basis.from_scale(Vector3(l[1], l[2], l[3]))
				rest["mag"] = Transform3D(b, o - b * o)
				groups.mag.transform = rest.mag
			"twin":
				var second := MeshInstance3D.new()
				var src: MeshInstance3D = groups.mag
				second.mesh = src.mesh
				second.material_override = src.material_override
				second.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				second.extra_cull_margin = 4.0
				second.set_meta("part", part)
				var box := src.mesh.get_aabb()
				var mid := box.get_center() + Vector3(0, -box.size.y * 0.06, 0)
				var turn := Basis(Vector3(0, 0, 1), PI)
				second.transform = Transform3D(turn, mid - turn * mid + Vector3(-(box.size.x + 0.0015), -0.020, 0.002))
				src.add_child(second)
			"silencer", "brake", "choke":
				var n := _part(PARTS[part][4])
				n.material_override = mat
				var k := float(at[part])
				n.scale = Vector3.ONE * k
				n.position = marks.MuzzleBare
				gun.add_child(n)
				if part == "silencer":
					marks["Muzzle"] = (marks.MuzzleBare as Vector3) + Vector3(0, 0, -0.158 * k)
			_:
				var p: Array = at[part]
				if float(p[1]) == 0.0:
					continue                       # this one has a grip as it is: it only gets better
				var n := _part(PARTS[part][4])
				n.material_override = mat
				n.scale = Vector3.ONE * float(p[1])
				n.position = p[0]
				if PARTS[part][0] == "optic":
					n.position += marks.get("Sight", Vector3.ZERO)
				gun.add_child(n)
	# what a slide carries moves with it: only the pistol's muzzle does, and its barrel stays put


# ---------------------------------------------------------------- special guns

const RARITY := [
	{"name": "STANDARD", "color": Color(0.72, 0.76, 0.86), "damage": 1.0, "perks": 0, "worth": 0},
	{"name": "TUNED", "color": Color(0.42, 1.0, 0.48), "damage": 1.10, "perks": 1, "worth": 60},
	{"name": "RARE", "color": Color(0.32, 0.66, 1.0), "damage": 1.22, "perks": 2, "worth": 150},
	{"name": "EPIC", "color": Color(0.78, 0.42, 1.0), "damage": 1.36, "perks": 2, "worth": 380},
	{"name": "LEGENDARY", "color": Color(1.0, 0.60, 0.14), "damage": 1.55, "perks": 3, "worth": 900},
]

## name, what it does, icon, guns it makes no sense on
const PERKS := {
	"rapid": ["RAPID", "Fires 18% faster", "arrows", []],
	"bigmag": ["DEEP MAGAZINE", "40% more rounds", "bullet", []],
	"quick": ["QUICK HANDS", "Reloads 30% faster", "reload", []],
	"steady": ["STEADY", "Half the recoil", "tick", ["arc"]],
	"headhunter": ["HEADHUNTER", "40% more damage to the head", "skull", ["launcher", "arc"]],
	"piercer": ["PIERCER", "Goes through two more bodies", "bolt", ["launcher", "arc"]],
	"giant": ["GIANT SLAYER", "45% more damage to big ones and bosses", "crown", []],
	"vampire": ["VAMPIRE", "Every kill gives back health", "heart", []],
	"ricochet": ["RICOCHET", "Bullets jump on to the next body", "swap", ["launcher", "arc", "shotgun"]],
	"explosive": ["EXPLOSIVE", "Some rounds blow up", "bomb", ["launcher", "arc"]],
	"frost": ["FROSTBITE", "Some hits freeze solid", "freeze", ["launcher"]],
	"splinter": ["SPLINTERS", "The dead burst into bone splinters", "strike", []],
	"thrifty": ["THRIFTY", "One round in four costs nothing", "scrap", []],
}

## Only on legendary guns, one each.
const POWERS := {
	"thunder": ["THUNDER", "Every kill sends lightning into three more", "bolt", Color(0.55, 0.85, 1.0)],
	"inferno": ["INFERNO", "The dead burst into flames and light the others", "flame", Color(1.0, 0.45, 0.10)],
	"hole": ["BLACK HOLE", "Every tenth kill tears a hole that swallows the crowd", "eye", Color(0.70, 0.35, 1.0)],
	"midas": ["MIDAS", "Kills turn to gold and pay three times as much", "crown", Color(1.0, 0.76, 0.22)],
}

const NAMES := {"pistol": "LITTLE SISTER", "rifle": "MORNING STAR", "smg": "HORNET", "shotgun": "DOORBELL", "sniper": "LONG GOODNIGHT", "lmg": "LULLABY", "launcher": "HOUSEWARMING", "arc": "STORM IN A JAR"}


static func title(item: Dictionary) -> String:
	var r := int(item.get("r", 0))
	var n: String = Arsenal.LIST[item.id].name
	if r >= 4:
		return NAMES[item.id]
	return "%s %s" % [RARITY[r].name, n] if r > 0 else n


static func color(item: Dictionary) -> Color:
	return RARITY[int(item.get("r", 0))].color


## luck 0: elites on the first night. 1 and more: late, with a good workshop.
static func roll(luck: float, least: int, level: int, own: Array, sure := "") -> Dictionary:
	var r := least
	var odds := [0.0, 0.40 + luck * 0.25, 0.30 + luck * 0.22, 0.16 + luck * 0.18]      # the chance to go one better
	while r < 4 and randf() < (1.0 if r == 0 else float(odds[r])):
		r += 1
	var id := sure
	if id == "":
		var bag := []
		for g: String in Arsenal.ORDER:
			if own.has(g):
				bag.append_array([g, g, g] if g != "pistol" else [g])
			elif int(Arsenal.LIST[g].level) <= level + 2:
				bag.append_array([g, g])
		id = bag[randi() % bag.size()]
	var can: Array = PERKS.keys().filter(func(k): return not PERKS[k][3].has(id))
	can.shuffle()
	var item := {"id": id, "r": r, "p": can.slice(0, int(RARITY[r].perks)), "u": randi() % 1000000000 + 1}
	if r == 4:
		item["s"] = POWERS.keys()[randi() % POWERS.size()]
	return item


static func enchant(w: Dictionary, item: Dictionary) -> void:
	if item.is_empty():
		return
	w.damage = float(w.damage) * float(RARITY[int(item.r)].damage)
	w.perks = item.p
	w.power = str(item.get("s", ""))
	for p: String in item.p:
		match p:
			"rapid": w.interval = float(w.interval) / 1.18
			"bigmag": w.mag = int(ceil(w.mag * 1.4))
			"quick": w.reload = float(w.reload) * 0.70
			"steady":
				w.kick = float(w.kick) * 0.5
				w.bloom = float(w.bloom) * 0.6
			"headhunter": w.heads = 1.4
			"piercer": w.pierce = int(w.pierce) + 2
			"giant": w.giant = 1.45


## One number for "is this better": what the gun does in a minute of shooting, roughly.
static func score(item: Dictionary) -> float:
	return float(RARITY[int(item.get("r", 0))].damage) * (1.0 + 0.12 * (item.get("p", []) as Array).size()) + (0.4 if item.get("s", "") != "" else 0.0)
