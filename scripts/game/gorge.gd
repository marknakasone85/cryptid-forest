extends RefCounted
## Cinder Gap's gorge, as the animals and monsters know it. They used to walk straight at you, and whoever was on
## the other side of it (or on a bridge) had them dropping into it one after another. Now they keep to its rim, go
## round its end or over a bridge, and one that does land down there climbs back up the rocks (Creature._climb_out).

const BACK := 2.7        # how far back from the rim they keep (the rail fence stands at 1.2)
const PATH_V := -206.0   # where the path down to the boat landing starts (the gorge's end is at Terrain.SINK_V)
const PATH_W := 8.0      # half the width of the cutting it runs down in
const LANDING := 16.0    # this near the boat landing counts as on that path
const AHEAD := 4.0

var w
var t: Terrain
var ways: Array = []     # {pts, at (metres along to each point), len, half, ends: [side or null, side or null]}
var south := Vector3.ZERO
var _fixed := false


func setup(world) -> void:
	w = world
	t = w.terrain
	_plan()


func _plan() -> void:
	ways.clear()
	var fa: Vector3 = w.locations["footbridge_a"]
	var fb: Vector3 = w.locations["footbridge_b"]
	var out := fa - fb
	out.y = 0.0
	out = out.normalized() * 3.5
	_way([fa + out, fb - out], 0.95, true, true)
	var top: Vector3 = w.locations["gorge_path_top"]
	_way([top, w.locations["boat_landing"]], 3.0, true, false)
	_way(Array(w.cinder.more.trail) + [w.locations["creek_trail_foot"]], 1.9, true, false)   # the creek trail
	south = top + _dir_v() * -6.0
	_fixed = w.cinder.gap_node != null and w.cinder.gap_node.visible
	var s0: float = w.cinder.trestle_s0 - 5.0
	var s1: float = w.cinder.trestle_s1 + 5.0
	var gap: Vector2 = w.cinder.trestle_gap
	if _fixed:
		_way(_track(s0, s1), 1.9, true, true)
	else:
		_way(_track(s0, gap.x - 1.4), 1.9, true, false)
		_way(_track(s1, gap.y + 1.4), 1.9, true, false)


func _dir_v() -> Vector3:
	return (t.from_uv(0.0, 1.0) - t.from_uv(0.0, 0.0)).normalized()


func _track(a: float, b: float) -> Array:
	var out := []
	var n := maxi(1, ceili(absf(b - a) / 3.0))
	for i in range(n + 1):
		out.append(w.track_at(lerpf(a, b, float(i) / n)) - Vector3(0, Terrain.RAIL_TOP, 0))
	return out


func _way(pts: Array, half: float, open0: bool, open1: bool) -> void:
	var at := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		at.append(at[i - 1] + Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length())
	ways.append({"pts": pts, "at": at, "len": at[-1], "half": half, "open": [open0, open1]})


# ------------------------------------------------------------ where things are
## The middle of the gorge (or of the cutting the path runs down in) at `v`.
func _mid(v: float) -> float:
	if v >= Terrain.SINK_V:
		return t.river_u(v)
	return lerpf(t.river_u(-200.0), t.river_u(-156.0), clampf((v - PATH_V) / 50.0, 0.0, 1.0))


## Half its width there, rim to rim.
func _wide(v: float) -> float:
	if v >= Terrain.SINK_V:
		return Terrain.GORGE_OUT
	var d := Terrain.SINK_V - v
	return maxf(PATH_W, sqrt(maxf(0.0, Terrain.GORGE_OUT * Terrain.GORGE_OUT - d * d)))


## Over (or down in) the gorge, or within `m` metres of its edge.
func inside(x: float, z: float, m: float = 0.0) -> bool:
	var uv := t.to_uv(x, z)
	return uv.y > PATH_V - m and absf(uv.x - _mid(uv.y)) < _wide(uv.y) + m


## Right down in it.
func down_in(p: Vector3) -> bool:
	return p.y < Terrain.CINDER_LIFT - 7.0 and not World.is_deep(p) and inside(p.x, p.z)


## Which side of it: -1 or 1.
func side_of(p: Vector3) -> float:
	var uv := t.to_uv(p.x, p.z)
	return -1.0 if uv.x < _mid(uv.y) else 1.0


## A point on the rim at `v` along the valley, `back` metres from the edge.
func rim(v: float, side: float, back: float = BACK) -> Vector3:
	var p := t.from_uv(_mid(v) + side * (_wide(v) + back), v)
	p.y = t.sample(p.x, p.z)
	return p


## On the footbridge, or within a few steps of either end of it.
func by_footbridge(p: Vector3) -> bool:
	var wy: Dictionary = ways[0]
	return not _on(p).is_empty() and _on(p)[0] == wy or _far(p, wy["pts"][0]) < 10.0 or _far(p, wy["pts"][-1]) < 10.0


## The gorge lies somewhere between these two.
func blocked(a: Vector3, b: Vector3) -> bool:
	var n := clampi(ceili(Vector2(b.x - a.x, b.z - a.z).length() / 2.5), 1, 80)
	for i in range(n + 1):
		var p := a.lerp(b, float(i) / n)
		if inside(p.x, p.z, 0.9):
			return true
	return false


## The bridge or path someone at `p` is on: [way, metres along it], or [].
func _on(p: Vector3) -> Array:
	for wy: Dictionary in ways:
		var pts: Array = wy["pts"]
		for i in range(pts.size() - 1):
			var a: Vector3 = pts[i]
			var ab := Vector2(pts[i + 1].x - a.x, pts[i + 1].z - a.z)
			var ap := Vector2(p.x - a.x, p.z - a.z)
			var k := ap.dot(ab) / maxf(ab.length_squared(), 0.001)
			if k < 0.0 or k > 1.0 or ap.distance_to(ab * k) > float(wy["half"]):
				continue
			if absf(p.y - lerpf(a.y, pts[i + 1].y, k)) < 2.5:
				return [wy, float(wy["at"][i]) + ab.length() * k]
	var land: Vector3 = w.locations["boat_landing"]
	if p.y < Terrain.CINDER_LIFT - 7.0 and p.distance_to(land) < LANDING:
		return [ways[1], ways[1]["len"]]
	if p.y < Terrain.CINDER_LIFT - 7.0 and p.distance_to(w.locations["creek_trail_foot"]) < LANDING:
		return [ways[2], ways[2]["len"]]
	return []


func _along(wy: Dictionary, s: float) -> Vector3:
	var at: PackedFloat32Array = wy["at"]
	var pts: Array = wy["pts"]
	s = clampf(s, 0.0, wy["len"])
	for i in range(at.size() - 1):
		if s <= at[i + 1]:
			return (pts[i] as Vector3).lerp(pts[i + 1], (s - at[i]) / maxf(at[i + 1] - at[i], 0.001))
	return pts[-1]


static func _far(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ------------------------------------------------------------ the way there
## Where something on foot at `a` should head next to get to `b` without going over the edge. Someone down in the
## gorge can't be got at: it goes to the rim above them and waits there.
func route(a: Vector3, b: Vector3) -> Vector3:
	if not _fixed and w.cinder.gap_node != null and w.cinder.gap_node.visible:
		_plan()   # (the trestle is mended: one more way over)
	var oa := _on(a)
	var ob := _on(b)
	if ob.is_empty() and inside(b.x, b.z, 0.9):
		b = rim(t.to_uv(b.x, b.z).y, side_of(a), BACK)
	if not oa.is_empty():
		var wy: Dictionary = oa[0]
		var s: float = oa[1]
		if not ob.is_empty() and ob[0] == wy:
			var to: float = ob[1]
			return b if absf(to - s) < AHEAD else _along(wy, s + signf(to - s) * AHEAD)
		# off it, at the end that's best for where it's going
		var end := 0
		if wy["open"][1]:
			var e0 := _along(wy, 0.0)
			var e1 := _along(wy, wy["len"])
			var c0 := _far(e0, b) + s + (60.0 if blocked(e0, b) else 0.0)
			var c1 := _far(e1, b) + float(wy["len"]) - s + (60.0 if blocked(e1, b) else 0.0)
			end = 1 if c1 < c0 else 0
		var left := s if end == 0 else float(wy["len"]) - s
		if left > 1.2:
			return _along(wy, s + (-AHEAD if end == 0 else AHEAD))
	if not ob.is_empty():
		# onto the bridge or the path they're on
		var wy: Dictionary = ob[0]
		var best := INF
		var gate := Vector3.ZERO
		for e in range(2):
			if not wy["open"][e]:
				continue
			var g := _along(wy, 0.0 if e == 0 else float(wy["len"]))
			var c := _far(a, g) + absf(float(ob[1]) - (0.0 if e == 0 else float(wy["len"]))) + (80.0 if blocked(a, g) else 0.0)
			if c < best:
				best = c
				gate = g
		if _far(a, gate) < 1.3:
			return _along(wy, minf(AHEAD, ob[1])) if gate == _along(wy, 0.0) else _along(wy, maxf(float(wy["len"]) - AHEAD, ob[1]))
		return b if best == INF else _cross(a, gate)
	return _cross(a, b)


## From one spot up top to another: straight there, along the rim, or to the nearest way over.
func _cross(a: Vector3, b: Vector3) -> Vector3:
	if not blocked(a, b):
		return b
	if side_of(a) == side_of(b):
		return _skirt(a, b)
	var best := _far(a, south) + _far(south, b)
	var gate := south
	var over := {}
	for wy: Dictionary in ways:
		if not (wy["open"][0] and wy["open"][1]):
			continue
		for e in range(2):
			var g := _along(wy, 0.0 if e == 0 else float(wy["len"]))
			if side_of(g) != side_of(a):
				continue
			var c := _far(a, g) + float(wy["len"]) + _far(_along(wy, 0.0 if e == 1 else float(wy["len"])), b)
			if c < best:
				best = c
				gate = g
				over = {"w": wy, "e": e}
	if not over.is_empty() and _far(a, gate) < 1.3:
		return _along(over["w"], AHEAD if over["e"] == 0 else float(over["w"]["len"]) - AHEAD)
	return _skirt(a, gate)


## Along the rim toward `b` (the gorge bends, so a straight line can cut across it).
func _skirt(a: Vector3, b: Vector3) -> Vector3:
	if not blocked(a, b):
		return b
	var ua := t.to_uv(a.x, a.z)
	var ub := t.to_uv(b.x, b.z)
	if ua.y < PATH_V - 2.0:   # below its end: round the corner of the cutting first
		return rim(PATH_V, side_of(b), 4.0)
	var back := clampf(absf(ua.x - _mid(ua.y)) - _wide(ua.y), BACK, 12.0)
	if absf(ub.y - ua.y) < 2.0 and side_of(a) == side_of(b):
		return b
	return rim(maxf(ua.y + signf(ub.y - ua.y) * 6.0, PATH_V - 5.0), side_of(a), back)


## Somewhere to run to from `from` that doesn't lead over the edge: along the rim, away.
func away(p: Vector3, from: Vector3, far: float) -> Vector3:
	var v := t.to_uv(p.x, p.z).y
	var dv := v - t.to_uv(from.x, from.z).y
	var s := signf(dv) if absf(dv) > 1.0 else (1.0 if randf() < 0.5 else -1.0)
	var to := rim(v + s * far, side_of(p), 9.0)
	if not t.in_bounds(to.x, to.z, 30.0):
		to = rim(v - s * far, side_of(p), 9.0)
	return to
