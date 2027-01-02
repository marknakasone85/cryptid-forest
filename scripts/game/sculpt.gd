extends RefCounted
## Smooth, sculpted body parts for the creatures, built in code (nothing to download): a part is a tube
## through a few centre points whose cross-sections are ovals, smoothed between them and closed with
## rounded ends, so a deer's torso can be deep in the chest, tucked at the belly and round at the rump.
## Fur is drawn as shells: copies of a part pushed out a little at a time, each keeping only the bits of
## the hairs that reach that high (the classic fur trick, so it costs no textures).
## Shots are tested against the parts' real triangles (see ray), banded so only a few are tried.
## The monsters' faces, hands and bodies are finer still: sculpted in clay by tools/monsters/ (see baked()).
## Used through preload (a new class_name isn't known to exported or headless runs without an import).

static var _meshes := {}
static var _shells := {}
static var _mats := {}


## A tube through the centres `c` (Vector3, at least 2) with oval sections `r` (Vector2: half-width
## across the creature (x), half-depth the other way), one per centre. `sides` round it, `steps` between
## centres (Catmull-Rom smoothed), `caps` 1 rounds that end (0 = open, for parts that sink into another).
## The side axis starts as the creature's x (left-right), or its z for a tube running left-right, and
## is carried along the tube without twisting (parallel transport), so ovals stay upright and nothing
## pinches where the tube bends.
## UVs are in metres (round the tube, along it) so fur and skin detail are the same size everywhere.
## Built once per `key` and shared.
static func tube(key: String, c: Array, r: Array, sides: int = 14, steps: int = 4, caps: Vector2 = Vector2.ONE) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	# smooth path
	var pts: Array = []
	var rad: Array = []
	var n := c.size()
	for i in range(n - 1):
		var p0: Vector3 = c[maxi(i - 1, 0)]
		var p1: Vector3 = c[i]
		var p2: Vector3 = c[i + 1]
		var p3: Vector3 = c[mini(i + 2, n - 1)]
		var r0: Vector2 = r[maxi(i - 1, 0)]
		var r1: Vector2 = r[i]
		var r2: Vector2 = r[i + 1]
		var r3: Vector2 = r[mini(i + 2, n - 1)]
		for s in range(steps):
			var k := float(s) / steps
			pts.append(_cr3(p0, p1, p2, p3, k))
			rad.append(_cr2(r0, r1, r2, r3, k).max(Vector2(0.002, 0.002)))
	pts.append(c[n - 1])
	rad.append((r[n - 1] as Vector2).max(Vector2(0.002, 0.002)))
	# frames: side axis = x made square to the path (or z where the path runs along x)
	var tans: Array = []
	for i in range(pts.size()):
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		tans.append((b - a).normalized())
	# rounded ends: extra rings past each end, shrinking like the end of an egg
	var rings: Array = []   # [centre, tangent, Vector2 radius]
	var cap_k := [0.45, 0.7, 0.87, 0.97]
	if caps.x > 0.0:
		var e: Vector2 = rad[0]
		var t0: Vector3 = tans[0]
		var ln := minf(e.x, e.y) * 0.9
		rings.append([pts[0] - t0 * ln, t0, Vector2.ZERO])
		for ck: float in cap_k:
			rings.append([pts[0] - t0 * sqrt(1.0 - ck * ck) * ln, t0, e * ck])
	for i in range(pts.size()):
		rings.append([pts[i], tans[i], rad[i]])
	if caps.y > 0.0:
		var e: Vector2 = rad[rad.size() - 1]
		var tl: Vector3 = tans[tans.size() - 1]
		var pl: Vector3 = pts[pts.size() - 1]
		var ln := minf(e.x, e.y) * 0.9
		for q in range(cap_k.size() - 1, -1, -1):
			var ck: float = cap_k[q]
			rings.append([pl + tl * sqrt(1.0 - ck * ck) * ln, tl, e * ck])
		rings.append([pl + tl * ln, tl, Vector2.ZERO])
	# the grid of points
	var cols := sides + 1
	var grid := PackedVector3Array()
	var uvs := PackedVector2Array()
	var along := 0.0
	var side := Vector3.ZERO
	for i in range(rings.size()):
		var cen: Vector3 = rings[i][0]
		var tg: Vector3 = rings[i][1]
		var rr: Vector2 = rings[i][2]
		var next := side - tg * tg.dot(side)
		if i == 0 or next.length() < 1e-4:
			next = (Vector3.RIGHT - tg * tg.x) if absf(tg.x) < 0.7 else (Vector3.BACK - tg * tg.z)
		side = next.normalized()
		var depth := tg.cross(side).normalized()
		if i > 0:
			along += cen.distance_to(rings[i - 1][0])
		var per := PI * (3.0 * (rr.x + rr.y) - sqrt(maxf((3.0 * rr.x + rr.y) * (rr.x + 3.0 * rr.y), 0.0)))
		for j in range(cols):
			var a := TAU * float(j) / sides
			grid.append(cen + side * cos(a) * rr.x + depth * sin(a) * rr.y)
			uvs.append(Vector2(per * float(j) / sides, along))
	# normals from the neighbours (wrapping round), so the ends and every bulge shade smoothly
	var norms := PackedVector3Array()
	norms.resize(grid.size())
	var nr := rings.size()
	for i in range(nr):
		for j in range(cols):
			var jj := j % sides
			var pa := grid[i * cols + (jj + 1) % sides]
			var pb := grid[i * cols + (jj - 1 + sides) % sides]
			var pc := grid[mini(i + 1, nr - 1) * cols + jj]
			var pd := grid[maxi(i - 1, 0) * cols + jj]
			var nv := (pa - pb).cross(pc - pd)
			if nv.length() < 1e-9:   # a pole: straight out along the tube
				var tg: Vector3 = rings[i][1]
				nv = tg * (-1.0 if i == 0 else 1.0)
			norms[i * cols + j] = nv.normalized()
	# make sure they point out (the winding depends on the frame)
	var mid := nr / 2
	var probe := grid[mid * cols] - (rings[mid][0] as Vector3)
	if norms[mid * cols].dot(probe) < 0.0:
		for i in range(norms.size()):
			norms[i] = -norms[i]
	var idx := PackedInt32Array()
	for i in range(nr - 1):
		for j in range(sides):
			var a0 := i * cols + j
			var a1 := a0 + 1
			var b0 := a0 + cols
			var b1 := b0 + 1
			idx.append_array([a0, b0, a1, a1, b0, b1])
	# triangles must face out: check one against its normal and flip them all if not
	var t0 := grid[idx[0]]
	var fn := (grid[idx[2]] - t0).cross(grid[idx[1]] - t0)
	if fn.dot(norms[idx[0]] + norms[idx[1]] + norms[idx[2]]) < 0.0:
		for q in range(0, idx.size(), 3):
			var tmp := idx[q + 1]
			idx[q + 1] = idx[q + 2]
			idx[q + 2] = tmp
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = grid
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	# for shots: the triangles in bands (one ring to the next), each with a ball round it
	var tris := PackedVector3Array()
	var bands: Array = []
	for i in range(nr - 1):
		var lo := grid[i * cols]
		var bmin := lo
		var bmax := lo
		var first := tris.size() / 3
		for j in range(sides):
			for q in range(6):
				var v := grid[idx[(i * sides + j) * 6 + q]]
				tris.append(v)
				bmin = bmin.min(v)
				bmax = bmax.max(v)
		var cc := (bmin + bmax) * 0.5
		bands.append([cc, (bmax - bmin).length() * 0.5 + 0.001, first, sides * 2])
	m.set_meta("tris", tris)
	m.set_meta("bands", bands)
	var ab := m.get_aabb()
	m.set_meta("ball", [ab.get_center(), ab.size.length() * 0.5 + 0.001])
	m.set_meta("key", key)   # which part this is ("deer_neck", "cr_skirt"...), e.g. for where the witch was hit
	_meshes[key] = m
	return m


static func _cr3(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


static func _cr2(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


## Whether `m` is one of these sculpted parts (shots and the robot test them by their triangles).
static func is_sculpt(m: Mesh) -> bool:
	return m != null and m.has_meta("bands")


## Where the line lo + t ld (in the mesh's own space) first enters the part: {t, n} or {}.
static func ray(m: Mesh, lo: Vector3, ld: Vector3) -> Dictionary:
	var tris: PackedVector3Array = m.get_meta("tris")
	var ln := ld.length()
	if ln < 1e-9:
		return {}
	var dn := ld / ln
	var ball: Array = m.get_meta("ball")
	var bo := lo - (ball[0] as Vector3)
	var bal := bo.dot(dn)
	if bo.length_squared() - bal * bal > float(ball[1]) * float(ball[1]) or -bal + float(ball[1]) < 0.0:
		return {}   # the line misses this whole part
	var best_t := INF
	var best_n := Vector3.ZERO
	for b: Array in m.get_meta("bands"):
		var cc: Vector3 = b[0]
		var br: float = b[1]
		var oc := lo - cc
		var along := oc.dot(dn)
		if oc.length_squared() - along * along > br * br:
			continue
		if -along + br < 0.0:
			continue   # all of it behind
		var f: int = b[2]
		for q in range(f, f + int(b[3])):
			var a := tris[q * 3]
			var bb := tris[q * 3 + 1]
			var c := tris[q * 3 + 2]
			var hit: Variant = Geometry3D.ray_intersects_triangle(lo, dn, a, bb, c)
			if hit == null:
				continue
			var tt := ((hit as Vector3) - lo).dot(dn)
			if tt >= 0.0 and tt < best_t:
				best_t = tt
				best_n = (bb - a).cross(c - a)
	if best_t == INF:
		return {}
	if best_n.dot(dn) > 0.0:
		best_n = -best_n
	return {"t": best_t / ln, "n": best_n.normalized()}


## How far `p` (in the mesh's own space) is from the part's surface (the robot checks wounds sit on it).
static func gap(m: Mesh, p: Vector3) -> float:
	var tris: PackedVector3Array = m.get_meta("tris")
	var best := INF
	for b: Array in m.get_meta("bands"):
		if (p - (b[0] as Vector3)).length() - float(b[1]) > best:
			continue
		var f: int = b[2]
		for q in range(f, f + int(b[3])):
			var cp := _closest_on_tri(p, tris[q * 3], tris[q * 3 + 1], tris[q * 3 + 2])
			best = minf(best, cp.distance_to(p))
	return best


static func _closest_on_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var den := 1.0 / (va + vb + vc)
	return a + ab * (vb * den) + ac * (vc * den)


## A part sculpted in clay (tools/monsters/, kept in art/monsters/): the monsters' faces, hands, ribs. Its corners
## carry the colour, how wet the skin is, how long the fur grows there and where old blood goes, so it's drawn
## with baked_coat() or hide(). `mirror`: the same part for the other side of the body.
static func baked(key: String, mirror: bool = false) -> ArrayMesh:
	var k := key + ("~" if mirror else "")
	if _meshes.has(k):
		return _meshes[k]
	var m := load("res://art/monsters/%s.res" % key) as ArrayMesh
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if mirror:
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in range(v.size()):
			v[i].x = -v[i].x
			nn[i].x = -nn[i].x
		for q in range(0, idx.size(), 3):
			var tmp := idx[q + 1]
			idx[q + 1] = idx[q + 2]
			idx[q + 2] = tmp
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_COLOR] = a[Mesh.ARRAY_COLOR]
		arr[Mesh.ARRAY_TEX_UV] = a[Mesh.ARRAY_TEX_UV]
		arr[Mesh.ARRAY_INDEX] = idx
		m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_for_shots(m, v, idx, key)
	m.set_meta("baked", true)
	_meshes[k] = m
	return m


## For shots, as in tube(): neighbouring triangles in bunches, each with a ball round it.
static func _for_shots(m: ArrayMesh, v: PackedVector3Array, idx: PackedInt32Array, key: String) -> void:
	var tris := PackedVector3Array()
	tris.resize(idx.size())
	for i in range(idx.size()):
		tris[i] = v[idx[i]]
	var bands: Array = []
	var nt := idx.size() / 3
	for f in range(0, nt, 24):
		var cnt := mini(24, nt - f)
		var bmin := tris[f * 3]
		var bmax := bmin
		for q in range(f * 3, (f + cnt) * 3):
			bmin = bmin.min(tris[q])
			bmax = bmax.max(tris[q])
		bands.append([(bmin + bmax) * 0.5, (bmax - bmin).length() * 0.5 + 0.001, f, cnt])
	m.set_meta("tris", tris)
	m.set_meta("bands", bands)
	var ab := m.get_aabb()
	m.set_meta("ball", [ab.get_center(), ab.size.length() * 0.5 + 0.001])
	m.set_meta("key", key)


## A moth's wing (fore and hind in one), 1.85 m from the body out along `sx`, cupped a little, ragged and torn:
## its picture (art/monsters/moth_wing.res) says where there's wing at all.
static func moth_wing(sx: float) -> ArrayMesh:
	var key := "moth_wing%d" % int(sx)
	if _meshes.has(key):
		return _meshes[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var w := 9
	var d := 7
	for i in range(w + 1):
		for j in range(d + 1):
			var a := float(i) / w
			var b := float(j) / d
			v.append(Vector3(sx * a * 1.85, 0.16 * a * (1.0 - a) + 0.05 * sin(b * PI) - 0.08 * a * a + 0.018 * sin(b * 19.0) * a, 0.5 - b * 1.3))
			uv.append(Vector2(a, b))
			n.append(Vector3(sx * 0.12 * (a - 0.4), 1.0, 0.25 * cos(b * 19.0) * a).normalized())
			if i < w and j < d:
				var p := i * (d + 1) + j
				var q := p + d + 1
				idx.append_array([p, p + 1, q, q, p + 1, q + 1] if sx < 0.0 else [p, q, p + 1, q, q + 1, p + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_for_shots(m, v, idx, key)
	_meshes[key] = m
	return m


static func moth_wing_material() -> StandardMaterial3D:
	if _mats.has("_moth_wing"):
		return _mats["_moth_wing"]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://art/monsters/moth_wing.res")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	m.metallic_specular = 0.2
	m.backlight_enabled = true   # thin: the moon and headlights show dimly through
	m.backlight = Color(0.16, 0.09, 0.06)
	_mats["_moth_wing"] = m
	return m


## The skin of a clay part. d: len (longest fur, metres), density, droop, tint, bump (how leathery), clump.
## `shell`: the fur itself. A part with no fur at all just uses this with shell false.
static func baked_coat(d: Dictionary, shell: bool) -> ShaderMaterial:
	var key := "baked%s%s%d" % [str(d), str(shell), shell_count()]
	if _mats.has(key):
		return _mats[key]
	if not _mats.has("_baked"):
		RenderingServer.global_shader_parameter_add("old_blood", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 1.0 if Settings.blood else 0.0)
		var sh := Shader.new()
		sh.code = COAT_SHADER.replace("shader_type spatial;", "shader_type spatial;\n#define BAKED")
		_mats["_baked"] = sh
	var m := ShaderMaterial.new()
	m.shader = _mats["_baked"]
	m.set_shader_parameter("base_col", d.get("tint", Color.WHITE))
	m.set_shader_parameter("fur_len", float(d.get("len", 0.03)))
	m.set_shader_parameter("density", float(d.get("density", 260.0)))
	m.set_shader_parameter("droop", float(d.get("droop", 0.4)))
	m.set_shader_parameter("rough", float(d.get("rough", 0.95)))
	m.set_shader_parameter("clump", float(d.get("clump", 34.0)))
	m.set_shader_parameter("bump", float(d.get("bump", 0.5)))
	m.set_shader_parameter("grain", float(d.get("grain", 7.0)))
	m.set_shader_parameter("glow", float(d.get("glow", 0.0)))
	m.set_shader_parameter("detail", _noise_tex(true))
	m.set_shader_parameter("shell", 1.0 if shell else 0.0)
	m.set_shader_parameter("bare_ao", 0.5 if shell_count() > 0 else 0.88)
	_mats[key] = m
	return m


## Old blood on the monsters shows or not (the Blood setting).
static func show_blood(on: bool) -> void:
	if _mats.has("_baked"):
		RenderingServer.global_shader_parameter_set("old_blood", 1.0 if on else 0.0)


## An eyeball looking along +z: a dark pupil in a coloured iris, a bloodshot white. `kind`: "round", "slit" (a
## cat's or a snake's), "bar" (a goat's), "pin" (a tiny pupil) or "blind" (clouded over). The returned material's
## emission is the eye's own shine: the iris and the white glow, the pupil stays black.
static func eye_material(kind: String, iris: Color, white: Color) -> StandardMaterial3D:
	var key := "eye_%s_%s_%s" % [kind, iris.to_html(), white.to_html()]
	if not _mats.has(key):
		var n := 64
		var im := Image.create(n, n, true, Image.FORMAT_RGB8)
		var gl := Image.create(n, n, true, Image.FORMAT_RGB8)
		for y in range(n):
			for x in range(n):
				var p := Vector2(x + 0.5, y + 0.5) / n * 2.0 - Vector2.ONE
				var r := p.length()
				var an := p.angle()
				var streak := 0.8 + 0.25 * sin(an * 23.0 + sin(an * 7.0) * 2.0)
				var pupil := 0.0
				match kind:
					"slit":
						pupil = 1.0 - smoothstep(0.85, 1.15, Vector2(p.x / 0.13, p.y / 0.62).length())
					"bar":
						pupil = 1.0 - smoothstep(0.85, 1.15, maxf(absf(p.x) / 0.42, absf(p.y) / 0.13))
					"pin":
						pupil = 1.0 - smoothstep(0.09, 0.14, r)
					"blind":
						pupil = 0.35 * (1.0 - smoothstep(0.1, 0.3, r))
					"facet":   # an insect's: hundreds of little lenses and a small dark middle that seems to follow you
						pupil = 1.0 - smoothstep(0.1, 0.24, r)
						streak = 0.62 + 0.5 * maxf(0.0, sin(p.x * 44.0) * sin(p.y * 44.0 + p.x * 22.0))
					_:
						pupil = 1.0 - smoothstep(0.2, 0.26, r)
				var ir := 0.62 if kind != "pin" else 0.42
				if kind == "facet":
					ir = 0.97
				var in_iris := 1.0 - smoothstep(ir - 0.05, ir + 0.03, r)
				var c := iris * (streak * lerpf(1.15, 0.45, smoothstep(ir * 0.55, ir, r)))
				var vein := maxf(0.0, sin(an * 9.0 + r * 5.0 + sin(r * 21.0) * 0.6) - 0.72) * 3.0 * smoothstep(ir, 1.0, r)
				var w := white.lerp(Color(0.45, 0.05, 0.04), clampf(vein, 0.0, 0.85)) * lerpf(1.0, 0.45, smoothstep(0.75, 1.0, r))
				c = w.lerp(c, in_iris) * (1.0 - pupil)
				c.a = 1.0
				im.set_pixel(x, y, c)
				var g := (0.16 + 0.84 * in_iris * streak * lerpf(1.0, 0.35, smoothstep(ir * 0.6, ir, r))) * (1.0 - pupil)
				gl.set_pixel(x, y, Color(g, g, g))
		im.generate_mipmaps()
		gl.generate_mipmaps()
		_mats[key] = [ImageTexture.create_from_image(im), ImageTexture.create_from_image(gl)]
	var m := StandardMaterial3D.new()   # (each creature turns its own eyes up and down)
	m.albedo_texture = _mats[key][0]
	m.roughness = 0.04
	m.metallic_specular = 0.9
	m.emission_enabled = true
	m.emission = iris
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission_texture = _mats[key][1]
	return m


## The eyeball itself, 1 m across the radius, its picture laid on from the front.
static func eye_mesh() -> ArrayMesh:
	if _meshes.has("_eye"):
		return _meshes["_eye"]
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var rings := 6
	var sides := 12
	for i in range(rings + 1):
		var a := PI * 0.62 * i / rings
		for j in range(sides):
			var b := TAU * j / sides
			var p := Vector3(sin(a) * cos(b), sin(a) * sin(b), cos(a))
			v.append(p)
			uv.append(Vector2(0.5 + p.x * 0.5, 0.5 - p.y * 0.5) if a < PI * 0.5 else Vector2(0.5 + cos(b) * 0.5, 0.5 - sin(b) * 0.5))
	for i in range(rings):
		for j in range(sides):
			var p := i * sides + j
			var q := i * sides + (j + 1) % sides
			idx.append_array([p, q, p + sides, q, q + sides, p + sides])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes["_eye"] = m
	return m


## A part on `parent`: the mesh with its material, at `pos`, turned by `rot`.
static func part(parent: Node, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


## How many fur shells this computer draws: none on Low, more on Ultra.
static func shell_count() -> int:
	match Settings.quality:
		0:
			return 0
		1:
			return 9
	return 14


## Fur on a part: children drawing the shells, all of them up close and a few further off (where the
## hairs are smaller than a pixel anyway). `coat` is the fur material (see coat()).
const FUR_NEAR := 14.0
const FUR_FAR := 45.0


static func fur(mi: MeshInstance3D, coat: ShaderMaterial) -> MeshInstance3D:
	var layers := shell_count()
	if layers <= 0 or mi.mesh == null:
		return null
	var near := _fur_child(mi, coat, layers, 0.0, FUR_NEAR)
	var far := _fur_child(mi, coat, maxi(3, layers / 3), FUR_NEAR, FUR_FAR)
	if far:
		far.set_meta("far_fur", true)
	return near


static func _fur_child(mi: MeshInstance3D, coat: ShaderMaterial, layers: int, from: float, to: float) -> MeshInstance3D:
	var key := "%d_%d" % [mi.mesh.get_instance_id(), layers]
	if not _shells.has(key):
		_shells[key] = _shell_mesh(mi.mesh as ArrayMesh, layers)
	if _shells[key] == null:
		return null
	var f := MeshInstance3D.new()
	f.mesh = _shells[key]
	f.material_override = coat
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.visibility_range_begin = from
	f.visibility_range_end = to
	f.extra_cull_margin = float(coat.get_shader_parameter("fur_len")) * 1.6   # the hairs reach past the skin's box
	f.set_meta("fur", true)
	f.name = "Fur"
	mi.add_child(f)
	return f


static func _shell_mesh(src: ArrayMesh, layers: int) -> ArrayMesh:
	var a := src.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var cols := PackedColorArray()
	if src.has_meta("baked"):   # only where fur grows
		var some := PackedInt32Array()
		for q in range(0, idx.size(), 3):
			if uv[idx[q]].x + uv[idx[q + 1]].x + uv[idx[q + 2]].x > 0.12:
				some.append_array([idx[q], idx[q + 1], idx[q + 2]])
		var to := {}
		var v2 := PackedVector3Array()
		var n2 := PackedVector3Array()
		var u2 := PackedVector2Array()
		var c2 := PackedColorArray()
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for q in range(some.size()):
			var i := some[q]
			if not to.has(i):
				to[i] = v2.size()
				v2.append(v[i])
				n2.append(nn[i])
				u2.append(uv[i])
				c2.append(col[i])
			some[q] = to[i]
		if some.is_empty():
			return null
		v = v2
		nn = n2
		uv = u2
		idx = some
		for s in range(layers):
			cols.append_array(c2)
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var ou := PackedVector2Array()
	var ou2 := PackedVector2Array()
	var oi := PackedInt32Array()
	var nv := v.size()
	for s in range(layers):
		var h := float(s + 1) / layers
		ov.append_array(v)
		on.append_array(nn)
		ou.append_array(uv)
		for i in range(nv):
			ou2.append(Vector2(h, 0.0))
		for i in idx:
			oi.append(i + s * nv)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = ov
	arr[Mesh.ARRAY_NORMAL] = on
	arr[Mesh.ARRAY_TEX_UV] = ou
	arr[Mesh.ARRAY_TEX_UV2] = ou2
	if not cols.is_empty():
		arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = oi
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


const COAT_SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform vec3 base_col : source_color = vec3(0.4, 0.3, 0.2);
uniform vec3 back_col : source_color = vec3(0.4, 0.3, 0.2);
uniform vec3 belly_col : source_color = vec3(0.4, 0.3, 0.2);
uniform float fur_len = 0.03;
uniform float density = 260.0;
uniform float droop = 0.4;
uniform float spots = 0.0;
uniform float shell = 1.0;
uniform float rough = 0.95;
uniform float bare_ao = 0.5;   // the skin under the fur close up: dark like the roots (no fur drawn: lighter)
uniform vec3 blood_col : source_color = vec3(0.3, 0.01, 0.01);
uniform int wound_n = 0;
uniform vec4 wounds[8];
uniform vec4 runs[8];
varying float h;
varying vec3 mp;
varying vec3 mn;
#ifdef BAKED
global uniform float old_blood;
uniform sampler2D detail : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float clump = 34.0;    // tufts to the metre
uniform float bump = 0.5;
uniform float grain = 7.0;     // the skin's leathery pattern: repeats to the metre
uniform float glow = 0.0;
varying vec4 vc;               // the clay's own colour (and roughness)
varying vec2 vf;               // how long the fur is here, old blood
#endif

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// how close this point is to a wound (1 at the wound, 0 well away), and to the blood running down from it
float wound_k(vec3 p, float grow) {
	float k = 0.0;
	for (int i = 0; i < wound_n; i++) {
		vec3 a = wounds[i].xyz;
		float r = wounds[i].w;
		vec3 b = a + runs[i].xyz;
		vec3 ab = b - a;
		float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
		float d = min(distance(p, a), distance(p, a + ab * t) + r * 0.6);
		d *= 0.75 + 0.5 * vnoise(p.xy * 60.0 + p.z * 37.0);   // a ragged edge, not a ring
		k = max(k, 1.0 - smoothstep(r * grow, r * grow * 2.2, d));
	}
	return k;
}
void vertex() {
	h = UV2.x * shell;
	mp = VERTEX;
	mn = NORMAL;
#ifdef BAKED
	vc = COLOR;
	vf = UV;
#endif
	if (shell > 0.5) {
#ifdef BAKED
		float L = fur_len * UV.x * (0.75 + 0.5 * vnoise(VERTEX.xy * 9.0 + VERTEX.z * 7.0));
#else
		float L = fur_len * (0.8 + 0.4 * vnoise(UV * 9.0));
#endif
		L *= 1.0 - 0.75 * wound_k(VERTEX, 1.4);   // wet fur lies flat
		vec3 g = normalize((inverse(MODEL_MATRIX) * vec4(0.0, -1.0, 0.0, 0.0)).xyz);
		vec3 wind = vec3(sin(TIME * 2.3 + VERTEX.y * 9.0), 0.0, cos(TIME * 1.9 + VERTEX.x * 7.0)) * 0.12;
		VERTEX += NORMAL * L * h + (g * droop + wind) * L * h * h;
	}
}
void fragment() {
#ifdef BAKED
	// laid on from whichever side the skin faces
	vec3 an = abs(normalize(mn));
	int ax = an.y > an.x && an.y > an.z ? 1 : (an.x > an.z ? 0 : 2);
	vec2 q = ax == 1 ? mp.xz : (ax == 0 ? mp.zy : mp.xy);
	vec3 c = pow(vc.rgb, vec3(2.2)) * base_col;
	float bare = 1.0 - smoothstep(0.04, 0.3, vf.x);
	float gore = old_blood * smoothstep(0.42, 0.72, vf.y * 0.62 + 0.3 * vnoise(vec2(q.x * 120.0, q.y * 30.0)) + 0.2 * vnoise(q * 210.0));   // dried, in runs and flecks
	float wet = wound_n > 0 ? wound_k(mp, 1.0) : 0.0;
	float ao = 1.0;
	float r_ = mix(rough, vc.a, bare);
	if (shell > 0.5) {
		if (wound_n > 0 && wound_k(mp, 0.55) > 0.9) discard;
		// hairs lean together into tufts, more towards their ends
		vec2 tc = (floor(q * clump) + 0.5 + (vec2(hash(floor(q * clump)), hash(floor(q * clump) + 5.3)) - 0.5) * 0.7) / clump;
		float lean = 0.62 * h * h * (0.55 + 0.45 * vf.x);
		// further off the hairs get thicker and fewer, so each stays a pixel or two wide: no shimmer, no bands
		float lod = max(0.0, ceil(log2(length(fwidth(q * density)) * 1.5)));
		vec2 g = (tc + (q - tc) / (1.0 - lean)) * density / exp2(lod);
		vec2 cell = floor(g);
		float rnd = hash(cell + lod * 13.0);
		float strand = mix(0.35, 1.0, rnd);
		if (vf.x < 0.03) discard;
		float rad = 0.55 * (1.0 - h / strand);
		if (h > strand || length(fract(g) - 0.5) > rad + 0.06) discard;
		ao = mix(0.28, 1.1, h);
		c *= 0.8 + 0.4 * rnd;
		c *= 0.8 + 0.4 * hash(floor(q * clump));
	} else {
		float far = smoothstep(12.0, 45.0, length(VERTEX));
		ao = mix(mix(bare_ao, 0.85, far), 1.0, bare);
		vec3 d = texture(detail, q * grain).rgb * 2.0 - 1.0;
		vec3 t = ax == 1 ? vec3(d.x, 0.0, d.y) : (ax == 0 ? vec3(0.0, d.y, d.x) : vec3(d.x, d.y, 0.0));
		NORMAL = normalize(NORMAL - (VIEW_MATRIX * MODEL_MATRIX * vec4(t, 0.0)).xyz * bump * bare);
		c *= 0.82 + 0.36 * vnoise(q * 60.0) * bare + 0.18 * (1.0 - bare);
	}
	c = mix(c * ao, vec3(0.0125, 0.0014, 0.0009) * (0.6 + 0.4 * h), gore * 0.9);
	ALBEDO = mix(c, blood_col * (0.35 + 0.35 * h), wet * 0.92);
	ROUGHNESS = mix(mix(r_, 0.66, gore), 0.4, wet);
	SPECULAR = mix(mix(0.2, mix(0.5, 0.08, smoothstep(0.45, 0.9, vc.a)), bare), 0.5, max(gore * 0.4, wet));
	BACKLIGHT = c * 0.1 * h;
	EMISSION = c * glow;
#else
	// the coat: darker along the back, lighter underneath, a little patchy, maybe spotted
	float up = mn.y;
	vec3 c = mix(base_col, back_col, smoothstep(0.35, 0.9, up));
	c = mix(c, belly_col, smoothstep(-0.25, -0.75, up));
	float patch = vnoise(UV * 5.0);
	c *= 0.86 + 0.28 * patch;
	if (spots > 0.0) {
		vec2 g = UV * 16.0;
		vec2 f = fract(g) - 0.5 + (vec2(hash(floor(g)), hash(floor(g) + 7.0)) - 0.5) * 0.5;
		c *= 1.0 - spots * (1.0 - smoothstep(0.12, 0.22, length(f))) * step(0.35, hash(floor(g) + 3.0));
	}
	float wet = wound_n > 0 ? wound_k(mp, 1.0) : 0.0;
	float rnd = 0.5;
	float ao = 1.0;
	if (shell > 0.5) {
		if (wound_n > 0 && wound_k(mp, 0.55) > 0.9) discard;   // the hole itself shows through
		vec2 g = UV * density;
		vec2 cell = floor(g);
		vec2 f = fract(g) - 0.5;
		rnd = hash(cell);
		float strand = mix(0.4, 1.0, rnd);
		float aa = length(fwidth(g));
		if (aa > 0.9) {
			if (h > 0.62 + 0.25 * (rnd - 0.5)) discard;   // far off: a soft fuzz, no shimmer
		} else {
			float rad = 0.5 * (1.0 - h / strand);
			if (h > strand || length(f) > rad + 0.05) discard;
		}
		ao = mix(0.45, 1.05, h);
		c *= 0.88 + 0.24 * rnd;
	} else {
		// the skin under the fur: dark like the roots close up, the coat's own colour far off
		float far = smoothstep(12.0, 45.0, length(VERTEX));
		ao = mix(bare_ao, 0.85, far);
	}
	ALBEDO = mix(c * ao, blood_col * (0.35 + 0.35 * h), wet * 0.92);
	ROUGHNESS = mix(rough, 0.4, wet);
	SPECULAR = mix(0.25, 0.45, wet);
	BACKLIGHT = c * 0.12 * h;
#endif
}
"""


## A fur coat (used for both the skin under it, `shell` 0, and the shells). Shared per look.
## d: base, back, belly (Colors), len (metres), density (hairs per metre), droop, spots, rough.
static func coat(d: Dictionary, shell: bool) -> ShaderMaterial:
	var key := "%s%s%d" % [str(d), str(shell), shell_count()]
	if _mats.has(key):
		return _mats[key]
	if not _mats.has("_shader"):
		var sh := Shader.new()
		sh.code = COAT_SHADER
		_mats["_shader"] = sh
	var m := ShaderMaterial.new()
	m.shader = _mats["_shader"]
	var base: Color = d.get("base", Color(0.4, 0.3, 0.2))
	m.set_shader_parameter("base_col", base)
	m.set_shader_parameter("back_col", d.get("back", base))
	m.set_shader_parameter("belly_col", d.get("belly", base))
	m.set_shader_parameter("fur_len", float(d.get("len", 0.03)))
	m.set_shader_parameter("density", float(d.get("density", 260.0)))
	m.set_shader_parameter("droop", float(d.get("droop", 0.4)))
	m.set_shader_parameter("spots", float(d.get("spots", 0.0)))
	m.set_shader_parameter("rough", float(d.get("rough", 0.95)))
	m.set_shader_parameter("shell", 1.0 if shell else 0.0)
	m.set_shader_parameter("bare_ao", 0.5 if shell_count() > 0 else 0.88)
	_mats[key] = m
	return m


## Bare skin with a fine wrinkled, mottled surface (wendigo, the visitors, the chupacabra, faces, hands).
static func skin(col: Color, rough: float = 0.75, bump: float = 0.6, sss: float = 0.0, glow: float = 0.0) -> StandardMaterial3D:
	var key := "skin%s_%.2f_%.2f_%.2f_%.2f" % [col.to_html(), rough, bump, sss, glow]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = _noise_tex(false)
	m.roughness = rough
	if bump > 0.0:
		m.normal_enabled = true
		m.normal_texture = _noise_tex(true)
		m.normal_scale = bump
	m.uv1_scale = Vector3(6.0, 6.0, 1.0)
	if sss > 0.0:
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_strength = sss
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	_mats[key] = m
	return m


static func _noise_tex(normal: bool) -> NoiseTexture2D:
	var key := "_noise%s" % str(normal)
	if _mats.has(key):
		return _mats[key]
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_CELLULAR if normal else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = 0.06 if normal else 0.03
	nz.fractal_octaves = 3
	nz.seed = 17
	var tx := NoiseTexture2D.new()
	tx.width = 256
	tx.height = 256
	tx.seamless = true
	tx.noise = nz
	if normal:
		tx.as_normal_map = true
		tx.bump_strength = 3.0
	else:
		var g := Gradient.new()
		g.set_color(0, Color(0.78, 0.78, 0.78))
		g.set_color(1, Color(1.08, 1.06, 1.04))
		tx.color_ramp = g
	_mats[key] = tx
	return tx
