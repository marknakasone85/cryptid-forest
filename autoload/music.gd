extends Node
## Dynamic music. Four looping layers crossfade with the situation:
##   day     - sparse folk plucks (Karplus-Strong "banjo") in daylight and in town
##   night   - a dark, slowly beating drone
##   tension - dissonant tremolo strings when something is near
##   chase   - pounding pulse when a monster is right on you
## Synthesized and cached like Sfx. Milestone 3 can swap in recorded tracks with the same names.

const RATE := 22050
const CACHE_VERSION := 2

var layers := {}
var targets := {"day": 0.0, "night": 0.0, "tension": 0.0, "chase": 0.0}
var levels := {"day": 0.0, "night": 0.0, "tension": 0.0, "chase": 0.0}
const MAX_DB := {"day": -10.0, "night": -8.0, "tension": -7.0, "chase": -5.0}


func _ready() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
	Settings.apply_audio()
	var dir := "user://music_v%d" % CACHE_VERSION
	DirAccess.make_dir_recursive_absolute(dir)
	var gens := {"day": _day, "night": _night_pad, "tension": _tension, "chase": _chase}
	for key in gens:
		var path := "%s/%s.res" % [dir, key]
		var s: AudioStreamWAV = null
		if FileAccess.file_exists(path):
			s = ResourceLoader.load(path) as AudioStreamWAV
		if s == null:
			var gen: Callable = gens[key]
			s = _make(_norm(gen.call(), 0.85))
			ResourceSaver.save(s, path)
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.bus = "Music"
		p.volume_db = -80.0
		add_child(p)
		layers[key] = p


## day: 0..1 how much it is daytime.  threat: 0..1 something is near.  chase: 0..1 being chased.
func set_mood(day: float, threat: float, chase: float, in_town: bool = false) -> void:
	var calm := 1.0 - maxf(threat, chase)
	targets["day"] = clampf(maxf(day, 0.8 if in_town else 0.0) * calm, 0.0, 1.0)
	targets["night"] = clampf((1.0 - day) * (1.0 - chase * 0.7) * (0.4 if in_town else 1.0), 0.0, 1.0)
	targets["tension"] = clampf(threat * (1.0 - chase * 0.5), 0.0, 1.0)
	targets["chase"] = clampf(chase, 0.0, 1.0)


func _exit_tree() -> void:
	for key in layers:
		(layers[key] as AudioStreamPlayer).stop()


func menu_mood() -> void:
	targets = {"day": 0.0, "night": 0.8, "tension": 0.15, "chase": 0.0}


func silence() -> void:
	targets = {"day": 0.0, "night": 0.0, "tension": 0.0, "chase": 0.0}


func _process(delta: float) -> void:
	for key in layers:
		var p: AudioStreamPlayer = layers[key]
		var speed := 1.5 if key == "chase" else 0.35
		levels[key] = move_toward(float(levels[key]), float(targets[key]), delta * speed)
		var lv: float = levels[key]
		if lv <= 0.001:
			if p.playing:
				p.stop()
			continue
		if not p.playing:
			p.play()
		p.volume_db = float(MAX_DB[key]) + linear_to_db(lv)


# ------------------------------------------------------------ synthesis
func _make(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = samples.size()
	return s


func _norm(s: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for v in s:
		m = maxf(m, absf(v))
	for i in range(s.size()):
		s[i] *= peak / m
	return s


## Karplus-Strong plucked string mixed into a loop buffer (wraps around for a seamless loop).
func _pluck(out: PackedFloat32Array, start: int, freq: float, amp: float, dur: float) -> void:
	var period := int(RATE / freq)
	var line := PackedFloat32Array()
	line.resize(period)
	for i in range(period):
		line[i] = randf() * 2.0 - 1.0
	var n := int(dur * RATE)
	var idx := 0
	for i in range(n):
		var nxt := (idx + 1) % period
		var v := line[idx]
		line[idx] = (line[idx] + line[nxt]) * 0.4985
		idx = nxt
		var j := (start + i) % out.size()
		out[j] += v * amp * (1.0 - float(i) / n)


func _day() -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(int(16.0 * RATE))
	# A minor pentatonic, slow and lonely.
	var scale := [220.0, 261.6, 293.7, 329.6, 392.0, 440.0, 523.3, 587.3]
	var pattern := [0, -1, 4, -1, 3, 2, -1, 0, 5, -1, 4, 3, -1, 1, 2, -1,
		0, -1, 4, 6, 5, -1, 3, -1, 7, -1, 5, 4, -1, 3, 1, -1]
	var step := 0.5
	for i in range(pattern.size()):
		var k: int = pattern[i]
		if k < 0:
			continue
		_pluck(o, int(i * step * RATE), float(scale[k]), 0.5, 2.2)
		if i % 8 == 0:
			_pluck(o, int(i * step * RATE), float(scale[k]) * 0.5, 0.35, 3.0)
	return o


func _night_pad() -> PackedFloat32Array:
	var o := PackedFloat32Array()
	var dur := 8.0
	o.resize(int(dur * RATE))
	var lp := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var swell := 0.75 + 0.25 * sin(TAU * t / dur)
		var v := sin(TAU * 55.0 * t) + sin(TAU * 55.5 * t) + 0.5 * sin(TAU * 82.5 * t) + 0.35 * sin(TAU * 110.25 * t)
		v += 0.25 * sin(TAU * 77.75 * t) * (0.5 + 0.5 * sin(TAU * t / 4.0))
		lp += ((randf() * 2.0 - 1.0) - lp) * 0.01
		o[i] = (v * 0.5 + lp * 1.5) * swell
	return o


func _tension() -> PackedFloat32Array:
	var o := PackedFloat32Array()
	var dur := 8.0
	o.resize(int(dur * RATE))
	var fs := [233.1, 246.9, 349.2, 370.0]
	var lp := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var v := 0.0
		for f in fs:
			v += 2.0 * fmod(float(f) * t, 1.0) - 1.0
		lp += (v - lp) * 0.08
		var trem := 0.6 + 0.4 * sin(TAU * 8.0 * t)
		var pulse := sin(TAU * 49.0 * t) * exp(-fmod(t, 1.0) * 6.0)
		o[i] = lp * 0.3 * trem + pulse * 0.8
	return o


func _chase() -> PackedFloat32Array:
	var o := PackedFloat32Array()
	var beat := 60.0 / 140.0
	var dur := beat * 16.0
	o.resize(int(dur * RATE))
	var lp := 0.0
	for i in range(o.size()):
		var t := float(i) / RATE
		var bt := fmod(t, beat)
		var kick := sin(TAU * (90.0 - 120.0 * bt) * bt) * exp(-bt * 14.0)
		var off := fmod(t + beat * 0.5, beat)
		var stab := 0.0
		if off < 0.12:
			stab = (2.0 * fmod(466.2 * t, 1.0) - 1.0 + 2.0 * fmod(493.9 * t, 1.0) - 1.0) * exp(-off * 25.0)
		lp += (stab - lp) * 0.3
		var drone := sin(TAU * 58.3 * t) * 0.4
		o[i] = tanh((kick * 1.4 + lp * 0.6 + drone) * 1.3)
	return o
