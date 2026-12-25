extends Node3D
## Skinning and butchering a dead animal or monster, stroke by stroke, while the "Press E" bar fills (Blood and gore
## on; the user's idea, 2026-12-25). First the belly is slit, then the hide comes off and lies beside the body, then
## legs, arms and head are cut off and drop next to it. It takes exactly as long as the bar and changes nothing else:
## stop half-way and what's cut stays cut, and the next one goes on from there.
## It hangs on the creature (Creature.butcher), so what's left goes when the body goes. Every computer plays its own.

signal stroke(k: int)

const SCULPT := preload("res://scripts/game/sculpt.gd")

var c                        # the creature
var done := 0                # strokes so far
var strokes: Array = []      # what each one does: ["slit"], ["hide"] or ["cut", joint, ...]
var _at := 0.0               # how far along (0 to 1)
var by := 0                  # ...and who
var _playing := 0.0          # a friend's doing it: seconds for the whole of it (0: not)
var _torso: Array = []
var _limb_of := {}           # joint -> the meshes that go with it
var _mid := Vector3.ZERO     # the middle of the body, in the world
var _big := 1.0
var _rng := RandomNumberGenerator.new()
var _meat: Material
var _bone: Material


static var _meats := {}


## Raw flesh: dark red muscle in long fibres, with pale fat between. (`col`: this one's blood; the Grey's is green.)
## Made while the game loads (Game._warm_bodies), so the first stroke doesn't wait for it.
static func meat(col: Color) -> StandardMaterial3D:
	var key := col.to_html()
	if _meats.has(key):
		return _meats[key]
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var f := FastNoiseLite.new()
	f.seed = 5
	f.frequency = 0.03
	f.fractal_octaves = 3
	var red := Color(col.r * 0.95 + 0.02, col.g + 0.012, col.b + 0.01)
	if col.g > col.r:
		red = red.darkened(0.45)   # (the Grey's: green, but it doesn't shine)
	var dark := red.darkened(0.55)
	var fat := Color(0.62, 0.45, 0.33).lerp(red, 0.25)
	for y in range(n):
		for x in range(n):
			# (wraps round, so there's no seam)
			var a := TAU * x / n
			var b := TAU * y / n
			var fib := f.get_noise_3d(cos(a) * 46.0, sin(a) * 46.0, cos(b) * 9.0 + sin(b) * 7.0) * 0.5 + 0.5
			var pale := f.get_noise_3d(cos(b) * 26.0 + 90.0, sin(b) * 26.0, sin(a) * 26.0 + cos(a) * 9.0) * 0.5 + 0.5
			img.set_pixel(x, y, dark.lerp(red, smoothstep(0.25, 0.7, fib)).lerp(fat, smoothstep(0.62, 0.74, pale) * 0.75))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 3.2
	m.roughness = 0.58
	m.metallic_specular = 0.3
	_meats[key] = m
	return m


func setup(creature) -> void:
	c = creature
	name = "Butcher"
	_rng.seed = c.cid * 7919
	_big = clampf(float(c.cfg["height"]), 0.35, 2.6)
	var col: Color = c.blood_color()
	_meat = meat(col)
	if c.rig["kind"] == "biped":
		c.model.rotation.x = -PI * 0.5 + c._slope
		c.model.position.y = 0.2
	else:
		c.model.rotation.z = PI * 0.5
		c.model.rotation.x = c._slope
	c.motion.lie_down(9.0)   # (settled for good: started on the moment it fell)
	c._set_glow(false)   # (the golden "there's something here" shine; the arrow over it stays until it's taken)
	_bone = Mats.solid(Color(0.8, 0.74, 0.62), 0.55)
	var joints: Array = []
	for k in ["legs", "arms", "wings"]:
		joints.append_array(c.rig.get(k, []))
	for k in ["tail", "head"]:
		if c.rig.has(k):
			joints.append(c.rig[k])
	joints = joints.filter(func(j) -> bool: return j is Node3D and is_instance_valid(j) and j != c.rig.get("body") and j != c.model)
	var parts: Array = c._body_parts()
	for m: MeshInstance3D in parts:
		var own: Node3D = null
		var n: Node = m
		while n != null and n != c.model:
			if n in joints:
				own = n   # (the outermost one: a jaw goes with the head)
			n = n.get_parent()
		if own == null:
			_torso.append(m)
		else:
			_limb_of[own] = _limb_of.get(own, []) + [m]
	var box := AABB()
	for i in range(_torso.size()):
		var b: AABB = (_torso[i] as MeshInstance3D).global_transform * (_torso[i] as MeshInstance3D).mesh.get_aabb()
		box = b if i == 0 else box.merge(b)
	_mid = box.get_center() if not _torso.is_empty() else c.global_position + Vector3.UP * 0.2
	# in what order: the head last, at most four strokes for all the rest
	var head = c.rig.get("head")
	var rest: Array = joints.filter(func(j) -> bool: return j != head and _limb_of.has(j))
	strokes = [["slit"]]
	if not _clothed():
		strokes.append(["hide"])
	var per := int(ceilf(rest.size() / 4.0))
	var i := 0
	while i < rest.size():
		strokes.append(["cut"] + rest.slice(i, i + per))
		i += per
	if _limb_of.has(head):
		strokes.append(["cut", head])


## People-shaped ones in clothes have no hide to take.
func _clothed() -> bool:
	return c._crone or c.type == "dwarf"


## When stroke `k` lands (0 to 1 along the bar).
func _when(k: int) -> float:
	return lerpf(0.1, 0.94, float(k) / maxf(strokes.size() - 1, 1.0))


## The bar is this far along.
func to(at: float) -> void:
	_at = at
	while done < strokes.size() and at >= _when(done):
		_do(done, false)
		done += 1


## A friend started on it (`secs` for the whole bar), or stopped (0).
func play(secs: float) -> void:
	_playing = secs
	_at = 0.0


func _process(delta: float) -> void:
	if _playing > 0.0 and not c.game.players.has(by):
		_playing = 0.0   # (they left the game)
	if _playing > 0.0:
		to(minf(_at + delta / _playing, 1.0))


## It's been taken: whatever isn't cut yet comes apart now (a computer that saw none of it, or a slow one).
func finish() -> void:
	_playing = 0.0
	var quiet := done < strokes.size() - 1
	while done < strokes.size():
		_do(done, quiet)
		done += 1


func _do(k: int, quiet: bool) -> void:
	var s: Array = strokes[k]
	var at := _mid
	match s[0]:
		"slit": _slit()
		"hide": _hide()
		"cut":
			for j in s.slice(1):
				if is_instance_valid(j):
					at = (j as Node3D).global_position
					_cut(j)
	if quiet:
		return
	stroke.emit(k)
	var out := (at - _mid) * Vector3(1, 0, 1)
	Mats.bleed(c.game, at + Vector3.UP * 0.04, out.normalized() + Vector3.UP * 0.8 if out.length() > 0.02 else Vector3.UP, c.blood_color(), clampf(_big * 0.5, 0.35, 0.9))
	Mats.gore(c.game, at + Vector3.UP * 0.1, Vector3.ZERO, clampf(_big * 0.45, 0.3, 0.9), c.blood_color())
	Sfx.play_at("rip" if s[0] == "hide" else "crunch", at, -5.0, _rng.randf_range(1.05, 1.3) * lerpf(1.15, 0.9, clampf(_big / 2.6, 0.0, 1.0)), 22.0)


## Down the belly: one long gash.
func _slit() -> void:
	if _torso.is_empty():
		return
	var big: MeshInstance3D = _torso[0]
	for m: MeshInstance3D in _torso:
		if m.mesh.get_aabb().get_volume() > big.mesh.get_aabb().get_volume():
			big = m
	var b := big.mesh.get_aabb()
	var ax := b.size.max_axis_index()
	var inv: Transform3D = c.global_transform.affine_inverse()
	# (on the side that's up, a little toward you, so you see it)
	var tilt := Vector3.UP * 2.0 - _side().rotated(Vector3.UP, -1.1) * 1.4
	var from: Vector3 = big.global_transform * b.get_center() + tilt
	var hit: Dictionary = c._shot_part(inv * from, (inv.basis * -tilt).normalized())
	if hit.is_empty():
		return
	var axis := Vector3.ZERO
	axis[ax] = 1.0
	axis = (big.global_basis * axis).normalized()
	var n := tilt.normalized()
	var x := (axis - n * axis.dot(n)).normalized()
	var ln: float = b.size[ax] * big.global_basis.get_scale()[ax] * 0.33
	var gash := Node3D.new()
	gash.set_meta("wound", true)
	add_child(gash)
	gash.global_transform = Transform3D(Basis(x, n, x.cross(n)), (hit["at"] as Vector3) - n * 0.012 * _big)
	gash.reparent(big, true)
	var open := clampf(ln * 0.17, 0.012, 0.07)
	Mats.ball(gash, 1.0, Vector3.ZERO, _meat, Vector3(ln, 0.03 * _big, open), 12)
	Mats.ball(gash, 1.0, Vector3(0, 0.014 * _big, 0), Mats.solid(Color(0.05, 0.004, 0.004), 0.5), Vector3(ln * 0.86, 0.022 * _big, open * 0.42), 10)


## The hide comes off: raw flesh under it, and the skin lies flat beside the body.
func _hide() -> void:
	var pelt := Node3D.new()
	add_child(pelt)
	pelt.global_position = _mid
	var side := _side()
	for m: MeshInstance3D in _torso:
		if m.mesh.get_aabb().size.length() > 0.3 * _big:
			var copy := m.duplicate() as MeshInstance3D
			pelt.add_child(copy)
			for ch in copy.get_children():
				if ch.has_meta("wound"):
					ch.queue_free()
			copy.global_transform = m.global_transform
			copy.set_meta("was", global_transform.affine_inverse() * m.global_transform)
		m.material_override = _meat
		for i in range(m.mesh.get_surface_count()):
			m.set_surface_override_material(i, null)
		for ch in m.get_children():
			if ch.has_meta("fur") or ch.has_meta("wound"):
				(ch as Node3D).visible = false
	var land := _land(_mid + side * (0.55 * _big + 0.3))
	var spot: Vector3 = land[0] + land[1] * 0.03
	pelt.basis = Basis(Quaternion(Vector3.UP, land[1]))   # (flat along the slope)
	for copy in pelt.get_children():
		(copy as Node3D).transform = pelt.transform.affine_inverse() * (copy as Node3D).get_meta("was")
	pelt.scale = Vector3(1.0, 0.5, 1.0)
	var tw := create_tween().set_parallel()
	tw.tween_property(pelt, "global_position", spot, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(pelt, "scale", Vector3(1.12, 0.07, 1.12), 0.22)


## Off comes a leg, an arm or the head, and drops beside the body.
func _cut(j: Node3D) -> void:
	var from := j.get_parent() as Node3D
	var root_at := j.position
	var box := AABB()
	var first := true
	var near := INF
	var r := 0.03
	for m: MeshInstance3D in _limb_of.get(j, []):
		if is_instance_valid(m):
			var b: AABB = (j.global_transform.affine_inverse() * m.global_transform) * m.mesh.get_aabb()
			# as thick as the piece right at the joint
			var gap := Vector3.ZERO.clamp(b.position, b.end).length() - b.get_volume() * 0.01
			if gap < near:
				near = gap
				var dims := [b.size.x, b.size.y, b.size.z]
				dims.sort()
				r = clampf(float(dims[0] + dims[1]) * 0.25 * 0.72, 0.01, 0.12)
			box = b if first else box.merge(b)
			first = false
	if first:
		return
	var mid := j.global_transform * box.get_center()
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = mid
	# the cut, on both sides
	var along := box.get_center().normalized() if box.get_center().length() > 0.01 else Vector3.DOWN
	_stump(from, root_at, from.global_basis.inverse() * (j.global_basis * along), r)
	j.reparent(holder, true)
	_stump(j, Vector3.ZERO, -along, r)
	# it drops a little way off, turned a bit, lying on the ground
	var out := (mid - _mid) * Vector3(1, 0, 1)
	out = out.normalized() if out.length() > 0.05 else _side()
	out = out.rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5))
	var turn := Basis(Vector3.UP, _rng.randf_range(-0.6, 0.6)) * Basis(out.cross(Vector3.UP), _rng.randf_range(-0.25, 0.1))
	var low := INF
	var rel := Transform3D(turn, Vector3.ZERO) * Transform3D(Basis(), -mid) * j.global_transform
	for i in range(8):
		low = minf(low, (rel * box.get_endpoint(i)).y)
	var land := _land(mid + out * _rng.randf_range(0.28, 0.46) * maxf(_big, 0.7))
	var spot: Vector3 = land[0] - land[1] * low * 0.86
	var start := holder.global_position
	var q := Quaternion(Vector3.UP, land[1]) * turn.get_rotation_quaternion()   # (along the slope, not into it)
	var hop := 0.07 * _big
	create_tween().tween_method(func(k: float) -> void:
		if is_instance_valid(holder):
			holder.global_position = start.lerp(spot, k) + Vector3.UP * hop * 4.0 * k * (1.0 - k)
			holder.quaternion = Quaternion.IDENTITY.slerp(q, k), 0.0, 1.0, 0.24)


func _stump(on: Node3D, at: Vector3, out: Vector3, r: float) -> void:
	out = out.normalized() if out.length() > 0.001 else Vector3.UP
	Mats.ball(on, r, at, _meat, Vector3.ONE, 10)
	var b := Mats.cyl(on, r * 0.3, r * 0.3, r * 1.7, at + out * r * 0.75, _bone, Vector3.ZERO, 6)
	b.basis = Basis(Quaternion(Vector3.UP, out)) if out.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)


## Away from whoever is nearest (you see it land), across the body.
func _side() -> Vector3:
	var me = c.game.local_player
	var d: Vector3 = (_mid - me.global_position) * Vector3(1, 0, 1) if me else Vector3.FORWARD
	return (d.normalized() if d.length() > 0.1 else Vector3.FORWARD).rotated(Vector3.UP, 1.1)


## Where something dropped at `p` comes to lie: [the point, which way is up there]. Not up on a rock or a log: then it
## stays close by the body.
func _land(p: Vector3) -> Array:
	var space := get_world_3d().direct_space_state
	for k: float in [1.0, 0.5, 0.0]:
		var at := _mid.lerp(p, k)
		at.y = p.y
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 3.0, GameData.L_WORLD))
		if not hit.is_empty() and ((hit["position"] as Vector3).y < _mid.y + 0.45 * _big or k == 0.0):
			var n: Vector3 = hit["normal"]
			return [hit["position"], n if n.y > 0.6 else Vector3.UP]
	return [Vector3(p.x, c.global_position.y, p.z), Vector3.UP]
