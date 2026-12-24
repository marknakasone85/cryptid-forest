extends Node3D
## Photographs people (scenes/people_test.tscn): godot --path . res://scenes/people_test.tscn -- --out=FILE [--only=a,b]

func _ready() -> void:
	var ids: Array = Settings.arg("only", "you,sheriff,mae,hank,silas,jo,nell,danny").split(",")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.22, 0.25)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.65, 0.75)
	env.environment.ambient_light_energy = 0.5
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 2.5, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var tiles: Array[Image] = []
	for id: String in ids:
		var t0 := Time.get_ticks_msec()
		var holder: Node3D
		if id == "you":
			holder = Node3D.new()
			var r := Models.human(Color(0.36, 0.33, 0.24), Color(0.17, 0.2, 0.28), Color(0.78, 0.6, 0.48), Color(0.85, 0.6, 0.1), "beanie")
			Models.animate_human(r, 0.9, 3.5, 0.0, 0.0)
			holder.add_child(r["root"])
		elif id.begins_with("aim_"):   # a friend holding that weapon, as you see them
			holder = Node3D.new()
			var wid := id.trim_prefix("aim_")
			var r := Models.human(Color(0.36, 0.33, 0.24), Color(0.17, 0.2, 0.28), Color(0.78, 0.6, 0.48), Color(0.1, 0.4, 0.8), "beanie")
			Models.animate_human(r, 0.4, 1.5, 0.0, 0.0)
			holder.add_child(r["root"])
			var v: Node3D = Models.weapon_view(wid, true, false)["root"]
			holder.add_child(v)
			v.position = Player.held_at(wid)
			v.scale = Vector3.ONE * 1.1
			holder.set_meta("hold", [r, v])
		else:
			var n := Npc.new()
			n.setup(id)
			holder = n
		add_child(holder)
		holder.set_process(false)
		if holder.has_meta("hold"):
			Models.human_hold(holder.get_meta("hold")[0], holder.get_meta("hold")[1])
		for l in holder.find_children("*", "Label3D", true, false):
			l.visible = false
		var tris := 0
		var parts := holder.find_children("*", "MeshInstance3D", true, false)
		for mi: MeshInstance3D in parts:
			tris += mi.mesh.get_faces().size() / 3
		print("%s: %d ms, %d parts, %d triangles" % [id, Time.get_ticks_msec() - t0, parts.size(), tris])
		var hy := 0.68 if id == "danny" else 1.0
		for shot in [[Vector3(-1.1, 1.35, -2.7), Vector3(0, 0.98, 0), 40.0], [Vector3(-0.28, 1.8, -0.72) * hy, Vector3(0, 1.72, 0) * hy, 32.0]]:
			cam.look_at_from_position(shot[0], shot[1])
			cam.fov = shot[2]
			for k in range(3):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			tiles.append(im)
		remove_child(holder)
		holder.queue_free()
	var w := tiles[0].get_width()
	var h := tiles[0].get_height()
	var sheet := Image.create(w * 4, h * int(ceil(tiles.size() / 4.0)), false, Image.FORMAT_RGB8)
	for i in range(tiles.size()):
		sheet.blit_rect(tiles[i], Rect2i(0, 0, w, h), Vector2i((i % 4) * w, (i / 4) * h))
	sheet.save_png(Settings.arg("out"))
	get_tree().quit()
