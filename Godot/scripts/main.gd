extends Node3D
## IRON YARD: HORDE
## The loop: leave the Yard, do what this wave asks (missions.gd), then run for the Yard with everything
## behind you. The shield burns what is left; spend what you earned; go again.

enum Phase {TITLE, YARD, DEPLOY, DEFEND, FALLBACK, DEAD, MISSION}

var world: World
var player: Player
var horde: Horde
var fx: Fx
var sfx: Sfx
var hud: Hud
var touch: TouchControls
var shop: Shop
var menu: Menu
var streaks: Streaks
var ordnance: Ordnance
var pickups: Pickups
var things: Things
var blaze: Blaze
var titan: Titan
var debris: Debris
var missions: Missions
var base: Base
var truck: Truck
var dog: Dog
var s9: S9
var medals: Medals
var loot: Loot
var toasts: Toasts
var trophies: Trophies
var jobs := Jobs.new()
var progress := Progress.new()
var ui := CanvasLayer.new()

var phase: int = Phase.TITLE
var wave := 1
var start_wave := 1
var _run_kept := false             # this run has been saved
var _was_in := true                # in the Yard a moment ago
var run := {}
var t_phase := 0.0

var relay_index := 1
var relay_name := ""
var relay_pos := Vector3.ZERO
var relay_up := false
var relay_hp := 1000.0
var relay_max := 1000.0
var relay_node: Node3D
var relay_head: Node3D
var relay_body: StaticBody3D
var relay_beam: MeshInstance3D
var yard_beam: MeshInstance3D
var crate: Node3D
var crate_wait := 0.0
var uplink := 0.0
var uplink_time := 70.0
var away := false
var relay_alarm := 0.0
var phase_loud := false
var run_length := 100.0

var plan := {}
var to_spawn := 0
var spawn_wait := 0.0
var spawned := 0
var boss_due := false
var idle_wait := 0.0
var turret_wait := 0.0
var _later: Array = []
var _voices := 0.0
var _frame_ms := 16.0
var _res := 1.0
var _res_wait := 2.0
var _slow_for := 0.0
var _too_slow := false             # less detail as soon as nobody is shooting
var _built := {}                   # the levels of detail whose shaders the browser has built
var _relay_order: Array = []
var settling := false              # the shield is still burning the last wave
var _screen: Array[Label3D] = []
var _sign: MeshInstance3D
var watching := false              # a building is going up and you are looking at it
var siege := false                 # the shield is down


var live := false
var open := false                  # the loading screen is gone
var _load_label: Label
var _load_bar: ProgressBar
var _load_t := 0
var _page_hidden: JavaScriptObject


func _ready() -> void:
	Settings.load_saved()
	progress.load_saved()
	_actions()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(ui)
	var cover := _loading_screen()
	await get_tree().process_frame
	await get_tree().process_frame
	world = World.new()
	add_child(world)
	await world.build(true, func(k: float): await _told(k * 0.36, "Raising the city"))
	await _told(0.74, "Tuning the radio")
	sfx = Sfx.new()
	sfx.game = self
	add_child(sfx)
	sfx.apply_volume()
	fx = Fx.new()
	add_child(fx)
	fx.setup(world)
	streaks = Streaks.new()
	streaks.game = self
	add_child(streaks)
	ordnance = Ordnance.new()
	ordnance.game = self
	add_child(ordnance)
	pickups = Pickups.new()
	add_child(pickups)
	for n: String in ["turret", "heli", "gunship", "pylon", "mule", "pod", "hive", "cell", "truck", "dog"]:
		await _told(0.76, "Calling in support")
		Props.make(n).free()
	await _told(0.79, "Loading weapons")
	for n: String in Arsenal.ORDER:
		Props.scene("guns/" + n)
	await _told(0.80, "Loading weapons")
	player = Player.new()
	add_child(player)
	player.setup(self)
	pickups.setup(self)
	horde = Horde.new()
	add_child(horde)
	await horde.setup(self, world, func(k: float): await _told(0.82 + 0.14 * k, "Waking the dead"))
	horde.died.connect(_on_died)
	world.thunder = func(k: float):
		if phase != Phase.TITLE:
			var far := randf_range(0.3, 3.6)
			if world.weather.raining() and k > 0.62 and phase in [Phase.DEPLOY, Phase.DEFEND, Phase.MISSION, Phase.FALLBACK] and randf() < 0.55:
				bolt_from_the_blue()
				return
			later(far, func(): sfx.far_off("thunder", lerpf(4.0, -9.0, far / 3.6) + (0.0 if world.weather.raining() else -5.0) + linear_to_db(k)))
	_make_relay()
	things = Things.new()
	add_child(things)
	things.setup(self)
	blaze = Blaze.new()
	add_child(blaze)
	blaze.setup(self)
	debris = Debris.new()
	add_child(debris)
	debris.setup(self)
	titan = Titan.new()
	add_child(titan)
	titan.setup(self)
	missions = Missions.new()
	add_child(missions)
	missions.setup(self)
	jobs.game = self
	base = Base.new()
	add_child(base)
	base.setup(self)
	truck = Truck.new()
	add_child(truck)
	truck.setup(self)
	dog = Dog.new()
	add_child(dog)
	dog.setup(self)
	s9 = S9.new()
	add_child(s9)
	s9.setup(self)
	loot = Loot.new()
	add_child(loot)
	loot.setup(self)
	trophies = Trophies.new()
	add_child(trophies)
	trophies.setup(self)
	medals = Medals.new()
	add_child(medals)
	medals.setup(self)
	hud = Hud.new()
	ui.add_child(hud)
	hud.setup(self)
	hud.hide()
	ui.add_child(s9.glass)
	if Settings.is_phone():
		_add_touch()
	_make_console()
	_make_sign()
	shop = Shop.new()
	ui.add_child(shop)
	shop.setup(self)
	toasts = Toasts.new()
	ui.add_child(toasts)
	toasts.setup(self)
	menu = Menu.new()
	ui.add_child(menu)
	menu.setup(self)
	apply_quality()
	get_viewport().size_changed.connect(_size_view)
	_new_run_stats()
	player.equip_loadout()
	ui.move_child(cover, -1)
	await _told(0.98, "Almost there")
	live = true
	title()
	await _measure()
	await _warm_up()
	cover.get_child(0).hide()
	open = true
	if Settings.js("!!window.horde"):
		cover.hide()               # the page has its own cover, and takes it away now
		Settings.js("horde.ready()")
		_page_hidden = JavaScriptBridge.create_callback(func(_a):
			if Settings.js("document.hidden"):
				pause())
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _page_hidden)
	var t := create_tween()
	t.tween_property(cover, "modulate:a", 0.0, 0.5)
	t.tween_callback(cover.queue_free)


func _loading_screen() -> Control:
	var c := ColorRect.new()
	c.color = Color(0.018, 0.021, 0.038)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(c)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.add_theme_constant_override("separation", 14)
	c.add_child(v)
	v.add_child(UI.label("IRON YARD", 76, UI.TEXT, UI.head, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UI.label("HORDE", 46, UI.AMBER, UI.head, HORIZONTAL_ALIGNMENT_CENTER))
	_load_bar = ProgressBar.new()
	_load_bar.custom_minimum_size = Vector2(440, 10)
	_load_bar.show_percentage = false
	_load_bar.max_value = 1.0
	_load_bar.add_theme_stylebox_override("background", UI.box(Color(1, 1, 1, 0.10), Color.TRANSPARENT, 0, 5))
	_load_bar.add_theme_stylebox_override("fill", UI.box(UI.AMBER, Color.TRANSPARENT, 0, 5))
	v.add_child(_load_bar)
	_load_label = UI.label("Starting up", 24, UI.DIM, UI.body, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_load_label)
	return c


## Move the loading bar, and give the browser a moment to draw it.
func _told(k: float, what: String) -> void:
	_load_bar.value = maxf(_load_bar.value, k)
	_load_label.text = what
	Settings.js("window.horde && horde.step(%.3f, '%s')" % [k, what])
	if Time.get_ticks_msec() - _load_t > 90:
		await get_tree().process_frame
		_load_t = Time.get_ticks_msec()


## Draw one of everything behind the loading screen, so that the browser has built every shader and
## unpacked every texture before the first fight.
func _warm_up() -> void:
	sfx.hush = true
	horde.clear()
	var at := Vector3(0, 2.6, -31)
	var props: Array[Node3D] = []
	for n: String in ["turret", "heli", "gunship", "relay", "crate", "ammo", "medkit", "core", "cell"]:
		props.append(Props.make(n))
	props.append(Props.make("frag", "guns"))
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	ball.material_override = Props.plain(Color.GRAY, Color.ORANGE, 1.0)
	props.append(ball)
	for i in props.size():
		add_child(props[i])
		props[i].global_position = at + Vector3((i - 5) * 1.4, 0, 0)
	# Everybody who can turn up, near and far
	var kinds: Array = Horde.STATS.keys()
	for i in kinds.size():
		for z: float in [-31.0, -48.0]:
			if kinds[i] == "survivor":
				horde.person(Vector3((i - 4) * 1.7, 0, z), 0.0, "idle")
			else:
				var f := horde.spawn(kinds[i], Vector3((i - 4) * 1.7, 0, z), {"instant": true})
				f.under = false
				f.pos.y = 0.0
				f.state = Horde.HIT
				f.ice = 9.0 if i == 1 else 0.0
				f.elite = "burning" if i == 2 else ""
	horde.boss = null
	# What a mission can put there
	things.nest(Vector3(-5, 0, -36), 1.0)
	missions.drop_pod(Vector3(5, 0, -36))
	missions.pods[-1].fall = 0.02
	missions.warn(Vector3(0, 0, -34), 3.0, 9.0)
	missions.meteor(Vector3(2, 0, -40), 0, 1.0)
	missions.tower.show()
	missions.tower.global_position = Vector3(-8, 0, -38)
	missions.mule.show()
	missions.mule.global_position = Vector3(8, 0, -38)
	things.sample(Vector3(3, 0, -35))
	pickups.power(Vector3(0, 0, -33), "rage")
	pickups.drop("core", Vector3(1, 0, -33))
	_sign.position = at + Vector3(0, 2.4, -4)
	_sign.rotation = Vector3.ZERO
	(_sign.get_child(0) as Label3D).text = "ABCDEFGHIJKLMNOPQRSTUVWXYZ ."
	(_sign.get_child(1) as Label3D).text = "THIS WAY 0123456789 m"
	var night := world.weather.now
	world.weather.set_night(2)
	relay_beam.show()
	relay_beam.global_position = at
	player.visible_gun = true
	horde.bolts.append({"pos": at + Vector3(0, 1, 0), "vel": Vector3.ZERO, "life": 0.3, "damage": 0.0, "seek": 0.0, "color": Color.CYAN, "size": 1.0})
	hud.show()
	hud.set_process(false)
	hud.glass.show()
	hud.edge.show()
	fx.explosion(at, 1.0)
	fx.hit_wall(at, Vector3.UP, Vector3.DOWN)
	fx.trail(at, at + Vector3(1, 0, 0), Color.WHITE)
	fx.plasma_burst(at, Color.CYAN)
	fx.mark(at, 1.0, 0, Color.BLACK)
	fx.shock(at, 2.0, 2.0)
	blaze.start(Vector3(6, 0, -36), 1.0, 3.0)
	debris.car(Vector3(0, 0, -37), Color.RED)
	s9.sample(Vector3(-15, 0, -46))
	loot.sample(Vector3(4, 0, -34))
	fx.coins(at + Vector3(1, 0, 0), 4)
	base.sample(true)
	trophies.sample(true)
	var bench := GunView.new()          # and the gunsmith's table
	bench.size = Vector2(240, 120)
	ui.add_child(bench)
	bench.display("rifle", {"optic": "magnifier"}, Gunsmith.CAMOS.keys()[1])
	var patch := ColorRect.new()
	patch.size = Vector2(40, 40)
	patch.material = ShaderMaterial.new()
	(patch.material as ShaderMaterial).shader = GunView.SWATCH
	ui.add_child(patch)
	for i in 5:
		await get_tree().process_frame
	missions.rocks.clear()         # before it lands
	# Then the city itself: a street with cars and neon, a corner shop, a park, the crater
	var cam := Camera3D.new()
	cam.fov = 75.0
	add_child(cam)
	var was := get_viewport().get_camera_3d()
	cam.make_current()
	for v: Array in [[Vector3(3, 1.8, -72), Vector3(-14, 4.0, -130)], [Vector3(-52, 1.8, -92), Vector3(-100, 6.0, -112)], [Vector3(16, 10.0, 160), Vector3(0, 9.0, 178)], [Vector3(-104, 3.0, 6), Vector3(-150, -2.0, 10)],
			[Vector3(-4, 5.0, 2), Vector3(18, 1.5, -20)], [Vector3(-4, 5.0, 0), Vector3(20, 1.0, 17)], [Vector3(5, 5.0, 2), Vector3(-19, 1.0, 14)]]:
		cam.look_at_from_position(v[0], v[1])
		for i in 5:              # the parked cars are sorted every fourth picture
			await get_tree().process_frame
	if was:
		was.make_current()
	cam.queue_free()
	bench.queue_free()
	patch.queue_free()
	s9.clear()
	loot.clear()
	base.sample(false)
	trophies.sample(false)
	for p in props:
		p.queue_free()
	fx.clear()
	debris.clear()
	blaze.clear()
	missions.clear()
	pickups.clear()
	horde.clear()
	relay_beam.hide()
	hud.set_process(true)
	hud.visible = phase != Phase.TITLE
	hud.clear()
	player.visible_gun = phase != Phase.TITLE
	world.weather.set_night(night)
	_sign.position.y = -50.0
	sfx.hush = false
	if phase == Phase.TITLE:
		_title_crowd()
	_built[Settings.level()] = true


## Other detail means other shadows, and then the browser has to build everything again. That happens here, behind the
## loading screen, and not in the middle of a fight.
func retune() -> void:
	if _too_slow:
		_too_slow = false
		Settings.auto_level = maxi(0, Settings.auto_level - 1)
		Settings.save()
	if _built.has(Settings.level()):
		apply_quality()
		await world.load_textures(Settings.level())
		return
	var cover := _loading_screen()
	_load_bar.value = 0.15
	_load_label.text = "Getting the city ready for this level of detail"
	for i in 3:
		await get_tree().process_frame
	apply_quality()
	await world.load_textures(Settings.level(), func(k: float):
		_load_bar.value = 0.15 + 0.35 * k
		await get_tree().process_frame)
	_load_bar.value = 0.6
	await _warm_up()
	cover.queue_free()


## The player picked another level of detail in the settings.
func detail_changed() -> void:
	_too_slow = false
	if phase == Phase.TITLE:
		await retune()
	else:
		apply_quality()
		await world.load_textures(Settings.level())


func _needs_tuning() -> bool:
	return _too_slow or not _built.has(Settings.level())


## How strong is this phone? Draws a busy street a few times behind the loading screen and waits for each picture to
## be finished. A strong one gets full detail straight away; it used to stay at medium for ever.
func _measure() -> void:
	if Settings.quality != 3 or Settings.measured > 0.0 or not OS.has_feature("web"):
		return
	var cam := Camera3D.new()
	cam.fov = 75.0
	add_child(cam)
	cam.look_at_from_position(Vector3(-52, 1.8, -92), Vector3(-50, 3.4, -150))
	var was := get_viewport().get_camera_3d()
	cam.make_current()
	Settings.measured = await _picture_time()
	var ms := Settings.measured
	if Settings.auto_level == 1 and ms > 34.0:
		Settings.auto_level = 0
		apply_quality()
		await world.load_textures(0)
		await _picture_time()
	# As high as this phone can go: a picture has to be quick before the next step is tried, and quick enough to stay
	while Settings.auto_level in [1, 2] and ms < [0.0, 8.0, 8.5][Settings.auto_level]:
		var up := Settings.auto_level + 1
		Settings.auto_level = up
		await _told(0.99, "Strong phone! Turning the detail up" if up == 2 else "One of the newest! Everything on")
		await get_tree().process_frame
		apply_quality()
		await world.load_textures(up)
		ms = await _picture_time()
		if ms > [0.0, 0.0, 14.5, 12.0][up]:
			Settings.auto_level = up - 1
			apply_quality()
			await world.load_textures(up - 1)
			await _picture_time()
			break
	Settings.save()
	if was:
		was.make_current()
	cam.queue_free()
	await get_tree().process_frame


func _picture_time() -> float:
	for i in 4:
		await get_tree().process_frame
	var all: Array[float] = []
	for i in 7:
		await get_tree().process_frame
		var t := Time.get_ticks_usec()
		RenderingServer.force_draw(false)
		# Reading one dot back makes the browser wait until the picture is really done
		Settings.js("(() => { const g = document.querySelector('canvas').getContext('webgl2'); if (g) g.readPixels(0, 0, 1, 1, g.RGBA, g.UNSIGNED_BYTE, new Uint8Array(4)) })()")
		all.append((Time.get_ticks_usec() - t) / 1000.0)
	all.sort()
	print("picture time ", all[2], " ms at level ", Settings.level())
	return all[2]


func _add_touch() -> void:
	touch = TouchControls.new()
	touch.game = self
	ui.add_child(touch)
	ui.move_child(touch, hud.get_index() + 1)
	player.touch = touch
	touch.visible = phase != Phase.TITLE


## Whichever you used last decides what is on screen: fingers, a controller, or keys and mouse.
func _input(e: InputEvent) -> void:
	if not live:
		return
	if e is InputEventScreenTouch and e.pressed:
		if touch == null:
			_add_touch()
		if Settings.pad:
			Settings.pad = false
			UI.pad_changed()
		if phase not in [Phase.TITLE, Phase.DEAD] and not watching:
			touch.show()
	elif (e is InputEventJoypadButton and e.pressed) or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.55):
		if not Settings.pad:
			Settings.pad = true
			UI.pad_changed()
			if touch:
				touch.reset()
				touch.hide()
	elif (e is InputEventKey or e is InputEventMouseButton) and Settings.pad and e.device != -1:
		Settings.pad = false
		UI.pad_changed()


func key_name(id: String) -> String:
	if Settings.pad:
		return {"shop:armory": "D-PAD LEFT", "shop:gear": "D-PAD UP", "shop:skills": "D-PAD RIGHT", "deploy": "Y", "grenade": "RB", "melee": "R3", "jump": "A", "streak0": "UP", "streak1": "RIGHT", "streak2": "DOWN", "streak3": "LEFT", "use": "X"}.get(id, "")
	return {"shop:armory": "1", "shop:gear": "2", "shop:skills": "3", "deploy": "ENTER", "grenade": "G", "melee": "V", "jump": "SPACE", "streak0": "F", "streak1": "4", "streak2": "5", "streak3": "6", "use": "E"}.get(id, "")


func _actions() -> void:
	var keys := {"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "crouch": [KEY_C, KEY_CTRL],
		"reload": [KEY_R], "melee": [KEY_V], "grenade": [KEY_G], "swap": [KEY_Q], "weapon_1": [KEY_1], "weapon_2": [KEY_2], "weapon_3": [KEY_3], "ability": [KEY_T], "streak_0": [KEY_F], "streak_1": [KEY_4], "streak_2": [KEY_5], "streak_3": [KEY_6],
		"use": [KEY_E], "deploy": [KEY_ENTER, KEY_KP_ENTER], "menu": [KEY_ESCAPE, KEY_P], "aim_toggle": []}
	for a: String in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k: int in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for m: Array in [["fire", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		InputMap.add_action(m[0])
		var e := InputEventMouseButton.new()
		e.button_index = m[1]
		InputMap.action_add_event(m[0], e)
	# Controllers
	var pads := {"jump": JOY_BUTTON_A, "crouch": JOY_BUTTON_B, "reload": JOY_BUTTON_X, "use": JOY_BUTTON_X, "swap": JOY_BUTTON_Y, "melee": JOY_BUTTON_RIGHT_STICK, "sprint": JOY_BUTTON_LEFT_STICK, "grenade": JOY_BUTTON_RIGHT_SHOULDER, "ability": JOY_BUTTON_LEFT_SHOULDER,
		"streak_0": JOY_BUTTON_DPAD_UP, "streak_1": JOY_BUTTON_DPAD_RIGHT, "streak_2": JOY_BUTTON_DPAD_DOWN, "streak_3": JOY_BUTTON_DPAD_LEFT, "menu": JOY_BUTTON_START}
	for a: String in pads:
		var b := InputEventJoypadButton.new()
		b.button_index = pads[a]
		b.device = -1
		InputMap.action_add_event(a, b)
	for m: Array in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["forward", JOY_AXIS_LEFT_Y, -1.0], ["back", JOY_AXIS_LEFT_Y, 1.0], ["look_left", JOY_AXIS_RIGHT_X, -1.0], ["look_right", JOY_AXIS_RIGHT_X, 1.0], ["look_up", JOY_AXIS_RIGHT_Y, -1.0], ["look_down", JOY_AXIS_RIGHT_Y, 1.0], ["aim", JOY_AXIS_TRIGGER_LEFT, 1.0], ["fire", JOY_AXIS_TRIGGER_RIGHT, 1.0]]:
		if not InputMap.has_action(m[0]):
			InputMap.add_action(m[0])
		InputMap.action_set_deadzone(m[0], 0.3 if m[0] in ["aim", "fire"] else 0.14)
		var j := InputEventJoypadMotion.new()
		j.axis = m[1]
		j.axis_value = m[2]
		j.device = -1
		InputMap.action_add_event(m[0], j)


# ---------------------------------------------------------------- quality

func apply_quality() -> void:
	var q := Settings.level()
	var v := get_viewport()
	v.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X if Settings.is_phone() else Viewport.MSAA_4X, Viewport.MSAA_2X if Settings.is_phone() else Viewport.MSAA_4X][q]
	world.apply_quality(q)
	horde.apply_quality()
	fx.apply_quality()
	_res = 1.0
	_size_view()


## Phones have far more pixels than they can shade, so the 3D picture is drawn smaller and scaled up.
func _size_view() -> void:
	var px := Vector2(DisplayServer.window_get_size())
	var want: float = [520e3, 1050e3, 2100e3, 3100e3][Settings.level()]
	var s := sqrt(want / maxf(1.0, px.x * px.y))
	# Never exactly full size on Low and Medium: going from full size to scaled makes the browser rebuild
	# every shader, and it must not do that in the middle of a wave. (High has glow, which already avoids it.)
	get_viewport().scaling_3d_scale = clampf(minf(1.0, s) * _res, 0.35, 1.0 if Settings.level() >= 2 else 0.985)
	Settings.read_edges(get_viewport().get_visible_rect().size)
	# A phone held upright is too narrow to play on: the page asks for it to be turned
	if live and touch and px.y > px.x * 1.5:
		pause()


func _watch_speed(real: float) -> void:
	_frame_ms = lerpf(_frame_ms, real * 1000.0, 0.05)
	_res_wait -= real
	if _res_wait > 0.0 or phase == Phase.TITLE:
		return
	_res_wait = 0.8
	var was := _res
	if _frame_ms > 21.0:
		_res = maxf(0.62, _res - 0.08)
	elif _frame_ms < 17.4 and _res < 1.0:
		_res = minf(1.0, _res + 0.03)
	if was != _res:
		_size_view()
	# Still slow at the smallest picture: turn the detail down for good
	if not _too_slow and Settings.quality == 3 and _frame_ms > 27.0 and _res <= 0.63 and Settings.auto_level > 0:
		_slow_for += 0.8
		if _slow_for > 4.0:
			_slow_for = 0.0
			_too_slow = true       # see retune()
	else:
		_slow_for = 0.0


## The light on the gun: on outside the walls, brighter on darker nights, a touch behind when you turn.
var _torch_k := 0.0
var _torch_d := Vector3.FORWARD

func _torch(dt: float) -> void:
	var want := 0.0
	if phase != Phase.TITLE and player.alive and not player.in_yard:
		want = world.weather.torch()
	_torch_k = move_toward(_torch_k, want, dt * 6.0)
	var b := player.camera.global_basis
	var at := player.camera.global_position + b.x * 0.30 + b.y * 0.16      # on your shoulder: from there it gives everything a shape
	if player.ride:                # its headlights
		b = player.ride.global_basis
		at = player.ride.global_transform * Vector3(0, 1.3, -2.9)
		_torch_k = maxf(_torch_k, 1.2)
	_torch_d = _torch_d.lerp(-b.z, minf(1.0, dt * 22.0)).normalized()
	RenderingServer.global_shader_parameter_set("torch_pos", Vector4(at.x, at.y, at.z, 38.0))
	RenderingServer.global_shader_parameter_set("torch_dir", Vector4(_torch_d.x, _torch_d.y, _torch_d.z, _torch_k))


# ---------------------------------------------------------------- every frame

func _process(real: float) -> void:
	if not live:
		return
	var us := Time.get_ticks_usec()
	var truly := clampf((us - _last_us) / 1e6, 0.0, 0.1)          # without the slow motion
	_last_us = us
	_pace(truly)
	_watch_speed(truly if Engine.time_scale < 0.999 else real)
	var dt := minf(real, 0.05)
	_torch(dt)
	t_phase += dt
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= dt
		if _later[i][0] <= 0.0:
			var c: Callable = _later[i][1]
			_later.remove_at(i)
			c.call()
	_voices = maxf(0.0, _voices - dt)
	if phase not in [Phase.TITLE, Phase.DEAD]:
		var left := player.health / player.max_health
		sfx.heartbeat(player.alive and left < 0.36, lerpf(-3.0, -14.0, clampf(left / 0.36, 0.0, 1.0)))
	turret_wait = maxf(0.0, turret_wait - dt)
	if phase == Phase.TITLE:
		_title_tick(dt)
	else:
		player.tick(dt)
		_keys()
		_watch_gate()
	horde.update(dt)
	streaks.tick(dt)
	ordnance.tick(dt)
	pickups.tick(dt)
	things.tick(dt)
	blaze.tick(dt)
	titan.tick(dt)
	missions.tick(dt)
	base.tick(dt)
	truck.tick(dt)
	dog.tick(dt)
	s9.tick(dt)
	medals.tick(dt)
	loot.tick(dt)
	trophies.tick(dt)
	_spin_relay(dt)
	world.tick(dt)
	match phase:
		Phase.YARD:
			_yard_tick(dt)
		Phase.DEPLOY:
			_deploy_tick(dt)
		Phase.DEFEND:
			_defend_tick(dt)
		Phase.FALLBACK:
			_fallback_tick(dt)


func _keys() -> void:
	if Input.is_action_just_pressed("menu"):
		pause()
	if Input.is_action_just_pressed("use"):
		var can := prompts()
		if not can.is_empty():
			prompt(can[0].id)
			return
	if phase == Phase.YARD and Settings.pad:
		if Input.is_action_just_pressed("swap"):
			begin_wave()
		for q: Array in [["streak_3", "armory"], ["streak_0", "gear"], ["streak_1", "skills"]]:
			if Input.is_action_just_pressed(q[0]):
				open_shop(q[1])
		return
	for i in 4:
		if Input.is_action_just_pressed("streak_%d" % i):
			streaks.use(i)
	if phase == Phase.YARD:
		if Input.is_action_just_pressed("deploy"):
			begin_wave()
		elif Input.is_action_just_pressed("weapon_1"):
			open_shop("armory")
		elif Input.is_action_just_pressed("weapon_2"):
			open_shop("gear")
		elif Input.is_action_just_pressed("weapon_3"):
			open_shop("skills")
		elif Input.is_action_just_pressed("use") and near_station() != "":
			open_shop(near_station())


func later(seconds: float, what: Callable) -> void:
	_later.append([seconds, what])


func phase_safe() -> bool:
	return phase in [Phase.TITLE, Phase.YARD, Phase.DEAD]


func _enter(p: int) -> void:
	phase = p
	t_phase = 0.0
	if hud:
		hud.hint("", 0.0)
	phase_loud = p in [Phase.DEFEND, Phase.FALLBACK]
	sfx.want.battle = 1.0 if p in [Phase.DEFEND, Phase.FALLBACK, Phase.MISSION] else (0.45 if p == Phase.DEPLOY else 0.0)
	sfx.want.menu = 1.0 if p == Phase.TITLE else (0.55 if p == Phase.YARD else 0.0)
	sfx.heartbeat(p == Phase.DEAD)


# ---------------------------------------------------------------- title

func title() -> void:
	_later.clear()
	horde.clear()
	pickups.clear()
	ordnance.clear()
	streaks.reset()
	siege = false
	missions.clear()
	truck.clear()
	s9.clear()
	dog.clear()
	loot.clear()
	medals.clear()
	relay_up = false
	_show_relay(false)
	_enter(Phase.TITLE)
	hud.hide()
	if touch:
		touch.hide()
	player.reset(Vector3(0, 0, -20), 0.0)
	player.visible_gun = false
	player.in_yard = true
	_set_scales(1)
	_night(Weather.night_of(int(progress.best_wave / 5.0) * 5 + 1))
	_title_crowd()
	menu.show_title()


func _title_crowd() -> void:
	for i in 46:
		_title_foe(randf_range(-31.0, -60.0) if i % 2 == 0 else randf_range(-60.0, -112.0))


func _title_foe(z: float) -> void:
	var k: String = ["walker", "walker", "walker", "runner", "bloater", "walker", "skitter", "brute"][randi() % 8]
	if k in ["brute", "skitter"] and randf() < 0.6:
		k = "walker"
	var f := horde.spawn(k, Vector3(randf_range(-8, 8), 0, z), {"instant": true})
	f.speed = minf(f.speed, randf_range(1.0, 1.7))


var _parade := 1.5

func _title_tick(dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	player.global_position = Vector3(sin(t * 0.13) * 1.5, 3.3 + sin(t * 0.21) * 0.3, -24.6)
	player.head.rotation = Vector3(-0.075 + sin(t * 0.17) * 0.02, 0, 0)
	player.rotation.y = sin(t * 0.11) * 0.07
	player.camera.rotation = Vector3.ZERO
	var s := get_viewport().get_visible_rect().size
	player.camera.fov = Player.vertical_fov(92.0, s.x / maxf(1.0, s.y))
	if not titan.here():
		_parade -= dt
		if _parade <= 0.0:
			_parade = 22.0
			titan.parade()
	idle_wait -= dt
	if idle_wait <= 0.0:
		idle_wait = 0.9
		if horde.alive_count < 56:
			_title_foe(randf_range(-84.0, -118.0))
		elif randf() < 0.5 and not horde.foes.is_empty():
			var f: Horde.Foe = horde.foes[randi() % horde.foes.size()]
			if f.alive and f.pos.z > -36.0:
				fx.gib(f.body_pos(), f.kind.st.alien, 0.8)
				horde.hurt(f, 99999.0, "blast", false, Vector3(0, 0, -1))
	if fmod(t, 7.0) < dt:
		voice_at("z_idle", Vector3(randf_range(-6, 6), 1, -34))


# ---------------------------------------------------------------- a run

func _new_run_stats() -> void:
	run = {"kills": 0, "heads": 0, "xp": 0, "scrap": 0, "cores": 0, "levels": 0, "from_level": progress.level, "bosses": 0, "jobs": 0, "rescued": 0, "hurts": {}, "by": ""}


## kept: a run to take up again, as keep_run() left it
func start_run(from: int, kept := {}) -> void:
	if _needs_tuning():
		await retune()
	start_wave = from
	wave = from
	_later.clear()
	horde.clear()
	pickups.clear()
	ordnance.clear()
	streaks.reset()
	missions.clear()
	truck.clear()
	s9.clear()
	dog.clear()
	loot.clear()
	medals.clear()
	_new_run_stats()
	turret_wait = 0.0
	player.refresh()
	player.revives = int(progress.mods.revives)
	_run_kept = not kept.is_empty()
	_was_in = true
	if _run_kept:
		_take_up(kept)
	else:
		progress.runs += 1
	hud.show()
	hud.clear()
	if touch:
		touch.visible = not Settings.pad
		touch.reset()
	sfx.start_ambience()
	_relay_order.clear()
	enter_yard(true, kept)
	# Start on the open ground in front of the gate you will leave by
	var out := _gate_towards(missions.first()).normalized()
	player.reset(out * 9.5 + Vector3(0, 0.1, 0), atan2(-out.x, -out.z))
	# and there is already something at it
	for i in 8:
		var p := out * randf_range(30.0, 46.0) + Vector3(out.z, 0, -out.x) * randf_range(-7.0, 7.0)
		if world.can_stand(p.x, p.z):
			horde.spawn("walker", p, {"instant": true})


## Saves the run together with everything else. This happens every time you are back in the Yard.
func keep_run(say := true) -> void:
	var stats := {}
	for k: String in run:
		if run[k] is int:
			stats[k] = run[k]
	progress.kept_run = {"wave": wave, "count": streaks.count, "best": streaks.best, "ready": streaks.ready_list.duplicate(), "revives": player.revives, "stats": stats, "was": missions.id}
	if not settling:            # the mission that waits outside, or the one you walked away from
		progress.kept_run.merge({"mission": missions.id, "twist": missions.twist})
	progress.save()
	_run_kept = true
	if say:
		hud.saved()


func continue_run() -> void:
	start_run(int(progress.kept_run.get("wave", 1)), progress.kept_run)


func _take_up(kept: Dictionary) -> void:
	var stats: Dictionary = kept.stats if kept.get("stats") is Dictionary else {}
	for k: String in run:
		if run[k] is int:
			run[k] = int(stats.get(k, run[k]))
	streaks.count = int(kept.get("count", 0))
	streaks.best = int(kept.get("best", 0))
	for id: Variant in (kept.ready if kept.get("ready") is Array else []):
		if Streaks.REWARDS.has(str(id)):
			streaks.ready_list.append(str(id))
	player.revives = mini(player.revives, int(kept.get("revives", player.revives)))
	if Missions.LIST.has(str(kept.get("was", ""))):
		missions.id = str(kept.was)


## You can also run back into the Yard in the middle of a wave
func _watch_gate() -> void:
	var back := player.in_yard and not _was_in
	_was_in = player.in_yard
	if back and player.alive and phase in [Phase.DEPLOY, Phase.DEFEND, Phase.MISSION]:
		keep_run()


func enter_yard(first := false, kept := {}) -> void:
	settling = false
	_enter(Phase.YARD)
	relay_up = false
	_show_relay(false)
	yard_beam.hide()
	_set_scales(wave)
	_night(Weather.night_of(wave))
	idle_wait = 5.0
	player.refresh()
	missions.clear()
	_pick_relay()
	missions.plan(wave)
	if wave % 5 != 0 and Missions.LIST.has(str(kept.get("mission", ""))):
		var with := str(kept.get("twist", ""))
		missions.force(str(kept.mission), with if Missions.TWISTS.has(with) else "")
	missions.home()
	truck.home()
	dog.home()
	_tell_console()
	if not first:
		keep_run(false)
	if first and not progress.seen_intro:
		hud.hint("Nothing gets past the shield. Gear up here, then tap START WAVE" if touch else "Nothing gets past the shield. Gear up with 1 2 3, then press ENTER to start the wave", 12.0)
	elif first:
		hud.hint("Night %d: %s" % [int((wave - 1) / 5.0) + 1, str(Weather.NIGHTS[Weather.night_of(wave)].name).capitalize()], 4.0)
	# Enough scrap for the first building, and never been told
	if not progress.seen.has("base") and Base.ORDER.any(func(id): return base.can(id)):
		progress.seen["base"] = 1
		later(1.6, func():
			if phase == Phase.YARD:
				hud.banner("BUILD UP YOUR BASE", "Walk up to a blue outline here in the Yard", UI.CYAN, 4.2, true))


## The screen on the console by the generator: tonight, the wave, and where the relay is.
func _make_console() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1.66, 0.80)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/console.gdshader")
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, 0.825, 3.262)
	add_child(mi)
	for i in 3:
		var l := Label3D.new()
		l.font = UI.head if i == 1 else UI.bold
		l.font_size = [38, 92, 44][i]
		l.pixel_size = 0.0026
		l.outline_size = 0
		l.modulate = [UI.AMBER, UI.TEXT, UI.CYAN][i]
		l.position = Vector3(0, [0.265, 0.03, -0.25][i], 0.004)
		l.double_sided = false
		l.fixed_size = false
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mi.add_child(l)
		_screen.append(l)


## Over the gate that leads to the relay: its name and how far it is.
func _make_sign() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(8.4, 1.7)
	_sign = MeshInstance3D.new()
	_sign.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/console.gdshader")
	m.set_shader_parameter("size", q.size)
	m.set_shader_parameter("frame", 0.05)
	_sign.material_override = m
	_sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sign)
	for i in 2:
		var l := Label3D.new()
		l.font = [UI.head, UI.bold][i]
		l.font_size = [96, 56][i]
		l.pixel_size = 0.0084
		l.outline_size = 0
		l.modulate = [UI.CYAN, UI.TEXT][i]
		l.position = Vector3(0, [0.24, -0.46][i], 0.02)
		l.double_sided = false
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_sign.add_child(l)


func _tell_console() -> void:
	if missions.id == "siege":
		(_sign.get_child(0) as Label3D).text = "SHIELD FAILING"
		(_sign.get_child(1) as Label3D).text = "STAY AND DEFEND THE YARD"
	var goal := missions.first() if missions.id != "siege" else Vector3(0, 0, -30)
	var gate := _gate_towards(goal)
	var face := -gate.normalized()
	_sign.position = gate + face * 0.7 + Vector3(0, 6.5, 0)
	_sign.rotation.y = atan2(face.x, face.z)
	(_sign.get_child(0) as Label3D).modulate = missions.color()
	if missions.id != "siege":
		(_sign.get_child(0) as Label3D).text = missions.title()
		(_sign.get_child(1) as Label3D).text = "THIS WAY   %d m" % int(gate.distance_to(goal)) if missions.id != "lockout" else "NO WAY BACK FOR %d SECONDS" % missions.need
	var i := int((wave - 1) / 5.0)
	_screen[0].text = "NIGHT %d   %s" % [i + 1, Weather.NIGHTS[Weather.night_of(wave)].name]
	_screen[1].text = "WAVE %d" % wave
	_screen[2].text = missions.title() + ("" if missions.twist == "" else "  +  " + str(Missions.TWISTS[missions.twist][0]))
	_screen[2].font_size = 44 if _screen[2].text.length() < 24 else 34


func _set_scales(w: int) -> void:
	var n := w - 1
	horde.hp_scale = 1.0 + 0.10 * n + 0.0055 * n * n
	# The first five waves are the way in; after that they hit harder every wave
	horde.damage_scale = 0.60 + 0.115 * n if n <= 4 else minf(3.2, 1.06 + 0.06 * (n - 4))
	horde.swing_rate = minf(5.0, 1.5 + 0.17 * w)


func _pick_relay() -> void:
	if _relay_order.is_empty():
		_relay_order = [0, 2, 3, 4, 5]
		_relay_order.shuffle()
		if wave <= 1:
			_relay_order.append(1)         # the first one is always the plaza, straight up the road
		else:
			_relay_order.insert(randi() % 5, 1)
			if _relay_order.back() == relay_index:
				_relay_order.push_front(_relay_order.pop_back())
	relay_index = _relay_order.pop_back()
	var r: Array = world.data.relays[relay_index]
	relay_pos = Vector3(r[0], world.height(r[0], r[2]), r[2])
	relay_name = world.data.relay_names[relay_index]


func _yard_tick(dt: float) -> void:
	# A few of the dead gather at the gates while you shop
	idle_wait -= dt
	if idle_wait <= 0.0:
		idle_wait = 1.6
		if horde.alive_count < 9 + mini(wave, 8):
			var g: Array = world.data.gates[randi() % 4]
			var out := Vector3(g[0], 0, g[2]) * randf_range(2.0, 3.0)
			out += Vector3(out.z, 0, -out.x).normalized() * randf_range(-9, 9)
			if world.can_stand(out.x, out.z):
				horde.spawn("walker" if randf() < 0.8 or wave < 3 else "runner", out)
	if not player.in_yard and missions.id != "siege":
		if absf(player.global_position.x) > 28.0 or absf(player.global_position.z) > 28.0:
			begin_wave()


func _night(i: int) -> void:
	world.weather.set_night(i)
	sfx.rain = world.weather.raining()


func begin_wave() -> void:
	if phase != Phase.YARD or settling or base.busy():
		return
	shop.close()
	plan = _plan(wave)
	to_spawn = plan.total
	spawned = 0
	boss_due = plan.boss
	uplink = 0.0
	uplink_time = plan.time
	relay_max = 1000.0 * float(progress.mods.relay) * (1.0 + 0.07 * (wave - 1))
	relay_hp = relay_max
	away = false
	crate_wait = 0.0
	sfx.play("wave", 0.0, 0.0)
	_tune_in()
	if not progress.seen.has("s9_gift"):
		later(13.0, func(): heavy("The first one is free"))
	var m: Dictionary = Missions.LIST[missions.id]
	if missions.id != "uplink":
		_show_relay(false)
		_enter(Phase.MISSION)
		missions.begin()
		if missions.id != "siege":
			_strays()
		hud.banner("WAVE %d   %s" % [wave, m.name], m.say, m.color, 3.4, true)
		if missions.twist != "":
			hud.banner(Missions.TWISTS[missions.twist][0], Missions.TWISTS[missions.twist][1], UI.VIOLET, 2.8)
		return
	_show_relay(true)
	_enter(Phase.DEPLOY)
	missions.begin()
	hud.banner("WAVE %d   UPLINK" % wave if not plan.boss else "WAVE %d" % wave, "Something huge is out there" if plan.boss else "Reach %s and hold it" % relay_name.capitalize(), UI.VIOLET if plan.boss else UI.CYAN, 2.8, true)
	if missions.twist != "":
		hud.banner(Missions.TWISTS[missions.twist][0], Missions.TWISTS[missions.twist][1], UI.VIOLET, 2.8)
	if wave == 1 or not progress.seen_intro:
		hud.hint("Follow the blue marker to the relay  -  push the stick all the way to run" if touch else "Follow the blue marker to the relay  -  hold SHIFT to run", 8.0)
	_strays()


## A few of them wander about along the way
func _strays() -> void:
	var goal := missions.first()
	var gate := _gate_towards(goal)
	for i in 7 + mini(wave * 2, 18):
		var p := _spot(gate.lerp(goal, randf_range(0.35, 1.0)), 6.0, 30.0)
		if p != Vector3.INF:
			horde.spawn("walker" if randf() < 0.75 or wave < 2 else _pick_kind(plan.mix), p, {"wander": true})


func _plan(w: int) -> Dictionary:
	var mix := {"walker": 10.0}
	if w >= 2:
		mix.runner = minf(9.0, 1.6 + 0.55 * w)
	if w >= 3:
		mix.skitter = minf(8.0, 1.0 + 0.5 * w)
	if w >= 4:
		mix.bloater = minf(2.2, 0.5 + 0.10 * w)
	if w >= 5:
		mix.stalker = minf(3.0, 0.4 + 0.13 * w)
	if w >= 6:
		mix.drifter = minf(2.6, 0.2 + 0.13 * w)
	if w >= 7:
		mix.brute = minf(1.3, 0.12 + 0.05 * w)
	if w >= 4:
		mix.screamer = minf(0.8, 0.12 + 0.045 * w)
	if w >= 6:
		mix.burrower = minf(1.0, 0.10 + 0.05 * w)
	var rushes := [0.55] if w < 6 else ([0.34, 0.72] if w < 12 else [0.24, 0.50, 0.78])
	return {"mix": mix, "rushes": [] if w < 2 else rushes, "floor": int(8 + w * 3.6), "total": int(22 + w * 14 + pow(w, 1.5)), "time": 58.0 + minf(w, 17.0) * 4.0, "surge": 18 + int(w * 5.0), "boss": w % 5 == 0, "brutes": 1 if w in [4, 6] else 0}


func _pick_kind(mix: Dictionary) -> String:
	var sum := 0.0
	for k: String in mix:
		sum += mix[k]
	var r := randf() * sum
	for k: String in mix:
		r -= mix[k]
		if r <= 0.0:
			# a few of these at a time are plenty
			return k if not ENOUGH.has(k) or _how_many(k) < int(ENOUGH[k]) + int(wave / 12.0) else "walker"
	return "walker"


const ENOUGH := {"screamer": 2, "burrower": 3}

func _how_many(kind: String) -> int:
	var n := 0
	for f in horde.foes:
		if f.alive and f.name == kind:
			n += 1
	return n


func _gate_towards(p: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := 1e9
	for g: Array in world.data.gates:
		var v := Vector3(g[0], 0, g[2])
		var d := v.distance_to(p)
		if d < bd:
			bd = d
			best = v
	return best


## A walkable point between near and far metres from p.
func _spot(p: Vector3, near: float, far: float) -> Vector3:
	for i in 14:
		var a := randf() * TAU
		var d := randf_range(near, far)
		var q := Vector3(p.x + cos(a) * d, 0, p.z + sin(a) * d)
		if absf(q.x) < 31.0 and absf(q.z) < 31.0:
			continue
		if world.can_stand(q.x, q.z) and world.height(q.x, q.z) < p.y + 3.5:
			return q
	return Vector3.INF


# ---------------------------------------------------------------- phases outside

func _deploy_tick(_dt: float) -> void:
	if player.global_position.distance_to(relay_pos) < 8.0:
		_enter(Phase.DEFEND)
		relay_up = true
		spawn_wait = 2.5
		for i in 2:
			var n := 6 + mini(wave, 10)
			_pack(n, relay_pos, 26.0, 48.0, 0.5)
			to_spawn -= n
		sfx.play("relay_on", 0.0, 0.0)
		fx.sparkle(relay_pos + Vector3(0, 2.6, 0), UI.CYAN, 18, 4.0)
		hud.banner("UPLINK STARTED", "Keep them off the relay", UI.CYAN, 2.4, true)
		if wave == 1:
			hud.hint("Stay close. Supplies are in the green crate", 7.0)


func _defend_tick(dt: float) -> void:
	var d := player.global_position.distance_to(relay_pos)
	away = d > 42.0
	if not away and not (boss_due and uplink > 0.93) and not (horde.boss != null and uplink > 0.93):
		uplink = minf(1.0, uplink + dt / uplink_time)
	relay_alarm = maxf(0.0, relay_alarm - dt)
	_supplies(dt)
	if progress.rank("relay") > 0 and relay_hp < relay_max and horde.around(relay_pos, 6.0).is_empty():
		relay_hp = minf(relay_max, relay_hp + relay_max * 0.012 * progress.rank("relay") * dt)
	if boss_due and uplink > 0.34:
		boss_due = false
		_boss_arrives()
	# Now and then everything comes at once, and the best thing to do is back off and thin them out
	if not plan.rushes.is_empty() and uplink > float(plan.rushes[0]):
		plan.rushes.remove_at(0)
		_rush()
	# Packs arrive together, from the same alley. Kill fast and they come faster: it never goes quiet
	spawn_wait -= dt
	if spawn_wait <= 0.0:
		var left := maxf(4.0, uplink_time * (1.0 - uplink))
		var gap := randf_range(2.0, 3.6)
		spawn_wait = gap
		var n := int(ceil(maxi(to_spawn, 0) * gap / left * randf_range(0.8, 1.3)))
		n = maxi(n, int(ceil((mini(plan.floor, int(horde.cap * 0.75)) - horde.alive_count) * 0.55)))
		n = mini(clampi(int(n * titan.room()), 2, 18), horde.cap - horde.alive_count)
		if n > 0 and uplink < 0.97:
			if n > 9:
				var half := int(n * 0.5)
				_pack(half, relay_pos, 27.0, 60.0, 0.5)
				n -= half
				to_spawn -= half
			_pack(n, relay_pos, 27.0, 66.0, 0.5)
			to_spawn -= n
	if plan.brutes > 0 and uplink > 0.5:
		plan.brutes = 0
		_pack(1, relay_pos, 36.0, 70.0, 0.0, "brute")
	if uplink >= 1.0:
		relay_up = false
		run.uplinks = int(run.get("uplinks", 0)) + 1
		sfx.play("relay_done", 0.0, 0.0)
		fx.sparkle(relay_pos + Vector3(0, 3, 0), UI.CYAN, 26, 6.0)
		_fall_back(true)


func _rush() -> void:
	var n := mini(12 + int(wave * 2.4), 46)
	n = mini(n, horde.cap - horde.alive_count)
	var ways := 2 if wave < 6 else 3
	for i in ways:
		_pack(int(ceil(float(n) / ways)), relay_pos, 30.0, 62.0, 0.35, "", 0.55)
	hud.banner("SWARM", "Too many to hold. Back off, thin them out, come back", UI.RED, 2.6, true)
	sfx.play("wave", 0.0, 0.0)
	sfx.far_off("boss_roar", -7.0)
	player.shake = minf(1.0, player.shake + 0.35)
	world.flash(0.8)


func _pack(n: int, about: Vector3, near: float, far: float, relay_share: float, only := "", quick := 0.0) -> void:
	var at := _entrance(about, near, far)
	if at == Vector3.INF:
		return
	for i in n:
		var p := at + Vector3(randf_range(-4.5, 4.5), 0, randf_range(-4.5, 4.5))
		if not world.can_stand(p.x, p.z) or absf(world.height(p.x, p.z) - world.height(at.x, at.z)) > 1.5:
			p = at + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		var k := only if only != "" else _pick_kind(plan.mix)
		var f := horde.spawn(k, p, {"relay": randf() < relay_share and k not in ["stalker", "drifter"], "angry": clampf(0.34 + 0.03 * wave, 0.0, 0.7)})
		f.alerted = true
		if f.name == "walker" and randf() < quick:
			f.speed = randf_range(3.2, 4.8)
		spawned += 1
		if player.global_position.distance_to(p) < 60.0:
			fx.rise(f.pos, f.kind.st.alien)


## One of the map's marked ways in, out of sight if possible.
func _entrance(about: Vector3, near: float, far: float) -> Vector3:
	var best := Vector3.INF
	var bs := -1e9
	var cam := player.camera
	for i in 18:
		var s: Array = world.data.spawns[randi() % world.data.spawns.size()]
		var p := Vector3(s[0], s[1], s[2])
		var d := Vector2(p.x - about.x, p.z - about.z).length()
		if d < near or d > far or p.distance_to(player.global_position) < near * 0.7:
			continue
		var score := randf() * 1.5 - d * 0.012
		if cam.is_position_in_frustum(p + Vector3(0, 1, 0)) and p.distance_to(player.global_position) < 55.0:
			score -= 1.2
		if score > bs:
			bs = score
			best = p
	if best == Vector3.INF:
		best = _spot(about, near, far)
	return best


## Unpack the sounds this wave can need, before it needs them
func _tune_in() -> void:
	if progress.base_rank("garage") > 0:
		sfx.soon("truck")
	if progress.base_rank("kennel") > 0:
		sfx.soon("dog")
	if wave >= 3:
		sfx.soon("brood")
	if wave % 5 == 0:
		sfx.soon("boss")
		if int(wave / 5.0) % 3 == 2:
			sfx.soon("sky")
	if wave % 5 == 0 or not progress.seen.has("s9_gift"):
		sfx.soon("s9")


func _boss_arrives() -> void:
	var at := _entrance(relay_pos, 48.0, 96.0)
	if at == Vector3.INF:
		at = relay_pos + Vector3(50, 0, 0)
	var which: String = ["colossus", "matriarch", "harbinger"][int(wave / 5.0) % 3]
	if which == "colossus":
		horde.colossus(at)
	else:
		horde.spawn(which, at)
	sfx.play("boss_roar" if which != "harbinger" else "harbinger_roar", 0.0, 0.0)
	sfx.duck(0.9)
	player.shake = 0.8
	later(8.0, func():
		if horde.boss and player.alive:
			heavy("You will need it"))
	hud.banner(Horde.BOSSES[which][0], {"colossus": "It jumps. Get out of the ring, then go for the head", "matriarch": "Her heart glows. Shoot it", "harbinger": "Look up. Shoot it out of the sky"}[which], Horde.BOSSES[which][1], 3.4, true)
	world.flash(1.0)


## Help from above, on the house: the very first time, and whenever something big turns up
func heavy(why: String) -> void:
	if s9.busy() or "s9" in streaks.ready_list or phase in [Phase.TITLE, Phase.YARD, Phase.DEAD]:
		return
	progress.seen["s9_gift"] = 1
	streaks.gift("s9", "HEAVY SUPPORT READY", "%s  -  %s" % [why, "tap it at the top right" if touch else "press F"])


func _fall_back(won: bool) -> void:
	missions.over(missions.id == "rescue" and won)
	relay_up = missions.id == "rescue" and won and missions.following() > 0
	_enter(Phase.FALLBACK)
	plan.won = won
	to_spawn = plan.surge if won else int(plan.surge * 1.3)
	spawn_wait = 0.6
	var g := _gate_towards(player.global_position)
	run_length = maxf(40.0, player.global_position.distance_to(g))
	yard_beam.show()
	relay_beam.hide()
	player.stamina = 1.0
	sfx.play("siren", 0.0, 0.0)
	hud.banner("FALL BACK!" if won else {"payload": "BOMB LOST", "cells": "TOWER LOST", "rescue": "NOBODY LEFT"}.get(missions.id, "RELAY LOST"), ("They are all coming. Run for the Yard" if missions.following() == 0 else "That is everybody. Bring them home!") if won else "Half pay. Run for the Yard", UI.RED, 3.0, true)
	world.flash(0.7)


## Everybody you could save is inside already. If you are as well, that was it.
func all_home() -> void:
	if not player.in_yard:
		_fall_back(true)
		return
	missions.over(true)
	relay_up = false
	plan.won = true
	_wave_done()


func _fallback_tick(dt: float) -> void:
	_supplies(dt)
	spawn_wait -= dt
	if spawn_wait <= 0.0:
		spawn_wait = randf_range(1.1, 2.0)
		if horde.alive_count < horde.cap:
			var n := clampi(int(ceil(plan.surge * 0.22)), 3, 14) if to_spawn > 0 else 3
			n = mini(n, horde.cap - horde.alive_count)
			to_spawn -= n
			# From behind and from the sides, with the odd pack ahead
			var home := (_gate_towards(player.global_position) - player.global_position).normalized()
			var side := Vector3(home.z, 0, -home.x) * (1.0 if randf() < 0.5 else -1.0)
			var from := player.global_position - home * randf_range(4.0, 22.0) + side * randf_range(0.0, 20.0)
			if randf() < minf(0.45, 0.28 + 0.02 * wave):
				from = player.global_position + home * 34.0 + side * 12.0
			_pack(n, from, 14.0, 46.0, 0.3 if relay_up else 0.0)
			for f in horde.foes.slice(maxi(0, horde.foes.size() - n)):
				if f.name == "walker":
					f.speed = randf_range(3.4, 5.0)
				else:
					f.speed *= 1.08
	if player.in_yard and player.alive:
		_wave_done()


func _wave_done() -> void:
	var won: bool = plan.get("won", true)
	var burnt := horde.burn_away(Vector3.ZERO, 400.0)
	horde.freeze = 0.5
	hud.shield = 1.2
	for s in world.shields:
		s.set_shader_parameter("pulse", 1.0)
	later(0.6, func():
		for s in world.shields:
			s.set_shader_parameter("pulse", 0.0))
	sfx.play("shield", 0.0, 0.0)
	player.shake = 0.5
	yard_beam.hide()
	loot.bring_in()
	var pay := 1.0 if won else 0.5
	if missions.twist != "":
		pay *= 1.3
	# Everybody who kept up with you lives here from now on
	var saved := missions.come_in() if missions.id == "rescue" else 0
	pay += 0.18 * saved
	var bonus := int((110 + 45 * wave) * float(progress.mods.scrap) * pay)
	var xp := int((90 + 32 * wave) * pay)
	var cores := (1 + int(wave / 5.0)) if won and wave >= 3 else 0
	if plan.boss and won:
		cores += 4
	progress.scrap += bonus
	run.scrap += bonus
	progress.cores += cores
	run.cores += cores
	if saved > 0:
		sfx.play("win", -3.0, 0.0)
		later(1.5, missions.cheer)
		if not progress.seen.has("people"):
			progress.seen["people"] = 1
			later(6.0, func():
				if phase == Phase.YARD:
					hud.hint("They live in your base now. Every one of them finds you more scrap", 7.0))
	hud.banner(("WAVE %d CLEARED" % wave if saved == 0 else ("%d PEOPLE SAVED" % saved if saved > 1 else "ONE PERSON SAVED")) if won else "BACK ALIVE", "+%s scrap   +%s XP%s%s" % [UI.n(bonus), UI.n(xp), "   +%d cores" % cores if cores else "", "   %d burnt by the shield" % burnt if burnt > 3 else ""], UI.GREEN, 3.6, true)
	if won and not medals.scratched and not siege:
		later(1.0, func(): medals.award("clean"))
	if saved >= 2 and saved == missions.found:
		later(1.6, func(): medals.award("home"))
	missions.over()
	relay_up = false
	give_xp(xp)
	progress.best_wave = maxi(progress.best_wave, wave)
	progress.seen_intro = true
	wave += 1
	if wave % 5 == 1:
		hud.banner("NIGHT %d" % (int((wave - 1) / 5.0) + 1), "%s. You can start from wave %d from now on" % [str(Weather.NIGHTS[Weather.night_of(wave)].name).capitalize(), wave], UI.CYAN, 3.4)
	settling = true
	keep_run()
	later(1.2, func():
		if _needs_tuning():
			await retune()
		enter_yard())
	_enter(Phase.YARD)


# ---------------------------------------------------------------- the relay

func _make_relay() -> void:
	relay_node = Props.make("relay", "gadgets", true)
	add_child(relay_node)
	relay_head = relay_node.find_child("head", true, false)
	relay_body = StaticBody3D.new()
	relay_body.collision_layer = 1
	relay_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.95
	cy.height = 3.0
	cs.shape = cy
	cs.position.y = 1.5
	relay_body.add_child(cs)
	add_child(relay_body)
	crate = Props.make("crate", "gadgets", true)
	add_child(crate)
	relay_beam = _beam(UI.CYAN)
	yard_beam = _beam(Color(0.45, 0.75, 1.0))
	yard_beam.global_position = Vector3(0, 5, 0)
	yard_beam.hide()


func _beam(c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4.0, 130.0)
	q.center_offset = Vector3(0, 65, 0)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/beam.gdshader")
	m.set_shader_parameter("color", c)
	mi.material_override = m
	mi.extra_cull_margin = 200.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _show_relay(on: bool) -> void:
	relay_node.visible = on
	crate.visible = on
	relay_beam.visible = on
	relay_body.collision_layer = 1 if on else 0
	if on:
		relay_node.global_position = relay_pos
		relay_body.global_position = relay_pos
		relay_beam.global_position = relay_pos + Vector3(0, 2, 0)
		var to := (_gate_towards(relay_pos) - relay_pos).normalized()
		var p := relay_pos + to * 3.6
		p.y = world.height(p.x, p.z)
		crate.global_position = p
		crate.rotation.y = randf() * TAU
		(relay_node.get_meta("mat") as ShaderMaterial).set_shader_parameter("glow_tint", Vector3(1, 1, 1))
		(relay_node.get_meta("mat") as ShaderMaterial).set_shader_parameter("glow_power", 1.6)


func _spin_relay(dt: float) -> void:
	if relay_node.visible and relay_head:
		relay_head.rotate_y(dt * (2.4 if relay_up else 0.3))
		var m := relay_node.get_meta("mat") as ShaderMaterial
		var k := clampf(relay_alarm * 2.0, 0.0, 1.0)
		m.set_shader_parameter("glow_tint", Vector3(1, 1, 1).lerp(Vector3(6.0, 0.25, 0.15), k))
	if crate.visible:
		(crate.get_meta("mat") as ShaderMaterial).set_shader_parameter("glow_power", 1.0 if crate_wait <= 0.0 else 0.0)


func hurt_relay(dmg: float) -> void:
	if not relay_up:
		return
	relay_hp -= dmg * 0.8
	if relay_alarm <= 0.0:
		sfx.play("relay_hurt", 0.0, 0.0)
		relay_alarm = 1.1
	fx.part(Fx.ARC, relay_pos + Vector3(randf_range(-0.6, 0.6), randf_range(0.6, 2.4), randf_range(-0.6, 0.6)), Vector3.ZERO, Vector2(1.0, 1.4), 0.12, Color(UI.CYAN, 1.0), true)
	if relay_hp <= 0.0 and missions.id == "siege":
		relay_hp = 0.0
		missions.siege_over(false)
		return
	if relay_hp <= 0.0:
		relay_hp = 0.0
		relay_up = false
		fx.explosion(relay_pos + Vector3(0, 1.4, 0), 4.0 if missions.id != "payload" else 8.0, Color(0.5, 0.85, 1.0) if missions.id != "payload" else Color(1.0, 0.42, 0.10))
		if missions.id == "payload":
			missions.mule.hide()
			sfx.play_at("blast", relay_pos, 6.0)
		sfx.play("relay_lost", 0.0, 0.0)
		(relay_node.get_meta("mat") as ShaderMaterial).set_shader_parameter("glow_power", 0.0)
		_fall_back(false)


## The green crate at the relay: ammunition, a grenade, a little health.
func _supplies(dt: float) -> void:
	crate_wait = maxf(0.0, crate_wait - dt)
	if not crate.visible and missions.id != "payload" or missions.id == "payload" and not missions.mule.visible:
		return
	if crate_wait <= 0.0 and player.alive and player.global_position.distance_to(crate.global_position) < 2.3:
		if player.needs_ammo() or player.grenades < int(progress.mods.nades) or player.health < player.max_health * 0.7:
			crate_wait = 24.0 - 2.0 * progress.gear_rank("pack")
			player.add_ammo(0.5)
			player.grenades = mini(int(progress.mods.nades), player.grenades + 1)
			player.health = minf(player.max_health, player.health + player.max_health * 0.35)
			hud.points("SUPPLIES", UI.GREEN)
			sfx.play("pickup")
			fx.sparkle(crate.global_position + Vector3(0, 0.6, 0), UI.GREEN, 10, 2.4)


func markers() -> Array:
	var out := []
	if phase in [Phase.DEPLOY, Phase.DEFEND]:
		out.append({"at": relay_pos + Vector3(0, 3.9, 0), "icon": "relay", "color": UI.CYAN if relay_alarm <= 0.0 else UI.RED})
		if phase == Phase.DEFEND and crate_wait <= 0.0 and int(player.reserve_of.get(player.weapon, 1)) == 0:
			out.append({"at": crate.global_position + Vector3(0, 1.2, 0), "icon": "scrap", "color": UI.GREEN, "r": 13.0, "far": false})
	elif phase == Phase.FALLBACK:
		out.append({"at": _gate_towards(player.global_position) + Vector3(0, 3.0, 0), "icon": "yard", "color": Color(0.55, 0.85, 1.0), "r": 20.0})
	if phase in [Phase.MISSION, Phase.DEPLOY, Phase.DEFEND, Phase.FALLBACK]:
		out.append_array(missions.markers())
	if phase == Phase.YARD and player.in_yard:
		var names := {"armory": "scrap", "gear": "jugger", "skills": "core"}
		for s: String in names:
			var p: Array = world.data.stations[s]
			var v := Vector3(p[0], 2.7, p[2])
			if v.distance_to(player.global_position) < 26.0 and not player.camera.is_position_behind(v):
				out.append({"at": v, "icon": names[s], "color": UI.GREEN if s == "skills" else UI.AMBER, "r": 13.0, "far": false})
	return out


func yard_distance() -> float:
	return player.global_position.distance_to(_gate_towards(player.global_position))


# ---------------------------------------------------------------- fighting

func _on_died(f: Horde.Foe, cause: String, head: bool) -> void:
	if phase == Phase.TITLE:
		return
	var st := f.kind.st
	if cause == "wall" and phase == Phase.YARD:
		voice(f, "death")          # the guns on the walls keep the gates clear while you are shopping
		fx.bleed(f.pos, st.alien, 0.7)
		return
	var mine := cause in ["gun", "blast", "burn", "arc", "knife", "truck", "s9"]
	jobs.killed(f, cause, head)
	run.kills += 1
	progress.kills += 1
	if head:
		run.heads += 1
		if mine:
			progress.count("heads")
	if cause == "truck":
		progress.count("c_truck")
	if f.name in ["screamer", "burrower"]:
		progress.count("f_" + f.name)
	if Horde.BOSSES.has(f.who()):
		progress.count("b_" + f.who())
	var worth := (2.0 if pickups.double > 0.0 else 1.0) * (2.0 if missions.twist == "giants" else 1.0) * (6.0 if f.elite != "" else 1.0) * (9.0 if f.big else 1.0)
	var xp := int(float(st.xp) * (1.4 if head else 1.0) * worth)
	var sc := int(ceil(float(st.scrap) * float(progress.mods.scrap) * (1.0 + 0.04 * (wave - 1)) * (1.25 if head else 1.0) * worth))
	progress.scrap += sc
	run.scrap += sc
	var ice := f.ice > 0.0
	if f.pos.distance_to(player.global_position) < 40.0 and not ice:
		fx.bleed(f.pos, st.alien, 0.7 + float(st.radius))
	medals.kill(f, cause, head)
	if cause in ["gun", "arc"] and player.ride == null or cause == "blast" and player.weapon == "launcher":
		count_gun(player.weapon, head)
	loot.killed(f, cause)
	loot.from_kill(f)
	if mine:
		hud.kill_ping()
		hud.points("+%d%s" % [xp, "  HEADSHOT" if head else ""], UI.AMBER if not head else Color(1.0, 0.5, 0.4))
		if cause == "s9":
			s9.killed()                # counts for everything but the next reward
		else:
			streaks.on_kill()
		progress.best_streak = maxi(progress.best_streak, streaks.count)
		player.on_kill()
		sfx.play("kill", 0.0 if not head else 1.5, 0.08)
		if head and randf() < float(progress.mods.chain):
			var at := f.body_pos()
			later(0.05, func(): blast(at, 3.6, 90.0 * horde.hp_scale * float(progress.mods.blast), "blast"))
	if cause == "dog":
		dog.learn(int(ceil(float(st.xp) * 0.4)))
		progress.count("dog_kills")
	give_xp(xp)
	if not ice:
		voice(f, "death")
	if f.name == "bloater" and ice:
		pass                       # frozen through: nothing left to burst
	elif f.name == "bloater":
		var at := f.body_pos()
		later(0.12, func(): _burst(at))
	elif Horde.BOSSES.has(f.who()):
		_boss_dead(f)
	elif f.name == "brute":
		pickups.drop("ammo", f.pos)
		if randf() < 0.5:
			pickups.drop("health", f.pos + Vector3(1, 0, 0))
	if f.elite != "":
		missions.elite_down(f)
	elif f.loot:
		missions.looter_down(f)
	elif missions.twist == "volatile" and randf() < 0.28 and not ice and f.name != "bloater":
		var at := f.body_pos()
		later(0.18, func():
			blast(at, 3.6, 95.0 * horde.hp_scale, "blast")
			if player.global_position.distance_to(at) < 3.2:
				player.take_hit(13.0, at, "blast"))
	if mine:
		pickups.maybe_power(f.pos)
	# Drops
	var luck := randf() / float(progress.mods.scrap)
	if phase == Phase.MISSION:
		luck *= 0.62            # no crate to go back to
	if st.alien and randf() < 0.045 + 0.02 * float(st.mass):
		pickups.drop("core", f.pos)
	elif luck < 0.030:
		pickups.drop("ammo", f.pos)
	elif luck < 0.046:
		pickups.drop("health", f.pos)
	elif luck < 0.056:
		pickups.drop("nade", f.pos)


func _burst(at: Vector3) -> void:
	fx.gib(at, true, 1.7)
	fx.part(Fx.RING, at, Vector3.ZERO, Vector2(1, 8), 0.35, Color(0.55, 1.0, 0.35, 0.8), true)
	sfx.play_at("burst", at, 3.0)
	for f: Horde.Foe in horde.around(at, 4.0):
		horde.hurt(f, 110.0 * horde.hp_scale, "blast", false, (f.pos - at).normalized(), 2.0)
	var d := player.global_position.distance_to(at)
	if d < 5.0:
		player.take_hit(38.0 * horde.damage_scale * (1.0 - d / 6.0), at, "bloater")


func _boss_dead(f: Horde.Foe) -> void:
	run.bosses += 1
	progress.bosses += 1
	var who := f.who()
	hud.banner(str(Horde.BOSSES[who][0]).trim_prefix("THE ") + " DOWN", {"matriarch": "The swarm has lost its mother", "colossus": "The ground can rest", "harbinger": "The sky is yours again", "titan": "Half the street went with it"}[who], Horde.BOSSES[who][1], 3.2, true)
	pickups.power(f.pos)
	sfx.play("boss_roar" if who != "harbinger" else "harbinger_hurt", 0.0, 0.0, 0.84)
	if who == "harbinger":
		for i in 5:
			later(0.2 + i * 0.35, func(): fx.explosion(f.body_pos() + fx.rnd(3.0), 6.0, Color(1.0, 0.5, 0.15)))
	sfx.duck(1.0)
	for i in 9:
		later(0.3 + i * 0.22, func(): fx.gib(f.body_pos() + fx.rnd(1.6 if not f.titan else 7.0), not f.titan, 1.6 if not f.titan else 3.4))
	for i in 5 + int(wave / 5.0):
		later(1.0 + i * 0.12, func(): pickups.drop("core", f.pos + fx.rnd(3.0) * Vector3(1, 0, 1)))


## Your side's explosions: they never hurt you.
func blast(at: Vector3, r: float, damage: float, cause: String) -> void:
	fx.explosion(at, r)
	if at.y < world.ground(at.x, at.z) + 2.0:
		debris.rubble(at, r)
	things.blast(at, r, damage)
	horde.brood.shake(at, r, damage)
	var d := player.global_position.distance_to(at)
	sfx.play_at("blast", at, 5.0)
	sfx.duck(clampf(1.0 - d / 26.0, 0.0, 0.85))
	player.shake = minf(1.0, player.shake + clampf(0.9 - d / 30.0, 0.0, 0.6))
	for f: Horde.Foe in horde.around(at, r):
		var k := clampf(1.0 - (f.body_pos().distance_to(at) - 0.8) / r, 0.0, 1.0)
		var dir := (f.pos - at).normalized()
		horde.hurt(f, damage * (0.35 + 0.65 * k), cause, false, dir, 3.0)
		if f.alive and k > 0.35 and randf() < 0.5:
			horde.sever(f, randi() % 4, dir * 1.5)
		if cause == "blast" and f.alive:
			hud.number(f.head_pos(), damage * (0.35 + 0.65 * k), false, false)


## A small explosion, from a round that bursts
func pop(at: Vector3, r: float, damage: float) -> void:
	fx.explosion(at, r * 0.75)
	sfx.play_at("blast", at, -3.0, 0.12, 1.45)
	player.shake = minf(0.5, player.shake + 0.10)
	things.blast(at, r, damage)
	for f: Horde.Foe in horde.around(at, r):
		horde.hurt(f, damage, "blast", false, (f.pos - at).normalized(), 2.0)


## Told once in a lifetime, at the moment it is of use.
func coach(id: String, text: String, seconds := 6.5) -> void:
	if Settings.hints and not progress.seen.has("c_" + id) and phase in [Phase.DEPLOY, Phase.DEFEND, Phase.MISSION, Phase.FALLBACK] and hud._hint_left <= 0.5:
		progress.seen["c_" + id] = 1
		hud.hint(text, seconds)


var _slow := 0.0
var _slow_to := 1.0
var _last_us := 0

## Time holds its breath for a moment. real seconds, at this share of the usual pace
func slow_down(pace: float, seconds: float) -> void:
	if Settings.slowmo and phase != Phase.TITLE:
		_slow = maxf(_slow, seconds)
		_slow_to = minf(_slow_to, pace) if _slow_to < 1.0 else pace


func _pace(real: float) -> void:
	if _slow > 0.0:
		_slow -= real
		Engine.time_scale = move_toward(Engine.time_scale, _slow_to, real * 9.0)
	elif Engine.time_scale != 1.0:
		_slow_to = 1.0
		Engine.time_scale = move_toward(Engine.time_scale, 1.0, real * 3.5)


## Somebody lost an arm or a leg to you.
func limb_off(f: Horde.Foe, limb: int) -> void:
	progress.count("limbs")
	if f.alive:
		hud.points("LEG OFF" if limb >= Horde.LEG_L else "ARM OFF", Color(1.0, 0.42, 0.30))
		if limb >= Horde.LEG_L:
			coach("crawl", "Without a leg they crawl. Use your KNIFE on anyone who is down: it ends them and gives you life back")


## Kills with each gun open up its camos.
func count_gun(id: String, head: bool) -> void:
	var before := Gunsmith.CAMOS.keys().filter(func(c): return Gunsmith.has_camo(progress, id, c))
	progress.count("k_" + id)
	if head:
		progress.count("h_" + id)
	for c: String in Gunsmith.CAMOS:
		if not before.has(c) and Gunsmith.has_camo(progress, id, c):
			progress.count("camos")
			toasts.add({"gun": id, "camo": c, "title": Gunsmith.CAMOS[c][0], "sub": "New camo for the %s" % str(Arsenal.LIST[id].name).to_lower(), "color": UI.AMBER, "over": "CAMO UNLOCKED"})
			sfx.play("loot_2", -2.0, 0.0)


func throw_grenade(at: Vector3, vel: Vector3) -> void:
	ordnance.frag(at, vel, 210.0 * float(progress.mods.blast) * (1.0 + 0.08 * (progress.level - 1)), 6.0 * sqrt(float(progress.mods.blast)))


func launch(at: Vector3, vel: Vector3, w: Dictionary) -> void:
	ordnance.shell(at, vel, w.damage, w.blast)


func missile(at: Vector3, r: float, damage: float, cause: String, from := Vector3.INF) -> void:
	ordnance.missile(at, r, damage, cause, from)


var _zap := -1.0

## Electricity meets water: it runs through the whole puddle, and through everybody who stands in it.
func electrify(at: Vector3, reach: float, damage: float, color := Color(0.45, 0.85, 1.0)) -> int:
	if _zap > fx.clock or not world.wet_at(at.x, at.z) or at.y > world.ground(at.x, at.z) + 1.4:
		return 0
	_zap = fx.clock + 0.30
	# The squares this water reaches, one after the other
	var start := Vector2i(int((at.x + 256.0) * 0.5), int((at.z + 256.0) * 0.5))
	var seen := {start: true}
	var open_: Array[Vector2i] = [start]
	var n := 0
	while n < open_.size() and open_.size() < 90:
		var c := open_[n]
		n += 1
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q := c + o
			if not seen.has(q) and Vector2(q - start).length() * 2.0 <= reach and world.wet_at(q.x * 2.0 - 255.0, q.y * 2.0 - 255.0):
				seen[q] = true
				open_.append(q)
	var spots: Array[Vector3] = []
	for c in open_:
		var x := c.x * 2.0 - 255.0
		var z := c.y * 2.0 - 255.0
		spots.append(Vector3(x, world.ground(x, z) + 0.06, z))
	for i in mini(int(14 * fx.amount) + 4, spots.size() * 2):
		var a: Vector3 = spots[randi() % spots.size()] + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		var b: Vector3 = spots[randi() % spots.size()] + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		if a.distance_to(b) < 6.5:
			later(randf() * 0.25, func(): fx.trail(a, b, color, 0.34, 0.11, 1.0 + randf()))
	for i in mini(6, spots.size()):
		fx.part(Fx.GLOW, spots[randi() % spots.size()] + Vector3(0, 0.1, 0), Vector3.ZERO, Vector2(2.2, 3.4), 0.30, Color(color, 0.35), true)
	fx.light(at + Vector3(0, 0.8, 0), color, 7.0, reach + 6.0, 0.35)
	sfx.play_at("tesla", at, 0.0, 0.08)
	var hit := 0
	for f: Horde.Foe in horde.around(at, reach + 1.0):
		if f.alive and not f.kind.st.has("fly") and seen.has(Vector2i(int((f.pos.x + 256.0) * 0.5), int((f.pos.z + 256.0) * 0.5))) and f.pos.y < world.ground(f.pos.x, f.pos.z) + 0.8:
			hit += 1
			horde.hurt(f, damage, "arc", false, Vector3.ZERO, 0.0)
			fx.sparkle(f.pos + Vector3(0, 0.5, 0), color, 3, 2.5)
			if f.alive and f.kind.crawls and not f.crawl and f.state == Horde.MOVE:
				f.state = Horde.HIT
				f.t = 0.0
				f.play(f.kind.clips.hit, 0.05)
	if hit >= 3:
		hud.points("SHORT CIRCUIT  x%d" % hit, color)
		progress.count("zapped", hit)
	return hit


## The storm picks somebody out of the crowd.
func bolt_from_the_blue(to := Vector3.INF) -> void:
	var at := to
	if at == Vector3.INF:
		var some: Array[Horde.Foe] = []
		for f in horde.foes:
			var d := f.pos.distance_to(player.global_position)
			if f.alive and not f.under and d > 11.0 and d < 48.0 and f.pos.y < world.ground(f.pos.x, f.pos.z) + 3.0:
				some.append(f)
		if some.is_empty():
			return
		at = some[randi() % some.size()].pos
	fx.sky_bolt(at)
	world.flash(1.0)
	sfx.play_at("thunder", at + Vector3(0, 4, 0), 14.0, 0.05, 1.15)
	sfx.play_at("blast", at, 2.0, 0.05, 1.3)
	player.shake = minf(1.0, player.shake + clampf(0.9 - at.distance_to(player.global_position) / 50.0, 0.0, 0.6))
	for f: Horde.Foe in horde.around(at, 4.5):
		horde.hurt(f, 260.0 * horde.hp_scale, "blast", false, (f.pos - at).normalized(), 3.0)
	things.blast(at, 4.0, 200.0)
	_zap = -1.0
	electrify(at, 12.0, 110.0 * horde.hp_scale, Color(0.70, 0.80, 1.0))


## Lightning that jumps on from f to its neighbours.
func chain(f: Horde.Foe, at: Vector3, damage: float, jumps: int, color: Color) -> void:
	var seen := {f.id: true}
	var from := at
	for i in jumps:
		var best: Horde.Foe
		var bd := 64.0
		for o: Horde.Foe in horde.around(from, 7.0):
			if not seen.has(o.id):
				var d := o.pos.distance_squared_to(from)
				if d < bd:
					bd = d
					best = o
		if best == null:
			return
		seen[best.id] = true
		var to := best.body_pos()
		fx.trail(from, to, Color(color, 0.9), 0.34, 0.09, 1.0 + randf())
		var dir := (to - from).normalized()
		horde.hurt(best, damage, "arc", false, dir, 0.4)
		from = to
		damage *= 0.8


## A brute or the Matriarch hits the ground.
func slam(at: Vector3, r: float, damage: float) -> void:
	at.y = world.height(at.x, at.z)
	fx.dust_ring(at, r)
	sfx.play_at("slam", at, 5.0)
	var d := Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()
	player.shake = minf(1.0, player.shake + clampf(1.0 - d / 26.0, 0.0, 0.8))
	if d < r and player.global_position.y < at.y + 2.0:
		player.take_hit(damage * (1.0 - 0.5 * d / r), at, "slam")
		var out := (player.global_position - at)
		out.y = 0.0
		player.velocity += out.normalized() * 9.0 + Vector3.UP * 4.0
	if relay_up and missions.id != "rescue" and Vector2(relay_pos.x - at.x, relay_pos.z - at.z).length() < r + 1.0:
		hurt_relay(damage * 1.6)
	if dog.at.distance_to(at) < r:
		dog.harm(damage)
	for q in missions.friends:
		if q.state == "follow" and q.foe.pos.distance_to(at) < r:
			missions.hurt_friend(q, damage * 1.2)


## She has screamed: another pack is on its way, and all of it runs.
func called(f: Horde.Foe) -> void:
	if phase_safe():
		return
	var n := mini(5 + int(wave / 2.0), 16)
	n = mini(n, horde.cap - horde.alive_count)
	if n > 0 and not plan.is_empty():
		_pack(n, player.global_position, 16.0, 46.0, 0.3 if relay_up else 0.0, "", 1.0)
	hud.points("SHE CALLED THEM", UI.RED)
	sfx.far_off("far_howl", 2.0)


## Something comes up through the street and throws you off your feet.
func burst_up(at: Vector3, r: float, damage: float) -> void:
	sfx.play_at("burst_up", at, 7.0)
	sfx.play_at("dig", at, 4.0)
	fx.dust_ring(at, r * 1.6)
	fx.mark(at, r * 0.9, Fx.BURNT, Color(0.30, 0.27, 0.25, 0.95), 16.0)
	for i in 16:
		fx.part(Fx.CHUNK, at + fx.rnd(0.9) * Vector3(1, 0.2, 1), fx.rnd(4.0) * Vector3(1, 0, 1) + Vector3(0, randf_range(5.0, 10.0), 0), Vector2(randf_range(0.18, 0.4), 0.2), 1.5, Color(0.17, 0.15, 0.13, 1.0), false, Vector3(1, 0, 0))
	for i in 9:
		fx.part(Fx.DUST, at + fx.rnd(0.8), fx.rnd(2.0) * Vector3(1, 0, 1) + Vector3(0, randf_range(2.0, 5.0), 0), Vector2(0.9, 3.2), 1.2, Color(0.40, 0.35, 0.29, 0.7))
	var d := Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()
	player.shake = minf(1.0, player.shake + clampf(0.8 - d / 20.0, 0.0, 0.6))
	if d < r and player.global_position.y < at.y + 1.7 and player.alive:
		player.take_hit(damage, at, "burrower")
		var out := (player.global_position - at) * Vector3(1, 0, 1)
		player.velocity += out.normalized() * 9.0 + Vector3.UP * 6.5


func boss_roar(f: Horde.Foe) -> void:
	sfx.play_at("boss_roar", f.pos, 9.0)
	sfx.duck(0.8)
	player.shake = minf(1.0, player.shake + 0.5)
	world.flash(0.8)
	for i in 7 + mini(8, int(wave / 2.0)):
		var p := _spot(f.pos, 4.0, 13.0)
		if p != Vector3.INF and horde.alive_count < horde.cap:
			var s := horde.spawn("skitter", p)
			s.alerted = true
			fx.rise(p, true)


func give_xp(n: int) -> void:
	run.xp += n
	var ups := progress.add_xp(n)
	if ups > 0:
		run.levels += ups
		sfx.play("levelup", 0.0, 0.0)
		hud.banner("LEVEL %d" % progress.level, "+%d ability point%s to spend in the Yard" % [progress.ap, "s" if progress.ap != 1 else ""], UI.GREEN, 2.4)


func second_wind() -> void:
	hud.banner("SECOND WIND", "On your feet", UI.GREEN, 2.0, true)
	sfx.play("respawn", 0.0, 0.0)
	fx.dust_ring(player.global_position, 6.0)
	for f: Horde.Foe in horde.around(player.global_position, 8.0):
		horde.hurt(f, 60.0 * horde.hp_scale, "streak", false, (f.pos - player.global_position).normalized(), 6.0)


func place_turret() -> void:
	if progress.rank("turret") <= 0 or turret_wait > 0.0 or player.in_yard or not player.alive:
		return
	turret_wait = 48.0
	streaks.unit("turret", float(progress.value("turret")))


func turret_wait_share() -> float:
	return turret_wait / 48.0


func turret_wait_steps() -> int:
	return int(turret_wait * 2.0)


func player_down(by: String) -> void:
	run.by = by
	_enter(Phase.DEAD)
	sfx.play("death", 0.0, 0.0)
	streaks.ready_list.clear()
	relay_up = false
	missions.active = false
	jobs.stop()
	player.carry(false)
	if _run_kept:
		progress.kept_run = {"wave": wave, "was": missions.id}      # back to the Yard before this wave, without the streak
	progress.save()
	if touch:
		touch.reset()
		touch.hide()
	later(2.6, func():
		sfx.heartbeat(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		menu.show_results())


# ---------------------------------------------------------------- voices

func voice(f: Horde.Foe, what: String) -> void:
	if phase == Phase.TITLE:
		return
	var d := f.pos.distance_to(player.global_position)
	if d > 45.0 or (what != "attack" and _voices > 0.0) or sfx.spare() < (3 if what == "idle" else 1):
		return
	_voices = 0.10
	var n := ""
	var db := 0.0
	match f.name:
		"walker":
			n = {"attack": "z_attack", "death": "z_death"}.get(what, "z_idle")
		"runner":
			n = {"attack": "r_attack", "death": "z_death"}.get(what, "r_idle")
		"bloater":
			n = {"attack": "z_attack", "death": "z_death"}.get(what, "bloat")
		"brute":
			n = "brute_attack" if what == "attack" else "brute"
			db = 4.0
		"skitter":
			n = {"attack": "k_attack", "death": "k_death"}.get(what, "k_idle")
		"stalker":
			n = {"attack": "a_attack", "death": "a_death", "shoot": "plasma"}.get(what, "a_idle")
		"drifter":
			n = {"attack": "a_attack", "death": "a_death", "shoot": "plasma"}.get(what, "d_idle")
		"matriarch":
			n = {"shoot": "plasma", "attack": "brute_attack"}.get(what, "elite")
			db = 6.0
		"screamer":
			n = {"attack": "r_attack", "death": "scream_die"}.get(what, "scream_idle")
		"burrower":
			n = {"attack": "bur_attack", "death": "bur_death"}.get(what, "bur_idle")
			db = 3.0
		"harbinger":
			n = {"death": "harbinger_hurt"}.get(what, "harbinger_call")
			db = 7.0
	# Big ones sound big
	var deep := 1.0 / lerpf(1.0, f.size, 0.7)
	if f.name == "bloater" and what != "idle":
		deep *= 0.66
	elif f.name == "matriarch":
		deep = 0.8
	sfx.play_at(n, f.pos + Vector3(0, 1.4, 0), db, 0.09, deep)


## A frozen enemy breaks apart
func shatter(f: Horde.Foe) -> void:
	fx.shatter(f.body_pos(), clampf(f.kind.height * f.size / 1.8, 0.6, 2.0))
	sfx.play_at("shatter", f.pos + Vector3(0, 1, 0), 3.0, 0.14)


func voice_at(n: String, at: Vector3) -> void:
	sfx.play_at(n, at, 0.0, 0.10)


# ---------------------------------------------------------------- menus

func near_station() -> String:
	if not player.in_yard:
		return ""
	for s: String in ["armory", "gear", "skills"]:
		var p: Array = world.data.stations[s]
		if Vector2(player.global_position.x - p[0], player.global_position.z - p[2]).length() < 4.2:
			return s
	return ""


func hud_action(id: String) -> void:
	if id.begins_with("streak"):
		streaks.use(int(id.trim_prefix("streak")))
	elif id.begins_with("shop:"):
		open_shop(id.trim_prefix("shop:"))
	elif id.begins_with("do:"):
		prompt(id.trim_prefix("do:"))
	elif id == "deploy":
		sfx.play("deploy", 0.0, 0.0)
		begin_wave()


## Something new stands in the Yard.
func built(id: String) -> void:
	_tune_in()
	var r := progress.base_rank(id)
	player.refresh()
	missions.home()
	truck.home()
	dog.home()
	hud.banner("%s   LEVEL %d" % [Base.LIST[id].name, r], Base.LIST[id].steps[r - 1], UI.GREEN, 3.0, true)
	sfx.play("levelup", 0.0, 0.0)
	missions.cheer()


## What you can do right where you stand. It shows up as a button while it lasts, and is gone again when you walk on:
## [{id, text, icon, color}]
func prompts() -> Array:
	var out := []
	if not player.alive or watching:
		return out
	if player.ride:
		if player.ride == truck and absf(truck.speed) < 9.0:
			out.append({"id": "getout", "text": "GET OUT", "icon": "exit", "color": UI.AMBER, "low": true})
		return out
	if s9.near(player.global_position) and not player.carrying:
		out.append({"id": "climb", "text": "CLIMB IN", "icon": "s9", "color": UI.AMBER})
	if truck.near(player.global_position) and not player.carrying:
		out.append({"id": "drive", "text": "DRIVE", "icon": "wheel", "color": UI.AMBER})
	if not loot.fresh.is_empty() and not player.in_yard and not player.carrying:
		out.append({"id": "hold", "text": "EQUIP %s" % Gunsmith.title(loot.fresh), "icon": "gun", "color": Gunsmith.color(loot.fresh)})
	if dog.near(player.global_position) and dog.foe == null and dog.state != Dog.DOWN and horde.around(player.global_position, 14.0).is_empty():
		out.append({"id": "pet", "text": "GOOD BOY", "icon": "paw", "color": Color(1.0, 0.62, 0.72)})
	if phase == Phase.YARD and player.in_yard and not settling:
		var at := base.near(player.global_position)
		if at == "wall":
			out.append({"id": "trophies", "text": "TROPHIES", "icon": "trophy", "color": UI.VIOLET})
		elif at != "":
			var r := progress.base_rank(at)
			var d: Dictionary = Base.LIST[at]
			if r == 0:
				out.append({"id": "base:" + at, "text": "BUILD THE %s" % d.name, "icon": "hammer", "color": UI.CYAN})
			elif at == "shop":
				out.append({"id": "shop:armory", "text": "GUNSMITH", "icon": "gun", "color": UI.AMBER})
			elif r < int(d.most):
				out.append({"id": "base:" + at, "text": "UPGRADE THE %s" % d.name, "icon": "hammer", "color": UI.CYAN})
	return out


func prompt(id: String) -> void:
	sfx.play("tap")
	if id.begins_with("base:"):
		shop.plot = id.trim_prefix("base:")
		open_shop("base")
	elif id == "hold":
		loot.hold_fresh()
	elif id == "pet":
		dog.pet()
	elif id == "climb":
		s9.enter()
	elif id == "drive":
		truck.enter()
	elif id == "getout":
		player.ride.leave()
	elif id == "trophies":
		open_shop("trophies")
	elif id.begins_with("shop:"):
		open_shop(id.trim_prefix("shop:"))


func open_shop(tab: String) -> void:
	if phase != Phase.YARD or settling or base.busy():
		return
	if touch:
		touch.reset()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	shop.open(tab)


func shop_closed() -> void:
	player.refresh()
	if not touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func pause() -> void:
	if phase in [Phase.TITLE, Phase.DEAD] or get_tree().paused:
		return
	if touch:
		touch.reset()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	menu.show_pause()


func resume() -> void:
	get_tree().paused = false
	if not touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and live and phase != Phase.TITLE and not shop.visible and "--no-pause" not in OS.get_cmdline_user_args():
		pause()
