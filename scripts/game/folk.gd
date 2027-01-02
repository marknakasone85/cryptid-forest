extends RefCounted
## People: the townsfolk, you and your friends. Shaped, dressed and dyed by tools/people/ (from MakeHuman's free CC0
## human) and kept in art/people/. They face -Z. person() gives the joints the game turns, as people.gd always has;
## folk_rig.gd bends the skin and clothes with them.

const RIG := preload("res://scripts/game/folk_rig.gd")
const OLD := preload("res://scripts/game/people.gd")   # hats, scarf and shawl
const DIR := "res://art/people/"

static var _mats := {}
static var _res := {}


static func _load(n: String) -> Resource:
	if not _res.has(n):
		_res[n] = load(DIR + n + ".res") if ResourceLoader.exists(DIR + n + ".res") else null
	return _res[n]


static func has(who: String) -> bool:
	if Settings.has_arg("old-people"):   # (tests: how it was before, for comparing speed)
		return false
	return ResourceLoader.exists(DIR + "pp_%s_body.res" % who)


static func info(who: String) -> Dictionary:
	return (_load("pp_%s_body" % who) as ArrayMesh).get_meta("info")


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## o: coat (Color: what "armor" cloth is dyed), accent (Color: scarf and hat)
static func person(who: String, o: Dictionary = {}) -> Dictionary:
	var inf := info(who)
	var J: Dictionary = inf["joints"]
	var root := Node3D.new()
	var legs: Array = []
	var knees: Array = []
	var arms: Array = []
	var elbows: Array = []
	var wrists: Array = []
	for s: String in ["l", "r"]:
		var hip := Node3D.new()
		hip.position = _v(J["thigh_" + s])
		root.add_child(hip)
		var knee := Node3D.new()
		knee.name = "Knee"
		knee.position = _v(J["calf_" + s]) - hip.position
		hip.add_child(knee)
		legs.append(hip)
		knees.append(knee)
	var torso := Node3D.new()
	torso.position = Vector3(0, lerpf(_v(J["thigh_l"]).y, _v(J["arm_l"]).y, 0.62), 0)
	torso.scale = Vector3(1, 1, 0.75)   # (bandages and wounds have always been made for this)
	root.add_child(torso)
	for s: String in ["l", "r"]:
		var sh := Node3D.new()
		sh.position = _v(J["arm_" + s])
		root.add_child(sh)
		var el := Node3D.new()
		el.name = "Elbow"
		el.position = _v(J["fore_" + s]) - sh.position
		sh.add_child(el)
		var fore := Node3D.new()
		el.add_child(fore)
		var hand := Node3D.new()   # (get_child(1): hidden while they hold something)
		hand.name = "Hand"
		el.add_child(hand)
		var w := _v(J["wrist_" + s]) - _v(J["fore_" + s])
		el.set_meta("low", w.length())
		arms.append(sh)
		elbows.append(el)
		wrists.append(w)
	var eye_l := _v(inf["eyes"]["l"])
	var eye_r := _v(inf["eyes"]["r"])
	var head := Node3D.new()
	head.position = (eye_l + eye_r) * 0.5 - Vector3(0, 0.1185, -0.0685)
	root.add_child(head)

	var sk := Skeleton3D.new()
	root.add_child(sk)
	var follow := {"hips": [root, _v(J["thigh_l"]) * Vector3(0, 1, 1)], "chest": [root, _v(J["arm_l"]) * Vector3(0, 1, 1) - Vector3(0, 0.12, 0)], "neck": [root, _v(J["neck"])],
		"head": [head, head.position], "arm_l": [arms[0], _v(J["arm_l"])], "fore_l": [elbows[0], _v(J["fore_l"])], "hand_l": [elbows[0], _v(J["wrist_l"])],
		"arm_r": [arms[1], _v(J["arm_r"])], "fore_r": [elbows[1], _v(J["fore_r"])], "hand_r": [elbows[1], _v(J["wrist_r"])],
		"thigh_l": [legs[0], _v(J["thigh_l"])], "calf_l": [knees[0], _v(J["calf_l"])], "thigh_r": [legs[1], _v(J["thigh_r"])], "calf_r": [knees[1], _v(J["calf_r"])]}
	var rig: Node3D = RIG.new()
	for b: String in inf["bones"]:
		var i := sk.add_bone(b)
		var at: Vector3 = follow[b][1]
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, at))
		sk.set_bone_pose_position(i, at)
		var n: Node3D = follow[b][0]
		rig.nodes.append(n)
		rig.rests.append(Transform3D(Basis.IDENTITY, wrists[0 if b == "hand_l" else 1] if b.begins_with("hand") else (at if n == root else Vector3.ZERO)))
	var skin := sk.create_skin_from_rest_transforms()
	var body := MeshInstance3D.new()
	body.mesh = _load("pp_%s_body" % who)
	var face := MeshInstance3D.new()
	face.mesh = _face(who)
	for mi: MeshInstance3D in [body, face]:
		mi.skin = skin
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.custom_aabb = AABB(Vector3(-1.1, -0.4, -1.1), Vector3(2.2, 2.6, 2.2))
		for s in range(mi.mesh.get_surface_count()):
			mi.set_surface_override_material(s, _material((mi.mesh as ArrayMesh).surface_get_name(s), inf, o))
	var em := _load("pp_%s_eyes" % who) as ArrayMesh
	for s in range(2):
		var e := MeshInstance3D.new()
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, em.surface_get_arrays(s))
		e.mesh = one
		e.material_override = _material("eye", inf, o)
		e.position = (eye_l if s == 0 else eye_r) - head.position
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(e)
		rig.eyes.append(e)
	rig.bones = sk
	rig.root = root
	rig.head = head
	rig.face = face
	rig.body = body
	rig.hands = [[sk.find_bone("hand_l"), (elbows[0] as Node3D).get_child(1)], [sk.find_bone("hand_r"), (elbows[1] as Node3D).get_child(1)]]
	root.add_child(rig)
	_extras(root, head, torso, inf, o)
	return {"root": root, "legs": legs, "arms": arms, "head": head, "torso": torso, "kind": "human", "hand": arms[1], "knees": knees, "elbows": elbows, "life": rig, "who": who}


## Hat, scarf, badge, Granny Nell's shawl and long skirt.
static func _extras(root: Node3D, head: Node3D, torso: Node3D, inf: Dictionary, o: Dictionary) -> void:
	var J: Dictionary = inf["joints"]
	var accent: Color = o.get("accent", Color.WHITE)
	var hat := str(inf.get("hat", ""))
	if hat != "" and hat != "sheriff":   # (hers is a real one, part of her)
		var on := Node3D.new()
		on.name = "Hat"
		head.add_child(on)
		var crown := float(inf["top"]) - head.position.y      # (theirs against the 0.223 the hats were made on)
		var k := clampf(crown / 0.223, 0.9, 1.15)
		# snug and low on the forehead; the crown a little flatter than a woolly hat's
		on.scale = Vector3(k * 1.06, k * (0.86 if hat == "cap" else 0.94), k * 1.06)
		on.position = Vector3(0, 0.1185 * k * (1.0 - on.scale.y / k) + {"cap": -0.004, "sheriff": -0.026, "fur": -0.006, "beanie": -0.002}.get(hat, 0.0), 0.004)
		OLD.hat_on(on, hat, Color(str(inf["cap"])) if inf.has("cap") else accent)
	if o.has("accent"):   # a knitted scarf in your own colour, so friends can tell who's who
		var sc := MeshInstance3D.new()
		sc.mesh = OLD._scarf()
		sc.material_override = OLD.K.fabric("kn_" + accent.to_html(false), 3, accent.darkened(0.45), accent.darkened(0.08), 0.97)
		root.add_child(sc)
		var nk := _v(J["neck"])
		sc.scale = Vector3(1.04, 1.0, 1.1)
		sc.position = Vector3(0, nk.y + 0.012 - 1.6, nk.z * 0.6 + 0.004)
	if bool(inf.get("badge", false)):
		var b := MeshInstance3D.new()
		b.mesh = _star()
		var gold := StandardMaterial3D.new()
		gold.albedo_color = Color(0.83, 0.64, 0.25)
		gold.metallic = 0.85
		gold.roughness = 0.32
		b.material_override = gold
		root.add_child(b)
		var sh := _v(J["arm_l"])
		b.position = Vector3(sh.x * 0.56, sh.y - 0.105, sh.z - 0.152)
		b.rotation = Vector3(-0.16, 0.22, 0)
	if bool(inf.get("granny", false)):
		var g := Node3D.new()
		root.add_child(g)
		var k2 := _v(J["arm_l"]).y / 1.515
		g.scale = Vector3(k2 * 1.0, k2, k2 * 1.12)
		g.position.z = _v(J["arm_l"]).z * 0.9
		OLD.granny(g)


## From now on every limb follows only its own joint, so it can come off (the death scenes).
static func cut(rig: Dictionary) -> void:
	var life = rig.get("life")
	if life == null or life.has_meta("cut"):
		return
	life.set_meta("cut", true)
	for pair: Array in [[life.body, "body"], [life.face, "face"]]:
		var mi: MeshInstance3D = pair[0]
		var key := "cut_%s_%s" % [rig["who"], pair[1]]
		if not _res.has(key):
			var src := mi.mesh as ArrayMesh
			var sets: Array = (_load("pp_%s_%s" % [rig["who"], pair[1]]) as ArrayMesh).get_meta("cut")
			var m := ArrayMesh.new()
			m.blend_shape_mode = src.blend_shape_mode
			for i in range(src.get_blend_shape_count()):
				m.add_blend_shape(src.get_blend_shape_name(i))
			for s in range(src.get_surface_count()):
				var arr := src.surface_get_arrays(s)
				var bi: PackedByteArray = sets[s][0]
				var bw: PackedByteArray = sets[s][1]
				var n := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 4
				var bones := PackedInt32Array()
				var weights := PackedFloat32Array()
				bones.resize(n)
				weights.resize(n)
				var o := bi.size()
				for i in range(n):   # (a beard's layers are the same corners over again)
					bones[i] = bi[i % o]
					weights[i] = bw[i % o] / 255.0
				arr[Mesh.ARRAY_BONES] = bones
				arr[Mesh.ARRAY_WEIGHTS] = weights
				var shp := src.surface_get_blend_shape_arrays(s)
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, shp)
				m.surface_set_name(s, src.surface_get_name(s))
			_res[key] = m
		mi.mesh = _res[key]


static func _star() -> ArrayMesh:
	if not _res.has("star"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		for i in range(10):
			var a := PI * 0.5 + TAU * i / 10.0
			var b := PI * 0.5 + TAU * (i + 1) / 10.0
			var ra := 0.026 if i % 2 == 0 else 0.0115
			var rb := 0.026 if i % 2 == 1 else 0.0115
			st.add_vertex(Vector3(0, 0, -0.007))
			st.add_vertex(Vector3(cos(a) * ra, sin(a) * ra, 0))
			st.add_vertex(Vector3(cos(b) * rb, sin(b) * rb, 0))
			st.add_vertex(Vector3(0, 0, -0.007))
			st.add_vertex(Vector3(cos(b) * rb, sin(b) * rb, 0))
			st.add_vertex(Vector3(cos(a) * ra, sin(a) * ra, 0))
		st.generate_normals()
		_res["star"] = st.commit()
	return _res["star"]


## Their face, with the beard's skin repeated in layers for the hairs (fewer on simpler graphics).
static func _face(who: String) -> ArrayMesh:
	var key := "face_" + who
	if _res.has(key):
		return _res[key]
	var src := _load("pp_%s_face" % who) as ArrayMesh
	var at := -1
	for s in range(src.get_surface_count()):
		if src.surface_get_name(s) == "beard":
			at = s
	if at < 0:
		_res[key] = src
		return src
	var m := ArrayMesh.new()
	m.blend_shape_mode = src.blend_shape_mode
	for i in range(src.get_blend_shape_count()):
		m.add_blend_shape(src.get_blend_shape_name(i))
	for s in range(src.get_surface_count()):
		var arr := src.surface_get_arrays(s)
		var shp := src.surface_get_blend_shape_arrays(s)
		if s == at:
			var layers := 12 if Settings.quality >= 2 else (8 if Settings.quality == 1 else 4)
			var n := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var one: Array = arr.duplicate(true)
			var ones := shp.duplicate(true)
			var h := PackedVector2Array()
			var idx := PackedInt32Array()
			for q in range(layers):
				var add := PackedVector2Array()
				add.resize(n)
				add.fill(Vector2((q + 0.5) / layers, 0.0))
				h.append_array(add)
				for i: int in one[Mesh.ARRAY_INDEX]:
					idx.append(i + q * n)
				if q > 0:
					for a in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
						arr[a].append_array(one[a])
					for b in range(shp.size()):
						shp[b][Mesh.ARRAY_VERTEX].append_array(ones[b][Mesh.ARRAY_VERTEX])
						shp[b][Mesh.ARRAY_NORMAL].append_array(ones[b][Mesh.ARRAY_NORMAL])
			arr[Mesh.ARRAY_TEX_UV2] = h
			arr[Mesh.ARRAY_INDEX] = idx
			arr[Mesh.ARRAY_TANGENT] = null
			for b in range(shp.size()):
				shp[b][Mesh.ARRAY_TANGENT] = null
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, shp)
		m.surface_set_name(s, src.surface_get_name(s))
	_res[key] = m
	return m


## Everybody is drawn with two shaders: SOLID (skin, cloth, shoes) and CUTOUT (hair, brows, lashes, eyes, beards).
## Each one more would be another long wait the first time the game starts on a Mac.
static func _material(part: String, inf: Dictionary, o: Dictionary) -> Material:
	var tex: String = str(inf["tex"].get("eye_l" if part == "eye" else part, ""))
	var coat: Color = o.get("coat", Color.WHITE)
	var own := ""
	match part:
		"wear": own = coat.to_html(false)
		"skin", "hands": own = str(inf.get("tan", 0.0))
		"brow": own = str(inf.get("hcol", ""))
		"beard": own = "%s %s" % [inf.get("beard", ""), inf.get("beard_len", 1.0)]
	var key := "%s|%s|%s" % ["skin" if part == "hands" else part, tex, own]
	if _mats.has(key):
		return _mats[key]
	var solid := part in ["skin", "hands", "wear", "shoes", "hat"]
	var m := ShaderMaterial.new()
	m.shader = _shader("solid", SOLID) if solid else _shader("cutout", CUTOUT)
	if tex != "":
		m.set_shader_parameter("pic", _load(tex))
	match part:
		"skin", "hands":
			m.set_shader_parameter("tint", Color(0.93, 0.88, 0.84).lerp(Color(0.80, 0.64, 0.52), float(inf.get("tan", 0.0))))
			m.set_shader_parameter("rough", 0.56)
			m.set_shader_parameter("shine", 0.38)
			m.set_shader_parameter("glow_in", 0.16)
		"wear":
			m.set_shader_parameter("folds", _load(str(inf["normal"])))
			m.set_shader_parameter("fold", 1.0)
			m.set_shader_parameter("coat", coat)
			m.set_shader_parameter("rough", 0.93)
			m.set_shader_parameter("shine", 0.18)
		"shoes", "hat":
			m.set_shader_parameter("rough", 0.75)
			m.set_shader_parameter("shine", 0.3)
		"hair":
			m.set_shader_parameter("rough", 0.62)
			m.set_shader_parameter("shine", 0.3)
		"brow", "lash":
			m.set_shader_parameter("rough", 0.9)
			m.set_shader_parameter("soft", 1.0)
			if part == "brow":
				m.set_shader_parameter("tint", Color(str(inf.get("hcol", "#ffffff"))).lightened(0.15))
		"eye":
			m.set_shader_parameter("tint", Color(0.86, 0.84, 0.82))
			m.set_shader_parameter("rough", 0.07)
			m.set_shader_parameter("shine", 0.6)
		"beard":
			m.set_shader_parameter("beard", 1.0)
			m.set_shader_parameter("tint", Color(str(inf["beard"])))
			m.set_shader_parameter("len", 0.012 * float(inf.get("beard_len", 1.0)))
			m.set_shader_parameter("rough", 0.8)
			m.set_shader_parameter("shine", 0.2)
	_mats[key] = m
	return m


static func _shader(key: String, code: String) -> Shader:
	if not _mats.has("_" + key):
		var s := Shader.new()
		s.code = code
		_mats["_" + key] = s
	return _mats["_" + key]


const SOLID := """
shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D pic : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D folds : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 coat : source_color = vec3(1.0);
uniform float rough = 0.8;
uniform float shine = 0.3;
uniform float glow_in = 0.0;     // how far light gets into it (skin)
uniform float fold = 0.0;        // cloth has its own folds
void fragment() {
	vec4 c = texture(pic, UV);
	ALBEDO = c.rgb * tint * mix(coat * 1.25, vec3(1.0), step(0.75, c.a));   // the half see-through part of a coat's picture gets dyed
	NORMAL_MAP = texture(folds, UV).xyz;
	NORMAL_MAP_DEPTH = fold;
	ROUGHNESS = rough;
	SPECULAR = shine;
	SSS_STRENGTH = glow_in;
}
"""

## Hair, brows, lashes and eyes: cut out along their picture. A beard: dots on every layer of the jaw's skin, thinner
## and fewer the further out, leaning together in locks.
const CUTOUT := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D pic : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float rough = 0.6;
uniform float shine = 0.3;
uniform float edge = 0.42;
uniform float soft = 0.0;        // fine hairs (brows, lashes) thin out in dots too small to see
uniform float beard = 0.0;
uniform float len = 0.014;
float hash(vec2 q) { return fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	if (beard > 0.5) {
		vec3 down = normalize((inverse(MODEL_MATRIX) * vec4(0.0, -1.0, 0.0, 0.0)).xyz);
		float h = UV2.x;
		vec3 grow = NORMAL * (1.0 - 0.45 * h) + down * (0.55 + 0.9 * COLOR.g) * h;
		VERTEX += grow * len * (1.0 + 1.3 * COLOR.g) * smoothstep(0.0, 0.6, COLOR.r) * h + NORMAL * 0.0005;
	}
}
void fragment() {
	ROUGHNESS = rough;
	SPECULAR = shine;
	vec4 c = texture(pic, UV);
	if (beard > 0.5) {
		float h = UV2.x;
		float k = COLOR.r;
		vec2 g = UV * vec2(900.0, 700.0);
		vec2 lock = floor(UV * vec2(130.0, 90.0));
		g += (vec2(hash(lock), hash(lock + 7.0)) - 0.5) * 2.2 * h;
		vec2 cell = floor(g);
		float r = hash(cell);
		float tall = mix(0.35, 1.0, r) * smoothstep(0.02, 0.5, k + (hash(cell + 3.0) - 0.5) * 0.3);
		float far = clamp(length(fwidth(g)) * 0.7, 0.0, 1.0);
		float thick = mix(0.62 * (1.0 - h / max(tall, 0.01)) + 0.1, 0.8, far);
		if (h > tall || length(fract(g) - 0.5) > thick) discard;
		ALBEDO = tint * mix(0.32, 1.15, h) * (0.75 + 0.5 * r) * (0.85 + 0.3 * hash(lock));
	} else {
		float dots = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (c.a < mix(edge, 0.12 + 0.86 * dots, soft)) discard;
		ALBEDO = c.rgb * tint;
	}
}
"""
