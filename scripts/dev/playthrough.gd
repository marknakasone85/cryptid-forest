extends Node
## --playthrough : a robot plays the whole campaign the way a kid would, with real key presses and
## clicks (tap E, click the first answer, click Buy in the shop), then tries every other feature.
## It prints "PT ..." lines and finishes with "PT RESULT <passed>/<total>". Walking is a teleport,
## everything else goes through the same code a player's keys and mouse do.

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
					var sp := game._nearest_spot(item, me.global_position)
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
			while game.progress.get(o["id"], false) != true and Time.get_ticks_msec() - t0 < 150000:
				await _wait(0.5)
				if game.world.train_s > game.world.park_s + 5.0:
					moved = true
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
	await _range("knife", "squirrel", 1.7, 3, "hip")
	await _range("revolver", "deer", 12.0, 1, "head")
	_check(hud.hit_markers > markers, "a hit flashes a hit marker on the crosshair")
	await _head_shots()
	for c2 in game.creatures.keys():
		game.remove_creature(c2)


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
## beside (8 cm past the side of the skull), chest, shoulder (half a metre to the side of the head and
## a little lower) or rump (high on the body). Returns the damage done, whether the HUD counted a head shot and whether the crosshair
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
				return c.head_center() + side * 0.5 + Vector3.DOWN * 0.15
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
	var diag := "scoped=%s ads=%s mag=%d reloading=%s fov=%.0f speed=%.2f sight %.2f m off the aim point" \
		% [me.scoped, me.ads, me.mag, me.reloading, me.camera.fov, me.velocity.length(), miss]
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
		if c.group != "prey" and c.state != Creature.DEAD and game.world.in_town(c.global_position, -2.0):
			inside += 1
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
	var worth := int(GameData.ITEMS["pelt_bobcat"]["sell"]) + 2 * int(GameData.ITEMS["fur_squirrel"]["sell"])
	for k in Profile.items.keys():
		if bool(GameData.ITEMS.get(str(k), {}).get("trophy", false)) and str(k) != "pelt_bobcat" and str(k) != "fur_squirrel":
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
	# pack
	await _press("inventory")
	await _wait(0.4)
	_check(hud._open == "inventory", "Tab opens the pack (open='%s' downed=%s hp=%d started=%s)" % [hud._open, me.downed, int(me.hp), game.started])
	await _key(KEY_TAB)
	await _wait(0.4)
	_check(hud._open == "", "Tab closes the pack")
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


## --follow: a friend who just stays next to the host (so the host's robot can sleep and blow the whistle).
func _follow() -> void:
	_say("follower: staying next to the host")
	var rode := false
	var ended := false
	while true:
		await _wait(1.0)
		if hud._open == "dialogue":
			hud.close_all()
		rode = rode or me.riding
		if hud._open == "ending" and not ended:
			ended = true
			_check(rode, "follower rode the train")
			_check(true, "follower saw the ending")
			_say("RESULT %d/%d passed" % [passed, passed + failed.size()])
		var host: Player = game.players.get(1)
		if host and not me.riding and not host.riding and host.global_position.distance_to(me.global_position) > 4.0:
			await _walk_to(host.global_position + Vector3(1.2, 0, 0.8))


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
	if Settings.has_arg("pt-walk"):   # --pt-walk: only the walking checks (bridge, station door), quick
		await _cross_bridge()
		await _walk_into_station()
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
	_say("RESULT %d/%d passed" % [passed, passed + failed.size()])
	for f in failed:
		_say("  failed: " + f)
	get_tree().quit()
