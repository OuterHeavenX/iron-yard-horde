class_name Air
extends Node
## Light that hangs in the air: sunbeams between the houses, a glow round every lamp, mist that drifts over the
## ground and lights up when something explodes in it. It is worked out once per picture on a small canvas, cut into
## slices of depth (shaders/air.gdshader); every surface then looks up how much of it lies between itself and the
## camera (shaders/air.gdshaderinc). So it costs about the same whatever is on the screen.

const FAR := 430.0
const FIRST := 0.8

var view: SubViewport
var mat: ShaderMaterial
var world: World
var _tex: ViewportTexture
var _slices := 24
var _wind := Vector2.ZERO
var _last := 0
# What the night asks for; see weather.gd
var thick := 0.0036
var mist := 0.02
var mist_top := 2.2


func setup(w: World) -> void:
	world = w
	view = SubViewport.new()
	view.use_hdr_2d = true
	view.transparent_bg = true
	view.disable_3d = true
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	add_child(view)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/air.gdshader")
	for k: String in ["air_map", "air_light", "noise"]:
		mat.set_shader_parameter(k, load("res://assets/world/%s.png" % k))
	r.material = mat
	view.add_child(r)
	_tex = view.get_texture()
	RenderingServer.global_shader_parameter_set("air_tex", _tex.get_rid())
	RenderingServer.frame_pre_draw.connect(_follow)
	get_viewport().size_changed.connect(size_up)
	size_up()


## Cut the canvas to the shape of the screen: the same number of little tiles, whatever phone it is.
func size_up() -> void:
	var q := Settings.level()
	var s := get_viewport().get_visible_rect().size
	var wide := s.x / maxf(1.0, s.y)
	_slices = [14, 20, 24, 28][mini(q, 3)]
	var cells: float = [3600.0, 7200.0, 11500.0, 16000.0][mini(q, 3)]       # pixels in one tile
	var th := int(sqrt(cells / wide))
	var tw := int(th * wide)
	var across := [4, 5, 6, 7][mini(q, 3)] as int
	var down := ceili(float(_slices) / across)
	view.size = Vector2i(tw * across, th * down)
	(view.get_child(0) as Control).size = view.size
	var deeper := pow(FAR / FIRST, 1.0 / (_slices - 2))
	mat.set_shader_parameter("grid", Vector4(across, down, _slices, deeper))
	mat.set_shader_parameter("tile", Vector2(tw, th))
	mat.set_shader_parameter("first", FIRST)
	var rs := RenderingServer
	# Slice 1 ends at FIRST, slice 2 at FIRST * deeper, and so on: the first tile is the air right at your eye
	rs.global_shader_parameter_set("air_grid", Vector4(across, down, _slices - 1, 1.0 / log(deeper)))
	rs.global_shader_parameter_set("air_edge", Vector4(0.5 / tw, 0.5 / th, FIRST / deeper, 0.0))


## Right before the picture is drawn, when the camera stands where it will be.
func _follow() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var now := Time.get_ticks_usec()
	var dt := minf((now - _last) / 1e6, 0.1)
	_last = now
	_wind += Vector2(0.0045, 0.0028) * dt * (1.0 + 2.0 * float(world.weather.raining()))
	var s := get_viewport().get_visible_rect().size
	var b := cam.global_basis.orthonormalized()
	var up := tan(deg_to_rad(cam.fov) * 0.5)
	mat.set_shader_parameter("eye", cam.global_position)
	mat.set_shader_parameter("ray_x", b.x * up * s.x / maxf(1.0, s.y))
	mat.set_shader_parameter("ray_y", b.y * up)
	mat.set_shader_parameter("ray_z", -b.z)
	mat.set_shader_parameter("wind", Vector3(_wind.x, _wind.y, 0.0))
	RenderingServer.global_shader_parameter_set("view_x", b.x / (up * s.x / maxf(1.0, s.y)))
	RenderingServer.global_shader_parameter_set("view_y", b.y / up)
	RenderingServer.global_shader_parameter_set("view_z", -b.z)


func night(sun: Vector3, fog: Vector3, thick_: float, mist_: float, top: float, lamps: float, g: float) -> void:
	mat.set_shader_parameter("sun_col", sun)
	mat.set_shader_parameter("fog_col", fog)
	mat.set_shader_parameter("thick", thick_)
	mat.set_shader_parameter("mist", mist_)
	mat.set_shader_parameter("mist_top", top)
	mat.set_shader_parameter("lamps", lamps)
	mat.set_shader_parameter("glow_from", g)
