extends RefCounted
## What a gun does when it goes off: a ragged flash, a wisp of smoke that's gone in a blink, a thread from
## the barrel, empties that spin out and clink on the ground, and dust and chips where the shot lands.

const G := preload("res://scripts/game/gun_models.gd")
const MAX_EMPTIES := 14
static var _cache := {}
static var _empties: Array = []


static func _flash_mat() -> ShaderMaterial:
	if _cache.has("flash"):
		return _cache["flash"]
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
instance uniform float seed = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x);
	float r = length(p);
	float star = 0.42 + 0.3 * sin(a * 5.0 + seed * 7.0) * sin(a * 3.0 - seed * 4.0) + 0.16 * sin(a * 11.0 + seed * 13.0);
	float v = smoothstep(star, 0.0, r);
	float core = smoothstep(0.24, 0.0, r);
	ALBEDO = (vec3(1.0, 0.42, 0.1) * v + vec3(1.0, 0.85, 0.6) * core * 2.0) * 3.2;
	ALPHA = clamp(v + core, 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	_cache["flash"] = m
	return m


static func _smoke_mat() -> StandardMaterial3D:
	if _cache.has("smoke"):
		return _cache["smoke"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX   # lit, so it doesn't shine in the dark
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Mats.radial_texture()
	m.roughness = 1.0
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.15
	_cache["smoke"] = m
	return m


static func _puff(scene: Node3D, at: Vector3, dir: Vector3, n: int, size: float, speed: float, life: float, col: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.layers = 4   # (blood on the ground isn't painted onto smoke: Mats.off_decals)
	p.explosiveness = 0.92
	p.amount = n
	p.lifetime = life
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _smoke_mat()
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.direction = dir
	p.spread = 16.0
	p.initial_velocity_min = speed * 0.25
	p.initial_velocity_max = speed
	p.damping_min = speed * 1.1
	p.damping_max = speed * 1.6
	p.gravity = Vector3(0.1, 0.28, 0.0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	if not _cache.has("grow"):
		var c := Curve.new()
		c.add_point(Vector2(0, 0.25))
		c.add_point(Vector2(0.3, 0.75))
		c.add_point(Vector2(1, 1.0))
		_cache["grow"] = c
	p.scale_amount_curve = _cache["grow"]
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = g
	scene.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p


## The gun `id` went off: `muzzle` is its muzzle node (or null for a friend's), `at`/`dir` where and which way.
static func shot(scene: Node3D, id: String, at: Vector3, dir: Vector3, muzzle: Node3D = null) -> void:
	var big: float = {"revolver": 0.85, "derringer": 0.65, "shotgun": 1.35, "rifle": 1.2, "lever": 1.05}.get(id, 1.0)
	var fl := Node3D.new()
	(muzzle if muzzle else scene).add_child(fl)
	fl.global_position = at
	if absf(dir.y) < 0.99:
		fl.look_at_from_position(at, at + dir, Vector3.UP)
	var sd := randf() * 20.0
	for a: Array in [[Vector3.ZERO, 0.34, Vector3(0, 0, -0.02)], [Vector3(0, PI * 0.5, 0), 0.42, Vector3(0, 0, -0.13)], [Vector3(PI * 0.5, 0, 0), 0.42, Vector3(0, 0, -0.13)]]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * float(a[1]) * big * randf_range(0.8, 1.15)
		mi.mesh = q
		mi.material_override = _flash_mat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation = a[0]
		mi.position = (a[2] as Vector3) * big
		fl.add_child(mi)
		mi.set_instance_shader_parameter("seed", sd + float(a[1]))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.38)
	l.light_energy = 9.0 * big
	l.omni_range = 13.0
	l.shadow_enabled = false
	scene.add_child(l)
	l.global_position = at + dir * 0.25
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.09).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)
	scene.get_tree().create_timer(0.045).timeout.connect(func() -> void:
		if is_instance_valid(fl):
			fl.queue_free())
	# modern smokeless powder: thin, and gone in a third of a second, so you see your hit and can shoot again (the user,
	# 2026-12-25: the cloud it used to leave hung in front of the sights for a second and a half)
	_puff(scene, at + dir * 0.12, dir, int(6 * big), 0.26 * big, 4.2 * big, 0.32, Color(0.62, 0.6, 0.57, 0.11))
	if muzzle:   # a thread of smoke curling off the hot barrel
		var w := _puff(scene, at, Vector3.UP, 5, 0.03, 0.22, 0.5, Color(0.7, 0.68, 0.66, 0.09))
		w.explosiveness = 0.0
		w.one_shot = true
		w.spread = 9.0


## Dust, chips and a few sparks where a shot hits the world.
static func impact(scene: Node3D, at: Vector3, normal: Vector3) -> void:
	_puff(scene, at + normal * 0.04, normal, 5, 0.22, 2.0, 0.4, Color(0.42, 0.36, 0.28, 0.32))
	var c := CPUParticles3D.new()
	c.one_shot = true
	c.explosiveness = 1.0
	c.amount = 8
	c.lifetime = 0.7
	if not _cache.has("chip"):
		var b := BoxMesh.new()
		b.size = Vector3(0.018, 0.007, 0.028)
		b.material = Mats.solid(Color(0.2, 0.145, 0.095), 1.0)
		_cache["chip"] = b
	c.mesh = _cache["chip"]
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.direction = normal
	c.spread = 42.0
	c.initial_velocity_min = 1.4
	c.initial_velocity_max = 4.5
	c.angular_velocity_min = -700.0
	c.angular_velocity_max = 700.0
	c.particle_flag_rotate_y = true
	c.scale_amount_min = 0.4
	c.scale_amount_max = 1.3
	c.gravity = Vector3(0, -9.0, 0)
	scene.add_child(c)
	c.global_position = at
	c.emitting = true
	c.finished.connect(c.queue_free)
	Mats.spark(scene, at, Color(1.0, 0.8, 0.5), 3)


# ------------------------------------------------------------ bullet holes
const MAX_HOLES := 70        # the oldest goes when there are more
const HOLE := {"shotgun": 0.085, "revolver": 0.135, "derringer": 0.12, "lever": 0.15, "rifle": 0.165}   # bigger than real ones: you can see them from where you stood
static var _holes: Array = []


## The hole a shot leaves in a tree, a wall, a door, rock or the ground. It stays on what it hit (`on`): a door swings
## open with its holes in it.
static func hole(on: Object, at: Vector3, normal: Vector3, wid: String) -> void:
	if not on is Node3D or not HOLE.has(wid):
		return
	var kind := "wood"
	var n: Node = on
	for k in range(4):
		if n == null:
			break
		if n.has_meta("surf"):
			kind = str(n.get_meta("surf"))
			break
		n = n.get_parent()
	var tex := hole_textures(kind)
	var d := Decal.new()
	d.texture_albedo = tex[0]
	d.texture_normal = tex[1]
	var s := float(HOLE[wid]) * randf_range(0.85, 1.15) * (2.3 if kind == "dirt" else 1.0)
	d.size = Vector3(s, 0.4, s)
	d.normal_fade = 0.35      # (not on the far side of a thin wall)
	d.upper_fade = 0.02
	d.lower_fade = 0.02
	d.cull_mask = 1           # (never on people, animals or smoke)
	d.distance_fade_enabled = true
	d.distance_fade_begin = 38.0
	d.distance_fade_length = 8.0
	(on as Node3D).add_child(d)
	var up := normal.normalized()
	var ref := Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT
	var side := ref.cross(up).normalized()
	var b := Basis(side, up, side.cross(up))      # (upright: wood splits along its grain)
	if kind != "wood":
		b = b.rotated(up, randf() * TAU)
	d.global_transform = Transform3D(b, at)
	_holes = _holes.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	_holes.append(d)
	while _holes.size() > MAX_HOLES:
		(_holes.pop_front() as Node).queue_free()


## Drawn before the first shot, so that one doesn't stutter.
static func warm() -> void:
	for k: String in ["wood", "dirt", "stone", "metal"]:
		hole_textures(k)


## What a hole in `kind` (wood, dirt, stone, metal) looks like: [colour, normal map], drawn once.
static func hole_textures(kind: String) -> Array:
	var key := "hole_" + kind
	if _cache.has(key):
		return _cache[key]
	var px := 64
	var rn := RandomNumberGenerator.new()
	rn.seed = hash(key)
	var wob := PackedFloat32Array()      # how ragged the edge is, all the way round
	var ph := [rn.randf() * TAU, rn.randf() * TAU, rn.randf() * TAU, rn.randf() * TAU]
	for i in range(96):
		var a := TAU * i / 96.0
		wob.append(0.5 * sin(a * 2.0 + ph[0]) + 0.35 * sin(a * 5.0 + ph[1]) + 0.3 * sin(a * 11.0 + ph[2]) + 0.25 * sin(a * 19.0 + ph[3]) + rn.randf_range(-0.25, 0.25))
	# [the hole's radius, the torn rim's, how ragged, colour of the rim, of the deep]
	var look: Array = {
		"wood": [0.4, 0.66, 0.2, Color(0.46, 0.37, 0.26), Color(0.012, 0.009, 0.007)],
		"dirt": [0.34, 0.8, 0.22, Color(0.2, 0.15, 0.1), Color(0.035, 0.026, 0.018)],
		"stone": [0.22, 0.72, 0.26, Color(0.62, 0.6, 0.56), Color(0.07, 0.065, 0.06)],
		"metal": [0.34, 0.56, 0.05, Color(0.66, 0.64, 0.6), Color(0.01, 0.01, 0.01)]}.get(kind, [0.4, 0.66, 0.2, Color(0.46, 0.37, 0.26), Color(0.012, 0.009, 0.007)])
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var high := Image.create(px, px, false, Image.FORMAT_RGBA8)
	for y in range(px):
		for x in range(px):
			var p := Vector2(x + 0.5, y + 0.5) / px * 2.0 - Vector2.ONE
			var a := fposmod(atan2(p.y, p.x) / TAU, 1.0) * 96.0
			var i := int(a) % 96
			var rag := lerpf(wob[i], wob[(i + 1) % 96], a - floorf(a)) * float(look[2])
			var r := p.length()
			if kind == "wood":      # split up and down the grain
				r = Vector2(p.x * 1.18, p.y * 0.86).length()
			var inner := float(look[0]) * (1.0 + rag * 0.6)
			var outer := float(look[1]) * (1.0 + rag)
			var deep := 1.0 - smoothstep(inner * 0.72, inner, r)
			var rim := 1.0 - smoothstep(outer * 0.72, outer, r)
			var shade := 0.78 + 0.22 * wob[(i * 7 + int(r * 40.0)) % 96]
			var c: Color = (look[3] as Color) * shade
			c = c.lerp(look[4], deep)
			c.a = maxf(deep, rim * (0.8 if kind != "dirt" else 0.7))
			img.set_pixel(x, y, c)
			var h := 0.5 - 0.45 * deep + 0.22 * rim * (1.0 - deep) * smoothstep(outer, inner, r)
			high.set_pixel(x, y, Color(h, h, h))
	img.generate_mipmaps()
	high.bump_map_to_normal_map(5.0)
	high.generate_mipmaps()
	_cache[key] = [ImageTexture.create_from_image(img), ImageTexture.create_from_image(high)]
	return _cache[key]


## A friend's shot: their computer sends where it ended, this one finds what's there (a creature's wounds come with
## the hit itself).
static func friend_hit(scene: Node3D, from: Vector3, end: Vector3, wid: String, dust: bool) -> void:
	var dir := (end - from).normalized()
	var hit := scene.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(end - dir * minf(1.0, from.distance_to(end) * 0.5), end + dir * 0.25, GameData.L_WORLD | GameData.L_DOOR))
	if hit.is_empty() or (hit["position"] as Vector3).distance_to(end) > 0.3:
		return
	if dust:
		impact(scene, hit["position"], hit["normal"])
	hole(hit["collider"], hit["position"], hit["normal"], wid)


## An empty case (or six) thrown out of the gun `id` at `at`; `right` and `up` are the way it flies.
static func eject(scene: Node3D, id: String, at: Vector3, right: Vector3, up: Vector3, carry: Vector3, n: int = 1) -> void:
	for i in range(n):
		var e := Empty.new()
		e.set_meta("empty", true)
		if id == "shotgun":
			G._shotshell(e)
		else:
			var d: Array = {"rifle": ["c3006", 0.006, 0.066], "lever": ["c3030", 0.0058, 0.05], "revolver": ["c357", 0.0052, 0.034], "derringer": ["c357", 0.0052, 0.03]}.get(id, ["c357", 0.0052, 0.034])
			G._cartridge(e, str(d[0]) + "e", d[1], d[2], false)
		if n > 1:   # tipped out of the cylinder: they just fall
			e.vel = carry + Vector3(randf_range(-0.25, 0.25), randf_range(-0.6, 0.1), randf_range(-0.25, 0.25))
		else:
			e.vel = carry + right * randf_range(1.5, 2.3) + up * randf_range(1.3, 2.0) + right.cross(up) * randf_range(-0.1, 0.5)
		e.spin = Vector3(randf_range(-9, 9), randf_range(-14, 14), randf_range(-9, 9))
		scene.add_child(e)
		e.global_position = at + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.015 if n > 1 else 0.002)
		e.rotation = Vector3(randf() * TAU, randf() * TAU, 0) if n > 1 else Vector3.ZERO
		_empties.append(e)
	_empties = _empties.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	while _empties.size() > MAX_EMPTIES:
		(_empties.pop_front() as Node).queue_free()


class Empty:
	extends Node3D
	## A spent case: flies, bounces twice with a clink, lies there a while.
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var age := 0.0
	var bounces := 0

	func _physics_process(delta: float) -> void:
		age += delta
		if age > 25.0:
			queue_free()
			return
		if bounces >= 3:
			return
		vel.y -= 9.8 * delta
		var to := global_position + vel * delta
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.02, to + Vector3.DOWN * 0.012, GameData.L_WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			global_position = to
			rotation += spin * delta
			if age > 6.0:
				queue_free()   # it fell out of the world
			return
		global_position = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.012
		bounces += 1
		vel = vel.bounce(hit["normal"]) * 0.34
		spin *= 0.5
		Sfx.play_at("shell", global_position, -15.0 - bounces * 4.0, randf_range(1.7, 2.1), 9.0)
		if bounces >= 3 or vel.length() < 0.35:
			bounces = 3
			rotation = Vector3(0, rotation.y, 0)   # lying on its side
