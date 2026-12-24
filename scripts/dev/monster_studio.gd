extends Node3D
## Dev scene: puts each monster in a dark studio lit by a flashlight, saves one picture per monster (its face
## close up, its whole body, side on, and 15 m off in the beam) and prints how many triangles and draw calls
## it takes. Much quicker than a whole game when working on bodies. Run windowed:
##   godot --path . res://scenes/monster_studio.tscn -- --out=/some/folder [--only=bigfoot,wendigo]
##     [--pose=1] [--state=chase|stalk|peek|idle] [--fin] (the kill scene, a strip of moments) [--count] (numbers only)

const CELL := Vector2i(800, 600)
const MOTION := preload("res://scripts/game/monster_motion.gd")

var out_dir := ""
var kinds: Array = []
var sub: SubViewport
var cam: Camera3D
var lamp: SpotLight3D


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--only="):
			kinds = Array(a.substr(7).split(","))
	if kinds.is_empty():
		kinds = GameData.CREATURES.keys()
		kinds.append("witch_crone")
	sub = SubViewport.new()
	sub.size = CELL
	sub.own_world_3d = true
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.msaa_3d = Viewport.MSAA_4X
	add_child(sub)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.016, 0.024)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.45, 0.65)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	we.environment = env
	sub.add_child(we)
	Mats.box(sub, Vector3(80, 0.1, 80), Vector3(0, -0.05, 0), Mats.solid(Color(0.13, 0.11, 0.08), 1.0))
	Mats.cyl(sub, 0.32, 0.38, 7.0, Vector3(1.9, 3.5, -1.2), Mats.solid(Color(0.16, 0.12, 0.09), 1.0))
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 0.9)
	moon.light_energy = 0.14
	moon.rotation = Vector3(-0.9, 2.4, 0)
	sub.add_child(moon)
	cam = Camera3D.new()
	cam.fov = 55.0
	sub.add_child(cam)
	lamp = SpotLight3D.new()   # as the player's flashlight, a little below and beside the eye
	lamp.light_color = Color(1.0, 0.94, 0.82)
	lamp.light_energy = 4.5
	lamp.spot_range = 34.0
	lamp.spot_angle = 23.0
	lamp.spot_angle_attenuation = 1.1
	lamp.spot_attenuation = 0.9
	lamp.shadow_enabled = true
	lamp.position = Vector3(0.22, -0.18, 0.0)
	cam.add_child(lamp)
	_run.call_deferred()


func _count(n: Node) -> Array:
	var tris := 0
	var fur := 0
	var draws := 0
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var k := 0
		for s in range(mi.mesh.get_surface_count()):
			var a := mi.mesh.surface_get_arrays(s)
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			k += ((idx as PackedInt32Array).size() if idx != null and (idx as PackedInt32Array).size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		if mi.has_meta("fur"):
			if mi.visibility_range_begin > 0.0:
				continue   # (near and far shells are never drawn together)
			fur += k
		else:
			tris += k
		draws += 1
	return [tris, fur, draws]


func _run() -> void:
	var opts := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=")
			opts[kv[0]] = kv[1] if kv.size() > 1 else ""
	for kind in kinds:
		var rig: Dictionary = Models.creature(str(kind), 1)
		var root: Node3D = rig["root"]
		sub.add_child(root)
		var n := _count(root)
		print("BODY %-14s skin %6d tris, fur %7d tris, %3d draws" % [kind, n[0], n[1], n[2]])
		if opts.has("count") or out_dir == "" or DisplayServer.get_name() == "headless":
			root.free()
			continue
		var h := float((GameData.CREATURES.get(str(kind).replace("witch_crone", "witch"), {}) as Dictionary).get("height", 1.6))
		var pose := int(opts.get("pose", "0"))
		var motion := MOTION.new(rig, str(kind), 1)
		motion.chasing = opts.get("state", "") == "chase"
		motion.stalking = opts.get("state", "") == "stalk"
		motion.tree_lean = float(opts.get("lean", "0"))
		var look := Vector3(0.15, 1.62, 3.0)
		for i in range(90):
			Models.animate_creature(rig, float(opts.get("phase", "0.4")), float(opts.get("speed", "0")), 1.0 + i / 60.0, 0)
			motion.update(1.0 / 60.0, 1.0 + i / 60.0, float(opts.get("speed", "0")), pose if i > 60 or pose != 1 else 0, look)
		if opts.has("hit"):   # so far into its blow
			motion.hit_t = float(opts["hit"])
			for i in range(8):
				motion.hit_t = float(opts["hit"])
				motion.update(0.02, 2.0, 0.0, 1, look)
		if rig.has("eyes"):
			(rig["eyes"] as StandardMaterial3D).emission_energy_multiplier *= float(opts.get("glow", "1.0"))
		if opts.has("jaw"):
			motion.set_gape(float(opts["jaw"]))
		if opts.has("skull") and rig.has("skull"):   # where head shots count, as a see-through ball
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color(0.2, 1.0, 0.3, 0.3)
			gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			(rig["skull"] as MeshInstance3D).material_override = gm
			(rig["skull"] as MeshInstance3D).visible = true
		if opts.has("fin"):
			await _strip(str(kind), h, motion)
			root.queue_free()
			continue
		await get_tree().process_frame
		var hp: Vector3 = (rig["head"] as Node3D).global_position
		var r := clampf(h * 0.42, 0.45, 1.5)
		var sheet := Image.create(CELL.x * 2, CELL.y * 2, false, Image.FORMAT_RGBA8)
		var hq := hp + Vector3(0, -0.02, 0.0 if rig["kind"] != "quad" else 0.12)
		if rig["kind"] == "quad":
			r *= 1.5
		var shots := [
			[hq + Vector3(0.12, 0.02, 1.0).normalized() * (r * 1.25), hq],
			[Vector3(0.7, minf(1.62, h * 0.8 + 0.3), h * 1.35 + 1.0), Vector3(0, h * 0.5, 0)],
			[hq + Vector3(0.9, 0.05, 0.75).normalized() * (r * 1.5), hq],
			[Vector3(0.5, 1.62, 15.0), Vector3(0, h * 0.5, 0)]]
		for i in range(shots.size()):
			cam.fov = 55.0 if i < 3 else 24.0
			cam.look_at_from_position(shots[i][0], shots[i][1])
			lamp.position = Vector3(0.22, -0.18, 0.0) * (0.35 if i == 0 or i == 2 else 1.0)
			sheet.blit_rect(await _grab(), Rect2i(Vector2i.ZERO, CELL), Vector2i((i % 2) * CELL.x, (i / 2) * CELL.y))
		sheet.convert(Image.FORMAT_RGB8)
		sheet.save_jpg("%s/%s.jpg" % [out_dir, kind], 0.88)
		root.queue_free()
	get_tree().quit()


## The kill scene, twelve moments in one picture, with a stand-in for the victim where it holds them.
func _strip(kind: String, h: float, motion: MOTION) -> void:
	var you := Node3D.new()
	var cloth := Mats.solid(Color(0.3, 0.12, 0.1), 0.9)
	var skin := Mats.solid(Color(0.6, 0.45, 0.36), 0.7)
	Mats.box(you, Vector3(0.4, 0.55, 0.24), Vector3(0, 0, 0), cloth)
	Mats.ball(you, 0.12, Vector3(0, 0.44, 0), skin)
	Mats.ball(you, 0.03, Vector3(0, 0.44, 0.12), skin)   # (its nose: which way it faces)
	for sx: float in [-1.0, 1.0]:
		Mats.box(you, Vector3(0.15, 0.8, 0.17), Vector3(sx * 0.1, -0.68, 0), Mats.solid(Color(0.12, 0.14, 0.22), 0.9))
		Mats.box(you, Vector3(0.1, 0.6, 0.12), Vector3(sx * 0.27, -0.05, 0), cloth)
	sub.add_child(you)
	var fill := OmniLight3D.new()
	fill.position = Vector3(2.5, 3.0, 4.0)
	fill.omni_range = 14.0
	fill.light_energy = 2.2
	fill.light_color = Color(0.75, 0.82, 1.0)
	sub.add_child(fill)
	var tall := 4.6 if MOTION.style_of(kind) == "carry" else maxf(h, 1.6)
	cam.fov = 50.0
	cam.look_at_from_position(Vector3(tall * 1.25 + 0.6, tall * 0.55 + 0.3, tall * 0.8 + 0.9), Vector3(0, tall * 0.42, 0.35 + h * 0.15))
	var small := CELL / 2
	var sheet := Image.create(small.x * 4, small.y * 3, false, Image.FORMAT_RGB8)
	var at := [0.25, 0.6, 1.0, 1.5, 1.79, 2.05, 2.25, 2.6, 2.74, 3.15, 3.5, 3.8]
	for i in range(at.size()):
		motion.finisher(at[i])
		you.global_transform = motion.hold(at[i])
		var img := await _grab()
		img.resize(small.x, small.y, Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, small), Vector2i((i % 4) * small.x, (i / 4) * small.y))
	sheet.save_jpg("%s/fin_%s.jpg" % [out_dir, kind], 0.88)
	you.queue_free()
	fill.queue_free()


func _grab() -> Image:
	for i in range(3):
		await RenderingServer.frame_post_draw
	var img := sub.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img
