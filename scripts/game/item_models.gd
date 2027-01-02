extends RefCounted
## Small models of everything you can buy, sell, find or make, for the turning icons in the shops and at the
## workbench (item_icons.gd). Any size will do: the icon fits them to its cell. Weapons are their own real models.
## Metas: "sway" = turns from side to side instead of all the way round (flat or long things), "jaws" = two hinges
## that open and snap shut, "flame" = flickers, "pulse" = its glow breathes.


static func build(id: String) -> Node3D:
	if GameData.WEAPONS.has(id) or id == "dwarf_pick":
		return _weapon("pick" if id == "dwarf_pick" else id)
	var n := Node3D.new()
	match id:
		"ammo_357": _rounds(n, 0.09, 0.34, 0.2, _brass(), _c(0.62, 0.36, 0.2, 0.4, 0.7))
		"ammo_3006": _rounds(n, 0.075, 0.62, 0.3, _brass(), _c(0.66, 0.38, 0.22, 0.4, 0.7))
		"ammo_3030": _rounds(n, 0.085, 0.5, 0.24, _brass(), _c(0.55, 0.55, 0.58, 0.5, 0.5))
		"ammo_silver": _rounds(n, 0.09, 0.34, 0.2, _brass(), _c(0.9, 0.93, 1.0, 0.2, 0.8))
		"ammo_12ga": _shells(n)
		"arrows": _shafts(n, _c(0.6, 0.6, 0.62, 0.4, 0.7), _c(0.8, 0.25, 0.15))
		"glow_bolts": _shafts(n, Mats.glow(Color(0.35, 1.0, 0.4), 1.6), _c(0.2, 0.2, 0.22))
		"silver_coin": _coin(n)
		"battery": _battery(n)
		"medkit": _medkit(n)
		"bandage": _bandage(n)
		"flare": _flare(n)
		"molotov": _molotov(n)
		"beans": _beans(n)
		"jerky": _jerky(n)
		"raw_meat": _steak(n, Color(0.78, 0.16, 0.15), Color(0.95, 0.82, 0.74))
		"cooked_meat": _steak(n, Color(0.42, 0.22, 0.1), Color(0.7, 0.48, 0.25))
		"water_bottle": _water(n)
		"lamp_oil": _oil(n)
		"wood": _logs(n)
		"plank": Mats.box(n, Vector3(0.24, 1.2, 0.05), Vector3.ZERO, _c(0.62, 0.44, 0.27))
		"cloth": _cloth(n)
		"scrap": _scrap(n)
		"coal": _lumps(n, _c(0.09, 0.09, 0.1, 0.35, 0.2), 0.2, 7)
		"wool": _lumps(n, _c(0.9, 0.87, 0.76, 1.0), 0.24, 11)
		"fur_squirrel": _pelt(n, Color(0.55, 0.36, 0.2), 0.45, 0.16)
		"hide_deer": _pelt(n, Color(0.66, 0.43, 0.24), 0.14, 0.05)
		"hide_witch": _pelt(n, Color(0.93, 0.92, 0.88), 0.14, 0.05)
		"hide_grafton": _pelt(n, Color(0.82, 0.84, 0.84), 0.0, 0.0)
		"pelt_bobcat": _pelt(n, Color(0.7, 0.5, 0.3), 0.14, 0.06, Color(0.25, 0.16, 0.1))
		"pelt_bear": _pelt(n, Color(0.17, 0.12, 0.1), 0.06, 0.06)
		"pelt_coyote": _pelt(n, Color(0.6, 0.53, 0.43), 0.42, 0.1)
		"pelt_bladenboro": _pelt(n, Color(0.08, 0.08, 0.1), 0.5, 0.05)
		"hide_chupacabra": _pelt(n, Color(0.45, 0.47, 0.42), 0.35, 0.03, Color(0.2, 0.22, 0.2), true)
		"fairy_dust": _jar(n)
		"antler_wendigo": _antler(n)
		"hair_bigfoot": _tuft(n)
		"snally_scale": _scale(n, _c(0.2, 0.42, 0.34, 0.3, 0.6), _c(0.55, 0.7, 0.45, 0.3, 0.6))
		"moth_scale": _scale(n, _c(0.3, 0.27, 0.3, 0.6, 0.2), Mats.glow(Color(0.9, 0.12, 0.08), 1.2))
		"claw_hidebehind": _twig(n)
		"alien_tech": _gizmo(n)
		"goggles": _goggles(n)
		"scope_helmet": _helmet(n)
		"gas_mask": _gas_mask(n)
		"glow_stick": _glow_sticks(n)
		"rail_spike": _spike(n)
		"trap": _trap(n)
		"duster": _coat(n, Color(0.45, 0.3, 0.17), true)
		"kevlar": _coat(n, Color(0.16, 0.18, 0.2), false)
		"canvas": _coat(n, Color(0.5, 0.45, 0.32), true)
		_: _sack(n)
	return n


## The ids with a model of their own (anything else is a little sack).
static func known(id: String) -> bool:
	var n := build(id)
	var yes := not n.has_meta("sack")
	n.free()
	return yes


static func _c(r: float, g: float, b: float, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	return Mats.solid(Color(r, g, b), rough, metal)


static func _brass() -> StandardMaterial3D:
	return _c(0.88, 0.66, 0.28, 0.3, 0.65)


static func _steel() -> StandardMaterial3D:
	return _c(0.62, 0.64, 0.67, 0.35, 0.6)


static func _weapon(id: String) -> Node3D:
	var root: Node3D = Models.weapon_view(id, false)["root"]
	if root.has_meta("fire"):
		(root.get_meta("fire") as Node).free()
		root.remove_meta("fire")
	for c in root.get_children():
		if c.has_meta("hand"):
			c.free()
	# it points down -Z: turn it side on, muzzle to the right and a little up
	var n := Node3D.new()
	n.add_child(root)
	root.rotation = Vector3(0, -PI * 0.5, 0)
	var lean := Node3D.new()
	n.remove_child(root)
	lean.add_child(root)
	lean.rotation.z = 0.72
	n.add_child(lean)
	n.set_meta("sway", true)
	return n


static func _rounds(n: Node3D, r: float, case_h: float, bullet: float, case_m: Material, lead: Material) -> void:
	for i in 3:
		var a := TAU * i / 3.0
		var p := Vector3(cos(a), 0, sin(a)) * r * 1.35
		Mats.cyl(n, r * 1.06, r * 1.06, 0.04, p + Vector3(0, 0.02, 0), case_m, Vector3.ZERO, 14)
		Mats.cyl(n, r, r, case_h, p + Vector3(0, 0.04 + case_h * 0.5, 0), case_m, Vector3.ZERO, 14)
		Mats.ball(n, r * 0.9, p + Vector3(0, 0.04 + case_h, 0), lead, Vector3(1, bullet / (r * 0.9), 1), 14)


static func _shells(n: Node3D) -> void:
	for i in 3:
		var a := TAU * i / 3.0
		var p := Vector3(cos(a), 0, sin(a)) * 0.17
		Mats.cyl(n, 0.13, 0.135, 0.16, p + Vector3(0, 0.08, 0), _brass(), Vector3.ZERO, 14)
		Mats.cyl(n, 0.125, 0.125, 0.42, p + Vector3(0, 0.37, 0), _c(0.8, 0.12, 0.1, 0.5), Vector3.ZERO, 14)
		Mats.cyl(n, 0.07, 0.11, 0.03, p + Vector3(0, 0.595, 0), _c(0.6, 0.08, 0.07, 0.6), Vector3.ZERO, 14)


static func _shafts(n: Node3D, head: Material, feather: Material) -> void:
	for i in 3:
		var s := Node3D.new()
		n.add_child(s)
		s.rotation = Vector3(0.14 * (i - 1), i * 1.1, 0.5 + 0.2 * (i - 1))
		Mats.cyl(s, 0.022, 0.022, 1.3, Vector3.ZERO, _c(0.72, 0.56, 0.36), Vector3.ZERO, 8)
		Mats.cyl(s, 0.0, 0.06, 0.17, Vector3(0, 0.72, 0), head, Vector3.ZERO, 8)
		for k in 3:
			var f := Mats.box(s, Vector3(0.012, 0.24, 0.09), Vector3.ZERO, feather)
			f.rotation.y = TAU * k / 3.0
			f.position = Vector3(0, -0.5, 0) + f.basis.z * 0.055


static func _coin(n: Node3D) -> void:
	var up := Vector3(PI * 0.5, 0, 0)
	var m := _c(0.82, 0.85, 0.9, 0.25, 0.7)
	var dark := _c(0.55, 0.58, 0.63, 0.4, 0.7)
	Mats.cyl(n, 0.5, 0.5, 0.07, Vector3.ZERO, m, up, 32)
	for side in [-1.0, 1.0]:
		Mats.cyl(n, 0.41, 0.41, 0.01, Vector3(0, 0, side * 0.036), dark, up, 32)
		for k in 5:   # a star on each face
			var ray := Mats.box(n, Vector3(0.09, 0.28, 0.02), Vector3.ZERO, m)
			ray.rotation.z = TAU * k / 5.0
			ray.position = ray.basis.y * 0.13 + Vector3(0, 0, side * 0.045)


static func _battery(n: Node3D) -> void:
	for x in [-0.2, 0.2]:
		Mats.cyl(n, 0.17, 0.17, 0.42, Vector3(x, -0.12, 0), _c(0.12, 0.12, 0.13, 0.4), Vector3.ZERO, 20)
		Mats.cyl(n, 0.171, 0.171, 0.24, Vector3(x, 0.21, 0), _c(0.85, 0.5, 0.2, 0.3, 0.5), Vector3.ZERO, 20)
		Mats.cyl(n, 0.055, 0.055, 0.06, Vector3(x, 0.36, 0), _steel(), Vector3.ZERO, 12)


static func _medkit(n: Node3D) -> void:
	var red := _c(0.85, 0.1, 0.1, 0.6)
	Mats.box(n, Vector3(0.95, 0.66, 0.34), Vector3.ZERO, _c(0.93, 0.92, 0.88, 0.6))
	Mats.box(n, Vector3(0.97, 0.03, 0.36), Vector3(0, 0.1, 0), _c(0.6, 0.6, 0.58))
	for z in [-0.175, 0.175]:
		Mats.box(n, Vector3(0.36, 0.12, 0.02), Vector3(0, -0.06, z), red)
		Mats.box(n, Vector3(0.12, 0.36, 0.022), Vector3(0, -0.06, z), red)
	for x in [-0.14, 0.14]:
		Mats.box(n, Vector3(0.04, 0.12, 0.05), Vector3(x, 0.38, 0), red)
	Mats.box(n, Vector3(0.32, 0.05, 0.06), Vector3(0, 0.45, 0), red)


static func _bandage(n: Node3D) -> void:
	var w := _c(0.95, 0.92, 0.85)
	Mats.cyl(n, 0.3, 0.3, 0.42, Vector3.ZERO, w, Vector3.ZERO, 22)
	Mats.cyl(n, 0.2, 0.2, 0.43, Vector3.ZERO, _c(0.78, 0.74, 0.66), Vector3.ZERO, 22)
	Mats.cyl(n, 0.09, 0.09, 0.44, Vector3.ZERO, _c(0.5, 0.46, 0.4), Vector3.ZERO, 14)
	Mats.box(n, Vector3(0.5, 0.42, 0.02), Vector3(0.22, 0, 0.29), w)
	Mats.box(n, Vector3(0.14, 0.05, 0.03), Vector3(0.32, 0, 0.295), _c(0.85, 0.1, 0.1))
	Mats.box(n, Vector3(0.05, 0.14, 0.03), Vector3(0.32, 0, 0.295), _c(0.85, 0.1, 0.1))


static func _flare(n: Node3D) -> void:
	var s := Node3D.new()
	n.add_child(s)
	s.rotation.z = -0.5
	Mats.cyl(s, 0.085, 0.085, 0.85, Vector3.ZERO, _c(0.85, 0.13, 0.1, 0.6), Vector3.ZERO, 14)
	Mats.cyl(s, 0.088, 0.088, 0.1, Vector3(0, -0.18, 0), _c(0.95, 0.9, 0.75), Vector3.ZERO, 14)
	Mats.cyl(s, 0.06, 0.06, 0.08, Vector3(0, 0.46, 0), _c(0.3, 0.3, 0.3), Vector3.ZERO, 12)
	_flame(s, Vector3(0, 0.56, 0), 0.13, Color(1.0, 0.3, 0.25), Color(1.0, 0.85, 0.75))


static func _flame(n: Node3D, at: Vector3, r: float, outer: Color, inner: Color) -> void:
	var f := Node3D.new()
	n.add_child(f)
	f.position = at
	Mats.ball(f, r, Vector3(0, r * 0.6, 0), Mats.glow(outer, 1.5), Vector3(0.8, 1.5, 0.8), 10)
	Mats.ball(f, r * 0.55, Vector3(0, r * 0.3, 0), Mats.glow(inner, 2.0), Vector3(1.1, 1.5, 1.1), 10)
	var top := n
	while top.get_parent() is Node3D:
		top = top.get_parent()
	top.set_meta("flame", f)


static func _molotov(n: Node3D) -> void:
	var g := _c(0.5, 0.3, 0.12, 0.15, 0.1)
	Mats.cyl(n, 0.2, 0.21, 0.5, Vector3(0, -0.2, 0), g, Vector3.ZERO, 18)
	Mats.cyl(n, 0.075, 0.2, 0.18, Vector3(0, 0.14, 0), g, Vector3.ZERO, 18)
	Mats.cyl(n, 0.07, 0.075, 0.22, Vector3(0, 0.33, 0), g, Vector3.ZERO, 14)
	Mats.cyl(n, 0.212, 0.212, 0.2, Vector3(0, -0.2, 0), _c(0.85, 0.8, 0.65), Vector3.ZERO, 18)
	Mats.box(n, Vector3(0.1, 0.2, 0.07), Vector3(0.03, 0.5, 0), _c(0.88, 0.85, 0.75), Vector3(0, 0, -0.25))
	_flame(n, Vector3(0.06, 0.6, 0), 0.13, Color(1.0, 0.45, 0.08), Color(1.0, 0.85, 0.35))


static func _beans(n: Node3D) -> void:
	Mats.cyl(n, 0.3, 0.3, 0.72, Vector3.ZERO, _steel(), Vector3.ZERO, 24)
	Mats.cyl(n, 0.305, 0.305, 0.54, Vector3.ZERO, _c(0.72, 0.16, 0.1, 0.6), Vector3.ZERO, 24)
	Mats.cyl(n, 0.308, 0.308, 0.07, Vector3(0, 0.18, 0), _c(0.95, 0.8, 0.4, 0.6), Vector3.ZERO, 24)
	Mats.cyl(n, 0.265, 0.265, 0.02, Vector3(0, 0.36, 0), _c(0.45, 0.46, 0.48, 0.4, 0.6), Vector3.ZERO, 24)
	for z in [-1.0, 1.0]:
		for k in 3:
			Mats.ball(n, 0.06, Vector3(-0.1 + k * 0.1, -0.08 - (k % 2) * 0.08, z * 0.29), _c(0.9, 0.62, 0.35), Vector3(1.2, 0.8, 0.5), 10)


static func _jerky(n: Node3D) -> void:
	for i in 4:
		Mats.box(n, Vector3(0.15, 0.85 - i % 2 * 0.15, 0.045), Vector3(-0.24 + i * 0.16, (i % 2) * 0.05, (i % 2) * 0.05),
			_c(0.48 - i % 2 * 0.1, 0.17, 0.09, 0.5), Vector3(0.05 * i, 0.25 * (i - 1.5), 0.12 * (i - 1.5)))


static func _steak(n: Node3D, meat: Color, fat: Color) -> void:
	var m := Mats.solid(meat, 0.45)
	var f := Mats.solid(fat, 0.6)
	var s := Node3D.new()
	n.add_child(s)
	s.rotation.x = PI * 0.5 - 0.3
	Mats.cyl(s, 0.4, 0.4, 0.15, Vector3(-0.1, 0, 0), f, Vector3.ZERO, 24)
	Mats.cyl(s, 0.35, 0.35, 0.17, Vector3(-0.08, 0, 0.01), m, Vector3.ZERO, 24)
	Mats.cyl(s, 0.24, 0.24, 0.15, Vector3(0.3, 0, 0.12), f, Vector3.ZERO, 20)
	Mats.cyl(s, 0.2, 0.2, 0.17, Vector3(0.28, 0, 0.12), m, Vector3.ZERO, 20)
	Mats.cyl(s, 0.08, 0.08, 0.19, Vector3(-0.12, 0, -0.08), _c(0.95, 0.92, 0.85), Vector3.ZERO, 12)
	n.set_meta("sway", true)


static func _water(n: Node3D) -> void:
	var b := _c(0.45, 0.72, 0.92, 0.12, 0.1)
	Mats.cyl(n, 0.2, 0.2, 0.66, Vector3(0, -0.12, 0), b, Vector3.ZERO, 20)
	Mats.cyl(n, 0.085, 0.2, 0.16, Vector3(0, 0.29, 0), b, Vector3.ZERO, 20)
	Mats.cyl(n, 0.1, 0.1, 0.1, Vector3(0, 0.42, 0), _c(0.95, 0.95, 0.97, 0.5), Vector3.ZERO, 14)
	Mats.cyl(n, 0.205, 0.205, 0.24, Vector3(0, -0.1, 0), _c(0.12, 0.3, 0.68, 0.5), Vector3.ZERO, 20)
	Mats.cyl(n, 0.207, 0.207, 0.05, Vector3(0, -0.1, 0), _c(0.95, 0.95, 0.97, 0.5), Vector3.ZERO, 20)


static func _oil(n: Node3D) -> void:
	var t := _c(0.72, 0.2, 0.12, 0.4, 0.3)
	Mats.box(n, Vector3(0.52, 0.62, 0.3), Vector3(0, -0.1, 0), t)
	Mats.box(n, Vector3(0.36, 0.26, 0.31), Vector3(0, -0.1, 0), _c(0.95, 0.82, 0.4, 0.6))
	Mats.ball(n, 0.07, Vector3(0, -0.12, 0.15), _c(0.15, 0.12, 0.1), Vector3(1, 1.3, 0.3), 12)
	Mats.ball(n, 0.07, Vector3(0, -0.12, -0.15), _c(0.15, 0.12, 0.1), Vector3(1, 1.3, 0.3), 12)
	Mats.cyl(n, 0.04, 0.06, 0.24, Vector3(0.17, 0.3, 0), _steel(), Vector3(0, 0, -0.35), 12)
	for x in [-0.2, 0.04]:
		Mats.box(n, Vector3(0.035, 0.13, 0.05), Vector3(x, 0.27, 0), _steel())
	Mats.box(n, Vector3(0.28, 0.035, 0.05), Vector3(-0.08, 0.34, 0), _steel())


static func _logs(n: Node3D) -> void:
	for i in 3:
		var p: Vector3 = [Vector3(-0.17, -0.13, 0), Vector3(0.17, -0.13, 0), Vector3(0, 0.16, 0)][i]
		Mats.cyl(n, 0.165, 0.165, 0.95, p, _c(0.4, 0.27, 0.16), Vector3(PI * 0.5, 0, 0), 12)
		Mats.cyl(n, 0.135, 0.135, 0.965, p, _c(0.8, 0.62, 0.4), Vector3(PI * 0.5, 0, 0), 12)
		Mats.cyl(n, 0.06, 0.06, 0.975, p, _c(0.66, 0.47, 0.28), Vector3(PI * 0.5, 0, 0), 10)


static func _cloth(n: Node3D) -> void:
	for i in 4:
		Mats.box(n, Vector3(0.82 - i * 0.03, 0.1, 0.58 - i * 0.02), Vector3(0, -0.16 + i * 0.11, 0),
			[_c(0.35, 0.45, 0.58), _c(0.82, 0.76, 0.62), _c(0.62, 0.22, 0.2), _c(0.82, 0.76, 0.62)][i], Vector3(0, 0.07 * (i % 2), 0))


static func _scrap(n: Node3D) -> void:
	var rust := _c(0.55, 0.3, 0.17, 0.8, 0.3)
	Mats.cyl(n, 0.3, 0.3, 0.1, Vector3(-0.08, 0, 0.06), _steel(), Vector3(PI * 0.5, 0, 0), 20)
	Mats.cyl(n, 0.11, 0.11, 0.12, Vector3(-0.08, 0, 0.06), _c(0.12, 0.12, 0.13), Vector3(PI * 0.5, 0, 0), 14)
	for k in 8:
		var t := Mats.box(n, Vector3(0.11, 0.12, 0.1), Vector3.ZERO, _steel())
		t.rotation.z = TAU * k / 8.0
		t.position = Vector3(-0.08, 0, 0.06) + t.basis.y * 0.33
	Mats.cyl(n, 0.075, 0.075, 0.95, Vector3(0.1, 0, -0.14), rust, Vector3(0, 0, -0.7), 12)
	Mats.box(n, Vector3(0.5, 0.34, 0.03), Vector3(0.15, -0.28, 0.02), rust, Vector3(0.3, 0.2, 0.2))


static func _lumps(n: Node3D, m: Material, r: float, count: int) -> void:
	for i in count:
		var a := i * 2.4
		var k := sqrt(float(i) / count)
		Mats.ball(n, r * (1.15 - k * 0.35), Vector3(cos(a) * k * 0.38, (1.0 - k) * 0.25 - 0.08, sin(a) * k * 0.38), m,
			Vector3(1, 0.85, 1), 6 if r < 0.22 else 12)


## A skin laid out flat, facing you: body, neck, four legs and a tail (`tail` long, `fluff` thick).
static func _pelt(n: Node3D, col: Color, tail: float, fluff: float, marks: Color = Color(0, 0, 0, 0), spines: bool = false) -> void:
	var m := Mats.solid(col, 1.0)
	var back := Mats.solid(Color(0.8, 0.66, 0.52), 0.9)
	var parts := [[Vector3(0, 0.14, 0), Vector3(0.36, 0.28, 0)], [Vector3(0, -0.16, 0), Vector3(0.38, 0.3, 0)], [Vector3(0, 0, 0), Vector3(0.31, 0.36, 0)],
		[Vector3(0, 0.44, 0), Vector3(0.15, 0.15, 0)], [Vector3(-0.07, 0.55, 0), Vector3(0.04, 0.07, -0.3)], [Vector3(0.07, 0.55, 0), Vector3(0.04, 0.07, 0.3)],
		[Vector3(-0.38, 0.3, 0), Vector3(0.19, 0.12, 0.75)], [Vector3(0.38, 0.3, 0), Vector3(0.19, 0.12, -0.75)],
		[Vector3(-0.38, -0.34, 0), Vector3(0.2, 0.13, -0.75)], [Vector3(0.38, -0.34, 0), Vector3(0.2, 0.13, 0.75)]]
	for p: Array in parts:
		var s: Vector3 = p[1]
		var b := Mats.ball(n, 1.0, p[0], m, Vector3(s.x, s.y, 0.035 + fluff * 0.25), 16)
		b.rotation.z = -s.z
		var u := Mats.ball(n, 1.0, p[0] + Vector3(0, 0, -0.02), back, Vector3(s.x * 0.94, s.y * 0.94, 0.03 + fluff * 0.22), 16)
		u.rotation.z = -s.z
	if tail > 0.0:
		Mats.ball(n, 1.0, Vector3(0, -0.4 - tail * 0.5, 0), m, Vector3(0.035 + fluff * 0.6, tail * 0.62, 0.03 + fluff * 0.4), 12)
	if marks.a > 0.0:
		var mm := Mats.solid(marks, 1.0)
		for i in 9:
			Mats.ball(n, 0.035, Vector3(((i % 3) - 1) * 0.13, 0.25 - (i / 3) * 0.2 + (i % 2) * 0.05, 0.03 + fluff * 0.25), mm, Vector3(1.2, 1, 0.5), 8)
	if spines:
		for i in 6:
			Mats.cyl(n, 0.0, 0.025, 0.14, Vector3(0, 0.36 - i * 0.13, 0.08), _c(0.85, 0.82, 0.7), Vector3(PI * 0.5 - 0.5, 0, 0), 6)
	n.set_meta("sway", true)


static func _jar(n: Node3D) -> void:
	Mats.cyl(n, 0.26, 0.26, 0.55, Vector3(0, -0.05, 0), Mats.glass(), Vector3.ZERO, 20)
	Mats.cyl(n, 0.22, 0.22, 0.1, Vector3(0, 0.29, 0), _c(0.6, 0.42, 0.25), Vector3.ZERO, 16)
	Mats.cyl(n, 0.24, 0.25, 0.14, Vector3(0, -0.24, 0), Mats.glow(Color(0.95, 0.65, 1.0), 0.9), Vector3.ZERO, 20)
	var specks := Node3D.new()
	n.add_child(specks)
	for i in 9:
		Mats.ball(specks, 0.025, Vector3(cos(i * 2.4) * 0.15, -0.12 + i * 0.035, sin(i * 2.4) * 0.15), Mats.glow(Color(1.0, 0.85, 1.0), 2.0), Vector3.ONE, 6)
	n.set_meta("pulse", specks)


static func _rod(n: Node3D, a: Vector3, b: Vector3, r0: float, r1: float, m: Material) -> void:
	var c := Mats.cyl(n, r1, r0, a.distance_to(b), (a + b) * 0.5, m, Vector3.ZERO, 8)
	c.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	Mats.ball(n, r1, b, m, Vector3.ONE, 8)


static func _antler(n: Node3D) -> void:
	var m := _c(0.85, 0.77, 0.6, 0.7)
	var pts := [Vector3(-0.25, -0.5, 0), Vector3(-0.22, -0.2, 0.05), Vector3(-0.05, 0.1, 0.1), Vector3(0.1, 0.35, 0.05), Vector3(0.1, 0.62, -0.05)]
	for i in 4:
		_rod(n, pts[i], pts[i + 1], 0.075 - i * 0.015, 0.06 - i * 0.015, m)
	_rod(n, pts[1], Vector3(-0.45, 0.15, 0.1), 0.05, 0.012, m)
	_rod(n, pts[2], Vector3(0.35, 0.12, 0.2), 0.045, 0.012, m)
	_rod(n, pts[2], Vector3(-0.25, 0.48, 0.05), 0.045, 0.012, m)
	_rod(n, pts[3], Vector3(0.4, 0.5, 0.0), 0.035, 0.01, m)
	Mats.ball(n, 0.1, pts[0], _c(0.45, 0.12, 0.1), Vector3(1, 0.5, 1), 10)


static func _tuft(n: Node3D) -> void:
	for i in 16:
		var a := i * 2.4
		var k := sqrt(i / 16.0)
		_rod(n, Vector3(cos(a) * 0.05 * k, -0.4, sin(a) * 0.05 * k), Vector3(cos(a) * 0.35 * k, 0.45 - k * 0.15, sin(a) * 0.35 * k), 0.035, 0.008,
			_c(0.36 + 0.06 * (i % 3), 0.22 + 0.04 * (i % 3), 0.12))
	Mats.cyl(n, 0.085, 0.085, 0.08, Vector3(0, -0.25, 0), _c(0.75, 0.2, 0.15), Vector3.ZERO, 12)


static func _scale(n: Node3D, m: Material, mark: Material) -> void:
	Mats.ball(n, 1.0, Vector3(0, -0.06, 0), m, Vector3(0.36, 0.42, 0.06), 20)
	Mats.cyl(n, 0.0, 0.27, 0.42, Vector3(0, 0.37, 0), m, Vector3.ZERO, 4).scale = Vector3(1.25, 1, 0.22)
	Mats.ball(n, 1.0, Vector3(0, -0.14, 0.03), mark, Vector3(0.19, 0.22, 0.05), 16)
	Mats.ball(n, 1.0, Vector3(0, -0.14, 0.06), _c(0.07, 0.07, 0.08, 0.3), Vector3(0.08, 0.1, 0.035), 12)
	Mats.box(n, Vector3(0.02, 0.6, 0.02), Vector3(0, 0.22, 0.05), mark)
	n.set_meta("sway", true)


static func _twig(n: Node3D) -> void:
	var m := _c(0.34, 0.25, 0.17)
	_rod(n, Vector3(-0.3, -0.5, 0), Vector3(-0.1, -0.1, 0.05), 0.07, 0.06, m)
	_rod(n, Vector3(-0.1, -0.1, 0.05), Vector3(0.05, 0.25, 0.0), 0.06, 0.05, m)
	_rod(n, Vector3(0.05, 0.25, 0.0), Vector3(0.32, 0.45, -0.05), 0.05, 0.02, m)
	Mats.ball(n, 0.085, Vector3(-0.1, -0.1, 0.05), m, Vector3.ONE, 8)
	Mats.ball(n, 0.072, Vector3(0.05, 0.25, 0.0), m, Vector3.ONE, 8)
	_rod(n, Vector3(0.32, 0.45, -0.05), Vector3(0.48, 0.38, -0.05), 0.022, 0.003, _c(0.08, 0.07, 0.07, 0.3))
	_rod(n, Vector3(-0.2, -0.3, 0.02), Vector3(-0.42, -0.15, 0.05), 0.025, 0.01, m)
	Mats.ball(n, 0.07, Vector3(-0.44, -0.11, 0.05), _c(0.3, 0.5, 0.2), Vector3(0.6, 1.2, 0.3), 8)


static func _gizmo(n: Node3D) -> void:
	Mats.ball(n, 0.28, Vector3.ZERO, _c(0.7, 0.74, 0.8, 0.2, 0.7), Vector3(1, 0.8, 1), 20)
	var core := Node3D.new()
	n.add_child(core)
	Mats.ball(core, 0.15, Vector3(0, 0.2, 0), Mats.glow(Color(0.3, 1.0, 0.75), 1.8), Vector3.ONE, 14)
	for k in 6:
		Mats.ball(core, 0.045, Vector3(cos(TAU * k / 6.0) * 0.285, 0, sin(TAU * k / 6.0) * 0.285), Mats.glow(Color(0.3, 1.0, 0.75), 1.8), Vector3.ONE, 8)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.48
	ring.mesh = tm
	ring.material_override = _steel()
	ring.rotation = Vector3(0.35, 0, 0.2)
	n.add_child(ring)
	n.set_meta("pulse", core)


static func _goggles(n: Node3D) -> void:
	var d := _c(0.15, 0.16, 0.16, 0.5)
	Mats.box(n, Vector3(0.7, 0.3, 0.2), Vector3(0, 0, -0.05), d)
	var fw := Vector3(PI * 0.5, 0, 0)
	for x in [-0.19, 0.19]:
		Mats.cyl(n, 0.14, 0.15, 0.34, Vector3(x, 0, 0.16), d, fw, 18)
		Mats.cyl(n, 0.15, 0.15, 0.05, Vector3(x, 0, 0.32), _c(0.4, 0.42, 0.42, 0.4, 0.5), fw, 18)
		Mats.cyl(n, 0.11, 0.11, 0.02, Vector3(x, 0, 0.345), Mats.glow(Color(0.25, 1.0, 0.35), 1.1), fw, 18)
		Mats.box(n, Vector3(0.05, 0.14, 0.5), Vector3(x * 1.8, 0, -0.3), _c(0.3, 0.33, 0.22))
	Mats.box(n, Vector3(0.66, 0.14, 0.05), Vector3(0, 0, -0.55), _c(0.3, 0.33, 0.22))


static func _helmet(n: Node3D) -> void:
	var h: Node3D = preload("res://scripts/game/gear_models.gd").helmet(true)
	h.rotation.y = PI      # (the scopes towards you)
	h.position.y = -0.1
	n.add_child(h)


static func _gas_mask(n: Node3D) -> void:
	var rub := _c(0.24, 0.27, 0.23, 0.6)
	Mats.ball(n, 0.38, Vector3(0, 0.06, 0), rub, Vector3(0.92, 1.1, 0.75), 20)
	var fw := Vector3(PI * 0.5, 0, 0)
	for x in [-0.16, 0.16]:
		Mats.cyl(n, 0.13, 0.13, 0.08, Vector3(x, 0.14, 0.24), _steel(), fw, 18)
		Mats.cyl(n, 0.1, 0.1, 0.09, Vector3(x, 0.14, 0.245), _c(0.95, 0.72, 0.3, 0.1, 0.3), fw, 18)
	Mats.cyl(n, 0.15, 0.15, 0.26, Vector3(0, -0.2, 0.34), _c(0.38, 0.4, 0.34, 0.5), Vector3(PI * 0.5 + 0.35, 0, 0), 18)
	Mats.cyl(n, 0.12, 0.12, 0.02, Vector3(0, -0.245, 0.47), _c(0.1, 0.1, 0.1), Vector3(PI * 0.5 + 0.35, 0, 0), 18)


static func _glow_sticks(n: Node3D) -> void:
	for i in 3:
		var s := Node3D.new()
		n.add_child(s)
		s.rotation = Vector3(0, i * 1.0, 0.45 * (i - 1))
		Mats.cyl(s, 0.06, 0.06, 0.8, Vector3.ZERO, Mats.glow(Color(0.3, 1.0, 0.4), 1.3), Vector3.ZERO, 12)
		Mats.cyl(s, 0.07, 0.07, 0.1, Vector3(0, -0.42, 0), _c(0.85, 0.87, 0.85), Vector3.ZERO, 12)
		Mats.ball(s, 0.06, Vector3(0, 0.4, 0), Mats.glow(Color(0.3, 1.0, 0.4), 1.3), Vector3.ONE, 10)


static func _spike(n: Node3D) -> void:
	var m := _c(0.4, 0.38, 0.38, 0.5, 0.5)
	for i in 2:
		var s := Node3D.new()
		n.add_child(s)
		s.rotation.z = 0.5 - i * 1.0
		s.position.z = i * 0.14 - 0.07
		Mats.box(s, Vector3(0.1, 0.8, 0.1), Vector3.ZERO, m)
		Mats.cyl(s, 0.07, 0.0, 0.16, Vector3(0, -0.47, 0), m, Vector3(0, PI * 0.25, 0), 4)
		Mats.box(s, Vector3(0.25, 0.07, 0.19), Vector3(0.03, 0.42, 0), _c(0.52, 0.3, 0.2, 0.7, 0.3))


static func _trap(n: Node3D) -> void:
	var m := _steel()
	var dark := _c(0.28, 0.28, 0.3, 0.5, 0.5)
	Mats.box(n, Vector3(1.1, 0.03, 0.1), Vector3.ZERO, dark)
	Mats.cyl(n, 0.13, 0.13, 0.03, Vector3(0, 0.05, 0), _c(0.55, 0.3, 0.17, 0.7, 0.3), Vector3.ZERO, 16)
	for sx in [-1.0, 1.0]:
		Mats.cyl(n, 0.07, 0.07, 0.1, Vector3(sx * 0.48, 0.05, 0), dark, Vector3(PI * 0.5, 0, 0), 12)
	var jaws := []
	for side in [-1.0, 1.0]:
		var hinge := Node3D.new()
		n.add_child(hinge)
		hinge.position.y = 0.04
		for i in 9:
			var a0 := PI * i / 9.0
			var a1 := PI * (i + 1) / 9.0
			var p0 := Vector3(cos(a0), sin(a0), 0) * 0.4
			var p1 := Vector3(cos(a1), sin(a1), 0) * 0.4
			_rod(hinge, p0, p1, 0.024, 0.024, m)
			if i > 0 and i < 8:
				_rod(hinge, p0, p0 * 0.8, 0.03, 0.004, m)
		hinge.rotation.x = side * 1.25
		jaws.append(hinge)
	n.set_meta("jaws", jaws)


static func _coat(n: Node3D, col: Color, sleeves: bool) -> void:
	var m := Mats.solid(col, 0.9)
	var d := Mats.solid(col.darkened(0.4), 0.9)
	var long := 0.3 if sleeves else 0.0
	Mats.box(n, Vector3(0.54, 0.7 + long, 0.24), Vector3(0, -long * 0.5, 0), m)
	Mats.box(n, Vector3(0.02, 0.7 + long, 0.25), Vector3(0, -long * 0.5, 0), d)
	for x in [-1.0, 1.0]:
		Mats.box(n, Vector3(0.16, 0.09, 0.26), Vector3(x * 0.2, 0.37, 0), m, Vector3(0, 0, -x * 0.3))
		if sleeves:
			Mats.box(n, Vector3(0.17, 0.72, 0.19), Vector3(x * 0.38, 0.02, 0), m, Vector3(0, 0, x * 0.2))
			Mats.box(n, Vector3(0.15, 0.14, 0.27), Vector3(x * 0.1, 0.36, 0.02), d, Vector3(0, 0, x * 0.5))
			Mats.box(n, Vector3(0.17, 0.05, 0.26), Vector3(x * 0.15, -0.2, 0), d)
		else:
			Mats.box(n, Vector3(0.14, 0.2, 0.07), Vector3(x * 0.15, -0.16, 0.14), d)
			Mats.box(n, Vector3(0.05, 0.1, 0.26), Vector3(x * 0.29, -0.05, 0), d)
	if not sleeves:
		Mats.box(n, Vector3(0.34, 0.1, 0.02), Vector3(0, 0.14, 0.13), _c(0.8, 0.8, 0.76))


static func _sack(n: Node3D) -> void:
	var m := _c(0.62, 0.5, 0.34, 1.0)
	Mats.ball(n, 0.38, Vector3(0, -0.08, 0), m, Vector3(1, 0.95, 0.85), 16)
	Mats.cyl(n, 0.2, 0.1, 0.16, Vector3(0, 0.34, 0), m, Vector3.ZERO, 12)
	Mats.cyl(n, 0.11, 0.11, 0.05, Vector3(0, 0.27, 0), _c(0.4, 0.26, 0.15), Vector3.ZERO, 12)
	n.set_meta("sack", true)
