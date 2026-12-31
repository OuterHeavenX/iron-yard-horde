class_name Rig
extends RefCounted
## Machines with moving parts. The parts of a model all share its origin; these helpers give one its own joint.


## Hangs `part` on a joint that sits where the model is marked `mark`, and returns the joint.
static func joint(root: Node3D, part: String, mark: String, parent: Node3D = null) -> Node3D:
	var m := root.find_child(part, true, false) as Node3D
	var at := spot(root, mark)
	var j := Node3D.new()
	(parent if parent else root).add_child(j)
	j.position = at - (parent.get_meta("at") as Vector3 if parent and parent.has_meta("at") else Vector3.ZERO)
	j.set_meta("at", at)
	if m:
		m.get_parent().remove_child(m)
		j.add_child(m)
		m.owner = null
		m.position = -at
	return j


static func spot(root: Node3D, mark: String) -> Vector3:
	var e := root.find_child(mark, true, false) as Node3D
	return e.position if e else Vector3.ZERO


## Bends a leg of two parts so that its foot stands at `foot`. Everything in the space both joints live in: hip and foot
## are places, long and short the lengths of the two parts as modelled, `rest` their angles as modelled, side view
## (forward is -z). Returns [angle of the upper part, angle of the lower part], to turn about x.
static func leg(hip: Vector3, foot: Vector3, upper: Vector2, lower: Vector2, knee := 1.0) -> Vector2:
	var a := upper.length()
	var b := lower.length()
	var d := Vector2(-(foot.z - hip.z), foot.y - hip.y)       # forward, up
	var l := clampf(d.length(), absf(a - b) + 0.001, a + b - 0.001)
	var at := d.angle()
	var bend := acos(clampf((a * a + l * l - b * b) / (2.0 * a * l), -1.0, 1.0))
	var up_dir := at + bend * knee
	var joint_at := Vector2.from_angle(up_dir) * a
	var low_dir := (Vector2.from_angle(at) * l - joint_at).angle()
	return Vector2(angle_difference(upper.angle(), up_dir), angle_difference(lower.angle(), low_dir))
