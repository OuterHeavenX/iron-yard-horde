class_name Sfx
extends Node
## Sounds and music. play() is in your head, play_at() comes from a place in the world.
##
## Most sounds have several versions (shot, shot_2, shot_3 ...): one is picked each time, never the same twice in a
## row. assets/sfx/bank.json says how many there are and how loud each belongs in the mix, so the numbers in the
## code are only differences: play("step", -3.0) is a quieter step.

const MAGAZINES := {"pistol": "p", "rifle": "r", "smg": "s", "shotgun": "l", "sniper": "t", "lmg": "l", "launcher": "l", "arc": "l"}
const FAR := {"far_guns": 3.0, "far_howl": 4.0, "distant": 3.0, "far_siren": 1.2}

## Unpacked, a second of sound takes 0.4 MB. These wait until they are about to be needed: soon("truck")
const LATER := {
	"s9": ["s9_"], "truck": ["truck_", "nitro", "skid", "runover", "crash"], "dog": ["dog_"], "sky": ["harbinger_", "wings"],
	"brood": ["scream", "bur_", "burst_up", "dig", "quake", "rumble"], "boss": ["boss_roar"],
}

var game: Node
var streams := {}                 # name -> its versions
var level := {}                   # name -> dB
var _picked := {}
var _flat: Array[AudioStreamPlayer] = []
var _next := 0
var _free: Array[AudioStreamPlayer3D] = []
var _last := {}
var _wind: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _crowd: AudioStreamPlayer3D
var _fires: Array[AudioStreamPlayer3D] = []
var _loops := {}                  # what is humming where: key -> AudioStreamPlayer3D
var _near: Array[Vector3] = []    # the fires closest to you
var _look := 0.0
var _far_wait := 12.0
var _groan := 0.0
var _groan_at := Vector3.ZERO
var _wet := 0.0
var hush := false                 # while the loading screen draws one of everything
var _duck := 0.0                  # a big explosion pushes everything else down for a moment
var rain := false
var _tracks := {}
var _levels := {"menu": 0.0, "battle": 0.0}
var want := {"menu": 0.0, "battle": 0.0}
var _heart: AudioStreamPlayer
var _unpack: Array = []
var _later := {}                  # group -> its sounds, still packed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.has_feature("web"):
		var l := AudioEffectHardLimiter.new()      # in a browser the page does this (web/shell.html)
		l.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, l)
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sfx/bank.json"))
	for n: String in bank:
		var v: Array[AudioStreamWAV] = []
		for i in int(bank[n][0]):
			v.append(load("res://assets/sfx/%s.wav" % (n if i == 0 else "%s_%d" % [n, i + 1])))
		streams[n] = v
		level[n] = float(bank[n][1])
		var group := ""
		for g: String in LATER:
			for q: String in LATER[g]:
				if n.begins_with(q):
					group = g
		if group == "":
			_unpack.append_array(v)
		else:
			if not _later.has(group):
				_later[group] = []
			_later[group].append_array(v)
	for i in 20:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)
	for i in 18:
		var v := _place()
		v.finished.connect(func(): _free.append(v))
		_free.append(v)
	_wind = _loop("wind")
	_rain = _loop("rain")
	_crowd = _place("crowd")
	_crowd.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_crowd.panning_strength = 0.7
	for i in 2:
		_fires.append(_place("fire"))
		_fires[i].unit_size = 3.2
		_fires[i].max_distance = 26.0
	for t: String in ["menu", "battle"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/music/%s.ogg" % t)
		(p.stream as AudioStreamOggVorbis).loop = true
		p.volume_db = -60.0
		add_child(p)
		_tracks[t] = p
	_heart = AudioStreamPlayer.new()
	_heart.stream = load("res://assets/music/heartbeat.ogg")
	(_heart.stream as AudioStreamOggVorbis).loop = true
	add_child(_heart)


func _endless(n: String) -> AudioStreamWAV:
	var w: AudioStreamWAV = streams[n][0]
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = int(w.get_length() * w.mix_rate)
	return w


func _loop(n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _endless(n)
	add_child(p)
	return p


func _place(n := "") -> AudioStreamPlayer3D:
	var v := AudioStreamPlayer3D.new()
	v.unit_size = 7.0
	v.max_distance = 95.0
	v.attenuation_filter_cutoff_hz = 9000.0
	if n != "":
		v.stream = _endless(n)
	add_child(v)
	return v


## Browsers unpack a sound the first time it is played, which can cost a frame. Do it a few at a time instead.
func unpack(most: int) -> bool:
	if not OS.has_feature("web"):
		_unpack.clear()
	for i in mini(most, _unpack.size()):
		var s: AudioStream = _unpack.pop_back()
		if not AudioServer.is_stream_registered_as_sample(s):
			AudioServer.register_stream_as_sample(s)
	return not _unpack.is_empty()


## These will be needed before long: unpack them now, one with every picture
func soon(group: String) -> void:
	if _later.has(group):
		_unpack.append_array(_later[group])
		_later.erase(group)


func start_ambience() -> void:
	if not _wind.playing:
		_wind.volume_db = float(level.wind)
		_wind.play()


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, Settings.volume)))


func _process(dt: float) -> void:
	unpack(1)
	_duck = move_toward(_duck, 0.0, dt * 0.55)
	var down := linear_to_db(1.0 - 0.62 * _duck)
	_wet = move_toward(_wet, 1.0 if rain else 0.0, dt * 0.5)
	if _wet > 0.01:
		if not _rain.playing:
			_rain.play()
		_rain.volume_db = float(level.rain) + linear_to_db(_wet) + down
	elif _rain.playing:
		_rain.stop()
	for t: String in _tracks:
		var l := move_toward(float(_levels[t]), float(want[t]), dt * 0.7)
		_levels[t] = l
		var p: AudioStreamPlayer = _tracks[t]
		var v := l * Settings.music
		if v < 0.002:
			if p.playing:
				p.stop()
		else:
			if not p.playing:
				p.play()
			p.volume_db = (-5.0 if t == "menu" else -10.0) + linear_to_db(v) + down
	if game and game.live and not get_tree().paused:
		_surroundings(dt, down)


## The city around you: the groan of the crowd, the nearest fires, and things that happen far away.
func _surroundings(dt: float, down: float) -> void:
	_look -= dt
	var ear: Vector3 = game.player.global_position
	if _look <= 0.0:
		_look = 0.25
		# One groan stands for all of them. It gets louder the more there are and the closer they come
		var sum := 0.0
		var at := Vector3.ZERO
		for f: Horde.Foe in game.horde.foes:
			if f.alive and not f.kind.st.alien and f.ice <= 0.0:
				var k := 1.0 / (6.0 + f.pos.distance_to(ear))
				sum += k
				at += f.pos * k
		if sum > 0.0:
			_groan_at = at / sum
		_groan = lerpf(_groan, clampf(sum / 1.9, 0.0, 1.0), 0.35)
		if game.world and not game.world.data.is_empty():
			_near.clear()
			for q: Array in game.world.data.fires:
				var p := Vector3(q[0], q[1], q[2])
				if p.distance_to(ear) < 26.0:
					_near.append(p)
			if game.blaze:
				for f: Blaze.Fire in game.blaze.fires:
					if f.at.distance_to(ear) < 26.0:
						_near.append(f.at)
			_near.sort_custom(func(a, b): return a.distance_squared_to(ear) < b.distance_squared_to(ear))
		for i in 2:
			var p := _fires[i]
			var on := i < _near.size()
			if on:
				p.global_position = _near[i]
				p.volume_db = float(level.fire) + 4.0
			if on != p.playing:
				if on:
					p.play(randf() * 3.0)
				else:
					p.stop()
	var heard: float = _groan * (0.35 if game.phase == game.Phase.TITLE else 1.0)
	if heard > 0.03:
		if not _crowd.playing:
			_crowd.play(randf() * 8.0)
		_crowd.global_position = _crowd.global_position.lerp(_groan_at, minf(1.0, dt * 4.0))
		_crowd.volume_db = float(level.crowd) + linear_to_db(heard) + down
	elif _crowd.playing:
		_crowd.stop()
	_far_wait -= dt
	if _far_wait <= 0.0:
		_far_wait = randf_range(9.0, 24.0)
		if game.phase != game.Phase.TITLE:
			var r := randf() * 11.2
			for n: String in FAR:
				r -= float(FAR[n])
				if r <= 0.0:
					far_off(n)
					break
	for k: String in _loops:
		if _loops[k].has_meta("db"):
			(_loops[k] as AudioStreamPlayer3D).volume_db = float(_loops[k].get_meta("db")) + down


## Somewhere over the roofs
func far_off(n: String, db := 0.0) -> void:
	if hush:
		return
	var a := randf() * TAU
	play_at(n, game.player.global_position + Vector3(cos(a), 0.2, sin(a)) * 7.0, db + randf_range(-4.0, 1.0), 0.09)


## Something that keeps humming until stop_hum: a hive, an engine.
func hum(key: String, n: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	if hush or not _has(n):
		return
	var p: AudioStreamPlayer3D = _loops.get(key)
	if p == null:
		p = _place(n)
		_loops[key] = p
		p.play(randf() * 2.0)
	p.global_position = at
	p.pitch_scale = pitch
	p.set_meta("db", float(level[n]) + db)


func stop_hum(key := "") -> void:
	for k: String in _loops.keys():
		if key == "" or k == key:
			_loops[k].queue_free()
			_loops.erase(k)


func heartbeat(on: bool, db := -4.0) -> void:
	_heart.volume_db = db
	if on and not _heart.playing:
		_heart.play()
	elif not on and _heart.playing:
		_heart.stop()


func duck(k: float) -> void:
	_duck = maxf(_duck, clampf(k, 0.0, 1.0))


func _version(n: String) -> AudioStreamWAV:
	var v: Array = streams[n]
	if v.size() == 1:
		return v[0]
	var i := randi() % v.size()
	if i == int(_picked.get(n, -1)):
		i = (i + 1 + randi() % (v.size() - 1)) % v.size()
	_picked[n] = i
	return v[i]


func _has(n: String) -> bool:
	if streams.has(n):
		return true
	if OS.is_debug_build() and not _missing.has(n):
		_missing[n] = true
		print("[sfx] there is no sound called ", n)
	return false

var _missing := {}


func play(n: String, db := 0.0, jitter := 0.04, pitch := 1.0) -> void:
	if hush or not _has(n):
		return
	# The same sound twice in a few milliseconds is just louder, so skip it
	var now := Time.get_ticks_msec()
	if now - int(_last.get(n, -999)) < 28:
		return
	_last[n] = now
	var p := _flat[_next]
	_next = (_next + 1) % _flat.size()
	p.stream = _version(n)
	p.volume_db = float(level[n]) + db
	p.pitch_scale = pitch * (1.0 + randf_range(-jitter, jitter))
	p.play()


func play_at(n: String, at: Vector3, db := 0.0, jitter := 0.06, pitch := 1.0) -> void:
	if hush or not _has(n):
		return
	if _free.is_empty():
		return
	var p: AudioStreamPlayer3D = _free.pop_back()
	p.stream = _version(n)
	p.volume_db = float(level[n]) + db
	p.pitch_scale = pitch * (1.0 + randf_range(-jitter, jitter))
	p.global_position = at
	p.play()


## What a bullet hit. Many hit at once, so only some are heard.
func strike(n: String, at: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last.get("strike", -999)) < 45 or _free.size() < 5:
		return
	_last["strike"] = now
	play_at(n, at, 0.0, 0.10)


func spare() -> int:
	return _free.size()
