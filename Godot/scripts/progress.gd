class_name Progress
extends RefCounted
## What survives death: level, skill points, gear, weapons and money. Saved with every purchase and every time
## you are back in the Yard, together with the run you are on.

const PATH := "user://horde_save.json"

## each: [name, branch, ranks, text with %s, value per rank]
const SKILLS := {
	"deadeye": ["DEADEYE", "ASSAULT", 5, "Headshots do %d%% more damage", 14],
	"rapid": ["RAPID HANDS", "ASSAULT", 5, "Reload and swap %d%% faster", 8],
	"crit": ["OPENING", "ASSAULT", 5, "%d%% of hits do double damage", 5],
	"blast": ["OVERPRESSURE", "ASSAULT", 4, "Explosions %d%% stronger and wider", 15],
	"blood": ["BLOODLUST", "ASSAULT", 4, "Each kill in a hurry adds fire rate, up to %d%%", 9],
	"chain": ["CHAIN REACTION", "ASSAULT", 3, "%d%% of headshot kills burst like a grenade", 14],
	"vital": ["VITALITY", "SURVIVOR", 6, "%d more health", 15],
	"skin": ["IRON SKIN", "SURVIVOR", 5, "%d%% less damage taken", 5],
	"fleet": ["FLEET FOOT", "SURVIVOR", 4, "Move %d%% faster", 4],
	"lungs": ["SECOND LUNG", "SURVIVOR", 4, "Sprint %d%% longer, heal sooner", 30],
	"leech": ["LEECH", "SURVIVOR", 4, "Heal %d for each kill you shoot", 1],
	"wind": ["SECOND WIND", "SURVIVOR", 2, "Get back up %d time(s) in a run", 1],
	"turret": ["FIELD TURRET", "ENGINEER", 5, "Set down a turret that lasts %d seconds", 9],
	"relay": ["HARDENED RELAY", "ENGINEER", 4, "Relay is %d%% tougher and mends itself", 22],
	"scav": ["SCAVENGER", "ENGINEER", 5, "%d%% more scrap and supplies", 14],
	"nades": ["GRENADIER", "ENGINEER", 4, "Carry %d more grenades, and they restock", 1],
	"ammo": ["DEEP POCKETS", "ENGINEER", 4, "Carry %d%% more ammo", 18],
	"streak": ["STREAK ARCHITECT", "ENGINEER", 4, "Kill streaks come %d%% sooner", 7],
}
const TURRET_BASE := 15

const GEAR := {
	"helmet": ["HELMET", "+%d health", 12],
	"vest": ["VEST", "%d%% less damage", 5],
	"gloves": ["GLOVES", "%d%% steadier aim, quicker hands", 6],
	"boots": ["BOOTS", "%d%% faster on your feet", 3],
	"pack": ["PACK", "%d%% more ammo and supplies", 10],
}
const GEAR_COST := [160, 380, 800, 1600, 3000]
const GEAR_MAX := 5

var xp := 0
var level := 1
var ap := 0
var scrap := 0
var cores := 0
var skills := {}
var gear := {}
var weapons := {"pistol": {"level": 1, "element": ""}, "rifle": {"level": 1, "element": ""}}
var loadout := ["rifle", ""]
var finds := {}                    # special guns you have picked up: weapon -> [{"id", "r" rarity, "p" perks, "s" power, "u" number}]
var best_wave := 0
var kills := 0
var runs := 0
var best_streak := 0
var bosses := 0
var seen_intro := false
var rescued := 0                   # people living in the Yard because of you
var base := {}                     # what stands in the Yard (Base.LIST): building -> level
var seen := {}                     # what the game has shown you before
var dog := {"level": 1, "xp": 0}   # what Rusty has learnt
var trophies: Array = []           # the ones you have earned (Trophies.LIST)
var counts := {}                   # how often you have done what, for the trophies
var kept_run := {}                 # the run as it was when you were last back in the Yard: wave, streak and so on (main.gd, keep_run)
var mods := {}


func _init() -> void:
	recalc()


static func need(l: int) -> int:
	return 150 + 70 * l + 9 * l * l


func add_xp(n: int) -> int:
	xp += n
	var ups := 0
	while xp >= need(level):
		xp -= need(level)
		level += 1
		ap += 2 if level % 5 == 0 else 1
		ups += 1
	return ups


func rank(id: String) -> int:
	return int(skills.get(id, 0))


func gear_rank(id: String) -> int:
	return int(gear.get(id, 0))


func count(what: String, n := 1) -> int:
	counts[what] = int(counts.get(what, 0)) + n
	return counts[what]


func base_rank(id: String) -> int:
	return int(base.get(id, 0))


## Everybody you save takes a job, one in every building in turn; a building has one for each of its levels.
func crew(id: String) -> int:
	var left := rescued
	var got := 0
	for round_ in 4:
		for b: String in Base.ORDER:
			if base_rank(b) > round_ and left > 0:
				left -= 1
				got += 1 if b == id else 0
	return got


func value(id: String, r := -1) -> int:
	var k := rank(id) if r < 0 else r
	var v := int(SKILLS[id][4]) * k
	return v + TURRET_BASE if id == "turret" and k > 0 else v


func can_learn(id: String) -> bool:
	return ap > 0 and rank(id) < int(SKILLS[id][2])


func learn(id: String) -> bool:
	if not can_learn(id):
		return false
	ap -= 1
	skills[id] = rank(id) + 1
	recalc()
	save()
	return true


## Everything you have learnt and are wearing, boiled down to multipliers.
func recalc() -> void:
	mods = {
		"health": (100.0 + value("vital") + 12.0 * gear_rank("helmet")) * (1.0 + 0.10 * base_rank("med") + 0.02 * crew("med")),
		"armour": (1.0 - 0.05 * rank("skin")) * (1.0 - 0.05 * gear_rank("vest")),
		"speed": 1.0 + 0.04 * rank("fleet") + 0.03 * gear_rank("boots"),
		"reload": 1.0 + 0.08 * rank("rapid") + 0.04 * gear_rank("gloves"),
		"steady": 1.0 - 0.06 * gear_rank("gloves"),
		"head": 2.2 * (1.0 + 0.14 * rank("deadeye")),
		"crit": 0.05 * rank("crit"),
		"blast": 1.0 + 0.15 * rank("blast"),
		"blood": 0.09 * rank("blood"),
		"chain": 0.14 * rank("chain"),
		"sprint": 1.0 + 0.3 * rank("lungs"),
		"heal_wait": 4.2 - 0.5 * rank("lungs") - (1.0 if base_rank("med") >= 2 else 0.0),
		"leech": float(rank("leech")),
		"revives": rank("wind") + (1 if base_rank("med") >= 3 else 0),
		"relay": 1.0 + 0.22 * rank("relay"),
		"scrap": (1.0 + 0.14 * rank("scav")) * (1.0 + 0.01 * mini(rescued, 25)),
		"nades": 2 + rank("nades"),
		"ammo": 1.0 + 0.18 * rank("ammo") + 0.10 * gear_rank("pack"),
		"streak": 1.0 - 0.07 * rank("streak"),
		"price": 1.0 - 0.08 * base_rank("shop") - 0.02 * crew("shop"),
	}


func save() -> void:
	var text := JSON.stringify({"v": 1, "stamp": Time.get_unix_time_from_system(), "xp": xp, "level": level, "ap": ap, "scrap": scrap, "cores": cores, "skills": skills, "gear": gear,
		"weapons": weapons, "finds": finds, "loadout": loadout, "best_wave": best_wave, "kills": kills, "runs": runs, "best_streak": best_streak, "bosses": bosses, "seen_intro": seen_intro, "rescued": rescued, "base": base, "seen": seen, "counts": counts, "trophies": trophies, "dog": dog, "run": kept_run})
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(text)
	Settings.keep("progress", text)


static func _read(text: String) -> Dictionary:
	var d: Variant = JSON.parse_string(text) if text != "" else null
	return d if d is Dictionary else {}


func load_saved() -> bool:
	var d := _read(FileAccess.get_file_as_string(PATH) if FileAccess.file_exists(PATH) else "")
	var copy := _read(Settings.kept("progress"))
	if float(copy.get("stamp", 0.0)) > float(d.get("stamp", 0.0)):
		d = copy
	if d.is_empty():
		return false
	xp = int(d.get("xp", 0))
	level = maxi(1, int(d.get("level", 1)))
	ap = int(d.get("ap", 0))
	scrap = int(d.get("scrap", 0))
	cores = int(d.get("cores", 0))
	for k: String in d.get("skills", {}):
		if SKILLS.has(k):
			skills[k] = clampi(int(d.skills[k]), 0, int(SKILLS[k][2]))
	for k: String in d.get("gear", {}):
		if GEAR.has(k):
			gear[k] = clampi(int(d.gear[k]), 0, GEAR_MAX)
	for k: String in d.get("weapons", {}):
		if Arsenal.LIST.has(k):
			var q: Dictionary = d.weapons[k]
			var own: Array = (q.own if q.get("own") is Array else []).filter(func(p): return Gunsmith.FITS[k].has(str(p)))
			var fit := {}
			if q.get("fit") is Dictionary:
				for s: String in q.fit:
					if Gunsmith.SLOTS.has(s) and own.has(str(q.fit[s])):
						fit[s] = str(q.fit[s])
			weapons[k] = {"level": clampi(int(q.get("level", 1)), 1, Arsenal.MAX_LEVEL), "element": str(q.get("element", "")), "own": own, "fit": fit, "camo": str(q.get("camo", "")), "use": int(q.get("use", 0))}
	for k: String in (d.finds if d.get("finds") is Dictionary else {}):
		if Arsenal.LIST.has(k) and d.finds[k] is Array:
			finds[k] = []
			for q: Variant in d.finds[k]:
				if q is Dictionary and int(q.get("r", 0)) in [1, 2, 3, 4]:
					var i := {"id": k, "r": int(q.r), "p": (q.get("p", []) as Array).filter(func(p): return Gunsmith.PERKS.has(str(p))), "u": int(q.get("u", 1))}
					if Gunsmith.POWERS.has(str(q.get("s", ""))):
						i["s"] = str(q.s)
					finds[k].append(i)
	var l: Array = d.get("loadout", ["rifle", ""])
	for i in 2:
		loadout[i] = str(l[i]) if i < l.size() and weapons.has(str(l[i])) else ""
	if loadout[0] == "":
		loadout[0] = "rifle"
	best_wave = int(d.get("best_wave", 0))
	kills = int(d.get("kills", 0))
	runs = int(d.get("runs", 0))
	best_streak = int(d.get("best_streak", 0))
	bosses = int(d.get("bosses", 0))
	rescued = int(d.get("rescued", 0))
	seen_intro = bool(d.get("seen_intro", false))
	for k: String in (d.base if d.get("base") is Dictionary else {}):
		if Base.LIST.has(k):
			base[k] = clampi(int(d.base[k]), 0, int(Base.LIST[k].most))
	seen = d.seen if d.get("seen") is Dictionary else {}
	counts = d.counts if d.get("counts") is Dictionary else {}
	trophies = (d.trophies if d.get("trophies") is Array else []).filter(func(t): return Trophies.LIST.has(str(t)))
	if d.get("dog") is Dictionary:
		dog = {"level": clampi(int(d.dog.get("level", 1)), 1, Dog.MOST), "xp": int(d.dog.get("xp", 0))}
	# Saves made before runs were kept go on with the wave after the best one
	var r: Variant = d.get("run", {"wave": best_wave + 1} if best_wave > 0 else {})
	kept_run = r if r is Dictionary else {}
	if not kept_run.is_empty():
		kept_run.wave = clampi(int(kept_run.get("wave", 1)), 1, best_wave + 1)
	recalc()
	return true


# ---------------------------------------------------------------- guns

const ROOM := 4                    # how many special ones of a kind you keep

## The special gun of this kind that you are using, or nothing.
func item(id: String) -> Dictionary:
	var u := int(weapons.get(id, {}).get("use", 0))
	if u != 0:
		for i: Dictionary in finds.get(id, []):
			if int(i.u) == u:
				return i
	return {}


func fitted(id: String) -> Dictionary:
	return weapons.get(id, {}).get("fit", {})


func camo(id: String) -> String:
	return str(weapons.get(id, {}).get("camo", ""))


## A gun as it is now: level, parts, perks and skills together.
func build(id: String, up := 0) -> Dictionary:
	return Arsenal.tuned(id, mini(int(weapons.get(id, {}).get("level", 1)) + up, Arsenal.MAX_LEVEL), mods, item(id), fitted(id))


## Put a special gun away. Returns what had to go for it: {"new": first of its kind, "sold": the one that was melted down, "scrap"}
func keep_find(i: Dictionary) -> Dictionary:
	var out := {"new": not weapons.has(i.id), "scrap": 0}
	if out.new:
		weapons[i.id] = {"level": 1, "element": ""}
	if not finds.has(i.id):
		finds[i.id] = []
	var all: Array = finds[i.id]
	all.append(i)
	if all.size() > ROOM:
		var use := int(weapons[i.id].get("use", 0))
		var worst: Dictionary = {}
		for q: Dictionary in all:
			if int(q.u) != use and (worst.is_empty() or Gunsmith.score(q) < Gunsmith.score(worst)):
				worst = q
		out["sold"] = worst
		out.scrap = melt(worst)
	return out


## Scrap for a special gun you do not want.
func melt(i: Dictionary) -> int:
	var worth := int(float(Gunsmith.RARITY[int(i.r)].worth) * (1.0 + float(Arsenal.LIST[i.id].cost) / 5000.0))
	finds[i.id].erase(i)
	if int(weapons[i.id].get("use", 0)) == int(i.u):
		weapons[i.id].use = 0
	scrap += worth
	return worth


func use_find(i: Dictionary) -> void:
	weapons[i.id].use = int(i.get("u", 0))


## The waves you can start from: the first of every night you have seen, the one you are on, the furthest you got to.
func starts() -> Array[int]:
	var a: Array[int] = []
	for w in range(1, best_wave + 2, 5):
		a.append(w)
	for w: int in [int(kept_run.get("wave", 1)), best_wave + 1]:
		if w not in a:
			a.append(w)
	a.sort()
	return a


func wipe() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH)) if not OS.has_feature("web") else FileAccess.open(PATH, FileAccess.WRITE).store_string("")
	Settings.keep("progress", "")
