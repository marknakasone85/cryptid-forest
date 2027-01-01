extends RefCounted
## Cinder Gap: the valley over the mountain where Cryptid Forest 2 goes after its first chapters (DESIGN.md,
## "Cryptid Forest 2, the whole game"). Built on the same ground, trees, water, sky and weather code as Hollow
## Creek (World._build_cinder), with Terrain's "cinder" profile: the whole valley sits higher, and Sinking Creek
## runs at the bottom of a deep gorge that ends where the creek runs into the hill.
##
## The railway comes out of the Deep Line's tunnel at the north end (Number 9 came that way), runs down the west
## side past the station yard (the safe place, like town: Number 9's lamps, a fire barrel, the section house), and
## crosses the gorge on the old trestle to the east side, then on to the far tunnel and home. The trestle is broken
## until the story fixes it (flag "trestle_fixed").
##
## Up on the west hill: the dead coal company town (houses, the company store, the school, the church; smoke from
## cracks in the ground). Up the ridge: the mine office, the coal tipple (the Snallygaster's nest) and the old mine
## door into the burning workings. By the gorge's end: Opal Fenwick's Cavern Tours lodge, the tour cave's stair
## house, and a path down to the boat landing where the creek runs into the hill. Sinkholes in the limestone woods.
##
## Never uses world.rng (that would move Hollow Creek's trees around too): its own RandomNumberGenerator.

const P := preload("res://scripts/game/props.gd")
const MORE := preload("res://scripts/game/cinder_more.gd")   # Ramshorn Woods, more homes, the creek trail

var w: World
var t: Terrain
var rng := RandomNumberGenerator.new()
var trestle_s0 := 0.0          # where the track leaves the west rim...
var trestle_s1 := 0.0          # ...and reaches the east rim (along the track)
var trestle_gap := Vector2.ZERO   # the broken stretch (s from, s to)
var portal_s := 0.0            # the Deep Line's tunnel mouth (where Number 9 came in)
var gap_node: Node3D           # the missing planks (shown once the trestle is fixed)
var gap_block: Node3D          # the barriers and the hole (gone once it's fixed)
var warped: Node3D             # the heat-bent rails by the station
var fixed_rails: Node3D        # and the straightened ones
var spike_dark := false
var lamps: Array = []          # the station yard's three lamps: {pos, light, glass, lit}
var sinkholes: Array = []      # [Vector3 bottom, radius]
var nest: Node3D
var more                       # cinder_more.gd


func _uv(u: float, v: float) -> Vector3:
	return t.from_uv(u, v)


func _flat(p: Vector3) -> Vector3:
	return Vector3(p.x, t.sample(p.x, p.z), p.z)


# ================================================================ planning (before the ground is built)
func plan(world) -> void:
	w = world
	t = w.terrain
	rng.seed = 9179
	t.plan_rail()
	# the station yard, dead level, west of the track: the safe place
	var sv: float = t.station_v
	var yard_h: float = t.rail_bed_at(sv)
	var yard := _uv(t.rail_u(sv) - 6.0, sv)
	t.add_pad(yard, 24.0, 12.0, yard_h)
	yard.y = yard_h
	w._pad_list.append([yard, 25.0])
	w.locations["station"] = t.rail_point(sv)
	w.town_center = yard
	w.locations["town"] = yard
	w.locations["tunnel"] = t.rail_point(t.rv0 + 6.0)
	# the dead company town on the west hill
	var town := _uv(t.river_u(120.0) * 0.5 - 104.0, 122.0)
	town.y = t.add_pad(town, 30.0, 14.0)
	w.locations["company_town"] = town
	w._pad_list.append([town, 32.0])
	# a road up to it from the yard
	t.add_road(yard, town, 2.6)
	# the mine office, the tipple and the old mine door, up the ridge
	var mine := _uv(-104.0, 196.0)
	var mh := maxf(t.raw_height(mine.x, mine.z), 3.0)
	var into := (_uv(-1.0, 0.0) - _uv(0.0, 0.0)).normalized()
	# not so far above (or below) the company town that the slope between them reaches its buildings: the
	# ground climbs at most 35 degrees off a flat area, so on some valleys the office's level lifted the
	# ground in front of the company store's door (40 m: the town's flat plus its store and school)
	var reach := INF
	for q: Array in [[mine, 6.0], [mine + into * 4.0, 3.6], [mine + into * 8.0, 3.6], [mine + into * 11.0, 3.6],
			[_uv(-96.0, 214.0), 8.0], [_uv(-88.0, 180.0), 7.0]]:
		var qp: Vector3 = q[0]
		reach = minf(reach, maxf(Vector2(qp.x - town.x, qp.z - town.z).length() - 40.0 - float(q[1]), 0.0) * 0.6)
	mh = clampf(mh, town.y - reach, town.y + reach)
	mine.y = t.add_pad(mine, 6.0, 7.0, mh)
	for k: float in [4.0, 8.0, 11.0]:
		t.add_pad(mine + into * k, 3.6, 3.0, mh)
	w.locations["mine"] = mine
	w._pad_list.append([mine, 9.0])
	var tipple := _uv(-96.0, 214.0)
	tipple.y = t.add_pad(tipple, 8.0, 7.0, mh)
	w.locations["tipple"] = tipple
	w._pad_list.append([tipple, 9.0])
	var office := _uv(-88.0, 180.0)
	office.y = t.add_pad(office, 7.0, 7.0, mh)
	w.locations["mine_office"] = office
	w._pad_list.append([office, 8.0])
	t.add_road(town, office, 2.2)
	# Opal's lodge on the west rim, near the gorge's end, and the tour cave's stair house beside it
	var lv := -128.0
	var lodge := _uv(t.river_u(lv) - 36.0, lv)
	lodge.y = t.add_pad(lodge, 13.0, 9.0)
	w.locations["lodge"] = lodge
	w._pad_list.append([lodge, 15.0])
	t.add_road(_uv(t.rail_u(-20.0) - 6.0, -20.0), lodge, 2.2)
	# the path down into the gorge's end, to the boat landing where Sinking Creek runs into the hill
	var top := _uv(t.river_u(-200.0), -206.0)
	var bottom := _uv(t.river_u(-156.0), -156.0)
	var top_h := t.raw_height(top.x, top.z)
	t.add_path(PackedVector3Array([Vector3(top.x, top_h, top.z), Vector3(bottom.x, Terrain.WATER + 0.9, bottom.z)]), 2.6, 5.0)
	for k in range(9):
		w._pad_list.append([top.lerp(bottom, k / 8.0), 4.0])
	w.locations["gorge_path_top"] = Vector3(top.x, top_h, top.z)
	w.locations["boat_landing"] = Vector3(bottom.x, Terrain.WATER + 0.9, bottom.z)
	t.add_road(lodge, top, 2.0)
	# the footbridge over the gorge, between the station and the trestle
	var fv := 14.0
	var fa := _uv(t.river_u(fv) + Terrain.GORGE_OUT + 3.0, fv)
	var fb := _uv(t.river_u(fv) - Terrain.GORGE_OUT - 3.0, fv)
	var deck := maxf(t.raw_height(fa.x, fa.z), t.raw_height(fb.x, fb.z))
	t.add_pad(fa, 4.0, 5.0, deck)
	t.add_pad(fb, 4.0, 5.0, deck)
	fa.y = deck
	fb.y = deck
	w.locations["footbridge_a"] = fa
	w.locations["footbridge_b"] = fb
	w._pad_list.append([fa, 6.0])
	w._pad_list.append([fb, 6.0])
	# sinkholes in the limestone woods (funnels you can climb in and out of). The first is Wade's: by the Deep
	# Line's tunnel mouth, where the big W is painted.
	for sk: Vector2 in [Vector2(-62.0, 284.0), Vector2(70.0, 120.0), Vector2(96.0, -20.0), Vector2(-84.0, -40.0), Vector2(84.0, 210.0)]:
		var c := _uv(sk.x, sk.y)
		var g := t.height(c.x, c.z)   # (the ground as it is by now, see the wool fence)
		var bh := t.add_pad(c, 2.2, 7.0, g - 4.5, 12.0)
		c.y = bh
		sinkholes.append([c, 2.2])
		w._pad_list.append([c, 10.0])
	w.locations["w_sinkhole"] = sinkholes[0][0]
	# where Hank wanders off after a little light one night (chapter "The Mine Map")
	var hl := _uv(84.0, 196.0)
	hl.y = t.height(hl.x, hl.z)
	w.locations["hank_lost"] = hl
	# the barbed wire fence with wool on it (the Sheepsquatch is close)
	var wool := _uv(-70.0, 150.0)
	# (as high as the hillside is by now, not as it was before the town's level ground: on some valleys that left the
	# fence at the bottom of a 13 m pit nobody could climb out of)
	wool.y = t.add_pad(wool, 2.5, 4.0, t.height(wool.x, wool.z), 8.0)
	w.locations["wool_fence"] = wool
	w._pad_list.append([wool, 4.0])
	# four pieces of the torn mine map, round the valley
	var pieces := [Vector2(-58.0, 196.0), Vector2(-40.0, 248.0), Vector2(-96.0, 36.0), Vector2(-58.0, -96.0)]
	for i in range(pieces.size()):
		var mp := _uv(pieces[i].x, pieces[i].y)
		mp.y = t.add_pad(mp, 2.0, 4.0, t.height(mp.x, mp.z), 8.0)
		w.locations["map_piece_%d" % (i + 1)] = mp
		w._pad_list.append([mp, 3.0])
	# the ridge where red eyes watch at dusk
	var re := _uv(-150.0, 90.0)
	re.y = t.height(re.x, re.z)
	w.locations["ridge_eyes"] = re
	# last, so nothing reshapes them: level ground under every building and out past its door, so each floor
	# sits on the ground and each door opens onto it (a slope left the school's door 1.4 m up and the stair
	# house's 1.75 m up, and piled earth against a company house's door). Their slopes reach only a few metres,
	# so they never tilt another place's level ground (the wool fence, the map pieces) either.
	for hs in _house_spots():
		var f: Vector3 = hs[1]
		var hc: Vector3 = hs[0] + f * 0.9
		var hr := Vector2(float(hs[2]) * 0.5, float(hs[3]) * 0.5 + 1.8).length() + 0.3
		t.add_pad(hc, hr + 2.0, 6.0, float(hs[4]), 10.0)   # (2 m more: the ground is drawn in 2 m squares)
		w._pad_list.append([hc, hr + 1.0])
	more = MORE.new()
	more.plan(self)


const STAIR_AT := Vector3(-11.0 * 0.5 - 6.0, 0.0, -6.0)   # the stair house, in the lodge's frame (11 x 8 m)


## Where the buildings go, worked out the same way _company_town() and _lodge() place them:
## [centre, facing (flat), width, depth, floor height].
func _house_spots() -> Array:
	var out: Array = []
	var c: Vector3 = w.locations["company_town"]
	var along := (_uv(0.0, 1.0) - _uv(0.0, 0.0)).normalized()
	var across := (_uv(1.0, 0.0) - _uv(0.0, 0.0)).normalized()
	for i in range(4):
		for side: float in [-1.0, 1.0]:
			out.append([c + along * (-18.0 + i * 12.0) + across * side * 12.0, -across * side, 6.5, 6.0, c.y])
	out.append([c + along * 30.0, -along, 12.0, 9.0, c.y])     # the company store
	out.append([c - along * 32.0, along, 10.0, 7.5, c.y])      # the school
	out.append([c + across * 30.0, -across, 8.0, 11.0, c.y])   # the church
	var l: Vector3 = w.locations["lodge"]
	var to_gorge := _uv(t.river_u(-128.0), -128.0) - l
	to_gorge.y = 0.0
	to_gorge = to_gorge.normalized()
	var lf := to_gorge.rotated(Vector3.UP, 0.6)
	out.append([l, lf, 11.0, 8.0, l.y])                        # Opal's lodge
	var lb := Basis(Vector3.UP, atan2(lf.x, lf.z))
	out.append([l + lb * STAIR_AT, lb * Vector3(-1, 0, 0), 5.0, 4.5, l.y])   # the stair house, its door away from the lodge
	var mo: Vector3 = w.locations["mine_office"]
	out.append([mo, (_uv(1.0, 0.0) - _uv(0.0, 0.0)).normalized(), 8.0, 6.5, mo.y])   # the mine office (as _mine_ridge())
	for o in out:
		o[0] = Vector3(o[0].x, 0.0, o[0].z)
	return out


# ================================================================ building (after the ground)
func build(world) -> void:
	w = world
	t = w.terrain
	w._P = P
	w._build_track()
	w._build_train()
	w._build_station()
	var tp: Vector3 = w.track_pts[w.track_s.bsearch(w.tunnel_s)]
	var node: Node3D = w._prop_node(Vector3(tp.x, tp.y - Terrain.RAIL_TOP, tp.z), w.track_dir(w.tunnel_s))
	w.tunnel_node = node
	P.tunnel_portal(node)
	w.locations["far_tunnel"] = _flat(tp)
	_deep_line_portal()
	_trestle()
	_warped_rails()
	_yard()
	_company_town()
	_mine_ridge()
	_lodge()
	_footbridge()
	_gorge_fence()
	_limestone()
	_slag()
	_sinkholes()
	_wool_fence()
	_map_pieces()
	_npcs()
	more.build()


## The Deep Line's tunnel at the north end, where Number 9 came out of the mountain.
func _deep_line_portal() -> void:
	portal_s = w._s_at_v(318.0)
	var pp: Vector3 = w.track_at(portal_s)
	var node: Node3D = w._prop_node(Vector3(pp.x, pp.y - Terrain.RAIL_TOP, pp.z), -w.track_dir(portal_s))
	P.tunnel_portal(node)
	w.locations["deep_line_portal"] = _flat(pp + w.track_dir(portal_s) * 8.0)
	var sign := Node3D.new()
	node.add_child(sign)
	P._label(sign, "DEEP LINE", Vector3(0, 8.4, 0.9), 0.9, Color(0.85, 0.78, 0.6))


## The old timber trestle over the gorge: bents down to the creek, a plank deck you can walk on, and a broken
## stretch in the middle (rotten planks gone, a barrier at each end) until the story fixes it.
func _trestle() -> void:
	var s0 := -1.0
	var s1 := -1.0
	var s := w.park_s
	while s < w.tunnel_s:
		var p: Vector3 = w.track_at(s)
		var over := t.river_dist(p.x, p.z) < Terrain.GORGE_OUT + 2.0
		if over and s0 < 0.0:
			s0 = s
		elif not over and s0 >= 0.0:
			s1 = s
			break
		s += 1.0
	trestle_s0 = s0 - 3.0
	trestle_s1 = s1 + 3.0
	var mid := (trestle_s0 + trestle_s1) * 0.5
	trestle_gap = Vector2(mid - 3.2, mid + 3.2)
	w.locations["trestle_a"] = _flat(w.track_at(trestle_s0 - 4.0))
	w.locations["trestle_b"] = _flat(w.track_at(trestle_s1 + 4.0))
	var gp: Vector3 = w.track_at(trestle_gap.x - 1.6)
	w.locations["trestle_gap"] = Vector3(gp.x, gp.y - Terrain.RAIL_TOP, gp.z)
	var root := Node3D.new()
	root.name = "Trestle"
	w.add_child(root)
	var timber := Mats.wood(Color(0.3, 0.22, 0.15))
	var dark := Mats.wood(Color(0.2, 0.15, 0.1))
	var body := StaticBody3D.new()
	body.collision_layer = GameData.L_WORLD
	root.add_child(body)
	gap_node = Node3D.new()
	root.add_child(gap_node)
	gap_node.visible = false
	var gap_body := StaticBody3D.new()
	gap_body.collision_layer = 0
	gap_body.name = "GapBody"
	gap_node.add_child(gap_body)
	# its guard rails: you can't walk off the side, but you can shoot down into the gorge between them
	var rail_body := StaticBody3D.new()
	rail_body.collision_layer = GameData.L_RAIL
	root.add_child(rail_body)
	var gap_rails := StaticBody3D.new()
	gap_rails.collision_layer = 0
	gap_rails.name = "GapRails"
	gap_node.add_child(gap_rails)
	# the deck: planks across, in 2 m pieces (each its own solid, following the track)
	var k := trestle_s0
	while k < trestle_s1:
		var a: Vector3 = w.track_at(k)
		var b: Vector3 = w.track_at(k + 2.0)
		var c := (a + b) * 0.5 - Vector3(0, Terrain.RAIL_TOP + 0.1, 0)
		var fwd := (b - a).normalized()
		var basis := Basis.looking_at(fwd, Vector3.UP)
		var in_gap := k + 1.0 > trestle_gap.x and k + 1.0 < trestle_gap.y
		var parent: Node3D = gap_node if in_gap else root
		var bd: StaticBody3D = gap_body if in_gap else body
		var mi := Mats.box(parent, Vector3(4.2, 0.22, 2.05), Vector3.ZERO, timber)
		mi.global_transform = Transform3D(basis, c)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(4.2, 0.22, 2.05)
		cs.shape = bs
		bd.add_child(cs)
		cs.global_transform = Transform3D(basis, c)
		# side rails: a low guard each side (you can't fall off the edge by walking)
		for sx: float in [-2.05, 2.05]:
			for g: Array in [[Vector3(0.14, 0.12, 2.05), 1.0, 0.0], [Vector3(0.09, 0.1, 2.05), 0.55, 0.0], [Vector3(0.14, 1.0, 0.14), 0.5, 0.95]]:
				var gm := Mats.box(parent, g[0], Vector3.ZERO, dark)
				gm.global_transform = Transform3D(basis, c + basis.x * sx + Vector3(0, float(g[1]), 0) + basis.z * float(g[2]))
			var gcs := CollisionShape3D.new()
			var gbs := BoxShape3D.new()
			gbs.size = Vector3(0.14, 1.2, 2.05)
			gcs.shape = gbs
			(gap_rails if in_gap else rail_body).add_child(gcs)
			gcs.global_transform = Transform3D(basis, c + basis.x * sx + Vector3(0, 0.7, 0))
		k += 2.0
	# the bents: pairs of tall legs with cross braces, every 4 m, down to the gorge floor
	k = trestle_s0 + 2.0
	while k < trestle_s1 - 1.0:
		var p: Vector3 = w.track_at(k)
		var dir: Vector3 = w.track_dir(k)
		var side := dir.cross(Vector3.UP).normalized()
		var top_y := p.y - Terrain.RAIL_TOP - 0.25
		for sx: float in [-1.7, 1.7]:
			var foot := p + side * sx * 1.5
			var gy := t.sample(foot.x, foot.z)
			if top_y - gy < 0.6:
				continue
			var a := Vector3(foot.x, gy - 0.5, foot.z)
			var b := p + side * sx + Vector3(0, top_y - p.y, 0)
			_beam(root, a, b, 0.32, timber)
		var by := t.sample(p.x, p.z)
		var y := top_y - 3.5
		while y > by + 1.0:
			_beam(root, p + side * 1.9 + Vector3(0, y - p.y, 0), p - side * 1.9 + Vector3(0, y - 3.0 - p.y, 0), 0.18, dark)
			y -= 6.0
		k += 4.0
	# the broken stretch: splintered ends, and a barrier at each end until it's fixed
	gap_block = Node3D.new()
	root.add_child(gap_block)
	for e: float in [trestle_gap.x - 0.4, trestle_gap.y + 0.4]:
		var bp: Vector3 = w.track_at(e) - Vector3(0, Terrain.RAIL_TOP, 0)
		var bdir: Vector3 = w.track_dir(e)
		var bb := Basis.looking_at(bdir, Vector3.UP)
		var bar := Mats.box(gap_block, Vector3(3.6, 0.2, 0.2), Vector3.ZERO, Mats.solid(Color(0.85, 0.75, 0.2)))
		bar.global_transform = Transform3D(bb, bp + Vector3(0, 1.0, 0))
		var red := Mats.box(gap_block, Vector3(1.2, 0.21, 0.21), Vector3.ZERO, Mats.solid(Color(0.7, 0.12, 0.08)))
		red.global_transform = Transform3D(bb, bp + Vector3(0, 1.0, 0))
		for sx: float in [-1.6, 1.6]:
			var leg := Mats.box(gap_block, Vector3(0.12, 1.1, 0.12), Vector3.ZERO, timber)
			leg.global_transform = Transform3D(bb, bp + bb.x * sx + Vector3(0, 0.55, 0))
		var bsb := StaticBody3D.new()
		bsb.collision_layer = GameData.L_RAIL   # (only a bar to look at: shots go over and under it)
		gap_block.add_child(bsb)
		var bcs := CollisionShape3D.new()
		var bbs := BoxShape3D.new()
		bbs.size = Vector3(4.0, 1.6, 0.4)
		bcs.shape = bbs
		bsb.add_child(bcs)
		bcs.global_transform = Transform3D(bb, bp + Vector3(0, 0.8, 0))
		var lbl := P._label(gap_block, "DANGER: TRESTLE OUT", Vector3.ZERO, 0.32, Color(0.95, 0.85, 0.5))
		lbl.global_transform = Transform3D(bb.rotated(Vector3.UP, PI if e < trestle_gap.y else 0.0), bp + Vector3(0, 1.5, 0))


## A square timber from a to b.
func _beam(parent: Node3D, a: Vector3, b: Vector3, thick: float, mat: Material) -> void:
	var len := a.distance_to(b)
	if len < 0.05:
		return
	var mi := Mats.box(parent, Vector3(thick, thick, len), Vector3.ZERO, mat)
	var up := Vector3.UP if absf((b - a).normalized().dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(b - a, up), (a + b) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Fixed: the planks are back and the barriers are gone (a flag, so loads and late joiners see it too).
func fix_trestle() -> void:
	if gap_node == null or gap_node.visible:
		return
	gap_node.visible = true
	(gap_node.get_node("GapBody") as StaticBody3D).collision_layer = GameData.L_WORLD
	(gap_node.get_node("GapRails") as StaticBody3D).collision_layer = GameData.L_RAIL
	if gap_block:
		gap_block.queue_free()
		gap_block = null


## The rails the fire bent, between the station and the trestle: Number 9 can't pass until they're
## straightened with the miner's pick (flag "rails_fixed").
func _warped_rails() -> void:
	var ws := w.park_s + 26.0
	var p: Vector3 = w.track_at(ws)
	w.locations["warped_rails"] = _flat(p + w.track_side(ws) * 2.6)
	warped = Node3D.new()
	w.add_child(warped)
	var rust := Mats.solid(Color(0.36, 0.2, 0.12), 0.7, 0.6)
	for i in range(5):
		var a: Vector3 = w.track_at(ws - 4.0 + i * 2.0)
		var lift := Vector3(0, 0.25 + 0.35 * sin(i * 1.3), 0)
		var side: Vector3 = w.track_side(ws) * (0.3 * sin(i * 2.1))
		var mi := Mats.box(warped, Vector3(0.12, 0.14, 2.1), Vector3.ZERO, rust)
		mi.global_transform = Transform3D(Basis.looking_at(w.track_dir(ws), Vector3.UP).rotated(Vector3.UP, 0.25 * sin(i)), a + lift + side)
	var smoke := P._smoke(warped, w.track_at(ws) + Vector3(0, 0.2, 0) - warped.global_position, 0.5, true)
	smoke.amount = 6
	w.story_props["warped_rails"] = warped


func fix_rails() -> void:
	if warped:
		warped.queue_free()
		warped = null


## The yard: a fire barrel (the safe place's fire), three lamps to light, and lanterns on the platform.
func _yard() -> void:
	var yard: Vector3 = w.town_center
	# (past the end of the platform, in the open: it used to stand half in the platform's edge, and so did everyone
	# round it)
	var fs := w.park_s - 47.0
	var fp := _flat(w.track_at(fs) + w.track_side(fs) * 5.5)
	var barrel := Node3D.new()
	w.add_child(barrel)
	barrel.global_position = fp
	Mats.cyl(barrel, 0.32, 0.32, 0.9, Vector3(0, 0.45, 0), Mats.solid(Color(0.25, 0.12, 0.07), 0.8, 0.6))
	w.town_fire = Mats.fire(barrel, 0.9, true)
	w.town_fire.position = Vector3(0, 0.95, 0)
	Sfx.attach_loop("fire", barrel, -8.0, 18.0)
	w.locations["town_fire"] = fp
	w.town_spawn = _flat(fp + w.track_side(fs) * 5.0) + Vector3(0, 0.3, 0)
	# three tall yard lamps the story asks you to light (chapter "Down the Deep Line")
	var mid_s := w.park_s - 28.0
	for i in range(3):
		var ls := mid_s - 22.0 + i * 22.0
		var lp := _flat(w.track_at(ls) + w.track_side(ls) * 8.2)
		var lamp := Node3D.new()
		w.add_child(lamp)
		lamp.global_position = lp
		Mats.cyl(lamp, 0.09, 0.12, 4.2, Vector3(0, 2.1, 0), Mats.solid(Color(0.12, 0.12, 0.12), 0.6, 0.7))
		Mats.box(lamp, Vector3(0.9, 0.08, 0.08), Vector3(0.35, 4.1, 0), Mats.solid(Color(0.12, 0.12, 0.12), 0.6, 0.7))
		var glass := Mats.box(lamp, Vector3(0.32, 0.42, 0.32), Vector3(0.7, 3.8, 0), Mats.solid(Color(0.25, 0.22, 0.18), 0.4))
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.82, 0.55)
		l.light_energy = 0.0
		l.omni_range = 16.0
		l.position = Vector3(0.7, 3.6, 0)
		lamp.add_child(l)
		lamps.append({"pos": lp, "light": l, "glass": glass, "lit": false})
		w.locations["yard_lamp_%d" % (i + 1)] = lp


func light_lamp(i: int) -> void:
	if i < 0 or i >= lamps.size() or lamps[i]["lit"]:
		return
	lamps[i]["lit"] = true
	(lamps[i]["light"] as OmniLight3D).light_energy = 2.2
	(lamps[i]["glass"] as MeshInstance3D).material_override = Mats.glow(Color(1.0, 0.8, 0.5), 3.0)


func lamps_lit() -> int:
	var n := 0
	for l in lamps:
		if l["lit"]:
			n += 1
	return n


## The dead company town: rows of company houses, the company store, the school and the church, all dark.
## Smoke comes up out of cracks in the ground (the old fire is still burning down below).
func _company_town() -> void:
	var c: Vector3 = w.locations["company_town"]
	var along := (_uv(0.0, 1.0) - _uv(0.0, 0.0)).normalized()
	var across := (_uv(1.0, 0.0) - _uv(0.0, 0.0)).normalized()
	var grey := [Color(0.42, 0.4, 0.36), Color(0.38, 0.34, 0.3), Color(0.45, 0.42, 0.38)]
	for i in range(4):
		for side: float in [-1.0, 1.0]:
			var hp := c + along * (-18.0 + i * 12.0) + across * side * 12.0
			var b: Building = w._add_building("house", hp, -across * side, 6.5, 6.0, 2.7,
				{"door_x": 1.4 * side, "front_windows": [-1.4 * side], "porch": true, "light_energy": 0.0,
				"wall": grey[(i + int(side > 0.0)) % grey.size()], "roof": Color(0.16, 0.14, 0.13)})
			if i == 0 and side < 0.0:
				w.locations["company_house"] = b.to_global(Vector3(0, 0.0, b.d * 0.5 + 2.0))
	var store: Building = w._add_building("store", c + along * 30.0, -along, 12.0, 9.0, 3.4,
		{"sign": "CINDER GAP COAL CO. STORE", "door_x": 0.0, "front_windows": [-3.6, 3.6], "back_windows": [],
		"porch": true, "light_energy": 0.0, "wall": Color(0.36, 0.3, 0.26)})
	w.locations["company_store"] = store.to_global(Vector3(-0.8, 0.0, store.d * 0.5 - 1.6))
	# Wade's knife, glinting on the counter
	var knife := Node3D.new()
	w.add_child(knife)
	knife.global_position = store.to_global(Vector3(0.4, 1.02, -store.d * 0.12))
	knife.rotation.y = store.rotation.y + 0.4
	Mats.box(knife, Vector3(0.03, 0.012, 0.2), Vector3(0, 0, -0.08), Mats.solid(Color(0.8, 0.82, 0.85), 0.2, 0.9))
	Mats.box(knife, Vector3(0.035, 0.03, 0.12), Vector3(0, 0, 0.08), Mats.wood(Color(0.3, 0.18, 0.1)))
	w._glow_marker(knife)
	w.story_props["company_store"] = knife
	w.locations["company_store_front"] = store.to_global(Vector3(0, 0.0, store.d * 0.5 + 3.0))
	var school: Building = w._add_building("house", c - along * 32.0, along, 10.0, 7.5, 3.2,
		{"sign": "CINDER GAP SCHOOL", "door_x": 0.0, "front_windows": [-3.0, 3.0], "back_windows": [-2.5, 2.5],
		"porch": true, "light_energy": 0.0, "wall": Color(0.52, 0.2, 0.15)})
	w.locations["school"] = school.to_global(Vector3(0, 0.0, school.d * 0.5 + 2.0))
	var church: Building = w._add_building("house", c + across * 30.0, -across, 8.0, 11.0, 3.8,
		{"sign": "CHURCH", "door_x": 0.0, "front_windows": [], "side_windows": [-2.5, 2.5], "porch": false,
		"light_energy": 0.0, "wall": Color(0.62, 0.6, 0.55)})
	# a little steeple
	Mats.box(church, Vector3(1.8, 3.2, 1.8), Vector3(0, 5.6, church.d * 0.5 - 1.0), Mats.wood(Color(0.62, 0.6, 0.55)))
	Mats.cyl(church, 0.0, 1.4, 2.4, Vector3(0, 8.4, church.d * 0.5 - 1.0), Mats.wood(Color(0.16, 0.14, 0.13)), Vector3.ZERO, 4)
	w.locations["church"] = church.to_global(Vector3(0, 0.0, church.d * 0.5 + 2.0))
	# smoke from cracks in the ground, and the cracks' red glow at night
	var crack := Mats.glow(Color(0.9, 0.25, 0.05), 1.6)
	for k in range(7):
		var a := rng.randf() * TAU
		var r := rng.randf_range(4.0, 26.0)
		var sp := _flat(c + Vector3(cos(a) * r, 0, sin(a) * r))
		var n := Node3D.new()
		w.add_child(n)
		n.global_position = sp
		Mats.box(n, Vector3(0.15, 0.03, rng.randf_range(1.2, 2.6)), Vector3(0, 0.01, 0), crack, Vector3(0, rng.randf() * PI, 0))
		P._smoke(n, Vector3(0, 0.1, 0), 0.7, true)


## Up the ridge: the mine office, the coal tipple (with the Snallygaster's nest on top) and the old mine door.
func _mine_ridge() -> void:
	var m: Vector3 = w.locations["mine"]
	var out := (_uv(1.0, 0.0) - _uv(0.0, 0.0)).normalized()
	var mn: Node3D = w._prop_node(_flat(m), -out)
	var info := P.mine_portal(mn, "CINDER GAP COAL No.3")
	w.locations["mine_door"] = mn.to_global(info.get("inside", Vector3(0, 0, -6.5)))
	w.locations["mine_mouth"] = mn.to_global(Vector3(0, 0, 3.0))
	var tp: Vector3 = w.locations["tipple"]
	var tn: Node3D = w._prop_node(_flat(tp), -out)
	var heaps: Array = P.coal_tipple(tn).get("heaps", [])
	for hp: Vector3 in heaps:
		w._add_spot("coal", _flat(tn.to_global(hp)))
	# the nest: a ragged heap of sticks, wire and bones-free junk on the tipple's top, with something glinting
	nest = Node3D.new()
	tn.add_child(nest)
	nest.position = Vector3(0, 9.6, 0)
	var sticks := Mats.wood(Color(0.28, 0.2, 0.14))
	for i in range(26):
		var a := float(i) / 26.0 * TAU
		Mats.cyl(nest, 0.06, 0.06, 2.6, Vector3(cos(a) * 1.5, 0.3 + 0.2 * sin(i * 3.0), sin(a) * 1.5), sticks, Vector3(rng.randf_range(-0.4, 0.4), a, PI * 0.5 + rng.randf_range(-0.3, 0.3)), 5)
	for i in range(3):
		Mats.ball(nest, 0.45, Vector3(-0.4 + i * 0.45, 0.4, 0.1 * i), Mats.solid(Color(0.82, 0.8, 0.7)), Vector3(1, 1.3, 1))
	w.locations["nest"] = tn.to_global(Vector3(0, 9.6, 0))
	w.locations["tipple_foot"] = _flat(tn.to_global(Vector3(0, 0, 6.0)))
	var off: Building = w._add_building("office", w.locations["mine_office"], out, 8.0, 6.5, 3.0,
		{"sign": "CINDER GAP COAL CO.", "door_x": 0.0, "front_windows": [-2.4, 2.4], "porch": true,
		"light_energy": 0.0, "wall": Color(0.3, 0.27, 0.24)})
	w.locations["mine_office_inside"] = off.to_global(Vector3(-1.2, 0.0, -0.8))
	w.locations["mine_office_front"] = off.to_global(Vector3(0, 0.0, off.d * 0.5 + 2.5))


## Opal's lodge (lit: she lives there), the tour cave's stair house, the path down into the gorge, and the boat.
func _lodge() -> void:
	var l: Vector3 = w.locations["lodge"]
	var to_gorge := (_uv(t.river_u(-128.0), -128.0) - l)
	to_gorge.y = 0.0
	to_gorge = to_gorge.normalized()
	var lodge: Building = w._add_building("house", l, to_gorge.rotated(Vector3.UP, 0.6), 11.0, 8.0, 3.2,
		{"sign": "CINDER GAP CAVERN TOURS", "door_x": 0.0, "front_windows": [-3.2, 3.2], "back_windows": [0.0],
		"porch": true, "wall": Color(0.4, 0.3, 0.2), "light_energy": 1.6, "shadows": true})
	w.locations["lodge_door"] = lodge.to_global(Vector3(0, 0.0, lodge.d * 0.5 + 2.0))
	# the oars, leaning on the porch rail
	var oars := Node3D.new()
	w.add_child(oars)
	oars.global_position = _flat(lodge.to_global(Vector3(-lodge.w * 0.5 - 0.9, 0.0, lodge.d * 0.5 - 1.2)))
	oars.rotation.y = lodge.rotation.y
	for k in range(2):
		Mats.cyl(oars, 0.035, 0.035, 2.2, Vector3(k * 0.25, 1.0, 0), Mats.wood(Color(0.5, 0.38, 0.24)), Vector3(0, 0, 0.25))
		Mats.box(oars, Vector3(0.16, 0.5, 0.03), Vector3(k * 0.25 - 0.25, 0.2, 0), Mats.wood(Color(0.5, 0.38, 0.24)), Vector3(0, 0, 0.25))
	w.locations["oars"] = oars.global_position
	w.story_props["oars"] = oars
	w._npc_place("lodge", lodge.to_global(Vector3(1.2, 0.0, lodge.d * 0.5 + 1.2)), lodge.to_global(Vector3(1.2, 0.0, lodge.d * 0.5 + 6.0)))
	w._npc_place("lodge_porch", lodge.to_global(Vector3(-2.2, 0.0, lodge.d * 0.5 + 1.4)), lodge.to_global(Vector3(-2.2, 0.0, lodge.d * 0.5 + 6.0)))
	# a woodpile of planks by the lodge (for the pit bridge, the boat and the trestle)
	for k in range(4):
		var pp := _flat(lodge.to_global(Vector3(lodge.w * 0.5 + 2.5 + (k / 2) * 2.2, 0, -1.5 + (k % 2) * 3.0)))
		w._add_spot("planks", pp)
		var stack := Node3D.new()
		w.add_child(stack)
		stack.global_position = pp
		for j in range(5):
			Mats.box(stack, Vector3(0.3, 0.06, 2.4), Vector3(0, 0.05 + j * 0.07, 0), Mats.wood(Color(0.5, 0.38, 0.24)), Vector3(0, 0.05 * j, 0))
	w.locations["planks_lodge"] = _flat(lodge.to_global(Vector3(lodge.w * 0.5 + 2.5, 0, 0)))
	# the mule's pen
	var pen := _flat(lodge.to_global(Vector3(-lodge.w * 0.5 - 4.0, 0, 1.0)))
	w._npc_place("mule_pen", pen, pen + to_gorge)
	_mule(pen, to_gorge)
	var fence := Mats.wood(Color(0.32, 0.24, 0.16))
	for k in range(4):
		var a := k * PI * 0.5
		Mats.box(w, Vector3(4.0, 0.1, 0.1), pen + Vector3(cos(a) * 2.0, 0.9, sin(a) * 2.0), fence, Vector3(0, a + PI * 0.5, 0))
	# the stair house over the big stairs down into the tour cave
	# (beside the lodge, back from the gorge: in front of it, on some valleys the rim fence ran right across
	# its door; its door faces away from the lodge, onto open ground)
	var sh := _flat(lodge.to_global(STAIR_AT))
	var sface := lodge.global_basis * Vector3(-1, 0, 0)
	sface.y = 0.0
	var stair: Building = w._add_building("stairs", sh, sface.normalized(), 5.0, 4.5, 2.8,
		{"sign": "TO THE CAVE", "door_x": 0.0, "front_windows": [], "porch": false, "light_energy": 0.0,
		"wall": Color(0.45, 0.42, 0.38), "roof": Color(0.2, 0.2, 0.22)})
	w.locations["tour_door"] = stair.to_global(Vector3(0, 0.0, 0.2))
	w.locations["tour_door_front"] = stair.to_global(Vector3(0, 0.0, stair.d * 0.5 + 2.0))
	# the boat landing at the bottom of the gorge path: a little dock, the old tour boat, and the dark mouth
	# where Sinking Creek runs into the hill
	var bl: Vector3 = w.locations["boat_landing"]
	var dock := Node3D.new()
	w.add_child(dock)
	dock.global_position = Vector3(bl.x, Terrain.WATER + 0.45, bl.z)
	var down := (_uv(t.river_u(-140.0), -140.0) - _uv(t.river_u(-156.0), -156.0)).normalized()
	dock.rotation.y = atan2(down.x, down.z)
	Mats.box(dock, Vector3(2.4, 0.2, 5.0), Vector3(0, 0, 3.0), Mats.wood(Color(0.36, 0.27, 0.18)))
	P.add_solid(dock, Vector3(2.4, 0.2, 5.0), Vector3(0, 0, 3.0))
	for px: float in [-1.1, 1.1]:
		for pz: float in [1.0, 5.0]:
			Mats.cyl(dock, 0.1, 0.1, 1.6, Vector3(px, -0.5, pz), Mats.wood(Color(0.25, 0.18, 0.12)))
	var boat := Node3D.new()
	dock.add_child(boat)
	boat.position = Vector3(2.4, -0.25, 3.5)
	_tour_boat(boat)
	w.story_props["boat_landing"] = boat
	w.locations["boat"] = dock.to_global(Vector3(1.4, 0.3, 3.5))
	# the creek's dark mouth in the gorge's end wall
	var mouth := Node3D.new()
	w.add_child(mouth)
	var mp := _uv(t.river_u(-160.0), -163.0)
	mouth.global_position = Vector3(mp.x, Terrain.WATER - 0.4, mp.z)
	mouth.rotation.y = atan2(down.x, down.z) + PI
	var black := P._unshaded_black()
	Mats.ball(mouth, 3.2, Vector3(0, 1.2, 0.4), black, Vector3(1.4, 1.0, 0.25))
	for i in range(9):
		var a := PI * float(i) / 8.0
		Mats.ball(mouth, rng.randf_range(0.6, 1.1), Vector3(cos(a) * 4.6, 1.2 + sin(a) * 3.4, 0.8), P._rock(), Vector3(1.2, 0.9, 0.8))
	w.locations["creek_sink"] = mouth.global_position + Vector3(0, 1.0, 0)


## Clementine, Opal's mule: brown, long ears, a pale nose, standing in her pen with a pack saddle.
func _mule(at: Vector3, face: Vector3) -> void:
	var m := Node3D.new()
	m.name = "Clementine"
	w.add_child(m)
	m.global_position = at
	m.rotation.y = atan2(face.x, face.z)
	var coat := Mats.solid(Color(0.36, 0.25, 0.17), 0.95)
	var pale := Mats.solid(Color(0.75, 0.68, 0.58), 0.95)
	var dark := Mats.solid(Color(0.12, 0.09, 0.07), 0.9)
	Mats.capsule(m, 0.34, 1.5, Vector3(0, 1.05, 0), coat, Vector3(PI * 0.5, 0, 0))
	for lx: float in [-0.2, 0.2]:
		for lz: float in [-0.5, 0.5]:
			Mats.cyl(m, 0.06, 0.07, 0.85, Vector3(lx, 0.42, lz), coat)
			Mats.cyl(m, 0.07, 0.07, 0.08, Vector3(lx, 0.04, lz), dark)
	Mats.cyl(m, 0.12, 0.16, 0.6, Vector3(0, 1.4, 0.72), coat, Vector3(-0.7, 0, 0))
	Mats.capsule(m, 0.14, 0.55, Vector3(0, 1.62, 0.98), coat, Vector3(PI * 0.5 - 0.5, 0, 0))
	Mats.ball(m, 0.12, Vector3(0, 1.48, 1.2), pale, Vector3(1.0, 0.9, 1.1))
	for ex: float in [-0.07, 0.07]:
		Mats.capsule(m, 0.035, 0.32, Vector3(ex, 1.92, 0.9), coat, Vector3(-0.3, 0, ex * 3.0))
		Mats.ball(m, 0.022, Vector3(ex * 1.3, 1.7, 1.08), dark)
	Mats.cyl(m, 0.02, 0.05, 0.45, Vector3(0, 0.95, -0.82), dark, Vector3(0.4, 0, 0))
	Mats.box(m, Vector3(0.75, 0.18, 0.6), Vector3(0, 1.42, 0), Mats.wood(Color(0.45, 0.32, 0.2)))
	P._label(m, "Clementine", Vector3(0, 2.3, 0), 0.18, Color(0.95, 0.8, 0.5))


## The old tour boat: a long flat-bottomed wooden boat with a lantern pole.
func _tour_boat(boat: Node3D) -> void:
	var hull := Mats.wood(Color(0.38, 0.3, 0.2))
	Mats.box(boat, Vector3(1.6, 0.1, 6.0), Vector3(0, 0, 0), hull)
	for sx: float in [-0.8, 0.8]:
		Mats.box(boat, Vector3(0.1, 0.6, 6.0), Vector3(sx, 0.3, 0), hull)
	for sz: float in [-3.0, 3.0]:
		Mats.box(boat, Vector3(1.6, 0.6, 0.1), Vector3(0, 0.3, sz), hull)
	for k in range(4):
		Mats.box(boat, Vector3(1.5, 0.08, 0.3), Vector3(0, 0.38, -2.0 + k * 1.3), Mats.wood(Color(0.46, 0.36, 0.24)))
	Mats.cyl(boat, 0.04, 0.04, 1.8, Vector3(0, 0.9, 2.7), Mats.solid(Color(0.15, 0.15, 0.15), 0.6, 0.6))
	P._label(boat, "CAVERN TOURS", Vector3(0.86, 0.35, 0), 0.22, Color(0.9, 0.85, 0.7), Vector3(0, PI * 0.5, 0))


## The rope-and-plank footbridge over the gorge: a level deck at rim height, rope rails, and solid sides.
func _footbridge() -> void:
	var a: Vector3 = w.locations["footbridge_a"]
	var b: Vector3 = w.locations["footbridge_b"]
	var root := Node3D.new()
	root.name = "Footbridge"
	w.add_child(root)
	var mid := (a + b) * 0.5
	var len := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) + 4.0
	root.global_position = Vector3(mid.x, a.y, mid.z)
	var dir := (b - a)
	dir.y = 0.0
	root.rotation.y = atan2(dir.x, dir.z)
	var plank := Mats.wood(Color(0.42, 0.32, 0.2))
	var n := int(len / 0.5)
	for i in range(n):
		var pz := -len * 0.5 + 0.25 + i * 0.5
		Mats.box(root, Vector3(1.8, 0.08, 0.42), Vector3(0, _bridge_top(pz) - 0.04, pz), plank, Vector3(0, rng.randf_range(-0.04, 0.04), 0))
	var rope := Mats.solid(Color(0.55, 0.45, 0.3))
	for sx: float in [-0.95, 0.95]:
		for k in range(12):
			var z0 := -len * 0.5 + k * len / 12.0
			var z1 := z0 + len / 12.0
			_beam(root, root.to_global(Vector3(sx, 1.0 + _bridge_top(z0), z0)), root.to_global(Vector3(sx, 1.0 + _bridge_top(z1), z1)), 0.05, rope)
	# solid: a walkway that sags gently over the gorge only, and lies level with the ground on both banks
	# (sagging right to its ends, it left a little ledge of ground to climb at the far rim), and walls each side
	var body := StaticBody3D.new()
	body.collision_layer = GameData.L_WORLD
	root.add_child(body)
	var zs := [-len * 0.5, -SAG_HALF, -SAG_HALF * 0.5, 0.0, SAG_HALF * 0.5, SAG_HALF, len * 0.5]
	for k in range(zs.size() - 1):
		var z0: float = zs[k]
		var z1: float = zs[k + 1]
		var y0 := _bridge_top(z0) - 0.1
		var y1 := _bridge_top(z1) - 0.1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.9, 0.2, Vector2(z1 - z0, y1 - y0).length() + 0.1)
		cs.shape = bs
		cs.position = Vector3(0, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
		cs.rotation.x = -atan2(y1 - y0, z1 - z0)
		body.add_child(cs)
	# (the ropes stop you, not your shots: these used to be solid to both, higher than the rope, and every shot down
	# into the gorge hit thin air)
	var sides := StaticBody3D.new()
	sides.collision_layer = GameData.L_RAIL
	root.add_child(sides)
	for sx: float in [-1.0, 1.0]:
		var ws := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(0.2, 1.6, len)
		ws.shape = wb
		ws.position = Vector3(sx, 0.6, 0)
		sides.add_child(ws)
	for e: float in [-1.0, 1.0]:
		for sx: float in [-1.0, 1.0]:
			Mats.cyl(root, 0.12, 0.14, 1.6, Vector3(sx, 0.5, e * (len * 0.5 + 0.2)), Mats.wood(Color(0.3, 0.22, 0.15)))


const SAG_HALF := 11.0   # the footbridge sags only this far either side of its middle (the gorge's rim is at 13 m)


## The top of the footbridge's walkway `z` m from its middle, from its deck: level on the banks, dipping 25 cm
## at the middle.
func _bridge_top(z: float) -> float:
	if absf(z) >= SAG_HALF:
		return 0.0
	return -0.25 * cos(PI * z / (SAG_HALF * 2.0))


## A split-rail fence along both rims of the gorge (a fall in from up there is a long way down), with gaps
## for the path down to the boat landing. It runs right up to the sides of the footbridge and the trestle (it used
## to stop 3 m short of them, and everything that came at you over there walked off the edge). Nobody can walk
## through it, but shots go between its rails.
func _gorge_fence() -> void:
	var root := Node3D.new()
	root.name = "GorgeFence"
	w.add_child(root)
	var body := StaticBody3D.new()
	body.collision_layer = GameData.L_RAIL
	root.add_child(body)
	var posts: Array[Transform3D] = []
	var rails: Array[Transform3D] = []
	var fb: Vector3 = w.locations["footbridge_a"]
	var fv: float = t.to_uv(fb.x, fb.z).y
	var pts := []   # each rim as a list of points
	for side: float in [-1.0, 1.0]:
		var line := []
		var v := Terrain.SINK_V
		var last_off := 0.0
		while v < 300.0:
			var off := Terrain.GORGE_OUT + 1.2
			var ru := (t.rail_u(v) - t.river_u(v)) * side
			if ru > Terrain.GORGE_OUT + 2.0 and ru < off + 2.1:
				off = ru - 2.1   # where the railway runs right along the rim, it goes between the track and the edge
			var q := t.from_uv(t.river_u(v) + side * off, v)
			if not line.is_empty() and absf(off - last_off) > 1.0:   # (from there on, the trestle's own rails)
				pts.append(line)
				line = []
			last_off = off
			line.append(q)
			v += 3.0
		pts.append(line)
	# round the gorge's end (the path down comes in from the south, along the middle)
	var end_line := []
	for k in range(13):
		var a := PI * float(k) / 12.0
		var r := Terrain.GORGE_OUT + 1.2
		end_line.append(t.from_uv(t.river_u(Terrain.SINK_V) + cos(a) * r, Terrain.SINK_V - sin(a) * r))
	pts.append(end_line)
	var bot: Vector3 = w.locations["gorge_path_top"]
	for line in pts:
		for seg: Array in _up_to_bridges(line, fv):
			var a3: Vector3 = seg[0]
			var b3: Vector3 = seg[1]
			var mid := (a3 + b3) * 0.5
			var muv := t.to_uv(mid.x, mid.z)
			if muv.y < Terrain.SINK_V + 1.0 and absf(muv.x - t.river_u(Terrain.SINK_V)) < 4.0:
				continue   # the path down to the landing
			if more.trail_gap(mid) < 3.2:
				continue   # the creek trail
			if not t.in_bounds(mid.x, mid.z, 30.0):
				continue
			a3.y = t.sample(a3.x, a3.z)
			b3.y = t.sample(b3.x, b3.z)
			if a3.y < Terrain.CINDER_LIFT - 6.0 or b3.y < Terrain.CINDER_LIFT - 6.0:
				continue   # (it would hang in the air)
			if more.trail_gap(mid) < 9.0 and absf(a3.y - b3.y) > 0.9 * Vector2(a3.x - b3.x, a3.z - b3.z).length():
				continue   # (nor down the side of the creek trail's cutting)
			var dir := b3 - a3
			var len := dir.length()
			var basis := Basis.looking_at(dir.normalized(), Vector3.UP)
			posts.append(Transform3D(Basis(), a3 + Vector3(0, 0.55, 0)))
			for h: float in [0.5, 0.95]:
				rails.append(Transform3D(basis.scaled(Vector3(1, 1, len)), (a3 + b3) * 0.5 + Vector3(0, h, 0)))
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(0.3, 1.6, len + 0.2)
			cs.shape = bs
			body.add_child(cs)
			cs.global_transform = Transform3D(basis, (a3 + b3) * 0.5 + Vector3(0, 0.8, 0))   # (sloping with the ground)
	var wood := Mats.wood(Color(0.34, 0.25, 0.17))
	P._multi(root, P._box_mesh(Vector3(0.13, 1.1, 0.13)), wood, posts, PackedColorArray(), false)
	P._multi(root, P._box_mesh(Vector3(0.07, 0.09, 1.0)), wood, rails, PackedColorArray(), false)


## How far `p` is from the middle of the track (Terrain.rail_dist measures straight across the valley, which is further
## where the line crosses it at a slant).
func _track_gap(p: Vector3) -> float:
	var s: float = w._s_at_v(t.to_uv(p.x, p.z).y)
	var best := INF
	for k in range(-16, 17):
		var q: Vector3 = w.track_at(s + k * 0.5)
		best = minf(best, Vector2(q.x - p.x, q.z - p.z).length())
	return best


## The pieces of fence along `line`, cut off where the footbridge and the trestle stand in the way.
func _up_to_bridges(line: Array, fv: float) -> Array:
	var open := func(p: Vector3) -> bool:
		return absf(t.to_uv(p.x, p.z).y - fv) < 1.05 or (t.rail_dist(p.x, p.z) < 8.0 and _track_gap(p) < 2.0)
	var out := []
	for i in range(line.size() - 1):
		var a: Vector3 = line[i]
		var b: Vector3 = line[i + 1]
		var mid := (a + b) * 0.5
		if absf(t.to_uv(mid.x, mid.z).y - fv) > 6.0 and t.rail_dist(mid.x, mid.z) > 7.0:
			out.append([a, b])
			continue
		var from := Vector3.INF   # where this piece of it starts
		var n := 30
		for k in range(n + 1):
			var p := a.lerp(b, float(k) / n)
			if not open.call(p):
				if from == Vector3.INF:
					from = p
				if k == n and from.distance_to(p) > 0.05:
					out.append([from, p])
			elif from != Vector3.INF:
				out.append([from, p])
				from = Vector3.INF
	return out


## Pale limestone: boulders and broken ledges along the gorge's rims and round the sinkholes, the bones of the
## cave country showing through the grass (Hollow Creek's rocks are dark sandstone; these are nearly white).
func _limestone() -> void:
	var root := Node3D.new()
	root.name = "Limestone"
	w.add_child(root)
	var body := StaticBody3D.new()
	body.collision_layer = GameData.L_WORLD
	body.set_meta("surf", "stone")
	root.add_child(body)
	var stone := P._stone(Color(0.78, 0.76, 0.7))
	var spots := []
	var v := Terrain.SINK_V
	while v < 280.0:
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.45:
				spots.append(t.from_uv(t.river_u(v) + side * (Terrain.GORGE_OUT + rng.randf_range(3.5, 12.0)), v + rng.randf_range(-3.0, 3.0)))
		v += 9.0
	for sk in sinkholes:
		var c: Vector3 = sk[0]
		for k in range(3):
			var a := rng.randf() * TAU
			spots.append(c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(6.0, 9.0))
	for p: Vector3 in spots:
		if not t.in_bounds(p.x, p.z, 30.0) or t.rail_dist(p.x, p.z) < Terrain.RAIL_HALF + 2.0 or t.road_mask(p.x, p.z) > 0.05:
			continue
		if not w._clear(p.x, p.z, 2.5):
			continue   # (never on a path, the footbridge's ends, or by a building: one sat at the end of the bridge)
		var g := t.sample(p.x, p.z)
		if g < Terrain.CINDER_LIFT - 6.0:
			continue
		var sz := rng.randf_range(0.7, 2.2)
		var n := Node3D.new()
		root.add_child(n)
		n.global_position = Vector3(p.x, g - sz * 0.3, p.z)
		n.rotation.y = rng.randf() * TAU
		# a ledge of two or three blocky lumps, flat-topped like bedded limestone
		for k in range(rng.randi_range(1, 3)):
			Mats.ball(n, sz * rng.randf_range(0.7, 1.0), Vector3(rng.randf_range(-0.8, 0.8) * sz, sz * 0.25, rng.randf_range(-0.8, 0.8) * sz), stone,
				Vector3(rng.randf_range(1.1, 1.6), rng.randf_range(0.45, 0.7), rng.randf_range(0.9, 1.3)), 7)
		if sz > 1.2:
			var cs := CollisionShape3D.new()
			var sp := SphereShape3D.new()
			sp.radius = sz * 0.9
			cs.shape = sp
			body.add_child(cs)
			cs.global_position = n.global_position + Vector3(0, sz * 0.2, 0)


## Black slag heaps ("gob piles") round the mine and the tipple, and a long one down the ridge.
func _slag() -> void:
	var m: Vector3 = w.locations["mine"]
	var tp: Vector3 = w.locations["tipple"]
	for k in range(6):
		var c: Vector3 = (m if k < 3 else tp) + Vector3(rng.randf_range(-16.0, 16.0), 0, rng.randf_range(-16.0, 16.0))
		if t.rail_dist(c.x, c.z) < 8.0 or Vector2(c.x - m.x, c.z - m.z).length() < 8.0 or Vector2(c.x - tp.x, c.z - tp.z).length() < 9.0:
			continue
		if not w._clear(c.x, c.z, 3.5):
			continue   # (not in front of the mine office's door, or on a path)
		var n := Node3D.new()
		w.add_child(n)
		n.global_position = _flat(c)
		P.coal_heap(n, rng.randf_range(2.0, 3.5))


## Sinkholes: a ring of rocks round each funnel's dark bottom. Wade's has a big W and an arrow painted on a rock.
func _sinkholes() -> void:
	for i in range(sinkholes.size()):
		var c: Vector3 = sinkholes[i][0]
		var n := Node3D.new()
		w.add_child(n)
		n.global_position = c
		Mats.ball(n, 1.6, Vector3(0, -0.1, 0), P._unshaded_black(), Vector3(1.0, 0.15, 1.0))
		for k in range(7):
			var a := TAU * float(k) / 7.0 + rng.randf() * 0.4
			var rp := c + Vector3(cos(a) * 2.4, 0, sin(a) * 2.4)
			Mats.ball(w, rng.randf_range(0.3, 0.6), _flat(rp) + Vector3(0, 0.1, 0), P._rock(), Vector3(1.2, 0.8, 1.0))
		if i == 0:
			var rock := Node3D.new()
			w.add_child(rock)
			var rp := _flat(c + Vector3(3.6, 0, 0.6))
			rock.global_position = rp
			Mats.ball(rock, 1.1, Vector3(0, 0.7, 0), P._rock(), Vector3(1.3, 1.0, 0.9))
			var to := c - rp
			rock.rotation.y = atan2(to.x, to.z)
			var paint := P._label(rock, "W", Vector3(0, 0.9, 1.02), 0.9, Color(0.95, 0.95, 0.9))
			paint.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			var arrow := P._label(rock, "↓", Vector3(0, 0.25, 1.0), 0.5, Color(0.95, 0.95, 0.9))
			arrow.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			w.locations["w_mark"] = rp + Vector3(0, 0.5, 0)
			w.story_props["w_mark"] = rock


## The barbed wire fence with white wool caught on it.
func _wool_fence() -> void:
	var p: Vector3 = w.locations["wool_fence"]
	var n := Node3D.new()
	w.add_child(n)
	n.global_position = p
	n.rotation.y = 0.7
	var post := Mats.wood(Color(0.3, 0.24, 0.17))
	for k in range(3):
		Mats.cyl(n, 0.07, 0.08, 1.3, Vector3(-2.4 + k * 2.4, 0.65, 0), post)
	var wire := Mats.solid(Color(0.4, 0.38, 0.35), 0.5, 0.7)
	for y: float in [0.5, 0.85, 1.15]:
		Mats.box(n, Vector3(4.8, 0.02, 0.02), Vector3(0, y, 0), wire)
	var wool := Mats.solid(Color(0.92, 0.9, 0.85))
	for k in range(6):
		Mats.ball(n, rng.randf_range(0.08, 0.16), Vector3(-2.0 + k * 0.8, [0.5, 0.85, 1.15][k % 3], 0), wool, Vector3(1.3, 1.0, 1.0), 6)
	w.story_props["wool_fence"] = n


## The four torn pieces of the mine map (each glows until it's picked up).
func _map_pieces() -> void:
	for i in range(4):
		var key := "map_piece_%d" % (i + 1)
		var n := Node3D.new()
		w.add_child(n)
		n.global_position = w.locations[key]
		Mats.box(n, Vector3(0.45, 0.02, 0.35), Vector3(0, 0.05, 0), Mats.solid(Color(0.85, 0.8, 0.62)), Vector3(0, 0.4 * i, 0))
		Mats.box(n, Vector3(0.3, 0.021, 0.02), Vector3(0, 0.06, 0), Mats.solid(Color(0.2, 0.15, 0.1)), Vector3(0, 0.4 * i + 0.3, 0))
		w._glow_marker(n)
		w.story_props[key] = n


## Everyone in the search party waits on the platform (like Big Laurel at the end of Hollow Creek); Opal at
## her lodge; Wade and Danny nowhere yet (the story places them).
func _npcs() -> void:
	var st_ids := ["sheriff", "mae", "hank", "silas", "jo", "earl", "maya", "ben", "leo", "ruth", "dell"]
	var mid_s := w.park_s - 28.0
	var side: Vector3 = w.track_side(mid_s)
	var along: Vector3 = w.track_dir(mid_s)
	var plat: Vector3 = w.track_at(mid_s) + side * 4.4
	var top: float = w.track_at(mid_s).y - Terrain.RAIL_TOP + 0.92
	for i in range(st_ids.size()):
		var p := plat + along * (float(i) * 2.3 - 11.5) + side * (0.7 if i % 2 == 0 else -0.4)
		p.y = top
		w._npc_place("st_" + st_ids[i], p, p - side)
	# by the fire barrel (later chapters: Wade by Earl, the kids' friends round the fire)
	var fire: Vector3 = w.locations["town_fire"]
	# (on the side away from the station platform: round the whole fire, Danny stood in it up to his waist)
	var ring := ["wade", "danny", "opal"]
	var clear := side * (1.0 if (fire - plat).dot(side) > 0.0 else -1.0)
	for i in range(ring.size()):
		var p := fire + clear.rotated(Vector3.UP, (float(i) - 1.0) * 1.05) * 2.6
		p.y = t.sample(p.x, p.z) + 0.02
		w._npc_place("fire_" + ring[i], p, fire)
	w._npc_place("hank_lost", _flat(w.locations["hank_lost"]), w.locations["hank_lost"] + Vector3(1, 0, 0))
	var home: Vector3 = w.town_center - w.track_side(w.park_s) * -9.0 + w.track_dir(w.park_s) * 6.0
	for id in Story.NPCS:
		if not w.npcs.has(id):
			w._spawn_npc(str(id), home, 0.0)
			w.place_npc(str(id), "")


## The cave under Cinder Gap (World.deep): built last, like the Deep Line. Its three ways in: Opal's stair house
## ("tour"), a sinkhole in the woods west of the gorge ("sinkhole", up from the far beach of the river) and the
## old No. 3 mine ("mine"). It spreads x -122..104, z -10..144 round its origin, 30-80 m under the ground.
const CAVE_ORIGIN := Vector3(0.0, World.DEEP_Y, -40.0)


func build_deep(world) -> void:
	w = world
	var d = World.DEEP.new()
	w.add_child(d)
	w.deep = d
	var river_sink: Vector3 = sinkholes[3][0]
	w.locations["river_sinkhole"] = river_sink
	var lodge_out: Vector3 = w.locations["tour_door_front"] - w.locations["tour_door"]
	var mine_out: Vector3 = w.locations["mine_mouth"] - w.locations["mine_door"]
	d.build_cave(w, "cinder", CAVE_ORIGIN, {
		"tour": [w.locations["tour_door"], lodge_out],
		"sinkhole": [river_sink + Vector3(1.2, 0.3, 0.0), Vector3(1, 0, 0)],
		"mine": [w.locations["mine_door"], mine_out]})
	# names the story uses (Story.CHAPTERS_2 "at", and the NPCs' places down there)
	for k in ["generator", "notebook_page", "newspaper", "breakthrough", "bread_table", "danny_lights"]:
		if d.points.has(k):
			w.locations["cave_" + k] = d.points[k]
	w.locations["cave_pit"] = d.points["pit_bridge"]
	w.locations["cave_notebook"] = d.points["notebook_page"]
	w.locations["cave_rails"] = CAVE_ORIGIN + Vector3(57.0, -30.0, 88.0)
	var ents: Dictionary = d.entrances()
	w.locations["cave_exit_sinkhole"] = ents["sinkhole"][0]
	w.locations["cave_exit_mine"] = ents["mine"][0]
	var wade_at: Vector3 = d.points["wade"]
	w._npc_place("cave_wade", wade_at + Vector3(0.8, 0.0, -0.8), d.points["bread_table"])
	w._npc_place("lead_wade", wade_at + Vector3(0.8, 0.0, -0.8), d.points["bread_table"])   # (ready to be led out: escort.gd)
	var dn: Vector3 = w.locations.get("cave_danny", CAVE_ORIGIN + Vector3(90.0, -18.0, 136.0))
	w._npc_place("cave_danny", dn, dn + Vector3(-4.0, 0.0, 0.0))


## Every frame (World.animate): nothing yet.
func animate(_t: float) -> void:
	pass
