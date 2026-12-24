extends RefCounted
## The creatures' bodies (v0.8): sculpted parts (see sculpt.gd) with fur, real knees and elbows, hooves,
## paws and claws. Each builder returns the same "rig" dictionary the old shape-built models did, plus
## "shins" (and "forearms" for two-legged ones): the lower half of each leg or arm, bent by
## Models.animate_creature. Creatures face +Z and stand on y = 0.
## Shared by preload (see sculpt.gd for why there's no class_name).

const S := preload("res://scripts/game/sculpt.gd")


static func build(type: String, variant: int = 0) -> Dictionary:
	match type:
		"squirrel": return squirrel()
		"deer": return deer({}, variant % 2)
		"bobcat": return bobcat()
		"bladenboro": return bladenboro()
		"bear": return bear()
		"coyote": return canine(false)
		"chupacabra": return canine(true)
		"bigfoot": return bigfoot()
		"wendigo": return wendigo()
		"grey": return grey()
		"dwarf": return dwarf()
		"witch": return witch_deer()
		"witch_crone": return crone()
		"tailypo": return tailypo()
		"hidebehind": return hidebehind()
		"grafton": return grafton()
	return {}


# ------------------------------------------------------------------ helpers
## Vector3s from a flat list of numbers: [x, y, z, x, y, z, ...].
static func _v3(f: Array) -> Array:
	var out: Array = []
	for i in range(0, f.size(), 3):
		out.append(Vector3(f[i], f[i + 1], f[i + 2]))
	return out


## Vector2s from a flat list: [across, deep, across, deep, ...].
static func _v2(f: Array) -> Array:
	var out: Array = []
	for i in range(0, f.size(), 2):
		out.append(Vector2(f[i], f[i + 1]))
	return out


## A body along z from rows of [z, top of the back, bottom of the belly, half-width].
static func _rows(rows: Array) -> Array:
	var pts: Array = []
	var rr: Array = []
	for r: Array in rows:
		pts.append(Vector3(0.0, (float(r[1]) + float(r[2])) * 0.5, float(r[0])))
		rr.append(Vector2(float(r[3]), (float(r[1]) - float(r[2])) * 0.5))
	return [pts, rr]


static func furry(d: Dictionary) -> Dictionary:
	return {"skin": S.coat(d, false), "fur": S.coat(d, true)}


static func bare(m: Material) -> Dictionary:
	return {"skin": m, "fur": null}


## One sculpted part (with its fur, if the look has any).
static func _p(parent: Node, key: String, pts: Array, rads: Array, look: Dictionary, pos: Vector3 = Vector3.ZERO,
		rot: Vector3 = Vector3.ZERO, sides: int = 14, steps: int = 3) -> MeshInstance3D:
	var mi := S.part(parent, S.tube(key, pts, rads, sides, steps), look["skin"], pos, rot)
	if look["fur"] != null:
		S.fur(mi, look["fur"])
	return mi


## A part sculpted in clay (S.baked), with its fur if the look has any. `side` -1: mirrored for the right side.
static func _c(parent: Node, key: String, look: Dictionary, side: float = 1.0, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := S.part(parent, S.baked(key, side < 0.0), look["skin"], pos)
	if look["fur"] != null:
		S.fur(mi, look["fur"])
	return mi


## The look of a clay part: see S.baked_coat. `furred` false: bare skin only.
static func clay(d: Dictionary, furred: bool = true) -> Dictionary:
	return {"skin": S.baked_coat(d, false), "fur": S.baked_coat(d, true) if furred else null}


## A joint at `pos` under `parent`.
static func _joint(parent: Node3D, pos: Vector3, nm: String = "") -> Node3D:
	var j := Node3D.new()
	j.position = pos
	if nm != "":
		j.name = nm
	parent.add_child(j)
	return j


## Both arms or both legs in clay: `key`_u and `key`_l, at `at` (the left side's), the lower half on a joint `mid`
## down from it. Returns [pivots, joints], right side first.
static func _clay_limbs(body: Node3D, key: String, at: Vector3, mid: Vector3, look: Dictionary, lo_look: Dictionary = {}) -> Array:
	var up: Array = []
	var lo: Array = []
	for sx: float in [-1.0, 1.0]:
		var p := _joint(body, Vector3(at.x * sx, at.y, at.z))
		_c(p, key + "_u", look, sx)
		var j := _joint(p, Vector3(mid.x * sx, mid.y, mid.z))
		_c(j, key + "_l", look if lo_look.is_empty() else lo_look, sx)
		up.append(p)
		lo.append(j)
	return [up, lo]


## Wet eyeballs with pupils (see S.eye_material), `r` metres in radius, `turn` radians outward. Returns
## [their shared material, the eyes] so they can turn to look at you.
static func _eyeballs(head: Node3D, kind: String, iris: Color, white: Color, pos: Vector3, r: float, turn: float = 0.0,
		squash: Vector3 = Vector3.ONE) -> Array:
	var em := S.eye_material(kind, iris, white)
	var balls: Array = []
	for sx: float in ([-1.0, 1.0] if pos.x > 0.0 else [1.0]):
		var e := S.part(head, S.eye_mesh(), em, Vector3(pos.x * sx, pos.y, pos.z), Vector3(0, turn * sx, 0), squash * r)
		e.set_meta("spike", true)
		balls.append(e)
	return [em, balls]


## The invisible ball that decides head shots: it must sit where the head you see is.
static func _skull(head: Node3D, r: float, pos: Vector3, scl: Vector3) -> MeshInstance3D:
	var b := Mats.ball(head, r, pos, Mats.solid(Color.BLACK), scl)
	b.visible = false
	return b


## A leg or arm: a pivot at `at` (hip or shoulder) holding the upper part, and a joint (knee, hock,
## elbow) at the upper part's last point holding the lower part. Returns [pivot, joint].
static func _limb(parent: Node3D, key: String, at: Vector3, up_p: Array, up_r: Array, lo_p: Array, lo_r: Array,
		look: Dictionary, lo_look: Dictionary = {}, sides: int = 12) -> Array:
	var piv := Node3D.new()
	piv.position = at
	parent.add_child(piv)
	_p(piv, key + "_u", up_p, up_r, look, Vector3.ZERO, Vector3.ZERO, sides)
	var j := Node3D.new()
	j.position = up_p[up_p.size() - 1]
	piv.add_child(j)
	_p(j, key + "_l", lo_p, lo_r, look if lo_look.is_empty() else lo_look, Vector3.ZERO, Vector3.ZERO, sides)
	return [piv, j]


## A pair of eyes: wet, glossy balls whose glow (eye-shine in a flashlight, a monster's burning stare)
## the creature turns up and down through the returned material.
static func _eyes(head: Node3D, c: Color, energy: float, spread: float, pos: Vector3, r: float) -> StandardMaterial3D:
	var em := StandardMaterial3D.new()
	em.albedo_color = c
	em.roughness = 0.06
	em.metallic_specular = 0.9
	em.emission_enabled = true
	em.emission = c
	em.emission_energy_multiplier = energy
	for sx: float in [-1.0, 1.0]:
		Mats.ball(head, r, pos + Vector3(spread * sx, 0, 0), em, Vector3.ONE, 10)
	return em


## Something sticking out (ears, antlers, spines): leave it out of the head's hit ball.
static func _spike(mi: MeshInstance3D) -> MeshInstance3D:
	mi.set_meta("spike", true)
	return mi


static func _hoof(j: Node3D, at: Vector3, r: float, mat: Material) -> void:
	S.part(j, S.tube("hoof%.3f" % r, _v3([0, r * 0.9, -r * 0.4, 0, -r * 0.5, r * 0.5]), _v2([r * 0.85, r * 0.9, r, r * 1.15]), 8, 2), mat, at)


static func _claws(j: Node3D, at: Vector3, n: int, spread: float, length: float, mat: Material) -> void:
	for i in range(n):
		var x := (float(i) - (n - 1) * 0.5) * spread
		Mats.cyl(j, 0.0, length * 0.16, length, at + Vector3(x, 0, 0), mat, Vector3(PI * 0.5 + 0.35, 0, x * 2.0), 5)


static func _quad_rig(root: Node3D, body: Node3D, head: Node3D, legs: Array, eyes: Material, head_h: float) -> Dictionary:
	var pv: Array = []
	var sh: Array = []
	for l: Array in legs:
		pv.append(l[0])
		sh.append(l[1])
	return {"root": root, "body": body, "head": head, "legs": pv, "shins": sh, "arms": [], "eyes": eyes,
		"kind": "quad", "head_h": head_h}


# ------------------------------------------------------------------ four-legged
## White-tailed deer: deep chest, tucked belly, slender legs with the hind hock bent back, big ears,
## a white throat, belly and tail. Bucks (half of them) carry curved antlers with tines.
static func deer(coat: Dictionary = {}, buck: int = -1, human_eyes: bool = false) -> Dictionary:
	var root := Node3D.new()
	var look := furry(coat if not coat.is_empty() else {"base": Color(0.43, 0.31, 0.21), "back": Color(0.31, 0.23, 0.16),
		"belly": Color(0.86, 0.83, 0.77), "len": 0.012, "density": 520.0, "droop": 0.15})
	var hoofm := Mats.solid(Color(0.06, 0.05, 0.045), 0.5)
	var body := Node3D.new()
	root.add_child(body)
	var t := _rows([[-0.68, 1.10, 0.99, 0.05], [-0.60, 1.16, 0.87, 0.12], [-0.45, 1.18, 0.80, 0.165],
		[-0.25, 1.15, 0.83, 0.155], [-0.02, 1.14, 0.82, 0.165], [0.20, 1.16, 0.77, 0.175],
		[0.38, 1.21, 0.75, 0.16], [0.53, 1.18, 0.82, 0.12], [0.62, 1.10, 0.93, 0.07]])
	_p(body, "deer_torso", t[0], t[1], look, Vector3.ZERO, Vector3.ZERO, 18, 3)
	_p(body, "deer_neck", _v3([0, 1.04, 0.44, 0, 1.22, 0.56, 0, 1.40, 0.64, 0, 1.52, 0.68]),
		_v2([0.10, 0.15, 0.075, 0.10, 0.058, 0.075, 0.052, 0.062]), look)
	_p(body, "deer_tail", _v3([0, 1.10, -0.65, 0, 1.05, -0.73, 0, 0.97, -0.76]), _v2([0.045, 0.02, 0.05, 0.022, 0.025, 0.012]), look)
	var head := Node3D.new()
	head.position = Vector3(0, 1.55, 0.68)
	body.add_child(head)
	_p(head, "deer_head", _v3([0, 0.03, -0.07, 0, 0.04, 0.0, 0, 0.02, 0.09, 0, -0.02, 0.18, 0, -0.04, 0.25]),
		_v2([0.05, 0.055, 0.062, 0.065, 0.052, 0.055, 0.036, 0.042, 0.026, 0.03]), look)
	Mats.ball(head, 0.026, Vector3(0, -0.035, 0.262), Mats.solid(Color(0.04, 0.035, 0.035), 0.3), Vector3(1.1, 0.8, 0.8))
	for sx: float in [-1.0, 1.0]:
		_spike(_p(head, "deer_ear", _v3([0, 0, 0, 0, 0.07, 0, 0, 0.13, 0, 0, 0.165, 0]),
			_v2([0.018, 0.01, 0.036, 0.012, 0.03, 0.01, 0.006, 0.005]), look, Vector3(sx * 0.05, 0.07, -0.04), Vector3(-0.25, 0, -sx * 0.95), 8))
	var em: StandardMaterial3D
	if human_eyes:
		# a woman's eyes in a deer's head: white all round, a grey-blue iris, a faint shine of their own
		var white := Mats.solid(Color(0.92, 0.9, 0.86), 0.15)
		for sx: float in [-1.0, 1.0]:
			Mats.ball(head, 0.019, Vector3(sx * 0.056, 0.035, 0.07), white, Vector3(1.0, 0.8, 1.0), 10)
		em = _eyes(head, Color(0.35, 0.5, 0.6), 0.4, 0.06, Vector3(0, 0.036, 0.082), 0.009)
	else:
		em = _eyes(head, Color(0.04, 0.035, 0.03), 0.0, 0.056, Vector3(0, 0.035, 0.07), 0.017)
	if buck < 0:
		buck = 1 if randf() < 0.5 else 0
	if buck == 1:
		var bone := S.skin(Color(0.74, 0.69, 0.6), 0.6, 0.4)
		for sx: float in [-1.0, 1.0]:
			var k := "deer_antler%s" % ("L" if sx < 0 else "R")
			_spike(S.part(head, S.tube(k, _v3([0, 0, 0, sx * 0.06, 0.12, -0.04, sx * 0.13, 0.22, 0.0, sx * 0.16, 0.27, 0.1, sx * 0.13, 0.30, 0.19]),
				_v2([0.017, 0.017, 0.014, 0.014, 0.012, 0.012, 0.009, 0.009, 0.004, 0.004]), 7, 3), bone, Vector3(sx * 0.04, 0.08, -0.02)))
			for tn: Array in [[0.12, 0.2, 0.0, 0.13], [0.155, 0.27, 0.1, 0.12]]:
				_spike(S.part(head, S.tube(k + "t%.2f" % tn[0], _v3([sx * tn[0], tn[1], tn[2], sx * tn[0] * 0.95, tn[1] + tn[3], tn[2] + 0.02]),
					_v2([0.009, 0.009, 0.003, 0.003]), 6, 2), bone, Vector3(sx * 0.04, 0.08, -0.02)))
	var legs: Array = []
	for sx: float in [-1.0, 1.0]:
		var l := _limb(root, "deer_fl", Vector3(sx * 0.09, 1.0, 0.4), _v3([0, 0.06, 0.0, 0, -0.18, -0.03, 0, -0.33, -0.01, 0, -0.58, 0.0]),
			_v2([0.052, 0.09, 0.05, 0.075, 0.033, 0.043, 0.024, 0.03]), _v3([0, 0, 0, 0, -0.3, 0.0, 0, -0.36, 0.025]),
			_v2([0.025, 0.029, 0.017, 0.02, 0.019, 0.021]), look)
		_hoof(l[1], Vector3(0, -0.37, 0.03), 0.024, hoofm)
		legs.append(l)
	for sx: float in [-1.0, 1.0]:
		var l := _limb(root, "deer_hl", Vector3(sx * 0.085, 1.02, -0.45), _v3([0, 0.04, 0.02, 0, -0.1, 0.06, 0, -0.3, 0.08, 0, -0.46, -0.04, 0, -0.56, -0.1]),
			_v2([0.065, 0.11, 0.075, 0.125, 0.05, 0.08, 0.03, 0.05, 0.022, 0.035]), _v3([0, 0, 0, 0, -0.36, 0.04, 0, -0.41, 0.07]),
			_v2([0.022, 0.03, 0.017, 0.02, 0.019, 0.021]), look)
		_hoof(l[1], Vector3(0, -0.42, 0.075), 0.024, hoofm)
		legs.append(l)
	return _quad_rig(root, body, head, legs, em, 1.55)


## Bobcat: a compact cat with long hind legs, a spotted tawny coat, ear tufts and a stub of a tail.
static func bobcat() -> Dictionary:
	return _cat(furry({"base": Color(0.6, 0.47, 0.32), "back": Color(0.48, 0.36, 0.23), "belly": Color(0.88, 0.84, 0.76),
		"len": 0.02, "density": 420.0, "droop": 0.25, "spots": 0.5}), Color(0.9, 0.85, 0.3), 1.5, false)


## The Beast of Bladenboro (North Carolina, 1953-54): a sleek black cat about 1.5 m long, with a long tail and
## eyes that shine green-gold in a light. Down in the Deep Line its black coat vanishes in the dark and only its
## eyes show (they glow on their own).
static func bladenboro() -> Dictionary:
	var r := _cat(furry({"base": Color(0.05, 0.047, 0.05), "back": Color(0.028, 0.026, 0.03), "belly": Color(0.075, 0.07, 0.07),
		"len": 0.022, "density": 460.0, "droop": 0.3}), Color(0.72, 1.0, 0.35), 16.0, true, 0.032)
	(r["root"] as Node3D).scale = Vector3.ONE * 1.55
	return r


## A cat's body (the bobcat's, and the Beast's): `long_tail` for a big cat's tail instead of a bobcat's stub.
static func _cat(look: Dictionary, eye_c: Color, eye_e: float, long_tail: bool, eye_r: float = 0.017) -> Dictionary:
	var root := Node3D.new()
	var dark := Mats.solid(Color(0.06, 0.05, 0.045), 0.8)
	var body := Node3D.new()
	root.add_child(body)
	var t := _rows([[-0.36, 0.50, 0.41, 0.05], [-0.30, 0.55, 0.33, 0.1], [-0.18, 0.56, 0.31, 0.12], [0.0, 0.53, 0.33, 0.112],
		[0.16, 0.55, 0.31, 0.12], [0.27, 0.56, 0.33, 0.11], [0.34, 0.52, 0.39, 0.07]])
	_p(body, "cat_torso", t[0], t[1], look, Vector3.ZERO, Vector3.ZERO, 16)
	_p(body, "cat_neck", _v3([0, 0.48, 0.27, 0, 0.54, 0.35, 0, 0.58, 0.4]), _v2([0.08, 0.09, 0.07, 0.072, 0.06, 0.06]), look)
	if long_tail:
		_p(body, "bigcat_tail", _v3([0, 0.5, -0.34, 0, 0.46, -0.5, 0, 0.34, -0.66, 0, 0.24, -0.76, 0, 0.22, -0.86]),
			_v2([0.03, 0.03, 0.026, 0.026, 0.022, 0.022, 0.018, 0.018, 0.012, 0.012]), look)
	else:
		_p(body, "cat_tail", _v3([0, 0.52, -0.34, 0, 0.55, -0.41, 0, 0.55, -0.46]), _v2([0.03, 0.03, 0.026, 0.026, 0.02, 0.02]), look)
	var head := Node3D.new()
	head.position = Vector3(0, 0.58, 0.42)
	body.add_child(head)
	_p(head, "cat_head", _v3([0, 0.0, -0.06, 0, 0.01, 0.02, 0, -0.01, 0.08, 0, -0.02, 0.11]),
		_v2([0.07, 0.065, 0.088, 0.07, 0.06, 0.05, 0.034, 0.03]), look)
	for sx: float in [-1.0, 1.0]:
		_p(head, "cat_ruff", _v3([0, 0.02, 0, 0, -0.06, 0.02]), _v2([0.03, 0.04, 0.02, 0.03]), look, Vector3(sx * 0.07, -0.01, 0.0), Vector3(0, 0, sx * 0.3), 8)
		var ear := _spike(_p(head, "cat_ear", _v3([0, 0, 0, 0, 0.04, 0, 0, 0.075, 0]), _v2([0.026, 0.008, 0.018, 0.006, 0.004, 0.003]),
			look, Vector3(sx * 0.05, 0.06, -0.02), Vector3(-0.1, 0, -sx * 0.3), 8))
		_spike(Mats.cyl(ear, 0.0, 0.006, 0.05, Vector3(0, 0.095, 0), dark, Vector3.ZERO, 4))
	Mats.ball(head, 0.016, Vector3(0, -0.005, 0.118), Mats.solid(Color(0.3, 0.16, 0.14), 0.4))
	var em := _eyes(head, eye_c, eye_e, 0.036, Vector3(0, 0.02, 0.083), eye_r)
	var legs: Array = []
	for sx: float in [-1.0, 1.0]:
		var l := _limb(root, "cat_fl", Vector3(sx * 0.07, 0.45, 0.24), _v3([0, 0.04, 0, 0, -0.12, -0.02, 0, -0.24, 0.0]),
			_v2([0.045, 0.06, 0.035, 0.045, 0.025, 0.03]), _v3([0, 0, 0, 0, -0.17, 0.0, 0, -0.19, 0.03]),
			_v2([0.024, 0.028, 0.02, 0.024, 0.026, 0.03]), look)
		legs.append(l)
	for sx: float in [-1.0, 1.0]:
		var l := _limb(root, "cat_hl", Vector3(sx * 0.07, 0.47, -0.24), _v3([0, 0.03, 0.01, 0, -0.08, 0.05, 0, -0.18, 0.03, 0, -0.26, -0.06]),
			_v2([0.055, 0.08, 0.05, 0.07, 0.03, 0.04, 0.022, 0.028]), _v3([0, 0, 0, 0, -0.18, 0.03, 0, -0.2, 0.06]),
			_v2([0.02, 0.024, 0.019, 0.022, 0.025, 0.03]), look)
		legs.append(l)
	return _quad_rig(root, body, head, legs, em, 0.58)


## The Tailypo (an Appalachian tale): a low, dark varmint about the size of a big cat, with pointed ears,
## huge round yellow eyes and a long, thick, bushy tail longer than its body. The tail is its own node
## (rig "tail") so it can come off.
const TAILYPO_COAT := {"base": Color(0.2, 0.18, 0.17), "back": Color(0.13, 0.12, 0.11), "belly": Color(0.32, 0.29, 0.26),
	"len": 0.03, "density": 360.0, "droop": 0.4}


static func tailypo() -> Dictionary:
	var root := Node3D.new()
	var look := furry(TAILYPO_COAT)
	var dark := Mats.solid(Color(0.05, 0.045, 0.04), 0.7)
	var body := Node3D.new()
	root.add_child(body)
	var t := _rows([[-0.42, 0.42, 0.33, 0.05], [-0.36, 0.46, 0.27, 0.1], [-0.2, 0.47, 0.25, 0.12], [0.0, 0.45, 0.27, 0.11],
		[0.18, 0.46, 0.25, 0.115], [0.3, 0.47, 0.27, 0.1], [0.37, 0.44, 0.32, 0.06]])
	_p(body, "typo_torso", t[0], t[1], look, Vector3.ZERO, Vector3.ZERO, 16)
	_p(body, "typo_neck", _v3([0, 0.42, 0.3, 0, 0.47, 0.38, 0, 0.5, 0.43]), _v2([0.075, 0.08, 0.065, 0.068, 0.058, 0.06]), look)
	var head := Node3D.new()
	head.position = Vector3(0, 0.52, 0.46)
	body.add_child(head)
	_p(head, "typo_head", _v3([0, 0.0, -0.06, 0, 0.01, 0.01, 0, -0.01, 0.07, 0, -0.025, 0.12]),
		_v2([0.07, 0.065, 0.085, 0.072, 0.055, 0.048, 0.026, 0.024]), look)
	Mats.ball(head, 0.015, Vector3(0, -0.02, 0.13), Mats.solid(Color(0.08, 0.06, 0.06), 0.3))
	for sx: float in [-1.0, 1.0]:
		var ear := _spike(_p(head, "typo_ear", _v3([0, 0, 0, 0, 0.05, 0, 0, 0.11, 0]), _v2([0.035, 0.01, 0.025, 0.008, 0.004, 0.003]),
			look, Vector3(sx * 0.05, 0.05, -0.03), Vector3(-0.1, 0, -sx * 0.38), 8))
		_spike(Mats.cyl(ear, 0.0, 0.008, 0.05, Vector3(0, 0.13, 0), dark, Vector3.ZERO, 4))
	# big round eyes that shine yellow in the dark
	var em := _eyes(head, Color(1.0, 0.82, 0.2), 2.2, 0.05, Vector3(0, 0.025, 0.07), 0.024)
	var legs: Array = []
	for sx: float in [-1.0, 1.0]:
		legs.append(_limb(root, "typo_fl", Vector3(sx * 0.07, 0.37, 0.24), _v3([0, 0.04, 0, 0, -0.1, -0.02, 0, -0.19, 0.0]),
			_v2([0.04, 0.05, 0.03, 0.04, 0.022, 0.026]), _v3([0, 0, 0, 0, -0.14, 0.0, 0, -0.16, 0.03]),
			_v2([0.02, 0.024, 0.018, 0.02, 0.024, 0.028]), look))
	for sx: float in [-1.0, 1.0]:
		legs.append(_limb(root, "typo_hl", Vector3(sx * 0.07, 0.39, -0.28), _v3([0, 0.03, 0.01, 0, -0.07, 0.05, 0, -0.15, 0.03, 0, -0.22, -0.05]),
			_v2([0.05, 0.07, 0.045, 0.06, 0.028, 0.035, 0.02, 0.025]), _v3([0, 0, 0, 0, -0.14, 0.03, 0, -0.16, 0.06]),
			_v2([0.018, 0.022, 0.017, 0.02, 0.022, 0.026]), look))
	var rig := _quad_rig(root, body, head, legs, em, 0.52)
	var tail := Node3D.new()
	tail.position = Vector3(0, 0.44, -0.4)
	body.add_child(tail)
	tailypo_tail(tail)
	rig["tail"] = tail
	return rig


## The Tailypo's tail on its own (on the body, or lying on the ground once it's been shot off): it sweeps
## back and up in a long curve, thick and bushy, with a pale tip.
static func tailypo_tail(parent: Node3D) -> MeshInstance3D:
	var coat := TAILYPO_COAT.duplicate()
	coat["len"] = 0.07
	coat["density"] = 230.0
	coat["droop"] = 0.2
	coat["belly"] = Color(0.55, 0.52, 0.48)   # the underside and tip catch the light
	return _p(parent, "typo_tail", _v3([0, 0, 0, 0, 0.04, -0.18, 0, 0.14, -0.42, 0, 0.32, -0.62, 0, 0.55, -0.72, 0, 0.78, -0.7, 0, 0.94, -0.6]),
		_v2([0.055, 0.055, 0.08, 0.08, 0.095, 0.095, 0.09, 0.09, 0.08, 0.08, 0.062, 0.062, 0.024, 0.024]), furry(coat), Vector3.ZERO, Vector3.ZERO, 12, 3)


## Black bear: heavy, a hump over the shoulders, a big round head with a tan muzzle and round ears,
## thick legs on wide paws with claws. Long, glossy black fur.
static func bear() -> Dictionary:
	var root := Node3D.new()
	var look := furry({"base": Color(0.075, 0.065, 0.058), "back": Color(0.06, 0.052, 0.047), "belly": Color(0.1, 0.085, 0.072),
		"len": 0.06, "density": 210.0, "droop": 0.55, "rough": 0.72})
	var tan := furry({"base": Color(0.3, 0.23, 0.17), "back": Color(0.22, 0.17, 0.13), "len": 0.012, "density": 500.0, "droop": 0.1})
	var claw := Mats.solid(Color(0.1, 0.09, 0.08), 0.4)
	var body := Node3D.new()
	root.add_child(body)
	var t := _rows([[-0.85, 0.95, 0.72, 0.12], [-0.75, 1.04, 0.53, 0.3], [-0.5, 1.07, 0.46, 0.37], [-0.15, 1.06, 0.45, 0.39],
		[0.2, 1.1, 0.44, 0.4], [0.45, 1.17, 0.47, 0.37], [0.65, 1.09, 0.56, 0.29], [0.78, 1.0, 0.69, 0.17]])
	_p(body, "bear_torso", t[0], t[1], look, Vector3.ZERO, Vector3.ZERO, 18)
	_p(body, "bear_neck", _v3([0, 0.86, 0.6, 0, 0.91, 0.79, 0, 0.95, 0.92]), _v2([0.26, 0.26, 0.21, 0.21, 0.18, 0.18]), look)
	var head := Node3D.new()
	head.position = Vector3(0, 0.98, 0.98)
	body.add_child(head)
	_p(head, "bear_head", _v3([0, 0.02, -0.14, 0, 0.05, 0.0, 0, 0.03, 0.12, 0, -0.02, 0.2]),
		_v2([0.18, 0.17, 0.22, 0.2, 0.17, 0.15, 0.11, 0.1]), look)
	_p(head, "bear_muzzle", _v3([0, -0.02, 0.15, 0, -0.04, 0.27, 0, -0.05, 0.35]), _v2([0.09, 0.08, 0.065, 0.058, 0.048, 0.044]), tan)
	Mats.ball(head, 0.03, Vector3(0, -0.03, 0.385), Mats.solid(Color(0.03, 0.03, 0.03), 0.25), Vector3(1.3, 0.85, 0.8))
	for sx: float in [-1.0, 1.0]:
		_spike(_p(head, "bear_ear", _v3([0, 0, 0, 0, 0.05, 0, 0, 0.08, 0]), _v2([0.05, 0.022, 0.048, 0.02, 0.02, 0.01]),
			look, Vector3(sx * 0.15, 0.17, -0.05), Vector3(0, 0, -sx * 0.4), 8))
	var em := _eyes(head, Color(0.6, 0.35, 0.1), 0.8, 0.085, Vector3(0, 0.08, 0.15), 0.019)
	var legs: Array = []
	for sx: float in [-1.0, 1.0]:
		var l := _limb(root, "bear_fl", Vector3(sx * 0.24, 0.92, 0.52), _v3([0, 0.1, 0, 0, -0.15, -0.03, 0, -0.4, 0.0]),
			_v2([0.17, 0.22, 0.15, 0.17, 0.11, 0.12]), _v3([0, 0, 0, 0, -0.36, 0.02, 0, -0.43, 0.08]),
			_v2([0.11, 0.12, 0.1, 0.11, 0.11, 0.085]), look)
		_claws(l[1], Vector3(0, -0.47, 0.17), 4, 0.045, 0.07, claw)
		legs.append(l)
	for sx: float in [-1.0, 1.0]:
		var l := _limb(root, "bear_hl", Vector3(sx * 0.24, 0.92, -0.58), _v3([0, 0.1, 0, 0, -0.1, 0.06, 0, -0.38, 0.02]),
			_v2([0.2, 0.25, 0.18, 0.2, 0.12, 0.13]), _v3([0, 0, 0, 0, -0.38, -0.02, 0, -0.45, 0.08]),
			_v2([0.11, 0.12, 0.1, 0.1, 0.11, 0.085]), look)
		_claws(l[1], Vector3(0, -0.49, 0.17), 4, 0.045, 0.06, claw)
		legs.append(l)
	return _quad_rig(root, body, head, legs, em, 1.1)


## Grey squirrel: a small hunched body and a big bushy tail curled up over its back.
static func squirrel() -> Dictionary:
	var root := Node3D.new()
	var cd := {"base": Color(0.45, 0.36, 0.27), "back": Color(0.4, 0.32, 0.24), "belly": Color(0.82, 0.78, 0.7),
		"len": 0.01, "density": 900.0, "droop": 0.1}
	var look := furry(cd)
	var tail := cd.duplicate()
	tail["len"] = 0.045
	tail["density"] = 420.0
	tail["droop"] = 0.0
	var body := Node3D.new()
	root.add_child(body)
	var t := _rows([[-0.1, 0.13, 0.06, 0.03], [-0.06, 0.155, 0.045, 0.05], [0.02, 0.155, 0.055, 0.046], [0.08, 0.165, 0.085, 0.038], [0.11, 0.165, 0.115, 0.025]])
	_p(body, "sq_torso", t[0], t[1], look, Vector3.ZERO, Vector3.ZERO, 12)
	_p(body, "sq_tail", _v3([0, 0.1, -0.1, 0, 0.18, -0.16, 0, 0.29, -0.14, 0, 0.34, -0.08, 0, 0.33, -0.04]),
		_v2([0.012, 0.012, 0.012, 0.012, 0.011, 0.011, 0.009, 0.009, 0.005, 0.005]), furry(tail), Vector3.ZERO, Vector3.ZERO, 8)
	var head := Node3D.new()
	head.position = Vector3(0, 0.17, 0.12)
	body.add_child(head)
	_p(head, "sq_head", _v3([0, 0, -0.03, 0, 0.005, 0.01, 0, -0.005, 0.042]), _v2([0.032, 0.031, 0.035, 0.032, 0.017, 0.015]), look, Vector3.ZERO, Vector3.ZERO, 10)
	for sx: float in [-1.0, 1.0]:
		_spike(_p(head, "sq_ear", _v3([0, 0, 0, 0, 0.02, 0, 0, 0.032, 0]), _v2([0.01, 0.004, 0.008, 0.003, 0.002, 0.002]), look, Vector3(sx * 0.02, 0.025, -0.01), Vector3(0, 0, -sx * 0.3), 6))
	var em := _eyes(head, Color(0.03, 0.03, 0.03), 0.0, 0.026, Vector3(0, 0.012, 0.02), 0.008)
	var legs: Array = []
	for sx: float in [-1.0, 1.0]:
		legs.append(_limb(root, "sq_fl", Vector3(sx * 0.03, 0.09, 0.07), _v3([0, 0.02, 0, 0, -0.05, 0.01]), _v2([0.013, 0.015, 0.01, 0.011]),
			_v3([0, 0, 0, 0, -0.035, 0.015]), _v2([0.009, 0.009, 0.008, 0.008]), look, {}, 6))
	for sx: float in [-1.0, 1.0]:
		legs.append(_limb(root, "sq_hl", Vector3(sx * 0.035, 0.09, -0.06), _v3([0, 0.02, 0, 0, -0.03, 0.03, 0, -0.05, 0.0]), _v2([0.02, 0.026, 0.018, 0.022, 0.01, 0.01]),
			_v3([0, 0, 0, 0, -0.035, 0.025]), _v2([0.009, 0.009, 0.009, 0.008]), look, {}, 6))
	return _quad_rig(root, body, head, legs, em, 0.17)


## A dog-shaped body: the coyote (tawny fur, big ears, bushy tail), and the chupacabra built on it:
## gaunt and hairless with grey, wrinkled skin, a ridge of spines down its back, long fangs, a thin
## rat's tail and red eyes.
static func canine(chupa: bool) -> Dictionary:
	var root := Node3D.new()
	var key := "chupa" if chupa else "coy"
	var look: Dictionary
	if chupa:
		look = bare(S.skin(Color(0.3, 0.31, 0.33), 0.55, 1.2, 0.15))
	else:
		look = furry({"base": Color(0.5, 0.44, 0.37), "back": Color(0.32, 0.28, 0.23), "belly": Color(0.82, 0.79, 0.73),
			"len": 0.028, "density": 300.0, "droop": 0.35})
	var w := 0.82 if chupa else 1.0
	var body := Node3D.new()
	root.add_child(body)
	var t := _rows([[-0.42, 0.6, 0.51, 0.05 * w], [-0.36, 0.64, 0.43, 0.1 * w], [-0.22, 0.64, 0.43, 0.11 * w],
		[-0.05, 0.62, 0.47 if chupa else 0.45, 0.095 * w], [0.12, 0.64, 0.38, 0.115 * w], [0.28, 0.67, 0.37, 0.11 * w],
		[0.38, 0.64, 0.44, 0.08 * w], [0.43, 0.58, 0.5, 0.05 * w]])
	_p(body, key + "_torso", t[0], t[1], look, Vector3.ZERO, Vector3.ZERO, 16)
	_p(body, key + "_neck", _v3([0, 0.6, 0.33, 0, 0.68, 0.44, 0, 0.73, 0.5]), _v2([0.08 * w, 0.1, 0.065 * w, 0.07, 0.055, 0.06]), look)
	var head := Node3D.new()
	head.position = Vector3(0, 0.75, 0.52)
	body.add_child(head)
	var snout := 1.25 if chupa else 1.0
	_p(head, key + "_head", _v3([0, 0.01, -0.07, 0, 0.02, 0.0, 0, 0.0, 0.08 * snout, 0, -0.02, 0.15 * snout, 0, -0.03, 0.2 * snout]),
		_v2([0.06, 0.06, 0.07, 0.065, 0.045, 0.045, 0.03, 0.03, 0.022, 0.022]), look)
	Mats.ball(head, 0.02, Vector3(0, -0.025, 0.21 * snout), Mats.solid(Color(0.03, 0.03, 0.03), 0.3), Vector3(1.1, 0.8, 0.9))
	var ear_h := 0.15 if chupa else 0.1
	for sx: float in [-1.0, 1.0]:
		_spike(_p(head, key + "_ear", _v3([0, 0, 0, 0, ear_h * 0.45, 0, 0, ear_h, 0]), _v2([0.032, 0.008, 0.026, 0.007, 0.003, 0.003]),
			look, Vector3(sx * 0.045, 0.06, -0.03), Vector3(-0.15, 0, -sx * (0.55 if chupa else 0.3)), 8))
	var em: StandardMaterial3D
	if chupa:
		em = _eyes(head, Color(1.0, 0.08, 0.04), 2.5, 0.042, Vector3(0, 0.03, 0.06), 0.019)
		var fang := Mats.solid(Color(0.85, 0.82, 0.72), 0.4)
		for sx: float in [-1.0, 1.0]:
			_spike(Mats.cyl(head, 0.0, 0.007, 0.06, Vector3(sx * 0.018, -0.055, 0.21), fang, Vector3(PI, 0, 0), 5))
		# the ridge of spines from the neck to the tail
		var spine := S.skin(Color(0.16, 0.15, 0.15), 0.5, 0.3)
		for i in range(11):
			var k := float(i) / 10.0
			var z := lerpf(0.42, -0.38, k)
			var y := lerpf(0.7, 0.63, k) + sin(k * PI) * 0.03
			var hgt := 0.05 + 0.07 * sin(k * PI)
			_spike(Mats.cyl(body, 0.0, 0.016, hgt, Vector3(0, y + hgt * 0.4, z), spine, Vector3(-0.5, 0, 0), 5))
		_p(body, "chupa_tail", _v3([0, 0.6, -0.4, 0, 0.5, -0.5, 0, 0.36, -0.58, 0, 0.24, -0.62]), _v2([0.022, 0.022, 0.016, 0.016, 0.01, 0.01, 0.004, 0.004]), look, Vector3.ZERO, Vector3.ZERO, 8)
	else:
		em = _eyes(head, Color(0.85, 0.7, 0.25), 1.4, 0.04, Vector3(0, 0.03, 0.06), 0.015)
		var tail := {"base": Color(0.45, 0.39, 0.32), "back": Color(0.3, 0.26, 0.21), "len": 0.055, "density": 260.0, "droop": 0.6}
		_p(body, "coy_tail", _v3([0, 0.6, -0.4, 0, 0.52, -0.5, 0, 0.4, -0.56, 0, 0.3, -0.56]), _v2([0.03, 0.03, 0.028, 0.028, 0.024, 0.024, 0.012, 0.012]), furry(tail), Vector3.ZERO, Vector3.ZERO, 8)
	var legs: Array = []
	var claw := Mats.solid(Color(0.08, 0.07, 0.06), 0.4)
	for sx: float in [-1.0, 1.0]:
		var l := _limb(root, key + "_fl", Vector3(sx * 0.065, 0.6, 0.3), _v3([0, 0.02, 0, 0, -0.14, -0.02, 0, -0.32, 0.0]),
			_v2([0.045 * w, 0.07, 0.035 * w, 0.045, 0.022, 0.026]), _v3([0, 0, 0, 0, -0.22, 0.0, 0, -0.26, 0.03]),
			_v2([0.02, 0.022, 0.016, 0.018, 0.021, 0.028]), look)
		if chupa:
			_claws(l[1], Vector3(0, -0.28, 0.06), 3, 0.014, 0.04, claw)
		legs.append(l)
	for sx: float in [-1.0, 1.0]:
		var l := _limb(root, key + "_hl", Vector3(sx * 0.065, 0.62, -0.3), _v3([0, 0.01, 0.01, 0, -0.1, 0.06, 0, -0.24, 0.04, 0, -0.34, -0.06]),
			_v2([0.055 * w, 0.085, 0.05 * w, 0.075, 0.028, 0.038, 0.019, 0.025]), _v3([0, 0, 0, 0, -0.24, 0.03, 0, -0.27, 0.06]),
			_v2([0.018, 0.021, 0.016, 0.018, 0.021, 0.028]), look)
		if chupa:
			_claws(l[1], Vector3(0, -0.29, 0.09), 3, 0.014, 0.04, claw)
		legs.append(l)
	if chupa:
		root.scale = Vector3.ONE * 1.12
	return _quad_rig(root, body, head, legs, em, 0.75)


# ------------------------------------------------------------------ two-legged
## Arms and legs for a two-legged body. Each spec: {at, up_p, up_r, lo_p, lo_r} (flat number lists, see
## _v3/_v2); `foot` and `hand` build what goes on the end (given the joint and its last point).
static func _biped_limbs(body: Node3D, key: String, leg: Dictionary, arm: Dictionary, look: Dictionary,
		lo_look: Dictionary, foot: Callable, hand: Callable) -> Dictionary:
	var legs: Array = []
	var shins: Array = []
	var arms: Array = []
	var fores: Array = []
	for sx: float in [-1.0, 1.0]:
		var at: Vector3 = leg["at"]
		var lp := _v3(leg["lo_p"])
		var l := _limb(body, key + "_leg", Vector3(at.x * sx, at.y, at.z), _v3(leg["up_p"]), _v2(leg["up_r"]), lp, _v2(leg["lo_r"]), look, lo_look)
		foot.call(l[1], lp[lp.size() - 1])
		legs.append(l[0])
		shins.append(l[1])
	for sx: float in ([] if arm.is_empty() else [-1.0, 1.0]):
		var at: Vector3 = arm["at"]
		var ap := _v3(arm["lo_p"])
		var a := _limb(body, key + "_arm", Vector3(at.x * sx, at.y, at.z), _v3(arm["up_p"]), _v2(arm["up_r"]), ap, _v2(arm["lo_r"]), look, lo_look)
		hand.call(a[1], ap[ap.size() - 1])
		arms.append(a[0])
		fores.append(a[1])
	return {"legs": legs, "shins": shins, "arms": arms, "forearms": fores}


## Bigfoot: 2.6 m, hunched under a hump of muscle, no neck, a crested head thrust forward with a heavy brow,
## small sunken eyes, flared nostrils and a jaw full of uneven yellow teeth. Shaggy, matted hair in tufts
## everywhere but the dark leathery face, palms and soles; old claw marks across its chest and one eye.
static func bigfoot() -> Dictionary:
	var root := Node3D.new()
	var look := clay({"len": 0.085, "density": 190.0, "droop": 0.8, "clump": 26.0, "bump": 0.55})
	var body := _joint(root, Vector3.ZERO)
	_c(body, "bf_torso", look)
	var head := _joint(body, Vector3(0, 2.3, 0.27))
	_c(head, "bf_head", look)
	var jaw := _joint(head, Vector3(0, -0.075, 0.0))
	_c(jaw, "bf_jaw", look)
	var ey := _eyeballs(head, "round", Color(1.0, 0.42, 0.06), Color(0.42, 0.33, 0.24), Vector3(0.062, 0.013, 0.139), 0.0205, 0.14)
	var skull := _skull(head, 0.24, Vector3(0, 0.01, 0.02), Vector3(0.95, 1.15, 1.05))
	var ar := _clay_limbs(body, "bf_arm", Vector3(0.44, 1.97, 0.05), Vector3(0.01, -0.62, 0.01), look)
	var lg := _clay_limbs(body, "bf_leg", Vector3(0.2, 1.0, 0.0), Vector3(0, -0.5, 0.03), look)
	return {"root": root, "body": body, "head": head, "legs": lg[0], "shins": lg[1], "arms": ar[0],
		"forearms": ar[1], "eyes": ey[0], "balls": ey[1], "jaw": jaw, "kind": "biped", "head_h": 2.32, "skull": skull}


## Wendigo: 2.9 m of starved, stretched grey hide over bone: every rib, the knobs of its spine, a belly sucked in
## to nothing and a hole torn in its side; a ragged mane over its shoulders, arms down past its knees ending in
## long black claws, hooves, and for a head a long deer's skull with cracked bone, rags of flesh, a jaw full of
## fangs that drops wide open, one great antler and one broken, and a cold light far back in its sockets.
static func wendigo() -> Dictionary:
	var root := Node3D.new()
	var look := clay({"len": 0.1, "density": 170.0, "droop": 1.0, "clump": 24.0, "bump": 0.8, "grain": 5.0})
	var hide := clay({"bump": 0.8, "grain": 5.0}, false)
	var bone := clay({"bump": 0.45, "grain": 9.0}, false)
	var body := _joint(root, Vector3.ZERO)
	_c(body, "wd_torso", look)
	var head := _joint(body, Vector3(0, 2.68, 0.27))
	_c(head, "wd_head", bone)
	_spike(_c(head, "wd_antlers", bone))
	var jaw := _joint(head, Vector3(0, -0.055, -0.005))
	_c(jaw, "wd_jaw", bone)
	var ey := _eyeballs(head, "pin", Color(0.85, 0.95, 1.0), Color(0.05, 0.06, 0.07), Vector3(0.062, 0.03, 0.062), 0.017, 0.45)
	var skull := _skull(head, 0.17, Vector3(0, 0.005, 0.045), Vector3(0.8, 0.95, 1.35))
	var ar := _clay_limbs(body, "wd_arm", Vector3(0.27, 2.4, 0.05), Vector3(0.0, -0.73, 0.0), hide)
	var lg := _clay_limbs(body, "wd_leg", Vector3(0.12, 1.38, 0.0), Vector3(0, -0.69, 0.035), hide)
	return {"root": root, "body": body, "head": head, "legs": lg[0], "shins": lg[1], "arms": ar[0],
		"forearms": ar[1], "eyes": ey[0], "balls": ey[1], "jaw": jaw, "kind": "biped", "head_h": 2.68, "skull": skull}


## The Hidebehind (a lumberjack tall tale): always behind you, never seen. Tall and thin as a sapling, with
## bark for skin, twigs and moss growing on it, a hollow right through its chest, roots for feet, arms down past
## its knees ending in long twig fingers, and a face like knots in a trunk: two dark holes with a tiny pale light
## in each and a crooked crack full of splinters. Standing still among the trees, it could be one.
static func hidebehind() -> Dictionary:
	var root := Node3D.new()
	var bark := clay({"bump": 1.0, "grain": 6.0}, false)
	var body := _joint(root, Vector3.ZERO)
	_c(body, "hb_torso", bark)
	var head := _joint(body, Vector3(0, 2.16, 0.21))
	_c(head, "hb_head", bark)
	var ey := _eyeballs(head, "pin", Color(0.86, 0.92, 0.8), Color(0.05, 0.05, 0.04), Vector3(0.0275, 0.05, 0.048), 0.0105, 0.1)
	var skull := _skull(head, 0.08, Vector3(0, 0.06, 0.01), Vector3(0.95, 1.75, 0.95))
	var ar := _clay_limbs(body, "hb_arm", Vector3(0.15, 1.9, 0.08), Vector3(0, -0.74, 0.05), bark)
	var lg := _clay_limbs(body, "hb_leg", Vector3(0.085, 1.24, 0.0), Vector3(0, -0.61, 0.02), bark)
	return {"root": root, "body": body, "head": head, "legs": lg[0], "shins": lg[1], "arms": ar[0],
		"forearms": ar[1], "eyes": ey[0], "balls": ey[1], "kind": "biped", "head_h": 2.22, "skull": skull}


## A 1955 Kelly-Hopkinsville "little man": 1.1 m, spindly, long arms, a bulb head with huge black
## almond eyes sunk under a wrinkled brow, veins over its skull and a thin slit of a mouth full of tiny teeth.
## Its skin glows faintly so they read at night.
static func grey() -> Dictionary:
	var root := Node3D.new()
	var skin := S.skin(Color(0.36, 0.41, 0.36), 0.42, 0.3, 0.35, 0.3)
	var look := bare(skin)
	var wrinkled := clay({"bump": 0.3, "grain": 14.0, "glow": 0.3}, false)
	var black := Mats.solid(Color(0.012, 0.012, 0.016), 0.05, 0.4)
	var body := Node3D.new()
	root.add_child(body)
	_c(body, "gr_torso", wrinkled)
	var head := Node3D.new()
	head.position = Vector3(0, 0.89, 0.0)
	body.add_child(head)
	_c(head, "gr_head", wrinkled)
	for sx: float in [-1.0, 1.0]:
		var e := Mats.ball(head, 0.057, Vector3(sx * 0.066, 0.043, 0.108), black, Vector3(1.0, 0.56, 0.6))
		e.rotation = Vector3(0, sx * 0.4, sx * 0.42)
	var em := _eyes(head, Color(0.85, 0.95, 1.0), 1.5, 0.074, Vector3(0, 0.06, 0.15), 0.007)
	var skull := Mats.ball(head, 0.16, Vector3(0, 0.1, -0.01), skin, Vector3(1.0, 1.05, 1.05))
	skull.visible = false
	var lims := _biped_limbs(body, "gr",
		{"at": Vector3(0.055, 0.45, 0.0), "up_p": [0, 0.02, 0, 0, -0.22, 0.01], "up_r": [0.032, 0.032, 0.024, 0.024],
			"lo_p": [0, 0, 0, 0, -0.21, 0.0], "lo_r": [0.022, 0.022, 0.016, 0.016]},
		{"at": Vector3(0.105, 0.76, 0.0), "up_p": [0, 0.01, 0, 0, -0.28, 0.0], "up_r": [0.022, 0.022, 0.017, 0.017],
			"lo_p": [0, 0, 0, 0, -0.27, 0.01], "lo_r": [0.017, 0.017, 0.013, 0.013]},
		look, {},
		func(j: Node3D, end: Vector3) -> void:
			Mats.ball(j, 0.032, end + Vector3(0, -0.01, 0.03), skin, Vector3(0.9, 0.5, 1.7)),
		func(j: Node3D, end: Vector3) -> void:
			for f in range(3):
				Mats.cyl(j, 0.008, 0.003, 0.12, end + Vector3((f - 1) * 0.013, -0.06, 0.01), skin, Vector3(0.15, 0, (f - 1) * 0.22), 4))
	return {"root": root, "body": body, "head": head, "legs": lims["legs"], "shins": lims["shins"], "arms": lims["arms"],
		"forearms": lims["forearms"], "eyes": em, "kind": "biped", "head_h": 0.95, "skull": skull}


## Hollow dwarf: a squat miner in a dark tunic with a long grey beard, an iron cap, glowing eyes and a pick.
static func dwarf() -> Dictionary:
	var root := Node3D.new()
	var cloth := bare(S.skin(Color(0.17, 0.15, 0.14), 0.95, 0.9))
	var skin := S.skin(Color(0.4, 0.43, 0.34), 0.7, 0.8, 0.1)
	var leather := bare(S.skin(Color(0.12, 0.08, 0.05), 0.6, 0.6))
	var body := Node3D.new()
	root.add_child(body)
	_p(body, "dw_torso", _v3([0, 0.36, 0, 0, 0.5, 0.01, 0, 0.65, 0.02, 0, 0.8, 0.0, 0, 0.87, 0.0]),
		_v2([0.2, 0.17, 0.24, 0.2, 0.23, 0.18, 0.2, 0.15, 0.1, 0.1]), cloth, Vector3.ZERO, Vector3.ZERO, 16)
	var belt := Mats.cyl(body, 0.245, 0.245, 0.06, Vector3(0, 0.5, 0.01), Mats.solid(Color(0.15, 0.1, 0.06)), Vector3.ZERO, 16)
	belt.scale = Vector3(1.0, 1.0, 0.84)
	var head := Node3D.new()
	head.position = Vector3(0, 0.95, 0.03)
	body.add_child(head)
	_c(head, "dw_head", clay({"bump": 0.4, "grain": 13.0}, false))
	var beard := furry({"base": Color(0.46, 0.44, 0.41), "len": 0.035, "density": 260.0, "droop": 1.0})
	_p(head, "dw_beard", _v3([0, -0.11, 0.065, 0, -0.19, 0.1, 0, -0.31, 0.1, 0, -0.39, 0.06]), _v2([0.1, 0.045, 0.105, 0.05, 0.08, 0.045, 0.025, 0.02]), beard, Vector3.ZERO, Vector3.ZERO, 12)
	Mats.cyl(head, 0.13, 0.15, 0.08, Vector3(0, 0.1, 0), Mats.solid(Color(0.3, 0.3, 0.28), 0.4, 0.8))
	var ey := _eyeballs(head, "round", Color(1.0, 0.8, 0.25), Color(0.5, 0.42, 0.3), Vector3(0.048, 0.011, 0.096), 0.0175, 0.12)
	var skull := Mats.ball(head, 0.14, Vector3.ZERO, skin)
	skull.visible = false
	var lims := _biped_limbs(body, "dw",
		{"at": Vector3(0.1, 0.38, 0.0), "up_p": [0, 0.02, 0, 0, -0.17, 0.01], "up_r": [0.075, 0.075, 0.066, 0.066],
			"lo_p": [0, 0, 0, 0, -0.16, 0.0], "lo_r": [0.065, 0.065, 0.055, 0.055]},
		{"at": Vector3(0.25, 0.78, 0.0), "up_p": [0, 0.02, 0, 0, -0.2, 0.01], "up_r": [0.07, 0.07, 0.058, 0.058],
			"lo_p": [0, 0, 0, 0, -0.18, 0.02], "lo_r": [0.055, 0.055, 0.045, 0.045]},
		cloth, {},
		func(j: Node3D, end: Vector3) -> void:
			_p(j, "dw_boot", _v3([0, -0.0, -0.05, 0, -0.03, 0.05, 0, -0.035, 0.11]), _v2([0.065, 0.05, 0.07, 0.04, 0.05, 0.03]), leather, end, Vector3.ZERO, 10),
		func(j: Node3D, end: Vector3) -> void:
			Mats.ball(j, 0.055, end + Vector3(0, -0.03, 0.0), skin))
	var pick := Node3D.new()
	(lims["forearms"][1] as Node3D).add_child(pick)
	pick.position = Vector3(0, -0.22, 0.05)
	Mats.cyl(pick, 0.015, 0.015, 0.5, Vector3(0, 0, 0.12), Mats.solid(Color(0.3, 0.2, 0.1)), Vector3(PI * 0.5, 0, 0), 5)
	Mats.box(pick, Vector3(0.32, 0.04, 0.04), Vector3(0, 0, 0.36), Mats.solid(Color(0.4, 0.4, 0.42), 0.4, 0.8))
	return {"root": root, "body": body, "head": head, "legs": lims["legs"], "shins": lims["shins"], "arms": lims["arms"],
		"forearms": lims["forearms"], "eyes": ey[0], "balls": ey[1], "kind": "biped", "head_h": 0.95, "skull": skull}


# ------------------------------------------------------------------ the Hollow Witch
## By day: a white doe (no antlers) with a woman's eyes.
static func witch_deer() -> Dictionary:
	var r := deer({"base": Color(0.86, 0.85, 0.81), "back": Color(0.74, 0.72, 0.68), "belly": Color(0.95, 0.94, 0.91),
		"len": 0.014, "density": 520.0, "droop": 0.15}, 0, true)
	r["witch"] = "deer"
	return r


## By night: a bent old woman in a torn black dress and a woollen shawl pulled over her head: a grey, sunken face
## with a hooked nose, clouded eyes that glow far back in their sockets, wet ropes of hair, a mouth torn too wide
## with a few long rotten teeth, bony fingers ending in black nails, and a crooked stick.
static func crone() -> Dictionary:
	var root := Node3D.new()
	var wool := clay({"len": 0.016, "density": 620.0, "droop": 0.6, "clump": 60.0, "bump": 0.4})
	var cloth := clay({"bump": 0.35, "grain": 9.0}, false)
	var skin := clay({"bump": 0.35, "grain": 16.0}, false)
	var body := _joint(root, Vector3.ZERO)
	_c(body, "cr_skirt", cloth)
	_c(body, "cr_torso", cloth)
	_c(body, "cr_shawl", wool)
	var head := _joint(body, Vector3(0, 1.44, 0.15))
	_c(head, "cr_head", skin)
	_c(head, "cr_hood", wool)
	var jaw := _joint(head, Vector3(0, -0.05, 0.0))
	_c(jaw, "cr_jaw", skin)
	var ey := _eyeballs(head, "blind", Color(0.75, 0.9, 0.75), Color(0.55, 0.55, 0.48), Vector3(0.0295, 0.0145, 0.0575), 0.0125, 0.1)
	var skull := _skull(head, 0.1, Vector3(0, -0.01, 0.015), Vector3(0.95, 1.15, 1.05))
	var ar := _clay_limbs(body, "cr_arm", Vector3(0.19, 1.28, 0.06), Vector3(0, -0.26, 0.02), cloth, skin)
	var lg := _biped_limbs(body, "cr",
		{"at": Vector3(0.08, 0.75, 0.0), "up_p": [0, 0.02, 0, 0, -0.35, 0.01], "up_r": [0.05, 0.05, 0.042, 0.042],
			"lo_p": [0, 0, 0, 0, -0.34, 0.0], "lo_r": [0.04, 0.04, 0.032, 0.032]}, {},
		bare(S.skin(Color(0.09, 0.08, 0.09), 0.95, 1.0)), {},
		func(j: Node3D, end: Vector3) -> void:
			_p(j, "cr_boot", _v3([0, -0.0, -0.04, 0, -0.03, 0.04, 0, -0.035, 0.09]), _v2([0.04, 0.035, 0.045, 0.03, 0.035, 0.02]), bare(Mats.solid(Color(0.06, 0.05, 0.05), 0.6)), end, Vector3.ZERO, 8),
		Callable())
	# her crooked stick, in the right hand
	var stick := _spike(S.part(ar[1][0], S.tube("cr_stick", _v3([0, 0.02, 0.1, 0.012, -0.25, 0.085, -0.014, -0.55, 0.12, 0.01, -0.85, 0.1, 0, -1.16, 0.13]),
		_v2([0.024, 0.02, 0.014, 0.014, 0.017, 0.016, 0.013, 0.013, 0.01, 0.01]), 6, 2), S.skin(Color(0.13, 0.09, 0.06), 0.9, 1.6)))
	stick.name = "Stick"
	return {"root": root, "body": body, "head": head, "legs": lg["legs"], "shins": lg["shins"], "arms": ar[0],
		"forearms": ar[1], "eyes": ey[0], "balls": ey[1], "jaw": jaw, "kind": "biped", "head_h": 1.44, "skull": skull, "witch": "crone"}


# ------------------------------------------------------------------ the Grafton Monster
## The Grafton Monster (Grafton, WV, 1964): 2.5 m of wet, pale skin with blue veins under it, broad shoulders
## that slope away from a hump where a head should be, ribs and the knobs of its spine pushing through, long arms
## down to its knees ending in long fingers, and nothing above the shoulders at all. No head, so no eyes and no
## skull: the rig's "head" is an empty node at the top of its chest (head_h at its shoulders), and there's no head
## shot to make (Creature._add_head_hitbox finds no skull and adds no head ball). "eyes" is a material on nothing,
## for the code that dims every creature's eyes. What looks like a scar down its chest is a mouth: two lips
## (rig "lips") that swing open on rows of teeth when it roars or grabs somebody.
static func grafton() -> Dictionary:
	var root := Node3D.new()
	var look := clay({"bump": 0.22, "grain": 5.0, "glow": 0.03}, false)
	var body := _joint(root, Vector3.ZERO)
	_c(body, "gf_torso", look)
	var head := _joint(body, Vector3(0, 2.36, 0.08))
	var lips: Array = []
	for sx: float in [-1.0, 1.0]:
		var p := _joint(body, Vector3(sx * 0.112, 1.8, 0.262))
		_c(p, "gf_lip_l" if sx > 0.0 else "gf_lip_r", look, sx)
		lips.append(p)
	var em := StandardMaterial3D.new()
	var ar := _clay_limbs(body, "gf_arm", Vector3(0.56, 2.02, 0.04), Vector3(0, -0.63, 0.02), look)
	var lg := _clay_limbs(body, "gf_leg", Vector3(0.15, 1.12, 0.0), Vector3(0, -0.53, 0.03), look)
	return {"root": root, "body": body, "head": head, "legs": lg[0], "shins": lg[1], "arms": ar[0],
		"forearms": ar[1], "eyes": em, "lips": lips, "kind": "biped", "head_h": 2.36}
