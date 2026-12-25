extends Node
## --monkey=SEED [--monkey-secs=45]: mashes real keys and clicks real buttons all over the game: menus, the monster
## page, a game, back out again. It looks for what a finished app dies of (a script that uses a screen after it has
## gone), so run it on the finished apps too. Each thing it does is printed, so the last line before a crash is why.
## Needs --profile=t_something: it plays badly and spends your money.

const KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_C, KEY_F, KEY_N, KEY_Q, KEY_E, KEY_E, KEY_E, KEY_R, KEY_G, KEY_T,
	KEY_V, KEY_TAB, KEY_I, KEY_M, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_0, KEY_B, KEY_Z, KEY_H, KEY_X, KEY_Y,
	KEY_ESCAPE, KEY_ESCAPE, KEY_ESCAPE, KEY_ENTER, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]

var _rng := RandomNumberGenerator.new()
var _t0 := 0
var _seen := {}
var _did := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not Settings.arg("profile").begins_with("t_"):
		print("MONKEY needs --profile=t_something")
		get_tree().quit(2)
		return
	_rng.seed = int(Settings.arg("monkey"))
	if Settings.has_arg("host") or Settings.has_arg("join"):   # (two computers: get into the game together first)
		for i in range(900):
			if _where().begins_with("game"):
				break
			await get_tree().create_timer(0.1, true, false, true).timeout
		print("MONKEY together: %s, %d players" % [_where(), Net.players.size()])
	_t0 = Time.get_ticks_msec()
	var secs := float(Settings.arg("monkey-secs", "45"))
	while Time.get_ticks_msec() - _t0 < secs * 1000.0:
		await _step()
	print("MONKEY RESULT ok: %d things done, screens %s" % [_did, str(_seen)])
	get_tree().quit()


func _where() -> String:
	var sc := get_tree().current_scene
	if sc == null:
		return "between"
	if sc.has_method("show_screen"):
		return "menu"
	if not bool(sc.get("started")):
		return "loading"
	if bool(Net.campaign.get("show", false)):
		return "monsters"
	var hud = sc.get("hud")
	return "game:" + str(hud._open if hud else "")


func _step() -> void:
	var w := _where()
	_seen[w] = int(_seen.get(w, 0)) + 1
	_did += 1
	var r := _rng.randf()
	var buttons := _buttons()
	if not buttons.is_empty() and r < (0.75 if w == "menu" else 0.4):
		var b: Button = buttons[_rng.randi() % buttons.size()]
		for k in range(4):   # the ones that change the screen, more often
			var o: Button = buttons[_rng.randi() % buttons.size()]
			var t := o.text.to_lower()
			if t.contains("leave") or t.contains("click again") or t.contains("back") or t.contains("start") or t.contains("play") or t.contains("monsters") or t.contains("watch"):
				b = o
		print("MONKEY %s click '%s'" % [w, b.text.left(40)])
		await _click(b.get_global_transform_with_canvas() * (b.size * 0.5), MOUSE_BUTTON_LEFT)
	elif r < 0.9:
		var k: Key = KEYS[_rng.randi() % KEYS.size()]
		print("MONKEY %s key %s" % [w, OS.get_keycode_string(k)])
		await _key(k, _rng.randi_range(1, 12))
	else:
		var mm := InputEventMouseMotion.new()
		mm.relative = Vector2(_rng.randf_range(-400, 400), _rng.randf_range(-80, 80))
		Input.parse_input_event(mm)
		var size := get_tree().root.get_visible_rect().size
		print("MONKEY %s click anywhere" % w)
		await _click(size * Vector2(_rng.randf(), _rng.randf()), MOUSE_BUTTON_LEFT if _rng.randf() < 0.7 else MOUSE_BUTTON_RIGHT)


func _buttons() -> Array:
	var out: Array = []
	for n in get_tree().root.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and not b.disabled and not b.text.to_lower().contains("quit"):
			out.append(b)
	return out


func _key(k: Key, frames: int) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		ev.keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		for i in range(frames if down else 1):
			await get_tree().process_frame


func _click(at: Vector2, button: MouseButton) -> void:
	at = get_tree().root.get_final_transform() * at
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame
