class_name World
extends Node3D
## Builds the whole Hollow Creek valley from the campaign seed: terrain, river, forest, the town,
## cabins, Silas's shack, the hikers' camp, signal fires, lighting, fog and sky.

const TOWN_RADIUS := 46.0
const CHUNK := 90.0
## The Deep Line (scripts/game/deep.gd, the Part Two preview) has its floor here, below the lowest ground in the
## valley. Anything lower than DEEP_TOP is down there.
const DEEP_Y := -48.0
const DEEP_TOP := -20.0
const DEEP := preload("res://scripts/game/deep.gd")   # preloaded: exported builds can miss class names
const PROPS := preload("res://scripts/game/props.gd")
const WOODS := preload("res://scripts/game/woods.gd")   # the trees', bushes' and rocks' meshes and materials

var terrain: Terrain
var rng := RandomNumberGenerator.new()
var buildings: Array = []
var beacons: Array = []          # {pos, node, fire, lit}
var locations := {}              # name -> Vector3
var ladders: Array = []          # {bottom, top, deck, out}: ladders players can climb (the water tower's)
var below := 0.0                 # how far down in Cinder Gap's gorge you are (0 at the rim, 1 near the creek)
var town_center := Vector3.ZERO
var homes: Array = []            # [middle, radius] of other places that are safe like town (people live there again)
var bush_grid := {}              # Vector2i -> Array[[Vector2, radius]]  (radius 0 once burnt)
var bush_cells: Array = []       # fuel for brush fires: {pos, r, chunk, idx, entry}
var bush_mmis := {}              # chunk key -> [MultiMeshInstance3D near, far] of thickets (to char them)
var spots: Array = []            # interactable world spots {id, kind, pos, node, available}
var npcs := {}                   # npc id -> Npc
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var town_fire: Node3D
var town_spawn := Vector3.ZERO
var _cabin_spots: Array = []
var npc_places := {}             # place name -> [Vector3, yaw] where a story NPC can stand
var story_props := {}            # location name -> Node3D shown only while a goal needs it
# the old Big Laurel railway and Old Number 9
var frogs: Array[AudioStreamPlayer3D] = []
var track_pts := PackedVector3Array()   # rail-top centre line every ~2 m, then a straight run into the tunnel
var track_s := PackedFloat32Array()     # distance along the track at each point
var tunnel_s := 0.0                     # the tunnel mouth
var park_s := 0.0                       # where the engine's nose sits while parked at the station
var train: Node3D
var train_cars: Array = []              # {node, length, offset (front of train -> front of car), info}
var train_s := 0.0                      # the engine's nose, along the track
var flat_car: Node3D                    # the open car everyone rides on
var flat_info := {}
var train_seats: Array = []             # Node3D spots in the coach for townsfolk riding out
var ufo: Node3D
var ufo_info := {}
var wreck_info := {}
var _P: Script                          # the prop builders (scripts/game/props.gd)
var tunnel_node: Node3D                 # the big tunnel's portal (its tube runs into local -Z)
var deep                                # the Deep Line under the mountain (scripts/game/deep.gd)
var dark_k := 0.0                       # 0..1: how far the camera is down in the dark (the game sets it)
var dark_floor := 0.01                  # the faint light left down there (Easy: a little more, the game sets it)
var _pad_list: Array = []        # [Vector3, radius] keep-clear areas
## Which valley this is: "hollow" (Hollow Creek) or "cinder" (Cinder Gap, Cryptid Forest 2 from its third chapter).
## It comes from the chapter (Story.map_of), never stored on its own, so every computer builds the same one.
var map := "hollow"
const ESCORT := preload("res://scripts/game/escort.gd")   # people you found walk along with you
const GORGE := preload("res://scripts/game/gorge.gd")
const CINDER := preload("res://scripts/game/cinder.gd")   # Cinder Gap's places (preloaded: exports miss class names)
var cinder                       # its builder, while that's the map
var gorge                        # the gorge, as the monsters know it (scripts/game/gorge.gd)
var side_sign := 1.0             # which side of the track the station is on (Cinder Gap's track runs the other way)


func build(seed_value: int, map_name: String = "hollow") -> void:
	Mats.in_world = true
	Mats.set_detail(Settings.quality >= 1)
	WOODS.set_sway(Settings.quality >= 1)
	_build(seed_value, map_name)
	Mats.in_world = false


func _build(seed_value: int, map_name: String) -> void:
	map = map_name
	rng.seed = seed_value
	terrain = Terrain.new(seed_value)
	if map == "cinder":
		_build_cinder()
		return
	_plan_layout()
	terrain.compute()
	_ground()
	_water()
	_grass()
	_environment()
	_town()
	_cabins()
	_silas()
	_nell_cabin()
	_hiker_camp()
	_beacons()
	_act2()
	_forest()
	_scatter_spots()
	_stumps()
	_river_sounds()
	# last, so nothing else in the valley moves: the Deep Line under the mountain (Part Two preview)
	if tunnel_node:
		deep = DEEP.new()
		add_child(deep)
		deep.build(self, tunnel_node)


## Cinder Gap: the same ground, water, sky, trees and spots as Hollow Creek; its own places (scripts/game/cinder.gd).
func _build_cinder() -> void:
	terrain.set_profile("cinder")
	side_sign = -1.0
	cinder = CINDER.new()
	cinder.plan(self)
	terrain.compute()
	_ground()
	_water()
	_grass()
	_environment()
	cinder.build(self)
	gorge = GORGE.new()
	gorge.setup(self)
	_forest()
	_scatter_spots()
	_stumps()
	_river_sounds()
	cinder.more.late()
	cinder.build_deep(self)


# ------------------------------------------------------------ layout
func _uv(u: float, v: float) -> Vector3:
	return terrain.from_uv(u, v)


## The footbridge: its deck is level with the higher bank (and always clear of the water), and at each
## end the ground is graded into a gentle path down or up to the deck. The river banks can be steep, so
## without this the deck could end against a 4 m wall of earth (the playtest found one).
var _bridge_deck_top := 0.0
var station_house: Building   # Earl's station house at Big Laurel (the tests walk in through its door)
var nell_cabin: Building      # Granny Nell's cabin up the hollow (the Hollow Witch's side quest)


func _plan_bridge(bv: float) -> void:
	var a := _uv(terrain.river_u(bv) + 10.0, bv)
	var bb := _uv(terrain.river_u(bv) - 10.0, bv)
	_bridge_deck_top = maxf(maxf(terrain.height(a.x, a.z), terrain.height(bb.x, bb.z)), Terrain.WATER + 1.5)
	var mid := (a + bb) * 0.5
	var span := bb - a
	span.y = 0.0
	var half := span.length() * 0.5 + 1.0   # the deck is 2 m longer than the gap between the banks
	span = span.normalized()
	for e: float in [-1.0, 1.0]:
		var start := mid + span * e * half
		var run := 6.0
		var hn := 0.0
		for i in range(4):   # a bigger height difference needs a longer path, which ends on other ground
			var end := mid + span * e * (half + run)
			hn = terrain.height(end.x, end.z)
			# Silas's side stops short of his cabin's foundation (it's ~30 m from the river)
			run = clampf(absf(hn - _bridge_deck_top) / tan(deg_to_rad(16.0)), 6.0, 14.0 if e > 0.0 else 30.0)
		terrain.add_ramp(start, mid + span * e * (half + run), _bridge_deck_top - 0.02, hn, 2.0, 3.5)


func _plan_layout() -> void:
	var tv := -150.0
	town_center = _uv(terrain.river_u(tv) + 60.0, tv)
	town_center.y = terrain.add_pad(town_center, TOWN_RADIUS, 16.0)
	locations["town"] = town_center
	_pad_list.append([town_center, TOWN_RADIUS + 4.0])
	var street_u := terrain.river_u(tv) + 60.0
	terrain.add_road(_uv(street_u, tv - 42.0), _uv(street_u, tv + 42.0), 5.0)
	var bv := tv + 28.0
	terrain.add_road(_uv(terrain.river_u(bv) + 60.0, bv), _uv(terrain.river_u(bv) + 9.0, bv), 2.8)
	terrain.add_road(_uv(terrain.river_u(bv) - 9.0, bv), _uv(terrain.river_u(bv) - 26.0, bv + 4.0), 2.2)
	locations["bridge"] = _uv(terrain.river_u(bv), bv)
	var silas := _uv(terrain.river_u(bv + 6.0) - 32.0, bv + 6.0)
	silas.y = terrain.add_pad(silas, 9.0, 8.0)
	locations["silas"] = silas
	_pad_list.append([silas, 11.0])
	_plan_bridge(bv)   # after Silas's yard, so the path on his side ends on his flat ground
	var camp := _uv(150.0, 70.0)
	camp.y = terrain.add_pad(camp, 9.0, 8.0)
	locations["hiker_camp"] = camp
	_pad_list.append([camp, 11.0])
	var beacon_uv := [Vector2(172.0, -40.0), Vector2(-166.0, 25.0), Vector2(140.0, 160.0)]
	for i in range(beacon_uv.size()):
		var b := _uv(beacon_uv[i].x, beacon_uv[i].y)
		b.y = terrain.add_pad(b, 5.0, 6.0)
		locations["beacon_%d" % i] = b
		_pad_list.append([b, 7.0])
	# Act 2: the railway and the places around it (planned before the cabins so they can keep clear)
	_plan_act2()
	var cabin_uv := [Vector2(-62.0, -62.0), Vector2(78.0, -24.0), Vector2(-92.0, 100.0), Vector2(98.0, 118.0),
		Vector2(-76.0, 208.0), Vector2(52.0, 58.0)]
	for i in range(cabin_uv.size()):
		var c := _uv(cabin_uv[i].x, cabin_uv[i].y)
		c.y = terrain.add_pad(c, 8.0, 9.0)
		locations["cabin_%d" % i] = c
		_cabin_spots.append(c)
		_pad_list.append([c, 10.0])
	# Granny Nell's cabin, way up the hollow past Silas's place, with an old trail up from his yard
	var nell := _uv(-140.0, -150.0)
	nell.y = terrain.add_pad(nell, 7.0, 8.0)
	locations["nell_cabin"] = nell
	_pad_list.append([nell, 9.0])
	# The trail is graded into one steady climb (cut and filled like the footbridge's approaches), so a kid
	# walking straight at the purple light never meets a bank too steep to climb.
	# (all on the flat: the pad's height is only used for the climb)
	var trail := _uv(terrain.river_u(-116.0) - 40.0, -117.0)
	var bend := _uv(-98.0, -138.0)
	var flat_nell := Vector3(nell.x, 0.0, nell.z)
	var top := flat_nell + (bend - flat_nell).normalized() * 7.0   # the pad's edge: the climb never cuts into it
	var l1 := trail.distance_to(bend)
	var hb := lerpf(silas.y, nell.y, l1 / (l1 + bend.distance_to(top)))
	terrain.add_road(trail, bend, 1.8)
	terrain.add_road(bend, flat_nell, 1.8)
	terrain.add_path(PackedVector3Array([Vector3(trail.x, silas.y, trail.z), Vector3(bend.x, hb, bend.z), Vector3(top.x, nell.y, top.z)]), 2.2, 6.0)
	# keep big rocks and fallen logs (which only avoid the trail's dirt) from lying across it
	for seg: Array in [[trail, bend], [bend, top]]:
		var sa: Vector3 = seg[0]
		var sb: Vector3 = seg[1]
		var nseg := int(sa.distance_to(sb) / 4.0) + 1
		for k in range(nseg + 1):
			_pad_list.append([sa.lerp(sb, float(k) / nseg), 3.5])
	locations["nell_trail"] = trail
	locations["nell_bend"] = bend


# ------------------------------------------------------------ Act 2: the way out
func _act2() -> void:
	_P = preload("res://scripts/game/props.gd")
	_build_track()
	_build_train()
	_build_station()
	_build_mine()
	_build_wreck()
	_build_farm()
	_story_npcs()
	var tp: Vector3 = track_pts[track_s.bsearch(tunnel_s)]
	var node := _prop_node(Vector3(tp.x, tp.y - Terrain.RAIL_TOP, tp.z), track_dir(tunnel_s))
	tunnel_node = node
	if _P:
		_P.tunnel_portal(node)
	else:
		_placeholder(node, Vector3(14, 11, 2), Vector3(0, 5.5, 0), Color(0.3, 0.3, 0.3))


func _build_track() -> void:
	# Hollow Creek's line runs up the valley from the station to the big tunnel. Cinder Gap's runs the other way:
	# from the Deep Line's tunnel (where Number 9 came in) down past the station, over the gorge, to the far tunnel.
	var dv := 2.0 * side_sign
	var v := (terrain.rv0 + 2.0) if side_sign > 0.0 else (terrain.rv1 - 2.0)
	var v_end := (terrain.rv1 - 6.0) if side_sign > 0.0 else (terrain.rv0 + 6.0)
	var s := 0.0
	var prev := Vector3.INF
	while (v <= v_end) if side_sign > 0.0 else (v >= v_end):
		var p := terrain.rail_point(v)
		if prev != Vector3.INF:
			s += prev.distance_to(p)
		track_pts.append(p)
		track_s.append(s)
		prev = p
		v += dv
	if side_sign < 0.0:
		# Cinder Gap: the line runs on back into the Deep Line's tunnel (where Number 9 comes from), straight,
		# so the train can start its last stretch down the Deep Line in the dark
		var back := track_pts[0] - track_pts[1]
		back.y = 0.0
		back = back.normalized()
		var pre := PackedVector3Array()
		for k in range(TRACK_BACK, 0, -1):
			pre.append(track_pts[0] + back * 2.0 * k)
		var all_pts := pre + track_pts
		track_pts = all_pts
		var ss := PackedFloat32Array()
		for k in range(track_pts.size()):
			ss.append(0.0 if k == 0 else ss[k - 1] + track_pts[k - 1].distance_to(track_pts[k]))
		track_s = ss
		s = track_s[track_s.size() - 1]
		prev = track_pts[track_pts.size() - 1]
	tunnel_s = s
	var dir := track_pts[track_pts.size() - 1] - track_pts[track_pts.size() - 2]
	dir.y = 0.0
	dir = dir.normalized()
	for k in range(1, 31):
		track_pts.append(prev + dir * 2.0 * k)
		track_s.append(s + 2.0 * k)
	park_s = _s_at_v(96.0 if side_sign > 0.0 else terrain.station_v - 34.0)
	if _P:
		var rails := Node3D.new()
		add_child(rails)
		_P.rails(rails, track_pts)


const TRACK_BACK := 40   # Cinder Gap: this many 2 m steps of track on back into the Deep Line's tunnel


func _s_at_v(v: float) -> float:
	if side_sign > 0.0:
		return clampf((v - terrain.rv0 - 2.0) / 2.0, 0.0, track_s.size() - 1.0) * (track_s[1] - track_s[0])
	return track_s[clampi(int(roundf((terrain.rv1 - 2.0 - v) / 2.0)) + TRACK_BACK, 0, track_s.size() - 1)]


## Rail-top centre point at distance s along the track.
func track_at(s: float) -> Vector3:
	var n := track_s.size()
	if s <= 0.0:
		return track_pts[0]
	if s >= track_s[n - 1]:
		return track_pts[n - 1]
	var i := clampi(track_s.bsearch(s) - 1, 0, n - 2)
	var t := (s - track_s[i]) / maxf(track_s[i + 1] - track_s[i], 0.001)
	return track_pts[i].lerp(track_pts[i + 1], t)


func track_dir(s: float) -> Vector3:
	var d := track_at(s + 2.0) - track_at(s - 2.0)
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD


## The station side of the track: away from the river, where the flat yard is (rail_u - 6).
## (It used to point at the river, so the station house sat in the riverbank and in about one world
## in three its door was half buried: nobody could get in to talk to Earl.)
func track_side(s: float) -> Vector3:
	return track_dir(s).cross(Vector3.UP).normalized() * side_sign


## A node at p whose local -Z (front) points along dir.
func _prop_node(p: Vector3, dir: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = p
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() > 0.01:
		n.rotation.y = atan2(-d.x, -d.z)
	return n


func _placeholder(parent: Node3D, size: Vector3, pos: Vector3, c: Color) -> void:
	Mats.box(parent, size, pos, Mats.solid(c))


const CAR_LEN := {"loco": 9.4, "tender": 5.8, "coach": 13.2, "flat": 12.2}


func _build_train() -> void:
	train = Node3D.new()
	train.name = "Train"
	add_child(train)
	var offset := 0.0
	for kind: String in ["loco", "tender", "coach", "flat"]:
		var node := Node3D.new()
		train.add_child(node)
		var info := {}
		if _P:
			match kind:
				"loco": info = _P.locomotive(node)
				"tender": info = _P.tender(node)
				"coach": info = _P.passenger_car(node)
				"flat": info = _P.flatcar(node)
		else:
			_placeholder(node, Vector3(2.8, 3.0, CAR_LEN[kind] - 0.4), Vector3(0, 1.6, 0), Color(0.15, 0.15, 0.15))
		var length: float = float(info.get("length", CAR_LEN[kind]))
		train_cars.append({"node": node, "length": length, "offset": offset, "info": info, "kind": kind})
		offset += length
		if kind == "flat":
			flat_car = node
			flat_info = info
		if kind == "coach":
			for sp in info.get("seats", []):
				var seat := Node3D.new()
				node.add_child(seat)
				seat.position = sp
				train_seats.append(seat)
	place_train(park_s)
	# Where you press E on the parked train. On the ground beside it, on the station side.
	var side := track_side(park_s)
	var loco: Dictionary = train_cars[0]
	var cab := (loco["node"] as Node3D).to_global(loco["info"].get("cab", Vector3(0, 1.3, 3.2)))
	locations["engine_cab"] = _ground_at(cab + side * 1.9)
	var ten: Dictionary = train_cars[1]
	var hatch := (ten["node"] as Node3D).to_global(ten["info"].get("hatch", Vector3(0, 2.4, 0)))
	locations["tender_hatch"] = _ground_at(hatch + side * 2.0)


func _ground_at(p: Vector3) -> Vector3:
	return Vector3(p.x, terrain.sample(p.x, p.z), p.z)


## Put the train's engine nose at s along the track, every car following the rails behind it.
func place_train(front_s: float) -> void:
	train_s = front_s
	for c in train_cars:
		var node: Node3D = c["node"]
		var mid := front_s - float(c["offset"]) - float(c["length"]) * 0.5
		var half := float(c["length"]) * 0.36
		var a := track_at(mid + half)
		var b := track_at(mid - half)
		var center := (a + b) * 0.5
		var fwd := (a - b).normalized()
		node.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), center)


## The flatcar's deck, local -> world (people ride standing on it).
func flat_to_world(local: Vector3) -> Vector3:
	return flat_car.global_transform * local


func flat_to_local(world_pos: Vector3) -> Vector3:
	return flat_car.global_transform.affine_inverse() * world_pos


## How high each car is (above the rails): anything higher, like a flyer over the flatcar, can be there.
const CAR_TOP := {"loco": 4.0, "tender": 3.0, "coach": 4.0, "flat": 1.4}


## While the train rolls it isn't solid, so a monster chasing the riders would run in under the flatcar
## (it can claw up at them from there) and hide where nobody can see or shoot it. This moves a creature at
## `p` (radius `r`) out beside the car it's in (or off the front of the engine), and leaves it alone if
## it's clear. Beside the flatcar it's kept `flat_berth` out, where the riders can see it over the edge.
## Never off the back: there it would trail behind the flatcar's end boards, out of sight.
var flat_berth := 0.6   # Easy keeps monsters a little further from the riders (the game sets it per ride)


func off_train(p: Vector3, r: float, low: bool = false) -> Vector3:   # (`low`: the little lights don't come over the deck either)
	var n := train_cars.size()
	for i in range(n):
		var c: Dictionary = train_cars[i]
		var node: Node3D = c["node"]
		var lp := node.global_transform.affine_inverse() * p
		var flat := str(c["kind"]) == "flat"
		var hl := float(c["length"]) * 0.5
		var hw := 1.45 + r + (flat_berth if flat else 0.2)
		if lp.y > float(CAR_TOP.get(c["kind"], 3.5)) + (2.5 if low and flat else 0.0) or lp.y < -3.0 or absf(lp.x) >= hw or absf(lp.z) > hl + 0.1:
			continue
		var out_front := lp.z + hl + r if i == 0 else INF   # local -Z is the way the train goes
		if out_front < hw - absf(lp.x):
			lp.z = -(hl + r) - 0.02
		else:
			lp.x = (1.0 if lp.x >= 0.0 else -1.0) * (hw + 0.02)   # a hair past the edge, so it reads as clear
		var q := node.global_transform * lp
		return Vector3(q.x, p.y, q.z)
	return p


func set_train_solid(on: bool) -> void:
	if _P:
		_P.set_solid(train, on)


func _build_station() -> void:
	var side := track_side(park_s)
	var mid_s := park_s - 28.0
	var mid := track_at(mid_s)
	var ground := mid.y - Terrain.RAIL_TOP
	# platform along the coach and flatcar, on the west side
	var pp := mid + side * 3.55
	pp.y = ground
	var plat := _prop_node(pp, -track_dir(mid_s))   # the prop puts the track at its local +X
	if _P:
		_P.station_platform(plat, 26.0, "CINDER GAP" if map == "cinder" else "BIG LAUREL")
	else:
		_placeholder(plat, Vector3(4, 0.9, 26), Vector3(0, 0.45, 0), Color(0.3, 0.22, 0.15))
	# the station house: a safe room with a bed, facing the tracks
	var hp := mid + side * 12.5
	var st := _add_building("house", hp, -side, 9.0, 6.5, 3.0,
		{"sign": "CINDER GAP" if map == "cinder" else "BIG LAUREL", "door_x": 0.0, "front_windows": [-2.8, 2.8], "back_windows": [0.0], "porch": true,
		"wall": Color(0.38, 0.3, 0.22), "roof": Color(0.22, 0.12, 0.1)})
	var inside := st.to_global(Vector3(1.6, 0, -1.3))
	_npc_place("station", inside, st.door_world())
	station_house = st
	locations["station_house"] = st.global_position + Vector3(0, 1.5, 0)   # screenshots and tests
	# the water tower by the tender, its spout swinging over the track
	var ws := park_s - 12.0
	var wpos := track_at(ws) - side * 5.2
	wpos.y = terrain.sample(wpos.x, wpos.z)
	var tower := _prop_node(wpos, track_dir(ws))
	var tinfo := {}
	if _P:
		tower.rotation.y = atan2(side.x, side.z) - PI * 0.5   # local +X (the spout) toward the track
		tinfo = _P.water_tower(tower)
	else:
		_placeholder(tower, Vector3(4, 10, 4), Vector3(0, 5, 0), Color(0.3, 0.22, 0.15))
	if tinfo.has("ladder_bottom"):   # players climb the ladder to the deck (Player._climb_step)
		var lb := tower.to_global(tinfo["ladder_bottom"])
		lb.y = terrain.sample(lb.x, lb.z)
		ladders.append({"bottom": lb, "top": tower.to_global(tinfo["ladder_top"]), "deck": tower.to_global(tinfo["deck"]),
			"out": (tower.global_basis * Vector3(tinfo["ladder_out"])).normalized()})
		locations["tower_deck"] = tower.to_global(tinfo["deck"])
	var spout := tower.to_global(tinfo.get("spout", Vector3(3.0, 4.0, 0)))
	locations["water_spout"] = _ground_at(tower.global_position.lerp(spout, 0.55))
	locations["tower_top"] = tower.to_global(tinfo.get("top", Vector3(0, 10.5, 0)))
	# an old coal stage across the tracks: three heaps
	for k in range(3):
		var ts := track_at(mid_s + 6.0 - k * 7.0)
		# across the tracks, but never down on the riverbank where the river is close
		var off := clampf(terrain.river_dist(ts.x, ts.z) - 13.0, 4.5, 7.5)
		var cp := ts - side * off
		cp.y = terrain.sample(cp.x, cp.z)
		_add_spot("coal", cp)
	for k in range(2):
		# one woodpile at each end of the station house, on the flat yard
		var wp := hp + track_dir(mid_s) * ((k * 2.0 - 1.0) * 6.8)
		wp.y = terrain.sample(wp.x, wp.z)
		_add_spot("wood", wp)


func _build_mine() -> void:
	var m: Vector3 = locations["mine"]
	var out := (_uv(1.0, 0.0) - _uv(0.0, 0.0)).normalized()   # toward the valley
	var node := _prop_node(Vector3(m.x, terrain.sample(m.x, m.z), m.z), -out)   # local -Z into the hill
	var info := {}
	if _P:
		info = _P.mine_portal(node)
	else:
		_placeholder(node, Vector3(3.4, 3.0, 1.0), Vector3(0, 1.5, 0), Color(0.3, 0.22, 0.15))
	locations["mine_toolbox"] = node.to_global(info.get("inside", Vector3(0, 0, -6.5)))
	locations["mine_stone"] = node.to_global(info.get("stone", Vector3(1.8, 0, 2.2)))
	var tb := Node3D.new()
	add_child(tb)
	tb.global_position = locations["mine_toolbox"]
	if _P:
		_P.toolbox(tb)
	else:
		_placeholder(tb, Vector3(0.6, 0.3, 0.3), Vector3(0, 0.15, 0), Color(0.7, 0.1, 0.1))
	_glow_marker(tb)
	story_props["mine_toolbox"] = tb
	var stone := Node3D.new()
	add_child(stone)
	stone.global_position = locations["mine_stone"]
	if _P:
		_P.offering_stone(stone)
	else:
		_placeholder(stone, Vector3(0.9, 0.3, 0.7), Vector3(0, 0.15, 0), Color(0.35, 0.38, 0.3))
	# the coal tipple next door, with heaps to shovel from
	var t: Vector3 = locations["tipple"]
	var tn := _prop_node(Vector3(t.x, terrain.sample(t.x, t.z), t.z), -out)
	var heaps: Array = [Vector3(3, 0, 2), Vector3(-3, 0, 2.5), Vector3(0, 0, 4)]
	if _P:
		heaps = _P.coal_tipple(tn).get("heaps", heaps)
	for hp: Vector3 in heaps:
		var w := tn.to_global(hp)
		_add_spot("coal", _ground_at(w))


func _build_wreck() -> void:
	var w: Vector3 = locations["wreck"]
	var node := _prop_node(Vector3(w.x, terrain.sample(w.x, w.z), w.z), (town_center - w))
	var info := {}
	if _P:
		info = _P.heli_wreck(node)
		wreck_info = info
	else:
		_placeholder(node, Vector3(2.4, 2.2, 8.0), Vector3(0, 1.1, 0), Color(0.8, 0.8, 0.85))
	var cp: Vector3 = _ground_at(node.to_global(info.get("case", Vector3(3.0, 0, 1.5))))
	locations["wreck_case"] = cp
	var case := Node3D.new()
	add_child(case)
	case.global_position = cp
	if _P:
		_P.map_case(case)
	else:
		_placeholder(case, Vector3(0.5, 0.15, 0.35), Vector3(0, 0.08, 0), Color(0.95, 0.45, 0.1))
	_glow_marker(case)
	story_props["wreck_case"] = case
	var pp: Vector3 = _ground_at(node.to_global(Vector3(-3.2, 0, 2.5)))
	_npc_place("pilot_wreck", pp, town_center)


func _build_farm() -> void:
	var f: Vector3 = locations["farm"]
	var to_river := terrain.river_point(-215.0) - f
	to_river.y = 0.0
	var house := _add_building("house", f, to_river.normalized(), 10.0, 7.0, 3.0,
		{"door_x": 0.0, "front_windows": [-3.0, 3.0], "back_windows": [-2.0, 2.0], "side_windows": [-1.2, 1.2],
		"porch": true, "shadows": true, "wall": Color(0.55, 0.5, 0.42), "roof": Color(0.3, 0.1, 0.08)})
	locations["farmhouse"] = house.global_position
	_npc_place("ruth_farm", house.to_global(Vector3(1.6, 0, -0.6)), house.door_world())
	_npc_place("dell_farm", house.to_global(Vector3(-1.4, 0, -1.4)), house.door_world())
	# a red barn and a fence for the silhouette
	var barn := Node3D.new()
	add_child(barn)
	barn.global_position = _ground_at(house.to_global(Vector3(-11.0, 0, -4.0)))
	barn.rotation.y = house.rotation.y + 0.3
	_barn(barn)
	var sb := StaticBody3D.new()
	sb.collision_layer = GameData.L_WORLD
	barn.add_child(sb)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(7.0, 4.5, 9.0)
	cs.shape = bs
	cs.position = Vector3(0, 2.25, 0)
	sb.add_child(cs)
	# the saucer waits high above, hidden, until the siege
	ufo = Node3D.new()
	add_child(ufo)
	ufo.global_position = house.global_position + Vector3(0, 16.0, 0)   # low enough for the beam to touch down
	if _P:
		ufo_info = _P.ufo(ufo)
	else:
		Mats.cyl(ufo, 4.5, 4.5, 0.8, Vector3.ZERO, Mats.solid(Color(0.6, 0.6, 0.65), 0.4, 0.8))
	ufo.visible = false


## The red barn: upright boards with their paint going, white trim, big braced doors, a shingle roof.
func _barn(barn: Node3D) -> void:
	var b = PROPS.Batch.new()
	var red := Mats.timber(Mats.wood(Color(0.42, 0.12, 0.085)))
	var trim := Mats.wood(Color(0.55, 0.52, 0.47))
	var n := 0
	for side in range(4):
		var long := 9.0 if side % 2 == 0 else 7.0
		var off := 3.5 if side % 2 == 0 else 4.5
		var turn := Basis(Vector3.UP, PI * 0.5 * (side + 1))
		for i in range(int(long / 0.25)):
			n += 1
			var x := -long * 0.5 + 0.125 + i * 0.25
			# the ends run up into the gable
			var top := 4.5 if side % 2 == 0 else 4.5 + 2.4 * (1.0 - absf(x) / 3.9) - 0.06
			b.piece(red, Mats.plank(Vector3(0.24, top, 0.05 + (i % 2) * 0.012), n, 1, Mats.board_shade(n)), Transform3D(turn, turn * Vector3(x, top * 0.5, off - 0.02)))
		for e: float in [-1.0, 1.0]:
			b.box_xf(trim, Vector3(0.16, 4.5, 0.05), Transform3D(turn, turn * Vector3(e * (long * 0.5 - 0.06), 2.25, off + 0.03)))
	for e: float in [-1.0, 1.0]:      # the doors, a cross on each
		b.piece(red, Mats.plank(Vector3(1.28, 3.2, 0.05), 3 + int(e), 1, Color(0.7, 0.7, 0.7)), Transform3D(Basis(), Vector3(e * 0.65, 1.6, 4.54)))
		for y: float in [0.1, 1.6, 3.1]:
			b.box(trim, Vector3(1.24, 0.15, 0.04), Vector3(e * 0.65, y, 4.585))
		for x: float in [0.08, 1.22]:
			b.box(trim, Vector3(0.13, 3.1, 0.04), Vector3(e * x, 1.6, 4.585))
		for y: float in [0.85, 2.35]:
			b.box(trim, Vector3(1.75, 0.11, 0.03), Vector3(e * 0.65, y, 4.575), Vector3(0, 0, e * (0.88 if y < 1.0 else -0.88)))
	b.box(Mats.solid(Color(0.03, 0.025, 0.02)), Vector3(1.1, 1.1, 0.04), Vector3(0, 4.75, 4.55))      # the hay door, open
	for e: float in [-0.6, 0.6]:
		b.box(trim, Vector3(0.1, 1.3, 0.06), Vector3(e, 4.75, 4.56))
		b.box(trim, Vector3(1.3, 0.1, 0.06), Vector3(0, 4.75 + e, 4.56))
	var ang := atan2(2.4, 3.9)
	var ln := sqrt(3.9 * 3.9 + 2.4 * 2.4) + 0.12
	for e: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, PI * 0.5 * e) * Basis(Vector3.RIGHT, ang)
		b.piece(Mats.surf("shingles", Color(0.25, 0.235, 0.215), 0.95), Mats.plank(Vector3(9.7, 0.07, ln), 0, 0, Color.WHITE, Vector3(e, 0, 0), -1.5),
			Transform3D(turn, Vector3(0, 6.93, 0) + turn * Vector3(0, -0.03, ln * 0.5)))
		for z: float in [-4.85, 4.85]:
			b.box_xf(trim, Vector3(0.04, 0.18, ln), Transform3D(turn, Vector3(0, 6.93, 0) + turn * Vector3(z, -0.07, ln * 0.5)))
	b.bake(barn, "Barn")


## A soft glow so a story pickup stands out at night.
func _glow_marker(n: Node3D) -> void:
	var g := OmniLight3D.new()
	g.light_color = Color(1.0, 0.9, 0.6)
	g.light_energy = 0.7
	g.omni_range = 2.2
	g.position = Vector3(0, 0.4, 0)
	n.add_child(g)


func show_ufo(on: bool) -> void:
	if ufo:
		ufo.visible = on
		if ufo_info.has("beam"):
			(ufo_info["beam"] as Node3D).visible = on


func animate(t: float) -> void:
	if ufo and ufo.visible and _P and not ufo_info.is_empty():
		_P.animate_ufo(ufo_info, t)
	var f = wreck_info.get("fire")
	if f is Node3D and is_instance_valid(f):
		Mats.flicker(f, t + 1.7)


## How full the tender looks (0..1 each): it fills up as everyone loads it.
func set_tender_fill(wood: float, coal: float) -> void:
	if _P and train_cars.size() > 1 and (train_cars[1]["info"] as Dictionary).has("wood_pile"):
		_P.set_tender_fill(train_cars[1]["info"], clampf(wood, 0.0, 1.0), clampf(coal, 0.0, 1.0))


func _plan_act2() -> void:
	terrain.plan_rail()
	var sv := terrain.station_v
	var yard_h := terrain.rail_bed_at(sv)
	var yard := _uv(terrain.rail_u(sv) - 6.0, sv)
	terrain.add_pad(yard, 24.0, 12.0, yard_h)
	_pad_list.append([yard, 25.0])
	locations["station"] = terrain.rail_point(sv)
	locations["tunnel"] = terrain.rail_point(terrain.rv1 - 6.0)
	# the helicopter came down in a hollow on the east ridge
	var wreck := _uv(125.0, 15.0)
	wreck.y = terrain.add_pad(wreck, 9.0, 8.0)
	locations["wreck"] = wreck
	_pad_list.append([wreck, 11.0])
	# Pike Hollow farm: down the river past Silas's place
	var farm := _uv(-70.0, -215.0)
	farm.y = terrain.add_pad(farm, 15.0, 10.0)
	locations["farm"] = farm
	_pad_list.append([farm, 17.0])
	# the old Big Laurel coal mine: cut into the west ridge, facing the valley
	var mine := _uv(-104.0, 150.0)
	var mh := maxf(terrain.raw_height(mine.x, mine.z), 3.0)
	mine.y = terrain.add_pad(mine, 6.0, 7.0, mh)
	var into := (_uv(-1.0, 0.0) - _uv(0.0, 0.0)).normalized()
	for k: float in [4.0, 8.0, 11.0]:
		terrain.add_pad(mine + into * k, 3.6, 3.0, mh)
	locations["mine"] = mine
	_pad_list.append([mine, 9.0])
	var tipple := _uv(-98.0, 166.0)
	tipple.y = terrain.add_pad(tipple, 7.0, 7.0, mh)
	locations["tipple"] = tipple
	_pad_list.append([tipple, 8.0])


## Cinder Gap: how burnt the woods are here, 0..1 (round the dead town and the mine, where the fire came up).
func _cinder_burn(x: float, z: float) -> float:
	var b := 0.0
	for k: Array in [["company_town", 95.0], ["mine", 75.0]]:
		if locations.has(k[0]):
			var c: Vector3 = locations[k[0]]
			b = maxf(b, 1.0 - smoothstep(float(k[1]) * 0.5, float(k[1]), Vector2(x - c.x, z - c.z).length()))
	return b


## Gentle enough ground that you can walk up and stand there (no woodpiles on cliffs).
func _standable(x: float, z: float) -> bool:
	for o: Vector2 in [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
		if terrain.normal_at(x + o.x, z + o.y).y < 0.85:
			return false
	return true


func _clear(x: float, z: float, extra: float = 0.0) -> bool:
	var p := Vector2(x, z)
	for pd in _pad_list:
		var c: Vector3 = pd[0]
		if p.distance_to(Vector2(c.x, c.z)) < float(pd[1]) + extra:
			return false
	if terrain.river_dist(x, z) < Terrain.RIVER_W * 1.25 + extra:
		return false
	if terrain.road_mask(x, z) > 0.05:
		return false
	if terrain.rail_dist(x, z) < Terrain.RAIL_HALF + 1.5 + extra:
		return false
	return true


# ------------------------------------------------------------ ground, water, sky
func _ground() -> void:
	var mesh := terrain.build_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = Terrain.ground_shader()
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	nt.noise = fn
	mat.set_shader_parameter("detail", nt)
	for k: String in ["litter_c", "litter_n", "soil_c", "soil_n", "rock_c", "rock_n"]:
		mat.set_shader_parameter(k, WOODS.tex(k))
	if map == "cinder":
		# Cinder Gap's own ground: dry grey-gold grass, brown litter, pale limestone on every steep face (the
		# gorge's walls, the sinkholes, the ridges), and burn scars round the dead town and the mine
		mat.set_shader_parameter("grass_a", Color(0.17, 0.16, 0.09))
		mat.set_shader_parameter("grass_b", Color(0.25, 0.21, 0.12))
		mat.set_shader_parameter("litter", Color(0.293, 0.304, 0.304))
		mat.set_shader_parameter("earth", Color(0.293, 0.283, 0.272))
		mat.set_shader_parameter("gravel", Color(0.235, 0.24, 0.25))      # cinders on the roads
		mat.set_shader_parameter("rock", Color(0.5, 0.49, 0.45))
		var ct: Vector3 = locations.get("company_town", Vector3.ZERO)
		var mn: Vector3 = locations.get("mine", Vector3.ZERO)
		mat.set_shader_parameter("ash1", Vector4(ct.x, ct.z, 95.0, 0.0))
		mat.set_shader_parameter("ash2", Vector4(mn.x, mn.z, 70.0, 0.0))
	ground_mat = mat
	for piece: ArrayMesh in Terrain.patches(mesh):
		var mi := MeshInstance3D.new()
		mi.mesh = piece
		mi.material_override = mat
		add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = GameData.L_WORLD
	body.collision_mask = 0
	body.set_meta("surf", "dirt")
	add_child(body)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	# Invisible walls on the map edge (the terrain also climbs steeply there).
	var half := Terrain.SIZE * 0.5 - 8.0
	for k in range(4):
		var wall := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(Terrain.SIZE, 300.0, 2.0) if k < 2 else Vector3(2.0, 300.0, Terrain.SIZE)
		wall.shape = bs
		match k:
			0: wall.position = Vector3(0, 100, -half)
			1: wall.position = Vector3(0, 100, half)
			2: wall.position = Vector3(-half, 100, 0)
			3: wall.position = Vector3(half, 100, 0)
		body.add_child(wall)


var ground_mat: ShaderMaterial   # the ground's (set_time wets it in the rain)


const GRASS := preload("res://scripts/game/grass.gd")   # preloaded: exported builds can miss class names
var grass: Node3D


## Grass round the player (High and Ultra). The headless robot only gets it when a check asks for it.
func _grass() -> void:
	if Settings.quality < 1 or (DisplayServer.get_name() == "headless" and not Settings.has_arg("grass")):
		return
	grass = GRASS.new()
	grass.name = "Grass"
	add_child(grass)
	grass.setup(self, 160 if Settings.quality >= 2 else 90)


func _water() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(Terrain.SIZE, Terrain.SIZE)
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = Terrain.water_shader()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.noise = fn
	var nn := NoiseTexture2D.new()
	nn.seamless = true
	nn.noise = fn
	nn.as_normal_map = true
	nn.bump_strength = 6.0
	mat.set_shader_parameter("ripple", nt)
	mat.set_shader_parameter("ripple_n", nn)
	mi.material_override = mat
	mi.position.y = Terrain.WATER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type sky;
uniform vec3 zenith : source_color = vec3(0.004, 0.006, 0.012);
uniform vec3 horizon : source_color = vec3(0.02, 0.025, 0.035);
uniform float stars = 1.0;
uniform float moon = 1.0;
float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
uniform float clouds = 0.4;
uniform float flash = 0.0;
uniform vec3 flash_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 cloud_lit : source_color = vec3(0.95, 0.95, 0.97);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.58, 0.65);
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(vec3(i, 1.0));
	float b = hash(vec3(i + vec2(1.0, 0.0), 1.0));
	float c = hash(vec3(i + vec2(0.0, 1.0), 1.0));
	float d = hash(vec3(i + vec2(1.0, 1.0), 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}
void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(h, 0.45));
	// drifting clouds on a dome overhead, thinning out towards the horizon
	float cov = 0.0;
	if (EYEDIR.y > 0.0) {
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.15) * 1.4 + vec2(TIME * 0.004, TIME * 0.002);
		float c = fbm(uv);
		cov = smoothstep(1.0 - clouds, 1.0 - clouds + 0.32, c) * smoothstep(0.0, 0.2, EYEDIR.y);
		vec3 cc = mix(cloud_dark, cloud_lit, smoothstep(0.35, 0.85, fbm(uv * 1.7 + vec2(3.0, 7.0))));
		if (LIGHT0_ENABLED) {
			float sm = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
			cc += cloud_lit * pow(sm, 12.0) * 0.5;   // bright edges round the sun
		}
		col = mix(col, cc, cov * 0.92);
	}
	// lightning lights the clouds up from inside, brightest over where it struck
	if (flash > 0.0) {
		float toward = pow(max(dot(EYEDIR, flash_dir), 0.0), 4.0);
		col += vec3(0.55, 0.6, 0.85) * flash * (0.1 + cov * 0.55 + toward * (0.35 + cov * 0.9)) * smoothstep(-0.1, 0.1, EYEDIR.y);
	}
	vec3 cell = floor(EYEDIR * 280.0);
	float s = hash(cell);
	float star = step(0.9965, s) * smoothstep(0.02, 0.3, EYEDIR.y);
	col += vec3(0.9, 0.92, 1.0) * star * stars * (1.0 - cov) * (0.55 + 0.45 * sin(TIME * 1.7 + s * 60.0));
	if (LIGHT0_ENABLED) {
		float m = dot(EYEDIR, LIGHT0_DIRECTION);
		float through = 1.0 - cov * 0.85;
		col += vec3(0.85, 0.88, 1.0) * smoothstep(0.99935, 0.99965, m) * moon * through;
		col += vec3(0.08, 0.1, 0.14) * pow(max(m, 0.0), 160.0) * moon * through;   // (no halo through storm clouds)
		col += vec3(1.0, 0.85, 0.6) * smoothstep(0.9993, 0.9997, m) * (1.0 - moon) * 4.0 * through;
	}
	COLOR = col;
}
"""
	sky_mat.shader = sh
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC   # (AgX looked greyer and flatter here, in side-by-side shots)
	env.tonemap_exposure = 1.05
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.fog_enabled = true
	env.fog_sky_affect = 0.85
	env.fog_height = 7.0
	env.fog_height_density = 0.05
	env.volumetric_fog_enabled = Settings.volumetric_fog
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_detail_spread = 2.0
	env.ssao_enabled = Settings.quality >= 1
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	# light bouncing off nearby surfaces (High and Ultra). SDFGI (bounce off the whole valley) is left off:
	# side by side it dulled the river and put a blue cast under the trees (--gfx-sdfgi=1 to try it)
	env.ssil_enabled = Settings.quality >= 1
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.sdfgi_enabled = false
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_energy = 0.85
	env.sdfgi_bounce_feedback = 0.4
	# testing flags for comparing looks in screenshots: --gfx-tonemap=filmic|agx --gfx-exposure=1.2
	# --gfx-sdfgi=0|1 --gfx-ssil=0|1 --gfx-sat=1.1
	if Settings.has_arg("gfx-tonemap"):
		env.tonemap_mode = Environment.TONE_MAPPER_AGX if Settings.arg("gfx-tonemap") == "agx" else Environment.TONE_MAPPER_FILMIC
	if Settings.has_arg("gfx-exposure"):
		env.tonemap_exposure = float(Settings.arg("gfx-exposure"))
	if Settings.has_arg("gfx-sdfgi"):
		env.sdfgi_enabled = Settings.arg("gfx-sdfgi") == "1"
	if Settings.has_arg("gfx-ssil"):
		env.ssil_enabled = Settings.arg("gfx-ssil") == "1"
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 75.0
	sun.light_angular_distance = 0.5
	if Settings.quality >= 2:
		# sharper, softer-edged shadows that reach further
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 120.0
	# a setting for the whole renderer: set it every time, so going back to High or Low undoes Ultra's
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH if Settings.quality >= 2 else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	add_child(sun)
	# temporal anti-aliasing: leaves and branches stop shimmering as you move (High and Ultra)
	var vp := get_viewport()
	if vp:
		vp.use_taa = Settings.quality >= 1
		vp.msaa_3d = Viewport.MSAA_DISABLED if Settings.quality >= 1 else Viewport.MSAA_2X


## Under 60 (smooth.gd): no bounced light, simpler shadows, nearer. Hard to notice, and a good fifth of the work.
func apply_lighter() -> void:
	env.ssil_enabled = false
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 75.0
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)


## The game was running slowly on this computer: Low graphics right now, without rebuilding anything
## (no bounced light or ambient occlusion, simpler shadows, no TAA, no grass).
func apply_low() -> void:
	env.ssao_enabled = false
	env.ssil_enabled = false
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 75.0
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	var vp := get_viewport()
	if vp:
		vp.use_taa = false
		vp.msaa_3d = Viewport.MSAA_DISABLED
	if grass:
		grass.visible = false
		grass.process_mode = Node.PROCESS_MODE_DISABLED


## Still slow on Low: no volumetric fog, and the 3D picture drawn at 70% and scaled up (FSR).
func apply_lowest() -> void:
	env.volumetric_fog_enabled = false
	var vp := get_viewport()
	if vp:
		if vp.scaling_3d_scale > 0.99:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.scaling_3d_scale = minf(vp.scaling_3d_scale, 0.7)


## 0 = night, 1 = full day.
static func daylight_at(hour: float) -> float:
	if hour < 5.0 or hour > 20.5:
		return 0.0
	if hour < 7.0:
		return smoothstep(5.0, 7.0, hour)
	if hour <= 18.0:
		return 1.0
	return 1.0 - smoothstep(18.0, 20.5, hour)


var night_vision := false   # the local player wears night-vision goggles: light up the dark
var thermal := false        # or looks through the scope helmet's thermal (heat.gd): the same dull light day and night
var storm := 0.0            # a thunderstorm, 0..1 (the game's weather sets it): heavy clouds, grey light
var wet := 0.0              # how wet the ground is, 0..1


func set_time(hour: float, fog_amount: float) -> void:
	var day := daylight_at(hour)
	var dusk := clampf(maxf(1.0 - absf(hour - 19.0) / 1.6, 1.0 - absf(hour - 6.4) / 1.3), 0.0, 1.0)
	if day > 0.02:
		var k := clampf((hour - 5.0) / 15.5, 0.0, 1.0)
		var elev := sin(PI * k) * 62.0 + 4.0
		sun.rotation_degrees = Vector3(-elev, -70.0 + k * 180.0, 0.0)
	else:
		sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	var moon_c := Color(0.5, 0.58, 0.85)
	var sun_c := Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.55, 0.3), dusk)
	sun.light_color = moon_c.lerp(sun_c, day)
	sun.light_energy = lerpf(0.2, 1.25, day) * (1.0 - fog_amount * 0.45)
	sun.shadow_enabled = day > 0.05 or Settings.quality >= 1
	env.ambient_light_color = Color(0.24, 0.29, 0.45).lerp(Color(0.62, 0.64, 0.62), day)
	env.ambient_light_energy = lerpf(0.105, 0.5, day)   # (the real leaves and bark are darker than the old ones)
	var night_fog := Color(0.012, 0.016, 0.026)
	var day_fog := Color(0.58, 0.63, 0.68).lerp(Color(0.62, 0.42, 0.32), dusk)
	var fog_c := night_fog.lerp(day_fog, day)
	env.fog_light_color = fog_c
	env.fog_density = lerpf(0.017, 0.0035, day) + fog_amount * 0.034
	env.fog_height_density = 0.03 + fog_amount * 0.08
	env.volumetric_fog_enabled = Settings.volumetric_fog
	env.volumetric_fog_density = lerpf(0.028, 0.004, day) + fog_amount * 0.025
	env.volumetric_fog_albedo = fog_c.lightened(0.25)
	var zen := Color(0.004, 0.006, 0.012).lerp(Color(0.22, 0.38, 0.65), day)
	var hor := Color(0.02, 0.025, 0.035).lerp(Color(0.62, 0.68, 0.74).lerp(Color(0.95, 0.5, 0.28), dusk), day)
	hor = hor.lerp(fog_c, fog_amount * 0.7)
	sky_mat.set_shader_parameter("zenith", zen)
	sky_mat.set_shader_parameter("horizon", hor)
	sky_mat.set_shader_parameter("stars", (1.0 - day) * (1.0 - fog_amount))
	sky_mat.set_shader_parameter("clouds", lerpf(0.28, 0.38, day) + fog_amount * 0.45)
	var lit := Color(0.09, 0.1, 0.13).lerp(Color(0.97, 0.96, 0.95).lerp(Color(1.0, 0.62, 0.42), dusk), day)   # moonlit at night
	sky_mat.set_shader_parameter("cloud_lit", lit)
	sky_mat.set_shader_parameter("cloud_dark", Color(0.015, 0.018, 0.025).lerp(Color(0.5, 0.53, 0.6).lerp(Color(0.45, 0.32, 0.36), dusk), day))
	Building.window_light(day)
	env.adjustment_saturation = lerpf(1.0, 1.1, day)   # colour in the day; night stays as it was
	env.adjustment_contrast = lerpf(1.0, 1.06, day)     # (more contrast at night would hide what's in the dark)
	sky_mat.set_shader_parameter("moon", 1.0 if day < 0.05 else 0.0)
	if storm > 0.0:
		_stormy(day, fog_amount, fog_c, zen, hor, lit)
	if ground_mat:
		ground_mat.set_shader_parameter("wet", wet)
	if map == "cinder":
		# Cinder Gap: smoke from the burning seam hangs over the valley, brown-grey by day
		env.fog_light_color = env.fog_light_color.lerp(Color(0.44, 0.39, 0.33).lerp(Color(0.05, 0.045, 0.04), 1.0 - day), 0.5)
		env.fog_density *= 1.4
		env.volumetric_fog_density *= 1.3
		env.adjustment_saturation *= 0.86
	if night_vision:
		# the goggles amplify what little light there is: the green screen tint comes from the HUD
		env.ambient_light_color = Color(0.8, 0.85, 0.8)
		env.ambient_light_energy = maxf(env.ambient_light_energy, 0.6)
		env.fog_density *= 0.35
		env.volumetric_fog_density *= 0.3
		env.fog_light_color = Color(0.06, 0.08, 0.06)
	# down in the Deep Line: no sun, no moon, no sky, nearly no light at all but your own (the goggles help
	# a little: there's hardly any light down there for them to amplify)
	env.fog_height = (7.0 + (Terrain.CINDER_LIFT if map == "cinder" else 0.0)) if dark_k < 0.5 else DEEP_Y - 30.0   # (the valley's low-lying fog would fill the tunnels)
	if map == "cinder" and below > 0.0 and dark_k < 0.5:   # (from the rim the gorge is full of mist; climb down into it and you can see)
		env.fog_height = lerpf(env.fog_height, Terrain.WATER + 3.0, below)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG if dark_k < 0.5 else Environment.REFLECTION_SOURCE_DISABLED
	if dark_k > 0.0:
		var k := dark_k
		env.ambient_light_energy = lerpf(env.ambient_light_energy, 0.17 if night_vision else dark_floor, k)
		if not night_vision:
			env.ambient_light_color = env.ambient_light_color.lerp(Color(0.45, 0.5, 0.62), k)
		sun.light_energy *= 1.0 - k
		env.fog_light_color = env.fog_light_color.lerp(Color(0.003, 0.003, 0.004), k)
		env.fog_density = lerpf(env.fog_density, 0.025, k)
		env.fog_height_density = lerpf(env.fog_height_density, 0.0, k)
		env.volumetric_fog_density = lerpf(env.volumetric_fog_density, 0.018, k)
		env.volumetric_fog_albedo = env.volumetric_fog_albedo.lerp(Color(0.6, 0.6, 0.6), k)
		env.adjustment_saturation = lerpf(env.adjustment_saturation, 1.0, k)
	if thermal:
		_thermal_light()


## What the thermal sees of the cold things: shapes, in a flat grey light, the same at noon, at midnight, in fog and
## down the mine. The colours come from heat.gd.
func _thermal_light() -> void:
	sun.light_color = Color.WHITE
	sun.light_energy = 0.12 * (1.0 - dark_k)
	env.ambient_light_color = Color(0.85, 0.85, 0.85)
	env.ambient_light_energy = 0.5
	env.fog_light_color = Color(0.01, 0.012, 0.016)
	env.fog_density = 0.006
	env.fog_height_density = 0.0
	env.volumetric_fog_density = 0.0
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.0
	sky_mat.set_shader_parameter("zenith", Color(0.002, 0.003, 0.006))
	sky_mat.set_shader_parameter("horizon", Color(0.006, 0.008, 0.012))
	sky_mat.set_shader_parameter("stars", 0.0)
	sky_mat.set_shader_parameter("moon", 0.0)
	sky_mat.set_shader_parameter("clouds", 0.0)


## A storm over the top of set_time's sky: clouds close in and hide the stars and the moon, the day goes
## grey and a little darker, and rain hazes the distance. Nights stay as easy to see in as ever (the
## moon's light goes, but the rain's glow makes up for it), and the lightning brightens it all.
func _stormy(day: float, fog_amount: float, fog_c: Color, zen: Color, hor: Color, lit: Color) -> void:
	var st := storm
	var grey := Color(0.012, 0.014, 0.019).lerp(Color(0.3, 0.33, 0.37), day)
	sun.light_energy *= 1.0 - st * lerpf(0.35, 0.6, day)
	env.ambient_light_energy = env.ambient_light_energy * (1.0 - st * 0.22 * day) + st * 0.02 * (1.0 - day)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.5, 0.55, 0.62).lerp(Color(0.26, 0.3, 0.42), 1.0 - day), st * 0.5)
	var fc := fog_c.lerp(grey, st * 0.75)
	env.fog_light_color = fc
	env.fog_density += st * 0.0045
	env.volumetric_fog_density += st * 0.004
	env.volumetric_fog_albedo = fc.lightened(0.25)
	sky_mat.set_shader_parameter("zenith", zen.lerp(grey * 0.8, st * 0.8))
	sky_mat.set_shader_parameter("horizon", hor.lerp(grey, st * 0.8))
	sky_mat.set_shader_parameter("stars", (1.0 - day) * (1.0 - fog_amount) * (1.0 - st))
	sky_mat.set_shader_parameter("clouds", lerpf(0.28, 0.38, day) + fog_amount * 0.45 + st * 0.75)
	sky_mat.set_shader_parameter("cloud_lit", lit.lerp(Color(0.05, 0.055, 0.07).lerp(Color(0.52, 0.55, 0.6), day), st * 0.8))
	var dark: Color = sky_mat.get_shader_parameter("cloud_dark")
	sky_mat.set_shader_parameter("cloud_dark", dark.lerp(Color(0.008, 0.009, 0.012).lerp(Color(0.2, 0.22, 0.26), day), st * 0.85))
	env.adjustment_saturation = lerpf(1.0, 1.1, day) * (1.0 - st * 0.12 * day)


# ------------------------------------------------------------ town
func _face_yaw(dir: Vector3) -> float:
	return atan2(dir.x, dir.z)


func _add_building(kind: String, pos: Vector3, facing: Vector3, w: float, d: float, h: float, o: Dictionary) -> Building:
	var b := Building.new()
	b.setup(buildings.size(), kind, w, d, h, o)
	add_child(b)
	b.global_position = Vector3(pos.x, terrain.sample(pos.x, pos.z), pos.z)
	b.rotation.y = _face_yaw(facing)
	# the floor goes on the highest bit of ground under it (the station house stands where the yard starts to climb to
	# the track: on some valleys the earth came 14 cm up through its porch)
	var top := b.global_position.y
	var front := d * 0.5 + (2.0 if o.get("porch", false) else 0.0)
	for i in range(int(w) + 1):
		for j in range(int(d * 0.5 + front) + 1):
			var g := b.to_global(Vector3(minf(-w * 0.5 + i, w * 0.5), 0, minf(-d * 0.5 + j, front)))
			top = maxf(top, terrain.sample(g.x, g.z))
	b.global_position.y = minf(top, b.global_position.y + 0.3)
	b.build()
	buildings.append(b)
	return b


func _town() -> void:
	var tv := -150.0
	var su := terrain.river_u(tv) + 60.0
	var along := _uv(0.0, 1.0).normalized()
	var across := _uv(1.0, 0.0).normalized()
	var left := func(v: float) -> Vector3: return _uv(su - 11.5, tv + v)
	var right := func(v: float) -> Vector3: return _uv(su + 11.5, tv + v)
	var mae := _add_building("store", left.call(-20.0), across, 12.0, 9.0, 3.4,
		{"sign": "TOLLIVER'S TRADING POST", "door_x": 0.0, "front_windows": [-3.6, 3.6], "back_windows": [-2.5, 2.5],
		"side_windows": [0.0], "porch": true, "wall": Color(0.4, 0.27, 0.16),
		"street_sign": ["FOOD & SUPPLIES", "MAE BUYS FURS & HIDES"], "street_color": Color(0.55, 0.9, 0.45)})
	var hank := _add_building("gunshop", left.call(2.0), across, 9.0, 8.0, 3.2,
		{"sign": "PRUITT GUNS & TACKLE", "door_x": 0.0, "front_windows": [-2.6, 2.6], "back_windows": [],
		"side_windows": [0.0], "porch": true, "wall": Color(0.3, 0.26, 0.22), "light_color": Color(1.0, 0.85, 0.65),
		"street_sign": ["GUNS & AMMO", "MOLOTOVS  ·  GOGGLES"], "street_color": Color(0.95, 0.4, 0.3)})
	var office := _add_building("office", left.call(22.0), across, 9.0, 7.0, 3.0,
		{"sign": "SHERIFF", "door_x": 0.0, "front_windows": [-2.6, 2.6], "porch": true, "wall": Color(0.42, 0.36, 0.3)})
	var house_a := _add_building("house", right.call(-14.0), -across, 8.0, 7.0, 2.9,
		{"sign": "BOARDING HOUSE", "door_x": -1.8, "front_windows": [1.6], "porch": true, "shadows": true,
		"wall": Color(0.38, 0.3, 0.24)})
	var house_b := _add_building("house", right.call(12.0), -across, 7.5, 6.5, 2.8,
		{"door_x": 1.6, "front_windows": [-1.5], "porch": true, "wall": Color(0.34, 0.25, 0.2)})
	town_spawn = office.to_global(Vector3(0, 0.2, office.d * 0.5 + 4.0))
	town_spawn.y = terrain.sample(town_spawn.x, town_spawn.z) + 0.3
	# places in front of and inside the two shops (screenshots and tests)
	for sh in [["gunshop", hank], ["store", mae]]:
		var b: Building = sh[1]
		locations[str(sh[0]) + "_street"] = b.to_global(Vector3(-b.w * 0.15, 0.0, b.d * 0.5 + 9.0))
		locations[str(sh[0]) + "_front"] = b.to_global(Vector3(0.0, 2.0, b.d * 0.5))
		locations[str(sh[0]) + "_inside"] = b.to_global(Vector3(-0.8, 0.0, b.d * 0.5 - 0.8))
		locations[str(sh[0]) + "_wall"] = b.to_global(Vector3(0.0, 1.3, -b.d * 0.5))
	_spawn_npc("mae", mae.npc_world(), mae.global_rotation.y)
	_spawn_npc("hank", hank.npc_world(), hank.global_rotation.y)
	_spawn_npc("sheriff", office.npc_world(), office.global_rotation.y)
	# Granny Nell sells herbs on the porch of the little house across the street
	_spawn_npc("nell", house_b.to_global(Vector3(-1.4, 0.0, house_b.d * 0.5 + 1.0)), house_b.global_rotation.y)
	locations["nell_face"] = house_b.to_global(Vector3(-1.4, 1.35, house_b.d * 0.5 + 1.0))   # screenshots
	locations["nell_view"] = house_b.to_global(Vector3(-0.5, 0.0, house_b.d * 0.5 + 4.6))
	# street lamps
	for i in range(8):
		var v := -36.0 + i * 10.5
		var p := _uv(su + (6.0 if i % 2 == 0 else -6.0), tv + v)
		p.y = terrain.sample(p.x, p.z)
		_lamp(p)
	# fire barrel in the middle of the street
	var fp := _uv(su + 2.5, tv - 4.0)
	fp.y = terrain.sample(fp.x, fp.z)
	var barrel := Node3D.new()
	add_child(barrel)
	barrel.global_position = fp
	Mats.cyl(barrel, 0.32, 0.32, 0.9, Vector3(0, 0.45, 0), Mats.solid(Color(0.25, 0.12, 0.07), 0.8, 0.6))
	town_fire = Mats.fire(barrel, 0.9, true)
	town_fire.position = Vector3(0, 0.95, 0)
	Sfx.attach_loop("fire", barrel, -8.0, 18.0)
	locations["town_fire"] = fp
	# rusted trucks and a water tower for silhouette
	for k in range(3):
		var tp := _uv(su + (3.5 if k % 2 == 0 else -3.5), tv - 30.0 + k * 24.0)
		tp.y = terrain.sample(tp.x, tp.z)
		var truck := Node3D.new()
		add_child(truck)
		truck.global_position = tp
		truck.rotation.y = _face_yaw(along) + (0.1 if k % 2 == 0 else PI + 0.1)
		# faded paint of the fifties: oxblood, forest green, dusty blue, cream, brown
		_old_truck(truck, [Color(0.3, 0.12, 0.1), Color(0.14, 0.22, 0.15), Color(0.17, 0.24, 0.3), Color(0.38, 0.34, 0.25), Color(0.25, 0.17, 0.11)][mini(int(rng.randf() * 5.0), 4)])
		var tb := StaticBody3D.new()
		tb.collision_layer = GameData.L_WORLD
		truck.add_child(tb)
		var tcs := CollisionShape3D.new()
		var tbs := BoxShape3D.new()
		tbs.size = Vector3(1.9, 1.9, 4.6)
		tcs.shape = tbs
		tcs.position = Vector3(0, 0.95, 0)
		tb.add_child(tcs)
	var wt := _uv(su + 24.0, tv + 30.0)
	wt.y = terrain.sample(wt.x, wt.z)
	var tower := Node3D.new()
	add_child(tower)
	tower.global_position = wt
	var iron := Mats.solid(Color(0.22, 0.2, 0.19), 0.8, 0.5)
	for lx: float in [-1.6, 1.6]:
		for lz: float in [-1.6, 1.6]:
			Mats.cyl(tower, 0.12, 0.15, 9.0, Vector3(lx, 4.5, lz), iron)
	Mats.cyl(tower, 2.6, 2.6, 3.6, Vector3(0, 10.8, 0), Mats.wood(Color(0.3, 0.22, 0.16)))
	Mats.cyl(tower, 0.0, 2.9, 1.4, Vector3(0, 13.3, 0), Mats.solid(Color(0.16, 0.12, 0.1)))
	var lbl := Label3D.new()
	lbl.text = "HOLLOW CREEK"
	lbl.font_size = 96
	lbl.pixel_size = 0.012
	lbl.modulate = Color(0.85, 0.8, 0.7)
	lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lbl.position = Vector3(0, 10.8, 0)
	tower.add_child(lbl)
	# footbridge over the river
	var bv := tv + 28.0
	var a := _uv(terrain.river_u(bv) + 10.0, bv)
	var bb := _uv(terrain.river_u(bv) - 10.0, bv)
	a.y = terrain.sample(a.x, a.z)
	bb.y = terrain.sample(bb.x, bb.z)
	var bridge := StaticBody3D.new()
	bridge.collision_layer = GameData.L_WORLD
	add_child(bridge)
	var mid := (a + bb) * 0.5
	mid.y = _bridge_deck_top - 0.1   # planned with the ground graded to meet it (see _plan_bridge)
	bridge.global_position = mid
	bridge.rotation.y = _face_yaw(bb - a)
	var len := a.distance_to(bb) + 2.0
	Mats.box(bridge, Vector3(2.4, 0.2, len), Vector3.ZERO, Mats.wood(Color(0.33, 0.24, 0.16)))
	for sx: float in [-1.15, 1.15]:
		Mats.box(bridge, Vector3(0.1, 0.9, len), Vector3(sx, 0.5, 0), Mats.wood(Color(0.28, 0.2, 0.14)))
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(2.4, 0.2, len)
	bcs.shape = bbs
	bridge.add_child(bcs)
	for sx: float in [-1.15, 1.15]:
		var rcs := CollisionShape3D.new()
		var rbs := BoxShape3D.new()
		rbs.size = Vector3(0.1, 0.9, len)
		rcs.shape = rbs
		rcs.position = Vector3(sx, 0.5, 0)
		bridge.add_child(rcs)
	# A ramp at each end, from the deck straight down (or up) to the real ground on that bank. The banks
	# aren't the same height and the deck is level with the higher one, so each ramp is fitted to its own
	# bank. (They used to be fixed and tilted the wrong way: the deck ended in a step nobody could climb.)
	var span := (bb - a)
	span.y = 0.0
	span = span.normalized()
	for e: float in [-1.0, 1.0]:
		var run := 3.5
		var rise := 0.0
		for i in range(3):   # a steeper bank needs a longer ramp, which lands on different ground
			var outer := mid + span * e * (len * 0.5 + run)
			rise = terrain.sample(outer.x, outer.z) + 0.03 - (mid.y + 0.1)
			run = clampf(absf(rise) / tan(deg_to_rad(26.0)), 3.5, 9.0)
		var slope := atan2(rise, run)
		var ramp_len := sqrt(run * run + rise * rise) + 0.4
		var rot := Vector3(-e * slope, 0.0, 0.0)
		var normal := Basis.from_euler(rot) * Vector3.UP
		# centre of the ramp's top surface, then half its thickness down
		var top := Vector3(0.0, 0.1 + rise * 0.5, e * (len * 0.5 + run * 0.5))
		var ramp := CollisionShape3D.new()
		var rb := BoxShape3D.new()
		rb.size = Vector3(2.4, 0.2, ramp_len)
		ramp.shape = rb
		ramp.position = top - normal * 0.1
		ramp.rotation = rot
		bridge.add_child(ramp)
		Mats.box(bridge, Vector3(2.4, 0.2, ramp_len), ramp.position, Mats.wood(Color(0.33, 0.24, 0.16)), ramp.rotation)
	locations["bridge_a"] = mid + span * -(len * 0.5 + 6.0)   # just off each end, on the ground (for tests)
	locations["bridge_b"] = mid + span * (len * 0.5 + 6.0)


## A rusted-out pickup from the fifties, nose to +Z.
func _old_truck(truck: Node3D, c: Color) -> void:
	var b = PROPS.Batch.new()
	var paint: Material = PROPS._rust(c)
	var iron: Material = PROPS._rust(Color(0.07, 0.065, 0.06))
	var chrome := Mats.solid(Color(0.42, 0.4, 0.37), 0.45, 0.7)
	var glass := Mats.solid(Color(0.035, 0.045, 0.05), 0.12, 0.3)
	var rubber := Mats.solid(Color(0.035, 0.035, 0.035), 0.95)
	var bed := Mats.wood(Color(0.27, 0.22, 0.17))
	var across := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))      # a side view, drawn (forward, up)
	b.box(iron, Vector3(0.85, 0.14, 4.2), Vector3(0, 0.52, 0))
	# cab, seen from the side
	b.add(paint, PROPS._extrude(PackedVector2Array([Vector2(-0.42, 0.62), Vector2(0.78, 0.62), Vector2(0.78, 1.2), Vector2(0.5, 1.74),
		Vector2(0.34, 1.84), Vector2(-0.28, 1.86), Vector2(-0.42, 1.76)]), 0.76, -0.76, 40.0), Transform3D(across, Vector3.ZERO))
	for s: float in [-1.0, 1.0]:
		b.add(glass, PROPS._extrude(PackedVector2Array([Vector2(-0.26, 1.26), Vector2(0.62, 1.26), Vector2(0.4, 1.68), Vector2(-0.26, 1.7)]), 0.006, -0.006),
			Transform3D(across, Vector3(s * 0.762, 0, 0)))
		b.box(paint, Vector3(0.02, 0.5, 0.03), Vector3(s * 0.765, 1.48, 0.12))
		b.box(chrome, Vector3(0.03, 0.03, 0.12), Vector3(s * 0.775, 1.12, -0.2))
		b.box(iron, Vector3(0.22, 0.04, 1.3), Vector3(s * 0.86, 0.5, 0.2))      # running board
	b.box(glass, Vector3(1.32, 0.46, 0.02), Vector3(0, 1.46, 0.655), Vector3(-0.478, 0, 0))
	b.box(glass, Vector3(1.0, 0.32, 0.02), Vector3(0, 1.5, -0.425))
	# bonnet, grille, lamps
	b.add(paint, PROPS._extrude(PackedVector2Array([Vector2(-0.56, 0.62), Vector2(0.56, 0.62), Vector2(0.58, 0.98), Vector2(0.44, 1.16), Vector2(0.2, 1.22),
		Vector2(-0.2, 1.22), Vector2(-0.44, 1.16), Vector2(-0.58, 0.98)]), 2.05, 0.7, 50.0), Transform3D())
	b.box(iron, Vector3(0.78, 0.4, 0.03), Vector3(0, 0.86, 2.06))
	for i in range(5):
		b.box(chrome, Vector3(0.74, 0.022, 0.03), Vector3(0, 0.71 + i * 0.078, 2.08))
	for s: float in [-1.0, 1.0]:
		b.cyl(chrome, 0.13, 0.13, 0.1, Vector3(s * 0.7, 0.94, 2.0), Vector3(PI * 0.5, 0, 0), 14)
		b.cyl(Mats.solid(Color(0.5, 0.5, 0.45), 0.15, 0.1), 0.11, 0.11, 0.02, Vector3(s * 0.7, 0.94, 2.055), Vector3(PI * 0.5, 0, 0), 14)
	b.box(chrome, Vector3(1.8, 0.15, 0.06), Vector3(0, 0.5, 2.24))
	b.box(iron, Vector3(1.6, 0.13, 0.06), Vector3(0, 0.5, -2.26))
	# bed: a plank floor between tin sides
	b.box(bed, Vector3(1.4, 0.06, 1.8), Vector3(0, 0.76, -1.36))
	for s: float in [-1.0, 1.0]:
		b.box(paint, Vector3(0.05, 0.46, 1.84), Vector3(s * 0.72, 0.94, -1.36))
		b.box(paint, Vector3(0.12, 0.04, 1.84), Vector3(s * 0.74, 1.18, -1.36))
	b.box(paint, Vector3(1.44, 0.44, 0.05), Vector3(0, 0.94, -0.46))
	b.box(paint, Vector3(1.44, 0.44, 0.05), Vector3(0, 0.94, -2.26))
	# wheels under round wings
	var arch := PackedVector2Array()
	for i in range(9):
		arch.append(Vector2(cos(PI * i / 8.0), sin(PI * i / 8.0) * 0.96) * 0.54)
	for i in range(9):
		arch.append(Vector2(cos(PI - PI * i / 8.0), sin(PI - PI * i / 8.0) * 0.96) * 0.48)
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.4, 1.5]:
			b.add(paint, PROPS._extrude(arch, 0.17, -0.17, 50.0), Transform3D(across, Vector3(s * 0.78, 0.4, z)))
			b.cyl(rubber, 0.38, 0.38, 0.2, Vector3(s * 0.8, 0.38, z), Vector3(0, 0, PI * 0.5), 18)
			b.cyl(rubber, 0.33, 0.33, 0.24, Vector3(s * 0.8, 0.38, z), Vector3(0, 0, PI * 0.5), 18)
			b.cyl(iron, 0.2, 0.2, 0.25, Vector3(s * 0.8, 0.38, z), Vector3(0, 0, PI * 0.5), 14)
			b.cyl(chrome, 0.09, 0.09, 0.27, Vector3(s * 0.8, 0.38, z), Vector3(0, 0, PI * 0.5), 12)
	b.bake(truck, "Truck")


func _lamp(p: Vector3) -> void:
	var lamp := Node3D.new()
	add_child(lamp)
	lamp.global_position = p
	Mats.cyl(lamp, 0.07, 0.1, 5.0, Vector3(0, 2.5, 0), Mats.solid(Color(0.15, 0.15, 0.15), 0.6, 0.7))
	Mats.box(lamp, Vector3(0.9, 0.06, 0.08), Vector3(0.4, 4.9, 0), Mats.solid(Color(0.15, 0.15, 0.15), 0.6, 0.7))
	var bulb := Mats.ball(lamp, 0.16, Vector3(0.8, 4.75, 0), Mats.glow(Color(1.0, 0.78, 0.45), 4.0))
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.74, 0.45)
	l.light_energy = 2.2
	l.omni_range = 15.0
	l.omni_attenuation = 1.3
	l.light_volumetric_fog_energy = 1.2
	l.position = Vector3(0.8, 4.6, 0)
	lamp.add_child(l)
	var sb := StaticBody3D.new()
	sb.collision_layer = GameData.L_WORLD
	lamp.add_child(sb)
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.12
	cy.height = 5.0
	cs.shape = cy
	cs.position = Vector3(0, 2.5, 0)
	sb.add_child(cs)


func _spawn_npc(id: String, pos: Vector3, yaw: float) -> void:
	var n := Npc.new()
	add_child(n)
	n.global_position = Vector3(pos.x, terrain.sample(pos.x, pos.z) + 0.02, pos.z)
	n.rotation.y = yaw + PI
	n.setup(id)
	npcs[id] = n
	npc_places["home_" + id] = [n.global_position, n.rotation.y]


## Put a story NPC somewhere ("" hides them; "seat" puts them in the train's coach; "home" = where they started).
func place_npc(id: String, place: String) -> void:
	var n: Npc = npcs.get(id)
	if n == null:
		return
	var was := str(n.get_meta("place", "-"))
	if n.escort and not n.escort.done and place != was:
		if place != "" and ESCORT.leads(id, str(ESCORT.WHO[id][0][0]), place):
			n.escort.key = place      # (on their way with you already: only where to has changed)
			n.set_meta("place", place)
			return
		n.escort = null
	if place == "":
		n.visible = false
		n.process_mode = Node.PROCESS_MODE_DISABLED
		n.set_meta("place", "")
		return
	n.process_mode = Node.PROCESS_MODE_INHERIT
	if was == place:
		return
	n.visible = true
	n.set_meta("place", place)
	if ESCORT.leads(id, was, place) or (place == "lead_wade" and was != "fire_wade"):
		if was == "-" or was == "":   # (a loaded game: they wait where you left them)
			n.move_to(npc_places[place][0], float(npc_places[place][1]))
		n.escort = ESCORT.new()
		n.escort.setup(n, self, place)
		return
	if place == "seat" and not train_seats.is_empty():
		var i := 0
		for other in npcs:
			if other == id:
				break
			if str((npcs[other] as Npc).get_meta("place", "")) == "seat":
				i += 1
		var seat: Node3D = train_seats[i % train_seats.size()]
		n.reparent(seat, false)
		n.transform = Transform3D(Basis(), Vector3(0.0, 0.0, 0.55 * float(i / train_seats.size())))
		n.move_to(n.global_position, n.global_rotation.y)
		return
	if n.get_parent() != self:
		n.reparent(self, false)
	var key := ("home_" + id) if place == "home" or not npc_places.has(place) else place
	if not npc_places.has(key):
		return
	var pl: Array = npc_places[key]
	n.move_to(pl[0], float(pl[1]))


## A place for an NPC that looks toward `look_at`.
func _npc_place(name: String, pos: Vector3, look_at: Vector3) -> void:
	var d := look_at - pos
	npc_places[name] = [Vector3(pos.x, pos.y, pos.z), atan2(-d.x, -d.z)]


func _story_npcs() -> void:
	# rescued people gather round the fire barrel in town
	var fire: Vector3 = locations["town_fire"]
	var town_ids := ["jo", "maya", "ben", "leo", "ruth", "dell"]
	for i in range(town_ids.size()):
		var a := TAU * float(i) / town_ids.size() + 0.4
		var p := fire + Vector3(cos(a), 0, sin(a)) * 3.4
		p.y = terrain.sample(p.x, p.z) + 0.02
		_npc_place("town_" + town_ids[i], p, fire)
	# everyone waits on the station platform at the end
	var st_ids := ["sheriff", "mae", "hank", "silas", "jo", "earl", "maya", "ben", "leo", "ruth", "dell"]
	var mid_s := park_s - 28.0
	var side := track_side(mid_s)
	var along := track_dir(mid_s)
	var plat := track_at(mid_s) + side * 4.4
	var top := track_at(mid_s).y - Terrain.RAIL_TOP + 0.92
	for i in range(st_ids.size()):
		var p := plat + along * (float(i) * 2.3 - 11.5) + side * (0.7 if i % 2 == 0 and i != 2 else -0.4)   # (Hank would stand in the bench)
		p.y = top
		_npc_place("st_" + st_ids[i], p, p - side)
	# the hikers by the mine door once the knockers let them out
	var m: Vector3 = locations["mine"]
	var out := (_uv(1.0, 0.0) - _uv(0.0, 0.0)).normalized()
	var lat := Vector3.UP.cross(out).normalized()
	var k := 0
	for hid: String in ["maya", "ben", "leo"]:
		var p := m + out * 5.6 + lat * (float(k) - 1.0) * 1.6
		p.y = terrain.sample(p.x, p.z) + 0.02
		_npc_place("mine_" + hid, p, p + out)
		k += 1
	for id in Story.NPCS:
		if not npcs.has(id) and not Story.NPCS[id].has("gap"):   # (Cinder Gap's own people are never here)
			_spawn_npc(str(id), town_center, 0.0)
			place_npc(str(id), "")


# ------------------------------------------------------------ cabins, Silas, camp, beacons
func _cabins() -> void:
	for i in range(_cabin_spots.size()):
		var c: Vector3 = _cabin_spots[i]
		var to_valley := (town_center - c)
		to_valley.y = 0.0
		var facing := to_valley.normalized().rotated(Vector3.UP, rng.randf_range(-0.8, 0.8))
		_add_building("cabin", c, facing, 7.0, 6.0, 2.8,
			{"door_x": -1.3 if i % 2 == 0 else 1.3, "front_windows": [1.6 if i % 2 == 0 else -1.6],
			"porch": i % 3 != 2, "shadows": true, "wall": Color(0.34, 0.22, 0.14).darkened(rng.randf() * 0.2)})


func _silas() -> void:
	var s: Vector3 = locations["silas"]
	var facing: Vector3 = locations["bridge"] - s
	facing.y = 0.0
	var b := _add_building("shack", s, facing.normalized(), 6.0, 5.0, 2.6,
		{"door_x": 0.0, "front_windows": [1.8], "back_windows": [], "side_windows": [0.0], "porch": true,
		"wall": Color(0.27, 0.2, 0.14), "roof": Color(0.13, 0.11, 0.1), "light_color": Color(1.0, 0.6, 0.3)})
	_spawn_npc("silas", b.npc_world(), b.global_rotation.y)
	# drying rack of pelts
	var rack := Node3D.new()
	add_child(rack)
	rack.global_position = b.to_global(Vector3(-3.8, 0, 2.0))
	for k in range(3):
		Mats.box(rack, Vector3(0.6, 0.9, 0.04), Vector3(k * 0.7, 1.2, 0), Mats.solid(Color(0.45, 0.32, 0.2)))
	Mats.cyl(rack, 0.03, 0.03, 2.3, Vector3(0.7, 1.7, 0), Mats.solid(Color(0.3, 0.2, 0.12)), Vector3(0, 0, PI * 0.5))


## Granny Nell's cabin: dark and mossy, a deer skull over the door, herbs drying under the porch roof, a
## cauldron glowing green in the yard, and inside, hanging on the back wall, the white doe skin she puts on
## to run as the Hollow Witch (taken in the side quest).
func _nell_cabin() -> void:
	var c: Vector3 = locations["nell_cabin"]
	var facing: Vector3 = locations["nell_bend"] - c   # the porch looks down the trail
	facing.y = 0.0
	var b := _add_building("shack", c, facing.normalized(), 6.0, 5.0, 2.5,
		{"door_x": -1.2, "front_windows": [1.4], "back_windows": [], "side_windows": [0.0], "porch": true, "shadows": true,
		"wall": Color(0.2, 0.17, 0.13), "roof": Color(0.13, 0.15, 0.11), "light_color": Color(0.72, 1.0, 0.58), "light_energy": 1.0})
	nell_cabin = b
	var deco := Node3D.new()
	b.add_child(deco)
	var hw := b.w * 0.5
	var hd := b.d * 0.5
	var bone := Mats.solid(Color(0.86, 0.83, 0.74), 0.8)
	var twine := Mats.solid(Color(0.4, 0.33, 0.22))
	# a deer skull and antlers over the door
	var dx := float(b.opts["door_x"])
	var top := Building.DOOR_H + 0.28
	Mats.ball(deco, 0.1, Vector3(dx, top, hd + 0.14), bone, Vector3(0.8, 0.75, 1.3), 10)
	for sx: float in [-1.0, 1.0]:
		Mats.cyl(deco, 0.01, 0.02, 0.38, Vector3(dx + sx * 0.13, top + 0.17, hd + 0.12), bone, Vector3(0, 0, -sx * 0.7), 6)
		Mats.cyl(deco, 0.006, 0.012, 0.16, Vector3(dx + sx * 0.2, top + 0.3, hd + 0.12), bone, Vector3(0, 0, sx * 0.3), 5)
	# herbs drying under the porch roof, and more from the ceiling inside
	var herbs := [Color(0.3, 0.4, 0.2), Color(0.42, 0.36, 0.22), Color(0.45, 0.38, 0.55), Color(0.35, 0.45, 0.25), Color(0.5, 0.42, 0.2)]
	for i in range(5):
		var hp := Vector3(-hw + 0.9 + i * (b.w - 1.8) / 4.0, b.h - 0.62, hd + 1.55)
		Mats.cyl(deco, 0.004, 0.004, 0.26, hp + Vector3(0, 0.3, 0), twine, Vector3.ZERO, 4)
		Mats.cyl(deco, 0.015, 0.065, 0.32, hp, Mats.solid(herbs[i]), Vector3(0, 0, 0.05 * (i - 2)), 6)
	for i in range(4):
		var ip := Vector3(-1.5 + i * 1.0, b.h - 0.45, -0.3 + (i % 2) * 0.6)
		Mats.cyl(deco, 0.015, 0.06, 0.28, ip, Mats.solid(herbs[(i + 2) % herbs.size()]), Vector3.ZERO, 6)
	# a broom by the door
	var bx := dx - Building.DOOR_W * 0.5 - 0.35
	Mats.cyl(deco, 0.018, 0.018, 1.35, Vector3(bx, 0.75, hd + 0.2), Mats.wood(Color(0.45, 0.33, 0.2)), Vector3(0.18, 0, 0.0), 6)
	Mats.cyl(deco, 0.05, 0.13, 0.4, Vector3(bx, 0.2, hd + 0.33), Mats.solid(Color(0.6, 0.5, 0.3)), Vector3(0.18, 0, 0.0), 8)
	# jars on a shelf over the workbench, one glowing
	var shelf_x := hw - 0.22
	Mats.box(deco, Vector3(0.3, 0.04, 1.4), Vector3(shelf_x, 1.55, b.d * 0.15), Mats.wood(Color(0.3, 0.2, 0.12)))
	var jar_cols := [Color(0.3, 0.45, 0.35), Color(0.55, 0.4, 0.2), Color(0.35, 0.3, 0.45), Color(0.5, 0.2, 0.15)]
	for j in range(5):
		var jm: Material = Mats.glow(Color(0.45, 1.0, 0.4), 1.5) if j == 2 else Mats.solid(jar_cols[j % jar_cols.size()], 0.2, 0.1)
		Mats.cyl(deco, 0.06, 0.07, 0.2 + (j % 2) * 0.06, Vector3(shelf_x, 1.68 + (j % 2) * 0.03, b.d * 0.15 - 0.55 + j * 0.27), jm, Vector3.ZERO, 8)
	# the cauldron in the yard, off to one side of the porch, on a ring of stones, with something green in it
	var cp := Vector3(hw + 0.9, 0.0, hd + 2.4)
	var iron := Mats.solid(Color(0.07, 0.07, 0.07), 0.5, 0.6)
	for k in range(8):
		var a := TAU * float(k) / 8.0
		Mats.ball(deco, 0.13, cp + Vector3(cos(a) * 0.62, 0.05, sin(a) * 0.62), Mats.solid(Color(0.3, 0.3, 0.28)), Vector3(1, 0.6, 1), 6)
	var ember := Mats.glow(Color(1.0, 0.35, 0.08), 1.1)
	for k in range(5):
		var a := TAU * float(k) / 5.0 + 0.4
		Mats.ball(deco, 0.06, cp + Vector3(cos(a) * 0.22, 0.03, sin(a) * 0.22), ember, Vector3(1.3, 0.5, 1.0), 6)
	Mats.ball(deco, 0.4, cp + Vector3(0, 0.45, 0), iron, Vector3(1.0, 0.85, 1.0), 14)
	Mats.cyl(deco, 0.36, 0.36, 0.05, cp + Vector3(0, 0.76, 0), iron, Vector3.ZERO, 14)
	Mats.cyl(deco, 0.33, 0.33, 0.02, cp + Vector3(0, 0.75, 0), Mats.glow(Color(0.35, 0.9, 0.25), 1.3), Vector3.ZERO, 14)
	var steam := OmniLight3D.new()
	steam.light_color = Color(0.45, 1.0, 0.35)
	steam.light_energy = 0.7
	steam.omni_range = 3.5
	steam.position = cp + Vector3(0, 1.1, 0)
	deco.add_child(steam)
	# the white doe skin, stretched on a peg on the back wall (a story prop: gone once you take it)
	var skin := Node3D.new()
	b.add_child(skin)
	skin.position = Vector3(0.0, 0.0, -hd + 0.12)
	var white := Mats.solid(Color(0.9, 0.88, 0.83), 0.95).duplicate() as StandardMaterial3D   # (Mats.solid is shared)
	white.emission_enabled = true
	white.emission = Color(0.7, 0.75, 0.8)
	white.emission_energy_multiplier = 0.12
	var hoof := Mats.solid(Color(0.12, 0.1, 0.09), 0.6)
	Mats.cyl(skin, 0.02, 0.02, 0.16, Vector3(0, 2.32, 0.06), Mats.wood(Color(0.25, 0.16, 0.1)), Vector3(PI * 0.5, 0, 0), 6)
	# a stretched hide: a long body, wider at the shoulders and hips, legs pulled out to the corners
	Mats.ball(skin, 0.3, Vector3(0, 1.4, 0.04), white, Vector3(0.78, 1.55, 0.08), 14)
	for hy: float in [1.74, 1.06]:
		Mats.ball(skin, 0.26, Vector3(0, hy, 0.045), white, Vector3(1.05, 0.5, 0.08), 12)
	for sx: float in [-1.0, 1.0]:
		var fl := Mats.ball(skin, 0.26, Vector3(sx * 0.37, 1.95, 0.04), white, Vector3(0.17, 1.0, 0.06), 8)
		fl.rotation.z = sx * 0.95
		Mats.ball(skin, 0.035, Vector3(sx * 0.57, 2.1, 0.05), hoof, Vector3(1.0, 1.3, 0.6), 6)
		var hl := Mats.ball(skin, 0.28, Vector3(sx * 0.36, 0.82, 0.04), white, Vector3(0.18, 1.0, 0.06), 8)
		hl.rotation.z = -sx * 0.8
		Mats.ball(skin, 0.035, Vector3(sx * 0.55, 0.62, 0.05), hoof, Vector3(1.0, 1.3, 0.6), 6)
	Mats.ball(skin, 0.13, Vector3(0, 2.0, 0.04), white, Vector3(0.6, 1.1, 0.08), 10)   # neck
	Mats.ball(skin, 0.1, Vector3(0, 2.17, 0.045), white, Vector3(0.75, 1.15, 0.08), 10)   # head
	for sx: float in [-1.0, 1.0]:
		var ear := Mats.ball(skin, 0.06, Vector3(sx * 0.085, 2.27, 0.05), white, Vector3(0.5, 1.3, 0.3), 6)
		ear.rotation.z = -sx * 0.5
	Mats.ball(skin, 0.06, Vector3(0, 0.7, 0.05), white, Vector3(0.7, 1.2, 0.3), 6)   # tail
	var shine := OmniLight3D.new()
	shine.light_color = Color(0.85, 0.92, 1.0)
	shine.light_energy = 0.4
	shine.omni_range = 2.4
	shine.position = Vector3(0, 1.5, 0.7)
	skin.add_child(shine)
	story_props["nell_skin"] = skin
	locations["nell_skin"] = b.to_global(Vector3(0.0, 0.0, -hd + 1.0))
	locations["nell_porch"] = b.to_global(Vector3(dx, 0.0, hd + 2.6))   # just outside the door (tests)
	locations["nell_cabin_view"] = b.to_global(Vector3(-3.5, 0.0, hd + 8.5))   # screenshots
	locations["nell_cabin_face"] = b.to_global(Vector3(0.0, 1.6, 0.0))
	locations["nell_inside_view"] = b.to_global(Vector3(-0.9, 0.0, hd - 0.7))
	locations["nell_skin_face"] = b.to_global(Vector3(0.0, 1.35, -hd + 0.12))


func _hiker_camp() -> void:
	var c: Vector3 = locations["hiker_camp"]
	var camp := Node3D.new()
	add_child(camp)
	camp.global_position = Vector3(c.x, terrain.sample(c.x, c.z), c.z)
	camp.rotation.y = rng.randf() * TAU
	var tent := Node3D.new()
	camp.add_child(tent)
	tent.position = Vector3(2.0, 0, 0)
	tent.rotation = Vector3(0, 0.4, 0.12)
	Models.tent(tent)
	for i in range(7):
		var a := TAU * i / 7.0
		Mats.ball(camp, 0.16, Vector3(cos(a) * 0.6, 0.06, sin(a) * 0.6), Mats.solid(Color(0.3, 0.3, 0.28)), Vector3(1, 0.6, 1), 6)
	Mats.box(camp, Vector3(0.4, 0.55, 0.25), Vector3(-1.4, 0.27, 1.1), Mats.solid(Color(0.2, 0.3, 0.45)), Vector3(0, 0.6, 0.3))
	Mats.cyl(camp, 0.05, 0.05, 0.25, Vector3(-0.8, 0.12, -1.3), Mats.solid(Color(0.6, 0.6, 0.6), 0.3, 0.8), Vector3(PI * 0.5, 0.3, 0))
	var claw := Mats.box(camp, Vector3(0.03, 0.02, 1.4), Vector3(2.6, 0.95, 0.6), Mats.solid(Color(0.3, 0.02, 0.02)), Vector3(0, 0.5, 0.4))
	claw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _beacons() -> void:
	for i in range(3):
		var p: Vector3 = locations["beacon_%d" % i]
		var node := Node3D.new()
		add_child(node)
		node.global_position = Vector3(p.x, terrain.sample(p.x, p.z), p.z)
		Models.signal_pile(node)
		var sb := StaticBody3D.new()
		sb.collision_layer = GameData.L_WORLD
		node.add_child(sb)
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.8
		cy.height = 2.4
		cs.shape = cy
		cs.position = Vector3(0, 1.2, 0)
		sb.add_child(cs)
		beacons.append({"pos": node.global_position, "node": node, "fire": null, "lit": false})


func light_beacon(i: int, silent: bool = false) -> void:
	var b: Dictionary = beacons[i]
	if b["lit"]:
		return
	b["lit"] = true
	var node: Node3D = b["node"]
	var f := Mats.fire(node, 2.6, true)
	f.position = Vector3(0, 1.0, 0)
	var l: OmniLight3D = f.get_meta("light")
	l.omni_range = 24.0
	l.light_energy = 3.0
	f.set_meta("base_energy", 3.0)
	b["fire"] = f
	Sfx.attach_loop("fire", node, -2.0, 40.0)
	if not silent:
		Sfx.play_at("ignite", node.global_position, 4.0, 1.0, 120.0)


# ------------------------------------------------------------ forest
func _forest() -> void:
	_lots = {}
	var chunks := {}      # thickets, by CHUNK (char_bush finds them again)
	var tree_body := StaticBody3D.new()
	tree_body.collision_layer = GameData.L_WORLD
	tree_body.collision_mask = 0
	add_child(tree_body)
	var half := Terrain.SIZE * 0.5 - 4.0
	var clearing := FastNoiseLite.new()
	clearing.seed = int(rng.seed % 100000) + 7
	clearing.frequency = 0.012
	var cell := 6.2
	var steps := int(Terrain.SIZE / cell)
	var autumn := [Color(0.16, 0.22, 0.07), Color(0.14, 0.2, 0.06), Color(0.52, 0.42, 0.09),
		Color(0.58, 0.27, 0.06), Color(0.44, 0.1, 0.05), Color(0.3, 0.2, 0.08)]
	var autumn_w := [0.28, 0.17, 0.2, 0.17, 0.12, 0.06]
	for gj in range(steps):
		for gi in range(steps):
			var x := -half + (gi + rng.randf()) * cell
			var z := -half + (gj + rng.randf()) * cell
			var keep := rng.randf()
			if not _clear(x, z, 2.5):
				continue
			var nrm := terrain.normal_at(x, z)
			if nrm.y < 0.6 and keep < 0.7:
				continue
			var density := 0.55 + 0.35 * clearing.get_noise_2d(x, z)
			if keep > density:
				continue
			var y := terrain.sample(x, z) - 0.25
			var r := rng.randf_range(0.2, 0.4)
			var foot := Vector3(x, y, z)
			var pick := absi(hash(Vector2i(int(x * 100.0), int(z * 100.0))))      # its shape and which way it faces (not the world's dice)
			var burnt := map == "cinder" and rng.randf() < _cinder_burn(x, z)   # (Cinder Gap: the fire's scars)
			if rng.randf() < 0.5:
				# conifer: hemlock / pine
				var h := rng.randf_range(9.0, 17.0)
				_lot("trunk_pine_%d" % (pick % 2), Transform3D(_turn(pick / 7).scaled(Vector3(r, h * 1.1, r)), foot),
					Color(0.05, 0.045, 0.04) if burnt else Color(0.2, 0.14, 0.1).lightened(rng.randf() * 0.1))
				var g := Color(rng.randf_range(0.04, 0.07), rng.randf_range(0.11, 0.17), rng.randf_range(0.07, 0.1))
				if burnt:
					g = Color(0.06, 0.055, 0.05)   # a burnt pine: a black spike with a few charred tufts
				var size := rng.randf_range(0.8, 1.15) * (0.45 if burnt else 1.0)
				var turn := 0.0
				for k in range(2 if burnt else 4):
					turn += rng.randf() * TAU
				var broad := size * lerpf(0.86, 1.12, (h - 9.0) / 8.0) / (0.45 if burnt else 1.0)
				_lot("pine_%d" % (3 if burnt else [0, 0, 1, 2, 0][pick % 5]), Transform3D(Basis().scaled(Vector3(broad, h / WOODS.PINE_H, broad)).rotated(Vector3.UP, turn), foot), g)
			else:
				# hardwood: oak / maple / tulip poplar in autumn
				var th := rng.randf_range(5.0, 8.5)
				r *= 1.2
				_lot("trunk_oak_%d" % (pick % 2), Transform3D(_turn(pick / 7).scaled(Vector3(r, th, r)), foot),
					Color(0.06, 0.05, 0.045) if burnt else Color(0.24, 0.19, 0.15).lightened(rng.randf() * 0.1))
				var fork := foot + Vector3(0, th * 0.66, 0)
				if map == "cinder" and (burnt or rng.randf() < 0.35):
					# Cinder Gap is later in the fall: many trees already bare (and the burnt ones black): a few
					# crooked limbs reaching up instead of a crown of leaves
					var bark := Color(0.06, 0.05, 0.045) if burnt else Color(0.27, 0.24, 0.21)
					var reach := 0.0
					for k in range(4):
						var lean := Vector3(rng.randf_range(-0.7, 0.7), 1.0, rng.randf_range(-0.7, 0.7)).normalized()
						reach += rng.randf_range(2.2, 3.6) / 4.0
						reach += rng.randf_range(0.75, 1.0) * lean.y * 0.05
					_lot("oak_3", Transform3D(_turn(pick / 11).scaled(Vector3(reach / 2.9, reach / 2.9 * (0.85 if burnt else 1.0), reach / 2.9)), fork), bark)
					var cs0 := CollisionShape3D.new()
					var cy0 := CylinderShape3D.new()
					cy0.radius = r
					cy0.height = 6.0
					cs0.shape = cy0
					cs0.position = Vector3(x, y + 3.0, z)
					tree_body.add_child(cs0)
					continue
				var leaf: Color = autumn[_pick(autumn_w)]
				if map == "cinder":
					leaf = leaf.lerp(Color(0.42, 0.26, 0.1), 0.55)   # (late fall: rust and brown, the green gone)
				leaf = leaf.lightened(rng.randf_range(-0.05, 0.08))
				var cr := rng.randf_range(2.3, 3.6)
				var lop := Vector3.ZERO      # how lopsided its crown is
				for k in range(3):
					lop += Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-0.4, 0.8), rng.randf_range(-1.2, 1.2)) / 3.0
					lop.y += rng.randf_range(0.7, 1.0) * 0.05
				var cw := cr / WOODS.OAK_R
				_lot("oak_%d" % ((pick / 3) % 3), Transform3D(_turn(pick / 11).scaled(Vector3(cw * (1.04 + lop.x * 0.1), lerpf(cw, th / 6.75, 0.5) * (1.0 + lop.y * 0.08), cw * (1.04 + lop.z * 0.1))), fork), leaf)
			var cs := CollisionShape3D.new()
			var cy := CylinderShape3D.new()
			cy.radius = r
			cy.height = 6.0
			cs.shape = cy
			cs.position = Vector3(x, y + 3.0, z)
			tree_body.add_child(cs)
	# understory: rhododendron / mountain laurel thickets (hiding spots), ferns, rocks, fallen logs
	var bcell := 8.5
	var bsteps := int(Terrain.SIZE / bcell)
	for gj in range(bsteps):
		for gi in range(bsteps):
			var x := -half + (gi + rng.randf()) * bcell
			var z := -half + (gj + rng.randf()) * bcell
			if rng.randf() > 0.34 or not _clear(x, z, 1.0):
				continue
			var key := Vector2i(int(floorf((x + half) / CHUNK)), int(floorf((z + half) / CHUNK)))
			if not chunks.has(key):
				chunks[key] = []
			var ch: Array = chunks[key]
			var y := terrain.sample(x, z)
			var g := Color(rng.randf_range(0.05, 0.08), rng.randf_range(0.12, 0.17), rng.randf_range(0.06, 0.09))
			var idxs: Array = []
			for k in range(rng.randi_range(2, 4)):
				var off := Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-1.1, 1.1))
				var s := rng.randf_range(0.8, 1.3)
				idxs.append(ch.size())
				ch.append([Transform3D(_turn(int(x * 37.0 + z * 91.0) + k * 5).scaled(Vector3(s, s * 0.8, s)), Vector3(x, y + s * 0.45, z) + off), g])
			var entry := _add_bush(Vector2(x, z), 1.9)
			bush_cells.append({"pos": Vector3(x, y, z), "r": 1.9, "chunk": key, "idx": idxs, "entry": entry})
	for i in range(2200):
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if not _clear(x, z, 0.5):
			continue
		var y := terrain.sample(x, z)
		var s := rng.randf_range(0.25, 0.5)
		_lot("fern", Transform3D(_turn(i).scaled(Vector3(s, s * 1.3, s)), Vector3(x, y + s * 0.6, z)),
			Color(rng.randf_range(0.1, 0.18), rng.randf_range(0.2, 0.28), 0.06))
	for i in range(320):
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if not _clear(x, z, 0.0):
			continue
		var y := terrain.sample(x, z)
		var s := rng.randf_range(0.4, 1.9)
		var sc := Vector3(s * rng.randf_range(0.8, 1.4), s * rng.randf_range(0.45, 0.8), s)
		_lot("rock_%d" % (i % 3), Transform3D(Basis().scaled(sc).rotated(Vector3.UP, rng.randf() * TAU), Vector3(x, y + sc.y * 0.3, z)),
			Color(0.3, 0.29, 0.27).darkened(rng.randf() * 0.3))
		if s > 1.0:
			var cs := CollisionShape3D.new()
			var sp := SphereShape3D.new()
			sp.radius = s * 0.8
			cs.shape = sp
			cs.position = Vector3(x, y + sc.y * 0.1, z)
			tree_body.add_child(cs)
	for i in range(110):
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if not _clear(x, z, 2.0):
			continue
		var y := terrain.sample(x, z)
		var len := rng.randf_range(3.0, 6.5)
		var r := rng.randf_range(0.22, 0.38)
		var yaw := rng.randf() * TAU
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)
		_lot("log", Transform3D(basis.scaled_local(Vector3(r, len, r)), Vector3(x, y + r * 0.6, z)), Color(0.22, 0.17, 0.12))
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = r
		cy.height = len
		cs.shape = cy
		cs.transform = Transform3D(basis, Vector3(x, y + r * 0.6, z))
		tree_body.add_child(cs)
	_plant()
	# the thickets, one batch per CHUNK, near and far versions (char_bush blackens them by number)
	for key in chunks:
		var list: Array = chunks[key]
		if list.is_empty():
			continue
		bush_mmis[key] = [_batch(list, WOODS.bush(Settings.quality < 1), false, 0.0, 85.0 if Settings.quality >= 1 else 140.0)]      # (a CHUNK's corner on a hillside is 80 m from its middle)
		if Settings.quality >= 1:
			(bush_mmis[key] as Array).append(_batch(list, WOODS.bush(true), false, 85.0, 150.0))


var _lots := {}      # what to plant: "kind|cell" -> [[transform, colour], ...]
const LOT := 36.0      # metres: small enough that only the trees near you use the close-up meshes


func _lot(kind: String, xf: Transform3D, c: Color) -> void:
	var key := "%s|%d|%d" % [kind, floori(xf.origin.x / LOT), floori(xf.origin.z / LOT)]
	if not _lots.has(key):
		_lots[key] = []
	(_lots[key] as Array).append([xf, c])


## Rotting stumps here and there: low, only for looks (you walk through them), so they stand clear of
## everything. They have their own random numbers: nothing else in the valley moves.
func _stumps() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(terrain.phase) + 71
	var half := Terrain.SIZE * 0.5 - 25.0
	for i in range(150):
		var x := dice.randf_range(-half, half)
		var z := dice.randf_range(-half, half)
		var r := dice.randf_range(0.14, 0.3)
		var h := dice.randf_range(0.1, 0.32)
		if not bare_of_things(x, z, 3.0) or terrain.normal_at(x, z).y < 0.8 or terrain.sample(x, z) < Terrain.WATER + 0.5:
			continue
		_lot("stump", Transform3D(_turn(i).scaled(Vector3(r, h, r)), Vector3(x, terrain.sample(x, z) - 0.03, z)), Color(0.2, 0.16, 0.12))
	_plant()


## Nothing to find, use or walk along within `gap` metres (for decoration that only looks).
func bare_of_things(x: float, z: float, gap: float) -> bool:
	if not _clear(x, z, gap):
		return false
	var p := Vector2(x, z)
	for sp in spots:
		if p.distance_to(Vector2(sp["pos"].x, sp["pos"].z)) < gap:
			return false
	for k in locations:
		var l: Vector3 = locations[k]
		if p.distance_to(Vector2(l.x, l.z)) < gap:
			return false
	for bc in beacons:
		if p.distance_to(Vector2(bc["pos"].x, bc["pos"].z)) < gap + 2.0:
			return false
	return _clear_of_buildings(Vector3(x, terrain.sample(x, z), z), gap)


## A turn round the vertical from a whole number (always the same, and not from the world's random numbers).
func _turn(n: int) -> Basis:
	return Basis(Vector3.UP, fposmod(n * 2.39996, TAU))


## Turns everything in _lots into MultiMeshes: the close-up mesh near you, the cheap one further off. The far
## ones share one shape per kind of tree, so there are few batches to draw.
func _plant() -> void:
	var near: float = [0.0, 46.0, 60.0][clampi(Settings.quality, 0, 2)]
	var far := {}      # the same trees again, by cell and far shape
	for key: String in _lots:
		var list: Array = _lots[key]
		var kind := key.get_slice("|", 0)
		var cell := key.substr(kind.length())
		var num := int(kind.get_slice("_", kind.get_slice_count("_") - 1))
		match kind.get_slice("_", 0):
			"trunk":
				var sort := kind.get_slice("_", 1)
				if near > 0.0:
					_batch(list, WOODS.trunk(sort, num, false), true, 0.0, near)
				_more(far, "trunk_%s_0%s" % [sort, cell], list)
			"pine":
				if near > 0.0:
					_batch(list, WOODS.pine(num, false), true, 0.0, near)
				_more(far, "pine_%d%s" % [num if num == 3 else 0, cell], list)
			"oak":
				if near > 0.0:
					_batch(list, WOODS.oak(num, false), true, 0.0, near)
				_more(far, "oak_%d%s" % [num if num == 3 else 0, cell], list)
			"fern": _batch(list, WOODS.fern(), false, 0.0, 62.0)
			"rock": _batch(list, WOODS.rock(num), Settings.quality >= 1, 0.0, 150.0)
			"log": _batch(list, WOODS.fallen_log(), Settings.quality >= 1, 0.0, 130.0)
			"stump": _batch(list, WOODS.stump(), Settings.quality >= 1, 0.0, 80.0)
	for key: String in far:
		var kind := key.get_slice("|", 0)
		var num := int(kind.get_slice("_", kind.get_slice_count("_") - 1))
		var mesh: Mesh
		match kind.get_slice("_", 0):
			"trunk": mesh = WOODS.trunk(kind.get_slice("_", 1), 0, true)
			"pine": mesh = WOODS.pine(num, true)
			_: mesh = WOODS.oak(num, true)
		_batch(far[key], mesh, true, near, 270.0)
	_lots = {}


func _more(d: Dictionary, key: String, list: Array) -> void:
	if d.has(key):
		(d[key] as Array).append_array(list)
	else:
		d[key] = list.duplicate()


func _batch(list: Array, mesh: Mesh, shadows: bool, from: float, to: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in range(list.size()):
		mm.set_instance_transform(i, list[i][0])
		mm.set_instance_color(i, list[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_begin = from
	mmi.visibility_range_begin_margin = 4.0 if from > 0.0 else 0.0
	mmi.visibility_range_end = to
	mmi.visibility_range_end_margin = 4.0
	add_child(mmi)
	return mmi


func _pick(weights: Array) -> int:
	var r := rng.randf()
	for i in range(weights.size()):
		r -= float(weights[i])
		if r <= 0.0:
			return i
	return weights.size() - 1


func _add_bush(p: Vector2, r: float) -> Array:
	var key := Vector2i(int(floorf(p.x / 10.0)), int(floorf(p.y / 10.0)))
	if not bush_grid.has(key):
		bush_grid[key] = []
	var entry := [p, r]
	bush_grid[key].append(entry)
	return entry


## A thicket burned down: it turns to charcoal and can no longer hide anyone.
func char_bush(i: int) -> void:
	var b: Dictionary = bush_cells[i]
	(b["entry"] as Array)[1] = 0.0
	for mmi: MultiMeshInstance3D in bush_mmis.get(b["chunk"], []):
		for idx in b["idx"]:
			mmi.multimesh.set_instance_color(int(idx), Color(0.035, 0.03, 0.028))


# ------------------------------------------------------------ interactable spots
func _add_spot(kind: String, pos: Vector3) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = pos
	match kind:
		"wood": Models.woodpile(node)
		"crate", "scrap": Models.crate(node)
		"coal":
			if _P:
				_P.coal_heap(node)
			else:
				Mats.ball(node, 0.7, Vector3(0, 0.1, 0), Mats.solid(Color(0.06, 0.06, 0.06)), Vector3(1, 0.5, 1), 6)
		"journal":
			Mats.box(node, Vector3(0.22, 0.04, 0.16), Vector3(0, 0.05, 0), Mats.solid(Color(0.35, 0.22, 0.12)), Vector3(0, 0.4, 0))
			var g := OmniLight3D.new()
			g.light_color = Color(1.0, 0.9, 0.6)
			g.light_energy = 0.6
			g.omni_range = 2.0
			g.position = Vector3(0, 0.3, 0)
			node.add_child(g)
	spots.append({"id": spots.size(), "kind": kind, "pos": pos, "node": node, "available": true})


func set_spot_available(id: int, v: bool) -> void:
	if id < 0 or id >= spots.size():
		return
	var s: Dictionary = spots[id]
	s["available"] = v
	if s["kind"] in ["journal", "wood", "scrap", "coal"]:
		(s["node"] as Node3D).visible = v


func _scatter_spots() -> void:
	var half := Terrain.SIZE * 0.5 - 30.0
	var n := 0
	var tries := 0
	while n < 70 and tries < 2000:
		tries += 1
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if not _clear(x, z, 1.0) or in_town(Vector3(x, 0, z), 10.0) or not _standable(x, z):
			continue
		if map == "cinder" and terrain.sample(x, z) < Terrain.CINDER_LIFT - 4.0:
			continue   # (not down in the gorge or a sinkhole)
		_add_spot("wood", Vector3(x, terrain.sample(x, z), z))
		n += 1
	for b in buildings:
		var bl: Building = b
		if bl.has_workbench:
			_add_spot("crate", bl.supply_world())
	for k in range(5):
		# junk piles round the edge of town, never inside or right against a building (one could land
		# inside the Boarding House, by its workbench, so E searched the junk instead of opening the bench)
		var p := Vector3.INF
		for attempt in range(25):
			var q := town_center + _uv(rng.randf_range(-30.0, 30.0), 0.0) + _uv(0.0, rng.randf_range(-40.0, 40.0)) - _uv(0.0, 0.0)
			q += _uv(26.0 if k % 2 == 0 else -26.0, 0.0) - _uv(0.0, 0.0)
			q.y = terrain.sample(q.x, q.z)
			# (nor down on the creek's edge or the gorge's wall, where nobody can get at it)
			if _clear_of_buildings(q, 2.0) and _standable(q.x, q.z) and q.y > (Terrain.CINDER_LIFT - 4.0 if map == "cinder" else Terrain.WATER + 0.5):
				p = q
				break
		if p != Vector3.INF:
			_add_spot("scrap", p)
	if locations.has("hiker_camp"):
		var c: Vector3 = locations["hiker_camp"]
		_add_spot("journal", Vector3(c.x - 0.5, terrain.sample(c.x - 0.5, c.z + 1.6), c.z + 1.6))


func _river_sounds() -> void:
	var v := -260.0
	while v < 260.0:
		var p := terrain.river_point(v)
		if terrain.in_bounds(p.x, p.z, 20.0):
			var node := Node3D.new()
			add_child(node)
			node.global_position = Vector3(p.x, Terrain.WATER + 0.3, p.z)
			Sfx.attach_loop("river", node, -10.0, 32.0)
			if int((v + 260.0) / 45.0) % 2 == 0:   # (every other one) frogs on the bank: game.gd turns them up at night
				frogs.append(Sfx.attach_loop("frogs", node, -80.0, 45.0))
		v += 45.0


# ------------------------------------------------------------ queries
## Down in the Deep Line (or anywhere that low).
static func is_deep(p: Vector3) -> bool:
	return p.y < DEEP_TOP


## The floor under `p`: the ground, or the floor down there (a cave's floors are at different heights).
func ground_y(p: Vector3) -> float:
	if is_deep(p):
		return deep.ground_y(p) if deep else DEEP_Y
	return terrain.sample(p.x, p.z)


func in_town(p: Vector3, margin: float = 0.0) -> bool:
	if is_deep(p):
		return false
	var q := Vector2(p.x, p.z)
	if q.distance_to(Vector2(town_center.x, town_center.z)) < TOWN_RADIUS + margin:
		return true
	for h: Array in homes:
		if q.distance_to(Vector2(h[0].x, h[0].z)) < float(h[1]) + margin:
			return true
	return false


## The town (or the other safe place) nearest `p`: [its middle, its radius].
func town_near(p: Vector3) -> Array:
	var best := [town_center, TOWN_RADIUS]
	for h: Array in homes:
		if p.distance_to(h[0]) - float(h[1]) < p.distance_to(best[0]) - float(best[1]):
			best = h
	return best


## Can somebody get to a body lying at `p`? On the ground or a floor, yes. Higher up it feels its way outwards over
## whatever it lies on: along a bridge to the bank, or over a deck to its ladder, yes; round a roof, no.
func can_walk_to(p: Vector3) -> bool:
	if p.y - ground_y(p) < 1.5:
		return true
	var b := building_at(p + Vector3.UP * 0.5)
	if b != null and b.to_local(p).y < 1.0:
		return true
	for bl: Building in buildings:      # (never on a roof, even where the hillside comes up to it)
		var lp := bl.to_local(p)
		if lp.y > 1.0 and lp.y < 12.0 and absf(lp.x) < bl.w * 0.5 + 0.8 and absf(lp.z) < bl.d * 0.5 + 0.8:
			return false
	var space := get_world_3d().direct_space_state
	var step := 0.6
	var high := {Vector2i.ZERO: p.y}
	var todo: Array[Vector2i] = [Vector2i.ZERO]
	var i := 0
	while i < todo.size() and i < 2600:
		var c := todo[i]
		i += 1
		var y: float = high[c]
		var here := Vector3(p.x + c.x * step, y, p.z + c.y * step)
		for lad: Dictionary in ladders:
			if here.distance_to(lad["deck"]) < 1.2:
				return true
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + way
			if high.has(n):
				continue
			var q := Vector3(p.x + n.x * step, y + 0.9, p.z + n.y * step)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q, q + Vector3.DOWN * 1.6, GameData.L_WORLD))
			if hit.is_empty() or absf((hit["position"] as Vector3).y - y) > 0.65:
				continue
			var hy: float = (hit["position"] as Vector3).y
			if hy - ground_y(q) < 0.5:
				return true
			high[n] = hy
			todo.append(n)
	return false


## The nearest open ground beside `p` (something up on a roof): level enough to stand on, with nothing over it up to
## that height. Vector3.INF if there's none.
func ground_beside(p: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var down: bool = gorge != null and gorge.inside(p.x, p.z)
	for r in range(2, 23):
		for k in range(16):
			var a := TAU * k / 16.0 + r * 0.7
			var at := Vector3(p.x + cos(a) * r * 0.8, 0.0, p.z + sin(a) * r * 0.8)
			at.y = ground_y(Vector3(at.x, p.y, at.z))
			if not is_deep(p) and (not terrain.in_bounds(at.x, at.z, 12.0) or terrain.normal_at(at.x, at.z).y < 0.8 or at.y < Terrain.WATER - 0.4):
				continue
			if (gorge != null and not down and gorge.inside(at.x, at.z, 1.0)) or not _clear_of_buildings(at, 0.7):
				continue
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, p.y + 1.0, at.z), at + Vector3.UP * 0.4, GameData.L_WORLD)).is_empty():
				return at
	return Vector3.INF


## Under a roof that isn't a building's (the fire tower's cab): nothing that flies gets at you.
func under_cover(p: Vector3) -> bool:
	return cinder != null and cinder.more != null and cinder.more.in_cab(p)


## True if p is at least `margin` metres outside every building's walls.
func _clear_of_buildings(p: Vector3, margin: float) -> bool:
	for b in buildings:
		var bl: Building = b
		var lp := bl.to_local(p)
		if absf(lp.x) < bl.w * 0.5 + margin and absf(lp.z) < bl.d * 0.5 + margin:
			return false
	return true


func building_at(p: Vector3) -> Building:
	for b in buildings:
		var bl: Building = b
		if bl.global_position.distance_squared_to(p) < 120.0 and bl.contains(p):
			return bl
	return null


func in_bush(p: Vector3) -> bool:
	if is_deep(p):
		return false
	var key := Vector2i(int(floorf(p.x / 10.0)), int(floorf(p.z / 10.0)))
	var p2 := Vector2(p.x, p.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := Vector2i(key.x + dx, key.y + dz)
			if bush_grid.has(k):
				for b in bush_grid[k]:
					if p2.distance_to(b[0]) < float(b[1]):
						return true
	return false


## Close to a signal fire that's burning (you can rest there).
func by_lit_fire(p: Vector3, r: float) -> bool:
	for bc in beacons:
		if bool(bc["lit"]) and Vector2(p.x - bc["pos"].x, p.z - bc["pos"].z).length() < r and absf(p.y - bc["pos"].y) < 4.0:
			return true
	return false


func is_water(p: Vector3) -> bool:
	if is_deep(p):
		return false
	return terrain.sample(p.x, p.z) < Terrain.WATER - 0.15 and p.y < Terrain.WATER + 0.6


func near_water(p: Vector3) -> bool:
	if is_deep(p):
		return false
	return terrain.river_dist(p.x, p.z) < Terrain.RIVER_W * 1.0 + 1.0 and p.y < Terrain.WATER + 2.5


## A walkable point between rmin and rmax from `around`, away from town, water and buildings.
func random_point(around: Vector3, rmin: float, rmax: float, avoid_town: bool = true) -> Vector3:
	if is_deep(around):
		return deep.random_point(around, rmin, rmax) if deep else Vector3.INF
	for i in range(30):
		var a := randf() * TAU
		var r := randf_range(rmin, rmax)
		var x := around.x + cos(a) * r
		var z := around.z + sin(a) * r
		if not terrain.in_bounds(x, z, 30.0):
			continue
		var p := Vector3(x, terrain.sample(x, z), z)
		if p.y < Terrain.WATER + 0.3 or (gorge and gorge.inside(x, z, 3.0)):
			continue
		if avoid_town and in_town(p, 12.0):
			continue
		if building_at(p + Vector3.UP) != null:
			continue
		return p + Vector3(0, 0.3, 0)
	return Vector3.INF


## If the straight line a->b passes through a building, return a corner to walk around it.
func route_around(a: Vector3, b: Vector3) -> Vector3:
	if is_deep(a):
		return deep.route(a, b) if deep else b
	for bd in buildings:
		var bl: Building = bd
		if bl.global_position.distance_to(a) > 30.0:
			continue
		var la := bl.to_local(a)
		var lb := bl.to_local(b)
		var hx := bl.w * 0.5 + 1.4
		var hz := bl.d * 0.5 + 1.4
		# Test the walls themselves (plus a body width), not the 1.4 m corner margin: the harass spots at
		# the door and windows sit inside that margin, so creatures used to park at a corner instead.
		var fx := bl.w * 0.5 + 0.9
		var fz := bl.d * 0.5 + 0.9
		if not _seg_hits_rect(Vector2(la.x, la.z), Vector2(lb.x, lb.z), fx, fz):
			continue
		var best := Vector3.INF
		var best_cost := INF
		for cx: float in [-hx - 0.5, hx + 0.5]:
			for cz: float in [-hz - 0.5, hz + 0.5]:
				var c2 := Vector2(cx, cz)
				if _seg_hits_rect(Vector2(la.x, la.z), c2, fx, fz):
					continue
				var cost := Vector2(la.x, la.z).distance_to(c2) + c2.distance_to(Vector2(lb.x, lb.z))
				# a corner with the building still between it and the goal (e.g. the one we stand on) is no progress
				if _seg_hits_rect(c2, Vector2(lb.x, lb.z), fx, fz):
					cost += 1000.0
				if cost < best_cost:
					best_cost = cost
					best = bl.to_global(Vector3(cx, 0, cz))
		if best != Vector3.INF:
			return best
	return b


func _seg_hits_rect(a: Vector2, b: Vector2, hx: float, hz: float) -> bool:
	# Liang-Barsky clip of segment against the box [-hx,hx] x [-hz,hz]
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := [-d.x, d.x, -d.y, d.y]
	var q := [a.x + hx, hx - a.x, a.y + hz, hz - a.y]
	for i in range(4):
		var pi: float = p[i]
		var qi: float = q[i]
		if absf(pi) < 0.00001:
			if qi < 0.0:
				return false
		else:
			var r := qi / pi
			if pi < 0.0:
				t0 = maxf(t0, r)
			else:
				t1 = minf(t1, r)
			if t0 > t1:
				return false
	return true
