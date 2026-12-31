class_name GunView
extends SubViewportContainer
## The chosen gun, turning slowly, with its parts and paint. Drag it to look at it from another side.

const SHOWROOM := preload("res://shaders/showroom.gdshader")     # stay loaded, so that they are only built once
const SWATCH := preload("res://shaders/swatch.gdshader")

var _vp := SubViewport.new()
var _cam := Camera3D.new()
var _turn := Node3D.new()
var _gun: Node3D
var _id := ""
var _mats: Array[ShaderMaterial] = []
var _box := AABB()
var _t := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _held := false


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.y = 120
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_vp.handle_input_locally = false
	add_child(_vp)
	_vp.add_child(_cam)
	_vp.add_child(_turn)
	_cam.fov = 24.0
	_cam.near = 0.05
	_cam.far = 20.0


## fitted: slot -> part. glow: colour of the rim (element or rarity)
func display(id: String, fitted: Dictionary, camo: String, glow := Color.BLACK) -> void:
	if id != _id:
		if _gun:
			_gun.free()
		_id = id
		_gun = Props.scene("guns/" + id).instantiate()
		_turn.add_child(_gun)
		_mats = [_mat(id), _mat("parts")]
		_yaw = 0.0
		_pitch = 0.0
		_box = AABB()
		for c: MeshInstance3D in _gun.find_children("*", "MeshInstance3D", true, false):
			c.material_override = _mats[0]
			_box = c.get_aabb() if _box.size == Vector3.ZERO else _box.merge(c.get_aabb())
	var groups := {}
	var marks := {}
	for c in _gun.find_children("*", "Node3D", true, false):
		if c.has_meta("part"):
			continue
		if c is MeshInstance3D:
			groups[str(c.name)] = c
		else:
			marks[str(c.name)] = (c as Node3D).position
	Gunsmith.fit(_gun, id, fitted, groups, {}, marks, _mats[1])
	for m in _mats:
		Gunsmith.coat(m, camo)
		m.set_shader_parameter("element", Vector3(glow.r, glow.g, glow.b))
	_gun.position = -_box.get_center() - Vector3(0, 0, 0.03 if fitted.get("muzzle", "") != "silencer" else -0.05)
	_place()


func _mat(name_: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHOWROOM
	m.set_shader_parameter("albedo_tex", load("res://assets/guns/%s_albedo.png" % name_))
	m.set_shader_parameter("nre_tex", load("res://assets/guns/%s_nre.png" % name_))
	return m


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = e.pressed
	elif e is InputEventMouseMotion and _held:
		_yaw += e.relative.x * 0.010
		_pitch = clampf(_pitch + e.relative.y * 0.006, -0.7, 0.9)


func _process(dt: float) -> void:
	if not is_visible_in_tree() or _gun == null:
		return
	if not _held:
		_t += dt
	_place()


func _place() -> void:
	_turn.rotation = Vector3(0, PI * 0.5 + _yaw + 0.30 * sin(_t * 0.55), 0)
	var a := maxf(0.2, size.x / maxf(1.0, size.y))
	var h := tan(deg_to_rad(_cam.fov) * 0.5)
	var d := maxf(_box.size.z * 0.56 / (h * a), _box.size.y * 0.60 / h)
	var tilt := 0.16 + _pitch
	_cam.look_at_from_position(Vector3(0, sin(tilt), cos(tilt)) * d, Vector3.ZERO)
