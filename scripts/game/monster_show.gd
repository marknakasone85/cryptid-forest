extends Node
## The home screen's "Monsters & dangerous animals": the real woods, one monster at a time, alive and looking at
## you, with what it is, how it gets you and how to beat it (scripts/data/monster_guide.gd), and a button that plays
## how it kills you. It runs in a throwaway game of its own (Net.start_show): your campaign isn't loaded, and your
## character, money and saves are never written while it's open (Profile.frozen).

const GUIDE := preload("res://scripts/data/monster_guide.gd")
const ACCENT := Color(0.95, 0.7, 0.3)
const TEXT := Color(0.92, 0.89, 0.82)
const DIM := Color(0.66, 0.64, 0.58)
const RED := Color(0.86, 0.2, 0.14)

var game
var at := 0                 # which one is on show
var busy := false           # its kill scene is playing
var beast: Creature
var _cam: Camera3D
var _ui: CanvasLayer
var _root: Control
var _black: ColorRect
var _rows: Array = []
var _name: Label
var _facts: RichTextLabel
var _watch: Button
var _spot := Vector3.ZERO
var _way := Vector3.FORWARD
var _t := 0.0
var _turn := 0.0
var _roar_t := 0.0
var _soon := false          # Watch was pressed before the monster was there
var _go := 0                # counts the changes: a newer one stops what an older one was still doing


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Profile.frozen = true
	_build()
	while not game.started or game.local_player == null:
		await _frame()
		if not is_inside_tree():   # (left while it was loading)
			return
	_quiet()
	var first := Settings.arg("show") if Settings.has_arg("show") else ""
	for i in range(GUIDE.LIST.size()):
		if str(GUIDE.LIST[i]["kind"]) == first:
			at = i
	pick(at)
	if Settings.has_arg("pt-show") and not Engine.has_meta("pt_show"):   # (the robot tries the whole page: scripts/dev/pt_show.gd)
		Engine.set_meta("pt_show", true)   # (one robot: it opens this page again itself)
		var bot: Node = load("res://scripts/dev/pt_show.gd").new()
		bot.set("show", self)
		get_tree().root.add_child(bot)
	if Settings.has_arg("show-shots"):   # --show-shots=/folder: a picture of every page (dev)
		for i in range(GUIDE.LIST.size()):
			pick(i)
			await _wait(1.9)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/show_%02d_%s.png" % [Settings.arg("show-shots"), i, GUIDE.LIST[i]["kind"]])
		get_tree().quit()


## Nothing else happens in this game: no spawns, no story, no weather, no words on the screen.
func _quiet() -> void:
	game.hud.visible = false
	game.hud.set_process_input(false)
	game.hud.set_process_unhandled_input(false)
	game._t_spawn = 99999.0
	if game.weather:
		game.weather.set_process(false)


func _exit_tree() -> void:
	Profile.frozen = false
	Profile.load_profile()


# ------------------------------------------------------------ the page
func _build() -> void:
	_cam = Camera3D.new()
	_cam.fov = 42.0
	_cam.cull_mask = 0xFFFFF & ~Player.BODY_LAYER & ~Player.VIEW_LAYER
	add_child(_cam)
	_ui = CanvasLayer.new()
	_ui.layer = 90
	add_child(_ui)
	_black = ColorRect.new()
	_black.color = Color(0.015, 0.016, 0.018)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_black)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_root)
	# left: the list
	var left := _panel()
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 24
	left.offset_top = 24
	left.offset_right = 314
	left.offset_bottom = -24
	_root.add_child(left)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(sc)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 3)
	sc.add_child(lv)
	for g: Array in GUIDE.GROUPS:
		var h := _label(str(g[1]), 17, ACCENT)
		h.custom_minimum_size.y = 34
		h.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		lv.add_child(h)
		for i in range(GUIDE.LIST.size()):
			if str(GUIDE.LIST[i]["group"]) != str(g[0]):
				continue
			var b := _button(str(GUIDE.LIST[i]["name"]), pick.bind(i), 19)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode = true
			lv.add_child(b)
			while _rows.size() <= i:
				_rows.append(null)
			_rows[i] = b
	# right: what there is to know
	var right := _panel()
	right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -484
	right.offset_top = 24
	right.offset_right = -24
	right.offset_bottom = -24
	_root.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	_name = _label("", 38, RED)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_name)
	_facts = RichTextLabel.new()
	_facts.bbcode_enabled = true
	_facts.fit_content = false
	_facts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_facts.add_theme_font_size_override("normal_font_size", 19)
	_facts.add_theme_font_size_override("bold_font_size", 19)
	_facts.add_theme_color_override("default_color", TEXT)
	_facts.focus_mode = Control.FOCUS_NONE
	rv.add_child(_facts)
	_watch = _button("Watch how it gets you", watch, 26)
	_watch.custom_minimum_size.y = 62
	rv.add_child(_watch)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	rv.add_child(row)
	var prev := _button("Previous", func() -> void: pick(at - 1), 19)
	var next := _button("Next", func() -> void: pick(at + 1), 19)
	var back := _button("Back", leave, 19)
	for b: Button in [prev, next, back]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	rv.add_child(_label("Arrow keys: next one   ·   Space: watch   ·   Esc: back" if Settings.blood else
		"Arrow keys: next one   ·   Esc: back   ·   Gore is off", 14, DIM))


func _write(e: Dictionary) -> void:
	_name.text = str(e["name"])
	var head := func(t: String) -> String: return "[color=#f2b24d][b]%s[/b][/color]\n" % t
	var s := "%s\n\n" % e["what"]
	s += str(head.call("How it gets you")) + "%s\n\n" % e["gets"]
	s += str(head.call("How to beat it"))
	if str(e["kind"]) == "witch":
		s += "%s\n\n" % str(e["beat"]).replace("ONLY SILVER HURTS HER.", "[color=#ff6b5a][b]Only silver hurts her.[/b][/color]")
	else:
		s += "[b]%s[/b] %s\n%s\n\n" % [GUIDE.ANY, e["beat"], _shots(str(e["kind"]))]
	s += str(head.call(str(e["real_title"]))) + str(e["real"])
	_facts.text = s
	_facts.scroll_to_line(0)
	_watch.text = "Watch how %s gets you" % ("she" if str(e["kind"]) == "witch" else ("he" if str(e["kind"]) == "dwarf" else "it"))
	_watch.visible = Settings.blood   # (Blood off: no kill scenes)
	for i in range(_rows.size()):
		if _rows[i]:
			(_rows[i] as Button).set_pressed_no_signal(i == at)


## "Shots to stop it: rifle 3 (1 to the head), shotgun 3, revolver 6."
func _shots(kind: String) -> String:
	var bits: Array = []
	for w: Array in [["rifle", "rifle"], ["shotgun", "shotgun"], ["revolver", "revolver"]]:
		var n: int = game.hud.shots_to_stop(w[0], kind)
		var t := "%s %d" % [w[1], n]
		if w[0] == "rifle" and not bool(GameData.CREATURES[kind].get("headless", false)):
			var hn: int = game.hud.shots_to_stop(w[0], kind, true)
			if hn < n:
				t += " (%d to the head)" % hn
		bits.append(t)
	return "[color=#a8a395]Hits to stop it on the first day: %s.[/color]" % ", ".join(bits)


# ------------------------------------------------------------ what's on show
func pick(i: int) -> void:
	if busy:
		return
	at = posmod(i, GUIDE.LIST.size())
	_go += 1
	_soon = false
	var mine := _go
	var e: Dictionary = GUIDE.LIST[at]
	_write(e)
	_black.color.a = 1.0
	_clear()
	var me: Player = game.local_player
	me.revive()
	me.hp = me.max_hp
	game.hour = float(e["hour"])
	game._update_env(true)
	_place(e)
	_cam.current = true
	_t = 0.0
	_turn = 0.0
	# (the grass grows in, the light settles)
	for k in range(3):
		await _frame()
	if mine != _go or not is_inside_tree():
		return
	_spawn(e)
	await _wait(0.45)
	if mine != _go or not is_inside_tree():
		return
	_black.create_tween().tween_property(_black, "color:a", 0.0, 0.45)
	_roar_t = 0.5
	if _soon:
		_soon = false
		watch()
		return
	if Settings.has_arg("show-watch"):   # (tests and pictures)
		await _wait(float(Settings.arg("show-watch")))
		if mine == _go:
			watch()


func _clear() -> void:
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	beast = null


func _spawn(e: Dictionary) -> void:
	_clear()
	beast = game.spawn_creature(str(e["kind"]), _spot)
	if beast == null:
		return
	beast.frozen = true
	beast.global_position = _spot
	beast.prev_pos = _spot
	beast.yaw = atan2(_way.x, _way.z)
	beast.rotation.y = beast.yaw


## Plays how it kills you, then comes back here.
func watch() -> void:
	if busy or not Settings.blood:   # (Blood off: no kill scenes)
		return
	if beast == null:   # (pressed before it's there: as soon as it is)
		_soon = true
		return
	busy = true
	_go += 1
	var e: Dictionary = GUIDE.LIST[at]
	var me: Player = game.local_player
	var tw := _black.create_tween()
	tw.tween_property(_black, "color:a", 1.0, 0.25)
	await tw.finished
	_root.visible = false
	game.hud._open = ""
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# you, eight steps off, with a rifle in your hands
	var from := _spot + _way * 0.0
	var you := _ground(_spot + _way * 7.5)
	Profile.give_weapon("rifle")
	me.refresh_loadout()
	me.equip_weapon("rifle")
	me.global_position = you + Vector3.UP * 0.2
	me.velocity = Vector3.ZERO
	me.yaw = atan2(_way.x, _way.z)
	me.pitch = 0.0
	me.flashlight_on = float(e["hour"]) > 18.9
	me.camera.current = true
	await _wait(0.5)
	if not is_inside_tree():
		return
	if beast == null or not is_instance_valid(beast):
		_spawn(e)
	_sound(e)
	_black.create_tween().tween_property(_black, "color:a", 0.0, 0.25)
	await _wait(0.8)
	var t := 0.0
	while t < 1.4 and is_instance_valid(beast):   # here it comes
		t += get_process_delta_time()
		beast.global_position = _ground(from.lerp(you - _way * 2.2, pow(minf(t / 1.4, 1.0), 1.5)))
		await _frame()
		if not is_inside_tree():
			return
	if is_instance_valid(beast):
		me.hp = 1.0
		game.damage_player(me.peer_id, 999.0, beast.global_position, 0.0, beast.cid)
		await _frame()
		await _frame()
		var d = game.death_scenes.get(me.peer_id)
		while is_instance_valid(d) and not d.ended and is_inside_tree():
			await _frame()
	if not is_inside_tree():
		return
	_black.color.a = 1.0
	_root.visible = true
	busy = false
	pick(at)


func leave() -> void:
	if busy or not is_inside_tree():
		return
	_go += 1
	_clear()
	Profile.frozen = false
	Profile.load_profile()
	Net.leave(true)
	Net.campaign = {}   # (yours is read again from its file when you play)
	Net.last_status = ""


# ------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if not game.started or game.local_player == null:
		return
	game.hour = float(GUIDE.LIST[at]["hour"])
	game._t_spawn = 99999.0
	if busy:
		return
	var me: Player = game.local_player
	game.hud._open = "show"   # (the player's keys do nothing while a panel is open)
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_t += delta
	var e: Dictionary = GUIDE.LIST[at]
	var h := float(GameData.CREATURES[str(e["kind"])]["height"])
	var dist := float(e["dist"])
	# slowly round it and back, a little below its eyes, with room for the words on the right
	var a := sin(_t * 0.21) * 0.62 + 0.18
	var out := _way.rotated(Vector3.UP, a)
	var pos := _ground(_spot + out * dist) + Vector3.UP * (0.45 + h * 0.36)
	_cam.global_position = pos
	var side := out.cross(Vector3.UP) * -dist * 0.06
	_cam.look_at(_spot + Vector3.UP * h * 0.52 + side)
	me.global_position = _ground(_spot + out * dist)
	me.velocity = Vector3.ZERO
	me.flashlight_on = false
	_light(out, h, float(e["hour"]))
	if beast and is_instance_valid(beast):
		beast.global_position = _spot
		beast.prev_pos = _spot
		_roar_t -= delta
		if _roar_t <= 0.0:
			_roar_t = randf_range(6.0, 9.0)
			beast.pose = Creature.POSE_ATTACK
			_sound(e)
			get_tree().create_timer(0.8, true).timeout.connect(func() -> void:
				if beast and is_instance_valid(beast) and not busy:
					beast.pose = Creature.POSE_NONE)


var _key: SpotLight3D
var _rim: OmniLight3D


## A lamp over your shoulder and a cold one behind it, so you can see it at any hour.
func _light(out: Vector3, h: float, hour: float) -> void:
	if _key == null:
		_key = SpotLight3D.new()
		_key.light_color = Color(1.0, 0.92, 0.8)
		_key.spot_range = 14.0
		_key.spot_angle = 30.0
		_key.shadow_enabled = true
		add_child(_key)
		_rim = OmniLight3D.new()
		_rim.light_color = Color(0.55, 0.68, 1.0)
		_rim.omni_range = 7.0
		add_child(_rim)
	var night := smoothstep(17.5, 19.5, hour)
	_key.light_energy = lerpf(1.4, 4.6, night)
	_rim.light_energy = lerpf(0.4, 1.7, night)
	var side := out.cross(Vector3.UP)
	_key.look_at_from_position(_spot + out * 5.0 + side * 2.6 + Vector3.UP * (h + 1.1), _spot + Vector3.UP * h * 0.55)
	_rim.global_position = _spot - out * 1.8 - side * 1.3 + Vector3.UP * (h + 0.7)
	_key.visible = not busy
	_rim.visible = not busy


func _input(ev: InputEvent) -> void:
	if busy or not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	var k: int = (ev as InputEventKey).physical_keycode
	if not k in [KEY_DOWN, KEY_RIGHT, KEY_UP, KEY_LEFT, KEY_SPACE, KEY_ENTER, KEY_E, KEY_ESCAPE]:
		return
	# First, while this page is still on the screen: leaving takes it away, and then get_viewport() is nothing.
	# A finished app doesn't check for that, it just crashes (0.16.0 did, on Esc).
	get_viewport().set_input_as_handled()
	if k == KEY_ESCAPE:
		leave.call_deferred()
		return
	if not game.started or game.local_player == null:   # (still loading)
		return
	match k:
		KEY_DOWN, KEY_RIGHT: pick(at + 1)
		KEY_UP, KEY_LEFT: pick(at - 1)
		_: watch()


## The next frame. Once this page has gone it returns at once, so whoever waits has to check is_inside_tree().
func _frame() -> void:
	if is_inside_tree():
		await get_tree().process_frame


func _sound(e: Dictionary) -> void:
	Sfx.who = str(e["kind"])
	Sfx.play_at(str(e["snd"]), _spot + Vector3.UP, 0.0, float(e["pitch"]), 60.0)
	Sfx.who = ""


func _wait(s: float) -> void:
	var t := 0.0
	while t < s and is_inside_tree():
		await _frame()
		if is_inside_tree():
			t += get_process_delta_time()


# ------------------------------------------------------------ where it stands
func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, game.world.terrain.sample(p.x, p.z), p.z)


## Level, open ground near the place, with nothing between you and it, and room to come at you.
func _place(e: Dictionary) -> void:
	var p: Vector3 = game.world.locations.get(str(e["place"]), game.world.town_spawn)
	var score := -INF
	for k in range(150):
		var a := k * 2.4
		var q := _ground(p + Vector3(cos(a), 0, sin(a)) * (4.0 + k * 0.24))
		if q.y < Terrain.WATER + 0.5 or not _roomy(q):
			continue
		for j in range(12):
			var w := Vector3(cos(j * TAU / 12.0), 0, sin(j * TAU / 12.0))
			var s := 0.0
			for m: float in [2.0, 4.0, 7.5]:
				s -= absf(_ground(q + w * m).y - q.y) * (1.0 if m < 7.0 else 0.6)
			s -= absf(_ground(q - w * 3.0).y - q.y) * 0.4
			for turn: float in [-0.5, -0.2, 0.0, 0.3, 0.8]:
				if not _free(q, q + w.rotated(Vector3.UP, turn) * 8.0):
					s -= 1.5
			if s > score:
				score = s
				_spot = q
				_way = w


## Nothing solid within a few steps (a tree, a tent, a porch), and no building near.
func _roomy(q: Vector3) -> bool:
	for b in game.world.buildings:
		if Vector2((b as Node3D).global_position.x - q.x, (b as Node3D).global_position.z - q.z).length() < 13.0:
			return false
	var ball := SphereShape3D.new()
	ball.radius = 2.3
	var s := PhysicsShapeQueryParameters3D.new()
	s.shape = ball
	s.collision_mask = GameData.L_WORLD | GameData.L_DOOR | GameData.L_RAIL
	s.transform = Transform3D(Basis.IDENTITY, q + Vector3.UP * 3.4)
	return game.get_world_3d().direct_space_state.intersect_shape(s, 1).is_empty()


func _free(a: Vector3, b: Vector3) -> bool:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		a + Vector3.UP * 1.1, _ground(b) + Vector3.UP * 1.1, GameData.L_WORLD | GameData.L_DOOR)).is_empty()


# ------------------------------------------------------------ bits of the page
func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _box(bg: Color, edge: Color, w: int, pad: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = edge
	b.set_border_width_all(w)
	b.set_corner_radius_all(6)
	b.set_content_margin_all(pad)
	return b


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0.02, 0.024, 0.028, 0.86), Color(0.45, 0.33, 0.16, 0.8), 1, 18.0))
	return p


func _button(t: String, cb: Callable, size: int) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_stylebox_override("normal", _box(Color(0.07, 0.068, 0.055, 0.9), Color(0.5, 0.37, 0.18), 1, 7.0))
	b.add_theme_stylebox_override("hover", _box(Color(0.15, 0.12, 0.07, 0.95), Color(0.9, 0.65, 0.28), 1, 7.0))
	b.add_theme_stylebox_override("pressed", _box(Color(0.3, 0.1, 0.07, 0.95), Color(0.95, 0.5, 0.3), 1, 7.0))
	b.pressed.connect(func() -> void: Sfx.play("ui", -6.0))
	b.pressed.connect(cb)
	return b
