class_name Props
extends RefCounted
## Set pieces for the station / mine / last-train chapters, built from primitive shapes.
##
## Every builder adds its pieces under `parent` at the parent's origin, ground at y = 0 and front = local -Z
## unless noted, and returns a Dictionary of useful local points and nodes. Static pieces that share a
## material are baked into one mesh (one draw call per material) and repeated pieces use MultiMesh, so
## even the big props cost only a handful of draw calls. Small lights never cast shadows.
##
## Train cars: the parent origin is at rail-top height, centred between the rails. Each car runs along
## local Z and is centred on its origin, so its couplers sit at z = -length/2 (front) and +length/2 (rear).
## Couple a train by spacing neighbouring car centres (a.length + b.length) / 2 apart along the track:
## locomotive (front points to -Z), tender, passenger car, flatcar.

const RAIL_X := 0.755          # rail-head centre offset from the track centre (standard gauge 1.435 m)
const COUPLER_Y := 0.86        # coupler height above rail top
const X90 := Vector3(PI * 0.5, 0.0, 0.0)   # turns a Y-axis cylinder to lie along Z
const Z90 := Vector3(0.0, 0.0, PI * 0.5)   # turns a Y-axis cylinder to lie along X
const DRIVER_R := 0.7
const CRANK := 0.3

const WOODS := preload("res://scripts/game/woods.gd")

static var _cache := {}


# ============================================================ batching
## Collects static pieces per material and bakes them into one ArrayMesh with one surface per material.
class Batch:
	extends RefCounted
	var parts := {}

	func add(mat: Material, mesh: Mesh, xf: Transform3D) -> void:
		if not parts.has(mat):
			parts[mat] = []
		(parts[mat] as Array).append([mesh, xf])

	## Mesh arrays with their own texture positions (Mats.plank, Mats.pole...).
	func piece(mat: Material, arrays: Array, xf: Transform3D) -> void:
		if not parts.has(mat):
			parts[mat] = []
		(parts[mat] as Array).append([arrays, xf])

	func box(mat: Material, size: Vector3, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
		box_xf(mat, size, Transform3D(Basis.from_euler(rot), pos))

	func box_xf(mat: Material, size: Vector3, xf: Transform3D) -> void:
		if mat and mat.has_meta("wood"):
			var key := hash(xf.origin)
			piece(Mats.timber(mat), Mats.plank(size, key, -1, Mats.board_shade(key)), xf)
			return
		var m := BoxMesh.new()
		m.size = size
		add(mat, m, xf)

	func cyl(mat: Material, r_top: float, r_bot: float, h: float, pos: Vector3, rot: Vector3 = Vector3.ZERO, seg: int = 12) -> void:
		var xf := Transform3D(Basis.from_euler(rot), pos)
		if mat and mat.has_meta("wood"):
			var key := hash(pos)
			piece(Mats.timber(mat), Mats.pole(r_top, r_bot, h, seg, key, Mats.board_shade(key)), xf)
			return
		var m := CylinderMesh.new()
		m.top_radius = r_top
		m.bottom_radius = r_bot
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		add(mat, m, xf)

	func ball(mat: Material, r: float, pos: Vector3, scl: Vector3 = Vector3.ONE, seg: int = 12) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = seg
		m.rings = maxi(4, floori(seg * 0.5))
		add(mat, m, Transform3D(Basis.from_scale(scl), pos))

	func commit() -> ArrayMesh:
		var am := ArrayMesh.new()
		for mat: Material in parts:
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var tans := PackedFloat32Array()
			var uvs := PackedVector2Array()
			var cols := PackedColorArray()
			var idx := PackedInt32Array()
			for part: Array in parts[mat]:
				var own := part[0] is Array      # it has its own texture positions
				var arr: Array = part[0] if own else (part[0] as Mesh).surface_get_arrays(0)
				var xf: Transform3D = part[1]
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var base := verts.size()
				verts.append_array(xf * v)
				var nn: PackedVector3Array = Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)
				var sc := xf.basis.get_scale()
				if not sc.is_equal_approx(Vector3.ONE):
					for k in range(nn.size()):
						nn[k] = nn[k].normalized()
				norms.append_array(nn)
				if own:
					uvs.append_array(arr[Mesh.ARRAY_TEX_UV])
					cols.append_array(arr[Mesh.ARRAY_COLOR])
					var t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
					for k in range(0, t.size(), 4):
						var tv := (xf.basis * Vector3(t[k], t[k + 1], t[k + 2])).normalized()
						t[k] = tv.x
						t[k + 1] = tv.y
						t[k + 2] = tv.z
					tans.append_array(t)
				var iv: Variant = arr[Mesh.ARRAY_INDEX]
				if iv == null or (iv as PackedInt32Array).is_empty():
					for k in range(v.size()):
						idx.append(base + k)
				else:
					for k: int in (iv as PackedInt32Array):
						idx.append(base + k)
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = verts
			a[Mesh.ARRAY_NORMAL] = norms
			if uvs.size() == verts.size():
				a[Mesh.ARRAY_TANGENT] = tans
				a[Mesh.ARRAY_TEX_UV] = uvs
				a[Mesh.ARRAY_COLOR] = cols
			a[Mesh.ARRAY_INDEX] = idx
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			am.surface_set_material(am.get_surface_count() - 1, mat)
		return am

	func bake(parent: Node3D, node_name: String = "Mesh", shadows: bool = true) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = commit()
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		return mi


# ============================================================ collision helpers
## A box collider on the world layer.
static func add_solid(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := _body(parent)
	_shape(sb, size, pos, rot)
	return sb


## Turns every StaticBody3D under `root` (and root itself) solid or ghostly. Parked train cars are solid;
## switch them off while the train moves.
static func set_solid(root: Node, on: bool) -> void:
	if root is StaticBody3D:
		var sb := root as StaticBody3D
		if not sb.has_meta("solid_layer"):
			sb.set_meta("solid_layer", sb.collision_layer if sb.collision_layer != 0 else GameData.L_WORLD)
		var layer: int = sb.get_meta("solid_layer")
		sb.collision_layer = layer if on else 0
	for c in root.get_children():
		set_solid(c, on)


static func _body(parent: Node3D) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = "Solid"
	sb.collision_layer = GameData.L_WORLD
	sb.collision_mask = 0
	parent.add_child(sb)
	return sb


static func _shape(body: StaticBody3D, size: Vector3, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.rotation = rot
	body.add_child(cs)
	return cs


static func _shape_xf(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	body.add_child(cs)


# ============================================================ small helpers
static func _node(parent: Node3D, node_name: String, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> Node3D:
	var nd := Node3D.new()
	nd.name = node_name
	nd.position = pos
	nd.rotation = rot
	parent.add_child(nd)
	return nd


static func _noshadow(gi: GeometryInstance3D) -> GeometryInstance3D:
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return gi


static func _omni(parent: Node3D, pos: Vector3, c: Color, energy: float, rng: float, fog: float = 0.5) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = c
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = fog
	parent.add_child(l)
	return l


## A painted sign or plate. Label3D faces local +Z; `rot` turns it (y = PI faces -Z, y = PI/2 faces +X).
## `height` is roughly the capital-letter height in metres.
static func _label(parent: Node3D, text: String, pos: Vector3, height: float, c: Color, rot: Vector3 = Vector3.ZERO) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = height / (64.0 * 0.72)
	l.modulate = c
	l.outline_size = 0
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.double_sided = false
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.position = pos
	l.rotation = rot
	parent.add_child(l)
	return l


## Transform for a unit-length piece (along local Z) stretched between a and b.
static func _seg_xf(a: Vector3, b: Vector3, up: Vector3 = Vector3.UP) -> Transform3D:
	var f := (b - a).normalized()
	var u := up.normalized()
	if absf(f.dot(u)) > 0.97:
		u = Vector3.RIGHT if absf(f.x) < 0.9 else Vector3.BACK
	return Transform3D(Basis.looking_at(f, u), (a + b) * 0.5)


## A box beam from a to b: `w` wide (local X), `h` tall (local Y, defaults to w).
static func _bseg(b: Batch, mat: Material, a: Vector3, c: Vector3, w: float, h: float = -1.0, up: Vector3 = Vector3.UP) -> void:
	var l := a.distance_to(c)
	if l < 0.001:
		return
	b.box_xf(mat, Vector3(w, h if h > 0.0 else w, l), _seg_xf(a, c, up))


static func _multi(parent: Node3D, mesh: Mesh, mat: Material, xfs: Array[Transform3D], colors: PackedColorArray = PackedColorArray(), shadows: bool = true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


static func _box_mesh(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _sphere_mesh(r: float, seg: int, rings: int, hemi: bool = false) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r if hemi else r * 2.0
	m.is_hemisphere = hemi
	m.radial_segments = seg
	m.rings = rings
	return m


static func _tri(verts: PackedVector3Array, norms: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, fn: Vector3,
		na: Vector3 = Vector3.ZERO, nb: Vector3 = Vector3.ZERO, nc: Vector3 = Vector3.ZERO) -> void:
	if na == Vector3.ZERO:
		na = fn
		nb = fn
		nc = fn
	# Godot draws clockwise triangles as front faces.
	if (b - a).cross(c - a).dot(fn) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	verts.append(a)
	verts.append(b)
	verts.append(c)
	norms.append(na)
	norms.append(nb)
	norms.append(nc)


## Extrudes a simple 2D polygon (XY plane) from z0 (cap facing +Z) back to z1 (cap facing -Z).
## Side faces closer than `smooth_deg` to their neighbours get smoothed normals.
static func _extrude(poly: PackedVector2Array, z0: float, z1: float, smooth_deg: float = 0.0) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var n := poly.size()
	var tris := Geometry2D.triangulate_polygon(poly)
	for k in range(0, tris.size(), 3):
		var a := poly[tris[k]]
		var bb := poly[tris[k + 1]]
		var c := poly[tris[k + 2]]
		_tri(verts, norms, Vector3(a.x, a.y, z0), Vector3(bb.x, bb.y, z0), Vector3(c.x, c.y, z0), Vector3.BACK)
		_tri(verts, norms, Vector3(a.x, a.y, z1), Vector3(bb.x, bb.y, z1), Vector3(c.x, c.y, z1), Vector3.FORWARD)
	var area := 0.0
	for i in range(n):
		area += poly[i].cross(poly[(i + 1) % n])
	var sgn := 1.0 if area > 0.0 else -1.0
	var en: Array[Vector2] = []
	for i in range(n):
		var d := (poly[(i + 1) % n] - poly[i]).normalized()
		en.append(Vector2(d.y, -d.x) * sgn)
	var lim := cos(deg_to_rad(smooth_deg))
	for i in range(n):
		var p := poly[i]
		var q := poly[(i + 1) % n]
		var e := en[i]
		var np := e
		var nq := e
		if smooth_deg > 0.0:
			var pe := en[(i - 1 + n) % n]
			var ne := en[(i + 1) % n]
			if pe.dot(e) > lim:
				np = (pe + e).normalized()
			if ne.dot(e) > lim:
				nq = (ne + e).normalized()
		var fn := Vector3(e.x, e.y, 0.0)
		var npv := Vector3(np.x, np.y, 0.0)
		var nqv := Vector3(nq.x, nq.y, 0.0)
		var p0 := Vector3(p.x, p.y, z0)
		var q0 := Vector3(q.x, q.y, z0)
		var q1 := Vector3(q.x, q.y, z1)
		var p1 := Vector3(p.x, p.y, z1)
		_tri(verts, norms, p0, q0, q1, fn, npv, nqv, nqv)
		_tri(verts, norms, p0, q1, p1, fn, npv, nqv, npv)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


## Cross-section of a curved roof: an arc band `w` wide at the eaves (y = 0), rising `rise`, `t` thick.
static func _arc_band(w: float, rise: float, t: float, seg: int) -> PackedVector2Array:
	var half := w * 0.5
	var r := (half * half + rise * rise) / (2.0 * rise)
	var cy := rise - r
	var a0 := asin(half / r)
	var poly := PackedVector2Array()
	for i in range(seg + 1):
		var a := lerpf(-a0, a0, float(i) / seg)
		poly.append(Vector2(sin(a) * r, cy + cos(a) * r))
	for i in range(seg, -1, -1):
		var a := lerpf(-a0, a0, float(i) / seg)
		poly.append(Vector2(sin(a) * (r - t), cy + cos(a) * (r - t)))
	return poly


## The segment of a circle above a chord `w` wide with `rise` (fills a coach end under its roof).
static func _arc_cap(w: float, rise: float, seg: int) -> PackedVector2Array:
	var half := w * 0.5
	var r := (half * half + rise * rise) / (2.0 * rise)
	var cy := rise - r
	var a0 := asin(half / r)
	var poly := PackedVector2Array()
	for i in range(seg + 1):
		var a := lerpf(a0, -a0, float(i) / seg)
		poly.append(Vector2(sin(a) * r, cy + cos(a) * r))
	return poly


# ============================================================ materials (procedural, cached)
static func _noise_img(seed_v: int, freq: float, octaves: int = 3, cellular: bool = false) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = freq
	n.fractal_octaves = octaves
	if cellular:
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	return n.get_seamless_image(128, 128)


static func _tex_mat(img: Image, uv: float, rough: float, metal: float = 0.0, world: bool = false) -> StandardMaterial3D:
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3(uv, uv, uv)
	m.roughness = rough
	m.metallic = metal
	return m


## A little unevenness, from the rock picture.
static func _pitted(m: StandardMaterial3D, k: float) -> void:
	m.normal_enabled = Settings.quality >= 1
	m.normal_texture = load("res://art/woods/rock_n.webp")
	m.normal_scale = k
	Mats._bumpy.append(m)


## Blackened steel with blooms of rust.
static func _rust(base: Color) -> StandardMaterial3D:
	var key := "rust" + base.to_html()
	if _cache.has(key):
		return _cache[key]
	var a := _noise_img(11, 0.07, 4)
	var g := _noise_img(5, 0.35, 1)
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rust := Color(0.22, 0.1, 0.05)
	for y in range(128):
		for x in range(128):
			var t := smoothstep(0.6, 0.85, a.get_pixel(x, y).r) * 0.75
			var k := 0.78 + 0.4 * g.get_pixel(x, y).r
			var c := base.lerp(rust, t)
			img.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * k))
	var m := _tex_mat(img, 0.45, 0.72, 0.45)
	_pitted(m, 0.3)
	_cache[key] = m
	return m


## Dressed stone blocks in courses with mortar joints.
static func _stone(tint: Color) -> StandardMaterial3D:
	var key := "stone" + tint.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := Mats.clad("masonry", tint, 0.42, 0.95, 1.0)
	_cache[key] = m
	return m


## Rough cracked rock.
static func _rock() -> StandardMaterial3D:
	if _cache.has("rock"):
		return _cache["rock"]
	var m := Mats.clad("rock", Color(0.24, 0.23, 0.215), 0.34, 0.95, 1.1)
	_cache["rock"] = m
	return m


## Track ballast, world-mapped so stretched segments don't smear it.
static func _gravel() -> StandardMaterial3D:
	if _cache.has("gravel"):
		return _cache["gravel"]
	var m := Mats.clad("soil", Color(0.27, 0.27, 0.27), 1.1, 1.0, 1.1, true)
	_cache["gravel"] = m
	return m


## Vertical staves for the water tank.
static func _staves(tint: Color) -> StandardMaterial3D:
	var key := "staves" + tint.to_html()
	if _cache.has(key):
		return _cache[key]
	var g := _noise_img(51, 0.2, 2)
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in range(64):
		for x in range(64):
			var col := x % 16
			var v := 0.82 + 0.22 * g.get_pixel(x * 2, y * 2).r + 0.05 * sin(float(y) * 0.4 + float(x) * 1.3)
			if col < 1 or col > 14:
				v = 0.35
			img.set_pixel(x, y, Color(tint.r * v, tint.g * v, tint.b * v))
	var m := _tex_mat(img, 0.5, 0.95)
	_cache[key] = m
	return m


## A low coal pile: a squashed hemisphere with `half` sizes and a smaller lobe, studded with lumps.
static func _pile(parent: Node3D, half: Vector3, lumps_n: int, seed_v: int) -> void:
	var coal := _coal()
	var hemi := _sphere_mesh(1.0, 9, 3, true)
	for lobe: Array in [[Vector3.ZERO, 1.0], [Vector3(half.x * 0.45, 0, -half.z * 0.35), 0.62]]:
		var mi := MeshInstance3D.new()
		mi.mesh = hemi
		mi.material_override = coal
		mi.position = lobe[0]
		mi.scale = half * float(lobe[1])
		parent.add_child(mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var xf: Array[Transform3D] = []
	for i in range(lumps_n):
		var th := rng.randf_range(0.0, 1.45)
		var ph := rng.randf() * TAU
		var p := Vector3(sin(th) * cos(ph) * half.x, cos(th) * half.y, sin(th) * sin(ph) * half.z) * 0.96
		var sc := rng.randf_range(0.6, 1.4)
		xf.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)) * Basis.from_scale(Vector3(sc, sc * 0.8, sc)), p))
	for i in range(xf.size()):
		xf[i] = xf[i].scaled_local(Vector3(0.062, 0.055, 0.068))
	_multi(parent, WOODS.lump(), coal, xf)


static func _coal() -> StandardMaterial3D:
	if _cache.has("coal"):
		return _cache["coal"]
	var a := _noise_img(61, 0.45, 1)
	var c := _noise_img(62, 0.12, 2)
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in range(128):
		for x in range(128):
			var v := 0.03 + 0.03 * c.get_pixel(x, y).r + 0.16 * pow(a.get_pixel(x, y).r, 6.0)
			img.set_pixel(x, y, Color(v, v, v * 1.08))
	var m := _tex_mat(img, 1.6, 0.72, 0.05)
	_pitted(m, 1.0)
	_cache["coal"] = m
	return m


static func _unshaded_black() -> StandardMaterial3D:
	if _cache.has("void"):
		return _cache["void"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0, 0, 0)
	m.disable_fog = true
	_cache["void"] = m
	return m


static func _smoke_mat() -> StandardMaterial3D:
	if _cache.has("smoke"):
		return _cache["smoke"]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Mats.radial_texture()
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache["smoke"] = m
	return m


static func _smoke(parent: Node3D, pos: Vector3, s: float, on: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Smoke"
	p.position = pos
	p.amount = 70
	p.lifetime = 6.0
	p.emitting = on
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1) * s
	q.material = _smoke_mat()
	p.mesh = q
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.18 * s
	p.direction = Vector3.UP
	p.spread = 10.0
	p.initial_velocity_min = 1.8 * s
	p.initial_velocity_max = 3.0 * s
	p.gravity = Vector3(0.35, 0.25, 0.1)
	p.damping_min = 0.5
	p.damping_max = 0.9
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -25.0
	p.angular_velocity_max = 25.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.3
	var curve := Curve.new()
	curve.max_value = 4.0
	curve.add_point(Vector2(0.0, 0.8))
	curve.add_point(Vector2(1.0, 4.0))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, Color(0.3, 0.29, 0.28, 0.0))
	g.add_point(0.06, Color(0.26, 0.25, 0.24, 0.7))
	g.add_point(0.45, Color(0.38, 0.37, 0.36, 0.4))
	g.set_color(g.get_point_count() - 1, Color(0.45, 0.45, 0.45, 0.0))
	p.color_ramp = g
	parent.add_child(p)
	return p


## A small kerosene lantern; the returned light owns the glowing globe, so hiding it darkens both.
static func _lantern(parent: Node3D, pos: Vector3, energy: float, rng: float) -> OmniLight3D:
	var root := _node(parent, "Lantern", pos)
	var tin := Mats.solid(Color(0.08, 0.08, 0.07), 0.6, 0.6)
	var b := Batch.new()
	b.cyl(tin, 0.09, 0.1, 0.04, Vector3(0, 0.02, 0), Vector3.ZERO, 10)
	b.cyl(tin, 0.03, 0.09, 0.07, Vector3(0, 0.25, 0), Vector3.ZERO, 10)
	for i in range(4):
		var a := TAU * i / 4.0 + 0.4
		b.box(tin, Vector3(0.012, 0.19, 0.012), Vector3(cos(a) * 0.085, 0.13, sin(a) * 0.085))
	var bail := TorusMesh.new()
	bail.inner_radius = 0.075
	bail.outer_radius = 0.09
	bail.rings = 12
	bail.ring_segments = 4
	b.add(tin, bail, Transform3D(Basis.from_euler(X90), Vector3(0, 0.3, 0)))
	_noshadow(b.bake(root))
	var l := _omni(root, Vector3(0, 0.13, 0), Color(1.0, 0.68, 0.36), energy, rng, 0.6)
	l.name = "Light"
	_noshadow(Mats.cyl(l, 0.065, 0.065, 0.17, Vector3.ZERO, Mats.glow(Color(1.0, 0.72, 0.38), 2.5), Vector3.ZERO, 10))
	return l


## A four-wheel archbar truck with plain (static) wheels.
static func _truck(b: Batch, frame: Material, black: Material, zc: float, r: float, half: float) -> void:
	for za: float in [zc - half, zc + half]:
		for s: float in [-1.0, 1.0]:
			b.cyl(black, r, r, 0.12, Vector3(s * 0.75, r, za), Z90, 18)
			b.cyl(frame, r * 0.32, r * 0.32, 0.16, Vector3(s * 0.75, r, za), Z90, 10)
			b.box(black, Vector3(0.18, 0.22, 0.26), Vector3(s * 0.9, r, za))
		b.cyl(black, 0.06, 0.06, 1.5, Vector3(0, r, za), Z90, 8)
	for s: float in [-1.0, 1.0]:
		b.box(frame, Vector3(0.08, 0.1, half * 2.0 + 0.5), Vector3(s * 0.93, r + 0.14, zc))
		b.box(frame, Vector3(0.08, 0.08, half * 2.0 + 0.3), Vector3(s * 0.93, r - 0.1, zc))
		_bseg(b, frame, Vector3(s * 0.93, r + 0.14, zc - half), Vector3(s * 0.93, r - 0.1, zc - half * 0.4), 0.07)
		_bseg(b, frame, Vector3(s * 0.93, r + 0.14, zc + half), Vector3(s * 0.93, r - 0.1, zc + half * 0.4), 0.07)
		b.cyl(black, 0.07, 0.07, 0.22, Vector3(s * 0.93, r + 0.3, zc), Vector3.ZERO, 8)
	b.box(black, Vector3(2.0, 0.2, 0.3), Vector3(0, r + 0.32, zc))


## A spoked wheel (axis along X) baked into one mesh that every wheel of that size shares.
static func _spoked_wheel(r: float, spokes: int, mat: Material, crank: bool) -> ArrayMesh:
	var w := Batch.new()
	var tor := TorusMesh.new()
	tor.inner_radius = r * 0.82
	tor.outer_radius = r
	tor.rings = 26
	tor.ring_segments = 6
	w.add(mat, tor, Transform3D(Basis.from_euler(Z90), Vector3.ZERO))
	w.cyl(mat, r * 0.2, r * 0.2, 0.2, Vector3.ZERO, Z90, 10)
	for i in range(spokes):
		var a := TAU * i / spokes
		w.box(mat, Vector3(0.05, r * 0.66, 0.06), Vector3(0, cos(a) * r * 0.5, sin(a) * r * 0.5), Vector3(a, 0, 0))
	if crank:
		w.box(mat, Vector3(0.1, r * 0.3, r * 0.62), Vector3(0, -r * 0.6, 0))
		w.cyl(mat, 0.07, 0.07, 0.36, Vector3(0, CRANK, 0), Z90, 8)
	return w.commit()


static func _wheel(parent: Node3D, mesh: ArrayMesh, pos: Vector3, r: float, phase: float) -> Node3D:
	var piv := _node(parent, "Wheel", pos, Vector3(phase, 0, 0))
	piv.set_meta("r", r)
	piv.set_meta("phase", phase)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	piv.add_child(mi)
	return piv


# ============================================================ 1. locomotive "Old Number 9"
## A small early-1900s ten-wheeler, about 9 m coupler to coupler, front at -Z.
## Returns {length, cab (cab floor centre), deck_y (cab floor height), firebox (door face), whistle,
## headlight (SpotLight3D, off), smoke (CPUParticles3D, off), wheels, rods, bell, boarding, firebox_glow, cab_light}.
static func locomotive(parent: Node3D) -> Dictionary:
	var iron := _rust(Color(0.045, 0.045, 0.05))
	var black := Mats.solid(Color(0.05, 0.05, 0.055), 0.7, 0.55)
	var red := Mats.solid(Color(0.36, 0.07, 0.05), 0.8, 0.15)
	var brass := Mats.solid(Color(0.55, 0.41, 0.18), 0.42, 0.8)
	var cab_wood := Mats.wood(Color(0.2, 0.11, 0.07))
	var floor_wood := Mats.wood(Color(0.28, 0.2, 0.13))
	var tar := Mats.solid(Color(0.06, 0.06, 0.06), 0.95)
	var dark_glass := Mats.solid(Color(0.06, 0.08, 0.09), 0.1, 0.6)
	var soot := Mats.solid(Color(0.02, 0.02, 0.02), 1.0)
	var white := Mats.solid(Color(0.8, 0.78, 0.72), 0.6)
	var paint := Color(0.8, 0.68, 0.4)
	var b := Batch.new()
	var info := {"length": 9.0, "deck_y": 1.3, "cab": Vector3(0, 1.3, 3.45), "firebox": Vector3(0, 1.85, 2.64),
		"whistle": Vector3(0, 3.42, 2.2), "boarding": [Vector3(-1.75, 0, 4.05), Vector3(1.75, 0, 4.05)]}

	# frame, pilot beam, cowcatcher, front coupler
	b.box(black, Vector3(0.9, 0.42, 8.1), Vector3(0, 0.86, 0.35))
	b.box(red, Vector3(2.7, 0.32, 0.22), Vector3(0, 0.95, -3.76))
	for i in range(9):
		var x := lerpf(-1.2, 1.2, i / 8.0)
		var zb := -3.95 - 0.5 * (1.0 - absf(x) / 1.25)
		_bseg(b, iron, Vector3(x, 0.8, -3.88), Vector3(x * 0.98, 0.1, zb), 0.06)
	_bseg(b, iron, Vector3(-1.25, 0.1, -3.92), Vector3(0, 0.1, -4.46), 0.08)
	_bseg(b, iron, Vector3(1.25, 0.1, -3.92), Vector3(0, 0.1, -4.46), 0.08)
	b.box(iron, Vector3(2.5, 0.06, 0.08), Vector3(0, 0.8, -3.9))
	b.box(black, Vector3(0.26, 0.22, 0.62), Vector3(0, COUPLER_Y, -4.19))

	# smokebox with its door and the number plate
	b.cyl(iron, 0.8, 0.8, 1.15, Vector3(0, 2.25, -3.18), X90, 22)
	b.cyl(black, 0.67, 0.67, 0.08, Vector3(0, 2.25, -3.78), X90, 22)
	b.box(black, Vector3(1.05, 0.06, 0.03), Vector3(0, 2.6, -3.83))
	b.box(black, Vector3(1.05, 0.06, 0.03), Vector3(0, 1.9, -3.83))
	b.cyl(brass, 0.24, 0.24, 0.04, Vector3(0, 2.25, -3.84), X90, 18)
	_label(parent, "9", Vector3(0, 2.24, -3.865), 0.3, Color(0.08, 0.06, 0.04), Vector3(0, PI, 0))
	b.box(black, Vector3(1.7, 0.7, 0.95), Vector3(0, 1.22, -2.62))

	for s: float in [-1.0, 1.0]:
		# steam cylinders, steam chests, crosshead guides
		b.cyl(iron, 0.27, 0.27, 0.95, Vector3(s * 1.1, 0.72, -2.55), X90, 14)
		b.cyl(black, 0.3, 0.3, 0.06, Vector3(s * 1.1, 0.72, -3.04), X90, 14)
		b.cyl(black, 0.3, 0.3, 0.06, Vector3(s * 1.1, 0.72, -2.06), X90, 14)
		b.box(iron, Vector3(0.36, 0.3, 0.85), Vector3(s * 1.08, 1.08, -2.55))
		b.box(black, Vector3(0.05, 0.04, 0.95), Vector3(s * 1.05, 0.86, -1.6))
		b.box(black, Vector3(0.05, 0.04, 0.95), Vector3(s * 1.05, 0.58, -1.6))
		# running board, red valance, handrail along the boiler
		b.box(black, Vector3(0.36, 0.05, 6.1), Vector3(s * 1.12, 1.52, -0.6))
		b.box(red, Vector3(0.03, 0.12, 6.1), Vector3(s * 1.31, 1.46, -0.6))
		b.cyl(brass, 0.018, 0.018, 5.0, Vector3(s * 0.83, 2.62, -0.1), X90, 6)

	# boiler, brass bands, firebox
	b.cyl(iron, 0.72, 0.72, 5.15, Vector3(0, 2.25, -0.05), X90, 22)
	for z: float in [-2.1, -1.0, 0.1, 1.2, 2.2]:
		b.cyl(brass, 0.735, 0.735, 0.05, Vector3(0, 2.25, z), X90, 22)
	b.box(iron, Vector3(1.2, 0.95, 0.95), Vector3(0, 1.72, 1.98))

	# balloon stack
	var sz := -2.95
	b.cyl(iron, 0.3, 0.36, 0.14, Vector3(0, 3.06, sz), Vector3.ZERO, 16)
	b.cyl(iron, 0.2, 0.22, 0.8, Vector3(0, 3.45, sz), Vector3.ZERO, 14)
	b.cyl(iron, 0.56, 0.23, 0.55, Vector3(0, 4.1, sz), Vector3.ZERO, 16)
	b.cyl(soot, 0.58, 0.58, 0.07, Vector3(0, 4.4, sz), Vector3.ZERO, 16)
	info["smoke"] = _smoke(parent, Vector3(0, 4.45, sz), 1.0, false)

	# big oil headlamp on the smokebox
	b.box(black, Vector3(0.4, 0.1, 0.45), Vector3(0, 3.06, -3.52))
	b.box(black, Vector3(0.6, 0.6, 0.52), Vector3(0, 3.41, -3.52))
	b.box(black, Vector3(0.68, 0.04, 0.6), Vector3(0, 3.73, -3.52))
	b.cyl(black, 0.07, 0.09, 0.2, Vector3(0, 3.85, -3.45), Vector3.ZERO, 8)
	b.cyl(brass, 0.25, 0.25, 0.04, Vector3(0, 3.41, -3.79), X90, 16)
	b.cyl(dark_glass, 0.215, 0.215, 0.02, Vector3(0, 3.41, -3.805), X90, 16)
	for s: float in [-1.0, 1.0]:
		_label(parent, "9", Vector3(s * 0.305, 3.41, -3.52), 0.26, paint, Vector3(0, s * PI * 0.5, 0))
	var hl := SpotLight3D.new()
	hl.name = "Headlight"
	hl.position = Vector3(0, 3.41, -3.83)
	hl.rotation = Vector3(-0.05, 0, 0)
	hl.light_color = Color(1.0, 0.85, 0.6)
	hl.light_energy = 14.0
	hl.spot_range = 70.0
	hl.spot_angle = 22.0
	hl.spot_attenuation = 0.8
	hl.shadow_enabled = false
	hl.light_volumetric_fog_energy = 1.5
	hl.visible = false
	parent.add_child(hl)
	_noshadow(Mats.cyl(hl, 0.21, 0.21, 0.02, Vector3.ZERO, Mats.glow(Color(1.0, 0.9, 0.65), 6.0), X90, 16))
	info["headlight"] = hl

	# steam dome, sand dome, bell, whistle, safety valves
	b.cyl(brass, 0.42, 0.42, 0.1, Vector3(0, 2.93, -0.4), Vector3.ZERO, 18)
	b.cyl(brass, 0.32, 0.36, 0.45, Vector3(0, 3.15, -0.4), Vector3.ZERO, 18)
	b.ball(brass, 0.32, Vector3(0, 3.37, -0.4), Vector3(1, 0.45, 1), 14)
	b.cyl(iron, 0.36, 0.36, 0.1, Vector3(0, 2.93, 0.95), Vector3.ZERO, 16)
	b.cyl(iron, 0.26, 0.3, 0.36, Vector3(0, 3.1, 0.95), Vector3.ZERO, 16)
	b.ball(iron, 0.26, Vector3(0, 3.28, 0.95), Vector3(1, 0.5, 1), 12)
	for s: float in [-1.0, 1.0]:
		b.box(black, Vector3(0.04, 0.42, 0.06), Vector3(s * 0.2, 3.17, -1.75))
	b.box(black, Vector3(0.44, 0.04, 0.06), Vector3(0, 3.38, -1.75))
	var bell := _node(parent, "Bell", Vector3(0, 3.36, -1.75))
	var bb := Batch.new()
	bb.cyl(brass, 0.08, 0.17, 0.24, Vector3(0, -0.14, 0), Vector3.ZERO, 14)
	bb.ball(brass, 0.07, Vector3(0, -0.01, 0), Vector3.ONE, 8)
	bb.bake(bell)
	info["bell"] = bell
	b.cyl(brass, 0.05, 0.05, 0.32, Vector3(0, 3.16, 2.2), Vector3.ZERO, 8)
	b.cyl(brass, 0.07, 0.04, 0.1, Vector3(0, 3.36, 2.2), Vector3.ZERO, 8)
	for s: float in [-1.0, 1.0]:
		b.cyl(brass, 0.05, 0.06, 0.2, Vector3(s * 0.14, 3.05, 1.65), Vector3.ZERO, 8)

	# cab: floor, front wall with windows, side walls with a big window and an open gangway, curved roof
	var cz := 2.45
	b.box(floor_wood, Vector3(2.7, 0.08, 2.15), Vector3(0, 1.26, 3.43))
	b.box(black, Vector3(2.7, 0.2, 2.1), Vector3(0, 1.12, 3.45))
	b.box(black, Vector3(0.26, 0.22, 0.42), Vector3(0, COUPLER_Y, 4.29))
	b.box(cab_wood, Vector3(1.24, 0.57, 0.06), Vector3(0, 3.265, cz))
	for s: float in [-1.0, 1.0]:
		b.box(cab_wood, Vector3(0.73, 1.3, 0.06), Vector3(s * 0.985, 1.95, cz))
		b.box(cab_wood, Vector3(0.73, 0.35, 0.06), Vector3(s * 0.985, 3.375, cz))
		b.box(cab_wood, Vector3(0.15, 0.6, 0.06), Vector3(s * 1.275, 2.9, cz))
		b.box(cab_wood, Vector3(0.15, 0.6, 0.06), Vector3(s * 0.695, 2.9, cz))
		b.box(Mats.glass(), Vector3(0.43, 0.6, 0.02), Vector3(s * 0.985, 2.9, cz))
		var sx := s * 1.35
		b.box(cab_wood, Vector3(0.06, 0.95, 1.3), Vector3(sx, 1.775, 3.1))
		b.box(cab_wood, Vector3(0.06, 1.3, 0.17), Vector3(sx, 2.9, 2.535))
		b.box(cab_wood, Vector3(0.06, 1.3, 0.15), Vector3(sx, 2.9, 3.675))
		b.box(cab_wood, Vector3(0.06, 0.2, 1.0), Vector3(sx, 3.45, 3.12))
		b.box(black, Vector3(0.09, 0.05, 1.32), Vector3(sx, 2.27, 3.1))
		_label(parent, "9", Vector3(sx + s * 0.035, 1.78, 3.1), 0.5, paint, Vector3(0, s * PI * 0.5, 0))
		b.cyl(brass, 0.02, 0.02, 1.9, Vector3(s * 1.4, 2.35, 3.8), Vector3.ZERO, 6)
		b.cyl(brass, 0.02, 0.02, 2.2, Vector3(s * 1.3, 2.4, 4.42), Vector3.ZERO, 6)
		b.box(black, Vector3(0.32, 0.04, 0.42), Vector3(s * 1.42, 0.95, 4.05))
		b.box(black, Vector3(0.32, 0.04, 0.42), Vector3(s * 1.42, 0.55, 4.05))
		b.box(black, Vector3(0.03, 0.75, 0.04), Vector3(s * 1.56, 0.85, 3.86))
		b.box(black, Vector3(0.03, 0.75, 0.04), Vector3(s * 1.56, 0.85, 4.24))
		b.box(floor_wood, Vector3(0.45, 0.6, 0.55), Vector3(s * 1.04, 1.6, 3.25))
	b.add(tar, _extrude(_arc_band(3.0, 0.3, 0.06, 12), 1.15, -1.15, 40.0), Transform3D(Basis(), Vector3(0, 3.55, 3.45)))

	# backhead: firebox door, gauges, water glass, throttle, reverser
	b.box(iron, Vector3(1.3, 1.6, 0.14), Vector3(0, 2.1, 2.52))
	b.box(black, Vector3(0.52, 0.38, 0.05), Vector3(0, 1.85, 2.61))
	b.box(brass, Vector3(0.12, 0.04, 0.05), Vector3(0.15, 1.85, 2.65))
	for s: float in [-1.0, 1.0]:
		b.cyl(brass, 0.085, 0.085, 0.05, Vector3(s * 0.28, 2.62, 2.61), X90, 12)
		b.cyl(white, 0.07, 0.07, 0.01, Vector3(s * 0.28, 2.62, 2.64), X90, 12)
	b.cyl(dark_glass, 0.025, 0.025, 0.35, Vector3(0.5, 2.3, 2.62), Vector3.ZERO, 6)
	b.box(black, Vector3(0.05, 0.05, 0.55), Vector3(0.35, 2.75, 2.85), Vector3(0.3, 0, 0))
	b.box(black, Vector3(0.05, 0.85, 0.05), Vector3(0.9, 1.72, 2.95), Vector3(0.25, 0, 0))
	b.box(black, Vector3(0.05, 0.35, 0.05), Vector3(-0.35, 2.05, 2.7), Vector3(-0.3, 0, 0))
	var glow := Mats.box(parent, Vector3(0.42, 0.035, 0.02), Vector3(0, 1.68, 2.645), Mats.glow(Color(1.0, 0.42, 0.1), 3.0))
	glow.name = "FireboxGlow"
	glow.visible = false
	_noshadow(glow)
	info["firebox_glow"] = glow
	var cab_light := _omni(parent, Vector3(0, 1.9, 3.0), Color(1.0, 0.5, 0.2), 1.0, 3.5, 0.3)
	cab_light.name = "FireboxLight"
	cab_light.visible = false
	info["cab_light"] = cab_light

	# wheels: three 1.4 m drivers a side (quartered) and a two-axle leading truck
	var wheels: Array = []
	var drv := _spoked_wheel(DRIVER_R, 14, iron, true)
	var lead := _spoked_wheel(0.38, 8, iron, false)
	var zs: Array[float] = [-1.15, 0.4, 1.95]
	for z in zs:
		for s: float in [-1.0, 1.0]:
			wheels.append(_wheel(parent, drv, Vector3(s * 0.75, DRIVER_R, z), DRIVER_R, PI * 0.5 if s < 0.0 else 0.0))
		b.cyl(black, 0.08, 0.08, 1.5, Vector3(0, DRIVER_R, z), Z90, 8)
	for z: float in [-3.05, -2.2]:
		for s: float in [-1.0, 1.0]:
			wheels.append(_wheel(parent, lead, Vector3(s * 0.75, 0.38, z), 0.38, 0.0))
		b.cyl(black, 0.06, 0.06, 1.5, Vector3(0, 0.38, z), Z90, 8)
	for s: float in [-1.0, 1.0]:
		b.box(black, Vector3(0.07, 0.16, 1.5), Vector3(s * 0.87, 0.38, -2.62))
	b.box(black, Vector3(1.8, 0.12, 0.35), Vector3(0, 0.6, -2.62))
	info["wheels"] = wheels

	# side rods, crossheads with piston rods, main rods (moved by spin_wheels)
	var rods: Array = []
	var steel := Mats.solid(Color(0.4, 0.39, 0.37), 0.4, 0.85)
	for s: float in [-1.0, 1.0]:
		var cr := _node(parent, "CouplingRod")
		Mats.box(cr, Vector3(0.06, 0.1, 3.4), Vector3.ZERO, steel)
		var ch := _node(parent, "Crosshead")
		Mats.box(ch, Vector3(0.1, 0.22, 0.3), Vector3.ZERO, brass)
		Mats.cyl(ch, 0.035, 0.035, 0.9, Vector3(0, 0, -0.55), steel, X90, 6)
		var mr := _node(parent, "MainRod")
		Mats.box(mr, Vector3(0.06, 0.12, 2.0), Vector3.ZERO, steel)
		rods.append({"s": s, "coupling": cr, "crosshead": ch, "main": mr})
	info["rods"] = rods
	info["drive"] = {"axle_y": DRIVER_R, "r": DRIVER_R, "crank": CRANK, "zs": zs, "main_z": 0.4, "main_len": 2.0}
	b.bake(parent, "Body")
	spin_wheels(info, 0.0)

	# colliders
	var sb := _body(parent)
	sb.set_meta("surf", "metal")
	_shape(sb, Vector3(2.6, 1.45, 6.3), Vector3(0, 0.82, -0.7))
	_shape(sb, Vector3(1.6, 1.6, 6.25), Vector3(0, 2.25, -0.68))
	_shape(sb, Vector3(0.62, 1.4, 0.62), Vector3(0, 3.7, -2.95))
	_shape(sb, Vector3(0.7, 0.75, 0.6), Vector3(0, 3.4, -3.5))
	_shape(sb, Vector3(2.5, 0.75, 0.62), Vector3(0, 0.5, -4.17))
	_shape(sb, Vector3(2.7, 1.2, 2.05), Vector3(0, 0.7, 3.47))
	_shape(sb, Vector3(2.76, 2.25, 0.12), Vector3(0, 2.425, 2.45))
	for s: float in [-1.0, 1.0]:
		_shape(sb, Vector3(0.08, 0.95, 1.3), Vector3(s * 1.35, 1.775, 3.1))
	_shape(sb, Vector3(3.0, 0.2, 2.3), Vector3(0, 3.7, 3.45))
	return info


## Stack smoke (and the firebox glow in the cab) on or off.
static func set_smoke(info: Dictionary, on: bool) -> void:
	if info.has("smoke"):
		(info["smoke"] as CPUParticles3D).emitting = on
	for k: String in ["firebox_glow", "cab_light"]:
		if info.has(k):
			(info[k] as Node3D).visible = on


## Rolls the wheels (and the locomotive's rods) to match the distance travelled along the track, in metres.
## Works with any car's info; only the locomotive has visibly turning wheels.
static func spin_wheels(info: Dictionary, distance_travelled: float) -> void:
	var wheels: Array = info.get("wheels", [])
	for w: Node3D in wheels:
		var r: float = w.get_meta("r", 0.5)
		var ph: float = w.get_meta("phase", 0.0)
		w.rotation.x = ph - distance_travelled / r
	if not info.has("rods"):
		return
	var drive: Dictionary = info["drive"]
	var ay: float = drive["axle_y"]
	var dr: float = drive["r"]
	var crank: float = drive["crank"]
	var zs: Array = drive["zs"]
	var mz: float = drive["main_z"]
	var ml: float = drive["main_len"]
	var mid := (float(zs[0]) + float(zs[zs.size() - 1])) * 0.5
	for side: Dictionary in info["rods"]:
		var s: float = side["s"]
		var a := (PI * 0.5 if s < 0.0 else 0.0) - distance_travelled / dr
		var off := Vector3(0, crank * cos(a), crank * sin(a))
		(side["coupling"] as Node3D).position = Vector3(s * 0.93, ay, mid) + off
		var pin := Vector3(s * 1.03, ay, mz) + off
		var dz := sqrt(maxf(ml * ml - off.y * off.y, 0.01))
		var chp := Vector3(s * 1.03, ay, pin.z - dz)
		(side["crosshead"] as Node3D).position = chp
		var mr: Node3D = side["main"]
		mr.position = (chp + pin) * 0.5
		mr.rotation = Vector3(atan2(-(pin.y - chp.y), pin.z - chp.z), 0, 0)


# ============================================================ 2. tender
## About 5.5 m: a U-shaped water tank around a coal/wood bunker. Returns {length, hatch (top of the fuel
## bunker), water_hatch, deck_y, wood_pile, coal_heap}. Starts empty; see set_tender_fill.
static func tender(parent: Node3D) -> Dictionary:
	var iron := _rust(Color(0.045, 0.045, 0.05))
	var black := Mats.solid(Color(0.05, 0.05, 0.055), 0.7, 0.55)
	var paint := Color(0.8, 0.68, 0.4)
	var b := Batch.new()
	b.box(black, Vector3(2.5, 0.3, 5.2), Vector3(0, 1.0, 0))
	b.box(black, Vector3(0.26, 0.22, 0.45), Vector3(0, COUPLER_Y, -2.52))
	b.box(black, Vector3(0.26, 0.22, 0.45), Vector3(0, COUPLER_Y, 2.52))
	for zc: float in [-1.5, 1.5]:
		_truck(b, iron, black, zc, 0.42, 0.65)
	b.box(iron, Vector3(2.6, 1.5, 2.3), Vector3(0, 1.9, 1.4))
	for s: float in [-1.0, 1.0]:
		b.box(iron, Vector3(0.45, 1.5, 2.8), Vector3(s * 1.075, 1.9, -1.15))
		b.box(iron, Vector3(0.06, 0.5, 2.8), Vector3(s * 1.33, 2.86, -1.15), Vector3(0, 0, -s * 0.3))
		b.box(black, Vector3(0.05, 0.08, 5.12), Vector3(s * 1.31, 2.62, 0))
		b.box(black, Vector3(0.05, 0.08, 5.12), Vector3(s * 1.31, 1.2, 0))
		_label(parent, "BIG LAUREL R.R.", Vector3(s * 1.305, 1.95, 0.0), 0.3, paint, Vector3(0, s * PI * 0.5, 0))
	b.box(black, Vector3(1.7, 0.15, 2.8), Vector3(0, 1.225, -1.15))
	b.box(iron, Vector3(1.7, 0.42, 0.06), Vector3(0, 1.51, -2.52))
	b.cyl(black, 0.32, 0.34, 0.1, Vector3(0, 2.7, 1.6), Vector3.ZERO, 16)
	b.box(black, Vector3(0.1, 0.06, 0.4), Vector3(0, 2.77, 1.35))
	# rear ladder and brake wheel
	for s: float in [-1.0, 1.0]:
		b.box(black, Vector3(0.04, 1.7, 0.04), Vector3(0.6 + s * 0.2, 1.85, 2.58))
	for i in range(6):
		b.box(black, Vector3(0.4, 0.03, 0.03), Vector3(0.6, 1.2 + i * 0.27, 2.58))
	b.cyl(black, 0.025, 0.025, 0.6, Vector3(-0.85, 2.95, 2.42), Vector3.ZERO, 6)
	var bw := TorusMesh.new()
	bw.inner_radius = 0.2
	bw.outer_radius = 0.24
	bw.rings = 16
	bw.ring_segments = 4
	b.add(black, bw, Transform3D(Basis(), Vector3(-0.85, 3.25, 2.42)))
	b.bake(parent, "Body")

	# fuel: a woodpile at the back of the bunker, a coal heap at the front (grown by set_tender_fill)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var logs: Array[Transform3D] = []
	for layer in range(7):
		for j in range(7):
			var z := 0.12 - j * 0.175 - (layer % 2) * 0.087
			if z < -1.05:
				continue
			var bs := Basis.from_euler(Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.08, 0.08), PI * 0.5))
			logs.append(Transform3D(bs, Vector3(rng.randf_range(-0.05, 0.05), 1.385 + layer * 0.155, z)))
	var lm := CylinderMesh.new()
	lm.top_radius = 0.085
	lm.bottom_radius = 0.085
	lm.height = 1.6
	lm.radial_segments = 7
	lm.rings = 1
	var pile := _multi(parent, lm, Mats.solid(Color(0.3, 0.21, 0.13)), logs)
	pile.name = "WoodPile"
	pile.multimesh.visible_instance_count = 0
	var heap := _node(parent, "CoalHeap", Vector3(0, 1.3, -1.8))
	_pile(heap, Vector3(0.82, 0.95, 0.68), 60, 9)
	heap.visible = false

	var sb := _body(parent)
	sb.set_meta("surf", "metal")
	_shape(sb, Vector3(2.6, 2.55, 2.3), Vector3(0, 1.375, 1.4))
	for s: float in [-1.0, 1.0]:
		_shape(sb, Vector3(0.45, 2.55, 2.8), Vector3(s * 1.075, 1.375, -1.15))
	_shape(sb, Vector3(1.7, 1.2, 2.8), Vector3(0, 0.7, -1.15))
	_shape(sb, Vector3(1.7, 0.4, 0.08), Vector3(0, 1.5, -2.52))
	var info := {"length": 5.5, "hatch": Vector3(0, 2.65, -1.15), "water_hatch": Vector3(0, 2.75, 1.6), "deck_y": 1.3,
		"wood_pile": pile, "coal_heap": heap}
	set_tender_fill(info, 0.0, 0.0)
	return info


## Visibly fills the bunker: wood and coal are each 0..1 (empty at 0).
static func set_tender_fill(info: Dictionary, wood: float, coal: float) -> void:
	var pile: MultiMeshInstance3D = info["wood_pile"]
	var n := pile.multimesh.instance_count
	pile.multimesh.visible_instance_count = roundi(clampf(wood, 0.0, 1.0) * n)
	var heap: Node3D = info["coal_heap"]
	var c := clampf(coal, 0.0, 1.0)
	heap.visible = c > 0.01
	heap.scale = Vector3(0.55 + 0.45 * c, maxf(c, 0.02), 0.55 + 0.45 * c)


# ============================================================ 3. passenger car
## An old wooden coach, 13 m coupler to coupler, with warm-lit windows, end platforms and a curved roof.
## Returns {length, seats (aisle spots on the floor visible through the windows), deck_y (floor height),
## lights, window_mat, lamp_mat, boarding}. See set_car_lights.
static func passenger_car(parent: Node3D) -> Dictionary:
	var fy := 1.15
	var y1 := 1.95
	var y2 := 3.0
	var y3 := 3.35
	var bz := 5.8
	var paint := Mats.wood(Color(0.34, 0.12, 0.08))
	var inner := Mats.wood(Color(0.5, 0.33, 0.18))
	var dark := Mats.wood(Color(0.16, 0.11, 0.08))
	var trim := Mats.solid(Color(0.12, 0.08, 0.05), 0.8)
	var iron := _rust(Color(0.06, 0.055, 0.05))
	var black := Mats.solid(Color(0.05, 0.05, 0.055), 0.7, 0.55)
	var brass := Mats.solid(Color(0.55, 0.41, 0.18), 0.42, 0.8)
	var tar := Mats.solid(Color(0.07, 0.07, 0.07), 0.95)
	var ceiling := Mats.solid(Color(0.6, 0.53, 0.4), 0.8)
	var plush := Mats.solid(Color(0.17, 0.24, 0.17), 0.95)
	var dark_glass := Mats.solid(Color(0.06, 0.08, 0.09), 0.1, 0.6)
	var win := StandardMaterial3D.new()
	win.albedo_color = Color(0.85, 0.72, 0.5, 0.2)
	win.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	win.roughness = 0.05
	win.metallic = 0.2
	win.emission_enabled = true
	win.emission = Color(1.0, 0.68, 0.35)
	win.emission_energy_multiplier = 0.15
	win.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lamp := Mats.unique_glow(Color(1.0, 0.75, 0.42), 3.0)
	var b := Batch.new()

	# underframe, trucks, truss rods
	b.box(dark, Vector3(2.8, 0.26, bz * 2.0), Vector3(0, fy - 0.15, 0))
	b.box(dark, Vector3(2.82, 0.04, bz * 2.0), Vector3(0, fy - 0.02, 0))
	for zc: float in [-4.6, 4.6]:
		_truck(b, iron, black, zc, 0.45, 0.8)
	for s: float in [-1.0, 1.0]:
		var x := s * 0.9
		_bseg(b, iron, Vector3(x, 0.95, -4.2), Vector3(x, 0.55, -1.5), 0.04)
		_bseg(b, iron, Vector3(x, 0.55, -1.5), Vector3(x, 0.55, 1.5), 0.04)
		_bseg(b, iron, Vector3(x, 0.55, 1.5), Vector3(x, 0.95, 4.2), 0.04)
		for z: float in [-1.5, 1.5]:
			b.box(dark, Vector3(0.08, 0.35, 0.08), Vector3(x, 0.72, z))
	b.box(black, Vector3(0.8, 0.4, 0.8), Vector3(0.4, 0.66, 0.6))

	# side walls: painted outside, varnished lining inside, ten windows a side
	var wz: Array[float] = []
	for i in range(10):
		wz.append(-4.725 + i * 1.05)
	for s: float in [-1.0, 1.0]:
		var wx := s * 1.41
		var lx := s * 1.355
		b.box(paint, Vector3(0.08, y1 - fy, bz * 2.0), Vector3(wx, (fy + y1) * 0.5, 0))
		b.box(paint, Vector3(0.08, y3 - y2, bz * 2.0), Vector3(wx, (y2 + y3) * 0.5, 0))
		b.box(inner, Vector3(0.03, y1 - fy, bz * 2.0 - 0.1), Vector3(lx, (fy + y1) * 0.5, 0))
		b.box(inner, Vector3(0.03, y3 - y2, bz * 2.0 - 0.1), Vector3(lx, (y2 + y3) * 0.5, 0))
		var edges: Array[float] = [-bz]
		for z in wz:
			edges.append(z - 0.35)
			edges.append(z + 0.35)
		edges.append(bz)
		for k in range(0, edges.size(), 2):
			var za := edges[k]
			var zb := edges[k + 1]
			b.box(paint, Vector3(0.08, y2 - y1, zb - za), Vector3(wx, (y1 + y2) * 0.5, (za + zb) * 0.5))
			b.box(inner, Vector3(0.03, y2 - y1, zb - za), Vector3(lx, (y1 + y2) * 0.5, (za + zb) * 0.5))
		for z in wz:
			b.box(win, Vector3(0.02, y2 - y1, 0.7), Vector3(s * 1.43, (y1 + y2) * 0.5, z))
			b.box(trim, Vector3(0.04, 0.04, 0.7), Vector3(s * 1.44, 2.66, z))
		b.box(trim, Vector3(0.03, 0.07, bz * 2.0), Vector3(s * 1.46, y1, 0))
		b.box(trim, Vector3(0.03, 0.05, bz * 2.0), Vector3(s * 1.46, y2, 0))
		_label(parent, "BIG LAUREL RAILROAD", Vector3(s * 1.457, 3.18, 0), 0.2, Color(0.82, 0.72, 0.45), Vector3(0, s * PI * 0.5, 0))

	# ends: walls with a door, platforms with railings and steps, couplers
	var gable := _extrude(_arc_cap(2.9, 0.43, 12), 0.04, -0.04)
	for e: float in [-1.0, 1.0]:
		var ez := e * (bz - 0.04)
		b.box(paint, Vector3(1.05, y3 - fy, 0.08), Vector3(-0.925, (fy + y3) * 0.5, ez))
		b.box(paint, Vector3(1.05, y3 - fy, 0.08), Vector3(0.925, (fy + y3) * 0.5, ez))
		b.box(paint, Vector3(0.8, y3 - 3.1, 0.08), Vector3(0, (3.1 + y3) * 0.5, ez))
		b.add(paint, gable, Transform3D(Basis(), Vector3(0, y3, ez)))
		b.box(dark, Vector3(0.78, 1.93, 0.05), Vector3(0, fy + 0.97, e * bz))
		b.box(dark_glass, Vector3(0.45, 0.6, 0.02), Vector3(0, 2.55, e * (bz + 0.03)))
		b.box(dark, Vector3(2.9, 0.08, 0.62), Vector3(0, fy - 0.04, e * 6.1))
		b.box(black, Vector3(2.9, 0.26, 0.14), Vector3(0, fy - 0.21, e * 6.33))
		b.box(black, Vector3(0.26, 0.22, 0.4), Vector3(0, COUPLER_Y, e * 6.3))
		for s: float in [-1.0, 1.0]:
			b.cyl(black, 0.025, 0.025, 1.0, Vector3(s * 1.38, fy + 0.5, e * 6.36), Vector3.ZERO, 6)
			b.cyl(black, 0.02, 0.02, 1.0, Vector3(s * 0.45, fy + 0.5, e * 6.36), Vector3.ZERO, 6)
			b.box(black, Vector3(0.95, 0.04, 0.04), Vector3(s * 0.915, fy + 1.0, e * 6.36))
			b.box(black, Vector3(0.95, 0.03, 0.03), Vector3(s * 0.915, fy + 0.55, e * 6.36))
			b.box(dark, Vector3(0.32, 0.05, 0.5), Vector3(s * 1.3, fy - 0.42, e * 6.1))
			b.box(dark, Vector3(0.32, 0.05, 0.5), Vector3(s * 1.3, fy - 0.8, e * 6.1))
			b.box(black, Vector3(0.03, 0.85, 0.04), Vector3(s * 1.45, fy - 0.42, e * 5.87))
			b.box(black, Vector3(0.03, 0.85, 0.04), Vector3(s * 1.45, fy - 0.42, e * 6.33))
			b.cyl(brass, 0.018, 0.018, 1.3, Vector3(s * 1.48, fy + 0.9, e * 5.75), Vector3.ZERO, 6)

	# roof (covers the platforms), ceiling inside, lamp jacks and a stove pipe
	b.add(tar, _extrude(_arc_band(3.15, 0.5, 0.07, 14), 6.45, -6.45, 40.0), Transform3D(Basis(), Vector3(0, y3, 0)))
	b.add(ceiling, _extrude(_arc_band(2.84, 0.41, 0.02, 12), bz - 0.08, -bz + 0.08, 40.0), Transform3D(Basis(), Vector3(0, y3 - 0.01, 0)))
	for z: float in [-3.5, 0.0, 3.5]:
		b.cyl(black, 0.07, 0.09, 0.22, Vector3(0, y3 + 0.58, z), Vector3.ZERO, 8)
		b.cyl(brass, 0.05, 0.05, 0.25, Vector3(0, y3 + 0.27, z), Vector3.ZERO, 6)
		b.ball(lamp, 0.12, Vector3(0, y3 + 0.1, z), Vector3(1, 0.8, 1), 10)
	b.cyl(black, 0.08, 0.08, 0.6, Vector3(0.55, y3 + 0.65, 4.9), Vector3.ZERO, 8)
	b.cyl(black, 0.16, 0.12, 0.08, Vector3(0.55, y3 + 0.98, 4.9), Vector3.ZERO, 8)

	# walkover benches, one row per window on each side
	for z in wz:
		for s: float in [-1.0, 1.0]:
			b.box(plush, Vector3(0.92, 0.12, 0.46), Vector3(s * 0.86, fy + 0.44, z))
			b.box(plush, Vector3(0.92, 0.5, 0.08), Vector3(s * 0.86, fy + 0.72, z + 0.25), Vector3(0.12, 0, 0))
			b.box(black, Vector3(0.05, 0.4, 0.38), Vector3(s * 0.42, fy + 0.2, z))
	b.bake(parent, "Body")

	var lights: Array = []
	for z: float in [-2.6, 2.6]:
		var l := _omni(parent, Vector3(0, y3 - 0.15, z), Color(1.0, 0.72, 0.42), 1.2, 6.5, 0.5)
		l.name = "CarLight"
		lights.append(l)

	# standing spots in the aisle, each level with a window on one side
	var seats: Array = []
	for i in range(1, 9):
		seats.append(Vector3(0.18 if i % 2 == 0 else -0.18, fy, wz[i]))

	var sb := _body(parent)
	_shape(sb, Vector3(2.9, 3.15, bz * 2.0), Vector3(0, 1.775, 0))
	for e: float in [-1.0, 1.0]:
		_shape(sb, Vector3(2.9, 0.95, 0.62), Vector3(0, 0.675, e * 6.1))
		for s: float in [-1.0, 1.0]:
			_shape(sb, Vector3(0.95, 1.0, 0.05), Vector3(s * 0.915, fy + 0.5, e * 6.36))
	_shape(sb, Vector3(3.15, 0.5, 12.9), Vector3(0, 3.6, 0))
	return {"length": 13.0, "seats": seats, "deck_y": fy, "lights": lights, "window_mat": win, "lamp_mat": lamp,
		"boarding": [Vector3(-1.75, 0, -6.1), Vector3(1.75, 0, -6.1), Vector3(-1.75, 0, 6.1), Vector3(1.75, 0, 6.1)]}


## Passenger car interior lights (and the warm glow on its windows) on or off.
static func set_car_lights(info: Dictionary, on: bool) -> void:
	for l: Node3D in info.get("lights", []):
		l.visible = on
	if info.has("window_mat"):
		(info["window_mat"] as StandardMaterial3D).emission_enabled = on
	if info.has("lamp_mat"):
		(info["lamp_mat"] as StandardMaterial3D).emission_enabled = on


# ============================================================ 4. flatcar
## 12 m x 2.7 m deck at 1.25 m (12.6 m coupler to coupler) with low side boards, stakes, crates and a
## lantern. The front (-Z) end board has a 1 m gap to step across from the coach.
## Returns {length, deck_y, half_w, half_l (usable inner half sizes), lantern, boarding}.
static func flatcar(parent: Node3D) -> Dictionary:
	var dy := 1.25
	var deck := Mats.wood(Color(0.33, 0.26, 0.18))
	var boards := Mats.wood(Color(0.28, 0.22, 0.16))
	var iron := _rust(Color(0.06, 0.055, 0.05))
	var black := Mats.solid(Color(0.05, 0.05, 0.055), 0.7, 0.55)
	var crate_m := Mats.wood(Color(0.45, 0.33, 0.2))
	var band := Mats.solid(Color(0.14, 0.12, 0.1), 0.7, 0.4)
	var b := Batch.new()
	var sb := _body(parent)
	b.box(deck, Vector3(2.7, 0.1, 12.0), Vector3(0, dy - 0.05, 0))
	for s: float in [-1.0, 1.0]:
		b.box(iron, Vector3(0.14, 0.3, 12.0), Vector3(s * 1.28, dy - 0.25, 0))
	b.box(iron, Vector3(0.45, 0.35, 12.0), Vector3(0, dy - 0.28, 0))
	b.box(iron, Vector3(0.4, 0.3, 6.0), Vector3(0, dy - 0.58, 0))
	for e: float in [-1.0, 1.0]:
		b.box(iron, Vector3(2.7, 0.3, 0.18), Vector3(0, dy - 0.25, e * 5.95))
		b.box(black, Vector3(0.26, 0.22, 0.45), Vector3(0, COUPLER_Y, e * 6.08))
	for zc: float in [-4.4, 4.4]:
		_truck(b, iron, black, zc, 0.42, 0.65)
	# side and end boards (two planks, 0.5 m)
	for k in range(2):
		var y := dy + 0.125 + k * 0.25
		for s: float in [-1.0, 1.0]:
			b.box(boards, Vector3(0.06, 0.23, 12.0), Vector3(s * 1.27, y, 0))
			b.box(boards, Vector3(0.74, 0.23, 0.06), Vector3(s * 0.87, y, -5.97))
		b.box(boards, Vector3(2.48, 0.23, 0.06), Vector3(0, y, 5.97))
	for s: float in [-1.0, 1.0]:
		for e: float in [-1.0, 1.0]:
			b.box(boards, Vector3(0.1, 0.6, 0.1), Vector3(s * 1.27, dy + 0.3, e * 5.97))
		b.box(boards, Vector3(0.08, 0.6, 0.08), Vector3(s * 0.5, dy + 0.3, -5.97))
	# stakes in their pockets (MultiMesh)
	var stakes: Array[Transform3D] = []
	for s: float in [-1.0, 1.0]:
		for k in range(8):
			var z := -5.25 + k * 1.5
			stakes.append(Transform3D(Basis.from_euler(Vector3(0, 0, s * 0.03)), Vector3(s * 1.37, dy + 0.12, z)))
			b.box(black, Vector3(0.14, 0.12, 0.16), Vector3(s * 1.38, dy - 0.16, z))
	_multi(parent, _box_mesh(Vector3(0.1, 0.85, 0.1)), boards, stakes)
	# cargo
	var cargo: Array = [[Vector3(0.9, 0.8, 0.9), Vector3(0.62, 0.0, 4.75), 0.1], [Vector3(0.75, 0.6, 0.7), Vector3(-0.68, 0.0, 5.2), -0.25],
		[Vector3(0.8, 0.6, 0.8), Vector3(0.65, 0.0, -4.9), 0.15], [Vector3(0.55, 0.42, 0.55), Vector3(0.6, 0.8, 4.72), 0.55]]
	for c: Array in cargo:
		var size: Vector3 = c[0]
		var p: Vector3 = c[1]
		var yaw: float = c[2]
		var pos := Vector3(p.x, dy + p.y + size.y * 0.5, p.z)
		var rot := Vector3(0, yaw, 0)
		b.box(crate_m, size, pos, rot)
		b.box(band, Vector3(size.x + 0.02, 0.05, size.z + 0.02), pos + Vector3(0, size.y * 0.32, 0), rot)
		b.box(band, Vector3(size.x + 0.02, 0.05, size.z + 0.02), pos - Vector3(0, size.y * 0.32, 0), rot)
		_shape(sb, size, pos, rot)
	b.cyl(iron, 0.29, 0.29, 0.85, Vector3(-0.78, dy + 0.425, -5.15), Vector3.ZERO, 14)
	b.cyl(black, 0.3, 0.3, 0.04, Vector3(-0.78, dy + 0.2, -5.15), Vector3.ZERO, 14)
	b.cyl(black, 0.3, 0.3, 0.04, Vector3(-0.78, dy + 0.65, -5.15), Vector3.ZERO, 14)
	_shape(sb, Vector3(0.58, 0.85, 0.58), Vector3(-0.78, dy + 0.425, -5.15))
	# brake staff at the rear corner
	b.cyl(black, 0.025, 0.025, 1.1, Vector3(-1.05, dy + 0.55, 5.85), Vector3.ZERO, 6)
	var bw := TorusMesh.new()
	bw.inner_radius = 0.19
	bw.outer_radius = 0.23
	bw.rings = 16
	bw.ring_segments = 4
	b.add(black, bw, Transform3D(Basis(), Vector3(-1.05, dy + 1.1, 5.85)))
	b.bake(parent, "Body")
	var lantern := _lantern(parent, Vector3(0.65, dy + 0.6, -4.9), 0.9, 7.0)

	_shape(sb, Vector3(2.7, 1.0, 12.0), Vector3(0, dy - 0.5, 0))
	for s: float in [-1.0, 1.0]:
		_shape(sb, Vector3(0.1, 0.5, 12.0), Vector3(s * 1.28, dy + 0.25, 0))
		_shape(sb, Vector3(0.74, 0.5, 0.08), Vector3(s * 0.87, dy + 0.25, -5.97))
	_shape(sb, Vector3(2.66, 0.5, 0.08), Vector3(0, dy + 0.25, 5.97))
	return {"length": 12.6, "deck_y": dy, "half_w": 1.15, "half_l": 5.85, "lantern": lantern,
		"boarding": [Vector3(-1.75, 0, -5.4), Vector3(1.75, 0, -5.4), Vector3(-1.75, 0, 5.4), Vector3(1.75, 0, 5.4)]}


# ============================================================ 5. rails
## Builds track along `pts`, a world-space polyline of rail-top centre points (parent at the world origin).
## Two steel rails, ties every 0.7 m and a 3.2 m ballast strip (top 0.2 m under the rail top, 0.5 m deep),
## all MultiMesh, split into ~40 m chunks so off-screen track is culled. No collision. Returns {length}.
static func rails(parent: Node3D, pts: PackedVector3Array) -> Dictionary:
	var n := pts.size()
	if n < 2:
		return {"length": 0.0}
	var steel := Mats.solid(Color(0.22, 0.17, 0.13), 0.55, 0.7)
	var tie_mat := Mats.wood(Color(0.2, 0.15, 0.11))
	var gravel := _gravel()
	var rail_mesh := _box_mesh(Vector3(0.075, 0.15, 1.0))
	var tie_mesh := _box_mesh(Vector3(2.6, 0.16, 0.23))
	var bal_mesh := _extrude(PackedVector2Array([Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(2.15, -0.5), Vector2(-2.15, -0.5)]), 0.5, -0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var rail_xf: Array[Transform3D] = []
	var tie_xf: Array[Transform3D] = []
	var bal_xf: Array[Transform3D] = []
	var total := 0.0
	var chunk := 0.0
	var next_tie := 0.35
	for i in range(n - 1):
		var a := pts[i]
		var c := pts[i + 1]
		var d := c - a
		var l := d.length()
		if l > 0.01:
			var f := d / l
			var right := f.cross(Vector3.UP).normalized()
			var up := right.cross(f)
			var bs := Basis(right, up, -f)
			var mid := (a + c) * 0.5
			for s: float in [-1.0, 1.0]:
				rail_xf.append(Transform3D(Basis(right, up, -f * (l + 0.04)), mid + right * (s * RAIL_X) - up * 0.075))
			bal_xf.append(Transform3D(Basis(right, up, -f * (l + 0.25)), mid - up * 0.2))
			while next_tie <= total + l:
				var p := a + d * ((next_tie - total) / l)
				var jit := Basis(up, rng.randf_range(-0.025, 0.025))
				tie_xf.append(Transform3D(jit * bs, p - up * 0.23 + right * rng.randf_range(-0.04, 0.04)))
				next_tie += 0.7
			total += l
			chunk += l
		if chunk > 40.0 or i == n - 2:
			var node := _node(parent, "Track")
			if not rail_xf.is_empty():
				_multi(node, rail_mesh, steel, rail_xf)
			if not tie_xf.is_empty():
				_multi(node, tie_mesh, tie_mat, tie_xf, PackedColorArray(), false)
			if not bal_xf.is_empty():
				_multi(node, bal_mesh, gravel, bal_xf, PackedColorArray(), false)
			rail_xf = []
			tie_xf = []
			bal_xf = []
			chunk = 0.0
	return {"length": total}


# ============================================================ 7. water tower
## A ~9.8 m wooden tank on a timber trestle with a swinging spout toward local +X: put the track centre
## line about 5.2 m out along +X, parallel to Z. Returns {spout (end of the hanging spout sock),
## spout_pivot (Node3D, swing it about Y), top (roof tip)}.
static func water_tower(parent: Node3D) -> Dictionary:
	var timber := Mats.wood(Color(0.3, 0.22, 0.15))
	var staves := _staves(Color(0.34, 0.25, 0.17))
	var iron := _rust(Color(0.07, 0.06, 0.055))
	var roof := _rust(Color(0.13, 0.1, 0.085))
	var canvas := Mats.solid(Color(0.13, 0.11, 0.08), 0.95)
	var concrete := Mats.solid(Color(0.36, 0.35, 0.33), 0.95)
	var b := Batch.new()
	var sb := _body(parent)
	var top_y := 5.2
	var bot: Array[Vector3] = []
	var tops: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		bot.append(Vector3(c.x * 2.3, 0, c.y * 2.3))
		tops.append(Vector3(c.x * 1.75, top_y, c.y * 1.75))
	for k in range(4):
		_bseg(b, timber, bot[k], tops[k], 0.32)
		b.box(concrete, Vector3(0.6, 0.3, 0.6), Vector3(bot[k].x, 0.1, bot[k].z))
		_shape_xf(sb, Vector3(0.32, 0.32, bot[k].distance_to(tops[k])), _seg_xf(bot[k], tops[k]))
	# girts and X braces on every face
	for k in range(4):
		var k2 := (k + 1) % 4
		var levels: Array[float] = [0.4, 1.9, 3.5, 5.0]
		for h in levels:
			var t := h / top_y
			_bseg(b, timber, bot[k].lerp(tops[k], t), bot[k2].lerp(tops[k2], t), 0.16, 0.22)
		for j in range(3):
			var t0 := levels[j] / top_y
			var t1 := levels[j + 1] / top_y
			var out := (bot[k] + bot[k2]).normalized() * 0.06
			_bseg(b, timber, bot[k].lerp(tops[k], t0) + out, bot[k2].lerp(tops[k2], t1) + out, 0.12, 0.18)
			_bseg(b, timber, bot[k2].lerp(tops[k2], t0) - out, bot[k].lerp(tops[k], t1) - out, 0.12, 0.18)
	# deck with joists and a solid railing all round (a gap where the ladder comes up): wide enough to walk
	# round the tank and look out (a sniper's perch)
	var dh := 3.1   # half the deck's width: a 0.9 m walkway round the 2.2 m tank
	b.box(timber, Vector3(dh * 2.0, 0.16, dh * 2.0), Vector3(0, top_y + 0.08, 0))
	for z: float in [-dh + 0.2, -1.75, 0.0, 1.75, dh - 0.2]:
		b.box(timber, Vector3(dh * 2.0 - 0.4, 0.24, 0.24), Vector3(0, top_y - 0.12, z))
	_shape(sb, Vector3(dh * 2.0, 0.16, dh * 2.0), Vector3(0, top_y + 0.08, 0))
	var ry := top_y + 1.1
	var gap := 0.55   # half the opening at the top of the ladder (-Z side)
	for side: Array in [[Vector3(1, 0, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, 1)], [Vector3(0, 0, 1), Vector3(1, 0, 0)]]:
		var n: Vector3 = side[0]
		var along: Vector3 = side[1]
		var c := n * (dh - 0.05)
		b.box(timber, (along * dh * 2.0 + Vector3(0.08, 0.08, 0.08)).abs().max(Vector3(0.08, 0.08, 0.08)), c + Vector3(0, ry, 0))
		for k in range(-2, 3):
			b.box(timber, Vector3(0.08, 0.95, 0.08), c + along * (k * dh * 0.48) + Vector3(0, top_y + 0.6, 0))
		_shape(sb, (along * dh * 2.0).abs() + n.abs() * 0.1 + Vector3(0, 1.1, 0), c + Vector3(0, top_y + 0.71, 0))
	for sx: float in [-1.0, 1.0]:   # the ladder side, either side of the opening
		var run := dh - gap
		var c := Vector3(sx * (gap + run * 0.5), 0, -(dh - 0.05))
		b.box(timber, Vector3(run, 0.08, 0.08), c + Vector3(0, ry, 0))
		for k in range(3):
			b.box(timber, Vector3(0.08, 0.95, 0.08), Vector3(sx * (gap + run * k * 0.5), top_y + 0.6, -(dh - 0.05)))
		_shape(sb, Vector3(run, 1.1, 0.1), c + Vector3(0, top_y + 0.71, 0))
	# and an invisible bar across the opening: the ladder is climbed with E, so nobody walks off the edge
	_shape(sb, Vector3(gap * 2.0, 1.1, 0.1), Vector3(0, top_y + 0.71, -(dh - 0.05)))
	# tank, iron hoops, conical tin roof
	var ty0 := top_y + 0.16
	b.cyl(staves, 2.2, 2.2, 3.2, Vector3(0, ty0 + 1.6, 0), Vector3.ZERO, 28)
	for i in range(5):
		b.cyl(iron, 2.235, 2.235, 0.07, Vector3(0, ty0 + 0.3 + i * 0.65, 0), Vector3.ZERO, 28)
	b.cyl(roof, 0.1, 2.45, 1.15, Vector3(0, ty0 + 3.775, 0), Vector3.ZERO, 28)
	b.ball(iron, 0.12, Vector3(0, ty0 + 4.4, 0), Vector3.ONE, 8)
	var tcs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 2.2
	cyl.height = 3.2
	tcs.shape = cyl
	tcs.position = Vector3(0, ty0 + 1.6, 0)
	sb.add_child(tcs)
	# ladder up the -Z face to the opening in the railing (players climb it: Player._climb_step)
	var lad_bot := Vector3(0, 0, -(dh + 0.85))
	var lad_top := Vector3(0, top_y + 0.2, -(dh + 0.2))
	for s: float in [-1.0, 1.0]:
		_bseg(b, timber, lad_bot + Vector3(s * 0.25, 0, 0), lad_top + Vector3(s * 0.25, 0.9, 0.12), 0.07, 0.1)
	for i in range(18):
		var t := (i + 0.5) / 18.0
		b.box(timber, Vector3(0.5, 0.05, 0.05), lad_bot.lerp(lad_top, t))
	# valve box and the swinging spout with its canvas sock and pull rope
	b.box(iron, Vector3(0.45, 0.5, 0.55), Vector3(2.15, ty0 + 0.35, 0))
	b.bake(parent, "Body")
	var piv := _node(parent, "Spout", Vector3(2.3, ty0 + 0.35, 0), Vector3(0, 0, -0.42))
	var sp := Batch.new()
	sp.cyl(iron, 0.15, 0.15, 3.2, Vector3(1.6, 0, 0), Z90, 12)
	sp.cyl(iron, 0.22, 0.22, 0.3, Vector3(0.1, 0, 0), Z90, 12)
	sp.cyl(iron, 0.19, 0.19, 0.08, Vector3(3.2, 0, 0), Z90, 12)
	sp.bake(piv)
	var sock := _node(piv, "Sock", Vector3(3.2, 0, 0), Vector3(0, 0, 0.42))
	var sk := Batch.new()
	sk.cyl(canvas, 0.13, 0.11, 0.9, Vector3(0, -0.45, 0), Vector3.ZERO, 10)
	sk.cyl(canvas, 0.012, 0.012, 2.6, Vector3(0.2, -1.3, 0), Vector3.ZERO, 4)
	sk.box(timber, Vector3(0.05, 0.25, 0.05), Vector3(0.2, -2.65, 0))
	sk.bake(sock)
	var end := piv.transform * Vector3(3.2, 0, 0)
	return {"spout": end + Vector3(0, -0.9, 0), "spout_pivot": piv, "top": Vector3(0, ty0 + 4.35, 0),
		"ladder_bottom": lad_bot, "ladder_top": lad_top, "deck": Vector3(0, top_y + 0.16, -(dh - 0.45)),
		"ladder_out": Vector3(0, 0, -1)}


# ============================================================ 8. station platform
## A raised wooden platform `length` (along Z) x 4 m, 0.9 m high, centred on the origin. The track edge is
## local +X (x = 2.0): put the track centre line about 3.55 m out along +X. Steps lead down off the +Z end.
## Returns {top_y, edge_x, steps (foot of the steps), sign, lamp}.
static func station_platform(parent: Node3D, length: float, station: String = "BIG LAUREL") -> Dictionary:
	var ln := maxf(length, 8.0)
	var h := 0.9
	var deck := Mats.wood(Color(0.31, 0.25, 0.18))
	var skirt := Mats.wood(Color(0.24, 0.18, 0.13))
	var edge := Mats.solid(Color(0.6, 0.56, 0.44), 0.9)
	var green := Mats.solid(Color(0.1, 0.17, 0.12), 0.85)
	var iron := Mats.solid(Color(0.08, 0.08, 0.08), 0.6, 0.6)
	var tin := _rust(Color(0.2, 0.19, 0.17))
	var cream := Color(0.86, 0.8, 0.64)
	var b := Batch.new()
	var sb := _body(parent)
	b.box(deck, Vector3(4.0, 0.1, ln), Vector3(0, h - 0.05, 0))
	b.box(edge, Vector3(0.22, 0.02, ln), Vector3(1.86, h + 0.005, 0))
	for s: float in [-1.0, 1.0]:
		b.box(skirt, Vector3(0.06, h - 0.1, ln), Vector3(s * 1.97, (h - 0.1) * 0.5, 0))
		b.box(skirt, Vector3(4.0, h - 0.1, 0.06), Vector3(0, (h - 0.1) * 0.5, s * (ln * 0.5 - 0.03)))
	var posts: Array[Transform3D] = []
	var np := floori(ln / 2.0)
	for s: float in [-1.0, 1.0]:
		for k in range(np + 1):
			posts.append(Transform3D(Basis(), Vector3(s * 2.0, (h - 0.05) * 0.5, -ln * 0.5 + 0.08 + k * (ln - 0.16) / np)))
	_multi(parent, _box_mesh(Vector3(0.16, h - 0.05, 0.16)), skirt, posts)
	_shape(sb, Vector3(4.0, h, ln), Vector3(0, h * 0.5, 0))
	# steps off the +Z end, with a ramp collider under them (players have no step-up)
	var sx := -0.8
	for k in range(2):
		var top := h - (k + 1) * 0.3
		b.box(deck, Vector3(1.6, top, 0.36), Vector3(sx, top * 0.5, ln * 0.5 + k * 0.36 + 0.18))
	_bseg(b, iron, Vector3(sx - 0.85, h + 0.9, ln * 0.5 - 0.3), Vector3(sx - 0.85, 0.95, ln * 0.5 + 0.75), 0.04)
	b.cyl(iron, 0.025, 0.025, 0.9, Vector3(sx - 0.85, h + 0.45, ln * 0.5 - 0.3), Vector3.ZERO, 6)
	b.cyl(iron, 0.025, 0.025, 0.95, Vector3(sx - 0.85, 0.475, ln * 0.5 + 0.75), Vector3.ZERO, 6)
	var run := 1.0
	_shape(sb, Vector3(1.6, 0.06, sqrt(h * h + run * run)), Vector3(sx, h * 0.5 - 0.03, ln * 0.5 + run * 0.5), Vector3(atan2(h, run), 0, 0))
	# and the same off the -Z end (by the engine, where the yellow light leads). Mirrored, so the
	# ramp's tilt is the opposite sign: it has to go DOWN away from the platform.
	for k in range(2):
		var top := h - (k + 1) * 0.3
		b.box(deck, Vector3(1.6, top, 0.36), Vector3(sx, top * 0.5, -(ln * 0.5 + k * 0.36 + 0.18)))
	_shape(sb, Vector3(1.6, 0.06, sqrt(h * h + run * run)), Vector3(sx, h * 0.5 - 0.03, -(ln * 0.5 + run * 0.5)), Vector3(-atan2(h, run), 0, 0))
	# station name board on two posts, readable from both sides
	var sgx := -0.9
	for z: float in [-1.6, 1.6]:
		b.box(skirt, Vector3(0.12, 2.5, 0.12), Vector3(sgx, h + 1.25, z))
		_shape(sb, Vector3(0.14, 2.5, 0.14), Vector3(sgx, h + 1.25, z))
	b.box(green, Vector3(0.07, 0.62, 3.7), Vector3(sgx, h + 2.15, 0))
	b.box(edge, Vector3(0.09, 0.05, 3.8), Vector3(sgx, h + 2.48, 0))
	b.box(edge, Vector3(0.09, 0.05, 3.8), Vector3(sgx, h + 1.82, 0))
	var sign := _label(parent, station, Vector3(sgx + 0.04, h + 2.15, 0), 0.36, cream, Vector3(0, PI * 0.5, 0))
	_label(parent, station, Vector3(sgx - 0.04, h + 2.15, 0), 0.36, cream, Vector3(0, -PI * 0.5, 0))
	# bench facing the track
	var bz := -ln * 0.25
	b.box(deck, Vector3(0.42, 0.05, 1.8), Vector3(-1.35, h + 0.45, bz))
	b.box(deck, Vector3(0.05, 0.42, 1.8), Vector3(-1.58, h + 0.75, bz), Vector3(0, 0, 0.15))
	for dz: float in [-0.8, 0.8]:
		b.box(iron, Vector3(0.45, 0.45, 0.05), Vector3(-1.38, h + 0.22, bz + dz))
		b.box(iron, Vector3(0.05, 0.5, 0.05), Vector3(-1.58, h + 0.72, bz + dz), Vector3(0, 0, 0.15))
	_shape(sb, Vector3(0.5, 0.5, 1.8), Vector3(-1.35, h + 0.25, bz))
	# lamp post with a weak light
	var lz := ln * 0.5 - 2.2
	b.cyl(iron, 0.06, 0.09, 3.0, Vector3(-1.6, h + 1.5, lz), Vector3.ZERO, 8)
	b.box(iron, Vector3(0.55, 0.05, 0.05), Vector3(-1.38, h + 2.95, lz))
	b.cyl(iron, 0.04, 0.17, 0.12, Vector3(-1.15, h + 2.88, lz), Vector3.ZERO, 8)
	_shape(sb, Vector3(0.2, 3.0, 0.2), Vector3(-1.6, h + 1.5, lz))
	# a couple of milk cans and a trunk
	for p: Vector3 in [Vector3(-1.5, h, 1.6), Vector3(-1.2, h, 2.0)]:
		b.cyl(tin, 0.17, 0.17, 0.45, p + Vector3(0, 0.225, 0), Vector3.ZERO, 12)
		b.cyl(tin, 0.08, 0.15, 0.15, p + Vector3(0, 0.52, 0), Vector3.ZERO, 12)
	b.box(Mats.wood(Color(0.28, 0.16, 0.1)), Vector3(0.9, 0.5, 0.55), Vector3(-1.4, h + 0.25, -ln * 0.25 + 2.0))
	_shape(sb, Vector3(0.9, 0.5, 0.55), Vector3(-1.4, h + 0.25, -ln * 0.25 + 2.0))
	b.bake(parent, "Body")
	var lamp := _omni(parent, Vector3(-1.15, h + 2.72, lz), Color(1.0, 0.74, 0.45), 0.8, 8.0, 0.8)
	lamp.name = "Lamp"
	_noshadow(Mats.ball(lamp, 0.09, Vector3(0, 0.05, 0), Mats.glow(Color(1.0, 0.78, 0.45), 4.0)))
	return {"top_y": h, "edge_x": 2.0, "steps": Vector3(sx, 0, ln * 0.5 + 1.0), "sign": sign, "lamp": lamp}


# ============================================================ 9. railway tunnel portal
## A 14 m x 11 m stone portal with a 5.5 m x 6.5 m arched opening. The face looks toward +Z; the tunnel
## (an unshaded black tube, 30 m deep) runs into -Z. Stone wing walls and a sloping hood flare back from
## the sides and top to hide the terrain cut. Returns {mouth (floor centre of the opening), width, height}.
static func tunnel_portal(parent: Node3D) -> Dictionary:
	var stone := _stone(Color(0.4, 0.38, 0.35))
	var dark_stone := _stone(Color(0.3, 0.29, 0.27))
	var rock := _rock()
	var void_m := _unshaded_black()
	var b := Batch.new()
	var sb := _body(parent)
	var w := 14.0
	var top := 10.2
	var ow := 5.5
	var oh := 6.5
	var d := 1.4
	var r := ow * 0.5
	var spring := oh - r
	var depth := 30.0
	# facade slab: a U-shaped polygon (the opening reaches the ground), extruded 1.4 m
	var poly := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(-r, 0), Vector2(-r, spring)])
	for i in range(1, 24):
		var a := PI - PI * i / 24.0
		poly.append(Vector2(cos(a) * r, spring + sin(a) * r))
	poly.append_array(PackedVector2Array([Vector2(r, spring), Vector2(r, 0), Vector2(w * 0.5, 0), Vector2(w * 0.5, top), Vector2(-w * 0.5, top)]))
	b.add(stone, _extrude(poly, 0.0, -d, 20.0), Transform3D())
	# arch ring of voussoirs (MultiMesh) with a keystone, quoined jambs, pilasters, cornice, parapet
	var vn := 15
	var vxf: Array[Transform3D] = []
	for k in range(vn):
		if k == 7:
			continue
		var a := PI - (k + 0.5) * PI / vn
		vxf.append(Transform3D(Basis(Vector3.BACK, a - PI * 0.5), Vector3(cos(a) * (r + 0.35), spring + sin(a) * (r + 0.35), 0.05)))
	_multi(parent, _box_mesh(Vector3(0.58, 0.7, 0.3)), dark_stone, vxf)
	b.box(dark_stone, Vector3(0.75, 1.05, 0.45), Vector3(0, oh + 0.45, 0.1))
	for s: float in [-1.0, 1.0]:
		for j in range(6):
			var wq := 0.75 if j % 2 == 0 else 0.48
			b.box(dark_stone, Vector3(wq, 0.6, 0.3), Vector3(s * (r + wq * 0.5), 0.31 + j * 0.62, 0.05))
		b.box(stone, Vector3(1.3, top - 0.4, 0.35), Vector3(s * 6.35, (top - 0.4) * 0.5, 0.17))
		_shape(sb, Vector3(1.3, top, 0.35), Vector3(s * 6.35, top * 0.5, 0.17))
	b.box(dark_stone, Vector3(w + 0.6, 0.45, 0.6), Vector3(0, top - 0.2, 0.15))
	b.box(stone, Vector3(w + 0.2, 0.85, d + 0.2), Vector3(0, top + 0.42, -d * 0.5))
	b.box(dark_stone, Vector3(w + 0.6, 0.2, d + 0.5), Vector3(0, top + 0.95, -d * 0.5 + 0.05))
	b.box(dark_stone, Vector3(1.7, 0.65, 0.12), Vector3(0, 8.5, 0.06))
	_label(parent, "1909", Vector3(0, 8.5, 0.125), 0.36, Color(0.72, 0.7, 0.64))
	# the black tube with a rock shell around it
	var tz := -d - depth * 0.5
	for s: float in [-1.0, 1.0]:
		b.box(void_m, Vector3(0.1, oh + 0.1, depth), Vector3(s * (r + 0.05), oh * 0.5, tz))
		b.box(rock, Vector3(0.9, oh + 1.0, depth), Vector3(s * (r + 0.55), (oh + 1.0) * 0.5, tz))
	b.box(void_m, Vector3(ow + 0.2, 0.1, depth), Vector3(0, oh + 0.05, tz))
	b.box(void_m, Vector3(ow + 0.2, 0.02, depth), Vector3(0, 0.01, tz))
	b.box(void_m, Vector3(ow + 0.2, oh + 0.2, 0.1), Vector3(0, oh * 0.5, -d - depth))
	b.box(rock, Vector3(ow + 1.9, 0.9, depth), Vector3(0, oh + 0.55, tz))
	# wing walls flaring back and out from the sides, and a hood sloping up and back from the parapet
	var wing := _extrude(PackedVector2Array([Vector2(0, 0), Vector2(8.0, 0), Vector2(8.0, 8.0), Vector2(0, top + 0.8)]), 0.5, -0.5)
	var ang := deg_to_rad(38.0)
	for s: float in [-1.0, 1.0]:
		var dir := Vector3(s * sin(ang), 0, -cos(ang))
		var bs := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
		var org := Vector3(s * (w * 0.5 - 0.3), 0, -d + 0.4)
		b.add(dark_stone, wing, Transform3D(bs, org))
		_shape(sb, Vector3(8.0, 8.5, 1.0), org + bs * Vector3(4.0, 4.25, 0), bs.get_euler())
	var hood_len := 9.0
	var tilt := 0.32
	b.box(rock, Vector3(w + 4.5, 0.8, hood_len), Vector3(0, top + 0.9 + sin(tilt) * hood_len * 0.5, -d - cos(tilt) * hood_len * 0.5 + 0.3), Vector3(tilt, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var rocks: Array[Transform3D] = []
	for i in range(18):
		var x := rng.randf_range(-w * 0.5 - 1.5, w * 0.5 + 1.5)
		var z := rng.randf_range(-6.0, -1.6)
		var y := top + 1.1 + (-1.6 - z) * tan(tilt)
		var sc := Vector3(rng.randf_range(0.8, 1.8), rng.randf_range(0.5, 1.0), rng.randf_range(0.8, 1.6))
		rocks.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)) * Basis.from_scale(sc), Vector3(x, y, z)))
	_multi(parent, _sphere_mesh(1.0, 8, 4), rock, rocks)
	b.bake(parent, "Portal")
	# colliders: facade around the opening, the tube walls (so nobody walks into the hill), wings
	_shape(sb, Vector3(w * 0.5 - r, top + 1.0, d), Vector3(-(w * 0.5 + r) * 0.5, (top + 1.0) * 0.5, -d * 0.5))
	_shape(sb, Vector3(w * 0.5 - r, top + 1.0, d), Vector3((w * 0.5 + r) * 0.5, (top + 1.0) * 0.5, -d * 0.5))
	_shape(sb, Vector3(ow, top + 1.0 - oh, d), Vector3(0, (top + 1.0 + oh) * 0.5, -d * 0.5))
	for s: float in [-1.0, 1.0]:
		_shape(sb, Vector3(1.0, 0.6, d), Vector3(s * 2.25, 6.2, -d * 0.5))
		_shape(sb, Vector3(0.4, 0.7, d), Vector3(s * 2.55, 5.55, -d * 0.5))
		_shape(sb, Vector3(0.5, oh + 0.5, depth), Vector3(s * (r + 0.25), (oh + 0.5) * 0.5, tz))
	_shape(sb, Vector3(ow + 1.0, 0.5, depth), Vector3(0, oh + 0.25, tz))
	_shape(sb, Vector3(ow + 1.0, oh + 0.5, 0.5), Vector3(0, (oh + 0.5) * 0.5, -d - depth - 0.25))
	return {"mouth": Vector3(0, 0, 0), "width": ow, "height": oh}


# ============================================================ 10. helicopter wreck
## A crashed state-police helicopter on its side, tail boom snapped off, bent blades, glass, debris, a
## scorch mark and a small lingering fire. Returns {case (ground point beside the wreck), fire (Mats.fire
## root, flicker it with Mats.flicker), smoke}.
static func heli_wreck(parent: Node3D) -> Dictionary:
	var white := Mats.solid(Color(0.78, 0.79, 0.8), 0.5, 0.2)
	var blue := Mats.solid(Color(0.07, 0.17, 0.42), 0.5, 0.2)
	var grey := Mats.solid(Color(0.3, 0.31, 0.33), 0.55, 0.6)
	var dark := Mats.solid(Color(0.05, 0.05, 0.05), 0.8)
	var soot := Mats.solid(Color(0.03, 0.028, 0.025), 1.0)
	var glass := Mats.solid(Color(0.07, 0.1, 0.12), 0.05, 0.6)
	var body := _node(parent, "Fuselage", Vector3(0.0, 0.52, 0.0), Vector3(0.08, 0.4, 1.36))
	var b := Batch.new()
	b.ball(white, 1.0, Vector3(0, 1.0, -0.3), Vector3(0.72, 0.8, 1.35), 18)
	b.ball(glass, 1.0, Vector3(0, 0.95, -0.95), Vector3(0.68, 0.68, 0.95), 16)
	b.ball(blue, 1.0, Vector3(0, 0.92, -0.3), Vector3(0.735, 0.13, 1.37), 18)
	b.box(white, Vector3(0.06, 0.05, 0.95), Vector3(0, 1.45, -1.64), Vector3(-0.62, 0, 0))
	b.ball(white, 1.0, Vector3(0, 0.52, -0.15), Vector3(0.62, 0.32, 1.15), 14)
	b.cyl(white, 0.28, 0.6, 1.0, Vector3(0, 1.2, 1.1), X90, 14)
	b.ball(white, 1.0, Vector3(0, 1.78, 0.55), Vector3(0.45, 0.32, 0.95), 14)
	b.box(soot, Vector3(0.6, 0.26, 0.6), Vector3(0, 1.98, 0.95))
	b.cyl(dark, 0.12, 0.15, 0.4, Vector3(0, 1.85, 1.5), X90, 8)
	b.cyl(grey, 0.08, 0.08, 0.45, Vector3(0, 2.3, 0.15), Vector3.ZERO, 8)
	b.box(grey, Vector3(0.4, 0.16, 0.4), Vector3(0, 2.55, 0.15))
	b.cyl(white, 0.2, 0.26, 0.9, Vector3(0, 1.22, 2.0), X90, 12)
	for i in range(5):
		var a := TAU * i / 5.0
		b.box(white, Vector3(0.08, 0.04, 0.3), Vector3(cos(a) * 0.17, 1.22 + sin(a) * 0.17, 2.5), Vector3(0.3 * cos(a), 0, a))
	for s: float in [-1.0, 1.0]:
		b.cyl(grey, 0.04, 0.04, 2.7, Vector3(s * 0.75, -0.12, -0.2), X90, 8)
		for z: float in [-0.9, 0.6]:
			_bseg(b, grey, Vector3(s * 0.74, -0.1, z), Vector3(s * 0.48, 0.35, z), 0.06)
	b.box(white, Vector3(0.04, 0.75, 1.1), Vector3(0.72, 1.05, -0.45))
	b.box(blue, Vector3(0.045, 0.14, 1.1), Vector3(0.725, 0.9, -0.45))
	b.bake(body)
	_label(body, "STATE POLICE", Vector3(0.748, 1.22, -0.45), 0.13, Color(0.07, 0.17, 0.42), Vector3(0, PI * 0.5, 0))
	var bsb := _body(body)
	_shape(bsb, Vector3(1.45, 1.6, 2.7), Vector3(0, 1.0, -0.3))
	_shape(bsb, Vector3(0.9, 0.5, 1.5), Vector3(0, 1.85, 0.55))

	# bent and broken rotor blades, the snapped tail boom, a door, debris and glass
	var w := Batch.new()
	var blade := Mats.solid(Color(0.12, 0.12, 0.13), 0.6, 0.4)
	var hub := body.transform * Vector3(0, 2.6, 0.15)
	var k1 := hub + Vector3(0.2, 1.6, 0.6)
	_bseg(w, blade, hub, k1, 0.28, 0.05, Vector3.RIGHT)
	_bseg(w, blade, k1, k1 + Vector3(0.6, 0.45, 2.4), 0.28, 0.05, Vector3.RIGHT)
	var k2 := Vector3(hub.x - 0.3, 0.07, hub.z - 0.6)
	_bseg(w, blade, hub, k2, 0.28, 0.05, Vector3.RIGHT)
	_bseg(w, blade, k2, Vector3(hub.x - 1.3, 0.05, hub.z - 4.4), 0.28, 0.05)
	_bseg(w, blade, Vector3(-4.6, 0.04, -2.4), Vector3(-5.6, 0.04, 0.2), 0.28, 0.05)
	var door := Vector3(2.7, 0.03, -1.6)
	w.box(white, Vector3(1.0, 0.04, 1.15), door, Vector3(0, 0.3, 0))
	w.box(blue, Vector3(1.0, 0.045, 0.14), door + Vector3(0, 0.0, 0.25), Vector3(0, 0.3, 0))
	w.bake(parent, "Wreckage")
	var tail := _node(parent, "TailBoom", Vector3(-1.4, 0.0, 6.2), Vector3(0, 0.75, 0.25))
	var t := Batch.new()
	t.cyl(white, 0.12, 0.2, 4.0, Vector3(0, 0.2, 0), X90, 12)
	t.cyl(blue, 0.18, 0.2, 1.2, Vector3(0, 0.2, -0.9), X90, 12)
	t.box(white, Vector3(0.05, 1.1, 0.6), Vector3(0, 0.7, 1.9), Vector3(-0.35, 0, 0))
	t.box(white, Vector3(1.3, 0.04, 0.32), Vector3(0, 0.22, 1.2))
	t.box(dark, Vector3(0.04, 0.9, 0.1), Vector3(0.1, 0.9, 2.05), Vector3(0, 0, 0.6))
	for i in range(4):
		var a := TAU * i / 4.0 + 0.4
		t.box(white, Vector3(0.07, 0.04, 0.28), Vector3(cos(a) * 0.17, 0.2 + sin(a) * 0.17, -2.05), Vector3(0.4 * sin(a), 0, a))
	t.bake(tail)
	_label(tail, "STATE POLICE", Vector3(0.205, 0.22, 0.35), 0.1, Color(0.07, 0.17, 0.42), Vector3(0, PI * 0.5, 0))
	add_solid(tail, Vector3(0.45, 0.45, 4.0), Vector3(0, 0.2, 0))

	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var dxf: Array[Transform3D] = []
	var dcol := PackedColorArray()
	var palette: Array[Color] = [Color(0.7, 0.71, 0.72), Color(0.07, 0.17, 0.42), Color(0.3, 0.31, 0.33), Color(0.05, 0.05, 0.05), Color(0.45, 0.46, 0.48), Color(0.12, 0.11, 0.1)]
	for i in range(26):
		var a := rng.randf() * TAU
		var dist := rng.randf_range(1.6, 6.0)
		var sc := Vector3(rng.randf_range(0.05, 0.3), rng.randf_range(0.02, 0.06), rng.randf_range(0.05, 0.25))
		var bs := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))) * Basis.from_scale(sc)
		dxf.append(Transform3D(bs, Vector3(cos(a) * dist, sc.y * 0.5, sin(a) * dist * 1.2 + 1.0)))
		dcol.append(palette[i % palette.size()])
	var dm := StandardMaterial3D.new()
	dm.vertex_color_use_as_albedo = true
	dm.roughness = 0.6
	dm.metallic = 0.3
	_multi(parent, _box_mesh(Vector3.ONE), dm, dxf, dcol)
	var nose := body.transform * Vector3(0, 0.9, -1.8)
	var gxf: Array[Transform3D] = []
	for i in range(34):
		var p := Vector3(nose.x + rng.randf_range(-1.6, 1.6), 0.012, nose.z + rng.randf_range(-2.0, 0.6))
		var sc := Vector3(rng.randf_range(0.04, 0.16), 0.01, rng.randf_range(0.04, 0.14))
		gxf.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)) * Basis.from_scale(sc), p))
	_multi(parent, _box_mesh(Vector3.ONE), Mats.solid(Color(0.55, 0.62, 0.66), 0.05, 0.7), gxf, PackedColorArray(), false)

	# scorch mark (decal) and the fire in the engine bay
	var dec := Decal.new()
	dec.size = Vector3(8.0, 3.0, 9.0)
	dec.position = Vector3(-0.6, 0.0, 1.0)
	dec.texture_albedo = Mats.splat_texture()
	dec.modulate = Color(0.03, 0.025, 0.02, 0.92)
	dec.albedo_mix = 1.0
	dec.upper_fade = 0.3
	dec.lower_fade = 0.3
	parent.add_child(dec)
	var fp := body.transform * Vector3(0, 2.0, 0.9)
	var fire := Mats.fire(parent, 0.7, true)
	fire.position = fp
	var smoke := _smoke(parent, fp + Vector3(0, 0.6, 0), 0.7, true)
	return {"case": Vector3(2.1, 0, 1.2), "fire": fire, "smoke": smoke}


# ============================================================ 11. coal mine entrance
## A timber-framed drift mouth (frame 3.4 m x 3 m) with an 8 m tunnel of timber sets, plank walls and roof,
## a dim lantern at the back, mine rails, an ore cart and a "BIG LAUREL COAL No.2" sign. The entrance faces
## +Z, the tunnel runs to z = -8 with its floor at y = 0. Rock wing walls angle out in front of the mouth.
## Returns {inside (floor near the back), stone (ground just outside for an offering stone), mouth, lantern}.
static func mine_portal(parent: Node3D, sign_text: String = "BIG LAUREL COAL No.2") -> Dictionary:
	var timber := Mats.wood(Color(0.27, 0.2, 0.13))
	var old := Mats.wood(Color(0.19, 0.14, 0.1))
	var sooty := Mats.wood(Color(0.085, 0.065, 0.05))   # inside: dark enough to read as unlit
	var rock := _rock()
	var coal := _coal()
	var dirt := Mats.solid(Color(0.05, 0.045, 0.04), 1.0)
	var iron := _rust(Color(0.09, 0.07, 0.06))
	var sign_m := Mats.wood(Color(0.36, 0.3, 0.22))
	var b := Batch.new()
	var sb := _body(parent)
	var depth := 8.0
	# entrance frame
	for s: float in [-1.0, 1.0]:
		b.box(timber, Vector3(0.32, 2.65, 0.36), Vector3(s * 1.54, 1.325, 0.0))
		_shape(sb, Vector3(0.32, 2.65, 0.36), Vector3(s * 1.54, 1.325, 0.0))
	b.box(timber, Vector3(3.6, 0.36, 0.4), Vector3(0, 2.83, 0.0))
	# timber sets (MultiMesh)
	var pxf: Array[Transform3D] = []
	var cxf: Array[Transform3D] = []
	for k in range(6):
		var z := -1.2 - k * 1.25
		for s: float in [-1.0, 1.0]:
			pxf.append(Transform3D(Basis.from_euler(Vector3(0, 0, s * 0.03)), Vector3(s * 1.4, 1.35, z)))
		cxf.append(Transform3D(Basis(), Vector3(0, 2.83, z)))
	_multi(parent, _box_mesh(Vector3(0.24, 2.7, 0.24)), sooty, pxf)
	_multi(parent, _box_mesh(Vector3(3.1, 0.26, 0.26)), sooty, cxf)
	# lagging walls and roof, rock shell, coal face at the back with some fallen rock, dirt floor
	for s: float in [-1.0, 1.0]:
		b.box(sooty, Vector3(0.06, 2.95, depth), Vector3(s * 1.56, 1.475, -depth * 0.5))
		b.box(rock, Vector3(0.8, 3.6, depth + 0.4), Vector3(s * 2.0, 1.8, -depth * 0.5 - 0.2))
	b.box(sooty, Vector3(3.2, 0.06, depth), Vector3(0, 3.0, -depth * 0.5))
	b.box(rock, Vector3(4.8, 0.9, depth + 0.4), Vector3(0, 3.48, -depth * 0.5 - 0.2))
	b.box(coal, Vector3(3.2, 3.0, 0.3), Vector3(0, 1.5, -depth - 0.1))
	b.box(dirt, Vector3(3.1, 0.04, depth + 0.2), Vector3(0, 0.0, -depth * 0.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var rubble: Array[Transform3D] = []
	for i in range(12):
		var sc := Vector3(rng.randf_range(0.2, 0.55), rng.randf_range(0.15, 0.4), rng.randf_range(0.2, 0.5))
		rubble.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)) * Basis.from_scale(sc),
			Vector3(rng.randf_range(-1.1, 1.1), sc.y * 0.5, rng.randf_range(-7.9, -7.2))))
	_multi(parent, _sphere_mesh(1.0, 7, 4), rock, rubble)
	# narrow-gauge rails running in, ties, a bumper at the end
	var rz0 := -depth + 0.6
	var rz1 := 5.0
	var txf: Array[Transform3D] = []
	var z := rz0
	while z < rz1:
		txf.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf_range(-0.05, 0.05), 0)), Vector3(0, 0.055, z)))
		z += 0.6
	_multi(parent, _box_mesh(Vector3(0.95, 0.07, 0.14)), old, txf, PackedColorArray(), false)
	for s: float in [-1.0, 1.0]:
		b.box(iron, Vector3(0.045, 0.07, rz1 - rz0), Vector3(s * 0.31, 0.125, (rz0 + rz1) * 0.5))
	b.box(old, Vector3(0.9, 0.25, 0.2), Vector3(0, 0.3, rz0 - 0.1))
	# the sign on the frame head
	for s: float in [-1.0, 1.0]:
		b.box(timber, Vector3(0.1, 0.6, 0.08), Vector3(s * 1.2, 3.25, 0.2))
	b.box(sign_m, Vector3(3.3, 0.48, 0.06), Vector3(0, 3.3, 0.26), Vector3(-0.05, 0, 0.02))
	_label(parent, sign_text, Vector3(0, 3.3, 0.295), 0.21, Color(0.86, 0.82, 0.72), Vector3(-0.05, 0, 0.02))
	# rocky hood over the mouth and wing walls angled out in front of it
	b.box(rock, Vector3(5.4, 1.4, 3.0), Vector3(0, 3.85, -1.55))
	var wing := _extrude(PackedVector2Array([Vector2(0, 0), Vector2(3.8, 0), Vector2(3.8, 1.0), Vector2(0, 4.3)]), 0.35, -0.35)
	var ang := deg_to_rad(40.0)
	var boulders: Array[Transform3D] = []
	for s: float in [-1.0, 1.0]:
		var dir := Vector3(s * sin(ang), 0, cos(ang))
		var bs := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
		var org := Vector3(s * 1.95, 0, -0.1)
		b.add(rock, wing, Transform3D(bs, org))
		_shape(sb, Vector3(3.8, 1.0, 0.7), org + bs * Vector3(1.9, 0.5, 0), bs.get_euler())
		_shape(sb, Vector3(2.0, 3.3, 0.7), org + bs * Vector3(1.0, 2.65, 0), bs.get_euler())
		var outward := bs.z * -s
		for i in range(6):
			var along := rng.randf_range(0.2, 3.6)
			var hy := lerpf(4.1, 0.9, along / 3.8) * rng.randf_range(0.3, 0.9)
			var sc := Vector3.ONE * rng.randf_range(0.35, 0.7)
			boulders.append(Transform3D(Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, 0)) * Basis.from_scale(sc), org + dir * along + outward * 0.3 + Vector3(0, hy, 0)))
	for i in range(7):
		var sc := Vector3(rng.randf_range(0.5, 1.0), rng.randf_range(0.4, 0.7), rng.randf_range(0.5, 0.9))
		boulders.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)) * Basis.from_scale(sc), Vector3(rng.randf_range(-2.6, 2.6), 4.5, rng.randf_range(-2.8, -0.4))))
	_multi(parent, _sphere_mesh(1.0, 8, 4), rock, boulders)
	b.bake(parent, "Mine")
	# ore cart on the rails outside
	var cart := _node(parent, "OreCart", Vector3(0.05, 0, 3.4), Vector3(0, 0.12, 0))
	_ore_cart(cart)
	# dim lantern hanging near the back
	var lantern := _lantern(parent, Vector3(0.95, 2.15, -7.3), 0.5, 5.5)
	# colliders: walls, roof, back, floor
	for s: float in [-1.0, 1.0]:
		_shape(sb, Vector3(0.6, 3.3, depth + 0.2), Vector3(s * 1.58, 1.65, -depth * 0.5 - 0.1))
	_shape(sb, Vector3(3.8, 0.6, depth + 0.2), Vector3(0, 3.0, -depth * 0.5 - 0.1))
	_shape(sb, Vector3(3.8, 3.3, 0.4), Vector3(0, 1.65, -depth))
	_shape(sb, Vector3(3.8, 0.3, depth + 0.6), Vector3(0, -0.15, -depth * 0.5))
	_shape(sb, Vector3(3.6, 0.4, 0.4), Vector3(0, 2.83, 0.0))
	return {"inside": Vector3(0, 0, -7.0), "stone": Vector3(-1.1, 0, 1.4), "mouth": Vector3(0, 0, 0), "lantern": lantern}


static func _ore_cart(parent: Node3D) -> void:
	var iron := _rust(Color(0.13, 0.08, 0.06))
	var black := Mats.solid(Color(0.06, 0.06, 0.06), 0.7, 0.5)
	var b := Batch.new()
	var y0 := 0.5
	var y1 := 1.1
	var tw := 0.95
	var bw := 0.72
	var tl := 1.35
	var bl := 1.1
	b.box(iron, Vector3(bw, 0.05, bl), Vector3(0, y0, 0))
	var sa := atan2((tw - bw) * 0.5, y1 - y0)
	var la := atan2((tl - bl) * 0.5, y1 - y0)
	for s: float in [-1.0, 1.0]:
		b.box(iron, Vector3(0.05, y1 - y0 + 0.04, (tl + bl) * 0.5), Vector3(s * (tw + bw) * 0.25, (y0 + y1) * 0.5, 0), Vector3(0, 0, -s * sa))
		b.box(iron, Vector3((tw + bw) * 0.5, y1 - y0 + 0.04, 0.05), Vector3(0, (y0 + y1) * 0.5, s * (tl + bl) * 0.25), Vector3(s * la, 0, 0))
		b.box(black, Vector3(0.07, 0.07, tl + 0.05), Vector3(s * tw * 0.5, y1, 0))
		b.box(black, Vector3(tw + 0.05, 0.07, 0.07), Vector3(0, y1, s * tl * 0.5))
		for zz: float in [-0.38, 0.38]:
			b.cyl(black, 0.15, 0.15, 0.08, Vector3(s * 0.31, 0.31, zz), Z90, 12)
			b.box(black, Vector3(0.1, 0.12, 0.16), Vector3(s * 0.4, 0.4, zz))
	b.box(black, Vector3(0.6, 0.12, 1.2), Vector3(0, 0.44, 0))
	b.bake(parent)
	var coal := MeshInstance3D.new()
	coal.mesh = _sphere_mesh(1.0, 10, 4, true)
	coal.material_override = _coal()
	coal.position = Vector3(0, 0.98, 0)
	coal.scale = Vector3(0.44, 0.22, 0.62)
	parent.add_child(coal)
	add_solid(parent, Vector3(1.0, 1.1, 1.4), Vector3(0, 0.55, 0))


# ============================================================ 12. coal tipple
## A weathered timber tipple about 7.2 m tall: a screening house on posts, a chute toward +X and a covered
## conveyor down to -X, with coal heaps around it. Returns {heaps: local positions of the 4 heaps}.
static func coal_tipple(parent: Node3D) -> Dictionary:
	var timber := Mats.wood(Color(0.3, 0.27, 0.22))
	var dark := Mats.wood(Color(0.2, 0.17, 0.14))
	var tin := _rust(Color(0.2, 0.14, 0.1))
	var black := Mats.solid(Color(0.03, 0.03, 0.03), 1.0)
	var b := Batch.new()
	var sb := _body(parent)
	var hy := 3.8
	for x: float in [-2.2, 0.0, 2.2]:
		for z: float in [-1.8, 1.8]:
			b.box(timber, Vector3(0.3, hy, 0.3), Vector3(x, hy * 0.5, z))
			_shape(sb, Vector3(0.3, hy, 0.3), Vector3(x, hy * 0.5, z))
		_bseg(b, timber, Vector3(x + 0.05, 0.3, -1.8), Vector3(x + 0.05, 2.0, 1.8), 0.12, 0.2)
		_bseg(b, timber, Vector3(x - 0.05, 0.3, 1.8), Vector3(x - 0.05, 2.0, -1.8), 0.12, 0.2)
		_bseg(b, timber, Vector3(x + 0.05, 2.0, -1.8), Vector3(x + 0.05, hy - 0.2, 1.8), 0.12, 0.2)
		_bseg(b, timber, Vector3(x - 0.05, 2.0, 1.8), Vector3(x - 0.05, hy - 0.2, -1.8), 0.12, 0.2)
		b.box(timber, Vector3(0.2, 0.22, 3.9), Vector3(x, 2.0, 0))
	for z: float in [-1.8, 1.8]:
		b.box(timber, Vector3(4.8, 0.22, 0.2), Vector3(0, 2.0, z))
		b.box(timber, Vector3(5.0, 0.26, 0.24), Vector3(0, hy - 0.13, z))
	# screening house: plank walls with dark windows and missing boards, rusty tin gable roof
	b.box(dark, Vector3(5.4, 0.2, 4.2), Vector3(0, hy + 0.1, 0))
	_shape(sb, Vector3(5.4, 0.2, 4.2), Vector3(0, hy + 0.1, 0))
	var wh := 2.3
	for s: float in [-1.0, 1.0]:
		b.box(timber, Vector3(5.4, wh, 0.08), Vector3(0, hy + 0.2 + wh * 0.5, s * 2.06))
		b.box(timber, Vector3(0.08, wh, 4.2), Vector3(s * 2.66, hy + 0.2 + wh * 0.5, 0))
		for x: float in [-1.5, 0.3, 1.7]:
			b.box(black, Vector3(0.7, 0.55, 0.02), Vector3(x, hy + 1.5, s * 2.105))
		b.box(black, Vector3(0.18, 1.4, 0.02), Vector3(-0.6, hy + 0.9, s * 2.105))
		b.box(black, Vector3(0.02, 0.5, 0.8), Vector3(s * 2.705, hy + 1.5, 0.9))
	var prism := PrismMesh.new()
	prism.size = Vector3(4.7, 0.9, 5.9)
	b.add(tin, prism, Transform3D(Basis.from_euler(Vector3(0, PI * 0.5, 0)), Vector3(0, hy + 0.2 + wh + 0.45, 0)))
	# chute toward +X and its leg
	var c0 := Vector3(2.7, hy + 0.5, 0)
	var c1 := Vector3(6.4, 1.7, 0)
	_bseg(b, tin, c0, c1, 0.8, 0.05)
	for s: float in [-1.0, 1.0]:
		_bseg(b, tin, c0 + Vector3(0, 0.17, s * 0.4), c1 + Vector3(0, 0.17, s * 0.4), 0.05, 0.35)
	b.box(timber, Vector3(0.2, 1.65, 0.2), Vector3(6.1, 0.82, 0))
	_bseg(b, timber, Vector3(6.1, 0.2, 0.6), Vector3(6.1, 1.5, 0), 0.1)
	_shape(sb, Vector3(0.25, 1.65, 0.25), Vector3(6.1, 0.82, 0))
	# covered conveyor gallery down to -X on two trestles
	var g0 := Vector3(-2.7, hy + 0.6, 0)
	var g1 := Vector3(-9.2, 0.75, 0)
	var u := (g1 - g0).normalized()
	var nrm := Vector3(u.y, -u.x, 0)
	if nrm.y < 0.0:
		nrm = -nrm
	_bseg(b, timber, g0, g1, 1.3, 1.4)
	_bseg(b, tin, g0 + nrm * 0.74, g1 + nrm * 0.74, 1.55, 0.06)
	_shape_xf(sb, Vector3(1.3, 1.4, g0.distance_to(g1)), _seg_xf(g0, g1))
	for x: float in [-5.0, -7.4]:
		var t := (x - g0.x) / (g1.x - g0.x)
		var yb := lerpf(g0.y, g1.y, t) - 0.75
		for s: float in [-1.0, 1.0]:
			b.box(timber, Vector3(0.22, yb, 0.22), Vector3(x, yb * 0.5, s * 0.55))
		b.box(timber, Vector3(0.2, 0.2, 1.4), Vector3(x, yb - 0.1, 0))
		_shape(sb, Vector3(0.3, yb, 1.3), Vector3(x, yb * 0.5, 0))
	b.bake(parent, "Tipple")
	var heaps: Array = [Vector3(6.9, 0, 0.2), Vector3(0.3, 0, 0.4), Vector3(3.6, 0, 3.4), Vector3(-1.8, 0, -3.6)]
	var sizes: Array[float] = [1.8, 1.3, 1.0, 0.9]
	for i in range(heaps.size()):
		var hn := _node(parent, "CoalHeap", heaps[i])
		coal_heap(hn, sizes[i])
	return {"heaps": heaps}


# ============================================================ 13. UFO
## A classic dull-silver saucer about 9.3 m wide, centred on the origin (it hovers; no ground). The beam is
## a 14 m additive cone straight down from the belly (toggle beam.visible). Returns {lights (rim light
## meshes), beam (Node3D), glow (OmniLight3D), body (the wobbling saucer)}. Call animate_ufo every frame.
static func ufo(parent: Node3D) -> Dictionary:
	var silver := Mats.solid(Color(0.5, 0.52, 0.55), 0.38, 0.85)
	var dark := Mats.solid(Color(0.16, 0.17, 0.19), 0.5, 0.8)
	var green := Color(0.35, 1.0, 0.55)
	var body := _node(parent, "Saucer")
	var b := Batch.new()
	b.cyl(silver, 4.5, 2.3, 0.9, Vector3(0, -0.45, 0), Vector3.ZERO, 40)
	b.cyl(dark, 4.62, 4.62, 0.2, Vector3.ZERO, Vector3.ZERO, 40)
	b.cyl(silver, 2.3, 4.5, 0.7, Vector3(0, 0.45, 0), Vector3.ZERO, 40)
	b.cyl(dark, 2.35, 2.35, 0.08, Vector3(0, 0.82, 0), Vector3.ZERO, 32)
	b.cyl(dark, 1.75, 1.75, 0.1, Vector3(0, -0.92, 0), Vector3.ZERO, 32)
	for i in range(16):
		var a := TAU * i / 16.0
		b.box(dark, Vector3(0.05, 0.04, 2.1), Vector3(cos(a) * 3.4, 0.47, sin(a) * 3.4), Vector3(-0.32, -a + PI * 0.5, 0))
	b.bake(body)
	var dome := StandardMaterial3D.new()
	dome.albedo_color = Color(0.1, 0.18, 0.18, 0.75)
	dome.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome.metallic = 0.6
	dome.roughness = 0.1
	dome.emission_enabled = true
	dome.emission = Color(0.25, 0.9, 0.6)
	dome.emission_energy_multiplier = 0.35
	Mats.ball(body, 1.7, Vector3(0, 0.82, 0), dome, Vector3(1, 0.62, 1), 24)
	_noshadow(Mats.cyl(body, 1.45, 1.45, 0.06, Vector3(0, -0.96, 0), Mats.unique_glow(green, 4.0), Vector3.ZERO, 32))
	var lights: Array = []
	for i in range(12):
		var a := TAU * i / 12.0
		var m := Mats.unique_glow(Color.from_hsv(float(i) / 12.0, 0.75, 1.0), 4.0)
		var mi := Mats.ball(body, 0.21, Vector3(cos(a) * 4.66, 0, sin(a) * 4.66), m, Vector3.ONE, 8)
		_noshadow(mi)
		lights.append(mi)
	var glow := _omni(body, Vector3(0, -1.8, 0), green, 3.0, 16.0, 2.0)
	glow.name = "Glow"
	# the beam: two nested additive cones that fade toward the ground
	var beam := _node(parent, "Beam", Vector3(0, -0.95, 0))
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.25, Color(1, 1, 1, 0.55))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 4
	gt.height = 64
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 0.5)
	for c: Array in [[1.3, 3.8, 0.22], [0.55, 1.6, 0.35]]:
		var cm := CylinderMesh.new()
		cm.top_radius = c[0]
		cm.bottom_radius = c[1]
		cm.height = 14.0
		cm.radial_segments = 32
		cm.rings = 1
		cm.cap_top = false
		cm.cap_bottom = false
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.albedo_color = Color(green.r, green.g, green.b, c[2])
		bm.albedo_texture = gt
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = bm
		mi.position = Vector3(0, -7.0, 0)
		_noshadow(mi)
		beam.add_child(mi)
	return {"lights": lights, "beam": beam, "glow": glow, "body": body}


## Slowly spins and wobbles the saucer and cycles its rim lights. Call every frame with game time.
static func animate_ufo(info: Dictionary, t: float) -> void:
	var body: Node3D = info["body"]
	body.rotation = Vector3(sin(t * 0.8) * 0.035, t * 0.35, cos(t * 0.65) * 0.035)
	body.position.y = sin(t * 1.3) * 0.12
	var lights: Array = info["lights"]
	var n := lights.size()
	for i in range(n):
		var mi: MeshInstance3D = lights[i]
		var m := mi.material_override as StandardMaterial3D
		var c := Color.from_hsv(fposmod(float(i) / n + t * 0.12, 1.0), 0.75, 1.0)
		m.albedo_color = c
		m.emission = c
		m.emission_energy_multiplier = 2.5 + 2.5 * maxf(0.0, sin(t * 5.0 - float(i) * 0.9))
	var glow: OmniLight3D = info["glow"]
	glow.light_energy = 3.0 + 0.5 * sin(t * 2.3)


# ============================================================ 14. small spot props
## A coal heap about 1.2 m wide and 0.38 m tall at size 1. Returns {top, radius}.
static func coal_heap(parent: Node3D, size: float = 1.0) -> Dictionary:
	var root := _node(parent, "Heap")
	_pile(root, Vector3(0.6, 0.38, 0.52) * size, int(45 * size), int(size * 1000.0) + 3)
	return {"top": Vector3(0, 0.38 * size, 0), "radius": 0.6 * size}


## A red metal toolbox, 0.56 m long. Returns {top, handle}.
static func toolbox(parent: Node3D) -> Dictionary:
	var red := Mats.solid(Color(0.55, 0.07, 0.05), 0.45, 0.5)
	var dark_red := Mats.solid(Color(0.3, 0.04, 0.03), 0.6, 0.4)
	var steel := Mats.solid(Color(0.6, 0.6, 0.62), 0.35, 0.9)
	var grip := Mats.solid(Color(0.06, 0.06, 0.06), 0.7)
	var b := Batch.new()
	b.box(red, Vector3(0.56, 0.2, 0.24), Vector3(0, 0.1, 0))
	b.box(dark_red, Vector3(0.565, 0.015, 0.245), Vector3(0, 0.2, 0))
	b.box(red, Vector3(0.56, 0.08, 0.24), Vector3(0, 0.245, 0))
	for s: float in [-1.0, 1.0]:
		b.box(steel, Vector3(0.025, 0.08, 0.03), Vector3(s * 0.12, 0.32, 0))
		b.box(steel, Vector3(0.05, 0.07, 0.015), Vector3(s * 0.2, 0.19, -0.125))
	b.box(grip, Vector3(0.28, 0.035, 0.04), Vector3(0, 0.36, 0))
	b.bake(parent, "Toolbox")
	return {"top": Vector3(0, 0.29, 0), "handle": Vector3(0, 0.36, 0)}


## An orange waterproof map case lying flat, 0.52 m wide. Returns {top, handle}.
static func map_case(parent: Node3D) -> Dictionary:
	var orange := Mats.solid(Color(0.95, 0.4, 0.05), 0.55)
	var black := Mats.solid(Color(0.06, 0.06, 0.06), 0.6)
	var strip := Mats.solid(Color(0.85, 0.85, 0.8), 0.3, 0.3)
	var b := Batch.new()
	b.box(orange, Vector3(0.52, 0.1, 0.4), Vector3(0, 0.05, 0))
	b.box(black, Vector3(0.525, 0.012, 0.405), Vector3(0, 0.104, 0))
	b.box(orange, Vector3(0.52, 0.09, 0.4), Vector3(0, 0.155, 0))
	for s: float in [-1.0, 1.0]:
		b.box(orange, Vector3(0.44, 0.015, 0.06), Vector3(0, 0.205, s * 0.1))
		b.box(black, Vector3(0.06, 0.07, 0.02), Vector3(s * 0.15, 0.105, -0.205))
		b.box(black, Vector3(0.08, 0.03, 0.02), Vector3(s * 0.15, 0.11, 0.205))
		b.box(black, Vector3(0.02, 0.04, 0.04), Vector3(s * 0.09, 0.11, -0.215))
	b.box(black, Vector3(0.2, 0.03, 0.03), Vector3(0, 0.11, -0.24))
	b.box(strip, Vector3(0.3, 0.02, 0.005), Vector3(0, 0.155, -0.2025))
	b.bake(parent, "MapCase")
	return {"top": Vector3(0, 0.21, 0), "handle": Vector3(0, 0.11, -0.24)}


## A flat mossy stone about 1 m across with a carved spiral on top. Returns {top, spiral (MultiMeshInstance3D;
## swap its material_override to make the carving glow)}.
static func offering_stone(parent: Node3D) -> Dictionary:
	var stone := Mats.solid(Color(0.34, 0.34, 0.32), 0.95)
	var moss := Mats.solid(Color(0.16, 0.23, 0.09), 1.0)
	var carve := Mats.solid(Color(0.05, 0.05, 0.045), 1.0)
	var b := Batch.new()
	var squash := Basis.from_euler(Vector3(0, 0.3, 0)) * Basis.from_scale(Vector3(1.0, 1.0, 0.78))
	var c1 := CylinderMesh.new()
	c1.top_radius = 0.46
	c1.bottom_radius = 0.55
	c1.height = 0.26
	c1.radial_segments = 7
	c1.rings = 1
	b.add(stone, c1, Transform3D(squash, Vector3(0, 0.13, 0)))
	var c2 := CylinderMesh.new()
	c2.top_radius = 0.42
	c2.bottom_radius = 0.46
	c2.height = 0.04
	c2.radial_segments = 7
	c2.rings = 1
	b.add(stone, c2, Transform3D(squash, Vector3(0, 0.28, 0)))
	b.ball(moss, 0.16, Vector3(0.4, 0.13, 0.08), Vector3(0.7, 0.9, 1.3), 8)
	b.ball(moss, 0.13, Vector3(-0.36, 0.14, -0.2), Vector3(1.1, 0.8, 0.8), 8)
	b.ball(moss, 0.11, Vector3(-0.1, 0.1, 0.36), Vector3(1.4, 0.7, 0.6), 8)
	b.ball(moss, 0.12, Vector3(0.22, 0.285, -0.16), Vector3(1.3, 0.12, 1.0), 8)
	b.ball(moss, 0.09, Vector3(-0.3, 0.285, 0.05), Vector3(1.0, 0.12, 1.3), 8)
	b.bake(parent, "Stone")
	var sxf: Array[Transform3D] = []
	var th := 0.6
	while th < 4.2 * PI:
		var a := Vector3(cos(th) * th * 0.024, 0.302, sin(th) * th * 0.024 * 0.8)
		var th2 := th + 0.35
		var c := Vector3(cos(th2) * th2 * 0.024, 0.302, sin(th2) * th2 * 0.024 * 0.8)
		var xf := _seg_xf(a, c)
		xf.basis = xf.basis * Basis.from_scale(Vector3(1, 1, a.distance_to(c) + 0.01))
		sxf.append(xf)
		th = th2
	var spiral := _multi(parent, _box_mesh(Vector3(0.022, 0.008, 1.0)), carve, sxf, PackedColorArray(), false)
	spiral.name = "Spiral"
	return {"top": Vector3(0, 0.3, 0), "spiral": spiral}


## A loose brass gate valve with a handwheel, about 0.4 m long and 0.47 m tall. Returns {top, wheel}.
static func brass_valve(parent: Node3D) -> Dictionary:
	var brass := Mats.solid(Color(0.62, 0.46, 0.2), 0.35, 0.85)
	var dark_brass := Mats.solid(Color(0.4, 0.3, 0.14), 0.5, 0.8)
	var iron := Mats.solid(Color(0.12, 0.12, 0.12), 0.6, 0.6)
	var b := Batch.new()
	b.ball(brass, 0.11, Vector3(0, 0.12, 0), Vector3.ONE, 12)
	b.cyl(brass, 0.07, 0.07, 0.36, Vector3(0, 0.12, 0), Z90, 12)
	for s: float in [-1.0, 1.0]:
		b.cyl(dark_brass, 0.12, 0.12, 0.03, Vector3(s * 0.18, 0.12, 0), Z90, 14)
		for k in range(4):
			var a := TAU * k / 4.0 + PI * 0.25
			b.box(iron, Vector3(0.03, 0.025, 0.025), Vector3(s * 0.2, 0.12 + sin(a) * 0.09, cos(a) * 0.09))
	b.cyl(brass, 0.06, 0.08, 0.12, Vector3(0, 0.26, 0), Vector3.ZERO, 12)
	b.cyl(iron, 0.015, 0.015, 0.18, Vector3(0, 0.38, 0), Vector3.ZERO, 6)
	b.bake(parent, "Valve")
	var wheel := _node(parent, "Handwheel", Vector3(0, 0.44, 0))
	var w := Batch.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.1
	tor.outer_radius = 0.13
	tor.rings = 16
	tor.ring_segments = 6
	w.add(dark_brass, tor, Transform3D())
	for k in range(3):
		w.box(dark_brass, Vector3(0.22, 0.015, 0.02), Vector3.ZERO, Vector3(0, TAU * k / 6.0, 0))
	w.cyl(dark_brass, 0.03, 0.03, 0.035, Vector3.ZERO, Vector3.ZERO, 8)
	w.bake(wheel)
	return {"top": Vector3(0, 0.46, 0), "wheel": wheel}
