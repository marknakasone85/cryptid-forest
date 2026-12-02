class_name Models
extends RefCounted
## Placeholder models built from simple shapes: people, creatures, weapons and props.
## Milestone 3 replaces these with real art. Each builder returns a "rig" dictionary of named parts
## that the animation code moves (legs, arms, head...).

# ---------------------------------------------------------------- people (face -Z)
static func human(jacket: Color, pants: Color, skin: Color, accent: Color, hat: String = "") -> Dictionary:
	var root := Node3D.new()
	var jm := Mats.solid(jacket)
	var pmat := Mats.solid(pants)
	var sm := Mats.solid(skin, 0.7)
	var legs: Array = []
	for sx: float in [-0.11, 0.11]:
		var piv := Node3D.new()
		piv.position = Vector3(sx, 0.95, 0)
		root.add_child(piv)
		Mats.capsule(piv, 0.085, 0.92, Vector3(0, -0.46, 0), pmat)
		Mats.box(piv, Vector3(0.12, 0.08, 0.26), Vector3(0, -0.91, -0.05), Mats.solid(Color(0.12, 0.09, 0.07)))
		legs.append(piv)
	var torso := Mats.capsule(root, 0.2, 0.72, Vector3(0, 1.3, 0), jm)
	torso.scale = Vector3(1.0, 1.0, 0.75)
	Mats.box(root, Vector3(0.42, 0.06, 0.32), Vector3(0, 1.02, 0), Mats.solid(Color(0.15, 0.1, 0.06)))
	Mats.box(root, Vector3(0.34, 0.1, 0.27), Vector3(0, 1.58, 0), Mats.solid(accent))
	var arms: Array = []
	for sx: float in [-0.27, 0.27]:
		var piv := Node3D.new()
		piv.position = Vector3(sx, 1.53, 0)
		root.add_child(piv)
		Mats.capsule(piv, 0.065, 0.62, Vector3(0, -0.3, 0), jm)
		Mats.ball(piv, 0.055, Vector3(0, -0.63, 0), sm)
		arms.append(piv)
	var head := Node3D.new()
	head.position = Vector3(0, 1.65, 0)
	root.add_child(head)
	Mats.ball(head, 0.12, Vector3(0, 0.1, 0), sm, Vector3(0.9, 1.08, 0.95))
	Mats.ball(head, 0.02, Vector3(-0.045, 0.13, -0.11), Mats.solid(Color(0.05, 0.05, 0.05)))
	Mats.ball(head, 0.02, Vector3(0.045, 0.13, -0.11), Mats.solid(Color(0.05, 0.05, 0.05)))
	match hat:
		"sheriff":
			Mats.cyl(head, 0.2, 0.22, 0.03, Vector3(0, 0.2, 0), Mats.solid(Color(0.55, 0.42, 0.25)))
			Mats.cyl(head, 0.1, 0.12, 0.13, Vector3(0, 0.27, 0), Mats.solid(Color(0.55, 0.42, 0.25)))
		"cap":
			Mats.ball(head, 0.125, Vector3(0, 0.15, 0), Mats.solid(accent), Vector3(1.0, 0.6, 1.0))
			Mats.box(head, Vector3(0.18, 0.02, 0.12), Vector3(0, 0.15, -0.14), Mats.solid(accent))
		"fur":
			Mats.ball(head, 0.14, Vector3(0, 0.16, 0), Mats.solid(Color(0.35, 0.27, 0.18)), Vector3(1.0, 0.8, 1.0))
			Mats.cyl(head, 0.0, 0.08, 0.2, Vector3(0, -0.05, -0.08), Mats.solid(Color(0.75, 0.75, 0.72)), Vector3(-0.3, 0, 0))
		"bun":
			Mats.ball(head, 0.13, Vector3(0, 0.14, 0.02), Mats.solid(Color(0.75, 0.73, 0.7)))
			Mats.ball(head, 0.07, Vector3(0, 0.22, 0.1), Mats.solid(Color(0.75, 0.73, 0.7)))
		_:
			Mats.ball(head, 0.125, Vector3(0, 0.15, 0.02), Mats.solid(Color(0.2, 0.14, 0.09)), Vector3(1.0, 0.7, 1.0))
	return {"root": root, "legs": legs, "arms": arms, "head": head, "torso": torso, "kind": "human",
		"hand": arms[1]}


static func animate_human(rig: Dictionary, phase: float, speed: float, crouch: float, t: float) -> void:
	var swing := clampf(speed / 4.0, 0.0, 1.3) * 0.65
	var legs: Array = rig["legs"]
	var arms: Array = rig["arms"]
	(legs[0] as Node3D).rotation.x = sin(phase) * swing
	(legs[1] as Node3D).rotation.x = -sin(phase) * swing
	(arms[0] as Node3D).rotation.x = -sin(phase) * swing * 0.7
	var root: Node3D = rig["root"]
	root.position.y = -crouch * 0.45 + absf(sin(phase)) * 0.04 * minf(speed, 1.0)
	(rig["head"] as Node3D).rotation.z = sin(t * 0.7) * 0.02


# ---------------------------------------------------------------- creatures (face +Z)
static func creature(type: String) -> Dictionary:
	match type:
		"squirrel": return _squirrel()
		"deer": return _deer()
		"bobcat": return _cat()
		"bear": return _bear()
		"dwarf": return _dwarf()
		"fairy": return _fairy()
		"wendigo": return _wendigo()
		"bigfoot": return _bigfoot()
		"grey": return _grey()
		"mothman": return _mothman()
	return _deer()


static func _legs4(root: Node3D, positions: Array, r: float, length: float, mat: Material) -> Array:
	var legs: Array = []
	for p in positions:
		var piv := Node3D.new()
		piv.position = p
		root.add_child(piv)
		Mats.capsule(piv, r, length, Vector3(0, -length * 0.5, 0), mat)
		legs.append(piv)
	return legs


static func _eyes(head: Node3D, c: Color, energy: float, spread: float, pos: Vector3, r: float) -> StandardMaterial3D:
	var em := Mats.unique_glow(c, energy)
	Mats.ball(head, r, pos + Vector3(-spread, 0, 0), em, Vector3.ONE, 8)
	Mats.ball(head, r, pos + Vector3(spread, 0, 0), em, Vector3.ONE, 8)
	return em


static func _squirrel() -> Dictionary:
	var root := Node3D.new()
	var m := Mats.solid(Color(0.42, 0.33, 0.25))
	var body := Node3D.new()
	root.add_child(body)
	Mats.capsule(body, 0.06, 0.22, Vector3(0, 0.12, 0), m, Vector3(PI * 0.5, 0, 0))
	var head := Node3D.new()
	head.position = Vector3(0, 0.16, 0.12)
	body.add_child(head)
	Mats.ball(head, 0.045, Vector3.ZERO, m)
	var em := _eyes(head, Color(0.05, 0.05, 0.05), 0.0, 0.025, Vector3(0, 0.015, 0.03), 0.009)
	Mats.ball(body, 0.06, Vector3(0, 0.2, -0.14), m, Vector3(0.8, 1.6, 0.8))
	Mats.ball(body, 0.055, Vector3(0, 0.3, -0.1), m, Vector3(0.8, 1.2, 0.8))
	var legs := _legs4(root, [Vector3(-0.04, 0.07, 0.06), Vector3(0.04, 0.07, 0.06), Vector3(-0.04, 0.07, -0.06), Vector3(0.04, 0.07, -0.06)], 0.015, 0.07, m)
	return {"root": root, "body": body, "head": head, "legs": legs, "arms": [], "eyes": em, "kind": "quad", "head_h": 0.16}


static func _deer() -> Dictionary:
	var root := Node3D.new()
	var m := Mats.solid(Color(0.46, 0.31, 0.19))
	var white := Mats.solid(Color(0.85, 0.82, 0.78))
	var body := Node3D.new()
	root.add_child(body)
	Mats.capsule(body, 0.22, 1.15, Vector3(0, 1.0, 0), m, Vector3(PI * 0.5, 0, 0))
	Mats.capsule(body, 0.09, 0.6, Vector3(0, 1.3, 0.5), m, Vector3(0.6, 0, 0))
	var head := Node3D.new()
	head.position = Vector3(0, 1.55, 0.68)
	body.add_child(head)
	Mats.capsule(head, 0.08, 0.32, Vector3(0, 0, 0.08), m, Vector3(PI * 0.5, 0, 0))
	Mats.ball(head, 0.035, Vector3(0, -0.01, 0.25), Mats.solid(Color(0.05, 0.04, 0.04)))
	for sx: float in [-0.08, 0.08]:
		Mats.box(head, Vector3(0.04, 0.13, 0.02), Vector3(sx * 1.4, 0.1, -0.02), m, Vector3(0, 0, sx * 6.0))
	if randf() < 0.5:
		for sx: float in [-1.0, 1.0]:
			var a := Mats.cyl(head, 0.008, 0.015, 0.35, Vector3(sx * 0.06, 0.2, 0.0), white, Vector3(-0.3, 0, sx * 0.5), 5)
			Mats.cyl(a, 0.006, 0.01, 0.15, Vector3(0, 0.08, 0.05), white, Vector3(0.9, 0, 0), 5)
	var em := _eyes(head, Color(0.04, 0.04, 0.04), 0.0, 0.065, Vector3(0, 0.03, 0.1), 0.018)
	Mats.ball(body, 0.07, Vector3(0, 1.08, -0.6), white)
	var legs := _legs4(root, [Vector3(-0.13, 0.9, 0.42), Vector3(0.13, 0.9, 0.42), Vector3(-0.13, 0.9, -0.42), Vector3(0.13, 0.9, -0.42)], 0.035, 0.88, m)
	return {"root": root, "body": body, "head": head, "legs": legs, "arms": [], "eyes": em, "kind": "quad", "head_h": 1.55}


static func _cat() -> Dictionary:
	var root := Node3D.new()
	var m := Mats.solid(Color(0.56, 0.43, 0.28))
	var body := Node3D.new()
	root.add_child(body)
	Mats.capsule(body, 0.15, 0.7, Vector3(0, 0.45, 0), m, Vector3(PI * 0.5, 0, 0))
	var head := Node3D.new()
	head.position = Vector3(0, 0.55, 0.38)
	body.add_child(head)
	Mats.ball(head, 0.12, Vector3.ZERO, m, Vector3(1.1, 0.95, 1.0))
	for sx: float in [-0.07, 0.07]:
		Mats.cyl(head, 0.0, 0.04, 0.09, Vector3(sx, 0.12, -0.01), Mats.solid(Color(0.2, 0.15, 0.1)), Vector3.ZERO, 4)
	var em := _eyes(head, Color(0.9, 0.85, 0.3), 1.5, 0.05, Vector3(0, 0.03, 0.1), 0.02)
	Mats.capsule(body, 0.04, 0.18, Vector3(0, 0.55, -0.42), m, Vector3(-0.8, 0, 0))
	var legs := _legs4(root, [Vector3(-0.09, 0.38, 0.22), Vector3(0.09, 0.38, 0.22), Vector3(-0.09, 0.38, -0.22), Vector3(0.09, 0.38, -0.22)], 0.04, 0.38, m)
	return {"root": root, "body": body, "head": head, "legs": legs, "arms": [], "eyes": em, "kind": "quad", "head_h": 0.55}


static func _bear() -> Dictionary:
	var root := Node3D.new()
	var m := Mats.solid(Color(0.07, 0.06, 0.055), 1.0)
	var body := Node3D.new()
	root.add_child(body)
	Mats.capsule(body, 0.45, 1.7, Vector3(0, 0.9, 0), m, Vector3(PI * 0.5, 0, 0))
	Mats.ball(body, 0.42, Vector3(0, 1.15, 0.35), m)
	var head := Node3D.new()
	head.position = Vector3(0, 1.05, 0.95)
	body.add_child(head)
	Mats.ball(head, 0.26, Vector3.ZERO, m)
	Mats.capsule(head, 0.11, 0.3, Vector3(0, -0.06, 0.25), Mats.solid(Color(0.3, 0.22, 0.15)), Vector3(PI * 0.5, 0, 0))
	Mats.ball(head, 0.07, Vector3(-0.17, 0.2, 0.0), m)
	Mats.ball(head, 0.07, Vector3(0.17, 0.2, 0.0), m)
	var em := _eyes(head, Color(0.6, 0.35, 0.1), 0.8, 0.1, Vector3(0, 0.07, 0.2), 0.03)
	var legs := _legs4(root, [Vector3(-0.27, 0.7, 0.55), Vector3(0.27, 0.7, 0.55), Vector3(-0.27, 0.7, -0.55), Vector3(0.27, 0.7, -0.55)], 0.14, 0.7, m)
	return {"root": root, "body": body, "head": head, "legs": legs, "arms": [], "eyes": em, "kind": "quad", "head_h": 1.1}


static func _biped(root: Node3D, hip_y: float, hip_w: float, leg_r: float, leg_len: float, shoulder_y: float,
		shoulder_w: float, arm_r: float, arm_len: float, mat: Material) -> Dictionary:
	var legs: Array = []
	for sx: float in [-hip_w, hip_w]:
		var piv := Node3D.new()
		piv.position = Vector3(sx, hip_y, 0)
		root.add_child(piv)
		Mats.capsule(piv, leg_r, leg_len, Vector3(0, -leg_len * 0.5, 0), mat)
		legs.append(piv)
	var arms: Array = []
	for sx: float in [-shoulder_w, shoulder_w]:
		var piv := Node3D.new()
		piv.position = Vector3(sx, shoulder_y, 0)
		root.add_child(piv)
		Mats.capsule(piv, arm_r, arm_len, Vector3(0, -arm_len * 0.5, 0), mat)
		arms.append(piv)
	return {"legs": legs, "arms": arms}


static func _wendigo() -> Dictionary:
	var root := Node3D.new()
	var skin := Mats.solid(Color(0.16, 0.14, 0.13), 1.0)
	var bone := Mats.solid(Color(0.78, 0.74, 0.66), 0.7)
	var body := Node3D.new()
	root.add_child(body)
	var torso := Mats.capsule(body, 0.2, 1.25, Vector3(0, 1.95, 0.05), skin, Vector3(0.25, 0, 0))
	torso.scale = Vector3(1.0, 1.0, 0.7)
	for i in range(5):
		Mats.box(body, Vector3(0.36, 0.025, 0.05), Vector3(0, 1.7 + i * 0.1, 0.2 + i * 0.02), bone, Vector3(0.25, 0, 0))
	var limbs := _biped(body, 1.35, 0.14, 0.07, 1.35, 2.42, 0.28, 0.055, 1.5, skin)
	for a in limbs["arms"]:
		for f in range(3):
			Mats.cyl(a, 0.0, 0.015, 0.22, Vector3((f - 1) * 0.03, -1.55, 0.03), bone, Vector3(0.3, 0, 0), 4)
	var head := Node3D.new()
	head.position = Vector3(0, 2.62, 0.25)
	body.add_child(head)
	var skull := Mats.ball(head, 0.17, Vector3.ZERO, bone, Vector3(0.85, 1.1, 1.25))
	Mats.box(head, Vector3(0.16, 0.05, 0.12), Vector3(0, -0.14, 0.12), Mats.solid(Color(0.05, 0.03, 0.03)))
	for sx: float in [-1.0, 1.0]:
		var a1 := Mats.cyl(head, 0.012, 0.028, 0.55, Vector3(sx * 0.1, 0.32, -0.02), bone, Vector3(-0.25, 0, sx * 0.45), 5)
		Mats.cyl(a1, 0.008, 0.018, 0.32, Vector3(sx * 0.05, 0.15, 0.06), bone, Vector3(0.6, 0, sx * 0.6), 5)
		Mats.cyl(a1, 0.008, 0.016, 0.28, Vector3(-sx * 0.02, 0.22, -0.05), bone, Vector3(-0.7, 0, -sx * 0.4), 5)
	var em := _eyes(head, Color(0.85, 0.95, 1.0), 4.0, 0.06, Vector3(0, 0.03, 0.17), 0.026)
	return {"root": root, "body": body, "head": head, "legs": limbs["legs"], "arms": limbs["arms"], "eyes": em,
		"kind": "biped", "head_h": 2.62, "skull": skull}


static func _bigfoot() -> Dictionary:
	var root := Node3D.new()
	var fur := Mats.solid(Color(0.2, 0.13, 0.08), 1.0)
	var face := Mats.solid(Color(0.12, 0.09, 0.07), 0.9)
	var body := Node3D.new()
	root.add_child(body)
	var torso := Mats.capsule(body, 0.5, 1.4, Vector3(0, 1.65, 0.08), fur, Vector3(0.2, 0, 0))
	torso.scale = Vector3(1.0, 1.0, 0.8)
	Mats.ball(body, 0.45, Vector3(0, 2.15, -0.05), fur)
	var limbs := _biped(body, 1.05, 0.22, 0.17, 1.0, 2.2, 0.55, 0.15, 1.35, fur)
	var head := Node3D.new()
	head.position = Vector3(0, 2.38, 0.22)
	body.add_child(head)
	var skull := Mats.ball(head, 0.26, Vector3.ZERO, fur, Vector3(1.0, 1.15, 1.0))
	Mats.ball(head, 0.17, Vector3(0, -0.04, 0.14), face, Vector3(1.0, 0.9, 0.7))
	var em := _eyes(head, Color(1.0, 0.55, 0.12), 1.6, 0.07, Vector3(0, 0.04, 0.24), 0.025)
	return {"root": root, "body": body, "head": head, "legs": limbs["legs"], "arms": limbs["arms"], "eyes": em,
		"kind": "biped", "head_h": 2.38, "skull": skull}


static func _dwarf() -> Dictionary:
	var root := Node3D.new()
	var cloth := Mats.solid(Color(0.17, 0.15, 0.14))
	var skin := Mats.solid(Color(0.4, 0.43, 0.34), 0.8)
	var body := Node3D.new()
	root.add_child(body)
	var torso := Mats.capsule(body, 0.24, 0.55, Vector3(0, 0.62, 0), cloth)
	torso.scale = Vector3(1.0, 1.0, 0.85)
	var limbs := _biped(body, 0.38, 0.1, 0.07, 0.38, 0.8, 0.27, 0.06, 0.42, cloth)
	var head := Node3D.new()
	head.position = Vector3(0, 0.95, 0.03)
	body.add_child(head)
	var skull := Mats.ball(head, 0.14, Vector3.ZERO, skin)
	Mats.cyl(head, 0.0, 0.14, 0.32, Vector3(0, -0.18, 0.06), Mats.solid(Color(0.45, 0.43, 0.4)), Vector3(-0.3, 0, 0), 8)
	Mats.cyl(head, 0.13, 0.15, 0.08, Vector3(0, 0.1, 0), Mats.solid(Color(0.3, 0.3, 0.28), 0.4, 0.8))
	var em := _eyes(head, Color(1.0, 0.85, 0.3), 3.5, 0.05, Vector3(0, 0.02, 0.12), 0.02)
	var pick := Node3D.new()
	(limbs["arms"][1] as Node3D).add_child(pick)
	pick.position = Vector3(0, -0.42, 0.05)
	Mats.cyl(pick, 0.015, 0.015, 0.5, Vector3(0, 0, 0.12), Mats.solid(Color(0.3, 0.2, 0.1)), Vector3(PI * 0.5, 0, 0), 5)
	Mats.box(pick, Vector3(0.32, 0.04, 0.04), Vector3(0, 0, 0.36), Mats.solid(Color(0.4, 0.4, 0.42), 0.4, 0.8))
	return {"root": root, "body": body, "head": head, "legs": limbs["legs"], "arms": limbs["arms"], "eyes": em,
		"kind": "biped", "head_h": 0.95, "skull": skull}


static func _fairy() -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var c := Color(0.55, 1.0, 0.85)
	var em := Mats.unique_glow(c, 5.0)
	Mats.ball(body, 0.07, Vector3.ZERO, em, Vector3(0.8, 1.3, 0.8), 8)
	Mats.ball(body, 0.05, Vector3(0, 0.12, 0), em, Vector3.ONE, 8)
	var wing_mat := StandardMaterial3D.new()
	wing_mat.albedo_color = Color(0.7, 1.0, 0.95, 0.35)
	wing_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wing_mat.emission_enabled = true
	wing_mat.emission = c
	wing_mat.emission_energy_multiplier = 1.2
	wing_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wing_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var wings: Array = []
	for sx: float in [-1.0, 1.0]:
		var piv := Node3D.new()
		body.add_child(piv)
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.22, 0.14)
		q.mesh = qm
		q.material_override = wing_mat
		q.position = Vector3(sx * 0.11, 0.04, -0.03)
		piv.add_child(q)
		wings.append(piv)
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 1.2
	l.omni_range = 3.5
	l.light_volumetric_fog_energy = 2.0
	body.add_child(l)
	return {"root": root, "body": body, "head": body, "legs": [], "arms": wings, "eyes": em, "kind": "fly",
		"head_h": 0.1, "light": l}


## A 1955 Kelly-Hopkinsville "little man": 1.1 m, spindly, long arms, a bulb head with huge black
## almond eyes. The skin glows faintly so they read at night.
static func _grey() -> Dictionary:
	var root := Node3D.new()
	var skin := Mats.glow(Color(0.6, 0.68, 0.6), 0.3)
	var black := Mats.solid(Color(0.015, 0.015, 0.02), 0.06, 0.4)
	var body := Node3D.new()
	root.add_child(body)
	var torso := Mats.capsule(body, 0.085, 0.36, Vector3(0, 0.62, 0), skin)
	torso.scale = Vector3(1.0, 1.0, 0.72)
	Mats.ball(body, 0.08, Vector3(0, 0.47, 0.01), skin, Vector3(1.05, 0.8, 0.9))
	var limbs := _biped(body, 0.45, 0.055, 0.026, 0.45, 0.76, 0.115, 0.02, 0.56, skin)
	for a in limbs["arms"]:
		# three long thin fingers
		for f in range(3):
			Mats.cyl(a, 0.008, 0.003, 0.12, Vector3((f - 1) * 0.013, -0.62, 0.01), skin, Vector3(0.15, 0, (f - 1) * 0.22), 4)
	for l in limbs["legs"]:
		Mats.ball(l, 0.032, Vector3(0, -0.44, 0.03), skin, Vector3(0.9, 0.5, 1.7))
	Mats.cyl(body, 0.022, 0.03, 0.12, Vector3(0, 0.83, 0), skin)
	var head := Node3D.new()
	head.position = Vector3(0, 0.89, 0.0)
	body.add_child(head)
	var skull := Mats.ball(head, 0.16, Vector3(0, 0.1, -0.01), skin, Vector3(1.0, 1.05, 1.05))
	Mats.ball(head, 0.085, Vector3(0, -0.02, 0.05), skin, Vector3(0.95, 1.1, 0.9))
	for sx: float in [-1.0, 1.0]:
		var e := Mats.ball(head, 0.056, Vector3(sx * 0.066, 0.045, 0.128), black, Vector3(1.0, 0.55, 0.45))
		e.rotation = Vector3(0, sx * 0.4, sx * 0.42)
	Mats.box(head, Vector3(0.028, 0.004, 0.01), Vector3(0, -0.07, 0.124), black)
	# a small glint in each eye (the material that brightens and dims like other creatures' eyes)
	var em := _eyes(head, Color(0.85, 0.95, 1.0), 1.5, 0.074, Vector3(0, 0.06, 0.152), 0.007)
	return {"root": root, "body": body, "head": head, "legs": limbs["legs"], "arms": limbs["arms"], "eyes": em,
		"kind": "biped", "head_h": 0.95, "skull": skull}


## Mothman: 2.3 m, dark and gaunt, red eyes, feathery antennae and big moth wings. The creature sets
## rig "air", "wing_k" (0 folded like a cloak, 1 spread), "flap_amp", "flap_ph" and "pitch" every frame.
static func _mothman() -> Dictionary:
	var root := Node3D.new()
	var hide := Mats.solid(Color(0.07, 0.062, 0.058), 1.0)
	var fuzz := Mats.solid(Color(0.15, 0.13, 0.11), 1.0)
	var claw := Mats.solid(Color(0.03, 0.03, 0.03), 0.5)
	var wing_m := Mats.solid(Color(0.12, 0.1, 0.085), 0.95)
	var band := Mats.solid(Color(0.065, 0.055, 0.045), 1.0)
	var spot := Mats.solid(Color(0.34, 0.26, 0.15), 0.9)
	# the body pivots at the hips so it can lean into a flight or a dive
	var body := Node3D.new()
	body.position = Vector3(0, 1.12, 0)
	root.add_child(body)
	var torso := Mats.capsule(body, 0.18, 0.86, Vector3(0, 0.4, 0.0), hide, Vector3(0.1, 0, 0))
	torso.scale = Vector3(1.05, 1.0, 0.68)
	Mats.ball(body, 0.26, Vector3(0, 0.78, -0.03), fuzz, Vector3(1.2, 0.55, 0.95))
	Mats.ball(body, 0.13, Vector3(0, 0.02, 0.0), hide, Vector3(1.3, 0.8, 0.9))
	var legs: Array = []
	for sx: float in [-0.1, 0.1]:
		var piv := Node3D.new()
		piv.position = Vector3(sx, -0.02, 0)
		body.add_child(piv)
		Mats.capsule(piv, 0.05, 1.12, Vector3(0, -0.55, 0), hide)
		for f in range(3):
			Mats.cyl(piv, 0.0, 0.016, 0.16, Vector3((f - 1) * 0.04, -1.07, 0.07), claw, Vector3(PI * 0.5, 0, (f - 1) * 0.3), 4)
		legs.append(piv)
	var arms: Array = []
	for sx: float in [-0.25, 0.25]:
		var piv := Node3D.new()
		piv.position = Vector3(sx, 0.7, 0.0)
		body.add_child(piv)
		Mats.capsule(piv, 0.04, 0.98, Vector3(0, -0.48, 0), hide)
		for f in range(3):
			Mats.cyl(piv, 0.014, 0.0, 0.2, Vector3((f - 1) * 0.025, -1.04, 0.03), claw, Vector3(0.25, 0, 0), 4)
		arms.append(piv)
	var head := Node3D.new()
	head.position = Vector3(0, 0.93, 0.06)
	body.add_child(head)
	var skull := Mats.ball(head, 0.15, Vector3.ZERO, fuzz, Vector3(1.1, 0.88, 0.95))
	Mats.ball(head, 0.1, Vector3(0, -0.06, 0.07), hide, Vector3(1.0, 0.8, 0.8))
	for sx: float in [-1.0, 1.0]:
		var ant := Mats.cyl(head, 0.004, 0.012, 0.38, Vector3(sx * 0.1, 0.27, -0.03), fuzz, Vector3(-0.35, 0, -sx * 0.45), 5)
		for k in range(4):
			Mats.cyl(ant, 0.002, 0.005, 0.12, Vector3(sx * 0.03, -0.1 + k * 0.07, 0.0), fuzz, Vector3(0, 0, -sx * 1.1), 3)
	var em := Mats.unique_glow(Color(1.0, 0.06, 0.03), 1.6)
	for sx: float in [-1.0, 1.0]:
		Mats.ball(head, 0.055, Vector3(sx * 0.078, 0.02, 0.115), em, Vector3(1.25, 1.0, 0.6), 10)
	# a red glow that only comes on when a flashlight catches its eyes
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.1, 0.05)
	l.light_energy = 0.0
	l.omni_range = 5.0
	l.position = Vector3(0, 0.02, 0.3)
	l.visible = false
	head.add_child(l)
	var wings: Array = []
	for sx: float in [-1.0, 1.0]:
		var piv := Node3D.new()
		piv.position = Vector3(sx * 0.12, 0.68, -0.12)
		body.add_child(piv)
		Mats.ball(piv, 1.0, Vector3(sx * 0.9, 0.0, 0.02), wing_m, Vector3(0.92, 0.022, 0.44), 16)
		Mats.ball(piv, 1.0, Vector3(sx * 0.55, -0.006, -0.36), wing_m, Vector3(0.6, 0.02, 0.36), 14)
		Mats.ball(piv, 1.0, Vector3(sx * 0.95, 0.0, 0.3), band, Vector3(0.8, 0.026, 0.1), 10)
		Mats.ball(piv, 1.0, Vector3(sx * 1.12, 0.0, -0.02), spot, Vector3(0.15, 0.028, 0.12), 10)
		Mats.ball(piv, 1.0, Vector3(sx * 1.12, 0.0, -0.02), band, Vector3(0.07, 0.032, 0.055), 8)
		Mats.ball(piv, 1.0, Vector3(sx * 0.6, 0.0, -0.42), spot, Vector3(0.09, 0.026, 0.07), 8)
		wings.append(piv)
	return {"root": root, "body": body, "head": head, "legs": legs, "arms": arms, "wings": wings, "eyes": em,
		"kind": "moth", "head_h": 2.05, "light": l, "air": false, "wing_k": 0.0, "flap_amp": 0.0, "flap_ph": 0.0,
		"pitch": 0.0, "skull": skull}


static func animate_creature(rig: Dictionary, phase: float, speed: float, t: float, pose: int) -> void:
	var legs: Array = rig["legs"]
	var arms: Array = rig["arms"]
	var kind: String = rig["kind"]
	var swing := clampf(speed / 5.0, 0.0, 1.2) * 0.7
	match kind:
		"quad":
			if legs.size() == 4:
				(legs[0] as Node3D).rotation.x = sin(phase) * swing
				(legs[3] as Node3D).rotation.x = sin(phase) * swing
				(legs[1] as Node3D).rotation.x = -sin(phase) * swing
				(legs[2] as Node3D).rotation.x = -sin(phase) * swing
			(rig["body"] as Node3D).position.y = absf(sin(phase)) * 0.03 * minf(speed, 2.0)
			(rig["head"] as Node3D).rotation.x = sin(t * 0.9) * 0.08 + (0.5 if speed < 0.3 and sin(t * 0.3) > 0.6 else 0.0)
		"biped":
			for i in range(legs.size()):
				(legs[i] as Node3D).rotation.x = sin(phase + PI * i) * swing
			for i in range(arms.size()):
				var a: Node3D = arms[i]
				a.rotation.x = -sin(phase + PI * i) * swing * 0.8
				a.rotation.z = (0.12 if i == 1 else -0.12)
			var body: Node3D = rig["body"]
			body.position.y = absf(sin(phase)) * 0.05 * minf(speed, 2.0)
			(rig["head"] as Node3D).rotation.y = sin(t * 0.6) * 0.25 if speed < 0.5 else 0.0
		"fly":
			for i in range(arms.size()):
				(arms[i] as Node3D).rotation.y = sin(t * 38.0) * 0.9 * (1.0 if i == 0 else -1.0)
			(rig["body"] as Node3D).position.y = sin(t * 2.5) * 0.12
		"moth":
			var air: bool = rig.get("air", false)
			var wk: float = rig.get("wing_k", 0.0)
			var amp: float = rig.get("flap_amp", 0.0)
			var fph: float = rig.get("flap_ph", 0.0)
			var pitch: float = rig.get("pitch", 0.0)
			# lean into the flight, but keep the eyes on the ground
			(rig["body"] as Node3D).rotation.x = pitch
			(rig["head"] as Node3D).rotation.x = -pitch * 0.7
			for i in range(legs.size()):
				var lg: Node3D = legs[i]
				lg.rotation.x = (0.45 + sin(t * 1.4 + i) * 0.06) if air else sin(phase + PI * i) * swing
			for i in range(arms.size()):
				var a: Node3D = arms[i]
				var side := -1.0 if i == 0 else 1.0
				a.rotation.x = (-0.35 - pitch * 0.5) if air else -sin(phase + PI * i) * swing * 0.6
				a.rotation.z = side * (0.3 if air else 0.07)
			# folded: hanging down the back like a cloak. Spread: out wide, beating (or swept back in a dive)
			var wings: Array = rig["wings"]
			for i in range(wings.size()):
				var w: Node3D = wings[i]
				var side := -1.0 if i == 0 else 1.0
				var flap := sin(fph) * amp * 0.85
				w.rotation = Vector3(-pitch * wk * 0.85, lerpf(0.5, 0.1, wk) * side, lerpf(-1.38, 0.22 + flap, wk) * side)
	# poses: 1 attack, 2 peek/lean, 3 cower, 4 dead, 5 roar, 6 tumble (the flip itself is done by the creature)
	match pose:
		1:
			for a in arms:
				(a as Node3D).rotation.x = -2.2 + sin(t * 18.0) * 0.6
			if kind == "quad":
				(rig["head"] as Node3D).rotation.x = -0.4
		2:
			(rig["body"] as Node3D).rotation.x = 0.45
			for a in arms:
				(a as Node3D).rotation.x = -1.4
		3:
			for a in arms:
				(a as Node3D).rotation.x = -2.6
			(rig["body"] as Node3D).rotation.x = -0.2
		5:
			(rig["head"] as Node3D).rotation.x = -0.6
			for a in arms:
				(a as Node3D).rotation.x = -1.0
				(a as Node3D).rotation.z *= 4.0
		6:
			# arms flung out over the head
			for a in arms:
				(a as Node3D).rotation.x = -2.9
				(a as Node3D).rotation.z *= 3.0
		_:
			if kind != "moth":   # the mothman's lean is set above every frame
				(rig["body"] as Node3D).rotation.x = lerpf((rig["body"] as Node3D).rotation.x, 0.0, 0.2)


# ---------------------------------------------------------------- weapons (first person, -Z forward)
## Returns {root, muzzle (Node3D), sight_y, hands}
static func weapon_view(id: String) -> Dictionary:
	var root := Node3D.new()
	var metal := Mats.solid(Color(0.09, 0.09, 0.1), 0.35, 0.85)
	var blued := Mats.solid(Color(0.06, 0.07, 0.09), 0.25, 0.9)
	var walnut := Mats.solid(Color(0.32, 0.17, 0.08), 0.55)
	var skin := Mats.solid(Color(0.74, 0.56, 0.44), 0.7)
	var glove := Mats.solid(Color(0.2, 0.16, 0.12), 0.9)
	var muzzle := Node3D.new()
	root.add_child(muzzle)
	var sight_y := 0.06
	match id:
		"revolver":
			Mats.box(root, Vector3(0.032, 0.11, 0.05), Vector3(0, -0.06, 0.04), walnut, Vector3(-0.3, 0, 0))
			Mats.box(root, Vector3(0.03, 0.05, 0.11), Vector3(0, 0.0, -0.03), blued)
			Mats.cyl(root, 0.022, 0.022, 0.05, Vector3(0, 0.005, -0.045), blued, Vector3(PI * 0.5, 0, 0), 8)
			Mats.cyl(root, 0.009, 0.009, 0.16, Vector3(0, 0.015, -0.16), blued, Vector3(PI * 0.5, 0, 0), 8)
			Mats.box(root, Vector3(0.006, 0.012, 0.01), Vector3(0, 0.032, -0.235), blued)
			Mats.box(root, Vector3(0.006, 0.02, 0.025), Vector3(0, -0.035, -0.01), blued)
			Mats.ball(root, 0.05, Vector3(0, -0.07, 0.06), glove, Vector3(0.9, 1.2, 1.1))
			muzzle.position = Vector3(0, 0.015, -0.25)
			sight_y = 0.035
		"shotgun":
			Mats.cyl(root, 0.012, 0.012, 0.7, Vector3(0, 0.02, -0.4), blued, Vector3(PI * 0.5, 0, 0), 8)
			Mats.cyl(root, 0.011, 0.011, 0.55, Vector3(0, -0.008, -0.33), metal, Vector3(PI * 0.5, 0, 0), 8)
			Mats.box(root, Vector3(0.045, 0.06, 0.2), Vector3(0, 0.005, -0.0), blued)
			Mats.box(root, Vector3(0.05, 0.045, 0.16), Vector3(0, -0.012, -0.3), walnut)
			Mats.box(root, Vector3(0.04, 0.075, 0.3), Vector3(0, -0.035, 0.22), walnut, Vector3(0.12, 0, 0))
			Mats.ball(root, 0.004, Vector3(0, 0.036, -0.74), Mats.glow(Color(1, 0.9, 0.7), 1.0))
			Mats.ball(root, 0.05, Vector3(0, -0.05, -0.3), glove, Vector3(1.0, 0.9, 1.6))
			Mats.ball(root, 0.05, Vector3(0, -0.06, 0.08), glove, Vector3(0.9, 1.1, 1.1))
			muzzle.position = Vector3(0, 0.02, -0.76)
			sight_y = 0.036
		"rifle":
			Mats.cyl(root, 0.009, 0.011, 0.62, Vector3(0, 0.02, -0.42), blued, Vector3(PI * 0.5, 0, 0), 8)
			Mats.box(root, Vector3(0.035, 0.045, 0.22), Vector3(0, 0.012, -0.02), blued)
			Mats.cyl(root, 0.018, 0.018, 0.3, Vector3(0, 0.075, -0.04), metal, Vector3(PI * 0.5, 0, 0), 10)
			Mats.cyl(root, 0.024, 0.02, 0.06, Vector3(0, 0.075, -0.2), metal, Vector3(PI * 0.5, 0, 0), 10)
			Mats.cyl(root, 0.022, 0.018, 0.05, Vector3(0, 0.075, 0.12), metal, Vector3(PI * 0.5, 0, 0), 10)
			Mats.ball(root, 0.012, Vector3(0.035, 0.02, 0.05), metal)
			Mats.box(root, Vector3(0.045, 0.06, 0.45), Vector3(0, -0.015, -0.25), walnut)
			Mats.box(root, Vector3(0.04, 0.085, 0.32), Vector3(0, -0.04, 0.24), walnut, Vector3(0.1, 0, 0))
			Mats.ball(root, 0.05, Vector3(0, -0.05, -0.32), glove, Vector3(1.0, 0.9, 1.5))
			Mats.ball(root, 0.05, Vector3(0, -0.06, 0.1), glove, Vector3(0.9, 1.1, 1.1))
			muzzle.position = Vector3(0, 0.02, -0.74)
			sight_y = 0.075
		"bow":
			Mats.box(root, Vector3(0.03, 0.2, 0.04), Vector3(0, 0, 0), walnut)
			for sy: float in [-1.0, 1.0]:
				for k in range(4):
					var y := sy * (0.11 + k * 0.08)
					Mats.box(root, Vector3(0.02, 0.085, 0.022), Vector3(0, y, -0.012 * k * k - 0.0), walnut, Vector3(sy * -0.18 * k, 0, 0))
			var s := Mats.box(root, Vector3(0.003, 0.72, 0.003), Vector3(0, 0, 0.09), Mats.solid(Color(0.85, 0.85, 0.8)))
			s.name = "String"
			var arrow := Node3D.new()
			arrow.name = "Arrow"
			root.add_child(arrow)
			Mats.cyl(arrow, 0.004, 0.004, 0.75, Vector3(0, 0, -0.25), walnut, Vector3(PI * 0.5, 0, 0), 5)
			Mats.cyl(arrow, 0.0, 0.01, 0.04, Vector3(0, 0, -0.64), metal, Vector3(-PI * 0.5, 0, 0), 5)
			Mats.ball(root, 0.05, Vector3(0, -0.02, 0.01), glove, Vector3(1.0, 1.5, 1.0))
			muzzle.position = Vector3(0, 0, -0.6)
			sight_y = 0.0
		"knife":
			Mats.box(root, Vector3(0.025, 0.03, 0.11), Vector3(0, 0, 0.03), walnut)
			Mats.box(root, Vector3(0.05, 0.012, 0.012), Vector3(0, 0, -0.03), metal)
			Mats.box(root, Vector3(0.004, 0.03, 0.15), Vector3(0, 0.003, -0.11), Mats.solid(Color(0.7, 0.72, 0.75), 0.15, 1.0))
			Mats.ball(root, 0.032, Vector3(0, -0.012, 0.035), glove, Vector3(0.9, 1.1, 1.5))
		"hatchet":
			Mats.cyl(root, 0.015, 0.018, 0.4, Vector3(0, 0.1, 0), walnut, Vector3(0, 0, 0), 6)
			Mats.box(root, Vector3(0.015, 0.08, 0.13), Vector3(0, 0.28, -0.05), Mats.solid(Color(0.45, 0.45, 0.47), 0.35, 0.9))
			Mats.ball(root, 0.035, Vector3(0, -0.05, 0), glove, Vector3(1.0, 1.2, 1.0))
		"spear":
			Mats.cyl(root, 0.016, 0.016, 1.5, Vector3(0, 0, -0.35), walnut, Vector3(PI * 0.5, 0, 0), 6)
			Mats.cyl(root, 0.0, 0.03, 0.18, Vector3(0, 0, -1.18), Mats.solid(Color(0.4, 0.4, 0.42), 0.4, 0.9), Vector3(-PI * 0.5, 0, 0), 4)
			Mats.ball(root, 0.05, Vector3(0, -0.02, 0.1), glove)
			Mats.ball(root, 0.05, Vector3(0, -0.02, -0.25), glove)
		"torch":
			Mats.cyl(root, 0.02, 0.025, 0.45, Vector3(0, 0.1, 0), walnut, Vector3.ZERO, 6)
			Mats.cyl(root, 0.035, 0.03, 0.1, Vector3(0, 0.32, 0), Mats.solid(Color(0.25, 0.2, 0.15)), Vector3.ZERO, 6)
			var f := Mats.fire(root, 0.45, true)
			f.position = Vector3(0, 0.4, 0)
			root.set_meta("fire", f)
			Mats.ball(root, 0.05, Vector3(0, -0.06, 0), glove, Vector3(1.0, 1.2, 1.0))
		_:
			pass
	for c in root.get_children():
		if c is MeshInstance3D and ((c as MeshInstance3D).material_override == glove or (c as MeshInstance3D).material_override == skin):
			c.set_meta("hand", true)   # the weapon bar icons leave the hands out
	return {"root": root, "muzzle": muzzle, "sight_y": sight_y}


# ---------------------------------------------------------------- props
static func signal_pile(parent: Node3D) -> void:
	var wood := Mats.solid(Color(0.3, 0.2, 0.12))
	for i in range(10):
		var a := TAU * i / 10.0
		var log := Mats.cyl(parent, 0.07, 0.09, 2.6, Vector3(cos(a) * 0.55, 1.15, sin(a) * 0.55), wood, Vector3(0, 0, 0), 6)
		log.rotation = Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35)
	for i in range(8):
		var a := TAU * i / 8.0
		Mats.ball(parent, 0.22, Vector3(cos(a) * 1.25, 0.08, sin(a) * 1.25), Mats.solid(Color(0.35, 0.34, 0.32)), Vector3(1.0, 0.6, 1.0), 6)


static func woodpile(parent: Node3D) -> void:
	var wood := Mats.solid(Color(0.35, 0.24, 0.15))
	for i in range(4):
		var l := Mats.cyl(parent, 0.05, 0.06, 1.0, Vector3(randf_range(-0.2, 0.2), 0.08 + i * 0.06, randf_range(-0.2, 0.2)), wood, Vector3(PI * 0.5, randf() * PI, 0), 5)
		l.rotation.y = randf() * TAU


static func crate(parent: Node3D) -> void:
	Mats.box(parent, Vector3(0.55, 0.4, 0.4), Vector3(0, 0.2, 0), Mats.wood(Color(0.45, 0.33, 0.2)))


static func tent(parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(2.0, 1.3, 2.4)
	mi.mesh = pm
	mi.material_override = Mats.solid(Color(0.6, 0.25, 0.12), 0.95)
	mi.position = Vector3(0, 0.65, 0)
	parent.add_child(mi)
	var torn := Mats.box(parent, Vector3(0.05, 0.9, 1.1), Vector3(0.62, 0.55, 0.3), Mats.solid(Color(0.05, 0.04, 0.03)), Vector3(0, 0, 0.55))
	torn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
