extends RefCounted
## The gunsmith's kit: smooth, bevelled parts, steel that's worn bright at its edges, oiled walnut with real
## grain, and hands whose fingers wrap round whatever they hold. All built in code (nothing to download), once
## per `key` and then shared. gun_models.gd puts the weapons together from it.
## Guns point down -Z; parts are listed from the back (+Z) to the front (-Z).

const SC := preload("res://scripts/game/sculpt.gd")
const HARD := 0.80   # cos of the angle between two faces that makes a crisp edge (about 37 degrees)

static var _meshes := {}
static var _mats := {}


# ---------------------------------------------------------------- shapes
static func _sgnpow(v: float, p: float) -> float:
	return signf(v) * pow(absf(v), p)


## A straight part along the barrel: sections [z, y, half_width, half_height, (squareness)] from back to front.
## Squareness 2 is round, 6 a box with softened corners. Start and end with a zero-size section to close it;
## going back (+Z) again makes the inside of a hollow. Vertex colour r is wear (edges and corners).
static func loft(key: String, secs_in: Array, sides: int = 20, sq: float = 2.0) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	# long stretches get a ring just inside each end, so the wear on an edge stays a thin line
	var secs: Array = []
	for i in range(secs_in.size()):
		var a: Array = secs_in[i]
		var na := float(a[4]) if a.size() > 4 else sq
		var ra := [float(a[0]), float(a[1]), float(a[2]), float(a[3]), na]
		if i > 0:
			var p: Array = secs[secs.size() - 1]
			var dz := absf(ra[0] - p[0])
			if dz > 0.012:
				var k := 0.0035 / dz
				secs.append(_mix(p, ra, k))
				secs.append(_mix(p, ra, 1.0 - k))
		secs.append(ra)
	var cols := sides + 1
	var n := secs.size()
	var pos: Array = []   # rings of points
	var n2: Array = []    # rings of outward directions in the section's plane
	for s: Array in secs:
		var ring := PackedVector3Array()
		var dirs := PackedVector2Array()
		var e: float = 2.0 / s[4]
		for j in range(cols):
			var a := TAU * float(j % sides) / sides + PI / sides
			var c := cos(a)
			var d := sin(a)
			ring.append(Vector3(_sgnpow(c, e) * s[2], s[1] + _sgnpow(d, e) * s[3], s[0]))
			var w: float = maxf(s[2], 1e-4)
			var h: float = maxf(s[3], 1e-4)
			dirs.append(Vector2(_sgnpow(c, 2.0 - e) / w, _sgnpow(d, 2.0 - e) / h).normalized())
		pos.append(ring)
		n2.append(dirs)
	# each band's own normals, blended with the next band's unless the edge between them is crisp
	var bn: Array = []
	for i in range(n - 1):
		var r0 := PackedVector3Array()
		var r1 := PackedVector3Array()
		for j in range(cols):
			var t: Vector3 = pos[i + 1][j] - pos[i][j]
			for q in range(2):
				var d: Vector2 = n2[i + q][j]
				var v := Vector3(d.x * -t.z, d.y * -t.z, d.x * t.x + d.y * t.y)
				(r0 if q == 0 else r1).append(v.normalized() if v.length() > 1e-9 else Vector3(d.x, d.y, 0))
		bn.append([r0, r1])
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var cl := PackedColorArray()
	var idx := PackedInt32Array()
	var along := 0.0
	for i in range(n - 1):
		var base := vs.size()
		var step := Vector2(secs[i + 1][0] - secs[i][0], maxf(secs[i + 1][2], secs[i + 1][3]) - maxf(secs[i][2], secs[i][3])).length()
		for q in range(2):
			var s: Array = secs[i + q]
			var per := PI * (float(s[2]) + float(s[3]))
			var boxy := clampf((float(s[4]) - 3.0) / 3.0, 0.0, 1.0)
			for j in range(cols):
				var nv: Vector3 = bn[i][q][j]
				var other := Vector3.ZERO
				if q == 0 and i > 0:
					other = bn[i - 1][1][j]
				elif q == 1 and i < n - 2:
					other = bn[i + 1][0][j]
				var wear := 0.0
				if other != Vector3.ZERO:
					if nv.dot(other) > HARD:
						nv = (nv + other).normalized()
					else:
						wear = 1.0
				var d: Vector2 = n2[i + q][j]
				wear = maxf(wear, absf(d.x * d.y) * 2.0 * boxy)
				vs.append(pos[i + q][j])
				ns.append(nv)
				uv.append(Vector2(per * float(j) / sides, along + step * q))
				cl.append(Color(wear, 0, 0))
		along += step
		for j in range(sides):
			_quad(idx, vs, ns, base + j, base + j + 1, base + cols + j, base + cols + j + 1)
	return _commit(key, vs, ns, uv, cl, idx)


static func _mix(a: Array, b: Array, k: float) -> Array:
	var out: Array = []
	for i in range(a.size()):
		out.append(lerpf(a[i], b[i], k))
	return out


static func _quad(idx: PackedInt32Array, vs: PackedVector3Array, ns: PackedVector3Array, a: int, b: int, c: int, d: int) -> void:
	# Godot's front faces turn clockwise seen from outside
	for t: Array in [[a, b, c], [b, d, c]]:
		var fn := (vs[t[2]] - vs[t[0]]).cross(vs[t[1]] - vs[t[0]])
		if fn.length_squared() < 1e-18:
			continue
		if fn.dot(ns[t[0]] + ns[t[1]] + ns[t[2]]) >= 0.0:
			idx.append_array([t[0], t[1], t[2]])
		else:
			idx.append_array([t[0], t[2], t[1]])


static func _commit(key: String, vs: PackedVector3Array, ns: PackedVector3Array, uv: PackedVector2Array, cl: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = cl
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if key != "":
		_meshes[key] = m
	return m


## A curved part through the points `c`: radii `r` are Vector2(half-width along `wide`, half-depth). `sq` as in
## loft. Rounded ends. Vertex colour g marks `check` (chequering cut into the wood).
static func tube(key: String, c: Array, r: Array, wide: Vector3 = Vector3.RIGHT, sides: int = 12, steps: int = 4, sq: float = 2.0, check: float = 0.0) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var pts: Array = []
	var rad: Array = []
	var n := c.size()
	for i in range(n - 1):
		for s in range(steps):
			var k := float(s) / steps
			pts.append(SC._cr3(c[maxi(i - 1, 0)], c[i], c[i + 1], c[mini(i + 2, n - 1)], k))
			rad.append(SC._cr2(r[maxi(i - 1, 0)], r[i], r[i + 1], r[mini(i + 2, n - 1)], k).max(Vector2(0.0005, 0.0005)))
	pts.append(c[n - 1])
	rad.append(r[n - 1])
	var tan: Array = []
	for i in range(pts.size()):
		tan.append(((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized())
	var rings: Array = []
	var ends := [0.0, 0.55, 0.83, 0.96]
	var ln0 := minf(rad[0].x, rad[0].y)
	for k: float in ends:
		rings.append([pts[0] - tan[0] * sqrt(1.0 - k * k) * ln0, tan[0], rad[0] * k])
	for i in range(pts.size()):
		rings.append([pts[i], tan[i], rad[i]])
	var last := pts.size() - 1
	var ln1 := minf(rad[last].x, rad[last].y)
	for q in range(ends.size() - 1, -1, -1):
		var k: float = ends[q]
		rings.append([pts[last] + tan[last] * sqrt(1.0 - k * k) * ln1, tan[last], rad[last] * k])
	var cols := sides + 1
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var cl := PackedColorArray()
	var along := 0.0
	var e := 2.0 / sq
	for i in range(rings.size()):
		var tg: Vector3 = rings[i][1]
		var side := (wide - tg * tg.dot(wide)).normalized()
		var dep := tg.cross(side).normalized()
		var rr: Vector2 = rings[i][2]
		if i > 0:
			along += (rings[i][0] as Vector3).distance_to(rings[i - 1][0])
		var per := PI * (rr.x + rr.y)
		for j in range(cols):
			var a := TAU * float(j % sides) / sides
			vs.append((rings[i][0] as Vector3) + side * _sgnpow(cos(a), e) * rr.x + dep * _sgnpow(sin(a), e) * rr.y)
			uv.append(Vector2(per * float(j) / sides, along))
			cl.append(Color(0, check * smoothstep(0.55, 0.8, absf(cos(a))) * (1.0 if i > 5 and i < rings.size() - 6 else 0.0), 0))
	var ns := PackedVector3Array()
	ns.resize(vs.size())
	var nr := rings.size()
	for i in range(nr):
		for j in range(cols):
			var jj := j % sides
			var u := vs[i * cols + (jj + 1) % sides] - vs[i * cols + (jj - 1 + sides) % sides]
			var w := vs[mini(i + 1, nr - 1) * cols + jj] - vs[maxi(i - 1, 0) * cols + jj]
			var nv := u.cross(w)
			var out: Vector3 = vs[i * cols + jj] - (rings[i][0] as Vector3)
			if nv.length_squared() < 1e-16:
				nv = (rings[i][1] as Vector3) * (-1.0 if i < nr / 2 else 1.0)
			elif nv.dot(out) < 0.0:
				nv = -nv
			ns[i * cols + j] = nv.normalized()
	var idx := PackedInt32Array()
	for i in range(nr - 1):
		for j in range(sides):
			_quad(idx, vs, ns, i * cols + j, i * cols + j + 1, (i + 1) * cols + j, (i + 1) * cols + j + 1)
	return _commit(key, vs, ns, uv, cl, idx)


static func add(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## A bar with softened corners and bevelled ends from z0 (back) to z1 (front).
static func bar(parent: Node3D, key: String, z0: float, z1: float, y: float, hw: float, hh: float, mat: Material, sq: float = 7.0, bev: float = 0.002, sides: int = 20) -> MeshInstance3D:
	var b := minf(bev, minf(hw, hh) * 0.6)
	return add(parent, loft(key, [[z0, y, 0, 0], [z0, y, hw - b, hh - b], [z0 - b, y, hw, hh], [z1 + b, y, hw, hh], [z1, y, hw - b, hh - b], [z1, y, 0, 0]], sides, sq), mat)


## A turned part: a profile of [z, radius] from back to front, on the line x 0, height y.
static func turned(parent: Node3D, key: String, prof: Array, y: float, mat: Material, sides: int = 20) -> MeshInstance3D:
	var secs: Array = [[prof[0][0], y, 0, 0]]
	for p: Array in prof:
		secs.append([p[0], y, p[1], p[1]])
	secs.append([prof[prof.size() - 1][0], y, 0, 0])
	return add(parent, loft(key, secs, sides, 2.0), mat)


## A barrel: tapering from r0 to r1, with a crowned muzzle and a dark bore you can see into.
static func barrel(parent: Node3D, key: String, z0: float, z1: float, y: float, r0: float, r1: float, bore: float, mat: Material) -> void:
	turned(parent, key, [[z0, r0], [z0 - (z0 - z1) * 0.18, lerpf(r0, r1, 0.45)], [z1 + 0.002, r1], [z1, r1 - 0.0015],
		[z1, bore + 0.001], [z1 + 0.0015, bore], [z1 + 0.05, bore]], y, mat)
	turned(parent, key + "b", [[z1 + 0.03, bore * 0.99], [z1 + 0.028, bore * 0.99]], y, dark())


# ---------------------------------------------------------------- materials
const NOISE := """
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
vec3 bump(vec3 n, vec3 v, float h, float s) {
	vec3 dx = dFdx(v), dy = dFdy(v);
	vec3 r1 = cross(dy, n), r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - s * g);
}
"""


static func _noise() -> NoiseTexture2D:
	if _mats.has("_noise"):
		return _mats["_noise"]
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 0.02
	nz.fractal_octaves = 5
	nz.seed = 4
	var tx := NoiseTexture2D.new()
	tx.width = 256
	tx.height = 256
	tx.seamless = true
	tx.generate_mipmaps = true
	tx.noise = nz
	_mats["_noise"] = tx
	return tx


static func _shader(key: String, code: String) -> Shader:
	if not _mats.has("sh_" + key):
		var sh := Shader.new()
		sh.code = "shader_type spatial;\n" + NOISE + code
		_mats["sh_" + key] = sh
	return _mats["sh_" + key]


## Steel: `base` where the finish holds, `worn` bright metal along the edges, faint scratches and fingerprints.
static func steel(name: String, base: Color, worn: Color, rough: float = 0.34, wear: float = 1.0, metal: float = 0.75) -> ShaderMaterial:
	if _mats.has(name):
		return _mats[name]
	var m := ShaderMaterial.new()
	m.shader = _shader("steel", """
uniform vec3 base : source_color;
uniform vec3 worn : source_color;
uniform float rough = 0.35;
uniform float wear = 1.0;
uniform float metal = 0.75;
void fragment() {
	float n1 = texture(noise_tex, UV * 9.0).r;
	float n2 = texture(noise_tex, UV * vec2(60.0, 3.0) + 0.37).r;
	float n3 = texture(noise_tex, UV * 2.3 + 0.71).r;
	float w = smoothstep(0.93, 1.3, COLOR.r + (n1 - 0.42) * 0.95);
	w = clamp(w + smoothstep(0.68, 0.8, n2) * 0.18 + smoothstep(0.72, 0.85, n1) * 0.12, 0.0, 1.0) * wear;
	ALBEDO = mix(base * (0.8 + 0.4 * n3), worn, w);
	METALLIC = metal;
	SPECULAR = 0.6;
	ROUGHNESS = clamp(mix(rough + (n3 - 0.5) * 0.35, 0.38, w * 0.7), 0.08, 1.0);
}
""")
	m.set_shader_parameter("noise_tex", _noise())
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("worn", worn)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("metal", metal)
	_mats[name] = m
	return m


static func blued() -> ShaderMaterial:
	return steel("blued", Color(0.115, 0.125, 0.155), Color(0.5, 0.51, 0.53), 0.3, 1.0, 0.6)


static func parkerized() -> ShaderMaterial:
	return steel("park", Color(0.125, 0.13, 0.13), Color(0.4, 0.4, 0.41), 0.5, 0.8, 0.5)


static func bright() -> ShaderMaterial:
	return steel("bright", Color(0.5, 0.51, 0.53), Color(0.75, 0.76, 0.78), 0.28, 0.6, 0.65)


static func iron() -> ShaderMaterial:
	return steel("iron", Color(0.16, 0.15, 0.145), Color(0.5, 0.49, 0.48), 0.6, 0.9, 0.55)


static func brass() -> ShaderMaterial:
	return steel("brass", Color(0.5, 0.35, 0.13), Color(0.86, 0.66, 0.32), 0.33, 0.8, 0.75)


static func silver() -> ShaderMaterial:
	return steel("silver", Color(0.62, 0.62, 0.63), Color(0.92, 0.92, 0.93), 0.2, 0.8, 0.95)


## Oiled wood: long wavy grain, darker pores, a soft sheen, and chequering where the part says so.
static func timber(name: String, dark_c: Color, light_c: Color, rough: float = 0.5, along_y: bool = false) -> ShaderMaterial:
	if _mats.has(name):
		return _mats[name]
	var m := ShaderMaterial.new()
	m.shader = _shader("timber", """
uniform vec3 dark_c : source_color;
uniform vec3 light_c : source_color;
uniform float rough = 0.5;
uniform bool along_y = false;
varying vec3 op;
void vertex() { op = along_y ? VERTEX.xzy : VERTEX; }
void fragment() {
	float warp = texture(noise_tex, vec2(op.x * 3.0 + op.z * 1.1, op.y * 5.0)).r;
	float ring = sin((op.y * 260.0 + op.x * 90.0) + warp * 26.0) * 0.5 + 0.5;
	float pore = texture(noise_tex, vec2((op.y + op.x * 0.7) * 34.0, op.z * 1.6)).r;
	float fig = texture(noise_tex, vec2(op.z * 4.0, op.y * 2.0 + op.x)).r;
	float t = clamp(ring * 0.45 + pore * 0.55 + (fig - 0.5) * 0.5, 0.0, 1.0);
	vec3 col = mix(dark_c, light_c, smoothstep(0.15, 0.85, t));
	col *= 1.0 - 0.45 * smoothstep(0.42, 0.3, pore);
	float h = pore * 0.0006;
	float r = rough + (pore - 0.5) * 0.25;
	if (COLOR.g > 0.5) {
		vec2 q = vec2(op.z + op.y, op.z - op.y) * 520.0;
		float d = abs(sin(q.x)) * abs(sin(q.y));
		h += d * 0.0012;
		col *= 0.45 + 0.5 * d;
		r = 0.75;
	}
	NORMAL = bump(NORMAL, VERTEX, h, 1.0);
	ALBEDO = col;
	ROUGHNESS = clamp(r, 0.2, 1.0);
	SPECULAR = 0.32;
}
""")
	m.set_shader_parameter("noise_tex", _noise())
	m.set_shader_parameter("dark_c", dark_c)
	m.set_shader_parameter("light_c", light_c)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("along_y", along_y)
	_mats[name] = m
	return m


static func walnut(along_y: bool = false) -> ShaderMaterial:
	return timber("walnut%s" % along_y, Color(0.085, 0.04, 0.018), Color(0.33, 0.165, 0.07), 0.45, along_y)


static func ash(along_y: bool = false) -> ShaderMaterial:
	return timber("ash%s" % along_y, Color(0.25, 0.16, 0.08), Color(0.56, 0.41, 0.24), 0.68, along_y)


static func yew(along_y: bool = false) -> ShaderMaterial:
	return timber("yew%s" % along_y, Color(0.2, 0.08, 0.03), Color(0.5, 0.26, 0.11), 0.42, along_y)


## Skin, leather, wool and cloth: one fabric shader. mode 0 skin, 1 leather, 2 buffalo-plaid flannel, 3 knitted
## cuff, 4 canvas or rag.
static func fabric(name: String, mode: int, a: Color, b: Color, rough: float) -> ShaderMaterial:
	if _mats.has(name):
		return _mats[name]
	var m := ShaderMaterial.new()
	m.shader = _shader("fabric", """
uniform int mode = 0;
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
uniform float rough = 0.7;
void fragment() {
	float n1 = texture(noise_tex, UV * 14.0).r;
	float n2 = texture(noise_tex, UV * 55.0 + 0.3).r;
	float n3 = texture(noise_tex, UV * 4.0 + 0.6).r;
	vec3 c = col_a;
	float h = 0.0;
	float r = rough;
	if (mode == 0) {
		c = mix(col_a, col_b, clamp((n1 - 0.35) * 1.5, 0.0, 1.0));
		c *= 0.86 + 0.22 * n3;
		h = n2 * 0.00035 + n1 * 0.0003;
		r = rough + (n2 - 0.5) * 0.25;
	} else if (mode == 1) {
		c = mix(col_a, col_b, smoothstep(0.45, 0.8, n1 * 0.6 + n3 * 0.5));
		h = n2 * 0.0007 + n1 * 0.001;
		r = rough + (n1 - 0.5) * 0.4;
	} else if (mode == 2) {
		vec2 s = step(0.5, fract(UV * 19.0));
		c = mix(col_a, col_b, (s.x + s.y) * 0.5);
		float weave = sin(UV.x * 2600.0) * sin(UV.y * 2600.0);
		c *= 0.82 + 0.25 * n1 + weave * 0.05;
		h = n3 * 0.004 + n1 * 0.0012 + weave * 0.00012;
	} else if (mode == 3) {
		float rib = abs(sin(UV.x * 520.0));
		c = mix(col_a, col_b, rib) * (0.8 + 0.3 * n2);
		h = rib * 0.0016;
	} else {
		float wv = sin(UV.x * 1500.0) * sin(UV.y * 1500.0);
		c = mix(col_a, col_b, n1) * (0.85 + wv * 0.12);
		h = n1 * 0.0018 + wv * 0.0002;
	}
	NORMAL = bump(NORMAL, VERTEX, h, 1.0);
	ALBEDO = c;
	ROUGHNESS = clamp(r, 0.25, 1.0);
	SPECULAR = mode == 0 ? 0.35 : 0.25;
	if (mode == 0) { SSS_STRENGTH = 0.25; }
}
""")
	m.set_shader_parameter("noise_tex", _noise())
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("col_a", a)
	m.set_shader_parameter("col_b", b)
	m.set_shader_parameter("rough", rough)
	_mats[name] = m
	return m


static func skin() -> ShaderMaterial:
	return fabric("skin", 0, Color(0.6, 0.38, 0.28), Color(0.73, 0.5, 0.39), 0.62)


static func leather() -> ShaderMaterial:
	return fabric("leather", 1, Color(0.085, 0.055, 0.035), Color(0.24, 0.16, 0.1), 0.72)


static func flannel() -> ShaderMaterial:
	return fabric("flannel", 2, Color(0.36, 0.03, 0.025), Color(0.025, 0.02, 0.02), 0.95)


static func knit() -> ShaderMaterial:
	return fabric("knit", 3, Color(0.05, 0.05, 0.045), Color(0.15, 0.14, 0.12), 0.98)


static func rag(name: String = "rag", a: Color = Color(0.3, 0.25, 0.18), b: Color = Color(0.5, 0.43, 0.32)) -> ShaderMaterial:
	return fabric(name, 4, a, b, 0.98)


static func dark() -> StandardMaterial3D:
	return Mats.solid(Color(0.006, 0.006, 0.007), 1.0)


static func rubber() -> StandardMaterial3D:
	return Mats.solid(Color(0.035, 0.033, 0.032), 0.92)


# ---------------------------------------------------------------- hands
## A hand holding a handle. `center` is the middle of the grip inside the hand, `axis` runs along the handle
## toward the index finger, `palm` points from the handle to the palm; the fingers wrap from there. `rad` is the
## handle's half-size toward the palm (x) and toward the fingers (y). opts: left, elbow (which way the forearm
## goes), trigger (a point for the index fingertip), thumb ("wrap" or "up"), reach (finger length), key.
## Returns the hand; its "Arm" child is the sleeve (a friend's copy leaves that off).
static func hand(parent: Node3D, key: String, center: Vector3, axis: Vector3, palm: Vector3, rad: Vector2, opts: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "HandL" if bool(opts.get("left", false)) else "HandR"
	root.set_meta("hand", true)
	root.position = center   # so it can be moved on its own (a pump, a bolt, a fresh shell)
	parent.add_child(root)
	var y := axis.normalized()
	var p := (palm - y * y.dot(palm)).normalized()
	var f := y.cross(p) * (-1.0 if bool(opts.get("left", false)) else 1.0)
	var at := func(deg: float, up: float, out: float) -> Vector3:
		var a := deg_to_rad(deg)
		return p * cos(a) * (rad.x + out) + f * sin(a) * (rad.y + out) + y * up
	var mean := (rad.x + rad.y) * 0.5
	var sk := skin()
	var lt := leather()
	var ups := [0.029, 0.0098, -0.0095, -0.028]
	var lens := [0.078, 0.086, 0.08, 0.064]
	var rs := [0.0086, 0.009, 0.0086, 0.0075]
	for i in range(4):
		var u: float = ups[i]
		var r: float = rs[i]
		var pts: Array
		if i == 0 and opts.has("trigger"):
			var tip: Vector3 = (opts["trigger"] as Vector3) - center
			var kn: Vector3 = at.call(46.0, u, r)
			var mid := kn.lerp(tip, 0.55) + p * 0.011
			pts = [kn, kn.lerp(mid, 0.6) + p * 0.004, mid, tip + p * 0.004, tip - p * 0.009]
		else:
			var sweep := rad_to_deg(clampf(float(lens[i]) * float(opts.get("reach", 1.0)) / (mean + r), 1.2, 3.7))
			pts = [at.call(46.0, u, r + 0.001), at.call(46.0 + sweep * 0.42, u * 0.97, r + 0.002), at.call(46.0 + sweep * 0.72, u * 0.94, r + 0.001), at.call(46.0 + sweep, u * 0.92, r * 0.9)]
		var rr: Array = []
		for k in range(pts.size()):
			# a little fatter at each joint, slimmer between
			rr.append(Vector2.ONE * r * [1.02, 1.06, 0.98, 0.86, 0.8][k])
		add(root, tube("%s_f%d" % [key, i], pts, rr, y, 9, 3), sk)
		# the glove's cut-off finger: the first joint in leather, a rolled hem
		var g1: Vector3 = (pts[0] as Vector3).lerp(pts[1], 0.72)
		add(root, tube("%s_g%d" % [key, i], [pts[0], (pts[0] as Vector3).lerp(pts[1], 0.4) + (pts[1] - pts[0]).normalized() * 0.0, g1], [Vector2.ONE * r * 1.2, Vector2.ONE * r * 1.2, Vector2.ONE * r * 1.24], y, 9, 2), lt)
		# a fingernail
		var e: Vector3 = pts[pts.size() - 1]
		var dir := (e - (pts[pts.size() - 2] as Vector3)).normalized()
		var out := (e - y * e.dot(y)).normalized()
		out = (out - dir * out.dot(dir)).normalized()
		if out.length() > 0.5:
			var nail := Mats.ball(root, 0.0052, e + out * r * 0.62, _nail(), Vector3.ONE, 8)
			nail.basis = Basis(dir.cross(out).normalized(), out, dir.cross(out).normalized().cross(out)).scaled_local(Vector3(0.9, 0.35, 1.15))
	# the thumb, wrapping the other way at the top of the grip
	var th: Array
	if str(opts.get("thumb", "wrap")) == "up":
		th = [at.call(-38.0, 0.006, 0.013), at.call(-62.0, 0.03, 0.011), at.call(-78.0, 0.054, 0.01), at.call(-88.0, 0.072, 0.008)]
	else:
		var sw := rad_to_deg(clampf(0.062 / (mean + 0.01), 1.0, 2.6))
		th = [at.call(-38.0, 0.004, 0.013), at.call(-38.0 - sw * 0.42, 0.024, 0.012), at.call(-38.0 - sw * 0.75, 0.036, 0.0105), at.call(-38.0 - sw, 0.043, 0.009)]
	add(root, tube(key + "_th", th, [Vector2(0.0135, 0.0125), Vector2(0.0115, 0.011), Vector2(0.0108, 0.01), Vector2(0.0085, 0.0075)], y, 10, 3), sk)
	add(root, tube(key + "_tg", [th[0], (th[0] as Vector3).lerp(th[1], 0.75)], [Vector2(0.0155, 0.0148), Vector2(0.0138, 0.013)], y, 10, 2), lt)
	# the back of the hand and the wrist, in the glove
	var elbow: Vector3 = (opts.get("elbow", Vector3(0.25, -0.4, 0.9)) as Vector3).normalized()
	var wrist: Vector3 = (at.call(-72.0, -0.01, 0.024) as Vector3) + elbow * 0.028
	add(root, tube(key + "_pm", [wrist, at.call(-42.0, -0.003, 0.0155), at.call(4.0, 0.0, 0.0135), at.call(48.0, 0.0, 0.0092)],
		[Vector2(0.026, 0.021), Vector2(0.034, 0.018), Vector2(0.0395, 0.0145), Vector2(0.0385, 0.0105)], y, 16, 4, 2.5), lt)
	for i in range(4):   # knuckles under the leather
		Mats.ball(root, 0.0098, at.call(47.0, ups[i], 0.0125), lt, Vector3.ONE, 8)
	# the sleeve: a knitted cuff and a flannel arm
	var arm := Node3D.new()
	arm.name = "Arm"
	root.add_child(arm)
	var w2 := wrist + elbow * 0.012
	add(arm, tube(key + "_cf", [w2, w2 + elbow * 0.02, w2 + elbow * 0.045], [Vector2(0.031, 0.027), Vector2(0.034, 0.03), Vector2(0.033, 0.029)], y, 16, 2), knit())
	var a0 := w2 + elbow * 0.042
	add(arm, tube(key + "_sl", [a0, a0 + elbow * 0.05, a0 + elbow * 0.11 + Vector3(0, -0.004, 0), a0 + elbow * 0.2, a0 + elbow * 0.36],
		[Vector2(0.036, 0.033), Vector2(0.044, 0.041), Vector2(0.042, 0.039), Vector2(0.05, 0.047), Vector2(0.056, 0.054)], y, 18, 4), flannel())
	return root


static func _nail() -> StandardMaterial3D:
	return Mats.solid(Color(0.78, 0.6, 0.5), 0.35)
