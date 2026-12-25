extends RefCounted
## People: you and your friends, the townsfolk, and the body in the death scenes. A sculpted face with hair,
## a canvas coat, jeans and boots, and knees and elbows that bend. All built in code, once, then shared.
## They face -Z. The joints are where they always were (hips 0.95 up, shoulders 1.53, head 1.65), so
## bandages, masks and held things still fit.

const K := preload("res://scripts/game/gun_kit.gd")

static var _heads := {}


## opts: beard (Color), hair (Color), long (true: hair to the shoulders), stubble (0-1)
static func human(jacket: Color, pants: Color, skin: Color, accent: Color, hat: String = "", opts: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	var coat := cloth(jacket)
	var jeans := cloth(pants, 0.35)
	var flesh := K.fabric("sk_" + skin.to_html(false), 0, skin.darkened(0.12), skin.lightened(0.04), 0.6)
	var boot := K.fabric("boots", 1, Color(0.06, 0.04, 0.028), Color(0.2, 0.13, 0.08), 0.66)
	var legs: Array = []
	var knees: Array = []
	for i in range(2):
		var sx := -1.0 if i == 0 else 1.0
		var hip := Node3D.new()
		hip.position = Vector3(0.105 * sx, 0.95, 0)
		root.add_child(hip)
		K.add(hip, K.tube("pp_thigh", [Vector3(0, 0.05, 0.004), Vector3(0, -0.06, 0.004), Vector3(0, -0.2, -0.006), Vector3(0, -0.34, -0.008), Vector3(0, -0.45, -0.004), Vector3(0, -0.5, 0.0)],
			[Vector2(0.084, 0.098), Vector2(0.093, 0.104), Vector2(0.084, 0.09), Vector2(0.07, 0.075), Vector2(0.066, 0.07), Vector2(0.052, 0.054)], Vector3.RIGHT, 14, 3), jeans)
		var knee := Node3D.new()
		knee.name = "Knee"
		knee.position = Vector3(0, -0.46, 0)
		hip.add_child(knee)
		K.add(knee, K.tube("pp_calf", [Vector3(0, 0.045, 0.002), Vector3(0, -0.02, 0.0), Vector3(0, -0.12, 0.014), Vector3(0, -0.24, 0.012), Vector3(0, -0.325, 0.006), Vector3(0, -0.352, 0.006), Vector3(0, -0.385, 0.004)],
			[Vector2(0.05, 0.052), Vector2(0.063, 0.066), Vector2(0.066, 0.071), Vector2(0.059, 0.063), Vector2(0.066, 0.07), Vector2(0.071, 0.077), Vector2(0.069, 0.075)], Vector3.RIGHT, 14, 3), jeans)
		K.add(knee, _boot_mesh(), boot)
		legs.append(hip)
		knees.append(knee)
	# the coat (its node is flattened front to back, as it always was, so its own depths are given bigger)
	var torso := Node3D.new()
	torso.position = Vector3(0, 1.3, 0)
	torso.scale = Vector3(1, 1, 0.75)
	root.add_child(torso)
	K.add(torso, K.tube("pp_coat", [Vector3(0, -0.4, 0.0), Vector3(0, -0.425, 0.0), Vector3(0, -0.43, 0.0), Vector3(0, -0.3, 0.004), Vector3(0, -0.17, 0.0), Vector3(0, -0.04, -0.008), Vector3(0, 0.1, -0.008), Vector3(0, 0.2, 0.004), Vector3(0, 0.25, 0.012), Vector3(0, 0.288, 0.014), Vector3(0, 0.32, 0.014)],
		[Vector2(0.02, 0.02), Vector2(0.17, 0.16), Vector2(0.187, 0.177), Vector2(0.178, 0.166), Vector2(0.166, 0.152), Vector2(0.18, 0.166), Vector2(0.203, 0.176), Vector2(0.204, 0.158), Vector2(0.172, 0.132), Vector2(0.112, 0.108), Vector2(0.066, 0.085)], Vector3.RIGHT, 24, 4, 2.35), coat)
	var trim := cloth(jacket.darkened(0.45))
	K.add(torso, K.tube("pp_placket", [Vector3(0, -0.43, -0.178), Vector3(0, -0.3, -0.166), Vector3(0, -0.17, -0.156), Vector3(0, -0.04, -0.178), Vector3(0, 0.1, -0.188), Vector3(0, 0.2, -0.16)],
		[Vector2(0.017, 0.006), Vector2(0.017, 0.006), Vector2(0.017, 0.006), Vector2(0.017, 0.006), Vector2(0.017, 0.006), Vector2(0.015, 0.006)], Vector3.RIGHT, 8, 3, 4.0), trim)
	for sx: float in [-1.0, 1.0]:   # pockets: two on the chest, two at the hips
		K.add(torso, K.tube("pp_pocket%d" % int(sx), [Vector3(0.095 * sx, 0.095, -0.168), Vector3(0.095 * sx, 0.06, -0.17), Vector3(0.093 * sx, 0.0, -0.16)],
			[Vector2(0.036, 0.013), Vector2(0.038, 0.014), Vector2(0.035, 0.013)], Vector3.RIGHT, 12, 2, 5.0), trim)
		K.add(torso, K.tube("pp_hipp%d" % int(sx), [Vector3(0.105 * sx, -0.2, -0.126), Vector3(0.108 * sx, -0.24, -0.136), Vector3(0.112 * sx, -0.35, -0.138)],
			[Vector2(0.046, 0.02), Vector2(0.05, 0.022), Vector2(0.048, 0.02)], Vector3.RIGHT, 12, 2, 5.0), trim)
	K.add(root, _collar(), trim, Vector3(0, 1.575, 0.004))
	# a knitted scarf in your own colour, so friends can tell who's who
	K.add(root, _scarf(), K.fabric("kn_" + accent.to_html(false), 3, accent.darkened(0.45), accent.darkened(0.08), 0.97))
	var arms: Array = []
	var elbows: Array = []
	for i in range(2):
		var sx := -1.0 if i == 0 else 1.0
		var sh := Node3D.new()
		sh.position = Vector3(0.2 * sx, 1.52, 0)
		root.add_child(sh)
		K.add(sh, K.tube("pp_uparm%d" % i, [Vector3(-0.026 * sx, 0.026, 0.006), Vector3(-0.016 * sx, 0.018, 0.005), Vector3(0.002 * sx, -0.012, 0.004), Vector3(0.016 * sx, -0.075, 0.002), Vector3(0.022 * sx, -0.17, 0.0), Vector3(0.022 * sx, -0.27, 0.0), Vector3(0.022 * sx, -0.32, 0.0)],
			[Vector2(0.03, 0.036), Vector2(0.046, 0.054), Vector2(0.061, 0.069), Vector2(0.062, 0.068), Vector2(0.055, 0.06), Vector2(0.052, 0.055), Vector2(0.041, 0.043)], Vector3.RIGHT, 14, 3), coat)
		var el := Node3D.new()
		el.name = "Elbow"
		el.position = Vector3(0.022 * sx, -0.29, 0)
		sh.add_child(el)
		K.add(el, K.tube("pp_fore", [Vector3(0, 0.035, 0.0), Vector3(0, -0.02, 0.0), Vector3(0, -0.1, 0.0), Vector3(0, -0.2, -0.002), Vector3(0, -0.25, -0.004), Vector3(0, -0.272, -0.004)],
			[Vector2(0.041, 0.043), Vector2(0.051, 0.054), Vector2(0.049, 0.052), Vector2(0.043, 0.046), Vector2(0.046, 0.049), Vector2(0.043, 0.046)], Vector3.RIGHT, 14, 3), coat)
		K.add(el, _hand_mesh(sx), flesh)
		arms.append(sh)
		elbows.append(el)
	var head := Node3D.new()
	head.position = Vector3(0, 1.65, 0)
	root.add_child(head)
	var old := hat in ["bun", "granny"]
	var hair: Color = opts.get("hair", Color(0.8, 0.79, 0.77) if old else Color(0.14, 0.09, 0.055))
	var face := StandardMaterial3D.new()
	face.albedo_color = skin
	face.vertex_color_use_as_albedo = true
	face.roughness = 0.58
	face.metallic_specular = 0.35
	face.subsurf_scatter_enabled = true
	face.subsurf_scatter_strength = 0.18
	var beard: Color = opts.get("beard", Color(0, 0, 0, 0))
	K.add(head, _head_mesh(0, float(opts.get("stubble", 0.0 if old else 0.35)), hair.darkened(0.3)), face)
	K.add(head, _eyes(), _eye_mat())
	var hm := StandardMaterial3D.new()
	hm.albedo_color = hair
	hm.vertex_color_use_as_albedo = true
	hm.roughness = 0.82
	hm.metallic_specular = 0.25
	if beard.a > 0.0:
		var bm: StandardMaterial3D = hm.duplicate()
		bm.albedo_color = beard
		K.add(head, _head_mesh(2), bm)
	K.add(head, _head_mesh(3 if bool(opts.get("long", false)) else 1), hm)
	hat_on(head, hat, accent, boot, beard, hm)
	return {"root": root, "legs": legs, "arms": arms, "head": head, "torso": torso, "kind": "human",
		"hand": arms[1], "knees": knees, "elbows": elbows}


## Granny Nell's knitted shawl, round her shoulders and down her back in a point, and her long skirt.
static func granny(root: Node3D) -> void:
	var wool := K.fabric("kn_shawl", 3, Color(0.2, 0.09, 0.17), Color(0.4, 0.22, 0.35), 1.0)
	K.add(root, K.tube("pp_shawl", [Vector3(0, 1.605, 0.012), Vector3(0, 1.57, 0.012), Vector3(0, 1.5, 0.006), Vector3(0, 1.4, 0.002), Vector3(0, 1.33, 0.004), Vector3(0, 1.36, 0.004)],
		[Vector2(0.078, 0.078), Vector2(0.15, 0.108), Vector2(0.262, 0.142), Vector2(0.292, 0.166), Vector2(0.298, 0.176), Vector2(0.2, 0.1)], Vector3.RIGHT, 26, 4, 2.2), wool)
	K.add(root, K.tube("pp_shawlb", [Vector3(0, 1.4, 0.14), Vector3(0, 1.25, 0.165), Vector3(0, 1.08, 0.165), Vector3(0, 0.98, 0.16)],
		[Vector2(0.2, 0.03), Vector2(0.15, 0.022), Vector2(0.07, 0.016), Vector2(0.012, 0.008)], Vector3.RIGHT, 14, 3, 3.0), wool)
	var skirt := cloth(Color(0.13, 0.11, 0.13), 0.0)
	K.add(root, K.tube("pp_skirt", [Vector3(0, 1.0, 0), Vector3(0, 0.94, 0), Vector3(0, 0.7, 0), Vector3(0, 0.4, 0), Vector3(0, 0.16, 0), Vector3(0, 0.13, 0), Vector3(0, 0.2, 0)],
		[Vector2(0.12, 0.1), Vector2(0.195, 0.16), Vector2(0.235, 0.205), Vector2(0.27, 0.245), Vector2(0.3, 0.275), Vector2(0.295, 0.27), Vector2(0.2, 0.18)], Vector3.RIGHT, 26, 4), skirt)


## Heavy cotton: a coat, jeans, a cap.
static func cloth(c: Color, fade: float = 0.2) -> ShaderMaterial:
	return K.fabric("cl_%s" % c.to_html(false), 4, c.darkened(0.28), c.lerp(Color(0.62, 0.62, 0.62), fade * 0.35), 0.95)


static func _merge(key: String, parts: Array) -> ArrayMesh:
	if _heads.has(key):
		return _heads[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in parts:
		st.append_from(p[0], 0, p[1] if p.size() > 1 else Transform3D.IDENTITY)
	var m := st.commit()
	_heads[key] = m
	return m


static func _boot_mesh() -> ArrayMesh:
	if _heads.has("boot"):
		return _heads["boot"]
	var shaft := K.tube("pp_boots", [Vector3(0, -0.33, 0.006), Vector3(0, -0.39, 0.006), Vector3(0, -0.44, 0.0)], [Vector2(0.056, 0.062), Vector2(0.05, 0.057), Vector2(0.047, 0.06)], Vector3.RIGHT, 14, 3)
	var foot := K.tube("pp_bootf", [Vector3(0, -0.437, 0.062), Vector3(0, -0.434, 0.03), Vector3(0, -0.43, -0.03), Vector3(0, -0.44, -0.1), Vector3(0, -0.448, -0.16), Vector3(0, -0.452, -0.19)],
		[Vector2(0.036, 0.037), Vector2(0.043, 0.047), Vector2(0.045, 0.05), Vector2(0.05, 0.04), Vector2(0.046, 0.033), Vector2(0.03, 0.025)], Vector3.RIGHT, 14, 3, 2.6)
	var sole := K.tube("pp_bootl", [Vector3(0, -0.477, 0.07), Vector3(0, -0.477, 0.02), Vector3(0, -0.478, -0.03), Vector3(0, -0.478, -0.11), Vector3(0, -0.476, -0.2)],
		[Vector2(0.043, 0.013), Vector2(0.047, 0.013), Vector2(0.043, 0.011), Vector2(0.054, 0.012), Vector2(0.034, 0.011)], Vector3.RIGHT, 12, 3, 4.0)
	return _merge("boot", [[shaft], [foot], [sole]])


## A relaxed hand hanging down, palm in (sx: which side).
static func _hand_mesh(sx: float) -> ArrayMesh:
	var key := "hand%d" % int(sx)
	if _heads.has(key):
		return _heads[key]
	var parts: Array = [[K.tube(key + "_p", [Vector3(0, -0.25, 0), Vector3(0, -0.285, 0.0), Vector3(-0.004 * sx, -0.32, 0), Vector3(-0.006 * sx, -0.36, 0.0)],
		[Vector2(0.021, 0.027), Vector2(0.018, 0.029), Vector2(0.0165, 0.041), Vector2(0.013, 0.039)], Vector3.RIGHT, 12, 3, 2.4)]]
	var lens := [0.066, 0.077, 0.072, 0.056]
	for i in range(4):
		var z := -0.0295 + i * 0.0195
		var l: float = lens[i]
		var c := 0.012 + i * 0.003   # they curl in a little
		parts.append([K.tube("%s_%d" % [key, i], [Vector3(-0.006 * sx, -0.352, z), Vector3((-0.008 - c * 0.3) * sx, -0.36 - l * 0.45, z), Vector3((-0.012 - c * 1.6) * sx, -0.36 - l * 0.95, z)],
			[Vector2(0.0092, 0.0095), Vector2(0.0085, 0.0088), Vector2(0.0066, 0.0068)], Vector3.RIGHT, 8, 3)])
	parts.append([K.tube(key + "_t", [Vector3(-0.004 * sx, -0.295, -0.026), Vector3(-0.014 * sx, -0.325, -0.05), Vector3(-0.022 * sx, -0.36, -0.056)],
		[Vector2(0.013, 0.013), Vector2(0.0108, 0.011), Vector2(0.0078, 0.008)], Vector3.RIGHT, 8, 3)])
	return _merge(key, parts)


## A closed band round the head or neck: half-width, half-depth, thickness; y, z, and tilt.
static func _ring(key: String, rx: float, rz: float, thick: float, y: float, z: float, tilt: float) -> ArrayMesh:
	var pts: Array = []
	var rad: Array = []
	for i in range(17):
		var a := TAU * i / 16.0 + 0.02
		var p := Vector3(cos(a) * rx, 0, sin(a) * rz).rotated(Vector3.RIGHT, -tilt)
		pts.append(p + Vector3(0, y, z))
		rad.append(Vector2(thick * 1.25, thick * 0.55))
	return K.tube(key, pts, rad, Vector3.UP, 8, 2)


static func _collar() -> ArrayMesh:
	var pts: Array = []
	var rad: Array = []
	for i in range(13):   # open at the throat
		var a := lerpf(-1.25, PI + 1.25, i / 12.0)
		pts.append(Vector3(cos(a) * 0.088, 0.018 + 0.018 * sin(a), sin(a) * 0.082))
		rad.append(Vector2(0.034, 0.009))
	return K.tube("pp_collar", pts, rad, Vector3.UP, 8, 2)


static func _scarf() -> ArrayMesh:
	var ring := _ring("pp_scarf", 0.072, 0.074, 0.026, 1.607, 0.0, -0.12)
	var ring2 := _ring("pp_scarf2", 0.081, 0.083, 0.022, 1.578, -0.004, -0.2)
	var tail := K.tube("pp_scarft", [Vector3(0.03, 1.59, -0.088), Vector3(0.045, 1.53, -0.135), Vector3(0.05, 1.45, -0.153), Vector3(0.052, 1.36, -0.156)],
		[Vector2(0.024, 0.013), Vector2(0.032, 0.01), Vector2(0.034, 0.009), Vector2(0.035, 0.008)], Vector3.RIGHT, 8, 3, 3.0)
	return _merge("scarf", [[ring], [ring2], [tail]])


static func _brim(key: String, rx: float, rz: float, curl: float) -> ArrayMesh:
	if _heads.has(key):
		return _heads[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 32
	for side in [1.0, -1.0]:
		for i in range(n + 1):
			var a := TAU * i / n
			for k in range(4):
				var f: float = lerpf(0.35, 1.0, k / 3.0)
				var lift := curl * pow(absf(cos(a)), 2.0) * f * f
				st.set_uv(Vector2(cos(a) * rx * f, sin(a) * rz * f))
				st.set_normal(Vector3(0, side, 0))
				st.add_vertex(Vector3(cos(a) * rx * f, lift + side * 0.0035, sin(a) * rz * f))
	for s in range(2):
		var b := s * (n + 1) * 4
		for i in range(n):
			for k in range(3):
				var q := [b + i * 4 + k, b + i * 4 + k + 1, b + (i + 1) * 4 + k + 1, b + (i + 1) * 4 + k]
				for j in ([0, 1, 2, 0, 2, 3] if s == 0 else [0, 2, 1, 0, 3, 2]):
					st.add_index(q[j])
	var m := st.commit()
	_heads[key] = m
	return m


static func _peak() -> ArrayMesh:   # a baseball cap's
	return K.tube("pp_peak", [Vector3(0, 0.166, -0.07), Vector3(0, 0.166, -0.115), Vector3(0, 0.158, -0.155), Vector3(0, 0.146, -0.183)],
		[Vector2(0.078, 0.006), Vector2(0.076, 0.005), Vector2(0.063, 0.004), Vector2(0.034, 0.003)], Vector3.RIGHT, 14, 3, 2.6)


static func _eyes() -> ArrayMesh:
	if _heads.has("eyes"):
		return _heads["eyes"]
	var b := SphereMesh.new()
	b.radius = 0.0128
	b.height = 0.0256
	b.radial_segments = 16
	b.rings = 10
	return _merge("eyes", [[b, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-0.031, 0.1185, -0.0685))], [b, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.031, 0.1185, -0.0685))]])


static func _eye_mat() -> ShaderMaterial:
	if _heads.has("eyemat"):
		return _heads["eyemat"]
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	# (the spheres' poles point forward: UV.y is the distance from the pupil)
	m.shader.code = """
shader_type spatial;
void fragment() {
	float d = UV.y;
	vec3 c = vec3(0.78, 0.74, 0.7) - 0.25 * smoothstep(0.25, 0.5, d);
	vec3 iris = mix(vec3(0.16, 0.09, 0.04), vec3(0.3, 0.2, 0.1), 0.5 + 0.5 * sin(UV.x * 160.0));
	c = mix(iris, c, smoothstep(0.155, 0.17, d));
	c = mix(vec3(0.005), c, smoothstep(0.065, 0.08, d));
	ALBEDO = c;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
"""
	_heads["eyemat"] = m
	return m


static func _bump(p: Vector2, at: Vector2, s: Vector2) -> float:
	var d := (p - at) / s
	return exp(-d.dot(d))


## The head: an egg pushed into a face. what: 0 the skin, 1 short hair, 2 a beard, 3 long hair, 4 a cap or
## woolly hat. The others are the same head pushed out where they grow and sunk under the skin where they don't.
static func _head_mesh(what: int, stubble: float = 0.0, brow: Color = Color.BLACK) -> ArrayMesh:
	var key := "head%d_%.2f_%s" % [what, stubble, brow.to_html(false)] if what == 0 else "head%d" % what
	if _heads.has(key):
		return _heads[key]
	var cols := 56
	var rows := 40
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := FastNoiseLite.new()
	nz.seed = 5
	nz.frequency = 60.0
	for r in range(rows + 1):
		var v := float(r) / rows
		var th := PI * v
		for c in range(cols + 1):
			var u := float(c) / cols * 2.0 - 1.0          # -1..1 round the head, 0 at the face
			var az := PI * (u * 0.62 + u * u * u * 0.38)   # (more of them on the face)
			var d := Vector3(sin(az) * sin(th), cos(th), -cos(az) * sin(th))
			var p := Vector3(d.x * 0.0765, d.y * 0.118, d.z * 0.094)
			var front := smoothstep(0.1, 0.75, -d.z)
			if p.z > 0.0:   # the back of the skull, fuller at the top
				p.z *= 1.06 + 0.1 * smoothstep(-0.05, 0.07, p.y)
			var low := smoothstep(0.0, -0.105, p.y)
			p.x *= 1.0 - 0.17 * low                        # the jaw narrows
			p.z -= 0.012 * low * front                    # and the chin comes forward
			if p.z > 0.0:
				p.z *= 1.0 - 0.45 * low
			var f := Vector2(absf(p.x), p.y)
			var tint := Color(1, 1, 1)
			if front > 0.0:
				var push := 0.0
				push += 0.0225 * _bump(f, Vector2(0, -0.016), Vector2(0.0115, 0.0125))      # tip of the nose
				push += 0.0135 * _bump(f, Vector2(0, 0.006), Vector2(0.0095, 0.017))       # its bridge
				push += 0.0075 * _bump(f, Vector2(0.0125, -0.022), Vector2(0.0065, 0.007)) # nostrils
				push += 0.0065 * _bump(f, Vector2(0.026, 0.033), Vector2(0.024, 0.0085))   # brow
				push -= 0.0135 * _bump(f, Vector2(0.0315, 0.014), Vector2(0.0165, 0.0115)) # eye sockets
				push += 0.0045 * _bump(f, Vector2(0.05, -0.014), Vector2(0.018, 0.014))    # cheekbones
				push -= 0.0035 * _bump(f, Vector2(0.044, -0.05), Vector2(0.014, 0.02))     # hollow of the cheeks
				push += 0.0068 * _bump(f, Vector2(0, -0.0475), Vector2(0.021, 0.0052))     # lips
				push += 0.0072 * _bump(f, Vector2(0, -0.06), Vector2(0.018, 0.0058))
				push -= 0.0042 * _bump(f, Vector2(0, -0.0535), Vector2(0.026, 0.0028))
				push += 0.0075 * _bump(f, Vector2(0, -0.089), Vector2(0.021, 0.013))       # chin
				p.z -= push * front
				if what == 0:
					var lips := maxf(_bump(f, Vector2(0, -0.0475), Vector2(0.02, 0.005)), _bump(f, Vector2(0, -0.0605), Vector2(0.017, 0.0055)))
					tint = tint.lerp(Color(0.68, 0.36, 0.33), clampf(lips * 1.3, 0, 0.9) * front)
					tint = tint.lerp(Color(0.25, 0.12, 0.1), 0.9 * _bump(f, Vector2(0, -0.0535), Vector2(0.023, 0.0024)) * front)
					tint = tint.lerp(Color(0.97, 0.76, 0.7), 0.5 * _bump(f, Vector2(0.046, -0.02), Vector2(0.02, 0.018)) * front)
					tint = tint.lerp(Color(0.95, 0.74, 0.68), 0.5 * _bump(f, Vector2(0, -0.018), Vector2(0.014, 0.014)) * front)
					tint = tint.lerp(Color(0.6, 0.45, 0.42), 0.65 * _bump(f, Vector2(0.0315, 0.012), Vector2(0.018, 0.012)) * front)
					tint = tint.lerp(Color(brow.r, brow.g, brow.b), clampf(2.4 * _bump(f, Vector2(0.032, 0.0365 - 0.25 * maxf(f.x - 0.034, 0.0)), Vector2(0.0165, 0.0042)), 0, 0.94) * front)
			var hairline := 0.052 + 0.012 * _bump(f, Vector2(0.03, 0.06), Vector2(0.03, 0.05))
			var jaw := smoothstep(-0.03, -0.045, p.y + 0.35 * maxf(absf(p.x) - 0.05, 0.0) * -1.0) * smoothstep(0.045, 0.0, p.z) * (1.0 - _bump(f, Vector2(0, -0.054), Vector2(0.024, 0.0085)))
			jaw = maxf(jaw, 0.9 * _bump(f, Vector2(0, -0.0385), Vector2(0.026, 0.005)) * front)   # moustache
			if what == 0 and stubble > 0.0:
				tint = tint.lerp(Color(0.62, 0.52, 0.48), clampf(jaw, 0, 1) * stubble)
			var n := d
			var g := nz.get_noise_3d(p.x * 6.0, p.y * 0.8, p.z * 6.0)   # locks running down
			if what != 0:
				var grow := 0.0
				var out := 0.011
				match what:
					1, 3:
						var edge := lerpf(hairline, -0.075 if what == 1 else -0.12, smoothstep(-0.052, 0.03, p.z))
						if absf(p.x) > 0.055 and p.z < 0.012 and p.z > -0.05:   # sideburns
							edge = minf(edge, 0.0)
						grow = smoothstep(edge - 0.007, edge + 0.007, p.y)
						out = 0.0105 + 0.004 * smoothstep(0.0, 0.1, p.y) + 0.005 * g
						if what == 3:
							out += 0.012 * smoothstep(0.02, -0.08, p.y)
					2:
						grow = clampf(jaw * 1.4, 0, 1)
						out = 0.009 + 0.014 * smoothstep(-0.05, -0.1, p.y) + 0.005 * g
					4:
						var e2 := 0.05 + 0.2 * p.z * -0.12
						grow = smoothstep(e2 - 0.004, e2 + 0.004, p.y)
						out = 0.0165 + 0.012 * smoothstep(0.06, 0.12, p.y)
				p += n * lerpf(-0.009, out, grow)
				if what != 4:
					var sh := clampf(0.8 + g * 0.9, 0.35, 1.25)
					tint = Color(sh, sh, sh)
			st.set_color(tint)
			st.set_uv(Vector2(az * 0.08, p.y))
			st.set_smooth_group(0)
			st.add_vertex(p + Vector3(0, 0.105, 0))
	for r in range(rows):
		for c in range(cols):
			var a := r * (cols + 1) + c
			var b := a + cols + 1
			for j in [a, b + 1, a + 1, a, b, b + 1]:
				st.add_index(j)
	st.generate_normals()
	var m := st.commit()
	if what == 0:   # the neck and ears belong to it
		var parts: Array = [[m]]
		var white := func(mesh: ArrayMesh, c: Color) -> ArrayMesh:
			var arr := mesh.surface_get_arrays(0)
			var cl := PackedColorArray()
			cl.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			cl.fill(c)
			arr[Mesh.ARRAY_COLOR] = cl
			arr[Mesh.ARRAY_TANGENT] = null
			var o := ArrayMesh.new()
			o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			return o
		var neck: ArrayMesh = white.call(K.tube("pp_neck", [Vector3(0, -0.11, 0.012), Vector3(0, -0.05, 0.012), Vector3(0, 0.0, 0.01), Vector3(0, 0.05, 0.012)],
			[Vector2(0.062, 0.06), Vector2(0.053, 0.055), Vector2(0.051, 0.055), Vector2(0.05, 0.058)], Vector3.RIGHT, 16, 3), Color(0.95, 0.92, 0.9))
		parts.append([neck])
		for sx: float in [-1.0, 1.0]:
			var ear: ArrayMesh = white.call(K.tube("pp_ear%d" % int(sx), [Vector3(0.074 * sx, 0.082, 0.008), Vector3(0.079 * sx, 0.098, 0.012), Vector3(0.083 * sx, 0.117, 0.016), Vector3(0.081 * sx, 0.132, 0.014)],
				[Vector2(0.006, 0.0085), Vector2(0.006, 0.0125), Vector2(0.0055, 0.0155), Vector2(0.004, 0.0105)], Vector3.RIGHT, 10, 3), Color(0.98, 0.84, 0.8))
			parts.append([ear])
			# eyelids: a slice of a slightly bigger ball over the top of the eye, and a thin one under it
			var lid := SphereMesh.new()
			lid.radius = 0.0142
			lid.height = 0.0142
			lid.is_hemisphere = true
			lid.radial_segments = 18
			lid.rings = 6
			var la := ArrayMesh.new()
			la.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, lid.get_mesh_arrays())
			var ex := Vector3(0.031 * sx, 0.1185, -0.0685)
			parts.append([white.call(la, Color(0.8, 0.62, 0.57)), Transform3D(Basis(Vector3.RIGHT, 0.12) * Basis(Vector3.BACK, 0.1 * sx), ex + Vector3(0, 0.0035, 0))])
			parts.append([white.call(la, Color(0.86, 0.68, 0.63)), Transform3D(Basis(Vector3.RIGHT, PI - 0.1), ex + Vector3(0, -0.0062, 0.001))])
		m = _merge(key, parts)
	_heads[key] = m
	return m


## A hat on a head whose eyes are at (0, 0.1185, -0.0685): beanie, sheriff, cap, fur; granny and bun are hair.
static func hat_on(head: Node3D, hat: String, accent: Color, boot: Material = null, beard: Color = Color(0, 0, 0, 1), hm: StandardMaterial3D = null) -> void:
	if boot == null:
		boot = K.fabric("boots", 1, Color(0.06, 0.04, 0.028), Color(0.2, 0.13, 0.08), 0.66)
	if hm == null:
		hm = StandardMaterial3D.new()
		hm.albedo_color = Color(0.8, 0.79, 0.77)
		hm.roughness = 0.82
	match hat:
		"beanie":
			K.add(head, _cap_mesh(), K.fabric("kn_" + accent.to_html(false), 3, accent.darkened(0.45), accent.darkened(0.08), 0.97))
			K.add(head, _ring("pp_cuff", 0.083, 0.102, 0.0165, 0.168, -0.004, 0.14), K.fabric("kn_" + accent.to_html(false), 3, accent.darkened(0.45), accent.darkened(0.08), 0.97))
		"sheriff":
			var felt := cloth(Color(0.5, 0.38, 0.22), 0.1)
			K.add(head, _brim("pp_sbrim", 0.21, 0.235, 0.03), felt, Vector3(0, 0.185, 0))
			K.add(head, K.tube("pp_scrown", [Vector3(0, 0.0, 0), Vector3(0, 0.03, 0), Vector3(0, 0.09, 0), Vector3(0, 0.125, -0.004), Vector3(0, 0.13, -0.004)],
				[Vector2(0.092, 0.108), Vector2(0.093, 0.109), Vector2(0.08, 0.098), Vector2(0.055, 0.08), Vector2(0.03, 0.05)], Vector3.RIGHT, 20, 3), felt, Vector3(0, 0.18, 0.004))
			K.add(head, _ring("pp_sband", 0.0945, 0.1105, 0.012, 0.0, 0.0, 0.0), boot, Vector3(0, 0.2, 0.004))
		"cap":
			var capm := cloth(accent)
			K.add(head, _cap_mesh(), capm)
			K.add(head, _peak(), capm)
		"fur":
			var fur := K.fabric("furhat", 4, Color(0.13, 0.085, 0.05), Color(0.36, 0.26, 0.16), 1.0)
			K.add(head, _cap_mesh(), fur)
			K.add(head, _ring("pp_fcuff", 0.09, 0.108, 0.03, 0.165, -0.004, 0.1), fur)
			if beard.a <= 0.0:
				var bm: StandardMaterial3D = hm.duplicate()
				bm.albedo_color = Color(0.6, 0.58, 0.55)
				K.add(head, _head_mesh(2), bm)
		"granny", "bun":
			var at := Vector3(0, 0.15, 0.125) if hat == "granny" else Vector3(0, 0.205, 0.085)
			Mats.ball(head, 0.052, at, hm, Vector3(1.0, 0.92, 0.85), 14)


## The top of a woolly hat or cap alone, without the old head it was made on.
static func _cap_mesh() -> ArrayMesh:
	if _heads.has("cap_only"):
		return _heads["cap_only"]
	var arr := _head_mesh(4).surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for q in range(0, idx.size(), 3):
		if minf(v[idx[q]].y, minf(v[idx[q + 1]].y, v[idx[q + 2]].y)) > 0.146:
			keep.append_array([idx[q], idx[q + 1], idx[q + 2]])
	arr[Mesh.ARRAY_INDEX] = keep
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_heads["cap_only"] = m
	return m
