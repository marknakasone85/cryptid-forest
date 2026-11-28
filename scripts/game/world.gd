class_name World
extends Node3D
## Builds the whole Hollow Creek valley from the campaign seed: terrain, river, forest, the town,
## cabins, Silas's shack, the hikers' camp, signal fires, lighting, fog and sky.

const TOWN_RADIUS := 46.0
const CHUNK := 90.0

var terrain: Terrain
var rng := RandomNumberGenerator.new()
var buildings: Array = []
var beacons: Array = []          # {pos, node, fire, lit}
var locations := {}              # name -> Vector3
var town_center := Vector3.ZERO
var bush_grid := {}              # Vector2i -> Array[[Vector2, radius]]  (radius 0 once burnt)
var bush_cells: Array = []       # fuel for brush fires: {pos, r, chunk, idx, entry}
var bush_mmis := {}              # chunk key -> MultiMeshInstance3D of thickets (to char them)
var spots: Array = []            # interactable world spots {id, kind, pos, node, available}
var npcs := {}                   # npc id -> Npc
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var town_fire: Node3D
var town_spawn := Vector3.ZERO
var _cabin_spots: Array = []
var _pad_list: Array = []        # [Vector3, radius] keep-clear areas


func build(seed_value: int) -> void:
	rng.seed = seed_value
	terrain = Terrain.new(seed_value)
	_plan_layout()
	terrain.compute()
	_ground()
	_water()
	_environment()
	_town()
	_cabins()
	_silas()
	_hiker_camp()
	_beacons()
	_forest()
	_scatter_spots()
	_river_sounds()


# ------------------------------------------------------------ layout
func _uv(u: float, v: float) -> Vector3:
	return terrain.from_uv(u, v)


func _plan_layout() -> void:
	var tv := -150.0
	town_center = _uv(terrain.river_u(tv) + 60.0, tv)
	town_center.y = terrain.add_pad(town_center, TOWN_RADIUS, 16.0)
	locations["town"] = town_center
	_pad_list.append([town_center, TOWN_RADIUS + 4.0])
	var street_u := terrain.river_u(tv) + 60.0
	terrain.add_road(_uv(street_u, tv - 42.0), _uv(street_u, tv + 42.0), 5.0)
	var bv := tv + 28.0
	terrain.add_road(_uv(terrain.river_u(bv) + 60.0, bv), _uv(terrain.river_u(bv) + 9.0, bv), 2.8)
	terrain.add_road(_uv(terrain.river_u(bv) - 9.0, bv), _uv(terrain.river_u(bv) - 26.0, bv + 4.0), 2.2)
	locations["bridge"] = _uv(terrain.river_u(bv), bv)
	var silas := _uv(terrain.river_u(bv + 6.0) - 32.0, bv + 6.0)
	silas.y = terrain.add_pad(silas, 9.0, 8.0)
	locations["silas"] = silas
	_pad_list.append([silas, 11.0])
	var camp := _uv(150.0, 70.0)
	camp.y = terrain.add_pad(camp, 9.0, 8.0)
	locations["hiker_camp"] = camp
	_pad_list.append([camp, 11.0])
	var beacon_uv := [Vector2(172.0, -40.0), Vector2(-166.0, 25.0), Vector2(140.0, 160.0)]
	for i in range(beacon_uv.size()):
		var b := _uv(beacon_uv[i].x, beacon_uv[i].y)
		b.y = terrain.add_pad(b, 5.0, 6.0)
		locations["beacon_%d" % i] = b
		_pad_list.append([b, 7.0])
	var cabin_uv := [Vector2(-62.0, -62.0), Vector2(78.0, -24.0), Vector2(-92.0, 100.0), Vector2(98.0, 118.0),
		Vector2(-48.0, 196.0), Vector2(52.0, 58.0)]
	for i in range(cabin_uv.size()):
		var c := _uv(cabin_uv[i].x, cabin_uv[i].y)
		c.y = terrain.add_pad(c, 8.0, 9.0)
		locations["cabin_%d" % i] = c
		_cabin_spots.append(c)
		_pad_list.append([c, 10.0])


## Gentle enough ground that you can walk up and stand there (no woodpiles on cliffs).
func _standable(x: float, z: float) -> bool:
	for o: Vector2 in [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
		if terrain.normal_at(x + o.x, z + o.y).y < 0.85:
			return false
	return true


func _clear(x: float, z: float, extra: float = 0.0) -> bool:
	var p := Vector2(x, z)
	for pd in _pad_list:
		var c: Vector3 = pd[0]
		if p.distance_to(Vector2(c.x, c.z)) < float(pd[1]) + extra:
			return false
	if terrain.river_dist(x, z) < Terrain.RIVER_W * 1.25 + extra:
		return false
	if terrain.road_mask(x, z) > 0.05:
		return false
	return true


# ------------------------------------------------------------ ground, water, sky
func _ground() -> void:
	var mesh := terrain.build_mesh()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = Terrain.ground_shader()
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	nt.noise = fn
	mat.set_shader_parameter("detail", nt)
	mi.material_override = mat
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = GameData.L_WORLD
	body.collision_mask = 0
	add_child(body)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	# Invisible walls on the map edge (the terrain also climbs steeply there).
	var half := Terrain.SIZE * 0.5 - 8.0
	for k in range(4):
		var wall := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(Terrain.SIZE, 300.0, 2.0) if k < 2 else Vector3(2.0, 300.0, Terrain.SIZE)
		wall.shape = bs
		match k:
			0: wall.position = Vector3(0, 100, -half)
			1: wall.position = Vector3(0, 100, half)
			2: wall.position = Vector3(-half, 100, 0)
			3: wall.position = Vector3(half, 100, 0)
		body.add_child(wall)


func _water() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(Terrain.SIZE, Terrain.SIZE)
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = Terrain.water_shader()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.noise = fn
	var nn := NoiseTexture2D.new()
	nn.seamless = true
	nn.noise = fn
	nn.as_normal_map = true
	nn.bump_strength = 6.0
	mat.set_shader_parameter("ripple", nt)
	mat.set_shader_parameter("ripple_n", nn)
	mi.material_override = mat
	mi.position.y = Terrain.WATER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type sky;
uniform vec3 zenith : source_color = vec3(0.004, 0.006, 0.012);
uniform vec3 horizon : source_color = vec3(0.02, 0.025, 0.035);
uniform float stars = 1.0;
uniform float moon = 1.0;
float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(h, 0.45));
	vec3 cell = floor(EYEDIR * 280.0);
	float s = hash(cell);
	float star = step(0.9965, s) * smoothstep(0.02, 0.3, EYEDIR.y);
	col += vec3(0.9, 0.92, 1.0) * star * stars * (0.55 + 0.45 * sin(TIME * 1.7 + s * 60.0));
	if (LIGHT0_ENABLED) {
		float m = dot(EYEDIR, LIGHT0_DIRECTION);
		col += vec3(0.85, 0.88, 1.0) * smoothstep(0.99935, 0.99965, m) * moon;
		col += vec3(0.08, 0.1, 0.14) * pow(max(m, 0.0), 160.0) * moon;
		col += vec3(1.0, 0.85, 0.6) * smoothstep(0.9993, 0.9997, m) * (1.0 - moon) * 4.0;
	}
	COLOR = col;
}
"""
	sky_mat.shader = sh
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.fog_enabled = true
	env.fog_sky_affect = 0.85
	env.fog_height = 7.0
	env.fog_height_density = 0.05
	env.volumetric_fog_enabled = Settings.volumetric_fog
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_detail_spread = 2.0
	env.ssao_enabled = Settings.quality >= 1
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 75.0
	sun.light_angular_distance = 0.5
	add_child(sun)


## 0 = night, 1 = full day.
static func daylight_at(hour: float) -> float:
	if hour < 5.0 or hour > 20.5:
		return 0.0
	if hour < 7.0:
		return smoothstep(5.0, 7.0, hour)
	if hour <= 18.0:
		return 1.0
	return 1.0 - smoothstep(18.0, 20.5, hour)


func set_time(hour: float, fog_amount: float) -> void:
	var day := daylight_at(hour)
	var dusk := clampf(maxf(1.0 - absf(hour - 19.0) / 1.6, 1.0 - absf(hour - 6.4) / 1.3), 0.0, 1.0)
	if day > 0.02:
		var k := clampf((hour - 5.0) / 15.5, 0.0, 1.0)
		var elev := sin(PI * k) * 62.0 + 4.0
		sun.rotation_degrees = Vector3(-elev, -70.0 + k * 180.0, 0.0)
	else:
		sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	var moon_c := Color(0.5, 0.58, 0.85)
	var sun_c := Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.55, 0.3), dusk)
	sun.light_color = moon_c.lerp(sun_c, day)
	sun.light_energy = lerpf(0.12, 1.25, day) * (1.0 - fog_amount * 0.45)
	sun.shadow_enabled = day > 0.05 or Settings.quality >= 1
	env.ambient_light_color = Color(0.24, 0.29, 0.45).lerp(Color(0.62, 0.64, 0.62), day)
	env.ambient_light_energy = lerpf(0.07, 0.5, day)
	var night_fog := Color(0.012, 0.016, 0.026)
	var day_fog := Color(0.58, 0.63, 0.68).lerp(Color(0.62, 0.42, 0.32), dusk)
	var fog_c := night_fog.lerp(day_fog, day)
	env.fog_light_color = fog_c
	env.fog_density = lerpf(0.017, 0.0035, day) + fog_amount * 0.034
	env.fog_height_density = 0.03 + fog_amount * 0.08
	env.volumetric_fog_enabled = Settings.volumetric_fog
	env.volumetric_fog_density = lerpf(0.028, 0.004, day) + fog_amount * 0.025
	env.volumetric_fog_albedo = fog_c.lightened(0.25)
	var zen := Color(0.004, 0.006, 0.012).lerp(Color(0.22, 0.38, 0.65), day)
	var hor := Color(0.02, 0.025, 0.035).lerp(Color(0.62, 0.68, 0.74).lerp(Color(0.95, 0.5, 0.28), dusk), day)
	hor = hor.lerp(fog_c, fog_amount * 0.7)
	sky_mat.set_shader_parameter("zenith", zen)
	sky_mat.set_shader_parameter("horizon", hor)
	sky_mat.set_shader_parameter("stars", (1.0 - day) * (1.0 - fog_amount))
	sky_mat.set_shader_parameter("moon", 1.0 if day < 0.05 else 0.0)


# ------------------------------------------------------------ town
func _face_yaw(dir: Vector3) -> float:
	return atan2(dir.x, dir.z)


func _add_building(kind: String, pos: Vector3, facing: Vector3, w: float, d: float, h: float, o: Dictionary) -> Building:
	var b := Building.new()
	b.setup(buildings.size(), kind, w, d, h, o)
	add_child(b)
	b.global_position = Vector3(pos.x, terrain.sample(pos.x, pos.z), pos.z)
	b.rotation.y = _face_yaw(facing)
	b.build()
	buildings.append(b)
	return b


func _town() -> void:
	var tv := -150.0
	var su := terrain.river_u(tv) + 60.0
	var along := _uv(0.0, 1.0).normalized()
	var across := _uv(1.0, 0.0).normalized()
	var left := func(v: float) -> Vector3: return _uv(su - 11.5, tv + v)
	var right := func(v: float) -> Vector3: return _uv(su + 11.5, tv + v)
	var mae := _add_building("store", left.call(-20.0), across, 12.0, 9.0, 3.4,
		{"sign": "TOLLIVER'S TRADING POST", "door_x": 0.0, "front_windows": [-3.6, 3.6], "back_windows": [-2.5, 2.5],
		"side_windows": [0.0], "porch": true, "wall": Color(0.4, 0.27, 0.16)})
	var hank := _add_building("gunshop", left.call(2.0), across, 9.0, 8.0, 3.2,
		{"sign": "PRUITT GUNS & TACKLE", "door_x": 0.0, "front_windows": [-2.6, 2.6], "back_windows": [],
		"side_windows": [0.0], "porch": true, "wall": Color(0.3, 0.26, 0.22), "light_color": Color(1.0, 0.85, 0.65)})
	var office := _add_building("office", left.call(22.0), across, 9.0, 7.0, 3.0,
		{"sign": "SHERIFF", "door_x": 0.0, "front_windows": [-2.6, 2.6], "porch": true, "wall": Color(0.42, 0.36, 0.3)})
	var house_a := _add_building("house", right.call(-14.0), -across, 8.0, 7.0, 2.9,
		{"sign": "BOARDING HOUSE", "door_x": -1.8, "front_windows": [1.6], "porch": true, "shadows": true,
		"wall": Color(0.38, 0.3, 0.24)})
	var house_b := _add_building("house", right.call(12.0), -across, 7.5, 6.5, 2.8,
		{"door_x": 1.6, "front_windows": [-1.5], "porch": true, "wall": Color(0.34, 0.25, 0.2)})
	town_spawn = office.to_global(Vector3(0, 0.2, office.d * 0.5 + 4.0))
	town_spawn.y = terrain.sample(town_spawn.x, town_spawn.z) + 0.3
	_spawn_npc("mae", mae.npc_world(), mae.global_rotation.y)
	_spawn_npc("hank", hank.npc_world(), hank.global_rotation.y)
	_spawn_npc("sheriff", office.npc_world(), office.global_rotation.y)
	# street lamps
	for i in range(8):
		var v := -36.0 + i * 10.5
		var p := _uv(su + (6.0 if i % 2 == 0 else -6.0), tv + v)
		p.y = terrain.sample(p.x, p.z)
		_lamp(p)
	# fire barrel in the middle of the street
	var fp := _uv(su + 2.5, tv - 4.0)
	fp.y = terrain.sample(fp.x, fp.z)
	var barrel := Node3D.new()
	add_child(barrel)
	barrel.global_position = fp
	Mats.cyl(barrel, 0.32, 0.32, 0.9, Vector3(0, 0.45, 0), Mats.solid(Color(0.25, 0.12, 0.07), 0.8, 0.6))
	town_fire = Mats.fire(barrel, 0.9, true)
	town_fire.position = Vector3(0, 0.95, 0)
	Sfx.attach_loop("fire", barrel, -8.0, 18.0)
	locations["town_fire"] = fp
	# rusted trucks and a water tower for silhouette
	for k in range(3):
		var tp := _uv(su + (3.5 if k % 2 == 0 else -3.5), tv - 30.0 + k * 24.0)
		tp.y = terrain.sample(tp.x, tp.z)
		var truck := Node3D.new()
		add_child(truck)
		truck.global_position = tp
		truck.rotation.y = _face_yaw(along) + (0.1 if k % 2 == 0 else PI + 0.1)
		var paint := Mats.solid(Color.from_hsv(rng.randf(), 0.35, 0.3), 0.7, 0.3)
		var tb := StaticBody3D.new()
		tb.collision_layer = GameData.L_WORLD
		truck.add_child(tb)
		Mats.box(truck, Vector3(1.9, 0.9, 4.6), Vector3(0, 0.75, 0), paint)
		Mats.box(truck, Vector3(1.8, 0.75, 1.8), Vector3(0, 1.55, 0.6), paint)
		Mats.box(truck, Vector3(1.7, 0.5, 0.05), Vector3(0, 1.6, 1.51), Mats.glass())
		for wx: float in [-0.95, 0.95]:
			for wz: float in [-1.4, 1.5]:
				Mats.cyl(truck, 0.38, 0.38, 0.28, Vector3(wx, 0.38, wz), Mats.solid(Color(0.05, 0.05, 0.05)), Vector3(0, 0, PI * 0.5), 10)
		var tcs := CollisionShape3D.new()
		var tbs := BoxShape3D.new()
		tbs.size = Vector3(1.9, 1.9, 4.6)
		tcs.shape = tbs
		tcs.position = Vector3(0, 0.95, 0)
		tb.add_child(tcs)
	var wt := _uv(su + 24.0, tv + 30.0)
	wt.y = terrain.sample(wt.x, wt.z)
	var tower := Node3D.new()
	add_child(tower)
	tower.global_position = wt
	var iron := Mats.solid(Color(0.22, 0.2, 0.19), 0.8, 0.5)
	for lx: float in [-1.6, 1.6]:
		for lz: float in [-1.6, 1.6]:
			Mats.cyl(tower, 0.12, 0.15, 9.0, Vector3(lx, 4.5, lz), iron)
	Mats.cyl(tower, 2.6, 2.6, 3.6, Vector3(0, 10.8, 0), Mats.wood(Color(0.3, 0.22, 0.16)))
	Mats.cyl(tower, 0.0, 2.9, 1.4, Vector3(0, 13.3, 0), Mats.solid(Color(0.16, 0.12, 0.1)))
	var lbl := Label3D.new()
	lbl.text = "HOLLOW CREEK"
	lbl.font_size = 96
	lbl.pixel_size = 0.012
	lbl.modulate = Color(0.85, 0.8, 0.7)
	lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lbl.position = Vector3(0, 10.8, 0)
	tower.add_child(lbl)
	# footbridge over the river
	var bv := tv + 28.0
	var a := _uv(terrain.river_u(bv) + 10.0, bv)
	var bb := _uv(terrain.river_u(bv) - 10.0, bv)
	a.y = terrain.sample(a.x, a.z)
	bb.y = terrain.sample(bb.x, bb.z)
	var bridge := StaticBody3D.new()
	bridge.collision_layer = GameData.L_WORLD
	add_child(bridge)
	var mid := (a + bb) * 0.5
	mid.y = maxf(a.y, bb.y) - 0.15
	bridge.global_position = mid
	bridge.rotation.y = _face_yaw(bb - a)
	var len := a.distance_to(bb) + 2.0
	Mats.box(bridge, Vector3(2.4, 0.2, len), Vector3.ZERO, Mats.wood(Color(0.33, 0.24, 0.16)))
	for sx: float in [-1.15, 1.15]:
		Mats.box(bridge, Vector3(0.1, 0.9, len), Vector3(sx, 0.5, 0), Mats.wood(Color(0.28, 0.2, 0.14)))
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(2.4, 0.2, len)
	bcs.shape = bbs
	bridge.add_child(bcs)
	for sx: float in [-1.15, 1.15]:
		var rcs := CollisionShape3D.new()
		var rbs := BoxShape3D.new()
		rbs.size = Vector3(0.1, 0.9, len)
		rcs.shape = rbs
		rcs.position = Vector3(sx, 0.5, 0)
		bridge.add_child(rcs)
	# ramps so you can walk up onto the bridge from either bank
	for e: float in [-1.0, 1.0]:
		var ramp := CollisionShape3D.new()
		var rb := BoxShape3D.new()
		rb.size = Vector3(2.4, 0.2, 3.0)
		ramp.shape = rb
		ramp.position = Vector3(0, -0.45, e * (len * 0.5 + 1.2))
		ramp.rotation.x = -e * 0.3
		bridge.add_child(ramp)
		Mats.box(bridge, Vector3(2.4, 0.2, 3.0), ramp.position, Mats.wood(Color(0.33, 0.24, 0.16)), ramp.rotation)


func _lamp(p: Vector3) -> void:
	var lamp := Node3D.new()
	add_child(lamp)
	lamp.global_position = p
	Mats.cyl(lamp, 0.07, 0.1, 5.0, Vector3(0, 2.5, 0), Mats.solid(Color(0.15, 0.15, 0.15), 0.6, 0.7))
	Mats.box(lamp, Vector3(0.9, 0.06, 0.08), Vector3(0.4, 4.9, 0), Mats.solid(Color(0.15, 0.15, 0.15), 0.6, 0.7))
	var bulb := Mats.ball(lamp, 0.16, Vector3(0.8, 4.75, 0), Mats.glow(Color(1.0, 0.78, 0.45), 4.0))
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.74, 0.45)
	l.light_energy = 2.2
	l.omni_range = 15.0
	l.omni_attenuation = 1.3
	l.light_volumetric_fog_energy = 1.2
	l.position = Vector3(0.8, 4.6, 0)
	lamp.add_child(l)
	var sb := StaticBody3D.new()
	sb.collision_layer = GameData.L_WORLD
	lamp.add_child(sb)
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 0.12
	cy.height = 5.0
	cs.shape = cy
	cs.position = Vector3(0, 2.5, 0)
	sb.add_child(cs)


func _spawn_npc(id: String, pos: Vector3, yaw: float) -> void:
	var n := Npc.new()
	add_child(n)
	n.global_position = Vector3(pos.x, terrain.sample(pos.x, pos.z) + 0.02, pos.z)
	n.rotation.y = yaw + PI
	n.setup(id)
	npcs[id] = n


# ------------------------------------------------------------ cabins, Silas, camp, beacons
func _cabins() -> void:
	for i in range(_cabin_spots.size()):
		var c: Vector3 = _cabin_spots[i]
		var to_valley := (town_center - c)
		to_valley.y = 0.0
		var facing := to_valley.normalized().rotated(Vector3.UP, rng.randf_range(-0.8, 0.8))
		_add_building("cabin", c, facing, 7.0, 6.0, 2.8,
			{"door_x": -1.3 if i % 2 == 0 else 1.3, "front_windows": [1.6 if i % 2 == 0 else -1.6],
			"porch": i % 3 != 2, "shadows": true, "wall": Color(0.34, 0.22, 0.14).darkened(rng.randf() * 0.2)})


func _silas() -> void:
	var s: Vector3 = locations["silas"]
	var facing: Vector3 = locations["bridge"] - s
	facing.y = 0.0
	var b := _add_building("shack", s, facing.normalized(), 6.0, 5.0, 2.6,
		{"door_x": 0.0, "front_windows": [1.8], "back_windows": [], "side_windows": [0.0], "porch": true,
		"wall": Color(0.27, 0.2, 0.14), "roof": Color(0.13, 0.11, 0.1), "light_color": Color(1.0, 0.6, 0.3)})
	_spawn_npc("silas", b.npc_world(), b.global_rotation.y)
	# drying rack of pelts
	var rack := Node3D.new()
	add_child(rack)
	rack.global_position = b.to_global(Vector3(-3.8, 0, 2.0))
	for k in range(3):
		Mats.box(rack, Vector3(0.6, 0.9, 0.04), Vector3(k * 0.7, 1.2, 0), Mats.solid(Color(0.45, 0.32, 0.2)))
	Mats.cyl(rack, 0.03, 0.03, 2.3, Vector3(0.7, 1.7, 0), Mats.solid(Color(0.3, 0.2, 0.12)), Vector3(0, 0, PI * 0.5))


func _hiker_camp() -> void:
	var c: Vector3 = locations["hiker_camp"]
	var camp := Node3D.new()
	add_child(camp)
	camp.global_position = Vector3(c.x, terrain.sample(c.x, c.z), c.z)
	camp.rotation.y = rng.randf() * TAU
	var tent := Node3D.new()
	camp.add_child(tent)
	tent.position = Vector3(2.0, 0, 0)
	tent.rotation = Vector3(0, 0.4, 0.12)
	Models.tent(tent)
	for i in range(7):
		var a := TAU * i / 7.0
		Mats.ball(camp, 0.16, Vector3(cos(a) * 0.6, 0.06, sin(a) * 0.6), Mats.solid(Color(0.3, 0.3, 0.28)), Vector3(1, 0.6, 1), 6)
	Mats.box(camp, Vector3(0.4, 0.55, 0.25), Vector3(-1.4, 0.27, 1.1), Mats.solid(Color(0.2, 0.3, 0.45)), Vector3(0, 0.6, 0.3))
	Mats.cyl(camp, 0.05, 0.05, 0.25, Vector3(-0.8, 0.12, -1.3), Mats.solid(Color(0.6, 0.6, 0.6), 0.3, 0.8), Vector3(PI * 0.5, 0.3, 0))
	var claw := Mats.box(camp, Vector3(0.03, 0.02, 1.4), Vector3(2.6, 0.95, 0.6), Mats.solid(Color(0.3, 0.02, 0.02)), Vector3(0, 0.5, 0.4))
	claw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _beacons() -> void:
	for i in range(3):
		var p: Vector3 = locations["beacon_%d" % i]
		var node := Node3D.new()
		add_child(node)
		node.global_position = Vector3(p.x, terrain.sample(p.x, p.z), p.z)
		Models.signal_pile(node)
		var sb := StaticBody3D.new()
		sb.collision_layer = GameData.L_WORLD
		node.add_child(sb)
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.8
		cy.height = 2.4
		cs.shape = cy
		cs.position = Vector3(0, 1.2, 0)
		sb.add_child(cs)
		beacons.append({"pos": node.global_position, "node": node, "fire": null, "lit": false})


func light_beacon(i: int, silent: bool = false) -> void:
	var b: Dictionary = beacons[i]
	if b["lit"]:
		return
	b["lit"] = true
	var node: Node3D = b["node"]
	var f := Mats.fire(node, 2.6, true)
	f.position = Vector3(0, 1.0, 0)
	var l: OmniLight3D = f.get_meta("light")
	l.omni_range = 24.0
	l.light_energy = 3.0
	f.set_meta("base_energy", 3.0)
	b["fire"] = f
	Sfx.attach_loop("fire", node, -2.0, 40.0)
	if not silent:
		Sfx.play_at("ignite", node.global_position, 4.0, 1.0, 120.0)


# ------------------------------------------------------------ forest
func _forest() -> void:
	var chunks := {}
	var tree_body := StaticBody3D.new()
	tree_body.collision_layer = GameData.L_WORLD
	tree_body.collision_mask = 0
	add_child(tree_body)
	var half := Terrain.SIZE * 0.5 - 4.0
	var clearing := FastNoiseLite.new()
	clearing.seed = int(rng.seed % 100000) + 7
	clearing.frequency = 0.012
	var cell := 6.2
	var steps := int(Terrain.SIZE / cell)
	var autumn := [Color(0.16, 0.22, 0.07), Color(0.14, 0.2, 0.06), Color(0.52, 0.42, 0.09),
		Color(0.58, 0.27, 0.06), Color(0.44, 0.1, 0.05), Color(0.3, 0.2, 0.08)]
	var autumn_w := [0.28, 0.17, 0.2, 0.17, 0.12, 0.06]
	for gj in range(steps):
		for gi in range(steps):
			var x := -half + (gi + rng.randf()) * cell
			var z := -half + (gj + rng.randf()) * cell
			var keep := rng.randf()
			if not _clear(x, z, 2.5):
				continue
			var nrm := terrain.normal_at(x, z)
			if nrm.y < 0.6 and keep < 0.7:
				continue
			var density := 0.55 + 0.35 * clearing.get_noise_2d(x, z)
			if keep > density:
				continue
			var y := terrain.sample(x, z) - 0.25
			var key := Vector2i(int(floorf((x + half) / CHUNK)), int(floorf((z + half) / CHUNK)))
			if not chunks.has(key):
				chunks[key] = {"trunk": [], "cone": [], "blob": [], "bush": [], "rock": [], "fern": []}
			var ch: Dictionary = chunks[key]
			var r := rng.randf_range(0.2, 0.4)
			if rng.randf() < 0.5:
				# conifer: hemlock / pine
				var h := rng.randf_range(9.0, 17.0)
				ch["trunk"].append([Transform3D(Basis().scaled(Vector3(r, h * 0.85, r)), Vector3(x, y + h * 0.42, z)),
					Color(0.2, 0.14, 0.1).lightened(rng.randf() * 0.1)])
				var g := Color(rng.randf_range(0.04, 0.07), rng.randf_range(0.11, 0.17), rng.randf_range(0.07, 0.1))
				var size := rng.randf_range(0.8, 1.15)
				for k in range(4):
					var lh := h * 0.34
					var rad := (2.5 - k * 0.5) * size
					var by := y + h * (0.24 + k * 0.18)
					ch["cone"].append([Transform3D(Basis().scaled(Vector3(rad, lh, rad)).rotated(Vector3.UP, rng.randf() * TAU), Vector3(x, by + lh * 0.5, z)), g.lightened(k * 0.03)])
			else:
				# hardwood: oak / maple / tulip poplar in autumn
				var th := rng.randf_range(5.0, 8.5)
				r *= 1.2
				ch["trunk"].append([Transform3D(Basis().scaled(Vector3(r, th, r)), Vector3(x, y + th * 0.5, z)),
					Color(0.24, 0.19, 0.15).lightened(rng.randf() * 0.1)])
				var leaf: Color = autumn[_pick(autumn_w)]
				leaf = leaf.lightened(rng.randf_range(-0.05, 0.08))
				var cr := rng.randf_range(2.3, 3.6)
				for k in range(3):
					var off := Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-0.4, 0.8), rng.randf_range(-1.2, 1.2))
					var s := cr * rng.randf_range(0.7, 1.0)
					ch["blob"].append([Transform3D(Basis().scaled(Vector3(s, s * 0.72, s)), Vector3(x, y + th + 0.8, z) + off), leaf])
			var cs := CollisionShape3D.new()
			var cy := CylinderShape3D.new()
			cy.radius = r
			cy.height = 6.0
			cs.shape = cy
			cs.position = Vector3(x, y + 3.0, z)
			tree_body.add_child(cs)
	# understory: rhododendron / mountain laurel thickets (hiding spots), ferns, rocks, fallen logs
	var bcell := 8.5
	var bsteps := int(Terrain.SIZE / bcell)
	for gj in range(bsteps):
		for gi in range(bsteps):
			var x := -half + (gi + rng.randf()) * bcell
			var z := -half + (gj + rng.randf()) * bcell
			if rng.randf() > 0.34 or not _clear(x, z, 1.0):
				continue
			var key := Vector2i(int(floorf((x + half) / CHUNK)), int(floorf((z + half) / CHUNK)))
			if not chunks.has(key):
				chunks[key] = {"trunk": [], "cone": [], "blob": [], "bush": [], "rock": [], "fern": []}
			var ch: Dictionary = chunks[key]
			var y := terrain.sample(x, z)
			var g := Color(rng.randf_range(0.05, 0.08), rng.randf_range(0.12, 0.17), rng.randf_range(0.06, 0.09))
			var idxs: Array = []
			for k in range(rng.randi_range(2, 4)):
				var off := Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-1.1, 1.1))
				var s := rng.randf_range(0.8, 1.3)
				idxs.append(ch["bush"].size())
				ch["bush"].append([Transform3D(Basis().scaled(Vector3(s, s * 0.75, s)), Vector3(x, y + s * 0.45, z) + off), g])
			var entry := _add_bush(Vector2(x, z), 1.9)
			bush_cells.append({"pos": Vector3(x, y, z), "r": 1.9, "chunk": key, "idx": idxs, "entry": entry})
	for i in range(2200):
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if not _clear(x, z, 0.5):
			continue
		var key := Vector2i(int(floorf((x + half) / CHUNK)), int(floorf((z + half) / CHUNK)))
		if not chunks.has(key):
			chunks[key] = {"trunk": [], "cone": [], "blob": [], "bush": [], "rock": [], "fern": []}
		var y := terrain.sample(x, z)
		var s := rng.randf_range(0.25, 0.5)
		chunks[key]["fern"].append([Transform3D(Basis().scaled(Vector3(s, s * 1.3, s)), Vector3(x, y + s * 0.6, z)),
			Color(rng.randf_range(0.1, 0.18), rng.randf_range(0.2, 0.28), 0.06)])
	for i in range(320):
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if not _clear(x, z, 0.0):
			continue
		var key := Vector2i(int(floorf((x + half) / CHUNK)), int(floorf((z + half) / CHUNK)))
		if not chunks.has(key):
			chunks[key] = {"trunk": [], "cone": [], "blob": [], "bush": [], "rock": [], "fern": []}
		var y := terrain.sample(x, z)
		var s := rng.randf_range(0.4, 1.9)
		var sc := Vector3(s * rng.randf_range(0.8, 1.4), s * rng.randf_range(0.45, 0.8), s)
		chunks[key]["rock"].append([Transform3D(Basis().scaled(sc).rotated(Vector3.UP, rng.randf() * TAU), Vector3(x, y + sc.y * 0.3, z)),
			Color(0.3, 0.29, 0.27).darkened(rng.randf() * 0.3)])
		if s > 1.0:
			var cs := CollisionShape3D.new()
			var sp := SphereShape3D.new()
			sp.radius = s * 0.8
			cs.shape = sp
			cs.position = Vector3(x, y + sc.y * 0.1, z)
			tree_body.add_child(cs)
	for i in range(110):
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if not _clear(x, z, 2.0):
			continue
		var key := Vector2i(int(floorf((x + half) / CHUNK)), int(floorf((z + half) / CHUNK)))
		if not chunks.has(key):
			chunks[key] = {"trunk": [], "cone": [], "blob": [], "bush": [], "rock": [], "fern": []}
		var y := terrain.sample(x, z)
		var len := rng.randf_range(3.0, 6.5)
		var r := rng.randf_range(0.22, 0.38)
		var yaw := rng.randf() * TAU
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)
		chunks[key]["trunk"].append([Transform3D(basis.scaled_local(Vector3(r, len, r)), Vector3(x, y + r * 0.6, z)), Color(0.22, 0.17, 0.12)])
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = r
		cy.height = len
		cs.shape = cy
		cs.transform = Transform3D(basis, Vector3(x, y + r * 0.6, z))
		tree_body.add_child(cs)
	# meshes
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.65
	trunk_mesh.bottom_radius = 1.0
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 7
	trunk_mesh.rings = 1
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.0
	cone_mesh.bottom_radius = 1.0
	cone_mesh.height = 1.0
	cone_mesh.radial_segments = 9
	cone_mesh.rings = 1
	var blob_mesh := SphereMesh.new()
	blob_mesh.radius = 1.0
	blob_mesh.height = 2.0
	blob_mesh.radial_segments = 9
	blob_mesh.rings = 5
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 2.0
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 3
	var fern_mesh := CylinderMesh.new()
	fern_mesh.top_radius = 0.0
	fern_mesh.bottom_radius = 1.0
	fern_mesh.height = 1.0
	fern_mesh.radial_segments = 5
	fern_mesh.rings = 1
	var meshes := {"trunk": trunk_mesh, "cone": cone_mesh, "blob": blob_mesh, "bush": blob_mesh, "rock": rock_mesh, "fern": fern_mesh}
	var shadows := {"trunk": true, "cone": true, "blob": true, "bush": false, "rock": false, "fern": false}
	var ranges := {"trunk": 260.0, "cone": 260.0, "blob": 260.0, "bush": 140.0, "rock": 160.0, "fern": 60.0}
	var leaf_mat := Mats.vcolor(0.85)
	for key in chunks:
		var ch: Dictionary = chunks[key]
		for kind in ch:
			var list: Array = ch[kind]
			if list.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = meshes[kind]
			mm.instance_count = list.size()
			for i in range(list.size()):
				mm.set_instance_transform(i, list[i][0])
				mm.set_instance_color(i, list[i][1])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = leaf_mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows[kind] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = ranges[kind]
			mmi.visibility_range_end_margin = 20.0
			add_child(mmi)
			if kind == "bush":
				bush_mmis[key] = mmi


func _pick(weights: Array) -> int:
	var r := rng.randf()
	for i in range(weights.size()):
		r -= float(weights[i])
		if r <= 0.0:
			return i
	return weights.size() - 1


func _add_bush(p: Vector2, r: float) -> Array:
	var key := Vector2i(int(floorf(p.x / 10.0)), int(floorf(p.y / 10.0)))
	if not bush_grid.has(key):
		bush_grid[key] = []
	var entry := [p, r]
	bush_grid[key].append(entry)
	return entry


## A thicket burned down: it turns to charcoal and can no longer hide anyone.
func char_bush(i: int) -> void:
	var b: Dictionary = bush_cells[i]
	(b["entry"] as Array)[1] = 0.0
	var mmi: MultiMeshInstance3D = bush_mmis.get(b["chunk"])
	if mmi:
		for idx in b["idx"]:
			mmi.multimesh.set_instance_color(int(idx), Color(0.035, 0.03, 0.028))


# ------------------------------------------------------------ interactable spots
func _add_spot(kind: String, pos: Vector3) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = pos
	match kind:
		"wood": Models.woodpile(node)
		"crate", "scrap": Models.crate(node)
		"journal":
			Mats.box(node, Vector3(0.22, 0.04, 0.16), Vector3(0, 0.05, 0), Mats.solid(Color(0.35, 0.22, 0.12)), Vector3(0, 0.4, 0))
			var g := OmniLight3D.new()
			g.light_color = Color(1.0, 0.9, 0.6)
			g.light_energy = 0.6
			g.omni_range = 2.0
			g.position = Vector3(0, 0.3, 0)
			node.add_child(g)
	spots.append({"id": spots.size(), "kind": kind, "pos": pos, "node": node, "available": true})


func set_spot_available(id: int, v: bool) -> void:
	if id < 0 or id >= spots.size():
		return
	var s: Dictionary = spots[id]
	s["available"] = v
	if s["kind"] == "journal" or s["kind"] == "wood" or s["kind"] == "scrap":
		(s["node"] as Node3D).visible = v


func _scatter_spots() -> void:
	var half := Terrain.SIZE * 0.5 - 30.0
	var n := 0
	var tries := 0
	while n < 70 and tries < 2000:
		tries += 1
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		if not _clear(x, z, 1.0) or in_town(Vector3(x, 0, z), 10.0) or not _standable(x, z):
			continue
		_add_spot("wood", Vector3(x, terrain.sample(x, z), z))
		n += 1
	for b in buildings:
		var bl: Building = b
		if bl.has_workbench:
			_add_spot("crate", bl.supply_world())
	for k in range(5):
		var p := town_center + _uv(rng.randf_range(-30.0, 30.0), 0.0) + _uv(0.0, rng.randf_range(-40.0, 40.0)) - _uv(0.0, 0.0)
		p += _uv(26.0 if k % 2 == 0 else -26.0, 0.0) - _uv(0.0, 0.0)
		p.y = terrain.sample(p.x, p.z)
		_add_spot("scrap", p)
	var c: Vector3 = locations["hiker_camp"]
	_add_spot("journal", Vector3(c.x - 0.5, terrain.sample(c.x - 0.5, c.z + 1.6), c.z + 1.6))


func _river_sounds() -> void:
	var v := -260.0
	while v < 260.0:
		var p := terrain.river_point(v)
		if terrain.in_bounds(p.x, p.z, 20.0):
			var node := Node3D.new()
			add_child(node)
			node.global_position = Vector3(p.x, Terrain.WATER + 0.3, p.z)
			Sfx.attach_loop("river", node, -10.0, 32.0)
		v += 45.0


# ------------------------------------------------------------ queries
func in_town(p: Vector3, margin: float = 0.0) -> bool:
	return Vector2(p.x, p.z).distance_to(Vector2(town_center.x, town_center.z)) < TOWN_RADIUS + margin


func building_at(p: Vector3) -> Building:
	for b in buildings:
		var bl: Building = b
		if bl.global_position.distance_squared_to(p) < 120.0 and bl.contains(p):
			return bl
	return null


func in_bush(p: Vector3) -> bool:
	var key := Vector2i(int(floorf(p.x / 10.0)), int(floorf(p.z / 10.0)))
	var p2 := Vector2(p.x, p.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := Vector2i(key.x + dx, key.y + dz)
			if bush_grid.has(k):
				for b in bush_grid[k]:
					if p2.distance_to(b[0]) < float(b[1]):
						return true
	return false


func is_water(p: Vector3) -> bool:
	return terrain.sample(p.x, p.z) < Terrain.WATER - 0.15 and p.y < Terrain.WATER + 0.6


func near_water(p: Vector3) -> bool:
	return terrain.river_dist(p.x, p.z) < Terrain.RIVER_W * 1.0 + 1.0 and p.y < Terrain.WATER + 2.5


## A walkable point between rmin and rmax from `around`, away from town, water and buildings.
func random_point(around: Vector3, rmin: float, rmax: float, avoid_town: bool = true) -> Vector3:
	for i in range(30):
		var a := randf() * TAU
		var r := randf_range(rmin, rmax)
		var x := around.x + cos(a) * r
		var z := around.z + sin(a) * r
		if not terrain.in_bounds(x, z, 30.0):
			continue
		var p := Vector3(x, terrain.sample(x, z), z)
		if p.y < Terrain.WATER + 0.3:
			continue
		if avoid_town and in_town(p, 12.0):
			continue
		if building_at(p + Vector3.UP) != null:
			continue
		return p + Vector3(0, 0.3, 0)
	return Vector3.INF


## If the straight line a->b passes through a building, return a corner to walk around it.
func route_around(a: Vector3, b: Vector3) -> Vector3:
	for bd in buildings:
		var bl: Building = bd
		if bl.global_position.distance_to(a) > 30.0:
			continue
		var la := bl.to_local(a)
		var lb := bl.to_local(b)
		var hx := bl.w * 0.5 + 1.4
		var hz := bl.d * 0.5 + 1.4
		# Test the walls themselves (plus a body width), not the 1.4 m corner margin: the harass spots at
		# the door and windows sit inside that margin, so creatures used to park at a corner instead.
		var fx := bl.w * 0.5 + 0.9
		var fz := bl.d * 0.5 + 0.9
		if not _seg_hits_rect(Vector2(la.x, la.z), Vector2(lb.x, lb.z), fx, fz):
			continue
		var best := Vector3.INF
		var best_cost := INF
		for cx: float in [-hx - 0.5, hx + 0.5]:
			for cz: float in [-hz - 0.5, hz + 0.5]:
				var c2 := Vector2(cx, cz)
				if _seg_hits_rect(Vector2(la.x, la.z), c2, fx, fz):
					continue
				var cost := Vector2(la.x, la.z).distance_to(c2) + c2.distance_to(Vector2(lb.x, lb.z))
				# a corner with the building still between it and the goal (e.g. the one we stand on) is no progress
				if _seg_hits_rect(c2, Vector2(lb.x, lb.z), fx, fz):
					cost += 1000.0
				if cost < best_cost:
					best_cost = cost
					best = bl.to_global(Vector3(cx, 0, cz))
		if best != Vector3.INF:
			return best
	return b


func _seg_hits_rect(a: Vector2, b: Vector2, hx: float, hz: float) -> bool:
	# Liang-Barsky clip of segment against the box [-hx,hx] x [-hz,hz]
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	var p := [-d.x, d.x, -d.y, d.y]
	var q := [a.x + hx, hx - a.x, a.y + hz, hz - a.y]
	for i in range(4):
		var pi: float = p[i]
		var qi: float = q[i]
		if absf(pi) < 0.00001:
			if qi < 0.0:
				return false
		else:
			var r := qi / pi
			if pi < 0.0:
				t0 = maxf(t0, r)
			else:
				t1 = minf(t1, r)
			if t0 > t1:
				return false
	return true
