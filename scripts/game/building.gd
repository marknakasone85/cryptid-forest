class_name Building
extends Node3D
## A timber building: walls with a door and glass windows, a gable roof, a porch, an interior light.
## Monsters never come inside. Instead they use the spots this class exposes to harass whoever is in:
## the windows (faces at the glass), the door (scratching) and the roof ridge (thumping).

const DOOR_W := 1.3
const DOOR_H := 2.15
const WIN_W := 1.2
const WIN_Y0 := 1.0
const WIN_Y1 := 1.9
const T := 0.2
const ROOF_H := 1.6

var bid := 0
var kind := "cabin"
var w := 7.0
var d := 6.0
var h := 2.8
var opts := {}
var door_open := false
var door_pivot: Node3D
var windows: Array = []
var door_center_local := Vector3.ZERO
var light: OmniLight3D
var light_energy := 1.4
var has_workbench := false
var has_bed := false
var bed_local := Vector3.ZERO
var workbench_local := Vector3.ZERO
var supply_local := Vector3.ZERO
var npc_local := Vector3.ZERO
var body: StaticBody3D
var _t := 0.0


func setup(id: int, building_kind: String, width: float, depth: float, height: float, options: Dictionary) -> void:
	bid = id
	kind = building_kind
	w = width
	d = depth
	h = height
	opts = options
	_t = randf() * 10.0


func build() -> void:
	var wall_mat := Mats.wood(opts.get("wall", Color(0.36, 0.24, 0.15)))
	var roof_mat := Mats.wood(opts.get("roof", Color(0.18, 0.12, 0.1)))
	var floor_mat := Mats.wood(Color(0.32, 0.22, 0.14))
	body = StaticBody3D.new()
	body.collision_layer = GameData.L_WORLD
	body.collision_mask = 0
	add_child(body)
	# floor
	_solid(Vector3(w, 0.12, d), Vector3(0, -0.02, 0), floor_mat)
	# walls: each wall frame has its wall along local X and its outward normal along +Z
	var door_x: float = opts.get("door_x", -1.2)
	var front_opens: Array = [{"x": door_x, "w": DOOR_W, "y0": 0.0, "y1": DOOR_H, "door": true}]
	for wx in opts.get("front_windows", [1.6]):
		front_opens.append({"x": float(wx), "w": WIN_W, "y0": WIN_Y0, "y1": WIN_Y1})
	var back_opens: Array = []
	for wx in opts.get("back_windows", [0.0]):
		back_opens.append({"x": float(wx), "w": WIN_W, "y0": WIN_Y0, "y1": WIN_Y1})
	var side_opens: Array = []
	for wz in opts.get("side_windows", [0.0]):
		side_opens.append({"x": float(wz), "w": WIN_W, "y0": WIN_Y0, "y1": WIN_Y1})
	_wall(Transform3D(Basis(), Vector3(0, 0, d * 0.5)), w + T, front_opens, wall_mat)
	_wall(Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -d * 0.5)), w + T, back_opens, wall_mat)
	_wall(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-w * 0.5, 0, 0)), d - T, side_opens, wall_mat)
	_wall(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(w * 0.5, 0, 0)), d - T, side_opens, wall_mat)
	# gable roof, ridge along local X
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(d + 0.9, ROOF_H, w + 0.9)
	roof.mesh = pm
	roof.material_override = roof_mat
	roof.position = Vector3(0, h + ROOF_H * 0.5, 0)
	roof.rotation = Vector3(0, PI * 0.5, 0)
	add_child(roof)
	var rcs := CollisionShape3D.new()
	rcs.shape = pm.create_convex_shape()
	rcs.position = roof.position
	rcs.rotation = roof.rotation
	body.add_child(rcs)
	# ceiling slab so the roof's inside looks finished
	Mats.box(self, Vector3(w, 0.08, d), Vector3(0, h + 0.02, 0), wall_mat)
	# porch
	if opts.get("porch", false):
		Mats.box(self, Vector3(w + 0.6, 0.1, 2.0), Vector3(0, -0.03, d * 0.5 + 1.0), floor_mat)
		for px: float in [-w * 0.5, w * 0.5]:
			_solid(Vector3(0.18, h - 0.2, 0.18), Vector3(px, (h - 0.2) * 0.5, d * 0.5 + 1.85), wall_mat)
		Mats.box(self, Vector3(w + 0.8, 0.1, 2.2), Vector3(0, h - 0.15, d * 0.5 + 1.05), roof_mat, Vector3(-0.12, 0, 0))
	# door
	door_center_local = Vector3(door_x, DOOR_H * 0.5, d * 0.5)
	door_pivot = Node3D.new()
	door_pivot.position = Vector3(door_x - DOOR_W * 0.5, 0, d * 0.5)
	add_child(door_pivot)
	var door_body := StaticBody3D.new()
	door_body.collision_layer = GameData.L_DOOR
	door_body.collision_mask = 0
	door_body.set_meta("building", self)
	door_pivot.add_child(door_body)
	var dm := Mats.box(door_body, Vector3(DOOR_W - 0.04, DOOR_H - 0.03, 0.07), Vector3(DOOR_W * 0.5, DOOR_H * 0.5, 0), Mats.wood(Color(0.27, 0.16, 0.1)))
	dm.name = "DoorMesh"
	Mats.ball(door_body, 0.04, Vector3(DOOR_W - 0.15, 1.05, 0.06), Mats.solid(Color(0.7, 0.6, 0.3), 0.3, 0.8))
	var dcs := CollisionShape3D.new()
	var dbs := BoxShape3D.new()
	dbs.size = Vector3(DOOR_W - 0.04, DOOR_H - 0.03, 0.07)
	dcs.shape = dbs
	dcs.position = Vector3(DOOR_W * 0.5, DOOR_H * 0.5, 0)
	door_body.add_child(dcs)
	# invisible wall in the doorway that only creatures bump into
	var barrier := StaticBody3D.new()
	barrier.collision_layer = GameData.L_BARRIER
	barrier.collision_mask = 0
	add_child(barrier)
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(DOOR_W, DOOR_H, 0.5)
	bcs.shape = bbs
	bcs.position = Vector3(door_x, DOOR_H * 0.5, d * 0.5 + 0.1)
	barrier.add_child(bcs)
	# interior light
	light = OmniLight3D.new()
	light.light_color = opts.get("light_color", Color(1.0, 0.72, 0.42))
	light_energy = float(opts.get("light_energy", 1.4))
	light.light_energy = light_energy
	light.omni_range = minf(w, d) * 0.85
	light.omni_attenuation = 1.2
	light.shadow_enabled = bool(opts.get("shadows", false)) and Settings.quality >= 1
	light.position = Vector3(0, h - 0.5, 0)
	add_child(light)
	var lamp := Mats.cyl(self, 0.08, 0.12, 0.25, light.position + Vector3(0, 0.05, 0), Mats.glow(Color(1.0, 0.75, 0.4), 3.0))
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# sign
	if opts.has("sign"):
		var lbl := Label3D.new()
		lbl.text = str(opts["sign"])
		lbl.font_size = 72
		lbl.pixel_size = 0.008
		lbl.outline_size = 12
		lbl.modulate = Color(0.95, 0.85, 0.6)
		lbl.position = Vector3(0, h + 0.35, d * 0.5 + 0.12)
		add_child(lbl)
	_furnish()


## A wall along local X of `length`, with rectangular openings. `frame` places and orients it.
func _wall(frame: Transform3D, length: float, openings: Array, mat: Material) -> void:
	openings.sort_custom(func(a, b): return float(a["x"]) < float(b["x"]))
	var cursor := -length * 0.5
	for o in openings:
		var ox: float = o["x"]
		var ow: float = o["w"]
		var a := ox - ow * 0.5
		var b := ox + ow * 0.5
		if a > cursor:
			_wall_piece(frame, cursor, a, 0.0, h, mat)
		if float(o["y0"]) > 0.0:
			_wall_piece(frame, a, b, 0.0, float(o["y0"]), mat)
		if float(o["y1"]) < h:
			_wall_piece(frame, a, b, float(o["y1"]), h, mat)
		if not o.get("door", false):
			var center := frame * Vector3(ox, (float(o["y0"]) + float(o["y1"])) * 0.5, 0.0)
			var normal := frame.basis * Vector3(0, 0, 1)
			windows.append({"center": center, "normal": normal})
			_glass(frame, ox, ow, float(o["y0"]), float(o["y1"]))
		cursor = b
	if cursor < length * 0.5:
		_wall_piece(frame, cursor, length * 0.5, 0.0, h, mat)


func _wall_piece(frame: Transform3D, x0: float, x1: float, y0: float, y1: float, mat: Material) -> void:
	if x1 - x0 < 0.01 or y1 - y0 < 0.01:
		return
	var size := Vector3(x1 - x0, y1 - y0, T)
	var local := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.0)
	var mi := Mats.box(self, size, frame * local, mat)
	mi.basis = frame.basis
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(frame.basis, frame * local)
	body.add_child(cs)


func _glass(frame: Transform3D, x: float, ww: float, y0: float, y1: float) -> void:
	var gb := StaticBody3D.new()
	gb.collision_layer = GameData.L_GLASS
	gb.collision_mask = 0
	add_child(gb)
	var size := Vector3(ww, y1 - y0, 0.03)
	var pos := frame * Vector3(x, (y0 + y1) * 0.5, 0.0)
	var mi := Mats.box(gb, size, pos, Mats.glass())
	mi.basis = frame.basis
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(frame.basis, pos)
	gb.add_child(cs)
	# window cross frame
	var fm := Mats.solid(Color(0.2, 0.13, 0.08))
	var a := Mats.box(self, Vector3(0.05, y1 - y0, 0.06), pos, fm)
	a.basis = frame.basis
	var b := Mats.box(self, Vector3(ww, 0.05, 0.06), pos, fm)
	b.basis = frame.basis


func _solid(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := Mats.box(self, size, pos, mat, rot)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.rotation = rot
	body.add_child(cs)
	return mi


func _furnish() -> void:
	var dark := Mats.wood(Color(0.24, 0.15, 0.09))
	match kind:
		"store", "gunshop":
			# counter across the room, shelves on the back wall
			_solid(Vector3(w * 0.55, 1.0, 0.6), Vector3(0.4, 0.5, -d * 0.12), dark)
			npc_local = Vector3(0.4, 0, -d * 0.3)
			for i in range(3):
				_solid(Vector3(w * 0.8, 0.06, 0.45), Vector3(0, 0.6 + i * 0.6, -d * 0.5 + 0.35), dark)
				for j in range(7):
					var c := Color.from_hsv(randf(), 0.4, 0.5) if kind == "store" else Color(0.15, 0.14, 0.12)
					Mats.box(self, Vector3(0.25, 0.3, 0.25), Vector3(-w * 0.35 + j * w * 0.11, 0.8 + i * 0.6, -d * 0.5 + 0.35), Mats.solid(c))
			if kind == "gunshop":
				for j in range(4):
					Mats.box(self, Vector3(0.08, 1.1, 0.04), Vector3(-1.5 + j * 1.0, 1.9, -d * 0.5 + 0.13), Mats.solid(Color(0.1, 0.08, 0.06)), Vector3(0, 0, 0.3))
		"office":
			_solid(Vector3(1.6, 0.8, 0.8), Vector3(0, 0.4, -d * 0.2), dark)
			npc_local = Vector3(0, 0, d * 0.5 + 1.0)
		"shack":
			npc_local = Vector3(1.0, 0, d * 0.5 + 1.0)
		_:
			pass
	if kind in ["cabin", "house", "shack"]:
		# bed, table, stove and a workbench
		has_bed = true
		bed_local = Vector3(-w * 0.5 + 0.7, 0.0, -d * 0.5 + 1.2)
		_solid(Vector3(1.0, 0.45, 2.0), bed_local + Vector3(0, 0.22, 0), Mats.solid(Color(0.35, 0.18, 0.15)))
		Mats.box(self, Vector3(0.7, 0.12, 0.35), bed_local + Vector3(0, 0.5, -0.75), Mats.solid(Color(0.85, 0.82, 0.75)))   # pillow
		_solid(Vector3(1.0, 0.75, 1.0), Vector3(w * 0.15, 0.37, d * 0.05), dark)
		var stove := _solid(Vector3(0.7, 0.8, 0.7), Vector3(w * 0.5 - 0.6, 0.4, -d * 0.5 + 0.6), Mats.solid(Color(0.08, 0.08, 0.08), 0.6, 0.6))
		Mats.box(self, Vector3(0.35, 0.2, 0.02), stove.position + Vector3(0, -0.05, 0.36), Mats.glow(Color(1.0, 0.4, 0.1), 2.5))
		has_workbench = true
		workbench_local = Vector3(w * 0.5 - 0.55, 0, d * 0.15)
		_solid(Vector3(0.8, 0.9, 1.6), workbench_local + Vector3(0, 0.45, 0), Mats.wood(Color(0.42, 0.3, 0.18)))
		Mats.box(self, Vector3(0.08, 0.04, 0.35), workbench_local + Vector3(0.1, 0.93, 0.3), Mats.solid(Color(0.5, 0.5, 0.52), 0.3, 0.9))
		Mats.box(self, Vector3(0.3, 0.1, 0.12), workbench_local + Vector3(-0.1, 0.95, -0.3), Mats.solid(Color(0.55, 0.1, 0.08)))
		supply_local = Vector3(-w * 0.5 + 0.6, 0, d * 0.25)
		_solid(Vector3(0.7, 0.5, 0.5), supply_local + Vector3(0, 0.25, 0), Mats.wood(Color(0.45, 0.33, 0.2)))


var _scare := 0.0


## Something is at the window or on the roof: the lamp stutters and nearly dies.
func scare(secs: float) -> void:
	_scare = maxf(_scare, secs)


func _process(delta: float) -> void:
	_t += delta
	if light:
		var e := light_energy * (0.9 + 0.06 * sin(_t * 7.0) + 0.04 * sin(_t * 17.3))
		if _scare > 0.0:
			_scare -= delta
			e *= 0.05 if fmod(_t * 9.0 + sin(_t * 31.0), 1.0) < 0.55 else 0.6
		light.light_energy = e


# ------------------------------------------------------------ queries
func contains(p: Vector3) -> bool:
	var lp := to_local(p)
	return absf(lp.x) < w * 0.5 - 0.1 and absf(lp.z) < d * 0.5 - 0.1 and lp.y > -1.0 and lp.y < h + 0.5


func near_door(p: Vector3, dist: float = 2.2) -> bool:
	return to_global(door_center_local).distance_to(p) < dist


func door_world() -> Vector3:
	return to_global(door_center_local)


func bed_world() -> Vector3:
	return to_global(bed_local + Vector3(0, 0.45, 0))


func workbench_world() -> Vector3:
	return to_global(workbench_local + Vector3(0, 0.9, 0))


func supply_world() -> Vector3:
	return to_global(supply_local + Vector3(0, 0.6, 0))


func npc_world() -> Vector3:
	return to_global(npc_local)


func window_spot(i: int) -> Dictionary:
	var win: Dictionary = windows[i % windows.size()]
	var c: Vector3 = to_global(win["center"])
	var n: Vector3 = global_basis * Vector3(win["normal"])
	var ground := global_position.y
	return {"stand": Vector3(c.x, ground, c.z) + n * 1.4, "peek": Vector3(c.x, ground, c.z) + n * 0.55,
		"face": -n, "head_y": c.y}


func door_spot() -> Dictionary:
	var n := global_basis * Vector3(0, 0, 1)
	var c := to_global(Vector3(door_center_local.x, 0, d * 0.5))
	return {"stand": c + n * 1.1, "face": -n}


func roof_spot() -> Dictionary:
	var side := 1.0 if randf() < 0.5 else -1.0
	var x := randf_range(-w * 0.3, w * 0.3)
	var top := to_global(Vector3(x, h + ROOF_H - 0.05, 0))
	var approach := to_global(Vector3(x, 0, side * (d * 0.5 + 2.2)))
	var down := to_global(Vector3(x + randf_range(-2, 2), 0, -side * (d * 0.5 + 3.0)))
	return {"approach": approach, "top": top, "down": down}


func set_door(open: bool) -> void:
	door_open = open
	var tw := create_tween()
	tw.tween_property(door_pivot, "rotation:y", 1.8 if open else 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	Sfx.play_at("door", door_world(), -4.0, randf_range(0.85, 1.1), 30.0)


func rattle() -> void:
	if door_open:
		return
	var tw := create_tween()
	for i in range(4):
		tw.tween_property(door_pivot, "rotation:y", randf_range(0.02, 0.06), 0.05)
		tw.tween_property(door_pivot, "rotation:y", 0.0, 0.05)
