extends Node3D
## Dev scene: builds a whole valley without the game (no players or monsters) and looks at it.
##   godot --path . res://scenes/world_shots.tscn -- --out=/some/folder [--map=cinder] [--seed=665700]
##       [--only=woods_noon,town] [--quality=0|1|2]
##     saves a picture of each spot in SHOTS and prints its draw calls, triangles and time a frame
##   godot --headless --path . res://scenes/world_shots.tscn -- --dump=/some/file.txt [--map=cinder]
##     writes where everything solid or useful is, to compare two versions: they must match, line for line
## The pictures render into a SubViewport, so they work with the window hidden.

const W := preload("res://scripts/game/world.gd")

# name: [map, where to stand (a location, or [location, dx, dz]), what to look at (the same, or a compass angle),
#        hour, flashlight, pitch, height above the ground]
const SHOTS := {
	"woods_noon": ["hollow", ["cabin_1", 16, 22], 200.0, 12.5, false, 4.0, 1.65],
	"woods_night": ["hollow", ["cabin_1", 16, 22], 200.0, 23.0, true, 1.0, 1.65],
	"woods_dusk": ["hollow", ["hiker_camp", 14, 10], 40.0, 18.9, false, 5.0, 1.65],
	"ground": ["hollow", ["hiker_camp", 14, 10], 130.0, 11.0, false, -38.0, 1.65],
	"ground_night": ["hollow", ["hiker_camp", 14, 10], 130.0, 23.0, true, -30.0, 1.65],
	"valley": ["hollow", ["beacon_0", -7, -9], "town", 15.0, false, 7.0, 3.0],
	"town": ["hollow", "store_street", "gunshop_front", 14.0, false, 0.0, 1.65],
	"town_night": ["hollow", "gunshop_street", "store_front", 22.0, true, 0.0, 1.65],
	"in_bush": ["hollow", "bush", 0.0, 13.0, false, 0.0, 1.1],
	"by_bush": ["hollow", ["bush", 0, 5], "bush", 13.0, false, 0.0, 1.65],
	"by_bush_far": ["hollow", ["bush", 0, 22], "bush", 13.0, false, 0.0, 3.0],
	"in_bush_up": ["hollow", "bush", 140.0, 13.0, false, 0.0, 1.65],
	"in_bush_night": ["hollow", "bush", 0.0, 22.5, true, 0.0, 1.1],
	"town_high": ["hollow", ["town", 6, 30], "town_fire", 10.0, false, 3.0, 9.0],
	"cabin": ["hollow", ["cabin_1", 9, 11], "cabin_1", 16.0, false, 3.0, 1.65],
	"cabin_night": ["hollow", ["cabin_1", 7, 9], "cabin_1", 22.5, true, 2.0, 1.65],
	"station": ["hollow", ["station", 6, 6], "engine_cab", 10.0, false, 2.0, 1.65],
	"mine": ["hollow", ["mine", 0, 14], "mine", 15.0, false, 3.0, 1.65],
	"farm": ["hollow", ["farm", 2, 22], "farmhouse", 16.5, false, -6.0, 7.0],
	"tunnel": ["hollow", ["tunnel", 10, -24], "tunnel", 11.0, false, 3.0, 1.65],
	"inside": ["hollow", "store_inside", "store_wall", 20.0, false, -4.0, 1.65],
	"nell_in": ["hollow", "nell_inside_view", "nell_skin_face", 20.0, false, 0.0, 1.5],
	"nell": ["hollow", "nell_cabin_view", "nell_cabin_face", 17.0, false, 2.0, 1.65],
	"deep": ["hollow", "deep_junction", "deep_gas", 12.0, true, 0.0, 1.65],
	"gap_town": ["cinder", ["company_town", 6, 18], "company_town", 15.0, false, 3.0, 1.65],
	"gap_woods": ["cinder", ["hank_lost", 9, 6], 250.0, 13.0, false, 4.0, 1.65],
	"gap_gorge": ["cinder", "gorge_path_top", "trestle_a", 14.0, false, -6.0, 1.65],
	"gap_trestle": ["cinder", ["trestle_a", -14, 6], "trestle_gap", 16.0, false, 2.0, 1.65],
	"gap_lodge": ["cinder", ["lodge_door", 5, 9], "lodge", 17.0, false, 5.0, 1.65],
	"gap_night": ["cinder", ["hank_lost", 9, 6], 250.0, 23.0, true, 1.0, 1.65],
	"gap_store": ["cinder", ["company_store_front", 8, -9], "company_store", 11.0, false, 3.0, 1.65],
	"ram_tower": ["cinder", "hunt_cabin", "fire_tower_deck", 16.0, false, -3.0, 1.65],
	"ram_foot": ["cinder", ["fire_tower", 7, 7], "fire_tower_deck", 11.0, false, -10.0, 1.65],
	"ram_view": ["cinder", "fire_tower_deck", "company_town", 17.6, false, -3.0, 1.65],
	"ram_cab": ["cinder", "fire_tower_deck", "fire_tower_cab", 15.0, false, -6.0, 1.65],
	"ram_cabin": ["cinder", "hunt_cabin_view", "hunt_cabin_face", 16.5, false, 0.0, 1.65],
	"ram_board": ["cinder", "hunt_cabin_in", "hunt_board", 20.0, false, -6.0, 1.65],
	"ram_sign": ["cinder", "footbridge_a", "ramshorn_sign", 15.0, false, 0.0, 1.65],
	"ram_stand": ["cinder", ["deer_stand_1", 7, -6], "deer_stand_1", 13.0, false, 8.0, 1.65],
	"trail_top": ["cinder", "creek_trail_top", "creek_trail_foot", 14.0, false, 14.0, 1.65],
	"trail_mid": ["cinder", "creek_trail_mid", "creek_trail_foot", 13.0, false, 6.0, 1.65],
	"trail_foot": ["cinder", "creek_trail_foot", "fishing_camp", 15.0, false, -6.0, 1.65],
	"trail_over": ["cinder", "creek_trail_over", "creek_trail_mid", 13.0, false, 0.0, 1.65],
	"home_row": ["cinder", "row_1_view", "row_1", 15.0, false, 0.0, 1.65],
	"home_tour": ["cinder", "tour_cabin_2_view", "tour_cabin_2", 16.0, false, 0.0, 1.65],
	"home_creek": ["cinder", "creek_cabin_1_view", "creek_cabin_1", 11.0, false, 0.0, 1.65],
	"home_farm": ["cinder", "gap_farm_view", "gap_farm", 16.5, false, 0.0, 3.0],
	"town_back": ["cinder", "town_view", "company_store_front", 20.3, false, 2.0, 1.65],
	"town_day": ["cinder", "town_view", "school", 10.0, false, 2.0, 1.65],
	"ballroom": ["cinder", "cave_ballroom", "cave_longhall", 12.0, true, 4.0, 1.65],
	"cave": ["cinder", "cave_entry", "cave_stairs", 12.0, true, 0.0, 1.65],
}

var world
var sub: SubViewport
var cam: Camera3D
var torch: SpotLight3D


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var map := Settings.arg("map", "hollow")
	sub = SubViewport.new()
	sub.size = Vector2i(1600, 900)
	sub.own_world_3d = true
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)
	cam = Camera3D.new()
	cam.fov = 75.0
	cam.far = 900.0
	sub.add_child(cam)
	cam.make_current()
	torch = SpotLight3D.new()   # the player's flashlight (player.gd)
	torch.light_color = Color(1.0, 0.94, 0.82)
	torch.light_energy = 4.5
	torch.spot_range = 34.0
	torch.spot_angle = 23.0
	torch.spot_angle_attenuation = 1.1
	torch.spot_attenuation = 0.9
	torch.light_volumetric_fog_energy = 0.8
	torch.shadow_enabled = Settings.quality >= 1
	torch.position = Vector3(0.18, -0.15, -0.1)
	cam.add_child(torch)
	world = W.new()
	sub.add_child(world)
	var t0 := Time.get_ticks_msec()
	world.build(int(Settings.arg("seed", "665700")), map)
	print("BUILD %s: %d ms" % [map, Time.get_ticks_msec() - t0])
	if Settings.has_arg("dump"):
		await get_tree().physics_frame
		_dump(Settings.arg("dump"))
		get_tree().quit()
		return
	if map == "cinder":
		_more_places()
	if not world.bush_cells.is_empty():
		var c := 0      # the biggest thicket, from the inside
		for i in range(world.bush_cells.size()):
			if float(world.bush_cells[i]["r"]) > float(world.bush_cells[c]["r"]):
				c = i
		world.locations["bush"] = world.bush_cells[c]["pos"]
	if Settings.has_arg("list"):
		for k in world.locations:
			print("LOC ", k, " ", world.locations[k])
	var rid := sub.get_viewport_rid()
	var only := Settings.arg("only", "").split(",", false)
	for n: String in SHOTS:
		var s: Array = SHOTS[n]
		if s[0] != map or (not only.is_empty() and not only.has(n)):
			continue
		await _shot(n, s, rid)
	get_tree().quit()


## Where to stand for a good look at Cinder Gap's newer places. --back: as if its people were home.
func _more_places() -> void:
	var m = world.cinder.more
	var l: Dictionary = world.locations
	l["fire_tower_cab"] = m.tower["cab"]
	l["hunt_cabin_view"] = m.cabin.to_global(Vector3(3.5, 0, m.cabin.d * 0.5 + 9.5))
	l["hunt_cabin_face"] = m.cabin.to_global(Vector3(-0.5, 0, m.cabin.d * 0.5))
	l["hunt_cabin_in"] = m.cabin.to_global(Vector3(-0.4, 0, m.cabin.d * 0.5 - 1.2))
	l["creek_trail_mid"] = m.trail[6]
	var across: Vector3 = (world.terrain.from_uv(-1.0, 0.0) - world.terrain.from_uv(0.0, 0.0)).normalized()
	l["creek_trail_over"] = m.trail[6] + across * 34.0 + Vector3(0, 1.0, 0)
	l["creek_trail_over"].y = world.terrain.sample(l["creek_trail_over"].x, l["creek_trail_over"].z)
	for b in world.buildings:
		for h: Dictionary in m.homes:
			if Vector2(b.global_position.x - h["at"].x, b.global_position.z - h["at"].z).length() < 0.5 and h["key"] != "hunt_cabin":
				var v: Vector3 = b.to_global(Vector3(4.5, 0, b.d * 0.5 + 9.0))
				v.y = world.terrain.sample(v.x, v.z)
				l[h["key"] + "_view"] = v
				l[h["key"]] = b.to_global(Vector3(0, 0, b.d * 0.5))
	var along: Vector3 = (world.terrain.from_uv(0.0, 1.0) - world.terrain.from_uv(0.0, 0.0)).normalized()
	l["town_view"] = l["company_town"] - along * 20.0
	if Settings.has_arg("back"):
		m.light_up()
		m.board.text = "Sheepsquatch   3\nMothman   1\nBigfoot   2\nDeer   11"


## Milliseconds a frame, from frames drawn without showing them, so the screen's own pace doesn't count. The
## best of a few batches is used, so other work on the computer counts less.
func _time() -> float:
	RenderingServer.force_sync()
	var t0 := Time.get_ticks_usec()
	for i in range(10):
		RenderingServer.force_draw(false, 0.016)
	return (Time.get_ticks_usec() - t0) / 10000.0


## Leave a part of the world out (or put it back), to find what costs the time.
func _without(what: String, out: bool) -> void:
	match what:
		"plants", "shadows", "near", "far":
			for c in world.get_children():
				if c is MultiMeshInstance3D:
					if what == "shadows":
						if out:
							c.set_meta("cast", c.cast_shadow)
						c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if out else c.get_meta("cast")
					elif what == "plants" or (what == "far") == (c.visibility_range_begin > 0.0):
						c.visible = not out
		"grass":
			if world.grass:
				world.grass.visible = not out
		"ground":
			var plain := StandardMaterial3D.new()
			plain.albedo_color = Color(0.2, 0.17, 0.13)
			for c: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
				if out:
					var m: Material = c.material_override if c.material_override else (c.mesh.surface_get_material(0) if c.mesh and c.mesh.get_surface_count() > 0 else null)
					if m is ShaderMaterial and m.get_shader_parameter("litter_c") != null:
						c.set_meta("mat", c.material_override)
						c.material_override = plain
				elif c.has_meta("mat"):
					c.material_override = c.get_meta("mat")
					c.remove_meta("mat")
		"buildings":
			for c in world.find_children("Look", "MeshInstance3D", true, false):
				c.visible = not out
		"half":
			sub.size = Vector2i(800, 450) if out else Vector2i(1600, 900)


func _at(w) -> Vector3:
	var p: Vector3
	if w is Array:
		p = world.locations.get(w[0], world.town_center)
		p += Vector3(float(w[1]), 0, float(w[2]))
		p.y = world.terrain.sample(p.x, p.z)
	else:
		p = world.locations.get(w, world.town_center)
	return p


func _shot(n: String, s: Array, rid: RID) -> void:
	var at := _at(s[1])
	if not W.is_deep(at) and absf(at.y - world.terrain.sample(at.x, at.z)) < 2.0:
		at.y = world.terrain.sample(at.x, at.z)
	at.y += float(s[6])
	cam.position = at
	if s[2] is String:
		var to := _at(s[2]) + Vector3(0, 1.4, 0)
		cam.look_at(to, Vector3.UP)
		cam.rotation.x += deg_to_rad(float(s[5]))
	else:
		cam.rotation = Vector3(deg_to_rad(float(s[5])), deg_to_rad(float(s[2])), 0)
	torch.visible = bool(s[4])
	world.dark_k = 1.0 if W.is_deep(at) else 0.0
	world.below = smoothstep(Terrain.CINDER_LIFT, Terrain.CINDER_LIFT - 10.0, at.y) if world.gorge and world.gorge.inside(at.x, at.z) else 0.0
	world.set_time(float(s[3]), 0.0)
	if world.grass:
		world.grass.update_around(at, 400)
	for i in range(40):
		await get_tree().process_frame
	var ms := 1e9
	var parts := Settings.arg("costs", "").split(",", false)      # --costs=plants,ground: what each part costs
	var without := {}
	for batch in range(8):
		await get_tree().process_frame
		ms = minf(ms, _time())
		for w in parts:
			_without(w, true)
			await get_tree().process_frame
			without[w] = minf(without.get(w, 1e9), _time())
			_without(w, false)
	var costs := ""
	for w in parts:
		costs += "  %s %.1f" % [w, ms - float(without[w])]
	if costs:
		print("COST %s:%s" % [n, costs])
	var img := sub.get_texture().get_image()
	img.save_png(Settings.arg("out").path_join(n + ".png"))
	var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var sh := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	var dc := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	var pr := RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
	print("SHOT %s draws %d + %d shadow, tris %dk + %dk shadow, %.1f ms a frame" % [n,
		RenderingServer.viewport_get_render_info(rid, vis, dc), RenderingServer.viewport_get_render_info(rid, sh, dc),
		RenderingServer.viewport_get_render_info(rid, vis, pr) / 1000, RenderingServer.viewport_get_render_info(rid, sh, pr) / 1000,
		ms])


## Every collider, building, spot, location, bush, ladder and NPC, and what the world's random numbers come to.
func _dump(path: String) -> void:
	var out: PackedStringArray = []
	_colliders(world, out)
	for b in world.buildings:
		out.append("building %s %s %s" % [b.kind, b.global_transform, [b.w, b.d, b.h, b.windows]])
	for s in world.spots:
		out.append("spot %d %s %s" % [s["id"], s["kind"], s["pos"]])
	for k in world.locations:
		out.append("loc %s %s" % [k, world.locations[k]])
	for b in world.bush_cells:
		out.append("bush %s %s" % [b["pos"], b["r"]])
	for b in world.beacons:
		out.append("beacon %s" % b["pos"])
	for l in world.ladders:
		out.append("ladder %s" % [l])
	for id in world.npcs:
		out.append("npc %s %s" % [id, world.npcs[id].global_position])
	for h in range(0, world.terrain.heights.size(), 997):
		out.append("h %d %.4f" % [h, world.terrain.heights[h]])
	out.append("rng %d" % world.rng.randi())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(out) + "\n")
	f.close()
	print("DUMP %d lines -> %s" % [out.size(), path])


func _colliders(n: Node, out: PackedStringArray) -> void:
	if n is CollisionShape3D:
		var cs := n as CollisionShape3D
		var sh := cs.shape
		var d := ""
		if sh is BoxShape3D:
			d = str((sh as BoxShape3D).size)
		elif sh is CylinderShape3D:
			d = "%.4f %.4f" % [(sh as CylinderShape3D).radius, (sh as CylinderShape3D).height]
		elif sh is SphereShape3D:
			d = "%.4f" % (sh as SphereShape3D).radius
		elif sh is ConvexPolygonShape3D:
			d = "%d %s" % [(sh as ConvexPolygonShape3D).points.size(), hash((sh as ConvexPolygonShape3D).points)]
		elif sh is ConcavePolygonShape3D:
			d = "%d %s" % [(sh as ConcavePolygonShape3D).get_faces().size(), hash((sh as ConcavePolygonShape3D).get_faces())]
		out.append("col %s %s L%d %s" % [sh.get_class(), d, (n.get_parent() as CollisionObject3D).collision_layer if n.get_parent() is CollisionObject3D else -1, cs.global_transform])
	for c in n.get_children():
		_colliders(c, out)
