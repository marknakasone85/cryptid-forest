extends Node3D
## Dev scene: builds every Props builder on a flat field, then saves screenshots from several cameras
## (day, dusk and night) and quits. Run windowed:
##   godot --path . res://scenes/props_test.tscn -- --out=/some/scratch/folder
## Headless it only builds everything, exercises the helpers for a moment and quits.

const RAIL_Y := 0.45
const P := preload("res://scripts/game/props.gd")

var out_dir := ""
var only := ""
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var cam: Camera3D
var sub: SubViewport   # shots render here, so they work even if the game window is hidden or occluded
var loco: Dictionary
var tender_info: Dictionary
var coach: Dictionary
var flat: Dictionary
var ufo_info: Dictionary
var heli: Dictionary
var cars: Array = []
var car_nodes: Array = []
var fails := 0
var t := 0.0
var dist := 0.0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7)
	_world()
	_build()
	_run.call_deferred()


func _process(delta: float) -> void:
	t += delta
	if not ufo_info.is_empty():
		P.animate_ufo(ufo_info, t)
	if not heli.is_empty():
		Mats.flicker(heli["fire"], t)


func _world() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.fog_enabled = true
	env.fog_sky_affect = 0.6
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	ground.material_override = Mats.solid(Color(0.16, 0.15, 0.11), 1.0)
	add_child(ground)
	sub = SubViewport.new()
	sub.size = Vector2i(1600, 900)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.msaa_3d = Viewport.MSAA_2X
	add_child(sub)
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 600.0
	sub.add_child(cam)
	var view := Camera3D.new()   # the window shows the same view
	view.far = 600.0
	add_child(view)
	view.make_current()
	cam.set_meta("mirror", view)
	_time("day")


func _time(which: String) -> void:
	match which:
		"day":
			sun.rotation_degrees = Vector3(-38.0, -35.0, 0.0)
			sun.light_color = Color(1.0, 0.95, 0.86)
			sun.light_energy = 1.15
			sky_mat.sky_top_color = Color(0.32, 0.42, 0.58)
			sky_mat.sky_horizon_color = Color(0.62, 0.66, 0.7)
			sky_mat.ground_horizon_color = Color(0.4, 0.42, 0.42)
			env.ambient_light_color = Color(0.62, 0.64, 0.62)
			env.ambient_light_energy = 0.5
			env.fog_light_color = Color(0.58, 0.63, 0.68)
			env.fog_density = 0.004
		"dusk":
			sun.rotation_degrees = Vector3(-7.0, -110.0, 0.0)
			sun.light_color = Color(1.0, 0.55, 0.3)
			sun.light_energy = 0.7
			sky_mat.sky_top_color = Color(0.12, 0.13, 0.22)
			sky_mat.sky_horizon_color = Color(0.75, 0.42, 0.26)
			sky_mat.ground_horizon_color = Color(0.25, 0.18, 0.15)
			env.ambient_light_color = Color(0.45, 0.38, 0.4)
			env.ambient_light_energy = 0.25
			env.fog_light_color = Color(0.5, 0.36, 0.3)
			env.fog_density = 0.008
		"night":
			sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
			sun.light_color = Color(0.5, 0.58, 0.85)
			sun.light_energy = 0.12
			sky_mat.sky_top_color = Color(0.004, 0.006, 0.012)
			sky_mat.sky_horizon_color = Color(0.02, 0.025, 0.035)
			sky_mat.ground_horizon_color = Color(0.01, 0.01, 0.015)
			env.ambient_light_color = Color(0.24, 0.29, 0.45)
			env.ambient_light_energy = 0.07
			env.fog_light_color = Color(0.012, 0.016, 0.026)
			env.fog_density = 0.015


func _place(n: String, pos: Vector3, yaw: float = 0.0) -> Node3D:
	var nd := Node3D.new()
	nd.name = n
	nd.position = pos
	nd.rotation.y = yaw
	add_child(nd)
	return nd


func _build() -> void:
	# track: straight under the train, then curving and climbing gently beyond the flatcar, and into the tunnel
	var pts := PackedVector3Array()
	var z := 50.0
	while z >= -75.0:
		var x := 0.0
		var y := RAIL_Y
		if z > 24.0:
			x = 0.006 * (z - 24.0) * (z - 24.0)
			y += 0.025 * (z - 24.0)
		pts.append(Vector3(x, y, z))
		z -= 5.0
	P.rails(self, pts)
	# the train, coupled front (-Z) to back
	var zc := -14.0
	var loco_node := _place("Loco", Vector3(0, RAIL_Y, zc))
	loco = P.locomotive(loco_node)
	car_nodes = [loco_node]
	var prev: float = loco["length"]
	var builders: Array = [P.tender, P.passenger_car, P.flatcar]
	var names: Array[String] = ["Tender", "Coach", "Flatcar"]
	cars = [loco]
	for i in range(3):
		var node := Node3D.new()
		node.name = names[i]
		add_child(node)
		var info: Dictionary = (builders[i] as Callable).call(node)
		var l: float = info["length"]
		zc += (prev + l) * 0.5
		node.position = Vector3(0, RAIL_Y, zc)
		car_nodes.append(node)
		prev = l
		cars.append(info)
	tender_info = cars[1]
	coach = cars[2]
	flat = cars[3]
	P.station_platform(_place("Platform", Vector3(-3.55, 0, 5.0)), 18.0)
	P.water_tower(_place("Tower", Vector3(-5.2, 0, -7.9)))
	P.tunnel_portal(_place("Tunnel", Vector3(0, 0, -50.0)))
	P.mine_portal(_place("Mine", Vector3(-26, 0, -42)))
	P.offering_stone(_place("Offering", Vector3(-26, 0, -42) + Vector3(-1.1, 0, 1.4)))
	P.coal_tipple(_place("Tipple", Vector3(24, 0, -36)))
	heli = P.heli_wreck(_place("Heli", Vector3(22, 0, -8)))
	var hc: Vector3 = heli["case"]
	P.map_case(_place("MapCase", Vector3(22, 0, -8) + hc, 0.4))
	ufo_info = P.ufo(_place("UFO", Vector3(-34, 15, 24)))
	var row: Array[Callable] = [P.coal_heap, P.toolbox, P.map_case, P.offering_stone, P.brass_valve]
	for i in range(row.size()):
		row[i].call(_place("Small%d" % i, Vector3(6.0 + i * 1.6, 0, 6.0)))
	# exercise the runtime helpers
	P.set_tender_fill(tender_info, 0.7, 0.8)
	P.spin_wheels(loco, 1.3)
	P.set_solid(self, false)
	P.set_solid(self, true)
	P.add_solid(self, Vector3(1, 1, 1), Vector3(0, -5, 0))


func _shot(n: String, pos: Vector3, look: Vector3, fov: float = 62.0) -> void:
	if only != "" and not n.begins_with(only):
		return
	cam.position = pos
	cam.fov = fov
	cam.look_at(look, Vector3.UP)
	var view: Camera3D = cam.get_meta("mirror")
	view.global_transform = cam.global_transform
	view.fov = fov
	for i in range(24):
		await get_tree().process_frame
	RenderingServer.force_draw(false, 1.0 / 60.0)
	RenderingServer.force_draw(false, 1.0 / 60.0)
	var img := sub.get_texture().get_image()
	var path := out_dir.path_join(n + ".png")
	img.save_png(path)
	print("SHOT ", path)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, GameData.L_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q)


## Casts a ray and checks where (or whether) it hits. `axis` 0/1/2 picks x/y/z of the hit; `want` NAN = expect no hit.
func _check(label: String, from: Vector3, to: Vector3, axis: int, want: float) -> void:
	var hit := _ray(from, to)
	var ok := false
	var got := "none"
	if hit.is_empty():
		ok = is_nan(want)
	else:
		var p: Vector3 = hit["position"]
		got = str(snappedf(p[axis], 0.01))
		ok = not is_nan(want) and absf(p[axis] - want) < 0.08
	if not ok:
		fails += 1
	print("CHECK %s %s (got %s, want %s)" % ["ok  " if ok else "FAIL", label, got, "none" if is_nan(want) else str(want)])


func _checks() -> void:
	for i in range(3):
		await get_tree().physics_frame
	var zl: float = (car_nodes[0] as Node3D).position.z
	var zt: float = (car_nodes[1] as Node3D).position.z
	var zp: float = (car_nodes[2] as Node3D).position.z
	var zf: float = (car_nodes[3] as Node3D).position.z
	_check("loco cab floor", Vector3(0, RAIL_Y + 2.5, zl + 3.45), Vector3(0, -1, zl + 3.45), 1, RAIL_Y + 1.3)
	_check("tender bunker floor", Vector3(0, RAIL_Y + 2.5, zt - 1.15), Vector3(0, -1, zt - 1.15), 1, RAIL_Y + 1.3)
	_check("coach roof", Vector3(0, 12, zp), Vector3(0, -1, zp), 1, RAIL_Y + 3.85)
	_check("coach end platform", Vector3(0, RAIL_Y + 2.5, zp + 6.1), Vector3(0, -1, zp + 6.1), 1, RAIL_Y + 1.15)
	_check("flatcar deck", Vector3(0, 8, zf), Vector3(0, -1, zf), 1, RAIL_Y + 1.25)
	_check("flatcar side board", Vector3(0, RAIL_Y + 1.5, zf), Vector3(3, RAIL_Y + 1.5, zf), 0, 1.23)
	_check("platform top", Vector3(-3.55, 5, 5), Vector3(-3.55, -1, 5), 1, 0.9)
	_check("tower leg", Vector3(-5.2 - 2.3 + 3.0, 0.5, -7.9 - 2.3), Vector3(-5.2 - 2.3 - 3.0, 0.5, -7.9 - 2.3), 0, -5.2 - 2.3 + 0.17)
	_check("tunnel mouth is open", Vector3(0, 2, -45), Vector3(0, 2, -75), 2, NAN)
	_check("tunnel facade is solid", Vector3(4.5, 2, -45), Vector3(4.5, 2, -60), 2, -50.0)
	_check("tunnel far end", Vector3(0, 2, -60), Vector3(0, 2, -90), 2, -81.4)
	_check("mine wall", Vector3(-26, 1.2, -45), Vector3(-30, 1.2, -45), 0, -26 - 1.28)
	_check("mine back", Vector3(-26, 1.2, -40), Vector3(-26, 1.2, -55), 2, -42 - 7.8)
	_check("mine roof", Vector3(-26, 1.2, -45), Vector3(-26, 6, -45), 1, 2.7)
	_check("heli body", Vector3(22 - 6, 0.6, -8.4), Vector3(22 + 2, 0.6, -8.4), 0, 19.83)
	P.set_solid(car_nodes[3], false)
	await get_tree().physics_frame
	_check("flatcar ghost while moving", Vector3(0, 8, zf), Vector3(0, -1, zf), 1, NAN)
	P.set_solid(car_nodes[3], true)
	await get_tree().physics_frame
	_check("flatcar solid again", Vector3(0, 8, zf), Vector3(0, -1, zf), 1, RAIL_Y + 1.25)
	print("CHECKS DONE, failures: ", fails)
	for n: Node in get_children():
		var c := _count(n)
		if c.x + c.y + c.z > 0:
			print("COST %-10s meshes=%d multimeshes=%d lights=%d" % [n.name, c.x, c.y, c.z])


## (MeshInstance3D + Label3D, MultiMeshInstance3D, lights) under a node: a rough draw-call budget.
func _count(n: Node) -> Vector3i:
	var c := Vector3i.ZERO
	if n is MeshInstance3D or n is Label3D:
		c.x += 1
	elif n is MultiMeshInstance3D:
		c.y += 1
	elif n is Light3D:
		c.z += 1
	for k in n.get_children():
		c += _count(k)
	return c


func _run() -> void:
	var headless := DisplayServer.get_name() == "headless"
	await _checks()
	P.set_smoke(loco, true)
	if headless or out_dir == "":
		for i in range(90):
			dist += 0.1
			P.spin_wheels(loco, dist)
			P.set_tender_fill(tender_info, fmod(dist, 1.0), 1.0 - fmod(dist, 1.0))
			await get_tree().process_frame
		P.set_car_lights(coach, false)
		print("PROPS_TEST OK (no screenshots: headless or no --out)")
		get_tree().quit()
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	# let the smoke build up
	for i in range(90):
		await get_tree().process_frame
	_time("day")
	await _shot("01_overview", Vector3(38, 26, 30), Vector3(0, 0, -16))
	await _shot("02_train_side", Vector3(17, 3.5, -3), Vector3(0, 2, -3), 70.0)
	await _shot("03_loco_front", Vector3(5.5, 2.6, -26), Vector3(0, 2.2, -16))
	await _shot("04_loco_side", Vector3(9, 2.2, -13.5), Vector3(0, 2.0, -13.5))
	await _shot("05_cab", Vector3(3.6, 3.4, -5.0), Vector3(0, 2.0, -10.6))
	await _shot("06_tender_fill", Vector3(2.5, 6.0, -3.5), Vector3(0, 2.5, -7.5))
	await _shot("07_coach", Vector3(6, 2.4, 6), Vector3(0, 2.2, 1.5))
	await _shot("08_flatcar", Vector3(4, 5.5, 25), Vector3(0, 1.5, 15))
	await _shot("09_rear", Vector3(-7, 4.0, 32), Vector3(0, 1.5, 12))
	await _shot("10_tower_platform", Vector3(-15, 5, 4), Vector3(-4, 3.5, -4))
	await _shot("11_tunnel", Vector3(9, 4, -27), Vector3(0, 5, -50))
	await _shot("12_tunnel_side", Vector3(-22, 14, -38), Vector3(0, 5, -55))
	await _shot("13_mine", Vector3(-21, 3, -31), Vector3(-26, 1.6, -42))
	await _shot("14_mine_inside", Vector3(-26, 1.6, -42.6), Vector3(-26, 1.0, -49.5))
	await _shot("15_heli", Vector3(31, 5, 2), Vector3(21, 0.5, -7))
	await _shot("15b_heli_close", Vector3(17.5, 2.6, -14.0), Vector3(22, 0.7, -8))
	await _shot("16_tipple", Vector3(36, 6, -24), Vector3(24, 3, -36))
	await _shot("17_small_props", Vector3(9.3, 1.4, 9.0), Vector3(9.3, 0.15, 6.0))
	await _shot("18_ufo", Vector3(-14, 3, 40), Vector3(-34, 8, 24))
	_time("dusk")
	await _shot("19_dusk_station", Vector3(-11, 3, 20), Vector3(-2, 1.5, 3))
	_time("night")
	(loco["headlight"] as Node3D).visible = true
	await _shot("20_night_train", Vector3(14, 3, 6), Vector3(0, 2, -4))
	await _shot("21_night_front", Vector3(8, 2.5, -30), Vector3(0, 2, -16))
	await _shot("22_night_wide", Vector3(22, 12, 40), Vector3(-8, 3, -6))
	await _shot("23_night_mine", Vector3(-22, 2.5, -33), Vector3(-26, 1.5, -42))
	print("PROPS_TEST DONE")
	get_tree().quit()
