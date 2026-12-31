class_name Streaks
extends Node3D
## Kill streaks: the same rewards as Iron Yard, with the counts raised for hordes.
## Earned rewards wait at the top right until you tap them. Kills made by a reward don't count.

const REWARDS := {
	"uav": {"name": "UAV", "at": 10, "icon": "uav", "say": "Every enemy on your radar"},
	"freeze": {"name": "DEEP FREEZE", "at": 15, "icon": "freeze", "say": "They turn to ice  -  shoot them to pieces"},
	"strike": {"name": "AIRSTRIKE", "at": 22, "icon": "strike", "say": "Missiles on the biggest group"},
	"sentry": {"name": "SENTRY", "at": 32, "icon": "sentry", "say": "Automatic gun set down"},
	"drive": {"name": "OVERDRIVE", "at": 45, "icon": "drive", "say": "Faster  -  rapid fire  -  armour"},
	"heli": {"name": "HELICOPTER", "at": 60, "icon": "heli", "say": "Gunner overhead"},
	"jugger": {"name": "JUGGERNAUT", "at": 80, "icon": "jugger", "say": "Heavy armour and full health"},
	"s9": {"name": "IRONCLAD", "at": 95, "icon": "s9", "say": "Stand clear"},
	"gunship": {"name": "GUNSHIP", "at": 110, "icon": "gunship", "say": "Cannons circling above"},
	"nuke": {"name": "TACTICAL NUKE", "at": 150, "icon": "nuke", "say": "Everything out there dies"},
}
const ORDER := ["uav", "freeze", "strike", "sentry", "drive", "heli", "jugger", "s9", "gunship", "nuke"]

var game: Node
var count := 0
var best := 0
var ready_list: Array[String] = []
var uav_left := 0.0
var units: Array[Support] = []


func reset() -> void:
	count = 0
	best = 0
	ready_list.clear()
	uav_left = 0.0
	for u in units:
		u.queue_free()
	units.clear()


func at(id: String) -> int:
	return maxi(3, int(round(REWARDS[id].at * float(game.progress.mods.streak))))


func on_kill() -> void:
	count += 1
	best = maxi(best, count)
	if count == at("heli"):
		game.sfx.soon("s9")
	var lap := at("nuke")
	var c := (count - 1) % lap + 1
	for id: String in ORDER:
		if at(id) == c:
			_earn(id)


func _earn(id: String) -> void:
	if ready_list.size() >= 4:
		ready_list.pop_front()
	ready_list.append(id)
	var r: Dictionary = REWARDS[id]
	game.sfx.play("streak", 0.0, 0.0)
	game.hud.banner(r.name, "%d kills  -  %s" % [count, "tap it at the top right" if game.touch else "press F"], UI.AMBER, 2.2)


## One that did not have to be earned
func gift(id: String, title: String, sub: String) -> void:
	if id in ready_list:
		return
	if ready_list.size() >= 4:
		ready_list.pop_front()
	ready_list.append(id)
	game.sfx.play("streak", 0.0, 0.0)
	game.hud.banner(title, sub, UI.CYAN, 4.0, true)


func next_reward() -> Dictionary:
	var lap := at("nuke")
	var base := int(floor(float(count) / lap)) * lap
	var c := count - base
	var from := 0
	for id: String in ORDER:
		var n := at(id)
		if n > c:
			return {"name": REWARDS[id].name, "at": base + n, "from": base + from}
		from = n
	return {}


func active() -> Array:
	var out := []
	if uav_left > 0.0:
		out.append({"name": "UAV", "left": uav_left})
	if game.horde.cold > 0.0:
		out.append({"name": "DEEP FREEZE", "left": game.horde.cold})
	if game.player.overdrive > 0.0:
		out.append({"name": "OVERDRIVE", "left": game.player.overdrive})
	if game.player.armour_left > 0.0:
		out.append({"name": "JUGGERNAUT", "left": game.player.armour_left})
	for u in units:
		out.append({"name": {"turret": "TURRET", "sentry": "SENTRY", "heli": "HELICOPTER", "gunship": "GUNSHIP"}[u.kind], "left": u.left})
	return out


func tick(dt: float) -> void:
	uav_left = maxf(0.0, uav_left - dt)
	for i in range(units.size() - 1, -1, -1):
		units[i].tick(dt)
		if units[i].left <= 0.0:
			units[i].queue_free()
			units.remove_at(i)


func use(i: int) -> void:
	if i < 0 or i >= ready_list.size() or not game.player.alive:
		return
	if game.player.in_yard or game.phase == game.Phase.YARD:
		game.hud.hint("Save it for outside the walls", 2.5)
		return
	var id := ready_list[i]
	if game.player.ride and id in ["drive", "jugger", "s9"] or id == "s9" and game.s9.busy():
		game.hud.hint("Not while you are in there" if game.player.ride else "One is already on its way", 2.5)
		return
	ready_list.remove_at(i)
	var r: Dictionary = REWARDS[id]
	game.hud.banner(r.name, r.say, UI.CYAN, 1.9, true)
	var p: Player = game.player
	match id:
		"uav":
			uav_left = 28.0
			game.sfx.play("uav", 0.0, 0.0)
		"freeze":
			game.horde.deep_freeze(p.global_position, 9.5)
			game.fx.freeze_ring(p.global_position)
			game.sfx.play("freeze", 0.0, 0.0)
			game.sfx.duck(1.0)
		"strike":
			_airstrike()
		"sentry":
			unit("sentry", 45.0)
		"drive":
			p.overdrive = 16.0
			game.sfx.play("overdrive", 0.0, 0.0)
		"heli":
			unit("heli", 38.0)
		"jugger":
			p.armour_left = 25.0
			p.health = p.max_health
			game.sfx.play("overdrive", 0.0, 0.0, 0.86)
		"s9":
			game.s9.call_down()
		"gunship":
			unit("gunship", 34.0)
		"nuke":
			_nuke()


func unit(kind: String, seconds: float) -> Support:
	var u := Support.new()
	add_child(u)
	u.setup(game, kind, seconds)
	units.append(u)
	return u


## The point with the most enemies around it.
func cluster(r := 8.0) -> Vector3:
	var h: Horde = game.horde
	var best_at := Vector3.INF
	var best_n := 0
	var tries := mini(26, h.foes.size())
	for i in tries:
		var f: Horde.Foe = h.foes[randi() % h.foes.size()]
		if not f.alive or f.pos.distance_squared_to(game.player.global_position) > 8100.0:
			continue
		var n := 0
		for g in h.foes:
			if g.alive and g.pos.distance_squared_to(f.pos) < r * r:
				n += 1 if g.kind.st.mass < 5.0 else 6
		if n > best_n:
			best_n = n
			best_at = f.pos
	return best_at


func _airstrike() -> void:
	var c := cluster(10.0)
	if c == Vector3.INF:
		c = game.player.global_position - game.player.global_basis.z * 22.0
	var line := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	game.sfx.play("incoming", 0.0, 0.0)
	for i in 7:
		var p := c + line * (i - 3) * 5.0 + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
		p.y = game.world.height(p.x, p.z)
		game.later(0.25 + i * 0.17, func(): game.missile(p, 6.5, 420.0 * game.horde.hp_scale, "streak"))


func _nuke() -> void:
	game.sfx.play("siren", 0.0, 0.0)
	game.later(1.6, func():
		game.hud.white = 1.25
		game.sfx.play("boom", 0.0, 0.0)
		game.sfx.duck(1.0)
		game.player.shake = 1.0
		var me: Vector3 = game.player.global_position
		var fw: Vector3 = -game.player.global_basis.z
		var at := Vector3(me.x + fw.x * 205.0, 0.0, me.z + fw.z * 205.0)
		game.fx.mushroom(at, me)
		game.later(1.3, func():
			game.fx.gust(at, game.player.global_position)
			game.player.shake = 0.8
			game.sfx.play("thunder", 4.0, 0.0))
		for f: Horde.Foe in game.horde.foes.duplicate():
			if not f.alive:
				continue
			var d: Vector3 = (f.pos - game.player.global_position).normalized()
			game.horde.hurt(f, f.max_hp * (0.5 if f == game.horde.boss else 2.0), "streak", false, d, 3.0))
