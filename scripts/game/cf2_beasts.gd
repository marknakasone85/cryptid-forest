extends RefCounted
## Cryptid Forest 2's new bodies, built in code like beasts.gd (sculpted parts, fur shells, glowing eyes):
## the Sheepsquatch, the Snallygaster, the knockers (friends), the Rawhead's eyes in the water, and the
## clue that the Sheepsquatch is close: white wool caught on a barbed-wire fence post.
## Creatures face +Z and stand on y = 0. Shared by preload (no class_name: exported builds can miss them).

const S := preload("res://scripts/game/sculpt.gd")
const B := preload("res://scripts/game/beasts.gd")


static func build(type: String, variant: int = 0) -> Dictionary:
	match type:
		"sheepsquatch": return sheepsquatch()
		"snallygaster": return snallygaster()
		"knocker": return knocker(variant)
	return {}


## A thin rod from a to b (wire, a wing bone): a cylinder turned to lie along the line.
static func _rod(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material, seg: int = 5) -> MeshInstance3D:
	var mi := Mats.cyl(parent, r, r, maxf(a.distance_to(b), 0.001), (a + b) * 0.5, mat, Vector3.ZERO, seg)
	var y := (b - a).normalized()
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
	return mi


# ------------------------------------------------------------------ the Sheepsquatch
## The Sheepsquatch (West Virginia): 2.5 m, walking upright, a barrel of a body under filthy, matted wool with a
## bare patch where its ribs show, a long goat's skull of a face with the hide shrunk onto it, amber eyes with a
## goat's sideways pupils, yellow fangs, hanging ears (one torn), ridged ram's horns (one snapped), a bloody
## beard, arms ending in three thick black-clawed fingers, and goat legs with cloven hooves.
static func sheepsquatch() -> Dictionary:
	var root := Node3D.new()
	var wool := B.clay({"len": 0.1, "density": 150.0, "droop": 0.35, "clump": 17.0, "bump": 0.6, "rough": 1.0})
	var hide := B.clay({"bump": 0.7, "grain": 7.0}, false)
	var body := B._joint(root, Vector3.ZERO)
	B._c(body, "ss_torso", wool)
	var head := B._joint(body, Vector3(0, 2.3, 0.26))
	B._c(head, "ss_head", wool)
	B._spike(B._c(head, "ss_horns", hide))
	var jaw := B._joint(head, Vector3(0, -0.06, 0.02))
	B._c(jaw, "ss_jaw", wool)
	var ey := B._eyeballs(head, "bar", Color(1.0, 0.62, 0.14), Color(0.55, 0.36, 0.12), Vector3(0.0735, 0.0435, 0.0975), 0.024, 0.55)
	var skull := B._skull(head, 0.17, Vector3(0, -0.01, 0.1), Vector3(0.95, 0.95, 1.4))
	var ar := B._clay_limbs(body, "ss_arm", Vector3(0.46, 1.96, 0.04), Vector3(0, -0.56, 0.02), wool)
	var lg := B._clay_limbs(body, "ss_leg", Vector3(0.18, 1.04, 0.0), Vector3(0, -0.46, 0.08), wool, hide)
	return {"root": root, "body": body, "head": head, "legs": lg[0], "shins": lg[1], "arms": ar[0],
		"forearms": ar[1], "eyes": ey[0], "balls": ey[1], "jaw": jaw, "kind": "biped", "head_h": 2.3, "skull": skull}


# ------------------------------------------------------------------ the Snallygaster
## The Snallygaster (Maryland's mountains): a huge flying reptile-bird, 9 m from wing tip to wing tip. Dark
## green-grey scales, a ridge of black spines, a shaggy ruff of feathers round the neck, torn leathery bat wings on
## long finger bones, a long tail with a spade at the end, two thick legs with hooked talons, and a long, hooked
## beak crammed with teeth under ONE big glowing eye in the middle of its head (its head shot; a searchlight in it dazzles it). Its lower beak opens
## (rig "jaw") when it screams like a steam whistle; an eyelid (rig "lid") shuts it when it sleeps or is
## dazzled. Rig kind "moth" (legs tuck up in flight); its wings are "sg_wings", animated by the creature.
static func snallygaster() -> Dictionary:
	var root := Node3D.new()
	var scales := S.skin(Color(0.13, 0.15, 0.12), 0.55, 2.6, 0.05)
	var look := B.bare(scales)
	var claw := Mats.solid(Color(0.07, 0.06, 0.05), 0.35)
	var mem := (S.skin(Color(0.24, 0.14, 0.11), 0.75, 1.2) as StandardMaterial3D).duplicate() as StandardMaterial3D
	mem.cull_mode = BaseMaterial3D.CULL_DISABLED
	mem.backlight_enabled = true   # thin leather: a dull red glow through it against the sky
	mem.backlight = Color(0.4, 0.12, 0.05)
	var hide := B.clay({"len": 0.13, "density": 120.0, "droop": 0.9, "clump": 18.0, "bump": 0.8, "grain": 4.0})
	var bare := B.clay({"bump": 0.8, "grain": 4.0}, false)
	var body := B._joint(root, Vector3(0, 1.35, 0))
	B._c(body, "sn_torso", hide)
	# the tail: a pivot so it can sway (Creature._animate swings rig "tail")
	var tail := Node3D.new()
	tail.position = Vector3(0, 0.05, -0.85)
	body.add_child(tail)
	B._p(tail, "sg_tail", B._v3([0, 0, 0, 0, -0.1, -0.65, 0, -0.2, -1.35, 0, -0.25, -2.05, 0, -0.23, -2.55]),
		B._v2([0.26, 0.24, 0.18, 0.16, 0.11, 0.1, 0.06, 0.06, 0.02, 0.02]), look, Vector3.ZERO, Vector3.ZERO, 12)
	Mats.ball(tail, 1.0, Vector3(0, -0.23, -2.65), mem, Vector3(0.3, 0.025, 0.24), 10)
	var head := Node3D.new()
	head.position = Vector3(0, 1.0, 1.55)
	body.add_child(head)
	B._c(head, "sn_head", bare)
	# its lower beak
	var jaw := B._joint(head, Vector3(0, -0.07, 0.2))
	B._c(jaw, "sn_jaw", bare)
	# ONE big eye in the middle of its head, sunk under a heavy brow, with a snake's pupil
	var ey := B._eyeballs(head, "slit", Color(1.0, 0.7, 0.16), Color(0.75, 0.45, 0.1), Vector3(0, 0.12, 0.192), 0.086, 0.0, Vector3(1.0, 0.92, 0.8))
	var em: StandardMaterial3D = ey[0]
	em.emission_energy_multiplier = 3.0
	var lid := Mats.ball(head, 0.096, Vector3(0, 0.12, 0.205), scales, Vector3(1.05, 0.95, 0.76), 12)
	lid.visible = false
	var l := OmniLight3D.new()   # the eye's own glow on its beak and the ground under it
	l.light_color = Color(1.0, 0.75, 0.3)
	l.light_energy = 0.8
	l.omni_range = 6.0
	l.position = Vector3(0, 0.12, 0.45)
	head.add_child(l)
	var skull := Mats.ball(head, 0.24, Vector3(0, 0.06, 0.12), scales, Vector3(1.0, 0.9, 1.35))
	skull.visible = false
	# bird legs: the thigh forward, the shin back, three talons forward and one behind
	var lg := B._clay_limbs(body, "sn_leg", Vector3(0.3, -0.05, -0.1), Vector3(0, -0.62, 0.22), bare)
	var wings: Array = []
	for sx: float in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(sx * 0.38, 0.3, 0.55)
		body.add_child(piv)
		_sg_wing(piv, sx, mem, scales, claw)
		wings.append(piv)
	return {"root": root, "body": body, "head": head, "legs": lg[0], "shins": lg[1], "arms": [], "wings": [], "sg_wings": wings,
		"eyes": em, "balls": ey[1], "kind": "moth", "head_h": 2.35, "light": l, "air": false, "wing_k": 0.0, "flap_amp": 0.0, "flap_ph": 0.0,
		"pitch": 0.0, "skull": skull, "jaw": jaw, "lid": lid, "tail": tail}


## One leathery wing on its shoulder pivot, spreading along +X (sx 1) or -X: the arm bone to the elbow and
## the wrist, three long finger bones fanning back from the wrist, a hooked thumb claw, and the skin between
## them, sagging a little, its trailing edge scalloped between the finger tips and back to the body.
static func _sg_wing(piv: Node3D, sx: float, mem: Material, bone: Material, claw: Material) -> void:
	var side := "L" if sx < 0 else "R"
	var elbow := Vector3(sx * 1.35, 0.08, 0.3)
	var wrist := Vector3(sx * 2.6, 0.04, 0.12)
	var tips := [Vector3(sx * 4.3, -0.02, -0.25), Vector3(sx * 3.9, -0.04, -1.05), Vector3(sx * 3.0, -0.04, -1.6)]
	var root_back := Vector3(sx * 0.15, -0.05, -1.4)
	S.part(piv, S.tube("sg_arm" + side, [Vector3.ZERO, elbow, wrist], [Vector2(0.11, 0.09), Vector2(0.07, 0.06), Vector2(0.05, 0.045)], 8, 3), bone)
	for i in range(3):
		var tip: Vector3 = tips[i]
		S.part(piv, S.tube("sg_finger%d%s" % [i, side], [wrist, wrist.lerp(tip, 0.5) + Vector3(0, 0.04, 0), tip],
			[Vector2(0.04, 0.035), Vector2(0.025, 0.022), Vector2(0.008, 0.008)], 6, 2), bone)
	B._spike(Mats.cyl(piv, 0.0, 0.035, 0.2, wrist + Vector3(0, 0.07, 0.1), claw, Vector3(-0.6, 0, -sx * 0.3), 5))
	# the skin: a fan of triangles round a point inside the wing
	var mid := Vector3(sx * 1.9, -0.1, -0.5)
	var rim: Array = [Vector3(0, 0, 0.1), elbow + Vector3(0, 0, 0.05), wrist + Vector3(0, 0, 0.04), tips[0]]
	rim.append((tips[0] as Vector3).lerp(tips[1], 0.5).lerp(mid, 0.22))
	rim.append(tips[1])
	rim.append((tips[1] as Vector3).lerp(tips[2], 0.5).lerp(mid, 0.22))
	rim.append(tips[2])
	rim.append((tips[2] as Vector3).lerp(root_back, 0.5).lerp(mid, 0.3))
	rim.append(root_back)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rim.size()):
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % rim.size()]
		for p: Vector3 in [mid, a, b] if sx > 0.0 else [mid, b, a]:
			st.set_uv(Vector2(p.x, p.z))
			st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mem
	piv.add_child(mi)


# ------------------------------------------------------------------ the knockers (friends)
## A knocker: a little old miner from long, long ago, about a metre tall: a kind, ruddy face with a big nose,
## bushy eyebrows and a long grey beard, a soft miner's cap with a little lamp burning on the front, a patched
## coat and leather apron, and a pick. Friendly dark eyes (no monster glow). "lamp" is its cap lamp's light.
static func knocker(variant: int = 0) -> Dictionary:
	var root := Node3D.new()
	var coats := [Color(0.2, 0.22, 0.26), Color(0.26, 0.2, 0.15), Color(0.18, 0.22, 0.18)]
	var cloth := B.bare(S.skin(coats[variant % coats.size()], 0.95, 0.9))
	var apron := B.bare(S.skin(Color(0.28, 0.18, 0.1), 0.6, 0.7))
	var skin_m := S.skin(Color(0.66, 0.47, 0.38), 0.7, 0.7, 0.15)
	var skin := B.bare(skin_m)
	var beard := B.furry({"base": Color(0.68, 0.67, 0.64), "back": Color(0.6, 0.6, 0.58), "len": 0.035, "density": 260.0, "droop": 1.0})
	var leather := B.bare(S.skin(Color(0.12, 0.08, 0.05), 0.6, 0.6))
	var body := Node3D.new()
	root.add_child(body)
	B._p(body, "kn_torso", B._v3([0, 0.36, 0, 0, 0.5, 0.01, 0, 0.65, 0.02, 0, 0.78, 0.0, 0, 0.85, 0.0]),
		B._v2([0.19, 0.16, 0.22, 0.19, 0.21, 0.17, 0.18, 0.14, 0.09, 0.09]), cloth, Vector3.ZERO, Vector3.ZERO, 16)
	B._p(body, "kn_apron", B._v3([0, 0.3, 0.12, 0, 0.5, 0.17, 0, 0.7, 0.15]), B._v2([0.15, 0.03, 0.17, 0.035, 0.13, 0.03]), apron, Vector3.ZERO, Vector3.ZERO, 10)
	var head := Node3D.new()
	head.position = Vector3(0, 0.93, 0.03)
	body.add_child(head)
	B._p(head, "kn_head", B._v3([0, -0.08, 0.0, 0, 0.0, 0.0, 0, 0.1, -0.01]), B._v2([0.1, 0.1, 0.12, 0.12, 0.1, 0.11]), skin)
	Mats.ball(head, 0.045, Vector3(0, -0.01, 0.12), skin_m, Vector3(0.9, 1.0, 1.0))   # a big round nose
	for sx: float in [-1.0, 1.0]:
		Mats.ball(head, 0.03, Vector3(sx * 0.05, -0.035, 0.09), skin_m, Vector3(1.0, 0.8, 0.7))   # apple cheeks
		B._p(head, "kn_brow%s" % ("L" if sx < 0 else "R"), B._v3([sx * 0.02, 0.05, 0.1, sx * 0.075, 0.055, 0.09]), B._v2([0.012, 0.01, 0.014, 0.012]), beard, Vector3.ZERO, Vector3.ZERO, 6)
	B._p(head, "kn_beard", B._v3([0, -0.05, 0.07, 0, -0.17, 0.11, 0, -0.32, 0.1, 0, -0.42, 0.05]), B._v2([0.1, 0.05, 0.1, 0.055, 0.075, 0.045, 0.02, 0.02]), beard, Vector3.ZERO, Vector3.ZERO, 12)
	B._p(head, "kn_tache", B._v3([-0.06, -0.045, 0.1, 0, -0.035, 0.115, 0.06, -0.045, 0.1]), B._v2([0.015, 0.012, 0.02, 0.016, 0.015, 0.012]), beard, Vector3.ZERO, Vector3.ZERO, 8)
	var em := B._eyes(head, Color(0.16, 0.12, 0.08), 0.25, 0.038, Vector3(0, 0.025, 0.1), 0.014)   # kind dark eyes, a twinkle
	# the soft cap and its lamp
	var cap := B.bare(S.skin(Color(0.14, 0.13, 0.12), 0.9, 0.8))
	B._p(head, "kn_cap", B._v3([0, 0.06, 0.0, 0, 0.13, -0.01, 0, 0.18, -0.03]), B._v2([0.125, 0.13, 0.12, 0.12, 0.07, 0.07]), cap)
	var brim := Mats.cyl(head, 0.13, 0.13, 0.015, Vector3(0, 0.07, 0.04), cap["skin"], Vector3(0.12, 0, 0), 14)
	brim.scale = Vector3(1.0, 1.0, 1.15)
	var brass := Mats.solid(Color(0.62, 0.48, 0.22), 0.35, 0.8)
	Mats.cyl(head, 0.022, 0.026, 0.06, Vector3(0, 0.13, 0.12), brass, Vector3(PI * 0.5, 0, 0), 8)
	Mats.cyl(head, 0.035, 0.03, 0.012, Vector3(0, 0.13, 0.152), brass, Vector3(PI * 0.5, 0, 0), 10)
	Mats.ball(head, 0.022, Vector3(0, 0.13, 0.16), Mats.glow(Color(1.0, 0.82, 0.45), 6.0), Vector3(1.0, 1.0, 0.5), 8)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.5)
	lamp.light_energy = 1.4
	lamp.omni_range = 7.0
	lamp.shadow_enabled = false
	lamp.position = Vector3(0, 0.13, 0.25)
	head.add_child(lamp)
	var lims := B._biped_limbs(body, "kn",
		{"at": Vector3(0.09, 0.38, 0.0), "up_p": [0, 0.02, 0, 0, -0.17, 0.01], "up_r": [0.07, 0.07, 0.062, 0.062],
			"lo_p": [0, 0, 0, 0, -0.16, 0.0], "lo_r": [0.06, 0.06, 0.05, 0.05]},
		{"at": Vector3(0.23, 0.78, 0.0), "up_p": [0, 0.02, 0, 0, -0.2, 0.01], "up_r": [0.065, 0.065, 0.055, 0.055],
			"lo_p": [0, 0, 0, 0, -0.18, 0.02], "lo_r": [0.05, 0.05, 0.042, 0.042]},
		cloth, {},
		func(j: Node3D, end: Vector3) -> void:
			B._p(j, "kn_boot", B._v3([0, 0.0, -0.05, 0, -0.03, 0.05, 0, -0.035, 0.11]), B._v2([0.06, 0.05, 0.065, 0.04, 0.05, 0.03]), leather, end, Vector3.ZERO, 10),
		func(j: Node3D, end: Vector3) -> void:
			Mats.ball(j, 0.05, end + Vector3(0, -0.03, 0.0), skin_m))
	var pick := Node3D.new()   # over its shoulder, in its left hand
	(lims["forearms"][0] as Node3D).add_child(pick)
	pick.position = Vector3(0, -0.2, 0.04)
	Mats.cyl(pick, 0.014, 0.014, 0.55, Vector3(0, 0.18, 0), Mats.wood(Color(0.4, 0.28, 0.16)), Vector3.ZERO, 6)
	Mats.box(pick, Vector3(0.3, 0.035, 0.035), Vector3(0, 0.44, 0), Mats.solid(Color(0.36, 0.36, 0.38), 0.4, 0.8), Vector3(0, 0, 0.12))
	return {"root": root, "body": body, "head": head, "legs": lims["legs"], "shins": lims["shins"], "arms": lims["arms"],
		"forearms": lims["forearms"], "eyes": em, "kind": "biped", "head_h": 0.93, "lamp": lamp}


# ------------------------------------------------------------------ the Rawhead's eyes
## The Rawhead, the old bogeyman of still, deep water, as much as anyone ever sees of it: two glowing eyes just
## above the water and the dark, wet top of a head under them. Faces +Z. "eyes" is their material, "lids" the
## two eyelids (scaled to blink), "light" their glow on the water.
static func rawhead_eyes() -> Dictionary:
	var root := Node3D.new()
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.035, 0.045, 0.04)
	wet.roughness = 0.12
	wet.metallic_specular = 0.9
	Mats.ball(root, 0.42, Vector3(0, -0.3, -0.12), wet, Vector3(1.35, 0.62, 1.2), 14)
	Mats.ball(root, 0.12, Vector3(0, 0.0, 0.16), wet, Vector3(2.2, 0.55, 1.0), 10)   # a heavy brow
	var em := Mats.unique_glow(Color(0.8, 1.0, 0.35), 4.0)
	var lids: Array = []
	for sx: float in [-1.0, 1.0]:
		var e := Mats.ball(root, 0.055, Vector3(sx * 0.15, 0.02, 0.2), em, Vector3(1.25, 0.7, 0.8), 10)
		lids.append(e)
	var l := OmniLight3D.new()
	l.light_color = Color(0.75, 1.0, 0.4)
	l.light_energy = 0.9
	l.omni_range = 4.5
	l.position = Vector3(0, 0.1, 0.5)
	root.add_child(l)
	return {"root": root, "eyes": em, "lids": lids, "light": l}


# ------------------------------------------------------------------ wool on the barbed wire
## The Sheepsquatch's calling card: a short, grey, weathered fence post leaning a little, with two strands of
## rusty barbed wire sagging off it to each side and ending in loose curls, and tufts of dirty-white wool
## caught on the barbs and on a nail. Stands on y = 0, wire running along X. Add it with
## game.place_wool_clue (everyone sees it) or build it into a scene with this.
static func wool_fence(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "WoolOnWire"
	parent.add_child(root)
	var wood := Mats.wood(Color(0.3, 0.27, 0.22))
	var rust := Mats.solid(Color(0.3, 0.2, 0.14), 0.7, 0.6)
	var post := Mats.cyl(root, 0.055, 0.065, 1.15, Vector3(0, 0.5, 0), wood, Vector3(0, 0, 0.06), 8)
	Mats.cyl(post, 0.07, 0.055, 0.05, Vector3(0, 0.58, 0), wood, Vector3.ZERO, 8)   # a split top
	for k in range(2):
		var y := 0.55 + k * 0.33
		var pts: Array = []
		for i in range(9):
			var x := lerpf(-1.4, 1.4, float(i) / 8.0)
			var sag := 0.12 * (1.0 - pow(absf(x) / 1.4 - 0.5, 2.0) * 4.0) if absf(x) > 0.05 else 0.0
			pts.append(Vector3(x, y - sag - absf(x) * 0.05, 0.07 * (1.0 if k == 0 else -1.0) * absf(x) / 1.4))
		for i in range(pts.size() - 1):
			_rod(root, pts[i], pts[i + 1], 0.005, rust, 4)
			var m: Vector3 = (pts[i] as Vector3).lerp(pts[i + 1], 0.5)   # a barb: two crossed spikes
			_rod(root, m + Vector3(0, -0.025, -0.02), m + Vector3(0, 0.025, 0.02), 0.003, rust, 3)
			_rod(root, m + Vector3(0, 0.025, -0.02), m + Vector3(0, -0.025, 0.02), 0.003, rust, 3)
		for sx: float in [-1.0, 1.0]:   # loose curls where the wire was cut
			var e: Vector3 = pts[0] if sx < 0 else pts[pts.size() - 1]
			for j in range(4):
				var a0 := float(j) * 1.4
				var a1 := float(j + 1) * 1.4
				_rod(root, e + Vector3(sx * 0.04 * sin(a0), -0.04 * (1.0 - cos(a0)), 0.02 * j), e + Vector3(sx * 0.04 * sin(a1), -0.04 * (1.0 - cos(a1)), 0.02 * (j + 1)), 0.004, rust, 3)
	var wool := B.furry({"base": Color(0.86, 0.84, 0.79), "back": Color(0.8, 0.78, 0.74), "len": 0.03, "density": 110.0, "droop": 0.7})
	var tufts := [Vector3(-0.9, 0.5, 0.05), Vector3(-0.45, 0.83, -0.03), Vector3(0.35, 0.5, 0.03), Vector3(0.95, 0.8, -0.05), Vector3(0.05, 1.02, 0.08), Vector3(1.2, 0.45, 0.06)]
	for i in range(tufts.size()):
		var at: Vector3 = tufts[i]
		B._p(root, "wool_tuft%d" % i, B._v3([0, 0.02, 0, 0.02 * (i % 2), -0.04, 0.01, 0.0, -0.1 - 0.02 * (i % 3), 0.0]),
			B._v2([0.045, 0.04, 0.05, 0.045, 0.02, 0.02]), wool, at, Vector3(0, float(i), 0), 8, 2)
	return root
