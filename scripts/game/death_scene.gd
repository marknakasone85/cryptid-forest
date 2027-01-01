extends Node3D
## How a monster finishes you off (Player._go_down with a creature to blame): you see it lunge, the camera
## pulls out, and it grabs you, tears at you and drops you. Every computer plays the same scene; only the
## one who's caught gets the camera, the black bars and the skip button.
##
## A stand-in body hangs from the monster's grip (Creature.finisher_hold) with loose arms, legs and head.
## `full`: nobody is left to help, so it tears you apart. With a friend still on their feet it only mauls
## you and lets go: they can shoot it off you, and can still get you back up afterwards.
## The Blood setting off: there is no scene. If you're the one who's caught, your computer never asks for it
## (Player.take_damage). If it's a friend whose Blood is on, nothing of theirs shows here (`gentle`): they lie on the
## ground, the monster stands over them until it lets go, and you can still shoot it off them.

const GRAB := 0.7        # it has hold of you
const LIFT := 1.6        # lifted, or pinned to the ground
const DROP := 3.2        # lets go
const LEN := 4.3         # over
const POV := 0.62        # you see it coming through your own eyes until here
const HITS := [1.72, 2.18, 2.66, 2.98]   # each wrench and bite
const CHEST := 1.35      # how high a standing person's chest is
const SKIP_AFTER := 1.0
const KINDS := preload("res://scripts/game/death_kinds.gd")   # the witch, the dwarf and the Grey have their own ways
const BODY_MASK := GameData.L_WORLD | GameData.L_DOOR | GameData.L_RAIL

## Blood on the lens: drops that splash, run down and join up, thick and dark in the middle.
const LENS := """
shader_type canvas_item;
uniform vec4 spots[20];
uniform int count = 0;
uniform vec4 acid = vec4(-1.0);   // which of them are the witch's potion, not blood (up to four)
uniform float now = 0.0;
uniform float aspect = 1.6;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 uv = UV * vec2(aspect, 1.0);
	uv += (vec2(noise(uv * 22.0), noise(uv * 22.0 + 40.0)) - 0.5) * 0.022;
	float f = 0.0;
	float g = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 s = spots[i];
		float age = max(now - s.w, 0.0);
		float r = s.z * smoothstep(-0.02, 0.06, age);
		vec2 d = uv - s.xy * vec2(aspect, 1.0);
		float ray = 0.75 + 0.5 * noise(vec2(atan(d.y, d.x) * 2.5 + float(i) * 9.0, float(i)));   // a splash, not a circle
		float was = f;
		f += r * r * ray * ray / max(dot(d, d), 1e-6);
		float run = s.z * min(age * 0.9, 2.6) * step(0.5, fract(float(i) * 0.618));   // half of them run
		vec2 e = vec2(d.x + 0.004 * sin(d.y * 60.0 + float(i)), d.y - clamp(d.y, 0.0, run));
		f += r * r * 0.07 / max(dot(e, e), 1e-6) * step(0.0, d.y);
		if (any(lessThan(abs(acid - vec4(float(i))), vec4(0.5)))) { g += f - was; }
	}
	float a = smoothstep(0.85, 1.25, f);
	float thick = clamp((f - 1.0) * 0.45, 0.0, 1.0);
	vec3 c = mix(vec3(0.26, 0.012, 0.01), vec3(0.075, 0.002, 0.002), thick);
	c = mix(c, mix(vec3(0.2, 0.5, 0.04), vec3(0.05, 0.16, 0.01), thick), clamp(g / max(f, 0.001), 0.0, 1.0));
	c += vec3(0.25, 0.1, 0.1) * smoothstep(0.25, 0.0, abs(f - 1.45)) * noise(uv * 30.0) * 0.35;   // a wet edge
	COLOR = vec4(c, a * mix(0.72, 0.93, thick));
}
"""

signal over

var game
var victim: Player
var beast: Creature
var full := false
var mine := false            # it's you: camera, bars, skip
var t := 0.0
var hits_done := 0
var _fill: OmniLight3D   # a soft light from the camera's side (only for whoever it's happening to)
var torn := 0                # how many parts have come off (the robot checks)
var ended := false
var skipped := false
var _until := LEN
var hits: Array = HITS
var drop_at := DROP
var long := LEN
var special = null           # KINDS, for a monster with a way of its own
var _limp: Array = [HITS[1], HITS[2]]   # when you stop fighting it
var _acid := Vector4(-1, -1, -1, -1)
var _lamp: SpotLight3D      # your flashlight, lying on the ground
var _last_grip: Array = []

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
var _lens: ColorRect
var _spots: PackedVector4Array = []   # blood on the lens: where (0-1), how big, when
var _leaving := -1.0
var _blood := true
var gentle := false          # Blood is off on this computer: only keep count of when it's over


func setup(g, p: Player, c: Creature, all_out: bool, here: Vector3) -> void:
	_start = here
	game = g
	victim = p
	beast = c
	full = all_out
	mine = p.is_local
	_blood = Settings.blood
	gentle = not _blood
	name = "DeathScene"


func _ready() -> void:
	if gentle:
		victim.in_scene = true
		if mine:   # (Blood was switched off just as it caught you)
			game.scene_skipped(self)
			_close.call_deferred()
		return
	_rng.seed = hash([victim.peer_id, beast.cid, int(game.now)])
	_style = beast.finisher_style()
	if beast.motion and KINDS.has(beast.motion.type):
		special = KINDS.new()
		special.setup(self, beast.motion.type)
		hits = special.hits
		drop_at = special.drop_at
		long = special.long
		_until = long
		_limp = {"witch_crone": [1.5, 2.3], "dwarf": [2.1, 2.9], "grey": [2.3, 2.95]}[beast.motion.type]
	_floor = _ground(_start + Vector3.UP * 0.8, _start.y)
	_toward = beast.finish_at - _start
	_toward.y = 0.0
	_toward = _toward.normalized() if _toward.length() > 0.05 else -victim.global_basis.z
	_build_doll()
	_pick_side()
	_drop_things()
	victim.in_scene = true
	victim.body_root.visible = false
	if victim.name_tag:
		victim.name_tag.visible = false
	if special:
		special.start()
	if mine:
		_build_view()
	Sfx.who = beast.type
	Sfx.play_at("growl", beast.global_position + Vector3.UP, 4.0, 0.8, 60.0)
	Sfx.who = ""


func _build_doll() -> void:
	_doll = Node3D.new()
	add_child(_doll)
	var armor := str(victim.summary.get("armor", "canvas"))
	var jacket: Color = GameData.ARMORS.get(armor, GameData.ARMORS["canvas"])["color"]
	var skin := Color(0.78, 0.6, 0.48).darkened(float(int(victim.summary.get("color", victim.peer_id)) % 4) * 0.12)
	_rig = Models.you(int(victim.summary.get("color", victim.peer_id)), jacket, skin, victim.color)
	if _rig.has("life"):
		_rig["life"].always = true
		_rig["life"].fright(true)
	var root: Node3D = _rig["root"]
	_doll.add_child(root)
	Mats.off_decals(root)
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
		gun.global_position = _start + Vector3.UP * 0.95 + side * 0.55
		_bits.append({"node": gun, "vel": side * 3.4 + Vector3.UP * 1.4 - _toward * 0.6, "spin": Vector3(3, 5, 2), "r": 0.05, "rest": false, "blood": 0.0})
	var night: float = clampf(1.0 - float(game.daylight), 0.0, 1.0)
	if World.is_deep(_start):
		night = 1.0
	var away := (-_toward).rotated(Vector3.UP, _cam_side - 0.6 * signf(_cam_side))
	var at := _start + _toward * 0.5 + away * 3.1
	var wall := _ray(_start + Vector3.UP * 0.5, at + Vector3.UP * 0.5)
	if not wall.is_empty():
		at = (_start + Vector3.UP * 0.5).lerp(wall["position"], 0.8)
	at.y = _ground(at + Vector3.UP, _floor) + 0.06
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.93, 0.8)
	lamp.light_energy = 2.0 + 7.0 * night
	lamp.spot_range = 13.0
	lamp.spot_angle = 44.0
	lamp.spot_attenuation = 0.45
	lamp.shadow_enabled = true
	add_child(lamp)
	_lamp = lamp
	lamp.look_at_from_position(at, _start + _toward * 0.8 + Vector3.UP * (1.0 + float(beast.cfg["height"]) * 0.25 + (1.2 if _style == "carry" else 0.0)))
	Mats.cyl(lamp, 0.028, 0.02, 0.2, Vector3(0, 0, 0.12), Mats.solid(Color(0.08, 0.08, 0.09), 0.4, 0.6), Vector3(PI * 0.5, 0, 0))
	var rim := OmniLight3D.new()   # a little cold light from behind, so its outline shows against the dark
	rim.light_color = Color(0.55, 0.7, 1.0)
	rim.light_energy = 2.2 * night
	rim.omni_range = 7.0
	add_child(rim)
	rim.global_position = _start + _toward * 0.6 - away * 2.4 + Vector3.UP * 3.0
	if mine:   # and a very soft one from the camera's side, so nothing is lost in pure black (or a hill's shadow)
		var fill := OmniLight3D.new()
		fill.light_color = Color(0.8, 0.85, 1.0)
		fill.light_energy = lerpf(1.1, 0.35 if _style != "carry" else 1.3, night)
		fill.omni_range = 6.5
		add_child(fill)
		fill.global_position = _middle() + _cam_offset(_cam_side) * 0.8 + Vector3.UP * 0.6
		_fill = fill


func _build_view() -> void:
	_cam = Camera3D.new()
	_cam.near = 0.05
	_cam.far = 600.0
	_cam.fov = victim.camera.fov
	add_child(_cam)
	_cam_from = victim.camera.global_transform
	_cam.global_transform = _cam_from
	_cam.current = true
	game.hud.root.visible = false
	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	_lens = ColorRect.new()
	_lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.visible = false
	var lm := ShaderMaterial.new()
	lm.shader = Shader.new()
	lm.shader.code = LENS
	_lens.material = lm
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
	_cam_r = clampf(1.7 + h * 0.75, 2.5, 4.6) * (1.25 if _style == "carry" else 1.0)
	if special:
		_cam_r = maxf(_cam_r * special.wide(), 3.0)
	var mid := _middle()
	var best := -1.0
	var flip := 1.0 if _rng.randf() < 0.5 else -1.0
	var ideal := 58.0 if _style == "maul" else 78.0   # (pinned on the ground, you see it best from your end)
	if special and special.angle(0.0) > 0.0:
		ideal = special.angle(0.0)
	for deg: float in [ideal, ideal + 25.0, ideal - 25.0, ideal + 50.0, 150.0]:
		for s: float in [flip, -flip]:
			var a := deg_to_rad(deg) * s
			var clear := _clear(mid, mid + _cam_offset(a))
			if special and special.angle(0.0) > 0.0:   # (and where it's going)
				clear = minf(clear, _clear(mid, mid + _cam_offset(deg_to_rad(special.angle(9.0)) * s)))
			var score := clear - absf(deg - ideal) * 0.004
			if score > best + 0.01:
				best = score
				_cam_side = a


func _cam_offset(a: float) -> Vector3:
	return (_toward * -1.0).rotated(Vector3.UP, a) * _cam_r + Vector3.UP * (0.3 + _cam_r * 0.09 + (0.85 if _style == "maul" else 0.0))   # (over the bushes, down at you)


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


func _beast_face() -> Vector3:
	var h = beast.rig.get("head") if not beast.rig.is_empty() else null
	if h is Node3D and is_instance_valid(h):
		return (h as Node3D).global_position + Vector3.UP * 0.05
	return beast.global_position + Vector3.UP * float(beast.cfg["height"]) * 0.82


func _beast_ok() -> bool:
	return is_instance_valid(beast) and beast.finishing


func _process(delta: float) -> void:
	if ended:
		return
	if not is_instance_valid(victim):   # they left the game
		_close()
		return
	t += delta
	if gentle:
		if not _beast_ok() or t > 8.0:
			_close()
		return
	if t > GRAB and _beast_ok():   # (before letting go: a slow frame mustn't skip the last hit)
		while hits_done < hits.size() and t >= float(hits[hits_done]) and not _dropped:
			_hit(hits_done)
			hits_done += 1
	if not _dropped and (t >= drop_at or not _beast_ok()):
		_let_go()
	_move_doll(delta)
	_move_limbs(delta)
	_move_bits(delta)
	if special:
		special.tick(delta)
	if mine:
		_move_camera(delta)
		_overlay(delta)
		# (only these: anyone still clicking away at it would skip without meaning to)
		if t > SKIP_AFTER and _leaving < 0.0 and not Settings.has_arg("death-sheet") and (Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("pause")):
			skipped = true
			game.scene_skipped(self)
			_leaving = 0.0
	if _leaving < 0.0 and t >= _until:
		_leaving = 0.0
	if _leaving >= 0.0:
		_leaving += delta
		if _leaving >= (0.35 if mine else 0.0):
			_close()


# ------------------------------------------------------------ the body
## Where the chest is held, and which way the body faces (the monster's own idea of it: monster_motion.gd).
func _grip() -> Array:
	if not _beast_ok() and not _last_grip.is_empty():
		return _last_grip
	if special:
		_last_grip = special.grip()
		return _last_grip
	var hold: Transform3D = beast.finisher_hold()
	if _style == "maul":   # on your back underneath it, not in the ground
		hold.origin.y = maxf(hold.origin.y, _floor + 0.17)
	return [hold.origin, (hold.basis * Basis(Vector3.UP, PI)).orthonormalized().get_rotation_quaternion()]   # (people face -Z)


func _move_doll(real: float) -> void:
	var delta := minf(real, 0.045)   # (the springs stay calm on a slow computer)
	_jerk_v += (-_jerk * 260.0 - _jerk_v * 13.0) * delta
	_jerk += _jerk_v * delta
	_twist_v += (-_twist * 200.0 - _twist_v * 10.0) * delta
	_twist += _twist_v * delta
	if not _dropped or (special and special.keeps()):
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
		_floor = _ground(next + Vector3.UP * 1.1, _floor)   # (from well above: on a hillside it falls into the slope)
		if next.y <= _floor + 0.16:
			next.y = _floor + 0.16
			_landed = true
			Sfx.play_at("thump", next, 0.0, 0.8, 40.0)
			_shake = maxf(_shake, 0.35)
			if _blood:
				Mats.gore(game, next + Vector3.UP * 0.1, _vel.normalized(), 1.2)
		_doll.global_position = next
	if _dropped and not (special and special.keeps()):   # it ends up flat on its back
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
	var alive := 1.0 - smoothstep(_limp[0], _limp[1], t)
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
		if special:
			var own: Vector3 = special.limb(i, rest)
			if own != Vector3.INF:
				want = own
		want = want.normalized()
		var vel: Vector3 = l["vel"]
		var dir: Vector3 = l["dir"]
		vel += ((want - dir) * 90.0 - vel * 9.0) * delta
		dir = (dir + vel * delta).normalized()
		# never through the ground
		var room := clampf((n.global_position.y - _floor - 0.07) / float(l["len"]), 0.0, 1.0)
		if -dir.y > room and not (special and special.no_floor):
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
		if not is_head:   # elbows and knees: they fold when the limb whips about, and hang loose when you're limp
			var j: Node3D = _rig["elbows" if i % 2 == 0 else "knees"][i / 2]
			var fold := clampf(0.25 + vel.length() * 0.16 + 0.55 * alive * (0.5 + 0.5 * sin(t * 9.0 + i * 1.9)), 0.1, 1.7) * smoothstep(0.1, 0.6, room)
			j.rotation.x = lerpf(j.rotation.x, fold if i % 2 == 0 else -fold, 1.0 - exp(-12.0 * delta))


## One wrench or bite.
func _hit(i: int) -> void:
	if special:
		special.hit(i)
		return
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
	for k in range(2 + i * 2):
		_splash(0.022 + 0.01 * i, false)
	if full and _blood and i >= 1:
		_tear([1, 2, 4][i - 1] if _rng.randf() < 0.5 else [0, 3, 1][i - 1], side)


## A drop on the lens (only yours). `green`: the witch's potion, which isn't blood.
func _splash(big: float, green: bool) -> void:
	if not mine or _spots.size() >= 20 or (not _blood and not green):
		return
	var a := _rng.randf() * TAU   # (more of it toward the edges, so you still see what's happening)
	var r := _rng.randf_range(0.3, 0.72)
	if green:   # (the glass has room for four green ones; a fifth would be painted as blood)
		var k := 0
		while k < 4 and _acid[k] >= 0.0:
			k += 1
		if k == 4:
			return
		_acid[k] = float(_spots.size())
	_spots.append(Vector4(0.5 + cos(a) * r, 0.5 + sin(a) * r, _rng.randf_range(0.006, big), t))


## Something comes off (`i`: which of _limbs).
func _tear(i: int, side: Vector3) -> void:
	var l: Dictionary = _limbs[i]
	if not l["on"]:
		return
	l["on"] = false
	torn += 1
	Models.FOLK.cut(_rig)
	var n: Node3D = l["node"]
	var at := n.global_position
	var middle := at + (l["dir"] as Vector3) * float(l["len"]) * 0.5
	var holder := Node3D.new()   # it tumbles about its own middle
	add_child(holder)
	holder.global_position = middle
	n.reparent(holder, true)
	var bone := Mats.solid(Color(0.85, 0.8, 0.7), 0.5)
	var up: Vector3 = l["rest"]
	var r: float = [0.066, 0.1, 0.066, 0.1, 0.055][i]
	_stump(n, -up * (0.085 if i == 4 else r * 0.62), r, -up)
	Mats.cyl(n, 0.016, 0.02, 0.09, -up * (0.05 + r * 0.6), bone)
	var stump: Vector3 = _doll.global_transform.affine_inverse() * at
	_stump(_doll, stump + up * 0.02, r * 1.05, up)
	_spurt(_doll, stump, side)
	_spurt(n, Vector3.ZERO, -side)
	Sfx.play_at("rip", at, 4.0, _rng.randf_range(0.9, 1.1), 45.0)
	_bits.append({"node": holder, "vel": side * _rng.randf_range(2.0, 3.4) + Vector3.UP * _rng.randf_range(2.6, 4.0) - _toward * _rng.randf_range(0.0, 1.5),
		"spin": Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-6, 6), _rng.randf_range(-9, 9)), "r": 0.08, "rest": false, "blood": 0.05})


## A ragged wound: lumps and shreds of wet red, no two alike.
func _stump(on: Node3D, at: Vector3, r: float, out: Vector3) -> void:
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.17, 0.008, 0.006)
	wet.roughness = 0.62
	wet.metallic_specular = 0.25
	var dry := Mats.solid(Color(0.07, 0.004, 0.004), 0.95)
	out = out.normalized() if out.length() > 0.01 else Vector3.UP
	var a := out.cross(Vector3.RIGHT if absf(out.x) < 0.8 else Vector3.UP).normalized()
	for k in range(9):
		var ang := TAU * k / 9.0 + _rng.randf_range(-0.3, 0.3)
		var side := a.rotated(out, ang)
		var p := at + side * r * _rng.randf_range(0.35, 0.85) + out * _rng.randf_range(-0.012, 0.012)
		Mats.ball(on, r * _rng.randf_range(0.28, 0.5), p, wet if k % 3 else dry, Vector3(1, _rng.randf_range(0.5, 1.1), 1), 6)
		if k % 2 == 0:   # shreds of cloth and skin
			var c := Mats.cyl(on, 0.002, r * 0.2, r * _rng.randf_range(0.7, 1.5), p + side * r * 0.25 + out * r * 0.4, dry if k % 4 else wet, Vector3.ZERO, 5)
			c.basis = Basis(Quaternion(Vector3.UP, (out + side * _rng.randf_range(0.3, 1.2)).normalized()))
	Mats.ball(on, r * 0.8, at - out * r * 0.25, dry, Vector3(1, 0.7, 1), 8)


func _spurt(on: Node3D, at: Vector3, dir: Vector3) -> void:
	var e := CPUParticles3D.new()
	e.amount = 90
	e.lifetime = 0.6
	e.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	q.material = Mats.particle_mat(false)
	e.mesh = q
	e.direction = dir
	e.spread = 22.0
	e.initial_velocity_min = 1.2
	e.initial_velocity_max = 3.6
	e.gravity = Vector3(0, -9.8, 0)
	e.scale_amount_min = 0.5
	e.scale_amount_max = 1.5
	e.color = Color(0.3, 0.008, 0.008) * (1.0 if game.daylight > 0.5 else 0.55)
	e.color.a = 1.0
	on.add_child(e)
	e.position = at
	var tw := e.create_tween()
	tw.tween_interval(1.3)
	tw.tween_callback(func() -> void: e.emitting = false)


func _let_go() -> void:
	_dropped = true
	if special:
		special.let_go()
	if t < drop_at - 0.05:   # it let go early (shot off you, or killed): a moment on the ground, and that's it
		_until = minf(long, t + 1.3)
	_vel = -_toward * 1.6 + Vector3.UP * (1.4 if _style != "maul" else 0.2)


func _move_bits(delta: float) -> void:
	for b: Dictionary in _bits:
		if b["rest"]:
			continue
		var n: Node3D = b["node"]
		var vel: Vector3 = b["vel"]
		if b.get("float", false):   # (hanging in the air: the Grey)
			vel *= 1.0 - 0.7 * delta
			b["vel"] = vel
			var sp: Vector3 = b["spin"]
			if sp.length() > 0.01:
				n.global_basis = Basis(sp.normalized(), sp.length() * delta) * n.global_basis
			n.global_position += vel * delta
			continue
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
		face = _beast_face()
	if t < POV:
		# through your own eyes: it comes at you
		var k := smoothstep(0.0, 0.22, t)
		var eye := _cam_from.origin - _toward * 0.3 * smoothstep(0.15, POV, t)
		if _style == "maul":   # it knocks you down, so it's over you
			eye.y -= 0.85 * smoothstep(0.12, 0.5, t)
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
	if _style == "carry":   # up into the air with you, and down again
		mid.y += maxf(_doll.global_position.y - mid.y, 0.0) * 0.45
		aim = _doll.global_position + Vector3.UP * 0.4 * (1.0 - smoothstep(drop_at, drop_at + 0.3, t))
	if special:
		aim = mid.lerp(_doll.global_position, special.follow())
		mid.y += maxf(_doll.global_position.y - mid.y, 0.0) * 0.5 * special.follow()
	if t > drop_at and _beast_ok():   # at the end: low by the body, looking up at it
		aim = aim.lerp((_doll.global_position + face) * 0.5, smoothstep(drop_at, drop_at + 0.6, t))
	_look = aim if first else _look.lerp(aim, 1.0 - exp((-6.0 if _style != "carry" else -11.0) * delta))
	if _fill:
		_fill.global_position = aim + _cam_offset(_cam_side) * 0.7 + Vector3.UP * 0.6
	aim.y = maxf(aim.y, _floor + 0.35)   # (the dwarf puts you under the ground)
	var low := smoothstep(drop_at - 0.2, long, t) * 0.8
	var round := _cam_side + u * 0.09 * signf(_cam_side)
	if special and special.angle(t) > 0.0:
		round = _cam_side + deg_to_rad(special.angle(t) - special.angle(0.0)) * signf(_cam_side)
	var off := _cam_offset(round) * (1.0 - 0.07 * minf(u, 3.7)) + Vector3.DOWN * 0.75 * low
	var at := mid + off
	at = mid + (at - mid) * maxf(0.3, _clear(mid, at) - 0.06)
	at.y = maxf(at.y, _ground(at + Vector3.UP * 1.2, at.y - 0.6) + 0.5)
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
		var m: ShaderMaterial = _lens.material
		_lens.visible = true
		m.set_shader_parameter("spots", _spots)
		m.set_shader_parameter("count", _spots.size())
		m.set_shader_parameter("acid", _acid)
		m.set_shader_parameter("now", t)
		m.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))


# ------------------------------------------------------------ the end
## They can be seen (and helped up) again.
func _give_back() -> void:
	if not is_instance_valid(victim) or _given:
		return
	_given = true
	victim.in_scene = false
	if not mine and full:   # (word that they're awake in town takes a moment: don't show them whole beside what's left)
		var v := victim
		get_tree().create_timer(0.8).timeout.connect(func() -> void: _show(v))
	else:
		_show(victim)


static func _show(v) -> void:
	if is_instance_valid(v) and not v.in_scene:
		v.body_root.visible = true
		if v.name_tag:
			v.name_tag.visible = true


## A friend's own computer says they skipped the rest.
func victim_back() -> void:
	if full:
		_give_back()   # (what's left of them plays on here)
	else:
		_close()


var _given := false


func _close() -> void:
	if ended:
		return
	ended = true
	set_process(false)
	_give_back()
	if gentle:
		if mine and is_instance_valid(victim):
			victim.scene_over(full)
		over.emit()
		queue_free()
		return
	if mine:
		game.hud.root.visible = true
		if is_instance_valid(victim):
			victim.camera.current = true
			victim.scene_over(full)
		# fade back in, wherever you are now
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)   # (Esc to skip and Esc again pauses: the black must still clear)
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
