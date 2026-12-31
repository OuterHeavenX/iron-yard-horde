class_name Ordnance
extends Node3D
## Things that fly and burst: hand grenades, launcher rounds, missiles.

class Shot:
	var node: Node3D
	var pos: Vector3
	var vel: Vector3
	var fuse := 2.0
	var kind := ""
	var damage := 0.0
	var radius := 5.0
	var cause := "blast"
	var smoke := 0.0

var game: Node
var shots: Array[Shot] = []


func clear() -> void:
	for s in shots:
		s.node.queue_free()
	shots.clear()


func frag(at: Vector3, vel: Vector3, damage: float, radius: float) -> void:
	var s := _add("frag", at, vel, damage, radius)
	s.fuse = 1.55


func shell(at: Vector3, vel: Vector3, damage: float, radius: float) -> void:
	var s := _add("shell", at, vel, damage, radius)
	s.fuse = 4.0


func missile(target: Vector3, radius: float, damage: float, cause: String, from := Vector3.INF) -> void:
	var start := from if from != Vector3.INF else target + Vector3(26, 62, -18)
	var s := _add("missile", start, (target - start).normalized() * 74.0, damage, radius)
	s.fuse = start.distance_to(target) / 74.0
	s.cause = cause


func _add(kind: String, at: Vector3, vel: Vector3, damage: float, radius: float) -> Shot:
	var s := Shot.new()
	s.kind = kind
	s.pos = at
	s.vel = vel
	s.damage = damage
	s.radius = radius
	if kind == "frag":
		s.node = Props.make("frag", "guns")
	else:
		var mi := MeshInstance3D.new()
		var m := CapsuleMesh.new()
		m.radius = 0.035 if kind == "shell" else 0.16
		m.height = 0.16 if kind == "shell" else 1.7
		m.radial_segments = 8
		m.rings = 2
		mi.mesh = m
		mi.material_override = Props.plain(Color(0.75, 0.6, 0.25) if kind == "shell" else Color(0.22, 0.24, 0.22), Color(1.0, 0.5, 0.15), 0.6)
		s.node = mi
	add_child(s.node)
	s.node.global_position = at
	shots.append(s)
	return s


func tick(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	for i in range(shots.size() - 1, -1, -1):
		var s := shots[i]
		s.fuse -= dt
		var boom := s.fuse <= 0.0
		if s.kind != "missile":
			s.vel.y -= (17.0 if s.kind == "frag" else 11.0) * dt
		var to := s.pos + s.vel * dt
		if not boom and s.kind != "missile":
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(s.pos, to, 1))
			if s.kind == "shell":
				var len_ := s.pos.distance_to(to)
				if len_ > 0.001 and not game.horde.ray(s.pos, s.vel.normalized(), len_, 1, 0.25).is_empty():
					boom = true
				elif hit:
					to = hit.position + hit.normal * 0.1
					boom = true
			elif hit:
				if s.vel.length() > 3.0:
					game.sfx.play_at("bounce", hit.position)
				s.vel = s.vel.bounce(hit.normal) * 0.46
				to = hit.position + hit.normal * 0.06
		s.pos = to
		s.node.global_position = to
		if s.kind == "frag":
			s.node.rotate_x(dt * 9.0)
			s.node.rotate_z(dt * 5.0)
		elif s.vel.length() > 0.1:
			s.node.look_at(to + s.vel, Vector3.UP if absf(s.vel.normalized().y) < 0.99 else Vector3.RIGHT)
			s.node.rotate_object_local(Vector3.RIGHT, PI / 2)
			s.smoke -= dt
			if s.smoke <= 0.0:
				s.smoke = 0.02
				var big := 1.0 if s.kind == "missile" else 0.35
				game.fx.part(Fx.SMOKE_A, to, Vector3.ZERO, Vector2(0.5, 1.6) * big, 0.6, Color(0.5, 0.48, 0.46, 0.5))
				game.fx.part(Fx.GLOW, to, Vector3.ZERO, Vector2(1.2, 0.5) * big, 0.1, Color(1.0, 0.6, 0.25, 1.0), true)
		if boom:
			s.node.queue_free()
			shots.remove_at(i)
			game.blast(s.pos, s.radius, s.damage, s.cause)
