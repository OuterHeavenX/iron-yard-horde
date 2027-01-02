class_name Player
extends CharacterBody3D
## You. Mouse and keyboard on a computer, on-screen controls on a phone.
## Movement, aiming, shooting, the knife, grenades, taking damage and dying.

const SPEED := 6.3
const SPRINT := 1.52
const GRAVITY := 18.0
const JUMP := 7.0
const STAND_EYE := 1.62
const CROUCH_EYE := 1.05
const MOUSE_SENS := 0.0022
const TOUCH_SENS := 0.0058
const STAB_TIME := 0.46
const SWEET := 0.15                 # how much of a reload the quick spot is
const TOSS_TIME := 0.62

var game: Node
var touch: Node                     # touch.gd on phones
var head := Node3D.new()
var camera := Camera3D.new()
var view: ViewModel
var shape: CollisionShape3D

var alive := true
var health := 100.0
var max_health := 100.0
var since_hit := 99.0
var in_yard := true
var visible_gun := true
var hurt_flash := 0.0
var hurt_from := Vector3.ZERO
var revives := 0
var armour_left := 0.0              # juggernaut
var overdrive := 0.0
var spawn_guard := 0.0
var rage := 0.0                     # power-up: triple damage
var lightness := 1.0                # low gravity
var ride: Node3D                    # what you are sitting in: it moves you and the camera (truck.gd)
var carrying := false               # a power cell in the other hand: sidearm only

var slots: Array[String] = []       # what you carry, sidearm last
var slot := 0
var weapon := ""
var w: Dictionary = {}
var glide := 0.0                    # thrown out of something high: seconds of soft falling left
var shots := 0                     # rounds fired so far; tells one from the next
var ammo := 0
var mag_of := {}
var reserve_of := {}
var cooldown := 0.0
const HUSHED := {"pistol": "quiet_p", "rifle": "quiet_r", "lmg": "quiet_l", "sniper": "quiet_t"}     # with a silencer on
var _echo_in := 0.0                 # the street answers when you let go of the trigger
var _echo := ""
var _burst := 0
var pad_turn := 0.0
var pad_sprint := false
var reload_left := 0.0
var _cues: Array = []
var reload_time := 1.0
var switch_left := 0.0
var switch_time := 0.42
var _pending := ""
var trigger_was := false
var stab := 0.0
var stab_hit := false
var toss := 0.0
var toss_done := false
var grenades := 2
var nade_timer := 0.0
var blood := 0.0                    # bloodlust

var ads := 0.0
var aiming := false
var ads_toggled := false
var crouching := false
var climb_left := 0.0               # pulling yourself up onto something
var climb_time := 1.0
var climb_from := Vector3.ZERO
var climb_to := Vector3.ZERO
var _grab_wait := 0.0
var quick_at := 0.5                 # the moment in this reload when a second tap finishes it
var quick_done := false
var rush := false                   # it worked: the hands fly
var _reloads := 0
var hot := 0                        # rounds left that hit harder for it
var lunge := Vector3.ZERO           # the knife pulls you along
var lunge_left := 0.0
var crouch := 0.0
var slide := 0.0
var slide_dir := Vector3.ZERO
var stamina := 1.0
var winded := false
var sprinting := false
var sprint_pose := 0.0
var land_dip := 0.0
var fall_speed := 0.0
var was_on_floor := true
var step_left := 2.0
var look_delta := Vector2.ZERO
var turn_rate := Vector2.ZERO
var shake := 0.0
var view_kick := Vector2.ZERO
var bloom := 0.0
var spread_now := 0.0
var target := {}                    # enemy under the crosshair (aim assist, auto fire, red crosshair)
var target_wait := 0
var target_clear := false
var _dead_t := 0.0
var _dead_side := 1.0
var _sway := 0.0


func setup(g: Node) -> void:
	game = g
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35
	shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	add_child(head)
	head.position.y = STAND_EYE
	head.add_child(camera)
	camera.near = 0.06
	camera.far = 640.0
	camera.current = true
	view = ViewModel.new()
	camera.add_child(view)
	view.setup(self)


# ---------------------------------------------------------------- weapons

func equip_loadout() -> void:
	var pr: Progress = game.progress
	slots.clear()
	for id: String in pr.loadout:
		if id != "" and pr.weapons.has(id) and not slots.has(id):
			slots.append(id)
	slots.append("pistol")
	for id in slots:
		var t := tuned(id)
		mag_of[id] = int(t.mag)
		reserve_of[id] = int(t.reserve)
	slot = 0
	view.keep(slots)
	_hold(slots[0])


func tuned(id: String) -> Dictionary:
	return game.progress.build(id)


func _hold(id: String) -> void:
	weapon = id
	w = tuned(id)
	ammo = int(mag_of.get(id, w.mag))
	reload_left = 0.0
	view.hold(id, w, str(game.progress.weapons.get(id, {"element": ""}).element))
	game.loot.now_holding(id)


## After buying or upgrading: new stats, full magazines.
func refresh() -> void:
	max_health = float(game.progress.mods.health)
	health = max_health
	revives = maxi(revives, 0)
	var was := weapon
	equip_loadout()
	if was in slots and was != weapon and was != "pistol":
		slot = slots.find(was)
		_hold(was)
	grenades = int(game.progress.mods.nades)


## A gun you have just found: into your hands with it, in place of the one you hold if you did not carry this kind.
func take_up(id: String) -> void:
	var pr: Progress = game.progress
	mag_of[weapon] = ammo
	if not slots.has(id):
		var i := slot if weapon != "pistol" else (0 if slots.size() < 3 and pr.loadout[1] != "" else (1 if pr.loadout[1] == "" else 0))
		i = clampi(i, 0, 1)
		pr.loadout[i] = id
		if pr.loadout[1] == pr.loadout[0]:
			pr.loadout[1] = ""
		var t := tuned(id)
		reserve_of[id] = int(t.reserve * 0.6)
		slots.clear()
		for k: String in pr.loadout:
			if k != "" and not slots.has(k):
				slots.append(k)
		slots.append("pistol")
		view.keep(slots)
	mag_of[id] = int(tuned(id).mag)
	slot = slots.find(id)
	switch_left = 0.0
	_hold(id)
	view.pos.y -= 0.2


func switch_to(i: int) -> void:
	if carrying:
		game.hud.hint("One hand is full. Bring the cell to the tower first", 2.0)
		return
	if not alive or slots.size() < 2 or i == slot or switch_left > 0.0 or i < 0 or i >= slots.size():
		return
	_swap(i)


func _swap(i: int) -> void:
	mag_of[weapon] = ammo
	slot = i
	_pending = slots[i]
	switch_time = 0.42 / float(game.progress.mods.reload)
	switch_left = switch_time
	reload_left = 0.0
	ads_toggled = false
	_cues.clear()
	game.sfx.play("out_s", -4.0)


## Pick up something heavy, or set it down again.
func carry(on: bool) -> void:
	carrying = on
	if slots.size() < 2:
		return
	if on:
		_before = slot
		if weapon != "pistol":
			_swap(slots.size() - 1)
	elif slot != _before and _before < slots.size():
		_swap(_before)

var _before := 0


func scoped() -> bool:
	return alive and not w.is_empty() and w.scope and ads > 0.86


func can_fire() -> bool:
	return cooldown <= 0.0 and reload_left <= 0.0 and switch_left <= 0.0 and stab <= 0.0 and toss <= 0.0 and ammo > 0


func start_reload() -> void:
	if reload_left > 0.0 or switch_left > 0.0 or ammo >= int(w.mag) or not alive:
		return
	if int(reserve_of.get(weapon, -1)) == 0:
		return
	reload_time = float(w.reload)
	reload_left = reload_time
	quick_at = randf_range(0.40, 0.62)
	quick_done = false
	rush = false
	ads_toggled = false
	_reloads += 1
	if _reloads >= 3:
		game.coach("quick", "Tap RELOAD again in the blue part of the ring: done at once, and the next rounds hit harder" if touch else "Press RELOAD again in the blue part of the ring: done at once, and the next rounds hit harder")
	_reload_cues()


## What a reload sounds like, in step with the hands: [moment 0..1, sound, dB, pitch]
func _reload_cues() -> void:
	_cues.clear()
	var m: String = Sfx.MAGAZINES[weapon]
	match weapon:
		"shotgun":
			for i in 4:
				_cues.append([0.12 + 0.185 * (i + 0.42), "shell", 0.0, 1.0])
			_cues.append([0.90, "pump", 0.0, 1.0])
		"launcher":
			_cues.append([0.05, "out_l", 0.0, 0.78])
			for i in 3:
				_cues.append([0.1 + 0.267 * (i + 0.42), "shell", 2.0, 0.7])
			_cues.append([0.92, "rack_s", 0.0, 0.8])
		_:
			var low: float = {"lmg": 0.84, "arc": 1.25}.get(weapon, 1.0)
			_cues.append_array([[0.15, "out_" + m, 0.0, low], [0.685, "in_" + m, 0.0, low], [0.80 if weapon == "sniper" else 0.85, "rack_" + m, 0.0, low]])


## The second tap. In the marked part of the ring it finishes the reload at once and the next rounds hit harder; anywhere
## else you fumble.
func _quick() -> void:
	if quick_done or weapon == "":
		return
	quick_done = true
	var k := 1.0 - reload_left / reload_time
	if absf(k - quick_at) < SWEET * 0.5 + 0.012:
		rush = true
		hot = maxi(4, int(ceil(float(w.mag) * 0.5)))
		game.sfx.play("skill", -5.0, 0.0, 1.35)
		game.hud.points("QUICK RELOAD", UI.CYAN)
		game.progress.count("quick")
	else:
		reload_left = minf(reload_time, reload_left + reload_time * 0.16)
		game.sfx.play("empty", 2.0, 0.05, 0.8)


func _finish_reload() -> void:
	rush = false
	var want := int(w.mag) - ammo
	var have := int(reserve_of.get(weapon, -1))
	if have >= 0:
		want = mini(want, have)
		reserve_of[weapon] = have - want
	ammo += want
	mag_of[weapon] = ammo


func add_ammo(share: float) -> void:
	for id in slots:
		var t := tuned(id)
		if int(t.reserve) > 0:
			reserve_of[id] = mini(int(t.reserve), int(reserve_of.get(id, 0)) + int(ceil(t.reserve * share)))


func needs_ammo() -> bool:
	for id in slots:
		var t := tuned(id)
		if int(t.reserve) > 0 and int(reserve_of.get(id, 0)) < int(t.reserve):
			return true
	return false


# ---------------------------------------------------------------- input

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_delta += e.relative * MOUSE_SENS
	elif e is InputEventMouseButton and e.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			switch_to(posmod(slot - 1, slots.size()))
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			switch_to(posmod(slot + 1, slots.size()))


func pressed(action: String) -> bool:
	return _pressed(action)


func find_target() -> void:
	_find_target()


## How far you have turned the view since the last time, for whatever moves the camera instead of you
func take_turn() -> Vector2:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if Settings.pad:
		look_delta += stick * stick.length() * 3.0 * get_process_delta_time() * Vector2(1.0, 0.72)
	if touch:
		look_delta += touch.take_look() * TOUCH_SENS
	var d := look_delta * Settings.look_sens
	if Settings.invert_y:
		d.y = -d.y
	look_delta = Vector2.ZERO
	return d


func _pressed(action: String) -> bool:
	return Input.is_action_just_pressed(action) or (touch != null and touch.take(action))


func tick(dt: float) -> void:
	hurt_flash = maxf(0.0, hurt_flash - dt * 1.6)
	if not alive:
		_dying(dt)
		return
	in_yard = absf(global_position.x) < 26.0 and absf(global_position.z) < 26.0 and not game.siege
	spawn_guard = maxf(0.0, spawn_guard - dt)
	overdrive = maxf(0.0, overdrive - dt)
	rage = maxf(0.0, rage - dt)
	armour_left = maxf(0.0, armour_left - dt)
	blood = maxf(0.0, blood - dt * 1.2)
	since_hit += dt
	if _echo_in > 0.0:
		_echo_in -= dt
		if _echo_in <= 0.0:
			game.sfx.play(_echo, minf(3.0, 0.3 * _burst) - 1.0, 0.05)
			_burst = 0
	var mods: Dictionary = game.progress.mods
	if since_hit > float(mods.heal_wait) and health < max_health:
		health = minf(max_health, health + max_health * 0.26 * dt)
	if game.progress.rank("nades") > 0 and grenades < int(mods.nades):
		nade_timer += dt
		if nade_timer > 28.0:
			nade_timer = 0.0
			grenades += 1
	if ride:
		ride.drive(dt)
		return
	_look(dt)
	_move(dt)
	_fight(dt)
	_camera(dt)


func _look(dt: float) -> void:
	if _pressed("aim_toggle"):
		ads_toggled = not ads_toggled
	if _pressed("crouch"):
		crouching = not crouching
	aiming = (Input.is_action_pressed("aim") or ads_toggled) and reload_left <= 0.0 and switch_left <= 0.0 and toss <= 0.0 and not in_yard
	if sprinting and not aiming:
		pass
	ads = move_toward(ads, 1.0 if aiming else 0.0, dt / float(w.ads_time))
	var sens := Settings.look_sens
	if ads > 0.0:
		sens *= lerpf(1.0, Settings.aim_sens / sqrt(float(w.ads_zoom)), ads)
	var pull := Vector2.ZERO
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if Settings.pad:
		# Fine near the middle, quick at the edge, and quicker still when held there
		var m := stick.length()
		pad_turn = move_toward(pad_turn, 1.0 if m > 0.94 else 0.0, dt * (2.6 if m > 0.94 else 8.0))
		look_delta += stick * m * (2.5 + 2.0 * pad_turn) * dt * Vector2(1.0, 0.72)
	if touch or Settings.pad:
		if touch:
			look_delta += touch.take_look() * TOUCH_SENS
		# Aim assist: the view slows down over an enemy and drifts gently with it
		if Settings.aim_assist and not target.is_empty() and not in_yard:
			var close := clampf(1.0 - float(target.angle) / 0.10, 0.0, 1.0)
			sens *= lerpf(1.0, 0.55, close)
			var busy: bool = look_delta.length() > 0.0005 or Input.is_action_pressed("fire") or Input.get_vector("left", "right", "forward", "back").length() > 0.2 or (touch != null and (touch.move_vector.length() > 0.2 or touch.fire_held))
			if busy and close > 0.0:
				var l := camera.global_transform.affine_inverse() * (target.at as Vector3)
				var a := Vector2(atan2(l.x, -l.z), atan2(-l.y, -l.z))
				pull = a * minf(1.0, dt * (2.2 + 2.6 * ads)) * close
	var d := look_delta * sens
	if Settings.invert_y:
		d.y = -d.y
	d += pull
	look_delta = Vector2.ZERO
	turn_rate = turn_rate.lerp(d / maxf(dt, 0.001), minf(1.0, dt * 14.0))
	rotate_y(-d.x)
	head.rotation.x = clampf(head.rotation.x - d.y, -1.45, 1.45)


func _move(dt: float) -> void:
	if climb_left > 0.0:
		_pull_up(dt)
		return
	var mods: Dictionary = game.progress.mods
	var input := Input.get_vector("left", "right", "forward", "back")
	if touch:
		input = (input + touch.move_vector).limit_length(1.0)
	if Settings.pad:
		# On a controller one click starts the run; it lasts until you ease off the stick
		if Input.is_action_just_pressed("sprint"):
			pad_sprint = true
			crouching = false
		if input.y > -0.35 or aiming or _trigger():
			pad_sprint = false
	else:
		pad_sprint = false
	var wants_sprint: bool = (pad_sprint or (Input.is_action_pressed("sprint") and not Settings.pad) or (touch != null and touch.sprint)) and input.y < -0.35 and not crouching
	if winded and stamina > 0.3:
		winded = false
	sprinting = wants_sprint and not aiming and not winded and stamina > 0.0 and not _trigger()
	var speed := SPEED * float(mods.speed) * (1.0 - float(w.weight))
	if sprinting:
		if not in_yard:
			stamina = maxf(0.0, stamina - dt / (6.5 * float(mods.sprint)))
		winded = stamina <= 0.0
	else:
		stamina = minf(1.0, stamina + dt / 5.0)
	if sprinting and not target.is_empty() and float(target.dist) < 10.0 and float(target.angle) < 0.2:
		game.coach("slide", "Running at them? Tap CROUCH to slide, and they go down" if touch else "Running at them? Press CROUCH to slide, and they go down")
	speed *= SPRINT if sprinting else 1.0
	speed *= lerpf(1.0, 0.62, ads) * lerpf(1.0, 0.55, crouch if slide <= 0.0 else 0.0)
	if overdrive > 0.0:
		speed *= 1.28
	# The press of bodies slows you down and pushes you about
	var shove := Vector2.ZERO
	for f: Horde.Foe in game.horde.around(global_position + Vector3(0, 0.9, 0), 0.7):
		var g := Vector2(global_position.x - f.pos.x, global_position.z - f.pos.z)
		var want: float = 0.42 + float(f.kind.st.radius)
		var l := g.length()
		if l < want and absf(f.pos.y - global_position.y) < 1.8:
			shove += g / maxf(l, 0.05) * (want - l) * 7.0
	if shove.length_squared() > 0.1:
		speed *= 0.82
	if game.missions.mule.visible:
		var g := Vector2(global_position.x - game.missions.mule.global_position.x, global_position.z - game.missions.mule.global_position.z)
		if g.length() < 1.35 and absf(global_position.y - game.missions.mule.global_position.y) < 1.6:
			shove += g / maxf(g.length(), 0.05) * (1.35 - g.length()) * 14.0
	if carrying:
		speed *= 0.90
	var wish := transform.basis * Vector3(input.x, 0, input.y)
	wish.y = 0.0
	wish = wish.normalized() * minf(1.0, input.length()) * speed
	if crouching and is_on_floor() and slide <= 0.0 and Vector2(velocity.x, velocity.z).length() > SPEED * 1.25 and crouch < 0.5:
		slide_dir = Vector3(velocity.x, 0, velocity.z).normalized()
		slide = 0.85
		if not in_yard:
			game.sfx.play("skid", -9.0, 0.06, 1.5)
	slide = maxf(0.0, slide - dt)
	if slide > 0.0 and crouching:
		wish = slide_dir * SPEED * float(mods.speed) * (0.55 + slide * 1.9)
		_bowl()
	if lunge_left > 0.0:
		lunge_left -= dt
		wish = lunge * (13.0 if lunge_left > 0.0 else 2.0)
		velocity.x = wish.x
		velocity.z = wish.z
	wish += Vector3(shove.x, 0, shove.y)
	var k := minf(1.0, (12.0 if is_on_floor() else 3.2) * dt)
	velocity.x = lerpf(velocity.x, wish.x, k)
	velocity.z = lerpf(velocity.z, wish.z, k)
	velocity.y = velocity.y - GRAVITY * lightness * dt if not is_on_floor() or velocity.y > 12.0 else minf(velocity.y, 0.0) - 0.5
	_grab_wait -= dt
	if _pressed("jump"):
		if crouching:
			crouching = false
		elif is_on_floor():
			if input.y > -0.4 or not _vault() and not _climb():
				velocity.y = JUMP
			game.sfx.play("jump")
	elif not is_on_floor() and input.y < -0.4 and velocity.y < 5.0 and _grab_wait <= 0.0 and glide <= 0.0:
		_grab_wait = 0.07               # falling past a ledge with the stick forward: hold on to it
		_climb()
	if glide > 0.0:                       # a rocket seat: up fast, down slowly
		glide -= dt
		if velocity.y < -5.5:
			velocity.y = -5.5
			if fmod(glide, 0.08) < dt:
				game.fx.part(Fx.SMOKE_A, global_position, Vector3(0, -3, 0), Vector2(0.3, 1.4), 0.9, Color(0.75, 0.75, 0.75, 0.35))
		if is_on_floor() and velocity.y <= 0.0:
			glide = 0.0
			fall_speed = 5.0
	if not is_on_floor():
		fall_speed = maxf(fall_speed, -velocity.y)
	crouch = move_toward(crouch, 1.0 if crouching else 0.0, dt / 0.14)
	var cap := shape.shape as CapsuleShape3D
	cap.height = lerpf(1.8, 1.2, crouch)
	shape.position.y = cap.height * 0.5
	move_and_slide()
	if absf(global_position.x) > 246.0 or absf(global_position.z) > 246.0 or global_position.y < -30.0:
		global_position = Vector3(clampf(global_position.x, -244, 244), maxf(global_position.y, -8.0), clampf(global_position.z, -244, 244))
		if global_position.y < -7.9:
			global_position.y = game.world.height(global_position.x, global_position.z) + 1.0
	# Footsteps and landings
	var flat := Vector2(velocity.x, velocity.z).length()
	if is_on_floor():
		if not was_on_floor and fall_speed > 4.0:
			game.sfx.play("land", clampf(fall_speed - 8.0, -3.0, 5.0))
			land_dip = clampf(fall_speed / 12.0, 0.2, 1.0)
		fall_speed = 0.0
		if flat > 1.0:
			step_left -= flat * dt
			if step_left <= 0.0:
				step_left = 2.3 if sprinting else 1.9
				game.sfx.play(_underfoot(), 0.0 if not sprinting else 3.0, 0.08)
	was_on_floor = is_on_floor()
	land_dip = maxf(0.0, land_dip - dt * 4.0)
	var tuck := (sprinting and flat > 5.0) or in_yard
	sprint_pose = move_toward(sprint_pose, (0.55 if in_yard and not sprinting else 1.0) if tuck and reload_left <= 0.0 and stab <= 0.0 and toss <= 0.0 else 0.0, dt * 6.0)


## Concrete, earth, or something wet
func _underfoot() -> String:
	var p := global_position
	var soil: int = game.world.soil_at(p.x, p.z) if p.y < game.world.ground(p.x, p.z) + 0.35 else 0
	if soil == 0 and game.sfx.rain and randf() < 0.6:
		return "wade"
	return ["step", "dirt", "wade"][soil]


## Feet first into a crowd: whoever stands in the way goes down.
func _bowl() -> void:
	if in_yard:
		return
	if fmod(slide, 0.10) < 0.034:
		var at := global_position + slide_dir * 0.5 + Vector3(0, 0.1, 0)
		game.fx.part(Fx.DUST, at, -slide_dir * 1.5 + Vector3(0, 0.7, 0), Vector2(0.3, 1.5), 0.7, Color(0.6, 0.57, 0.56, 0.4), false, Vector3(-0.2, 0.5, 0), 2.0)
		for i in 2:
			game.fx.part(Fx.STREAK, at, -slide_dir * randf_range(1.0, 4.0) + game.fx.rnd(1.6) + Vector3(0, 1.4, 0), Vector2(0.03, 0.015), randf_range(0.2, 0.45), Color(0.75, 0.82, 1.0, 0.8), true, Vector3(11, 0, 0.03), 0.4)
	for f: Horde.Foe in game.horde.around(global_position + slide_dir * 0.7 + Vector3(0, 0.6, 0), 0.75):
		var to := (f.pos - global_position) * Vector3(1, 0, 1)
		if to.normalized().dot(slide_dir) < 0.2:
			continue
		if game.horde.knock_down(f, slide_dir, 1.5):
			game.horde.hurt(f, 30.0 * game.horde.hp_scale, "knife", false, slide_dir, 1.0)
			game.sfx.play_at("runover", f.pos, -4.0, 0.1, 1.2)
			game.progress.count("bowled")
			game.hud.points("KNOCKED DOWN", UI.AMBER)
			shake = minf(0.5, shake + 0.16)
			slide = maxf(slide, 0.30)


## Onto a car, a container, a wall: anything up to a bit more than your own height.
func _climb() -> bool:
	if climb_left > 0.0 or carrying and not is_on_floor():
		return false
	var space := get_world_3d().direct_space_state
	var front := -global_basis.z
	front.y = 0.0
	front = front.normalized()
	var wall := {}
	for h: float in [1.0, 0.5, 1.7]:
		var a := global_position + Vector3.UP * h
		wall = space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + front * 0.95, 1))
		if wall and absf(wall.normal.y) < 0.35:
			break
		wall = {}
	if wall.is_empty():
		return false
	var lip: Vector3 = wall.position + front * 0.40
	var feet := global_position.y
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(lip.x, feet + 2.95, lip.z), Vector3(lip.x, feet + 0.5, lip.z), 1))
	if not top or top.normal.y < 0.75:
		return false
	var rise: float = top.position.y - feet
	if rise < (0.9 if is_on_floor() else 0.35) or rise > 2.75:
		return false
	# Is there room to stand up there, and nothing overhead on the way?
	var body := CapsuleShape3D.new()
	body.radius = (shape.shape as CapsuleShape3D).radius * 0.85
	body.height = 1.25
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = 1
	for o: Vector3 in [top.position + Vector3.UP * 0.80, Vector3(global_position.x, top.position.y + 0.80, global_position.z)]:
		q.transform = Transform3D(Basis.IDENTITY, o)
		if not space.intersect_shape(q, 1).is_empty():
			return false
	climb_from = global_position
	climb_to = top.position + Vector3.UP * 0.03
	climb_time = 0.24 + rise * 0.15
	climb_left = climb_time
	velocity = Vector3.ZERO
	crouching = false
	sprinting = false
	game.sfx.play("land", -4.0, 0.1, 1.25)
	return true


func _pull_up(dt: float) -> void:
	climb_left = maxf(0.0, climb_left - dt)
	var k := 1.0 - climb_left / climb_time
	var up := smoothstep(0.0, 0.72, k)
	var on := smoothstep(0.52, 1.0, k)
	global_position = Vector3(lerpf(climb_from.x, climb_to.x, on), lerpf(climb_from.y, climb_to.y, up), lerpf(climb_from.z, climb_to.z, on))
	sprint_pose = move_toward(sprint_pose, 1.0 if k < 0.7 else 0.0, dt * 9.0)
	crouch = move_toward(crouch, 0.8 if k > 0.45 and k < 0.9 else 0.0, dt / 0.14)
	land_dip = maxf(land_dip, 0.5 * sin(k * PI))
	fall_speed = 0.0
	if climb_left <= 0.0:
		_grab_wait = 0.4
		velocity = -global_basis.z * Vector3(1, 0, 1) * 2.4
		game.sfx.play(_underfoot(), 3.0, 0.08)
		game.progress.count("climbs")


func _vault() -> bool:
	var space := get_world_3d().direct_space_state
	var front := -global_basis.z
	var low := global_position + Vector3.UP * 0.55
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(low, low + front * 1.25, 1))
	if not wall or absf(wall.normal.y) > 0.25:
		return false
	var lip: Vector3 = wall.position + front * 0.25
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(lip + Vector3.UP * 1.3, lip, 1))
	if not top or top.normal.y < 0.8:
		return false
	var rise: float = top.position.y - global_position.y + 0.12
	if test_move(global_transform, Vector3.UP * rise):
		return false
	velocity = front * SPEED * 1.1 + Vector3.UP * sqrt(2.0 * GRAVITY * (rise + 0.2))
	return true


# ---------------------------------------------------------------- fighting

func _trigger() -> bool:
	if in_yard or not alive:
		return false
	if Input.is_action_pressed("fire") or (touch != null and touch.fire_held):
		return true
	return touch != null and Settings.auto_fire and target_clear and not target.is_empty() and float(target.angle) < 0.022 and float(target.dist) < float(w.range) * 0.7


func _fight(dt: float) -> void:
	cooldown -= dt
	_find_target()
	if switch_left > 0.0:
		var was := switch_left
		switch_left = maxf(0.0, switch_left - dt)
		if was > switch_time * 0.5 and switch_left <= switch_time * 0.5:
			_hold(_pending)
			game.sfx.play("rack_p" if weapon in ["pistol", "smg", "arc"] else "rack_r", -3.0)
	if reload_left > 0.0:
		reload_left -= dt * (4.5 if rush else 1.0)
		var k := 1.0 - maxf(0.0, reload_left) / reload_time
		while not _cues.is_empty() and k >= float(_cues[0][0]):
			var c: Array = _cues.pop_front()
			game.sfx.play(c[1], c[2], 0.03, c[3])
		if reload_left <= 0.0:
			reload_left = 0.0
			_finish_reload()
	if _pressed("reload"):
		if reload_left > 0.0:
			_quick()
		else:
			start_reload()
	if _pressed("swap") and not in_yard:
		switch_to((slot + 1) % slots.size())
	for i in 3:
		if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
			switch_to(i)
	if _pressed("melee") and stab <= 0.0 and toss <= 0.0 and not in_yard:
		stab = STAB_TIME
		stab_hit = false
		_reach_for()
		game.sfx.play("slash", 0.0, 0.08)
	if _pressed("grenade") and toss <= 0.0 and stab <= 0.0 and grenades > 0 and not in_yard:
		toss = TOSS_TIME
		toss_done = false
		reload_left = 0.0
	if _pressed("ability"):
		game.place_turret()
	if stab > 0.0:
		stab = maxf(0.0, stab - dt)
		if not stab_hit and stab < STAB_TIME * 0.62:
			stab_hit = true
			_knife()
	if toss > 0.0:
		toss = maxf(0.0, toss - dt)
		if not toss_done and toss < TOSS_TIME * 0.42:
			toss_done = true
			grenades -= 1
			var dir := -camera.global_basis.z
			game.throw_grenade(camera.global_position + dir * 0.4, dir * 17.0 + Vector3.UP * 3.4 + velocity * 0.4)
	# Accuracy
	var flat := Vector2(velocity.x, velocity.z).length()
	bloom = maxf(0.0, bloom - dt * 3.4)
	var base: float = w.spread
	if w.scope:
		base = lerpf(float(w.spread), 0.0004, ads)
	else:
		base *= lerpf(1.0, 0.28, ads)
	base += (0.010 if flat > 1.0 else 0.0) * lerpf(1.0, 0.3, ads) + (0.02 if not is_on_floor() else 0.0)
	base += float(w.bloom) * bloom * lerpf(1.0, 0.45, ads)
	spread_now = lerpf(spread_now, base * lerpf(1.0, 0.7, crouch) * float(game.progress.mods.steady), minf(1.0, dt * 12.0))
	var pull := _trigger()
	if pull and not in_yard and (w.auto or not trigger_was or (touch != null and cooldown < -0.05)):
		if can_fire():
			_fire()
		elif ammo <= 0 and reload_left <= 0.0 and switch_left <= 0.0:
			if int(reserve_of.get(weapon, -1)) == 0:
				if not trigger_was:
					game.sfx.play("empty")
				if weapon != "pistol":
					switch_to(slots.size() - 1)
			else:
				start_reload()
	trigger_was = pull


## Aim assist works on whoever is nearest the crosshair. Looked up a few times a second.
func _find_target() -> void:
	target_wait -= 1
	if target_wait > 0 and (target.is_empty() or (target.foe as Horde.Foe).alive):
		if not target.is_empty():
			var f: Horde.Foe = target.foe
			var at := f.body_pos().lerp(f.head_pos(), 0.45)
			var to := at - camera.global_position
			var c := to.normalized().dot(-camera.global_basis.z)
			target.at = at
			target.dist = to.length()
			target.angle = maxf(0.0, acos(clampf(c, -1.0, 1.0)) - (0.35 + float(f.kind.st.radius) * 0.5) / maxf(1.0, to.length()))
		return
	target_wait = 7
	if in_yard:
		target = {}
		target_clear = false
		return
	var from := camera.global_position
	target = game.horde.near_aim(from, -camera.global_basis.z, 0.14, minf(110.0, float(w.range)))
	target_clear = false
	if not target.is_empty():
		target_clear = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, target.at, 1)).is_empty()
		if not target_clear:
			target = {}


func _fire() -> void:
	if not ("thrifty" in game.loot.perks and randf() < 0.25):
		ammo -= 1
	shots += 1
	mag_of[weapon] = ammo
	var rate := 1.0
	if overdrive > 0.0:
		rate = 1.55
	rate *= 1.0 + float(game.progress.mods.blood) * minf(1.0, blood / 5.0)
	cooldown = maxf(cooldown, -0.02) + float(w.interval) / rate
	var from := camera.global_position
	var bas := camera.global_basis
	var fwd := -bas.z
	var muzzle := view.muzzle()
	var tint := Color(1.0, 0.72, 0.38)
	var element := str(game.progress.weapons[weapon].element)
	if element != "":
		tint = tint.lerp(Arsenal.ELEMENTS[element].color, 0.6)
	elif hot > 0:
		tint = tint.lerp(Color(0.45, 0.85, 1.0), 0.55)
	# Bullets lean a little towards the target on phones
	if (touch or Settings.pad) and Settings.aim_assist and not target.is_empty() and float(target.angle) < lerpf(0.045, 0.028, ads):
		fwd = fwd.slerp(((target.at as Vector3) - from).normalized(), 0.75)
	if w.has("lob"):
		game.launch(muzzle, (from + fwd * 60.0 - muzzle).normalized() * float(w.lob) + Vector3.UP * 2.2, w)
	elif w.has("chain"):
		_arc(from, fwd, muzzle)
		tint = Color(0.35, 0.85, 1.0)
	else:
		_bullets(from, fwd, bas, muzzle, tint, element)
	if hot > 0:
		hot -= 1
	view.fired()
	game.fx.muzzle(tint, float(w.flash))
	if not scoped():
		game.fx.flash_star(muzzle, Color(1.0, 0.93, 0.80) if element == "" and not w.has("chain") else tint.lerp(Color.WHITE, 0.35), 0.20 + 0.26 * float(w.flash))
	if weapon in ["pistol", "rifle", "smg", "lmg"]:
		game.fx.casing(view.eject_point(), bas.x * randf_range(1.4, 2.4) + Vector3.UP * randf_range(1.2, 2.0) + velocity)
	var hushed: bool = w.get("quiet", false)
	game.sfx.play(HUSHED[weapon] if hushed else str(w.sound), 0.0, 0.03)
	if not hushed:
		game.horde.hear(global_position)
	if w.has("echo") and not hushed:
		_echo = str(w.echo)
		_echo_in = float(w.interval) / rate + 0.035      # longer than the wait for the next round, so a burst has one echo
		_burst += 1
	# The last few rounds of a magazine sound thinner: you can hear that it is nearly empty
	if w.auto and ammo < int(w.mag) * 0.2 and weapon not in ["shotgun", "arc"]:
		game.sfx.play("empty", lerpf(5.0, -3.0, float(ammo) / (float(w.mag) * 0.2)), 0.02)
	if w.after != "":
		game.later(0.28, func(): game.sfx.play(str(w.after)))
	if weapon in ["pistol", "rifle", "smg", "lmg"] and randf() < 0.4:
		game.later(randf_range(0.38, 0.55), func(): game.sfx.play("casing", 0.0, 0.12))
	elif weapon == "shotgun":
		game.later(0.85, func(): game.sfx.play("casing", 1.0, 0.05, 0.62))
	bloom = minf(1.0, bloom + 0.22)
	var up: float = float(w.kick) * lerpf(1.0, 0.62, ads) * float(game.progress.mods.steady)
	view_kick += Vector2(randf_range(-0.35, 0.35), 1.0) * up
	shake = minf(shake + float(w.shake) * 0.6, 0.6)


func _bullets(from: Vector3, fwd: Vector3, bas: Basis, muzzle: Vector3, tint: Color, element: String) -> void:
	var space := get_world_3d().direct_space_state
	var hits := 0
	var heads := false
	var n := int(w.pellets)
	var done := {}
	var near: Array[Horde.Foe] = []
	if n > 1:
		near = game.horde.sift(from, fwd, float(w.range), (spread_now + float(w.cone)) * 1.2)
	for i in n:
		var s: float = spread_now + float(w.cone)
		var a := randf() * TAU
		var r := sqrt(randf()) * s
		var dir := (fwd + bas.x * cos(a) * r + bas.y * sin(a) * r).normalized()
		var reach: float = w.range
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1))
		var stop := reach
		if wall:
			stop = from.distance_to(wall.position)
		var struck: Array = [] if n > 1 and near.is_empty() else game.horde.ray(from, dir, stop, int(w.pierce), 0.0, near)
		for h: Dictionary in struck:
			var f: Horde.Foe = h.foe
			var dmg := Arsenal.damage_at(w, h.dist) * (1.3 if hot > 0 else 1.0)
			var key: int = f.id
			hit_foe(f, dmg, h.head, dir, h.at, element, h.core, done.has(key))
			if int(h.get("limb", -1)) >= 0 and game.horde.maim(f, h.limb, dmg * (3.0 if rage > 0.0 else 1.0), dir):
				game.limb_off(f, h.limb)
			done[key] = true
			hits += 1
			heads = heads or h.head
		var end := from + dir * stop
		if struck.size() >= int(w.pierce):
			end = struck.back().at
		elif wall and game.things.shot(wall, Arsenal.damage_at(w, stop) * (3.0 if rage > 0.0 else 1.0)):
			pass
		elif wall and (i < 4 or randf() < 0.4):
			game.fx.hit_wall(wall.position, wall.normal, dir)
			if i == 0 and wall.position.distance_squared_to(from) < 1400.0:
				game.sfx.strike(game.world.cars.sound_at(wall.position), wall.position)
		if n == 1 or i % 3 == 0:
			game.fx.trail(muzzle, end, Color(tint, 0.85), 0.035, 0.08)
	if hits > 0:
		game.hud.hit_marker(heads)


func _arc(from: Vector3, fwd: Vector3, muzzle: Vector3) -> void:
	var blue := Color(0.35, 0.8, 1.0)
	var first: Array = game.horde.ray(from, fwd, float(w.range), 1, 0.55)
	var space := get_world_3d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + fwd * float(w.range), 1))
	if first.is_empty() or (wall and from.distance_to(wall.position) < float(first[0].dist)):
		if wall:
			game.things.shot(wall, Arsenal.damage_at(w, from.distance_to(wall.position)) * 1.5)
		var end: Vector3 = wall.position if wall else from + fwd * float(w.range) * 0.8
		game.fx.trail(muzzle, end, Color(blue, 0.7), 0.35, 0.07, 1.0 + randf())
		if wall:
			game.fx.sparkle(end, blue, 2, 2.0)
			game.electrify(end, 7.0, float(w.damage) * 0.8)
		return
	var f: Horde.Foe = first[0].foe
	var at: Vector3 = first[0].at
	game.fx.trail(muzzle, at, Color(blue, 1.0), 0.42, 0.08, 1.0 + randf())
	hit_foe(f, Arsenal.damage_at(w, first[0].dist), first[0].head, fwd, at, "", first[0].core)
	game.hud.hit_marker(first[0].head)
	game.chain(f, at, float(w.damage) * 0.7, int(w.chain), blue)
	game.electrify(f.pos, 7.0, float(w.damage) * 0.8)


## One hit from your own weapon: criticals, headshots, elements, numbers, blood.
func hit_foe(f: Horde.Foe, dmg: float, head: bool, dir: Vector3, at: Vector3, element := "", core := false, quiet := false, cause := "gun") -> void:
	var mods: Dictionary = game.progress.mods
	var crit := randf() < float(mods.crit)
	if cause == "gun":
		if head and w.has("heads"):
			dmg *= float(w.heads)
		if w.has("giant") and (float(f.kind.st.mass) >= 5.0 or f.elite != "" or Horde.BOSSES.has(f.who())):
			dmg *= float(w.giant)
	if core:
		dmg *= 2.4
	elif head:
		dmg *= float(mods.head) * (1.0 if f.kind.st.mass < 5.0 else 0.75)
	if crit:
		dmg *= 2.0
	if rage > 0.0:
		dmg *= 3.0
	if game.missions.twist == "skulls" and not core:
		dmg *= 2.0 if head else 0.6
	game.fx.hit_flesh(at, dir, f.kind.st.alien, head and not core)
	if not quiet or crit:
		game.sfx.play("headshot" if head else "hit", 0.0, 0.06)
		if not head and at.distance_squared_to(global_position) < 900.0:
			game.sfx.strike("flesh", at)
	game.hud.number(at, dmg, head, crit)
	match element:
		"fire":
			f.burn = 3.0
			f.burn_dps = maxf(f.burn_dps, dmg * 0.15)
		"cryo":
			f.chill = 2.6
		"shock":
			if randf() < 0.25:
				game.chain(f, at, dmg * 0.4, 2, Color(0.8, 0.5, 1.0))
				game.electrify(f.pos, 5.0, dmg * 0.5, Color(0.8, 0.5, 1.0))
	game.horde.hurt(f, dmg, cause, head, dir, 1.0 + dmg / 90.0)
	if cause == "gun":
		game.loot.hit(f, dmg, dir, at)


## The knife goes for whoever is nearest in front of you, and takes you along for the last step.
func _reach_for() -> void:
	lunge_left = 0.0
	var from := camera.global_position
	var fwd := -camera.global_basis.z
	var best := 4.0
	var to_ := Vector3.ZERO
	for f: Horde.Foe in game.horde.around(global_position + Vector3(0, 0.9, 0) + fwd * 1.9, 2.3):
		if f.ice > 0.0 and not f.kind.crawls or float(f.kind.st.mass) > 50.0:
			continue
		var to := f.body_pos() - from
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() < best and flat.normalized().dot(Vector3(fwd.x, 0, fwd.z).normalized()) > 0.86 and absf(to.y) < 2.2:
			best = flat.length()
			to_ = flat.normalized()
	if to_ != Vector3.ZERO and best > 1.35 and is_on_floor():
		lunge = to_
		lunge_left = clampf((best - 1.15) / 13.0, 0.02, 0.20)


## On the ground, without a leg, frozen or nearly done for: one thrust ends it, and you catch your breath.
func _finisher(f: Horde.Foe) -> bool:
	if float(f.kind.st.mass) > 5.0 or Horde.BOSSES.has(f.who()) or f.big:
		return false
	return f.crawl or f.state in [Horde.DOWN, Horde.TRIP, Horde.GETUP, Horde.HIT] or f.hp < f.max_hp * 0.35


func _knife() -> void:
	var from := camera.global_position
	var fwd := -camera.global_basis.z
	var n := 0
	var dmg: float = 120.0 * (1.0 + 0.06 * (game.progress.level - 1))
	for f: Horde.Foe in game.horde.around(global_position + Vector3(0, 0.9, 0) + fwd * 1.2, 1.7):
		var to := (f.body_pos() - from)
		to.y *= 0.5
		if to.normalized().dot(fwd) > 0.35 or f.crawl and (to * Vector3(1, 0, 1)).normalized().dot(Vector3(fwd.x, 0, fwd.z).normalized()) > 0.5:
			var done := _finisher(f)
			hit_foe(f, f.hp * 1.2 + 1.0 if done else dmg, false, fwd, f.body_pos() - fwd * 0.2, "", false, done, "knife")
			n += 1
			if done and not f.alive:
				health = minf(max_health, health + 8.0)
				game.give_xp(8)
				game.hud.points("FINISHER  +8", UI.GREEN)
				game.progress.count("finishers")
				game.fx.stump(f.body_pos(), fwd * 3.0, f.kind.st.alien)
				game.slow_down(0.45, 0.16)
			if n >= 3:
				break
	for t: Things.Thing in game.things.nests:
		var to := t.at + Vector3(0, 1.2, 0) - from
		if t.alive and to.length() < 3.4 and to.normalized().dot(fwd) > 0.3:
			game.things.harm(t, dmg * 1.5, from + fwd * 1.6)
			n += 1
	if n > 0:
		game.sfx.play("stab", 0.0, 0.08)
		game.hud.hit_marker(false)
		shake = minf(0.6, shake + 0.25)


func on_kill() -> void:
	blood = minf(6.0, blood + 1.0)
	var l: float = game.progress.mods.leech
	if l > 0.0 and alive:
		health = minf(max_health, health + l)


# ---------------------------------------------------------------- being hurt

func take_hit(amount: float, from: Vector3, by: String) -> void:
	if not alive or in_yard or spawn_guard > 0.0 or game.phase_safe():
		return
	if ride:
		ride.harm(amount, from, by)
		return
	game.medals.scratched = true
	if slide > 0.0 and crouching:
		amount *= 0.5                   # hard to get hold of
	amount *= float(game.progress.mods.armour)
	if overdrive > 0.0:
		amount *= 0.55
	if armour_left > 0.0:
		amount *= 0.3
	health -= amount
	since_hit = 0.0
	game.run.hurts[by] = float(game.run.hurts.get(by, 0.0)) + amount
	game.jobs.scratched()
	hurt_flash = minf(1.0, hurt_flash + clampf(amount / 30.0, 0.3, 0.9))
	hurt_from = from
	shake = minf(1.0, shake + clampf(amount / 40.0, 0.15, 0.6))
	game.sfx.play("hurt", clampf(amount * 0.15 - 3.0, -3.0, 3.0), 0.06)
	game.hud.hurt(from)
	if touch:
		Input.vibrate_handheld(40)
	if health <= 0.0:
		if revives > 0:
			revives -= 1
			health = max_health * 0.6
			spawn_guard = 2.5
			game.second_wind()
			return
		health = 0.0
		alive = false
		_dead_t = 0.0
		_dead_side = 1.0 if randf() < 0.5 else -1.0
		ads = 0.0
		aiming = false
		ads_toggled = false
		game.player_down(by)


func _dying(dt: float) -> void:
	_dead_t += dt
	var k := clampf((_dead_t - 0.1) / 0.6, 0.0, 1.0)
	head.position.y = lerpf(STAND_EYE, 0.25, k * k)
	head.rotation.z = _dead_side * 1.2 * smoothstep(0.0, 1.0, clampf(_dead_t / 0.75, 0.0, 1.0))
	visible_gun = false
	velocity.x = 0.0
	velocity.z = 0.0
	velocity.y -= GRAVITY * dt
	move_and_slide()
	_shake_view(dt)


func reset(at: Vector3, face: float) -> void:
	if ride:
		ride.leave()
	global_position = at
	velocity = Vector3.ZERO
	rotation.y = face
	head.rotation = Vector3.ZERO
	head.position.y = STAND_EYE
	alive = true
	visible_gun = true
	max_health = float(game.progress.mods.health)
	health = max_health
	since_hit = 99.0
	stamina = 1.0
	crouching = false
	crouch = 0.0
	overdrive = 0.0
	armour_left = 0.0
	stab = 0.0
	toss = 0.0
	ads = 0.0
	ads_toggled = false
	hurt_flash = 0.0
	look_delta = Vector2.ZERO
	in_yard = true
	grenades = int(game.progress.mods.nades)
	if touch:
		touch.take_look()


# ---------------------------------------------------------------- camera

static func vertical_fov(across: float, aspect: float) -> float:
	return clampf(rad_to_deg(2.0 * atan(tan(deg_to_rad(across) * 0.5) / maxf(0.6, aspect))), 52.0, 76.0)


func _camera(dt: float) -> void:
	var s := get_viewport().get_visible_rect().size
	var f := vertical_fov(Settings.fov + 22.0, s.x / maxf(1.0, s.y))
	var zoom := float(w.ads_zoom)
	var aimed := rad_to_deg(2.0 * atan(tan(deg_to_rad(f) * 0.5) / zoom))
	var e := ads * ads * (3.0 - 2.0 * ads)
	camera.fov = lerpf(f, aimed, e) + (3.5 * sprint_pose if sprinting else 0.0)
	head.position.y = lerpf(STAND_EYE, CROUCH_EYE, crouch) - land_dip * 0.10
	_shake_view(dt)


func _shake_view(dt: float) -> void:
	shake = move_toward(shake, 0.0, dt * 1.9)
	view_kick = view_kick.lerp(Vector2.ZERO, minf(1.0, dt * 6.0))
	var a := shake * shake * Settings.shake
	camera.rotation = Vector3(view_kick.y + randf_range(-1, 1) * 0.03 * a, view_kick.x + randf_range(-1, 1) * 0.03 * a, randf_range(-1, 1) * 0.05 * a)
	if slide > 0.0 and crouching:
		camera.rotation.z += 0.06 * minf(1.0, slide * 3.0)
	if climb_left > 0.0:
		var c := 1.0 - climb_left / climb_time
		camera.rotation.z += 0.07 * sin(c * PI)
		camera.rotation.x += -0.10 * sin(c * PI) * (1.0 - c)
	if alive and w.scope and ads > 0.0:
		_sway += dt
		var k := 0.0018 * ads * lerpf(1.0, 0.5, crouch)
		camera.rotation.x += sin(_sway * 1.3) * k
		camera.rotation.y += sin(_sway * 0.8 + 1.0) * k
