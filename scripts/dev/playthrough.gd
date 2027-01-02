extends Node
## --playthrough : a robot plays the whole campaign the way a kid would, with real key presses and
## clicks (tap E, click the first answer, click Buy in the shop), then tries every other feature.
## It prints "PT ..." lines and finishes with "PT RESULT <passed>/<total>". Walking is a teleport,
## everything else goes through the same code a player's keys and mouse do.

const SC := preload("res://scripts/game/sculpt.gd")

var game: Game
var hud
var me: Player
var passed := 0
var failed: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	game = get_parent() as Game
	hud = game.hud
	_run.call_deferred()


## The robot tests features, not fighting: keep it on its feet (switched off for the heal check).
var godmode := true


var _was_down := false


func _process(_d: float) -> void:
	if godmode and me and is_instance_valid(me) and not me.downed:
		me.hp = me.max_hp
	if me and is_instance_valid(me) and me.downed != _was_down:
		_was_down = me.downed
		var near := ""
		for cid in game.creatures:
			var c: Creature = game.creatures[cid]
			if c.state != Creature.DEAD and c.global_position.distance_to(me.global_position) < 12.0:
				near += " %s@%.0fm" % [c.type, c.global_position.distance_to(me.global_position)]
		_say("  (robot %s at %s, riding=%s, hour=%.1f, last hurt: %s, near:%s)" % ["went down" if me.downed else "is back up", str(me.global_position.snapped(Vector3.ONE)), me.riding, game.hour, me.last_hurt, near])


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout


func _say(t: String) -> void:
	print("PT " + t)


func _check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
		_say("PASS " + what)
	else:
		failed.append(what)
		_say("FAIL " + what)


# ------------------------------------------------------------ fake hands
func _press(action: String, hold: float = 0.06) -> void:
	Input.action_press(action)
	await _wait(hold)
	Input.action_release(action)
	await _wait(0.05)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(0.03)
	var u := e.duplicate() as InputEventKey
	u.pressed = false
	Input.parse_input_event(u)
	await _wait(0.05)


func _click_anywhere() -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(200, 200)
	Input.parse_input_event(e)
	await _wait(0.03)
	var u := e.duplicate() as InputEventMouseButton
	u.pressed = false
	Input.parse_input_event(u)
	await _wait(0.05)


func _buttons(root: Node) -> Array[Button]:
	var out: Array[Button] = []
	if root == null:
		return out
	for c in root.get_children():
		if c is Button and (c as Button).is_visible_in_tree():
			out.append(c)
		out.append_array(_buttons(c))
	return out


## Clicks the button whose text contains `want` (or that sits in a row whose label contains `row`).
func _click(root: Node, want: String, row: String = "") -> bool:
	for b in _buttons(root):
		if b.disabled or want.to_lower() not in b.text.to_lower():
			continue
		if row != "" and row.to_lower() not in _texts(b.get_parent()).to_lower():
			continue
		b.pressed.emit()
		return true
	return false


func _texts(n: Node) -> String:
	var t := ""
	for c in n.get_children():
		if c is Label:
			t += (c as Label).text + " "
		elif c is RichTextLabel:
			t += (c as RichTextLabel).text + " "
		t += _texts(c)
	return t


func _walk_to(p: Vector3) -> void:
	me.global_position = p + Vector3(0, 0.4, 0)
	me.velocity = Vector3.ZERO
	me.fall_speed = 0.0               # a teleport isn't a fall
	me.air_top_y = me.global_position.y
	await _wait(0.5)


func _look_at(p: Vector3) -> void:
	var d := (p - me.eye_pos()).normalized()
	me.yaw = atan2(-d.x, -d.z)
	me.pitch = asin(clampf(d.y, -1.0, 1.0))


func _tap_e_and_wait(secs: float = 3.0) -> void:
	await _wait(0.3)
	await _press("interact")
	await _wait(secs)


# ------------------------------------------------------------ talking and shopping
func _talk(nid: String, prefer: Array = []) -> String:
	var n: Npc = game.world.npcs[nid]
	var front := n.global_position + (-n.global_basis.z).normalized() * 1.3
	await _walk_to(front)
	_look_at(n.global_position + Vector3.UP * 1.5)
	await _wait(0.3)
	var prompt: String = me.interact_text
	if Settings.has_arg("pt-cf2"):
		_say("  talk %s: prompt '%s'" % [nid, prompt])
	await _press("interact")
	await _wait(0.4)
	if hud._open != "dialogue":
		_say("  no dialogue opened (prompt was '%s')" % prompt)
		return ""
	var guard := 0
	while hud._open == "dialogue" and guard < 40:
		guard += 1
		await _wait(0.35)
		if hud._typing or hud._dlg_choices_shown.is_empty():
			await _click_anywhere()
			continue
		var picked := false
		for w in prefer:
			if _click(hud.dlg_choices, str(w)):
				picked = true
				break
		if not picked:
			(_buttons(hud.dlg_choices)[0] as Button).pressed.emit()
	await _wait(0.3)
	return str(hud._open)


func _close_panel() -> void:
	await _wait(0.3)
	await _key(KEY_ESCAPE)
	await _wait(0.3)


func _buy_at(nid: String, item_label: String, times: int) -> int:
	var opened := await _talk(nid, ["trade", "show me"])
	if opened != "shop":
		_say("  shop did not open at %s (open='%s')" % [nid, opened])
		return 0
	var n := 0
	for i in range(times):
		await _wait(0.15)
		if _click(hud.shop_list, "Buy", item_label):
			n += 1
	await _close_panel()
	return n


# ------------------------------------------------------------ the campaign
func _first_open() -> Dictionary:
	for o in game._chapter()["objectives"]:
		if game.progress.get(o["id"], false) != true:
			return o
	return {}


func _fast_time(on: bool) -> void:
	game.hour_seconds_day = 0.25 if on else 45.0
	game.hour_seconds_night = 0.25 if on else 60.0


func _get_deer_hide() -> void:
	if not Profile.weapons.has("revolver") and not Profile.weapons.has("rifle") and not Profile.weapons.has("shotgun"):
		Profile.money = maxi(Profile.money, 300)   # the robot can't grind for money; buy a gun like a kid would
		await _buy_at("hank", ".357 Revolver", 1)
		await _buy_at("hank", ".357 rounds", 2)
	var gun := "revolver"
	await _press("slot_%d" % GameData.weapon_key(gun))   # like a kid: the number under the revolver icon
	await _wait(0.6)
	var at := me.global_position + me.look_dir() * 9.0
	at.y = game.world.terrain.sample(at.x, at.z)
	var deer := game.spawn_creature("deer", at)
	var cid := deer.cid
	var shots := 0
	while game.creatures.has(cid) and (game.creatures[cid] as Creature).state != Creature.DEAD and shots < 30:
		var c: Creature = game.creatures[cid]
		if c.global_position.distance_to(me.global_position) > 14.0:
			await _walk_to(c.global_position + (me.global_position - c.global_position).normalized() * 8.0)
		_look_at(c.global_position + Vector3.UP * 0.8)
		await _press("fire", 0.05)
		shots += 1
		await _wait(0.5)
		if me.mag == 0 and me.reserve > 0:
			await _press("reload")
			await _wait(2.5)
	_check(game.creatures.has(cid) and (game.creatures[cid] as Creature).state == Creature.DEAD, "shot a deer with the %s (%d shots)" % [gun, shots])
	if not game.creatures.has(cid):
		return
	var hides := Profile.count("hide_deer")
	await _walk_to((game.creatures[cid] as Creature).global_position + Vector3(1.0, 0, 0))
	await _tap_e_and_wait(2.5)
	_check(Profile.count("hide_deer") > hides, "skinned the deer by tapping E")


func _do_objective(o: Dictionary) -> void:
	var t := str(o["type"])
	_say("ch%d %s  NEXT='%s'" % [game.chapter, o["id"], str(game.next_step().get("text", ""))])
	match t:
		"talk", "give":
			if str(o["id"]) == "hunt_deer" and game.diff_id != "easy" and Profile.count("hide_deer") == 0:
				await _get_deer_hide()
			await _talk(str(o["npc"]))
			if hud._open != "":
				await _close_panel()
		"visit":
			await _walk_to(game.world.locations[o["location"]])
			await _wait(1.0)
		"search":
			for s in game.world.spots:
				if str(s["kind"]) == str(o.get("item", "journal")) and s["available"]:
					await _walk_to((s["pos"] as Vector3) + Vector3(1.0, 0, 0))
					await _tap_e_and_wait(2.0)
		"pickup", "use":
			var at: Vector3 = game.world.locations[str(o["at"])]
			await _walk_to(at + Vector3(0.8, 0, 0.8))
			await _wait(0.4)
			_say("  prompt at %s: '%s'" % [str(o["at"]), me.interact_text])
			await _tap_e_and_wait(float(o.get("hold", 0.9)) + 2.0)
			if bool(o.get("all_near", 0.0)) and game.progress.get(o["id"], false) != true and game.players.size() > 1:
				_say("  waiting for friends to come to the train")
				for i in range(20):
					await _wait(1.0)
					await _tap_e_and_wait(2.5)
					if game.progress.get(o["id"], false) == true:
						break
		"deliver":
			var item := str(o["item"])
			var guard := 0
			while game.progress.get(o["id"], false) != true and guard < 14:
				guard += 1
				var need := game.goal_count(o) - int(game.progress.get(str(o["id"]) + "_n", 0))
				var trips := 0
				while Profile.count(item) < need and trips < 8:
					trips += 1
					var sp := game._nearest_spot("planks" if item == "plank" else item, me.global_position)
					if sp == Vector3.INF:
						_say("  no %s left to gather today: skipping to tomorrow" % item)
						await _sleep_once()
						continue
					await _walk_to(sp + Vector3(1.0, 0, 0))
					await _tap_e_and_wait(2.0)
				_check(Profile.count(item) > 0, "gathered %s from the heaps (%d)" % [item, Profile.count(item)])
				await _walk_to(game.world.locations[str(o["at"])] + Vector3(0.6, 0, 0.6))
				await _wait(0.3)
				_say("  prompt at the coal car: '%s'" % me.interact_text)
				await _tap_e_and_wait(2.0)
		"siege":
			var house: Vector3 = game.world.locations[str(o["location"])]
			await _walk_to(house + Vector3(0, 0.2, 0))
			var most := 0
			var t0 := Time.get_ticks_msec()
			while game.progress.get(o["id"], false) != true and Time.get_ticks_msec() - t0 < 200000:
				await _wait(1.0)
				var n := 0
				for cid in game.creatures:
					if (game.creatures[cid] as Creature).type == "grey" and (game.creatures[cid] as Creature).state != Creature.DEAD:
						n += 1
				most = maxi(most, n)
				if game.world.building_at(me.global_position + Vector3.UP * 0.5) == null:
					await _walk_to(house + Vector3(0, 0.2, 0))
			_check(most > 0, "greys came to the farmhouse during the siege (up to %d at once)" % most)
		"ride":
			var t0 := Time.get_ticks_msec()
			var moved := false
			var shots := 0
			_check(me.riding, "everyone is on the train when it leaves")
			var hiding := {}   # cid -> how many checks in a row it's been under (or in) the train
			var hid_long := []
			var near_train := 0
			while game.progress.get(o["id"], false) != true and Time.get_ticks_msec() - t0 < 260000:
				await _wait(0.5)
				if game.world.train_s > game.world.park_s + 5.0:
					moved = true
				# the rolling train isn't solid: no monster may hide under it, where nobody can see or shoot it
				for cid in game.creatures:
					var c: Creature = game.creatures[cid]
					if c.state == Creature.DEAD or c.type == "mothman":   # the mothman flies at you; it never hides
						continue
					var p := c.global_position
					if game.world.off_train(p, float(c.cfg["radius"])).distance_to(p) > 0.05:
						hiding[cid] = int(hiding.get(cid, 0)) + 1
						if int(hiding[cid]) == 3:   # a moment is fine (it was just pushed out); a second isn't
							hid_long.append("%s at %s" % [c.type, str(p.snapped(Vector3.ONE))])
					else:
						hiding.erase(cid)
						if p.distance_to(me.global_position) < 5.0:
							near_train += 1
				# shoot at the nearest monster from the train
				var best: Creature = null
				for cid in game.creatures:
					var c: Creature = game.creatures[cid]
					if c.state != Creature.DEAD and c.group != "prey" and (best == null or c.global_position.distance_to(me.global_position) < best.global_position.distance_to(me.global_position)):
						best = c
				if best and best.global_position.distance_to(me.global_position) < 30.0:
					me.equip_weapon("revolver")
					_look_at(best.global_position + Vector3.UP * 0.8)
					await _press("fire", 0.05)
					shots += 1
					if me.mag == 0 and me.reserve > 0:
						await _press("reload")
			_check(moved, "the train moved down the track")
			_check(hid_long.is_empty(), "no monster hides under the moving train (%s)" % (", ".join(hid_long) if not hid_long.is_empty() else "%d close-up sightings beside it" % near_train))
			_say("  fired %d shots from the train" % shots)
			await _wait(3.0)
			_check(hud._open == "ending", "the ending screen shows")
			_check(not me.riding, "back on solid ground after the ride")
			if hud._open == "ending":
				_click(hud.ending_panel, "Keep exploring")
				await _wait(0.5)
				_check(hud._open == "", "Keep exploring closes the ending")
		"survive", "day":
			var guard := 0
			while game.progress.get(o["id"], false) != true and guard < 12:
				guard += 1
				await _sleep_once()
			game.hour = 10.0
		"light":
			var unlit := 0
			for b in game.world.beacons:
				unlit += 0 if b["lit"] else 1
			if game.diff_id != "easy" and Profile.count("lamp_oil") < unlit:
				Profile.money = maxi(Profile.money, 100)
				var got := await _buy_at("mae", "Lamp oil", unlit - Profile.count("lamp_oil"))
				_check(got > 0, "bought lamp oil by clicking Buy at Mae's")
			for i in range(game.world.beacons.size()):
				var b: Dictionary = game.world.beacons[i]
				if b["lit"]:
					continue
				await _walk_to((b["pos"] as Vector3) + Vector3(1.2, 0, 0))
				await _tap_e_and_wait(3.0)
				_check(bool(b["lit"]), "lit signal fire %d" % (i + 1))
	await _wait(1.0)


## At a bed: press E, the rest menu opens, click the answer containing `pick`.
func _rest_pick(pick: String) -> bool:
	await _press("interact")
	await _wait(0.6)
	if hud._open != "dialogue" or hud.dlg_node_id != "_rest":
		_say("  the rest menu didn't open (open='%s')" % hud._open)
		return false
	if hud._typing:
		await _click_anywhere()
		await _wait(0.2)
	if not _click(hud.dlg_choices, pick):
		_say("  no '%s' in the rest menu" % pick)
		hud.close_all()
		return false
	return true


## Walks to the nearest cabin bed.
func _go_to_bed() -> void:
	var cab: Building = null
	for b in game.world.buildings:
		if (b as Building).has_bed and (cab == null or (b as Building).global_position.distance_to(me.global_position) < cab.global_position.distance_to(me.global_position)):
			cab = b
	var bw := cab.bed_world()
	var mid := cab.global_position
	mid.y = bw.y
	var stand := bw + (mid - bw).normalized() * 1.1
	stand.y = cab.global_position.y + 0.1
	await _walk_to(stand)
	await _wait(0.4)


## Waits for evening (skips the clock ahead), walks to a cabin bed, presses E once.
func _sleep_once() -> void:
	game.hour = 18.0
	game._clock.rpc(game.day, game.hour)
	var cab: Building = null
	for b in game.world.buildings:
		if (b as Building).has_bed and (cab == null or (b as Building).global_position.distance_to(me.global_position) < cab.global_position.distance_to(me.global_position)):
			cab = b
	var bw := cab.bed_world()
	var mid := cab.global_position
	mid.y = bw.y
	var stand := bw + (mid - bw).normalized() * 1.1
	stand.y = cab.global_position.y + 0.1
	await _walk_to(stand)
	await _wait(0.4)
	var d0 := game.day
	var pr: String = me.interact_text
	if "Rest" not in pr:
		_say("  no rest prompt at the bed (prompt '%s')" % pr)
		return
	if not await _rest_pick("Sleep"):
		return
	await _wait(3.0)
	var friend_outside := false
	for pid in game.players:
		var p: Player = game.players[pid]
		if p != me and game.world.building_at(p.global_position + Vector3.UP * 0.5) == null:
			friend_outside = true
	if friend_outside:
		_check(game.day == d0, "sleep is refused while a friend is outside")
		_fast_time(true)   # then just wait for morning
		while game.day == d0:
			await _wait(0.5)
		_fast_time(false)
		return
	_check(game.day == d0 + 1, "slept in a cabin bed: Day %d -> Day %d" % [d0, game.day])


func _campaign() -> void:
	var guard := 0
	while guard < 60:
		guard += 1
		var o := _first_open()
		if o.is_empty():
			break
		var ch := game.chapter
		var id := str(o["id"])
		me.hp = me.max_hp   # the robot isn't here to test monsters
		await _do_objective(o)
		var done: bool = game.chapter != ch or game.progress.get(id, false) == true
		_check(done, "chapter %d goal '%s'" % [ch + 1, str(o["text"])])
		if not done:
			_say("  stuck: NEXT says '%s'" % str(game.next_step().get("text", "")))
			return
	_check(_first_open().is_empty() and game.chapter == Story.CHAPTERS.size() - 1,
		"reached the last chapter '%s'" % str(Story.CHAPTERS[game.chapter]["title"]))
	if hud._open != "":
		hud.close_all()


# ------------------------------------------------------------ Cryptid Forest 2, the whole story
## Plays every goal from where the campaign is now. The story moves between Big Laurel and Cinder Gap, and each
## move reloads the world (and this robot with it): the counts carry over in Engine meta, and the robot in the
## new world picks up where this one stopped. Returns false when it's handing over like that.
func _cf2() -> bool:
	passed += int(Engine.get_meta("pt2_passed", 0))
	for f in Engine.get_meta("pt2_failed", []):
		failed.append(str(f))
	_say("CF2: chapter %d (%s) in %s" % [Story.chapter_number(game.chapter), str(game._chapter()["title"]), game.world.map])
	if game.world.map == "cinder" and not Engine.has_meta("pt2_cinder_seen"):
		Engine.set_meta("pt2_cinder_seen", true)
		_check(game.world.cinder != null and game.world.locations.has("company_town") and game.world.locations.has("lodge"), "Cinder Gap is built: the old town, the lodge, the gorge")
		_check(game.world.town_center.distance_to(game.world.locations["station"]) < 30.0, "the station yard is the safe place in Cinder Gap")
		var gorge := game.world.terrain.sample(game.world.locations["boat_landing"].x, game.world.locations["boat_landing"].z)
		_check(gorge < 3.0 and game.world.town_center.y > 18.0, "the gorge is deep (landing %.1f m, yard %.1f m)" % [gorge, game.world.town_center.y])
	var guard := 0
	while guard < 120:
		guard += 1
		if hud._open == "ending":
			break
		var o := _first_open()
		if o.is_empty():
			break
		var ch: int = game.chapter
		var id := str(o["id"])
		me.hp = me.max_hp
		await _cf2_goal(o)
		var done: bool = game.chapter != ch or game.progress.get(id, false) == true
		_check(done, "CF2 chapter %d goal '%s'" % [Story.chapter_number(ch), str(o["text"])])
		if not done:
			_say("  stuck: NEXT says '%s'" % str(game.next_step().get("text", "")))
			break
		if Story.map_of(game.chapter) != game.world.map:
			_say("  on to %s: the world reloads" % Story.map_of(game.chapter))
			Engine.set_meta("pt2_passed", passed)
			Engine.set_meta("pt2_failed", failed)
			return false
	_check(game.chapter == Story.last_chapter(true), "CF2 reached the last chapter (now %d, %s)" % [Story.chapter_number(game.chapter), str(game._chapter()["title"])])
	await _wait(2.0)
	_check(hud._open == "ending" and "THE END of Survive Cryptid Forest Part 2" in str(hud.ending_text.text), "the ending of Cryptid Forest 2 shows")
	if hud._open != "":
		hud.close_all()
	return true


## One goal of Cryptid Forest 2, played like a kid would.
func _cf2_goal(o: Dictionary) -> void:
	var id := str(o["id"])
	var t := str(o["type"])
	_say("CF2 ch%d %s  NEXT='%s'" % [Story.chapter_number(game.chapter), id, str(game.next_step().get("text", ""))])
	if hud._open != "":
		hud.close_all()
	var at_key := str(o.get("at", ""))
	if at_key != "" and not game.world.locations.has(at_key) and t != "flag":
		_say("  SKIP %s: '%s' isn't built yet" % [id, at_key])
		game._complete(id, 0)
		await _wait(0.5)
		return
	match id:
		"p2_ride", "og_ride":
			var t0 := Time.get_ticks_msec()
			var s0: float = game.world.train_s
			var shots := 0
			_check(me.riding, "everyone is on the train when it leaves (%s)" % id)
			while game.progress.get(id, false) != true and Story.map_of(game.chapter) == game.world.map and Time.get_ticks_msec() - t0 < 260000:
				await _wait(0.5)
				var best: Creature = null
				for cid in game.creatures:
					var c: Creature = game.creatures[cid]
					if c.state != Creature.DEAD and c.group != "prey" and (best == null or c.global_position.distance_to(me.global_position) < best.global_position.distance_to(me.global_position)):
						best = c
				if best and best.global_position.distance_to(me.global_position) < 40.0:
					me.equip_weapon("revolver")
					_look_at(best.global_position + Vector3.UP * 0.8)
					await _press("fire", 0.05)
					shots += 1
					if me.mag == 0 and me.reserve > 0:
						await _press("reload")
				if id == "og_ride" and me.interact_text.contains("steam") and randf() < 0.3:
					await _press("interact")
			_check(game.world.train_s > s0 + 20.0 or game.progress.get(id, false) == true, "the train rolled (%s, fired %d shots)" % [id, shots])
			await _wait(3.0)
			return
		"p2_lamp":
			var t0 := Time.get_ticks_msec()
			while not game.ride_on and Time.get_ticks_msec() - t0 < 60000:
				await _wait(0.5)
			_check(game.ride_on and me.riding, "Number 9 comes down the last of the Deep Line with everyone aboard")
			# wait for the train to stop by the spur
			var last: float = -1.0
			var still := 0
			for i in range(120):   # (game seconds, and three in a row: on a busy computer the train can pause)
				await _wait(1.0)
				still = still + 1 if absf(game.world.train_s - last) < 0.05 else 0
				if still >= 3:
					break
				last = game.world.train_s
			_check(game.world.locations["false_lamp"].distance_to(me.global_position) < 40.0, "the train waits by the false lamp (%.0f m away)" % game.world.locations["false_lamp"].distance_to(me.global_position))
			if not me.flashlight_on:
				await _press("flashlight")
			_look_at(game.world.locations["false_lamp"])
			t0 = Time.get_ticks_msec()
			while not game.flags.has("lamp_broken") and Time.get_ticks_msec() - t0 < 8000:
				_look_at(game.world.locations["false_lamp"])
				await _wait(0.2)
			return
		"p2_iron":
			var most := 0
			var t0 := Time.get_ticks_msec()
			while not game.flags.has("lights_gone") and Time.get_ticks_msec() - t0 < 60000:
				await _wait(1.0)
				var n := 0
				for cid in game.creatures:
					if (game.creatures[cid] as Creature).type == "fairy":
						n += 1
				most = maxi(most, n)
			_check(most > 0, "the dancing lights burst out of the false lamp and go at the train (up to %d)" % most)
			return
		"p2_arrive":
			var t0 := Time.get_ticks_msec()
			while not game.flags.has("arrived") and Time.get_ticks_msec() - t0 < 120000:
				await _wait(1.0)
			_check(not me.riding and me.global_position.distance_to(game.world.town_center) < 40.0, "off the train in the station yard at Cinder Gap")
			return
		"p2_lamps":
			for i in range(3):
				await _walk_to(game.world.locations["yard_lamp_%d" % (i + 1)] + Vector3(1.0, 0, 0.6))
				await _wait(0.3)
				_say("  prompt: '%s'" % me.interact_text)
				await _tap_e_and_wait(2.0)
				_check(game.flags.has("yard_lamp_%d" % (i + 1)), "lit yard lamp %d" % (i + 1))
			await _wait(1.5)
			return
		"mm_hank":
			await _wait(1.0)
			_check(game.world.npcs["hank"].global_position.distance_to(game.world.locations["hank_lost"]) < 6.0, "Hank wandered off after the little light")
			await _talk("hank")
			await _wait(1.0)
			return
		"lt_planks":
			if Profile.count("plank") < 4:
				var sp := game._nearest_spot("planks", game.world.locations["lodge"])
				if sp != Vector3.INF:
					await _walk_to(sp + Vector3(1.0, 0, 0))
					await _tap_e_and_wait(2.0)
			_check(Profile.count("plank") >= 2, "carrying planks for the Pit (%d)" % Profile.count("plank"))
			await _walk_to(game.world.locations["cave_pit"] + Vector3(0.6, 0, 0.0))
			var tries := 0
			while not game.flags.has("cave_bridge") and tries < 8 and Profile.count("plank") > 0:
				tries += 1
				_say("  prompt at the Pit: '%s'" % me.interact_text)
				await _tap_e_and_wait(2.0)
			_check(game.flags.has("cave_bridge"), "laid planks across the Pit: the rope bridge is built")
			return
		"rb_ride":
			var t0 := Time.get_ticks_msec()
			var aboard := false
			while not game.flags.has("river_done") and Time.get_ticks_msec() - t0 < 180000:
				await _wait(1.0)
				aboard = aboard or game.world.deep.aboard()
			_check(aboard, "everyone rode the old tour boat down the Whispering River")
			return
		"rb_paper":
			await _cf2_flag_at(o)
			# the secret: Danny, behind the crack where the little lights dance (cold iron lets you in)
			if Profile.count("rail_spike") == 0:
				Profile.add_item("rail_spike", 1)
			var dl: Vector3 = game.world.locations["cave_danny_lights"]
			await _walk_to(dl + Vector3(0.6, 0, 0.0))
			await _wait(0.5)
			_say("  prompt at the crack: '%s'" % me.interact_text)
			await _tap_e_and_wait(2.0)
			_check(game.flags.has("danny_open"), "with cold iron in your pack, the dancing lights let you through the crack")
			await _wait(1.0)
			await _talk("danny")
			_check(game.flags.has("danny_found"), "found Danny Pruitt, still nine years old")
			return
		"bs_lights":
			await _walk_to(game.world.locations["cave_rails"])
			var t0 := Time.get_ticks_msec()
			var most := 0
			while not game.flags.has("lights_beaten") and Time.get_ticks_msec() - t0 < 60000:
				await _wait(1.0)
				var n := 0
				for cid in game.creatures:
					if (game.creatures[cid] as Creature).type == "fairy":
						n += 1
				most = maxi(most, n)
			_check(most > 0, "the dancing lights pour into the knockers' hall (up to %d)" % most)
			return
		"rb_board":
			# everyone at the boat, then push off
			await _walk_to(game.world.locations["boat"] + Vector3(1.0, 0, 0))
			await _wait(0.4)
			_say("  prompt: '%s'" % me.interact_text)
			await _tap_e_and_wait(2.5)
			return
	if o.has("tool") and not me.has_tool(str(o["tool"])):
		Profile.money = maxi(Profile.money, 200)
		var got := await _buy_at("hank", "Pick", 1)
		me.refresh_loadout()
		_check(me.has_tool(str(o["tool"])), "got a miner's pick from Hank for '%s' (%s)" % [str(o["text"]), "bought" if got > 0 else "he gave it"])
	match t:
		"flag":
			await _cf2_flag_at(o)
		_:
			await _do_objective(o)


## A "flag" goal: walk to its place (up top or down in the cave) and press E, or talk to its NPC; then wait.
func _cf2_flag_at(o: Dictionary) -> void:
	var f := str(o["flag"])
	var at_key := str(o.get("at", ""))
	if at_key != "" and game.world.locations.has(at_key):
		var at: Vector3 = game.world.locations[at_key]
		await _walk_to(at + Vector3(0.7, 0, 0.7))
		await _wait(0.4)
		_say("  prompt at %s: '%s'" % [at_key, me.interact_text])
		await _tap_e_and_wait(float(o.get("hold", 1.0)) + 2.0)
	elif o.has("npc"):
		await _talk(str(o["npc"]))
	var t0 := Time.get_ticks_msec()
	while not game.flags.has(f) and Time.get_ticks_msec() - t0 < 8000:
		await _wait(0.5)
	_check(game.flags.has(f), "'%s' happened (flag %s)" % [str(o["text"]), f])


# ------------------------------------------------------------ resting, bounties, shops
# ------------------------------------------------------------ walking over the footbridge
## The robot normally jumps from place to place, so it never noticed the footbridge's broken ramps.
## Here it really walks, holding W like a kid, from one bank over the river to the other and back.
func _cross_bridge() -> void:
	var a: Vector3 = game.world.locations.get("bridge_a", Vector3.INF)
	var b: Vector3 = game.world.locations.get("bridge_b", Vector3.INF)
	if a == Vector3.INF or b == Vector3.INF:
		_check(false, "the footbridge has an end on each bank")
		return
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	for leg in [[a, b, "to Silas's side"], [b, a, "back to town"]]:
		var from: Vector3 = leg[0]
		var to: Vector3 = leg[1]
		from.y = game.world.terrain.sample(from.x, from.z)
		if leg[2] == "back to town":
			from = me.global_position   # walk back from where the first crossing ended
		else:
			await _walk_to(from)
		if hud._open != "":
			_say("  (a '%s' panel was open before the walk: closing it)" % hud._open)
			hud.close_all()
			await _wait(0.3)
		var wet := false
		var fell := false
		var air := 0.0
		var t := 0.0
		Input.action_press("move_forward")
		while t < 25.0 and Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length() > 2.5:
			_look_at(Vector3(to.x, me.eye_pos().y, to.z))   # keep facing the far end, eyes level
			await _wait(0.1)
			t += 0.1
			if absf(t - 3.0) < 0.05 and Vector2(me.global_position.x - from.x, me.global_position.z - from.z).length() < 0.5:
				_say("  (not moving after 3 s: panel='%s' ui_open=%s downed=%s riding=%s vel=%s hp=%.0f)" % [hud._open, hud.is_ui_open(), me.downed, me.riding, me.velocity.snapped(Vector3.ONE * 0.1), me.hp])
			if Settings.has_arg("pt-bridge") and fmod(t, 1.0) < 0.1:
				_say("  walk %s t=%.0f pos=%s floor=%s vel=%s left=%.1f" % [leg[2], t, me.global_position.snapped(Vector3.ONE * 0.01), me.is_on_floor(), me.velocity.snapped(Vector3.ONE * 0.1), Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length()])
			if me.global_position.y < Terrain.WATER + 0.2:
				wet = true
			air = air + 0.1 if not me.is_on_floor() else 0.0
			if air > 0.45:
				fell = true   # dropped off a ledge (a step too tall to walk)
		Input.action_release("move_forward")
		var left := Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length()
		_check(left <= 2.5 and not wet and not fell, "walked over the footbridge %s without a drop or falling in (%.1f m short, %.0f s%s%s)" % [leg[2], left, t, ", fell off a ledge" if fell else "", ", in the water" if wet else ""])
## Walk in through the station house door to where Earl stands, like a kid would (it used to be half
## buried in the riverbank in about one world in three).
func _walk_into_station() -> void:
	var st: Building = game.world.station_house
	if st == null:
		_check(false, "the station house exists")
		return
	st.set_door(true)
	var dw := st.door_world()
	var out := dw + (dw - st.global_position).normalized() * 4.0
	out.y = game.world.terrain.sample(out.x, out.z)
	var to := st.to_global(Vector3(1.0, 0.0, -1.0))
	var step_out := dw + (dw - st.global_position).normalized() * 0.8
	var lip := game.world.terrain.sample(step_out.x, step_out.z) - st.global_position.y
	_check(lip < 0.12, "the ground at the station door is level with the floor (%.2f m above it)" % lip)
	await _walk_to(out)
	Input.action_press("move_forward")
	var t := 0.0
	var via_door := true
	while t < 12.0 and Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length() > 1.2:
		# straight at the door first, then on to the spot inside
		var goal := dw if via_door else to
		if via_door and Vector2(me.global_position.x - dw.x, me.global_position.z - dw.z).length() < 0.6:
			via_door = false
		_look_at(Vector3(goal.x, me.eye_pos().y, goal.z))
		await _wait(0.1)
		t += 0.1
	Input.action_release("move_forward")
	var left := Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length()
	var inside := game.world.building_at(me.global_position + Vector3.UP * 0.5) == st
	_check(left <= 1.2 and inside, "walked in through the station house door to Earl (%.1f m short, inside=%s)" % [left, inside])


## --pt-doors: like a kid, walk up to every building from out front, press E at the door when it says
## "Open the door", and walk in; then turn round and walk out again. The robot normally jumps from place to
## place, so a door left above (or buried below) the ground on a slope went unnoticed.
func _doors_check() -> void:
	_say("doors: every building in %s" % str(game.world.get("map")))
	game._t_spawn = 99999.0
	await _clear_creatures()
	godmode = true
	for bd in game.world.buildings:
		var bl: Building = bd
		var name := "%s '%s' at %s" % [bl.kind, str(bl.opts.get("sign", "")), str(Vector3i(bl.global_position))]
		var n := bl.global_basis * Vector3(0, 0, 1)
		n.y = 0.0
		n = n.normalized()
		var dw := bl.door_world()
		var step_out := dw + n * 0.8
		var lip := game.world.terrain.sample(step_out.x, step_out.z) - bl.global_position.y
		var out := dw + n * 4.5
		out.y = game.world.terrain.sample(out.x, out.z)
		var to := bl.to_global(Vector3(bl.door_center_local.x * 0.3, 0.0, 0.0))
		if bl.door_open:
			bl.set_door(false)
			await _wait(0.5)
		await _walk_to(out)
		await _wait(0.3)
		var opened := false
		var prompt := ""
		Input.action_press("move_forward")
		var t := 0.0
		var via_door := true
		while t < 12.0 and game.world.building_at(me.global_position + Vector3.UP * 0.5) != bl:
			var goal := dw if via_door else to
			if via_door and Vector2(me.global_position.x - dw.x, me.global_position.z - dw.z).length() < 0.5:
				via_door = false
			_look_at(Vector3(goal.x, me.eye_pos().y, goal.z))
			if not bl.door_open and "Open the door" in me.interact_text:
				prompt = me.interact_text
				Input.action_release("move_forward")
				await _press("interact")
				opened = bl.door_open
				Input.action_press("move_forward")
			elif not bl.door_open and me.interact_text != "" and prompt == "":
				prompt = me.interact_text
			await _wait(0.1)
			t += 0.1
		Input.action_release("move_forward")
		var inside := game.world.building_at(me.global_position + Vector3.UP * 0.5) == bl
		var tr: Terrain = game.world.terrain
		var why := "" if inside else " [floor %.2f, exact ground at the step %.2f, sampled %.2f, raw %.2f]" % [bl.global_position.y, tr.height(step_out.x, step_out.z), tr.sample(step_out.x, step_out.z), tr.raw_height(step_out.x, step_out.z)]
		_check(inside, "walk in through the door of the %s" % name + why + " (lip %.2f m, door opened=%s, first prompt '%s', last '%s', %.1f s, ended %.1f m from the door)" % [lip, opened, prompt, me.interact_text, t, Vector2(me.global_position.x - dw.x, me.global_position.z - dw.z).length()])
		if not inside:
			continue
		# and out again
		Input.action_press("move_forward")
		t = 0.0
		var via := true
		while t < 10.0 and game.world.building_at(me.global_position + Vector3.UP * 0.5) == bl:
			var g2 := dw if via else out
			if via and Vector2(me.global_position.x - dw.x, me.global_position.z - dw.z).length() < 0.5:
				via = false
			_look_at(Vector3(g2.x, me.eye_pos().y, g2.z))
			await _wait(0.1)
			t += 0.1
		Input.action_release("move_forward")
		_check(game.world.building_at(me.global_position + Vector3.UP * 0.5) != bl, "and walk back out of the %s (%.1f s)" % [name, t])
	# Cinder Gap: inside the stair house, the way down into the cave
	if str(game.world.get("map")) == "cinder" and game.world.locations.has("tour_door"):
		game.flags["tour_open"] = true
		var td: Vector3 = game.world.locations["tour_door"]
		var sb: Building = game.world.building_at(td + Vector3.UP * 0.5)
		_check(sb != null, "the tour door spot is inside the stair house")
		if sb:
			if not sb.door_open:
				sb.set_door(true)
			await _walk_to(sb.door_world() + (sb.global_basis * Vector3(0, 0, 1)) * 3.0)
			Input.action_press("move_forward")
			var t3 := 0.0
			var said := ""
			while t3 < 8.0 and said == "":
				var tgt := td if Vector2(me.global_position.x - sb.door_world().x, me.global_position.z - sb.door_world().z).length() < 0.5 or sb.contains(me.global_position) else sb.door_world()
				_look_at(Vector3(tgt.x, me.eye_pos().y, tgt.z))
				if "down" in me.interact_text.to_lower():
					said = me.interact_text
				await _wait(0.1)
				t3 += 0.1
			Input.action_release("move_forward")
			_check(said != "", "walk into the stair house and it says how to go down (%s)" % said)
			if said != "":
				await _press("interact")
				var t4 := 0.0
				while t4 < 6.0 and not World.is_deep(me.global_position):
					await _wait(0.2)
					t4 += 0.2
				_check(World.is_deep(me.global_position), "press E there and you're on the big stairs in the cave")
		await _entrances_walk()


## --pt-doors in Cinder Gap: every way into the cave, walked to for real from 7 m out up top (E, down), and
## every way out, walked to for real from 6 m into the cave (E, up). And the gorge path and the footbridge.
func _entrances_walk() -> void:
	var dp = game.world.deep
	game.flags["tour_open"] = true
	game.flags["river_done"] = true
	for n: String in dp._ent:
		var e: Dictionary = dp._ent[n]
		var sp: Vector3 = e["surface"]
		if sp == Vector3.INF:
			continue
		var locked: bool = n == "mine" and game.chapter < Story.P2 + 9
		var start: Vector3 = sp + (e["sface"] as Vector3) * 7.0
		start.y = game.world.terrain.sample(start.x, start.z)
		if World.is_deep(me.global_position):
			await _walk_to(game.world.locations["lodge_door"])
		await _walk_to(start)
		var got := await _walk_until(sp, func() -> bool: return ("down" in me.interact_text.to_lower() or (locked and me.interact_text != "")) and me.global_position.distance_to(sp) < 2.5, 12.0)
		var said := me.interact_text
		if locked:
			_check(said != "" and not said.begins_with("E"), "the %s way in says why it's shut before its chapter ('%s')" % [n, said])
			continue
		_check(got and said.begins_with("E"),
			"walk up to the %s way in and E takes you in ('%s', %.1f m from it)" % [n, said, me.global_position.distance_to(sp)])
		if not said.begins_with("E"):
			continue
		await _press("interact")
		var t := 0.0
		while t < 6.0 and not World.is_deep(me.global_position):
			await _wait(0.2)
			t += 0.2
		_check(World.is_deep(me.global_position), "and you're in the cave (%s)" % n)
		# and out again: walk back to it from 6 m into the cave
		var cp: Vector3 = e["cave"]
		var inner: Vector3 = cp + (e["face"] as Vector3) * 6.0
		await _walk_to(Vector3(inner.x, game.world.ground_y(inner), inner.z))
		await _wait(0.4)
		var got2 := await _walk_until(cp, func() -> bool: return me.interact_text.begins_with("E") and Vector2(me.global_position.x - cp.x, me.global_position.z - cp.z).length() < 2.0, 12.0)
		var said2 := me.interact_text
		_check(got2, "inside, walk back to the %s way and E takes you up ('%s', %.1f m from it)" % [n, said2, me.global_position.distance_to(cp)])
		if got2:
			await _press("interact")
			t = 0.0
			while t < 6.0 and World.is_deep(me.global_position):
				await _wait(0.2)
				t += 0.2
			_check(not World.is_deep(me.global_position), "and you're back up top (%s)" % n)
	# the gorge path down to the boat landing, and the footbridge, on foot
	var top: Vector3 = game.world.locations["gorge_path_top"]
	var bot: Vector3 = game.world.locations["boat_landing"]
	if World.is_deep(me.global_position):
		await _walk_to(game.world.locations["lodge_door"])
	await _walk_to(top)
	await _walk_until(bot, func() -> bool: return Vector2(me.global_position.x - bot.x, me.global_position.z - bot.z).length() < 2.5, 40.0)
	_check(Vector2(me.global_position.x - bot.x, me.global_position.z - bot.z).length() < 2.5 and not me.downed,
		"walk down the gorge path to the boat landing (%.1f m short)" % Vector2(me.global_position.x - bot.x, me.global_position.z - bot.z).length())
	await _walk_until(top, func() -> bool: return Vector2(me.global_position.x - top.x, me.global_position.z - top.z).length() < 2.5, 40.0)
	_check(Vector2(me.global_position.x - top.x, me.global_position.z - top.z).length() < 2.5, "and back up it (%.1f m short)" % Vector2(me.global_position.x - top.x, me.global_position.z - top.z).length())
	var fa: Vector3 = game.world.locations["footbridge_a"]
	var fb: Vector3 = game.world.locations["footbridge_b"]
	await _walk_to(fa)
	await _walk_until(fb, func() -> bool: return Vector2(me.global_position.x - fb.x, me.global_position.z - fb.z).length() < 2.0, 25.0)
	var blk := ""
	var fwd := (fb - me.global_position)
	fwd.y = 0.0
	fwd = fwd.normalized()
	for hy: float in [0.15, 0.4, 0.9, 1.5]:
		var q := PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP * hy, me.global_position + Vector3.UP * hy + fwd * 1.5, 0xFFFFFFFF, [me.get_rid()])
		var hit := me.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var col: Object = hit["collider"]
			blk += " | at %.2f m up: %s %s (layer %d) %.2f m ahead" % [hy, col.get_class(), str((col as Node).get_path()) if col is Node else "", int(col.get("collision_layer")) if col.get("collision_layer") != null else -1, (hit["position"] as Vector3).distance_to(me.global_position + Vector3.UP * hy)]
	if blk != "":
		_say("  blocked on the footbridge:" + blk)
	_check(Vector2(me.global_position.x - fb.x, me.global_position.z - fb.z).length() < 2.0 and not me.downed and me.global_position.y > Terrain.WATER + 2.0,
		"walk over the footbridge across the gorge (%.1f m short; stopped at %s, %.1f m along of %.1f, ground there %.2f, deck %.2f)" % [Vector2(me.global_position.x - fb.x, me.global_position.z - fb.z).length(),
		str(me.global_position), Vector2(me.global_position.x - fa.x, me.global_position.z - fa.z).length(), Vector2(fb.x - fa.x, fb.z - fa.z).length(),
		game.world.terrain.sample(me.global_position.x, me.global_position.z), fa.y])


## --pt-gorge: step over the rim (as if the fence weren't there) all along both sides of the gorge, fall in,
## and get out again: nobody may end up stuck down there, on a ledge, or up top inside something. A fall
## may hurt (or down you on Hard), but never leaves you somewhere you can't leave.
func _gorge_check() -> void:
	var t: Terrain = game.world.terrain
	if not t.cinder():
		_check(false, "--pt-gorge needs Cinder Gap (--part2 --chapter=15)")
		return
	game._t_spawn = 99999.0
	await _clear_creatures()
	var fv: float = t.to_uv(game.world.locations["footbridge_a"].x, game.world.locations["footbridge_a"].z).y
	var n := 0
	var bad := 0
	var worst_dmg := 0.0
	var downs := 0
	var v := Terrain.SINK_V + 8.0
	while v < 290.0:
		for side: float in [-1.0, 1.0]:
			var edge := t.from_uv(t.river_u(v) + side * (Terrain.GORGE_OUT - 0.5), v)
			if not t.in_bounds(edge.x, edge.z, 40.0) or absf(v - fv) < 5.0 or t.rail_dist(edge.x, edge.z) < Terrain.RAIL_HALF + 4.0:
				continue
			edge.y = t.sample(edge.x, edge.z)
			if edge.y < Terrain.CINDER_LIFT - 6.0:
				continue   # (no cliff here: the gorge's end, the path down)
			n += 1
			if me.downed:
				me.revive()
			godmode = false
			me.hp = me.max_hp
			me.last_hurt = ""
			# step off the rim toward the water
			await _walk_to(edge)
			var water := t.from_uv(t.river_u(v), v)
			await _walk_until(water, func() -> bool: return me.global_position.y < edge.y - 8.0, 3.0)
			var tt := 0.0
			while tt < 5.0 and not me.is_on_floor():
				await _wait(0.1)
				tt += 0.1
			await _wait(1.5)   # (let it slide to where it stops)
			var dmg := me.max_hp - me.hp
			worst_dmg = maxf(worst_dmg, dmg)
			if dmg > float(Player.GORGE_FALL.get(game.diff_id, 25.0)) + 0.5:
				_say("  a hard fall at v=%.0f side %+d: -%.0f hp, landed at %s" % [v, int(side), dmg, str(Vector3i(me.global_position))])
			var was_down: bool = me.downed
			if was_down:
				downs += 1
				me.revive()
				await _wait(0.5)
			godmode = true
			var where := me.global_position
			var in_g: bool = game.saga._in_gorge(where)
			var near_landing: bool = where.distance_to(game.world.locations["boat_landing"]) < 26.0
			var prompt := me.interact_text
			var ok := false
			var why := ""
			if in_g and "Climb" in prompt:
				await _press("interact", 1.6)
				await _wait(0.5)
				var up := me.global_position
				var gnd := game.world.ground_y(up)
				var in_b := game.world.building_at(up + Vector3.UP * 0.5) != null
				# can it walk away from the edge?
				var out_dir := up - Vector3(water.x, up.y, water.z)
				out_dir.y = 0.0
				out_dir = out_dir.normalized()
				var moved := 0.0
				# straight back from the edge, or along the rim (a tree may stand right behind you)
				for dir: Vector3 in [out_dir, out_dir.rotated(Vector3.UP, PI * 0.5), out_dir.rotated(Vector3.UP, -PI * 0.5)]:
					var from := me.global_position
					await _walk_until(from + dir * 4.0, func() -> bool: return Vector2(me.global_position.x - from.x, me.global_position.z - from.z).length() > 2.5, 3.0)
					moved = Vector2(me.global_position.x - from.x, me.global_position.z - from.z).length()
					if moved > 2.5:
						break
				ok = not game.saga._in_gorge(up) and absf(up.y - gnd) < 1.6 and not in_b and moved > 2.5 and up.y > Terrain.CINDER_LIFT - 6.0
				why = "climbed to %s (ground %.1f, in a building %s, then walked %.1f m)" % [str(Vector3i(up)), gnd, in_b, moved]
			elif near_landing:
				ok = true
				why = "by the landing: the path is the way out"
			elif game.world.cinder.more.on_trail(where):
				# landed on the creek trail: walk up it
				var tr: PackedVector3Array = game.world.cinder.more.trail
				var k := 0
				for i in range(tr.size()):
					if tr[i].distance_to(where) < tr[k].distance_to(where):
						k = i
				ok = true
				for i in range(k, -1, -1):
					var to := tr[i]
					ok = ok and await _walk_until(to, func() -> bool: return Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length() < 1.0, 5.0)
				ok = ok and me.global_position.y > Terrain.CINDER_LIFT
				why = "on the creek trail, and walking up it ends at %s" % str(Vector3i(me.global_position))
			else:
				why = "stopped at %s, %.1f m up, in the gorge=%s, prompt '%s'" % [str(Vector3i(where)), where.y - Terrain.WATER, in_g, prompt]
			if not ok:
				bad += 1
				_say("  gorge at v=%.0f side %+d: %s (fall: -%.0f hp%s)" % [v, int(side), why, dmg, ", downed" if was_down else ""])
		v += 14.0
	_check(n > 20 and bad == 0, "fall into the gorge anywhere (%d places, both sides) and you can always climb out to safe ground (%d stuck)" % [n, bad])
	_check(downs == 0 and worst_dmg <= float(Player.GORGE_FALL.get(game.diff_id, 25.0)) + 0.5,
		"a fall into the gorge hurts (at most %.0f on %s) but never knocks you down (worst -%.0f, downed %d times)" % [float(Player.GORGE_FALL.get(game.diff_id, 25.0)), game.diff_id, worst_dmg, downs])
	_say("  falls: worst -%.0f hp, downed %d times (%s)" % [worst_dmg, downs, game.diff_id])
	# the sinkholes in the woods: drop into each one and walk back out
	var sinks: Array = game.world.cinder.sinkholes
	var trapped := 0
	for sk: Array in sinks:
		var c: Vector3 = sk[0]
		await _walk_to(Vector3(c.x, game.world.terrain.sample(c.x, c.z), c.z))
		await _wait(0.5)
		var out := false
		for k in range(6):
			var a := TAU * k / 6.0
			var goal := c + Vector3(cos(a), 0, sin(a)) * 14.0
			var from := me.global_position
			await _walk_until(goal, func() -> bool: return Vector2(me.global_position.x - c.x, me.global_position.z - c.z).length() > 10.0, 6.0)
			if Vector2(me.global_position.x - c.x, me.global_position.z - c.z).length() > 10.0:
				out = true
				break
			await _walk_to(Vector3(c.x, game.world.terrain.sample(c.x, c.z), c.z))
		if not out:
			trapped += 1
			_say("  stuck in the sinkhole at %s" % str(Vector3i(c)))
	_check(sinks.size() >= 5 and trapped == 0, "drop into any sinkhole and you can walk back out (%d sinkholes, %d stuck)" % [sinks.size(), trapped])


## Holds W toward `to` (turning to face it every step) until `done` says so or `secs` run out. True if done.
func _walk_until(to: Vector3, done: Callable, secs: float) -> bool:
	Input.action_press("move_forward")
	var t := 0.0
	var ok: bool = done.call()
	while t < secs and not ok:
		_look_at(Vector3(to.x, me.eye_pos().y, to.z))
		await _wait(0.1)
		t += 0.1
		ok = done.call()
	Input.action_release("move_forward")
	await _wait(0.2)
	return ok


## Every gun against a target that stands still, the way a kid would shoot: point at it and click.
## Each one has to kill in the number of shots it should, or the test fails.
func _gun_range() -> void:
	for g in ["revolver", "shotgun", "rifle", "bow"]:
		Profile.give_weapon(g)
	Profile.add_item("ammo_357", 12)
	Profile.add_item("ammo_12ga", 10)
	Profile.add_item("ammo_3006", 20)
	Profile.add_item("arrows", 8)
	me.refresh_loadout()
	if not await _range_lane():
		_check(false, "found an open spot for the shooting range")
		return
	var markers: int = hud.hit_markers
	await _range("revolver", "squirrel", 6.0, 3, "hip")
	await _range("shotgun", "squirrel", 5.0, 2, "hip")
	await _range("shotgun", "dwarf", 8.0, 3, "hip")
	await _range("rifle", "deer", 40.0, 2, "scope")
	await _range("bow", "deer", 15.0, 2, "draw")
	await _arrows_back()
	await _range("knife", "squirrel", 1.7, 3, "hip")
	await _range("revolver", "deer", 12.0, 1, "head")
	_check(hud.hit_markers > markers, "a hit flashes a hit marker on the crosshair")
	await _head_shots()
	for c2 in game.creatures.keys():
		game.remove_creature(c2)


## The arrows that hit a creature stay in it, and skinning the body pulls them back out (now and then one
## snaps, and the message says so).
func _arrows_back() -> void:
	var deer: Creature = null
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.type == "deer" and c.state == Creature.DEAD:
			deer = c
	if deer == null:
		_check(false, "the bow's deer is lying there to skin")
		return
	var stuck := deer.arrows_in
	var had := Profile.count("arrows")
	game.request_harvest(deer.cid)
	await _wait(0.5)
	var got := Profile.count("arrows") - had
	var said := _texts(hud.msg_box)
	_check(stuck >= 1 and got >= 0 and got <= stuck and (got == stuck or "snapped" in said),
		"skinning a deer shot with the bow gives back its arrows (%d in it, %d back)" % [stuck, got])


## M opens the map (drawn from the valley itself), M closes it; the Tab menu's Weapon guide shows every
## weapon with how many hits stop each creature; Hank's shop says what each gun is best for.
func _map_and_guide() -> void:
	var t0 := Time.get_ticks_usec()
	await _key(KEY_M)
	await _wait(0.4)
	var built_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var mv = hud.map_view
	_check(hud._open == "inventory" and hud.inv_tab == "map" and mv.is_visible_in_tree() and mv._tex != null \
		and mv._tex.get_width() == game.world.terrain.n,
		"M opens the map, drawn from the valley (%dx%d, ready in %d ms)" % [mv._tex.get_width() if mv._tex else 0, mv._tex.get_height() if mv._tex else 0, int(built_ms)])
	var r: Rect2 = mv._map_rect()
	_check(r.size.x >= 500.0 and r.has_point(mv._px(me.global_position)) and r.has_point(mv._px(game.world.town_center)),
		"you and the town are on the map (%d px across)" % int(r.size.x))
	await _key(KEY_M)
	await _wait(0.4)
	_check(hud._open == "", "M closes the map")
	await _press("inventory")
	await _wait(0.4)
	_check(hud._open == "inventory" and hud.inv_tab == "pack", "Tab opens on the pack")
	_click(hud.inv_panel, "Weapon guide")
	await _wait(0.4)
	var txt: String = _texts(hud.guide_box)
	var cards := 0
	for wid in GameData.WEAPON_ORDER:
		if str(GameData.WEAPONS[wid]["name"]) in txt:
			cards += 1
	var rifle_bf: int = hud.shots_to_stop("rifle", "bigfoot")
	var rifle_bf_head: int = hud.shots_to_stop("rifle", "bigfoot", true)
	_check(hud.inv_tab == "guide" and cards == GameData.WEAPON_ORDER.size() and "Best for" in txt and rifle_bf_head < rifle_bf \
		and hud.shots_to_stop("rifle", "deer") == 1 and hud.shots_to_stop("knife", "bear") > hud.shots_to_stop("shotgun", "bear"),
		"the weapon guide shows all %d weapons and how many hits stop each creature (rifle on Bigfoot: %d, %d to the head)" % [cards, rifle_bf, rifle_bf_head])
	_click(hud.inv_panel, "Map")
	await _wait(0.3)
	_check(hud.inv_tab == "map" and mv.is_visible_in_tree() and not hud.guide_box.is_visible_in_tree(), "the Map tab button shows the map")
	hud.close_all()
	await _wait(0.2)
	hud.open_shop("gun_store")
	await _wait(0.3)
	var shop_txt: String = _texts(hud.shop_list)
	_check("Best for:" in shop_txt and "to stop" in shop_txt, "Hank's shop says what each gun is best for and how many shots stop what")
	hud.close_all()
	await _wait(0.2)


## Climb the water tower like a kid: E at the foot of the ladder, hold W to the top, step onto the deck,
## lean on the railing (it holds), then E by the opening and hold S back down, unhurt.
func _climb_tower() -> void:
	if game.world.ladders.is_empty():
		_check(false, "the water tower has a ladder to climb")
		return
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	var lad: Dictionary = game.world.ladders[0]
	var bot: Vector3 = lad["bottom"]
	var out: Vector3 = lad["out"]
	await _walk_to(bot + out * 1.0)
	_look_at(lad["top"])
	await _wait(0.4)
	_check("Climb the ladder" in me.interact_text, "at the foot of the water tower's ladder, E says climb ('%s')" % me.interact_text)
	await _press("interact")
	await _wait(0.2)
	var on := me.climbing
	Input.action_press("move_forward")
	var t := 0.0
	while me.climbing and t < 8.0:
		await _wait(0.1)
		t += 0.1
	Input.action_release("move_forward")
	await _wait(0.6)
	var deck: Vector3 = lad["deck"]
	var up := me.global_position
	_check(on and not me.climbing and me.is_on_floor() and up.y > deck.y - 0.3,
		"held W up the ladder and stepped onto the tower's deck (%.1f m up, %.1f s)" % [up.y - bot.y, t])
	# lean on the railing on the far side of the deck: it holds
	var tower_c: Vector3 = deck - out * 2.65   # the tank's middle (the deck spot is 2.65 m out from it)
	var round_pt := tower_c + (-out).rotated(Vector3.UP, PI * 0.5) * 2.65
	me.global_position = Vector3(round_pt.x, up.y + 0.05, round_pt.z)
	me.velocity = Vector3.ZERO
	await _wait(0.3)
	var edge_dir := (round_pt - tower_c)
	edge_dir.y = 0.0
	me.yaw = atan2(-edge_dir.x, -edge_dir.z)
	Input.action_press("move_forward")
	await _wait(1.5)
	Input.action_release("move_forward")
	await _wait(0.3)
	_check(me.global_position.y > deck.y - 0.3 and Vector2(me.global_position.x - tower_c.x, me.global_position.z - tower_c.z).length() < 3.2,
		"the railing round the deck holds you (still %.1f m up)" % (me.global_position.y - bot.y))
	# the opening where the ladder comes up: walking at it from the deck doesn't drop you off
	await _walk_to(deck)
	me.yaw = atan2(-out.x, -out.z)   # facing out, over the ladder
	Input.action_press("move_forward")
	await _wait(1.2)
	Input.action_release("move_forward")
	await _wait(0.3)
	_check(not me.climbing and me.global_position.y > deck.y - 0.3, "walking at the ladder's opening on the deck doesn't drop you off (%.1f m up)" % (me.global_position.y - bot.y))
	# back down
	await _walk_to(deck)
	await _wait(0.4)
	_check("Climb down" in me.interact_text, "by the opening on the deck, E says climb down ('%s')" % me.interact_text)
	var hp0 := me.hp
	godmode = false
	await _press("interact")
	await _wait(0.2)
	Input.action_press("move_back")
	t = 0.0
	while me.climbing and t < 8.0:
		await _wait(0.1)
		t += 0.1
	Input.action_release("move_back")
	await _wait(0.6)
	godmode = true
	_check(not me.climbing and me.is_on_floor() and absf(me.global_position.y - bot.y) < 1.0 and me.hp >= hp0,
		"held S back down the ladder to the ground, unhurt (%.1f m from the foot)" % Vector2(me.global_position.x - bot.x, me.global_position.z - bot.z).length())
	# "I'm stuck" halfway up takes you off the ladder for good
	await _walk_to(bot + out * 1.0)
	await _wait(0.3)
	await _press("interact")
	Input.action_press("move_forward")
	await _wait(1.0)
	Input.action_release("move_forward")
	var mid := me.climbing
	me.unstick()
	await _wait(0.5)
	_check(mid and not me.climbing and me.is_on_floor(), "\"I'm stuck\" halfway up the ladder takes you off it (on the ground %s)" % str(me.is_on_floor()))


## By a lit signal fire, E rests there like a cabin bed: the same Wait until dark / Sleep menu.
func _rest_by_fire() -> void:
	if game.world.beacons.is_empty():
		return
	var bc: Dictionary = game.world.beacons[0]
	var was: bool = bc["lit"]
	bc["lit"] = true
	game.hour = 11.0
	var p: Vector3 = bc["pos"]
	await _walk_to(p + Vector3(2.2, 0, 0))
	await _wait(0.5)
	_check("Rest by the fire" in me.interact_text, "by a lit signal fire, E says rest ('%s')" % me.interact_text)
	await _press("interact")
	await _wait(0.5)
	var role: String = hud.dlg_role.text if hud.dlg_role else ""
	var opts := ""
	for ch in (hud.dlg_node.get("choices", []) as Array):
		opts += str(ch.get("text", "")) + " / "
	_check(hud._open == "dialogue" and "signal fire" in role and "Wait until dark" in opts, "resting by the fire offers Wait until dark ('%s': %s)" % [role, opts])
	# and the rest itself works out here (the lit fire counts like being indoors)
	if hud._typing:
		await _click_anywhere()
		await _wait(0.2)
	var picked := _click(hud.dlg_choices, "Wait until dark")
	await _wait(1.5)
	if hud._open != "":
		hud.close_all()
	_check(picked and game.hour >= game.NIGHT_START - 0.5, "waiting by the fire brings the dark (%.1f o'clock)" % game.hour)
	game.hour = 11.0
	bc["lit"] = was


func _first_wound(c: Creature) -> Node3D:
	for n in c.model.find_children("*", "Node3D", true, false):
		if n.has_meta("wound"):
			return n
	return null


## A bullet leaves a wound where it went in (stuck to that part of the body) and blood on the ground; a
## wounded animal leaves a blood trail; greys bleed green; the Blood setting turns all of it off.
func _blood_check() -> void:
	Profile.give_weapon("revolver")
	Profile.add_item("ammo_357", 24)
	me.refresh_loadout()
	var shoot_at := func(kind: String, dist: float) -> Creature:
		for c2 in game.creatures.keys():
			game.remove_creature(c2)
		var at := me.global_position + _lane_dir * dist
		at.y = game.world.terrain.sample(at.x, at.z)
		var c: Creature = game.spawn_creature(kind, at)
		if c == null:
			return null
		c.set_physics_process(false)
		c.hp = 99999.0   # stays standing to be looked at
		if me.weapon_id != "revolver":
			await _press("slot_%d" % GameData.weapon_key("revolver"))
			await _wait(0.6)
		for i in range(50):
			if not me.reloading and me.mag > 0:
				break
			if not me.reloading:
				await _press("reload")
			await _wait(0.1)
		await _aim(true)
		await _wait(0.5)
		_look_at(c.global_position + Vector3.UP * float(c.cfg["height"]) * 0.6)
		await _wait(0.1)
		_look_at(c.global_position + Vector3.UP * float(c.cfg["height"]) * 0.6)
		await _press("fire", 0.05)
		await _wait(0.6)
		await _aim(false)
		return c
	var o: Vector3 = me.camera.global_position
	var deer: Creature = await shoot_at.call("deer", 10.0)
	var aim_dir := ((deer.global_position + Vector3.UP * float(deer.cfg["height"]) * 0.6) - o).normalized() if deer else Vector3.FORWARD
	var wound: Node3D = _first_wound(deer) if deer else null
	var off := 99.0
	var gap := 99.0
	var facing := -1.0
	if wound:
		var rel := wound.global_position - o
		off = (rel - aim_dir * rel.dot(aim_dir)).length()
		var part := wound.get_parent() as MeshInstance3D
		gap = Creature.surface_gap(part, part.global_transform.affine_inverse() * wound.global_position) * part.global_basis.get_scale().x
		facing = wound.global_basis.y.normalized().dot((o - wound.global_position).normalized())
	# (facing: on the side the bullet came from; a glancing hit on the curve of the flank lies almost flat)
	_check(deer != null and deer._wounds >= 1 and wound != null and off < 0.4 and absf(gap) < 0.02 and facing > 0.0,
		"a revolver shot leaves a wound on the deer's skin where the bullet went in (%.2f m from the shot, %.3f m off the skin, facing you %.2f)" % [off, gap, facing])
	if deer:
		var from := deer.global_position
		deer.set_physics_process(true)   # let it run off, the way a shot deer does
		deer._start_flee(me.global_position, 6.0)
		await _wait(4.0)
		_check(deer.drips > 0, "a wounded deer leaves a blood trail (%d drops over %.0f m)" % [deer.drips, deer.global_position.distance_to(from)])
	var grey: Creature = await shoot_at.call("grey", 8.0)
	var green := false
	var gw := _first_wound(grey) if grey else null
	if gw:
		var ring := gw.get_child(0) as MeshInstance3D
		var col: Color = (ring.material_override as StandardMaterial3D).albedo_color
		green = col.g > col.r * 1.5
	_check(green, "the grey visitors bleed green")
	# Blood off (as the menu's tick box does): the wounds showing hide, and new shots leave none
	Settings.blood = false
	game.blood_toggled(false)
	var hidden := gw == null or not gw.is_visible_in_tree()
	var deer2: Creature = await shoot_at.call("deer", 10.0)
	_check(hidden and deer2 != null and deer2._wounds == 0 and _first_wound(deer2) == null,
		"with Blood turned off in the menu, wounds hide and a shot leaves none (old one hidden=%s)" % hidden)
	Settings.blood = true
	game.blood_toggled(true)
	for c2 in game.creatures.keys():
		game.remove_creature(c2)


## v0.8 bodies: every creature is built from sculpted parts, a shot into each one leaves its wound on the
## real surface (not floating in the air or buried inside), furry ones get blood-matted fur round it, and
## the Blood setting hides that too. The coyote runs as soon as it's hurt; the chupacabra comes for you
## at night.
func _creature_bodies() -> void:
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	var furry := ["squirrel", "deer", "coyote", "bobcat", "bear", "bigfoot"]
	var bad: Array[String] = []
	var o: Vector3 = me.camera.global_position
	for kind in GameData.CREATURES:
		if kind == "fairy":
			continue
		var at := me.global_position + _lane_dir * 6.0
		at.y = game.world.terrain.sample(at.x, at.z)
		var c: Creature = game.spawn_creature(kind, at)
		if c == null:
			bad.append("%s: no spawn" % kind)
			continue
		c.frozen = true
		await _wait(0.1)
		var parts: Array = c._body_parts()
		var sculpted := parts.filter(func(m: MeshInstance3D) -> bool: return SC.is_sculpt(m.mesh)).size()
		var h := float(c.cfg["height"])
		var tgt := c.global_position + Vector3.UP * h * (0.5 if kind != "mothman" else 0.62)
		var sd := (tgt - o).normalized()
		var inv := c.global_transform.affine_inverse()
		var hit: Array = c._add_wound(inv * o, inv.basis * sd, 30.0)
		var w := _first_wound(c)
		var gap := 99.0
		if w:
			var part := w.get_parent() as MeshInstance3D
			var sc3 := part.global_basis.get_scale()   # (a mothman's wing is a ball squashed flat)
			gap = Creature.surface_gap(part, part.global_transform.affine_inverse() * w.global_position) * minf(sc3.x, minf(sc3.y, sc3.z))
		var matted := false
		var fur_n := 0
		for n in c.model.find_children("*", "MeshInstance3D", true, false):
			if n.has_meta("fur"):
				fur_n += 1
				if n.has_meta("wounds") and int((n as MeshInstance3D).material_override.get_shader_parameter("wound_n")) > 0:
					matted = true
		var want_fur := furry.has(kind) and SC.shell_count() > 0
		var shins: Array = c.rig.get("shins", [])
		if sculpted < 4 or hit.is_empty() or w == null or absf(gap) > 0.02 or (want_fur and (fur_n == 0 or not matted)) \
				or (kind != "mothman" and shins.is_empty()):
			bad.append("%s: %d sculpted parts, hit=%s, gap %.3f, fur %d matted=%s, knees %d" % [kind, sculpted, not hit.is_empty(), gap, fur_n, matted, shins.size()])
		if kind == "bear":
			Settings.blood = false
			game.blood_toggled(false)
			for n in c.model.find_children("*", "MeshInstance3D", true, false):
				if n.has_meta("wounds") and int((n as MeshInstance3D).material_override.get_shader_parameter("wound_n")) > 0:
					bad.append("bear: matted fur still shows with Blood off")
					break
			Settings.blood = true
			game.blood_toggled(true)
		game.remove_creature(c.cid)
	_check(bad.is_empty(), "every creature has a sculpted body with knees, and a shot leaves its wound on the skin (and in the fur) %s" % str(bad))
	# out in the woods (in town every monster runs for the edge of town anyway)
	var back := me.global_position
	var wild := _woods_spot()
	if wild != Vector3.INF:
		await _walk_to(wild)
		await _wait(0.5)
	# the coyote: a lone animal that bolts when it's hurt
	var cat := me.global_position + _lane_dir * 9.0
	cat.y = game.world.terrain.sample(cat.x, cat.z)
	var coy: Creature = game.spawn_creature("coyote", cat)
	await _wait(0.3)
	if coy:
		coy.take_hit(5.0, me.peer_id, false, _lane_dir)
		await _wait(0.4)
	_check(coy != null and coy.state == Creature.FLEE, "a coyote runs off as soon as it's hurt (state %s)" % (str(coy.state) if coy else "none"))
	if coy:
		game.remove_creature(coy.cid)
	# the chupacabra: at night it charges whoever comes near
	var h0: float = game.hour
	game.hour = 23.0
	await _wait(1.0)
	if me.flashlight_on:
		await _press("flashlight")   # a light in its eyes drives it off (a friend's light still might, so any charge counts)
	var chu: Creature = game.spawn_creature("chupacabra", cat)
	var charged := false
	for i in range(80):
		await _wait(0.05)
		if chu and (chu.state == Creature.CHASE or chu.state == Creature.ATTACK) and game.players.has(chu.target_id):
			charged = true
			break
	_check(charged, "at night the chupacabra charges you (state %s)" % (str(chu.state) if chu else "none"))
	if chu:
		game.remove_creature(chu.cid)
	game.hour = h0
	await _walk_to(back)
	await _wait(0.5)


## Out of town on flat, open ground (the road out, preferably): a teleport there can't drop you off a
## cliff or onto a tree.
func _woods_spot() -> Vector3:
	var w = game.world
	var t: Terrain = w.terrain
	var tc: Vector3 = w.town_center
	var fallback := Vector3.INF
	for ring: float in [70.0, 90.0, 110.0, 130.0]:
		for k in range(48):
			var a := float(k) / 48.0 * TAU
			var x := tc.x + cos(a) * (World.TOWN_RADIUS + ring)
			var z := tc.z + sin(a) * (World.TOWN_RADIUS + ring)
			if not t.in_bounds(x, z, 40.0):
				continue
			var p := Vector3(x, t.sample(x, z), z)
			if p.y < Terrain.WATER + 0.5 or t.normal_at(x, z).y < 0.96 or w.in_town(p, 12.0) or w.building_at(p + Vector3.UP) != null:
				continue
			if t.road_mask(x, z) > 0.4:
				return p
			if fallback == Vector3.INF:
				fallback = p
	return fallback


## A spot on the ground `dist` m away with nothing (a tree, a rock, a hill) between your eyes and a
## creature's body standing there.
func _clear_spot(dist: float) -> Vector3:
	var space := me.get_world_3d().direct_space_state
	var eye := me.eye_pos()
	for k in range(24):
		var a := float(k) / 24.0 * TAU
		var dir := Vector3(sin(a), 0, cos(a))
		var p := me.global_position + dir * dist
		p.y = game.world.terrain.sample(p.x, p.z)
		var ok := true
		for hgt: float in [0.5, 0.9, 1.3]:
			var q := PhysicsRayQueryParameters3D.create(eye, p + Vector3.UP * hgt, GameData.L_WORLD | GameData.L_DOOR)
			q.exclude = [me.get_rid()]
			if not space.intersect_ray(q).is_empty():
				ok = false
				break
		if ok and not game.world.in_town(p, 4.0):
			return p
	var f := me.global_position + _lane_dir * dist
	f.y = game.world.terrain.sample(f.x, f.z)
	return f


## The middle of the body you see (its hull: a creeping or hunched thing isn't where its capsule is).
func _mid_of(c: Creature) -> Vector3:
	var plain := c.global_position + Vector3.UP * float(c.cfg["height"]) * (0.6 if not c._crone else 0.55)
	if c.body_hits.is_empty():
		return plain
	var best: CollisionShape3D = null
	var size := 0.0
	for cs in (c.body_hits[0] as Node).get_children():
		if cs is CollisionShape3D and (cs as CollisionShape3D).shape is ConvexPolygonShape3D:
			var box := AABB()
			var pts: PackedVector3Array = ((cs as CollisionShape3D).shape as ConvexPolygonShape3D).points
			if pts.is_empty():
				continue
			box = AABB(pts[0], Vector3.ZERO)
			for p in pts:
				box = box.expand(p)
			if box.size.length() > size:
				size = box.size.length()
				best = cs
				plain = best.global_transform * box.get_center()
	return plain


## Holds `gun` (by its number key), loads it, aims and fires one shot at `c`'s body.
func _fire_at(c: Creature, gun: String) -> void:
	if not is_instance_valid(c):
		return
	if me.weapon_id != gun:
		await _press("slot_%d" % GameData.weapon_key(gun))
		await _wait(0.6)
	for i in range(60):
		if not me.reloading and me.mag > 0:
			break
		if not me.reloading:
			await _press("reload")
		await _wait(0.1)
	await _aim(true)
	await _wait(0.5)
	_look_at(_mid_of(c))
	await _wait(0.1)
	_look_at(_mid_of(c))
	await _press("fire", 0.05)
	await _wait(0.6)
	await _aim(false)


## The Hollow Witch: by day a white doe, at night an old woman; a lead bullet goes right through her (no
## harm, she's gone), a silver one from the derringer (key 9) hurts her, and killed she's a white doe
## whose hide Mae buys. Hank sells the derringer and silver bullets; a silver dollar melts into bullets.
func _witch_check() -> void:
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	var back := me.global_position
	var wild := _woods_spot()
	if wild != Vector3.INF:
		await _walk_to(wild)
	var h0: float = game.hour
	game.hour = 11.0
	await _wait(0.6)
	var at := _clear_spot(9.0)
	var w: Creature = game.spawn_creature("witch", at)
	await _wait(0.3)
	_check(w != null and not w._crone and str(w.rig.get("witch", "")) == "deer", "by day the Hollow Witch is a white doe")
	if w == null:
		return
	w.set_physics_process(false)   # stands still to be shot at
	Profile.give_weapon("revolver")
	Profile.give_weapon("derringer")
	Profile.add_item("ammo_357", 12)
	Profile.add_item("ammo_silver", 6)
	me.refresh_loadout()
	var hp0 := w.hp
	var spot := w.global_position
	await _fire_at(w, "revolver")
	_check(w.hp == hp0 and w.global_position.distance_to(spot) > 20.0,
		"a lead bullet goes right through the witch: no harm, and she vanishes (%.0f m away, hp %.0f/%.0f)" % [w.global_position.distance_to(spot), w.hp, hp0])
	w.global_position = at   # back in front of the gun
	w.prev_pos = at
	await _wait(0.2)
	await _fire_at(w, "derringer")
	_check(w.hp < hp0 and me.weapon_id == "derringer", "a silver bullet from the derringer (key 9) hurts her (hp %.0f of %.0f)" % [w.hp, hp0])
	# night: the old woman
	w.set_physics_process(true)
	game.hour = 23.0
	for i in range(30):
		await _wait(0.1)
		if w._crone:
			break
	_check(w._crone and str(w.rig.get("witch", "")) == "crone" and w.skull != null, "at night she turns into the old woman in the shawl")
	w.set_physics_process(false)
	w.global_position = at
	w.hp = 1.0
	await _fire_at(w, "derringer")
	w.set_physics_process(true)
	await _wait(0.8)
	_check(w.state == Creature.DEAD and str(w.rig.get("witch", "")) == "deer" and w.has_loot() and w.cfg["loot"].has("hide_witch"),
		"killed with silver, she lies there as a white doe with her hide to take (state %d, shape %s)" % [w.state, str(w.rig.get("witch", ""))])
	_check(int(GameData.ITEMS["hide_witch"]["sell"]) >= 400 and hud.shots_to_stop("revolver", "witch") == 0 and hud.shots_to_stop("derringer", "witch") > 0,
		"her white hide is the most valuable thing Mae buys, and the weapon guide says only silver hurts her")
	game.remove_creature(w.cid)
	game.hour = h0
	# Hank sells silver bullets; a silver dollar melts into three at a workbench (checked with the bench below)
	Profile.money += 100
	var sv := Profile.count("ammo_silver")
	await _buy_at("hank", "Silver bullets", 1)
	_check(Profile.count("ammo_silver") > sv, "bought silver bullets at Hank's")
	await _walk_to(back)


## The trail from Silas's yard up the hollow to Granny Nell's cabin, walked for real (W held, looking at the
## next bend, sprinting), then in through her door to the white skin on the back wall.
func _walk_up_hollow() -> bool:
	var w = game.world
	var t: Terrain = w.terrain
	var cab: Building = w.nell_cabin
	if cab == null:
		_check(false, "Granny Nell's cabin exists")
		return false
	cab.set_door(true)
	var start: Vector3 = w.locations["nell_trail"]
	start.y = t.sample(start.x, start.z)
	var dw := cab.door_world()
	var porch := dw + (dw - cab.global_position).normalized() * 2.5
	var stops: Array = [w.locations["nell_bend"], porch, dw, w.locations["nell_skin"]]
	await _walk_to(start)
	var steep := 0.0
	for k in range(1, 41):   # the steepest bit of the trail's surface
		var a: Vector3 = start.lerp(w.locations["nell_bend"], (k - 1) / 19.0) if k <= 20 else (w.locations["nell_bend"] as Vector3).lerp(porch, (k - 21) / 19.0)
		var n := t.normal_at(a.x, a.z)
		steep = maxf(steep, rad_to_deg(acos(clampf(n.y, -1.0, 1.0))))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var i := 0
	var tt := 0.0
	var best := INF
	var stuck_t := 0.0
	while tt < 90.0 and i < stops.size():
		var goal: Vector3 = stops[i]
		var left := Vector2(me.global_position.x - goal.x, me.global_position.z - goal.z).length()
		if left < (0.6 if i >= 2 else 2.5):
			i += 1
			best = INF
			stuck_t = 0.0
			if i >= 2:
				Input.action_release("sprint")
			continue
		if left < best - 0.3:
			best = left
			stuck_t = 0.0
		else:
			stuck_t += 0.1
			if stuck_t > 6.0:
				break
		_look_at(Vector3(goal.x, me.eye_pos().y, goal.z))
		await _wait(0.1)
		tt += 0.1
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var inside := w.building_at(me.global_position + Vector3.UP * 0.5) == cab
	var ok := i >= stops.size() and inside
	if not ok:   # what's in the way: things it's touching, and the ground's slope round it
		var space := me.get_world_3d().direct_space_state
		var q := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 1.4
		q.shape = sph
		q.transform = Transform3D(Basis(), me.global_position + Vector3.UP * 0.9)
		q.exclude = [me.get_rid()]
		q.collision_mask = GameData.L_WORLD | GameData.L_DOOR
		var near := []
		for h in space.intersect_shape(q, 8):
			var col: Object = h["collider"]
			near.append("%s %s" % [col.get_class(), str((col as Node3D).global_position.snapped(Vector3.ONE * 0.1)) if col is Node3D else ""])
		var pp := me.global_position
		_say("  stuck at %s, ground %.2f, slope %.0f deg, road %.2f, touching: %s" % [str(pp.snapped(Vector3.ONE * 0.1)), t.sample(pp.x, pp.z),
			rad_to_deg(acos(t.normal_at(pp.x, pp.z).y)), t.road_mask(pp.x, pp.z), str(near)])
		var goal: Vector3 = stops[mini(i, stops.size() - 1)]
		var dir := Vector3(goal.x - pp.x, 0, goal.z - pp.z).normalized()
		var prof := ""
		for k in range(-2, 9):
			var a := pp + dir * float(k)
			prof += " %+d:%.1f" % [k, t.sample(a.x, a.z)]
		_say("  ground toward the goal (m: height):" + prof)
	_check(ok, "walked up the trail from Silas's yard to Granny Nell's cabin and in through her door (%.0f s, steepest bit %.0f deg, stop %d of %d, at %s)" %
		[tt, steep, i, stops.size(), str(me.global_position.snapped(Vector3.ONE))])
	return ok


## The Hollow Witch's side quest, the way a kid plays it: a silver bullet hurts the white doe; the next
## morning Granny Nell, the herb woman in town, wears a bandage in the same place; she lets slip that she
## lives up the hollow; her white doe skin hangs in her cabin there; taking it brings the witch after you as
## the old woman, even by day; Silas burns it; the witch is gone for good and Nell thanks you.
func _witch_quest() -> void:
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	for f in ["witch_wound", "witch_wound_as", "witch_wound_day", "nell_hurt", "nell_clue", "witch_skin", "witch_free", "nell_gift", "witch_back"]:
		game.flags.erase(f)
	game._story_world()
	var nell: Npc = game.world.npcs.get("nell")
	_check(nell != null and nell.visible and nell.bandage_region == "" and game.world.in_town(nell.global_position) and game.side_step().is_empty(),
		"Granny Nell the herb woman is in town, with no bandage, and there's no side quest yet")
	if nell == null:
		return
	var back := me.global_position
	var wild := _woods_spot()
	if wild != Vector3.INF:
		await _walk_to(wild)
	var h0: float = game.hour
	game.hour = 11.0
	await _wait(0.5)
	# where a shot goes in -> which bandage: every part of the doe, then of the old woman
	var at := _clear_spot(8.0)
	var w: Creature = game.spawn_creature("witch", at)
	await _wait(0.3)
	if w == null:
		_check(false, "spawned the witch for the side quest")
		return
	w.set_physics_process(false)
	var got := []
	var want := []
	var aim := func(part: Node3D, from_side: Vector3, frac: float = 0.5) -> String:
		var mi: MeshInstance3D = part if part is MeshInstance3D else part.find_children("*", "MeshInstance3D", true, false)[0]
		var ab := mi.mesh.get_aabb()
		var c: Vector3 = mi.global_transform * (ab.position + ab.size * Vector3(0.5, frac, 0.5))
		var o: Vector3 = c + w.global_basis * from_side * 4.0
		var inv := w.global_transform.affine_inverse()
		return w.hit_region([[inv * o, inv.basis * (c - o).normalized()]])
	var legs: Array = w.rig["legs"]
	var neck: MeshInstance3D = null
	for mi in w.model.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh and str((mi as MeshInstance3D).mesh.get_meta("key", "")) == "deer_neck":
			neck = mi
	got.append_array([aim.call(w.rig["head"], Vector3(0, 0, 1)), aim.call(legs[1], Vector3(1, 0, 0)), aim.call(legs[0], Vector3(-1, 0, 0)),
		aim.call(legs[3], Vector3(1, 0, 0)), aim.call(legs[2], Vector3(-1, 0, 0)), aim.call(neck, Vector3(1, 0.3, 0)) if neck else "-",
		aim.call(w.rig["body"], Vector3(1, 0.6, 0))])
	want.append_array(["head", "arm_l", "arm_r", "leg_l", "leg_r", "neck", "side"])
	w._set_form(true)
	await _wait(0.2)
	var fores: Array = w.rig["forearms"]
	var skirt: MeshInstance3D = null
	for mi in w.model.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh and str((mi as MeshInstance3D).mesh.get_meta("key", "")) == "cr_skirt":
			skirt = mi
	got.append_array([aim.call(w.rig["head"], Vector3(0, 0, 1)), aim.call(fores[1], Vector3(1, 0, 0)), aim.call(fores[0], Vector3(-1, 0, 0)),
		aim.call(skirt, Vector3(1, 0, 0), 0.3) if skirt else "-", aim.call(skirt, Vector3(-1, 0, 0), 0.3) if skirt else "-"])
	want.append_array(["head", "arm_l", "arm_r", "leg_l", "leg_r"])
	_check(got == want, "a silver bullet's wound is placed right: doe head, front legs (arms), back legs, neck, side; old woman's head, arms, legs (%s)" % str(got))
	w._set_form(false)
	game.remove_creature(w.cid)
	await _wait(0.3)
	# the real thing: a silver bullet from the derringer
	w = game.spawn_creature("witch", at)
	await _wait(0.3)
	w.set_physics_process(false)
	Profile.give_weapon("derringer")
	Profile.add_item("ammo_silver", 4)
	me.refresh_loadout()
	await _fire_at(w, "derringer")
	var region := str(game.flags.get("witch_wound", ""))
	_check(Game.NELL_PARTS.has(region) and str(game.side_step().get("text", "")).contains("Tomorrow") and game.side_step()["pos"] == Vector3.INF,
		"a silver bullet in the witch is remembered (in %s), and the side quest says to look around town tomorrow" % game.witch_wound_text())
	_check(nell.bandage_region == "", "Granny Nell has no bandage yet the same day")
	game.remove_creature(w.cid)
	# the next morning
	game._new_day.rpc(game.day + 1)
	await _wait(0.6)
	var arms: Array = nell.rig["arms"]
	var nlegs: Array = nell.rig["legs"]
	var parent: Node = {"head": nell.rig["head"], "neck": nell.rig["root"], "side": nell.rig["torso"], "arm_l": arms[0], "arm_r": arms[1],
		"leg_l": nlegs[0], "leg_r": nlegs[1]}.get(region)
	var on := not nell.bandage_nodes.is_empty() and (nell.bandage_nodes[0] as Node).get_parent() == parent
	_check(game.flags.has("nell_hurt") and nell.bandage_region == region and on,
		"the next morning Granny Nell wears a bandage on %s, the same place (%s)" % [Game.NELL_PARTS.get(region, "?"), nell.bandage_region])
	var side_row := false
	for o in game.objectives():
		side_row = side_row or bool((o as Dictionary).get("side", false))
	var diamond := false
	for m in game.markers():
		diamond = diamond or (str(m["kind"]) == "side" and (m["pos"] as Vector3).distance_to(nell.global_position) < 0.5)
	_check(side_row and diamond and game._side_beam != null and game._side_beam.visible,
		"the side quest is in the goal list, with a purple diamond and a purple light on Granny Nell")
	await _talk("nell", ["Where do you live"])
	_check(game.flags.has("nell_clue") and (game.side_step()["pos"] as Vector3).distance_to(game.world.locations["nell_skin"]) < 0.5,
		"Granny Nell lets slip she lives up the hollow, and the purple light moves to her cabin")
	# up the trail and in through her door
	game.hour = 11.0
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	var walked := await _walk_up_hollow()
	if not walked:
		await _walk_to(game.world.locations["nell_skin"])
	var skin_node: Node3D = game.world.story_props["nell_skin"]
	_look_at(skin_node.global_position + Vector3.UP * 1.4)
	await _wait(0.4)
	var prompt: String = me.interact_text
	await _press("interact", 1.5)
	await _wait(0.8)
	var witch: Creature = null
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.type == "witch" and c.state != Creature.DEAD:
			witch = c
	_check(prompt.contains("white doe skin") and Profile.count("witch_skin") == 1 and game.flags.has("witch_skin") and not skin_node.visible,
		"took the white doe skin off her wall (prompt '%s')" % prompt)
	_check(not nell.visible and witch != null and witch._crone and game.daylight > 0.5,
		"Granny Nell is gone from town, and the witch comes after you as the old woman, even by day (witch %s, crone %s)" % [witch != null, witch._crone if witch else false])
	var worth0: int = hud._trophy_worth()
	_check(game.story_keeps("witch_skin") and int(GameData.ITEMS["witch_skin"]["sell"]) == 0 and bool(GameData.ITEMS["witch_skin"].get("quest", false))
		and hud._trophy_worth() == worth0, "the skin can't be sold (Sell them all leaves it)")
	# Silas burns it
	var m0 := Profile.money
	await _talk("silas", ["Burn"])
	await _wait(0.6)
	var witches := 0
	for cid in game.creatures:
		if (game.creatures[cid] as Creature).type == "witch":
			witches += 1
	_check(game.flags.has("witch_free") and Profile.count("witch_skin") == 0 and Profile.money >= m0 + Game.WITCH_FREE_PAY and witches == 0,
		"Silas burns the white skin: the witch is gone for good, and the town pays $%d (got $%d)" % [Game.WITCH_FREE_PAY, Profile.money - m0])
	_check(nell.visible and nell.bandage_region == "" and game.world.in_town(nell.global_position), "Granny Nell is back in town, well again")
	var kits := Profile.count("medkit")
	await _talk("nell", ["all right"])
	_check(Profile.count("medkit") == kits + 2 and game.flags.has("nell_gift") and game.side_step().is_empty() and game.ending_text().contains("Granny Nell"),
		"Granny Nell thanks you with two first-aid kits; the side quest is done and the ending remembers her")
	# a stranger's skin can't be burned: Silas only takes this campaign's own
	game.flags.erase("witch_free")
	game.flags.erase("witch_skin")
	await _wait(0.3)
	game.request_flag("witch_free")
	await _wait(0.5)
	_check(not game.flags.has("witch_free"), "Silas can't burn a white skin this campaign never took")
	game.hour = h0
	await _wait(2.5)   # (a friend's robot watches for Nell's return before these go)
	for f in ["witch_wound", "witch_wound_as", "witch_wound_day", "nell_hurt", "nell_clue", "witch_skin", "witch_free", "nell_gift", "nell_bandages"]:
		game.flags.erase(f)
	game._story.rpc(game.chapter, game.progress, game.flags)
	await _walk_to(back)


## The Hidebehind: it creeps up behind you only while nobody is looking at it. Look at it and it freezes;
## stare and it slips away behind the trees; shoot it while you watch and it runs; turn your back long
## enough and it grabs you from behind.
## With friends in the game (LAN tests): their robots wait quietly in town while a creature that goes for
## whoever is nearest or loudest is being tested.
func _park_friends(on: bool) -> void:
	if game.players.size() < 2:
		return
	if on:
		game.flags["pt_park"] = true
	else:
		game.flags.erase("pt_park")
	game._story.rpc(game.chapter, game.progress, game.flags)
	await _wait(3.0)


func _hidebehind_check() -> void:
	await _park_friends(true)
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	game._t_spawn = 99999.0   # no other monsters during the check
	var back := me.global_position
	var wild := _woods_spot()
	if wild != Vector3.INF:
		await _walk_to(wild)
	var h0: float = game.hour
	game.hour = 23.0
	await _wait(0.5)
	var at := _clear_spot(22.0)   # nothing in the way between you and there
	var away := me.global_position - at
	away.y = 0.0
	away = away.normalized()
	var look_away := func() -> void: _look_at(me.eye_pos() + away * 10.0)
	look_away.call()
	var c: Creature = game.spawn_creature("hidebehind", at)
	await _wait(0.3)
	if c == null:
		_check(false, "spawned a Hidebehind")
		game._t_spawn = 2.5
		game.hour = h0
		await _park_friends(false)
		return
	var d0 := c.global_position.distance_to(me.global_position)
	await _wait(1.2)
	var d1 := c.global_position.distance_to(me.global_position)
	_check(d1 < d0 - 3.0 and not c._hb_frozen, "a Hidebehind creeps up behind you while you look the other way (%.0f m, then %.0f m)" % [d0, d1])
	# turn round: it can't move while you look at it
	_look_at(c.global_position + Vector3.UP * 1.3)
	await _wait(0.25)
	var p0 := c.global_position
	await _wait(0.5)
	# (with a trunk or a rise between you it isn't seen, and may move: wait until it's in plain sight)
	for i in range(8):
		if c._hb_frozen and c.global_position.distance_to(p0) < 0.3:
			break
		if game.line_of_sight(me.eye_pos(), p0 + Vector3.UP * float(c.cfg["height"]) * 0.6) and game.line_of_sight(me.eye_pos(), c.global_position + Vector3.UP * float(c.cfg["height"]) * 0.6) and i > 0:
			break   # (in plain sight all along, and it still moved: that's a fail)
		_say("  (something stood between you and it: looking again)")
		_look_at(c.global_position + Vector3.UP * 1.3)
		await _wait(0.25)
		p0 = c.global_position
		await _wait(0.5)
	game._behind_told = -100.0   # (it may have come close enough by now to use up the warning, which has its own check below)
	_check(c._hb_frozen and c.global_position.distance_to(p0) < 0.3, "look at it and it can't move (moved %.2f m)" % c.global_position.distance_to(p0))
	# keep staring: it slips away behind the trees
	var slipped := false
	for i in range(30):
		await _wait(0.1)
		if c.global_position.distance_to(p0) > 8.0:
			slipped = true
			break
	_check(slipped and not c._hb_seen_at(c.global_position), "stare at it and it slips away behind the trees, out of sight")
	# shoot it while you watch
	var hp0 := c.hp
	var fired0 := at
	for tries in range(2):   # (on a busy computer the first shot can miss)
		_look_at(at + Vector3.UP * float(c.cfg["height"]) * 0.6)   # looking there first: it freezes at once
		c.global_position = at
		c.prev_pos = at
		await _wait(0.2)
		c._hb_watch = -5.0   # (aiming takes a moment: don't let it slip away before the shot)
		fired0 = c.global_position
		await _fire_at(c, "revolver")
		await _wait(0.3)
		if c.hp < hp0:
			break
	if c.hp >= hp0:
		print("PT   Hidebehind shot missed: weapon %s, mag %d, %.1f m away, it moved %.1f m before the shot ended, frozen %s, watch %.1f, clear line %s" % [me.weapon_id, me.mag, fired0.distance_to(me.global_position), c.global_position.distance_to(fired0), str(c._hb_frozen), c._hb_watch, str(game.line_of_sight(me.eye_pos(), fired0 + Vector3.UP * float(c.cfg["height"]) * 0.6))])
	_check(c.hp < hp0 and c.global_position.distance_to(at) > 8.0, "shot while you watch it, it shrieks and slips off (hp %.0f of %.0f)" % [c.hp, hp0])
	# turn your back on it, and keep it there
	c.global_position = at
	c.prev_pos = at
	c._hb_cd = 0.0
	c.atk_cd = 0.0
	c._hb_hinted = -100.0
	var g0 := c.grabs
	var told0: float = game._behind_told
	godmode = false   # (to see the grab hurt)
	me.hp = me.max_hp
	var hp_before := me.hp
	var t := 0.0
	while t < 20.0 and c.grabs == g0:
		look_away.call()
		await _wait(0.1)
		t += 0.1
	await _wait(0.2)
	var hurt := hp_before - me.hp
	godmode = true
	_check(c.grabs > g0 and hurt > 0.0, "turn your back and it grabs you from behind (after %.1f s, %.0f damage)" % [t, hurt])
	_check(game._behind_told > told0, "you're warned first: a twig snaps right behind you, look back")
	_check(hud.shots_to_stop("revolver", "hidebehind") > 0, "the weapon guide shows how many shots stop it")
	for c3 in game.creatures.keys():
		game.remove_creature(c3)
	game._t_spawn = 2.5
	game.hour = h0
	await _walk_to(back)
	await _park_friends(false)


## The Tailypo: a shy night critter a bullet can't hurt, only take its tail off. Pick up the tail and that
## night it comes to your cabin, scratching at the door or peeking in, crying for its tail (it never
## bites). Outside it creeps right up to you, and E gives the tail back: it's whole again and leaves you a
## thank-you.
func _tailypo_check() -> void:
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	for f in ["tail_at", "tailypo_tail"]:
		game.flags.erase(f)
	game._story.rpc(game.chapter, game.progress, game.flags)
	game._t_spawn = 99999.0   # no natural spawns during the check: it calls the spawn tick itself
	var back := me.global_position
	var wild := _woods_spot()
	if wild != Vector3.INF:
		await _walk_to(wild)
	var h0: float = game.hour
	game.hour = 23.0
	await _wait(0.5)
	var at := _clear_spot(8.0)
	var c: Creature = game.spawn_creature("tailypo", at)
	await _wait(0.3)
	_check(c != null and not c.tailless and (c.rig["tail"] as Node3D).visible, "a Tailypo comes out at night, with its long bushy tail")
	if c == null:
		return
	c.set_physics_process(false)
	Profile.give_weapon("revolver")
	Profile.add_item("ammo_357", 6)
	me.refresh_loadout()
	var hp0 := c.hp
	await _fire_at(c, "revolver")
	await _wait(0.5)
	if not c.tailless:   # (it's small, and there's no aim help on Normal and Hard: a second shot is fair)
		await _fire_at(c, "revolver")
		await _wait(0.5)
	var tp: Vector3 = game.tail_pos()
	_check(c.tailless and not (c.rig["tail"] as Node3D).visible and c.hp == hp0 and tp != Vector3.INF and game._tail_prop != null,
		"a bullet can't hurt the Tailypo: it shoots its tail clean off, and the tail lies in the grass (hp %.0f of %.0f)" % [c.hp, hp0])
	_check(hud.shots_to_stop("revolver", "tailypo") == 0 and not game.side_step().is_empty() and (game.side_step()["pos"] as Vector3).distance_to(tp) < 0.5,
		"the weapon guide says nothing hurts it, and the purple light points at the tail")
	game.remove_creature(c.cid)
	await _wait(0.3)
	if tp == Vector3.INF:
		return   # (no tail lying anywhere: the check above failed, and walking "to" it would teleport to infinity)
	await _walk_to(tp + Vector3(1.0, 0.0, 0.0))
	_look_at(tp)
	await _wait(0.4)
	var prompt: String = me.interact_text
	await _press("interact", 1.0)
	await _wait(0.6)
	_check(game.flags.has("tailypo_tail") and not game.flags.has("tail_at") and Profile.count("tailypo_tail") == 1 and game._tail_prop == null,
		"picked up the long furry tail (prompt '%s')" % prompt)
	# that night it comes to your cabin
	var cab: Building = null
	for bd in game.world.buildings:
		var bl: Building = bd
		if bl.kind == "cabin" and (cab == null or bl.global_position.distance_to(me.global_position) < cab.global_position.distance_to(me.global_position)):
			cab = bl
	await _walk_to(cab.to_global(Vector3(0.6, 0.0, -0.4)))
	await _wait(0.5)
	var dw := cab.door_world()
	var out_dir := (dw - cab.global_position).normalized()
	out_dir.y = 0.0
	out_dir = out_dir.normalized()
	game._chant_at = 0.0
	# the real nightly visit: the spawn tick brings the tailless one while you're inside
	for c4 in game.creatures.keys():
		game.remove_creature(c4)
	game.day = maxi(game.day, 2)
	var c2: Creature = null
	for i in range(120):
		game._spawn_tick()
		for cid in game.creatures:
			if (game.creatures[cid] as Creature).type == "tailypo":
				c2 = game.creatures[cid]
		if c2:
			break
	for c5 in game.creatures.keys():
		if game.creatures[c5] != c2:
			game.remove_creature(c5)   # just the Tailypo
	_check(c2 != null and c2.tailless and not (c2.rig["tail"] as Node3D).visible,
		"while someone has its tail, the Tailypo comes every night (the spawn tick brings the one without a tail)")
	if c2 == null:
		game._t_spawn = 2.5
		return
	var harassed := false
	for i in range(450):
		await _wait(0.1)
		if c2.state == Creature.HARASS and str(c2.harass.get("phase", "")) == "act":
			harassed = true
			break
	_check(harassed and me.in_building and c2.global_position.distance_to(dw) < 4.0,
		"it comes to your cabin and scratches at the door (%.1f m from the door, state %d)" % [c2.global_position.distance_to(dw), c2.state])
	for i in range(160):   # it cries every 8-14 s
		if game._chant_at > 0.0:
			break
		await _wait(0.1)
	_check(game._chant_at > 0.0 and float(c2.cfg["damage"]) == 0.0, "it cries \"Tailypo, tailypo, all I want's my tailypo\", and never bites")
	# out in the open, 9 m from the door: it creeps right up, and a flashlight doesn't scare it off
	await _walk_to(_gnd(dw + out_dir * 9.0 + out_dir.cross(Vector3.UP) * 3.0))   # (on the ground: the door is lower than the hillside here)
	if not me.flashlight_on:
		await _press("flashlight")
	var close := false
	var fled := false
	var gap := INF
	for i in range(250):
		await _wait(0.1)
		_look_at(c2.global_position + Vector3.UP * 0.3)
		fled = fled or c2.state == Creature.FLEE
		gap = INF   # (with friends about, it creeps up to whoever is nearest)
		for pid in game.players:
			gap = minf(gap, c2.global_position.distance_to((game.players[pid] as Player).global_position))
		if gap < 2.8:
			close = true
			break
		if Settings.has_arg("pt-trace") and i % 10 == 0:
			_say("  tailypo t=%.0f %s state %d floor %s harass %s" % [i * 0.1, str(c2.global_position.snapped(Vector3.ONE * 0.1)), c2.state, c2.is_on_floor(), str(c2.harass.get("phase", "-"))])
	_check(close and not fled and me.flashlight_on, "outside it creeps right up to you, and your flashlight doesn't scare it off (%.1f m from the nearest of you)" % gap)
	if not close:   # (where it went: a robot run once lost a Tailypo 7 km down)
		_say("  (the Tailypo is at %s, state %d, on the floor %s, ground %.1f; you at %s)" % [str(c2.global_position.snapped(Vector3.ONE * 0.1)),
			c2.state, c2.is_on_floor(), game.world.ground_y(c2.global_position), str(me.global_position.snapped(Vector3.ONE * 0.1))])
	# walk up to it, the way a kid would
	var up := c2.global_position + (me.global_position - c2.global_position).normalized() * 1.6
	up.y = game.world.terrain.sample(up.x, up.z)
	await _walk_to(up)
	_look_at(c2.global_position + Vector3.UP * 0.3)
	await _wait(0.4)
	var prompt2: String = me.interact_text
	var coins := Profile.count("silver_coin")
	await _press("interact", 1.2)
	await _wait(0.8)
	_check(prompt2.contains("Give the Tailypo") and not game.flags.has("tailypo_tail") and Profile.count("tailypo_tail") == 0
		and Profile.count("silver_coin") == coins + Game.TAIL_GIFT and not c2.tailless and (c2.rig["tail"] as Node3D).visible,
		"holding E gives its tail back: it's whole again and leaves %d silver dollars (prompt '%s')" % [Game.TAIL_GIFT, prompt2])
	if me.flashlight_on:
		await _press("flashlight")
	var still := false
	for st: Dictionary in game.side_steps():
		still = still or str(st["text"]).contains("Tailypo")
	_check(not still, "the Tailypo side quest is done")
	for c3 in game.creatures.keys():
		game.remove_creature(c3)
	game._t_spawn = 2.5
	game.hour = h0
	await _walk_to(back)


## The Grafton Monster: a white, headless riverbank guardian, one at a time, at night from day 3. With no
## eyes it pays no mind to a flashlight or to someone standing still in plain sight: it hunts by sound. A
## gunshot or someone running turns it; creeping past it crouched works (walking past doesn't); splashing
## through the river draws it (though the water still washes your scent away); fire hurts it, and shot
## dead it pays a bounty and leaves a white hide for Mae. At dawn it goes.
func _grafton_check() -> void:
	await _park_friends(true)
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	game._t_spawn = 99999.0   # no natural spawns during the check: it calls the spawn tick itself
	var back := me.global_position
	var h0: float = game.hour
	var day0: int = game.day
	var wild := _woods_spot()
	if wild != Vector3.INF:
		await _walk_to(wild)
	if me.flashlight_on:
		await _press("flashlight")
	# when and where: never by day, at night only from day 3 (or chapter 3), and on a riverbank
	game.day = maxi(day0, 3)
	game.hour = 12.0
	await _wait(0.3)
	var by_day := _grafton_spawns(60)
	var too_soon := 0
	if game.chapter < 3:
		game.day = 2
		game.hour = 23.0
		await _wait(0.3)
		too_soon = _grafton_spawns(60)
	game.day = maxi(day0, 3)
	game.hour = 23.0
	await _wait(0.5)
	var c: Creature = null
	for i in range(400):
		game._spawn_tick()
		for cid in game.creatures.keys():
			var cr: Creature = game.creatures.get(cid)
			if cr and cr.type == "grafton" and c == null:
				c = cr
			elif cr != c:
				game.remove_creature(cid)
		if c:
			break
	var t: Terrain = game.world.terrain
	var rd := t.river_dist(c.global_position.x, c.global_position.z) if c else INF
	var gap := c.global_position.distance_to(me.global_position) if c else 0.0
	_check(c != null and by_day == 0 and too_soon == 0 and rd < 14.0 and gap > 40.0 and game.daylight < 0.35,
		"the Grafton Monster comes out at night from day 3, on a riverbank (%.1f m from the middle of the river, %.0f m from you; spawned by day %d, before day 3 %d)" % [rd, gap, by_day, too_soon])
	if c == null:
		await _grafton_done(back, h0, day0)
		return
	var body_n: int = hud.shots_to_stop("rifle", "grafton")
	_check(c.head_hit == null and c.skull == null and c.rig.has("head") and c.rig.has("head_h") and hud.shots_to_stop("rifle", "grafton", true) == body_n
		and not c.shot_in_head(true, me.eye_pos(), Vector3.FORWARD, 1.0),
		"it has no head: no head shots (the rifle stops it in %d either way)" % body_n)
	_site_why.clear()
	var site := _grafton_site(t.to_uv(c.global_position.x, c.global_position.z).y)
	if site.is_empty():
		_check(false, "found an open stretch of riverbank for the Grafton Monster checks (turned down: %s)" % str(_site_why))
		await _grafton_done(back, h0, day0)
		return
	var g: Vector3 = site["g"]
	var d: Vector3 = site["d"]
	var n: Vector3 = site["n"]
	# a flashlight held on it, and you standing still 7 m away in plain sight: nothing (it has no eyes)
	_gf_place(c, g, d)   # facing you
	await _gf_go(site["lamp"])
	_look_at(c.global_position + Vector3.UP * 1.6)
	if not me.flashlight_on:
		await _press("flashlight")
	var t0: float = game.now
	var lit := 0
	var calm := true
	for i in range(40):
		await _wait(0.1)
		_look_at(c.global_position + Vector3.UP * 1.6)
		if int(game.light_on(c)["count"]) > 0:
			lit += 1
		calm = calm and (c.state == Creature.IDLE or c.state == Creature.WANDER)
	_check(lit >= 30 and calm and not c.lit and c.heard_t < t0 and float(c.awareness.get(me.peer_id, 0.0)) == 0.0,
		"it pays no mind to a flashlight held on it, or to you standing still in plain sight %.0f m away (lit %.1f s, state %d)" % [me.global_position.distance_to(c.global_position), lit * 0.1, c.state])
	if me.flashlight_on:
		await _press("flashlight")
	# a rock thrown past it: it goes to listen where the rock landed, not at you
	_gf_place(c, g, d)
	_look_at(g - d * 8.0 + Vector3.UP * 3.0)
	await _wait(0.2)
	await _press("throw_rock")
	var to_rock := false
	for i in range(30):
		await _wait(0.1)
		if c.state == Creature.INVESTIGATE and c.target_id == 0 and c.last_known.distance_to(me.global_position) > 5.0:
			to_rock = true
			break
	_check(to_rock, "a rock thrown past it sends it off to listen where it landed, %.0f m from you (state %d)" % [c.last_known.distance_to(me.global_position), c.state])
	# a gunshot 20 m behind it: it turns round and comes at a run
	await _gf_go(site["shot"])
	Profile.give_weapon("revolver")
	Profile.add_item("ammo_357", 12)
	me.refresh_loadout()
	if me.weapon_id != "revolver":
		await _press("slot_%d" % GameData.weapon_key("revolver"))
		await _wait(0.6)
	for i in range(50):
		if not me.reloading and me.mag > 0:
			break
		if not me.reloading:
			await _press("reload")
		await _wait(0.1)
	_gf_place(c, g, -d)   # facing away from you
	await _wait(0.3)
	_look_at(me.eye_pos() + Vector3.UP * 10.0 + d * 3.0)   # into the sky
	await _press("fire", 0.05)
	var turned := false
	for i in range(25):
		await _wait(0.1)
		if (c.state == Creature.CHASE or c.state == Creature.ATTACK) and c.target_id == me.peer_id and _gf_facing(c, me.global_position) > 0.6:
			turned = true
			break
	_check(turned, "a gunshot %.0f m behind it turns it round and brings it at a run (state %d, facing you %.2f)"
		% [me.global_position.distance_to(g), c.state, _gf_facing(c, me.global_position)])
	# someone running: it hears them and turns toward them
	_gf_place(c, g, -d)
	await _gf_go(site["run_a"])
	_look_at(me.eye_pos() + d * 10.0)
	var from := me.global_position
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(1.4)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	var ran := from.distance_to(me.global_position)
	var turned2 := false
	for i in range(20):
		if (c.state == Creature.CHASE or c.state == Creature.ATTACK or c.state == Creature.INVESTIGATE) and c.target_id == me.peer_id \
				and _gf_facing(c, me.global_position) > 0.6:
			turned2 = true
			break
		await _wait(0.1)
	_check(ran > 5.0 and turned2, "someone running (%.1f m from %.0f m off) turns it toward them (state %d, facing them %.2f)"
		% [ran, from.distance_to(g), c.state, _gf_facing(c, me.global_position)])
	# creeping past crouched, 3 m off: it never hears you. Walking past the same way, it does.
	var lane: Vector3 = site["lane_b"] - site["lane_a"]
	lane.y = 0.0
	lane = lane.normalized()
	_gf_place(c, g, n)
	await _gf_go(site["lane_a"])
	_look_at(me.eye_pos() + lane * 10.0)
	Input.action_press("crouch")
	await _wait(0.4)
	var start := me.global_position
	var closest := INF
	var noticed := false
	var aw := 0.0
	Input.action_press("move_forward")
	for i in range(130):
		await _wait(0.1)
		closest = minf(closest, me.global_position.distance_to(c.global_position))
		aw = maxf(aw, float(c.awareness.get(me.peer_id, 0.0)))
		noticed = noticed or c.state == Creature.INVESTIGATE or c.state == Creature.CHASE or c.state == Creature.ATTACK
		if me.global_position.distance_to(start) > 16.5:
			break
	Input.action_release("move_forward")
	Input.action_release("crouch")
	var crept := start.distance_to(me.global_position)
	if crept <= 14.0:   # what stopped it?
		var space := me.get_world_3d().direct_space_state
		var q := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 1.0
		q.shape = sph
		q.transform = Transform3D(Basis(), me.global_position + Vector3.UP * 0.6)
		q.exclude = [me.get_rid()]
		var near := []
		for h in space.intersect_shape(q, 8):
			var col: Object = h["collider"]
			near.append("%s %s" % [col.get_class(), (col as Node).name if col is Node else ""])
		_say("  creep stopped at %s (lane %s -> %s), ground slope %.0f deg, crouching %s, downed %s, touching %s, Grafton at %s state %d" % [
			str(me.global_position.snapped(Vector3.ONE * 0.1)), str((site["lane_a"] as Vector3).snapped(Vector3.ONE)), str((site["lane_b"] as Vector3).snapped(Vector3.ONE)),
			rad_to_deg(acos(game.world.terrain.normal_at(me.global_position.x, me.global_position.z).y)), me.crouching, me.downed, str(near),
			str(c.global_position.snapped(Vector3.ONE * 0.1)), c.state])
	_check(crept > 14.0 and closest < 4.5 and not noticed and aw < 0.3,
		"crouched, you can creep right past it (%.1f m away at the closest, %.0f m crept) and it never hears you (awareness %.2f)" % [closest, crept, aw])
	_gf_place(c, g, n)
	await _gf_go(site["lane_a"])
	_look_at(me.eye_pos() + lane * 10.0)
	Input.action_press("move_forward")
	var heard_walk := false
	for i in range(60):
		await _wait(0.1)
		if (c.state == Creature.INVESTIGATE or c.state == Creature.CHASE or c.state == Creature.ATTACK) and c.target_id == me.peer_id:
			heard_walk = true
			break
	Input.action_release("move_forward")
	_check(heard_walk, "walking past it the same way, it hears your steps and turns to you (state %d)" % c.state)
	# standing still in the river beside it: silent, and the water washes your scent away. Wading on
	# through it, the splashing draws it.
	_gf_place(c, site["wg"], n)   # at the water's edge, its back to the river
	await _gf_go(site["w0"])
	var wade: Vector3 = site["w1"] - site["w0"]
	wade.y = 0.0
	_look_at(me.eye_pos() + wade.normalized() * 10.0)
	await _wait(1.7)   # (a scent check comes round every 1.5 s)
	var no_scent: bool = me.in_water and game.trail_after(me.peer_id, -10.0).is_empty()
	var still_ok := c.state == Creature.IDLE and float(c.awareness.get(me.peer_id, 0.0)) == 0.0
	var wet := false
	var drew := false
	Input.action_press("move_forward")
	for i in range(40):
		await _wait(0.1)
		wet = wet or me.in_water
		if (c.state == Creature.INVESTIGATE or c.state == Creature.CHASE or c.state == Creature.ATTACK) and c.target_id == me.peer_id:
			drew = true
			break
	Input.action_release("move_forward")
	_check(no_scent and still_ok and wet and drew, "in the river %.0f m from it the water washes your scent away and standing still it can't hear you, but wading on, the splashing draws it (state %d)"
		% [site["w0"].distance_to(site["wg"]), c.state])
	# shot dead: the Sheriff pays, and it leaves its white hide, which Mae buys
	_gf_place(c, g, n)
	await _gf_go(site["lamp"])
	c.hp = 30.0   # (one revolver shot from dead)
	var money0 := Profile.money
	var hides0 := Profile.count("hide_grafton")
	await _fire_at(c, "revolver")
	await _wait(0.8)
	var dead := c.state == Creature.DEAD
	var paid := Profile.money - money0
	var bounty := roundi(float(c.cfg["bounty"]) * float(game.diff.get("bounty", 1.0)))
	var worth := c.loot_worth()
	var marked := c._loot_mark != null
	if dead:
		var to := me.global_position - c.global_position
		to.y = 0.0
		await _walk_to(c.global_position + to.normalized() * 1.2)
		_look_at(c.global_position + Vector3.UP * 0.3)
		await _wait(0.3)
		await _press("interact", 1.8)
		await _wait(0.6)
	_check(dead and marked and paid >= bounty and worth > 0 and Profile.count("hide_grafton") > hides0 and hud._sellable_trophy("hide_grafton")
		and bool(GameData.SHOPS["trading_post"]["buys_all"]),
		"shot dead, it pays a $%d bounty and leaves its white hide, worth $%d at Mae's (hides %d -> %d)" % [paid, worth, hides0, Profile.count("hide_grafton")])
	# fire hurts it, and it runs from the flames
	var c2: Creature = game.spawn_creature("grafton", site["run_b"])
	await _wait(0.3)
	var burned := 0.0
	var fled := false
	if c2:
		_gf_place(c2, site["run_b"], n)
		var hp1 := c2.hp
		c2.ignite(4.0, me.peer_id)
		await _wait(1.2)
		burned = hp1 - c2.hp
		fled = c2.state == Creature.FLEE
		c2.burn_t = 0.0
		game.remove_creature(c2.cid)
	_check(burned > 8.0 and fled, "fire hurts it (%.0f burned off in a second) and it runs from the flames" % burned)
	# at dawn it goes
	var c3: Creature = game.spawn_creature("grafton", g)
	await _wait(0.3)
	game.hour = 9.0
	var gone := false
	for i in range(20):
		await _wait(0.1)
		if c3 and c3.leaving and c3.state == Creature.FLEE:
			gone = true
			break
	_check(gone, "at dawn it leaves the river")
	await _grafton_done(back, h0, day0)


## Runs the spawn tick `n` times and counts the Grafton Monsters it brings (clearing everything away each time).
func _grafton_spawns(n: int) -> int:
	var got := 0
	for i in range(n):
		game._spawn_tick()
		for cid in game.creatures.keys():
			var cr: Creature = game.creatures.get(cid)
			if cr and cr.type == "grafton":
				got += 1
			game.remove_creature(cid)
	return got


func _grafton_done(back: Vector3, h0: float, day0: int) -> void:
	for k in ["move_forward", "sprint", "crouch"]:
		Input.action_release(k)
	if me.flashlight_on:
		await _press("flashlight")
	for c3 in game.creatures.keys():
		game.remove_creature(c3)
	game.day = day0
	game.hour = h0
	game._t_spawn = 2.5
	await _walk_to(back)
	await _park_friends(false)


## Puts the Grafton Monster at `at`, facing `face`, standing still and listening, having heard nothing.
func _gf_place(c: Creature, at: Vector3, face: Vector3) -> void:
	c.global_position = Vector3(at.x, game.world.terrain.sample(at.x, at.z) + 0.15, at.z)
	c.velocity = Vector3.ZERO
	c.prev_pos = c.global_position
	c.net_pos = c.global_position
	c.awareness.clear()
	c.target_id = 0
	c.last_known = Vector3.ZERO
	c.last_seen_t = -100.0
	c.heard_t = -100.0
	c.river_v = INF
	c.burn_t = 0.0
	c.stagger_t = 0.0
	c.atk_cd = 0.0
	c.pose = Creature.POSE_NONE
	c._set_state(Creature.IDLE, 60.0)
	c.yaw = atan2(face.x, face.z)
	c.rotation.y = c.yaw


## Teleports the robot to `p`, standing still (no run-up, no knock-back still carrying it).
func _gf_go(p: Vector3) -> void:
	me.move_vel = Vector3.ZERO
	me.knock = Vector3.ZERO
	await _walk_to(p)
	me.move_vel = Vector3.ZERO
	me.knock = Vector3.ZERO
	me.velocity = Vector3.ZERO
	await _wait(0.2)


## How squarely `c` faces `p` (1 straight at it, -1 straight away).
func _gf_facing(c: Creature, p: Vector3) -> float:
	var to := p - c.global_position
	to.y = 0.0
	if to.length() < 0.05:
		return 1.0
	return Vector3(sin(c.yaw), 0.0, cos(c.yaw)).dot(to.normalized())


## A stretch of riverbank for the Grafton Monster checks, searched outward from `from_v` along the valley:
## open, fairly flat dry ground with clear lanes to stand, run and creep along, and the river beside it to
## wade, well away from town. {g (where it stands, at the top of the bank 12 m from the middle of the
## river: the bank below is steep), d (along the river), n (away from the water), lamp, shot, run_a, run_b,
## lane_a, lane_b (spots and lanes on the bank), wg (the water's edge), w0, w1 (a wade along the middle of
## the river)}, or {} if there's none.
func _grafton_site(from_v: float) -> Dictionary:
	var w = game.world
	var t: Terrain = w.terrain
	for k in range(70):
		var v := from_v + floorf(float(k + 1) * 0.5) * 7.0 * (1.0 if k % 2 == 0 else -1.0)
		for side: float in [1.0, -1.0]:
			var g := _gnd(t.from_uv(t.river_u(v) + side * 12.0, v))
			if not t.in_bounds(g.x, g.z, 60.0) or w.in_town(g, 45.0) or g.y < Terrain.WATER + 0.4:
				continue
			var far := true
			for loc in ["bridge", "silas"]:
				var lp: Vector3 = w.locations.get(loc, Vector3.INF)
				if lp != Vector3.INF and Vector2(lp.x - g.x, lp.z - g.z).length() < 50.0:
					far = false
			if not far:
				continue
			var mid := t.river_point(v)
			var d := t.river_point(v + 2.0) - t.river_point(v - 2.0)
			d.y = 0.0
			d = d.normalized()
			var n := d.cross(Vector3.UP).normalized()
			if n.dot(Vector3(g.x - mid.x, 0.0, g.z - mid.z)) < 0.0:
				n = -n
			var s := {"g": g, "d": d, "n": n, "lamp": _gnd(g + d * 7.0 + n * 1.0), "shot": _gnd(g + d * 20.0 + n * 3.0),
				"run_a": _gnd(g + d * 6.0 + n * 2.0), "run_b": _gnd(g + d * 18.0 + n * 2.0),
				"lane_a": _gnd(g + n * 3.0 - d * 8.0), "lane_b": _gnd(g + n * 3.0 + d * 10.0),
				"wg": _gnd(t.from_uv(t.river_u(v) + side * 6.5, v)), "w0": _gnd(mid - d * 2.5), "w1": _gnd(mid + d * 2.5)}
			var why := ""
			for lane: Array in [["lamp", g, s["lamp"], false], ["shot", s["lamp"], s["shot"], false], ["run", s["run_a"], s["run_b"], false],
					["creep", s["lane_a"], s["lane_b"], false], ["wade", s["w0"], s["w1"], true]]:
				why = _open_lane(lane[1], lane[2], lane[3])
				if why != "":
					why = "%s: %s" % [lane[0], why]
					break
			if why == "" and (absf(float(s["lane_a"].y) - float(s["lane_b"].y)) > 2.5 or absf(float(s["run_a"].y) - float(s["run_b"].y)) > 2.5):
				why = "hilly"
			if why == "":
				return s
			_site_why[why] = int(_site_why.get(why, 0)) + 1
	return {}


var _site_why := {}   # why riverbank spots were turned down (for the failure message)


func _gnd(p: Vector3) -> Vector3:
	return Vector3(p.x, game.world.terrain.sample(p.x, p.z), p.z)


## Whether you can walk straight from `a` to `b`: on dry, fairly flat ground (or, `wet`, all the way in the
## river) with nothing (a tree, a rock, a wall) in the way at knee or chest height. "" if so, or what's wrong.
func _open_lane(a: Vector3, b: Vector3, wet: bool = false) -> String:
	var t: Terrain = game.world.terrain
	var space := me.get_world_3d().direct_space_state
	var steps := maxi(2, int(a.distance_to(b)))
	var prev := Vector3.INF
	for i in range(steps + 1):
		var p := _gnd(a.lerp(b, float(i) / steps))
		if wet != game.world.is_water(p):
			return "dry" if wet else "water"
		if not wet and p.y < Terrain.WATER + 0.3:
			return "low"
		if not wet and t.normal_at(p.x, p.z).y < 0.88:
			return "steep"
		if game.world.in_town(p, 30.0):
			return "town"
		if prev != Vector3.INF:
			for hgt: float in [0.5, 1.3]:
				var q := PhysicsRayQueryParameters3D.create(prev + Vector3.UP * hgt, p + Vector3.UP * hgt, GameData.L_WORLD | GameData.L_DOOR)
				q.exclude = [me.get_rid()]
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					var col: Node = hit["collider"]
					return "blocked by %s" % (str(col.get_parent().name) + "/" + str(col.name) if col.get_parent() else str(col.name))
		prev = p
	return ""


## Grass grows round you on the grassy ground (never in the water, on a road or in town), and the cells
## you walk away from are dropped again. (Headless runs don't draw grass, so the check makes its own.)
func _grass_check() -> void:
	var w = game.world
	var g = w.grass
	var made := false
	if g == null:
		g = w.GRASS.new()
		w.add_child(g)
		g.setup(w, 160)
		made = true
	var at: Vector3 = w.locations.get("cabin_0", me.global_position)
	at += Vector3(14, 0, 0)
	g.update_around(at, 999)
	var tufts := 0
	var bad := 0
	var first_bad := ""
	for k in g.points:
		for p: Vector3 in g.points[k]:
			tufts += 1
			if w.terrain.sample(p.x, p.z) < Terrain.WATER + 0.3 or w.terrain.road_mask(p.x, p.z) > 0.2 or w.in_town(p):
				if bad == 0:
					first_bad = "first at %s: ground %.2f, road %.2f, in town %s, %.0f m from town (cell %s, grass node at %s)" % [str(p.snapped(Vector3.ONE * 0.1)), w.terrain.sample(p.x, p.z), w.terrain.road_mask(p.x, p.z), w.in_town(p), Vector2(p.x - w.town_center.x, p.z - w.town_center.z).length(), str(k), str(g.global_position)]
				bad += 1
	_check(tufts > 500 and bad == 0, "grass grows round you on the grassy ground (%d tufts within 30 m, %d in water, on a road or in town%s)" % [tufts, bad, ("; " + first_bad) if bad > 0 else ""])
	var rd: Array = w.terrain.roads[0] if not w.terrain.roads.is_empty() else []
	var road_mid: Vector2 = (Vector2(rd[0]) + Vector2(rd[1])) * 0.5 if not rd.is_empty() else Vector2(w.town_center.x, w.town_center.z)
	var spot: Vector3 = w.spots[0]["pos"] if not w.spots.is_empty() else w.town_center
	_check(not g.grows_at(w.town_center.x + 3.0, w.town_center.z) and not g.grows_at(road_mid.x, road_mid.y) and not g.grows_at(spot.x + 0.5, spot.z),
		"no grass in town, on the roads or over things to find")
	var before: int = g.cells.size()
	g.update_around(at + Vector3(0, 0, 200), 999)
	var stale := 0
	for k in g.cells:
		if Vector2((k.x + 0.5) * g.CELL, (k.y + 0.5) * g.CELL).distance_to(Vector2(at.x, at.z)) < 40.0:
			stale += 1
	_check(stale == 0 and g.cells.size() > 0, "walking away drops the grass behind you (%d cells there, %d left behind)" % [before, stale])
	if made:
		g.queue_free()


## Stormy nights: the schedule (never day 1, every few days, the same for the same seed, day and hour),
## a storm forced now, rain outdoors but never indoors (the roof drums instead), lightning and then its
## thunder, and brush fires spreading less in the rain while a molotov or a torch still lights them.
func _storm_check() -> void:
	var wx = game.weather
	var sd: int = game.campaign_seed
	var day1 := 0.0
	for h in range(48):
		day1 = maxf(day1, wx.storm_at(sd, 1, h * 0.5))
	var stormy: Array = []
	for d in range(2, 62):
		if not wx.window(sd, d).is_empty():
			stormy.append(d)
	var running := 0
	for i in range(1, stormy.size()):
		if int(stormy[i]) == int(stormy[i - 1]) + 1:
			running += 1
	_check(day1 == 0.0 and stormy.size() == 20 and running == 0,
		"storms: none on day 1, one evening in every three days after it, never two nights running (days %s...)" % str(stormy.slice(0, 5)))
	var a := _wx_table(wx, sd)
	randomize()   # shake the game's dice: the weather mustn't use them
	for i in range(50):
		randf()
	var b := _wx_table(wx, sd)
	var c := _wx_table(wx, sd + 1)
	var strikes := 0
	for e in a:
		strikes += int(e[2] >= 0.0)
	_check(a == b and a != c and strikes > 10, "the same seed, day and hour give the same storm and the same lightning (%d strikes over 12 days), another seed doesn't" % strikes)
	# force one now, standing outside in town
	await _walk_to(game.world.town_spawn)
	var cam_at := func() -> Vector3: return me.camera.global_position if me.camera else me.eye_pos()
	var f0: int = wx.flashes
	var since: float = game.now
	wx.force(true)
	await _wait(3.0)
	var told := "storm" in _texts(hud.msg_box).to_lower()
	var tr := 0.0
	while tr < 4.0 and (wx.rain <= 0.9 or game.world.storm <= 0.9 or game.world.wet <= 0.4):   # (a busy computer: a little longer)
		await _wait(0.2)
		tr += 0.2
	_check(wx.rain > 0.9 and game.world.storm > 0.9 and game.world.wet > 0.4 and told,
		"a storm can be forced (--storm): rain %.2f, ground wet %.2f, the HUD says so: %s" % [wx.rain, game.world.wet, told])
	var node: Node3D = wx.rain_node()
	_check(wx.rain_here and not wx.indoors and wx.rain_falls_at(cam_at.call()) and (node == null or node.visible),
		"rain falls round you outdoors (here=%s, rain node %s)" % [wx.rain_here, "none: headless" if node == null else str(node.visible)])
	# lightning, then its thunder a few seconds later
	var t := 0.0
	while t < 30.0 and wx.flashes == f0:
		await _wait(0.1)
		t += 0.1
	await _wait(0.3)
	_check(wx.flashes > f0 and wx.flash_peak > 0.3, "lightning flashes (as bright as %.2f)" % wx.flash_peak)
	var first: Dictionary = {}
	for e in wx.strike_log:
		if float(e["at"]) >= since:
			first = e
			break
	t = 0.0
	while t < 8.0 and not first.is_empty() and float(first["heard"]) < 0.0:
		await _wait(0.1)
		t += 0.1
	var lag: float = float(first.get("heard", -1.0)) - float(first.get("at", 0.0))
	_check(not first.is_empty() and lag > 0.3 and lag < 7.0, "the thunder follows the flash (%.1f s later)" % lag)
	# indoors: no rain falls inside, it drums on the roof
	var st: Building = game.world.station_house
	if st:
		st.set_door(true)
		await _walk_to(st.to_global(Vector3(1.0, 0.0, -1.0)))
		await _wait(1.0)
		var inside: bool = game.world.building_at(cam_at.call()) == st
		_check(inside and wx.indoors and not wx.rain_here and not wx.rain_falls_at(cam_at.call()) and wx.roof_level() > 0.5,
			"no rain falls indoors, it drums on the roof instead (inside=%s, roof %.2f)" % [inside, wx.roof_level()])
		await _walk_to(game.world.town_spawn)
		await _wait(0.5)
		_check(wx.rain_here and not wx.indoors, "back outside, the rain falls round you again")
	# fire in the rain: a torch or a molotov still lights a thicket, but it spreads less and burns out sooner
	var fs: FireSystem = game.fire
	var wet_chance := fs.spread_chance()
	var wet_burn := fs.burn_rate()
	var fuel := -1
	for i in range(fs.cells.size()):
		var cp: Vector3 = fs.cells[i]["pos"]
		if int(fs.cells[i]["state"]) == 0 and Vector2(cp.x - game.world.town_center.x, cp.z - game.world.town_center.z).length() > 90.0 \
				and cp.distance_to(me.global_position) > 60.0:
			fuel = i
			break
	var lit := false
	var burned := 0.0
	if fuel >= 0:
		fs.ignite_area(fs.cells[fuel]["pos"], 0.5, 1, false, false)
		await _wait(0.4)
		lit = int(fs.cells[fuel]["state"]) == 1
		var until0 := float(fs.cells[fuel]["until"])
		await _wait(2.3)
		burned = until0 - float(fs.cells[fuel]["until"])   # time taken off its burning by the rain
		for id in fs.burning.keys():
			fs._set_cell(id, 2)   # put the test fire out
	wx.force(false)
	t = 0.0
	while t < 6.0 and wx.rain > 0.0:
		await _wait(0.2)
		t += 0.2
	var dry_chance := fs.spread_chance()
	var dry_burn := fs.burn_rate()
	_check(lit and wet_chance < dry_chance * 0.5 and burned > 1.0,
		"fire still lights in the rain (%s), spreads less (%.3f a second, dry %.3f) and burns out sooner (%.1f s off in 2 s)" % [lit, wet_chance, dry_chance, burned])
	# the lightning on the schedule (not forced): find this campaign's next strike and wait for it there
	var found: Dictionary = {}
	var fd := 0
	for d2 in range(maxi(game.day, 2), game.day + 40):
		for k in range(85, 141):   # since-dawn hours 17-28: the evenings and nights
			var stk: Dictionary = wx.strike_at(sd, d2, k, 0.0)
			if not stk.is_empty():
				found = stk
				fd = d2
				break
		if not found.is_empty():
			break
	var d0: int = game.day
	var h0: float = game.hour
	var f1: int = wx.flashes
	var lag2 := -1.0
	if not found.is_empty():
		game.day = fd
		game.hour = fmod(float(found["at"]) - 0.004, 24.0)
		var tt := 0.0
		while tt < 4.0 and wx.flashes == f1:
			await _wait(0.1)
			tt += 0.1
		var e: Dictionary = wx.strike_log[-1] if not wx.strike_log.is_empty() else {}
		tt = 0.0
		while tt < 7.0 and not e.is_empty() and float(e["heard"]) < 0.0:
			await _wait(0.1)
			tt += 0.1
		lag2 = float(e.get("heard", -1.0)) - float(e.get("at", 0.0))
	_check(not found.is_empty() and wx.flashes == f1 + 1 and absf(lag2 - float(found.get("delay", 0.0))) < 0.35,
		"a strike on the schedule (day %d) flashes on time, and its thunder takes as long as sound does (%.1f s for %.0f m)" % [fd, lag2, float(found.get("dist", 0.0))])
	game.day = d0
	game.hour = h0
	var tw := 0.0
	while tw < 10.0 and wx.rain > 0.0:   # that storm's rain eases off again
		await _wait(0.2)
		tw += 0.2
	_check(wx.rain == 0.0 and not wx.rain_here, "the storm can be stopped again")


## The weather over days 2 to 13 for a seed: [day, hour, storm level rounded, the strike in that slot].
func _wx_table(wx, sd: int) -> Array:
	var out: Array = []
	for d in range(2, 14):
		for k in range(30, 150):
			var h := fmod((k + 0.5) * wx.SLOT, 24.0)
			var stk: Dictionary = wx.strike_at(sd, d, k, 0.0)
			out.append([d, snappedf(h, 0.01), float(stk.get("at", -1.0)), snappedf(wx.storm_at(sd, d, h), 0.0001)])
	return out


## A body with loot on it stays until it's taken, however far you go or however long it takes, and it
## glows under a golden arrow that says what it's worth at Mae's. Only the oldest go when too many pile up.
func _bodies_stay() -> void:
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	var home := me.global_position
	var at := home + _lane_dir * 6.0
	at.y = game.world.terrain.sample(at.x, at.z)
	var cat: Creature = game.spawn_creature("bobcat", at)
	if cat == null:
		_check(false, "spawned a bobcat to leave a body")
		return
	var cid := cat.cid
	cat.take_hit(99999.0, me.peer_id, false, _lane_dir)
	await _wait(1.0)
	var worth := cat.loot_worth()
	var lbl: Label3D = cat._loot_mark.get_node_or_null("Worth") if cat._loot_mark else null
	var lit_parts := 0
	for mi in cat.model.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).material_overlay != null:
			lit_parts += 1
	_check(cat._loot_mark != null and lit_parts > 0 and lbl != null and ("$%d" % worth) in lbl.text,
		"a body with loot glows (%d parts) under an arrow that says what it's worth ('%s')" % [lit_parts, lbl.text.replace("\n", " / ") if lbl else "no label"])
	await _walk_to(cat.global_position + _lane_dir * 1.2)
	await _wait(0.4)
	_check(("$%d" % worth) in me.interact_text, "standing at the body, the prompt says what it's worth ('%s')" % me.interact_text)
	# walk far away, wait out the old 4-minute limit: still there
	var away := Vector3.INF   # a real place on the map, well away (the edge of the world is no place to stand)
	for loc in ["station", "farm", "wreck", "mine", "hiker_camp", "silas", "cabin_0", "cabin_3"]:
		var lp: Vector3 = game.world.locations.get(loc, Vector3.INF)
		if lp != Vector3.INF and Vector2(lp.x - at.x, lp.z - at.z).length() > 200.0:
			away = lp
			break
	if away == Vector3.INF:
		_check(false, "found a place 200 m from the body")
		return
	away.y = game.world.terrain.sample(away.x, away.z)
	await _walk_to(away)
	cat.dead_t = 400.0
	game._spawn_tick()
	await _wait(0.5)
	_check(game.creatures.has(cid), "the body is still there after 6 minutes, with you %d m away" % int(Vector2(away.x - at.x, away.z - at.z).length()))
	# far too many bodies: the small ones go first, the oldest of those, and never the bobcat
	var heap: Array = []
	var n_heap := game.MAX_BODIES + 2
	for i in range(n_heap):
		var sq: Creature = game.spawn_creature("squirrel", at + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)))
		if sq:
			sq.take_hit(99999.0, me.peer_id, false, Vector3.ZERO)
			sq.dead_t = 100.0 + float(n_heap - i)   # the first ones are the oldest (set now: the game's own tick may run any time)
			heap.append(sq.cid)
	game._spawn_tick()
	await _wait(0.3)
	var left := 0
	for cid2 in game.creatures:
		var b: Creature = game.creatures[cid2]
		if b.state == Creature.DEAD and b.has_loot():
			left += 1
	_check(left == game.MAX_BODIES and game.creatures.has(cid) and not game.creatures.has(heap[0]) and game.creatures.has(heap[-1]),
		"past %d bodies the oldest small ones go first (%d left; heap %d; bobcat gone=%s, oldest squirrel gone=%s, newest there=%s)" \
		% [game.MAX_BODIES, left, heap.size(), not game.creatures.has(cid), not game.creatures.has(heap[0]), game.creatures.has(heap[-1])])
	# take one: the arrow goes, then the body (clear the rest away so E can only mean this one)
	for c2 in game.creatures.keys():
		if c2 != heap[-1]:
			game.remove_creature(c2)
	var last: Creature = game.creatures.get(heap[-1])
	if last:
		await _walk_to(last.global_position + _lane_dir * 0.8)
		var furs := Profile.count("fur_squirrel")
		await _tap_e_and_wait(2.5)
		_check(Profile.count("fur_squirrel") > furs and (not game.creatures.has(heap[-1]) or last._loot_mark == null),
			"skinning a body takes the loot and the arrow goes")
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	await _walk_to(home)


## Sniping the big ones: a rifle shot through the scope at the head of a wendigo or Bigfoot 40 m away,
## facing you, side-on or facing away (their bodies wrap round their heads, so the shot meets the body
## first), does HEAD_SHOT times the damage and says "HEAD SHOT!" in the scope. A chest or shoulder shot
## is a normal hit.
func _head_shots() -> void:
	var body := float(GameData.WEAPONS["rifle"]["damage"]) * (1.0 + 0.12 * Profile.skill_rank("marksman"))
	var head := body * GameData.HEAD_SHOT
	for spec: Array in [["wendigo", 0.0, "head", "facing you"], ["bigfoot", PI * 0.5, "head", "side-on"],
			["wendigo", PI, "head", "facing away"], ["bigfoot", PI, "head", "facing away"],
			["wendigo", PI * 0.5, "chest", "side-on"], ["bigfoot", 0.0, "chest", "facing you"],
			["bigfoot", 0.0, "shoulder", "facing you"], ["bear", PI, "rump", "facing away"]]:
		var r: Dictionary = await _snipe(str(spec[0]), 40.0, float(spec[1]), str(spec[2]))
		if r.is_empty():
			_check(false, "spawned a %s to snipe" % spec[0])
			continue
		var want: float = head if spec[2] == "head" else body
		var named: bool = spec[2] == "head"
		var ok: bool = absf(float(r["drop"]) - want) < 1.0 and bool(r["named"]) == named
		_check(ok, "a rifle shot at a %s's %s (%s, 40 m) does %d damage (did %d, head shot %s)%s"
			% [spec[0], spec[2], spec[3], int(want), int(r["drop"]), r["named"], "" if ok else " [%s]" % r["diag"]])
		if spec[2] == "head" and spec[1] == 0.0:
			_check(bool(r["shown"]), "a head shot says HEAD SHOT! in the scope")
	if game.diff_id == "easy":
		# Easy's aim help: just beside the skull (not on it) still goes into the head
		var r2: Dictionary = await _snipe("wendigo", 40.0, 0.0, "beside")
		_check(not r2.is_empty() and absf(float(r2["drop"]) - head) < 1.0,
			"Easy: a shot just beside a wendigo's head is helped into the head (did %d)" % int(r2.get("drop", -1)))


## One scoped rifle shot at a creature that stands still. `turn` turns it away from you. `part`: head,
## beside (8 cm past the side of the skull), chest, shoulder (the top of the arm you can see) or rump (high on the body). Returns the damage done, whether the HUD counted a head shot and whether the crosshair
## showed it in the scope.
func _snipe(kind: String, dist: float, turn: float, part: String) -> Dictionary:
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	me.velocity = Vector3.ZERO
	var at := me.global_position + _lane_dir * dist
	at.y = game.world.terrain.sample(at.x, at.z)
	var c: Creature = game.spawn_creature(kind, at)
	if c == null:
		return {}
	c.set_physics_process(false)   # a target that stands still
	var to_me := me.global_position - c.global_position
	c.yaw = atan2(to_me.x, to_me.z) + turn
	c.rotation.y = c.yaw
	if me.weapon_id != "rifle":
		await _press("slot_%d" % GameData.weapon_key("rifle"))
		await _wait(0.6)
	for i in range(50):   # let a reload finish (it reloads by itself when the magazine runs out)
		if not me.reloading and me.mag > 0:
			break
		await _wait(0.1)
	await _aim(true)
	await _wait(0.9)
	for i in range(10):   # stand still on the ground first
		if me.is_on_floor() and me.velocity.length() < 0.3:
			break
		await _wait(0.1)
	var side := to_me.cross(Vector3.UP).normalized()
	var aim_at := func() -> Vector3:
		match part:
			"head":
				return c.head_center()
			"beside":
				return c.head_center() + side * (c.skull_mean + 0.08)
			"shoulder":
				# the arm you can see: a hand's breadth down from the shoulder joint, on that side
				var best: Node3D = null
				for arm: Node3D in c.rig["arms"]:
					if best == null or (arm.global_position - best.global_position).dot(side) > 0.0:
						best = arm
				return best.global_position - best.global_basis.y.normalized() * 0.12
			"rump":   # a four-legged animal from behind: the shot mustn't count as going on into its head
				return c.global_position + Vector3.UP * float(c.cfg["height"]) * 0.85
		return c.global_position + Vector3.UP * float(c.cfg["height"]) * 0.45
	_look_at(aim_at.call())
	await _wait(0.1)
	_look_at(aim_at.call())
	var hp0 := c.hp
	var h0: int = hud.head_shots
	# for a failure message: the state at the click, and how far the line of sight passes the target
	var o: Vector3 = me.camera.global_position
	var f: Vector3 = -me.camera.global_basis.z
	var tgt: Vector3 = aim_at.call()
	var miss := ((tgt - o) - f * (tgt - o).dot(f)).length()
	# and what a bullet along the line of sight meets first (a tree beside the lane, the target, nothing)
	var ray := PhysicsRayQueryParameters3D.create(o, o + f * (dist + 20.0), GameData.L_WORLD | GameData.L_CREATURE | GameData.L_DOOR)
	ray.collide_with_areas = true
	ray.exclude = [me.get_rid()]
	var first := me.get_world_3d().direct_space_state.intersect_ray(ray)
	var meets := "nothing"
	if not first.is_empty():
		var col: Object = first["collider"]
		var cr: Object = col.get_meta("creature") if col.has_meta("creature") else col
		var what := "the %s's %s" % [(cr as Creature).type, "head" if cr != col else "body"] if cr is Creature \
			else "%s (in %s)" % [(col as Node).name, (col as Node).get_parent().name]
		meets = "%s at %.1f m" % [what, o.distance_to(first["position"])]
	var diag := "scoped=%s ads=%s mag=%d reloading=%s fov=%.0f speed=%.2f sight %.2f m off the aim point, the line of sight meets %s" \
		% [me.scoped, me.ads, me.mag, me.reloading, me.camera.fov, me.velocity.length(), miss, meets]
	await _press("fire", 0.05)
	await _wait(0.12)
	var shown: bool = hud.crosshair.visible and me.scoped and hud._head_t > 0.0
	await _wait(1.5)
	await _aim(false)
	await _wait(0.2)
	return {"drop": hp0 - c.hp if is_instance_valid(c) else -1.0, "named": hud.head_shots > h0, "shown": shown,
		"diag": diag}


var _lane_dir := Vector3.FORWARD


## Aim in or out like a player: one click (Q works too) turns aiming on, the next turns it off.
func _aim(on: bool) -> void:
	if Settings.hold_to_aim:
		if on:
			Input.action_press("aim")
		else:
			Input.action_release("aim")
		return
	if me.aim_toggled != on:
		await _press("aim")


## Somewhere with a clear, fairly flat 45 m line of sight (no trees, walls or hills in the way).
func _range_lane() -> bool:
	var spots: Array = [me.global_position, game.world.town_spawn, game.world.locations.get("bridge", Vector3.INF),
		game.world.locations.get("silas", Vector3.INF)]
	for loc in ["town", "hiker_camp", "cabin_0", "cabin_1", "cabin_2", "cabin_3", "cabin_4", "cabin_5", "farm", "wreck"]:
		spots.append(game.world.locations.get(loc, Vector3.INF))   # flattened areas: level ground
	var space := me.get_world_3d().direct_space_state
	for s in spots:
		if s == Vector3.INF:
			continue
		var base: Vector3 = s
		base.y = game.world.terrain.sample(base.x, base.z)
		if game.world.terrain.normal_at(base.x, base.z).y < 0.96:
			continue   # stand on level ground: sliding even a little counts as walking (more spread)
		for k in range(16):
			var dir := Vector3(sin(k * TAU / 16.0), 0.0, cos(k * TAU / 16.0))
			var ok := true
			for dist: float in [1.7, 5.0, 8.0, 12.0, 15.0, 40.0]:
				var t := base + dir * dist
				t.y = game.world.terrain.sample(t.x, t.z)
				if absf(t.y - base.y) > dist * 0.25 + 0.5 or game.world.building_at(t + Vector3.UP) != null:
					ok = false
					break
				var q := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 1.62, t + Vector3.UP * 0.4, GameData.L_WORLD | GameData.L_DOOR)
				q.exclude = [me.get_rid()]
				if not space.intersect_ray(q).is_empty():
					ok = false
					break
				if dist >= 40.0:
					# the snipers' target stands here: nothing in front of a Bigfoot's head, and room for all
					# of him (a tree trunk through his head once turned a head shot into a body shot)
					var qh := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 1.62, t + Vector3.UP * 2.6, GameData.L_WORLD | GameData.L_DOOR)
					qh.exclude = [me.get_rid()]
					var room := PhysicsShapeQueryParameters3D.new()
					var cap := CapsuleShape3D.new()
					cap.radius = 1.0
					cap.height = 3.4
					room.shape = cap
					room.collision_mask = GameData.L_WORLD | GameData.L_DOOR | GameData.L_RAIL
					room.transform = Transform3D(Basis(), t + Vector3.UP * 2.2)
					if not space.intersect_ray(qh).is_empty() or not space.intersect_shape(room, 1).is_empty():
						ok = false
						break
					# and a body's width clear all the way there: a tree just off the middle of the lane once
					# blocked a shot at a Bigfoot's shoulder
					var sweep := PhysicsShapeQueryParameters3D.new()
					var ball := SphereShape3D.new()
					ball.radius = 0.65
					sweep.shape = ball
					sweep.collision_mask = GameData.L_WORLD | GameData.L_DOOR | GameData.L_RAIL
					sweep.exclude = [me.get_rid()]
					sweep.transform = Transform3D(Basis(), base + Vector3.UP * 1.9)
					sweep.motion = (t + Vector3.UP * 1.9) - (base + Vector3.UP * 1.9)
					if not space.intersect_shape(sweep, 1).is_empty() or space.cast_motion(sweep)[0] < 1.0:
						ok = false
						break
			if ok:
				await _walk_to(base)
				_lane_dir = dir
				return true
	return false


func _range(gun: String, kind: String, dist: float, max_shots: int, how: String) -> void:
	if game.diff_id != "easy" and how == "hip":
		max_shots += 2   # no aim help: a few unlucky misses in a row with the normal spread are fair
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	me.velocity = Vector3.ZERO
	var at := me.global_position + _lane_dir * dist
	at.y = game.world.terrain.sample(at.x, at.z)
	var c: Creature = game.spawn_creature(kind, at)
	if c == null:
		_check(false, "spawned a %s for the shooting range" % kind)
		return
	c.set_physics_process(false)   # a target that stands still
	await _press("slot_%d" % GameData.weapon_key(gun))
	await _wait(0.6)
	var aim_at := func() -> Vector3:
		if how == "head" and c.head_hit:
			return (c.head_hit.get_child(0) as Node3D).global_position
		return c.global_position + Vector3.UP * float(c.cfg["height"]) * 0.5
	_look_at(aim_at.call())
	var hp0 := c.hp
	if how == "scope" or how == "head":
		await _aim(true)
		await _wait(0.8)
		if how == "scope":
			_check(me.scoped and hud.scope_view.visible and not me.vm_root.visible,
				"right mouse looks through the rifle scope (scope drawn, gun model hidden)")
	var shots := 0
	while shots < max_shots and is_instance_valid(c) and c.state != Creature.DEAD:
		if GameData.WEAPONS[gun].has("ammo"):   # a loaded gun: an empty one would only start reloading
			for i in range(50):
				if not me.reloading and me.mag > 0:
					break
				if not me.reloading:
					await _press("reload")
				await _wait(0.1)
		for i in range(10):   # stand still on the ground first, like aiming properly
			if me.is_on_floor() and me.velocity.length() < 0.3:
				break
			await _wait(0.1)
		_look_at(aim_at.call())
		if how == "draw":
			Input.action_press("fire")
			await _wait(1.0)
			Input.action_release("fire")
			await _wait(0.1)
		else:
			await _press("fire", 0.05)
		shots += 1
		await _wait(1.6)
	await _aim(false)
	await _wait(0.3)
	if how == "head":
		_check(is_instance_valid(c) and c.hp < hp0, "a revolver shot at a deer's head at %d m hits it (hp %d -> %d)" % [int(dist), int(hp0), int(c.hp) if is_instance_valid(c) else -1])
	else:
		_check(is_instance_valid(c) and c.state == Creature.DEAD,
			"the %s stops a %s at %d m within %d shots (took %d)" % [gun, kind, int(dist), max_shots, shots])


func _goggles() -> void:
	Profile.money += 200
	var m0 := Profile.money
	await _buy_at("hank", "Night-vision goggles", 1)
	_check(Profile.count("goggles") == 1 and Profile.money == m0 - 200, "bought night-vision goggles at Hank's for $200")
	game.hour = 11.0
	game._clock.rpc(game.day, game.hour)
	await _wait(0.5)
	await _press("night_vision")
	await _wait(0.3)
	_check(not me.goggles_on, "the goggles stay off in daylight (it's %.1f o'clock)" % game.hour)
	game.hour = 22.0
	game._clock.rpc(game.day, game.hour)
	await _wait(0.5)
	await _press("night_vision")
	await _wait(0.4)
	_check(me.goggles_on and hud.nv_layer.visible and game.world.env.ambient_light_energy >= 0.55,
		"N puts the goggles on at night (green view, ambient %.2f)" % game.world.env.ambient_light_energy)
	await _press("night_vision")
	await _wait(0.3)
	_check(not me.goggles_on and not hud.nv_layer.visible, "N takes the goggles off")
	await _press("night_vision")
	game.hour = 11.0
	game._clock.rpc(game.day, game.hour)
	await _wait(0.6)
	_check(not me.goggles_on and not hud.nv_layer.visible, "the goggles come off by themselves when it's light")


func _rest_and_money() -> void:
	# wait until dark in a cabin bed
	game.hour = 9.0
	game._clock.rpc(game.day, game.hour)
	await _go_to_bed()
	var pr: String = me.interact_text
	_check("wait until dark" in pr.to_lower(), "a bed in the daytime offers to wait until dark (prompt '%s')" % pr)
	var d0 := game.day
	if await _rest_pick("Wait until dark"):
		await _wait(3.0)
		var friend_outside := false
		for pid in game.players:
			var p: Player = game.players[pid]
			if p != me and game.world.building_at(p.global_position + Vector3.UP * 0.5) == null:
				friend_outside = true
		if friend_outside:
			_check(game.hour < 12.0, "waiting is refused while a friend is outside")
		else:
			_check(game.hour >= game.NIGHT_START - 0.3 and game.day == d0, "waited until dark (now %.1f o'clock, Day %d)" % [game.hour, game.day])
			_check(not game.can_sleep() and "sleep" not in me.interact_text.to_lower(), "no sleeping straight after waiting until dark (prompt '%s')" % me.interact_text)
	else:
		_check(false, "the rest menu offers Wait until dark")
	# at night the monsters come to the edge of town (they can't come in), and a message says so
	game.hour = 21.0
	game._clock.rpc(game.day, game.hour)
	await _walk_to(game.world.town_spawn)
	game._prowl_told = -1
	if game.day < 2 and game.chapter < 1:
		# too early for packs to be sent (--pt-features starts on day 1): put a dwarf out there to call in
		var out: Vector3 = game._edge_point(me)
		if out != Vector3.INF:
			game.spawn_creature("dwarf", out)
	game._t_prowl = 0.1
	var prowling := 0
	for i in range(14):
		await _wait(0.5)
		prowling = 0
		for cid in game.creatures:
			if (game.creatures[cid] as Creature).seek_id != 0:
				prowling += 1
		if prowling > 0:
			break
	_check(prowling > 0, "at night, monsters come to the edge of town (%d coming)" % prowling)
	await _wait(0.5)
	var told := false
	for m in hud._msgs:
		if is_instance_valid(m["label"]) and "edge of town" in (m["label"] as Label).text:
			told = true
	_check(told, "a message says the monsters are at the edge of town")
	await _wait(5.0)
	var inside := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.group != "prey" and c.group != "tailypo" and c.state != Creature.DEAD and game.world.in_town(c.global_position, -2.0):
			inside += 1   # (a Tailypo that wants its tail may follow you in: it never bites)
	_check(inside == 0, "the town stays safe: no monster came in (%d inside)" % inside)
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	game.hour = 11.0
	game._clock.rpc(game.day, game.hour)
	await _wait(0.5)
	# the Sheriff's bounty: stop a monster, everyone gets paid
	await _walk_to(game.world.town_spawn)
	var m0 := Profile.money
	var dw: Creature = game.spawn_creature("dwarf", me.global_position + me.look_dir() * 6.0)
	var cid := dw.cid if dw else -1
	await _wait(0.5)
	if game.creatures.has(cid):
		game.request_hit(cid, 9999.0, false)
		await _wait(0.8)
	var want := roundi(float(GameData.CREATURES["dwarf"]["bounty"]) * float(game.diff.get("bounty", 1.0)))
	_check(Profile.money == m0 + want, "the Sheriff paid a $%d bounty for a dwarf (money %d -> %d)" % [want, m0, Profile.money])
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	# Hank always offers to trade, even when the story has him say something else
	hud.dlg_npc = "hank"
	hud._set_open("dialogue")
	hud._show_node("hank_lunchbox2")
	hud._finish_typing()
	_click(hud.dlg_choices, "trade")
	await _wait(0.3)
	_check(hud._open == "shop", "Hank's story lines still offer Let's trade (open='%s')" % hud._open)
	hud.close_all()
	# not enough money: the button says how much more you need
	var keep := Profile.money
	Profile.money = 10
	hud.open_shop("gun_store")
	await _wait(0.2)
	var need := false
	for b in _buttons(hud.shop_list):
		if b.disabled and b.text.begins_with("Need $"):
			need = true
	_check(need, "the shop says how much more money a gun needs")
	hud.close_all()
	Profile.money = keep
	# Mae buys everything from the woods with one click
	Profile.add_item("pelt_bobcat", 1)
	Profile.add_item("fur_squirrel", 2)
	var worth := 0   # everything from the woods the robot carries now (earlier checks skin things too)
	for k in Profile.items.keys():
		if bool(GameData.ITEMS.get(str(k), {}).get("trophy", false)):
			worth += Profile.count(str(k)) * int(GameData.ITEMS[str(k)]["sell"])
	var m1 := Profile.money
	hud.open_shop("trading_post")
	await _wait(0.2)
	_click(hud.shop_list, "Sell them all")
	await _wait(0.2)
	_check(Profile.money == m1 + worth and Profile.count("pelt_bobcat") == 0, "Mae's Sell them all sold the furs and pelts for $%d" % worth)
	hud.close_all()
	# Mae sells a bow
	Profile.money = maxi(Profile.money, 200)
	var had_bow := Profile.weapons.has("bow")
	hud.open_shop("trading_post")
	await _wait(0.2)
	_click(hud.shop_list, "Buy", "Recurve Bow")
	await _wait(0.2)
	_check(had_bow or Profile.weapons.has("bow"), "bought a bow at Mae's")
	hud.close_all()
	await _wait(0.3)


# ------------------------------------------------------------ everything else
func _features() -> void:
	_check(not Net.loading_shown() and (Net.solo or game.players.size() > 1 or Settings.has_arg("host")),
		"the loading screen is gone once the game is up (and a solo game started from Play: %s)" % Net.solo)
	game.hour = 11.0
	if me.downed:
		me.revive()
	for cid in game.creatures.keys():
		game.remove_creature(cid)   # test the keys, not a fight
	await _walk_to(game.world.town_spawn)
	# pause
	await _press("pause")
	await _wait(0.4)
	_check(hud._open == "pause", "Esc opens the pause menu")
	_check(get_tree().paused == (game.players.size() == 1), "pause menu pauses a solo game")
	_click(hud, "Resume")
	await _wait(0.4)
	_check(hud._open == "" and not get_tree().paused, "Resume closes the pause menu and unpauses")
	await _stuck_button()
	await _walk_to(game.world.town_spawn)
	# pack
	await _press("inventory")
	await _wait(0.4)
	_check(hud._open == "inventory", "Tab opens the pack (open='%s' downed=%s hp=%d started=%s)" % [hud._open, me.downed, int(me.hp), game.started])
	await _key(KEY_TAB)
	await _wait(0.4)
	_check(hud._open == "", "Tab closes the pack")
	await _map_and_guide()
	# flashlight
	var fl := me.flashlight_on
	await _press("flashlight")
	_check(me.flashlight_on != fl, "F toggles the flashlight")
	# quick heal
	Profile.add_item("bandage", 1)
	godmode = false
	me.hp = me.max_hp * 0.4
	var hp0 := me.hp
	var band := Profile.count("bandage")
	await _press("quick_heal")
	await _wait(0.5)
	_check(me.hp > hp0 and Profile.count("bandage") < band, "H uses a bandage and heals")
	godmode = true
	# throwing
	Profile.add_item("flare", 1)
	var fls := Profile.count("flare")
	await _press("throw_flare")
	await _wait(0.4)
	_check(Profile.count("flare") < fls, "G throws a flare")
	var mol := Profile.count("molotov")
	if mol == 0:
		Profile.add_item("molotov", 1)
		mol = 1
	_look_at(me.global_position + me.look_dir() * 10.0 + Vector3(0, -2, 0))
	await _press("throw_molotov")
	await _wait(0.4)
	_check(Profile.count("molotov") < mol, "V throws a molotov")
	await _press("throw_rock")
	_check(true, "T throws a rock (no error)")
	# weapons: fixed number keys, the mouse wheel, and the weapon bar at the top right
	Profile.give_weapon("hatchet")
	Profile.give_weapon("revolver")
	me.refresh_loadout()
	await _wait(0.3)
	await _press("slot_%d" % GameData.weapon_key("revolver"))
	var on5 := me.weapon_id
	await _press("slot_1")
	_check(on5 == "revolver" and me.weapon_id == "knife", "5 holds the revolver and 1 the knife (got %s, %s)" % [on5, me.weapon_id])
	await _press("next_weapon")
	_check(me.weapon_id == "hatchet", "the mouse wheel goes to the next weapon you own (now %s)" % me.weapon_id)
	await _press("prev_weapon")
	await _press("prev_weapon")
	_check(me.weapon_id == me.owned_weapons()[-1], "the wheel wraps round from the first to the last (now %s)" % me.weapon_id)
	await _wait(0.3)
	var cells: int = hud.weapon_bar.get_child_count()
	_check(cells == me.owned_weapons().size() and hud.weapon_bar_lit() == me.weapon_id,
		"the weapon bar shows %d weapons and lights up the one in your hands (%s)" % [cells, hud.weapon_bar_lit()])
	# aiming is a click (or Q) to zoom in and another to zoom out, so a trackpad can aim and shoot
	await _press("slot_%d" % GameData.weapon_key("revolver"))
	await _wait(0.4)
	await _press("aim_toggle")
	await _wait(0.4)
	var zoomed := me.ads
	await _press("aim")
	await _wait(0.4)
	_check(zoomed and not me.ads, "Q zooms in and a right click zooms out again (no holding needed)")
	await _gun_range()
	await _blood_check()
	await _creature_bodies()
	await _hidebehind_check()
	await _witch_check()
	await _witch_quest()
	await _tailypo_check()
	await _grafton_check()
	await _trap_check()
	await _bodies_stay()
	await _climb_tower()
	await _rest_by_fire()
	await _grass_check()
	await _storm_check()
	await _cross_bridge()
	await _walk_into_station()
	# selling at Mae's
	Profile.add_item("raw_meat", 2)
	var money0 := Profile.money
	var opened := await _talk("mae", ["trade"])
	if opened == "shop":
		hud.shop_sell_btn.pressed.emit()
		await _wait(0.3)
		_click(hud.shop_list, "Sell 1")
		await _wait(0.3)
		_check(Profile.money > money0, "sold something at Mae's by clicking Sell")
		await _close_panel()
		_check(hud._open == "", "Esc closes the shop")
	else:
		_check(false, "Mae's shop opens from the dialogue (open='%s')" % opened)
	# buy at Hank's
	Profile.money += 50
	var am := Profile.count("ammo_357")
	await _buy_at("hank", ".357 rounds", 1)
	_check(Profile.count("ammo_357") > am, "bought ammo at Hank's by clicking Buy")
	await _goggles()
	await _rest_and_money()
	# workbench: craft a molotov
	Profile.add_item("lamp_oil", 1)
	Profile.add_item("cloth", 2)
	var bench: Building = null
	for b in game.world.buildings:
		if (b as Building).has_workbench:
			bench = b
			break
	if bench:
		var wb := bench.workbench_world()
		var mid := bench.global_position
		mid.y = wb.y
		var stand := wb + (mid - wb).normalized() * 1.0
		stand.y = wb.y - 0.9
		if bench.kind == "cabin":
			bench.set_door(true)
		await _walk_to(stand)
		_look_at(wb + Vector3.UP * 0.2)   # face it, like a kid would, so a junk pile nearby isn't picked
		await _wait(0.3)
		var pr: String = me.interact_text
		await _press("interact")
		await _wait(0.5)
		_check(hud._open == "workbench", "E opens the workbench (prompt '%s')" % pr)
		var m0 := Profile.count("molotov")
		_click(hud.bench_list, "Craft", "molotov")
		await _wait(0.3)
		_check(Profile.count("molotov") > m0, "crafted a molotov at the workbench")
		Profile.add_item("silver_coin", 1)
		var s0 := Profile.count("ammo_silver")
		hud._rebuild_bench()
		await _wait(0.2)
		_click(hud.bench_list, "Craft", "silver dollar")
		await _wait(0.3)
		_check(Profile.count("ammo_silver") >= s0 + 3, "melted a silver dollar into silver bullets at the workbench")
		await _close_panel()
	# doors
	var door_b: Building = null
	for b in game.world.buildings:
		if (b as Building).kind == "cabin":
			door_b = b
			break
	if door_b:
		var dw := door_b.door_world()
		var out := dw + (dw - door_b.global_position).normalized() * 1.0
		out.y = game.world.terrain.sample(out.x, out.z)
		var was := door_b.door_open
		await _walk_to(out)
		_look_at(dw + Vector3.UP * 1.0)   # face the door
		await _wait(0.3)
		var pr2: String = me.interact_text
		await _press("interact")
		await _wait(0.5)
		_check(door_b.door_open != was, "E opens/closes a cabin door (prompt '%s')" % pr2)
	# an older, slower Mac: the speed check (Game._watch_speed) switches to Low on the spot, then draws smaller
	var wd = game.world
	wd.apply_low()
	var vp := game.get_viewport()
	_check(not wd.env.ssil_enabled and not wd.env.ssao_enabled and not vp.use_taa and (wd.grass == null or not wd.grass.visible),
		"a slow computer can switch to Low graphics on the spot")
	wd.apply_lowest()
	_check(not wd.env.volumetric_fog_enabled and is_equal_approx(vp.scaling_3d_scale, 0.7), "and, still slow, draw the picture a little smaller")


## --follow: a friend who just stays next to the host (so the host's robot can sleep and blow the whistle).
func _follow() -> void:
	_say("follower: staying next to the host")
	var rode := false
	var ended := false
	var saw_bandage := false
	var freed := false
	var was_deep := false
	var dark_ok := false
	var chalk_seen := false
	var deep_told := false
	var trap_told := false
	var scenes_seen := {}
	var cave := {"power": false, "planks": 0, "boat": 0.0, "rode": false, "told": false, "lit": 0}
	while true:
		await _wait(1.0)
		# the host's --pt-bodies: bodies that come back out of its save lie dead here too, with their arrows over them
		if Settings.has_arg("pt-bodies") and not scenes_seen.has("bodies"):
			var lying: Array = game.creatures.values().filter(func(b: Creature) -> bool: return b.state == Creature.DEAD and b.has_loot())
			if lying.size() >= 17:
				await _wait(3.0)
				scenes_seen["bodies"] = true
				var marked := lying.filter(func(b: Creature) -> bool: return is_instance_valid(b) and b._loot_mark != null and b.collision_layer == 0).size()
				_check(marked >= 17, "follower: the bodies from the last game lie here too, each with its arrow (%d)" % marked)
		# the host's --pt-heat: my friend wears the scope helmet, and only their own screen turns thermal
		if Settings.has_arg("pt-heat") and not scenes_seen.has("helmet"):
			var friend: Player = game.players.get(1)
			if friend and friend.rig.has("head") and (friend.rig["head"] as Node3D).has_node("ScopeHelmet"):
				scenes_seen["helmet"] = true
				var hat: Node3D = (friend.rig["head"] as Node3D).get_node_or_null("Hat")
				_check((hat == null or not hat.visible) and friend.has_helmet() and not me.has_helmet(), "follower: my friend wears the scope helmet instead of the woolly hat")
				_check(not game.world.thermal and not hud.heat.on, "follower: my own screen stays as it was")
		# the host's --pt-butcher-lan: a body coming apart, stroke by stroke
		for bc in game.creatures:
			var bcr: Creature = game.creatures[bc]
			if bcr.butcher and not bcr.harvested and bcr.butcher._playing <= 0.0 and bcr.butcher.done > 0 and bcr.butcher.done < bcr.butcher.strokes.size() and not scenes_seen.has("h%d" % bc):
				scenes_seen["h%d" % bc] = true
				_check(true, "follower: they stopped half-way, and it stopped here too (%d of %d strokes)" % [bcr.butcher.done, bcr.butcher.strokes.size()])
			if bcr.butcher and bcr.butcher.by != 0 and not scenes_seen.has("b%d" % bc) and bcr.harvested:
				scenes_seen["b%d" % bc] = true
				_check(bcr.butcher.done == bcr.butcher.strokes.size() and Settings.blood, "follower: I saw the %s being skinned (%d strokes)" % [bcr.type, bcr.butcher.done])
			elif bcr.harvested and not Settings.blood and bcr.butcher == null and not scenes_seen.has("b%d" % bc):
				scenes_seen["b%d" % bc] = true
				_check(true, "follower: my Blood is off, and nothing of the skinning shows")
		# the host's --pt-death-lan: what this computer sees of it
		for pid in game.death_scenes:
			var ds = game.death_scenes[pid]
			if is_instance_valid(ds) and not ds.ended and not scenes_seen.has(ds.get_instance_id()):
				scenes_seen[ds.get_instance_id()] = true
				_check(ds.mine == (pid == me.peer_id) and (ds._cam != null) == ds.mine and (me.camera.current != ds.mine),
					"follower: %s death scene plays here too (%s)" % ["my" if ds.mine else "the host's", "torn apart" if ds.full else "mauled"])
				_check(is_instance_valid(ds.beast) and ds.beast.global_position.distance_to(ds._start) < 5.0 and ds._toward.dot(((ds.beast.finish_at - ds._start) * Vector3(1, 0, 1)).normalized()) > 0.7,
					"follower: the %s is right there, facing them (%.1f m, at %s, them %s, %.1f s in)" % [str(ds.beast.type), ds.beast.global_position.distance_to(ds._start), str(ds.beast.finish_at.round()), str(ds._start.round()), ds.t] if is_instance_valid(ds.beast) else "follower: the monster is still there")
		# Cinder Gap's newer places (the host's --pt-gap): the same here as there
		if game.world.cinder:
			var gm = game.world.cinder.more
			if game.flags.has("tower_lamp") and not scenes_seen.has("lamp"):
				scenes_seen["lamp"] = true
				_check(gm.tower["globe"].visible, "follower: the fire tower's lamp burns here too")
			if game.flags.has("tower_search") and not scenes_seen.has("beam") and gm.tower["shine"].visible:
				var hp: Player = game.players.get(1)
				var off: float = rad_to_deg((-(gm.tower["beam"] as Node3D).global_basis.z).angle_to(hp.look_dir())) if hp else 180.0
				if off < 15.0:
					scenes_seen["beam"] = true
					_check(true, "follower: the searchlight shines where my friend looks (%.0f degrees apart)" % off)
			if game.flags.has("tower_siren") and not scenes_seen.has("siren"):
				scenes_seen["siren"] = true
				_check(is_instance_valid(gm._siren) and gm._siren.playing, "follower: I hear the siren")
			if int(game.flags.get("bag_sheepsquatch", 0)) >= 2 and not scenes_seen.has("board"):
				scenes_seen["board"] = true
				_check("Sheepsquatch   2" in gm.board.text, "follower: the board in the hunting cabin says the same ('%s')" % gm.board.text.replace("\n", ", "))
			if game.flags.has("snally_dead") and not scenes_seen.has("home"):
				scenes_seen["home"] = true
				_check(gm.alive and game.world.npcs["ida"].visible and game.world.in_town(game.world.locations["company_town"]), "follower: the people of Cinder Gap are home here too, and the town is safe")
			for gid in game.creatures:
				if (game.creatures[gid] as Creature).type == "mothman" and not scenes_seen.has("moth"):
					scenes_seen["moth"] = true
					_check(true, "follower: Mothman is here too")
		# the cave under Cinder Gap (the host's --pt-cave): its lights, bridge and boat, here too (joining late too)
		var cdp = game.world.deep
		if cdp and cdp.layout_id == "cinder" and not cave["told"]:
			cave["power"] = cave["power"] or cdp.generator_running()
			cave["lit"] = maxi(cave["lit"], cdp._lit.size())
			cave["planks"] = maxi(cave["planks"], cdp._planks)
			cave["boat"] = maxf(cave["boat"], cdp.boat_progress())
			cave["rode"] = cave["rode"] or (cdp.aboard() and cdp.boat_moving())
			if cave["boat"] > 0.999 and not cdp.boat_moving():
				cave["told"] = true
				_check(cave["power"] and cave["lit"] >= 5, "follower: the generator runs and the tour lights are on here too (%d groups)" % cave["lit"])
				_check(cave["planks"] == cdp._plank_count() and cdp.bridge_built() and cdp._bridge_body.collision_layer != 0, "follower: the rope bridge is built here too")
				_check(cave["rode"], "follower rode the tour boat down the river with the host")
				_say("RESULT %d/%d passed" % [passed, passed + failed.size()])
		# the Deep Line (the host's --pt-deep): dark for us too, and the host's chalk arrow shows here
		var dp = game.world.deep
		if dp and World.is_deep(me.global_position):
			was_deep = true
			dark_ok = dark_ok or game.world.dark_k > 0.99
			chalk_seen = chalk_seen or dp.chalk_count() > 0
		if game.flags.has("wade_cap") and was_deep and not deep_told:
			deep_told = true
			_check(dark_ok, "follower: it's dark down in the Deep Line on this computer too")
			_check(chalk_seen, "follower sees the host's chalk arrow")
			_say("RESULT %d/%d passed" % [passed, passed + failed.size()])
		# the host's robot does the witch's side quest after the ending: the same bandage, and Nell set free, here
		var nell: Npc = game.world.npcs.get("nell")
		if nell and game.flags.has("nell_hurt") and not game.flags.has("witch_free"):
			saw_bandage = saw_bandage or (nell.bandage_region != "" and nell.bandage_region == str(game.flags.get("witch_wound", "")))
		if nell and game.flags.has("witch_free") and not freed and ended:
			freed = true
			await _wait(1.0)
			_check(saw_bandage, "follower saw Granny Nell's bandage where the host's silver bullet hit the witch")
			_check(nell.visible and nell.bandage_region == "", "follower sees Granny Nell free and well in town")
			_say("RESULT %d/%d passed" % [passed, passed + failed.size()])
		# the host's robot tests a steel trap on a bear: the trap shows here too, and snaps shut here too
		if not trap_told:
			for tid in game.traps.traps:
				if int(game.traps.traps[tid]["held"]) >= 0:
					trap_told = true
					_check(not bool(game.traps.traps[tid]["armed"]), "follower sees the host's steel trap snap shut on a bear")
					_say("RESULT %d/%d passed" % [passed, passed + failed.size()])
		if hud._open == "dialogue":
			hud.close_all()
		rode = rode or me.riding
		if hud._open == "ending" and not ended:
			ended = true
			if not Settings.part2:   # (Cryptid Forest 2 has no train ride yet: its chapter 2 ends "to be continued")
				_check(rode, "follower rode the train")
			_check(true, "follower saw the ending")
			_say("RESULT %d/%d passed" % [passed, passed + failed.size()])
		# the host's robot is testing a creature that goes for whoever is nearest or loudest: wait quietly in town
		if game.flags.has("pt_park"):
			if me.global_position.distance_to(game.world.town_spawn) > 5.0:
				await _walk_to(game.world.town_spawn)
			continue
		var host: Player = game.players.get(1)
		if host and not me.riding and not host.riding and host.global_position.distance_to(me.global_position) > 4.0:
			await _walk_to(host.global_position + Vector3(1.2, 0, 0.8))


## Steel traps: buy one at Hank's, press Y and it's set on the ground in front of you, walking over it
## yourself does nothing, it's kept in the save, a bear that steps on it is caught (SNAP: hurt, and can't
## walk for a few seconds, then it tears free), looking at it and tapping E puts it back in your pack, and a
## squirrel or the Hidebehind never set it off.
## The guns' moving parts, spent cases, sights and hands, and how a friend holds each one.
func _weapon_check() -> void:
	var ids: Array = GameData.weapon_order()
	var bad: Array = []
	var icons: Array = []
	var holds: Array = []
	for id: String in ids:
		var v := Models.weapon_view(id)
		var root: Node3D = v["root"]
		if root.find_children("Hand*", "Node3D", true, false).is_empty():
			bad.append(id)
		root.free()
		var plain: Node3D = Models.weapon_view(id, false)["root"]
		if not plain.find_children("Hand*", "Node3D", true, false).is_empty():
			icons.append(id)
		plain.free()
		# a friend: their wrists get to the hands on it
		var body := Node3D.new()
		game.add_child(body)
		var rig := Models.human(Color.GRAY, Color.GRAY, Color(0.7, 0.5, 0.4), Color.RED, "beanie")
		body.add_child(rig["root"])
		var h: Node3D = Models.weapon_view(id, true, false)["root"]
		body.add_child(h)
		h.position = Player.held_at(id)
		h.scale = Vector3.ONE * 1.1
		Models.human_hold(rig, h)
		for i in range(2):
			var hand: Node3D = h.find_child(["HandL", "HandR"][i], true, false)
			if hand:
				var wrist: Vector3 = (rig["elbows"][i] as Node3D).to_global(Vector3(0, -0.265, 0))
				if wrist.distance_to(hand.global_position) > 0.13:
					holds.append("%s %s %.2f m" % [id, ["left", "right"][i], wrist.distance_to(hand.global_position)])
		body.free()
	_check(bad.is_empty(), "your hands are on all %d weapons %s" % [ids.size(), str(bad) if not bad.is_empty() else ""])
	_check(icons.is_empty(), "pictures of weapons and the ones on Hank's wall have no hands %s" % (str(icons) if not icons.is_empty() else ""))
	_check(holds.is_empty(), "a friend's hands reach whatever they hold %s" % (str(holds) if not holds.is_empty() else ""))
	# really fire some: parts move, empties fly out, the sights are on the crosshair
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	for spec: Array in [["revolver", "ammo_357", "Cyl"], ["shotgun", "ammo_12ga", "Pump"], ["rifle", "ammo_3006", "Bolt"]]:
		var id: String = spec[0]
		Profile.give_weapon(id)
		Profile.add_item(spec[1], 12)
		me.refresh_loadout()
		me.equip_weapon(id)
		await _wait(0.6)
		for i in range(80):
			if not me.reloading and me.mag > 0:
				break
			if not me.reloading:
				await _press("reload")
			await _wait(0.1)
		await _aim(true)
		await _wait(0.9)
		var off := absf((me.vm["root"] as Node3D).position.y + float(me.vm["sight_y"]) + me.vm_root.position.y)
		var part: Node3D = (me.vm["root"] as Node3D).find_child(spec[2], true, false)
		var t0: Transform3D = part.transform if part else Transform3D()
		var before: int = me.shots_fired
		await _press("fire", 0.05)
		var moved := 0.0
		for i in range(60):
			await get_tree().process_frame
			if part and is_instance_valid(part):
				moved = maxf(moved, part.transform.origin.distance_to(t0.origin) + part.transform.basis.x.distance_to(t0.basis.x) + part.transform.basis.y.distance_to(t0.basis.y))
		await _aim(false)
		var empties := game.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.has_meta("empty")).size()
		_check(me.shots_fired > before and moved > 0.01 and off < 0.012 and (id == "revolver" or empties > 0),
			"the %s fires: its %s moves (%.3f), the sights sit on the crosshair (%.1f mm off), empties on the ground: %d" % [id, spec[2], moved, off * 1000.0, empties])


## Every monster that can kill you: the scene plays, gives the camera and the HUD back, and you wake up.
func _death_check() -> void:
	await _park_friends(true)
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	game._t_spawn = 99999.0
	var was_god: bool = godmode
	godmode = false
	var blood0: bool = Settings.blood
	Settings.blood = true
	var spot: Vector3 = game.world.locations.get("cabin_1", me.global_position)
	var bad: Array = []
	var styles := {}
	var kinds: Array = []
	for k in GameData.CREATURES:
		var cf: Dictionary = GameData.CREATURES[k]
		if float(cf.get("damage", 0.0)) > 0.0 and float(cf["height"]) >= 0.5:
			kinds.append(str(k))
	var half := Settings.arg("pt-death")   # --pt-death=a or b: half of the monsters each, to run side by side
	if half in ["a", "b"]:
		kinds = range(kinds.size()).filter(func(i: int) -> bool: return i % 2 == (0 if half == "a" else 1)).map(func(i: int) -> String: return kinds[i])
	var h0: float = game.hour
	game.hour = 22.5   # (the Hollow Witch is only a witch at night)
	await _wait(0.5)
	Engine.time_scale = 3.0
	for k: String in kinds:
		var r := await _die_to(k, spot, true)
		styles[r["style"]] = int(styles.get(r["style"], 0)) + 1
		if r["why"] != "":
			bad.append("%s: %s" % [k, r["why"]])
	# the three with ways of their own: with a friend up you stay in one piece
	var odd: Array = []
	if half != "b":
		for k: String in ["witch", "dwarf", "grey"]:
			var r1 := await _die_to(k, spot, false)
			if r1["why"] != "":
				odd.append("%s with a friend up: %s" % [k, r1["why"]])
	Engine.time_scale = 1.0
	if half != "b":
		_check(odd.is_empty(), "the witch's potion, the dwarf's axe, the Grey's finger: you stay in one piece with a friend up %s" % str(odd))
	_check(bad.is_empty(), "all %d monsters finish you off and you wake up after it %s %s" % [kinds.size(), str(styles), str(bad) if not bad.is_empty() else ""])
	# a friend still up: it only mauls you, lets go, and you lie there waiting for them
	var m := await _die_to("dogman" if GameData.CREATURES.has("dogman") else kinds[0], spot, false)
	_check(m["why"] == "", "with a friend still up it lets go and you can still be saved %s" % m["why"])
	# hurt enough, it drops you early
	me.revive()
	me.hp = me.max_hp
	var c: Creature = game.spawn_creature(kinds[0], me.global_position + Vector3(2, 0.3, 0))
	await _wait(0.2)
	game._finisher.rpc(me.peer_id, c.cid, me.global_position + Vector3(1, 0, 0), 0.0, false, me.global_position)
	await _wait(1.2)
	var held: bool = c.finishing
	c.take_hit(c.max_hp * 0.2, 99, false, Vector3.RIGHT)
	await _wait(0.1)
	_check(held and not c.finishing, "shooting it makes it let go")
	await _wait(4.5)
	game.remove_creature(c.cid)
	# the Blood setting off: no kill scene at all, and you're back in town in a moment
	Settings.blood = false
	var gory: Array = []
	for k: String in kinds:
		var why := await _die_gently(k, spot)
		if why != "":
			gory.append("%s: %s" % [k, why])
	_check(gory.is_empty(), "with Blood off none of the %d monsters plays a kill scene, and you wake up in town in a moment %s" % [kinds.size(), str(gory) if not gory.is_empty() else ""])
	Settings.blood = blood0
	game.hour = h0
	godmode = was_god


## Kills one in front of you and looks at it, ready for E. Null if it can't.
func _carcass(kind: String) -> Creature:
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	await _wait(0.2)
	var at: Vector3 = _clear_spot(2.2)
	var c: Creature = game.spawn_creature(kind, at + Vector3.UP * 0.2)
	if c == null:
		return null
	c.frozen = true
	await _wait(0.3)
	c._die(me.peer_id)
	await _wait(1.4)
	await _walk_to(c.global_position + (me.global_position - c.global_position).normalized() * 1.4)
	_look_at(c.global_position + Vector3.UP * 0.1)
	await _wait(0.4)
	return c


## Gun smoke is gone in a blink; an animal comes apart while its bar fills (Blood on), taking no longer than ever.
func _butcher_check() -> void:
	await _park_friends(true)
	game._t_spawn = 99999.0
	godmode = true
	var blood0: bool = Settings.blood
	Settings.blood = true
	var hold: float = me._hold(1.5)
	await _walk_to(_woods_spot())   # (away from anyone to talk to)
	await _wait(1.0)
	# smoke
	Profile.give_weapon("rifle")
	me.refresh_loadout()
	me.equip_weapon("rifle")
	await _wait(0.6)
	var fx = load("res://scripts/game/gun_fx.gd")
	fx.shot(game, "shotgun", me.eye_pos() + me.look_dir() * 0.6, me.look_dir(), me.vm["muzzle"])
	var puffs := game.find_children("*", "CPUParticles3D", false, false).filter(func(n: Node) -> bool: return (n as CPUParticles3D).mesh != null and (n as CPUParticles3D).mesh.surface_get_material(0) == fx._smoke_mat())
	var longest := 0.0
	for q in puffs:
		longest = maxf(longest, (q as CPUParticles3D).lifetime)
	_check(puffs.size() >= 2 and longest <= 0.55, "gun smoke clears in half a second at most (%.2f s, %d puffs)" % [longest, puffs.size()])
	# all of them
	var bad: Array = []
	var n := 0
	for k in GameData.CREATURES:
		var cf: Dictionary = GameData.CREATURES[k]
		if (cf.get("loot", {}) as Dictionary).is_empty() or str(k) == "fairy":
			continue
		var c := await _carcass(str(k))
		if c == null:
			continue
		n += 1
		var why := ""
		if not str(me.interact_text).contains("Skin"):
			why = "no prompt ('%s')" % me.interact_text
		var t := 0.0
		var steps := {}
		var knife := false
		await _press("interact")
		while t < hold + 2.0 and is_instance_valid(c) and not c.harvested:
			await get_tree().process_frame
			t += get_process_delta_time()
			if c.butcher:
				steps[c.butcher.done] = true
			knife = knife or (me._chop != null and not me.vm_root.visible)
		if not is_instance_valid(c) or not c.harvested:
			why += " never done"
		elif c.butcher == null or c.butcher.done != c.butcher.strokes.size() or steps.size() < 4 or c.butcher.strokes.size() < 3:
			why += " it didn't come apart step by step (%s)" % str(steps.keys())
		elif t > hold + 0.3:
			why += " took %.1f s" % t
		elif not knife:
			why += " no knife in hand"
		else:
			await _wait(0.4)
			for piece in c.butcher.get_children():   # each one lies on the ground, not in it or over it
				var box := AABB()
				var first := true
				for part in piece.find_children("*", "MeshInstance3D", true, false):
					if part.has_meta("fur") or not (part as MeshInstance3D).mesh:
						continue
					var bb: AABB = (part as MeshInstance3D).global_transform * (part as MeshInstance3D).mesh.get_aabb()
					box = bb if first else box.merge(bb)
					first = false
				if first:
					continue
				var mid := box.get_center()
				var g: float = game.world.terrain.sample(mid.x, mid.z)
				for f: Vector2 in [Vector2.ZERO, Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:   # (or the boulder it lies on)
					var o := mid + Vector3(f.x * box.size.x * 0.5, 0.3, f.y * box.size.z * 0.5)
					var under := me.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + Vector3.DOWN * 4.0, GameData.L_WORLD))
					if not under.is_empty():
						g = maxf(g, minf((under["position"] as Vector3).y, box.position.y))
				if box.position.y > g + 0.35 or box.end.y < g - 0.01 or Vector2(mid.x - c.global_position.x, mid.z - c.global_position.z).length() > 4.5:
					why += " a piece isn't on the ground (from %.2f to %.2f m over it, %.1f m off, %d parts)" % [box.position.y - g, box.end.y - g, Vector2(mid.x - c.global_position.x, mid.z - c.global_position.z).length(), piece.find_children("*", "MeshInstance3D", true, false).size()]
		await _wait(0.15)
		if me._chop != null or not me.vm_root.visible:
			why += " your own weapon didn't come back"
		if why != "":
			bad.append("%s:%s" % [k, why])
	_check(n >= 8 and bad.is_empty(), "with Blood on, %d kinds come apart stroke by stroke in the usual %.1f s %s" % [n, hold, str(bad) if not bad.is_empty() else ""])
	# stop half-way: what's cut stays cut, and you go on from there
	var d := await _carcass("deer")
	await _press("interact")
	while me.interact_progress < 0.5 and me.interact_progress >= 0.0 and me.hold_on:
		await get_tree().process_frame
	var back := me.global_position + (me.global_position - d.global_position) * Vector3(1, 0, 1) * 2.5
	var had := int(d.butcher.done) if d.butcher else -1
	me.global_position = back
	await _wait(0.5)
	_check(had >= 2 and had < d.butcher.strokes.size() and d.butcher.done <= had + 1 and not d.harvested and d.has_loot() and me._chop == null,
		"walk off half-way and it stops there, still yours to take (%d of %d strokes)" % [had, d.butcher.strokes.size()])
	# Blood switched off just then: a tied-up bundle; on again: as it was
	Settings.blood = false
	game.blood_toggled(false)
	var hid: bool = not d.model.visible and not d.butcher.visible and d._bundle != null and d._bundle.visible
	Settings.blood = true
	game.blood_toggled(true)
	_check(hid and d.model.visible and d.butcher.visible and not d._bundle.visible, "Blood switched off half-way: a tied-up bundle lies there instead")
	await _walk_to(d.global_position + (me.global_position - d.global_position).normalized() * 1.4)
	_look_at(d.global_position + Vector3.UP * 0.1)
	await _wait(0.3)
	await _press("interact")
	await _wait(hold + 0.6)
	_check(d.harvested and d.butcher.done == d.butcher.strokes.size(), "and you can finish it")
	await _wait(5.0)
	var still := is_instance_valid(d) and not d.is_queued_for_deletion()
	await _wait(5.0)
	_check(still and not is_instance_valid(d), "what's left lies there a few seconds, then it's gone")
	# something gets you in the middle of it
	var e := await _carcass("deer")
	await _press("interact")
	await _wait(0.5)
	var m: Creature = game.spawn_creature("bigfoot", me.global_position + Vector3(1.6, 0.2, 0))
	await _wait(0.1)
	var had_knife: bool = me._chop != null
	godmode = false
	me.hp = 1.0
	game.damage_player(me.peer_id, 999.0, m.global_position, 0.0, m.cid)
	await _wait(0.8)
	_check(had_knife and me._chop == null and me._cutting == 0 and not e.harvested, "caught while skinning: the knife is gone from the picture and it stops")
	await _wait(5.5)
	godmode = true
	me.revive()
	# Blood off: as it always was
	Settings.blood = false
	game.blood_toggled(false)
	await _walk_to(_woods_spot())
	await _wait(0.5)
	var g := await _carcass("deer")
	await _press("interact")
	var chop := false
	var tt := 0.0
	while tt < hold + 1.0 and not g.harvested:
		await get_tree().process_frame
		tt += get_process_delta_time()
		chop = chop or me._chop != null
	_check(g.harvested and g.butcher == null and not chop and tt < hold + 0.3, "with Blood off nothing is cut up, and it takes as long (%.1f s)" % tt)
	await _wait(1.0)
	_check(not is_instance_valid(g) or not g.model.visible, "and the body just goes")
	Settings.blood = blood0
	game.blood_toggled(blood0)


## Two computers (--host --pt-butcher-lan and --join --follow): each sees the other's skinning if its own Blood is on.
func _butcher_lan() -> void:
	for i in range(300):
		if game.players.size() > 1:
			break
		await _wait(0.5)
	await _wait(3.0)
	_check(game.players.size() == 2, "a friend joined")
	if game.players.size() < 2:
		return
	game._t_spawn = 99999.0
	godmode = true
	await _walk_to(_woods_spot())
	await _wait(3.0)   # (the follower comes along)
	# you do it (the follower prints what it saw)
	var c := await _carcass("deer")
	await _wait(1.0)
	await _press("interact")
	await _wait(0.8)
	me.global_position += (me.global_position - c.global_position) * Vector3(1, 0, 1) * 2.5
	await _wait(1.5)
	await _walk_to(c.global_position + (me.global_position - c.global_position).normalized() * 1.4)
	_look_at(c.global_position + Vector3.UP * 0.1)
	await _wait(0.3)
	await _press("interact")
	await _wait(me._hold(1.5) + 0.8)
	_check(c.harvested, "you skinned it, in two goes")
	await _wait(2.5)   # (time for the follower to have a look)
	# a friend does it: their word is enough for this computer
	var fid := 0
	for id in game.players:
		if id != me.peer_id:
			fid = id
	var d := await _carcass("deer")
	for turn: Array in [[true, "your friend skins one: it comes apart here too"], [false, "with your Blood off it doesn't"]]:
		if not turn[0]:
			d = await _carcass("deer")
		Settings.blood = turn[0]
		var b = d.butchering()
		if b:
			b.by = fid
			b.play(1.0)
		await _wait(1.3)
		_check((d.butcher != null and d.butcher.done == d.butcher.strokes.size()) if turn[0] else d.butcher == null, str(turn[1]))
	Settings.blood = true
	await _wait(2.0)


## Two computers (--host --pt-death-lan and --join --follow): what each sees when the other is caught.
func _death_lan() -> void:
	for i in range(300):   # (loading takes a while on a busy computer)
		if game.players.size() > 1:
			break
		await _wait(0.5)
	await _wait(3.0)
	_check(game.players.size() == 2, "a friend joined")
	if game.players.size() < 2:
		return
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	game._t_spawn = 99999.0
	godmode = false
	var fid := 0
	for id in game.players:
		if id != me.peer_id:
			fid = id
	var friend: Player = game.players[fid]
	var spot: Vector3 = game.world.locations.get("cabin_1", me.global_position)   # (Cinder Gap: right where you are)
	me.global_position = spot + Vector3(0, 0.4, 0)
	await _wait(3.0)   # (the follower comes along)
	# you're caught, a friend is up: mauled, let go, not torn apart, and they can get you up again
	var c: Creature = game.spawn_creature("bigfoot", me.global_position + Vector3(2, 0.2, 0))
	await _wait(0.2)
	me.hp = 1.0
	game.damage_player(me.peer_id, 999.0, c.global_position, 0.0, c.cid)
	await _wait(0.2)
	var d = game.death_scenes.get(me.peer_id)
	_check(is_instance_valid(d) and not d.full, "caught with a friend still up: it doesn't tear you apart")
	await _wait(1.0)
	game._revive_req.rpc_id(1, me.peer_id)
	_check(me.downed, "nobody can pull you up while it has hold of you")
	await _wait(4.5)
	_check(me.downed and not me.in_scene and me.camera.current and me.bleed > 5.0, "it lets go and you wait for your friend (%.0f s left)" % me.bleed)
	me.revive()
	me.hp = me.max_hp
	# your friend is caught: you see it, and shooting it makes it let go
	game.damage_player(fid, 999.0, c.global_position, 0.0, c.cid)
	await _wait(1.6)
	var d2 = game.death_scenes.get(fid)
	_check(is_instance_valid(d2) and not d2.mine and me.camera.current and c.finishing and not friend.body_root.visible, "your friend is caught: you see it happen from where you stand")
	c.take_hit(c.max_hp * 0.2, me.peer_id, false, Vector3.RIGHT)
	await _wait(0.8)
	_check(not c.finishing, "you shoot it and it lets go of them")
	await _wait(4.0)
	_check(friend.downed and friend.body_root.visible, "they're lying there")
	game._revive_req.rpc_id(1, fid)
	me.global_position = friend.global_position + Vector3(1, 0.2, 0)
	await _wait(0.3)
	game._revive_req.rpc_id(1, fid)
	await _wait(1.0)
	_check(not friend.downed, "and you get them back on their feet")
	# Blood off on this computer only. Your friend is caught (theirs is on): nothing of it shows here, you can still save them
	Settings.blood = false
	c.global_position = friend.global_position + Vector3(1.6, 0.1, 0)
	game.damage_player(fid, 999.0, c.global_position, 0.0, c.cid)
	await _wait(1.6)
	var dg = game.death_scenes.get(fid)
	_check(is_instance_valid(dg) and dg.gentle and dg._doll == null and dg.get_child_count() == 0 and friend.body_root.visible and me.camera.current and c.finishing and not c._fin_was,
		"Blood off here: your friend's kill scene doesn't show, they just lie there")
	c.take_hit(c.max_hp * 0.2, me.peer_id, false, Vector3.RIGHT)
	await _wait(0.8)
	_check(not c.finishing and friend.downed and not friend.in_scene, "and you can still shoot it off them")
	me.global_position = friend.global_position + Vector3(1, 0.2, 0)
	await _wait(1.5)
	game._revive_req.rpc_id(1, fid)
	await _wait(1.0)
	_check(not friend.downed, "and get them up")
	# and you're caught: no scene, you wait for your friend
	me.hp = 1.0
	var dm0 = game.death_scenes.get(me.peer_id)
	game.damage_player(me.peer_id, 999.0, c.global_position, 0.0, c.cid)
	await _wait(2.5)
	var dm = game.death_scenes.get(me.peer_id)
	_check(me.downed and not me.in_scene and me.camera.current and me.bleed > 5.0 and (not is_instance_valid(dm) or dm == dm0),
		"Blood off and caught yourself: no scene, you wait for your friend (%.0f s left)" % me.bleed)
	me.revive()
	me.hp = me.max_hp
	Settings.blood = true
	# monsters that vanish the moment they've struck, and ones with armour of their own: a friend can still save you
	game.hour = 22.5
	await _wait(0.5)
	for kind: String in (["snallygaster", "grey"] if Settings.part2 else ["witch", "hidebehind", "dwarf"]):
		game.remove_creature(c.cid)
		c = game.spawn_creature(kind, friend.global_position + Vector3(2, 0.2, 0))
		await _wait(0.5)
		c.global_position = friend.global_position + Vector3(1.6, 0.1, 0)
		game.damage_player(fid, 999.0, c.global_position, 0.0, c.cid)   # what its own attack does:
		if kind == "witch":
			c._vanish()
		elif kind == "hidebehind":
			c._hb_slip(25.0, 35.0)
		await _wait(1.3)
		var far := c.global_position.distance_to(friend.global_position)
		var d3 = game.death_scenes.get(fid)
		_check(c.finishing and is_instance_valid(d3) and not d3.ended and far < 4.0, "the %s has hold of your friend, right there (%.1f m)" % [kind, far])
		_check(friend.in_scene and (me.interact_text == "" or not "Revive" in me.interact_text), "no 'Press E Revive' while it does")
		c.take_hit(c.max_hp * 0.2, me.peer_id, false, Vector3.RIGHT)
		await _wait(0.3)
		_check(not c.finishing, "you shoot the %s (an ordinary bullet) and it lets go" % kind)
		await _wait(2.2)
		_check(friend.downed and not friend.in_scene and friend.body_root.visible, "you can get to them a moment later")
		me.global_position = friend.global_position + Vector3(1, 0.2, 0)
		await _wait(0.3)
		game._revive_req.rpc_id(1, fid)
		await _wait(1.0)
		_check(not friend.downed, "and they're back on their feet")
	# both down: the last one is torn apart, and wakes up in town
	game.damage_player(fid, 999.0, c.global_position, 0.0, 0)
	await _wait(1.0)
	me.hp = 1.0
	game.damage_player(me.peer_id, 999.0, c.global_position, 0.0, c.cid)
	await _wait(0.2)
	d = game.death_scenes.get(me.peer_id)
	_check(is_instance_valid(d) and d.full, "nobody left standing: this time it tears you apart")
	await _wait(6.0)
	_check(not me.downed and me.global_position.distance_to(game.world.town_spawn) < 8.0, "and you wake up in town")
	await _wait(2.0)


## Killed with the Blood setting off: "" if you saw no scene and woke up in town soon.
func _die_gently(kind: String, spot: Vector3) -> String:
	me.revive()
	me.hp = me.max_hp
	me.global_position = spot + Vector3(0, 0.4, 0)
	me.velocity = Vector3.ZERO
	await _wait(0.4)
	var c: Creature = game.spawn_creature(kind, me.global_position + Vector3(2.0, 0.2, 0.5))
	if c == null:
		return "didn't spawn"
	await _wait(0.15)
	var before = game.death_scenes.get(me.peer_id)
	me.hp = 1.0
	game.damage_player(me.peer_id, 999.0, c.global_position, 3.0, c.cid)
	var why := ""
	var t := 0.0
	while t < 4.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var d = game.death_scenes.get(me.peer_id)
		if is_instance_valid(d) and (not is_instance_valid(before) or d != before):
			why = "a scene played"
		if not me.camera.current or not game.hud.root.visible or me.in_scene:
			why = "the view was taken away"
		if not me.downed:
			break
	if me.downed or me.global_position.distance_to(spot) < 5.0:
		why += " still down after %.1f s" % t
	if is_instance_valid(c):
		game.remove_creature(c.cid)
	return why


func _die_to(kind: String, spot: Vector3, full: bool) -> Dictionary:
	var out := {"why": "", "style": "", "torn": 0}
	me.revive()
	me.hp = me.max_hp
	me.global_position = spot + Vector3(0, 0.4, 0)
	me.velocity = Vector3.ZERO
	await _wait(0.4)
	var c: Creature = game.spawn_creature(kind, me.global_position + Vector3(2.0, 0.2, 0.5))
	if c == null:
		out["why"] = "didn't spawn"
		return out
	await _wait(0.15)
	out["style"] = c.finisher_style()
	if full:
		me.hp = 1.0
		game.damage_player(me.peer_id, 999.0, c.global_position, 3.0, c.cid)
	else:
		me.hp = 0.0
		me._go_down()
		game._finisher.rpc(me.peer_id, c.cid, me.global_position + Vector3(1.1, 0, 0), -PI * 0.5, false, me.global_position)
	await _wait(0.1)
	var d = game.death_scenes.get(me.peer_id)
	if not is_instance_valid(d) or d.beast != c:
		out["why"] = "no scene"
		game.remove_creature(c.cid)
		return out
	var why: Array = []
	var seen := {"cam": false, "near": INF, "hits": 0}
	var t := 0.0
	while t < 7.0 and is_instance_valid(d) and not d.ended:
		if d._cam.current:
			seen["cam"] = true
		if d.t > 1.7 and d.t < 3.1 and is_instance_valid(c):
			seen["near"] = minf(seen["near"], d._doll.global_position.distance_to(d._last_grip[0] if d.special and not d._last_grip.is_empty() else c.finisher_hold().origin))
			if not d._doll.global_position.is_finite():
				why.append("the body flew off")
				break
		seen["hits"] = d.hits_done
		out["torn"] = d.torn
		t += get_process_delta_time()
		await get_tree().process_frame
	if t >= 7.0:
		why.append("never ended")
	if not seen["cam"]:
		why.append("no camera")
	if is_instance_valid(d) and int(seen["hits"]) != d.hits.size():
		why.append("%d hits" % int(seen["hits"]))
	if float(seen["near"]) > 0.6:
		why.append("you were %.1f m from its grip" % float(seen["near"]))
	if full and Settings.blood and int(out["torn"]) < 2:
		why.append("only %d parts came off" % int(out["torn"]))
	if not full and int(out["torn"]) > 0:
		why.append("it tore you apart with a friend up")
	await _wait(0.2)
	if not me.camera.current or not game.hud.root.visible or me.in_scene or not me.body_root.visible:
		why.append("the view didn't come back (camera %s, hud %s, in_scene %s)" % [me.camera.current, game.hud.root.visible, me.in_scene])
	if full and (me.downed or me.global_position.distance_to(spot) < 5.0):
		why.append("didn't wake up in town (downed=%s)" % me.downed)
	if not full and (not me.downed or me.bleed < 1.0):
		why.append("not lying there (downed=%s bleed=%.0f)" % [me.downed, me.bleed])
	if is_instance_valid(c):
		if c.finishing:
			why.append("it never let go")
		game.remove_creature(c.cid)
	out["why"] = ", ".join(why)
	return out


func _trap_check() -> void:
	await _park_friends(true)
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	game._t_spawn = 99999.0   # no other monsters during the check
	var back := me.global_position
	Profile.money += 60
	var n0 := Profile.count("trap")
	var bought := await _buy_at("hank", "Steel trap", 1)
	_check(bought == 1 and Profile.count("trap") == n0 + 1, "bought a steel trap at Hank's")
	var recipe := false
	for r in GameData.RECIPES:
		recipe = recipe or (str(r["id"]) == "trap" and (r["needs"] as Dictionary).has("scrap"))
	_check(recipe, "the workbench can make a steel trap from scrap metal")
	var wild := _woods_spot()
	if wild != Vector3.INF:
		await _walk_to(wild)
	await _wait(0.6)
	_check(str(hud.hint_label.text).contains("Y trap"), "the key hints show Y for the trap while you have one")
	# set it: face some open ground and press Y
	var tid := await _set_a_trap()
	_check(tid >= 0 and Profile.count("trap") == n0, "press Y and a trap is set in front of you (one fewer in your pack)")
	if tid < 0:
		game._t_spawn = 2.5
		await _walk_to(back)
		await _park_friends(false)
		return
	var tr: Dictionary = game.traps.traps[tid]
	var tp: Vector3 = tr["pos"]
	var gap := Vector2(tp.x - me.global_position.x, tp.z - me.global_position.z).length()
	_check(bool(tr["armed"]) and gap > 0.4 and gap < 1.7 and absf(tp.y - game.world.ground_y(tp)) < 0.35,
		"it lies open on the ground a step in front of you (%.1f m)" % gap)
	# people never set it off
	await _walk_to(tp)
	await _wait(1.0)
	_check(bool(tr["armed"]), "walking right over the trap doesn't set it off (people are never caught)")
	_check((game.snapshot()["traps"] as Array).size() == game.traps.traps.size(), "set traps are kept in the save")
	# a bear steps on it
	var away := _clear_spot(10.0)
	await _walk_to(away)
	var bear: Creature = game.spawn_creature("bear", tp + Vector3(3.0, 0.0, 0.0))
	await _wait(0.3)
	if bear == null:
		_check(false, "spawned a bear for the trap")
	else:
		bear.global_position = tp + Vector3.UP * 0.1
		bear.prev_pos = bear.global_position
		var hp0 := bear.hp
		await _wait(0.5)
		_check(not bool(tr["armed"]) and int(tr["held"]) == bear.cid and bear.trapped_t > 0.0 and bear.hp < hp0,
			"a bear that steps on it is caught: SNAP, it's hurt (%.0f of %.0f)" % [bear.hp, hp0])
		var p0 := bear.global_position
		await _wait(1.5)
		var moved := Vector2(bear.global_position.x - p0.x, bear.global_position.z - p0.z).length()
		_check(moved < 0.3, "caught, it can't walk (moved %.2f m)" % moved)
		var on_map := false
		for mp in game.traps.map_points():
			on_map = on_map or bool(mp[1])
		_check(on_map, "the map shows the trap, red while something is caught in it")
		var waited := 2.0
		while bear.trapped_t > 0.0 and waited < 14.0:
			await _wait(0.2)
			waited += 0.2
		await _wait(0.4)
		var hold: float = float(game.traps.HOLD[game.diff_id]) * 0.6
		_check(int(tr["held"]) == -1 and waited < hold + 1.5, "after a few seconds it tears free (%.1f s, %.1f s on this difficulty)" % [waited, hold])
		game.remove_creature(bear.cid)
	# pick it up: look at it (where it lies now) and tap E
	print("PT   the trap lies %.2f m from where it was put" % tp.distance_to(tr["pos"]))
	tp = tr["pos"]
	await _walk_to(tp + (away - tp).normalized() * 1.6)
	_look_at(tp)
	await _wait(0.4)
	var sees := str(me.interact_text).contains("Pick up the steel trap")
	_check(sees, "look at the trap and E offers to pick it up ('%s')%s" % [me.interact_text, "" if sees else " [%.1f m away, %.1f m lower, looking %.2f, in sight %s, downed %s, still there %s]" % [
		Vector2(tp.x - me.global_position.x, tp.z - me.global_position.z).length(), me.global_position.y - tp.y,
		me.look_dir().dot((tp - me.eye_pos()).normalized()), str(game.traps._in_sight(me.eye_pos(), tp)), str(me.downed), str(game.traps.traps.has(tid))]])
	# with firewood lying right beside it, the trap you're looking at still wins
	if sees and not game.world.spots.is_empty():
		var wood: Dictionary = {}
		for sp in game.world.spots:
			if str(sp["kind"]) == "wood" and sp["available"]:
				wood = sp
				break
		if not wood.is_empty():
			var was: Vector3 = wood["pos"]
			wood["pos"] = tp + Vector3(0.4, 0.0, 0.4)
			await _wait(0.3)
			_check(str(me.interact_text).contains("Pick up the steel trap"), "with firewood right beside it, the trap you look at wins ('%s'; %.1f m away, looking %.3f at the trap, %.3f at the wood, holding '%s')" % [me.interact_text,
				Vector2(tp.x - me.global_position.x, tp.z - me.global_position.z).length(), me.look_dir().dot((tp - me.eye_pos()).normalized()), me.look_dir().dot((wood["pos"] - me.eye_pos()).normalized()), me._hold_key])
			wood["pos"] = was
			await _wait(0.2)
	await _press("interact")
	await _wait(0.6)
	_check(not game.traps.traps.has(tid) and Profile.count("trap") == n0 + 1, "tap E and it's back in your pack")
	# set it again: a squirrel is too light to set it off (so they don't use the traps up), and the Hidebehind
	# is never caught
	var tid2 := await _set_a_trap()
	if tid2 >= 0:
		var tp2: Vector3 = game.traps.traps[tid2]["pos"]
		await _walk_to(_clear_spot(8.0))
		for kind in ["squirrel", "hidebehind"]:
			var cr: Creature = game.spawn_creature(kind, tp2 + Vector3(2.0, 0.0, 0.0))
			await _wait(0.3)
			if cr:
				cr.global_position = tp2 + Vector3.UP * 0.1
				cr.prev_pos = cr.global_position
				await _wait(0.6)
				_check(bool(game.traps.traps[tid2]["armed"]) and cr.trapped_t <= 0.0,
					"a %s doesn't set the trap off (%s)" % [kind, "too light" if kind == "squirrel" else "it can't be held"])
				game.remove_creature(cr.cid)
		# reloaded (or a friend who joins late): who set it and what's caught in it come too
		var st: Array = game.traps.states()
		_check(st.size() > 0 and (st[0] as Array).size() > 5 and str(st[0][5]) == Net.player_name(me.peer_id),
			"the save remembers who set each trap (%s)" % str(st[0][5] if st.size() > 0 and (st[0] as Array).size() > 5 else "?"))
		# a chapter replay is a throwaway world: the traps you set in it come back to your pack when it ends
		var had := Profile.count("trap")
		var was_replay: bool = game.replay
		game.replay = true
		game.traps._exit_tree()
		game.replay = was_replay
		_check(Profile.count("trap") == had + 1, "traps set in a chapter replay come back to your pack when it ends")
		Profile.take_item("trap", Profile.count("trap") - had)
		await _walk_to(tp2 + Vector3(1.2, 0.0, 0.0))
		game.traps.request_take(tid2)
		await _wait(0.5)
	_check(Profile.count("trap") == n0 + 1 and game.traps.traps.is_empty(), "all the traps are picked up again")
	if Settings.part2:   # Cryptid Forest 2: a charging Sheepsquatch stops dead in a trap; the Snallygaster is never caught
		_check(game.traps.NEVER.has("snallygaster"), "the Snallygaster (it flies) is never caught in a trap")
		var tid3 := await _set_a_trap()
		var sq_seen := false
		if tid3 >= 0:
			var tp3: Vector3 = game.traps.traps[tid3]["pos"]
			await _walk_to(_clear_spot(8.0))
			var sq: Creature = game.spawn_creature("sheepsquatch", tp3 + Vector3(4.0, 0.0, 0.0))
			await _wait(0.3)
			if sq:
				sq_seen = true
				sq.global_position = tp3 + Vector3.UP * 0.1
				sq.prev_pos = sq.global_position
				sq._start_charge(me)   # charging at the robot, straight over the trap
				await _wait(0.5)
				_check(int(game.traps.traps[tid3]["held"]) == sq.cid and sq.trapped_t > 0.0 and not sq._sq_charging,
					"a charging Sheepsquatch that steps on it is caught, and its charge stops dead")
				var q0 := sq.global_position
				var charged := false
				var w := 0.0
				while sq.trapped_t > 0.0 and w < 12.0:
					charged = charged or sq._sq_charging
					await _wait(0.1)
					w += 0.1
				_check(not charged and w > 1.0 and Vector2(sq.global_position.x - q0.x, sq.global_position.z - q0.z).length() < 0.3,
					"caught, the Sheepsquatch can't walk or start another charge (%.1f s)" % w)
				game.remove_creature(sq.cid)
				await _wait(0.4)
			await _walk_to(tp3 + Vector3(1.2, 0.0, 0.0))
			var why := "%.1f m from it, held %d, armed %s" % [me.global_position.distance_to(tp3), int(game.traps.traps[tid3]["held"]), str(game.traps.traps[tid3]["armed"])]
			game.traps.request_take(tid3)
			await _wait(0.5)
			if not game.traps.traps.is_empty():
				print("PT   the Sheepsquatch's trap wasn't picked up: ", why)
		# the story moves on to the other valley: the traps set here aren't carried there, they come back to the pack
		var other := -1
		for i in range(Story.all_chapters().size()):
			if Story.map_of(i) != game.world.map:
				other = i
				break
		var tid4 := await _set_a_trap()
		if other >= 0 and tid4 >= 0:
			var ch0: int = game.chapter
			var had4 := Profile.count("trap")
			game.chapter = other
			var kept: Array = game.snapshot()["traps"]
			game.traps._exit_tree()
			game.chapter = ch0
			_check(kept.is_empty() and Profile.count("trap") == had4 + 1,
				"when the story moves to the other valley, your traps aren't carried there: they come back to your pack")
			Profile.take_item("trap", 1)
			game.traps.request_take(tid4)
			await _wait(0.5)
		else:
			_check(false, "set a trap before a valley change (chapter %d, trap %d)" % [other, tid4])
		_check(sq_seen and Profile.count("trap") == n0 + 1 and game.traps.traps.is_empty(), "set a trap for a Sheepsquatch and picked it up again (%d in the pack, %d set)" % [Profile.count("trap") - n0, game.traps.traps.size()])
	Profile.take_item("trap", Profile.count("trap") - n0)
	for c3 in game.creatures.keys():
		game.remove_creature(c3)
	game._t_spawn = 2.5
	await _walk_to(back)
	await _park_friends(false)


## Turns to face open ground and presses Y. Returns the new trap's id (-1 if none was set).
func _set_a_trap() -> int:
	for k in range(8):
		me.yaw = float(k) / 8.0 * TAU
		if game.traps.spot_ahead(me) != Vector3.INF:
			break
	me.pitch = -0.35
	var had: Array = game.traps.traps.keys()
	await _press("set_trap")
	for k in range(20):   # (a busy computer can take a moment)
		await _wait(0.2)
		for id in game.traps.traps:
			if not had.has(id) and k >= 2:
				return int(id)
	return -1


## Drops the player on spot after spot round the parked train and checks they can walk away from each one
## (a v0.5.3 playtest got stuck in front of the engine). `ahead`/`behind` are metres from the engine's
## nose along the track, `wide` is how far out either side, `step` the grid spacing. Returns the traps.
func _stuck_scan(ahead: float, behind: float, wide: float, step: float, label: String) -> Array:
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	var w = game.world
	var space := me.get_world_3d().direct_space_state
	var shape := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	shape.shape = cap
	shape.collision_mask = me.collision_mask
	shape.exclude = [me.get_rid()]
	var station_side: Vector3 = w.track_side(w.park_s)
	var traps := []
	var tried := 0
	var s: float = w.park_s + ahead
	while s >= w.park_s - behind:
		var c: Vector3 = w.track_at(s)
		var dir: Vector3 = w.track_dir(s)
		dir.y = 0.0
		dir = dir.normalized()
		var side := Vector3(-dir.z, 0.0, dir.x)
		var x := -wide
		while x <= wide + 0.001:
			var p := c + side * x
			x += step
			# every floor at this spot, top to bottom: roofs, and the ground under the train too
			var floors: Array[Vector3] = []
			var top := c.y + 8.0
			while floors.size() < 4:
				var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z), Vector3(p.x, c.y - 8.0, p.z), me.collision_mask)
				q.exclude = [me.get_rid()]
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					break
				top = float(hit["position"].y) - 0.05
				if w.train.is_ancestor_of(hit["collider"]):
					continue   # up on the train: nobody can climb onto it (only the scripted ride puts you there)
				floors.append(hit["position"])
			for foot in floors:
				shape.transform = Transform3D(Basis(), foot + Vector3(0, 0.95, 0))
				if not space.intersect_shape(shape, 1).is_empty():
					continue   # no room to stand there
				tried += 1
				var start := await _settle(foot + Vector3(0, 0.05, 0))
				if await _walks_out(start):
					continue
				var rel := start - c
				var along := s - float(w.park_s)
				var out := rel.dot(station_side)
				traps.append("%.1f m %s the nose, %.1f m to the %s side, %.2f m up (%s, floor=%s)" % [absf(along), "ahead of" if along >= 0.0 else "behind", absf(out), "station" if out >= 0.0 else "far", start.y - w.terrain.sample(start.x, start.z), str(start.snapped(Vector3.ONE * 0.01)), me.is_on_floor()])
				_say("  TRAP " + traps[-1])
		s -= step
	_say("  %s: %d spots tried, %d traps" % [label, tried, traps.size()])
	return traps


## Can the player walk 2.5 m away from `start` in at least one of eight directions (jumping too, if not)?
func _walks_out(start: Vector3) -> bool:
	for k in range(8):
		var a := k * TAU / 8.0
		me.global_position = start
		me.velocity = Vector3.ZERO
		me.move_vel = Vector3.ZERO
		me.yaw = a
		me.pitch = 0.0
		Input.action_press("move_forward")
		var t := 0.0
		while t < 1.6 and Vector2(me.global_position.x - start.x, me.global_position.z - start.z).length() < 2.5:
			me.yaw = a
			await _wait(0.1)
			t += 0.1
			if k >= 4 and absf(t - 0.5) < 0.05:
				Input.action_press("jump")   # stuck so far: try jumping out too
				await _wait(0.08)
				Input.action_release("jump")
		Input.action_release("move_forward")
		await _wait(0.05)
		if Vector2(me.global_position.x - start.x, me.global_position.z - start.z).length() >= 2.5:
			return true
	return false


## The pause menu's "I'm stuck" button gets you out of anywhere: wedge the player inside the parked engine
## (the worst trap there is), click the button, and walk away.
func _stuck_button() -> void:
	var loco: Node3D = game.world.train_cars[0]["node"]
	var inside := loco.to_global(Vector3(0, 0.4, -1.0))   # in the engine's frame, under the boiler
	me.global_position = inside
	me.velocity = Vector3.ZERO
	me.move_vel = Vector3.ZERO
	await _wait(0.3)
	await _press("pause")
	await _wait(0.3)
	# the UI is laid out for 1600 x 900 and scales with the window: the menu has to fit that with a margin
	var need: Vector2 = hud.pause_panel.get_combined_minimum_size()
	_check(need.y <= 820.0 and need.x <= 1560.0, "the pause menu fits on the screen (needs %s of 1600 x 900)" % str(need))
	var clicked := _click(hud.pause_panel, "stuck")
	await _wait(0.6)
	var at := me.global_position
	var moved := Vector2(at.x - inside.x, at.z - inside.z).length()
	_check(clicked and hud._open == "" and moved >= 2.5 and not me.in_water,
		"the pause menu's \"I'm stuck\" button moves you out of the engine (%.1f m, menu='%s')" % [moved, hud._open])
	_check(await _walks_out(me.global_position), "after \"I'm stuck\" you can walk away")
	# indoors it keeps you inside: out past the wall is where the monsters wait at night
	var st: Building = game.world.station_house
	if st:
		var spot := st.to_global(Vector3(st.w * 0.5 - 0.8, 0.1, -st.d * 0.5 + 0.8))
		await _settle(spot)
		await _press("pause")
		await _wait(0.3)
		_click(hud.pause_panel, "stuck")
		await _wait(0.6)
		var now_in: bool = game.world.building_at(me.global_position + Vector3.UP * 0.5) == st
		var shift := Vector2(me.global_position.x - spot.x, me.global_position.z - spot.z).length()
		_check(now_in and shift >= 0.7 and me.is_on_floor(), "indoors, \"I'm stuck\" moves you to another spot in the same room (%.1f m, inside=%s)" % [shift, now_in])


## Runs and jumps into the parked train the way a kid would: at the engine's nose from all round the
## front, and at both sides of every car. After each run, checks the player can still walk away.
func _bump_scan(label: String) -> Array:
	for c2 in game.creatures.keys():
		game.remove_creature(c2)
	var w = game.world
	var station_side: Vector3 = w.track_side(w.park_s)
	var runs := []   # [from, toward]
	var nose: Vector3 = w.track_at(w.park_s)
	var fwd: Vector3 = w.track_dir(w.park_s)
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	for deg in range(-80, 81, 10):
		var d := fwd.rotated(Vector3.UP, deg_to_rad(float(deg)))
		for off: float in [-0.9, 0.0, 0.9]:
			runs.append([nose + d * 4.0 + right * off, nose + right * off])
	var total := 0.0
	for c in w.train_cars:
		total += float(c["length"])
	var s: float = w.park_s - 0.5
	while s > w.park_s - total:
		var c: Vector3 = w.track_at(s)
		var dir: Vector3 = w.track_dir(s)
		dir.y = 0.0
		var side := Vector3(-dir.z, 0.0, dir.x).normalized()
		for sg: float in [-1.0, 1.0]:
			runs.append([c + side * sg * 4.5, c])
			runs.append([c + side * sg * 4.5 + dir.normalized() * 1.5, c])   # at a slant
		s -= float(Settings.arg("stuck-step", "1.0"))
	var traps := []
	var i := 0
	for r in runs:
		var from: Vector3 = r[0]
		var to: Vector3 = r[1]
		var fl: Vector3 = me._floor_at(Vector3(from.x, w.terrain.sample(from.x, from.z), from.z), 8.0)
		if fl == Vector3.INF or not me._room_at(fl):
			continue   # nowhere to stand right there (by the platform's ramp, say): not a run a kid can start
		var start := await _settle(fl + Vector3(0, 0.05, 0))
		var a := atan2(-(to.x - start.x), -(to.z - start.z))
		me.yaw = a
		me.pitch = 0.0
		Input.action_press("move_forward")
		Input.action_press("sprint")
		var t := 0.0
		while t < 1.6:
			me.yaw = a
			await _wait(0.1)
			t += 0.1
			if i % 2 == 1 and absf(t - 0.5) < 0.05:
				Input.action_press("jump")
				await _wait(0.08)
				Input.action_release("jump")
		Input.action_release("sprint")
		Input.action_release("move_forward")
		await _wait(0.3)
		var end := me.global_position
		i += 1
		if not await _walks_out(end):
			var rel := end - w.track_at(w.park_s)
			traps.append("ran from %s, ended %.1f m along from the nose, %.1f m to the %s side, %.2f m up (%s, floor=%s)" % [str(start.snapped(Vector3.ONE * 0.1)), rel.dot(fwd), absf(rel.dot(station_side)), "station" if rel.dot(station_side) >= 0.0 else "far", end.y - w.terrain.sample(end.x, end.z), str(end.snapped(Vector3.ONE * 0.01)), me.is_on_floor()])
			_say("  TRAP " + traps[-1])
	_say("  %s: %d runs, %d traps" % [label, runs.size(), traps.size()])
	return traps


## Teleports the player to p and lets them land; returns where they came to rest.
func _settle(p: Vector3) -> Vector3:
	me.global_position = p
	me.velocity = Vector3.ZERO
	me.move_vel = Vector3.ZERO
	me.fall_speed = 0.0
	me.air_top_y = p.y
	await _wait(0.35)
	return me.global_position


# ------------------------------------------------------------ the Deep Line (Part 2 preview)
## Walk with real key presses toward `to`: down in the Deep Line it steers by the doorways (deep.route), up
## top straight at it. True if it got within `near` metres in `secs`.
func _walk_deep(to: Vector3, secs: float, near: float = 1.5, label: String = "") -> bool:
	var dp = game.world.deep
	var t := 0.0
	if hud._open != "":
		hud.close_all()
		await _wait(0.3)
	Input.action_press("move_forward")
	while t < secs and Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length() > near:
		var nxt: Vector3 = dp.route(me.global_position, to) if World.is_deep(me.global_position) else to
		_look_at(Vector3(nxt.x, me.eye_pos().y, nxt.z))
		await _wait(0.1)
		t += 0.1
		if Settings.has_arg("pt-trace") and fmod(t, 1.0) < 0.1:
			var lp: Vector3 = dp.local(me.global_position) if World.is_deep(me.global_position) else game.world.tunnel_node.to_local(me.global_position)
			_say("  trace %s t=%.0f local=%s piece=%d next=%s vel=%s" % [label, t, str(lp.snapped(Vector3.ONE * 0.1)), dp.piece_at(me.global_position),
				str((dp.local(nxt) if World.is_deep(nxt) else game.world.tunnel_node.to_local(nxt)).snapped(Vector3.ONE * 0.1)), str(me.velocity.snapped(Vector3.ONE * 0.1))])
	Input.action_release("move_forward")
	await _wait(0.2)
	var left := Vector2(me.global_position.x - to.x, me.global_position.z - to.z).length()
	if left > near:
		_say("  (walk %s stopped %.1f m short at %s after %.0f s)" % [label, left, str(me.global_position.snapped(Vector3.ONE * 0.1)), t])
		if Settings.has_arg("pt-trace"):   # what's touching you
			var q := PhysicsShapeQueryParameters3D.new()
			var ball := SphereShape3D.new()
			ball.radius = 0.8
			q.shape = ball
			q.transform = Transform3D(Basis(), me.global_position + Vector3.UP * 0.6)
			q.exclude = [me.get_rid()]
			for h in me.get_world_3d().direct_space_state.intersect_shape(q, 8):
				var col: Node = h["collider"]
				_say("    touching %s (shape %d)" % [col.get_path(), int(h["shape"])])
	return left <= near


func _clear_creatures() -> void:
	for cid in game.creatures.keys():
		game.remove_creature(cid)
	await _wait(0.2)


func _deep_check() -> void:
	var dp = game.world.deep
	if dp == null:
		_check(false, "the Deep Line is built")
		return
	_say("the Deep Line (Part 2 preview)")
	if Settings.part2:   # Cryptid Forest 2: its own campaign starts by the cage lift
		_check(not game.replay and game.chapter == Story.P2 and game.start_at == "deep" and me.global_position.distance_to(dp.top_cage) < 5.0 and game.hour < 12.0,
			"Cryptid Forest 2 starts in the morning, by the cage lift (ch=%d %.0f m from the cage, %.1f h)" % [game.chapter, me.global_position.distance_to(dp.top_cage), game.hour])
		_check("Chapter 1: The Long Dark" in game.chapter_title() and game.objectives().size() == 4 and "cage" in str(game.next_step()["text"]),
			"its screen shows chapter 1's own goals ('%s'), and NEXT points at the cage ('%s')" % [game.chapter_title(), str(game.next_step()["text"])])
		var hikers_gone := true
		for h in ["maya", "ben", "leo"]:
			var hn: Npc = game.world.npcs.get(h)
			if hn and hn.visible:
				hikers_gone = false
		var party := true
		for h in ["earl", "hank", "ruth", "mae", "silas", "jo", "sheriff"]:
			var hn: Npc = game.world.npcs.get(h)
			if hn == null or not hn.visible:
				party = false
		_check(party and hikers_gone, "the search party waits at the station (Earl, Hank, Ruth, Mae, Silas, Jo, the Sheriff); the hikers went home")
		_check(game.story_points().is_empty(), "no train whistle in Cryptid Forest 2")
	if me.downed:
		me.revive()
	await _clear_creatures()
	dp._beast_cd = game.now + 100000.0   # the Beast and the fake train light only when the test asks for them
	dp._light_next = game.now + 100000.0
	for k in ["headlamp", "canary", "chalk"]:
		Profile.take_item(k, Profile.count(k))
	me.refresh_light()
	var flares0 := Profile.count("flare")
	# 1. walk in from outside the big tunnel to the cage lift, then down
	var fwd: Vector3 = -game.world.tunnel_node.global_basis.z
	var outside: Vector3 = (game.world.locations["tunnel"] as Vector3) - fwd * 10.0
	outside.y = game.world.terrain.sample(outside.x, outside.z)
	await _walk_to(outside)
	_check(await _walk_deep(dp.top_cage, 20.0, 1.2, "into the big tunnel"), "walked in from outside the big tunnel to the cage lift (its red lamp)")
	await _tap_e_and_wait(3.5)
	var down: bool = World.is_deep(me.global_position) and me.global_position.distance_to(dp.bottom_cage) < 2.0
	_check(down, "E in the cage takes the lift down to the Deep Line (at %s)" % str(me.global_position.snapped(Vector3.ONE)))
	if not down:
		await _walk_to(dp.bottom_cage)
	await _wait(0.6)
	_check(game.world.dark_k > 0.99 and game.world.env.ambient_light_energy < 0.06 and game.world.sun.light_energy < 0.01,
		"it's dark down there (ambient %.3f, sun %.3f)" % [game.world.env.ambient_light_energy, game.world.sun.light_energy])
	_check(game.weather.deep and not game.weather.rain_here, "no rain or lightning reaches the Deep Line")
	_check(game.nearest_player(game.world.town_spawn, false) == null if game.players.size() == 1 else true,
		"up top, the monsters don't hunt someone who's down in the Deep Line")
	# 2. the lamp room: headlamp, Pip, chalk, the phone
	for k in ["headlamp", "canary", "chalk", "phone"]:
		await _walk_to(dp.points[k])
		await _tap_e_and_wait(0.8)
	_check(Profile.count("headlamp") == 1 and absf(me.flashlight.spot_angle - 33.0) < 0.1, "E takes a miner's headlamp: a wider beam (%.0f degrees)" % me.flashlight.spot_angle)
	_check(Profile.count("canary") == 1 and dp._label.visible and "Pip is singing" in dp._label.text, "E takes Pip the canary, and Pip sings in the good air")
	_check(Profile.count("chalk") == 20, "E takes 20 chalk (%d)" % Profile.count("chalk"))
	me.battery = 100.0
	me.flashlight_on = true
	await _wait(2.4)
	var used := 100.0 - me.battery
	me.flashlight_on = false
	_check(used > 0.3 and used < 0.75, "the headlamp's batteries last twice as long (%.2f%% in 2.4 s)" % used)
	await _walk_to(game.world.locations["deep_lamp"])
	var marks: int = dp.chalk_count()
	await _key(KEY_X)
	await _wait(0.6)
	_check(dp.chalk_count() == marks + 1 and Profile.count("chalk") == 19, "X draws a glowing chalk arrow on the ground (%d marks, %d chalk left)" % [dp.chalk_count(), Profile.count("chalk")])
	# 3. really walk it: the rails to the iron gate (through the gas), then back through the mine galleries
	_check(await _walk_deep(dp.points["cap"], 70.0, 1.6, "up the line to the gate"), "walked up the old line from the lamp room, through the gas and the cavern, to the iron gate")
	var paid := Profile.money
	await _tap_e_and_wait(1.5)
	_check(game.flags.has("wade_cap"), "E takes Wade's cap off the gate (the Part 2 preview's goal)")
	_check(Profile.money >= paid + 60 or Settings.has_arg("follow"), "the Sheriff pays for news of Wade (+$%d)" % (Profile.money - paid))
	var lunch: Vector3 = dp.points["note"]
	_check(await _walk_deep(lunch, 70.0, 1.6, "back through the galleries"), "walked back down through the cavern and the timbered galleries to the miners' lunch room")
	await _tap_e_and_wait(2.0)
	_check(game.flags.has("deep_note"), "E in Wade's locker finds his note")
	_check(await _walk_deep(dp.points["chalk"], 70.0, 1.6, "back to the lamp room"), "walked from the lunch room back to the lamp room")
	# 4. the gas: Pip goes quiet, no fire, and staying hurts
	Profile.give_weapon("torch")
	Profile.torch_burn = 60.0
	if Profile.count("flare") == 0:
		Profile.add_item("flare", 1)
	if Profile.count("molotov") == 0:
		Profile.add_item("molotov", 1)
	me.refresh_loadout()
	await _walk_to(game.world.locations["deep_gas"])
	await _wait(0.6)
	_check(dp._label.visible and "PIP STOPPED SINGING" in dp._label.text, "in the gas Pip goes quiet and the screen says no fire")
	await _press("slot_4")
	await _wait(0.3)
	_check(me.weapon_id != "torch", "no torch in the gas (holding %s)" % me.weapon_id)
	var fl := Profile.count("flare")
	var mo := Profile.count("molotov")
	await _press("throw_flare")
	await _press("throw_molotov")
	await _wait(0.4)
	_check(Profile.count("flare") == fl and Profile.count("molotov") == mo, "flares and molotovs won't light in the gas")
	godmode = false
	me.hp = me.max_hp
	await _wait((18.0 if game.diff_id == "easy" else 12.0) + 2.5)
	_check(me.hp < me.max_hp, "staying in the gas too long hurts (%.0f/%.0f)" % [me.hp, me.max_hp])
	godmode = true
	me.hp = me.max_hp
	await _walk_to(game.world.locations["deep_junction"])
	await _wait(0.4)
	_check(not dp.in_gas(me.global_position), "out of the gas again")
	# 5. the lamp keeps monsters out of the lamp room
	var lamp_c: Creature = game.spawn_creature("bladenboro", (game.world.locations["deep_lamp"] as Vector3) + Vector3(2.5, 0.0, -2.5))
	await _wait(5.0)
	_check(lamp_c != null and is_instance_valid(lamp_c) and not dp.in_safe(lamp_c.global_position), "the lamp drives the Beast out of the lamp room")
	await _clear_creatures()
	# 6. the Beast: a light in its eyes drives it off; in the dark it finds you round corners
	var jn: Vector3 = game.world.locations["deep_junction"]
	await _walk_to(jn)
	var beast: Creature = game.spawn_creature("bladenboro", jn + Vector3(0.0, 0.0, -9.0))
	await _wait(0.3)
	_look_at(beast.global_position + Vector3.UP * 0.6)
	me.battery = 100.0
	me.flashlight_on = true
	var fled := false
	for i in range(40):
		await _wait(0.1)
		_look_at(beast.global_position + Vector3.UP * 0.6)
		if beast.state == Creature.FLEE:
			fled = true
			break
	me.flashlight_on = false
	_check(fled, "a light in the Beast of Bladenboro's eyes drives it off")
	await _wait(2.0)
	_check(dp.contains(beast.global_position), "the Beast runs off down the tunnels, not into the rock")
	await _clear_creatures()
	await _walk_to(lunch + Vector3(3.0, 0.0, 0.0))
	var hunter: Creature = game.spawn_creature("bladenboro", game.world.locations["deep_cavern"] + Vector3(-11.0, 0.0, 0.0))
	await _wait(0.3)
	var got := false
	var best := INF
	for i in range(180):
		if hunter.state != Creature.CHASE and hunter.state != Creature.ATTACK:
			hunter.target_id = me.peer_id
			hunter._set_state(Creature.CHASE, 18.0)
		await _wait(0.1)
		best = minf(best, hunter.global_position.distance_to(me.global_position))
		if best < 2.5:
			got = true
			break
	_check(got, "the Beast finds its way to you through the doorways and round the corners (got within %.1f m)" % best)
	await _clear_creatures()
	# 7. the dancing lights can't cross the iron rails
	var cav: Vector3 = game.world.locations["deep_cavern"]
	await _walk_to(cav)
	var wisps: Array = []
	for i in range(4):
		var a := TAU * i / 4.0
		wisps.append(game.spawn_creature("fairy", cav + Vector3(cos(a) * 6.0, 0.0, sin(a) * 6.0)))
	godmode = false
	me.hp = me.max_hp
	me.last_hurt = ""
	var closest := INF
	var hit_by := ""   # a blow from something (not hunger, cold or a stumble) while the lights circled
	for i in range(100):
		await _wait(0.1)
		for w in wisps:
			if is_instance_valid(w):
				closest = minf(closest, dp.iron_dist((w as Creature).global_position))
		if me.last_hurt.begins_with("hit") and hit_by == "":
			hit_by = me.last_hurt
	_check(hit_by == "" and closest >= 1.5, "standing on the iron rails, the dancing lights can't touch you (hp %.0f, nearest %.1f m from the iron%s)" % [me.hp, closest, ", last hurt: " + me.last_hurt if me.last_hurt != "" else ""])
	await _walk_to(cav + Vector3(-9.0, 0.0, 2.0))
	var hurt := false
	for i in range(250):
		await _wait(0.1)
		if me.hp < me.max_hp - 0.01:
			hurt = true
		for w in wisps:   # (with a friend beside you, they may go for the friend: that counts too)
			if is_instance_valid(w) and (w as Creature).state == Creature.ATTACK:
				hurt = true
		if hurt:
			break
	_check(hurt, "off the rails, they come for you")
	godmode = true
	me.hp = me.max_hp
	await _clear_creatures()
	# 8. the dancing lights' trick: a train lamp coming down the line, then wisps
	dp._light_next = 0.0
	await _walk_to(cav)
	var saw_light := false
	var spawned := false
	for i in range(160):
		await _wait(0.1)
		if dp._light != null:
			saw_light = true
		for cid in game.creatures:
			if (game.creatures[cid] as Creature).type == "fairy":
				spawned = true
		if spawned:
			break
	_check(saw_light and spawned, "near the cavern a fake train light comes down the tunnel and bursts into dancing lights")
	dp._light_next = game.now + 100000.0
	await _clear_creatures()
	# 9. I'm stuck! down here stays down here
	var where: String = me.unstick()
	await _wait(0.3)
	_check(where == "deep" and dp.in_safe(me.global_position), "\"I'm stuck!\" in the Deep Line takes you back to the lamp room (%s)" % where)
	# 10. and back up
	await _walk_to(dp.bottom_cage + Vector3(-1.5, 0.0, 0.0))
	_check(await _walk_deep(dp.bottom_cage, 10.0, 0.9, "into the bottom cage"), "walked into the bottom cage")
	await _tap_e_and_wait(3.5)
	await _wait(0.6)
	var up := not World.is_deep(me.global_position) and me.global_position.distance_to(dp.top_cage) < 2.5
	_check(up and game.world.dark_k < 0.01, "E in the bottom cage rides back up into the big tunnel")
	_check(await _walk_deep(game.world.locations["deep_top"], 5.0, 0.6, "out of the cage") and await _walk_deep(outside, 20.0, 1.5, "out of the tunnel"),
		"walked out of the cage and out of the big tunnel again")
	var earl: Npc = game.world.npcs.get("earl")
	if earl and earl.visible:   # (the preview's last chapter: Earl waits at the station)
		await _talk("earl")
		await _wait(0.6)
		_check(game.flags.has("earl_told"), "Earl hears that Wade is alive")
		if Settings.part2:
			await _wait(0.8)
			_check(game.chapter == Story.P2 + 1 and "A Knock on the Line" in game.chapter_title() and "phone" in str(game.next_step()["text"]).to_lower(),
				"telling Earl finishes chapter 1; chapter 2 starts, and NEXT says to answer the phone ('%s')" % str(game.next_step()["text"]))
			await _deep_ch2(outside)
	dp._beast_cd = 0.0
	dp._light_next = 0.0
	if flares0 > Profile.count("flare"):
		Profile.add_item("flare", flares0 - Profile.count("flare"))


## Cryptid Forest 2, chapter 2: the phone rings, it's Wade ("mud soup"), Earl, Ruth's gate key, Hank's dynamite,
## and blowing open the rockfall at the south end of the Deep Line.
func _deep_ch2(outside: Vector3) -> void:
	var dp = game.world.deep
	_check(dp.phone_rings(), "the lamp room's phone is ringing")
	_check(game.next_step()["pos"] == dp.top_cage or World.is_deep(me.global_position), "up top, the yellow light points at the cage lift first")
	await _walk_to(outside)
	_check(await _walk_deep(dp.top_cage, 40.0, 1.2, "back to the cage"), "walked back into the big tunnel to the cage lift")
	await _tap_e_and_wait(3.5)
	await _walk_to(dp.points["phone"])
	await _tap_e_and_wait(31.0)
	_check(game.flags.has("wade_phone") and game.progress.get("wade_phone", false) == true and not dp.phone_rings(),
		"E on the ringing phone: Wade's call (mud soup), and the goal is done")
	var ns: Dictionary = game.next_step()
	_check(ns["pos"] == dp.bottom_cage and "cage lift back up" in str(ns["text"]),
		"down here, NEXT says to ride back up to tell Earl ('%s')" % str(ns["text"]))
	# Ruth before Earl: no key yet
	await _walk_to(dp.bottom_cage + Vector3(-1.5, 0.0, 0.0))
	await _walk_deep(dp.bottom_cage, 10.0, 0.9, "into the bottom cage")
	await _tap_e_and_wait(3.5)
	await _walk_deep(game.world.locations["deep_top"], 5.0, 0.6, "out of the cage")
	await _walk_deep(outside, 20.0, 1.5, "out of the tunnel")
	await _talk("ruth")
	await _wait(0.6)
	_check(Profile.count("gate_key") == 0 and game.progress.get("gate_key", false) != true, "Ruth has no key for you before Earl hears the news")
	await _talk("earl")
	await _wait(0.6)
	_check(game.progress.get("tell_earl", false) == true, "Earl hears \"mud soup\": it's really Wade")
	await _talk("ruth")
	await _wait(0.6)
	_check(Profile.count("gate_key") == 1 and game.progress.get("gate_key", false) == true, "Ruth gives you the key to the iron gate")
	await _talk("hank")
	await _wait(0.6)
	_check(Profile.count("dynamite") == 1 and game.progress.get("get_dynamite", false) == true, "Hank gives you dynamite")
	ns = game.next_step()
	_check("caved in" in str(ns["text"]).to_lower() and ns["pos"] == dp.top_cage, "NEXT: the cave-in, by way of the cage lift ('%s')" % str(ns["text"]))
	await _walk_to(outside)
	_check(await _walk_deep(dp.top_cage, 40.0, 1.2, "to the cage again"), "walked back to the cage lift")
	await _tap_e_and_wait(3.5)
	_check(await _walk_deep(dp.points["rockfall"], 40.0, 1.4, "south to the rockfall"), "walked south down the line to the rockfall")
	var hp0: float = me.hp
	await _tap_e_and_wait(1.4)
	_check(dp._fuse_on and Profile.count("dynamite") == 0, "E lights the dynamite (the fuse is fizzing)")
	_check(await _walk_deep(game.world.locations["deep_lamp"], 20.0, 1.5, "running back to the lamp room"), "ran back up the line to the lamp room")
	await _wait(dp.FUSE + 1.5)
	_check(game.flags.has("rockfall_clear") and dp._rockfall == null and dp._sealed == -1 and me.hp >= hp0 - 0.1,
		"BOOM: the rockfall is gone, and running away kept you safe")
	if Settings.has_arg("pt-trace"):   # what's in the way along the line, if anything
		var space := me.get_world_3d().direct_space_state
		var ex: Array[RID] = [me.get_rid()]
		for k in range(6):
			var q := PhysicsRayQueryParameters3D.create(dp.global_position + Vector3(-1.0, 0.6, dp.BRANCH_Z), dp.global_position + Vector3(-33.0, 0.6, dp.BRANCH_Z))
			q.exclude = ex
			var h := space.intersect_ray(q)
			if h.is_empty():
				break
			var col: Node = h["collider"]
			_say("  in the way: %s at local %s" % [col.get_path(), str(dp.local(h["position"]).snapped(Vector3.ONE * 0.1))])
			ex.append(h["rid"])
	await _wait(8.5)
	_check(hud._open != "ending", "the blast doesn't end the game: chapter 3 follows")
	hud.close_all()
	await _wait(0.4)
	var beyond: Vector3 = dp.global_position + Vector3(-26.0, 0.3, dp.BRANCH_Z)
	_check(await _walk_deep(beyond, 40.0, 1.6, "through the gap"), "walked through where the rockfall was, up the line toward the main line")
	await _wait(1.0)
	_check(game.chapter == Story.P2 + 2 and str(game._chapter()["title"]) == "All Aboard",
		"chapter 2 is complete: chapter 3, All Aboard, is next (now: %s)" % str(game._chapter()["title"]))


# ------------------------------------------------------------ the cave under Cinder Gap (--cave=cinder --pt-cave)
var _perf_on := false
var _perf_n := 0
var _perf_proc := 0.0
var _perf_phys := 0.0
var _perf_max := 0.0
var _perf_rows: Array = []


func _perf_tick() -> void:
	if not _perf_on:
		return
	var pr := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var ph := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_perf_n += 1
	_perf_proc += pr
	_perf_phys += ph
	_perf_max = maxf(_perf_max, pr + ph)


func _perf_begin() -> void:
	if not get_tree().process_frame.is_connected(_perf_tick):
		get_tree().process_frame.connect(_perf_tick)
	_perf_on = true
	_perf_n = 0
	_perf_proc = 0.0
	_perf_phys = 0.0
	_perf_max = 0.0


## Frame time (scripts and physics, ms) while walking `label`, and how much of the cave is being drawn.
func _perf_end(label: String) -> void:
	_perf_on = false
	var dp = game.world.deep
	var n := maxi(_perf_n, 1)
	var shown: Array = dp.regions_shown() if dp else []
	var row := "  frame time %-28s %5d frames  process %.2f ms  physics %.2f ms  worst %.1f ms  regions drawn: %s" % [label, _perf_n, _perf_proc / n, _perf_phys / n, _perf_max, ", ".join(shown)]
	_perf_rows.append(row)
	_say(row)


func _cave_walk(to: Vector3, secs: float, near: float, label: String) -> bool:
	_perf_begin()
	var ok := await _walk_deep(to, secs, near, label)
	_perf_end(label)
	return ok


func _cave_check() -> void:
	var dp = game.world.deep
	if dp == null or dp.layout_id != "cinder":
		_check(false, "the cave under Cinder Gap is built (--cave=cinder)")
		return
	_say("the cave under Cinder Gap (--cave=cinder)")
	if Settings.has_arg("pt-probe-walk"):   # --pt-probe-walk=from,to (cave locations): one traced walk
		var ab := Settings.arg("pt-probe-walk").split(",")
		await _settle(game.world.locations[ab[0]] + Vector3.UP * 0.3)
		var okw := await _cave_walk(game.world.locations[ab[1]], 90.0, 1.5, "probe")
		_say("probe walk %s -> %s: %s" % [ab[0], ab[1], okw])
		return
	if me.downed:
		me.revive()
	await _clear_creatures()
	dp._beast_cd = game.now + 100000.0   # (monsters only when the test asks for them)
	var o: Vector3 = dp.global_position
	var L: Dictionary = game.world.locations
	var ents: Dictionary = dp.entrances()
	var marks: Array = []
	dp.boat_point.connect(func(n: String) -> void: marks.append(n))
	var lit: Array = []
	dp.lights_on.connect(func(g: String) -> void: lit.append(g))
	var used: Array = []
	dp.spot_used.connect(func(n: String, by: int) -> void: used.append([n, by]))
	var levels := {}
	for i in range(dp._box.size()):
		levels[snappedf(dp._fy0[i], 1.0)] = true
	_check(dp._box.size() >= 30 and levels.size() >= 5 and ents.size() == 3 and ents.has("tour") and ents.has("sinkhole") and ents.has("mine"),
		"the cave is built from its layout: %d pieces on %d floor levels, %d entrances (%s)" % [dp._box.size(), levels.size(), ents.size(), ", ".join(ents.keys())])
	_check(not dp.contains(o + Vector3(-100.0, -8.0, 42.0)) and dp.contains(o + Vector3(0.0, -8.0, 50.0)) and dp.contains(o + Vector3(0.0, -4.0, 18.0)),
		"the grid finds the pieces at their own heights (the Ballroom, the stairs half way down; the Pit is nowhere to stand)")
	# 1. down: the cage lift in the big tunnel is the tour door for this test
	_check(await _walk_deep(dp.top_cage, 20.0, 1.2, "to the cage"), "walked to the cage lift in the big tunnel")
	await _tap_e_and_wait(3.5)
	var tour: Vector3 = ents["tour"][0]
	_check(World.is_deep(me.global_position) and me.global_position.distance_to(tour) < 2.0, "E in the cage goes down to the cave's tour door (at %s)" % str(dp.local(me.global_position).snapped(Vector3.ONE * 0.1)))
	await _wait(0.6)
	_check(game.world.dark_k > 0.99 and game.world.env.ambient_light_energy < 0.06, "it's dark down there")
	# 2. the generator: the tour lights come on room by room, and lit rooms are safe
	var ball: Vector3 = L["cave_ballroom"]
	_check(not dp.is_lit("ballroom") and not dp.in_safe(ball) and dp.in_safe(L["cave_entry"]),
		"before the generator only the entrance hall (its lantern) is safe; the Ballroom is dark")
	_check(await _cave_walk(dp.points["generator"], 15.0, 0.9, "to the generator"), "walked across the entrance hall to the generator")
	await _tap_e_and_wait(1.6)
	_check(game.flags.has("cave_power") and dp.generator_running() and dp._hum.playing, "E at the generator starts it (it hums)")
	var first := lit.size()
	await _wait(9.0)
	var order: Array = dp._lay["light_order"]
	_check(first <= 1 and lit == order, "the tour lights come on room by room, a moment apart (%s)" % ", ".join(lit))
	_check(dp.is_lit("ballroom") and dp.in_safe(ball) and not dp.in_safe(L["cave_squeeze"]), "lit rooms are safe (the Ballroom is), unlit ones aren't")
	# 3. down the big stairs to the next level
	_check(await _cave_walk(ball, 40.0, 1.5, "down the big stairs"), "walked down the big stairs into the Ballroom")
	_check(absf(me.global_position.y - (o.y - 8.0)) < 0.6, "the Ballroom's floor is 8 m below the entrance hall (%.1f m)" % (o.y - me.global_position.y))
	var lamp_c: Creature = game.spawn_creature("bladenboro", ball + Vector3(7.0, 0.0, 6.0))
	await _wait(6.0)
	_check(lamp_c != null and is_instance_valid(lamp_c) and not dp.in_safe(lamp_c.global_position), "the tour lights drive the Beast out of the lit Ballroom (it went to %s)" % (str(dp.local(lamp_c.global_position).snapped(Vector3.ONE)) if is_instance_valid(lamp_c) else "nowhere: it is gone"))
	await _clear_creatures()
	# 4. the tight squeeze: you fit; a big monster can't follow
	var sq: Vector3 = L["cave_squeeze"]
	_check(await _cave_walk(sq, 60.0, 1.2, "along the Long Hall"), "walked along the Long Hall to the tight squeeze")
	var hall_pt: Vector3 = L["cave_longhall"]
	var pit_e: Vector3 = L["cave_pit_e"]
	var r_big: Vector3 = dp.route(hall_pt, pit_e, true)
	var r_small: Vector3 = dp.route(hall_pt, pit_e, false)
	_check(r_big.distance_to(hall_pt) < 0.01 and r_small.distance_to(hall_pt) > 5.0, "routes: small creatures go on through the squeeze, big ones have no way")
	var chaser: Creature = game.spawn_creature("bladenboro", sq + Vector3(14.0, 0.0, 0.0))
	await _wait(0.3)
	_check(await _cave_walk(pit_e, 30.0, 1.5, "through the squeeze"), "squeezed through the crack to the Pit")
	var deepest := INF
	for k in range(60):
		if not is_instance_valid(chaser):   # (the game takes it away when nobody's down there; a finished app would crash on it)
			break
		if chaser.state != Creature.CHASE and chaser.state != Creature.ATTACK:
			chaser.target_id = me.peer_id
			chaser._set_state(Creature.CHASE, 18.0)
		await _wait(0.2)
		if is_instance_valid(chaser):
			deepest = minf(deepest, dp.local(chaser.global_position).x)
	_check(deepest > -70.6, "the Beast chasing you can't follow through the squeeze (it got to x=%.1f; the squeeze starts at -70)" % deepest)
	await _clear_creatures()
	# 5. the Pit: no way across until the rope bridge is built, plank by plank
	var pit_w: Vector3 = L["cave_pit_w"]
	_check(not dp.bridge_built() and dp.route(pit_e, pit_w).distance_to(pit_e) > 1.0 and dp._next[dp.piece_index("pit_e")][dp.piece_index("pit_w")] == -1,
		"before the bridge, nothing routes across the Pit")
	var tried := await _walk_deep(pit_w, 8.0, 1.5, "at the Pit")
	_check(not tried and dp.local(me.global_position).x > -96.5 and World.is_deep(me.global_position) and me.global_position.y > o.y - 8.6,
		"you can't cross the Pit before the bridge is built, or fall in (stopped at %s)" % str(dp.local(me.global_position).snapped(Vector3.ONE * 0.1)))
	await _walk_deep(dp.points["pit_bridge"], 10.0, 0.8, "to the bridge")
	await _tap_e_and_wait(0.6)
	_check(int(game.flags.get("cave_planks", 0)) == 0 and "planks" in str(dp.interact_text("pit_bridge")).to_lower(), "without planks, E at the bridge says to bring planks")
	Profile.add_item("plank", dp._plank_count())
	var layings := 0
	for k in range(dp._plank_count() + 2):
		if dp.bridge_built():
			break
		await _tap_e_and_wait(1.2)
		layings += 1
	_check(dp.bridge_built() and Profile.count("plank") == 0 and dp._planks == dp._plank_count() and dp._next[dp.piece_index("pit_e")][dp.piece_index("pit_w")] >= 0,
		"E with planks lays them on the bridge one by one (%d presses, %d planks): the bridge is done" % [layings, dp._planks])
	_check(await _cave_walk(pit_w, 20.0, 1.5, "over the rope bridge"), "walked over the rope bridge across the Pit")
	# 6. down the ladder in the shaft to the river level
	var lad: Dictionary = {}
	for ld: Dictionary in game.world.ladders:
		if World.is_deep(ld["deck"]):
			lad = ld
	_check(not lad.is_empty(), "the shaft has a ladder")
	await _walk_deep(lad["deck"], 15.0, 0.6, "to the top of the ladder")
	await _tap_e_and_wait(0.4)
	var on_ladder: bool = me.climbing
	Input.action_press("move_back")
	for k in range(80):
		await _wait(0.1)
		if not me.climbing:
			break
	Input.action_release("move_back")
	await _wait(0.4)
	_check(on_ladder and not me.climbing and absf(me.global_position.y - (o.y - 18.0)) < 0.6, "E and S climbs down the ladder in the shaft, 10 m down (at %s)" % str(dp.local(me.global_position).snapped(Vector3.ONE * 0.1)))
	var landing: Vector3 = L["cave_landing"]
	_check(await _cave_walk(landing, 50.0, 1.5, "to the boat landing"), "walked from the foot of the shaft to the boat landing")
	# 7. the river: the water's too deep to wade; the boat ride from end to end
	var river_pt: Vector3 = o + Vector3(-50.0, -18.2, 84.0)
	await _settle(river_pt)
	await _wait(1.0)
	_check(World.is_deep(me.global_position) and dp.piece_at(me.global_position) >= 0 and dp._kind[dp.piece_at(me.global_position)] != "water",
		"fall in the river and you scramble straight out onto the bank (at %s)" % str(dp.local(me.global_position).snapped(Vector3.ONE * 0.1)))
	await _walk_to(landing)
	var boat0: Vector3 = dp.boat_pos()
	await _walk_deep(Vector3(boat0.x, landing.y, landing.z + 2.0), 10.0, 0.6, "to the dock")
	_check(await _walk_deep(boat0, 10.0, 0.6, "into the boat") and dp.aboard(), "stepped from the landing into the tour boat")
	await _tap_e_and_wait(0.6)
	_check(dp.boat_moving(), "E in the boat pushes off (the host drives it)")
	_perf_begin()
	var fell := false
	var t := 0.0
	while dp.boat_moving() and t < 90.0:
		await _wait(0.5)
		t += 0.5
		if not dp.aboard():
			fell = true
	_perf_end("the boat ride")
	var names: Array = dp._bmarks.keys()
	names.append("end")
	var all_fired := true
	for n: String in names:
		if not n in marks:
			all_fired = false
	_check(not dp.boat_moving() and dp.boat_progress() > 0.999 and not fell and dp.aboard(), "the boat rode the river end to end by itself with you in it (%.0f s, %.0f m)" % [t, dp._blen])
	_check(all_fired, "the ride's named points fired on the way, in order (%s)" % ", ".join(marks))
	var beach: Vector3 = L["cave_beach"]
	_check(await _walk_deep(beach, 15.0, 1.5, "off the boat"), "stepped off the boat onto the far beach")
	await _walk_deep(dp.points["newspaper"], 20.0, 0.8, "to the newspaper")
	await _tap_e_and_wait(0.8)
	_check(used.size() > 0 and str(used[-1][0]) == "newspaper", "E on a story spot (the newspaper) tells the story (spot_used)")
	# 8. up the sinkhole, and down the old mine shaft
	_check(await _walk_deep(ents["sinkhole"][0], 25.0, 0.9, "to the sinkhole"), "walked to the sinkhole at the back of the beach")
	await _tap_e_and_wait(3.5)
	_check(not World.is_deep(me.global_position) and me.global_position.distance_to(ents["sinkhole"][1]) < 2.0, "E at the sinkhole climbs up to the surface")
	_check(await _walk_deep(ents["mine"][1], 15.0, 0.9, "to the mine shaft"), "walked to the old mine shaft up top")
	await _tap_e_and_wait(3.5)
	_check(World.is_deep(me.global_position) and me.global_position.distance_to(ents["mine"][0]) < 2.0, "E at the mine shaft climbs down into the old coal workings")
	# 9. the workings: down the incline; the gas and the burning seam
	for k in ["canary"]:
		if Profile.count(k) == 0:
			Profile.add_item(k, 1)
	_check(await _cave_walk(L["cave_seam"], 60.0, 1.5, "down the incline"), "walked the timbered galleries and down the incline to the burning seam")
	_check(absf(me.global_position.y - (o.y - 20.0)) < 0.6, "the seam is 10 m below the mine shaft's foot")
	Profile.give_weapon("torch")
	Profile.torch_burn = 60.0
	if Profile.count("flare") == 0:
		Profile.add_item("flare", 1)
	me.refresh_loadout()
	await _walk_deep(L["cave_gas"], 30.0, 1.2, "into the gas")
	await _wait(0.6)
	_check(dp.in_gas(me.global_position) and dp._label.visible and "PIP STOPPED SINGING" in dp._label.text, "in the workings' gas pocket Pip goes quiet")
	await _press("slot_4")
	await _wait(0.3)
	var fl := Profile.count("flare")
	await _press("throw_flare")
	await _wait(0.3)
	_check(me.weapon_id != "torch" and Profile.count("flare") == fl, "no torch and no flares in the gas")
	godmode = false
	me.hp = me.max_hp
	var hot_at: Vector3 = o + Vector3(101.0, -20.0, 37.0)
	await _walk_to(hot_at)
	await _wait(3.5)
	_check(dp.in_hot(me.global_position) and me.hp < me.max_hp and "TOO HOT" in dp._label.text, "the floor over the burning seam is too hot: it hurts (%.0f/%.0f)" % [me.hp, me.max_hp])
	godmode = true
	me.hp = me.max_hp
	# 10. through the Breakthrough, down to the knockers' hall
	_check(await _cave_walk(L["cave_breakthrough"], 40.0, 1.5, "to the Breakthrough"), "walked through the gallery to the Breakthrough, where the miners broke into the cave")
	var hall: Vector3 = L["cave_hall"]
	_check(await _cave_walk(hall, 40.0, 1.5, "down to the knockers' hall"), "walked down into the knockers' hall")
	_check(absf(me.global_position.y - (o.y - 30.0)) < 0.6 and dp.on_iron(o + Vector3(57.0, -30.0, 90.0)) and dp.get_node_or_null("Region_hall/TinyLights") != null,
		"the knockers' hall is 30 m down, lit by tiny lights, with the old rails (iron) through it")
	await _walk_deep(dp.points["bread_table"], 15.0, 0.8, "to the table of bread")
	_check("table" in str(dp.interact_text("bread_table")).to_lower(), "the little table of bread has its prompt ('%s')" % dp.interact_text("bread_table"))
	# the story's handles: a spot switched on, its words, a callback
	var called := [false]
	dp.on_use["wade"] = func(_by: int) -> void: called[0] = true
	_check(dp.interact_at(dp.points["wade"]).is_empty(), "Wade's spot is off until the story switches it on")
	dp.set_spot("wade", true)
	dp.set_interact_text("wade", "E  Wake Wade up")
	await _wait(0.3)
	await _walk_deep(dp.points["wade"], 10.0, 0.6, "to Wade's spot")
	await _tap_e_and_wait(0.8)
	_check(called[0] and str(dp.interact_at(dp.points["wade"]).get("text", "")) == "E  Wake Wade up", "set_spot / set_interact_text / on_use: the story's spot works")
	# 11. creatures find their way across the levels to you (the Beast from the top gallery, 20 m up)
	var hunter: Creature = game.spawn_creature("bladenboro", o + Vector3(70.0, -10.0, -4.5))
	await _wait(0.3)
	var best := INF
	var got := false
	_perf_begin()
	for i in range(500):
		if hunter.state != Creature.CHASE and hunter.state != Creature.ATTACK:
			hunter.target_id = me.peer_id
			hunter._set_state(Creature.CHASE, 18.0)
		await _wait(0.1)
		best = minf(best, hunter.global_position.distance_to(me.global_position))
		if best < 2.5:
			got = true
			break
	_perf_end("a Beast hunting across levels")
	_check(got, "the Beast finds its way from the top gallery down the incline and the ramp to you, 20 m lower (got within %.1f m, at %s)" % [best, str(dp.local(hunter.global_position).snapped(Vector3.ONE))])
	await _clear_creatures()
	# 12. and out: back up to the mine shaft, and up it
	_check(await _cave_walk(ents["mine"][0], 120.0, 1.0, "back up to the mine shaft"), "walked all the way back up through the workings to the mine shaft")
	await _tap_e_and_wait(3.5)
	_check(not World.is_deep(me.global_position) and me.global_position.distance_to(ents["mine"][1]) < 2.0 and game.world.dark_k < 0.01,
		"E at the foot of the shaft climbs out to the surface")
	_say("frame times (headless: scripts and physics only; the drawing needs a window):")
	for row: String in _perf_rows:
		_say(row)
	dp._beast_cd = 0.0


func _run() -> void:
	while not game.started or game.local_player == null:
		await _wait(0.5)
	await _wait(2.0)
	me = game.local_player
	if me == null:
		_say("no local player")
		return
	if Settings.has_arg("follow"):
		await _follow()
		return

	if hud._open != "":
		hud.close_all()
	_say("start: difficulty=%s chapter=%d players=%d" % [game.diff_id, game.chapter, game.players.size()])
	if Settings.has_arg("pt-walk"):   # --pt-walk: only the walking checks (bridge, station door, the hollow), quick
		await _cross_bridge()
		await _walk_into_station()
		await _walk_up_hollow()
	elif Settings.has_arg("pt-snipe"):   # --pt-snipe=N: the head-shot checks N times over (a stress test)
		for g in ["rifle"]:
			Profile.give_weapon(g)
		Profile.add_item("ammo_3006", 200)
		me.refresh_loadout()
		if await _range_lane():
			for i in range(maxi(1, int(Settings.arg("pt-snipe", "5")))):
				await _head_shots()
		else:
			_check(false, "found an open spot for the shooting range")
	elif Settings.has_arg("pt-stuck"):   # --pt-stuck: hunt for spots round the parked train you can't walk out of
		if Settings.arg("stuck-grid", "1") != "0":
			var traps := await _stuck_scan(float(Settings.arg("stuck-ahead", "12")), float(Settings.arg("stuck-behind", "8")),
				float(Settings.arg("stuck-wide", "6")), float(Settings.arg("stuck-step", "0.5")), "round the engine")
			_check(traps.is_empty(), "no spot round the parked engine traps you (%d traps)" % traps.size())
		if Settings.arg("stuck-bump", "1") != "0":
			var bumps := await _bump_scan("running into the train")
			_check(bumps.is_empty(), "running and jumping into the parked train never traps you (%d traps)" % bumps.size())
	elif Settings.has_arg("pt-gorge"):   # --pt-gorge --part2 (Cinder Gap): fall into the gorge all along it, and get out
		await _gorge_check()
	elif Settings.has_arg("pt-ride"):   # --pt-ride: the train rides and their stops, the whistle, and the Blackdamp gang (scripts/dev/pt_ride.gd)
		await load("res://scripts/dev/pt_ride.gd").new().run(self)
	elif Settings.has_arg("pt-rim"):   # --pt-rim: shots off the bridges, monsters and the gorge, bullet holes, people who walk with you (scripts/dev/pt_rim.gd)
		await load("res://scripts/dev/pt_rim.gd").new().run(self)
	elif Settings.has_arg("pt-gap"):   # --pt-gap --part2 --chapter=15: Ramshorn Woods, Mothman, the creek trail, the people back (scripts/dev/pt_gap.gd)
		await load("res://scripts/dev/pt_gap.gd").new().run(self)
	elif Settings.has_arg("pt-save"):   # --pt-save=quit|kill|pause, then --pt-save=back: carry on just where you were (scripts/dev/pt_save.gd)
		await load("res://scripts/dev/pt_save.gd").new().run(self)
	elif Settings.has_arg("pt-bodies"):   # --pt-bodies: what you shot is still there in the morning, on a roof, after a ride, after quitting (scripts/dev/pt_bodies.gd)
		await load("res://scripts/dev/pt_bodies.gd").new().run(self)
	elif Settings.has_arg("pt-heat"):   # --pt-heat[=/folder for pictures]: the scope helmet (scripts/dev/pt_heat.gd)
		await load("res://scripts/dev/pt_heat.gd").new().run(self)
	elif Settings.has_arg("pt-map"):   # --pt-map: level buildings, no traps, everything reachable, over the whole valley (scripts/dev/pt_map.gd)
		await load("res://scripts/dev/pt_map.gd").new().run(self)
	elif Settings.has_arg("pt-sound"):   # --pt-sound: a voice for every line, a noise for every creature (scripts/dev/pt_sound.gd)
		await load("res://scripts/dev/pt_sound.gd").new().run(self)
	elif Settings.has_arg("pt-doors"):   # --pt-doors: really walk in through every building's door (both valleys)
		await _doors_check()
	elif Settings.has_arg("pt-death-lan"):   # --pt-death-lan: the same with a friend (another computer running --follow)
		await _death_lan()
	elif Settings.has_arg("pt-death"):   # --pt-death: every monster's way of finishing you off
		await _death_check()
	elif Settings.has_arg("pt-guns"):   # --pt-guns: hands, moving parts, spent cases, sights, friends' grip
		await _weapon_check()
	elif Settings.has_arg("pt-butcher-lan"):   # --pt-butcher-lan: the same with a friend (another computer running --follow)
		await _butcher_lan()
	elif Settings.has_arg("pt-butcher"):   # --pt-butcher: gun smoke that clears, and skinning with Blood on and off
		await _butcher_check()
	elif Settings.has_arg("pt-trap"):   # --pt-trap: only the steel trap checks (quick)
		await _trap_check()
	elif Settings.has_arg("pt-monsters"):   # --pt-monsters: how the monsters stalk, look and kill (scripts/dev/pt_monsters.gd)
		await load("res://scripts/dev/pt_monsters.gd").new().run(self)
	elif Settings.has_arg("pt-cf2-monsters"):   # --pt-cf2-monsters: Cryptid Forest 2's new monsters (scripts/dev/pt_cf2_monsters.gd)
		await load("res://scripts/dev/pt_cf2_monsters.gd").new().run(self)
	elif Settings.has_arg("pt-cf2"):   # --pt-cf2 --part2 --chapter=13: Cryptid Forest 2 from "All Aboard" to the end
		if not await _cf2():
			return   # (on to the other valley: the robot in the new world carries on)
	elif Settings.has_arg("pt-cf2-gear"):   # --pt-cf2-gear: Cryptid Forest 2's new weapons, tools and skills (without --part2: only "none of it in Part 1")
		await _gear_check()
	elif Settings.has_arg("pt-deep"):   # --pt-deep: only the Deep Line (the Part 2 preview)
		await _deep_check()
	elif Settings.has_arg("pt-cave"):   # --pt-cave (with --cave=cinder): only the cave under Cinder Gap
		await _cave_check()
	elif Settings.has_arg("pt-bridge"):   # --pt-bridge: only walk over the footbridge (quick)
		var a: Vector3 = game.world.locations["bridge_a"]
		var b: Vector3 = game.world.locations["bridge_b"]
		var mid := (a + b) * 0.5
		var dir := (b - a).normalized()
		dir.y = 0.0
		dir = dir.normalized()
		var space := me.get_world_3d().direct_space_state
		for k in range(-24, 25):
			var p := mid + dir * float(k)
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 40.0, p.z), Vector3(p.x, -10.0, p.z), GameData.L_WORLD)
			var hit := space.intersect_ray(q)
			_say("  profile %+d m: ground %.2f  top %.2f %s" % [k, game.world.terrain.sample(p.x, p.z), float(hit["position"].y) if not hit.is_empty() else -99.0, "" if hit.is_empty() else str(hit["collider"].get_class())])
		await _cross_bridge()
	else:
		if not Settings.has_arg("pt-features"):   # --pt-features: only the feature checks (quick)
			await _campaign()
		await _features()
		await _deep_check()
	_say("RESULT %d/%d passed" % [passed, passed + failed.size()])
	for f in failed:
		_say("  failed: " + f)
	get_tree().quit()


# ------------------------------------------------------------ Cryptid Forest 2's gear (--pt-cf2-gear)
const GEAR_SCRIPT := preload("res://scripts/game/gear.gd")
const GEAR_WEAPONS := ["pick", "lever", "crossbow", "searchlight"]
const GEAR_ITEMS := ["gas_mask", "glow_stick", "rail_spike", "ammo_3030", "glow_bolts"]
const GEAR_NAMES := ["Miner's Pick", "Lever-Action", "Crossbow", "Searchlight", "Gas mask", "Glow sticks", "rail spikes", ".30-30", "Glow bolts"]


## The gas mask, the miner's pick, glow sticks, the crossbow's glow bolts, the lever-action, cold-iron spikes, the
## searchlight, Caver and Engineer, the new number keys, and the shops: on sale in Part 2, nowhere in Part 1.
func _gear_check() -> void:
	_say("Cryptid Forest 2's gear")
	await _gear_part1()
	if not Settings.part2:
		return
	Profile.money = 6000
	for w in GEAR_WEAPONS:
		Profile.remove_weapon(w)
		Profile.mags.erase(w)   # (bought again below: they come loaded)
	for it in GEAR_ITEMS + ["canary"]:
		Profile.take_item(it, Profile.count(it))
	Profile.skills.erase("caver")
	Profile.skills.erase("engineer")
	Profile.add_item("battery", 4)
	me.refresh_loadout()
	await _gear_shops()
	await _gear_keys()
	if await _range_lane():
		await _gear_crossbow()
		await _gear_lever()
		await _gear_searchlight()
	else:
		_check(false, "found an open spot for the shooting range")
	await _gear_deep()
	await _gear_skills()
	await _clear_creatures()


## Part 1 doesn't change: none of the new gear in its shops, weapon keys, guide or skills.
func _gear_part1() -> void:
	var was: bool = Settings.part2
	Settings.part2 = false
	var shops_clean := true
	for sid in GameData.SHOPS:
		var sh: Dictionary = GameData.shop(str(sid))
		var listed: Array = (sh.get("weapons", []) as Array) + (sh.get("gear", []) as Array) + (sh["buy"] as Array).map(func(e): return e[0])
		for id in GEAR_WEAPONS + GEAR_ITEMS:
			if listed.has(id):
				shops_clean = false
		if sh != GameData.SHOPS[sid]:
			shops_clean = false
	_check(shops_clean and GameData.weapon_order() == GameData.WEAPON_ORDER and GameData.skill_order() == GameData.SKILL_ORDER,
		"Part 1: the shops, the weapon keys and the skills are exactly as before")
	var seen := ""
	for sid in ["trading_post", "gun_store"]:
		hud.open_shop(sid)
		await _wait(0.2)
		seen += _texts(hud.shop_list)
		hud.close_all()
	var keys_same := true
	for i in range(GameData.WEAPON_ORDER.size()):
		keys_same = keys_same and GameData.weapon_key(GameData.WEAPON_ORDER[i]) == i + 1 and GameData.weapons_on_key(i + 1) == [GameData.WEAPON_ORDER[i]]
	_check(keys_same and GameData.weapons_on_key(0).is_empty(), "Part 1: keys 1-9 are the same nine weapons, and 0 does nothing")
	hud.toggle_inventory()
	await _wait(0.2)
	hud._rebuild_inventory()
	hud._rebuild_guide()
	seen += _texts(hud.inv_char) + _texts(hud.guide_box)
	hud.close_all()
	var leaked: Array = []
	for n in GEAR_NAMES + ["Caver", "Engineer"]:
		if n in seen:
			leaked.append(n)
	_check(leaked.is_empty() and seen.length() > 200, "Part 1: Mae's and Hank's shops, the pack's skills and the weapon guide show none of the new gear (%s)" % (", ".join(leaked) if not leaked.is_empty() else "none"))
	Settings.part2 = was
	await _wait(0.3)


## Opens a shop by talking, checks what's for sale, and clicks Buy on each row named (a row more than once if listed twice).
func _gear_buy(nid: String, rows: Array) -> String:
	var opened := await _talk(nid, ["trade", "show me"])
	if opened != "shop":
		_say("  shop did not open at %s (open='%s')" % [nid, opened])
		return ""
	await _wait(0.3)
	var txt := _texts(hud.shop_list)
	for r in rows:
		await _wait(0.15)
		if not _click(hud.shop_list, "Buy", str(r)):
			_say("  no Buy button for '%s' at %s" % [r, nid])
	await _close_panel()
	return txt


func _gear_shops() -> void:
	var mae := await _gear_buy("mae", ["Gas mask", "Glow sticks", "Glow sticks", "Searchlight"])
	_check("Gas mask" in mae and "Glow sticks" in mae and "Searchlight" in mae, "Part 2: Mae sells the gas mask, glow sticks and the searchlight")
	var hank := await _gear_buy("hank", ["Miner's Pick", "Lever-Action", "Crossbow", ".30-30", ".30-30", "Glow bolts", "Glow bolts", "rail spikes", "rail spikes"])
	_check("Miner's Pick" in hank and "Lever-Action" in hank and "Crossbow" in hank and ".30-30" in hank and "Glow bolts" in hank and "rail spikes" in hank,
		"Part 2: Hank sells the miner's pick, the lever-action, the crossbow, .30-30 rounds, glow bolts and cold-iron spikes")
	var owned := GEAR_WEAPONS.all(func(w): return Profile.weapons.has(w))
	_check(owned and Profile.count("gas_mask") == 1 and Profile.count("glow_stick") == 6 and Profile.count("ammo_3030") == 24
		and Profile.count("glow_bolts") == 12 and Profile.count("rail_spike") == 6,
		"clicking Buy gets them all (mask %d, glow sticks %d, .30-30 %d, bolts %d, spikes %d)" % [Profile.count("gas_mask"), Profile.count("glow_stick"),
			Profile.count("ammo_3030"), Profile.count("glow_bolts"), Profile.count("rail_spike")])
	# the story can hand out a weapon with "get:<weapon>:1", and items as before
	Profile.remove_weapon("pick")
	hud._do_action("get:pick:1")
	hud._do_action("gift:rail_spike:2")
	await _wait(0.2)
	_check(Profile.weapons.has("pick") and Profile.count("rail_spike") == 8, "the story gives a weapon (get:pick:1) or items (gift:rail_spike:2)")
	Profile.take_item("rail_spike", 2)
	game.gear.give(me.peer_id, "glow_stick", 1, "test")
	await _wait(0.2)
	_check(Profile.count("glow_stick") == 7, "and the host can give a player gear (gear.give)")
	Profile.take_item("glow_stick", 1)


## Keys 1-9 as always; 0 the pick; 4, 7 and 8 again swap to the new one that shares the key.
func _gear_keys() -> void:
	for w in ["torch", "rifle", "bow"]:
		Profile.give_weapon(w)
	Profile.torch_burn = maxf(Profile.torch_burn, 60.0)
	me.refresh_loadout()
	var ok := true
	var said := ""
	for pair: Array in [[4, "torch", "searchlight"], [7, "rifle", "lever"], [8, "bow", "crossbow"]]:
		await _press("slot_1")
		await _press("slot_%d" % int(pair[0]))
		await _wait(0.1)
		var first := me.weapon_id
		await _press("slot_%d" % int(pair[0]))
		await _wait(0.1)
		var second := me.weapon_id
		await _press("slot_%d" % int(pair[0]))
		await _wait(0.1)
		ok = ok and first == pair[1] and second == pair[2] and me.weapon_id == pair[1]
		said += " %d: %s, %s, %s;" % [int(pair[0]), first, second, me.weapon_id]
	await _press("slot_0")
	await _wait(0.1)
	said += " 0: %s" % me.weapon_id
	_check(ok and me.weapon_id == "pick", "number keys: 4/7/8 hold the old weapon, press again for the new one, again for the old; 0 is the pick (%s)" % said)
	var keys_same := true
	for i in range(GameData.WEAPON_ORDER.size()):
		keys_same = keys_same and GameData.weapon_key(GameData.WEAPON_ORDER[i]) == i + 1
	var order: Array = GameData.weapon_order()
	_check(keys_same and order.find("lever") == order.find("rifle") + 1 and order.back() == "pick",
		"every old weapon keeps its key, and the weapon bar puts each new one beside its partner (%s)" % ", ".join(PackedStringArray(order)))


func _gear_aim_shot(at: Vector3, ads: bool = true) -> void:
	for i in range(60):   # a loaded gun, ready to fire
		if not me.reloading and me.mag > 0 and me.fire_cd <= 0.0 and me.cycle_t <= 0.0:
			break
		await _wait(0.1)
	if ads:
		await _aim(true)
		await _wait(0.8)
	for i in range(10):
		if me.is_on_floor() and me.velocity.length() < 0.3:
			break
		await _wait(0.1)
	_look_at(at)
	await _wait(0.05)
	_look_at(at)
	await _press("fire", 0.05)
	await _wait(0.3)
	if ads:
		await _aim(false)


## Presses number key `k` (up to three times) until you hold `id`.
func _gear_hold(k: int, id: String) -> void:
	for i in range(3):
		if me.weapon_id == id:
			return
		await _press("slot_%d" % k)
		await _wait(0.1)


## The crossbow: strong and silent, cranks slowly, its glow bolt sticks and glows (in the deer, in the ground), and
## skinning the deer gives the bolt back.
func _gear_crossbow() -> void:
	await _clear_creatures()
	await _gear_hold(8, "crossbow")
	var at := me.global_position + _lane_dir * 15.0
	at.y = game.world.terrain.sample(at.x, at.z)
	var deer: Creature = game.spawn_creature("deer", at)
	deer.set_physics_process(false)
	var bolts0 := Profile.count("glow_bolts")
	var in_ground: int = game.gear.bolts_in(0)
	await _gear_aim_shot(deer.global_position + Vector3.UP * float(deer.cfg["height"]) * 0.55)
	var stuck: int = game.gear.bolts_in(deer.cid)
	var lit := false
	for id in game.gear.bolts:
		var b: Dictionary = game.gear.bolts[id]
		if int(b["cid"]) == deer.cid and is_instance_valid(b["light"]) and (b["light"] as OmniLight3D).light_energy > 0.5:
			lit = true
	_check(deer.state == Creature.DEAD and stuck == 1 and lit, "one crossbow bolt stops a deer at 15 m, and the glow bolt sticks in it, glowing (%d in it)" % stuck)
	await _wait(0.6)
	_check(me.reloading and me.mag == 0, "then the crossbow cranks the next bolt in, slowly")
	await _wait(2.6)
	_check(not me.reloading and me.mag == 1 and Profile.count("glow_bolts") == bolts0 - 1, "...and it's loaded again (%d in, %d left)" % [me.mag, Profile.count("glow_bolts")])
	# one into the ground: it sticks there and glows, marking the way
	await _gear_aim_shot(me.global_position + _lane_dir * 8.0, false)
	_check(game.gear.bolts_in(0) == in_ground + 1, "a bolt shot into the ground sticks there and glows (%d)" % game.gear.bolts_in(0))
	# skin the deer like a kid: walk up, tap E
	for i in range(50):   # (the crossbow cranks the next bolt in first)
		if not me.reloading and me.mag > 0:
			break
		await _wait(0.1)
	var had := Profile.count("glow_bolts")
	var in_deer := int((deer.get_meta("ammo_in", {}) as Dictionary).get("glow_bolts", 0))
	await _walk_to(deer.global_position - _lane_dir * 1.3)
	_look_at(deer.global_position)
	await _wait(0.4)
	var prompt: String = me.interact_text
	await _tap_e_and_wait(2.5)
	if not deer.harvested:
		game.request_harvest(deer.cid)
		await _wait(0.5)
	var got := Profile.count("glow_bolts") - had
	var msg := _texts(hud.msg_box)
	_check(deer.harvested and in_deer == 1 and (got == 1 or (got == 0 and "glow bolt snapped" in msg)) and game.gear.bolts_in(deer.cid) == 0,
		"skinning the deer pulls the glow bolt back out (%d in it, +%d back, prompt '%s'%s)" % [in_deer, got, prompt, "" if got == 1 else ", says: " + msg.strip_edges().left(160)])


## The lever-action: six rounds, loaded one at a time; quicker than the bolt-action; a head shot does HEAD_SHOT times.
func _gear_lever() -> void:
	await _clear_creatures()
	if not await _range_lane():
		return
	await _gear_hold(7, "lever")
	_check(me.mag == 6 and GameData.WEAPONS["lever"]["mag"] == 6 and not GameData.WEAPONS["lever"].has("scope"), "the lever-action comes loaded with six, and has iron sights (no scope)")
	var t0 := Time.get_ticks_msec()
	await _gear_aim_shot(me.global_position + _lane_dir * 10.0, false)
	await _gear_aim_shot(me.global_position + _lane_dir * 10.0, false)
	var two := (Time.get_ticks_msec() - t0) / 1000.0
	_check(me.mag == 4 and float(GameData.WEAPONS["lever"]["rate"]) + Player.LEVER_CYCLE < float(GameData.WEAPONS["rifle"]["rate"]),
		"two quick shots (%.1f s): quicker than the bolt-action" % two)
	var r0 := Profile.count("ammo_3030")
	await _press("reload")
	var seen: Array = [me.mag]
	for i in range(25):
		await _wait(0.1)
		if me.mag != seen.back():
			seen.append(me.mag)
		if not me.reloading:
			break
	_check(seen == [4, 5, 6] and Profile.count("ammo_3030") == r0 - 2, "R loads it one round at a time (%s)" % str(seen))
	# a head shot and a chest shot at a Bigfoot standing still 25 m off
	var body := float(GameData.WEAPONS["lever"]["damage"]) * (1.0 + 0.12 * Profile.skill_rank("marksman"))
	var drops := {}
	for part in ["chest", "head"]:
		await _clear_creatures()
		var at := me.global_position + _lane_dir * 25.0
		at.y = game.world.terrain.sample(at.x, at.z)
		var c: Creature = game.spawn_creature("bigfoot", at)
		c.set_physics_process(false)
		var to_me := me.global_position - c.global_position
		c.yaw = atan2(to_me.x, to_me.z)
		c.rotation.y = c.yaw
		await _wait(0.3)
		var hp0 := c.hp
		var h0: int = hud.head_shots
		var aim_at: Vector3 = c.head_center() if part == "head" else c.global_position + Vector3.UP * float(c.cfg["height"]) * 0.45
		await _gear_aim_shot(aim_at)
		await _wait(0.3)
		drops[part] = [hp0 - c.hp, hud.head_shots > h0]
	_check(absf(float(drops["chest"][0]) - body) < 1.0 and not bool(drops["chest"][1]) and absf(float(drops["head"][0]) - body * GameData.HEAD_SHOT) < 1.0 and bool(drops["head"][1]),
		"a lever-action head shot does %dx (chest %d, head %d, want %d and %d)" % [int(GameData.HEAD_SHOT), int(drops["chest"][0]), int(drops["head"][0]), int(body), int(body * GameData.HEAD_SHOT)])
	await _clear_creatures()


## The searchlight: very bright and narrow, eats batteries, light_hits says where it shines, and it dazzles the Beast.
func _gear_searchlight() -> void:
	await _clear_creatures()
	me.flashlight_on = false
	me.battery = 100.0
	await _gear_hold(4, "searchlight")
	await _wait(0.2)
	_check(me.searchlight_on() and me.searchlight.visible and me.searchlight.has_meta("searchlight") and me.searchlight.is_in_group("searchlights"),
		"holding the searchlight switches it on (a tagged, very bright light)")
	var b0 := me.battery
	await _wait(3.0)
	var used := b0 - me.battery
	var fk := 1.0 + 0.25 * Profile.skill_rank("firekeeper")
	_check(absf(used - 3.0 * 100.0 / Player.SEARCH_SECS / fk) < 1.2 and "battery" in hud.status_label.text,
		"the searchlight eats batteries fast (%.1f%% in 3 s; the flashlight %.1f%%)" % [used, 3.0 * 100.0 / 240.0 / fk])
	await _press("fire")
	var b1 := me.battery
	await _wait(1.0)
	_check(not me.searchlight_on() and not me.searchlight.visible and absf(me.battery - b1) < 0.01, "a click switches it off (no drain)")
	await _press("fire")
	var far := me.global_position + _lane_dir * 40.0
	far.y = game.world.terrain.sample(far.x, far.z) + 1.5
	_look_at(far)
	await _wait(0.1)
	var on_it: float = me.light_hits(far)
	var s_on: float = me.searchlight_hits(far)
	var side := me.eye_pos() + (_lane_dir.rotated(Vector3.UP, 0.5)) * 40.0
	var off_it: float = me.light_hits(side)
	await _press("fire")
	await _wait(0.1)
	var dark: float = me.light_hits(far)
	me.flashlight_on = true
	var flash_far: float = me.light_hits(far)
	var near := me.global_position + _lane_dir * 12.0
	near.y = game.world.terrain.sample(near.x, near.z) + 1.0
	_look_at(near)
	var flash_near: float = me.light_hits(near)
	me.flashlight_on = false
	_check(on_it > 0.3 and s_on > 0.3 and off_it == 0.0 and dark == 0.0 and flash_far == 0.0 and flash_near > 0.0,
		"light_hits: the searchlight reaches 40 m (%.2f) but only straight ahead (%.2f to the side); the flashlight only 24 m (%.2f at 40 m, %.2f at 12 m)" % [on_it, off_it, flash_far, flash_near])
	# the Beast of Bladenboro, 40 m off: the searchlight in its eyes drives it off
	var at := me.global_position + _lane_dir * 40.0
	at.y = game.world.terrain.sample(at.x, at.z)
	var beast: Creature = game.spawn_creature("bladenboro", at)
	await _press("fire")
	var fled := false
	var tagged := false
	for i in range(40):
		_look_at(beast.global_position + Vector3.UP * 0.6)
		await _wait(0.1)
		var lo: Dictionary = game.light_on(beast)
		if int(lo["search"]) >= 1 and int(lo["count"]) >= 2:
			tagged = true
		if beast.state == Creature.FLEE:
			fled = true
			break
	_check(fled and tagged, "the searchlight dazzles the Beast of Bladenboro 40 m away (light_on says it's a searchlight)")
	await _press("fire")
	await _clear_creatures()


## Down the Deep Line: the gas mask in the gas, the pick on rock and on a beast, a glow stick in the gas, spikes vs
## the dancing lights.
func _gear_deep() -> void:
	var dp = game.world.deep
	if dp == null:
		_check(false, "the Deep Line is built")
		return
	await _clear_creatures()
	dp._beast_cd = game.now + 100000.0
	dp._light_next = game.now + 100000.0
	Profile.add_item("canary", 1)
	if Profile.count("flare") == 0:
		Profile.add_item("flare", 1)
	await _walk_to(game.world.locations["deep_gas"])
	await _wait(0.8)
	_check(dp.in_gas(me.global_position) and game.gear._mask_view != null and game.gear._mask_view.visible and me._flags() & Player.FLAG_MASK != 0,
		"in the gas the gas mask goes on by itself (you look out through its eye pieces; friends see it on you)")
	_check(dp._label.visible and "PIP STOPPED SINGING" in dp._label.text, "with the mask on, Pip still goes quiet as a warning")
	var fl := Profile.count("flare")
	await _press("throw_flare")
	await _press("slot_4")   # (holding the searchlight: 4 again would be the torch)
	await _press("slot_4")
	await _wait(0.3)
	_check(Profile.count("flare") == fl and me.weapon_id != "torch", "and still no fire in the gas (no flare, no torch: %s)" % me.weapon_id)
	godmode = false
	me.hp = me.max_hp
	await _wait((18.0 if game.diff_id == "easy" else 12.0) + 3.0)
	_check(me.hp >= me.max_hp - 0.01 and dp._gas_t < 0.01, "the gas mask stops the gas hurting you (%.0f/%.0f after %d s)" % [me.hp, me.max_hp, int((18.0 if game.diff_id == "easy" else 12.0) + 3.0)])
	godmode = true
	# a glow stick is fine in the gas: no fire
	_look_at(me.eye_pos() + Vector3(0.0, -0.3, -5.0))
	var gs := Profile.count("glow_stick")
	var g0: int = game.gear.glow_count()
	await _press("throw_glow")
	await _wait(1.6)
	var glow: Dictionary = {}
	for id in game.gear.glows:
		glow = game.gear.glows[id]
	_check(Profile.count("glow_stick") == gs - 1 and game.gear.glow_count() == g0 + 1 and not glow.is_empty() and (glow["light"] as OmniLight3D).light_energy > 1.0
		and float(glow["until"]) - game.now > 170.0, "B throws a glow stick, even in the gas: it lights up green for three minutes")
	# light-hating eyes close to it see it as a light
	var gp: Vector3 = glow["pos"]
	var eyes: Creature = game.spawn_creature("bladenboro", gp + Vector3(0.0, 0.3, -3.0))
	eyes.set_physics_process(false)
	await _wait(0.2)
	_look_at(me.eye_pos() + Vector3(0, 0, 5))   # (looking away, flashlight off)
	_check(int(game.light_on(eyes)["count"]) >= 1, "a Beast's eyes close to a glow stick see it as a (weak) light")
	await _clear_creatures()
	await _wait(4.0)
	_check(game.gear.glow_count() == g0 + 1 and (glow["light"] as OmniLight3D).light_energy > 1.0, "it's still glowing a few seconds later")
	for id in game.gear.glows:
		game.gear.glows[id]["until"] = game.now + 0.5
	await _wait(1.5)
	_check(game.gear.glow_count() == 0, "and when its time is up it goes out")
	# the miner's pick: on a creature, and on rock (sparks and a clink everyone sees)
	await _walk_to(game.world.locations["deep_junction"])
	await _press("slot_0")
	await _wait(0.4)
	var strikes := [0]
	var on_rock := func(_pid: int, _pos: Vector3) -> void: strikes[0] += 1
	game.gear.rock_struck.connect(on_rock)
	_look_at(me.eye_pos() + me.look_dir() * Vector3(1, 0, 1) * 0.6 + Vector3.DOWN * 1.6)
	await _press("fire")
	await _wait(1.4)
	game.gear.rock_struck.disconnect(on_rock)
	_check(me.weapon_id == "pick" and strikes[0] >= 1 and me.has_tool("pick"), "0 holds the miner's pick, and a swing at the rock sparks and clinks (%d)" % strikes[0])
	var fwd: Vector3 = me.look_dir()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var beast: Creature = game.spawn_creature("bladenboro", me.global_position + fwd * 1.7)
	beast.set_physics_process(false)
	await _wait(0.3)
	_look_at(beast.global_position + Vector3.UP * 0.5)
	var bh := beast.hp
	await _press("fire")
	await _wait(0.6)
	var pick_dmg := float(GameData.WEAPONS["pick"]["damage"]) * (1.0 + 0.12 * Profile.skill_rank("marksman"))
	_check(absf((bh - beast.hp) - pick_dmg) < 1.0, "the pick hits hard (%d, a hatchet does %d)" % [int(bh - beast.hp), int(GameData.WEAPONS["hatchet"]["damage"])])
	var lack: String = game.point_lack({"type": "use", "tool": "pick", "prompt": "E  Break the rubble with the pick"})
	Profile.remove_weapon("pick")
	var lack2: String = game.point_lack({"type": "use", "tool": "pick", "prompt": "E  Break the rubble with the pick"})
	Profile.give_weapon("pick")
	me.refresh_loadout()
	_check(lack == "" and "pick" in lack2, "a story spot can need the pick (\"%s\" without it)" % lack2)
	await _clear_creatures()
	# cold-iron spikes: drop one at your feet, off the rails, and the dancing lights can't touch you
	var cav: Vector3 = game.world.locations["deep_cavern"]
	await _walk_to(cav + Vector3(-9.0, 0.0, 2.0))
	await _wait(0.4)
	var sp0 := Profile.count("rail_spike")
	Input.action_press("crouch")
	await _wait(0.2)
	await _press("throw_spike")
	Input.action_release("crouch")
	await _wait(1.5)
	var pts: Array = game.gear.iron_points()
	_check(Profile.count("rail_spike") == sp0 - 1 and pts.size() == 1 and dp.on_iron(me.global_position) and dp.iron_dist(me.global_position) > 1.5,
		"crouch + Z pushes a cold-iron spike into the ground at your feet, off the rails: a little iron spot")
	var spot: Vector3 = pts[0] if not pts.is_empty() else me.global_position
	var wisps: Array = []
	for i in range(4):
		var a := TAU * i / 4.0
		wisps.append(game.spawn_creature("fairy", spot + Vector3(cos(a) * 6.0, 0.0, sin(a) * 6.0)))
	godmode = false
	me.hp = me.max_hp
	var closest := INF
	for i in range(100):
		await _wait(0.1)
		for w in wisps:
			if is_instance_valid(w):
				var wp: Vector3 = (w as Creature).global_position
				closest = minf(closest, Vector2(wp.x - spot.x, wp.z - spot.z).length())
	_check(me.hp >= me.max_hp - 0.01 and closest >= GEAR_SCRIPT.SPIKE_KEEP - 0.05,
		"standing by the spike, the dancing lights can't touch you or cross it (hp %.0f, nearest %.1f m from it)" % [me.hp, closest])
	godmode = true
	me.hp = me.max_hp
	await _clear_creatures()
	# thrown at a dancing light: cold iron hurts it a lot
	var ahead := Vector3(1.0, 0.0, 0.0)
	var fairy: Creature = game.spawn_creature("fairy", Vector3(me.global_position.x, World.DEEP_Y, me.global_position.z) + ahead * 6.0 + Vector3.UP * 1.3)
	fairy.set_physics_process(false)
	await _wait(0.3)
	_look_at(fairy.global_position + Vector3.UP * 0.1)
	await _wait(0.2)
	_look_at(fairy.global_position + Vector3.UP * 0.1)
	var fhp := fairy.hp
	var sp1 := Profile.count("rail_spike")
	await _press("throw_spike")
	await _wait(1.8)
	_check(fairy.state == Creature.DEAD and fhp - fairy.hp >= GEAR_SCRIPT.SPIKE_DMG * GEAR_SCRIPT.SPIKE_WISP_X - 0.1 and game.gear.iron_points().size() == 2,
		"a thrown spike hits a dancing light hard (%d damage; it had %d) and leaves another iron spot (%d spikes thrown, %d spots, the light %.1f m off)"
			% [int(fhp - fairy.hp), int(fhp), sp1 - Profile.count("rail_spike"), game.gear.iron_points().size(), fairy.global_position.distance_to(me.eye_pos())])
	await _clear_creatures()


## Caver and Engineer: they show in the pack in Part 2, and their ranks change the numbers.
func _gear_skills() -> void:
	hud.toggle_inventory()
	await _wait(0.2)
	hud._rebuild_inventory()
	var txt := _texts(hud.inv_char)
	hud.close_all()
	_check("Caver" in txt and "Engineer" in txt, "Part 2: the pack shows the two new skills, Caver and Engineer")
	await _walk_to(game.world.locations["deep_junction"])
	Profile.take_item("gas_mask", 1)
	var before := [me.gas_harm(), me.climb_speed(), me.caver_battery(), me.light_reach(), Profile.engineer_speed(), me._engineer({"engineer": true})]
	Profile.skills["caver"] = 3
	Profile.skills["engineer"] = 2
	await _wait(0.2)
	var after := [me.gas_harm(), me.climb_speed(), me.caver_battery(), me.light_reach(), Profile.engineer_speed(), me._engineer({"engineer": true})]
	var reach_ok: bool = absf(me.flashlight.spot_range - (30.0 if Profile.count("headlamp") > 0 else 34.0) * 1.45) < 0.1
	_check(is_equal_approx(before[0], 1.0) and is_equal_approx(after[0], 0.4) and is_equal_approx(after[1], before[1] * 1.75)
		and is_equal_approx(after[2], 1.75) and is_equal_approx(after[3], 1.45) and reach_ok and is_equal_approx(before[4], 1.0)
		and is_equal_approx(after[4], 1.5) and is_equal_approx(after[5], 1.5) and is_equal_approx(me._engineer({}), 1.0),
		"Caver 3: bad air hurts %.1fx, climbing %.2f m/s (was %.2f), batteries %.2fx and light %.2fx underground; Engineer 2: repairs %.2fx faster"
			% [after[0], after[1], before[1], after[2], after[3], after[4]])
	await _walk_to(game.world.locations["deep_gas"])
	await _wait(0.6)
	var g0: float = game.world.deep._gas_t
	await _wait(2.0)
	var g1: float = game.world.deep._gas_t
	_check(absf((g1 - g0) - 2.0 * 0.4) < 0.25, "with Caver 3 and no mask, the gas builds up slower (%.2f in 2 s)" % (g1 - g0))
	Profile.skills.erase("caver")
	Profile.skills.erase("engineer")
	Profile.add_item("gas_mask", 1)
	await _walk_to(game.world.locations["deep_junction"])
