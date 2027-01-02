extends RefCounted
## --pt-save=quit | kill | pause, then --pt-save=back in the same folder: play a bit, leave in one of these ways, start
## again, and everything is as it was: the day, the hour, the spot you stood on, the goals, what you shot.
## --save-at=PLACE (a World.locations name), "deep" or "cave": where. Run it with the same HOME and --profile both times.

const NOTE := "user://pt_save.json"

var pt
var game
var me
var w


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	w = game.world
	pt.godmode = true
	var how := Settings.arg("pt-save")
	if how == "back":
		await _back()
		return
	if game.saga:
		game.saga.hunt._t = 99999.0
	game._t_spawn = 99999.0
	await pt._clear_creatures()
	game.day = 9
	game.hour = 14.3
	var name := Settings.arg("save-at", "town")
	var at: Vector3 = me.global_position + Vector3(3, 0, 2)
	if w.locations.has(name):
		at = w.locations[name]
	await pt._walk_to(at)
	me.yaw = 1.2
	me.pitch = -0.2
	game.flags["bag_bear"] = 41
	var near: Vector3 = w.random_point(me.global_position, 6.0, 20.0, false)
	if near != Vector3.INF:
		var c: Creature = game.spawn_creature("bear", near)
		c.take_hit(99999.0, 1, false, Vector3.FORWARD, [], true)
	Profile.money = 4321
	await pt._wait(5.0)
	var n := {"at": [me.global_position.x, me.global_position.y, me.global_position.z], "yaw": me.yaw, "day": game.day, "hour": game.hour,
		"chapter": game.chapter, "goals": game.progress.size(), "bodies": game._body_list().size(), "deep": World.is_deep(me.global_position)}
	var f := FileAccess.open(NOTE, FileAccess.WRITE)
	f.store_string(JSON.stringify(n))
	f.close()
	pt._say("left at %s, day %d, %.2f, %d bodies" % [str(me.global_position.round()), n["day"], n["hour"], n["bodies"]])
	match how:
		"kill":      # the computer goes off without a word
			await pt._wait(game.SAVE_EVERY * 2.0 + 2.0)   # (two saves: the second keeps the first beside it)
			pt._check(true, "pulled the plug")
			OS.kill(OS.get_process_id())
		"pause":     # paused with Esc, and then the plug
			game._t_save = 999.0
			game.hud.toggle_pause()
			pt._say("note: " + game.hud._pause_note.text)
			OS.kill(OS.get_process_id())
		_:           # Cmd+Q
			game._t_save = 999.0
			pt._check(true, "quit")
			me.get_tree().quit()


func _back() -> void:
	var n: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NOTE))
	await pt._wait(2.5)
	var was := Vector3(n["at"][0], n["at"][1], n["at"][2])
	pt._check(me.global_position.distance_to(was) < 1.0, "you're right where you left off (%.2f m away, at %s)" % [me.global_position.distance_to(was), str(me.global_position.round())])
	pt._check(absf(angle_difference(me.yaw, float(n["yaw"]))) < 0.1, "looking the same way")
	var late: float = (game.hour - float(n["hour"])) * 45.0      # seconds of play (by day)
	pt._check(game.day == int(n["day"]) and late > -1.0 and late < 40.0, "the same day and hour (day %d, %.2f; it was %.2f)" % [game.day, game.hour, n["hour"]])
	pt._check(game.chapter == int(n["chapter"]) and game.progress.size() >= int(n["goals"]), "the same place in the story (chapter %d)" % game.chapter)
	pt._check(int(game.flags.get("bag_bear", 0)) >= 41, "the count of what you shot (%d)" % int(game.flags.get("bag_bear", 0)))
	pt._check(game._body_list().size() == int(n["bodies"]), "the bodies you left (%d)" % game._body_list().size())
	pt._check(Profile.money == 4321, "and your money ($%d)" % Profile.money)
	await pt._wait(1.0)
	var was_at: Vector3 = me.global_position
	Input.action_press("move_forward")
	await pt._wait(0.7)
	Input.action_release("move_forward")
	var there: float = me.global_position.distance_to(was_at)
	Input.action_press("move_back")
	await pt._wait(0.7)
	Input.action_release("move_back")
	pt._check(maxf(there, me.global_position.distance_to(was_at)) > 0.4, "and you can walk on from there")
