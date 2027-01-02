extends Node
## Cryptid Forest 2's story from "All Aboard" on (DESIGN.md, "Cryptid Forest 2, the whole game"): the things
## the chapters' data (Story.CHAPTERS_2) can't do on its own. A child of the Game in Cryptid Forest 2 only.
##
##   - The rides: out of Big Laurel into the mountain ("deep_out"), down the Deep Line into Cinder Gap with the
##     false lamp on the spur ("arrive"), and over the gorge at the end ("finale"). Game's ride code moves the
##     train; this says where each ride starts and ends, when it waits, and what comes at it.
##   - Moving to the other valley when a chapter happens there (the host saves; everyone reloads).
##   - The station yard's lamps, climbing out of the gorge, the doors down into the cave, the trestle and the
##     bent rails, Hank following a little light, the screech in the night, the nest on the tipple.
##
## Host decides; everything shows on every computer through the flags (Game._story / story_world).

const IRON_WAIT := 30.0         # how long the dancing lights go at the train before they give up (Easy: less)
const LAMP_SPUR := 30.0         # the false lamp's spur leaves the line this far past the Deep Line's tunnel mouth
const HOLD_AHEAD := 34.0        # the engine stops this far past it, so the flatcar (the last car) is right by it
const SPUR_LEN := 26.0
const HUNT := preload("res://scripts/game/hunt.gd")

var game                        # Game
var world: World
var _map_change := false        # host: reloading into the other valley
var _lights_left := -1.0        # host: the dancing lights' attack on the train (seconds left; -1 = not now)
var _arrive_on := false         # host: the arrival ride is under way
var _lamp_node: Node3D          # the false lamp on the spur (every computer)
var _lamp_light: OmniLight3D
var _shine_t := 0.0             # local: how long your light has been on the false lamp
var _screech_t := 0.0
var _wisp: Node3D               # the little light Hank follows
var _search_light: Node3D       # on Number 9's nose once it's fitted
var _gorge_hint_t := 0.0
var _hall_left := -1.0          # host: the dancing lights' attack in the knockers' hall (seconds left)
var _hall_spawn := 0.0
var _danny_spot := false
var _cave_t := 0.0
var _steam_at := 0.0            # host: the next steam blast is ready then
var hunt                        # hunt.gd: Ramshorn Woods and Mothman (host)


func setup(g) -> void:
	name = "Saga"
	game = g
	world = g.world
	hunt = HUNT.new()
	hunt.setup(g)
	if world.map == "cinder":
		_build_spur()
		# the little light Hank follows into the woods, calling for Danny
		_wisp = Node3D.new()
		world.add_child(_wisp)
		var hl: Vector3 = world.locations["hank_lost"]
		_wisp.global_position = Vector3(hl.x + 3.5, world.terrain.sample(hl.x + 3.5, hl.z + 2.0), hl.z + 2.0)
		Mats.ball(_wisp, 0.12, Vector3.ZERO, Mats.glow(Color(0.7, 1.0, 0.85), 5.0))
		var wl := OmniLight3D.new()
		wl.light_color = Color(0.7, 1.0, 0.85)
		wl.light_energy = 1.2
		wl.omni_range = 5.0
		_wisp.add_child(wl)
		_wisp.visible = false
		var d = world.deep
		if d and d.has_signal("boat_point"):
			d.boat_point.connect(_on_boat_point)
			d.spot_used.connect(_on_spot_used)
			d.spot_pressed.connect(_on_spot_pressed)


func cinder() -> bool:
	return world.map == "cinder"


# ================================================================ chapters and the two valleys
## Everyone: the chapter's place in the story was just set (a new chapter, a load, a late join).
func story_world() -> void:
	if not cinder() or world.cinder == null:
		return
	var c = world.cinder
	if game.flags.has("trestle_fixed"):
		c.fix_trestle()
	if game.flags.has("rails_fixed"):
		c.fix_rails()
	for i in range(3):
		if game.flags.has("yard_lamp_%d" % (i + 1)) or game.chapter > Story.P2 + 3:
			c.light_lamp(i)
	# NEXT and the yellow light go to the nearest lamp still dark
	var lp: Vector3 = game.local_player.global_position if game.local_player else world.town_center
	var best := INF
	for i in range(3):
		if not game.flags.has("yard_lamp_%d" % (i + 1)):
			var p: Vector3 = world.locations["yard_lamp_%d" % (i + 1)]
			if p.distance_to(lp) < best:
				best = p.distance_to(lp)
				world.locations["yard_lamp"] = p
	if not world.locations.has("yard_lamp"):
		world.locations["yard_lamp"] = world.locations["yard_lamp_1"]
	if game.flags.has("searchlight_fitted") and _search_light == null:
		_fit_searchlight()
	if _lamp_node:
		_lamp_node.visible = not game.flags.has("lamp_broken")
	if _wisp:
		_wisp.visible = game.flags.has("hank_wander") and not game.flags.has("hank_back")
	c.more.story_world(game)


## Host, in the new chapter: on to the other valley if that's where it happens. True if we're moving.
func new_chapter(ch: int) -> bool:
	if Story.map_of(ch) == world.map or _map_change:
		return false
	_map_change = true
	game.announce("Next stop: %s" % ("Cinder Gap" if Story.map_of(ch) == "cinder" else "Big Laurel"), Color(0.95, 0.85, 0.5), 4.0)
	game._later(4.0, func() -> void:
		game.save_campaign()
		_reload_meta.rpc()
		Net._load_game.rpc(game.snapshot()))
	return true


@rpc("authority", "call_local", "reliable")
func _reload_meta() -> void:
	Engine.set_meta("p2_reload", true)   # (dev flags like --chapter only count for the first load)


## Everyone, once the game has started (after a load too).
func begin() -> void:
	if not multiplayer.is_server():
		return
	var ch: Dictionary = game._chapter()
	if bool(ch.get("arrive", false)) and not game.flags.has("arrived"):
		game._later(1.0, _start_arrival)
	# (a save from the middle of the knockers' hall attack: it starts again)
	if game.chapter == Story.P2 + 9 and game.progress.get("bs_wade", false) == true and not game.flags.has("lights_beaten"):
		game._later(2.0, _lights_attack)
	# the cave's boat only goes when the story sends it (from the landing up top)
	var d = world.deep
	if cinder() and d and d.has_method("set_spot"):
		game._later(1.0, func() -> void: d.set_spot("boat", false))
	game.flags.erase("ride_snally")
	game.flags.erase("tower_siren")      # (nobody leaves a siren wailing overnight)
	_steam_at = 0.0


# ================================================================ rides
## Where this ride goes (Game._ride_begin): {s0, len, fade, title, sub}. Empty: Hollow Creek's last ride.
func ride_plan() -> Dictionary:
	var route := _route()
	var secs := 20.0 if game.diff_id == "easy" else 26.0
	match route:
		"deep_out":
			var l1: float = world.tunnel_s + 5.0 - world.park_s
			return {"s0": world.park_s, "len": l1, "fade": true,
				"title": "ALL ABOARD!", "sub": "Down the Deep Line to Cinder Gap!", "stops": [
				{"at": l1 * 0.36, "secs": secs, "why": "tree", "title": "A TREE ON THE TRACK!", "sub": "The Blackdamp gang cut it down. Hold them off!"},
				{"at": l1 * 0.7, "secs": secs, "why": "steam", "title": "OUT OF STEAM!", "sub": "Number 9 needs a moment. Here they come!"}]}
		"arrive":
			return {"s0": 46.0, "len": world.park_s - 46.0, "fade": false, "speed": 4.4, "title": "THE DEEP LINE", "sub": "Keep your light on the track ahead"}
		"finale":
			var l2: float = world.tunnel_s + 5.0 - world.park_s
			var stops := []
			# before the trestle with the engine's nose at the edge, and again once the whole train is over it
			var a1: float = world.cinder.trestle_s0 - 7.0 - world.park_s
			var a2: float = world.cinder.trestle_s1 + _train_len() + 6.0 - world.park_s
			if a1 > 32.0:
				stops.append({"at": a1, "secs": secs, "why": "rocks", "title": "ROCKS ON THE TRACK!", "sub": "The Blackdamp gang! Hold them off while Earl clears it!"})
			if a2 > a1 + 40.0 and a2 < l2 - 30.0:
				stops.append({"at": a2, "secs": secs, "why": "steam", "title": "OUT OF STEAM!", "sub": "Over the gorge, but not safe yet!"})
			return {"s0": world.park_s, "len": l2, "fade": true,
				"title": "OVER THE GORGE!", "sub": "Light it up and give it the steam!", "stops": stops}
	return {}


func _route() -> String:
	if _arrive_on or (bool(game._chapter().get("arrive", false)) and not game.flags.has("arrived")):
		return "arrive"
	for o in game._chapter()["objectives"]:
		if str(o["type"]) == "ride":
			return str(o.get("route", ""))
	return ""


## The distance along the ride where the train waits (or -1).
func ride_hold() -> float:
	if _route() != "arrive" or game.flags.has("lights_gone"):
		return -1.0
	var c = world.cinder
	return maxf(c.portal_s + LAMP_SPUR + HOLD_AHEAD - game.ride_s0, 1.0)


## Host: what comes at the train this time (Game._ride_host). True if handled (no Hollow Creek waves).
func ride_wave(frac: float) -> bool:
	var route := _route()
	if route == "":
		return false
	var alive := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.group != "prey" and c.state != Creature.DEAD:
			alive += 1
	var cap: int = game.ride_cap() - 1
	match route:
		"deep_out":
			# the dancing lights can't touch the iron train, but the Blackdamp gang and the beasts of the woods can
			if frac > 0.45 and not game.flags.has("ride_moth"):
				game.flags["ride_moth"] = true
				game.spawn_creature("mothman", world.flat_to_world(Vector3.ZERO) + Vector3(0, 14.0, 0) + world.track_side(world.train_s) * 24.0)
				game.announce("Red eyes in the sky! The Mothman is chasing the train!", Color(1.0, 0.4, 0.4))
			elif alive < cap and frac < 0.88:
				_chasers(["fairy", "dwarf", "dwarf", "coyote", "bobcat"])
		"arrive":
			if _lights_left > 0.0 and alive < cap + 2:
				_fairies_near_train(3)
		"finale":
			if not game.flags.has("ride_snally"):
				game.flags["ride_snally"] = true
				_snallygaster_attack()
			elif alive < cap and frac < 0.88:
				_chasers(["fairy", "dwarf", "dwarf", "bobcat"])
	return true


## Host: one more lot after the train. Nothing that walks while the flatcar is on or near the trestle.
func _chasers(kinds: Array) -> void:
	var flat_s: float = world.train_s - float(world.train_cars[3]["offset"]) - float(world.train_cars[3]["length"]) * 0.5
	var kind: String = kinds[randi() % kinds.size()]
	if kind == "fairy" or _by_trestle(flat_s):
		_fairies_near_train(2 if game.diff_id == "easy" else 3)
		return
	game.ride_send(kind, 2 if kind == "dwarf" else 1, flat_s + randf_range(8.0, 28.0), 1.0 if randf() < 0.5 else -1.0, randf_range(9.0, 15.0))


func _train_len() -> float:
	var last: Dictionary = world.train_cars[world.train_cars.size() - 1]
	return float(last["offset"]) + float(last["length"])


func _by_trestle(s: float) -> bool:
	return cinder() and s > world.cinder.trestle_s0 - 24.0 and s < world.cinder.trestle_s1 + 16.0


## Host: who comes while the train stands at its stop `i` (Game._ride_rush): [kind, how many].
func ride_rush(i: int) -> Array:
	match _route():
		"deep_out":
			return [["dwarf", 3], ["bobcat", 1], ["dwarf", 2]] if i == 0 else [["dwarf", 3], ["chupacabra", 1], ["bear", 1]]
		"finale":
			return [["dwarf", 3], ["bobcat", 1], ["dwarf", 2]] if i == 0 else [["dwarf", 3], ["bear", 1], ["bobcat", 1]]
	return []


func _fairies_near_train(n: int) -> void:
	var flat_s: float = world.train_s - float(world.train_cars[3]["offset"]) - float(world.train_cars[3]["length"]) * 0.5
	var s := flat_s + randf_range(6.0, 22.0)
	var side: Vector3 = world.track_side(s) * (1.0 if randf() < 0.5 else -1.0)
	var at: Vector3 = world.track_at(s) + side * randf_range(7.0, 12.0)
	at.y = world.terrain.sample(at.x, at.z) + 1.0
	for k in range(n):
		game.spawn_creature("fairy", at + Vector3(randf_range(-2, 2), randf_range(0, 1.5), randf_range(-2, 2)))


## Host: the ride reached its end (Game._ride_host). True if handled here (the arrival).
func ride_end() -> bool:
	if _route() == "deep_out":
		game.hour = 19.2   # dusk when Number 9 comes out of the mountain at Cinder Gap
		return false
	if not _arrive_on:
		return false
	_arrive_on = false
	game.flags.erase("aboard")
	game._clear_living()
	game._ride_stop.rpc()
	game.set_flag("arrived", 0)
	game.announce("Cinder Gap! Number 9 rolls into the old station yard. Light the lamps before dark!", Color(0.95, 0.85, 0.5), 7.0)
	return true


## Host: Number 9 comes down the last of the Deep Line, out of the mountain, and into Cinder Gap.
func _start_arrival() -> void:
	if game.ride_on or not cinder():
		return
	_arrive_on = true
	game.flags["aboard"] = true
	if game.flags.has("lamp_broken") and not game.flags.has("lights_gone"):
		_lights_left = IRON_WAIT * 0.5   # (a save from the middle of the lights' attack: a short one more)
	if game.hour < 18.5 and game.hour > 6.0:
		game.hour = 19.2
		game._clock.rpc(game.day, game.hour)
	game._story.rpc(game.chapter, game.progress, game.flags)
	game._ride_begin.rpc(0.0)


## Host, every frame.
func host_tick(delta: float) -> void:
	if _map_change:
		return
	hunt.tick(delta)
	_siren_tick(delta)
	_cave_t -= delta
	if _cave_t <= 0.0:
		_cave_t = 1.0
		_cave_tick()
	if _hall_left > 0.0:
		_hall_left -= delta
		_hall_spawn -= delta
		if _hall_spawn <= 0.0:
			_hall_spawn = 3.0
			var n := 0
			for cid in game.creatures:
				if (game.creatures[cid] as Creature).type == "fairy":
					n += 1
			if n < (4 if game.diff_id == "easy" else 7):
				var at: Vector3 = world.locations["cave_rails"] + Vector3(randf_range(-14, 14), 1.0, randf_range(-10, 10))
				at.y = world.ground_y(at) + 1.0
				game.spawn_creature("fairy", at)
		if _hall_left <= 0.0:
			for cid in game.creatures.keys():
				if (game.creatures[cid] as Creature).type == "fairy" and (game.creatures[cid] as Creature).state != Creature.DEAD:
					game.remove_creature(cid)
			game.set_flag("lights_beaten", 0)
			game.announce("The dancing lights give up and drift away into the dark. Now get Wade out!", Color(0.7, 1.0, 0.8), 6.0)
	if _lights_left > 0.0:
		_lights_left -= delta
		if _lights_left <= 0.0:
			game.set_flag("lights_gone", 0)
			for cid in game.creatures.keys():
				var c: Creature = game.creatures[cid]
				if c.type == "fairy" and c.state != Creature.DEAD:
					game.remove_creature(cid)
			game.announce("The dancing lights give up and fly back into the dark. Number 9 rolls on!", Color(0.7, 1.0, 0.8), 6.0)
	# the yard lamps: all three lit -> done
	if cinder() and not game.flags.has("yard_lamps") and game.flags.has("yard_lamp_1") and game.flags.has("yard_lamp_2") and game.flags.has("yard_lamp_3"):
		game.set_flag("yard_lamps", 0)
	# Sinking Creek: the screech in the night (it's the "whistle" from the Deep Line)
	if game.chapter == Story.P2 + 6 and not game.flags.has("screech_heard") and game.daylight < 0.25:
		_screech_t += delta
		if _screech_t > 8.0:
			game.flags["screech_heard"] = true
			_screech.rpc(world.locations.get("tipple", world.town_center))
			game._story.rpc(game.chapter, game.progress, game.flags)


@rpc("authority", "call_local", "reliable")
func _screech(at: Vector3) -> void:
	Sfx.play_at("whistle", at + Vector3(0, 12, 0), 6.0, 0.62, 600.0)
	game._later(1.6, func() -> void: Sfx.play_at("whistle", at + Vector3(0, 12, 0), 3.0, 0.55, 600.0))
	game.hud.message("A long, high SCREAM from up on the ridge... It sounds just like a train whistle.", Color(1.0, 0.7, 0.5), 7.0)
	game._later(6.0, func() -> void:
		Voices.say("earl_whistle")
		game.hud.message("Earl: \"That's the whistle from the Deep Line! Talk to me, quick!\"", Color(0.95, 0.8, 0.5), 6.0))


# ================================================================ the false lamp on the spur (arrival)
## A short siding off the line just outside the Deep Line's tunnel, toward Wade's sinkhole, with a lamp
## swinging at its end: the dancing lights' trick. Shine your light on it and it bursts.
func _build_spur() -> void:
	var c = world.cinder
	var s0: float = c.portal_s + LAMP_SPUR
	var a: Vector3 = world.track_at(s0)
	var side: Vector3 = world.track_side(s0) * -1.0   # away from the station side
	var dir: Vector3 = world.track_dir(s0)
	var pts := PackedVector3Array()
	for k in range(14):
		var f := float(k) / 13.0
		var p := a + dir * (f * SPUR_LEN * 0.8) + side * (f * f * SPUR_LEN * 0.5)
		p.y = world.terrain.sample(p.x, p.z) + Terrain.RAIL_TOP
		pts.append(p)
	var rails := Node3D.new()
	world.add_child(rails)
	if world._P:
		world._P.rails(rails, pts)
	var end := pts[pts.size() - 1]
	_lamp_node = Node3D.new()
	world.add_child(_lamp_node)
	_lamp_node.global_position = Vector3(end.x, world.terrain.sample(end.x, end.z), end.z)
	Mats.cyl(_lamp_node, 0.06, 0.06, 2.0, Vector3(0, 1.0, 0), Mats.solid(Color(0.15, 0.15, 0.15), 0.6, 0.6))
	Mats.box(_lamp_node, Vector3(0.3, 0.4, 0.3), Vector3(0, 2.0, 0), Mats.glow(Color(1.0, 0.75, 0.35), 4.0))
	_lamp_light = OmniLight3D.new()
	_lamp_light.light_color = Color(1.0, 0.75, 0.4)
	_lamp_light.light_energy = 2.4
	_lamp_light.omni_range = 9.0
	_lamp_light.position = Vector3(0, 2.0, 0)
	_lamp_node.add_child(_lamp_light)
	world.locations["false_lamp"] = _lamp_node.global_position + Vector3(0, 2.0, 0)


## Everyone, every frame.
func tick(delta: float) -> void:
	var me = game.local_player
	if me == null:
		return
	if _lamp_node and _lamp_node.visible:
		_lamp_node.rotation.z = sin(game.now * 2.4) * 0.35   # swinging, like someone waving it
		_lamp_light.light_energy = 2.4 + 0.6 * sin(game.now * 7.0)
		# your light on it: hold it there a moment and the trick breaks
		var at: Vector3 = world.locations["false_lamp"]
		var to: Vector3 = at - me.camera.global_position
		var aimed: bool = me.flashlight_on and to.length() < 70.0 and (-me.camera.global_basis.z).angle_to(to.normalized()) < deg_to_rad(9.0 if game.diff_id != "easy" else 14.0)
		_shine_t = _shine_t + delta if aimed else maxf(0.0, _shine_t - delta)
		if _shine_t > 1.2 and game.ride_on and not game.flags.has("lamp_broken"):
			_shine_t = -99.0
			_lamp_req.rpc_id(1)
	# the searchlight on Number 9 swings onto the Snallygaster when it comes for the train
	if _search_light and game.ride_on and is_instance_valid(_search_light):
		var boss: Creature = game.creatures.get(game._boss_cid)
		var bd: float = boss.global_position.distance_to(_search_light.global_position) if boss else INF
		if boss and boss.state != Creature.DEAD and bd > 2.0 and bd < 40.0:
			_search_light.look_at(boss.global_position + Vector3.UP * 1.5, Vector3.UP)
	if world.cinder and world.cinder.more:
		world.cinder.more.aim_light(game, delta)
	if _wisp and _wisp.visible:
		_wisp.position.y = 1.6 + 0.3 * sin(game.now * 3.0)
	hunt.local_tick()
	# down in the gorge: tell them how to get out
	if cinder() and _in_gorge(me.global_position):
		_gorge_hint_t -= delta
		if _gorge_hint_t <= 0.0:
			_gorge_hint_t = 12.0
			game.hud.message("You're down in the gorge! Press E to climb up the rocks.", Color(0.95, 0.85, 0.6), 5.0)


@rpc("any_peer", "call_local", "reliable")
func _lamp_req() -> void:
	if not multiplayer.is_server() or game.flags.has("lamp_broken"):
		return
	var by: int = game._sender()
	_lamp_burst.rpc()
	game.set_flag("lamp_broken", by)
	_lights_left = IRON_WAIT * (0.55 if game.diff_id == "easy" else 1.0)
	game.announce("It was never a lamp! The dancing lights! Stay on the iron train!", Color(1.0, 0.6, 0.4), 6.0)


@rpc("authority", "call_local", "reliable")
func _lamp_burst() -> void:
	if _lamp_node:
		Mats.spark(world, _lamp_node.global_position + Vector3(0, 2.0, 0), Color(0.6, 1.0, 0.9), 26)
		Sfx.play_at("sting", _lamp_node.global_position, 2.0, 1.3, 120.0)
		_lamp_node.visible = false


# ================================================================ the fire tower's switches
const SIREN_SECS := 90.0     # it winds down by itself after this long
var _siren_left := 0.0
var _siren_t := 0.0


## Host: on if it's off, off if it's on.
func _tower_switch(what: String, by: int) -> void:
	var on: bool = not game.flags.has(what)
	if on:
		game.flags[what] = by if what == "tower_search" else true
	else:
		game.flags.erase(what)
	game._story.rpc(game.chapter, game.progress, game.flags)
	if what == "tower_siren":
		_siren_left = SIREN_SECS if on else 0.0
		_siren_t = 2.5
	if on and not _switch_told.has(what):
		_switch_told[what] = true
		match what:
			"tower_lamp": game.announce("The fire tower's light is on! You can see it from all over Cinder Gap.", Color(1.0, 0.85, 0.5), 6.0)
			"tower_search": game._tell.rpc("The searchlight shines where you look. Mothman can't stand it!")
			"tower_siren": game.announce("The siren! Deer run from it, but the monsters come to see what it is. Get ready!", Color(1.0, 0.6, 0.4), 6.0)


var _switch_told := {}


## Host: while it wails, everything for a long way round hears it.
func _siren_tick(delta: float) -> void:
	if not game.flags.has("tower_siren"):
		return
	_siren_left -= delta
	_siren_t -= delta
	if _siren_left <= 0.0:
		_tower_switch("tower_siren", 0)
		return
	if _siren_t <= 0.0:
		_siren_t = 3.0
		var at: Vector3 = world.cinder.more.tower["cab"]
		game._noise(Vector3(at.x, world.terrain.sample(at.x, at.z), at.z), 150.0)
		hunt.called()


# ================================================================ things to press E on
## Everyone: something here to press E on? {key, kind: "saga", what, text, hold}
func interact_at(pos: Vector3) -> Dictionary:
	if not cinder() or world.cinder == null:
		return {}
	var c = world.cinder
	# the yard lamps (any time, but they matter in "Down the Deep Line")
	for i in range(3):
		var lp: Vector3 = world.locations["yard_lamp_%d" % (i + 1)]
		if not game.flags.has("yard_lamp_%d" % (i + 1)) and game.chapter <= Story.P2 + 3 and pos.distance_to(lp) < 2.6:
			return {"key": "lamp%d" % i, "kind": "saga", "what": "lamp_%d" % (i + 1), "text": "Press E  Light the lamp", "hold": 1.0}
	# up in the fire tower: the light, the searchlight, the siren and the bed
	var up: Dictionary = c.more.tower_at(game, game.local_player) if game.local_player else {}
	if not up.is_empty():
		return up
	# the doors down into the cave (the cave itself takes you down: World.deep; these only keep them shut)
	if pos.distance_to(world.locations["tour_door"]) < 2.6 and not (Profile.count("tour_key") > 0 or game.flags.has("tour_open")):
		return {"key": "tour_l", "kind": "none", "text": "Locked. Opal has the key."}
	if pos.distance_to(world.locations["mine_door"]) < 3.0 and game.chapter < Story.P2 + 9:
		return {"key": "mine_l", "kind": "none", "text": "Boarded up, and the air inside smells of smoke. Nobody goes down there without the mine map."}
	if world.locations.has("river_sinkhole") and pos.distance_to(world.locations["river_sinkhole"]) < 3.0 and not game.flags.has("river_done"):
		return {"key": "sink_l", "kind": "none", "text": "A deep, dark hole. You can hear water far below. Too steep to climb down."}
	# the boat, once it's fixed (the river chapter)
	if game.chapter == Story.P2 + 7 and not game.flags.has("river_done") and pos.distance_to(world.locations["boat"]) < 3.5 \
			and not (world.deep and world.deep.boat_moving()):
		return {"key": "boat", "kind": "saga", "what": "boat", "text": "Press E  Push off into the dark (everyone near the boat)", "hold": 1.0}
	# the trestle's barrier: what it's for
	if gp_near(pos, "trestle_gap", 3.0) and not game.flags.has("trestle_fixed") and not _goal_open("ne_planks"):
		return {"key": "gap", "kind": "none", "text": "The middle of the trestle is gone. It needs planks."}
	# out of the gorge
	if _in_gorge(pos):
		return {"key": "climb", "kind": "saga", "what": "climb", "text": "Press E  Climb up the rocks", "hold": 1.2}
	# on the flatcar in the last ride: the steam
	if game.ride_on and _route() == "finale" and game.local_player and game.local_player.riding:
		return {"key": "steam", "kind": "saga", "what": "steam", "text": "Press E  Blast steam from Number 9!", "hold": 0.2}
	return {}


func gp_near(pos: Vector3, key: String, r: float) -> bool:
	return world.locations.has(key) and pos.distance_to(world.locations[key]) < r


func _goal_open(id: String) -> bool:
	for o in game._chapter()["objectives"]:
		if str(o["id"]) == id:
			return game.progress.get(id, false) != true and game.goal_ready(o)
	return false


## Down in the gorge at all (by the landing too): where a fall in is softened (Player).
func gorge_floor(p: Vector3) -> bool:
	var t: Terrain = world.terrain
	return t.cinder() and not World.is_deep(p) and p.y < Terrain.CINDER_LIFT - 7.0 and t.river_dist(p.x, p.z) < Terrain.GORGE_OUT + 1.0


## Fallen off the rim onto something part of the way down (the creek trail, a ledge, a log): softened too.
func gorge_wall(p: Vector3) -> bool:
	return cinder() and not World.is_deep(p) and p.y < Terrain.CINDER_LIFT + 1.0 and world.terrain.river_dist(p.x, p.z) < Terrain.GORGE_OUT + 1.0


func _in_gorge(p: Vector3) -> bool:
	var t: Terrain = world.terrain
	if not t.cinder() or World.is_deep(p) or p.y > Terrain.CINDER_LIFT - 7.0:
		return false
	if world.locations.has("boat_landing") and p.distance_to(world.locations["boat_landing"]) < 26.0:
		return false   # (the path down to the landing is the way out there)
	if world.cinder.more.on_trail(p):
		return false   # (and so is the creek trail)
	return t.river_dist(p.x, p.z) < Terrain.GORGE_OUT + 1.0


## You pressed E on one of ours.
func use(what: String) -> void:
	var me = game.local_player
	match what:
		"climb":
			if me:
				me.global_position = _rim_near(me.global_position)
				me.velocity = Vector3.ZERO
				me.net_pos = me.global_position
		_:
			_use_req.rpc_id(1, what)


@rpc("any_peer", "call_local", "reliable")
func _use_req(what: String) -> void:
	if not multiplayer.is_server():
		return
	var by: int = game._sender()
	if what.begins_with("lamp_"):
		var key := "yard_" + what
		if not game.flags.has(key):
			game.flags[key] = true
			game._story.rpc(game.chapter, game.progress, game.flags)
			_lamp_lit_fx.rpc(int(what.substr(5)) - 1)
		return
	match what:
		"tower_lamp", "tower_search", "tower_siren":
			var p: Player = game.players.get(by)
			if p == null or not world.cinder or not world.cinder.more.on_tower(p.global_position):
				return
			_tower_switch(what, by)
		"boat":
			_push_off(by)
		"steam":
			_steam(by)


@rpc("authority", "call_local", "reliable")
func _lamp_lit_fx(i: int) -> void:
	var lp: Vector3 = world.locations["yard_lamp_%d" % (i + 1)]
	Sfx.play_at("ignite", lp + Vector3(0, 3.5, 0), 0.0, 1.0, 30.0)
	if world.cinder:
		world.cinder.light_lamp(i)


## The nearest point on the gorge's rim (the side you're on).
func _rim_near(p: Vector3) -> Vector3:
	var t: Terrain = world.terrain
	var uv := t.to_uv(p.x, p.z)
	var side := signf(uv.x - t.river_u(uv.y))
	if side == 0.0:
		side = -1.0
	# the nearest clear spot up there (not in a tree, a boulder, a building or the fence): a little way along
	# the rim or further back from it
	var space := world.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.7
	var qp := PhysicsShapeQueryParameters3D.new()
	qp.shape = cap
	qp.collision_mask = GameData.L_WORLD | GameData.L_DOOR | GameData.L_RAIL
	var first := Vector3.INF
	for back: float in [3.5, 5.5, 8.0]:
		for along: float in [0.0, 2.5, -2.5, 5.0, -5.0, 8.0, -8.0]:
			var q := t.from_uv(t.river_u(uv.y + along) + side * (Terrain.GORGE_OUT + back), uv.y + along)
			q.y = t.sample(q.x, q.z) + 1.0
			if first == Vector3.INF:
				first = q
			if world.building_at(q) != null or not t.in_bounds(q.x, q.z, 30.0):
				continue
			qp.transform = Transform3D(Basis(), q + Vector3.UP * 0.25)
			if space.intersect_shape(qp, 1).is_empty():
				return q
	return first


# ================================================================ the cave (World.deep: scripts/game/deep.gd)
## The cave entrance for something down at `deep_pos`: its spot down there (`down`: you're down there and want
## out) or up top. The one whose cave end is nearest, among those open now (the parts don't join on foot).
func cave_door(deep_pos: Vector3, down: bool) -> Vector3:
	var d = world.deep
	var best := Vector3.INF
	var bd := INF
	var ents: Dictionary = d.entrances()
	for n: String in ents:
		var open: bool = (n == "tour" and (game.flags.has("tour_open") or Profile.count("tour_key") > 0)) \
			or (n == "mine" and game.chapter >= Story.P2 + 9) or (n == "sinkhole" and game.flags.has("river_done"))
		var cave: Vector3 = ents[n][0]
		var top: Vector3 = ents[n][1]
		if top == Vector3.INF:
			continue
		var dist := cave.distance_to(deep_pos) + (0.0 if open else 1000.0)
		if dist < bd:
			bd = dist
			best = cave if down else top
	return best


## Host, each second: who's down there, and who came back up, moves the story on.
func _cave_tick() -> void:
	var d = world.deep
	if d == null or not cinder():
		return
	var ch: int = game.chapter
	for pid in game.players:
		var p: Player = game.players[pid]
		var pos := p.global_position
		var down := World.is_deep(pos)
		if down and ch == Story.P2 + 5 and not game.flags.has("tour_in"):
			game.flags["tour_open"] = true
			game.set_flag("tour_in", pid)
		if down and ch == Story.P2 + 9 and not game.flags.has("mine_in"):
			game.set_flag("mine_in", pid)
		if not down and ch == Story.P2 + 7 and game.flags.has("river_done") and not game.flags.has("river_out") \
				and pos.distance_to(world.locations["river_sinkhole"]) < 8.0:
			game.set_flag("river_out", pid)
		if not down and ch == Story.P2 + 9 and game.flags.has("lights_beaten") and not game.flags.has("wade_up") \
				and pos.distance_to(world.locations["mine_mouth"]) < 12.0:
			game.set_flag("wade_up", pid)
			game.announce("Wade blinks in the daylight. \"Is that the sun? I'd forgotten what it looks like.\"", Color(0.85, 0.95, 0.75), 7.0)
	# Danny's crack in the rock: there from the river chapter on, till he's found
	if d.has_method("set_spot"):
		var want: bool = ch >= Story.P2 + 7 and not game.flags.has("danny_found") and not game.flags.has("danny_open")
		if want != _danny_spot:
			_danny_spot = want
			d.set_spot("danny_lights", want)


## Host: the boat passed a named point on the Whispering River.
func _on_boat_point(point: String) -> void:
	if not multiplayer.is_server():
		return
	var d = world.deep
	var bp: Vector3 = d.boat_pos()
	match point:
		"fish":
			game._tell.rpc("Little white fish in the black water. They have no eyes at all.")
		"knockers":
			game.knockers_show_way(bp + Vector3(4.0, 0.5, 0.0), bp + Vector3(0, 0, 20.0))
		"overlook":
			game._tell.rpc("High above, the river overlook. Up there is the way back to the tour.")
		"rawhead":
			var ahead: Vector3 = bp + (bp - world.locations.get("cave_overlook", bp)).normalized() * 9.0
			ahead.y = bp.y
			game.rawhead_scare(ahead, true)
		"sump":
			game._tell.rpc("The river slides under the rock ahead. There's a beach on the left...")
		"end":
			if game.chapter == Story.P2 + 7 and not game.flags.has("river_done"):
				game.set_flag("river_done", 0)
				var up: Vector3 = world.locations["cave_exit_sinkhole"]
				game._later(3.0, func() -> void: game.knockers_show_way(bp + Vector3(2.0, 0.6, 2.0), up))


## Host: someone used one of the cave's spots.
func _on_spot_used(spot: String, by: int) -> void:
	if not multiplayer.is_server():
		return
	match spot:
		"notebook_page":
			if game.chapter >= Story.P2 + 5:
				game.set_flag("notebook", by)
				game._tell.rpc("A page of Wade's notebook: \"Day 2. The little ones lead me on. GONE ROUND BY THE RIVER. Tell Earl. W.\"")
		"newspaper":
			game.set_flag("newspaper", by)
			game._tell.rpc("CINDER GAP COURIER, October 1979: \"FIRE IN THE MINE! Strange lights seen coming up out of every shaft. All miners safe. A boy from Hollow Creek, Danny Pruitt, 9, still missing.\"")
		"breakthrough":
			if game.chapter == Story.P2 + 9:
				game.set_flag("breakthrough", by)
		"bread_table":
			game._tell.rpc("Fresh bread, down here. The little ones must have made it. Better not eat any...")


## The one who pressed it: Danny's crack needs cold iron to follow the dancing lights in.
func _on_spot_pressed(spot: String) -> void:
	if spot != "danny_lights":
		return
	if Profile.count("rail_spike") > 0:
		Voices.say("danny_hello")
		game.hud.message("You hold up the cold iron spike. The little lights shy back... and the crack opens wider. A boy's voice: \"Hello?\"", Color(0.75, 0.9, 1.0), 7.0)
		game.request_flag("danny_open")
	else:
		game.hud.message("The little lights dance just out of reach. Silas said they can't cross cold iron... an iron rail spike might do it.", Color(0.9, 0.85, 0.7), 7.0)


## Host: everyone near the boat: into the dark on the river.
func _push_off(by: int) -> void:
	var near := 0
	for pid in game.players:
		if (game.players[pid] as Player).global_position.distance_to(world.locations["boat"]) < 14.0:
			near += 1
	if near < game.players.size():
		game._tell.rpc_id(by, "Wait for everyone to come down to the boat!")
		return
	game.set_flag("boat_go", by)
	var d = world.deep
	if d and d.has_method("boat_start"):
		d.boat_stop()
		d._boat_state.rpc(0.0, 0)   # back at the landing, wherever it was left
		_board_boat.rpc()
		game._later(2.5, func() -> void: d.boat_start())


## Everyone: into the old tour boat, at the landing down where Sinking Creek runs under the hill.
@rpc("authority", "call_local", "reliable")
func _board_boat() -> void:
	var d = world.deep
	var me = game.local_player
	if me == null or d == null or d._boat == null:
		return
	game.hud.fade_in(1.5)
	var ids: Array = game.players.keys()
	ids.sort()
	var idx := maxi(ids.find(me.peer_id), 0)
	var b: Node3D = d._boat
	me.global_position = b.global_transform * Vector3(-1.8 + float(idx % 4) * 1.2, float(d._bdeck) + 0.3, 0.0)
	me.velocity = Vector3.ZERO
	me.net_pos = me.global_position
	game.hud.message("Into the dark, where Sinking Creek runs under the hill. Stay in the boat!", Color(0.8, 0.9, 1.0), 6.0)


# ================================================================ "then": something happens when a goal's done
## Host (Game._after_goal). True if it was one of ours.
func after_goal(o: Dictionary) -> bool:
	match str(o.get("then", "")):
		"sheepsquatch":
			game._later(3.0, func() -> void:
				var at: Vector3 = world.locations["wool_fence"] + Vector3(14.0, 0, 10.0)
				at.y = world.terrain.sample(at.x, at.z)
				if GameData.CREATURES.has("sheepsquatch"):
					game.spawn_story_creature("sheepsquatch", at)
				game.announce("Wool on the wire... and a deep BAAA from the smoke. Something big is out there!", Color(1.0, 0.75, 0.5), 6.0))
		"grafton":
			game._later(4.0, func() -> void:
				if GameData.CREATURES.has("grafton"):
					var bl: Vector3 = world.locations["boat_landing"]
					var t: Terrain = world.terrain
					var uv := t.to_uv(bl.x, bl.z)
					var at := t.from_uv(t.river_u(uv.y + 18.0), uv.y + 18.0)
					at.y = Terrain.WATER + 0.2
					game.spawn_creature("grafton", at)
				game.announce("Something big and white is moving in the creek...", Color(0.85, 0.9, 1.0), 5.0))
		"red_eyes":
			game._later(2.0, func() -> void:
				var at: Vector3 = world.locations["ridge_eyes"] + Vector3(0, 4.0, 0)
				if GameData.CREATURES.has("mothman"):
					var c: Creature = game.spawn_creature("mothman", at)
					if c:
						c.set("perch", at)
				game._tell.rpc("Red eyes on the ridge, watching... The Mothman only comes when trouble's coming."))
		"hank_wander":
			game.set_flag("hank_wander", 0)
			game.announce("Earl: \"Where's Hank? He went after a little light, out across the gorge!\"", Color(0.95, 0.8, 0.5), 7.0)
		"trestle":
			game.set_flag("trestle_fixed", 0)
			game.announce("The last planks are down. The trestle is whole again!", Color(0.8, 1.0, 0.7), 5.0)
		"rails":
			game.set_flag("rails_fixed", 0)
			game.announce("Clang, clang, CLANG! The bent rails are straight again.", Color(0.8, 1.0, 0.7), 5.0)
		"light_fitted":
			game.set_flag("searchlight_fitted", 0)
		"snally_wake":
			game._later(1.5, _wake_nest)
		"lights_attack":
			_lights_attack()
		_:
			return false
	return true


## Host: the dancing lights come at everyone in the knockers' hall; on the iron rails they can't touch you.
func _lights_attack() -> void:
	_hall_left = 30.0 * (0.6 if game.diff_id == "easy" else 1.0)
	game.announce("The dancing lights pour into the hall! Get on the iron rails!", Color(1.0, 0.6, 0.4), 6.0)


## The thing on the tipple wakes up, screams like a train whistle, and flies off into the dark.
func _wake_nest() -> void:
	var at: Vector3 = world.locations["nest"]
	_screech.rpc(at)
	game.set_flag("nest_seen", 0)
	if GameData.CREATURES.has("snallygaster"):
		var c = game.spawn_story_creature("snallygaster", at + Vector3(0, 3, 0), {"mode": "hunt"})
		if c:
			var cid: int = c.cid
			game._later(14.0, func() -> void:
				var sg = game.creatures.get(cid)
				if sg and not game.ride_on:
					if sg.has_method("depart"):
						sg.depart()
					else:
						game.remove_creature(cid))
	game.announce("A SNALLYGASTER! One big eye, wings like a barn roof... and THAT was the whistle!", Color(1.0, 0.6, 0.4), 7.0)


func _snallygaster_attack() -> void:
	var flat_s: float = world.train_s - float(world.train_cars[3]["offset"])
	var at: Vector3 = world.track_at(flat_s - 30.0) + Vector3(0, 18.0, 0)
	game.blow_whistle(world.track_at(world.train_s))
	if GameData.CREATURES.has("snallygaster"):
		var c = game.spawn_story_creature("snallygaster", at, {"mode": "train"})
		if c:
			game._boss_cid = c.cid
	_screech.rpc(at)
	if game.flags.has("snally_dead"):
		game.announce("It had a MATE! Another Snallygaster is coming for the train!", Color(1.0, 0.5, 0.4), 6.0)
	else:
		game.announce("It heard the whistle! The Snallygaster is coming for the train!", Color(1.0, 0.5, 0.4), 6.0)


## Host: a blast of steam from Number 9 at the Snallygaster (the monster's own steam_blast, if it has one).
func _steam(by: int) -> void:
	if game.now < _steam_at:
		return
	_steam_at = game.now + 4.0
	var cab: Vector3 = world.track_at(world.train_s - 3.0) + Vector3(0, 4.0, 0)
	_steam_fx.rpc(cab)
	var boss: Creature = game.creatures.get(game._boss_cid)
	var dir: Vector3 = (boss.global_position - cab).normalized() if boss else world.track_dir(world.train_s)
	var caught: int = game.steam_blast(cab, dir)
	if caught == 0:
		game._tell.rpc_id(by, "Too far! Wait till it swoops close, then blast it.")


@rpc("authority", "call_local", "reliable")
func _steam_fx(at: Vector3) -> void:
	Sfx.play_at("whistle", at, 2.0, 1.1, 200.0)
	Mats.dust(world, at, Vector3(2.0, 1.5, 2.0))


func _fit_searchlight() -> void:
	var loco: Node3D = world.train_cars[0]["node"]
	_search_light = Node3D.new()
	loco.add_child(_search_light)
	_search_light.position = Vector3(0, 3.1, -4.4)
	Mats.cyl(_search_light, 0.35, 0.35, 0.6, Vector3.ZERO, Mats.solid(Color(0.12, 0.12, 0.12), 0.5, 0.7), Vector3(PI * 0.5, 0, 0), 12)
	Mats.cyl(_search_light, 0.3, 0.3, 0.02, Vector3(0, 0, -0.31), Mats.glow(Color(1.0, 0.95, 0.8), 5.0), Vector3(PI * 0.5, 0, 0), 12)
	var sl := SpotLight3D.new()
	sl.light_color = Color(1.0, 0.95, 0.85)
	sl.light_energy = 6.0
	sl.spot_range = 70.0
	sl.spot_angle = 14.0
	sl.position = Vector3(0, 0, -0.4)
	_search_light.add_child(sl)
	_search_light.add_to_group("searchlight")   # (the Snallygaster is dazzled by anything in this group: its -Z beam)


# ================================================================ the end
func ending_text() -> String:
	var t := "Old Number 9 thundered over the trestle, into the far tunnel, and out the other side. By morning she rolled into the city, whistling all the way.\n\n"
	t += "Wade rode on the footplate with Earl, the two of them grinning like boys. Opal Fenwick rode in the coach with her lantern in her lap.\n"
	if game.flags.has("danny_found"):
		t += "And Danny Pruitt, nine years old after all this time, sat between Hank and the window, asking questions the whole way home.\n"
	else:
		t += "Somewhere under Cinder Gap, a little lamp still glows where the dancing lights led a boy in 1979. Maybe someone will find him one day.\n"
	t += "\nThe Snallygaster never chased a train again. And a week later Number 9 came back over the trestle with every seat full: the people of Cinder Gap were coming home.\n"
	t += "\nTHE END of Survive Cryptid Forest Part 2.  (%d days in the mountains.)" % game.day
	return t
