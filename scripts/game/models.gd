class_name Models
extends RefCounted
## Models built in code: people, the fairy and mothman, weapons and props (the other creatures' sculpted
## bodies are in beasts.gd). Each builder returns a "rig" dictionary of named parts that the animation
## code moves (legs, arms, head...).

# ---------------------------------------------------------------- people (face -Z)
const PEOPLE := preload("res://scripts/game/people.gd")


static func human(jacket: Color, pants: Color, skin: Color, accent: Color, hat: String = "", opts: Dictionary = {}) -> Dictionary:
	return PEOPLE.human(jacket, pants, skin, accent, hat, opts)


const FOLK := preload("res://scripts/game/folk.gd")


## You or a friend: one of four people (by your colour), in what you're wearing, with your own colour's hat and scarf.
static func you(which: int, jacket: Color, skin: Color, accent: Color) -> Dictionary:
	var who := "you%d" % posmod(which, 4)
	if FOLK.has(who):
		return FOLK.person(who, {"coat": jacket, "accent": accent})
	return human(jacket, Color(0.17, 0.2, 0.28), skin, accent, "beanie")


static func animate_human(rig: Dictionary, phase: float, speed: float, crouch: float, t: float) -> void:
	var swing := clampf(speed / 4.0, 0.0, 1.3) * 0.65
	var legs: Array = rig["legs"]
	var arms: Array = rig["arms"]
	(legs[0] as Node3D).rotation.x = sin(phase) * swing
	(legs[1] as Node3D).rotation.x = -sin(phase) * swing
	(arms[0] as Node3D).rotation.x = -sin(phase) * swing * 0.7
	if rig.has("knees"):
		var bend := minf(swing * 1.7, 1.2)
		for i in range(2):   # the leg coming forward bends at the knee; crouching bends both
			var s := 1.0 if i == 0 else -1.0
			(rig["knees"][i] as Node3D).rotation.x = -(0.06 + bend * maxf(0.0, cos(phase) * s + 0.15) + crouch * 1.55)
			(legs[i] as Node3D).rotation.x += crouch * 0.85
			(rig["elbows"][i] as Node3D).rotation.x = 0.22 + swing * 0.55
	var root: Node3D = rig["root"]
	root.position.y = -crouch * 0.45 + absf(sin(phase)) * 0.04 * minf(speed, 1.0)
	(rig["head"] as Node3D).rotation.z = sin(t * 0.7) * 0.02


## A friend's arms reach for the hands on the weapon they're holding (`held`: weapon_view(id, true, false)).
static func human_hold(rig: Dictionary, held: Node3D) -> void:
	if not held.has_meta("hands"):
		held.set_meta("hands", [held.find_child("HandL", true, false), held.find_child("HandR", true, false)])
	var hands: Array = held.get_meta("hands")
	var root: Node3D = rig["root"]
	for i in range(2):
		var own: Node3D = (rig["elbows"][i] as Node3D).get_child(1)   # their empty hand
		var at: Node3D = hands[i]
		own.visible = at == null or not at.is_visible_in_tree()
		if at:
			_reach(rig["arms"][i], rig["elbows"][i], root.to_local(at.global_position) + Vector3(0, -0.015, 0.045), Vector3(-0.5 if i == 0 else 0.5, -1.0, 0.25))


static func human_unhold(rig: Dictionary) -> void:
	for i in range(2):
		((rig["elbows"][i] as Node3D).get_child(1) as Node3D).visible = true
		(rig["arms"][i] as Node3D).rotation = Vector3.ZERO


## Shoulder and elbow turned so the wrist gets to `to` (in the body's space), the elbow bending toward `hint`.
static func _reach(sh: Node3D, el: Node3D, to: Vector3, hint: Vector3) -> void:
	var UP := el.position.length()
	var LOW := float(el.get_meta("low", 0.265))
	var v := to - sh.position
	var d := clampf(v.length(), 0.12, UP + LOW - 0.004)
	var n := v.normalized()
	var a := (UP * UP - LOW * LOW + d * d) / (2.0 * d)
	var side := (hint - n * hint.dot(n)).normalized()
	var e := n * a + side * sqrt(maxf(0.0, UP * UP - a * a))
	var q := Quaternion(Vector3.DOWN, e.normalized())
	sh.quaternion = q
	el.quaternion = q.inverse() * Quaternion(Vector3.DOWN, (n * d - e).normalized())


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


## Mothman: 2.3 m, dark and gaunt, no neck, feathered feelers (one bent), huge red eyes made of little lenses in
## a sunken face with two slits to breathe through and a mouth of needles right across it, and big ragged moth
## wings with an eyespot on each. The creature sets rig "air", "wing_k" (0 folded like a cloak, 1 spread),
## "flap_amp", "flap_ph" and "pitch" every frame.
static func _mothman() -> Dictionary:
	var root := Node3D.new()
	var ruff := BEASTS.clay({"len": 0.075, "density": 210.0, "droop": 0.7, "clump": 30.0, "bump": 0.7, "grain": 7.0})
	var bare := BEASTS.clay({"bump": 0.7, "grain": 7.0}, false)
	# the body pivots at the hips so it can lean into a flight or a dive
	var body := BEASTS._joint(root, Vector3(0, 1.12, 0))
	BEASTS._c(body, "mo_torso", bare)
	BEASTS._c(body, "mo_ruff", ruff)
	var lg := BEASTS._clay_limbs(body, "mo_leg", Vector3(0.1, -0.02, 0), Vector3(0, -0.55, 0.02), bare)
	var ar := BEASTS._clay_limbs(body, "mo_arm", Vector3(0.24, 0.7, 0), Vector3(0, -0.48, 0), bare)
	var head := BEASTS._joint(body, Vector3(0, 0.93, 0.08))
	BEASTS._c(head, "mo_head", bare)
	BEASTS._c(head, "mo_crown", ruff)
	var jaw := BEASTS._joint(head, Vector3(0, -0.075, 0.015))
	BEASTS._c(jaw, "mo_jaw", bare)
	var ey := BEASTS._eyeballs(head, "facet", Color(1.0, 0.06, 0.03), Color(0.3, 0.02, 0.02), Vector3(0.073, 0.018, 0.082), 0.05, 0.38, Vector3(1.05, 0.92, 0.7))
	var skull := BEASTS._skull(head, 0.15, Vector3(0, -0.01, 0.0), Vector3(1.05, 0.95, 0.95))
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
		var piv := BEASTS._joint(body, Vector3(sx * 0.12, 0.68, -0.12))
		BEASTS.S.part(piv, BEASTS.S.moth_wing(sx), BEASTS.S.moth_wing_material())
		wings.append(piv)
	return {"root": root, "body": body, "head": head, "legs": lg[0], "shins": lg[1], "arms": ar[0], "forearms": ar[1], "wings": wings,
		"eyes": ey[0], "balls": ey[1], "jaw": jaw, "kind": "moth", "head_h": 2.05, "light": l, "air": false, "wing_k": 0.0,
		"flap_amp": 0.0, "flap_ph": 0.0, "pitch": 0.0, "skull": skull}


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


const GUNS := preload("res://scripts/game/gun_models.gd")


## Returns {root, muzzle (Node3D), sight_y, eject}: the weapon as you hold it. `hands` false: for icons and shop
## displays. `arms` false: a friend's copy, held by their own arms.
static func weapon_view(id: String, hands: bool = true, arms: bool = true) -> Dictionary:
	if GUNS.has(id):
		return GUNS.view(id, hands, arms)
	var root := Node3D.new()
	var muzzle := Node3D.new()
	root.add_child(muzzle)
	if GEAR_MODELS.has(id):   # Cryptid Forest 2's searchlight (gear_models.gd)
		return GEAR_MODELS.weapon_view(id, root, muzzle, hands, arms)
	return {"root": root, "muzzle": muzzle, "sight_y": 0.06}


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
