extends RefCounted
## What the forest looks like: the trees, thickets, ferns, rocks, logs and stumps, built in code from the
## pictures in art/woods/ (drawn by tools/bake_textures.py, nothing downloaded). world.gd decides where
## everything stands; this only makes the meshes and materials.
## Leaves and needles are flat cards with see-through gaps, bent and folded so they read as sprays. Each
## tree has a close-up mesh and a cheap one for far away (Low quality only uses the cheap ones).
## Used through preload (a new class_name isn't known to exported or headless runs without an import).

# Where each kind of leaf is in leaves.webp: x, y, width, height (0..1). Every stem starts at the bottom middle.
const BOUGH := Rect2(0.0, 0.0, 0.5, 0.5)
const CLUSTER := Rect2(0.5, 0.0, 0.5, 0.5)
const LAUREL := Rect2(0.0, 0.5, 0.5, 0.5)
const FROND := Rect2(0.5, 0.5, 0.25, 0.5)
const TWIGS := Rect2(0.75, 0.5, 0.25, 0.5)

const PINE_H := 13.0      # the conifer meshes are this tall (an instance is stretched to its own height)
const OAK_R := 3.0        # the hardwood crowns are about this wide (radius)

static var _c := {}


static func tex(name: String) -> Texture2D:
	return load("res://art/woods/%s.webp" % name)


# ============================================================ materials
## No wind on Low quality (the setting may have changed since the materials were made).
static func set_sway(on: bool) -> void:
	for k: String in _c:
		if k.begins_with("leaf") or k.begins_with("bark"):
			if _c[k] is ShaderMaterial:
				(_c[k] as ShaderMaterial).set_shader_parameter("sway", 1.0 if on else 0.0)


const WIND := """
uniform float sway = 1.0;
// the whole tree leans in the gusts, more towards the top; leaves and twigs flutter on top of that
vec3 wind(vec3 v, vec3 o, float up, float flex) {
	float ph = o.x * 0.37 + o.z * 0.23;
	float gust = 0.65 + 0.35 * sin(TIME * 0.31 + o.x * 0.01);
	float lean = up * up * 0.0011 * gust * sway;
	v.x += (sin(TIME * 1.3 + ph) * 0.7 + 0.3 * sin(TIME * 2.3 + ph * 1.7)) * lean;
	v.z += cos(TIME * 1.1 + ph * 1.3) * 0.6 * lean;
	float fl = flex * sway * gust * 0.055;
	v += vec3(sin(TIME * 2.7 + v.x * 1.9 + v.y * 1.3 + ph), 0.8 * sin(TIME * 3.3 + v.z * 1.7 + ph * 2.0), cos(TIME * 2.3 + v.z * 2.1 + v.y + ph)) * fl;
	return v;
}
"""


## Leaf cards. The instance colour tints them; vertex colour: red-green-blue the shade, alpha how much it
## flutters; UV2.x = 1: bare wood, which keeps its own colour (unless `tint_wood`).
static func leaf_mat(base_h: float = 0.0, tint_wood: bool = false, gloss: float = 0.0, grey: float = 0.3) -> ShaderMaterial:
	var key := "leaf%.1f%s%.2f%.2f" % [base_h, tint_wood, gloss, grey]
	if _c.has(key):
		return _c[key]
	if not _c.has("leaf_sh"):
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float base_h = 0.0;
uniform float tint_wood = 0.0;
uniform float gloss = 0.0;
uniform float grey = 0.3;      // takes the edge off the brightest colours
uniform float near_clear = 1.4;
varying vec3 puff;
varying float wood;
""" + WIND + """
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	VERTEX = wind(VERTEX, o, base_h + max(VERTEX.y - o.y, 0.0), COLOR.a);
	puff = normalize((VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wood = UV2.x;
}
void fragment() {
	vec4 t = texture(leaves, UV);
	// far off, the small copies of the picture lose their thin parts: give them some back
	float lod = textureQueryLod(leaves, UV).x;
	ALPHA = t.a * (1.0 + max(lod, 0.0) * 0.28);
	// right in front of your eyes they thin out, so you can see out of the thicket you're hiding in
	ALPHA *= mix(0.3, 1.0, smoothstep(0.5, near_clear, length(VERTEX)));
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 soft = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(0.35, 0.55, 0.1))), grey);
	vec3 tint = mix(soft, vec3(0.23, 0.2, 0.18), wood * (1.0 - tint_wood));
	ALBEDO = t.rgb * tint * 2.35;
	// rounded like the crown it's part of, and the same on both sides (but never turned away from you: that shines)
	vec3 nn = normalize(puff);
	NORMAL = normalize(nn + VIEW * max(0.0, 0.25 - dot(nn, VIEW)));
	ROUGHNESS = 0.85 - gloss * 0.25;
	SPECULAR = 0.12 + gloss * 0.2;
	BACKLIGHT = ALBEDO * 0.45 * (1.0 - wood);
}
"""
		_c["leaf_sh"] = sh
	var m := ShaderMaterial.new()
	m.shader = _c["leaf_sh"]
	m.set_shader_parameter("leaves", tex("leaves"))
	m.set_shader_parameter("base_h", base_h)
	m.set_shader_parameter("tint_wood", 1.0 if tint_wood else 0.0)
	m.set_shader_parameter("gloss", gloss)
	m.set_shader_parameter("grey", grey)
	m.set_shader_parameter("sway", 1.0 if Settings.quality >= 1 else 0.0)
	_c[key] = m
	return m


## Bark: UVs are in tiles. The instance colour tints it (or `own`, for limbs that are part of a leafy
## crown). Moss grows where it faces the sky and round the foot. UV2.x = 1: a sawn or broken end.
static func bark_mat(pic: String, own: Color = Color(0, 0, 0, 0), base_h: float = 0.0, lying: bool = false) -> ShaderMaterial:
	var key := "bark%s%s%.1f%s" % [pic, own.to_html(), base_h, lying]
	if _c.has(key):
		return _c[key]
	if not _c.has("bark_sh"):
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode world_vertex_coords;
uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 own : source_color = vec4(0.0);
uniform float base_h = 0.0;
uniform float lying = 0.0;
varying vec3 wp;
varying vec3 wn;
varying float high;
""" + WIND + """
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	high = base_h + max(VERTEX.y - o.y, 0.0);
	wp = VERTEX;
	wn = normalize(NORMAL);
	if (lying < 0.5) {
		VERTEX = wind(VERTEX, o, high, 0.0);
	}
}
void fragment() {
	vec3 c = texture(col, UV).rgb;
	vec3 n = texture(nrm, UV).rgb;
	vec3 tint = mix(COLOR.rgb, own.rgb, own.a);
	vec3 a = c * tint * 2.6;
	float patchy = texture(col, wp.xz * 0.23 + wp.y * 0.17).g;
	float top = smoothstep(0.2, 0.75, wn.y) * lying;
	float foot = (1.0 - smoothstep(0.1, 1.5, high)) * (1.0 - lying) * smoothstep(-0.6, 0.7, wn.x * 0.7 - wn.z * 0.7);
	float moss = clamp(max(top, foot) * 1.3, 0.0, 1.0) * smoothstep(0.22, 0.42, patchy + n.b * 0.08) * step(0.09, tint.g);
	a = mix(a, vec3(0.055, 0.075, 0.02) * (0.6 + 1.3 * c.g), moss * 0.85);
	NORMAL_MAP = vec3(n.rg, 1.0);
	NORMAL_MAP_DEPTH = 1.35;
	AO = n.b;
	AO_LIGHT_AFFECT = 0.55;
	if (UV2.x > 0.5) {      // an end: rings round the middle, darker at the bark
		float r = length(UV - vec2(0.5)) * 2.0;
		float ring = 0.8 + 0.2 * sin(r * 42.0 + patchy * 9.0);
		a = mix(vec3(0.3, 0.2, 0.115), vec3(0.17, 0.11, 0.07), smoothstep(0.55, 1.0, r)) * ring * (0.5 + patchy);
		a = mix(a, tint * 0.4, step(tint.g, 0.09));
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
		AO = 1.0;
	}
	ALBEDO = a;
	ROUGHNESS = 0.94;
	SPECULAR = 0.25;
}
"""
		_c["bark_sh"] = sh
	var m := ShaderMaterial.new()
	m.shader = _c["bark_sh"]
	m.set_shader_parameter("col", tex(pic + "_c"))
	m.set_shader_parameter("nrm", tex(pic + "_n"))
	m.set_shader_parameter("own", own)
	m.set_shader_parameter("base_h", base_h)
	m.set_shader_parameter("lying", 1.0 if lying else 0.0)
	m.set_shader_parameter("sway", 1.0 if Settings.quality >= 1 else 0.0)
	_c[key] = m
	return m


## Boulders and stones: the rock picture laid on from three sides, moss on top.
static func rock_mat() -> ShaderMaterial:
	if _c.has("rock"):
		return _c["rock"]
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.42;
uniform float mossy = 1.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 w = pow(abs(normalize(wn)), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec2 ux = wp.zy * scale; vec2 uy = wp.xz * scale; vec2 uz = wp.xy * scale;
	vec3 c = texture(col, ux).rgb * w.x + texture(col, uy).rgb * w.y + texture(col, uz).rgb * w.z;
	vec3 nx = texture(nrm, ux).rgb; vec3 ny = texture(nrm, uy).rgb; vec3 nz = texture(nrm, uz).rgb;
	float ao = nx.b * w.x + ny.b * w.y + nz.b * w.z;
	vec3 bump = vec3(0.0, 0.5 - nx.g, nx.r - 0.5) * w.x + vec3(ny.r - 0.5, 0.0, 0.5 - ny.g) * w.y + vec3(nz.r - 0.5, 0.5 - nz.g, 0.0) * w.z;
	vec3 n = normalize(normalize(wn) + bump * 1.5);
	float moss = smoothstep(0.35, 0.8, n.y + (c.g - 0.45) * 0.9) * mossy * smoothstep(0.3, 0.55, texture(col, wp.xz * 0.11).g + 0.06);
	vec3 a = c * COLOR.rgb * 2.2;
	a = mix(a, vec3(0.06, 0.08, 0.022) * (0.5 + 1.2 * c.g), moss * 0.85);
	ALBEDO = a * mix(0.72, 1.0, ao);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.93;
	SPECULAR = 0.3;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", tex("rock_c"))
	m.set_shader_parameter("nrm", tex("rock_n"))
	_c["rock"] = m
	return m


# ============================================================ building blocks
## A round, bendy tube through `pts` with radius `rad` at each. UV: `around` tiles round it, `along` tiles a metre.
static func _tube(st: SurfaceTool, pts: Array, rad: Array, sides: int, around: float, along: float, wobble: float = 0.0,
		r: RandomNumberGenerator = null, end_cap: bool = false) -> void:
	var rings: Array = []
	var v := 0.0
	var ph := r.randf() * TAU if r else 0.0
	for i in range(pts.size()):
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		var up := (b - a).normalized()
		var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		var fwd := side.cross(up).normalized()
		if i > 0:
			v += (pts[i] as Vector3).distance_to(pts[i - 1]) * along
		var ring: Array = []
		for s in range(sides + 1):
			var an := TAU * s / sides
			var k := 1.0 + wobble * (sin(an * 3.0 + ph + i * 0.7) * 0.6 + sin(an * 2.0 - ph * 1.7 + i * 0.4) * 0.4)
			var d := side * cos(an) + fwd * sin(an)
			ring.append([(pts[i] as Vector3) + d * float(rad[i]) * k, d, Vector2(around * s / sides, -v)])
		rings.append(ring)
	for i in range(rings.size() - 1):
		for s in range(sides):
			var q := [rings[i][s], rings[i][s + 1], rings[i + 1][s + 1], rings[i + 1][s]]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[k][1])
				st.set_uv(q[k][2])
				st.set_uv2(Vector2.ZERO)
				st.set_color(Color.WHITE)
				st.add_vertex(q[k][0])
	if end_cap:
		for e: int in [0, rings.size() - 1]:
			var n: Vector3 = ((pts[1] as Vector3) - pts[0]).normalized() * (-1.0 if e == 0 else 1.0)
			for s in range(sides):
				var tri := [[pts[e], Vector2(0.5, 0.5)],
					[rings[e][s][0], Vector2(0.5 + 0.5 * cos(TAU * s / sides), 0.5 + 0.5 * sin(TAU * s / sides))],
					[rings[e][s + 1][0], Vector2(0.5 + 0.5 * cos(TAU * (s + 1) / sides), 0.5 + 0.5 * sin(TAU * (s + 1) / sides))]]
				if e != 0:
					tri = [tri[0], tri[2], tri[1]]
				for t: Array in tri:
					st.set_normal(n)
					st.set_uv(t[1])
					st.set_uv2(Vector2(1, 0))
					st.set_color(Color.WHITE)
					st.add_vertex(t[0])


## A leaf card that starts at `at` and grows along `path` (points), `wide` metres across, folded down along
## its middle by `fold` metres. `side` is its left-right axis. `norm` gives each corner's (rounded) normal.
static func _card(st: SurfaceTool, path: Array, side: Vector3, wide: float, fold: float, rect: Rect2, norm: Callable,
		lum0: float, lum1: float, flex: float, wood: bool = false, taper: float = 1.0) -> void:
	var n := path.size() - 1
	var cols: Array = [-1.0, 0.0, 1.0] if fold != 0.0 else [-1.0, 1.0]
	for i in range(n):
		for c in range(cols.size() - 1):
			var q: Array = []
			for e: Array in [[i, c], [i, c + 1], [i + 1, c + 1], [i + 1, c]]:
				var t := float(e[0]) / n
				var x: float = cols[e[1]]
				var p: Vector3 = path[e[0]]
				p += side * x * wide * 0.5 * lerpf(1.0, taper, t) + Vector3.DOWN * absf(x) * fold
				q.append([p, Vector2(rect.position.x + rect.size.x * (0.5 + x * 0.496), rect.end.y - rect.size.y * (0.004 + t * 0.992)), t])
			for k: int in [0, 1, 2, 0, 2, 3]:
				var lum := lerpf(lum0, lum1, float(q[k][2]))
				st.set_normal(norm.call(q[k][0]))
				st.set_uv(q[k][1])
				st.set_uv2(Vector2(1.0 if wood else 0.0, 0))
				st.set_color(Color(lum, lum, lum, flex * float(q[k][2])))
				st.add_vertex(q[k][0])


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _finish(st: SurfaceTool, mat: Material, into: ArrayMesh = null, tangents: bool = false) -> ArrayMesh:
	st.index()
	if tangents:
		st.generate_tangents()
	st.set_material(mat)
	return st.commit(into)


# ============================================================ trees
## A trunk one metre round and one tall (an instance is scaled to its radius, height, radius): roots
## flaring at the foot, a slight wander, tapering to `top`. `tall` is its usual height, for the bark's size.
static func trunk(kind: String, variant: int, far: bool) -> Mesh:
	var key := "trunk_%s_%d_%s" % [kind, variant, far]
	if _c.has(key):
		return _c[key]
	var pine := kind == "pine"
	var tall := PINE_H if pine else 7.0
	var r := RandomNumberGenerator.new()
	r.seed = hash(key.trim_suffix("true").trim_suffix("false"))
	var hs: Array = [-0.09, 0.0, 0.03, 0.075, 0.17, 0.32, 0.5, 0.7, 0.86, 1.0] if not far else [-0.09, 0.06, 0.5, 1.0]      # (it goes into the ground, for slopes)
	var flare := {-0.09: 1.9, 0.0: 1.45, 0.03: 1.2, 0.06: 1.1, 0.075: 1.03}
	var pts: Array = []
	var rad: Array = []
	var w1 := r.randf() * TAU
	var w2 := r.randf_range(0.18, 0.4)
	for h: float in hs:
		var wander := Vector3(cos(w1 + h * 5.0), 0, sin(w1 + h * 4.0)) * w2 * smoothstep(0.15, 0.6, h) * (1.0 if pine else 0.7)
		pts.append(Vector3(0, h, 0) + wander)
		rad.append(float(flare.get(h, lerpf(1.0, 0.1 if pine else 0.36, pow(maxf(h, 0.0), 0.95)))))
	var st := _begin()
	# (the tube's V runs along its own unit height: bark tiles are about 1.1 m)
	var sides := 5 if far else 11
	_trunk_tube(st, pts, rad, sides, 2.0, tall / 1.15, 0.0 if far else 0.055, r)
	if not far:
		# buttress roots spreading from the foot
		for i in range(5):
			var a := TAU * (i + r.randf_range(-0.25, 0.25)) / 5.0
			var d := Vector3(cos(a), 0, sin(a))
			var reach := r.randf_range(1.9, 2.9)
			_root(st, d, reach)
	var m := _finish(st, bark_mat("bark_pine" if pine else "bark_oak"), null, true)
	_c[key] = m
	return m


## A root: a low ridge from the foot of the trunk out and down into the ground (it's squashed and stretched
## like the trunk: 0.1 up is about a metre).
static func _root(st: SurfaceTool, d: Vector3, reach: float) -> void:
	var side := Vector3(-d.z, 0, d.x)
	var steps := [[0.6, 0.085, 0.42], [1.25, 0.03, 0.3], [reach * 0.75, 0.006, 0.2], [reach, -0.03, 0.08]]
	for i in range(3):
		var a: Array = steps[i]
		var b: Array = steps[i + 1]
		var pa: Vector3 = d * float(a[0])
		var pb: Vector3 = d * float(b[0])
		for s: float in [-1.0, 1.0]:
			var q := [[pa + Vector3(0, a[1], 0), Vector2(0.5, a[0])], [pb + Vector3(0, b[1], 0), Vector2(0.5, b[0])],
				[pb + side * s * float(b[2]) + Vector3(0, -0.06, 0), Vector2(0.5 + s * 0.35, b[0])], [pa + side * s * float(a[2]) + Vector3(0, -0.06, 0), Vector2(0.5 + s * 0.35, a[0])]]
			for k: int in ([0, 2, 1, 0, 3, 2] if s > 0.0 else [0, 1, 2, 0, 2, 3]):
				st.set_normal((side * s * 0.75 + Vector3.UP * 0.2 * (1.0 if k < 2 else 0.2) + d * 0.2).normalized())
				st.set_uv(Vector2((q[k][1] as Vector2).x, -(q[k][1] as Vector2).y * 0.4))
				st.set_uv2(Vector2.ZERO)
				st.set_color(Color.WHITE)
				st.add_vertex(q[k][0])


## _tube, but the rings stay level (a trunk is squashed wide and stretched tall by its instance).
static func _trunk_tube(st: SurfaceTool, pts: Array, rad: Array, sides: int, around: float, along: float, wobble: float, r: RandomNumberGenerator) -> void:
	var ph := r.randf() * TAU
	for i in range(pts.size() - 1):
		for s in range(sides):
			for k: Array in [[i, s], [i, s + 1], [i + 1, s + 1], [i, s], [i + 1, s + 1], [i + 1, s]]:
				var j: int = k[0]
				var an := TAU * int(k[1]) / sides
				var lobes: float = sin(an * 5.0 + ph) * [0.16, 0.12, 0.06][j] if wobble > 0.0 and j < 3 else 0.0
				var rr := float(rad[j]) * (1.0 + lobes + wobble * (sin(an * 3.0 + ph + j * 0.9) * 0.6 + sin(an * 2.0 - ph + j * 0.6) * 0.4))
				st.set_normal(Vector3(cos(an), 0.0, sin(an)))
				st.set_uv(Vector2(around * int(k[1]) / sides, -(pts[j] as Vector3).y * along))
				st.set_uv2(Vector2.ZERO)
				st.set_color(Color.WHITE)
				st.add_vertex((pts[j] as Vector3) + Vector3(cos(an), 0, sin(an)) * rr)


## A conifer's boughs, 13 m tall from the foot: 0 hemlock (drooping, thick), 1 white pine (open tiers that lift
## at the ends), 2 spruce (narrow and dense), 3 burnt (a few charred stubs and tufts).
static func pine(variant: int, far: bool) -> Mesh:
	var key := "pine_%d_%s" % [variant, far]
	if _c.has(key):
		return _c[key]
	var r := RandomNumberGenerator.new()
	r.seed = 9100 + variant
	var st := _begin()
	var p: Dictionary = [
		{"y0": 0.17, "levels": 16, "n": 7, "reach": 3.0, "pow": 0.8, "lift": 0.12, "droop": 0.52, "wide": 0.8, "fold": 0.24},
		{"y0": 0.27, "levels": 12, "n": 7, "reach": 3.2, "pow": 0.6, "lift": 0.18, "droop": 0.14, "wide": 0.76, "fold": 0.2},
		{"y0": 0.12, "levels": 19, "n": 6, "reach": 2.45, "pow": 0.95, "lift": -0.05, "droop": 0.42, "wide": 0.85, "fold": 0.26},
		{"y0": 0.35, "levels": 5, "n": 2, "reach": 1.5, "pow": 0.7, "lift": 0.05, "droop": 0.3, "wide": 0.7, "fold": 0.1}][variant]
	var levels: int = p["levels"]
	var each: int = p["n"]
	var widen := 1.0
	if far:
		levels = maxi(3, int(levels * 0.5))
		each = maxi(2, each - 2)
		widen = 1.45
	var norm := func(q: Vector3) -> Vector3:
		return (Vector3(q.x, 0.0, q.z).normalized() * 0.85 + Vector3.UP * 0.75).normalized()
	for i in range(levels):
		var t := float(i) / (levels - 1)
		var y := PINE_H * lerpf(float(p["y0"]), 1.06, pow(t, 0.92))
		var l0 := float(p["reach"]) * pow(1.0 - t * 0.97, float(p["pow"])) + 0.28
		var cnt := each if t < 0.8 else maxi(3, each - 2)
		var a0 := r.randf() * TAU
		for j in range(cnt):
			var a := a0 + TAU * (j + r.randf_range(-0.22, 0.22)) / cnt
			var ln := l0 * r.randf_range(0.6, 1.14)
			var d := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-sin(a), 0, cos(a))
			var y1 := y + r.randf_range(-0.3, 0.3)
			var lift := float(p["lift"]) + 0.55 * t * t      # the top boughs reach up
			var droop := float(p["droop"]) * (1.0 - 0.7 * t)
			var path: Array = []
			var segs := 2 if far else 3
			for k in range(segs + 1):
				var u := float(k) / segs
				path.append(Vector3(0, y1, 0) + d * (0.04 + ln * u) + Vector3.UP * ln * (lift * u - droop * u * u))
			var wide := minf(ln * float(p["wide"]), 2.3) * widen
			side = side.rotated(d, r.randf_range(-0.45, 0.45))
			_card(st, path, side, wide, 0.0 if far else wide * float(p["fold"]), BOUGH, norm, 0.3 + 0.12 * t, 0.85 + 0.15 * t, 1.0)
	# the leader
	if variant != 3:
		for j in range(2):
			var s2 := Vector3(cos(j * 1.57 + 0.4), 0, sin(j * 1.57 + 0.4))
			_card(st, [Vector3(0, PINE_H * 0.98, 0), Vector3(0, PINE_H * 1.13, 0)], s2, 0.95, 0.0, BOUGH, norm, 0.7, 1.0, 0.6)
	# dead lower limbs, bare
	if not far:
		for j in range(12 if variant == 3 else 9):
			var a := r.randf() * TAU
			var y := PINE_H * (r.randf_range(0.08, float(p["y0"]) + 0.08) if variant != 3 else r.randf_range(0.2, 0.95))
			var ln := r.randf_range(0.8, 1.9) * (1.0 if variant != 3 else 1.2 - y / PINE_H * 0.7)
			var d := Vector3(cos(a), r.randf_range(-0.3, 0.2), sin(a)).normalized()
			_card(st, [Vector3(0, y, 0), Vector3(0, y, 0) + d * ln * 0.5, Vector3(0, y, 0) + d * ln + Vector3.DOWN * 0.12 * ln],
				Vector3(-sin(a), r.randf_range(-0.6, 0.6), cos(a)).normalized(), ln * 0.5, 0.0, TWIGS, norm, 0.55, 0.8, 0.3, true)
	var m := _finish(st, leaf_mat(0.0, variant == 3, 0.0, 0.4))
	_c[key] = m
	return m


## A hardwood's crown: crooked limbs from the trunk and clumps of leaves round them. Its origin is where the
## trunk forks (its foot is `base` metres lower). variant 3: bare (late fall, or burnt), only limbs and twigs.
static func oak(variant: int, far: bool) -> Mesh:
	var key := "oak_%d_%s" % [variant, far]
	if _c.has(key):
		return _c[key]
	var r := RandomNumberGenerator.new()
	r.seed = 9200 + variant
	var bare := variant == 3
	var tall: float = [6.4, 7.4, 5.6, 6.2][variant]      # the crown's height above the fork
	var wide: float = [1.0, 0.86, 1.14, 0.95][variant]
	var limbs := _begin()
	var st := _begin()
	var mid := Vector3(0, tall * 0.56, 0)
	var norm := func(q: Vector3) -> Vector3:
		var o := (q - mid) / Vector3(OAK_R * wide, tall * 0.5, OAK_R * wide)
		return (o.normalized() + Vector3.UP * 0.25).normalized()
	var tips: Array = []
	var n_limb := 7 if not far else 4
	for i in range(n_limb):
		var a := TAU * (i + r.randf_range(-0.3, 0.3)) / n_limb
		var y0 := r.randf_range(-0.4, tall * 0.34)
		var out := r.randf_range(1.5, 2.5) * wide
		var rise := r.randf_range(1.5, 3.0) + (tall * 0.12 if i % 3 == 0 else 0.0)
		var d := Vector3(cos(a), 0, sin(a))
		var kink := Vector3(-sin(a), 0, cos(a)) * r.randf_range(-0.5, 0.5)
		var pts: Array = [Vector3(0, y0, 0), Vector3(0, y0, 0) + d * out * 0.35 + Vector3.UP * rise * 0.28 + kink * 0.4,
			Vector3(0, y0, 0) + d * out * 0.7 + Vector3.UP * rise * 0.66 + kink, Vector3(0, y0, 0) + d * out + Vector3.UP * rise + kink * 0.7]
		_tube(limbs, pts, [0.13, 0.095, 0.06, 0.02], 3 if far else 5, 1.0, 0.6, 0.0, r)
		for k in range(1, 4):
			tips.append([pts[k], (d + Vector3.UP * 0.6).normalized()])
		if not far:
			for k in range(2):      # side branches
				var from: Vector3 = (pts[1 + k] as Vector3)
				var d2 := (d.rotated(Vector3.UP, r.randf_range(0.5, 1.1) * (1.0 if k == 0 else -1.0)) + Vector3.UP * r.randf_range(0.3, 0.9)).normalized()
				var l2 := r.randf_range(0.9, 1.6)
				_tube(limbs, [from, from + d2 * l2 * 0.5 + Vector3.UP * 0.05, from + d2 * l2], [0.05, 0.035, 0.012], 4, 1.0, 0.6, 0.0, r)
				tips.append([from + d2 * l2, d2])
	# the leader
	_tube(limbs, [Vector3(0, -0.3, 0), Vector3(0.15, tall * 0.3, 0.1), Vector3(-0.1, tall * 0.58, 0.0), Vector3(0.05, tall * 0.84, 0.05)],
		[0.17, 0.12, 0.07, 0.02], 3 if far else 5, 1.0, 0.6, 0.0, r)
	tips.append([Vector3(-0.1, tall * 0.58, 0), Vector3.UP])
	tips.append([Vector3(0.05, tall * 0.84, 0.05), Vector3.UP])
	if bare:
		for e in tips:
			for k in range(1 if far else 3):
				var d: Vector3 = ((e[1] as Vector3) + Vector3(r.randf_range(-0.8, 0.8), r.randf_range(-0.2, 0.7), r.randf_range(-0.8, 0.8))).normalized()
				var ln := r.randf_range(1.0, 1.9)
				var side := d.cross(Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1))).normalized()
				_card(st, [e[0], (e[0] as Vector3) + d * ln], side, ln * 0.55, 0.0, TWIGS, norm, 0.8, 1.0, 0.5, true)
	else:
		# clumps of leaves: round the limbs' ends, then filling an uneven crown
		var count := 30 if far else 112
		var size := 2.5 if far else 1.55
		var lumps: Array = []      # the crown is several rounded masses, with gaps of sky between
		for i in range(6):
			var a := TAU * i / 6.0 + r.randf_range(-0.4, 0.4)
			var lr := r.randf_range(1.15, 1.6) * wide
			lumps.append([Vector3(cos(a) * 1.7 * wide, tall * r.randf_range(0.34, 0.66), sin(a) * 1.7 * wide), lr])
		lumps.append([Vector3(0, tall * 0.8, 0), 1.45 * wide])
		lumps.append([Vector3(0.2, tall * 0.55, -0.2), 1.6 * wide])
		for i in range(count):
			var lump: Array = lumps[i % lumps.size()]
			var d := Vector3(r.randfn(), r.randfn() * 0.85 + 0.12, r.randfn()).normalized()
			var at: Vector3 = (lump[0] as Vector3) + d * float(lump[1]) * r.randf_range(0.45, 1.0) * Vector3(1, 0.85, 1)
			var ln := size * r.randf_range(0.8, 1.2)
			var grow := (d * 0.8 + Vector3(r.randf_range(-0.7, 0.7), r.randf_range(-0.5, 0.5), r.randf_range(-0.7, 0.7))).normalized()
			var side := grow.cross(Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1))).normalized()
			var inner := clampf(((at - mid) / Vector3(OAK_R * wide, tall * 0.5, OAK_R * wide)).length(), 0.0, 1.0)
			var lum := lerpf(0.42, 0.98, inner) * r.randf_range(0.82, 1.08) * lerpf(0.82, 1.0, clampf(at.y / tall, 0.0, 1.0))
			_card(st, [at - grow * ln * 0.45, at + grow * ln * 0.55], side, ln, 0.0, CLUSTER, norm, minf(lum * 0.85, 1.0), minf(lum, 1.0), 1.0)
	var m := _finish(st, leaf_mat(4.5, bare, 0.0, 0.1))
	_finish(limbs, bark_mat("bark_oak", Color(0, 0, 0, 0) if bare else Color(0.2, 0.17, 0.14, 1.0), 4.5), m, true)
	_c[key] = m
	return m


# ============================================================ the understory
## A rhododendron thicket's one bush, about a metre round its middle (you can hide in it, so it's thick).
static func bush(far: bool) -> Mesh:
	var key := "bush%s" % far
	if _c.has(key):
		return _c[key]
	var r := RandomNumberGenerator.new()
	r.seed = 9300
	var st := _begin()
	var norm := func(q: Vector3) -> Vector3: return (q + Vector3(0, 0.55, 0)).normalized()
	for i in range(9 if far else 26):
		var a := i * 2.4 + r.randf_range(-0.3, 0.3)
		var tilt := r.randf_range(0.15, 1.15)
		var d := Vector3(cos(a) * sin(tilt), cos(tilt), sin(a) * sin(tilt))
		var ln := r.randf_range(1.3, 1.75) * (1.25 if far else 1.0)
		var base := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.0, 0.35) + Vector3(0, -0.72, 0)
		var side := Vector3(-sin(a), r.randf_range(-0.35, 0.35), cos(a)).normalized()
		_card(st, [base, base + d * ln * 0.55, base + d * ln + Vector3.DOWN * 0.1], side, ln * 0.95, 0.0 if far else 0.12, LAUREL, norm, 0.38, 1.0, 0.8)
	var mat := leaf_mat(0.0, false, 0.8)
	mat.set_shader_parameter("near_clear", 1.3)
	var m := _finish(st, mat)
	_c[key] = m
	return m


## A fern: fronds arching out of its middle.
static func fern() -> Mesh:
	if _c.has("fern"):
		return _c["fern"]
	var r := RandomNumberGenerator.new()
	r.seed = 9400
	var st := _begin()
	var norm := func(q: Vector3) -> Vector3: return (Vector3(q.x, 0, q.z) * 0.35 + Vector3.UP).normalized()
	for i in range(10):
		var a := TAU * i / 10.0 + r.randf_range(-0.25, 0.25)
		var d := Vector3(cos(a), 0, sin(a))
		var ln := r.randf_range(1.5, 2.2)
		var hi := r.randf_range(0.75, 1.25)
		var b := Vector3(0, -0.52, 0)
		_card(st, [b, b + d * ln * 0.3 + Vector3.UP * hi * 0.72, b + d * ln * 0.66 + Vector3.UP * hi, b + d * ln + Vector3.UP * hi * 0.62],
			Vector3(-sin(a), 0, cos(a)), ln * 0.46, 0.05, FROND, norm, 0.55, 1.05, 0.7)
	var m := _finish(st, leaf_mat())
	_c["fern"] = m
	return m


## A boulder, roughly a ball one metre in radius: flat faces and worn corners.
static func rock(variant: int, small: bool = false) -> Mesh:
	var key := "rock%d%s" % [variant, small]
	if _c.has(key):
		return _c[key]
	var r := RandomNumberGenerator.new()
	r.seed = 9500 + variant
	var cuts: Array = []
	for i in range(11):
		cuts.append([Vector3(r.randfn(), r.randfn(), r.randfn()).normalized(), r.randf_range(0.66, 0.98)])
	var nz := FastNoiseLite.new()
	nz.seed = 95 + variant
	nz.frequency = 0.9
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 7 if small else 18
	sm.rings = 4 if small else 10
	var arr := sm.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(vs.size()):
		var d := vs[i].normalized()
		var rad := 1.06
		for c: Array in cuts:      # slice the ball with planes, a little rounded where they meet
			var k := d.dot(c[0])
			if k > 0.05:
				rad = minf(rad, float(c[1]) / k)
		rad = lerpf(rad, 0.92, 0.14) * (1.0 + 0.07 * nz.get_noise_3dv(d * 1.4) + (0.0 if small else 0.03 * nz.get_noise_3dv(d * 5.0)))
		vs[i] = d * rad
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TANGENT] = null
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var ns := PackedVector3Array()
	ns.resize(vs.size())
	var by_pos := {}      # smooth across the ball's seam
	for i in range(0, idx.size(), 3):
		var fn := (vs[idx[i + 2]] - vs[idx[i]]).cross(vs[idx[i + 1]] - vs[idx[i]])
		for k in range(3):
			var pk := (vs[idx[i + k]] * 500.0).round()
			by_pos[pk] = by_pos.get(pk, Vector3.ZERO) + fn
	for i in range(vs.size()):
		ns[i] = (by_pos.get((vs[i] * 500.0).round(), vs[i]) as Vector3).normalized()
	arr[Mesh.ARRAY_NORMAL] = ns
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, rock_mat())
	_c[key] = m
	return m


## A broken lump of coal: a box with its corners knocked about, every face flat and sharp.
static func lump() -> Mesh:
	if _c.has("lump"):
		return _c["lump"]
	var r := RandomNumberGenerator.new()
	r.seed = 9560
	var q: Array[Vector3] = []
	for i in range(8):
		q.append(Vector3(1.0 if i & 1 else -1.0, 1.0 if i & 2 else -1.0, 1.0 if i & 4 else -1.0) * Vector3(r.randf_range(0.5, 1.0), r.randf_range(0.5, 1.0), r.randf_range(0.5, 1.0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		for t: Array in [[f[0], f[1], f[2]], [f[0], f[2], f[3]]]:
			var a: Vector3 = q[t[0]]
			var b: Vector3 = q[t[1]]
			var c: Vector3 = q[t[2]]
			var n := (c - a).cross(b - a).normalized()
			if n.dot(a + b + c) < 0.0:      # (clockwise seen from outside)
				n = -n
				var h := b
				b = c
				c = h
			for v: Vector3 in [a, b, c]:
				st.set_normal(n)
				st.set_uv(Vector2(v.x + v.y, v.z + v.y) * 0.4)
				st.add_vertex(v)
	st.generate_tangents()
	_c["lump"] = st.commit()
	return _c["lump"]


## A fallen log, one metre in radius and one long, along Y (an instance is scaled to its size).
static func fallen_log() -> Mesh:
	if _c.has("log"):
		return _c["log"]
	var r := RandomNumberGenerator.new()
	r.seed = 9600
	var st := _begin()
	var pts: Array = []
	var rad: Array = []
	for i in range(7):
		var t := i / 6.0
		pts.append(Vector3(sin(t * 5.0) * 0.08, t - 0.5, cos(t * 4.0) * 0.08))
		rad.append(lerpf(1.02, 0.82, t))
	_tube(st, pts, rad, 12, 2.0, 4.6, 0.06, r, true)
	var m := _finish(st, bark_mat("bark_oak", Color(0, 0, 0, 0), 0.0, true), null, true)
	_c["log"] = m
	return m


## What lies about under the trees: a few dead twigs and stones (one patch about a metre wide). `kind` 0-1.
static func debris(kind: int) -> Mesh:
	var key := "debris%d" % kind
	if _c.has(key):
		return _c[key]
	var r := RandomNumberGenerator.new()
	r.seed = 9800 + kind
	var st := _begin()
	if kind == 0:      # a dead branch with side twigs
		var a := Vector3(-0.8, 0.03, 0.0)
		var pts: Array = [a, Vector3(-0.3, 0.06, 0.08), Vector3(0.25, 0.05, 0.02), Vector3(0.85, 0.03, 0.18)]
		_tube(st, pts, [0.03, 0.026, 0.018, 0.006], 5, 1.0, 1.0, 0.0, r)
		for i in range(5):
			var from: Vector3 = (pts[1 + i % 2] as Vector3).lerp(pts[2 + i % 2], r.randf())
			var d := Vector3(r.randf_range(0.4, 1.0), r.randf_range(-0.02, 0.2), r.randf_range(-1.0, 1.0)).normalized()
			var ln := r.randf_range(0.2, 0.5)
			_tube(st, [from, from + d * ln * 0.5, from + d * ln + Vector3(0, -0.04, 0)], [0.012, 0.008, 0.003], 3, 1.0, 1.0, 0.0, r)
	else:      # loose sticks
		for i in range(6):
			var at := Vector3(r.randf_range(-0.6, 0.6), 0.015 + i * 0.004, r.randf_range(-0.6, 0.6))
			var y := r.randf() * TAU
			var d := Vector3(cos(y), r.randf_range(-0.04, 0.08), sin(y))
			var ln := r.randf_range(0.18, 0.5)
			_tube(st, [at - d * ln * 0.5, at + Vector3(0, 0.01, 0), at + d * ln * 0.5], [0.009, 0.011, 0.005], 3, 1.0, 1.0, 0.0, r)
	var m := _finish(st, bark_mat("bark_oak", Color(0, 0, 0, 0), 0.0, true), null, true)
	_c[key] = m
	return m


## Low plants on the forest floor: small ferns, laurel seedlings and dry weeds. `kind` 0-2.
static func plant(kind: int) -> Mesh:
	var key := "plant%d" % kind
	if _c.has(key):
		return _c[key]
	var r := RandomNumberGenerator.new()
	r.seed = 9900 + kind
	var st := _begin()
	var norm := func(q: Vector3) -> Vector3: return (Vector3(q.x, 0, q.z) * 0.3 + Vector3.UP).normalized()
	var many := 6 if kind == 0 else 4
	for i in range(many):
		var a := TAU * i / many + r.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		if kind == 0:
			var ln := r.randf_range(0.32, 0.5)
			_card(st, [Vector3.ZERO, d * ln * 0.45 + Vector3.UP * ln * 0.45, d * ln + Vector3.UP * ln * 0.32], side, ln * 0.5, 0.0, FROND, norm, 0.5, 1.0, 0.4)
		elif kind == 1:
			_card(st, [d * 0.02, d * r.randf_range(0.12, 0.3) + Vector3.UP * r.randf_range(0.3, 0.55)], side, 0.42, 0.0, LAUREL, norm, 0.45, 1.0, 0.3)
		else:
			_card(st, [d * 0.03 + Vector3.DOWN * 0.03, d * r.randf_range(0.05, 0.2) + Vector3.UP * r.randf_range(0.45, 0.85)], side, 0.36, 0.0, TWIGS, norm, 0.8, 1.0, 0.5)
	var m := _finish(st, leaf_mat())
	_c[key] = m
	return m


## A low, rotting stump, one metre in radius and one tall.
static func stump() -> Mesh:
	if _c.has("stump"):
		return _c["stump"]
	var r := RandomNumberGenerator.new()
	r.seed = 9700
	var st := _begin()
	_tube(st, [Vector3(0, -0.2, 0), Vector3(0, 0.12, 0), Vector3(0, 0.45, 0), Vector3(0.03, 0.96, 0.02)], [1.5, 1.2, 1.02, 0.94], 13, 2.0, 0.5, 0.07, r, true)
	for i in range(5):
		var a := TAU * (i + r.randf_range(-0.3, 0.3)) / 5.0
		var d := Vector3(cos(a), 0, sin(a))
		_tube(st, [d * 0.8 + Vector3(0, 0.35, 0), d * 1.6 + Vector3(0, 0.08, 0), d * 2.4 + Vector3(0, -0.1, 0)], [0.36, 0.24, 0.05], 6, 1.0, 0.5, 0.0, r)
	var m := _finish(st, bark_mat("bark_oak", Color(0, 0, 0, 0), 0.0, true), null, true)
	_c["stump"] = m
	return m
