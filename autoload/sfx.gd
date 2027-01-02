extends Node
## Every sound effect. Most are synthesized here: made once, then cached in user:// so later launches are instant.
## A recording of the same name in art/sounds.bin (tools/sounds_make.py) is played instead: "owl" for every owl,
## "bear/growl" only while a bear is making the noise (`who`). To take a recording out again, just remove it there.

const RATE := 22050
const CACHE_VERSION := 4   # (sounds missing from the cache are made on their own: no need to bump for new ones)

var streams := {}
var real: SoundPack     # the recordings
var who := ""           # the kind of creature making the noise (set around Creature.on_event and the like)
var heard := {}         # (tests: what was asked for -> what was played, when not null)
var listening := false


func _ready() -> void:
	_setup_buses()
	real = SoundPack.new("res://art/sounds.bin")
	real.make_all()   # (now, so nothing stutters later)
	var dir := "user://sfx_v%d" % CACHE_VERSION
	DirAccess.make_dir_recursive_absolute(dir)
	var gens := {
		"wind": [_wind, true], "crickets": [_crickets, true], "river": [_river, true], "fire": [_fire_loop, true],
		"heartbeat": [_heartbeat, true], "step": [_step, false], "click": [_click, false],
		"pickup": [_pickup, false], "coin": [_coin, false], "ui": [_ui, false],
		"gun_revolver": [_gun.bind(0.7, 95.0, 34.0, 5.0), false],
		"gun_shotgun": [_gun.bind(0.9, 62.0, 22.0, 3.5), false],
		"gun_rifle": [_gun.bind(1.1, 80.0, 60.0, 2.6), false],
		"gun_derringer": [_gun.bind(0.5, 120.0, 42.0, 6.0), false],
		"bow": [_bow, false], "pump": [_clacks.bind(0.5, [0.0, 0.24]), false],
		"bolt": [_clacks.bind(0.7, [0.0, 0.16, 0.38, 0.5]), false],
		"reload": [_clacks.bind(0.8, [0.1, 0.62]), false], "shell": [_clacks.bind(0.25, [0.02]), false],
		"empty": [_clacks.bind(0.1, [0.0]), false], "swing": [_swing, false], "hit": [_hit, false], "headshot": [_headshot, false],
		"hurt": [_hurt, false], "howl": [_howl, false], "roar": [_roar, false], "growl": [_growl, false],
		"shriek": [_shriek, false], "hiss": [_hiss, false], "cackle": [_cackle, false],
		"chime": [_chime, false], "scratch": [_scratch, false], "thump": [_thump_snd, false],
		"breath": [_breath, false], "jumpscare": [_jumpscare, false], "ignite": [_ignite, false],
		"death": [_death, false], "sting": [_sting, false], "dawn": [_dawn, false], "night": [_night, false],
		"door": [_door, false], "drink": [_drink, false], "eat": [_eat, false], "owl": [_owl, false],
		"snap": [_snap, false], "rock": [_rock, false], "chirp": [_chirp, false], "snort": [_snort, false],
		"craft": [_craft, false],
		"grey_warble": [_grey_warble, false], "moth_screech": [_moth_screech, false], "wingflap": [_wingflap, false],
		"whistle": [_whistle, false], "knock": [_knock, false],
		"rain": [_rain, true], "rain_roof": [_rain_roof, true], "thunder": [_thunder.bind(5.5, 0.0), false], "thunder_near": [_thunder.bind(4.5, 1.0), false],
	}
	gens.merge(_cf2_gens())   # Cryptid Forest 2's new monsters (the section at the end)
	gens.merge(_gear_gens())   # Cryptid Forest 2's gear (below)
	gens.merge(_trap_gens())   # steel traps (the section at the end)
	gens["crunch"] = [_crunch, false]   # a monster finishing you off (death_scene.gd)
	gens["rip"] = [_rip, false]
	gens["glass_break"] = [_glass_break, false]   # the witch's flask, what was in it, and the Grey at work
	gens["acid"] = [_acid, false]
	gens["psi"] = [_psi, false]
	gens.merge(_monster_gens())   # breathing, clicking joints, the big scare (the section at the end)
	for key in gens:
		var path := "%s/%s.res" % [dir, key]
		var s: AudioStreamWAV = null
		if FileAccess.file_exists(path):
			s = ResourceLoader.load(path) as AudioStreamWAV
		if s == null:
			var gen: Callable = gens[key][0]
			var samples: PackedFloat32Array = gen.call()
			s = _make(_norm(samples, 0.9), bool(gens[key][1]))
			ResourceSaver.save(s, path)
		streams[key] = s


func _setup_buses() -> void:
	if AudioServer.get_bus_index("World") == -1:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "World")
		AudioServer.set_bus_send(idx, "Master")
		var rev := AudioEffectReverb.new()
		rev.room_size = 0.85
		rev.damping = 0.45
		rev.wet = 0.2
		rev.spread = 1.0
		AudioServer.add_bus_effect(idx, rev)


# ------------------------------------------------------------ playback
func play(key: String, vol_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	var s := find(key)
	if s == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = vol_db
	p.pitch_scale = _pitch(key, pitch)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p


func play_at(key: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0, max_dist: float = 80.0) -> AudioStreamPlayer3D:
	return place(find(key), pos, vol_db, _pitch(key, pitch), max_dist)


## What's played for `key`: this creature's own recording, a recording for everyone, or the made-up sound.
func find(key: String) -> AudioStream:
	var name := who + "/" + key
	var s: AudioStream = null
	if who != "" and real.has(name):
		s = real.pick(name)
	elif real.has(key):
		name = key
		s = real.pick(key)
	else:
		name = ""
		s = streams.get(key)
	if listening:
		heard[who + "/" + key] = name if name != "" else ("made up" if s else "NOTHING")
	return s


## The short cry a creature has for this, if it was recorded (it's `who`), or else the sound it always made.
func own(key: String, or_else: String) -> String:
	return key if real.has(who + "/" + key) else or_else


## The made-up sounds are pitched to suit whoever uses them. A creature's own recording is right as it is.
func _pitch(key: String, pitch: float) -> float:
	return randf_range(0.95, 1.06) if who != "" and real.has(who + "/" + key) else pitch


func place(s: AudioStream, pos: Vector3, vol_db: float, pitch: float, max_dist: float) -> AudioStreamPlayer3D:
	var scene := get_tree().current_scene
	if scene == null or not (scene is Node3D) or s == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.max_distance = max_dist
	p.unit_size = 8.0
	p.bus = "World"
	scene.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)
	return p


func attach_loop(key: String, parent: Node3D, vol_db: float = 0.0, max_dist: float = 40.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _looped(key)
	p.volume_db = vol_db
	p.max_distance = max_dist
	p.unit_size = 6.0
	p.bus = "World"
	parent.add_child(p)
	p.play(randf() * p.stream.get_length() if p.stream else 0.0)   # (side by side they'd all be in step)
	return p


func loop_2d(key: String, vol_db: float = 0.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _looped(key)
	p.volume_db = vol_db
	add_child(p)
	p.play()
	return p


func _looped(key: String) -> AudioStream:
	var s := real.stream(key)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
		return s
	return streams.get(key)


func rp() -> float:
	return randf_range(0.9, 1.1)


# ------------------------------------------------------------ helpers
func _make(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = samples.size()
	return s


func _norm(s: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for v in s:
		m = maxf(m, absf(v))
	var k := peak / m
	for i in range(s.size()):
		s[i] *= k
	return s


func _buf(dur: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(int(dur * RATE))
	return o


func _loopfade(o: PackedFloat32Array, n: int, f: int) -> PackedFloat32Array:
	for i in range(f):
		var k := float(i) / f
		o[i] = o[i] * k + o[n + i] * (1.0 - k)
	o.resize(n)
	return o


func _nz() -> float:
	return randf() * 2.0 - 1.0


# ------------------------------------------------------------ ambience loops
func _wind() -> PackedFloat32Array:
	var n := int(4.0 * RATE)
	var f := int(0.5 * RATE)
	var o := _buf(4.5)
	var a := 0.0
	var b := 0.0
	for i in range(n + f):
		var t := float(i) / RATE
		var g := 0.55 + 0.45 * sin(TAU * t / 4.0) * sin(TAU * t / 2.0 + 1.0)
		var c := 0.012 + 0.03 * g
		a += (_nz() - a) * c
		b += (a - b) * c
		o[i] = b * g
	return _loopfade(o, n, f)


func _crickets() -> PackedFloat32Array:
	var o := _buf(3.0)
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		var ta := fmod(t, 0.6)
		if ta < 0.13:
			var pa := fmod(ta, 0.043)
			if pa < 0.024:
				v += sin(TAU * 4400.0 * t) * sin(PI * pa / 0.024)
		var tb := fmod(t + 0.21, 0.75)
		if tb < 0.1:
			var pb := fmod(tb, 0.033)
			if pb < 0.02:
				v += 0.55 * sin(TAU * 3900.0 * t) * sin(PI * pb / 0.02)
		o[i] = v
	return o


func _river() -> PackedFloat32Array:
	var n := int(3.0 * RATE)
	var f := int(0.4 * RATE)
	var o := _buf(3.4)
	var a := 0.0
	var b := 0.0
	for i in range(n + f):
		var t := float(i) / RATE
		var x := _nz()
		a += (x - a) * 0.2
		b += (x - b) * 0.015
		var g := 0.8 + 0.2 * sin(TAU * t / 1.5)
		o[i] = (a - b) * g
	return _loopfade(o, n, f)


func _fire_loop() -> PackedFloat32Array:
	var n := int(2.5 * RATE)
	var f := int(0.4 * RATE)
	var o := _buf(2.9)
	var a := 0.0
	var pop := 0.0
	for i in range(n + f):
		a += (_nz() - a) * 0.06
		if randf() < 0.0007:
			pop = randf_range(0.5, 1.2)
		var v := a * 1.4 + pop * _nz()
		pop *= 0.992
		o[i] = v
	return _loopfade(o, n, f)


func _heartbeat() -> PackedFloat32Array:
	var o := _buf(1.0)
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = _beat(t, 0.0, 1.0) + _beat(t, 0.27, 0.7)
	return o


func _beat(t: float, t0: float, amp: float) -> float:
	var d := t - t0
	if d < 0.0 or d > 0.3:
		return 0.0
	return amp * sin(TAU * (58.0 - 45.0 * d) * d) * exp(-d * 18.0)


# ------------------------------------------------------------ player sounds
func _step() -> PackedFloat32Array:
	var o := _buf(0.2)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var x := _nz()
		a += (x - a) * 0.3
		var v := (x - a) * 0.35 + a * 0.9
		if randf() < 0.015:
			v += _nz() * 1.4
		o[i] = v * exp(-t * 26.0)
	return o


func _click() -> PackedFloat32Array:
	var o := _buf(0.05)
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = sin(TAU * 2100.0 * t) * exp(-t * 220.0) + _nz() * exp(-t * 400.0) * 0.5
	return o


func _pickup() -> PackedFloat32Array:
	var o := _buf(0.28)
	for i in range(o.size()):
		var t := float(i) / RATE
		var f := 880.0 if t < 0.09 else 1320.0
		var d := t if t < 0.09 else t - 0.09
		o[i] = sin(TAU * f * t) * exp(-d * 18.0)
	return o


func _coin() -> PackedFloat32Array:
	var o := _buf(0.45)
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := sin(TAU * 1568.0 * t) * exp(-t * 9.0)
		if t > 0.07:
			v += sin(TAU * 2093.0 * t) * exp(-(t - 0.07) * 8.0)
		o[i] = v
	return o


func _ui() -> PackedFloat32Array:
	var o := _buf(0.06)
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = sin(TAU * 1250.0 * t) * exp(-t * 70.0)
	return o


func _gun(dur: float, boom_f: float, crack: float, tail: float) -> PackedFloat32Array:
	var o := _buf(dur)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var cr := _nz() * exp(-t * crack)
		a += (_nz() - a) * 0.07
		var tl := a * exp(-t * tail) * 2.6
		var boom := sin(TAU * boom_f * t * (1.0 - t * 0.7)) * exp(-t * 15.0)
		o[i] = tanh((cr * 1.3 + boom + tl) * 1.8)
	return o


func _bow() -> PackedFloat32Array:
	var o := _buf(0.4)
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = sin(TAU * 190.0 * t) * exp(-t * 14.0) * 0.8 + _nz() * exp(-t * 60.0) * 0.6
	return o


func _clacks(dur: float, times: Array) -> PackedFloat32Array:
	var o := _buf(dur)
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for t0 in times:
			var d: float = t - float(t0)
			if d >= 0.0 and d < 0.12:
				v += (sin(TAU * 2400.0 * d) + 0.7 * sin(TAU * 3700.0 * d)) * exp(-d * 80.0)
				v += _nz() * exp(-d * 150.0) * 0.8
		o[i] = v
	return o


func _swing() -> PackedFloat32Array:
	var dur := 0.3
	var o := _buf(dur)
	var a := 0.0
	var b := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var e := sin(PI * t / dur)
		var c := 0.04 + 0.35 * e
		a += (_nz() - a) * c
		b += (a - b) * c
		o[i] = (a - b) * e
	return o


func _hit() -> PackedFloat32Array:
	var o := _buf(0.3)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.1
		o[i] = sin(TAU * 105.0 * t) * exp(-t * 22.0) + a * exp(-t * 16.0) * 2.0
	return o


## A bright metallic "ting" on top of the hit, so a head shot sounds different.
func _headshot() -> PackedFloat32Array:
	var o := _buf(0.45)
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = (sin(TAU * 1760.0 * t) + 0.6 * sin(TAU * 2640.0 * t) + 0.3 * sin(TAU * 3960.0 * t)) \
			* exp(-t * 9.0) * smoothstep(0.0, 0.003, t)
	return o


func _hurt() -> PackedFloat32Array:
	var dur := 0.42
	var o := _buf(dur)
	var a := 0.0
	var ph := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		ph += (155.0 - 50.0 * t) / RATE
		var saw := 2.0 * fmod(ph, 1.0) - 1.0
		a += (saw - a) * 0.12
		var env := smoothstep(0.0, 0.03, t) * exp(-t * 6.0)
		o[i] = (a + _nz() * 0.15) * env
	return o


# ------------------------------------------------------------ creatures
func _howl() -> PackedFloat32Array:
	var o := _buf(3.3)
	var p1 := 0.0
	var p2 := 0.0
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var f := 250.0 + 270.0 * smoothstep(0.0, 0.8, t) - 330.0 * smoothstep(1.2, 3.2, t)
		f += 9.0 * sin(TAU * 5.5 * t)
		p1 += TAU * f / RATE
		p2 += TAU * f * 1.013 / RATE
		var v := sin(p1) + 0.3 * sin(2.0 * p1) + 0.15 * sin(3.0 * p1) + 0.6 * sin(p2)
		a += (_nz() - a) * 0.1
		v += a * 0.8
		o[i] = v * smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(2.2, 3.3, t))
	return o


func _roar() -> PackedFloat32Array:
	var o := _buf(2.2)
	var ph := 0.0
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		ph += (85.0 + 25.0 * sin(PI * t / 2.2)) / RATE
		var saw := 2.0 * fmod(ph, 1.0) - 1.0
		var am := 0.6 + 0.4 * sin(TAU * 27.0 * t)
		a += (_nz() - a) * 0.09
		var env := smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(1.4, 2.2, t))
		o[i] = tanh((saw * am + a * 2.0) * 1.6) * env
	return o


func _growl() -> PackedFloat32Array:
	var o := _buf(1.3)
	var ph := 0.0
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		ph += 68.0 / RATE
		var saw := 2.0 * fmod(ph, 1.0) - 1.0
		a += (_nz() - a) * 0.05
		var am := 0.5 + 0.5 * sin(TAU * 31.0 * t)
		o[i] = (saw * 0.5 + a * 3.0) * am * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.9, 1.3, t))
	return o


func _shriek() -> PackedFloat32Array:
	var o := _buf(1.0)
	var ph := 0.0
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		ph += TAU * (2300.0 - 1300.0 * t + 60.0 * sin(TAU * 13.0 * t)) / RATE
		var x := _nz()
		a += (x - a) * 0.5
		o[i] = tanh((sin(ph) + (x - a) * 0.6) * 2.0) * smoothstep(0.0, 0.04, t) * exp(-t * 2.5)
	return o


func _hiss() -> PackedFloat32Array:
	var o := _buf(0.7)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var x := _nz()
		a += (x - a) * 0.4
		o[i] = (x - a) * (0.6 + 0.4 * sin(TAU * 40.0 * t)) * smoothstep(0.0, 0.05, t) * exp(-t * 3.0)
	return o


func _cackle() -> PackedFloat32Array:
	var o := _buf(0.9)
	var ph := 0.0
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var k := fmod(t, 0.16)
		var on := k < 0.09
		ph += (230.0 + 60.0 * sin(TAU * 3.0 * t)) / RATE
		var saw := 2.0 * fmod(ph, 1.0) - 1.0
		a += (saw - a) * 0.25
		o[i] = a * (sin(PI * k / 0.09) if on else 0.0) * (1.0 - t / 0.9)
	return o


func _chime() -> PackedFloat32Array:
	var o := _buf(1.2)
	var notes := [2093.0, 2637.0, 3136.0, 2349.0, 3520.0, 2794.0]
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for j in range(notes.size()):
			var d := t - j * 0.11
			if d > 0.0:
				v += sin(TAU * float(notes[j]) * d) * exp(-d * 7.0)
		o[i] = v * (0.8 + 0.2 * sin(TAU * 7.0 * t))
	return o


func _scratch() -> PackedFloat32Array:
	var o := _buf(1.1)
	var a := 0.0
	var b := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var k := fmod(t, 0.36)
		var e := sin(PI * k / 0.28) if k < 0.28 else 0.0
		var x := _nz()
		a += (x - a) * 0.55
		b += (x - b) * 0.08
		var grain := 0.4 + 0.6 * absf(sin(TAU * 85.0 * t + sin(t * 40.0)))
		o[i] = (a - b) * e * grain
	return o


func _thump_snd() -> PackedFloat32Array:
	var o := _buf(0.7)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.04
		o[i] = tanh((sin(TAU * 44.0 * t) * exp(-t * 9.0) + a * 3.0 * exp(-t * 18.0)) * 2.0)
	return o


func _breath() -> PackedFloat32Array:
	var o := _buf(2.3)
	var a := 0.0
	var b := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var e := 0.0
		if t < 0.9:
			e = sin(PI * t / 0.9) * 0.6
		elif t > 1.05 and t < 2.25:
			e = sin(PI * (t - 1.05) / 1.2)
		var x := _nz()
		a += (x - a) * 0.25
		b += (x - b) * 0.03
		o[i] = (a - b) * e
	return o


func _jumpscare() -> PackedFloat32Array:
	var o := _buf(1.4)
	var fs := [740.0, 784.0, 1046.0, 1108.0, 1480.0]
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for f in fs:
			v += sin(TAU * float(f) * t * (1.0 + 0.004 * sin(TAU * 9.0 * t)))
		v += _nz() * 1.2
		o[i] = tanh(v * 0.8) * smoothstep(0.0, 0.01, t) * exp(-t * 2.2)
	return o


func _ignite() -> PackedFloat32Array:
	var dur := 1.1
	var o := _buf(dur)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * (0.02 + 0.3 * t / dur)
		o[i] = (a * 2.0 + sin(TAU * 60.0 * t) * exp(-t * 6.0) * 0.6) * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.7, dur, t))
	return o


func _death() -> PackedFloat32Array:
	var o := _buf(1.5)
	var ph := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		ph += TAU * (700.0 - 560.0 * smoothstep(0.0, 1.5, t)) / RATE
		o[i] = tanh((sin(ph) + 0.5 * sin(ph * 1.5) + _nz() * 0.4) * 1.8) * smoothstep(0.0, 0.03, t) * (1.0 - t / 1.5)
	return o


# ------------------------------------------------------------ music-ish stings
func _sting() -> PackedFloat32Array:
	var o := _buf(1.8)
	var fs := [311.1, 329.6, 466.2, 622.3]
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for f in fs:
			var ph := fmod(float(f) * t, 1.0)
			v += (2.0 * ph - 1.0) * 0.5
		var trem := 0.7 + 0.3 * sin(TAU * 14.0 * t)
		o[i] = tanh(v * 0.9) * trem * smoothstep(0.0, 0.02, t) * exp(-t * 1.6)
	return o


func _dawn() -> PackedFloat32Array:
	var o := _buf(3.6)
	var fs := [261.6, 329.6, 392.0, 523.3, 659.3]
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for f in fs:
			v += sin(TAU * float(f) * t) + 0.2 * sin(TAU * float(f) * 2.0 * t)
		o[i] = v * smoothstep(0.0, 1.2, t) * (1.0 - smoothstep(2.4, 3.6, t))
	return o


func _night() -> PackedFloat32Array:
	var o := _buf(4.5)
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := sin(TAU * 55.0 * t) + sin(TAU * 58.3 * t) + 0.6 * sin(TAU * 82.4 * t) + 0.3 * sin(TAU * 116.5 * t)
		o[i] = v * smoothstep(0.0, 1.5, t) * (1.0 - smoothstep(3.0, 4.5, t))
	return o


# ------------------------------------------------------------ world sounds
func _door() -> PackedFloat32Array:
	var dur := 0.75
	var o := _buf(dur)
	var ph := 0.0
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		ph += (170.0 + 70.0 * sin(TAU * 1.3 * t) + randf_range(-25.0, 25.0)) / RATE
		var saw := 2.0 * fmod(ph, 1.0) - 1.0
		a += (saw - a) * 0.3
		o[i] = a * sin(PI * t / dur)
	return o


func _drink() -> PackedFloat32Array:
	var o := _buf(0.7)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var k := fmod(t, 0.23)
		a += (_nz() - a) * 0.15
		o[i] = (sin(TAU * (320.0 + 500.0 * k) * k) * exp(-k * 25.0) + a * 0.6) * (1.0 - t / 0.7)
	return o


func _eat() -> PackedFloat32Array:
	var o := _buf(0.6)
	for i in range(o.size()):
		var t := float(i) / RATE
		var k := fmod(t, 0.2)
		o[i] = _nz() * exp(-k * 30.0) * (1.0 if randf() > 0.3 else 0.3)
	return o


func _owl() -> PackedFloat32Array:
	var o := _buf(1.3)
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		if t < 0.35:
			v = sin(TAU * 390.0 * t) * sin(PI * t / 0.35)
		elif t > 0.5 and t < 1.2:
			v = sin(TAU * 370.0 * t) * sin(PI * (t - 0.5) / 0.7)
		o[i] = v
	return o


func _snap() -> PackedFloat32Array:
	var o := _buf(0.3)
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := _nz() * exp(-t * 120.0)
		if t > 0.08:
			v += _nz() * exp(-(t - 0.08) * 90.0) * 0.7
		o[i] = v
	return o


func _rock() -> PackedFloat32Array:
	var o := _buf(0.3)
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = sin(TAU * 620.0 * t) * exp(-t * 40.0) + _nz() * exp(-t * 70.0) * 0.6
	return o


func _chirp() -> PackedFloat32Array:
	var o := _buf(0.35)
	for i in range(o.size()):
		var t := float(i) / RATE
		var k := fmod(t, 0.09)
		o[i] = sin(TAU * (2500.0 + 9000.0 * k) * k) * (sin(PI * k / 0.06) if k < 0.06 else 0.0)
	return o


func _snort() -> PackedFloat32Array:
	var o := _buf(0.45)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.12
		o[i] = a * sin(PI * t / 0.45)
	return o


func _craft() -> PackedFloat32Array:
	var o := _buf(0.9)
	for i in range(o.size()):
		var t := float(i) / RATE
		var k := fmod(t, 0.3)
		o[i] = sin(TAU * 520.0 * k) * exp(-k * 35.0) + _nz() * exp(-k * 80.0) * 0.5
	return o


## The greys: an eerie, ring-modulated warble broken into uneven chitters.
func _grey_warble() -> PackedFloat32Array:
	var o := _buf(1.3)
	var ph := 0.0
	var ph2 := 0.0
	var gph := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var f := 820.0 + 260.0 * sin(TAU * 0.9 * t + 0.6) + 140.0 * sin(TAU * 8.5 * t)
		ph += TAU * f / RATE
		ph2 += TAU * f * 1.51 / RATE
		gph += TAU * (15.0 + 7.0 * sin(TAU * 1.3 * t)) / RATE
		var v := sin(ph) * (0.6 + 0.4 * sin(ph2)) + 0.25 * sin(ph * 2.02)
		var g := 0.5 + 0.5 * sin(gph)
		g *= g
		var env := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.85, 1.3, t))
		o[i] = v * (0.3 + 0.7 * g) * env
	return o


## Mothman: a long, harsh, fluttering screech that drops in pitch.
func _moth_screech() -> PackedFloat32Array:
	var o := _buf(1.9)
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var f := 1700.0 + 900.0 * smoothstep(0.0, 0.25, t) - 800.0 * smoothstep(0.4, 1.8, t)
		f += 70.0 * sin(TAU * 23.0 * t)
		p1 += TAU * f / RATE
		p2 += TAU * f * 1.013 / RATE
		p3 += TAU * f * 0.5 / RATE
		var x := _nz()
		a += (x - a) * 0.35
		var v := sin(p1) + 0.8 * sin(p2) + 0.4 * sin(p3) + (x - a) * 0.55
		var trem := 0.72 + 0.28 * sin(TAU * 31.0 * t)
		var env := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(1.1, 1.9, t))
		o[i] = tanh(v * 1.8 * trem) * env
	return o


## One heavy beat of big wings: a low whump of air with a leathery rustle.
func _wingflap() -> PackedFloat32Array:
	var o := _buf(0.5)
	var a := 0.0
	var b := 0.0
	var ph := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var x := _nz()
		a += (x - a) * 0.05
		b += (x - b) * 0.4
		ph += TAU * (70.0 - 30.0 * t) / RATE
		var whoosh := a * 6.0 * smoothstep(0.0, 0.07, t) * exp(-t * 9.0)
		var thump := sin(ph) * exp(-t * 14.0) * smoothstep(0.0, 0.01, t) * 0.8
		var rustle := (x - b) * 0.25 * smoothstep(0.03, 0.08, t) * exp(-t * 12.0)
		o[i] = whoosh + thump + rustle
	return o


## An old steam locomotive whistle: a loud, slightly sour two-tone chord with a breathy burst of steam
## at the start and a hiss as it dies. The pitch scoops up as the pressure builds and sags at the end.
func _whistle() -> PackedFloat32Array:
	var o := _buf(2.75)
	var p1 := 0.0
	var p2 := 0.0
	var a := 0.0
	var b := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var press := smoothstep(0.04, 0.3, t) * (1.0 - smoothstep(2.1, 2.5, t))
		var bend := 0.93 + 0.07 * press
		var vib := 1.0 + 0.003 * sin(TAU * 5.5 * t)
		p1 += TAU * 392.0 * bend * vib / RATE
		p2 += TAU * 474.0 * bend * vib / RATE   # a hair sharp of a minor third: it beats against the low tone
		var tone := sin(p1) + 0.3 * sin(2.0 * p1) + 0.12 * sin(3.0 * p1)
		tone += 0.9 * (sin(p2) + 0.3 * sin(2.0 * p2) + 0.1 * sin(3.0 * p2))
		var x := _nz()
		a += (x - a) * 0.6
		b += (a - b) * 0.2
		var hiss := a - b
		var burst := smoothstep(0.0, 0.02, t) * exp(-t * 7.0)
		var release := smoothstep(2.15, 2.3, t) * (1.0 - smoothstep(2.35, 2.75, t))
		o[i] = tone * press * 0.55 + hiss * (0.35 * press + 1.6 * burst + 1.1 * release)
	return o


## One hollow knock on rock or old timber: a deep woody thunk with a short click on top.
func _knock() -> PackedFloat32Array:
	var o := _buf(0.25)
	var a := 0.0
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var drop := 1.0 - 0.12 * minf(t / 0.08, 1.0)
		p1 += TAU * 150.0 * drop / RATE
		p2 += TAU * 372.0 * drop / RATE
		p3 += TAU * 655.0 / RATE
		var x := _nz()
		a += (x - a) * 0.3
		var body := sin(p1) * exp(-t * 26.0) + 0.5 * sin(p2) * exp(-t * 42.0) + 0.25 * sin(p3) * exp(-t * 75.0)
		var click := a * exp(-t * 380.0) * 1.4
		o[i] = (body + click) * smoothstep(0.0, 0.0015, t) * (1.0 - smoothstep(0.2, 0.25, t))
	return o


# ------------------------------------------------------------ weather
## Rain all round: a soft hiss of countless far drops, with nearer ones ticking on the leaves and ground.
func _rain() -> PackedFloat32Array:
	var n := int(4.0 * RATE)
	var f := int(0.5 * RATE)
	var o := _buf(4.5)
	var lp := 0.0
	var hp := 0.0
	var tick := 0.0
	var ph := 0.0
	var fr := 3000.0
	for i in range(n + f):
		var t := float(i) / RATE
		var x := _nz()
		lp += (x - lp) * 0.3        # the harsh top off
		hp += (lp - hp) * 0.03      # and the rumble out of the bottom
		var swell := 0.85 + 0.15 * sin(TAU * t / 2.0) * sin(TAU * t / 0.8 + 1.0)
		if randf() < 0.0035:
			tick = randf_range(0.15, 0.6)
			fr = randf_range(1500.0, 4200.0)
		ph += fr / RATE
		var d := tick * sin(TAU * ph)
		tick *= 0.982
		o[i] = (lp - hp) * swell + d * 0.6
	return _loopfade(o, n, f)


## Rain on the roof overhead: lots of dull little knocks on the boards, a muffled roar through the
## ceiling, and now and then a fat drip off the eaves.
func _rain_roof() -> PackedFloat32Array:
	var n := int(4.0 * RATE)
	var f := int(0.5 * RATE)
	var o := _buf(4.5)
	var a := 0.0
	var b := 0.0
	var knock := 0.0
	var ph := 0.0
	var fr := 300.0
	var drip := 0.0
	var dph := 0.0
	var dfr := 900.0
	for i in range(n + f):
		var x := _nz()
		a += (x - a) * 0.06
		b += (a - b) * 0.25
		if randf() < 0.007:
			knock = randf_range(0.2, 1.0)
			fr = randf_range(160.0, 420.0)
		ph += fr / RATE
		var k := knock * sin(TAU * ph)
		knock *= 0.9965
		if randf() < 0.0002:
			drip = randf_range(0.5, 1.0)
			dfr = randf_range(700.0, 1100.0)
		dph += dfr * (1.0 + drip * 0.5) / RATE
		var dv := drip * sin(TAU * dph)
		drip *= 0.9985
		o[i] = b * 2.2 + k * 0.45 + dv * 0.25
	return _loopfade(o, n, f)


## Thunder: a long low rumble that rolls (swelling again and again) and dies away. `crack` adds the
## sharp, tearing crack of a strike close by.
func _thunder(dur: float, crack: float) -> PackedFloat32Array:
	var o := _buf(dur)
	var a := 0.0
	var b := 0.0
	var c := 0.0
	var roll := 0.3
	var goal := 1.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var x := _nz()
		a += (x - a) * 0.025     # the deep rumble
		b += (x - b) * 0.08      # its grit (what small speakers can play)
		c += (x - c) * 0.5       # the crack's tearing hiss
		if randf() < 0.00012:    # a new roll two or three times a second
			goal = randf_range(0.25, 1.0)
		roll += (goal - roll) * 0.0006
		var env := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(dur * 0.35, dur, t))
		var v := (a * 6.0 + b * 2.0) * (0.35 + roll) * env
		if crack > 0.0:
			var ce := exp(-t * 6.0) * smoothstep(0.0, 0.005, t)
			v += crack * (c * 0.9 + a * 6.0) * ce
		o[i] = tanh(v * 1.5)
	return o


# ------------------------------------------------------------ Cryptid Forest 2's new monsters
func _cf2_gens() -> Dictionary:
	return {"cf2_scream": [_cf2_scream, false], "cf2_splash": [_cf2_splash, false], "cf2_gurgle": [_cf2_gurgle, false],
		"cf2_bellow": [_cf2_bellow, false], "cf2_steam": [_cf2_steam, false]}


## The Snallygaster's scream: it sounds like a steam whistle (the same two sour tones a minor third apart as
## Number 9's, higher), with a shrill edge an octave up, a breathy burst, and the waver and rasp of a living
## throat. This is the "whistle" the kids heard in the Deep Line.
func _cf2_scream() -> PackedFloat32Array:
	var o := _buf(2.6)
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	var a := 0.0
	var b := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var press := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(1.9, 2.55, t))
		var bend := 0.86 + 0.14 * smoothstep(0.0, 0.35, t) - 0.08 * smoothstep(1.4, 2.5, t)
		var vib := 1.0 + 0.012 * sin(TAU * 6.5 * t) + 0.004 * sin(TAU * 31.0 * t)
		p1 += TAU * 523.0 * bend * vib / RATE
		p2 += TAU * 634.0 * bend * vib / RATE
		p3 += TAU * 1049.0 * bend * vib / RATE
		var tone := sin(p1) + 0.35 * sin(2.0 * p1) + 0.9 * (sin(p2) + 0.3 * sin(2.0 * p2)) + 0.35 * sin(p3)
		var x := _nz()
		a += (x - a) * 0.55
		b += (a - b) * 0.18
		var rasp := 0.75 + 0.25 * sin(TAU * 43.0 * t)
		var burst := smoothstep(0.0, 0.02, t) * exp(-t * 6.0)
		o[i] = tanh(tone * press * rasp * 0.9) * 0.6 + (a - b) * (0.3 * press + 1.4 * burst)
	return o


## A huge splash: the white crash of water, a deep whump under it, and the spray pattering back down.
func _cf2_splash() -> PackedFloat32Array:
	var o := _buf(2.2)
	var a := 0.0
	var b := 0.0
	var ph := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var x := _nz()
		a += (x - a) * 0.5
		b += (x - b) * 0.06
		ph += TAU * (55.0 - 15.0 * t) / RATE
		var crash := (x * 0.6 + a * 0.4) * smoothstep(0.0, 0.01, t) * exp(-t * 3.2)
		var whump := b * 3.5 * exp(-t * 2.2) + sin(ph) * exp(-t * 7.0) * 0.9
		var patter := (x - a) * 0.45 * smoothstep(0.3, 0.6, t) * (1.0 - smoothstep(1.2, 2.2, t))
		o[i] = crash + whump + patter
	return o


## A low gurgle from deep, still water: bubbles rising and popping over a dark rumble.
func _cf2_gurgle() -> PackedFloat32Array:
	var o := _buf(2.6)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.02
		o[i] = a * 3.5 * smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(2.1, 2.6, t))
	var tt := 0.05
	while tt < 2.35:
		var f0 := randf_range(80.0, 210.0)
		var dur := randf_range(0.05, 0.12)
		var ph := 0.0
		var i0 := int(tt * RATE)
		for k in range(int(dur * RATE)):
			var s := float(k) / RATE
			ph += TAU * f0 * (1.0 + s * 9.0) / RATE   # each bubble's pitch rises as it pops
			if i0 + k < o.size():
				o[i0 + k] += sin(ph) * exp(-s * 28.0) * 0.8
		tt += randf_range(0.06, 0.24)
	return o


## The Sheepsquatch: a deep, buzzing ram's bellow with a goat's quaver in it ("maa-aa-aa").
func _cf2_bellow() -> PackedFloat32Array:
	var o := _buf(1.7)
	var ph := 0.0
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var f := 92.0 + 18.0 * smoothstep(0.0, 0.25, t) - 22.0 * smoothstep(0.8, 1.6, t)
		ph += TAU * f / RATE
		var v := 0.0
		for h in range(1, 10):   # a buzzy throat, loudest round 650 Hz (an "aa")
			var fh := f * h
			v += sin(ph * h) * (1.0 / h + 0.8 * exp(-pow((fh - 650.0) / 260.0, 2.0)))
		var quaver := 0.65 + 0.35 * sin(TAU * 7.5 * t)
		var env := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(1.2, 1.7, t))
		a += (_nz() - a) * 0.3
		o[i] = (tanh(v * 0.9) * quaver + a * 0.15) * env
	return o


## Number 9's steam blast: a roaring hiss of steam that starts with a bang and dies away.
func _cf2_steam() -> PackedFloat32Array:
	var o := _buf(2.2)
	var a := 0.0
	var b := 0.0
	var c := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var x := _nz()
		a += (x - a) * 0.7
		b += (a - b) * 0.12
		c += (x - c) * 0.03
		var env := smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(1.3, 2.2, t))
		var bang := exp(-t * 18.0) * 1.5
		o[i] = ((a - b) * (1.0 + bang) + c * 2.0) * env * (0.85 + 0.15 * sin(TAU * 9.0 * t))
	return o


# ------------------------------------------------------------ Cryptid Forest 2's gear
func _gear_gens() -> Dictionary:
	return {
		"gun_lever": [_gun.bind(0.95, 84.0, 46.0, 3.0), false],
		"lever": [_clacks.bind(0.5, [0.0, 0.2]), false],
		"crossbow": [_crossbow, false],
		"crank": [_clacks.bind(1.3, [0.0, 0.13, 0.26, 0.39, 0.52, 0.65, 0.78, 0.91, 1.1]), false],
		"clink": [_clink, false],
		"glow_snap": [_glow_snap, false],
		"spike": [_spike_ring, false],
		"siren": [_siren, true],
	}


## The fire tower's siren: two rings of holes spinning in step, so two notes a minor third apart, rising and falling.
## Every note fits the loop a whole number of times, so there's no click where it starts again.
func _siren() -> PackedFloat32Array:
	var secs := 6.0
	var o := _buf(secs)
	var p1 := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		p1 += TAU * (400.0 - 110.0 * cos(TAU * t / secs)) / RATE
		var p2 := p1 * 1.2
		var x := sin(p1) + 0.5 * sin(2.0 * p1) + 0.34 * sin(3.0 * p1) + 0.2 * sin(4.0 * p1) + 0.12 * sin(5.0 * p1)
		x += 0.7 * (sin(p2) + 0.5 * sin(2.0 * p2) + 0.3 * sin(3.0 * p2))
		o[i] = x * (0.8 - 0.2 * cos(TAU * t / secs)) + _nz() * 0.05
	return o


## The crossbow: a deep thunk and the string's short twang.
func _crossbow() -> PackedFloat32Array:
	var o := _buf(0.45)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.2
		var thunk := sin(TAU * 95.0 * t) * exp(-t * 30.0)
		var twang := sin(TAU * 260.0 * t * (1.0 - t * 0.4)) * exp(-t * 11.0) * 0.6
		o[i] = thunk + twang + a * exp(-t * 90.0) * 1.2
	return o


## A pick on rock: a bright metal clink with a gritty crack under it.
func _clink() -> PackedFloat32Array:
	var o := _buf(0.5)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.5
		var ring := (sin(TAU * 2150.0 * t) + 0.6 * sin(TAU * 3380.0 * t) + 0.35 * sin(TAU * 5070.0 * t)) * exp(-t * 14.0)
		o[i] = (ring * 0.7 + a * exp(-t * 60.0) * 1.3) * smoothstep(0.0, 0.002, t)
	return o


## Bending a glow stick till it cracks, then a soft fizz.
func _glow_snap() -> PackedFloat32Array:
	var o := _buf(0.6)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.35
		var crack := _nz() * exp(-maxf(t - 0.05, 0.0) * 120.0) * (1.0 if t > 0.05 else 0.0)
		var fizz := a * 0.25 * smoothstep(0.08, 0.15, t) * exp(-t * 4.0)
		o[i] = crack + fizz
	return o


## An iron spike hitting the ground: a low, long iron ring.
func _spike_ring() -> PackedFloat32Array:
	var o := _buf(0.9)
	for i in range(o.size()):
		var t := float(i) / RATE
		o[i] = (sin(TAU * 880.0 * t) + 0.5 * sin(TAU * 1390.0 * t) + 0.3 * sin(TAU * 2330.0 * t)) * exp(-t * 5.0) \
			* smoothstep(0.0, 0.002, t) + _nz() * exp(-t * 80.0) * 0.6
	return o


# ------------------------------------------------------------ steel traps (scripts/game/traps.gd)
func _trap_gens() -> Dictionary:
	return {"trap_snap": [_trap_snap, false], "trap_set": [_trap_set, false], "chain": [_chain, false]}


## The jaws slamming shut: a hard double strike (one jaw a hair after the other), the ring of the steel
## (out-of-tune partials, like a struck bar), and a thud through the ground.
func _trap_snap() -> PackedFloat32Array:
	var o := _buf(0.9)
	var parts := [[1270.0, 9.0, 0.5], [2110.0, 12.0, 0.4], [3330.0, 16.0, 0.3], [4890.0, 22.0, 0.22], [690.0, 7.0, 0.3]]
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for t0 in [0.0, 0.013]:
			var d: float = t - float(t0)
			if d < 0.0:
				continue
			v += _nz() * exp(-d * 260.0) * 1.2   # the hit
			for pr in parts:
				v += sin(TAU * float(pr[0]) * d) * exp(-d * float(pr[1])) * float(pr[2])
		v += sin(TAU * 85.0 * t) * exp(-t * 22.0) * 0.9   # the thud
		o[i] = tanh(v * 1.4)
	return o


## Setting it: the springs creak down under a boot, then the pan's latch clicks.
func _trap_set() -> PackedFloat32Array:
	var o := _buf(0.75)
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		if t < 0.45:
			a += (_nz() - a) * 0.3
			var grain := 0.5 + 0.5 * absf(sin(TAU * 38.0 * t + sin(t * 25.0)))
			v += a * sin(PI * t / 0.45) * grain * 0.7
			v += sin(TAU * (420.0 + 160.0 * t) * t) * sin(PI * t / 0.45) * 0.12
		var d := t - 0.52
		if d >= 0.0:
			v += (sin(TAU * 2600.0 * d) + 0.6 * sin(TAU * 4100.0 * d)) * exp(-d * 70.0) + _nz() * exp(-d * 160.0) * 0.6
		o[i] = v
	return o


## A caught leg pulling: the chain clinks and drags.
func _chain() -> PackedFloat32Array:
	var o := _buf(0.6)
	var hits: Array = []
	for k in range(7):
		hits.append([randf() * 0.42, randf_range(2900.0, 5200.0), randf_range(0.4, 1.0)])
	var a := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.5
		var v := a * 0.12 * sin(PI * minf(t / 0.5, 1.0))   # the drag
		for h in hits:
			var d: float = t - float(h[0])
			if d >= 0.0 and d < 0.1:
				var f: float = h[1]
				v += (sin(TAU * f * d) + 0.5 * sin(TAU * f * 1.47 * d)) * exp(-d * 60.0) * float(h[2])
		o[i] = v
	return o


# ------------------------------------------------------------ a monster finishing you off
## Teeth going through something: a wet thud with a burst of cracks in it.
func _crunch() -> PackedFloat32Array:
	var o := _buf(0.5)
	var cracks: Array = []
	for k in range(11):
		cracks.append([pow(randf(), 1.4) * 0.24, randf_range(700.0, 2400.0), randf_range(0.4, 1.0)])
	var a := 0.0
	var b := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.16
		b += (a - b) * 0.3
		var v := b * 3.2 * exp(-t * 13.0) + sin(TAU * (70.0 - 40.0 * t) * t) * exp(-t * 15.0) * 0.9
		for c in cracks:
			var d: float = t - float(c[0])
			if d >= 0.0 and d < 0.03:
				v += _nz() * exp(-d * 190.0) * float(c[2]) * 1.1 + sin(TAU * float(c[1]) * d) * exp(-d * 230.0) * 0.5
		o[i] = tanh(v * 1.5)
	return o


## Cloth and worse tearing: rough noise that rises, in ragged bursts.
func _rip() -> PackedFloat32Array:
	var o := _buf(0.6)
	var a := 0.0
	var b := 0.0
	var g := 0.0
	var gate := 1.0
	for i in range(o.size()):
		var t := float(i) / RATE
		if i % 110 == 0:
			gate = randf_range(0.15, 1.0)
		g += (gate - g) * 0.05
		a += (_nz() - a) * (0.25 + 0.4 * t)
		b += (a - b) * 0.12
		var env := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.32, 0.6, t))
		o[i] = tanh(((a - b) * 2.4 * g + b * 1.8) * 1.5) * env
	return o


## A thin flask breaking: a crack, then a scatter of bright splinters.
func _glass_break() -> PackedFloat32Array:
	var o := _buf(0.7)
	var bits: Array = []
	for k in range(16):
		bits.append([pow(randf(), 1.8) * 0.32, randf_range(2600.0, 8200.0), randf_range(0.15, 0.6), randf_range(18.0, 60.0)])
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := _nz() * exp(-t * 85.0) * 0.9
		for b in bits:
			var d: float = t - float(b[0])
			if d >= 0.0:
				v += sin(TAU * float(b[1]) * d) * exp(-d * float(b[3])) * float(b[2]) * 0.4
		o[i] = tanh(v)
	return o


## Something eating into you: a fierce fizz, bubbles popping up through it.
func _acid() -> PackedFloat32Array:
	var o := _buf(3.0)
	var hi := 0.0
	var pops: Array = []
	for k in range(60):
		pops.append([randf() * 2.7, randf_range(180.0, 620.0), randf_range(0.2, 0.7)])
	for i in range(o.size()):
		var t := float(i) / RATE
		var n := _nz()
		hi += (n - hi) * 0.45
		var env := smoothstep(0.0, 0.08, t) * (0.35 + 0.65 * exp(-t * 0.9)) * (1.0 - smoothstep(2.3, 3.0, t))
		o[i] = (n - hi) * 0.5 * env * (0.7 + 0.3 * sin(t * 71.0 + 3.0 * sin(t * 13.0)))
	for p in pops:
		var i0 := int(float(p[0]) * RATE)
		for j in range(int(0.05 * RATE)):
			if i0 + j < o.size():
				var d := float(j) / RATE
				o[i0 + j] += sin(TAU * (float(p[1]) + 5200.0 * d) * d) * exp(-d * 70.0) * float(p[2]) * 0.35
	return o


## Being held by a mind: two sour tones sliding slowly upward against each other, with a throb under them.
func _psi() -> PackedFloat32Array:
	var o := _buf(3.7)
	var a := 0.0
	var b := 0.0
	var c := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var up := 1.0 + 0.35 * pow(t / 3.7, 2.0)
		a += TAU * 311.0 * up / RATE
		b += TAU * (329.0 + 9.0 * sin(t * 5.0)) * up / RATE
		c += TAU * 46.0 / RATE
		var env := smoothstep(0.0, 0.6, t) * (1.0 - smoothstep(3.4, 3.7, t))
		var beat := 0.55 + 0.45 * sin(TAU * (2.2 + 1.8 * t) * t * 0.5)
		o[i] = tanh((sin(a) + sin(b) + 0.35 * sin(a * 2.01)) * 0.3 + sin(c) * 0.7 * beat) * env * (0.45 + 0.5 * t / 3.7)
	return o


# ------------------------------------------------------------ monsters close by
func _monster_gens() -> Dictionary:
	return {"mon_breath": [_mon_breath, false], "mon_click": [_mon_click, false], "mon_sting": [_mon_sting, false]}


## Something big breathing: a long wet drag in through a torn throat, a catch, and a slow rattling breath out.
func _mon_breath() -> PackedFloat32Array:
	var o := _buf(3.4)
	var lo := 0.0
	var mid := 0.0
	var bp := 0.0
	var bq := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var e := 0.0
		var f := 700.0
		var rasp := 0.0
		if t < 1.25:
			e = pow(sin(PI * t / 1.25), 0.8) * 0.65
			f = 520.0 + 620.0 * t
			rasp = 0.35
		elif t > 1.5 and t < 3.35:
			var u := (t - 1.5) / 1.85
			e = pow(sin(PI * pow(u, 0.6)), 1.1)
			f = 760.0 - 430.0 * u
			rasp = 0.75
		var x := _nz()
		# a throat: noise rung through one moving formant, broken up by a slow rattle
		var w := TAU * f / RATE
		bp += w * (x - bq - bp * 0.35)
		bq += w * bp
		lo += (x - lo) * 0.02
		mid += (x - mid) * 0.12
		var rate := 27.0 + 9.0 * sin(t * 5.3) + 4.0 * sin(t * 13.0)
		var rattle := pow(0.5 + 0.5 * sin(TAU * rate * t), 3.0)
		var v := bp * 0.5 * (1.0 - rasp + rasp * rattle * 1.7) + (mid - lo) * 0.25
		o[i] = tanh(v * 1.3) * e
	return o


## Joints and teeth: a run of dry clicks, uneven, like knuckles.
func _mon_click() -> PackedFloat32Array:
	var o := _buf(0.9)
	var at := [0.0, 0.07, 0.115, 0.15, 0.31, 0.36, 0.52, 0.555, 0.585, 0.61]
	for k in range(at.size()):
		var t0: float = at[k]
		var f := 900.0 + 260.0 * float((k * 7) % 5)
		var amp := 0.5 + 0.12 * float((k * 3) % 5)
		for i in range(int(t0 * RATE), mini(o.size(), int((t0 + 0.05) * RATE))):
			var d := float(i) / RATE - t0
			o[i] += (_nz() * exp(-d * 900.0) + sin(TAU * f * d) * exp(-d * 190.0) * 0.8 + sin(TAU * f * 2.7 * d) * exp(-d * 320.0) * 0.4) * amp
	return o


## You looked right at it: breath sucked in, then a low bowed scrape that slides up out of tune.
func _mon_sting() -> PackedFloat32Array:
	var o := _buf(2.4)
	var a := 0.0
	var ph := [0.0, 0.0, 0.0, 0.0]
	for i in range(o.size()):
		var t := float(i) / RATE
		a += (_nz() - a) * 0.2
		var v := a * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.2, 0.26, t)) * 0.9
		var d := t - 0.2
		if d > 0.0:
			var env := smoothstep(0.0, 0.015, d) * exp(-d * 1.9)
			var s := 0.0
			for k in range(4):
				var f: float = [58.0, 61.5, 233.0, 247.5][k] * (1.0 + d * [0.0, 0.01, 0.07, 0.1][k])
				ph[k] = fmod(float(ph[k]) + f / RATE, 1.0)
				s += (2.0 * float(ph[k]) - 1.0) * [0.8, 0.8, 0.4, 0.4][k]
			v += tanh(s * (1.1 + 0.5 * sin(TAU * 11.0 * d))) * env + sin(TAU * 44.0 * d) * exp(-d * 5.0)
		o[i] = v
	return o
