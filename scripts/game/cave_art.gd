extends RefCounted
## The look of a natural cave for scripts/game/deep.gd (preloaded, no class_name): lumpy rock surfaces, columns,
## flowstone, stalactites and stalagmites, mud and puddles, Opal's family's old tour lights on poles, the
## generator, the tour boat, blind white fish, the knockers' tiny lights, a table of bread, narrow mine rails
## and a generator hum. All static pieces go into a Props.Batch (one mesh per region), all of it from fixed
## seeds: every computer builds the same cave.

const PROPS := preload("res://scripts/game/props.gd")

static var _noise: FastNoiseLite
static var _mats := {}


static func noise() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 4471
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.21
		_noise.fractal_octaves = 3
	return _noise


static func mat(k: String) -> Material:
	if _mats.has(k):
		return _mats[k]
	var m: Material
	match k:
		"rock": m = PROPS._rock()
		"mud": m = Mats.clad("soil", Color(0.15, 0.11, 0.075), 0.4, 0.7, 0.8)
		"puddle": m = Mats.solid(Color(0.03, 0.035, 0.04), 0.04, 0.2)
		"flow": m = Mats.clad("rock", Color(0.48, 0.35, 0.22), 0.5, 0.42, 0.5)          # flowstone: wet, orange-tan
		"drip": m = Mats.clad("rock", Color(0.4, 0.345, 0.29), 0.7, 0.55, 0.6)           # stalactites
		"water":
			var w := StandardMaterial3D.new()
			w.albedo_color = Color(0.02, 0.045, 0.05, 0.86)
			w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			w.roughness = 0.06
			w.metallic = 0.25
			w.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = w
		"bulb_off": m = Mats.solid(Color(0.22, 0.2, 0.16), 0.3)
		"bulb_on": m = Mats.glow(Color(1.0, 0.82, 0.5), 4.0)
		"pole": m = Mats.wood(Color(0.25, 0.18, 0.11))
		"wire": m = Mats.solid(Color(0.05, 0.05, 0.05), 0.6)
		"fish": m = Mats.glow(Color(0.92, 0.92, 0.88), 0.25)
		"tiny": m = Mats.glow(Color(0.75, 1.0, 0.85), 3.5)
		"ember": m = Mats.glow(Color(1.0, 0.32, 0.08), 2.6)
		"coal": m = PROPS._coal()
		"bread": m = Mats.solid(Color(0.62, 0.42, 0.2), 0.85)
		"boat": m = Mats.wood(Color(0.32, 0.22, 0.14))
		"boat_paint": m = Mats.solid(Color(0.5, 0.12, 0.08), 0.7)
		"steel": m = Mats.solid(Color(0.22, 0.17, 0.13), 0.55, 0.7)
		"rope": m = Mats.solid(Color(0.45, 0.36, 0.22), 0.95)
		"plank": m = Mats.wood(Color(0.33, 0.24, 0.15))
		"board": m = Mats.solid(Color(0.78, 0.7, 0.52), 0.9)
		"green": m = Mats.solid(Color(0.16, 0.24, 0.16), 0.6, 0.3)
		_: m = Mats.solid(Color(0.3, 0.3, 0.3))
	_mats[k] = m
	return m


# ------------------------------------------------------------------ lumpy rock
## A rock face on a plane: from `o` along `u` (unit) for `length` metres, from bottom(t) to top(t) high (lines
## from `b0`/`t0` at the start to `b1`/`t1` at the end), with `n` the plane's normal into the room. The rock
## only ever bulges away from the room (into the solid, the colliders stay flat) and is flat along its edges,
## so it meets the floor, the ceiling and the next wall without a gap.
static func sheet(st: SurfaceTool, o: Vector3, u: Vector3, length: float, b0: float, b1: float, t0: float, t1: float,
		n: Vector3, amp: float, cell: float = 1.2) -> void:
	if length < 0.05:
		return
	var nz := noise()
	var cols := maxi(1, ceili(length / cell))
	var hmax := maxf(t0 - b0, t1 - b1)
	if hmax < 0.05:
		return
	var rows := maxi(1, ceili(hmax / cell))
	var grid: Array = []
	for ci in range(cols + 1):
		var tt := float(ci) / cols
		var along := tt * length
		var bot := lerpf(b0, b1, tt)
		var top := lerpf(t0, t1, tt)
		var col: Array = []
		for ri in range(rows + 1):
			var v := float(ri) / rows
			var y := lerpf(bot, top, v)
			var p := o + u * along
			p.y = y
			var edge := minf(minf(along, length - along), minf(y - bot, top - y))
			var taper := smoothstep(0.0, 1.4, edge)
			var d := (nz.get_noise_3d(p.x, p.y * 1.3, p.z) * 0.5 + 0.5) * amp * taper
			col.append(p - n * d)
		grid.append(col)
	for ci in range(cols):
		for ri in range(rows):
			var a: Vector3 = grid[ci][ri]
			var b: Vector3 = grid[ci + 1][ri]
			var c: Vector3 = grid[ci + 1][ri + 1]
			var e: Vector3 = grid[ci][ri + 1]
			_tri(st, a, b, c, n)
			_tri(st, a, c, e, n)


## A lumpy ceiling (or floor) over the box [x0, x1] x [z0, z1] at height y (a ramp: y0 at one end, y1 at the
## other along `ramp` 1 = x, 2 = z). `n` is the side the room is on (DOWN for a ceiling).
static func roof(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, ramp: int,
		n: Vector3, amp: float, cell: float = 1.6) -> void:
	var nz := noise()
	var cx := maxi(1, ceili((x1 - x0) / cell))
	var cz := maxi(1, ceili((z1 - z0) / cell))
	var grid: Array = []
	for i in range(cx + 1):
		var col: Array = []
		var x := lerpf(x0, x1, float(i) / cx)
		for j in range(cz + 1):
			var z := lerpf(z0, z1, float(j) / cz)
			var y := y0
			if ramp == 1:
				y = lerpf(y0, y1, float(i) / cx)
			elif ramp == 2:
				y = lerpf(y0, y1, float(j) / cz)
			var edge := minf(minf(x - x0, x1 - x), minf(z - z0, z1 - z))
			var taper := smoothstep(0.0, 2.0, edge)
			var d := (nz.get_noise_3d(x * 0.8, y, z * 0.8) * 0.5 + 0.5) * amp * taper
			col.append(Vector3(x, y, z) - n * d)
		grid.append(col)
	for i in range(cx):
		for j in range(cz):
			_tri(st, grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], n)
			_tri(st, grid[i][j], grid[i + 1][j + 1], grid[i][j + 1], n)


## One triangle, wound so it faces `n` (Godot draws clockwise triangles as front faces).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## The sheet's mesh, with smooth normals (or null if nothing was added).
static func finish(st: SurfaceTool) -> ArrayMesh:
	st.index()
	st.generate_normals()
	var m := st.commit()
	if m.get_surface_count() == 0:
		return null
	return m


# ------------------------------------------------------------------ cave furniture
## A stalactite hanging from `top` (the ceiling), `length` long.
static func stalactite(b, top: Vector3, length: float, r: float) -> void:
	b.cyl(mat("drip"), r, 0.015, length, top + Vector3(0, -length * 0.5, 0), Vector3.ZERO, 6)


## A stalagmite growing up from `base`.
static func stalagmite(b, base: Vector3, length: float, r: float) -> void:
	b.cyl(mat("drip"), 0.03, r, length, base + Vector3(0, length * 0.5, 0), Vector3.ZERO, 7)


## A rock column from floor to ceiling, solid.
static func column(b, sb: StaticBody3D, base: Vector3, height: float, r: float) -> void:
	b.cyl(mat("flow"), r * 0.55, r, height * 0.35, base + Vector3(0, height * 0.175, 0), Vector3.ZERO, 10)
	b.cyl(mat("flow"), r * 0.45, r * 0.55, height * 0.35, base + Vector3(0, height * 0.525, 0), Vector3.ZERO, 10)
	b.cyl(mat("drip"), r * 0.9, r * 0.45, height * 0.3, base + Vector3(0, height * 0.85, 0), Vector3.ZERO, 10)
	PROPS._shape(sb, Vector3(r * 1.3, height, r * 1.3), base + Vector3(0, height * 0.5, 0))


## Flowstone running down a wall: stacked, squashed blobs against the wall at `at` (n: into the room).
static func flowstone(b, at: Vector3, n: Vector3, height: float, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var side := n.cross(Vector3.UP).normalized()
	var k := 0
	var y := height
	while y > 0.2 and k < 9:
		var w := rng.randf_range(0.6, 1.3) * (1.0 + (height - y) / height)
		var p := at + Vector3(0, y, 0) + side * rng.randf_range(-0.4, 0.4)
		var sc := Vector3(w, rng.randf_range(0.5, 0.9), w)
		if absf(n.x) > 0.5:
			sc.x *= 0.4
		else:
			sc.z *= 0.4
		b.ball(mat("flow"), 1.0, p, sc, 9)
		y -= rng.randf_range(0.5, 0.9)
		k += 1


## A puddle on the floor at `at` (y: the floor).
static func puddle(b, at: Vector3, r: float, stretch: float) -> void:
	b.add(mat("puddle"), PROPS._box_mesh(Vector3(1, 0.012, 1)), Transform3D(Basis.from_scale(Vector3(r * 2.0, 1.0, r * 2.0 * stretch)), at + Vector3(0, 0.008, 0)))


# ------------------------------------------------------------------ tour lights
## An old tour light: a pole with a cross arm and a bulb under a tin shade. Returns where the bulb hangs. The
## bulbs go into `bulbs` (their own batch: lit, they glow).
static func light_pole(b, bulbs, base: Vector3) -> Vector3:
	var h := 2.7
	b.cyl(mat("pole"), 0.06, 0.08, h, base + Vector3(0, h * 0.5, 0), Vector3.ZERO, 6)
	b.box(mat("pole"), Vector3(0.7, 0.07, 0.07), base + Vector3(0.25, h - 0.1, 0))
	var bulb := base + Vector3(0.52, h - 0.42, 0)
	b.cyl(mat("green"), 0.03, 0.17, 0.12, bulb + Vector3(0, 0.17, 0), Vector3.ZERO, 10)
	b.cyl(mat("wire"), 0.008, 0.008, 0.2, bulb + Vector3(0, 0.26, 0), Vector3.ZERO, 4)
	bulbs.ball(mat("bulb_off"), 0.07, bulb, Vector3(1, 1.25, 1), 8)
	return bulb


## A wire sagging between two poles' tops.
static func wire(b, a: Vector3, c: Vector3) -> void:
	var n := 6
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(c, t) + Vector3(0, -sin(t * PI) * minf(0.6, a.distance_to(c) * 0.04), 0)
		PROPS._bseg(b, mat("wire"), prev, p, 0.012)
		prev = p


# ------------------------------------------------------------------ the generator
static func generator(b, at: Vector3, yaw: float) -> void:
	var bs := Basis(Vector3.UP, yaw)
	var green := mat("green")
	var steel := mat("steel")
	b.box(green, Vector3(1.3, 0.7, 0.7), at + bs * Vector3(0, 0.55, 0), Vector3(0, yaw, 0))
	b.box(steel, Vector3(1.5, 0.18, 0.9), at + bs * Vector3(0, 0.09, 0), Vector3(0, yaw, 0))
	b.cyl(steel, 0.3, 0.3, 0.12, at + bs * Vector3(-0.72, 0.6, 0), Vector3(0, yaw, PI * 0.5), 14)   # flywheel
	b.cyl(green, 0.16, 0.16, 0.45, at + bs * Vector3(0.25, 1.05, 0), Vector3(PI * 0.5, yaw, 0), 10)  # fuel tank
	b.cyl(steel, 0.04, 0.04, 0.9, at + bs * Vector3(0.45, 1.25, -0.2), Vector3.ZERO, 6)            # exhaust
	b.box(mat("wire"), Vector3(0.04, 0.04, 2.2), at + bs * Vector3(0.6, 0.95, 1.3), Vector3(0, yaw, 0))


## A low, steady hum: a 60-cycle buzz with a little growl, one second that loops.
static var _hum: AudioStreamWAV


static func hum() -> AudioStreamWAV:
	if _hum:
		return _hum
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	for i in range(rate):
		var t := float(i) / rate
		var v := 0.45 * sin(TAU * 60.0 * t) + 0.3 * sin(TAU * 120.0 * t) + 0.12 * sin(TAU * 180.0 * t + 0.4) + 0.06 * sin(TAU * 300.0 * t)
		v *= 0.85 + 0.15 * sin(TAU * 3.0 * t)
		data.encode_s16(i * 2, int(clampf(v * 0.5, -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = rate
	_hum = s
	return s


# ------------------------------------------------------------------ the tour boat
## The old tour boat: a flat-bottomed wooden boat, its origin on the water line, bow toward +X. Returns the
## node (the deck's collider is its own StaticBody3D, moved along with it).
static func boat(parent: Node3D, half: Vector2, deck_y: float) -> Node3D:
	var root := Node3D.new()
	root.name = "TourBoat"
	parent.add_child(root)
	var b := PROPS.Batch.new()
	var wood := mat("boat")
	var paint := mat("boat_paint")
	var hl := half.y
	var hw := half.x
	b.box(wood, Vector3(hl * 2.0, 0.5, hw * 2.0), Vector3(0, deck_y - 0.25, 0))           # hull
	b.box(paint, Vector3(hl * 2.0 + 0.04, 0.14, hw * 2.0 + 0.04), Vector3(0, deck_y - 0.42, 0))
	for s: float in [-1.0, 1.0]:
		b.box(wood, Vector3(hl * 2.0, 0.32, 0.08), Vector3(0, deck_y + 0.16, s * (hw - 0.04)))   # gunwales
	b.box(wood, Vector3(0.08, 0.32, hw * 2.0), Vector3(-hl + 0.04, deck_y + 0.16, 0))
	# the bow: a wedge of boards to a point
	for s: float in [-1.0, 1.0]:
		PROPS._bseg(b, wood, Vector3(hl - 0.02, deck_y + 0.0, s * hw), Vector3(hl + 0.9, deck_y + 0.05, 0), 0.08, 0.5)
	b.box(wood, Vector3(0.9, 0.06, hw * 1.2), Vector3(hl + 0.3, deck_y + 0.02, 0))
	for k in range(3):   # benches
		b.box(mat("plank"), Vector3(0.3, 0.06, hw * 1.7), Vector3(-hl * 0.6 + k * hl * 0.6, deck_y + 0.42, 0))
		b.box(mat("plank"), Vector3(0.06, 0.4, 0.06), Vector3(-hl * 0.6 + k * hl * 0.6, deck_y + 0.2, 0))
	# a lantern post at the bow
	b.cyl(mat("steel"), 0.025, 0.025, 1.3, Vector3(hl - 0.2, deck_y + 0.65, 0), Vector3.ZERO, 6)
	b.bake(root, "Hull")
	PROPS._label(root, "LADY OPAL", Vector3(0.4, deck_y - 0.3, hw + 0.03), 0.16, Color(0.9, 0.85, 0.7))
	PROPS._label(root, "LADY OPAL", Vector3(0.4, deck_y - 0.3, -hw - 0.03), 0.16, Color(0.9, 0.85, 0.7), Vector3(0, PI, 0))
	var l := PROPS._lantern(root, Vector3(hl - 0.2, deck_y + 1.3, 0), 0.9, 9.0)
	l.light_color = Color(1.0, 0.75, 0.45)
	return root


# ------------------------------------------------------------------ fish, tiny lights, bread
static func fish_mesh() -> Mesh:
	var m := SphereMesh.new()
	m.radius = 0.06
	m.height = 0.12
	m.radial_segments = 6
	m.rings = 3
	return m


## The knockers' lights: hundreds of tiny glowing points on the walls and roof of a room (one draw call).
static func tiny_lights(parent: Node3D, box: AABB, n: int, seed_v: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var xfs: Array[Transform3D] = []
	for i in range(n):
		var side := rng.randi() % 5
		var p := Vector3(rng.randf_range(box.position.x + 0.4, box.end.x - 0.4), rng.randf_range(box.position.y + 1.2, box.end.y - 0.6),
			rng.randf_range(box.position.z + 0.4, box.end.z - 0.4))
		match side:
			0: p.x = box.position.x + 0.25
			1: p.x = box.end.x - 0.25
			2: p.z = box.position.z + 0.25
			3: p.z = box.end.z - 0.25
			4: p.y = box.end.y - rng.randf_range(0.3, 1.5)
		var s := rng.randf_range(0.4, 1.3)
		xfs.append(Transform3D(Basis.from_scale(Vector3.ONE * s), p))
	return PROPS._multi(parent, PROPS._sphere_mesh(0.025, 6, 3), mat("tiny"), xfs, PackedColorArray(), false)


## A little table with loaves of bread on it (and stools no bigger than a boot).
static func bread_table(b, sb: StaticBody3D, at: Vector3) -> void:
	var wood := mat("plank")
	b.box(wood, Vector3(1.2, 0.05, 0.7), at + Vector3(0, 0.55, 0))
	for c: Vector2 in [Vector2(-0.52, -0.28), Vector2(0.52, -0.28), Vector2(-0.52, 0.28), Vector2(0.52, 0.28)]:
		b.box(wood, Vector3(0.05, 0.55, 0.05), at + Vector3(c.x, 0.275, c.y))
	PROPS._shape(sb, Vector3(1.2, 0.6, 0.7), at + Vector3(0, 0.3, 0))
	for k in range(4):
		b.ball(mat("bread"), 0.09, at + Vector3(-0.4 + k * 0.27, 0.62, -0.05 + (k % 2) * 0.12), Vector3(1.4, 0.8, 1.0), 8)
	for k in range(6):   # little stools
		var a := TAU * k / 6.0
		var p := at + Vector3(cos(a) * 1.0, 0.0, sin(a) * 0.75)
		b.cyl(wood, 0.09, 0.09, 0.03, p + Vector3(0, 0.25, 0), Vector3.ZERO, 8)
		b.cyl(wood, 0.02, 0.02, 0.25, p + Vector3(0, 0.125, 0), Vector3.ZERO, 4)


# ------------------------------------------------------------------ narrow mine rails
## A narrow-gauge mine track from `a` to `c` (on the floor): two steel rails on wooden ties.
static func mine_rails(b, a: Vector3, c: Vector3) -> void:
	var d := c - a
	var l := d.length()
	if l < 0.1:
		return
	var f := d / l
	var right := f.cross(Vector3.UP).normalized()
	for s: float in [-0.3, 0.3]:
		PROPS._bseg(b, mat("steel"), a + right * s + Vector3(0, 0.13, 0), c + right * s + Vector3(0, 0.13, 0), 0.05, 0.07)
	var t := 0.3
	while t < l:
		var p := a + f * t
		b.box_xf(mat("plank"), Vector3(1.0, 0.08, 0.16), Transform3D(Basis.looking_at(f, Vector3.UP), p + Vector3(0, 0.05, 0)))
		t += 0.6
