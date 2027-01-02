extends Node3D
## The deep level under a map, built in code from a layout in scripts/data/caves.gd. A map has one: in Hollow
## Creek's valley it's the Deep Line (v0.11, the "deep_line" layout), in Cinder Gap's valley the cave under the
## town ("cinder"). Everything below World.DEEP_TOP is "down here" (World.is_deep): the dark, the spawns, the
## creatures' routes and the rules below all key off that, and game.gd, creature.gd and player.gd only ever talk
## to `world.deep`.
##
## The level is a list of pieces: axis-aligned boxes, each with its own floor height (a ramp's floor slopes from
## one end to the other). Pieces that touch leave a doorway where their spaces overlap: a walkable doorway if the
## floors meet (creatures route through those, piece to piece: `route`), a ledge if one floor is much lower (an
## invisible barrier stops anyone falling; a ladder climbs it). A grid finds the piece under a point.
##
## The Deep Line (Hollow Creek): a cage lift stands in the big railway tunnel at the end of the line (a red lamp
## marks it). It goes down to the old Deep Line, a railway tunnel the coal company dug through the mountain, and
## the mine galleries beside it.
##   - It's pitch dark (World.dark_k): only your light, the lamp room's lamp and whatever glows.
##   - The lamp room: a miner's headlamp (a wider beam, batteries last twice as long), Pip the canary,
##     chalk (X draws a glowing arrow on the ground, everyone sees it), the old railroad phone. The lamp
##     keeps the monsters out, like the lit town up top.
##   - Gas: a stretch of the line where Pip goes quiet. No fire there (torches go out, flares and molotovs
##     won't light), and staying too long makes you cough and hurts.
##   - The Beast of Bladenboro: a big black cat, only its eyes showing. Light in its eyes drives it off.
##   - The dancing lights copy a train's lamp coming down the tunnel, then burst into wisps. They can't
##     cross cold iron: stand on the rails and they can't touch you.
##   - Wade's note in the miners' lunch room, and his cap on the iron gate at the end of the line. Cryptid
##     Forest 2: the phone rings (Wade), and Hank's dynamite blows open the rockfall on the branch.
##
## A natural cave (the cave under Cinder Gap, `build_cave`): floors at different heights joined by ramps, stairs
## and a ladder shaft; huge rooms with lumpy rock, columns, flowstone, stalactites, mud and puddles; an
## underground river nobody can wade, blind white fish, and the tour boat that rides it (`boat_start`); Opal's
## family's tour lights, switched on room by room by the generator (`generator_on`; lit rooms keep monsters out
## like the lamp room); the Pit and the rope bridge the players build plank by plank (`build_bridge`); a tight
## squeeze big monsters can't follow through; the burning coal workings below (gas, heat, a red glow); the
## knockers' hall; and entrances that fade you to the surface and back (`entrances`). The story turns USE spots
## on and off and hears when they're used (`set_spot`, `spot_used`, `on_use`).
##
## Speed: a natural cave is built as one merged mesh per region, and regions far from the camera aren't drawn.
## Only the player's own light casts shadows; the tour lights are a few shadowless lights per lit room.

const PROPS := preload("res://scripts/game/props.gd")
const CAVES := preload("res://scripts/data/caves.gd")
const ART := preload("res://scripts/game/cave_art.gd")

## Host: a USE spot was pressed (`by` is the player). Also `on_use[spot]` (a Callable taking `by`), if set.
signal spot_used(spot: String, by: int)
## The computer whose player pressed E on a USE spot.
signal spot_pressed(spot: String)
## Every computer, as its tour boat passes a named point of the ride ("fish", "knockers", ..., and "end" at the far
## landing or "start" back at the first one). Act on it on the host (multiplayer.is_server()).
signal boat_point(point: String)
## Every computer: a group of tour lights came on (or the story lit a group).
signal lights_on(group: String)

const T := 0.6               # wall thickness
# ---- the Deep Line's story parts (Hollow Creek)
const RAIL_Z0 := 23.0        # the rails run along x = 0 from the rockfall in the south...
const RAIL_Z1 := -131.0      # ...to the iron gate in the north
const IRON_SAFE := 1.25      # this close to the middle of the track you're on the iron: the lights can't touch you
const IRON_KEEP := 1.7       # and they never come closer to it than this
const TOP_CAGE := Vector3(-2.15, 0.0, -6.0)   # in the tunnel portal's frame: against the tube's left wall
const BOTTOM_CAGE := Vector3(7.3, 0.0, 0.0)   # in the lamp room's side recess, straight under the top one
const LAMP := Vector3(0.0, 3.4, -1.0)        # the carbide lamp hanging in the lamp room
const SAFE_R := 7.5                          # monsters keep this far from it (like the town's fire)
const BENT_X := -2.1                         # where the iron gate's two bent bars are
const FUSE := 6.0                            # seconds from lighting the dynamite to the bang
const BRANCH_Z := 12.0                       # the branch to the main line: its rails run west along here...
const BRANCH_X1 := -34.0                     # ...to its far end (on into the dark)
# ---- a natural cave
const CELL := 8.0            # the grid that finds the piece under a point
const NO_WALK := ["pit", "water"]
const LUMPY := ["cave", "pit", "shaft", "water", "bridge"]
const BIG_R := 0.4           # creatures this wide or wider (or taller than BIG_H) can't fit through the squeeze
const BIG_H := 1.9
const LIGHT_GAP := 1.6       # seconds between one room's lights and the next as the generator wakes them

var world: World
var game                       # Game (set in setup)
var layout_id := "deep_line"
var top_cage := Vector3.INF    # the way down from up top: the Deep Line's cage in the big tunnel, a cave's tour door
var top_face := Vector3.FORWARD   # which way you face stepping out of it (toward the track)
var bottom_cage := Vector3.INF # and where it comes out down here
var points := {}               # USE names -> world spot
# the layout (caves.gd)
var PIECES: Array = []
var USE := {}
var _lay := {}
var _line := true              # the Deep Line, with its story parts
var _flat := true              # every floor at 0 (the Deep Line): the original flat-level code
var _gas: Array = []
var _hot: Array = []
var _safe: Array = []
var _iron: Array = []
# the pieces
var _box: Array[AABB] = []     # each piece's room (local)
var _kind: Array[String] = []
var _fy0 := PackedFloat32Array()   # floor height (at the low-coordinate end of a ramp)
var _fy1 := PackedFloat32Array()   # floor height at the high end (= _fy0 unless it's a ramp)
var _ramp := PackedInt32Array()    # 0 flat, 1 a ramp along x, 2 along z
var _hgt := PackedFloat32Array()   # headroom over the floor
var _deck := PackedFloat32Array()  # where you walk on a bridge (NAN elsewhere)
var _reg: Array[String] = []       # draw region
var _litg: Array[String] = []      # tour-light group ("" none, "always")
var _small: Array[bool] = []
var _next: Array = []          # _next[a][b]: the piece to go through next on the way from piece a to b
var _next_big: Array = []      # the same for creatures too big for the squeeze
var _doors := {}               # Vector2i(a, b) -> the middle of the doorway between them (local, on the floor)
var _dnorm := {}               # a cave: Vector2i(a, b) -> the doorway's facing, from a into b
var _area := PackedFloat32Array()
var _grid := {}                # Vector2i cell -> PackedInt32Array of pieces over it
var _contacts: Array = []      # every place two pieces touch: {i, j, s, a, c, lo, hi, walk, wy}
var _sealed := -1              # the Deep Line: the piece behind the rockfall, while it stands (no wandering or spawning there)
var _shut := {}                # a cave: piece -> the flag that opens it (plugged until then)
var _plugs := {}               # piece -> [Node3D] plugs in its doorways
var _rockfall: Node3D          # the rubble across the line, and its solids (gone once it's blown open)
var _cleared: Node3D           # what's left after: rubble pushed to the sides
# entrances, lights, bridge, boat, spots (a natural cave)
var _ent := {}                 # name -> {cave, face, surface, sface} (world)
var _lit := {}                 # group -> true once lit
var _power := false            # the generator's been started (here)
var _lights := {}              # group -> [OmniLight3D]
var _bulbs := {}               # group -> MeshInstance3D (the bulbs, glowing once lit)
var _hum: AudioStreamPlayer3D
var _regions := {}             # name -> Node3D
var _reg_box := {}             # name -> AABB (local)
var _reg_adj := {}             # name -> {name: true}
var _vis_t := 0.0
var _bridge_i := -1
var _plank_nodes: Array[Node3D] = []
var _planks := 0
var _bridge_body: StaticBody3D
var _boat: Node3D
var _bpts := PackedVector3Array()
var _bcum := PackedFloat32Array()
var _blen := 0.0
var _bhalf := Vector2(1.0, 2.8)
var _bdeck := 0.5
var _bspeed := 3.5
var _bdir := 0                 # 1 downstream, -1 back up, 0 tied up
var boat_s := 0.0              # how far along the river the boat is (m)
var _bmarks := {}              # point name -> metres along
var _bfired := {}
var _aboard := false
var spot_off := {}             # spot -> true while the story has it switched off
var spot_text := {}            # spot -> the story's own words for it
var on_use := {}               # spot -> Callable(by: int), called on the host when it's used
var _fish: MultiMeshInstance3D
var _fish_data: Array = []     # [piece, base, phase, speed, range]
var _fish_t := 0.0


# ================================================================ building (every computer, from World.build)
## Hollow Creek: the Deep Line, under the big tunnel's cage lift. (Testing: `--cave=cinder` builds the cave under
## Cinder Gap here instead, entered by the same cage.)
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
	if Settings.arg("cave", "") == "cinder":
		_mount_test(portal)
		return
	var o := top_cage - BOTTOM_CAGE
	o.y = World.DEEP_Y
	global_position = o
	bottom_cage = o + BOTTOM_CAGE
	_load("deep_line")
	for k in USE:
		points[k] = o + (USE[k][0] as Vector3)
	points["lift_down"] = top_cage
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
	for c: Vector3 in _lay.get("crates", []):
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


## A natural cave from a layout (caves.gd), its origin at `origin` (world: put it below the map's lowest ground,
## e.g. y = World.DEEP_Y, and keep its spread clear of the map's edge). `surface`: entrance name -> [the spot up
## top where you go in (world), the way you face coming out there], e.g. {"tour": [lodge_door, Vector3.BACK]};
## entrances without one can't be used until `set_surface` gives them one. Call it after adding this node to the
## World, last of everything (its crates are World spots).
func build_cave(w: World, id: String, origin: Vector3, surface: Dictionary = {}) -> void:
	name = "Deep"
	world = w
	global_position = origin
	_load(id)
	for k in USE:
		points[k] = origin + (USE[k][0] as Vector3)
	var ents: Dictionary = _lay.get("entrances", {})
	for n: String in ents:
		var e: Array = ents[n]
		_ent[n] = {"cave": origin + (e[0] as Vector3), "face": (e[1] as Vector3).normalized(), "surface": Vector3.INF, "sface": Vector3.FORWARD}
	for n: String in surface:
		var sv: Variant = surface[n]
		if sv is Array:
			set_surface(n, (sv as Array)[0], (sv as Array)[1] if (sv as Array).size() > 1 else Vector3.ZERO)
		else:
			set_surface(n, sv as Vector3)
	if _ent.has("tour"):
		bottom_cage = _ent["tour"]["cave"]
	for k: String in _lay.get("spots_off", []):
		spot_off[k] = true   # (the story switches these on when it's time)
	_plan_routes()
	_build_cave()
	for c: Vector3 in _lay.get("crates", []):
		world._add_spot("crate", origin + c)
	var locs: Dictionary = _lay.get("locations", {})
	for k: String in locs:
		world.locations[k] = origin + (locs[k] as Vector3)
	# (the names the game uses for "down there": where you wake after blacking out, "I'm stuck!")
	world.locations["deep_lamp"] = origin + (locs.get("cave_entry", Vector3.ZERO) as Vector3)
	world.locations["deep_cage"] = bottom_cage
	for lad: Array in _lay.get("ladders", []):
		world.ladders.append({"bottom": origin + (lad[0] as Vector3), "top": origin + (lad[1] as Vector3), "deck": origin + (lad[2] as Vector3),
			"out": (lad[3] as Vector3).normalized()})


## Where an entrance comes out up top (the map sets these once its places are built).
func set_surface(n: String, pos: Vector3, face: Vector3 = Vector3.ZERO) -> void:
	if not _ent.has(n):
		return
	var f := face
	f.y = 0.0
	_ent[n]["surface"] = pos
	_ent[n]["sface"] = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	if n == "tour":
		top_cage = pos
		top_face = _ent[n]["sface"]


## Entrance name -> [cave spot (world), surface spot (world; Vector3.INF until the map gives one)].
func entrances() -> Dictionary:
	var out := {}
	for n: String in _ent:
		out[n] = [_ent[n]["cave"], _ent[n]["surface"]]
	return out


## --cave=cinder in Hollow Creek's valley: the cave under Cinder Gap instead of the Deep Line, its "tour" door
## being the big tunnel's cage lift, and the other two entrances a little way along the tunnel (a test only).
func _mount_test(portal: Node3D) -> void:
	# under the middle of the valley, well clear of the map's edge (the cave spreads x -122..104, z -10..144)
	var o := Vector3(0.0, World.DEEP_Y, -70.0)
	var surf := {"tour": [top_cage, top_face]}
	# the other two ways up come out on the open ground in front of the big tunnel, either side of the track
	var fwd := -portal.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP).normalized()
	var outside: Vector3 = (world.locations["tunnel"] as Vector3) - fwd * 10.0 if world.locations.has("tunnel") else portal.global_position - fwd * 10.0
	for e: Array in [["sinkhole", 3.5], ["mine", -3.5]]:
		var at := outside + side * float(e[1])
		at.y = world.terrain.sample(at.x, at.z)
		surf[e[0]] = [at, fwd]
	build_cave(world, "cinder", o, surf)
	points["lift_down"] = top_cage
	world.locations["deep_top"] = top_cage + top_face * 1.2
	world.locations["deep_top_cage"] = top_cage + Vector3.UP * 1.3
	for n: String in ["sinkhole", "mine"]:
		world.locations["cave_" + n + "_top"] = _ent[n]["surface"]


func _load(id: String) -> void:
	layout_id = id
	_lay = CAVES.get_layout(id)
	_line = id == "deep_line"
	PIECES = _lay.get("pieces", [])
	USE = _lay.get("use", {})
	_gas = _lay.get("gas", [])
	_hot = _lay.get("hot", [])
	_safe = _lay.get("safe", [])
	_iron = _lay.get("iron", [])
	var sealed_name := str(_lay.get("sealed_piece", ""))
	for pc: Array in PIECES:
		var ex: Dictionary = pc[7] if pc.size() > 7 else {}
		var y0 := float(ex.get("y", 0.0))
		var y1 := float(ex.get("y1", y0))
		var h := float(pc[5])
		var rp := 0
		match str(ex.get("ramp", "")):
			"x": rp = 1
			"z": rp = 2
		var bx := AABB(Vector3(float(pc[1]), minf(y0, y1), float(pc[3])), Vector3(float(pc[2]) - float(pc[1]), h + absf(y1 - y0), float(pc[4]) - float(pc[3])))
		_box.append(bx)
		_kind.append(str(pc[6]))
		_area.append(bx.size.x * bx.size.z)
		_fy0.append(y0)
		_fy1.append(y1)
		_ramp.append(rp)
		_hgt.append(h)
		_deck.append(float(ex.get("deck", NAN)))
		_reg.append(str(ex.get("region", "main")))
		_litg.append(str(ex.get("lit", "")))
		_small.append(bool(ex.get("small", false)) or str(pc[6]) == "squeeze")
		if y0 != 0.0 or rp != 0 or ex.has("deck"):
			_flat = false
		if str(pc[0]) == sealed_name:
			_sealed = _box.size() - 1
		if ex.has("seal"):
			_shut[_box.size() - 1] = str(ex["seal"])
		if str(pc[6]) == "bridge":
			_bridge_i = _box.size() - 1
	if not _flat:
		for i in range(_box.size()):
			var b: AABB = _box[i]
			for cx in range(floori((b.position.x - 0.6) / CELL), floori((b.end.x + 0.6) / CELL) + 1):
				for cz in range(floori((b.position.z - 0.6) / CELL), floori((b.end.z + 0.6) / CELL) + 1):
					var key := Vector2i(cx, cz)
					var cell: PackedInt32Array = _grid.get(key, PackedInt32Array())
					cell.append(i)
					_grid[key] = cell   # (packed arrays are values: put it back)
		_find_contacts()


# ---------- queries (everything below takes and returns world positions)
func local(p: Vector3) -> Vector3:
	return p - global_position


## The floor of piece `i` at local `l` (a ramp's slopes).
func floor_at(i: int, l: Vector3) -> float:
	match _ramp[i]:
		1:
			var b: AABB = _box[i]
			return lerpf(_fy0[i], _fy1[i], clampf((l.x - b.position.x) / maxf(b.size.x, 0.01), 0.0, 1.0))
		2:
			var b: AABB = _box[i]
			return lerpf(_fy0[i], _fy1[i], clampf((l.z - b.position.z) / maxf(b.size.z, 0.01), 0.0, 1.0))
	return _fy0[i]


## Where you stand in piece `i` at local `l`: the floor, or a bridge's deck.
func walk_y(i: int, l: Vector3) -> float:
	if _kind[i] == "bridge":
		return _deck[i]
	return floor_at(i, l)


func walkable(i: int) -> bool:
	return i >= 0 and not (_kind[i] in NO_WALK)


## Which piece `p` is in (-1 for none). Pieces share their doorway planes; the first one listed wins. Where
## pieces lie over each other, the one whose floor `p` is standing on.
func piece_at(p: Vector3, margin: float = 0.25) -> int:
	if not World.is_deep(p):
		return -1
	var l := local(p)
	if _flat:
		for i in range(_box.size()):
			var b: AABB = _box[i]
			if l.x >= b.position.x - margin and l.x <= b.end.x + margin and l.z >= b.position.z - margin and l.z <= b.end.z + margin:
				return i
		return -1
	var cands: Array = []
	if margin <= 0.6:
		var key := Vector2i(floori(l.x / CELL), floori(l.z / CELL))
		if not _grid.has(key):
			return -1
		cands = Array(_grid[key] as PackedInt32Array)
	else:
		cands = range(_box.size())
	var best := -1
	var bd := 3.0
	for i: int in cands:
		var b: AABB = _box[i]
		if l.x >= b.position.x - margin and l.x <= b.end.x + margin and l.z >= b.position.z - margin and l.z <= b.end.z + margin:
			var fy := walk_y(i, l) if walkable(i) else floor_at(i, l)
			var top := floor_at(i, l) + _hgt[i] + 0.5
			var d := 0.0
			if l.y < fy - 1.0:
				d = fy - 1.0 - l.y
			elif l.y > top:
				d = l.y - top
			if d < bd:
				bd = d
				best = i
				if d == 0.0:
					break
	return best


func contains(p: Vector3) -> bool:
	var i := piece_at(p, 0.0)
	return i >= 0 and (_flat or walkable(i))


## The floor under `p` down here (World.ground_y asks this).
func ground_y(p: Vector3) -> float:
	if _flat:
		return World.DEEP_Y
	var i := piece_at(p, 0.3)
	if i < 0:
		return nearest_open(p).y - 0.3
	return global_position.y + walk_y(i, local(p))


func in_gas(p: Vector3) -> bool:
	if not World.is_deep(p):
		return false
	var l := local(p)
	for g: Array in _gas:
		if l.x >= float(g[0]) and l.x <= float(g[1]) and l.z >= float(g[2]) and l.z <= float(g[3]):
			if g.size() < 6 or (l.y >= float(g[4]) and l.y <= float(g[5])):
				return true
	return false


## Burning coal under the floor (the old workings): too hot to stay.
func in_hot(p: Vector3) -> bool:
	if not World.is_deep(p):
		return false
	var l := local(p)
	for g: Array in _hot:
		if l.x >= float(g[0]) and l.x <= float(g[1]) and l.z >= float(g[2]) and l.z <= float(g[3]) and l.y >= float(g[4]) and l.y <= float(g[5]):
			return true
	return false


## Inside the lamp room (or its cage), or a room the tour lights are on in: the light keeps monsters out.
func in_safe(p: Vector3, margin: float = 0.0) -> bool:
	if not World.is_deep(p):
		return false
	var l := local(p)
	for s: Array in _safe:
		if l.x >= float(s[0]) - margin and l.x <= float(s[1]) + margin and l.z >= float(s[2]) - margin and l.z <= float(s[3]) + margin:
			return true
	if _flat:
		return false
	return _lit_piece_at(l, margin) >= 0


func _lit_piece_at(l: Vector3, margin: float) -> int:
	for i in range(_box.size()):
		if not is_lit(i):
			continue
		var b: AABB = _box[i]
		if l.x >= b.position.x - margin and l.x <= b.end.x + margin and l.z >= b.position.z - margin and l.z <= b.end.z + margin \
				and l.y >= b.position.y - 1.5 and l.y <= b.end.y + 0.5:
			return i
	return -1


## The light keeping monsters away from `p`, if it's in one: {pos, r} (Game.fire_zone_at), else {}.
func safe_zone(p: Vector3, margin: float) -> Dictionary:
	if not in_safe(p, margin):
		return {}
	if _line:
		var lp := lamp_pos()
		return {"pos": Vector3(lp.x, World.DEEP_Y, lp.z), "r": SAFE_R}
	var l := local(p)
	var i := _lit_piece_at(l, margin)
	if i >= 0:
		var b: AABB = _box[i]
		var c := b.get_center()
		c.y = floor_at(i, c)
		return {"pos": global_position + c, "r": maxf(b.size.x, b.size.z) * 0.5}
	return {"pos": p, "r": 6.0}


## Tour lights: is piece `piece` (its number, or its name) lit?
func is_lit(piece: Variant) -> bool:
	var i: int = piece if piece is int else piece_index(str(piece))
	if i < 0 or i >= _litg.size():
		return false
	var g := _litg[i]
	return g == "always" or (g != "" and _lit.has(g))


func piece_index(n: String) -> int:
	for i in range(PIECES.size()):
		if str(PIECES[i][0]) == n:
			return i
	return -1


## A monster running from the lamp: out through the nearer end of the line, well clear of the room. (In a cave:
## into the nearest room the lights aren't on in.)
func safe_exit(p: Vector3) -> Vector3:
	if _line:
		return global_position + Vector3(0.0, 0.3, -14.0 if local(p).z < 0.0 else 14.0)
	var start := piece_at(p)
	if start < 0:
		return nearest_open(p)
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var c: int = queue.pop_front()
		if c != start and not is_lit(c) and not _shut.has(c):
			var b: AABB = _box[c]
			var m := b.get_center()
			m.y = walk_y(c, m) + 0.3
			return global_position + m
		for k: Vector2i in _doors:
			if k.x == c and not seen.has(k.y) and walkable(k.y) and not _shut.has(k.y):
				seen[k.y] = true
				queue.append(k.y)
	return nearest_open(p)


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
	if not _line:
		return _seg_iron(l)[0]
	if l.x < -3.0 and l.z > BRANCH_Z - 3.0 and l.z < BRANCH_Z + 3.0:
		return absf(l.z - BRANCH_Z)   # the branch's rails
	if l.z > RAIL_Z0 or l.z < RAIL_Z1 or absf(l.x) > 14.0:
		return INF
	return absf(l.x)


## A cave's mine rails: [distance to the nearest stretch on this level, the nearest point on it (local)].
func _seg_iron(l: Vector3) -> Array:
	var best := INF
	var at := Vector3.INF
	for s: Array in _iron:
		var a := Vector2(float(s[0]), float(s[1]))
		var c := Vector2(float(s[3]), float(s[4]))
		var q := Vector2(l.x, l.z)
		var ab := c - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var y := lerpf(float(s[2]), float(s[5]), t)
		if absf(l.y - y) > 2.5:
			continue
		var d := q.distance_to(a + ab * t)
		if d < best:
			best = d
			var pt := a + ab * t
			at = Vector3(pt.x, y, pt.y)
	return [best, at]


## Standing on the iron rails: the dancing lights can't touch you.
func on_iron(p: Vector3) -> bool:
	return iron_dist(p) < IRON_SAFE or (game != null and game.gear.on_spike(p))   # (gear.gd: a thrown cold-iron spike)


## The dancing lights never come close to the iron: a point pushed back off it if needed.
func keep_off_iron(p: Vector3) -> Vector3:
	if game != null:
		p = game.gear.keep_off_spikes(p)   # (gear.gd: thrown cold-iron spikes)
	var d := iron_dist(p)
	if d >= IRON_KEEP:
		return p
	var l := local(p)
	if not _line:
		var at: Vector3 = _seg_iron(l)[1]
		var away := Vector3(l.x - at.x, 0.0, l.z - at.z)
		if away.length() < 0.05:
			away = Vector3(randf() - 0.5, 0.0, randf() - 0.5)
		away = away.normalized()
		return Vector3(global_position.x + at.x + away.x * IRON_KEEP, p.y, global_position.z + at.z + away.z * IRON_KEEP)
	var s := 1.0 if l.x >= 0.0 else -1.0
	if absf(l.x) < 0.05:
		s = 1.0 if randf() < 0.5 else -1.0
	return Vector3(global_position.x + s * IRON_KEEP, p.y, p.z)


## A walkable spot `rmin`..`rmax` from `around` (flat distance), anywhere down here; never in the lamp
## room (or a lit room) when `avoid_safe` (monsters). Vector3.INF if there's none.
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
		if _kind[i] == "cage" or i == _sealed or _shut.has(i) or not walkable(i):
			continue
		var b: AABB = _box[i]
		var l := Vector3(randf_range(b.position.x + 0.8, b.end.x - 0.8), 0.3, randf_range(b.position.z + 0.8, b.end.z - 0.8))
		if not _flat:
			if b.size.x < 1.7 or b.size.z < 1.7:
				continue   # (the squeeze: nothing waits in there)
			l.y = walk_y(i, l) + 0.3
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
		if i == _sealed or _shut.has(i) or not walkable(i):
			continue
		var b: AABB = _box[i]
		if _flat:
			var q := Vector3(clampf(l.x, b.position.x + 0.7, b.end.x - 0.7), 0.3, clampf(l.z, b.position.z + 0.7, b.end.z - 0.7))
			var d := Vector2(q.x - l.x, q.z - l.z).length()
			if d < bd:
				bd = d
				best = q
		else:
			var mx := minf(0.7, b.size.x * 0.5 - 0.05)
			var mz := minf(0.7, b.size.z * 0.5 - 0.05)
			var q := Vector3(clampf(l.x, b.position.x + mx, b.end.x - mx), 0.0, clampf(l.z, b.position.z + mz, b.end.z - mz))
			q.y = walk_y(i, q) + 0.3
			var d := Vector2(q.x - l.x, q.z - l.z).length() + absf(q.y - l.y) * 2.0
			if d < bd:
				bd = d
				best = q
	return global_position + best


## Where to walk next on the way from `a` to `b`: `b` itself in the same piece, else the next doorway.
## (The pieces are boxes joined by doorways, so the way through is a short hop table, no rays needed.)
## `big`: a creature too big for the squeeze (it stays put where the only way on is through it).
func route(a: Vector3, b: Vector3, big: bool = false) -> Vector3:
	var ia := piece_at(a)
	if not _flat:
		var strict := piece_at(a, 0.0)   # (in a doorway, the piece you've stepped into, so you don't turn back)
		if strict >= 0:
			ia = strict
	var ib := piece_at(b)
	if ib < 0 and ia >= 0:
		b = nearest_open(b)   # a goal in the rock (a monster running "away"): the nearest place that isn't
		ib = piece_at(b)
	if ia < 0 or ib < 0 or ia == ib:
		return b
	var table: Array = _next_big if big else _next
	var nh: int = table[ia][ib]
	if nh < 0:
		if big and int(_next[ia][ib]) >= 0:
			return a   # (only something small could get there from here)
		return b
	var door: Vector3 = _doors[Vector2i(ia, nh)]
	var dw := global_position + door
	if Vector2(dw.x - a.x, dw.z - a.z).length() < 1.2:
		# at the doorway: on to the next one (or straight to b)
		if nh == ib:
			return b
		var n2: int = table[nh][ib]
		if n2 < 0:
			return b
		dw = global_position + (_doors[Vector2i(nh, n2)] as Vector3)
		if not _flat:
			return _unhug(nh, a, dw)
	if not _flat:
		# a cave: line up square in front of the doorway first (a wide room's doorway, met at a slant, has corners)
		var front: Vector3 = dw - (_dnorm[Vector2i(ia, nh)] as Vector3) * 0.9
		if Vector2(front.x - a.x, front.z - a.z).length() > 0.7:
			return _unhug(ia, a, front)
	return Vector3(dw.x, a.y, dw.z)


## A cave: heading for `to` from `a` close by a wall of piece `i` (just through a doorway, say), first step a
## metre out from that wall, so you don't catch the corner of the doorway you came through.
func _unhug(i: int, a: Vector3, to: Vector3) -> Vector3:
	var b: AABB = _box[i]
	var l := local(a)
	var t := local(to)
	var ix := minf(1.0, b.size.x * 0.5 - 0.1)
	var iz := minf(1.0, b.size.z * 0.5 - 0.1)
	var q := Vector3(l.x, l.y, l.z)
	if l.x < b.position.x + ix and t.x > b.position.x + ix:
		q.x = b.position.x + ix
	elif l.x > b.end.x - ix and t.x < b.end.x - ix:
		q.x = b.end.x - ix
	if l.z < b.position.z + iz and t.z > b.position.z + iz:
		q.z = b.position.z + iz
	elif l.z > b.end.z - iz and t.z < b.end.z - iz:
		q.z = b.end.z - iz
	if Vector2(q.x - l.x, q.z - l.z).length() < 0.05:
		return Vector3(to.x, a.y, to.z)
	var d := Vector2(t.x - q.x, t.z - q.z)
	if d.length() > 1.0:
		d = d.normalized()
	return global_position + Vector3(q.x + d.x, l.y, q.z + d.y)


func _plan_routes() -> void:
	var n := _box.size()
	var adj: Array = []
	for i in range(n):
		adj.append([])
	if _flat:
		for i in range(n):
			for j in range(i + 1, n):
				var d := _door(_box[i], _box[j])
				if d != Vector3.INF:
					_doors[Vector2i(i, j)] = d
					_doors[Vector2i(j, i)] = d
					(adj[i] as Array).append(j)
					(adj[j] as Array).append(i)
		_next = _bfs(adj)
		_next_big = _next
		return
	# a cave: walkable doorways only, not into a piece that's still shut
	_doors.clear()
	var adj_big: Array = []
	var any_small := false
	for i in range(n):
		adj_big.append([])
		any_small = any_small or _small[i]
	for ct: Dictionary in _contacts:
		if not bool(ct["walk"]):
			continue
		var i: int = ct["i"]
		var j: int = ct["j"]
		_doors[Vector2i(i, j)] = ct["mid"]
		_doors[Vector2i(j, i)] = ct["mid"]
		var nrm: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][int(ct["s"])]
		_dnorm[Vector2i(i, j)] = nrm   # (from i into j)
		_dnorm[Vector2i(j, i)] = -nrm
		if _shut.has(i) or _shut.has(j):
			continue
		(adj[i] as Array).append(j)
		(adj[j] as Array).append(i)
		if not _small[i] and not _small[j]:
			(adj_big[i] as Array).append(j)
			(adj_big[j] as Array).append(i)
	_next = _bfs(adj)
	_next_big = _bfs(adj_big) if any_small else _next


## Breadth-first from every piece: the first step toward each other piece.
func _bfs(adj: Array) -> Array:
	var n := adj.size()
	var out: Array = []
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
		out.append(first)
	return out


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


## A cave: every place two pieces touch. s: the side of piece i (0 west, 1 east, 2 north, 3 south); a..c along
## that side; lo..hi the opening's height; walk: a doorway you walk through (else a ledge or a full opening
## between two pieces nobody walks in); mid: the doorway's middle on the walking level.
func _find_contacts() -> void:
	_contacts.clear()
	var n := _box.size()
	for i in range(n):
		for j in range(i + 1, n):
			var a: AABB = _box[i]
			var b: AABB = _box[j]
			var zo := Vector2(maxf(a.position.z, b.position.z), minf(a.end.z, b.end.z))
			var xo := Vector2(maxf(a.position.x, b.position.x), minf(a.end.x, b.end.x))
			var s := -1
			var ov := Vector2.ZERO
			if absf(a.position.x - b.end.x) < 0.01 and zo.y - zo.x > 0.1:
				s = 0
				ov = zo
			elif absf(a.end.x - b.position.x) < 0.01 and zo.y - zo.x > 0.1:
				s = 1
				ov = zo
			elif absf(a.position.z - b.end.z) < 0.01 and xo.y - xo.x > 0.1:
				s = 2
				ov = xo
			elif absf(a.end.z - b.position.z) < 0.01 and xo.y - xo.x > 0.1:
				s = 3
				ov = xo
			if s < 0:
				continue
			var sj: int = [1, 0, 3, 2][s]
			var fi := _face_floor(i, s)
			var fj := _face_floor(j, sj)
			var lo := maxf(fi, fj)
			var hi := minf(fi + _hgt[i], fj + _hgt[j])
			if hi - lo < 0.3:
				continue
			var wi := _deck[i] if _kind[i] == "bridge" else fi
			var wj := _deck[j] if _kind[j] == "bridge" else fj
			var walk := walkable(i) and walkable(j) and absf(wi - wj) <= 0.45 and hi - maxf(wi, wj) >= 1.75 and ov.y - ov.x >= 0.5
			var wy := maxf(wi, wj)
			var mid := Vector3.ZERO
			var m := (ov.x + ov.y) * 0.5
			match s:
				0: mid = Vector3(a.position.x, wy, m)
				1: mid = Vector3(a.end.x, wy, m)
				2: mid = Vector3(m, wy, a.position.z)
				3: mid = Vector3(m, wy, a.end.z)
			_contacts.append({"i": i, "j": j, "s": s, "a": ov.x, "c": ov.y, "lo": lo, "hi": hi, "walk": walk, "wi": wi, "wj": wj, "mid": mid})


## The floor where piece `i`'s side `s` is (a ramp's end; along a ramp's side, its lowest point).
func _face_floor(i: int, s: int) -> float:
	match _ramp[i]:
		1:
			if s == 0:
				return _fy0[i]
			if s == 1:
				return _fy1[i]
			return minf(_fy0[i], _fy1[i])
		2:
			if s == 2:
				return _fy0[i]
			if s == 3:
				return _fy1[i]
			return minf(_fy0[i], _fy1[i])
	return _fy0[i]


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
		"dirt": m = Mats.clad("soil", Color(0.16, 0.13, 0.1), 0.55, 1.0, 1.0)
		"plank": m = Mats.wood(Color(0.27, 0.19, 0.12))
		"timber": m = Mats.wood(Color(0.33, 0.24, 0.15))
		"steel": m = PROPS._rust(Color(0.16, 0.13, 0.11))
		"iron": m = Mats.solid(Color(0.09, 0.085, 0.08), 0.5, 0.75)
		"void": m = PROPS._unshaded_black()
		"chalk": m = Mats.solid(Color(0.85, 0.83, 0.78), 0.95)
		"paint_red": m = Mats.solid(Color(0.6, 0.1, 0.07), 0.8)
		_: m = ART.mat(k)   # (a natural cave's: mud, puddles, flowstone...)
	_mats[k] = m
	return m


func _build_shell() -> void:
	var batch := PROPS.Batch.new()
	var sb := PROPS._body(self)
	sb.name = "DeepSolid"
	sb.set_meta("surf", "stone")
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
	if batch != null:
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
	var g0: Array = _gas[0]
	haze.position = Vector3(0.0, 1.2, (float(g0[2]) + float(g0[3])) * 0.5)
	haze.amount = 36
	haze.lifetime = 9.0
	haze.preprocess = 9.0
	haze.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	haze.emission_box_extents = Vector3(2.6, 1.0, (float(g0[3]) - float(g0[2])) * 0.5)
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

# ================================================================ a natural cave: the shell and everything in it
var _rb := {}                  # region -> Props.Batch (one merged mesh per region)
var _rs := {}                  # region -> SurfaceTool (its lumpy rock)
var _cave_sb: StaticBody3D


func _region(n: String) -> Node3D:
	if not _regions.has(n):
		var r := Node3D.new()
		r.name = "Region_" + n
		add_child(r)
		_regions[n] = r
	return _regions[n]


func _batch(n: String):
	if not _rb.has(n):
		_rb[n] = PROPS.Batch.new()
	return _rb[n]


func _rock(n: String) -> SurfaceTool:
	if not _rs.has(n):
		_rs[n] = ART.begin()
	return _rs[n]


## The region a local spot is in (the nearest piece's).
func _reg_at(l: Vector3) -> String:
	var i := piece_at(global_position + l, 0.6)
	if i < 0:
		i = piece_at(nearest_open(global_position + l), 0.6)
	return _reg[i] if i >= 0 else "main"


func _ex(i: int) -> Dictionary:
	var pc: Array = PIECES[i]
	return pc[7] if pc.size() > 7 else {}


func _build_cave() -> void:
	_cave_sb = PROPS._body(self)
	_cave_sb.name = "CaveSolid"
	_cave_sb.set_meta("surf", "stone")
	for i in range(_box.size()):
		_cave_piece(i)
	_cave_edges()
	_cave_plugs()
	for i in range(_box.size()):
		_cave_dress(i)
	_cave_lights()
	_cave_signs()
	_cave_water()
	_cave_bridge()
	_cave_boat()
	_cave_things()
	for n: String in _rb:
		if _rs.has(n):
			var m := ART.finish(_rs[n])
			if m:
				(_rb[n]).add(ART.mat("rock"), m, Transform3D.IDENTITY)
		(_rb[n]).bake(_region(n), "Shell")
	_rb.clear()
	_rs.clear()
	# which regions open into which, and how far each spreads (for drawing only what's near)
	for i in range(_box.size()):
		var r := _reg[i]
		_reg_box[r] = (_reg_box[r] as AABB).merge(_box[i]) if _reg_box.has(r) else _box[i]
		if not _reg_adj.has(r):
			_reg_adj[r] = {}
	for ct: Dictionary in _contacts:
		var a := _reg[int(ct["i"])]
		var b := _reg[int(ct["j"])]
		if a != b:
			_reg_adj[a][b] = true
			_reg_adj[b][a] = true


## One piece's floor, ceiling and walls (a natural cave's rock is lumpy; the colliders are flat boxes).
func _cave_piece(i: int) -> void:
	var b: AABB = _box[i]
	var k := _kind[i]
	var rn := _reg[i]
	var bt = _batch(rn)
	var sb := _cave_sb
	var lumpy := k in LUMPY
	var huge := bool(_ex(i).get("huge", false))
	var floor_m := "mud"
	var wall_m := "rock"
	var ceil_m := "rock"
	match k:
		"room":
			floor_m = "plank"
			wall_m = "stone"
			ceil_m = "stone"
		"stairs":
			floor_m = "stone"
			wall_m = "stone"
		"gallery":
			floor_m = "gravel"
		"pit", "shaft", "water", "bridge", "squeeze":
			floor_m = "rock"
	var h := _hgt[i]
	if k != "bridge":
		_slab(bt, _mat(floor_m), i, 0.0, -0.5)
	if lumpy:
		_slab(null, null, i, h, 0.5)
		ART.roof(_rock(rn), b.position.x, b.end.x, b.position.z, b.end.z, _fy0[i] + h, _fy1[i] + h, _ramp[i], Vector3.DOWN, 2.4 if huge else 0.9)
	else:
		_slab(bt, _mat(ceil_m), i, h, 0.5)
	# the walls, with openings where other pieces touch
	var opens: Array = [[], [], [], []]
	for ct: Dictionary in _contacts:
		if int(ct["i"]) == i:
			(opens[int(ct["s"])] as Array).append([ct["a"], ct["c"], ct["lo"], ct["hi"]])
		elif int(ct["j"]) == i:
			(opens[[1, 0, 3, 2][int(ct["s"])]] as Array).append([ct["a"], ct["c"], ct["lo"], ct["hi"]])
	var span := [[b.position.z, b.end.z], [b.position.z, b.end.z], [b.position.x, b.end.x], [b.position.x, b.end.x]]
	var full: Array[bool] = []
	for s in range(4):
		var down: Array = []   # (openings that go right down to the floor: a ledge still has a wall below it)
		var f := _face_floor(i, s)
		for op: Array in opens[s]:
			if float(op[2]) <= f + 0.05:
				down.append(op)
		full.append(_covered(down, float(span[s][0]), float(span[s][1])))
	var ends := [[2, 3], [2, 3], [0, 1], [0, 1]]
	var amp := 0.0
	if lumpy:
		amp = 1.6 if huge else 0.9
	for s in range(4):
		var f := _face_floor(i, s)
		var c := f + h
		var along_slope := _ramp[i] != 0 and ((s < 2) == (_ramp[i] == 2))
		var ybot := f - 0.5
		var ytop := c + 0.5
		if along_slope:
			ybot = minf(_fy0[i], _fy1[i]) - 0.5
			ytop = maxf(_fy0[i], _fy1[i]) + h + 0.5
		var s0 := float(span[s][0])
		var s1 := float(span[s][1])
		var lo := s0 - (0.0 if full[int(ends[s][0])] else T)
		var hi := s1 + (0.0 if full[int(ends[s][1])] else T)
		for sg: Array in _subtract(lo, hi, opens[s]):
			_wall(null if lumpy else bt, sb, wall_m, s, b, float(sg[0]), float(sg[1]), ybot, ytop, false)
			if lumpy:
				_sheet(i, s, maxf(float(sg[0]), s0), minf(float(sg[1]), s1), -INF, INF, amp)
		for op: Array in opens[s]:
			var a := float(op[0])
			var e := float(op[1])
			if float(op[2]) > f + 0.02:   # a ledge: rock below the opening (the cliff of a pit, a shaft, a river)
				_wall(null if lumpy else bt, sb, wall_m, s, b, a, e, ybot, float(op[2]), false)
				if lumpy:
					_sheet(i, s, a, e, -INF, float(op[2]), amp)
			if float(op[3]) < c - 0.02:   # rock above a lower opening
				_wall(null if lumpy else bt, sb, wall_m, s, b, a, e, float(op[3]), ytop, false)
				if lumpy:
					_sheet(i, s, a, e, float(op[3]), INF, amp)
	if k == "stairs":
		_treads(i, bt)


## A lumpy rock face on side `s` of piece `i`, from `a` to `e` along it, between heights `y0` and `y1`
## (clamped to the piece's floor and ceiling there).
func _sheet(i: int, s: int, a: float, e: float, y0: float, y1: float, amp: float) -> void:
	if e - a < 0.05:
		return
	var b: AABB = _box[i]
	var o := Vector3.ZERO
	var u := Vector3.ZERO
	var n := Vector3.ZERO
	match s:
		0:
			o = Vector3(b.position.x, 0.0, a)
			u = Vector3(0, 0, 1)
			n = Vector3(1, 0, 0)
		1:
			o = Vector3(b.end.x, 0.0, a)
			u = Vector3(0, 0, 1)
			n = Vector3(-1, 0, 0)
		2:
			o = Vector3(a, 0.0, b.position.z)
			u = Vector3(1, 0, 0)
			n = Vector3(0, 0, 1)
		3:
			o = Vector3(a, 0.0, b.end.z)
			u = Vector3(1, 0, 0)
			n = Vector3(0, 0, -1)
	var p0 := o
	var p1 := o + u * (e - a)
	var f0 := floor_at(i, p0)
	var f1 := floor_at(i, p1)
	if _ramp[i] == 0 or not ((s < 2) == (_ramp[i] == 2)):
		f0 = _face_floor(i, s)
		f1 = f0
	var h := _hgt[i]
	ART.sheet(_rock(_reg[i]), o, u, e - a, maxf(f0, y0), maxf(f1, y0), minf(f0 + h, y1), minf(f1 + h, y1), n, amp)


## A floor (off 0, thick < 0: downward) or ceiling (off = headroom) slab of piece `i`; a ramp's is tilted.
func _slab(bt, m: Material, i: int, off: float, thick: float) -> void:
	var b: AABB = _box[i]
	var y0 := _fy0[i] + off
	var y1 := _fy1[i] + off
	var t := absf(thick)
	var c := b.get_center()
	var size := Vector3(b.size.x, t, b.size.z)
	var pos := Vector3(c.x, y0 + thick * 0.5, c.z)
	var rot := Vector3.ZERO
	match _ramp[i]:
		1:
			var dy := y1 - y0
			var ln := sqrt(b.size.x * b.size.x + dy * dy)
			var phi := atan2(dy, b.size.x)
			var up := Vector3(-sin(phi), cos(phi), 0.0)
			size = Vector3(ln, t, b.size.z)
			pos = Vector3(c.x, (y0 + y1) * 0.5, c.z) + up * thick * 0.5
			rot = Vector3(0.0, 0.0, phi)
		2:
			var dy := y1 - y0
			var ln := sqrt(b.size.z * b.size.z + dy * dy)
			var th := -atan2(dy, b.size.z)
			var up := Vector3(0.0, cos(th), sin(th))
			size = Vector3(b.size.x, t, ln)
			pos = Vector3(c.x, (y0 + y1) * 0.5, c.z) + up * thick * 0.5
			rot = Vector3(th, 0.0, 0.0)
	if bt != null and m != null:
		bt.box(m, size, pos, rot)
	PROPS._shape(_cave_sb, size, pos, rot)


## The big stairs: stone steps on the ramp (you walk on the smooth slope under them; the steps are for looks).
func _treads(i: int, bt) -> void:
	var b: AABB = _box[i]
	var along_z := _ramp[i] == 2
	var length := b.size.z if along_z else b.size.x
	var drop := absf(_fy1[i] - _fy0[i])
	var n := maxi(1, roundi(drop / 0.2))
	var run := length / n
	var stone := _mat("stone")
	for k in range(n):
		var t0 := k * run
		var mid := t0 + run * 0.5
		var l := Vector3(b.get_center().x, 0.0, b.position.z + mid) if along_z else Vector3(b.position.x + mid, 0.0, b.get_center().z)
		var y := floor_at(i, l)
		if along_z:
			bt.box(stone, Vector3(b.size.x - 0.1, 0.2, run), Vector3(l.x, y - 0.05, l.z))
		else:
			bt.box(stone, Vector3(run, 0.2, b.size.z - 0.1), Vector3(l.x, y - 0.05, l.z))
	# a handrail down the middle (tour stairs)
	var a := Vector3(b.get_center().x, _fy0[i] + 0.95, b.position.z) if along_z else Vector3(b.position.x, _fy0[i] + 0.95, b.get_center().z)
	var e := Vector3(b.get_center().x, _fy1[i] + 0.95, b.end.z) if along_z else Vector3(b.end.x, _fy1[i] + 0.95, b.get_center().z)
	PROPS._bseg(bt, ART.mat("steel"), a, e, 0.05)
	var posts := maxi(2, int(length / 4.0))
	for k in range(posts + 1):
		var p := a.lerp(e, float(k) / posts)
		bt.cyl(ART.mat("steel"), 0.03, 0.03, 0.95, p + Vector3(0, -0.475, 0), Vector3.ZERO, 6)


## Ledges: an invisible wall where a walkable floor drops away (a pit, the shaft, the river), with a rope
## railing along a pit or a shaft and a lip of stones along the water; gaps where the boat ties up.
func _cave_edges() -> void:
	var docks: Array = _lay.get("docks", [])
	for ct: Dictionary in _contacts:
		if bool(ct["walk"]):
			continue
		var i: int = ct["i"]
		var j: int = ct["j"]
		for side in range(2):
			var up := i if side == 0 else j
			var dn := j if side == 0 else i
			if not walkable(up):
				continue
			var w := float(ct["wi"] if side == 0 else ct["wj"])
			var other_floor := float(ct["wj"] if side == 0 else ct["wi"])   # (its floor there, or a bridge's deck)
			if other_floor > w - 0.6:
				continue
			var s: int = int(ct["s"]) if side == 0 else [1, 0, 3, 2][int(ct["s"])]   # the side of `up` it's on
			var water := _kind[dn] == "water"
			var segs: Array = [[float(ct["a"]), float(ct["c"])]]
			if water:
				for d: Array in docks:
					var cut: Array = []
					var b: AABB = _box[up]
					var plane := b.position.x if s == 0 else (b.end.x if s == 1 else (b.position.z if s == 2 else b.end.z))
					var inside := false
					if s < 2:
						inside = plane >= float(d[0]) - 0.01 and plane <= float(d[1]) + 0.01
						if inside:
							cut = [[float(d[2]), float(d[3])]]
					else:
						inside = plane >= float(d[2]) - 0.01 and plane <= float(d[3]) + 0.01
						if inside:
							cut = [[float(d[0]), float(d[1])]]
					if inside:
						var out: Array = []
						for sg: Array in segs:
							out.append_array(_subtract(float(sg[0]), float(sg[1]), cut))
						segs = out
			for sg: Array in segs:
				_edge(up, s, float(sg[0]), float(sg[1]), w, float(ct["hi"]), water)


func _edge(i: int, s: int, a: float, e: float, w: float, top: float, water: bool) -> void:
	if e - a < 0.1:
		return
	var b: AABB = _box[i]
	var bt = _batch(_reg[i])
	var inset := 0.06
	var pa := Vector3.ZERO
	var pe := Vector3.ZERO
	match s:
		0:
			pa = Vector3(b.position.x + inset, w, a)
			pe = Vector3(b.position.x + inset, w, e)
		1:
			pa = Vector3(b.end.x - inset, w, a)
			pe = Vector3(b.end.x - inset, w, e)
		2:
			pa = Vector3(a, w, b.position.z + inset)
			pe = Vector3(e, w, b.position.z + inset)
		3:
			pa = Vector3(a, w, b.end.z - inset)
			pe = Vector3(e, w, b.end.z - inset)
	var mid := (pa + pe) * 0.5
	var len := pa.distance_to(pe)
	var hgt := top - w + 0.3
	var size := Vector3(0.08, hgt, len) if s < 2 else Vector3(len, hgt, 0.08)
	PROPS._shape(_cave_sb, size, mid + Vector3(0, hgt * 0.5 - 0.3, 0))
	var dir := (pe - pa) / maxf(len, 0.01)
	if water:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(absf(a * 31.0 + e * 7.0 + w * 3.0))
		var t := 0.4
		while t < len:
			var sc := rng.randf_range(0.2, 0.4)
			bt.ball(_mat("rock"), 1.0, pa + dir * t + Vector3(0, sc * 0.3, 0), Vector3(sc * 1.4, sc, sc * 1.2), 6)
			t += rng.randf_range(0.9, 1.6)
		return
	var rope := ART.mat("rope")
	var n := maxi(1, ceili(len / 2.2))
	for k in range(n + 1):
		var p := pa + dir * (len * k / n)
		bt.box(ART.mat("pole"), Vector3(0.08, 1.05, 0.08), p + Vector3(0, 0.52, 0))
	for y: float in [0.55, 1.0]:
		PROPS._bseg(bt, rope, pa + Vector3(0, y, 0), pe + Vector3(0, y, 0), 0.025)


## The doorways into a piece that's shut (Danny's passage, the unbuilt bridge): rubble, or a rope across.
func _cave_plugs() -> void:
	for ct: Dictionary in _contacts:
		if not bool(ct["walk"]):
			continue
		for side in range(2):
			var shut_i: int = ct["i"] if side == 0 else ct["j"]
			var from_i: int = ct["j"] if side == 0 else ct["i"]
			if not _shut.has(shut_i):
				continue
			var node := Node3D.new()
			node.name = "Plug"
			_region(_reg[from_i]).add_child(node)
			var body := PROPS._body(node)
			var mid: Vector3 = ct["mid"]
			var along_z := int(ct["s"]) < 2
			var w := float(ct["c"]) - float(ct["a"])
			var lo := float(ct["lo"])
			var hi := float(ct["hi"])
			if _kind[shut_i] == "bridge":
				# no planks yet: a rope across the end of the bridge, and a warning (an invisible wall behind it)
				var sz := Vector3(0.1, hi - lo, w) if along_z else Vector3(w, hi - lo, 0.1)
				body.collision_layer = GameData.L_RAIL   # (you can shoot across)
				PROPS._shape(body, sz, Vector3(mid.x, (lo + hi) * 0.5, mid.z))
				var pb := PROPS.Batch.new()
				var half := Vector3(0, 0, w * 0.5) if along_z else Vector3(w * 0.5, 0, 0)
				for y: float in [0.6, 1.05]:
					PROPS._bseg(pb, ART.mat("rope"), mid - half + Vector3(0, y, 0), mid + half + Vector3(0, y, 0), 0.03)
				pb.bake(node, "Rope", false)
			else:
				var sz := Vector3(T, hi - lo, w) if along_z else Vector3(w, hi - lo, T)
				PROPS._shape(body, sz, Vector3(mid.x, (lo + hi) * 0.5, mid.z))
				var pb := PROPS.Batch.new()
				var rng := RandomNumberGenerator.new()
				rng.seed = shut_i * 101 + side
				for k in range(int(w * (hi - lo) * 1.6) + 4):
					var off := Vector3(0, rng.randf_range(0.0, hi - lo - 0.2), 0)
					if along_z:
						off.z = rng.randf_range(-w * 0.5, w * 0.5)
						off.x = rng.randf_range(-0.3, 0.3)
					else:
						off.x = rng.randf_range(-w * 0.5, w * 0.5)
						off.z = rng.randf_range(-0.3, 0.3)
					var sc := rng.randf_range(0.3, 0.6)
					pb.ball(_mat("rock"), 1.0, Vector3(mid.x, lo, mid.z) + off, Vector3(sc, sc * 0.8, sc), 7)
				pb.bake(node, "Rubble")
			if not _plugs.has(shut_i):
				_plugs[shut_i] = []
			(_plugs[shut_i] as Array).append(node)


## What makes a natural cave a cave: mud and puddles, stalagmites, stalactites, flowstone, columns, timber sets
## in the old workings.
func _cave_dress(i: int) -> void:
	var k := _kind[i]
	var b: AABB = _box[i]
	var bt = _batch(_reg[i])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (i + 1) + 31
	if k == "gallery":
		_timbers(i, bt)
		return
	if k != "cave":
		return
	var huge := bool(_ex(i).get("huge", false))
	var h := _hgt[i]
	var flat := _ramp[i] == 0
	var area := b.size.x * b.size.z
	# puddles on the mud
	if flat:
		for n in range(mini(10, 1 + int(area / 160.0))):
			var at := Vector3(rng.randf_range(b.position.x + 1.5, b.end.x - 1.5), _fy0[i], rng.randf_range(b.position.z + 1.5, b.end.z - 1.5))
			if b.size.x > 3.2 and b.size.z > 3.2:
				ART.puddle(bt, at, rng.randf_range(0.4, 1.4), rng.randf_range(0.6, 1.6))
	# stalactites: in a big room all over the roof, elsewhere only near the walls (above your head)
	var nst := mini(70 if huge else 18, int(area / (14.0 if huge else 10.0)) + 2)
	for n in range(nst):
		var at := Vector3(rng.randf_range(b.position.x + 0.4, b.end.x - 0.4), 0.0, rng.randf_range(b.position.z + 0.4, b.end.z - 0.4))
		if not huge:
			if rng.randf() < 0.5:
				at.x = b.position.x + rng.randf_range(0.3, 1.1) if rng.randf() < 0.5 else b.end.x - rng.randf_range(0.3, 1.1)
			else:
				at.z = b.position.z + rng.randf_range(0.3, 1.1) if rng.randf() < 0.5 else b.end.z - rng.randf_range(0.3, 1.1)
		var top := floor_at(i, at) + h + 0.1
		var length := rng.randf_range(0.6, 3.2) if huge else rng.randf_range(0.2, minf(1.0, h - 2.4))
		if length > 0.1:
			ART.stalactite(bt, Vector3(at.x, top, at.z), length, rng.randf_range(0.06, 0.22 if huge else 0.12))
	# stalagmites by the walls, away from the doorways
	for n in range(mini(26 if huge else 8, int((b.size.x + b.size.z) / 4.0))):
		var s := rng.randi() % 4
		var at := Vector3.ZERO
		var d := rng.randf_range(0.5, 1.6)
		match s:
			0: at = Vector3(b.position.x + d, 0.0, rng.randf_range(b.position.z + 0.5, b.end.z - 0.5))
			1: at = Vector3(b.end.x - d, 0.0, rng.randf_range(b.position.z + 0.5, b.end.z - 0.5))
			2: at = Vector3(rng.randf_range(b.position.x + 0.5, b.end.x - 0.5), 0.0, b.position.z + d)
			3: at = Vector3(rng.randf_range(b.position.x + 0.5, b.end.x - 0.5), 0.0, b.end.z - d)
		if _near_door(i, at, 2.5):
			continue
		at.y = floor_at(i, at)
		ART.stalagmite(bt, at, rng.randf_range(0.3, 2.2 if huge else 1.1), rng.randf_range(0.1, 0.3))
	# flowstone down the walls
	for n in range(3 if huge else 1):
		var s := rng.randi() % 4
		var at := Vector3.ZERO
		var nn := Vector3.ZERO
		match s:
			0:
				at = Vector3(b.position.x - 0.2, 0.0, rng.randf_range(b.position.z + 1.0, b.end.z - 1.0))
				nn = Vector3(1, 0, 0)
			1:
				at = Vector3(b.end.x + 0.2, 0.0, rng.randf_range(b.position.z + 1.0, b.end.z - 1.0))
				nn = Vector3(-1, 0, 0)
			2:
				at = Vector3(rng.randf_range(b.position.x + 1.0, b.end.x - 1.0), 0.0, b.position.z - 0.2)
				nn = Vector3(0, 0, 1)
			3:
				at = Vector3(rng.randf_range(b.position.x + 1.0, b.end.x - 1.0), 0.0, b.end.z + 0.2)
				nn = Vector3(0, 0, -1)
		if _near_door(i, at, 3.0):
			continue
		at.y = floor_at(i, at)
		ART.flowstone(bt, at, nn, minf(h - 0.5, 5.0 if huge else 3.0), rng.randi())


func _near_door(i: int, l: Vector3, r: float) -> bool:
	for ct: Dictionary in _contacts:
		if int(ct["i"]) != i and int(ct["j"]) != i:
			continue
		var m: Vector3 = ct["mid"]
		var half := (float(ct["c"]) - float(ct["a"])) * 0.5
		if Vector2(l.x - m.x, l.z - m.z).length() < r + half:
			return true
	return false


## Timber sets along a mine gallery (on a ramp, they follow its slope).
func _timbers(i: int, bt) -> void:
	var bx: AABB = _box[i]
	var h := _hgt[i]
	var wood := _mat("timber")
	var along_x := bx.size.x > bx.size.z
	var length := bx.size.x if along_x else bx.size.z
	if length < 7.0 and bx.size.x > 4.0 and bx.size.z > 4.0:
		return   # (a room, not a passage)
	var t := 1.2
	while t < length - 0.6:
		if along_x:
			var x := bx.position.x + t
			var y := floor_at(i, Vector3(x, 0.0, bx.get_center().z))
			for sz: float in [bx.position.z + 0.11, bx.end.z - 0.11]:
				bt.box(wood, Vector3(0.2, h - 0.2, 0.2), Vector3(x, y + (h - 0.2) * 0.5, sz))
			bt.box(wood, Vector3(0.22, 0.22, bx.size.z), Vector3(x, y + h - 0.11, bx.get_center().z))
		else:
			var z := bx.position.z + t
			var y := floor_at(i, Vector3(bx.get_center().x, 0.0, z))
			for sx: float in [bx.position.x + 0.11, bx.end.x - 0.11]:
				bt.box(wood, Vector3(0.2, h - 0.2, 0.2), Vector3(sx, y + (h - 0.2) * 0.5, z))
			bt.box(wood, Vector3(bx.size.x, 0.22, 0.22), Vector3(bx.get_center().x, y + h - 0.11, z))
		t += 2.4


## Opal's family's tour lights: poles with bulbs and wires, dark until the generator runs.
func _cave_lights() -> void:
	var lights: Dictionary = _lay.get("lights", {})
	for g: String in lights:
		var poles: Array = lights[g]
		var bulbs := PROPS.Batch.new()
		var prev := Vector3.INF
		var rn := ""
		var made: Array = []
		for k in range(poles.size()):
			var at: Vector3 = poles[k]
			rn = _reg_at(at)
			var bt = _batch(rn)
			var bulb := ART.light_pole(bt, bulbs, at)
			var top := at + Vector3(0, 2.62, 0)
			if prev != Vector3.INF and prev.distance_to(top) < 40.0:
				ART.wire(bt, prev, top)
			prev = top
			if k < 3:
				var huge := false
				var pi := piece_at(global_position + at, 0.5)
				if pi >= 0:
					huge = bool(_ex(pi).get("huge", false))
				var l := PROPS._omni(_region(rn), bulb + Vector3(0, -0.15, 0), Color(1.0, 0.78, 0.5), 1.7 if huge else 1.4, 22.0 if huge else 15.0, 0.3)
				l.distance_fade_enabled = true
				l.distance_fade_begin = 50.0
				l.distance_fade_length = 15.0
				l.visible = false
				made.append(l)
		_lights[g] = made
		var mi: MeshInstance3D = bulbs.bake(_region(rn), "Bulbs_" + g, false)
		_bulbs[g] = mi
	# the hall's own lantern by the tour door (the "always" lit rooms)
	for i in range(_box.size()):
		if _litg[i] == "always":
			var c := _box[i].get_center()
			var lt := PROPS._lantern(_region(_reg[i]), Vector3(c.x, _fy0[i] + _hgt[i] - 1.4, c.z), 1.5, 13.0)
			lt.light_color = Color(1.0, 0.78, 0.5)
			var bt = _batch(_reg[i])
			bt.cyl(_mat("iron"), 0.012, 0.012, 1.1, Vector3(c.x, _fy0[i] + _hgt[i] - 0.6, c.z), Vector3.ZERO, 4)


func _cave_signs() -> void:
	for sg: Array in _lay.get("signs", []):
		var at: Vector3 = sg[1]
		var yaw := float(sg[2])
		var size := float(sg[3])
		var style := str(sg[4])
		var rn := _reg_at(at)
		var parent := _region(rn)
		var face := Vector3(sin(yaw), 0.0, cos(yaw))
		var col := Color(0.85, 0.8, 0.68)
		match style:
			"tour":
				var bt = _batch(rn)
				var w := float(str(sg[0]).length()) * size * 0.68 + 0.4
				var bsize := Vector3(w, size * 2.0, 0.04)
				bt.box(ART.mat("board"), bsize, at - face * 0.03, Vector3(0, yaw, 0))
				col = Color(0.22, 0.12, 0.06)
			"chalk":
				col = Color(0.9, 0.9, 0.84)
			"paint":
				col = Color(0.68, 0.1, 0.06)
		var lab := PROPS._label(parent, str(sg[0]), at, size, col, Vector3(0, yaw, 0))
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## The river: dark water you can't wade, blind white fish, and the sound of it.
func _cave_water() -> void:
	var fish_xf: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	for i in range(_box.size()):
		if _kind[i] != "water":
			continue
		var b: AABB = _box[i]
		var wy := float(_ex(i).get("water", _fy0[i] + 2.5))
		_batch(_reg[i]).box(ART.mat("water"), Vector3(b.size.x + 0.1, 0.02, b.size.z + 0.1), Vector3(b.get_center().x, wy, b.get_center().z))
		for n in range(6):
			var base := Vector3(rng.randf_range(b.position.x + 1.0, b.end.x - 1.0), wy - rng.randf_range(0.2, 0.6), rng.randf_range(b.position.z + 1.0, b.end.z - 1.0))
			_fish_data.append([i, base, rng.randf() * TAU, rng.randf_range(0.3, 0.7), minf(3.0, minf(b.size.x, b.size.z) * 0.3)])
			fish_xf.append(Transform3D(Basis.from_scale(Vector3(2.2, 0.6, 0.8)), base))
	if not fish_xf.is_empty():
		_fish = PROPS._multi(self, ART.fish_mesh(), ART.mat("fish"), fish_xf, PackedColorArray(), false)
		_fish.name = "BlindFish"
	# the river's sound, along the boat's way
	var bd: Dictionary = _lay.get("boat", {})
	var path: Array = bd.get("path", [])
	var last := Vector2.INF
	for p: Vector2 in path:
		if last == Vector2.INF or p.distance_to(last) > 22.0:
			var at := Vector3(p.x, float(bd.get("water", -18.5)) + 0.5, p.y)
			var node := PROPS._node(_region(_reg_at(at)), "RiverSound", at)
			Sfx.attach_loop("river", node, -11.0, 26.0)
			last = p


## The rope bridge over the Pit: the old ropes are still strung across; the planks go on one by one.
func _cave_bridge() -> void:
	if _bridge_i < 0:
		return
	var b: AABB = _box[_bridge_i]
	var deck := _deck[_bridge_i]
	var rn := _reg[_bridge_i]
	var bt = _batch(rn)
	var rope := ART.mat("rope")
	var along_x := b.size.x >= b.size.z
	var length := b.size.x if along_x else b.size.z
	var width := b.size.z if along_x else b.size.x
	var a := Vector3(b.position.x, deck, b.get_center().z) if along_x else Vector3(b.get_center().x, deck, b.position.z)
	var e := Vector3(b.end.x, deck, b.get_center().z) if along_x else Vector3(b.get_center().x, deck, b.end.z)
	var side := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var dir := (e - a).normalized()
	for s: float in [-1.0, 1.0]:
		var off := side * s * (width * 0.5 - 0.15)
		for k in range(6):   # the hand ropes and the foot ropes, sagging a little
			var t0 := k / 6.0
			var t1 := (k + 1) / 6.0
			var sag0 := -sin(t0 * PI) * 0.25
			var sag1 := -sin(t1 * PI) * 0.25
			PROPS._bseg(bt, rope, a.lerp(e, t0) + off + Vector3(0, 1.05 + sag0, 0), a.lerp(e, t1) + off + Vector3(0, 1.05 + sag1, 0), 0.035)
			PROPS._bseg(bt, rope, a.lerp(e, t0) + off + Vector3(0, -0.1 + sag0 * 0.3, 0), a.lerp(e, t1) + off + Vector3(0, -0.1 + sag1 * 0.3, 0), 0.035)
		for end_p: Vector3 in [a - dir * 0.3, e + dir * 0.3]:   # stout posts at both ends
			bt.box(ART.mat("pole"), Vector3(0.16, 1.4, 0.16), end_p + off + Vector3(0, 0.6, 0))
	var planks := int(_lay.get("bridge", {}).get("planks", 8))
	var pl := length / planks
	for k in range(planks):
		var node := Node3D.new()
		node.name = "Plank%d" % k
		_region(rn).add_child(node)
		var pb := PROPS.Batch.new()
		var mid := a + dir * (pl * (k + 0.5))
		var sag := -sin((k + 0.5) / planks * PI) * 0.03
		var sz := Vector3(pl - 0.06, 0.07, width - 0.3) if along_x else Vector3(width - 0.3, 0.07, pl - 0.06)
		pb.box(ART.mat("plank"), sz, mid + Vector3(0, -0.035 + sag, 0))
		pb.bake(node, "Plank")
		node.visible = false
		_plank_nodes.append(node)
	# the deck you walk on, once it's built (until then nothing is there to stand on)
	_bridge_body = PROPS._body(self)
	_bridge_body.name = "BridgeDeck"
	PROPS._shape(_bridge_body, Vector3(b.size.x, 0.3, b.size.z), Vector3(b.get_center().x, deck - 0.15, b.get_center().z))
	_bridge_body.collision_layer = 0


## The tour boat, tied up at the first landing.
func _cave_boat() -> void:
	var bd: Dictionary = _lay.get("boat", {})
	if bd.is_empty():
		return
	var wy := float(bd.get("water", -18.5))
	var path: Array = bd["path"]
	var s := 0.0
	for k in range(path.size()):
		var p: Vector2 = path[k]
		var v := Vector3(p.x, wy, p.y)
		if k > 0:
			s += v.distance_to(_bpts[k - 1])
		_bpts.append(v)
		_bcum.append(s)
	_blen = s
	_bhalf = bd.get("half", Vector2(1.0, 2.8))
	_bspeed = float(bd.get("speed", 3.5))
	var marks: Dictionary = bd.get("points", {})
	for n: String in marks:
		_bmarks[n] = float(marks[n]) * _blen
	# the deck's top level with the landings' floor
	var floor_y := wy + 0.5
	for i in range(_box.size()):
		if _kind[i] != "water" and walkable(i) and _box[i].grow(1.0).has_point(_bpts[0]):
			floor_y = _fy0[i]
	_bdeck = floor_y - wy
	_boat = ART.boat(self, _bhalf, _bdeck)
	var body := PROPS._body(_boat)
	body.name = "BoatDeck"
	PROPS._shape(body, Vector3(_bhalf.y * 2.0 + 0.8, 0.4, _bhalf.x * 2.0), Vector3(0.3, _bdeck - 0.2, 0))
	_boat.global_transform = _boat_xf(0.0)
	process_physics_priority = -10   # (the boat moves before the players do, so it carries whoever is on it)


## The other pieces of the story and the place: the generator, the tour door, the ladder, the workings' fire and
## gas, the mine rails, the knockers' hall, the notebook page and the newspaper.
func _cave_things() -> void:
	var sb := _cave_sb
	# the entrances
	for n: String in _ent:
		var at: Vector3 = local(_ent[n]["cave"])
		var face: Vector3 = _ent[n]["face"]
		var rn := _reg_at(at)
		var bt = _batch(rn)
		var back := at - face * 1.4
		match n:
			"tour":   # an old wooden door in the wall, steps up to it
				var yaw := atan2(face.x, face.z)
				bt.box(_mat("timber"), Vector3(1.6, 2.4, 0.12), back + Vector3(0, 1.2, 0), Vector3(0, yaw, 0))
				bt.box(_mat("plank"), Vector3(1.3, 2.15, 0.08), back + face * 0.06 + Vector3(0, 1.08, 0), Vector3(0, yaw, 0))
				PROPS._label(_region(rn), "TOUR ENTRANCE", back + face * 0.12 + Vector3(0, 2.55, 0), 0.12, Color(0.85, 0.8, 0.68), Vector3(0, yaw, 0))
			"sinkhole":   # a slope of fallen rock and a little grey light from far above
				var rng := RandomNumberGenerator.new()
				rng.seed = 515
				for k in range(14):
					var sc := rng.randf_range(0.3, 0.9)
					bt.ball(_mat("rock"), 1.0, back + Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(0.0, 1.2), rng.randf_range(-0.8, 0.6)), Vector3(sc, sc * 0.7, sc), 7)
				var gl := PROPS._omni(_region(rn), back + Vector3(0, 5.0, 0), Color(0.6, 0.66, 0.75), 0.5, 9.0, 0.6)
				gl.name = "Daylight"
			"mine":   # a ladder up into the old shaft
				var side := face.cross(Vector3.UP).normalized()
				for s: float in [-0.25, 0.25]:
					PROPS._bseg(bt, _mat("timber"), back + side * s, back + side * s + Vector3(0, 4.2, 0), 0.07)
				for k in range(12):
					bt.box(_mat("timber"), Vector3(0.5, 0.05, 0.05) if absf(side.x) > 0.5 else Vector3(0.05, 0.05, 0.5), back + Vector3(0, 0.3 + k * 0.33, 0))
	# rock columns, floor to roof, in the big rooms
	for cl: Array in _lay.get("columns", []):
		var guess := Vector3(float(cl[0]), 0.0, float(cl[1]))
		var ci := -1
		for i in range(_box.size()):
			if _kind[i] == "cave" and Rect2(_box[i].position.x, _box[i].position.z, _box[i].size.x, _box[i].size.z).has_point(Vector2(guess.x, guess.z)):
				ci = i
		if ci >= 0:
			guess.y = floor_at(ci, guess)
			ART.column(_batch(_reg[ci]), sb, guess, _hgt[ci] + 0.6, float(cl[2]))
	# the generator in the entrance hall
	if USE.has("generator"):
		var g: Vector3 = USE["generator"][0]
		var at := g + Vector3(1.3, 0, 0)
		var rn := _reg_at(at)
		ART.generator(_batch(rn), at, 0.0)
		PROPS._shape(sb, Vector3(1.5, 1.0, 0.9), at + Vector3(0, 0.5, 0))
		PROPS._label(_region(rn), "TOUR LIGHTS", at + Vector3(0, 1.15, 0.36), 0.08, Color(0.85, 0.8, 0.68))
		var hn := PROPS._node(_region(rn), "Hum", at + Vector3(0, 0.6, 0))
		_hum = AudioStreamPlayer3D.new()
		_hum.stream = ART.hum()
		_hum.volume_db = -14.0
		_hum.max_distance = 28.0
		_hum.unit_size = 4.0
		_hum.bus = "World"
		hn.add_child(_hum)
	# ladders
	for lad: Array in _lay.get("ladders", []):
		var bot: Vector3 = lad[0]
		var top: Vector3 = lad[1]
		var out: Vector3 = lad[3]
		var side := out.cross(Vector3.UP).normalized()
		var bt = _batch(_reg_at(bot + out * 0.5))
		for s: float in [-0.25, 0.25]:
			PROPS._bseg(bt, _mat("timber"), bot + side * s + out * 0.08, top + side * s + out * 0.08 + Vector3(0, 0.9, 0), 0.07, 0.1)
		var n := int((top.y - bot.y) / 0.32)
		for k in range(n):
			bt.box(_mat("timber"), Vector3(0.5, 0.05, 0.05) if absf(side.x) > 0.5 else Vector3(0.05, 0.05, 0.5), bot.lerp(top, (k + 0.5) / n) + out * 0.1)
	# mine rails (the iron the dancing lights can't cross)
	for sgm: Array in _iron:
		var a := Vector3(float(sgm[0]), float(sgm[2]), float(sgm[1]))
		var e := Vector3(float(sgm[3]), float(sgm[5]), float(sgm[4]))
		ART.mine_rails(_batch(_reg_at((a + e) * 0.5)), a, e)
	# the burning seam: glowing coal, a red glow, smoke
	for hb: Array in _hot:
		var lo := Vector3(float(hb[0]), float(hb[4]) + 1.0, float(hb[2]))
		var hi := Vector3(float(hb[1]), float(hb[5]), float(hb[3]))
		var mid := (lo + hi) * 0.5
		var rn := _reg_at(mid)
		var bt = _batch(rn)
		var rng := RandomNumberGenerator.new()
		rng.seed = 818
		var fy := lo.y - 1.0
		for k in range(26):
			var p := Vector3(rng.randf_range(lo.x, hi.x), fy + 0.05, rng.randf_range(lo.z, hi.z))
			var sc := rng.randf_range(0.15, 0.45)
			bt.ball(ART.mat("ember") if k % 3 == 0 else ART.mat("coal"), 1.0, p, Vector3(sc, sc * 0.5, sc), 6)
		for k in range(10):   # glowing cracks in the wall
			var p := Vector3(hi.x - 0.02, fy + rng.randf_range(0.4, 3.4), rng.randf_range(lo.z, hi.z))
			bt.box(ART.mat("ember"), Vector3(0.04, rng.randf_range(0.05, 0.12), rng.randf_range(0.6, 2.0)), p)
		var glow := PROPS._omni(_region(rn), Vector3(mid.x, fy + 1.4, mid.z), Color(1.0, 0.35, 0.12), 2.2, 13.0, 0.9)
		glow.name = "SeamGlow"
		_glows.append(glow)
		var smoke := _haze(_region(rn), Vector3(mid.x, fy + 2.0, mid.z), Vector3((hi.x - lo.x) * 0.5, 1.2, (hi.z - lo.z) * 0.5), Color(0.15, 0.13, 0.12, 0.12))
		smoke.name = "Smoke"
	# bad air: a little haze you can just see in your light
	for gb: Array in _gas:
		if gb.size() < 6:
			continue
		var c := Vector3((float(gb[0]) + float(gb[1])) * 0.5, float(gb[4]) + 2.2, (float(gb[2]) + float(gb[3])) * 0.5)
		_haze(_region(_reg_at(c)), c, Vector3((float(gb[1]) - float(gb[0])) * 0.5, 1.0, (float(gb[3]) - float(gb[2])) * 0.5), Color(0.55, 0.62, 0.45, 0.07))
	# story spots' bits: a notebook page, an old newspaper, the knockers' table of bread, the miners' marks
	for k: String in ["notebook_page", "newspaper"]:
		if USE.has(k):
			var at: Vector3 = USE[k][0]
			var bt = _batch(_reg_at(at))
			var p := at + Vector3(0.7, 0.0, 0.0)
			bt.ball(_mat("rock"), 1.0, p + Vector3(0, 0.2, 0), Vector3(0.45, 0.35, 0.4), 7)
			bt.box(Mats.solid(Color(0.86, 0.84, 0.74), 0.95), Vector3(0.22, 0.01, 0.28), p + Vector3(0, 0.52, 0), Vector3(0, 0.4, 0.1))
	if USE.has("bread_table"):
		var at: Vector3 = USE["bread_table"][0]
		ART.bread_table(_batch(_reg_at(at)), sb, at + Vector3(0, 0, 1.2))
	if USE.has("breakthrough"):
		var at: Vector3 = USE["breakthrough"][0]
		var bt = _batch(_reg_at(at))
		var wood := _mat("timber")
		for k in range(3):   # broken timber sets where the miners came through
			bt.box(wood, Vector3(0.2, 2.6, 0.2), at + Vector3(-2.8, 1.2, -3.0 + k * 2.4), Vector3(0.0, 0.0, 0.25 * (k - 1)))
		bt.box(wood, Vector3(0.22, 0.22, 6.0), at + Vector3(-2.6, 2.5, -0.6), Vector3(0.3, 0.0, 0.1))
		PROPS._label(_region(_reg_at(at)), "No. 4 HEADING  —  BROKE THROUGH HERE", at + Vector3(-4.97, 2.2, 0.0), 0.12, Color(0.68, 0.1, 0.06), Vector3(0, PI * 0.5, 0))
	# the knockers' hall: hundreds of tiny lights, and a faint green-blue glow
	for i in range(_box.size()):
		if str(PIECES[i][0]) == "hall":
			var b: AABB = _box[i]
			var mm := ART.tiny_lights(_region(_reg[i]), b, 420, 4242)
			mm.name = "TinyLights"
			for at: Vector3 in [Vector3(b.get_center().x - 10.0, _fy0[i] + 9.0, b.get_center().z), Vector3(b.get_center().x + 10.0, _fy0[i] + 9.0, b.get_center().z + 4.0)]:
				var gl := PROPS._omni(_region(_reg[i]), at, Color(0.55, 0.95, 0.8), 0.7, 24.0, 0.6)
				gl.name = "KnockerGlow"


var _glows: Array = []


func _haze(parent: Node3D, at: Vector3, ext: Vector3, col: Color) -> CPUParticles3D:
	var haze := CPUParticles3D.new()
	haze.position = at
	haze.amount = 30
	haze.lifetime = 9.0
	haze.preprocess = 9.0
	haze.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	haze.emission_box_extents = ext
	haze.direction = Vector3(0, 1, 0)
	haze.spread = 180.0
	haze.initial_velocity_min = 0.02
	haze.initial_velocity_max = 0.15
	haze.gravity = Vector3.ZERO
	haze.scale_amount_min = 1.6
	haze.scale_amount_max = 3.2
	haze.color = col
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.material = PROPS._smoke_mat()
	haze.mesh = q
	parent.add_child(haze)
	return haze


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
# a cave
var _hot_t := 0.0
var _hot_told := false
var _wet_t := 0.0
var _cave_told := false
var _unlit := {}                 # groups the story switched off again
var _bsync_t := 0.0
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
	if not _line:
		return _cave_interact(p)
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
	if not _line:
		_cave_use(me, what)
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
	if _line and Settings.part2 and not _kit_sent and Profile.count("headlamp") > 0 and Profile.count("canary") > 0 and not game.flags.has("deep_kit"):
		_kit_sent = true
		game.request_flag("deep_kit")


## Cryptid Forest 2's second chapter, until someone answers: the lamp room's phone is ringing.
func phone_rings() -> bool:
	return _line and Settings.part2 and game != null and game.chapter == Story.P2 + 1 and not game.flags.has("wade_phone")


## Wade on the line: a crackle, three knocks, his voice, the password, and what to do.
func _wade_call() -> void:
	if _calling:
		return
	_calling = true
	_ring_t = 99.0
	var lines := [
		[0.0, "You lift the old phone. Crackling... then three slow knocks, far down the line. Knock. Knock. Knock."],
		[4.5, "And a voice, far away: \"...Hello? Is somebody there? Tell Earl it's Wade! Tell him... it's MUD SOUP. He'll know.\""],
		[12.0, "\"I'm way down under Cinder Gap, with the little ones. I can't get back up the way I came. Bring the old train!\""],
		[19.5, "\"The tunnel up to the main line is caved in, in a side tunnel just south of the lamp room. Blow it open and the train can come down. Tell Earl... mud soup...\" Click. The line goes dead."],
	]
	Sfx.play("rain", -22.0, 2.0)
	for k in range(3):
		game._later(1.3 + k * 0.8, func() -> void: Sfx.play("knock", -10.0, 0.8))
	for i in lines.size():
		var ln: Array = lines[i]
		game._later(maxf(0.01, float(ln[0])), func() -> void:
			if i > 0:
				Voices.say("wade_phone%d" % i)
			game.hud.message(str(ln[1]), Color(0.95, 0.85, 0.45), 9.0))
	game._later(29.0, func() -> void:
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
	if not _line:
		return {}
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
	if not _line:
		return _cave_guide()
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
			return {"text": "Chapter complete! Explore, hunt, or go back down the Deep Line. More of Part 2 is coming.", "pos": Vector3.INF}
		if me and not World.is_deep(me.global_position) and game.flags.has("wade_cap"):
			return {"text": "Go and tell Earl that Wade is alive. He's waiting at the station (follow the railroad).", "pos": world.locations.get("station", Vector3.INF)}
		return {"text": "Ride the cage lift in the big tunnel down to the Deep Line.", "pos": top_cage}
	var text := str(st["text"]).replace(" (purple light)", " (yellow light)").replace("Part 2 preview: ", "").replace("Side quest: ", "")
	return {"text": text, "pos": st["pos"]}


## Cryptid Forest 2's goal list (the top-left of the screen).
func goals() -> Array:
	if not _line:
		return []
	var f: Dictionary = game.flags
	return [
		{"text": "Ride the cage lift down to the Deep Line", "done": f.has("deep_down")},
		{"text": "Take a miner's headlamp and Pip the canary", "done": Profile.count("headlamp") > 0 and Profile.count("canary") > 0},
		{"text": "Find out where Wade went", "done": f.has("wade_cap")},
		{"text": "Tell Earl that Wade is alive", "done": f.has("earl_told")},
	] + game.side_steps().map(func(st: Dictionary) -> Dictionary: return {"text": str(st["text"]), "done": false, "side": true})


# ---------- the lift (or a cave's entrance): a fade to black, the cage rattling (or footsteps), and you're there
func _ride(me: Player, to: Vector3, face: Vector3, down: bool, ent: String = "") -> void:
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
	var cage := ent == "" or (ent == "tour" and Settings.arg("cave", "") == "cinder")   # (the test's cage lift)
	if cage:
		game.hud.message("The cage rattles %s through the dark..." % ("down" if down else "up"), Color(0.85, 0.8, 0.68), 3.0)
	else:
		game.hud.message(_ent_msg(ent, down), Color(0.85, 0.8, 0.68), 3.0)
	if _line and down and not game.flags.has("deep_down"):
		game.request_flag("deep_down")
	me.teleport(to + Vector3(0, 0.2, 0), atan2(-face.x, -face.z))
	for k in range(4):
		if cage:
			Sfx.play("thump", -10.0 - k * 2.0, 0.6)
		else:
			Sfx.play("step", -8.0 - k * 2.0, 0.8)
		await get_tree().create_timer(0.35, true).timeout
	Sfx.play("door", -2.0, 0.5)
	if _line and down and not game.flags.has("wade_cap"):
		game.hud.big_title("The Deep Line", "Part 2" if Settings.part2 else "Under the mountain")
	elif not _line and down and not _cave_told:
		_cave_told = true
		game.hud.big_title(str(_lay.get("title", "The cave under Cinder Gap")), "Part 2")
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
	if not _line:
		_send_cave(id)   # (and a cave's boat, lights and spots)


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
	var hot := false
	if not _line:
		hot = _cave_tick(delta, me)
	if not deep:
		_label.visible = false
		return
	var gas := in_gas(p) and me.alive()
	var pip := Profile.count("canary") > 0
	# the gas: grace, then coughing that hurts; it clears slowly once you're out
	if gas:
		_gas_t += delta * me.gas_harm()   # (a gas mask: 0, never hurts; the Caver skill: slower)
		var grace := 18.0 if game.diff_id == "easy" else 12.0
		if _gas_t > grace:
			me._hurt_self((1.0 if game.diff_id == "easy" else 2.0) * delta * me.gas_harm())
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
	elif hot:
		_show("TOO HOT! The coal is burning under the floor here. Back away!", Color(1.0, 0.5, 0.3))
	elif wisps:
		_show("The dancing lights! Stand on the iron rails: they can't cross iron", Color(0.6, 1.0, 0.85))
	elif not _line and in_safe(p) and not _safe_static(p):
		_show("The tour lights are on in here: monsters keep out of lit rooms", Color(1.0, 0.85, 0.55))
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


func _safe_static(p: Vector3) -> bool:
	var l := local(p)
	for s: Array in _safe:
		if l.x >= float(s[0]) and l.x <= float(s[1]) and l.z >= float(s[2]) and l.z <= float(s[3]):
			return true
	for i in range(_box.size()):
		if _litg[i] == "always" and _box[i].grow(0.1).has_point(l + Vector3(0, 0.5, 0)):
			return true
	return false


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
		_gang_cd = maxf(_gang_cd, game.now + 60.0)
		_beast_cd = maxf(_beast_cd, game.now + 25.0)   # someone just came down: a moment to look round
	_empty_t = 0.0
	# the Beast of Bladenboro: one at a time (two with three or more down here)
	var limit := 2 if down.size() >= 3 else 1
	if beasts < limit and _gang == 0 and game.now > _beast_cd and randf() < 0.4 * float(game.diff.get("spawn", 1.0)):
		var who: Player = down[randi() % down.size()]
		var at := random_point(who.global_position, 30.0, 75.0, true)
		if at != Vector3.INF:
			var clear := true
			for pl: Player in down:
				if pl.global_position.distance_to(at) < 26.0:
					clear = false
			if clear:
				game.spawn_creature("bladenboro", at)
	_blackdamp_tick(down, beasts)
	# the dancing lights' trick: a train lamp coming down the line, when someone nears the cavern
	if _line and _light == null and game.now > _light_next:
		for pl: Player in down:
			var l := local(pl.global_position)
			if l.z < -78.0 and l.z > -126.0:
				start_light(pl.global_position)
				break


## Host: the Blackdamp gang, a few evil dwarfs in the dark: one small group at a time, never together with the Beast,
## far apart in time, and never in the lit rooms, the friendly knockers' hall or the middle of the lights' attack.
var _gang := 0
var _gang_cd := 70.0
func _blackdamp_tick(down: Array, beasts: int) -> void:
	var n := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		n += int(c.type == "dwarf" and c.deep_born and c.state != Creature.DEAD)
	if _gang > 0 and n == 0:
		_gang_cd = game.now + 210.0
	_gang = n
	if n > 0 or beasts > 0 or game.now < _gang_cd or game._boss_cid != 0 or _light != null or not _wisps.is_empty() \
			or (game.saga and game.saga._hall_left > 0.0) or randf() > 0.3 * float(game.diff.get("spawn", 1.0)):
		return
	var who: Player = down[randi() % down.size()]
	var at := random_point(who.global_position, 24.0, 55.0, true)
	if at == Vector3.INF or _piece_kind(at) == "hall":
		return
	for pl: Player in down:
		if pl.global_position.distance_to(at) < 20.0:
			return
	for i in range(2 if game.diff_id == "easy" else 3):
		var p := at + Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))
		game.spawn_creature("dwarf", p if contains(p) else at)
	_gang = 3
	if not game.flags.has("blackdamp"):
		game.flags["blackdamp"] = true
		for pl: Player in down:
			game._tell.rpc_id(pl.peer_id, "Heavy boots in the dark, and green lamps... The Blackdamp gang! They're no friends of the little ones, or of you.")


func _piece_kind(p: Vector3) -> String:
	var i := piece_at(p, 0.0)
	return str(PIECES[i][0]) if i >= 0 and i < PIECES.size() else ""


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


# ================================================================ a natural cave at play
## What E does here: the entrances (up top and down here), the boat, and the USE spots.
func _cave_interact(p: Vector3) -> Dictionary:
	if not World.is_deep(p):
		for n: String in _ent:
			var sp: Vector3 = _ent[n]["surface"]
			if sp != Vector3.INF and p.distance_to(sp) < 1.5:
				return {"key": "cave_in_" + n, "kind": "deep", "what": "in:" + n, "text": _ent_text(n, true)}
		return {}
	for n: String in _ent:
		var cp: Vector3 = _ent[n]["cave"]
		if Vector2(p.x - cp.x, p.z - cp.z).length() < 1.5 and absf(p.y - cp.y) < 2.0:
			return {"key": "cave_out_" + n, "kind": "deep", "what": "out:" + n, "text": _ent_text(n, false)}
	# the boat: standing in it, or on the landing beside it
	if _boat and _bdir == 0 and not spot_off.has("boat"):
		var bl: Vector3 = _boat.global_transform.affine_inverse() * p
		if absf(bl.x) < _bhalf.y + 0.4 and absf(bl.z) < _bhalf.x + 2.4 and bl.y > _bdeck - 1.0 and bl.y < _bdeck + 2.0:
			var tb := interact_text("boat")
			if tb.begins_with("E  "):
				return {"key": "cave_boat", "kind": "deep", "what": "boat", "text": tb}
			return {"key": "cave_x", "kind": "none", "text": tb}
	for k: String in USE:
		if k == "boat" or spot_off.has(k):
			continue
		var at: Vector3 = points[k]
		if Vector2(p.x - at.x, p.z - at.z).length() < float(USE[k][1]) and absf(p.y - at.y) < 2.0:
			var text := interact_text(k)
			if text == "":
				continue
			if text.begins_with("E  ") or text.begins_with("Press E  "):
				var t := {"key": "cave_" + k, "kind": "deep", "what": k, "text": text}
				if text.begins_with("Press E  "):   # (held: the bar fills while you stay close)
					t["hold"] = 0.8
				return t
			return {"key": "cave_x", "kind": "none", "text": text}
	return {}


func _cave_use(me: Player, what: String) -> void:
	if what.begins_with("in:"):
		var n := what.substr(3)
		_ride(me, _ent[n]["cave"], _ent[n]["face"], true, n)
		return
	if what.begins_with("out:"):
		var n := what.substr(4)
		var sp: Vector3 = _ent[n]["surface"]
		if sp == Vector3.INF:
			game.hud.message("That way up isn't open yet.", Color(1, 0.7, 0.4), 4.0)
			return
		_ride(me, sp, _ent[n]["sface"], false, n)
		return
	spot_pressed.emit(what)
	match what:
		"generator":
			if not game.flags.has("cave_power"):
				_gen_req.rpc_id(1)
		"pit_bridge":
			if not bridge_built() and Profile.count("plank") > 0:
				_plank_req.rpc_id(1)
		"boat":
			if _bdir == 0:
				_boat_req.rpc_id(1)
		_:
			var flavour := {
				"notebook_page": "A torn page from a notebook, soggy with cave water.",
				"newspaper": "An old newspaper, brown and stiff with age.",
				"breakthrough": "Pick marks in the rock, and old timbers: this is where the coal miners broke into the cave.",
				"bread_table": "A tiny table with fresh loaves of bread on it. Fresh? Down here?",
				"danny_lights": "A crack in the rock. Little lights dance behind it...",
				"wade": "Someone has been sleeping here.",
			}
			if flavour.has(what) and not spot_text.has(what):
				game.hud.message(str(flavour[what]), Color(0.95, 0.85, 0.45), 6.0)
	_spot_req.rpc_id(1, what)


func _ent_text(n: String, down: bool) -> String:
	if n == "tour" and down and Settings.arg("cave", "") == "cinder":
		return "E  Take the cage lift down (test: the cave under Cinder Gap)"
	match n:
		"tour": return "E  Go down through the tour door (Cinder Gap Cavern)" if down else "E  Go up the steps to the Cavern Tours lodge"
		"sinkhole": return "E  Climb down into the sinkhole" if down else "E  Climb up the sinkhole to the woods"
		"mine": return "E  Climb down the old mine shaft" if down else "E  Climb the shaft's ladder up to the mine office"
	return "E  Go in" if down else "E  Go out"


func _ent_msg(n: String, down: bool) -> String:
	match n:
		"tour": return "Down the old tour steps, into the cold and the dark..." if down else "Up the steps, out through the lodge's back door..."
		"sinkhole": return "You slide down the loose rocks into the dark..." if down else "You scramble up the sinkhole, roots and rocks, toward the sky..."
		"mine": return "Rung by rung, down the old mine shaft..." if down else "Rung by rung, up the old mine shaft..."
	return "..."


## What NEXT says in a cave until the story has its own words (the story's chapters normally say it).
func _cave_guide() -> Dictionary:
	var me: Player = game.local_player
	if me and not World.is_deep(me.global_position):
		return {"text": "Go down into the cave (yellow light).", "pos": top_cage}
	if not game.flags.has("cave_power") and points.has("generator"):
		return {"text": "Start the old generator in the entrance hall: the tour lights come on (yellow light).", "pos": points["generator"]}
	return {"text": "Explore the cave. Lit rooms are safe.", "pos": Vector3.INF}


# ---------- the generator and the tour lights
@rpc("any_peer", "call_local", "reliable")
func _gen_req() -> void:
	if multiplayer.is_server():
		generator_on(game._sender())


## Host: the generator starts and the tour lights come on, room by room (lit rooms keep monsters out). `by`: who
## pulled the cord (gets the credit).
func generator_on(by: int = 1) -> void:
	if not multiplayer.is_server() or game.flags.has("cave_power") or _lights.is_empty():
		return
	_power_up.rpc(true)
	game.set_flag("cave_power", by)
	game.announce("%s pulled the cord: the old generator coughs, then hums... and the tour lights come on, room by room! Monsters keep out of lit rooms." % Net.player_name(by),
		Color(1.0, 0.85, 0.55), 9.0)
	game.save_campaign()


@rpc("authority", "call_local", "reliable")
func _power_up(stagger: bool) -> void:
	if _power:
		return
	_power = true
	if _hum:
		_hum.play()
		if stagger:
			Sfx.play_at("thump", _hum.global_position, 2.0, 0.5, 40.0)
	var order: Array = _lay.get("light_order", _lights.keys())
	for k in range(order.size()):
		var g: String = order[k]
		if _unlit.has(g):
			continue
		if stagger:
			game._later(0.9 + k * LIGHT_GAP, func() -> void: _light_group(g, true))
		else:
			_light_group(g, false)


func _light_group(g: String, sound: bool) -> void:
	if _lit.has(g):
		return
	_lit[g] = true
	_unlit.erase(g)
	var ls: Array = _lights.get(g, [])
	for l: OmniLight3D in ls:
		l.visible = true
	var mi: MeshInstance3D = _bulbs.get(g)
	if mi:
		mi.material_override = ART.mat("bulb_on")
	if sound and not ls.is_empty():
		var at: Vector3 = (ls[0] as Node3D).global_position
		Sfx.play_at("click", at, 4.0, 0.55, 60.0)
		Sfx.play_at("thump", at, -6.0, 1.6, 40.0)
	lights_on.emit(g)


## Host: switch a group of lights on or off for everyone (the story: a lamp blows, the knockers light a room).
func set_lit(group: String, on: bool) -> void:
	if multiplayer.is_server():
		_lit_set.rpc(group, on)


@rpc("authority", "call_local", "reliable")
func _lit_set(g: String, on: bool) -> void:
	if on:
		_light_group(g, true)
		return
	_lit.erase(g)
	_unlit[g] = true
	for l: OmniLight3D in _lights.get(g, []):
		l.visible = false
	var mi: MeshInstance3D = _bulbs.get(g)
	if mi:
		mi.material_override = null


func generator_running() -> bool:
	return _power


# ---------- the rope bridge over the Pit
@rpc("any_peer", "call_local", "reliable")
func _plank_req() -> void:
	if not multiplayer.is_server() or bridge_built():
		return
	var by: int = game._sender()
	_plank_taken.rpc_id(by)
	build_bridge(by)


## The host took your plank for the bridge.
@rpc("authority", "call_local", "reliable")
func _plank_taken() -> void:
	Profile.take_item("plank", 1)
	Profile.save_profile()


func _plank_count() -> int:
	return int(_lay.get("bridge", {}).get("planks", 8))


## Host: one more plank on the rope bridge over the Pit (`by`: who laid it). The last one opens the way across.
func build_bridge(by: int = 1) -> void:
	if not multiplayer.is_server() or bridge_built() or _bridge_i < 0:
		return
	var need := _plank_count()
	var n := mini(need, int(game.flags.get("cave_planks", 0)) + 1)
	game.flags["cave_planks"] = n
	_planks_set.rpc(n)
	var who := Net.player_name(by) if by > 0 else "Someone"
	if n >= need:
		game.set_flag("cave_bridge", by)
		game.announce("%s laid the last plank: the rope bridge over the Pit is done! Hold on to the ropes and walk across." % who, Color(0.95, 0.85, 0.45), 9.0)
		game._award.rpc(80, "Built the rope bridge")
	else:
		game.announce("%s laid a plank on the rope bridge. %d more to go." % [who, need - n], Color(0.95, 0.85, 0.45), 5.0)
	game.save_campaign()


func bridge_built() -> bool:
	return game != null and game.flags.has("cave_bridge")


@rpc("authority", "call_local", "reliable")
func _planks_set(n: int) -> void:
	game.flags["cave_planks"] = n
	_show_planks(n, true)


func _show_planks(n: int, sound: bool) -> void:
	for k in range(_plank_nodes.size()):
		_plank_nodes[k].visible = k < n
	if sound and n > _planks and n - 1 < _plank_nodes.size():
		var mi := _plank_nodes[n - 1].get_child(0) as MeshInstance3D
		var pos := global_position + _box[_bridge_i].get_center()
		if mi:
			pos = mi.global_transform * mi.get_aabb().get_center()
		Sfx.play_at("thump", pos, -2.0, 0.8, 40.0)
		Sfx.play_at("craft", pos, -4.0, 1.0, 40.0)
	_planks = n


## A shut piece's flag is set: its plugs go, and creatures can route through it.
func _unseal(i: int) -> void:
	_shut.erase(i)
	for nd: Node3D in _plugs.get(i, []):
		if is_instance_valid(nd):
			nd.queue_free()
	_plugs.erase(i)
	if i == _bridge_i and _bridge_body:
		_bridge_body.collision_layer = GameData.L_WORLD
	_plan_routes()


# ---------- the tour boat: it follows the river by itself; the host starts and stops it, everyone sees it
@rpc("any_peer", "call_local", "reliable")
func _boat_req() -> void:
	if multiplayer.is_server():
		boat_start()


## Host: the boat pushes off: downstream from the first landing, or back up from the far one.
func boat_start() -> void:
	if not multiplayer.is_server() or _boat == null or _bdir != 0:
		return
	_boat_state.rpc(boat_s, -1 if boat_s >= _blen - 0.5 else 1)


## Host: the boat stops where it is (the Rawhead rocks it; the story starts it again with boat_start).
func boat_stop() -> void:
	if multiplayer.is_server() and _boat != null:
		_boat_state.rpc(boat_s, 0)


## 0 at the first landing .. 1 at the far one.
func boat_progress() -> float:
	return boat_s / _blen if _blen > 0.0 else 0.0


func boat_moving() -> bool:
	return _bdir != 0


## Is the local player in the boat?
func aboard() -> bool:
	return _aboard


## A named point along the ride (0..1): boat_point(name) fires on every computer as the boat passes it.
func boat_mark(n: String, at: float) -> void:
	_bmarks[n] = clampf(at, 0.0, 1.0) * _blen


## Where the boat is (world), and the spot beside it on its landing.
func boat_pos() -> Vector3:
	return _boat.global_position if _boat else Vector3.INF


@rpc("authority", "call_local", "reliable")
func _boat_state(s: float, dir: int) -> void:
	if dir != 0 and _bdir == 0:
		_bfired.clear()
		if _boat:
			Sfx.play_at("door", _boat.global_position, -2.0, 0.45, 30.0)
			Sfx.play_at("rock", _boat.global_position, -10.0, 0.5, 30.0)
	boat_s = s
	_bdir = dir


@rpc("authority", "call_remote", "unreliable_ordered")
func _boat_sync(s: float, dir: int) -> void:
	if dir == _bdir and absf(s - boat_s) < 4.0:
		boat_s = lerpf(boat_s, s, 0.5)   # (a little drift: ease toward the host's)
	else:
		boat_s = s
		_bdir = dir


## The boat's place along the river `s` metres from the first landing (bow forward, level).
func _boat_xf(s: float) -> Transform3D:
	var p := _path_at(s)
	var d := _path_at(minf(s + 1.6, _blen)) - _path_at(maxf(s - 1.6, 0.0))
	var yaw := atan2(-d.z, d.x) if Vector2(d.x, d.z).length() > 0.01 else 0.0
	return Transform3D(Basis(Vector3.UP, yaw), global_position + p)


func _path_at(s: float) -> Vector3:
	if _bpts.size() < 2:
		return _bpts[0] if _bpts.size() == 1 else Vector3.ZERO
	s = clampf(s, 0.0, _blen)
	var k := 1
	while k < _bcum.size() - 1 and _bcum[k] < s:
		k += 1
	var seg := maxf(_bcum[k] - _bcum[k - 1], 0.001)
	return _bpts[k - 1].lerp(_bpts[k], clampf((s - _bcum[k - 1]) / seg, 0.0, 1.0))


func _physics_process(delta: float) -> void:
	if _boat == null or game == null:
		return
	var prev := _boat.global_transform
	if _bdir != 0:
		var s0 := boat_s
		boat_s = clampf(boat_s + _bdir * _bspeed * delta, 0.0, _blen)
		for n: String in _bmarks:
			var m: float = _bmarks[n]
			if not _bfired.has(n) and ((s0 < m and boat_s >= m) or (s0 > m and boat_s <= m)):
				_bfired[n] = true
				boat_point.emit(n)
		var done := (_bdir > 0 and boat_s >= _blen) or (_bdir < 0 and boat_s <= 0.0)
		if multiplayer.is_server():
			_bsync_t -= delta
			if _bsync_t <= 0.0 and not done:
				_bsync_t = 1.0
				_boat_sync.rpc(boat_s, _bdir)
		if done:
			var was := _bdir
			_bdir = 0
			if multiplayer.is_server():
				_boat_state.rpc(boat_s, 0)
			Sfx.play_at("thump", _boat.global_position, -4.0, 0.5, 30.0)
			boat_point.emit("end" if was > 0 else "start")
	var xf := _boat_xf(boat_s)
	_boat.global_transform = xf
	# carry whoever's standing in it (each computer carries its own player; the others' positions come over the net)
	var me: Player = game.local_player
	if me == null or not is_instance_valid(me) or me.climbing or me.riding:
		_aboard = false
		return
	var lp: Vector3 = prev.affine_inverse() * me.global_position
	_aboard = absf(lp.x) < _bhalf.y + 0.35 and absf(lp.z) < _bhalf.x + 0.3 and lp.y > _bdeck - 0.6 and lp.y < _bdeck + 1.6
	if not _aboard or prev.is_equal_approx(xf):
		return
	if _bdir != 0:   # under way: you can't step off into the river
		lp.x = clampf(lp.x, -_bhalf.y + 0.45, _bhalf.y - 0.45)
		lp.z = clampf(lp.z, -_bhalf.x + 0.4, _bhalf.x - 0.4)
	me.global_position = xf * lp
	me.yaw += xf.basis.get_euler().y - prev.basis.get_euler().y


# ---------- USE spots the story turns on and off
@rpc("any_peer", "call_local", "reliable")
func _spot_req(what: String) -> void:
	if not multiplayer.is_server():
		return
	var by: int = game._sender()
	spot_used.emit(what, by)
	if on_use.has(what):
		(on_use[what] as Callable).call(by)


## Host: switch a USE spot on or off for everyone (off: no prompt, and E does nothing there).
func set_spot(n: String, available: bool) -> void:
	if multiplayer.is_server():
		_spot_set.rpc(n, available)


@rpc("authority", "call_local", "reliable")
func _spot_set(n: String, available: bool) -> void:
	if available:
		spot_off.erase(n)
	else:
		spot_off[n] = true


## Host: the story's own words for a USE spot's prompt, for everyone ("E  ..." makes it something to press;
## "" goes back to the default).
func set_interact_text(n: String, text: String) -> void:
	if multiplayer.is_server():
		_spot_text_set.rpc(n, text)


@rpc("authority", "call_local", "reliable")
func _spot_text_set(n: String, text: String) -> void:
	if text == "":
		spot_text.erase(n)
	else:
		spot_text[n] = text


## What the prompt says at a USE spot right now (the story's words if it set some).
func interact_text(n: String) -> String:
	if spot_text.has(n):
		return str(spot_text[n])
	match n:
		"generator":
			return "The old generator hums. The tour lights are on." if game.flags.has("cave_power") else "Press E  Pull the old generator's starter cord (the tour lights)"
		"pit_bridge":
			var left := _plank_count() - _planks
			if bridge_built():
				return ""
			if Profile.count("plank") > 0:
				return "Press E  Lay a plank on the rope bridge (%d to go)" % left
			return "The rope bridge over the Pit has no planks (%d to go). Bring planks!" % left
		"boat":
			if _bdir != 0:
				return ""
			return "E  Push off in the tour boat (back up the river)" if boat_s >= _blen - 0.5 else "E  Push off in the tour boat (down the river)"
		"notebook_page": return "E  Pick up the torn notebook page"
		"newspaper": return "E  Pick up the old newspaper"
		"danny_lights": return "E  Look into the crack in the rock"
		"breakthrough": return "E  Look at the old miners' marks"
		"bread_table": return "E  Look at the little table"
		"wade": return "E  Talk to Wade"
	return "E  Look"


## Host: everything a friend who just joined needs to see the cave as it is (the boat, the lights, the spots).
func _send_cave(id: int) -> void:
	if _boat:
		_boat_state.rpc_id(id, boat_s, _bdir)
	for n: String in spot_off:
		_spot_set.rpc_id(id, n, false)
	for n: String in USE:
		if not spot_off.has(n):
			_spot_set.rpc_id(id, n, true)
	for n: String in spot_text:
		_spot_text_set.rpc_id(id, n, str(spot_text[n]))
	for g: String in _lit:
		_lit_set.rpc_id(id, g, true)
	for g: String in _unlit:
		_lit_set.rpc_id(id, g, false)


# ---------- every frame (a cave): what the flags say, what's drawn, the river, the heat
## Returns true while the local player is standing on burning coal.
func _cave_tick(delta: float, me: Player) -> bool:
	# the shared state, from the flags (also how a game loaded, or a friend who joined, catches up)
	if game.flags.has("cave_power") and not _power:
		_power_up(false)
	var want := _plank_count() if bridge_built() else int(game.flags.get("cave_planks", 0))
	if _bridge_i >= 0 and want != _planks:
		_show_planks(want, false)
	for i: int in _shut.keys():
		if game.flags.has(str(_shut[i])):
			_unseal(i)
	_regions_tick(delta)
	_fish_tick(delta)
	for g: OmniLight3D in _glows:
		if g.is_visible_in_tree():
			g.light_energy = 2.0 + sin(game.now * 7.3 + g.position.x) * 0.25 + sin(game.now * 17.0) * 0.15
	var p := me.global_position
	if not World.is_deep(p) or not me.alive() or me.climbing:
		_hot_t = 0.0
		return false
	# the river's too deep and cold: anyone who falls in scrambles straight back out
	var i := piece_at(p, 0.0)
	if i >= 0 and _kind[i] == "water" and not _aboard:
		var wy := float(_ex(i).get("water", _fy0[i] + 2.5)) + global_position.y
		if p.y < wy + 0.25:
			_wet_t += delta
			if _wet_t > 0.35:
				_wet_t = 0.0
				me.teleport(nearest_open(p), me.yaw)
				Sfx.play("breath", -2.0, 1.3)
				game.hud.message("SPLASH! The river is too deep and cold to swim. You scramble back out onto the rocks.", Color(0.6, 0.85, 1.0), 6.0)
	else:
		_wet_t = 0.0
	# the burning seam: hot underfoot
	var hot := in_hot(p)
	if hot:
		_hot_t += delta
		if _hot_t > 1.2:
			me._hurt_self((1.5 if game.diff_id == "easy" else 4.0) * delta)
			me.last_hurt = "heat"
			if fmod(_hot_t, 1.6) < delta:
				game.hud.hurt_flash(0.12)
		if not _hot_told:
			_hot_told = true
			game.hud.message("Ow, the floor is HOT! The old coal is still burning down here. Keep moving!", Color(1.0, 0.55, 0.35), 6.0)
	else:
		_hot_t = maxf(0.0, _hot_t - delta * 2.0)
		if _hot_t <= 0.0:
			_hot_told = false
	return hot


## Draw only what's near: the region you're in, the ones that open into it, and any whose rock is within 12 m.
func _regions_tick(delta: float) -> void:
	_vis_t -= delta
	if _vis_t > 0.0:
		return
	_vis_t = 0.25
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var show := {}
	if World.is_deep(cp):
		var l := local(cp)
		var i := piece_at(cp, 0.6)
		if i >= 0:
			show[_reg[i]] = true
			for r: String in _reg_adj.get(_reg[i], {}):
				show[r] = true
		for r: String in _reg_box:
			var bx: AABB = _reg_box[r]
			var q := Vector3(clampf(l.x, bx.position.x, bx.end.x), clampf(l.y, bx.position.y, bx.end.y), clampf(l.z, bx.position.z, bx.end.z))
			if q.distance_to(l) < 12.0:
				show[r] = true
	for r: String in _regions:
		(_regions[r] as Node3D).visible = show.has(r)
	if _fish:
		var fv := false
		for fd: Array in _fish_data:
			if show.has(_reg[int(fd[0])]):
				fv = true
				break
		_fish.visible = fv
	if _boat:
		_boat.visible = World.is_deep(cp)


## Which regions are being drawn right now (frame-time reports).
func regions_shown() -> Array:
	var out: Array = []
	for r: String in _regions:
		if (_regions[r] as Node3D).visible:
			out.append(r)
	return out


## The blind white fish: slow loops under the water (only while you can see the river).
func _fish_tick(delta: float) -> void:
	if _fish == null or not _fish.visible:
		return
	_fish_t -= delta
	if _fish_t > 0.0:
		return
	_fish_t = 0.066
	var mm := _fish.multimesh
	var t: float = game.now
	for k in range(_fish_data.size()):
		var fd: Array = _fish_data[k]
		var base: Vector3 = fd[1]
		var ph: float = float(fd[2]) + t * float(fd[3])
		var r: float = fd[4]
		var pos := base + Vector3(cos(ph) * r, sin(ph * 2.3) * 0.06, sin(ph) * r * 0.6)
		var dir := Vector3(-sin(ph) * r, 0.0, cos(ph) * r * 0.6)
		if dir.length() < 0.01:
			dir = Vector3.FORWARD
		mm.set_instance_transform(k, Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP) * Basis.from_scale(Vector3(0.8, 0.6, 2.2)), pos))
