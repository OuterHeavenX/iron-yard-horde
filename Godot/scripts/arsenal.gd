class_name Arsenal
extends RefCounted
## Every weapon and what upgrading it does.
##
## damage      one bullet, pellet, grenade or arc tick at level 1
## pierce      enemies one bullet can pass through
## falloff     [full damage up to, weakest from, weakest share]
## hip, relief where the gun sits; relief is the distance from your eye to the sight when aiming
## left        which left-hand pose holds it, and where along the gun
## ads_zoom    how much aiming magnifies

const ORDER := ["pistol", "rifle", "smg", "shotgun", "sniper", "lmg", "launcher", "arc"]
const MAX_LEVEL := 10

const LIST := {
	"pistol": {"name": "SIDEARM", "about": "Never runs dry. Steady, quick to raise, always on your hip.", "damage": 27.0, "pellets": 1, "cone": 0.0, "falloff": [30.0, 60.0, 0.6], "interval": 0.17, "auto": false,
		"mag": 15, "reserve": -1, "reload": 1.15, "range": 90.0, "spread": 0.004, "bloom": 0.010, "pierce": 1, "kick": 0.020, "shake": 0.10, "ads_zoom": 1.18, "ads_time": 0.13, "scope": false, "sound": "pistol", "after": "",
		"left": "L_pistol", "left_at": Vector3.ZERO, "hip": Vector3(0.105, -0.140, -0.330), "relief": 0.36, "cost": 0, "level": 1, "flash": 0.8, "weight": 0.0},
	"rifle": {"name": "RIFLE", "about": "The all-rounder you know: accurate, fast, good at any range.", "damage": 25.0, "pellets": 1, "cone": 0.0, "falloff": [55.0, 110.0, 0.65], "interval": 0.105, "auto": true,
		"mag": 30, "reserve": 240, "reload": 1.6, "range": 160.0, "spread": 0.005, "bloom": 0.013, "pierce": 1, "kick": 0.0075, "shake": 0.11, "ads_zoom": 1.45, "ads_time": 0.16, "scope": false, "sound": "shot", "echo": "echo_r", "after": "",
		"left": "L_guard", "left_at": Vector3.ZERO, "hip": Vector3(0.118, -0.150, -0.250), "relief": 0.215, "cost": 0, "level": 1, "flash": 1.0, "weight": 0.04},
	"smg": {"name": "SMG", "about": "Suppressed and very fast. Best for running and gunning.", "damage": 17.5, "pellets": 1, "cone": 0.0, "falloff": [20.0, 50.0, 0.5], "interval": 0.066, "auto": true,
		"mag": 40, "reserve": 320, "reload": 1.35, "range": 100.0, "spread": 0.010, "bloom": 0.010, "pierce": 1, "kick": 0.0055, "shake": 0.08, "ads_zoom": 1.3, "ads_time": 0.13, "scope": false, "sound": "smg", "after": "",
		"left": "L_guard", "left_at": Vector3(0.0, -0.012, 0.155), "hip": Vector3(0.115, -0.150, -0.270), "relief": 0.230, "cost": 350, "level": 2, "flash": 0.35, "weight": 0.0},
	"shotgun": {"name": "SHOTGUN", "about": "Clears a doorway. Every pellet tears through two bodies.", "damage": 17.0, "pellets": 9, "cone": 0.052, "falloff": [9.0, 26.0, 0.25], "interval": 0.72, "auto": true,
		"mag": 8, "reserve": 64, "reload": 2.1, "range": 45.0, "spread": 0.006, "bloom": 0.004, "pierce": 2, "kick": 0.042, "shake": 0.42, "ads_zoom": 1.2, "ads_time": 0.16, "scope": false, "sound": "shotgun", "after": "pump",
		"left": "L_guard", "left_at": Vector3(0.0, -0.014, 0.0), "hip": Vector3(0.118, -0.142, -0.260), "relief": 0.300, "cost": 500, "level": 3, "flash": 1.5, "weight": 0.05},
	"sniper": {"name": "SNIPER", "about": "One bullet, up to six of them. Aim for the brutes.", "damage": 230.0, "pellets": 1, "cone": 0.0, "falloff": [250.0, 300.0, 1.0], "interval": 1.05, "auto": false,
		"mag": 6, "reserve": 48, "reload": 2.3, "range": 300.0, "spread": 0.040, "bloom": 0.010, "pierce": 6, "kick": 0.034, "shake": 0.40, "ads_zoom": 4.2, "ads_time": 0.22, "scope": true, "sound": "sniper", "after": "bolt",
		"left": "L_guard", "left_at": Vector3(0.0, -0.014, -0.010), "hip": Vector3(0.120, -0.158, -0.250), "relief": 0.20, "cost": 1300, "level": 6, "flash": 1.4, "weight": 0.08},
	"lmg": {"name": "MACHINE GUN", "about": "A hundred rounds before you have to think. Slows you down.", "damage": 29.0, "pellets": 1, "cone": 0.0, "falloff": [60.0, 120.0, 0.65], "interval": 0.088, "auto": true,
		"mag": 100, "reserve": 400, "reload": 3.9, "range": 160.0, "spread": 0.013, "bloom": 0.014, "pierce": 2, "kick": 0.0085, "shake": 0.16, "ads_zoom": 1.35, "ads_time": 0.27, "scope": false, "sound": "lmg", "echo": "echo_l", "after": "",
		"left": "L_guard", "left_at": Vector3(0.0, -0.026, 0.0), "hip": Vector3(0.130, -0.165, -0.260), "relief": 0.235, "cost": 2200, "level": 9, "flash": 1.2, "weight": 0.13},
	"launcher": {"name": "LAUNCHER", "about": "Six grenades that burst on contact. Made for hordes.", "damage": 260.0, "pellets": 1, "cone": 0.0, "falloff": [999.0, 999.0, 1.0], "interval": 0.62, "auto": false,
		"mag": 6, "reserve": 30, "reload": 3.2, "range": 200.0, "spread": 0.006, "bloom": 0.004, "pierce": 1, "kick": 0.036, "shake": 0.34, "ads_zoom": 1.25, "ads_time": 0.22, "scope": false, "sound": "launcher", "after": "", "blast": 5.2, "lob": 44.0,
		"left": "L_guard", "left_at": Vector3(0.0, -0.052, 0.0), "hip": Vector3(0.130, -0.160, -0.250), "relief": 0.245, "cost": 3400, "level": 12, "flash": 1.1, "weight": 0.1},
	"arc": {"name": "ARC CASTER", "about": "Torn out of the wreck. Lightning that leaps from body to body.", "damage": 21.0, "pellets": 1, "cone": 0.0, "falloff": [26.0, 34.0, 0.7], "interval": 0.095, "auto": true,
		"mag": 90, "reserve": 450, "reload": 2.2, "range": 34.0, "spread": 0.0, "bloom": 0.0, "pierce": 1, "kick": 0.002, "shake": 0.07, "ads_zoom": 1.2, "ads_time": 0.17, "scope": false, "sound": "arc", "after": "", "chain": 3,
		"left": "L_guard", "left_at": Vector3(0.0, -0.044, 0.062), "hip": Vector3(0.122, -0.155, -0.240), "relief": 0.215, "cost": 4800, "cores": 12, "level": 15, "flash": 0.9, "weight": 0.04},
}

const ELEMENTS := {
	"fire": {"name": "INCENDIARY", "about": "Sets enemies alight: 45% extra damage over three seconds.", "color": Color(1.0, 0.48, 0.12), "cores": 6},
	"cryo": {"name": "CRYO", "about": "Chills enemies to less than half speed.", "color": Color(0.35, 0.80, 1.0), "cores": 6},
	"shock": {"name": "SHOCK", "about": "One hit in four arcs into two more enemies.", "color": Color(0.80, 0.50, 1.0), "cores": 8},
}


static func upgrade_cost(id: String, level: int, mods := {}) -> int:
	var base := 90.0 + float(LIST[id].cost) * 0.12
	return int(round(base * pow(1.42, level - 1) * float(mods.get("price", 1.0)) / 10.0)) * 10


## Stats after upgrades and skills.
static func tuned(id: String, level: int, mods: Dictionary, item := {}, fitted := {}) -> Dictionary:
	var w: Dictionary = LIST[id].duplicate()
	var up := level - 1
	w.damage = float(w.damage) * (1.0 + 0.15 * up)
	w.reload = float(w.reload) * (1.0 - 0.018 * up) / float(mods.get("reload", 1.0))
	if w.mag > 0:
		w.mag = int(round(w.mag * (1.0 + 0.035 * up)))
	if w.reserve > 0:
		w.reserve = int(round(w.reserve * (1.0 + 0.05 * up) * float(mods.get("ammo", 1.0))))
	w.spread = float(w.spread) * (1.0 - 0.03 * up)
	if w.has("blast"):
		w.damage = float(w.damage) * float(mods.get("blast", 1.0))
		w.blast = float(w.blast) * (1.0 + 0.02 * up) * sqrt(float(mods.get("blast", 1.0)))
	Gunsmith.alter(w, fitted)
	Gunsmith.enchant(w, item)
	return w


static func damage_at(w: Dictionary, dist: float) -> float:
	var f: Array = w.falloff
	return w.damage * lerpf(1.0, f[2], clampf(inverse_lerp(f[0], f[1], dist), 0.0, 1.0))
