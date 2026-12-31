class_name TouchControls
extends Control
## On-screen controls: a floating move stick and a left-hand fire on the left; on the right a fan of small buttons round
## the big fire button, for one thumb: aim above it, jump and knife at the edge, crouch below, reload, grenades and the
## other weapon in a row towards the middle. Sliding a finger off a fire button also turns the view.

const STICK_RADIUS := 70.0           # how far the thumb travels
const STICK_LOOK := 82.0             # how big the ring is drawn
const FIRE_DEADZONE := 28.0
# name, side, units from that side, units from the top (of 720), radius, picture
const BUTTONS := [
	["fire", "R", 192.0, 533.0, 66.0, "bullet"],
	["aim_toggle", "R", 152.0, 398.0, 42.0, "scope"],
	["fire2", "R", 262.0, 336.0, 46.0, "bullet"],
	["jump", "R", 57.0, 498.0, 42.0, "jump"],
	["crouch", "R", 191.0, 666.0, 42.0, "crouch"],
	["melee", "R", 78.0, 630.0, 42.0, "melee"],
	["grenade", "R", 396.0, 646.0, 39.0, "grenade"],
	["reload", "R", 306.0, 598.0, 41.0, "reload"],
	["swap", "R", 492.0, 652.0, 39.0, "swap"],
	["fire_left", "L", 74.0, 373.0, 57.0, "bullet"],
	["ability", "L", 62.0, 254.0, 40.0, "turret"],
	["pause", "R", 297.0, 42.0, 28.0, "pause"],
]
const STICK_HOME := Vector2(236.0, 540.0)
const FIRE_IDS := ["fire", "fire2", "fire_left"]

var game: Node
var move_vector := Vector2.ZERO
var fire_held := false
var sprint := false
var _look := Vector2.ZERO
var _taps := {}
var _move_index := -1
var _move_origin := Vector2.ZERO
var _look_index := -1
var _look_last := Vector2.ZERO
var _fire := {}
var _held := {}
var _sig := -1
var skin := {}                       # other pictures on the same buttons, while you sit in something else


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	# Redraw only when something the buttons show has changed
	var p: Player = game.player
	var s := hash([_held.values(), move_vector, _move_index, p.ads_toggled, p.crouching, p.grenades, p.in_yard, game.turret_wait_steps(), size, Settings.edges])
	if s != _sig:
		_sig = s
		queue_redraw()


func _scale() -> float:
	return minf(size.y / 720.0, size.x / 1280.0)


func _place(x: float, y: float, anchor: String) -> Vector2:
	var s := _scale()
	var e := Settings.edges
	return Vector2(size.x - e.z - x * s if anchor == "R" else e.x + x * s, e.y + y * s if y < 150.0 else size.y - (720.0 - y) * s)


func _pos(b: Array) -> Vector2:
	return _place(b[2], b[3], b[1])


func _shown(id: String) -> bool:
	if id == "ability":
		return game.progress.rank("turret") > 0 and not game.player.in_yard
	if game.player.in_yard:
		return id in ["pause", "jump", "crouch"]
	return true


func _button_at(p: Vector2) -> Array:
	for b: Array in BUTTONS:
		if _shown(b[0]) and p.distance_to(_pos(b)) < maxf(float(b[4]) * _scale() * 1.15, 50.0 * _scale()):
			return b
	return []


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e is InputEventScreenTouch:
		var p: Vector2 = e.position
		var i: int = e.index
		if e.pressed:
			if game.hud.tap(p):
				return
			var b := _button_at(p)
			if not b.is_empty():
				var id: String = b[0]
				_held[i] = id
				if id in FIRE_IDS:
					_fire[i] = {"start": p, "last": p, "aiming": false}
				elif id == "pause":
					game.pause()
					get_viewport().set_input_as_handled()
				else:
					_taps[id] = true
			elif p.x < size.x * 0.45 and _move_index == -1:
				_move_index = i
				_move_origin = p
				move_vector = Vector2.ZERO
			elif _look_index == -1:
				_look_index = i
				_look_last = p
		else:
			_fire.erase(i)
			_held.erase(i)
			if i == _move_index:
				_move_index = -1
				move_vector = Vector2.ZERO
				sprint = false
			if i == _look_index:
				_look_index = -1
		fire_held = not _fire.is_empty()
	elif e is InputEventScreenDrag:
		var p: Vector2 = e.position
		var i: int = e.index
		if i == _move_index:
			move_vector = ((p - _move_origin) / (STICK_RADIUS * _scale())).limit_length(1.0)
			sprint = move_vector.length() > 0.92 and move_vector.y < -0.5
		elif i == _look_index:
			_look += p - _look_last
			_look_last = p
		elif _fire.has(i):
			var f: Dictionary = _fire[i]
			if not f.aiming and p.distance_to(f.start) > FIRE_DEADZONE * _scale():
				f.aiming = true
				f.last = p
			if f.aiming:
				_look += p - f.last
				f.last = p


## Forget every finger (when a menu opens over the controls).
func reset() -> void:
	_fire.clear()
	_held.clear()
	_taps.clear()
	_move_index = -1
	_look_index = -1
	_look = Vector2.ZERO
	move_vector = Vector2.ZERO
	fire_held = false
	sprint = false


## The gap between the stick and the buttons at the bottom of the screen: for the ammunition, and in the Yard for the shops.
func free_span() -> Vector2:
	var s := _scale()
	var first := 0.0
	for b: Array in BUTTONS:
		if b[1] == "R" and float(b[3]) > 560.0 and _shown(b[0]):
			first = maxf(first, float(b[2]) + float(b[4]))
	return Vector2(_place(STICK_HOME.x, STICK_HOME.y, "L").x + (STICK_LOOK + 14.0) * s, _place(first + 14.0, 600.0, "R").x)


## Where things that are off to the side wait: a row above the left-hand fire button, and one under the radar.
func waiting_row(side: int) -> Vector2:
	return Vector2(_pos(BUTTONS[10]).x + (88.0 if _shown("ability") else 4.0), _place(0.0, 254.0, "L").y) if side == 0 else Vector2(_place(74.0, 0.0, "R").x, Settings.edges.y + 236.0)


func take(id: String) -> bool:
	return _taps.erase(id)


func take_look() -> Vector2:
	var l := _look * 720.0 / maxf(size.y, 1.0)
	_look = Vector2.ZERO
	return l


func _draw() -> void:
	var s := _scale()
	var live := _move_index != -1
	var home := _move_origin if live else _place(STICK_HOME.x, STICK_HOME.y, "L")
	UI.dot(self, home, STICK_LOOK * s, Color(0, 0, 0, 0.24 if live else 0.16))
	UI.ring(self, home, STICK_LOOK * s, 2.5 * s, Color(UI.AMBER if sprint else Color.WHITE, 0.6 if live else 0.28))
	UI.dot(self, home + move_vector * STICK_RADIUS * s, 30.0 * s, Color(UI.AMBER if sprint else Color.WHITE, 0.6 if live else 0.28))
	var p: Player = game.player
	var held := _held.values()
	var pin := Vector2.ZERO
	var pin_size := 0
	for b: Array in BUTTONS:
		var id: String = b[0]
		if not _shown(id):
			continue
		var c := _pos(b)
		var r := float(b[4]) * s
		var on: bool = id in held or (id == "aim_toggle" and p.ads_toggled) or (id == "crouch" and p.crouching)
		var tint := Color.WHITE
		if id in FIRE_IDS:
			tint = Color(1.0, 0.80, 0.55)
		elif id == "ability":
			tint = UI.CYAN
		UI.dot(self, c, r, Color(0.02, 0.025, 0.05, 0.55 if on else 0.34))
		UI.ring(self, c, r - 1.5 * s, 2.5 * s, Color(tint, 0.95 if on else 0.46))
		var col := Color(tint, 0.95)
		if id == "ability":
			var wait: float = game.turret_wait_share()
			if wait > 0.0:
				col.a = 0.35
				draw_arc(c, r - 1.5 * s, -PI / 2, -PI / 2 + TAU * (1.0 - wait), 40, UI.CYAN, 4.0 * s, true)
		if id == "grenade" and p.grenades <= 0:
			col.a = 0.3
		if not skin.is_empty():
			if not skin.has(id) and id != "fire2" and id != "pause":
				col.a = 0.22
			var k: float = game.s9.ready_share(id)
			if k < 1.0:
				col.a = 0.35
				draw_arc(c, r - 1.5 * s, -PI / 2, -PI / 2 + TAU * k, 32, Color(0.4, 0.95, 1.0), 4.0 * s, true)
		UI.icon(self, skin.get("fire" if id == "fire2" else id, b[5]), c, r * 0.55, col)
		if id == "grenade" and skin.is_empty():
			pin = c + Vector2(0.34, 0.78) * r
			pin_size = int(r * 0.68)
	# Words last: a change of picture is a draw call
	if pin_size > 0:
		UI.write(self, pin, str(p.grenades), pin_size, UI.AMBER, UI.head)
