extends RefCounted
## --pt-gap (with --playthrough --part2 --chapter=15): Cinder Gap's newer places (cinder_more.gd, hunt.gd).
## --pt-gap=places | trail | hunt | moth | people: only that part (to run them side by side).
## Godot's --fixed-fps 60 makes it quick.

const G := preload("res://scripts/game/gap_props.gd")

var pt
var game
var me
var w
var m                      # cinder_more.gd
var t: Terrain


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	w = game.world
	t = w.terrain
	if not t.cinder():
		pt._check(false, "--pt-gap needs Cinder Gap (--part2 --chapter=15)")
		return
	m = w.cinder.more
	game._t_spawn = 99999.0
	game.saga.hunt._t = 99999.0      # (nothing comes on its own, till it's what's being tried)
	game.flags["arrived"] = true
	await pt._clear_creatures()
	pt.godmode = true
	var part := Settings.arg("pt-gap", "")
	if part == "pics":
		await _pics()
		return
	for q: Array in [["places", _places], ["trail", _trail], ["hunt", _hunting], ["moth", _moth], ["people", _people]]:
		if part in ["", "1", "true", q[0]]:
			pt._say("--- " + q[0])
			await pt._clear_creatures()
			await (q[1] as Callable).call()


func _press_up(secs: float, done: Callable) -> bool:
	Input.action_press("move_forward")
	var s := 0.0
	while s < secs and not done.call():
		await pt._wait(0.05)
		s += 0.05
	Input.action_release("move_forward")
	await pt._wait(0.3)
	return done.call()


## In the cab: stand there, look at it, and see what E offers.
func _look_in_cab(at: Vector3, to: Vector3) -> String:
	await pt._walk_to(at)
	pt._look_at(to)
	await pt._wait(0.3)
	return me.interact_text


# ------------------------------------------------------------ the fire tower's light, searchlight, siren and bed
func _switches() -> void:
	var cab: Vector3 = m.tower["cab"]
	game.hour = 23.0
	game._advance_time(0.0)
	for q: Array in [["lamp", "switch", "tower light"], ["search", "lever", "searchlight"], ["siren", "button", "siren"]]:
		var at: Vector3 = m.tower[q[1]]
		var stand := at.lerp(Vector3(cab.x, at.y, cab.z), 0.4)
		stand.y = cab.y
		var flag: String = "tower_" + q[0]
		game.flags.erase(flag)
		game._story.rpc(game.chapter, game.progress, game.flags)
		var says: String = await _look_in_cab(stand, at)
		pt._check(says == "E  Switch the %s on" % q[2], "look at it and E switches the %s on ('%s')" % [q[2], says])
		await pt._press("interact", 0.5)      # (a long press is still one press)
		await pt._wait(0.3)
		pt._check(game.flags.has(flag) and _is_on(q[0]), "the %s is on" % q[2])
		if q[0] == "search":
			await _beam_follows()
		elif q[0] == "siren":
			await _siren_calls(stand, at)
		says = await _look_in_cab(stand, at)
		pt._check(says == "E  Switch the %s off" % q[2], "and off again ('%s')" % says)
		await pt._press("interact")
		await pt._wait(0.3 if q[0] != "siren" else 4.0)
		pt._check(not game.flags.has(flag) and not _is_on(q[0]), "the %s is off" % q[2])
	# a siren left on winds down by itself
	game.saga._use_req("tower_siren")
	await pt._wait(94.0)
	pt._check(not game.flags.has("tower_siren"), "a siren left on winds down by itself")
	# the bed
	var bed: Vector3 = m.tower["bed"]
	game.hour = 22.5
	var b: String = await _look_in_cab(bed.lerp(Vector3(cab.x, bed.y, cab.z), 0.55) - Vector3.UP * 0.45, bed)
	pt._check("sleep until morning" in b, "the bed up there can be slept in ('%s')" % b)
	var d0: int = game.day
	await pt._press("interact")
	await pt._wait(1.0)
	pt._check(game.hud.dlg_role.text == "Up in the fire tower", "E opens it (%s)" % game.hud.dlg_role.text)
	game.hud.close_all()
	game.request_rest("morning")
	await pt._wait(5.0)
	pt._check(game.day == d0 + 1 and game.hour > 5.9 and game.hour < 7.0, "and you wake up there in the morning (day %d, %.1f)" % [game.day, game.hour])
	await pt._walk_to(m.tower["deck"])
	game.hour = 22.5
	game.request_rest("morning")
	await pt._wait(3.0)
	pt._check(game.hour > 22.0, "but not out on the deck")


func _is_on(k: String) -> bool:
	match k:
		"lamp": return m.tower["globe"].visible and m.tower["lamp"].visible
		"search": return m.tower["shine"].visible
	return is_instance_valid(m._siren) and m._siren.playing


## The searchlight points at what you look at, and Mothman can't stand it.
func _beam_follows() -> void:
	var beam: Node3D = m.tower["beam"]
	var cab: Vector3 = m.tower["cab"]
	var worst := 0.0
	for k in range(8):
		var a := TAU * k / 8.0
		var to := cab + Vector3(cos(a) * 45.0, 0, sin(a) * 45.0)
		to.y = t.sample(to.x, to.z) + 0.4
		pt._look_at(to)
		await pt._wait(1.2)
		worst = maxf(worst, rad_to_deg((-beam.global_basis.z).angle_to(to - beam.global_position)))
	pt._check(worst < 7.0, "the searchlight shines where you look, all the way round (%.1f degrees off at worst)" % worst)
	var moth: Creature = game.saga.hunt.moth_hunt(me)
	var fled := false
	for i in range(160):
		if not is_instance_valid(moth):
			break
		pt._look_at(moth.global_position + Vector3.UP * 1.2)
		await pt._wait(0.1)
		if moth.state == Creature.FLEE:
			fled = true
			break
	pt._check(fled, "Mothman flies off when it's on him")
	await pt._clear_creatures()
	var deer: Creature = game.spawn_creature("deer", w.random_point(cab, 30.0, 45.0))
	deer.frozen = true
	pt._look_at(deer.global_position + Vector3.UP)
	await pt._wait(2.0)
	pt._check(deer.state != Creature.FLEE and deer.state != Creature.DEAD, "a deer in the beam doesn't run from it")
	await pt._clear_creatures()


## Monsters come to see what it is, deer run.
func _siren_calls(stand: Vector3, at: Vector3) -> void:
	await pt._clear_creatures()
	var big: Creature = game.spawn_creature("bigfoot", game.saga.hunt._spot(me, 55.0, 80.0))
	var deer: Creature = game.spawn_creature("deer", w.random_point(m.tower["cab"], 50.0, 70.0))
	var d0 := big.global_position.distance_to(m.tower["cab"])
	var ran := false
	var near := d0
	for i in range(200):
		await pt._wait(0.1)
		if is_instance_valid(deer):
			ran = ran or deer.state == Creature.FLEE
		if is_instance_valid(big):
			near = minf(near, big.global_position.distance_to(m.tower["cab"]))
	pt._check(ran, "deer run from the siren")
	pt._check(near < d0 - 15.0, "and a monster comes to see what it is (from %.0f m to %.0f m)" % [d0, near])
	await pt._clear_creatures()


# ------------------------------------------------------------ houses, tower, stands, board
func _places() -> void:
	var beds := 0
	for h: Dictionary in m.homes:
		for b: Building in w.buildings:
			if Vector2(b.global_position.x - h["at"].x, b.global_position.z - h["at"].z).length() < 0.5 and b.has_bed and b.has_workbench:
				beds += 1
	pt._check(m.homes.size() >= 14 and beds == m.homes.size(), "%d new houses and cabins, each with a bed and a workbench (%d)" % [m.homes.size(), beds])
	var near := 999.0
	for i in range(w.buildings.size()):
		for j in range(i):
			var a: Building = w.buildings[i]
			var b: Building = w.buildings[j]
			near = minf(near, Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length() - maxf(a.w, a.d) * 0.5 - maxf(b.w, b.d) * 0.5)
	pt._check(near > 2.0, "no two buildings in each other's way (at least %.1f m apart)" % near)
	# the fire tower and the deer stands, climbed like a kid would
	var lads: Array = w.ladders.filter(func(l: Dictionary) -> bool: return not World.is_deep(l["bottom"]) and not l["deck"].is_equal_approx(w.locations.get("tower_deck", Vector3.INF)))
	pt._check(lads.size() >= 3, "a fire tower and deer stands to climb (%d ladders)" % lads.size())
	for lad: Dictionary in lads:
		var big: bool = (lad["deck"] as Vector3).is_equal_approx(m.tower["deck"])
		var name := "the fire tower" if big else "a deer stand"
		var out: Vector3 = lad["out"]
		await pt._walk_to((lad["bottom"] as Vector3) + out * 1.0)
		pt._look_at(lad["top"])
		await pt._wait(0.3)
		var can: bool = "Climb the ladder" in me.interact_text
		await pt._press("interact")
		await _press_up(14.0, func() -> bool: return not me.climbing)
		await pt._wait(0.4)
		var deck: Vector3 = lad["deck"]
		pt._check(can and me.is_on_floor() and absf(me.global_position.y - deck.y) < 0.3, "up the ladder of %s (%.1f m up)" % [name, me.global_position.y - lad["bottom"].y])
		for a in range(8):      # lean on the rail all round
			await pt._walk_to(deck)
			me.yaw = TAU * a / 8.0
			await _press_up(1.6, func() -> bool: return false)
			if me.global_position.y < deck.y - 0.5:
				pt._check(false, "the rail of %s holds you (fell off walking at %d degrees)" % [name, a * 45])
				break
		# nothing between you and the ground out there
		await pt._walk_to(deck)
		var side := out.cross(Vector3.UP).normalized()
		if big:
			await pt._walk_to(m.tower["cab"] + side * 2.4)
		var eye: Vector3 = me.eye_pos()
		var q := PhysicsRayQueryParameters3D.create(eye, eye + (side * 20.0 - Vector3.UP * 14.0), GameData.L_WORLD | GameData.L_DOOR)
		var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(q)
		pt._check(hit.is_empty() or eye.distance_to(hit["position"]) > 5.0, "you can shoot down off %s (%s)" % [name, "clear" if hit.is_empty() else "%.1f m" % eye.distance_to(hit["position"])])
		await pt._walk_to(deck)
		await pt._wait(0.3)
		await pt._press("interact")
		Input.action_press("move_back")
		var s := 0.0
		while me.climbing and s < 14.0:
			await pt._wait(0.1)
			s += 0.1
		Input.action_release("move_back")
		await pt._wait(0.4)
		pt._check(not me.climbing and absf(me.global_position.y - lad["bottom"].y) < 1.2, "and down again")
	# the cab: walk in from the ladder, light the lamp, search the crate, shelter
	await pt._walk_to(m.tower["deck"])
	pt._look_at((m.tower["cab"] as Vector3) + Vector3.UP * 1.6)
	var got_in := await _press_up(3.0, func() -> bool: return m.in_cab(me.global_position))
	pt._check(got_in and w.under_cover(me.global_position), "straight ahead off the ladder you're in the cab, out of the Mothman's reach")
	await _switches()
	await pt._walk_to((m.tower["cab"] as Vector3).lerp(m.tower["crate"], 0.55))
	pt._look_at(m.tower["crate"])
	await pt._wait(0.3)
	# (one tap of E carries on: it may have searched the crate right after the lamp)
	var box: Dictionary = w.spots.filter(func(s: Dictionary) -> bool: return s.get("high", false))[0]
	pt._check("supply crate" in me.interact_text or not box["available"], "there's a crate to search up there (%s)" % ("'%s'" % me.interact_text if box["available"] else "searched"))
	# the board in the cabin
	game.saga.hunt.killed(game.spawn_creature("sheepsquatch", w.random_point(m.cabin.global_position, 30.0, 40.0)))
	game.saga.hunt.killed(game.spawn_creature("sheepsquatch", w.random_point(m.cabin.global_position, 30.0, 40.0)))
	game.saga.hunt.killed(game.spawn_creature("squirrel", w.random_point(m.cabin.global_position, 30.0, 40.0)))
	await pt._wait(0.2)
	pt._check("Sheepsquatch   2" in m.board.text and not "quirrel" in m.board.text, "the board counts what you bring down ('%s')" % m.board.text.replace("\n", ", "))
	var kept: Variant = JSON.parse_string(JSON.stringify(game.flags))
	game.flags["bag_sheepsquatch"] = kept["bag_sheepsquatch"]
	m.story_world(game)
	pt._check("Sheepsquatch   2" in m.board.text, "and still does out of a saved game ('%s')" % m.board.text)


# ------------------------------------------------------------ the creek trail
func _trail() -> void:
	var top: Vector3 = w.locations["creek_trail_top"]
	var foot: Vector3 = w.locations["creek_trail_foot"]
	pt._check(top.y - foot.y > 18.0, "a second way down into the gorge (%.0f m down)" % (top.y - foot.y))
	pt.godmode = false
	me.hp = me.max_hp
	for down in [true, false]:
		var pts: Array = Array(m.trail) + [foot, w.locations["fishing_camp"]]
		if not down:
			pts.reverse()
		await pt._walk_to(pts[0])
		var ok := true
		var climb := false
		var s := 0.0
		for i in range(1, pts.size()):
			var to: Vector3 = pts[i]
			var k := 0.0
			Input.action_press("move_forward")
			while Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length() > (2.6 if to == w.locations["fishing_camp"] else 0.9) and k < 6.0:
				pt._look_at(Vector3(to.x, me.eye_pos().y, to.z))
				await pt._wait(0.05)
				k += 0.05
				climb = climb or "Climb up the rocks" in me.interact_text
			s += k
			if k >= 6.0:
				ok = false
				pt._say("  stuck at %s on the way to point %d (%s)" % [str(me.global_position), i, str(to)])
				break
		Input.action_release("move_forward")
		await pt._wait(0.3)
		pt._check(ok and me.hp > me.max_hp - 1.0 and not climb, "walk the creek trail %s with the keys, unhurt (%.0f s, %.0f of %.0f health%s)" % ["down" if down else "back up", s, me.hp, me.max_hp, ", E kept offering to climb the rocks" if climb else ""])
	# leaning on the rope all the way doesn't tip you into the gorge
	var fell := 0
	for i in range(2, m.trail.size() - 2, 2):
		await pt._walk_to(m.trail[i])
		var uv := t.to_uv(m.trail[i].x, m.trail[i].z)
		var creek := t.from_uv(uv.x - 8.0, uv.y)
		await pt._walk_until(creek, func() -> bool: return me.global_position.y < m.trail[i].y - 2.5, 1.2)
		if me.global_position.y < m.trail[i].y - 2.5:
			fell += 1
	pt._check(fell == 0, "the rope holds you back from the edge all the way down (%d falls)" % fell)
	me.hp = me.max_hp
	pt.godmode = true
	# the rest of the gorge: still a way out with E
	var v := 40.0
	var q := t.from_uv(t.river_u(v) + 5.0, v)
	q.y = t.sample(q.x, q.z)
	await pt._walk_to(q)
	await pt._wait(0.3)
	pt._check("Climb up the rocks" in me.interact_text, "anywhere else down there E still climbs out ('%s')" % me.interact_text)
	# you at the foot: what's after you takes the trail, or waits on the rim; nothing goes over the edge
	await pt._walk_to(foot)
	game.hour = 23.0
	var fell_in := []
	var came := {}
	var cs: Array = []
	for kind: String in ["bear", "sheepsquatch", "bobcat", "chupacabra", "dwarf", "bigfoot"]:
		if kind == "bear":
			await pt._walk_to(m.trail[8])      # (half way: a bear gives up on you from further off)
		var c: Creature = game.spawn_creature(kind, top + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)) + (top - m.trail[2]).normalized() * 9.0)
		cs.append(c)
	var s := 0.0
	while s < 40.0:
		if s > 22.0 and me.global_position.distance_to(foot) > 6.0:
			await pt._walk_to(foot)
		for c: Creature in cs:
			if not is_instance_valid(c) or c.state == Creature.DEAD:
				continue
			c.target_id = me.peer_id
			if c.type != "sheepsquatch" and c.state != Creature.CHASE and c.state != Creature.ATTACK:
				c._set_state(Creature.CHASE, 20.0)
			c.last_seen_t = game.now
			c.last_known = me.global_position
			c.st = minf(c.st, 10.0)
			if w.gorge.down_in(c.global_position) and w.gorge._on(c.global_position).is_empty() and not c.type in fell_in:
				fell_in.append(c.type)
			if c.global_position.distance_to(me.global_position) < 5.0:
				came[c.type] = true
		await pt._wait(0.2)
		s += 0.2
	pt._check(fell_in.is_empty(), "nothing after you falls off the trail (%s)" % str(fell_in))
	if came.size() < 3:
		for c: Creature in cs:
			if is_instance_valid(c):
				pt._say("  %s state %d at uv %s, y %.1f, on %s, goal %s" % [c.type, c.state, str(t.to_uv(c.global_position.x, c.global_position.z).round()), c.global_position.y, str(w.gorge._on(c.global_position).slice(1)), str(t.to_uv(c.goal.x, c.goal.z).round())])
	pt._check(came.size() >= 3, "and they can come down it after you (%s)" % str(came.keys()))
	await pt._clear_creatures()


# ------------------------------------------------------------ hunting
func _tally(secs: float, met: Dictionary, seen: Dictionary) -> int:
	var most := 0
	var s := 0.0
	while s < secs:
		var n := 0
		for cid in game.creatures:
			var c: Creature = game.creatures[cid]
			if c.state == Creature.DEAD:
				continue
			if not seen.has(cid):
				seen[cid] = c.type
			if c.group != "prey" and c.type in ["sheepsquatch", "bigfoot", "chupacabra", "hidebehind", "bladenboro", "wendigo"] and not c.leaving:
				n += 1
			if c.group != "prey" and c.global_position.distance_to(me.global_position) < 22.0 and not met.has(cid):
				met[cid] = c.type
			if s > 1.0 and c.global_position.distance_to(me.global_position) < 9.0 and c.group != "prey":
				game.remove_creature(cid)      # (the robot brought it down: there's room for the next)
				break
		most = maxi(most, n)
		await pt._wait(0.5)
		s += 0.5
	return most


func _names(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[d[k]] = int(out.get(d[k], 0)) + 1
	return out


func _hunting() -> void:
	var h = game.saga.hunt
	var spot: Vector3 = w.locations["hunt_cabin"]
	pt._check(m.in_hunt(spot) and m.in_hunt(w.locations["fire_tower"]) and not m.in_hunt(w.town_center) and not m.in_hunt(w.locations["company_town"]) and not m.in_hunt(w.locations["lodge"]),
		"Ramshorn Woods are over the gorge, and nowhere else")
	h._moth_cd = 99999.0
	for night in [false, true]:
		await pt._clear_creatures()
		game.hour = 22.0 if night else 11.0
		game._advance_time(0.0)
		await pt._walk_to(spot)
		h._t = 0.0
		h._next = 2.0
		var met := {}
		var seen := {}
		var most := await _tally(300.0 if night else 200.0, met, seen)
		game.hour = 22.0 if night else 11.0
		var kinds := _names(seen)
		pt._say("  %s by the hunting cabin: came %s; near you %s" % ["night, 300 s" if night else "day, 200 s", str(kinds), str(_names(met))])
		pt._check(int(kinds.get("sheepsquatch", 0)) >= 3 and int(_names(met).get("sheepsquatch", 0)) >= 2, "%s: Sheepsquatch are common in Ramshorn Woods (%d came, %d of them near you)" % ["by night" if night else "by day", kinds.get("sheepsquatch", 0), _names(met).get("sheepsquatch", 0)])
		pt._check(int(kinds.get("deer", 0)) >= 4, "and there are deer to hunt (%d)" % kinds.get("deer", 0))
		var cap: int = h.CAP[game.diff_id][int(night)]
		pt._check(most <= cap, "never more than %d cryptids at once (%d)" % [cap, most])
		if night:
			var others := kinds.keys().filter(func(k: String) -> bool: return k in ["bigfoot", "chupacabra", "hidebehind", "bladenboro", "wendigo"])
			pt._check(others.size() >= 1, "after dark the others come too (%s)" % str(others))
		else:
			pt._check(not kinds.has("bigfoot") and not kinds.has("wendigo"), "the night ones stay away by day")
	# up on the walkway nothing on the ground can hurt you
	await pt._clear_creatures()
	h._t = 99999.0
	game.hour = 23.0
	await pt._walk_to(m.tower["deck"])
	pt.godmode = false
	me.hp = me.max_hp
	for kind: String in ["sheepsquatch", "bigfoot", "wendigo", "bear", "bladenboro"]:
		var c: Creature = game.spawn_creature(kind, w.random_point(m.tower["node"].global_position, 12.0, 18.0))
		c.target_id = me.peer_id
		c.awareness[me.peer_id] = 1.5
	await pt._wait(25.0)
	pt._check(me.hp > me.max_hp - 1.0 and not me.downed, "up on the fire tower nothing on the ground gets at you (25 s, five of them below: %.0f of %.0f health)" % [me.hp, me.max_hp])
	pt.godmode = true
	await pt._clear_creatures()
	# the station: none of it
	await pt._walk_to(w.town_spawn)
	h._t = 0.0
	h._next = 0.0
	await pt._wait(20.0)
	var came: Array = game.creatures.values().filter(func(c: Creature) -> bool: return m.in_hunt(c.global_position, 20.0) and not game.cf2._natural.has(c.cid))
	pt._check(came.is_empty(), "nobody in the woods: nothing comes (%s)" % str(came.map(func(c: Creature) -> String: return c.type)))


# ------------------------------------------------------------ Mothman
func _moth() -> void:
	var h = game.saga.hunt
	game.hour = 22.5
	game._advance_time(0.0)
	h._t = 99999.0
	# he hunts someone out on the walkway...
	await pt._walk_to(m.tower["deck"])
	pt.godmode = false
	me.hp = me.max_hp
	me.flashlight_on = false
	var c: Creature = h.moth_hunt(me)
	var s := 0.0
	while s < 50.0 and me.hp >= me.max_hp - 1.0 and is_instance_valid(c):
		await pt._wait(0.2)
		s += 0.2
	pt._check(me.hp < me.max_hp - 1.0, "Mothman finds you on the walkway and strikes (%.0f s, %.0f of %.0f health left)" % [s, me.hp, me.max_hp])
	# ...but not in the cab
	await pt._walk_to(m.tower["cab"] + (m.tower["deck"] - m.tower["cab"]) * 0.3)
	me.revive() if me.downed else null
	me.hp = me.max_hp
	await pt._wait(2.0)
	var stood: Vector3 = me.global_position
	var was_in: bool = m.in_cab(stood)
	if not was_in:      # (his last blow knocked you out through the doorway again)
		await pt._walk_to(m.tower["cab"] + (m.tower["deck"] - m.tower["cab"]) * 0.3)
	me.hp = me.max_hp
	me.last_hurt = ""
	s = 0.0
	while s < 30.0 and me.hp > me.max_hp - 1.0:
		await pt._wait(0.1)
		s += 0.1
	pt._check(me.hp > me.max_hp - 1.0 and not me.downed, "in the cab he can't (%.0f s: %.0f of %.0f health%s)" % [s, me.hp, me.max_hp,
		"" if me.hp > me.max_hp - 1.0 else "; hurt by %s at %s, in the cab %s (2 s before: %s)" % [me.last_hurt, str(me.global_position - m.tower["cab"]), m.in_cab(me.global_position), was_in]])
	pt.godmode = true
	me.hp = me.max_hp
	# shot down: a wing scale, and a line on the board
	if is_instance_valid(c) and c.state != Creature.DEAD:
		c.take_hit(99999.0, me.peer_id, false, Vector3.DOWN)
	await pt._wait(1.0)
	pt._check(int(game.flags.get("bag_mothman", 0)) == 1 and "Mothman" in m.board.text, "bring him down and he's on the board ('%s')" % m.board.text.replace("\n", ", "))
	await pt._clear_creatures()
	# he comes by himself at night, and is gone by morning
	for where: Array in [["in Ramshorn Woods", w.locations["hunt_cabin"], 300.0], ["by the lodge", w.locations["lodge_door"] + Vector3(6, 0, 6), 700.0]]:
		h._t = 0.0
		h._moth = 0
		h._moth_cd = 5.0
		h._moth_night = -1
		h._next = 99999.0
		game.hour = 22.5
		await pt._walk_to(where[1])
		if w.building_at(me.global_position + Vector3.UP) != null:
			await pt._walk_to(where[1] + Vector3(-10, 0, 8))
		s = 0.0
		while s < float(where[2]) and h._moth == 0:
			await pt._wait(1.0)
			s += 1.0
			game.hour = 22.5
		pt._check(h._moth != 0, "%s at night Mothman turns up by himself (%.0f s)" % [where[0], s])
		game.hour = 6.9
		game._advance_time(0.0)
		await pt._wait(14.0)
		pt._check(not game.creatures.has(h._moth) or h._moth == 0, "and he's gone by morning")
		await pt._clear_creatures()
	# the one that only looks: on the tower's roof
	h._t = 99999.0
	game.hour = 22.5
	var off: Vector3 = m.tower["node"].to_global(Vector3(0, 0, -42.0))
	off.y = w.ground_y(off)
	await pt._walk_to(off)
	me.flashlight_on = false
	var look: Creature = h.moth_look()
	await pt._wait(3.0)
	pt._check(is_instance_valid(look) and look.global_position.distance_to(m.tower["perch"]) < 0.5, "red eyes on the tower's roof, watching")
	await pt._walk_to(w.locations["fire_tower"])
	await pt._wait(3.0)
	pt._check(not is_instance_valid(look) or look.global_position.distance_to(m.tower["perch"]) > 6.0, "come near and he's off")
	await pt._clear_creatures()


# ------------------------------------------------------------ the people
func _people() -> void:
	var mine := ["ida", "amos", "cora", "boone", "junie", "clay"]
	var town: Vector3 = w.locations["company_town"]
	pt._check(mine.all(func(id: String) -> bool: return not w.npcs[id].visible) and not m.alive and not w.in_town(town), "before: a ghost town, nobody there and no lamp lit")
	var before := 0
	for b: Building in m._lit:
		before += int(b.light.visible)
	# the Snallygaster, brought down by the tipple
	await pt._walk_to(w.locations["tipple_foot"])
	var sg = game.spawn_story_creature("snallygaster", w.locations["nest"] + Vector3(0, 6, 0), {"mode": "hunt"})
	await pt._wait(1.0)
	(sg as Creature).take_hit(99999.0, me.peer_id, false, Vector3.DOWN)
	await pt._wait(1.5)
	var after := 0
	for b: Building in m._lit:
		after += int(b.light.visible)
	pt._check(game.flags.has("snally_dead") and m.alive and before == 0 and after == m._lit.size() and after > 20, "the Snallygaster falls, and the lights come on all over Cinder Gap (%d, then %d)" % [before, after])
	pt._check(mine.all(func(id: String) -> bool: return w.npcs[id].visible), "and its people are back: %s" % ", ".join(mine.map(func(id: String) -> String: return str(Story.NPCS[id]["name"]))))
	pt._check(w.npcs["earl"].get_meta("place", "") == "st_earl" or game.chapter < 20 or w.npcs["earl"].get_meta("place", "") != "gap_earl", "the search party stays by the train till the story's over")
	await _meet(mine)
	# the town is safe now
	await pt._clear_creatures()
	game.hour = 23.0
	await pt._walk_to(town)
	pt._check(w.in_town(me.global_position) and w.random_point(town, 2.0, 30.0) == Vector3.INF, "the company town is a safe place now, like the station")
	var c: Creature = game.spawn_creature("dwarf", town + Vector3(18, 0, 0))
	var s := 0.0
	while s < 25.0 and is_instance_valid(c) and w.in_town(c.global_position):
		await pt._wait(0.5)
		s += 0.5
	pt._check(not is_instance_valid(c) or not w.in_town(c.global_position), "a monster in it runs out (%.0f s)" % s)
	await pt._clear_creatures()
	# after the ending the search party is all over the valley
	game.flags["danny_found"] = true
	game._story.rpc(Story.P2 + 12, game.progress, game.flags)
	await pt._wait(0.5)
	pt._check("alive again" in str(game.next_step()["text"]), "after the ending, NEXT sends you to see it ('%s')" % game.next_step()["text"])
	var party := ["sheriff", "silas", "jo", "earl", "wade", "ruth", "dell", "danny", "opal", "mae", "hank"]
	var places := {}
	for id: String in party + mine:
		var n: Npc = w.npcs[id]
		places[id] = n.global_position
		if not n.visible or World.is_deep(n.global_position):
			pt._check(false, "%s is somewhere to be seen" % id)
	var close := ""
	for a: String in places:
		for b: String in places:
			if a < b and (places[a] as Vector3).distance_to(places[b]) < 0.9:
				close += " %s+%s" % [a, b]
	pt._check(close == "", "everyone has room to stand%s" % close)
	await _meet(party)
	pt._check("people of Cinder Gap" in game.ending_text(), "and the ending tells of it")


## Walk up to each of them and talk: the words come up, out loud, and the traders trade.
func _meet(ids: Array) -> void:
	var bad := []
	for id: String in ids:
		var n: Npc = w.npcs[id]
		var front := n.global_position + (-n.global_basis.z).normalized() * 1.3
		await pt._walk_to(front)
		pt._look_at(n.global_position + Vector3.UP * 1.45)
		await pt._wait(0.3)
		var prompt: String = me.interact_text
		await pt._press("interact")
		await pt._wait(0.4)
		if game.hud._open != "dialogue" or not str(Story.NPCS[id]["name"]) in prompt or Voices.left() < 0.3:
			bad.append("%s (prompt '%s', open '%s', voice %.1f s)" % [id, prompt, game.hud._open, Voices.left()])
		elif Story.NPCS[id].has("shop"):
			game.hud._advance()
			await pt._wait(0.1)
			pt._click(game.hud.dlg_panel, "trade" if Story.NPCS[id]["shop"] == "trading_post" else "business")
			await pt._wait(0.3)
			if game.hud._open != "shop" or game.hud.shop_id != str(Story.NPCS[id]["shop"]):
				bad.append("%s doesn't trade" % id)
		game.hud.close_all()
		OS.delay_msec(170)      # (for a moment after a panel closes E does nothing: in real time, however fast this runs)
		await pt._wait(0.1)
	pt._check(bad.is_empty(), "walk up and talk to them: %s" % (", ".join(ids) if bad.is_empty() else str(bad)))


# ------------------------------------------------------------ pictures
## --pt-gap=pics --pics=/some/folder (with a window; --only=moth,sheep for some of them).
func _pics() -> void:
	var dir := Settings.arg("pics")
	var only := Settings.arg("only", "").split(",", false)
	game.hud.visible = false
	game.flags["tower_lamp"] = true
	game.flags["danny_found"] = true
	game._story.rpc(Story.P2 + 12, game.progress, game.flags)
	await pt._wait(0.4)
	game.hud.close_all()
	me.body_root.visible = false
	var cam := Camera3D.new()
	game.add_child(cam)
	var torch := SpotLight3D.new()
	torch.light_color = Color(1.0, 0.94, 0.82)
	torch.light_energy = 7.0
	torch.spot_range = 46.0
	torch.spot_angle = 24.0
	torch.position = Vector3(0.3, -0.2, 0)
	torch.shadow_enabled = true
	cam.add_child(torch)
	me.camera.visible = false
	var snap := func(n: String, from: Vector3, to: Vector3, fov: float, hour: float) -> void:
		game.hour = hour
		game._advance_time(0.0)
		game._update_env(true)
		cam.fov = fov
		torch.visible = game.daylight < 0.5
		cam.global_position = from
		cam.look_at(to, Vector3.UP)
		cam.make_current()
		if w.grass:
			w.grass.update_around(from, 400)
		await pt._wait(1.4)
		cam.make_current()
		game.hud.visible = false
		await RenderingServer.frame_post_draw
		me.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
	var want := func(n: String) -> bool: return only.is_empty() or n in only
	var tw: Node3D = m.tower["node"]
	var top: Vector3 = m.tower["top"]
	if want.call("tower"):
		var cab: Vector3 = m.tower["cab"]
		var bz := tw.global_basis
		game.flags["tower_search"] = 1
		game._story.rpc(Story.P2 + 12, game.progress, game.flags)
		await pt._walk_to(cab + bz * Vector3(-0.3, 0, -1.0))
		var aim := cab + bz * Vector3(-24, 0, -52)
		aim.y = t.sample(aim.x, aim.z)
		me.flashlight_on = false
		pt._look_at(aim)
		await pt._wait(2.0)
		await snap.call("tower_front", cab + bz * Vector3(-0.35, 1.62, 1.0), cab + bz * Vector3(-0.1, 1.45, -1.85), 78.0, 22.5)
		await snap.call("tower_siren", cab + bz * Vector3(-0.2, 1.6, -0.2), cab + bz * Vector3(1.85, 1.2, -0.5), 75.0, 22.5)
		await snap.call("tower_bed", cab + bz * Vector3(0.9, 1.65, -1.2), cab + bz * Vector3(-0.8, 0.5, 1.6), 72.0, 22.5)
		var deer: Creature = game.spawn_creature("sheepsquatch", aim)
		deer.frozen = true
		await pt._walk_to(cab + bz * Vector3(-1.6, 0, -2.4))
		pt._look_at(aim)
		await pt._wait(2.0)
		await snap.call("tower_view", cab + bz * Vector3(-1.6, 1.75, -2.75), aim + Vector3.UP * 3.0, 50.0, 22.5)
		await pt._walk_to(cab + bz * Vector3(-0.3, 0, -1.0))
		await snap.call("tower_day", cab + bz * Vector3(-0.35, 1.62, 1.0), cab + bz * Vector3(-0.1, 1.45, -1.85), 78.0, 12.0)
		torch.light_energy = 0.0
		var far := cab + bz * Vector3(26, 0, -30)
		far.y = t.sample(far.x, far.z) + 1.7
		await snap.call("tower_far", far, cab + bz * Vector3(-4, 1.0, -8), 62.0, 22.5)
		await snap.call("tower_roof", cab + bz * Vector3(5.0, 3.6, -7.0), cab + bz * Vector3(0, 3.0, -0.5), 55.0, 17.5)
		torch.light_energy = 7.0
	if want.call("moth"):
		await pt._walk_to(tw.to_global(Vector3(0, 0, -34.0)) * Vector3(1, 0, 1) + Vector3(0, w.ground_y(tw.to_global(Vector3(0, 0, -34.0))), 0))
		me.flashlight_on = false
		var c: Creature = game.spawn_creature("mothman", top)
		c.set("perch", m.tower["perch"])
		c.global_position = m.tower["perch"]
		await snap.call("moth", top + tw.global_basis * Vector3(3.2, -1.6, -7.0), top + Vector3(0, 0.6, 0), 62.0, 19.1)
		await pt._walk_to(m.tower["deck"])
		game.remove_creature(c.cid)
		c = game.spawn_creature("mothman", top)
		c.frozen = true
		for k in range(3):
			c.global_position = m.tower["deck"] + tw.global_basis * Vector3(1.0 - k, 1.2 + k * 0.7, -5.5 - k * 1.5)
			c.yaw = atan2((tw.global_basis.z).x, (tw.global_basis.z).z)
			c._airborne = true
			await snap.call("moth_dive_%d" % k, m.tower["deck"] + Vector3(0, 1.6, 0) + tw.global_basis.z * 0.3, c.global_position + Vector3(0, 0.9, 0), 70.0, 19.15)
		game.remove_creature(c.cid)
	if want.call("sheep"):
		var b: Building = m.cabin
		var from := b.to_global(Vector3(5.5, 0, b.d * 0.5 + 13.0))
		from.y = w.ground_y(from) + 1.5
		await pt._walk_to(from)
		for k in range(2):
			var at := b.to_global(Vector3(3.4 - k * 3.8, 0, b.d * 0.5 + 8.6 - k * 1.2))
			at.y = w.ground_y(at)
			var c: Creature = game.spawn_creature("sheepsquatch", at)
			c.frozen = true
			c.global_position = at
			c.yaw = atan2(from.x - at.x, from.z - at.z) + (0.5 - k)
			c.rotation.y = c.yaw
		await snap.call("sheep", from, b.to_global(Vector3(1.5, 1.6, b.d * 0.5 + 6.0)), 60.0, 19.1)
		await pt._clear_creatures()
	if want.call("town"):
		var mid: Vector3 = w.locations["company_town"]
		var along := (t.from_uv(0.0, 1.0) - t.from_uv(0.0, 0.0)).normalized()
		await pt._walk_to(mid)
		await snap.call("town", mid - along * 24.0 + Vector3(0, 2.4, 0) + along.cross(Vector3.UP) * 2.0, mid + along * 20.0 + Vector3(0, 2.0, 0), 70.0, 19.6)
		var s := m._sign("CINDER GAP SCHOOL") as Building
		await snap.call("school", s.to_global(Vector3(4.2, 1.5, s.d * 0.5 + 7.4)), s.to_global(Vector3(0.9, 1.1, s.d * 0.5 + 2.0)), 64.0, 15.0)
	if want.call("view"):
		await pt._walk_to(m.tower["deck"])
		var side := tw.global_basis * Vector3(-1, 0, 0)
		await snap.call("view", m.tower["cab"] + tw.global_basis * Vector3(-2.3, 1.75, 1.0), w.locations["station"] + Vector3(0, 8, 0), 72.0, 17.8)
		await snap.call("tower", tw.to_global(Vector3(9.0, 3.0, -19.0)), top - Vector3(0, 5.0, 0), 62.0, 18.6)
	if want.call("trail"):
		await pt._walk_to(m.trail[5])
		await snap.call("trail", m.trail[4] + Vector3(0, 2.1, 0), m.trail[12] + Vector3(0, 1.0, 0), 72.0, 15.5)
		await pt._walk_to(w.locations["creek_trail_foot"])
		var far: Vector3 = w.locations["fishing_camp"]
		var g: Creature = game.spawn_creature("grafton", far)
		g.frozen = true
		g.global_position = t.from_uv(t.river_u(t.to_uv(far.x, far.z).y + 7.0) + 1.5, t.to_uv(far.x, far.z).y + 7.0)
		g.global_position.y = w.ground_y(g.global_position)
		await snap.call("camp", w.locations["creek_trail_foot"] + Vector3(0, 1.7, 0) - (far - w.locations["creek_trail_foot"]).normalized() * 2.0, far + Vector3(0, 1.0, 0), 66.0, 19.1)
		await pt._clear_creatures()
	if want.call("farm"):
		var f: Building = _home_b("gap_farm")
		if f:
			await pt._walk_to(f.to_global(Vector3(0, 0, 9.0)))
			await snap.call("farm", f.to_global(Vector3(7.5, 3.2, f.d * 0.5 + 9.0)), f.to_global(Vector3(-1.0, 1.2, f.d * 0.5)), 66.0, 16.8)


func _home_b(key: String) -> Building:
	return m._home_named(key)
