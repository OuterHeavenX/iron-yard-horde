class_name Jobs
extends RefCounted
## Side jobs: small bets on how you fight, one at a time, paid on the spot.

## id: [what to do, how many on wave 1, how many more per wave, from which wave, pay]
const LIST := {
	"head": ["%d headshots", 6, 0.8, 1, 1.0],
	"blast": ["%d kills with explosions", 6, 0.7, 2, 1.0],
	"knife": ["Knife %d of them", 3, 0.2, 1, 1.0],
	"far": ["%d kills from 35 m or more", 4, 0.3, 2, 1.0],
	"spree": ["%d kills in ten seconds", 7, 0.5, 2, 1.2],
	"calm": ["Go %d seconds without a scratch", 25, 0.8, 2, 1.1],
	"barrel": ["Set off %d fuel barrels", 3, 0.1, 2, 1.0],
	"car": ["Blow up %d cars", 2, 0.1, 3, 1.0],
	"air": ["%d kills while you are in the air", 3, 0.2, 4, 1.3],
	"alien": ["Kill %d aliens", 6, 0.6, 4, 1.0],
	"big": ["Kill %d brutes or bloaters", 3, 0.2, 6, 1.2],
	"pod": ["Open %d supply pods", 1, 0.05, 2, 1.0],
}

var game: Node
var id := ""
var need := 0
var have := 0.0
var text := ""
var pay := 0
var cores := 0
var wait := 8.0
var done := 0                    # finished in this wave
var shown := 0.0                 # how long the last result stays up
var result := ""
var _times: Array[float] = []
var _last := ""
var _clock := 0.0


func start_wave() -> void:
	id = ""
	done = 0
	wait = 9.0
	shown = 0.0
	_times.clear()


func stop() -> void:
	id = ""
	wait = 9999.0


func offer(which := "") -> void:
	var w: int = game.wave
	var can: Array = LIST.keys().filter(func(k): return w >= int(LIST[k][3]) and k != _last)
	if game.missions.id == "lockout":
		can.erase("calm")
	id = which if which != "" else can[randi() % can.size()]
	_last = id
	var j: Array = LIST[id]
	need = int(round(float(j[1]) + float(j[2]) * (w - 1)))
	have = 0.0
	text = str(j[0]) % need if need > 1 or id != "pod" else "Open a supply pod"
	if id == "pod":
		game.missions.next_event = "pod"              # one is on its way
	pay = int(round((45.0 + 21.0 * w) * float(j[4]) * float(game.progress.mods.scrap) / 5.0)) * 5
	cores = 1 if w >= 5 else 0
	_times.clear()
	game.sfx.play("tap")


## Something happened that might count.
func did(what: String, n := 1.0) -> void:
	if what == id and id != "":
		have += n
		_check()


func killed(f: Horde.Foe, cause: String, head: bool) -> void:
	if id == "":
		return
	var mine := cause in ["gun", "blast", "burn", "arc", "knife", "truck", "s9"]
	if not mine:
		return
	match id:
		"head":
			if head:
				did("head")
		"blast":
			if cause == "blast":
				did("blast")
		"knife":
			if cause == "knife":
				did("knife")
		"far":
			if cause == "gun" and f.pos.distance_to(game.player.global_position) > 35.0:
				did("far")
		"spree":
			_times.append(_clock)
			while not _times.is_empty() and _clock - _times[0] > 10.0:
				_times.pop_front()
			have = _times.size()
			_check()
		"air":
			if not game.player.is_on_floor():
				did("air")
		"alien":
			if f.kind.st.alien:
				did("alien")
		"big":
			if f.name in ["brute", "bloater"]:
				did("big")


func scratched() -> void:
	if id == "calm":
		have = 0.0


func tick(dt: float) -> void:
	_clock += dt
	shown = maxf(0.0, shown - dt)
	if id == "":
		wait -= dt
		if wait <= 0.0 and done < 3:
			offer()
		return
	match id:
		"calm":
			have += dt
			_check()
		"spree":
			while not _times.is_empty() and _clock - _times[0] > 10.0:
				_times.pop_front()
			have = _times.size()


func _check() -> void:
	if have < need:
		return
	done += 1
	game.progress.scrap += pay
	game.run.scrap += pay
	game.run.jobs = int(game.run.get("jobs", 0)) + 1
	if cores > 0:
		game.progress.cores += cores
		game.run.cores += cores
	result = "+%d SCRAP%s" % [pay, "   +%d CORE" % cores if cores else ""]
	shown = 4.0
	game.hud.points("+%d SCRAP" % pay, UI.GREEN)
	game.progress.count("jobs")
	game.medals.award("bounty")
	game.give_xp(20 + 8 * game.wave)
	id = ""
	wait = randf_range(12.0, 20.0)
