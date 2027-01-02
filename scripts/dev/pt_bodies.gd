extends RefCounted
## --pt-bodies (with --playthrough): what you shot is still there when you come for it. Both parts.
## --pt-bodies=night | odd | save | ride | many | bridge | cost: only that one. Godot's --fixed-fps 60 makes it quick.

const BIG := ["bigfoot", "wendigo", "chupacabra", "hidebehind", "bear", "deer", "bobcat", "coyote"]

var pt
var game
var me
var w
var _saw := ""      # what the robot had in front of it, when it couldn't


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	w = game.world
	pt.godmode = true
	_quiet()
	var part := Settings.arg("pt-bodies", "")
	for q: Array in [["night", _night], ["odd", _odd], ["many", _many], ["save", _save], ["ride", _ride], ["bridge", _bridge], ["cost", _cost]]:
		if part == q[0] or (part in ["", "1", "true"] and q[0] != "cost"):
			pt._say("--- " + q[0])
			await pt._clear_creatures()
			await (q[1] as Callable).call()


## Nothing comes on its own.
func _quiet() -> void:
	if game.saga:
		game.saga.hunt._t = 99999.0
	game._t_spawn = 99999.0


func _kill(kind: String, at: Vector3) -> int:
	var c: Creature = game.spawn_creature(kind, at)
	if c == null:
		return 0
	c.global_position = at
	c.take_hit(99999.0, 1, false, Vector3.FORWARD, [], true)
	return c.cid


func _ground(near: Vector3, r0: float, r1: float) -> Vector3:
	for i in range(60):
		var at: Vector3 = w.random_point(near, r0, r1, false)
		if at != Vector3.INF and not w.in_town(at, 4.0):
			return at
	return Vector3.INF


## As if that many seconds more had gone by since they died.
func _older(secs: float) -> void:
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.state == Creature.DEAD:
			c.dead_t += secs


func _waiting() -> int:
	var n := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.state == Creature.DEAD and c.has_loot():
			n += 1
	return n


## Walk up to it and skin it with E like a player. True if it gave its loot.
func _skin(cid: int) -> bool:
	var c: Creature = game.creatures.get(cid)
	if c == null:
		return false
	if c.harvested:
		return true      # (two lay side by side: the last long E went straight on to this one)
	var item := str((c.cfg["loot"] as Dictionary).keys()[0])
	var had := Profile.count(item)
	for k in range(6):
		var to := Vector3(1.1, 0.3, 0).rotated(Vector3.UP, k * TAU / 6.0)
		await pt._walk_to(c.global_position + to)
		pt._look_at(c.global_position)
		await pt._wait(0.2)
		if int(me.target.get("id", -1)) == cid and str(me.target.get("kind", "")) == "harvest":
			break
	for other in range(3):      # (something else lies right on top of it: that one first)
		if str(me.target.get("kind", "")) != "harvest" or int(me.target["id"]) == cid:
			break
		await pt._press("interact", 0.1)
		await pt._wait(2.0)
	if c.harvested:
		return true
	if int(me.target.get("id", -1)) != cid:
		_saw = "E does something else here: '%s'" % me.interact_text
		return false
	_saw = "'%s', %.1f m from it%s%s" % [me.interact_text, me.global_position.distance_to(c.global_position), ", down" if me.downed else "", ", climbing" if me.climbing else ""]
	await pt._press("interact", 2.6)
	await pt._wait(0.4)
	return Profile.count(item) > had


# ------------------------------------------------------------ a night's hunting, and the morning after
func _night() -> void:
	game.day = maxi(game.day, 3)
	game.hour = 19.6
	game.hour_seconds_night = 5.0      # (a night in 50 seconds: the bodies get older as fast, _older)
	game.hour_seconds_day = 5.0
	var home: Vector3 = _ground(me.global_position, 30.0, 120.0)
	await pt._walk_to(home)
	game._t_spawn = 1.0   # (the game's own comings and goings, as on any night)
	if game.saga:
		game.saga.hunt._t = 1.0
	var good := {}
	var small := 0
	var t0: float = game.now
	while game.hour > 12.0 or game.hour < 5.5:   
		# a good kill every couple of seconds, and the small stuff that comes in packs
		var at := _ground(home, 15.0, 110.0)
		if at != Vector3.INF and good.size() < 26:
			var kind: String = BIG[good.size() % BIG.size()]
			var cid := _kill(kind, at)
			if cid:
				good[cid] = kind
		for k in range(2):
			at = _ground(home, 10.0, 60.0)
			if at != Vector3.INF and _kill("fairy" if k else "squirrel", at):
				small += 1
		if small % 3 == 0:   # and a walk: bodies wait however far off you are
			await pt._walk_to(_ground(home, 5.0, 60.0))
		await pt._wait(1.2)
		_older(20.0)
	pt._say("  shot %d good ones and %d small ones in %.0f s" % [good.size(), small, game.now - t0])
	while game.hour > 12.0 or game.hour < 6.3:
		await pt._wait(1.0)
	game._t_spawn = 99999.0
	if game.saga:
		game.saga.hunt._t = 99999.0
	for cid in game.creatures.keys():
		if (game.creatures[cid] as Creature).state != Creature.DEAD:
			game.remove_creature(cid)
	var left := 0
	var gone: Array = []
	for cid in good:
		var c: Creature = game.creatures.get(cid)
		if c and c.has_loot():
			left += 1
		else:
			gone.append(good[cid])
	pt._check(left == good.size(), "the morning after, all %d good kills still lie there (%d; gone: %s)" % [good.size(), left, ", ".join(gone)])
	var got := 0
	var tried := 0
	for cid in good:
		if tried < 10 and game.creatures.has(cid):
			tried += 1
			var ok := await _skin(cid)
			got += int(ok)
			if not ok:
				pt._say("  the %s at %s: %s" % [good[cid], str((game.creatures[cid] as Creature).global_position.round()) if game.creatures.has(cid) else "?", _saw])
	pt._check(tried > 0 and got == tried, "and each can be skinned (%d of %d)" % [got, tried])
	# and far longer than they used to be given (half an hour)
	_older(1795.0)
	var before := _waiting()
	await pt._wait(20.0)
	pt._check(_waiting() == before, "half an hour later too (%d of %d)" % [_waiting(), before])


# ------------------------------------------------------------ on roofs, bridges, towers, in the gorge
func _odd() -> void:
	game.hour = 9.0
	var spots: Array = []   # [name, where it's shot, kind, should it stay up there]
	for b: Building in w.buildings:
		if spots.size() < 6 and not World.is_deep(b.global_position) and not w.in_town(b.global_position):
			spots.append(["a roof", b.global_position + Vector3(0.6, b.h + 3.5, 0.8), "deer", false])
	for lad: Dictionary in w.ladders:
		if not World.is_deep(lad["bottom"]):
			spots.append(["a deck up a ladder", (lad["deck"] as Vector3) + Vector3.UP * 0.4, "fairy", true])
			spots.append(["above a tower", (lad["deck"] as Vector3) + Vector3.UP * 9.0, "mothman", false])
	if w.gorge:
		for wy: Dictionary in w.gorge.ways.slice(0, 1):
			spots.append(["the footbridge", w.gorge._along(wy, float(wy["len"]) * 0.5) + Vector3.UP * 0.5, "deer", true])
		for i in range(14):
			var v := lerpf(Terrain.SINK_V + 20.0, 170.0, i / 13.0)
			var a: Vector3 = w.gorge.rim(v, -1.0, 0.0)
			var b2: Vector3 = w.gorge.rim(v, 1.0, 0.0)
			spots.append(["over the gorge", a.lerp(b2, [0.1, 0.3, 0.5, 0.8][i % 4]) + Vector3.UP * 6.0, "mothman", false])
	else:
		spots.append(["the footbridge", (w.locations["bridge"] as Vector3) + Vector3.UP * 1.2, "deer", true])
	var at_all := {}
	for s: Array in spots:
		var cid := _kill(s[2], s[1])
		if cid:
			at_all[cid] = s
	await pt._walk_to(_ground(me.global_position, 20.0, 60.0))
	await pt._wait(float(Settings.arg("pt-wait", "250")))   # (out of reach, they used to go after four minutes)
	var there := 0
	var got := 0
	for cid in at_all:
		var s: Array = at_all[cid]
		var c: Creature = game.creatures.get(cid)
		if c == null:
			pt._say("  gone: %s shot at %s (%s)" % [s[2], str((s[1] as Vector3).round()), s[0]])
			continue
		there += 1
		var up: float = c.global_position.y - w.ground_y(c.global_position)
		var was := c.global_position
		var n: Vector3 = w.terrain.normal_at(was.x, was.z)
		var ok := await _skin(cid)
		got += int(ok)
		if not ok or (not bool(s[3]) and up > 1.5 and s[0] != "above a tower"):
			pt._say("  %s %s: lies at %s, %.1f m up, slope %.0f, skinned %s (%s)" % [s[2], s[0], str(was.round()), up, rad_to_deg(acos(clampf(n.y, -1, 1))), str(ok), _saw])
	pt._check(there == at_all.size(), "bodies on roofs, decks, bridges and in the gorge stay (%d of %d)" % [there, at_all.size()])
	pt._check(got == at_all.size(), "and you can get to every one (%d of %d)" % [got, at_all.size()])


# ------------------------------------------------------------ far too many
func _many() -> void:
	game.hour = 9.0
	var home: Vector3 = me.global_position
	var first: Array = []
	for i in range(30):
		first.append(_kill(BIG[i % BIG.size()], _ground(home, 20.0, 140.0)))
	for i in range(game.MAX_BODIES - 15):
		_kill("squirrel", _ground(home, 20.0, 140.0))
	await pt._wait(6.0)
	_older(400.0)
	var fresh := _kill("squirrel", _ground(home, 20.0, 60.0))
	game._t_spawn = 0.1
	await pt._wait(8.0)
	game._t_spawn = 99999.0
	var left := first.filter(func(cid: int) -> bool: return game.creatures.has(cid)).size()
	pt._check(left == first.size(), "with far too many about, the small ones go first: all %d good ones stay (%d)" % [first.size(), left])
	pt._check(game.creatures.has(fresh), "and never the one you just shot")
	pt._check(_waiting() <= game.MAX_BODIES, "but there's an end to it (%d)" % _waiting())


# ------------------------------------------------------------ quit, and carry on tomorrow
func _save() -> void:
	game.hour = 23.0
	var want := {}
	for i in range(18):
		var kind: String = BIG[i % BIG.size()]
		if _kill(kind, _ground(me.global_position, 15.0, 90.0)):
			want[kind] = int(want.get(kind, 0)) + 1
	await pt._wait(5.0)
	var bow: Creature = game.creatures[game.creatures.keys()[0]]
	bow.arrows_in = 3
	var file = JSON.parse_string(JSON.stringify(game.snapshot()))
	await pt._clear_creatures()
	pt._check(game.has_method("_bodies_back"), "the save keeps bodies")
	if not game.has_method("_bodies_back"):
		return
	var xp := Profile.xp
	var money := Profile.money
	game._bodies_back(file.get("bodies", []))
	await pt._wait(4.0)
	var have := {}
	var arrows := 0
	var last := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.state == Creature.DEAD and c.has_loot():
			have[c.type] = int(have.get(c.type, 0)) + 1
			arrows += c.arrows_in
			last = cid
	pt._check(have == want, "carry on tomorrow and every body is still there (%s)" % str(have))
	pt._check(arrows == 3, "with your arrows in it (%d)" % arrows)
	pt._check(Profile.xp == xp and Profile.money == money, "without being paid twice")
	pt._check(await _skin(last), "and it can be skinned")
	pt._check((game.snapshot()["bodies"] as Array).size() == 17, "a skinned one isn't saved again (%d)" % (game.snapshot()["bodies"] as Array).size())


# ------------------------------------------------------------ the train takes you away and back
func _ride() -> void:
	var cid := _kill("deer", _ground(me.global_position, 20.0, 60.0))
	var alive: Creature = game.spawn_creature("bobcat", _ground(me.global_position, 60.0, 90.0))
	await pt._wait(3.0)
	var bob := alive.cid
	if game.has_method("_clear_living"):
		game._clear_living()
	else:
		for k in game.creatures.keys():
			game.remove_creature(k)
	await pt._wait(0.5)
	pt._check(game.creatures.has(cid) and not game.creatures.has(bob), "a train ride doesn't take your kills away")


# ------------------------------------------------------------ on the bridges
## Every metre or so of every bridge, in the middle and by its sides: a body there can be got at, doesn't move, and is there
## ten minutes later. And a whole night's worth in one heap.
func _bridge() -> void:
	game.hour = 9.0
	var decks := {}       # name -> points on it
	if w.cinder:
		var a: Vector3 = w.locations["footbridge_a"]
		var b: Vector3 = w.locations["footbridge_b"]
		decks["the rope bridge"] = _deck(a, b, 0.55)
		var k: float = w.cinder.trestle_s0 - 2.0
		var pts: Array = []
		while k < w.cinder.trestle_s1 + 2.0:
			if k < w.cinder.trestle_gap.x - 0.8 or k > w.cinder.trestle_gap.y + 0.8 or game.flags.has("trestle_fixed"):
				for side: float in [0.0, 1.1]:
					pts.append_array(_on_top(w.track_at(k) + w.track_side(k) * side))
			k += 1.5
		decks["the railroad trestle"] = pts
	else:
		var mid: Vector3 = w.locations["bridge"]
		mid.y = w._bridge_deck_top   # (the place itself is down at the creek: with high banks the deck is well above it)
		var across: Vector3 = (w.terrain.from_uv(w.terrain.to_uv(mid.x, mid.z).x + 1.0, w.terrain.to_uv(mid.x, mid.z).y) - mid) * Vector3(1, 0, 1)
		decks["the footbridge"] = _deck(mid - across.normalized() * 14.0, mid + across.normalized() * 14.0, 0.5)
	for name: String in decks:
		var pts: Array = (decks[name] as Array).filter(func(q: Vector3) -> bool: return q.y - w.ground_y(q) > 1.5)
		var bad: Array = pts.filter(func(q: Vector3) -> bool: return not w.can_walk_to(q))
		pt._check(pts.size() > 5 and bad.is_empty(), "%s can be walked to all along (%d places high up, not %s)" % [name, pts.size(), str(bad.map(func(q: Vector3) -> Vector3: return q.round()))])
		var lay := {}
		for i in range(0, pts.size(), maxi(1, pts.size() / 14)):
			lay[_kill(["deer", "wendigo", "bigfoot", "chupacabra"][i % 4], (pts[i] as Vector3) + Vector3.UP * 0.3)] = pts[i]
		await pt._wait(6.0)
		_older(600.0)
		await pt._wait(4.0)
		var moved: Array = lay.keys().filter(func(cid: int) -> bool: return not game.creatures.has(cid) or (game.creatures[cid] as Creature).global_position.distance_to(lay[cid]) > 1.2)
		pt._check(moved.is_empty(), "%d bodies on %s lie there ten minutes later (%d gone or moved)" % [lay.size(), name, moved.size()])
		pt._check(await _skin(lay.keys()[lay.size() / 2]), "and you can skin one in the middle of it")
		# a night's traps: 120 in one heap
		await pt._clear_creatures()
		for i in range(120):
			_kill(BIG[i % BIG.size()], (pts[pts.size() / 2 + (i % 5) - 2] as Vector3) + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4)))
			if i % 10 == 9:
				await pt._wait(0.1)
		await pt._wait(3.0)
		_older(900.0)
		game._spawn_tick()
		await pt._wait(3.0)
		var still := _waiting()
		pt._check(still == 120, "a night's worth in one heap on %s is all there (%d of 120)" % [name, still])
		var arrows: int = game.creatures.values().filter(func(c: Creature) -> bool: return c._loot_mark != null and c._loot_mark.visible).size()
		pt._check(arrows >= 1 and arrows < 30, "with a few arrows over it, not 120 (%d)" % arrows)
		# hold E, and go through the heap
		await pt._walk_to(pts[pts.size() / 2])
		Input.action_press("interact")
		await pt._wait(14.0)
		Input.action_release("interact")
		pt._check(_waiting() < 120 - 8, "hold E and you go from one to the next (%d in 14 s)" % (120 - _waiting()))
		await pt._clear_creatures()


func _on_top(q: Vector3) -> Array:
	var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 2.0, q + Vector3.DOWN * 3.0, GameData.L_WORLD))
	return [] if hit.is_empty() else [hit["position"]]


func _deck(a: Vector3, b: Vector3, half: float) -> Array:
	var out: Array = []
	var side := (b - a).cross(Vector3.UP).normalized()
	var n := int(a.distance_to(b))
	for i in range(n + 1):
		for s: float in [-half, 0.0, half]:
			var q := a.lerp(b, float(i) / n) + side * s
			q.y = maxf(a.y, b.y) + 1.0
			out.append_array(_on_top(q))
	return out


# ------------------------------------------------------------ what a pile of them costs (needs a window)
## --pt-bodies=cost: milliseconds a frame with --cost-n=120 bodies in one heap on the bridge, and with the same ones out of
## sight, turn about. And how long it takes to save and to bring them back.
func _cost() -> void:
	game.hour = float(Settings.arg("cost-hour", "9"))
	var n := int(Settings.arg("cost-n", "120"))
	var a: Vector3 = w.locations["footbridge_a"]
	var b: Vector3 = w.locations["footbridge_b"]
	var mid := a.lerp(b, 0.5)
	await pt._walk_to(a.lerp(b, 0.22))
	pt._look_at(mid + Vector3.UP * 0.3)
	for i in range(n):
		var q := mid + (b - a).normalized() * randf_range(-4.0, 4.0)
		_kill(BIG[i % BIG.size()], q + Vector3.UP * 0.6)
		if i % 10 == 9:
			await pt._wait(0.05)
	await pt._wait(11.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var got := {true: [], false: []}
	for turn in range(8):
		var on := turn % 2 == 0
		for cid in game.creatures:
			var c: Creature = game.creatures[cid]
			if c.state == Creature.DEAD:
				c.visible = on
				c.set_physics_process(on)
		await pt._wait(0.5)
		var t0 := Time.get_ticks_usec()
		for f in range(100):
			await me.get_tree().process_frame
		got[on].append((Time.get_ticks_usec() - t0) / 100000.0)
	for on: bool in got:
		(got[on] as Array).sort()
		pt._say("COST %s: %.1f ms a frame (%s)" % ["with %d in a heap" % n if on else "without", (got[on][1] + got[on][2]) * 0.5, str(got[on].map(func(x: float) -> float: return snappedf(x, 0.1)))])
	for cid in game.creatures:
		(game.creatures[cid] as Creature).visible = true
	if Settings.has_arg("cost-pic"):
		await pt._wait(0.5)
		await RenderingServer.frame_post_draw
		me.get_viewport().get_texture().get_image().save_png(Settings.arg("cost-pic"))
	var t1 := Time.get_ticks_usec()
	game.save_campaign()
	var t2 := Time.get_ticks_usec()
	var list: Array = game._body_list()
	await pt._clear_creatures()
	var t3 := Time.get_ticks_usec()
	game._bodies_back(JSON.parse_string(JSON.stringify(list)))
	pt._say("COST saving %.1f ms (%d KB), bringing %d back %.0f ms" % [(t2 - t1) / 1000.0, FileAccess.get_file_as_string(Net.campaign_path).length() / 1024, list.size(), (Time.get_ticks_usec() - t3) / 1000.0])
