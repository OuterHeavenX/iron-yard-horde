extends SceneTree
## Draws every icon, dot, ring and bar of the display into one sheet, so that the game can put its whole display on
## the screen with a few draw calls:   xvfb-run godot --path Godot --rendering-driver opengl3 --script ../Tools/draw_shapes.gd
## Then import again.

const ICONS := ["uav", "freeze", "strike", "sentry", "drive", "heli", "jugger", "gunship", "nuke", "scrap", "core", "relay", "nest", "person", "cell", "bolt", "bomb", "pod", "bag", "cross", "yard", "skull"]
const TOUCH := ["melee", "grenade", "bullet", "scope", "jump", "crouch", "reload", "swap", "pause"]
const MORE := ["hammer", "truck", "paw", "trophy", "medal", "gun", "wheel", "exit", "heart", "fist", "rocket", "s9", "lock", "tick", "flame", "scream", "wing", "car", "clock", "crown", "tent", "arrows", "worm", "eye"]
const CELL := 192               # an icon; drawn with a radius of 78
const BIG := 256                # a disc or a ring; radius 120
const RINGS := [0.028, 0.042, 0.062, 0.095, 0.14]
const OVER := 4                 # drawn this much larger, then shrunk: soft edges

var sheet := Image.create_empty(2048, 1408, false, Image.FORMAT_RGBA8)
var todo: Array = []
var view := SubViewport.new()
var pen: Pen
var step := -1

class Pen extends Node2D:
	var tool: Object
	var job: Array = []
	func _draw() -> void:
		if job.is_empty():
			return
		var kind: String = job[0]
		if job[1] == CELL:
			var at := Vector2.ONE * CELL * OVER * 0.5
			if kind in MORE:
				tool.more(self, kind, at, 78.0 * OVER, Color.WHITE)
			elif kind in ICONS:
				tool.icon(self, kind, at, 78.0 * OVER, Color.WHITE)
			else:
				tool._icon(self, kind, at, 78.0 * OVER, Color.WHITE)
			return
		var c := Vector2.ONE * BIG * OVER * 0.5
		var r := 120.0 * OVER
		match kind:
			"disc": draw_circle(c, r, Color.WHITE)
			"white": draw_rect(Rect2(0, 0, BIG * OVER, BIG * OVER), Color.WHITE)
			"shade":        # dark in the middle, nothing at the sides
				for x in BIG * OVER:
					var k := absf(x / float(BIG * OVER) * 2.0 - 1.0)
					draw_line(Vector2(x + 0.5, 0), Vector2(x + 0.5, BIG * OVER), Color(1, 1, 1, 1.0 - smoothstep(0.0, 1.0, k)), 1.0)
			_:
				var w: float = float(kind.trim_prefix("ring")) * r
				draw_arc(c, r - w * 0.5, 0, TAU, 256, Color.WHITE, w)


func _initialize() -> void:
	# Four rows of ten, then the discs and rings, then more rows
	for i in (ICONS + TOUCH + MORE).size():
		todo.append([(ICONS + TOUCH + MORE)[i], CELL, Vector2i(i % 10 * CELL, i / 10 * CELL + (256 if i >= 40 else 0))])
	todo.append(["disc", BIG, Vector2i(0, 768)])
	for i in RINGS.size():
		todo.append(["ring%.3f" % RINGS[i], BIG, Vector2i((i + 1) * BIG, 768)])
	todo.append(["white", BIG, Vector2i(6 * BIG, 768)])
	todo.append(["shade", BIG, Vector2i(7 * BIG, 768)])
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	pen = Pen.new()
	pen.tool = self
	view.add_child(pen)


func _process(_dt: float) -> bool:
	step += 1
	if step % 3 == 0:
		if step > 0:
			var j: Array = todo.pop_front()
			var im := view.get_texture().get_image()
			im.convert(Image.FORMAT_RGBAF)
			im.resize(j[1], j[1], Image.INTERPOLATE_TRILINEAR)
			var out := Image.create_empty(j[1], j[1], false, Image.FORMAT_RGBA8)
			for y in int(j[1]):
				for x in int(j[1]):
					var p := im.get_pixel(x, y)
					out.set_pixel(x, y, Color(p.r / p.a, p.g / p.a, p.b / p.a, p.a) if p.a > 0.004 else Color(1, 1, 1, 0))
			sheet.blit_rect(out, Rect2i(0, 0, j[1], j[1]), j[2])
		if todo.is_empty():
			sheet.save_png(ProjectSettings.globalize_path("res://assets/ui/shapes.png"))
			print("shapes.png: ", (ICONS + TOUCH + MORE).size(), " icons")
			return true
		view.size = Vector2i.ONE * int(todo[0][1]) * OVER
		pen.job = todo[0]
		pen.queue_redraw()
	return false


## Small line icons, drawn in a circle of radius r.
func icon(c: CanvasItem, kind: String, at: Vector2, r: float, col: Color) -> void:
	var w := maxf(2.0, r * 0.13)
	match kind:
		"uav":
			c.draw_arc(at, r * 0.85, -2.6, -0.5, 16, col, w)
			c.draw_arc(at, r * 0.50, -2.6, -0.5, 14, col, w)
			c.draw_circle(at, r * 0.17, col)
			c.draw_line(at, at + Vector2(0, r * 0.85), col, w)
		"freeze":
			for i in 6:
				var d := Vector2.from_angle(TAU * i / 6.0 + PI / 6.0)
				c.draw_line(at, at + d * r * 0.95, col, w * 0.9)
				for s: float in [-0.75, 0.75]:
					c.draw_line(at + d * r * 0.55, at + d * r * 0.55 + d.rotated(s) * r * 0.32, col, w * 0.8)
		"strike":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, 0.95) * r, at + Vector2(-0.26, 0.45) * r, at + Vector2(-0.26, -0.45) * r, at + Vector2(0.26, -0.45) * r, at + Vector2(0.26, 0.45) * r]), col)
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.26, -0.25) * r, at + Vector2(-0.70, -0.85) * r, at + Vector2(0.70, -0.85) * r, at + Vector2(0.26, -0.25) * r]), col)
		"sentry":
			c.draw_rect(Rect2(at + Vector2(-0.55, -0.40) * r, Vector2(0.8, 0.5) * r), col)
			c.draw_line(at + Vector2(0.2, -0.15) * r, at + Vector2(0.95, -0.15) * r, col, w * 1.4)
			c.draw_line(at + Vector2(-0.15, 0.1) * r, at + Vector2(-0.65, 0.9) * r, col, w)
			c.draw_line(at + Vector2(-0.15, 0.1) * r, at + Vector2(0.35, 0.9) * r, col, w)
		"drive":
			for i in 2:
				var o := Vector2(-0.55 + 0.6 * i, 0) * r
				c.draw_polyline(PackedVector2Array([at + o + Vector2(0, -0.65) * r, at + o + Vector2(0.55, 0) * r, at + o + Vector2(0, 0.65) * r]), col, w * 1.7)
		"heli":
			c.draw_line(at + Vector2(-0.9, -0.55) * r, at + Vector2(0.75, -0.55) * r, col, w)
			c.draw_line(at + Vector2(-0.1, -0.55) * r, at + Vector2(-0.1, -0.25) * r, col, w)
			c.draw_circle(at + Vector2(-0.18, 0.10) * r, r * 0.38, col)
			c.draw_line(at + Vector2(0.1, 0.02) * r, at + Vector2(0.92, -0.10) * r, col, w * 1.5)
			c.draw_line(at + Vector2(0.92, -0.35) * r, at + Vector2(0.92, 0.10) * r, col, w)
			c.draw_line(at + Vector2(-0.6, 0.72) * r, at + Vector2(0.3, 0.72) * r, col, w)
		"jugger":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -0.92) * r, at + Vector2(0.78, -0.58) * r, at + Vector2(0.66, 0.35) * r, at + Vector2(0, 0.95) * r, at + Vector2(-0.66, 0.35) * r, at + Vector2(-0.78, -0.58) * r]), col)
		"gunship":
			c.draw_line(at + Vector2(-0.95, 0.0) * r, at + Vector2(0.95, 0.0) * r, col, w * 1.6)
			c.draw_line(at + Vector2(0, -0.85) * r, at + Vector2(0, 0.80) * r, col, w * 1.9)
			c.draw_line(at + Vector2(-0.38, 0.75) * r, at + Vector2(0.38, 0.75) * r, col, w * 1.3)
		"nuke":
			c.draw_circle(at, r * 0.20, col)
			for i in 3:
				var a := -PI / 2 + TAU * i / 3.0
				var pts := PackedVector2Array()
				for k in 7:
					pts.append(at + Vector2.from_angle(a - 0.5 + k / 6.0) * r * 0.92)
				for k in 7:
					pts.append(at + Vector2.from_angle(a + 0.5 - k / 6.0) * r * 0.34)
				c.draw_colored_polygon(pts, col)
		"turret":
			icon(c, "sentry", at, r, col)
		"scrap":
			c.draw_arc(at, r * 0.55, 0, TAU, 18, col, w * 1.6)
			for i in 6:
				var d := Vector2.from_angle(TAU * i / 6.0)
				c.draw_line(at + d * r * 0.6, at + d * r * 0.95, col, w * 2.0)
		"core":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -0.95) * r, at + Vector2(0.6, -0.1) * r, at + Vector2(0, 0.95) * r, at + Vector2(-0.6, -0.1) * r]), col)
			c.draw_line(at + Vector2(-0.6, -0.1) * r, at + Vector2(0.6, -0.1) * r, Color(1, 1, 1, 0.7), w * 0.6)
		"relay":
			c.draw_line(at + Vector2(0, -0.3) * r, at + Vector2(0, 0.9) * r, col, w * 1.3)
			c.draw_line(at + Vector2(-0.5, 0.9) * r, at + Vector2(0.5, 0.9) * r, col, w)
			c.draw_circle(at + Vector2(0, -0.35) * r, r * 0.2, col)
			c.draw_arc(at + Vector2(0, -0.35) * r, r * 0.55, -0.8, 0.8, 10, col, w)
			c.draw_arc(at + Vector2(0, -0.35) * r, r * 0.55, PI - 0.8, PI + 0.8, 10, col, w)
		"nest":
			c.draw_circle(at + Vector2(0, 0.15) * r, r * 0.42, col)
			for i in 5:
				var d := Vector2.from_angle(-PI / 2 + (i - 2) * 0.62)
				c.draw_line(at + Vector2(0, 0.25) * r + d * r * 0.45, at + Vector2(0, 0.25) * r + d.rotated((2 - i) * 0.16) * r * 1.12, col, w * 1.5)
		"person":
			c.draw_circle(at + Vector2(0, -0.55) * r, r * 0.27, col)
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.42, -0.18) * r, at + Vector2(0.42, -0.18) * r, at + Vector2(0.30, 0.42) * r, at + Vector2(0.18, 0.95) * r, at + Vector2(-0.18, 0.95) * r, at + Vector2(-0.30, 0.42) * r]), col)
		"cell":
			c.draw_rect(Rect2(at + Vector2(-0.38, -0.55) * r, Vector2(0.76, 1.35) * r), col, false, w * 1.2)
			c.draw_rect(Rect2(at + Vector2(-0.16, -0.82) * r, Vector2(0.32, 0.22) * r), col)
			c.draw_rect(Rect2(at + Vector2(-0.22, -0.05) * r, Vector2(0.44, 0.68) * r), col)
		"bolt":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(0.18, -0.95) * r, at + Vector2(-0.50, 0.12) * r, at + Vector2(-0.04, 0.12) * r]), col)
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.18, 0.95) * r, at + Vector2(0.50, -0.14) * r, at + Vector2(0.04, -0.14) * r]), col)
		"bomb":
			c.draw_circle(at + Vector2(-0.10, 0.18) * r, r * 0.60, col)
			c.draw_line(at + Vector2(0.28, -0.26) * r, at + Vector2(0.52, -0.56) * r, col, w * 1.8)
			c.draw_arc(at + Vector2(0.62, -0.78) * r, r * 0.24, PI * 0.6, PI * 1.9, 8, col, w)
		"pod":
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.46, -0.5) * r, at + Vector2(0.46, -0.5) * r, at + Vector2(0.46, 0.55) * r, at + Vector2(-0.46, 0.55) * r]), col)
			c.draw_line(at + Vector2(-0.46, 0.25) * r, at + Vector2(-0.90, 0.92) * r, col, w * 1.3)
			c.draw_line(at + Vector2(0.46, 0.25) * r, at + Vector2(0.90, 0.92) * r, col, w * 1.3)
			c.draw_line(at + Vector2(0, -0.5) * r, at + Vector2(0, -0.92) * r, col, w * 1.3)
		"bag":
			c.draw_circle(at + Vector2(0, 0.24) * r, r * 0.62, col)
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.36, -0.80) * r, at + Vector2(0.36, -0.80) * r, at + Vector2(0.16, -0.34) * r, at + Vector2(-0.16, -0.34) * r]), col)
		"cross":
			c.draw_rect(Rect2(at + Vector2(-0.24, -0.80) * r, Vector2(0.48, 1.60) * r), col)
			c.draw_rect(Rect2(at + Vector2(-0.80, -0.24) * r, Vector2(1.60, 0.48) * r), col)
		"yard":
			c.draw_polyline(PackedVector2Array([at + Vector2(-0.8, 0.8) * r, at + Vector2(-0.8, -0.2) * r, at + Vector2(0, -0.85) * r, at + Vector2(0.8, -0.2) * r, at + Vector2(0.8, 0.8) * r, at + Vector2(-0.8, 0.8) * r]), col, w * 1.3)
		"skull":
			c.draw_circle(at + Vector2(0, -0.15) * r, r * 0.65, col)
			c.draw_rect(Rect2(at + Vector2(-0.32, 0.3) * r, Vector2(0.64, 0.5) * r), col)
			for s in [-1, 1]:
				c.draw_circle(at + Vector2(0.27 * s, -0.12) * r, r * 0.19, Color(0, 0, 0, 0.85))


func _figure(q_: CanvasItem, c: Vector2, r: float, col: Color, head: Vector2, parts: Array) -> void:
	r *= 1.15
	for part: Array in parts:
		var t: float = part[0] * r * 1.35
		var pts := PackedVector2Array()
		for i in range(1, part.size()):
			pts.append(c + part[i] * r)
		q_.draw_polyline(pts, col, t)
		for q in pts:
			q_.draw_circle(q, t * 0.5, col)
	q_.draw_circle(c + head * r, r * 0.17, col)


func _icon(q_: CanvasItem, kind: String, c: Vector2, r: float, col: Color) -> void:
	var w := maxf(2.0, r * 0.12)
	match kind:
		"melee":
			q_.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.30, 0.48) * r, c + Vector2(0.62, -0.92) * r, c + Vector2(0.86, -0.80) * r, c + Vector2(0.02, 0.70) * r]), col)
			q_.draw_line(c + Vector2(-0.62, 0.22) * r, c + Vector2(0.22, 0.86) * r, col, w * 1.6)
			q_.draw_line(c + Vector2(-0.22, 0.56) * r, c + Vector2(-0.62, 1.0) * r, col, w * 2.4)
		"grenade":
			q_.draw_circle(c + Vector2.DOWN * r * 0.24, r * 0.66, col)
			q_.draw_rect(Rect2(c + Vector2(-0.28, -0.74) * r, Vector2(0.56, 0.44) * r), col)
			q_.draw_arc(c + Vector2(0.54, -0.74) * r, r * 0.28, 0, TAU, 20, col, w)
		"bullet":
			var ax := Vector2(1, -1).normalized()
			var side := Vector2(ax.y, -ax.x)
			var hw := r * 0.22
			var back := c - ax * r * 0.95
			var sh := c + ax * r * 0.25
			q_.draw_colored_polygon(PackedVector2Array([back + side * hw, sh + side * hw, sh - side * hw, back - side * hw]), col)
			q_.draw_colored_polygon(PackedVector2Array([sh + side * hw * 0.85, c + ax * r * 0.95, sh - side * hw * 0.85]), col)
			q_.draw_line(back + side * hw * 1.25 + ax * r * 0.1, back - side * hw * 1.25 + ax * r * 0.1, Color(0, 0, 0, 0.6), w)
		"scope":
			q_.draw_arc(c, r * 0.6, 0, TAU, 40, col, w)
			for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				q_.draw_line(c + d * r * 0.3, c + d * r * 0.95, col, w)
			q_.draw_circle(c, w * 0.9, col)
		"jump":
			_figure(q_, c, r, col, Vector2(0.16, -0.62), [[0.24, Vector2(0.08, -0.44), Vector2(-0.12, 0.04)], [0.08, Vector2(0.12, -0.22), Vector2(0.78, -0.46)], [0.14, Vector2(0.04, -0.38), Vector2(0.28, -0.22), Vector2(0.5, -0.33)],
				[0.17, Vector2(-0.12, 0.04), Vector2(0.24, 0.14), Vector2(0.12, 0.48)], [0.17, Vector2(-0.12, 0.04), Vector2(-0.3, 0.36), Vector2(-0.66, 0.4)]])
		"crouch":
			_figure(q_, c, r, col, Vector2(0.04, -0.56), [[0.24, Vector2(-0.01, -0.38), Vector2(-0.16, 0.12)], [0.08, Vector2(-0.28, -0.3), Vector2(0.8, -0.38)], [0.14, Vector2(-0.02, -0.32), Vector2(0.2, -0.16), Vector2(0.42, -0.33)],
				[0.17, Vector2(-0.16, 0.12), Vector2(0.3, 0.14), Vector2(0.3, 0.62)], [0.17, Vector2(-0.16, 0.12), Vector2(-0.08, 0.62), Vector2(-0.56, 0.62)]])
		"reload":
			q_.draw_arc(c, r * 0.6, deg_to_rad(-60), deg_to_rad(230), 32, col, w * 1.2)
			var e := c + Vector2.from_angle(deg_to_rad(-60)) * r * 0.6
			q_.draw_colored_polygon(PackedVector2Array([e + Vector2(r * 0.32, 0), e + Vector2(-r * 0.12, -r * 0.3), e + Vector2(-r * 0.1, r * 0.3)]), col)
		"swap":
			q_.draw_arc(c, r * 0.6, deg_to_rad(200), deg_to_rad(340), 20, col, w * 1.2)
			q_.draw_arc(c, r * 0.6, deg_to_rad(20), deg_to_rad(160), 20, col, w * 1.2)
			for ang: float in [340.0, 160.0]:
				var e := c + Vector2.from_angle(deg_to_rad(ang)) * r * 0.6
				var t := Vector2.from_angle(deg_to_rad(ang + 90.0))
				var n := Vector2.from_angle(deg_to_rad(ang))
				q_.draw_colored_polygon(PackedVector2Array([e + t * r * 0.3, e + n * r * 0.22 - t * r * 0.05, e - n * r * 0.22 - t * r * 0.05]), col)
		"pause":
			q_.draw_rect(Rect2(c + Vector2(-r * 0.5, -r * 0.6), Vector2(r * 0.32, r * 1.2)), col)
			q_.draw_rect(Rect2(c + Vector2(r * 0.18, -r * 0.6), Vector2(r * 0.32, r * 1.2)), col)


func _poly(c: CanvasItem, at: Vector2, r: float, a: Array, col: Color) -> void:
	var p := PackedVector2Array()
	for i in range(0, a.size(), 2):
		p.append(at + Vector2(a[i], a[i + 1]) * r)
	c.draw_colored_polygon(p, col)


func _path(c: CanvasItem, at: Vector2, r: float, a: Array, col: Color, w: float) -> void:
	var p := PackedVector2Array()
	for i in range(0, a.size(), 2):
		p.append(at + Vector2(a[i], a[i + 1]) * r)
	c.draw_polyline(p, col, w)
	for q in p:
		c.draw_circle(q, w * 0.5, col)


## The second set: the base, the truck, the dog, trophies.
func more(c: CanvasItem, kind: String, at: Vector2, r: float, col: Color) -> void:
	var w := maxf(2.0, r * 0.15)
	var hole := Color(0, 0, 0, 0.88)
	match kind:
		"hammer":
			_path(c, at, r, [-0.55, 0.80, 0.22, -0.12], col, w * 1.5)
			_poly(c, at, r, [-0.22, -0.52, 0.12, -0.92, 0.84, -0.22, 0.62, 0.02, 0.44, -0.06, 0.26, 0.10], col)
		"truck":
			_poly(c, at, r, [-0.98, -0.42, 0.18, -0.42, 0.18, 0.40, -0.98, 0.40], col)
			_poly(c, at, r, [0.28, -0.18, 0.66, -0.18, 0.96, 0.10, 0.96, 0.40, 0.28, 0.40], col)
			for x: float in [-0.60, 0.60]:
				c.draw_circle(at + Vector2(x, 0.44) * r, r * 0.27, hole)
				c.draw_circle(at + Vector2(x, 0.44) * r, r * 0.19, col)
		"paw":
			c.draw_circle(at + Vector2(0, 0.34) * r, r * 0.42, col)
			c.draw_circle(at + Vector2(-0.24, 0.50) * r, r * 0.28, col)
			c.draw_circle(at + Vector2(0.24, 0.50) * r, r * 0.28, col)
			for q: Vector2 in [Vector2(-0.70, -0.06), Vector2(-0.28, -0.52), Vector2(0.28, -0.52), Vector2(0.70, -0.06)]:
				c.draw_circle(at + q * r, r * 0.22, col)
		"trophy":
			_poly(c, at, r, [-0.52, -0.85, 0.52, -0.85, 0.44, -0.10, 0.20, 0.22, -0.20, 0.22, -0.44, -0.10], col)
			c.draw_arc(at + Vector2(-0.52, -0.46) * r, r * 0.28, PI * 0.5, PI * 1.5, 16, col, w)
			c.draw_arc(at + Vector2(0.52, -0.46) * r, r * 0.28, -PI * 0.5, PI * 0.5, 16, col, w)
			_poly(c, at, r, [-0.11, 0.18, 0.11, 0.18, 0.11, 0.58, -0.11, 0.58], col)
			_poly(c, at, r, [-0.48, 0.58, 0.48, 0.58, 0.48, 0.88, -0.48, 0.88], col)
		"medal":
			_poly(c, at, r, [-0.55, -0.95, -0.12, -0.95, 0.14, -0.20, -0.24, -0.08], col)
			_poly(c, at, r, [0.55, -0.95, 0.12, -0.95, -0.14, -0.20, 0.24, -0.08], col)
			c.draw_circle(at + Vector2(0, 0.38) * r, r * 0.56, hole)
			c.draw_circle(at + Vector2(0, 0.38) * r, r * 0.50, col)
			_star(c, at + Vector2(0, 0.38) * r, r * 0.32, hole)
		"gun":
			_poly(c, at, r, [-0.98, -0.36, 0.98, -0.36, 0.98, -0.12, 0.30, -0.12, 0.22, 0.10, -0.10, 0.10, -0.24, 0.62, -0.58, 0.62, -0.44, 0.04, -0.70, 0.02, -0.98, 0.26], col)
			_poly(c, at, r, [0.02, 0.10, 0.28, 0.10, 0.36, 0.56, 0.12, 0.56], col)
		"wheel":
			c.draw_arc(at, r * 0.80, 0, TAU, 48, col, w * 1.5)
			c.draw_circle(at, r * 0.22, col)
			for a: float in [PI * 0.5, PI * 1.12, PI * 1.88]:
				c.draw_line(at, at + Vector2.from_angle(a) * r * 0.78, col, w * 1.4)
		"exit":
			_path(c, at, r, [0.10, -0.82, -0.72, -0.82, -0.72, 0.82, 0.10, 0.82], col, w)
			_path(c, at, r, [-0.24, 0, 0.74, 0], col, w * 1.2)
			_path(c, at, r, [0.40, -0.38, 0.80, 0, 0.40, 0.38], col, w * 1.2)
		"heart":
			c.draw_circle(at + Vector2(-0.38, -0.28) * r, r * 0.42, col)
			c.draw_circle(at + Vector2(0.38, -0.28) * r, r * 0.42, col)
			_poly(c, at, r, [-0.76, -0.10, 0, -0.30, 0.76, -0.10, 0, 0.82], col)
		"fist":
			for i in 4:
				_poly(c, at, r, [-0.70 + i * 0.36, -0.66, -0.40 + i * 0.36, -0.66, -0.40 + i * 0.36, 0.06, -0.70 + i * 0.36, 0.06], col)
			_poly(c, at, r, [-0.86, 0.14, 0.68, 0.14, 0.60, 0.62, 0.36, 0.90, -0.50, 0.90, -0.78, 0.56], col)
		"rocket":
			_poly(c, at, r, [0.86, -0.86, 0.80, -0.26, 0.10, 0.44, -0.44, -0.10, 0.26, -0.80], col)
			_poly(c, at, r, [-0.36, -0.20, -0.86, 0.06, -0.52, 0.20], col)
			_poly(c, at, r, [0.20, 0.36, -0.06, 0.86, -0.20, 0.52], col)
			_poly(c, at, r, [-0.40, 0.18, -0.18, 0.40, -0.80, 0.80], col)
			c.draw_circle(at + Vector2(0.38, -0.38) * r, r * 0.14, hole)
		"s9":
			_poly(c, at, r, [-0.58, -0.62, 0.58, -0.62, 0.76, -0.10, 0.52, 0.56, -0.52, 0.56, -0.76, -0.10], col)
			_poly(c, at, r, [-0.44, -0.16, 0.44, -0.16, 0.34, 0.10, -0.34, 0.10], hole)
			_poly(c, at, r, [-0.98, -0.88, -0.66, -0.88, -0.66, -0.34, -0.98, -0.34], col)
			_poly(c, at, r, [0.98, -0.88, 0.66, -0.88, 0.66, -0.34, 0.98, -0.34], col)
			_poly(c, at, r, [-0.36, 0.64, 0.36, 0.64, 0.24, 0.92, -0.24, 0.92], col)
		"lock":
			c.draw_arc(at + Vector2(0, -0.20) * r, r * 0.40, PI, TAU, 24, col, w * 1.3)
			_poly(c, at, r, [-0.62, -0.18, 0.62, -0.18, 0.62, 0.80, -0.62, 0.80], col)
			c.draw_circle(at + Vector2(0, 0.24) * r, r * 0.14, hole)
			_poly(c, at, r, [-0.07, 0.28, 0.07, 0.28, 0.07, 0.56, -0.07, 0.56], hole)
		"tick":
			_path(c, at, r, [-0.72, 0.04, -0.20, 0.56, 0.76, -0.58], col, w * 1.9)
		"flame":
			_poly(c, at, r, [0.06, -0.96, 0.56, -0.20, 0.66, 0.30, 0.40, 0.76, 0, 0.92, -0.40, 0.76, -0.66, 0.30, -0.52, -0.14, -0.26, 0.10, -0.24, -0.42], col)
			_poly(c, at, r, [0.04, 0.00, 0.30, 0.38, 0.20, 0.68, 0, 0.78, -0.22, 0.66, -0.26, 0.36], hole)
		"scream":
			c.draw_circle(at + Vector2(-0.34, 0) * r, r * 0.52, col)
			_poly(c, at, r, [-0.24, -0.08, 0.24, -0.30, 0.24, 0.42, -0.24, 0.22], hole)
			for q: float in [0.50, 0.78]:
				c.draw_arc(at + Vector2(-0.10, 0) * r, r * (q + 0.24), -0.62, 0.62, 18, col, w)
		"wing":
			_poly(c, at, r, [-0.10, 0.66, -0.96, -0.30, -0.60, -0.36, -0.50, -0.70, -0.24, -0.46, 0, -0.86, 0.24, -0.46, 0.50, -0.70, 0.60, -0.36, 0.96, -0.30, 0.10, 0.66], col)
			c.draw_circle(at + Vector2(0, 0.06) * r, r * 0.17, hole)
		"car":
			_poly(c, at, r, [-0.60, -0.10, -0.40, -0.52, 0.40, -0.52, 0.60, -0.10], col)
			_poly(c, at, r, [-0.92, -0.04, 0.92, -0.04, 0.96, 0.40, -0.96, 0.40], col)
			for x: float in [-0.56, 0.56]:
				c.draw_circle(at + Vector2(x, 0.42) * r, r * 0.25, hole)
				c.draw_circle(at + Vector2(x, 0.42) * r, r * 0.17, col)
		"clock":
			c.draw_arc(at, r * 0.82, 0, TAU, 48, col, w)
			_path(c, at, r, [0, -0.48, 0, 0.04, 0.34, 0.26], col, w)
		"crown":
			_poly(c, at, r, [-0.88, -0.52, -0.40, 0.02, 0, -0.74, 0.40, 0.02, 0.88, -0.52, 0.68, 0.44, -0.68, 0.44], col)
			_poly(c, at, r, [-0.68, 0.54, 0.68, 0.54, 0.68, 0.76, -0.68, 0.76], col)
		"tent":
			_poly(c, at, r, [0, -0.82, 0.96, 0.72, -0.96, 0.72], col)
			_poly(c, at, r, [0, -0.10, 0.36, 0.72, -0.36, 0.72], hole)
		"arrows":
			for q: float in [-0.62, 0.0, 0.62]:
				_path(c, at, r, [-0.30 + q, -0.55, 0.16 + q, 0, -0.30 + q, 0.55], col, w * 1.2)
		"worm":
			_path(c, at, r, [-0.10, 0.86, -0.34, 0.40, -0.10, -0.02, 0.10, -0.30], col, w * 3.4)
			_poly(c, at, r, [0.02, -0.34, 0.06, -0.92, 0.32, -0.52, 0.78, -0.66, 0.52, -0.28, 0.80, 0.02, 0.34, -0.06], col)
			_path(c, at, r, [-0.86, 0.88, 0.70, 0.88], col, w * 0.8)
		"eye":
			_poly(c, at, r, [-0.96, 0, -0.50, -0.44, 0, -0.58, 0.50, -0.44, 0.96, 0, 0.50, 0.44, 0, 0.58, -0.50, 0.44], col)
			c.draw_circle(at, r * 0.34, hole)
			c.draw_circle(at, r * 0.16, col)


func _star(c: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 10:
		p.append(at + Vector2.from_angle(-PI * 0.5 + PI * i / 5.0) * r * (1.0 if i % 2 == 0 else 0.42))
	c.draw_colored_polygon(p, col)
