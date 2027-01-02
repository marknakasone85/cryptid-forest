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
	await _dwarfs()
	if Settings.arg("pt-monsters", "") == "dwarfs":   # --pt-monsters=dwarfs: only these
		await pt._clear_creatures()
		game.hour = h0
		return
	await _kills()
	await _solid()
	await _heads()
	await _fours()
	await _flat_and_faces()
	await _watching()
	await pt._clear_creatures()
	game.hour = h0
	game._t_spawn = minf(spawn0, 2.5)


func _check(ok: bool, what: String) -> void:
	pt._check(ok, what)


func _at(dist: float) -> Vector3:
	var p: Vector3 = pt._clear_spot(dist)
	return Vector3(p.x, game.world.terrain.sample(p.x, p.z), p.z)


# ------------------------------------------------------------ the dwarfs (they stay to the end, slower, in threes)
func _dwarfs_now() -> int:
	var n := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		n += int(c.type == "dwarf" and c.state != Creature.DEAD)
	return n


func _dwarfs() -> void:
	var day0: int = game.day
	var ch0: int = game.chapter
	var had: bool = game.flags.has("truce")
	game.day = 9
	game.flags["truce"] = true
	game.flags.erase("dwarfs_back")
	game.chapter = 6
	_check(str(game._chapter()["title"]) == "Knockers in the Mine", "the bread goes on the stone in chapter index 6 (%s)" % game._chapter()["title"])
	var most := {6: 0, 11: 0}
	for ch: int in most:
		game.chapter = ch
		for i in range(150):
			game._spawn_tick()
			most[ch] = maxi(most[ch], _dwarfs_now())
			if i % 10 == 9:   # the others would fill the woods up
				for cid in game.creatures.keys():
					if (game.creatures[cid] as Creature).type != "dwarf":
						game.remove_creature(cid)
				await pt.get_tree().process_frame
	_check(most[6] == 0, "after the bread, none come for the rest of that chapter (%d)" % most[6])
	_check(most[11] == 3 and game.flags.has("dwarfs_back"), "later they're back, never more than three at a time on day 9 (%d)" % most[11])
	await pt._clear_creatures()
	# in town at night: also one group at most
	var at: Vector3 = me.global_position
	await pt._walk_to(game.world.town_center + Vector3(0, 0, 4))
	var town := 0
	for i in range(40):
		game._t_prowl = 0.0
		game._prowl_tick(0.1, [me])
		town = maxi(town, _dwarfs_now())
	_check(town <= 3, "and at the edge of town (%d)" % town)
	await pt._clear_creatures()
	await pt._walk_to(at)
	# one that's after you: faster than a walk, slower than a run
	var c: Creature = game.spawn_creature("dwarf", _at(26.0))
	c.target_id = me.peer_id
	c.state = Creature.CHASE
	var top := 0.0
	for i in range(20):
		await pt._wait(0.1)
		if is_instance_valid(c) and c.state == Creature.CHASE:
			top = maxf(top, Vector2(c.velocity.x, c.velocity.z).length())
	_check(top > GameData.PLAYER_WALK and top < GameData.PLAYER_SPRINT - 1.5, "a dwarf after you does %.1f m/s (you walk %.1f and run %.1f)" % [top, GameData.PLAYER_WALK, GameData.PLAYER_SPRINT])
	await pt._clear_creatures()
	game.day = day0
	game.chapter = ch0
	if not had:
		game.flags.erase("truce")
	game.flags.erase("dwarfs_back")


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
				var ms := Time.get_ticks_msec()
				await pt._wait(0.05)
				# (a computer so busy that this took a third of a second has let go of the pose by itself)
				if Time.get_ticks_msec() - ms < 330 and (c.rig["head"] as Node3D).global_position.distance_to(head0) > 0.02:
					bad = "something else moved it in the middle"
		var how := c.finisher_style()
		var fits := true
		match how:
			"lift": fits = float(y[6]) > 0.8 and float(y[20]) > float(y[6]) + 0.15 and float(y[40]) < 0.5 and jerks > 0.3
			"maul": fits = float(y[10]) < 0.7 and float(y[24]) < 1.2 and float(y[40]) < 0.6 and jerks > 0.3
			"carry": fits = float(y[22]) > 2.5 and float(y[40]) < float(y[30]) - 1.0
		for k in range(12):   # (left alone, it goes back to standing there)
			await pt._wait(0.25)
			if not c._finishing():
				break
		var back := not c._finishing() and (c.rig["body"] as Node3D).global_position.distance_to(at0) < 2.2
		_check(bad == "" and how == str(want[kind]) and fits and far < 3.2 and back and c.hp == hp0 and c.global_position.distance_to(at0) < 0.6,
			"the %s's kill: \"%s\", you're held at %.1f m, then %.1f, then %.1f%s" % [kind, how, y[6], y[22], y[40], "" if bad == "" else " (" + bad + ")"])
		game.remove_creature(c.cid)
		await pt._wait(0.05)
	_check(not me.downed, "posing a kill hurts nobody")


# ------------------------------------------------------------ you can hit what you can see
## From 12 m, in front and side on, standing, creeping and running: shots at every part of the head and body in sight
## (not arms, legs, wings, tails or antlers, which always were partly outside) must meet something solid
## (nine in ten: lips, hoods and spines move about on the hulls).
func _solid() -> void:
	var space := me.get_world_3d().direct_space_state
	for kind: String in ["bigfoot", "wendigo", "grafton", "sheepsquatch", "hidebehind", "witch", "mothman", "snallygaster", "grey", "dwarf",
			"bear", "chupacabra", "bladenboro", "bobcat", "tailypo", "coyote", "deer"]:
		var c: Creature = game.spawn_creature(kind, _at(9.0))
		if c == null:
			_check(false, "spawned a %s to aim at" % kind)
			continue
		c.frozen = true
		await pt._wait(0.1)
		if kind == "witch" and not c._crone:
			c._set_form(true)
		c.set_physics_process(false)
		var least := 1.0
		var worst := ""
		var heads := ""
		for how: String in ["standing", "creeping", "running"]:
			c.motion.stalking = how == "creeping"
			c.motion.chasing = how == "running"
			for i in range(40):
				c.motion.update(0.05, i * 0.05, {"standing": 0.0, "creeping": 1.2, "running": 6.0}[how], 0, Vector3.INF)
			await c.get_tree().physics_frame
			await c.get_tree().physics_frame
			for turn: float in [0.0, 0.8, PI * 0.5, PI]:
				var tried := 0
				var hit := 0
				var missed := {}
				var from := c.global_position + c.global_basis.orthonormalized() * (Basis(Vector3.UP, turn) * Vector3(0.0, 1.5, 12.0))
				for m: MeshInstance3D in c._body_parts():
					var n: Node = m
					var limb := false
					while n != null and n != c.model:
						limb = limb or n in c.rig.get("legs", []) or n in c.rig.get("arms", []) or n == c.rig.get("tail") or n in c.rig.get("wings", [])
						n = n.get_parent()
					var key := str(m.mesh.get_meta("key", m.name))
					if limb or m.has_meta("spike") or key.ends_with("_tail") or key.begins_with("sg_arm") or key.begins_with("sg_finger") or key.contains("wing"):
						continue
					var f := m.mesh.get_faces()
					for k in range(0, f.size() - 2, 3 * maxi(1, f.size() / 900)):
						var at := m.global_transform * ((f[k] + f[k + 1] + f[k + 2]) / 3.0)
						tried += 1
						var q := PhysicsRayQueryParameters3D.create(from, at + (at - from).normalized() * 3.0, GameData.L_CREATURE)
						q.collide_with_areas = true
						if space.intersect_ray(q).is_empty():
							missed[key] = int(missed.get(key, 0)) + 1
						else:
							hit += 1
				if c.head_hit and turn < 2.0:   # and the face is still a head shot
					var to := c.head_center() - from
					var q2 := PhysicsRayQueryParameters3D.create(from, from + to * 1.2, GameData.L_CREATURE)
					q2.collide_with_areas = true
					var h2 := space.intersect_ray(q2)
					if h2.is_empty() or not c.shot_in_head(h2["collider"] == c.head_hit, from, to.normalized(), from.distance_to(h2["position"])):
						heads = "no head shot %s, from %d degrees round" % [how, roundi(rad_to_deg(turn))]
				var share := float(hit) / maxf(tried, 1.0)
				if share < least:
					least = share
					worst = "%s, from %d degrees round, past %s" % [how, roundi(rad_to_deg(turn)), str(missed)]
		_check(least > 0.9 and heads == "", "the %s: shots at the head and body you see hit it, and the head is a head shot (at worst %d%%: %s) %s" % [kind, roundi(least * 100.0), worst, heads])
		game.remove_creature(c.cid)
		await pt._wait(0.05)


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
	var windy: float = game._wind.volume_db
	var c: Creature = null
	for go in range(6):
		var fwd := Vector3(sin(go * 1.05), 0.0, cos(go * 1.05))
		pt._look_at(me.eye_pos() - fwd * 10.0)
		var p := me.global_position + fwd * 15.0
		p.y = game.world.terrain.sample(p.x, p.z)
		if game.world.building_at(p + Vector3.UP) != null:   # (they never start inside a house)
			continue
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
	var notes := "never got there"
	var peeked := false
	var darts := 0
	for i in range(200):
		_hunt(c)
		await pt._wait(0.05)
		if c._tree == Vector3.INF:
			continue
		if c.unstick_t > 0.0 and c._flat_dist(c.goal) < 2.0:
			darts += 1
		var gap := Vector2(c.global_position.x - c._tree.x, c.global_position.z - c._tree.z).length()
		if gap < 1.6:
			worst = maxf(worst, gap)
			if not c._peek_out:
				var line := (c._tree - me.eye_pos()) * Vector3(1, 0, 1)
				var off := c.global_position - me.eye_pos()
				var side := absf(Vector2(off.x, off.z).cross(Vector2(line.x, line.z).normalized()))
				notes = "trunk %.2f m, %.2f m off the line, %.2f m from where it means to stand, speed %.2f, peek in %.1f" % [c._tree_r, side, c._flat_dist(c.goal), c.vis_speed, c._peek_t]
			if not c._peek_out and c.vis_speed < 0.3 and not game.line_of_sight(me.eye_pos(), c.global_position + Vector3.UP * 1.3):
				hid = true
			if c._peek_out and c.vis_speed < 0.4 and c.lean_side != 0.0:
				peeked = true
				if hid:
					break
	if not hid:   # what's in its way
		var q := PhysicsShapeQueryParameters3D.new()
		var body := CapsuleShape3D.new()
		body.radius = c._cap.radius + 0.12
		body.height = c._cap.height + 0.24
		q.shape = body
		q.collision_mask = 0xFFFFFFFF
		q.exclude = [c.get_rid()]
		q.transform = Transform3D(Basis.IDENTITY, c.global_position + Vector3.UP * c._cap.height * 0.5)
		var near: Array = []
		for h in c.get_world_3d().direct_space_state.intersect_shape(q, 8):
			near.append("%s (layer %d, %.1f m)" % [(h["collider"] as Node).name, (h["collider"] as CollisionObject3D).collision_layer, (h["collider"] as Node3D).global_position.distance_to(c.global_position)])
		print("PT   it's at %s, its tree %s (r %.2f), going to %s, wants %.1f m/s, does %.2f, out %s, peek in %.1f, hide %.1f, unstick %.1f, floor %s wall %s, velocity %s, state %d, stagger %.1f, trapped %.1f, lit %s, hits %s, touching %s" % [c.global_position.snapped(Vector3.ONE * 0.01),
			c._tree.snapped(Vector3.ONE * 0.01), c._tree_r, c.goal.snapped(Vector3.ONE * 0.01), c.want_speed, c.vis_speed, c._peek_out, c._peek_t, c._hide_t, c.unstick_t, str(c.is_on_floor()), str(c.is_on_wall()), str(c.velocity.snapped(Vector3.ONE * 0.01)), c.state, c.stagger_t, c.trapped_t, str(c.lit),
			str(range(c.get_slide_collision_count()).map(func(k: int) -> String: return "%s n%s at %s" % [(c.get_slide_collision(k).get_collider() as Node).name, str(c.get_slide_collision(k).get_normal().snapped(Vector3.ONE * 0.01)), str((c.get_slide_collision(k).get_position() - c.global_position).snapped(Vector3.ONE * 0.01))])), str(near)])
	_check(hid, "it stands behind the tree, out of sight (%s)" % notes)
	_check(peeked and c.peeks > 0, "it leans out to look at you when you're not looking (%d times)" % c.peeks)
	_check(darts == 0, "and it doesn't dart out from behind it for nothing (%d)" % darts)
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
	for i in range(240):
		_hunt(c)
		await pt._wait(0.05)
		if i >= 80 and c._near_t > 3.6:
			break
	_check(game.hush > 0.6 and game._wind.volume_db < windy - 10.0 and game._crickets.volume_db < -45.0,
		"the crickets and the wind stop while it's near (wind %.0f dB, then %.0f)" % [windy, game._wind.volume_db])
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
	_check(game.hush < 0.2 and game._wind.volume_db > windy - 6.0 and game._crickets.volume_db > -45.0,
		"with it gone the night comes back (wind %.0f dB, crickets %.0f)" % [game._wind.volume_db, game._crickets.volume_db])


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


## Killed at a run (or on all fours) they lie flat, not half sitting up or in the ground; and at a cabin window the
## face is at the glass.
func _flat_and_faces() -> void:
	var odd: Array = []
	for kind: String in ["wendigo", "bigfoot", "grafton", "dwarf"]:
		var c: Creature = game.spawn_creature(kind, _at(9.0))
		if c == null:
			continue
		await pt._wait(0.3)
		c._set_state(Creature.CHASE, 9.0)
		c.target_id = me.peer_id
		await pt._wait(0.8)
		c.motion.fours = 1.0 if kind == "wendigo" else 0.0
		c.take_hit(99999.0, me.peer_id, false, Vector3.FORWARD)
		await pt._wait(2.6)
		var y: float = c._lie_y(c.global_position)   # (what it lies on: the ground, or a boulder)
		var head := (c.rig["head"] as Node3D).global_position
		var hips := (c.rig["body"] as Node3D).to_global(c.motion._hip)
		var hy: float = head.y - c._lie_y(Vector3(head.x, c.global_position.y, head.z))
		y = c._lie_y(Vector3(hips.x, c.global_position.y, hips.z))   # (the ground under them, on a bank too)
		var edge := absf(c._slope) > 0.5   # (over the lip of a steep bank, part of it sticks out)
		if hy > (0.95 if not edge else 1.6) or hy < -0.35 or hips.y - y > 0.8 or hips.y - y < -0.3:
			odd.append("%s: head %.2f m, hips %.2f m over the ground (slope %.2f)" % [kind, hy, hips.y - y, c._slope])
		game.remove_creature(c.cid)
	_check(odd.is_empty(), "killed at a run, they lie flat on the ground %s" % str(odd))
	var off: Array = []
	for kind: String in ["wendigo", "bigfoot", "grey", "dwarf"]:
		var c: Creature = game.spawn_creature(kind, _at(9.0))
		if c == null:
			continue
		c.frozen = true
		c.pose = Creature.POSE_PEEK
		c.peek_head_y = c.global_position.y + 1.45
		for i in range(30):
			await pt._wait(0.1)
			c.pose = Creature.POSE_PEEK
		var gap: float = (c.rig["head"] as Node3D).global_position.y - c.peek_head_y
		if absf(gap) > 0.22:
			off.append("%s %.2f m" % [kind, gap])
		game.remove_creature(c.cid)
	_check(off.is_empty(), "looking in at a window, its face is at the glass %s" % str(off))
