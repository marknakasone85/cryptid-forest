extends Node3D
## Grass round whoever is looking: tufts of blades on the grassy, fairly flat ground within about 30 m,
## swaying in the wind. Built 8 m cell by cell as you walk (a little each frame, so it never stutters) and
## dropped behind you, the same on every computer (each cell is seeded from where it is). Only looks:
## nothing in the game touches it. It keeps clear of roads, the railway, town, buildings, camps, signal
## fires and anything you can search or pick up. Low quality has none.
## The same cells also get what lies on a forest floor: dead twigs, stones, seedlings, small ferns.

const WOODS := preload("res://scripts/game/woods.gd")
const CELL := 8.0
const RADIUS := 30.0
const DROP := RADIUS + 12.0     # cells are dropped only well past where they're built (no flicker at the edge)
const BUDGET_US := 1500         # time spent building grass each frame

var world
var per_cell := 70
var cells := {}           # Vector2i -> MultiMeshInstance3D (null where a cell has no grass)
var points := {}          # Vector2i -> PackedVector3Array: where each cell's tufts stand (the robot checks these:
                          # a headless run's renderer doesn't always hand MultiMesh transforms back)
var _queue: Array = []    # cells waiting to be built, nearest first
var _job := {}            # the cell being built now
var _mesh: ArrayMesh
var _mat: ShaderMaterial
var _t := 0.0


func setup(w, density: int) -> void:
	world = w
	per_cell = density
	_mesh = _tuft_mesh()
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float ph = o.x * 0.7 + o.z * 0.5;
	float k = UV.y * UV.y;
	float gust = 0.6 + 0.4 * sin(TIME * 0.4 + o.x * 0.05 + o.z * 0.03);
	VERTEX.x += sin(TIME * 2.1 + ph) * 0.06 * k * gust;
	VERTEX.z += cos(TIME * 1.7 + ph) * 0.045 * k * gust;
}
void fragment() {
	ALBEDO = COLOR.rgb * mix(0.28, 0.95, UV.y) * (0.8 + 0.4 * UV.x);   // dark at the roots, where blades shade each other
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	BACKLIGHT = COLOR.rgb * 0.1;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;   // lit like the ground, from either side
}
"""
	_mat.shader = sh


## Thin blades from a little patch, each bending over its own way, lighter at the tip (UV.y 0 -> 1; UV.x: its shade).
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in range(13):
		var a := rng.randf() * TAU
		var base := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.0, 0.17)
		var h := rng.randf_range(0.12, 0.4)
		var out := a + rng.randf_range(-0.9, 0.9)
		var lean := Vector3(cos(out), 0.0, sin(out)) * h * rng.randf_range(0.25, 0.85)
		var turn := rng.randf() * TAU
		var side := Vector3(cos(turn), 0.0, sin(turn)) * rng.randf_range(0.005, 0.0085)
		var mid := base + lean * 0.38 + Vector3(0, h * 0.68, 0)
		var tip := base + lean + Vector3(0, h * rng.randf_range(0.8, 1.0), 0)
		var c := rng.randf()
		for v: Array in [[base - side, 0.0], [base + side, 0.0], [mid + side * 0.8, 0.65], [base - side, 0.0], [mid + side * 0.8, 0.65],
				[mid - side * 0.8, 0.65], [mid - side * 0.8, 0.65], [mid + side * 0.8, 0.65], [tip, 1.0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(c, float(v[1])))
			st.add_vertex(v[0])
	return st.commit()


func _process(delta: float) -> void:
	if world == null:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.25
		var cam := get_viewport().get_camera_3d()
		if cam:
			_plan(cam.global_position)
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < BUDGET_US:
		if _job.is_empty():
			if _queue.is_empty():
				break
			_start(_queue.pop_front())
		_step(12)


## Builds every cell round `p` right now (the robot's check), at most `budget` of them.
func update_around(p: Vector3, budget: int) -> void:
	_plan(p)
	var n := 0
	while (not _job.is_empty() or not _queue.is_empty()) and n <= budget:
		if _job.is_empty():
			_start(_queue.pop_front())
			n += 1
		_step(100000)


## Which cells round `p` should have grass: queue the missing ones (nearest first), drop the far ones.
func _plan(p: Vector3) -> void:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var r := ceili(RADIUS / CELL)
	var todo: Array = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := c + Vector2i(dx, dz)
			var d := Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL).distance_to(Vector2(p.x, p.z))
			if d <= RADIUS + CELL * 0.7 and not cells.has(k) and (_job.is_empty() or _job["k"] != k):
				todo.append([d, k])
	todo.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	_queue.clear()
	for e in todo:
		_queue.append(e[1])
	for k in cells.keys():
		if Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL).distance_to(Vector2(p.x, p.z)) > DROP:
			if cells[k]:
				(cells[k] as Node).queue_free()
			cells.erase(k)
			points.erase(k)
	if not _job.is_empty():
		var jk: Vector2i = _job["k"]
		if Vector2((jk.x + 0.5) * CELL, (jk.y + 0.5) * CELL).distance_to(Vector2(p.x, p.z)) > DROP:
			_job = {}


## Start building a cell: what's near it is worked out once here, not for every tuft.
func _start(k: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var mid := Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL)
	var near_b: Array = []
	for b in world.buildings:
		if Vector2(b.global_position.x, b.global_position.z).distance_to(mid) < CELL * 0.75 + 12.0:
			near_b.append(b)
	var clear: Array = []   # [Vector2, radius]: places left bare (things to find, camps, fires)
	for sp in world.spots:
		clear.append([Vector2(sp["pos"].x, sp["pos"].z), 2.5])
	for bc in world.beacons:
		clear.append([Vector2(bc["pos"].x, bc["pos"].z), 4.0])
	for id in world.locations:
		var lp: Vector3 = world.locations[id]
		clear.append([Vector2(lp.x, lp.z), 2.5])
	for pd in world._pad_list:
		clear.append([Vector2(pd[0].x, pd[0].z), float(pd[1]) * 0.5])
	clear = clear.filter(func(e: Array) -> bool: return (e[0] as Vector2).distance_to(mid) < CELL * 0.75 + float(e[1]))
	_job = {"k": k, "i": 0, "rng": rng, "xf": [], "cols": [], "near_b": near_b, "clear": clear}


func _step(n: int) -> void:
	var k: Vector2i = _job["k"]
	var rng: RandomNumberGenerator = _job["rng"]
	var t: Terrain = world.terrain
	var stop: int = mini(int(_job["i"]) + n, per_cell)
	for i in range(int(_job["i"]), stop):
		var x := (k.x + rng.randf()) * CELL
		var z := (k.y + rng.randf()) * CELL
		var yaw := rng.randf() * TAU
		var s := rng.randf_range(0.7, 1.3)
		var tall := rng.randf_range(0.7, 1.25)
		var tint := rng.randf()
		var straw := rng.randf() >= 0.8
		if not _grows(x, z, t):
			continue
		(_job["xf"] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * tall, s)), Vector3(x, t.sample(x, z) - 0.02, z)))
		# mostly deep greens, some autumn straw
		var col := Color(0.06, 0.11, 0.03).lerp(Color(0.11, 0.16, 0.045), tint)
		if straw:
			col = Color(0.2, 0.17, 0.07).lerp(Color(0.26, 0.21, 0.09), tint)
		if world.map == "cinder":      # a dry valley: most of it has gone to straw
			col = col.lerp(Color(0.27, 0.23, 0.13), 0.35 + 0.4 * tint)
		(_job["cols"] as Array).append(col)
	_job["i"] = stop
	if stop >= per_cell:
		var at := PackedVector3Array()
		for xf in _job["xf"]:
			at.append((xf as Transform3D).origin)
		points[k] = at
		var tufts := _finish(_job["xf"], _job["cols"])
		cells[k] = _floor(k, t, tufts)
		_job = {}


## The twigs, stones and small plants of a cell (from their own random numbers, so the tufts stay put). They
## hang from the cell's grass, and go with it.
func _floor(k: Vector2i, t: Terrain, tufts: MultiMeshInstance3D) -> MultiMeshInstance3D:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(k) + 99
	var kinds := {}      # kind -> [transforms, colours]
	var want := 9 if per_cell > 100 else 5
	var pick := absi(hash(k))
	for i in range(want * 2):
		var x := (k.x + dice.randf()) * CELL
		var z := (k.y + dice.randf()) * CELL
		var yaw := dice.randf() * TAU
		var s := dice.randf_range(0.7, 1.35)
		var tint := dice.randf()
		if not _grows(x, z, t):
			continue
		# one sort of twig and one sort of plant to a cell (fewer things to draw), and stones everywhere
		var kind := "twig%d" % (pick % 2)
		var col := Color(0.2, 0.15, 0.11).lerp(Color(0.3, 0.26, 0.21), tint)
		if i % 9 < 4:
			kind = "plant%d" % ((pick / 2) % 3)
			col = [Color(0.12, 0.17, 0.05), Color(0.1, 0.15, 0.07), Color(0.3, 0.23, 0.14)][(pick / 2) % 3].lerp(Color(0.24, 0.2, 0.08), tint * 0.5)
		elif i % 9 < 6:
			kind = "stone"
			col = Color(0.2, 0.19, 0.17).lerp(Color(0.32, 0.3, 0.27), tint)
			s *= dice.randf_range(0.05, 0.17)
		if not kinds.has(kind):
			kinds[kind] = [[], []]
		var up := t.normal_at(x, z) if not kind.begins_with("plant") else Vector3.UP
		var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
		b = b.scaled_local(Vector3(s, s * (0.6 if kind == "stone" else 1.0), s))
		(kinds[kind][0] as Array).append(Transform3D(b, Vector3(x, t.sample(x, z) - 0.01, z)))
		(kinds[kind][1] as Array).append(col)
	if kinds.is_empty():
		return tufts
	var root := tufts
	if root == null:      # a cell with twigs but no grass
		root = MultiMeshInstance3D.new()
		add_child(root)
	for kind: String in kinds:
		var mesh: Mesh
		if kind == "stone":
			mesh = WOODS.rock(0, true)
		elif kind.begins_with("twig"):
			mesh = WOODS.debris(int(kind.right(1)))
		else:
			mesh = WOODS.plant(int(kind.right(1)))
		var mmi := _batch(mesh, kinds[kind][0], kinds[kind][1])
		mmi.visibility_range_end = 30.0
		root.add_child(mmi)
	return root


## Where grass can grow (with the cell's context from _start): dry, not steep, not on a road, the railway
## bed, in town, in a building, or by something to find.
func _grows(x: float, z: float, t: Terrain) -> bool:
	if not t.in_bounds(x, z, 12.0):
		return false
	var g := t.sample(x, z)
	if g < Terrain.WATER + 0.35 or t.normal_at(x, z).y < 0.83:
		return false
	if t.road_mask(x, z) > 0.15 or t.rail_mask(x, z) > 0.15:
		return false
	var p2 := Vector2(x, z)
	for e in _job.get("clear", []):
		if p2.distance_to(e[0]) < float(e[1]):
			return false
	var p := Vector3(x, g, z)
	if Vector2(p.x - world.town_center.x, p.z - world.town_center.z).length() < World.TOWN_RADIUS - 6.0:
		return false
	for b in _job.get("near_b", []):
		if (b as Building).contains(p + Vector3.UP * 0.5):
			return false
	return true


## The same test on its own (the robot's check).
func grows_at(x: float, z: float) -> bool:
	var keep := _job
	_start(Vector2i(floori(x / CELL), floori(z / CELL)))
	var ok := _grows(x, z, world.terrain)
	_job = keep
	return ok


func _finish(xf: Array, cols: Array) -> MultiMeshInstance3D:
	if xf.is_empty():
		return null
	var mmi := _batch(_mesh, xf, cols)
	mmi.material_override = _mat
	add_child(mmi)
	return mmi


func _batch(mesh: Mesh, xf: Array, cols: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in range(xf.size()):
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
