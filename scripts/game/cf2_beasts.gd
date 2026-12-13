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
## The Sheepsquatch (West Virginia): 2.5 m, walking upright, with a barrel of a body under thick, dirty-white
## wool, a long goat's face (bare and grey, amber eyes with a glow), a ram's horns curled round its ears, a
## goat's beard, woolly arms ending in heavy dark fingers, and goat legs: woolly thighs, bare shins, hooves.
static func sheepsquatch() -> Dictionary:
	var root := Node3D.new()
	var wool := B.furry({"base": Color(0.84, 0.82, 0.76), "back": Color(0.7, 0.68, 0.64), "belly": Color(0.9, 0.88, 0.83),
		"len": 0.1, "density": 70.0, "droop": 0.25, "rough": 1.0})
	var face_m := S.skin(Color(0.3, 0.29, 0.27), 0.7, 1.0, 0.1)
	var face := B.bare(face_m)
	var shin := B.bare(S.skin(Color(0.22, 0.21, 0.2), 0.75, 1.2))
	var horn := S.skin(Color(0.52, 0.46, 0.35), 0.5, 2.6)
	var hoof := Mats.solid(Color(0.09, 0.075, 0.065), 0.4)
	var dark := Mats.solid(Color(0.05, 0.045, 0.04), 0.3)
	var body := Node3D.new()
	root.add_child(body)
	# a barrel of a body with heavy shoulders, stooped a little forward
	B._p(body, "sq_torso", B._v3([0, 0.95, 0.0, 0, 1.2, 0.03, 0, 1.5, 0.05, 0, 1.8, 0.07, 0, 2.02, 0.06, 0, 2.15, 0.08]),
		B._v2([0.3, 0.24, 0.36, 0.3, 0.4, 0.32, 0.43, 0.32, 0.36, 0.28, 0.2, 0.2]), wool, Vector3.ZERO, Vector3.ZERO, 18)
	B._p(body, "sq_ruff", B._v3([-0.4, 1.98, 0.03, 0, 2.12, 0.05, 0.4, 1.98, 0.03]), B._v2([0.16, 0.14, 0.21, 0.18, 0.16, 0.14]), wool, Vector3.ZERO, Vector3.ZERO, 14)
	B._p(body, "sq_neck", B._v3([0, 2.06, 0.08, 0, 2.18, 0.16, 0, 2.27, 0.22]), B._v2([0.15, 0.14, 0.13, 0.13, 0.12, 0.12]), wool)
	B._p(body, "sq_tail", B._v3([0, 1.0, -0.26, 0, 0.94, -0.36, 0, 0.84, -0.4]), B._v2([0.08, 0.07, 0.07, 0.06, 0.04, 0.04]), wool, Vector3.ZERO, Vector3.ZERO, 10)
	var head := Node3D.new()
	head.position = Vector3(0, 2.3, 0.26)
	body.add_child(head)
	# a woolly crown and a long, bare goat's face
	B._p(head, "sq_crown", B._v3([0, -0.06, -0.07, 0, 0.05, -0.02, 0, 0.13, 0.03]), B._v2([0.13, 0.13, 0.14, 0.14, 0.09, 0.1]), wool)
	B._p(head, "sq_face", B._v3([0, 0.06, 0.02, 0, 0.0, 0.12, 0, -0.08, 0.24, 0, -0.13, 0.31]),
		B._v2([0.1, 0.1, 0.085, 0.09, 0.06, 0.07, 0.045, 0.05]), face, Vector3.ZERO, Vector3.ZERO, 14)
	Mats.ball(head, 0.034, Vector3(0, -0.115, 0.335), dark, Vector3(1.4, 0.8, 0.8), 8)   # nose
	Mats.box(head, Vector3(0.07, 0.008, 0.02), Vector3(0, -0.165, 0.3), dark)          # mouth
	B._p(head, "sq_beard", B._v3([0, -0.15, 0.24, 0, -0.26, 0.22, 0, -0.36, 0.17]), B._v2([0.05, 0.04, 0.045, 0.035, 0.015, 0.015]), wool, Vector3.ZERO, Vector3.ZERO, 10)
	for sx: float in [-1.0, 1.0]:   # long ears sticking out sideways
		B._spike(S.part(head, S.tube("sq_ear%s" % ("L" if sx < 0 else "R"), B._v3([sx * 0.09, 0.03, 0.02, sx * 0.2, 0.0, 0.0, sx * 0.29, -0.04, -0.01]),
			B._v2([0.035, 0.015, 0.045, 0.014, 0.02, 0.01]), 8, 2), face_m))
		_ram_horn(head, "sq_horn%s" % ("L" if sx < 0 else "R"), sx, horn)
	var em := B._eyes(head, Color(1.0, 0.7, 0.22), 1.8, 0.088, Vector3(0, 0.05, 0.125), 0.022)
	for sx: float in [-1.0, 1.0]:   # a goat's sideways pupils
		Mats.box(head, Vector3(0.026, 0.007, 0.004), Vector3(sx * 0.088, 0.05, 0.148), dark)
	var skull := Mats.ball(head, 0.17, Vector3(0, -0.01, 0.1), face_m, Vector3(0.95, 0.95, 1.35))
	skull.visible = false
	var lims := B._biped_limbs(body, "sq",
		{"at": Vector3(0.18, 1.0, 0.0), "up_p": [0, 0.06, 0, 0, -0.22, 0.06, 0, -0.46, 0.08], "up_r": [0.2, 0.2, 0.17, 0.17, 0.11, 0.12],
			"lo_p": [0, 0, 0, 0, -0.24, -0.06, 0, -0.48, -0.02], "lo_r": [0.085, 0.09, 0.065, 0.07, 0.05, 0.055]},
		{"at": Vector3(0.46, 1.96, 0.04), "up_p": [0, 0.04, 0, 0, -0.26, 0.01, 0, -0.56, 0.02], "up_r": [0.16, 0.16, 0.14, 0.14, 0.1, 0.1],
			"lo_p": [0, 0, 0, 0, -0.26, 0.04, 0, -0.5, 0.05], "lo_r": [0.1, 0.1, 0.08, 0.08, 0.06, 0.06]},
		wool, shin,
		func(j: Node3D, end: Vector3) -> void:   # cloven hooves
			for hx: float in [-0.04, 0.04]:
				B._hoof(j, end + Vector3(hx, -0.02, 0.04), 0.05, hoof),
		func(j: Node3D, end: Vector3) -> void:   # heavy dark fingers with hoof-hard nails
			for f in range(3):
				var fx := (f - 1.0) * 0.04
				var fin := S.part(j, S.tube("sq_finger", B._v3([0, 0, 0, 0, -0.08, 0.02, 0, -0.15, 0.05]), B._v2([0.025, 0.025, 0.022, 0.022, 0.016, 0.016]), 6, 2),
					shin["skin"], end + Vector3(fx, -0.03, 0.02), Vector3(0, 0, fx * 2.0))
				Mats.ball(fin, 0.02, Vector3(0, -0.155, 0.055), hoof, Vector3(1.0, 1.4, 0.8), 6))
	return {"root": root, "body": body, "head": head, "legs": lims["legs"], "shins": lims["shins"], "arms": lims["arms"],
		"forearms": lims["forearms"], "eyes": em, "kind": "biped", "head_h": 2.3, "skull": skull}


## A ram's horn: a thick, ridged spiral from the top of the head, back, down round the ear and forward to
## a point by the cheek, widening outward as it curls.
static func _ram_horn(head: Node3D, key: String, sx: float, mat: Material) -> void:
	var pts: Array = []
	var rads: Array = []
	var n := 12
	var c := Vector3(sx * 0.1, -0.005, -0.03)   # the middle of the curl, beside the crown
	for i in range(n):
		var t := float(i) / (n - 1)
		var a := t * PI * 1.7 - 0.35
		var rr := lerpf(0.155, 0.065, t)
		pts.append(c + Vector3(sx * 0.115 * t, cos(a) * rr, -sin(a) * rr))
		var w := lerpf(0.058, 0.012, t)
		rads.append(Vector2(w, w * 0.85))
	B._spike(S.part(head, S.tube(key, pts, rads, 9, 3), mat))


# ------------------------------------------------------------------ the Snallygaster
## The Snallygaster (Maryland's mountains): a huge flying reptile-bird, 9 m from wing tip to wing tip. Dark
## green-grey scales, a shaggy ruff of feathers round the neck, leathery bat wings on long finger bones, a long
## tail with a spade at the end, two thick legs with hooked talons, and a long, hooked beak under ONE big
## glowing eye in the middle of its head (its head shot; a searchlight in it dazzles it). Its lower beak opens
## (rig "jaw") when it screams like a steam whistle; an eyelid (rig "lid") shuts it when it sleeps or is
## dazzled. Rig kind "moth" (legs tuck up in flight); its wings are "sg_wings", animated by the creature.
static func snallygaster() -> Dictionary:
	var root := Node3D.new()
	var scales := S.skin(Color(0.19, 0.22, 0.17), 0.55, 2.6, 0.05)
	var look := B.bare(scales)
	var belly := B.bare(S.skin(Color(0.4, 0.36, 0.26), 0.6, 1.6))
	var beak_m := S.skin(Color(0.6, 0.54, 0.38), 0.35, 0.8)
	var claw := Mats.solid(Color(0.07, 0.06, 0.05), 0.35)
	var ruff := B.furry({"base": Color(0.16, 0.15, 0.13), "back": Color(0.12, 0.11, 0.1), "len": 0.09, "density": 90.0, "droop": 0.6})
	var mem := (S.skin(Color(0.24, 0.14, 0.11), 0.75, 1.2) as StandardMaterial3D).duplicate() as StandardMaterial3D
	mem.cull_mode = BaseMaterial3D.CULL_DISABLED
	mem.backlight_enabled = true   # thin leather: a dull red glow through it against the sky
	mem.backlight = Color(0.4, 0.12, 0.05)
	var body := Node3D.new()
	body.position = Vector3(0, 1.35, 0)
	root.add_child(body)
	B._p(body, "sg_torso", B._v3([0, 0.05, -0.95, 0, 0.0, -0.5, 0, 0.0, 0.1, 0, 0.1, 0.65, 0, 0.25, 0.95]),
		B._v2([0.3, 0.3, 0.42, 0.42, 0.5, 0.48, 0.44, 0.44, 0.28, 0.3]), look, Vector3.ZERO, Vector3.ZERO, 18)
	B._p(body, "sg_belly", B._v3([0, -0.2, -0.6, 0, -0.26, 0.05, 0, -0.14, 0.6]), B._v2([0.3, 0.2, 0.36, 0.24, 0.28, 0.2]), belly, Vector3.ZERO, Vector3.ZERO, 14)
	for i in range(7):   # bony ridges down its back
		B._spike(Mats.cyl(body, 0.0, 0.05, 0.18, Vector3(0, 0.46 - absf(i - 2.0) * 0.03, 0.6 - i * 0.24), claw, Vector3(-0.5, 0, 0), 5))
	B._p(body, "sg_ruff", B._v3([0, 0.2, 0.75, 0, 0.32, 0.98, 0, 0.5, 1.15]), B._v2([0.36, 0.34, 0.3, 0.3, 0.2, 0.22]), ruff, Vector3.ZERO, Vector3.ZERO, 14)
	B._p(body, "sg_neck", B._v3([0, 0.2, 0.85, 0, 0.45, 1.2, 0, 0.75, 1.4, 0, 0.95, 1.5]), B._v2([0.24, 0.26, 0.18, 0.19, 0.15, 0.16, 0.13, 0.14]), look)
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
	B._p(head, "sg_skull", B._v3([0, 0.02, -0.18, 0, 0.07, 0.0, 0, 0.05, 0.18, 0, 0.0, 0.3]), B._v2([0.13, 0.14, 0.19, 0.2, 0.17, 0.16, 0.12, 0.1]), look)
	for i in range(4):   # a crest of spines sweeping back
		B._spike(Mats.cyl(head, 0.0, 0.035, 0.28 - i * 0.04, Vector3(0, 0.22 - i * 0.03, -0.02 - i * 0.09), claw, Vector3(-1.1, 0, 0), 5))
	# the long, hooked beak
	S.part(head, S.tube("sg_beak_up", B._v3([0, 0.03, 0.22, 0, 0.0, 0.5, 0, -0.04, 0.75, 0, -0.12, 0.92, 0, -0.25, 0.95]),
		B._v2([0.11, 0.09, 0.08, 0.07, 0.05, 0.045, 0.03, 0.03, 0.008, 0.008]), 10, 3), beak_m)
	var jaw := Node3D.new()
	jaw.position = Vector3(0, -0.07, 0.2)
	head.add_child(jaw)
	S.part(jaw, S.tube("sg_beak_lo", B._v3([0, 0, 0, 0, -0.02, 0.3, 0, -0.03, 0.55]), B._v2([0.09, 0.05, 0.06, 0.035, 0.015, 0.012]), 10, 3), beak_m)
	for sx: float in [-1.0, 1.0]:
		Mats.ball(head, 0.016, Vector3(sx * 0.04, 0.02, 0.55), claw, Vector3(1.0, 0.6, 1.6), 6)   # nostrils
	# ONE big eye in the middle of its head, under a heavy brow
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(1.0, 0.78, 0.22)
	em.roughness = 0.06
	em.metallic_specular = 0.9
	em.emission_enabled = true
	em.emission = Color(1.0, 0.72, 0.18)
	em.emission_energy_multiplier = 3.0
	Mats.ball(head, 0.088, Vector3(0, 0.12, 0.21), em, Vector3(1.0, 0.92, 0.72), 14)
	Mats.box(head, Vector3(0.014, 0.12, 0.01), Vector3(0, 0.12, 0.272), Mats.solid(Color(0.02, 0.015, 0.01), 0.1))   # slit pupil
	B._p(head, "sg_brow", B._v3([-0.13, 0.17, 0.17, 0, 0.23, 0.23, 0.13, 0.17, 0.17]), B._v2([0.04, 0.035, 0.05, 0.045, 0.04, 0.035]), look, Vector3.ZERO, Vector3.ZERO, 10)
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
	var legs: Array = []
	var shins: Array = []
	for sx: float in [-1.0, 1.0]:
		var lg: Array = B._limb(body, "sg_leg", Vector3(sx * 0.3, -0.05, -0.1), B._v3([0, 0.05, 0, 0, -0.3, 0.16, 0, -0.62, 0.22]),
			B._v2([0.17, 0.19, 0.14, 0.15, 0.09, 0.1]), B._v3([0, 0, 0, 0, -0.35, -0.12, 0, -0.66, -0.16]),
			B._v2([0.08, 0.08, 0.06, 0.06, 0.05, 0.05]), look)
		var foot := Vector3(0, -0.68, -0.16)
		for f in range(3):
			var fx := (f - 1.0) * 0.07
			S.part(lg[1], S.tube("sg_toe", B._v3([0, 0, 0, 0, -0.02, 0.16, 0, -0.05, 0.28]), B._v2([0.03, 0.03, 0.025, 0.025, 0.018, 0.018]), 6, 2), scales,
				foot + Vector3(fx, 0, 0.02), Vector3(0, fx * 3.0, 0))
			Mats.cyl(lg[1], 0.0, 0.022, 0.12, foot + Vector3(fx * 1.4, -0.08, 0.32), claw, Vector3(PI * 0.5 + 0.6, 0, 0), 5)
		Mats.cyl(lg[1], 0.0, 0.02, 0.12, foot + Vector3(0, -0.04, -0.12), claw, Vector3(-PI * 0.5 - 0.4, 0, 0), 5)
		legs.append(lg[0])
		shins.append(lg[1])
	var wings: Array = []
	for sx: float in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(sx * 0.38, 0.3, 0.55)
		body.add_child(piv)
		_sg_wing(piv, sx, mem, scales, claw)
		wings.append(piv)
	return {"root": root, "body": body, "head": head, "legs": legs, "shins": shins, "arms": [], "wings": [], "sg_wings": wings,
		"eyes": em, "kind": "moth", "head_h": 2.35, "light": l, "air": false, "wing_k": 0.0, "flap_amp": 0.0, "flap_ph": 0.0,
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
