class_name Horde
extends Node3D
## Every zombie and alien: finding a way to you, attacking, being shot, and being drawn.
##
## One MultiMesh per kind and level of detail, so a hundred enemies are a couple of dozen
## draw calls. Close enemies think every frame, distant ones every second to fourth frame.

signal died(foe: Foe, cause: String, head: bool)

const KINDS := ["walker", "runner", "bloater", "brute", "skitter", "stalker", "drifter", "matriarch", "survivor", "screamer", "burrower", "harbinger"]
const CLIMB := 2.7
const O8 := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
const FLOW_R := 40              # the exact way to the player is known this many metres around them
const FLOW_W := FLOW_R * 2 + 1

enum {SPAWN, MOVE, ATTACK, SHOOT, HIT, CLIMBING, ROAR, DYING, LEAP, SCREAM, UNDER, RISE, DIVE, AIR, TRIP, DOWN, GETUP}
enum {ARM_L, ARM_R, LEG_L, LEG_R}      # what can be shot off: forearms and shins

## hp, damage: before wave scaling. reach: metres. every: seconds between attacks. mass: resists knockback.
const STATS := {
	"walker": {"hp": 62.0, "speed": 1.85, "gait": "walk", "damage": 12.0, "reach": 1.75, "every": 1.5, "strike": 0.45, "radius": 0.36, "mass": 1.0, "xp": 10, "scrap": 5, "alien": false},
	"runner": {"hp": 48.0, "speed": 5.3, "gait": "run", "damage": 9.0, "reach": 1.7, "every": 1.1, "strike": 0.45, "radius": 0.34, "mass": 0.9, "xp": 14, "scrap": 7, "alien": false},
	"bloater": {"hp": 190.0, "speed": 1.7, "gait": "run", "damage": 16.0, "reach": 1.9, "every": 1.8, "strike": 0.45, "radius": 0.55, "mass": 2.2, "xp": 26, "scrap": 13, "alien": false},
	"brute": {"hp": 900.0, "speed": 3.5, "gait": "run", "damage": 34.0, "reach": 3.0, "every": 2.4, "strike": 0.55, "radius": 0.75, "mass": 6.0, "xp": 120, "scrap": 60, "alien": false},
	"skitter": {"hp": 30.0, "speed": 6.3, "gait": "run", "damage": 7.0, "reach": 1.8, "every": 0.9, "strike": 0.4, "radius": 0.42, "mass": 0.7, "xp": 14, "scrap": 6, "alien": true},
	"stalker": {"hp": 150.0, "speed": 4.6, "gait": "run", "damage": 15.0, "reach": 2.2, "every": 1.3, "strike": 0.45, "radius": 0.45, "mass": 1.4, "xp": 40, "scrap": 18, "alien": true, "ranged": 26.0, "shot": 13.0, "shot_every": 2.6, "bolt": 19.0},
	"drifter": {"hp": 95.0, "speed": 4.4, "gait": "run", "damage": 12.0, "reach": 2.2, "every": 1.6, "strike": 0.45, "radius": 0.6, "mass": 0.8, "xp": 36, "scrap": 16, "alien": true, "ranged": 32.0, "shot": 11.0, "shot_every": 3.2, "bolt": 11.0, "fly": 3.4},
	"matriarch": {"hp": 6600.0, "speed": 3.0, "gait": "walk", "damage": 46.0, "reach": 6.2, "every": 2.6, "strike": 0.5, "radius": 1.9, "mass": 80.0, "xp": 1500, "scrap": 800, "alien": true, "ranged": 60.0, "shot": 17.0, "shot_every": 5.0, "bolt": 16.0},
	"screamer": {"hp": 125.0, "speed": 4.4, "gait": "run", "damage": 11.0, "reach": 1.75, "every": 1.4, "strike": 0.45, "radius": 0.34, "mass": 0.9, "xp": 48, "scrap": 24, "alien": false},
	"burrower": {"hp": 380.0, "speed": 7.4, "gait": "run", "damage": 24.0, "reach": 4.3, "every": 1.5, "strike": 0.5, "radius": 0.62, "mass": 9.0, "xp": 95, "scrap": 44, "alien": true},
	"harbinger": {"hp": 7600.0, "speed": 13.0, "gait": "run", "damage": 30.0, "reach": 5.0, "every": 3.0, "strike": 0.5, "radius": 2.1, "mass": 90.0, "xp": 1900, "scrap": 950, "alien": true, "fly": 13.0},
	"survivor": {"hp": 100.0, "speed": 5.4, "gait": "run", "damage": 0.0, "reach": 1.0, "every": 9.0, "strike": 0.5, "radius": 0.34, "mass": 1.0, "xp": 0, "scrap": 0, "alien": false},
}

## name, colour, what the bar says
const BOSSES := {
	"matriarch": ["THE MATRIARCH", UI.VIOLET, "SHOOT THE GLOWING HEART"],
	"colossus": ["THE COLOSSUS", UI.RED, "AIM FOR THE HEAD. STAY OUT OF THE RINGS"],
	"harbinger": ["THE HARBINGER", UI.AMBER, "SHOOT IT DOWN, THEN GO FOR THE FURNACE"],
	"titan": ["THE TITAN", UI.RED, "THE HEAD IS THE WEAK SPOT. MIND ITS FEET"],
}
const GLOWS := {"burrower": Color(0.45, 1.0, 0.20), "harbinger": Color(1.0, 0.50, 0.14), "screamer": Color(0.75, 0.95, 1.0)}
const MOST := {"matriarch": 2, "harbinger": 2, "survivor": 28, "burrower": 14, "screamer": 16}


class Clip:
	var row: int
	var n: int
	var dur: float
	var loop: bool
	var speed: float


class Kind:
	var name: String
	var index: int
	var st: Dictionary
	var clips := {}
	var head: PackedVector3Array      # head centre, one for each animation row
	var body: PackedVector3Array      # chest centre
	var head_r: float
	var height: float
	var meshes: Array[MultiMesh] = []
	var nodes: Array[MultiMeshInstance3D] = []
	var count := [0, 0, 0]
	var shade: MultiMesh              # the same bodies again, as shadows on the street
	var shade_node: MultiMeshInstance3D
	var shades := 0
	var gait_walk: Clip
	var gait_run: Clip
	var limbs := PackedInt32Array()   # both ends of both forearms and both shins in every frame, in millimetres
	var crawls := false

	## One end of a limb, seen from the body's own place. part: 0 to 7, elbow hand elbow hand knee foot knee foot
	func limb(row: int, part: int) -> Vector3:
		var i := (row * 8 + part) * 3
		return Vector3(limbs[i], limbs[i + 1], limbs[i + 2]) * 0.001


## A piece of somebody, on its way through the air
class Piece:
	var kind: Kind
	var flags := 0.0
	var row := 0.0
	var tint := Color.WHITE
	var size := 1.0
	var from := Transform3D.IDENTITY  # where the body stood when it came off
	var middle := Vector3.ZERO        # the middle of the piece then
	var pos := Vector3.ZERO           # and now
	var vel := Vector3.ZERO
	var turn := Basis.IDENTITY
	var axis := Vector3.RIGHT
	var spin := 0.0
	var t := 0.0
	var hits := 0
	var still := false
	var alien := false


class Foe:
	var kind: Kind
	var name: String
	var id: int
	var pos: Vector3
	var push := Vector3.ZERO          # knockback
	var air := Vector3.ZERO           # a body on its way through the air
	var roll := 0.0
	var spin := 0.0
	var axis := Vector3.RIGHT
	var bounced := 0
	var was := 0                      # what it was doing when it died
	var gold := false                 # turned to gold (a power of some guns, and the trophies)
	var above := 99.0                 # how long a burrower has been out of the ground
	var fall := 0.0
	var yaw := 0.0
	var size := 1.0
	var hp := 1.0
	var max_hp := 1.0
	var state := 0
	var t := 0.0                      # seconds in this state
	var due := 0.0                    # time owed while thinking less often
	var alive := true
	var hunts_relay := false
	var speed := 1.0
	var speed_mul := 1.0
	var lane := 0.0                   # leans left or right of the shortest way, so crowds spread out
	var clip: Clip
	var frame := 0.0                  # position in the clip, in frames
	var rate := 1.0
	var old_row := 0.0
	var mixing := 0.0
	var flash := 0.0
	var headless := false
	var dissolve := 0.0
	var tint := Color.WHITE
	var cool := 0.0
	var shot_cool := 2.0
	var struck := false
	var sep := Vector2.ZERO
	var dir := Vector2.ZERO
	var climb_to := 0.0
	var vel := Vector3.ZERO           # carries the drawing on between thoughts
	var seen_at := Vector3.ZERO
	var stuck := 0.0
	var detour := 0.0                 # going round something the map's routes missed
	var burn := 0.0
	var burn_dps := 0.0
	var chill := 0.0
	var ice := 0.0                    # frozen solid for this many seconds
	var iced := false                 # this freeze has already had it
	var cell_next := -1
	var alerted := false
	var wander := false
	var groan := 0.0
	var damage := 1.0
	var roar_cool := 9.0
	var enraged := false
	var gone := false                 # vanished (gibbed or burnt), waiting to be dropped
	var from_dir := Vector3.ZERO
	var elite := ""                   # marked: what is special about it (see Missions.AFFIX)
	var title := ""
	var big := false                  # the Colossus
	var titan := false                # as tall as the houses (titan.gd)
	var loot := false                 # carries a bag and runs from you
	var leap_from := Vector3.ZERO
	var leap_to := Vector3.ZERO
	var leap_cool := 7.0
	# the newer ones (brood.gd)
	var under := false                # below the street: cannot be seen or hit
	var angry := 0.0                  # driven on by a scream
	var mode := ""
	var last := ""
	var stage := 0
	var clock := 0.0
	var spot := Vector3.ZERO
	var go := Vector3.ZERO
	var angle := 0.0
	var side := 1.0
	var quarter := 3
	# what is left of it
	var lost := 0                     # a bit for each limb that is gone
	var limb_hurt := [0.0, 0.0, 0.0, 0.0]
	var crawl := false
	var down := 0.0                   # seconds on its back
	var drip := 0.0

	func who() -> String:
		return "titan" if titan else ("colossus" if big else name)

	func play(c: Clip, blend := 0.16) -> void:
		if c == clip and c.loop:
			return
		if clip:
			old_row = row_now()
			mixing = 1.0 if blend > 0.0 else 0.0
		clip = c
		frame = 0.0
		rate = float(c.n) / c.dur

	func row_now() -> float:
		var f := frame
		if clip.loop:
			f = fmod(f, float(clip.n))
		else:
			f = minf(f, float(clip.n) - 1.02)
		return float(clip.row) + f

	func done() -> bool:
		return frame >= float(clip.n) - 1.0

	func state_was_low() -> bool:
		return was not in [TRIP, SPAWN] or frame > clip.n * 0.5

	func head_pos() -> Vector3:
		return pos + kind.head[int(row_now())].rotated(Vector3.UP, yaw) * size

	func body_pos() -> Vector3:
		return pos + kind.body[int(row_now())].rotated(Vector3.UP, yaw) * size


var game: Node
var world: World
var kinds := {}
var foes: Array[Foe] = []
var friends: Array[Foe] = []    # the living: drawn with the crowd, moved by Missions
var alive_count := 0
var boss: Foe
var cap := 110                  # most alive at once (quality setting)
var corpse_cap := 34
var lod_near := 13.0
var lod_far := 38.0
var shadow_lods := 1
var lamp_shadows := true        # street lamps and explosions throw the horde's shadows
var hp_scale := 1.0
var damage_scale := 1.0
var swing_rate := 2.0             # how many blows a second the crowd may start at you, all together
var _swings := 2.0
var pieces: Array[Piece] = []
var freeze := 0.0               # the shield pulse holds everything still
var cold := 0.0                 # Deep Freeze: seconds left, and where
var cold_at := Vector3.ZERO
var cold_r := 0.0
const COLD_REACH := 36.0
var bolts: Array[Dictionary] = []
var _bolt_mm: MultiMesh
var _blob_mm: MultiMesh
var _next_id := 1
var _tick := 0
var _grid: PackedInt32Array     # first enemy in each 2 m square
var _rng := RandomNumberGenerator.new()
# the way to the player: distances flooded outwards over the walking grid, a slice every frame
var _dist := PackedInt32Array()
var _dist_new := PackedInt32Array()
var _queue := PackedInt32Array()
var _q_head := 0
var _q_tail := 0
var _flow_at := Vector2i(-999, -999)
var _flow_new_at := Vector2i(-999, -999)
var _flow_ready := false
var _player_anchor := 0
var _anchor_timer := 0.0
var _los_budget := 0
var steps: PackedByteArray
var hgt: PackedByteArray
var brood: Brood
var yard_open := false          # the shield is down: they can come in
var tick_no: int:
	get: return _tick
var los_budget: int:
	get: return _los_budget
	set(v): _los_budget = v


func setup(p_game: Node, p_world: World, told := Callable()) -> void:
	game = p_game
	world = p_world
	steps = world.steps
	hgt = world.hgt
	_rng.randomize()
	brood = Brood.new(self)
	_grid.resize(256 * 256)
	_dist.resize(FLOW_W * FLOW_W)
	_dist_new.resize(FLOW_W * FLOW_W)
	_queue.resize(FLOW_W * FLOW_W)
	_dist.fill(-1)
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/horde/creatures.json"))
	for i in KINDS.size():
		var n: String = KINDS[i]
		var d: Dictionary = info[n]
		var k := Kind.new()
		k.name = n
		k.index = i
		k.st = STATS[n]
		k.head_r = d.head_radius
		k.height = d.height
		k.head = _points(d.head)
		k.body = _points(d.body)
		for c: String in d.clips:
			var q: Dictionary = d.clips[c]
			var clip := Clip.new()
			clip.row = int(q.row)
			clip.n = int(q.n)
			clip.dur = q.dur
			clip.loop = bool(q.loop)
			clip.speed = q.speed
			k.clips[c] = clip
		k.gait_walk = k.clips.walk
		k.gait_run = k.clips.run
		for lod in 3:
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/horde_near.gdshader" if lod == 0 else "res://shaders/horde_far.gdshader")
			m.set_shader_parameter("bones", load("res://assets/horde/%s_anim.res" % n))
			m.set_shader_parameter("albedo_tex", load("res://assets/horde/%s_albedo.png" % n))
			m.set_shader_parameter("nre_tex", load("res://assets/horde/%s_nre.png" % n))
			m.set_shader_parameter("head_bone", float(d.head_bone))
			m.set_shader_parameter("neck", Vector3(d.neck[0], d.neck[1], d.neck[2]))
			m.set_shader_parameter("noise", load("res://assets/world/noise.png"))
			m.set_shader_parameter("flesh", 0.0 if k.st.alien else 1.0)
			if k.st.alien:
				var g: Color = GLOWS.get(n, Color(0.62, 0.22, 1.0))
				m.set_shader_parameter("blood", Color(g.r * 0.8, g.g * 0.8, g.b * 0.8))
				m.set_shader_parameter("blood_glow", 0.55)
			if d.has("joints"):
				var limbs := PackedVector4Array()
				for j: Array in d.joints:
					limbs.append(Vector4(j[0], j[1], j[2], j[3]))
				m.set_shader_parameter("limb_at", limbs)
				if k.limbs.is_empty():
					var raw := Marshalls.base64_to_raw(d.limbs)
					k.limbs.resize(raw.size() / 2)
					for q in k.limbs.size():
						k.limbs[q] = raw.decode_s16(q * 2)
					k.crawls = k.clips.has("crawl")
			if n == "survivor":
				m.set_shader_parameter("glow_power", 0.30)       # a safety vest, not a lamp
				m.set_shader_parameter("paint", 0.50)
			m.set_shader_parameter("glow_color", GLOWS.get(n, Color(0.75, 0.25, 1.0) if k.st.alien else Color(1.0, 0.45, 0.12)))
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = load("res://assets/horde/%s_lod%d.res" % [n, lod])
			mm.instance_count = MOST.get(n, 40 if lod == 0 else 220)
			mm.visible_instance_count = 0
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = m
			mi.custom_aabb = AABB(Vector3(-256, -20, -256), Vector3(512, 90, 512))
			add_child(mi)
			k.meshes.append(mm)
			k.nodes.append(mi)
		var dark := ShaderMaterial.new()
		dark.shader = load("res://shaders/shade.gdshader")
		dark.render_priority = -80
		dark.set_shader_parameter("bones", load("res://assets/horde/%s_anim.res" % n))
		dark.set_shader_parameter("lamp_cells", load("res://assets/world/lamp_cells.png"))
		k.shade = MultiMesh.new()
		k.shade.transform_format = MultiMesh.TRANSFORM_3D
		k.shade.use_custom_data = true
		k.shade.mesh = load("res://assets/horde/%s_lod2.res" % n)
		k.shade.instance_count = MOST.get(n, 32)
		k.shade.visible_instance_count = 0
		k.shade_node = MultiMeshInstance3D.new()
		k.shade_node.multimesh = k.shade
		k.shade_node.material_override = dark
		k.shade_node.custom_aabb = AABB(Vector3(-256, -20, -256), Vector3(512, 90, 512))
		k.shade_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(k.shade_node)
		kinds[n] = k
		if told.is_valid():
			await told.call(float(i + 1) / KINDS.size())
	_make_extras()
	apply_quality()


func _points(a: Array) -> PackedVector3Array:
	var o := PackedVector3Array()
	o.resize(a.size() / 3)
	for i in o.size():
		o[i] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
	return o


func _make_extras() -> void:
	# Soft contact shadows on the ground
	_blob_mm = MultiMesh.new()
	_blob_mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.orientation = PlaneMesh.FACE_Y
	_blob_mm.mesh = q
	_blob_mm.instance_count = 260
	_blob_mm.visible_instance_count = 0
	_overlay(_blob_mm, "blob")
	# Plasma shots
	_bolt_mm = MultiMesh.new()
	_bolt_mm.transform_format = MultiMesh.TRANSFORM_3D
	_bolt_mm.use_colors = true
	var b := QuadMesh.new()
	b.size = Vector2(1, 1)
	_bolt_mm.mesh = b
	_bolt_mm.instance_count = 64
	_bolt_mm.visible_instance_count = 0
	_overlay(_bolt_mm, "bolt")


func _overlay(mm: MultiMesh, shader: String) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-256, -20, -256), Vector3(512, 90, 512))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func apply_quality() -> void:
	var q: int = Settings.level()
	cap = [70, 105, 150, 160][q]
	corpse_cap = [16, 30, 48, 70][q]
	lod_near = [8.0, 13.0, 18.0, 24.0][q]
	lod_far = [24.0, 36.0, 52.0, 68.0][q]
	shadow_lods = [0, 1, 2, 3][q]
	lamp_shadows = q >= 2
	for n: String in kinds:
		for lod in 3:
			kinds[n].nodes[lod].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod < shadow_lods else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------- spawning

func spawn(kind_name: String, at: Vector3, opts := {}) -> Foe:
	var k: Kind = kinds[kind_name]
	var f := Foe.new()
	f.kind = k
	f.name = kind_name
	f.id = _next_id
	_next_id += 1
	f.pos = at
	f.pos.y = world.height(at.x, at.z)
	f.max_hp = float(k.st.hp) * hp_scale * _rng.randf_range(0.9, 1.1) * float(opts.get("hp", 1.0))
	f.hp = f.max_hp
	f.damage = damage_scale
	f.size = 1.0 if BOSSES.has(kind_name) else _rng.randf_range(0.93, 1.08)
	f.speed = float(k.st.speed) * _rng.randf_range(0.86, 1.18) * float(opts.get("speed", 1.0))
	if kind_name == "walker" and _rng.randf() < float(opts.get("angry", 0.0)):
		f.speed = _rng.randf_range(3.1, 4.5)      # plenty of the dead can still run
	f.lane = _rng.randf_range(-1.0, 1.0)
	f.hunts_relay = opts.get("relay", false)
	f.wander = opts.get("wander", false)
	f.cool = _rng.randf_range(0.0, 0.6)
	f.shot_cool = _rng.randf_range(1.0, 3.0)
	f.groan = _rng.randf_range(0.5, 7.0)
	if k.st.alien:
		f.tint = Color.from_hsv(_rng.randf_range(0.0, 1.0), 0.1, _rng.randf_range(0.85, 1.0))
	else:
		f.tint = Color.from_hsv(_rng.randf(), _rng.randf_range(0.1, 0.55), _rng.randf_range(0.35, 1.0))
	var to: Vector3 = _goal(f) - f.pos
	f.yaw = atan2(to.x, to.z)
	f.play(k.clips.spawn, 0.0)
	f.state = SPAWN
	if opts.get("instant", false):
		f.frame = f.clip.n
	if GLOWS.has(kind_name):
		brood.start(f)
	if game.missions and game.missions.twist != "" and game.phase != game.Phase.TITLE:
		game.missions.change(f)
	foes.append(f)
	alive_count += 1
	if BOSSES.has(kind_name):
		boss = f
	return f


## Somebody alive. They are not in the crowd's list, so nothing here thinks for them.
func person(at: Vector3, yaw: float, clip: String) -> Foe:
	var f := Foe.new()
	f.kind = kinds.survivor
	f.name = "survivor"
	f.id = _next_id
	_next_id += 1
	f.pos = at
	f.yaw = yaw
	f.size = _rng.randf_range(0.94, 1.05)
	f.tint = Color.from_hsv(_rng.randf(), _rng.randf_range(0.25, 0.6), _rng.randf_range(0.5, 0.95))
	f.play(f.kind.clips[clip], 0.0)
	f.frame = _rng.randf() * f.clip.n
	friends.append(f)
	return f


## The second boss: a brute the size of a house that jumps.
func colossus(at: Vector3) -> Foe:
	var f := spawn("brute", at, {"instant": true})
	f.big = true
	f.size = 2.15
	f.max_hp = 5400.0 * hp_scale
	f.hp = f.max_hp
	f.damage = damage_scale * 1.25
	f.speed = 4.2
	f.tint = Color(0.8, 0.35, 0.25)
	f.alerted = true
	boss = f
	_walk(f)
	return f


## Take one off the map without killing it.
func vanish(f: Foe) -> void:
	if f.alive:
		f.alive = false
		f.gone = true
		alive_count -= 1


var _heard := 0


## A shot without a silencer: strays within earshot look up and come
func hear(at: Vector3) -> void:
	if Time.get_ticks_msec() < _heard:
		return
	_heard = Time.get_ticks_msec() + 400
	for f in foes:
		if f.wander and not f.alerted and f.alive and f.pos.distance_squared_to(at) < 46.0 * 46.0:
			f.alerted = true


## Whoever has fallen far behind is sent round to meet you again somewhere else.
func recycle(at: Vector3, r: float) -> void:
	for f in foes:
		if f.alive and f != boss and f.elite == "" and not f.loot and not f.titan and f.pos.distance_squared_to(at) > r * r:
			vanish(f)


func clear() -> void:
	brood.clear()
	yard_open = false
	foes.clear()
	friends.clear()
	bolts.clear()
	pieces.clear()
	alive_count = 0
	boss = null
	freeze = 0.0
	cold = 0.0
	RenderingServer.global_shader_parameter_set("frost", Vector4.ZERO)


func _goal(f: Foe) -> Vector3:
	if f.hunts_relay and game.relay_up:
		return game.missions.goal_of(f)
	return game.player.global_position


# ---------------------------------------------------------------- every frame

func update(dt: float) -> void:
	_tick += 1
	_los_budget = 3
	if freeze > 0.0:
		freeze -= dt
	if cold > 0.0:
		_chill(dt)
	_swings = minf(2.5, _swings + swing_rate * dt)
	_anchor_timer -= dt
	if _anchor_timer <= 0.0:
		_anchor_timer = 0.8
		_player_anchor = nearest_anchor(game.player.global_position)
	_flow_slice()
	_sort_into_grid()
	var pp: Vector3 = game.player.global_position
	var i := foes.size() - 1
	var corpses := 0
	while i >= 0:
		var f := foes[i]
		if f.alive:
			f.due += dt
			var d2 := (f.pos.x - pp.x) * (f.pos.x - pp.x) + (f.pos.z - pp.z) * (f.pos.z - pp.z)
			var skip := 1
			if d2 > 4900.0:
				skip = 5
			elif d2 > 900.0:
				skip = 3
			elif d2 > 64.0:
				skip = 2
			if f == boss or f.titan:
				skip = 1
			if skip == 1 or (_tick + f.id) % skip == 0:
				_think(f, f.due, sqrt(d2))
				f.due = 0.0
		else:
			corpses += 1
			_corpse(f, dt, corpses)
		if f.gone:
			foes[i] = foes[foes.size() - 1]
			foes.pop_back()
		i -= 1
	brood.tick(dt)
	_move_bolts(dt)
	_fly_pieces(dt)
	_draw_all(dt)


func _think(f: Foe, dt: float, dist: float) -> void:
	if f.titan:
		game.titan.act(f, dt)
		return
	var st := f.kind.st
	f.t += dt
	f.above += dt
	f.cool -= dt
	f.shot_cool -= dt
	f.flash = maxf(0.0, f.flash - dt * 7.0)
	if f.burn > 0.0:
		f.burn -= dt
		hurt(f, f.burn_dps * dt, "burn", false, Vector3.ZERO, 0.0)
		if not f.alive:
			return
	if f.crawl:
		_drag(f, dt)
		if not f.alive:
			return
	var slow := 1.0
	if f.chill > 0.0:
		f.chill -= dt
		slow = 0.45
	if f.ice > 0.0:
		f.ice -= dt
		slow = 0.0
		f.shot_cool = maxf(f.shot_cool, 0.8)
		if f.ice <= 0.0:
			f.chill = maxf(f.chill, 1.6)
			game.fx.ice_bits(f.body_pos(), 5)
	if freeze > 0.0:
		slow = 0.0
	f.frame += f.rate * dt * slow * (f.speed_mul if f.clip.loop else 1.0)
	f.mixing = maxf(0.0, f.mixing - dt * 7.0)
	f.groan -= dt
	f.angry = maxf(0.0, f.angry - dt)
	if f.groan <= 0.0:
		f.groan = _rng.randf_range(3.0, 9.0)
		if dist < 32.0 and not f.under:
			game.voice(f, "idle")
	f.vel = Vector3.ZERO
	if slow == 0.0:
		return
	match f.state:
		SPAWN:
			if f.done():
				_walk(f)
		MOVE:
			_steer(f, dt * slow, dist)
		ATTACK:
			_turn(f, _goal(f), dt * 5.0)
			if not f.struck and f.frame >= f.clip.n * float(st.strike):
				f.struck = true
				_strike(f)
			if f.done():
				_walk(f)
		SHOOT:
			_turn(f, game.player.global_position, dt * 6.0)
			if not f.struck and f.frame >= f.clip.n * 0.45:
				f.struck = true
				_shoot(f)
			if f.done():
				_walk(f)
		HIT:
			if f.done():
				_walk(f)
		ROAR:
			if not f.struck and f.frame >= f.clip.n * 0.4:
				f.struck = true
				game.boss_roar(f)
			if f.done():
				_walk(f)
		LEAP:
			_in_the_air(f)
		TRIP, GETUP:
			if f.done():
				_walk(f)
		DOWN:
			if f.t > f.down:
				f.state = GETUP
				f.t = 0.0
				f.play(f.kind.clips.getup, 0.12)
		SCREAM, UNDER, RISE, DIVE, AIR:
			brood.act(f, dt * slow, dist)
		CLIMBING:
			f.pos.y += 3.0 * dt * slow * (1.4 if f.speed > 3.0 else 1.0)
			f.pos.x += f.dir.x * 0.35 * dt
			f.pos.z += f.dir.y * 0.35 * dt
			if f.pos.y >= f.climb_to:
				f.pos.y = f.climb_to
				f.pos.x += f.dir.x * 0.55
				f.pos.z += f.dir.y * 0.55
				_walk(f)
			elif f.t > 2.0:
				_walk(f)
	if f.push.length_squared() > 0.02:
		var n := f.pos + f.push * dt
		if _open(f, n.x, n.z):
			f.pos.x = n.x
			f.pos.z = n.z
		f.push *= maxf(0.0, 1.0 - dt * 7.0)
	if not st.has("fly"):
		_stand(f, dt)


func walk(f: Foe) -> void:
	_walk(f)


func turn(f: Foe, at: Vector3, k: float) -> void:
	_turn(f, at, k)


func flee(f: Foe, dt: float) -> void:
	_flee(f, dt)


func sees_player(f: Foe) -> bool:
	return _sees_player(f)


func way(f: Foe, goal: Vector3, gap: Vector2, far: float) -> Vector2:
	return _way(f, goal, gap, far, false)


func _walk(f: Foe) -> void:
	if f.name == "burrower":
		brood.up(f)
		return
	if f.name == "harbinger":
		f.state = AIR
		return
	f.state = MOVE
	f.t = 0.0
	var run: bool = f.kind.st.gait == "run" or f.speed > 3.0
	var c: Clip = f.kind.gait_run if run else f.kind.gait_walk
	if f.crawl:
		c = f.kind.clips.crawl
	f.play(c)
	f.speed_mul = clampf(f.speed / (c.speed * f.size), 0.6, 1.7 if not f.crawl else 2.3) if c.speed > 0.0 else 1.0


func _turn(f: Foe, at: Vector3, k: float) -> void:
	f.yaw = lerp_angle(f.yaw, atan2(at.x - f.pos.x, at.z - f.pos.z), minf(1.0, k))


## Feet on the ground: smooth over slopes, fall off ledges.
func _stand(f: Foe, dt: float) -> void:
	if f.state == CLIMBING or f.state == LEAP:
		return
	var g := smooth_height(f.pos.x, f.pos.z)
	if f.pos.y > g + 0.35:
		f.fall += 16.0 * dt
		f.pos.y = maxf(g, f.pos.y - f.fall * dt)
	else:
		f.fall = 0.0
		f.pos.y = lerpf(f.pos.y, g, minf(1.0, dt * 14.0))


func smooth_height(x: float, z: float) -> float:
	var u := clampf(x + 255.5, 0.0, 510.0)
	var v := clampf(z + 255.5, 0.0, 510.0)
	var i := int(u)
	var j := int(v)
	var o := (j * 512 + i) * 2
	var a := hgt.decode_s16(o)
	var b := hgt.decode_s16(o + 2)
	var c := hgt.decode_s16(o + 1024)
	var d := hgt.decode_s16(o + 1026)
	if maxi(maxi(a, b), maxi(c, d)) - mini(mini(a, b), mini(c, d)) > 70:
		return hgt.decode_s16((int(z + 256.0) * 512 + int(x + 256.0)) * 2) * 0.01
	var fu := u - i
	var fv := v - j
	return lerpf(lerpf(a, b, fu), lerpf(c, d, fu), fv) * 0.01


## Can this enemy stand in the square holding (x, z)?
func _open(f: Foe, x: float, z: float) -> bool:
	var i := int(x + 256.0)
	var j := int(z + 256.0)
	if i < 1 or j < 1 or i > 510 or j > 510:
		return false
	if absf(x) < 26.6 and absf(z) < 26.6 and not yard_open:
		return false
	return hgt.decode_s16((j * 512 + i) * 2) * 0.01 - f.pos.y < 0.75


func _steer(f: Foe, dt: float, dist: float) -> void:
	var st := f.kind.st
	var pl: Node3D = game.player
	var pp := pl.global_position
	var goal := pp
	var to_relay := false
	if f.hunts_relay:
		if not game.relay_up:
			f.hunts_relay = false
		else:
			var prey: Vector3 = game.missions.goal_of(f)
			if dist > 9.0 or not pl.alive or pl.in_yard or game.missions.id == "rescue" and prey.distance_squared_to(f.pos) < dist * dist:
				goal = prey
				to_relay = true
	elif f.wander and not f.alerted:
		# Strays shuffle about until they notice you
		if dist < 24.0 or game.phase_loud:
			f.alerted = true
		else:
			f.play(f.kind.clips.idle)
			f.speed_mul = 1.0
			return
	var gap := Vector2(goal.x - f.pos.x, goal.z - f.pos.z)
	var far := gap.length()
	var rise := goal.y - f.pos.y
	if f.name == "burrower":
		brood.rooted(f, dt, dist)
		return
	if f.name == "screamer" and brood.screamer(f, dt, dist):
		return
	if st.has("fly"):
		_fly(f, dt, dist)
		return
	if f.loot:
		_flee(f, dt)
		return
	if f.big and _leap(f, dt, dist):
		return
	# Attack when close enough
	var reach: float = st.reach * (f.size if f.size > 1.15 else 1.0) + ({"siege": 2.4, "rescue": 0.1}.get(game.missions.id, 1.1) if to_relay else 0.0)
	if far < reach and absf(rise) < 2.6 + st.reach * 0.5 and f.cool <= 0.0 and (to_relay or (pl.alive and not pl.in_yard)) and _may_swing(f, to_relay):
		f.state = ATTACK
		f.t = 0.0
		f.struck = false
		f.cool = float(st.every) * _rng.randf_range(0.85, 1.25)
		var two: bool = f.kind.clips.has("attack2") and _rng.randf() < 0.5 and f.name != "brute"
		if f.crawl:
			f.play(f.kind.clips.crawl_attack, 0.1)
		else:
			f.play(f.kind.clips.attack2 if two else f.kind.clips.attack, 0.1)
		if dist < 25.0:
			game.voice(f, "attack")
		return
	# Shoot from a distance
	if st.has("ranged") and f.shot_cool <= 0.0 and dist < st.ranged and dist > 5.0 and pl.alive and not pl.in_yard and _los_budget > 0:
		_los_budget -= 1
		if _sees_player(f):
			f.shot_cool = float(st.shot_every) * _rng.randf_range(0.8, 1.3)
			f.state = SHOOT
			f.t = 0.0
			f.struck = false
			f.play(f.kind.clips.shoot, 0.1)
			return
		f.shot_cool = 0.6
	if f.name == "matriarch":
		f.roar_cool -= dt
		if f.roar_cool <= 0.0 and dist < 70.0:
			f.roar_cool = 19.0 if not f.enraged else 12.0
			f.state = ROAR
			f.t = 0.0
			f.struck = false
			f.play(f.kind.clips.roar, 0.15)
			game.voice(f, "attack")
			return
	# Which way?
	f.detour -= dt
	if (_tick + f.id) % 4 == 0 or f.dir == Vector2.ZERO:
		if f.detour <= 0.0:
			f.dir = _way(f, goal, gap, far, to_relay)
		f.sep = _spread(f)
	var hold := false
	if st.has("ranged") and f.name == "stalker" and dist < 11.0 and dist > st.reach + 1.0:
		hold = dist > 7.0
	if far < reach * 0.8:
		hold = true
	var sp := f.speed * (1.0 if f.angry <= 0.0 else 1.5)
	if f.angry > 0.0 and f.clip.speed > 0.0:
		f.speed_mul = clampf(sp / (f.clip.speed * f.size), 0.6, 2.4)
	if f.name == "matriarch" and dist > 24.0:
		sp = f.speed * 2.1
		if f.clip != f.kind.gait_run:
			f.play(f.kind.gait_run)
		f.speed_mul = sp / f.kind.gait_run.speed
	elif f.name == "matriarch" and f.clip != f.kind.gait_walk:
		f.play(f.kind.gait_walk)
		f.speed_mul = sp / f.kind.gait_walk.speed
	elif f.clip != f.kind.gait_run and f.clip != f.kind.gait_walk:
		_walk(f)
	var v := f.dir * (0.0 if hold else sp) + f.sep * minf(sp, 3.0)
	if v.length_squared() > sp * sp * 1.3:
		v = v.normalized() * sp * 1.14
	var nx := f.pos.x + v.x * dt
	var nz := f.pos.z + v.y * dt
	f.vel = Vector3(v.x, 0, v.y)
	if not _step(f, nx, nz):
		f.vel = Vector3.ZERO
		# Blocked: slide along whichever axis is free
		if absf(v.x) > 0.05 and _step(f, nx, f.pos.z):
			pass
		elif absf(v.y) > 0.05 and _step(f, f.pos.x, nz):
			pass
		else:
			f.stuck += dt
	if (f.pos - f.seen_at).length_squared() > 0.16:
		f.seen_at = f.pos
		f.stuck = 0.0
	elif not hold:
		f.stuck += dt
		if f.stuck > 1.1:
			f.stuck = 0.0
			f.lane = -f.lane * 0.5
			_go_round(f)
	if f.state != MOVE:
		return
	if hold:
		_turn(f, goal, dt * 6.0)
	elif v.length_squared() > 0.04:
		f.yaw = lerp_angle(f.yaw, atan2(v.x, v.y), minf(1.0, dt * 7.0))


## The one with the loot: away from you, whichever way is open.
func _flee(f: Foe, dt: float) -> void:
	var pp: Vector3 = game.player.global_position
	if (_tick + f.id) % 6 == 0 or f.dir == Vector2.ZERO or f.stuck > 0.25:
		var best := -1e9
		var away := Vector2(f.pos.x - pp.x, f.pos.z - pp.z).normalized()
		var was := f.dir
		for k in 16:
			var d := Vector2.from_angle(TAU * k / 16.0)
			var s := d.dot(away) + d.dot(was) * 0.7 + _rng.randf() * 0.25
			for far: float in [2.0, 5.0, 9.0]:
				if not world.can_stand(f.pos.x + d.x * far, f.pos.z + d.y * far) or world.height(f.pos.x + d.x * far, f.pos.z + d.y * far) - f.pos.y > 1.2:
					s -= 2.4 if far < 3.0 else 0.9
			if absf(f.pos.x + d.x * 12.0) > 235.0 or absf(f.pos.z + d.y * 12.0) > 235.0 or maxf(absf(f.pos.x + d.x * 8.0), absf(f.pos.z + d.y * 8.0)) < 32.0:
				s -= 2.0
			if s > best:
				best = s
				f.dir = d
		f.stuck = 0.0
	if f.clip != f.kind.gait_run:
		_walk(f)
	var sp := f.speed * (0.72 if f.pos.distance_to(pp) > 26.0 else 1.0)
	f.vel = Vector3(f.dir.x, 0, f.dir.y) * sp
	if not _step(f, f.pos.x + f.vel.x * dt, f.pos.z + f.vel.z * dt):
		f.vel = Vector3.ZERO
		f.stuck += dt
	f.yaw = lerp_angle(f.yaw, atan2(f.dir.x, f.dir.y), minf(1.0, dt * 9.0))
	if _rng.randf() < dt * 9.0:
		game.fx.part(Fx.STAR_A, f.body_pos() + Vector3(0, 0.3, 0), Vector3(0, 0.4, 0), Vector2(0.3, 0.1), 0.6, Color(1.0, 0.8, 0.25, 1.0), true)


## The Colossus crouches, jumps, and lands where you were standing.
func _leap(f: Foe, dt: float, dist: float) -> bool:
	f.leap_cool -= dt
	var pl: Player = game.player
	if f.leap_cool > 0.0 or dist < 9.0 or dist > 42.0 or not pl.alive or pl.in_yard:
		return false
	f.leap_cool = 9.0 if not f.enraged else 5.5
	f.state = LEAP
	f.t = 0.0
	f.struck = false
	f.leap_from = f.pos
	var to: Vector3 = pl.global_position + pl.velocity * 0.7
	if absf(to.x) < 32.0 and absf(to.z) < 32.0:
		to = f.pos
	to.y = world.height(to.x, to.z)
	f.leap_to = to
	f.play(f.kind.clips.attack, 0.15)
	game.voice(f, "idle")
	game.missions.warn(to, 8.5, 1.95)
	return true


func _in_the_air(f: Foe) -> void:
	var k := clampf((f.t - 0.65) / 1.3, 0.0, 1.0)
	f.frame = minf(f.frame, f.clip.n * (0.38 if k < 1.0 else 1.0))
	_turn(f, f.leap_to, 0.08)
	if k > 0.0:
		f.pos = f.leap_from.lerp(f.leap_to, k)
		f.pos.y += sin(k * PI) * (5.0 + f.leap_from.distance_to(f.leap_to) * 0.22)
	if k >= 1.0:
		if not f.struck:
			f.struck = true
			f.frame = f.clip.n * 0.55
			game.slam(f.pos, 8.5, float(f.kind.st.damage) * f.damage * 1.2)
		if f.done() or f.t > 2.8:
			_walk(f)


## Deep Freeze: a ring of cold runs outwards. Whoever it reaches turns to ice, big ones for a shorter time.
func deep_freeze(at: Vector3, seconds: float) -> void:
	cold = seconds
	cold_at = at
	cold_r = 1.0
	for f in foes:
		f.iced = false


func _chill(dt: float) -> void:
	cold -= dt
	cold_r = minf(COLD_REACH, cold_r + 46.0 * dt)
	var k := clampf(cold / 1.6, 0.0, 1.0)
	RenderingServer.global_shader_parameter_set("frost", Vector4(cold_at.x, cold_at.z, cold_r, k) if cold > 0.0 else Vector4.ZERO)
	if cold <= 0.8:
		return
	for f in foes:
		if not f.alive or f.iced or f.state == SPAWN and f.frame < f.clip.n * 0.5:
			continue
		var d := Vector2(f.pos.x - cold_at.x, f.pos.z - cold_at.z).length()
		if d < cold_r:
			f.iced = true
			f.alerted = true
			f.ice = 3.2 if f == boss else (5.5 if float(f.kind.st.mass) > 5.0 else cold + _rng.randf_range(-0.6, 0.4))
			f.burn = 0.0
			f.push = Vector3.ZERO
			f.vel = Vector3.ZERO
			if d < 26.0 and _rng.randf() < 0.5:
				game.fx.ice_bits(f.body_pos(), 3)


## Surrounded is dangerous, not instantly deadly: the crowd takes turns.
func _may_swing(f: Foe, at_relay: bool) -> bool:
	if at_relay or float(f.kind.st.mass) > 5.0:
		return true
	if _swings < 1.0:
		f.cool = _rng.randf_range(0.08, 0.25)
		return false
	_swings -= 1.0
	return true


## Pinned against a wall: follow it for a moment, on whichever side leads nearer the goal.
func _go_round(f: Foe) -> void:
	var mask := steps[int(f.pos.z + 256.0) * 512 + int(f.pos.x + 256.0)]
	var want := f.dir
	var best := -9.0
	for k in 8:
		if mask & (1 << k):
			var d := Vector2(O8[k]).normalized()
			var s := d.dot(want) + _rng.randf_range(0.0, 0.7)
			# not straight back into the same wall
			var i := int(f.pos.x + d.x * 1.6 + 256.0)
			var j := int(f.pos.z + d.y * 1.6 + 256.0)
			if hgt.decode_s16((clampi(j, 0, 511) * 512 + clampi(i, 0, 511)) * 2) * 0.01 - f.pos.y > CLIMB:
				s -= 2.0
			if s > best:
				best = s
				f.dir = d
	f.detour = _rng.randf_range(0.7, 1.5)


## Try to move to (x, z). Starts a climb when there is something to get on top of.
func _step(f: Foe, x: float, z: float) -> bool:
	var i := int(x + 256.0)
	var j := int(z + 256.0)
	if i < 1 or j < 1 or i > 510 or j > 510:
		return false
	if absf(x) < 26.6 and absf(z) < 26.6 and not yard_open:
		return false                     # the Yard's shield
	if i != int(f.pos.x + 256.0) or j != int(f.pos.z + 256.0):
		var h := hgt.decode_s16((j * 512 + i) * 2) * 0.01
		var up := h - f.pos.y
		if up > CLIMB * (2.2 if f.name == "matriarch" else 1.0):
			return false
		if up > 0.8 and f.crawl:
			return false
		if up > 0.8:
			if f.name == "matriarch" or f.name == "brute":
				f.pos.y += up * 0.5      # heavy enough to wade straight over
			elif f.kind.clips.has("climb") or f.name == "skitter" or f.name == "stalker":
				f.state = CLIMBING
				f.t = 0.0
				f.climb_to = h
				f.dir = Vector2(x - f.pos.x, z - f.pos.z).normalized()
				f.yaw = atan2(f.dir.x, f.dir.y)
				if f.kind.clips.has("climb"):
					f.play(f.kind.clips.climb)
				return true
	f.pos.x = x
	f.pos.z = z
	return true


## Fliers head straight for you, over the roofs.
func _fly(f: Foe, dt: float, dist: float) -> void:
	var pp: Vector3 = game.player.global_position
	var st := f.kind.st
	var gap := Vector2(pp.x - f.pos.x, pp.z - f.pos.z)
	if f.shot_cool <= 0.0 and dist < st.ranged and game.player.alive and not game.player.in_yard and _los_budget > 0:
		_los_budget -= 1
		f.shot_cool = 0.6
		if _sees_player(f):
			f.shot_cool = float(st.shot_every) * _rng.randf_range(0.8, 1.3)
			f.state = SHOOT
			f.t = 0.0
			f.struck = false
			f.play(f.kind.clips.shoot, 0.12)
			return
	var d := gap.normalized() if dist > 0.5 else Vector2.RIGHT
	var want := d * f.speed
	if dist < 13.0:
		want = Vector2(-d.y, d.x) * signf(f.lane) * f.speed * 0.7 - d * f.speed * (0.5 if dist < 8.0 else 0.0)
	f.dir = f.dir.lerp(want, minf(1.0, dt * 2.0))
	var n := f.pos + Vector3(f.dir.x, 0, f.dir.y) * dt
	if absf(n.x) < 30.0 and absf(n.z) < 30.0 and not yard_open:
		f.dir = -f.dir
		return
	f.vel = Vector3(f.dir.x, 0, f.dir.y)
	f.pos.x = clampf(n.x, -250, 250)
	f.pos.z = clampf(n.z, -250, 250)
	var look := Vector2(f.pos.x, f.pos.z) + f.dir * 1.2
	var floor_y := maxf(world.height(f.pos.x, f.pos.z), world.height(look.x, look.y))
	var y := maxf(floor_y + float(st.fly) - 1.5, pp.y + 1.2) + sin(Time.get_ticks_msec() * 0.0014 + f.id) * 0.5 + absf(f.lane) * 1.6
	f.pos.y = lerpf(f.pos.y, y, minf(1.0, dt * (2.6 if y > f.pos.y else 1.2)))
	_turn(f, pp, dt * 4.0)
	if f.clip != f.kind.gait_run and f.state == MOVE:
		f.play(f.kind.gait_run)


# ---------------------------------------------------------------- finding the way

func nearest_anchor(p: Vector3) -> int:
	var best := 0
	var bd := 1e9
	for i in world.anchors.size():
		var d := world.anchors[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	return best


func _way(f: Foe, goal: Vector3, gap: Vector2, far: float, to_relay: bool) -> Vector2:
	var d := Vector2.ZERO
	if far < 2.4:
		d = gap.normalized()
	elif to_relay and game.missions.id == "siege":
		d = _to_core(f.pos) if far > 4.6 else gap.normalized()
	elif to_relay and game.missions.id in ["uplink", "cells"]:
		d = _field_dir(game.relay_index, f.pos) if far > 7.0 else gap.normalized()
	elif to_relay and far < 9.0:
		d = gap.normalized()
	else:
		d = _flow_dir(f.pos)
		if d == Vector2.ZERO:
			if game.player.in_yard:
				# Nothing gets past the shield: crowd round the nearest gate
				d = _field_dir(6 + _closest_gate(f.pos), f.pos)
			else:
				d = _field_dir(_player_anchor, f.pos)
			if d == Vector2.ZERO:
				d = gap.normalized()
	if far > 7.0:
		d = d.rotated(f.lane * 0.32)
	return d


const YARD := 28                # half the square the siege is fought in
var _yard_was := {}
var _yard_far := PackedInt32Array()     # steps to the generator, for every square in there

## The shield falls: the walking grid reaches into the Yard, and every square there knows the way to the generator.
func open_yard(on: bool) -> void:
	yard_open = on
	if not on:
		for c: int in _yard_was:
			steps[c] = _yard_was[c][0]
			world.reach[c] = _yard_was[c][1]
		_yard_was.clear()
		return
	for j in range(256 - YARD, 256 + YARD):
		for i in range(256 - YARD, 256 + YARD):
			var c := j * 512 + i
			_yard_was[c] = [steps[c], world.reach[c]]
	for c: int in _yard_was:
		var a := hgt.decode_s16(c * 2)
		var m := 0
		for k in 8:
			var o: Vector2i = O8[k]
			var b := hgt.decode_s16((c + o.y * 512 + o.x) * 2)
			if b - a > 80:
				continue
			if o.x != 0 and o.y != 0 and maxi(hgt.decode_s16((c + o.x) * 2), hgt.decode_s16((c + o.y * 512) * 2)) - maxi(a, b) > 80:
				continue
			m |= 1 << k
		steps[c] = m
		world.reach[c] = 1 if a < 120 else 0
	_yard_far.resize(YARD * YARD * 4)
	_yard_far.fill(-1)
	var line := PackedInt32Array()
	for q: Vector2i in [Vector2i(0, 3), Vector2i(0, -4), Vector2i(3, 0), Vector2i(-4, 0), Vector2i(3, 3), Vector2i(-4, -4), Vector2i(3, -4), Vector2i(-4, 3)]:
		var c := (q.y + YARD) * YARD * 2 + q.x + YARD
		_yard_far[c] = 0
		line.append(c)
	var head := 0
	while head < line.size():
		var c := line[head]
		head += 1
		var i := c % (YARD * 2)
		@warning_ignore("integer_division")
		var j := c / (YARD * 2)
		for k in [0, 2, 4, 6]:
			var o: Vector2i = O8[k]
			var a := i + o.x
			var b := j + o.y
			if a < 0 or b < 0 or a >= YARD * 2 or b >= YARD * 2 or _yard_far[b * YARD * 2 + a] >= 0:
				continue
			# can somebody there step over here?
			if steps[(b + 256 - YARD) * 512 + a + 256 - YARD] & (1 << ((int(k) + 4) % 8)):
				_yard_far[b * YARD * 2 + a] = _yard_far[c] + 1
				line.append(b * YARD * 2 + a)


## Through the nearest gate, and then to the generator
func _to_core(p: Vector3) -> Vector2:
	if maxf(absf(p.x), absf(p.z)) > YARD - 1.5:
		var g: Array = world.data.gates[_closest_gate(p)]
		var to := Vector2(float(g[0]) * 0.9 - p.x, float(g[2]) * 0.9 - p.z)
		var d := _field_dir(6 + _closest_gate(p), p)
		return to.normalized() if to.length() < 11.0 or d == Vector2.ZERO else d
	var i := int(p.x) + YARD if p.x >= 0.0 else int(floorf(p.x)) + YARD
	var j := int(p.z) + YARD if p.z >= 0.0 else int(floorf(p.z)) + YARD
	var best := _yard_far[clampi(j, 0, YARD * 2 - 1) * YARD * 2 + clampi(i, 0, YARD * 2 - 1)]
	if best < 0:
		best = 99999
	var out := Vector2(-p.x, -p.z).normalized()
	var mask := steps[(j + 256 - YARD) * 512 + i + 256 - YARD]
	for k in 8:
		if mask & (1 << k):
			var o: Vector2i = O8[k]
			var a := i + o.x
			var b := j + o.y
			if a >= 0 and b >= 0 and a < YARD * 2 and b < YARD * 2:
				var d := _yard_far[b * YARD * 2 + a]
				if d >= 0 and d < best:
					best = d
					out = Vector2(o).normalized()
	return out


func _closest_gate(p: Vector3) -> int:
	if absf(p.x) > absf(p.z):
		return 2 if p.x < 0.0 else 3
	return 0 if p.z < 0.0 else 1


func _field_dir(anchor: int, p: Vector3) -> Vector2:
	var i := clampi(int((p.x + 256.0) * 0.5), 0, 255)
	var j := clampi(int((p.z + 256.0) * 0.5), 0, 255)
	var k := world.flows[anchor * 65536 + j * 256 + i]
	if k == 255:
		return Vector2.ZERO
	return Vector2(O8[k]).normalized()


## Direction down the flooded distances around the player, looking two squares ahead.
func _flow_dir(p: Vector3) -> Vector2:
	if not _flow_ready:
		return Vector2.ZERO
	var ci := int(p.x + 256.0)
	var cj := int(p.z + 256.0)
	var i := ci
	var j := cj
	for hop in 2:
		var a := i - _flow_at.x + FLOW_R
		var b := j - _flow_at.y + FLOW_R
		if a < 1 or b < 1 or a >= FLOW_W - 1 or b >= FLOW_W - 1:
			break
		var here := _dist[b * FLOW_W + a]
		if here < 0:
			break
		var best := here
		var bk := -1
		var mask := steps[j * 512 + i]
		for k in 8:
			if mask & (1 << k):
				var o: Vector2i = O8[k]
				var dn := _dist[(b + o.y) * FLOW_W + a + o.x]
				if dn >= 0 and dn < best:
					best = dn
					bk = k
		if bk < 0:
			break
		i += O8[bk].x
		j += O8[bk].y
	if i == ci and j == cj:
		return Vector2.ZERO
	return Vector2(i - 255.5 - p.x, j - 255.5 - p.z).normalized()


func _flow_slice() -> void:
	if _q_head >= _q_tail:
		if _flow_new_at.x > -999:
			# Finished: swap in the new distances
			var tmp := _dist
			_dist = _dist_new
			_dist_new = tmp
			_flow_at = _flow_new_at
			_flow_ready = true
		var pp: Vector3 = game.player.global_position
		if game.player.in_yard:
			_flow_ready = false
			_flow_new_at = Vector2i(-999, -999)
			return
		_flow_new_at = Vector2i(int(pp.x + 256.0), int(pp.z + 256.0))
		_dist_new.fill(-1)
		_q_head = 0
		_q_tail = 0
		# Start from every walkable square right around the player
		for r in 4:
			for dj in range(-r, r + 1):
				for di in range(-r, r + 1):
					var i := _flow_new_at.x + di
					var j := _flow_new_at.y + dj
					if i < 1 or j < 1 or i > 510 or j > 510 or world.reach[j * 512 + i] == 0:
						continue
					var c := (dj + FLOW_R) * FLOW_W + di + FLOW_R
					if _dist_new[c] < 0:
						_dist_new[c] = maxi(absi(di), absi(dj))
						_queue[_q_tail] = c
						_q_tail += 1
			if _q_tail > 0:
				break
		return
	var bx := _flow_new_at.x - FLOW_R
	var bz := _flow_new_at.y - FLOW_R
	var guard := 0
	while _q_head < _q_tail:
		var c := _queue[_q_head]
		_q_head += 1
		var a := c % FLOW_W
		@warning_ignore("integer_division")
		var b := c / FLOW_W
		var d := _dist_new[c] + 1
		var w := (b + bz) * 512 + a + bx
		# east, south, west, north: may the neighbour step into this square?
		if a < FLOW_W - 1 and _dist_new[c + 1] < 0 and w + 1 < 262144 and w >= 0 and steps[w + 1] & 16:
			_dist_new[c + 1] = d
			_queue[_q_tail] = c + 1
			_q_tail += 1
		if b < FLOW_W - 1 and _dist_new[c + FLOW_W] < 0 and w + 512 < 262144 and w >= 0 and steps[w + 512] & 64:
			_dist_new[c + FLOW_W] = d
			_queue[_q_tail] = c + FLOW_W
			_q_tail += 1
		if a > 0 and _dist_new[c - 1] < 0 and w > 0 and w < 262144 and steps[w - 1] & 1:
			_dist_new[c - 1] = d
			_queue[_q_tail] = c - 1
			_q_tail += 1
		if b > 0 and _dist_new[c - FLOW_W] < 0 and w >= 512 and w < 262144 and steps[w - 512] & 4:
			_dist_new[c - FLOW_W] = d
			_queue[_q_tail] = c - FLOW_W
			_q_tail += 1
		guard += 1
		if guard >= 430:
			return


# ---------------------------------------------------------------- keeping apart

var _sorted: Array[Foe] = []

func _sort_into_grid() -> void:
	_grid.fill(-1)
	_sorted = foes.duplicate()        # the list itself changes while enemies die
	for i in _sorted.size():
		var f := _sorted[i]
		if f.alive:
			var c := (int(f.pos.z + 256.0) >> 1) * 256 + (int(f.pos.x + 256.0) >> 1)
			f.cell_next = _grid[c]
			_grid[c] = i


func _spread(f: Foe) -> Vector2:
	var gx := int(f.pos.x + 256.0) >> 1
	var gz := int(f.pos.z + 256.0) >> 1
	var out := Vector2.ZERO
	var r: float = f.kind.st.radius
	for j in range(maxi(0, gz - 1), mini(255, gz + 1) + 1):
		for i in range(maxi(0, gx - 1), mini(255, gx + 1) + 1):
			var n := _grid[j * 256 + i]
			while n >= 0:
				var o := _sorted[n]
				n = o.cell_next
				if o == f or not o.alive:
					continue
				var dx := f.pos.x - o.pos.x
				var dz := f.pos.z - o.pos.z
				var want: float = r + o.kind.st.radius + 0.30
				var d2 := dx * dx + dz * dz
				if d2 < want * want:
					var d := sqrt(d2) + 0.001
					var k := (want - d) / want * 1.5
					out += Vector2(dx, dz) / d * k
	return out.limit_length(1.2)


# ---------------------------------------------------------------- fighting

func _sees_player(f: Foe) -> bool:
	var a := f.head_pos()
	var b: Vector3 = game.player.global_position + Vector3(0, 1.3, 0)
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _strike(f: Foe) -> void:
	var st := f.kind.st
	var dmg: float = st.damage * f.damage * [1.0, 0.72, 0.45][(f.lost & 1) + (f.lost >> 1 & 1)]
	if f.name == "brute" or (f.name == "matriarch" and f.clip == f.kind.clips.attack):
		# Ground slam
		var r := (4.4 if not f.big else 8.0) if f.name == "brute" else 8.5
		var at := f.pos + Vector3(sin(f.yaw), 0, cos(f.yaw)) * ((1.8 if not f.big else 4.2) if f.name == "brute" else 5.0)
		game.slam(at, r, dmg)
		return
	var goal := _goal(f)
	var gap := Vector2(goal.x - f.pos.x, goal.z - f.pos.z).length()
	if f.hunts_relay and game.relay_up and gap < st.reach + float({"siege": 3.4, "rescue": 1.0}.get(game.missions.id, 2.2)):
		game.missions.strike_goal(f, dmg)
		return
	var pl: Node3D = game.player
	var d := Vector2(pl.global_position.x - f.pos.x, pl.global_position.z - f.pos.z).length()
	if game.dog.visible and game.dog.at.distance_to(f.pos) < st.reach * 1.2 * maxf(1.0, f.size):
		game.dog.harm(dmg * 0.7)
		_turn(f, game.dog.at, 0.3)
	if d < st.reach * 1.3 * maxf(1.0, f.size) and absf(pl.global_position.y - f.pos.y) < 2.4 + st.reach * 0.5:
		pl.take_hit(dmg, f.pos, "colossus" if f.big else (f.title if f.title != "" else f.name))


func _shoot(f: Foe) -> void:
	var from := f.head_pos()
	var pl: Node3D = game.player
	var aim: Vector3 = pl.global_position + Vector3(0, 1.1, 0)
	var sp: float = f.kind.st.bolt
	aim += pl.velocity * clampf(from.distance_to(aim) / sp, 0.0, 1.2) * _rng.randf_range(0.2, 0.75)
	var n := 1
	if f.name == "matriarch":
		n = 5 if not f.enraged else 8
		from = f.body_pos() + Vector3(sin(f.yaw), 0.6, cos(f.yaw)) * 1.6
	for i in n:
		var dir := (aim - from).normalized()
		if n > 1:
			dir = dir.rotated(Vector3.UP, (i - (n - 1) * 0.5) * 0.11).rotated(Vector3.RIGHT, _rng.randf_range(-0.03, 0.05))
		if bolts.size() < 60:
			bolts.append({"pos": from, "vel": dir * sp, "life": 5.0, "damage": float(f.kind.st.shot) * f.damage, "seek": 1.3 if f.name == "drifter" else 0.0,
				"color": Color(0.95, 0.35, 1.0) if f.name != "drifter" else Color(0.25, 1.0, 0.85), "size": 0.85 if n == 1 else 1.3})
	game.voice(f, "shoot")


func _move_bolts(dt: float) -> void:
	var pl: Node3D = game.player
	var chest: Vector3 = pl.global_position + Vector3(0, 1.0, 0)
	var space := get_world_3d().direct_space_state
	var i := bolts.size() - 1
	while i >= 0:
		var b := bolts[i]
		b.life -= dt
		var p: Vector3 = b.pos
		if b.seek > 0.0 and pl.alive:
			var v: Vector3 = b.vel
			b.vel = v.lerp((chest - p).normalized() * v.length(), minf(1.0, dt * b.seek)).normalized() * v.length()
		var n: Vector3 = p + b.vel * dt
		var hit := false
		if absf(n.x) < 26.5 and absf(n.z) < 26.5 and not yard_open:
			hit = true
		elif pl.alive and Geometry3D.get_closest_point_to_segment(chest, p, n).distance_to(chest) < 0.75:
			pl.take_hit(b.damage, p, "plasma")
			hit = true
		else:
			var q := PhysicsRayQueryParameters3D.create(p, n, 1)
			var r := space.intersect_ray(q)
			if r:
				n = r.position
				hit = true
		b.pos = n
		if hit or b.life <= 0.0:
			game.fx.plasma_burst(n, b.color)
			bolts[i] = bolts[bolts.size() - 1]
			bolts.pop_back()
		i -= 1


## First enemies along a ray. Returns [{foe, dist, head, core, at}] nearest first, at most `most`.
func ray(from: Vector3, dir: Vector3, length: float, most := 1, fat := 0.0, among: Array[Foe] = []) -> Array:
	var out := []
	for f in (foes if among.is_empty() else among):
		if not f.alive or f.under:
			continue
		var to := f.pos - from
		to.y += f.kind.height * f.size * 0.5
		var along := to.dot(dir)
		var bound := f.kind.height * 0.75 * maxf(1.0, f.size) + fat          # (a Colossus keeps its head a long way up)
		if along < -bound or along > length + bound:
			continue
		if to.length_squared() - along * along > bound * bound:
			continue
		var head := f.head_pos()
		var hr := (f.kind.head_r * 1.18 + 0.03) * f.size + fat
		if f.name == "matriarch":
			# The glowing heart in her chest
			var core := f.body_pos() + Vector3(sin(f.yaw), 0.0, cos(f.yaw)) * 0.75
			var cd := _ray_ball(from, dir, core, 0.62 + fat)
			if cd >= 0.0 and cd < length:
				out.append({"foe": f, "dist": cd, "head": true, "core": true, "at": from + dir * cd})
				continue
		if f.name == "harbinger":
			# The furnace in its belly, the body, and a wing on either side
			var fd := _ray_ball(from, dir, head, f.kind.head_r + 0.12 + fat)
			if fd >= 0.0 and fd < length:
				out.append({"foe": f, "dist": fd, "head": true, "core": true, "at": from + dir * fd})
				continue
			var fw := Vector3(sin(f.yaw), 0, cos(f.yaw))
			var rt := Vector3(fw.z, 0, -fw.x)
			var mid := f.body_pos()
			var bd := _ray_capsule(from, dir, mid + fw * 2.4, mid - fw * 5.0, 1.75 + fat)
			if bd < 0.0:
				bd = _ray_capsule(from, dir, mid - rt * 6.0, mid + rt * 6.0, 1.0 + fat)
			if bd >= 0.0 and bd < length:
				out.append({"foe": f, "dist": bd, "head": false, "core": false, "at": from + dir * bd})
			continue
		var hd := _ray_ball(from, dir, head, hr) if not f.headless else -1.0
		if hd >= 0.0 and hd < length:
			out.append({"foe": f, "dist": hd, "head": f.name != "drifter" and f.name != "matriarch", "core": false, "at": from + dir * hd})
			continue
		var body := f.body_pos()
		var br: float = f.kind.st.radius * 0.92 * f.size + fat
		var d := _ray_capsule(from, dir, body, head, br)
		var limb := -1
		if not f.kind.limbs.is_empty() and along < 70.0:
			# A forearm or a shin in the way? Arms in front of the chest do not stop a bullet: it goes on into the chest
			var row := int(f.row_now())
			var turned := Basis(Vector3.UP, f.yaw) * f.size
			var least := length
			for i in 4:
				if f.lost & (1 << i) or i < 2 and d >= 0.0:
					continue
				var ld := _ray_capsule(from, dir, f.pos + turned * f.kind.limb(row, i * 2), f.pos + turned * f.kind.limb(row, i * 2 + 1), (0.085 if i < 2 else 0.115) * f.size + fat)
				if ld >= 0.0 and ld < least:
					least = ld
					limb = i
			if limb >= 0:
				d = least
		if d < 0.0 and not f.kind.st.has("fly"):
			if f.crawl or f.state == DOWN:
				d = _ray_capsule(from, dir, f.pos + Vector3(0, 0.2, 0), body, br * 0.7)
			else:
				d = _ray_capsule(from, dir, f.pos + Vector3(0, br * 0.6, 0), body, br * 0.85)
		if d >= 0.0 and d < length:
			out.append({"foe": f, "dist": d, "head": false, "core": false, "limb": limb, "at": from + dir * d})
	if out.size() > 1:
		out.sort_custom(func(a, b): return a.dist < b.dist)
	if out.size() > most:
		out.resize(most)
	return out


## Everyone who could be touched by any shot inside a cone, for shotguns.
func sift(from: Vector3, dir: Vector3, length: float, cone: float) -> Array[Foe]:
	var out: Array[Foe] = []
	for f in foes:
		if f.alive and not f.under:
			var to := f.pos - from
			to.y += f.kind.height * 0.5
			var along := to.dot(dir)
			var r := f.kind.height * 0.8 + maxf(0.0, along) * cone
			if along > -r and along < length + r and to.length_squared() - along * along < r * r:
				out.append(f)
	return out


func _ray_ball(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var m := c - o
	var b := m.dot(d)
	var q := m.length_squared() - b * b
	if q > r * r or b < 0.0:
		return -1.0
	return maxf(0.0, b - sqrt(r * r - q))


func _ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ab := b - a
	var ao := o - a
	var dd := d.dot(ab)
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return _ray_ball(o, d, a, r)
	var den := l2 - dd * dd
	var s := 0.0
	if den > 0.0001:
		s = (ao.dot(ab) - ao.dot(d) * dd) / den
	return _ray_ball(o, d, a + ab * clampf(s, 0.0, 1.0), r)


## The enemy nearest the crosshair, for aim assist: {foe, at, angle}
func near_aim(from: Vector3, dir: Vector3, cone: float, length: float) -> Dictionary:
	var best := {}
	var best_a := cone
	for f in foes:
		if not f.alive or f.under or f.state == SPAWN and f.frame < f.clip.n * 0.4:
			continue
		var at := f.body_pos().lerp(f.head_pos(), 0.45)
		var to := at - from
		var dist := to.length()
		if dist > length or dist < 0.6:
			continue
		var c := to.dot(dir) / dist
		if c < 0.5:
			continue
		var a := acos(minf(1.0, c)) - (0.35 + float(f.kind.st.radius) * 0.5) / dist
		if a < best_a:
			best_a = a
			best = {"foe": f, "at": at, "angle": maxf(0.0, a), "dist": dist}
	return best


## Everyone alive within r metres.
func around(p: Vector3, r: float) -> Array[Foe]:
	var out: Array[Foe] = []
	for f in foes:
		if f.alive and not f.under:
			var c := f.pos + Vector3(0, f.kind.height * 0.45 * f.size, 0)
			var far: float = r + f.kind.st.radius * maxf(1.0, f.size)
			if c.distance_squared_to(p) < far * far:
				out.append(f)
	return out


func hurt(f: Foe, amount: float, cause: String, head: bool, dir: Vector3, knock := 1.0) -> void:
	if not f.alive or amount <= 0.0 or f.under:
		return
	if f.elite == "armoured" and cause in ["gun", "arc"] and not head and f.ice <= 0.0:
		amount *= 0.30
		game.fx.sparkle(f.body_pos(), Color(1.0, 0.85, 0.6), 2, 3.0)
		game.sfx.strike("metal", f.pos + Vector3(0, 1, 0))
	var solid := f.ice > 0.0 and cause != "burn"
	if solid:
		amount *= 1.6 if f == boss else 3.0          # ice is brittle
	f.hp -= amount
	f.alerted = true
	if cause != "burn":
		f.flash = 0.9 if f.kind.st.mass < 50.0 else maxf(f.flash, 0.22)
		if cause == "gun" and f.hunts_relay and _rng.randf() < 0.3:
			f.hunts_relay = false            # now it is angry with you instead
	if f.hp <= 0.0:
		_kill(f, cause, head, dir, amount)
		if solid and not BOSSES.has(f.who()):
			f.gone = true
			game.shatter(f)
		return
	if solid:
		game.fx.ice_bits(f.body_pos(), 2)
		return
	if f.name == "harbinger":
		brood.wounded(f)
	if f == boss and not f.enraged and f.hp < f.max_hp * 0.45:
		f.enraged = true
		f.speed *= 1.35
		f.roar_cool = 0.0
	var mass: float = f.kind.st.mass
	if knock > 0.0 and dir != Vector3.ZERO:
		var p := Vector3(dir.x, 0, dir.z) * knock * 1.6 / mass
		f.push += p
	# Stagger: heavy hits interrupt an attack
	if f.state not in [HIT, CLIMBING, SPAWN, LEAP, UNDER, RISE, DIVE, AIR, TRIP, DOWN, GETUP] and f != boss and not f.crawl and not f.titan:
		var share := amount / (f.max_hp * (1.0 if mass < 3.0 else 0.35))
		if share > 0.34 or _rng.randf() < share * 0.9 or f.state == SCREAM and (head or share > 0.12):
			f.state = HIT
			f.t = 0.0
			f.play(f.kind.clips.hit, 0.08)


func _kill(f: Foe, cause: String, head: bool, dir: Vector3, amount: float) -> void:
	f.alive = false
	f.hp = 0.0
	f.t = 0.0
	f.was = f.state
	f.state = DYING
	f.from_dir = dir
	alive_count -= 1
	if f == boss:
		boss = null
	if head and f.name not in ["matriarch", "drifter", "burrower", "harbinger"]:
		f.headless = true
	if f.name == "burrower":
		game.sfx.stop_hum("dig%d" % f.id)
	var c := f.kind.clips
	var back := dir.x * sin(f.yaw) + dir.z * cos(f.yaw) < 0.0
	if cause in ["gun", "arc", "blast"] and game.loot.gilds(f):
		f.gold = true                    # it stays just as it stood
		f.headless = false
		f.rate = 0.0
		f.push = Vector3.ZERO
		f.flash = 0.0
		died.emit(f, cause, head)
		return
	if f.crawl and f.state_was_low():
		f.play(c.crawl_death, 0.1)
	elif f.was == DOWN:
		f.play(c.death, 0.1)
		f.frame = float(f.clip.n) - 1.02
	else:
		f.play(c.death2 if c.has("death2") and back else c.death, 0.08)
	f.rate *= _rng.randf_range(0.95, 1.35) if not f.titan else Titan.PACE * 1.1
	f.push += Vector3(dir.x, 0, dir.z) * clampf(amount / 40.0, 0.6, 5.0) / maxf(1.0, float(f.kind.st.mass))
	if cause in ["blast", "streak", "s9", "crush"] and f.kind.st.mass < 3.0 and f.elite == "":
		if _rng.randf() < 0.42:
			f.gone = true
			game.fx.gib(f.body_pos(), f.kind.st.alien, 1.0)
		else:
			for i in 4:
				if _rng.randf() < 0.34:
					sever(f, i, Vector3(dir.x, 0.5, dir.z) * 1.6)
			fling(f, Vector3(dir.x, 0, dir.z) * _rng.randf_range(4.5, 8.5) + Vector3.UP * _rng.randf_range(4.5, 8.0))
	died.emit(f, cause, head)


# ---------------------------------------------------------------- limbs

func _can_lose(f: Foe) -> bool:
	return not f.kind.limbs.is_empty() and not f.gone and not f.gold and f.ice <= 0.0 and not f.big and not f.titan and (not f.alive or f.kind.crawls and f.elite != "armoured")


## A hit on a forearm or a shin. Enough of that and it comes off.
func maim(f: Foe, i: int, dmg: float, dir: Vector3) -> bool:
	if i < 0 or f.lost & (1 << i) or not _can_lose(f):
		return false
	f.limb_hurt[i] += dmg
	if f.alive and f.limb_hurt[i] < f.max_hp * (0.30 if i < LEG_L else 0.36):
		return false
	sever(f, i, dir)
	return true


func sever(f: Foe, i: int, dir: Vector3) -> void:
	if f.lost & (1 << i) or not _can_lose(f):
		return
	f.lost |= 1 << i
	var turned := Basis(Vector3.UP, f.yaw) * f.size
	var row := f.row_now()
	var top := f.pos + turned * f.kind.limb(int(row), i * 2)
	var end := f.pos + turned * f.kind.limb(int(row), i * 2 + 1)
	var p := Piece.new()
	p.kind = f.kind
	p.flags = 256.0 + float(16 << i)
	p.row = row
	p.tint = f.tint
	p.size = f.size
	p.from = Transform3D(turned, f.pos)
	p.middle = top.lerp(end, 0.55)
	p.pos = p.middle
	p.vel = Vector3(dir.x, 0, dir.z).normalized() * _rng.randf_range(1.5, 4.5) * maxf(0.6, dir.length()) + Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(2.4, 5.2), _rng.randf_range(-1.2, 1.2))
	p.axis = (end - top).cross(p.vel).normalized() if (end - top).cross(p.vel).length() > 0.05 else Vector3.RIGHT
	p.spin = _rng.randf_range(7.0, 16.0)
	p.alien = f.kind.st.alien
	if pieces.size() >= 26:
		pieces.pop_front()
	pieces.append(p)
	game.fx.stump(top, p.vel * 0.5, p.alien)
	if f.pos.distance_squared_to(game.player.global_position) < 1600.0:
		game.sfx.play_at("headshot", top, 1.0, 0.12, 0.72)
	if i >= LEG_L and f.alive and not f.crawl:
		_fall(f)


## A leg less: it goes down, and comes on along the ground.
func _fall(f: Foe) -> void:
	f.crawl = true
	f.hunts_relay = false
	f.speed = clampf(f.speed * 0.45, 0.95, 1.9)
	f.cool = maxf(f.cool, 0.7)
	if f.state in [DOWN, CLIMBING, LEAP, AIR]:
		if f.state == CLIMBING:
			f.pos.y = world.height(f.pos.x, f.pos.z)
		_walk(f)
		return
	f.state = TRIP
	f.t = 0.0
	f.play(f.kind.clips.trip, 0.06)


## Crawlers leave a trail, and do not last for ever.
func _drag(f: Foe, dt: float) -> void:
	f.hp -= f.max_hp * 0.028 * dt
	if f.hp <= 0.0:
		_kill(f, "burn" if f.burn > 0.0 else "gun", false, Vector3.ZERO, 0.0)
		return
	f.drip -= dt
	if f.drip <= 0.0 and f.state == MOVE:
		f.drip = 0.75 / maxf(0.6, f.speed)
		if f.pos.distance_squared_to(game.player.global_position) < 700.0:
			game.fx.smear(f.pos - Vector3(sin(f.yaw), 0, cos(f.yaw)) * 0.9 * f.size, f.yaw, f.kind.st.alien)


## Off its feet and onto its back: a kick, a slide, a shove.
func knock_down(f: Foe, dir: Vector3, seconds: float) -> bool:
	if not f.alive or f.crawl or not f.kind.crawls or f.big or f.ice > 0.0 or f.state in [SPAWN, DOWN, CLIMBING, LEAP]:
		return false
	f.push += Vector3(dir.x, 0, dir.z) * 5.0 / maxf(1.0, float(f.kind.st.mass))
	f.yaw = atan2(-dir.x, -dir.z)
	f.state = DOWN
	f.t = 0.0
	f.down = seconds + 0.5
	f.play(f.kind.clips.death, 0.05)
	f.rate *= 1.7
	return true


func _fly_pieces(dt: float) -> void:
	for i in range(pieces.size() - 1, -1, -1):
		var p := pieces[i]
		p.t += dt
		if p.t > 11.0:
			pieces.remove_at(i)
			continue
		if p.still:
			continue
		p.vel.y -= 14.0 * dt
		p.pos += p.vel * dt
		p.turn = Basis(p.axis, p.spin * dt) * p.turn
		var g := world.height(p.pos.x, p.pos.z) + 0.07
		if p.pos.y < g:
			if p.pos.y < g - 0.9:          # inside something: stop where it is
				p.vel = Vector3(0, p.vel.y, 0)
				g = world.ground(p.pos.x, p.pos.z) + 0.07
				if p.pos.y > g:
					continue
			p.pos.y = g
			p.hits += 1
			if p.hits == 1 and p.pos.distance_squared_to(game.player.global_position) < 900.0:
				game.fx.bleed(p.pos, p.alien, 0.45)
			if p.hits > 3 or p.vel.length_squared() < 1.2:
				p.still = true
			p.vel = Vector3(p.vel.x * 0.55, -p.vel.y * 0.32, p.vel.z * 0.55)
			p.spin *= 0.45


## Sends a body flying, head over heels.
func fling(f: Foe, v: Vector3) -> void:
	var m := maxf(1.0, float(f.kind.st.mass) * 0.45)
	f.air = v / m
	f.push = Vector3.ZERO
	f.spin = _rng.randf_range(5.0, 10.5) / sqrt(m) * (1.0 if _rng.randf() < 0.75 else -1.0)
	f.axis = Vector3(v.z, _rng.randf_range(-2.0, 2.0), -v.x).normalized() if absf(v.x) + absf(v.z) > 0.1 else Vector3.RIGHT
	f.bounced = 0


func _tumble(f: Foe, dt: float) -> void:
	f.air.y -= 19.0 * dt
	var n := f.pos + f.air * dt
	if world.height(n.x, n.z) > f.pos.y + 1.2:       # against a wall
		f.air.x *= -0.25
		f.air.z *= -0.25
		n = f.pos + Vector3(0, f.air.y * dt, 0)
	f.pos = n
	f.roll += f.spin * dt
	var g := world.height(n.x, n.z)
	if f.pos.y > g or f.air.y > 0.0:
		return
	f.pos.y = g
	if f.bounced < 2 and f.air.y < -3.0:
		f.bounced += 1
		f.air = Vector3(f.air.x * 0.5, -f.air.y * 0.28, f.air.z * 0.5)
		f.spin *= 0.55
		if f.pos.distance_squared_to(game.player.global_position) < 900.0:
			game.fx.bleed(f.pos, f.kind.st.alien, 0.6)
			game.sfx.play_at("land", f.pos, -3.0, 0.15)
		return
	f.push = Vector3(f.air.x, 0, f.air.z) * 0.6
	f.air = Vector3.ZERO
	f.roll = wrapf(f.roll, -PI, PI)


func _corpse(f: Foe, dt: float, nth: int) -> void:
	f.t += dt
	f.frame += f.rate * dt
	f.mixing = maxf(0.0, f.mixing - dt * 7.0)
	f.flash = maxf(0.0, f.flash - dt * 7.0)
	if f.gold:
		if f.t > 2.2 + 0.05 * (f.id % 20):
			f.gone = true
			game.fx.coins(f.body_pos(), 12)
			game.sfx.play_at("coin", f.pos, -2.0, 0.12)
		return
	if f.air != Vector3.ZERO:
		_tumble(f, dt)
		return
	if f.roll != 0.0:
		f.roll = move_toward(f.roll, 0.0, dt * 7.0)
	if f.push.length_squared() > 0.05:
		var n := f.pos + f.push * dt
		if _open(f, n.x, n.z):
			f.pos.x = n.x
			f.pos.z = n.z
		f.push *= maxf(0.0, 1.0 - dt * 4.0)
	_stand(f, dt)
	var hold := 9.0 if nth < corpse_cap else 0.9
	if BOSSES.has(f.who()):
		hold = 6.0
	if f.t > hold or f.dissolve > 0.0:
		f.dissolve += dt * (0.8 if not BOSSES.has(f.name) else 0.35)
		if f.dissolve >= 1.0:
			f.gone = true


## The Yard's shield pulse: everything out there burns away.
func burn_away(centre: Vector3, radius: float) -> int:
	var n := 0
	for f in foes:
		if f.alive and f.pos.distance_to(centre) < radius:
			f.alive = false
			alive_count -= 1
			f.state = DYING
			f.t = 0.0
			f.dissolve = 0.01
			f.flash = 0.95
			if f == boss:
				boss = null
			n += 1
	return n


# ---------------------------------------------------------------- drawing

func _draw_all(dt: float) -> void:
	var cam: Camera3D = game.player.camera
	var cp := cam.global_position
	var bas := cam.global_transform.basis
	var fw := -bas.z
	var rt := bas.x
	var size := get_viewport().get_visible_rect().size
	var tan_h := tan(deg_to_rad(cam.fov) * 0.5) * size.x / maxf(1.0, size.y) * 1.08
	for n: String in kinds:
		var k: Kind = kinds[n]
		k.count[0] = 0
		k.count[1] = 0
		k.count[2] = 0
		k.shades = 0
	var near2 := lod_near * lod_near
	var far2 := lod_far * lod_far
	var blobs := 0
	for f: Foe in (foes if friends.is_empty() else foes + friends):
		if f.under:
			continue
		var d := f.pos - cp
		var ahead := d.dot(fw)
		var pad := f.kind.height * 1.2 * maxf(1.0, f.size)
		if ahead < -pad - 1.0:
			continue
		var side := absf(d.dot(rt))
		if side > ahead * tan_h + pad + 1.5:
			continue
		var d2 := d.length_squared()
		var k := f.kind
		var lod := 0
		if f.titan:
			lod = 0 if d2 < 22000.0 else 1
		elif BOSSES.has(f.name):
			lod = 0 if d2 < 1600.0 else (1 if d2 < 8100.0 else 2)
		elif d2 > far2:
			lod = 2
		elif d2 > near2 or k.count[0] >= 40:
			lod = 1
		var i: int = k.count[lod]
		if i >= k.meshes[lod].instance_count:
			continue
		k.count[lod] = i + 1
		var mm := k.meshes[lod]
		var b := Basis(Vector3.UP, f.yaw) * f.size
		var o := f.pos + f.vel * f.due if f.alive else f.pos
		if f.roll != 0.0:                    # turning over in the air, about its middle
			var r := Basis(f.axis, f.roll)
			var c := Vector3(0, k.height * 0.42 * f.size, 0)
			b = r * b
			o += c - r * c
		mm.set_instance_transform(i, Transform3D(b, o))
		var hue := f.tint
		if f.chill > 0.0 and f.ice <= 0.0:
			hue = Color(0.35, 0.75, 1.0)
		elif f.angry > 0.0:
			hue = hue.lerp(Color(1.0, 0.28, 0.20), 0.55)
		# Above nought: how far it has burnt away. Below: how badly it is shot up
		hue.a = f.dissolve if f.dissolve > 0.0 else -clampf(1.0 - f.hp / f.max_hp, 0.0, 1.0)
		mm.set_instance_color(i, hue)
		mm.set_instance_custom_data(i, Color(f.row_now(), f.old_row, f.mixing, (8.0 if f.gold else 0.0) + (1.0 if f.headless else 0.0) + (2.0 if f.ice > 0.0 else 0.0) + (4.0 if (f.elite != "" or f.loot or f.titan) and f.alive else 0.0) + 16.0 * f.lost + minf(0.95, f.flash)))
		if lamp_shadows and d2 < 1100.0 and k.shades < k.shade.instance_count:
			k.shade.set_instance_transform(k.shades, Transform3D(b, o))
			k.shade.set_instance_custom_data(k.shades, Color(f.row_now(), 0.0, 0.0, 0.0))
			k.shades += 1
		if lod >= shadow_lods and blobs < 260 and d2 < 6400.0 and f.alive:
			var wide: float = f.kind.st.radius * 3.6
			var gy := world.height(f.pos.x, f.pos.z) if k.st.has("fly") else f.pos.y
			_blob_mm.set_instance_transform(blobs, Transform3D(Basis.from_scale(Vector3(wide, 1.0, wide)), Vector3(f.pos.x, gy + 0.05, f.pos.z)))
			blobs += 1
	for p in pieces:
		var d := p.pos - cp
		if d.dot(fw) < -0.5 or d.length_squared() > 2500.0:
			continue
		var lod := 1 if d.length_squared() < 90.0 else 2
		var k := p.kind
		var i: int = k.count[lod]
		if i >= k.meshes[lod].instance_count:
			continue
		k.count[lod] = i + 1
		# The body stays where it was in thought; only this much of it is drawn, turned about its own middle
		k.meshes[lod].set_instance_transform(i, Transform3D(p.turn * p.from.basis, p.pos + p.turn * (p.from.origin - p.middle)))
		k.meshes[lod].set_instance_color(i, Color(p.tint, clampf((p.t - 10.0), 0.0, 1.0)))
		k.meshes[lod].set_instance_custom_data(i, Color(p.row, p.row, 0.0, p.flags))
	for n: String in kinds:
		var k: Kind = kinds[n]
		for lod in 3:
			var mm := k.meshes[lod]
			if mm.visible_instance_count != k.count[lod]:
				mm.visible_instance_count = k.count[lod]
			k.nodes[lod].visible = k.count[lod] > 0
		if k.shade.visible_instance_count != k.shades:
			k.shade.visible_instance_count = k.shades
		k.shade_node.visible = k.shades > 0
	_blob_mm.visible_instance_count = blobs
	for i in bolts.size():
		var q := bolts[i]
		_bolt_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(q.size)), q.pos))
		_bolt_mm.set_instance_color(i, q.color)
	_bolt_mm.visible_instance_count = bolts.size()
