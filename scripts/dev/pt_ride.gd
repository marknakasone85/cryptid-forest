extends RefCounted
## --pt-ride (with --playthrough), for the chapter you start in:
## --chapter=9: Hollow Creek's last ride.  --part2 --chapter=13: down the Deep Line.  --part2 --chapter=22: over the gorge.
## The whistle waits for coal and water; the ride is long, stops twice, and more comes after the train, but never too
## much at once; nothing is left on the track. --pt-ride=mine (with --chapter=11 --part2, or --chapter=19): the
## Blackdamp gang underground.

var pt
var game
var me
var w


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	w = game.world
	pt.godmode = true
	await pt._clear_creatures()
	if Settings.arg("pt-ride", "") == "mine":
		await _mine()
		return
	if Settings.arg("pt-ride", "") == "pics":   # --pt-ride=pics --pics=FOLDER, in a window
		await _pics()
		return
	await _whistle()
	await _ride()


func _whistle() -> void:
	var o := {}
	for g in game._chapter()["objectives"]:
		if str(g.get("then", "")) == "ride":
			o = g
	var id := str(o["id"])
	var first = o.get("after", [])
	first = first if first is Array else [first]
	for f in first:
		game.progress.erase(f)
	await pt._walk_to(w.locations["engine_cab"])
	await pt._wait(0.5)
	pt._say("  the prompt: '%s'" % me.interact_text)
	_ck(not first.is_empty() and not me.interact_text.contains("Blow"), "no whistle before %s is done" % [first])
	game._use_req(id, [])   # (and not by a friend's computer asking anyway)
	_ck(not game.ride_on and game.progress.get(id, false) != true, "the host says no too")
	if Settings.part2:
		_ck(me.interact_text.contains("coal"), "it says what Number 9 needs: '%s'" % me.interact_text)
		game.progress[first[0]] = true
		await pt._wait(0.4)
		_ck(first.size() == 1 or not me.interact_text.contains("Blow"), "coal alone isn't enough when she needs water too")
	for f in first:
		game.progress[f] = true
	await pt._wait(0.5)
	_ck(me.interact_text.contains("Blow"), "then the whistle blows ('%s')" % me.interact_text)
	for g in game._chapter()["objectives"]:   # (or the chapter wouldn't end with the ride)
		if str(g["type"]) != "ride":
			game.progress[str(g["id"])] = true


func _ride() -> void:
	game._start_ride()
	await pt._wait(0.3)
	var n: int = game.ride_stops.size()
	# the clock: never backwards, never a jump, and it stands still at each stop
	var d0 := 0.0
	var jump := 0.0
	var back := 0.0
	var total := 0.0
	var still := 0.0
	for i in range(6000):
		var d: float = game._ride_dist(i * 0.05)
		jump = maxf(jump, d - d0)
		back = maxf(back, d0 - d)
		if d >= game.ride_len:
			break
		if i > 0 and d - d0 < 0.0001:
			still += 0.05
		d0 = d
		total = i * 0.05
	_ck(jump < 0.25 and back < 0.001, "the train moves smoothly (%.2f m a step at most)" % jump)
	_ck(n >= (1 if w.map == "cinder" else 2) and total > (game.ride_len / 4.4 + 3.7) * 1.7, "%d stops %s, %.0f s in all (%.0f s standing; it was %.0f s)" % [
		n, game.ride_stops.map(func(s): return "%s at %d m" % [s["why"], int(s["at"])]), total, still, game.ride_len / 4.4 + 3.7])
	for st in game.ride_stops:
		var s: float = game.ride_s0 + float(st["at"])
		if w.map == "cinder":
			_ck(s < w.cinder.trestle_s0 or s - game.saga._train_len() > w.cinder.trestle_s1, "it doesn't stand on the trestle")
	var most := 0
	var kinds := {}
	var near := {}
	var blocks := 0
	var through := 0
	var stood := {}
	var seen := {}
	var shots := 0
	var inside := {}
	var beside := {}
	var t0: float = game.ride_t
	while game.ride_on and game.ride_t < total + 20.0:
		await pt._wait(0.5)
		if not game.ride_on:
			break
		var live := 0
		for cid in game.creatures:   # on the deck, or in the train?
			var c: Creature = game.creatures[cid]
			if c.state == Creature.DEAD or c.type in ["mothman", "snallygaster"]:
				continue
			var l: Vector3 = w.flat_to_local(c.global_position)
			if absf(l.x) < 1.35 and absf(l.z) < 5.6 and l.y > -2.0 and l.y < 3.5:
				inside[cid] = int(inside.get(cid, 0)) + 1
			elif absf(l.x) < 3.5 and absf(l.z) < 7.0:
				beside[cid] = int(beside.get(cid, 0)) + 1
		for cid in game.creatures:
			var c: Creature = game.creatures[cid]
			if c.state == Creature.DEAD or c.group == "prey":
				continue
			live += 1
			if not seen.has(cid):
				seen[cid] = true
				kinds[c.cfg["name"]] = int(kinds.get(c.cfg["name"], 0)) + 1
			if c.global_position.distance_to(me.global_position) < 6.0:
				near[c.cfg["name"]] = true
		most = maxi(most, live)
		if game.ride_stop >= 0:
			stood[game.ride_stop] = true
		if game._ride_block != null:
			blocks += 1
			var nose: float = w.train_s
			if (game._ride_block as Node3D).global_position.distance_to(w.track_at(nose)) < 1.2:
				through += 1
		# thin them out like someone on the flatcar would
		shots += 1
		if shots % 5 == 0:
			var best: Creature = null
			for cid in game.creatures:
				var c: Creature = game.creatures[cid]
				if c.state != Creature.DEAD and cid != game._boss_cid and (best == null or c.global_position.distance_to(me.global_position) < best.global_position.distance_to(me.global_position)):
					best = c
			if best:
				game.request_hit(best.cid, 60.0, false)
	_ck(stood.size() == n, "it stood at all %d stops" % n)
	_ck(seen.size() >= 14 and kinds.has("Blackdamp dwarf"), "%d came after the train: %s" % [seen.size(), kinds])
	_ck(near.size() >= 2, "they get to the flatcar: %s" % [near.keys()])
	_ck(inside.values().filter(func(k): return k > 1).is_empty(), "none of them gets onto the train (%s)" % [inside])
	_ck(beside.values().filter(func(k): return k >= 6).size() >= 2, "they stay at its side till they're shot (%d of them for 3 s or more)" % beside.values().filter(func(k): return k >= 6).size())
	_ck(most <= game.ride_cap() + 8, "never too many at once (%d)" % most)
	if game.ride_stops.any(func(s): return s["why"] != "steam"):
		_ck(blocks > 0 and through == 0, "the tree or rocks lie in front of the engine, and it never drives through them")
	await pt._wait(3.0)
	_ck(not game.ride_on and game._ride_block == null and not me.riding, "the ride ends and the track is clear")


func _mine() -> void:
	var deep = w.deep
	_ck(deep != null, "there's a mine here")
	if deep == null:
		return
	deep._light_next = INF   # (the dancing lights' trick keeps the gang away: not now)
	var at: Vector3 = deep.random_point(deep.global_position, 0.0, 500.0, true)
	await pt._walk_to(at)
	game.flags.erase("blackdamp")
	var most := 0
	var groups := 0
	var gone := 0
	var hall := 0
	var closest := []
	var reached := 0
	for round in range(3):
		deep._gang_cd = 0.0
		deep._beast_cd = INF
		for i in range(60):
			deep._host_t = 0.0
			deep.host_tick(3.0)
			var n := 0
			for cid in game.creatures:
				var c: Creature = game.creatures[cid]
				if c.type == "dwarf" and c.state != Creature.DEAD:
					n += 1
					hall += int(deep._piece_kind(c.global_position) == "hall")
					if not c.blackdamp or not deep.contains(c.global_position):
						gone += 1
			most = maxi(most, n)
			if n > 0:
				break
		if most > 0:
			groups += 1
		# they come for you
		var d0 := INF
		var d1 := 0.0
		for i in range(60):
			await pt._wait(0.5)
			for cid in game.creatures:
				var cd: float = (game.creatures[cid] as Creature).global_position.distance_to(me.global_position)
				d0 = minf(d0, cd)
				d1 = maxf(d1, cd) if i == 0 else d1
			if d0 < 3.0:
				break
		closest.append("%.0f m, from %.0f" % [d0, d1])
		if d0 < 3.0:
			reached += 1
		else:
			for cid in game.creatures:
				var c: Creature = game.creatures[cid]
				pt._say("  %s state %d at %s (%s), goal %s, vel %.1f, me at %s (%s), safe %s" % [c.type, c.state, c.global_position, deep._piece_kind(c.global_position), c.goal, c.velocity.length(), me.global_position, deep._piece_kind(me.global_position), deep.in_safe(me.global_position)])
		await pt._clear_creatures()
		deep._host_t = 0.0
		deep.host_tick(3.0)
		_ck(deep._gang_cd > game.now + 150.0, "then it's quiet for minutes")
	_ck(reached >= 2, "they find you in the dark (%s)" % [closest])
	_ck(groups == 3 and most <= 3, "one small group at a time (%d at most)" % most)
	_ck(gone == 0 and hall == 0, "all with green lamps, all on the mine's floor, none in the friendly hall")
	_ck(game.flags.has("blackdamp"), "and the first time the game says who they are")


func _ck(ok: bool, what: String) -> void:
	pt._check(ok, what)


func _shot(cam: Camera3D, from: Vector3, to: Vector3, n: String) -> void:
	cam.look_at_from_position(from, to, Vector3.UP)
	cam.make_current()
	for i in 4:
		await pt.get_tree().process_frame
	RenderingServer.force_draw()
	me.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [Settings.arg("pics"), n])


func _pics() -> void:
	var cam := Camera3D.new()
	w.add_child(cam)
	game.hour = 19.0
	game.hud.visible = false
	game.flags["truce"] = true
	await pt._walk_to(pt._woods_spot())
	var torch := OmniLight3D.new()
	torch.omni_range = 30.0
	torch.light_energy = 2.0
	cam.add_child(torch)
	var at: Vector3 = pt._clear_spot(7.0)
	for k in 3:
		var p := at + Vector3(k * 0.9 - 0.9, 0, (k % 2) * 0.5)
		p.y = w.terrain.sample(p.x, p.z)
		var c: Creature = game.spawn_creature("dwarf", p)
		c.frozen = true
		c.yaw = 0.3 - k * 0.2
		c.rotation.y = c.yaw
	await pt._wait(0.6)
	var g: Vector3 = at
	g.y = w.terrain.sample(at.x, at.z)
	await _shot(cam, g + Vector3(0.2, 1.1, 2.9), g + Vector3(0, 0.65, 0), "gang")
	await _shot(cam, g + Vector3(0.2, 1.1, -2.9), g + Vector3(0, 0.65, 0), "gang_back")
	await pt._clear_creatures()
	game._start_ride()
	while game.ride_stop < 0:
		await pt._wait(0.3)
	await pt._wait(7.0)
	var s: float = w.train_s
	var nose: Vector3 = w.track_at(s + 2.6)
	await _shot(cam, nose + w.track_dir(s) * 9.0 + w.track_side(s) * 6.0 + Vector3(0, 3.6, 0), nose + Vector3(0, 1.4, 0), "stop_front")
	var f: Vector3 = w.flat_to_world(Vector3(0, 1.0, 0))
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.type == "dwarf" and c.global_position.distance_to(f) < 12.0:
			await _shot(cam, c.global_position + (c.global_position - f).normalized() * 4.0 + Vector3(0, 2.2, 0), c.global_position + Vector3(0, 0.9, 0), "stop_side")
			break
	await _shot(cam, f + w.track_dir(s) * 2.0 - w.track_side(s) * 8.0 + Vector3(0, 3.0, 0), f, "stop_side2")
