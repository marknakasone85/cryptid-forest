extends Node
## Local-network multiplayer: hosting, joining, finding games on the Wi-Fi, the lobby roster,
## and the shared campaign (world seed, day counter, story progress) which the host saves.

signal roster_changed
signal status(text: String)
signal hosts_changed
signal player_left(id: int)

const GAME_PORT := 24565
const DISCOVERY_PORT := 24566

const TAG := "cryptid-forest"
const PART2_PORTS := 10   # Cryptid Forest 2 hosts and finds games 10 ports up: the two games never meet
var campaign_path := "user://campaign.json"   # test runs with --profile=X use campaign_X.json

var players := {}          # peer id -> {name, level, armor, skills, color}
var in_game := false
var campaign := {}         # the shared world state for this session
var found_hosts := {}      # session id -> {ip, host, players, day, in_game, seen}
var end_reason := ""
var last_status := ""      # the most recent status message, so a freshly loaded menu can show it
var solo := false          # playing alone (Play): the camp isn't shown on the network, and any free port will do
var _loading: CanvasLayer  # "Loading Hollow Creek..." over everything while the world is built

var _listener: PacketPeerUDP
var _sender: PacketPeerUDP
var _bcast_t := 0.0
var _session := ""
var _connecting := 0.0
var _kick_after := {}


func _ready() -> void:
	if Settings.arg("profile") != "":
		campaign_path = "user://campaign_%s.json" % Settings.arg("profile").validate_filename()
	elif Settings.part2 and not OS.has_feature("part2"):
		campaign_path = "user://campaign_p2.json"   # (--part2 in the editor shares Part 1's folder: keep off its save)
	status.connect(func(t: String) -> void: last_status = t)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_online() -> bool:
	var p := multiplayer.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer) \
		and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return is_online() and multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


# ------------------------------------------------------------ host / join / leave
## --port=N runs a test copy beside a real game that is already hosting on this Mac.
func game_port() -> int:
	return int(Settings.arg("port", str(GAME_PORT + (PART2_PORTS if Settings.part2 else 0))))


func discovery_port() -> int:
	return DISCOVERY_PORT + (PART2_PORTS if Settings.part2 else 0)


## The network tag: Cryptid Forest 2 only lists and joins Cryptid Forest 2 games.
func tag() -> String:
	return TAG + ("-2" if Settings.part2 else "")


## `alone`: the Play button. Nobody else is coming, so the camp isn't announced on the network, and if
## the usual port is taken (the game open twice, a test running) the next free one does just as well.
func host_game(alone: bool = false) -> String:
	leave(false)
	var peer := ENetMultiplayerPeer.new()
	var err := ERR_CANT_CREATE
	for i in range(12 if alone else 1):
		err = peer.create_server(game_port() + i, GameData.MAX_PLAYERS - 1)
		if err == OK:
			break
		peer = ENetMultiplayerPeer.new()
	if err != OK:
		return "Couldn't host: port %d is busy. Is the game already open in another window?" % game_port()
	multiplayer.multiplayer_peer = peer
	solo = alone
	_session = str(randi())
	players = {1: _entry(Profile.summary(), 0)}
	campaign = load_campaign()
	stop_listening()
	if not alone:
		_start_broadcast()
	roster_changed.emit()
	return ""


func join_game(ip: String) -> String:
	leave(false)
	ip = ip.strip_edges()
	if ip == "":
		return "Type the host's address first (it's shown in their lobby)."
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, game_port())
	if err != OK:
		return "Couldn't start connecting to %s." % ip
	multiplayer.multiplayer_peer = peer
	_connecting = 8.0
	status.emit("Connecting to %s..." % ip)
	return ""


func leave(go_to_menu: bool = true) -> void:
	_stop_broadcast()
	solo = false
	hide_loading()
	get_tree().paused = false
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players = {}
	in_game = false
	_connecting = 0.0
	roster_changed.emit()
	if go_to_menu:
		last_status = "You left the game."
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _entry(summary: Dictionary, color_index: int) -> Dictionary:
	var e := summary.duplicate(true)
	e["color"] = color_index
	return e


func _free_color() -> int:
	var used := []
	for id in players:
		used.append(int(players[id].get("color", 0)))
	for i in range(GameData.PLAYER_COLORS.size()):
		if not used.has(i):
			return i
	return 0


func player_color(id: int) -> Color:
	var e: Dictionary = players.get(id, {})
	return GameData.PLAYER_COLORS[int(e.get("color", 0)) % GameData.PLAYER_COLORS.size()]


func player_name(id: int) -> String:
	var e: Dictionary = players.get(id, {})
	return str(e.get("name", "Survivor"))


# ------------------------------------------------------------ connection events
func _on_connected() -> void:
	_connecting = 0.0
	status.emit("Connected. Joining camp...")
	_register.rpc_id(1, Profile.summary(), tag(), GameData.GAME_VERSION)


func _on_connection_failed() -> void:
	_connecting = 0.0
	leave(false)
	status.emit("Couldn't reach that game. Same Wi-Fi? Same game (Part 1 or Part 2)? On a Mac, also look in System Settings > Privacy & Security > Local Network: this game has to be switched on, on both computers.")


func _on_server_disconnected() -> void:
	var reason := end_reason if end_reason != "" else "The host closed the game."
	end_reason = ""
	var was_in_game := in_game
	leave(false)
	status.emit(reason)
	if was_in_game:
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		players.erase(id)
		roster_changed.emit()
	player_left.emit(id)
	if multiplayer.is_server():
		_send_roster()


@rpc("any_peer", "call_remote", "reliable")
func _register(summary: Dictionary, tag: String, version: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if tag != tag() or version != GameData.GAME_VERSION:
		_reject(id, "That game is a different version. Put the newest %s on both computers (see INSTALL.md)." % Settings.game_name())
		return
	if players.size() >= GameData.MAX_PLAYERS:
		_reject(id, "That camp is full (%d players)." % GameData.MAX_PLAYERS)
		return
	players[id] = _entry(summary, _free_color())
	_set_difficulty.rpc_id(id, difficulty_id())
	_send_roster()
	if in_game:
		# Late joiners drop straight into the running world.
		be_patient(id, true)
		_load_game.rpc_id(id, campaign_snapshot())


func _reject(id: int, reason: String) -> void:
	_rejected.rpc_id(id, reason)
	_kick_after[id] = 0.5


@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String) -> void:
	end_reason = reason


func update_my_summary() -> void:
	if not is_online():
		return
	if multiplayer.is_server():
		var c: int = int(players.get(1, {}).get("color", 0))
		players[1] = _entry(Profile.summary(), c)
		_send_roster()
	else:
		_update_summary.rpc_id(1, Profile.summary())


@rpc("any_peer", "call_remote", "reliable")
func _update_summary(summary: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and players.has(id):
		players[id] = _entry(summary, int(players[id].get("color", 0)))
		_send_roster()


func _send_roster() -> void:
	_set_roster.rpc(players)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _set_roster(r: Dictionary) -> void:
	players = r
	roster_changed.emit()


# ------------------------------------------------------------ campaign
func load_campaign() -> Dictionary:
	var d: Dictionary = Settings.read_safely(campaign_path)
	return d if d.has("seed") else new_campaign()


func new_campaign() -> Dictionary:
	var seed_value := randi() % 1000000
	if Settings.has_arg("seed"):
		seed_value = int(Settings.arg("seed"))
	if Settings.part2:
		return part2_campaign(seed_value)
	return {"seed": seed_value, "day": 1, "hour": 16.0, "chapter": 0, "progress": {}, "flags": {}, "beacons": [],
		"difficulty": "normal"}


func difficulty_id() -> String:
	var d := str(campaign.get("difficulty", "normal"))
	return d if GameData.DIFFICULTIES.has(d) else "normal"


## Host only: pick Easy / Normal / Hard for this campaign. Everyone in the lobby sees it.
func set_difficulty(id: String) -> void:
	if not multiplayer.is_server() or not GameData.DIFFICULTIES.has(id):
		return
	if not campaign.has("seed"):
		campaign = load_campaign()
	campaign["difficulty"] = id
	save_campaign(campaign)
	_set_difficulty.rpc(id)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _set_difficulty(id: String) -> void:
	campaign["difficulty"] = id
	roster_changed.emit()


func save_campaign(data: Dictionary) -> void:
	campaign = data
	Settings.write_safely(campaign_path, JSON.stringify(data, "\t"))


func reset_campaign() -> void:
	var keep := difficulty_id()
	# steel traps you'd set in the old world come back to your pack (scripts/game/traps.gd keeps who set each)
	var back := 0
	for e in load_campaign().get("traps", []):
		if e is Array and (e as Array).size() > 5 and str(e[5]) == Profile.player_name:
			back += 1
	if back > 0:
		Profile.add_item("trap", back)
		Profile.save_profile()
	var old: Dictionary = Settings.read_safely(campaign_path)
	if int(old.get("day", 1)) > 1 or int(old.get("chapter", 0)) > 0:   # (pressed by mistake? The old one is kept beside it)
		Settings.write_safely(campaign_path.trim_suffix(".json") + "_before_new.json", JSON.stringify(old, "\t"))
	campaign = new_campaign()
	campaign["difficulty"] = keep
	save_campaign(campaign)


func campaign_snapshot() -> Dictionary:
	var scene := get_tree().current_scene
	if scene and scene.has_method("snapshot"):
		return scene.snapshot()
	return campaign


func start_game() -> void:
	if not multiplayer.is_server():
		return
	if not campaign.has("seed"):
		campaign = load_campaign()
	_load_game.rpc(campaign)


## Cryptid Forest 2's own campaign (saved in its own folder): Hollow Creek's story all done (weeks later, Earl's
## search party is at the station with Number 9), a morning, everyone starting in the big tunnel by the Deep
## Line's cage lift. Its first chapter (Story.P2): find out where Wade went.
func part2_campaign(seed_value: int) -> Dictionary:
	var done := {}
	for ci in range(9):
		for o in Story.CHAPTERS[ci]["objectives"]:
			done[str(o["id"])] = true
	return {"seed": seed_value, "day": 5, "hour": 9.0, "chapter": Story.P2, "progress": done, "flags": {"truce": true},
		"beacons": [true, true, true], "difficulty": "easy", "start_at": "deep", "part": 2}


## The home screen's "Monsters & dangerous animals" (monster_show.gd): a throwaway valley of its own, always the
## same one. "" or why it can't.
func start_show() -> String:
	var err := host_game(true)
	if err != "":
		return err
	var c := {"seed": 1977, "day": 1, "hour": 16.0, "chapter": 0, "progress": {}, "flags": {}, "beacons": [],
		"difficulty": "normal", "best": 0}
	if Settings.part2:
		c = part2_chapter(1977, Story.P2)
		c.erase("start_at")
	c["replay"] = true   # (never saved)
	c["show"] = true
	_load_game.rpc(c)
	return ""


## Host only: replay one chapter. It's a throwaway copy of the world: the main campaign isn't touched.
func start_chapter(i: int, extra: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		return
	var base := load_campaign()
	if Settings.part2:
		_load_game.rpc(part2_chapter(int(base.get("seed", 1)), i, extra))
		return
	var days := [1, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
	# everything before this chapter counts as done (people rescued, the knockers befriended...)
	var done := {}
	for ci in range(mini(i, Story.CHAPTERS.size())):
		for o in Story.CHAPTERS[ci]["objectives"]:
			done[str(o["id"])] = true
	var fl := {}
	if i > 6:
		fl["truce"] = true
	var c := {"seed": base["seed"], "day": int(days[clampi(i, 0, days.size() - 1)]), "hour": 15.0, "chapter": i,
		"progress": done, "flags": fl, "beacons": [true, true, true] if i >= 4 else [],
		"difficulty": difficulty_id(), "best": best_chapter(), "replay": true}
	c.merge(extra, true)
	_load_game.rpc(c)


## Cryptid Forest 2: a throwaway copy of the campaign at the start of chapter i (Story.P2 and on): everything
## before it done, with the flags those goals leave behind (the trestle fixed, the lamps lit...).
func part2_chapter(seed_value: int, i: int, extra: Dictionary = {}) -> Dictionary:
	var c := part2_campaign(seed_value)
	var done: Dictionary = c["progress"]
	var fl: Dictionary = c["flags"]
	var then_flags := {"pit_bridge": "bridge_built", "trestle": "trestle_fixed", "rails": "rails_fixed",
		"light_fitted": "searchlight_fitted", "snally_wake": "nest_seen", "hank_wander": "hank_wander"}
	for ci in range(Story.P2, i):
		for o in Story.chapter_at(ci)["objectives"]:
			done[str(o["id"])] = true
			if str(o["type"]) == "flag":
				fl[str(o["flag"])] = true
			var th := str(o.get("then", ""))
			if then_flags.has(th):
				fl[then_flags[th]] = true
	if i > Story.P2 + 4:
		fl["tour_open"] = true
	if i > Story.P2 + 6:
		fl["screech_heard"] = true
	var days := {Story.P2: 5, Story.P2 + 1: 5, Story.P2 + 2: 6, Story.P2 + 3: 6, Story.P2 + 4: 7, Story.P2 + 5: 7,
		Story.P2 + 6: 8, Story.P2 + 7: 9, Story.P2 + 8: 9, Story.P2 + 9: 10, Story.P2 + 10: 10, Story.P2 + 11: 11}
	c["progress"] = done
	c["flags"] = fl
	c["chapter"] = i
	c["day"] = int(days.get(i, 11))
	c["hour"] = 9.0
	c["difficulty"] = difficulty_id()
	c["best"] = best_chapter()
	c["replay"] = true
	if i > Story.P2 + 1:
		c.erase("start_at")   # (only the first two chapters start by the cage lift)
	c.merge(extra, true)
	return c


## Furthest chapter reached in the main campaign (chapter select unlocks up to here).
func best_chapter() -> int:
	var c := campaign if campaign.has("seed") else load_campaign()
	return maxi(int(c.get("best", 0)), int(c.get("chapter", 0)))


@rpc("authority", "call_local", "reliable")
func _load_game(c: Dictionary) -> void:
	campaign = c
	in_game = true
	# Building the valley holds the window still for a few seconds (longer the first time, and on an older
	# Mac): show "Loading" first, so it never looks stuck. The game takes it away once it's drawing.
	show_loading()
	for id in ([1] if not multiplayer.is_server() else Array(multiplayer.get_peers())):
		be_patient(id, true)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/game.tscn")


## A computer that's building the valley says nothing for a while (half a minute on a busy or older Mac), and
## the connection used to take it for gone: the friend was dropped while the game loaded, or in the first seconds
## after it, when a slow computer stalls again. So wait up to three minutes for it, for the first minute of play
## too, and then notice a lost friend after 12 to 40 s.
func be_patient(id: int, on: bool) -> void:
	_patience[id] = int(_patience.get(id, 0)) + 1
	if on:
		_set_patience(id, 120000, 180000)
		return
	var turn: int = _patience[id]
	get_tree().create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		if _patience.get(id, 0) == turn:   # (not if it's loading again: a new chapter, the other valley)
			_set_patience(id, 12000, 40000))


var _patience := {}   # peer id -> counts be_patient's calls, so only the last one counts


func _set_patience(id: int, least: int, most: int) -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or not (id in multiplayer.get_peers()) or (not multiplayer.is_server() and id != 1):
		return   # (friends only have a line to the host)
	var p := peer.get_peer(id)
	if p:
		p.set_timeout(32, least, most)


func show_loading() -> void:
	if _loading == null:
		_loading = CanvasLayer.new()
		_loading.layer = 120
		var bg := ColorRect.new()
		bg.color = Color(0.03, 0.035, 0.04)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_loading.add_child(bg)
		var l := Label.new()
		l.name = "Text"
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 40)
		l.add_theme_color_override("font_color", Color(0.95, 0.75, 0.4))
		l.text = "Loading..."
		_loading.add_child(l)
		add_child(_loading)
	var lt: Label = _loading.get_node("Text")
	var where := "Hollow Creek"
	if Settings.part2:
		where = "Cinder Gap" if Story.map_of(int(campaign.get("chapter", Story.P2))) == "cinder" else "Big Laurel and the Deep Line"
	lt.text = "Loading %s...\n\nBuilding the woods. The first time can take a minute." % where
	if bool(campaign.get("show", false)):
		lt.text = "Finding the monsters...\n\nThe first time can take a minute."
	_loading.visible = true


func hide_loading() -> void:
	if _loading:
		_loading.visible = false


func loading_shown() -> bool:
	return _loading != null and _loading.visible


## Host only: everyone goes back to the lobby (the world is saved first).
func return_to_lobby() -> void:
	if multiplayer.is_server():
		_to_lobby.rpc()


@rpc("authority", "call_local", "reliable")
func _to_lobby() -> void:
	in_game = false
	for id in multiplayer.get_peers():
		be_patient(id, false)
	get_tree().paused = false
	if bool(campaign.get("replay", false)) and multiplayer.is_server():
		campaign = load_campaign()   # back to the real campaign after a chapter replay
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# ------------------------------------------------------------ LAN discovery
func local_addresses() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var s: String = a
		if s.begins_with("192.168.") or s.begins_with("10.") or _is_172_private(s):
			out.append(s)
	return out


func _is_172_private(s: String) -> bool:
	if not s.begins_with("172."):
		return false
	var parts := s.split(".")
	return parts.size() == 4 and int(parts[1]) >= 16 and int(parts[1]) <= 31


func start_listening() -> bool:
	if _listener:
		return true
	_listener = PacketPeerUDP.new()
	if _listener.bind(discovery_port()) != OK:
		_listener = null
		return false
	return true


func stop_listening() -> void:
	if _listener:
		_listener.close()
		_listener = null
	found_hosts.clear()


func _start_broadcast() -> void:
	_sender = PacketPeerUDP.new()
	_sender.set_broadcast_enabled(true)
	_bcast_t = 0.0


func _stop_broadcast() -> void:
	if _sender:
		_sender.close()
		_sender = null


func _broadcast_targets() -> Array:
	var t: Array = ["255.255.255.255", "127.0.0.1"]
	for a in local_addresses():
		var p: PackedStringArray = a.split(".")
		t.append("%s.%s.%s.255" % [p[0], p[1], p[2]])
	return t


func _process(delta: float) -> void:
	for id in _kick_after.keys():
		_kick_after[id] -= delta
		if _kick_after[id] <= 0.0:
			_kick_after.erase(id)
			if multiplayer.multiplayer_peer:
				multiplayer.multiplayer_peer.disconnect_peer(id)
	if _connecting > 0.0:
		_connecting -= delta
		if _connecting <= 0.0 and not is_online():
			_on_connection_failed()
	if _sender and is_host():
		_bcast_t -= delta
		if _bcast_t <= 0.0:
			_bcast_t = 1.0
			var info := {"tag": tag(), "v": GameData.GAME_VERSION, "s": _session, "host": player_name(1),
				"players": players.size(), "max": GameData.MAX_PLAYERS, "day": int(campaign.get("day", 1)),
				"in_game": in_game}
			var bytes := JSON.stringify(info).to_utf8_buffer()
			for target in _broadcast_targets():
				_sender.set_dest_address(target, discovery_port())
				_sender.put_packet(bytes)
	if _listener:
		var changed := false
		while _listener.get_available_packet_count() > 0:
			var pkt := _listener.get_packet()
			var ip := _listener.get_packet_ip()
			var d = JSON.parse_string(pkt.get_string_from_utf8())
			if typeof(d) != TYPE_DICTIONARY or d.get("tag") != tag():
				continue
			var sid := str(d.get("s", ip))
			var prev: Dictionary = found_hosts.get(sid, {})
			var best_ip := ip
			if prev.has("ip") and ip == "127.0.0.1":
				best_ip = prev["ip"]
			d["ip"] = best_ip
			d["seen"] = Time.get_ticks_msec()
			if prev.is_empty():
				changed = true
			found_hosts[sid] = d
		var now := Time.get_ticks_msec()
		for sid in found_hosts.keys():
			if now - int(found_hosts[sid]["seen"]) > 3500:
				found_hosts.erase(sid)
				changed = true
		if changed:
			hosts_changed.emit()
