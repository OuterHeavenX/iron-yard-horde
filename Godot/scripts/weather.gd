class_name Weather
extends Node3D
## Five nights, one for every five waves. Each has its own light, sky, air and weather.

const NIGHTS := [
	{"name": "LAST LIGHT", "haze_c": Vector3(0.070, 0.074, 0.140), "haze": 0.0038, "mist": 0.020, "top": 2.0, "beam": Vector3(1.0, 0.50, 0.22) * 0.215, "halo": 0.40, "glare": 0.64, "up": Vector3(0.34, 0.385, 0.66), "down": Vector3(0.20, 0.155, 0.15), "side": Vector3(0.62, 0.27, 0.15), "sky": Vector4(1, 1, 1, 0), "rim": Color(0.36, 0.25, 0.26),
		"sun": Color(1.0, 0.71, 0.46), "power": 2.8, "fog": Color(0.40, 0.34, 0.44), "thick": 0.0036, "wet": 0.8, "gap": Vector2(9, 24), "air": ""},
	{"name": "BLOOD MOON", "haze_c": Vector3(0.072, 0.034, 0.062), "haze": 0.0042, "mist": 0.026, "top": 2.2, "beam": Vector3(1.0, 0.22, 0.12) * 0.24, "halo": 0.36, "glare": 0.60, "up": Vector3(0.35, 0.33, 0.55), "down": Vector3(0.21, 0.155, 0.20), "side": Vector3(0.66, 0.20, 0.13), "sky": Vector4(0.94, 0.50, 0.50, 0.50), "rim": Color(0.29, 0.13, 0.16),
		"sun": Color(1.0, 0.44, 0.28), "power": 2.4, "fog": Color(0.32, 0.165, 0.215), "thick": 0.0045, "wet": 0.8, "gap": Vector2(14, 30), "air": "embers", "moon": Vector3(0.16, 0.36, -0.92), "moon_size": 0.105, "moon_color": Color(1.0, 0.30, 0.16)},
	{"name": "THE STORM", "haze_c": Vector3(0.066, 0.098, 0.150), "haze": 0.0064, "mist": 0.022, "top": 3.0, "beam": Vector3(0.50, 0.66, 1.0) * 0.14, "halo": 0.34, "glare": 0.50, "up": Vector3(0.40, 0.48, 0.64), "down": Vector3(0.22, 0.235, 0.27), "side": Vector3(0.20, 0.23, 0.30), "sky": Vector4(0.52, 0.62, 0.78, 0.85), "rim": Color(0.18, 0.22, 0.28),
		"sun": Color(0.62, 0.74, 1.0), "power": 0.9, "fog": Color(0.27, 0.325, 0.42), "thick": 0.0082, "wet": 1.7, "gap": Vector2(2.5, 8), "air": "rain"},
	{"name": "THE BLOOM", "haze_c": Vector3(0.030, 0.100, 0.082), "haze": 0.0052, "mist": 0.036, "top": 2.6, "beam": Vector3(0.66, 0.42, 1.0) * 0.17, "halo": 0.34, "glare": 0.60, "up": Vector3(0.29, 0.50, 0.55), "down": Vector3(0.22, 0.32, 0.21), "side": Vector3(0.50, 0.24, 0.66), "sky": Vector4(0.60, 0.92, 0.86, 0.60), "rim": Color(0.16, 0.30, 0.26),
		"sun": Color(0.80, 0.56, 1.0), "power": 1.9, "fog": Color(0.17, 0.33, 0.29), "thick": 0.0064, "wet": 1.0, "gap": Vector2(8, 20), "air": "spores", "moon": Vector3(-0.42, 0.40, 0.81), "moon_size": 0.07, "moon_color": Color(0.55, 1.0, 0.80)},
	{"name": "ASH DAWN", "haze_c": Vector3(0.150, 0.140, 0.180), "haze": 0.0052, "mist": 0.018, "top": 3.0, "beam": Vector3(1.0, 0.66, 0.40) * 0.25, "halo": 0.26, "glare": 0.64, "up": Vector3(0.52, 0.55, 0.72), "down": Vector3(0.28, 0.24, 0.23), "side": Vector3(0.66, 0.44, 0.30), "sky": Vector4(1.35, 1.22, 1.16, 0.40), "rim": Color(0.52, 0.44, 0.42),
		"sun": Color(1.0, 0.84, 0.66), "power": 3.3, "fog": Color(0.60, 0.53, 0.54), "thick": 0.0062, "wet": 0.5, "gap": Vector2(30, 60), "air": "ash"}]
const AIR := {
	"rain": {"box": Vector3(15, 10, 15), "fall": Vector3(2.2, -20.0, 0.8), "size": Vector2(0.014, 0.70), "sway": 0.0, "color": Color(0.80, 0.88, 1.0, 0.42), "glow": 1.25, "dot_shape": 0.0, "twinkle": 0.0, "n": 1.0},
	"embers": {"box": Vector3(22, 12, 22), "fall": Vector3(0.7, 0.55, 0.3), "size": Vector2(0.034, 0.034), "sway": 0.7, "color": Color(1.0, 0.42, 0.14, 0.85), "glow": 3.0, "dot_shape": 1.0, "twinkle": 0.8, "n": 0.32},
	"spores": {"box": Vector3(22, 11, 22), "fall": Vector3(0.15, 0.18, -0.2), "size": Vector2(0.050, 0.050), "sway": 1.1, "color": Color(0.45, 1.0, 0.72, 0.75), "glow": 2.2, "dot_shape": 1.0, "twinkle": 0.6, "n": 0.42},
	"ash": {"box": Vector3(20, 12, 20), "fall": Vector3(0.5, -0.8, 0.2), "size": Vector2(0.036, 0.036), "sway": 0.6, "color": Color(0.86, 0.84, 0.84, 0.72), "glow": 0.8, "dot_shape": 1.0, "twinkle": 0.0, "n": 0.55}}

const LAMPS := 1.7                # as in project.godot

var world: World
var now := -1
var gap := Vector2(9, 24)
var _air: MultiMeshInstance3D
var _mat: ShaderMaterial


static func night_of(wave: int) -> int:
	var i := int((wave - 1) / 5.0)
	return i if i < NIGHTS.size() else 1 + (i - 1) % (NIGHTS.size() - 1)


func setup(w: World) -> void:
	world = w
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = 1300
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/weather.gdshader")
	_air = MultiMeshInstance3D.new()
	_air.multimesh = mm
	_air.material_override = _mat
	_air.custom_aabb = AABB(Vector3(-300, -60, -300), Vector3(600, 200, 600))
	_air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_air)
	_air.hide()


func set_night(i: int) -> void:
	if i == now:
		return
	now = i
	var n: Dictionary = NIGHTS[i]
	var rs := RenderingServer
	rs.global_shader_parameter_set("amb_up", n.up)
	rs.global_shader_parameter_set("amb_down", n.down)
	rs.global_shader_parameter_set("amb_side", n.side)
	rs.global_shader_parameter_set("sky_grade", n.sky)
	var k: float = n.power / 2.8
	rs.global_shader_parameter_set("sun_tone", Vector3(n.sun.r, n.sun.g, n.sun.b) * k)
	world.sun.light_color = n.sun
	world.sun.light_energy = n.power
	_air_as(n.beam, n.haze_c, n.haze, n.mist, n.top, n.halo, n.glare)
	world.sky_mat.set_shader_parameter("haze", n.rim)
	var m: Vector3 = (n.get("moon", Vector3.UP) as Vector3).normalized()
	world.sky_mat.set_shader_parameter("moon", Vector4(m.x, m.y, m.z, float(n.get("moon_size", 0.0))))
	world.sky_mat.set_shader_parameter("moon_color", n.get("moon_color", Color.WHITE))
	for f: String in ["ground", "floor", "litter", "mirror", "mirror_floor"]:
		(world.mats[f] as ShaderMaterial).set_shader_parameter("wet", n.wet)
	rs.global_shader_parameter_set("rain", 1.0 if n.air == "rain" else 0.0)
	gap = n.gap
	world.grade(i)
	apply_quality()


func apply_quality() -> void:
	if now < 0:
		return
	var kind: String = NIGHTS[now].air
	_air.visible = kind != ""
	if kind == "":
		return
	var a: Dictionary = AIR[kind]
	for p: String in ["box", "fall", "size", "sway", "color", "glow", "dot_shape", "twinkle"]:
		_mat.set_shader_parameter(p, a[p])
	_air.multimesh.visible_instance_count = int(1300 * float(a.n) * [0.30, 0.52, 0.75, 1.0][Settings.level()])


## What a wave can do to the night it falls in: fog you can lose a bus in, or a city without power.
func twist(t: String) -> void:
	var i := now
	now = -1
	set_night(i)
	var n: Dictionary = NIGHTS[i]
	var rs := RenderingServer
	rs.global_shader_parameter_set("lamp_power", LAMPS)
	_torch = 1.0
	match t:
		"fog":
			_air_as(n.beam * 0.5, (n.haze_c as Vector3).lerp(Vector3(0.17, 0.19, 0.22), 0.6), 0.040, 0.05, 5.0, float(n.halo) * 1.1, 0.5)
		"blackout":
			rs.global_shader_parameter_set("lamp_power", LAMPS * 0.05)
			for k: String in ["up", "down", "side"]:
				rs.global_shader_parameter_set("amb_" + k, (NIGHTS[i][k] as Vector3) * 0.66)
			rs.global_shader_parameter_set("sun_tone", Vector3(NIGHTS[i].sun.r, NIGHTS[i].sun.g, NIGHTS[i].sun.b) * float(NIGHTS[i].power) / 2.8 * 0.24)
			world.sun.light_energy = float(NIGHTS[i].power) * 0.24
			_air_as(n.beam * 0.30, n.haze_c * 0.42, n.haze, float(n.mist) * 1.5, n.top, n.halo, n.glare)
			_torch = 4.2
		"meteors":
			_air_as((n.beam as Vector3).lerp(Vector3(0.9, 0.36, 0.14), 0.5), (n.haze_c as Vector3).lerp(Vector3(0.24, 0.09, 0.045), 0.45), n.haze, n.mist, n.top, n.halo, n.glare)
		"lowgrav":
			_air_as((n.beam as Vector3).lerp(Vector3(0.45, 0.28, 0.9), 0.5), (n.haze_c as Vector3).lerp(Vector3(0.12, 0.07, 0.23), 0.5), n.haze, float(n.mist) * 1.3, 4.0, n.halo, n.glare)


func _air_as(beam: Vector3, haze: Vector3, thick: float, mist: float, top: float, halo: float, glare: float) -> void:
	if world.air:
		world.air.night(beam, haze, thick, mist, top, halo, glare)


var _torch := 1.0
func torch() -> float:
	return _torch * NIGHTS[maxi(now, 0)].get("torch", 3.4)


func raining() -> bool:
	return now >= 0 and NIGHTS[now].air == "rain"
