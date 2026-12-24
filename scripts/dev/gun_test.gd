extends Node3D
## Dev scene: photographs every weapon as you hold it (and from the side), at rest or part-way through a shot, a
## reload or a draw, onto one contact sheet, then quits. Run windowed:
##   godot --path . res://scenes/gun_test.tscn -- --out=/some/folder [--only=rifle,bow] [--state=rel:0.5] [--ads]
## Headless it only builds them all and plays every movement through (errors show in the log).

const G := preload("res://scripts/game/gun_models.gd")
const CELL := Vector2i(800, 500)
var ids: Array = []
var out_dir := ""
var state := {}
var ads := false
var tag := "guns"


func _ready() -> void:
	ids = G.IDS.duplicate()
	ids.append("searchlight")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--only="):
			ids = Array(a.substr(7).split(","))
		elif a.begins_with("--state="):
			for kv in a.substr(8).split(","):
				state[kv.get_slice(":", 0)] = float(kv.get_slice(":", 1))
		elif a.begins_with("--tag="):
			tag = a.substr(6)
		elif a == "--ads":
			ads = true
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	for id: String in ids:
		var t1 := Time.get_ticks_msec()
		var v: Dictionary = Models.weapon_view(id)
		var tris := 0
		for n in (v["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
			tris += int((n as MeshInstance3D).mesh.get_faces().size() / 3.0)
		print("GUN %s: %d parts, %d triangles, %d ms" % [id, (v["root"] as Node3D).find_children("*", "MeshInstance3D", true, false).size(), tris, Time.get_ticks_msec() - t1])
		if G.has(id):
			for k in range(21):
				for key: String in ["cyc", "rel", "draw", "since"]:
					G.animate(id, v, {key: k / 20.0, "mag": 1, "shots": k})
		(v["root"] as Node3D).free()
	print("GUN TEST built and played all in %d ms" % (Time.get_ticks_msec() - t0))
	if out_dir == "" or DisplayServer.get_name() == "headless":
		get_tree().quit()
		return
	var sheet := Image.create(CELL.x * 2, CELL.y * ids.size(), false, Image.FORMAT_RGB8)
	for i in range(ids.size()):
		for side in range(2):
			var img: Image = await _photo(ids[i], side == 1)
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * side, CELL.y * i))
	sheet.save_png(out_dir.path_join(tag + ".png"))
	print("SHOT ", out_dir.path_join(tag + ".png"))
	get_tree().quit()


func _photo(id: String, side: bool) -> Image:
	var sv := SubViewport.new()
	sv.size = CELL
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var pm := ProceduralSkyMaterial.new()
	pm.sky_top_color = Color(0.2, 0.26, 0.36)
	pm.sky_horizon_color = Color(0.45, 0.46, 0.46)
	pm.ground_bottom_color = Color(0.08, 0.07, 0.06)
	pm.ground_horizon_color = Color(0.3, 0.29, 0.27)
	sky.sky_material = pm
	env.sky = sky
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 38, 0)
	sun.light_energy = 1.3
	sun.light_color = Color(1.0, 0.94, 0.85)
	sv.add_child(sun)
	var cam := Camera3D.new()
	cam.near = 0.02
	sv.add_child(cam)
	var v: Dictionary = Models.weapon_view(id)
	var root: Node3D = v["root"]
	sv.add_child(root)
	var lean := [Vector3.ZERO, Vector3.ZERO]
	if G.has(id):
		var st := {"mag": 1}
		st.merge(state, true)
		lean = G.animate(id, v, st)
	if side:
		cam.fov = 40.0
		var c := Vector3(0, 0.0, -0.18)
		var d := 1.25
		match id:
			"revolver", "derringer", "knife", "searchlight": c = Vector3(0, -0.02, -0.02); d = 0.62
			"hatchet", "torch", "pick": c = Vector3(0, 0.08, 0); d = 0.95
			"bow", "spear": d = 1.7
		cam.look_at_from_position(c + Vector3(-0.75, 0.25, -0.25).normalized() * d, c, Vector3.UP)
	else:
		cam.fov = 75.0
		root.position = Player.view_pos(id, ads, float(v["sight_y"])) + lean[0]
		root.rotation = Player.view_rot(id, ads) + lean[1]
		var hr: Node = root.find_child("HandR", true, false)
		if ads and id in Player.LONG_GUNS and hr:   # (as in the game)
			(hr as Node3D).visible = false
	for i in range(6):
		await get_tree().process_frame
	RenderingServer.force_draw(false, 1.0 / 60.0)
	var img := sv.get_texture().get_image()
	sv.queue_free()
	return img
