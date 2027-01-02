class_name Settings
extends RefCounted
## Options, saved in the browser (or user://). Everything is static so any script can read it.

const PATH := "user://horde_settings.cfg"
const LOOK := 4                      # goes up when the graphics change so much that every phone has to be measured again

static var quality := 3              # 0 low, 1 medium, 2 high, 3 automatic, 4 ultra
static var auto_level := 1           # what "automatic" currently means: 0 low to 3 ultra
static var measured := 0.0           # how long this device needs for one picture, in milliseconds; 0: not known yet
static var look_sens := 1.0
static var aim_sens := 0.7
static var invert_y := false
static var fov := 78.0
static var volume := 0.9
static var music := 0.6
static var auto_fire := false        # phones: shoot by itself when an enemy is in the crosshair
static var aim_assist := true
static var hints := true
static var slowmo := true
static var numbers := true           # damage numbers
static var shake := 1.0
static var pad := false             # a controller was the last thing touched (not saved)


## How much detail to draw: 0 low, 1 medium, 2 high, 3 ultra
static func level() -> int:
	return auto_level if quality == 3 else mini(quality, 3)


static func load_saved() -> void:
	auto_level = 1 if is_phone() else 2
	var c := ConfigFile.new()
	c.load(PATH)
	var copy := ConfigFile.new()
	var text := kept("settings")
	if text != "" and copy.parse(text) == OK and float(copy.get_value("o", "stamp", 0.0)) > float(c.get_value("o", "stamp", 0.0)):
		c = copy
	if not c.has_section("o"):
		return
	quality = c.get_value("o", "quality", quality)
	if int(c.get_value("o", "look", 1)) == LOOK:
		auto_level = c.get_value("o", "auto_level", auto_level)
		measured = c.get_value("o", "measured", measured)
	look_sens = c.get_value("o", "look_sens", look_sens)
	aim_sens = c.get_value("o", "aim_sens", aim_sens)
	invert_y = c.get_value("o", "invert_y", invert_y)
	fov = c.get_value("o", "fov", fov)
	volume = c.get_value("o", "volume", volume)
	music = c.get_value("o", "music", music)
	auto_fire = c.get_value("o", "auto_fire", auto_fire)
	aim_assist = c.get_value("o", "aim_assist", aim_assist)
	hints = c.get_value("o", "hints", hints)
	slowmo = c.get_value("o", "slowmo", slowmo)
	numbers = c.get_value("o", "numbers", numbers)
	shake = c.get_value("o", "shake", shake)


static func save() -> void:
	var c := ConfigFile.new()
	for k: String in ["quality", "auto_level", "measured", "look_sens", "aim_sens", "invert_y", "fov", "volume", "music", "auto_fire", "aim_assist", "hints", "slowmo", "numbers", "shake"]:
		c.set_value("o", k, _get_static(k))
	c.set_value("o", "look", LOOK)
	c.set_value("o", "stamp", Time.get_unix_time_from_system())
	c.save(PATH)
	keep("settings", c.encode_to_text())


## A browser writes files a moment later, so closing the page right away could lose the last change.
## This second copy is written at once; when loading, the newer of the two counts.
static func keep(key: String, text: String) -> void:
	js("try { localStorage.setItem(%s, %s) } catch (e) {}" % [JSON.stringify("ironyard-horde." + key), JSON.stringify(text)])


static func kept(key: String) -> String:
	var t: Variant = js("(() => { try { return localStorage.getItem(%s) || '' } catch (e) { return '' } })()" % JSON.stringify("ironyard-horde." + key))
	return t if t is String else ""


static func _get_static(k: String) -> Variant:
	match k:
		"quality": return quality
		"auto_level": return auto_level
		"measured": return measured
		"look_sens": return look_sens
		"aim_sens": return aim_sens
		"invert_y": return invert_y
		"fov": return fov
		"volume": return volume
		"music": return music
		"auto_fire": return auto_fire
		"aim_assist": return aim_assist
		"hints": return hints
		"slowmo": return slowmo
		"numbers": return numbers
		"shake": return shake
	return null


## Run a line of script in the page the game sits in (nothing happens outside a browser).
static func js(code: String) -> Variant:
	return JavaScriptBridge.eval(code, true) if OS.has_feature("web") else null


## Phones and tablets: the main pointer is a finger. A laptop with a touchscreen still counts as a computer.
static func is_phone() -> bool:
	if OS.has_feature("web"):
		if OS.has_feature("web_android") or OS.has_feature("web_ios"):
			return true
		return bool(js("matchMedia('(pointer: coarse)').matches && !matchMedia('(any-pointer: fine)').matches"))
	return OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()


static var edges := Vector4.ZERO      # left, top, right, bottom: room for notches and rounded corners, in screen units


## Ask the browser how much of each side the phone's notch and home bar cover.
static func read_edges(view: Vector2) -> void:
	edges = Vector4.ZERO
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--edges="):
			var t := a.trim_prefix("--edges=").split(",")
			edges = Vector4(float(t[0]), float(t[1]), float(t[2]), float(t[3]))
	var got = js("window.safeEdges ? safeEdges() : ''")
	if got is String and (got as String).contains(","):
		var t := (got as String).split(",")
		var k := view.x / maxf(1.0, float(t[4]))
		edges = Vector4(float(t[0]), float(t[1]), float(t[2]), float(t[3])) * k
