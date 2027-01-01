extends Node
## Cryptid Forest 2's new monsters: everything that isn't one Creature's own brain (that's cf2_creature.gd).
## A child of Game named "CF2Monsters" on every computer (so its RPCs line up); game.cf2 points to it, and
## game.gd's short wrappers (spawn_story_creature, rawhead_scare, steam_blast, knockers_show_way...) call it.
## Host-authoritative: anyone may call the APIs, a client's call is sent to the host, and the host tells
## everyone what happens.
##
##   The Sheepsquatch  - in Part 2 it roams at night when the map is Cinder Gap (sheep_gate), one at a time,
##                       with a tuft of its wool on a barbed-wire post nearby; it leaves at dawn. The story can
##                       spawn one any time.
##   The Rawhead       - never a fight: rawhead_scare() shows two glowing eyes just above still water and a low
##                       gurgle, then a huge splash and it's gone. On Easy it only rocks the boat; on Normal and
##                       Hard the wave also knocks the people on the boat over (a little damage).
##   The Snallygaster  - spawned by the story (hunting, asleep on its nest, or after the train). steam_blast()
##                       knocks it out of the sky; a searchlight (searchlight_on) dazzles it.
##   The knockers      - friends, never creatures: three knocks to show the way (knockers_show_way, with a glimpse
##                       of one pointing), fast knocking before a cave-in (knockers_warn). Nothing can hurt them.

signal rawhead_done(id: int)                 # everyone: the Rawhead scare `id` is over (it's gone)
signal boat_rock(strength: float, at: Vector3)   # everyone: the Rawhead's splash rocks the boat (0.4 no boat .. 1.0)
signal snallygaster_dazzled(cid: int)        # host: a searchlight drove it off
signal snallygaster_down(cid: int)           # host: a steam blast knocked it out of the sky
signal monster_killed(kind: String, cid: int)   # host: a Sheepsquatch or the Snallygaster was stopped

const CREATURE := preload("res://scripts/game/cf2_creature.gd")
const BEASTS := preload("res://scripts/game/cf2_beasts.gd")
const KINDS := ["sheepsquatch", "snallygaster"]   # the kinds cf2_creature.gd runs
const RAWHEAD_EYES := {"easy": 3.6, "normal": 3.0, "hard": 2.5}   # seconds the eyes show before the splash
const RAWHEAD_WAVE := {"easy": 0.0, "normal": 6.0, "hard": 12.0}  # the wave's damage to people on the boat
const WAVE_R := 10.0          # how far round the splash the wave reaches people on the boat
const STEAM_RANGE := 24.0     # how far a steam blast reaches a Snallygaster (12 m for anything else)
const SEARCH_RANGE := 95.0    # how far a searchlight dazzles

var game: Game
var knocks := 0               # knocks heard on this computer (the robot counts them)
var knock_times: Array = []   # game.now of the last few knocks
var _rh := {}                 # Rawhead scares: id -> {node, rig, pos, phase, t}
var _rh_next := 1
var _glimpses: Array = []     # knockers in view: {node, rig, pos, toward, t}
var _wool := {}               # wool clues: id -> node
var _wool_next := 1
var _wool_of := {}            # (host) Sheepsquatch cid -> its wool clue's id
var beams: Array = []         # (host) searchlight beams from shine_searchlight: {from, dir, until}
var _natural := {}            # (host) cids of Sheepsquatches that came by themselves (they leave at dawn)
var _t_tick := 3.0
var _down_t := 0.0            # this computer's player: knocked over by the Rawhead's wave, getting up
var _told := {}


func setup(g: Game) -> void:
	game = g


## The Creature for a kind: the new monsters get cf2_creature.gd, everything else plain Creature.
static func new_creature(kind: String) -> Creature:
	return CREATURE.new() if KINDS.has(kind) else Creature.new()


## Whether the Sheepsquatch may come by itself: only in Cryptid Forest 2, only on the Cinder Gap map, and only
## at night. (World.map arrives with Cinder Gap; until then nothing spawns.)
static func sheep_gate(part2: bool, map: String, night: bool) -> bool:
	return part2 and map == "cinder" and night


func sheep_may_spawn() -> bool:
	return sheep_gate(Settings.part2, str(game.world.get("map")), game.daylight < 0.35)


# ============================================================ the story's API
## Host: put one of the new monsters at `pos` and return it (the Creature, or for "rawhead"/"knocker" the
## scare's id). opts:
##   "snallygaster": "mode" = "hunt" (default: in the air above pos, after the nearest person), "roost" (asleep
##                   exactly at pos, facing "yaw"; "then" = "hunt" or "train" once awake) or "train" (after
##                   the riders on Number 9's flatcar)
##   "rawhead":      "rock_boat" (bool)
##   "knocker":      "toward" (Vector3: where it points), "glimpse" (bool, default true)
func spawn_story_creature(kind: String, pos: Vector3, opts: Dictionary = {}) -> Variant:
	if not multiplayer.is_server():
		push_warning("spawn_story_creature is for the host")
		return null
	match kind:
		"sheepsquatch":
			return game.spawn_creature(kind, pos)
		"snallygaster":
			var c = game.spawn_creature(kind, pos)
			if c == null:
				return null
			var mode := str(opts.get("mode", "hunt"))
			if mode == "roost":
				c.roost(pos, float(opts.get("yaw", 0.0)), str(opts.get("then", "hunt")))
			else:
				c.global_position = Vector3(pos.x, maxf(pos.y, game.world.ground_y(pos) + 14.0), pos.z)
				if mode == "train":
					c.chase_train(true)
			return c
		"rawhead":
			return rawhead_scare(pos, bool(opts.get("rock_boat", false)))
		"knocker", "knockers":
			knockers_show_way(pos, opts.get("toward", pos + Vector3(0, 0, 6)), bool(opts.get("glimpse", true)))
			return 0
	push_warning("spawn_story_creature: unknown kind " + kind)
	return null


## Host: Number 9's whistle at `pos`. Everyone hears it; a Snallygaster asleep on its nest within 800 m wakes
## and screams back (and one already flying answers).
func blow_whistle(pos: Vector3) -> void:
	if not multiplayer.is_server():
		_whistle_req.rpc_id(1, pos)
		return
	_whistle_fx.rpc(pos)
	for cid in game.creatures.keys():
		var c = game.creatures[cid]
		if c.type != "snallygaster" or c.state == Creature.DEAD or c.global_position.distance_to(pos) > 800.0:
			continue
		if c.sg_mode == "roost":
			c.wake(pos)
		else:
			game.creature_event(c.cid, "scream", null)


@rpc("any_peer", "call_remote", "reliable")
func _whistle_req(pos: Vector3) -> void:
	if multiplayer.is_server():
		blow_whistle(pos)


@rpc("authority", "call_local", "reliable")
func _whistle_fx(pos: Vector3) -> void:
	Sfx.play_at("whistle", pos, 8.0, 1.0, 600.0)


# ------------------------------------------------------------ Number 9's steam blast
## Steam blown from `from` along `dir` (the train calls it). A Snallygaster in the cloud (24 m, a wide cone)
## is knocked out of the sky; other monsters in it (12 m) are blown back and run. Nobody else is hurt.
## Returns how many it caught (host; 0 on a client, whose call goes to the host).
func steam_blast(from: Vector3, dir: Vector3) -> int:
	if not multiplayer.is_server():
		_steam_req.rpc_id(1, from, dir)
		return 0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	_steam_fx.rpc(from, dir)
	var caught := 0
	for cid in game.creatures.keys():
		var c = game.creatures.get(cid)
		if c == null or c.state == Creature.DEAD or c.group == "prey":
			continue
		var mid: Vector3 = c.global_position + Vector3.UP * float(c.cfg["height"]) * 0.5
		var to: Vector3 = mid - from
		var d := to.length()
		var reach := STEAM_RANGE if c.type == "snallygaster" else 12.0
		if d > reach or (d > 3.5 and to.normalized().dot(dir) < 0.55):
			continue
		caught += 1
		if c.type == "snallygaster":
			c.steam_hit(from, dir)
		else:
			var push := Vector3(dir.x, 0.0, dir.z).normalized() * 8.0
			c.velocity += push + Vector3(0, 3.0, 0)
			c.stagger_t = 0.8
			c._start_flee(from, 3.0)
	return caught


@rpc("any_peer", "call_remote", "reliable")
func _steam_req(from: Vector3, dir: Vector3) -> void:
	if multiplayer.is_server():
		steam_blast(from, dir)


@rpc("authority", "call_local", "reliable")
func _steam_fx(from: Vector3, dir: Vector3) -> void:
	Sfx.play_at("cf2_steam", from, 10.0, randf_range(0.95, 1.05), 160.0)
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.emitting = true
	e.amount = 90
	e.lifetime = 1.8
	e.explosiveness = 0.7
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 1.2)
	q.material = Mats.particle_mat(false)
	e.mesh = q
	e.direction = Vector3.FORWARD
	e.spread = 22.0
	e.initial_velocity_min = 9.0
	e.initial_velocity_max = 18.0
	e.damping_min = 4.0
	e.damping_max = 7.0
	e.gravity = Vector3(0, 1.5, 0)
	e.color = Color(0.94, 0.95, 0.97, 0.55)
	game.add_child(e)
	e.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT), from)
	var tw := e.create_tween()
	tw.tween_interval(3.0)
	tw.tween_callback(e.queue_free)


# ------------------------------------------------------------ searchlights
## Shine a searchlight from `from` along `dir` for `secs` (for a searchlight that isn't a node in the
## "searchlight" group: call it every frame or so while it's on).
func shine_searchlight(from: Vector3, dir: Vector3, secs: float = 0.3) -> void:
	if not multiplayer.is_server():
		_beam_req.rpc_id(1, from, dir, secs)
		return
	beams.append({"from": from, "dir": dir.normalized(), "until": game.now + secs})


@rpc("any_peer", "call_remote", "unreliable")
func _beam_req(from: Vector3, dir: Vector3, secs: float) -> void:
	if multiplayer.is_server():
		shine_searchlight(from, dir, secs)


## Is a searchlight shining on `eye` (a Snallygaster's)? Where from, or Vector3.INF. A searchlight is any
## Node3D in the Godot group "searchlight" (its beam is its -Z, like a SpotLight3D; it's off while hidden, a
## Light3D with no energy, or with meta "on" = false), a player with meta "searchlight" = true (along their
## view), or a beam from shine_searchlight. Within SEARCH_RANGE, about 15 degrees off the beam, nothing in the way.
func searchlight_on(eye: Vector3) -> Vector3:
	for n in get_tree().get_nodes_in_group("searchlight"):
		if not (n is Node3D) or not (n as Node3D).is_visible_in_tree() or not bool(n.get_meta("on", true)):
			continue
		if n is Light3D and (n as Light3D).light_energy < 0.05:
			continue
		var xf := (n as Node3D).global_transform
		if _beam_hits(xf.origin, -xf.basis.z.normalized(), eye):
			return xf.origin
	for b in beams:
		if _beam_hits(b["from"], b["dir"], eye):
			return b["from"]
	for id in game.players:
		var p: Player = game.players[id]
		if p.alive() and (bool(p.get_meta("searchlight", false)) or (p.has_method("searchlight_hits") and p.searchlight_hits(eye) > 0.0)) \
				and _beam_hits(p.eye_pos(), p.look_dir(), eye):
			return p.eye_pos()
	return Vector3.INF


func _beam_hits(from: Vector3, dir: Vector3, eye: Vector3) -> bool:
	var to := eye - from
	var d := to.length()
	if d > SEARCH_RANGE or d < 0.2 or dir.dot(to / d) < 0.965:
		return false
	return game.line_of_sight(from, eye)


# ------------------------------------------------------------ the Rawhead
## The Rawhead rises in still water at `pos` (a point on the water's surface): two glowing eyes just above the
## water at the edge of the light, a low gurgle, then a few seconds later (RAWHEAD_EYES) a huge splash, and
## it's gone. Never a fight, nothing to shoot. `rock_boat`: there's a boat here: the splash rocks it
## (boat_rock), and on Normal and Hard its wave knocks the people within WAVE_R over for a moment (a little
## damage; none on Easy, where it only rocks the boat). Without a boat it's just the eyes and the splash.
## Returns the scare's id; rawhead_done(id) fires on every computer when it's over (host: 0 from a client).
func rawhead_scare(pos: Vector3, rock_boat: bool) -> int:
	if not multiplayer.is_server():
		_rh_req.rpc_id(1, pos, rock_boat)
		return 0
	var id := _rh_next
	_rh_next += 1
	var secs := float(RAWHEAD_EYES.get(game.diff_id, 3.0))
	_rh_eyes.rpc(id, pos)
	get_tree().create_timer(secs, false).timeout.connect(func() -> void: _rh_splash_host(id, pos, rock_boat))
	return id


## Where scare `id` is up to on this computer: "eyes", "splash", "gone" (over) or "" (never seen).
func rawhead_phase(id: int) -> String:
	return str((_rh.get(id, {}) as Dictionary).get("phase", ""))


@rpc("any_peer", "call_remote", "reliable")
func _rh_req(pos: Vector3, rock_boat: bool) -> void:
	if multiplayer.is_server():
		rawhead_scare(pos, rock_boat)


func _rh_splash_host(id: int, pos: Vector3, rock_boat: bool) -> void:
	_rh_splash.rpc(id, pos, rock_boat)
	var dmg := float(RAWHEAD_WAVE.get(game.diff_id, 6.0))
	if rock_boat and dmg > 0.0:
		for pid in game.players:
			var p: Player = game.players[pid]
			var flat := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
			if p.alive() and flat < WAVE_R and absf(p.global_position.y - pos.y) < 6.0:
				_rh_wave.rpc_id(int(pid), pos, dmg)
	get_tree().create_timer(1.8, false).timeout.connect(func() -> void: _rh_end.rpc(id))


@rpc("authority", "call_local", "reliable")
func _rh_eyes(id: int, pos: Vector3) -> void:
	var rig := BEASTS.rawhead_eyes()
	var node: Node3D = rig["root"]
	node.name = "Rawhead%d" % id
	game.add_child(node)
	node.global_position = pos + Vector3(0, 0.08, 0)
	node.scale = Vector3.ONE * 0.01
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector3.ONE, 1.2).set_trans(Tween.TRANS_SINE)   # rising slowly out of the water
	_rh[id] = {"node": node, "rig": rig, "pos": pos, "phase": "eyes", "t": 0.0, "ring": 0.2}
	Sfx.play_at("cf2_gurgle", pos, 2.0, randf_range(0.85, 0.95), 45.0)
	_ripple(pos, 2.5, 1.6)
	tell_near(pos, 40.0, "rh_eyes", "Two glowing eyes, just above the water... Something big lives down there.", Color(0.8, 1.0, 0.6))


@rpc("authority", "call_local", "reliable")
func _rh_splash(id: int, pos: Vector3, rock_boat: bool) -> void:
	var r: Dictionary = _rh.get(id, {})
	if r.is_empty():
		return
	r["phase"] = "splash"
	r["t"] = 0.0
	var node: Node3D = r["node"]
	for e in (r["rig"]["lids"] as Array):
		(e as Node3D).visible = false
	(r["rig"]["light"] as OmniLight3D).visible = false
	# a glimpse of a huge dark back rolling under, then nothing
	var tw := node.create_tween()
	tw.tween_property(node, "position:y", node.position.y + 0.7, 0.25).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(node, "rotation:x", 0.9, 0.6)
	tw.tween_property(node, "position:y", node.position.y - 2.5, 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void: node.visible = false)
	_splash_fx(pos)
	_ripple(pos, 7.0, 1.6)
	Sfx.play_at("cf2_splash", pos, 10.0, randf_range(0.9, 1.0), 120.0)
	var strength := 1.0 if rock_boat else 0.4
	var lp: Player = game.local_player
	if lp:
		var d := lp.global_position.distance_to(pos)
		if d < 18.0:
			lp.shake = minf(1.0, lp.shake + strength * 0.8 * (1.0 - d / 18.0) + 0.2)
	boat_rock.emit(strength, pos)


@rpc("authority", "call_local", "reliable")
func _rh_end(id: int) -> void:
	var r: Dictionary = _rh.get(id, {})
	if not r.is_empty():
		r["phase"] = "gone"
		if is_instance_valid(r["node"]):
			(r["node"] as Node3D).queue_free()
		r.erase("node")
		r.erase("rig")
	rawhead_done.emit(id)


## Sent to one player: the Rawhead's wave knocked them over (Normal and Hard only). A little damage, a
## shove away from the splash, and a moment on the deck before they're up again.
@rpc("authority", "call_local", "reliable")
func _rh_wave(from: Vector3, dmg: float) -> void:
	var lp: Player = game.local_player
	if lp == null or not lp.alive():
		return
	lp.take_damage(dmg, from, 5.0)
	_down_t = 1.4
	lp.shake = 1.0
	game.hud.message("Whoa! The big wave knocked you over!", Color(0.75, 0.9, 1.0), 4.0)


## Is this computer's player still knocked over by the Rawhead's wave? (seconds left)
func knocked_down() -> float:
	return _down_t


func _splash_fx(pos: Vector3) -> void:
	for k in range(2):
		var e := CPUParticles3D.new()
		e.one_shot = true
		e.emitting = true
		e.amount = 140 if k == 0 else 80
		e.lifetime = 1.7
		e.explosiveness = 0.85
		var q := QuadMesh.new()
		q.size = Vector2(0.28, 0.28) if k == 0 else Vector2(0.4, 0.4)
		q.material = Mats.particle_mat(false)
		e.mesh = q
		e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		e.emission_sphere_radius = 0.8
		e.direction = Vector3.UP
		e.spread = 22.0 if k == 0 else 75.0
		e.initial_velocity_min = 6.0 if k == 0 else 3.0
		e.initial_velocity_max = 12.0 if k == 0 else 6.0
		e.gravity = Vector3(0, -9.8, 0)
		e.color = Color(0.78, 0.86, 0.95, 0.75)
		game.add_child(e)
		e.global_position = pos
		var tw := e.create_tween()
		tw.tween_interval(2.4)
		tw.tween_callback(e.queue_free)


## A ring of ripples spreading out over the water from `pos` to `r` metres in `secs`.
func _ripple(pos: Vector3, r: float, secs: float) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 4
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.92, 1.0, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.03, 0)
	mi.scale = Vector3(0.3, 0.05, 0.3)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(r, 0.05, r), secs)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, secs)
	tw.tween_callback(mi.queue_free)


# ------------------------------------------------------------ the knockers
## Three knocks on the rock from `pos`, twice over: the knockers showing the way. With `glimpse`, one of them
## shows at the edge of the light there for a moment: it turns, points toward `toward`, and slips away.
func knockers_show_way(pos: Vector3, toward: Vector3, glimpse: bool = true) -> void:
	if not multiplayer.is_server():
		_kn_req.rpc_id(1, false, pos, toward, glimpse)
		return
	_kn_way.rpc(pos, toward, glimpse)


## Fast, urgent knocking from `pos`: the knockers' warning that the roof is about to come down.
func knockers_warn(pos: Vector3) -> void:
	if not multiplayer.is_server():
		_kn_req.rpc_id(1, true, pos, pos, false)
		return
	_kn_warn.rpc(pos)


## How many knockers are showing on this computer right now.
func knocker_count() -> int:
	return _glimpses.size()


func knocker_nodes() -> Array:
	return _glimpses.map(func(g: Dictionary) -> Node3D: return g["node"])


@rpc("any_peer", "call_remote", "reliable")
func _kn_req(warn: bool, pos: Vector3, toward: Vector3, glimpse: bool) -> void:
	if not multiplayer.is_server():
		return
	if warn:
		knockers_warn(pos)
	else:
		knockers_show_way(pos, toward, glimpse)


func _knock(pos: Vector3, vol: float) -> void:
	Sfx.play_at("knock", pos, vol, randf_range(0.94, 1.06), 80.0)
	knocks += 1
	knock_times.append(game.now)
	if knock_times.size() > 40:
		knock_times.pop_front()


@rpc("authority", "call_local", "reliable")
func _kn_way(pos: Vector3, toward: Vector3, glimpse: bool) -> void:
	tell_near(pos, 35.0, "kn_way%d" % int(game.now / 20.0), "Knock... knock... knock. The knockers are showing you the way!", Color(1.0, 0.88, 0.6))
	if glimpse:
		_glimpse(pos, toward)
	for set_i in range(2):
		for k in range(3):
			_knock(pos, 6.0)
			Mats.dust(game, pos + Vector3.UP * 0.6, Vector3(0.15, 0.1, 0.15))
			await get_tree().create_timer(0.38, false).timeout
		await get_tree().create_timer(1.1, false).timeout


@rpc("authority", "call_local", "reliable")
func _kn_warn(pos: Vector3) -> void:
	var lp: Player = game.local_player
	if lp and lp.global_position.distance_to(pos) < 40.0:
		game.hud.message("Fast knocking! The knockers are warning you: the roof is coming down. Get out, quick!", Color(1.0, 0.7, 0.4), 6.0)
	for burst in range(3):
		Mats.dust(game, pos + Vector3.UP * 3.0, Vector3(3.0, 0.4, 3.0))
		if lp and lp.global_position.distance_to(pos) < 25.0:
			lp.shake = minf(1.0, lp.shake + 0.3)
		for k in range(7):
			_knock(pos, 9.0)
			await get_tree().create_timer(0.09, false).timeout
		await get_tree().create_timer(0.5, false).timeout


## A knocker at `pos`, at the edge of the light: it looks at you, turns and points toward `toward`, then
## walks off that way and is gone. Only looks: no body to bump or shoot, nothing hunts it.
func _glimpse(pos: Vector3, toward: Vector3) -> void:
	var rig := BEASTS.knocker(randi() % 3)
	var node: Node3D = rig["root"]
	node.name = "Knocker"
	game.add_child(node)
	node.global_position = pos
	node.scale = Vector3.ONE * 0.6
	var lp: Player = game.local_player
	if lp:
		var to := lp.global_position - pos
		node.rotation.y = atan2(to.x, to.z)
	_glimpses.append({"node": node, "rig": rig, "pos": pos, "toward": toward, "t": 0.0, "phase": 0.0})


func _glimpse_tick(g: Dictionary, delta: float) -> bool:
	var node: Node3D = g["node"]
	if not is_instance_valid(node):
		return false
	g["t"] = float(g["t"]) + delta
	var t := float(g["t"])
	var rig: Dictionary = g["rig"]
	var to: Vector3 = g["toward"] - node.global_position
	var away_yaw := atan2(to.x, to.z) if Vector2(to.x, to.z).length() > 0.2 else node.rotation.y
	var speed := 0.0
	node.scale = node.scale.lerp(Vector3.ONE, 1.0 - exp(-6.0 * delta))
	if t > 0.9:   # turns to the way out...
		node.rotation.y = lerp_angle(node.rotation.y, away_yaw, 1.0 - exp(-5.0 * delta))
	if t > 3.0:   # ...and trots off into the dark
		speed = 1.6
		var dir := Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
		node.global_position += dir * speed * delta
		node.global_position.y = game.world.ground_y(node.global_position) if not World.is_deep(node.global_position) else node.global_position.y
	g["phase"] = float(g["phase"]) + speed * delta * 7.0
	Models.animate_creature(rig, float(g["phase"]), speed, game.now, 0)
	if t > 1.3 and t < 3.0:   # pointing the way
		var arms: Array = rig["arms"]
		(arms[1] as Node3D).rotation.x = -1.45
		(arms[1] as Node3D).rotation.z = 0.1
	if t > 4.6:
		Mats.dust(game, node.global_position + Vector3.UP * 0.4, Vector3(0.3, 0.3, 0.3))
		node.queue_free()
		return false
	return true


# ------------------------------------------------------------ the wool on the barbed wire
## Build the wool-on-barbed-wire clue under `parent` at `pos` (local to the parent), turned `yaw`. Only on
## this computer (for a scene every computer builds itself). See place_wool_clue for one everyone sees.
func wool_clue(parent: Node3D, pos: Vector3, yaw: float) -> Node3D:
	var n := BEASTS.wool_fence(parent)
	n.position = pos
	n.rotation.y = yaw
	return n


## Host: a wool clue on the ground at `pos` that every computer shows. Returns its id (for remove_wool_clue).
func place_wool_clue(pos: Vector3, yaw: float) -> int:
	if not multiplayer.is_server():
		return 0
	var id := _wool_next
	_wool_next += 1
	pos.y = game.world.ground_y(pos)
	_wool_add.rpc(id, pos, yaw)
	return id


func remove_wool_clue(id: int) -> void:
	if multiplayer.is_server():
		_wool_del.rpc(id)


func wool_count() -> int:
	return _wool.size()


@rpc("authority", "call_local", "reliable")
func _wool_add(id: int, pos: Vector3, yaw: float) -> void:
	if _wool.has(id):
		return
	var n := BEASTS.wool_fence(game)
	n.global_position = pos
	n.rotation.y = yaw
	_wool[id] = n


@rpc("authority", "call_local", "reliable")
func _wool_del(id: int) -> void:
	var n = _wool.get(id)
	_wool.erase(id)
	if n and is_instance_valid(n):
		(n as Node3D).queue_free()


# ============================================================ every frame
func _process(delta: float) -> void:
	if game == null:
		return
	# the Rawhead's eyes watch you, blink now and then, and the water rings round them
	for id in _rh:
		var r: Dictionary = _rh[id]
		if r.get("phase") != "eyes" or not r.has("node"):
			continue
		var node: Node3D = r["node"]
		r["t"] = float(r["t"]) + delta
		var lp: Player = game.local_player
		if lp:
			var to := lp.global_position - node.global_position
			node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), 1.0 - exp(-2.0 * delta))
		var blink := fmod(float(r["t"]), 2.3) > 2.15
		for e in (r["rig"]["lids"] as Array):
			(e as Node3D).scale.y = 0.1 if blink else 0.7
		r["ring"] = float(r["ring"]) - delta
		if float(r["ring"]) <= 0.0:
			r["ring"] = 0.9
			_ripple(r["pos"], 2.2, 1.5)
	var keep: Array = []
	for g in _glimpses:
		if _glimpse_tick(g, delta):
			keep.append(g)
	_glimpses = keep
	# knocked over by the Rawhead's wave: on the deck a moment, the view tipped over
	if _down_t > 0.0:
		_down_t -= delta
		var lp: Player = game.local_player
		if lp and lp.camera:
			lp.camera.rotation.z = 0.45 * clampf(_down_t / 0.6, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if game == null:
		return
	if _down_t > 0.0 and game.local_player:
		game.local_player.move_vel = Vector3.ZERO   # (it can't walk off while it's getting up)
	if not multiplayer.is_server() or not game.started:
		return
	beams = beams.filter(func(b: Dictionary) -> bool: return float(b["until"]) > game.now)
	_t_tick -= delta
	if _t_tick <= 0.0:
		_t_tick = 3.0
		_sheep_tick()


## Host, every few seconds: the Sheepsquatches that came by themselves leave at dawn; in Part 2 on the Cinder
## Gap map at night (sheep_gate) one may come, with a tuft of its wool on a barbed-wire post between it and you.
func _sheep_tick() -> void:
	var night := game.daylight < 0.35
	for cid in _natural.keys():
		var c = game.creatures.get(cid)
		if c == null or c.state == Creature.DEAD:
			_natural.erase(cid)
			if _wool_of.has(cid):
				remove_wool_clue(int(_wool_of[cid]))
				_wool_of.erase(cid)
		elif not night and not c.leaving:
			c.depart()
	if not sheep_may_spawn() or game.ride_on:
		return
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.type == "sheepsquatch" and c.state != Creature.DEAD:
			return   # only ever one
	if randf() > 0.06 * float(game.diff.get("spawn", 1.0)):
		return
	var living: Array = []
	for id in game.players:
		var p: Player = game.players[id]
		if p.alive() and not World.is_deep(p.global_position):
			living.append(p)
	if living.is_empty():
		return
	var pl: Player = living[randi() % living.size()]
	var at := game.world.random_point(pl.global_position, 60.0, 95.0)
	if at == Vector3.INF:
		return
	for id in game.players:
		if (game.players[id] as Player).global_position.distance_to(at) < 45.0:
			return
	var c := game.spawn_creature("sheepsquatch", at)
	if c == null:
		return
	_natural[c.cid] = true
	var w := game.world.random_point(at.lerp(pl.global_position, 0.4), 0.0, 6.0)
	if w != Vector3.INF:
		_wool_of[c.cid] = place_wool_clue(w, randf() * TAU)


# ============================================================ messages and hooks from the creatures
## A message for this computer's player if they're within `r` of `at`, once per `key`.
func tell_near(at: Vector3, r: float, key: String, text: String, color: Color = Color.WHITE) -> void:
	var lp: Player = game.local_player
	if lp == null or lp.global_position.distance_to(at) > r or _told.has(key):
		return
	_told[key] = true
	game.hud.message(text, color, 6.0)


## A tip for this computer's player, once per `key`.
func tip(key: String, text: String, color: Color = Color.WHITE) -> void:
	if _told.has(key):
		return
	_told[key] = true
	game.hud.message(text, color, 6.0)


func on_dazzled(c: Creature) -> void:
	snallygaster_dazzled.emit(c.cid)


func on_downed(c: Creature) -> void:
	snallygaster_down.emit(c.cid)


func on_half(c: Creature) -> void:
	game.announce("The %s is hurt! Keep it up!" % str(c.cfg["name"]), Color(1.0, 0.75, 0.4))


func on_killed(c: Creature, attacker: int) -> void:
	if not multiplayer.is_server():
		return
	monster_killed.emit(c.type, c.cid)
	var who := Net.player_name(attacker) if game.players.has(attacker) else "Number 9"
	if c.type == "snallygaster":
		game.announce("The Snallygaster is down! %s stopped it!" % who, Color(1.0, 0.85, 0.4), 7.0)
		game.set_flag("snally_dead", 0)   # (the people of Cinder Gap come home: cinder_more.gd)
	elif c.type == "sheepsquatch" and game.players.has(attacker):
		game.announce("%s stopped the Sheepsquatch! Skin it for its wool." % who, Color(1.0, 0.9, 0.7))
