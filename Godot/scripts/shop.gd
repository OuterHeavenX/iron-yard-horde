class_name Shop
extends Control
## The Yard's counters: weapons, gear, skills, the base and the trophies.

var game: Node
var tab := "armory"
var picked := "rifle"
var skill := "deadeye"
var plot := ""                     # the building you came to the counter of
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
	_bar.add_theme_constant_override("separation", 8)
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


const TABS := [["armory", "ARMORY", UI.AMBER], ["gear", "GEAR", UI.AMBER], ["skills", "SKILLS", UI.GREEN], ["base", "BASE", UI.CYAN], ["trophies", "TROPHIES", UI.VIOLET]]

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
	UI.focus_at(self, TABS.find_custom(func(t): return t[0] == tab))


func close() -> void:
	if not visible:
		return
	hide()
	if _view:                          # its textures are big: do not keep them while you fight
		_view.queue_free()
		_view = null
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
	# Five of them, as wide as this screen allows
	var room := size.x - 2.0 * 58.0 - Settings.edges.x - Settings.edges.z - 132.0 - 60.0 - 190.0
	var wide := clampf(room / TABS.size() - 8.0, 96.0, 172.0)
	for t: Array in TABS:
		var b := UI.button(t[1] + (" %d" % pr.ap if t[0] == "skills" and pr.ap > 0 else ""), int(26.0 * clampf(wide / 158.0, 0.68, 1.0)), t[2], tab == t[0])
		b.custom_minimum_size = Vector2(wide, 62)
		for st: String in ["normal", "hover", "pressed", "focus"]:
			var sb := b.get_theme_stylebox(st)
			if sb is StyleBoxFlat:
				sb.content_margin_left = 6.0
				sb.content_margin_right = 6.0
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
	if _view and _view.get_parent():
		_view.get_parent().remove_child(_view)
	_clear(_page)
	match tab:
		"armory": _armory()
		"gear": _gear()
		"skills": _skills()
		"base": _base()
		"trophies": _trophies()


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
	var item: Dictionary = pr.item(id) if own else {}
	var card := _card(16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var tl := UI.label(Gunsmith.title(item) if not item.is_empty() else str(w.name), 34, UI.TEXT if item.is_empty() else Gunsmith.color(item), UI.head)
	tl.clip_text = true
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	if own:
		head.add_child(_pips(level, Arsenal.MAX_LEVEL, UI.AMBER))
		var subs := HBoxContainer.new()
		subs.add_theme_constant_override("separation", 6)
		v.add_child(subs)
		var n: int = pr.finds.get(id, []).size()
		for q: Array in [["up", "UPGRADE"], ["finds", "FINDS %d" % n if n > 0 else "FINDS"], ["parts", "PARTS"], ["camo", "CAMO"]]:
			var b := UI.button(q[1], 21, UI.AMBER, sub == q[0])
			b.custom_minimum_size = Vector2(60, 50)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func():
				sub = q[0]
				_say("tap")
				refresh())
			subs.add_child(b)
	var glow := Color.BLACK
	if own and str(pr.weapons[id].element) != "":
		glow = Arsenal.ELEMENTS[str(pr.weapons[id].element)].color
	elif int(item.get("r", 0)) >= 3:
		glow = Gunsmith.color(item) * 0.8
	if _view == null:
		_view = GunView.new()
	v.add_child(_view)
	_view.custom_minimum_size.y = 118 if own and sub != "up" else 104
	_view.display(id, pr.fitted(id) if own else {}, pr.camo(id) if own else "", glow)
	if not own:
		_unowned(v, id, w)
		return
	match sub:
		"finds": _finds(v, id)
		"parts": _parts(v, id)
		"camo": _camos(v, id)
		_: _upgrades(v, id, w, level)


var sub := "up"
var _view: GunView


func _stats(v: VBoxContainer, now: Dictionary, after: Dictionary) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 4)
	v.add_child(g)
	var dmg := func(q: Dictionary) -> float: return q.damage * q.pellets
	for s: Array in [["DAMAGE", dmg.call(now), dmg.call(after), 320.0], ["SHOTS A SECOND", 1.0 / now.interval, 1.0 / after.interval, 16.0], ["MAGAZINE", now.mag, after.mag, 110.0], ["RELOAD", now.reload, after.reload, 4.0]]:
		g.add_child(_stat(s[0], s[1], s[2], s[3]))


func _unowned(v: VBoxContainer, id: String, w: Dictionary) -> void:
	var pr: Progress = game.progress
	var about := UI.label(w.about, 23, UI.DIM)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(about)
	var now := Arsenal.tuned(id, 1, pr.mods)
	_stats(v, now, now)
	var ok: bool = pr.level >= int(w.level) and pr.scrap >= int(w.cost) and pr.cores >= int(w.get("cores", 0))
	var b := UI.button("BUY   %s SCRAP%s" % [UI.n(w.cost), " + %d CORES" % int(w.cores) if w.has("cores") else ""] if pr.level >= int(w.level) else "REACH LEVEL %d, OR FIND ONE" % int(w.level), 26, UI.AMBER, ok)
	b.disabled = not ok
	b.custom_minimum_size.y = 66
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func(): _buy(id))
	v.add_child(b)


func _slots_row(id: String) -> Array[Button]:
	var pr: Progress = game.progress
	var out: Array[Button] = []
	if id != "pistol":
		for i in 2:
			var here: bool = pr.loadout[i] == id
			var b := UI.button("SLOT %d" % (i + 1), 24, UI.GREEN, here)
			b.custom_minimum_size = Vector2(118, 62)
			b.pressed.connect(func(): _equip(id, i))
			out.append(b)
	return out


func _upgrades(v: VBoxContainer, id: String, w: Dictionary, level: int) -> void:
	var pr: Progress = game.progress
	if size.y > 700.0 and size.x > 1250.0 and pr.item(id).is_empty():
		var about := UI.label(w.about, 21, UI.DIM)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(about)
	_stats(v, pr.build(id), pr.build(id, 1))
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 10)
	v.add_child(act)
	if level < Arsenal.MAX_LEVEL:
		var cost := Arsenal.upgrade_cost(id, level, pr.mods)
		var ok: bool = pr.scrap >= cost
		var b := UI.button("UPGRADE   %s" % UI.n(cost), 26, UI.AMBER, ok)
		b.disabled = not ok
		b.custom_minimum_size.y = 62
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			pr.scrap -= cost
			pr.weapons[id].level = level + 1
			_done("buy"))
		act.add_child(b)
	for b in _slots_row(id):
		act.add_child(b)
	if id in ["arc", "launcher"]:
		return
	var els := HBoxContainer.new()
	els.add_theme_constant_override("separation", 10)
	v.add_child(els)
	var has := str(pr.weapons[id].element)
	for e: String in Arsenal.ELEMENTS:
		var d: Dictionary = Arsenal.ELEMENTS[e]
		var on := has == e
		var b := UI.button("%s%s" % [d.name, "" if on else "   %d" % int(d.cores)], 22, d.color, on)
		b.custom_minimum_size.y = 54
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = not on and pr.cores < int(d.cores)
		b.tooltip_text = d.about
		b.pressed.connect(func():
			if on:
				return
			pr.cores -= int(d.cores)
			pr.weapons[id].element = e
			_done("skill"))
		els.add_child(b)
	v.add_child(UI.label(Arsenal.ELEMENTS[has].about if has != "" else "Fit one with alien cores: fire burns, cryo slows, shock jumps", 20, Arsenal.ELEMENTS[has].color if has != "" else UI.DIM))


## A list that scrolls, under the picture of the gun
func _list(v: VBoxContainer, high := 296.0) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.y = high
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	v.add_child(sc)
	var l := VBoxContainer.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_constant_override("separation", 7)
	sc.add_child(l)
	return l


## Special guns of this kind
func _finds(v: VBoxContainer, id: String) -> void:
	var pr: Progress = game.progress
	var l := _list(v)
	var use := int(pr.weapons[id].get("use", 0))
	var all: Array = pr.finds.get(id, []).duplicate()
	all.sort_custom(func(a, b): return Gunsmith.score(a) > Gunsmith.score(b))
	if pr.item(id).is_empty():
		use = 0
	all.append({"id": id, "r": 0, "p": [], "u": 0})
	for i: Dictionary in all:
		var on := int(i.u) == use
		var c := Gunsmith.color(i)
		var p := PanelContainer.new()
		var bx := UI.box(Color(c.r * 0.16, c.g * 0.16, c.b * 0.18, 0.95) if on else UI.RAISED, Color(c, 0.9 if on else 0.35), 2, 6, 8)
		bx.border_width_left = 8
		bx.content_margin_left = 16
		p.add_theme_stylebox_override("panel", bx)
		l.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		p.add_child(h)
		var t := VBoxContainer.new()
		t.add_theme_constant_override("separation", 1)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		t.add_child(UI.label(Gunsmith.title(i) + ("" if int(i.r) == 0 else "   +%d%%" % int(round((float(Gunsmith.RARITY[int(i.r)].damage) - 1.0) * 100.0))), 22, c, UI.head))
		if i.has("s"):
			t.add_child(_trait(Gunsmith.POWERS[i.s][2], Gunsmith.POWERS[i.s][0], Gunsmith.POWERS[i.s][1], Gunsmith.POWERS[i.s][3]))
		for k: String in i.p:
			t.add_child(_trait(Gunsmith.PERKS[k][2], Gunsmith.PERKS[k][0], Gunsmith.PERKS[k][1], UI.TEXT))
		if int(i.r) == 0:
			t.add_child(UI.label("As it came out of the box", 19, UI.DIM))
		var b := UI.button("IN USE" if on else "USE", 21, UI.GREEN, on)
		b.custom_minimum_size = Vector2(96, 54)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func():
			pr.use_find(i)
			_done("rack_r" if not on else "tap"))
		h.add_child(b)
		if int(i.r) > 0:
			var m := UI.button("MELT" if _melting != int(i.u) else "SURE?", 19, UI.RED if _melting == int(i.u) else UI.DIM, false)
			m.custom_minimum_size = Vector2(84, 54)
			m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			m.pressed.connect(func():
				if _melting != int(i.u):
					_melting = int(i.u)
					_say("tap")
					refresh()
					return
				_melting = 0
				pr.melt(i)
				_done("buy"))
			h.add_child(m)
	if all.size() == 1:
		var no := UI.label("Marked enemies, looters and bosses drop special guns: rare, epic, and now and then a legendary one. Walk through the light to take it.", 21, UI.DIM)
		no.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_child(no)

var _melting := 0


func _trait(icon: String, name_: String, about: String, c: Color) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	h.add_child(_glyph(icon, c, 22))
	h.add_child(UI.label(name_, 19, c, UI.bold))
	var a := UI.label(about, 19, UI.DIM)
	a.clip_text = true
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	return h


## What the gunsmith can bolt on
func _parts(v: VBoxContainer, id: String) -> void:
	var pr: Progress = game.progress
	var l := _list(v)
	if pr.base_rank("shop") < 1:
		var no := UI.label("Silencers, long magazines, lasers and scopes are made in the workshop. Build it first.", 23, UI.DIM)
		no.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_child(no)
		var go := UI.button("BUILD THE WORKSHOP", 24, UI.CYAN, true)
		go.custom_minimum_size.y = 62
		go.pressed.connect(func():
			tab = "base"
			plot = "shop"
			_say("tap")
			refresh())
		l.add_child(go)
		return
	var q: Dictionary = pr.weapons[id]
	if not q.has("own"):
		q["own"] = []
	if not q.has("fit"):
		q["fit"] = {}
	for slot: String in Gunsmith.SLOTS:
		var can: Array = Gunsmith.FITS[id].filter(func(p): return Gunsmith.PARTS[p][0] == slot)
		for part: String in can:
			var d: Array = Gunsmith.PARTS[part]
			var have: bool = q.own.has(part)
			var on: bool = str(q.fit.get(slot, "")) == part
			var cost := Gunsmith.price(id, part, pr.mods)
			var p := PanelContainer.new()
			var bx := UI.box(Color(UI.GREEN, 0.10) if on else UI.RAISED, Color(UI.GREEN if on else UI.AMBER, 0.9 if on else 0.30), 2, 6, 8)
			bx.content_margin_left = 14
			p.add_theme_stylebox_override("panel", bx)
			l.add_child(p)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			p.add_child(h)
			var t := VBoxContainer.new()
			t.add_theme_constant_override("separation", 0)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(t)
			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 10)
			t.add_child(top)
			top.add_child(UI.label(d[1], 22, UI.GREEN if on else UI.TEXT, UI.head))
			top.add_child(UI.label(Gunsmith.SLOTS[slot], 17, UI.DIM, UI.bold))
			var a := UI.label(d[2], 19, UI.DIM)
			a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			t.add_child(a)
			var b := UI.button("TAKE OFF" if on else ("FIT" if have else UI.n(cost)), 21, UI.GREEN if have else UI.AMBER, have and not on or not have and pr.scrap >= cost)
			b.custom_minimum_size = Vector2(118, 54)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.disabled = not have and pr.scrap < cost
			b.pressed.connect(func():
				if on:
					q.fit.erase(slot)
					_done("out_s")
					return
				if not have:
					pr.scrap -= cost
					q.own.append(part)
					pr.count("parts")
				q.fit[slot] = part
				_done("rack_r" if have else "buy"))
			h.add_child(b)


func _camos(v: VBoxContainer, id: String) -> void:
	var pr: Progress = game.progress
	var l := _list(v)
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	l.add_child(f)
	var now := pr.camo(id)
	var room := size.x - 2.0 * maxf(58.0, Settings.edges.x + 14.0) - 372.0 - 18.0 - 40.0
	var n := clampi(int(room / 150.0), 3, 6)
	var wide := floorf((room - 8.0 * (n - 1)) / n) - 2.0
	for c: String in [""] + Gunsmith.CAMOS.keys():
		var open_: bool = c == "" or Gunsmith.has_camo(pr, id, c)
		var on := now == c
		var b := Button.new()
		b.custom_minimum_size = Vector2(wide, 88)
		b.focus_mode = Control.FOCUS_ALL if Settings.pad else Control.FOCUS_NONE
		for st: String in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(st, UI.box(Color(0.03, 0.03, 0.05), UI.GREEN if on else Color(1, 1, 1, 0.22), 3 if on else 2, 6))
		var sw := ColorRect.new()
		sw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sw.offset_left = 4
		sw.offset_top = 4
		sw.offset_right = -4
		sw.offset_bottom = -30
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if c == "":
			sw.color = Color(0.10, 0.105, 0.12)
		else:
			var m := ShaderMaterial.new()
			m.shader = GunView.SWATCH
			Gunsmith.coat(m, c)
			sw.material = m
			sw.modulate.a = 1.0 if open_ else 0.38
		b.add_child(sw)
		var name_: String = "AS NEW" if c == "" else Gunsmith.CAMOS[c][0]
		var need: Array = [0, 0] if c == "" else Gunsmith.wants(id, c)
		var k := int(pr.counts.get("k_" + id, 0))
		var hs := int(pr.counts.get("h_" + id, 0))
		var words := name_
		if not open_:
			words = "%d / %d KILLS" % [mini(k, need[0]), need[0]] if k < int(need[0]) else "%d / %d HEADS" % [mini(hs, need[1]), need[1]]
		var t := UI.label(words, 18, UI.GREEN if on else (UI.TEXT if open_ else UI.DIM), UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
		t.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		t.offset_top = -28
		t.clip_text = true
		b.add_child(t)
		if not open_:
			var lock := _glyph("lock", Color(1, 1, 1, 0.85), 34)
			lock.position = Vector2(wide * 0.5 - 17, 13)
			lock.size = Vector2(34, 34)
			b.add_child(lock)
		b.pressed.connect(func():
			if not open_:
				_say("empty")
				return
			pr.weapons[id]["camo"] = c
			_done("rack_p"))
		f.add_child(b)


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
	h.add_child(UI.label(f.call(a) + ("  >  " + f.call(b) if f.call(a) != f.call(b) else ""), 21, UI.TEXT if f.call(a) == f.call(b) else UI.GREEN, UI.bold))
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


# ---------------------------------------------------------------- the base

func _base() -> void:
	var pr: Progress = game.progress
	var list := VBoxContainer.new()
	list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	list.add_theme_constant_override("separation", 9)
	_page.add_child(list)
	var narrow := size.x < 1120.0
	for id: String in Base.ORDER:
		var d: Dictionary = Base.LIST[id]
		var r := pr.base_rank(id)
		var full := r >= int(d.most)
		var card := _card(9, UI.CYAN if plot == id else (Color(UI.CYAN, 0.45) if r > 0 else UI.LINE))
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		list.add_child(card)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		card.add_child(h)
		var pic := TextureRect.new()
		pic.texture = load("res://assets/ui/base/%s.jpg" % id)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.clip_contents = true
		pic.custom_minimum_size = Vector2(120 if narrow else 188, 78)
		pic.modulate = Color.WHITE if r > 0 else Color(0.42, 0.56, 0.85)
		h.add_child(pic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		h.add_child(v)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 14)
		v.add_child(top)
		top.add_child(UI.label(d.name, 27, UI.TEXT, UI.head))
		top.add_child(_pips(r, int(d.most), UI.CYAN))
		if r > 0:
			var n := pr.crew(id)
			top.add_child(_glyph("person", UI.GREEN if n > 0 else UI.DIM, 26))
			top.add_child(UI.label("%d / %d%s" % [n, r, "" if narrow else "     " + str(d.crew)], 20, UI.GREEN if n > 0 else UI.DIM, UI.bold))
		var say := UI.label(("Next: " if r > 0 and not full else "") + str(d.steps[mini(r, int(d.most) - 1)]), 21, UI.GREEN if not full else UI.TEXT)
		say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		say.max_lines_visible = 2
		say.add_theme_constant_override("line_spacing", -3)
		v.add_child(say)
		if full:
			var done := UI.label("FINISHED", 23, UI.GREEN, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
			done.custom_minimum_size.x = 190 if narrow else 246
			h.add_child(done)
			continue
		var c: Array = game.base.cost(id)
		var ok: bool = game.base.can(id)
		var b := UI.button("%s  %s%s" % ["BUILD" if r == 0 else "UPGRADE", UI.n(c[0]), "  +%d\u00a0\u00a0\u00a0\u00a0" % int(c[1]) if int(c[1]) > 0 else ""], 20 if narrow else 24, UI.CYAN, ok)
		b.disabled = not ok
		b.custom_minimum_size = Vector2(190 if narrow else 246, 62)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func():
			plot = id
			close()
			game.base.raise(id))
		h.add_child(b)
		if int(c[1]) > 0:
			b.draw.connect(func(): UI.icon(b, "core", Vector2(b.size.x - (24.0 if narrow else 30.0), b.size.y * 0.5), 9.0 if narrow else 11.0, UI.INK if ok else UI.VIOLET))


var hall := "trophies"

func _trophies() -> void:
	var pr: Progress = game.progress
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 12)
	_page.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	for q: Array in [["trophies", "TROPHIES  %d / %d" % [pr.trophies.size(), Trophies.LIST.size()]], ["medals", "MEDALS  %s" % UI.n(int(pr.counts.get("medals", 0)))]]:
		var b := UI.button(q[1], 22, UI.VIOLET, hall == q[0])
		b.custom_minimum_size = Vector2(230, 50)
		b.pressed.connect(func():
			hall = q[0]
			_say("tap")
			refresh())
		top.add_child(b)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	v.add_child(sc)
	var f := HFlowContainer.new()
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_theme_constant_override("h_separation", 10)
	f.add_theme_constant_override("v_separation", 10)
	sc.add_child(f)
	var room := size.x - maxf(58.0, Settings.edges.x + 14.0) - maxf(58.0, Settings.edges.z + 14.0) - 14.0
	var n := maxi(3, int(room / (212.0 if hall == "trophies" else 168.0)))
	var wide := floorf((room - 10.0 * (n - 1)) / n)
	if hall == "medals":
		for id: String in Medals.LIST:
			f.add_child(_medal_card(id, wide))
		return
	for id: String in Trophies.LIST:
		f.add_child(_trophy_card(id, wide))


func _trophy_card(id: String, wide: float) -> Control:
	var t: Array = Trophies.LIST[id]
	var got: bool = game.trophies.has(id)
	var have: int = mini(game.trophies.value(id), int(t[3]))
	var gold := Color(1.0, 0.76, 0.28)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(wide, 214)
	p.add_theme_stylebox_override("panel", UI.box(Color(0.12, 0.095, 0.045, 0.95) if got else UI.PANEL, Color(gold, 0.75) if got else UI.LINE, 2, 8, 0))
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(c)
	c.draw.connect(func():
		var mid := c.size.x * 0.5
		if got:
			UI.dot(c, Vector2(mid, 66), 62.0, Color(gold, 0.13))
		if got or id != "s9":
			game.trophies.picture(c, id, Vector2(mid, 66), 62.0, got)
		else:
			UI.write(c, Vector2(mid, 84), "?", 60, UI.DIM, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		var fs := 22
		while fs > 14 and UI.width(game.trophies.title(id), fs, UI.head) > c.size.x - 16.0:
			fs -= 1
		UI.write(c, Vector2(mid, 150), game.trophies.title(id), fs, gold if got else UI.TEXT, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		var how: String = game.trophies.how(id)
		fs = 18
		while fs > 13 and UI.width(how, fs, UI.bold) > c.size.x - 14.0:
			fs -= 1
		UI.write(c, Vector2(mid, 172), how, fs, UI.DIM, UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
		if got:
			UI.icon(c, "tick", Vector2(mid, 194), 10.0, UI.GREEN)
		elif int(t[3]) > 1:
			UI.bar(c, Rect2(16, 184, c.size.x - 32.0, 18), float(have) / float(t[3]), gold, Color(0, 0, 0, 0.55), 4.0)
			UI.write(c, Vector2(mid, 199), "%s / %s" % [UI.n(have), UI.n(int(t[3]))], 16, Color.WHITE, UI.bold, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			UI.write(c, Vector2(mid, 199), "+%s SCRAP" % UI.n(int(t[4])), 16, UI.AMBER, UI.bold, HORIZONTAL_ALIGNMENT_CENTER))
	return p


func _medal_card(id: String, wide: float) -> Control:
	var m: Array = Medals.LIST[id]
	var n := int(game.progress.counts.get("m_" + id, 0))
	var hidden: bool = str(m[2]) == "???" and n == 0
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(wide, 172)
	p.add_theme_stylebox_override("panel", UI.box(UI.PANEL, Color(Medals.tone(id), 0.45) if n > 0 else UI.LINE, 2, 8, 0))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(c)
	c.draw.connect(func():
		var mid := c.size.x * 0.5
		if hidden:
			UI.write(c, Vector2(mid, 76), "?", 54, UI.DIM, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			game.medals.medal(c, id, Vector2(mid, 54), 37.0, 1.0 if n > 0 else 0.22)
		if n > 0:
			UI.write(c, Vector2(c.size.x - 12.0, 28), "x%s" % UI.n(n), 21, Color.WHITE, UI.head, HORIZONTAL_ALIGNMENT_RIGHT)
		var fs := 19
		var name_: String = "???" if hidden else m[0]
		while fs > 12 and UI.width(name_, fs, UI.head) > c.size.x - 12.0:
			fs -= 1
		UI.write(c, Vector2(mid, 122), name_, fs, Medals.tone(id).lerp(Color.WHITE, 0.3) if n > 0 else UI.DIM, UI.head, HORIZONTAL_ALIGNMENT_CENTER)
		var words := str(m[2])
		var lines := [words]
		if UI.width(words, 15, UI.bold) > c.size.x - 12.0:          # two lines
			var cut := words.length() / 2
			while cut < words.length() and words[cut] != " ":
				cut += 1
			lines = [words.left(cut), words.substr(cut + 1)]
		for i in lines.size():
			var s := 15
			while s > 11 and UI.width(lines[i], s, UI.bold) > c.size.x - 10.0:
				s -= 1
			UI.write(c, Vector2(mid, 141 + i * 17), lines[i], s, UI.DIM, UI.bold, HORIZONTAL_ALIGNMENT_CENTER))
	return p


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
