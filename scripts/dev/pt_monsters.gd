extends RefCounted
## --pt-monsters (with --playthrough): how the monsters behave, not how they fight: watching from behind trees,
## the night going quiet, heads that follow you, the wendigo on all fours, and the poses the kill scenes use.
## Run by playthrough.gd (whose _check, _wait, _look_at... it uses). Prints PT lines like the rest.

var pt          # the playthrough node
var game: Game
var me: Player


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	pt._say("The monsters' manners (%s)" % game.diff_id)
	if me.downed:
		me.revive()
	var h0: float = game.hour
	var spawn0: float = game._t_spawn
	game._t_spawn = 99999.0
	game.hour = 23.0
	await pt._clear_creatures()
	var wild: Vector3 = pt._woods_spot()
	if wild != Vector3.INF:
		await pt._walk_to(wild)
	await pt._wait(0.5)
	await _kills()
	await _heads()
	await _fours()
	await _watching()
	await pt._clear_creatures()
	game.hour = h0
	game._t_spawn = minf(spawn0, 2.5)


func _check(ok: bool, what: String) -> void:
	pt._check(ok, what)


func _at(dist: float) -> Vector3:
	var p: Vector3 = pt._clear_spot(dist)
	return Vector3(p.x, game.world.terrain.sample(p.x, p.z), p.z)


# ------------------------------------------------------------ kill scenes (Creature.pose_finisher and friends)
func _kills() -> void:
	var want := {"bear": "maul", "bobcat": "maul", "coyote": "maul", "chupacabra": "maul", "bladenboro": "maul", "bigfoot": "lift",
		"wendigo": "lift", "grafton": "lift", "sheepsquatch": "lift", "mothman": "carry", "snallygaster": "carry",
		"witch": "quiet", "fairy": "quiet", "grey": "quiet", "dwarf": "quiet"}
	var spot := _at(9.0)
	for kind: String in want:
		if game.cf2 == null and kind in ["sheepsquatch", "snallygaster"] and not Settings.part2:
			continue
		var c: Creature = game.spawn_creature(kind, spot)
		if c == null:
			_check(false, "spawned a %s to try its kill" % kind)
			continue
		c.frozen = true
		await pt._wait(0.15)
		if kind == "witch" and not c._crone:
			c._set_form(true)
		var hp0 := c.hp
		var at0 := c.global_position
		var bad := ""
		var y := {}
		var far := 0.0
		var head0 := Vector3.ZERO
		var jerks := 0.0
		var last := Transform3D.IDENTITY
		for i in range(41):
			var t := i * 0.1
			c.pose_finisher(t)
			var h := c.finisher_hold()
			if not h.is_finite() or absf(h.basis.determinant() - 1.0) > 0.02:
				bad = "a broken hold at %.1f s" % t
			for n: Node3D in [c.rig["head"], c.rig["body"]]:
				if not n.global_transform.is_finite():
					bad = "a broken pose at %.1f s" % t
			y[i] = h.origin.y - c.global_position.y
			far = maxf(far, Vector2(h.origin.x - at0.x, h.origin.z - at0.z).length())
			if i > 16 and i < 32:
				jerks += last.origin.distance_to(h.origin) + last.basis.z.distance_to(h.basis.z)
			last = h
			if i == 20:
				head0 = (c.rig["head"] as Node3D).global_position
				await pt._wait(0.05)
				if (c.rig["head"] as Node3D).global_position.distance_to(head0) > 0.02:
					bad = "something else moved it in the middle"
		var how := c.finisher_style()
		var fits := true
		match how:
			"lift": fits = float(y[6]) > 0.8 and float(y[20]) > float(y[6]) + 0.15 and float(y[40]) < 0.5 and jerks > 0.3
			"maul": fits = float(y[10]) < 0.7 and float(y[24]) < 1.2 and float(y[40]) < 0.6 and jerks > 0.3
			"carry": fits = float(y[22]) > 2.5 and float(y[40]) < float(y[30]) - 1.0
		await pt._wait(0.5)   # (left alone, it goes back to standing there)
		var back := not c._finishing() and (c.rig["body"] as Node3D).global_position.distance_to(at0) < 2.2
		_check(bad == "" and how == str(want[kind]) and fits and far < 3.2 and back and c.hp == hp0 and c.global_position.distance_to(at0) < 0.6,
			"the %s's kill: \"%s\", you're held at %.1f m, then %.1f, then %.1f%s" % [kind, how, y[6], y[22], y[40], "" if bad == "" else " (" + bad + ")"])
		game.remove_creature(c.cid)
		await pt._wait(0.05)
	_check(not me.downed, "posing a kill hurts nobody")


# ------------------------------------------------------------ eyes on you
func _heads() -> void:
	var c: Creature = game.spawn_creature("bigfoot", _at(8.0))
	c.frozen = true
	await pt._wait(0.2)
	var to := me.global_position - c.global_position
	c.yaw = atan2(to.x, to.z) + 0.8   # its body turned well away
	c.rotation.y = c.yaw
	await pt._wait(2.0)
	var head: Node3D = c.rig["head"]
	var gaze := head.global_basis.z.normalized()
	var off := rad_to_deg(gaze.angle_to((me.eye_pos() - head.global_position).normalized()))
	var body := rad_to_deg(absf(wrapf(c.yaw - atan2(to.x, to.z), -PI, PI)))
	_check(off < 16.0 and body > 40.0, "Bigfoot's head turns to follow you while its body faces away (head %.0f degrees off you, body %.0f)" % [off, body])
	_check(c.head_center().distance_to(head.global_position) < 0.35 and c.shot_in_head(true, me.eye_pos(), (c.head_center() - me.eye_pos()).normalized(), me.eye_pos().distance_to(c.head_center())),
		"a shot at the face you can see is still a head shot")
	game.remove_creature(c.cid)
	await pt._wait(0.1)


func _fours() -> void:
	var c: Creature = game.spawn_creature("wendigo", _at(14.0))
	await pt._wait(0.1)
	var tall := c._cap.height
	var low := 99.0
	var most := 0.0
	var hit := false
	c.awareness[me.peer_id] = 1.5
	c.target_id = me.peer_id
	c.last_known = me.global_position
	c.last_seen_t = game.now
	c._set_state(Creature.CHASE, 20.0)
	for i in range(60):
		await pt._wait(0.05)
		if not is_instance_valid(c) or c.state != Creature.CHASE:
			break
		most = maxf(most, c.motion.fours)
		if c.motion.fours > 0.9:
			low = minf(low, c._cap.height)
			var o := me.eye_pos()
			var d := (c.skull.global_position - o)
			hit = hit or c.shot_in_head(true, o, d.normalized(), maxf(d.length() - 0.3, 0.1))
	_check(most > 0.9 and low < tall * 0.8 and hit, "the wendigo drops to all fours when it charges (%.1f m tall, then %.1f), and its skull can still be shot" % [tall, low])
	if is_instance_valid(c):
		game.remove_creature(c.cid)
	if me.downed:
		me.revive()
	me.hp = me.max_hp
	await pt._wait(0.1)


# ------------------------------------------------------------ behind the trees
func _watching() -> void:
	# (a noise from somewhere, and nothing else out there)
	await pt._wait(1.5)
	var loud := db_to_linear(game._crickets.volume_db)
	var c: Creature = null
	for go in range(6):
		var fwd := Vector3(sin(go * 1.05), 0.0, cos(go * 1.05))
		pt._look_at(me.eye_pos() - fwd * 10.0)
		var p := me.global_position + fwd * 15.0
		p.y = game.world.terrain.sample(p.x, p.z)
		c = game.spawn_creature("wendigo", p)
		if c == null:
			continue
		_hunt(c)
		await pt._wait(0.6)
		if c._tree != Vector3.INF:
			break
		game.remove_creature(c.cid)
		c = null
	_check(c != null, "a stalking wendigo picks a tree to hide behind")
	if c == null:
		return
	var hp0: float = me.hp
	var hid := false
	var worst := 0.0
	var peeked := false
	for i in range(200):
		_hunt(c)
		await pt._wait(0.05)
		if c._tree == Vector3.INF:
			continue
		var gap := Vector2(c.global_position.x - c._tree.x, c.global_position.z - c._tree.z).length()
		if gap < 1.6:
			worst = maxf(worst, gap)
			if not c._peek_out and c.vis_speed < 0.3 and not game.line_of_sight(me.eye_pos(), c.global_position + Vector3.UP * 1.3):
				hid = true
			if c._peek_out and c.vis_speed < 0.4 and c.lean_side != 0.0:
				peeked = true
				if hid:
					break
	_check(hid, "it stands behind the tree, out of sight")
	_check(peeked and c.peeks > 0, "it leans out to look at you when you're not looking (%d times)" % c.peeks)
	# look back at it
	var slips0 := c.slips
	var took := 0.0
	for i in range(240):
		_hunt(c)
		pt._look_at(c.global_position + Vector3.UP * 1.6)
		await pt._wait(0.05)
		took += 0.05
		if c.slips > slips0:
			break
	_check(c.slips > slips0, "look straight at it and it slips back behind the tree (%.1f s)" % took)
	_check(me.hp >= hp0 and not me.downed, "being watched does you no harm")
	# the quiet
	for i in range(80):
		_hunt(c)
		await pt._wait(0.05)
	var quiet := db_to_linear(game._crickets.volume_db)
	_check(game.hush > 0.6 and quiet < maxf(loud, 0.01) * 0.6, "the crickets and the wind stop while it's near (hush %.2f)" % game.hush)
	_check(c._near_t > 3.5 and Sfx.streams.has("mon_breath") and Sfx.streams.has("mon_click") and Sfx.streams.has("mon_sting"),
		"and then you can hear it breathing")
	# it comes when its time is up, exactly as before
	c.state_len = 0.1
	c.st = 1.0
	c.awareness[me.peer_id] = 1.5
	await pt._wait(0.5)
	_check(c.state == Creature.CHASE or c.state == Creature.ATTACK, "when it has watched long enough it comes for you")
	_check(c.lean_side == 0.0 or c.motion.tree_lean == 0.0, "and it leaves the tree")
	game.remove_creature(c.cid)
	if me.downed:
		me.revive()
	me.hp = me.max_hp
	await pt._wait(4.0)
	_check(game.hush < 0.2, "with it gone the night comes back (hush %.2f)" % game.hush)


## Keeps it stalking for the length of a check (its own clock is 6 to 13 s).
func _hunt(c: Creature) -> void:
	c.awareness[me.peer_id] = 1.2
	c.target_id = me.peer_id
	c.last_known = me.global_position
	c.last_seen_t = game.now
	c.exposure = 0.0
	if c.state != Creature.STALK:
		c._set_state(Creature.STALK, 60.0)
	c.st = 0.0
	c.state_len = 60.0
