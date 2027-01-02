extends Node
## Buying, selling and crafting several at once (hud.gd, stepper.gd), with real mouse clicks. No valley is built, so
## it takes seconds and can run headless:
##   godot --headless --path . res://scenes/trade_test.tscn -- --profile=t_trade [--part2] [--pics=/some/folder (windowed)]

var hud: Hud
var ok := 0
var bad := 0


func _check(good: bool, what: String) -> void:
	if good:
		ok += 1
	else:
		bad += 1
	print("PT %s %s" % ["PASS" if good else "FAIL", what])


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _ready() -> void:
	if not Settings.arg("profile", "").begins_with("t_"):
		print("PT FAIL run it with --profile=t_something: it changes the character")
		get_tree().quit(1)
		return
	hud = Hud.new()
	add_child(hud)
	hud.setup(null)
	await _wait(0.3)
	await _buying()
	await _selling()
	await _crafting()
	_money_machine()
	await _menus()
	await _pictures()
	print("PT RESULT %d ok, %d failed" % [ok, bad])
	get_tree().quit(0 if bad == 0 else 1)


## Without a game behind it the HUD doesn't run its own frame.
func _process(_d: float) -> void:
	if hud and hud.root:
		hud._freshen()


# ---------------------------------------------------------------- helpers
## What a row says: its name, then its price.
func _words(row: Node) -> Array:
	return row.get_children().filter(func(c): return c is Label)


func _rows(box: Node) -> Array:
	return box.get_children().filter(func(c): return c is HBoxContainer)


func _row_of(box: Node, text: String) -> HBoxContainer:
	for r in _rows(box):
		for c in r.find_children("*", "Label", true, false):
			if text in (c as Label).text:
				return r
	return null


func _btn(row: Node, text: String) -> Button:
	if row == null:
		return null
	for b in row.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text):
			return b
	return null


## A real press of the left button on `b`, held for `secs`.
func _press(b: Button, secs: float = 0.04) -> void:
	if b == null or b.disabled:
		print("  (no such button, or greyed out)")
		return
	var sc := hud.shop_list.get_parent() as ScrollContainer if hud._open == "shop" else hud.bench_list.get_parent() as ScrollContainer
	if sc.is_ancestor_of(b):
		sc.ensure_control_visible(b)
		await get_tree().process_frame
		await get_tree().process_frame
	var at := get_viewport().get_screen_transform() * b.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = at
	Input.parse_input_event(mv)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed = down
		e.position = at
		Input.parse_input_event(e)
		await _wait(secs if down else 0.08)


## Nothing in a row sticks out of the list or lies over its neighbour.
func _fits(box: Node, what: String) -> void:
	var wide: float = (box.get_parent() as Control).size.x
	var out := []
	for r: Control in box.get_children():
		if r.size.x > wide + 0.5:
			out.append("%.0f of %.0f" % [r.size.x, wide])
		var x := 0.0
		for c: Control in (r.get_children() if r is HBoxContainer else []):
			if c.position.x < x - 0.5 or c.position.x + c.size.x > wide + 0.5:
				out.append(str(c))
			x = c.position.x + c.size.x
	_check(out.is_empty(), "%s: every row fits (%d rows; %s)" % [what, box.get_child_count(), out])


func _pic(n: String) -> void:
	var dir := Settings.arg("pics", "")
	if dir == "":
		return
	RenderingServer.force_draw()   # (a window that's behind another one draws nothing by itself)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])


# ---------------------------------------------------------------- the checks
func _buying() -> void:
	Profile.reset_character()
	Profile.money = 100
	hud.open_shop("gun_store")
	await _wait(0.4)
	_fits(hud.shop_list, "Hank's")
	var row := _row_of(hud.shop_list, ".357 rounds")
	_check(_btn(row, "Buy").text == "Buy" and _btn(row, "-").disabled, "a row starts at one")
	await _press(_btn(row, "+"))
	await _press(_btn(row, "+"))
	_check(_btn(row, "Buy").text == "Buy 3" and _words(row)[1].text == "$54" and "x36" in _words(row)[0].text and Profile.money == 100,
		"two clicks on +: '%s', %s, '%s', nothing spent yet" % [_btn(row, "Buy").text, _words(row)[1].text, _words(row)[0].text])
	await _press(_btn(row, "-"))
	_check(_btn(row, "Buy").text == "Buy 2", "- takes one off again")
	await _press(_btn(row, "Max"))
	_check(_btn(row, "Buy").text == "Buy 5" and _btn(row, "+").disabled, "Max is what you can pay for: '%s'" % _btn(row, "Buy").text)
	await _pic("buy")
	await _press(_btn(row, "Buy"))
	_check(Profile.money == 10 and Profile.count("ammo_357") == 60, "one click buys them all ($%d left, %d rounds)" % [Profile.money, Profile.count("ammo_357")])
	await _wait(0.1)
	_check(_btn(_row_of(hud.shop_list, ".357 rounds"), "Need $8") != null, "then it says what you're short of")
	# holding + down runs, and other news in the meantime (a reward, a friend) doesn't stop it
	Profile.money = 5000
	Profile.changed.emit()
	await _wait(0.2)
	row = _row_of(hud.shop_list, "Scrap")
	get_tree().create_timer(0.5).timeout.connect(func(): Profile.add_item("wood", 1))
	await _press(_btn(row, "+"), 2.0)
	var got := hud._amount("buy:scrap")
	_check(got >= 20 and got <= 99, "holding + for 2 seconds gets to %d" % got)
	await _press(_btn(_row_of(hud.shop_list, "Scrap"), "-"), 3.5)
	_check(hud._amount("buy:scrap") == 1, "holding - brings it back to 1")
	await _press(_btn(_row_of(hud.shop_list, "Scrap"), "Max"))
	_check(hud._amount("buy:scrap") == 99, "99 is the most in one go")
	hud.close_all()
	hud.open_shop("gun_store")
	await _wait(0.3)
	_check(hud._amount("buy:scrap") == 1, "the next visit starts at one again")
	# the number never outlives the money
	row = _row_of(hud.shop_list, ".357 rounds")
	await _press(_btn(row, "+"))
	await _press(_btn(row, "+"))
	Profile.money = 20
	Profile.changed.emit()
	await _wait(0.2)
	row = _row_of(hud.shop_list, ".357 rounds")
	_check(_btn(row, "Buy").text == "Buy", "with less money the number comes down ('%s')" % _btn(row, "Buy").text)
	hud._buy_item("ammo_357", 12, 18, 2)
	hud._buy_item("ammo_357", 12, 18, -3)
	_check(Profile.money == 20, "buying more than you can pay for, or less than one, does nothing")
	hud.close_all()
	Profile.money = 400
	hud.open_shop("trading_post")
	await _wait(0.3)
	_fits(hud.shop_list, "Mae's")
	row = _row_of(hud.shop_list, "Bandage")
	for i in 3:
		await _press(_btn(row, "+"))
	await _pic("buy_mae")
	await _press(_btn(row, "Buy"))
	_check(Profile.money == 352 and Profile.count("bandage") == 6, "four bandages at Mae's in one click")
	hud.close_all()


func _selling() -> void:
	Profile.reset_character()
	Profile.money = 0
	Profile.items = {"fur_squirrel": 9, "hide_deer": 7, "raw_meat": 12, "ammo_357": 30}
	hud.open_shop("trading_post")
	await _wait(0.2)
	await _press(hud.shop_sell_btn)
	await _wait(0.2)
	_fits(hud.shop_list, "selling to Mae")
	var nm := str(GameData.ITEMS["hide_deer"]["name"])
	var each := int(GameData.ITEMS["hide_deer"]["sell"])
	var row := _row_of(hud.shop_list, nm)
	_check(_btn(row, "Sell 1") != null, "selling starts at one")
	for i in 3:
		await _press(_btn(row, "+"))
	await _pic("sell")
	await _press(_btn(row, "Sell 4"))
	_check(Profile.count("hide_deer") == 3 and Profile.money == 4 * each, "sold 4 of 7 hides for $%d" % Profile.money)
	row = _row_of(hud.shop_list, nm)
	await _press(_btn(row, "+"), 1.2)
	_check(_btn(row, "Sell 3") != null and _btn(row, "+").disabled, "never more than you have")
	await _press(_btn(row, "Sell all"))
	_check(Profile.count("hide_deer") == 0 and Profile.money == 7 * each and _row_of(hud.shop_list, nm) == null, "Sell all still sells the rest")
	hud.close_all()


func _crafting() -> void:
	Profile.reset_character()
	Profile.items = {"wood": 9, "scrap": 3, "cloth": 11, "raw_meat": 8, "lamp_oil": 1, "silver_coin": 2}
	hud.open_workbench()
	await _wait(0.3)
	_fits(hud.bench_list, "the workbench")
	var row := _row_of(hud.bench_list, "Arrows")
	await _press(_btn(row, "+"))
	await _press(_btn(row, "+"))
	var needs: String = (row.find_children("*", "RichTextLabel", true, false)[0] as RichTextLabel).text
	_check(_btn(row, "Craft").text == "Craft 3" and "9/6" in needs and "3/3" in needs and "Makes 18" in needs and _btn(row, "+").disabled,
		"three lots of arrows: '%s', %s" % [_btn(row, "Craft").text, needs])
	await _pic("craft")
	await _press(_btn(row, "Craft"))
	_check(Profile.count("arrows") == 18 and Profile.count("wood") == 3 and Profile.count("scrap") == 0, "one click makes 18 arrows (%d; wood %d, scrap %d left)" % [Profile.count("arrows"), Profile.count("wood"), Profile.count("scrap")])
	row = _row_of(hud.bench_list, "Cook meat")
	await _press(_btn(row, "Max"))
	await _press(_btn(row, "Craft 8"))
	_check(Profile.count("cooked_meat") == 8 and Profile.count("raw_meat") == 0, "Max cooks all the meat")
	row = _row_of(hud.bench_list, "Molotov")
	_check(_btn(row, "+") == null and not _btn(row, "Craft").disabled, "enough for only one: just the Craft button")
	row = _row_of(hud.bench_list, "Torch")
	_check(_btn(row, "+") == null, "a torch is made one at a time")
	await _press(_btn(row, "Craft"))
	_check(Profile.weapons.has("torch"), "and it's made")
	hud._craft(GameData.RECIPES[3], 5)
	hud._craft(GameData.RECIPES[4], 0)
	_check(Profile.count("arrows") == 18 and Profile.count("bandage") == 0, "crafting more than you can, or none, does nothing")
	hud.close_all()


## Nothing made from things in the shops may sell for more than they cost (buying and crafting 99 at a time would print money).
func _money_machine() -> void:
	var cost := {}
	for sid in GameData.SHOPS:
		for e in GameData.shop(sid)["buy"]:
			cost[e[0]] = minf(cost.get(e[0], 1e9), float(e[2]) / float(e[1]))
	var wrong := []
	for id in cost:
		if float(GameData.ITEMS[id].get("sell", 0)) > cost[id]:
			wrong.append(id)
	for r in GameData.RECIPES:
		var c := 0.0
		for k in r["needs"]:
			c += float(cost.get(k, 1e9)) * int(r["needs"][k])
		var v := 0.0
		for k in r["gives"]:
			if k != "weapon":
				v += float(GameData.ITEMS[k].get("sell", 0)) * int(r["gives"][k])
		if v > c:
			wrong.append("%s ($%.0f of things sells for $%.0f)" % [r["id"], c, v])
	_check(wrong.is_empty(), "nothing can be bought, crafted and sold at a profit (%s)" % [wrong])


## Everything that can stand in a list has a picture of its own, and they move.
func _pictures() -> void:
	var M := preload("res://scripts/game/item_models.gd")
	var ids := []
	for sid in GameData.SHOPS:
		var sh := GameData.shop(sid)
		ids += sh["buy"].map(func(e): return e[0]) + sh.get("weapons", []) + sh.get("gear", []) + sh.get("armor", [])
	for r in GameData.RECIPES:
		ids.append(r["gives"].get("weapon", r["gives"].keys()[0]))
	for id in GameData.ITEMS:
		if int(GameData.ITEMS[id].get("sell", 0)) > 0:
			ids.append(id)
	var uniq := {}
	for id in ids:
		uniq[id] = true
	var plain := uniq.keys().filter(func(id): return not M.known(id))
	_check(plain.is_empty(), "all %d things in the shops and at the bench have their own picture (%s)" % [uniq.size(), plain])
	_check(uniq.size() <= 81, "and there's a cell for each")
	Profile.reset_character()
	Profile.money = 500
	hud.open_shop("trading_post")
	await _wait(0.3)
	var ic = hud._icons
	var n := 0
	for id in ic._cells:
		n += int((ic._cells[id]["pivot"] as Node3D).visible)
	var a: float = ic._cells["beans"]["spin"].rotation.y if ic._cells.has("beans") else 0.0
	var seen: int = ic._shown.size()
	hud.close_all()
	await _wait(0.2)
	var t0 := Time.get_ticks_usec()
	hud.open_shop("gun_store")
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check(n > 0 and n < seen, "only what's in sight in the list is drawn (%d of %d)" % [n, seen])
	_check(ms < 50.0, "a shop opens quickly (%.1f ms)" % ms)
	hud.close_all()
	if Settings.arg("pics", "") != "":   # every picture, big, on one sheet
		for id in uniq:
			ic._cell(id)
		for id in ic._cells:
			ic._cells[id]["pivot"].visible = true
			ic._turn(ic._cells[id])
		ic.sv.size = Vector2i(1440, 1440)
		ic.sv.transparent_bg = false
		for i in 3:
			ic.sv.render_target_update_mode = SubViewport.UPDATE_ONCE
			RenderingServer.force_draw()
		ic.sv.get_texture().get_image().save_png(Settings.arg("pics") + "/sheet.png")


## Every menu stays on the screen (1600 x 900, the smallest the game lays out for), with everything there is in the pack.
func _menus() -> void:
	Profile.reset_character()
	Profile.money = 99999
	for id in GameData.ITEMS:
		Profile.items[id] = 88
	Profile.weapons = GameData.weapon_order().duplicate()
	Profile.armors = GameData.ARMOR_ORDER.duplicate()
	var scr := get_viewport().get_visible_rect()
	if scr.size.y > 900.0:   # a headless window is square: measure against the lowest screen instead
		scr = scr.grow_individual(0, -(scr.size.y - 900.0) * 0.5, 0, -(scr.size.y - 900.0) * 0.5)
	hud._set_open("inventory")
	hud._rebuild_inventory()
	for tab: String in ["pack", "guide"]:
		hud.show_inv_tab(tab)
		await _wait(0.3)
		var b: Rect2 = hud.inv_panel.get_global_rect()
		_check(scr.encloses(b), "Tab, %s: the menu fits the screen (%.0f x %.0f at %.0f, %.0f on %.0f x %.0f)" % [tab, b.size.x, b.size.y, b.position.x, b.position.y, scr.size.x, scr.size.y])
		if tab == "pack":
			for col: Control in [hud.inv_items, hud.inv_gear, hud.inv_char]:
				_fits(col, "Tab, a column")
			await _pic("tab")
	hud._map_box.visible = true
	hud._guide_scroll.visible = false
	await _wait(0.2)
	_check(scr.encloses(hud.inv_panel.get_global_rect()), "Tab, map: fits the screen")
	for w: Array in [["shop", hud.shop_panel], ["workbench", hud.bench_panel], ["pause", hud.pause_panel]]:
		hud._set_open(w[0])
		if w[0] == "shop":
			hud.shop_id = "trading_post"
			hud.shop_tab = "sell"
		hud._dirty = true
		await _wait(0.3)
		var b: Rect2 = (w[1] as Control).get_global_rect()
		_check(scr.encloses(b), "%s: fits the screen (%.0f x %.0f)" % [w[0], b.size.x, b.size.y])
		if w[0] == "shop":
			_fits(hud.shop_list, "selling everything there is")
	hud.close_all()
