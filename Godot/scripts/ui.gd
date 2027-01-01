class_name UI
extends RefCounted
## Fonts, colours and small helpers shared by the HUD, the shop and the menus.

const INK := Color(0.035, 0.040, 0.065)
const PANEL := Color(0.055, 0.062, 0.098, 0.94)
const RAISED := Color(0.105, 0.115, 0.170, 0.96)
const LINE := Color(0.62, 0.70, 0.95, 0.20)
const TEXT := Color(0.94, 0.95, 1.0)
const DIM := Color(0.66, 0.70, 0.84)
const AMBER := Color(1.0, 0.70, 0.26)
const CYAN := Color(0.30, 0.88, 1.0)
const VIOLET := Color(0.80, 0.42, 1.0)
const RED := Color(1.0, 0.30, 0.24)
const GREEN := Color(0.50, 1.0, 0.58)

static var head: Font = preload("res://assets/fonts/ChakraPetch-Bold.woff2")
static var semi: Font = preload("res://assets/fonts/ChakraPetch-SemiBold.woff2")
static var body: Font = preload("res://assets/fonts/BarlowCondensed-Medium.woff2")
static var bold: Font = preload("res://assets/fonts/BarlowCondensed-SemiBold.woff2")


static func box(fill: Color, line := Color.TRANSPARENT, width := 0, radius := 6, pad := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = line
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s


static func label(text: String, size: int, color := TEXT, font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font if font else body)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, size := 26, accent := AMBER, strong := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL if Settings.pad else Control.FOCUS_NONE
	b.add_theme_font_override("font", head)
	b.add_theme_font_size_override("font_size", size)
	skin(b, accent, strong)
	return b


# ---- moving through menus with a controller

static func _buttons(root: Node) -> Array:
	return root.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled)


## Which button of this page has the controller's focus, counted from the top.
static func focus_index(root: Node) -> int:
	return _buttons(root).find_custom(func(b): return b.has_focus())


static func focus_at(root: Node, i: int) -> void:
	if not Settings.pad:
		return
	var all := _buttons(root)
	if not all.is_empty():
		all[clampi(i, 0, all.size() - 1)].grab_focus()


## A finger may still rest on a button of a page that is going away, and the engine would take that for a press.
static func let_go(page: Node) -> void:
	for b: BaseButton in page.find_children("*", "BaseButton", true, false):
		if not b.disabled:
			b.disabled = true
			b.set_deferred("disabled", false)


## A controller was picked up or put down: make every button on screen reachable, or not.
static func pad_changed() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for page: Node in tree.get_nodes_in_group("pages"):
		for b: Control in page.find_children("*", "BaseButton", true, false) + page.find_children("*", "Slider", true, false):
			b.focus_mode = Control.FOCUS_ALL if Settings.pad else Control.FOCUS_NONE
		if (page as Control).is_visible_in_tree():
			focus_at(page, 0)


static func skin(b: Button, accent := AMBER, strong := false) -> void:
	var ring := box(Color.TRANSPARENT, Color.WHITE, 4, 9)
	ring.draw_center = false
	ring.set_expand_margin_all(4)
	b.add_theme_stylebox_override("focus", ring)
	if strong:
		b.add_theme_stylebox_override("normal", box(accent, accent.lightened(0.25), 2, 6, 14))
		b.add_theme_stylebox_override("hover", box(accent.lightened(0.12), Color.WHITE, 2, 6, 14))
		b.add_theme_stylebox_override("pressed", box(accent.darkened(0.25), accent, 2, 6, 14))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, INK)
	else:
		b.add_theme_stylebox_override("normal", box(RAISED, Color(accent, 0.45), 2, 6, 12))
		b.add_theme_stylebox_override("hover", box(RAISED.lightened(0.07), accent, 2, 6, 12))
		b.add_theme_stylebox_override("pressed", box(Color(accent, 0.30), accent, 2, 6, 12))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, TEXT)
	b.add_theme_stylebox_override("disabled", box(Color(0.08, 0.085, 0.12, 0.85), Color(1, 1, 1, 0.08), 2, 6, 12))
	b.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.68))


static func n(v: int) -> String:
	var s := str(absi(v))
	var o := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			o += ","
		o += s[i]
	return ("-" if v < 0 else "") + o


# ---------------------------------------------------------------- drawing

static func write(c: CanvasItem, at: Vector2, text: String, size: int, color := TEXT, font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, shadow := true) -> void:
	var f := font if font else bold
	var w := 0.0
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		at.x -= w if align == HORIZONTAL_ALIGNMENT_RIGHT else w * 0.5
	if shadow:
		c.draw_string(f, at + Vector2(1.5, 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.65 * color.a))
	c.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func width(text: String, size: int, font: Font = null) -> float:
	return (font if font else bold).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


static func bar(c: CanvasItem, r: Rect2, k: float, color: Color, back := Color(0, 0, 0, 0.55), slant := 6.0) -> void:
	_slab(c, r, back, slant)
	k = clampf(k, 0.0, 1.0)
	if k > 0.004:
		_slab(c, Rect2(r.position + Vector2(2, 2), Vector2(maxf(3.0, (r.size.x - 4) * k), r.size.y - 4)), color, slant * (r.size.y - 4) / r.size.y)


static func _slab(c: CanvasItem, r: Rect2, color: Color, slant: float) -> void:
	slant = minf(slant, r.size.x * 0.4)
	c.draw_set_transform_matrix(_base * Transform2D(Vector2(1, 0), Vector2(-slant / maxf(r.size.y, 0.1), 1), r.position + Vector2(slant, 0)))
	block(c, Rect2(0, 0, r.size.x - slant, r.size.y), color)
	c.draw_set_transform_matrix(_base)


# ---- everything below comes from one sheet (Tools/draw_shapes.gd), so that it all goes out in a few draw calls

const SHEET := preload("res://assets/ui/shapes.png")
const ICONS := ["uav", "freeze", "strike", "sentry", "drive", "heli", "jugger", "gunship", "nuke", "scrap", "core", "relay", "nest", "person", "cell", "bolt", "bomb", "pod", "bag", "cross", "yard", "skull", "melee", "grenade", "bullet", "scope", "jump", "crouch", "reload", "swap", "pause",
	"hammer", "truck", "paw", "trophy", "medal", "gun", "wheel", "exit", "heart", "fist", "rocket", "s9", "lock", "tick", "flame", "scream", "wing", "car", "clock", "crown", "tent", "arrows", "worm", "eye"]
const RINGS := [0.028, 0.042, 0.062, 0.095, 0.14]
const WHITE := Rect2(1600, 832, 128, 128)

static var _spot := {}
static var _base := Transform2D.IDENTITY


## Move what is drawn next. Bars need to know about it, because they lean.
static func shift(c: CanvasItem, by := Vector2.ZERO) -> void:
	_base = Transform2D(0.0, by)
	c.draw_set_transform_matrix(_base)


static func icon(c: CanvasItem, kind: String, at: Vector2, r: float, col: Color) -> void:
	if _spot.is_empty():
		for i in ICONS.size():
			_spot[ICONS[i]] = Rect2(i % 10 * 192, i / 10 * 192 + (256 if i >= 40 else 0), 192, 192)
		_spot["turret"] = _spot["sentry"]
	var h := r * 96.0 / 78.0
	c.draw_texture_rect_region(SHEET, Rect2(at.x - h, at.y - h, h * 2.0, h * 2.0), _spot[kind], col)


static func dot(c: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	var h := r * 128.0 / 120.0
	c.draw_texture_rect_region(SHEET, Rect2(at.x - h, at.y - h, h * 2.0, h * 2.0), Rect2(0, 768, 256, 256), col)


## A circle's outline, w wide.
static func ring(c: CanvasItem, at: Vector2, r: float, w: float, col: Color) -> void:
	var k := w / (r + w * 0.5)
	var best := 0
	for i in range(1, RINGS.size()):
		if absf(RINGS[i] - k) < absf(RINGS[best] - k):
			best = i
	var h := (r + w * 0.5) * 128.0 / 120.0
	c.draw_texture_rect_region(SHEET, Rect2(at.x - h, at.y - h, h * 2.0, h * 2.0), Rect2((best + 1) * 256, 768, 256, 256), col)


static func block(c: CanvasItem, r: Rect2, col: Color) -> void:
	c.draw_texture_rect_region(SHEET, r, WHITE, col)


## A dark band behind words, fading out to the sides.
static func shade(c: CanvasItem, r: Rect2, col: Color) -> void:
	c.draw_texture_rect_region(SHEET, r, Rect2(1794, 832, 252, 128), col)


## A little arrowhead, pointing along d.
static func arrow(c: CanvasItem, tip: Vector2, d: Vector2, long: float, wide: float, col: Color) -> void:
	# Two leaning halves of a block
	for s: float in [-1.0, 1.0]:
		var n := Vector2(-d.y, d.x) * s
		c.draw_primitive(PackedVector2Array([tip, tip - d * long + n * wide, tip - d * long]), PackedColorArray([col, col, col]), PackedVector2Array([Vector2(0.81, 0.87), Vector2(0.81, 0.87), Vector2(0.81, 0.87)]), SHEET)
