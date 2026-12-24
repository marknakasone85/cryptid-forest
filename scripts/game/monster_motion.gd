extends RefCounted
## How the monsters stand, walk, look at you and kill (Creature makes one for each body; creature.gd says what
## it's doing, this poses the rig). Everything here is only for show and worked out on each computer from what
## the network already sends (position, state, pose), so it can't change a fight and needs nothing extra sent.
## Feet are planted: each step's foot stays where it landed and the hip and knee are bent to reach it.
## Used through preload (a new class_name isn't known to exported or headless runs without an import).

## How each kind carries itself. lean: how far it bends forward at the hips; drop: how far it sinks into bent
## knees (m); elbow: bent arms; splay: arms held out from its sides; limp: drags its right leg; twitch: sudden
## jerks; neck: how far round it can turn its head to follow you (radians); snap: turns its head in jerks,
## like a bird; reach: how long its steps are; tilt: holds its head on one side.
const STYLE := {
	"bigfoot": {"lean": 0.3, "drop": 0.13, "elbow": 0.5, "splay": 0.2, "neck": 1.1, "limp": 0.12, "twitch": 0.15, "reach": 1.0},
	"wendigo": {"lean": 0.36, "drop": 0.2, "elbow": 0.95, "splay": 0.12, "neck": 1.5, "limp": 0.35, "twitch": 1.0, "snap": true, "reach": 0.85, "tilt": 0.16},
	"hidebehind": {"lean": 0.16, "drop": 0.08, "elbow": 0.5, "splay": 0.05, "neck": 2.3, "limp": 0.0, "twitch": 0.7, "snap": true, "reach": 0.7, "tilt": 0.2},
	"grafton": {"lean": 0.24, "drop": 0.16, "elbow": 0.4, "splay": 0.18, "neck": 0.0, "limp": 0.3, "twitch": 0.35, "reach": 0.8},
	"grey": {"lean": 0.1, "drop": 0.03, "elbow": 0.55, "splay": 0.08, "neck": 1.2, "limp": 0.0, "twitch": 0.5, "snap": true, "reach": 0.8, "tilt": 0.18},
	"dwarf": {"lean": 0.2, "drop": 0.03, "elbow": 0.7, "splay": 0.2, "neck": 1.1, "limp": 0.4, "twitch": 0.4, "reach": 0.8},
	"witch_crone": {"lean": 0.1, "drop": 0.03, "elbow": 0.75, "splay": 0.06, "neck": 1.7, "limp": 0.45, "twitch": 0.6, "snap": true, "reach": 0.6, "tilt": 0.28},
	"sheepsquatch": {"lean": 0.2, "drop": 0.12, "elbow": 0.55, "splay": 0.24, "neck": 1.0, "limp": 0.1, "twitch": 0.25, "reach": 0.9},
	"mothman": {"lean": 0.0, "drop": 0.1, "elbow": 0.8, "splay": 0.1, "neck": 2.4, "limp": 0.0, "twitch": 0.8, "snap": true, "reach": 0.7, "tilt": 0.12},
	"snallygaster": {"neck": 0.9, "twitch": 0.2, "tilt": 0.0},
	"bear": {"drop": 0.05, "neck": 0.9, "limp": 0.1, "twitch": 0.1, "reach": 0.95, "low": 0.12},
	"bobcat": {"drop": 0.03, "neck": 1.1, "limp": 0.0, "twitch": 0.25, "reach": 1.0, "low": 0.1},
	"bladenboro": {"drop": 0.05, "neck": 1.1, "limp": 0.0, "twitch": 0.3, "reach": 1.0, "low": 0.16},
	"tailypo": {"drop": 0.05, "neck": 1.3, "limp": 0.0, "twitch": 0.6, "snap": true, "reach": 0.9, "tilt": 0.14},
	"coyote": {"drop": 0.02, "neck": 1.0, "limp": 0.0, "twitch": 0.25, "reach": 1.0, "low": 0.12},
	"chupacabra": {"drop": 0.06, "neck": 1.2, "limp": 0.25, "twitch": 1.0, "snap": true, "reach": 0.95, "low": 0.14, "tilt": 0.1},
	"deer": {"drop": 0.0, "neck": 1.2, "limp": 0.0, "twitch": 0.2, "snap": true, "reach": 0.95},
	"witch": {"drop": 0.0, "neck": 1.5, "limp": 0.0, "twitch": 0.0, "reach": 0.9},   # (a doe that never takes her eyes off you)
}
## How each kills (Creature.finisher_style): see finisher().
const KILL := {"bear": "maul", "bobcat": "maul", "coyote": "maul", "chupacabra": "maul", "bladenboro": "maul",
	"bigfoot": "lift", "wendigo": "lift", "grafton": "lift", "sheepsquatch": "lift", "hidebehind": "lift",
	"mothman": "carry", "snallygaster": "carry"}
const KILL_LEN := 4.0
## Three have a way of their own (death_kinds.gd does the rest): how long it takes, and when they let go.
const OWN := {"witch_crone": [5.5, 4.2], "dwarf": [5.2, 3.9], "grey": [5.3, 4.0]}
const TEARS := [1.72, 2.18, 2.66]   # when it wrenches at its victim (the last with a bite)

var rig: Dictionary
var kind := ""
var type := ""
var root: Node3D
var body: Node3D
var head: Node3D
var jaw: Node3D
var torso: Node3D
var legs: Array
var shins: Array
var arms: Array
var fores: Array
var balls: Array
var lips: Array
var ok := false           # this body has a style (squirrels, fairies and people keep the simple walk)
var _st: Dictionary
var lean0 := 0.0
var drop0 := 0.0
var elbow0 := 0.0
var splay0 := 0.0
var neck := 1.0
var limp0 := 0.0
var twitch0 := 0.0
var reach := 1.0
var low0 := 0.0
var tilt0 := 0.0
var snap := false

# the rig's measurements
var _body_rest := Transform3D.IDENTITY
var _hip := Vector3.ZERO
var _head_at := Vector3.ZERO
var _at: PackedVector3Array = []      # where each leg joins
var _arm_at: PackedVector3Array = []
var _leg := PackedFloat32Array()      # per leg: thigh length, its rest angle, shin length, its rest angle
var _arm := PackedFloat32Array()      # the same for each arm (to the palm)
var _ball_rest: Array = []            # each eyeball's own Basis
var _foot := Vector2.ZERO             # scratch: a foot's (forward, up)

# what it's doing (set by the creature before update)
var chasing := false
var stalking := false
var wounds := 0
var tree_lean := 0.0       # leaning out from behind a tree: -1 to its right, 1 to its left (0: not)
var lean_add := 0.0
var head_add := 0.0
var paw := 0.0             # pawing the ground with one leg
var free_head := true      # false: something else is posing the head

# moving parts
var ph := 0.0
var fours := 0.0           # the wendigo dropping to all fours, 0..1
var gape := 0.0
var gentle := false        # a kill where nobody comes apart (a friend is up, or Blood is off): the witch only shakes you
var hit_t := 9.0           # seconds since it struck
var _pose_was := 0
var _run := 0.0
var _go := 0.0
var _lean := 0.0
var _drop := 0.0
var _tree := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _want_yaw := 0.0
var _want_pitch := 0.0
var _look_cd := 0.0
var _tw := 9.0
var _tw_next := 3.0
var _tw_amp := 0.0
var _tw_side := 1.0
var _breath := 0.0
var _lop := 1.0            # which leg it stands on
var _up := 0.0             # arms raised (attack, roar, cower), eased
var rng := RandomNumberGenerator.new()


func _init(r: Dictionary, t: String, seed_: int = 0) -> void:
	rig = r
	type = t
	kind = str(r["kind"])
	root = r["root"]
	body = r["body"]
	head = r["head"]
	jaw = r.get("jaw")
	legs = r["legs"]
	shins = r.get("shins", [])
	arms = r["arms"]
	fores = r.get("forearms", [])
	_body_rest = body.transform
	for l in legs:
		_at.append((l as Node3D).position)
	if not STYLE.has(t):
		return
	ok = true
	_st = STYLE[t]
	rng.seed = seed_ * 7919 + 13
	lean0 = _st.get("lean", 0.0)
	drop0 = _st.get("drop", 0.0)
	elbow0 = _st.get("elbow", 0.4)
	splay0 = _st.get("splay", 0.1)
	neck = _st.get("neck", 1.0)
	limp0 = _st.get("limp", 0.0)
	twitch0 = _st.get("twitch", 0.0)
	reach = _st.get("reach", 1.0)
	low0 = _st.get("low", 0.0)
	tilt0 = float(_st.get("tilt", 0.0)) * (1.0 if seed_ % 2 == 0 else -1.0)
	snap = _st.get("snap", false)
	balls = r.get("balls", [])
	lips = r.get("lips", [])
	_head_at = head.position
	for c in body.get_children():
		if c is MeshInstance3D and torso == null:
			torso = c
	for b in balls:
		_ball_rest.append((b as Node3D).basis)
	var base := body.position.y if kind != "quad" else 0.0
	for i in range(legs.size()):
		var l: Node3D = legs[i]
		_hip += l.position / legs.size()
		if i < shins.size():
			var mid := (shins[i] as Node3D).position
			_measure(_leg, mid, Vector3(0.0, -(base + l.position.y + mid.y), 0.045 * (base + l.position.y)))
	_hip.x = 0.0
	for i in range(arms.size()):
		_arm_at.append((arms[i] as Node3D).position)
		if i < fores.size():
			var f: Node3D = fores[i]
			var palm := 0.3
			for c in f.get_children():
				if c is MeshInstance3D:
					palm = maxf(palm, -(c as MeshInstance3D).get_aabb().position.y * 0.84)
			_measure(_arm, f.position, Vector3(0.0, -palm, 0.0))
	ph = rng.randf() * TAU
	_breath = rng.randf() * TAU
	_lop = rng.randf_range(0.6, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)
	_tw_next = rng.randf_range(1.0, 6.0)


func _measure(into: PackedFloat32Array, mid: Vector3, end: Vector3) -> void:
	into.append(Vector2(mid.y, mid.z).length())
	into.append(atan2(-mid.z, -mid.y))
	into.append(Vector2(end.y, end.z).length())
	into.append(atan2(-end.z, -end.y))


## Bends a leg (or an arm) so its end is at (`z` forward, `y` up) from its joint. `lean`: how far its parent is
## tipped forward. `bend` 1: a knee, pointing forward; -1: a hock or an elbow, pointing back.
func _reach(up: Node3D, lo: Node3D, m: PackedFloat32Array, i: int, z: float, y: float, lean: float, bend: float) -> void:
	var a := m[i * 4]
	var b := m[i * 4 + 2]
	var d := clampf(sqrt(z * z + y * y), absf(a - b) + 0.01, (a + b) * 0.9995)
	var at := atan2(-z, -y)
	var hip := acos(clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)) * bend
	var knee := (PI - acos(clampf((a * a + b * b - d * d) / (2.0 * a * b), -1.0, 1.0))) * bend
	var th := at - hip
	up.rotation.x = th - m[i * 4 + 1] - lean
	lo.rotation.x = (th + knee) - m[i * 4 + 3] - (th - m[i * 4 + 1])


## Where a foot is in its step `p` (0..1): on the ground sliding back under the body, then lifted forward.
func _step(p: float, duty: float, stride: float, lift: float) -> void:
	p = fposmod(p, 1.0)
	if p < duty:
		_foot.x = stride * (0.5 - p / duty)
		_foot.y = 0.0
	else:
		var u := (p - duty) / (1.0 - duty)
		_foot.x = stride * (u * u * (3.0 - 2.0 * u) - 0.5)
		_foot.y = lift * sin(PI * u)


## Once a frame. `speed`: how fast it's really moving (m/s). `pose`: Creature's pose. `look`: where its eyes
## should go (global), or Vector3.INF to look about.
func update(delta: float, t: float, speed: float, pose: int, look: Vector3) -> void:
	if not ok:
		return
	if pose == 1 and _pose_was != 1:
		hit_t = 0.0
		_tw_side = -_tw_side
	_pose_was = pose
	hit_t += delta
	var sc := maxf(root.scale.x, 0.01)
	speed /= sc
	var fast := 1.0 - exp(-10.0 * delta)
	var slow := 1.0 - exp(-4.0 * delta)
	_go = lerpf(_go, clampf(speed / 0.7, 0.0, 1.0), fast)
	_run = lerpf(_run, clampf((speed - 2.6) / 3.0, 0.0, 1.0), slow)
	_twitch(delta)
	_breath = wrapf(_breath + delta * (1.5 + 5.0 * _run + (1.2 if stalking else 0.0)), 0.0, TAU)
	var br := sin(_breath)
	if torso:
		torso.scale = Vector3(1.0 + br * 0.014, 1.0 + br * 0.004, 1.0 + br * (0.03 if kind != "quad" else 0.004))
	match kind:
		"biped":
			_two_legs(delta, t, speed, pose, br, slow)
		"quad":
			_four_legs(delta, speed, pose, br, slow)
		"moth":
			_base_pitch = -body.rotation.x * 0.7
			if type == "mothman":
				var air: bool = rig.get("air", false)
				_drop = lerpf(_drop, 0.0 if air else drop0 + (0.08 if stalking else 0.0), slow)
				body.position.y = _body_rest.origin.y - _drop
				if not air:
					_moth_ground(speed, br)
	if free_head and head and neck > 0.0:
		_look(delta, t, pose, look)
	_mouth(delta, t, pose)


## Takes up its own way of standing at once, so nobody sees it straight out of the mould for a frame.
func settle() -> void:
	update(1.0, 0.0, 0.0, 0, Vector3.INF)


## After a kill scene: everything back where it was built.
func reset() -> void:
	if body == null:
		return
	body.transform = _body_rest
	head.rotation = Vector3.ZERO
	if rig.has("tool"):
		(rig["tool"] as Node3D).rotation = Vector3.ZERO
	_stick(true)
	for i in range(legs.size()):
		(legs[i] as Node3D).position = _at[i]


func _twitch(delta: float) -> void:
	_tw += delta
	_tw_next -= delta * (2.0 if chasing or stalking else 1.0)
	if _tw_next <= 0.0 and twitch0 > 0.0:
		_tw_next = rng.randf_range(1.5, 9.0) / (0.3 + twitch0)
		_tw = 0.0
		_tw_side = 1.0 if rng.randf() < 0.5 else -1.0
		_tw_amp = twitch0 * rng.randf_range(0.4, 1.0)


## A shudder that dies away: -1..1.
func _jerk() -> float:
	return _tw_amp * exp(-_tw * 9.0) * sin(_tw * 46.0 + 0.8) if _tw < 0.6 else 0.0


# ------------------------------------------------------------------ on two legs
func _two_legs(delta: float, t: float, speed: float, pose: int, br: float, slow: float) -> void:
	var limp := clampf(limp0 + minf(wounds, 4) * 0.1, 0.0, 0.7)
	# on all fours when it comes for you
	var want4 := 1.0 if type == "wendigo" and chasing and speed > 2.5 and pose == 0 else 0.0
	fours = move_toward(fours, want4, delta * (2.6 if want4 > 0.0 else 3.4))
	var f4 := fours * fours * (3.0 - 2.0 * fours)
	# how far it's bent over
	var lean := lean0 + lean_add + _run * 0.16
	var drop := drop0 + _run * 0.05
	if stalking:
		lean += 0.12
		drop += 0.08
	var strike := 0.0
	var arm := 0.0         # shoulders: + swings the arms forward and up
	var spread := 0.0
	var bend := 0.0
	match pose:
		1:   # it winds up, then both arms come down on you
			var k := hit_t
			var wind := smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.26, 0.38, k))
			strike = smoothstep(0.26, 0.38, k) * (1.0 - smoothstep(0.5, 0.75, k))
			lean += -0.28 * wind + 0.32 * strike
			arm = 2.7 * wind + 1.05 * strike
			spread = 0.5 * wind + 0.15 * strike
			bend = 0.5 * wind - 0.2 * strike
		2:   # leaning in at a window
			lean = 0.45
			arm = 1.45
			spread = 0.35
		3:   # arms over its face
			lean = -0.12
			arm = 2.5
			bend = 0.9
		6:   # flung out over its head (a grey's flip)
			arm = 2.8
			spread = 0.35
		5:   # a roar: chest out, claws out wide
			lean = -0.18
			arm = 0.75
			spread = 0.95
			bend = 0.35
	_up = lerpf(_up, arm, 1.0 - exp(-22.0 * delta))
	_lean = lerpf(_lean, lean, 1.0 - exp(-(16.0 if pose == 1 else 5.0) * delta))
	_drop = lerpf(_drop, drop, slow)
	_tree = lerpf(_tree, tree_lean, 1.0 - exp(-3.5 * delta))
	var leg := _hip.y
	var duty := lerpf(0.62, 0.38, _run)
	var stride := leg * reach * lerpf(0.75, 1.15, _run)
	var cyc := stride / duty
	ph = wrapf(ph + speed * delta / cyc * TAU, 0.0, TAU)
	var ln := lerpf(_lean, 1.24, f4)
	var bob := (cos(ph * 2.0) * 0.022 * leg * (1.0 + _run) - limp * 0.045 * leg * maxf(0.0, sin(ph))) * _go
	var hy := leg - lerpf(_drop, leg * 0.36, f4) + bob + br * 0.004
	var hz := _hip.z + lerpf(-0.12 * ln * leg, -leg * 0.52, f4) + _tree * 0.0
	# standing: its weight on one leg, one shoulder down, never quite square to you; now and then it shifts
	var stand := (1.0 - _go) * (1.0 - f4)
	var lop := (_lop + sin(t * 0.23 + _lop * 9.0) * 0.45) * stand
	var roll := _tree * 0.3 + lop * 0.07 + (sin(ph) * (0.03 + limp * 0.07)) * _go + sin(t * 0.7) * 0.012
	hy -= absf(lop) * 0.025 * leg
	body.rotation = Vector3(ln, sin(ph) * 0.09 * _go * (1.0 - f4) + lop * 0.2, -roll)
	body.position = Vector3(0.0, hy, hz) - body.basis * _hip
	for i in range(legs.size()):
		var right := i == 0
		var l := limp if right else 0.0
		_step(ph / TAU + 0.5 * i + (0.0 if f4 < 0.01 else 0.12 * i * f4), duty - l * 0.12, stride * _go * (1.0 - l * 0.35), leg * lerpf(0.13, 0.28, _run) * _go * (1.0 - l * 0.7))
		var side := (-1.0 if right else 1.0) * (0.04 + 0.15 * lop) * leg   # standing, one foot is ahead of the other
		(legs[i] as Node3D).rotation.z = (-1.0 if right else 1.0) * 0.07 * stand + roll * 0.8
		var fz := _foot.x + side - hz * (1.0 - f4) * 0.35
		var fy := _foot.y - hy
		if right and paw > 0.01:
			fy += paw * leg * 0.16
			fz += (0.5 - paw) * leg * 0.5
		_reach(legs[i], shins[i], _leg, i, fz, fy, ln, 1.0)
	# arms: hanging and swinging, or front legs
	for i in range(arms.size()):
		var a: Node3D = arms[i]
		var s := -1.0 if i == 0 else 1.0
		var lead := 1.0 if s * _tw_side > 0.0 else 0.82
		var sw := sin(ph + PI * i) * (0.42 + 0.35 * _run) * _go
		var tree_arm := absf(_tree) if s * _tree < 0.0 else 0.0   # the hand on the trunk
		var ax := -ln * 0.92 - 0.1 - (0.12 if s > 0.0 else 0.0) - lop * s * 0.22 - sw - _up * lead - tree_arm * 1.0 + br * 0.015 + _jerk() * 0.12 * s
		var az := s * (splay0 + spread + 0.05 * br * splay0) + tree_arm * s * 0.25
		var ex := -(elbow0 + bend + (0.18 if s < 0.0 else 0.0) + maxf(lop * s, 0.0) * 0.35 + maxf(sw, 0.0) * 0.5 + tree_arm * 0.6) * (1.0 - strike * 0.6)
		if f4 > 0.01 and i < fores.size():
			var at := body.basis * _arm_at[i] + body.position
			_step(ph / TAU + 0.5 + 0.14 * i, duty, stride, leg * 0.22)
			_reach(a, fores[i], _arm, i, _foot.x + 0.06 + leg * 0.12, _foot.y - at.y, ln, -1.0)
			a.rotation.x = lerp_angle(ax, a.rotation.x, f4)
			az = lerpf(az, s * 0.1, f4)
			(fores[i] as Node3D).rotation.x = lerp_angle(ex, (fores[i] as Node3D).rotation.x, f4)
		else:
			a.rotation.x = ax
			if i < fores.size():
				(fores[i] as Node3D).rotation.x = ex
		a.rotation.z = az
	_base_pitch = -ln


var _base_pitch := 0.0     # how far the head has to tip back to look level


# ------------------------------------------------------------------ on four legs
func _four_legs(delta: float, speed: float, pose: int, br: float, slow: float) -> void:
	var limp := clampf(limp0 + minf(wounds, 4) * 0.1, 0.0, 0.7)
	var leg := _hip.y
	var low := low0 * leg if stalking or (chasing and _run < 0.3) else 0.0
	_drop = lerpf(_drop, drop0 + low, slow)
	var duty := lerpf(0.66, 0.36, _run)
	var stride := leg * reach * lerpf(0.8, 1.35, _run)
	ph = wrapf(ph + speed * delta / (stride / duty) * TAU, 0.0, TAU)
	var p := ph / TAU
	# it rocks as it gallops; it rears back and slams down when it strikes
	var pitch := sin(ph + 0.6) * 0.13 * _run * _go + low * 0.12
	var lunge := 0.0
	if pose == 1:
		var wind := smoothstep(0.0, 0.16, hit_t) * (1.0 - smoothstep(0.22, 0.34, hit_t))
		var strike := smoothstep(0.22, 0.34, hit_t) * (1.0 - smoothstep(0.42, 0.7, hit_t))
		pitch += -0.3 * wind + 0.12 * strike
		lunge = -0.1 * wind + 0.3 * strike
	elif pose == 3:
		pitch += 0.1
	elif pose == 5:
		pitch -= 0.12
	_lean = lerpf(_lean, pitch, 1.0 - exp(-18.0 * delta))
	var bob := (cos(ph * 2.0) * 0.012 + cos(ph) * 0.05 * _run - limp * 0.03 * maxf(0.0, sin(ph))) * leg * _go
	var hip := Vector3(0.0, leg, _hip.z)
	body.rotation = Vector3(_lean, 0.0, sin(ph) * 0.02 * _go + limp * 0.05 * sin(ph) * _go)
	body.position = hip + Vector3(0.0, bob - _drop + br * 0.003, lunge * leg) - body.basis * hip
	for i in range(legs.size()):
		var l: Node3D = legs[i]
		var front := i < 2
		var right := i % 2 == 0
		# a walk goes hind, fore, hind, fore; a run gathers both hind feet, then both fore
		var off := (0.25 if right else 0.75) if front else (0.0 if right else 0.5)
		off = lerpf(off, (0.42 if right else 0.55) if front else (0.0 if right else 0.1), _run)
		var bad := limp if front and right else 0.0
		_step(p + off, duty - bad * 0.15, stride * _go * (1.0 - bad * 0.3), leg * lerpf(0.16, 0.3, _run) * _go * (1.0 - bad * 0.5))
		l.position = body.transform * _at[i]
		var fy := _foot.y - l.position.y
		if front and pose == 1:
			fy += leg * 0.5 * smoothstep(0.0, 0.16, hit_t) * (1.0 - smoothstep(0.2, 0.32, hit_t))
		_reach(l, shins[i], _leg, i, _foot.x + _at[i].z - l.position.z, fy, 0.0, 1.0 if front else -1.0)
	_base_pitch = -_lean + 0.05


func _moth_ground(speed: float, br: float) -> void:
	# standing on the ground, hunched in its wings, with its knees bent the wrong way for a man
	ph = wrapf(ph + speed * 0.05, 0.0, TAU)
	for i in range(mini(legs.size(), shins.size())):
		var s := -1.0 if i == 0 else 1.0
		_step(ph / TAU + 0.5 * i, 0.6, 0.5 * _go, 0.12 * _go)
		_reach(legs[i], shins[i], _leg, i, _foot.x + s * _lop * 0.13 * (1.0 - _go), _foot.y - (body.position.y + _at[i].y), body.rotation.x, 1.0)
		(legs[i] as Node3D).rotation.z = s * 0.09
	for i in range(arms.size()):
		var s := -1.0 if i == 0 else 1.0
		(arms[i] as Node3D).rotation = Vector3(-0.25 + br * 0.02 + _jerk() * 0.2, 0.0, s * 0.12)
		if i < fores.size():
			(fores[i] as Node3D).rotation.x = -elbow0 - 0.1 * i
	_base_pitch = -body.rotation.x


# ------------------------------------------------------------------ its head, eyes and mouth
func _look(delta: float, t: float, pose: int, look: Vector3) -> void:
	var yaw := 0.0
	var pitch := 0.0
	var seen := look != Vector3.INF
	if seen:
		var to := body.global_transform.affine_inverse() * look - _head_at
		yaw = atan2(to.x, to.z)
		pitch = -atan2(to.y, Vector2(to.x, to.z).length())
	else:   # looking about, with its head low
		yaw = sin(t * 0.45 + _tw_amp) * 0.55 * neck * (1.0 - 0.7 * _run)
		pitch = _base_pitch + 0.12 + sin(t * 0.31) * 0.1
	if pose == 5:
		pitch = _base_pitch - 0.5
		yaw = sin(t * 31.0) * 0.07
	elif pose == 3:
		yaw = 0.9 * _tw_side
		pitch = _base_pitch + 0.5
	pitch += head_add
	var full := yaw
	yaw = clampf(yaw, -neck, neck)
	pitch = clampf(pitch, _base_pitch - 0.75, _base_pitch + 0.8)
	_look_cd -= delta
	if snap and pose == 0 and not chasing:   # it holds still, then its head is suddenly somewhere else
		if _look_cd <= 0.0:
			_look_cd = rng.randf_range(0.25, 1.1)
			_want_yaw = yaw
			_want_pitch = pitch
	else:
		_want_yaw = yaw
		_want_pitch = pitch
	var k := 1.0 - exp(-(20.0 if snap or pose == 1 else (9.0 if chasing else 4.5)) * delta)
	_yaw = lerpf(_yaw, _want_yaw, k)
	_pitch = lerpf(_pitch, _want_pitch, k)
	var j := _jerk()
	var tilt := tilt0 * (1.0 if stalking or pose == 2 else 0.35) + _tree * 0.25
	if pose == 2:
		tilt *= 2.2
	head.rotation = Vector3(_pitch + j * 0.12, _yaw + j * 0.3, tilt + j * 0.35)
	# the eyes go on to you when the head can't turn any further, and never quite settle
	var ey := clampf(full - _yaw, -0.45, 0.45) + sin(t * 9.0) * sin(t * 2.3) * 0.02
	var ex := clampf(pitch - _pitch, -0.3, 0.3)
	if balls.size() > 0:
		var turn := Basis.from_euler(Vector3(ex, ey, 0.0)) if seen else Basis.IDENTITY
		for i in range(balls.size()):
			(balls[i] as Node3D).basis = turn * (_ball_rest[i] as Basis)


func _mouth(delta: float, t: float, pose: int) -> void:
	if type == "snallygaster":
		return   # (cf2_creature.gd opens its beak)
	var want := 0.07 + 0.03 * sin(_breath)
	if stalking:
		want = 0.14 + 0.05 * sin(_breath)
	if chasing:
		want = 0.42 + 0.1 * sin(t * 7.0)
	match pose:
		1: want = 0.85 if hit_t < 0.36 else 0.12
		2: want = 0.35 + 0.08 * sin(_breath)
		3: want = 0.5
		5: want = 0.95 + 0.05 * sin(t * 37.0)
	gape = lerpf(gape, want, 1.0 - exp(-(24.0 if pose == 1 or pose == 5 else 7.0) * delta))
	set_gape(gape + absf(_jerk()) * 0.2)


## Opens its mouth: 0 shut, about 0.9 as wide as it goes.
func set_gape(k: float) -> void:
	if jaw:
		jaw.rotation.x = k * (0.62 if type == "witch_crone" else 0.78 if kind != "quad" else 0.7)
	for i in range(lips.size()):
		(lips[i] as Node3D).rotation.y = (-1.0 if i == 0 else 1.0) * k * 0.62


# ------------------------------------------------------------------ killing
static func style_of(t: String) -> String:
	return str(KILL.get(t, "quiet"))


static func _s(a: float, b: float, t: float) -> float:
	return smoothstep(a, b, t)


## A wrench at each of TEARS: it snaps over in a tenth of a second and swings back. -1..1.
static func _wrench(t: float) -> float:
	var v := 0.0
	for i in range(TEARS.size()):
		var d: float = t - float(TEARS[i])
		if d > 0.0 and d < 0.5:
			v += (1.0 if i % 2 == 0 else -1.0) * smoothstep(0.0, 0.07, d) * exp(-d * 5.0) * cos(d * 15.0)
	return v


## Poses the whole body for a kill, `t` seconds in (KILL_LEN long). Runs anywhere: it only moves the rig.
func finisher(t: float) -> void:
	t = clampf(t, 0.0, OWN[type][0] if OWN.has(type) else KILL_LEN)
	if torso:
		torso.scale = Vector3.ONE
	match type:
		"witch_crone":
			_kill_witch(t)
			return
		"dwarf":
			_kill_dwarf(t)
			return
		"grey":
			_kill_grey(t)
			return
	match style_of(type):
		"lift": _kill_lift(t)
		"maul": _kill_maul(t)
		"carry": _kill_carry(t)
		_: _kill_quiet(t)


func _kill_jaw(t: float) -> float:
	var g := 0.9 * _s(0.1, 0.5, t) * (1.0 - _s(0.65, 0.9, t)) + 0.3 * _s(0.8, 1.1, t) * (1.0 - _s(3.1, 3.25, t))
	for at: float in TEARS:   # it opens wide just before each wrench and shuts on it
		g += 0.6 * _s(at - 0.24, at - 0.06, t) * (1.0 - _s(at - 0.03, at + 0.04, t))
	return g + (1.0 + 0.05 * sin(t * 40.0)) * _s(3.22, 3.4, t) * (1.0 - _s(3.8, 4.0, t))


## Both legs planted, the hips at (hy up, hz forward) and the body bent by `ln`.
func _stand(hy: float, hz: float, ln: float, yaw: float, roll: float, apart: float) -> void:
	body.rotation = Vector3(ln, yaw, roll)
	body.position = Vector3(0.0, hy, hz) - body.basis * _hip
	for i in range(mini(legs.size(), shins.size())):
		_reach(legs[i], shins[i], _leg, i, (-apart if i == 0 else apart) - hz * 0.6, -hy, ln, 1.0)


func _kill_lift(t: float) -> void:
	var leg := _hip.y
	var grab := _s(0.05, 0.5, t)
	var up := _s(0.7, 1.35, t)
	var w := _wrench(t)
	var bite := _s(2.42, 2.62, t) * (1.0 - _s(3.0, 3.2, t))
	var go := _s(3.2, 3.32, t)       # lets go
	var roar := _s(3.3, 3.55, t)
	var shake := sin(t * 47.0) * 0.015 * up * (1.0 - go)
	var ln := lerpf(lean0, 0.55, grab * (1.0 - up)) + 0.02 * up + 0.16 * bite - 0.3 * roar - absf(w) * 0.1
	_stand(leg - drop0 - 0.1 * leg * grab * (1.0 - up) - 0.05 * absf(w), 0.35 * grab * (1.0 - 0.6 * up), ln, w * 0.3, w * 0.12, leg * 0.3)
	# where its hands are: out for you, up in front of its face, hauled this way and that, in to its teeth
	var face: float = body.position.y + _head_at.y * cos(ln)
	var chin: float = body.position.z + _head_at.y * sin(ln) + 0.3
	var hand := Vector2(0.9, 1.0).lerp(Vector2(1.2, 1.2), grab).lerp(Vector2(chin + 0.3, face - 0.36), up)   # (forward, up)
	hand += Vector2(-0.16, 0.05) * bite + Vector2(-0.05 * absf(w), -0.16 * absf(w) + shake)
	for i in range(arms.size()):
		var s := -1.0 if i == 0 else 1.0
		var a: Node3D = arms[i]
		var at := body.transform * _arm_at[i]
		if i < fores.size():
			_reach(a, fores[i], _arm, i, maxf(hand.x - at.z + w * s * 0.14, 0.3), hand.y - at.y - w * s * 0.1, ln, -1.0)
			(fores[i] as Node3D).rotation.x = lerp_angle((fores[i] as Node3D).rotation.x, -0.5, roar)
		a.rotation.x = lerp_angle(a.rotation.x, -ln - 0.75, roar)
		a.rotation.z = s * (lerpf(splay0 + 0.25 * grab, -0.12, _s(0.45, 0.72, t)) * (1.0 - go) + absf(w) * 0.22 + 0.9 * roar)
	if neck > 0.0:
		head.rotation = Vector3(-ln + 0.08 * up * (1.0 - go) + 0.3 * bite - 0.5 * roar + shake, w * 0.35 + sin(t * 33.0) * 0.05 * roar, w * 0.4 * (1.0 + bite))
	set_gape(_kill_jaw(t))
	if t < 3.2:
		_hold_at = _palms()
		_hold_at.origin.y = maxf(_hold_at.origin.y, 1.05 * (1.0 - up))   # (still on their own feet)


func _kill_maul(t: float) -> void:
	var leg := _hip.y
	var leap := sin(PI * _s(0.0, 0.62, t))
	var on := _s(0.42, 0.7, t)
	var w := _wrench(t)
	var roar := _s(3.25, 3.5, t)
	var down := on * (1.0 - roar)
	var fwd := leg * 0.95 * _s(0.0, 0.6, t)
	var pitch := -0.42 * sin(PI * _s(0.0, 0.5, t)) + 0.2 * down - 0.2 * roar - absf(w) * 0.12
	var hip := Vector3(0.0, leg, _hip.z)
	body.rotation = Vector3(pitch, w * 0.2 * down, w * 0.1 * down)
	body.position = hip + Vector3(0.0, leap * leg * 0.4 - 0.16 * leg * down, fwd - absf(w) * leg * 0.2) - body.basis * hip
	for i in range(mini(legs.size(), shins.size())):
		var l: Node3D = legs[i]
		var front := i < 2
		l.position = body.transform * _at[i]
		var fy := 0.0
		var fz := _at[i].z + fwd
		if front:   # its front feet on your chest
			fz += leg * (0.32 + (0.1 if i == 0 else -0.06))
			fy = leg * 0.3 * on + leap * leg * 0.5
			fz += w * leg * 0.12 * (1.0 if i == 0 else -1.0)
		else:
			fy = leap * leg * 0.3
			fz -= leap * leg * 0.3
		_reach(l, shins[i], _leg, i, fz - l.position.z, fy - l.position.y, 0.0, 1.0 if front else -1.0)
	# its head goes down to you; it shakes you by the throat
	var throat := down * (0.75 + 0.35 * _s(1.45, 1.7, t))
	head.rotation = Vector3(-pitch + throat - 0.55 * roar - absf(w) * 0.25, w * 0.75 + sin(t * 41.0) * 0.05 * (down * _s(1.6, 1.7, t) + roar), w * 0.45)
	set_gape(_kill_jaw(t))
	var ground := Vector3(0.0, 0.16, _at[0].z + fwd + leg * 0.42)
	var mouth := root.global_transform.affine_inverse() * _mouth_at()
	var hung := _s(1.6, 1.72, t) * (1.0 - _s(3.05, 3.2, t)) * 0.45   # hauled up by the jaws as it wrenches
	_hold_at = Transform3D(Basis(Vector3.BACK, w * 0.5) * Basis(Vector3.RIGHT, PI * 0.5 - 0.35 * hung), ground.lerp(mouth, hung * absf(w)) + Vector3(w * 0.12 * leg, 0.0, 0.0))


func _kill_carry(t: float) -> void:
	var tall := 3.4
	var rise := _s(0.55, 1.9, t)
	var fall := _s(3.55, 4.0, t)
	var w := _wrench(t)
	var beat := sin(t * 11.0)
	var y := tall * rise + (0.95 * _s(0.0, 0.35, t) if arms.is_empty() else 0.0) - 1.2 * fall + beat * 0.12 * rise
	var base := _body_rest.origin.y
	var ln := lerpf(0.75, 0.28, _s(0.3, 1.0, t)) - 0.35 * _s(3.25, 3.5, t)
	body.rotation = Vector3(ln, w * 0.25, w * 0.15)
	body.position = Vector3(0.0, base + y - 0.2 * sin(PI * _s(0.0, 0.6, t)), 0.5 * _s(0.0, 0.5, t))
	var wings: Array = rig.get("sg_wings", rig.get("wings", []))
	for i in range(wings.size()):
		var s := -1.0 if i == 0 else 1.0
		(wings[i] as Node3D).rotation = Vector3(-ln * 0.6, s * 0.1, s * (0.25 + beat * 0.65))
		(wings[i] as Node3D).scale = Vector3.ONE
	var roar := _s(3.2, 3.4, t)
	var hold := _s(0.35, 0.6, t) * (1.0 - _s(3.15, 3.25, t))
	for i in range(mini(legs.size(), shins.size())):   # held in its feet
		(legs[i] as Node3D).rotation.x = -ln - 0.15 - 0.75 * hold + w * 0.2 * (1.0 if i == 0 else -1.0)
		(shins[i] as Node3D).rotation.x = 0.35 + 0.35 * hold
	for i in range(arms.size()):
		var s := -1.0 if i == 0 else 1.0
		(arms[i] as Node3D).rotation = Vector3(-ln - 0.95 * hold - 0.5 * roar + w * s * 0.25, 0.0, s * (0.1 + 0.8 * roar + absf(w) * 0.2))
		if i < fores.size():
			(fores[i] as Node3D).rotation.x = -0.5 - 0.35 * hold
	var peck := 0.0
	for at: float in TEARS:
		peck += _s(at - 0.12, at, t) * (1.0 - _s(at + 0.05, at + 0.3, t))
	head.rotation = Vector3(-ln + 0.35 * hold + 0.5 * peck - 0.4 * roar, w * 0.5, w * 0.4)
	set_gape(_kill_jaw(t))
	if type == "snallygaster" and jaw:
		jaw.rotation.x = _kill_jaw(t) * 0.7
	if t < 3.2:
		var at := Vector3.ZERO
		if arms.size() > 0:
			at = _palms().origin
		else:
			for i in range(legs.size()):
				var m := _leg[i * 4 + 2]
				at += root.global_transform.affine_inverse() * ((shins[i] as Node3D).global_transform * Vector3(0.0, -m * 0.8, m * 0.2)) / legs.size()
			at.y -= 0.35
		at.y = maxf(at.y, 1.05 * (1.0 - _s(0.7, 1.0, t)))
		_hold_at = Transform3D(Basis(Vector3.BACK, w * 0.5) * Basis(Vector3.RIGHT, 0.25 * w), at)


## Dead: whatever it was doing, it goes limp and straight, so it lies flat (killed at a run it used to freeze half
## sitting up; a wendigo on all fours, half in the ground).
func lie_down(delta: float) -> void:
	if body == null:
		return
	var k := 1.0 - exp(-7.0 * delta)
	fours = lerpf(fours, 0.0, k)
	body.transform = body.transform.interpolate_with(_body_rest, k)
	head.rotation = head.rotation.lerp(Vector3(0.0, 0.35, 0.12) if kind == "biped" else Vector3.ZERO, k)
	if kind != "biped":
		return
	for i in range(legs.size()):
		(legs[i] as Node3D).rotation = (legs[i] as Node3D).rotation.lerp(Vector3(0.05, 0.0, -0.1 if i == 0 else 0.14), k)
		if i < shins.size():
			(shins[i] as Node3D).rotation = (shins[i] as Node3D).rotation.lerp(Vector3(0.1 + 0.15 * i, 0.0, 0.0), k)
	for i in range(arms.size()):
		(arms[i] as Node3D).rotation = (arms[i] as Node3D).rotation.lerp(Vector3(0.1, 0.0, -0.7 if i == 0 else 0.5), k)
		if i < fores.size():
			(fores[i] as Node3D).rotation = (fores[i] as Node3D).rotation.lerp(Vector3(-0.3, 0.0, 0.0), k)


## The witch's walking stick: she needs both hands for this.
func _stick(on: bool) -> void:
	if type == "witch_crone":
		var st := root.find_child("Stick", true, false) as Node3D
		if st:
			st.visible = on


## A hand (0 left, 1 right) to `to` (its own space: x out to the side, y up, z forward).
func _hand_to(i: int, to: Vector3, ln: float) -> void:
	if i >= arms.size() or i >= fores.size():
		return
	var at := body.transform * _arm_at[i]
	var d := to - at
	_reach(arms[i], fores[i], _arm, i, d.z, d.y, ln, -1.0)
	(arms[i] as Node3D).rotation.z = atan2(d.x, maxf(Vector2(d.y, d.z).length(), 0.05))
	(arms[i] as Node3D).rotation.y = 0.0


## Where a hand is now, in the world.
func palm(i: int) -> Vector3:
	if i >= fores.size():
		return head.global_position
	return (fores[i] as Node3D).global_transform * Vector3(0.0, -_arm[i * 4 + 2], 0.0)


## The Hollow Witch: a green flask over her shoulder, thrown at 0.62 s; she watches it work on you; both hands
## go in at 2.1 and out through your back; at 3.0 she pulls them apart, and you with them; then she cackles.
func _kill_witch(t: float) -> void:
	_stick(false)
	var wind := _s(0.0, 0.42, t) * (1.0 - _s(0.48, 0.64, t))
	var fling := _s(0.5, 0.66, t) * (1.0 - _s(0.9, 1.3, t))
	var gloat := _s(1.0, 1.5, t) * (1.0 - _s(1.9, 2.08, t))
	var back := _s(1.72, 1.98, t) * (1.0 - _s(2.02, 2.12, t))     # drawing her hands back
	var into := _s(2.02, 2.14, t)
	var apart := _s(2.95, 3.35, t)
	var laugh := _s(4.0, 4.35, t)
	var strain := sin(t * 52.0) * 0.012 * _s(2.5, 2.9, t) * (1.0 - _s(3.2, 3.4, t))
	var ln := lean0 - 0.22 * wind + 0.3 * fling + 0.12 * gloat + 0.3 * into * (1.0 - apart) - 0.12 * back - 0.5 * laugh
	_stand(_hip.y - drop0 * 0.6, 0.1 * fling + 0.34 * into * (1.0 - 0.5 * laugh), ln, 0.35 * wind - 0.3 * fling, 0.0, 0.08 * _hip.y)
	for i in range(arms.size()):
		var s := -1.0 if i == 0 else 1.0
		var low := Vector3(s * 0.3, 0.92, 0.42)
		var to := low.lerp(Vector3(s * 0.26, 1.28 + 0.03 * sin(t * 7.0 + i), 0.55), gloat)
		if i == 1:   # the one that throws
			to = to.lerp(Vector3(0.24, 1.82, -0.05), wind).lerp(Vector3(0.05, 1.42, 0.85), fling)
		to = to.lerp(Vector3(s * 0.2, 1.3, 0.2), back)
		to = to.lerp(Vector3(s * 0.07, 1.36, 1.2) if not gentle else Vector3(s * 0.17, 1.42, 0.86), into)   # (gentle: by the shoulders)
		to = to.lerp(Vector3(s * 0.62, 1.42, 0.95) if not gentle else Vector3(s * 0.24, 1.44, 0.8), apart) + Vector3(strain, strain, 0.0)
		to = to.lerp(Vector3(s * 0.62, 1.95, 0.35), laugh)
		_hand_to(i, to, ln)
	var tip := 0.45 * gloat * sin(t * 2.6)
	head.rotation = Vector3(-ln + 0.1 * gloat - 0.55 * laugh + sin(t * 24.0) * 0.06 * laugh, 0.0, tip)
	set_gape(0.12 + 0.9 * _s(0.05, 0.4, t) * (1.0 - _s(0.7, 1.0, t)) + 0.35 * gloat + 1.0 * into * (1.0 - _s(2.5, 2.8, t)) + (0.8 + 0.25 * sin(t * 24.0)) * laugh)
	_hold_at = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.35, 1.02))


## The dwarf: he goes for your legs with his teeth (0.85 and 1.4), then it's the axe: up over his head and down on
## yours, three times (2.15, 2.8, 3.45), like a man driving a fence post.
const AXE := [2.15, 2.8, 3.45]


func _kill_dwarf(t: float) -> void:
	var bite := 0.0
	var tug := 0.0
	for k in range(2):
		var at: float = [0.85, 1.4][k]
		bite += _s(at - 0.24, at - 0.03, t) * (1.0 - _s(at + 0.16, at + 0.34, t))
		tug += (1.0 if k == 0 else -1.0) * _s(at + 0.0, at + 0.12, t) * (1.0 - _s(at + 0.2, at + 0.36, t))
	var up := 0.0
	var down := 0.0
	for at: float in AXE:
		up += _s(at - 0.42, at - 0.12, t) * (1.0 - _s(at - 0.1, at, t))
		down += _s(at - 0.09, at, t) * (1.0 - _s(at + 0.12, at + 0.3, t))
	var rest := _s(3.9, 4.3, t)       # leaning on it, looking down at what he's done
	var ln := 0.1 + 0.62 * bite - 0.3 * up + 0.5 * down + 0.12 * rest
	_stand(_hip.y - 0.1 * bite - 0.05 * down + 0.06 * up, 0.16 * bite + 0.1 * down, ln, 0.5 * tug, 0.2 * tug, 0.35 * _hip.y)
	for i in range(arms.size()):
		var s := -1.0 if i == 0 else 1.0
		var grab := Vector3(s * 0.12, 0.5, 0.62)      # holding on to your leg
		var hang := Vector3(s * 0.2, 0.5, 0.3)
		var to := hang.lerp(grab, bite)
		to = to.lerp(Vector3(s * 0.05 * (1.0 if i == 1 else 0.6), 1.42, -0.06), up)
		to = to.lerp(Vector3(s * 0.05, 0.72, 0.52), down)
		to = to.lerp(Vector3(s * 0.05, 0.62, 0.36), rest)
		_hand_to(i, to, ln)
	var tool: Node3D = rig.get("tool")
	if tool and fores.size() > 1:   # the haft: hanging, back over his head, then straight down on you
		var want := 0.35                                  # its pitch from level, up positive
		want = lerpf(want, 2.3, up)
		want = lerpf(want, -0.12, down)
		want = lerpf(want, -1.25, rest)
		var chain: float = body.rotation.x + (arms[1] as Node3D).rotation.x + (fores[1] as Node3D).rotation.x
		tool.rotation = Vector3(-want - chain, 0.0, 0.0)
	head.rotation = Vector3(-ln + 0.75 * bite - 0.25 * up + 0.45 * down + 0.5 * rest + sin(t * 46.0) * 0.07 * absf(tug), 0.6 * tug, 0.35 * tug)
	_hold_at = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.35, 0.72))


## The Grey: it never hurries. One hand comes up and you go up with it (0.5 to 1.7); you're brought down to it; one
## finger goes through you (2.2); you come apart round it (2.95) and hang there in pieces until it lowers its hand.
func _kill_grey(t: float) -> void:
	var up := _s(0.15, 0.75, t)
	var near := _s(1.6, 2.1, t)
	var poke := _s(2.02, 2.2, t)
	var spread := _s(2.85, 3.05, t)
	var drop := _s(3.92, 4.06, t)
	var hover := 0.42 * _s(0.9, 1.9, t) * (1.0 - _s(4.2, 4.8, t))
	var bob := sin(t * 1.9) * 0.02 * up
	_stand(_hip.y, 0.0, 0.0, 0.0, 0.0, 0.0)
	body.position.y += hover + bob
	for i in range(legs.size()):   # its feet hang
		(legs[i] as Node3D).rotation.x = 0.12 * up
		if i < shins.size():
			(shins[i] as Node3D).rotation.x = 0.25 * up
	var o := Vector3(0.0, hover + bob, 0.0)
	_hand_to(1, Vector3(0.12, 0.5, 0.08).lerp(Vector3(0.12, 1.08, 0.46), up).lerp(Vector3(0.03, 0.86, 0.5), near).lerp(Vector3(0.14, 0.45, 0.2), drop) + o, 0.0)
	_hand_to(0, Vector3(-0.12, 0.5, 0.08).lerp(Vector3(-0.3, 1.0, 0.34), spread).lerp(Vector3(-0.14, 0.45, 0.2), drop) + o, 0.0)
	head.rotation = Vector3(0.05 - 0.25 * up * (1.0 - near) + 0.12 * poke, 0.0, 0.38 * near * (1.0 - spread) - 0.2 * spread * (1.0 - drop))
	# you: up over its head, arms and legs dragged out wide, then down to where its hand is
	var h := lerpf(1.35, 2.15, _s(0.5, 1.6, t))
	h = lerpf(h, 0.92 + hover, near)
	_hold_at = Transform3D(Basis(Vector3.RIGHT, -0.35 * _s(0.7, 1.5, t) * (1.0 - near)), Vector3(0.0, maxf(h, 1.2), lerpf(1.05, 0.86, near)))


## Nothing you could call a wound. It comes close, tips its head over, and the rest is just wrong.
func _kill_quiet(t: float) -> void:
	var near := _s(0.0, 0.7, t)
	var wide := _s(1.5, 2.3, t) * (1.0 - _s(3.1, 3.5, t))
	var hand := _s(0.7, 1.5, t)
	var tall: float = maxf(float(rig.get("head_h", 1.4)), 0.5)
	var at := Vector3(0.0, 1.15 + 0.25 * wide, 0.75 + 0.15 * tall)
	if kind == "fly":   # lights going round and round you, faster and faster
		var a := t * (2.0 + t * 1.6)
		body.position = Vector3(sin(a) * 0.8, 0.4 + 0.5 * sin(t * 2.2), 0.9 - cos(a) * 0.8)
		for i in range(arms.size()):
			(arms[i] as Node3D).rotation.y = sin(t * 38.0) * 0.9 * (1.0 if i == 0 else -1.0)
		_hold_at = Transform3D(Basis(Vector3.UP, a * 0.4) * Basis(Vector3.RIGHT, -0.3 * wide), Vector3(0.0, 1.15 + 0.8 * _s(1.0, 3.0, t) * (1.0 - _s(3.3, 3.7, t)), 0.9))
		return
	if not ok or kind != "biped":
		head.rotation = Vector3(0.1, 0.0, 0.5 * hand - 0.9 * wide)
		_hold_at = Transform3D(Basis(Vector3.RIGHT, -0.4 * wide), at)
		return
	var ln := lean0 + 0.28 * near - 0.1 * wide
	_stand(_hip.y - drop0, 0.12 * near, ln, 0.0, 0.0, 0.08 * _hip.y)
	for i in range(arms.size()):
		var s := -1.0 if i == 0 else 1.0
		var k := hand if i == 0 or type == "grey" else 0.55 * wide   # one hand first, slowly, then the other
		(arms[i] as Node3D).rotation = Vector3(-ln - 0.2 - 1.35 * k, 0.0, s * (0.12 - 0.2 * k))
		if i < fores.size():
			(fores[i] as Node3D).rotation.x = -elbow0 * (1.0 - 0.7 * k) - (0.75 * k if type == "witch_crone" else 0.0)
	var tip := 0.55 * _s(0.5, 1.4, t) - 1.0 * _s(3.2, 3.4, t)
	head.rotation = Vector3(-ln + 0.05 + sin(t * 60.0) * 0.02 * wide, 0.0, tip)
	set_gape(0.1 + 1.45 * wide)   # its mouth opens, and goes on opening
	match type:
		"dwarf":   # straight down, into the ground
			at.y = lerpf(1.15, -0.9, _s(1.2, 3.1, t))
			_hold_at = Transform3D(Basis(Vector3.UP, sin(t * 9.0) * 0.15), at)
		"grey":   # up, with nothing holding you
			at.y = 1.15 + 1.1 * _s(0.9, 3.0, t) * (1.0 - _s(3.35, 3.75, t))
			_hold_at = Transform3D(Basis(Vector3.UP, sin(t) * 0.3) * Basis(Vector3.RIGHT, -1.1 * _s(1.0, 2.6, t)), at)
		_:   # off the ground by a hand's breadth, head back, emptied
			at.y -= 1.0 * _s(3.2, 3.65, t)
			_hold_at = Transform3D(Basis(Vector3.RIGHT, -0.45 * wide - 1.1 * _s(3.2, 3.65, t)) * Basis(Vector3.BACK, sin(t * 21.0) * 0.04 * wide), at)


var _hold_at := Transform3D.IDENTITY   # where the victim is, in the monster's own space


## Between its two hands, in the monster's own space.
func _palms() -> Transform3D:
	var inv := root.global_transform.affine_inverse()
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	for i in range(mini(arms.size(), fores.size())):
		var p := inv * ((fores[i] as Node3D).global_transform * Vector3(0.0, -_arm[i * 4 + 2], 0.0))
		if i == 0:
			a = p
		else:
			b = p
	var across := (b - a)
	return Transform3D(Basis(Vector3.BACK, atan2(across.y, maxf(across.x, 0.2)) * 0.8), (a + b) * 0.5)


func _mouth_at() -> Vector3:
	var j: Node3D = jaw if jaw else head
	return j.global_transform * Vector3(0.0, -0.02, 0.16 if kind == "quad" else 0.12)


## Where the victim's chest is held right now (global). Y points from their hips to their head, Z out of their
## chest (towards the monster). Dropped at 3.2 s, they fall and lie in front of it.
func hold(t: float) -> Transform3D:
	var h := _hold_at
	var how := style_of(type)
	var sc := maxf(root.scale.x, 0.01)
	if how == "lift" or how == "carry":
		var d := t - 3.2
		if d > 0.0:
			var y := h.origin.y - 4.9 * d * d
			var lies := clampf((h.origin.y - y) / maxf(h.origin.y - 0.18, 0.1), 0.0, 1.0)
			h.origin.y = maxf(y, 0.18 / sc)
			h.basis = h.basis.slerp(Basis(Vector3.RIGHT, PI * 0.5), lies)
	h.basis = h.basis * Basis(Vector3.UP, PI)   # facing it
	var g := root.global_transform.orthonormalized()
	return Transform3D(g.basis * h.basis.orthonormalized(), root.global_transform * h.origin)
