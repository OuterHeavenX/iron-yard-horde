class_name Hud
extends Control
## Everything drawn over the game: crosshair, numbers, objective, radar, ammo, kill streaks, warnings.
## The live layer redraws every frame; the rest about fifteen times a second.

var game: Node
var live := Control.new()
var slow := Control.new()
var edge := ColorRect.new()
var glass := ColorRect.new()
var _heat := 0.0                 # looking through the thermal eye
var _slow_wait := 0.0
var _marker := 0.0                 # hit marker, 1 -> 0
var _marker_head := false
var _kill := 0.0
var _numbers: Array[Dictionary] = []
var _hurts: Array[Dictionary] = []
var _points: Array[Dictionary] = []
var _banner := {}
var _queue: Array[Dictionary] = []
var _hint := ""
var _hint_left := 0.0
var _saved := 0.0
var _zones: Array[Dictionary] = []
var white := 0.0
var shield := 0.0
var _hp_shown := 1.0
var _relay_shown := 1.0
var _t := 0.0


func setup(g: Node) -> void:
	game = g
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: ColorRect in [glass, edge]:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % ("scope" if c == glass else "vignette"))
		c.material = m
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.hide()
		add_child(c)
	for c: Control in [slow, live]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	live.draw.connect(_draw_live)
	slow.draw.connect(_draw_slow)


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	var p: Player = game.player
	_marker = maxf(0.0, _marker - dt * 5.0)
	_kill = maxf(0.0, _kill - dt * 3.0)
	white = maxf(0.0, white - dt * 0.55)
	shield = maxf(0.0, shield - dt * 0.8)
	_hint_left = maxf(0.0, _hint_left - dt)
	_saved = maxf(0.0, _saved - dt)
	_hp_shown = lerpf(_hp_shown, p.health / p.max_health, minf(1.0, dt * 9.0))
	_relay_shown = lerpf(_relay_shown, game.relay_hp / game.relay_max, minf(1.0, dt * 6.0))
	for list: Array in [_numbers, _hurts, _points]:
		for i in range(list.size() - 1, -1, -1):
			list[i].t += dt
			if list[i].t > float(list[i].life):
				list.remove_at(i)
	if not _banner.is_empty():
		_banner.t += dt
		if _banner.t > float(_banner.life):
			_banner = {}
	if _banner.is_empty() and not _queue.is_empty():
		_banner = _queue.pop_front()
	var low := clampf(1.0 - (p.health / p.max_health) / 0.4, 0.0, 1.0) if p.alive else 0.6
	if game.siege:
		low = maxf(low, 0.10 + 0.08 * sin(_t * 3.0))
	var any: bool = p.hurt_flash > 0.01 or low > 0.01 or p.overdrive > 0.0 or shield > 0.01 or white > 0.01
	edge.visible = any
	if any:
		var m := edge.material as ShaderMaterial
		m.set_shader_parameter("hurt", p.hurt_flash)
		m.set_shader_parameter("low", low)
		m.set_shader_parameter("drive", minf(1.0, p.overdrive))
		m.set_shader_parameter("shield", shield)
		m.set_shader_parameter("white", minf(1.0, white))
	glass.visible = p.scoped()
	var heat := 1.0 if glass.visible and p.w.get("thermal", false) else 0.0
	if heat != _heat:
		_heat = heat
		RenderingServer.global_shader_parameter_set("thermal", heat)
		(glass.material as ShaderMaterial).set_shader_parameter("heat", heat)
	if glass.visible:
		(glass.material as ShaderMaterial).set_shader_parameter("aspect", size.x / maxf(1.0, size.y))
	live.queue_redraw()
	_slow_wait -= dt
	if _slow_wait <= 0.0:
		_slow_wait = 0.066
		slow.queue_redraw()


# ---------------------------------------------------------------- messages

func hit_marker(head: bool) -> void:
	_marker = 1.0
	_marker_head = head


func number(at: Vector3, dmg: float, head: bool, crit: bool) -> void:
	if not Settings.numbers:
		return
	# Several pellets in one body add up to one number
	for q in _numbers:
		if float(q.t) < 0.05 and (q.at as Vector3).distance_squared_to(at) < 0.8:
			q.dmg += dmg
			q.head = q.head or head
			q.crit = q.crit or crit
			return
	if _numbers.size() > 22:
		_numbers.pop_front()
	_numbers.append({"at": at, "dmg": dmg, "head": head, "crit": crit, "t": 0.0, "life": 0.75, "x": randf_range(-26, 26)})


func points(text: String, color := UI.AMBER) -> void:
	if _points.size() > 4:
		_points.pop_front()
	_points.append({"text": text, "color": color, "t": 0.0, "life": 1.3})


func kill_ping() -> void:
	_kill = 1.0


func hurt(from: Vector3) -> void:
	for h in _hurts:
		if (h.at as Vector3).distance_squared_to(from) < 4.0:
			h.t = 0.0
			return
	_hurts.append({"at": from, "t": 0.0, "life": 1.1})


func banner(title: String, sub := "", color := UI.AMBER, life := 2.6, now := false) -> void:
	var b := {"title": title, "sub": sub, "color": color, "life": life, "t": 0.0}
	if now:
		_banner = b
		_queue.clear()
	elif title.begins_with("LEVEL ") and str(_banner.get("title", "")).begins_with("LEVEL "):
		b.t = minf(_banner.t, 0.3)              # several levels at once: just count up
		_banner = b
	elif title.begins_with("LEVEL ") and not _queue.is_empty() and str(_queue[-1].title).begins_with("LEVEL "):
		_queue[-1] = b
	elif _queue.size() < 3:
		_queue.append(b)


func hint(text: String, seconds := 6.0) -> void:
	if Settings.hints:
		_hint = text
		_hint_left = seconds


const SAVED := 3.4

## The game has saved itself: say so for a moment, under the wave
func saved() -> void:
	_saved = SAVED


func clear() -> void:
	_saved = 0.0
	_banner = {}
	_queue.clear()
	_points.clear()
	_numbers.clear()
	_hurts.clear()
	_hint_left = 0.0
	white = 0.0
	shield = 0.0


## A finger went down at p: streak chips and Yard buttons live here. True if used.
func tap(p: Vector2) -> bool:
	for z in _zones:
		if (z.rect as Rect2).grow(6.0).has_point(p):
			game.hud_action(str(z.id))
			return true
	return false


# ---------------------------------------------------------------- every frame

func _draw_live() -> void:
	var c := live
	var mid := size * 0.5
	var p: Player = game.player
	var cam := p.camera
	if p.alive and not p.in_yard and not p.scoped() and (p.ride == null or p.ride == game.truck and game.truck.level >= 3):
		_crosshair(c, mid, p)
	if _marker > 0.0:
		var col := Color(1.0, 0.35, 0.25, _marker) if _marker_head else Color(1, 1, 1, _marker)
		var a := 9.0 + 5.0 * (1.0 - _marker)
		for s: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			c.draw_line(mid + s * a, mid + s * (a + 11.0), col, 3.0 if _marker_head else 2.4, true)
	if _kill > 0.0:
		c.draw_arc(mid, 26.0 + 16.0 * (1.0 - _kill), 0, TAU, 28, Color(1.0, 0.3, 0.2, _kill * 0.8), 2.5, true)
	# Damage numbers float up from the wound
	for q in _numbers:
		if cam.is_position_behind(q.at):
			continue
		var k: float = q.t / q.life
		var s := cam.unproject_position(q.at) + Vector2(float(q.x) * (0.4 + k), -26.0 - 46.0 * k)
		var col := Color.WHITE
		var fs := 24
		if q.crit:
			col = UI.AMBER
			fs = 34
		elif q.head:
			col = Color(1.0, 0.42, 0.32)
			fs = 30
		col.a = 1.0 - smoothstep(0.55, 1.0, k)
		UI.write(c, s, str(int(round(q.dmg))), int(fs * (1.0 + 0.35 * (1.0 - smoothstep(0.0, 0.12, k))) / 6.0) * 6, col, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
	# Which way the pain came from
	for h in _hurts:
		var to: Vector3 = (h.at as Vector3) - p.global_position
		var a: float = atan2(to.x, -to.z) + p.rotation.y - PI / 2
		var al: float = 1.0 - float(h.t) / float(h.life)
		c.draw_arc(mid, 132.0, a - 0.34, a + 0.34, 14, Color(1.0, 0.18, 0.12, al * 0.85), 9.0, true)
	_markers(c, cam, mid)
	if not _banner.is_empty():
		_draw_banner(c)
	var up := maxf(size.y * 0.225, _low + 54.0)
	if not _banner.is_empty() and not p.in_yard:           # at home the big words are lower down
		up = maxf(size.y * 0.29, _low + 74.0) + 104.0      # below the big words
	_medals_y = up if _medals_y == 0.0 else lerpf(_medals_y, up, 0.2)
	game.medals.draw(c, Vector2(mid.x, _medals_y), get_process_delta_time())


var _medals_y := 0.0


func _crosshair(c: Control, mid: Vector2, p: Player) -> void:
	var a := 1.0 - smoothstep(0.35, 0.8, p.ads)
	var col := Color(1, 1, 1, 0.9 * a)
	if not p.target.is_empty() and float(p.target.angle) < 0.012:
		col = Color(1.0, 0.36, 0.28, a)
	if a <= 0.02:
		return
	if p.reload_left > 0.0:
		var k := 1.0 - p.reload_left / p.reload_time
		c.draw_arc(mid, 20.0, 0, TAU, 32, Color(0, 0, 0, 0.4), 5.0, true)
		# A second tap of the same button in the blue part: see Player._quick
		if not p.quick_done:
			var z0 := -PI / 2 + TAU * (p.quick_at - Player.SWEET * 0.5)
			c.draw_arc(mid, 20.0, z0, z0 + TAU * Player.SWEET, 12, UI.CYAN, 7.0, true)
		c.draw_arc(mid, 20.0, -PI / 2, -PI / 2 + TAU * k, 32, UI.CYAN if p.rush else UI.AMBER, 4.0, true)
		return
	var gap := 5.0 + p.spread_now * size.y * 0.72 + float(p.w.cone) * size.y * 0.55
	if p.w.pellets > 1 or p.w.has("lob"):
		c.draw_arc(mid, gap + 6.0, 0, TAU, 40, Color(col, col.a * 0.8), 2.0, true)
	else:
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			c.draw_line(mid + d * gap, mid + d * (gap + 10.0), Color(0, 0, 0, 0.45 * a), 4.5)
			c.draw_line(mid + d * gap, mid + d * (gap + 10.0), col, 2.4)
	UI.dot(c, mid, 1.8, col)


## Signs in the world for the relay, the Yard and supplies, pinned to the screen edge when off to the side.
## With thumbs on the glass they wait high up at the sides, clear of the buttons, and show which way to turn.
func _markers(c: Control, cam: Camera3D, mid: Vector2) -> void:
	var thumbs: bool = game.touch != null and game.touch.visible
	var waiting := [0, 0]
	var used: Array[Vector2] = []
	var words := []                      # drawn after all the shapes
	for m: Dictionary in game.markers():
		var at: Vector3 = m.at
		var behind := cam.is_position_behind(at)
		var s := cam.unproject_position(at)
		if behind:
			s = mid - (s - mid)
			s.y = maxf(s.y, mid.y)
		var lim := Rect2(Vector2(110 + Settings.edges.x, 175), size - Vector2(220 + Settings.edges.x + Settings.edges.z, 325))
		var off := behind or not lim.has_point(s)
		if off and not m.get("edge", true):
			continue
		var col: Color = m.color
		if off:
			var d := (s - mid).normalized() if s.distance_to(mid) > 1.0 else Vector2.DOWN
			var k := minf(absf((lim.size.x * 0.5) / (d.x if absf(d.x) > 0.001 else 0.001)), absf((lim.size.y * 0.5) / (d.y if absf(d.y) > 0.001 else 0.001)))
			s = lim.get_center() + d * k
			if thumbs:
				var side := 1 if d.x >= 0.0 else 0
				d = Vector2.RIGHT if side == 1 else Vector2.LEFT
				# In one row on each side; on the right the kill streaks that are ready come first
				var n: int = waiting[side]
				s = game.touch.waiting_row(side) + d * (-68.0 * n - (88.0 * mini(4, game.streaks.ready_list.size()) if side == 1 else 0.0))
				waiting[side] += 1
			else:
				for tries in 5:              # several things over there: one under the other
					if used.any(func(o): return absf(o.x - s.x) < 60.0 and absf(o.y - s.y) < 62.0):
						s.y += 64.0 if s.y < mid.y + 120.0 else -64.0
				used.append(s)
			UI.arrow(c, s + d * 38.0, d, 16.0, 11.0, col)
		var dist: float = game.player.global_position.distance_to(at)
		var r: float = m.get("r", 17.0)
		UI.dot(c, s, r + 5.0, Color(0.02, 0.03, 0.06, 0.62))
		UI.ring(c, s, r + 5.0, 2.5, col)
		UI.icon(c, m.icon, s, r * 0.72, col)
		if float(m.get("bar", -1.0)) >= 0.0:
			UI.bar(c, Rect2(s.x - 34, s.y - r - 20, 68, 10), m.bar, col, Color(0, 0, 0, 0.7), 2.0)
		if dist > 5.0 and m.get("far", true):
			words.append([s + Vector2(0, r + 28.0), "%d m" % int(dist), col])
	for w: Array in words:
		UI.write(c, w[0], w[1], 21, w[2], UI.bold, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_banner(c: Control) -> void:
	var t: float = _banner.t
	var life: float = _banner.life
	var a := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(life - 0.4, life, t))
	var y := size.y * 0.52 if game.player.in_yard else maxf(size.y * 0.29, _low + 74.0)      # below the sign over the gate; under the bars at the top
	var col: Color = _banner.color
	var slide := (1.0 - smoothstep(0.0, 0.25, t)) * 60.0
	var fs := 58
	var w := UI.width(_banner.title, fs, UI.head)
	if w > size.x * 0.62:
		fs = int(fs * size.x * 0.62 / w)
	# A soft shade behind the words, fading out to the sides
	UI.shade(c, Rect2(size.x * 0.5 - 470.0, y - 56.0, 940.0, 118.0), Color(0.02, 0.02, 0.05, 0.68 * a))
	UI.block(c, Rect2(size.x * 0.5 - 340.0, y + 14.0, 680.0 * a, 2.0), Color(col, 0.65 * a))
	UI.write(c, Vector2(size.x * 0.5 + slide, y), _banner.title, fs, Color(col, a), UI.head, HORIZONTAL_ALIGNMENT_CENTER)
	if _banner.sub != "":
		UI.write(c, Vector2(size.x * 0.5 - slide * 0.6, y + 46.0), _banner.sub, 27, Color(1, 1, 1, a * 0.95), UI.bold, HORIZONTAL_ALIGNMENT_CENTER)


# ---------------------------------------------------------------- the calmer parts

func _draw_slow() -> void:
	var c := slow
	_zones.clear()
	var p: Player = game.player
	_objective(c)
	_saved_note(c)
	_radar(c, p)
	_purse(c)
	_job(c)
	_streaks(c)
	if not p.alive:
		return
	_vitals(c, p)
	var y := size.y * 0.5 + 34.0
	for i in range(_points.size() - 1, -1, -1):
		var q := _points[i]
		var k: float = q.t / q.life
		UI.write(c, Vector2(size.x * 0.5 + 104.0 + 14.0 * smoothstep(0.0, 0.15, k), y), q.text, 25, Color(q.color, 1.0 - smoothstep(0.65, 1.0, k)), UI.head)
		y -= 30.0
	if game.phase == game.Phase.YARD and not game.settling:
		_yard_buttons(c)
	_prompts(c)
	if _hint_left > 0.0:
		var a := minf(1.0, _hint_left)
		var room := size.x - 80.0
		var mid := size.x * 0.5
		if game.touch and game.touch.visible:
			var left: float = game.touch.free_span().x
			room = size.x - 362.0 - Settings.edges.z - left
			mid = left + room * 0.5
		var fs := mini(25, int(25.0 * (room - 44.0) / maxf(1.0, UI.width(_hint, 25))))
		var w := UI.width(_hint, fs) + 44.0
		mid = clampf(size.x * 0.5, mid - (room - w) * 0.5, mid + (room - w) * 0.5)
		var by := size.y * (0.715 if game.player.ride == null else 0.60)
		c.draw_style_box(UI.box(Color(0.03, 0.04, 0.07, 0.72 * a), Color(UI.CYAN, 0.5 * a), 2, 6), Rect2(mid - w * 0.5, by, w, 44.0))
		UI.write(c, Vector2(mid, by + 31.0), _hint, fs, Color(1, 1, 1, a), UI.bold, HORIZONTAL_ALIGNMENT_CENTER)


func _objective(c: Control) -> void:
	var x := size.x * 0.5
	var ph: int = game.phase
	var title := "WAVE %d" % game.wave
	var text := ""
	var col := UI.AMBER
	match ph:
		game.Phase.YARD:
			text = "NEXT:  " + str(Missions.LIST[game.missions.id].name) + ("" if game.missions.twist == "" else "  +  " + str(Missions.TWISTS[game.missions.twist][0]))
			col = Missions.LIST[game.missions.id].color
		game.Phase.MISSION:
			title = "WAVE %d   %s" % [game.wave, Missions.LIST[game.missions.id].name]
			text = game.missions.note
			col = Missions.LIST[game.missions.id].color
			if game.missions.id == "rescue" and game.missions._count(["down"]) > 0:
				col = UI.RED if int(_t * 3.0) % 2 == 0 else Color(1.0, 0.65, 0.55)
		game.Phase.DEPLOY:
			text = "REACH %s" % game.relay_name
			col = UI.CYAN
		game.Phase.DEFEND:
			text = "HOLD %s" % game.relay_name
			col = UI.CYAN
			if game.away:
				text = "GET BACK TO THE RELAY"
				col = UI.RED
		game.Phase.FALLBACK:
			text = "RUN FOR THE YARD" if game.missions.following() == 0 else "BRING THEM HOME"
			col = UI.RED if int(_t * 3.0) % 2 == 0 else Color(1.0, 0.65, 0.55)
	UI.shift(c, Vector2(0, Settings.edges.y))
	UI.write(c, Vector2(x, 38), title, 30, UI.TEXT, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
	UI.write(c, Vector2(x, 66), text, 24, col, UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
	var y := 78.0
	if ph == game.Phase.DEFEND:
		UI.bar(c, Rect2(x - 180, y, 360, 17), game.uplink, UI.CYAN)
		UI.write(c, Vector2(x, y + 15), "UPLINK %d%%" % int(game.uplink * 100.0), 17, Color.WHITE, UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
		y += 22.0
		var rc := UI.GREEN if _relay_shown > 0.5 else (UI.AMBER if _relay_shown > 0.25 else UI.RED)
		UI.bar(c, Rect2(x - 180, y, 360, 12), _relay_shown, rc)
		UI.write(c, Vector2(x - 190, y + 12), "RELAY", 17, rc, UI.bold, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 18.0
	elif ph == game.Phase.MISSION:
		var k: float = game.missions.share()
		if k >= 0.0:
			UI.bar(c, Rect2(x - 180, y, 360, 15), k, col)
			var n: int = game.missions.need
			if game.missions.id in ["purge", "hunt", "cells"]:
				for i in range(1, n):
					UI.block(c, Rect2(x - 181.5 + 360.0 * i / n, y, 3.0, 15.0), Color(0, 0, 0, 0.8))
			y += 20.0
		if game.missions.id in ["cells", "payload", "siege"]:
			var rc := UI.GREEN if _relay_shown > 0.5 else (UI.AMBER if _relay_shown > 0.25 else UI.RED)
			UI.bar(c, Rect2(x - 180, y, 360, 12), _relay_shown, rc)
			UI.write(c, Vector2(x - 190, y + 12), {"cells": "TOWER", "payload": "BOMB"}.get(game.missions.id, "GENERATOR"), 17, rc, UI.bold, HORIZONTAL_ALIGNMENT_RIGHT)
			y += 18.0
		if game.missions.id == "rescue":
			y += _people(c, x, y)
	elif ph == game.Phase.FALLBACK:
		if game.missions.id == "rescue" and not game.missions.friends.is_empty():
			y += _people(c, x, y)
		UI.bar(c, Rect2(x - 180, y, 360, 12), 1.0 - game.yard_distance() / maxf(1.0, game.run_length), UI.RED)
		y += 18.0
	var boss: Horde.Foe = game.horde.boss
	if boss == null and game.titan.here() and (game.titan.foe as Horde.Foe).hp < (game.titan.foe as Horde.Foe).max_hp:
		boss = game.titan.foe              # only once you have picked that fight
	if boss:
		y += 26.0
		var bi: Array = Horde.BOSSES[boss.who()]
		var bc: Color = bi[1]
		UI.write(c, Vector2(x, y), bi[0], 24, bc, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		UI.bar(c, Rect2(x - 215, y + 8, 430, 16), boss.hp / boss.max_hp, bc)
		UI.write(c, Vector2(x, y + 44), bi[2], 18, Color(1, 1, 1, 0.75), UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
	var rival: Horde.Foe = game.missions.rival() if boss == null else null
	if rival:
		var af: Array = Missions.AFFIX[rival.elite]
		y += 26.0
		UI.write(c, Vector2(x, y), rival.title, 22, af[1], UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		UI.bar(c, Rect2(x - 165, y + 7, 330, 13), rival.hp / rival.max_hp, af[1])
		UI.write(c, Vector2(x, y + 38), "%s.  %s" % [str(af[0]).capitalize(), af[2]], 17, Color(1, 1, 1, 0.75), UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
	_low = y + Settings.edges.y + (48.0 if boss or rival else 0.0)
	UI.shift(c)


## Everybody you are here for: waiting, with you, down, home or lost, and how they are doing
func _people(c: Control, x: float, y: float) -> float:
	var all: Array = game.missions.friends
	var step := 42.0
	var at := Vector2(x - step * (all.size() - 1) * 0.5, y + 20.0)
	for f: Missions.Friend in all:
		var col := Color(1, 1, 1, 0.45)
		var icon := "person"
		var bar := -1.0
		match f.state:
			"follow", "ride":
				bar = clampf(f.hp / game.missions._tough(), 0.0, 1.0)
				col = UI.GREEN if bar > 0.55 else (UI.AMBER if bar > 0.28 else UI.RED)
			"down":
				bar = clampf(f.bleed / Missions.BLEED, 0.0, 1.0)
				col = UI.RED if int(_t * 4.0) % 2 == 0 else Color(1.0, 0.75, 0.7)
				icon = "cross"
			"safe":
				col = UI.CYAN
				icon = "tick"
			"dead":
				col = Color(0.6, 0.35, 0.35, 0.7)
				icon = "skull"
		UI.dot(c, at, 16.5, Color(0.02, 0.03, 0.06, 0.66))
		UI.ring(c, at, 16.5, 2.5, Color(col, col.a * 0.9))
		UI.icon(c, icon, at, 11.5, col)
		if bar >= 0.0:
			UI.bar(c, Rect2(at.x - 15.0, at.y + 20.0, 30.0, 8.0), bar, col, Color(0, 0, 0, 0.75), 1.5)
		at.x += step
	return 52.0


func _saved_note(c: Control) -> void:
	if _saved <= 0.0:
		return
	var col := Color(UI.GREEN, minf(1.0, _saved * 1.5) * smoothstep(0.0, 0.25, SAVED - _saved))
	var at := Vector2(size.x * 0.5 + 13.0, _low + 27.0)
	UI.write(c, at, "GAME SAVED", 22, col, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
	var tick := at + Vector2(-UI.width("GAME SAVED", 22, UI.head) * 0.5 - 18.0, -8.0)
	for w: float in [7.0, 3.5]:
		c.draw_polyline([tick + Vector2(-8, 0), tick + Vector2(-2, 6), tick + Vector2(9, -7)], Color(0, 0, 0, col.a * 0.6) if w > 5.0 else col, w, true)


var _low := 0.0                    # how far down the bars at the top reach


const RADAR := 70.0


func _radar(c: Control, p: Player) -> void:
	var r := RADAR
	var at := Vector2(size.x - 138.0 - Settings.edges.z, 90.0 + Settings.edges.y)
	var uav: bool = game.streaks.uav_left > 0.0
	var reach := 80.0 if uav else 34.0
	UI.dot(c, at, r, Color(0.03, 0.05, 0.09, 0.62))
	UI.ring(c, at, r, 2.5, Color(UI.CYAN, 0.75 if uav else 0.35))
	UI.ring(c, at, r * 0.5, 1.5, Color(1, 1, 1, 0.10))
	if uav:
		c.draw_line(at, at + Vector2.from_angle(fmod(_t * 2.4, TAU)) * r, Color(UI.CYAN, 0.5), 2.0)
	var yaw := p.rotation.y
	var cs := cos(yaw)
	var sn := sin(yaw)
	var n := 0
	for f: Horde.Foe in game.horde.foes:
		if not f.alive:
			continue
		var dx := f.pos.x - p.global_position.x
		var dz := f.pos.z - p.global_position.z
		if dx * dx + dz * dz > reach * reach and f != game.horde.boss:
			continue
		var v := Vector2(dx * cs - dz * sn, dx * sn + dz * cs) / reach * r
		v = v.limit_length(r - 5.0)
		UI.dot(c, at + v, 6.5 if f.kind.st.mass > 5.0 else 3.4, UI.VIOLET if f.kind.st.alien else UI.RED)
		n += 1
		if n > 70:
			break
	for f: Missions.Friend in game.missions.friends:
		if f.state in ["follow", "down"]:
			var dx := f.foe.pos.x - p.global_position.x
			var dz := f.foe.pos.z - p.global_position.z
			UI.dot(c, at + (Vector2(dx * cs - dz * sn, dx * sn + dz * cs) / reach * r).limit_length(r - 5.0), 4.0, UI.GREEN if f.state == "follow" else Color.WHITE)
	# What the side job is after
	if game.jobs.id in ["barrel", "car"]:
		var spots := []
		if game.jobs.id == "barrel":
			spots = game.things.barrels.map(func(b): return b.at)
		else:
			spots = game.world.cars.around(p.global_position, reach).map(func(q): return q.at.origin)
		for q: Vector3 in spots:
			var dx := q.x - p.global_position.x
			var dz := q.z - p.global_position.z
			if dx * dx + dz * dz < reach * reach:
				var v := Vector2(dx * cs - dz * sn, dx * sn + dz * cs) / reach * (r - 4.0)
				UI.block(c, Rect2(at + v - Vector2(3.5, 3.5), Vector2(7, 7)), UI.AMBER)
	for m: Dictionary in game.markers():
		var dx: float = m.at.x - p.global_position.x
		var dz: float = m.at.z - p.global_position.z
		var v := (Vector2(dx * cs - dz * sn, dx * sn + dz * cs) / reach * r).limit_length(r - 2.0)
		UI.dot(c, at + v, 6.0, INK_)
		UI.dot(c, at + v, 4.5, m.color)
	UI.arrow(c, at + Vector2(0, -8), Vector2.UP, 12.0, 6.0, Color.WHITE)


const INK_ := Color(0, 0, 0, 0.7)


func _purse(c: Control) -> void:
	var pr: Progress = game.progress
	var x := 30.0 + Settings.edges.x
	var cores: bool = pr.cores > 0 or game.wave > 2
	UI.shift(c, Vector2(0, Settings.edges.y))
	UI.bar(c, Rect2(x, 52, 150, 9), float(pr.xp) / Progress.need(pr.level), UI.AMBER, Color(0, 0, 0, 0.55), 3.0)
	UI.icon(c, "scrap", Vector2(x + 11, 84), 11, UI.AMBER)
	if cores:
		UI.icon(c, "core", Vector2(x + 11, 113), 11, UI.VIOLET)
	UI.write(c, Vector2(x + 28, 92), UI.n(pr.scrap), 24, UI.TEXT, UI.bold)
	if cores:
		UI.write(c, Vector2(x + 28, 121), UI.n(pr.cores), 24, UI.TEXT, UI.bold)
	UI.write(c, Vector2(x, 44), "LV %d" % pr.level, 27, UI.TEXT, UI.head)
	if pr.ap > 0:
		UI.write(c, Vector2(x + UI.width("LV %d" % pr.level, 27, UI.head) + 14, 44), "%d AP" % pr.ap, 27, UI.GREEN, UI.head)
	UI.shift(c)


## The side job, under your level and what you own
func _job(c: Control) -> void:
	var j: Jobs = game.jobs
	if not game.missions.active and j.shown <= 0.0:
		return
	var at := Vector2(30 + Settings.edges.x, (152 if game.progress.cores > 0 or game.wave > 2 else 126) + Settings.edges.y)
	if j.shown > 0.0:
		var a := minf(1.0, j.shown)
		UI.write(c, at, "JOB DONE", 21, Color(UI.GREEN, a), UI.head)
		UI.write(c, at + Vector2(0, 25), j.result, 22, Color(UI.TEXT, a), UI.bold)
	elif j.id != "":
		UI.write(c, at, "SIDE JOB   +%d%s" % [j.pay, "  +1 CORE" if j.cores else ""], 19, UI.AMBER, UI.bold)
		UI.write(c, at + Vector2(0, 24), j.text, 23, UI.TEXT, UI.bold)
		UI.bar(c, Rect2(at.x, at.y + 33, 190, 9), j.have / maxf(1.0, j.need), UI.AMBER, Color(0, 0, 0, 0.55), 3.0)
		UI.write(c, at + Vector2(198, 43), "%d/%d" % [mini(int(j.have), j.need), j.need], 19, UI.DIM, UI.bold)


func _streaks(c: Control) -> void:
	var st: Streaks = game.streaks
	var right := size.x - Settings.edges.z - 138.0 - RADAR - 18.0
	if game.phase == game.Phase.YARD and st.ready_list.is_empty() and st.count == 0:
		return
	var nx := st.next_reward()
	var top := Settings.edges.y + (54.0 if game.touch else 14.0)
	var line := "STREAK %d" % st.count
	UI.write(c, Vector2(right, top + 40), line, 27, UI.AMBER if st.count > 0 else UI.DIM, UI.head, HORIZONTAL_ALIGNMENT_RIGHT)
	if not nx.is_empty():
		UI.write(c, Vector2(right, top + 66), "%s AT %d" % [nx.name, nx.at], 20, UI.DIM, UI.bold, HORIZONTAL_ALIGNMENT_RIGHT)
		UI.bar(c, Rect2(right - 170, top + 74, 170, 9), inverse_lerp(nx.from, nx.at, st.count), UI.AMBER, Color(0, 0, 0, 0.55), 3.0)
	var x := size.x - Settings.edges.z - 80.0
	var y := Settings.edges.y + 236.0
	for i in st.ready_list.size():
		var id: String = st.ready_list[i]
		var at := Vector2(x, y)
		var pulse := 0.65 + 0.35 * sin(_t * 5.0 + i)
		UI.dot(c, at, 40.0, Color(0.10, 0.07, 0.02, 0.78))
		UI.ring(c, at, 38.5, 3.5, Color(UI.AMBER, pulse))
		UI.icon(c, Streaks.REWARDS[id].icon, at, 21.0, UI.AMBER)
		if not game.touch:
			UI.write(c, at + Vector2(0, 60), game.key_name("streak%d" % mini(i, 3)), 20, UI.TEXT, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		_zones.append({"rect": Rect2(at - Vector2(42, 42), Vector2(84, 84)), "id": "streak%d" % i})
		x -= 88.0
		if i >= 3:
			break
	# What is working for you right now
	var ty := 44.0
	var on: Array = st.active()
	if game.player.rage > 0.0:
		on.append({"name": "TRIPLE DAMAGE", "left": game.player.rage, "color": UI.RED})
	if game.pickups.double > 0.0:
		on.append({"name": "DOUBLE PAY", "left": game.pickups.double, "color": UI.AMBER})
	for a: Dictionary in on:
		UI.write(c, Vector2(236 + Settings.edges.x, ty + Settings.edges.y), "%s  %d" % [a.name, ceili(a.left)], 21, a.get("color", UI.CYAN), UI.bold)
		ty += 25.0


func _vitals(c: Control, p: Player) -> void:
	if p.ride and p.ride == game.s9:
		return                          # it has screens of its own
	var x := size.x * 0.5
	if game.touch and game.touch.visible:
		var span: Vector2 = game.touch.free_span()
		x = clampf(x, span.x + 170.0, maxf(span.x + 170.0, span.y - 170.0))
	var y := size.y - 40.0 - Settings.edges.w * 0.7
	var k := _hp_shown
	var col := UI.GREEN if k > 0.55 else (UI.AMBER if k > 0.28 else UI.RED)
	UI.bar(c, Rect2(x - 165, y, 330, 20), k, col, Color(0, 0, 0, 0.6), 8.0)
	UI.write(c, Vector2(x, y + 17), str(int(ceil(p.health))), 20, Color.WHITE, UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
	if p.armour_left > 0.0:
		UI.bar(c, Rect2(x - 165, y - 9, 330, 6), p.armour_left / 25.0, Color(0.75, 0.85, 1.0), Color(0, 0, 0, 0.4), 2.0)
	if p.stamina < 0.99:
		UI.bar(c, Rect2(x - 110, y + 24, 220, 6), p.stamina, UI.RED if p.winded else Color(1, 1, 1, 0.8), Color(0, 0, 0, 0.45), 2.0)
	if p.revives > 0:
		UI.icon(c, "jugger", Vector2(x + 186, y + 9), 10, UI.CYAN)
	if p.ride:
		_ride(c, p, x, y)
		return
	if p.in_yard:
		return
	var ay := y - 18.0
	var mag := str(p.ammo)
	var res := int(p.reserve_of.get(p.weapon, -1))
	var rs := "∞" if res < 0 else str(res)
	var mc := UI.RED if p.ammo <= int(p.w.mag) * 0.2 else UI.TEXT
	var mw := UI.width(mag, 50, UI.head)
	UI.write(c, Vector2(x - 6, ay), mag, 50, mc, UI.head, HORIZONTAL_ALIGNMENT_RIGHT)
	if res < 0:
		_infinity(c, Vector2(x + 26, ay - 14), 9.0, UI.DIM)
	else:
		UI.write(c, Vector2(x + 8, ay), "/ " + rs, 28, UI.RED if res == 0 else UI.DIM, UI.head)
	var it: Dictionary = game.progress.item(p.weapon)
	UI.write(c, Vector2(x - 16 - mw, ay - 3), p.w.name if int(it.get("r", 0)) < 4 else Gunsmith.title(it), 20, UI.DIM if it.is_empty() else Gunsmith.color(it), UI.bold, HORIZONTAL_ALIGNMENT_RIGHT)
	var el := str(game.progress.weapons.get(p.weapon, {"element": ""}).element)
	if el != "":
		UI.write(c, Vector2(x - 16 - mw, ay - 25), Arsenal.ELEMENTS[el].name, 17, Arsenal.ELEMENTS[el].color, UI.bold, HORIZONTAL_ALIGNMENT_RIGHT)


## Driving: how the truck is doing, how fast it goes, how hot the gun is
func _ride(c: Control, p: Player, x: float, y: float) -> void:
	var t: Truck = game.truck
	var k := t.hp / t.max_hp
	var ay := y - 26.0
	UI.icon(c, "truck", Vector2(x - 150, ay), 15, UI.TEXT)
	UI.bar(c, Rect2(x - 124, ay - 8, 180, 15), k, UI.AMBER if k > 0.35 else UI.RED, Color(0, 0, 0, 0.6), 5.0)
	UI.write(c, Vector2(x + 128, ay + 10), str(int(absf(t.speed) * 2.237)), 38, UI.TEXT, UI.head, HORIZONTAL_ALIGNMENT_RIGHT)
	UI.write(c, Vector2(x + 134, ay + 8), "MPH", 18, UI.DIM, UI.bold)
	if t.level >= 3 and t.heat > 0.02:
		UI.bar(c, Rect2(x - 124, ay + 10, 180, 6), t.heat, UI.RED if t.hot or t.heat > 0.8 else Color(1.0, 0.85, 0.6), Color(0, 0, 0, 0.45), 2.0)
	if t.level >= 4:
		UI.icon(c, "flame", Vector2(x + 192, ay), 15, UI.CYAN if t.boost_wait <= 0.0 else Color(1, 1, 1, 0.25))


func _infinity(c: Control, at: Vector2, r: float, col: Color) -> void:
	c.draw_arc(at - Vector2(r, 0), r, 0.5, TAU - 0.5, 20, col, 3.0, true)
	c.draw_arc(at + Vector2(r, 0), r, PI + 0.5, PI + TAU - 0.5, 20, col, 3.0, true)


## What you can do right here (main.gd, prompts): a pill below the crosshair, only while it can be done.
func _prompts(c: Control) -> void:
	var list: Array = game.prompts()
	if list.is_empty():
		return
	var mid := size.x * 0.5
	if game.touch and game.touch.visible:
		var span: Vector2 = game.touch.free_span()
		mid = clampf(mid, span.x + 150.0, span.y - 150.0)
	var y := size.y * 0.615
	for q: Dictionary in list.slice(0, 2):
		if q.get("low", false):
			y = size.y - 166.0 - Settings.edges.w * 0.7
		var key: String = "" if game.touch else "  [%s]" % game.key_name("use")
		var w := UI.width(q.text + key, 25, UI.head) + 86.0
		var r := Rect2(mid - w * 0.5, y, w, 58.0)
		var k := 0.75 + 0.25 * sin(_t * 4.0)
		c.draw_style_box(UI.box(Color(0.04, 0.05, 0.09, 0.90), Color(q.color, k), 3, 29), r)
		UI.icon(c, q.icon, r.position + Vector2(36, 29), 17.0, q.color)
		UI.write(c, r.position + Vector2(66, 38), q.text + (key if q == list[0] else ""), 25, UI.TEXT, UI.head)
		_zones.append({"rect": r, "id": "do:" + str(q.id)})
		y -= 68.0


func _yard_buttons(c: Control) -> void:
	var near: String = game.near_station()
	var items := [["shop:armory", "ARMORY", UI.AMBER], ["shop:gear", "GEAR", UI.AMBER], ["shop:skills", "SKILLS", UI.GREEN], ["deploy", "START WAVE %d" % game.wave, UI.CYAN]]
	var total := 172.0 * 3 + 232.0 + 36.0
	var mid := size.x * 0.5
	var k := 1.0
	if game.touch:
		# between the stick and the buttons, in the middle of the screen if there is room for that
		var span: Vector2 = game.touch.free_span()
		k = minf(1.0, (span.y - span.x) / total)
		mid = clampf(mid, span.x + total * k * 0.5, span.y - total * k * 0.5)
	var x := mid - total * k * 0.5
	var y := size.y - 124.0 - Settings.edges.w * 0.7
	for it: Array in items:
		var ww := (232.0 if it[0] == "deploy" else 172.0) * k
		var r := Rect2(x, y, ww, 62)
		var hot: bool = it[0] == "deploy" or near == it[0].trim_prefix("shop:")
		c.draw_style_box(UI.box(Color(it[2], 0.92) if hot else Color(0.05, 0.06, 0.10, 0.86), Color(it[2], 0.9), 2, 7), r)
		UI.write(c, r.get_center() + Vector2(0, 9), it[1], int(26 * lerpf(1.0, k, 0.9)), UI.INK if hot else it[2], UI.head, HORIZONTAL_ALIGNMENT_CENTER, not hot)
		if it[0] == "shop:skills" and game.progress.ap > 0:
			UI.dot(c, r.position + Vector2(ww - 6, 4), 15, UI.GREEN)
			UI.write(c, r.position + Vector2(ww - 6, 11), str(game.progress.ap), 20, UI.INK, UI.head, HORIZONTAL_ALIGNMENT_CENTER, false)
		if not game.touch:
			UI.write(c, r.position + Vector2(ww * 0.5, -8), game.key_name(it[0]), 19, UI.DIM, UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
		_zones.append({"rect": r, "id": it[0]})
		x += ww + 12.0 * k
