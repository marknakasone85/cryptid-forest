extends RefCounted
## Cryptid Forest 2's new gear, built in code like the rest (models.gd): the crossbow's glow bolts, the
## searchlight, glow sticks and cold-iron rail spikes (its guns and pick are in gun_models.gd).
## Preloaded by models.gd and gear.gd (no class_name).

const K := preload("res://scripts/game/gun_kit.gd")
const IDS := ["searchlight"]   # (the pick, the lever-action and the crossbow are in gun_models.gd)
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
static func weapon_view(id: String, root: Node3D, muzzle: Node3D, hands: bool = true, arms: bool = true) -> Dictionary:
	var m := _mats()
	var sight_y := 0.06
	match id:
		"searchlight":
			# a big hand-held searchlight: a painted drum, a chrome bezel, a wide glass lens, a carry handle
			var paint := K.steel("sl_paint", Color(0.13, 0.19, 0.12), Color(0.42, 0.43, 0.42), 0.5, 1.0, 0.25)
			var prof: Array = [[0.142, 0.04], [0.14, 0.056], [0.105, 0.074]]
			for k in range(6):   # cooling fins on the back
				prof.append_array([[0.1 - k * 0.013, 0.076], [0.099 - k * 0.013, 0.09], [0.094 - k * 0.013, 0.09], [0.093 - k * 0.013, 0.078]])
			prof.append_array([[0.018, 0.087], [-0.09, 0.0955]])
			K.turned(root, "sl_drum", prof, 0.0, paint, 32)
			K.turned(root, "sl_bezel", [[-0.088, 0.1], [-0.09, 0.1045], [-0.121, 0.1055], [-0.126, 0.102], [-0.126, 0.09], [-0.112, 0.088]], 0.0, K.bright(), 36)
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
			K.bar(root, "sl_batt", 0.095, -0.035, -0.112, 0.045, 0.03, paint, 8.0, 0.004)
			K.bar(root, "sl_strap", 0.045, 0.015, -0.108, 0.047, 0.036, K.iron(), 8.0, 0.002)
			if hands:
				var h := K.hand(root, "sl_r", Vector3(0, 0.15, 0.015), Vector3(0, 0.0, -1.0), Vector3(0.75, 0.66, 0), Vector2(0.013, 0.013), {"elbow": Vector3(0.4, -0.35, 0.85)})
				if not arms:
					h.get_node("Arm").free()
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
## The scope helmet from Hank's army surplus: an olive steel shell with a strap, and four scopes side by side on an
## arm in front of the eyes (the outer two look out to the sides). `big` = the shop's icon, scopes lit.
static func helmet(big: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "ScopeHelmet"
	var olive := Mats.solid(Color(0.21, 0.235, 0.14), 0.78, 0.1)
	var dark := Mats.solid(Color(0.07, 0.075, 0.07), 0.55, 0.3)
	var steel := Mats.solid(Color(0.3, 0.31, 0.31), 0.4, 0.8)
	var web := Mats.solid(Color(0.33, 0.31, 0.2), 0.95)
	var fw := Vector3(PI * 0.5, 0, 0)
	# the shell: a dome, flat under, with a rim and ear covers
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 0.118
	dm.height = 0.118
	dm.is_hemisphere = true
	dm.radial_segments = 28
	dm.rings = 10
	dome.mesh = dm
	dome.material_override = olive
	dome.scale = Vector3(1.0, 1.06, 1.16)
	dome.position = Vector3(0, 0.118, 0.006)
	root.add_child(dome)
	var rim := Mats.cyl(root, 0.119, 0.123, 0.022, Vector3(0, 0.112, 0.006), olive, Vector3.ZERO, 28)
	rim.scale = Vector3(1.0, 1.0, 1.16)
	for sx: float in [-1.0, 1.0]:
		Mats.box(root, Vector3(0.016, 0.075, 0.09), Vector3(sx * 0.108, 0.08, 0.025), olive)
		Mats.box(root, Vector3(0.012, 0.014, 0.12), Vector3(sx * 0.118, 0.135, 0.01), dark)      # the side rails
		Mats.box(root, Vector3(0.006, 0.1, 0.014), Vector3(sx * 0.096, 0.02, 0.0), web, Vector3(0, 0, sx * -0.22))
	Mats.box(root, Vector3(0.075, 0.05, 0.03), Vector3(0, 0.16, 0.135), dark)                    # its battery, at the back
	Mats.box(root, Vector3(0.05, 0.06, 0.02), Vector3(0, 0.155, -0.131), steel)                  # the mount and its arm
	Mats.box(root, Vector3(0.022, 0.02, 0.07), Vector3(0, 0.125, -0.158), steel)
	Mats.box(root, Vector3(0.15, 0.016, 0.02), Vector3(0, 0.105, -0.168), dark)
	var lit := 1.5 if big else 0.7
	for i in range(4):
		var x := (float(i) - 1.5) * 0.041
		var out := [0.42, 0.06, -0.06, -0.42][i] as float
		var green := i == 1 or i == 2
		var tube := Node3D.new()
		tube.position = Vector3(x, 0.082, -0.158 + absf(x) * 0.28)
		tube.rotation.y = out
		root.add_child(tube)
		Mats.cyl(tube, 0.0195, 0.0175, 0.07, Vector3(0, 0, -0.01), dark, fw, 16)
		Mats.cyl(tube, 0.0215, 0.0215, 0.014, Vector3(0, 0, -0.045), steel, fw, 16)
		Mats.cyl(tube, 0.0165, 0.0165, 0.004, Vector3(0, 0, -0.052), Mats.glow(Color(0.25, 1.0, 0.35) if green else Color(1.0, 0.42, 0.12), lit), fw, 16)
	return root


static func mask() -> Node3D:
	var root := Node3D.new()
	var rubber := Mats.solid(Color(0.12, 0.13, 0.11), 0.85)
	Mats.ball(root, 0.105, Vector3(0, 0.07, -0.05), rubber, Vector3(1.0, 1.0, 0.75), 10)
	for sx: float in [-0.042, 0.042]:
		Mats.cyl(root, 0.03, 0.03, 0.02, Vector3(sx, 0.12, -0.125), Mats.solid(Color(0.55, 0.6, 0.55), 0.1, 0.5), Vector3(PI * 0.5, 0, 0), 10)
	Mats.cyl(root, 0.035, 0.04, 0.06, Vector3(0, 0.03, -0.15), Mats.solid(Color(0.3, 0.32, 0.28), 0.6, 0.6), Vector3(PI * 0.5, 0, 0), 10)
	return root
