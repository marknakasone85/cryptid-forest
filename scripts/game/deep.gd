extends Node3D
## Part Two preview: the Deep Line (v0.11, 2026-12-12). A small slice of the planned sequel (DESIGN.md,
## "Part Two"), built into the Part 1 world so the kids can try it.
##
## A cage lift stands in the big railway tunnel at the end of the line (a red lamp marks it). It goes down
## to a level 48 m under the ground: the old Deep Line, a railway tunnel the coal company dug through the
## mountain, and the mine galleries beside it. Everything down there is built here, in code, from boxes:
## each piece (a room, a stretch of tunnel, a gallery) is an axis-aligned box on one flat floor, and
## pieces that touch leave a doorway in their walls. The level sits below the lowest ground anywhere in the
## valley, so nothing on the surface can poke into it, and anything below World.DEEP_TOP is "down here"
## (World.is_deep): the dark, the spawns, the creatures' routes and the rules below all key off that.
##
## Down here:
##   - It's pitch dark (World.dark_k): only your light, the lamp room's lamp and whatever glows.
##   - The lamp room: a miner's headlamp (a wider beam, batteries last twice as long), Pip the canary,
##     chalk (X draws a glowing arrow on the ground, everyone sees it), the old railroad phone. The lamp
##     keeps the monsters out, like the lit town up top.
##   - Gas: a stretch of the line where Pip goes quiet. No fire there (torches go out, flares and molotovs
##     won't light), and staying too long makes you cough and hurts.
##   - The Beast of Bladenboro: a big black cat, only its eyes showing. Light in its eyes drives it off.
##   - The dancing lights copy a train's lamp coming down the tunnel, then burst into wisps. They can't
##     cross cold iron: stand on the rails and they can't touch you.
##   - Wade's note in the miners' lunch room, and his cap on the iron gate at the end of the line: Wade is
##     alive down here somewhere. To be continued in Part Two.

const PROPS := preload("res://scripts/game/props.gd")

const T := 0.6               # wall thickness
const RAIL_Z0 := 23.0        # the rails run along x = 0 from the rockfall in the south...
const RAIL_Z1 := -131.0      # ...to the iron gate in the north
const IRON_SAFE := 1.25      # this close to the middle of the track you're on the iron: the lights can't touch you
const IRON_KEEP := 1.7       # and they never come closer to it than this
const TOP_CAGE := Vector3(-2.15, 0.0, -6.0)   # in the tunnel portal's frame: against the tube's left wall
const BOTTOM_CAGE := Vector3(7.3, 0.0, 0.0)   # in the lamp room's side recess, straight under the top one

# The level, in metres from the middle of the lamp room's floor (world axes, no turn):
# [name, x0, x1, z0, z1, height, kind]. kind: room | line (the railway: brick, rails) | gallery (timbered
# mine passage) | cave | cage
const PIECES := [
	["lamp", -6.0, 6.0, -6.0, 6.0, 5.5, "room"],
	["cage", 6.0, 8.6, -1.4, 1.4, 3.0, "cage"],
	["south", -3.0, 3.0, 6.0, 25.0, 5.0, "line"],
	["main1", -3.0, 3.0, -36.0, -6.0, 5.0, "line"],
	["junc", -5.0, 5.0, -46.0, -36.0, 5.5, "room"],
	["gas", -3.0, 3.0, -84.0, -46.0, 5.0, "line"],
	["cavern", -14.0, 14.0, -110.0, -84.0, 9.0, "cave"],
	["north", -3.0, 3.0, -132.0, -110.0, 5.0, "line"],
	["gal1", -33.0, -5.0, -42.8, -39.2, 3.2, "gallery"],
	["g1", -39.0, -33.0, -44.0, -38.0, 3.6, "gallery"],
	["spur", -60.0, -39.0, -42.6, -39.4, 3.0, "gallery"],
	["gal2", -37.8, -34.2, -66.0, -44.0, 3.2, "gallery"],
	["lunch", -41.0, -31.0, -76.0, -66.0, 3.6, "room"],
	["gal3", -37.8, -34.2, -94.0, -76.0, 3.2, "gallery"],
	["g3", -39.0, -33.0, -100.0, -94.0, 3.6, "gallery"],
	["gal4", -33.0, -14.0, -98.8, -95.2, 3.2, "gallery"],
	# the branch up to the main line, west off the south line, behind a rockfall (Cryptid Forest 2 blows it
	# open). Listed last so every piece above keeps its number. Nothing goes there while it's sealed (`_sealed`).
	["south2", -34.0, -3.0, 9.0, 15.0, 5.0, "line"],
]
const GAS := [-3.0, 3.0, -74.0, -56.0]      # x0, x1, z0, z1: bad air on the line between the junction and the cavern
const LAMP := Vector3(0.0, 3.4, -1.0)        # the carbide lamp hanging in the lamp room
const SAFE_R := 7.5                          # monsters keep this far from it (like the town's fire)
const BENT_X := -2.1                         # where the iron gate's two bent bars are

# Things you press E on: what -> [standing spot (local), reach]
const USE := {
	"lift_up": [BOTTOM_CAGE, 1.5],
	"headlamp": [Vector3(-4.9, 0.0, -3.0), 1.7],
	"canary": [Vector3(-4.9, 0.0, 1.5), 1.7],
	"chalk": [Vector3(-4.7, 0.0, 4.4), 1.7],
	"phone": [Vector3(4.9, 0.0, -3.6), 1.6],
	"note": [Vector3(-39.6, 0.0, -71.0), 1.8],
	"cap": [Vector3(1.2, 0.0, -126.6), 1.9],
	"rockfall": [Vector3(-1.3, 0.0, 12.0), 2.0],
}
const FUSE := 6.0                            # seconds from lighting the dynamite to the bang
const BRANCH_Z := 12.0                       # the branch to the main line: its rails run west along here...
const BRANCH_X1 := -34.0                     # ...to its far end (on into the dark)

var world: World
var game                       # Game (set in setup)
var top_cage := Vector3.INF    # where you stand in the top cage, in the big tunnel (world)
var top_face := Vector3.FORWARD   # which way you face stepping out of it (toward the track)
var bottom_cage := Vector3.INF
var points := {}               # USE names -> world spot
var _box: Array[AABB] = []     # each piece's room (local)
var _kind: Array[String] = []
var _next: Array = []          # _next[a][b]: the piece to go through next on the way from piece a to b
var _doors := {}               # Vector2i(a, b) -> the middle of the doorway between them (local, on the floor)
var _area := PackedFloat32Array()
var _sealed := -1              # the piece behind the rockfall, while it stands (no wandering or spawning there)
var _rockfall: Node3D          # the rubble across the line, and its solids (gone once it's blown open)
var _cleared: Node3D           # what's left after: rubble pushed to the sides


# ================================================================ building (every computer, from World.build)
func build(w: World, portal: Node3D) -> void:
	name = "Deep"
	world = w
	# the top cage, in the tube of the big tunnel (its open side faces the track)
	var top := Node3D.new()
	top.name = "DeepCageTop"
	portal.add_child(top)
	top.position = TOP_CAGE
	_cage(top, true)
	top_cage = top.global_position
	top_face = portal.global_basis.x
	top_face.y = 0.0
	top_face = top_face.normalized()
	var o := top_cage - BOTTOM_CAGE
	o.y = World.DEEP_Y
	global_position = o
	bottom_cage = o + BOTTOM_CAGE
	for k in USE:
		points[k] = o + (USE[k][0] as Vector3)
	points["lift_down"] = top_cage
	for pc: Array in PIECES:
		var bx := AABB(Vector3(float(pc[1]), 0.0, float(pc[3])), Vector3(float(pc[2]) - float(pc[1]), float(pc[5]), float(pc[4]) - float(pc[3])))
		_box.append(bx)
		_kind.append(str(pc[6]))
		_area.append(bx.size.x * bx.size.z)
		if str(pc[0]) == "south2":
			_sealed = _box.size() - 1
	_plan_routes()
	_build_shell()
	_build_line()
	_build_lamp_room()
	_build_galleries()
	_build_cavern()
	_build_end()
	var bc := Node3D.new()
	add_child(bc)
	bc.position = BOTTOM_CAGE
	bc.rotation.y = PI   # open side toward the lamp room
	_cage(bc, false)
	# searchable crates (World spots: they're added last, so every other spot keeps its number)
	for c: Vector3 in [Vector3(10.0, 0.0, -88.5), Vector3(-10.5, 0.0, -101.0), Vector3(-54.0, 0.0, -40.8), Vector3(-38.6, 0.0, -73.6)]:
		world._add_spot("crate", o + c)
	world.locations["deep_top"] = top_cage + top_face * 1.2
	world.locations["deep_top_view"] = top_cage + top_face * 4.2 + (-portal.global_basis.z) * -2.5   # (screenshots)
	world.locations["deep_top_cage"] = top_cage + Vector3.UP * 1.3
	world.locations["deep_lamp"] = o + Vector3(-1.5, 0.0, 2.0)
	world.locations["deep_cage"] = bottom_cage
	world.locations["deep_junction"] = o + Vector3(0.0, 0.0, -41.0)
	world.locations["deep_gas"] = o + Vector3(0.0, 0.0, -65.0)
	world.locations["deep_cavern"] = o + Vector3(0.0, 0.0, -97.0)
	world.locations["deep_lunch"] = o + Vector3(-36.0, 0.0, -71.0)
	world.locations["deep_cap"] = points["cap"]
	world.locations["deep_phone"] = points["phone"]
	world.locations["deep_rockfall"] = points["rockfall"]
	world.locations["deep_gate"] = o + Vector3(0.0, 1.5, -128.0)


# ---------- queries (everything below takes and returns world positions)
func local(p: Vector3) -> Vector3:
	return p - global_position


## Which piece `p` is in (-1 for none). Pieces share their doorway planes; the first one listed wins.
func piece_at(p: Vector3, margin: float = 0.25) -> int:
	if not World.is_deep(p):
		return -1
	var l := local(p)
	for i in range(_box.size()):
		var b: AABB = _box[i]
		if l.x >= b.position.x - margin and l.x <= b.end.x + margin and l.z >= b.position.z - margin and l.z <= b.end.z + margin:
			return i
	return -1


func contains(p: Vector3) -> bool:
	return piece_at(p, 0.0) >= 0


func in_gas(p: Vector3) -> bool:
	if not World.is_deep(p):
		return false
	var l := local(p)
	return l.x >= GAS[0] and l.x <= GAS[1] and l.z >= GAS[2] and l.z <= GAS[3]


## Inside the lamp room (or its cage): the lamp keeps monsters out.
func in_safe(p: Vector3, margin: float = 0.0) -> bool:
	if not World.is_deep(p):
		return false
	var l := local(p)
	return l.x >= -6.0 - margin and l.x <= 8.6 + margin and l.z >= -6.0 - margin and l.z <= 6.0 + margin


## A monster running from the lamp: out through the nearer end of the line, well clear of the room.
func safe_exit(p: Vector3) -> Vector3:
	return global_position + Vector3(0.0, 0.3, -14.0 if local(p).z < 0.0 else 14.0)


## Somewhere 15-35 m off that's further from `from` than `p` is (a monster running from a light down here:
## "straight away" is usually into the rock).
func flee_point(p: Vector3, from: Vector3) -> Vector3:
	var best := Vector3.INF
	var bd := from.distance_to(p)
	for i in range(10):
		var q := random_point(p, 12.0, 35.0, true)
		if q != Vector3.INF and q.distance_to(from) > bd:
			bd = q.distance_to(from)
			best = q
	return best


func lamp_pos() -> Vector3:
	return global_position + LAMP


## Distance from the middle of the iron track (INF where there are no rails).
func iron_dist(p: Vector3) -> float:
	if not World.is_deep(p):
		return INF
	var l := local(p)
	if l.x < -3.0 and l.z > BRANCH_Z - 3.0 and l.z < BRANCH_Z + 3.0:
		return absf(l.z - BRANCH_Z)   # the branch's rails
	if l.z > RAIL_Z0 or l.z < RAIL_Z1 or absf(l.x) > 14.0:
		return INF
	return absf(l.x)


## Standing on the iron rails: the dancing lights can't touch you.
func on_iron(p: Vector3) -> bool:
	return iron_dist(p) < IRON_SAFE


## The dancing lights never come close to the iron: a point pushed back off it if needed.
func keep_off_iron(p: Vector3) -> Vector3:
	var d := iron_dist(p)
	if d >= IRON_KEEP:
		return p
	var l := local(p)
	var s := 1.0 if l.x >= 0.0 else -1.0
	if absf(l.x) < 0.05:
		s = 1.0 if randf() < 0.5 else -1.0
	return Vector3(global_position.x + s * IRON_KEEP, p.y, p.z)


## A walkable spot `rmin`..`rmax` from `around` (flat distance), anywhere down here; never in the lamp
## room when `avoid_safe` (monsters). Vector3.INF if there's none.
func random_point(around: Vector3, rmin: float, rmax: float, avoid_safe: bool = true) -> Vector3:
	var total := 0.0
	for a in _area:
		total += a
	for attempt in range(40):
		var r := randf() * total
		var i := 0
		while i < _area.size() - 1 and r > _area[i]:
			r -= _area[i]
			i += 1
		if _kind[i] == "cage" or i == _sealed:
			continue
		var b: AABB = _box[i]
		var l := Vector3(randf_range(b.position.x + 0.8, b.end.x - 0.8), 0.3, randf_range(b.position.z + 0.8, b.end.z - 0.8))
		var p := global_position + l
		var d := Vector2(p.x - around.x, p.z - around.z).length()
		if d < rmin or d > rmax:
			continue
		if avoid_safe and in_safe(p, 2.0):
			continue
		return p
	return Vector3.INF


## The nearest spot inside the level you can stand on (for "I'm stuck!" and anything that slipped out).
func nearest_open(p: Vector3) -> Vector3:
	var l := local(p)
	var best := Vector3.INF
	var bd := INF
	for i in range(_box.size()):
		if i == _sealed:
			continue
		var b: AABB = _box[i]
		var q := Vector3(clampf(l.x, b.position.x + 0.7, b.end.x - 0.7), 0.3, clampf(l.z, b.position.z + 0.7, b.end.z - 0.7))
		var d := Vector2(q.x - l.x, q.z - l.z).length()
		if d < bd:
			bd = d
			best = q
	return global_position + best


## Where to walk next on the way from `a` to `b`: `b` itself in the same piece, else the next doorway.
## (The pieces are boxes joined by doorways, so the way through is a short hop table, no rays needed.)
func route(a: Vector3, b: Vector3) -> Vector3:
	var ia := piece_at(a)
	var ib := piece_at(b)
	if ib < 0 and ia >= 0:
		b = nearest_open(b)   # a goal in the rock (a monster running "away"): the nearest place that isn't
		ib = piece_at(b)
	if ia < 0 or ib < 0 or ia == ib:
		return b
	var nh: int = _next[ia][ib]
	if nh < 0:
		return b
	var door: Vector3 = _doors[Vector2i(ia, nh)]
	var dw := global_position + door
	if Vector2(dw.x - a.x, dw.z - a.z).length() < 1.2:
		# at the doorway: on to the next one (or straight to b)
		if nh == ib:
			return b
		var n2: int = _next[nh][ib]
		if n2 < 0:
			return b
		dw = global_position + (_doors[Vector2i(nh, n2)] as Vector3)
	return Vector3(dw.x, a.y, dw.z)


func _plan_routes() -> void:
	var n := _box.size()
	var adj: Array = []
	for i in range(n):
		adj.append([])
	for i in range(n):
		for j in range(i + 1, n):
			var d := _door(_box[i], _box[j])
			if d != Vector3.INF:
				_doors[Vector2i(i, j)] = d
				_doors[Vector2i(j, i)] = d
				(adj[i] as Array).append(j)
				(adj[j] as Array).append(i)
	# breadth-first from every piece: the first step toward each other piece
	_next = []
	for s in range(n):
		var first: Array = []
		first.resize(n)
		first.fill(-1)
		var seen := {s: true}
		var queue: Array = []
		for j in adj[s]:
			first[j] = j
			seen[j] = true
			queue.append(j)
		while not queue.is_empty():
			var c: int = queue.pop_front()
			for j in adj[c]:
				if not seen.has(j):
					seen[j] = true
					first[j] = first[c]
					queue.append(j)
		_next.append(first)


## The middle of the doorway where two pieces meet (local, on the floor), or INF if they don't.
func _door(a: AABB, b: AABB) -> Vector3:
	var zo := Vector2(maxf(a.position.z, b.position.z), minf(a.end.z, b.end.z))
	var xo := Vector2(maxf(a.position.x, b.position.x), minf(a.end.x, b.end.x))
	if absf(a.position.x - b.end.x) < 0.01 and zo.y - zo.x > 0.5:
		return Vector3(a.position.x, 0.0, (zo.x + zo.y) * 0.5)
	if absf(a.end.x - b.position.x) < 0.01 and zo.y - zo.x > 0.5:
		return Vector3(a.end.x, 0.0, (zo.x + zo.y) * 0.5)
	if absf(a.position.z - b.end.z) < 0.01 and xo.y - xo.x > 0.5:
		return Vector3((xo.x + xo.y) * 0.5, 0.0, a.position.z)
	if absf(a.end.z - b.position.z) < 0.01 and xo.y - xo.x > 0.5:
		return Vector3((xo.x + xo.y) * 0.5, 0.0, a.end.z)
	return Vector3.INF


# ---------- the shell: floors, ceilings and walls with doorways
var _mats := {}


func _mat(k: String) -> Material:
	if _mats.has(k):
		return _mats[k]
	var m: Material
	match k:
		"brick": m = PROPS._stone(Color(0.3, 0.25, 0.21))
		"stone": m = PROPS._stone(Color(0.36, 0.34, 0.31))
		"rock": m = PROPS._rock()
		"gravel": m = PROPS._gravel()
		"coal": m = PROPS._coal()
		"dirt": m = Mats.solid(Color(0.16, 0.13, 0.1), 1.0)
		"plank": m = Mats.wood(Color(0.27, 0.19, 0.12))
		"timber": m = Mats.wood(Color(0.33, 0.24, 0.15))
		"steel": m = PROPS._rust(Color(0.16, 0.13, 0.11))
		"iron": m = Mats.solid(Color(0.09, 0.085, 0.08), 0.5, 0.75)
		"void": m = PROPS._unshaded_black()
		"chalk": m = Mats.solid(Color(0.85, 0.83, 0.78), 0.95)
		"paint_red": m = Mats.solid(Color(0.6, 0.1, 0.07), 0.8)
		_: m = Mats.solid(Color(0.3, 0.3, 0.3))
	_mats[k] = m
	return m


func _build_shell() -> void:
	var batch := PROPS.Batch.new()
	var sb := PROPS._body(self)
	sb.name = "DeepSolid"
	for i in range(_box.size()):
		var b: AABB = _box[i]
		var k := _kind[i]
		var h := b.size.y
		var wall_m := "rock"
		var floor_m := "dirt"
		var ceil_m := "rock"
		match k:
			"line":
				wall_m = "brick"
				floor_m = "gravel"
			"room":
				wall_m = "stone"
				floor_m = "plank" if str(PIECES[i][0]) == "lunch" else "gravel"
			"cave":
				floor_m = "rock"
			"cage":
				wall_m = "stone"
				floor_m = "iron"
				ceil_m = "stone"
		_solid(batch, sb, floor_m, Vector3(b.position.x, -0.5, b.position.z), Vector3(b.end.x, 0.0, b.end.z))
		_solid(batch, sb, ceil_m, Vector3(b.position.x, h, b.position.z), Vector3(b.end.x, h + 0.5, b.end.z))
		# four walls: 0 west (x0), 1 east (x1), 2 north (z0), 3 south (z1)
		var opens: Array = [[], [], [], []]
		for j in range(_box.size()):
			if j == i:
				continue
			var o: AABB = _box[j]
			var oh := minf(h, o.size.y)
			var zo := Vector2(maxf(b.position.z, o.position.z), minf(b.end.z, o.end.z))
			var xo := Vector2(maxf(b.position.x, o.position.x), minf(b.end.x, o.end.x))
			if absf(o.end.x - b.position.x) < 0.01 and zo.y - zo.x > 0.1:
				(opens[0] as Array).append([zo.x, zo.y, oh])
			if absf(o.position.x - b.end.x) < 0.01 and zo.y - zo.x > 0.1:
				(opens[1] as Array).append([zo.x, zo.y, oh])
			if absf(o.end.z - b.position.z) < 0.01 and xo.y - xo.x > 0.1:
				(opens[2] as Array).append([xo.x, xo.y, oh])
			if absf(o.position.z - b.end.z) < 0.01 and xo.y - xo.x > 0.1:
				(opens[3] as Array).append([xo.x, xo.y, oh])
		var span := [[b.position.z, b.end.z], [b.position.z, b.end.z], [b.position.x, b.end.x], [b.position.x, b.end.x]]
		var full: Array[bool] = []
		for s in range(4):
			full.append(_covered(opens[s], float(span[s][0]), float(span[s][1])))
		var ends := [[2, 3], [2, 3], [0, 1], [0, 1]]   # the sides at the low and high end of each wall
		for s in range(4):
			var lo: float = float(span[s][0]) - (0.0 if full[int(ends[s][0])] else T)
			var hi: float = float(span[s][1]) + (0.0 if full[int(ends[s][1])] else T)
			var segs := _subtract(lo, hi, opens[s])
			var wm := wall_m
			if (str(PIECES[i][0]) == "north" and s == 2) or (str(PIECES[i][0]) == "south2" and s == 0):
				wm = "void"   # past the iron gate, and up toward the main line: the line goes on into the dark
			for sg: Array in segs:
				_wall(batch, sb, wm, s, b, float(sg[0]), float(sg[1]), -0.5, h + 0.5, false)
			for op: Array in opens[s]:
				if float(op[2]) < h - 0.01:   # a lintel over a lower doorway, on this side of it
					_wall(batch, sb, wall_m, s, b, float(op[0]), float(op[1]), float(op[2]), h, true)
	batch.bake(self, "DeepShell")


## Is [lo, hi] all doorway?
func _covered(opens: Array, lo: float, hi: float) -> bool:
	var segs := _subtract(lo, hi, opens)
	for sg: Array in segs:
		if float(sg[1]) - float(sg[0]) > 0.05:
			return false
	return true


func _subtract(lo: float, hi: float, opens: Array) -> Array:
	var segs: Array = [[lo, hi]]
	for op: Array in opens:
		var out: Array = []
		for sg: Array in segs:
			var a: float = sg[0]
			var c: float = sg[1]
			var oa: float = op[0]
			var ob: float = op[1]
			if ob <= a or oa >= c:
				out.append(sg)
				continue
			if oa > a:
				out.append([a, oa])
			if ob < c:
				out.append([ob, c])
		segs = out
	return segs


## A wall piece along side `s` of box `b`, from `a` to `c` along the wall, `y0`..`y1` high. Outside the box
## (a full wall), or inside it (`inner`: a lintel over a doorway, so it never overlaps the next piece's ceiling).
func _wall(batch, sb: StaticBody3D, mk: String, s: int, b: AABB, a: float, c: float, y0: float, y1: float, inner: bool) -> void:
	var t0 := 0.0
	var t1 := 0.0
	match s:
		0:
			t0 = b.position.x - T if not inner else b.position.x
			t1 = b.position.x if not inner else b.position.x + T * 0.5
			_solid(batch, sb, mk, Vector3(t0, y0, a), Vector3(t1, y1, c))
		1:
			t0 = b.end.x if not inner else b.end.x - T * 0.5
			t1 = b.end.x + T if not inner else b.end.x
			_solid(batch, sb, mk, Vector3(t0, y0, a), Vector3(t1, y1, c))
		2:
			t0 = b.position.z - T if not inner else b.position.z
			t1 = b.position.z if not inner else b.position.z + T * 0.5
			_solid(batch, sb, mk, Vector3(a, y0, t0), Vector3(c, y1, t1))
		3:
			t0 = b.end.z if not inner else b.end.z - T * 0.5
			t1 = b.end.z + T if not inner else b.end.z
			_solid(batch, sb, mk, Vector3(a, y0, t0), Vector3(c, y1, t1))


## A box from corner `a` to corner `c`, drawn and solid.
func _solid(batch, sb: StaticBody3D, mk: String, a: Vector3, c: Vector3) -> void:
	var size := (c - a).abs()
	if size.x < 0.005 or size.y < 0.005 or size.z < 0.005:
		return
	var mid := (a + c) * 0.5
	batch.box(_mat(mk), size, mid)
	PROPS._shape(sb, size, mid)


# ---------- the railway: rails, brick ribs, signs, the rockfall
func _build_line() -> void:
	var pts := PackedVector3Array()
	var z := RAIL_Z0
	while z >= RAIL_Z1:
		pts.append(Vector3(0.0, Terrain.RAIL_TOP, z))
		z -= 2.0
	var rails := Node3D.new()
	rails.name = "DeepRails"
	add_child(rails)
	PROPS.rails(rails, pts)
	var b := PROPS.Batch.new()
	var steel := _mat("steel")
	# steel ribs every 5 m along the line, and soot-black ceiling beams
	for i in range(_box.size()):
		if _kind[i] != "line" or i == _sealed:
			continue
		var bx: AABB = _box[i]
		var h := bx.size.y
		var zz := bx.end.z - 2.5
		while zz > bx.position.z + 0.5:
			for sx: float in [bx.position.x + 0.12, bx.end.x - 0.12]:
				b.box(steel, Vector3(0.24, h, 0.3), Vector3(sx, h * 0.5, zz))
			b.box(steel, Vector3(bx.size.x, 0.3, 0.3), Vector3(bx.get_center().x, h - 0.15, zz))
			zz -= 5.0
	# the rockfall at the south end: the old line is caved in for good (the valley's edge is right behind it)
	var rock := _mat("rock")
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in range(14):
		var p := Vector3(rng.randf_range(-2.7, 2.7), rng.randf_range(0.0, 1.8), rng.randf_range(20.5, 24.5))
		var sc := rng.randf_range(0.6, 1.4)
		b.ball(rock, 1.0, p, Vector3(sc, sc * 0.75, sc), 8)
	PROPS.add_solid(self, Vector3(6.0, 2.8, 4.0), Vector3(0.0, 1.4, 23.0))
	PROPS.add_solid(self, Vector3(6.0, 1.1, 1.6), Vector3(0.0, 0.55, 20.3))
	b.box(_mat("timber"), Vector3(2.8, 0.3, 0.3), Vector3(0.0, 0.7, 18.6))   # a buffer stop in front of it
	for sx: float in [-1.0, 1.0]:
		b.box(_mat("timber"), Vector3(0.3, 0.8, 0.3), Vector3(sx * 1.1, 0.4, 18.75))
	PROPS.add_solid(self, Vector3(2.8, 0.9, 0.5), Vector3(0.0, 0.45, 18.7))
	# The branch up to the main line leaves the south line to the west, and it's caved in at the mouth: a wall
	# of rubble up to the roof (Cryptid Forest 2 blows it open). Its own node, so the blast can take it away.
	var br := PackedVector3Array()   # the branch's rails: a curve off the main line, then due west
	for pt: Vector2 in [Vector2(0.0, 5.0), Vector2(-0.3, 7.0), Vector2(-1.1, 8.9), Vector2(-2.4, 10.5), Vector2(-4.0, 11.6), Vector2(-6.0, BRANCH_Z)]:
		br.append(Vector3(pt.x, Terrain.RAIL_TOP, pt.y))
	var bx := -8.0
	while bx >= BRANCH_X1 + 1.0:
		br.append(Vector3(bx, Terrain.RAIL_TOP, BRANCH_Z))
		bx -= 2.0
	var brn := Node3D.new()
	brn.name = "BranchRails"
	add_child(brn)
	PROPS.rails(brn, br)
	_rockfall = Node3D.new()
	_rockfall.name = "Rockfall"
	add_child(_rockfall)
	var rb := PROPS.Batch.new()
	for i in range(16):
		var p := Vector3(rng.randf_range(-6.8, -3.2), rng.randf_range(0.0, 2.0), rng.randf_range(9.4, 14.6))
		var sc := rng.randf_range(0.6, 1.4)
		rb.ball(rock, 1.0, p, Vector3(sc, sc * 0.75, sc), 8)
	for i in range(10):   # up to the roof
		var p := Vector3(rng.randf_range(-7.0, -4.4), rng.randf_range(2.4, 4.4), rng.randf_range(9.3, 14.7))
		var sc := rng.randf_range(0.7, 1.2)
		rb.ball(rock, 1.0, p, Vector3(sc, sc * 0.8, sc), 8)
	rb.bake(_rockfall, "Rubble")
	PROPS.add_solid(_rockfall, Vector3(4.0, 5.0, 6.0), Vector3(-5.6, 2.5, BRANCH_Z))
	PROPS.add_solid(_rockfall, Vector3(1.2, 1.1, 6.0), Vector3(-3.4, 0.55, BRANCH_Z))
	# a board on a post at the mouth of the branch, facing the line: you read it looking down the branch
	var sp := Vector3(-2.75, 0.0, BRANCH_Z - 3.35)
	b.box(_mat("timber"), Vector3(0.12, 2.3, 0.12), sp + Vector3(0, 1.15, 0))
	b.box(_mat("plank"), Vector3(0.05, 0.55, 1.7), sp + Vector3(0.0, 2.05, 0.85))
	PROPS._label(self, "TO MAIN LINE", sp + Vector3(0.03, 2.05, 0.85), 0.13, Color(0.85, 0.8, 0.68), Vector3(0, PI * 0.5, 0))
	# after the blast: broken rock pushed against the walls, and a sign for the way the train comes down
	_cleared = Node3D.new()
	_cleared.name = "RockfallCleared"
	_cleared.visible = false
	add_child(_cleared)
	var cb := PROPS.Batch.new()
	for i in range(14):
		var sz := 9.5 if i % 2 == 0 else 14.5
		var p := Vector3(rng.randf_range(-16.0, -3.6), rng.randf_range(0.0, 0.4), sz + rng.randf_range(-0.2, 0.2))
		var sc := rng.randf_range(0.4, 0.8)
		cb.ball(rock, 1.0, p, Vector3(sc, sc * 0.6, sc), 8)
	cb.bake(_cleared, "Rubble")
	PROPS._label(_cleared, "UP TO THE MAIN LINE  >", Vector3(-12.0, 2.6, BRANCH_Z + 2.97), 0.22, Color(0.85, 0.8, 0.68), Vector3(0, PI, 0))
	# DANGER signs at both ends of the gas, and a little haze in it you can just see in your light
	for e: Array in [[-54.5, 0.0], [-75.5, PI]]:
		var post := Vector3(2.35, 0.0, float(e[0]))
		b.box(_mat("timber"), Vector3(0.12, 2.1, 0.12), post + Vector3(0, 1.05, 0))
		b.box(_mat("plank"), Vector3(1.4, 0.75, 0.05), post + Vector3(-0.45, 1.75, 0.0))
		var lab := PROPS._label(self, "DANGER! GAS!\nNO FIRE PAST HERE", post + Vector3(-0.45, 1.75, 0.03 if float(e[1]) == 0.0 else -0.03), 0.11, Color(0.75, 0.12, 0.08), Vector3(0, float(e[1]), 0))
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var haze := CPUParticles3D.new()
	haze.name = "Gas"
	haze.position = Vector3(0.0, 1.2, (GAS[2] + GAS[3]) * 0.5)
	haze.amount = 36
	haze.lifetime = 9.0
	haze.preprocess = 9.0
	haze.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	haze.emission_box_extents = Vector3(2.6, 1.0, (GAS[3] - GAS[2]) * 0.5)
	haze.direction = Vector3(0, 1, 0)
	haze.spread = 180.0
	haze.initial_velocity_min = 0.02
	haze.initial_velocity_max = 0.12
	haze.gravity = Vector3.ZERO
	haze.scale_amount_min = 1.6
	haze.scale_amount_max = 3.2
	haze.color = Color(0.55, 0.62, 0.45, 0.07)
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.material = PROPS._smoke_mat()
	haze.mesh = q
	add_child(haze)
	# signs on the lamp room walls, either side of the line
	PROPS._label(self, "DEEP LINE: TO CINDER GAP", Vector3(4.4, 2.8, -5.97), 0.2, Color(0.85, 0.8, 0.68))
	PROPS._label(self, "TO MAIN LINE (CLOSED)", Vector3(-4.2, 2.8, 5.97), 0.16, Color(0.85, 0.8, 0.68), Vector3(0, PI, 0))
	PROPS._label(self, "No. 2 WORKINGS  ·  LUNCH ROOM  >", Vector3(-4.97, 2.2, -38.0), 0.24, Color(0.85, 0.8, 0.68), Vector3(0, PI * 0.5, 0))
	b.bake(self, "DeepLine")


# ---------- the lamp room: headlamps, Pip, chalk, the phone, the lamp
func _build_lamp_room() -> void:
	var b := PROPS.Batch.new()
	var wood := _mat("timber")
	var plank := _mat("plank")
	var iron := _mat("iron")
	# the carbide lamp hanging from the ceiling on a chain: the light that keeps the monsters out
	var lamp := PROPS._lantern(self, LAMP, 1.7, 12.0)
	lamp.light_color = Color(1.0, 0.78, 0.5)
	b.cyl(iron, 0.012, 0.012, 5.5 - LAMP.y - 0.3, LAMP + Vector3(0, (5.5 - LAMP.y + 0.3) * 0.5, 0), Vector3.ZERO, 4)
	# a bench along the west wall
	b.box(plank, Vector3(0.5, 0.06, 3.0), Vector3(-5.6, 0.48, 4.2))
	for z: float in [3.0, 5.4]:
		b.box(wood, Vector3(0.4, 0.45, 0.08), Vector3(-5.6, 0.22, z))
	# the chalk box on the bench
	b.box(_mat("plank"), Vector3(0.28, 0.12, 0.18), Vector3(-5.55, 0.57, 4.5))
	for k in range(5):
		b.cyl(_mat("chalk"), 0.012, 0.012, 0.24, Vector3(-5.6 + k * 0.025, 0.64, 4.5), Vector3(0, 0, PI * 0.5), 5)
	# the headlamp shelf, three lamps on it
	b.box(plank, Vector3(0.4, 0.04, 1.6), Vector3(-5.8, 1.25, -3.0))
	for k in range(3):
		var hp := Vector3(-5.75, 1.33, -3.5 + k * 0.5)
		b.cyl(_mat("steel"), 0.06, 0.06, 0.1, hp, Vector3(0, 0, PI * 0.5), 10)
		b.cyl(Mats.glow(Color(1.0, 0.9, 0.6), 0.8), 0.045, 0.045, 0.01, hp + Vector3(0.055, 0, 0), Vector3(0, 0, PI * 0.5), 10)
		b.box(_mat("dirt"), Vector3(0.02, 0.03, 0.35), hp + Vector3(-0.02, -0.02, 0))
	PROPS._label(self, "LAMPS", Vector3(-5.95, 1.75, -3.0), 0.12, Color(0.85, 0.8, 0.68), Vector3(0, PI * 0.5, 0))
	# Pip's cage on a hook, with Pip in it
	var pc := Vector3(-5.6, 1.5, 1.5)
	b.box(iron, Vector3(0.4, 0.03, 0.03), pc + Vector3(0.2, 0.42, 0))
	var lamp_b := b
	b = PROPS.Batch.new()   # (Pip and the cage are their own mesh: gone from the hook once you've taken them)
	b.cyl(Mats.solid(Color(0.55, 0.45, 0.2), 0.5, 0.6), 0.14, 0.14, 0.02, pc, Vector3.ZERO, 12)
	b.cyl(Mats.solid(Color(0.55, 0.45, 0.2), 0.5, 0.6), 0.05, 0.14, 0.08, pc + Vector3(0, 0.34, 0), Vector3.ZERO, 12)
	for k in range(10):
		var a := TAU * k / 10.0
		b.cyl(Mats.solid(Color(0.55, 0.45, 0.2), 0.5, 0.6), 0.004, 0.004, 0.3, pc + Vector3(cos(a) * 0.135, 0.15, sin(a) * 0.135), Vector3.ZERO, 3)
	var pip := Mats.solid(Color(0.98, 0.82, 0.12), 0.6)
	b.ball(pip, 0.045, pc + Vector3(0, 0.1, 0), Vector3(0.9, 1.0, 1.3), 8)
	b.ball(pip, 0.028, pc + Vector3(0, 0.16, 0.04), Vector3.ONE, 8)
	b.box(Mats.solid(Color(0.9, 0.5, 0.1)), Vector3(0.012, 0.012, 0.02), pc + Vector3(0, 0.155, 0.07))
	b.cyl(wood, 0.006, 0.006, 0.2, pc + Vector3(0, 0.06, 0), Vector3(0, 0, PI * 0.5), 4)
	_pip_node = b.bake(self, "Pip")
	b = lamp_b
	PROPS._label(self, "PIP", Vector3(-5.95, 2.1, 1.5), 0.1, Color(0.85, 0.8, 0.68), Vector3(0, PI * 0.5, 0))
	# the old railroad phone on the east wall
	var ph := Vector3(5.82, 1.4, -3.6)
	b.box(Mats.solid(Color(0.12, 0.16, 0.12), 0.6, 0.3), Vector3(0.18, 0.55, 0.38), ph)
	b.box(Mats.solid(Color(0.05, 0.05, 0.05), 0.4), Vector3(0.08, 0.24, 0.06), ph + Vector3(-0.12, 0.0, 0.12))
	b.cyl(Mats.solid(Color(0.6, 0.5, 0.25), 0.3, 0.8), 0.04, 0.04, 0.03, ph + Vector3(-0.1, 0.16, -0.08), Vector3(0, 0, PI * 0.5), 10)
	PROPS._label(self, "DEEP LINE PHONE", ph + Vector3(-0.1, 0.42, 0.0), 0.06, Color(0.85, 0.8, 0.68), Vector3(0, -PI * 0.5, 0))
	# lockers against the north wall, east of the line
	for k in range(4):
		var lp := Vector3(3.6 + k * 0.55, 0.95, -5.72)
		b.box(Mats.solid(Color(0.2, 0.25, 0.22), 0.55, 0.4), Vector3(0.52, 1.9, 0.5), lp)
		b.box(_mat("dirt"), Vector3(0.3, 0.02, 0.01), lp + Vector3(0, 0.6, 0.255))
	PROPS.add_solid(self, Vector3(2.3, 1.9, 0.5), Vector3(4.42, 0.95, -5.72))
	b.bake(self, "LampRoom")


# ---------- the mine: timber sets, the lunch room (Wade's note), the dead-end spur
func _build_galleries() -> void:
	var b := PROPS.Batch.new()
	var wood := _mat("timber")
	for i in range(_box.size()):
		if _kind[i] != "gallery" or str(PIECES[i][0]) in ["g1", "g3"]:
			continue
		var bx: AABB = _box[i]
		var h := bx.size.y
		var along_x := bx.size.x > bx.size.z
		var length := bx.size.x if along_x else bx.size.z
		var t := 1.2
		while t < length - 0.6:
			if along_x:
				var x := bx.position.x + t
				for sz: float in [bx.position.z + 0.11, bx.end.z - 0.11]:
					b.box(wood, Vector3(0.2, h - 0.2, 0.2), Vector3(x, (h - 0.2) * 0.5, sz))
				b.box(wood, Vector3(0.22, 0.22, bx.size.z), Vector3(x, h - 0.11, bx.get_center().z))
			else:
				var z := bx.position.z + t
				for sx: float in [bx.position.x + 0.11, bx.end.x - 0.11]:
					b.box(wood, Vector3(0.2, h - 0.2, 0.2), Vector3(sx, (h - 0.2) * 0.5, z))
				b.box(wood, Vector3(bx.size.x, 0.22, 0.22), Vector3(bx.get_center().x, h - 0.11, z))
			t += 2.4
	# the dead end of the spur: caved in
	var rock := _mat("rock")
	var rng := RandomNumberGenerator.new()
	rng.seed = 919
	for i in range(9):
		var sc := rng.randf_range(0.5, 1.0)
		b.ball(rock, 1.0, Vector3(rng.randf_range(-60.0, -57.5), rng.randf_range(0.0, 1.4), rng.randf_range(-42.4, -39.6)), Vector3(sc, sc * 0.8, sc), 8)
	PROPS.add_solid(self, Vector3(2.6, 2.4, 3.2), Vector3(-58.7, 1.2, -41.0))
	# coal seams showing in the spur's walls
	for k in range(4):
		b.box(_mat("coal"), Vector3(3.2, 0.5, 0.06), Vector3(-44.0 - k * 4.0, 1.5 + (k % 2) * 0.4, -42.57))
	# the lunch room: a table and benches, lockers, a lunch pail
	var lc := Vector3(-33.4, 0.0, -71.0)
	var plank := _mat("plank")
	b.box(plank, Vector3(1.0, 0.06, 4.0), lc + Vector3(0, 0.78, 0))
	for z: float in [-1.7, 1.7]:
		b.box(wood, Vector3(0.9, 0.75, 0.08), lc + Vector3(0, 0.375, z))
	for sx: float in [-0.95, 0.95]:
		b.box(plank, Vector3(0.32, 0.05, 3.6), lc + Vector3(sx, 0.45, 0))
		for z: float in [-1.5, 1.5]:
			b.box(wood, Vector3(0.28, 0.45, 0.06), lc + Vector3(sx, 0.22, z))
	PROPS.add_solid(self, Vector3(1.0, 0.8, 4.0), lc + Vector3(0, 0.4, 0))
	b.cyl(Mats.solid(Color(0.4, 0.42, 0.44), 0.4, 0.8), 0.1, 0.1, 0.18, lc + Vector3(0.2, 0.9, 0.8), Vector3.ZERO, 12)
	for k in range(5):
		var lp := Vector3(-40.72, 0.95, -73.2 + k * 0.56)
		b.box(Mats.solid(Color(0.2, 0.25, 0.22), 0.55, 0.4), Vector3(0.5, 1.9, 0.54), lp)
		b.box(_mat("dirt"), Vector3(0.01, 0.02, 0.3), lp + Vector3(0.255, 0.6, 0))
	PROPS.add_solid(self, Vector3(0.5, 1.9, 2.8), Vector3(-40.72, 0.95, -72.08))
	# Wade's locker: door hanging open, a "W" scratched on it, a folded note inside
	PROPS._label(self, "W", Vector3(-40.45, 1.45, -71.0), 0.18, Color(0.85, 0.83, 0.78), Vector3(0, PI * 0.5, 0))
	b.box(Mats.solid(Color(0.92, 0.9, 0.8), 0.9), Vector3(0.01, 0.12, 0.09), Vector3(-40.42, 1.12, -71.0))
	PROPS._label(self, "LUNCH ROOM", Vector3(-30.95, 2.6, -71.0), 0.16, Color(0.85, 0.8, 0.68), Vector3(0, -PI * 0.5, 0))
	b.bake(self, "Galleries")


# ---------- the cavern: an old handcar, a mine cart on its side, a dead signal, boulders
func _build_cavern() -> void:
	var b := PROPS.Batch.new()
	var steel := _mat("steel")
	var wood := _mat("timber")
	# an old handcar, pushed off the line onto the cavern floor (kept off the rails: kids follow the rails north)
	var hc := Vector3(8.5, 0.0, -95.0)
	b.box(_mat("plank"), Vector3(1.9, 0.12, 2.4), hc + Vector3(0, 0.82, 0))
	for sx: float in [-0.755, 0.755]:
		for sz: float in [-0.8, 0.8]:
			b.cyl(steel, 0.3, 0.3, 0.08, hc + Vector3(sx, 0.75, sz), Vector3(0, 0, PI * 0.5), 12)
	b.box(steel, Vector3(0.12, 1.1, 0.12), hc + Vector3(0, 1.4, 0))
	b.box(steel, Vector3(0.1, 0.1, 2.0), hc + Vector3(0, 1.95, 0), Vector3(0.25, 0, 0))
	PROPS.add_solid(self, Vector3(1.9, 1.0, 2.4), hc + Vector3(0, 0.5, 0))
	# a mine cart tipped on its side
	var mc := Vector3(-8.0, 0.0, -104.0)
	b.box(steel, Vector3(1.0, 1.4, 0.9), mc + Vector3(0, 0.45, 0), Vector3(0, 0.3, PI * 0.5))
	PROPS.add_solid(self, Vector3(1.4, 0.9, 1.0), mc + Vector3(0, 0.45, 0), Vector3(0, 0.3, 0))
	# a signal post by the north tunnel, its lamp long dead
	var sg := Vector3(4.6, 0.0, -107.0)
	b.cyl(steel, 0.07, 0.09, 4.0, sg + Vector3(0, 2.0, 0), Vector3.ZERO, 8)
	b.box(Mats.solid(Color(0.5, 0.1, 0.08), 0.8), Vector3(0.9, 0.16, 0.05), sg + Vector3(-0.45, 3.6, 0), Vector3(0, 0, -0.6))
	b.cyl(Mats.solid(Color(0.15, 0.03, 0.03), 0.3), 0.08, 0.08, 0.06, sg + Vector3(0, 3.2, 0.06), Vector3(PI * 0.5, 0, 0), 10)
	PROPS.add_solid(self, Vector3(0.25, 4.0, 0.25), sg + Vector3(0, 2.0, 0))
	# boulders round the edges (and timber props holding up the roof)
	var rock := _mat("rock")
	var rng := RandomNumberGenerator.new()
	rng.seed = 929
	for i in range(16):
		var side := i % 4
		var p := Vector3.ZERO
		match side:
			0: p = Vector3(rng.randf_range(-13.0, -11.0), 0.0, rng.randf_range(-109.0, -85.0))
			1: p = Vector3(rng.randf_range(11.0, 13.0), 0.0, rng.randf_range(-109.0, -85.0))
			2: p = Vector3(rng.randf_range(-12.0, -5.0), 0.0, rng.randf_range(-109.0, -107.0))
			3: p = Vector3(rng.randf_range(6.0, 12.0), 0.0, rng.randf_range(-87.0, -85.0))
		if side == 0 and p.z > -100.0 and p.z < -93.0:
			continue   # keep the gallery's doorway clear
		var sc := rng.randf_range(0.6, 1.3)
		p.y = sc * 0.3
		b.ball(rock, 1.0, p, Vector3(sc, sc * 0.7, sc), 8)
		PROPS.add_solid(self, Vector3(sc * 1.6, sc * 0.9, sc * 1.6), p + Vector3(0, sc * 0.05, 0))
	for p: Vector3 in [Vector3(-7.0, 0.0, -88.0), Vector3(7.0, 0.0, -101.0), Vector3(-6.0, 0.0, -106.0)]:
		b.box(wood, Vector3(0.3, 9.0, 0.3), p + Vector3(0, 4.5, 0))
		PROPS.add_solid(self, Vector3(0.3, 9.0, 0.3), p + Vector3(0, 4.5, 0))
	PROPS._label(self, "No. 2 SWITCHYARD", Vector3(13.97, 3.5, -97.0), 0.22, Color(0.85, 0.8, 0.68), Vector3(0, -PI * 0.5, 0))
	b.bake(self, "Cavern")


# ---------- the end of the slice: the iron gate, Wade's cap, his W
func _build_end() -> void:
	var b := PROPS.Batch.new()
	var iron := _mat("iron")
	var gz := -128.0
	var xfs: Array[Transform3D] = []
	var x := -2.9
	while x <= 2.9:
		if absf(x - BENT_X) > 0.25:   # two bars are bent apart: just wide enough for a man (Wade), or a little one
			xfs.append(Transform3D(Basis.from_scale(Vector3(1, 5.0, 1)), Vector3(x, 2.5, gz)))
		x += 0.2
	for s: float in [-1.0, 1.0]:   # each bent bar: straight, bowed out at chest height, straight again
		var x0 := BENT_X + s * 0.15
		var mid := Vector3(x0 + s * 0.2, 1.9, gz)
		PROPS._bseg(b, iron, Vector3(x0, 0.0, gz), Vector3(x0, 1.2, gz), 0.035)
		PROPS._bseg(b, iron, Vector3(x0, 1.2, gz), mid, 0.035)
		PROPS._bseg(b, iron, mid, Vector3(x0, 2.6, gz), 0.035)
		PROPS._bseg(b, iron, Vector3(x0, 2.6, gz), Vector3(x0, 5.0, gz), 0.035)
	PROPS._multi(self, PROPS._box_mesh(Vector3(0.035, 1.0, 0.035)), iron, xfs)
	for y: float in [0.25, 2.4, 4.75]:
		b.box(iron, Vector3(6.0, 0.08, 0.06), Vector3(0, y, gz))
	PROPS.add_solid(self, Vector3(6.0, 5.0, 0.2), Vector3(0, 2.5, gz))
	b.box(_mat("plank"), Vector3(1.7, 0.5, 0.04), Vector3(-1.2, 1.7, gz + 0.06))
	PROPS._label(self, "CINDER GAP  4 MI", Vector3(-1.2, 1.7, gz + 0.085), 0.14, Color(0.9, 0.86, 0.75))
	b.box(_mat("paint_red"), Vector3(1.5, 0.32, 0.04), Vector3(-1.2, 1.15, gz + 0.06))
	PROPS._label(self, "DEEP LINE CLOSED 1979", Vector3(-1.2, 1.15, gz + 0.085), 0.09, Color(0.95, 0.9, 0.85))
	# Wade's orange hunting cap, hung on a bar so someone would find it
	var cap := Vector3(1.2, 1.55, gz + 0.1)
	var orange := Mats.unique_glow(Color(1.0, 0.42, 0.08), 0.35)
	var cb := PROPS.Batch.new()
	cb.ball(orange, 0.11, cap, Vector3(1.0, 0.7, 1.0), 12)
	cb.box(orange, Vector3(0.2, 0.015, 0.1), cap + Vector3(0, -0.04, 0.1))
	_cap_node = cb.bake(self, "WadeCap")
	# a W and an arrow scratched into the brick, pointing on through the gate
	PROPS._label(self, "W", Vector3(2.96, 1.7, -124.5), 0.34, Color(0.85, 0.83, 0.78), Vector3(0, -PI * 0.5, 0))
	# and a chalk arrow on the ground, pointing on through the gate
	var arrow := MeshInstance3D.new()
	arrow.mesh = _arrow_mesh()
	arrow.material_override = _chalk_mat()
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arrow)
	arrow.transform = Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(1.9, 0.03, -125.5))
	b.bake(self, "Gate")


# ---------- a cage lift (the top one and the bottom one): bars on three sides, open on +X
func _cage(parent: Node3D, top: bool) -> void:
	var b := PROPS.Batch.new()
	var iron := _mat("iron")
	var w := 1.1     # deep (x)
	var l := 1.4     # wide (z)
	var h := 2.4
	for c: Vector2 in [Vector2(-w * 0.5, -l * 0.5), Vector2(-w * 0.5, l * 0.5), Vector2(w * 0.5, -l * 0.5), Vector2(w * 0.5, l * 0.5)]:
		b.box(iron, Vector3(0.06, h, 0.06), Vector3(c.x, h * 0.5, c.y))
	b.box(iron, Vector3(w, 0.05, l), Vector3(0, h, 0))
	b.box(_mat("plank"), Vector3(w, 0.3, l), Vector3(0, 0.15, 0))   # a raised floor (clear of the track ballast)
	var xfs: Array[Transform3D] = []
	for k in range(1, 7):
		var f := -l * 0.5 + l * k / 7.0
		xfs.append(Transform3D(Basis.from_scale(Vector3(1, h, 1)), Vector3(-w * 0.5, h * 0.5, f)))
	for k in range(1, 5):
		var f := -w * 0.5 + w * k / 5.0
		for sz: float in [-l * 0.5, l * 0.5]:
			xfs.append(Transform3D(Basis.from_scale(Vector3(1, h, 1)), Vector3(f, h * 0.5, sz)))
	PROPS._multi(parent, PROPS._box_mesh(Vector3(0.025, 1.0, 0.025)), iron, xfs)
	# the open gate folded back against the side, and a lever
	b.box(iron, Vector3(0.03, h - 0.2, 0.7), Vector3(w * 0.5 + 0.02, h * 0.5, l * 0.5 + 0.35), Vector3(0, -1.3, 0))
	b.box(iron, Vector3(0.05, 0.05, 0.4), Vector3(-w * 0.5 + 0.1, 1.1, -l * 0.5 + 0.2), Vector3(0.6, 0, 0))
	b.ball(Mats.solid(Color(0.6, 0.08, 0.05), 0.5), 0.04, Vector3(-w * 0.5 + 0.1, 1.22, -l * 0.5 + 0.35))
	b.bake(parent, "Cage")
	var sb := PROPS._body(parent)
	PROPS._shape(sb, Vector3(0.08, h, l), Vector3(-w * 0.5, h * 0.5, 0))
	for sz: float in [-l * 0.5, l * 0.5]:
		PROPS._shape(sb, Vector3(w, h, 0.08), Vector3(0, h * 0.5, sz))
	PROPS._shape(sb, Vector3(w, 0.1, l), Vector3(0, h + 0.05, 0))
	PROPS._shape(sb, Vector3(w, 0.3, l), Vector3(0, 0.15, 0))
	# a dim red lamp: up in the big tunnel it's the only light, so you can find the cage
	var red := PROPS._omni(parent, Vector3(-w * 0.5 + 0.12, h - 0.25, 0), Color(1.0, 0.18, 0.1), 1.2 if top else 0.6, 5.0, 0.8)
	PROPS._noshadow(Mats.ball(red, 0.05, Vector3.ZERO, Mats.glow(Color(1.0, 0.2, 0.1), 3.0), Vector3.ONE, 8))
	var sign_pos := Vector3(-w * 0.5 - 0.02, h + 0.35, 0)
	if top:
		b = PROPS.Batch.new()
		b.box(_mat("plank"), Vector3(0.04, 0.4, 1.3), Vector3(w * 0.5 + 0.02, h + 0.3, 0))
		b.bake(parent, "Sign")
		PROPS._label(parent, "DEEP LINE", Vector3(w * 0.5 + 0.045, h + 0.3, 0), 0.16, Color(0.9, 0.86, 0.75), Vector3(0, PI * 0.5, 0))
	else:
		PROPS._label(parent, "UP", sign_pos + Vector3(1.15, -0.2, 0), 0.14, Color(0.9, 0.86, 0.75), Vector3(0, PI * 0.5, 0))


# ================================================================ runtime
var _label: Label
var _fade: ColorRect
var _lifting := false
var _gas_t := 0.0
var _gas_told := false
var _torch_told := false
var _beast_told := false          # the first time the Beast's eyes are in sight: how to beat it
var _pip_t := 3.0
var _amb_t := 6.0
var _was_deep := false
var _kit_sent := false
var _calling := false
var _ring_t := 0.0
var _fuse_on := false
var _chalk: Array[Node3D] = []
var _chalk_data: Array = []      # [at, normal, yaw] of each mark, for friends who join later
var _pip_node: Node3D
var _cap_node: Node3D
var _light: Node3D               # the dancing lights' fake train lamp coming down the tunnel
var _light_from := Vector3.ZERO
var _light_to := Vector3.ZERO
var _light_t0 := 0.0
var _light_dur := 0.0
var _chuff_t := 0.0
# host
var _host_t := 0.0
var _empty_t := 0.0
var _beast_cd := 25.0            # game.now before which no Beast comes (a moment to look round first)
var _had_beast := false
var _light_next := 0.0
var _wisps := {}                 # cid -> game.now when they go
const MAX_CHALK := 80


func setup(g) -> void:
	game = g
	var hud = game.hud
	_label = hud._label("", 16, Color(0.95, 0.85, 0.45))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.root.add_child(_label)
	hud._place(_label, Control.PRESET_CENTER_BOTTOM, -330, -146, 330, -120)
	_label.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)


## Something to press E on down here (or the top cage): {key, kind: "deep", what} or {}.
func interact_at(p: Vector3) -> Dictionary:
	if game == null:
		return {}
	if p.distance_to(top_cage) < 1.5:
		return {"key": "deep_down", "kind": "deep", "what": "lift_down", "text": "E  Take the cage lift down (the Deep Line)"}
	if not World.is_deep(p):
		return {}
	for k in USE:
		var at: Vector3 = points[k]
		if Vector2(p.x - at.x, p.z - at.z).length() < float(USE[k][1]) and absf(p.y - at.y) < 2.0:
			var text := ""
			match k:
				"lift_up": text = "E  Ride the cage lift back up"
				"headlamp":
					if Profile.count("headlamp") == 0:
						text = "E  Take a miner's headlamp"
					elif Profile.count("battery") < 2:
						text = "E  Take spare batteries for your lamp"
					else:
						text = "Miner's headlamps and batteries (you have plenty)"
				"canary": text = "E  Take Pip the canary" if Profile.count("canary") == 0 else "Pip's hook (Pip is with you)"
				"chalk": text = "E  Take some chalk" if Profile.count("chalk") < 20 else "A box of chalk (your pockets are full)"
				"phone": text = "E  Answer the ringing phone!" if phone_rings() else "E  Pick up the old railroad phone"
				"rockfall":
					if game.flags.has("rockfall_clear") or _fuse_on:
						continue
					if not _blast_time():
						text = "A rockfall. The way up to the main line is caved in."
					else:
						text = "E  Light the dynamite, then RUN!" if Profile.count("dynamite") > 0 else "The cave-in. Hank has the dynamite for it."
				"note":
					if game.flags.has("deep_note"):
						text = "Wade's locker (you read his note)"
					else:
						return {"key": "deep_note", "kind": "deep", "what": k, "text": "Press E  Look in the locker with the W on it", "hold": 0.8}
				"cap":
					text = "E  Take the orange hunting cap off the gate" if not game.flags.has("wade_cap") else ("Two bars are bent apart, just wide enough for a man... or a little one. The line goes on into the dark, toward Cinder Gap. The gate needs a key, and a train." if Settings.part2 else "Two bars are bent apart, just wide enough for a man... or a little one. The line goes on into the dark. (That's for Part Two!)")
			if text.begins_with("E  "):
				var t := {"key": "deep_" + k, "kind": "deep", "what": k, "text": text}
				if k == "rockfall":
					t["hold"] = 0.8
				return t
			return {"key": "deep_x", "kind": "none", "text": text}
	return {}


## E pressed on one of the above.
func use(what: String) -> void:
	var me: Player = game.local_player
	if me == null:
		return
	match what:
		"lift_down": _ride(me, bottom_cage, Vector3.LEFT, true)
		"lift_up": _ride(me, top_cage, top_face, false)
		"headlamp":
			if Profile.count("headlamp") == 0:
				Profile.add_item("headlamp", 1)
				if Profile.count("battery") < 2:
					Profile.add_item("battery", 2 - Profile.count("battery"))
				Profile.save_profile()
				me.refresh_light()
				Sfx.play("pickup", -4.0)
				game.hud.message("You put on a miner's headlamp: a wider beam, and the batteries last twice as long. There are spare batteries on the shelf too.", Color(0.95, 0.85, 0.45), 8.0)
			elif Profile.count("battery") < 2:
				Profile.add_item("battery", 2 - Profile.count("battery"))
				Profile.save_profile()
				Sfx.play("pickup", -4.0)
				game.hud.message("You take spare batteries. (Press F with a dead light to swap one in.)", Color(0.95, 0.85, 0.45), 6.0)
		"canary":
			if Profile.count("canary") == 0:
				Profile.add_item("canary", 1)
				Profile.save_profile()
				Sfx.play("chirp", -4.0, 2.3)
				game.hud.message("You take Pip the canary. Pip looks young... after forty years? The little ones must be feeding Pip. Pip sings while the air is good. If Pip goes quiet, the air is bad: no fire, and get out!", Color(0.95, 0.85, 0.45), 10.0)
		"chalk":
			var n := 20 - Profile.count("chalk")
			if n > 0:
				Profile.add_item("chalk", n)
				Profile.save_profile()
				Sfx.play("pickup", -6.0)
				game.hud.message("+%d chalk. Press X to draw a glowing arrow on the ground the way you're looking. Everyone can see it." % n, Color(0.95, 0.85, 0.45), 8.0)
		"phone":
			if phone_rings():
				_wade_call()
				return
			Sfx.play("rain", -22.0, 2.0)
			game.hud.message("Crackling... and then, far down the line, three slow knocks. Knock. Knock. Knock.", Color(0.85, 0.8, 0.68), 7.0)
			for k in range(3):
				game.get_tree().create_timer(1.3 + k * 0.8).timeout.connect(func() -> void: Sfx.play("knock", -10.0, 0.8))
		"note":
			game.request_flag("deep_note")
		"cap":
			if not game.flags.has("wade_cap"):
				game.request_flag("wade_cap")
		"rockfall":
			if Profile.count("dynamite") > 0 and _blast_time() and not game.flags.has("rockfall_clear") and not _fuse_on:
				_blast_req.rpc_id(1)   # (the stick is used up once the host lights the fuse: _blast_lit)
	_kit_check()


## Cryptid Forest 2's second chapter, once Hank has handed out the dynamite: only then can it be lit here.
func _blast_time() -> bool:
	return Settings.part2 and game.chapter == Story.P2 + 1 and game.progress.get("get_dynamite", false) == true


## Cryptid Forest 2: someone with a headlamp and Pip both (the first chapter's second goal).
func _kit_check() -> void:
	if Settings.part2 and not _kit_sent and Profile.count("headlamp") > 0 and Profile.count("canary") > 0 and not game.flags.has("deep_kit"):
		_kit_sent = true
		game.request_flag("deep_kit")


## Cryptid Forest 2's second chapter, until someone answers: the lamp room's phone is ringing.
func phone_rings() -> bool:
	return Settings.part2 and game != null and game.chapter == Story.P2 + 1 and not game.flags.has("wade_phone")


## Wade on the line: a crackle, three knocks, his voice, the password, and what to do.
func _wade_call() -> void:
	if _calling:
		return
	_calling = true
	_ring_t = 99.0
	var lines := [
		[0.0, "You lift the old phone. Crackling... then three slow knocks, far down the line. Knock. Knock. Knock."],
		[4.5, "And a voice, far away: \"...Hello? Is somebody there? Tell Earl it's Wade! Tell him... it's MUD SOUP. He'll know.\""],
		[11.0, "\"I'm way down under Cinder Gap, with the little ones. I can't get back up the way I came. Bring the old train!\""],
		[17.0, "\"The tunnel up to the main line is caved in, in a side tunnel just south of the lamp room. Blow it open and the train can come down. Tell Earl... mud soup...\" Click. The line goes dead."],
	]
	Sfx.play("rain", -22.0, 2.0)
	for k in range(3):
		game._later(1.3 + k * 0.8, func() -> void: Sfx.play("knock", -10.0, 0.8))
	for ln: Array in lines:
		game._later(maxf(0.01, float(ln[0])), func() -> void: game.hud.message(str(ln[1]), Color(0.95, 0.85, 0.45), 9.0))
	game._later(23.0, func() -> void:
		_calling = false
		game.request_flag("wade_phone"))


# ---------- the dynamite (Cryptid Forest 2): lit at the rockfall, a fuse, a bang, the way open
@rpc("any_peer", "call_local", "reliable")
func _blast_req() -> void:
	if not multiplayer.is_server() or _fuse_on or game.flags.has("rockfall_clear"):
		return
	var by: int = game._sender()
	_blast_lit.rpc_id(by)
	_blast_fuse.rpc(Net.player_name(by))
	game._later(FUSE, func() -> void:
		_blast_boom.rpc()
		game.set_flag("rockfall_clear", by))


## The host lit your dynamite: it's used up.
@rpc("authority", "call_local", "reliable")
func _blast_lit() -> void:
	Profile.take_item("dynamite", 1)
	Profile.save_profile()


@rpc("authority", "call_local", "reliable")
func _blast_fuse(who: String) -> void:
	_fuse_on = true
	var at := global_position + Vector3(-2.6, 0.3, BRANCH_Z)
	var stick := Node3D.new()
	stick.name = "Dynamite"
	add_child(stick)
	stick.global_position = at
	var b := PROPS.Batch.new()
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.7, 0.1, 0.08)
	for i in range(3):
		b.box(red, Vector3(0.09, 0.42, 0.09), Vector3(-0.1 + i * 0.1, 0.21, 0.0))
	b.bake(stick, "Sticks")
	var sp := CPUParticles3D.new()   # the fuse fizzing
	sp.position = Vector3(0.0, 0.48, 0.0)
	sp.amount = 24
	sp.lifetime = 0.4
	sp.direction = Vector3.UP
	sp.spread = 70.0
	sp.initial_velocity_min = 0.8
	sp.initial_velocity_max = 1.6
	sp.gravity = Vector3(0, -4, 0)
	sp.scale_amount_min = 0.03
	sp.scale_amount_max = 0.06
	sp.color = Color(1.0, 0.75, 0.3)
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.8, 0.35)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = sm
	sp.mesh = q
	stick.add_child(sp)
	var ol := OmniLight3D.new()
	ol.light_color = Color(1.0, 0.7, 0.35)
	ol.light_energy = 1.2
	ol.omni_range = 5.0
	ol.position = Vector3(0, 0.5, 0)
	stick.add_child(ol)
	for k in range(int(FUSE * 2.0)):
		game._later(0.01 + k * 0.5, func() -> void:
			if is_instance_valid(stick):
				Sfx.play_at("hiss", at + Vector3.UP * 0.5, -8.0, 2.2, 30.0))
	game.hud.message("%s lit the dynamite! The fuse is fizzing... RUN back up the line, toward the lamp room!" % who, Color(1.0, 0.55, 0.35), FUSE)


@rpc("authority", "call_local", "reliable")
func _blast_boom() -> void:
	_fuse_on = false
	var at := global_position + Vector3(-4.5, 1.0, BRANCH_Z)
	var stick := get_node_or_null("Dynamite")
	if stick:
		stick.queue_free()
	_open_rockfall()
	Sfx.play_at("thunder_near", at, 6.0, 0.55, 140.0)
	Sfx.play_at("rock", at, 2.0, 0.7, 90.0)
	for k in range(6):
		game._later(0.4 + k * 0.3, func() -> void:
			Sfx.play_at("rock", at + Vector3(randf_range(-6, 2), 2.0, randf_range(-2, 2)), -6.0, randf_range(1.0, 1.5), 60.0))
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.75, 0.45)
	flash.light_energy = 12.0
	flash.omni_range = 26.0
	add_child(flash)
	flash.global_position = at
	var tw := flash.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.8)
	tw.tween_callback(flash.queue_free)
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.explosiveness = 0.9
	dust.amount = 60
	dust.lifetime = 6.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(2.5, 1.5, 3.0)
	dust.direction = Vector3(1, 0.2, 0)
	dust.spread = 60.0
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 4.0
	dust.damping_min = 0.8
	dust.damping_max = 1.4
	dust.gravity = Vector3(0, -0.1, 0)
	dust.scale_amount_min = 1.5
	dust.scale_amount_max = 3.5
	dust.color = Color(0.5, 0.45, 0.4, 0.25)
	var dq := QuadMesh.new()
	dq.size = Vector2(1, 1)
	dq.material = PROPS._smoke_mat()
	dust.mesh = dq
	add_child(dust)
	dust.global_position = at
	dust.emitting = true
	game._later(7.0, dust.queue_free)
	var me: Player = game.local_player
	if me and is_instance_valid(me):
		var d := me.global_position.distance_to(at)
		if d < 45.0:
			me.shake = minf(1.0, me.shake + (1.0 - d / 45.0) * 1.2)
		if d < 8.0 and me.alive():
			# too close: knocked flat (a lesson more than a wound, and never on Easy)
			var dmg := {"easy": 0.0, "normal": 20.0, "hard": 35.0}.get(game.diff_id, 20.0) as float
			me.take_damage(dmg, at, 9.0)
			game.hud.message("BOOM! You were too close! (Next time, run further.)", Color(1.0, 0.55, 0.35), 5.0)


## The rubble's gone: the line is open up toward the main line (every computer; also on loading a game where
## it was already blown).
func _open_rockfall() -> void:
	if _rockfall:
		_rockfall.queue_free()
		_rockfall = null
	if _cleared:
		_cleared.visible = true
	_sealed = -1


## Host: a side-quest flag set for the first time.
func on_flag(f: String, by: int) -> void:
	var who := Net.player_name(by) if by > 0 else "Someone"
	match f:
		"deep_down":
			return   # (someone has been down: Cryptid Forest 2's first goal)
		"earl_told":
			pass   # (Cryptid Forest 2: a goal, so the chapter finishes by itself)
		"wade_phone":
			game.announce("%s talked to Wade on the old phone! He's alive, deep under Cinder Gap. He said: tell Earl it's \"mud soup\"." % who, Color(0.95, 0.85, 0.45), 12.0)
			game._award.rpc(100, "Wade's call")
		"rockfall_clear":
			game.announce("BOOM! The rockfall is blown wide open. The Deep Line goes all the way up to the main line again: Number 9 can come down!", Color(0.95, 0.85, 0.45), 12.0)
			game._award.rpc(100, "Blew open the rockfall")

		"deep_note":
			game.announce("%s found a note in a locker: \"Something called me in Earl's voice. I ran, and the little ones' knocking led me to the lift and down here. Every night it calls down the shaft in Earl's voice, so I don't dare go back up. The little ones share their bread, and they showed me the lights can't cross the iron rails. I'm going on with them toward Cinder Gap. Tell Earl I'm alive. - Wade\"" % who, Color(0.95, 0.85, 0.45), 22.0)
			game._award.rpc(60, "Found Wade's note")
			game._give.rpc_id(by if by > 0 else 1, {"battery": 2}, "Wade left these")
		"wade_cap":
			var tail := "Go and tell Earl." if game.progress.get("talk_earl", false) == true else "Wade must be one of the two missing hunters the Sheriff told you about. Somebody called Earl will want to know."
			if not Settings.part2:
				tail += " To be continued in Part Two..." if preview() else " Maybe one day you'll follow him."
			game.announce("%s found Wade's orange hunting cap hanging on the gate, where two bars are bent apart, and a W scratched in the wall. Wade went on toward Cinder Gap: he's alive! %s" % [who, tail], Color(0.95, 0.85, 0.45), 14.0)
			game._award.rpc(150, "Wade's trail")
			game._paid.rpc(60, "Reward from the Sheriff for news of a missing hunter")
	game.save_campaign()


## The purple side-quest light down here: on to Wade's cap, then back up the lift.
func side_step() -> Dictionary:
	var me: Player = game.local_player
	if me == null:
		return {}
	if not World.is_deep(me.global_position):
		# up top: show Earl the cap (once he's in the world)
		var earl: Npc = world.npcs.get("earl")
		if game.flags.has("wade_cap") and not game.flags.has("earl_told") and earl and earl.visible:
			return {"text": "Side quest: Tell Earl that Wade is alive! (purple light)", "pos": earl.global_position}
		if preview() and not game.flags.has("wade_cap"):
			return {"text": ("" if Settings.part2 else "Part 2 preview: ") + "Step into the iron cage by the red lamp and press E to ride down (purple light).", "pos": top_cage}
		return {}
	if not game.flags.has("wade_cap") and Profile.count("headlamp") == 0:
		return {"text": "Take a miner's headlamp from the shelf in the lamp room (purple light).", "pos": points["headlamp"]}
	if not game.flags.has("wade_cap") and Profile.count("canary") == 0:
		return {"text": "Take Pip the canary from the hook: Pip warns you about bad air (purple light).", "pos": points["canary"]}
	if not game.flags.has("wade_cap"):
		return {"text": ("Part 2 preview: " if preview() else "Side quest: ") + "Follow the old rails north into the dark. Where did Wade go? (purple light)", "pos": points["cap"]}
	var tell: bool = game.progress.get("talk_earl", false) == true and not game.flags.has("earl_told")
	return {"text": "Wade is alive down here somewhere! Ride the cage lift back up" + (" and tell Earl" if tell else "") + " (purple light).", "pos": bottom_cage}


## The Deep Line as its own story (Cryptid Forest 2): the "To be continued" words. In Part 1 it's just a place
## to find, so those words would read like the game had ended.
func preview() -> bool:
	return Settings.part2 or (game != null and game.start_at == "deep")


## Cryptid Forest 2: what NEXT says and where the yellow light points. Like side_step (Part 1's purple light),
## step by step: the cage, the headlamp, Pip, Wade's trail, then Earl.
func guide() -> Dictionary:
	var me: Player = game.local_player
	# chapter 1's kit goal still open after Wade's trail is found (a kid skipped Pip, or friends split the kit):
	# back to the lamp room for whatever this player hasn't got
	if Settings.part2 and me and game.flags.has("wade_cap") and game.progress.get("p2_kit", false) != true:
		var want := "headlamp" if Profile.count("headlamp") == 0 else "canary"
		if not World.is_deep(me.global_position):
			return {"text": "Ride the cage lift back down: in the lamp room, take a miner's headlamp AND Pip the canary.", "pos": top_cage}
		return {"text": ("Take a miner's headlamp from the shelf in the lamp room (yellow light)." if want == "headlamp"
			else "Take Pip the canary from the hook in the lamp room (yellow light): Pip warns you about bad air."), "pos": points[want]}
	var st := side_step()
	if st.is_empty():
		if game.flags.has("earl_told"):
			return {"text": "Chapter complete! Explore, hunt, or go back down the Deep Line. More of Cryptid Forest 2 is coming.", "pos": Vector3.INF}
		if me and not World.is_deep(me.global_position) and game.flags.has("wade_cap"):
			return {"text": "Go and tell Earl that Wade is alive. He's waiting at the station (follow the railroad).", "pos": world.locations.get("station", Vector3.INF)}
		return {"text": "Ride the cage lift in the big tunnel down to the Deep Line.", "pos": top_cage}
	var text := str(st["text"]).replace(" (purple light)", " (yellow light)").replace("Part 2 preview: ", "").replace("Side quest: ", "")
	return {"text": text, "pos": st["pos"]}


## Cryptid Forest 2's goal list (the top-left of the screen).
func goals() -> Array:
	var f: Dictionary = game.flags
	return [
		{"text": "Ride the cage lift down to the Deep Line", "done": f.has("deep_down")},
		{"text": "Take a miner's headlamp and Pip the canary", "done": Profile.count("headlamp") > 0 and Profile.count("canary") > 0},
		{"text": "Find out where Wade went", "done": f.has("wade_cap")},
		{"text": "Tell Earl that Wade is alive", "done": f.has("earl_told")},
	] + game.side_steps().map(func(st: Dictionary) -> Dictionary: return {"text": str(st["text"]), "done": false, "side": true})


# ---------- the lift: a fade to black, the cage rattling, and you're there
func _ride(me: Player, to: Vector3, face: Vector3, down: bool) -> void:
	if _lifting:
		return
	_lifting = true
	Sfx.play("door", -2.0, 0.6)
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.5)
	await tw.finished
	if not is_instance_valid(me):
		_lifting = false
		return
	game.hud.message("The cage rattles %s through the dark..." % ("down" if down else "up"), Color(0.85, 0.8, 0.68), 3.0)
	if down and not game.flags.has("deep_down"):
		game.request_flag("deep_down")
	me.teleport(to + Vector3(0, 0.2, 0), atan2(-face.x, -face.z))
	for k in range(4):
		Sfx.play("thump", -10.0 - k * 2.0, 0.6)
		await get_tree().create_timer(0.35, true).timeout
	Sfx.play("door", -2.0, 0.5)
	if down and not game.flags.has("wade_cap"):
		game.hud.big_title("The Deep Line", "Cryptid Forest 2" if Settings.part2 else "Under the mountain")
	tw = create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.7)
	await tw.finished
	_lifting = false


# ---------- chalk arrows: X draws one on the ground, a little ahead, pointing the way you look
func draw_chalk(me: Player) -> void:
	if Profile.count("chalk") <= 0:
		game.hud.message("No chalk. There's a box of it in the lamp room down the Deep Line.", Color(1, 0.7, 0.4))
		return
	var look := me.look_dir()
	look.y = 0.0
	if look.length() < 0.1:
		return
	look = look.normalized()
	var from := me.global_position + Vector3.UP * 1.0 + look * 1.3
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.5, GameData.L_WORLD)
	var hit := me.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	Profile.take_item("chalk", 1)
	Sfx.play("scratch", -10.0, 1.8)
	_chalk_req.rpc_id(1, (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.02, hit["normal"], atan2(look.x, look.z))


@rpc("any_peer", "call_local", "reliable")
func _chalk_req(at: Vector3, n: Vector3, yaw: float) -> void:
	if multiplayer.is_server():
		_chalk_mark.rpc(at, n, yaw)


@rpc("authority", "call_local", "reliable")
func _chalk_mark(at: Vector3, n: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _arrow_mesh()
	mi.material_override = _chalk_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	var up := n.normalized() if n.length() > 0.1 else Vector3.UP
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	fwd = (fwd - up * fwd.dot(up)).normalized()
	var right := up.cross(fwd).normalized()
	mi.global_transform = Transform3D(Basis(right, up, fwd), at)
	_chalk.append(mi)
	_chalk_data.append([at, n, yaw])
	while _chalk.size() > MAX_CHALK:
		var old: Node3D = _chalk.pop_front()
		_chalk_data.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Host: every chalk arrow so far, to a friend who just joined.
func send_chalk(id: int) -> void:
	for m: Array in _chalk_data:
		_chalk_mark.rpc_id(id, m[0], m[1], m[2])


static var _arrow: ArrayMesh
static var _chalk_m: StandardMaterial3D


## A flat arrow 1 m long lying in the XZ plane, pointing along +Z.
static func _arrow_mesh() -> ArrayMesh:
	if _arrow:
		return _arrow
	var poly := PackedVector2Array([Vector2(-0.08, -0.5), Vector2(0.08, -0.5), Vector2(0.08, 0.1), Vector2(0.24, 0.1),
		Vector2(0.0, 0.5), Vector2(-0.24, 0.1), Vector2(-0.08, 0.1)])
	var idx := Geometry2D.triangulate_polygon(poly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in idx:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(poly[i].x, 0.0, poly[i].y))
	_arrow = st.commit()
	return _arrow


## Chalk that glows a little: you can see your arrows from down the tunnel without a light.
static func _chalk_mat() -> StandardMaterial3D:
	if _chalk_m:
		return _chalk_m
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.93, 0.8)
	m.emission_enabled = true
	m.emission = Color(0.85, 0.82, 0.62)
	m.emission_energy_multiplier = 0.55
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_chalk_m = m
	return m


func chalk_count() -> int:
	return _chalk.size()


# ---------- every frame, for the local player: Pip, the gas, the status line, the dark's noises
func _process(delta: float) -> void:
	if game == null or not game.started:
		return
	var me: Player = game.local_player
	if me == null or not is_instance_valid(me):
		return
	var p := me.global_position
	var deep := World.is_deep(p)
	if deep != _was_deep:
		_was_deep = deep
		_gas_t = 0.0
		if deep:
			game.refresh_night_vision()   # the dark comes down at once
	_animate_light(delta)
	if _rockfall and game.flags.has("rockfall_clear"):
		_open_rockfall()
	_kit_check()
	if phone_rings():
		_ring_t -= delta
		if _ring_t <= 0.0:
			_ring_t = 4.0
			var ph: Vector3 = points["phone"] + Vector3.UP * 1.4
			for k in range(2):
				game._later(0.01 + k * 0.35, func() -> void: Sfx.play_at("chime", ph, -2.0, 2.6, 75.0))
	if _pip_node:
		_pip_node.visible = Profile.count("canary") == 0
	if _cap_node:
		_cap_node.visible = not game.flags.has("wade_cap")
	if not deep:
		_label.visible = false
		return
	var gas := in_gas(p) and me.alive()
	var pip := Profile.count("canary") > 0
	# the gas: grace, then coughing that hurts; it clears slowly once you're out
	if gas:
		_gas_t += delta
		var grace := 18.0 if game.diff_id == "easy" else 12.0
		if _gas_t > grace:
			me._hurt_self((1.0 if game.diff_id == "easy" else 2.0) * delta)
			me.last_hurt = "gas"
			if fmod(_gas_t, 2.2) < delta:
				Sfx.play("breath", -2.0, 1.5)
				game.hud.hurt_flash(0.15)
		if me.weapon_id == "torch":
			me.equip_weapon("knife")
			if not _torch_told:
				_torch_told = true
				game.hud.message("Put that torch out! GAS! Fire down here could blow up the whole tunnel.", Color(1, 0.55, 0.35), 6.0)
		if not _gas_told:
			_gas_told = true
			if not pip:
				game.hud.message("The air smells funny... (a canary would warn you: there's one in the lamp room)", Color(1, 0.7, 0.4), 6.0)
	else:
		_gas_t = maxf(0.0, _gas_t - delta * 3.0)
		_gas_told = false
		_torch_told = false
	# the first time the Beast's eyes look at you out of the dark: tell the kids what to do
	if not _beast_told:
		for cid in game.creatures:
			var bc: Creature = game.creatures[cid]
			if bc.type == "bladenboro" and bc.state != Creature.DEAD and bc.global_position.distance_to(p) < 18.0 \
					and game.line_of_sight(me.eye_pos(), bc.global_position + Vector3.UP * 0.8):
				_beast_told = true
				Sfx.play_at("growl", bc.global_position + Vector3.UP * 0.8, -2.0, 1.1, 40.0)
				game.hud.message("Two eyes shine in the dark... a big black cat! Shine your light right in its eyes (F)!", Color(0.85, 1.0, 0.45), 8.0)
				break
	# the status line under the middle of the screen
	var wisps := _wisps_near(p, 25.0)
	if wisps and on_iron(p):
		_show("ON THE IRON RAILS: the lights can't touch you. Walk along the rails, they go all the way!", Color(0.6, 1.0, 0.85))
	elif gas and pip:
		_show("PIP STOPPED SINGING: bad air! (Pip is okay, but get out.) No fire here.", Color(1.0, 0.45, 0.35))
	elif gas and _gas_t > 4.0:
		_show("You feel dizzy and start to cough. Bad air! Get out of here.", Color(1.0, 0.45, 0.35))
	elif wisps:
		_show("The dancing lights! Stand on the iron rails: they can't cross iron", Color(0.6, 1.0, 0.85))
	elif pip:
		_show("Pip is singing: the air is good", Color(0.95, 0.85, 0.45))
	else:
		_label.visible = false
	# Pip sings (and goes quiet in the gas)
	if pip and not gas:
		_pip_t -= delta
		if _pip_t <= 0.0:
			_pip_t = randf_range(2.5, 5.0)
			Sfx.play("chirp", -14.0, randf_range(2.2, 2.6))
	# the dark: knocking in the rock, creaking timbers, falling pebbles
	_amb_t -= delta
	if _amb_t <= 0.0:
		_amb_t = randf_range(7.0, 16.0)
		var at := random_point(p, 14.0, 40.0, false)
		if at != Vector3.INF:
			var r := randf()
			if r < 0.35:
				for k in range(3):
					get_tree().create_timer(k * 0.55).timeout.connect(func() -> void: Sfx.play_at("knock", at + Vector3.UP, -6.0, 0.7, 60.0))
			elif r < 0.65:
				Sfx.play_at("snap", at + Vector3.UP * 2.0, -8.0, randf_range(0.45, 0.6), 50.0)
			elif r < 0.9:
				Sfx.play_at("rock", at + Vector3.UP * 2.5, -8.0, randf_range(1.3, 1.6), 40.0)
			else:
				Sfx.play_at("breath", at + Vector3.UP, -14.0, 0.5, 40.0)


func _show(text: String, c: Color) -> void:
	_label.text = text
	_label.modulate = c
	_label.visible = true


func _wisps_near(p: Vector3, r: float) -> bool:
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.group == "swarm" and c.state != Creature.DEAD and c.global_position.distance_to(p) < r:
			return true
	return false


# ---------- host: who comes down here
func host_tick(delta: float) -> void:
	if game == null or not game.started:
		return
	_host_t -= delta
	if _host_t > 0.0:
		return
	_host_t = 2.5
	var down: Array = []
	for id in game.players:
		var pl: Player = game.players[id]
		if pl.alive() and World.is_deep(pl.global_position):
			down.append(pl)
	# wisps from the fake train light only stay a while
	for cid in _wisps.keys():
		var c: Creature = game.creatures.get(cid)
		if c == null or c.state == Creature.DEAD:
			_wisps.erase(cid)
		elif game.now > float(_wisps[cid]):
			_wisps.erase(cid)
			c.depart()
	var beasts := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.type == "bladenboro" and c.state != Creature.DEAD:
			beasts += 1
	if _had_beast and beasts == 0:
		_beast_cd = game.now + 180.0   # (killed or gone: three minutes' peace, so it's no money farm)
	_had_beast = beasts > 0
	if down.is_empty():
		_empty_t += 2.5
		if _empty_t > 15.0:
			# nobody down here: anything still about goes (bodies with loot stay, like up top)
			for cid in game.creatures.keys():
				var c: Creature = game.creatures[cid]
				if c.state != Creature.DEAD and World.is_deep(c.global_position):
					game.remove_creature(cid)
		return
	if _empty_t > 0.0:
		_beast_cd = maxf(_beast_cd, game.now + 25.0)   # someone just came down: a moment to look round
	_empty_t = 0.0
	# the Beast of Bladenboro: one at a time (two with three or more down here)
	var limit := 2 if down.size() >= 3 else 1
	if beasts < limit and game.now > _beast_cd and randf() < 0.4 * float(game.diff.get("spawn", 1.0)):
		var who: Player = down[randi() % down.size()]
		var at := random_point(who.global_position, 30.0, 75.0, true)
		if at != Vector3.INF:
			var clear := true
			for pl: Player in down:
				if pl.global_position.distance_to(at) < 26.0:
					clear = false
			if clear:
				game.spawn_creature("bladenboro", at)
	# the dancing lights' trick: a train lamp coming down the line, when someone nears the cavern
	if _light == null and game.now > _light_next:
		for pl: Player in down:
			var l := local(pl.global_position)
			if l.z < -78.0 and l.z > -126.0:
				start_light(pl.global_position)
				break


## Host: the fake train light starts down the north tunnel toward `near`.
func start_light(near: Vector3) -> void:
	_light_next = game.now + 240.0
	var l := local(near)
	var from := Vector3(2.0, 2.1, -121.0)   # (out of the dark of the north tunnel, this side of the iron gate)
	var to := Vector3(2.0, 1.8, clampf(l.z - 13.0, -122.0, -86.0))
	var dur := maxf(2.5, absf(from.z - to.z) / 6.0)
	_light_go.rpc(global_position + from, global_position + to, dur)
	get_tree().create_timer(dur, false).timeout.connect(_burst.bind(global_position + to))


@rpc("authority", "call_local", "reliable")
func _light_go(from: Vector3, to: Vector3, dur: float) -> void:
	if _light:
		_light.queue_free()
	_light = Node3D.new()
	_light.name = "FakeTrainLight"
	get_parent().add_child(_light)
	_light.global_position = from
	_light_from = from
	_light_to = to
	_light_t0 = game.now
	_light_dur = dur
	_chuff_t = 0.0
	var lamp := Mats.ball(_light, 0.28, Vector3.ZERO, Mats.unique_glow(Color(1.0, 0.92, 0.7), 9.0), Vector3(1, 1, 0.4), 12)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var om := OmniLight3D.new()
	om.light_color = Color(1.0, 0.9, 0.7)
	om.light_energy = 3.0
	om.omni_range = 16.0
	om.light_volumetric_fog_energy = 1.5
	_light.add_child(om)
	var sp := SpotLight3D.new()
	sp.light_color = Color(1.0, 0.92, 0.75)
	sp.light_energy = 7.0
	sp.spot_range = 45.0
	sp.spot_angle = 26.0
	sp.light_volumetric_fog_energy = 2.0
	_light.add_child(sp)
	var dir := (to - from).normalized()
	_light.basis = Basis.looking_at(dir, Vector3.UP)
	Sfx.play_at("whistle", from, 6.0, 0.95, 60.0)   # (not up top: only down here)
	var me: Player = game.local_player
	if me and World.is_deep(me.global_position):
		game.hud.message("A light is coming down the tunnel... and a whistle. A TRAIN? Down here?", Color(0.95, 0.85, 0.45), 6.0)


func _animate_light(delta: float) -> void:
	if _light == null:
		return
	var k := clampf((game.now - _light_t0) / maxf(_light_dur, 0.1), 0.0, 1.0)
	_light.global_position = _light_from.lerp(_light_to, k) + Vector3(0, sin(game.now * 9.0) * 0.04, 0)
	_chuff_t -= delta
	if _chuff_t <= 0.0 and k < 1.0:
		_chuff_t = 0.42
		Sfx.play_at("thump", _light.global_position, -4.0, 0.5, 80.0)
	if game.now - _light_t0 > _light_dur + 0.5:
		Mats.spark(get_parent(), _light.global_position, Color(0.6, 1.0, 0.85), 30)
		Sfx.play_at("chime", _light.global_position, 4.0, 1.4, 60.0)
		_light.queue_free()
		_light = null
		var me: Player = game.local_player
		if me and World.is_deep(me.global_position) and me.global_position.distance_to(_light_to) < 70.0:
			game.hud.message("It's not a train! It's the dancing lights, pretending to be a lamp to trick you! Quick, stand on the iron rails: they can't cross iron.", Color(0.6, 1.0, 0.85), 9.0)


## Host: the light bursts into wisps.
func _burst(at: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var n := 4 if game.diff_id == "easy" else 5
	for i in range(n):
		var off := Vector3(randf_range(-0.2, 0.7), 0.0, randf_range(-1.5, 1.5))
		var c: Creature = game.spawn_creature("fairy", Vector3(at.x, World.DEEP_Y, at.z) + off)
		if c:
			_wisps[c.cid] = game.now + 75.0
