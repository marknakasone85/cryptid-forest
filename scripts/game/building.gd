class_name Building
extends Node3D
## A timber building: walls with a door and glass windows, a gable roof, a porch, an interior light.
## Monsters never come inside. Instead they use the spots this class exposes to harass whoever is in:
## the windows (faces at the glass), the door (scratching) and the roof ridge (thumping).
## Cabins and shacks are chinked logs; shops and houses are clapboard. The solid shapes are plain boxes; what you
## see is baked into one mesh, a draw call for each material.

const PROPS := preload("res://scripts/game/props.gd")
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
var lamp: MeshInstance3D
var _glow: MultiMeshInstance3D      # the lit windows, from outside
var light_energy := 1.4
var has_workbench := false
var has_bed := false
var bed_local := Vector3.ZERO
var workbench_local := Vector3.ZERO
var supply_local := Vector3.ZERO
var npc_local := Vector3.ZERO
var body: StaticBody3D
var _t := 0.0
var logs := false              # log walls (else clapboard)
var _look                      # everything you see, collected here and baked at the end of build()
var _wall_no := 0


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
	logs = opts.get("logs", kind in ["cabin", "shack"])
	_look = PROPS.Batch.new()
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
	# gable roof, ridge along local X (solid as one block)
	var pm := PrismMesh.new()
	pm.size = Vector3(d + 0.9, ROOF_H, w + 0.9)
	var rcs := CollisionShape3D.new()
	rcs.shape = pm.create_convex_shape()
	rcs.position = Vector3(0, h + ROOF_H * 0.5, 0)
	rcs.rotation = Vector3(0, PI * 0.5, 0)
	body.add_child(rcs)
	_roof(wall_mat, roof_mat)
	# ceiling slab so the roof's inside looks finished
	_look.box(wall_mat, Vector3(w, 0.08, d), Vector3(0, h + 0.02, 0))
	# porch
	if opts.get("porch", false):
		_look.box(floor_mat, Vector3(w + 0.6, 0.1, 2.0), Vector3(0, -0.03, d * 0.5 + 1.0))
		for px: float in [-w * 0.5, w * 0.5]:
			_solid(Vector3(0.18, h - 0.2, 0.18), Vector3(px, (h - 0.2) * 0.5, d * 0.5 + 1.85), null)
			_look.box(wall_mat, Vector3(0.15, h - 0.36, 0.15), Vector3(px, (h - 0.36) * 0.5, d * 0.5 + 1.85))
			for e: float in [-1.0, 1.0]:      # braces
				if absf(px + e * 0.3) < w * 0.5:
					_look.box(wall_mat, Vector3(0.07, 0.62, 0.07), Vector3(px + e * 0.22, h - 0.66, d * 0.5 + 1.85), Vector3(0, 0, -e * 0.8))
		var tilt := 0.13
		_look.box(wall_mat, Vector3(w + 0.5, 0.15, 0.12), Vector3(0, h - 0.4, d * 0.5 + 1.85))
		for i in range(int(w / 0.9) + 1):
			_look.box(wall_mat, Vector3(0.07, 0.09, 2.1), Vector3(-w * 0.5 + i * w / int(w / 0.9), h - 0.235, d * 0.5 + 1.05), Vector3(tilt, 0, 0))
		_shingles(Vector3(w + 0.8, 0.05, 2.25), Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0, h - 0.16, d * 0.5 + 1.07)), roof_mat)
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
	var dl = PROPS.Batch.new()
	var dwood := Mats.wood(opts.get("door", Color(0.27, 0.16, 0.1)))
	var iron := Mats.solid(Color(0.09, 0.08, 0.075), 0.65, 0.6)
	for i in range(6):      # upright boards, held by two battens and a brace, on strap hinges
		var bw := (DOOR_W - 0.04) / 6.0
		dl.box(dwood, Vector3(bw - 0.006, DOOR_H - 0.03, 0.05), Vector3(0.02 + bw * (i + 0.5), DOOR_H * 0.5, -0.005))
	for by: float in [0.32, 1.75]:
		for bz: float in [-0.045, 0.035]:
			dl.box(dwood, Vector3(DOOR_W - 0.12, 0.15, 0.03), Vector3(DOOR_W * 0.5, by, bz))
		dl.box(iron, Vector3(0.62, 0.045, 0.012), Vector3(0.35, by, 0.056))
	dl.box(dwood, Vector3(1.6, 0.13, 0.026), Vector3(DOOR_W * 0.5, 1.035, -0.046), Vector3(0, 0, 0.92))
	dl.bake(door_body, "DoorMesh")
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
	light.visible = light_energy > 0.0
	add_child(light)
	lamp = Mats.cyl(self, 0.08, 0.12, 0.25, light.position + Vector3(0, 0.05, 0), Mats.glow(Color(1.0, 0.75, 0.4), 3.0) if light_energy > 0.0 else Mats.solid(Color(0.2, 0.18, 0.15), 0.4))
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# sign
	if opts.has("sign"):
		var lbl := Label3D.new()
		lbl.text = str(opts["sign"])
		lbl.font_size = 72
		lbl.pixel_size = 0.008
		lbl.outline_size = 12
		lbl.modulate = Color(0.95, 0.85, 0.6)
		# on the front edge of the porch roof, where you can read it from the street (it used to sit on the
		# wall behind the porch roof, which hid all but the tops of the letters)
		lbl.position = Vector3(0, h + 0.38, d * 0.5 + 2.2) if opts.get("porch", false) else Vector3(0, h + 0.35, d * 0.5 + 0.12)
		add_child(lbl)
		# the board it's painted on
		var sw := str(opts["sign"]).length() * 0.36 + 0.5
		var sp := lbl.position + Vector3(0, 0, -0.05)
		for i in range(3):
			_look.box(Mats.wood(Color(0.19, 0.17, 0.15)), Vector3(sw - i % 2 * 0.06, 0.245, 0.04), sp + Vector3(0, (i - 1) * 0.25, 0))
		for sx: float in [-sw * 0.35, sw * 0.35]:
			_look.box(wall_mat, Vector3(0.07, 1.15, 0.06), sp + Vector3(sx, -0.22, -0.05))
	if opts.has("street_sign"):
		_street_sign(opts["street_sign"], opts.get("street_color", Color(0.95, 0.85, 0.6)))
	_furnish()
	_look.bake(self, "Look")
	_look = null


## A wall along local X of `length`, with rectangular openings. `frame` places and orients it.
func _wall(frame: Transform3D, length: float, openings: Array, mat: Material) -> void:
	openings.sort_custom(func(a, b): return float(a["x"]) < float(b["x"]))
	var cursor := -length * 0.5
	_wall_no += 1
	_wall_dress(frame, length, openings, mat)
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
	var xf := frame * Transform3D(Basis(), local)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(frame.basis, frame * local)
	body.add_child(cs)
	if logs:
		_logs(frame, x0, x1, y0, y1, mat)
		return
	# flat boards inside, clapboards outside: each one tilted over the one below
	_look.piece(Mats.timber(mat), Mats.plank(size - Vector3(0, 0, 0.02), 0, 0, Color.WHITE, local + Vector3(_wall_no * 0.7, 0, 0)), xf)
	var n := int(round(h / 0.155))
	var c := h / n
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var ts := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for j in range(n):
		var lo := maxf(j * c, y0)
		var hi := minf((j + 1) * c, y1)
		if hi - lo < 0.01:
			continue
		var pick := absi(hash(j * 31 + _wall_no * 7 + bid * 131))
		var row := float(pick % 10)
		var sh := Mats.board_shade(pick)
		if y0 == 0.0 and lo < 0.8:      # splashed with mud near the ground
			sh = sh.darkened(0.35 * (1.0 - lo / 0.8))
		var z := T * 0.5
		for f in range(2):
			var k := vs.size()
			var q: Array = [[x0, lo, z + 0.026], [x1, lo, z + 0.026], [x1, hi, z + 0.004], [x0, hi, z + 0.004]] if f == 0 else \
				[[x0, lo, z - 0.02], [x1, lo, z - 0.02], [x1, lo, z + 0.026], [x0, lo, z + 0.026]]
			for e: Array in q:
				vs.append(Vector3(e[0], e[1], e[2]))
				ns.append(Vector3(0, 0.12, 1).normalized() if f == 0 else Vector3.DOWN)
				ts.append_array([1.0, 0.0, 0.0, 1.0])
				uvs.append(Vector2(float(e[0]) * 0.5 + float((pick / 13) % 50) * 0.02, (row + 0.93 - 0.86 * clampf((float(e[1]) - j * c) / c, 0.0, 1.0)) / 10.0))
				cols.append(sh if f == 0 else sh.darkened(0.6))
			idx.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
	_look.piece(Mats.timber(mat), Mats._arrays(vs, ns, ts, uvs, cols, idx), frame)


## Log walls: round logs one above the other with clay between, notched together at the corners.
func _logs(frame: Transform3D, x0: float, x1: float, y0: float, y1: float, mat: Material) -> void:
	var n := int(round(h / 0.27))
	var c := h / n
	var front := _wall_no <= 2      # the front and back walls run right across; the sides sit half a log higher
	var edge := (w + T) * 0.5 if front else (d - T) * 0.5
	var past := 0.24 if front else 0.44
	_look.piece(Mats.surf("rock", Color(0.36, 0.33, 0.28)), Mats.plank(Vector3(x1 - x0, y1 - y0, T * 0.62), 0, 0, Color.WHITE, Vector3((x0 + x1) * 0.5, y0, 0), 1.6),
		frame * Transform3D(Basis(), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0)))
	for j in range(n + 1):
		var y := (j + (0.5 if front else 0.0)) * c
		if y < y0 - 0.02 or (y >= y1 - 0.02 and y1 < h):
			continue
		var pick := absi(hash(j * 17 + _wall_no * 5 + bid * 97))
		var a := x0
		var b := x1
		if x0 < -edge + 0.01:
			a -= past + float(pick % 10) * 0.012
		if x1 > edge - 0.01:
			b += past + float((pick / 10) % 10) * 0.012
		var r := c * (0.54 + float(pick % 7) * 0.008)
		var sh := Mats.board_shade(pick)
		if y < 0.7:
			sh = sh.darkened(0.3 * (1.0 - y / 0.7))
		var lie := frame * Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3((a + b) * 0.5, y, 0))
		_look.piece(Mats.timber(mat), Mats.pole(r, r, b - a, 9, pick, sh, true), lie)
		for e: float in [-1.0, 1.0]:      # the sawn ends
			if (a if e > 0.0 else b) != (x0 if e > 0.0 else x1):
				_look.piece(Mats.timber(mat), Mats.pole(r * 0.93, r * 0.93, 0.01, 9, pick, Color(1.25, 1.2, 1.1) * sh), lie * Transform3D(Basis(), Vector3(0, e * (b - a) * 0.5, 0)))


## What a wall wears: trim round its doors and windows, boards on the corners and a footing of field stones.
func _wall_dress(frame: Transform3D, length: float, openings: Array, mat: Material) -> void:
	var trim := Mats.wood((opts.get("trim", (opts.get("wall", Color(0.36, 0.24, 0.15)) as Color).lerp(Color(0.62, 0.58, 0.5), 0.0 if logs else 0.45))))
	var deep := T + (0.16 if logs else 0.09)
	for o in openings:
		var a: float = float(o["x"]) - float(o["w"]) * 0.5
		var b: float = float(o["x"]) + float(o["w"]) * 0.5
		var y0: float = o["y0"]
		var y1: float = o["y1"]
		for x: float in [a - 0.05, b + 0.05]:
			_look.box_xf(trim, Vector3(0.1, y1 - y0, deep), frame * Transform3D(Basis(), Vector3(x, (y0 + y1) * 0.5, 0)))
		_look.box_xf(trim, Vector3(b - a + 0.28, 0.13, deep + 0.03), frame * Transform3D(Basis(), Vector3(o["x"], y1 + 0.065, 0)))
		if not o.get("door", false):
			_look.box_xf(trim, Vector3(b - a + 0.3, 0.06, deep + 0.1), frame * Transform3D(Basis(), Vector3(o["x"], y0 - 0.03, 0)))
	var front := _wall_no <= 2
	if not logs:
		for e: float in [-1.0, 1.0]:      # corner boards
			var at := Vector3(e * (length * 0.5 - 0.05 + (0.0 if front else T)), h * 0.5, T * 0.5 + 0.02)
			_look.box_xf(trim, Vector3(0.13, h, 0.035), frame * Transform3D(Basis(), at))
	# the footing: stones of all sizes along the foot of the wall, not across the doorway
	var stone := Mats.surf("rock", Color(0.34, 0.325, 0.3), 0.95)
	var reach := length * 0.5 + (0.06 if front else T + 0.06)
	var x := -reach
	var i := 0
	while x < reach - 0.05:
		var pick := absi(hash(i * 29 + _wall_no * 3 + bid * 53))
		var sw := minf(0.24 + float(pick % 23) * 0.012, reach - x)
		var sh := 0.17 + float((pick / 23) % 11) * 0.012
		var mid := x + sw * 0.5
		x += sw
		i += 1
		var blocked := false
		for o in openings:
			if o.get("door", false) and absf(mid - float(o["x"])) < float(o["w"]) * 0.5 + sw * 0.4:
				blocked = true
		if blocked or sw < 0.05:
			continue
		var k := 0.7 + float((pick / 7) % 40) * 0.012
		# (they go 0.4 m down, so no daylight shows where the ground falls away under a wall)
		_look.piece(stone, Mats.plank(Vector3(sw - 0.015, sh + 0.4, 0.16), pick, 0, Color(k, k, k), Vector3(pick % 7, pick % 5, pick % 3), 1.3),
			frame * Transform3D(Basis(Vector3.UP, (float(pick % 9) - 4.0) * 0.012), Vector3(mid, sh * 0.5 - 0.2, T * 0.5 + (0.03 if not logs else 0.05))))


## Shingles on a flat slab: `size` along the ridge, thick, down the slope (local +Z runs down).
func _shingles(size: Vector3, xf: Transform3D, mat: Material) -> void:
	_look.piece(Mats.surf("shingles", Mats.weathered(mat.get_meta("wood"), 0.45).lightened(0.05), 0.95), Mats.plank(size, 0, 0, Color.WHITE, Vector3(bid * 0.31, 0, 0), -1.5), xf)


## Two shingled slopes on rafters, boarded gables, fascia, and a stove pipe where there's a stove.
func _roof(wall_mat: Material, roof_mat: Material) -> void:
	var half := (d + 0.9) * 0.5
	var over := (w + 0.9) * 0.5
	var ang := atan2(ROOF_H, half)
	var ln := sqrt(half * half + ROOF_H * ROOF_H) + 0.07
	var trim := Mats.wood((opts.get("wall", Color(0.36, 0.24, 0.15)) as Color).lerp(Color(0.5, 0.46, 0.4), 0.3).darkened(0.15))
	for s: float in [1.0, -1.0]:
		var turn := Basis(Vector3.UP, 0.0 if s > 0.0 else PI) * Basis(Vector3.RIGHT, ang)
		var mid := Vector3(0, h + ROOF_H, 0) + turn * Vector3(0, -0.035, ln * 0.5)
		_shingles(Vector3(over * 2.0, 0.06, ln), Transform3D(turn, mid), roof_mat)
		# fascia along the eaves, barge boards up the gables, rafter ends under the eaves
		_look.box_xf(trim, Vector3(over * 2.0 - 0.06, 0.13, 0.03), Transform3D(Basis(), Vector3(0, h - 0.06, s * (half - 0.03))))
		for e: float in [-1.0, 1.0]:
			_look.box_xf(trim, Vector3(0.035, 0.17, ln), Transform3D(turn, mid + turn * Vector3(e * (over - 0.01), -0.06, 0)))
		var n := int(w / 0.75)
		for i in range(n + 1):
			var foot := Transform3D(turn, mid + turn * Vector3(-w * 0.5 + i * w / n, -0.085, ln * 0.5 - 0.37))
			_look.box_xf(wall_mat, Vector3(0.07, 0.1, 0.7), foot)
		# the top of the wall, up to the roof
		_look.box_xf(wall_mat, Vector3(w + T, 0.26, T * 0.9), Transform3D(Basis(), Vector3(0, h + 0.12, s * d * 0.5)))
	_look.box_xf(roof_mat, Vector3(over * 2.0 + 0.02, 0.05, 0.2), Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, h + ROOF_H + 0.0, 0.07)))
	_look.box_xf(roof_mat, Vector3(over * 2.0 + 0.02, 0.05, 0.2), Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, h + ROOF_H + 0.0, -0.07)))
	# the gables: upright boards
	var bw := 0.19
	var gd := d * 0.5 + T * 0.5
	for e: float in [-1.0, 1.0]:
		var i := 0
		var z := -gd
		while z < gd - 0.02:
			var z1 := minf(z + bw, gd)
			var y1 := h + ROOF_H * (1.0 - minf(absf(z), absf(z1)) / half) - 0.04
			if z < 0.0 and z1 > 0.0:
				y1 = h + ROOF_H - 0.05
			var hh := y1 - h
			_look.box_xf(wall_mat, Vector3(0.05 + (i % 2) * 0.012, hh, z1 - z - 0.008), Transform3D(Basis(), Vector3(e * (w * 0.5 + T * 0.5 - 0.02), h + hh * 0.5, (z + z1) * 0.5)))
			z = z1
			i += 1
	if kind in ["cabin", "house", "shack"]:
		var pz := -d * 0.5 + 0.6
		var py := h + ROOF_H * (1.0 - absf(pz) / half)
		var tin := Mats.solid(Color(0.16, 0.13, 0.115), 0.7, 0.55)
		_look.cyl(tin, 0.09, 0.09, 1.5, Vector3(w * 0.5 - 0.6, py + 0.45, pz), Vector3.ZERO, 10)
		_look.cyl(tin, 0.02, 0.17, 0.12, Vector3(w * 0.5 - 0.6, py + 1.3, pz), Vector3.ZERO, 10)
		_look.cyl(tin, 0.13, 0.17, 0.1, Vector3(w * 0.5 - 0.6, py + 0.08, pz), Vector3.ZERO, 10)
		_look.cyl(tin, 0.08, 0.08, h - 0.8, Vector3(w * 0.5 - 0.6, 0.8 + (h - 0.8) * 0.5, pz), Vector3.ZERO, 8)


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
	# the sash: a cross and an edge
	var fm := Mats.wood(Color(0.3, 0.25, 0.19))
	var hh := y1 - y0
	_look.box_xf(fm, Vector3(0.04, hh, 0.05), Transform3D(frame.basis, pos))
	_look.box_xf(fm, Vector3(ww, 0.04, 0.05), Transform3D(frame.basis, pos))
	for e: float in [-1.0, 1.0]:
		_look.box_xf(fm, Vector3(0.05, hh, 0.06), Transform3D(frame.basis, pos + frame.basis * Vector3(e * (ww * 0.5 - 0.025), 0, 0)))
		_look.box_xf(fm, Vector3(ww, 0.05, 0.06), Transform3D(frame.basis, pos + frame.basis * Vector3(0, e * (hh * 0.5 - 0.025), 0)))


## Something solid (and, with a material, something to see).
func _solid(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	if mat:
		_look.box(mat, size, pos, rot)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	cs.rotation = rot
	body.add_child(cs)


## A board on a post out front, by the street, that says what the shop sells (kids couldn't tell the
## two shops apart). The gun store's has a rifle on top.
func _street_sign(lines: Array, col: Color) -> void:
	var at := Vector3(w * 0.5 + 1.1, 0.0, d * 0.5 + 2.4)   # past the porch post, so nothing hides it
	var post := Mats.wood(Color(0.3, 0.21, 0.13))
	_solid(Vector3(0.14, 2.0, 0.14), at + Vector3(0, 1.0, 0), post)
	for i in range(5):
		_look.box(Mats.wood(Color(0.2, 0.15, 0.11)), Vector3(3.4 - (i % 2) * 0.05, 0.195, 0.07), at + Vector3(0, 1.7 + i * 0.2, 0))
	for sx: float in [-1.5, 1.5]:
		_look.box(post, Vector3(0.09, 1.0, 0.05), at + Vector3(sx, 2.1, -0.05))
	for i in range(lines.size()):
		var l := Label3D.new()
		l.text = str(lines[i])
		l.font_size = 64 if i == 0 else 34
		l.pixel_size = 0.006
		l.outline_size = 10
		l.modulate = col if i == 0 else Color(0.95, 0.9, 0.8)
		l.position = at + Vector3(0, 2.28 - i * 0.36, 0.06)
		add_child(l)
	if kind == "gunshop":
		var gun := _show_gun("rifle", Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)).scaled(Vector3.ONE * 2.0))
		gun.position = at + Vector3(0.0, 2.75, 0.0)


## One of the game's own gun models, without the hands, for display.
func _show_gun(id: String, b: Basis) -> Node3D:
	var g: Node3D = Models.weapon_view(id, false)["root"]
	for c in g.get_children():
		if c.has_meta("hand"):
			c.free()
	g.basis = b
	add_child(g)
	return g


func _furnish() -> void:
	var dark := Mats.wood(Color(0.24, 0.15, 0.09))
	match kind:
		"store", "gunshop":
			# counter across the room, shelves on the back wall
			_solid(Vector3(w * 0.55, 1.0, 0.6), Vector3(0.4, 0.5, -d * 0.12), dark)
			npc_local = Vector3(0.4, 0, -d * 0.3)
			if kind == "store":
				for i in range(3):
					_solid(Vector3(w * 0.8, 0.06, 0.45), Vector3(0, 0.6 + i * 0.6, -d * 0.5 + 0.35), dark)
					for j in range(7):
						# tins, jars and boxes, two or three deep
						var gx := -w * 0.35 + j * w * 0.11
						var gy := 0.63 + i * 0.6
						var c := Color.from_hsv([0.02, 0.09, 0.13, 0.3, 0.55, 0.05, 0.0][(i * 3 + j) % 7], [0.6, 0.5, 0.55, 0.35, 0.3, 0.2, 0.7][(i * 3 + j) % 7], [0.42, 0.5, 0.55, 0.35, 0.35, 0.6, 0.35][(i * 3 + j) % 7])
						for q in range(4):
							var gp := Vector3(gx + (q % 2) * 0.17 - 0.08, gy, -d * 0.5 + 0.26 + (q / 2) * 0.16)
							if (i + j) % 3 == 0:
								_look.box(Mats.solid(c), Vector3(0.14, 0.24, 0.1), gp + Vector3(0, 0.12, 0), Vector3(0, (q - 1.5) * 0.06, 0))
							else:
								_look.cyl(Mats.solid(c, 0.5, 0.2), 0.055, 0.055, 0.16, gp + Vector3(0, 0.08, 0), Vector3.ZERO, 9)
								_look.cyl(Mats.solid(Color(0.4, 0.38, 0.35), 0.4, 0.7), 0.058, 0.058, 0.015, gp + Vector3(0, 0.165, 0), Vector3.ZERO, 9)
				# supplies stacked on the porch: barrels, crates and sacks
				for sx: float in [-1.0, 1.0]:
					var px := sx * (w * 0.5 - 0.9)
					var oak := Mats.wood(Color(0.42, 0.28, 0.15))
					var at := Vector3(px, 0.45, d * 0.5 + 0.6)
					_look.cyl(oak, 0.31, 0.365, 0.45, at + Vector3(0, 0.225, 0), Vector3.ZERO, 14)      # a barrel, hooped
					_look.cyl(oak, 0.365, 0.31, 0.45, at - Vector3(0, 0.225, 0), Vector3.ZERO, 14)
					for hy: float in [-0.4, -0.16, 0.16, 0.4]:
						_look.cyl(Mats.solid(Color(0.12, 0.1, 0.09), 0.6, 0.6), 0.372 - absf(hy) * 0.115, 0.372 - absf(hy) * 0.115, 0.04, at + Vector3(0, hy, 0), Vector3.ZERO, 14)
					_solid(Vector3(0.7, 0.55, 0.6), Vector3(px - sx * 0.9, 0.28, d * 0.5 + 0.55), Mats.wood(Color(0.55, 0.42, 0.25)))
					_look.box(Mats.solid(Color(0.78, 0.72, 0.55)), Vector3(0.5, 0.35, 0.45), Vector3(px - sx * 0.9, 0.72, d * 0.5 + 0.55), Vector3(0, 0.3, 0))
			else:
				# Hank's gun wall: a light board behind the counter with rifles and shotguns standing in a
				# rack, and boxes of shells on a low shelf under them
				_look.box(Mats.wood(Color(0.62, 0.46, 0.28)), Vector3(w * 0.84, 2.0, 0.05), Vector3(0, 1.5, -d * 0.5 + 0.16))
				_solid(Vector3(w * 0.84, 0.08, 0.24), Vector3(0, 0.62, -d * 0.5 + 0.3), dark)   # the rack's foot
				var up := Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0)).scaled(Vector3.ONE * 1.25)   # barrel up, side to the room
				for j in range(7):
					var g := _show_gun("rifle" if j % 2 == 0 else "shotgun", up)
					g.position = Vector3(-w * 0.36 + j * w * 0.12, 1.2, -d * 0.5 + 0.3)
				# a warm light on the gun wall
				var gl := OmniLight3D.new()
				gl.light_color = Color(1.0, 0.85, 0.65)
				gl.light_energy = 1.4
				gl.omni_range = 4.5
				gl.position = Vector3(0, 2.5, -d * 0.5 + 1.4)
				add_child(gl)
				_solid(Vector3(w * 0.8, 0.05, 0.4), Vector3(0, 0.3, -d * 0.5 + 0.35), dark)
				for j in range(10):
					var ac: Color = [Color(0.75, 0.15, 0.1), Color(0.2, 0.45, 0.2), Color(0.85, 0.7, 0.2)][j % 3]
					_look.box(Mats.solid(ac), Vector3(0.22, 0.14, 0.16), Vector3(-w * 0.36 + j * w * 0.08, 0.4, -d * 0.5 + 0.35))
				# two revolvers lying on the counter
				var flat := Basis(Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0))
				for k in range(2):
					var rv := _show_gun("revolver", flat)
					rv.position = Vector3(-0.6 + k * 0.7, 1.03, -d * 0.12)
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
		_look.box(Mats.solid(Color(0.85, 0.82, 0.75)), Vector3(0.7, 0.12, 0.35), bed_local + Vector3(0, 0.5, -0.75))   # pillow
		_solid(Vector3(1.0, 0.75, 1.0), Vector3(w * 0.15, 0.37, d * 0.05), dark)
		var stove := Vector3(w * 0.5 - 0.6, 0.4, -d * 0.5 + 0.6)
		_solid(Vector3(0.7, 0.8, 0.7), stove, Mats.solid(Color(0.08, 0.08, 0.08), 0.6, 0.6))
		_look.box(Mats.glow(Color(1.0, 0.4, 0.1), 2.5), Vector3(0.35, 0.2, 0.02), stove + Vector3(0, -0.05, 0.36))
		has_workbench = true
		workbench_local = Vector3(w * 0.5 - 0.55, 0, d * 0.15)
		_solid(Vector3(0.8, 0.9, 1.6), workbench_local + Vector3(0, 0.45, 0), Mats.wood(Color(0.42, 0.3, 0.18)))
		_look.box(Mats.solid(Color(0.5, 0.5, 0.52), 0.3, 0.9), Vector3(0.08, 0.04, 0.35), workbench_local + Vector3(0.1, 0.93, 0.3))
		_look.box(Mats.solid(Color(0.55, 0.1, 0.08)), Vector3(0.3, 0.1, 0.12), workbench_local + Vector3(-0.1, 0.95, -0.3))
		supply_local = Vector3(-w * 0.5 + 0.6, 0, d * 0.25)
		_solid(Vector3(0.7, 0.5, 0.5), supply_local + Vector3(0, 0.25, 0), Mats.wood(Color(0.45, 0.33, 0.2)))


## Its lamp on (somebody lives here again) or out. Lit from inside, the windows glow: drawn from outside only, so
## you still look out through clear glass.
func set_lit(energy: float) -> void:
	if energy > 0.0 and _glow == null:
		_glow = MultiMeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(WIN_W - 0.04, WIN_Y1 - WIN_Y0 - 0.04)
		q.material = _window_glow()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = windows.size()
		for i in range(windows.size()):
			var out: Vector3 = windows[i]["normal"]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), (windows[i]["center"] as Vector3) - out * 0.03))
		_glow.multimesh = mm
		_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_glow)
	if _glow:
		_glow.visible = energy > 0.0
	light_energy = energy
	light.visible = energy > 0.0
	lamp.material_override = Mats.glow(Color(1.0, 0.75, 0.4), 3.0) if energy > 0.0 else Mats.solid(Color(0.2, 0.18, 0.15), 0.4)


## Lamplight behind a curtain: brightest in the middle, where the lamp is.
static var _glow_mat: StandardMaterial3D
static func _window_glow() -> StandardMaterial3D:
	if _glow_mat == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.82, 0.5))
		g.set_color(1, Color(0.62, 0.3, 0.1))
		var tx := GradientTexture2D.new()
		tx.gradient = g
		tx.fill = GradientTexture2D.FILL_RADIAL
		tx.fill_from = Vector2(0.5, 0.35)
		tx.fill_to = Vector2(1.05, 0.9)
		tx.width = 64
		tx.height = 64
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow_mat.albedo_texture = tx
		_glow_mat.albedo_color = Color(1.5, 1.35, 1.2, 0.82)
	return _glow_mat


## By day you hardly see it (World.set_time).
static func window_light(day: float) -> void:
	if _glow_mat:
		_glow_mat.albedo_color.a = lerpf(0.84, 0.1, day)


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
	Sfx.play_at("door_open" if open else "door_close", door_world(), -4.0, randf_range(0.92, 1.06), 30.0)


func rattle() -> void:
	if door_open:
		return
	var tw := create_tween()
	for i in range(4):
		tw.tween_property(door_pivot, "rotation:y", randf_range(0.02, 0.06), 0.05)
		tw.tween_property(door_pivot, "rotation:y", 0.0, 0.05)
