class_name Mats
extends RefCounted
## Shared materials and little visual effects (fire, sparks, tracers), built in code.

static var _cache := {}


static func solid(c: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var key := "s%s_%.2f_%.2f" % [c.to_html(), rough, metal]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	_cache[key] = m
	return m


static func glow(c: Color, energy: float = 2.0) -> StandardMaterial3D:
	var key := "g%s_%.2f" % [c.to_html(), energy]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	_cache[key] = m
	return m


static func unique_glow(c: Color, energy: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func vcolor(rough: float = 0.92) -> StandardMaterial3D:
	var key := "vc%.2f" % rough
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	_cache[key] = m
	return m


## Leaves, pine boughs, bushes and ferns: the instance colour, swaying gently in the wind. Each tree has
## its own rhythm (from where it stands) and the tops move more than the bottoms. `sway` is in the mesh's
## own units, so bigger trees sway further.
static func foliage(sway: float, rough: float = 0.85) -> ShaderMaterial:
	var key := "fol%.3f" % sway
	if _cache.has(key):
		return _cache[key]
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float sway = 0.02;
uniform float rough = 0.85;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float ph = o.x * 0.37 + o.z * 0.23;
	float h = clamp(VERTEX.y + 0.5, 0.0, 2.0);
	float gust = 0.7 + 0.3 * sin(TIME * 0.31 + o.x * 0.01);
	VERTEX.x += (sin(TIME * 1.3 + ph) * 0.6 + sin(TIME * 2.9 + ph * 1.7) * 0.2) * sway * h * gust;
	VERTEX.z += cos(TIME * 1.1 + ph * 1.3) * 0.45 * sway * h * gust;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = rough;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("rough", rough)
	_cache[key] = m
	return m


static func glass() -> StandardMaterial3D:
	if _cache.has("glass"):
		return _cache["glass"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.65, 0.7, 0.18)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.metallic = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache["glass"] = m
	return m


## Plank / log texture, applied triplanar so any box looks like a timber wall.
static func wood(tint: Color = Color(0.36, 0.24, 0.15)) -> StandardMaterial3D:
	var key := "wood%s" % tint.to_html()
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in range(64):
		var plank := y % 16
		for x in range(64):
			var n := randf() * 0.12 + 0.06 * sin(float(x) * 0.35 + float(y / 16) * 2.0)
			var v := 0.85 + n
			if plank < 1 or plank > 14:
				v = 0.35
			img.set_pixel(x, y, Color(tint.r * v, tint.g * v, tint.b * v))
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	m.roughness = 0.95
	_cache[key] = m
	return m


static func radial_texture() -> Texture2D:
	if _cache.has("radial"):
		return _cache["radial"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_cache["radial"] = t
	return t


static func particle_mat(additive: bool) -> StandardMaterial3D:
	var key := "pm%s" % str(additive)
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = radial_texture()
	_cache[key] = m
	return m


static func box(parent: Node, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func cyl(parent: Node, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, seg: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func ball(parent: Node, r: float, pos: Vector3, mat: Material, scale: Vector3 = Vector3.ONE, seg: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = seg
	sm.rings = maxi(4, seg / 2)
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale
	parent.add_child(mi)
	return mi


static func capsule(parent: Node, r: float, h: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(h, r * 2.0)
	cm.radial_segments = 10
	cm.rings = 4
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## A campfire / torch / beacon flame with embers and a flickering light.
static func fire(parent: Node3D, s: float = 1.0, with_light: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "Fire"
	parent.add_child(root)
	var p := CPUParticles3D.new()
	p.amount = int(28 * clampf(s, 0.5, 3.0))
	p.lifetime = 0.8
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55) * s
	q.material = particle_mat(true)
	p.mesh = q
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25 * s
	p.direction = Vector3.UP
	p.spread = 14.0
	p.gravity = Vector3(0, 2.2 * s, 0)
	p.initial_velocity_min = 0.4 * s
	p.initial_velocity_max = 1.2 * s
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0.15))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.45, 1.0))
	g.add_point(0.4, Color(1.0, 0.42, 0.08, 0.85))
	g.set_color(g.get_point_count() - 1, Color(0.25, 0.04, 0.0, 0.0))
	p.color_ramp = g
	root.add_child(p)
	var e := CPUParticles3D.new()
	e.amount = int(10 * clampf(s, 0.5, 3.0))
	e.lifetime = 2.2
	var eq := QuadMesh.new()
	eq.size = Vector2(0.06, 0.06) * s
	eq.material = particle_mat(true)
	e.mesh = eq
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 0.3 * s
	e.direction = Vector3.UP
	e.spread = 30.0
	e.gravity = Vector3(0.3, 1.0, 0)
	e.initial_velocity_min = 0.8
	e.initial_velocity_max = 2.0
	e.color = Color(1.0, 0.6, 0.2)
	root.add_child(e)
	if with_light:
		var l := OmniLight3D.new()
		l.name = "Light"
		l.light_color = Color(1.0, 0.6, 0.28)
		l.light_energy = 2.2
		l.omni_range = 9.0 * s
		l.omni_attenuation = 1.4
		l.position = Vector3(0, 0.6 * s, 0)
		l.light_volumetric_fog_energy = 0.6
		root.add_child(l)
		root.set_meta("light", l)
		root.set_meta("base_energy", 2.2)
	return root


static func flicker(fire_root: Node3D, t: float, strength: float = 1.0) -> void:
	if fire_root == null or not fire_root.has_meta("light"):
		return
	var l: OmniLight3D = fire_root.get_meta("light")
	var base: float = fire_root.get_meta("base_energy")
	l.light_energy = base * strength * (0.82 + 0.12 * sin(t * 13.0) + 0.08 * sin(t * 29.0 + 1.7))


## A short-lived bright line from muzzle to impact.
static func tracer(scene: Node3D, from: Vector3, to: Vector3) -> void:
	var len := from.distance_to(to)
	if len < 0.5:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.012, len)
	mi.mesh = bm
	mi.material_override = glow(Color(1.0, 0.85, 0.55), 3.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at_from_position(mi.global_position, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_interval(0.05)
	tw.tween_callback(mi.queue_free)


static func spark(scene: Node3D, pos: Vector3, c: Color = Color(1.0, 0.8, 0.4), n: int = 8) -> void:
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.emitting = true
	e.amount = n
	e.lifetime = 0.4
	e.explosiveness = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	q.material = particle_mat(true)
	e.mesh = q
	e.direction = Vector3.UP
	e.spread = 180.0
	e.initial_velocity_min = 1.5
	e.initial_velocity_max = 4.0
	e.gravity = Vector3(0, -9.0, 0)
	e.color = c
	scene.add_child(e)
	e.global_position = pos
	var tw := e.create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(e.queue_free)


## Blood from a wound: a spray out along the shot, a splash on the ground below and on whatever is
## close behind (a wall, a tree, the ground), in the creature's own colour (greys bleed green).
static func bleed(scene: Node3D, at: Vector3, shot_dir: Vector3, col: Color, amount: float = 1.0) -> void:
	if not Settings.blood:
		return
	var d := shot_dir.normalized() if shot_dir.length() > 0.01 else Vector3.UP
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.emitting = true
	e.amount = int(14 + 12 * amount)
	e.lifetime = 0.65
	e.explosiveness = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	q.material = particle_mat(false)
	e.mesh = q
	e.direction = (d + Vector3.UP * 0.25).normalized()
	e.spread = 24.0
	e.initial_velocity_min = 2.0
	e.initial_velocity_max = 6.5
	e.gravity = Vector3(0, -9.8, 0)
	e.scale_amount_min = 0.5
	e.scale_amount_max = 1.4
	e.color = Color(col.r * 1.3, col.g * 1.3, col.b * 1.3)
	scene.add_child(e)
	e.global_position = at
	var tw := e.create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(e.queue_free)
	var space := scene.get_world_3d().direct_space_state
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 4.0, GameData.L_WORLD))
	if not down.is_empty():
		var n: Vector3 = down["normal"]
		var flat := d - n * d.dot(n)   # a little way on along the ground (not down into it or up off it)
		decal(scene, down["position"] + flat * randf_range(0.2, 0.6), n, randf_range(0.35, 0.7) * amount, col, 240.0, true)
	var behind := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + d * 0.3, at + d * 3.5, GameData.L_WORLD | GameData.L_DOOR))
	if not behind.is_empty():
		decal(scene, behind["position"], behind["normal"], randf_range(0.4, 0.9) * amount, col, 240.0, true)


## A drop of blood on the ground under a wounded creature, so you can follow its trail.
static func drip(scene: Node3D, at: Vector3, col: Color) -> bool:
	if not Settings.blood:
		return false
	var space := scene.get_world_3d().direct_space_state
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 6.0, GameData.L_WORLD))
	if down.is_empty():
		return false
	decal(scene, down["position"], down["normal"], randf_range(0.18, 0.34), col, 300.0, true)
	return true


static func blood(scene: Node3D, pos: Vector3, col: Color = Color(0.35, 0.02, 0.02)) -> void:
	if not Settings.blood:
		return
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.emitting = true
	e.amount = 26
	e.lifetime = 0.7
	e.explosiveness = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	q.material = particle_mat(false)
	e.mesh = q
	e.direction = Vector3.UP
	e.spread = 120.0
	e.initial_velocity_min = 1.5
	e.initial_velocity_max = 4.5
	e.gravity = Vector3(0, -9.8, 0)
	e.color = col
	scene.add_child(e)
	e.global_position = pos
	var tw := e.create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(e.queue_free)


static func dust(scene: Node3D, pos: Vector3, area: Vector3) -> void:
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.emitting = true
	e.amount = 30
	e.lifetime = 1.6
	e.explosiveness = 0.9
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	q.material = particle_mat(false)
	e.mesh = q
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	e.emission_box_extents = area
	e.direction = Vector3.DOWN
	e.spread = 20.0
	e.initial_velocity_min = 0.2
	e.initial_velocity_max = 0.8
	e.gravity = Vector3(0, -1.5, 0)
	e.color = Color(0.5, 0.45, 0.38, 0.6)
	scene.add_child(e)
	e.global_position = pos
	var tw := e.create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(e.queue_free)


# ---------------------------------------------------------------- lasting splatters (blood, scorch marks)
static var _decals: Array = []
const MAX_DECALS := 140


## The Blood setting turned off: every blood splat goes at once.
static func clear_blood() -> void:
	for d in _decals:
		if is_instance_valid(d) and (d as Node).has_meta("blood"):
			(d as Node).queue_free()
	_decals = _decals.filter(func(x): return is_instance_valid(x) and not (x as Node).is_queued_for_deletion())


static func splat_texture() -> Texture2D:
	if _cache.has("splat"):
		return _cache["splat"]
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var blobs: Array = [[Vector2(64, 64), 26.0]]
	for i in range(16):
		var a := randf() * TAU
		var d := randf_range(8.0, 44.0)
		blobs.append([Vector2(64, 64) + Vector2(cos(a), sin(a)) * d, randf_range(3.0, 14.0)])
	for i in range(26):
		var a := randf() * TAU
		var d := randf_range(30.0, 60.0)
		blobs.append([Vector2(64, 64) + Vector2(cos(a), sin(a)) * d, randf_range(1.2, 3.5)])
	for y in range(n):
		for x in range(n):
			var p := Vector2(x, y)
			var v := 0.0
			for b in blobs:
				var c: Vector2 = b[0]
				var r: float = b[1]
				v = maxf(v, 1.0 - smoothstep(r * 0.55, r, p.distance_to(c)))
			if v > 0.0:
				var shade := 0.7 + 0.3 * v
				img.set_pixel(x, y, Color(shade, shade, shade, minf(1.0, v * 1.3)))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["splat"] = tex
	return tex


## Paints a splatter onto whatever surface is at `pos`, facing `normal`. Old ones fade away.
static func decal(scene: Node3D, pos: Vector3, normal: Vector3, size: float, color: Color, life: float = 150.0, is_blood: bool = false) -> void:
	var d := Decal.new()
	if is_blood:
		d.set_meta("blood", true)   # cleared when the Blood setting is turned off
	d.texture_albedo = splat_texture()
	d.size = Vector3(size, 0.7, size)
	d.modulate = color
	d.albedo_mix = 1.0
	d.upper_fade = 0.2
	d.lower_fade = 0.3
	d.cull_mask = 1
	scene.add_child(d)
	var up := normal.normalized()
	if up.length() < 0.5:
		up = Vector3.UP
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var side := up.cross(ref).normalized()
	var fwd := side.cross(up).normalized()
	d.global_transform = Transform3D(Basis(side, up, fwd).rotated(up, randf() * TAU), pos + up * 0.05)
	# splats that already faded away free themselves: drop them first (a typed var can't hold a freed one)
	_decals = _decals.filter(func(x): return is_instance_valid(x))
	_decals.append(d)
	while _decals.size() > MAX_DECALS:
		var old = _decals.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	var tw := d.create_tween()
	tw.tween_interval(life)
	tw.tween_property(d, "modulate:a", 0.0, 20.0)
	tw.tween_callback(d.queue_free)


## Blood on the ground (and on anything behind the hit when `spray_dir` is given).
static func gore(scene: Node3D, at: Vector3, spray_dir: Vector3 = Vector3.ZERO, amount: float = 1.0, col: Color = Color(0.22, 0.008, 0.008, 0.92)) -> void:
	if not Settings.blood:
		return
	var space := scene.get_world_3d().direct_space_state
	var red := col
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 4.0, GameData.L_WORLD)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		decal(scene, hit["position"], hit["normal"], randf_range(0.7, 1.3) * amount, red, 150.0, true)
	if spray_dir != Vector3.ZERO:
		var q2 := PhysicsRayQueryParameters3D.create(at, at + spray_dir.normalized() * 4.5, GameData.L_WORLD | GameData.L_DOOR)
		var hit2 := space.intersect_ray(q2)
		if not hit2.is_empty():
			decal(scene, hit2["position"], hit2["normal"], randf_range(0.6, 1.2) * amount, red, 150.0, true)
	blood(scene, at, Color(col.r * 1.6, col.g * 1.6, col.b * 1.6))
	if amount > 1.2:
		blood(scene, at + Vector3.UP * 0.3, Color(col.r * 1.6, col.g * 1.6, col.b * 1.6))


static func scorch(scene: Node3D, at: Vector3, size: float) -> void:
	var space := scene.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 3.0, GameData.L_WORLD)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		decal(scene, hit["position"], hit["normal"], size, Color(0.02, 0.018, 0.015, 0.92), 400.0)


static func fireball(scene: Node3D, at: Vector3) -> void:
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.emitting = true
	e.amount = 60
	e.lifetime = 0.9
	e.explosiveness = 0.95
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	q.material = particle_mat(true)
	e.mesh = q
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 0.6
	e.direction = Vector3.UP
	e.spread = 70.0
	e.initial_velocity_min = 2.0
	e.initial_velocity_max = 6.0
	e.gravity = Vector3(0, 3.0, 0)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.9, 0.5, 1.0))
	g.add_point(0.3, Color(1.0, 0.45, 0.1, 0.9))
	g.set_color(g.get_point_count() - 1, Color(0.15, 0.1, 0.08, 0.0))
	e.color_ramp = g
	scene.add_child(e)
	e.global_position = at
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.2)
	l.light_energy = 8.0
	l.omni_range = 14.0
	scene.add_child(l)
	l.global_position = at + Vector3.UP
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.8)
	tw.tween_callback(l.queue_free)
	var tw2 := e.create_tween()
	tw2.tween_interval(1.5)
	tw2.tween_callback(e.queue_free)
