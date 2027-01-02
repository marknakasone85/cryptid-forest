extends RefCounted
## --pt-heat (with --playthrough), in either valley: the scope helmet from Hank's army surplus. Bought with real clicks,
## N four times round, by day and by night, what glows and what doesn't, bodies that cool, its protection, and that everything
## looks as before once it's off. --pt-heat=/some/folder: pictures too (windowed).

var pt
var game
var me


func run(p) -> void:
	pt = p
	game = p.game
	me = p.me
	game._t_spawn = 99999.0
	await pt._clear_creatures()
	pt.godmode = true
	Profile.items.erase("scope_helmet")
	Profile.items.erase("goggles")
	me.refresh_loadout()
	await _shop()
	await _keys()
	await _glow()
	await _mend()
	await _heap()
	if Settings.arg("pt-heat").begins_with("/"):
		await _pics(Settings.arg("pt-heat"))


func _at(h: float) -> void:
	game.hour = h
	game._clock.rpc(game.day, game.hour)
	game._update_env(true)
	await pt._wait(0.4)


func _shop() -> void:
	await _at(22.0)
	await pt._press("night_vision", 0.25)
	pt._check(not me.goggles_on, "N does nothing without goggles or a helmet")
	Profile.money = 1000
	var before: float = GameData.armor_reduction(me.summary)
	await pt._buy_at("hank", "Four-eye scope helmet", 1)
	pt._check(Profile.count("scope_helmet") == 1 and Profile.money == 0, "Hank sells the scope helmet for $1000 ($%d left)" % Profile.money)
	pt._check(absf(GameData.armor_reduction(me.summary) - before - 0.1) < 0.001, "it takes 10%% off the damage (%.2f -> %.2f)" % [before, GameData.armor_reduction(me.summary)])
	pt._check(bool(Net.players.get(me.peer_id, {}).get("helmet", false)), "friends are told you wear it")
	pt.hud.close_all()
	await pt._wait(0.5)
	while pt.hud.is_ui_open():      # (the short pause after a menu is in real time; a test can be faster)
		await pt._wait(0.05)


func _n() -> void:
	await pt._press("night_vision", 0.25)
	await pt._wait(0.4)


func _view() -> String:
	var w: World = game.world
	if w.thermal and me.goggles_on and pt.hud.heat.screen.visible and not pt.hud.nv_layer.visible and not w.night_vision:
		return "thermal"
	if w.night_vision and me.goggles_on and pt.hud.nv_layer.visible and not pt.hud.heat.screen.visible and not w.thermal:
		return "night vision"
	return "plain" if not me.goggles_on and not w.thermal and not w.night_vision and not pt.hud.nv_layer.visible and not pt.hud.heat.screen.visible else "mixed up"


func _less() -> float:
	return GameData.armor_reduction(me.summary)


func _keys() -> void:
	await _at(22.0)
	var bare := _less() - GameData.HELMET_REDUCTION
	var seen: Array = []
	for i in range(8):       # twice round
		await _n()
		seen.append([_view(), me.has_helmet(), absf(_less() - bare) > 0.05, bool(Net.players.get(me.peer_id, {}).get("helmet", false))])
	var round := [["night vision", true, true, true], ["thermal", true, true, true], ["plain", false, false, false], ["plain", true, true, true]]
	pt._check(seen == round + round, "N, one step a press: night vision, thermal, all off (and no protection), helmet on, and round again %s" % ["" if seen == round + round else str(seen)])
	await _n()
	await _at(11.0)
	pt._check(_view() == "plain" and me.has_helmet(), "night vision goes off in daylight, the helmet stays on")
	await _n()
	pt._check(_view() == "thermal", "N by day skips night vision: thermal")
	await _n()
	pt._check(_view() == "plain" and not me.has_helmet(), "and off")
	Profile.load_profile()
	pt._check(not Profile.helmet_on and Profile.count("scope_helmet") == 1, "the save remembers it's off")
	await _n()
	Profile.load_profile()
	pt._check(Profile.helmet_on, "and that it's on")
	await _at(23.0)
	# the plain goggles still work as ever without the helmet
	Profile.items.erase("scope_helmet")
	Profile.add_item("goggles", 1)
	await pt._press("night_vision", 0.25)
	await pt._wait(0.3)
	pt._check(_view() == "night vision", "the $200 goggles alone: night vision, as before")
	await pt._press("night_vision", 0.25)
	Profile.add_item("scope_helmet", 1)
	me.wear_helmet(true)


func _skins(c: Creature) -> Array:
	return c.model.find_children("*", "MeshInstance3D", true, false).filter(func(m): return not m.has_meta("fur"))


func _furs(c: Creature) -> Array:
	return c.model.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.has_meta("fur"))


func _warm(c: Creature) -> bool:
	return _skins(c).all(func(m): return m.material_overlay == pt.hud.heat._warm_mat())


func _bring(kind: String, d: float, side: float = 0.0) -> Creature:
	var f: Vector3 = me.look_dir()
	f.y = 0.0
	f = f.normalized()
	var at: Vector3 = me.global_position + f * d + f.cross(Vector3.UP) * side
	at.y = game.world.ground_y(at) + 0.3
	var c: Creature = game.spawn_creature(kind, at)
	c.frozen = true
	return c


func _glow() -> void:
	await _at(23.0)
	var deer := _bring("deer", 14.0)
	var hide := _bring("hidebehind", 14.0, 5.0)
	var fur0 := _furs(deer).filter(func(m): return m.visible).size()
	await pt._wait(0.4)
	pt._check(not _warm(deer), "nothing is painted while it's off")
	await _n()
	await _n()
	pt._check(_warm(deer), "a deer glows")
	pt._check(not _warm(hide), "the Hidebehind gives off no heat at all")
	var hands: Array = me.vm["root"].find_children("Hand*", "", true, false)
	pt._check(not hands.is_empty() and hands.all(func(h): return h.find_children("*", "MeshInstance3D", true, false).all(func(m): return m.material_overlay == pt.hud.heat._warm_mat())), "your own hands are warm (%d)" % hands.size())
	var late := _bring("bear", 20.0, -5.0)
	await pt._wait(0.5)
	pt._check(_warm(late), "so does one that turns up while you look")
	deer.take_hit(9999.0, me.peer_id, false, Vector3.FORWARD)
	await pt._wait(1.0)
	var fresh: float = pt.hud.heat.warmth(deer)
	pt.hud.heat._died[deer.cid] = 300.0
	var old: float = pt.hud.heat.warmth(deer)
	pt.hud.heat._died[deer.cid] = 99999.0
	var cold: float = pt.hud.heat.warmth(deer)
	pt._check(deer.state == Creature.DEAD and fresh > old and old > cold and cold > 0.2, "a body cools, but can still be found (%.2f, %.2f, %.2f)" % [fresh, old, cold])
	await pt._press("night_vision", 0.25)
	await pt._wait(0.4)
	pt._check(not _warm(deer) and _skins(late).all(func(m): return m.material_overlay == null), "with the scopes up nothing is left painted")
	pt._check(_furs(deer).filter(func(m): return m.visible).size() == fur0, "and their fur is back (%d)" % fur0)
	pt._check(deer._glowing and _skins(deer).any(func(m): return m.material_overlay == Creature._glow_mat), "the body has its golden glow again")
	await pt._clear_creatures()


## A whole night's kills lying about: looking them all over takes no time worth speaking of.
func _heap() -> void:
	await _at(23.0)
	me.wear_helmet(true)
	for i in range(100):
		var c := _bring(["deer", "coyote", "dwarf", "bobcat"][i % 4], 6.0 + (i % 10) * 3.0, -15.0 + (i / 10) * 3.0)
		c.take_hit(9999.0, me.peer_id, false, Vector3.FORWARD)
		if i % 10 == 9:
			await pt._wait(0.1)
	await pt._wait(2.0)
	me.thermal = true
	me.set_goggles(true)
	await pt._wait(1.5)
	var h: Node = pt.hud.heat
	var took := 0
	for i in range(60):
		var t0 := Time.get_ticks_usec()
		h._look(maxi(1, ceili(h._all().size() / 12.0)))
		took += Time.get_ticks_usec() - t0
		await pt.get_tree().process_frame
	var lying: Array = game.creatures.values().filter(func(c: Creature) -> bool: return c.state == Creature.DEAD)
	pt._check(lying.size() >= 90 and took / 60000.0 < 2.0, "%d bodies lying about cost %.2f ms a frame to look over" % [lying.size(), took / 60000.0])
	pt._check(lying.filter(func(c: Creature) -> bool: return c.model.is_visible_in_tree() and not _warm(c)).is_empty(), "and every one you can see glows")
	me.set_goggles(false)
	await pt._clear_creatures()


## The light in the woods is as it was before.
func _mend() -> void:
	me.wear_helmet(true)
	for h: float in [12.0, 23.0]:
		await _at(h)
		var was := _light()
		me.thermal = true
		me.set_goggles(true)
		await pt._wait(0.3)
		var then := _light()
		me.set_goggles(false)
		game._update_env(true)
		await pt._wait(0.1)
		pt._check(was != then and _near(was, _light()), "the light at %d:00 is just as before once it's off" % int(h))


func _light() -> Array:
	var w: World = game.world
	return [w.env.ambient_light_energy, w.env.fog_density, w.env.volumetric_fog_density, w.sun.light_energy, w.env.adjustment_saturation, w.env.fog_height_density]


func _near(a: Array, b: Array) -> bool:
	for i in range(a.size()):
		if absf(a[i] - b[i]) > 0.02 * maxf(absf(a[i]), 0.01):
			print("  light ", i, ": ", a[i], " -> ", b[i])
			return false
	return true


func _snap(path: String) -> void:
	for i in range(6):
		await pt.get_tree().process_frame
		RenderingServer.force_draw()      # (also with another window in front)
	me.get_viewport().get_texture().get_image().save_jpg(path, 0.9)


func _pics(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	Profile.give_weapon("rifle")
	me.refresh_loadout()
	me.equip_weapon("rifle")
	var spot := Vector3.ZERO
	var flattest := INF
	for i in range(60):      # level ground, so they're all in the picture
		var p: Vector3 = game.world.random_point(game.world.town_center, 90.0, 160.0)
		var bumps := 0.0
		for j in range(12):
			bumps = maxf(bumps, absf(game.world.ground_y(p + Vector3(cos(j * 0.52), 0, sin(j * 0.52)) * (6.0 + 6.0 * (j % 3))) - p.y))
		if bumps < flattest:
			flattest = bumps
			spot = p
	me.global_position = spot + Vector3.UP * 0.3
	await pt._wait(1.0)
	me.pitch = -0.04
	var all: Array = []
	pt.hud.root.visible = false
	for e: Array in [["deer", 11.0, -4.5], ["bear", 11.0, 1.2], ["wendigo", 12.0, 5.5], ["bigfoot", 15.0, -1.6], ["dwarf", 7.5, -2.2], ["coyote", 16.0, 3.4], ["hidebehind", 10.0, -3.0], ["squirrel", 6.0, -0.5]]:
		all.append(_bring(e[0], e[1], e[2]))
	var dead := _bring("deer", 8.0, 4.0)
	dead.take_hit(9999.0, me.peer_id, false, Vector3.FORWARD)
	await pt._wait(2.0)
	for h: float in [23.0, 12.0]:
		await _at(h)
		await _snap("%s/%d-plain.jpg" % [dir, int(h)])
		me.thermal = true
		me.set_goggles(true)
		await pt._wait(0.6)
		await _snap("%s/%d-thermal.jpg" % [dir, int(h)])
		if h > 20.0:
			me.thermal = false
			me.set_goggles(true)
			await pt._wait(0.6)
			await _snap("%s/%d-night.jpg" % [dir, int(h)])
		me.set_goggles(false)
	await _bush_pic(dir)
	await _cost()
	# how a friend sees it on your head
	var box := Node3D.new()
	game.add_child(box)
	await _at(12.0)
	for i in range(3):
		var rig: Dictionary = Models.you(i, Color(0.3, 0.18, 0.1), Color(0.78, 0.6, 0.48), Color(0.8, 0.3, 0.2))
		box.add_child(rig["root"])
		(rig["head"] as Node3D).get_node("Hat").visible = false
		(rig["head"] as Node3D).add_child(preload("res://scripts/game/gear_models.gd").helmet())
		(rig["root"] as Node3D).position = Vector3(i * 0.75, 0, 0)
		(rig["root"] as Node3D).rotation.y = [-0.35, 0.0, 0.45][i]
	box.global_position = me.global_position + Vector3(0, 40, 0)
	var cam := Camera3D.new()
	box.add_child(cam)
	cam.position = Vector3(0.75, 1.62, -1.5)
	cam.rotation.y = PI
	cam.fov = 50.0
	cam.current = true
	await pt._wait(0.5)
	await _snap(dir + "/helmets.jpg")
	box.queue_free()


## Someone in a thicket: night vision, then the thermal through the leaves.
func _bush_pic(dir: String) -> void:
	await pt._clear_creatures()
	await _at(23.0)
	var w: World = game.world
	var here := Vector2(me.global_position.x, me.global_position.z)
	var best := Vector2.INF
	for k in w.bush_grid:
		for b: Array in w.bush_grid[k]:
			if float(b[1]) > 1.0 and here.distance_to(b[0]) < here.distance_to(best):
				best = b[0]
	var at := Vector3(best.x, w.ground_y(Vector3(best.x, 0, best.y)) + 0.2, best.y)
	var from := Vector3.ZERO
	for i in range(24):      # a clear line to it
		from = at + Vector3(cos(i * 0.262), 0, sin(i * 0.262)) * 9.0
		from.y = w.ground_y(from) + 0.2
		if pt.hud.heat._see(from + Vector3.UP * 1.6, at + Vector3.UP * 0.8):
			break
	me.global_position = from
	var c: Creature = game.spawn_creature("dwarf", at)
	c.frozen = true
	await pt._wait(1.0)
	pt._look_at(at + Vector3.UP * 0.8)
	pt._say("  the thicket: clear line %s" % pt.hud.heat._see(me.camera.global_position, c.global_position + Vector3.UP * 0.8))
	for lens: bool in [false, true]:
		me.thermal = lens
		me.set_goggles(true)
		await pt._wait(0.7)
		await _snap("%s/bush-%s.jpg" % [dir, "thermal" if lens else "night"])


## What it costs with a lot of them about.
func _cost() -> void:
	me.set_goggles(false)
	var kinds := ["deer", "coyote", "dwarf", "bear", "bobcat"]
	for i in range(30):
		_bring(kinds[i % 5], 8.0 + (i % 6) * 4.0, -8.0 + (i / 6) * 4.0)
	await pt._wait(2.0)
	var vs := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for on: bool in [false, true, false, true]:
		me.thermal = true
		me.set_goggles(on)
		await pt._wait(1.0)
		var worst := 0
		var t0 := Time.get_ticks_usec()
		var last := t0
		for i in range(200):
			await pt.get_tree().process_frame
			worst = maxi(worst, Time.get_ticks_usec() - last)
			last = Time.get_ticks_usec()
		pt._say("  30 about, thermal %s: %.1f ms a frame, %.1f at worst" % ["on" if on else "off", (last - t0) / 200000.0, worst / 1000.0])
	DisplayServer.window_set_vsync_mode(vs)
	me.set_goggles(false)
	await pt._clear_creatures()
