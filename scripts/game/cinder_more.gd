extends RefCounted
## Cinder Gap's newer places (DESIGN.md, "Ramshorn Woods"): more houses and cabins on both sides of the gorge, the
## hunting ground in the woods across it (fire watch tower, deer stands, hunting cabin), a second path down into the
## gorge, and the people who come home once the Snallygaster is dead.
##
## cinder.gd calls plan() at the end of its own (before the ground is built), build() at the end of its own, and world.gd
## calls late() once the woods and the woodpiles are in (so everything that was there keeps its number in saved games).
## Every place looks for level ground near where it should be: each valley is different. No random numbers used.

const P := preload("res://scripts/game/props.gd")
const G := preload("res://scripts/game/gap_props.gd")

const TRAIL_V := 78.0      # where the creek trail leaves the east rim...
const TRAIL_LONG := 56.0   # ...and how far along the gorge it comes out on the gravel
const TRAIL_HALF := 1.7
const HUNT_V := Vector2(-4.0, 172.0)   # the hunting ground along the valley...
const HUNT_U := Vector2(34.0, 196.0)   # ...and across it, from the creek
const HOME := 44.0         # the company town is this big (from its middle) once people live there

var c                      # cinder.gd
var w: World
var t: Terrain
var homes: Array = []      # {key, kind, at, face, w, d, h, o, style}: planned, then built
var trail := PackedVector3Array()
var tower := {}            # G.fire_tower's points, in the world
var cabin: Building        # the hunting cabin
var board: Label3D         # the count on its wall
var alive := false         # the people are back
var _taken: Array = []     # [middle, radius] of everything already somewhere
var _tower_at := Vector3.INF
var _stands: Array = []
var _lit: Array = []       # buildings whose lamps come on when the people are back
var _wash: Node3D
var _street: Array = []    # [light, bulb] of the company town's street lamps
var _pit: Node3D
var _said := false


func _uv(u: float, v: float) -> Vector3:
	return t.from_uv(u, v)


static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


# ================================================================ planning
func plan(cinder) -> void:
	c = cinder
	w = c.w
	t = c.t
	for pd: Array in t.pads:
		_taken.append([pd[0], float(pd[1])])
	for k: String in w.locations:
		_taken.append([_xz(w.locations[k]), 3.0])
	for pd: Array in w._pad_list:
		_taken.append([_xz(pd[0]), float(pd[1])])
	_plan_trail()
	_plan_hunt()
	_plan_homes()
	# level ground under each of them, last (as cinder.plan() does for its own buildings)
	for h: Dictionary in homes:
		_level(h)


func _plan_trail() -> void:
	var v1 := TRAIL_V + TRAIL_LONG
	var start := _uv(t.river_u(TRAIL_V - 4.0) + Terrain.GORGE_OUT + 7.0, TRAIL_V - 4.0)
	start.y = t.height(start.x, start.z)
	trail.append(start)
	var n := 14
	for k in range(n + 1):
		var f := float(k) / n
		var v := lerpf(TRAIL_V, v1, f)
		var p := _uv(t.river_u(v) + lerpf(Terrain.GORGE_OUT + 2.6, 7.0, f), v)
		p.y = lerpf(start.y, Terrain.WATER + 0.8, f)
		trail.append(p)
	t.add_path(trail, TRAIL_HALF, 3.6)
	var foot := _uv(t.river_u(v1 + 4.0) + 7.6, v1 + 4.0)
	var far := _uv(t.river_u(v1 + 11.0) + 7.6, v1 + 11.0)
	foot.y = Terrain.WATER + 0.8
	far.y = foot.y
	t.add_path(PackedVector3Array([foot, far]), 3.3, 3.4)
	for p in trail:
		w._pad_list.append([p, 3.4])
		_taken.append([_xz(p), 4.0])
	w._pad_list.append([(foot + far) * 0.5, 8.0])
	w.locations["creek_trail_top"] = start
	w.locations["creek_trail_foot"] = foot
	w.locations["fishing_camp"] = far


func _plan_hunt() -> void:
	# the fire tower: the highest spot on the near slope that's level enough to stand on
	_tower_at = _site(118.0, 76.0, 30.0, 6.5, 0.16)
	_tower_at.y = t.add_pad(_tower_at, 5.2, 6.0, t.height(_tower_at.x, _tower_at.z), 11.0)
	w._pad_list.append([_tower_at, 8.5])
	w.locations["fire_tower"] = _tower_at
	var uv := t.to_uv(_tower_at.x, _tower_at.z)
	var at := _site(uv.x - 26.0, uv.y - 14.0, 16.0, 9.5)
	_home("hunt_cabin", "cabin", at, _tower_at, 8.0, 6.5, 2.9, {"sign": "HUNTING CABIN", "door_x": -1.6, "front_windows": [1.6], "back_windows": [],
		"porch": true, "shadows": true, "wall": Color(0.33, 0.22, 0.14), "roof": Color(0.17, 0.13, 0.11)}, 0)
	for q: Vector2 in [Vector2(82.0, 112.0), Vector2(104.0, 24.0), Vector2(138.0, 138.0)]:
		var s := _site(q.x, q.y, 14.0, 3.6)
		if s == Vector3.INF:
			continue
		s.y = t.add_pad(s, 2.6, 4.0, t.height(s.x, s.z), 6.0)
		w._pad_list.append([s, 4.5])
		_stands.append(s)
		w.locations["deer_stand_%d" % _stands.size()] = s
	var fa: Vector3 = w.locations["footbridge_a"]
	t.add_road(fa, at, 1.9)
	t.add_road(at, _tower_at, 1.5)
	t.add_road(fa, trail[0], 1.6)


func _plan_homes() -> void:
	var dark := {"light_energy": 0.0}
	var yard: Vector3 = w.town_center
	var town: Vector3 = w.locations["company_town"]
	var fa: Vector3 = w.locations["footbridge_a"]
	# the miners' row: two on the road up to the company town, two on the hill behind the station
	var mid := yard.lerp(town, 0.47)
	var over := (town - yard).cross(Vector3.UP).normalized()
	for s: float in [-1.0, 1.0]:
		var q := t.to_uv(mid.x + over.x * s * 13.5, mid.z + over.z * s * 13.5)
		_home("row_%d" % (1 if s < 0.0 else 2), "house", _site(q.x, q.y, 9.0, 8.2), mid, 6.5, 6.0, 2.7, dark.merged({"door_x": 1.3 * s, "front_windows": [-1.4 * s], "porch": true,
			"wall": Color(0.4, 0.37, 0.33) if s < 0.0 else Color(0.34, 0.37, 0.36), "roof": Color(0.17, 0.14, 0.13)}), 1 if s < 0.0 else 4)
	for i in range(2):
		_home("row_%d" % (i + 3), "house", _site(-62.0 - i * 4.0, 14.0 - i * 32.0, 12.0, 8.2), _uv(t.rail_u(10.0 - i * 30.0), 10.0 - i * 30.0), 6.5, 6.0, 2.7, dark.merged({"door_x": -1.3, "front_windows": [1.4],
			"porch": i == 0, "wall": Color(0.44, 0.34, 0.27) if i == 0 else Color(0.38, 0.38, 0.33), "roof": Color(0.16, 0.14, 0.14)}), 2 + i * 3)
	# Opal's tour cabins, along the road to the lodge
	var l := t.to_uv(w.locations["lodge"].x, w.locations["lodge"].z)
	for i in range(3):
		_home("tour_cabin_%d" % (i + 1), "cabin", _site(l.x - 14.0 - i * 5.0, l.y + 31.0 + i * 22.0, 11.0, 7.6), _uv(l.x + 12.0, l.y + 31.0 + i * 22.0), 5.6, 5.2, 2.6, dark.merged({"sign": "CABIN %d" % (i + 1),
			"door_x": -0.9, "front_windows": [1.2], "porch": true, "wall": Color(0.35, 0.25, 0.16).darkened(i * 0.07), "roof": Color(0.2, 0.13, 0.11)}), [1, 3, 4][i])
	# the section man's house, up by the Deep Line's tunnel
	_home("section_house", "house", _site(t.rail_u(222.0) - 20.0, 222.0, 11.0, 7.8), _uv(t.rail_u(222.0), 222.0), 6.5, 5.5, 2.7, dark.merged({"sign": "SECTION 9", "door_x": 1.2, "front_windows": [-1.4],
		"porch": false, "wall": Color(0.42, 0.24, 0.17), "roof": Color(0.15, 0.14, 0.14)}), 5)
	# over the gorge: three creek cabins down the line, a farm, and a trapper's shack at the end of it
	var last := fa
	for i in range(3):
		var at := _home("creek_cabin_%d" % (i + 1), "cabin", _site(56.0 + i * 9.0, -16.0 - i * 27.0, 11.0, 7.8), last, 6.2, 5.6, 2.7, dark.merged({"door_x": 1.1 if i == 1 else -1.1,
			"front_windows": [-1.3 if i == 1 else 1.3], "porch": i != 1, "wall": Color(0.31, 0.21, 0.14).lightened(i * 0.05), "roof": Color(0.16, 0.14, 0.12)}), i)
		if at != Vector3.INF:
			t.add_road(last, at, 1.5)
			last = at
	var farm := _home("gap_farm", "house", _site(78.0, -122.0, 15.0, 9.6), last, 8.5, 7.0, 3.0, dark.merged({"door_x": 0.0, "front_windows": [-2.6, 2.6], "back_windows": [-1.8, 1.8], "porch": true,
		"wall": Color(0.56, 0.53, 0.46), "roof": Color(0.28, 0.12, 0.1)}), 3)
	if farm != Vector3.INF:
		t.add_road(last, farm, 1.7)
		last = farm
		var fuv := t.to_uv(farm.x, farm.z)
		var bn := _site(fuv.x + 6.0, fuv.y - 30.0, 10.0, 7.2)
		if bn != Vector3.INF:
			bn.y = t.add_pad(bn, 6.8, 6.0, t.height(bn.x, bn.z), 9.0)
			w._pad_list.append([bn, 7.5])
			w.locations["gap_barn"] = bn
	var tr := _home("trapper", "shack", _site(108.0, -66.0, 15.0, 7.4), last, 5.6, 5.0, 2.5, dark.merged({"door_x": 0.0, "front_windows": [1.7], "back_windows": [], "porch": true,
		"wall": Color(0.26, 0.2, 0.15), "roof": Color(0.13, 0.12, 0.11)}), 2)
	if tr != Vector3.INF and w.locations.has("creek_cabin_2"):
		t.add_road(w.locations["creek_cabin_2"], tr, 1.4)


## A house or cabin at `at`, its door toward `to`. Returns where it is (INF: this valley has no room for it).
func _home(key: String, kind: String, at: Vector3, to: Vector3, width: float, depth: float, tall: float, o: Dictionary, style: int) -> Vector3:
	if at == Vector3.INF:
		push_warning("Cinder Gap: no level ground for %s" % key)
		return at
	var face := Vector3(to.x - at.x, 0.0, to.z - at.z).normalized()
	homes.append({"key": key, "kind": kind, "at": at, "face": face, "w": width, "d": depth, "h": tall, "o": o, "style": style})
	w.locations[key] = at
	return at


## Level ground under it and out past its door, as high as the ground there is by now (see cinder.plan()).
func _level(h: Dictionary) -> void:
	var at: Vector3 = h["at"]
	var mid: Vector3 = at + (h["face"] as Vector3) * 0.9
	var r := Vector2(float(h["w"]) * 0.5 + 0.7, float(h["d"]) * 0.5 + 1.8).length() + 0.3
	at.y = t.add_pad(mid, r + 2.0, 6.0, t.height(at.x, at.z), 10.0)
	h["at"] = at
	w.locations[h["key"]] = at
	w._pad_list.append([mid, r + 1.0])


## The best spot for something `r` metres round within `span` metres of (u, v): the levellest ground, not far from
## there, clear of everything else. `high`: how much height counts for it. INF if there's none.
func _site(u: float, v: float, span: float, r: float, high: float = 0.0) -> Vector3:
	var best := Vector3.INF
	for grow: float in [1.0, 1.7, 2.6]:
		var bc := INF
		for i in range(-4, 5):
			for j in range(-4, 5):
				var p := _uv(u + i * span * grow * 0.25, v + j * span * grow * 0.25)
				if not _free(p, r):
					continue
				var s := _spread(p, r)
				var cost := s + Vector2(i, j).length() * span * grow * 0.25 * 0.06 - high * t.raw_height(p.x, p.z) + maxf(0.0, s - r * 0.55) * 4.0
				if cost < bc:
					bc = cost
					best = p
		if best != Vector3.INF and _spread(best, r) < r * 0.62:   # (about 17 degrees)
			break
	if best != Vector3.INF:
		_taken.append([_xz(best), r])
	return best


## How much the ground falls across a circle there.
func _spread(p: Vector3, r: float) -> float:
	var lo := t.raw_height(p.x, p.z)
	var hi := lo
	for k in range(8):
		var a := TAU * k / 8.0
		var h := t.raw_height(p.x + cos(a) * r, p.z + sin(a) * r)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return hi - lo


func _free(p: Vector3, r: float) -> bool:
	if not t.in_bounds(p.x, p.z, 46.0 + r) or t.river_dist(p.x, p.z) < Terrain.GORGE_OUT + r + 4.0:
		return false
	var q := _xz(p)
	for o: Array in _taken:
		if q.distance_to(o[0]) < r + float(o[1]) + 8.5:
			return false
	for rd: Array in t.roads:
		if q.distance_to(Geometry2D.get_closest_point_to_segment(q, rd[0], rd[1])) < r * 0.8 + float(rd[2]):
			return false
	var v := t.to_uv(p.x, p.z).y
	for k in range(-9, 10):
		if q.distance_to(_xz(t.rail_point(v + k * 4.0))) < r + 6.0:
			return false
	return true


# ================================================================ building
func build() -> void:
	for h: Dictionary in homes:
		var o: Dictionary = (h["o"] as Dictionary).duplicate()
		var b: Building = w._add_building(h["kind"], h["at"], h["face"], h["w"], h["d"], h["h"], o)
		G.yard_things(b, h["style"])
		w.locations[h["key"]] = b.to_global(Vector3(float(o.get("door_x", 0.0)), 0.0, b.d * 0.5 + 2.6))
		if h["key"] == "hunt_cabin":
			cabin = b
		elif float(o.get("light_energy", 1.4)) <= 0.0:
			_lit.append(b)
	_build_tower()
	for s: Vector3 in _stands:
		var n: Node3D = w._prop_node(s, _uv(t.river_u(t.to_uv(s.x, s.z).y), t.to_uv(s.x, s.z).y) - s)
		_ladder(n, G.deer_stand(n))
	_build_trail()
	_build_cabin()
	if w.locations.has("gap_barn"):
		var barn := Node3D.new()
		w.add_child(barn)
		var bp: Vector3 = w.locations["gap_barn"]
		barn.global_position = Vector3(bp.x, t.sample(bp.x, bp.z), bp.z)
		barn.rotation.y = w._face_yaw((w.locations["gap_farm"] as Vector3) - bp)
		w._barn(barn)
		P.add_solid(barn, Vector3(7.0, 4.5, 9.0), Vector3(0, 2.25, 0))
		w.locations["gap_barn"] = barn.to_global(Vector3(0, 0, 6.5))
	_build_town()
	_people()


func _ladder(n: Node3D, info: Dictionary) -> void:
	var lb := n.to_global(info["ladder_bottom"])
	lb.y = t.sample(lb.x, lb.z)
	w.ladders.append({"bottom": lb, "top": n.to_global(info["ladder_top"]), "deck": n.to_global(info["deck"]), "out": (n.global_basis * (info["ladder_out"] as Vector3)).normalized()})


func _build_tower() -> void:
	# the ladder on the side the cabin's path comes from
	var n: Node3D = w._prop_node(Vector3(_tower_at.x, t.sample(_tower_at.x, _tower_at.z), _tower_at.z), cabin.global_position - _tower_at)
	n.name = "FireTower"
	tower = G.fire_tower(n)
	_ladder(n, tower)
	for k: String in ["deck", "cab", "lamp_at", "crate", "top", "perch", "switch", "lever", "button", "bed", "horn"]:
		tower[k] = n.to_global(tower[k])
	tower["node"] = n
	w.locations["fire_tower_deck"] = tower["deck"]
	w.locations["fire_tower"] = n.to_global(Vector3(0, 0, -5.4))


## A rope on posts along the creek's side of the trail, a lantern at each end of it, and the camp on the gravel.
func _build_trail() -> void:
	var root := Node3D.new()
	root.name = "CreekTrail"
	w.add_child(root)
	var wood := Mats.wood(Color(0.33, 0.25, 0.17))
	var rope := Mats.solid(Color(0.55, 0.45, 0.3))
	var b := P.Batch.new()
	var rails := P._body(root)
	rails.collision_layer = GameData.L_RAIL
	var last := Vector3.INF
	for i in range(1, trail.size() - 1):
		var uv := t.to_uv(trail[i].x, trail[i].z)
		var q := _uv(uv.x - TRAIL_HALF - 0.1, uv.y)
		q.y = t.sample(q.x, q.z)
		b.cyl(wood, 0.055, 0.065, 1.5, q + Vector3(0, 0.35, 0), Vector3.ZERO, 7)
		if last != Vector3.INF:
			for h: float in [0.5, 1.0]:
				var sag := (last + q) * 0.5 + Vector3(0, h - 0.07, 0)
				P._bseg(b, rope, last + Vector3(0, h, 0), sag, 0.045)
				P._bseg(b, rope, sag, q + Vector3(0, h, 0), 0.045)
			P._shape_xf(rails, Vector3(0.2, 1.5, last.distance_to(q) + 0.1), P._seg_xf(last + Vector3(0, 0.7, 0), q + Vector3(0, 0.7, 0)))
		last = q
	# log steps across the trail, so it looks cut by hand
	for i in range(1, trail.size() - 2):
		for f: float in [0.0, 0.5]:
			var p := trail[i].lerp(trail[i + 1], f)
			var d := trail[i + 1] - trail[i]
			p.y = t.sample(p.x, p.z)
			b.cyl(wood, 0.075, 0.08, TRAIL_HALF * 1.7, p, Vector3(0, atan2(d.x, d.z), PI * 0.5), 7)
	b.bake(root, "Rope").visibility_range_end = 150.0
	var sign := Node3D.new()
	w.add_child(sign)
	var fa: Vector3 = w.locations["footbridge_a"]
	var sp := trail[0] + (trail[0] - trail[2]).cross(Vector3.UP).normalized() * 2.6
	if Vector2(sp.x - w.locations["creek_trail_foot"].x, sp.z - w.locations["creek_trail_foot"].z).length() < 1.0 or t.river_dist(sp.x, sp.z) < Terrain.GORGE_OUT + 5.0:
		sp = trail[0] - (trail[0] - trail[2]).cross(Vector3.UP).normalized() * 2.6
	sign.global_position = Vector3(sp.x, t.sample(sp.x, sp.z), sp.z)
	sign.rotation.y = w._face_yaw(fa - sp)
	G.notice(sign, ["CREEK TRAIL", "Down to Sinking Creek", "Hold the rope. Mind what walks down there."], 3.0)
	P._lantern(sign, Vector3(1.55, 1.25, 0.1), 0.9, 6.0)
	var camp := Node3D.new()
	w.add_child(camp)
	var at: Vector3 = w.locations["fishing_camp"]
	camp.global_position = Vector3(at.x, t.sample(at.x, at.z), at.z)
	var out := _uv(-1.0, 0.0) - _uv(0.0, 0.0)
	camp.rotation.y = atan2(-out.x, -out.z)   # (its open side to the water)
	var info := G.fishing_camp(camp)
	var f := Mats.fire(camp, 0.5, true)
	f.position = info["fire"]
	Sfx.attach_loop("fire", camp, -10.0, 16.0)
	w.locations["fishing_camp_crate"] = camp.to_global(info["crate"])


func _build_cabin() -> void:
	# antlers over the door, pelts on a rack, and the board on the wall inside that counts what you bring down
	var bone := Mats.solid(Color(0.8, 0.75, 0.63), 0.8)
	var dx := float(cabin.opts["door_x"])
	var hd := cabin.d * 0.5
	for e: float in [-1.0, 1.0]:
		for q: Array in [[0.16, 0.16, 0.4, 0.75], [0.3, 0.38, 0.34, 0.15], [0.22, 0.34, 0.22, -0.35], [0.34, 0.52, 0.2, -0.25]]:
			Mats.cyl(cabin, 0.01, 0.019, q[2], Vector3(dx + e * float(q[0]), Building.DOOR_H + 0.2 + float(q[1]) * 0.6, hd + 0.16), bone, Vector3(0.1, 0, -e * float(q[3])), 6)
	var rack := Node3D.new()
	cabin.add_child(rack)
	rack.position = Vector3(cabin.w * 0.5 - 0.9, 0, hd + 3.1)
	for s: float in [-1.0, 1.0]:
		Mats.cyl(rack, 0.045, 0.055, 2.1, Vector3(s * 1.1, 0.95, 0), Mats.wood(Color(0.3, 0.22, 0.14)))
	Mats.cyl(rack, 0.03, 0.03, 2.5, Vector3(0, 1.85, 0), Mats.wood(Color(0.3, 0.22, 0.14)), Vector3(0, 0, PI * 0.5))
	for k in range(3):
		var hide := MeshInstance3D.new()
		hide.mesh = G.pelt()
		hide.material_override = Mats.solid([Color(0.42, 0.3, 0.19), Color(0.16, 0.13, 0.11), Color(0.5, 0.42, 0.3)][k], 1.0)
		hide.position = Vector3(-0.72 + k * 0.72, 1.82, 0.03)
		hide.rotation = Vector3(0, 0, 0.05 * (k - 1))
		hide.scale = Vector3.ONE * (1.0 - k * 0.09)
		rack.add_child(hide)
	var wall := Node3D.new()
	cabin.add_child(wall)
	wall.position = Vector3(0.95, 1.62, -hd + 0.15)
	for i in range(7):
		Mats.box(wall, Vector3(2.3 - (i % 2) * 0.04, 0.195, 0.04), Vector3(0, -0.6 + i * 0.2, 0), Mats.wood(Color(0.2, 0.14, 0.09)))
	var head := P._label(wall, "WHAT WE BROUGHT DOWN", Vector3(0, 0.56, 0.03), 0.11, Color(0.75, 0.62, 0.38))
	head.shaded = false
	board = P._label(wall, "", Vector3(0, -0.1, 0.03), 0.085, Color(0.88, 0.85, 0.78))
	board.line_spacing = 6.0
	board.shaded = false
	board.modulate = Color(0.62, 0.58, 0.5)
	w.locations["hunt_board"] = wall.global_position
	# the fire ring out front: cold till somebody lives here again
	_pit = Node3D.new()
	w.add_child(_pit)
	var pp := cabin.to_global(Vector3(-cabin.w * 0.5 + 0.9, 0, hd + 4.0))
	_pit.global_position = Vector3(pp.x, t.sample(pp.x, pp.z), pp.z)
	for k in range(9):
		var a := TAU * k / 9.0
		Mats.ball(_pit, 0.17, Vector3(cos(a) * 0.6, 0.05, sin(a) * 0.6), Mats.solid(Color(0.32, 0.31, 0.29)), Vector3(1.1, 0.7, 1.0), 7)
	w.locations["hunt_fire"] = _pit.global_position
	# the board by the way in, over the footbridge
	var fa: Vector3 = w.locations["footbridge_a"]
	var to := (cabin.global_position - fa)
	to.y = 0.0
	to = to.normalized()
	var s := fa + to * 9.0 + to.cross(Vector3.UP) * 3.2
	var sign := Node3D.new()
	w.add_child(sign)
	sign.global_position = Vector3(s.x, t.sample(s.x, s.z), s.z)
	sign.rotation.y = w._face_yaw(fa - s)
	G.notice(sign, ["RAMSHORN WOODS", "Hunting ground", "Deer by day. Up the tower by dark."], 3.5)
	w.locations["ramshorn_sign"] = sign.global_position


func _sign(text: String) -> Building:
	for b: Building in w.buildings:
		if str(b.opts.get("sign", "")) == text:
			return b
	return null


## The company town's street lamps and washing lines (dark and bare until the people are back).
func _build_town() -> void:
	var m: Vector3 = w.locations["company_town"]
	var along := (_uv(0.0, 1.0) - _uv(0.0, 0.0)).normalized()
	var across := (_uv(1.0, 0.0) - _uv(0.0, 0.0)).normalized()
	for b: Building in w.buildings:
		if b != cabin and _xz(b.global_position).distance_to(_xz(m)) < HOME:
			_lit.append(b)
	var iron := Mats.solid(Color(0.13, 0.13, 0.13), 0.6, 0.7)
	for i in range(4):
		var lamp := Node3D.new()
		w.add_child(lamp)
		var p := m + along * (-21.0 + i * 13.0) + across * (5.2 if i % 2 == 0 else -5.2)
		lamp.global_position = Vector3(p.x, t.sample(p.x, p.z), p.z)
		lamp.rotation.y = atan2(-across.z, across.x) + (PI if i % 2 == 0 else 0.0)
		Mats.cyl(lamp, 0.06, 0.09, 4.3, Vector3(0, 2.1, 0), iron)
		Mats.box(lamp, Vector3(0.8, 0.06, 0.07), Vector3(0.36, 4.2, 0), iron)
		var bulb := Mats.ball(lamp, 0.16, Vector3(0.72, 4.04, 0), Mats.solid(Color(0.24, 0.22, 0.19), 0.4))
		var l := P._omni(lamp, Vector3(0.72, 3.9, 0), Color(1.0, 0.76, 0.47), 3.4, 17.0, 1.2)
		l.visible = false
		P._shape(P._body(lamp), Vector3(0.2, 4.2, 0.2), Vector3(0, 2.1, 0))
		_street.append([l, bulb])
	_wash = Node3D.new()
	w.add_child(_wash)
	for i in range(2):
		var line := Node3D.new()
		_wash.add_child(line)
		var p := m + along * (-12.0 + i * 24.0) + across * (-12.5 if i == 0 else 12.5)
		line.global_position = Vector3(p.x, t.sample(p.x, p.z), p.z)
		line.rotation.y = atan2(across.x, across.z) - PI * 0.5 + 0.06
		G.clothesline(line, 3.9)
	_wash.visible = false


## Where everyone stands once the people are home (story.gd, NPC_PLACES).
func _people() -> void:
	var store := _sign("CINDER GAP COAL CO. STORE")
	w._npc_place("gap_ida", store.npc_world(), store.door_world())
	_stand("gap_sheriff", store, Vector3(-3.4, 0, store.d * 0.5 + 3.4))
	var school := _sign("CINDER GAP SCHOOL")
	_stand("gap_cora", school, Vector3(-1.9, 0.02, school.d * 0.5 + 1.1))
	_stand("gap_junie", school, Vector3(2.5, 0, school.d * 0.5 + 3.6))
	_stand("gap_danny", school, Vector3(3.9, 0, school.d * 0.5 + 3.0))
	_stand("gap_jo", school, Vector3(-4.2, 0, school.d * 0.5 + 3.2))
	var church := _sign("CHURCH")
	_stand("gap_boone", church, Vector3(1.9, 0, church.d * 0.5 + 1.6))
	var first: Building = null
	for b: Building in w.buildings:
		if first == null and b.kind == "house" and _xz(b.global_position).distance_to(_xz(w.locations["company_town"])) < 26.0:
			first = b
	_stand("gap_amos", first, Vector3(0.0, 0.02, first.d * 0.5 + 1.1))
	_stand("gap_clay", cabin, Vector3(0.9, 0.02, cabin.d * 0.5 + 1.1))
	var pit := _pit.global_position
	for q: Array in [["gap_earl", -0.7], ["gap_wade", 0.5]]:
		var away := (pit - cabin.global_position)
		away.y = 0.0
		var p := pit + away.normalized().rotated(Vector3.UP, q[1]) * 1.7
		w._npc_place(q[0], Vector3(p.x, t.sample(p.x, p.z) + 0.02, p.z), pit)
	var farm := _home_named("gap_farm")
	if farm == null:   # (no farm in this valley: they stay by the train)
		for id: String in ["ruth", "dell"]:
			w.npc_places["gap_" + id] = w.npc_places["st_" + id]
	else:
		_stand("gap_ruth", farm, Vector3(-1.6, 0.02, farm.d * 0.5 + 1.1))
		_stand("gap_dell", farm, Vector3(3.2, 0, farm.d * 0.5 + 3.0))


func _home_named(key: String) -> Building:
	for b: Building in _lit:
		for h: Dictionary in homes:
			if h["key"] == key and _xz(b.global_position).distance_to(_xz(h["at"])) < 1.0:
				return b
	return null


func _stand(key: String, b: Building, local: Vector3) -> void:
	var p := b.to_global(local)
	if local.y < 0.01:   # (out in the yard)
		p.y = t.sample(p.x, p.z) + 0.02
	w._npc_place(key, p, p + b.global_basis * Vector3(0, 0, 4.0))


## After the woods and the woodpiles: crates to search up the tower and by the creek.
func late() -> void:
	w._add_spot("crate", tower["crate"])
	w.spots[-1]["high"] = true
	w._add_spot("crate", w.locations["fishing_camp_crate"])
	var fd := cabin.to_global(Vector3(-cabin.w * 0.5 - 2.0, 0, 1.2))
	w._add_spot("wood", Vector3(fd.x, t.sample(fd.x, fd.z), fd.z))


# ================================================================ where things are
## In Ramshorn Woods (with `m` metres round them).
func in_hunt(p: Vector3, m: float = 0.0) -> bool:
	if World.is_deep(p):
		return false
	var uv := t.to_uv(p.x, p.z)
	var u := uv.x - t.river_u(uv.y)
	return u > HUNT_U.x - m and u < HUNT_U.y + m and uv.y > HUNT_V.x - m and uv.y < HUNT_V.y + m


## Inside the fire tower's cab: nothing gets at you there, not even from the air.
func in_cab(p: Vector3) -> bool:
	if tower.is_empty() or p.y < (tower["cab"] as Vector3).y - 0.4 or p.y > (tower["cab"] as Vector3).y + 2.4:
		return false
	var q: Vector3 = (tower["node"] as Node3D).to_local(p)
	return absf(q.x) < G.CAB + 0.1 and absf(q.z) < G.CAB + 0.1


## On the creek trail or the gravel at its foot (so E doesn't offer to climb the rocks there).
func on_trail(p: Vector3) -> bool:
	var bank := Geometry2D.get_closest_point_to_segment(_xz(p), _xz(w.locations["creek_trail_foot"]), _xz(w.locations["fishing_camp"]))
	return trail_gap(p) < TRAIL_HALF + 1.0 or _xz(p).distance_to(bank) < 4.6


## How far from the middle of the trail, looking down on it.
func trail_gap(p: Vector3) -> float:
	var best := INF
	for i in range(trail.size() - 1):
		best = minf(best, _xz(p).distance_to(Geometry2D.get_closest_point_to_segment(_xz(p), _xz(trail[i]), _xz(trail[i + 1]))))
	return best


# ================================================================ the story moves on
## Everyone: after every change in the story, a load or a late join.
func story_world(game) -> void:
	_tower_switches(game)
	var lines := PackedStringArray()
	for kind: String in GameData.CREATURES:
		var n := int(game.flags.get("bag_" + kind, 0))
		if n > 0:
			lines.append("%s   %d" % [GameData.CREATURES[kind]["name"], n])
	board.text = "Nothing yet. Good hunting!" if lines.is_empty() else "\n".join(lines.slice(0, 9))
	if home(game) and not alive:
		_come_home(game)


# ---------------------------------------------------------------- the fire tower's light, searchlight, siren and bed
var _siren: AudioStreamPlayer3D
var _siren_tw: Tween
var _was := {}              # what was on a moment ago
var _aim := Vector3.ZERO    # where the searchlight points


## On or off, as the story's flags say: "tower_lamp", "tower_search" (who switched it on), "tower_siren".
func _tower_switches(game) -> void:
	for k: String in ["lamp", "search", "siren"]:
		var on: bool = game.flags.has("tower_" + k)
		if on == bool(_was.get(k, false)):
			continue
		var knob: Node3D = tower["knobs"][k]
		if k == "siren":
			knob.position.z = 0.055 if on else 0.07
		else:
			knob.rotation.x = -0.6 if on else 0.6
		if _was.has(k) or game.started:
			Sfx.play_at("click", knob.global_position, 2.0, 0.8, 20.0)
		_was[k] = on
		match k:
			"lamp":
				(tower["lamp"] as Node3D).visible = on
				(tower["globe"] as Node3D).visible = on
			"search":
				(tower["shine"] as Node3D).visible = on
				if on:
					(tower["beam"] as Node3D).add_to_group("searchlight")      # (it dazzles whatever hates searchlights)
				else:
					(tower["beam"] as Node3D).remove_from_group("searchlight")
			"siren":
				_wail(on)


## A hand-cranked siren: it winds up from a groan, and dies away as slowly.
func _wail(on: bool) -> void:
	var node: Node3D = tower["node"]
	if _siren_tw:
		_siren_tw.kill()
	_siren_tw = node.create_tween()
	if on:
		if not is_instance_valid(_siren):
			_siren = Sfx.attach_loop("siren", node, -14.0, 420.0)
			_siren.unit_size = 26.0
			_siren.global_position = tower["horn"]
			_siren.pitch_scale = 0.3
		_siren_tw.tween_property(_siren, "pitch_scale", 1.0, 2.6).set_trans(Tween.TRANS_SINE)
		_siren_tw.parallel().tween_property(_siren, "volume_db", 3.0, 1.6)
	elif is_instance_valid(_siren):
		_siren_tw.tween_property(_siren, "pitch_scale", 0.28, 3.4).set_trans(Tween.TRANS_SINE)
		_siren_tw.parallel().tween_property(_siren, "volume_db", -24.0, 3.4)
		_siren_tw.tween_callback(_siren.queue_free)


## Up on the fire tower (its deck or the cab).
func on_tower(p: Vector3) -> bool:
	if tower.is_empty() or absf(p.y - (tower["cab"] as Vector3).y - 0.8) > 1.8:
		return false
	return _xz(p).distance_to(_xz(tower["cab"])) < G.WALK * 1.45


## Every computer, every frame: the searchlight turns to where its man looks. That's who switched it on, or else
## whoever is up there. With nobody up there it stays as it was.
func aim_light(game, delta: float) -> void:
	if not bool(_was.get("search", false)):
		return
	var who: Player = null
	for id in game.players:
		var p: Player = game.players[id]
		if p.alive() and on_tower(p.global_position) and (who == null or int(id) == int(game.flags.get("tower_search", 0))):
			who = p
	var beam: Node3D = tower["beam"]
	if _aim == Vector3.ZERO:
		_aim = -beam.global_basis.z - Vector3.UP * 0.18
	if who:
		# at what they look at, not just the same way: the lamp is on the roof, above them
		var eye := who.eye_pos()
		var look := who.look_dir()
		var far := 60.0
		var hit := eye + look * far
		for i in range(1, 27):
			var q := eye + look * (i * 5.0)
			if q.y < t.sample(q.x, q.z) + 0.4:
				hit = q
				break
			hit = q
		_aim = _aim.normalized().slerp((hit - beam.global_position).normalized(), 1.0 - exp(-9.0 * delta))
	var d := _aim.normalized()
	if absf(d.y) < 0.995:
		beam.look_at(beam.global_position + d, Vector3.UP)
	((tower["shine"] as Node3D).get_child(2) as MeshInstance3D).material_override.set_shader_parameter("k",
		lerpf(1.0, 0.12, game.daylight) * (0.12 if game.local_player and on_tower(game.local_player.global_position) else 1.0))   # (from up there it would only be in the way)


## Is the tower's searchlight on `p`? (Mothman can't stand it. The animals and the others only show up better in it.)
func beam_on(game, p: Vector3) -> bool:
	if not game.flags.has("tower_search") or tower.is_empty():
		return false
	var beam: Node3D = tower["beam"]
	var to := p - beam.global_position
	var d := to.length()
	return d < 95.0 and d > 0.2 and (-beam.global_basis.z).dot(to / d) > 0.975 and game.line_of_sight(beam.global_position, p)


## What E does in the cab: whichever of the switches, the siren and the bed you're looking at.
func tower_at(game, me: Player) -> Dictionary:
	if not in_cab(me.global_position):
		return {}
	var eye := me.eye_pos()
	var look := me.look_dir()
	var best := 0.8
	var out := {}
	for q: Array in [["lamp", "switch", "the tower light"], ["search", "lever", "the searchlight"], ["siren", "button", "the siren"]]:
		var k := look.dot(((tower[q[1]] as Vector3) - eye).normalized())
		if k > best and eye.distance_to(tower[q[1]]) < 3.2:
			best = k
			out = {"key": "tower_" + str(q[0]), "kind": "saga", "what": "tower_" + str(q[0]),
				"text": "E  Switch %s %s" % [q[2], "off" if game.flags.has("tower_" + str(q[0])) else "on"]}
	var bed: Vector3 = tower["bed"]
	var kb := look.dot((bed - eye).normalized())
	if _xz(me.global_position).distance_to(_xz(bed)) < 1.9 and kb > (best if not out.is_empty() else 0.35):
		for s: Dictionary in w.spots:      # (the crate in the other corner, if that's what you're looking at)
			if s["available"] and (s["pos"] as Vector3).distance_to(tower["crate"]) < 1.0 and look.dot(((s["pos"] as Vector3) + Vector3.UP * 0.2 - eye).normalized()) > kb:
				return {}
		var opts: Array[String] = []
		if game.can_wait_dark():
			opts.append("wait until dark")
		if game.can_sleep():
			opts.append("sleep until morning")
		out = {"key": "tower_bed", "kind": "rest", "where": "tower", "text": "E  Rest" + (": " + ", or ".join(opts) if not opts.is_empty() else "")}
	return out


## Are the people back? (Story.NPC_PLACES asks the same.)
static func home(game) -> bool:
	return game.flags.has("snally_dead") or game.chapter >= Story.P2 + 12


func _come_home(game) -> void:
	light_up()
	if game.started and not game.ride_on and not _said and not bool(game._chapter().get("ending", false)):
		game._later(6.0, func() -> void:
			game.hud.message("Word travels fast. There are lights on in the old company town: the people of Cinder Gap are coming home!", Color(1.0, 0.88, 0.6), 10.0))
	_said = true


func light_up() -> void:
	alive = true
	w.homes.append([w.locations["company_town"], HOME])
	var smoke := 0
	for b: Building in _lit:
		b.set_lit(1.25)
		if b.has_meta("chimney") or b.kind == "house":
			smoke += 1
			if smoke % 2 == 0 and smoke <= 16:
				var at: Vector3 = b.get_meta("chimney", Vector3(b.w * 0.5 - 0.6, b.h + 1.95, -b.d * 0.5 + 0.6))
				var s := P._smoke(b, at, 0.42, true)
				s.amount = 20
				s.visibility_range_end = 150.0
	for q: Array in _street:
		(q[0] as OmniLight3D).visible = true
		(q[1] as MeshInstance3D).material_override = Mats.glow(Color(1.0, 0.8, 0.5), 4.0)
	_wash.visible = true
	var f := Mats.fire(_pit, 0.8, true)
	f.position = Vector3(0, 0.05, 0)
	Sfx.attach_loop("fire", _pit, -8.0, 18.0)
