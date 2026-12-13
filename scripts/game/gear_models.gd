extends RefCounted
## Cryptid Forest 2's new gear, built in code like the rest (models.gd): the miner's pick, the lever-action
## rifle, the crossbow and its glow bolts, the searchlight, glow sticks and cold-iron rail spikes.
## Preloaded by models.gd and gear.gd (no class_name).

const IDS := ["pick", "lever", "crossbow", "searchlight"]
const GLOW := Color(0.35, 1.0, 0.45)        # glow sticks and glow bolts
const IRON_GLOW := Color(0.62, 0.85, 1.0)   # the faint frost ring round a cold-iron spike


static func has(id: String) -> bool:
	return IDS.has(id)


static func _mats() -> Dictionary:
	return {
		"iron": Mats.solid(Color(0.2, 0.2, 0.21), 0.55, 0.85),
		"steel": Mats.solid(Color(0.45, 0.46, 0.48), 0.3, 0.95),
		"blued": Mats.solid(Color(0.06, 0.07, 0.09), 0.25, 0.9),
		"brass": Mats.solid(Color(0.72, 0.55, 0.25), 0.3, 1.0),
		"walnut": Mats.solid(Color(0.32, 0.17, 0.08), 0.55),
		"ash": Mats.solid(Color(0.55, 0.42, 0.26), 0.7),
		"paint": Mats.solid(Color(0.16, 0.22, 0.15), 0.6, 0.4),
		"chrome": Mats.solid(Color(0.78, 0.79, 0.8), 0.15, 1.0),
		"rubber": Mats.solid(Color(0.06, 0.06, 0.06), 0.95),
		"glove": Mats.solid(Color(0.2, 0.16, 0.12), 0.9),
		"string": Mats.solid(Color(0.85, 0.83, 0.75), 0.8),
	}


## A round bar from a to b (radius r).
static func seg(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material, sides: int = 6) -> MeshInstance3D:
	var len := maxf(a.distance_to(b), 0.001)
	var mi := Mats.cyl(parent, r, r, len, (a + b) * 0.5, mat, Vector3.ZERO, sides)
	var up := (b - a) / len
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.basis = Basis(side, up, side.cross(up).normalized())
	return mi


## The first-person (and held, for friends) model. Returns {root, muzzle, sight_y} like Models.weapon_view.
static func weapon_view(id: String, root: Node3D, muzzle: Node3D) -> Dictionary:
	var m := _mats()
	var sight_y := 0.06
	match id:
		"pick":
			# a miner's pick: a long ash handle and a curved iron head, a point in front and a chisel behind
			Mats.cyl(root, 0.017, 0.021, 0.6, Vector3(0, 0.01, 0), m["ash"], Vector3.ZERO, 8)
			Mats.cyl(root, 0.024, 0.024, 0.08, Vector3(0, 0.29, 0), m["iron"], Vector3(PI * 0.5, 0, 0), 8)
			Mats.box(root, Vector3(0.05, 0.05, 0.05), Vector3(0, 0.295, 0), m["iron"])
			var fwd := Vector3(0, -0.26, -0.966).normalized()
			Mats.cyl(root, 0.0, 0.024, 0.24, Vector3(0, 0.295, 0) + fwd * 0.13, m["iron"], Vector3(-PI * 0.5 - 0.26, 0, 0), 6)
			Mats.ball(root, 0.004, Vector3(0, 0.295, 0) + fwd * 0.25, m["steel"])
			var back := Vector3(0, -0.26, 0.966).normalized()
			Mats.cyl(root, 0.007, 0.024, 0.18, Vector3(0, 0.295, 0) + back * 0.1, m["iron"], Vector3(PI * 0.5 + 0.26, 0, 0), 6)
			Mats.box(root, Vector3(0.036, 0.008, 0.012), Vector3(0, 0.295, 0) + back * 0.19, m["steel"])
			# a strip of rag tape on the grip
			Mats.cyl(root, 0.023, 0.023, 0.12, Vector3(0, -0.2, 0), Mats.solid(Color(0.3, 0.26, 0.2), 1.0), Vector3.ZERO, 8)
			var g := Mats.ball(root, 0.036, Vector3(0, -0.19, 0), m["glove"], Vector3(1.0, 1.25, 1.0))
			g.set_meta("hand", true)
			muzzle.position = Vector3(0, 0.26, -0.24)
		"lever":
			# a .30-30 lever-action: round barrel over a tube magazine, a brass band, the lever loop under it
			Mats.cyl(root, 0.0095, 0.0105, 0.6, Vector3(0, 0.026, -0.42), m["blued"], Vector3(PI * 0.5, 0, 0), 10)
			Mats.cyl(root, 0.0085, 0.0085, 0.47, Vector3(0, 0.004, -0.38), m["blued"], Vector3(PI * 0.5, 0, 0), 8)
			Mats.cyl(root, 0.017, 0.017, 0.018, Vector3(0, 0.015, -0.56), m["brass"], Vector3(PI * 0.5, 0, 0), 10)
			Mats.cyl(root, 0.017, 0.017, 0.018, Vector3(0, 0.015, -0.12), m["blued"], Vector3(PI * 0.5, 0, 0), 10)
			Mats.box(root, Vector3(0.036, 0.064, 0.17), Vector3(0, 0.01, -0.03), m["blued"])
			Mats.box(root, Vector3(0.037, 0.018, 0.05), Vector3(0, 0.028, -0.05), m["brass"])   # the loading gate side plate
			Mats.box(root, Vector3(0.044, 0.042, 0.24), Vector3(0, 0.0, -0.25), m["walnut"])
			Mats.box(root, Vector3(0.04, 0.085, 0.3), Vector3(0, -0.038, 0.21), m["walnut"], Vector3(0.12, 0, 0))
			Mats.box(root, Vector3(0.042, 0.09, 0.012), Vector3(0, -0.05, 0.36), m["rubber"], Vector3(0.12, 0, 0))
			# the lever: a loop for the fingers behind the trigger
			var lever := Node3D.new()
			lever.name = "Lever"
			lever.position = Vector3(0, -0.02, -0.07)
			root.add_child(lever)
			Mats.box(lever, Vector3(0.008, 0.045, 0.008), Vector3(0, -0.02, 0.0), m["blued"])
			Mats.box(lever, Vector3(0.008, 0.008, 0.15), Vector3(0, -0.044, 0.07), m["blued"])
			Mats.box(lever, Vector3(0.008, 0.04, 0.008), Vector3(0, -0.024, 0.14), m["blued"])
			Mats.box(root, Vector3(0.004, 0.02, 0.006), Vector3(0, -0.03, -0.035), m["blued"])   # trigger
			# iron sights: a buckhorn rear notch and a front post with a brass bead
			for sx: float in [-0.007, 0.007]:
				Mats.box(root, Vector3(0.008, 0.016, 0.004), Vector3(sx, 0.042, -0.2), m["blued"])
			Mats.box(root, Vector3(0.003, 0.014, 0.008), Vector3(0, 0.04, -0.71), m["blued"])
			Mats.ball(root, 0.0035, Vector3(0, 0.048, -0.71), Mats.glow(Color(1.0, 0.85, 0.5), 1.2))
			var h1 := Mats.ball(root, 0.05, Vector3(0, -0.04, -0.28), m["glove"], Vector3(1.0, 0.9, 1.6))
			var h2 := Mats.ball(root, 0.05, Vector3(0, -0.07, 0.07), m["glove"], Vector3(0.9, 1.1, 1.1))
			h1.set_meta("hand", true)
			h2.set_meta("hand", true)
			muzzle.position = Vector3(0, 0.026, -0.73)
			sight_y = 0.046
		"crossbow":
			# a crossbow: a walnut stock, a steel prod swept back, the string cocked on the latch, a glow bolt
			Mats.box(root, Vector3(0.042, 0.05, 0.5), Vector3(0, -0.01, -0.2), m["walnut"])
			Mats.box(root, Vector3(0.04, 0.09, 0.22), Vector3(0, -0.045, 0.16), m["walnut"], Vector3(0.15, 0, 0))
			Mats.box(root, Vector3(0.014, 0.006, 0.44), Vector3(0, 0.018, -0.22), m["steel"])
			Mats.box(root, Vector3(0.05, 0.04, 0.05), Vector3(0, 0.01, -0.44), m["iron"])
			for sx: float in [-1.0, 1.0]:
				var a := Vector3(sx * 0.02, 0.012, -0.44)
				var mid := Vector3(sx * 0.17, 0.012, -0.425)
				var tip := Vector3(sx * 0.3, 0.012, -0.37)
				seg(root, a, mid, 0.011, m["steel"], 6)
				seg(root, mid, tip, 0.008, m["steel"], 6)
				Mats.ball(root, 0.01, tip, m["iron"])
				var s := seg(root, tip, Vector3(sx * 0.004, 0.022, -0.14), 0.0022, m["string"], 4)
				s.name = "String%d" % int(sx + 1.0)
			# the stirrup you put your foot in to cock it
			seg(root, Vector3(-0.035, 0.0, -0.47), Vector3(-0.04, -0.01, -0.56), 0.006, m["iron"], 5)
			seg(root, Vector3(0.035, 0.0, -0.47), Vector3(0.04, -0.01, -0.56), 0.006, m["iron"], 5)
			seg(root, Vector3(-0.04, -0.01, -0.56), Vector3(0.04, -0.01, -0.56), 0.006, m["iron"], 5)
			Mats.box(root, Vector3(0.02, 0.025, 0.03), Vector3(0, 0.03, -0.13), m["iron"])   # the latch
			Mats.box(root, Vector3(0.006, 0.03, 0.01), Vector3(0, -0.045, -0.08), m["iron"])   # trigger
			Mats.box(root, Vector3(0.016, 0.022, 0.006), Vector3(0, 0.045, -0.06), m["iron"])   # peep sight
			var bolt := Node3D.new()
			bolt.name = "Bolt"
			root.add_child(bolt)
			_bolt_parts(bolt, Vector3(0, 0.026, -0.3), Vector3.FORWARD, 0.34)
			var h1 := Mats.ball(root, 0.05, Vector3(0, -0.05, -0.3), m["glove"], Vector3(1.0, 0.9, 1.5))
			var h2 := Mats.ball(root, 0.05, Vector3(0, -0.075, 0.06), m["glove"], Vector3(0.9, 1.1, 1.1))
			h1.set_meta("hand", true)
			h2.set_meta("hand", true)
			muzzle.position = Vector3(0, 0.026, -0.5)
			sight_y = 0.045
		"searchlight":
			# a big hand-held searchlight: a painted drum, a chrome bezel, a wide glass lens, a carry handle
			Mats.cyl(root, 0.095, 0.085, 0.2, Vector3(0, 0, 0), m["paint"], Vector3(PI * 0.5, 0, 0), 20)
			Mats.cyl(root, 0.105, 0.105, 0.03, Vector3(0, 0, -0.11), m["chrome"], Vector3(PI * 0.5, 0, 0), 24)
			Mats.cyl(root, 0.06, 0.08, 0.04, Vector3(0, 0, 0.12), m["paint"], Vector3(PI * 0.5, 0, 0), 16)
			for k in range(5):   # cooling fins on the back
				Mats.cyl(root, 0.088 - k * 0.004, 0.088 - k * 0.004, 0.006, Vector3(0, 0, 0.03 + k * 0.016), m["iron"], Vector3(PI * 0.5, 0, 0), 18)
			var lens_mat := Mats.unique_glow(Color(1.0, 0.95, 0.82), 0.4)
			var lens := Mats.cyl(root, 0.088, 0.088, 0.008, Vector3(0, 0, -0.124), lens_mat, Vector3(PI * 0.5, 0, 0), 24)
			lens.name = "Lens"
			root.set_meta("lens", lens_mat)
			Mats.cyl(root, 0.035, 0.03, 0.02, Vector3(0, 0, -0.105), Mats.glow(Color(1.0, 0.98, 0.9), 3.0), Vector3(PI * 0.5, 0, 0), 12)   # the bulb
			# the carry handle over the top and a switch
			seg(root, Vector3(0, 0.09, -0.06), Vector3(0, 0.15, -0.04), 0.011, m["iron"], 6)
			seg(root, Vector3(0, 0.15, -0.04), Vector3(0, 0.15, 0.07), 0.013, m["rubber"], 6)
			seg(root, Vector3(0, 0.15, 0.07), Vector3(0, 0.09, 0.08), 0.011, m["iron"], 6)
			Mats.box(root, Vector3(0.014, 0.01, 0.02), Vector3(0, 0.162, 0.0), Mats.solid(Color(0.7, 0.12, 0.08), 0.5))
			# the battery box under it
			Mats.box(root, Vector3(0.09, 0.06, 0.13), Vector3(0, -0.11, 0.03), m["paint"])
			Mats.box(root, Vector3(0.092, 0.01, 0.134), Vector3(0, -0.085, 0.03), m["iron"])
			var h := Mats.ball(root, 0.05, Vector3(0, 0.15, 0.015), m["glove"], Vector3(1.0, 1.0, 1.4))
			h.set_meta("hand", true)
			muzzle.position = Vector3(0, 0, -0.13)
			sight_y = 0.0
	return {"root": root, "muzzle": muzzle, "sight_y": sight_y}


## A glow bolt's parts along `dir` from `at` (its middle): a shaft, a green glowing head and vanes.
static func _bolt_parts(parent: Node3D, at: Vector3, dir: Vector3, length: float) -> void:
	var m := _mats()
	var a := at - dir * length * 0.5
	var b := at + dir * length * 0.5
	seg(parent, a, b, 0.0055, m["ash"], 5)
	var glow := Mats.glow(GLOW, 4.0)
	var tip := seg(parent, b, b + dir * 0.045, 0.009, glow, 6)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(dir).normalized()
	for v: Vector3 in [side, up, -side]:
		seg(parent, a + dir * 0.01 + v * 0.004, a + dir * 0.07 + v * 0.016, 0.004, Mats.solid(Color(0.25, 0.65, 0.3), 0.9), 3)


## A glow bolt stuck in something: its point at `at`, flying along `dir`. Its light is added by gear.gd.
static func stuck_bolt(dir: Vector3) -> Node3D:
	var root := Node3D.new()
	_bolt_parts(root, -dir * 0.12, dir, 0.3)
	return root


## A cracked glow stick: a green tube with a white cap.
static func glow_stick() -> Node3D:
	var root := Node3D.new()
	var tube := Mats.cyl(root, 0.013, 0.013, 0.17, Vector3.ZERO, Mats.unique_glow(GLOW, 5.0), Vector3(0, 0, PI * 0.5), 8)
	tube.name = "Tube"
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Mats.cyl(root, 0.014, 0.014, 0.02, Vector3(0.09, 0, 0), Mats.solid(Color(0.9, 0.9, 0.88), 0.6), Vector3(0, 0, PI * 0.5), 8)
	Mats.ball(root, 0.006, Vector3(0.105, 0, 0), Mats.solid(Color(0.9, 0.9, 0.88), 0.6))
	return root


## A cold-iron rail spike: a square shank, a hooked head, and (once it's in the ground) a faint frost ring
## on the floor round it, so you can see the safe spot.
static func spike(ring_r: float = 0.0) -> Node3D:
	var root := Node3D.new()
	var iron := Mats.solid(Color(0.17, 0.16, 0.15), 0.6, 0.8)
	var rust := Mats.solid(Color(0.35, 0.2, 0.12), 0.95, 0.2)
	Mats.box(root, Vector3(0.017, 0.15, 0.017), Vector3(0, 0.075, 0), iron)
	Mats.cyl(root, 0.0, 0.012, 0.03, Vector3(0, -0.012, 0), iron, Vector3(PI, 0, 0), 4)
	Mats.box(root, Vector3(0.032, 0.014, 0.05), Vector3(0, 0.155, 0.012), iron)
	Mats.box(root, Vector3(0.018, 0.02, 0.008), Vector3(0, 0.09, 0.008), rust)
	if ring_r > 0.0:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = ring_r - 0.05
		tm.outer_radius = ring_r
		tm.rings = 32
		tm.ring_segments = 4
		ring.mesh = tm
		ring.scale = Vector3(1.0, 0.15, 1.0)
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(IRON_GLOW.r, IRON_GLOW.g, IRON_GLOW.b, 0.35)
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.emission_enabled = true
		rm.emission = IRON_GLOW
		ring.material_override = rm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.name = "Ring"
		ring.position = Vector3(0, 0.03, 0)
		root.add_child(ring)
	return root


## A gas mask for a friend's face (their puppet): a rubber face piece, two round eyes and a filter.
static func mask() -> Node3D:
	var root := Node3D.new()
	var rubber := Mats.solid(Color(0.12, 0.13, 0.11), 0.85)
	Mats.ball(root, 0.105, Vector3(0, 0.07, -0.05), rubber, Vector3(1.0, 1.0, 0.75), 10)
	for sx: float in [-0.042, 0.042]:
		Mats.cyl(root, 0.03, 0.03, 0.02, Vector3(sx, 0.12, -0.125), Mats.solid(Color(0.55, 0.6, 0.55), 0.1, 0.5), Vector3(PI * 0.5, 0, 0), 10)
	Mats.cyl(root, 0.035, 0.04, 0.06, Vector3(0, 0.03, -0.15), Mats.solid(Color(0.3, 0.32, 0.28), 0.6, 0.6), Vector3(PI * 0.5, 0, 0), 10)
	return root
