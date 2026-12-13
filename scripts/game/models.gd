class_name Models
extends RefCounted
## Models built in code: people, the fairy and mothman, weapons and props (the other creatures' sculpted
## bodies are in beasts.gd). Each builder returns a "rig" dictionary of named parts that the animation
## code moves (legs, arms, head...).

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
		"granny":   # Granny Nell: white hair pulled back into a bun
			var hm := Mats.solid(Color(0.92, 0.92, 0.93), 1.0)
			Mats.ball(head, 0.132, Vector3(0, 0.14, 0.025), hm, Vector3(1.03, 0.8, 1.05))
			Mats.ball(head, 0.072, Vector3(0, 0.16, 0.135), hm)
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
const BEASTS := preload("res://scripts/game/beasts.gd")
const CF2_BEASTS := preload("res://scripts/game/cf2_beasts.gd")   # Cryptid Forest 2's new monsters


## `variant` (the creature's id) picks things like antlers, the same on every computer.
static func creature(type: String, variant: int = 0) -> Dictionary:
	var r: Dictionary = BEASTS.build(type, variant)
	if not r.is_empty():
		return r
	match type:
		"fairy": return _fairy()
		"mothman": return _mothman()
		"sheepsquatch", "snallygaster", "knocker": return CF2_BEASTS.build(type, variant)
	return BEASTS.deer()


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


## Mothman: 2.3 m, dark and gaunt, red eyes, feathery antennae and big moth wings. The creature sets
## rig "air", "wing_k" (0 folded like a cloak, 1 spread), "flap_amp", "flap_ph" and "pitch" every frame.
static func _mothman() -> Dictionary:
	var root := Node3D.new()
	var fuzz := Mats.solid(Color(0.15, 0.13, 0.11), 1.0)
	var claw := Mats.solid(Color(0.03, 0.03, 0.03), 0.5)
	var wing_m := Mats.solid(Color(0.12, 0.1, 0.085), 0.95)
	var band := Mats.solid(Color(0.065, 0.055, 0.045), 1.0)
	var spot := Mats.solid(Color(0.34, 0.26, 0.15), 0.9)
	# the body pivots at the hips so it can lean into a flight or a dive
	var body := Node3D.new()
	body.position = Vector3(0, 1.12, 0)
	root.add_child(body)
	# sculpted: a gaunt dark body, a shaggy ruff over the shoulders and head, long jointed legs and arms
	var skin := BEASTS.bare(BEASTS.S.skin(Color(0.07, 0.062, 0.058), 0.7, 1.1, 0.05))
	var ruff := BEASTS.furry({"base": Color(0.16, 0.14, 0.12), "back": Color(0.12, 0.105, 0.09), "len": 0.06, "density": 150.0, "droop": 0.5})
	BEASTS._p(body, "mo_torso", BEASTS._v3([0, -0.05, 0.0, 0, 0.2, 0.01, 0, 0.5, 0.0, 0, 0.75, -0.02, 0, 0.86, 0.0]),
		BEASTS._v2([0.14, 0.1, 0.12, 0.085, 0.19, 0.12, 0.2, 0.12, 0.1, 0.08]), skin, Vector3.ZERO, Vector3(0.1, 0, 0), 14)
	BEASTS._p(body, "mo_ruff", BEASTS._v3([-0.24, 0.74, -0.02, 0, 0.82, -0.04, 0.24, 0.74, -0.02]), BEASTS._v2([0.12, 0.08, 0.15, 0.1, 0.12, 0.08]), ruff, Vector3.ZERO, Vector3.ZERO, 12)
	var legs: Array = []
	var shins: Array = []
	for sx: float in [-0.1, 0.1]:
		var l: Array = BEASTS._limb(body, "mo_leg", Vector3(sx, -0.02, 0), BEASTS._v3([0, 0.02, 0, 0, -0.28, 0.03, 0, -0.55, 0.02]),
			BEASTS._v2([0.065, 0.065, 0.05, 0.05, 0.04, 0.04]), BEASTS._v3([0, 0, 0, 0, -0.3, -0.03, 0, -0.52, -0.01]),
			BEASTS._v2([0.042, 0.042, 0.034, 0.036, 0.026, 0.026]), skin)
		for f in range(3):
			Mats.cyl(l[1], 0.0, 0.016, 0.16, Vector3((f - 1) * 0.04, -0.52, 0.07), claw, Vector3(PI * 0.5, 0, (f - 1) * 0.3), 4)
		legs.append(l[0])
		shins.append(l[1])
	var arms: Array = []
	for sx: float in [-0.25, 0.25]:
		var a: Array = BEASTS._limb(body, "mo_arm", Vector3(sx, 0.7, 0.0), BEASTS._v3([0, 0.02, 0, 0, -0.25, 0.0, 0, -0.48, 0.0]),
			BEASTS._v2([0.055, 0.055, 0.042, 0.042, 0.034, 0.034]), BEASTS._v3([0, 0, 0, 0, -0.26, 0.02, 0, -0.5, 0.02]),
			BEASTS._v2([0.034, 0.034, 0.028, 0.028, 0.02, 0.02]), skin)
		for f in range(3):
			Mats.cyl(a[1], 0.014, 0.0, 0.2, Vector3((f - 1) * 0.025, -0.56, 0.03), claw, Vector3(0.25, 0, 0), 4)
		arms.append(a[0])
	var head := Node3D.new()
	head.position = Vector3(0, 0.93, 0.06)
	body.add_child(head)
	BEASTS._p(head, "mo_head", BEASTS._v3([0, -0.1, 0.05, 0, -0.02, 0.02, 0, 0.06, -0.01, 0, 0.12, -0.03]),
		BEASTS._v2([0.08, 0.06, 0.15, 0.12, 0.16, 0.13, 0.08, 0.07]), ruff, Vector3.ZERO, Vector3.ZERO, 14)
	var skull := Mats.ball(head, 0.15, Vector3.ZERO, fuzz, Vector3(1.1, 0.88, 0.95))
	skull.visible = false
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
	return {"root": root, "body": body, "head": head, "legs": legs, "shins": shins, "arms": arms, "wings": wings, "eyes": em,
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
				# the lower leg folds up as the foot swings forward, and straightens to take the weight
				var shins: Array = rig.get("shins", [])
				for i in range(shins.size()):
					var fwd := -cos(phase) if i == 0 or i == 3 else cos(phase)
					(shins[i] as Node3D).rotation.x = maxf(fwd, 0.0) * swing * 1.6
			(rig["body"] as Node3D).position.y = absf(sin(phase)) * 0.03 * minf(speed, 2.0)
			(rig["head"] as Node3D).rotation.x = sin(t * 0.9) * 0.08 + (0.5 if speed < 0.3 and sin(t * 0.3) > 0.6 else 0.0)
		"biped":
			for i in range(legs.size()):
				(legs[i] as Node3D).rotation.x = sin(phase + PI * i) * swing
			for i in range(arms.size()):
				var a: Node3D = arms[i]
				a.rotation.x = -sin(phase + PI * i) * swing * 0.8
				a.rotation.z = (0.12 if i == 1 else -0.12)
			# knees bend as each foot swings through; elbows stay a little bent and swing with the arm
			var shins: Array = rig.get("shins", [])
			for i in range(shins.size()):
				(shins[i] as Node3D).rotation.x = 0.06 + maxf(-cos(phase + PI * i), 0.0) * swing * 1.5
			var fores: Array = rig.get("forearms", [])
			for i in range(fores.size()):
				(fores[i] as Node3D).rotation.x = -0.25 - maxf(sin(phase + PI * i), 0.0) * swing * 0.6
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
			for f in rig.get("forearms", []):
				(f as Node3D).rotation.x = -0.6 + sin(t * 18.0) * 0.4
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
const GEAR_MODELS := preload("res://scripts/game/gear_models.gd")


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
	if GEAR_MODELS.has(id):   # Cryptid Forest 2's pick, lever-action, crossbow and searchlight (gear_models.gd)
		return GEAR_MODELS.weapon_view(id, root, muzzle)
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
		"derringer":
			# Grandpa Pruitt's little over-and-under: two short silver barrels, a pearl grip
			var silver := Mats.solid(Color(0.82, 0.83, 0.86), 0.22, 1.0)
			var pearl := Mats.solid(Color(0.88, 0.85, 0.78), 0.3)
			Mats.box(root, Vector3(0.026, 0.085, 0.045), Vector3(0, -0.05, 0.035), pearl, Vector3(-0.35, 0, 0))
			Mats.box(root, Vector3(0.024, 0.045, 0.06), Vector3(0, -0.002, -0.0), silver)
			for by: float in [0.008, -0.012]:
				Mats.cyl(root, 0.009, 0.009, 0.1, Vector3(0, by, -0.08), silver, Vector3(PI * 0.5, 0, 0), 8)
			Mats.box(root, Vector3(0.005, 0.008, 0.008), Vector3(0, 0.02, -0.12), silver)
			Mats.ball(root, 0.048, Vector3(0, -0.065, 0.055), glove, Vector3(0.9, 1.2, 1.1))
			muzzle.position = Vector3(0, 0.008, -0.135)
			sight_y = 0.022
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
