extends Control
## Main menu, LAN lobby, character sheet and settings. All UI is built in code.
##
## Test flags (after "--"): --host, --join=IP, --autostart=N (host starts once N players are in),
## --solo (host and start straight away).

const ACCENT := Color(0.95, 0.7, 0.3)
const TEXT := Color(0.9, 0.87, 0.8)
const DIM := Color(0.62, 0.6, 0.55)
const WARN := Color(0.95, 0.45, 0.35)

var bg_mat: ShaderMaterial
var screens := {}
var current := ""
var char_return := "main"
var settings_return := "main"
var status_labels: Array = []

var name_edit: LineEdit
var ip_edit: LineEdit
var hosts_box: VBoxContainer
var discovery_note: Label
var _hosts_sig := ""

var roster_box: VBoxContainer
var lobby_campaign: Label
var lobby_info: Label
var start_btn: Button
var leave_btn: Button
var lobby_title: Label
var survivors_label: Label
var newcamp_btn: Button
var chapters_btn: Button
var chapters_box: VBoxContainer
var diff_buttons := {}
var diff_desc: Label

var char_box: VBoxContainer

var _refresh_t := 0.0
var _autostart := 0


static var _app_menu_done := false


## The Mac's menu bar: the game's name > the version, and a link to the downloads page.
func _add_app_menu() -> void:
	if _app_menu_done or not NativeMenu.has_feature(NativeMenu.FEATURE_GLOBAL_MENU):
		return
	_app_menu_done = true
	var app := NativeMenu.get_system_menu(NativeMenu.APPLICATION_MENU_ID)
	# tagged "cf_..." so Settings.drop_app_menu can take them out again before the game quits
	var i := NativeMenu.add_item(app, "%s version %s" % [Settings.game_name(), GameData.GAME_VERSION], Callable(), Callable(), "cf_version", KEY_NONE, 0)
	NativeMenu.set_item_disabled(app, i, true)
	NativeMenu.add_item(app, "Download the latest version...", Settings.open_downloads, Callable(), "cf_download", KEY_NONE, 1)



func _ready() -> void:
	_add_app_menu()
	if Settings.has_arg("screenshot") and not Settings.has_arg("show") and not Settings.has_arg("solo") and not Settings.has_arg("host") and not Settings.has_arg("join"):   # (menu shots)
		get_tree().create_timer(float(Settings.arg("shot-delay", "4")), true).timeout.connect(func() -> void:
			get_viewport().get_texture().get_image().save_png(Settings.arg("screenshot"))
			get_tree().quit())
	if Settings.has_arg("menu-page"):   # (menu shots: --menu-page=settings)
		show_screen.call_deferred(Settings.arg("menu-page"))
	# A solo game paused from its menu must never leave the lobby frozen.
	get_tree().paused = false
	Net.hide_loading()
	if Settings.has_arg("probe"):
		print("MENU ready paused=", get_tree().paused)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Music.menu_mood()
	_build_background()
	_build_main()
	_build_lobby()
	_build_character_screen()
	_build_settings()
	_build_chapters()
	Net.status.connect(_on_status)
	Net.roster_changed.connect(_on_roster_changed)
	Net.hosts_changed.connect(_refresh_hosts)
	if Net.is_online():
		show_screen("lobby")
	else:
		show_screen("main")
	if Net.end_reason != "":
		_on_status(Net.end_reason)
	elif Net.last_status != "" and not Net.is_online():
		_on_status(Net.last_status)
		Net.last_status = ""
	# Command-line test helpers. Engine meta survives scene changes, so a returning host
	# doesn't auto-start the night again.
	if Profile.came_along:
		_on_status("Your character from Part 1 came along (copied once): same name, level, money and guns!")
		Profile.came_along = false   # (once)
	_autostart = int(Settings.arg("autostart", "0"))
	if Settings.has_arg("solo"):
		_autostart = 1
	if not Engine.has_meta("menu_auto_connect_done"):
		Engine.set_meta("menu_auto_connect_done", true)
		if Settings.has_arg("solo") and not Net.is_online():
			_do_play.call_deferred()   # (the same as pressing Play)
		elif Settings.has_arg("show") and not Net.is_online():   # --show=bear: the monster guide, open at that one
			_do_show.call_deferred()
		elif Settings.has_arg("host") and not Net.is_online():
			_do_host.call_deferred()
		elif Settings.has_arg("menu-camp") and not Net.is_online():
			_do_play.call_deferred()   # screenshots: your camp after pressing Play
		elif Settings.has_arg("join") and not Net.is_online():
			_do_join.call_deferred(Settings.arg("join"))


func _process(delta: float) -> void:
	if bg_mat:
		bg_mat.set_shader_parameter("res", size)
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 1.0
		if current == "main":
			_refresh_hosts()
		elif current == "lobby":
			_refresh_lobby_info()
	if _autostart > 0 and not Engine.has_meta("menu_auto_start_done") and Net.is_host() \
			and Net.players.size() >= _autostart:
		Engine.set_meta("menu_auto_start_done", true)
		_on_status("Starting the night...")
		if Settings.has_arg("replay"):
			Net.start_chapter(int(Settings.arg("replay")))
		else:
			Net.start_game()


# ------------------------------------------------------------ navigation
func show_screen(screen_name: String) -> void:
	if current == "main" and screen_name != "main":
		Net.stop_listening()
	for k in screens:
		(screens[k] as Control).visible = (k == screen_name)
	current = screen_name
	match screen_name:
		"main":
			var ok: bool = Net.start_listening()
			discovery_note.text = "" if ok else "Network discovery unavailable, join by IP instead."
			name_edit.text = Profile.player_name
			_hosts_sig = "?"
			_refresh_hosts()
		"lobby":
			_refresh_lobby()
		"character":
			_build_character()
		"chapters":
			_refresh_chapters()


func _open_character(from: String) -> void:
	char_return = from
	show_screen("character")


func _open_settings(from: String) -> void:
	settings_return = from
	show_screen("settings")


func _on_status(text: String) -> void:
	for l in status_labels:
		(l as Label).text = text


func _on_roster_changed() -> void:
	if Net.is_online():
		if current == "main":
			show_screen("lobby")
		elif current == "lobby":
			_refresh_lobby()
	else:
		if char_return == "lobby":
			char_return = "main"
		if settings_return == "lobby":
			settings_return = "main"
		if current == "lobby":
			show_screen("main")


# ------------------------------------------------------------ actions
func _save_name() -> void:
	var n := name_edit.text.strip_edges()
	if n != "":
		Profile.player_name = n
		Profile.save_profile()


func _on_name_changed(t: String) -> void:
	var n := t.strip_edges()
	if n == "":
		return
	Profile.player_name = n
	Profile.save_profile()


func _do_host() -> void:
	_save_name()
	var err: String = Net.host_game()
	if err != "":
		_on_status(err)
		return
	_on_status("Hosting. Waiting for friends to join...")
	show_screen("lobby")


## Play on your own: straight to your camp (pick how hard, then Play).
func _do_play() -> void:
	_save_name()
	var err: String = Net.host_game(true)
	if err != "":
		_on_status(err)
		return
	_on_status("")
	show_screen("lobby")


func _do_show() -> void:
	_save_name()
	var err: String = Net.start_show()
	if err != "":
		_on_status(err)


func _do_join(ip: String) -> void:
	_save_name()
	var err: String = Net.join_game(ip)
	if err != "":
		_on_status(err)


func _do_leave() -> void:
	var was_solo: bool = Net.solo
	Net.leave(false)
	_on_status("" if was_solo else "You left the camp.")
	show_screen("main")


func _do_start() -> void:
	if not Net.is_host():
		return
	_on_status("Starting...")
	Net.start_game()


func _do_new_campaign() -> void:
	_confirm("Start a brand-new campaign? The current world, day count and story progress on this computer will be lost.", func():
		Net.reset_campaign()
		_on_status("New campaign ready.")
		_refresh_lobby()
	)


func _confirm(text: String, on_yes: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = text
	d.title = "Are you sure?"
	d.ok_button_text = "Yes"
	d.cancel_button_text = "No"
	d.dialog_autowrap = true
	d.min_size = Vector2i(520, 160)
	add_child(d)
	d.confirmed.connect(on_yes)
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	d.popup_centered()


# ------------------------------------------------------------ main screen
func _build_main() -> void:
	var root := _screen("main")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 48)
	root.add_child(hb)

	var left := _vbox(14)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(left)
	# the name in two lines, close together: SURVIVE, and under it CRYPTID FOREST
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", -20)
	left.add_child(name_box)
	for line: Array in [["SURVIVE", 34, TEXT], ["CRYPTID FOREST", 70, ACCENT]]:
		var title := _label(line[0], line[1], line[2])
		title.add_theme_constant_override("outline_size", 12)
		title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		name_box.add_child(title)
	left.add_child(_label("Part 2, the Deep Line: a co-op horror under the mountain" if Settings.part2 else "Part 1: a co-op survival horror in the hollows of Appalachia", 20, DIM))
	left.add_child(_label("Version %s" % GameData.GAME_VERSION, 20, ACCENT))
	var news := _label(GameData.WHATS_NEW_2 if Settings.part2 else GameData.WHATS_NEW, 16, DIM)
	news.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	news.custom_minimum_size = Vector2(580, 0)
	news.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(news)
	left.add_child(_spacer(4))

	var panel := _panel()
	panel.custom_minimum_size = Vector2(580, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(panel)
	var v := _vbox(12)
	panel.add_child(v)
	v.add_child(_label("Your name", 18, DIM))
	name_edit = LineEdit.new()
	name_edit.text = Profile.player_name
	name_edit.max_length = 20
	name_edit.placeholder_text = "What should the others call you?"
	name_edit.text_changed.connect(_on_name_changed)
	v.add_child(name_edit)
	v.add_child(_spacer(6))
	# one big button for playing on your own: it's what most games are
	var play := _button("Play", _do_play, 36)
	play.custom_minimum_size = Vector2(0, 76)
	v.add_child(play)
	v.add_child(_label("Start your story, or carry on where you left off, on this computer.", 16, DIM))
	v.add_child(_spacer(6))
	v.add_child(_label("Play with friends on the same Wi-Fi", 21, ACCENT))
	v.add_child(_button("Host a game for friends", _do_host, 22))
	var jr := HBoxContainer.new()
	jr.add_theme_constant_override("separation", 10)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Or join: a friend's address, e.g. 192.168.1.20"
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_edit.text_submitted.connect(func(t: String): _do_join(t))
	jr.add_child(ip_edit)
	jr.add_child(_button("Join", func(): _do_join(ip_edit.text)))
	v.add_child(jr)
	v.add_child(_spacer(4))
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 10)
	br.add_child(_button("Character", func(): _open_character("main")))
	br.add_child(_button("Settings", func(): _open_settings("main")))
	br.add_child(_button("Quit", func(): get_tree().quit()))
	v.add_child(br)
	left.add_child(_spacer(8))
	left.add_child(_status_label())

	var right := _vbox(12)
	right.custom_minimum_size = Vector2(520, 0)
	hb.add_child(right)
	right.add_child(_spacer(12))
	var mg := _button("Monsters & dangerous animals", _do_show, 24)
	mg.custom_minimum_size = Vector2(0, 58)
	right.add_child(mg)
	right.add_child(_label("Meet them, see how they get you, and how to beat them.", 16, DIM))
	right.add_child(_gore_switch())   # (on this side: the left one is full on a 16:9 screen)
	right.add_child(_label("Off for the little ones: no blood, no kill scenes. For this computer only.", 16, DIM))
	var gp := _panel()
	gp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(gp)
	var gv := _vbox(10)
	gp.add_child(gv)
	gv.add_child(_label("Games on your network", 26, ACCENT))
	gv.add_child(_label("Everyone needs to be on the same Wi-Fi.", 16, DIM))
	discovery_note = _label("", 16, WARN)
	discovery_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gv.add_child(discovery_note)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(480, 380)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	gv.add_child(sc)
	hosts_box = _vbox(8)
	hosts_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(hosts_box)


## The switch on the home screen: blood, wounds and the kill scenes, all on or all off (Settings.blood, the same as
## the tick box in the Esc menu).
func _gore_switch() -> Button:
	var b := _button("", func() -> void:
		Settings.blood = not Settings.blood
		Settings.save(), 22)
	b.name = "GoreSwitch"
	var words := func() -> void:
		b.text = "Blood and gore:  %s" % ("ON" if Settings.blood else "OFF")
		b.add_theme_color_override("font_color", ACCENT if Settings.blood else Color(0.6, 1.0, 0.6))
	words.call()
	b.pressed.connect(words)
	return b


func _refresh_hosts() -> void:
	if hosts_box == null:
		return
	var keys: Array = Net.found_hosts.keys()
	keys.sort()
	var sig := ""
	for k in keys:
		var d: Dictionary = Net.found_hosts[k]
		sig += "%s|%s|%s|%s|%s|%s;" % [k, d.get("ip", ""), d.get("host", ""), d.get("players", 0), d.get("day", 1), d.get("in_game", false)]
	if sig == _hosts_sig:
		return
	_hosts_sig = sig
	_clear(hosts_box)
	if keys.is_empty():
		var l := _label("Looking for games... When a friend hosts, their camp shows up here.", 17, DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hosts_box.add_child(l)
		return
	for k in keys:
		var d: Dictionary = Net.found_hosts[k]
		var row := _panel(Color(0.06, 0.06, 0.06, 0.85))
		hosts_box.add_child(row)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		row.add_child(hb)
		var info := _vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(info)
		info.add_child(_label("%s's camp" % str(d.get("host", "Someone")), 21, TEXT))
		var players := int(d.get("players", 0))
		var mx := int(d.get("max", GameData.MAX_PLAYERS))
		var line := "%d/%d players  ·  Day %d" % [players, mx, int(d.get("day", 1))]
		if bool(d.get("in_game", false)):
			line += "  ·  in progress"
		info.add_child(_label(line, 16, DIM))
		var ip := str(d.get("ip", ""))
		var jb := _button("Join", func(): _do_join(ip))
		jb.disabled = players >= mx
		hb.add_child(jb)


# ------------------------------------------------------------ lobby
func _build_lobby() -> void:
	var root := _screen("lobby")
	var center := CenterContainer.new()
	root.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(820, 0)
	center.add_child(panel)
	var v := _vbox(14)
	panel.add_child(v)
	lobby_title = _label("CAMP", 56, ACCENT)
	v.add_child(lobby_title)
	lobby_campaign = _label("", 22, TEXT)
	v.add_child(lobby_campaign)
	lobby_info = _label("", 18, DIM)
	lobby_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(lobby_info)
	var dr := HBoxContainer.new()
	dr.add_theme_constant_override("separation", 10)
	var dl := _label("Difficulty", 22, ACCENT)
	dl.custom_minimum_size = Vector2(130, 0)
	dr.add_child(dl)
	for d in GameData.DIFFICULTY_ORDER:
		var id := str(d)
		var db := _button(str(GameData.DIFFICULTIES[id]["name"]), func(): Net.set_difficulty(id), 20)
		db.toggle_mode = true
		db.custom_minimum_size = Vector2(120, 40)
		dr.add_child(db)
		diff_buttons[id] = db
	v.add_child(dr)
	diff_desc = _label("", 17, DIM)
	diff_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(diff_desc)
	survivors_label = _label("Survivors", 22, ACCENT)
	v.add_child(survivors_label)
	roster_box = _vbox(6)
	v.add_child(roster_box)
	v.add_child(_spacer(6))
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 10)
	start_btn = _button("Start", _do_start, 24)
	br.add_child(start_btn)
	chapters_btn = _button("Chapters", func(): show_screen("chapters"))
	br.add_child(chapters_btn)
	newcamp_btn = _button("New campaign", _do_new_campaign)
	br.add_child(newcamp_btn)
	br.add_child(_button("Character", func(): _open_character("lobby")))
	br.add_child(_button("Settings", func(): _open_settings("lobby")))
	leave_btn = _button("Leave", _do_leave)
	br.add_child(leave_btn)
	v.add_child(br)
	v.add_child(_status_label())


func _refresh_lobby() -> void:
	if roster_box == null:
		return
	_clear(roster_box)
	var ids: Array = Net.players.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = Net.players[id]
		var pid := int(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		roster_box.add_child(row)
		var sw := ColorRect.new()
		sw.color = Net.player_color(pid)
		sw.custom_minimum_size = Vector2(18, 18)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)
		var nm := str(e.get("name", "Survivor"))
		if pid == Net.my_id():
			nm += " (you)"
		var nl := _label(nm, 21, TEXT)
		nl.custom_minimum_size = Vector2(260, 0)
		row.add_child(nl)
		var lv := _label("Lv %d" % int(e.get("level", 1)), 19, ACCENT)
		lv.custom_minimum_size = Vector2(70, 0)
		row.add_child(lv)
		var armor_id := str(e.get("armor", "canvas"))
		var ad: Dictionary = GameData.ARMORS.get(armor_id, GameData.ARMORS["canvas"])
		var al := _label(str(ad["name"]), 18, DIM)
		al.custom_minimum_size = Vector2(180, 0)
		row.add_child(al)
		if pid == 1:
			row.add_child(_label("HOST", 16, ACCENT))
	_refresh_lobby_info()


## "  ·  saved today at 10:08": so you can see it's your last game.
func _saved_when(s: String) -> String:
	if s.length() < 16:
		return ""
	var today := Time.get_date_string_from_system()
	var t := Time.get_datetime_dict_from_datetime_string(s, false)
	var months := ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "  ·  saved %s at %02d:%02d" % ["today" if s.begins_with(today) else "on %d %s" % [int(t["day"]), months[int(t["month"])]], int(t["hour"]), int(t["minute"])]


func _refresh_lobby_info() -> void:
	if lobby_campaign == null:
		return
	var c: Dictionary = Net.campaign
	var day := 1
	var chapter := 0
	var fresh := true
	if not c.is_empty():
		day = int(c.get("day", 1))
		chapter = int(c.get("chapter", 0))
		fresh = day == 1 and chapter == 0 and absf(float(c.get("hour", 16.0)) - 16.0) < 0.01
		if Settings.part2:
			fresh = not (c.get("flags", {}) as Dictionary).has("deep_down")
	var line := "Campaign: Day %d" % day
	if Settings.part2:
		if chapter < Story.P2:   # (a save from before Cryptid Forest 2 had chapters: Game moves it on the same way)
			chapter = Story.P2 + (1 if (c.get("flags", {}) as Dictionary).has("earl_told") else 0)
		line += "  ·  Chapter %d: %s" % [Story.chapter_number(chapter), str(Story.chapter_at(chapter)["title"])]
	elif chapter >= 0:
		line += "  ·  %s" % str(Story.chapter_at(chapter)["title"])
	line += _saved_when(str(c.get("saved", "")))
	if not Net.is_host() and not c.has("seed"):
		line = "You're joining %s's campaign." % Net.player_name(1)   # a joiner doesn't have the host's save
	lobby_campaign.text = line
	var host := Net.is_host()
	var cur := Net.difficulty_id()
	for id in diff_buttons:
		var db: Button = diff_buttons[id]
		db.set_pressed_no_signal(id == cur)
		db.disabled = not host
	if diff_desc:
		diff_desc.text = str(GameData.DIFFICULTIES[cur]["desc"]) + ("" if host else "  (the host chooses)")
	# playing on your own: a plainer camp (no network, no list of survivors, one big Play button)
	var alone: bool = Net.solo and host
	lobby_title.text = "YOUR CAMP" if alone else "CAMP"
	survivors_label.visible = not alone
	roster_box.visible = not alone
	leave_btn.text = "Back" if alone else "Leave"
	start_btn.add_theme_font_size_override("font_size", 30 if alone else 24)
	if alone:
		lobby_info.text = "Pick how hard you want it, then press Play. (To play with friends, go Back and choose Host a game.)"
		start_btn.text = "Play: start Day 1" if fresh else "Play: carry on, Day %d" % day
		if Settings.part2:
			lobby_info.text = "Hollow Creek's story is done, but Earl's friend Wade is still missing. Earl needs you. (Easy is best for little ones.)"
			start_btn.text = "Play: go down the Deep Line" if fresh else "Play: carry on, Day %d" % day
	elif host:
		var addrs: Array = Net.local_addresses()
		var at := ", ".join(PackedStringArray(addrs)) if not addrs.is_empty() else "(no local network address found: are you on Wi-Fi?)"
		lobby_info.text = "Friends on the same Wi-Fi can join at: %s\nThey'll also see your camp in their \"Games on your network\" list." % at
		start_btn.text = "Start: Day 1" if fresh else "Continue: Day %d" % day
		if Settings.part2:
			start_btn.text = "Start: the Deep Line" if fresh else "Continue: Day %d" % day
	else:
		lobby_info.text = "Waiting for the host to start..."
	start_btn.visible = host
	newcamp_btn.visible = host
	chapters_btn.visible = host


# ------------------------------------------------------------ character
func _build_character_screen() -> void:
	var root := _screen("character")
	var center := CenterContainer.new()
	root.add_child(center)
	var panel := _panel()
	center.add_child(panel)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(980, 760)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := _vbox(6)
	panel.add_child(col)
	var st := _status_label()
	st.text = ""
	col.add_child(st)
	col.add_child(sc)
	char_box = _vbox(10)
	char_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(char_box)


func _after_profile_change() -> void:
	Profile.save_profile()
	Net.update_my_summary()
	_build_character.call_deferred()


func _build_character() -> void:
	if char_box == null:
		return
	_clear(char_box)
	char_box.add_child(_label(Profile.player_name, 44, ACCENT))
	var need := GameData.xp_for_level(Profile.level)
	char_box.add_child(_label("Level %d   ·   XP %d / %d" % [Profile.level, Profile.xp, need], 22, TEXT))
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = need
	bar.value = Profile.xp
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(600, 14)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	char_box.add_child(bar)
	var pts := Profile.skill_points()
	char_box.add_child(_label("Money: $%d      Skill points to spend: %d" % [Profile.money, pts], 20, TEXT))

	char_box.add_child(_spacer(6))
	char_box.add_child(_label("Skills", 26, ACCENT))
	for id in GameData.skill_order():
		var info: Dictionary = GameData.SKILLS[id]
		var rank := Profile.skill_rank(id)
		var mx := int(info["max"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		char_box.add_child(row)
		var nl := _label(str(info["name"]), 20, TEXT)
		nl.custom_minimum_size = Vector2(170, 0)
		row.add_child(nl)
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 5)
		pips.custom_minimum_size = Vector2(70, 0)
		for i in range(mx):
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(14, 14)
			pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pip.color = ACCENT if i < rank else Color(0.2, 0.18, 0.15)
			pips.add_child(pip)
		row.add_child(pips)
		var dl := _label(str(info["desc"]), 17, DIM)
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(dl)
		var sid: String = id
		var plus := _button("+", func():
			if Profile.add_skill(sid):
				_after_profile_change()
		)
		plus.custom_minimum_size = Vector2(44, 0)
		plus.disabled = pts <= 0 or rank >= mx
		row.add_child(plus)

	char_box.add_child(_spacer(6))
	char_box.add_child(_label("Weapons", 26, ACCENT))
	char_box.add_child(_label("Each weapon has its own number key, shown under its picture at the top right of the screen. The mouse wheel goes through them all.", 16, DIM))
	for w in GameData.weapon_order():
		var wid := str(w)
		if not Profile.weapons.has(wid):
			continue
		var wd: Dictionary = GameData.WEAPONS[wid]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		char_box.add_child(row)
		var kl := _label("Key %d" % GameData.weapon_key(wid), 20, ACCENT)
		kl.custom_minimum_size = Vector2(80, 0)
		row.add_child(kl)
		var nl := _label(str(wd["name"]), 20, TEXT)
		nl.custom_minimum_size = Vector2(220, 0)
		row.add_child(nl)
		var dl := _label(str(wd.get("desc", "")), 16, DIM)
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(dl)

	char_box.add_child(_spacer(6))
	char_box.add_child(_label("Armor", 26, ACCENT))
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 12)
	char_box.add_child(arow)
	var aob := OptionButton.new()
	for a in Profile.armors:
		var ad: Dictionary = GameData.ARMORS.get(str(a), GameData.ARMORS["canvas"])
		aob.add_item("%s  (-%d%% damage)" % [str(ad["name"]), int(round(float(ad["reduction"]) * 100.0))])
	aob.select(maxi(0, Profile.armors.find(Profile.armor)))
	aob.custom_minimum_size = Vector2(340, 0)
	aob.item_selected.connect(func(idx: int):
		Profile.armor = str(Profile.armors[idx])
		_after_profile_change()
	)
	arow.add_child(aob)
	arow.add_child(_label("Buy better armor at Hank's gun store.", 16, DIM))

	char_box.add_child(_spacer(6))
	char_box.add_child(_label("Pack", 26, ACCENT))
	var parts: Array = []
	var item_keys: Array = Profile.items.keys()
	item_keys.sort()
	for k in item_keys:
		var n := int(Profile.items[k])
		if n <= 0:
			continue
		var idata: Dictionary = GameData.ITEMS.get(str(k), {"name": str(k)})
		parts.append("%s ×%d" % [str(idata["name"]), n])
	var pack := _label(", ".join(PackedStringArray(parts)) if not parts.is_empty() else "Empty.", 17, TEXT)
	pack.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pack.custom_minimum_size = Vector2(900, 0)
	char_box.add_child(pack)

	char_box.add_child(_spacer(10))
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 10)
	char_box.add_child(br)
	br.add_child(_button("Back", func(): show_screen(char_return), 22))
	br.add_child(_button("Reset skills", func():
		Profile.reset_skills()
		_after_profile_change()
	))
	br.add_child(_button("Reset character", func():
		_confirm("Reset your character? Level, skills, money, gear and pack go back to the start. Your name stays.", func():
			Profile.reset_character()
			_after_profile_change()
		)
	))


func _build_chapters() -> void:
	var root := _screen("chapters")
	var center := CenterContainer.new()
	root.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var v := _vbox(12)
	panel.add_child(v)
	v.add_child(_label("CHAPTERS", 48, ACCENT))
	var note := _label("Replay any chapter you've reached. Replays don't change your main campaign.", 18, DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	chapters_box = _vbox(8)
	v.add_child(chapters_box)
	v.add_child(_button("Back to camp", func(): show_screen("lobby")))


func _refresh_chapters() -> void:
	_clear(chapters_box)
	var best := Net.best_chapter()
	var first := Story.P2 if Settings.part2 else 0
	for i in range(first, Story.last_chapter(Settings.part2) + 1):
		var ch: Dictionary = Story.chapter_at(i)
		if (ch["objectives"] as Array).is_empty():
			continue
		var unlocked := i <= best
		var title := "Chapter %d:  %s" % [Story.chapter_number(i), str(ch["title"])]
		var b := _button(title if unlocked else title + "   (locked)", func(): Net.start_chapter(i), 20)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not unlocked
		chapters_box.add_child(b)


func _build_settings() -> void:
	var root := _screen("settings")
	var center := CenterContainer.new()
	root.add_child(center)
	var panel := _panel()
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var v := _vbox(14)
	panel.add_child(v)
	v.add_child(_label("Settings", 48, ACCENT))

	var sens_label := _label("", 19, TEXT)
	v.add_child(sens_label)
	var sens := _slider(0.0005, 0.006, 0.0001, Settings.mouse_sensitivity)
	var update_sens := func(val: float):
		Settings.mouse_sensitivity = val
		sens_label.text = "Mouse sensitivity: %.1f" % (val * 1000.0)
	update_sens.call(Settings.mouse_sensitivity)
	sens.value_changed.connect(update_sens)
	v.add_child(sens)

	var mv_label := _label("", 19, TEXT)
	v.add_child(mv_label)
	var mv := _slider(0.0, 1.0, 0.01, Settings.master_volume)
	var update_mv := func(val: float):
		Settings.master_volume = val
		mv_label.text = "Master volume: %d%%" % int(round(val * 100.0))
		Settings.apply_audio()
	update_mv.call(Settings.master_volume)
	mv.value_changed.connect(update_mv)
	v.add_child(mv)

	var mu_label := _label("", 19, TEXT)
	v.add_child(mu_label)
	var mu := _slider(0.0, 1.0, 0.01, Settings.music_volume)
	var update_mu := func(val: float):
		Settings.music_volume = val
		mu_label.text = "Music volume: %d%%" % int(round(val * 100.0))
		Settings.apply_audio()
	update_mu.call(Settings.music_volume)
	mu.value_changed.connect(update_mu)
	v.add_child(mu)

	var talk := CheckBox.new()
	talk.name = "VoicesBox"
	talk.text = "Voices: people say their lines out loud (the words are always on the screen)"
	talk.button_pressed = Settings.voices
	talk.toggled.connect(func(on: bool): Settings.voices = on)
	v.add_child(talk)

	var fog := CheckBox.new()
	fog.text = "Volumetric fog (visible flashlight beams; turn off if the game stutters)"
	fog.button_pressed = Settings.volumetric_fog
	fog.toggled.connect(func(on: bool): Settings.volumetric_fog = on)
	v.add_child(fog)

	var hold := CheckBox.new()
	hold.text = "Hold right click to aim (for a mouse). Off: click once to zoom in, again to zoom out (best on a trackpad)"
	hold.button_pressed = Settings.hold_to_aim
	hold.toggled.connect(func(on: bool): Settings.hold_to_aim = on)
	v.add_child(hold)

	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 12)
	qrow.add_child(_label("Quality", 19, TEXT))
	var q := OptionButton.new()
	q.add_item("Low (older Macs)", 0)
	q.add_item("High", 1)
	q.add_item("Ultra (best looking)", 2)
	q.select(clampi(Settings.quality, 0, 2))
	q.item_selected.connect(func(idx: int): Settings.choose_quality(idx))
	qrow.add_child(q)
	v.add_child(qrow)

	v.add_child(_spacer(6))
	v.add_child(_button("Back", _settings_back, 22))


func _settings_back() -> void:
	Settings.save()
	show_screen(settings_return)


# ------------------------------------------------------------ background
func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = BG_SHADER
	bg_mat = ShaderMaterial.new()
	bg_mat.shader = sh
	bg.material = bg_mat
	add_child(bg)


const BG_SHADER := """
shader_type canvas_item;
uniform vec2 res = vec2(1600.0, 900.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}
// 1.0 inside a row of pine silhouettes (plus the ground band under them).
float trees(vec2 p, float seed, float base, float h, float density) {
	float x = p.x * density + seed;
	float cell = floor(x);
	float r = hash(vec2(cell, seed));
	float fx = fract(x) - 0.5 - (r - 0.5) * 0.3;
	float th = base + h * (0.55 + 0.45 * r);
	float y = p.y;
	float w = 0.42 * (1.0 - clamp((y - base * 0.3) / th, 0.0, 1.0));
	w *= 0.55 + 0.45 * fract(-y * 24.0 / max(h, 0.1) + r * 3.0);
	float inside = step(abs(fx), w) * step(y, th) * step(0.12, r);
	float ground = step(y, base * 0.6);
	return max(inside, ground);
}
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float aspect = res.x / max(res.y, 1.0);
	vec2 p = vec2(uv.x * aspect, uv.y);
	vec3 col = mix(vec3(0.02, 0.025, 0.035), vec3(0.055, 0.065, 0.085), uv.y);
	vec2 mp = vec2(aspect * 0.8, 0.8);
	float md = length(p - mp);
	col += vec3(0.55, 0.6, 0.65) * smoothstep(0.058, 0.052, md) * 0.55;
	col += vec3(0.1, 0.11, 0.14) * exp(-md * 5.0);
	col = mix(col, vec3(0.035, 0.045, 0.055), trees(p, 3.0, 0.32, 0.26, 15.0));
	float f1 = fbm(vec2(p.x * 1.5 + TIME * 0.03, p.y * 3.0 - TIME * 0.01));
	col = mix(col, vec3(0.13, 0.15, 0.17), f1 * smoothstep(0.6, 0.15, uv.y) * 0.6);
	col = mix(col, vec3(0.018, 0.024, 0.03), trees(p, 7.0, 0.22, 0.34, 9.0));
	// a pair of red eyes that sometimes opens among the trees
	float period = 9.0;
	float slot = floor(TIME / period);
	float lt = fract(TIME / period) * period;
	vec2 ep = vec2(0.1 * aspect + hash(vec2(slot, 1.0)) * aspect * 0.55, 0.075 + hash(vec2(slot, 2.0)) * 0.06);
	float show = step(hash(vec2(slot, 3.0)), 0.7);
	float vis = smoothstep(0.0, 0.5, lt) * (1.0 - smoothstep(2.8, 3.3, lt)) * show;
	float blink = 1.0 - step(0.93, fract(lt * 0.6));
	vec2 d1 = (p - ep - vec2(-0.011, 0.0)) * vec2(1.0, 2.2);
	vec2 d2 = (p - ep - vec2(0.011, 0.0)) * vec2(1.0, 2.2);
	float eyes = smoothstep(0.006, 0.002, length(d1)) + smoothstep(0.006, 0.002, length(d2));
	float glow = exp(-length(d1) * 110.0) + exp(-length(d2) * 110.0);
	col += vec3(1.0, 0.12, 0.05) * (eyes * 1.6 + glow * 0.45) * vis * blink;
	float f2 = fbm(vec2(p.x * 2.5 - TIME * 0.05, p.y * 4.0 + 3.0));
	col = mix(col, vec3(0.1, 0.11, 0.13), f2 * smoothstep(0.38, 0.0, uv.y) * 0.55);
	col = mix(col, vec3(0.005, 0.007, 0.01), trees(p, 13.0, 0.1, 0.5, 5.0));
	vec2 c = UV - 0.5;
	col *= 1.0 - dot(c, c) * 1.3;
	COLOR = vec4(col, 1.0);
}
"""


# ------------------------------------------------------------ UI helpers
func _screen(screen_name: String) -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(s, 56)
	m.visible = false
	add_child(m)
	screens[screen_name] = m
	return m


func _label(text: String, font_size: int = 20, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _status_label() -> Label:
	var l := _label("", 18, ACCENT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 0)
	status_labels.append(l)
	return l


func _button(text: String, cb: Callable, font_size: int = 20) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	return b


func _click() -> void:
	Sfx.play("ui")


func _slider(lo: float, hi: float, step_value: float, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step_value
	s.value = value
	s.custom_minimum_size = Vector2(560, 28)
	return s


func _vbox(sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _panel(bg: Color = Color(0.025, 0.03, 0.035, 0.84)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, ACCENT.darkened(0.62), 1, 8, 22))
	return p


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _sb(bg: Color, border: Color, border_w: int, radius: int = 4, pad: float = 10.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 20
	var normal := _sb(Color(0.08, 0.07, 0.055, 0.92), ACCENT.darkened(0.5), 2, 4, 12)
	var hover := _sb(Color(0.17, 0.12, 0.06, 0.96), ACCENT, 2, 4, 12)
	var pressed := _sb(Color(0.3, 0.2, 0.08, 1.0), ACCENT.lightened(0.2), 2, 4, 12)
	var disabled := _sb(Color(0.05, 0.05, 0.05, 0.7), Color(0.22, 0.22, 0.22), 1, 4, 12)
	for t in ["Button", "OptionButton", "CheckBox"]:
		th.set_stylebox("normal", t, normal)
		th.set_stylebox("hover", t, hover)
		th.set_stylebox("pressed", t, pressed)
		th.set_stylebox("disabled", t, disabled)
		th.set_stylebox("focus", t, StyleBoxEmpty.new())
		th.set_color("font_color", t, TEXT)
		th.set_color("font_hover_color", t, ACCENT.lightened(0.25))
		th.set_color("font_pressed_color", t, Color(1, 1, 1))
		th.set_color("font_disabled_color", t, Color(0.42, 0.42, 0.42))
	th.set_stylebox("normal", "CheckBox", StyleBoxEmpty.new())
	th.set_stylebox("hover", "CheckBox", StyleBoxEmpty.new())
	th.set_stylebox("pressed", "CheckBox", StyleBoxEmpty.new())
	th.set_stylebox("normal", "LineEdit", _sb(Color(0.02, 0.02, 0.02, 0.92), Color(0.36, 0.3, 0.22), 1, 4, 10))
	th.set_stylebox("focus", "LineEdit", _sb(Color(0.02, 0.02, 0.02, 0.92), ACCENT, 2, 4, 10))
	th.set_color("font_color", "LineEdit", TEXT)
	th.set_color("font_placeholder_color", "LineEdit", Color(0.45, 0.43, 0.4))
	th.set_color("caret_color", "LineEdit", ACCENT)
	th.set_color("font_color", "Label", TEXT)
	th.set_stylebox("panel", "PanelContainer", _sb(Color(0.025, 0.03, 0.035, 0.84), ACCENT.darkened(0.62), 1, 8, 22))
	th.set_stylebox("background", "ProgressBar", _sb(Color(0.05, 0.05, 0.05, 0.9), Color(0.25, 0.22, 0.18), 1, 3, 0))
	th.set_stylebox("fill", "ProgressBar", _sb(ACCENT.darkened(0.15), ACCENT, 0, 3, 0))
	th.set_stylebox("panel", "PopupMenu", _sb(Color(0.04, 0.04, 0.045, 0.98), ACCENT.darkened(0.5), 1, 4, 8))
	th.set_stylebox("hover", "PopupMenu", _sb(Color(0.2, 0.14, 0.06, 1.0), ACCENT, 0, 2, 4))
	th.set_color("font_color", "PopupMenu", TEXT)
	th.set_color("font_hover_color", "PopupMenu", ACCENT.lightened(0.25))
	return th
