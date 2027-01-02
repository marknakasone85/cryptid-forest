class_name Game
extends Node3D
## The running world. The host is authoritative for time, story, creatures, pickups, doors and
## damage. Each player's own computer owns their movement, health, survival stats and inventory.
## All multiplayer messages between players and the host pass through the RPCs in this file.

const NIGHT_START := 19.5
const DAWN := 6.0

var world: World
var hud: Hud
var players := {}            # peer id -> Player
var creatures := {}          # creature id -> Creature
var local_player: Player
var camera: Camera3D
var started := false

var day := 1
var hour := 15.0
var daylight := 1.0
var fog_amount := 0.0
var visibility := 1.0
var threat := 0.0
var hush := 0.0            # 0..1: a stalking monster is close, and the night has gone quiet (Creature.hush)
var chase := 0.0
var now := 0.0
var aggression := 1.0
var difficulty := 1.0        # multiplies monster damage
var hp_scale := 1.0          # multiplies monster health
var diff_id := "normal"
var diff := {}               # the Easy / Normal / Hard settings (GameData.DIFFICULTIES)
var survival_on := false     # hunger and thirst only drain on Hard
var replay := false          # replaying a chapter from chapter select: never overwrites the main save
var best_chapter := 0        # furthest chapter reached in the main campaign
var _beam: Node3D            # the column of light over "where to go next"
var _beam_mat: StandardMaterial3D
var _t_beam := 0.0
var chapter := 0
var progress := {}
var flags := {}
var campaign_seed := 0

var hour_seconds_day := 45.0
var hour_seconds_night := 60.0
var fog_noise := FastNoiseLite.new()
var flares := {}             # id -> {pos, until, node}
var trails := {}             # peer id -> Array of {pos, t}
var next_cid := 1
var next_flare := 1
var _loaded := {}
var _despawn := {}
var _t_spawn := 2.0
var _t_net := 0.0
var _t_clock := 0.0
var _t_story := 1.0
var _t_trail := 0.0
var _t_env := 0.0
var _t_threat := 0.0
var _t_ambient := 8.0
var _t_shot := -1.0
var _t_exit := -1.0
var _scare_cd := 0.0
var fire: FireSystem
const WEATHER := preload("res://scripts/game/weather.gd")   # preloaded: exported builds can miss class names
var weather                   # stormy nights: rain, lightning and thunder (scripts/game/weather.gd)
const TRAPS := preload("res://scripts/game/traps.gd")
var traps                     # steel traps the players set (scripts/game/traps.gd)
const CF2 := preload("res://scripts/game/cf2_monsters.gd")   # Cryptid Forest 2's new monsters
var cf2                       # their node (scripts/game/cf2_monsters.gd): see the API at the end of this file
const GEAR := preload("res://scripts/game/gear.gd")
var gear                      # Cryptid Forest 2's glow sticks, spikes and glow bolts everyone sees (scripts/game/gear.gd)
var _whisper_cd := {}         # peer id -> seconds until the trees may call their name again
var _t_whisper := 5.0
var _fog_warned := false
var _wind: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _heart: AudioStreamPlayer
# Act 2 events
var siege_left := -1.0       # seconds left in the farmhouse siege (-1 = not running)
var _siege_wave := 0.0
var _t_siege := 0.0
var _siege_near := false     # someone is at the farm while the siege is on (it pauses otherwise)
var ride_on := false         # the train is running
const MAX_BODIES := 220       # bodies with loot on them stay until taken (a good night is over 100); past this many, small old ones go
var ride_t := 0.0            # seconds since the whistle
var ride_len := 0.0          # metres the engine's nose travels before the end
var _ride_spawn := 3.0
var _ride_fx := 0
var _ride_end_sent := false
var _t_ride_sync := 0.0
var _boss_cid := 0
const RIDE_SPEED := 3.3      # slower than a dwarf runs: they keep up beside the train until they're shot or burned
var ride_speed := RIDE_SPEED
var ride_s0 := 0.0            # where along the track this ride starts (Hollow Creek's last ride: the station)
var ride_fade := true         # the screen fades out as the ride ends (into a tunnel)
const SAGA := preload("res://scripts/game/saga.gd")   # Cryptid Forest 2's story events (preloaded: exports)
var saga                      # (Cryptid Forest 2 only)
const RIDE_ACCEL := 0.6
var _players_node: Node3D
var _creatures_node: Node3D
var start_at := ""           # "deep": the Part 2 preview button starts everyone at the Deep Line's cage lift


func _ready() -> void:
	_watch_loading()
	if Settings.has_arg("slow-load"):   # --slow-load=SECS: pretend to be a very slow computer (tests)
		OS.delay_msec(int(float(Settings.arg("slow-load")) * 1000.0))
	_warm_bodies()
	var c: Dictionary = Net.campaign if not Net.campaign.is_empty() else Net.new_campaign()
	campaign_seed = int(c.get("seed", 1))
	diff_id = str(c.get("difficulty", "normal"))
	if Settings.has_arg("difficulty"):
		diff_id = Settings.arg("difficulty")
	diff = GameData.difficulty(diff_id)
	survival_on = bool(diff["survival"])
	replay = bool(c.get("replay", false))
	best_chapter = int(c.get("best", c.get("chapter", 0)))
	day = int(c.get("day", 1))
	hour = float(c.get("hour", 15.0))
	chapter = int(c.get("chapter", 0))
	progress = c.get("progress", {}).duplicate(true)
	flags = c.get("flags", {}).duplicate(true)
	_where = (c.get("where", {}) as Dictionary).duplicate(true)
	start_at = str(c.get("start_at", ""))   # (only ever in a throwaway copy: the main save never has it)
	if Settings.has_arg("start-at"):
		start_at = Settings.arg("start-at")
	if Settings.has_arg("hour") and not Engine.has_meta("p2_reload"):
		hour = float(Settings.arg("hour"))
	if Settings.has_arg("chapter") and not Engine.has_meta("p2_reload"):   # (not again when CF2 moves valley)
		chapter = int(Settings.arg("chapter"))
	assert(Story.CHAPTERS.size() == Story.P2)   # Part 2's chapter numbers start right after Part 1's
	if Settings.part2 and chapter < Story.P2:
		# Cryptid Forest 2 before it had chapters of its own (v0.12): Part 1's last chapter, with the Deep Line's
		# flags. Earl already told: on to the second chapter.
		chapter = Story.P2 + (1 if flags.has("earl_told") else 0)
	if Settings.part2 and chapter > Story.P2 + 1 and not Settings.has_arg("start-at"):
		start_at = ""   # (only Cryptid Forest 2's first two chapters start by the cage lift)
	if Settings.has_arg("day"):
		day = int(Settings.arg("day"))
	if Settings.has_arg("witch-wound"):   # screenshots: Granny Nell already wearing a bandage there (a WITCH_PARTS key)
		flags["witch_wound"] = Settings.arg("witch-wound")
		flags["witch_wound_day"] = day - 1
		flags["nell_hurt"] = true
	if Settings.has_arg("hour-seconds"):
		hour_seconds_day = float(Settings.arg("hour-seconds"))
		hour_seconds_night = hour_seconds_day
	daylight = World.daylight_at(hour)
	fog_noise.seed = campaign_seed + 99
	fog_noise.frequency = 0.09
	world = World.new()
	world.name = "World"
	add_child(world)
	world.build(campaign_seed, Story.map_of(chapter) if Settings.part2 else "hollow")
	smooth = SMOOTH.new()   # (after the world, which sets the anti-aliasing: this has the last word)
	smooth.set("world", world)
	add_child(smooth)
	fire = FireSystem.new()
	add_child(fire)
	fire.setup(self)
	weather = WEATHER.new()
	add_child(weather)
	weather.setup(self)
	traps = TRAPS.new()
	traps.name = "Traps"
	add_child(traps)
	traps.setup(self)
	if multiplayer.is_server():
		traps.restore(c.get("traps", []))
	cf2 = CF2.new()
	cf2.name = "CF2Monsters"   # (the same name on every computer: its RPCs need it)
	add_child(cf2)
	cf2.setup(self)
	gear = GEAR.new()
	gear.name = "Gear"
	add_child(gear)
	gear.setup(self)
	var lit: Array = c.get("beacons", [])
	for i in range(mini(lit.size(), world.beacons.size())):
		if bool(lit[i]):
			world.light_beacon(i, true)
	_players_node = Node3D.new()
	_players_node.name = "Players"
	add_child(_players_node)
	_creatures_node = Node3D.new()
	_creatures_node.name = "Creatures"
	add_child(_creatures_node)
	hud = Hud.new()
	add_child(hud)
	hud.setup(self)
	if world.deep:
		world.deep.setup(self)
	if Settings.part2:
		saga = SAGA.new()
		add_child(saga)
		saga.setup(self)
	Net.roster_changed.connect(_sync_players)
	Net.player_left.connect(_on_player_left)
	Profile.leveled_up.connect(func(_l: int, _u: Array) -> void:
		if local_player:
			local_player.refresh_loadout())
	_sync_players()
	_wind = Sfx.loop_2d("wind", -18.0)
	_crickets = Sfx.loop_2d("crickets", -80.0)
	_heart = Sfx.loop_2d("heartbeat", -80.0)
	_update_env(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# test helpers use timers that keep running while a solo game is paused
	if Settings.has_arg("screenshot"):
		get_tree().create_timer(float(Settings.arg("shot-delay", "10")), true).timeout.connect(_take_shot)
	if Settings.has_arg("map-png"):   # dev: the valley from above, with every named place, as a picture
		_map_png(Settings.arg("map-png"))
	if Settings.has_arg("exit-after"):
		get_tree().create_timer(float(Settings.arg("exit-after")), true).timeout.connect(get_tree().quit)
	if Settings.has_arg("meet"):   # --meet=hank: walk right up to someone (--meet-dist=1.6, --meet-talk: and talk to them)
		get_tree().create_timer(2.0, true).timeout.connect(func() -> void:
			var who = world.npcs.get(Settings.arg("meet"))
			if who == null or local_player == null:
				return
			var n: Node3D = who
			var d := float(Settings.arg("meet-dist", "1.6"))
			var way := -n.global_basis.z
			local_player.global_position = n.global_position + way * d + Vector3.UP * 0.1
			local_player.yaw = atan2(way.x, way.z)
			local_player.pitch = float(Settings.arg("meet-pitch", "-0.06"))
			if Settings.has_arg("meet-talk"):
				hud.open_dialogue(Settings.arg("meet")))
	if Settings.has_arg("test-return"):
		get_tree().create_timer(float(Settings.arg("test-return")), true).timeout.connect(func() -> void: Net.return_to_lobby())
	if Settings.has_arg("open-pause"):
		get_tree().create_timer(float(Settings.arg("open-pause")), true).timeout.connect(func() -> void: hud.toggle_pause())
	if Settings.has_arg("open-panel"):   # screenshots of a menu: shop:gun_store, shop:trading_post, rest, map, guide
		get_tree().create_timer(4.0, true).timeout.connect(func() -> void:
			var what := Settings.arg("open-panel")
			if what.begins_with("shop:"):
				hud.open_shop(what.substr(5))
			elif what == "map":
				hud.toggle_map()
			elif what == "guide":
				hud.toggle_inventory()
				hud.show_inv_tab("guide")
			else:
				hud.open_rest())
	if Settings.has_arg("bench-sweep"):   # --bench-sweep: what each effect costs (scripts/dev/bench_sweep.gd)
		var bs: Node = load("res://scripts/dev/bench_sweep.gd").new()
		bs.set("game", self)
		add_child(bs)
	if Settings.has_arg("bench"):   # --bench=SECS: how fast it draws (scripts/dev/bench.gd)
		var bn: Node = load("res://scripts/dev/bench.gd").new()
		bn.set("game", self)
		add_child(bn)
	if Settings.has_arg("probe"):
		var probe := Node.new()
		probe.set_script(load("res://scripts/dev/probe.gd"))
		add_child(probe)
	if Settings.has_arg("census"):
		var census := Node.new()
		census.set_script(load("res://scripts/dev/census.gd"))
		add_child(census)
	if Settings.has_arg("playthrough"):
		var bot := Node.new()
		bot.set_script(load("res://scripts/dev/playthrough.gd"))
		add_child(bot)
	if multiplayer.is_server():
		_mark_loaded(1)
	else:
		_client_loaded.rpc_id(1)


# ------------------------------------------------------------ players
func _sync_players() -> void:
	for id in Net.players:
		if not players.has(id):
			_spawn_player(int(id))
	for id in players.keys():
		if not Net.players.has(id):
			_on_player_left(id)
		else:
			(players[id] as Player).apply_summary(Net.players[id])


func _spawn_player(id: int) -> void:
	var p := Player.new()
	p.setup(id, self)
	var i := players.size()
	players[id] = p   # register first: the new player's _ready updates the roster, which re-enters here
	_players_node.add_child(p)
	var spawn := world.town_spawn + Vector3(cos(i * 1.3) * 2.0, 0.5, sin(i * 1.3) * 2.0)
	if start_at == "deep" and world.deep and world.locations.has("deep_top"):
		# the Part 2 preview: in the big tunnel, by the cage lift (friends in a row behind)
		var tf: Vector3 = world.deep.top_face
		spawn = (world.locations["deep_top"] as Vector3) + tf * (0.6 + 0.4 * (i % 2)) + tf.cross(Vector3.UP) * (1.2 * i)
		spawn.y = world.terrain.sample(spawn.x, spawn.z) + 0.5
	var back := _place_of(id)
	if not back.is_empty() and not Settings.has_arg("teleport"):
		spawn = Vector3(float(back[0]), float(back[1]) + 0.15, float(back[2]))
		p.yaw = float(back[3])
		if p.is_local:
			_back_at = spawn
	if p.is_local and Settings.has_arg("teleport") and world.locations.has(Settings.arg("teleport")):
		var at: Vector3 = world.locations[Settings.arg("teleport")]
		spawn = at if Settings.has_arg("exact") else at + Vector3(0, 0.0, 9.0)   # --exact: right on the spot
		spawn.y = (world.ground_y(at) if World.is_deep(at) else world.terrain.sample(spawn.x, spawn.z)) + 0.5
	p.global_position = spawn
	p.net_pos = spawn
	if p.is_local:
		local_player = p
		camera = p.camera
		var face := world.town_center - spawn
		if start_at == "deep" and world.deep:
			face = world.deep.top_cage - spawn
		if back.is_empty():
			p.yaw = atan2(-face.x, -face.z)
		elif back.size() > 4:
			p.pitch = float(back[4])
		if Settings.has_arg("look"):
			p.yaw = deg_to_rad(float(Settings.arg("look")))
		if Settings.has_arg("face") and world.locations.has(Settings.arg("face")):   # screenshots: look at a place
			var d: Vector3 = world.locations[Settings.arg("face")] - spawn
			p.yaw = atan2(-d.x, -d.z)
			p.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
		if Settings.has_arg("pitch"):
			p.pitch = deg_to_rad(float(Settings.arg("pitch")))


func _on_player_left(id: int) -> void:
	if players.has(id):
		var p: Player = players[id]
		players.erase(id)
		trails.erase(id)
		if is_instance_valid(p):
			if hud and started:
				hud.message("%s left the game." % p.player_name)
			p.queue_free()
		# they may have walked off with the journal: put a fresh one back at the camp
		if multiplayer.is_server() and progress.get("find_journal", false) == true and progress.get("return_sheriff", false) != true:
			for s in world.spots:
				if s["kind"] == "journal" and not s["available"]:
					_spot.rpc(s["id"], true)


func nearest_player(pos: Vector3, alive_only: bool) -> Player:
	var best: Player = null
	var bd := INF
	for id in players:
		var p: Player = players[id]
		if alive_only and not p.alive():
			continue
		if World.is_deep(p.global_position) != World.is_deep(pos):
			continue   # up top and down in the Deep Line are different worlds: nothing hunts through the rock
		var d := p.global_position.distance_squared_to(pos)
		if d < bd:
			bd = d
			best = p
	return best


# ------------------------------------------------------------ joining & world state
@rpc("any_peer", "call_remote", "reliable")
func _client_loaded() -> void:
	if multiplayer.is_server():
		_mark_loaded(multiplayer.get_remote_sender_id())


func _mark_loaded(id: int) -> void:
	_loaded[id] = true
	if id == 1:
		_begin()
		return
	Net.be_patient(id, false)   # they're in: notice quickly again if they drop out
	var state := {"day": day, "hour": hour, "chapter": chapter, "progress": progress, "flags": flags,
		"beacons": _beacon_states(), "spots": world.spots.map(func(s): return s["available"]),
		"doors": world.buildings.map(func(b): return b.door_open),
		"fire": _fire_states(), "now": now, "siege": siege_left, "ride": ride_t if ride_on else -1.0,
		"waited": _waited_day}
	_world_state.rpc_id(id, state)
	if world.deep:
		world.deep.send_chalk(id)   # a friend who joins late sees the chalk arrows too
	traps.send_to(id)
	gear.send_state(id)   # and the glow sticks, spikes and glow bolts
	for cid in creatures:
		var cr: Creature = creatures[cid]
		_spawn_c.rpc_id(id, cid, cr.type, cr.global_position, cr.max_hp / float(cr.cfg["hp"]))
		if cr.state == Creature.DEAD:
			_cstates.rpc_id(id, [[cid, cr.global_position, cr.yaw, cr.state, cr.net_flags()]])


@rpc("authority", "call_remote", "reliable")
func _world_state(s: Dictionary) -> void:
	Net.be_patient(1, false)
	day = int(s["day"])
	hour = float(s["hour"])
	chapter = int(s["chapter"])
	progress = s["progress"]
	flags = s["flags"]
	var b: Array = s["beacons"]
	for i in range(b.size()):
		if bool(b[i]):
			world.light_beacon(i, true)
	var sp: Array = s["spots"]
	for i in range(sp.size()):
		world.set_spot_available(i, bool(sp[i]))
	var dr: Array = s["doors"]
	for i in range(dr.size()):
		if bool(dr[i]):
			(world.buildings[i] as Building).set_door(true)
	for e in s.get("fire", []):
		fire.apply_cell(int(e[0]), int(e[1]), float(e[2]) - float(s.get("now", now)) + now)
	siege_left = float(s.get("siege", -1.0))
	_waited_day = int(s.get("waited", -1))
	world.show_ufo(siege_left >= 0.0)
	_begin()
	if float(s.get("ride", -1.0)) >= 0.0:
		_ride_begin(float(s["ride"]))


func _begin() -> void:
	started = true
	if Settings.has_arg("slow-start"):   # --slow-start=SECS: a slow computer stalls again just after loading (tests)
		_later(1.5, func() -> void: OS.delay_msec(int(float(Settings.arg("slow-start")) * 1000.0)))
	if Settings.has_arg("probe"):
		print("PROBE start: chapter=%d (%s) flags=%s" % [chapter, chapter_title(), str(flags.keys())])
	# A save made mid-ride (or a host who quit mid-ride): blow the whistle again.
	if multiplayer.is_server() and not ride_on:
		for o in _chapter()["objectives"]:
			if str(o.get("then", "")) == "ride" or str(o["type"]) == "ride":
				progress.erase(str(o["id"]))
		flags.erase("aboard")
		flags.erase("ride_moth")
		flags.erase("ride_bigfoot")
	var ch: Dictionary = Story.chapter_at(chapter)
	if Settings.part2:
		hud.big_title("Survive Cryptid Forest", "Part 2, chapter %d: %s" % [Story.chapter_number(chapter), str(ch["title"])])
		hud.narrate(str(ch["intro"]))
		if bool(ch.get("soon", false)):
			_later(9.0, func() -> void: hud.message("To be continued! The next chapters of Part 2 are on the way.", Color(0.95, 0.85, 0.45), 10.0))
	elif start_at == "deep":
		hud.big_title("Survive Cryptid Forest", "Part 2: The Deep Line")
		hud.narrate("Earl's friend Wade went missing in these woods. Inside this old railway tunnel, a little red lamp glows in an iron cage. It's a lift, down to the Deep Line under the mountain. Step in and press E.")
	else:
		hud.big_title("Hollow Creek", "Day %d" % day)
		hud.narrate(str(ch["intro"]))
	# one thing at a time: story first, then the keys, then the Easy-mode gift
	_later(5.0, func() -> void:
		hud.message("Keys:  WASD walk  ·  Mouse look  ·  Left click shoot  ·  E use  ·  F flashlight  ·  Tab pack  ·  Esc menu", Color(0.85, 0.85, 0.8), 14.0))
	if chapter > 0 or progress.get("talk_sheriff", false) == true:
		_later(11.0, _easy_kit)   # otherwise the Sheriff hands it over when you first meet her
	_story_world()
	_later(0.8, _settle_in)
	if replay:
		hud.message("Replaying this chapter. Your main campaign is safe.", Color(0.7, 0.9, 1.0), 8.0)
	if multiplayer.is_server():
		if not replay:
			_bodies_back(Net.campaign.get("bodies", []))
		_debug_spawns()
	if Settings.has_arg("search-test") and local_player:
		_search_test()  # runs on joiners too
	if saga:
		saga.begin()


## Dev (--map-png=PATH): the map tab's picture of the ground, 3x, with the track, buildings and named places.
func _map_png(path: String) -> void:
	var mv = load("res://scripts/game/map_view.gd").new()
	mv.game = self
	mv._build()
	var img: Image = mv._tex.get_image()
	mv.free()
	var k := 3
	img.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	var half := Terrain.SIZE * 0.5
	var px := func(p: Vector3) -> Vector2i: return Vector2i(int((p.x + half) / Terrain.RES * k), int((p.z + half) / Terrain.RES * k))
	var dot := func(p: Vector3, c: Color, r: int) -> void:
		var q: Vector2i = px.call(p)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if q.x + dx >= 0 and q.y + dy >= 0 and q.x + dx < img.get_width() and q.y + dy < img.get_height():
					img.set_pixel(q.x + dx, q.y + dy, c)
	for tp in world.track_pts:
		dot.call(tp, Color(0.1, 0.1, 0.1), 1)
	for b in world.buildings:
		dot.call((b as Building).global_position, Color(0.8, 0.5, 0.2), 4)
	for key in world.locations:
		var p: Vector3 = world.locations[key]
		if not World.is_deep(p):
			dot.call(p, Color(1, 0.1, 0.6), 2)
			print("MAP %s %s h=%.1f" % [key, str(px.call(p)), p.y])
	img.save_png(path)
	print("MAP saved ", path)


## Runs cb after t seconds of game time; dropped if you leave the game first.
func _later(t: float, cb: Callable) -> void:
	var tm := Timer.new()
	tm.one_shot = true
	tm.wait_time = t
	add_child(tm)
	tm.timeout.connect(func() -> void:
		cb.call()
		tm.queue_free())
	tm.start()


func snapshot() -> Dictionary:
	return {"seed": campaign_seed, "day": day, "hour": hour, "chapter": chapter, "progress": progress,
		"flags": flags, "beacons": _beacon_states(), "difficulty": diff_id,
		"best": maxi(best_chapter, chapter), "replay": replay, "traps": traps.states() if traps.on_this_map() and not replay else [],
		"bodies": _body_list(), "where": _where.duplicate(true), "saved": Time.get_datetime_string_from_system(false, true)}.merged({"start_at": start_at, "part": 2} if start_at != "" and (replay or Settings.part2) and (not Settings.part2 or chapter <= Story.P2 + 1) else {})


## The bodies nobody has skinned yet, for the save: [kind, x, y, z, facing, arrows in it, other ammo in it].
func _body_list() -> Array:
	var out := []
	if replay or not traps.on_this_map():
		return out
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.state == Creature.DEAD and c.has_loot():
			var p := c.position   # (not global_position: this also runs while the game is being closed)
			out.append([c.type, snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(c.yaw, 0.01), c.arrows_in, c.get_meta("ammo_in", {})])
	return out


# ------------------------------------------------------------ carrying on where you were
## The host saves the world every SAVE_EVERY seconds, when it's paused, when you switch to another program, and when the
## game closes (as well as at dawn and after every goal). Everyone's place is in it: {"map", "host": [x, y, z, facing,
## looking up or down], a friend's name: the same}.
const SAVE_EVERY := 20.0
var _t_save := SAVE_EVERY
var _where := {}
var _closing := false            # the game is being closed: everything in it has gone already
var _back_at := Vector3.INF      # (each computer) where you carried on from


## Host: where everybody stands. Not on the train, a ladder or the cave's boat, nor while they're down or in the air: then the
## place from a moment before counts.
func _note_places() -> void:
	if not started or ride_on or _closing or not traps.on_this_map() or (world.deep and world.deep.has_method("boat_moving") and world.deep.boat_moving()):
		return
	if str(_where.get("map", "")) != world.map:
		_where = {"map": world.map}
	for id in players:
		var p: Player = players[id]
		if not p.alive() or p.riding or p.net_ride or p.climbing:
			continue
		var at := p.global_position
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.7, GameData.L_WORLD)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		_where[_place_key(id)] = [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), snappedf(p.yaw, 0.01), snappedf(p.pitch, 0.01)]


func _place_key(id: int) -> String:
	return "host" if id == 1 else "friend " + str(Net.players.get(id, {}).get("name", ""))


## Where this player was when the game was saved: [x, y, z, facing, looking up or down], or [] (a new story, a replay, another valley).
func _place_of(id: int) -> Array:
	if replay or str(_where.get("map", "")) != world.map or (bool(_chapter().get("arrive", false)) and not flags.has("arrived")):
		return []
	var e = _where.get(_place_key(id), [])
	return e if e is Array and (e as Array).size() >= 4 else []


## A moment after you carry on: if something is in the way there now (a newer version moved a wall), out to open ground.
func _settle_in() -> void:
	var me := local_player
	if me == null or _back_at == Vector3.INF:
		return
	var said := "You're right where you left off.  %s" % clock_text().replace("DAY", "Day")
	var q := PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP * 0.6, me.global_position + Vector3.DOWN * 3.0, GameData.L_WORLD)
	if me.global_position.y < _back_at.y - 3.0 or get_world_3d().direct_space_state.intersect_ray(q).is_empty() or me._ways_out(me.global_position) == 0:
		if me.unstick() == "" or me.global_position.y < _back_at.y - 30.0:
			me.global_position = world.town_spawn + Vector3.UP * 0.5
		said = clock_text().replace("DAY", "Day")
	hud.message(said, Color(0.75, 0.95, 0.7), 7.0)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and started and not _closing and _t_save < SAVE_EVERY - 1.0:
		save_campaign()


## Host, as the game starts: what you shot last time still lies there.
func _bodies_back(list: Array) -> void:
	for e in list:
		if not e is Array or (e as Array).size() < 5 or not GameData.CREATURES.has(str(e[0])) or creatures.size() > MAX_BODIES + 20:
			continue
		var cid := next_cid
		next_cid += 1
		_spawn_c.rpc(cid, str(e[0]), Vector3(float(e[1]), float(e[2]) + 0.1, float(e[3])), 1.0)
		var c: Creature = creatures.get(cid)
		if c == null:
			continue
		c.lie_dead(float(e[4]))
		c.arrows_in = int(e[5]) if (e as Array).size() > 5 else 0
		if (e as Array).size() > 6 and e[6] is Dictionary and not (e[6] as Dictionary).is_empty():
			c.set_meta("ammo_in", (e[6] as Dictionary).duplicate())


func save_campaign() -> void:
	_t_save = SAVE_EVERY
	if local_player:
		local_player.save_survival()
	Profile.save_profile()
	# Net.is_host(), not multiplayer.is_server(): after a client leaves (or the host quits) the peer is
	# already offline, which counts as "server", and the host's world would overwrite this computer's save.
	if Net.is_host() and not replay:
		_note_places()
		Net.save_campaign(snapshot())


func _beacon_states() -> Array:
	return world.beacons.map(func(b): return b["lit"])


func _exit_tree() -> void:
	get_tree().paused = false
	_closing = true
	if started:
		save_campaign()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ------------------------------------------------------------ main loop
## "Loading Hollow Creek..." (Net.show_loading) stays up until the game has drawn a few frames, so the
## first-time work on the graphics card happens behind it, not on a frozen picture. A timer that runs even
## while paused takes it away (Esc during loading pauses a solo game: the screen used to stay up for good),
## and after two minutes it goes whatever happens, so nobody is ever stuck behind it.
var _load_t0 := Time.get_ticks_msec()
var _load_ticks := 0


func _watch_loading() -> void:
	var lt := Timer.new()
	lt.process_mode = Node.PROCESS_MODE_ALWAYS
	lt.wait_time = 0.1
	add_child(lt)
	lt.timeout.connect(func() -> void:
		_load_ticks += 1
		if (started and _load_ticks > 3) or _load_ticks > 1200:
			Net.hide_loading()
			print("Game ready in %d ms%s" % [Time.get_ticks_msec() - _load_t0, "" if started else " (not started: loading screen taken away anyway)"])
			lt.queue_free())
	lt.start()


## A safety net for older Macs: if the game runs at under SLOW_FPS for 20 s of play (in front, after the
## first seconds), it switches to Low graphics on the spot (and from now on), and if it's still slow,
## draws the picture a little smaller. --fake-fps=N pretends (tests; nothing is saved then).
const SLOW_FPS := 24.0
const SMOOTH := preload("res://scripts/game/smooth.gd")
var smooth: Node   # keeps it at 60 (draws the 3D picture smaller or bigger)
var _fps_wait := 40.0    # (the first start after installing: the Mac is still preparing the graphics)
var _fps_t := 0.0
var _fps_frames := 0
var _fps_lowest := false


func _watch_speed(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or not started or _fps_lowest:
		return
	if Settings.has_arg("fake-fps"):
		_fps_wait = minf(_fps_wait, 8.0)
	elif smooth and smooth.can_do_more():   # (it has ways of its own left to speed things up: let it)
		_fps_t = 0.0
		_fps_frames = 0
	if _fps_wait > 0.0 or not (get_window().has_focus() or Settings.has_arg("fake-fps")):
		_fps_wait = maxf(_fps_wait - delta, 0.0)
		_fps_t = 0.0
		_fps_frames = 0
		return
	_fps_t += delta
	_fps_frames += 1
	if _fps_t < 20.0:
		return
	var fps := float(_fps_frames) / _fps_t
	var fake := Settings.has_arg("fake-fps")
	if fake:
		fps = float(Settings.arg("fake-fps"))
	_fps_t = 0.0
	_fps_frames = 0
	if fps >= SLOW_FPS:
		if not fake:
			Settings.ran_fine()
		return
	print("Running slowly: %.0f fps at quality %d" % [fps, Settings.quality])
	if Settings.quality > 0:
		world.apply_low()
		if fake:
			Settings.quality = 0
		else:
			Settings.go_low()
		smooth.refresh()
		hud.message("The game was running slowly on this computer, so it switched to simpler graphics (Low)%s. You can change this in Settings." % (" for now" if Settings.slow_runs < 3 else ""),
			Color(0.85, 0.85, 0.8), 9.0)
	else:
		_fps_lowest = true
		world.apply_lowest()
		hud.message("Still running slowly: the picture is drawn a little smaller to keep it smooth.", Color(0.85, 0.85, 0.8), 7.0)


func _process(delta: float) -> void:
	_watch_speed(delta)
	now += delta
	_advance_time(delta)
	_t_env -= delta
	if _t_env <= 0.0:
		_t_env = 0.1
		_update_env(false)
	_t_threat -= delta
	if _t_threat <= 0.0:
		_t_threat = 0.2
		_update_threat()
	_ambience(delta)
	_t_beam -= delta
	if _t_beam <= 0.0:
		_t_beam = 0.4
		_update_beam()
		_update_side_beam()
	for id in flares:
		var f: Dictionary = flares[id]
		if is_instance_valid(f["node"]):
			var l: OmniLight3D = (f["node"] as Node3D).get_node_or_null("Light")
			if l:
				l.light_energy = 3.0 + sin(now * 23.0) * 0.6 + sin(now * 7.0) * 0.4
	world.animate(now)
	if saga:
		saga.tick(delta)
	if world.town_fire:
		Mats.flicker(world.town_fire, now)
	for b in world.beacons:
		if b["fire"]:
			Mats.flicker(b["fire"], now + 3.0)
	_t_detail -= delta
	if _t_detail <= 0.0:
		_t_detail = 0.5
		_body_detail()
	_debug_tick(delta)


func _physics_process(delta: float) -> void:
	# the train moves in physics frames, before the players riding it (they're our children)
	if ride_on:
		_ride_step(delta)
	if not multiplayer.is_server() or not started:
		return
	_t_net -= delta
	if _t_net <= 0.0:
		_t_net = 1.0 / 12.0
		_send_creature_states()
	_t_clock -= delta
	if _t_clock <= 0.0:
		_t_clock = 2.0
		_clock.rpc(day, hour)
		_note_places()
	_t_save -= delta
	if _t_save <= 0.0 and not ride_on:
		save_campaign()
	_t_trail -= delta
	if _t_trail <= 0.0:
		_t_trail = 1.5
		_trail_tick()
	_t_spawn -= delta
	if _t_spawn <= 0.0:
		_t_spawn = 2.5
		_spawn_tick()
	_t_story -= delta
	if _t_story <= 0.0:
		_t_story = 1.0
		_check_story()
	_t_siege -= delta
	if _t_siege <= 0.0:
		_t_siege = 0.5
		_siege_tick(0.5)
	if ride_on:
		_ride_host(delta)
	if world.deep:
		world.deep.host_tick(delta)
	if saga:
		saga.host_tick(delta)
	for id in flares.keys():
		if now > float(flares[id]["until"]):
			_flare_out.rpc(id)
	_t_whisper -= delta
	if _t_whisper <= 0.0:
		_t_whisper = 3.0
		_whisper_tick()


func _advance_time(delta: float) -> void:
	if not started:
		return
	var prev := hour
	var hs := hour_seconds_day if (hour >= DAWN and hour < NIGHT_START) else hour_seconds_night
	hour += delta / hs
	if hour >= 24.0:
		hour -= 24.0
	if multiplayer.is_server():
		if prev < DAWN and hour >= DAWN:
			day += 1
			_new_day.rpc(day)
		if prev < NIGHT_START and hour >= NIGHT_START:
			_nightfall.rpc()
	daylight = World.daylight_at(hour)
	aggression = minf(1.0 + 0.12 * (day - 1), 2.0) * float(diff["aggression"])
	var base := (1.0 + 0.07 * (day - 1)) * (1.0 + 0.15 * maxf(players.size() - 1, 0))
	difficulty = base * float(diff["monster_damage"])
	hp_scale = base * float(diff["monster_hp"])


func _fog_at(d: int, h: float) -> float:
	var morning := smoothstep(4.0, 6.0, h) * (1.0 - smoothstep(8.0, 10.0, h)) * 0.6
	var n := fog_noise.get_noise_1d(d * 24.0 + h) * 0.5 + 0.5
	var bank := smoothstep(0.58, 0.82, n) * 0.85
	if h > 7.0 and h < 17.0:
		bank *= 0.4
	return clampf(maxf(morning, bank), 0.0, 1.0)


func refresh_night_vision() -> void:
	_update_env(false)


func _update_env(force: bool) -> void:
	var nv := local_player != null and local_player.goggles_on and not local_player.thermal
	world.night_vision = nv
	world.thermal = local_player != null and local_player.goggles_on and local_player.thermal
	hud.set_night_vision(nv, world.thermal)
	var target_fog := _fog_at(day, hour)
	fog_amount = target_fog if force else lerpf(fog_amount, target_fog, 0.05)
	visibility = lerpf(0.6, 1.25, daylight) * (1.0 - fog_amount * 0.5)
	weather.update_env(force)   # a storm, from the seed, the day and the hour like the fog (sets world.storm)
	world.dark_k = 1.0 if local_player != null and World.is_deep(local_player.global_position) else 0.0
	world.dark_floor = 0.035 if diff_id == "easy" else 0.01
	world.below = 0.0
	if world.gorge and local_player:
		var eye := local_player.global_position
		if world.gorge.inside(eye.x, eye.z, 2.0):
			world.below = smoothstep(Terrain.CINDER_LIFT, Terrain.CINDER_LIFT - 10.0, eye.y)
	world.set_time(hour, fog_amount)
	if started and fog_amount > 0.5 and not _fog_warned:
		_fog_warned = true
		hud.message("A thick fog rolls down off the ridges. You can barely see your hand.", Color(0.75, 0.8, 0.85), 6.0)
	elif fog_amount < 0.3:
		_fog_warned = false


func _update_threat() -> void:
	var th := 0.0
	var ch := 0.0
	var hs := 0.0
	if local_player:
		var lp := local_player.global_position
		for cid in creatures:
			var c: Creature = creatures[cid]
			if c.group == "prey" or c.group == "tailypo" or c.state == Creature.DEAD:
				continue   # (the Tailypo is spooky, not dangerous: no heartbeat)
			var d := c.global_position.distance_to(lp)
			hs = maxf(hs, c.hush())
			var w := 1.0 if c.group == "stalker" else 0.55
			th = maxf(th, clampf(1.0 - (d - 6.0) / 40.0, 0.0, 1.0) * w)
			if c.state == Creature.CHASE or c.state == Creature.ATTACK:
				ch = maxf(ch, clampf(1.0 - (d - 4.0) / 26.0, 0.0, 1.0) * (1.0 if c.group == "stalker" else 0.7))
		if local_player.downed:
			th = maxf(th, 0.6)
	threat = lerpf(threat, th, 0.3)
	hush = lerpf(hush, hs, 0.12)
	chase = lerpf(chase, ch, 0.4)
	var in_town := local_player != null and world.in_town(local_player.global_position)
	var under := local_player != null and World.is_deep(local_player.global_position)
	Music.set_mood(0.0 if under else daylight, threat, chase, in_town)   # (down the Deep Line it's always night)
	_heart.volume_db = linear_to_db(maxf(0.0005, threat * 0.6 + chase * 0.6)) - 4.0
	_heart.pitch_scale = 1.0 + chase * 0.7 + threat * 0.2
	var night := 1.0 - daylight
	_crickets.volume_db = linear_to_db(maxf(0.0005, night * (1.0 - clampf(threat * 2.0, 0.0, 1.0)) * 0.35 * (1.0 - weather.rain) * (1.0 - hush)))
	for f in world.frogs:
		f.volume_db = _crickets.volume_db - 2.0
	_wind.volume_db = -20.0 + fog_amount * 6.0 + (1.0 - daylight) * 2.0 + weather.rain * 5.0 - hush * 22.0
	if under:   # no wind and no crickets 48 m under the mountain
		_wind.volume_db = -60.0
		_crickets.volume_db = -80.0


func _ambience(delta: float) -> void:
	_scare_cd -= delta
	_t_ambient -= delta
	if _t_ambient > 0.0 or local_player == null or hush > 0.35:
		return
	_t_ambient = randf_range(14.0, 35.0)
	var lp := local_player.global_position
	if World.is_deep(lp):
		return   # (the Deep Line makes its own noises: deep.gd)
	var a := randf() * TAU
	var p := lp + Vector3(cos(a), 0.0, sin(a)) * randf_range(20.0, 45.0)
	p.y = world.terrain.sample(p.x, p.z) + 4.0
	if daylight < 0.4:
		if randf() < 0.5:
			Sfx.play_at("owl" if randf() < 0.55 else "nightbird", p, -6.0, randf_range(0.95, 1.05), 80.0)
		elif threat > 0.2 or randf() < 0.3:
			Sfx.play_at("snap", p, -2.0, randf_range(0.8, 1.2), 50.0)
	else:
		Sfx.play_at("bird" if randf() < 0.75 else "raven", p, -6.0, randf_range(0.95, 1.05), 70.0)


# ------------------------------------------------------------ resting in a cabin bed
## Press E at a bed: "Wait until dark" (any time in the day, to hunt the night monsters) or
## "Sleep until morning" (evening and night; Easy: any time after noon). Everyone has to be inside.
func can_sleep() -> bool:
	if _waited_day == day and hour >= 12.0 and hour < SLEEP_AFTER_WAIT:
		return false   # you waited for the dark to go hunting: some of the night has to pass first
	var from := 12.0 if diff_id == "easy" else 17.0
	return hour >= from or hour < DAWN - 0.2


const SLEEP_AFTER_WAIT := 22.0
var _waited_day := -1


func can_wait_dark() -> bool:
	return hour >= DAWN and hour < NIGHT_START - 1.0


func request_sleep() -> void:
	request_rest("morning")


## mode: "morning" (sleep until dawn) or "dark" (wait until nightfall).
func request_rest(mode: String) -> void:
	_rest_req.rpc_id(1, mode)


@rpc("any_peer", "call_local", "reliable")
func _rest_req(mode: String) -> void:
	if not multiplayer.is_server() or not started:
		return
	var who := _sender()
	if siege_left >= 0.0 or ride_on:
		_sleep_msg.rpc_id(who, "You can't rest now. Not with them out there!")
		return
	if mode == "dark" and not can_wait_dark():
		_sleep_msg.rpc_id(who, "It's already getting dark.")
		return
	if mode != "dark" and not can_sleep():
		_sleep_msg.rpc_id(who, "It's too early to sleep. You can sleep from 10 at night." if _waited_day == day else "It's too early to sleep. You can wait until dark instead.")
		return
	for pid in players:
		var p: Player = players[pid]
		if not p.downed and world.building_at(p.global_position + Vector3.UP * 0.5) == null and not world.by_lit_fire(p.global_position, 8.0) \
				and not world.under_cover(p.global_position):   # (the fire tower's cab has a bed too)
			_sleep_msg.rpc_id(who, "Everyone has to be inside or by a lit signal fire first. %s is still out." % p.player_name)
			return
	_rest_fx.rpc(mode)
	if mode == "dark":
		# a little before nightfall: the normal clock then brings the night (and its warning)
		hour = NIGHT_START - 0.25
	else:
		# just before dawn: the normal sunrise code then starts the new day, saves, and refills the crates
		hour = DAWN - 0.02
	_clock.rpc(day, hour)


@rpc("authority", "call_local", "reliable")
func _sleep_msg(text: String) -> void:
	hud.message(text, Color(0.85, 0.85, 0.8), 4.0)


@rpc("authority", "call_local", "reliable")
func _rest_fx(mode: String) -> void:
	if mode == "dark":
		_waited_day = day
	hud.rest_fade(mode)
	if local_player and not local_player.downed:
		local_player.stamina = local_player.stamina_max
		if mode != "dark":
			local_player.hp = local_player.max_hp   # a night's sleep heals you


# ------------------------------------------------------------ money from the Sheriff
## Everyone gets paid (not just whoever fired the last shot), so friends never fight over a kill.
@rpc("authority", "call_local", "reliable")
func _paid(amount: int, reason: String) -> void:
	if amount <= 0:
		return
	Profile.money += amount
	Profile.save_profile()
	Profile.changed.emit()   # an open shop updates its money and "Need $X"
	Sfx.play("coin", -8.0)
	if reason == "bounty" and not _bounty_told:
		_bounty_told = true
		hud.message("+$%d  The Sheriff pays a reward for every monster you stop. Spend it at Hank's and Mae's." % amount, Color(0.6, 0.95, 0.55), 8.0)
	else:
		hud.message("+$%d  %s" % [amount, "Reward from the Sheriff" if reason == "bounty" else reason], Color(0.6, 0.95, 0.55), 3.5)


var _bounty_told := false


## True if an unfinished goal of this chapter still needs this item (Silas's deer hide): never sell it.
func story_keeps(item: String) -> bool:
	if item == "witch_skin" or item == "tailypo_tail":
		return true
	for o in _chapter()["objectives"]:
		if progress.get(o["id"], false) == true:
			continue
		if item in o.get("keep", []) or item in o.get("needs", []) or item in o.get("consume", []):
			return true
	return false

var _trophy_told := false


# ------------------------------------------------------------ clock & day events
@rpc("authority", "call_remote", "unreliable")
func _clock(d: int, h: float) -> void:
	day = d
	if absf(h - hour) > 0.05 and absf(h - hour) < 23.0:
		hour = h


@rpc("authority", "call_local", "reliable")
func _new_day(d: int) -> void:
	day = d
	hud.big_title("DAY %d" % d, "You survived the night.")
	Sfx.play("dawn", -6.0)
	Profile.days_survived_best = maxi(Profile.days_survived_best, d - 1)
	if local_player and local_player.alive():
		Profile.add_xp(80)
		hud.message("+80 XP  Survived the night", Color(0.95, 0.8, 0.4))
	if multiplayer.is_server():
		for s in world.spots:
			if s["kind"] != "journal" and not s["available"]:
				_spot.rpc(s["id"], true)
		# a tail nobody picked up: the Tailypo crept back for it in the night
		if flags.has("tail_at"):
			flags.erase("tail_at")
			_story.rpc(chapter, progress, flags)
			_later(4.0, func() -> void:
				announce("In the night, something crept back for the long tail left lying in the woods.", TAIL_COL))
		# the morning after a silver bullet hurt the Hollow Witch, Granny Nell is wearing a bandage
		if flags.has("witch_wound") and not flags.has("nell_hurt") and not flags.has("nell_clue") and d > int(flags.get("witch_wound_day", d)):
			flags["nell_hurt"] = true
			_story.rpc(chapter, progress, flags)
			_later(6.0, func() -> void:
				announce("Someone in Hollow Creek is wearing a fresh bandage this morning...", Color(0.82, 0.76, 0.95)))
	save_campaign()


@rpc("authority", "call_local", "reliable")
func _nightfall() -> void:
	_t_prowl = 15.0   # the first pack comes looking soon after dark
	hud.message("Night is coming. Go inside, or stay near a fire.", Color(0.7, 0.75, 1.0), 6.0)
	if chapter == 8:
		_later(8.0, func() -> void:
			hud.message("Lights are dancing near the tracks. They look like train lamps. Don't follow them! Fire scares them off.", Color(0.75, 0.9, 1.0), 9.0))
	Sfx.play("night", -4.0)


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	var ampm := "AM" if h < 12 else "PM"
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	return "DAY %d  ·  %d:%02d %s" % [day, h12, m, ampm]


# ------------------------------------------------------------ story
func story_ctx() -> Dictionary:
	return {"chapter": chapter, "progress": progress, "flags": flags, "items": Profile.items, "easy": diff_id == "easy", "part2": Settings.part2}


func _chapter() -> Dictionary:
	return Story.chapter_at(chapter)


func chapter_title() -> String:
	var t := "Chapter %d: %s" % [Story.chapter_number(chapter), str(_chapter()["title"])]
	return ("Part 2  ·  " + t) if Settings.part2 else t


func player_count() -> int:
	return players.size()


func objectives() -> Array:
	var out: Array = []
	for o in _chapter()["objectives"]:
		var text := str(o["text"])
		match str(o["type"]):
			"light":
				text += " (%d/%d)" % [_lit_count(), int(o["count"])]
			"day":
				text += " (Day %d)" % day
			"deliver":
				text += " (%d/%d)" % [int(progress.get(str(o["id"]) + "_n", 0)), goal_count(o)]
			"siege":
				if siege_left >= 0.0:
					text += " (%d:%02d left)" % [int(siege_left) / 60, int(siege_left) % 60]
		out.append({"text": text, "done": progress.get(o["id"], false) == true})
	for side: Dictionary in side_steps():
		out.append({"text": str(side["text"]), "done": false, "side": true})
	return out


func _lit_count() -> int:
	var n := 0
	for b in world.beacons:
		if b["lit"]:
			n += 1
	return n


func markers() -> Array:
	var out: Array = []
	out.append({"pos": world.town_center, "kind": "town", "label": "Hollow Creek"})
	# one diamond only: wherever NEXT and the yellow light point
	var ns := next_step()
	if ns["pos"] != Vector3.INF:
		out.append({"pos": ns["pos"], "kind": "objective", "label": ""})
	var ss := side_step()
	if not ss.is_empty() and ss["pos"] != Vector3.INF:
		out.append({"pos": ss["pos"], "kind": "side", "label": ""})
	for b in world.beacons:
		out.append({"pos": b["pos"], "kind": "beacon_lit" if b["lit"] else "beacon", "label": "Signal fire"})
	for i in range(world.buildings.size()):
		var bl: Building = world.buildings[i]
		if bl.kind == "cabin" and local_player and bl.global_position.distance_to(local_player.global_position) < 160.0:
			out.append({"pos": bl.global_position, "kind": "cabin", "label": "Cabin"})
	for id in players:
		var p: Player = players[id]
		if p.downed and p != local_player:
			out.append({"pos": p.global_position, "kind": "player_down", "label": p.player_name})
	return out


func request_objective(id: String) -> void:
	_obj_req.rpc_id(1, id)


func request_flag(f: String) -> void:
	_flag_req.rpc_id(1, f)


@rpc("any_peer", "call_local", "reliable")
func _obj_req(id: String) -> void:
	if not multiplayer.is_server():
		return
	for o in _chapter()["objectives"]:
		if str(o["id"]) == id and progress.get(id, false) != true:
			_complete(id, _sender())
			return


@rpc("any_peer", "call_local", "reliable")
func _flag_req(f: String) -> void:
	if multiplayer.is_server():
		set_flag(f, _sender())


## Host: set a story flag on behalf of player `by` (who gets the credit).
func set_flag(f: String, by: int) -> void:
	var fresh := not flags.has(f)
	if f == "witch_free" and not flags.has("witch_skin"):
		return   # only this campaign's own white skin can be burned
	flags[f] = true
	if fresh:
		_side_flag(f, by)
	_story.rpc(chapter, progress, flags)
	if fresh:
		_check_story(by)   # a "flag" goal is done at once


func _complete(id: String, by: int) -> void:
	progress[id] = true
	var text := id
	for o in _chapter()["objectives"]:
		if str(o["id"]) == id:
			text = str(o["text"])
			_after_goal(o)
	var who := Net.player_name(by) if by > 0 else ""
	announce("Objective complete: %s%s" % [text, ("  (%s)" % who) if who != "" else ""], Color(0.95, 0.8, 0.4))
	_award.rpc(50, "Objective")
	var all_done := true
	for o in _chapter()["objectives"]:
		if progress.get(o["id"], false) != true:
			all_done = false
	if all_done and chapter < Story.last_chapter(Settings.part2):
		chapter += 1
		_award.rpc(150, "Chapter complete")
		if not replay:
			_paid.rpc(GameData.CHAPTER_PAY, "The Sheriff pays you for your help")
		_story.rpc(chapter, progress, flags)
		_new_chapter.rpc(chapter)
	else:
		_story.rpc(chapter, progress, flags)
	save_campaign()


func _check_story(by: int = 0) -> void:
	# "Survive the night", "reach day N" and the signal fires only count once every goal before them is
	# done: sleeping before you've met Silas mustn't finish his chapter.
	var first := true
	for o in _chapter()["objectives"]:
		var id := str(o["id"])
		if progress.get(id, false) == true:
			continue
		match str(o["type"]):
			"visit":
				var at: Vector3 = world.locations[o["location"]]
				for pid in players:
					if (players[pid] as Player).global_position.distance_to(at) < float(o["radius"]):
						_complete(id, pid)
						return
			"survive":
				if first:
					var key := id + "_start"
					if not progress.has(key):
						progress[key] = day
					elif day > int(progress[key]):
						_complete(id, 0)
						return
			"day":
				if first and day >= int(o["count"]):
					_complete(id, 0)
					return
			"light":
				if first and _lit_count() >= int(o["count"]):
					_complete(id, 0)
					return
			"flag":
				if flags.has(str(o["flag"])):
					_complete(id, by)
					return
		first = false


@rpc("authority", "call_local", "reliable")
func _story(ch: int, prog: Dictionary, fl: Dictionary) -> void:
	chapter = ch
	progress = prog
	flags = fl
	_story_world()


@rpc("authority", "call_local", "reliable")
func _new_chapter(ch: int) -> void:
	chapter = ch
	var c: Dictionary = _chapter()
	_story_world()
	if saga and Story.map_of(ch) != world.map:
		# Cryptid Forest 2: this chapter happens in the other valley. The host saves, and everyone loads it.
		hud.big_title("Chapter %d" % Story.chapter_number(ch), str(c["title"]))
		if multiplayer.is_server():
			saga.new_chapter(ch)
		return
	if bool(c.get("soon", false)):
		# "to be continued": let everyone see what just happened first (the blast, the open tunnel)
		_later(8.0, func() -> void: hud.show_ending(ending_text(), "To be continued..."))
		return
	if bool(c.get("ending", false)):
		hud.show_ending(ending_text())
		if replay:
			hud.message("Chapter replay finished! " + ("Press Esc, then Save & return to lobby to pick another chapter." if Net.is_host() else "%s (the host) can pick another chapter." % Net.player_name(1)), Color(0.7, 0.9, 1.0), 10.0)
		return
	hud.big_title("Chapter %d" % Story.chapter_number(ch), str(c["title"]))
	hud.narrate(str(c["intro"]))
	if replay:
		if Net.is_host():
			hud.message("Chapter replay finished! Press Esc, then Save & return to lobby to pick another chapter.", Color(0.7, 0.9, 1.0), 10.0)
		else:
			hud.message("Chapter replay finished! %s (the host) can pick another chapter." % Net.player_name(1), Color(0.7, 0.9, 1.0), 10.0)


func announce(text: String, color: Color = Color.WHITE, secs: float = 5.0) -> void:
	if multiplayer.is_server():
		_announce.rpc(text, color, secs)


@rpc("authority", "call_local", "reliable")
func _announce(text: String, color: Color, secs: float = 5.0) -> void:
	hud.message(text, color, secs)
	if text.begins_with("Earl: \"Where's Hank?"):
		Voices.say("earl_hank")


@rpc("authority", "call_local", "reliable")
func _award(xp: int, reason: String) -> void:
	Profile.add_xp(xp)
	hud.message("+%d XP  %s" % [xp, reason], Color(0.95, 0.8, 0.4))


func _sender() -> int:
	var s := multiplayer.get_remote_sender_id()
	return s if s != 0 else multiplayer.get_unique_id()


## The next thing to do, in plain words, and where it is (Vector3.INF if nowhere in particular).
## Objectives are worked through in order, except "talk to" ones, which can be done in any order.
var _ns_cache := {}
var _ns_at := -10.0


func next_step() -> Dictionary:
	# the compass asks every frame: work it out a few times a second
	if now - _ns_at < 0.25 and not _ns_cache.is_empty():
		return _ns_cache
	_ns_at = now
	_ns_cache = _next_step()
	return _ns_cache


func _next_step() -> Dictionary:
	if str(_chapter().get("guide", "")) == "deep" and world.deep:
		return world.deep.guide()   # (Cryptid Forest 2: NEXT and the yellow light follow Wade's trail, step by step)
	var lp := local_player.global_position if local_player else world.town_center
	for o in _chapter()["objectives"]:
		var id := str(o["id"])
		if progress.get(id, false) == true:
			continue
		var hint := str(o.get("hint", o["text"]))
		if diff_id == "easy" and o.has("hint_easy"):
			hint = str(o["hint_easy"])
		var pos := Vector3.INF
		match str(o["type"]):
			"visit", "search":
				pos = world.locations[o["location"]]
			"flag":
				if o.has("npc"):
					var fn: Npc = world.npcs.get(str(o["npc"]))
					if fn and fn.visible:
						pos = fn.global_position
				else:
					pos = world.locations.get(str(o.get("at", "")), Vector3.INF)
			"pickup", "use":
				pos = world.locations.get(str(o["at"]), Vector3.INF)
				var lack := point_lack(o)
				if lack != "" and o.has("needs"):
					hint = lack
					if players.size() == 1:
						hint = "You still need: %s." % ", ".join(PackedStringArray(_missing_parts(o).map(func(it): return str(GameData.ITEMS.get(it, {"name": it})["name"]).to_lower())))
				elif bool(o.get("all_near", 0.0)) and players.size() > 1:
					hint = "Everyone: come to the train! Then press E at the front."
			"deliver":
				var item := str(o["item"])
				var left := goal_count(o) - int(progress.get(id + "_n", 0))
				if Profile.count(item) > 0:
					pos = world.locations.get(str(o["at"]), Vector3.INF)
					hint = "You have %d %s. Bring it to the coal car (yellow light) and press E. (%d more needed)" % [Profile.count(item), str(GameData.ITEMS[item]["name"]).to_lower(), left]
					if item == "plank":
						hint = "You have %d planks. %s (%d more needed)" % [Profile.count(item), str(o["hint"]), left]
				else:
					pos = _nearest_spot("planks" if item == "plank" else item, lp)
					hint = ("Gather wood: walk to a woodpile (yellow light) and press E. (%d more needed)" if item == "wood"
						else "Take planks from the woodpile by Opal's lodge (yellow light): press E. (%d more needed)" if item == "plank"
						else "Dig coal: walk to a black coal heap (yellow light) and press E. (%d more needed)") % left
			"siege":
				var house: Vector3 = world.locations[o["location"]]
				pos = house
				if not goal_ready(o):
					continue
				if siege_left < 0.0:
					hint = "Go inside the farmhouse (yellow light) and wait for the lights."
				else:
					hint = "Stay inside! Shine your light and shoot through the windows. The lights leave in %d:%02d." % [int(siege_left) / 60, int(siege_left) % 60]
					if world.building_at(lp + Vector3.UP * 0.5) != null:
						pos = Vector3.INF
			"ride":
				var left_m := maxf(0.0, ride_len - _ride_dist(ride_t))
				hint = "Shoot the monsters! Throw molotovs (V) at the wendigo. Tunnel in %d m." % int(left_m) if ride_on else "All aboard!"
				if saga and ride_on:
					hint = "%s  (%d m to go)" % [str(o["hint"]), int(left_m)]
				pos = Vector3.INF
			"talk", "give":
				var n: Npc = world.npcs.get(o["npc"])
				if n and n.visible:
					pos = n.global_position
				if id == "help_jo" and diff_id != "easy" and Profile.count("bandage") == 0 and Profile.count("medkit") == 0:
					hint = "The pilot needs a bandage. Buy one from Mae, or make two at a cabin workbench (2 cloth)."
				if id == "hunt_deer" and diff_id != "easy":
					if Profile.count("hide_deer") > 0:
						hint = "You have a deer hide! Take it to Old Silas (yellow light) and press E."
					else:
						# point at the nearest live deer instead of at Silas
						pos = Vector3.INF
						var best := 220.0
						for cid in creatures:
							var c: Creature = creatures[cid]
							if c.type == "deer" and c.state != Creature.DEAD and c.global_position.distance_to(lp) < best:
								best = c.global_position.distance_to(lp)
								pos = c.global_position
						if pos == Vector3.INF:
							hint = "Deer live in the woods. Walk out into the trees and look for one."
				elif id == "return_sheriff" and players.size() > 1:
					hint = "Whoever has the journal: " + hint
			"light":
				if diff_id != "easy" and Profile.count("lamp_oil") == 0:
					hint = "First buy lamp oil from Mae at the trading post (yellow light). You need one for each fire."
					var mae: Npc = world.npcs.get("mae")
					if mae:
						pos = mae.global_position
				else:
					var best := INF
					for b in world.beacons:
						if not b["lit"] and (b["pos"] as Vector3).distance_to(lp) < best:
							best = (b["pos"] as Vector3).distance_to(lp)
							pos = b["pos"]
			"survive", "day":
				if str(o["type"]) == "day":
					hint = "Get to Day %d (today is Day %d). " % [int(o["count"]), day]
				else:
					hint = ""
				if can_sleep():
					hint += "Go into a cabin (yellow light), press E at the bed and pick Sleep until morning."
				else:
					hint += "Go into a cabin (yellow light), press E at the bed and pick Wait until dark. You can sleep from 10 at night." if can_wait_dark() else "You can sleep in a cabin bed from 10 at night. Stay near a fire or indoors until then."
				pos = _nearest_bed(lp)
		# up top and it's down the Deep Line, or the other way round: the yellow light goes to the cage lift first
		if pos != Vector3.INF and world.deep and World.is_deep(pos) != World.is_deep(lp) and saga and world.map == "cinder":
			# the cave under Cinder Gap has three ways in, and its parts don't join on foot: the right one
			var deep_end: Vector3 = lp if World.is_deep(lp) else pos
			pos = saga.cave_door(deep_end, World.is_deep(lp))
			hint = ("Go back up to daylight (yellow light). Then: " if World.is_deep(lp) else "Go down into the cave (yellow light). Then: ") + hint
		elif pos != Vector3.INF and world.deep and World.is_deep(pos) != World.is_deep(lp):
			if World.is_deep(lp):
				pos = world.deep.bottom_cage
				if not "cage lift" in hint:
					hint = "Ride the cage lift back up (yellow light). Then: " + hint
			else:
				pos = world.deep.top_cage
		var text := hint
		if pos != Vector3.INF:
			text += "  (%d m)" % int(Vector2(pos.x - lp.x, pos.z - lp.z).length())
		return {"text": text, "pos": pos}
	if bool(_chapter().get("soon", false)):
		return {"text": "To be continued! Explore, hunt, or go back down the Deep Line. More of Part 2 is on the way.", "pos": Vector3.INF}
	if bool(_chapter().get("ending", false)):
		if world.map == "cinder":
			return {"text": "Cinder Gap is alive again! Visit the people in town, or hunt cryptids in Ramshorn Woods, over the footbridge.", "pos": Vector3.INF}
		return {"text": "You escaped! Explore, hunt, or replay any chapter: Esc > Save & return to lobby > Chapters.", "pos": Vector3.INF}
	return {"text": "Explore, hunt and survive.", "pos": Vector3.INF}


func _nearest_bed(from: Vector3) -> Vector3:
	var best := INF
	var pos := Vector3.INF
	for bd in world.buildings:
		var bl: Building = bd
		if bl.has_bed and bl.global_position.distance_to(from) < best:
			best = bl.global_position.distance_to(from)
			pos = bl.door_world()
	return pos


func _update_beam() -> void:
	if _beam == null:
		_beam = Node3D.new()
		add_child(_beam)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(1.0, 0.8, 0.25, 0.35)
		m.disable_fog = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_beam_mat = m
		var c := Mats.cyl(_beam, 0.35, 0.35, 60.0, Vector3(0, 30.0, 0), m, Vector3.ZERO, 12)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var g := Mats.cyl(_beam, 0.9, 0.9, 0.1, Vector3(0, 0.1, 0), m, Vector3.ZERO, 16)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ns := next_step()
	var pos: Vector3 = ns["pos"]
	var near := local_player != null and pos != Vector3.INF and local_player.global_position.distance_to(pos) < 4.0
	_beam.visible = pos != Vector3.INF and started and not near
	if _beam.visible:
		_beam.global_position = Vector3(pos.x, world.ground_y(pos), pos.z)
		# bright from far away, faint up close so it doesn't hide who you're walking to
		var d := local_player.global_position.distance_to(pos) if local_player else 50.0
		_beam_mat.albedo_color.a = clampf((d - 3.0) / 25.0, 0.05, 0.35)


## The side quest's own column of light, purple, so it's never mixed up with the story's yellow one.
var _side_beam: Node3D
var _side_mat: StandardMaterial3D


func _update_side_beam() -> void:
	var ss := side_step() if started else {}
	var pos: Vector3 = ss.get("pos", Vector3.INF)
	if pos == Vector3.INF:
		if _side_beam:
			_side_beam.visible = false
		return
	if _side_beam == null:
		_side_beam = Node3D.new()
		add_child(_side_beam)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(0.7, 0.45, 1.0, 0.3)
		m.disable_fog = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_side_mat = m
		var c := Mats.cyl(_side_beam, 0.3, 0.3, 50.0, Vector3(0, 25.0, 0), m, Vector3.ZERO, 12)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var g := Mats.cyl(_side_beam, 0.8, 0.8, 0.1, Vector3(0, 0.1, 0), m, Vector3.ZERO, 16)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var d := local_player.global_position.distance_to(pos) if local_player else 50.0
	_side_beam.visible = d > 4.0
	_side_beam.global_position = Vector3(pos.x, world.ground_y(pos), pos.z)
	if world.building_at(pos + Vector3.UP * 0.5) != null:
		_side_beam.global_position.y = pos.y   # inside her cabin: stand on the floor, not the ground under it
	_side_mat.albedo_color.a = clampf((d - 3.0) / 25.0, 0.05, 0.3)


## You just started talking to someone: any "talk to them" goal is done, no matter what you click.
## On Easy, some fetch goals (marked easy_auto) are done by talking too.
func on_talk(npc: String) -> void:
	for o in _chapter()["objectives"]:
		var id := str(o["id"])
		if progress.get(id, false) == true:
			continue
		var t := str(o["type"])
		# just walked in and talked straight away: count the "go there" goal first
		if t == "visit" and local_player and local_player.global_position.distance_to(world.locations[o["location"]]) < float(o["radius"]):
			request_objective(id)
			continue
		var easy_skip := diff_id == "easy" and bool(o.get("easy_auto", false))
		if (t == "talk" or easy_skip) and str(o.get("npc", "")) == npc and goal_ready(o):
			request_objective(id)
			continue
		if t == "talk":
			continue
		return


# ------------------------------------------------------------ Act 2 goals: pickups, using places, loading the train
## How many a "deliver" goal wants on this difficulty.
func goal_count(o: Dictionary) -> int:
	if diff_id == "easy" and o.has("count_easy"):
		return int(o["count_easy"])
	return int(o.get("count", 1))


func _goal(id: String) -> Dictionary:
	for o in _chapter()["objectives"]:
		if str(o["id"]) == id:
			return o
	return {}


## A goal can wait for another ("after"): you can't take the toolbox before the knockers let you in.
func goal_ready(o: Dictionary) -> bool:
	var a = o.get("after", [])   # one goal, or a list of them
	for id in (a if a is Array else [a]):
		if str(id) != "" and progress.get(str(id), false) != true:
			return false
	return true


## Parts a "use" goal still needs (each player hands over whatever they carry).
func _missing_parts(o: Dictionary) -> Array:
	var out: Array = []
	for it in o.get("needs", []):
		if progress.get(str(o["id"]) + "_" + str(it), false) != true:
			out.append(str(it))
	return out


## Why you can't do this yet ("" = you can).
## Cryptid Forest 2: a goal with "tool" (e.g. "pick") needs you to carry that tool (Player.has_tool); "lack_tool" says so.
func point_lack(o: Dictionary) -> String:
	if not goal_ready(o):
		return str(o.get("not_yet", "Not yet."))
	if o.has("tool") and local_player and not local_player.has_tool(str(o["tool"])):
		return str(o.get("lack_tool", "You need the %s for this." % str(GameData.WEAPONS.get(str(o["tool"]), GameData.ITEMS.get(str(o["tool"]), {"name": o["tool"]}))["name"]).to_lower()))
	match str(o["type"]):
		"use":
			var missing := _missing_parts(o)
			if missing.is_empty():
				return ""
			for it in missing:
				if Profile.count(str(it)) > 0:
					return ""
			return str(o.get("lack", "You need something for this."))
		"deliver":
			if Profile.count(str(o["item"])) == 0:
				return str(o.get("lack", "You don't have any."))
	return ""


## The things you can press E on right now for this chapter's goals (and the side quest's white skin).
func story_points() -> Array:
	var out: Array = []
	if not started or ride_on:
		return out
	if flags.has("tail_at"):
		out.append({"id": "tailypo_tail", "o": {"type": "pickup", "prompt": "Press E  Pick up the long furry tail", "hold": 0.6}, "pos": tail_pos()})
	if flags.has("nell_clue") and not flags.has("witch_skin") and not flags.has("witch_free") and world.locations.has("nell_skin"):
		out.append({"id": "nell_skin", "o": {"type": "pickup", "prompt": "Press E  Take the white doe skin off the wall", "hold": 1.2},
			"pos": world.locations["nell_skin"]})
	for o in _chapter()["objectives"]:
		var id := str(o["id"])
		var t := str(o["type"])
		if progress.get(id, false) == true or not (t == "pickup" or t == "use" or t == "deliver"):
			continue
		if not world.locations.has(str(o["at"])) or (not goal_ready(o) and not o.has("not_yet")):
			continue   # (with "not_yet" it says what has to be done first)
		out.append({"id": id, "o": o, "pos": world.locations[str(o["at"])]})
	return out


## You pressed E on a story point.
func use_point(id: String) -> void:
	if id == "nell_skin":
		_skin_req.rpc_id(1)
		return
	if id == "tailypo_tail":
		_tail_req.rpc_id(1)
		return
	var o := _goal(id)
	if o.is_empty():
		return
	match str(o["type"]):
		"deliver":
			var item := str(o["item"])
			var n := mini(Profile.count(item), goal_count(o) - int(progress.get(id + "_n", 0)))
			if n > 0 and Profile.take_item(item, n):
				Profile.save_profile()
				Sfx.play("pickup", -2.0, 0.8)
				_deliver_req.rpc_id(1, id, item, n)
		"use":
			var handed: Array = []
			for it in _missing_parts(o):
				if Profile.take_item(str(it), 1):
					handed.append(str(it))
			for it in o.get("consume", []):
				Profile.take_item(str(it), Profile.count(str(it)))
			Profile.save_profile()
			_use_req.rpc_id(1, id, handed)
		"pickup":
			_use_req.rpc_id(1, id, [])


@rpc("any_peer", "call_local", "reliable")
func _deliver_req(id: String, item: String, n: int) -> void:
	if not multiplayer.is_server():
		return
	var who := _sender()
	var o := _goal(id)
	if o.is_empty() or progress.get(id, false) == true:
		_give.rpc_id(who, {item: n}, "Not needed any more")
		return
	var have := int(progress.get(id + "_n", 0))
	var need := goal_count(o)
	var used := mini(n, need - have)
	if n > used:
		_give.rpc_id(who, {item: n - used}, "Left over")
	progress[id + "_n"] = have + used
	announce("%s loaded %d %s. (%d/%d)" % [Net.player_name(who), used, str(GameData.ITEMS[item]["name"]).to_lower(), have + used, need], Color(0.9, 0.8, 0.5))
	if have + used >= need:
		_complete(id, who)
	else:
		_story.rpc(chapter, progress, flags)
		save_campaign()


@rpc("any_peer", "call_local", "reliable")
func _use_req(id: String, handed: Array) -> void:
	if not multiplayer.is_server():
		return
	var who := _sender()
	var o := _goal(id)
	var give_back := func(why: String) -> void:
		var back := {}
		for it in handed:
			back[str(it)] = int(back.get(str(it), 0)) + 1
		if not back.is_empty():
			_give.rpc_id(who, back, "Given back")
		if why != "":
			_tell.rpc_id(who, why)
	if o.is_empty() or progress.get(id, false) == true or not goal_ready(o):
		give_back.call("")
		return
	if o.has("all_near"):
		var at: Vector3 = world.locations[str(o["at"])]
		for pid in players:
			var p: Player = players[pid]
			if p.global_position.distance_to(at) > float(o["all_near"]):
				give_back.call("Wait for everyone! %s isn't at the train yet." % p.player_name)
				return
	if o.has("needs"):
		for it in handed:
			progress[id + "_" + str(it)] = true
		var missing := _missing_parts(o)
		if not missing.is_empty():
			announce("%s put in the %s. Still needed: %s." % [Net.player_name(who), ", ".join(PackedStringArray(handed.map(func(x): return str(GameData.ITEMS[x]["name"]).to_lower()))),
				", ".join(PackedStringArray(missing.map(func(x): return str(GameData.ITEMS[x]["name"]).to_lower())))], Color(0.9, 0.8, 0.5))
			_story.rpc(chapter, progress, flags)
			return
	if str(o["type"]) == "pickup":
		_give.rpc_id(who, {str(o["item"]): 1}, "Found")
	_complete(id, who)


@rpc("authority", "call_local", "reliable")
func _tell(text: String) -> void:
	hud.message(text, Color(0.9, 0.85, 0.75), 5.0)


func _nearest_spot(kind: String, from: Vector3) -> Vector3:
	var best := INF
	var pos := Vector3.INF
	for sp in world.spots:
		if sp["kind"] == kind and sp["available"] and (sp["pos"] as Vector3).distance_to(from) < best:
			best = (sp["pos"] as Vector3).distance_to(from)
			pos = sp["pos"]
	return pos


## Host: something happens when a goal is done.
func _after_goal(o: Dictionary) -> void:
	if saga and saga.after_goal(o):
		return
	match str(o.get("then", "")):
		"mothman":
			_later(2.0, _mothman_sighting)
		"truce":
			flags["truce"] = true
			_knock.rpc()
		"ride":
			_start_ride()
	if str(o["id"]) == "talk_sheriff":
		_kit.rpc()
	if str(o["id"]) == "check_engine":
		announce("Old Number 9 is cold and broken. She needs the crew's toolbox and a new steam valve.", Color(0.9, 0.85, 0.7))


@rpc("authority", "call_local", "reliable")
func _kit() -> void:
	_later(2.5, _easy_kit)


@rpc("authority", "call_local", "reliable")
func _knock() -> void:
	var at: Vector3 = world.locations.get("mine_stone", world.town_center)
	for k in range(3):
		_later(0.8 + k * 0.7, func() -> void: Sfx.play_at("knock", at + Vector3(0, 1, 0), 6.0, 0.8, 60.0))
	_later(3.5, func() -> void:
		hud.message("Knock... knock... knock. The little ones are your friends now. They won't hurt you any more.", Color(0.8, 0.9, 0.7), 8.0))


func _mothman_sighting() -> void:
	if not GameData.CREATURES.has("mothman") or not world.locations.has("tower_top"):
		return
	var top: Vector3 = world.locations["tower_top"]
	var c := spawn_creature("mothman", top)
	if c:
		c.set("perch", top)
		c.global_position = top
	_tell.rpc("Something is sitting on top of the water tower... red eyes, watching you.")


## Who's where: NPCs move as the story goes on, and story pickups only show while they're needed.
func _story_world() -> void:
	var ctx := story_ctx()
	for nid in world.npcs:
		world.place_npc(str(nid), Story.place_for(str(nid), ctx))
	var nell: Npc = world.npcs.get("nell")
	if nell:
		nell.set_bandage(str(flags.get("witch_wound", "")) if flags.has("nell_hurt") and not flags.has("witch_free") else "")
	if world.story_props.has("nell_skin"):
		(world.story_props["nell_skin"] as Node3D).visible = not flags.has("witch_skin") and not flags.has("witch_free")
	if saga:
		saga.story_world()
	_place_tail()
	if not flags.has("tailypo_tail") and Profile.count("tailypo_tail") > 0:
		Profile.take_item("tailypo_tail", Profile.count("tailypo_tail"))   # given back: out of everyone's pack
		Profile.save_profile()
	if flags.has("witch_free") and Profile.count("witch_skin") > 0:
		Profile.take_item("witch_skin", Profile.count("witch_skin"))   # burned: out of everyone's pack
		Profile.save_profile()
	var all := Story.all_chapters()
	for ci in range(all.size()):
		for o in all[ci]["objectives"]:
			if str(o["type"]) == "pickup" and world.story_props.has(str(o["at"])):
				(world.story_props[str(o["at"])] as Node3D).visible = ci == chapter and progress.get(str(o["id"]), false) != true
	# the tender fills up as everyone loads wood and coal (and stays full once she's fuelled)
	if Settings.part2:
		# Cryptid Forest 2: Number 9 came down full; the coal goals before each ride top her up
		var cg: Dictionary = {}
		for o in _chapter()["objectives"]:
			if str(o["type"]) == "deliver" and str(o["item"]) == "coal":
				cg = o
		var c2 := 1.0 if cg.is_empty() or progress.get(cg["id"], false) == true else 0.3 + 0.7 * float(progress.get(str(cg["id"]) + "_n", 0)) / maxf(1.0, float(goal_count(cg)))
		world.set_tender_fill(1.0, c2)
		return
	var fuel := 0
	for ci in range(Story.CHAPTERS.size()):   # (Part 1's chapters only)
		for o in all[ci]["objectives"]:
			if str(o["type"]) == "deliver":
				fuel = ci
	var full := chapter > fuel
	var wood := 1.0 if full else float(progress.get("load_wood_n", 0)) / maxf(1.0, float(goal_count(_goal_any("load_wood"))))
	var coal := 1.0 if full else float(progress.get("load_coal_n", 0)) / maxf(1.0, float(goal_count(_goal_any("load_coal"))))
	world.set_tender_fill(wood, coal)


## A goal by id from any chapter.
func _goal_any(id: String) -> Dictionary:
	for ch in Story.all_chapters():
		for o in ch["objectives"]:
			if str(o["id"]) == id:
				return o
	return {}


# ------------------------------------------------------------ the siege at Pike Hollow farm
func _siege_goal() -> Dictionary:
	for o in _chapter()["objectives"]:
		if str(o["type"]) == "siege" and progress.get(o["id"], false) != true and goal_ready(o):
			return o
	return {}


func _siege_tick(dt: float) -> void:
	var o := _siege_goal()
	if o.is_empty():
		if siege_left >= 0.0:
			_siege_state.rpc(-1.0, false)
		return
	var at: Vector3 = world.locations[str(o["location"])]
	var near := false
	for pid in players:
		var p: Player = players[pid]
		if p.alive() and p.global_position.distance_to(at) < float(o.get("radius", 30.0)):
			near = true
	_siege_near = near
	if siege_left < 0.0:
		if near:
			var secs := float(o["secs_easy"] if diff_id == "easy" and o.has("secs_easy") else o["secs"])
			_siege_wave = 2.0
			if daylight > 0.3:
				hour = maxf(hour, 19.8) if hour > DAWN else hour   # the lights bring the dark with them
				_clock.rpc(day, hour)
			for cid in creatures.keys():
				var oc: Creature = creatures.get(cid)
				if oc and oc.group != "prey" and oc.state != Creature.DEAD and oc.global_position.distance_to(at) < 90.0:
					remove_creature(cid)   # bodies stay: their loot is still yours
			_siege_state.rpc(secs, true)
		return
	if not near:
		return   # everyone ran off: the lights wait for you to come back
	siege_left -= dt
	_siege_wave -= dt
	if _siege_wave <= 0.0:
		_siege_wave = 9.0 if diff_id == "easy" else 7.0
		var cap := {"easy": 3, "normal": 5, "hard": 7}.get(diff_id, 5) as int
		var n := 0
		for cid in creatures:
			var c: Creature = creatures[cid]
			if c.type == "grey" and c.state != Creature.DEAD:
				n += 1
		var kind := "grey" if GameData.CREATURES.has("grey") else "dwarf"
		for k in range(mini(2, cap - n)):
			var sp := world.random_point(at, 18.0, 28.0, false)
			if sp != Vector3.INF:
				spawn_creature(kind, sp)
	if siege_left <= 0.0:
		for cid in creatures.keys():
			var c: Creature = creatures.get(cid)
			if c and (c.type == "grey" or c.type == "dwarf") and c.state != Creature.DEAD:
				if c.has_method("depart"):
					c.call("depart")
				else:
					remove_creature(cid)
		_siege_state.rpc(-1.0, false)
		# the greys leave with the sunrise, like Ruth says: it's morning when they go
		if hour > DAWN + 0.5 or hour < DAWN:
			hour = DAWN - 0.02
			_clock.rpc(day, hour)
		_complete(str(o["id"]), 0)
	elif int(siege_left * 2.0) % 4 == 0:
		_siege_state.rpc(siege_left, false)


@rpc("authority", "call_local", "reliable")
func _siege_state(left: float, starting: bool) -> void:
	var was := siege_left
	siege_left = left
	world.show_ufo(left >= 0.0)
	if starting:
		Sfx.play("sting", 2.0, 0.7)
		hud.big_title("THEY'RE HERE", "Stay inside! Shine your light at the windows.")
	elif left < 0.0 and was >= 0.0:
		hud.message("The sun comes up. The lights shoot into the sky and vanish. The little grey men are gone!", Color(0.7, 1.0, 0.8), 7.0)


# ------------------------------------------------------------ Last Train Out
## Each ride stops on the way (a tree over the track, low steam): the line is short, and a train standing still while
## things come out of the woods is the best part. All of it follows from the ride clock, so every computer agrees.
## {at: metres along the ride, secs, why: "tree", "rocks" or "steam", title, sub}
var ride_stops: Array = []
var ride_stop := -1            # which one the train stands at now (-1: rolling)
var _ride_block: Node3D        # what lies across the track
var _ride_hit := -1            # host: the last stop whose rush of monsters came
const RIDE_BRAKE := 1.0


func _ride_dist(t: float) -> float:
	var d := 0.0
	var t_up := ride_speed / RIDE_ACCEL
	var t_down := ride_speed / RIDE_BRAKE
	for st: Dictionary in ride_stops:
		var far := float(st["at"]) - d
		var roll := (far - ride_speed * (t_up + t_down) * 0.5) / ride_speed   # (stops are never closer than 30 m)
		if t < t_up + roll:
			return d + _ride_free(t)
		t -= t_up + roll
		if t < t_down:
			return float(st["at"]) - 0.5 * RIDE_BRAKE * (t_down - t) * (t_down - t)
		t -= t_down
		d = float(st["at"])
		if t < float(st["secs"]):
			return d
		t -= float(st["secs"])
	return d + _ride_free(t)


## The stop the train stands at, this far into the ride (-1: none).
func _ride_stop_at(d: float) -> int:
	for i in range(ride_stops.size()):
		if absf(d - float(ride_stops[i]["at"])) < 0.02:
			return i
	return -1


func _ride_free(t: float) -> float:
	var t1 := ride_speed / RIDE_ACCEL
	if t < t1:
		return 0.5 * RIDE_ACCEL * t * t
	return 0.5 * RIDE_ACCEL * t1 * t1 + ride_speed * (t - t1)


func _start_ride() -> void:
	flags["aboard"] = true
	flags.erase("ride_moth")
	flags.erase("ride_bigfoot")
	flags.erase("wendigo_burned")
	_boss_cid = 0
	_ride_spawn = 3.0
	_ride_hit = -1
	if daylight > 0.35:
		hour = maxf(hour, 19.9)
		_clock.rpc(day, hour)
	_ride_begin.rpc(0.0)


@rpc("authority", "call_local", "reliable")
func _ride_begin(t: float) -> void:
	ride_on = true
	ride_t = t
	_ride_end_sent = false
	_ride_fx = 0
	# the ride ends as the engine disappears into the tunnel (the screen fades while you watch it go in)
	ride_len = world.tunnel_s + 5.0 - world.park_s
	ride_s0 = world.park_s
	ride_fade = true
	var plan: Dictionary = saga.ride_plan() if saga else {}
	if not plan.is_empty():   # (Cryptid Forest 2's rides start and end elsewhere)
		ride_s0 = float(plan["s0"])
		ride_len = float(plan["len"])
		ride_fade = bool(plan["fade"])
	ride_speed = float(plan.get("speed", RIDE_SPEED))
	var secs := 20.0 if diff_id == "easy" else 26.0
	ride_stops = plan.get("stops", []) if not plan.is_empty() else [
		{"at": ride_len * 0.36, "secs": secs, "why": "tree", "title": "A TREE ON THE TRACK!", "sub": "Hold them off while Earl cuts it!"},
		{"at": ride_len * 0.7, "secs": secs, "why": "steam", "title": "OUT OF STEAM!", "sub": "Number 9 needs a moment. Here they come!"}]
	ride_stop = -1
	_ride_unblock(true)
	world.set_train_solid(false)
	world.flat_berth = 0.6 if diff_id == "easy" else 0.3   # on Normal and Hard the middle of the flatcar isn't safe
	_story_world()
	if plan.is_empty():
		hud.big_title("ALL ABOARD!", "Keep the monsters off the train!")
	else:
		hud.big_title(str(plan["title"]), str(plan["sub"]))
	Sfx.play("whistle", 4.0)
	if local_player:
		local_player.board_train()
		_ride_ammo()
		if plan.is_empty():
			hud.message("The Sheriff hands out molotovs (V) and Hank hands out bullets. Fire melts the wendigo's heart!", Color(1.0, 0.75, 0.4), 8.0)
		else:
			hud.message("Hank hands out bullets for the ride. Stay on the flatcar!", Color(1.0, 0.75, 0.4), 6.0)


## The Sheriff hands out molotovs and Hank empties his shelves: nobody runs dry on a ride (again at each stop).
func _ride_ammo() -> void:
	var top := {"molotov": 3}
	var guns := {"revolver": 48, "shotgun": 24, "rifle": 20, "bow": 18, "lever": 30, "crossbow": 12}
	if not guns.keys().any(func(wid: String) -> bool: return Profile.weapons.has(wid)):
		Profile.give_weapon("revolver")   # nobody rides the last train with just a knife
		Profile.mags["revolver"] = 6
	for wid: String in guns:
		if Profile.weapons.has(wid):
			top[str(GameData.WEAPONS[wid]["ammo"])] = guns[wid]
	for it in top:
		if Profile.count(str(it)) < int(top[it]):
			Profile.add_item(str(it), int(top[it]) - Profile.count(str(it)))
	Profile.save_profile()
	local_player.refresh_loadout()


## What lies across the track at a stop, just in front of the engine.
func _ride_blocked(st: Dictionary) -> void:
	_ride_unblock(true)
	var s := ride_s0 + float(st["at"]) + 2.6
	var p := world.track_at(s)
	_ride_block = Node3D.new()
	world.add_child(_ride_block)
	_ride_block.global_transform = Transform3D(Basis.looking_at(world.track_dir(s), Vector3.UP), p - Vector3(0, Terrain.RAIL_TOP, 0))
	if str(st["why"]) == "tree":
		var bark := Mats.solid(Color(0.26, 0.19, 0.13))
		Mats.cyl(_ride_block, 0.3, 0.42, 11.0, Vector3(0.6, 0.62, 0), bark, Vector3(0, 0.22, PI * 0.5 - 0.03), 10)
		for k in range(9):
			var side := 1.0 if k % 2 == 0 else -1.0
			Mats.cyl(_ride_block, 0.03, 0.09, 1.5 + (k % 3) * 0.4, Vector3(-3.4 + k * 0.75, 1.15, side * 0.3), bark, Vector3(side * 0.7, 0, 0.5 - k * 0.1), 6)
			Mats.ball(_ride_block, 0.55, Vector3(-4.0 + k * 0.45, 1.2 + (k % 2) * 0.35, side * 0.7), Mats.solid(Color(0.1, 0.17, 0.08)), Vector3(1.3, 0.7, 1.0), 8)
	else:
		var rock := Mats.solid(Color(0.33, 0.31, 0.29))
		for k in range(9):
			Mats.ball(_ride_block, 0.35 + (k % 3) * 0.16, Vector3(-1.9 + k * 0.48, 0.35 + (k % 2) * 0.3, sin(k * 2.1) * 0.5), rock, Vector3(1.15, 0.85, 1.0), 6)
	# a lantern on it, so you see from the flatcar what stopped the train
	Mats.ball(_ride_block, 0.11, Vector3(2.0, 1.25, 0.2), Mats.glow(Color(1.0, 0.72, 0.35), 3.0), Vector3(0.8, 1.2, 0.8), 10)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.75, 0.42)
	lamp.light_energy = 2.2
	lamp.omni_range = 11.0
	lamp.position = Vector3(2.0, 2.0, 0.4)
	_ride_block.add_child(lamp)


func _ride_unblock(now_gone: bool = false) -> void:
	if _ride_block == null or not is_instance_valid(_ride_block):
		_ride_block = null
		return
	var b := _ride_block
	_ride_block = null
	if now_gone:
		b.queue_free()
		return
	Mats.dust(world, b.global_position + Vector3(0, 0.6, 0), Vector3(2.5, 0.6, 1.0))
	Sfx.play_at("thump", b.global_position, 2.0, 0.6, 80.0)
	var tw := b.create_tween()
	tw.set_parallel(true)
	tw.tween_property(b, "global_position", b.global_position - world.track_side(ride_s0 + ride_len * 0.5) * 7.0 - Vector3(0, 1.2, 0), 1.3).set_ease(Tween.EASE_IN)
	tw.tween_property(b, "rotation:z", b.rotation.z + 0.5, 1.3)
	tw.chain().tween_callback(b.queue_free)


## Every computer moves the train the same way from the shared ride clock.
func _ride_step(delta: float) -> void:
	ride_t += delta
	var d := minf(_ride_dist(ride_t), ride_len)
	var hold: float = saga.ride_hold() if saga else -1.0
	if hold >= 0.0 and d > hold:   # (Cryptid Forest 2: the train waits here till something's done)
		ride_t -= delta
		d = minf(_ride_dist(ride_t), hold)
	world.place_train(ride_s0 + d)
	if world.train_cars.size() > 0:
		var info: Dictionary = world.train_cars[0]["info"]
		if world._P and info.has("smoke"):
			world._P.spin_wheels(info, d)
	if _ride_fx == 0 and d > 2.0:
		_ride_fx = 1
		if world._P and world.train_cars[0]["info"].has("smoke"):
			world._P.set_smoke(world.train_cars[0]["info"], true)
	var at := _ride_stop_at(d)
	if at != ride_stop:
		if at >= 0:
			var st: Dictionary = ride_stops[at]
			hud.big_title(str(st["title"]), str(st["sub"]))
			Sfx.play("whistle", 2.0, 0.8)
			if local_player and local_player.riding:
				_ride_ammo()
				hud.message("Hank hands out more bullets. They can't climb on: shoot them, or burn them (V)!", Color(1.0, 0.75, 0.4), 6.0)
		else:
			_ride_unblock()
			hud.message("Number 9 rolls on!", Color(0.95, 0.85, 0.5), 4.0)
			Sfx.play("whistle", 3.0)
		ride_stop = at
	# (the tree is there before the train gets to it)
	for st: Dictionary in ride_stops:
		if _ride_block == null and str(st["why"]) != "steam" and d < float(st["at"]) - 0.5 and d > float(st["at"]) - 60.0:
			_ride_blocked(st)
	var left := ride_len - d
	if _ride_fx == 1 and left < 14.0:
		_ride_fx = 2
		if ride_fade:
			hud.fade_out(3.0)


## Host: monsters come at the train, then it reaches the tunnel.
func _ride_host(delta: float) -> void:
	_t_ride_sync -= delta
	if _t_ride_sync <= 0.0:
		_t_ride_sync = 1.0
		_ride_sync.rpc(ride_t)
	var d := _ride_dist(ride_t)
	var frac := d / maxf(ride_len, 1.0)
	_ride_spawn -= delta
	if _ride_spawn <= 0.0 and frac < 0.9:
		_ride_spawn = randf_range(3.0, 4.5) if diff_id != "easy" else randf_range(4.5, 6.5)
		if not (saga and saga.ride_wave(frac)):
			_ride_wave(frac)
	var stand := _ride_stop_at(d)
	if stand >= 0 and stand != _ride_hit:
		_ride_hit = stand
		_ride_rush(stand)
	# drop whatever the train left far behind
	var tail := world.flat_to_world(Vector3.ZERO)
	for cid in creatures.keys():
		var c: Creature = creatures.get(cid)
		if c and c.global_position.distance_to(tail) > 85.0 and cid != _boss_cid and not bool(c.cfg.get("keep_far", false)) \
				and not (c.state == Creature.DEAD and c.has_loot()):
			remove_creature(cid)
	if d >= ride_len and not _ride_end_sent:
		_ride_end_sent = true
		if saga and saga.ride_end():
			return
		_later(2.0, _ride_finish)


@rpc("authority", "call_remote", "unreliable")
func _ride_sync(t: float) -> void:
	if absf(t - ride_t) > 0.15:
		ride_t = lerpf(ride_t, t, 0.5)


func _ride_wave(frac: float) -> void:
	var alive := 0
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.group != "prey" and c.state != Creature.DEAD:
			alive += 1
	var cap := ride_cap()
	# around the flatcar where everyone rides: a little ahead, off to one side
	var flat_s := world.train_s - float(world.train_cars[3]["offset"]) - float(world.train_cars[3]["length"]) * 0.5
	var s := flat_s + randf_range(10.0, 32.0)
	var side := world.track_side(s) * (1.0 if randf() < 0.5 else -1.0)
	var at := world.track_at(s) + side * randf_range(9.0, 16.0)
	at.y = world.terrain.sample(at.x, at.z)
	if _ride_fx >= 0 and _boss_cid == 0:
		# the hungry one comes for you, right from the start
		var bs := world.train_s - float(world.train_cars[3]["offset"]) - 30.0
		var bp := world.track_at(bs) + world.track_side(bs) * 6.0
		var boss := spawn_creature("wendigo", Vector3(bp.x, world.terrain.sample(bp.x, bp.z), bp.z))
		if boss:
			_boss_cid = boss.cid
		announce("Something is running after the train... the wendigo!", Color(1.0, 0.5, 0.4))
		return
	if frac > 0.3 and not flags.has("ride_moth") and GameData.CREATURES.has("mothman"):
		flags["ride_moth"] = true
		var mp := at + Vector3(0, 12.0, 0)
		spawn_creature("mothman", mp)
		announce("Red eyes in the sky! The Mothman is chasing the train!", Color(1.0, 0.4, 0.4))
		return
	if frac > 0.55 and not flags.has("ride_bigfoot"):
		flags["ride_bigfoot"] = true
		var bfp := world.track_at(flat_s + 30.0) + world.track_side(flat_s) * 26.0
		bfp.y = world.terrain.sample(bfp.x, bfp.z)
		var bf := spawn_creature("bigfoot", bfp)
		if bf:
			bf.frozen = true
			var cid := bf.cid
			_later(5.0, func() -> void:
				var b: Creature = creatures.get(cid)
				if b:
					b.frozen = false
					if b.has_method("depart"):
						b.call("depart")
					else:
						remove_creature(cid))
		announce("Bigfoot watches from the hill as the train leaves his woods.", Color(0.85, 0.8, 0.6))
		return
	if alive >= cap:
		return
	var kinds: Array = ["fairy", "fairy"]
	if GameData.CREATURES.has("grey"):
		kinds.append("grey")
	kinds.append("dwarf")
	if diff_id != "easy":
		kinds.append_array(["bobcat", "dwarf"])
	var kind: String = kinds[randi() % kinds.size()]
	var n := 3 if kind == "fairy" else (2 if kind in ["grey", "dwarf"] else 1)
	for k in range(n):
		spawn_creature(kind, at + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)))


## How many may be after the train at once.
func ride_cap() -> int:
	return {"easy": 6, "normal": 9, "hard": 12}.get(diff_id, 9) as int


## The train stands still: they come out of the woods on both sides.
func _ride_rush(i: int) -> void:
	var easy := diff_id == "easy"
	var who: Array = saga.ride_rush(i) if saga and saga.has_method("ride_rush") else []
	if who.is_empty():
		who = [["dwarf", 3], ["bobcat", 1]] if i == 0 else [["grey", 2], ["dwarf", 3], ["chupacabra", 1]]
	var flat_s := world.train_s - float(world.train_cars[3]["offset"]) - float(world.train_cars[3]["length"]) * 0.5
	var side := 1.0 if randf() < 0.5 else -1.0
	for w: Array in who:
		side = -side
		ride_send(str(w[0]), maxi(1, int(w[1]) - int(easy)), flat_s + randf_range(-16.0, 20.0), side, randf_range(15.0, 22.0))


## Some monsters beside the line at `s` (metres along the track), `out` metres off to one side.
func ride_send(kind: String, n: int, s: float, side: float, out: float) -> void:
	var at := world.track_at(s) + world.track_side(s) * side * out
	for k in range(n):
		var p := at + Vector3(randf_range(-2.2, 2.2), 0, randf_range(-2.2, 2.2))
		p.y = world.terrain.sample(p.x, p.z)
		spawn_creature(kind, p)


## Everything that's alive goes. Bodies you haven't skinned yet stay where they lie.
func _clear_living() -> void:
	for cid in creatures.keys():
		var c: Creature = creatures.get(cid)
		if c and not (c.state == Creature.DEAD and c.has_loot()):
			remove_creature(cid)


func _ride_finish() -> void:
	_clear_living()
	_boss_cid = 0
	flags.erase("aboard")   # afterwards everyone stands on the platform again (Mae and Hank keep trading)
	# "By morning you were in the city": the world you keep exploring wakes up to a new day
	if not saga or world.map == "cinder":
		hour = DAWN - 0.02
	_clock.rpc(day, hour)
	for o in _chapter()["objectives"]:
		if str(o["type"]) == "ride" and progress.get(o["id"], false) != true:
			_complete(str(o["id"]), 0)
	_ride_stop.rpc()


@rpc("authority", "call_local", "reliable")
func _ride_stop() -> void:
	ride_on = false
	_ride_unblock(true)
	ride_stop = -1
	world.place_train(world.park_s)
	# step off first, then make the train solid again (or you could land inside the engine)
	if local_player:
		local_player.leave_train()
	world.set_train_solid(true)
	if not bool(_chapter().get("ending", false)):
		hud.fade_in(1.5)
	if world._P and world.train_cars[0]["info"].has("smoke"):
		world._P.set_smoke(world.train_cars[0]["info"], false)


func ending_text() -> String:
	if saga and chapter >= Story.last_chapter(true):
		return saga.ending_text()
	if Settings.part2:
		return "The rockfall is gone, and the Deep Line is open all the way to the main line.\n\nWade is alive, deep under Cinder Gap with the little ones, and he knows Earl is coming. You have Ruth's key to the iron gate. Old Number 9 is ready to go down.\n\nTo be continued in the next chapter of Part 2: Down the Deep Line."
	var t := "Old Number 9 roared into the tunnel and out the other side. By morning you rolled into the city, safe.\n\n"
	t += "Saved: Jo, Earl, Maya, Ben and Leo, Ruth and Dell Hatcher, and everyone from Hollow Creek.\n"
	if flags.has("wade_cap") or flags.has("deep_note"):
		t += "Remembered: Danny Pruitt.\nAnd Wade? He's alive, somewhere under the mountain." + (" Earl is going back for him." if flags.has("earl_told") else "") + "\n\n"
	else:
		t += "Remembered: Wade, and Danny Pruitt.\n\n"
	if flags.has("wendigo_burned"):
		t += "And the hungry one? Your fire melted its heart of ice. It will never call anyone's name again."
	else:
		t += "The hungry one howled as the tunnel swallowed the train. It never followed you out of the mountains."
	if flags.has("witch_free"):
		t += "\n\nAnd Granny Nell waved goodbye from her porch, free at last. Nobody ever saw the white doe again."
	t += "\n\nYou were in Hollow Creek for %d days." % day
	return t


## Easy and Normal: the Sheriff lends you a revolver (a knife can't catch a deer). Hard: you're on your own.
func _easy_kit() -> void:
	if diff_id == "hard" or local_player == null or Profile.weapons.has("revolver"):
		return
	var easy := diff_id == "easy"
	Profile.give_weapon("revolver")
	Profile.add_item("ammo_357", 36 if easy else 18)
	if easy:
		Profile.add_item("molotov", 2)
	Profile.mags["revolver"] = 6
	Profile.save_profile()
	local_player.refresh_loadout()
	hud.message(("The Sheriff gives you a revolver and two molotovs." if easy else "The Sheriff lends you her spare revolver.") + " Press %d to hold it." % GameData.weapon_key("revolver"), Color(0.95, 0.8, 0.4), 10.0)


# ------------------------------------------------------------ fear: light, fire, sight
func line_of_sight(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, GameData.L_WORLD | GameData.L_DOOR)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## How many flashlight beams are on this creature's face right now, and from where (Player.light_hits).
## A searchlight counts as two beams, and "search" says how many searchlights are on it (the Snallygaster is
## dazzled by them). A glow stick close by counts as one weak light (light-hating eyes back off it).
func light_on(c: Creature) -> Dictionary:
	var count := 0
	var search := 0
	var who := 0
	var from := Vector3.ZERO
	var chest := c.global_position + Vector3(0, float(c.cfg["height"]) * 0.65, 0)
	for id in players:
		var p: Player = players[id]
		if p.light_hits(chest) <= 0.0:
			continue
		if p.searchlight_hits(chest) > 0.0:
			count += 2
			search += 1
		else:
			count += 1
		from = p.eye_pos()
		who = int(id)
	if count == 0 and gear:
		var gp: Vector3 = gear.glow_near(chest)
		if gp != Vector3.INF:
			count = 1
			from = gp
	return {"count": count, "from": from, "pid": who, "search": search}


## Fires that monsters won't come near: the town barrel, lit signal fires, flares and torches.
func fire_zone_at(pos: Vector3, margin: float) -> Dictionary:
	if World.is_deep(pos):
		return _deep_fire_zone(pos, margin)
	var p2 := Vector2(pos.x, pos.z)
	if world.locations.has("town_fire"):
		var tf: Vector3 = world.locations["town_fire"]
		if p2.distance_to(Vector2(tf.x, tf.z)) < 6.0 + margin:
			return {"pos": tf, "r": 6.0}
	for b in world.beacons:
		if b["lit"]:
			var bp: Vector3 = b["pos"]
			if p2.distance_to(Vector2(bp.x, bp.z)) < 13.0 + margin:
				return {"pos": bp, "r": 13.0}
	for id in flares:
		var f: Dictionary = flares[id]
		if f.has("pos"):
			var fp: Vector3 = f["pos"]
			if now >= float(f.get("lands", 0.0)) and not World.is_deep(fp) and p2.distance_to(Vector2(fp.x, fp.z)) < 9.0 + margin:
				return {"pos": fp, "r": 9.0}
	for pid in players:
		var pl: Player = players[pid]
		if (pl.torch_lit or pl.on_fire) and not World.is_deep(pl.global_position) and p2.distance_to(Vector2(pl.global_position.x, pl.global_position.z)) < 4.5 + margin:
			return {"pos": pl.global_position, "r": 4.5}
	if fire:
		var bf := fire.burning_at(pos, margin + 1.5)
		if not bf.is_empty():
			return bf
	return {}


## Down in the Deep Line: the lamp room's lamp, flares, torches and fires down there (never the ones up top).
func _deep_fire_zone(pos: Vector3, margin: float) -> Dictionary:
	var dp = world.deep
	if dp:
		var sz: Dictionary = dp.safe_zone(pos, margin + 1.5)   # (the lamp room, or a cave's lit rooms)
		if not sz.is_empty():
			return sz
	for id in flares:
		var f: Dictionary = flares[id]
		if f.has("pos"):
			var fp: Vector3 = f["pos"]
			if World.is_deep(fp) and now >= float(f.get("lands", 0.0)) and fp.distance_to(pos) < 9.0 + margin:
				return {"pos": fp, "r": 9.0}
	for pid in players:
		var pl: Player = players[pid]
		if (pl.torch_lit or pl.on_fire) and World.is_deep(pl.global_position) and pl.global_position.distance_to(pos) < 4.5 + margin:
			return {"pos": pl.global_position, "r": 4.5}
	if fire:
		return fire.burning_at(pos, margin + 1.5)
	return {}


func prey_threat(c: Creature) -> Vector3:
	for id in players:
		var p: Player = players[id]
		if not p.alive():
			continue
		var r := float(c.cfg.get("flee_range", 12.0))
		if p.crouching:
			r *= 0.45
		if p.sprinting:
			r *= 1.5
		if p.light_on():
			r *= 1.3
		r *= GameData.stealth_mult(p.summary)
		if p.global_position.distance_to(c.global_position) < r:
			return p.global_position
	return Vector3.INF


## Scent: a breadcrumb trail per player. Wading through the river wipes it.
func _trail_tick() -> void:
	for id in players:
		var p: Player = players[id]
		if p.in_water:
			trails[id] = []
			continue
		if not trails.has(id):
			trails[id] = []
		var tr: Array = trails[id]
		tr.append({"pos": p.global_position, "t": now})
		if tr.size() > 40:
			tr.pop_front()


func trail_after(pid: int, t: float) -> Dictionary:
	var tr: Array = trails.get(pid, [])
	for c in tr:
		if float(c["t"]) > t + 0.5:
			return c
	return {}


# ------------------------------------------------------------ creatures
func _alive_players() -> Array:
	var out: Array = []
	for id in players:
		if (players[id] as Player).alive():
			out.append(players[id])
	return out


func _spawn_tick() -> void:
	# (the Deep Line brings its own: deep.gd host_tick)
	var living := _alive_players().filter(func(q: Player) -> bool: return not World.is_deep(q.global_position))
	if living.is_empty() or ride_on or (siege_left >= 0.0 and _siege_near):
		return   # the train ride and the farmhouse siege bring their own monsters
	for cid in _despawn.keys():
		var c: Creature = creatures.get(cid)
		if c == null or c.state == Creature.DEAD:
			_despawn.erase(cid)   # killed before it left at dawn: its body stays like any other
		elif nearest_player(c.global_position, false) == null or nearest_player(c.global_position, false).global_position.distance_to(c.global_position) > 45.0:
			remove_creature(cid)
	var counts := {}
	var far: Array = []
	var bodies: Array = []   # bodies still holding loot
	var living_n := 0
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.state != Creature.DEAD:
			counts[c.type] = int(counts.get(c.type, 0)) + 1
			living_n += 1
		elif c.has_loot():
			bodies.append(c)
			continue   # a body waits for you however far you go (until too many pile up)
		var np := nearest_player(c.global_position, false)
		if c.group != "stalker" and not bool(c.cfg.get("keep_far", false)) and np and np.global_position.distance_to(c.global_position) > 190.0:
			far.append(cid)
	far.append_array(_too_many_bodies(bodies))
	# Removing erases from `creatures`, which would silently end the loop above and under-count.
	for cid in far:
		remove_creature(cid)
	if living_n >= 45:
		return
	if daylight < 0.35:
		_prowl_tick(2.5, living)
	var n := players.size()
	var night := daylight < 0.35
	var p: Player = living[randi() % living.size()]
	if world.in_town(p.global_position, 25.0) and randf() < 0.6:
		return
	var prey_near := 0
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.group == "prey" and c.state != Creature.DEAD and c.global_position.distance_to(p.global_position) < 110.0:
			prey_near += 1   # bodies waiting to be skinned don't stop new deer coming
	if prey_near < 5:
		_spawn_near(p, "squirrel" if randf() < 0.55 else "deer", 40.0, 95.0, 1)
	if int(counts.get("bobcat", 0)) < mini(3, n + 1) and randf() < 0.3:
		_spawn_near(p, "bobcat", 60.0, 110.0, 1)
	if int(counts.get("bear", 0)) < (1 if n < 4 else 2) and randf() < 0.15:
		_spawn_near(p, "bear", 80.0, 120.0, 1)
	if int(counts.get("coyote", 0)) < 1 and randf() < 0.1:
		_spawn_near(p, "coyote", 60.0, 110.0, 1)   # always a lone one, never a pack
	if (day >= 2 or chapter >= 2) and int(counts.get("witch", 0)) < 1 and day >= int(flags.get("witch_back", 0)) and not flags.has("witch_free") \
			and randf() < (0.04 if flags.has("witch_skin") else 0.015):
		_spawn_near(p, "witch", 55.0, 95.0, 1)
	if night:
		var waking := day >= 2 or chapter >= 1
		# the Hidebehind: one at a time, now and then, from the third night (or chapter 2)
		if (day >= 3 or chapter >= 2) and int(counts.get("hidebehind", 0)) < 1 and randf() < 0.05 * float(diff["spawn"]):
			_spawn_near(p, "hidebehind", 45.0, 80.0, 1)
		# the Tailypo: now and then a shy one; once its tail is taken it comes every night until it's given back
		if waking and int(counts.get("tailypo", 0)) < 1 and not flags.has("tail_at"):
			var wants := flags.has("tailypo_tail")
			if randf() < (0.3 if wants else 0.03):
				_spawn_near(p, "tailypo", 35.0 if wants else 50.0, 75.0 if wants else 90.0, 1)
		if waking and not truce() and int(counts.get("dwarf", 0)) == 0 and randf() < 0.25 * float(diff["spawn"]):
			_spawn_near(p, "dwarf", 55.0, 90.0, 3)   # one group of three at a time, whatever the day
			_dwarfs_back()
		if (day >= 2 or chapter >= 2) and int(counts.get("fairy", 0)) < 5 and randf() < 0.2 * float(diff["spawn"]):
			_spawn_near(p, "fairy", 50.0, 80.0, 5)
		if (day >= 2 or chapter >= 2) and int(counts.get("wendigo", 0)) < (1 if n < 4 else 2):
			_spawn_near(p, "wendigo", 90.0, 130.0, 1)
		if (day >= 3 or chapter >= 3) and int(counts.get("bigfoot", 0)) < 1 and randf() < 0.4 * float(diff["spawn"]):
			_spawn_near(p, "bigfoot", 90.0, 130.0, 1)
		if (day >= 2 or chapter >= 2) and int(counts.get("chupacabra", 0)) < 1 and randf() < 0.12 * float(diff["spawn"]):
			_spawn_near(p, "chupacabra", 70.0, 110.0, 1)   # only ever one
		if (day >= 3 or chapter >= 3) and int(counts.get("grafton", 0)) < 1 and randf() < 0.1 * float(diff["spawn"]):
			var gs := grafton_spot(p.global_position)   # only ever one, on a riverbank
			if gs != Vector3.INF:
				spawn_creature("grafton", gs)


## Every computer, twice a second: with a great many bodies about (a night's traps on a bridge: a hundred in a heap), only the
## nearest are drawn with all their fur and glow. In a heap the ones right underneath aren't drawn at all until you get down
## to them, and one arrow is enough for all of it.
const FULL_BODIES := 8
const PLAIN_BODIES := 20
const HEAP := 5                # how many are drawn of those lying within an arm's length of each other
var _t_detail := 0.5


func _body_detail() -> void:
	var eye := camera.global_position if is_instance_valid(camera) else Vector3.ZERO
	var all: Array = []
	var heaps := {}      # where -> how many there so far (the first to fall stay the ones you see, so nothing flickers)
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.state != Creature.DEAD or c.harvested:
			continue
		var cell := Vector3i((c.global_position / 1.3).round())
		var n := int(heaps.get(cell, 0))
		heaps[cell] = n + 1
		if n < HEAP:
			all.append([c.global_position.distance_squared_to(eye), c.cid, c, n == 0])
		else:
			c.set_detail(3, false)
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for i in range(all.size()):
		(all[i][2] as Creature).set_detail(0 if i < FULL_BODIES else (1 if i < PLAIN_BODIES else 2), all[i][3])


## Far too many bodies lying about: which ones go. What's worth least goes first (squirrels and fairies before any
## bear), the oldest of those, and never one from the last minute or one somebody stands by.
func _too_many_bodies(bodies: Array) -> Array:
	if bodies.size() <= MAX_BODIES:
		return []
	var old: Array = []
	for c: Creature in bodies:
		var np := nearest_player(c.global_position, false)
		if c.dead_t > 60.0 and (np == null or np.global_position.distance_to(c.global_position) > 15.0):
			old.append([c.loot_worth(), -c.dead_t, c.cid])
	old.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return old.slice(0, bodies.size() - MAX_BODIES).map(func(e: Array) -> int: return e[2])


# ------------------------------------------------------------ night prowlers
## Monsters never come into town, so a night spent in town (where the nearest beds are) used to be empty:
## they spawn out in the woods and never notice anyone. Every 30-45 s at night, for someone in town, the
## night monsters around are called to the edge of town, and if there are few, a small pack comes. They
## give up once nobody they're after is in town, so the woods are left as they were.
const TRUCE_CHAPTER := 6
var _t_prowl := 15.0
var _prowl_told := -1   # the day the "edge of town" message was last shown


## The bread on the mine's flat stone makes peace with the dwarfs, for the rest of that chapter. (It used to be for
## good, so there were none in any later chapter; the user wants them kept. Those are others, who got no bread.)
func truce() -> bool:
	return flags.has("truce") and chapter <= TRUCE_CHAPTER


## The first ones after the peace: say why there are dwarfs again (once in a story).
func _dwarfs_back() -> void:
	if flags.has("truce") and not flags.has("dwarfs_back"):
		flags["dwarfs_back"] = true
		_tell.rpc("Green lamps in the dark? That's the Blackdamp gang! The little ones in the mine are your friends, but not these.")


func _prowl_tick(dt: float, living: Array) -> void:
	_t_prowl -= dt
	if _t_prowl > 0.0:
		return
	_t_prowl = randf_range(30.0, 45.0)
	var in_town_now := living.filter(func(q: Player) -> bool: return not q.in_building and world.in_town(q.global_position))
	if in_town_now.is_empty():
		return
	var p: Player = in_town_now[randi() % in_town_now.size()]
	var limit := 4 if diff_id == "easy" else 6   # for the whole town edge, however many are in town
	var peace := truce()
	var dwarfs := 0
	var coming := 0
	var idle: Array = []   # night monsters close by that aren't after anyone yet, nearest first
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.type == "dwarf" and c.state != Creature.DEAD:
			dwarfs += 1
		if c.state == Creature.DEAD or c.leaving or not bool(c.cfg.get("night_only", false)) or c.group == "stalker" or c.group == "predator" \
				or c.group == "tailypo" or c.group == "hidebehind":
			continue
		if c.seek_id != 0:
			coming += 1
		elif not (peace and c.type == "dwarf") and c.global_position.distance_to(p.global_position) < 140.0:
			idle.append(c)
	idle.sort_custom(func(x: Creature, y: Creature) -> bool:
		return x.global_position.distance_squared_to(p.global_position) < y.global_position.distance_squared_to(p.global_position))
	for c in idle:
		if coming >= limit:
			break
		(c as Creature).seek_id = p.peer_id
		coming += 1
	var kinds: Array[String] = []
	if (day >= 2 or chapter >= 1) and not peace and dwarfs == 0:
		kinds.append("dwarf")
	if day >= 2 or chapter >= 2:
		kinds.append("fairy")
	if not kinds.is_empty() and coming < limit:
		var kind := kinds[randi() % kinds.size()]
		var count := (3 if kind == "dwarf" else 4) if diff_id == "easy" else (3 if kind == "dwarf" else 5)
		count = mini(count, limit - coming)
		var at := _edge_point(p)
		if at != Vector3.INF:
			for i in range(count):
				var c := spawn_creature(kind, at + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5)))
				if c:
					c.seek_id = p.peer_id
					coming += 1
			if kind == "dwarf":
				_dwarfs_back()
	if coming > 0 and _prowl_told != day:
		for q in living:
			if world.in_town((q as Player).global_position, 12.0):
				_prowl_told = day
				_night_msg.rpc_id((q as Player).peer_id, "Monsters are at the edge of town! They can't come in. Go out and stop them to get the Sheriff's reward.")


## Just past the edge of town on this player's side, and never close to anyone (nobody walking home
## gets a pack popping up in front of them).
func _edge_point(p: Player) -> Vector3:
	var tn: Array = world.town_near(p.global_position)
	var out := p.global_position - (tn[0] as Vector3)
	out.y = 0.0
	if out.length() < 2.0:
		out = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	out = out.normalized()
	for attempt in range(8):
		var dir := out.rotated(Vector3.UP, randf_range(-0.6, 0.6) * (1.0 + attempt * 0.35))
		var at := world.random_point((tn[0] as Vector3) + dir * (float(tn[1]) + 16.0), 0.0, 6.0)
		if at == Vector3.INF:
			continue
		var clear := true
		for id in players:
			if (players[id] as Player).global_position.distance_to(at) < 35.0:
				clear = false
		if clear:
			return at
	return Vector3.INF


@rpc("authority", "call_local", "reliable")
func _night_msg(text: String) -> void:
	hud.message(text, Color(0.75, 0.85, 1.0), 8.0)


func _spawn_near(p: Player, kind: String, rmin: float, rmax: float, count: int) -> void:
	var at := world.random_point(p.global_position, rmin, rmax)
	if at == Vector3.INF:
		return
	for id in players:
		if (players[id] as Player).global_position.distance_to(at) < rmin * 0.7:
			return
	for i in range(count):
		var off := Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5)) if count > 1 else Vector3.ZERO
		spawn_creature(kind, at + off)


## Where the Grafton Monster walks: a spot on the dry riverbank 8-12 m from the middle of the river,
## 50-120 m up or down the valley from `near`, and never close to anyone, the town, the footbridge or
## Silas's cabin. Vector3.INF if there's nowhere.
func grafton_spot(near: Vector3) -> Vector3:
	var ter := world.terrain
	var v0 := ter.to_uv(near.x, near.z).y
	for i in range(40):
		var v := v0 + randf_range(50.0, 120.0) * (1.0 if randf() < 0.5 else -1.0)
		var at := ter.from_uv(ter.river_u(v) + (randf_range(8.0, 12.0) if not ter.cinder() else randf_range(0.0, 4.0)) * (1.0 if randf() < 0.5 else -1.0), v)
		if not ter.in_bounds(at.x, at.z, 40.0):
			continue
		at.y = ter.sample(at.x, at.z)
		if (at.y < Terrain.WATER + 0.3 and not ter.cinder()) or world.in_town(at, 40.0) or world.building_at(at + Vector3.UP) != null:
			continue
		var clear := true
		for loc in ["bridge", "silas"]:
			var lp: Vector3 = world.locations.get(loc, Vector3.INF)
			if lp != Vector3.INF and Vector2(lp.x - at.x, lp.z - at.z).length() < 45.0:
				clear = false
		for id in players:
			if (players[id] as Player).global_position.distance_to(at) < 45.0:
				clear = false
		if clear:
			return at
	return Vector3.INF


func spawn_creature(kind: String, pos: Vector3) -> Creature:
	var cid := next_cid
	next_cid += 1
	var hp_mult := 1.0 if GameData.is_animal(kind) else hp_scale
	if world.gorge and not World.is_deep(pos) and kind not in ["grafton", "fairy", "mothman", "snallygaster"] and world.gorge.inside(pos.x, pos.z, 1.0):
		pos = world.gorge.rim(world.terrain.to_uv(pos.x, pos.z).y, world.gorge.side_of(pos), 4.0)   # (never in the gorge)
	pos.y = world.ground_y(pos) + (1.5 if kind == "fairy" else 0.3)
	_spawn_c.rpc(cid, kind, pos, hp_mult)
	return creatures.get(cid)


@rpc("authority", "call_local", "reliable")
func _spawn_c(cid: int, kind: String, pos: Vector3, hp_mult: float) -> void:
	if creatures.has(cid):
		return
	var c: Creature = CF2.new_creature(kind)   # (Cryptid Forest 2's new monsters have their own script)
	c.setup(cid, kind, self, hp_mult)
	_creatures_node.add_child(c)
	c.global_position = pos
	c.net_pos = pos
	c.deep_born = World.is_deep(pos)
	# the dwarfs who never shared any bread: underground, after the train, and everywhere once the others are friends
	if kind == "dwarf" and (c.deep_born or ride_on or Settings.part2 or flags.has("truce")):
		c.make_blackdamp()
	if ride_on and c.group in ["small_monster", "predator"]:   # a flashlight doesn't chase these off the train
		c.cfg = c.cfg.duplicate()
		c.cfg["light_fear"] = 0.0
	creatures[cid] = c


func remove_creature(cid: int) -> void:
	if multiplayer.is_server() and creatures.has(cid):
		_remove_c.rpc(cid)


@rpc("authority", "call_local", "reliable")
func _remove_c(cid: int) -> void:
	var c: Creature = creatures.get(cid)
	creatures.erase(cid)
	_despawn.erase(cid)
	if c and is_instance_valid(c):
		c.queue_free()


func despawn_later(c: Creature) -> void:
	_despawn[c.cid] = true


var _net_turn := 0


func _send_creature_states() -> void:
	if creatures.is_empty():
		return
	var arr: Array = []
	_net_turn += 1
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.state == Creature.DEAD and c.settled and c.dead_t > 5.0 and (int(cid) + _net_turn) % 12 != 0:
			continue   # (a body lying still: once a second is plenty, and there can be many)
		arr.append([cid, c.global_position, c.yaw, c.state, c.net_flags(), snappedf(c.hp / maxf(c.max_hp, 1.0), 0.01)])
	_cstates.rpc(arr)


@rpc("authority", "call_remote", "unreliable_ordered")
func _cstates(arr: Array) -> void:
	for e in arr:
		var c: Creature = creatures.get(int(e[0]))
		if c:
			c.apply_net(e[1], float(e[2]), int(e[3]), int(e[4]))
			if e.size() > 5:
				c.hp = float(e[5]) * c.max_hp


func creature_event(cid: int, ev: String, data: Variant) -> void:
	if multiplayer.is_server():
		_cev.rpc(cid, ev, data)


@rpc("authority", "call_local", "reliable")
func _cev(cid: int, ev: String, data: Variant) -> void:
	var c: Creature = creatures.get(cid)
	if c:
		Sfx.who = c.type if ev != "extinguish" else ""   # (its own voice, when there is a recording of it)
		c.on_event(ev, data)
		Sfx.who = ""


func on_creature_died(c: Creature, attacker: int) -> void:
	if c.cid == _boss_cid and ride_on and c.burning and c.type == "wendigo":
		flags["wendigo_burned"] = true
		announce("The wendigo burns! Its heart of ice is melting!", Color(1.0, 0.6, 0.3))
	if c.type == "witch":
		flags["witch_back"] = day + 2   # she doesn't come back for a couple of days
		announce("The Hollow Witch is dead! A white doe lies where she fell. Her hide is worth a fortune at Mae's.", Color(0.85, 0.92, 1.0))
	if attacker > 0 and players.has(attacker):
		if saga:
			saga.hunt.killed(c)
		_award.rpc_id(attacker, int(c.cfg["xp"]), "Killed: %s" % str(c.cfg["name"]))
		var bounty := roundi(float(c.cfg.get("bounty", 0)) * float(diff.get("bounty", 1.0)))
		if bounty > 0:
			_paid.rpc(bounty, "bounty")
		if c.group == "stalker":
			announce("%s brought down the %s!" % [Net.player_name(attacker), str(c.cfg["name"]).to_lower()], Color(1.0, 0.6, 0.3))


# ------------------------------------------------------------ side quest: the Hollow Witch's white skin
## Where a silver bullet can hit the Hollow Witch, in words [as the white doe, as the old woman]. The next
## morning Granny Nell wears a bandage in the same place (NELL_PARTS, Npc.BANDAGE).
const WITCH_PARTS := {
	"head": ["her head", "her head"],
	"neck": ["her neck", "her neck"],
	"arm_l": ["her left front leg", "her left arm"],
	"arm_r": ["her right front leg", "her right arm"],
	"leg_l": ["her left back leg", "her left leg"],
	"leg_r": ["her right back leg", "her right leg"],
	"side": ["her side", "her side"],
}
const NELL_PARTS := {"head": "her head", "neck": "her neck", "arm_l": "her left arm", "arm_r": "her right arm",
	"leg_l": "her left leg", "leg_r": "her right leg", "side": "her side"}
const WITCH_FREE_PAY := 250


func witch_wound_text() -> String:
	var names: Array = WITCH_PARTS.get(str(flags.get("witch_wound", "side")), WITCH_PARTS["side"])
	return str(names[1 if str(flags.get("witch_wound_as", "deer")) == "crone" else 0])


## Host: a silver bullet hurt the Hollow Witch at `region` (a WITCH_PARTS key). Tomorrow morning Granny
## Nell wears a bandage in the same place. A new wound before anyone noticed moves it.
func on_witch_wounded(region: String, as_crone: bool, by: int) -> void:
	# once Nell is wearing her bandage it stays where it is until someone notices
	if flags.has("nell_hurt") or flags.has("nell_clue") or flags.has("witch_free"):
		return
	if not WITCH_PARTS.has(region):
		region = "side"
	flags["witch_wound"] = region
	flags["witch_wound_as"] = "crone" if as_crone else "deer"
	flags["witch_wound_day"] = day
	_story.rpc(chapter, progress, flags)
	announce("%s hurt the Hollow Witch in %s! The old tales say: look around town tomorrow." % [Net.player_name(by) if by > 0 else "Someone", witch_wound_text()],
		Color(0.82, 0.76, 0.95))


## Every side quest that's under way: [{text, pos}] (pos is Vector3.INF when there's nowhere to point).
func side_steps() -> Array:
	var out: Array = []
	for st: Dictionary in [world.deep.side_step() if world.deep and not Settings.part2 else {}, _witch_step(), _tailypo_step()]:
		if not st.is_empty():
			out.append(st)
	return out


## The side quest the purple light, diamond and map dot follow: the first that has somewhere to point.
func side_step() -> Dictionary:
	var all := side_steps()
	for st: Dictionary in all:
		if st["pos"] != Vector3.INF:
			return st
	return all[0] if not all.is_empty() else {}


## The witch's side quest: its next step and where it points ({} when there's none). In order: wait for
## the morning, find who in town is hurt, find her cabin, take her skin to Silas, visit Nell.
func _witch_step() -> Dictionary:
	if not flags.has("witch_wound") or flags.has("nell_gift"):
		return {}
	var nell: Npc = world.npcs.get("nell")
	var nell_at: Vector3 = nell.global_position if nell and nell.visible else Vector3.INF
	if flags.has("witch_free"):
		return {"text": "Side quest: Go and see Granny Nell in town (purple light).", "pos": nell_at}
	if flags.has("witch_skin"):
		# the skin belongs to the whole group (a flag), so it's never lost with someone who leaves
		var silas: Npc = world.npcs.get("silas")
		var at: Vector3 = silas.global_position if silas and silas.visible else Vector3.INF
		return {"text": "Side quest: Take the white doe skin to Old Silas, and run! (purple light)", "pos": at}
	if flags.has("nell_clue"):
		return {"text": "Side quest: Find Granny Nell's cabin up the hollow, past Silas's place, and look inside (purple light).",
			"pos": world.locations.get("nell_skin", Vector3.INF)}
	if flags.has("nell_hurt"):
		return {"text": "Side quest: Someone in Hollow Creek is hurt in the same spot as the witch. Who? (purple light)", "pos": nell_at}
	return {"text": "Side quest: You hurt the Hollow Witch in %s. Tomorrow, look for someone in town who is hurt in the same spot." % witch_wound_text(),
		"pos": Vector3.INF}


## Host: a flag a conversation just set for the first time.
func _side_flag(f: String, by: int) -> void:
	match f:
		"deep_note", "wade_cap", "earl_told", "deep_down", "wade_phone", "rockfall_clear":
			if world.deep:
				world.deep.on_flag(f, by)
		"nell_clue":
			announce("Granny Nell has a bandage on %s... and the Hollow Witch was shot in %s! Her cabin is up the hollow, past Silas's place." %
				[str(NELL_PARTS.get(str(flags.get("witch_wound", "side")), "her side")), witch_wound_text()], Color(0.82, 0.76, 0.95))
		"witch_free":
			for cid in creatures.keys():
				var c: Creature = creatures[cid]
				if c.type == "witch" and c.state != Creature.DEAD:
					remove_creature(cid)
			announce("%s burned the white skin. The Hollow Witch is gone for good, and Granny Nell is free!" % (Net.player_name(by) if by > 0 else "Silas"),
				Color(0.82, 0.76, 0.95))
			_paid.rpc(WITCH_FREE_PAY, "Hollow Creek thanks you for breaking the witch's spell")
			_award.rpc(300, "Side quest: the Hollow Witch")
			save_campaign()


## Someone pressed E on the white skin in Granny Nell's cabin: it's theirs, and the witch wants it back.
@rpc("any_peer", "call_local", "reliable")
func _skin_req() -> void:
	if not multiplayer.is_server():
		return
	var who := _sender()
	if flags.has("witch_skin") or flags.has("witch_free") or not flags.has("nell_clue"):
		return
	flags["witch_skin"] = true
	_give.rpc_id(who, {"witch_skin": 1}, "Found")
	announce("%s took the white doe skin! A scream comes up the hollow: \"GIVE IT BACK!\"" % Net.player_name(who), Color(0.82, 0.76, 0.95))
	_story.rpc(chapter, progress, flags)
	var alive := false
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.type == "witch" and c.state != Creature.DEAD:
			alive = true
	var p: Player = players.get(who)
	if p and not alive and day >= int(flags.get("witch_back", 0)):
		_spawn_near(p, "witch", 30.0, 45.0, 1)
	save_campaign()


# ------------------------------------------------------------ the Hidebehind
var _behind_told := -100.0


## Every computer: the Hidebehind is close behind player `pid` (a twig snapped). They get a warning,
## now and then.
func on_hidebehind_near(pid: int) -> void:
	if local_player == null or local_player.peer_id != pid or now - _behind_told < 45.0:
		return
	_behind_told = now
	hud.message("A twig snaps right behind you... Look back!", Color(0.85, 0.85, 0.75), 4.0)


## Every computer: it grabbed player `pid` from behind (the host already did the damage).
func on_hidebehind_grab(pid: int, at: Vector3) -> void:
	if local_player and local_player.peer_id == pid:
		Sfx.play("jumpscare", -2.0)
		hud.message("Something grabbed you from behind! It can't move while someone is looking at it: watch each other's backs.",
			Color(1.0, 0.6, 0.5), 7.0)
	else:
		Sfx.play_at("hiss", at + Vector3.UP * 1.5, 2.0, 0.6, 40.0)


# ------------------------------------------------------------ side quest: the Tailypo's tail
const TAIL_COL := Color(0.95, 0.8, 0.5)
const TAIL_GIFT := 2   # silver dollars it leaves when you give its tail back
var _tail_prop: Node3D
var _chant_at := 0.0
var _chant_told := false


## Where the shot-off tail is lying (Vector3.INF if it isn't).
func tail_pos() -> Vector3:
	if not flags.has("tail_at"):
		return Vector3.INF
	var a: Array = flags["tail_at"]
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _tailypo_step() -> Dictionary:
	if flags.has("tail_at"):
		return {"text": "Side quest: The Tailypo's long tail is lying out in the woods. Pick it up? (purple light)", "pos": tail_pos()}
	if flags.has("tailypo_tail"):
		var pos := Vector3.INF
		var best := INF
		var lp := local_player.global_position if local_player else world.town_center
		for cid in creatures:
			var c: Creature = creatures[cid]
			if c.type == "tailypo" and c.tailless and c.state != Creature.DEAD and c.global_position.distance_to(lp) < best:
				best = c.global_position.distance_to(lp)
				pos = c.global_position
		return {"text": "Side quest: The Tailypo wants its tail back! It comes looking at night. Let it come close and press E to give it back.",
			"pos": pos}
	return {}


## The tail lying in the grass, glowing a little so it can be found at night (on every computer).
func _place_tail() -> void:
	var at := tail_pos()
	if at == Vector3.INF:
		if _tail_prop:
			_tail_prop.queue_free()
			_tail_prop = null
		return
	if _tail_prop == null:
		_tail_prop = Node3D.new()
		add_child(_tail_prop)
		var tail := Node3D.new()
		tail.rotation.z = PI * 0.5   # lying on its side in the grass
		tail.position = Vector3(0.0, 0.08, 0.3)
		_tail_prop.add_child(tail)
		Models.BEASTS.tailypo_tail(tail)
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.85, 0.55)
		glow.light_energy = 0.6
		glow.omni_range = 2.5
		glow.position = Vector3(0, 0.5, 0)
		_tail_prop.add_child(glow)
	_tail_prop.global_position = at


## Host: a shot took the Tailypo's tail clean off. It lies where it fell until someone picks it up (or the
## Tailypo creeps back for it before morning).
func on_tail_lost(c: Creature, by: int) -> void:
	var at := c.global_position
	at.y = world.terrain.sample(at.x, at.z)
	flags["tail_at"] = [at.x, at.y, at.z]
	_story.rpc(chapter, progress, flags)
	announce("%s shot the Tailypo's tail clean off! It ran away crying. Its long furry tail is lying in the grass..." %
		(Net.player_name(by) if by > 0 else "Someone"), TAIL_COL)
	save_campaign()


## Someone picked up the tail: from now on the Tailypo comes for it every night.
@rpc("any_peer", "call_local", "reliable")
func _tail_req() -> void:
	if not multiplayer.is_server():
		return
	var who := _sender()
	if not flags.has("tail_at"):
		return
	flags.erase("tail_at")
	flags["tailypo_tail"] = true   # the group has it (a flag, so nobody leaving can lose it)
	_give.rpc_id(who, {"tailypo_tail": 1}, "Found")
	announce("%s picked up the Tailypo's tail. Out in the dark, something is crying for it..." % Net.player_name(who), TAIL_COL)
	_story.rpc(chapter, progress, flags)
	save_campaign()


func request_give_tail(cid: int) -> void:
	_give_tail_req.rpc_id(1, cid)


## Someone gave the Tailypo its tail back: it chirps, leaves a thank-you, and goes off happy.
@rpc("any_peer", "call_local", "reliable")
func _give_tail_req(cid: int) -> void:
	if not multiplayer.is_server():
		return
	var who := _sender()
	var c: Creature = creatures.get(cid)
	if c == null or c.type != "tailypo" or c.state == Creature.DEAD or not c.tailless or not flags.has("tailypo_tail"):
		return
	flags.erase("tailypo_tail")
	creature_event(cid, "get_tail", null)
	_give.rpc_id(who, {"silver_coin": TAIL_GIFT}, "The Tailypo's thank-you")
	_award.rpc(150, "Gave the Tailypo its tail back")
	announce("%s gave the Tailypo its tail back! It chirped, dropped two shiny silver dollars, and scampered off happy." % Net.player_name(who),
		TAIL_COL)
	c.depart()
	_story.rpc(chapter, progress, flags)
	save_campaign()


## Every computer: the Tailypo cried out nearby. Whoever is near hears the words (and, the first time, how
## to make it stop).
func on_tailypo_chant(pos: Vector3) -> void:
	if local_player == null or local_player.global_position.distance_to(pos) > 40.0 or now < _chant_at:
		return
	_chant_at = now + 14.0
	hud.message("\"Tailypo... tailypo... all I want's my tailypo...\"", TAIL_COL, 4.5)
	Voices.say_at("tail", pos + Vector3.UP * 0.5, 8.0, 60.0)
	if not _chant_told and flags.has("tailypo_tail"):
		_chant_told = true
		_later(5.0, func() -> void:
			hud.message("The Tailypo wants its tail back. Let it come close, then press E.", Color(0.82, 0.76, 0.95), 7.0))


func on_peek(bid: int, c: Creature) -> void:
	var b: Building = world.buildings[bid]
	b.scare(4.0)
	if local_player == null or _scare_cd > 0.0:
		return
	if b.contains(local_player.global_position + Vector3.UP * 0.5) and c.global_position.distance_to(local_player.global_position) < 7.0:
		_scare_cd = 25.0
		Sfx.play("jumpscare", -5.0)
		hud.jumpscare()


func on_roof_thump(bid: int) -> void:
	var b: Building = world.buildings[bid]
	b.scare(2.0)
	if local_player and b.contains(local_player.global_position + Vector3.UP * 0.5):
		local_player.shake = minf(1.0, local_player.shake + 0.35)
		Mats.dust(self, b.to_global(Vector3(0, b.h - 0.15, 0)), Vector3(b.w * 0.4, 0.05, b.d * 0.4))


# ------------------------------------------------------------ requests from players
## `shots`: up to four [origin, direction] lines of the bullets, pellets or swing that hit, so every
## computer can put the wounds where they went in.
## The Blood setting changed: wounds already showing hide (or show again), and the splats go.
func blood_toggled(on: bool) -> void:
	for cid in creatures:
		(creatures[cid] as Creature).show_wounds(on)
	if not on:
		Mats.clear_blood()


## `silver`: a silver bullet (the only thing that hurts the Hollow Witch).
## `arrow`: it was an arrow (true, or "arrows"), or other arrow-like ammo (its item id, e.g. "glow_bolts"), which
## stays stuck in the creature until someone skins the body and pulls it back out (_harvest).
func request_hit(cid: int, dmg: float, is_fire: bool, dir: Vector3 = Vector3.ZERO, shots: Array = [], silver: bool = false,
		arrow: Variant = false) -> void:
	_hit.rpc_id(1, cid, dmg, is_fire, dir, shots, silver, arrow)


@rpc("any_peer", "call_local", "reliable")
func _hit(cid: int, dmg: float, is_fire: bool, dir: Vector3, shots: Array, silver: bool, arrow: Variant = false) -> void:
	if not multiplayer.is_server():
		return
	var c: Creature = creatures.get(cid)
	if c and c.state != Creature.DEAD:
		var stuck := stuck_ammo_id(arrow)
		if stuck == "arrows":
			c.arrows_in += 1
		elif stuck != "":   # other arrow-like ammo (glow bolts): counted on the creature until it's skinned
			var more: Dictionary = c.get_meta("ammo_in", {})
			more[stuck] = int(more.get(stuck, 0)) + 1
			c.set_meta("ammo_in", more)
		c.take_hit(dmg, _sender(), is_fire, dir, shots.slice(0, 4), silver)


## request_hit's `arrow`: true -> "arrows", an ammo id -> itself, false or "" -> "" (nothing stays in it).
static func stuck_ammo_id(arrow: Variant) -> String:
	if arrow is bool:
		return "arrows" if arrow else ""
	if arrow is String or arrow is StringName:
		return str(arrow) if GameData.ITEMS.has(str(arrow)) else ""
	return ""


## `by`: the creature (its cid) that did it: if it kills you, you get to see how (death_scene.gd).
func damage_player(pid: int, dmg: float, from: Vector3, knockback: float, by: int = 0) -> void:
	if players.has(pid):
		if creatures.has(by):   # where it stood when it struck (a friend's computer answers a moment later: see _finisher_req)
			if not _strikes.has(pid):
				_strikes[pid] = {}
			_strikes[pid][by] = [(creatures[by] as Creature).global_position, now]
		_hurt.rpc_id(pid, dmg, from, knockback, by)


@rpc("authority", "call_local", "reliable")
func _hurt(dmg: float, from: Vector3, knockback: float, by: int = 0) -> void:
	if local_player:
		local_player.take_damage(dmg, from, knockback, by)


# ---------- how it kills you
const DEATH_SCENE := preload("res://scripts/game/death_scene.gd")
var death_scenes := {}   # player id -> the scene playing for them
var _strikes := {}       # host: player id -> {creature: [where it stood when it last hit them, when]}


func request_finisher(by: int, here: Vector3) -> void:
	_finisher_req.rpc_id(1, by, here)


@rpc("any_peer", "call_local", "reliable")
func _finisher_req(by: int, here: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var pid := _sender()
	var p: Player = players.get(pid)
	var c: Creature = creatures.get(by)
	if p == null or c == null or not c.can_finish() or not p.downed or not here.is_finite():
		return
	var struck: Array = _strikes.get(pid, {}).get(by, [])
	if struck.is_empty() or now - float(struck[1]) > 4.0:
		return   # (only a monster that really just hit them)
	var helped := false   # someone's still up: they can shoot it off, and get this one back on their feet
	for id in players:
		if id != pid and _loaded.get(id, false) and not (players[id] as Player).downed:   # (not someone still loading)
			helped = true
	_strikes.erase(pid)
	c.global_position = struck[0]   # (the witch and the Hidebehind are gone the moment they've struck)
	c.prev_pos = c.global_position
	# it stands right in front of them (or as near as the walls allow). Their own computer says where they are:
	# running, they're a step further on than they look from here
	if here.distance_to(p.global_position) > 12.0:
		here = p.global_position
	var to := c.global_position - here
	to.y = 0.0
	if to.length() < 0.1:
		to = -p.global_basis.z
	to = to.normalized()
	var want := c.finisher_reach()
	var chest := here + Vector3.UP * 0.9
	var reach := 0.0
	var ahead := to
	for deg: float in [0.0, 40.0, -40.0, 80.0, -80.0, 130.0, -130.0, 180.0]:   # a wall in the way? the clearest side
		var way := ahead.rotated(Vector3.UP, deg_to_rad(deg))
		var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + way * (want + 0.4), GameData.L_WORLD | GameData.L_DOOR))
		var room := want if wall.is_empty() else maxf(0.35, chest.distance_to(wall["position"]) - 0.4)
		if room > reach + 0.05:
			reach = room
			to = way
		if wall.is_empty():
			break
	var at := here + to * reach
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 3.0, GameData.L_WORLD))
	if not floor_hit.is_empty():
		at.y = (floor_hit["position"] as Vector3).y
	if c.trapped_t > 0.0:   # held in a steel trap: it drags you to it
		at = c.global_position
		if ahead.length() > 0.1:
			to = ahead
	_finisher.rpc(pid, by, at, atan2(-to.x, -to.z), not helped, here)


@rpc("authority", "call_local", "reliable")
func _finisher(pid: int, by: int, at: Vector3, face: float, full: bool, here: Vector3) -> void:
	var p: Player = players.get(pid)
	var c: Creature = creatures.get(by)
	if p == null or c == null or c.state == Creature.DEAD:
		return
	var old = death_scenes.get(pid)
	if is_instance_valid(old) and not old.ended:   # (an old one may still be fading out)
		if not old._given:
			return
		old._close()   # (they skipped it, woke up, and were caught again: the new one plays)
	c.start_finisher(at, face, pid)
	var d := DEATH_SCENE.new()
	d.setup(self, p, c, full, here)
	death_scenes[pid] = d
	add_child(d)


## Whoever it's happening to skipped the rest: they're back (lying there, or awake in town), so let everyone see.
func scene_skipped(d: Node3D) -> void:
	_scene_skipped.rpc()
	if multiplayer.is_server() and not d.full and is_instance_valid(d.beast):
		_finisher_stop.rpc(d.beast.cid)


@rpc("any_peer", "call_remote", "reliable")
func _scene_skipped() -> void:
	var d = death_scenes.get(_sender())
	if not is_instance_valid(d) or d.ended:
		return
	if multiplayer.is_server() and not d.full and is_instance_valid(d.beast):
		_finisher_stop.rpc(d.beast.cid)
	d.victim_back()


## A friend hurt it enough that it let go.
@rpc("authority", "call_local", "reliable")
func _finisher_stop(by: int) -> void:
	var c: Creature = creatures.get(by)
	if c:
		c.stop_finisher()


func make_noise(pos: Vector3, radius: float) -> void:
	_noise.rpc_id(1, pos, radius)


@rpc("any_peer", "call_local", "reliable")
func _noise(pos: Vector3, radius: float) -> void:
	if not multiplayer.is_server():
		return
	for cid in creatures:
		var c: Creature = creatures[cid]
		if c.global_position.distance_to(pos) < radius * 1.5 and World.is_deep(c.global_position) == World.is_deep(pos):
			c.hear_noise(pos, radius)   # (a shot in the Deep Line isn't heard up top, and the other way round)


## A friend started skinning this body (`secs`: how long it takes them), or stopped (0): it comes apart here too.
@rpc("any_peer", "call_remote", "reliable")
func _butchering(cid: int, secs: float) -> void:
	var c: Creature = creatures.get(cid)
	var p: Player = players.get(_sender())
	if c == null or p == null or c.state != Creature.DEAD or c.harvested or not is_finite(secs):
		return
	if secs <= 0.0:   # (wherever they are by now: knocked away, or caught)
		if c.butcher:
			c.butcher.play(0.0)
		return
	if p.global_position.distance_to(c.global_position) > 6.0:
		return
	var b = c.butchering()
	if b:
		b.by = _sender()
		b.play(clampf(secs, 0.5, 5.0))


const ARROW_KEEP := 0.8   # the chance an arrow pulled out of a body is still good


func request_harvest(cid: int) -> void:
	_harvest.rpc_id(1, cid)


@rpc("any_peer", "call_local", "reliable")
func _harvest(cid: int) -> void:
	if not multiplayer.is_server():
		return
	var c: Creature = creatures.get(cid)
	if c == null or c.state != Creature.DEAD or c.harvested:
		return
	var who := _sender()
	var loot: Dictionary = c.cfg.get("loot", {}).duplicate()
	var s: Dictionary = Net.players.get(who, {})
	var hunter := GameData.rank(s, "hunter")
	for k in loot.keys():
		if str(k) == "raw_meat" or str(k).begins_with("fur") or str(k).begins_with("hide") or str(k).begins_with("pelt"):
			loot[k] = int(loot[k]) + hunter
	# the arrows that hit it come back out, though now and then one snaps
	var back := 0
	for i in range(c.arrows_in):
		if randf() < ARROW_KEEP:
			back += 1
	var why := "From the %s" % str(c.cfg["name"]).to_lower()
	if back > 0:
		loot["arrows"] = int(loot.get("arrows", 0)) + back
	if c.arrows_in > back:
		why += ", %d arrow%s snapped" % [c.arrows_in - back, "" if c.arrows_in - back == 1 else "s"]
	# and so does other arrow-like ammo (Cryptid Forest 2's glow bolts)
	var more: Dictionary = c.get_meta("ammo_in", {})
	for item in more:
		var n := int(more[item])
		var kept := 0
		for i in range(n):
			if randf() < ARROW_KEEP:
				kept += 1
		if kept > 0:
			loot[item] = int(loot.get(item, 0)) + kept
		if n > kept:
			var iname := str(GameData.ITEMS[item]["name"]).to_lower()
			why += ", %d %s snapped" % [n - kept, iname.trim_suffix("s") if n - kept == 1 else iname]
	if not more.is_empty():
		gear.pull_bolts(cid)
	_harvested.rpc(cid)
	_give.rpc_id(who, loot, why)


@rpc("authority", "call_local", "reliable")
func _harvested(cid: int) -> void:
	var c: Creature = creatures.get(cid)
	if c:
		c.taken()
		Sfx.play_at("hit", c.global_position, -4.0, 0.7, 15.0)


@rpc("authority", "call_local", "reliable")
func _give(items: Dictionary, reason: String) -> void:
	var parts: Array = []
	for k in items:
		var n := int(items[k])
		if n <= 0:
			continue
		Profile.add_item(str(k), n)
		parts.append("+%d %s" % [n, str(GameData.ITEMS.get(k, {"name": k})["name"])])
	if parts.is_empty():
		hud.message("Nothing useful.")
		return
	Sfx.play("pickup", -4.0)
	hud.message("%s   (%s)" % ["  ".join(parts), reason], Color(0.75, 0.95, 0.7))
	Profile.save_profile()
	if local_player:
		local_player.refresh_loadout()
	if not _trophy_told:
		for k in items:
			if bool(GameData.ITEMS.get(k, {}).get("trophy", false)) and not story_keeps(str(k)):
				_trophy_told = true
				hud.message("Mae at the trading post buys this for money. Then buy guns and bullets at Hank's.", Color(0.6, 0.95, 0.55), 8.0)
				break


func request_spot(id: int) -> void:
	_spot_req.rpc_id(1, id)


@rpc("any_peer", "call_local", "reliable")
func _spot_req(id: int) -> void:
	if not multiplayer.is_server() or id < 0 or id >= world.spots.size():
		return
	var s: Dictionary = world.spots[id]
	if not s["available"]:
		return
	var who := _sender()
	_spot.rpc(id, false)
	var loot := {}
	match str(s["kind"]):
		"wood":
			loot = {"wood": randi_range(2, 3)}
		"scrap":
			loot = {"scrap": randi_range(1, 2), "cloth": randi_range(0, 1)}
			if randf() < 0.2:
				loot["silver_coin"] = 1   # melt it at a workbench into silver bullets
		"coal":
			loot = {"coal": 2}
		"planks":
			loot = {"plank": 3}
		"crate":
			var table := [["ammo_357", 6], ["ammo_12ga", 4], ["battery", 1], ["bandage", 1], ["beans", 1],
				["cloth", 2], ["scrap", 1], ["lamp_oil", 1], ["water_bottle", 1], ["arrows", 3], ["jerky", 1], ["molotov", 1],
				["silver_coin", 1]]
			for i in range(randi_range(2, 3)):
				var e: Array = table[randi() % table.size()]
				loot[e[0]] = int(loot.get(e[0], 0)) + int(e[1])
		"journal":
			loot = {"journal": 1}
			var asked := false
			for o in _chapter()["objectives"]:
				if str(o["id"]) == "find_journal":
					asked = true
					_complete("find_journal", who)
			if not asked:
				# Found before the sheriff asks for it. The camp never restocks, so remember the search,
				# or "Search the camp" could never be completed and the story would stall.
				progress["find_journal"] = true
				_story.rpc(chapter, progress, flags)
	_give.rpc_id(who, loot, "Found")


@rpc("authority", "call_local", "reliable")
func _spot(id: int, available: bool) -> void:
	world.set_spot_available(id, available)


func request_beacon(i: int) -> void:
	_beacon_req.rpc_id(1, i)


@rpc("any_peer", "call_local", "reliable")
func _beacon_req(i: int) -> void:
	if not multiplayer.is_server() or i < 0 or i >= world.beacons.size() or world.beacons[i]["lit"]:
		return
	var who := _sender()
	_beacon.rpc(i)
	_award.rpc_id(who, 60, "Lit a signal fire")
	announce("%s lit a signal fire. (%d/%d)" % [Net.player_name(who), _lit_count(), world.beacons.size()], Color(1.0, 0.7, 0.35))
	save_campaign()


@rpc("authority", "call_local", "reliable")
func _beacon(i: int) -> void:
	world.light_beacon(i)


func request_door(bid: int) -> void:
	_door_req.rpc_id(1, bid)


@rpc("any_peer", "call_local", "reliable")
func _door_req(bid: int) -> void:
	if multiplayer.is_server() and bid >= 0 and bid < world.buildings.size():
		_door.rpc(bid, not (world.buildings[bid] as Building).door_open)


@rpc("authority", "call_local", "reliable")
func _door(bid: int, open: bool) -> void:
	(world.buildings[bid] as Building).set_door(open)


func request_revive(target_id: int) -> void:
	_revive_req.rpc_id(1, target_id)


@rpc("any_peer", "call_local", "reliable")
func _revive_req(target_id: int) -> void:
	if not multiplayer.is_server():
		return
	var who := _sender()
	var tp: Player = players.get(target_id)
	var rp: Player = players.get(who)
	if tp == null or rp == null or not tp.downed or tp.in_scene or tp.global_position.distance_to(rp.global_position) > 3.5:
		return
	_revived.rpc_id(target_id)
	_award.rpc_id(who, 40, "Revived %s" % tp.player_name)
	announce("%s got %s back on their feet." % [rp.player_name, tp.player_name], Color(0.6, 1.0, 0.6))


@rpc("authority", "call_local", "reliable")
func _revived() -> void:
	if local_player:
		local_player.revive()


# ---------- flares and thrown rocks
func request_flare(path: PackedVector3Array) -> void:
	_flare_req.rpc_id(1, path)


@rpc("any_peer", "call_local", "reliable")
func _flare_req(path: PackedVector3Array) -> void:
	if not multiplayer.is_server() or path.size() < 2:
		return
	var id := next_flare
	next_flare += 1
	var burn := 30.0 * (1.0 + 0.25 * GameData.rank(Net.players.get(_sender(), {}), "firekeeper"))
	_flare.rpc(id, path, burn)


@rpc("authority", "call_local", "reliable")
func _flare(id: int, path: PackedVector3Array, burn: float) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = path[0]
	Mats.cyl(node, 0.025, 0.025, 0.25, Vector3.ZERO, Mats.glow(Color(1.0, 0.2, 0.15), 6.0), Vector3(0, 0, PI * 0.5), 6)
	var l := OmniLight3D.new()
	l.name = "Light"
	l.light_color = Color(1.0, 0.25, 0.18)
	l.light_energy = 3.0
	l.omni_range = 14.0
	l.light_volumetric_fog_energy = 2.0
	l.position = Vector3(0, 0.3, 0)
	node.add_child(l)
	var sparks := CPUParticles3D.new()
	sparks.amount = 24
	sparks.lifetime = 0.7
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	q.material = Mats.particle_mat(true)
	sparks.mesh = q
	sparks.direction = Vector3.UP
	sparks.spread = 40.0
	sparks.initial_velocity_min = 1.0
	sparks.initial_velocity_max = 2.5
	sparks.gravity = Vector3(0, -4.0, 0)
	sparks.color = Color(1.0, 0.5, 0.3)
	node.add_child(sparks)
	Sfx.attach_loop("fire", node, -10.0, 25.0)
	var travel := path.size() * 0.05
	var tw := node.create_tween()
	for i in range(1, path.size()):
		tw.tween_property(node, "global_position", path[i], 0.05)
	flares[id] = {"pos": path[path.size() - 1], "lands": now + travel, "until": now + travel + burn, "node": node}
	var land := path[path.size() - 1]
	tw.tween_callback(func() -> void:
		if multiplayer.is_server() and randf() < 0.6:
			fire.ignite_area(land, 1.4, 0, false, false))
	Sfx.play_at("ignite", path[0], -4.0, 1.6, 40.0)


@rpc("authority", "call_local", "reliable")
func _flare_out(id: int) -> void:
	var f: Dictionary = flares.get(id, {})
	flares.erase(id)
	if f.has("node") and is_instance_valid(f["node"]):
		(f["node"] as Node3D).queue_free()


func request_rock(path: PackedVector3Array) -> void:
	_rock_req.rpc_id(1, path)


@rpc("any_peer", "call_local", "reliable")
func _rock_req(path: PackedVector3Array) -> void:
	if multiplayer.is_server() and path.size() >= 2:
		_rock.rpc(path)


@rpc("authority", "call_local", "reliable")
func _rock(path: PackedVector3Array) -> void:
	var node := Mats.ball(self, 0.07, Vector3.ZERO, Mats.solid(Color(0.4, 0.38, 0.35)), Vector3.ONE, 6)
	node.global_position = path[0]
	var tw := node.create_tween()
	for i in range(1, path.size()):
		tw.tween_property(node, "global_position", path[i], 0.05)
	var end := path[path.size() - 1]
	tw.tween_callback(func() -> void:
		Sfx.play_at("rock", end, 4.0, randf_range(0.8, 1.2), 60.0)
		Sfx.play_at("snap", end, 0.0, 1.0, 60.0)
		if multiplayer.is_server():
			for cid in creatures:
				(creatures[cid] as Creature).hear_noise(end, 30.0)
	)
	tw.tween_interval(6.0)
	tw.tween_callback(node.queue_free)


# ------------------------------------------------------------ fire
func _fire_states() -> Array:
	var out: Array = []
	for i in range(fire.cells.size()):
		var c: Dictionary = fire.cells[i]
		if int(c["state"]) != 0:
			out.append([i, int(c["state"]), float(c["until"])])
	return out


@rpc("authority", "call_local", "reliable")
func _fire_cell(id: int, state: int, until: float) -> void:
	fire.apply_cell(id, state, until)


@rpc("authority", "call_local", "reliable")
func _ground_fire(p: Vector3, r: float, dur: float) -> void:
	fire.add_ground_visual(p, r, dur)


## Host: set a player on fire (their own computer runs the burning).
func burn_player(pid: int, secs: float) -> void:
	if players.has(pid):
		_burn.rpc_id(pid, secs)


@rpc("authority", "call_local", "reliable")
func _burn(secs: float) -> void:
	if local_player:
		local_player.ignite(secs)


func request_molotov(path: PackedVector3Array) -> void:
	_molotov_req.rpc_id(1, path)


@rpc("any_peer", "call_local", "reliable")
func _molotov_req(path: PackedVector3Array) -> void:
	if multiplayer.is_server() and path.size() >= 2:
		_molotov.rpc(path, _sender())


@rpc("authority", "call_local", "reliable")
func _molotov(path: PackedVector3Array, by: int) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = path[0]
	Mats.cyl(node, 0.035, 0.045, 0.22, Vector3.ZERO, Mats.solid(Color(0.25, 0.45, 0.25, 1.0), 0.1, 0.2), Vector3(0.6, 0, 0.4), 8)
	var wick := Mats.fire(node, 0.25, true)
	wick.position = Vector3(0, 0.14, 0)
	var tw := node.create_tween()
	for i in range(1, path.size()):
		tw.tween_property(node, "global_position", path[i], 0.05)
	var end := path[path.size() - 1]
	tw.tween_callback(func() -> void:
		Sfx.play_at("snap", end, 6.0, 1.8, 50.0)
		Sfx.play_at("ignite", end, 8.0, 0.8, 90.0)
		Mats.fireball(self, end)
		if multiplayer.is_server():
			fire.ignite_area(end, 3.6, by)
			fire.add_ground_fire(end, 3.4, 14.0)
			for cid in creatures:
				(creatures[cid] as Creature).hear_noise(end, 35.0)
		node.queue_free())


func request_ignite(at: Vector3) -> void:
	_ignite_req.rpc_id(1, at)


@rpc("any_peer", "call_local", "reliable")
func _ignite_req(at: Vector3) -> void:
	if multiplayer.is_server():
		var p: Player = players.get(_sender())
		if p and p.global_position.distance_to(at) < 4.0:
			fire.ignite_area(at, 0.8, _sender(), false, false)


# ------------------------------------------------------------ fear
const WHISPERS := [
	"...%s...",
	"%s... over here...",
	"%s, help me... please...",
	"Come out, %s. I won't hurt you.",
	"I can see you, %s.",
	"%s... why did you leave me out here?",
]


## Host: at night the trees sometimes call a player by name. If a friend is playing, the voice may be
## the friend's: the hungry one listens, and learns.
func _whisper_tick() -> void:
	if daylight > 0.25:
		return
	for pid in players:
		var p: Player = players[pid]
		var cd := float(_whisper_cd.get(pid, 0.0 if Settings.has_arg("whisper-test") else randf_range(20.0, 60.0))) - 3.0
		_whisper_cd[pid] = cd
		if cd > 0.0 or not p.alive() or p.in_building or world.in_town(p.global_position, 10.0) or World.is_deep(p.global_position):
			continue
		var stalker: Creature = null
		for cid in creatures:
			var c: Creature = creatures[cid]
			if c.group == "stalker" and c.type != "grafton" and c.state != Creature.DEAD and c.global_position.distance_to(p.global_position) < 90.0:
				stalker = c
				break
		if stalker == null and randf() > 0.3:
			continue
		_whisper_cd[pid] = randf_range(50.0, 110.0)
		# the voice comes from out in the dark: from the stalker if it's lurking at a distance,
		# otherwise from the trees behind you
		var behind := p.look_dir()
		behind.y = 0.0
		var src := p.global_position - behind.normalized() * 28.0
		if stalker and stalker.global_position.distance_to(p.global_position) > 15.0 \
				and stalker.state != Creature.CHASE and stalker.state != Creature.ATTACK:
			src = stalker.global_position
		var friend := 0
		if players.size() > 1 and randf() < 0.5:
			var others: Array = players.keys().filter(func(k): return k != pid)
			friend = int(others[randi() % others.size()])
		_whisper.rpc_id(pid, src, randi() % WHISPERS.size(), friend)


@rpc("authority", "call_local", "reliable")
func _whisper(src: Vector3, line: int, friend: int) -> void:
	if local_player == null:
		return
	var me := local_player.player_name
	Sfx.play_at("breath", src + Vector3.UP * 1.5, 6.0, 0.55, 60.0)
	# the words too, but not your name: the lines were recorded long before you came (voices_make.py: EXTRA)
	Voices.say_at("tree_6" if friend != 0 and players.has(friend) else "tree_%d" % (line % WHISPERS.size()), src + Vector3.UP * 1.5, 8.0, 90.0)
	if Settings.has_arg("probe"):
		print("WHISPER line=", line, " friend=", friend, " dist=", snappedf(src.distance_to(local_player.global_position), 0.1))
	if friend != 0 and players.has(friend):
		var fname := (players[friend] as Player).player_name
		hud.message("It sounds like %s, out in the trees:  \"%s! Over here, quick!\"" % [fname, me], Color(0.85, 0.3, 0.3), 6.0)
	else:
		hud.message("A voice from the trees:  \"%s\"" % (WHISPERS[line % WHISPERS.size()] % me), Color(0.85, 0.3, 0.3), 6.0)


## A stalker breaks cover and charges at close range.
func on_lunge(target: int) -> void:
	if local_player and target == local_player.peer_id and _scare_cd <= 0.0:
		_scare_cd = 40.0
		Sfx.play("jumpscare", -3.0)
		hud.jumpscare()
		local_player.shake = minf(1.0, local_player.shake + 0.6)


## Your flashlight just landed on something that was watching you.
func on_revealed(pid: int) -> void:
	if local_player and pid == local_player.peer_id:
		Sfx.play("sting", -2.0)
		local_player.shake = minf(1.0, local_player.shake + 0.3)


## Builds every creature's body once while the game loads, so the first deer, the first chupacabra or
## the witch's first change at dusk doesn't stutter (the sculpted parts and fur are made once and shared).
func _warm_bodies() -> void:
	var t0 := Time.get_ticks_msec()
	var kinds: Array = GameData.CREATURES.keys()
	kinds.append("witch_crone")
	for k in kinds:
		for v in range(2):
			var r := Models.creature(str(k), v)
			Creature.warm_hulls(r, "witch" if k == "witch_crone" else str(k))
			(r["root"] as Node).free()
	for col: Color in Creature.BLOODS.values():
		Creature.BUTCHER.meat(col)
	print("Built creature bodies in %d ms" % (Time.get_ticks_msec() - t0))
	t0 = Time.get_ticks_msec()
	for w in GameData.weapon_order():   # and every weapon, so picking one up or switching doesn't hitch
		(Models.weapon_view(str(w))["root"] as Node).free()
	print("Built weapons in %d ms" % (Time.get_ticks_msec() - t0))


# ------------------------------------------------------------ test helpers (command-line flags)
func _debug_spawns() -> void:
	if Settings.has_arg("spawn") and local_player:
		var ahead := local_player.global_position + local_player.look_dir() * 14.0
		for kind in Settings.arg("spawn").split(","):
			if GameData.CREATURES.has(kind):
				var at := world.random_point(ahead, 0.0, 5.0, false)
				spawn_creature(kind, at if at != Vector3.INF else ahead)
	if Settings.has_arg("showcase") and local_player:
		var fwd := local_player.look_dir()
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP)
		var kinds := ["squirrel", "deer", "coyote", "tailypo", "bobcat", "bear", "dwarf", "fairy", "chupacabra", "witch", "hidebehind", "grafton", "wendigo", "bigfoot", "grey", "mothman"]
		if Settings.arg("showcase") not in ["", "1", "true"]:   # --showcase=bigfoot,deer: just these
			kinds = Array(Settings.arg("showcase").split(","))
		var sdist := float(Settings.arg("showcase-dist", "11"))
		for i in range(kinds.size()):
			var at := local_player.global_position + fwd * sdist + right * (i - (kinds.size() - 1) * 0.5) * float(Settings.arg("showcase-gap", "2.6"))
			var c := spawn_creature(kinds[i], at)
			if c:
				c.frozen = true
				c.yaw = atan2(-fwd.x, -fwd.z) + deg_to_rad(float(Settings.arg("showcase-turn", "0")))   # 90: side on
				c.rotation.y = c.yaw
				if Settings.has_arg("showcase-pose"):   # e.g. 7: the white doe standing up
					c.pose = int(Settings.arg("showcase-pose"))
	if Settings.has_arg("wound-test") and local_player:
		# screenshots of wounds: every half second, a shot from where you stand into every creature's body
		var wt := Timer.new()
		wt.wait_time = 0.5
		wt.autostart = true
		add_child(wt)
		wt.timeout.connect(func() -> void:
			for cid in creatures.keys():
				var c: Creature = creatures.get(cid)
				if c == null or c.state == Creature.DEAD:
					continue
				var o := local_player.camera.global_position
				var h := float(c.cfg["height"])
				var tgt := c.global_position + Vector3.UP * h * randf_range(0.35, 0.85) + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * h * 0.12
				var sd := (tgt - o).normalized()
				var inv := c.global_transform.affine_inverse()
				c.take_hit(1.0, local_player.peer_id, false, sd, [[inv * o, inv.basis * sd]]))
	if Settings.has_arg("molotov-test") and local_player:
		# after a few seconds, lob a molotov at the nearest monster
		get_tree().create_timer(float(Settings.arg("molotov-test")), true).timeout.connect(func() -> void:
			var best: Creature = null
			for cid in creatures:
				var c: Creature = creatures[cid]
				if c.group != "prey" and (best == null or c.global_position.distance_to(local_player.global_position) < best.global_position.distance_to(local_player.global_position)):
					best = c
			if best:
				var a := local_player.eye_pos()
				var b := best.global_position + Vector3.UP * 0.5
				var pts := PackedVector3Array()
				for i in range(13):
					var k := i / 12.0
					pts.append(a.lerp(b, k) + Vector3(0, 3.0 * k * (1.0 - k), 0))
				request_molotov(pts))
	if Settings.has_arg("hit-test") and local_player:
		# simulated gunshots at the nearest creature, once a second
		var tmr := Timer.new()
		tmr.wait_time = 1.0
		tmr.autostart = true
		add_child(tmr)
		tmr.timeout.connect(func() -> void:
			var best: Creature = null
			for cid in creatures:
				var c: Creature = creatures[cid]
				if c.state != Creature.DEAD and (best == null or c.global_position.distance_to(local_player.global_position) < best.global_position.distance_to(local_player.global_position)):
					best = c
			if best:
				var dir := (best.global_position - local_player.global_position).normalized()
				best.take_hit(float(Settings.arg("hit-test")), local_player.peer_id, false, dir))
	if Settings.has_arg("talk-test"):
		# pretend to walk up and talk to these people, a few seconds apart
		var who: PackedStringArray = Settings.arg("talk-test").split(",")
		for i in range(who.size()):
			get_tree().create_timer(3.0 + i * 2.0, true).timeout.connect(on_talk.bind(who[i]))
	if Settings.has_arg("flashlight") and local_player:
		local_player.flashlight_on = true
	if Settings.has_arg("goggles") and local_player:   # screenshots of night vision
		if Profile.count("goggles") <= 0:
			Profile.add_item("goggles", 1)
		local_player.goggles_on = true
	if Settings.has_arg("thermal") and local_player:   # ...and of the scope helmet's thermal
		if Profile.count("scope_helmet") <= 0:
			Profile.add_item("scope_helmet", 1)
		Profile.helmet_on = true
		local_player.thermal = true
		local_player.goggles_on = true
	if Settings.has_arg("rich"):
		for k in ["hatchet", "spear", "revolver", "shotgun", "rifle", "torch", "bow"]:
			Profile.give_weapon(k)
		Profile.add_item("ammo_357", 30)
		Profile.add_item("ammo_12ga", 20)
		Profile.add_item("ammo_3006", 15)
		Profile.add_item("arrows", 12)
		Profile.add_item("lamp_oil", 3)
		local_player.refresh_loadout()
		local_player.equip_weapon("revolver")
	if Settings.has_arg("weapon") and local_player and GameData.WEAPONS.has(Settings.arg("weapon")):   # screenshots: this in hand
		Profile.give_weapon(Settings.arg("weapon"))
		local_player.refresh_loadout()
		local_player.equip_weapon(Settings.arg("weapon"))
	if Settings.has_arg("butcher"):   # --butcher=deer,bear --butcher-sheet=FILE: pictures of the skinning (scripts/dev/butcher_shots.gd)
		var bs = load("res://scripts/dev/butcher_shots.gd").new()
		bs.game = self
		add_child(bs)
	if Settings.has_arg("death"):   # --death=KIND --death-sheet=FILE: pictures of how it kills you (scripts/dev/death_shots.gd)
		var ds: Node = load("res://scripts/dev/death_shots.gd").new()
		ds.set("game", self)
		add_child(ds)
	if bool(Net.campaign.get("show", false)):   # the home screen's "Monsters & dangerous animals"
		var ms: Node = load("res://scripts/game/monster_show.gd").new()
		ms.set("game", self)
		add_child(ms)
	if Settings.has_arg("death-reel"):   # --death-reel: every monster's way of killing you, one after the other
		var dr: Node = load("res://scripts/dev/death_reel.gd").new()
		dr.set("game", self)
		add_child(dr)
	if Settings.has_arg("no-hud"):   # screenshots: the picture only, no words on screen
		hud.visible = false
	for act: Array in [["fire-at", "fire"], ["reload-at", "reload"], ["aim-at", "aim_toggle"]]:   # screenshots: press these S seconds in
		if Settings.has_arg(act[0]):
			get_tree().create_timer(float(Settings.arg(act[0])), true).timeout.connect(func() -> void:
				Input.action_press(act[1])
				await get_tree().create_timer(0.1).timeout
				Input.action_release(act[1]))
	if Settings.has_arg("lit") and world.deep:   # screenshots: every lamp underground already on
		for g in world.deep._lights.keys():
			world.deep._light_group(str(g), false)


## Walks up to one of each searchable thing (and a signal fire), taps E once, lets go,
## and checks it finished, like a kid who doesn't know to hold the key.
func _search_test() -> void:
	var targets := []
	var seen := {}
	for s in world.spots:
		if not seen.has(s["kind"]):
			seen[s["kind"]] = true
			targets.append(["spot", s])
	if not world.beacons.is_empty():
		targets.append(["beacon", world.beacons[0]])
		if diff_id != "easy" and Profile.count("lamp_oil") == 0:
			Profile.add_item("lamp_oil", 1)
	var t := 3.0
	for e in targets:
		var d: Dictionary = e[1]
		var at: Vector3 = d["pos"]
		get_tree().create_timer(t, true).timeout.connect(func() -> void:
			local_player.global_position = at + Vector3(1.0, 0.6, 0.0)
			local_player.velocity = Vector3.ZERO)
		get_tree().create_timer(t + 0.6, true).timeout.connect(func() -> void:
			print("SEARCHTEST at %s: prompt='%s' (%.1f m away)" % [e[0], local_player.interact_text, local_player.global_position.distance_to(at)])
			Input.action_press("interact"))
		get_tree().create_timer(t + 0.65, true).timeout.connect(func() -> void:
			Input.action_release("interact"))
		get_tree().create_timer(t + 1.2, true).timeout.connect(func() -> void:
			print("SEARCHTEST   filling after letting go: %d%% (%.1f m away, prompt='%s', water=%s)" % [int(local_player.interact_progress * 100.0),
				local_player.global_position.distance_to(at), local_player.interact_text, world.is_water(at)]))
		get_tree().create_timer(t + 3.2, true).timeout.connect(func() -> void:
			var done: bool = (not d["available"]) if e[0] == "spot" else bool(d["lit"])
			var label: String = str(d["kind"]) if e[0] == "spot" else "signal fire"
			print("SEARCHTEST %s %s" % ["PASS" if done else "FAIL", label]))
		t += 4.0
	if not multiplayer.is_server():
		return
	# butcher a deer: drop one dead at your feet, tap E once
	get_tree().create_timer(t, true).timeout.connect(func() -> void:
		var deer := spawn_creature("deer", local_player.global_position + local_player.look_dir() * 1.5)
		deer.take_hit(9999.0, local_player.peer_id, false, local_player.look_dir())
		get_tree().create_timer(1.0, true).timeout.connect(func() -> void:
			print("SEARCHTEST at deer: prompt='%s'" % local_player.interact_text)
			Input.action_press("interact")
			get_tree().create_timer(0.05, true).timeout.connect(func() -> void: Input.action_release("interact")))
		var cid := deer.cid
		var items_before := Profile.items.duplicate()
		get_tree().create_timer(4.0, true).timeout.connect(func() -> void:
			var done := not creatures.has(cid) or (creatures[cid] as Creature).harvested
			print("SEARCHTEST %s deer (pack before %s, after %s)" % ["PASS" if done else "FAIL", items_before, Profile.items])))
	var woods := 0
	for sp in world.spots:
		woods += 1 if sp["kind"] == "wood" else 0
	print("SEARCHTEST woodpiles on the map: %d" % woods)


func _take_shot() -> void:
	var img := get_viewport().get_texture().get_image()
	var path := Settings.arg("screenshot")
	img.save_png(path)
	print("Saved screenshot to ", path)


func _debug_tick(delta: float) -> void:
	if Settings.has_arg("bot") and local_player and started:
		local_player.yaw += delta * 0.3
		local_player.move_vel = local_player.global_basis * Vector3(0, 0, -2.5)


# ------------------------------------------------------------ Cryptid Forest 2's new monsters (the story's API)
# The work is in cf2 (scripts/game/cf2_monsters.gd); these are the short names the story, the boat and the
# train call. All host-authoritative: call them on the host (a client's call is passed to the host).

## Host: one of the new monsters at `pos`: "sheepsquatch", "snallygaster" (opts "mode": "hunt" | "roost" |
## "train", "yaw" and "then" for a roost), "rawhead" (opts "rock_boat") or "knocker" (opts "toward").
## Returns the Creature (or the Rawhead scare's id).
func spawn_story_creature(kind: String, pos: Vector3, opts: Dictionary = {}) -> Variant:
	return cf2.spawn_story_creature(kind, pos, opts)


## The Rawhead's eyes at `pos` on still water, then a huge splash and it's gone. Returns its id;
## cf2.rawhead_done(id) fires everywhere when it's over, cf2.boat_rock(strength, at) at the splash.
func rawhead_scare(pos: Vector3, rock_boat: bool) -> int:
	return cf2.rawhead_scare(pos, rock_boat)


## Number 9's steam blast from `from` along `dir`: knocks the Snallygaster out of the sky. Returns how many
## monsters it caught.
func steam_blast(from: Vector3, dir: Vector3) -> int:
	return cf2.steam_blast(from, dir)


## A searchlight shone from `from` along `dir` for `secs` (or put a Node3D in the "searchlight" group).
func shine_searchlight(from: Vector3, dir: Vector3, secs: float = 0.3) -> void:
	cf2.shine_searchlight(from, dir, secs)


## Number 9's whistle at `pos`: wakes a Snallygaster asleep on its nest (and one already up answers).
func blow_whistle(pos: Vector3) -> void:
	cf2.blow_whistle(pos)


## The knockers: three knocks from `pos` (and a glimpse of one pointing toward `toward`).
func knockers_show_way(pos: Vector3, toward: Vector3, glimpse: bool = true) -> void:
	cf2.knockers_show_way(pos, toward, glimpse)


## The knockers: fast knocking from `pos`, before a cave-in.
func knockers_warn(pos: Vector3) -> void:
	cf2.knockers_warn(pos)


## Host: the Sheepsquatch's wool on a barbed-wire post at `pos`, for everyone. Returns its id.
func place_wool_clue(pos: Vector3, yaw: float = 0.0) -> int:
	return cf2.place_wool_clue(pos, yaw)
