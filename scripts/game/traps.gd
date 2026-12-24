extends Node3D
## Steel traps (Milestone 2, "traps"). Buy one at Hank's (Pruitt Guns & Tackle) or make one at a workbench
## from two scrap metal. Press Y and it's set on the ground just in front of you. A monster or an animal that
## steps on it is caught: SNAP, it's hurt and can't walk for a few seconds (longer on Easy), so you can get
## away or line up a shot. It can still swing at anyone who walks right up. Look at a trap and tap E to pick
## it back up, sprung or not, and press Y to set it again. People never get caught.
##
## The host decides everything: setting (_set_req), catching (_physics_process), picking up (_take_req). Every
## computer builds the trap it's told about (_add), snaps it shut (_sprung) and takes it away (_remove). Traps
## are kept in the campaign save with the name of whoever set them (states / restore), and sent to a friend
## who joins late (send_to). Traps set in a chapter replay (a throwaway world) go back into their owners'
## packs when it ends, and a brand-new campaign gives back the ones in the old world (Net.reset_campaign).
## Never caught: the Mothman (flies), the wisp fairies (float), the Hidebehind (it slips away the moment it's
## hurt), the Hollow Witch and the Tailypo (quests a trap mustn't spoil), and squirrels (too light to set it
## off, so they don't use the traps up).

const MAX_EACH := 6            # traps one player can have set at once
const CATCH_R := 0.5           # how close to the trap's middle a foot has to come (plus the creature's size)
const NEVER := ["mothman", "fairy", "witch", "tailypo", "hidebehind", "snallygaster"]   # (+ Cryptid Forest 2's flying boss)
const LIGHT := 20.0            # anything lighter than this (hp in GameData.CREATURES) doesn't press the pan down
## How long a catch holds, by difficulty (the big ones, 300 hp and up, tear free sooner: x0.6)
const HOLD := {"easy": 8.0, "normal": 6.0, "hard": 4.5}
## How much the jaws hurt, by difficulty
const BITE := {"easy": 35.0, "normal": 30.0, "hard": 25.0}
const COL := Color(0.78, 0.82, 0.88)

var game
## id -> {"pos": Vector3, "yaw": float, "armed": bool, "by": name of whoever set it ("" = nobody known),
##        "held": cid or -1, "node": Node3D, "jaws": [Node3D, Node3D], "k": jaw angle 0 open .. 1 shut,
##        "shake": seconds of rattling left}
var traps := {}
var _next_id := 1
var _tick_t := 0.0
var _mat: StandardMaterial3D
var _mat_dark: StandardMaterial3D
var _mat_rust: StandardMaterial3D
var _demo_done := false
var _demo_c = null


func setup(g) -> void:
	game = g
	_mat = Mats.solid(Color(0.42, 0.43, 0.45), 0.42, 0.85)
	_mat_dark = Mats.solid(Color(0.16, 0.16, 0.17), 0.6, 0.7)
	_mat_rust = Mats.solid(Color(0.27, 0.18, 0.13), 0.85, 0.45)


## How many traps `who` (a player's name) has set.
func count_by(who: String) -> int:
	var n := 0
	for id in traps:
		if str(traps[id]["by"]) == who:
			n += 1
	return n


func _my_name() -> String:
	return Net.player_name(multiplayer.get_unique_id())


## The peer id of the player called `who` who's in the game now (0 if nobody is).
func _peer_named(who: String) -> int:
	if who == "":
		return 0
	for pid in game.players:
		if Net.player_name(int(pid)) == who:
			return int(pid)
	return 0


func _near_other(spot: Vector3, r: float) -> bool:
	for id in traps:
		var tp: Vector3 = traps[id]["pos"]
		if Vector2(spot.x - tp.x, spot.z - tp.z).length() < r and absf(spot.y - tp.y) < 2.0:
			return true
	return false


# ------------------------------------------------------------ setting a trap (the local player)
## Y (or Set in the pack): set a trap on the ground just in front of you.
func try_set(p) -> void:
	if p == null or p.downed:
		return
	if p.riding or (game.world.deep and game.world.deep.aboard()):
		game.hud.message("Not while you're riding: set a trap on solid ground.")
		return
	if Profile.count("trap") <= 0:
		game.hud.message("You have no steel traps. Hank sells them ($25), or make one at a workbench from 2 scrap metal.")
		return
	if count_by(_my_name()) >= MAX_EACH:
		game.hud.message("You already have %d traps set. Pick one up first (look at it and tap E)." % MAX_EACH)
		return
	var spot := spot_ahead(p)
	if spot == Vector3.INF:
		game.hud.message("There's no room for a trap there. Face open ground and try again.")
		return
	if spot.y < Terrain.WATER + 0.15 and game.world.near_water(spot):
		game.hud.message("Not in the water: the creek would wash it away.")
		return
	if _near_other(spot, 1.0):
		game.hud.message("There's a trap right there already.")
		return
	if not Profile.take_item("trap", 1):
		return
	Profile.save_profile()
	Sfx.play("trap_set", -2.0)
	_set_req.rpc_id(1, spot, p.yaw)
	game.hud.message("Trap set. A monster that steps on it can't walk for a few seconds. Look at it and tap E to pick it up.", COL, 6.0)


## A spot on the ground about a step and a half in front of `p` (nearer if something is in the way), or
## Vector3.INF if there's nowhere.
func spot_ahead(p) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var fwd := Vector3(-sin(p.yaw), 0.0, -cos(p.yaw))
	var base: Vector3 = p.global_position
	for dist in [1.4, 1.0, 0.6]:
		var at: Vector3 = base + fwd * float(dist)
		# nothing between you and there (a wall, a tree trunk)
		var q := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 0.6, at + Vector3.UP * 0.6, GameData.L_WORLD | GameData.L_DOOR)
		if not space.intersect_ray(q).is_empty():
			continue
		var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 1.6, GameData.L_WORLD)
		var hit := space.intersect_ray(down)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if n.y < 0.75:   # too steep (a rock face, a log's side)
			continue
		var gp: Vector3 = hit["position"]
		if absf(gp.y - base.y) > 1.1:   # (a step down a bank or up onto a rock: not there)
			continue
		return gp
	return Vector3.INF


@rpc("any_peer", "call_local", "reliable")
func _set_req(pos: Vector3, yaw: float) -> void:
	if not multiplayer.is_server():
		return
	var who: int = game._sender()
	var pl = game.players.get(who)
	var by := Net.player_name(who)
	if pl == null or count_by(by) >= MAX_EACH or (pl.global_position as Vector3).distance_to(pos) > 4.0 or _near_other(pos, 0.8):
		game._give.rpc_id(who, {"trap": 1}, "Back in your pack")
		return
	var id := _next_id
	_next_id += 1
	_add.rpc(id, pos, yaw, true, by)
	game.save_campaign()


@rpc("authority", "call_local", "reliable")
func _add(id: int, pos: Vector3, yaw: float, armed: bool, by: String, held: int = -1, shake: float = 0.0) -> void:
	if traps.has(id):
		return
	_next_id = maxi(_next_id, id + 1)
	var node := Node3D.new()
	add_child(node)
	node.global_position = pos
	node.rotation.y = yaw
	var jaws := _build(node)
	traps[id] = {"pos": pos, "yaw": yaw, "armed": armed, "by": by, "held": held, "node": node, "jaws": jaws,
		"k": 0.0 if armed else 1.0, "shake": shake}
	_pose(traps[id])


@rpc("authority", "call_local", "reliable")
func _remove(id: int) -> void:
	var tr: Dictionary = traps.get(id, {})
	if tr.is_empty():
		return
	(tr["node"] as Node3D).queue_free()
	traps.erase(id)


## A chapter replay is a throwaway world: whatever traps you set in it come back to your pack when it ends
## (each computer gives back its own player's).
func _exit_tree() -> void:
	if game and (bool(game.replay) or not on_this_map()):
		var mine := count_by(_my_name())
		if mine > 0:
			Profile.add_item("trap", mine)
			Profile.save_profile()


## False once the story has moved on to the other valley (Cryptid Forest 2: Hollow Creek <-> Cinder Gap): the
## traps set here aren't saved for the next world, and each player gets theirs back when this one closes.
func on_this_map() -> bool:
	return game == null or game.world == null or Story.map_of(int(game.chapter)) == str(game.world.map) or not Settings.part2


# ------------------------------------------------------------ picking one up
## What E does near a trap, for Player._scan: {} when there's none. `looking` = one you're looking at, up to
## a couple of steps away (it wins over the cabin door it guards); otherwise any trap right at your feet.
## Never through a wall.
func interact_at(pos: Vector3, eye: Vector3, look: Vector3, looking: bool, straight: float = 0.9) -> Dictionary:
	var best := -1
	var best_d := INF
	for id in traps:
		var tp: Vector3 = traps[id]["pos"]
		var d := Vector2(tp.x - pos.x, tp.z - pos.z).length()
		if absf(tp.y - pos.y) > 1.6:
			continue
		if looking:
			if d > 2.6 or look.dot((tp - eye).normalized()) < straight:
				continue
		elif d > 1.1:
			continue
		if d < best_d and _in_sight(eye, tp):
			best_d = d
			best = id
	if best < 0:
		return {}
	var tr: Dictionary = traps[best]
	if int(tr["held"]) >= 0:
		return {"key": "trapheld", "kind": "none", "text": "Something is caught in this trap! Stand back."}
	return {"key": "trap%d" % best, "kind": "trap", "id": best,
		"text": "E  Pick up the steel trap" + ("" if tr["armed"] else " (it snapped shut: pick it up, then press Y to set it again)")}


func _in_sight(eye: Vector3, tp: Vector3) -> bool:
	var to := tp + Vector3.UP * 0.12
	var q := PhysicsRayQueryParameters3D.create(eye, to, GameData.L_WORLD | GameData.L_DOOR)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(to) < 0.3


func request_take(id: int) -> void:
	_take_req.rpc_id(1, id)


@rpc("any_peer", "call_local", "reliable")
func _take_req(id: int) -> void:
	if not multiplayer.is_server():
		return
	var who: int = game._sender()
	var tr: Dictionary = traps.get(id, {})
	var pl = game.players.get(who)
	if tr.is_empty() or pl == null or int(tr["held"]) >= 0 or (pl.global_position as Vector3).distance_to(tr["pos"]) > 3.5:
		return
	_remove.rpc(id)
	game._give.rpc_id(who, {"trap": 1}, "Picked up")
	game.save_campaign()


# ------------------------------------------------------------ catching (host)
func _physics_process(delta: float) -> void:
	_animate(delta)
	if not multiplayer.is_server() or game == null or not game.started:
		return
	if not _demo_done and Settings.has_arg("trap-demo") and game.local_player:
		_demo()
	if _demo_c and is_instance_valid(_demo_c) and _demo_c.trapped_t > 0.0:
		_demo_c.trapped_t = 5.0   # (held for the screenshot)
	# every frame, so a deer or a wendigo running flat out can't skip over the pan between two looks
	for id in traps.keys():
		var tr: Dictionary = traps[id]
		if not tr["armed"]:
			continue
		for cid in game.creatures:
			var c: Creature = game.creatures[cid]
			if _can_catch(c, tr["pos"]):
				_catch(id, c)
				break
	_tick_t -= delta
	if _tick_t > 0.0:
		return
	_tick_t = 0.1
	for id in traps.keys():
		var tr: Dictionary = traps[id]
		if int(tr["held"]) < 0:
			continue
		var hc: Creature = game.creatures.get(int(tr["held"]))
		var tp: Vector3 = tr["pos"]
		if hc == null or hc.state == Creature.DEAD or hc.trapped_t <= 0.0 \
				or Vector2(hc.global_position.x - tp.x, hc.global_position.z - tp.z).length() > 1.6:
			if hc != null:
				hc.trapped_t = 0.0   # (it got out some other way: it's free)
			tr["held"] = -1
			_let_go.rpc(id)


func _can_catch(c: Creature, tp: Vector3) -> bool:
	if c.state == Creature.DEAD or c.flying or c._airborne or c.state == Creature.LEAP or c.trapped_t > 0.0:
		return false
	if NEVER.has(c.type) or c.group == "swarm" or float(c.cfg["hp"]) < LIGHT:
		return false
	var p := c.global_position
	if absf(p.y - tp.y) > 1.0:
		return false
	return Vector2(p.x - tp.x, p.z - tp.z).length() < CATCH_R + float(c.cfg["radius"]) * 0.6


func _catch(id: int, c: Creature) -> void:
	var tr: Dictionary = traps[id]
	var diff := str(game.diff_id)
	var hold := float(HOLD.get(diff, 6.0)) * (0.6 if c.max_hp >= 300.0 else 1.0)
	var bite := float(BITE.get(diff, 30.0))
	var pid := _peer_named(str(tr["by"]))   # whoever set it, if they're here now
	tr["armed"] = false
	tr["held"] = c.cid
	c.trapped_t = hold
	c.velocity = Vector3.ZERO
	_sprung.rpc(id, c.cid, hold, _foot_near(c, tr["pos"]))
	# A bite that kills counts as the owner's (XP, the bounty). Otherwise it goes down as from whoever the
	# creature is already after, so it doesn't lose track of them (and jump out at them all over again).
	c.take_hit(bite, pid if c.hp <= bite and pid > 0 else c.target_id, false)
	var cname := str(c.cfg["name"]).to_lower()
	if c.group == "prey":
		# a deer: just for whoever set it (no news for everyone every time)
		if pid > 0:
			game._announce.rpc_id(pid, "Your trap caught a %s!" % cname, COL, 5.0)
	else:
		var whose := ("%s's trap" % Net.player_name(pid)) if pid > 0 else "A trap"
		var then := "It can't charge for a few seconds. Get clear before it's free!" if c.type == "sheepsquatch" \
			else "It can't walk for a few seconds, but it can still swing at you up close."
		game.announce("SNAP! %s caught the %s! %s" % [whose, cname, then], COL, 7.0)
		if pid > 0:
			game._award.rpc_id(pid, 10, "Trapped the %s" % cname)


## Where the jaws close: under the caught one's nearest leg (not its belly), on the trap's own level.
func _foot_near(c: Creature, tp: Vector3) -> Vector3:
	var best := tp
	var bd := INF
	for l in c.rig.get("legs", []):
		if l is Node3D:
			var lp := (l as Node3D).global_position
			var d := Vector2(lp.x - tp.x, lp.z - tp.z).length()
			if d < bd and d < 1.2:
				bd = d
				best = Vector3(lp.x, tp.y, lp.z)
	return best


@rpc("authority", "call_local", "reliable")
func _sprung(id: int, cid: int, hold: float, foot: Vector3) -> void:
	var tr: Dictionary = traps.get(id, {})
	if tr.is_empty():
		return
	tr["armed"] = false
	tr["held"] = cid
	tr["shake"] = hold
	tr["pos"] = foot   # (dragged a little way to the leg it caught)
	(tr["node"] as Node3D).global_position = foot
	var pos: Vector3 = tr["pos"]
	Sfx.play_at("trap_snap", pos + Vector3.UP * 0.2, 6.0, randf_range(0.95, 1.05), 70.0)
	Mats.spark(self, pos + Vector3.UP * 0.12, Color(0.9, 0.9, 1.0), 6)
	var c: Creature = game.creatures.get(cid)
	if c and c.group != "swarm":
		Mats.bleed(self, pos + Vector3.UP * 0.15, Vector3.UP, c.blood_color(), 0.6)


@rpc("authority", "call_local", "reliable")
func _let_go(id: int) -> void:
	var tr: Dictionary = traps.get(id, {})
	if not tr.is_empty():
		_unjerk(int(tr["held"]))
		tr["held"] = -1
		tr["shake"] = 0.0


## The caught one stops yanking at its leg (its body back to normal).
func _unjerk(cid: int) -> void:
	var c: Creature = game.creatures.get(cid) if game else null
	if c and is_instance_valid(c) and c.model and c.state != Creature.DEAD:
		c.model.position.x = 0.0
		c.model.rotation.z = 0.0


# ------------------------------------------------------------ the save, and friends joining late
## [x, y, z, yaw, armed, name of whoever set it]
func states() -> Array:
	var out := []
	for id in traps:
		var tr: Dictionary = traps[id]
		var p: Vector3 = tr["pos"]
		out.append([p.x, p.y, p.z, float(tr["yaw"]), bool(tr["armed"]), str(tr["by"])])
	return out


## Host, at the start: the traps in the save.
func restore(list: Array) -> void:
	for e in list:
		if e is Array and (e as Array).size() >= 5:
			_add(_next_id, Vector3(float(e[0]), float(e[1]), float(e[2])), float(e[3]), bool(e[4]),
				str(e[5]) if (e as Array).size() > 5 else "")


## A friend who joins late: every trap, and what's caught in it right now.
func send_to(peer: int) -> void:
	for id in traps:
		var tr: Dictionary = traps[id]
		_add.rpc_id(peer, id, tr["pos"], tr["yaw"], tr["armed"], tr["by"], tr["held"], maxf(0.0, float(tr["shake"])))


## For the map: [position, something caught in it].
func map_points() -> Array:
	var out := []
	for id in traps:
		out.append([traps[id]["pos"], int(traps[id]["held"]) >= 0])
	return out


# ------------------------------------------------------------ the look
## A leg-hold trap, built in code: a flat steel base with a coiled spring at each end, two toothed jaws that
## lie open flat on the ground (and stand up shut when sprung), the round pan in the middle, and a short
## chain to a stake. Returns the two jaws (each turns on its hinge along the base).
func _build(root: Node3D) -> Array:
	Mats.box(root, Vector3(0.56, 0.018, 0.05), Vector3(0, 0.012, 0), _mat_dark)
	for sx in [-1.0, 1.0]:
		# the spring: a few flat loops at each end
		for k in range(3):
			Mats.cyl(root, 0.03, 0.03, 0.012, Vector3(sx * (0.22 + k * 0.022), 0.03, 0), _mat_rust, Vector3(PI * 0.5, 0, 0), 8)
	Mats.cyl(root, 0.065, 0.065, 0.012, Vector3(0, 0.03, 0), _mat_rust, Vector3.ZERO, 12)   # the pan
	Mats.cyl(root, 0.02, 0.02, 0.01, Vector3(0, 0.04, 0), _mat_dark, Vector3.ZERO, 8)
	# the chain and its stake, trailing off behind
	for k in range(5):
		Mats.box(root, Vector3(0.016, 0.012, 0.045), Vector3(0.02 * sin(k * 1.3), 0.01, 0.05 + k * 0.045), _mat_dark,
			Vector3(0, 0, (k % 2) * PI * 0.5))
	Mats.cyl(root, 0.012, 0.006, 0.16, Vector3(0.02, 0.06, 0.3), _mat_rust, Vector3(0.25, 0, 0), 6)
	var jaws := []
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		root.add_child(hinge)
		hinge.position = Vector3(0, 0.022, 0)
		# a half ring of steel (radius 0.17) with teeth along it, standing up from the hinge line
		var n := 8
		var r := 0.17
		for i in range(n):
			var a0 := PI * float(i) / n
			var a1 := PI * float(i + 1) / n
			var p0 := Vector3(cos(a0) * r, sin(a0) * r, 0)
			var p1 := Vector3(cos(a1) * r, sin(a1) * r, 0)
			var mid := (p0 + p1) * 0.5
			var seg := Mats.cyl(hinge, 0.009, 0.009, p0.distance_to(p1) + 0.006, mid, _mat, Vector3.ZERO, 6)
			seg.rotation = Vector3(0, 0, (a0 + a1) * 0.5)   # along the arc
			if i > 0 and i < n - 1:
				var tooth := Mats.box(hinge, Vector3(0.012, 0.03, 0.01), mid - mid.normalized() * 0.018, _mat,
					Vector3(0, 0, (a0 + a1) * 0.5 - PI * 0.5))
				tooth.position.z = side * 0.004
		hinge.set_meta("side", side)
		jaws.append(hinge)
	return jaws


## Turn the jaws: open (k = 0) they lie flat on either side of the pan; shut (k = 1) they stand together.
func _pose(tr: Dictionary) -> void:
	var k: float = tr["k"]
	for j in tr["jaws"]:
		var hj: Node3D = j
		var side: float = hj.get_meta("side")
		hj.rotation.x = side * (PI * 0.5) * (1.0 - k)


func _animate(delta: float) -> void:
	for id in traps:
		var tr: Dictionary = traps[id]
		var want := 0.0 if tr["armed"] else 1.0
		if absf(float(tr["k"]) - want) > 0.001:
			# snapping shut is instant (a blur), opening again is a slow pull on the springs
			tr["k"] = want if want > tr["k"] else move_toward(float(tr["k"]), want, delta * 3.0)
			_pose(tr)
		var node: Node3D = tr["node"]
		if float(tr["shake"]) > 0.0:
			tr["shake"] = float(tr["shake"]) - delta
			# the caught leg pulling: the trap rattles and drags on its chain, and the body yanks against it
			var ms := Time.get_ticks_msec() * 0.001
			var s := sin(ms * 45.0) * 0.06
			node.rotation = Vector3(s * 0.5, float(tr["yaw"]) + s, s * 0.4)
			if randf() < delta * 2.5:
				Sfx.play_at("chain", (tr["pos"] as Vector3) + Vector3.UP * 0.1, -2.0, randf_range(0.85, 1.15), 35.0)
			var c: Creature = game.creatures.get(int(tr["held"])) if game else null
			if c and is_instance_valid(c) and c.model and c.state != Creature.DEAD:
				var yank := maxf(0.0, sin(ms * 7.0)) * maxf(0.0, sin(ms * 2.3 + float(id)))
				c.model.position.x = sin(ms * 31.0) * 0.06 * yank
				c.model.rotation.z = sin(ms * 23.0) * 0.07 * yank
			if float(tr["shake"]) <= 0.0:
				_unjerk(int(tr["held"]))
		elif node.rotation.x != 0.0 or node.rotation.z != 0.0:
			node.rotation = Vector3(0, float(tr["yaw"]), 0)


## --trap-demo (screenshots): an open trap and a sprung one on the ground just in front of you, looking down.
## --trap-demo=bear: that creature caught in a trap a few steps ahead (held there for the picture).
func _demo() -> void:
	_demo_done = true
	var p = game.local_player
	var fwd := Vector3(-sin(p.yaw), 0.0, -cos(p.yaw))
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var kind := Settings.arg("trap-demo")
	if GameData.CREATURES.has(kind):
		var q: Vector3 = p.global_position + fwd * 4.0
		q.y = game.world.ground_y(q)
		_add(_next_id, q, p.yaw + 0.5, true, "")
		_demo_c = game.spawn_creature(kind, q + side * 2.0)
		if _demo_c:
			_demo_c.global_position = q + Vector3.UP * 0.1
		p.pitch = -0.22
		return
	var at := [p.global_position + fwd * 1.5 - side * 0.35, p.global_position + fwd * 1.9 + side * 0.45]
	for i in range(2):
		var q: Vector3 = at[i]
		q.y = game.world.ground_y(q)
		_add(_next_id, q, p.yaw + 0.4 * (i * 2 - 1), i == 0, "")
	p.pitch = -0.62
