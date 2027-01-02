class_name Menu
extends Control
## Title, pause, settings, help and the end-of-run page.

var game: Node
var _page: Control
var _shade: ColorRect
var _mode := ""
var _from := 1
var _home := "title"


func setup(g: Node) -> void:
	game = g
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_shade = ColorRect.new()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_page = Control.new()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page)
	add_to_group("pages")


func _open(mode: String, dark: float) -> void:
	_mode = mode
	UI.let_go(_page)
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	_shade.color = Color(0.015, 0.018, 0.035, dark)
	show()
	Input.emulate_mouse_from_touch = true
	(func(): UI.focus_at(_page, 0)).call_deferred()


func _shut() -> void:
	UI.let_go(self)
	hide()
	_mode = ""


func _btn(text: String, what: Callable, accent := UI.AMBER, strong := false, w := 330, h := 76, size := 30) -> Button:
	var b := UI.button(text, size, accent, strong)
	b.custom_minimum_size = Vector2(w, h)
	b.pressed.connect(func():
		game.sfx.play("tap")
		what.call())
	return b


func _input(e: InputEvent) -> void:
	if not visible:
		return
	if _mode == "pause" and (e.is_action_pressed("menu") or e.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_resume()
	elif _mode in ["settings", "help"] and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Settings.save()
		_back(_home)


# ---------------------------------------------------------------- title

func show_title() -> void:
	_open("title", 0.0)
	var pr: Progress = game.progress
	var fade := TextureRect.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.012, 0.014, 0.03, 0.90))
	gr.set_color(1, Color(0.012, 0.014, 0.03, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill_to = Vector2(1, 0)
	fade.texture = gt
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.anchor_right = 0.66
	fade.offset_right = 0
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(fade)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	v.offset_left = maxf(84.0, Settings.edges.x + 36.0)
	v.offset_right = v.offset_left + 540.0
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	_page.add_child(v)
	var t1 := UI.label("IRON YARD", 92, UI.TEXT, UI.head)
	t1.add_theme_constant_override("line_spacing", -20)
	v.add_child(t1)
	var t2 := UI.label("HORDE", 62, UI.AMBER, UI.head)
	v.add_child(t2)
	var sub := "Take the mission. Run for the Yard. Go again."
	if pr.best_wave > 0:
		sub = "Level %d    Best wave %d    %s kills" % [pr.level, pr.best_wave, UI.n(pr.kills)]
	v.add_child(UI.label(sub, 25, Color(0.86, 0.88, 0.97), UI.bold))
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	v.add_child(gap)
	# Go on where you were, or pick another wave to start from
	var starts := pr.starts()
	var kept := int(pr.kept_run.get("wave", 0))
	_from = kept if kept > 0 else starts[-1]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var play := _btn("PLAY", func():
		_shut()
		if not game.touch:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if _from == kept:
			game.continue_run()
		else:
			game.start_run(_from), UI.AMBER, true, 380 if kept > 0 else 330, 88, 31 if kept > 0 else 38)
	row.add_child(play)
	if kept > 0:
		var less := _btn("-", func(): pass, UI.CYAN, false, 74, 88, 34)
		var more := _btn("+", func(): pass, UI.CYAN, false, 74, 88, 34)
		var step := func(d: int):
			var i := clampi(starts.find(_from) + d, 0, starts.size() - 1)
			_from = starts[i]
			play.text = ("CONTINUE   WAVE %d" if _from == kept else "START AT WAVE %d") % _from
			less.disabled = i == 0
			more.disabled = i == starts.size() - 1
		less.pressed.connect(func(): step.call(-1))
		more.pressed.connect(func(): step.call(1))
		if starts.size() > 1:
			row.add_child(less)
			row.add_child(more)
		step.call(0)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	v.add_child(row2)
	row2.add_child(_btn("HOW TO PLAY", func(): show_help("title"), UI.CYAN, false, 236, 66, 24))
	row2.add_child(_btn("SETTINGS", func(): show_settings("title"), UI.CYAN, false, 200, 66, 24))


# ---------------------------------------------------------------- pause and results

func _column(title: String, w := 420) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.LINE, 2, 10, 26))
	p.custom_minimum_size.x = w
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	if title != "":
		v.add_child(UI.label(title, 42, UI.AMBER, UI.head, HORIZONTAL_ALIGNMENT_CENTER))
	return v


func show_pause() -> void:
	_open("pause", 0.62)
	var v := _column("PAUSED")
	v.add_child(_btn("RESUME", _resume, UI.AMBER, true))
	v.add_child(_btn("SETTINGS", func(): show_settings("pause"), UI.CYAN))
	v.add_child(_btn("HOW TO PLAY", func(): show_help("pause"), UI.CYAN))
	v.add_child(_btn("LEAVE THE RUN", func():
		game.progress.save()
		get_tree().paused = false
		_shut()
		game.title(), UI.RED))


func _resume() -> void:
	_shut()
	game.resume()


func show_results() -> void:
	_open("results", 0.72)
	var r: Dictionary = game.run
	var pr: Progress = game.progress
	var v := _column("OVERRUN", 620)
	var who: String = {"walker": "A walker", "runner": "A runner", "bloater": "A bloater", "brute": "A brute", "skitter": "A skitter", "screamer": "A screamer", "burrower": "A burrower", "harbinger": "The Harbinger", "stalker": "A stalker", "drifter": "A drifter", "matriarch": "The Matriarch", "colossus": "The Colossus",
		"plasma": "Alien plasma", "blast": "An explosion", "meteor": "A meteor", "burn": "The fire", "arc": "Lightning", "slam": "A ground slam", "titan": "The Titan", "fire": "The fire"}.get(r.by, str(r.by).capitalize())
	v.add_child(UI.label("%s got you on wave %d" % [who, game.wave], 28, UI.TEXT, UI.bold, HORIZONTAL_ALIGNMENT_CENTER))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 4)
	v.add_child(g)
	for s: Array in [["Kills", UI.n(r.kills)], ["Headshots", UI.n(r.heads)], ["Best streak", str(game.streaks.best)], ["Bosses", str(r.bosses)], ["Scrap earned", UI.n(r.scrap)], ["Side jobs", str(int(r.get("jobs", 0)))], ["People saved", str(int(r.get("rescued", 0)))], ["Alien cores", str(r.cores)], ["XP earned", UI.n(r.xp)], ["Level", "%d%s" % [pr.level, "  (+%d)" % r.levels if r.levels > 0 else ""]]]:
		var h := HBoxContainer.new()
		h.custom_minimum_size.x = 264
		var l := UI.label(s[0], 25, UI.DIM, UI.bold)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(UI.label(s[1], 27, UI.TEXT, UI.head))
		g.add_child(h)
	v.add_child(UI.label("Everything you earned is yours to keep", 23, UI.GREEN, UI.body, HORIZONTAL_ALIGNMENT_CENTER))
	var from: int = game.wave
	v.add_child(_btn("BACK TO THE YARD   WAVE %d" % from, func():
		_shut()
		if not game.touch:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		game.start_run(from), UI.AMBER, true, 420, 78, 28))
	v.add_child(_btn("TITLE", func():
		_shut()
		game.title(), UI.CYAN, false, 420, 60, 24))


# ---------------------------------------------------------------- help

func show_help(back: String) -> void:
	_open("help", 0.78)
	_home = back
	var v := _column("HOW IT WORKS", clampi(int(size.x - Settings.edges.x - Settings.edges.z) - 130, 720, 1220))
	for s: Array in [["1", "Every wave is a different mission. The sign over the gate says which, and the marker shows where."], ["2", "Side jobs pay extra. Green pods hold ammo and health, glowing icons are power-ups. Elites and bosses drop special guns: walk over them."], ["3", "Rescue: stand in the green ring, then lead the survivors through any gate, all at once or group by group. If one falls, stand next to them."],
			["4", "When the job is done, run. Everything left comes after you. Behind the shield you are safe, and the game saves itself."], ["5", "Scrap buys weapons, gear and buildings for your base: wall guns, medics, a gunsmith, a truck, a robot dog. Ability points buy skills."], ["6", "Kills in a row earn Deep Freeze, airstrikes, a helicopter and more. Dying ends the streak."],
			["7", "Run and tap CROUCH to slide them off their feet. Jump at a van or a container to climb it. Tap RELOAD again in the blue part of the ring to be done at once. KNIFE whoever is down."]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		h.add_child(UI.label(s[0], 32, UI.AMBER, UI.head))
		var l := UI.label(s[1], 25, UI.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		v.add_child(h)
	var keys := "Left thumb moves, push it to the edge to run. Right thumb looks. Slide a finger off FIRE to aim while shooting."
	if Settings.pad:
		keys = "Left stick moves, click it to run. RT fires, LT aims. A jump   B crouch   X reload   Y swap   RB grenade   LB turret   right stick click knife   D-pad streaks"
	elif not game.touch:
		keys = "WASD move   SHIFT run   SPACE jump   C crouch   R reload   Q swap   V knife   G grenade   F streak   T turret"
	if Settings.js("!!window.horde && horde.homeScreen()"):
		keys += " For the full screen, open the Share menu and choose Add to Home Screen."
	var k := UI.label(keys, 23, UI.CYAN)
	k.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(k)
	v.add_child(_btn("GOT IT", func(): _back(back), UI.AMBER, true, 300, 70, 28))


func _back(to: String) -> void:
	if to == "title":
		show_title()
	else:
		show_pause()


# ---------------------------------------------------------------- settings

func show_settings(back: String) -> void:
	_open("settings", 0.78)
	_home = back
	var v := _column("SETTINGS", 940)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 36)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	# In the order people expect them; "automatic" kept its old number so that old settings still mean the same
	var order := [0, 1, 2, 4, 3]
	g.add_child(_choice("Graphics", ["Low", "Medium", "High", "Ultra", "Auto"], order.find(Settings.quality), func(i):
		Settings.quality = order[i]
		game.detail_changed()))
	g.add_child(_slider("Field of view", 60, 96, 1, Settings.fov, func(x): Settings.fov = x))
	g.add_child(_slider("Look speed", 0.3, 2.5, 0.05, Settings.look_sens, func(x): Settings.look_sens = x))
	g.add_child(_slider("Aiming speed", 0.3, 1.5, 0.05, Settings.aim_sens, func(x): Settings.aim_sens = x))
	g.add_child(_slider("Sound", 0, 1, 0.05, Settings.volume, func(x):
		Settings.volume = x
		game.sfx.apply_volume()))
	g.add_child(_slider("Music", 0, 1, 0.05, Settings.music, func(x): Settings.music = x))
	g.add_child(_slider("Screen shake", 0, 1, 0.1, Settings.shake, func(x): Settings.shake = x))
	g.add_child(_toggle("Aim assist", Settings.aim_assist, func(x): Settings.aim_assist = x))
	g.add_child(_toggle("Fire by itself on target", Settings.auto_fire, func(x): Settings.auto_fire = x))
	g.add_child(_toggle("Damage numbers", Settings.numbers, func(x): Settings.numbers = x))
	g.add_child(_toggle("Hints", Settings.hints, func(x): Settings.hints = x))
	g.add_child(_toggle("Slow motion on big moments", Settings.slowmo, func(x): Settings.slowmo = x))
	g.add_child(_toggle("Invert look up and down", Settings.invert_y, func(x): Settings.invert_y = x))
	if Settings.js("!!window.horde && horde.canFull()"):
		g.add_child(_toggle("Full screen", bool(Settings.js("horde.isFull()")), func(x): Settings.js("horde.full(%s)" % ("true" if x else "false"))))
	if back == "title" and (game.progress.level > 1 or game.progress.kills > 0):
		g.add_child(_erase())
	v.add_child(_btn("DONE", func():
		Settings.save()
		_back(back), UI.AMBER, true, 300, 68, 28))


## Back to level 1 with nothing. Two taps, so that it cannot happen by accident.
func _erase() -> Control:
	var h := _row("Erase my progress")
	var b := UI.button("ERASE", 23, UI.RED)
	b.custom_minimum_size = Vector2(150, 54)
	b.pressed.connect(func():
		if b.text == "ERASE":
			b.text = "SURE?"
			UI.skin(b, UI.RED, true)
			game.sfx.play("tap")
			return
		game.progress.wipe()
		game.progress = Progress.new()
		game.progress.save()
		game.base.refresh()
		game.truck.home()
		game.dog.home()
		game.trophies.refresh()
		game.player.refresh()
		game.sfx.play("lose", -2.0)
		show_title())
	h.add_child(b)
	return h


func _row(name_: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(420, 54)
	h.add_theme_constant_override("separation", 12)
	var l := UI.label(name_, 25, UI.TEXT, UI.bold)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


func _slider(name_: String, a: float, b: float, step: float, now: float, set_: Callable) -> Control:
	var h := _row(name_)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = step
	s.value = now
	s.custom_minimum_size = Vector2(210, 54)
	s.focus_mode = Control.FOCUS_ALL if Settings.pad else Control.FOCUS_NONE
	s.add_theme_stylebox_override("slider", UI.box(Color(0, 0, 0, 0.55), Color.TRANSPARENT, 0, 6, 6))
	s.add_theme_stylebox_override("grabber_area", UI.box(UI.AMBER, Color.TRANSPARENT, 0, 6, 6))
	s.add_theme_stylebox_override("grabber_area_highlight", UI.box(UI.AMBER, Color.TRANSPARENT, 0, 6, 6))
	var knob := _knob()
	for k in ["grabber", "grabber_highlight"]:
		s.add_theme_icon_override(k, knob)
	s.value_changed.connect(func(x): set_.call(x))
	s.drag_ended.connect(func(_c): Settings.save())
	h.add_child(s)
	return h


static var _knob_tex: Texture2D
func _knob() -> Texture2D:
	if _knob_tex == null:
		var im := Image.create(40, 40, false, Image.FORMAT_RGBA8)
		for y in 40:
			for x in 40:
				var d := Vector2(x - 19.5, y - 19.5).length()
				im.set_pixel(x, y, Color(1, 1, 1, clampf(18.5 - d, 0, 1)))
		_knob_tex = ImageTexture.create_from_image(im)
	return _knob_tex


func _toggle(name_: String, now: bool, set_: Callable) -> Control:
	var h := _row(name_)
	var b := UI.button("ON" if now else "OFF", 23, UI.GREEN if now else UI.DIM, now)
	b.custom_minimum_size = Vector2(104, 54)
	b.set_meta("on", now)
	b.pressed.connect(func():
		var on := not bool(b.get_meta("on"))
		b.set_meta("on", on)
		b.text = "ON" if on else "OFF"
		UI.skin(b, UI.GREEN if on else UI.DIM, on)
		game.sfx.play("tap")
		set_.call(on)
		Settings.save())
	h.add_child(b)
	return h


func _choice(name_: String, names: Array, now: int, set_: Callable) -> Control:
	var h := _row(name_)
	var b := UI.button(names[now], 23, UI.CYAN)
	b.custom_minimum_size = Vector2(150, 54)
	b.set_meta("i", now)
	b.pressed.connect(func():
		var i := (int(b.get_meta("i")) + 1) % names.size()
		b.set_meta("i", i)
		b.text = names[i]
		game.sfx.play("tap")
		set_.call(i)
		Settings.save())
	h.add_child(b)
	return h
