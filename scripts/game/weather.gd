extends Node3D
## Stormy nights. Every few days an evening brings a thunderstorm: rain round whoever is looking (never
## inside a building: it drums on the roof instead), lightning that lights up the clouds and the ground,
## thunder a few seconds later, dark heavy clouds and wet, shiny ground with puddles.
## Like the fog, it comes from the campaign seed, the day and the hour alone, so every computer in a LAN
## game has the same storm (and the same strikes) with no messages sent. Never on day 1.
## The host's fire system reads `rain`: thickets spread less and burn out sooner in it.
## A headless run (the robot) keeps all the state but builds nothing that draws.

const SLOT := 0.2              # game hours: each slot of a storm may hold one lightning strike
const STRIKE_CHANCE := 0.6     # the chance of a strike in a slot, in a full storm
const BLOCK := 3               # one stormy evening in every three days, from day 2 on
const DROPS := [4000, 9000, 14000]           # raindrops round the camera on Low, High, Ultra
const BOX := Vector3(36.0, 18.0, 36.0)       # the block of rain that travels with the camera
const HOLES := 4               # the nearest buildings the rain keeps out of
const SOUND := 343.0           # metres a second: a strike 1 km away is heard about 3 s after the flash

var game: Game
var rain := 0.0           # how hard it's raining now, 0..1 (eases toward the schedule)
var wet := 0.0            # how wet the ground looks (it dries more slowly than the rain stops)
var forced := false       # --storm, or the robot: a storm now, whatever the schedule says
var indoors := false      # the camera is inside a building
var deep := false         # the camera is down in the Deep Line: no rain, no lightning, thunder far off
var rain_here := false    # rain is falling where the camera is (outdoors, in a storm)
var flash := 0.0          # the lightning flash right now, 0..1
var flash_peak := 0.0     # the brightest the last strike got (the robot checks it)
var flashes := 0          # strikes seen so far
var thunders := 0         # thunderclaps heard so far
var strike_log: Array = []    # the last few strikes: {at, heard} (game.now of the flash and of its thunder)

var _visual := false
var _rain_mi: MultiMeshInstance3D
var _rain_mat: ShaderMaterial
var _bolt: MeshInstance3D
var _light: DirectionalLight3D
var _rain_snd: AudioStreamPlayer
var _roof_snd: AudioStreamPlayer
var _rain_vol := 0.0
var _roof_vol := 0.0
var _strike_t := -1.0         # seconds since the strike going now began (-1: none)
var _pulses: Array = []       # [start, strength] of its flickers
var _power := 1.0
var _thunder_q: Array = []    # thunder on its way: {in (seconds), near, vol, pitch, log (its strike_log entry)}
var _last_d := -1
var _last_s := -1.0
var _done_d := -1           # the day, and the latest time in it, whose strikes have been shown
var _done_s := -1.0
var _told := false
var _t_place := 0.0
var _forced_strike := -1.0
var _flash_set := false


func setup(g: Game) -> void:
	game = g
	name = "Weather"
	_visual = DisplayServer.get_name() != "headless"
	_rain_snd = Sfx.loop_2d("rain", -80.0)
	_roof_snd = Sfx.loop_2d("rain_roof", -80.0)
	if _visual:
		_build_rain()
		_bolt = MeshInstance3D.new()
		_bolt.name = "Bolt"
		_bolt.material_override = _bolt_material()
		_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bolt.visible = false
		add_child(_bolt)
		# the flash: a light from where it struck (no shadows, and only switched on while it flashes)
		_light = DirectionalLight3D.new()
		_light.name = "Lightning"
		_light.light_color = Color(0.78, 0.84, 1.0)
		_light.shadow_enabled = false
		_light.light_specular = 0.3   # a wet sheen, not a glare
		_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY   # the sky shader's sun and moon stay LIGHT0
		_light.visible = false
		add_child(_light)
	if Settings.has_arg("storm"):   # --storm: a storm right now (screenshots and testing)
		force(true)
		_forced_strike = float(Settings.arg("strike-at", "2.5"))   # --strike-at=SECS: when its first strike comes


func _exit_tree() -> void:
	for p in [_rain_snd, _roof_snd]:
		if p and is_instance_valid(p):
			(p as Node).queue_free()


## Start (or stop) a storm now, whatever the schedule says. Only on this computer: it's for testing.
func force(on: bool) -> void:
	forced = on
	_forced_strike = 2.5 if on else -1.0   # show it off straight away


## The rain's node (null in a headless run).
func rain_node() -> Node3D:
	return _rain_mi


# ------------------------------------------------------------ the schedule (the same on every computer)
## Hours since 6 AM of the game's day (the day counter turns over at dawn, so past midnight is 24+).
static func since_dawn(h: float) -> float:
	return h if h >= 6.0 else h + 24.0


## The storm on day `d` as [start, end] in hours since dawn, or [] if that day stays dry.
## One day in every three from day 2 on: never day 1, and never two nights running.
static var _windows := {}   # [seed, day] -> window (asked every frame)


static func window(seed_value: int, d: int) -> Array:
	var key := Vector2i(seed_value, d)
	if not _windows.has(key):
		_windows[key] = _window(seed_value, d)
	return _windows[key]


static func _window(seed_value: int, d: int) -> Array:
	if d < 2:
		return []
	var block := floori(float(d - 2) / BLOCK)
	if d != 2 + block * BLOCK + _pick(seed_value, block):
		return []
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, d, 4111])
	var start := r.randf_range(17.5, 22.0)   # some time between 5:30 and 10 in the evening
	return [start, minf(start + r.randf_range(3.5, 6.0), 28.0)]


## Which day of its block of three gets the storm.
static func _pick(seed_value: int, block: int) -> int:
	var p: int = hash([seed_value, block, 7]) % BLOCK
	if p == 0 and block > 0 and hash([seed_value, block - 1, 7]) % BLOCK == BLOCK - 1:
		p = 1   # the last block's storm was on its last day: not the very next night as well
	return p


## How stormy (0..1) it is on day `d` at `h` o'clock: rises over half an hour, comes in heavier and
## lighter spells, and dies away again.
static func storm_at(seed_value: int, d: int, h: float) -> float:
	var w := window(seed_value, d)
	if w.is_empty():
		return 0.0
	var s := since_dawn(h)
	var a: float = w[0]
	var b: float = w[1]
	if s <= a or s >= b:
		return 0.0
	var ramp := smoothstep(a, a + 0.6, s) * (1.0 - smoothstep(b - 0.8, b, s))
	return ramp * (0.8 + 0.2 * sin(s * 2.1 + float(seed_value % 97)))


## The lightning strike in slot `k` of day `d` (since-dawn hours k*SLOT to (k+1)*SLOT), or {} if none:
## when, how long until its thunder, which way, and whether you see the bolt. `floor_level` is the least
## storm there is (1 while one is forced).
static func strike_at(seed_value: int, d: int, k: int, floor_level: float) -> Dictionary:
	var mid := (k + 0.5) * SLOT
	var lvl := maxf(storm_at(seed_value, d, fmod(mid, 24.0)), floor_level)
	if lvl < 0.25:
		return {}
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, d, k, 913])
	if r.randf() > STRIKE_CHANCE * lvl:
		return {}
	var dist := r.randf_range(150.0, 1800.0)   # metres away: the thunder takes as long as sound does
	return {"at": (k + r.randf_range(0.05, 0.95)) * SLOT, "dist": dist, "delay": dist / SOUND,
		"yaw": r.randf() * TAU, "bolt": dist < 700.0 and r.randf() < 0.8, "seed": r.randi()}


# ------------------------------------------------------------ every 0.1 s, from Game._update_env
func update_env(force_now: bool) -> void:
	var target := maxf(storm_at(game.campaign_seed, game.day, game.hour), 1.0 if forced else 0.0)
	rain = target if force_now else move_toward(rain, target, 0.04)
	if force_now:
		wet = rain
	elif rain > wet:
		wet = move_toward(wet, rain, 0.02)       # soaked in about five seconds
	else:
		wet = move_toward(wet, rain, 0.0015)     # dries out over a minute or so
	game.world.storm = rain
	game.world.wet = wet
	if rain > 0.02 and not _told and game.started:
		_told = true
		var evening: bool = game.hour >= 16.0 or game.hour < Game.DAWN
		game.hud.message("A storm is coming. Thunder and rain%s! Fires burn out sooner in the rain." % (" tonight" if evening else ""),
			Color(0.72, 0.82, 1.0), 8.0)
	elif rain <= 0.0:
		_told = false


## Does rain fall at `p`? (Not inside a building: the rain's shader keeps out of the same boxes.)
func rain_falls_at(p: Vector3) -> bool:
	return rain > 0.03 and game.world.building_at(p) == null


## How loud the rain on the roof is now, 0..1.
func roof_level() -> float:
	return _roof_vol


# ------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if game == null:
		return
	# lightning on the schedule: strikes in the slots the clock went past since the last frame
	var d: int = game.day
	var s := since_dawn(game.hour)
	if d != _done_d or s < _done_s - 0.3:   # a new day, or the clock set right back (a reload, a test)
		_done_d = d
		_done_s = -1.0
	if d == _last_d and s >= _last_s and s - _last_s < 0.3:
		var fl := 1.0 if forced else 0.0
		for k in range(floori(_last_s / SLOT), floori(s / SLOT) + 1):
			var st := strike_at(game.campaign_seed, d, k, fl)
			# (after the latest strike time already seen today: a client whose clock was set back a little
			# doesn't see the same strike twice)
			if not st.is_empty() and float(st["at"]) > maxf(_last_s, _done_s) and float(st["at"]) <= s:
				_strike(st)
		_done_s = maxf(_done_s, s)
	_last_d = d
	_last_s = s
	if _forced_strike > 0.0:
		_forced_strike -= delta
		if _forced_strike <= 0.0 and forced:
			var yaw := randf() * TAU
			var c := _camera()
			if c:   # in front of you, so you see it
				var fwd := -c.global_basis.z
				yaw = atan2(fwd.z, fwd.x) + randf_range(-0.5, 0.5)
			var fd := randf_range(250.0, 600.0)
			_strike({"dist": fd, "delay": fd / SOUND, "yaw": yaw, "bolt": true, "seed": randi()})
	_animate_flash(delta)
	for i in range(_thunder_q.size() - 1, -1, -1):
		var th: Dictionary = _thunder_q[i]
		th["in"] = float(th["in"]) - delta
		if float(th["in"]) <= 0.0:
			_thunder_q.remove_at(i)
			Sfx.play("thunder_near" if th["near"] else "thunder", float(th["vol"]) - (16.0 if deep else (4.0 if indoors else 0.0)), float(th["pitch"]) * (0.7 if deep else 1.0))
			thunders += 1
			(th["log"] as Dictionary)["heard"] = game.now
	# where the camera is: indoors, and the buildings the rain keeps out of
	var cam := _camera()
	_t_place -= delta
	if cam and _t_place <= 0.0:
		_t_place = 0.15
		deep = World.is_deep(cam.global_position)
		indoors = deep or game.world.building_at(cam.global_position) != null
		if _visual and rain > 0.0:
			_place_holes(cam.global_position)
	rain_here = rain > 0.03 and not indoors
	# rain all round outdoors; indoors you hear it drumming on the roof and muffled through the walls
	_rain_vol = move_toward(_rain_vol, 0.0 if deep else rain * (0.22 if indoors else 1.0), delta * 1.5)
	_roof_vol = move_toward(_roof_vol, rain if indoors and not deep else 0.0, delta * 1.5)
	_rain_snd.volume_db = linear_to_db(maxf(_rain_vol * 0.3, 0.0001))
	_roof_snd.volume_db = linear_to_db(maxf(_roof_vol * 0.42, 0.0001))
	if _visual:
		_rain_mi.visible = rain > 0.01 and not deep
		if _rain_mi.visible:
			_rain_mat.set_shader_parameter("density", rain)
			var lum := lerpf(0.16, 0.3, float(game.daylight)) + flash * 0.6
			_rain_mat.set_shader_parameter("tint", Color(0.62, 0.68, 0.8) * lum)


func _camera() -> Camera3D:
	if game.local_player and is_instance_valid(game.local_player) and game.local_player.camera:
		return game.local_player.camera
	return get_viewport().get_camera_3d() if get_viewport() else null


# ------------------------------------------------------------ lightning
func _strike(st: Dictionary) -> void:
	flashes += 1
	flash_peak = 0.0
	var delay: float = st["delay"]
	var entry := {"at": game.now, "heard": -1.0}
	strike_log.append(entry)
	if strike_log.size() > 12:
		strike_log.pop_front()
	var dist: float = st.get("dist", delay * SOUND)
	var near := dist < 450.0   # a sharp crack, not a rumble
	var far := clampf((dist - 150.0) / 1500.0, 0.0, 1.0)
	_power = lerpf(1.0, 0.5, far)
	var r := RandomNumberGenerator.new()
	r.seed = int(st["seed"])
	# two or three flickers, like the real thing
	_pulses = [[0.0, 1.0], [r.randf_range(0.08, 0.14), r.randf_range(0.4, 0.7)]]
	if r.randf() < 0.6:
		_pulses.append([r.randf_range(0.22, 0.34), r.randf_range(0.6, 0.95)])
	_strike_t = 0.0
	var dir := Vector3(cos(float(st["yaw"])), 0.0, sin(float(st["yaw"])))
	var sky: ShaderMaterial = game.world.sky_mat
	if sky:
		sky.set_shader_parameter("flash_dir", (dir * 0.9 + Vector3.UP * 0.45).normalized())
	if _light:
		var fall := (-dir * 0.6 + Vector3.DOWN * 0.8).normalized()   # from up over there, toward us
		_light.basis = Basis.looking_at(fall, Vector3.UP)
	var cam := _camera()
	if _bolt:
		_bolt.mesh = null   # a far strike only lights the clouds up
		if cam and bool(st["bolt"]):
			_make_bolt(cam.global_position, dir, r, dist)
	_thunder_q.append({"in": delay, "near": near, "log": entry, "vol": lerpf(-6.0, -18.0, far),
		"pitch": r.randf_range(0.8, 1.1)})


func _animate_flash(delta: float) -> void:
	if _strike_t >= 0.0:
		_strike_t += delta
		var f := 0.0
		for p in _pulses:
			var dt := _strike_t - float(p[0])
			if dt >= 0.0:
				f = maxf(f, float(p[1]) * exp(-dt * 13.0))
		flash = f * _power
		flash_peak = maxf(flash_peak, flash)
		if _strike_t > 1.0:
			_strike_t = -1.0
			flash = 0.0
	if flash <= 0.0 and not _flash_set:
		return
	_flash_set = flash > 0.0
	var sky: ShaderMaterial = game.world.sky_mat
	if sky:
		sky.set_shader_parameter("flash", flash)
	if _light:
		_light.visible = flash > 0.004
		_light.light_energy = 0.0 if deep else flash * (0.3 if indoors else 1.5)
	if _bolt:
		_bolt.visible = flash > 0.05 and _strike_t >= 0.0 and _strike_t < 0.45 and _bolt.mesh != null
		if _bolt.visible:
			(_bolt.material_override as ShaderMaterial).set_shader_parameter("glow", flash)


## A jagged bolt from the clouds to the ground that way, as far as it struck (but no further than 260 m:
## past that the ridges and the rain hide it), with a branch or two.
func _make_bolt(cam_pos: Vector3, dir: Vector3, r: RandomNumberGenerator, dist: float) -> void:
	var base := cam_pos + dir * clampf(dist, 130.0, 260.0)
	var t: Terrain = game.world.terrain
	base.y = t.sample(base.x, base.z) if t.in_bounds(base.x, base.z, 0.0) else cam_pos.y - 5.0
	var top := base + Vector3(r.randf_range(-30.0, 30.0), 260.0, r.randf_range(-30.0, 30.0))   # up into the clouds
	var pts: Array = [top]
	var n := 28
	var off := Vector3.ZERO
	for i in range(1, n + 1):
		var k := float(i) / n
		if i < n:
			off = off * 0.5 + Vector3(r.randf_range(-9.0, 9.0), r.randf_range(-2.0, 2.0), r.randf_range(-9.0, 9.0))
		else:
			off = Vector3.ZERO
		pts.append(top.lerp(base, k) + off)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbon(st, pts, 1.5, cam_pos)
	for b in range(r.randi_range(1, 3)):
		var i0 := r.randi_range(8, 20)
		var side := Vector3(r.randf_range(-1.0, 1.0), 0.0, r.randf_range(-1.0, 1.0)).normalized()
		var bp: Array = [pts[i0]]
		for j in range(r.randi_range(3, 6)):
			bp.append((bp[-1] as Vector3) + side * r.randf_range(4.0, 9.0) + Vector3(r.randf_range(-3.0, 3.0), -r.randf_range(6.0, 11.0), r.randf_range(-3.0, 3.0)))
		_ribbon(st, bp, 0.8, cam_pos)
	_bolt.mesh = st.commit()


## A strip of quads along `pts`, `half_w` either side, turned to face the camera.
func _ribbon(st: SurfaceTool, pts: Array, half_w: float, cam_pos: Vector3) -> void:
	for i in range(pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var side := (b - a).cross(cam_pos - a).normalized() * half_w
		for v: Array in [[a - side, 0.0], [a + side, 1.0], [b + side, 1.0], [a - side, 0.0], [b + side, 1.0], [b - side, 0.0]]:
			st.set_uv(Vector2(float(v[1]), 0.0))
			st.add_vertex(v[0])


func _bolt_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float glow = 1.0;
void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = vec3(0.78, 0.85, 1.0) * (0.6 + across * across * 5.0);   // white-hot core: it blooms
	ALPHA = clamp(glow * 1.3, 0.0, 1.0) * smoothstep(0.0, 0.6, across);
}
"""
	m.shader = sh
	return m


# ------------------------------------------------------------ the rain itself
## Raindrops in a block that travels with the camera. Each drop is a thin streak whose place is worked
## out on the graphics card from where it started and the time, wrapped round the block, so nothing is
## simulated and it costs next to nothing. Drops inside the nearest buildings are left out.
func _build_rain() -> void:
	var count: int = DROPS[clampi(Settings.quality, 0, 2)]
	var quad := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = count
	var buf := PackedFloat32Array()
	buf.resize(count * 12)
	var r := RandomNumberGenerator.new()
	r.seed = 2718
	for i in range(count):
		var o := i * 12
		buf[o] = 1.0
		buf[o + 3] = r.randf() * BOX.x
		buf[o + 5] = 1.0
		buf[o + 7] = r.randf() * BOX.y
		buf[o + 10] = 1.0
		buf[o + 11] = r.randf() * BOX.z
	mm.buffer = buf
	_rain_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform vec3 box = vec3(36.0, 18.0, 36.0);
uniform float fall = 12.0;
uniform vec2 wind = vec2(1.6, 0.7);
uniform float density = 1.0;
uniform vec3 tint = vec3(0.1, 0.11, 0.13);   // its own faint glow, so it shows in the dark
uniform float alpha = 0.55;
uniform float streak = 0.5;
uniform mat4 hole0;
uniform mat4 hole1;
uniform mat4 hole2;
uniform mat4 hole3;
uniform vec3 hh0 = vec3(0.0);
uniform vec3 hh1 = vec3(0.0);
uniform vec3 hh2 = vec3(0.0);
uniform vec3 hh3 = vec3(0.0);
varying float v_a;

float outside(mat4 m, vec3 hh, vec3 p) {
	vec3 q = (m * vec4(p, 1.0)).xyz;
	return (abs(q.x) < hh.x && abs(q.y) < hh.y && abs(q.z) < hh.z) ? 0.0 : 1.0;
}

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 seed = MODEL_MATRIX[3].xyz;   // where this drop started in the block
	float rnd = fract(sin(dot(seed, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	// a steady drift times the clock, and the gusts as a sway on top (a speed that changed with the clock,
	// times the clock, would race off faster and faster into flickering static after a few minutes)
	vec3 vel = vec3(wind.x, -fall * (0.85 + 0.3 * rnd), wind.y);
	vec3 gust = vec3(wind.x, 0.0, wind.y) * 0.8 * sin(TIME * 0.6 + seed.x * 0.04);
	vec3 lo = cam - vec3(box.x * 0.5, box.y * 0.35, box.z * 0.5);
	vec3 p = lo + mod(seed + vel * TIME + gust - lo, box);
	float show = step(rnd, density);
	show *= outside(hole0, hh0, p) * outside(hole1, hh1, p) * outside(hole2, hh2, p) * outside(hole3, hh3, p);
	vec3 dir = normalize(vel);
	vec3 to_cam = cam - p;
	float dist = max(length(to_cam), 0.001);
	vec3 side = normalize(cross(dir, to_cam / dist));
	float w = max(0.005, dist * 0.0011);   // about a pixel wide however far
	vec3 wp = p + side * (UV.x * 2.0 - 1.0) * w - dir * streak * (0.7 + 0.6 * rnd) * UV.y;
	if (show < 0.5) {
		wp = p;   // folded away to nothing
	}
	float hd = length(to_cam.xz);
	v_a = (1.0 - smoothstep(box.x * 0.3, box.x * 0.48, hd)) * smoothstep(0.5, 2.2, dist) * clamp(0.012 / w, 0.25, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	// lit, so drops glisten round the lamps, in a flashlight's beam and in the lightning
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = vec3(0.62, 0.67, 0.76);
	EMISSION = tint;
	BACKLIGHT = vec3(0.7);
	ROUGHNESS = 0.3;
	ALPHA = alpha * v_a * across * (1.0 - UV.y * 0.75);
}
"""
	_rain_mat.shader = sh
	_rain_mat.set_shader_parameter("box", BOX)
	_rain_mi = MultiMeshInstance3D.new()
	_rain_mi.name = "Rain"
	_rain_mi.multimesh = mm
	_rain_mi.material_override = _rain_mat
	_rain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# the drops are moved on the graphics card, so the box they can be in is the whole valley
	_rain_mi.custom_aabb = AABB(Vector3(-450.0, -150.0, -450.0), Vector3(900.0, 600.0, 900.0))
	_rain_mi.visible = false
	add_child(_rain_mi)
	for i in range(HOLES):
		_rain_mat.set_shader_parameter("hole%d" % i, Transform3D.IDENTITY)
		_rain_mat.set_shader_parameter("hh%d" % i, Vector3.ZERO)


## The rain keeps out of the nearest buildings (and their porches): the one you're in, and the ones
## you can look into through a door or a window.
func _place_holes(cam_pos: Vector3) -> void:
	var near: Array = []
	for b in game.world.buildings:
		var dd := (b as Node3D).global_position.distance_squared_to(cam_pos)
		if dd < 50.0 * 50.0:
			near.append([dd, b])
	near.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for i in range(HOLES):
		if i < near.size():
			var b: Building = near[i][1]
			var top := b.h + Building.ROOF_H + 0.4
			var cz := 0.0
			var hz := b.d * 0.5 + 0.2
			if b.opts.get("porch", false):
				cz = 1.15
				hz += 1.15
			var c := Vector3(0.0, (top - 0.5) * 0.5, cz)
			_rain_mat.set_shader_parameter("hole%d" % i, (b.global_transform * Transform3D(Basis(), c)).affine_inverse())
			_rain_mat.set_shader_parameter("hh%d" % i, Vector3(b.w * 0.5 + 0.2, (top + 0.5) * 0.5, hz))
		else:
			_rain_mat.set_shader_parameter("hh%d" % i, Vector3.ZERO)
