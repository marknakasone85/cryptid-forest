extends RefCounted
## Three monsters that kill you in a way of their own (the user's ideas). death_scene.gd runs the scene and asks
## this what to do; monster_motion.gd moves the monster (OWN, _kill_witch, _kill_dwarf, _kill_grey).
## - The Hollow Witch throws a green potion on you. You start to dissolve; she drives both hands through you and
##   pulls you apart.
## - The dwarf bites your legs off, then drives what's left of you into the ground with his axe.
## - The Grey lifts you without touching you, puts one finger through you, and you come apart round it.
## With a friend still up, or with Blood off, nobody comes apart: burnt and shaken, knocked flat, or dropped.

const MOTION := preload("res://scripts/game/monster_motion.gd")
const HITS := {"witch_crone": [0.95, 2.12, 3.0, 3.7], "dwarf": [0.85, 1.4, 2.15, 2.8, 3.45], "grey": [2.2, 2.95, 4.0]}

const NOISE := """
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
"""

## The potion spreading over you from where it hit: a wet, bubbling green coat over your own clothes and skin.
const GOO := """
shader_type spatial;
render_mode blend_mix, cull_back;
uniform mat4 to_doll;
uniform float k = 0.0;
varying vec3 dp;
""" + NOISE + """
void vertex() {
	dp = (to_doll * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * (0.004 + 0.014 * n3(dp * 15.0 + vec3(0.0, TIME * 1.4, 0.0)) * k);
}
void fragment() {
	float a = n3(dp * 9.0 + vec3(0.0, TIME * 0.7, 0.0));
	float d = length((dp - vec3(0.0, 0.05, -0.13)) * vec3(1.0, dp.y < 0.0 ? 0.6 : 0.95, 1.0));   // it runs down faster than up
	float cover = smoothstep(0.0, 0.1, k * 1.75 - d - a * 0.32);
	float bub = smoothstep(0.62, 0.8, n3(dp * 34.0 + vec3(0.0, -TIME * 2.2, 0.0)));
	ALBEDO = mix(vec3(0.022, 0.075, 0.008), vec3(0.09, 0.22, 0.025), a) + bub * vec3(0.05, 0.12, 0.02);
	EMISSION = vec3(0.12, 0.5, 0.03) * (0.03 + 0.22 * bub + 0.8 * smoothstep(0.5, 0.0, abs(cover - 0.45)) * step(0.02, cover));
	ROUGHNESS = 0.22;
	SPECULAR = 0.5;
	ALPHA = cover * 0.93;
}
"""

## What the potion makes of you: slime and raw meat with holes eaten in it, and (side) only one half of you.
const MELT := """
shader_type spatial;
render_mode cull_disabled;
uniform mat4 to_doll;
uniform float eat = 0.0;
uniform float side = 0.0;
varying vec3 dp;
""" + NOISE + """
void vertex() {
	dp = (to_doll * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * (n3(dp * 13.0 + vec3(0.0, TIME, 0.0)) - 0.4) * 0.03;
}
void fragment() {
	float a = n3(dp * 11.0 + vec3(0.0, TIME * 0.5, 0.0));
	float b = n3(dp * 33.0);
	float e = a * 0.62 + b * 0.38;
	float raw = 0.0;
	if (side != 0.0) {
		float cut = side * (dp.x + (n3(vec3(dp.y * 16.0, dp.z * 16.0, 1.0)) - 0.5) * 0.11);
		if (cut < 0.0) { discard; }
		raw = smoothstep(0.045, 0.0, cut);
	}
	if (e < eat) { discard; }
	float rim = smoothstep(eat + 0.09, eat, e) * step(0.01, eat);
	vec3 slime = mix(vec3(0.02, 0.07, 0.008), vec3(0.08, 0.19, 0.022), a);
	vec3 meat = mix(vec3(0.05, 0.003, 0.003), vec3(0.15, 0.014, 0.01), b);
	vec3 c = mix(meat, slime, smoothstep(0.38, 0.6, n3(dp * 6.0 + 4.0)));
	c = mix(c, vec3(0.17, 0.006, 0.005), raw);
	if (!FRONT_FACING) { c = vec3(0.07, 0.004, 0.003); NORMAL = -NORMAL; }
	ALBEDO = c;
	EMISSION = vec3(0.14, 0.6, 0.04) * rim * 0.75;
	ROUGHNESS = 0.24;
	SPECULAR = 0.45;
}
"""

## Cold light breaking out of you along cracks that run from the wound.
const CRACKS := """
shader_type spatial;
render_mode blend_add, unshaded, cull_back;
uniform mat4 to_doll;
uniform float k = 0.0;
varying vec3 dp;
""" + NOISE + """
void vertex() { dp = (to_doll * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; VERTEX += NORMAL * 0.004; }
void fragment() {
	float d = length(dp - vec3(0.0, 0.0, -0.12));
	float w = abs(n3(dp * 9.0) - 0.5) + abs(n3(dp * 21.0 + 7.0) - 0.5) * 0.45;
	float line = smoothstep(0.075 * k + 0.012, 0.0, w);
	float reach = smoothstep(0.0, 0.25, k * 1.5 - d);
	ALBEDO = mix(vec3(0.55, 0.5, 1.0), vec3(1.0), line) * line * reach * (1.6 + 1.2 * sin(TIME * 47.0 + d * 30.0) * k);
}
"""

## The air it holds you in: a faint skin of light, seen at its edges.
const BUBBLE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float k = 0.0;
varying vec3 q;
""" + NOISE + """
void vertex() { q = VERTEX; VERTEX *= vec3(0.8, 1.05, 0.8) * (0.9 + 0.25 * n3(q * 2.4 + vec3(0.0, TIME * 0.8, 0.0))); }
void fragment() {
	float rim = pow(max(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0), 1.6);
	rim *= smoothstep(0.0, 0.3, abs(dot(normalize(NORMAL), normalize(VIEW))));   // fading out at the very edge
	float w = n3(q * 5.0 + vec3(0.0, TIME * 1.6, TIME * 0.7));
	ALBEDO = vec3(0.3, 0.36, 0.8) * rim * smoothstep(0.35, 0.85, w) * k * 0.2;   // (shreds of it, never a ball)
}
"""

var s                      # the death scene
var kind := ""
var whole := true          # nothing comes off (a friend is still up, or Blood is off)
var hits: Array = []
var drop_at := 3.2
var long := 4.3
var no_floor := false      # arms may go through the ground

var _goo: ShaderMaterial
var _halves: Array = []    # {node, mat, palm, off, side, vel, down}
var _strands: Array = []
var _flask: Node3D
var _from := Vector3.ZERO
var _glow: OmniLight3D
var _finger: Node3D
var _bubble: MeshInstance3D
var _hum                   # the Grey's sound
var _dust: CPUParticles3D
var _mouth: Array = []     # {bit, until}: a leg in his teeth
var _y := 1.35             # the dwarf's victim: how high the chest is over the ground


static func has(kind_: String) -> bool:
	return HITS.has(kind_)


func setup(scene, kind_: String) -> void:
	s = scene
	kind = kind_
	whole = not s.full or not s._blood
	hits = HITS[kind]
	long = float(MOTION.OWN[kind][0])
	drop_at = float(MOTION.OWN[kind][1])
	s.beast.motion.gentle = whole


func start() -> void:
	match kind:
		"witch_crone": _make_flask()
		"grey": _make_grey_things()


## A material laid over the whole body, clothes and all.
func _cover(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(code)
	for g in s._doll.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).material_overlay = m
	return m


static var _shaders := {}


static func _shader(code: String) -> Shader:
	var key := hash(code)
	if not _shaders.has(key):
		var sh := Shader.new()
		sh.code = code
		_shaders[key] = sh
	return _shaders[key]


# ------------------------------------------------------------ what the scene asks
## Where the chest is and how it's turned, or [] to leave it to the usual grip.
func grip() -> Array:
	var hold: Transform3D = s.beast.finisher_hold()
	var q: Quaternion = (hold.basis * Basis(Vector3.UP, PI)).orthonormalized().get_rotation_quaternion()
	var o := hold.origin
	var t: float = s.t
	match kind:
		"witch_crone":
			# on a slope she may stand lower or higher than you: by the time her hands go in, you're level with them
			o.y = lerpf(s._floor + 1.35, o.y, smoothstep(1.1, 2.0, t)) - 0.1 * smoothstep(1.3, 2.0, t) + 0.1 * smoothstep(2.0, 2.4, t)   # (your knees are going)
			var sway := Vector3(sin(t * 9.0), 0.0, cos(t * 7.0)) * 0.03 * smoothstep(1.0, 1.5, t) * (1.0 - smoothstep(2.0, 2.2, t))
			o += sway
			q = q * Quaternion(Vector3.RIGHT, 0.12 * smoothstep(1.1, 1.8, t))
		"dwarf":
			o.y = s._floor + _y
			if whole and not s.full:   # knocked flat
				var k := smoothstep(1.4, 1.75, t)
				o.y = s._floor + lerpf(1.35, 0.17, k * k)
				var y: Vector3 = -s._toward
				var flat := Basis(y.cross(Vector3.DOWN).normalized(), y, Vector3.DOWN).orthonormalized().get_rotation_quaternion()
				q = q.slerp(flat, k)
			else:
				var lean := 0.28 * smoothstep(0.85, 1.0, t) * (1.0 - smoothstep(1.4, 1.6, t))   # on one leg
				if whole:
					lean = 0.0
				q = q * Quaternion(Vector3.BACK, lean + 0.09 * sin(t * 8.0) * smoothstep(1.5, 1.8, t) * (1.0 - smoothstep(2.7, 2.9, t)))
		"grey":
			var tremble := smoothstep(0.7, 2.9, t) * (1.0 - smoothstep(2.95, 3.0, t))
			o += Vector3(sin(t * 61.0), sin(t * 53.0 + 1.0), sin(t * 57.0 + 2.0)) * 0.018 * tremble
	return [o, q]


## How far round you the camera stands (degrees: 0 right behind you, 180 behind the monster), or -1 for the usual.
## The witch: from the side while she throws it, then round behind you, to see her face between the two halves.
func angle(t: float) -> float:
	match kind:
		"witch_crone": return lerpf(74.0, 24.0, smoothstep(1.35, 2.5, t))
		"grey": return lerpf(66.0, 48.0, smoothstep(1.6, 2.8, t))
	return -1.0


## How far back the camera stands (times the usual), and how closely it follows you rather than the two of you.
func wide() -> float:
	return 1.25 if kind == "grey" else 1.0


func follow() -> float:
	return 0.7 if kind == "grey" else 0.45


## True: the body stays where grip() has it after the monster lets go (it's in the ground).
func keeps() -> bool:
	return kind == "dwarf" and s.full and s.hits_done >= 3   # (before the axe you just fall)


## Which way an arm, a leg or the head wants to point (`rest`: its own way, in the world), or Vector3.INF.
func limb(i: int, rest: Vector3) -> Vector3:
	var t: float = s.t
	var right: Vector3 = s._doll.global_basis.x.normalized() * (1.0 if i > 1 else -1.0)
	match kind:
		"grey":
			var k := smoothstep(0.55, 1.2, t) * (1.0 - smoothstep(3.95, 4.05, t))
			if k > 0.05 and i < 4:   # dragged out wide, shaking
				var wild := Vector3(sin(t * 43.0 + i), sin(t * 39.0 + i * 2.0), sin(t * 47.0 + i * 3.0)) * 0.07
				return (rest * (0.12 if i % 2 == 0 else 1.0) + right * (1.0 if i % 2 == 0 else 0.5) + wild) * k + rest * (1.0 - k)
			if k > 0.05:
				return rest + s._toward * -0.7
		"dwarf":
			if s.full and i == 2 and t > 2.8:   # the last of you: one hand sticking up out of the ground
				return Vector3.UP + Vector3(sin(t * 17.0), 0.0, cos(t * 13.0)) * 0.35 * (1.0 - smoothstep(4.2, 4.9, t))
			if i % 2 == 0 and i < 4 and t > 1.95 and t < 3.4:   # your arms up over your head
				return Vector3.UP * 0.9 + right * 0.4 + s._toward * 0.5
	return Vector3.INF


func hit(i: int) -> void:
	match kind:
		"witch_crone": _witch_hit(i)
		"dwarf": _dwarf_hit(i)
		"grey": _grey_hit(i)


func tick(delta: float) -> void:
	match kind:
		"witch_crone": _witch_tick(delta)
		"dwarf": _dwarf_tick(delta)
		"grey": _grey_tick(delta)


## The monster let go (at the end, or because it was shot).
func let_go() -> void:
	if _glow:
		_glow.visible = kind == "witch_crone" and _goo != null   # (the flask broke on you)
	if is_instance_valid(_hum):
		_hum.stop()
		_hum.queue_free()
	if _flask:
		_flask.visible = false
	if _bubble:
		_bubble.visible = false
	if _finger:
		_finger.visible = false
	if _dust:
		_dust.emitting = false
	for b: Dictionary in s._bits:
		b["float"] = false
	for h: Dictionary in _halves:
		h["down"] = true


# ------------------------------------------------------------ the Hollow Witch
const GREEN := Color(0.3, 1.0, 0.12)


func _make_flask() -> void:
	_flask = Node3D.new()
	s.add_child(_flask)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.16, 0.6, 0.1, 0.85)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.emission_enabled = true
	glass.emission = GREEN
	glass.emission_energy_multiplier = 0.9
	Mats.ball(_flask, 0.062, Vector3.ZERO, glass, Vector3(1, 0.95, 1), 14)
	Mats.cyl(_flask, 0.017, 0.022, 0.07, Vector3(0, 0.085, 0), glass)
	Mats.ball(_flask, 0.019, Vector3(0, 0.125, 0), Mats.solid(Color(0.16, 0.1, 0.05), 0.9), Vector3.ONE, 8)
	_glow = OmniLight3D.new()
	_glow.light_color = GREEN
	_glow.light_energy = 0.9
	_glow.omni_range = 2.6
	s.add_child(_glow)


func _witch_tick(delta: float) -> void:
	var t: float = s.t
	var chest: Vector3 = s._doll.global_position
	if _flask and _flask.visible and s._beast_ok():
		var hand: Vector3 = s.beast.motion.palm(1)
		if t < 0.62:
			_flask.global_position = hand + Vector3.UP * 0.05
			_from = _flask.global_position
		else:
			var k := clampf((t - 0.62) / (0.95 - 0.62), 0.0, 1.0)
			_flask.global_position = _from.lerp(chest + s._toward * 0.14, k) + Vector3.UP * 0.22 * sin(PI * k)
			_flask.rotate(Vector3(0.7, 0.2, 0.6).normalized(), delta * 17.0)
		_glow.global_position = _flask.global_position
	elif _glow:
		_glow.global_position = chest + s._toward * 0.4 + Vector3.UP * 0.1
		_glow.light_energy = (0.75 + 0.25 * sin(t * 21.0)) * (1.0 - smoothstep(4.3, 5.3, t)) * (1.0 if s.full else 1.0 - smoothstep(2.4, 3.6, t))
	if s._lamp:   # (what she does to you glows by itself: less light on it)
		s._lamp.light_energy = lerpf(s._lamp.light_energy, 2.2, 1.0 - exp(-3.0 * delta))
	if _goo:
		_goo.set_shader_parameter("to_doll", s._doll.global_transform.affine_inverse())
		var on := smoothstep(0.93, 2.0, t)
		_goo.set_shader_parameter("k", on if s.full else on * 0.75 * (1.0 - smoothstep(2.6, 3.9, t)))
		_goo.set_shader_parameter("eat", 0.14 + 0.12 * smoothstep(2.1, 3.0, t))
	for h: Dictionary in _halves:
		var n: Node3D = h["node"]
		if h["down"]:
			h["vel"] = (h["vel"] as Vector3) + Vector3.DOWN * 12.0 * delta
			var to: Vector3 = n.global_position + (h["vel"] as Vector3) * delta
			var low: float = s._ground(to + Vector3.UP * 1.1, s._floor) + 0.13
			if to.y < low:
				if (h["vel"] as Vector3).y < -1.5:
					Sfx.play_at("cf2_splash", to, -8.0, 1.5, 25.0)
					Mats.decal(s.game, Vector3(to.x, low - 0.13, to.z), Vector3.UP, 1.5, Color(0.07, 0.2, 0.02, 0.9), 60.0, true)
				to.y = low
				h["vel"] = Vector3.ZERO
			n.global_position = to
			var y: Vector3 = (s._toward * -0.4 + s._toward.cross(Vector3.UP) * float(h["out"])).normalized()
			var flat := Basis(y.cross(Vector3.DOWN).normalized(), y, Vector3.DOWN).orthonormalized().get_rotation_quaternion()
			n.quaternion = n.quaternion.slerp(flat, 1.0 - exp(-7.0 * delta))
		elif s._beast_ok():
			var open := smoothstep(3.0, 3.5, t)
			n.global_position = s.beast.motion.palm(h["palm"]) + (h["off"] as Vector3) + (h["away"] as Vector3) * 0.26 * open
			n.quaternion = (h["q"] as Quaternion) * Quaternion(Vector3.BACK, float(h["side"]) * -0.22 * open) * Quaternion(Vector3.RIGHT, 0.06 * sin(t * 11.0 + float(h["side"])))
		var m: ShaderMaterial = h["mat"]
		m.set_shader_parameter("to_doll", n.global_transform.affine_inverse())
		m.set_shader_parameter("eat", 0.24 + 0.14 * smoothstep(3.0, 4.2, t) + 0.5 * smoothstep(4.3, 5.5, t))
	_stretch_strands()


func _witch_hit(i: int) -> void:
	var chest: Vector3 = s._doll.global_position
	match i:
		0:   # it breaks on you
			_flask.visible = false
			Sfx.play_at("glass_break", chest, 4.0, 1.0, 40.0)
			Sfx.play_at("acid", chest, 3.0, 1.0, 35.0)
			_goo = _cover(GOO)
			_spray(chest + s._toward * 0.16, s._toward + Vector3.UP * 0.7, 80, Color(0.25, 0.85, 0.1), 3.4)
			_spray(chest + s._toward * 0.1, Vector3.UP, 40, Color(0.35, 0.95, 0.2, 0.7), 1.8)
			var fumes := _smoke(Color(0.13, 0.27, 0.06, 0.08))
			s._doll.add_child(fumes)
			s._jerk_v += -s._toward * 2.6
			s._shake = 0.45
			if s.mine:
				Sfx.play("hurt", 0.0, 0.8)
				for k in range(5):
					s._splash(0.02, true)
		1:   # both hands, in at the front and out at the back
			s._jerk_v += -s._toward * 3.4 + Vector3.UP * 1.2
			s._shake = 0.8
			Sfx.play_at("thump", chest, 2.0, 0.8, 40.0)
			if whole:
				return
			_melt()
			Sfx.play_at("crunch", chest, 5.0, 0.8, 45.0)
			Sfx.play_at("cf2_splash", chest, -4.0, 1.7, 30.0)
			for sx: float in [-0.07, 0.07]:
				s._spurt(s._doll, Vector3(sx, 0.01, 0.13), -s._toward + Vector3.UP * 0.3)
			_spray(chest - s._toward * 0.14, -s._toward + Vector3.UP * 0.2, 50, Color(0.3, 0.8, 0.1), 3.0)
			Mats.gore(s.game, chest, -s._toward, 1.3)
			s._splash(0.03, false)
			s._splash(0.025, true)
		2:   # and apart
			s._shake = 0.8
			if whole:
				s._twist_v += 6.0
				return
			Sfx.play_at("rip", chest, 6.0, 0.8, 45.0)
			Sfx.play_at("crunch", chest, 4.0, 0.9, 45.0)
			s._tear(4, Vector3.UP * 0.4 + s._toward * -0.5)   # your head goes its own way
			_split()
			Mats.gore(s.game, chest, Vector3.UP, 1.4)
			for k in range(3):
				s._splash(0.03, k == 0)
		3:
			if not whole:
				Sfx.play_at("rip", chest, 2.0, 1.1, 40.0)
				Mats.gore(s.game, chest, s._toward.cross(Vector3.UP), 1.0)
			if s._beast_ok():
				Sfx.play_at("cackle", s.beast.global_position + Vector3.UP * 1.5, 5.0, 0.9, 60.0)


func _melt() -> void:
	var m := ShaderMaterial.new()
	m.shader = _shader(MELT)
	m.set_shader_parameter("eat", 0.2)
	m.set_shader_parameter("to_doll", s._doll.global_transform.affine_inverse())
	for g in s._doll.find_children("*", "MeshInstance3D", true, false):
		(g as MeshInstance3D).material_override = m
	_goo = m   # (still one body until she pulls it in two: the tick feeds this one the same way)


## Down the middle: two copies of the body, each showing its own half, hanging from her hands.
func _split() -> void:
	var root: Node3D = s._rig["root"]
	var at: Transform3D = s._doll.global_transform
	for sx: float in [-1.0, 1.0]:
		var n := Node3D.new()
		s.add_child(n)
		n.global_transform = at
		var copy: Node3D = root.duplicate(0)
		n.add_child(copy)
		copy.transform = root.transform
		var m := ShaderMaterial.new()
		m.shader = _shader(MELT)
		m.set_shader_parameter("side", sx)
		for g in copy.find_children("*", "MeshInstance3D", true, false):
			(g as MeshInstance3D).material_override = m
			(g as MeshInstance3D).material_overlay = null
		var out: Vector3 = at.basis.x.normalized() * sx
		var p := 0
		if s._beast_ok():
			var mid: Vector3 = (s.beast.motion.palm(0) + s.beast.motion.palm(1)) * 0.5
			p = 0 if (s.beast.motion.palm(0) - mid).dot(out) > (s.beast.motion.palm(1) - mid).dot(out) else 1
		var off: Vector3 = at.origin - s.beast.motion.palm(p) if s._beast_ok() else Vector3.ZERO
		_halves.append({"node": n, "mat": m, "palm": p, "off": off, "q": n.quaternion, "side": sx, "away": out, "vel": out * 0.8, "down": false,
			"out": 1.0 if out.dot(s._toward.cross(Vector3.UP)) > 0.0 else -1.0})
		s._spurt(n, Vector3(0.0, -0.05, 0.0), -out)
		s.torn += 1
	root.visible = false
	for c in s._doll.get_children():   # (the lumps of the neck wound sit on the body itself)
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false
	var slime := StandardMaterial3D.new()
	slime.albedo_color = Color(0.13, 0.24, 0.03)
	slime.roughness = 0.12
	slime.emission_enabled = true
	slime.emission = Color(0.1, 0.35, 0.03)
	slime.emission_energy_multiplier = 0.5
	for k in range(8):   # strings of it from one half to the other
		var c := Mats.cyl(s, 1.0, 1.0, 1.0, Vector3.ZERO, slime, Vector3.ZERO, 6)
		var y := lerpf(-0.36, 0.2, k / 7.0)
		_strands.append({"n": c, "a": Vector3(-0.02, y, s._rng.randf_range(-0.08, 0.08)), "b": Vector3(0.02, y + s._rng.randf_range(-0.05, 0.05), s._rng.randf_range(-0.08, 0.08)),
			"snap": s._rng.randf_range(0.45, 1.05), "r": s._rng.randf_range(0.007, 0.018)})


func _stretch_strands() -> void:
	if _halves.size() < 2:
		return
	for d: Dictionary in _strands:
		var c: MeshInstance3D = d["n"]
		if not c.visible:
			continue
		var a: Vector3 = (_halves[0]["node"] as Node3D).global_transform * (d["a"] as Vector3)
		var b: Vector3 = (_halves[1]["node"] as Node3D).global_transform * (d["b"] as Vector3)
		var l := a.distance_to(b)
		if l > float(d["snap"]) or _halves[0]["down"]:
			c.visible = false
			continue
		if l < 0.01:
			continue
		var r: float = float(d["r"]) / (1.0 + l * 4.0)
		var y := (b - a) / l
		var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
		c.global_transform = Transform3D(Basis(x * r, y * l, x.cross(y) * r), (a + b) * 0.5 + Vector3.DOWN * 0.04 * l)


# ------------------------------------------------------------ the dwarf
## How high your chest is after each blow of the axe.
const DEPTHS := [0.27, -0.1, -0.52]


func _dwarf_tick(delta: float) -> void:
	var t: float = s.t
	if s.full:
		no_floor = t > 1.9
		var want := 1.35
		if not whole:
			want = 1.35 - 0.1 * smoothstep(0.85, 1.0, t)
			if t > 1.4:   # nothing to stand on
				var f: float = t - 1.4
				want = maxf(1.25 - 6.0 * f * f, 0.55)
		for k in range(3):
			if t >= float(HITS["dwarf"][2 + k]):
				want = DEPTHS[k] if not whole else [0.9, 0.3, -0.5][k]
		_y = lerpf(_y, want, 1.0 - exp((-45.0 if t > 2.0 else -30.0) * delta))
	for m: Dictionary in _mouth:   # a leg in his teeth
		var b: Dictionary = m["bit"]
		if m["done"]:
			continue
		if t > float(m["until"]) or not s._beast_ok():
			m["done"] = true
			b["rest"] = false
			b["vel"] = s._toward.cross(Vector3.UP) * float(m["side"]) * 3.0 + Vector3.UP * 2.4
			continue
		var h: Node3D = s.beast.rig["head"]
		var n: Node3D = b["node"]
		n.global_position = h.global_transform * Vector3(0.0, -0.05, 0.16)
		n.global_basis = Basis(h.global_basis.y.normalized(), h.global_basis.x.normalized(), -h.global_basis.z.normalized()).orthonormalized()


func _dwarf_hit(i: int) -> void:
	var chest: Vector3 = s._doll.global_position
	var foot := Vector3(chest.x, s._floor, chest.z)
	var side := 1.0 if i % 2 == 0 else -1.0
	if i < 2:
		s._shake = 0.55
		s._jerk_v += s._toward.cross(Vector3.UP) * side * 2.2
		if s._beast_ok():
			Sfx.play_at("growl", s.beast.global_position + Vector3.UP * 0.6, 3.0, 1.5, 40.0)
		if s.mine and i == 0:
			Sfx.play("hurt", 0.0, 0.8)
		if whole:
			Sfx.play_at("thump", foot, 0.0, 1.1, 35.0)
			return
		Sfx.play_at("crunch", foot + Vector3.UP * 0.5, 6.0, 0.9, 45.0)
		var n0: int = s._bits.size()
		s._tear(1 if i == 0 else 3, s._toward.cross(Vector3.UP) * side)
		if s._bits.size() > n0:
			var b: Dictionary = s._bits.back()
			b["rest"] = true
			_mouth.append({"bit": b, "until": s.t + 0.3, "side": side, "done": false})
		Mats.gore(s.game, foot + Vector3.UP * 0.6, (s._toward.cross(Vector3.UP) * side + Vector3.UP * 0.4).normalized(), 1.3)
		s._splash(0.018, false)
		s._splash(0.014, false)
		return
	# the axe
	s._shake = 1.0
	s._jerk_v += Vector3(s._rng.randf_range(-1, 1), 0, s._rng.randf_range(-1, 1)) * 1.5
	Sfx.play_at("thump", foot, 7.0, 0.6 + 0.08 * i, 55.0)
	Sfx.play_at("rock", foot, 2.0, 0.7, 45.0)
	_spray(foot + Vector3.UP * 0.05, Vector3.UP, 46, Color(0.14, 0.1, 0.07), 3.2)   # earth
	if s.full:
		Mats.decal(s.game, foot, Vector3.UP, 1.1 + 0.25 * i, Color(0.045, 0.032, 0.024, 0.9), 90.0)
	if whole:
		return
	Sfx.play_at("crunch", foot + Vector3.UP * 0.4, 6.0, 0.75, 50.0)
	var top := chest + Vector3.UP * 0.35
	s._spurt(s._doll, Vector3(0.0, 0.3, 0.0), Vector3.UP + s._toward * 0.4)
	Mats.gore(s.game, top, Vector3(s._rng.randf_range(-1, 1), 0.5, s._rng.randf_range(-1, 1)).normalized(), 1.4)
	Mats.blood(s.game, top)
	for k in range(i):
		s._splash(0.02 + 0.006 * i, false)
	if i == 3:
		s._tear(0, -s._toward.cross(Vector3.UP))


# ------------------------------------------------------------ the Grey
func _make_grey_things() -> void:
	_bubble = MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.15
	sp.height = 2.3
	var m := ShaderMaterial.new()
	m.shader = _shader(BUBBLE)
	sp.material = m
	_bubble.mesh = sp
	_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.add_child(_bubble)
	_finger = Node3D.new()
	s.add_child(_finger)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.3, 0.35, 0.3)
	skin.roughness = 0.4
	# (built along +Y, one long, so stretching it is only a scale)
	Mats.cyl(_finger, 0.006, 0.013, 1.0, Vector3(0, 0.5, 0), skin, Vector3.ZERO, 8)
	_finger.visible = false
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.6, 0.62, 1.0)
	_glow.light_energy = 0.0
	_glow.omni_range = 4.0
	s.add_child(_glow)
	# leaves, grit and small stones lift off the ground round you
	_dust = CPUParticles3D.new()
	_dust.amount = 60
	_dust.lifetime = 2.2
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	q.material = Mats.particle_mat(false)
	_dust.mesh = q
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(1.3, 0.03, 1.3)
	_dust.direction = Vector3.UP
	_dust.spread = 12.0
	_dust.initial_velocity_min = 0.4
	_dust.initial_velocity_max = 1.3
	_dust.gravity = Vector3.ZERO
	_dust.scale_amount_min = 0.4
	_dust.scale_amount_max = 1.4
	_dust.color = Color(0.2, 0.15, 0.1) * (1.0 if s.game.daylight > 0.5 else 0.6)
	_dust.color.a = 1.0
	_dust.local_coords = false
	_dust.emitting = false
	s.add_child(_dust)
	_dust.global_position = Vector3(s._start.x, s._floor + 0.05, s._start.z)


func _grey_tick(_delta: float) -> void:
	var t: float = s.t
	var chest: Vector3 = s._doll.global_position
	if t > 0.45 and not _dust.emitting and t < drop_at and s._beast_ok():
		_dust.emitting = true
		_hum = Sfx.play_at("psi", chest, 4.0, 1.0, 40.0)
	var k := smoothstep(0.45, 1.1, t) * (1.0 - smoothstep(drop_at - 0.1, drop_at, t))
	_bubble.global_position = chest + Vector3.DOWN * 0.15
	((_bubble.mesh as SphereMesh).material as ShaderMaterial).set_shader_parameter("k", k)
	_glow.global_position = chest + s._toward * 0.7
	_glow.light_energy = k * (0.7 + 0.25 * sin(t * 37.0)) + 2.2 * smoothstep(2.2, 2.95, t) * (1.0 - smoothstep(2.95, 3.3, t))
	if s._beast_ok() and t > 1.98 and t < drop_at + 0.05:
		var tip: Vector3 = s.beast.motion.palm(1)
		var to := chest + Vector3.UP * 0.02 - tip
		var through := 0.3 if not whole else -0.13
		var l := maxf((to.length() + through) * smoothstep(1.98, 2.2, t) * (1.0 - smoothstep(drop_at - 0.08, drop_at + 0.05, t)), 0.02)
		var y := to.normalized()
		var x := y.cross(Vector3.UP).normalized()
		_finger.visible = true
		_finger.global_transform = Transform3D(Basis(x, y * l, x.cross(y)), tip)
	else:
		_finger.visible = false
	if _goo:
		_goo.set_shader_parameter("to_doll", s._doll.global_transform.affine_inverse())
		_goo.set_shader_parameter("k", smoothstep(2.15, 2.95, t) if not whole else 0.5 * smoothstep(2.15, 2.5, t) * (1.0 - smoothstep(3.0, 3.9, t)))


func _grey_hit(i: int) -> void:
	var chest: Vector3 = s._doll.global_position
	match i:
		0:   # the finger
			_goo = _cover(CRACKS)
			s._shake = 0.5
			s._jerk_v += -s._toward * 1.6
			if s.mine:
				Sfx.play("hurt", 0.0, 0.8)
			if s._beast_ok():
				Sfx.play_at("grey_warble", s.beast.global_position + Vector3.UP, 4.0, 0.7, 45.0)
			if whole:
				return
			Sfx.play_at("crunch", chest, 3.0, 1.35, 40.0)
			s._spurt(s._doll, Vector3(0.0, 0.02, 0.13), -s._toward)
			Mats.blood(s.game, chest - s._toward * 0.15)
			s._splash(0.02, false)
		1:   # everything lets go of everything else, and hangs there
			s._shake = 0.7
			if whole:
				return
			Sfx.play_at("rip", chest, 6.0, 0.7, 50.0)
			Sfx.play_at("crunch", chest, 4.0, 0.7, 50.0)
			for k: int in [0, 1, 2, 3, 4]:
				var n: Node3D = s._limbs[k]["node"]
				var out: Vector3 = (n.global_position - chest).normalized()
				var n0: int = s._bits.size()
				s._tear(k, out)
				if s._bits.size() > n0:
					var b: Dictionary = s._bits.back()
					b["float"] = true
					b["vel"] = (out + (s._limbs[k]["dir"] as Vector3) * 0.7).normalized() * s._rng.randf_range(0.42, 0.62)
					b["spin"] = Vector3(s._rng.randf_range(-1, 1), s._rng.randf_range(-1, 1), s._rng.randf_range(-1, 1)) * 0.9
			var red := StandardMaterial3D.new()
			red.albedo_color = Color(0.3, 0.008, 0.008)
			red.roughness = 0.08
			for k in range(34):   # and the blood hangs there with it, in beads
				var d := Vector3(s._rng.randf_range(-1, 1), s._rng.randf_range(-1, 1), s._rng.randf_range(-1, 1)).normalized()
				var b := Mats.ball(s, s._rng.randf_range(0.008, 0.026), Vector3.ZERO, red, Vector3.ONE, 8)
				b.global_position = chest + d * s._rng.randf_range(0.1, 0.35)
				s._bits.append({"node": b, "vel": d * s._rng.randf_range(0.15, 0.8), "spin": Vector3.ZERO, "r": 0.02, "rest": false, "blood": 0.0, "float": true})
			for k in range(3):
				s._splash(0.02, false)
		2:   # it lowers its hand
			let_go()
			Sfx.play_at("thump", Vector3(chest.x, s._floor, chest.z), 0.0, 0.9, 35.0)


# ------------------------------------------------------------ bits and pieces
func _spray(at: Vector3, dir: Vector3, n: int, col: Color, speed: float) -> void:
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.explosiveness = 0.95
	e.amount = n
	e.lifetime = 0.9
	e.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.045, 0.045)
	q.material = Mats.particle_mat(false)
	e.mesh = q
	e.direction = dir.normalized()
	e.spread = 48.0
	e.initial_velocity_min = speed * 0.25
	e.initial_velocity_max = speed
	e.gravity = Vector3(0, -9.8, 0)
	e.scale_amount_min = 0.4
	e.scale_amount_max = 1.7
	var a := col.a
	e.color = col * (1.0 if s.game.daylight > 0.5 else 0.6)
	e.color.a = a
	s.add_child(e)
	e.global_position = at
	e.emitting = true


func _smoke(col: Color) -> CPUParticles3D:
	var e := CPUParticles3D.new()
	e.amount = 26
	e.lifetime = 1.3
	e.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.27, 0.27)
	q.material = Mats.particle_mat(false)
	e.mesh = q
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 0.22
	e.direction = Vector3.UP
	e.spread = 20.0
	e.initial_velocity_min = 0.3
	e.initial_velocity_max = 0.9
	e.gravity = Vector3(0, 0.4, 0)
	e.color = col
	return e
