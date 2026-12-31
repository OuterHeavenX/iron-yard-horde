class_name Trophies
extends Node3D
## Things to be proud of. Each one you earn stands on the shelf in the Yard, in gold.

## id: name, how, what is counted, how much of it, scrap, cores, what stands on the shelf
const LIST := {
	"first": ["FIRST LIGHT", "Clear your first wave", "wave", 1, 100, 0, {"piece": "cup1"}],
	"wave10": ["STILL STANDING", "Clear wave 10", "wave", 10, 600, 3, {"piece": "cup2"}],
	"wave20": ["HARD TO KILL", "Clear wave 20", "wave", 20, 1800, 6, {"piece": "shield"}],
	"wave30": ["LAST ONE ALIVE", "Clear wave 30", "wave", 30, 5000, 12, {"piece": "cup3"}],
	"kills": ["EXTERMINATOR", "Kill 1,000 of them", "kills", 1000, 800, 3, {"foe": "walker", "clip": "attack", "at": 0.42}],
	"kills2": ["PLAGUE DOCTOR", "Kill 10,000 of them", "kills", 10000, 4000, 10, {"foe": "bloater", "clip": "idle", "at": 0.2}],
	"heads": ["HEAD COLLECTOR", "Kill 500 with a shot to the head", "heads", 500, 900, 4, {"piece": "skull"}],
	"streak": ["UNSTOPPABLE", "Kill 100 without dying", "streak", 100, 1000, 4, {"prop": "gunship", "fit": 0.86}],
	"colossus": ["TIMBER", "Bring down the Colossus", "b_colossus", 1, 700, 4, {"foe": "brute", "clip": "roar", "at": 0.45}],
	"matriarch": ["MOTHER'S DAY", "Bring down the Matriarch", "b_matriarch", 1, 1000, 5, {"foe": "matriarch", "clip": "idle", "at": 0.3}],
	"harbinger": ["CLEAR SKIES", "Shoot down the Harbinger", "b_harbinger", 1, 1400, 6, {"foe": "harbinger", "clip": "idle", "at": 0.3}],
	"s9": ["???", "Hidden. You will know it when it happens", "s9", 1, 1500, 8, {"prop": "s9", "fit": 0.70}],
	"screamer": ["QUIET, PLEASE", "Silence 40 screamers", "f_screamer", 40, 700, 3, {"foe": "screamer", "clip": "scream", "at": 0.45}],
	"burrower": ["PEST CONTROL", "Kill 40 burrowers", "f_burrower", 40, 900, 4, {"foe": "burrower", "clip": "idle", "at": 0.2}],
	"truck": ["ROAD TRIP", "Run over 150 of them", "c_truck", 150, 900, 4, {"prop": "truck", "fit": 0.86}],
	"cars": ["AIR MAIL", "Send 40 cars flying", "cars_thrown", 40, 700, 3, {"car": "sedan", "fit": 0.84}],
	"dog": ["BEST FRIEND", "Bring Rusty to level 10", "dog", 10, 1200, 5, {"prop": "dog", "fit": 0.60}],
	"rescue": ["SHEPHERD", "Bring 40 people home", "rescued", 40, 1200, 5, {"foe": "survivor", "clip": "wave", "at": 0.4}],
	"siege": ["NOT IN MY YARD", "Beat 3 attacks on the Yard", "sieges", 3, 1000, 5, {"prop": "turret", "fit": 0.60}],
	"base": ["HOME SWEET HOME", "Build everything in the Yard to the top", "base", 17, 3000, 10, {"base": "shop", "fit": 0.84}],
	"medals": ["DECORATED", "Earn 250 medals", "medals", 250, 900, 4, {"piece": "medal"}],
	"extinct": ["KING OF THE HILL", "Earn the EXTINCTION medal", "m_extinction", 1, 1500, 6, {"piece": "crown"}],
	"gold": ["GOLD STANDARD", "Earn the gold camo for any gun", "gold", 1, 2000, 8, {"gun": "rifle", "fit": 0.90}],
	"legend": ["ONE OF A KIND", "Find a legendary gun", "best_find", 4, 800, 4, {"gun": "shotgun", "fit": 0.90}],
}
const CELL := 160.0
const COLS := 8

var game: Node
var sheet: Texture2D
var gold: ShaderMaterial
var _dark: StandardMaterial3D
var _shown := {}                   # id -> Node3D on the shelf
var _pack: Node3D
var _wait := 0.0
var _new := {}                     # just earned: they pop up on the shelf


func setup(g: Node) -> void:
	game = g
	if ResourceLoader.exists("res://assets/ui/trophies.png"):
		sheet = load("res://assets/ui/trophies.png")
	gold = ShaderMaterial.new()
	gold.shader = load("res://shaders/gold.gdshader")
	_dark = StandardMaterial3D.new()
	_dark.albedo_color = Color(0.030, 0.030, 0.036)
	_dark.roughness = 0.35
	_dark.metallic = 0.2
	_pack = load("res://assets/gadgets/cups.glb").instantiate()
	for i in LIST.size():
		var n := Node3D.new()
		add_child(n)
		var q: Array = game.base.spot("wall", "Slot", i)
		n.position = Vector3(q[0], q[1], q[2])
		n.rotation.y = q[3]
		var foot := _piece("plinth", _dark)
		n.add_child(foot)
		n.set_meta("id", LIST.keys()[i])
		_shown[LIST.keys()[i]] = n
	refresh()


func _piece(name_: String, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = (_pack.find_child(name_, true, false) as MeshInstance3D).mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 46.0
	return mi


# ---------------------------------------------------------------- earning

func value(id: String) -> int:
	var pr: Progress = game.progress
	var what: String = LIST[id][2]
	match what:
		"wave": return pr.best_wave
		"kills": return pr.kills
		"streak": return pr.best_streak
		"rescued": return pr.rescued
		"dog": return int(pr.dog.get("level", 1)) if pr.base_rank("kennel") > 0 else 0
		"base":
			var n := 0
			for b: String in Base.ORDER:
				n += pr.base_rank(b)
			return n
		"gold":
			for g: String in Arsenal.ORDER:
				if Gunsmith.has_camo(pr, g, "gold"):
					return 1
			return 0
	return int(pr.counts.get(what, 0))


func has(id: String) -> bool:
	return game.progress.trophies.has(id)


func title(id: String) -> String:
	return "IRONCLAD" if id == "s9" and has(id) else LIST[id][0]


func how(id: String) -> String:
	return "Climb into the machine that fell from the sky" if id == "s9" and has(id) else LIST[id][1]


func tick(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0 or game.phase == game.Phase.TITLE:
		return
	_wait = 0.8
	if game.player.in_yard:
		for id: String in LIST:      # earned out there: it goes on the shelf when you are back
			if has(id) and (_shown[id] as Node3D).get_child_count() == 1:
				_stand(id)
				_wait = 0.1
				return
	for id: String in LIST:
		if not has(id) and value(id) >= int(LIST[id][3]):
			_earn(id)
			_wait = 1.6
			return


func _earn(id: String) -> void:
	var pr: Progress = game.progress
	pr.trophies.append(id)
	pr.scrap += int(LIST[id][4])
	pr.cores += int(LIST[id][5])
	game.toasts.add({"trophy": id, "title": title(id), "sub": how(id), "over": "TROPHY   +%s SCRAP%s" % [UI.n(int(LIST[id][4])), "   +%d CORES" % int(LIST[id][5]) if int(LIST[id][5]) > 0 else ""], "color": Color(1.0, 0.76, 0.28), "long": 5.0})
	if game.toasts.waiting() > 1:
		game.sfx.play("medal_2", 0.0, 0.0)          # several at once, after loading an older game
	else:
		game.sfx.play("trophy", 0.0, 0.0)
	_new[id] = true
	if game.player.in_yard:
		_stand(id)


## After loading a save, or starting over
func refresh() -> void:
	for id: String in LIST:
		var n: Node3D = _shown[id]
		if n.get_child_count() > 1 and not has(id):
			for c in n.get_children().slice(1):
				c.free()
		elif n.get_child_count() == 1 and has(id):
			_stand(id)


func _stand(id: String) -> void:
	var n: Node3D = _shown[id]
	if n.get_child_count() > 1:
		return
	n.add_child(_piece("plate", gold))
	var s := statue(id)
	n.add_child(s)
	if _new.has(id):
		_new.erase(id)
		s.scale = Vector3.ONE * 0.05
		create_tween().tween_property(s, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		game.fx.sparkle(n.global_position + Vector3(0, 0.35, 0), Color(1.0, 0.80, 0.30), 16, 2.2)


## One statue for the loading screen to draw
func sample(on: bool) -> void:
	if on:
		_stand("first")
	else:
		refresh()


# ---------------------------------------------------------------- the statues

const HIGH := 0.60                 # room above the plinth
const FOOT := 0.081

func statue(id: String) -> Node3D:
	var q: Dictionary = LIST[id][6]
	var root := Node3D.new()
	root.position.y = FOOT
	if q.has("piece"):
		root.add_child(_piece(q.piece, gold))
	elif q.has("foe"):
		root.add_child(_creature(q))
	else:
		var m: Node3D
		var turn := PI + 0.65
		if q.has("prop"):
			m = Props.make(q.prop, "gadgets")
			if q.prop == "turret":
				turn = PI + 0.45
		elif q.has("gun"):
			m = Props.scene("guns/" + str(q.gun)).instantiate()
			turn = -PI * 0.5
		elif q.has("car"):
			m = Node3D.new()
			var b := MeshInstance3D.new()
			b.mesh = load("res://assets/cars/%s_1.res" % q.car)
			m.add_child(b)
		else:
			m = Node3D.new()
			for i in 3:
				var b := MeshInstance3D.new()
				b.mesh = game.base.mesh_of("%s_%d" % [q.base, i + 1])
				m.add_child(b)
			turn = -0.5
		var box := AABB()
		for c: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			c.material_override = gold
			c.material_overlay = null
			for i in c.get_surface_override_material_count():
				c.set_surface_override_material(i, null)
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.visibility_range_end = 46.0
			var a := c.transform * c.get_aabb()
			box = a if box.size == Vector3.ZERO else box.merge(a)
		var k := minf(float(q.get("fit", 0.8)) / maxf(box.size.x, box.size.z), HIGH / box.size.y)
		var hold := Node3D.new()
		hold.add_child(m)
		m.position = -box.get_center() + Vector3(0, box.size.y * 0.5, 0)
		hold.scale = Vector3.ONE * k
		hold.rotation.y = turn
		if q.has("gun"):
			hold.position.y = 0.16
			hold.rotation.x = 0.0
		elif q.get("prop", "") == "gunship":
			hold.position.y = 0.14
			hold.rotation.z = 0.18
		root.add_child(hold)
	return root


func _creature(q: Dictionary) -> Node3D:
	var k: Horde.Kind = game.horde.kinds[q.foe]
	var c: Horde.Clip = k.clips.get(q.clip, k.clips.values()[0])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = k.meshes[1].mesh
	mm.instance_count = 1
	var row := float(c.row) + float(c.n - 1) * float(q.at)
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color(1, 1, 1, 0))
	mm.set_instance_custom_data(0, Color(row, row, 0.0, 8.0))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = k.nodes[1].material_override
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visibility_range_end = 46.0
	var wide := float(k.st.radius) * 3.4
	n.scale = Vector3.ONE * minf(HIGH / k.height, 0.78 / wide)
	n.rotation.y = 0.30
	n.custom_aabb = AABB(Vector3(-4, 0, -4), Vector3(8, 6, 8))
	return n


## Its picture, for the page and the card. Dark while it is still to be earned.
func picture(c: CanvasItem, id: String, at: Vector2, r: float, lit := true) -> void:
	if sheet == null:
		UI.icon(c, "trophy", at, r * 0.6, Color(1.0, 0.76, 0.28) if lit else UI.DIM)
		return
	var i := LIST.keys().find(id)
	var src := Rect2(i % COLS * CELL, int(i / float(COLS)) * CELL, CELL, CELL)
	c.draw_texture_rect_region(sheet, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), src, Color.WHITE if lit else Color(0.13, 0.15, 0.23, 0.95))
