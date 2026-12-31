class_name Props
extends RefCounted
## Loads the machines built in Blender and dresses them in the shared shader.
## Everything loaded once stays loaded, so nothing is read from the pack in the middle of a fight.

static var _mats := {}
static var _scenes := {}


static func material(name: String) -> ShaderMaterial:
	if not _mats.has(name):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/prop.gdshader")
		m.set_shader_parameter("albedo_tex", load("res://assets/%s_albedo.png" % name))
		m.set_shader_parameter("nre_tex", load("res://assets/%s_nre.png" % name))
		_mats[name] = m
	return _mats[name]


static func scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load("res://assets/%s.glb" % path)
	return _scenes[path]


static func make(name: String, folder := "gadgets", own_material := false) -> Node3D:
	var path := "%s/%s" % [folder, name]
	var n: Node3D = scene(path).instantiate()
	var m := material(path)
	if own_material:
		m = m.duplicate()
	for c in n.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).material_override = m
	n.set_meta("mat", m)
	return n


## One colour with a glowing edge, for small things.
static func plain(color: Color, glow: Color, power: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/simple.gdshader")
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("glow_power", power)
	return m
