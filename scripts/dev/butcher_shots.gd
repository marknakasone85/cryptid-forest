extends Node
## --butcher=deer,bear --butcher-sheet=/path.png: each one is killed in front of you and skinned with a real press of
## E; a row of pictures as the bar fills, and what's left. --butcher=smoke-rifle: the smoke after an aimed shot instead. (--no-blood shows the gentle version.) Prints how long it took.

const AT := [0.0, 0.22, 0.5, 0.8, 2.0]

var game


func _ready() -> void:
	await _wait(float(Settings.arg("butcher-at", "7")))
	var me: Player = game.local_player
	var kinds: PackedStringArray = Settings.arg("butcher").split(",")
	var w := 800
	var h := 450
	var sheet := Image.create(w * AT.size(), h * kinds.size(), false, Image.FORMAT_RGB8)
	game._t_spawn = 99999.0
	var home := me.global_position
	for row in range(kinds.size()):
		for c0 in game.creatures.keys():
			game.remove_creature(c0)
		await _wait(0.2)
		if kinds[row].begins_with("smoke-"):
			await _smoke(me, kinds[row].trim_prefix("smoke-"), sheet, row, w, h)
			continue
		me.global_position = home
		me.velocity = Vector3.ZERO
		var fwd := -me.global_basis.z
		var c: Creature = game.spawn_creature(kinds[row], me.global_position + fwd * float(Settings.arg("butcher-dist", "1.5")) + Vector3.UP * 0.2)
		if c == null:
			print("BUTCHER no ", kinds[row])
			continue
		c.frozen = true
		c.yaw = atan2(fwd.x, fwd.z) + PI * 0.5
		c.rotation.y = c.yaw
		await _wait(0.3)
		c._die(me.peer_id)
		await _wait(2.6)
		me.velocity = Vector3.ZERO
		var to := c.global_position + Vector3.UP * 0.15 - me.eye_pos()
		me.yaw = atan2(-to.x, -to.z)
		me.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await _wait(0.4)
		var t0 := Time.get_ticks_msec()
		for k in range(AT.size()):
			if k == 1:
				t0 = Time.get_ticks_msec()
				Input.action_press("interact")
				get_tree().create_timer(0.1).timeout.connect(func() -> void: Input.action_release("interact"))
			while is_instance_valid(c) and not c.harvested and float(AT[k]) <= 1.0 and me.interact_progress < float(AT[k]):
				if Time.get_ticks_msec() - t0 > 6000:
					break
				await get_tree().process_frame
			if float(AT[k]) > 1.0:
				while is_instance_valid(c) and not c.harvested and Time.get_ticks_msec() - t0 < 8000:
					await get_tree().process_frame
				print("BUTCHER %s: %d strokes, taken after %d ms" % [kinds[row], c.butcher.done if is_instance_valid(c) and c.butcher else 0, Time.get_ticks_msec() - t0])
				await _wait(0.7)
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.resize(w, h, Image.INTERPOLATE_BILINEAR)
			sheet.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(k * w, row * h))
	sheet.save_png(Settings.arg("butcher-sheet"))
	print("BUTCHER sheet saved")
	get_tree().quit()


func _smoke(me: Player, gun: String, sheet: Image, row: int, w: int, h: int) -> void:
	Profile.give_weapon(gun)
	me.refresh_loadout()
	me.equip_weapon(gun)
	await _wait(1.0)
	me.aim_toggled = true
	await _wait(0.8)
	Input.action_press("fire")
	var t0 := Time.get_ticks_msec()
	var k := 0
	for at: int in [30, 100, 200, 330, 600]:
		while Time.get_ticks_msec() - t0 < at:
			await get_tree().process_frame
		Input.action_release("fire")
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.resize(w, h, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(k * w, row * h))
		k += 1


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout
