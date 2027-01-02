extends RefCounted
## Things for Cinder Gap's newer places (cinder_more.gd): the fire watch tower, a deer stand, a fishing camp, and what
## stands round a lived-in house. Built like props.gd's: ground at y = 0, front = local -Z unless noted, each baked
## into a mesh or two, and a Dictionary of useful points back.

const P := preload("res://scripts/game/props.gd")

const TOWER_H := 11.6      # the fire tower's legs
const WALK := 3.0          # half the width of its deck...
const CAB := 1.85          # ...and of the cab in the middle of it


static func _rail_body(parent: Node3D) -> StaticBody3D:
	var rb := P._body(parent)
	rb.name = "Rails"
	rb.collision_layer = GameData.L_RAIL   # (stops you, not your shots)
	return rb


## A railing from a to b (along X or Z) at `y`: top rail, middle rail and posts.
static func _railing(b, mat: Material, rb: StaticBody3D, a: Vector3, c: Vector3) -> void:
	var n := maxi(1, ceili(a.distance_to(c) / 1.1))
	for h: float in [0.52, 1.05]:
		P._bseg(b, mat, a + Vector3(0, h, 0), c + Vector3(0, h, 0), 0.07, 0.09)
	for i in range(n + 1):
		b.box(mat, Vector3(0.08, 1.05, 0.08), a.lerp(c, float(i) / n) + Vector3(0, 0.52, 0))
	var mid := (a + c) * 0.5 + Vector3(0, 0.6, 0)
	P._shape(rb, Vector3(absf(c.x - a.x) + 0.1, 1.2, absf(c.z - a.z) + 0.1), mid)


## A ladder leaning a little, from `bot` to `top` (both on its front), its sides going on up past the deck to hold.
static func _ladder(b, mat: Material, bot: Vector3, top: Vector3) -> void:
	var l := bot.distance_to(top)
	for s: float in [-1.0, 1.0]:
		P._bseg(b, mat, bot + Vector3(s * 0.25, -0.2, 0), top + Vector3(s * 0.25, 0.9, 0.04), 0.07, 0.1)
	var n := int(l / 0.31)
	for i in range(n):
		b.box(mat, Vector3(0.5, 0.05, 0.05), bot.lerp(top, (i + 0.6) / n))


## The fire watch tower: four braced legs, a deck with a railing all round, and a cab in the middle of it with open
## windows on every side, a fire finder on its post, a cot and a lamp. The ladder is on -Z, in front of the cab's doorway.
## Returns {ladder_bottom, ladder_top, ladder_out, deck, cab (its floor's middle), cab_half, lamp (the light: hidden
## until it's lit), globe (the lamp on the roof, hidden too), lamp_at, crate, top}.
static func fire_tower(parent: Node3D) -> Dictionary:
	var timber := Mats.wood(Color(0.31, 0.24, 0.17))
	var boards := Mats.wood(Color(0.4, 0.45, 0.38))      # its old green paint
	var trim := Mats.wood(Color(0.6, 0.57, 0.5))
	var iron := P._rust(Color(0.08, 0.07, 0.065))
	var concrete := Mats.solid(Color(0.36, 0.35, 0.33), 0.95)
	var b := P.Batch.new()
	var sb := P._body(parent)
	var rb := _rail_body(parent)
	var bot: Array[Vector3] = []
	var tops: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		bot.append(Vector3(c.x * 2.6, -0.6, c.y * 2.6))      # (down into the ground, wherever it falls away)
		tops.append(Vector3(c.x * 1.8, TOWER_H, c.y * 1.8))
	for k in range(4):
		P._bseg(b, timber, bot[k], tops[k], 0.3)
		b.box(concrete, Vector3(0.62, 0.7, 0.62), Vector3(bot[k].x, -0.2, bot[k].z))
		P._shape_xf(sb, Vector3(0.3, 0.3, bot[k].distance_to(tops[k])), P._seg_xf(bot[k], tops[k]))
	var levels: Array[float] = [0.7, 3.4, 6.1, 8.8, 11.3]
	for k in range(4):
		var k2 := (k + 1) % 4
		for h in levels:
			var t := (h + 0.6) / (TOWER_H + 0.6)
			P._bseg(b, timber, bot[k].lerp(tops[k], t), bot[k2].lerp(tops[k2], t), 0.14, 0.2)
		for j in range(levels.size() - 1):
			var t0 := (levels[j] + 0.6) / (TOWER_H + 0.6)
			var t1 := (levels[j + 1] + 0.6) / (TOWER_H + 0.6)
			var out := (bot[k] + bot[k2]).normalized() * 0.06
			P._bseg(b, timber, bot[k].lerp(tops[k], t0) + out, bot[k2].lerp(tops[k2], t1) + out, 0.09, 0.15)
			P._bseg(b, timber, bot[k2].lerp(tops[k2], t0) - out, bot[k].lerp(tops[k], t1) - out, 0.09, 0.15)
	# the deck
	var fy := TOWER_H + 0.16
	for i in range(20):
		b.box(timber, Vector3(WALK * 2.0, 0.07, 0.29), Vector3(0, fy - 0.035, -WALK + 0.15 + i * 0.3))
	for x: float in [-WALK + 0.15, -1.8, 0.0, 1.8, WALK - 0.15]:
		b.box(timber, Vector3(0.14, 0.24, WALK * 2.0), Vector3(x, fy - 0.19, 0))
	P._shape(sb, Vector3(WALK * 2.0, 0.16, WALK * 2.0), Vector3(0, fy - 0.08, 0))
	# its railing, with a gap at the ladder (and a bar across the gap nobody sees: the ladder is climbed with E)
	var e := WALK - 0.06
	var gap := 0.55
	_railing(b, timber, rb, Vector3(-e, fy, e), Vector3(e, fy, e))
	_railing(b, timber, rb, Vector3(-e, fy, -e), Vector3(-e, fy, e))
	_railing(b, timber, rb, Vector3(e, fy, -e), Vector3(e, fy, e))
	_railing(b, timber, rb, Vector3(-e, fy, -e), Vector3(-gap, fy, -e))
	_railing(b, timber, rb, Vector3(gap, fy, -e), Vector3(e, fy, -e))
	P._shape(rb, Vector3(gap * 2.0, 1.2, 0.1), Vector3(0, fy + 0.6, -e))
	# the cab: boards up to your waist, open above, a doorway facing the ladder
	var door := 0.62
	var sill := 1.0
	var eave := 2.35
	var sides: Array = [[Vector3(-CAB, 0, CAB), Vector3(CAB, 0, CAB)], [Vector3(-CAB, 0, -CAB), Vector3(-CAB, 0, CAB)], [Vector3(CAB, 0, -CAB), Vector3(CAB, 0, CAB)],
		[Vector3(-CAB, 0, -CAB), Vector3(-door, 0, -CAB)], [Vector3(door, 0, -CAB), Vector3(CAB, 0, -CAB)]]
	for s: Array in sides:
		var a: Vector3 = s[0]
		var c: Vector3 = s[1]
		var along := (c - a).normalized()
		var long := a.distance_to(c)
		var n := ceili(long / 0.16)
		for i in range(n):      # upright boards
			var at := a + along * (long * (i + 0.5) / n)
			b.box(boards, Vector3(0.15 if along.x > 0.5 else 0.05, sill, 0.05 if along.x > 0.5 else 0.15), at + Vector3(0, fy + sill * 0.5, 0))
		P._bseg(b, trim, a + Vector3(0, fy + sill, 0), c + Vector3(0, fy + sill, 0), 0.14, 0.06)
		P._shape(sb, Vector3(absf(c.x - a.x) + 0.1, sill, absf(c.z - a.z) + 0.1), (a + c) * 0.5 + Vector3(0, fy + sill * 0.5, 0))
	for x: float in [-CAB, CAB]:
		for z: float in [-CAB, CAB]:
			b.box(trim, Vector3(0.14, eave, 0.14), Vector3(x, fy + eave * 0.5, z))
			P._shape(sb, Vector3(0.14, eave, 0.14), Vector3(x, fy + eave * 0.5, z))
	for x: float in [-door, door]:
		b.box(trim, Vector3(0.1, eave, 0.1), Vector3(x, fy + eave * 0.5, -CAB))
	for x: float in [-CAB / 3.0, CAB / 3.0]:      # slim posts between the windows
		b.box(trim, Vector3(0.06, eave - sill, 0.06), Vector3(x, fy + (eave + sill) * 0.5, CAB))
		for z: float in [-CAB, CAB]:
			b.box(trim, Vector3(0.06, eave - sill, 0.06), Vector3(z, fy + (eave + sill) * 0.5, x))
	for z: float in [-CAB, CAB]:
		b.box(trim, Vector3(CAB * 2.0 + 0.14, 0.14, 0.12), Vector3(0, fy + eave, z))
		b.box(trim, Vector3(0.12, 0.14, CAB * 2.0 + 0.14), Vector3(z, fy + eave, 0))
	b.box(boards, Vector3(CAB * 2.0 + 1.1, 0.05, CAB * 2.0 + 1.1), Vector3(0, fy + eave + 0.09, 0))
	P._shape(sb, Vector3(CAB * 2.0 + 1.1, 0.1, CAB * 2.0 + 1.1), Vector3(0, fy + eave + 0.1, 0))
	# a hipped roof of shingles
	var half := CAB + 0.62
	var rise := 1.25
	var slope := sqrt(half * half + rise * rise)
	for k in range(4):
		var turn := Basis(Vector3.UP, PI * 0.5 * k)
		b.add(Mats.surf("shingles", Color(0.24, 0.16, 0.13), 0.95), _hip(half, rise, slope), Transform3D(turn, Vector3(0, fy + eave + 0.1, 0)))
	b.cyl(iron, 0.02, 0.03, 0.7, Vector3(0, fy + eave + rise + 0.4, 0), Vector3.ZERO, 6)
	# the fire finder: an iron post and ring with a map on it
	b.cyl(iron, 0.07, 0.12, 0.92, Vector3(0, fy + 0.46, 0.25), Vector3.ZERO, 10)
	b.cyl(iron, 0.4, 0.4, 0.05, Vector3(0, fy + 0.94, 0.25), Vector3.ZERO, 24)
	b.cyl(Mats.solid(Color(0.78, 0.74, 0.6)), 0.36, 0.36, 0.012, Vector3(0, fy + 0.972, 0.25), Vector3.ZERO, 24)
	b.box(Mats.solid(Color(0.62, 0.46, 0.18), 0.35, 0.85), Vector3(0.03, 0.05, 0.8), Vector3(0, fy + 1.0, 0.25), Vector3(0, 0.7, 0))
	P._shape(sb, Vector3(0.5, 1.0, 0.5), Vector3(0, fy + 0.5, 0.25))
	# a cot with an army blanket, and a stool
	b.box(timber, Vector3(1.75, 0.08, 0.62), Vector3(-0.85, fy + 0.34, CAB - 0.4))
	for x: float in [-1.6, -0.1]:
		for z: float in [-0.25, 0.25]:
			b.box(timber, Vector3(0.06, 0.34, 0.06), Vector3(x, fy + 0.17, CAB - 0.4 + z))
	b.box(Mats.solid(Color(0.24, 0.27, 0.17), 1.0), Vector3(1.4, 0.1, 0.64), Vector3(-0.7, fy + 0.42, CAB - 0.4))
	b.box(Mats.solid(Color(0.78, 0.75, 0.68), 1.0), Vector3(0.32, 0.1, 0.5), Vector3(-1.53, fy + 0.43, CAB - 0.4))
	P._shape(sb, Vector3(1.75, 0.48, 0.62), Vector3(-0.85, fy + 0.24, CAB - 0.4))
	# the ladder
	var lb := Vector3(0, 0.0, -(WALK + 0.75))
	var lt := Vector3(0, fy + 0.04, -(WALK + 0.16))
	_ladder(b, timber, lb, lt)
	b.bake(parent, "Body")
	var board := Node3D.new()
	parent.add_child(board)
	board.position = Vector3(0, fy + 0.55, -(WALK + 0.03))
	for i in range(2):
		Mats.box(board, Vector3(1.9, 0.2, 0.04), Vector3(-1.72, 0.14 - i * 0.21, -0.03), Mats.wood(Color(0.17, 0.15, 0.13)))
	P._label(board, "RAMSHORN", Vector3(-1.72, 0.13, -0.06), 0.13, Color(0.93, 0.85, 0.62), Vector3(0, PI, 0))
	P._label(board, "FIRE TOWER", Vector3(-1.72, -0.08, -0.06), 0.13, Color(0.93, 0.85, 0.62), Vector3(0, PI, 0))
	# on the door's posts, inside: the light switch and the searchlight's lever; the siren's button on the side wall
	var box := Mats.solid(Color(0.16, 0.19, 0.17), 0.55, 0.5)
	var pale := Color(0.93, 0.88, 0.7)
	var knobs := {}
	for q: Array in [["lamp", "LIGHT", Vector3(0.98, fy + 1.27, -CAB + 0.07), 0.0], ["search", "SEARCHLIGHT", Vector3(-1.08, fy + 1.27, -CAB + 0.07), 0.0],
			["siren", "SIREN", Vector3(CAB - 0.07, fy + 1.27, -0.75), -PI * 0.5]]:
		var pn := Node3D.new()
		parent.add_child(pn)
		pn.position = q[2]
		pn.rotation.y = q[3]
		Mats.box(pn, Vector3(0.5, 0.52, 0.03), Vector3(0, 0, -0.025), boards)
		Mats.box(pn, Vector3(0.17, 0.24, 0.07), Vector3(0, 0.06, 0.02), box)
		P._label(pn, q[1], Vector3(0, -0.17, 0.0), 0.075 if q[0] != "search" else 0.056, pale)
		var knob: Node3D
		if q[0] == "siren":
			knob = Mats.cyl(pn, 0.052, 0.052, 0.04, Vector3(0, 0.06, 0.07), Mats.solid(Color(0.75, 0.06, 0.04), 0.35), Vector3(PI * 0.5, 0, 0), 20)
		else:
			knob = Node3D.new()
			pn.add_child(knob)
			knob.position = Vector3(0, 0.06, 0.05)
			Mats.box(knob, Vector3(0.028, 0.03, 0.1), Vector3(0, 0, 0.035), Mats.solid(Color(0.85, 0.82, 0.74), 0.4))
			knob.rotation.x = 0.6   # (down: off)
		knobs[q[0]] = knob
	var lamp := P._lantern(parent, Vector3(0.0, fy + 1.9, -0.6), 1.5, 7.0)
	lamp.visible = false
	var globe := Mats.ball(parent, 0.24, Vector3(0, fy + eave + rise + 0.85, 0), Mats.glow(Color(1.0, 0.78, 0.42), 7.0))
	globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	globe.visible = false
	# on the roof: the searchlight on a post over the front (it turns every way), and the siren's two horns
	var sy := fy + eave + rise + 0.95
	var mast := P.Batch.new()
	mast.cyl(iron, 0.045, 0.055, rise + 0.95, Vector3(0, fy + eave + 0.1 + (rise + 0.85) * 0.5, -half + 0.3), Vector3.ZERO, 10)
	P._bseg(mast, iron, Vector3(0, sy - 0.5, -half + 0.3), Vector3(0, fy + eave + rise * 0.72, -0.5), 0.05)
	for s: float in [-1.0, 1.0]:
		mast.cyl(Mats.solid(Color(0.5, 0.1, 0.07), 0.5, 0.4), 0.05, 0.2, 0.42, Vector3(half - 0.75 + s * 0.24, fy + eave + 0.95, 0.5), Vector3(0, 0, -s * PI * 0.5), 18)
	mast.cyl(iron, 0.11, 0.11, 0.2, Vector3(half - 0.75, fy + eave + 0.95, 0.5), Vector3(0, 0, PI * 0.5), 14)
	mast.cyl(iron, 0.04, 0.04, 0.75, Vector3(half - 0.75, fy + eave + 0.58, 0.5), Vector3.ZERO, 8)
	mast.bake(parent, "RoofGear")
	var beam := Node3D.new()      # (turns: its -Z is where it shines)
	parent.add_child(beam)
	beam.position = Vector3(0, sy, -half + 0.3)
	Mats.cyl(beam, 0.3, 0.24, 0.42, Vector3.ZERO, Mats.solid(Color(0.13, 0.15, 0.14), 0.5, 0.6), Vector3(-PI * 0.5, 0, 0), 20)
	Mats.cyl(beam, 0.32, 0.32, 0.05, Vector3(0, 0, -0.21), Mats.solid(Color(0.3, 0.27, 0.2), 0.4, 0.8), Vector3(PI * 0.5, 0, 0), 20)
	var dark := Mats.cyl(beam, 0.27, 0.27, 0.02, Vector3(0, 0, -0.235), Mats.solid(Color(0.3, 0.33, 0.34), 0.1, 0.3), Vector3(PI * 0.5, 0, 0), 20)
	var shine := Node3D.new()     # (what's only there while it's on)
	beam.add_child(shine)
	var glass := Mats.cyl(shine, 0.275, 0.275, 0.02, Vector3(0, 0, -0.24), Mats.glow(Color(1.0, 0.96, 0.84), 9.0), Vector3(PI * 0.5, 0, 0), 20)
	for mi: MeshInstance3D in [dark, glass]:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sl := SpotLight3D.new()
	sl.light_color = Color(1.0, 0.96, 0.86)
	sl.light_energy = 70.0
	sl.spot_range = BEAM
	sl.spot_angle = 12.0
	sl.spot_angle_attenuation = 0.55
	sl.spot_attenuation = 0.55
	sl.light_volumetric_fog_energy = 0.35
	sl.shadow_enabled = Settings.quality >= 1
	sl.position = Vector3(0, 0, -0.4)
	shine.add_child(sl)
	var ray := MeshInstance3D.new()
	ray.mesh = _ray_mesh(BEAM * 0.75, 0.26, 12.0)
	ray.material_override = _ray_mat()
	ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ray.position = Vector3(0, 0, -0.26)
	shine.add_child(ray)
	shine.visible = false
	return {"knobs": knobs, "switch": Vector3(0.98, fy + 1.27, -CAB + 0.07), "lever": Vector3(-1.08, fy + 1.27, -CAB + 0.07), "button": Vector3(CAB - 0.07, fy + 1.27, -0.75),
		"bed": Vector3(-0.85, fy + 0.45, CAB - 0.4), "beam": beam, "shine": shine, "horn": Vector3(half - 0.75, fy + eave + 0.95, 0.5),
		"ladder_bottom": lb, "ladder_top": lt, "ladder_out": Vector3(0, 0, -1), "deck": Vector3(0, fy, -(WALK - 0.55)), "cab": Vector3(0, fy, 0), "cab_half": CAB,
		"lamp": lamp, "globe": globe, "lamp_at": Vector3(0, fy, -0.6), "crate": Vector3(1.4, fy, 1.45), "top": Vector3(0, fy + eave + rise, 0),
		"perch": Vector3(1.15, fy + eave + 0.1 + rise * (1.0 - 1.15 / half), -0.5)}


const BEAM := 130.0   # how far the tower's searchlight shines


## The searchlight's beam in the air: a long thin cone down -Z, `r0` wide at the lamp and `r1` at the end.
static func _ray_mesh(long: float, r0: float, r1: float) -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var n := 28
	var rows := 10
	for j in range(rows + 1):
		var k := pow(float(j) / rows, 1.8)
		for i in range(n + 1):
			var a := TAU * i / n
			var out := Vector3(cos(a), sin(a), 0)
			vs.append(out * lerpf(r0, r1, k) + Vector3(0, 0, -long * k))
			ns.append(out)
			uv.append(Vector2(float(i) / n, k))
			if j < rows and i < n:
				var o := j * (n + 1) + i
				ix.append_array([o, o + 1, o + n + 1, o + 1, o + n + 2, o + n + 1])
	var a2 := []
	a2.resize(Mesh.ARRAY_MAX)
	a2[Mesh.ARRAY_VERTEX] = vs
	a2[Mesh.ARRAY_NORMAL] = ns
	a2[Mesh.ARRAY_TEX_UV] = uv
	a2[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
	return m


## Faint light in the air: strongest at the lamp and through the middle of the beam, nothing at its edges, and gone
## right round your own eyes. By day it hardly shows (`k`).
static func _ray_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float k = 1.0;
void fragment() {
	float along = pow(1.0 - UV.y, 2.2);
	float middle = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.5);
	float near = smoothstep(1.5, 9.0, -VERTEX.z);
	ALBEDO = vec3(1.0, 0.95, 0.82) * along * middle * near * 0.16 * k;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## One side of a hipped roof, its eave along -Z: a flat triangle with the shingles the right way up.
static func _hip(half: float, rise: float, slope: float) -> ArrayMesh:
	var vs := PackedVector3Array([Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(0, rise, 0)])
	var n := Vector3(0, half, -rise).normalized()
	var ns := PackedVector3Array([n, n, n])
	var uvs := PackedVector2Array([Vector2(-half, slope) / 1.5, Vector2(half, slope) / 1.5, Vector2(0, 0)])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vs
	a[Mesh.ARRAY_NORMAL] = ns
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 1])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## A deer stand: a small platform 4.4 m up on four poles, with a rail, a plank to sit on and a ladder on -Z.
## Returns {ladder_bottom, ladder_top, ladder_out, deck}.
static func deer_stand(parent: Node3D) -> Dictionary:
	var wood := Mats.wood(Color(0.29, 0.22, 0.15))
	var b := P.Batch.new()
	var sb := P._body(parent)
	var rb := _rail_body(parent)
	var h := 4.4
	var d := 0.95
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			P._bseg(b, wood, Vector3(x * 1.25, -0.6, z * 1.25), Vector3(x * 0.85, h, z * 0.85), 0.13)
			P._shape_xf(sb, Vector3(0.14, 0.14, h + 0.6), P._seg_xf(Vector3(x * 1.25, -0.6, z * 1.25), Vector3(x * 0.85, h, z * 0.85)))
	for k in range(4):
		var turn := Basis(Vector3.UP, PI * 0.5 * k)
		for q: Array in [[Vector3(-1.2, 0.4, 1.2), Vector3(0.95, 3.9, 0.92)], [Vector3(-1.05, 2.1, 1.05), Vector3(1.05, 2.1, 1.05)]]:
			P._bseg(b, wood, turn * (q[0] as Vector3), turn * (q[1] as Vector3), 0.06, 0.09)
	var fy := h + 0.1
	for i in range(7):
		b.box(wood, Vector3(d * 2.0, 0.06, 0.255), Vector3(0, fy - 0.03, -d + 0.135 + i * 0.272))
	P._shape(sb, Vector3(d * 2.0, 0.14, d * 2.0), Vector3(0, fy - 0.07, 0))
	var e := d - 0.05
	_railing(b, wood, rb, Vector3(-e, fy, e), Vector3(e, fy, e))
	_railing(b, wood, rb, Vector3(-e, fy, -e), Vector3(-e, fy, e))
	_railing(b, wood, rb, Vector3(e, fy, -e), Vector3(e, fy, e))
	P._shape(rb, Vector3(d * 2.0, 1.2, 0.1), Vector3(0, fy + 0.6, -e))
	b.box(wood, Vector3(d * 2.0, 0.06, 0.26), Vector3(0, fy + 0.45, e - 0.16))
	P._shape(sb, Vector3(d * 2.0, 0.08, 0.26), Vector3(0, fy + 0.45, e - 0.16))
	# burlap round three sides, so what walks below doesn't see you move
	var sack := Mats.solid(Color(0.34, 0.29, 0.19), 1.0)
	b.box(sack, Vector3(e * 2.0, 0.42, 0.02), Vector3(0, fy + 0.27, e + 0.05))
	for x: float in [-1.0, 1.0]:
		b.box(sack, Vector3(0.02, 0.42, e * 2.0), Vector3(x * (e + 0.05), fy + 0.27, 0))
	var lb := Vector3(0, 0, -(d + 0.5))
	var lt := Vector3(0, fy + 0.04, -(d + 0.14))
	_ladder(b, wood, lb, lt)
	var mi := b.bake(parent, "Stand")
	mi.visibility_range_end = 170.0
	return {"ladder_bottom": lb, "ladder_top": lt, "ladder_out": Vector3(0, 0, -1), "deck": Vector3(0, fy, -(d - 0.5))}


## A fishing camp on the gravel: a canvas lean-to (open toward -Z), a log to sit on, fishing poles and a ring of stones.
## Returns {fire (where the fire goes), crate}.
static func fishing_camp(parent: Node3D) -> Dictionary:
	var wood := Mats.wood(Color(0.33, 0.25, 0.17))
	var canvas := Mats.solid(Color(0.43, 0.38, 0.27), 1.0)
	var b := P.Batch.new()
	for x: float in [-1.2, 1.2]:
		P._bseg(b, wood, Vector3(x, -0.3, 0.2), Vector3(x, 1.65, 0.2), 0.07)
		P._bseg(b, wood, Vector3(x, 1.65, 0.2), Vector3(x, 0.0, 2.0), 0.05)
	P._bseg(b, wood, Vector3(-1.4, 1.65, 0.2), Vector3(1.4, 1.65, 0.2), 0.06)
	b.box(canvas, Vector3(2.6, 0.03, 2.5), Vector3(0, 0.86, 1.12), Vector3(0.742, 0, 0))
	b.box(Mats.solid(Color(0.3, 0.17, 0.12), 1.0), Vector3(1.9, 0.09, 0.8), Vector3(0, 0.07, 0.95))      # a bedroll
	b.cyl(wood, 0.2, 0.22, 1.7, Vector3(-0.1, 0.2, -2.3), Vector3(0, 0.15, PI * 0.5), 9)
	for k in range(8):
		var a := TAU * k / 8.0
		b.ball(Mats.solid(Color(0.33, 0.32, 0.3)), 0.15, Vector3(cos(a) * 0.48, 0.06, -1.1 + sin(a) * 0.48), Vector3(1.1, 0.7, 1.0), 7)
	for k in range(3):      # poles leaning on the lean-to
		P._bseg(b, Mats.solid(Color(0.5, 0.4, 0.2)), Vector3(1.55 + k * 0.1, 0.0, -0.3), Vector3(1.32 + k * 0.03, 2.3, 0.3), 0.02)
	b.bake(parent, "Camp").visibility_range_end = 120.0
	var sb := P._body(parent)
	P._shape(sb, Vector3(1.7, 0.42, 0.42), Vector3(-0.1, 0.2, -2.3), Vector3(0, 0.15, 0))
	P._shape(sb, Vector3(2.6, 0.06, 2.5), Vector3(0, 0.86, 1.12), Vector3(0.742, 0, 0))
	return {"fire": Vector3(0, 0.02, -1.1), "crate": Vector3(-0.75, 0.0, 0.45)}


## What a family leaves round its house (b is a Building, 1 unit a metre, its front +Z): a stone chimney, a stack of split
## wood, a rain barrel. `style` picks which. One mesh, gone from far off.
static func yard_things(b: Node3D, style: int) -> void:
	var w: float = b.w
	var d: float = b.d
	var h: float = b.h
	var bt := P.Batch.new()
	var sb := P._body(b)
	var side := 1.0 if style % 2 == 0 else -1.0
	if style % 3 != 1:      # a fieldstone chimney up the end wall
		var stone := P._rock()
		var cx := side * (w * 0.5 + 0.42)
		bt.box(stone, Vector3(0.75, h + 0.6, 1.3), Vector3(cx, (h + 0.6) * 0.5 - 0.3, -0.4))
		bt.box(stone, Vector3(0.6, 2.3, 0.75), Vector3(cx, h + 1.1, -0.4))
		bt.box(stone, Vector3(0.74, 0.12, 0.9), Vector3(cx, h + 2.26, -0.4))
		P._shape(sb, Vector3(0.75, h + 0.6, 1.3), Vector3(cx, (h + 0.6) * 0.5 - 0.3, -0.4))
		b.set_meta("chimney", Vector3(cx, h + 2.35, -0.4))
	else:
		b.set_meta("chimney", Vector3(w * 0.5 - 0.6, h + 1.95, -d * 0.5 + 0.6))      # (its stove pipe)
	# split wood, stacked against the other end
	var wx := -side * (w * 0.5 + 0.42)
	var oak := Mats.wood(Color(0.44, 0.33, 0.21))
	for r in range(4):
		for i in range(7 - r):
			bt.cyl(oak, 0.085, 0.085, 0.5, Vector3(wx, 0.09 + r * 0.15, -d * 0.5 + 0.9 + (i + r * 0.5) * 0.175), Vector3(0, 0, PI * 0.5), 6)
	P._shape(sb, Vector3(0.5, 0.62, 1.25), Vector3(wx, 0.3, -d * 0.5 + 1.42))
	if style % 2 == 1:      # a rain barrel at the corner
		var at := Vector3(side * (w * 0.5 + 0.42), 0.42, d * 0.5 - 0.5)
		bt.cyl(Mats.wood(Color(0.36, 0.26, 0.16)), 0.29, 0.29, 0.9, at, Vector3.ZERO, 14)
		for y: float in [-0.3, 0.0, 0.3]:
			bt.cyl(Mats.solid(Color(0.12, 0.1, 0.09), 0.6, 0.6), 0.3, 0.3, 0.035, at + Vector3(0, y, 0), Vector3.ZERO, 14)
		P._shape(sb, Vector3(0.55, 0.9, 0.55), at)
	bt.bake(b, "Yard").visibility_range_end = 130.0


## A clothesline with the week's wash on it, along X, `long` metres between its posts.
static func clothesline(parent: Node3D, long: float) -> void:
	var wood := Mats.wood(Color(0.34, 0.27, 0.19))
	var b := P.Batch.new()
	for s: float in [-1.0, 1.0]:
		b.box(wood, Vector3(0.1, 2.1, 0.1), Vector3(s * long * 0.5, 0.95, 0))
		b.box(wood, Vector3(0.08, 0.08, 0.7), Vector3(s * long * 0.5, 1.9, 0))
	b.box(Mats.solid(Color(0.7, 0.68, 0.62)), Vector3(long, 0.012, 0.012), Vector3(0, 1.86, 0))
	var wash := [Color(0.82, 0.8, 0.74), Color(0.3, 0.38, 0.55), Color(0.62, 0.22, 0.18), Color(0.75, 0.66, 0.4), Color(0.35, 0.48, 0.36)]
	var n := int(long / 0.95)
	for i in range(n):
		var k := (i * 3 + int(long * 7.0)) % wash.size()
		var tall := 0.55 + 0.25 * ((i * 5) % 3)
		b.box(Mats.solid(wash[k], 1.0), Vector3(0.68, tall, 0.018), Vector3(-long * 0.5 + 0.55 + i * 0.95, 1.85 - tall * 0.5, 0), Vector3(0.05 * ((i % 3) - 1), 0.03 * (i % 2), 0))
	b.bake(parent, "Wash").visibility_range_end = 90.0


## A painted board on two posts, its words facing +Z: a big first line and smaller ones under it.
static func notice(parent: Node3D, lines: Array, wide: float) -> void:
	var post := Mats.wood(Color(0.3, 0.22, 0.14))
	var board := Mats.wood(Color(0.2, 0.15, 0.1))
	var b := P.Batch.new()
	var tall := 0.42 + 0.24 * (lines.size() - 1)
	var n := ceili(tall / 0.2)
	for s: float in [-1.0, 1.0]:
		b.box(post, Vector3(0.12, 2.3, 0.12), Vector3(s * (wide * 0.5 - 0.2), 0.85, -0.06))
	for i in range(n):
		b.box(board, Vector3(wide - (i % 2) * 0.05, 0.195, 0.05), Vector3(0, 1.95 - (i + 0.5) * 0.2, 0.02))
	b.bake(parent, "Notice").visibility_range_end = 110.0
	for i in range(lines.size()):
		P._label(parent, str(lines[i]), Vector3(0, 1.72 - (0.0 if i == 0 else 0.1 + 0.24 * i), 0.052), 0.2 if i == 0 else 0.11, Color(0.95, 0.85, 0.6) if i == 0 else Color(0.85, 0.82, 0.74))
	P._shape(P._body(parent), Vector3(wide, 2.0, 0.16), Vector3(0, 1.0, -0.03))


static var _pelt: ArrayMesh
## A hide hung up by its neck: the legs' flaps sticking out and a tail at the bottom. Its top is at y = 0.
static func pelt() -> ArrayMesh:
	if _pelt == null:
		var half := [Vector2(0.05, 0.0), Vector2(0.09, -0.1), Vector2(0.17, -0.16), Vector2(0.34, -0.12), Vector2(0.36, -0.19), Vector2(0.22, -0.3), Vector2(0.24, -0.5), Vector2(0.23, -0.68),
			Vector2(0.37, -0.82), Vector2(0.33, -0.89), Vector2(0.17, -0.85), Vector2(0.05, -0.89), Vector2(0.02, -1.04)]
		var poly := PackedVector2Array()
		for q: Vector2 in half:
			poly.append(q)
		half.reverse()
		for q: Vector2 in half:
			poly.append(Vector2(-q.x, q.y))
		_pelt = P._extrude(poly, 0.012, -0.012)
	return _pelt
