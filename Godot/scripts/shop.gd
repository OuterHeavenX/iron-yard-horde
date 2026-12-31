class_name Shop
extends Control
## The Yard's three counters: weapons, gear and skills.

var game: Node
var tab := "armory"
var picked := "rifle"
var skill := "deadeye"
var _bar: HBoxContainer
var _purse: HBoxContainer
var _page: Control
var _frame: MarginContainer


func setup(g: Node) -> void:
	game = g
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("pages")
	hide()
	var bg := Panel.new()
	bg.add_theme_stylebox_override("panel", UI.box(Color(0.030, 0.034, 0.056, 0.90)))
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	_frame = m
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	m.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 10)
	top.add_child(_bar)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	_purse = HBoxContainer.new()
	_purse.add_theme_constant_override("separation", 22)
	top.add_child(_purse)
	var x := UI.button("DONE", 26, UI.CYAN, true)
	x.custom_minimum_size = Vector2(132, 62)
	x.pressed.connect(close)
	top.add_child(x)
	_page = Control.new()
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_page)


func open(t: String) -> void:
	tab = t
	if not game.progress.weapons.has(picked):
		picked = game.progress.loadout[0]
	show()
	var e := Settings.edges
	for q: Array in [["left", maxf(58.0, e.x + 14.0)], ["right", maxf(58.0, e.z + 14.0)], ["top", 22.0 + e.y], ["bottom", 22.0 + e.w * 0.5]]:
		_frame.add_theme_constant_override("margin_" + str(q[0]), int(q[1]))
	Input.emulate_mouse_from_touch = true
	game.sfx.play("tap")
	refresh()
	UI.focus_at(self, ["armory", "gear", "skills"].find(tab))


func close() -> void:
	if not visible:
		return
	hide()
	Input.emulate_mouse_from_touch = false
	game.progress.save()
	game.shop_closed()


func _input(e: InputEvent) -> void:
	if visible and (e.is_action_pressed("menu") or e.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()


func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _say(sound: String) -> void:
	game.sfx.play(sound, 0.0, 0.0)


func refresh() -> void:
	var at := UI.focus_index(self)
	_build()
	if at >= 0:
		UI.focus_at(self, at)


func _build() -> void:
	var pr: Progress = game.progress
	_clear(_bar)
	for t: Array in [["armory", "ARMORY", UI.AMBER], ["gear", "GEAR", UI.AMBER], ["skills", "SKILLS", UI.GREEN]]:
		var b := UI.button(t[1] + ("  (%d)" % pr.ap if t[0] == "skills" and pr.ap > 0 else ""), 27, t[2], tab == t[0])
		b.custom_minimum_size = Vector2(178, 62)
		b.pressed.connect(func():
			tab = t[0]
			_say("tap")
			refresh())
		_bar.add_child(b)
	_clear(_purse)
	for it: Array in [["scrap", UI.n(pr.scrap), UI.AMBER], ["core", UI.n(pr.cores), UI.VIOLET]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		h.add_child(_glyph(it[0], it[2], 30))
		h.add_child(UI.label(it[1], 30, UI.TEXT, UI.head))
		_purse.add_child(h)
	_clear(_page)
	match tab:
		"armory": _armory()
		"gear": _gear()
		"skills": _skills()


func _glyph(kind: String, color: Color, px: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): UI.icon(c, kind, c.size * 0.5, px * 0.42, color))
	return c


func _card(pad := 16, line := UI.LINE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.PANEL, line, 2, 8, pad))
	return p


# ---------------------------------------------------------------- armory

func _armory() -> void:
	var pr: Progress = game.progress
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 18)
	_page.add_child(row)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.x = 372
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	row.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	sc.add_child(list)
	for id: String in Arsenal.ORDER:
		var w: Dictionary = Arsenal.LIST[id]
		var own: bool = pr.weapons.has(id)
		var b := UI.button("", 24, UI.AMBER if own else Color(0.6, 0.64, 0.8), false)
		b.custom_minimum_size = Vector2(0, 66)
		if picked == id:
			b.add_theme_stylebox_override("normal", UI.box(Color(UI.AMBER, 0.20), UI.AMBER, 2, 6, 12))
		b.pressed.connect(func():
			picked = id
			_say("tap")
			refresh())
		var pic := TextureRect.new()
		pic.texture = load("res://assets/ui/%s.png" % id)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		pic.offset_left = 8
		pic.offset_right = 118
		pic.modulate = Color(1.9, 1.85, 1.85) if own else Color(0.95, 1.0, 1.25)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
		var name_ := UI.label(w.name, 24, UI.TEXT if own else UI.DIM, UI.head)
		name_.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		name_.offset_left = 128
		name_.offset_bottom = -26
		b.add_child(name_)
		var state := ""
		var col := UI.DIM
		if own:
			state = "LEVEL %d" % int(pr.weapons[id].level)
			if id == "pistol":
				state += "   ALWAYS CARRIED"
			elif pr.loadout.has(id):
				state += "   CARRIED"
				col = UI.GREEN
		elif pr.level < int(w.level):
			state = "UNLOCKS AT LEVEL %d" % int(w.level)
		else:
			state = "%s SCRAP%s" % [UI.n(w.cost), "  +  %d CORES" % int(w.cores) if w.has("cores") else ""]
			col = UI.AMBER
		var s := UI.label(state, 19, col, UI.bold)
		s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		s.offset_left = 128
		s.offset_top = 32
		b.add_child(s)
		list.add_child(b)
	# the chosen weapon
	var id := picked
	var w: Dictionary = Arsenal.LIST[id]
	var own: bool = pr.weapons.has(id)
	var level := int(pr.weapons[id].level) if own else 1
	var now := Arsenal.tuned(id, level, pr.mods)
	var after := Arsenal.tuned(id, mini(level + 1, Arsenal.MAX_LEVEL), pr.mods)
	var card := _card(18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	head.add_child(UI.label(w.name, 38, UI.TEXT, UI.head))
	if own:
		head.add_child(_pips(level, Arsenal.MAX_LEVEL, UI.AMBER))
	var pic := TextureRect.new()
	pic.texture = load("res://assets/ui/%s.png" % id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.custom_minimum_size.y = 120
	pic.modulate = Color(1.45, 1.42, 1.42)
	v.add_child(pic)
	var about := UI.label(w.about, 23, UI.DIM)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(about)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 6)
	v.add_child(g)
	var dmg := func(q: Dictionary) -> float: return q.damage * q.pellets
	for s: Array in [["DAMAGE", dmg.call(now), dmg.call(after), 320.0], ["SHOTS A SECOND", 1.0 / now.interval, 1.0 / after.interval, 16.0], ["MAGAZINE", now.mag, after.mag, 110.0], ["RELOAD", now.reload, after.reload, 4.0]]:
		g.add_child(_stat(s[0], s[1], s[2] if own and level < Arsenal.MAX_LEVEL else s[1], s[3]))
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 10)
	v.add_child(act)
	if not own:
		var ok: bool = pr.level >= int(w.level) and pr.scrap >= int(w.cost) and pr.cores >= int(w.get("cores", 0))
		var b := UI.button("BUY   %s SCRAP%s" % [UI.n(w.cost), " + %d CORES" % int(w.cores) if w.has("cores") else ""] if pr.level >= int(w.level) else "REACH LEVEL %d" % int(w.level), 26, UI.AMBER, ok)
		b.disabled = not ok
		b.custom_minimum_size.y = 66
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): _buy(id))
		act.add_child(b)
		return
	if level < Arsenal.MAX_LEVEL:
		var cost := Arsenal.upgrade_cost(id, level)
		var ok: bool = pr.scrap >= cost
		var b := UI.button("UPGRADE   %s" % UI.n(cost), 26, UI.AMBER, ok)
		b.disabled = not ok
		b.custom_minimum_size.y = 66
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			pr.scrap -= cost
			pr.weapons[id].level = level + 1
			_done("buy"))
		act.add_child(b)
	if id != "pistol":
		for i in 2:
			var here: bool = pr.loadout[i] == id
			var b := UI.button("SLOT %d" % (i + 1), 24, UI.GREEN, here)
			b.custom_minimum_size = Vector2(126, 66)
			b.pressed.connect(func(): _equip(id, i))
			act.add_child(b)
	var els := HBoxContainer.new()
	els.add_theme_constant_override("separation", 10)
	v.add_child(els)
	var has := str(pr.weapons[id].element)
	if id in ["arc", "launcher"]:
		return
	for e: String in Arsenal.ELEMENTS:
		var d: Dictionary = Arsenal.ELEMENTS[e]
		var on := has == e
		var b := UI.button("%s%s" % [d.name, "" if on else "   %d" % int(d.cores)], 22, d.color, on)
		b.custom_minimum_size.y = 56
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = not on and pr.cores < int(d.cores)
		b.tooltip_text = d.about
		b.pressed.connect(func():
			if on:
				return
			pr.cores -= int(d.cores)
			pr.weapons[id].element = e
			_done("skill"))
		if not b.disabled and not on:
			b.icon = null
		els.add_child(b)
	if has != "":
		v.add_child(UI.label(Arsenal.ELEMENTS[has].about, 21, Arsenal.ELEMENTS[has].color))
	else:
		v.add_child(UI.label("Fit one with alien cores: fire burns, cryo slows, shock jumps", 21, UI.DIM))


func _stat(name_: String, a: float, b: float, most: float) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := UI.label(name_, 20, UI.DIM, UI.bold)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var f := func(q: float) -> String: return str(snappedf(q, 0.1)) if q < 20.0 else str(int(round(q)))
	h.add_child(UI.label(f.call(a) + ("  >  " + f.call(b) if absf(a - b) > 0.02 else ""), 21, UI.TEXT if absf(a - b) < 0.02 else UI.GREEN, UI.bold))
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 9)
	c.draw.connect(func():
		UI.bar(c, Rect2(Vector2.ZERO, c.size), maxf(a, b) / most, Color(UI.GREEN, 0.7), Color(0, 0, 0, 0.5), 4.0)
		UI.bar(c, Rect2(Vector2.ZERO, c.size), minf(a, b) / most, UI.AMBER, Color.TRANSPARENT, 4.0))
	v.add_child(c)
	return v


func _pips(n: int, most: int, color: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(most * 17, 34)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		for i in most:
			c.draw_rect(Rect2(i * 17, c.size.y * 0.5 - 6, 13, 12), color if i < n else Color(1, 1, 1, 0.13)))
	return c


func _buy(id: String) -> void:
	var pr: Progress = game.progress
	var w: Dictionary = Arsenal.LIST[id]
	pr.scrap -= int(w.cost)
	pr.cores -= int(w.get("cores", 0))
	pr.weapons[id] = {"level": 1, "element": ""}
	if pr.loadout[1] == "":
		pr.loadout[1] = id
	_done("buy")


func _equip(id: String, i: int) -> void:
	var pr: Progress = game.progress
	var other := 1 - i
	if pr.loadout[i] == id:
		if i == 1:
			pr.loadout[1] = ""
		_done("tap")
		return
	if pr.loadout[other] == id:
		pr.loadout[other] = pr.loadout[i]
	pr.loadout[i] = id
	if pr.loadout[0] == "":
		pr.loadout[0] = id
		pr.loadout[1] = ""
	_done("tap")


func _done(sound: String) -> void:
	game.progress.recalc()
	game.progress.save()
	_say(sound)
	refresh()


# ---------------------------------------------------------------- gear

## Which of the three makes a piece shows: Mk 1-2 scavenged, 3-4 army issue, 5 prototype.
static func make_of(r: int) -> int:
	return 1 if r <= 2 else (2 if r <= 4 else 3)


## On the left you, wearing what you own. On the right the five pieces and what the next step does.
func _gear() -> void:
	var pr: Progress = game.progress
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 18)
	_page.add_child(row)
	var stand := _card(0)
	stand.custom_minimum_size.x = 340
	row.add_child(stand)
	var you := Control.new()
	you.clip_contents = true
	stand.add_child(you)
	var back := TextureRect.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.16, 0.20, 0.34, 0.9))
	gr.set_color(1, Color(0.03, 0.035, 0.06, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.42)
	gt.fill_to = Vector2(1.0, 0.95)
	back.texture = gt
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	you.add_child(back)
	var worn := ["base"]
	for id: String in ["pack", "boots", "vest", "gloves", "helmet"]:
		if pr.gear_rank(id) > 0:
			worn.append("%s_%d" % [id, make_of(pr.gear_rank(id))])
	for w: String in worn:
		var t := TextureRect.new()
		t.texture = load("res://assets/ui/gear/%s.png" % w)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		t.offset_top = 10
		t.offset_bottom = -10
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		you.add_child(t)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 9)
	row.add_child(list)
	for id: String in Progress.GEAR:
		var d: Array = Progress.GEAR[id]
		var r := pr.gear_rank(id)
		var full := r >= Progress.GEAR_MAX
		var card := _card(10, Color(UI.AMBER, 0.6) if r > 0 else UI.LINE)
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		list.add_child(card)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		card.add_child(h)
		# what the next step will look like
		var pic := TextureRect.new()
		pic.texture = load("res://assets/ui/gear/%s_%d_icon.png" % [id, make_of(mini(r + 1, Progress.GEAR_MAX))])
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(128, 78)
		pic.modulate = Color.WHITE if r > 0 else Color(0.62, 0.66, 0.80)
		h.add_child(pic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		h.add_child(v)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 14)
		v.add_child(top)
		top.add_child(UI.label(d[0], 27, UI.TEXT, UI.head))
		top.add_child(_pips(r, Progress.GEAR_MAX, UI.AMBER))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		v.add_child(line)
		if r > 0:
			line.add_child(UI.label((d[1] as String) % (int(d[2]) * r), 22, UI.TEXT))
		if not full:
			var nx := UI.label("Next: " + ((d[1] as String) % (int(d[2]) * (r + 1)) if r == 0 else (d[1] as String).get_slice(" ", 0) % (int(d[2]) * (r + 1))), 22, UI.GREEN)
			nx.clip_text = true
			nx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(nx)
		if full:
			var done := UI.label("FULLY\nUPGRADED", 21, UI.GREEN, UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
			done.custom_minimum_size.x = 236
			h.add_child(done)
			continue
		var cost: int = Progress.GEAR_COST[r]
		var ok: bool = pr.scrap >= cost
		var b := UI.button("%s  %s" % ["FIT" if r == 0 else "UPGRADE", UI.n(cost)], 24, UI.AMBER, ok)
		b.disabled = not ok
		b.custom_minimum_size = Vector2(236, 62)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func():
			pr.scrap -= cost
			pr.gear[id] = r + 1
			_done("buy"))
		h.add_child(b)


# ---------------------------------------------------------------- skills

func _skills() -> void:
	var pr: Progress = game.progress
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 12)
	_page.add_child(v)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	v.add_child(cols)
	var tint := {"ASSAULT": Color(1.0, 0.50, 0.36), "SURVIVOR": UI.GREEN, "ENGINEER": UI.CYAN}
	for br: String in ["ASSAULT", "SURVIVOR", "ENGINEER"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		cols.add_child(col)
		col.add_child(UI.label(br, 25, tint[br], UI.head))
		for id: String in Progress.SKILLS:
			var d: Array = Progress.SKILLS[id]
			if d[1] != br:
				continue
			var r := pr.rank(id)
			var b := UI.button("", 22, tint[br], false)
			b.custom_minimum_size.y = 58
			b.size_flags_vertical = Control.SIZE_EXPAND_FILL
			if skill == id:
				b.add_theme_stylebox_override("normal", UI.box(Color(tint[br], 0.24), tint[br], 2, 6, 10))
			elif r == 0:
				b.add_theme_stylebox_override("normal", UI.box(Color(0.08, 0.088, 0.13, 0.95), Color(tint[br], 0.18), 2, 6, 10))
			b.pressed.connect(func():
				skill = id
				_say("tap")
				refresh())
			var n := UI.label(d[0], 22, UI.TEXT if r > 0 or pr.can_learn(id) else UI.DIM, UI.head)
			n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			n.offset_left = 14
			b.add_child(n)
			var p := _pips(r, int(d[2]), tint[br])
			p.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
			p.offset_left = -int(d[2]) * 17 - 8
			b.add_child(p)
			col.add_child(b)
	var d: Array = Progress.SKILLS[skill]
	var r := pr.rank(skill)
	var card := _card(14, Color(tint[d[1]], 0.6))
	v.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	card.add_child(h)
	var tx := VBoxContainer.new()
	tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tx)
	tx.add_child(UI.label(d[0], 28, tint[d[1]], UI.head))
	var line := ""
	if r > 0:
		line = "Now: " + (d[3] as String) % pr.value(skill)
	if r < int(d[2]):
		line += ("     Next: " if r > 0 else "") + (d[3] as String) % pr.value(skill, r + 1)
	tx.add_child(UI.label(line, 23, UI.TEXT))
	if skill == "turret":
		tx.add_child(UI.label("Press LB outside the walls" if Settings.pad else ("Uses the round button on the left" if game.touch else "Press T outside the walls"), 20, UI.DIM))
	h.add_child(UI.label("%d AP" % pr.ap, 34, UI.GREEN if pr.ap > 0 else UI.DIM, UI.head))
	var full := r >= int(d[2])
	var b := UI.button("MASTERED" if full else "LEARN", 28, UI.GREEN, pr.can_learn(skill))
	b.disabled = not pr.can_learn(skill)
	b.custom_minimum_size = Vector2(190, 72)
	b.pressed.connect(func():
		if pr.learn(skill):
			_say("skill")
			refresh())
	h.add_child(b)
