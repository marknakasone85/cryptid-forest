extends RefCounted
## Every weapon as you hold it, from the gunsmith's kit (gun_kit.gd): real shapes, worn steel, oiled walnut and
## hands round the grips. `view` builds one; `animate` moves its parts (the pump, the bolt, the cylinder, a
## fresh shell in your fingers) and says how the whole gun leans while you work it.
## The nodes that move are named; hands are "HandR" and "HandL" (meta "hand": icons and shop displays drop them).

const K := preload("res://scripts/game/gun_kit.gd")
const IDS := ["revolver", "derringer", "shotgun", "rifle", "lever", "bow", "crossbow", "knife", "hatchet", "spear", "torch", "pick"]


static func has(id: String) -> bool:
	return IDS.has(id)


## Returns {root, muzzle, sight_y, eject (where empties fly out)}. `hands` false for icons and shop displays;
## `arms` false for a friend's copy (their own arms hold it).
static func view(id: String, hands: bool = true, arms: bool = true) -> Dictionary:
	var root := Node3D.new()
	var muzzle := Node3D.new()
	root.add_child(muzzle)
	var out := {"root": root, "muzzle": muzzle, "sight_y": 0.06, "eject": Vector3(0.02, 0.02, -0.02)}
	match id:
		"revolver": _revolver(root, out)
		"derringer": _derringer(root, out)
		"shotgun": _shotgun(root, out)
		"rifle": _rifle(root, out)
		"lever": _lever(root, out)
		"bow": _bow(root, out)
		"crossbow": _crossbow(root, out)
		"knife": _knife(root)
		"hatchet": _hatchet(root)
		"spear": _spear(root)
		"torch": _torch(root)
		"pick": _pick(root, out)
	if hands:
		_hands(id, root)
	for h: String in ["HandR", "HandL"]:
		var n: Node3D = root.get_node_or_null(h)
		if n:
			n.set_meta("rest", n.position)
			if not arms:
				n.get_node("Arm").free()
	return out


static func _node(parent: Node3D, n: String, at: Vector3 = Vector3.ZERO) -> Node3D:
	var x := Node3D.new()
	x.name = n
	x.position = at
	parent.add_child(x)
	return x


## A trigger guard loop under the action and a curved trigger.
static func _guard(root: Node3D, key: String, z0: float, z1: float, y: float, drop: float, mat: Material, trig: float) -> void:
	var m := (z0 + z1) * 0.5
	K.add(root, K.tube(key + "_guard", [Vector3(0, y, z0), Vector3(0, y - drop * 0.75, z0 - 0.006), Vector3(0, y - drop, m), Vector3(0, y - drop * 0.8, z1 + 0.005), Vector3(0, y, z1)],
		[Vector2(0.0045, 0.0016), Vector2(0.0045, 0.0016), Vector2(0.005, 0.0016), Vector2(0.0045, 0.0016), Vector2(0.0045, 0.0016)], Vector3.RIGHT, 8, 4), mat)
	K.add(root, K.tube(key + "_trig", [Vector3(0, y + 0.004, trig), Vector3(0, y - drop * 0.4, trig - 0.0015), Vector3(0, y - drop * 0.75, trig - 0.007)],
		[Vector2(0.0032, 0.0028), Vector2(0.003, 0.0022), Vector2(0.0026, 0.0014)], Vector3.RIGHT, 8, 3), mat)


# ---------------------------------------------------------------- guns
static func _revolver(root: Node3D, out: Dictionary) -> void:
	var st := K.blued()
	# frame: recoil shield, top strap, bottom strap and the lug the barrel screws into
	K.bar(root, "rv_back", 0.026, -0.013, 0.001, 0.0125, 0.029, st, 4.5, 0.004)
	K.bar(root, "rv_top", 0.01, -0.09, 0.0325, 0.0085, 0.0045, st, 5.0, 0.0015)
	K.bar(root, "rv_bot", -0.01, -0.07, -0.0195, 0.0095, 0.0065, st, 5.0, 0.002)
	K.bar(root, "rv_lug", -0.062, -0.088, 0.008, 0.0115, 0.0255, st, 4.0, 0.003)
	# the cylinder on its crane: six chambers, six flutes, six brass case heads
	var crane := _node(root, "Crane", Vector3(-0.006, -0.012, -0.037))
	var cyl := _node(crane, "Cyl", Vector3(0.006, 0.0195, 0))
	K.turned(cyl, "rv_cyl", [[0.0215, 0.0185], [0.0195, 0.0203], [-0.018, 0.0203], [-0.0235, 0.0175]], 0.0, st, 28)
	for i in range(6):
		var a := TAU * i / 6.0
		var b := a + TAU / 12.0
		K.add(cyl, K.tube("rv_flute", [Vector3(0, 0, 0.004), Vector3(0, 0, -0.012), Vector3(0, 0, -0.024)], [Vector2(0.0022, 0.0012), Vector2(0.0046, 0.0022), Vector2(0.0054, 0.003)], Vector3.RIGHT, 8, 3),
			K.dark(), Vector3(sin(b) * 0.0204, cos(b) * 0.0204, 0), Vector3(0, 0, -b))
		var rim := _node(cyl, "Case%d" % i, Vector3(sin(a) * 0.0125, cos(a) * 0.0125, 0.0))
		K.turned(rim, "rv_case", [[0.0232, 0.0058], [0.0222, 0.0062], [0.0215, 0.0062], [0.0213, 0.0052], [-0.005, 0.0052]], 0.0, K.brass(), 12)
		Mats.cyl(cyl, 0.0052, 0.0052, 0.001, Vector3(sin(a) * 0.0125, cos(a) * 0.0125, -0.0237), K.dark(), Vector3(PI * 0.5, 0, 0), 10)
	K.turned(crane, "rv_rod", [[-0.024, 0.0035], [-0.1, 0.0035], [-0.105, 0.0045], [-0.112, 0.004]], 0.0085, K.bright(), 10)
	# a six-inch barrel with a full lug under it, a rib along the top and an orange blade front sight
	K.barrel(root, "rv_brl", -0.086, -0.238, 0.02, 0.0112, 0.0098, 0.0048, st)
	K.bar(root, "rv_shroud", -0.086, -0.19, 0.0045, 0.0072, 0.0085, st, 3.0, 0.004)
	K.bar(root, "rv_rib", -0.086, -0.236, 0.0325, 0.0042, 0.0038, st, 6.0, 0.001)
	K.add(root, K.loft("rv_front", [[-0.2, 0.035, 0.0014, 0.0005], [-0.226, 0.0395, 0.0014, 0.0048], [-0.233, 0.0395, 0.0014, 0.0048], [-0.234, 0.037, 0.0014, 0.001]], 8, 6.0), Mats.glow(Color(1.0, 0.32, 0.05), 0.35))
	for sx: float in [-0.0042, 0.0042]:
		K.bar(root, "rv_rear%d" % int(signf(sx)), 0.008, 0.001, 0.0405, 0.0024, 0.004, st, 6.0, 0.0006).position.x = sx
	var hammer := _node(root, "Hammer", Vector3(0, 0.012, 0.026))
	K.add(hammer, K.tube("rv_ham", [Vector3(0, -0.004, 0), Vector3(0, 0.014, 0.004), Vector3(0, 0.024, 0.012), Vector3(0, 0.026, 0.022)],
		[Vector2(0.0038, 0.007), Vector2(0.0036, 0.0065), Vector2(0.0036, 0.0045), Vector2(0.0052, 0.0022)], Vector3.RIGHT, 8, 3), K.bright())
	_guard(root, "rv", 0.004, -0.062, -0.024, 0.026, st, -0.02)
	# the grip: a flared walnut handle, chequered, with a little medallion
	K.add(root, K.tube("rv_grip", [Vector3(0, -0.006, 0.02), Vector3(0, -0.034, 0.029), Vector3(0, -0.066, 0.041), Vector3(0, -0.097, 0.056)],
		[Vector2(0.0125, 0.02), Vector2(0.0145, 0.0165), Vector2(0.0165, 0.019), Vector2(0.0165, 0.0225)], Vector3.RIGHT, 18, 5, 2.4, 1.0), K.walnut())
	for sx: float in [-1.0, 1.0]:
		Mats.cyl(root, 0.0042, 0.0042, 0.001, Vector3(sx * 0.0142, -0.024, 0.026), K.brass(), Vector3(0, 0, PI * 0.5), 12)
	(out["muzzle"] as Node3D).position = Vector3(0, 0.02, -0.25)
	out["sight_y"] = 0.0445
	out["eject"] = Vector3(-0.04, -0.02, 0.0)


static func _derringer(root: Node3D, out: Dictionary) -> void:
	# Grandpa Pruitt's little over-and-under: two short silver barrels that tip up, and pearl grips
	var ag := K.silver()
	K.bar(root, "dr_frame", 0.028, -0.024, -0.002, 0.0115, 0.022, ag, 3.4, 0.004)
	var brk := _node(root, "Break", Vector3(0, 0.0215, -0.012))
	for by: float in [0.0105, -0.0085]:
		K.turned(brk, "dr_b%d" % int(by * 1000.0), [[-0.012, 0.0102], [-0.02, 0.0095], [-0.107, 0.0088], [-0.109, 0.0075], [-0.109, 0.0058], [-0.1075, 0.005], [-0.08, 0.005]], by - 0.0215, ag, 18)
		K.turned(brk, "dr_d%d" % int(by * 1000.0), [[-0.09, 0.0049], [-0.092, 0.0049]], by - 0.0215, K.dark(), 12)
		K.turned(brk, "dr_c%d" % int(by * 1000.0), [[-0.0105, 0.0055], [-0.012, 0.0058], [-0.013, 0.005]], by - 0.0215, K.brass(), 12)
	K.bar(brk, "dr_rib", -0.012, -0.108, 0.0215 - 0.0215, 0.003, 0.0028, ag, 5.0, 0.001)
	Mats.ball(brk, 0.0022, Vector3(0, 0.0037, -0.102), K.brass())
	var hammer := _node(root, "Hammer", Vector3(0, 0.012, 0.027))
	K.add(hammer, K.tube("dr_ham", [Vector3(0, -0.002, 0), Vector3(0, 0.011, 0.003), Vector3(0, 0.017, 0.013)], [Vector2(0.0034, 0.0055), Vector2(0.0032, 0.0045), Vector2(0.0045, 0.002)], Vector3.RIGHT, 8, 3), ag)
	K.add(root, K.tube("dr_trig", [Vector3(0, -0.018, -0.008), Vector3(0, -0.029, -0.012)], [Vector2(0.0036, 0.0045), Vector2(0.003, 0.003)], Vector3.RIGHT, 8, 3), ag)
	K.add(root, K.tube("dr_grip", [Vector3(0, -0.006, 0.02), Vector3(0, -0.03, 0.033), Vector3(0, -0.056, 0.046), Vector3(0, -0.07, 0.05)],
		[Vector2(0.0115, 0.016), Vector2(0.0125, 0.0135), Vector2(0.0135, 0.0155), Vector2(0.0125, 0.014)], Vector3.RIGHT, 16, 4, 2.3), _pearl())
	(out["muzzle"] as Node3D).position = Vector3(0, 0.0105, -0.115)
	out["sight_y"] = 0.0265
	out["eject"] = Vector3(0, 0.02, 0.02)


static func _pearl() -> StandardMaterial3D:
	var m := Mats.solid(Color(0.86, 0.82, 0.76), 0.18, 0.05)
	m.rim_enabled = true
	m.rim = 0.6
	m.rim_tint = 0.3
	return m


static func _stock(root: Node3D, key: String, wood: Material, neck: Vector3, grip: float) -> void:
	# wrist, comb and butt, dropping away from the line of the barrel; a rubber pad to finish it
	K.add(root, K.tube(key, [neck, neck + Vector3(0, -0.012, 0.05), neck + Vector3(0, -0.021 - grip * 0.4, 0.1), neck + Vector3(0, -0.032, 0.17), neck + Vector3(0, -0.044, 0.25), neck + Vector3(0, -0.05, 0.305)],
		[Vector2(0.018, 0.024), Vector2(0.0165, 0.0205), Vector2(0.0175, 0.0235 + grip), Vector2(0.0205, 0.038), Vector2(0.0225, 0.052), Vector2(0.021, 0.058)], Vector3.RIGHT, 20, 5, 2.5), wood)
	K.add(root, K.tube(key + "_pad", [neck + Vector3(0, -0.0505, 0.303), neck + Vector3(0, -0.0525, 0.324)], [Vector2(0.0213, 0.0585), Vector2(0.0205, 0.057)], Vector3.RIGHT, 20, 2, 2.6), K.rubber())


static func _shotgun(root: Node3D, out: Dictionary) -> void:
	var st := K.parkerized()
	K.bar(root, "sg_rec", 0.088, -0.112, 0.004, 0.0195, 0.0305, st, 5.0, 0.004)
	K.barrel(root, "sg_brl", -0.108, -0.74, 0.0205, 0.0135, 0.0112, 0.0088, K.blued())
	K.turned(root, "sg_mag", [[-0.108, 0.0125], [-0.655, 0.0125], [-0.658, 0.0145], [-0.685, 0.0145], [-0.692, 0.011]], -0.0095, K.blued(), 20)
	K.bar(root, "sg_ring", -0.6, -0.618, 0.0055, 0.0145, 0.0275, st, 2.4, 0.003)
	Mats.ball(root, 0.0036, Vector3(0, 0.0345, -0.732), Mats.glow(Color(1.0, 0.85, 0.6), 0.8))
	for k in range(4):   # screws and pins in the receiver
		Mats.cyl(root, 0.003, 0.003, 0.0012, Vector3(0.0196 if k % 2 == 0 else -0.0196, -0.013, 0.055 - k * 0.028), K.bright(), Vector3(0, 0, PI * 0.5), 10)
	# the ejection port with the bright bolt behind it, and the loading port underneath
	Mats.box(root, Vector3(0.002, 0.02, 0.068), Vector3(0.019, 0.014, -0.035), K.dark())
	var bolt := _node(root, "BoltFace", Vector3(0.0183, 0.014, -0.035))
	Mats.box(bolt, Vector3(0.0045, 0.018, 0.064), Vector3.ZERO, K.bright())
	Mats.box(root, Vector3(0.024, 0.002, 0.075), Vector3(0, -0.0262, -0.06), K.dark())
	# the pump: ribbed walnut that slides on the magazine, on a steel action bar
	var pump := _node(root, "Pump", Vector3(0, -0.0095, -0.33))
	var secs: Array = [[0.09, 0, 0, 0], [0.09, 0, 0.018, 0.018], [0.082, -0.001, 0.0225, 0.0215]]
	for k in range(13):
		var z := 0.066 - k * 0.011
		secs.append([z, -0.001, 0.0235, 0.0225])
		secs.append([z - 0.0035, -0.001, 0.0212, 0.0203])
		secs.append([z - 0.007, -0.001, 0.0235, 0.0225])
	secs.append_array([[-0.088, 0, 0.0215, 0.021], [-0.096, 0, 0.0175, 0.0175], [-0.096, 0, 0, 0]])
	K.add(pump, K.loft("sg_pump", secs, 20, 2.8), K.walnut())
	for sx: float in [-0.0135, 0.0135]:
		Mats.box(pump, Vector3(0.0025, 0.006, 0.2), Vector3(sx, 0.005, 0.17), st)
	_guard(root, "sg", 0.072, 0.005, -0.026, 0.027, st, 0.045)
	_stock(root, "sg_stock", K.walnut(), Vector3(0, -0.004, 0.08), 0.002)
	var shell := _node(root, "Fresh", Vector3(0, -0.06, -0.02))   # a shell in your fingers while you load
	shell.visible = false
	_shotshell(shell)
	(out["muzzle"] as Node3D).position = Vector3(0, 0.0205, -0.755)
	out["sight_y"] = 0.0385
	out["eject"] = Vector3(0.026, 0.016, -0.03)


static func _shotshell(parent: Node3D) -> void:
	K.turned(parent, "shell_hull", [[0.012, 0.0101], [-0.033, 0.0101], [-0.036, 0.008]], 0.0, Mats.solid(Color(0.5, 0.03, 0.025), 0.45), 14)
	K.turned(parent, "shell_base", [[0.0275, 0.0114], [0.0258, 0.0114], [0.0256, 0.0104], [0.011, 0.0104]], 0.0, K.brass(), 14)


static func _cartridge(parent: Node3D, key: String, r: float, length: float, bullet: bool = true) -> void:
	K.turned(parent, key + "_c", [[length * 0.5, r * 0.94], [length * 0.5 - 0.0015, r], [length * 0.5 - 0.003, r * 0.9], [length * 0.5 - 0.004, r], [-length * 0.22, r * 0.96], [-length * 0.32, r * 0.7], [-length * 0.42, r * 0.7]], 0.0, K.brass(), 12)
	if bullet:
		K.turned(parent, key + "_b", [[-length * 0.4, r * 0.64], [-length * 0.55, r * 0.6], [-length * 0.72, r * 0.3], [-length * 0.76, r * 0.08]], 0.0, K.steel("copper", Color(0.42, 0.2, 0.1), Color(0.8, 0.45, 0.28), 0.3, 0.5, 0.9), 12)


static func _rifle(root: Node3D, out: Dictionary) -> void:
	var st := K.blued()
	K.bar(root, "rf_rec", 0.052, -0.135, 0.0195, 0.0165, 0.0165, st, 2.6, 0.004)
	K.barrel(root, "rf_brl", -0.13, -0.735, 0.0205, 0.0148, 0.0088, 0.0042, st)
	Mats.box(root, Vector3(0.003, 0.012, 0.078), Vector3(0.0155, 0.024, -0.04), K.dark())   # the ejection port
	# the bolt: turn it up, draw it back
	var bolt := _node(root, "Bolt", Vector3(0, 0.0205, 0))
	K.turned(bolt, "rf_bolt", [[0.1, 0.006], [0.098, 0.0095], [0.062, 0.0098], [0.06, 0.0088], [-0.075, 0.0088]], 0.0, K.bright(), 16)
	K.add(bolt, K.tube("rf_hand", [Vector3(0.006, -0.002, 0.056), Vector3(0.02, -0.007, 0.055), Vector3(0.033, -0.021, 0.052), Vector3(0.041, -0.034, 0.05)], [Vector2(0.0052, 0.0048), Vector2(0.0044, 0.0042), Vector2(0.0038, 0.0036), Vector2(0.0042, 0.004)], Vector3.BACK, 10, 3), K.bright())
	Mats.ball(bolt, 0.0088, Vector3(0.044, -0.04, 0.049), K.bright(), Vector3.ONE, 14)
	# one long walnut stock: slim fore-end with a dark tip, pistol grip, cheek and butt
	K.add(root, K.loft("rf_fore", [[0.075, -0.012, 0, 0], [0.075, -0.012, 0.016, 0.02], [0.05, -0.011, 0.0205, 0.0225], [-0.12, -0.0085, 0.0215, 0.0235], [-0.2, -0.004, 0.0215, 0.0205], [-0.36, 0.0, 0.0195, 0.017], [-0.452, 0.0035, 0.0165, 0.0135], [-0.452, 0.0035, 0, 0]], 22, 2.7), K.walnut())
	K.add(root, K.loft("rf_tip", [[-0.45, 0.0035, 0.0163, 0.0133], [-0.478, 0.005, 0.0145, 0.0115], [-0.49, 0.0065, 0.009, 0.007], [-0.491, 0.0065, 0, 0]], 20, 2.5), Mats.solid(Color(0.02, 0.014, 0.012), 0.35))
	_stock(root, "rf_stock", K.walnut(), Vector3(0, -0.012, 0.062), 0.007)
	K.bar(root, "rf_floor", 0.0, -0.095, -0.0325, 0.0125, 0.002, st, 5.0, 0.0015)
	_guard(root, "rf", 0.06, 0.0, -0.031, 0.025, st, 0.036)
	# the scope in its rings: a fat front bell, turrets, coated glass
	var sy := 0.072
	K.turned(root, "rf_scope", [[0.1235, 0.0150], [0.1275, 0.0154], [0.128, 0.0165], [0.126, 0.019], [0.098, 0.019], [0.084, 0.0128], [0.0, 0.0127], [-0.004, 0.0165], [-0.04, 0.0165], [-0.044, 0.0127], [-0.15, 0.0127], [-0.185, 0.0215], [-0.232, 0.0225], [-0.234, 0.021], [-0.234, 0.0195], [-0.226, 0.0193]], sy, K.steel("scope", Color(0.05, 0.05, 0.054), Color(0.34, 0.34, 0.35), 0.42, 0.7, 0.4), 26)
	for a: Array in [[Vector3(0, sy + 0.022, -0.022), Vector3.ZERO], [Vector3(0.022, sy, -0.022), Vector3(0, 0, -PI * 0.5)]]:
		Mats.cyl(root, 0.0085, 0.009, 0.014, a[0], K.parkerized(), a[1], 16)
	for z: float in [0.045, -0.095]:
		K.turned(root, "rf_ring%d" % int(z * 1000), [[z + 0.007, 0.0152], [z - 0.007, 0.0152]], sy, st, 20)
		Mats.box(root, Vector3(0.012, 0.026, 0.014), Vector3(0, 0.046, z), st)
	var lens := StandardMaterial3D.new()
	lens.albedo_color = Color(0.03, 0.02, 0.07)
	lens.metallic = 0.4
	lens.roughness = 0.03
	lens.emission_enabled = true
	lens.emission = Color(0.1, 0.05, 0.22)
	lens.emission_energy_multiplier = 0.12
	Mats.ball(root, 0.0193, Vector3(0, sy, -0.2255), lens, Vector3(1, 1, 0.16), 20)
	Mats.ball(root, 0.0162, Vector3(0, sy, 0.1255), lens, Vector3(1, 1, 0.12), 20)
	# a leather sling along the bottom
	K.add(root, K.tube("rf_sling", [Vector3(0, -0.016, -0.4), Vector3(0.004, -0.05, -0.27), Vector3(0.007, -0.082, -0.08), Vector3(0.006, -0.105, 0.12), Vector3(0, -0.108, 0.3)],
		[Vector2(0.011, 0.0014), Vector2(0.0125, 0.0014), Vector2(0.0125, 0.0014), Vector2(0.0125, 0.0014), Vector2(0.011, 0.0014)], Vector3.RIGHT, 8, 6, 4.0), K.leather())
	var rnd := _node(root, "Fresh", Vector3(0.0, 0.05, -0.02))
	rnd.visible = false
	for k in range(3):   # rounds on a stripper clip, pressed in from the top
		_cartridge(_node(rnd, "R%d" % k, Vector3(0, k * 0.0125, 0)), "c3006", 0.006, 0.066)
	(out["muzzle"] as Node3D).position = Vector3(0, 0.0205, -0.745)
	out["sight_y"] = sy
	out["eject"] = Vector3(0.024, 0.03, -0.03)


static func _lever(root: Node3D, out: Dictionary) -> void:
	# a .30-30 lever-action with a brass receiver: octagon-ish barrel over a tube magazine
	var st := K.blued()
	K.add(root, K.loft("lv_rec", [[0.07, 0.0, 0, 0], [0.07, 0.0, 0.0135, 0.021], [0.064, 0.0015, 0.0165, 0.0255], [0.0, 0.006, 0.0175, 0.031], [-0.105, 0.0075, 0.0175, 0.0325], [-0.11, 0.0075, 0.015, 0.03], [-0.11, 0.0075, 0, 0]], 22, 5.0), K.brass())
	K.barrel(root, "lv_brl", -0.108, -0.715, 0.026, 0.0128, 0.0102, 0.0045, st)
	K.turned(root, "lv_mag", [[-0.108, 0.009], [-0.655, 0.009], [-0.66, 0.0105], [-0.676, 0.0095]], 0.0015, st, 16)
	K.bar(root, "lv_band1", -0.375, -0.392, 0.012, 0.0205, 0.0265, K.brass(), 2.5, 0.002)
	K.bar(root, "lv_band2", -0.62, -0.632, 0.014, 0.0135, 0.0235, st, 2.4, 0.002)
	K.add(root, K.loft("lv_fore", [[-0.106, 0.004, 0, 0], [-0.106, 0.004, 0.018, 0.022], [-0.13, 0.003, 0.0215, 0.0235], [-0.3, 0.004, 0.0205, 0.0215], [-0.378, 0.005, 0.0185, 0.02], [-0.378, 0.005, 0, 0]], 20, 2.8), K.walnut())
	Mats.box(root, Vector3(0.002, 0.011, 0.034), Vector3(0.0172, -0.003, -0.05), K.bright())   # the loading gate
	Mats.box(root, Vector3(0.016, 0.0016, 0.055), Vector3(0, 0.0385, -0.045), K.dark())      # the open top...
	var bolt := _node(root, "TopBolt", Vector3(0, 0.0385, -0.04))
	K.bar(bolt, "lv_bolt", 0.034, -0.03, 0.0, 0.0072, 0.0042, K.bright(), 3.0, 0.0015)      # ...and the bolt that rides in it
	var hammer := _node(root, "Hammer", Vector3(0, 0.026, 0.062))
	K.add(hammer, K.tube("lv_ham", [Vector3(0, -0.008, 0), Vector3(0, 0.008, 0.004), Vector3(0, 0.016, 0.015)], [Vector2(0.0042, 0.007), Vector2(0.004, 0.0055), Vector2(0.0056, 0.0024)], Vector3.RIGHT, 8, 3), K.bright())
	_stock(root, "lv_stock", K.walnut(), Vector3(0, -0.004, 0.066), 0.0)
	# the lever: trigger-guard bow and a big finger loop, turning on a pin at the front
	var lever := _node(root, "Lever", Vector3(0, -0.02, -0.055))
	var w := Vector2(0.0048, 0.0022)
	K.add(lever, K.tube("lv_lever", [Vector3(0, 0, 0), Vector3(0, -0.018, 0.012), Vector3(0, -0.031, 0.04), Vector3(0, -0.026, 0.072), Vector3(0, -0.018, 0.084), Vector3(0, -0.034, 0.093), Vector3(0, -0.056, 0.118), Vector3(0, -0.058, 0.156), Vector3(0, -0.038, 0.176), Vector3(0, -0.018, 0.158), Vector3(0, -0.011, 0.1), Vector3(0, -0.009, 0.076)],
		[w, w, w, w, w, w, w, w, w, w, w, w], Vector3.RIGHT, 8, 3), st)
	K.add(root, K.tube("lv_trig", [Vector3(0, -0.018, 0.004), Vector3(0, -0.032, 0.002), Vector3(0, -0.042, -0.004)], [Vector2(0.003, 0.0026), Vector2(0.003, 0.002), Vector2(0.0025, 0.0013)], Vector3.RIGHT, 8, 3), st)
	# buckhorn rear sight and a front post with a bead
	for sx: float in [-1.0, 1.0]:
		K.add(root, K.tube("lv_buck%d" % int(sx), [Vector3(sx * 0.0022, 0.039, -0.19), Vector3(sx * 0.0075, 0.043, -0.19), Vector3(sx * 0.0068, 0.0525, -0.19)], [Vector2(0.0014, 0.0012), Vector2(0.0018, 0.0012), Vector2(0.0008, 0.001)], Vector3.BACK, 6, 2), st)
	Mats.box(root, Vector3(0.0024, 0.013, 0.012), Vector3(0, 0.0415, -0.702), st)
	Mats.ball(root, 0.0026, Vector3(0, 0.0485, -0.697), Mats.glow(Color(1.0, 0.82, 0.45), 1.0))
	var rnd := _node(root, "Fresh", Vector3(0.03, -0.003, -0.02))
	rnd.visible = false
	_cartridge(rnd, "c3030", 0.0058, 0.05)
	(out["muzzle"] as Node3D).position = Vector3(0, 0.026, -0.725)
	out["sight_y"] = 0.0485
	out["eject"] = Vector3(0.0, 0.045, -0.03)


static func _bow(root: Node3D, out: Dictionary) -> void:
	# a recurve: a sculpted riser, laminated limbs that bend, a served string, a feathered arrow
	var wood := K.yew(true)
	K.add(root, K.tube("bw_riser", [Vector3(0, -0.17, -0.022), Vector3(0, -0.1, -0.006), Vector3(0, -0.045, 0.01), Vector3(0, 0.0, 0.004), Vector3(0, 0.045, 0.004), Vector3(0, 0.1, -0.006), Vector3(0, 0.17, -0.022)],
		[Vector2(0.018, 0.012), Vector2(0.0165, 0.018), Vector2(0.0135, 0.019), Vector2(0.0145, 0.0225), Vector2(0.0115, 0.018), Vector2(0.0165, 0.018), Vector2(0.018, 0.012)], Vector3.RIGHT, 16, 5, 2.4), wood)
	K.add(root, K.tube("bw_wrap", [Vector3(0, -0.05, 0.0095), Vector3(0, 0.0, 0.0045), Vector3(0, 0.03, 0.004)], [Vector2(0.0148, 0.0202), Vector2(0.0158, 0.0238), Vector2(0.0135, 0.02)], Vector3.RIGHT, 14, 4), K.leather())
	for s: float in [1.0, -1.0]:
		var limb := _node(root, "LimbT" if s > 0.0 else "LimbB", Vector3(0, s * 0.165, -0.021))
		K.add(limb, K.tube("bw_limb%d" % int(s), [Vector3(0, 0, 0), Vector3(0, s * 0.09, 0.004), Vector3(0, s * 0.19, 0.046), Vector3(0, s * 0.265, 0.09), Vector3(0, s * 0.31, 0.098), Vector3(0, s * 0.345, 0.076)],
			[Vector2(0.0185, 0.0062), Vector2(0.0175, 0.0055), Vector2(0.0145, 0.0046), Vector2(0.0105, 0.0038), Vector2(0.0085, 0.0034), Vector2(0.006, 0.0036)], Vector3.RIGHT, 12, 4, 3.0), wood)
		_node(limb, "Tip", Vector3(0, s * 0.333, 0.086))
	for n: String in ["StringT", "StringB"]:
		var str_n := Mats.cyl(root, 0.0013, 0.0013, 1.0, Vector3.ZERO, Mats.solid(Color(0.8, 0.76, 0.62), 0.8), Vector3.ZERO, 5)
		str_n.name = n
	var nock := _node(root, "Nock", Vector3(0.006, 0.05, 0.09))   # (the arrow lies on the shelf over your hand)
	Mats.cyl(nock, 0.0021, 0.0021, 0.05, Vector3.ZERO, Mats.solid(Color(0.12, 0.05, 0.04), 0.9), Vector3.ZERO, 6)
	var arrow := _node(nock, "Arrow")
	K.turned(arrow, "bw_shaft", [[0.004, 0.0036], [-0.71, 0.0036]], 0.0, K.ash(), 8)
	K.add(arrow, K.loft("bw_head", [[-0.7, 0, 0.0036, 0.0036, 2.0], [-0.722, 0, 0.0052, 0.0052, 2.0], [-0.726, 0, 0.003, 0.0145, 1.3], [-0.78, 0, 0.0004, 0.0008, 1.3], [-0.78, 0, 0, 0, 1.3]], 12), K.bright())
	for k in range(3):
		var a := TAU * k / 3.0 + 0.5
		K.add(arrow, K.loft("bw_vane", [[-0.012, 0.004, 0.0005, 0.0005], [-0.02, 0.0095, 0.0005, 0.0065], [-0.06, 0.0075, 0.0005, 0.0045], [-0.1, 0.004, 0.0004, 0.0006]], 8, 2.0),
			Mats.solid(Color(0.75, 0.72, 0.66) if k > 0 else Color(0.55, 0.07, 0.04), 0.95), Vector3.ZERO, Vector3(0, 0, a))
	(out["muzzle"] as Node3D).position = Vector3(0.006, 0.05, -0.7)
	out["sight_y"] = 0.082
	_bow_string(root, 0.0)


## Bends the limbs and pulls the string back `k` (0 to 1).
static func _bow_string(root: Node3D, k: float) -> void:
	var nock: Node3D = root.get_node("Nock")
	nock.position.z = 0.074 + k * 0.17
	for s: float in [1.0, -1.0]:
		var limb: Node3D = root.get_node("LimbT" if s > 0.0 else "LimbB")
		limb.rotation.x = s * k * 0.3
		var tip: Vector3 = limb.transform * (limb.get_node("Tip") as Node3D).position
		var str_n: Node3D = root.get_node("StringT" if s > 0.0 else "StringB")
		_span(str_n, tip, nock.position)


## Lays a unit-long rod from a to b.
static func _span(n: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var ln := maxf(d.length(), 0.001)
	var up := d / ln
	var sd := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
	n.transform = Transform3D(Basis(sd, up * ln, sd.cross(up)), (a + b) * 0.5)


static func _crossbow(root: Node3D, out: Dictionary) -> void:
	var gm := preload("res://scripts/game/gear_models.gd")
	K.add(root, K.loft("xb_stock", [[0.09, -0.012, 0, 0], [0.09, -0.012, 0.017, 0.022], [0.05, -0.012, 0.021, 0.026], [-0.1, -0.012, 0.0215, 0.027], [-0.2, -0.008, 0.02, 0.022], [-0.42, -0.004, 0.0185, 0.0185], [-0.45, -0.002, 0.014, 0.014], [-0.45, -0.002, 0, 0]], 22, 3.0), K.walnut())
	_stock(root, "xb_butt", K.walnut(), Vector3(0, -0.014, 0.075), 0.006)
	K.bar(root, "xb_rail", -0.02, -0.45, 0.0185, 0.0065, 0.0035, K.bright(), 5.0, 0.001)
	K.bar(root, "xb_block", -0.415, -0.462, 0.008, 0.0245, 0.0205, K.iron(), 5.0, 0.004)
	for sx: float in [-1.0, 1.0]:
		var limb := _node(root, "LimbR" if sx > 0.0 else "LimbL", Vector3(sx * 0.02, 0.012, -0.44))
		K.add(limb, K.tube("xb_limb%d" % int(sx), [Vector3(0, 0, 0), Vector3(sx * 0.09, 0, -0.006), Vector3(sx * 0.19, 0, 0.018), Vector3(sx * 0.27, 0, 0.06), Vector3(sx * 0.292, 0, 0.066)], [Vector2(0.0145, 0.0062), Vector2(0.0135, 0.0056), Vector2(0.0115, 0.0048), Vector2(0.0085, 0.004), Vector2(0.007, 0.0045)], Vector3.UP, 12, 4, 4.0), K.steel("prod", Color(0.1, 0.1, 0.11), Color(0.5, 0.5, 0.52), 0.4))
		_node(limb, "Tip", Vector3(sx * 0.283, 0.0, 0.064))
		var s := Mats.cyl(root, 0.0019, 0.0019, 1.0, Vector3.ZERO, Mats.solid(Color(0.78, 0.74, 0.62), 0.85), Vector3.ZERO, 6)
		s.name = "StringR" if sx > 0.0 else "StringL"
	K.add(root, K.tube("xb_stir", [Vector3(-0.02, 0.0, -0.455), Vector3(-0.042, -0.004, -0.495), Vector3(-0.034, -0.008, -0.545), Vector3(0, -0.01, -0.56), Vector3(0.034, -0.008, -0.545), Vector3(0.042, -0.004, -0.495), Vector3(0.02, 0.0, -0.455)], [Vector2(0.005, 0.004), Vector2(0.005, 0.004), Vector2(0.005, 0.004), Vector2(0.006, 0.004), Vector2(0.005, 0.004), Vector2(0.005, 0.004), Vector2(0.005, 0.004)], Vector3.UP, 8, 4), K.iron())
	K.bar(root, "xb_latch", -0.095, -0.145, 0.0275, 0.0125, 0.0105, K.iron(), 4.0, 0.003)
	K.bar(root, "xb_peep", -0.07, -0.076, 0.044, 0.0085, 0.0085, K.iron(), 2.2, 0.001)
	Mats.cyl(root, 0.003, 0.003, 0.0072, Vector3(0, 0.0445, -0.073), K.dark(), Vector3(PI * 0.5, 0, 0), 10)
	Mats.ball(root, 0.0022, Vector3(0, 0.0445, -0.44), Mats.glow(gm.GLOW, 2.0))
	Mats.box(root, Vector3(0.0022, 0.022, 0.004), Vector3(0, 0.032, -0.44), K.iron())
	# the crank on the side that winds the string back
	var crank := _node(root, "Crank", Vector3(0.023, -0.01, 0.0))
	Mats.cyl(crank, 0.013, 0.013, 0.008, Vector3(0.002, 0, 0), K.iron(), Vector3(0, 0, PI * 0.5), 16)
	Mats.box(crank, Vector3(0.004, 0.05, 0.009), Vector3(0.008, -0.022, 0), K.bright())
	Mats.cyl(crank, 0.006, 0.0068, 0.03, Vector3(0.024, -0.043, 0), K.walnut(), Vector3(0, 0, PI * 0.5), 12)
	_guard(root, "xb", 0.03, -0.035, -0.036, 0.024, K.iron(), 0.0)
	var bolt := _node(root, "Bolt")
	gm._bolt_parts(bolt, Vector3(0, 0.026, -0.3), Vector3.FORWARD, 0.34)
	(out["muzzle"] as Node3D).position = Vector3(0, 0.026, -0.5)
	out["sight_y"] = 0.0445
	_prod(root, 1.0)


## The crossbow's string: `k` 0 let go, 1 drawn back on the latch.
static func _prod(root: Node3D, k: float) -> void:
	var latch := Vector3(0, 0.0245, lerpf(-0.36, -0.14, k))
	for sx: float in [-1.0, 1.0]:
		var limb: Node3D = root.get_node("LimbR" if sx > 0.0 else "LimbL")
		limb.rotation.y = -sx * k * 0.26
		var tip: Vector3 = limb.transform * (limb.get_node("Tip") as Node3D).position
		_span(root.get_node("StringR" if sx > 0.0 else "StringL"), tip, latch + Vector3(sx * 0.003, 0, 0))


# ---------------------------------------------------------------- blades and tools
static func _knife(root: Node3D) -> void:
	# a clip-point hunting knife: stacked leather, brass guard, a blade ground to a shining edge
	K.add(root, K.loft("kn_blade", [[-0.03, 0.002, 0.0021, 0.0145, 1.35], [-0.12, 0.0025, 0.0021, 0.0165, 1.35], [-0.155, 0.001, 0.0019, 0.0152, 1.35], [-0.178, -0.0015, 0.0015, 0.0102, 1.35], [-0.196, 0.0015, 0.0008, 0.0035, 1.35], [-0.202, 0.003, 0.0002, 0.0004, 1.35]], 16, 1.35), K.steel("blade", Color(0.5, 0.51, 0.53), Color(0.85, 0.86, 0.88), 0.22, 0.7, 0.6))
	K.bar(root, "kn_guard", -0.024, -0.031, 0.0, 0.006, 0.0255, K.brass(), 3.0, 0.0015)
	var secs: Array = [[0.09, 0, 0, 0], [0.09, 0, 0.0115, 0.0145]]
	for k in range(9):
		var z := 0.086 - k * 0.0118
		var bulge := 0.0015 * sin(k / 8.0 * PI)
		secs.append_array([[z, 0, 0.0122 + bulge, 0.0152 + bulge], [z - 0.0085, 0, 0.0122 + bulge, 0.0152 + bulge], [z - 0.0095, 0, 0.0113 + bulge, 0.0142 + bulge], [z - 0.0108, 0, 0.0113 + bulge, 0.0142 + bulge]])
	secs.append([-0.024, 0, 0.011, 0.014])
	K.add(root, K.loft("kn_grip", secs, 18, 2.2), K.fabric("stack", 1, Color(0.16, 0.075, 0.03), Color(0.33, 0.18, 0.085), 0.5))
	K.bar(root, "kn_pom", 0.106, 0.089, 0.0, 0.0125, 0.0155, K.brass(), 2.3, 0.004)


static func _hatchet(root: Node3D) -> void:
	K.add(root, K.tube("ht_haft", [Vector3(0, -0.125, 0.012), Vector3(0, -0.09, 0.0), Vector3(0, 0.0, 0.004), Vector3(0, 0.12, -0.006), Vector3(0, 0.24, 0.0), Vector3(0, 0.315, 0.0)],
		[Vector2(0.0115, 0.021), Vector2(0.0105, 0.0165), Vector2(0.0115, 0.0175), Vector2(0.0105, 0.0165), Vector2(0.0105, 0.0175), Vector2(0.0105, 0.018)], Vector3.RIGHT, 14, 4, 2.3), K.ash(true))
	K.add(root, K.loft("ht_head", [[0.044, 0.28, 0, 0], [0.044, 0.28, 0.0125, 0.0205], [0.04, 0.28, 0.0145, 0.0225], [0.024, 0.28, 0.0165, 0.0225], [-0.022, 0.28, 0.0165, 0.0225], [-0.045, 0.279, 0.0098, 0.0265], [-0.075, 0.275, 0.0052, 0.0385]], 20, 4.0), K.iron())
	K.add(root, K.loft("ht_bit", [[-0.0745, 0.275, 0.0053, 0.0385], [-0.098, 0.2715, 0.0004, 0.0485], [-0.098, 0.2715, 0, 0]], 20, 4.0), K.steel("edge", Color(0.6, 0.61, 0.63), Color(0.9, 0.9, 0.92), 0.18, 1.0, 0.95))


static func _spear(root: Node3D) -> void:
	K.add(root, K.tube("sp_shaft", [Vector3(0, -0.004, 0.42), Vector3(0.002, 0.0, 0.15), Vector3(-0.001, 0.002, -0.2), Vector3(0.001, 0.0, -0.6), Vector3(0, 0, -1.04)], [Vector2(0.013, 0.013), Vector2(0.0142, 0.0142), Vector2(0.0138, 0.0138), Vector2(0.0132, 0.0132), Vector2(0.0115, 0.0115)], Vector3.RIGHT, 12, 5), K.ash())
	K.add(root, K.loft("sp_sock", [[-0.98, 0, 0.0135, 0.0135, 2.0], [-1.06, 0, 0.0115, 0.0115, 2.0], [-1.09, 0, 0.0065, 0.0095, 2.0], [-1.1, 0, 0.0055, 0.0155, 1.5], [-1.14, 0, 0.0052, 0.031, 1.4], [-1.21, 0, 0.004, 0.022, 1.4], [-1.29, 0, 0.0006, 0.001, 1.4], [-1.29, 0, 0, 0, 1.4]], 16), K.steel("spearhead", Color(0.22, 0.21, 0.2), Color(0.72, 0.72, 0.74), 0.4, 1.0, 0.85))
	for z: float in [-1.0, -0.96, 0.1, -0.25]:   # rawhide where the head is tied on and where you hold it
		var ln := 0.03 if z < -0.9 else 0.09
		var secs: Array = []
		for k in range(int(ln / 0.006)):
			secs.append([z + ln * 0.5 - k * 0.006, 0, 0.0158, 0.0158])
			secs.append([z + ln * 0.5 - k * 0.006 - 0.003, 0, 0.0148, 0.0148])
		K.add(root, K.loft("sp_wrap%d" % int(z * 100), secs, 12, 2.0), K.leather())


static func _torch(root: Node3D) -> void:
	K.add(root, K.tube("tc_haft", [Vector3(0.002, -0.13, 0.004), Vector3(0, -0.04, 0), Vector3(-0.003, 0.08, 0.002), Vector3(0.001, 0.2, -0.002), Vector3(0, 0.33, 0)], [Vector2(0.0165, 0.016), Vector2(0.0172, 0.017), Vector2(0.0182, 0.0175), Vector2(0.0178, 0.0185), Vector2(0.02, 0.02)], Vector3.RIGHT, 12, 4), K.ash(true))
	K.add(root, K.tube("tc_cloth", [Vector3(0, 0.262, 0), Vector3(0, 0.29, 0), Vector3(0.002, 0.32, 0.001), Vector3(0, 0.36, 0), Vector3(0, 0.385, 0)], [Vector2(0.026, 0.026), Vector2(0.036, 0.035), Vector2(0.034, 0.037), Vector2(0.038, 0.036), Vector2(0.026, 0.026)], Vector3.RIGHT, 14, 4), K.rag("char", Color(0.018, 0.013, 0.01), Color(0.13, 0.085, 0.055)))
	for k in range(4):   # wire round the rags
		K.add(root, _ring("tc_wire", 0.0365, 0.0016), K.iron(), Vector3(0, 0.285 + k * 0.024, 0), Vector3(0.12 - k * 0.09, 0, 0.1 - k * 0.05))
	var f := Mats.fire(root, 0.45, true)
	f.position = Vector3(0, 0.4, 0)
	root.set_meta("fire", f)


static func _ring(key: String, r: float, t: float) -> Mesh:
	if not K._meshes.has(key):
		var tm := TorusMesh.new()
		tm.inner_radius = r - t
		tm.outer_radius = r + t
		tm.rings = 24
		tm.ring_segments = 6
		K._meshes[key] = tm
	return K._meshes[key]


static func _pick(root: Node3D, out: Dictionary) -> void:
	K.add(root, K.tube("pk_haft", [Vector3(0, -0.3, 0), Vector3(0, -0.24, 0), Vector3(0, 0.0, 0.002), Vector3(0, 0.2, 0), Vector3(0, 0.33, 0)], [Vector2(0.0165, 0.02), Vector2(0.0145, 0.018), Vector2(0.0148, 0.0185), Vector2(0.0155, 0.0205), Vector2(0.0175, 0.025)], Vector3.RIGHT, 14, 4, 2.3), K.ash(true))
	K.add(root, K.tube("pk_wrap", [Vector3(0, -0.265, 0), Vector3(0, -0.13, 0.001)], [Vector2(0.017, 0.0205), Vector2(0.017, 0.0205)], Vector3.RIGHT, 14, 3, 2.3), K.rag())
	K.bar(root, "pk_eye", 0.033, -0.033, 0.295, 0.0255, 0.026, K.iron(), 4.0, 0.006)
	K.add(root, K.tube("pk_point", [Vector3(0, 0.297, -0.02), Vector3(0, 0.29, -0.1), Vector3(0, 0.265, -0.18), Vector3(0, 0.225, -0.262)], [Vector2(0.0155, 0.019), Vector2(0.0125, 0.0145), Vector2(0.0085, 0.0095), Vector2(0.0014, 0.0014)], Vector3.RIGHT, 12, 5, 3.6), K.iron())
	K.add(root, K.tube("pk_chis", [Vector3(0, 0.297, 0.02), Vector3(0, 0.29, 0.09), Vector3(0, 0.272, 0.155), Vector3(0, 0.252, 0.205)], [Vector2(0.0155, 0.019), Vector2(0.0145, 0.0125), Vector2(0.0185, 0.0068), Vector2(0.0245, 0.0012)], Vector3.RIGHT, 12, 5, 4.0), K.iron())
	(out["muzzle"] as Node3D).position = Vector3(0, 0.26, -0.24)


# ---------------------------------------------------------------- hands
static func _hands(id: String, root: Node3D) -> void:
	var fwd := Vector3.FORWARD
	match id:
		"revolver":
			var ax := Vector3(0, 0.93, -0.38)
			K.hand(root, "rv_r", Vector3(0, -0.055, 0.037), ax, Vector3(0.86, 0.1, 0.42), Vector2(0.016, 0.019), {"trigger": Vector3(0.003, -0.036, -0.026), "elbow": Vector3(0.22, -0.42, 0.88)})
			K.hand(root, "rv_l", Vector3(0, -0.068, 0.034), ax, Vector3(-0.8, 0.0, 0.5), Vector2(0.029, 0.037), {"left": true, "elbow": Vector3(-0.55, -0.5, 0.67), "thumb": "up"})
		"derringer":
			K.hand(root, "dr_r", Vector3(0, -0.044, 0.036), Vector3(0, 0.88, -0.47), Vector3(0.86, 0.1, 0.42), Vector2(0.013, 0.015), {"trigger": Vector3(0.003, -0.026, -0.016), "elbow": Vector3(0.22, -0.42, 0.88)})
		"shotgun":
			K.hand(root, "sg_r", Vector3(0, -0.022, 0.135), Vector3(0, 0.5, -0.86), Vector3(0.92, 0.38, 0), Vector2(0.0185, 0.024), {"trigger": Vector3(0.003, -0.04, 0.042), "elbow": Vector3(0.3, -0.45, 0.84)})
			K.hand(root, "sg_l", Vector3(0, -0.0105, -0.325), fwd, Vector3(-0.5, -0.86, 0), Vector2(0.0235, 0.0235), {"left": true, "elbow": Vector3(-0.42, -0.62, 0.66)})
		"rifle":
			K.hand(root, "rf_r", Vector3(0, -0.031, 0.142), Vector3(0, 0.62, -0.78), Vector3(0.92, 0.38, 0), Vector2(0.0185, 0.026), {"trigger": Vector3(0.003, -0.046, 0.033), "elbow": Vector3(0.3, -0.45, 0.84)})
			K.hand(root, "rf_l", Vector3(0, -0.002, -0.27), fwd, Vector3(-0.5, -0.86, 0), Vector2(0.021, 0.021), {"left": true, "elbow": Vector3(-0.42, -0.62, 0.66)})
		"lever":
			K.hand(root, "lv_r", Vector3(0, -0.026, 0.118), Vector3(0, 0.42, -0.9), Vector3(0.92, 0.38, 0), Vector2(0.0185, 0.034), {"trigger": Vector3(0.003, -0.034, 0.001), "elbow": Vector3(0.3, -0.45, 0.84)})
			K.hand(root, "lv_l", Vector3(0, 0.004, -0.27), fwd, Vector3(-0.5, -0.86, 0), Vector2(0.022, 0.022), {"left": true, "elbow": Vector3(-0.42, -0.62, 0.66)})
		"crossbow":
			K.hand(root, "xb_r", Vector3(0, -0.034, 0.148), Vector3(0, 0.6, -0.8), Vector3(0.92, 0.38, 0), Vector2(0.0185, 0.026), {"trigger": Vector3(0.003, -0.05, -0.002), "elbow": Vector3(0.3, -0.45, 0.84)})
			K.hand(root, "xb_l", Vector3(0, -0.008, -0.25), fwd, Vector3(-0.42, -0.9, 0), Vector2(0.021, 0.021), {"left": true, "elbow": Vector3(-0.42, -0.62, 0.66)})
		"bow":
			K.hand(root, "bw_l", Vector3(0, -0.018, 0.006), Vector3(0, 0.98, -0.05), Vector3(-0.72, 0, 0.69), Vector2(0.0155, 0.022), {"left": true, "elbow": Vector3(-0.3, -0.5, 0.8), "thumb": "wrap"})
			K.hand(root, "bw_r", Vector3(0.0, 0.006, 0.079), Vector3(0, 1, 0), Vector3(0.95, 0, 0.3), Vector2(0.0075, 0.0075), {"elbow": Vector3(0.75, -0.42, 0.5), "reach": 0.72, "thumb": "up"})
		"knife":
			K.hand(root, "kn_r", Vector3(0, 0, 0.03), fwd, Vector3(0.95, 0.3, 0), Vector2(0.0135, 0.0165), {"elbow": Vector3(0.28, -0.38, 0.88)})
		"hatchet":
			K.hand(root, "ht_r", Vector3(0, -0.06, 0.002), Vector3(0, 1, -0.02), Vector3(0.85, 0, 0.52), Vector2(0.012, 0.0175), {"elbow": Vector3(0.2, -0.55, 0.8)})
		"spear":
			K.hand(root, "sp_r", Vector3(0, 0, 0.1), fwd, Vector3(0.9, -0.42, 0), Vector2(0.0155, 0.0155), {"elbow": Vector3(0.3, -0.45, 0.84)})
			K.hand(root, "sp_l", Vector3(0, 0, -0.25), fwd, Vector3(-0.6, -0.8, 0), Vector2(0.0155, 0.0155), {"left": true, "elbow": Vector3(-0.45, -0.6, 0.66)})
		"torch":
			K.hand(root, "tc_r", Vector3(0, -0.06, 0), Vector3(0, 1, 0), Vector3(0.85, 0, 0.52), Vector2(0.0172, 0.0172), {"elbow": Vector3(0.2, -0.6, 0.77)})
		"pick":
			K.hand(root, "pk_r", Vector3(0, -0.19, 0), Vector3(0, 1, 0), Vector3(0.85, 0, 0.52), Vector2(0.017, 0.0205), {"elbow": Vector3(0.2, -0.55, 0.8)})


# ---------------------------------------------------------------- movement
static func _ph(t: float, a: float, b: float) -> float:
	return smoothstep(a, b, t)


## Out and back: 0 before a, 1 between b and c, 0 again after d.
static func _hump(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))


static func _move_hand(root: Node3D, n: String, off: Vector3) -> void:
	var h: Node3D = root.get_node_or_null(n)
	if h:
		h.position = (h.get_meta("rest") as Vector3) + off


## Moves the parts for this frame. s: cyc (0 to 1 through working the action, -1 not), rel (0 to 1 through a
## reload or one shell of it, -1 not), draw (the bow, 0 to 1), since (seconds since the last shot), shots
## (fired so far, turns the cylinder), mag. Returns [position, rotation] to lean the whole weapon.
static func animate(id: String, v: Dictionary, s: Dictionary) -> Array:
	var root: Node3D = v["root"]
	var cyc: float = s.get("cyc", -1.0)
	var rel: float = s.get("rel", -1.0)
	var since: float = s.get("since", 9.0)
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	match id:
		"revolver":
			var ham: Node3D = root.get_node("Hammer")
			ham.rotation.x = 0.55 * _hump(since, 0.05, 0.16, 0.2, 0.3)
			var crane: Node3D = root.get_node("Crane")
			var cyl: Node3D = crane.get_node("Cyl")
			var want := -TAU / 6.0 * float(int(s.get("shots", 0)) % 6)
			cyl.rotation.z = lerp_angle(cyl.rotation.z, want, 0.35)
			var open := _hump(rel, 0.06, 0.16, 0.76, 0.84) if rel >= 0.0 else 0.0
			crane.rotation.z = open * 1.35
			var empty := rel >= 0.3 and rel < 0.6
			for i in range(6):
				(cyl.get_node("Case%d" % i) as Node3D).visible = not empty
			if rel >= 0.0:
				var up := _hump(rel, 0.14, 0.24, 0.32, 0.42)
				pos = Vector3(-0.03, 0.02, 0.02) * open
				rot = Vector3(0.95 * up - 0.35 * _hump(rel, 0.4, 0.5, 0.74, 0.9), 0.25 * open, 0.35 * open)
				# the left hand knocks out the empties, dips for a speedloader, brings it up and pushes
				var away := _hump(rel, 0.3, 0.4, 0.46, 0.58)
				_move_hand(root, "HandL", Vector3(-0.035, -0.01, 0.02) * open + Vector3(-0.05, -0.3, 0.14) * away)
			else:
				_move_hand(root, "HandL", Vector3.ZERO)
		"derringer":
			(root.get_node("Hammer") as Node3D).rotation.x = 0.6 * _hump(since, 0.08, 0.2, 0.26, 0.4)
			var open := _hump(rel, 0.08, 0.22, 0.72, 0.84) if rel >= 0.0 else 0.0
			(root.get_node("Break") as Node3D).rotation.x = open * 1.25
			pos = Vector3(-0.04, 0.03, -0.02) * open
			rot = Vector3(0.25, 0.35, 0.2) * open
		"shotgun":
			var back := _hump(cyc, 0.36, 0.52, 0.58, 0.8) if cyc >= 0.0 else 0.0
			(root.get_node("Pump") as Node3D).position.z = -0.33 + back * 0.085
			(root.get_node("BoltFace") as Node3D).position.z = -0.035 + back * 0.05
			var fresh: Node3D = root.get_node("Fresh")
			fresh.visible = rel >= 0.12 and rel < 0.92
			if rel >= 0.0:
				# roll it over, thumb a shell up into the magazine
				var k := _ph(rel, 0.12, 0.62)
				var push := _ph(rel, 0.62, 0.9)
				var at := Vector3(-0.03, -0.2, 0.1).lerp(Vector3(0, -0.036, -0.035), k) + Vector3(0, 0.012, -0.055) * push
				fresh.position = at
				_move_hand(root, "HandL", at + Vector3(-0.012, -0.024, 0.014) - Vector3(0, -0.0105, -0.325))
				pos = Vector3(-0.03, 0.02, 0.03)
				rot = Vector3(0.28, 0.32, -0.42 + 0.05 * push)
			else:
				_move_hand(root, "HandL", Vector3(0, 0, back * 0.085))
				rot = Vector3(0.05, 0.0, -0.1) * back
		"rifle":
			var bolt: Node3D = root.get_node("Bolt")
			var fresh: Node3D = root.get_node("Fresh")
			var lift := 0.0
			var back := 0.0
			fresh.visible = false
			if rel >= 0.0:
				lift = _hump(rel, 0.08, 0.14, 0.88, 0.94)
				back = _hump(rel, 0.14, 0.24, 0.76, 0.86)
				fresh.visible = rel > 0.3 and rel < 0.7
				var k := _ph(rel, 0.3, 0.46)
				fresh.position = Vector3(-0.09, -0.12, 0.06).lerp(Vector3(0, 0.05, -0.03), k) + Vector3(0, -0.045, 0) * _ph(rel, 0.52, 0.68)
				var busy := _hump(rel, 0.26, 0.34, 0.7, 0.78)
				_move_hand(root, "HandL", (fresh.position + Vector3(-0.05, -0.034, 0.03) - Vector3(0, -0.002, -0.27)) * busy)
				pos = Vector3(-0.03, 0.0, 0.03)
				rot = Vector3(0.12, 0.3, -0.24)
			elif cyc >= 0.0:
				lift = _hump(cyc, 0.32, 0.4, 0.74, 0.82)
				back = _hump(cyc, 0.4, 0.51, 0.58, 0.72)
				var w := _hump(cyc, 0.25, 0.4, 0.75, 0.95)
				rot = Vector3(0.06, 0.03, -0.16) * w
				pos = Vector3(-0.01, -0.012, 0.0) * w
				_move_hand(root, "HandL", Vector3.ZERO)
			else:
				_move_hand(root, "HandL", Vector3.ZERO)
			bolt.rotation.z = lift * 1.15
			bolt.position.z = back * 0.072
			# the right hand goes to the bolt knob and rides it
			var on := 0.0
			if rel >= 0.0:
				on = maxf(_hump(rel, 0.0, 0.08, 0.24, 0.32), _hump(rel, 0.68, 0.76, 0.94, 1.0))
			elif cyc >= 0.0:
				on = _hump(cyc, 0.14, 0.31, 0.82, 0.98)
			var knob: Vector3 = bolt.transform * Vector3(0.044, -0.04, 0.049)
			_move_hand(root, "HandR", (knob + Vector3(0.012, -0.012, 0.03) - Vector3(0, -0.031, 0.142)) * on)
		"lever":
			var open := sin(clampf(cyc, 0.0, 1.0) * PI) if cyc >= 0.0 else 0.0
			(root.get_node("Lever") as Node3D).rotation.x = open * 0.95
			(root.get_node("TopBolt") as Node3D).position.z = -0.04 + open * 0.05
			(root.get_node("Hammer") as Node3D).rotation.x = 0.5 * open
			var fresh: Node3D = root.get_node("Fresh")
			fresh.visible = rel >= 0.15 and rel < 0.9
			if rel >= 0.0:
				var k := _ph(rel, 0.12, 0.6)
				var push := _ph(rel, 0.6, 0.88)
				var at := Vector3(0.1, -0.16, 0.12).lerp(Vector3(0.026, -0.004, -0.014), k) + Vector3(-0.012, 0, -0.04) * push
				fresh.position = at
				_move_hand(root, "HandR", at + Vector3(0.014, -0.012, 0.03) - Vector3(0, -0.026, 0.118))
				pos = Vector3(-0.05, 0.03, 0.02)
				rot = Vector3(0.2, 0.42, 0.34)
			else:
				_move_hand(root, "HandR", Vector3(0, -0.055, -0.02) * open)
				rot = Vector3(0.14, 0.0, -0.08) * open
		"bow":
			var k: float = s.get("draw", 0.0)
			_bow_string(root, k)
			var nock: Node3D = root.get_node("Nock")
			(nock.get_node("Arrow") as Node3D).visible = int(s.get("mag", 1)) > 0
			var hr: Node3D = root.get_node_or_null("HandR")
			if hr:
				hr.position = nock.position + Vector3(0.004, -0.012, 0.008)
				hr.visible = int(s.get("mag", 1)) > 0
			if since < 0.4:
				pos.z -= 0.03 * (1.0 - since / 0.4)
		"crossbow":
			var ready := 1.0 if int(s.get("mag", 1)) > 0 else 0.0
			var bolt: Node3D = root.get_node("Bolt")
			if rel >= 0.0:
				ready = _ph(rel, 0.1, 0.66)
				(root.get_node("Crank") as Node3D).rotation.x = -rel * 34.0 * (1.0 if rel < 0.66 else 0.0)
				var on := _hump(rel, 0.02, 0.1, 0.62, 0.72)
				var cr: Vector3 = (root.get_node("Crank") as Node3D).transform * Vector3(0.024, -0.043, 0)
				_move_hand(root, "HandR", (cr + Vector3(0.016, -0.01, 0.012) - Vector3(0, -0.034, 0.148)) * on)
				bolt.visible = rel > 0.74
				bolt.position = Vector3(0, 0.06, 0.1) * (1.0 - _ph(rel, 0.74, 0.9))
				pos = Vector3(-0.04, 0.0, -0.02)
				rot = Vector3(-0.22, 0.28, 0.12)
			else:
				_move_hand(root, "HandR", Vector3.ZERO)
				bolt.visible = ready > 0.0
				bolt.position = Vector3.ZERO
			_prod(root, ready)
	return [pos, rot]
