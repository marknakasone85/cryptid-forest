extends RefCounted
## --pt-cf2-monsters (with --playthrough): Cryptid Forest 2's new monsters, each spawned next to the robot in
## the valley it's in: the Sheepsquatch, the Rawhead, the Snallygaster and the knockers. Run by playthrough.gd
## (whose _check, _wait, _look_at... it uses). Prints PT lines like the rest.

const CF2 := preload("res://scripts/game/cf2_monsters.gd")

var pt          # the playthrough node
var game: Game
var me: Player


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	pt._say("Cryptid Forest 2's new monsters (%s)" % game.diff_id)
	if me.downed:
		me.revive()
	game._t_spawn = 99999.0   # no other monsters during the checks
	var dp = game.world.deep
	if dp:
		dp._beast_cd = game.now + 100000.0
		dp._light_next = game.now + 100000.0
	await pt._clear_creatures()
	var wild: Vector3 = pt._woods_spot()
	if wild != Vector3.INF:
		await pt._walk_to(wild)
	Profile.give_weapon("revolver")
	Profile.give_weapon("rifle")
	Profile.add_item("ammo_357", 30)
	Profile.add_item("ammo_3006", 30)
	Profile.add_item("flare", 3)
	me.refresh_loadout()
	if Settings.arg("pt-cf2-monsters") == "eye":   # --pt-cf2-monsters=eye: only the shot at the downed Snallygaster's eye, ten times over
		for n in range(10):
			await pt._clear_creatures()
			var spot: Vector3 = pt._woods_spot()
			if spot != Vector3.INF:
				await pt._walk_to(spot)
			var dir := _away_dir().rotated(Vector3.UP, n * 0.63)
			var c = game.spawn_story_creature("snallygaster", me.global_position + dir * 26.0)
			await _wait(0.6)
			if c == null:
				continue
			await _sg_place(c, dir, 12.0, 6.0)
			game.steam_blast(me.eye_pos(), (c.global_position + Vector3.UP * 1.3 - me.eye_pos()).normalized())
			for k in range(50):
				await _wait(0.1)
				if c._sg_landed:
					break
			await _head_shot(c)
			Profile.add_item("ammo_3006", 5)
		return
	await _gating()
	await _sheepsquatch()
	await _rawhead()
	await _snallygaster()
	await _train()
	await _knockers()
	await pt._clear_creatures()
	game._t_spawn = 2.5


func _wait(s: float) -> void:
	await pt._wait(s)


func _check(ok: bool, what: String) -> void:
	pt._check(ok, what)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, game.world.terrain.sample(p.x, p.z), p.z)


func _away_dir() -> Vector3:
	var d: Vector3 = pt._clear_spot(10.0) - me.global_position
	d.y = 0.0
	return d.normalized() if d.length() > 0.1 else Vector3.FORWARD


# ------------------------------------------------------------ gating
func _gating() -> void:
	_check(not CF2.sheep_gate(false, "cinder", true) and not CF2.sheep_gate(true, "hollow", true) and not CF2.sheep_gate(true, "cinder", false)
		and CF2.sheep_gate(true, "cinder", true),
		"the Sheepsquatch only ever comes by itself in Part 2, on the Cinder Gap map, at night")
	var h0: float = game.hour
	game.hour = 23.0
	await _wait(7.0)   # (two of its spawn ticks, at night)
	var n := 0
	for cid in game.creatures:
		if (game.creatures[cid] as Creature).type in ["sheepsquatch", "snallygaster"]:
			n += 1
	_check(n == 0 and not game.cf2.sheep_may_spawn(), "nothing new comes by itself here (map '%s', not Cinder Gap): %d" % [str(game.world.get("map")), n])
	game.hour = h0
	await _wait(0.5)


# ------------------------------------------------------------ the Sheepsquatch
func _sheepsquatch() -> void:
	await pt._clear_creatures()
	var at: Vector3 = pt._clear_spot(13.0)
	var c = game.spawn_story_creature("sheepsquatch", at)
	_check(c != null and c.get_script() == CF2.CREATURE and c.type == "sheepsquatch" and c.head_hit != null and c.skull != null,
		"the story can spawn a Sheepsquatch (with a head to shoot)")
	if c == null:
		return
	# it notices you, lowers its horns and paws the ground, then charges in a straight line and butts you
	var b0: int = c.butts
	var r0: int = c.rams
	var charges := 0
	var was := false
	var saw_windup := false
	var saw_charge := false
	var windup_t := 0.0
	var max_knock := 0.0
	var t := 0.0
	while t < 14.0 and c.butts == b0:
		await game.get_tree().physics_frame
		t += 1.0 / 60.0
		if c.state == Creature.STALK:
			saw_windup = true
			windup_t += 1.0 / 60.0
		if c._sq_charging:
			saw_charge = true
			charges += 0 if was else 1
		was = c._sq_charging
	for i in range(30):
		max_knock = maxf(max_knock, me.knock.length())
		await game.get_tree().physics_frame
	_check(saw_windup and saw_charge and windup_t > 0.6, "it lowers its horns and paws the ground first (%.1f s), then charges" % windup_t)
	_check(c.butts > b0 and max_knock > 4.0, "the charge butts you and knocks you back (knock %.1f, after %.1f s, %d charges, ran into a tree %d times)" % [max_knock, t, charges, c.rams - r0])
	# step aside as it charges and it thunders past you
	await _wait(0.5)
	c.global_position = pt._clear_spot(13.0) + Vector3.UP * 0.3
	c.prev_pos = c.global_position
	c._set_state(Creature.WANDER, 1.0)
	c.atk_cd = 0.0
	var b1: int = c.butts
	t = 0.0
	while t < 10.0 and not c._sq_charging:
		await game.get_tree().physics_frame
		t += 1.0 / 60.0
	var dodged := false
	if c._sq_charging:
		var side: Vector3 = c._sq_dir.cross(Vector3.UP).normalized()
		await pt._walk_to(_ground(me.global_position + side * 5.0))
		await _wait(2.5)
		dodged = c.butts == b1 and not c._sq_charging
	_check(dodged, "step aside when it charges and it thunders straight past you")
	# fire scares it off: a flare at its feet
	await _wait(0.5)
	var f0 := game.flares.size()
	var spot: Vector3 = c.global_position + Vector3.UP * 0.2
	game.request_flare(PackedVector3Array([me.eye_pos(), spot]))
	var fled := false
	var p0: Vector3 = c.global_position
	for i in range(40):
		await _wait(0.1)
		if c.state == Creature.FLEE:
			fled = true
	await _wait(1.5)
	_check(game.flares.size() > f0 and fled and c.global_position.distance_to(spot) > p0.distance_to(spot) + 2.0,
		"fire scares it off: a flare at its feet and it runs (%.0f m from the flare)" % c.global_position.distance_to(spot))
	for id in game.flares.keys():
		game._flare_out.rpc(id)
	# stopped and skinned: its wool
	var w0 := Profile.count("wool")
	game.request_hit(c.cid, 99999.0, false, Vector3.FORWARD)
	await _wait(0.6)
	_check(c.state == Creature.DEAD, "it can be stopped")
	game.request_harvest(c.cid)
	await _wait(1.0)
	_check(Profile.count("wool") > w0 and bool(GameData.ITEMS["wool"].get("trophy", false)), "skin it and you get its wool, a trophy for Mae (%d)" % Profile.count("wool"))
	# the clue that it's near: wool on barbed wire
	var wid: int = game.place_wool_clue(me.global_position + _away_dir() * 4.0, 0.3)
	await _wait(0.3)
	var wool_node: Node3D = game.cf2._wool.get(wid)
	_check(wid > 0 and wool_node != null and wool_node.get_child_count() > 20, "the wool-on-barbed-wire clue can be placed for everyone (%d parts)" % (wool_node.get_child_count() if wool_node else 0))
	game.cf2.remove_wool_clue(wid)
	await _wait(0.3)
	_check(game.cf2.wool_count() == 0, "and taken away again")


# ------------------------------------------------------------ the Rawhead
func _rawhead() -> void:
	await pt._clear_creatures()
	# (the Sheepsquatch's flare may have lit the grass: put it out, so nothing but the Rawhead can hurt the robot)
	for fid in game.fire.burning.keys():
		game.fire._set_cell(int(fid), 2)
	await _wait(0.3)
	var pool: Vector3 = _ground(me.global_position + _away_dir() * 6.0)
	var n0 := game.creatures.size()
	var rocks := [0]
	var done := [-1]
	var on_rock := func(_s: float, _at: Vector3) -> void: rocks[0] += 1
	var on_done := func(id: int) -> void: done[0] = id
	game.cf2.boat_rock.connect(on_rock)
	game.cf2.rawhead_done.connect(on_done)
	pt.godmode = false
	me.hp = me.max_hp
	var hp0 := me.hp
	# the boat is right here: the robot stands 6 m from where it comes up
	var id: int = game.rawhead_scare(pool, true)
	await _wait(0.6)
	var node: Node3D = (game.cf2._rh.get(id, {}) as Dictionary).get("node")
	var eyes_up: bool = node != null and node.visible and game.cf2.rawhead_phase(id) == "eyes"
	_check(eyes_up and float((game.cf2._rh[id]["rig"]["eyes"] as StandardMaterial3D).emission_energy_multiplier) > 2.0,
		"the Rawhead: two glowing eyes come up out of the water")
	var t := 0.6
	while t < 8.0 and game.cf2.rawhead_phase(id) == "eyes":
		await _wait(0.1)
		t += 0.1
	_check(game.cf2.rawhead_phase(id) == "splash" and t >= 2.0, "then, after a few seconds (%.1f s), a huge splash" % t)
	var down := 0.0
	for i in range(12):
		down = maxf(down, game.cf2.knocked_down())
		await _wait(0.1)
	while t < 14.0 and done[0] != id:
		await _wait(0.1)
		t += 0.1
	await game.get_tree().process_frame   # (queue_free takes effect at the end of the frame rawhead_done fired in)
	await game.get_tree().process_frame
	_check(done[0] == id and game.cf2.rawhead_phase(id) == "gone" and not is_instance_valid(node), "and it's gone (rawhead_done fires)")
	_check(game.creatures.size() == n0, "it never comes out to fight: no creature, nothing to shoot")
	_check(rocks[0] >= 1, "the splash rocks the boat (boat_rock)")
	if game.diff_id == "easy":
		_check(me.hp >= hp0 - 0.01 and down <= 0.0, "Easy: it only rocks the boat, nobody is hurt or knocked over (hp %.0f of %.0f)" % [me.hp, hp0])
	else:
		_check(me.hp < hp0 and down > 0.0, "%s: the big wave knocks you over on the boat for a moment, a little damage (%.0f, last: %s)" % [game.diff_id, hp0 - me.hp, me.last_hurt])
	# without a boat: eyes and a splash at the pool's edge, and nobody is hurt
	while game.cf2.knocked_down() > 0.0:
		await _wait(0.1)
	await _wait(0.5)
	me.hp = me.max_hp
	me.last_hurt = ""
	done[0] = -1
	var id2: int = game.rawhead_scare(pool, false)
	t = 0.0
	while t < 14.0 and done[0] != id2:
		await _wait(0.1)
		t += 0.1
	_check(done[0] == id2 and me.hp >= me.max_hp - 0.01, "without a boat it's just the eyes and a splash at the pool's edge (nobody hurt%s)" % ("" if me.last_hurt == "" else "; hurt: " + me.last_hurt))
	pt.godmode = true
	game.cf2.boat_rock.disconnect(on_rock)
	game.cf2.rawhead_done.disconnect(on_done)


# ------------------------------------------------------------ the Snallygaster
func _snallygaster() -> void:
	await pt._clear_creatures()
	var dir := _away_dir()
	var c = game.spawn_story_creature("snallygaster", me.global_position + dir * 30.0)
	_check(c != null and c.type == "snallygaster" and c.get_script() == CF2.CREATURE and bool(c.cfg.get("boss", false)),
		"the story can spawn the Snallygaster")
	if c == null:
		return
	await _ready_gun("rifle")
	await _wait(3.0)
	var up: float = c.global_position.y - game.world.terrain.sample(c.global_position.x, c.global_position.z)
	_check(c._airborne and up > 5.0 and c.sg_mode == "hunt", "it flies (%.0f m up), circling over you" % up)
	_check(game.hud.boss_now() == c, "its boss health bar shows at the top of the screen")
	# it swoops at you
	var s0: int = c.strikes
	var t := 0.0
	while t < 30.0 and c.strikes == s0:
		await _wait(0.1)
		t += 0.1
	_check(c.strikes > s0, "it swoops down and strikes at you (after %.0f s)" % t)
	# a flashlight in its eye only dazzles it a little
	await _sg_place(c, dir, 16.0, 7.0)
	var hold: Vector3 = c.global_position   # (held still there: circling, it would pass behind the trees)
	var bl0: int = c.blinks
	var dz0: int = c.dazzles
	me.flashlight_on = true
	me.battery = 100.0
	t = 0.0
	var lit_t := 0.0
	while t < 8.0 and c.blinks == bl0:
		c.global_position = hold
		pt._look_at(c.head_center())
		await game.get_tree().physics_frame
		t += 1.0 / 60.0
		if c.lit:
			lit_t += 1.0 / 60.0
	me.flashlight_on = false
	_check(c.blinks > bl0 and c.dazzles == dz0 and c.state != Creature.FLEE,
		"a flashlight in its big eye only dazzles it a little: it blinks (after %.1f s, lit %.1f s, %.0f m)" % [t, lit_t, me.eye_pos().distance_to(c.head_center())])
	# a searchlight dazzles it a lot: it veers off
	await _sg_place(c, dir, 22.0, 9.0)
	var sl := Node3D.new()
	sl.add_to_group("searchlight")
	game.add_child(sl)
	var from: Vector3 = me.eye_pos() + Vector3.UP * 0.5
	t = 0.0
	while t < 3.0 and c.dazzles == dz0:
		sl.global_transform = Transform3D(Basis.looking_at(c.head_center() - from, Vector3.UP), from)
		await game.get_tree().physics_frame
		t += 1.0 / 60.0
	sl.queue_free()
	var d0: float = c.global_position.distance_to(from)
	await _wait(2.0)
	_check(c.dazzles > dz0 and t < 1.5, "a searchlight in its eye dazzles it a lot, fast (%.1f s)" % t)
	_check(c.state == Creature.FLEE and c.global_position.distance_to(from) > d0 + 5.0, "and it screams and veers off (%.0f m, then %.0f m away)" % [d0, c.global_position.distance_to(from)])
	# Number 9's steam blast knocks it out of the sky
	await _wait(1.0)
	await _sg_place(c, dir, 12.0, 6.0)
	var hp_air: float = c.hp
	var caught: int = game.steam_blast(me.eye_pos(), (c.global_position + Vector3.UP * 1.3 - me.eye_pos()).normalized())
	await _wait(0.3)
	_check(caught >= 1 and c.sg_mode == "down" and c.downs > 0, "a steam blast knocks it out of the sky")
	t = 0.0
	while t < 4.0 and not c._sg_landed:
		await _wait(0.1)
		t += 0.1
	var gy: float = game.world.terrain.sample(c.global_position.x, c.global_position.z)
	_check(c._sg_landed and c.global_position.y - gy < 0.5 and c.hp < hp_air, "it falls to the ground and lies there stunned, hurt by the fall (%.0f)" % (hp_air - c.hp))
	# while it's down: a rifle shot in its big eye is a head shot
	await _head_shot(c)
	# it gets up and flies again
	t = 0.0
	while t < 14.0 and c.sg_mode == "down":
		await _wait(0.2)
		t += 0.2
	await _wait(2.5)
	up = c.global_position.y - game.world.terrain.sample(c.global_position.x, c.global_position.z)
	_check(c.sg_mode == "hunt" and up > 3.0, "after a few seconds it takes off again (%.0f s down)" % t)
	# asleep on its nest; the whistle wakes it
	await pt._clear_creatures()
	var nest: Vector3 = _ground(me.global_position + dir * 25.0) + Vector3.UP * 6.0
	var r = game.spawn_story_creature("snallygaster", nest, {"mode": "roost", "yaw": PI})
	await _wait(3.0)
	_check(r != null and r.sg_mode == "roost" and not r._airborne and r.global_position.distance_to(nest) < 0.05 and not r.boss_awake(),
		"on its nest it sleeps: it sits still, its eye shut")
	if r:
		game.blow_whistle(me.global_position)
		await _wait(3.0)
		_check(r.sg_mode == "hunt" and r._airborne and r.global_position.y > nest.y + 3.0, "Number 9's whistle wakes it: it screams back and takes off")
		# and it can be killed
		var bodies := game.creatures.size()
		game.request_hit(r.cid, 999999.0, false, Vector3.FORWARD)
		await _wait(0.6)
		_check(r.state == Creature.DEAD and game.creatures.size() == bodies, "it can be killed (and its body stays to be skinned)")
		await _wait(0.3)
		_check(game.hud.boss_now() == null, "and the boss bar goes away")


## Puts the flying Snallygaster `dist` m out and `h` m up, facing you, and lets it settle there a moment.
func _sg_place(c, dir: Vector3, dist: float, h: float) -> void:
	var at: Vector3 = _ground(me.global_position + dir * dist) + Vector3.UP * h
	c.global_position = at
	c.prev_pos = at
	c._sg_circle_start()
	c.st = -3.0   # (no swoop while the check runs)
	c._sg_dazzled_t = 0.0
	c._sg_lamp = 0.0
	c._sg_dazzle = 0.0
	await game.get_tree().physics_frame


## Holds `gun` (by its number key), loaded.
func _ready_gun(gun: String) -> void:
	if me.weapon_id != gun:
		await pt._press("slot_%d" % GameData.weapon_key(gun))
		await _wait(0.6)
	for i in range(50):
		if not me.reloading and me.mag > 0:
			break
		if not me.reloading:
			await pt._press("reload")
		await _wait(0.1)


## One scoped rifle shot into the downed Snallygaster's eye (it lies facing you).
func _head_shot(c) -> void:
	# it falls where it falls, and turns its head to you: with a tree or a rise in between, step round to a side you
	# can see its eye from (its head turns with you, so look again each time)
	var off: Vector3 = me.global_position - c.global_position
	off.y = 0.0
	off = off.limit_length(12.0)
	for k in range(14):
		if k > 0 and k < 13:
			await pt._walk_to(_ground(c.global_position + off.rotated(Vector3.UP, TAU * k / 13.0)))
		elif k == 13:   # (its head came down inside a rock or a trunk)
			c.global_position = _ground(pt._clear_spot(12.0))
			c.prev_pos = c.global_position
		var to: Vector3 = me.global_position - c.global_position
		c.yaw = atan2(to.x, to.z)
		c.rotation.y = c.yaw
		c.st = 0.0
		await _wait(0.25)
		if game.line_of_sight(me.eye_pos(), c.head_center()):
			if k > 0:
				print("PT   something stood between the robot and its eye: it stepped round (%d steps)" % k)
			break
	var body := float(GameData.WEAPONS["rifle"]["damage"]) * (1.0 + 0.12 * Profile.skill_rank("marksman"))
	var hp0: float = c.hp
	var h0: int = game.hud.head_shots
	var tries := 0
	# up to three shots (the scope sways, and the robot's aim isn't what's being tested): the one that hits counts
	while tries < 3 and c.hp >= hp0 and c.state != Creature.DEAD:
		tries += 1
		c.st = 0.0   # (it stays down while the robot lines up)
		await _ready_gun("rifle")
		await pt._aim(true)
		await _wait(0.9)
		pt._look_at(c.head_center())
		await _wait(0.1)
		pt._look_at(c.head_center())
		hp0 = c.hp
		var o0: Vector3 = me.camera.global_position
		var f0: Vector3 = -me.camera.global_basis.z
		var eye0: Vector3 = c.head_center()
		var ray := PhysicsRayQueryParameters3D.create(o0, o0 + f0 * 40.0, GameData.L_WORLD | GameData.L_CREATURE | GameData.L_DOOR)
		ray.collide_with_areas = true
		ray.exclude = [me.get_rid()]
		var meets := me.get_world_3d().direct_space_state.intersect_ray(ray)
		var shots0: int = me.shots_fired
		await pt._press("fire", 0.05)
		await _wait(0.8)
		if c.hp >= hp0:
			print("PT   eye shot %d missed: fired %s, scoped %s, aim %.2f m off its eye, %.1f m away, meets %s at %.1f m; it's %s, up %.1f, down for %.1f s, state %d, head layer %d, hp %.0f" % [tries, str(me.shots_fired > shots0), str(me.scoped),
				((eye0 - o0) - f0 * (eye0 - o0).dot(f0)).length(), o0.distance_to(eye0), str((meets["collider"] as Node).name) + " in " + str((meets["collider"] as Node).get_parent().name) if not meets.is_empty() else "nothing",
				o0.distance_to(meets["position"]) if not meets.is_empty() else -1.0, c.sg_mode, c.global_position.y - game.world.terrain.sample(c.global_position.x, c.global_position.z), c.st, c.state, c.head_hit.collision_layer if c.head_hit else -1, c.hp])
		await pt._aim(false)
	_check(game.hud.head_shots > h0 and hp0 - c.hp > body * 2.5, "a rifle shot in its big eye is a head shot (%.0f damage, a body shot is %.0f; shot %d, %.0f m)" % [hp0 - c.hp, body, tries, me.eye_pos().distance_to(c.head_center())])


## The Snallygaster after the train: it keeps pace with Number 9 as she rolls and goes for whoever rides the flatcar.
func _train() -> void:
	var w = game.world
	if w.flat_car == null or w.train_cars.size() < 4:
		pt._say("  (no train in this valley: the chase-the-train check skipped)")
		return
	await pt._clear_creatures()
	var back: Vector3 = me.global_position
	w.set_train_solid(false)
	me.board_train()
	await _wait(0.5)
	var flat: Vector3 = w.flat_to_world(Vector3.ZERO)
	var side: Vector3 = w.track_side(w.train_s)
	var c = game.spawn_story_creature("snallygaster", flat + side * 35.0, {"mode": "train"})
	if c == null:
		_check(false, "spawned the Snallygaster by the train")
		return
	var s0: float = w.train_s
	var far := 0.0
	var t := 0.0
	var st0: int = c.strikes
	while t < 16.0:
		await game.get_tree().physics_frame
		t += 1.0 / 60.0
		w.place_train(w.train_s + 4.4 / 60.0)
		if t > 6.0:
			far = maxf(far, c.global_position.distance_to(w.flat_to_world(Vector3.ZERO)))
	var moved: float = w.train_s - s0
	_check(c.sg_mode == "train" and c.target_id == me.peer_id and moved > 50.0 and far < 60.0,
		"after the train, it keeps pace with Number 9 (%.0f m along, never more than %.0f m from the flatcar) and goes for the riders" % [moved, far])
	_check(c.strikes > st0, "it swoops at whoever rides the flatcar (%d strikes)" % (c.strikes - st0))
	var deck: Vector3 = w.flat_to_world(Vector3(0, 2.0, 0))
	c.global_position = deck + w.track_side(w.train_s) * 10.0 + Vector3.UP * 4.0
	var caught: int = game.steam_blast(deck, (c.global_position + Vector3.UP * 1.3 - deck).normalized())
	await _wait(0.3)
	_check(caught >= 1 and c.sg_mode == "down", "the steam blast from the train knocks it down too")
	await pt._clear_creatures()
	w.place_train(w.park_s)
	me.leave_train()
	w.set_train_solid(true)
	await pt._walk_to(back)


# ------------------------------------------------------------ the knockers
func _knockers() -> void:
	await pt._clear_creatures()
	pt.godmode = false
	me.hp = me.max_hp
	var hp0 := me.hp
	var dir := _away_dir()
	var at: Vector3 = _ground(me.global_position + dir * 8.0)
	var toward: Vector3 = at + dir.cross(Vector3.UP) * 10.0
	var k0: int = game.cf2.knocks
	var n0 := game.creatures.size()
	game.knockers_show_way(at, toward)
	await _wait(1.3)
	_check(game.cf2.knocks - k0 == 3, "the knockers show the way: three knocks on the rock (%d)" % (game.cf2.knocks - k0))
	var kn: Array = game.cf2.knocker_nodes()
	var solid := 0
	if not kn.is_empty():
		for n in (kn[0] as Node).find_children("*", "CollisionObject3D", true, false):
			solid += 1
	_check(kn.size() == 1 and solid == 0 and game.creatures.size() == n0, "a glimpse of one at the edge of the light (only looks: not a creature, nothing to hit)")
	if not kn.is_empty():
		var k: Node3D = kn[0]
		var p0: Vector3 = k.global_position
		var d0: float = k.global_position.distance_to(me.global_position)
		await _wait(1.0)
		var arm: Node3D = (game.cf2._glimpses[0]["rig"]["arms"] as Array)[1] if not game.cf2._glimpses.is_empty() else null
		_check(arm != null and arm.rotation.x < -1.0, "it points the way")
		# shoot at it: the bullet goes right through, and nothing happens
		if me.weapon_id != "revolver":
			await pt._press("slot_%d" % GameData.weapon_key("revolver"))
			await _wait(0.6)
		for i in range(40):
			if not me.reloading and me.mag > 0:
				break
			if not me.reloading:
				await pt._press("reload")
			await _wait(0.1)
		pt._look_at(k.global_position + Vector3.UP * 0.6)
		var m0 := me.mag
		await pt._press("fire", 0.05)
		await _wait(0.4)
		_check(me.mag < m0 and is_instance_valid(k) and game.creatures.size() == n0, "shoot at it and nothing happens: the knockers can't be hurt")
		var closest := d0
		var nearer_toward := false
		for i in range(25):
			await _wait(0.1)
			if is_instance_valid(k):
				closest = minf(closest, k.global_position.distance_to(me.global_position))
				nearer_toward = nearer_toward or k.global_position.distance_to(toward) < p0.distance_to(toward) - 1.0
		_check(closest >= d0 - 0.5 and nearer_toward, "it never comes at you: it slips away the way it pointed")
	await _wait(2.0)
	_check(game.cf2.knocker_count() == 0 and game.cf2.knocks - k0 == 6, "and it's gone (six knocks in all: three, twice)")
	# fast knocking before a cave-in
	var k1: int = game.cf2.knocks
	game.knockers_warn(at)
	await _wait(5.0)   # (three bursts of seven: ~3.4 s, longer on a busy computer)
	# fast: some seven knocks in a row came within a second (a burst), wherever the bursts fell
	var n_warn: int = game.cf2.knocks - k1
	var times: Array = game.cf2.knock_times.slice(-mini(n_warn, game.cf2.knock_times.size()))
	var fast := false
	for i in range(times.size() - 6):
		fast = fast or float(times[i + 6]) - float(times[i]) < 1.0
	_check(n_warn >= 18 and fast, "before a cave-in they knock fast, again and again (%d knocks)" % (game.cf2.knocks - k1))
	_check(me.hp >= hp0 - 0.01 and not me.downed, "the knockers never hurt anyone")
	game.spawn_story_creature("knocker", at, {"toward": toward})
	await _wait(0.5)
	_check(game.cf2.knocker_count() == 1 and game.creatures.size() == n0, "spawn_story_creature('knocker') shows one the same way")
	pt.godmode = true
	await _wait(5.0)
