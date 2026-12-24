extends Node3D
## How a monster finishes you off (Player._go_down with a creature to blame): you see it lunge, the camera
## pulls out, and it grabs you, tears at you and drops you. Every computer plays the same scene; only the
## one who's caught gets the camera, the black bars and the skip button.
##
## A stand-in body hangs from the monster's grip (Creature.finisher_hold) with loose arms, legs and head.
## `full`: nobody is left to help, so it tears you apart. With a friend still on their feet it only mauls
## you and lets go: they can shoot it off you, and can still get you back up afterwards.
## The Blood setting off: no blood and nothing comes off.

const GRAB := 0.7        # it has hold of you
const LIFT := 1.6        # lifted, or pinned to the ground
const DROP := 3.2        # lets go
const LEN := 4.3         # over
const POV := 0.62        # you see it coming through your own eyes until here
const HITS := [1.72, 2.12, 2.55, 2.95]   # each wrench and bite
const CHEST := 1.35      # how high a standing person's chest is
const SKIP_AFTER := 1.0
const BODY_MASK := GameData.L_WORLD | GameData.L_DOOR

signal over

var game
var victim: Player
var beast: Creature
var full := false
var mine := false            # it's you: camera, bars, skip
var t := 0.0
var hits_done := 0
var torn := 0                # how many parts have come off (the robot checks)
var ended := false
var skipped := false

var _style := "maul"
var _rng := RandomNumberGenerator.new()
var _floor := 0.0
var _toward := Vector3.FORWARD   # flat, from you to it
var _doll: Node3D            # its origin is the chest
var _rig: Dictionary
var _limbs: Array = []       # {node, rest, len, dir, vel, up, on}
var _bits: Array = []        # loose things flying: {node, vel, spin, r, rest, blood_t}
var _pos_prev := Vector3.ZERO
var _vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _jerk := Vector3.ZERO
var _jerk_v := Vector3.ZERO
var _twist := 0.0
var _twist_v := 0.0
var _dropped := false
var _landed := false
var _stand: Quaternion
var _start := Vector3.ZERO
var _cam: Camera3D
var _cam_side := 0.0
var _cam_r := 4.0
var _cam_from: Transform3D
var _look := Vector3.ZERO
var _shake := 0.0
var _ui: CanvasLayer
var _bars: Array = []
var _fade: ColorRect
var _hint: Label
var _lens: Control
var _spots: Array = []       # blood on the lens: [at (0-1), size, born]
var _leaving := -1.0
var _blood := true


func setup(g, p: Player, c: Creature, all_out: bool) -> void:
	game = g
	victim = p
	beast = c
	full = all_out
	mine = p.is_local
	_blood = Settings.blood
	name = "DeathScene"


func _ready() -> void:
	_rng.seed = hash([victim.peer_id, beast.cid, int(game.now)])
	_style = beast.finisher_style()
	_start = victim.global_position
	_floor = _ground(_start + Vector3.UP * 0.8, _start.y)
	_toward = beast.global_position - _start
	_toward.y = 0.0
	_toward = _toward.normalized() if _toward.length() > 0.05 else -victim.global_basis.z
	_build_doll()
	_drop_things()
	victim.in_scene = true
	victim.body_root.visible = false
	if victim.name_tag:
		victim.name_tag.visible = false
	if mine:
		_build_view()
	Sfx.play_at("growl", beast.global_position + Vector3.UP, 4.0, 0.8, 60.0)


func _build_doll() -> void:
	_doll = Node3D.new()
	add_child(_doll)
	var armor := str(victim.summary.get("armor", "canvas"))
	var jacket: Color = GameData.ARMORS.get(armor, GameData.ARMORS["canvas"])["color"]
	var skin := Color(0.78, 0.6, 0.48).darkened(float(int(victim.summary.get("color", victim.peer_id)) % 4) * 0.12)
	_rig = Models.human(jacket, Color(0.17, 0.2, 0.28), skin, victim.color, "")
	var root: Node3D = _rig["root"]
	_doll.add_child(root)
	root.position = Vector3(0, -CHEST, 0)
	for i in range(2):
		_limb(_rig["arms"][i], Vector3.DOWN, 0.64)
		_limb(_rig["legs"][i], Vector3.DOWN, 0.86)
	_limb(_rig["head"], Vector3.UP, 0.24)
	_stand = Basis.looking_at(_toward, Vector3.UP).get_rotation_quaternion()
	_doll.global_position = Vector3(_start.x, _floor + CHEST, _start.z)
	_doll.quaternion = _stand
	_pos_prev = _doll.global_position
	for l: Dictionary in _limbs:
		l["dir"] = _doll.global_basis * (l["rest"] as Vector3)
	_doll.visible = not mine   # (until the camera is outside you)


func _limb(n: Node3D, rest: Vector3, length: float) -> void:
	_limbs.append({"node": n, "rest": rest, "len": length, "dir": rest, "vel": Vector3.ZERO, "on": true})


## Your gun flies out of your hand, and your flashlight rolls away and lights the whole thing from the ground.
func _drop_things() -> void:
	var side := _toward.cross(Vector3.UP)
	var wid: String = victim.weapon_id if mine else victim.net_weapon
	if GameData.WEAPONS.has(wid):
		var gun: Node3D = Models.weapon_view(wid, false)["root"]
		add_child(gun)
		gun.global_position = _start + Vector3.UP * 1.2 + side * 0.3
		_bits.append({"node": gun, "vel": side * 2.2 + Vector3.UP * 2.2 - _toward, "spin": Vector3(3, 5, 2), "r": 0.05, "rest": false, "blood": 0.0})
	var night: float = clampf(1.0 - float(game.daylight), 0.0, 1.0)
	if World.is_deep(_start):
		night = 1.0
	var at := _start - _toward * 1.5 - side * 1.7
	var wall := _ray(_start + Vector3.UP * 0.5, at + Vector3.UP * 0.5)
	if not wall.is_empty():
		at = (_start + Vector3.UP * 0.5).lerp(wall["position"], 0.8)
	at.y = _ground(at + Vector3.UP, _floor) + 0.06
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.93, 0.8)
	lamp.light_energy = 1.0 + 6.0 * night
	lamp.spot_range = 13.0
	lamp.spot_angle = 38.0
	lamp.spot_attenuation = 0.7
	lamp.shadow_enabled = true
	add_child(lamp)
	lamp.look_at_from_position(at, _start + _toward * 0.8 + Vector3.UP * (1.0 + float(beast.cfg["height"]) * 0.25))
	Mats.cyl(lamp, 0.028, 0.02, 0.2, Vector3(0, 0, 0.12), Mats.solid(Color(0.08, 0.08, 0.09), 0.4, 0.6), Vector3(PI * 0.5, 0, 0))
	var rim := OmniLight3D.new()   # a little cold light from behind, so its outline shows against the dark
	rim.light_color = Color(0.55, 0.7, 1.0)
	rim.light_energy = 0.9 * night
	rim.omni_range = 7.0
	add_child(rim)
	rim.global_position = _start + _toward * 2.6 + side * 1.6 + Vector3.UP * 3.0


func _build_view() -> void:
	_cam = Camera3D.new()
	_cam.near = 0.05
	_cam.far = 600.0
	_cam.fov = victim.camera.fov
	add_child(_cam)
	_cam_from = victim.camera.global_transform
	_cam.global_transform = _cam_from
	_cam.current = true
	_pick_side()
	game.hud.root.visible = false
	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	_lens = Control.new()
	_lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.draw.connect(_draw_lens)
	_ui.add_child(_lens)
	for top in [true, false]:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		_ui.add_child(b)
		_bars.append(b)
	_hint = Label.new()
	_hint.text = "E  skip"
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.modulate = Color(1, 1, 1, 0.0)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	_ui.add_child(_hint)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_fade)


## The side with the clearest view of both of you (not through a tree, a wall or a hill).
func _pick_side() -> void:
	var h := float(beast.cfg["height"])
	_cam_r = clampf(1.9 + h * 0.95, 2.7, 5.2)
	var mid := _middle()
	var best := -1.0
	var flip := 1.0 if _rng.randf() < 0.5 else -1.0
	for deg: float in [75.0, 100.0, 50.0, 125.0, 150.0, 25.0]:
		for s: float in [flip, -flip]:
			var a := deg_to_rad(deg) * s
			var clear := _clear(mid, mid + _cam_offset(a))
			var score := clear - absf(deg - 75.0) * 0.004
			if score > best + 0.01:
				best = score
				_cam_side = a


func _cam_offset(a: float) -> Vector3:
	return (_toward * -1.0).rotated(Vector3.UP, a) * _cam_r + Vector3.UP * (0.15 + _cam_r * 0.05)


## How far along a -> b (0 to 1) you can see.
func _clear(a: Vector3, b: Vector3) -> float:
	var hit := _ray(a, b)
	return 1.0 if hit.is_empty() else a.distance_to(hit["position"]) / maxf(a.distance_to(b), 0.01)


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, BODY_MASK))


func _ground(at: Vector3, or_else: float) -> float:
	var hit := _ray(at, at + Vector3.DOWN * 12.0)
	return or_else if hit.is_empty() else (hit["position"] as Vector3).y


func _middle() -> Vector3:
	var h := float(beast.cfg["height"]) if _beast_ok() else 1.4
	return _start + _toward * 0.55 + Vector3.UP * clampf(0.35 + h * 0.36, 0.7, 1.7)


func _beast_ok() -> bool:
	return is_instance_valid(beast) and beast.finishing


func _process(delta: float) -> void:
	if ended:
		return
	if not is_instance_valid(victim):   # they left the game
		_close()
		return
	t += delta
	if not _dropped and (t >= DROP or not _beast_ok()):
		_let_go()
	if t > GRAB:
		while hits_done < HITS.size() and t >= HITS[hits_done] and not _dropped:
			_hit(hits_done)
			hits_done += 1
	_move_doll(delta)
	_move_limbs(delta)
	_move_bits(delta)
	if mine:
		_move_camera(delta)
		_overlay(delta)
		if t > SKIP_AFTER and _leaving < 0.0 and (Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("pause") \
				or Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("fire")):
			skipped = true
			_leaving = 0.0
	if _leaving < 0.0 and t >= LEN:
		_leaving = 0.0
	if _leaving >= 0.0:
		_leaving += delta
		if _leaving >= (0.35 if mine else 0.0):
			_close()


# ------------------------------------------------------------ the body
## Where the chest should be, and which way the body faces.
func _grip() -> Array:
	var hold: Vector3 = beast.finisher_hold().origin
	var to := beast.global_position - hold
	to.y = 0.0
	to = to.normalized() if to.length() > 0.15 else _toward
	var q: Quaternion
	match _style:
		"maul":   # on your back underneath it, head away from it
			hold.y = maxf(hold.y, _floor + 0.17)
			var y := -to
			var z := Vector3.DOWN
			q = Basis(y.cross(z).normalized(), y, z).orthonormalized().get_rotation_quaternion()
		_:   # up in the air, looking it in the face
			q = (Basis.looking_at(to, Vector3.UP) * Basis(Vector3.RIGHT, 0.18)).get_rotation_quaternion()
	return [hold, q]


func _move_doll(real: float) -> void:
	var delta := minf(real, 0.045)   # (the springs stay calm on a slow computer)
	_jerk_v += (-_jerk * 260.0 - _jerk_v * 13.0) * delta
	_jerk += _jerk_v * delta
	_twist_v += (-_twist * 200.0 - _twist_v * 10.0) * delta
	_twist += _twist_v * delta
	if not _dropped:
		var k := smoothstep(GRAB - 0.15, GRAB + 0.35, t)
		var g := _grip()
		var back := Vector3(_start.x, _floor + CHEST, _start.z) - _toward * 0.35 * smoothstep(0.1, 0.6, t)   # you reel back from it
		var shiver := Vector3(sin(t * 31.0), sin(t * 37.0 + 1.0), sin(t * 29.0 + 2.0)) * 0.012 * k
		_doll.global_position = back.lerp(g[0], k) + _jerk + shiver
		_doll.quaternion = _stand.slerp(g[1], k) * Quaternion(Vector3.UP, _twist) * Quaternion(Vector3.RIGHT, _twist * 0.5)
	elif not _landed:
		_vel.y -= 14.0 * delta
		var next := _doll.global_position + _vel * delta
		var wall := _ray(_doll.global_position, next + _vel.normalized() * 0.2)
		if not wall.is_empty() and absf((wall["normal"] as Vector3).y) < 0.5:
			_vel.x = 0.0
			_vel.z = 0.0
			next = Vector3(_doll.global_position.x, next.y, _doll.global_position.z)
		_floor = _ground(_doll.global_position + Vector3.UP * 0.3, _floor)
		if next.y <= _floor + 0.16:
			next.y = _floor + 0.16
			_landed = true
			Sfx.play_at("thump", next, 0.0, 0.8, 40.0)
			_shake = maxf(_shake, 0.35)
			if _blood:
				Mats.gore(game, next + Vector3.UP * 0.1, _vel.normalized(), 1.2)
		_doll.global_position = next
	if _dropped:   # it ends up flat on its back
		var y := -_toward
		var flat := Basis(y.cross(Vector3.DOWN).normalized(), y, Vector3.DOWN).orthonormalized().get_rotation_quaternion()
		_doll.quaternion = _doll.quaternion.slerp(flat, 1.0 - exp(-9.0 * delta))
	var v := (_doll.global_position - _pos_prev) / maxf(delta, 0.001)
	_acc = _acc.lerp((v - _vel_seen) / maxf(delta, 0.001), 0.35).limit_length(90.0)
	_vel_seen = v
	_pos_prev = _doll.global_position


var _vel_seen := Vector3.ZERO


## Arms, legs and head hang from the body like weights on strings. For as long as you're alive they kick.
func _move_limbs(real: float) -> void:
	var delta := minf(real, 0.045)
	var alive := 1.0 - smoothstep(HITS[1], HITS[2], t)
	var pull := (Vector3.DOWN * 9.8 - _acc * 0.45).normalized()
	for i in range(_limbs.size()):
		var l: Dictionary = _limbs[i]
		if not l["on"]:
			continue
		var n: Node3D = l["node"]
		var is_head: bool = i == 4
		var rest: Vector3 = _doll.global_basis * (l["rest"] as Vector3)
		var kick := Vector3(sin(t * 13.0 + i * 2.1), sin(t * 11.0 + i * 1.3) * 0.7, sin(t * 12.0 + i * 3.7))
		var want: Vector3
		if is_head:   # the neck holds it up until you go limp
			want = rest * (0.35 + 2.2 * alive) + pull * 0.8 * (1.0 - alive) + kick * 0.35 * alive
		else:
			want = pull * (1.0 - 0.55 * alive) + rest * 0.35 + kick * 0.95 * alive * smoothstep(0.15, 0.5, t)
			if i % 2 == 0 and alive > 0.0:   # hands up in front of your face, then pushing at it
				want += (_toward * 0.9 + Vector3.UP * 0.35) * alive * smoothstep(0.05, 0.4, t)
		want = want.normalized()
		var vel: Vector3 = l["vel"]
		var dir: Vector3 = l["dir"]
		vel += ((want - dir) * 90.0 - vel * 9.0) * delta
		dir = (dir + vel * delta).normalized()
		# never through the ground
		var room := clampf((n.global_position.y - _floor - 0.07) / float(l["len"]), 0.0, 1.0)
		if -dir.y > room:
			var out := Vector3(dir.x, 0, dir.z) + Vector3(rest.x, 0, rest.z) * 0.4
			out = out.normalized() if out.length() > 0.02 else _toward.cross(Vector3.UP)
			dir = out * sqrt(maxf(0.0, 1.0 - room * room)) + Vector3.DOWN * room
			vel.y = maxf(vel.y, 0.0)
		l["vel"] = vel
		l["dir"] = dir
		var local := (_doll.global_basis.orthonormalized().inverse() * dir).normalized()
		var from: Vector3 = l["rest"]
		if is_head and local.angle_to(from) > 1.1:   # (a neck only bends so far)
			local = from.slerp(local, 1.1 / local.angle_to(from))
		n.quaternion = Quaternion(from, local) if from.dot(local) > -0.999 else Quaternion(Vector3.RIGHT, PI)


## One wrench or bite.
func _hit(i: int) -> void:
	var side := _toward.cross(Vector3.UP) * (1.0 if i % 2 == 0 else -1.0)
	var chest := _doll.global_position
	_jerk_v += (side * 3.2 + Vector3.UP * (1.6 if _style != "maul" else 0.9) + _toward * _rng.randf_range(-1.5, 1.5)) * (0.7 if not full else 1.0)
	_twist_v += (5.5 if i % 2 == 0 else -6.5)
	_shake = 0.75 if i == HITS.size() - 1 else 0.5
	Sfx.play_at("crunch", chest, 4.0, _rng.randf_range(0.85, 1.1), 45.0)
	if i == 0 and mine:
		Sfx.play("hurt", 0.0, 0.8)
	Mats.gore(game, chest, (side + Vector3.UP * 0.6).normalized(), 1.3)
	Mats.blood(game, chest + _toward * 0.1)
	if _blood and mine:
		for k in range(2 + i * 2):
			_spots.append([Vector2(_rng.randf(), _rng.randf()), _rng.randf_range(0.008, 0.035 + 0.012 * i), t])
	if full and _blood and i >= 1:
		_tear([1, 2, 4][i - 1] if _rng.randf() < 0.5 else [0, 3, 1][i - 1], side)


## Something comes off (`i`: which of _limbs).
func _tear(i: int, side: Vector3) -> void:
	var l: Dictionary = _limbs[i]
	if not l["on"]:
		return
	l["on"] = false
	torn += 1
	var n: Node3D = l["node"]
	var at := n.global_position
	var middle := at + (l["dir"] as Vector3) * float(l["len"]) * 0.5
	var holder := Node3D.new()   # it tumbles about its own middle
	add_child(holder)
	holder.global_position = middle
	n.reparent(holder, true)
	var red := Mats.solid(Color(0.3, 0.01, 0.01), 0.25)
	var bone := Mats.solid(Color(0.85, 0.8, 0.7), 0.5)
	var up: Vector3 = l["rest"]
	Mats.ball(n, 0.07, up * 0.03, red, Vector3(1, 0.7, 1), 10)
	Mats.cyl(n, 0.016, 0.02, 0.08, -up * 0.04, bone)
	var stump: Vector3 = _doll.global_transform.affine_inverse() * at
	Mats.ball(_doll, 0.085, stump, red, Vector3(1, 0.8, 1), 10)
	_spurt(_doll, stump, side)
	_spurt(n, Vector3.ZERO, -side)
	Sfx.play_at("rip", at, 4.0, _rng.randf_range(0.9, 1.1), 45.0)
	_bits.append({"node": holder, "vel": side * _rng.randf_range(2.0, 3.4) + Vector3.UP * _rng.randf_range(2.6, 4.0) - _toward * _rng.randf_range(0.0, 1.5),
		"spin": Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-6, 6), _rng.randf_range(-9, 9)), "r": 0.08, "rest": false, "blood": 0.05})


func _spurt(on: Node3D, at: Vector3, dir: Vector3) -> void:
	var e := CPUParticles3D.new()
	e.amount = 46
	e.lifetime = 0.6
	e.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.055, 0.055)
	q.material = Mats.particle_mat(false)
	e.mesh = q
	e.direction = dir
	e.spread = 22.0
	e.initial_velocity_min = 1.2
	e.initial_velocity_max = 3.6
	e.gravity = Vector3(0, -9.8, 0)
	e.scale_amount_min = 0.5
	e.scale_amount_max = 1.5
	e.color = Color(0.32, 0.01, 0.01)
	on.add_child(e)
	e.position = at
	var tw := e.create_tween()
	tw.tween_interval(1.3)
	tw.tween_callback(func() -> void: e.emitting = false)


func _let_go() -> void:
	_dropped = true
	_vel = -_toward * 1.6 + Vector3.UP * (1.4 if _style != "maul" else 0.2)


func _move_bits(delta: float) -> void:
	for b: Dictionary in _bits:
		if b["rest"]:
			continue
		var n: Node3D = b["node"]
		var vel: Vector3 = b["vel"]
		vel.y -= 11.0 * delta
		var to := n.global_position + vel * delta
		var hit := _ray(n.global_position, to + vel.normalized() * float(b["r"]))
		if not hit.is_empty():
			var nrm: Vector3 = hit["normal"]
			to = hit["position"] + nrm * float(b["r"])
			vel = vel.bounce(nrm) * 0.32
			b["spin"] = (b["spin"] as Vector3) * 0.4
			if float(b["blood"]) > 0.0:
				Mats.drip(game, to, Color(0.22, 0.008, 0.008, 0.92))
			if vel.length() < 0.9 and nrm.y > 0.4:
				b["rest"] = true
		var spin: Vector3 = b["spin"]
		if spin.length() > 0.01:
			n.global_basis = Basis(spin.normalized(), spin.length() * delta) * n.global_basis
		n.global_position = to
		b["vel"] = vel
		if float(b["blood"]) > 0.0:
			b["blood"] = float(b["blood"]) + delta
			if float(b["blood"]) > 0.2:
				b["blood"] = 0.01
				Mats.drip(game, to, Color(0.22, 0.008, 0.008, 0.92))


# ------------------------------------------------------------ the camera
func _move_camera(delta: float) -> void:
	_shake = maxf(_shake - delta * 1.6, 0.0)
	var rattle := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake * 0.07
	var face := _middle() + Vector3.UP * 0.3
	if _beast_ok():
		face = beast.global_position + Vector3.UP * float(beast.cfg["height"]) * 0.82
	if t < POV:
		# through your own eyes: it comes at you
		var k := smoothstep(0.0, 0.22, t)
		var eye := _cam_from.origin - _toward * 0.3 * smoothstep(0.15, POV, t)
		var want := _facing(eye, face)
		_cam.global_transform = Transform3D(Basis(_cam_from.basis.get_rotation_quaternion().slerp(want, k)), eye + rattle)
		_cam.fov = lerpf(75.0, 62.0, smoothstep(0.2, POV, t))
		_shake = maxf(_shake, 0.35 * k)
		return
	var first := not _doll.visible
	if first:   # cut to outside
		_doll.visible = true
		_shake = 0.6
	var u := t - POV
	var mid := _middle()
	var aim := mid.lerp(_doll.global_position, 0.45)
	if t > DROP and _beast_ok():   # at the end: low by the body, looking up at it
		aim = aim.lerp((_doll.global_position + face) * 0.5, smoothstep(DROP, DROP + 0.6, t))
	_look = aim if first else _look.lerp(aim, 1.0 - exp(-6.0 * delta))
	var low := smoothstep(DROP - 0.2, LEN, t)
	var off := _cam_offset(_cam_side + u * 0.09 * signf(_cam_side)) * (1.0 - 0.07 * u) + Vector3.DOWN * 0.75 * low
	var at := mid + off
	at = mid + (at - mid) * maxf(0.3, _clear(mid, at) - 0.06)
	at.y = maxf(at.y, _ground(at + Vector3.UP * 1.2, at.y - 0.4) + 0.3)
	_cam.global_position = (at if first else _cam.global_position.lerp(at, 1.0 - exp(-7.0 * delta)))
	_cam.global_basis = Basis(_facing(_cam.global_position, _look))
	_cam.global_position += rattle
	_cam.fov = 58.0


func _facing(from: Vector3, to: Vector3) -> Quaternion:
	var d := to - from
	if d.length() < 0.05 or absf(d.normalized().y) > 0.98:
		return _cam.global_basis.get_rotation_quaternion()
	return Basis.looking_at(d, Vector3.UP).get_rotation_quaternion()


func _overlay(_delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var bar := size.y * 0.095 * smoothstep(POV - 0.1, POV + 0.35, t)
	(_bars[0] as ColorRect).offset_bottom = bar
	(_bars[1] as ColorRect).offset_top = -bar
	_hint.modulate.a = 0.65 * smoothstep(SKIP_AFTER, SKIP_AFTER + 0.4, t)
	_fade.color.a = clampf(_leaving / 0.33, 0.0, 1.0) if _leaving >= 0.0 else 0.0
	if not _spots.is_empty():
		_lens.queue_redraw()


## Blood on the lens: a few dark drops that slowly run.
func _draw_lens() -> void:
	var size := _lens.size
	for i in range(_spots.size()):
		var s: Array = _spots[i]
		var age: float = t - float(s[2])
		var r: float = float(s[1]) * size.y * smoothstep(-0.02, 0.05, age)
		var at: Vector2 = (s[0] as Vector2) * size
		var run := minf(age * 0.02, 0.05) * size.y * (1.0 if i % 3 == 0 else 0.2)
		var c := Color(0.23, 0.005, 0.005, 0.72)
		_lens.draw_circle(at, r, c)
		for k in range(4):   # not a perfect circle
			var a := float(i * 7 + k * 5)
			_lens.draw_circle(at + Vector2(cos(a), sin(a)) * r * 0.8, r * (0.35 + 0.2 * sin(a * 3.0)), c)
		if run > 1.0:
			_lens.draw_line(at, at + Vector2(0, r + run), c, maxf(2.0, r * 0.35))
			_lens.draw_circle(at + Vector2(0, r + run), maxf(1.5, r * 0.25), c)


# ------------------------------------------------------------ the end
func _close() -> void:
	if ended:
		return
	ended = true
	set_process(false)
	if is_instance_valid(victim):
		victim.body_root.visible = true
		if victim.name_tag:
			victim.name_tag.visible = true
		victim.in_scene = false
	if mine:
		game.hud.root.visible = true
		if is_instance_valid(victim):
			victim.camera.current = true
			victim.scene_over(full)
		# fade back in, wherever you are now
		var tw := create_tween()
		tw.tween_interval(0.25 if full else 0.05)
		tw.tween_property(_fade, "color:a", 0.0, 0.9 if full else 0.3)
		tw.tween_callback(queue_free)
		for b: ColorRect in _bars:
			b.visible = false
		_hint.visible = false
		_lens.visible = false
	over.emit()
	if not mine:   # (friends see what's left of you for a moment longer)
		get_tree().create_timer(3.0 if full else 0.01).timeout.connect(queue_free)
	else:
		_doll.visible = false


func _exit_tree() -> void:   # the game closed or the valley changed half-way through
	if not ended and is_instance_valid(victim):
		ended = true
		victim.in_scene = false
		victim.body_root.visible = true
		if mine and is_instance_valid(game) and is_instance_valid(game.hud) and game.hud.root:
			game.hud.root.visible = true
