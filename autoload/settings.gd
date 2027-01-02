extends Node
## Controls, options and command-line flags (used for testing).
## Flags go after "--" on the command line, e.g.  godot --path . -- --host --name=Ada

const SAVE_PATH := "user://settings.cfg"

var mouse_sensitivity := 0.0022
## Aiming: by default a right click (a two-finger click on a trackpad) or Q zooms in and the next one
## zooms out, because on a trackpad you can't hold a right click and click at the same time.
## Mouse players can switch to holding the right button instead.
var hold_to_aim := false
var volumetric_fog := true
var blood := true   # wounds, blood sprays and blood trails (a parent can turn them off)
var master_volume := 0.85
var music_volume := 0.7
var voices := true   # the people in the story speak out loud (the words are on the screen either way)
var quality := 2  # 0 = low, 1 = high, 2 = ultra (bounced light, sharper shadows)
var slow_runs := 0        # how many games in a row were too slow for this computer (go_low)
var _wanted := -1         # the quality to keep in the file while this one game runs on Low
var args := {}
## Cryptid Forest 2 (the sequel app, built from the same code with the "part2" export feature; --part2 in tests).
## It has its own name, saves and network games, and opens straight into the Deep Line.
var part2 := false


## The game adds two items to the Mac's menu bar (menu.gd: the version and the download link). Left there,
## macOS frees them while quitting, after the engine behind them is gone, and the game "quits
## unexpectedly" (a crash report every time). So they come out again while the game is still running.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		drop_app_menu()


## An Apple-chip Mac (fast enough for Ultra out of the box; older Intel Macs start on High).
static func apple_gpu() -> bool:
	return "apple" in RenderingServer.get_video_adapter_name().to_lower()


func open_downloads(_tag: Variant) -> void:
	OS.shell_open("https://github.com/marknakasone85/cryptid-forest/releases/latest")


## A save file, written so that it can't be lost: a new file first, then it takes the old one's place, and the old one
## stays beside it (.bak). A crash, a flat battery or a full disk in the middle leaves one of them whole.
static func write_safely(path: String, text: String) -> bool:
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	var ok := f.get_error() == OK
	f.close()
	if not ok or FileAccess.get_file_as_string(path + ".new") != text:
		return false
	if not read_dict(path).is_empty():      # (a broken one never pushes out the last good one)
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(path + ".bak")
		DirAccess.rename_absolute(path, path + ".bak")
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(path + ".new", path) == OK


## What's in a save file ({} if it's missing or broken).
static func read_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(path)) != OK or not j.data is Dictionary:
		return {}
	return j.data


## The same, or the one saved just before it if that's broken.
static func read_safely(path: String) -> Dictionary:
	var d := read_dict(path)
	if d.is_empty():
		d = read_dict(path + ".bak")
		if not d.is_empty():
			push_warning("%s was broken: carried on from the save before it" % path)
	return d


static func drop_app_menu() -> void:
	if not NativeMenu.has_feature(NativeMenu.FEATURE_GLOBAL_MENU):
		return
	var app := NativeMenu.get_system_menu(NativeMenu.APPLICATION_MENU_ID)
	for i in range(NativeMenu.get_item_count(app) - 1, -1, -1):
		var tag = NativeMenu.get_item_tag(app, i)
		if tag is String and str(tag).begins_with("cf_"):
			NativeMenu.remove_item(app, i)


func _ready() -> void:
	_parse_args()
	part2 = OS.has_feature("part2") or has_arg("part2")
	get_window().title = game_name()
	_setup_inputs()
	if has_arg("monkey"):   # (tests: mashes keys and buttons, scripts/dev/monkey.gd)
		get_tree().root.add_child.call_deferred(load("res://scripts/dev/monkey.gd").new())
	if not apple_gpu():
		quality = 1   # the first time on an older Mac: High, not Ultra (the settings file keeps any choice)
	_load()
	if has_arg("no-blood"):   # tests and screenshots with Blood and gore off
		blood = false
	if has_arg("no-voices"):
		voices = false
	if has_arg("quality"):   # screenshots and tests on another quality (never saved: the menu saves the file)
		quality = clampi(int(arg("quality")), 0, 2)
	apply_audio()


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if s.begins_with("--"):
			s = s.substr(2)
		var eq := s.find("=")
		if eq >= 0:
			args[s.substr(0, eq)] = s.substr(eq + 1)
		else:
			args[s] = "true"


## The name everyone sees. (config/name in project.godot keeps the old one, "Cryptid Forest" and "Cryptid Forest 2":
## it names the folder the saves are in, so changing it would lose everybody's character and campaign.)
func game_name() -> String:
	return "Survive Cryptid Forest Part 2" if part2 else "Survive Cryptid Forest Part 1"


func has_arg(key: String) -> bool:
	return args.has(key)


func arg(key: String, default_value: String = "") -> String:
	return str(args.get(key, default_value))


func _add_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _add_mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _setup_inputs() -> void:
	_add_key("move_forward", [KEY_W, KEY_UP])
	_add_key("move_back", [KEY_S, KEY_DOWN])
	_add_key("move_left", [KEY_A, KEY_LEFT])
	_add_key("move_right", [KEY_D, KEY_RIGHT])
	_add_key("sprint", [KEY_SHIFT])
	# not Ctrl: on a Mac, Ctrl + click becomes a right-click, so crouching kids couldn't shoot
	_add_key("crouch", [KEY_C])
	_add_key("jump", [KEY_SPACE])
	_add_key("flashlight", [KEY_F])
	_add_key("night_vision", [KEY_N])
	_add_key("aim_toggle", [KEY_Q])
	_add_key("interact", [KEY_E])
	_add_key("reload", [KEY_R])
	_add_key("throw_flare", [KEY_G])
	_add_key("throw_rock", [KEY_T])
	_add_key("throw_molotov", [KEY_V])
	_add_key("inventory", [KEY_TAB, KEY_I])
	_add_key("map", [KEY_M])
	_add_key("slot_1", [KEY_1])
	_add_key("slot_2", [KEY_2])
	_add_key("slot_3", [KEY_3])
	_add_key("slot_4", [KEY_4])
	_add_key("slot_5", [KEY_5])
	_add_key("slot_6", [KEY_6])
	_add_key("slot_7", [KEY_7])
	_add_key("slot_8", [KEY_8])
	_add_key("slot_9", [KEY_9])
	_add_key("slot_0", [KEY_0])   # Cryptid Forest 2: the miner's pick
	_add_key("throw_glow", [KEY_B])   # Cryptid Forest 2: throw a glow stick
	_add_key("throw_spike", [KEY_Z])   # Cryptid Forest 2: throw a cold-iron rail spike (crouch: at your feet)
	_add_key("quick_heal", [KEY_H])
	_add_key("chalk", [KEY_X])
	_add_key("set_trap", [KEY_Y])
	_add_key("pause", [KEY_ESCAPE])
	_add_mouse("fire", MOUSE_BUTTON_LEFT)
	_add_mouse("aim", MOUSE_BUTTON_RIGHT)
	_add_mouse("next_weapon", MOUSE_BUTTON_WHEEL_DOWN)
	_add_mouse("prev_weapon", MOUSE_BUTTON_WHEEL_UP)


## Test runs (--profile=t_...) never read or write the family's settings.
func _testing() -> bool:
	return arg("profile").begins_with("t_")


## The game is far too slow here: Low graphics now. Only after three games in a row does it stay that way: one slow
## evening (the computer busy with something else, or preparing the graphics on the first start) used to leave a fast
## Mac on Low for good.
func go_low() -> void:
	slow_runs += 1
	if slow_runs < 3 and _wanted < 0:
		_wanted = quality
	elif slow_runs >= 3:
		_wanted = -1
	quality = 0
	save()


## It runs fine after all.
func ran_fine() -> void:
	if slow_runs > 0 and _wanted < 0 and quality > 0:
		slow_runs = 0
		save()


## Someone chose a quality in Settings.
func choose_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	_wanted = -1
	slow_runs = 0


func _load() -> void:
	var cfg := ConfigFile.new()
	if _testing() or cfg.load(SAVE_PATH) != OK:
		return
	mouse_sensitivity = float(cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity))
	hold_to_aim = bool(cfg.get_value("input", "hold_to_aim", hold_to_aim))
	volumetric_fog = bool(cfg.get_value("video", "volumetric_fog", volumetric_fog))
	blood = bool(cfg.get_value("video", "blood", blood))
	quality = int(cfg.get_value("video", "quality", quality))
	slow_runs = int(cfg.get_value("video", "slow_runs", 0))
	if int(cfg.get_value("video", "gfx_v", 1)) < 3 and apple_gpu():
		quality = 2   # v0.16: everything looks new and the game keeps itself smooth, so Apple chips start at the top once
	master_volume = float(cfg.get_value("audio", "master", master_volume))
	music_volume = float(cfg.get_value("audio", "music", music_volume))
	voices = bool(cfg.get_value("audio", "voices", voices))


func save() -> void:
	if _testing():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "hold_to_aim", hold_to_aim)
	cfg.set_value("video", "volumetric_fog", volumetric_fog)
	cfg.set_value("video", "blood", blood)
	cfg.set_value("video", "quality", _wanted if _wanted >= 0 else quality)
	cfg.set_value("video", "gfx_v", 3)
	cfg.set_value("video", "slow_runs", slow_runs)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "voices", voices)
	cfg.save(SAVE_PATH)


func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.001)))
	var mb := AudioServer.get_bus_index("Music")
	if mb >= 0:
		AudioServer.set_bus_volume_db(mb, music_db())


func music_db() -> float:
	return linear_to_db(maxf(music_volume, 0.001))
