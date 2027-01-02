class_name Medals
extends Node
## Medals for good shooting: struck metal over the crosshair, a ring of steel, and some XP on top.

const CELL := 160.0
const COLS := 8
## In the order of the sheet (Tools/build_medals.py).  id: name, XP, how you get it, how strong it sounds
const LIST := {
	"double": ["DOUBLE KILL", 10, "Two kills in quick succession", 0],
	"triple": ["TRIPLE KILL", 20, "Three in quick succession", 1],
	"quad": ["QUAD KILL", 35, "Four in quick succession", 2],
	"mega": ["MEGA KILL", 50, "Five in quick succession", 2],
	"massacre": ["MASSACRE", 80, "Seven in quick succession", 3],
	"slaughter": ["SLAUGHTER", 140, "Ten in quick succession", 3],
	"extinction": ["EXTINCTION", 260, "Fifteen in quick succession", 4],
	"collateral": ["TWO WITH ONE BULLET", 25, "Two kills with a single round", 1],
	"skewer": ["SHISH KEBAB", 60, "Three or more with a single round", 2],
	"heads": ["HEADHUNTER", 40, "Five headshot kills in a row", 2],
	"long": ["LONG SHOT", 20, "A kill from more than 50 metres", 1],
	"close": ["POINT BLANK", 10, "A shotgun kill from arm's length", 0],
	"knife": ["COLD STEEL", 15, "A kill with the blade", 1],
	"air": ["DEATH FROM ABOVE", 15, "A kill while you are in the air", 1],
	"blast": ["BIG BANG", 25, "Three with one explosion", 1],
	"demolition": ["DEMOLITION", 60, "Six with one explosion", 3],
	"road": ["ROADKILL", 20, "Three under the wheels", 1],
	"fetch": ["GOOD BOY", 10, "Every fifth one Rusty brings down", 0],
	"last": ["LAST ROUND", 15, "A kill with the last round in the magazine", 0],
	"hush": ["HUSH", 40, "Silence a screamer in the middle of her scream", 2],
	"worm": ["EARLY BIRD", 30, "Kill a burrower as soon as it comes up", 2],
	"brink": ["ON THE EDGE", 20, "A kill with hardly any life left", 3],
	"ice": ["ICE BREAKER", 25, "Shatter three frozen ones", 1],
	"barbecue": ["BARBECUE", 25, "Three burnt to death", 1],
	"elite": ["BIG GAME", 50, "Bring down a marked one", 2],
	"boss": ["GIANT SLAYER", 200, "Bring down a boss", 4],
	"bag": ["REPO MAN", 30, "Take a looter's bag", 1],
	"first": ["FIRST BLOOD", 10, "The first kill of a wave", 0],
	"clean": ["UNTOUCHABLE", 150, "Finish a wave without a scratch", 2],
	"home": ["NO ONE LEFT BEHIND", 100, "Bring every survivor home", 2],
	"wall": ["HOLD THE LINE", 120, "Beat a siege with the generator hardly touched", 2],
	"bounty": ["JOB DONE", 25, "Finish a side job", 1],
	"drop": ["SPECIAL DELIVERY", 60, "???", 4],
	"stomp": ["FLATTENED", 40, "???", 3],
}
const CHAIN := {2: "double", 3: "triple", 4: "quad", 5: "mega", 7: "massacre", 10: "slaughter", 15: "extinction"}
const WINDOW := 2.2
const REST := {"long": 5.0, "close": 6.0, "knife": 4.0, "air": 5.0, "last": 5.0, "brink": 8.0, "road": 2.0, "stomp": 1.5}     # so that they stay special

var game: Node
var sheet: Texture2D
var row: Array[Dictionary] = []    # on screen now
var chain := 0
var left := 0.0                    # time for the next one of the chain
var scratched := false             # this wave
var bloodless := true              # nobody killed yet in this wave
var _heads := 0
var _rest := {}
var _shot := -1                    # the round that is being counted, and how many it has killed
var _shot_n := 0
var _shot_gun := ""
var _blast_n := 0
var _blast_left := 0.0
var _runs := {"truck": [0, 0.0], "burn": [0, 0.0], "ice": [0, 0.0]}
var _dogs := 0
var _t := 0.0


func setup(g: Node) -> void:
	game = g
	sheet = load("res://assets/ui/medals.png")


func start_wave() -> void:
	scratched = false
	bloodless = true
	clear()


func clear() -> void:
	row.clear()
	chain = 0
	left = 0.0
	_heads = 0
	_shot = -1
	_shot_n = 0
	_blast_n = 0


## Somebody died, and it was your doing.
func kill(f: Horde.Foe, cause: String, head: bool) -> void:
	if cause == "dog":
		_dogs += 1
		if _dogs % 5 == 0:
			award("fetch")
		return
	if not cause in ["gun", "blast", "burn", "arc", "knife", "truck", "s9"]:
		return
	var p: Player = game.player
	if bloodless:
		bloodless = false
		award("first")
	chain = chain + 1 if left > 0.0 else 1
	left = WINDOW
	if CHAIN.has(chain):
		award(CHAIN[chain], true)
	if cause == "gun":
		_heads = _heads + 1 if head else 0
		if _heads > 0 and _heads % 5 == 0:
			award("heads")
		if p.shots != _shot:
			_count_shot()
			_shot = p.shots
			_shot_n = 0
			_shot_gun = p.weapon
		_shot_n += 1
		var far := f.pos.distance_to(p.global_position)
		if p.ride == null:
			if far > 50.0:
				award("long")
			elif far < 3.4 and p.weapon == "shotgun":
				award("close")
			if p.ammo == 0 and p.weapon != "arc":
				award("last")
			if not p.is_on_floor() and p.velocity.y < 3.0:
				award("air")
	elif cause == "knife":
		award("knife")
	elif cause == "blast":
		_blast_n += 1
		_blast_left = 0.12
	if f.ice > 0.0:
		_several("ice", 3, 2.5, "ice")
	if cause == "truck":
		_several("truck", 3, 2.5, "road")
	elif cause == "burn":
		_several("burn", 3, 3.0, "barbecue")
	if p.ride == null and p.health < p.max_health * 0.16:
		award("brink")
	if f.name == "screamer" and f.was == Horde.SCREAM:
		award("hush")
	elif f.name == "burrower" and f.above < 2.6:
		award("worm")
	if Horde.BOSSES.has(f.who()):
		award("boss")
	elif f.elite != "":
		award("elite")
	elif f.loot:
		award("bag")


func _several(key: String, n: int, window: float, id: String) -> void:
	var q: Array = _runs[key]
	q[0] = int(q[0]) + 1 if float(q[1]) > 0.0 else 1
	q[1] = window
	if q[0] == n:
		q[0] = 0
		award(id)


func _count_shot() -> void:
	# A shell full of pellets has it easier
	var two := 3 if _shot_gun == "shotgun" else 2
	if _shot_n > two:
		award("skewer")
	elif _shot_n == two:
		award("collateral")
	_shot_n = 0


func award(id: String, of_chain := false) -> void:
	if float(_rest.get(id, 0.0)) > 0.0:
		return
	_rest[id] = float(REST.get(id, 0.5))
	var m: Array = LIST[id]
	if id in ["massacre", "slaughter", "extinction", "demolition", "boss", "elite"] and float(_rest.get("slow", 0.0)) <= 0.0:
		_rest["slow"] = 9.0
		game.slow_down(0.28, 0.42)       # let them see that
	game.progress.count("m_" + id)
	game.progress.count("medals")
	game.run.medals = int(game.run.get("medals", 0)) + 1
	game.give_xp(int(m[1]))
	game.sfx.play("medal_%d" % int(m[3]), 0.0, 0.0, 1.0 + (0.05 * minf(chain, 7.0) if of_chain else 0.0))
	if of_chain:
		for q in row:
			if q.chain and q.t < 2.0:          # the same medal grows into the next one
				q.id = id
				q.t = 0.0
				q.up = true
				return
	if row.size() >= 5:
		row.pop_front()
	row.append({"id": id, "t": 0.0, "chain": of_chain, "x": 0.0, "new": true, "up": false})


func tick(dt: float) -> void:
	_t += dt
	left = maxf(0.0, left - dt)
	if left == 0.0:
		chain = 0
	for k: String in _rest:
		_rest[k] = float(_rest[k]) - dt
	for k: String in _runs:
		_runs[k][1] = maxf(0.0, float(_runs[k][1]) - dt)
	if _shot_n > 0 and game.player.shots != _shot or _shot_n > 0 and game.player.cooldown < 0.0:
		_count_shot()
	if _blast_left > 0.0:
		_blast_left -= dt
		if _blast_left <= 0.0:
			if _blast_n >= 6:
				award("demolition")
			elif _blast_n >= 3:
				award("blast")
			_blast_n = 0


## Drawn by the HUD, every frame.
func draw(c: Control, at: Vector2, dt: float) -> void:
	for i in range(row.size() - 1, -1, -1):
		row[i].t += dt
		if row[i].t > 2.7:
			row.remove_at(i)
	if row.is_empty():
		return
	var gap := 92.0
	var newest: Dictionary = row[0]
	for i in row.size():
		var q: Dictionary = row[i]
		var goal := (i - (row.size() - 1) * 0.5) * gap
		q.x = goal if q.new else lerpf(q.x, goal, minf(1.0, dt * 14.0))
		q.new = false
		if q.t <= newest.t:
			newest = q
	for q in row:
		var a := smoothstep(0.0, 0.08, q.t) * (1.0 - smoothstep(2.3, 2.7, q.t))
		medal(c, q.id, at + Vector2(q.x, 0), 46.0 * _pop(q.t), a, 1.0 - smoothstep(0.04, 0.34, q.t))
		if q.t < 0.42:
			var k: float = q.t / 0.42
			UI.ring(c, at + Vector2(q.x, 0), 40.0 + 46.0 * k, 5.0 * (1.0 - k) + 1.0, Color(tone(q.id), (1.0 - k) * 0.8))
	var m: Array = LIST[newest.id]
	var b: float = smoothstep(0.02, 0.14, newest.t) * (1.0 - smoothstep(2.1, 2.5, newest.t))
	UI.write(c, at + Vector2(0, 76.0), m[0], 30, Color(tone(newest.id).lerp(Color.WHITE, 0.35), b), UI.head, HORIZONTAL_ALIGNMENT_CENTER)
	UI.write(c, at + Vector2(0, 99.0), "+%d XP" % int(m[1]), 21, Color(1, 1, 1, b * 0.85), UI.bold, HORIZONTAL_ALIGNMENT_CENTER)


func _pop(t: float) -> float:
	if t < 0.13:
		return lerpf(2.0, 0.90, ease(t / 0.13, 0.6))
	return 1.0 - 0.10 * cos((t - 0.13) * 22.0) * exp(-(t - 0.13) * 13.0)


static func tone(id: String) -> Color:
	return [Color(1.0, 0.62, 0.36), Color(0.78, 0.88, 1.0), Color(1.0, 0.78, 0.32), Color(1.0, 0.42, 0.34), Color(0.80, 0.58, 1.0)][int(LIST[id][3])]


## One medal, r from its middle to its rim. `shine`: how brightly it still flashes.
func medal(c: CanvasItem, id: String, at: Vector2, r: float, alpha := 1.0, shine := 0.0) -> void:
	var i := LIST.keys().find(id)
	var src := Rect2(i % COLS * CELL, int(i / float(COLS)) * CELL, CELL, CELL)
	var h := r * 1.31
	c.draw_texture_rect_region(sheet, Rect2(at.x - h + 2.0, at.y - h + 4.0, h * 2.0, h * 2.0), src, Color(0, 0, 0, 0.45 * alpha))
	c.draw_texture_rect_region(sheet, Rect2(at.x - h, at.y - h, h * 2.0, h * 2.0), src, Color(1.0 + shine * 2.2, 1.0 + shine * 2.2, 1.0 + shine * 2.2, alpha))
