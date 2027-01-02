extends RefCounted
## --pt-rim (with --playthrough), in either valley:
## 1. People's places are clear of anything solid (Danny once stood in the station platform).
## 2. Bullet holes: in the ground, a tree, a wall and a door; never on what's alive.
## 3. The people you find walk with you to where they belong.
## 4. Cinder Gap: shots off the bridges go down into the gorge, the rim has no gaps, and animals and monsters come at you
##    over the bridge or round the end, never into the gorge; one that's down there climbs out.

const GUN_FX := preload("res://scripts/game/gun_fx.gd")
const ESCORT := preload("res://scripts/game/escort.gd")

var pt
var game
var me
var w
var t: Terrain
var space: PhysicsDirectSpaceState3D


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	w = game.world
	t = w.terrain
	space = me.get_world_3d().direct_space_state
	game._t_spawn = 99999.0
	await pt._clear_creatures()
	pt.godmode = true
	if t.cinder():
		_measure()
	var part := Settings.arg("pt-rim", "")   # --pt-rim=look, walk or gorge: only that part (to run them side by side)
	if part in ["", "1", "true", "look"]:
		_places()
		if t.cinder():
			_fence()
			await _bridge_shots()
		await _holes()
	if part == "pics":
		await _pics()
	if part in ["", "1", "true", "walk"]:
		await _walkers()
	if part in ["", "1", "true", "gorge"] and t.cinder():
		await _monsters()


## Where things are in this valley.
func _measure() -> void:
	var f: Vector3 = w.locations["town_fire"]
	var bs := 0.0
	for i in range(1200):
		if w.track_at(i * 0.5).distance_to(f) < w.track_at(bs).distance_to(f):
			bs = i * 0.5
	pt._say("  the fire is %.1f m to the platform's side of the track, %.1f m along from the platform's middle; the footbridge's ends are %.0f and %.0f m from the middle of town; its trestle end %.0f m" % [
		(f - w.track_at(bs)).dot(w.track_side(bs)), bs - (w.park_s - 28.0), w.locations["footbridge_a"].distance_to(w.town_center), w.locations["footbridge_b"].distance_to(w.town_center), w.locations["trestle_a"].distance_to(w.town_center)])
	for s: float in [w.cinder.trestle_s0, w.cinder.trestle_s0 + 3.0, w.cinder.trestle_s1 - 3.0, w.cinder.trestle_s1]:
		var q: Vector3 = w.track_at(s)
		pt._say("  trestle deck %.1f m above the ground, %.1f m from the creek" % [q.y - Terrain.RAIL_TOP - t.sample(q.x, q.z), t.river_dist(q.x, q.z)])
	var low := []
	for v in range(215, 296, 5):
		var p := t.from_uv(t.river_u(v) - 14.2, v)
		low.append("%d: %.1f (rail %.0f)" % [v, t.sample(p.x, p.z), t.rail_dist(p.x, p.z)])
	pt._say("  west rim: %s" % ", ".join(low))
	var t0 := Time.get_ticks_usec()
	for i in range(200):
		w.gorge.route(w.gorge.rim(-20.0 - i * 0.3, -1.0, 8.0), w.gorge.rim(20.0 + i * 0.2, 1.0, 12.0))
	var us := (Time.get_ticks_usec() - t0) / 200.0
	pt._check(us < 600.0, "working out a way round the gorge is quick (%.0f microseconds; 45 creatures, 4 times a second: %.2f ms a frame)" % [us, us * 45.0 * 4.0 / 60.0 / 1000.0])


func _places() -> void:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = GameData.L_WORLD | GameData.L_RAIL
	var bad := []
	var n := 0
	for k: String in w.npc_places:
		var p: Vector3 = w.npc_places[k][0]
		if k.begins_with("home_"):
			if not (k.substr(5) in Story.NPCS and Story.place_for(k.substr(5), game.story_ctx()) == "home"):
				continue   # (nobody ever stands there)
		n += 1
		q.transform = Transform3D(Basis(), p + Vector3.UP * 0.95)
		for h in space.intersect_shape(q, 1):
			bad.append("%s in %s" % [k, (h["collider"] as Node).get_path()])
		var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.8, p + Vector3.DOWN * 3.0, GameData.L_WORLD))
		var off := 9.0 if ray.is_empty() else p.y - (ray["position"] as Vector3).y
		if absf(off) > 0.12:
			bad.append("%s %.2f m off the floor" % [k, off])
	pt._check(bad.is_empty() and n > 5, "every place someone stands is on the floor and clear of everything solid (%d places) %s" % [n, str(bad.slice(0, 8)) if not bad.is_empty() else ""])


# ------------------------------------------------------------ bullet holes
func _count() -> int:
	return GUN_FX._holes.filter(func(x: Variant) -> bool: return is_instance_valid(x)).size()


func _last() -> Decal:
	return GUN_FX._holes[-1] if _count() > 0 else null


func _gun(id: String) -> void:
	Profile.give_weapon(id)
	Profile.add_item(str(GameData.WEAPONS[id]["ammo"]), 40)
	me.refresh_loadout()
	if me.weapon_id != id:
		await pt._press("slot_%d" % GameData.weapon_key(id))
		await pt._wait(0.8)
	for i in range(80):
		if me.mag > 0 and not me.reloading:
			break
		if not me.reloading:
			await pt._press("reload")
		await pt._wait(0.1)


## Fire at `at` from where you stand: where the shot made its hole, or INF.
func _shot(at: Vector3) -> Vector3:
	await _gun("revolver")
	await pt._wait(0.6)
	pt._look_at(at)
	await pt._wait(0.1)
	pt._look_at(at)
	var was: Decal = _last()
	await pt._press("fire")
	await pt._wait(0.15)
	var now: Decal = _last()
	return Vector3.INF if now == null or now == was else now.global_position


func _holes() -> void:
	var c: Vector3 = w.station_house.to_global(Vector3(0, 0, -w.station_house.d * 0.5 - 6.0))
	c.y = w.ground_y(c)
	await pt._walk_to(c)
	var at: Vector3 = me.eye_pos() + me.look_dir() * 4.0
	at.y = c.y - 0.3
	var got := await _shot(at)
	pt._check(got != Vector3.INF and absf(got.y - w.ground_y(got)) < 0.6, "a shot at the ground leaves a hole there")
	# a building's wall and door, from 4 m in front
	var b: Building = w.station_house
	var front: Vector3 = b.to_global(Vector3(0.0, 0.0, b.d * 0.5 + 4.0))
	front.y = w.ground_y(front)
	await pt._walk_to(b.door_world() + (front - b.to_global(Vector3(0, 0, b.d * 0.5))).normalized() * 1.6)
	got = await _shot(b.door_world() + Vector3.UP * 0.2)
	var d := _last()
	var on_door := d != null and d.get_parent() is CollisionObject3D and (d.get_parent() as CollisionObject3D).collision_layer == GameData.L_DOOR
	pt._check(got != Vector3.INF and on_door, "a shot at a door leaves a hole that swings with it (%s)" % str(d.get_parent().get_path() if d else ""))
	got = await _shot(b.to_global(Vector3(1.6, 1.6, b.d * 0.5)))
	pt._check(got != Vector3.INF and absf(b.to_local(got).z - b.d * 0.5) < 0.3, "and one at the wall")
	# a tree: the nearest thick one with a clear line
	var tree := Vector3.INF
	var ball := SphereShape3D.new()
	ball.radius = 30.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = GameData.L_WORLD
	q.transform = Transform3D(Basis(), w.locations["cabin_1"] if w.locations.has("cabin_1") else w.locations["hank_lost"])
	for h in space.intersect_shape(q, 400):
		var sb := h["collider"] as StaticBody3D
		var cs := sb.shape_owner_get_owner(sb.shape_find_owner(int(h["shape"]))) as CollisionShape3D if sb else null
		if cs and cs.shape is CylinderShape3D and (cs.shape as CylinderShape3D).height > 5.0 and (cs.shape as CylinderShape3D).radius > 0.2:
			tree = cs.global_position
			tree.y = w.ground_y(tree)
			break
	if tree != Vector3.INF:
		var from := tree + Vector3(2.5, 0, 0)
		from.y = w.ground_y(from)
		await pt._walk_to(from)
		got = await _shot(tree + Vector3.UP * 1.5)
		pt._check(got != Vector3.INF and Vector2(got.x - tree.x, got.z - tree.z).length() < 0.9, "a shot at a tree leaves a hole in it")
	# the shotgun: one for each pellet, and never more than there may be
	await _gun("shotgun")
	var n0 := _count()
	await pt._wait(0.5)
	pt._look_at(tree + Vector3.UP * 0.1 if tree != Vector3.INF else me.global_position + Vector3(1, 0, 0))
	await pt._press("fire")
	await pt._wait(0.2)
	pt._check(_count() >= n0 + 6, "a shotgun leaves one for every pellet (%d)" % (_count() - n0))
	for i in range(90):
		GUN_FX.hole(w.station_house.body, b.to_global(Vector3(1.6, 1.0 + i * 0.01, b.d * 0.5)), b.global_basis.z, "revolver")
	pt._check(_count() <= GUN_FX.MAX_HOLES, "the oldest ones go when there are many (%d)" % _count())
	# what a friend sees: their computer sends where the shot ended
	n0 = _count()
	var was := _last()
	var e: Vector3 = b.to_global(Vector3(1.6, 1.6, b.d * 0.5))
	GUN_FX.friend_hit(game, e + b.global_basis.z * 4.0, e, "rifle", true)
	pt._check(_last() != was, "a friend's shot leaves one on this computer too")
	# and a creature: no hole hanging in the air
	var dp: Vector3 = me.global_position + Vector3.UP * 25.0
	was = _last()
	GUN_FX.friend_hit(game, dp + Vector3.UP * 1.5, dp + Vector3.UP * 1.2, "rifle", true)
	pt._check(_last() == was, "one that ends in mid-air (in a creature) doesn't")


# ------------------------------------------------------------ people who walk with you
## Walk the robot toward `to` and watch `who` come along.
func _watch(who: Npc, to: Vector3, done: Callable, secs: float) -> Dictionary:
	var out := {"far": 0.0, "off": 0.0, "walls": 0, "gait": 0.0, "moved": 0.0, "steps": 0}
	var prev := who.global_position
	Input.action_press("move_forward")
	var s := 0.0
	while s < secs and not done.call():
		pt._look_at(Vector3(to.x, me.eye_pos().y, to.z))
		if Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length() < 1.0:
			Input.action_release("move_forward")
		await pt._wait(0.1)
		s += 0.1
		if who.visible:
			var at := who.global_position
			var hop := at.distance_to(prev)
			if hop > 0.05 and hop < 3.0:
				out["moved"] += hop
				out["steps"] += 1
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(prev + Vector3.UP * 1.1, at + Vector3.UP * 1.1, GameData.L_WORLD)).is_empty():
					out["walls"] += 1
			var g := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.9, at + Vector3.DOWN * 2.0, GameData.L_WORLD))
			out["off"] = maxf(out["off"], absf(at.y - (g["position"] as Vector3).y) if not g.is_empty() else 9.0)
			out["far"] = maxf(out["far"], at.distance_to(me.global_position))
			out["gait"] = maxf(out["gait"], absf((who.rig["legs"][0] as Node3D).rotation.x))
			prev = at
	Input.action_release("move_forward")
	out["secs"] = s
	return out


func _walkers() -> void:
	for id: String in ESCORT.WHO:
		var spec: Array = ESCORT.WHO[id]
		var from := str(spec[0][0])
		var to := str(spec[1][-1] if id in ["wade", "danny", "hank"] else spec[1][0])
		if not w.npcs.has(id) or not w.npc_places.has(from) or not w.npc_places.has(to):
			continue
		var n: Npc = w.npcs[id]
		n.escort = null
		n.set_meta("place", "-")
		w.place_npc(id, from)
		var start: Vector3 = w.npc_places[from][0]
		var home: Vector3 = w.npc_places[to][0]
		pt._check(n.escort == null and n.global_position.distance_to(start) < 0.1, "%s waits at %s" % [id, from])
		var by := start + Vector3(1.6, 0, 0)
		for k in range(8):   # a spot beside them you can stand on
			var c := start + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0) * 1.7
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(start + Vector3.UP, c + Vector3.UP, GameData.L_WORLD)).is_empty() and absf(w.ground_y(c) - start.y) < 1.2:
				by = c
				break
		by.y = w.ground_y(by) if not World.is_deep(by) else start.y
		await pt._walk_to(by)
		w.place_npc(id, to)
		pt._check(n.escort != null and n.visible and n.global_position.distance_to(start) < 0.5, "%s doesn't vanish when you've found them: they come with you" % id)
		# off you go, the way that's clear
		var way := Vector3.ZERO
		var best := 0.0
		for k in range(16):
			var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 16.0)
			var far := 12.0
			for h: float in [0.5, 1.4]:
				var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP * h, me.global_position + Vector3.UP * h + d * 12.0, GameData.L_WORLD | GameData.L_DOOR | GameData.L_RAIL))
				if not r.is_empty():
					far = minf(far, me.global_position.distance_to(r["position"]))
			if me.test_move(Transform3D(me.global_basis, me.global_position + Vector3.UP * 0.3), d * 7.0):
				far = minf(far, 1.0)   # (something low in the way)
			if far > best:
				best = far
				way = d
		var goal: Vector3 = me.global_position + way * maxf(best - 1.0, 1.0)
		var inn: Building = w.building_at(start + Vector3.UP)
		if inn:   # indoors: out through the door
			inn.set_door(true)
			await pt._wait(0.8)
			var mid := inn.door_world()
			await _watch(n, inn.to_global(Vector3(inn.door_center_local.x, 0, inn.d * 0.5 - 1.2)), func() -> bool: return false, 2.5)
			goal = mid + inn.global_basis.z * 7.0
			best = 8.0
		var r := await _watch(n, goal, func() -> bool: return false, 7.0)
		pt._say("  (%.1f m of open ground, walked %.1f m)" % [best, me.global_position.distance_to(by)])
		pt._check(float(r["moved"]) > minf(best - 4.0, 4.0) and int(r["walls"]) == 0 and float(r["off"]) < 0.45 and float(r["far"]) < 12.0 and float(r["gait"]) > 0.1,
			"%s walks behind you (%.1f m, legs swinging %.2f, at most %.1f m away, %.2f m off the ground, through %d walls)" % [id, r["moved"], r["gait"], r["far"], r["off"], r["walls"]])
		pt._check(n.global_position.distance_to(me.global_position) < 4.5 and n.escort != null and n.escort.speed < 0.3, "and stops when you stop (%.1f m behind)" % n.global_position.distance_to(me.global_position))
		# through a door, up a shaft...: a jump to 30 m from where they belong
		var near := Vector3.INF
		for k in range(40):
			var c := home + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 20.0) * (26.0 if k < 20 else 15.0)
			c.y = w.ground_y(c)
			if w.building_at(c + Vector3.UP) == null and (w.gorge == null or not w.gorge.inside(c.x, c.z, 2.0)) and n.escort != null and n.escort._clear(c, home):
				near = c
				break
		if near == Vector3.INF:
			pt._say("  (no open way to %s to try the last bit)" % to)
			continue
		await pt._walk_to(near)
		await pt._wait(0.6)
		var hid := n.visible and n.global_position.distance_to(me.global_position) < 4.0 and n.global_position.distance_to(me.global_position) > 0.8
		var r2 := await _watch(n, home + (near - home).normalized() * 5.0, func() -> bool: return n.escort == null, 25.0)
		pt._check(hid and n.visible and n.escort == null and n.global_position.distance_to(home) < 0.1 and float(r2["off"]) < 1.0 and float(r2["moved"]) > 5.0,
			"%s comes through after you and walks over to %s (%.1f m on foot, %.0f s, left: %s)" % [id, to, r2["moved"], r2["secs"], "none" if n.escort == null else "%.1f m, homing %s" % [n.global_position.distance_to(home), n.escort.homing]])
		await pt._wait(0.6)
		pt._check(absf((n.rig["legs"][0] as Node3D).rotation.x) < 0.02, "and stands still there")
		n.escort = null
	# back to how the story has them
	for id in w.npcs:
		w.npcs[id].set_meta("place", "-")
	game._story_world()


# ------------------------------------------------------------ the gorge
func _fence() -> void:
	var gaps := []
	var ball := SphereShape3D.new()
	ball.radius = 0.16
	var g = w.gorge
	var n := 0
	var v := Terrain.SINK_V + 1.0
	while v < 292.0:
		for side: float in [-1.0, 1.0]:
			var a: Vector3 = g.rim(v, side, 3.0)
			var b: Vector3 = g.rim(v, side, -0.5)
			if not t.in_bounds(a.x, a.z, 34.0) or not g._on(a).is_empty() or not g._on(b).is_empty():
				continue
			n += 1
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = ball
			q.collision_mask = GameData.L_WORLD | GameData.L_RAIL
			var shut := false
			for h: float in [0.5, 0.9]:
				var k := 0.0
				while k <= 1.0 and not shut:
					var p := a.lerp(b, k)
					p.y = t.sample(p.x, p.z) + h
					q.transform = Transform3D(Basis(), p)
					shut = not space.intersect_shape(q, 1).is_empty()
					k += 0.05
			if not shut:
				gaps.append("%s%.1f" % ["W" if side < 0.0 else "E", v])
		v += 0.3
	pt._check(gaps.is_empty() and n > 800, "no gap in the rail fence along the gorge (%d spots looked at; gaps: %s)" % [n, str(gaps.slice(0, 20))])


func _bridge_shots() -> void:
	var fa: Vector3 = w.locations["footbridge_a"]
	var fb: Vector3 = w.locations["footbridge_b"]
	var mid := (fa + fb) * 0.5
	var along := (fb - fa).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var spots := [[mid, side, "the footbridge"], [mid, -side, "the other side of the footbridge"]]
	var g: Vector2 = w.cinder.trestle_gap
	var s := lerpf(w.cinder.trestle_s0, g.x, 0.75)
	var tp: Vector3 = w.track_at(s) - Vector3(0, Terrain.RAIL_TOP, 0)
	spots.append([tp, w.track_side(s), "the trestle"])
	spots.append([tp, -w.track_side(s), "the other side of the trestle"])
	for sp: Array in spots:
		var at: Vector3 = sp[0]
		await pt._walk_to(at)
		var out: Vector3 = sp[1]
		# up against the side: it still stops you
		await pt._walk_until(at + out * 30.0, func() -> bool: return me.global_position.y < at.y - 3.0, 2.0)
		pt._check(me.global_position.y > at.y - 1.5, "the rail keeps you on %s" % sp[2])
		var miss := 0
		var tries := 0
		for deg: float in [20.0, 35.0, 50.0]:
			for turn: float in [-0.7, 0.0, 0.7]:
				var dir := out.rotated(Vector3.UP, turn) * cos(deg_to_rad(deg)) + Vector3.DOWN * sin(deg_to_rad(deg))
				var eye: Vector3 = me.eye_pos()
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * 60.0, GameData.L_WORLD))
				tries += 1
				if not hit.is_empty() and (hit["position"] as Vector3).distance_to(eye) < 4.0:
					miss += 1
					pt._say("  blocked %.1f m away by %s (%d down, %.1f to the side), at %s" % [(hit["position"] as Vector3).distance_to(eye), (hit["collider"] as Node).get_path(), int(deg), turn, str(hit["position"])])
		pt._check(miss == 0, "looking down off %s, nothing's in the way of a shot (%d of %d blocked)" % [sp[2], miss, tries])
		var got := await _shot(me.eye_pos() + out * 5.0 + Vector3.DOWN * 5.0)
		pt._check(got != Vector3.INF and got.y < at.y - 4.0, "a shot off %s hits the gorge below (%s)" % [sp[2], "%.1f m down" % (at.y - got.y) if got != Vector3.INF else "nothing"])


## Animals and monsters with you over the gorge from them, on the bridges, and down in it.
func _monsters() -> void:
	var g = w.gorge
	var fa: Vector3 = w.locations["footbridge_a"]
	var fv: float = t.to_uv(fa.x, fa.z).y
	var land: Vector3 = w.locations["boat_landing"]
	var mid: Vector3 = (fa + w.locations["footbridge_b"]) * 0.5
	var ts: float = lerpf(w.cinder.trestle_s0, w.cinder.trestle_gap.x, 0.7)
	var tr: Vector3 = w.track_at(ts) - Vector3(0, Terrain.RAIL_TOP, 0)
	# [what it tests, where you stand, where they start, do they have to get to you]
	var runs := [
		["you across the footbridge", g.rim(fv - 8.0, 1.0, 8.0), [g.rim(fv - 24.0, -1.0, 7.0), g.rim(fv - 30.0, -1.0, 9.0)], true],
		["you on the footbridge", mid, [g.rim(fv - 22.0, -1.0, 7.0), g.rim(fv + 8.0, 1.0, 7.0)], true],
		["you on the trestle", tr, [g.rim(t.to_uv(tr.x, tr.z).y + 10.0, g.side_of(w.track_at(w.cinder.trestle_s0)), 9.0)], true],
		["you a long way down the other side", g.rim(-110.0, 1.0, 8.0), [g.rim(-100.0, -1.0, 8.0)], false],
		["you down in the gorge", t.from_uv(t.river_u(fv + 24.0), fv + 24.0), [g.rim(fv + 30.0, -1.0, 7.0), g.rim(fv + 20.0, 1.0, 7.0)], false],
		["you at the boat landing", land, [g.rim(-170.0, -1.0, 9.0), g.rim(-170.0, 1.0, 9.0)], false],
	]
	var kinds := ["dwarf", "bear", "wendigo", "bigfoot", "bobcat", "grey", "chupacabra", "deer"]
	if GameData.CREATURES.has("sheepsquatch"):
		kinds.append("sheepsquatch")
	var only := Settings.arg("rim-run", "")   # --rim-run=0,2: only those
	if Settings.has_arg("rim-trace"):
		_around_gates()
	for ri in range(runs.size()):
		if only != "" and not str(ri) in only.split(","):
			continue
		var run: Array = runs[ri]
		game.hour = 23.0   # (by day the night ones only run away)
		var at: Vector3 = run[1]
		at.y = maxf(at.y if at.y > 10.0 else t.sample(at.x, at.z), Terrain.WATER - 1.0)
		await pt._walk_to(at)
		var fell := {}
		var came := {}
		var late := []
		for pass_n in range(2):
			var cs := []
			for i in range(kinds.size()):
				if i % 2 != pass_n:
					continue
				var from: Vector3 = (run[2] as Array)[i % (run[2] as Array).size()]
				from += Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
				var c: Creature = game.spawn_creature(kinds[i], from)
				c.awareness[me.peer_id] = 1.5
				cs.append(c)
			var s := 0.0
			while s < (32.0 if ri == 0 else 24.0):
				for c: Creature in cs:
					if not is_instance_valid(c) or c.state == Creature.DEAD:
						continue
					if c.type != "deer" and c.state != Creature.CHASE and c.state != Creature.ATTACK and c.type != "sheepsquatch":
						c.target_id = me.peer_id
						c._set_state(Creature.CHASE, 20.0)
					c.last_seen_t = game.now
					c.last_known = me.global_position
					c.st = minf(c.st, 10.0)
					if g.down_in(c.global_position) and g._on(c.global_position).is_empty():
						if not fell.has(c.type):
							fell[c.type] = "%s v=%.0f at %.0f s" % [c.type, t.to_uv(c.global_position.x, c.global_position.z).y, s]
					if c.global_position.distance_to(me.global_position) < 4.5:
						came[c.type] = true
				if Settings.has_arg("rim-trace") and fmod(s, 2.0) < 0.19:
					for c: Creature in cs:
						if is_instance_valid(c) and c.state != Creature.DEAD and not came.has(c.type):
							_trace(c, s)
				await pt._wait(0.2)
				s += 0.2
				me.hp = me.max_hp
				if me.downed:
					me.revive()
			for c: Creature in cs:
				if is_instance_valid(c) and not came.has(c.type) and c.type != "deer":
					late.append("%s at %s" % [c.type, str(t.to_uv(c.global_position.x, c.global_position.z).round())])
			await pt._clear_creatures()
			await pt._walk_to(at)
		pt._check(fell.is_empty(), "%s: nothing walks into the gorge (%s)" % [run[0], str(fell.values()) if not fell.is_empty() else "%d kinds" % kinds.size()])
		if run[3]:      # (not the deer; the sheepsquatch has its own ways, and a bobcat gives up when you are that far off)
			pt._check(came.size() >= kinds.size() - (4 if ri == 0 else 3), "and they still get to you (%d of %d did; not: %s)" % [came.size(), kinds.size() - 1, str(late)])
		else:
			pt._say("  %d got to you; the rest: %s" % [came.size(), str(late)])
	if only == "" or "7" in only.split(","):
		await _town_stays_safe()
	if only == "" or "8" in only.split(","):
		await _bridge_trap()
	if only != "" and not "9" in only:
		return
	# one that lands in it anyway climbs out, on its own side
	await pt._walk_to(g.rim(fv + 20.0, 1.0, 14.0))
	for side: float in [-1.0, 1.0]:
		for kind: String in ["dwarf", "bear"]:
			var v := 60.0 + 30.0 * side
			var from := t.from_uv(t.river_u(v) + side * 2.0, v)
			from.y = Terrain.WATER
			var c: Creature = game.spawn_creature(kind, g.rim(v, side, 6.0))
			c.global_position = from
			var s := 0.0
			while s < 20.0 and (s < 1.5 or g.inside(c.global_position.x, c.global_position.z, 0.5)):
				await pt._wait(0.2)
				s += 0.2
			pt._check(not g.inside(c.global_position.x, c.global_position.z, 0.5) and g.side_of(c.global_position) == side and absf(c.global_position.y - t.sample(c.global_position.x, c.global_position.z)) < 1.0,
				"a %s down in the gorge climbs back out (%.0f s)" % [kind, s])
			await pt._clear_creatures()


# ------------------------------------------------------------ pictures
## --pt-rim=pics --pics=/some/folder (with a window): holes, rails, someone walking with you, the fire.
func _pics() -> void:
	var dir := Settings.arg("pics")
	game.hud.visible = false
	game.hour = 13.0
	var cam := Camera3D.new()
	cam.fov = 70.0
	game.add_child(cam)
	var snap := func(n: String, from: Vector3, to: Vector3) -> void:
		cam.global_position = from
		cam.look_at(to, Vector3.UP)
		cam.make_current()
		await pt._wait(0.7)
		cam.make_current()
		await RenderingServer.frame_post_draw
		me.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
	var b: Building = w.station_house
	await pt._walk_to(b.to_global(Vector3(3.5, 0, b.d * 0.5 + 5.0)))
	for i in range(5):
		await _shot(b.to_global(Vector3(1.55 + i * 0.16, 1.5 + (i % 2) * 0.14, b.d * 0.5)))
	await _shot(b.door_world() + Vector3.UP * 0.1)
	var at := b.to_global(Vector3(1.8, 1.55, b.d * 0.5))
	await snap.call("hole_near", at + b.global_basis.z * 1.1, at)
	await snap.call("hole_far", at + b.global_basis.z * 3.6 + Vector3.UP * 0.1, at)
	await pt._walk_to(b.to_global(Vector3(0, 0, -b.d * 0.5 - 6.0)))
	await _shot(me.global_position - b.global_basis.z * 2.5)
	if _last():
		var h := _last().global_position
		await snap.call("hole_ground", h + Vector3(0.7, 0.9, 0.7), h)
	if t.cinder():
		var f: Vector3 = w.locations["town_fire"]
		for id in ["danny", "wade"]:
			w.npcs[id].set_meta("place", "-")
			w.place_npc(id, "fire_" + id)
		var sd: Vector3 = w.track_side(w.park_s - 47.0)
		await snap.call("fire", f - sd * 4.0 + w.track_dir(w.park_s) * -6.0 + Vector3.UP * 2.4, f + Vector3.UP * 0.6)
		var mid: Vector3 = (w.locations["footbridge_a"] + w.locations["footbridge_b"]) * 0.5
		await pt._walk_to(mid + (w.locations["footbridge_a"] - mid) * 0.8)
		await snap.call("footbridge", mid + Vector3(0, 1.6, 0), mid + w.gorge._dir_v() * 9.0 + Vector3.DOWN * 7.0)
		var s: float = lerpf(w.cinder.trestle_s0, w.cinder.trestle_gap.x, 0.5)
		var tp: Vector3 = w.track_at(s) + Vector3.UP * 1.2
		await pt._walk_to(tp)
		await snap.call("trestle", tp, tp + w.track_side(s) * 6.0 + w.track_dir(s) * 6.0 + Vector3.DOWN * 3.0)
		await snap.call("bridge_end", w.locations["footbridge_b"] + Vector3(-5, 3.0, 6), w.locations["footbridge_b"] + Vector3.UP * 0.5)
		# Danny coming along
		var n: Npc = w.npcs["hank"]
		n.escort = null
		n.set_meta("place", "-")
		w.place_npc("hank", "hank_lost")
		var d: Npc = w.npcs["danny"]
		d.escort = null
		me.body_root.visible = false
		var open: Vector3 = w.track_at(w.park_s - 54.0) + w.track_side(w.park_s - 54.0) * 5.0
		open.y = w.ground_y(open)
		w.npc_places["cave_danny"] = [open, 0.0]
		d.set_meta("place", "-")
		w.place_npc("danny", "cave_danny")
		w.npc_places["fire_danny"] = [open + Vector3(200, 0, 0), 0.0]
		await pt._walk_to(open - w.track_dir(w.park_s) * 2.0)
		w.place_npc("danny", "fire_danny")
		Input.action_press("move_forward")
		for k in range(3):
			pt._look_at(me.eye_pos() - w.track_dir(w.park_s) * 5.0)
			await pt._wait(0.6)
			var look: Vector3 = d.global_position + Vector3.UP * 0.7
			cam.global_position = look + w.track_side(w.park_s) * 3.2 + w.track_dir(w.park_s) * 1.6 + Vector3.UP * 0.4
			cam.look_at(look, Vector3.UP)
			cam.make_current()
			await RenderingServer.frame_post_draw
			me.get_viewport().get_texture().get_image().save_png("%s/danny_%d.png" % [dir, k])
		Input.action_release("move_forward")


## The user's way of hunting: traps along the footbridge, and you wait at the far end of it.
func _bridge_trap() -> void:
	var wy: Dictionary = w.gorge.ways[0]
	var a: Vector3 = w.gorge._along(wy, 0.0)
	var b: Vector3 = w.gorge._along(wy, wy["len"])
	var near := 0.0 if w.gorge._far(a, w.town_center) > w.gorge._far(b, w.town_center) else 1.0   # (away from town)
	await pt._clear_creatures()
	await pt._walk_to(w.gorge._along(wy, absf(near * float(wy["len"]) - 3.0)))
	var ids := []
	for k in range(3):
		var at: Vector3 = w.gorge._along(wy, float(wy["len"]) * 0.5 + (k - 1) * 3.0)
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 2.0, GameData.L_WORLD))
		ids.append(770001 + k)
		game.traps._add(770001 + k, hit["position"] if not hit.is_empty() else at, 0.0, true, "Robot")
	game.hour = 23.0
	var v: float = t.to_uv(a.x, a.z).y
	var caught := {}
	var cs := []
	for kind: String in ["dwarf", "wendigo", "chupacabra"]:
		var c: Creature = game.spawn_creature(kind, w.gorge.rim(v - 14.0 - 3.0 * cs.size(), w.gorge.side_of(b if near == 0.0 else a), 7.0))
		c.awareness[me.peer_id] = 1.5
		cs.append(c)
	for k in range(125):
		for c: Creature in cs:
			if not is_instance_valid(c) or c.state == Creature.DEAD:
				continue
			if c.trapped_t > 0.0 and w.gorge.by_footbridge(c.global_position):
				caught[c.type] = true
			if c.state != Creature.CHASE and c.state != Creature.ATTACK:
				c.target_id = me.peer_id
				c._set_state(Creature.CHASE, 20.0)
			c.last_seen_t = game.now
			c.last_known = me.global_position
		await pt._wait(0.2)
		me.hp = me.max_hp
	pt._check(caught.size() >= 2, "traps on the footbridge catch what comes over it (%s)" % str(caught.keys()))
	for id: int in ids:
		game.traps._remove(id)
	await pt._clear_creatures()


## Standing in town, a few steps in from the bridge: whatever is after you comes no further than the edge of town.
func _town_stays_safe() -> void:
	var wy: Dictionary = w.gorge.ways[0]
	var a: Vector3 = w.gorge._along(wy, 0.0)
	var b: Vector3 = w.gorge._along(wy, wy["len"])
	var gate := a if w.gorge._far(a, w.town_center) < w.gorge._far(b, w.town_center) else b
	var at: Vector3 = w.town_center + ((gate - w.town_center) * Vector3(1, 0, 1)).normalized() * (World.TOWN_RADIUS - 5.0)
	at.y = t.sample(at.x, at.z) + 0.3
	game.hour = 23.0
	await pt._walk_to(at)
	var v: float = t.to_uv(gate.x, gate.z).y
	var s0: float = w.gorge.side_of(gate)
	var bites := 0.0
	var inside := {}
	var cs := []
	var i := 0
	for kind: String in ["dwarf", "wendigo", "bigfoot", "bobcat", "chupacabra", "bear"]:
		var c: Creature = game.spawn_creature(kind, w.gorge.rim(v + [-20.0, 20.0, 12.0][i % 3], s0 if i < 3 else -s0, 7.0))
		c.awareness[me.peer_id] = 1.5
		cs.append(c)
		i += 1
	var hp: float = me.hp
	for k in range(150):
		for c: Creature in cs:
			if not is_instance_valid(c) or c.state == Creature.DEAD:
				continue
			if c.state != Creature.CHASE and c.state != Creature.ATTACK and c.state != Creature.FLEE:
				c.target_id = me.peer_id
				c._set_state(Creature.CHASE, 20.0)
			if k > 20 and w.gorge._far(c.global_position, w.town_center) < World.TOWN_RADIUS - 5.0:   # (the rim can be inside the edge where they start; a heavy one skids a few steps before it turns)
				inside[c.type] = snappedf(w.gorge._far(c.global_position, w.town_center), 0.1)
		await pt._wait(0.2)
		bites += maxf(0.0, hp - me.hp)
		me.hp = me.max_hp
		hp = me.hp
	pt._check(w.in_town(me.global_position) and inside.is_empty() and bites <= 0.0, "in town, %.0f m from the bridge: nothing comes in after you (in: %s, hurt %.0f)" % [w.gorge._far(at, gate), str(inside), bites])
	await pt._clear_creatures()


## --rim-trace: every two seconds, where each one is, where it's going next and what it's up against.
func _trace(c: Creature, s: float) -> void:
	var uv := func(p: Vector3) -> String:
		var q := t.to_uv(p.x, p.z)
		return "(%.1f, %.1f; %.1f)" % [q.x, q.y, p.y]
	var hits := []
	for i in range(c.get_slide_collision_count()):
		var k := c.get_slide_collision(i)
		if absf(k.get_normal().y) < 0.7:
			var n: Node = k.get_collider()
			hits.append("%s/%s" % [n.get_parent().name, n.name])
	pt._say("  %4.1fs %-12s at %s st=%d to %s goal %s past=%s v=%.1f unstick=%.1f hit=%s" % [s, c.type, uv.call(c.global_position), c.state, uv.call(w.route_around(c.global_position, c._past_gorge(0.0))), uv.call(c.goal), "-" if c._past == Vector3.INF else "y", Vector2(c.velocity.x, c.velocity.z).length(), c.unstick_t, hits])


## What stands round each end of the footbridge: everything solid within 5 m, and a map of where there's room for a dwarf.
func _around_gates() -> void:
	for e: float in [0.0, 1.0]:
		var wy: Dictionary = w.gorge.ways[0]
		var gate: Vector3 = w.gorge._along(wy, e * float(wy["len"]))
		gate.y = t.sample(gate.x, gate.z)
		var inward: Vector3 = (w.gorge._along(wy, lerpf(4.0, float(wy["len"]) - 4.0, e)) - gate) * Vector3(1, 0, 1)
		inward = inward.normalized()
		var side := inward.cross(Vector3.UP)
		pt._say("  gate %d at %s, uv %s, %.1f m from the middle of town" % [int(e), gate.round(), t.to_uv(gate.x, gate.z), Vector2(gate.x - w.town_center.x, gate.z - w.town_center.z).length()])
		var names := {}
		for i in range(-6, 7):        # a row a metre, the bridge is up
			var row := ""
			for j in range(-8, 9):
				var p := gate - inward * i * -0.8 + side * j * 0.8
				p.y = maxf(t.sample(p.x, p.z), p.y if absf(j * 0.8) < 1.0 and i > 1 else -99.0) + 0.75
				var q := PhysicsShapeQueryParameters3D.new()
				var sh := SphereShape3D.new()
				sh.radius = 0.35
				q.shape = sh
				q.transform = Transform3D(Basis(), p)
				q.collision_mask = GameData.L_WORLD | GameData.L_BARRIER | GameData.L_RAIL | GameData.L_GLASS
				var hit := space.intersect_shape(q, 4)
				row += "." if hit.is_empty() else "#"
				for h in hit:
					var n: Node = h["collider"]
					names["%s/%s layer %d" % [n.get_parent().name, n.name, n.collision_layer]] = [i, j]
			pt._say("   %s" % row)
		pt._say("   %s" % str(names))
