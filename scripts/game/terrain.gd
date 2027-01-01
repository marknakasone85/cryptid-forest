class_name Terrain
extends RefCounted
## Appalachian-style heightmap: a river valley running between long forested ridges that climb into
## mountains, with hollows, a meandering creek, flattened pads for the town and cabins, and steep
## walls at the map edge. Deterministic from the seed so every player builds the same world.

const SIZE := 560.0
const RES := 2.0
const WATER := 0.0
const RIVER_W := 7.0
const VALLEY_ANGLE := 0.6

var n := 0
var heights := PackedFloat32Array()
var ridge := FastNoiseLite.new()
var hills := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var pads: Array = []    # [Vector2 center, radius, height, falloff]
var roads: Array = []   # [Vector2 a, Vector2 b, half width]
var phase := 0.0
var rail_bed := PackedFloat32Array()   # track bed height every RAIL_STEP m along the valley (empty = no railway)
var _ca := 0.0
var _sa := 0.0
## Which valley: "hollow" (Hollow Creek, Part 1 and Cryptid Forest 2's first chapters) or "cinder" (Cinder Gap,
## over the mountain: the rest of Cryptid Forest 2). Set with set_profile() before anything is planned.
var profile := "hollow"
var rv0 := RAIL_V0                 # the railway's ends along the valley (Cinder Gap's runs much further)
var rv1 := RAIL_V1
var station_v := RAIL_STATION_V    # the middle of the flat station yard

# Cinder Gap: the whole valley sits higher, so Sinking Creek runs at the bottom of a deep gorge (the water stays
# at WATER). The creek runs into the hill and vanishes at SINK_V; the railway crosses the gorge on the old
# trestle near GORGE_V, from the west side (the station) to the east side (on to the far tunnel and home).
const CINDER_LIFT := 22.0
const SINK_V := -150.0
const GORGE_V := -60.0
const GORGE_IN := 3.6              # the gorge floor's half width (water)...
const GORGE_OUT := 13.0            # ...and how far out its walls reach the rim


func set_profile(p: String) -> void:
	profile = p
	if p == "cinder":
		rv0 = -300.0
		rv1 = 326.0
		station_v = 60.0


func cinder() -> bool:
	return profile == "cinder"


func _init(seed_value: int) -> void:
	ridge.seed = seed_value
	ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridge.frequency = 0.0055
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 4
	hills.seed = seed_value + 11
	hills.frequency = 0.011
	hills.fractal_octaves = 3
	detail.seed = seed_value + 23
	detail.frequency = 0.07
	detail.fractal_octaves = 2
	phase = float(seed_value % 1000) * 0.01
	_ca = cos(VALLEY_ANGLE)
	_sa = sin(VALLEY_ANGLE)
	n = int(SIZE / RES) + 1


# u runs across the valley, v along it.
func to_uv(x: float, z: float) -> Vector2:
	return Vector2(x * _ca + z * _sa, -x * _sa + z * _ca)


func from_uv(u: float, v: float) -> Vector3:
	return Vector3(u * _ca - v * _sa, 0.0, u * _sa + v * _ca)


func river_u(v: float) -> float:
	return 14.0 * sin(v / 63.0 + phase) + 8.0 * sin(v / 27.0 + 1.3 + phase)


# ------------------------------------------------------------ the old Big Laurel railway
# One track along the west side of the valley floor, from the station (v ~ 20-95) up the valley to a
# tunnel in the mountain wall at the far end. It follows the valley's middle line, so it never meets the
# river, and its bed is a smoothed, gently graded strip cut and filled into the ground.
const RAIL_V0 := 20.0
const RAIL_V1 := 326.0
const RAIL_HALF := 3.2
const RAIL_FALL := 8.0
const RAIL_STEP := 4.0
const RAIL_TOP := 0.45            # rail top above the bed
const RAIL_STATION_V := 62.0      # middle of the flat station yard


func rail_u(v: float) -> float:
	var w := river_u(v) * 0.5 - 26.0
	if profile == "cinder":   # over the trestle to the east side
		return lerpf(w, river_u(v) * 0.5 + 26.0, smoothstep(GORGE_V + 16.0, GORGE_V - 16.0, v))
	return w


## Work out the bed's height profile. Call after the layout is planned and before compute().
func plan_rail() -> void:
	var raw: Array[float] = []
	var count := int((rv1 - rv0) / RAIL_STEP) + 2
	for i in range(count):
		var v := rv0 + i * RAIL_STEP
		var vv := clampf(v, -282.0, 282.0)  # the last stretch is cut level into the mountain wall
		var p := from_uv(rail_u(vv), vv)
		raw.append(maxf(raw_height(p.x, p.z), 2.6))
	# the station yard is dead level
	var yard := raw[int((station_v - rv0) / RAIL_STEP)]
	for i in range(count):
		var v := rv0 + i * RAIL_STEP
		if profile == "cinder":
			raw[i] = lerpf(yard, raw[i], smoothstep(36.0, 44.0, absf(v - station_v)))
		elif v < 100.0:
			raw[i] = lerpf(yard, raw[i], smoothstep(92.0, 100.0, v))
	# smooth (moving average over about 40 m), then limit the grade to 2.5 %
	var sm: Array[float] = []
	for i in range(count):
		var acc := 0.0
		var wsum := 0.0
		for k in range(-5, 6):
			var j := clampi(i + k, 0, count - 1)
			acc += raw[j]
			wsum += 1.0
		sm.append(acc / wsum)
	for i in range(count):
		var v := rv0 + i * RAIL_STEP
		if (absf(v - station_v) < 34.0) if profile == "cinder" else (v < 96.0):
			sm[i] = yard
	var g := 0.025 * RAIL_STEP
	for i in range(1, count):
		sm[i] = clampf(sm[i], sm[i - 1] - g, sm[i - 1] + g)
	for i in range(count - 2, -1, -1):
		sm[i] = clampf(sm[i], sm[i + 1] - g, sm[i + 1] + g)
	rail_bed.resize(count)
	for i in range(count):
		rail_bed[i] = sm[i]


func rail_bed_at(v: float) -> float:
	if rail_bed.is_empty():
		return 0.0
	var f := clampf((v - rv0) / RAIL_STEP, 0.0, rail_bed.size() - 1.001)
	var i := int(f)
	return lerpf(rail_bed[i], rail_bed[i + 1], f - i)


## World position of the rail top (track centre line) at distance v along the valley.
func rail_point(v: float) -> Vector3:
	var p := from_uv(rail_u(v), v)
	p.y = rail_bed_at(v) + RAIL_TOP
	return p


## Distance from the track centre line (counting past either end).
func rail_dist(x: float, z: float) -> float:
	if rail_bed.is_empty():
		return INF
	var uv := to_uv(x, z)
	var du := absf(uv.x - rail_u(uv.y))
	var dv := maxf(rv0 - uv.y, uv.y - rv1)
	return Vector2(du, dv).length() if dv > 0.0 else du


func rail_mask(x: float, z: float) -> float:
	return 1.0 - smoothstep(RAIL_HALF * 0.6, RAIL_HALF, rail_dist(x, z))


func river_dist(x: float, z: float) -> float:
	var uv := to_uv(x, z)
	var du := absf(uv.x - river_u(uv.y))
	if profile == "cinder" and uv.y < SINK_V:   # Sinking Creek ends in the hill: the gorge's end is round
		return Vector2(du, SINK_V - uv.y).length()
	return du


## Point on the river centre line at distance v along the valley.
func river_point(v: float) -> Vector3:
	return from_uv(river_u(v), v)


func raw_height(x: float, z: float) -> float:
	var uv := to_uv(x, z)
	var au := absf(uv.x - river_u(uv.y) * 0.5)
	var valley := pow(smoothstep(26.0, 245.0, au), 1.25) * 80.0
	var r := ridge.get_noise_2d(x, z) * 0.5 + 0.5
	var mountains := r * 28.0 * smoothstep(15.0, 110.0, au)
	var hl := hills.get_noise_2d(x, z) * 7.0 * smoothstep(5.0, 60.0, au)
	# side hollows cut down into the ridges
	var hollow := (1.0 - absf(hills.get_noise_2d(uv.y * 0.6 + 400.0, au * 0.15))) * 14.0 * smoothstep(40.0, 120.0, au)
	var h := 3.4 + valley + mountains + hl - hollow * 0.6 + detail.get_noise_2d(x, z) * 0.6
	h += _edge_rise(x, z)
	if profile == "cinder":
		h += CINDER_LIFT
	return h


## The steep wall round the edge of the map (part of the natural ground).
func _edge_rise(x: float, z: float) -> float:
	return 75.0 * smoothstep(SIZE * 0.5 - 48.0, SIZE * 0.5 - 4.0, maxf(absf(x), absf(z)))


## Flat areas never lower the edge wall: near the edge, keep at least the natural ground.
func _edge_wall(x: float, z: float, h: float) -> float:
	return raw_height(x, z) if _edge_rise(x, z) > 0.0 else h


func height(x: float, z: float) -> float:
	var h := raw_height(x, z)
	var p2 := Vector2(x, z)
	# Flat areas (town, camp, cabins...). Outside the flat part the ground may climb or drop away from it
	# at no more than 35 degrees: the old fixed-width blend made 50-75 degree banks round hillside areas,
	# and kids walking straight at the yellow light slid back down them.
	for p in pads:
		var c: Vector2 = p[0]
		var dd := p2.distance_to(c)
		var r: float = p[1]
		var ph: float = p[2]
		var reach: float = p[4]
		if dd < r:
			h = ph
		elif dd < r + reach:   # only nearby: fades back to the natural ground 25-40 m out (a small place: sooner)
			var lim := (dd - r) * 0.7
			h = lerpf(clampf(h, ph - lim, ph + lim), h, smoothstep(r + reach * 0.625, r + reach, dd))
	h = maxf(h, _edge_wall(x, z, h))
	var rd := river_dist(x, z)
	if not rail_bed.is_empty():
		var tr := rail_dist(x, z)
		# (Cinder Gap: no embankment across the gorge: the trestle carries the line over it)
		if tr < RAIL_HALF + RAIL_FALL and not (profile == "cinder" and rd < GORGE_OUT + 3.0):
			var v := clampf(to_uv(x, z).y, rv0, rv1)
			h = lerpf(h, rail_bed_at(v), 1.0 - smoothstep(RAIL_HALF, RAIL_HALF + RAIL_FALL, tr))
	if profile == "cinder":   # the gorge: steep rock walls down to the creek
		h = lerpf(h, WATER - 1.15, 1.0 - smoothstep(GORGE_IN, GORGE_OUT, rd))
	else:
		h = lerpf(h, WATER - 1.15, 1.0 - smoothstep(RIVER_W * 0.5, RIVER_W * 1.8, rd))
	# graded paths (the footbridge's approaches): cut and filled to a straight, gentle slope
	for r in ramps:
		var ra: Vector2 = r[0]
		var ab: Vector2 = r[1] - ra
		var t := clampf((p2 - ra).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var dd := p2.distance_to(ra + ab * t)
		var hw: float = r[4]
		var f: float = r[5]
		if dd < hw + f:
			h = lerpf(h, lerpf(float(r[2]), float(r[3]), t), 1.0 - smoothstep(hw, hw + f, dd))
	# graded paths round bends: the height comes from the nearest stretch, so the climb stays steady through
	# each bend (two separate ramps would leave a flat landing there with a steep step just before it)
	for pth in paths:
		if not (pth[3] as Rect2).has_point(p2):
			continue   # (nowhere near it)
		var pts: PackedVector3Array = pth[0]
		var best := INF
		var ph := 0.0
		for i in range(pts.size() - 1):
			var pa := Vector2(pts[i].x, pts[i].z)
			var pab := Vector2(pts[i + 1].x, pts[i + 1].z) - pa
			var pt := clampf((p2 - pa).dot(pab) / maxf(pab.length_squared(), 0.001), 0.0, 1.0)
			var pd := p2.distance_to(pa + pab * pt)
			if pd < best:
				best = pd
				ph = lerpf(pts[i].y, pts[i + 1].y, pt)
		var phw: float = pth[1]
		var pf: float = pth[2]
		if best < phw + pf:
			h = lerpf(h, ph, 1.0 - smoothstep(phw, phw + pf, best))
	return h


## `reach`: how far out the ground round it is kept walkable (no steeper than 35 degrees). A small place
## (a building's plot, a sinkhole) keeps it short, so it never tilts the level ground of another place nearby.
func add_pad(center: Vector3, radius: float, falloff: float = 10.0, at_height: float = -999.0, reach: float = 40.0) -> float:
	var hh := at_height
	if hh < -900.0:
		hh = maxf(raw_height(center.x, center.z), 3.0)
	pads.append([Vector2(center.x, center.z), radius, hh, falloff, reach])
	return hh


var ramps: Array = []   # [a, b (Vector2), height at a, height at b, half width, falloff]
var paths: Array = []   # [PackedVector3Array (x, height, z), half width, falloff, the box it lies in]


## Grade the ground along a path through several points (each point's y is the height there).
func add_path(pts: PackedVector3Array, half_width: float, falloff: float) -> void:
	var box := Rect2(pts[0].x, pts[0].z, 0.0, 0.0)
	for p in pts:
		box = box.expand(Vector2(p.x, p.z))
	paths.append([pts, half_width, falloff, box.grow(half_width + falloff + 0.1)])


## Grade the ground along a→b into a straight slope from height ha to hb (applied after the river is cut).
func add_ramp(a: Vector3, b: Vector3, ha: float, hb: float, half_width: float, falloff: float) -> void:
	ramps.append([Vector2(a.x, a.z), Vector2(b.x, b.z), ha, hb, half_width, falloff])


func add_road(a: Vector3, b: Vector3, half_width: float) -> void:
	roads.append([Vector2(a.x, a.z), Vector2(b.x, b.z), half_width])


func road_mask(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var m := 0.0
	for r in roads:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var dd := p.distance_to(a + ab * t)
		m = maxf(m, 1.0 - smoothstep(float(r[2]) * 0.7, float(r[2]), dd))
	return m


func compute() -> void:
	heights.resize(n * n)
	var half := SIZE * 0.5
	for j in range(n):
		for i in range(n):
			heights[j * n + i] = height(-half + i * RES, -half + j * RES)


## Bilinear sample of the built grid, so props sit exactly on the visible ground.
func sample(x: float, z: float) -> float:
	var half := SIZE * 0.5
	var fx := clampf((x + half) / RES, 0.0, n - 1.001)
	var fz := clampf((z + half) / RES, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := heights[j * n + i]
	var h10 := heights[j * n + i + 1]
	var h01 := heights[(j + 1) * n + i]
	var h11 := heights[(j + 1) * n + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func normal_at(x: float, z: float) -> Vector3:
	var e := RES
	return Vector3(sample(x - e, z) - sample(x + e, z), 2.0 * e, sample(x, z - e) - sample(x, z + e)).normalized()


func in_bounds(x: float, z: float, margin: float = 50.0) -> bool:
	return absf(x) < SIZE * 0.5 - margin and absf(z) < SIZE * 0.5 - margin


func build_mesh() -> ArrayMesh:
	var count := n * n
	var verts := PackedVector3Array()
	verts.resize(count)
	var norms := PackedVector3Array()
	norms.resize(count)
	var cols := PackedColorArray()
	cols.resize(count)
	var uvs := PackedVector2Array()
	uvs.resize(count)
	var half := SIZE * 0.5
	for j in range(n):
		for i in range(n):
			var idx := j * n + i
			var x := -half + i * RES
			var z := -half + j * RES
			verts[idx] = Vector3(x, heights[idx], z)
			uvs[idx] = Vector2(x, z) * 0.25
			var rail := rail_mask(x, z)
			cols[idx] = Color(maxf(road_mask(x, z), rail), rail, 0.0)      # roads and rails, the rails alone, trodden ground
			var hl := heights[j * n + maxi(i - 1, 0)]
			var hr := heights[j * n + mini(i + 1, n - 1)]
			var hd := heights[maxi(j - 1, 0) * n + i]
			var hu := heights[mini(j + 1, n - 1) * n + i]
			norms[idx] = Vector3(hl - hr, 2.0 * RES, hd - hu).normalized()
	# bare, trodden earth round the places people use
	for pd: Array in pads:
		var c: Vector2 = pd[0]
		var r: float = pd[1]
		for j in range(maxi(0, ceili((c.y - r + half) / RES)), mini(n - 1, floori((c.y + r + half) / RES)) + 1):
			for i in range(maxi(0, ceili((c.x - r + half) / RES)), mini(n - 1, floori((c.x + r + half) / RES)) + 1):
				var worn := 1.0 - smoothstep(0.35, 1.0, Vector2(-half + i * RES, -half + j * RES).distance_to(c) / r)
				var cc := cols[j * n + i]
				cc.b = maxf(cc.b, worn)
				cols[j * n + i] = cc
	var idxs := PackedInt32Array()
	idxs.resize((n - 1) * (n - 1) * 6)
	var k := 0
	for j in range(n - 1):
		for i in range(n - 1):
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var dd := c + 1
			idxs[k] = a
			idxs[k + 1] = b
			idxs[k + 2] = c
			idxs[k + 3] = b
			idxs[k + 4] = dd
			idxs[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idxs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


const PATCH := 35      # squares along one side of a piece

## The same ground cut into pieces to draw, so that only the pieces in view (or near a lamp that casts
## shadows) are drawn. Walking and shots still use the whole mesh.
static func patches(whole: ArrayMesh) -> Array:
	var arr := whole.surface_get_arrays(0)
	var side := int(round(sqrt(float((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))))
	var out: Array = []
	var idx := {}      # one list of triangles for each size of piece
	for j0 in range(0, side - 1, PATCH):
		for i0 in range(0, side - 1, PATCH):
			var w := mini(PATCH, side - 1 - i0) + 1
			var d := mini(PATCH, side - 1 - j0) + 1
			var vs := PackedVector3Array()
			var ns := PackedVector3Array()
			var cs := PackedColorArray()
			for j in range(j0, j0 + d):
				var at := j * side + i0
				vs.append_array((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).slice(at, at + w))
				ns.append_array((arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).slice(at, at + w))
				cs.append_array((arr[Mesh.ARRAY_COLOR] as PackedColorArray).slice(at, at + w))
			var key := Vector2i(w, d)
			if not idx.has(key):
				var list := PackedInt32Array()
				for j in range(d - 1):
					for i in range(w - 1):
						var a := j * w + i
						list.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
				idx[key] = list
			var pa := []
			pa.resize(Mesh.ARRAY_MAX)
			pa[Mesh.ARRAY_VERTEX] = vs
			pa[Mesh.ARRAY_NORMAL] = ns
			pa[Mesh.ARRAY_COLOR] = cs
			pa[Mesh.ARRAY_INDEX] = idx[key]
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pa)
			out.append(m)
	return out


## The forest floor: fallen leaves, with moss and thin grass, bare earth, gravel, mud by the river and rock on
## the steep parts, each from its own picture (art/woods/). Every picture is laid down twice, turned and at
## another size, so its repeats don't show. The colours above still set the valley's overall tone.
static func ground_shader() -> Shader:
	var s := Shader.new()
	s.code = ("#define FINE\n" if Settings.quality >= 1 else "") + """
shader_type spatial;
uniform vec3 grass_a : source_color = vec3(0.13, 0.15, 0.065);
uniform vec3 grass_b : source_color = vec3(0.2, 0.18, 0.085);
uniform vec3 litter : source_color = vec3(0.268, 0.289, 0.305);   // (a tint: the leaves have their own colours)
uniform vec3 earth : source_color = vec3(0.257, 0.241, 0.235);
uniform vec3 rock : source_color = vec3(0.29, 0.28, 0.26);
uniform vec3 gravel : source_color = vec3(0.285, 0.28, 0.275);   // (a tint, like litter and earth)
uniform vec3 mud : source_color = vec3(0.13, 0.1, 0.075);
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet = 0.0;   // rain: darker soil with a sheen, and puddles standing in the flat spots
uniform vec4 ash1 = vec4(0.0, 0.0, 0.0, 0.0);   // Cinder Gap's burn scars: x, z, radius (0 = none)
uniform vec4 ash2 = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec3 ash_col : source_color = vec3(0.09, 0.085, 0.08);
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
// how a picture's bumps tip the ground's normal (x, z); its third colour is how sheltered each spot is
vec2 tip(vec3 n) { return vec2(n.r - 0.5, 0.5 - n.g) * 2.0; }
// Reading a picture is what costs time here, so each is read only where it shows. (Inside an "if" the graphics
// card can't tell how fast the picture goes by, so it's told: dx and dy, or tx and ty for the turned ones.)
#define FLAT(pic, k) textureGrad(pic, p * k, dx * k, dy * k).rgb
#define TURNED(pic, k, off) textureGrad(pic, tp * k + off, tx * k, ty * k).rgb
void fragment() {
	vec2 p = wpos.xz;
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec2 tp = turn * p;
	vec3 dx3 = dFdx(wpos);
	vec3 dy3 = dFdy(wpos);
	vec2 dx = dx3.xz;
	vec2 dy = dy3.xz;
	vec2 tx = turn * dx;
	vec2 ty = turn * dy;
	float n0 = texture(detail, p * 0.0043).r;
	float n1 = texture(detail, p * 0.021).r;
	float n2 = texture(detail, p * 0.11).r;
	float n3 = texture(detail, p * 0.9).r;
	float slope = 1.0 - wnorm.y;
	float dist = length(VERTEX);
	float rk = smoothstep(0.2, 0.36, slope + (n1 - 0.5) * 0.2 + (n2 - 0.5) * 0.12);      // rock, where it's steep
	vec3 col = vec3(0.0);
	vec2 bump = vec2(0.0);
	float shade = 0.7;
	float rough = 0.93;
	vec3 mc = mix(grass_a, grass_b, n2) * (0.7 + 0.5 * n3);      // moss and thin grass
	if (rk < 1.0) {
		// --- fallen leaves
		vec3 lc = vec3(0.0);
		vec3 ln = vec3(0.0);
#ifdef FINE
		float other = smoothstep(0.42, 0.58, n2 * 0.7 + n3 * 0.3);
#else
		const float other = 0.0;
#endif
		if (other < 1.0) {
			lc = FLAT(litter_c, 0.58);
			ln = FLAT(litter_n, 0.58);
			bump = tip(ln);
		}
		if (other > 0.0) {
			vec3 ln2 = TURNED(litter_n, 0.41, 0.37);
			lc = mix(lc, TURNED(litter_c, 0.41, 0.37), other);
			bump = mix(bump, tip(ln2) * turn, other);
			ln = mix(ln, ln2, other);
		}
		col = lc * litter * 12.0;
		shade = ln.b;
		// each layer creeps in between the leaves first: the sheltered spots go before the high ones
		float peek = (0.72 - shade) * 0.55;
		// moss
		float moss = smoothstep(0.44, 0.6, n1 * 0.62 + n2 * 0.38 + peek * 0.6);
		moss *= 1.0 - COLOR.b * 0.7;
		if (moss > 0.0) {
			vec3 mn = FLAT(litter_n, 1.9);
			col = mix(col, mc * mix(0.55, 1.5, mn.b), moss * 0.82);
			bump = mix(bump, tip(mn) * 0.6, moss * 0.8);
		}
		// bare earth: worn round the places people use, and here and there in the woods
		float bare = max(COLOR.b * 1.25 * (0.55 + 0.9 * n2), smoothstep(0.6, 0.72, n2 * 0.6 + (1.0 - n1) * 0.4) * 0.8);
		bare = smoothstep(0.3, 0.62, bare + peek);
		// mud along the water
		float mk = 1.0 - smoothstep(0.25, 1.7, wpos.y + (n2 - 0.5) * 0.8);
		// roads (packed gravel, leaves blown to the sides) and the railway's ballast
		float road = smoothstep(0.25, 0.7, COLOR.r + (n2 - 0.5) * 0.35 + peek * 0.5);
		// burn scars: grey ash and black char round the dead town and the mine, patchy at the edges
		float burn = 0.0;
		if (ash1.z > 0.0) { burn = max(burn, 1.0 - smoothstep(ash1.z * 0.6, ash1.z, distance(p, ash1.xy) + (n1 - 0.5) * ash1.z * 0.5)); }
		if (ash2.z > 0.0) { burn = max(burn, 1.0 - smoothstep(ash2.z * 0.6, ash2.z, distance(p, ash2.xy) + (n1 - 0.5) * ash2.z * 0.5)); }
		if (max(max(bare, mk), burn) * (1.0 - road) > 0.0) {
			vec3 sc = TURNED(soil_c, 0.6, 0.0);
			vec3 sn = TURNED(soil_n, 0.6, 0.0);
			vec2 sbump = tip(sn) * turn;
#ifdef FINE
			if (other > 0.0 && dist < 30.0) {      // (further off you can't tell)
				float o2 = other * (1.0 - smoothstep(20.0, 30.0, dist));
				vec3 sn2 = FLAT(soil_n, 0.5);
				sc = mix(sc, FLAT(soil_c, 0.5), o2);
				sbump = mix(sbump, tip(sn2), o2);
				sn = mix(sn, sn2, o2);
			}
#endif
			float grain = dot(sc, vec3(0.3, 0.6, 0.1)) * 8.5;      // about 1
			col = mix(col, sc * earth * 7.0, bare);
			bump = mix(bump, sbump, bare);
			shade = mix(shade, sn.b, bare);
			col = mix(col, mud * grain, mk);
			bump = mix(bump, sbump * 0.7, mk);
			shade = mix(shade, sn.b, mk);
			rough = mix(rough, 0.55, mk * 0.8);
			col = mix(col, mix(ash_col, ash_col * 2.6, n2) * mix(0.5, 1.5, shade) * (0.6 + 0.4 * grain), burn * 0.9);
		}
		if (road > 0.0) {
			float small = mix(0.62, 1.25, step(0.5, COLOR.g));
			vec3 stones = FLAT(soil_c, small);
			vec3 stn = FLAT(soil_n, small);
#ifdef FINE
			if (other > 0.0) {
				stones = mix(stones, TURNED(soil_c, small * 0.71, 0.0), other);
			}
#endif
			vec3 way = mix(stones * gravel * 8.0, vec3(dot(stones, vec3(0.33))) * vec3(1.0, 0.96, 0.9) * 0.85, COLOR.g * 0.7) * (0.75 + 0.5 * n2);
			col = mix(col, way, road);
			bump = mix(bump, tip(stn) * 1.2, road);
			shade = mix(shade, stn.b, road);
		}
	}
	vec3 tilt = vec3(bump.x, 0.0, bump.y) * 1.15;
	if (rk > 0.0) {      // the picture is laid on from the side it faces
		vec3 w = pow(abs(wnorm), vec3(4.0));
		w = max(w / (w.x + w.y + w.z) - 0.04, 0.0);
		w /= w.x + w.y + w.z;
		vec3 q = wpos * 0.27;
		vec3 gx = dx3 * 0.27;
		vec3 gy = dy3 * 0.27;
		vec3 rc = vec3(0.0);
		vec3 rt = vec3(0.0);
		float rs = 0.0;
		// (a long way off only the big shapes show: the small ones would repeat)
		float away = smoothstep(18.0, 80.0, dist);
		float big = 0.0;      // big stains and ledges, so a far wall isn't one flat colour
		if (w.x > 0.0) {
			vec3 a = textureGrad(rock_n, q.zy, gx.zy, gy.zy).rgb;
			rc += textureGrad(rock_c, q.zy, gx.zy, gy.zy).rgb * w.x;
			big += dot(textureGrad(rock_c, q.zy * 0.17, gx.zy * 0.17, gy.zy * 0.17).rgb, vec3(0.33)) * w.x;
			rs += a.b * w.x;
			rt += vec3(0.0, 0.5 - a.g, a.r - 0.5) * w.x;
		}
		if (w.y > 0.0) {
			vec3 b = textureGrad(rock_n, q.xz, gx.xz, gy.xz).rgb;
			rc += textureGrad(rock_c, q.xz, gx.xz, gy.xz).rgb * w.y;
			big += dot(textureGrad(rock_c, q.xz * 0.17, gx.xz * 0.17, gy.xz * 0.17).rgb, vec3(0.33)) * w.y;
			rs += b.b * w.y;
			rt += vec3(b.r - 0.5, 0.0, 0.5 - b.g) * w.y;
		}
		if (w.z > 0.0) {
			vec3 c = textureGrad(rock_n, q.xy, gx.xy, gy.xy).rgb;
			rc += textureGrad(rock_c, q.xy, gx.xy, gy.xy).rgb * w.z;
			big += dot(textureGrad(rock_c, q.xy * 0.17, gx.xy * 0.17, gy.xy * 0.17).rgb, vec3(0.33)) * w.z;
			rs += c.b * w.z;
			rt += vec3(c.r - 0.5, 0.5 - c.g, 0.0) * w.z;
		}
#ifdef FINE
		if (dist < 30.0) {      // finer grain close up
			rc *= mix(0.6 + 0.6 * textureGrad(rock_n, q.xz * 4.3 + q.y * 3.1, gx.xz * 4.3 + gx.y * 3.1, gy.xz * 4.3 + gy.y * 3.1).b, 1.0, smoothstep(15.0, 30.0, dist));
		}
#endif
		float stain = texture(detail, vec2((wpos.x + wpos.z) * 0.03, wpos.y * 0.006)).r;
		rc = mix(rc, vec3(0.2, 0.185, 0.155), away * 0.85) * mix(0.3 + big * 3.7, 0.5 + 0.55 * n0 + 0.45 * n1, away * 0.75) * (0.55 + 0.9 * stain);
		float k = max(smoothstep(0.25, 0.7, rk + (rs - 0.7) * 0.5), step(1.0, rk));
		float cap = smoothstep(0.62, 0.8, wnorm.y + (rc.g - 0.2) * 0.8) * smoothstep(0.45, 0.6, n2);      // mossy ledges
		col = mix(col, mix(rc * rock * 5.2, mc, cap * 0.7), k);
		tilt = mix(tilt, rt * 2.8, k);
		shade = mix(shade, rs, k);
		rough = mix(rough, 0.86, k);
	}
	col *= mix(0.45, 1.12, shade) * (0.72 + 0.56 * n0) * (0.85 + 0.3 * n1);
	float puddle = 0.0;
	if (wet > 0.0) {
		float flat_ground = smoothstep(0.9, 0.975, wnorm.y);
		puddle = wet * flat_ground * smoothstep(0.6, 0.7, n1 * 0.55 + n2 * 0.45 + (0.72 - shade) * 0.08);
		col *= 1.0 - wet * 0.3;
		col = mix(col, col * 0.4 + vec3(0.004, 0.006, 0.01), puddle);
	}
	ALBEDO = col;
	ROUGHNESS = mix(mix(rough, 0.62, wet), 0.05, puddle);
	SPECULAR = 0.3;
	AO = mix(1.0, shade, 0.6);
	AO_LIGHT_AFFECT = 0.25;
	vec3 nw = normalize(wnorm + tilt * (1.0 - puddle));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
"""
	return s


static func water_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 deep : source_color = vec3(0.015, 0.04, 0.05);
uniform vec3 shallow : source_color = vec3(0.06, 0.11, 0.1);
uniform sampler2D ripple : filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_n : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv1 = wpos.xz * 0.07 + vec2(TIME * 0.02, TIME * 0.06);
	vec2 uv2 = wpos.xz * 0.12 - vec2(TIME * 0.05, TIME * 0.015);
	float n = texture(ripple, uv1).r * 0.5 + texture(ripple, uv2).r * 0.5;
	ALBEDO = mix(deep, shallow, n);
	NORMAL_MAP = mix(texture(ripple_n, uv1).rgb, texture(ripple_n, uv2).rgb, 0.5);
	NORMAL_MAP_DEPTH = 0.7;
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	ALPHA = 0.88;
}
"""
	return s
