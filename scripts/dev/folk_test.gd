extends Node3D
## People in motion (scenes/folk_test.tscn): -- --out=FILE --who=sheriff,hank: standing, walking, crouching, face close
## up, talking with the eyes turned.

const FOLK := preload("res://scripts/game/folk.gd")


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.22, 0.24)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.68, 0.78)
	env.environment.ambient_light_energy = 0.4
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment.ssao_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.62, PI + 0.75, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 8.0
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.near = 0.02
	if Settings.has_arg("hold"):   # --hold=rifle,shotgun,...: friends with these in their hands
		await _hold(cam)
		return
	if Settings.has_arg("crowd"):
		await _crowd(cam)
		return
	var tiles: Array[Image] = []
	for who: String in Settings.arg("who", "sheriff").split(","):
		var t0 := Time.get_ticks_usec()
		var r: Dictionary = FOLK.person(who, {"coat": Color(0.42, 0.36, 0.22), "accent": Color(0.85, 0.6, 0.1)})
		add_child(r["root"])
		var life = r["life"]
		life._blink = 99.0
		life._seen = true
		print("%s made in %d us" % [who, Time.get_ticks_usec() - t0])
		var hp: Vector3 = (r["head"] as Node3D).position
		var eye := hp + Vector3(0, 0.1185, -0.0685)
		for shot in range(6):
			match shot:
				0:
					cam.fov = 34.0
					cam.look_at_from_position(Vector3(0.9, eye.y * 0.62, -3.4), Vector3(0, eye.y * 0.53, 0))
				1:
					Models.animate_human(r, 1.2, 4.0, 0.0, 0.0)
					cam.look_at_from_position(Vector3(2.6, eye.y * 0.62, -2.3), Vector3(0, eye.y * 0.53, 0))
				2:
					Models.animate_human(r, 0.0, 0.0, 1.0, 0.0)
				3:
					Models.animate_human(r, 0.0, 0.0, 0.0, 0.0)
					cam.fov = 22.0
					cam.look_at_from_position(eye + Vector3(0.18, 0.0, -0.8), eye + Vector3(0, -0.03, 0.05))
				4:
					life.look_at_pos = eye + Vector3(1.6, 0.1, -2.0)
					life.alive = false
					life._gaze = Vector2.ZERO
					for k in range(40):
						life._life(0.03)
					life.face.set_blend_shape_value(1, 0.6)
					(r["head"] as Node3D).rotation.y = -0.35
				5:
					life.face.set_blend_shape_value(0, 1.0)
					life.face.set_blend_shape_value(1, 0.0)
					life.face.set_blend_shape_value(2, 0.8)
					(r["head"] as Node3D).rotation.y = 0.5
			for k in range(4):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			tiles.append(im)
		(r["root"] as Node3D).queue_free()
		await get_tree().process_frame
	var w := tiles[0].get_width()
	var h := tiles[0].get_height()
	var sheet := Image.create(w * 6, h * int(ceil(tiles.size() / 6.0)), false, Image.FORMAT_RGB8)
	for i in range(tiles.size()):
		sheet.blit_rect(tiles[i], Rect2i(0, 0, w, h), Vector2i((i % 6) * w, (i / 6) * h))
	sheet.save_png(Settings.arg("out"))
	get_tree().quit()


## --crowd: everybody, as the town sees them (Npc), and you four with your scarves; then their faces.
func _crowd(cam: Camera3D) -> void:
	var ids: Array = Npc.LOOKS.keys()
	var all: Array = []
	for i in range(ids.size() + 4):
		var n: Node3D
		if i < ids.size():
			n = Npc.new()
			n.setup(str(ids[i]))
			for l in n.find_children("*", "Label3D", true, false):
				l.visible = false
			for l in n.find_children("*", "OmniLight3D", true, false):
				l.visible = false
			n.set_meta("rig", n.rig)
		else:
			n = Node3D.new()
			var k := i - ids.size()
			var r := Models.you(k, [Color(0.42, 0.36, 0.22), Color(0.3, 0.18, 0.1), Color(0.16, 0.18, 0.15), Color(0.42, 0.36, 0.22)][k], Color.WHITE, GameData.PLAYER_COLORS[k])
			n.add_child(r["root"])
			n.set_meta("rig", r)
		add_child(n)
		n.set_process(false)
		n.get_meta("rig")["life"].always = true
		all.append(n)
	var tiles: Array[Image] = []
	for n: Node3D in all:
		for m: Node3D in all:
			m.visible = m == n
		var r: Dictionary = n.get_meta("rig")
		var eye: Vector3 = (r["head"] as Node3D).position + Vector3(0, 0.1185, -0.0685)
		for shot in range(2):
			cam.fov = 33.0 if shot == 0 else 24.0
			if shot == 0:
				cam.look_at_from_position(Vector3(0.95, eye.y * 0.7, -3.3), Vector3(0, eye.y * 0.54, 0))
			else:
				cam.look_at_from_position(eye + Vector3(0.24, 0.0, -0.95), eye + Vector3(0, 0.0, 0.05))
			for k in range(5):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			tiles.append(im)
	var w := tiles[0].get_width()
	var h := tiles[0].get_height()
	var sheet := Image.create(w * 10, h * int(ceil(tiles.size() / 10.0)), false, Image.FORMAT_RGB8)
	for i in range(tiles.size()):
		sheet.blit_rect(tiles[i], Rect2i(0, 0, w, h), Vector2i((i % 10) * w, (i / 10) * h))
	sheet.save_png(Settings.arg("out"))
	get_tree().quit()


func _hold(cam: Camera3D) -> void:
	var tiles: Array[Image] = []
	var k := 0
	for wid: String in Settings.arg("hold").split(","):
		var n := Node3D.new()
		add_child(n)
		var r := Models.you(k, Color(0.42, 0.36, 0.22), Color.WHITE, GameData.PLAYER_COLORS[k])
		n.add_child(r["root"])
		r["life"].always = true
		var v: Node3D = Models.weapon_view(wid, true, false)["root"]
		n.add_child(v)
		v.position = Player.held_at(wid)
		v.scale = Vector3.ONE * 1.1
		Models.animate_human(r, 0.4, 1.5, 0.0, 0.0)
		await get_tree().process_frame
		Models.human_hold(r, v)
		for shot in range(2):
			cam.fov = 34.0
			cam.look_at_from_position(Vector3(1.1, 1.35, -2.6) if shot == 0 else Vector3(-1.9, 1.5, -1.5), Vector3(0, 1.15, -0.1))
			for f in range(5):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			tiles.append(im)
		n.queue_free()
		await get_tree().process_frame
		k = (k + 1) % 4
	var w := tiles[0].get_width()
	var h := tiles[0].get_height()
	var sheet := Image.create(w * tiles.size() / 2, h * 2, false, Image.FORMAT_RGB8)
	for i in range(tiles.size()):
		sheet.blit_rect(tiles[i], Rect2i(0, 0, w, h), Vector2i((i / 2) * w, (i % 2) * h))
	sheet.save_png(Settings.arg("out"))
	get_tree().quit()
