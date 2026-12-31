class_name Toasts
extends Control
## Cards that slide in at the side: a gun you found, a camo or a trophy you have earned. Above everything, one at a time.

const WIDE := 400.0
const HIGH := 92.0

var game: Node
var _all: Array[Dictionary] = []


func setup(g: Node) -> void:
	game = g
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## {"title", "sub", "color", "over": small words above; and a picture: "gun", "medal" or "trophy"}
func add(q: Dictionary) -> void:
	q["t"] = 0.0
	if q.has("gun"):
		q["pic"] = load("res://assets/ui/%s.png" % q.gun)
	if _all.size() < 9:
		_all.append(q)
	queue_redraw()


func waiting() -> int:
	return _all.size()


func clear() -> void:
	_all.clear()
	queue_redraw()


func _process(dt: float) -> void:
	if _all.is_empty() or game.phase == game.Phase.TITLE:
		return
	var q: Dictionary = _all[0]
	q.t += dt
	if q.t > _life(q):
		_all.pop_front()
	queue_redraw()


func _life(q: Dictionary) -> float:
	return float(q.get("long", 3.8)) * (0.62 if _all.size() > 2 else 1.0)


func _draw() -> void:
	if _all.is_empty():
		return
	var q: Dictionary = _all[0]
	var t: float = q.t
	var life := _life(q)
	var k := ease(clampf(t / 0.28, 0.0, 1.0), 0.25) * (1.0 - ease(clampf((t - life + 0.25) / 0.25, 0.0, 1.0), 3.0))
	var c: Color = q.color
	var o := Vector2(-WIDE - 40.0 + (WIDE + 40.0 + maxf(16.0, Settings.edges.x + 6.0)) * k, 124.0 + Settings.edges.y)
	if game.shop.visible:
		o.y = size.y - HIGH - 26.0 - Settings.edges.w * 0.6
	elif game.missions.active or game.jobs.shown > 0.0:
		o.y += 84.0                  # the side job is written up there
	draw_style_box(UI.box(Color(0.035, 0.040, 0.070, 0.93), Color(c, 0.75), 2, 8), Rect2(o, Vector2(WIDE, HIGH)))
	draw_rect(Rect2(o + Vector2(2, 2), Vector2(6, HIGH - 4)), c)
	# a gleam runs over it once
	var g := (t - 0.22) / 0.45
	if g > 0.0 and g < 1.0:
		var x := lerpf(10.0, WIDE - 74.0, g)
		draw_colored_polygon(PackedVector2Array([o + Vector2(x + 26, 3), o + Vector2(x + 62, 3), o + Vector2(x + 36, HIGH - 3), o + Vector2(x, HIGH - 3)]), Color(1, 1, 1, 0.13 * sin(g * PI)))
	var left := o + Vector2(62, HIGH * 0.5)
	var text := 124.0
	if q.has("gun"):
		var pic: Texture2D = q.pic
		var s := Vector2(116, 116.0 * pic.get_height() / pic.get_width())
		UI.dot(self, left + Vector2(4, 0), 44.0, Color(c, 0.20))
		draw_texture_rect(pic, Rect2(left + Vector2(6, 0) - s * 0.5, s), false, c.lerp(Color.WHITE, 0.45) * 3.0)
		text = 134.0
	elif q.has("medal"):
		game.medals.medal(self, q.medal, left - Vector2(6, 0), 32.0)
	elif q.has("trophy"):
		UI.dot(self, left - Vector2(6, 0), 38.0, Color(c, 0.18))
		game.trophies.picture(self, q.trophy, left - Vector2(6, 0), 40.0, true)
	var over := str(q.get("over", ""))
	var room := WIDE - text - 14.0
	var y := 38.0 if over == "" else 50.0
	if over != "":
		UI.write(self, o + Vector2(text, 23), over, 18, c, UI.bold)
	var fs := 27
	while fs > 16 and UI.width(q.title, fs, UI.head) > room:
		fs -= 1
	UI.write(self, o + Vector2(text, y), q.title, fs, Color.WHITE if over != "" else c, UI.head)
	var sub := str(q.get("sub", ""))
	fs = 20
	while fs > 14 and UI.width(sub, fs, UI.bold) > room:
		fs -= 1
	UI.write(self, o + Vector2(text, y + 25.0), sub, fs, Color(1, 1, 1, 0.82), UI.bold)
