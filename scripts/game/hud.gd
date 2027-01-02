class_name Hud
extends CanvasLayer
## In-game HUD and every in-game panel: compass, survival bars, weapon and ammo, team list, fear
## vignette, story narration, NPC dialogue, shops, workbench crafting, inventory / character sheet
## and the pause menu. Everything is built in code.
##
## The HUD only talks to the game through a small contract (see setup()). Every read of the game or
## the local player is null-safe, so a missing field shows a default instead of crashing.

const MAP_VIEW := preload("res://scripts/game/map_view.gd")   # preloaded: exported builds can miss class names
const STEPPER := preload("res://scripts/game/stepper.gd")
const ITEM_ICONS := preload("res://scripts/game/item_icons.gd")
const MOST_AT_ONCE := 99   # of one thing, in one click at a shop or the workbench
const ACCENT := Color(0.95, 0.7, 0.3)
const TEXT := Color(0.92, 0.9, 0.85)
const DIM := Color(0.6, 0.58, 0.55)
const PANEL_BG := Color(0.05, 0.06, 0.07, 0.86)
const GOOD := Color(0.55, 0.85, 0.45)
const SIDE := Color(0.8, 0.66, 1.0)   # the side quest: its goal line, compass diamond, map dot and light
const BAD := Color(0.92, 0.33, 0.28)

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float threat = 0.0;
uniform float chase = 0.0;
uniform float hurt = 0.0;
uniform float lowhp = 0.0;
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.0, 0.8)) * 1.6;
	float edge = smoothstep(0.42, 1.05, d);
	float pulse = 0.5 + 0.5 * sin(TIME * 7.0);
	float dark = edge * (0.22 + 0.55 * threat);
	float red = edge * (chase * (0.3 + 0.25 * pulse) + lowhp * (0.3 + 0.25 * sin(TIME * 4.0))) + hurt * (0.2 + 0.5 * edge);
	float a = clamp(dark + red, 0.0, 0.92);
	vec3 col = mix(vec3(0.0), vec3(0.55, 0.0, 0.0), clamp(red / max(dark + red, 0.001), 0.0, 1.0));
	COLOR = vec4(col, a);
}
"""

var game
var root: Control
var _open := ""
var _opened_at := 0
var _closed_at := -100000
var _slow := 0.0
var _team_t := 0.0
var _obj_sig := ""
var _dirty := false
var _shake := 0.0
var _hurt := 0.0
var _t := 0.0

# always-on HUD
var vignette: ColorRect
var vig_mat: ShaderMaterial
var flash_rect: ColorRect
var compass: Control
var tags: Control            # names, danger levels and health bars over creatures
var ending_panel: PanelContainer
var ending_text: Label
var ending_title: Label
var clock_label: Label
var chapter_label: Label
var obj_box: VBoxContainer
var next_label: Label
var bars_box: VBoxContainer
var bars := {}
var weapon_box: VBoxContainer
var weapon_label: Label
var ammo_label: Label
var status_label: Label
var flare_label: Label
var hint_label: Label
var crosshair: Control
var prompt_label: Label
var prompt_bar: ProgressBar
var hidden_label: Label
var water_label: Label
var down_label: Label
var team_box: VBoxContainer
var msg_box: VBoxContainer
var _top_left: VBoxContainer
var _msgs: Array = []
var title_box: VBoxContainer
var title_label: Label
var subtitle_label: Label
var _title_tween: Tween
var narr_panel: PanelContainer
var narr_label: Label
var _narr_queue: Array = []
var _narr_time := 0.0
var _narr_chars := 0.0
var _narr_active := false

# dialogue
var dlg_panel: PanelContainer
var dlg_name: Label
var dlg_role: Label
var dlg_text: Label
var dlg_choices: VBoxContainer
var dlg_npc := ""
var dlg_node: Dictionary = {}
var dlg_node_id := ""
var _typing := false
var _type_chars := 0.0
var _dlg_choices_shown: Array = []

# shop / workbench / inventory / pause
var shop_panel: PanelContainer
var shop_title: Label
var shop_money: Label
var shop_list: VBoxContainer
var shop_buy_btn: Button
var shop_sell_btn: Button
var shop_tab := "buy"
var shop_id := ""
var _icons: Node          # the turning pictures in the shops and at the bench (item_icons.gd), made at the first visit
var _amounts := {}        # how many of each row you picked with - and +, while the shop or bench is open
var bench_panel: PanelContainer
var bench_list: VBoxContainer
var inv_panel: PanelContainer
var inv_items: VBoxContainer
var inv_gear: VBoxContainer
var inv_char: VBoxContainer
var inv_tab := "pack"              # which tab of the Tab menu shows: "pack", "map" or "guide"
var _inv_title: Label
var _inv_cols: Control
var _map_box: Control
var map_view: Control          # the map (scripts/game/map_view.gd)
var guide_box: VBoxContainer       # the weapon guide (filled by _rebuild_guide)
var _guide_scroll: Control
var _tab_btns := {}
var pause_panel: PanelContainer
var _pause_note: Label
var _leave_btn: Button
var _title_queue: Array = []
var _host_only: Array = []


# ================================================================ contract
## Called once by the game. Contract (all reads are optional / null-safe):
##   game.local_player, game.camera, game.players, game.threat, game.chase, game.day, game.hour,
##   game.clock_text(), game.chapter_title(), game.objectives(), game.markers(), game.story_ctx(),
##   game.request_objective(id), game.request_flag(f), game.save_campaign(),
##   local_player.use_item(id), local_player.refresh_loadout()
func setup(g) -> void:
	game = g
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # menus keep working while a solo game is paused
	_build()
	if not Profile.leveled_up.is_connected(show_levelup):
		Profile.leveled_up.connect(show_levelup)
	if not Profile.changed.is_connected(_on_profile_changed):
		Profile.changed.connect(_on_profile_changed)


func is_ui_open() -> bool:
	# A short grace period after closing stops the key that closed a panel (Esc, Tab, E) from also
	# being read by the player in the same frame.
	return _open != "" or Time.get_ticks_msec() - _closed_at < 150


func close_all() -> void:
	var was := _open
	_hide_panels()
	_open = ""
	_typing = false
	if msg_box:
		msg_box.visible = true
	_show_quest(true)
	_closed_at = Time.get_ticks_msec()
	get_tree().paused = false
	if was == "pause":
		Settings.save()
	if was == "ending":
		fade_in(1.5)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func message(text: String, color: Color = Color.WHITE, duration: float = 4.0) -> void:
	if msg_box == null:
		return
	var l := _label(text, 18, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_box.add_child(l)
	_msgs.append({"label": l, "time": duration})
	while _msgs.size() > 6:
		var old: Dictionary = _msgs.pop_front()
		var ol: Label = old["label"]
		if is_instance_valid(ol):
			ol.queue_free()


func big_title(title: String, subtitle: String = "") -> void:
	if title_box == null:
		return
	if _title_tween and _title_tween.is_valid() and _title_tween.is_running():
		_title_queue.append([title, subtitle])
		return
	title_label.text = title
	subtitle_label.text = subtitle
	subtitle_label.visible = subtitle != ""
	if _title_tween and _title_tween.is_valid():
		_title_tween.kill()
	title_box.visible = true
	title_box.modulate.a = 0.0
	_title_tween = create_tween()
	_title_tween.tween_property(title_box, "modulate:a", 1.0, 0.9)
	_title_tween.tween_interval(2.6)
	_title_tween.tween_property(title_box, "modulate:a", 0.0, 1.4)
	_title_tween.finished.connect(func() -> void:
		if not _title_queue.is_empty():
			var nx: Array = _title_queue.pop_front()
			big_title(str(nx[0]), str(nx[1])))


func narrate(text: String) -> void:
	_narr_queue.append(text)
	if not _narr_active and _open == "":
		_next_narration()


func hurt_flash(amount: float) -> void:
	_hurt = clampf(_hurt + amount / 35.0, 0.0, 1.0)
	_shake = maxf(_shake, clampf(amount / 60.0, 0.05, 0.3))


func rest_fade(mode: String) -> void:
	if flash_rect == null:
		return
	flash_rect.color = Color(0, 0, 0, 0)
	var tw := create_tween()
	tw.tween_property(flash_rect, "color", Color(0, 0, 0, 1), 0.6)
	tw.tween_interval(1.2)
	tw.tween_property(flash_rect, "color", Color(0, 0, 0, 0), 1.2)
	if mode == "dark":
		message("You wait until dark... Night is when the monsters come out. They can't come into town: hunt them at the edge of town and in the woods.", Color(0.8, 0.85, 1.0), 7.0)
	else:
		message("You sleep until morning...", Color(0.8, 0.85, 1.0), 4.0)


## The bed menu: wait until dark (to hunt) or sleep until morning. Uses the dialogue panel.
func open_rest(where: String = "bed") -> void:
	if game == null:
		return
	var h: float = float(game.get("hour"))
	var choices: Array = []
	var text := "It's %s." % _time_words(h)
	if game.can_wait_dark():
		choices.append({"text": "Wait until dark", "do": ["rest:dark"]})
		text += " Monsters come out at night, and the Sheriff pays a reward for every one you stop."
	if game.can_sleep():
		choices.append({"text": "Sleep until morning", "do": ["rest:morning"]})
		text += " A night's sleep heals you, and the night goes by safely."
	if choices.is_empty():
		text += " Morning is almost here." if h < DAWN_H else " It's too early to sleep. You can sleep from 10 at night."
	choices.append({"text": "Not now", "next": ""})
	dlg_npc = ""
	_set_open("dialogue")
	dlg_node_id = "_rest"
	dlg_node = {"choices": choices}
	dlg_name.text = "Rest"
	dlg_name.add_theme_color_override("font_color", ACCENT)
	dlg_role.text = {"fire": "By the signal fire", "tower": "Up in the fire tower"}.get(where, "Cabin bed")
	dlg_text.text = text
	dlg_text.visible_characters = 0
	_type_chars = 0.0
	_typing = true
	_clear(dlg_choices)
	_dlg_choices_shown = []
	Sfx.play("ui", -10.0)


const DAWN_H := 6.0


static func _time_words(h: float) -> String:
	var hh := int(h) % 24
	var mm := int((h - floorf(h)) * 4.0) * 15
	var part := "at night"
	if hh >= 5 and hh < 12:
		part = "in the morning"
	elif hh >= 12 and hh < 17:
		part = "in the afternoon"
	elif hh >= 17 and hh < 21:
		part = "in the evening"
	var h12 := hh % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, mm, part]


func jumpscare() -> void:
	if flash_rect == null:
		return
	flash_rect.color = Color(1.0, 0.95, 0.9, 0.85)
	var tw := create_tween()
	tw.tween_property(flash_rect, "color", Color(0.6, 0.0, 0.0, 0.6), 0.12)
	tw.tween_property(flash_rect, "color", Color(0.6, 0.0, 0.0, 0.0), 0.3)
	_shake = 0.45


func show_levelup(level: int, unlocks: Array) -> void:
	var sub := "New skill point. Press TAB to spend it."
	if not unlocks.is_empty():
		sub += "   Unlocked: " + ", ".join(PackedStringArray(unlocks))
	big_title("LEVEL %d" % level, sub)
	message("Level up! You reached level %d." % level, ACCENT, 5.0)
	Sfx.play("coin", -2.0, 0.8)
	_dirty = true


func toggle_inventory() -> void:
	if _open == "inventory":
		close_all()
		return
	if _open != "":
		return
	inv_tab = "pack"
	_set_open("inventory")
	_rebuild_inventory()


## M: the map, straight away (and M again closes it).
func toggle_map() -> void:
	if _open == "inventory" and inv_tab == "map":
		close_all()
		return
	if _open != "" and _open != "inventory":
		return
	inv_tab = "map"
	if _open == "":
		_set_open("inventory")
	_rebuild_inventory()


## Shows one tab of the Tab menu: the pack and character, the map, or the weapon guide.
func show_inv_tab(tab: String) -> void:
	inv_tab = tab
	_inv_cols.visible = tab == "pack"
	_map_box.visible = tab == "map"
	_guide_scroll.visible = tab == "guide"
	_inv_title.text = {"pack": "PACK & CHARACTER", "map": "MAP", "guide": "WEAPON GUIDE"}.get(tab, "PACK")
	for k in _tab_btns:
		(_tab_btns[k] as Button).disabled = k == tab   # the tab you're on is greyed out
	if tab == "map":
		map_view.open(game)
	elif tab == "guide" and has_method("_rebuild_guide"):
		call("_rebuild_guide")


func toggle_pause() -> void:
	if _open == "pause":
		close_all()
		return
	_set_open("pause")
	for b in _host_only:
		(b as Control).visible = Net.is_host()
	# Playing alone: really pause. With friends the world has to keep going for them.
	var solo: bool = Net.players.size() <= 1
	if game and Net.is_host():
		game.save_campaign()
	get_tree().paused = solo
	if _leave_btn:
		_leave_btn.text = "Leave game"
	if _pause_note:
		_pause_note.text = ("Game paused. Your game is saved." if not game.replay else "Game paused.") if solo else "Other players are still in the woods. The world keeps moving while you're in this menu."
		if not Net.is_host():
			_pause_note.text += " Only %s (the host) can end the game or switch chapters." % Net.player_name(1)


func open_dialogue(npc_id: String) -> void:
	var start := Story.entry_for(npc_id, _ctx())
	if start == "" or not Story.NODES.has(start):
		var info: Dictionary = Story.NPCS.get(npc_id, {})
		message("%s has nothing to say right now." % str(info.get("name", npc_id)), DIM, 2.5)
		return
	dlg_npc = npc_id
	_set_open("dialogue")
	_show_node(start)


func open_shop(id: String) -> void:
	if not GameData.SHOPS.has(id):
		return
	shop_id = id
	shop_tab = "buy"
	_amounts.clear()
	_set_open("shop")
	_rebuild_shop()


func open_workbench() -> void:
	_amounts.clear()
	_set_open("workbench")
	_rebuild_bench()


# ================================================================ helpers
func _pf(obj, prop: String, def):
	if obj == null or not is_instance_valid(obj):
		return def
	var v = obj.get(prop)
	return def if v == null else v


func _gget(prop: String, def):
	if game == null or not is_instance_valid(game):
		return def
	var v = game.get(prop)
	return def if v == null else v


func _gcall(method: String, def):
	if game == null or not is_instance_valid(game) or not game.has_method(method):
		return def
	var v = game.call(method)
	return def if v == null else v


func _ctx() -> Dictionary:
	var c = _gcall("story_ctx", {})
	if typeof(c) != TYPE_DICTIONARY or not c.has("chapter"):
		return {"chapter": 0, "items": Profile.items, "progress": {}, "flags": {}}
	return c


func _refresh_player() -> void:
	var p = _gget("local_player", null)
	if p != null and is_instance_valid(p) and p.has_method("refresh_loadout"):
		p.refresh_loadout()


func _on_profile_changed() -> void:
	_dirty = true


func _label(text: String, size: int = 18, color: Color = TEXT, outline: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		l.add_theme_constant_override("outline_size", 5)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Long words go on the next line instead of making the whole menu wider than the screen.
func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _vbox(sep: int = 4) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _panel() -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _button(text: String, cb: Callable, enabled: bool = true, min_w: float = 96.0) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, 0)
	b.pressed.connect(cb)
	return b


func _bar(color: Color, w: float, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(w, h)
	b.max_value = 100.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	fg.set_corner_radius_all(2)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.set_meta("fill", fg)
	b.set_meta("color", color)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _place(c: Control, preset: Control.LayoutPreset, l: float, t: float, r: float, b: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _header(parent: Node, text: String) -> void:
	var l := _label(text, 17, ACCENT, false)
	parent.add_child(l)


func _item_name(id: String) -> String:
	if GameData.ITEMS.has(id):
		return str(GameData.ITEMS[id]["name"])
	return id


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 18
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.13, 0.13, 0.14, 0.95)
	normal.border_color = Color(0.32, 0.3, 0.27)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.18, 0.15, 0.97)
	hover.border_color = ACCENT
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.45, 0.32, 0.14, 0.97)
	pressed.border_color = ACCENT
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.08, 0.08, 0.09, 0.9)
	disabled.border_color = Color(0.2, 0.2, 0.2)
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", disabled)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", Color(1.0, 0.92, 0.75))
	th.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	th.set_color("font_disabled_color", "Button", Color(0.42, 0.4, 0.38))
	th.set_color("font_color", "Label", TEXT)
	return th


# ================================================================ build
const HEAT := preload("res://scripts/game/heat.gd")
var heat: Node              # the scope helmet's thermal view
var nv_layer: CanvasLayer   # night-vision goggles: green, grainy, under the rest of the HUD
var scope_view: ColorRect   # the rifle scope: black all round a circle, with crosshairs
var _hit_t := 0.0           # hit marker: time left, and whether that hit killed
var _hit_kill := false
var _head_t := 0.0          # "HEAD SHOT!" under the crosshair: time left
var _scoped := false        # in the scope only the hit marker is drawn, not the crosshair

const SCOPE_SHADER := """
shader_type canvas_item;
void fragment() {
	vec2 px = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (SCREEN_UV - 0.5) * px;   // pixels from the middle of the screen
	float r = length(p);
	float R = px.y * 0.46;
	float outside = smoothstep(R - 1.5, R + 1.5, r);
	float edge = smoothstep(R - 14.0, R, r) * 0.7;   // the dark rim of the lens
	float thin = 1.0 - smoothstep(0.6, 1.4, min(abs(p.x), abs(p.y)));
	float post = (abs(p.x) < 3.5 && abs(p.y) > R * 0.42) || (abs(p.y) < 3.5 && abs(p.x) > R * 0.42) ? 1.0 : 0.0;
	float lines = max(thin, post) * (1.0 - outside);
	float a = max(max(outside, edge), lines * 0.92);
	vec3 col = vec3(0.0);
	if (r < 2.6) { col = vec3(1.0, 0.25, 0.2); a = 1.0; }   // a red dot in the middle
	COLOR = vec4(col, a);
}
"""


var hit_markers := 0   # how many hit markers have flashed (the test robot counts them)
var head_shots := 0    # and how many of them were head shots


func hit_marker(kill: bool, head: bool = false) -> void:
	hit_markers += 1
	_hit_t = 0.22 if kill or head else 0.14
	_hit_kill = kill
	if head:
		head_shots += 1
		_head_t = 0.9
	else:
		_head_t = 0.0   # the next body hit isn't a head shot
	crosshair.queue_redraw()


func _draw_crosshair() -> void:
	var c := Vector2(20, 20)
	var shadow := Color(0, 0, 0, 0.55)
	var white := Color(1, 1, 1, 0.9)
	var gold := Color(1.0, 0.82, 0.2)
	if not _scoped:
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			crosshair.draw_line(c + d * 4.0, c + d * 10.0, shadow, 3.5)
			crosshair.draw_line(c + d * 4.0, c + d * 10.0, white, 1.6)
		crosshair.draw_circle(c, 2.0, shadow)
		crosshair.draw_circle(c, 1.2, white)
	if _hit_t > 0.0:
		var hc := Color(1.0, 0.3, 0.25) if _hit_kill else (gold if _head_t > 0.0 else Color(1, 1, 1))
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			crosshair.draw_line(c + d * 6.0, c + d * 13.0, shadow, 4.0)
			crosshair.draw_line(c + d * 6.0, c + d * 13.0, hc, 2.2)
	if _head_t > 0.0:
		var f := ThemeDB.fallback_font
		var col := gold
		col.a = clampf(_head_t / 0.3, 0.0, 1.0)
		var at := c + Vector2(-80, -19)   # just above the crosshair: the E prompt is below, chapter titles higher up
		crosshair.draw_string_outline(f, at, "HEAD SHOT!", HORIZONTAL_ALIGNMENT_CENTER, 160, 18, 5,
			Color(0, 0, 0, 0.7 * col.a))
		crosshair.draw_string(f, at, "HEAD SHOT!", HORIZONTAL_ALIGNMENT_CENTER, 160, 18, col)

# ---------------------------------------------------------------- weapon bar (top right)
var weapon_bar: HBoxContainer
var _wbar_ids: Array[String] = []
var _wbar_lit := ""
var _wicons := {}   # weapon id -> texture: the weapon's own 3D model, drawn once side-on as a silhouette
var _icon_shader: Shader


func weapon_bar_lit() -> String:
	return _wbar_lit


func _update_weapon_bar(p) -> void:
	if weapon_bar == null:
		return
	weapon_bar.visible = p != null
	if p == null:
		return
	var owned: Array[String] = p.owned_weapons()
	if owned != _wbar_ids:
		_wbar_ids = owned
		_clear(weapon_bar)
		for wid in owned:
			weapon_bar.add_child(_weapon_cell(wid))
		_wbar_lit = "-"
	for cell in weapon_bar.get_children():
		if cell.has_meta("ammo"):
			var n := _weapon_ammo(str(cell.get_meta("wid")))
			var al: Label = cell.get_meta("ammo")
			al.text = str(n)
			al.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35) if n <= 0 else DIM)
	var lit := str(p.weapon_id)
	if lit == _wbar_lit:
		return
	_wbar_lit = lit
	for cell in weapon_bar.get_children():
		var on: bool = str(cell.get_meta("wid", "")) == lit
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.05, 0.05, 0.62 if on else 0.4)
		sb.border_color = ACCENT if on else Color(1, 1, 1, 0.12)
		sb.set_border_width_all(2 if on else 1)
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(3)
		(cell as PanelContainer).add_theme_stylebox_override("panel", sb)
		var icon: TextureRect = cell.get_meta("icon")
		(icon.material as ShaderMaterial).set_shader_parameter("tint", ACCENT if on else Color(TEXT.r, TEXT.g, TEXT.b, 0.7))
		var num: Label = cell.get_meta("num")
		num.add_theme_color_override("font_color", ACCENT if on else DIM)


func _weapon_cell(wid: String) -> PanelContainer:
	var cell := PanelContainer.new()
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.custom_minimum_size = Vector2(46, 58)
	cell.set_meta("wid", wid)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(v)
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = _weapon_icon(wid)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(40, 32)
	var m := ShaderMaterial.new()
	m.shader = _icon_shader
	icon.material = m
	v.add_child(icon)
	# bottom line: the number key, and for guns and the bow how much ammo you have (red when out)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	var num := _label(str(GameData.weapon_key(wid)), 16, DIM)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(num)
	if GameData.WEAPONS[wid].has("ammo"):
		cell.custom_minimum_size = Vector2(58, 58)
		var am := _label("", 13, DIM)
		am.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(am)
		cell.set_meta("ammo", am)
	cell.set_meta("icon", icon)
	cell.set_meta("num", num)
	return cell


func _weapon_ammo(wid: String) -> int:
	var w: Dictionary = GameData.WEAPONS[wid]
	var reserve := Profile.count(str(w.get("ammo", "")))
	return reserve if str(w.get("kind", "")) == "bow" else reserve + int(Profile.mags.get(wid, 0))


func _weapon_icon(wid: String) -> Texture2D:
	if _wicons.has(wid):
		return _wicons[wid]
	if _icon_shader == null:
		_icon_shader = Shader.new()
		_icon_shader.code = """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(1.0);
void fragment() {
	float a = 0.0;
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			a = max(a, texture(TEXTURE, UV + vec2(float(i), float(j)) * TEXTURE_PIXEL_SIZE * 2.5).a);
		}
	}
	COLOR = vec4(tint.rgb, smoothstep(0.02, 0.5, a) * tint.a);
}
"""
	var sv := SubViewport.new()
	sv.size = Vector2i(184, 128)
	sv.transparent_bg = true
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(sv)
	var model: Node3D = Models.weapon_view(wid, false)["root"]
	if model.has_meta("fire"):
		(model.get_meta("fire") as Node).free()
		model.remove_meta("fire")
	for c in model.get_children():
		if c.has_meta("hand"):
			c.free()
	sv.add_child(model)
	# side on, muzzle to the right, fitted to the model's size
	var box := _model_box(model, Transform3D.IDENTITY)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(box.size.y * 1.15, box.size.z * 1.15 * 128.0 / 184.0)
	sv.add_child(cam)
	var c3 := box.get_center()
	cam.look_at_from_position(c3 + Vector3(3.0, 0, 0), c3, Vector3.UP)
	cam.current = true
	var tex := sv.get_texture()
	_wicons[wid] = tex
	return tex


static func _model_box(n: Node3D, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.get_children():
		if not c is Node3D:
			continue
		var cx: Transform3D = xf * (c as Node3D).transform
		var b := AABB()
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			b = cx * (c as MeshInstance3D).mesh.get_aabb()
		else:
			b = _model_box(c as Node3D, cx)
			if b.size == Vector3.ZERO:
				continue
		out = b if first else out.merge(b)
		first = false
	return out


func set_night_vision(on: bool, warm: bool = false) -> void:
	if nv_layer and nv_layer.visible != on:
		nv_layer.visible = on
	if heat and heat.on != warm:
		heat.set_on(warm)


func _build_night_vision() -> void:
	heat = HEAT.new()
	heat.name = "Heat"
	heat.game = game
	add_child(heat)
	nv_layer = CanvasLayer.new()
	nv_layer.layer = 5
	nv_layer.visible = false
	add_child(nv_layer)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	l = 1.0 - exp(-l * 3.2);
	float n = fract(sin(dot(floor(SCREEN_UV * vec2(480.0, 270.0)) + floor(TIME * 24.0) * 7.1, vec2(12.9898, 78.233))) * 43758.5453);
	l = l * 0.92 + (n - 0.5) * 0.07 + 0.03;
	vec2 d = (SCREEN_UV - 0.5) * vec2(1.5, 1.0);
	float vig = smoothstep(0.78, 0.42, length(d));
	float lines = 0.94 + 0.06 * sin(SCREEN_UV.y * 540.0);
	COLOR = vec4(vec3(0.3, 1.0, 0.4) * l * vig * lines, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	nv_layer.add_child(r)


func _build() -> void:
	_build_night_vision()
	root = Control.new()
	root.name = "HudRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# fear / hurt vignette
	vignette = ColorRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	vig_mat = ShaderMaterial.new()
	vig_mat.shader = sh
	vignette.material = vig_mat
	root.add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# creature name tags and health bars (under everything else)
	tags = Control.new()
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tags)
	tags.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tags.draw.connect(_draw_tags)
	tags.draw.connect(_draw_boss_bar)

	# compass
	compass = Control.new()
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(compass)
	_place(compass, Control.PRESET_CENTER_TOP, -320, 10, 320, 74)
	compass.draw.connect(_draw_compass)

	# top-left: clock, chapter, objectives
	var tl := _vbox(2)
	_top_left = tl
	root.add_child(tl)
	_place(tl, Control.PRESET_TOP_LEFT, 22, 14, 560, 240)
	clock_label = _label("", 26, TEXT)
	tl.add_child(clock_label)
	chapter_label = _label("", 17, ACCENT)
	tl.add_child(chapter_label)
	obj_box = _vbox(2)
	tl.add_child(obj_box)
	next_label = _label("", 20, Color(1.0, 0.85, 0.35))
	next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next_label.custom_minimum_size = Vector2(340, 0)
	next_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN   # stay left of the story box
	tl.add_child(next_label)

	# messages
	msg_box = _vbox(3)
	msg_box.z_index = 20   # stay readable on top of the pack and shop panels
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(msg_box)
	_place(msg_box, Control.PRESET_TOP_LEFT, 22, 250, 620, 470)

	# bottom-left: survival bars
	bars_box = _vbox(5)
	bars_box.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bars_box)
	_place(bars_box, Control.PRESET_BOTTOM_LEFT, 22, -190, 380, -22)
	bars_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_add_bar("health", "HEALTH", Color(0.82, 0.22, 0.2))
	_add_bar("stamina", "STAMINA", Color(0.86, 0.8, 0.42))
	_add_bar("hunger", "HUNGER", Color(0.78, 0.52, 0.26))
	_add_bar("thirst", "THIRST", Color(0.32, 0.62, 0.92))
	_add_bar("battery", "BATTERY", Color(0.92, 0.92, 0.65))

	# bottom-right: weapon
	weapon_box = _vbox(1)
	weapon_box.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(weapon_box)
	_place(weapon_box, Control.PRESET_BOTTOM_RIGHT, -420, -170, -24, -20)
	weapon_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	weapon_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	weapon_label = _label("", 20, TEXT)
	ammo_label = _label("", 34, TEXT)
	status_label = _label("", 16, ACCENT)
	flare_label = _label("", 15, DIM)
	hint_label = _label("F light   G flare   V molotov   T rock   H heal   TAB pack", 13, DIM)
	for l in [weapon_label, ammo_label, status_label, flare_label, hint_label]:
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		weapon_box.add_child(l)

	# top-right: team
	team_box = _vbox(4)
	root.add_child(team_box)
	_place(team_box, Control.PRESET_TOP_RIGHT, -290, 84, -22, 388)

	# top-right: a picture of every weapon you own, with its number key; the one in your hands lights up
	weapon_bar = HBoxContainer.new()
	weapon_bar.add_theme_constant_override("separation", 4)
	weapon_bar.alignment = BoxContainer.ALIGNMENT_END
	weapon_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(weapon_bar)
	_place(weapon_bar, Control.PRESET_TOP_RIGHT, -520, 12, -22, 72)
	weapon_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	team_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	# centre
	crosshair = Control.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crosshair)
	_place(crosshair, Control.PRESET_CENTER, -20, -20, 20, 20)
	crosshair.draw.connect(_draw_crosshair)
	scope_view = ColorRect.new()
	scope_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_view.visible = false
	root.add_child(scope_view)
	scope_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ssh := Shader.new()
	ssh.code = SCOPE_SHADER
	var smat := ShaderMaterial.new()
	smat.shader = ssh
	scope_view.material = smat
	root.move_child(scope_view, 0)   # under everything else on the HUD
	prompt_label = _label("", 19, TEXT)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(prompt_label)
	_place(prompt_label, Control.PRESET_CENTER, -340, 36, 340, 66)
	prompt_bar = _bar(ACCENT, 260, 14)
	root.add_child(prompt_bar)
	_place(prompt_bar, Control.PRESET_CENTER, -130, 72, 130, 86)
	hidden_label = _label("HIDDEN IN THE BRUSH", 16, GOOD)
	hidden_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hidden_label)
	_place(hidden_label, Control.PRESET_CENTER_BOTTOM, -220, -118, 220, -94)
	water_label = _label("IN WATER: your scent trail is broken", 15, Color(0.5, 0.75, 1.0))
	water_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(water_label)
	_place(water_label, Control.PRESET_CENTER_BOTTOM, -240, -90, 240, -66)
	down_label = _label("", 28, BAD)
	down_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(down_label)
	_place(down_label, Control.PRESET_CENTER, -420, -150, 420, -60)

	# narration box
	narr_panel = _panel()
	narr_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(narr_panel)
	_place(narr_panel, Control.PRESET_CENTER_TOP, -420, 88, 420, 160)
	narr_label = _label("", 19, Color(0.95, 0.9, 0.8), false)
	narr_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	narr_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	narr_label.custom_minimum_size = Vector2(800, 0)
	narr_panel.add_child(narr_label)
	narr_panel.visible = false

	# big cinematic title
	title_box = _vbox(4)
	root.add_child(title_box)
	_place(title_box, Control.PRESET_CENTER, -560, -190, 560, -40)
	title_label = _label("", 64, Color(0.97, 0.93, 0.85))
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_constant_override("outline_size", 10)
	subtitle_label = _label("", 24, ACCENT)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_box.add_child(title_label)
	title_box.add_child(subtitle_label)
	title_box.visible = false

	# jumpscare flash
	flash_rect = ColorRect.new()
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(0, 0, 0, 0)
	root.add_child(flash_rect)
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_dialogue()
	_build_shop()
	_build_bench()
	_build_inventory()
	_build_pause()
	_build_ending()
	_hide_panels()


func _add_bar(key: String, title: String, color: Color) -> void:
	var row := _hbox(8)
	var l := _label(title, 13, DIM)
	l.custom_minimum_size = Vector2(76, 0)
	var b := _bar(color, 210, 9)
	var v := _label("", 13, TEXT)
	v.custom_minimum_size = Vector2(60, 0)
	row.add_child(l)
	row.add_child(b)
	row.add_child(v)
	bars_box.add_child(row)
	bars[key] = {"bar": b, "val": v, "row": row}


func _build_dialogue() -> void:
	dlg_panel = _panel()
	dlg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dlg_panel)
	_place(dlg_panel, Control.PRESET_CENTER_BOTTOM, -480, -300, 480, -34)
	dlg_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := _vbox(10)
	dlg_panel.add_child(v)
	var head := _hbox(14)
	dlg_name = _label("", 25, ACCENT, false)
	dlg_role = _label("", 15, DIM, false)
	dlg_role.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(dlg_name)
	head.add_child(dlg_role)
	v.add_child(head)
	dlg_text = _label("", 20, TEXT, false)
	dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_text.custom_minimum_size = Vector2(920, 70)
	v.add_child(dlg_text)
	dlg_choices = _vbox(5)
	v.add_child(dlg_choices)
	v.add_child(_label("Click anywhere or press SPACE to keep reading.  When there are answers, click one.  Esc closes.", 16, ACCENT, false))


func _build_shop() -> void:
	shop_panel = _panel()
	root.add_child(shop_panel)
	_place(shop_panel, Control.PRESET_CENTER, -470, -310, 470, 310)
	shop_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	shop_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := _vbox(10)
	shop_panel.add_child(v)
	var head := _hbox(10)
	shop_title = _label("", 28, ACCENT, false)
	shop_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_money = _label("", 24, GOOD, false)
	head.add_child(shop_title)
	head.add_child(shop_money)
	v.add_child(head)
	var tabs := _hbox(6)
	shop_buy_btn = _button("Buy", func():
		shop_tab = "buy"
		_dirty = true, true, 120)
	shop_sell_btn = _button("Sell", func():
		shop_tab = "sell"
		_dirty = true, true, 120)
	tabs.add_child(shop_buy_btn)
	tabs.add_child(shop_sell_btn)
	v.add_child(tabs)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(900, 440)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	shop_list = _vbox(6)
	shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(shop_list)
	var foot := _hbox()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(_button("Leave  (Esc)", close_all, true, 140))
	v.add_child(foot)


func _build_bench() -> void:
	bench_panel = _panel()
	root.add_child(bench_panel)
	_place(bench_panel, Control.PRESET_CENTER, -470, -300, 470, 300)
	bench_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bench_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := _vbox(10)
	bench_panel.add_child(v)
	v.add_child(_label("WORKBENCH", 28, ACCENT, false))
	v.add_child(_label("Craft gear from what you've gathered. Raw meat cooks on the stove here.", 15, DIM, false))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(900, 440)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	bench_list = _vbox(8)
	bench_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(bench_list)
	var foot := _hbox()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(_button("Close  (Esc)", close_all, true, 140))
	v.add_child(foot)


func _build_inventory() -> void:
	inv_panel = _panel()
	root.add_child(inv_panel)
	_place(inv_panel, Control.PRESET_CENTER, -640, -340, 640, 340)
	inv_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	inv_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := _vbox(10)
	inv_panel.add_child(v)
	var head := _hbox()
	_inv_title = _label("PACK & CHARACTER", 28, ACCENT, false)
	_inv_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_inv_title)
	for tab: Array in [["pack", "Pack"], ["map", "Map  (M)"], ["guide", "Weapon guide"]]:
		var tb := _button(str(tab[1]), show_inv_tab.bind(str(tab[0])), true, 130)
		_tab_btns[str(tab[0])] = tb
		head.add_child(tb)
	head.add_child(_button("Close  (Tab)", close_all, true, 140))
	v.add_child(head)
	# the map: drawn from the valley itself, with a key beside it
	var mb := _hbox(18)
	_map_box = mb
	v.add_child(mb)
	map_view = MAP_VIEW.new()
	map_view.custom_minimum_size = Vector2(600, 600)
	mb.add_child(map_view)
	var key := _vbox(8)
	mb.add_child(key)
	key.add_child(_label("KEY", 20, ACCENT, false))
	for line: Array in [["You (the arrow points the way you face)", Color(1, 1, 1), "arrow"], ["Your friends", Color(0.45, 0.75, 1.0), "dot"],
			["NEXT: where to go, and how far", Color(1.0, 0.82, 0.25), "dot"], ["A body to skin (money at Mae's)", Color(1.0, 0.82, 0.25), "dot"],
			["Signal fire (orange once it's lit)", Color(1.0, 0.55, 0.15), "dot"], ["Steel traps (red: something's caught)", Color(0.8, 0.84, 0.9), "dot"], ["Cabin with a bed (rest here)", Color(0.62, 0.4, 0.24), "box"],
			["Other building", Color(0.45, 0.3, 0.2), "box"], ["Railway", Color(0.55, 0.5, 0.45), "line"], ["Road", Color(0.78, 0.68, 0.48), "line"],
			["River", Color(0.22, 0.42, 0.6), "line"]]:
		var row := _hbox(10)
		var sw := _KeySwatch.new()
		sw.col = line[1]
		sw.shape = str(line[2])
		sw.custom_minimum_size = Vector2(22, 22)
		row.add_child(sw)
		row.add_child(_label(str(line[0]), 16, TEXT, false))
		key.add_child(row)
	var tip := _label("North is up, like the compass. M opens and closes the map.", 14, DIM, false)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(380, 0)
	key.add_child(tip)
	# the weapon guide
	var gs := ScrollContainer.new()
	gs.custom_minimum_size = Vector2(1220, 600)
	gs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(gs)
	_guide_scroll = gs
	guide_box = _vbox(10)
	guide_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gs.add_child(guide_box)
	var cols := _hbox(18)
	_inv_cols = cols
	v.add_child(cols)
	var lists: Array = []
	for i in range(3):
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(395, 560)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		cols.add_child(sc)
		var col := _vbox(6)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(col)
		lists.append(col)
	inv_items = lists[0]
	inv_gear = lists[1]
	inv_char = lists[2]


func _build_pause() -> void:
	pause_panel = _panel()
	root.add_child(pause_panel)
	_place(pause_panel, Control.PRESET_CENTER, -500, -270, 500, 270)
	pause_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pause_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var cols := _hbox(36)
	pause_panel.add_child(cols)
	var v := _vbox(10)
	cols.add_child(v)
	var keys := _vbox(4)
	cols.add_child(keys)
	keys.add_child(_label("CONTROLS", 22, ACCENT, false))
	for line in [["W A S D", "Move"], ["Mouse", "Look"], ["Shift", "Sprint"], ["C", "Crouch / sneak (hide in bushes)"],
			["Space", "Jump"], ["Left click", "Shoot / swing (hold for bow)"], ["Right click / Q", "Aim (the rifle: its scope). Click again to stop"],
			["R", "Reload"], ["1-9, wheel", "Switch weapon (its number is under its picture, top right)"], ["F", "Flashlight"], ["N", "Night-vision goggles. Scope helmet: on, night vision, thermal, off"], ["E", "Talk, open, search, skin, drink, revive"],
			["G", "Throw flare"], ["V", "Throw molotov"], ["T", "Throw rock (distraction)"], ["H", "Quick heal"], ["X", "Chalk arrow (in the Deep Line)"], ["Y", "Set a steel trap (E picks it up)"], ["Tab", "Pack, gear, skills, weapon guide"], ["M", "Map"], ["Esc", "This menu"]]:
		var row := _hbox(10)
		var k := _label(str(line[0]), 15, ACCENT, false)
		k.custom_minimum_size = Vector2(110, 0)
		row.add_child(k)
		row.add_child(_label(str(line[1]), 15, TEXT, false))
		keys.add_child(row)
	v.add_child(_label("PAUSED", 34, ACCENT, false))
	v.add_child(_label("%s version %s" % [Settings.game_name(), GameData.GAME_VERSION], 14, DIM, false))
	_pause_note = _label("", 14, DIM, false)
	_pause_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_note.custom_minimum_size = Vector2(480, 0)
	v.add_child(_pause_note)
	v.add_child(_button("Resume", close_all, true, 480))
	v.add_child(_button("I'm stuck! Get me out", func() -> void:
		close_all()
		var me: Player = game.local_player if game else null
		var went := me.unstick() if me else ""
		if went != "":
			message({"inside": "Moved you to a free spot in here.", "near": "Moved you out to open ground.",
				"back": "Moved you back to where you were walking.",
				"town": "Nowhere open nearby, so you're back in town."}[went], Color(0.6, 1.0, 0.6))
		elif me and me.riding:
			message("You're on the train: hold on until it stops!", Color(1.0, 0.85, 0.5))
		elif me and me.downed:
			message("You're down: a friend can help you up, or you'll wake up back in town.", Color(1.0, 0.85, 0.5)), true, 480))
	v.add_child(_slider_row("Mouse sensitivity", 0.0005, 0.006, Settings.mouse_sensitivity, func(x: float):
		Settings.mouse_sensitivity = x))
	var hold := CheckBox.new()
	hold.text = "Hold right click to aim (for a mouse; off = click to zoom in, click again to zoom out)"
	hold.button_pressed = Settings.hold_to_aim
	hold.focus_mode = Control.FOCUS_NONE
	hold.toggled.connect(func(on: bool):
		Settings.hold_to_aim = on
		Settings.save())
	v.add_child(hold)
	var gore_cb := CheckBox.new()
	gore_cb.text = "Blood and gore: wounds, blood trails and kill scenes (untick for the little ones)"
	gore_cb.button_pressed = Settings.blood
	gore_cb.focus_mode = Control.FOCUS_NONE
	gore_cb.toggled.connect(func(on: bool):
		Settings.blood = on
		Settings.save()
		if game and game.has_method("blood_toggled"):
			game.blood_toggled(on))
	v.add_child(gore_cb)
	var talk_cb := CheckBox.new()
	talk_cb.text = "Voices: people say their lines out loud (the words are always on the screen)"
	talk_cb.button_pressed = Settings.voices
	talk_cb.focus_mode = Control.FOCUS_NONE
	talk_cb.toggled.connect(func(on: bool):
		Settings.voices = on
		Settings.save())
	v.add_child(talk_cb)
	v.add_child(_slider_row("Volume", 0.0, 1.0, Settings.master_volume, func(x: float):
		Settings.master_volume = x
		Settings.apply_audio()))
	v.add_child(_slider_row("Music", 0.0, 1.0, Settings.music_volume, func(x: float):
		Settings.music_volume = x
		Settings.apply_audio()))
	var lobby := _button("Save & return to lobby", func():
		Profile.save_profile()
		if Net.is_host():
			if game and game.has_method("save_campaign"):
				game.save_campaign()
			Net.return_to_lobby(), true, 480)
	_host_only.append(lobby)
	v.add_child(lobby)
	var leave_btn := _button("Leave game", func(): pass, true, 480)
	leave_btn.pressed.connect(func():
		if Net.is_host() and Net.players.size() > 1 and leave_btn.text == "Leave game":
			leave_btn.text = "This ends the game for everyone. Click again to leave."
			return
		Profile.save_profile()
		if Net.is_host() and game and game.has_method("save_campaign"):
			game.save_campaign()
		Net.leave())
	_leave_btn = leave_btn
	v.add_child(leave_btn)
	v.add_child(_button("Quit to desktop", func():
		Profile.save_profile()
		if Net.is_host() and game and game.has_method("save_campaign"):
			game.save_campaign()
		get_tree().quit(), true, 480))


func _build_ending() -> void:
	ending_panel = _panel()
	root.add_child(ending_panel)
	_place(ending_panel, Control.PRESET_CENTER, -440, -300, 440, 300)
	ending_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ending_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	ending_panel.visible = false
	var v := _vbox(14)
	ending_panel.add_child(v)
	var t := _label("THE END", 54, ACCENT, false)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	ending_title = t
	ending_text = _label("", 18, TEXT, false)
	ending_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ending_text.custom_minimum_size = Vector2(820, 0)
	v.add_child(ending_text)
	var credit := _label("Thanks for playing %s! Made by our family, with Claude." % Settings.game_name(), 15, DIM, false)
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(credit)
	var row := _hbox(16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(_button("Keep exploring", close_all, true, 260))
	row.add_child(_button("Back to the menu", func() -> void:
		Profile.save_profile()
		if Net.is_host() and game and game.has_method("save_campaign"):
			game.save_campaign()
		Net.leave(), true, 260))


## The end of the story: the screen goes black, then the ending.
func show_ending(text: String, title: String = "THE END") -> void:
	if ending_panel == null:
		return
	ending_text.text = text
	if ending_title:
		ending_title.text = title
	if flash_rect:
		flash_rect.color = Color(0, 0, 0, 1)
	_set_open("ending")
	Sfx.play("dawn", -2.0, 0.9)


func fade_out(secs: float) -> void:
	if flash_rect == null:
		return
	var tw := create_tween()
	tw.tween_property(flash_rect, "color", Color(0, 0, 0, 1), secs)


func fade_in(secs: float) -> void:
	if flash_rect == null:
		return
	var tw := create_tween()
	tw.tween_property(flash_rect, "color", Color(0, 0, 0, 0), secs)


# ================================================================ creature tags
## How dangerous each creature is, as a level you can compare with your own.
const DANGER := {"squirrel": 1, "deer": 1, "tailypo": 1, "coyote": 2, "fairy": 2, "bobcat": 3, "dwarf": 3, "grey": 4, "chupacabra": 5,
	"grafton": 6, "bladenboro": 5,
	"bear": 6, "hidebehind": 5, "witch": 7, "mothman": 8, "bigfoot": 9, "wendigo": 10}


func _draw_tags() -> void:
	var cam = _gget("camera", null)
	var lp = _gget("local_player", null)
	if cam == null or not is_instance_valid(cam) or lp == null or not is_instance_valid(lp) or not (cam is Camera3D):
		return
	var camera: Camera3D = cam
	var cp := camera.global_position
	var crs = _gget("creatures", {})
	if typeof(crs) != TYPE_DICTIONARY:
		return
	var font := ThemeDB.fallback_font
	var my_lv := Profile.level
	for cid in crs:
		var c = crs[cid]
		if not is_instance_valid(c) or not c.visible:
			continue
		var cr: Creature = c
		if cr.state == Creature.DEAD:
			continue
		var head := cr.global_position + Vector3(0, float(cr.cfg.get("height", 1.0)) + 0.45, 0)
		var dist := cp.distance_to(head)
		var hurt := cr.hp < cr.max_hp - 0.5
		if dist > (34.0 if hurt else 24.0) or camera.is_position_behind(head):
			continue
		if not game.line_of_sight(cp, head):
			continue
		# the Beast in the dark is only its eyes: no name over it until a light is on it, or it's close
		if cr.type == "bladenboro" and dist > 7.0 and int(game.light_on(cr)["count"]) == 0:
			continue
		var sp := camera.unproject_position(head)
		var a := clampf(1.0 - (dist - 14.0) / 20.0, 0.25, 1.0)
		var lv: int = int(cr.cfg.get("danger", DANGER.get(cr.type, 3)))
		var col := Color(0.55, 0.9, 0.5)          # easy for you
		if cr.group == "prey":
			pass
		elif lv >= my_lv + 3 or cr.group == "stalker" or cr.type == "mothman":
			col = Color(1.0, 0.35, 0.3)           # run, or bring fire
		elif lv >= my_lv:
			col = Color(1.0, 0.8, 0.3)            # a fair fight
		col.a = a
		var title := "Lv %d  %s" % [lv, str(cr.cfg.get("name", cr.type))]
		var fs := 14
		var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		tags.draw_string_outline(font, sp + Vector2(-tw * 0.5, -10), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8 * a))
		tags.draw_string(font, sp + Vector2(-tw * 0.5, -10), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		var bw := 70.0
		var frac := clampf(cr.hp / maxf(cr.max_hp, 1.0), 0.0, 1.0)
		tags.draw_rect(Rect2(sp + Vector2(-bw * 0.5 - 1, -5), Vector2(bw + 2, 8)), Color(0, 0, 0, 0.7 * a))
		var hc := Color(0.85, 0.15, 0.12, a) if frac < 0.35 else Color(0.85, 0.75, 0.2, a) if frac < 0.7 else Color(0.35, 0.85, 0.35, a)
		tags.draw_rect(Rect2(sp + Vector2(-bw * 0.5, -4), Vector2(bw * frac, 6)), hc)


## Cryptid Forest 2: a boss's name and health across the top of the screen (the Snallygaster), while it's
## awake and anywhere near. boss_cid is the one showing (0: none).
var boss_cid := 0


func boss_now() -> Creature:
	var crs = _gget("creatures", {})
	var lp = _gget("local_player", null)
	if typeof(crs) != TYPE_DICTIONARY or lp == null or not is_instance_valid(lp):
		return null
	for cid in crs:
		var c = crs[cid]
		if not is_instance_valid(c) or c.state == Creature.DEAD or not bool(c.cfg.get("boss", false)):
			continue
		if c.has_method("boss_awake") and not c.call("boss_awake"):
			continue
		if (c as Creature).global_position.distance_to((lp as Node3D).global_position) < 220.0:
			return c
	return null


func _draw_boss_bar() -> void:
	var boss := boss_now()
	boss_cid = boss.cid if boss else 0
	if boss == null:
		return
	var font := ThemeDB.fallback_font
	var w := tags.size.x
	var bw := minf(560.0, w * 0.5)
	var x := (w - bw) * 0.5
	var y := 92.0
	var title := str(boss.cfg.get("name", boss.type)).to_upper()
	var fs := 20
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	tags.draw_string_outline(font, Vector2((w - tw) * 0.5, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.85))
	tags.draw_string(font, Vector2((w - tw) * 0.5, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.82, 0.5))
	var frac := clampf(boss.hp / maxf(boss.max_hp, 1.0), 0.0, 1.0)
	tags.draw_rect(Rect2(x - 2, y + 8, bw + 4, 16), Color(0, 0, 0, 0.75))
	tags.draw_rect(Rect2(x, y + 10, bw * frac, 12), Color(0.9, 0.3, 0.15))
	tags.draw_rect(Rect2(x, y + 10, bw * frac, 4), Color(1.0, 0.55, 0.3))


func _slider_row(title: String, lo: float, hi: float, value: float, cb: Callable) -> Control:
	var row := _hbox(10)
	var l := _label(title, 16, TEXT, false)
	l.custom_minimum_size = Vector2(170, 0)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = value
	s.custom_minimum_size = Vector2(300, 24)
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(cb)
	row.add_child(l)
	row.add_child(s)
	return row


# ================================================================ open / close
func _hide_panels() -> void:
	if _open == "dialogue":
		Voices.hush()   # (they stop when you walk off)
	for pnl in [dlg_panel, shop_panel, bench_panel, inv_panel, pause_panel, ending_panel]:
		if pnl:
			(pnl as Control).visible = false


func _show_quest(on: bool) -> void:
	for n: Control in [chapter_label, obj_box, next_label]:
		if n:
			n.modulate.a = 1.0 if on else 0.0


func _set_open(which: String) -> void:
	_hide_panels()
	_open = which
	_opened_at = Time.get_ticks_msec()
	if msg_box:
		msg_box.visible = which == "dialogue"   # the wide panels would sit on top of the messages
	_show_quest(which == "" or which == "dialogue")   # and the chapter's goals in the corner would show through them
	match which:
		"dialogue":
			dlg_panel.visible = true
		"shop":
			shop_panel.visible = true
		"workbench":
			bench_panel.visible = true
		"inventory":
			inv_panel.visible = true
		"pause":
			pause_panel.visible = true
		"ending":
			ending_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _rebuild_open_panel() -> void:
	match _open:
		"shop":
			_rebuild_shop()
		"workbench":
			_rebuild_bench()
		"inventory":
			_rebuild_inventory()


## This key or click is used up. (If what it did closed the whole game screen there's no viewport left to tell,
## and a finished app crashes on that instead of saying so.)
func _handled() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if _open == "":
		return
	if not (event is InputEventKey or event is InputEventMouseButton):
		return
	if not event.is_pressed() or event.is_echo():
		return
	if Time.get_ticks_msec() - _opened_at < 250:
		return
	if event.is_action_pressed("pause"):
		close_all()
		_handled()
		return
	match _open:
		"inventory":
			if event.is_action_pressed("inventory"):
				close_all()
				_handled()
			elif event.is_action_pressed("map"):
				toggle_map()
				_handled()
		"shop", "workbench":
			if event.is_action_pressed("interact") or event.is_action_pressed("inventory"):
				close_all()
				_handled()
		"dialogue":
			# a plain left click anywhere moves the conversation on (answer buttons handle their own clicks)
			if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
					and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (_typing or _dlg_choices_shown.is_empty()):
				_advance()
				_handled()
				return
			if event is InputEventKey:
				var k: int = (event as InputEventKey).physical_keycode
				if k >= KEY_1 and k <= KEY_5:
					var i := k - KEY_1
					if not _typing and i < _dlg_choices_shown.size():
						_choose(_dlg_choices_shown[i])
					_handled()
					return
				if event.is_action_pressed("interact") or k == KEY_SPACE or k == KEY_ENTER:
					_advance()
					_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _open != "dialogue":
		return
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if Time.get_ticks_msec() - _opened_at < 250:
			return
		_advance()
		_handled()


# ================================================================ per-frame update
func _process(delta: float) -> void:
	_t += delta
	if game == null or root == null:
		return
	var p = _gget("local_player", null)
	if p != null and not is_instance_valid(p):
		p = null
	_update_effects(delta, p)
	compass.queue_redraw()
	tags.queue_redraw()
	_update_bars(p)
	_update_center(p)
	# messages and story text wait while a solo game is paused, so nothing is missed
	var live := 0.0 if get_tree().paused else delta
	_update_messages(live if msg_box.visible else 0.0)   # hidden behind a shop: keep them for later
	_update_narration(live)
	_update_dialogue(delta)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.1
		_update_slow(p)
	_team_t -= delta
	if _team_t <= 0.0:
		_team_t = 0.5
		_update_team()
		_update_objectives()
		var ns = _gcall("next_step", {})
		if next_label and typeof(ns) == TYPE_DICTIONARY:
			next_label.text = ("NEXT:  " + str(ns.get("text", ""))) if ns.has("text") else ""
		# messages sit just under the goals and the NEXT line, however long those get
		if _top_left and msg_box:
			var y := maxf(250.0, _top_left.position.y + _top_left.size.y + 12.0)
			msg_box.offset_top = y
			msg_box.offset_bottom = y + 220.0
	_freshen()


## The open panel again, when something in it changed. (Not while the mouse button is down: a row rebuilt under it
## would lose the click, or stop a held + or -.)
func _freshen() -> void:
	if _dirty and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dirty = false
		_rebuild_open_panel()


func _update_effects(delta: float, p) -> void:
	var threat: float = float(_gget("threat", 0.0))
	var chase: float = float(_gget("chase", 0.0))
	var lowhp := 0.0
	if p != null:
		var hp: float = float(_pf(p, "hp", 100.0))
		var mx: float = maxf(float(_pf(p, "max_hp", 100.0)), 1.0)
		lowhp = clampf(1.0 - (hp / mx) * 2.5, 0.0, 1.0)
		if bool(_pf(p, "downed", false)):
			lowhp = 1.0
	_hurt = maxf(0.0, _hurt - delta * 1.4)
	vig_mat.set_shader_parameter("threat", clampf(threat, 0.0, 1.0))
	vig_mat.set_shader_parameter("chase", clampf(chase, 0.0, 1.0))
	vig_mat.set_shader_parameter("hurt", _hurt)
	vig_mat.set_shader_parameter("lowhp", lowhp)
	if _shake > 0.0:
		_shake -= delta
		var k := clampf(_shake / 0.45, 0.0, 1.0)
		root.position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 14.0 * k
	elif root.position != Vector2.ZERO:
		root.position = Vector2.ZERO


func _update_bars(p) -> void:
	if p == null:
		bars_box.visible = false
		return
	bars_box.visible = true
	var hp: float = float(_pf(p, "hp", 0.0))
	var mhp: float = float(_pf(p, "max_hp", 100.0))
	_set_bar("health", hp, mhp, "%d" % int(ceilf(hp)))
	var st: float = float(_pf(p, "stamina", 0.0))
	var stm: float = float(_pf(p, "stamina_max", 100.0))
	_set_bar("stamina", st, stm, "%d%%" % int(100.0 * st / maxf(stm, 1.0)))
	# Hunger and thirst only exist on Hard difficulty.
	var surv = game.get("survival_on")
	var survival := surv == null or bool(surv)
	(bars["hunger"]["row"] as Control).visible = survival
	(bars["thirst"]["row"] as Control).visible = survival
	var hu: float = float(_pf(p, "hunger", 100.0))
	_set_bar("hunger", hu, 100.0, "%d%%" % int(hu))
	var th: float = float(_pf(p, "thirst", 100.0))
	_set_bar("thirst", th, 100.0, "%d%%" % int(th))
	var bat: float = float(_pf(p, "battery", 0.0))
	var on: bool = bool(_pf(p, "flashlight_on", false))
	_set_bar("battery", bat, 100.0, "%s %d%%" % ["ON" if on else "OFF", int(bat)])


func _set_bar(key: String, v: float, mx: float, text: String) -> void:
	var e: Dictionary = bars[key]
	var b: ProgressBar = e["bar"]
	var m := maxf(mx, 1.0)
	b.max_value = m
	b.value = clampf(v, 0.0, m)
	var fg: StyleBoxFlat = b.get_meta("fill")
	var c: Color = b.get_meta("color")
	if v / m < 0.2:
		fg.bg_color = c.lerp(BAD, 0.5 + 0.5 * sin(_t * 9.0))
	else:
		fg.bg_color = c
	(e["val"] as Label).text = text


func _update_center(p) -> void:
	var ui := _open != ""
	if p == null:
		crosshair.visible = false
		scope_view.visible = false
		prompt_label.visible = false
		prompt_bar.visible = false
		hidden_label.visible = false
		water_label.visible = false
		down_label.visible = false
		return
	var downed: bool = bool(_pf(p, "downed", false))
	var scoped: bool = bool(_pf(p, "scoped", false)) and not ui and not downed
	scope_view.visible = scoped
	# the crosshair stays up while aiming (it lines up with the sights); in the scope, only hit markers
	if scoped != _scoped:
		_scoped = scoped
		crosshair.queue_redraw()
	crosshair.visible = not ui and not downed and (not scoped or _hit_t > 0.0 or _head_t > 0.0)
	if _hit_t > 0.0 or _head_t > 0.0:
		_hit_t -= get_process_delta_time()
		_head_t -= get_process_delta_time()
		crosshair.queue_redraw()
	var it: String = str(_pf(p, "interact_text", ""))
	prompt_label.visible = it != "" and not ui
	prompt_label.text = it
	var prog: float = float(_pf(p, "interact_progress", 0.0))
	prompt_bar.visible = prog > 0.0 and not ui
	prompt_bar.value = clampf(prog, 0.0, 1.0) * 100.0
	hidden_label.visible = bool(_pf(p, "hidden", false)) and not ui
	water_label.visible = bool(_pf(p, "in_water", false)) and not ui
	down_label.visible = downed
	if downed:
		var bleed: float = float(_pf(p, "bleed", 0.0))
		if int(_gcall("player_count", 1)) > 1:
			down_label.text = "YOU'RE DOWN\nA friend can save you: they walk up and press E.  (%ds)" % int(ceilf(bleed))
		else:
			down_label.text = "YOU'RE DOWN\nYou'll wake up back in town in %ds." % int(ceilf(bleed))


func _update_slow(p) -> void:
	_update_weapon_bar(p)
	clock_label.text = str(_gcall("clock_text", ""))
	chapter_label.text = str(_gcall("chapter_title", ""))
	if p == null:
		weapon_box.visible = false
		return
	weapon_box.visible = true
	var wid: String = str(_pf(p, "weapon_id", ""))
	if wid != "" and GameData.WEAPONS.has(wid):
		var w: Dictionary = GameData.WEAPONS[wid]
		var kind: String = str(w["kind"])
		weapon_label.text = str(w["name"])
		if kind == "gun" or kind == "bow":
			ammo_label.text = "%d / %d" % [int(_pf(p, "mag", 0)), int(_pf(p, "reserve", 0))]
		else:
			ammo_label.text = ""
		if bool(_pf(p, "reloading", false)):
			status_label.text = "RELOADING"
		elif kind == "torch":
			var burn: int = int(_pf(p, "torch_burn", 0.0))
			status_label.text = "Torch burns %d:%02d" % [burn / 60, burn % 60]
		elif kind == "lamp":   # (Cryptid Forest 2's searchlight)
			status_label.text = ("ON" if bool(_pf(p, "search_lit", false)) else "OFF (click)") + "   battery %d%%" % int(_pf(p, "battery", 0.0))
		elif (kind == "gun" or kind == "bow") and int(_pf(p, "mag", 0)) == 0:
			status_label.text = "EMPTY - press R" if int(_pf(p, "reserve", 0)) > 0 else "OUT OF AMMO"
		else:
			status_label.text = ""
	else:
		weapon_label.text = "Bare hands"
		ammo_label.text = ""
		status_label.text = ""
	flare_label.text = "Flares: %d   Molotovs: %d" % [Profile.count("flare"), Profile.count("molotov")] \
		+ ("   Glow sticks: %d" % Profile.count("glow_stick") if Profile.count("glow_stick") > 0 else "") \
		+ ("   Iron spikes: %d" % Profile.count("rail_spike") if Profile.count("rail_spike") > 0 else "")
	var sp := Profile.skill_points()
	hint_label.text = "F light   " + ("N %s   " % p.next_lens() if Profile.count("scope_helmet") > 0 and p != null and p.has_method("next_lens") else ("N goggles   " if Profile.count("goggles") > 0 else "")) + "G flare   V molotov   T rock   H heal   " + ("X chalk   " if Profile.count("chalk") > 0 else "") \
		+ ("B glow stick   " if Profile.count("glow_stick") > 0 else "") + ("Z iron spike   " if Profile.count("rail_spike") > 0 else "") + ("Y trap   " if Profile.count("trap") > 0 else "") + "TAB pack" + ("   (TAB: you have a skill point!)" if sp > 0 else "")
	hint_label.add_theme_color_override("font_color", ACCENT if sp > 0 else DIM)


func _update_team() -> void:
	_clear(team_box)
	var players = _gget("players", {})
	if typeof(players) != TYPE_DICTIONARY or players.size() <= 1:
		return
	team_box.add_child(_label("TEAM", 13, DIM))
	for id in players:
		var node = players[id]
		if node == null or not is_instance_valid(node):
			continue
		var row := _hbox(8)
		var c = _pf(node, "color", Color.WHITE)
		if not (c is Color):
			c = Color.WHITE
		var nm := _label(str(_pf(node, "player_name", Net.player_name(int(id)))), 16, c)
		nm.custom_minimum_size = Vector2(130, 0)
		row.add_child(nm)
		if bool(_pf(node, "downed", false)):
			row.add_child(_label("DOWN", 15, BAD))
		else:
			var b := _bar(Color(0.82, 0.22, 0.2), 110, 7)
			b.max_value = maxf(float(_pf(node, "max_hp", 100.0)), 1.0)
			b.value = float(_pf(node, "hp", 100.0))
			row.add_child(b)
		team_box.add_child(row)


func _update_objectives() -> void:
	var objs = _gcall("objectives", [])
	if typeof(objs) != TYPE_ARRAY:
		objs = []
	var sig := str(objs)
	if sig == _obj_sig:
		return
	_obj_sig = sig
	_clear(obj_box)
	for o in objs:
		if typeof(o) != TYPE_DICTIONARY:
			continue
		var done: bool = bool(o.get("done", false))
		var side: bool = bool(o.get("side", false))   # the witch's side quest, in purple like its light
		var row := _hbox(8)
		var box := ColorRect.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.custom_minimum_size = Vector2(10, 10)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.color = GOOD if done else (Color(SIDE.r, SIDE.g, SIDE.b, 0.6) if side else Color(1, 1, 1, 0.25))
		row.add_child(box)
		var ol := _label(str(o.get("text", "")), 16, DIM if done else (SIDE if side else TEXT))
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ol.custom_minimum_size = Vector2(320, 0)   # stay left of the story box
		row.add_child(ol)
		obj_box.add_child(row)


func _update_messages(delta: float) -> void:
	for i in range(_msgs.size() - 1, -1, -1):
		var m: Dictionary = _msgs[i]
		m["time"] = float(m["time"]) - delta
		var l: Label = m["label"]
		if not is_instance_valid(l):
			_msgs.remove_at(i)
			continue
		l.modulate.a = clampf(float(m["time"]) / 0.6, 0.0, 1.0)
		if float(m["time"]) <= 0.0:
			l.queue_free()
			_msgs.remove_at(i)


func _next_narration() -> void:
	if _narr_queue.is_empty():
		_narr_active = false
		narr_panel.visible = false
		return
	var text: String = str(_narr_queue.pop_front())
	narr_label.text = text
	narr_label.visible_characters = 0
	_narr_chars = 0.0
	_narr_time = text.length() / 38.0 + maxf(6.0, text.length() / 11.0)   # slow enough for young readers
	narr_panel.visible = true
	narr_panel.modulate.a = 1.0
	_narr_active = true


func _update_narration(delta: float) -> void:
	if not _narr_active:
		# a chapter intro that arrived while you were still talking to someone starts once you're done
		if not _narr_queue.is_empty() and _open == "":
			_next_narration()
		return
	# a shop or the pack covers the top of the screen: hold the story text until it's closed
	narr_panel.visible = _open == "" or _open == "dialogue"
	if not narr_panel.visible:
		return
	_narr_chars += delta * 38.0
	if _narr_chars >= narr_label.text.length():
		narr_label.visible_characters = -1
	else:
		narr_label.visible_characters = int(_narr_chars)
	_narr_time -= delta
	if _narr_time < 0.8:
		narr_panel.modulate.a = clampf(_narr_time / 0.8, 0.0, 1.0)
	if _narr_time <= 0.0:
		_next_narration()


# ================================================================ compass
func _draw_compass() -> void:
	var c := compass
	var w := c.size.x
	var mid := w * 0.5
	c.draw_rect(Rect2(0, 0, w, 26), Color(0, 0, 0, 0.35))
	var cam = _gget("camera", null)
	if cam == null or not is_instance_valid(cam) or not (cam is Node3D):
		return
	var basis: Basis = (cam as Node3D).global_basis
	var fwd: Vector3 = -basis.z
	var heading := rad_to_deg(atan2(fwd.x, -fwd.z))
	var ppd := w / 180.0
	var font := ThemeDB.fallback_font
	var names := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	for deg in range(0, 360, 15):
		var rel := wrapf(float(deg) - heading, -180.0, 180.0)
		if absf(rel) > 90.0:
			continue
		var x := mid + rel * ppd
		var fade := 1.0 - absf(rel) / 95.0
		if names.has(deg):
			var major: bool = deg % 90 == 0
			var col := (ACCENT if deg == 0 else TEXT) if major else DIM
			col.a = fade
			c.draw_string(font, Vector2(x - 20, 18), str(names[deg]), HORIZONTAL_ALIGNMENT_CENTER, 40, 16 if major else 12, col)
		else:
			c.draw_line(Vector2(x, 14), Vector2(x, 24), Color(1, 1, 1, 0.35 * fade), 1.0)
	c.draw_colored_polygon(PackedVector2Array([Vector2(mid - 5, 27), Vector2(mid + 5, 27), Vector2(mid, 21)]), ACCENT)
	var markers = _gcall("markers", [])
	if typeof(markers) != TYPE_ARRAY:
		return
	var cp: Vector3 = (cam as Node3D).global_position
	for m in markers:
		if typeof(m) != TYPE_DICTIONARY or not m.has("pos"):
			continue
		var pos: Vector3 = m["pos"]
		var dx := pos.x - cp.x
		var dz := pos.z - cp.z
		var bearing := rad_to_deg(atan2(dx, -dz))
		var rel := wrapf(bearing - heading, -180.0, 180.0)
		var off := absf(rel) > 88.0
		var x := mid + clampf(rel, -88.0, 88.0) * ppd
		var kind: String = str(m.get("kind", ""))
		var a := 0.45 if off else 1.0
		_icon(c, kind, Vector2(x, 38), a)
		if kind == "objective" or kind == "player_down" or kind == "side":
			var dist := sqrt(dx * dx + dz * dz)
			c.draw_string(font, Vector2(x - 30, 60), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color(1, 1, 1, 0.85 * a))
		if absf(rel) < 7.0 and str(m.get("label", "")) != "" and kind != "objective" and kind != "side":
			c.draw_string(font, Vector2(x - 80, 60), str(m["label"]), HORIZONTAL_ALIGNMENT_CENTER, 160, 12, Color(1, 1, 1, 0.75))


func _icon(c: Control, kind: String, p: Vector2, a: float) -> void:
	match kind:
		"objective":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0)]),
				Color(ACCENT.r, ACCENT.g, ACCENT.b, a))
			c.draw_polyline(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0), p + Vector2(0, -8)]),
				Color(0, 0, 0, 0.6 * a), 1.0)
		"side":
			var sp := PackedVector2Array([p + Vector2(0, -7), p + Vector2(6, 0), p + Vector2(0, 7), p + Vector2(-6, 0)])
			c.draw_colored_polygon(sp, Color(SIDE.r, SIDE.g, SIDE.b, a))
			sp.append(sp[0])
			c.draw_polyline(sp, Color(0, 0, 0, 0.6 * a), 1.0)
		"town", "cabin":
			var col := Color(0.9, 0.88, 0.8, a) if kind == "town" else Color(0.7, 0.62, 0.5, a * 0.9)
			var s := 1.3 if kind == "town" else 1.0
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(-6, -1) * s, p + Vector2(0, -7) * s, p + Vector2(6, -1) * s]), col)
			c.draw_rect(Rect2(p + Vector2(-4.5, -1) * s, Vector2(9, 7) * s), col)
		"beacon", "beacon_lit":
			var col := Color(1.0, 0.55, 0.15, a) if kind == "beacon_lit" else Color(0.55, 0.55, 0.55, a)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(4, -2), p + Vector2(4, 3), p + Vector2(0, 6),
				p + Vector2(-4, 3), p + Vector2(-4, -2)]), col)
		"player_down":
			var col := Color(BAD.r, BAD.g, BAD.b, a)
			c.draw_rect(Rect2(p + Vector2(-2, -7), Vector2(4, 14)), col)
			c.draw_rect(Rect2(p + Vector2(-7, -2), Vector2(14, 4)), col)
		_:
			c.draw_circle(p, 3.0, Color(1, 1, 1, 0.7 * a))


# ================================================================ dialogue
func _show_node(id: String) -> void:
	if id == "" or not Story.NODES.has(id):
		close_all()
		return
	var node: Dictionary = Story.NODES[id]
	dlg_node_id = id
	dlg_node = node
	var speaker: String = str(node.get("speaker", dlg_npc))
	var info: Dictionary = Story.NPCS.get(speaker, {})
	dlg_name.text = str(info.get("name", speaker))
	var col = info.get("color", ACCENT)
	dlg_name.add_theme_color_override("font_color", col if col is Color else ACCENT)
	dlg_role.text = str(info.get("role", ""))
	var text: String = str(node.get("text", ""))
	if node.has("text_easy") and game and str(game.get("diff_id")) == "easy":
		text = str(node["text_easy"])
	if bool(node.get("rumors", false)) and Story.RUMORS.has(id):
		var lines: Array = Story.RUMORS[id]
		if not lines.is_empty():
			text = str(lines[randi() % lines.size()])
	dlg_text.text = text
	dlg_text.visible_characters = 0
	_type_chars = 0.0
	_typing = true
	_mouth(maxf(Voices.talk(speaker, text), dlg_text.text.length() / 55.0 + 0.15))
	_clear(dlg_choices)
	_dlg_choices_shown = []
	Sfx.play("ui", -10.0)
	for a in node.get("do", []):
		if _do_action(str(a)):
			return


func _update_dialogue(delta: float) -> void:
	if _open != "dialogue" or not _typing:
		return
	_type_chars += delta * 55.0
	if _type_chars >= dlg_text.text.length():
		_finish_typing()
	else:
		dlg_text.visible_characters = int(_type_chars)


## Whoever you're talking to moves their mouth for as long as the words come.
func _mouth(secs: float) -> void:
	var who = game.world.npcs.get(dlg_npc) if game and game.get("world") != null else null
	if who is Npc:
		(who as Npc).speak(secs)


func _finish_typing() -> void:
	_typing = false
	_mouth(maxf(0.25, Voices.left()))
	dlg_text.visible_characters = -1
	_build_choices()


func _build_choices() -> void:
	_clear(dlg_choices)
	_dlg_choices_shown = []
	var ctx := _ctx()
	for ch in dlg_node.get("choices", []):
		if typeof(ch) != TYPE_DICTIONARY:
			continue
		var cond: String = str(ch.get("if", ""))
		if cond != "" and not Story.check(cond, ctx):
			continue
		_dlg_choices_shown.append(ch)
	# Hank and Mae always offer to trade when a conversation ends, whatever the story had them say
	var trade_id := str(Story.NPCS.get(dlg_npc, {}).get("shop", "")) if dlg_npc != "" else ""
	if trade_id != "" and str(dlg_node.get("next", "")) == "":
		var has_shop := false
		for ch in _dlg_choices_shown:
			for a in (ch as Dictionary).get("do", []):
				if str(a).begins_with("shop:"):
					has_shop = true
		if not has_shop:
			if _dlg_choices_shown.is_empty():
				_dlg_choices_shown.append({"text": "Bye.", "next": "", "auto": true})
			_dlg_choices_shown.append({"text": "Let's trade.", "do": ["shop:" + trade_id]})
	if _dlg_choices_shown.is_empty():
		var nxt: String = str(dlg_node.get("next", ""))
		var b := _button("Continue" if nxt != "" else "Goodbye", _advance, true, 200)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		dlg_choices.add_child(b)
		return
	for i in range(_dlg_choices_shown.size()):
		var ch: Dictionary = _dlg_choices_shown[i]
		var b := _button("%d.   %s" % [i + 1, str(ch.get("text", "..."))], _choose.bind(ch), true, 600)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		dlg_choices.add_child(b)


func _advance() -> void:
	if _open != "dialogue":
		return
	if _typing:
		_finish_typing()
		return
	if not _dlg_choices_shown.is_empty():
		if bool((_dlg_choices_shown[0] as Dictionary).get("auto", false)):
			_choose(_dlg_choices_shown[0])   # E / Space still say goodbye
		return
	var nxt: String = str(dlg_node.get("next", ""))
	if nxt != "":
		_show_node(nxt)
	else:
		close_all()


func _choose(ch: Dictionary) -> void:
	if _open != "dialogue":
		return
	Sfx.play("ui", -6.0)
	for a in ch.get("do", []):
		if _do_action(str(a)):
			return
	var nxt: String = str(ch.get("next", ""))
	if nxt == "":
		close_all()
	else:
		_show_node(nxt)


## Runs one dialogue action. Returns true if it took over the screen (opened a shop).
func _do_action(a: String) -> bool:
	var parts := a.split(":")
	if parts.is_empty():
		return false
	if (parts[0] == "get" or parts[0] == "gift") and parts.size() >= 2 and GameData.WEAPONS.has(parts[1]):
		# a weapon (Cryptid Forest 2's pick, crossbow...): "get:pick:1"
		if not Profile.weapons.has(parts[1]) and game and game.get("gear") != null:
			game.gear.give_local(parts[1])
		return false
	match parts[0]:
		"obj":
			if parts.size() > 1 and game and game.has_method("request_objective"):
				game.request_objective(parts[1])
		"give":
			if parts.size() >= 3:
				var item := parts[1]
				var n := int(parts[2])
				if Profile.take_item(item, n):
					Profile.save_profile()
					message("Gave %s x%d" % [_item_name(item), n], DIM, 3.0)
					if parts.size() > 3 and game and game.has_method("request_objective"):
						game.request_objective(parts[3])
		"shop":
			if parts.size() > 1:
				open_shop(parts[1])
				return true
		"rest":
			if parts.size() > 1 and game:
				game.request_rest(parts[1])
			close_all()
			return true
		"get":
			# someone hands you something: "get:<item>:<count>" (only once per item while you still have it)
			if parts.size() >= 3 and Profile.count(parts[1]) == 0:
				Profile.add_item(parts[1], int(parts[2]))
				Profile.save_profile()
				message("Got %s x%d" % [_item_name(parts[1]), int(parts[2])], ACCENT, 4.0)
				Sfx.play("coin", -6.0, 1.2)
		"gift":
			# a present, given whatever you already carry: "gift:<item>:<count>"
			if parts.size() >= 3:
				Profile.add_item(parts[1], int(parts[2]))
				Profile.save_profile()
				message("Got %s x%d" % [_item_name(parts[1]), int(parts[2])], ACCENT, 4.0)
				Sfx.play("coin", -6.0, 1.2)
		"xp":
			if parts.size() > 1:
				Profile.add_xp(int(parts[1]))
				message("+%d XP" % int(parts[1]), ACCENT, 3.0)
		"flag":
			if parts.size() > 1 and game and game.has_method("request_flag"):
				game.request_flag(parts[1])
	return false


# ================================================================ shop
func _rebuild_shop() -> void:
	if not GameData.SHOPS.has(shop_id):
		return
	var shop: Dictionary = GameData.shop(shop_id)
	shop_title.text = str(shop["name"])
	shop_money.text = "$%d" % Profile.money
	shop_buy_btn.disabled = shop_tab == "buy"
	shop_sell_btn.disabled = shop_tab == "sell"
	_clear(shop_list)
	if shop_tab == "buy":
		# money first: what you have, and (at Mae's) one button to sell everything from the woods
		var worth := _trophy_worth()
		if bool(shop.get("buys_all", false)) and worth > 0:
			_row(shop_list, "Your furs, hides and monster parts are worth $%d" % worth, "", "Sell them all", true, _sell_trophies)
		var how := _label("You have $%d. Get more: stop monsters at night (the Sheriff pays a reward), finish chapters, and sell furs and hides to Mae." % Profile.money, 15, DIM, false)
		how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		how.custom_minimum_size = Vector2(600, 0)
		shop_list.add_child(how)
		var weps: Array = shop.get("weapons", [])
		if not weps.is_empty():
			_header(shop_list, "WEAPONS")
		for wid in weps:
			var w: Dictionary = GameData.WEAPONS[wid]
			var price: int = int(w.get("price", 0))
			var owned: bool = Profile.weapons.has(wid)
			var r := _row(shop_list, str(w["name"]), "$%d" % price, "Owned" if owned else _buy_word(price),
				not owned and Profile.money >= price, _buy_weapon.bind(str(wid), price))
			r.tooltip_text = str(w.get("desc", ""))
			_with_icon(r, str(wid))
			shop_list.add_child(_label("      " + str(w.get("desc", "")), 13, DIM, false))
			var best := _label("      Best for: " + str(BEST_FOR.get(wid, "")), 13, Color(0.85, 0.78, 0.55), false)
			best.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			best.custom_minimum_size = Vector2(560, 0)
			shop_list.add_child(best)
			shop_list.add_child(_label("      " + _stop_summary(str(wid)), 13, Color(0.75, 0.85, 0.7), false))
		if not weps.is_empty():
			shop_list.add_child(_label("Every weapon, side by side: Tab > Weapon guide.", 13, DIM, false))
		var gear: Array = shop.get("gear", [])
		if not gear.is_empty():
			_header(shop_list, "GEAR")
		for gid in gear:
			var gi: Dictionary = GameData.ITEMS[gid]
			if bool(gi.get("surplus", false)):
				_header(shop_list, "ARMY SURPLUS")
			var gprice: int = int(gi.get("price", 0))
			var have := Profile.count(str(gid)) > 0
			_with_icon(_row(shop_list, str(gi["name"]), "$%d" % gprice, "Owned" if have else _buy_word(gprice),
				not have and Profile.money >= gprice, _buy_gear.bind(str(gid), gprice)), str(gid))
			shop_list.add_child(_label("      " + str(gi.get("desc", "")), 13, DIM, false))
		_header(shop_list, "SUPPLIES")
		for e in shop["buy"]:
			var item: String = str(e[0])
			var cnt: int = int(e[1])
			var price: int = int(e[2])
			_supply_row(item, cnt, price)
		var arms: Array = shop.get("armor", [])
		if not arms.is_empty():
			_header(shop_list, "ARMOR")
		for aid in arms:
			var ar: Dictionary = GameData.ARMORS[aid]
			var price: int = int(ar.get("price", 0))
			var lvl: int = int(ar.get("level", 1))
			var title := "%s   (-%d%% damage)" % [str(ar["name"]), int(float(ar["reduction"]) * 100.0)]
			var ro: HBoxContainer
			if Profile.armors.has(aid):
				var worn: bool = Profile.armor == aid
				ro = _row(shop_list, title, "", "Worn" if worn else "Wear", not worn, _equip_armor.bind(str(aid)))
			elif Profile.level < lvl:
				ro = _row(shop_list, title, "$%d" % price, "Need Lv %d" % lvl, false, func(): pass)
			else:
				ro = _row(shop_list, title, "$%d" % price, _buy_word(price), Profile.money >= price, _buy_armor.bind(str(aid), price))
			_with_icon(ro, str(aid))
	else:
		var buys_all: bool = bool(shop.get("buys_all", false))
		var keys: Array = Profile.items.keys()
		keys.sort()
		var any := false
		for k in keys:
			var id := str(k)
			var n := Profile.count(id)
			if n <= 0 or not GameData.ITEMS.has(id):
				continue
			var info: Dictionary = GameData.ITEMS[id]
			var price: int = int(info.get("sell", 0))
			if price <= 0 or bool(info.get("quest", false)):
				continue
			if not buys_all and not (id.begins_with("ammo_") or id == "arrows"):
				continue
			any = true
			var row := _hbox(8)
			var l := _label("%s x%d" % [_item_name(id), n], 17, TEXT, false)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var pl := _label("$%d each" % price, 16, DIM, false)
			pl.custom_minimum_size = Vector2(100, 0)
			row.add_child(l)
			row.add_child(pl)
			var sell := _button("", func(): _sell(id, _amount("sell:" + id), price), true, 150)
			var tell := func(k2: int): sell.text = "Sell %d  ($%d)" % [k2, k2 * price]
			row.add_child(_stepper("sell:" + id, n, false, tell))
			row.add_child(sell)
			row.add_child(_button("Sell all", func(): _sell(id, Profile.count(id), price), true, 90))
			_with_icon(row, id)
			shop_list.add_child(row)
		if not any:
			shop_list.add_child(_label("You have nothing they want to buy." if buys_all
				else "Hank only buys back ammunition and arrows.", 16, DIM, false))


## One thing from the SUPPLIES list, with how many packs of it to buy.
func _supply_row(item: String, cnt: int, price: int) -> void:
	var key := "buy:" + item
	var gun := _ammo_for(item)
	var can := Profile.money >= price
	var row := _row(shop_list, "", "", _buy_word(price), can, func(): _buy_item(item, cnt, price, _amount(key)))
	var title := row.get_child(0) as Label
	var cost := row.get_child(1) as Label
	var buy := row.get_child(2) as Button
	var tell := func(n: int):
		title.text = "%s x%d%s    (have %d)" % [_item_name(item), cnt * n, ("  for the " + gun) if gun != "" else "", Profile.count(item)]
		cost.text = "$%d" % (price * n)
		if can:
			buy.text = "Buy" if n == 1 else "Buy %d" % n
	if can:
		var st := _stepper(key, mini(MOST_AT_ONCE, Profile.money / price), true, tell)
		row.add_child(st)
		row.move_child(st, 2)
	else:
		tell.call(1)
	_with_icon(row, item)


## The [-] 3 [+] of one row. `tell` is called with the number now, and each time it changes.
func _stepper(key: String, most: int, with_max: bool, tell: Callable) -> Control:
	var st := STEPPER.new()
	st.setup(_amount(key), most, with_max, ACCENT)
	_amounts[key] = st.n          # never more than you can pay for, or have
	st.picked.connect(func(n: int):
		_amounts[key] = n
		tell.call(n))
	tell.call(st.n)
	return st


func _amount(key: String) -> int:
	return maxi(1, int(_amounts.get(key, 1)))


## Puts the item's turning picture at the front of a row.
func _with_icon(row: HBoxContainer, id: String) -> void:
	if _icons == null:
		_icons = ITEM_ICONS.new()
		add_child(_icons)
	# on a lighter tile: dark guns would vanish against the panel
	var tile := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.36, 0.34, 0.31, 0.9)
	sb.set_corner_radius_all(5)
	tile.add_theme_stylebox_override("panel", sb)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(_icons.icon(id))
	row.add_child(tile)
	row.move_child(tile, 0)


func _row(parent: Node, title: String, info: String, btn_text: String, enabled: bool, cb: Callable) -> HBoxContainer:
	var h := _hbox(8)
	var l := _label(title, 17, TEXT, false)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var i := _label(info, 16, DIM, false)
	i.custom_minimum_size = Vector2(90, 0)
	i.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l)
	h.add_child(i)
	h.add_child(_button(btn_text, cb, enabled, 130))
	parent.add_child(h)
	return h


## "Buy", or how much more money you need (a greyed-out "Buy" just looks broken).
func _buy_word(price: int) -> String:
	return "Buy" if Profile.money >= price else "Need $%d" % (price - Profile.money)


## ".357 rounds" -> "revolver": which of your guns a box of ammo is for.
func _ammo_for(item: String) -> String:
	for wid in GameData.weapon_order():
		var w: Dictionary = GameData.WEAPONS[wid]
		if str(w.get("ammo", "")) == item:
			var n := str(w["name"]).to_lower()
			return n.substr(n.find(" ") + 1) if n.begins_with(".") else n
	return ""


func _sellable_trophy(id: String) -> bool:
	if not bool(GameData.ITEMS.get(id, {}).get("trophy", false)):
		return false
	return not (game and game.has_method("story_keeps") and game.story_keeps(id))


func _trophy_worth() -> int:
	var total := 0
	for k in Profile.items.keys():
		var info: Dictionary = GameData.ITEMS.get(str(k), {})
		if _sellable_trophy(str(k)):
			total += Profile.count(str(k)) * int(info.get("sell", 0))
	return total


func _sell_trophies() -> void:
	var total := 0
	for k in Profile.items.keys().duplicate():
		var id := str(k)
		var info: Dictionary = GameData.ITEMS.get(id, {})
		var n := Profile.count(id)
		if _sellable_trophy(id) and n > 0 and Profile.take_item(id, n):
			total += n * int(info.get("sell", 0))
	if total <= 0:
		return
	Profile.money += total
	_after_purchase("Sold everything from the woods for $%d" % total)


func _after_purchase(text: String) -> void:
	Sfx.play("coin")
	Profile.save_profile()
	_refresh_player()
	message(text, ACCENT, 2.5)
	_dirty = true


## `n` packs of `cnt` each. The number goes back to 1 afterwards, so a second click never spends the same again.
func _buy_item(item: String, cnt: int, price: int, n: int = 1) -> void:
	if n < 1 or Profile.money < price * n:
		return
	Profile.money -= price * n
	Profile.add_item(item, cnt * n)
	_amounts.erase("buy:" + item)
	_after_purchase("Bought %s x%d for $%d" % [_item_name(item), cnt * n, price * n])


func _buy_weapon(wid: String, price: int) -> void:
	if Profile.money < price or Profile.weapons.has(wid):
		return
	Profile.money -= price
	Profile.give_weapon(wid)
	_after_purchase("Bought %s" % str(GameData.WEAPONS[wid]["name"]))
	_weapon_key_tip(wid)


func _buy_gear(gid: String, price: int) -> void:
	if Profile.money < price or Profile.count(gid) > 0:
		return
	Profile.money -= price
	Profile.add_item(gid, 1)
	_after_purchase("Bought %s" % str(GameData.ITEMS[gid]["name"]))
	if gid == "goggles":
		message("Press N to put on the night-vision goggles when it's dark.", ACCENT, 6.0)
	elif gid == "scope_helmet":
		if game and game.get("local_player"):
			game.local_player.wear_helmet(true)
		message("You put the helmet on: 10% less damage. Press N for night vision, again for thermal, again to take it off.\nSome things in these woods give off no heat at all. Keep your ears open.", ACCENT, 10.0)


func _buy_armor(aid: String, price: int) -> void:
	if Profile.money < price:
		return
	Profile.money -= price
	Profile.give_armor(aid)
	Net.update_my_summary()
	_after_purchase("Bought %s" % str(GameData.ARMORS[aid]["name"]))


func _equip_armor(aid: String) -> void:
	if not Profile.armors.has(aid):
		return
	Profile.armor = aid
	Profile.save_profile()
	Profile.changed.emit()
	Net.update_my_summary()
	_refresh_player()
	Sfx.play("ui")
	_dirty = true


func _sell(id: String, n: int, price: int) -> void:
	if n < 1 or not Profile.take_item(id, n):
		return
	_amounts.erase("sell:" + id)
	Profile.money += price * n
	Sfx.play("coin")
	Profile.save_profile()
	_refresh_player()
	message("Sold %s x%d for $%d" % [_item_name(id), n, price * n], GOOD, 2.5)
	_dirty = true


# ================================================================ workbench
func _rebuild_bench() -> void:
	_clear(bench_list)
	for r in GameData.RECIPES:
		var needs: Dictionary = r["needs"]
		var gives: Dictionary = r["gives"]
		var row := _hbox(10)
		var left := _vbox(2)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_child(_label(str(r["name"]), 18, TEXT, false))
		var rt := RichTextLabel.new()
		rt.bbcode_enabled = true
		rt.fit_content = true
		rt.scroll_active = false
		rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rt.custom_minimum_size = Vector2(520, 0)
		rt.add_theme_font_size_override("normal_font_size", 15)
		rt.text = _needs_text(r, 1)
		left.add_child(rt)
		row.add_child(left)
		var owned_weapon := false
		if gives.has("weapon"):
			var gw := str(gives["weapon"])
			owned_weapon = gw != "torch" and Profile.weapons.has(gw)
		if owned_weapon:
			row.add_child(_button("Owned", func(): pass, false, 110))
		else:
			var key := "craft:" + str(r["id"])
			var most := _can_craft(r)
			var make := _button("Craft", func(): _craft(r, _amount(key)), most > 0, 110)
			var tell := func(n: int):
				rt.text = _needs_text(r, n)
				make.text = "Craft" if n == 1 else "Craft %d" % n
			if most > 1:
				row.add_child(_stepper(key, most, true, tell))
			else:
				_amounts.erase(key)
			row.add_child(make)
		_with_icon(row, str(gives.get("weapon", gives.keys()[0])))
		bench_list.add_child(row)
		var sep := HSeparator.new()
		sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bench_list.add_child(sep)


## "Wood 5/6  Scrap metal 4/3" for making it `n` times, green where you have enough, and what that makes.
func _needs_text(r: Dictionary, n: int) -> String:
	var parts: Array = []
	for k in r["needs"]:
		var have := Profile.count(str(k))
		var need: int = int(r["needs"][k]) * n
		var col := GOOD if have >= need else BAD
		parts.append("[color=#%s]%s %d/%d[/color]" % [col.to_html(false), _item_name(str(k)), have, need])
	if n > 1:
		for k in r["gives"]:
			parts.append("Makes %d" % (int(r["gives"][k]) * n))
	return "Needs:  " + "    ".join(PackedStringArray(parts))


## How many times you could make this with what's in your pack (a weapon: once).
func _can_craft(r: Dictionary) -> int:
	var most := 1 if (r["gives"] as Dictionary).has("weapon") else MOST_AT_ONCE
	for k in r["needs"]:
		most = mini(most, Profile.count(str(k)) / int(r["needs"][k]))
	return most


func _craft(r: Dictionary, n: int = 1) -> void:
	var needs: Dictionary = r["needs"]
	if n < 1 or n > _can_craft(r):
		return
	for k in needs:
		Profile.take_item(str(k), int(needs[k]) * n)
	var gives: Dictionary = r["gives"]
	var made := str(r["name"])
	for k in gives:
		if str(k) == "weapon":
			Profile.give_weapon(str(gives[k]))
		else:
			Profile.add_item(str(k), int(gives[k]) * n)
			if n > 1:
				made = "%s x%d" % [_item_name(str(k)), int(gives[k]) * n]
	_amounts.erase("craft:" + str(r["id"]))
	Sfx.play("craft")
	Profile.save_profile()
	_refresh_player()
	message("Crafted %s" % made, GOOD, 2.5)
	if gives.has("weapon"):
		_weapon_key_tip(str(gives["weapon"]))
	_dirty = true


## Tells you the number key of a new weapon (each weapon always has the same one).
func _weapon_key_tip(wid: String) -> void:
	message("Press %d to hold it. Its number is under its picture at the top right." % GameData.weapon_key(wid), ACCENT, 5.0)


# ================================================================ inventory / character
func _rebuild_inventory() -> void:
	show_inv_tab(inv_tab)
	_clear(inv_items)
	_clear(inv_gear)
	_clear(inv_char)
	# --- pack
	_header(inv_items, "PACK")
	inv_items.add_child(_label("Money:  $%d" % Profile.money, 20, GOOD, false))
	var keys: Array = Profile.items.keys()
	keys.sort()
	var any := false
	for k in keys:
		var id := str(k)
		var n := Profile.count(id)
		if n <= 0:
			continue
		any = true
		var row := _hbox(6)
		var l := _wrapped(_label("%s  x%d" % [_item_name(id), n], 16, TEXT, false))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var use_kind := str(GameData.ITEMS[id].get("use", "")) if GameData.ITEMS.has(id) else ""
		# water does nothing unless hunger and thirst are on (Hard)
		if use_kind == "drink" and not bool(_gget("survival_on", false)):
			use_kind = ""
		if use_kind != "":
			var verb := "Use"
			match str(GameData.ITEMS[id]["use"]):
				"eat":
					verb = "Eat"
				"drink":
					verb = "Drink"
				"heal":
					verb = "Heal"
				"trap":
					verb = "Set"
			row.add_child(_button(verb, _use_item.bind(id), true, 80))
		inv_items.add_child(row)
	if not any:
		inv_items.add_child(_label("Your pack is empty.", 15, DIM, false))
	# --- gear
	_header(inv_gear, "WEAPONS   (press the number to hold one)")
	var held := str(_gget("local_player", null).weapon_id) if _gget("local_player", null) != null else ""
	for wid in GameData.weapon_order():
		if not Profile.weapons.has(wid):
			continue
		_row(inv_gear, "%d    %s" % [GameData.weapon_key(wid), str(GameData.WEAPONS[wid]["name"])], "",
			"Holding" if held == wid else "Hold", held != wid, _hold_weapon.bind(str(wid)))
	inv_gear.add_child(HSeparator.new())
	_header(inv_gear, "ARMOR")
	for aid in GameData.ARMOR_ORDER:
		if not Profile.armors.has(aid):
			continue
		var ar: Dictionary = GameData.ARMORS[aid]
		var worn: bool = Profile.armor == aid
		_row(inv_gear, "%s  (-%d%%)" % [str(ar["name"]), int(float(ar["reduction"]) * 100.0)], "",
			"Worn" if worn else "Wear", not worn, _equip_armor.bind(str(aid)))
	if Profile.count("scope_helmet") > 0:
		_row(inv_gear, "%s  (-%d%%)" % [str(GameData.ITEMS["scope_helmet"]["name"]), int(GameData.HELMET_REDUCTION * 100.0)], "",
			"Take off" if Profile.helmet_on else "Wear", true, func() -> void:
				if game and game.get("local_player"):
					if Profile.helmet_on:
						game.local_player.set_goggles(false)
					game.local_player.wear_helmet(not Profile.helmet_on)
				_dirty = true)
	# --- character
	_header(inv_char, "CHARACTER")
	inv_char.add_child(_label(Profile.player_name, 22, TEXT, false))
	var need := GameData.xp_for_level(Profile.level)
	inv_char.add_child(_label("Level %d     XP %d / %d" % [Profile.level, Profile.xp, need], 16, TEXT, false))
	var xb := _bar(ACCENT, 360, 8)
	xb.max_value = maxf(float(need), 1.0)
	xb.value = float(Profile.xp)
	inv_char.add_child(xb)
	var pts := Profile.skill_points()
	inv_char.add_child(_label("Skill points to spend: %d" % pts, 17, ACCENT if pts > 0 else DIM, false))
	for sid in GameData.skill_order():
		var s: Dictionary = GameData.SKILLS[sid]
		var rank := Profile.skill_rank(str(sid))
		var mx: int = int(s["max"])
		var row := _hbox(6)
		var l := _label("%s   %d/%d" % [str(s["name"]), rank, mx], 16, TEXT, false)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(_button("+", _add_skill.bind(str(sid)), pts > 0 and rank < mx, 40))
		inv_char.add_child(row)
		inv_char.add_child(_wrapped(_label(str(s["desc"]), 13, DIM, false)))
	inv_char.add_child(_button("Reset skills", func():
		Profile.reset_skills()
		Net.update_my_summary()
		_refresh_player()
		_dirty = true, true, 160))


func _use_item(id: String) -> void:
	var p = _gget("local_player", null)
	if p != null and is_instance_valid(p) and p.has_method("use_item"):
		p.use_item(id)
	_dirty = true


func _hold_weapon(wid: String) -> void:
	var p = _gget("local_player", null)
	if p != null and is_instance_valid(p):
		p.equip_weapon(wid)
	Sfx.play("ui")
	_dirty = true


func _add_skill(sid: String) -> void:
	if Profile.add_skill(sid):
		Net.update_my_summary()
		_refresh_player()
		Sfx.play("coin", -4.0, 1.2)
	_dirty = true


# ================================================================ weapon guide
## What each weapon is best for, in plain words (the weapon guide and the shops).
const BEST_FOR := {
	"knife": "Skinning, and squirrels up close. Quiet. Only a last resort against anything bigger.",
	"hatchet": "Small biters up close: bobcats, dwarfs and fairies. Quiet, and it never needs ammo.",
	"spear": "Keeping teeth at arm's length: bobcats and dwarfs. Quiet, and it never needs ammo.",
	"torch": "Fire! Wisps and the wendigo fear it, and every hit sets monsters burning. Fire hurts the wendigo about three times as much.",
	"revolver": "Everything at short to middle range: deer, coyotes, bobcats, dwarfs and greys. Fires fast.",
	"shotgun": "Close-up danger: bears, the chupacabra, the Grafton Monster (no head to aim for), packs of dwarfs and greys, anything charging at you. Weak past 20 m.",
	"rifle": "Sniping the big ones from far away: Bigfoot, the wendigo, bears and the Mothman. Aim for the head. Slow and very loud.",
	"bow": "Quiet hunting: deer don't hear you coming and it won't wake the night. Hold to draw.",
	"derringer": "The Hollow Witch: silver is the only thing that hurts her. Just two shots, so get close and make them count.",
	# Cryptid Forest 2
	"pick": "Hard hits up close, and it never needs ammo. Also a tool: rubble, coal and boarded doors.",
	"lever": "Tunnel fights and anything coming at you: six quick shots, good sights. Aim for the head.",
	"crossbow": "Quiet, strong shots. Its glow bolts light up where they stick, so they mark the way in the dark.",
	"searchlight": "Lighting up a whole cavern, and dazzling light-hating eyes far away.",
}
const GUIDE_CREATURES := {"squirrel": "Squirrel", "deer": "Deer", "coyote": "Coyote", "bobcat": "Bobcat", "bear": "Bear",
	"fairy": "Wisp fairy", "dwarf": "Dwarf", "grey": "Grey visitor", "chupacabra": "Chupacabra", "witch": "Hollow Witch", "tailypo": "Tailypo", "hidebehind": "Hidebehind", "wendigo": "Wendigo",
	"grafton": "Grafton Monster", "bladenboro": "Beast of Bladenboro",
	"bigfoot": "Bigfoot", "mothman": "Mothman"}


## One hit's damage with this weapon, now: all of a shotgun's pellets up close and your Marksman skill.
## (The torch's fire comes on top: see shots_to_stop.)
func _hit_damage(wid: String, _kind: String = "") -> float:
	var w: Dictionary = GameData.WEAPONS[wid]
	return float(w["damage"]) * float(w.get("pellets", 1)) * (1.0 + 0.12 * Profile.skill_rank("marksman"))


## How many hits stop a creature with a weapon today: its health now (monsters get tougher each day and
## with more players; animals don't) over one hit. A head shot does HEAD_SHOT times as much. A torch hit
## also sets it burning (Creature.ignite: 4 s at BURN_DPS_CREATURE, the wendigo 6 s at double), and each
## hit keeps the fire going rather than starting a second one.
func shots_to_stop(wid: String, kind: String, head: bool = false) -> int:
	if bool(GameData.CREATURES[kind].get("silver_only", false)) and not bool(GameData.WEAPONS[wid].get("silver", false)):
		return 0   # 0 = it can't be hurt with this at all (the Hollow Witch: only silver)
	if kind == "tailypo":
		return 0   # nothing hurts it (a shot only takes its tail off)
	if bool(GameData.CREATURES[kind].get("headless", false)):
		head = false   # the Grafton Monster: no head, so no head shots
	var animal := GameData.is_animal(kind)
	var hp := float(GameData.CREATURES[kind]["hp"]) * (1.0 if animal else float(_gget("hp_scale", 1.0)))
	var dmg := _hit_damage(wid, kind) * (GameData.HEAD_SHOT if head else 1.0)
	if wid == "torch":
		var wen := kind == "wendigo"
		var dps := GameData.BURN_DPS_CREATURE * (2.0 if wen else 1.0)
		var secs := 4.0 * (1.5 if wen else 1.0)
		var rate := float(GameData.WEAPONS["torch"]["rate"])
		for k in range(1, 99):
			if k * dmg + dps * (secs + (k - 1) * rate) >= hp:
				return k
		return 99
	return maxi(1, ceili(hp / maxf(dmg, 0.01)))


## Head-shot counts make sense for one bullet or arrow; a shotgun's pellets spread over the whole body.
func _shows_heads(wid: String) -> bool:
	return str(GameData.WEAPONS[wid]["kind"]) in ["gun", "bow"] and int(GameData.WEAPONS[wid].get("pellets", 1)) == 1


## "Shots to stop: deer 2, bear 7, Bigfoot 13 (5 to the head)" for a shop row.
func _stop_summary(wid: String) -> String:
	var gun := _shows_heads(wid)
	var parts: Array[String] = []
	for kind in ["deer", "bear", "wendigo", "bigfoot"]:
		var t := "%s %d" % [str(GUIDE_CREATURES[kind]).to_lower() if kind != "bigfoot" else "Bigfoot", shots_to_stop(wid, kind)]
		if gun:
			t += " (%d to the head)" % shots_to_stop(wid, kind, true)
		parts.append(t)
	return ("Shots" if gun else "Hits") + " to stop: " + ", ".join(parts)


func _rebuild_guide() -> void:
	_clear(guide_box)
	var diff_name := str((GameData.DIFFICULTIES.get(str(_gget("diff_id", "normal")), {}) as Dictionary).get("name", "Normal"))
	var pl = _gget("players", {})
	var n_players: int = (pl as Dictionary).size() if pl is Dictionary else 1
	var intro := _label("How many hits stop each creature today (%s, day %d%s). Monsters get tougher each day and with more friends; animals don't. A head shot with a gun or the bow does %dx the damage." \
		% [diff_name, int(_gget("day", 1)), ", %d players" % n_players if n_players > 1 else "", int(GameData.HEAD_SHOT)], 15, DIM, false)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(1180, 0)
	guide_box.add_child(intro)
	var top_dmg := 0.0
	var top_speed := 0.0
	for wid in _guide_weapons():
		top_dmg = maxf(top_dmg, _hit_damage(str(wid)))
		top_speed = maxf(top_speed, 1.0 / float(GameData.WEAPONS[wid]["rate"]))
	for wid in _guide_weapons():
		var w: Dictionary = GameData.WEAPONS[wid]
		var gun := str(w["kind"]) in ["gun", "bow"]
		var heads := _shows_heads(str(wid))
		var card := _hbox(24)
		guide_box.add_child(card)
		var left := _vbox(5)
		left.custom_minimum_size = Vector2(640, 0)
		card.add_child(left)
		var title := _hbox(12)
		title.add_child(_label("%d  %s" % [GameData.weapon_key(str(wid)), str(w["name"])], 21, ACCENT, false))
		var where := "You have it" if Profile.weapons.has(wid) else _where_to_get(str(wid))
		title.add_child(_label(where, 15, GOOD if Profile.weapons.has(wid) else DIM, false))
		left.add_child(title)
		var best := _label("Best for: " + str(BEST_FOR.get(wid, "")), 15, Color(0.85, 0.78, 0.55), false)
		best.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		best.custom_minimum_size = Vector2(620, 0)
		left.add_child(best)
		left.add_child(_stat_row("Damage", _hit_damage(str(wid)) / top_dmg, "%d a hit%s" % [int(_hit_damage(str(wid))), " (all pellets, up close)" if wid == "shotgun" else (", and it burns" if wid == "torch" else "")], Color(0.9, 0.45, 0.35)))
		left.add_child(_stat_row("Range", float(w["range"]) / 250.0, "%d m" % int(w["range"]), Color(0.45, 0.7, 0.95)))
		left.add_child(_stat_row("Speed", (1.0 / float(w["rate"])) / top_speed, "%.1f a second" % (1.0 / float(w["rate"])), Color(0.55, 0.85, 0.45)))
		if gun:
			left.add_child(_stat_row("Holds", float(w.get("mag", 1)) / 6.0, "%d, reload %s" % [int(w.get("mag", 1)), "one at a time" if bool(w.get("reload_each", false)) else ("%.1f s" % float(w.get("reload", 0.0)) if float(w.get("reload", 0.0)) > 0.0 else "instant")], Color(0.8, 0.75, 0.5)))
		left.add_child(_stat_row("Noise", float(w["noise"]) / 95.0, "monsters hear it %d m away" % int(w["noise"]), Color(0.95, 0.55, 0.25)))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 2)
		card.add_child(grid)
		grid.add_child(_label("To stop a...", 14, DIM, false))
		grid.add_child(_label("hits" + (" (to the head)" if heads else (" (up close)" if wid == "shotgun" else "")), 14, DIM, false))
		for kind in GUIDE_CREATURES:
			grid.add_child(_label(str(GUIDE_CREATURES[kind]), 15, TEXT, false))
			var n := shots_to_stop(str(wid), str(kind))
			var t := "%d" % n
			if heads and n > 0:
				t += "   (no head!)" if bool(GameData.CREATURES[kind].get("headless", false)) else "   (%d)" % shots_to_stop(str(wid), str(kind), true)
			if n == 0:
				t = "nothing hurts it" if kind == "tailypo" else "can't hurt her: only silver"
			var col := BAD if n == 0 else (GOOD if n <= 2 else (TEXT if n <= 5 else (ACCENT if n <= 10 else BAD)))
			grid.add_child(_label(t, 15, col, false))
		var sep := HSeparator.new()
		guide_box.add_child(sep)


## The weapons the guide shows: every weapon in this game, but not a lamp (Cryptid Forest 2's searchlight).
func _guide_weapons() -> Array:
	return GameData.weapon_order().filter(func(w): return str(GameData.WEAPONS[w]["kind"]) != "lamp")


func _where_to_get(wid: String) -> String:
	for sid in GameData.SHOPS:
		if (GameData.shop(sid).get("weapons", []) as Array).has(wid):
			return "%s, $%d" % ["Hank's" if sid == "gun_store" else "Mae's", int(GameData.WEAPONS[wid]["price"])] + (", or make one at a workbench" if wid == "bow" else "")
	return "Make one at a workbench"


func _stat_row(name: String, frac: float, text: String, col: Color) -> HBoxContainer:
	var row := _hbox(10)
	var l := _label(name, 15, TEXT, false)
	l.custom_minimum_size = Vector2(70, 0)
	row.add_child(l)
	var bar := _StatBar.new()
	bar.frac = clampf(frac, 0.03, 1.0)
	bar.col = col
	bar.custom_minimum_size = Vector2(200, 16)
	row.add_child(bar)
	row.add_child(_label(text, 14, DIM, false))
	return row


## A simple filled bar for the weapon guide.
class _StatBar extends Control:
	var frac := 0.5
	var col := Color.WHITE

	func _draw() -> void:
		var r := Rect2(Vector2(0, size.y * 0.2), Vector2(size.x, size.y * 0.6))
		draw_rect(r, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), col)
		draw_rect(r, Color(0, 0, 0, 0.8), false, 1.0)


## A little picture for the map's key: the arrow, a dot, a box or a line, in the map's own colours.
class _KeySwatch extends Control:
	var col := Color.WHITE
	var shape := "dot"

	func _draw() -> void:
		var c := size * 0.5
		match shape:
			"arrow":
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -10), c + Vector2(8, 8), c + Vector2(0, 4), c + Vector2(-8, 8)]), Color(0, 0, 0))
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(6, 6), c + Vector2(0, 3), c + Vector2(-6, 6)]), col)
			"dot":
				draw_circle(c, 7.0, Color(0, 0, 0, 0.8))
				draw_circle(c, 5.5, col)
			"box":
				draw_rect(Rect2(c - Vector2(8, 6), Vector2(16, 12)), col)
				draw_rect(Rect2(c - Vector2(8, 6), Vector2(16, 12)), Color(0, 0, 0), false, 1.0)
			"line":
				draw_line(c - Vector2(10, 0), c + Vector2(10, 0), col, 4.0)
