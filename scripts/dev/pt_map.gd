extends RefCounted
## --pt-map (with --playthrough): the whole valley, looked over for places that are wrong.
## 1. Every building sits on its ground: no earth through the floor or the porch, no daylight under a wall.
## 2. A map of everywhere you can walk, jump or fall to, a metre at a time. A place you can get to but not back
##    from is a trap; the real player is then dropped there and has to walk out.
## 3. Every named place, woodpile and search spot can be walked to, and nobody floats or stands in the floor.
## Try it on many valleys: --seed=N (and --part2 --chapter=16 for Cinder Gap). Godot's --fixed-fps 60 makes it quick.

const MAXN := 0.643      # the steepest ground you can stand on (Player.floor_max_angle, 50 degrees)
const EDGE := 24         # cells left off at the rim of the map

var pt
var game
var me
var w
var t: Terrain
var n := 0
var half := 0.0
var ys := PackedFloat32Array()      # the floor in each cell
var ok := PackedByteArray()         # 0: no room, 1: you can stand, 2: too steep (you slide)
var up := PackedFloat32Array()      # how far the body's middle is above the floor there
var space: PhysicsDirectSpaceState3D
var shape: PhysicsShapeQueryParameters3D


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	w = game.world
	t = w.terrain
	space = me.get_world_3d().direct_space_state
	pt._say("The whole map: %s, seed %s" % [str(w.map), Settings.arg("seed", "?")])
	game._t_spawn = 99999.0
	await pt._clear_creatures()
	pt.godmode = true
	_footings()
	_people()
	await _pockets()


# ------------------------------------------------------------ 1. buildings
func _footings() -> void:
	var bad: Array = []
	var worst_up := -INF
	var worst_gap := -INF
	for b in w.buildings:
		var bl: Building = b
		var name := "%s%s at %s" % [bl.kind, " '%s'" % bl.opts["sign"] if bl.opts.has("sign") else "", str(Vector3i(bl.global_position))]
		var poke := -INF
		var gap := -INF
		var front := bl.d * 0.5 + (2.0 if bl.opts.get("porch", false) else 0.0)
		var x := -bl.w * 0.5
		while x <= bl.w * 0.5 + 0.01:
			var z := -bl.d * 0.5
			while z <= front + 0.01:
				var g := bl.to_global(Vector3(x, 0, z))
				var rel := t.sample(g.x, g.z) - bl.global_position.y
				poke = maxf(poke, rel)
				if x < -bl.w * 0.5 + 0.1 or x > bl.w * 0.5 - 0.6 or z < -bl.d * 0.5 + 0.1 or z > front - 0.6:
					gap = maxf(gap, -rel)
				z += 0.5
			x += 0.5
		worst_up = maxf(worst_up, poke)
		worst_gap = maxf(worst_gap, gap)
		if poke > 0.045:
			bad.append("%s: the ground comes %.2f m up through the floor" % [name, poke])
		if gap > 0.35:   # (the stones along the walls go 0.4 m down)
			bad.append("%s: %.2f m of air under it" % [name, gap])
	for s in bad:
		pt._say("  " + s)
	pt._check(bad.is_empty(), "all %d buildings sit level on their ground (at most %.2f m of earth above the floor line, %.2f m of air under a wall)" % [w.buildings.size(), worst_up, worst_gap])


# ------------------------------------------------------------ 3. people
func _people() -> void:
	var bad: Array = []
	for id in w.npcs:
		var who: Node3D = w.npcs[id]
		if not who.is_visible_in_tree() or World.is_deep(who.global_position):
			continue
		var from := who.global_position + Vector3.UP * 0.9
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, GameData.L_WORLD)
		var ex: Array[RID] = []
		for c in who.find_children("*", "CollisionObject3D", true, false):
			ex.append((c as CollisionObject3D).get_rid())
		if who is CollisionObject3D:
			ex.append((who as CollisionObject3D).get_rid())
		q.exclude = ex
		var hit := space.intersect_ray(q)
		var off := 99.0 if hit.is_empty() else who.global_position.y - (hit["position"] as Vector3).y
		if absf(off) > 0.15:
			bad.append("%s %.2f m %s the floor" % [id, absf(off), "above" if off > 0.0 else "in"])
	pt._check(bad.is_empty(), "everyone stands on the floor (%d people) %s" % [w.npcs.size(), str(bad) if not bad.is_empty() else ""])


# ------------------------------------------------------------ 2. where you can get to, and back from
func _cell(p: Vector3) -> int:
	var i := int(roundf(p.x + half))
	var j := int(roundf(p.z + half))
	return -1 if i < 0 or j < 0 or i >= n or j >= n else j * n + i


func _at(c: int) -> Vector3:
	return Vector3(c % n - half, ys[c], c / n - half)


func _pockets() -> void:
	half = Terrain.SIZE * 0.5 - EDGE
	n = int(half * 2.0) + 1
	ys.resize(n * n)
	ok.resize(n * n)
	up.resize(n * n)
	shape = PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.33
	cap.height = 1.76
	shape.shape = cap
	shape.collision_mask = GameData.L_WORLD | GameData.L_GLASS | GameData.L_RAIL   # (doors open)
	var ex: Array[RID] = [me.get_rid()]
	shape.exclude = ex
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = shape.collision_mask
	ray.exclude = ex
	for j in range(n):
		if j % 40 == 0:
			await pt.get_tree().process_frame
		for i in range(n):
			var c := j * n + i
			var x := i - half
			var z := j - half
			var g := t.sample(x, z)
			ray.from = Vector3(x, g + 1.9, z)
			ray.to = Vector3(x, g - 1.0, z)
			var hit := space.intersect_ray(ray)
			ys[c] = g if hit.is_empty() else float(hit["position"].y)
			var ny := t.normal_at(x, z).y if hit.is_empty() else float(hit["normal"].y)
			up[c] = 0.88 + cap.radius * (1.0 / maxf(ny, 0.3) - 1.0) + 0.05
			shape.transform = Transform3D(Basis(), Vector3(x, ys[c] + up[c], z))
			if ny < 0.05 or not space.intersect_shape(shape, 1).is_empty():
				ok[c] = 0
			else:
				ok[c] = 1 if ny >= MAXN else 2
	# the steps between them: bit k set = from here you can get to neighbour k
	var dirs: Array = [1, n + 1, n, n - 1, -1, -n - 1, -n, -n + 1]
	var steps := PackedInt32Array()
	steps.resize(n * n)
	for j in range(1, n - 1):
		if j % 20 == 0:
			await pt.get_tree().process_frame
		for i in range(1, n - 1):
			var c := j * n + i
			if ok[c] == 0:
				continue
			for k in range(4):
				var o: int = c + dirs[k]
				if ok[o] == 0:
					continue
				var way := _between(c, o, 1.0 if k % 2 == 0 else 1.414)
				if way & 1:
					steps[c] |= 1 << k
				if way & 2:
					steps[o] |= 1 << (k + 4)
	# from town, and from the far side of the bridges (a deck high over the ground isn't on this map)
	var homes: Array = []
	for h in ["footbridge_a", "footbridge_b", "bridge_a", "bridge_b", "trestle_a", "trestle_b"]:
		if w.locations.has(h):
			homes.append(_near(w.locations[h], 5.0, []))
	homes.append(_near(w.town_spawn, 5.0, []))
	homes = homes.filter(func(c: int) -> bool: return c >= 0)
	var reach := _flood(homes, steps, dirs, false)
	var back := _flood(homes, steps, dirs, true)
	var both := 0
	var lost: Array = []
	for c in range(n * n):
		if reach[c] and back[c]:
			both += 1
		elif reach[c] and ok[c] == 1:
			var p := _at(c)
			if game.saga and game.saga.gorge_floor(p):
				continue   # (E climbs out of the gorge: --pt-gorge)
			if w.building_at(p + Vector3.UP * 0.5) != null:
				continue   # (indoors: --pt-doors)
			lost.append(c)
	if Settings.has_arg("pt-map-look"):   # --pt-map-look=wool_fence or x,z: draw the ground round there, and stop
		_draw(reach, back)
		return
	var groups := _groups(lost, dirs)
	pt._say("  %d m2 to walk about in, %d pockets to try" % [both, groups.size()])
	pt._check(both > 20000, "there's a whole valley to walk about in (%d m2)" % both)
	var traps := 0
	for g: Array in groups:
		if not await _gets_out(g, back):
			traps += 1
			var mid := _at(g[g.size() / 2])
			pt._say("  TRAP: %d m2 at %s, ground %.1f, %.0f m from town (%s)" % [g.size(), str(Vector3i(mid)), t.sample(mid.x, mid.z), mid.distance_to(w.town_spawn), _what(mid)])
	pt._check(traps == 0, "nowhere on the map traps you (%d pockets tried by really walking out, %d traps)" % [groups.size(), traps])
	# what you have to walk to
	var far: Array = []
	var seen := 0
	for id in w.locations:
		var p: Vector3 = w.locations[id]
		if World.is_deep(p) or absf(p.y - t.sample(p.x, p.z)) > 1.8 or w.building_at(p + Vector3.UP * 0.5) != null:
			continue
		if game.saga and game.saga.gorge_floor(p):
			continue
		seen += 1
		if _near(p, 3.5, [reach, back]) < 0:
			far.append("%s %s (%s)" % [id, str(Vector3i(p)), _what(p)])
	for s in w.spots:
		var p: Vector3 = s["pos"]
		if World.is_deep(p) or w.building_at(p + Vector3.UP * 0.5) != null or (game.saga and game.saga.gorge_floor(p)):
			continue
		if s.get("high", false):
			continue   # (up the fire tower: --pt-gap climbs it)
		seen += 1
		if _near(p, 2.2, [reach, back]) < 0:
			far.append("%s spot %s (%s)" % [s["kind"], str(Vector3i(p)), _what(p)])
		elif absf(p.y - t.sample(p.x, p.z)) > 0.6:
			far.append("%s spot %s is %.1f m off the ground" % [s["kind"], str(Vector3i(p)), p.y - t.sample(p.x, p.z)])
	pt._check(far.is_empty(), "every place and search spot can be walked to (%d) %s" % [seen, str(far) if not far.is_empty() else ""])


## Bit 1: you can get from a to b, bit 2: from b to a. Walking, or a jump up something no higher than 0.8 m.
func _between(a: int, b: int, dist: float) -> int:
	var rise := ys[b] - ys[a]
	var out := 0
	var clear := -1
	for hop: float in [0.06, 0.62]:
		var from := _at(a) + Vector3.UP * (up[a] + hop)
		var to := _at(b) + Vector3.UP * (up[b] + hop)
		shape.transform = Transform3D(Basis(), from)
		shape.motion = to - from
		if space.cast_motion(shape)[0] > 0.99:
			clear = 0 if hop < 0.1 else 1
			break
	shape.motion = Vector3.ZERO
	if clear < 0:
		return 0
	var steep := 1.15 * dist   # (just under 50 degrees)
	# up: on ground you can stand on, no steeper than you can walk, or a jump
	if rise <= 0.0 or (ok[a] == 1 and ok[b] == 1 and (rise < steep or rise < 0.8)):
		out |= 1
	if rise >= 0.0 or (ok[a] == 1 and ok[b] == 1 and (-rise < steep or -rise < 0.8)):
		out |= 2
	return out


func _flood(from: Array, steps: PackedInt32Array, dirs: Array, backward: bool) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(n * n)
	var todo := PackedInt32Array(from)
	for c in from:
		seen[c] = 1
	while not todo.is_empty():
		var c := todo[todo.size() - 1]
		todo.resize(todo.size() - 1)
		for k in range(8):
			var o: int = c + dirs[k]
			if o < 0 or o >= n * n or seen[o]:
				continue
			if (steps[o] >> ((k + 4) % 8)) & 1 if backward else (steps[c] >> k) & 1:
				seen[o] = 1
				todo.append(o)
	return seen


func _groups(cells: Array, dirs: Array) -> Array:
	var left := {}
	for c in cells:
		left[c] = true
	var out: Array = []
	for c in cells:
		if not left.has(c):
			continue
		left.erase(c)
		var g: Array = [c]
		var k := 0
		while k < g.size():
			for d: int in dirs:
				if left.has(g[k] + d):
					left.erase(g[k] + d)
					g.append(g[k] + d)
			k += 1
		out.append(g)
	return out


## The nearest cell you can stand in, within `r` metres (and in all of the `sets`), or -1.
func _near(p: Vector3, r: float, sets: Array) -> int:
	var best := -1
	var bd := INF
	var ri := int(ceilf(r))
	for dj in range(-ri, ri + 1):
		for di in range(-ri, ri + 1):
			var c := _cell(p + Vector3(di, 0, dj))
			if c < 0 or ok[c] != 1:
				continue
			var fits := true
			for s: PackedByteArray in sets:
				fits = fits and s[c] == 1
			var q := _at(c)
			var dd := Vector2(q.x - p.x, q.z - p.z).length()
			if fits and dd <= r and dd < bd:
				bd = dd
				best = c
	return best


## Drops the real player in, and lets them walk and jump, like a kid would. True if they end up somewhere you can
## walk home from.
func _gets_out(g: Array, back: PackedByteArray) -> bool:
	var start: Vector3 = await pt._settle(_at(g[g.size() / 2]) + Vector3.UP * 0.15)
	for k in range(16):
		var a := TAU * k / 16.0
		await pt._settle(start + Vector3.UP * 0.05)
		me.pitch = 0.0
		Input.action_press("move_forward")
		var s := 0.0
		while s < 5.0:
			me.yaw = a
			await pt._wait(0.1)
			s += 0.1
			if int(s * 10.0) % 8 == 4:
				Input.action_press("jump")
			elif int(s * 10.0) % 8 == 5:
				Input.action_release("jump")
			var c := _cell(me.global_position)
			if me.is_on_floor() and c >= 0 and back[c] and absf(me.global_position.y - ys[c]) < 0.8 and me.global_position.distance_to(start) > 1.5:
				Input.action_release("jump")
				Input.action_release("move_forward")
				return true
		Input.action_release("jump")
		Input.action_release("move_forward")
	return false


## The ground round a place, 2 m a step: the floor's height, and * can't get back from here, ! too steep to stand,
## # no room, ? can't get here.
func _draw(reach: PackedByteArray, back: PackedByteArray) -> void:
	var what := Settings.arg("pt-map-look")
	var mid: Vector3 = w.locations[what] if w.locations.has(what) else Vector3(float(what.get_slice(",", 0)), 0, float(what.get_slice(",", 1)))
	for dz in range(-26, 27, 2):
		var line := "%6d " % int(mid.z + dz)
		for dx in range(-30, 31, 2):
			var c := _cell(mid + Vector3(dx, 0, dz))
			line += "%5.1f%s" % [ys[c], "#" if ok[c] == 0 else ("*" if reach[c] and not back[c] else ("!" if ok[c] == 2 else ("?" if not reach[c] else " ")))]
		print("LOOK ", line)
	for p: Array in t.pads:
		var d := (p[0] as Vector2).distance_to(Vector2(mid.x, mid.z))
		if d < float(p[1]) + float(p[4]):
			print("LOOK pad at %s r %.1f h %.1f reach %.0f, %.1f m away" % [str((p[0] as Vector2).round()), p[1], p[2], p[4], d])


## What's nearby, for the report.
func _what(p: Vector3) -> String:
	var best := "nothing near"
	var bd := 40.0
	for id in w.locations:
		var d := (w.locations[id] as Vector3).distance_to(p)
		if d < bd:
			bd = d
			best = "%.0f m from %s" % [d, id]
	return best
