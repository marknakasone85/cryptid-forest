class_name Creature
extends CharacterBody3D
## Every animal and monster. The host runs the brain; everyone else gets a puppet that follows the
## host's updates. Behaviour depends on the creature's group (see GameData.CREATURES):
##   prey          - grazes, bolts from people
##   predator      - attacks anyone who gets too close, backs off when hurt or blinded
##   small_monster - night packs that hunt the nearest person
##   swarm         - glowing fairies that lure from a distance, then swarm. Only fire scares them.
##   stalker       - wendigo / bigfoot: hunts by sight, sound and scent, can be fooled,
##                   never enters buildings but harasses whoever is inside.
##                   The Grafton Monster is one too, but blind: it keeps to the river and hunts by sound
##                   alone (see _think_grafton).
## Story creatures (never in the random spawns, work at any hour):
##   grey          - small_monster pack that stalks, then rushes; terrified of flashlights. The first time
##                   one is badly hurt it flips over backwards, scurries off for ~6 s and comes back.
##   mothman       - flies. Set `perch` right after spawning for a sighting (sits there, takes off and is gone
##                   when someone comes close or shines a light). Without a perch it hunts: circles 8-14 m
##                   up, swoops, strikes and climbs away (STALK = circling, CHASE = swoop, ATTACK = climb-out).
##   witch         - the Hollow Witch: a white doe by day (stares, rears up, walks off), an old woman by
##                   night (follows you through the trees, lashes out up close, then is gone). Only silver
##                   hurts her: anything else passes through, she laughs and vanishes.
## Any creature: depart() (host) makes it leave and be removed after ~6 s.

enum { IDLE, WANDER, FLEE, STALK, CHASE, ATTACK, SEARCH, INVESTIGATE, HARASS, LEAP, PERIMETER, DEAD }
enum { POSE_NONE, POSE_ATTACK, POSE_PEEK, POSE_COWER, POSE_DEAD, POSE_ROAR, POSE_TUMBLE, POSE_REAR }

const GRAVITY := 20.0
const REACH_UP := 2.2          # a target this much higher (a train flatcar, a porch) is still in melee reach
const TUMBLE_LEN := 0.75
const DEPART_TIME := 6.0
const PERCH_SPOOK := 22.0      # a perched mothman takes off when someone comes this close (flat distance)

var cid := 0
var type := ""
var cfg := {}
var group := ""
var game: Game
var hp := 10.0
var max_hp := 10.0
var state := WANDER
var st := 0.0
var state_len := 5.0
var goal := Vector3.ZERO
var want_speed := 0.0
var face_point := Vector3.INF
var target_id := 0
var body_hits: Array[Area3D] = []   # the body and upper arms (see _add_body_hitboxes)
var head_hit: Area3D   # the head, for head shots (see _add_head_hitbox)
var head_r := 0.0      # the head hitbox's radius
var skull: MeshInstance3D   # two-legged monsters and the mothman: head shots are checked against this
var skull_mean := 0.0       # its average half-size: Easy's aim help pulls near-misses into the head
var lure := Vector3.INF   # (host) somewhere it walks to first, when it has nothing better to do
var _lure_t := 0.0
var seek_id := 0   # a night prowler walks toward this player until someone is close enough to chase
var awareness := {}
var last_known := Vector3.ZERO
var last_seen_t := -100.0
var exposure := 0.0
var flee_from := Vector3.ZERO
var atk_cd := 0.0
var think_t := 0.0
var harvested := false
var harv_t := 0.0           # how long ago
var _bundle: Node3D
var butcher = null          # butcher.gd, once someone starts on the body (Blood and gore on)
var arrows_in := 0           # host: arrows that hit it (skinning the body pulls them back out)
var pose := POSE_NONE
var pose_t := 0.0
var lit := false
var yaw := 0.0
var leap := {}
var harass := {}
var sound_cd := 0.0
var stuck_t := 0.0
var unstick := Vector3.INF
var unstick_t := 0.0
var last_pos := Vector3.ZERO
var flying := false
var dead_t := 0.0
var settled := false          # host: a body that has come to rest
var _looked := false          # host: and whether anyone can get to it has been seen to
var _roll := Vector3.INF      # host: where it's rolling off to, when nobody could
var relocate_cd := 20.0
var peek_head_y := 0.0
var leaving := false
var frozen := false
var burn_t := 0.0             # seconds left on fire (host)
var burn_by := 0              # who set it alight, for the kill credit
var burning := false          # on fire (everyone sees this)
var stagger_t := 0.0
var _burn_tick := 0.0
var _reveal_cd := 0.0
var _creak_t := 6.0
var _was_lit := false
var _burn_fx: Node3D
var _wounds := 0               # wounds showing on this body (Creature._add_wound); a wounded one leaves a blood trail
var _trail_d := 0.0
var drips := 0                  # drops of blood left so far (the robot checks the trail)
var _since_wound := 999.0       # a wound bleeds for a minute or so...
var _drops_left := 0            # ...and only so many drops (they share the blood splats with everything else)
var _next_drip := 1.5
var _loot_mark: Node3D          # the bouncing arrow and "$ at Mae's" label over a body with loot on it
var _glowing := false
var _depart_t := -1.0         # host: counting down to removal after depart()
var _tumbled := false         # grey: already did its "keep coming back" flip
var _tumble_t := 0.0          # everyone: time left on the flip animation

# mothman
var perch := Vector3.INF      # host sets this right after spawn_creature: sit exactly here (a sighting)
var _airborne := false        # wings spread (replicated)
var _sighting := false        # took off from its perch: flying away to be removed
var _home := Vector3.INF
var _tgt_prev := Vector3.INF
var _tgt_vel := Vector3.ZERO  # measured from positions, so riders on a moving train are led properly
var _orbit_a := 0.0
var _orbit_r := 15.0
var _orbit_dir := 1.0
var _alt := 11.0
var _low_fled := false
var _wing_k := 0.0
var _flap_amp := 0.0
var _flap_ph := 0.0
var _pitch := 0.0
var _vis_vy := 0.0
var _climb_dir := Vector3.FORWARD
var _tgt_dt := 0.0

# visuals
var model: Node3D
var rig: Dictionary
var anim_phase := 0.0
var vis_speed := 0.0
var prev_pos := Vector3.ZERO
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var has_net := false
var t := 0.0
var voice_cd := 0.0
var _howl_at := 0.0   # a coyote's next howl, the witch's next cackle (game.now)
var _crone := false   # the witch in her old-woman shape (night); replicated (net flag 64)
var tailless := false   # the Tailypo after its tail was shot off (from the campaign flags, and the "lose_tail" event)
var _hurry := false     # the Tailypo scurrying to the door of the house you're in; the Hidebehind closing in
var grabs := 0          # the Hidebehind: times it reached someone's back
var _hb_frozen := false # the Hidebehind: someone is looking at it, so it can't move
var _hb_watch := 0.0    # how long it's been stared at
var _hb_cd := 0.0       # after a grab, or being chased off: it hangs back a while
var _hb_snap := 0.0     # its next twig snap
var _hb_unseen := 0.0   # how long nobody has seen it (a grab needs a moment of that)
var _hb_hinted := 0.0   # when it last made someone look back
var _rear_cd := 5.0
var _rear_a := 0.0    # how far the white doe has risen on her back legs (radians)
var river_v := INF    # the Grafton Monster: the stretch of river it keeps to (its distance along the valley)
var heard_t := -100.0 # the Grafton Monster: game.now when it last heard someone (it can't see)
var _gf_charged := -100.0   # when it last started a charge
var trapped_t := 0.0        # host: caught in a steel trap for this long (scripts/game/traps.gd): it can't walk
# stalking from tree to tree (host), and how it moves (everyone: monster_motion.gd)
var motion: MOTION
var _tree := Vector3.INF        # the tree it's hiding behind
var _tree_r := 0.4
var _hide_t := 0.0
var _tree_sees := 3             # the sides of it with a clear view of you: 1, 2, or both (3)
var _tree_side := 1.0
var _tree_cd := 0.0
var _peek_out := false          # leaning out to look at you
var _peek_t := 0.0
var _peek_seen := 0.0           # how long someone has been looking back at it
var _slip_t := 0.0         # ducking back behind its tree
var _seen_cd := 0.0
var peeks := 0                  # times it has leaned out, and slipped back because someone looked (the robot checks)
var slips := 0
var stop_at := 0.6              # how close to its goal is close enough
var lean_side := 0.0            # everyone: which side of the tree it leans out of
var _watcher: Player            # everyone: whoever its eyes are on
var _watch_cd := 0.0
var _shine := false             # your own light is in its eyes: they throw it back at you
var _near_t := 0.0              # how long it has been stalking close by, for the breathing
var _breath_cd := 0.0
var _fin_ms := -1000            # when pose_finisher last ran, and how far into the kill it was
var _fin_frame := -1000
var _fin_t := 0.0
var _fin_was := false
var _cap: CapsuleShape3D
var _cap_at: CollisionShape3D
var deep_born := false      # spawned down in the Deep Line (set by Game._spawn_c): only these use its floor and rules


func setup(id: int, kind: String, g: Game, hp_mult: float) -> void:
	cid = id
	type = kind
	game = g
	name = "C%d" % id
	cfg = GameData.CREATURES[kind]
	group = str(cfg["group"])
	max_hp = float(cfg["hp"]) * hp_mult
	hp = max_hp
	flying = bool(cfg.get("flying", false))
	state_len = randf_range(2.0, 6.0)
	sound_cd = randf_range(4.0, 15.0)
	voice_cd = randf_range(3.0, 12.0)


## A dwarf of the Blackdamp gang (blackdamp: the bad air of old mines): the same dwarf with a green lamp on his cap
## and green eyes, not much afraid of a flashlight, and about by day too. Every computer works it out for itself
## (Game._spawn_c).
var blackdamp := false
func make_blackdamp() -> void:
	blackdamp = true
	cfg = cfg.duplicate()
	cfg["name"] = "Blackdamp dwarf"
	cfg["light_fear"] = 0.6
	cfg["night_only"] = false
	cfg["damage"] = 8.0
	if not rig.has("head"):
		return
	var head: Node3D = rig["head"]
	var green := Mats.glow(Color(0.35, 1.0, 0.45), 2.6)
	Mats.cyl(head, 0.032, 0.036, 0.05, Vector3(0, 0.1, 0.155), Mats.solid(Color(0.45, 0.33, 0.15), 0.4, 0.7), Vector3(PI * 0.5, 0, 0), 10)
	Mats.ball(head, 0.03, Vector3(0, 0.1, 0.185), green, Vector3.ONE, 8)
	for x: float in [-0.048, 0.048]:
		Mats.ball(head, 0.0125, Vector3(x, 0.011, 0.1075), green, Vector3.ONE, 8)


const BUTCHER := preload("res://scripts/game/butcher.gd")
const SCULPT := preload("res://scripts/game/sculpt.gd")
const MOTION := preload("res://scripts/game/monster_motion.gd")
const SKULL_GROW := 1.1   # a head shot may be this much bigger than the skull (eyes, jaw, a kid's aim)


## A ball round the head, for head shots (guns and arrows do GameData.HEAD_SHOT times the damage there).
## An Area3D, because shots look for areas and walking and other rays don't.
## Four-legged animals: their heads stick out past their upright capsules (shots at a deer's head went
## straight through until v0.5.2), so the ball covers the head, but not the antlers or ears, and a hit
## on it is the head shot. Two-legged monsters and the mothman: their heads are inside their capsules,
## so the rig's "skull" decides (see shot_in_head); the ball only catches the bit that pokes out.
func _add_head_hitbox() -> void:
	if not rig.has("head"):
		return
	var head: Node3D = rig["head"]
	var box := AABB()
	if rig.has("skull"):
		skull = rig["skull"]
		box = skull.transform * skull.mesh.get_aabb()
		skull_mean = (box.size.x + box.size.y + box.size.z) / 6.0
	elif str(rig.get("kind", "")) == "quad":
		box = _mesh_box(head, Transform3D.IDENTITY, true)
	if box.size == Vector3.ZERO:
		return
	head_hit = Area3D.new()
	head_hit.name = "HeadHit"
	head_hit.collision_layer = GameData.L_CREATURE
	head_hit.collision_mask = 0
	head_hit.monitoring = false
	head_hit.set_meta("creature", self)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	head_r = maxf(0.08, longest * (0.5 * SKULL_GROW if skull else 0.55))
	sh.radius = head_r
	cs.shape = sh
	cs.position = box.get_center()
	head_hit.add_child(cs)
	head.add_child(head_hit)


## The capsule it walks about in stands straight up; the body you see leans, creeps and gallops out of it. So the
## body and upper arms carry their own invisible hulls: a shot at what you can see hits (as the body: only the head
## ball and the skull make head shots).
func _add_body_hitboxes() -> void:
	body_hits.clear()
	for h: Array in _hull_plan(rig, type):
		_hull(h[0], h[1])


## Which parts get a hull, and what under each is left out.
static func _hull_plan(rig: Dictionary, type: String) -> Array:
	var plan: Array = []
	if not rig.has("body") or type in ["mothman", "fairy"]:
		return plan   # (it's all inside its capsule)
	var skip: Array = [rig.get("head"), rig.get("tail")]
	skip.append_array(rig.get("legs", []))
	skip.append_array(rig.get("arms", []))
	for w in rig.get("wings", []) + rig.get("sg_wings", []):   # (each a wing, or a list of its joints)
		if w is Array:
			skip.append_array(w)
		else:
			skip.append(w)
	var lips: Array = rig.get("lips", [])
	skip.append_array(lips)
	plan.append([rig["body"], skip])
	for l: Node3D in lips:
		plan.append([l, []])
	if type == "snallygaster":   # its beak is far longer than its skull
		plan.append([rig["head"], []])
	for a: Node3D in rig.get("arms", []):
		plan.append([a, rig.get("forearms", [])])
	return plan


## While the game loads: working the hulls out takes up to a tenth of a second for each kind, and that must not
## happen the moment one jumps out at you.
static func warm_hulls(rig: Dictionary, type: String) -> void:
	for h: Array in _hull_plan(rig, type):
		var area := Area3D.new()
		_hull_shapes(area, h[0], Transform3D.IDENTITY, h[1])
		area.free()


func _hull(at: Node3D, skip: Array) -> void:
	var area := Area3D.new()
	area.name = "BodyHit"
	area.collision_layer = GameData.L_CREATURE
	area.collision_mask = 0
	area.monitoring = false
	area.set_meta("creature", self)
	_hull_shapes(area, at, Transform3D.IDENTITY, skip)
	if area.get_child_count() == 0:
		area.free()
		return
	at.add_child(area)
	body_hits.append(area)


static var _hulls := {}   # mesh -> its hull, shared by every creature that has the mesh


static func _hull_shapes(area: Area3D, n: Node3D, xf: Transform3D, skip: Array) -> void:
	for c in n.get_children():
		if not c is Node3D or c in skip or c.has_meta("spike") or c.has_meta("fur") or c.has_meta("wound_part"):
			continue
		var cx: Transform3D = xf * (c as Node3D).transform
		var m := c as MeshInstance3D
		if m and m.visible and m.mesh and not m.mesh is CylinderMesh and m.mesh.get_aabb().get_longest_axis_size() > 0.14:
			if not _hulls.has(m.mesh):
				_hulls[m.mesh] = _hull_of(m.mesh)
			var cs := CollisionShape3D.new()
			cs.shape = _hulls[m.mesh]
			cs.transform = cx
			area.add_child(cs)
		_hull_shapes(area, c, cx, skip)


## The outermost corners of a mesh in 60 directions: a close enough skin for a bullet.
static func _hull_of(mesh: Mesh) -> ConvexPolygonShape3D:
	var pts := PackedVector3Array()
	for si in range(mesh.get_surface_count()):
		pts.append_array(mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX])
	var out := PackedVector3Array()
	for k in range(60):
		var y := 1.0 - (k + 0.5) / 30.0
		var a := k * 2.399963
		var d := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		var best := Vector3.ZERO
		var top := -INF
		for p in pts:
			var h := p.dot(d)
			if h > top:
				top = h
				best = p
		if not out.has(best):
			out.append(best)
	var sh := ConvexPolygonShape3D.new()
	sh.points = out
	return sh


func head_center() -> Vector3:
	return (head_hit.get_child(0) as Node3D).global_position


func head_radius() -> float:
	var sc := head_hit.global_basis.get_scale()
	return head_r * maxf(sc.x, maxf(sc.y, sc.z))


## Whether a shot that hit this creature `hit_dist` metres from `origin` (along `dir`, normalized) went
## into its head. `on_ball` = it hit the head ball rather than the body.
## Four-legged animals: only a hit on the ball counts, or on what lies right in front of it (a shot into the rump
## mustn't come out at the head).
## Skulls sit inside the body's capsule (a wendigo's capsule is wider than its skull), so a shot at the
## head from the side or behind meets the capsule first: the shot's line is checked against the skull,
## no further on than across the body.
func shot_in_head(on_ball: bool, origin: Vector3, dir: Vector3, hit_dist: float) -> bool:
	if head_hit == null or head_hit.collision_layer == 0:
		return false
	if skull == null:   # (the neck or a shoulder may lie just in front of the ball on that line)
		if on_ball:
			return true
		var to := head_center() - origin
		var along := to.dot(dir)
		var gap := head_radius() * head_radius() - (to - dir * along).length_squared()
		# (the Snallygaster's beak reaches far out in front of its eye: a shot on its way to the eye is an eye shot)
		var front := 1.4 if type == "snallygaster" else 0.6
		return along > 0.0 and gap > 0.0 and along - sqrt(gap) < hit_dist + (0.15 if dir.dot(global_basis.z) > 0.4 else front)
	return _skull_on_ray(origin, dir, hit_dist + head_reach())


## The ray against the skull's own (stretched) ball, grown by SKULL_GROW, entering within `max_t` metres.
func _skull_on_ray(origin: Vector3, dir: Vector3, max_t: float) -> bool:
	var inv := skull.global_transform.affine_inverse()
	var o := inv * origin
	var d := inv.basis * dir   # a point origin + t * dir is o + t * d in the skull's space
	var r := (skull.mesh as SphereMesh).radius * SKULL_GROW
	var a := d.dot(d)
	var b := o.dot(d)
	var disc := b * b - a * (o.dot(o) - r * r)
	if a <= 0.0 or disc < 0.0:
		return false
	var s := sqrt(disc)
	if (-b + s) / a < 0.0:
		return false   # behind the shooter
	return (-b - s) / a <= max_t


## How far past the point a shot first touches this creature its head can still be: across the body.
func head_reach() -> float:
	return float(cfg["radius"]) * 2.0 + 0.1


## The box round every mesh under `n`. `no_spikes` leaves out cylinders and cones (antlers, ears).
static func _mesh_box(n: Node3D, xf: Transform3D, no_spikes: bool = false) -> AABB:
	var out := AABB()
	var first := true
	for c in n.get_children():
		if not c is Node3D:
			continue
		var cx: Transform3D = xf * (c as Node3D).transform
		var b := AABB()
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			if not (c as MeshInstance3D).visible or c.has_meta("fur"):
				continue
			if no_spikes and ((c as MeshInstance3D).mesh is CylinderMesh or c.has_meta("spike")):
				continue
			b = cx * (c as MeshInstance3D).mesh.get_aabb()
		else:
			b = _mesh_box(c as Node3D, cx, no_spikes)
			if b.size == Vector3.ZERO:
				continue
		out = b if first else out.merge(b)
		first = false
	return out


func _hitbox_off() -> void:
	collision_layer = 0   # bodies don't soak up bullets or swings meant for the monster behind them
	if head_hit:
		head_hit.collision_layer = 0
	for a in body_hits:
		if is_instance_valid(a):
			a.collision_layer = 0


func _ready() -> void:
	collision_layer = GameData.L_CREATURE
	collision_mask = GameData.L_WORLD | GameData.L_BARRIER | GameData.L_GLASS | GameData.L_DOOR | (0 if flying else GameData.L_RAIL)
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = 0.5
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var r := float(cfg["radius"])
	cap.radius = r
	cap.height = maxf(float(cfg["height"]), r * 2.0 + 0.01)
	cs.shape = cap
	cs.position = Vector3(0, cap.height * 0.5, 0)
	add_child(cs)
	_cap = cap
	_cap_at = cs
	SCULPT.show_blood(Settings.blood)
	if group == "witch":
		_crone = game.daylight < 0.35 or game.flags.has("witch_skin")
	rig = Models.creature("witch_crone" if _crone else type, cid)
	Mats.off_decals(rig["root"])
	model = rig["root"]
	add_child(model)
	motion = MOTION.new(rig, "witch_crone" if _crone else type, cid)
	motion.settle()
	if type == "tailypo":
		# while its tail lies in the woods or someone has it, every Tailypo is the one that lost it
		tailless = game.flags.has("tail_at") or game.flags.has("tailypo_tail")
		(rig["tail"] as Node3D).visible = not tailless
	_add_head_hitbox()
	_add_body_hitboxes()
	net_pos = global_position
	prev_pos = global_position
	last_pos = global_position
	yaw = randf() * TAU


## A body that has come to rest needs a look only now and then (there can be a lot of them): its arrow keeps bobbing if
## you're near, and that's all. True: nothing else to do this frame.
func _at_rest(delta: float) -> bool:
	if state != DEAD or butcher != null or harvested or _bundle != null or finishing or _lain < 8.0 \
			or (multiplayer.is_server() and (not settled or not _looked or _roll != Vector3.INF)):
		_nap = 0.0
		return false
	_nap += delta
	if (Engine.get_physics_frames() + cid) % 12 == 0:
		return false
	t += delta
	if _loot_mark and game.local_player and global_position.distance_squared_to(game.local_player.global_position) < 3600.0:
		_bob_mark()
	return true


var _lain := 0.0      # how long it has lain there
var _nap := 0.0       # time gone by since the last proper look


func _physics_process(delta: float) -> void:
	if _at_rest(delta):
		return
	if _nap > 0.0:
		t += delta - _nap      # (_at_rest has moved it on already)
		delta = _nap
		_nap = 0.0
	t += delta
	if multiplayer.is_server():
		if _depart_t >= 0.0 and state != DEAD:
			_depart_t -= delta
			if _depart_t <= 0.0:
				_depart_t = -1.0
				game.remove_creature(cid)
				return
		if state == DEAD:
			_dead_tick(delta)
		elif finishing:
			if burn_t > 0.0:   # on fire while it has hold of you: it hurts, and it lets go sooner
				burn_t -= delta
				var burnt := GameData.BURN_DPS_CREATURE * (2.0 if type == "wendigo" else 1.0) * delta
				hp -= burnt
				if hp <= 0.0:
					_die(burn_by)
				else:
					_shot_off(burnt)
		elif not frozen:
			_ai(delta)
		burning = burn_t > 0.0 and state != DEAD   # so `burning` reads the same on the host as on clients
	elif not finishing:
		_puppet(delta)
	if finishing:
		_finish_tick(delta)
		return
	_animate(delta)


# ------------------------------------------------------------ finishing someone off (death_scene.gd)
const FINISH_LEN := 4.2
var finishing := false      # it has hold of someone (everyone knows; the host's brain waits)
var finish_t := 0.0
var finish_at := Vector3.ZERO
var finish_pid := 0
var _finish_hurt := 0.0     # host: how much it's been hurt meanwhile; enough and it lets go


func can_finish() -> bool:
	return state != DEAD and not finishing and float(cfg.get("damage", 0.0)) > 0.0 and float(cfg["height"]) >= 0.5


## Host: hurt while it has hold of someone; enough and it lets go.
func _shot_off(dmg: float) -> void:
	if not finishing or hp <= 0.0:
		return
	_finish_hurt += dmg
	if _finish_hurt > max_hp * 0.12:   # get off them!
		game._finisher_stop.rpc(cid)
		game.announce("It let go!", Color(0.6, 1.0, 0.6))


## How far in front of the person it stands.
func finisher_reach() -> float:
	if finisher_style() == "maul":   # (on all fours: its head is well in front of its feet)
		return clampf(0.4 + float(cfg["height"]) * 0.95, 0.9, 1.7)
	return clampf(0.55 + float(cfg["height"]) * 0.28, 0.75, 1.35)


func start_finisher(at: Vector3, face: float, pid: int) -> void:
	finishing = true
	finish_t = 0.0
	finish_at = at
	finish_pid = pid
	_finish_hurt = 0.0
	_depart_t = -1.0
	if global_position.distance_to(at) > 6.0:   # (it had already slipped away before word came that you were down)
		global_position = at - Vector3(sin(face), 0, cos(face))
	yaw = face
	net_yaw = face
	net_pos = at
	velocity = Vector3.ZERO


func stop_finisher() -> void:
	if not finishing:
		return
	finishing = false
	prev_pos = global_position
	pose = POSE_NONE
	if multiplayer.is_server() and state != DEAD:
		atk_cd = 2.5
		target_id = 0
		goal = global_position + Vector3(sin(yaw), 0, cos(yaw)) * -18.0   # off it goes, back the way it came
		_set_state(WANDER, 6.0)
		# (gone, near where it happened: not if they've already woken up in town, or it would turn up there)
		var v: Player = game.players.get(finish_pid)
		var here := v != null and v.global_position.distance_to(global_position) < 15.0
		if group == "witch" and here:
			_vanish()
		elif group == "hidebehind":
			_hb_cd = randf_range(15.0, 25.0)
			if here:
				_hb_slip(25.0, 35.0)


func _finish_tick(delta: float) -> void:
	finish_t += delta
	var k := 1.0 - exp(-11.0 * delta)
	# it stands back for a moment, then comes at you
	var rear := finish_at - Vector3(sin(yaw), 0, cos(yaw)) * 1.0 * (1.0 - smoothstep(0.22, 0.6, finish_t))
	global_position = global_position.lerp(rear, k)
	prev_pos = global_position
	rotation.y = lerp_angle(rotation.y, yaw, k)
	if state == DEAD or finish_t >= (float(MOTION.OWN[motion.type][0]) + 0.1 if MOTION.OWN.has(motion.type) else FINISH_LEN):
		stop_finisher()
		return
	_animate(delta)
	if Settings.blood:   # (Blood off here: it only stands over them, see death_scene.gd's `gentle`)
		pose_finisher(finish_t)


# ------------------------------------------------------------ server brain
func _ai(delta: float) -> void:
	st += delta
	atk_cd -= delta
	sound_cd -= delta
	think_t -= delta
	relocate_cd -= delta
	if pose_t > 0.0:
		pose_t -= delta
		if pose_t <= 0.0:
			pose = POSE_NONE
	stagger_t -= delta
	_reveal_cd -= delta
	if burn_t > 0.0:
		_burn(delta)
		if state == DEAD:
			return
	if type == "mothman":
		_moth_ai(delta)
		return
	if group == "hidebehind":
		_hb_frame(delta)
	# the old woman by night, the doe by day; with her white skin taken, she can only be the old woman
	if group == "witch" and (game.flags.has("witch_skin") or game.daylight < (0.4 if _crone else 0.3)) != _crone:
		_set_form(not _crone)
		_event("change")
	# daylight burns the night creatures off: keep running from people until out of sight and despawned
	if bool(cfg.get("night_only", false)) and game.daylight > 0.55 and state != FLEE and not World.is_deep(global_position):
		if not leaving:
			leaving = true
			game.despawn_later(self)
		_start_flee(_nearest_player_pos(), 30.0)
	# told to leave (depart): keep running from people until the timer removes it
	if _depart_t >= 0.0 and state != FLEE:
		_start_flee(_nearest_player_pos(), 30.0)
	var hostile := group != "prey" and group != "tailypo"   # (the Tailypo never bites: it may follow you into town)
	if not hostile and state != FLEE and game.fire.burning_at(global_position, 8.0).size() > 0:
		_start_flee(game.fire.burning_at(global_position, 8.0)["pos"], 6.0)
	if hostile and state != LEAP and state != FLEE:
		var fz := game.fire_zone_at(global_position, 1.0)
		if not fz.is_empty():
			_start_flee(fz["pos"], 3.5)
		elif game.world.in_town(global_position, 2.0) and not _passing_town():
			# run all the way out past the edge of town, not just a few steps
			var tn: Array = game.world.town_near(global_position)
			var tc: Vector3 = tn[0]
			var out := global_position - tc
			out.y = 0.0
			_start_flee(tc, 12.0)
			goal = tc + out.normalized() * (float(tn[1]) + 16.0)
	# a flashlight in the eyes
	var fear := float(cfg.get("light_fear", 0.0)) * float(game.diff.get("light_fear", 1.0))
	if tailless:
		fear = 0.0   # the Tailypo wants its tail too much to be scared off by a flashlight
	lit = false
	if fear > 0.0 and state != FLEE and state != LEAP:
		var lo := game.light_on(self)
		lit = int(lo["count"]) > 0
		if lit and not _was_lit and group == "stalker" and _reveal_cd <= 0.0:
			_reveal_cd = 25.0
			_event("revealed", int(lo["pid"]))
		_was_lit = lit
		if lit:
			exposure += delta * fear * int(lo["count"])
			if exposure >= 1.0:
				exposure = 0.0
				if group == "witch":
					if _crone:
						_event("shriek")
						_vanish()
				else:
					_start_flee(lo["from"], float(cfg.get("flee_time", 5.0)) if cfg.has("flee_time") else 5.0)
					_event("shriek")
		else:
			exposure = maxf(0.0, exposure - delta * 0.5)
	if think_t <= 0.0:
		think_t = 0.2
		_think()
	_act(delta)
	_move(delta)


func _event(ev: String, data: Variant = null) -> void:
	game.creature_event(cid, ev, data)


func _set_state(s: int, length: float = 5.0) -> void:
	state = s
	st = 0.0
	state_len = length
	face_point = Vector3.INF


func _start_flee(from: Vector3, duration: float) -> void:
	flee_from = from
	harass = {}
	leap = {}
	_set_state(FLEE, duration)
	var away := global_position - from
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(randf() - 0.5, 0, randf() - 0.5)
	goal = global_position + away.normalized() * 28.0
	var dp = game.world.deep
	if dp and World.is_deep(global_position):
		# down in the Deep Line "straight away" is usually into the rock: out of the lamp room, or somewhere further off
		if dp.in_safe(global_position, 3.0):
			goal = dp.safe_exit(global_position)
		else:
			var fp: Vector3 = dp.flee_point(global_position, from)
			if fp != Vector3.INF:
				goal = fp
	elif game.world.gorge and not flying and type != "grafton" and game.world.gorge.blocked(global_position, goal):
		goal = game.world.gorge.away(global_position, from, 28.0)   # (not over the edge)
	if type == "deer" or type == "squirrel":
		_event("bolt")


func _nearest_player_pos() -> Vector3:
	var p := game.nearest_player(global_position, false)
	return p.global_position if p else global_position + Vector3(1, 0, 0)


func _target() -> Player:
	return game.players.get(target_id) as Player


func _think() -> void:
	if type == "grafton":
		_think_grafton()   # (a stalker, but blind: it hunts by sound alone)
		return
	match group:
		"prey": _think_prey()
		"predator": _think_predator()
		"small_monster", "swarm": _think_pack()
		"stalker": _think_stalker()
		"witch": _think_witch()
		"tailypo": _think_tailypo()
		"hidebehind": _think_hidebehind()


func _think_prey() -> void:
	if state == FLEE:
		return
	var threat := game.prey_threat(self)
	if threat != Vector3.INF:
		_start_flee(threat, randf_range(4.0, 7.0))
		return
	if state == IDLE and st > state_len:
		_set_state(WANDER, randf_range(6.0, 12.0))
		var p := game.world.random_point(global_position, 6.0, 18.0)
		goal = p if p != Vector3.INF else global_position
	elif state == WANDER and (st > state_len or _flat_dist(goal) < 1.0):
		_set_state(IDLE, randf_range(2.0, 7.0))


func _think_predator() -> void:
	if state == FLEE:
		return
	var p := game.nearest_player(global_position, true)
	var d := p.global_position.distance_to(global_position) if p else INF
	if state == CHASE or state == ATTACK:
		var tp := _target()
		if tp == null or not tp.alive() or tp.in_building or _in_lamp_room(tp) or st > 18.0 or tp.global_position.distance_to(global_position) > float(cfg["aggro"]) * 3.0:
			_set_state(WANDER, randf_range(5.0, 10.0))
		return
	var aggro := float(cfg["aggro"])
	if p:
		aggro *= GameData.stealth_mult(p.summary)
		if p.crouching:
			aggro *= 0.6
		if p.sprinting:
			aggro *= 1.3
	if p and d < aggro and not p.in_building and not _in_lamp_room(p):
		target_id = p.peer_id
		_set_state(CHASE, 18.0)
		_event("roar" if type == "bear" else ("growl" if type == "coyote" else "hiss"))
		return
	if type == "coyote" and game.daylight < 0.35 and game.now > _howl_at:
		_howl_at = game.now + randf_range(25.0, 60.0)
		_event("howl")
	_wander_tick(10.0, 25.0)


func _think_pack() -> void:
	if state == FLEE or state == HARASS or state == LEAP:
		return
	var p := game.nearest_player(global_position, true)
	if p == null:
		_wander_tick(10.0, 30.0)
		return
	var d := p.global_position.distance_to(global_position)
	if d > float(cfg["aggro"]) * 1.6:
		if not _seek():
			_wander_tick(10.0, 30.0)
		return
	target_id = p.peer_id
	# down in the Deep Line the dancing lights can't cross cold iron: whoever stands on the rails, they only circle
	if _iron_safe(p):
		if state != STALK:
			_set_state(STALK, randf_range(3.0, 6.0))
			if randf() < 0.5:
				_event("chime")
		return
	if p.in_building:
		var b := game.world.building_at(p.global_position + Vector3.UP * 0.5)
		if b:
			_start_harass(b)
			return
	# fairies lure from a distance; greys creep round to flank you before they rush in
	if (group == "swarm" or type == "grey") and d > 9.0 and state != CHASE:
		if state != STALK:
			_set_state(STALK, randf_range(6.0, 14.0) if group == "swarm" else randf_range(4.0, 9.0) / game.aggression)
			if randf() < 0.5:
				_event("chime" if group == "swarm" else "chitter")
		elif st > state_len:
			_set_state(CHASE, 12.0)
		return
	if state != CHASE and state != ATTACK:
		_set_state(CHASE, 25.0)
		if group == "small_monster":
			_event("cackle")


## Someone in the Deep Line's lit lamp room: like someone indoors up top, the animals leave them be.
func _in_lamp_room(p: Player) -> bool:
	return game.world.deep != null and game.world.deep.in_safe(p.global_position, 1.0)


## A dancing light's target standing on the iron rails down in the Deep Line: it can't touch them.
func _iron_safe(p: Player) -> bool:
	if group != "swarm" or p == null:
		return false
	if Settings.part2 and game.ride_on and (p.riding or p.net_ride):
		return true   # (Cryptid Forest 2: the dancing lights can't touch anyone on the iron train)
	return game.world.deep != null and game.world.deep.on_iron(p.global_position)


## Night prowlers walk to the edge of town toward the player they were sent after. Once that player
## leaves town they give up and go back to wandering, so they don't track anyone through the woods.
func _seek() -> bool:
	var sp: Player = game.players.get(seek_id)
	if sp == null or not sp.alive() or not game.world.in_town(sp.global_position, 12.0):
		seek_id = 0
		return false
	if state != WANDER:
		_set_state(WANDER, 8.0)
	goal = sp.global_position
	return true


func _wander_tick(rmin: float, rmax: float) -> void:
	if state != WANDER and state != IDLE:
		_set_state(WANDER, randf_range(6.0, 12.0))
	if lure != Vector3.INF:   # something drew it this way (hunt.gd): it comes to have a look, then wanders as ever
		_lure_t += 0.2   # (it thinks five times a second)
		if _flat_dist(lure) < 5.0 or _lure_t > 80.0:
			lure = Vector3.INF
		else:
			if state != WANDER:
				_set_state(WANDER, 12.0)
			st = minf(st, state_len * 0.5)
			goal = lure
			return
	if st > state_len or _flat_dist(goal) < 1.5 or goal == Vector3.ZERO:
		_set_state(WANDER, randf_range(6.0, 12.0))
		var p := game.world.random_point(global_position, rmin, rmax)
		goal = p if p != Vector3.INF else global_position


# ---------- stalkers: sight, hearing, scent
func _sight(p: Player) -> float:
	if not p.alive() or p.in_building:
		return 0.0
	var to := p.eye_pos() - (global_position + Vector3(0, float(cfg["height"]) * 0.9, 0))
	var d := to.length()
	var range_m := float(cfg.get("sight", 30.0)) * game.visibility * float(game.diff.get("sight", 1.0))
	if p.light_on():
		range_m *= 1.9
	if p.torch_lit:
		range_m *= 1.6
	if p.crouching:
		range_m *= 0.5
	if p.hidden:
		range_m *= 0.3
	range_m *= GameData.stealth_mult(p.summary)
	if d > range_m:
		return 0.0
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var flat := Vector3(to.x, 0.0, to.z).normalized()
	if d > 6.0 and fwd.dot(flat) < 0.25:
		return 0.0
	if not game.line_of_sight(global_position + Vector3(0, float(cfg["height"]) * 0.9, 0), p.eye_pos()):
		return 0.0
	return 1.6 - d / range_m


func _hearing(p: Player) -> float:
	if not p.alive():
		return 0.0
	var radius := 6.0
	if p.sprinting:
		radius = 18.0
	elif p.crouching:
		radius = 1.5
	if p.in_water:
		radius = maxf(radius, 10.0)
	var spd := p._speed if not p.is_local else Vector2(p.velocity.x, p.velocity.z).length()
	if spd < 0.4:
		return 0.0
	radius *= float(cfg.get("hearing", 1.0)) * GameData.stealth_mult(p.summary)
	return 0.35 if p.global_position.distance_to(global_position) < radius else 0.0


func _think_stalker() -> void:
	if state == FLEE or state == LEAP:
		return
	# perception
	var best_id := 0
	var best := 0.0
	for id in game.players:
		var p: Player = game.players[id]
		var a := float(awareness.get(id, 0.0))
		var s := _sight(p)
		var h := _hearing(p)
		if s > 0.0:
			a += s * 0.25
			if a > 0.3:
				last_known = p.global_position
		if h > 0.0:
			a += h * 0.2
			if a > 0.3:
				last_known = p.global_position
		if s <= 0.0 and h <= 0.0:
			a -= 0.03
		a = clampf(a, 0.0, 1.5)
		awareness[id] = a
		if s > 0.0 and a >= 1.0:
			if state != CHASE and state != ATTACK and state != STALK and state != HARASS:
				_event("spotted", id)
			last_known = p.global_position
			last_seen_t = game.now
		if a > best:
			best = a
			best_id = id
	if best_id != 0 and best >= 0.3:
		target_id = best_id
	var tp := _target()
	if state == HARASS:
		if tp == null or not tp.in_building:
			harass = {}
			_set_state(SEARCH if tp else WANDER, 12.0)
			if tp:
				last_known = tp.global_position
		return
	if tp and tp.in_building and float(awareness.get(target_id, 0.0)) >= 0.5:
		var b := game.world.building_at(tp.global_position + Vector3.UP * 0.5)
		if b:
			_start_harass(b)
			return
	if tp and not game.fire_zone_at(tp.global_position, 3.0).is_empty() and best >= 1.0:
		if state != PERIMETER:
			_set_state(PERIMETER, randf_range(10.0, 20.0))
		return
	match state:
		WANDER, IDLE:
			if best >= 1.0:
				_set_state(STALK, randf_range(6.0, 13.0) / game.aggression)
			elif best >= 0.3 and last_known != Vector3.ZERO:
				_set_state(INVESTIGATE, 12.0)
				goal = last_known
			else:
				_roam()
		INVESTIGATE:
			if best >= 1.0:
				_set_state(STALK, randf_range(5.0, 10.0) / game.aggression)
			elif _flat_dist(goal) < 2.5 or st > state_len:
				_set_state(SEARCH, 8.0)
		STALK:
			if tp == null or best < 0.5:
				_set_state(SEARCH, 12.0)
			elif st > state_len or tp.global_position.distance_to(global_position) < 9.0:
				_set_state(CHASE, 20.0)
				_event("howl" if type == "wendigo" else "roar")
				if tp.global_position.distance_to(global_position) < 14.0:
					_event("lunge", tp.peer_id)
		CHASE:
			if tp == null or not tp.alive():
				_set_state(WANDER, 5.0)
			elif game.now - last_seen_t > 3.5:
				_set_state(SEARCH, 14.0)
		SEARCH:
			if best >= 1.0:
				_set_state(CHASE, 20.0)
			elif st > state_len:
				_set_state(WANDER, 8.0)
		PERIMETER:
			if tp == null or game.fire_zone_at(tp.global_position, 3.0).is_empty():
				_set_state(CHASE if best >= 1.0 else SEARCH, 12.0)
			elif st > state_len:
				_set_state(WANDER, 8.0)


func _roam() -> void:
	if st < state_len and _flat_dist(goal) > 2.0 and goal != Vector3.ZERO:
		return
	_set_state(WANDER, randf_range(10.0, 18.0))
	var p := game.nearest_player(global_position, true)
	if p == null:
		goal = global_position
		return
	var d := p.global_position.distance_to(global_position)
	# The wendigo relocates unseen to somewhere behind whoever it is hunting.
	if type == "wendigo" and d > 70.0 and relocate_cd <= 0.0 and trapped_t <= 0.0:
		relocate_cd = 40.0
		var behind := p.global_position - p.look_dir() * 38.0
		var rp := game.world.random_point(behind, 0.0, 8.0)
		var rnp := game.nearest_player(rp, true) if rp != Vector3.INF else null
		if rnp and rnp.global_position.distance_to(rp) > 25.0:
			global_position = rp
			return
	var around := game.world.random_point(p.global_position, 22.0, 45.0)
	goal = around if around != Vector3.INF else p.global_position


## A sound somewhere: gunshot, thrown rock, footsteps on a porch...
func hear_noise(pos: Vector3, radius: float) -> void:
	if state == DEAD or state == FLEE or type == "mothman":
		return
	if type == "grafton":
		_grafton_noise(pos, radius)
		return
	var d := pos.distance_to(global_position)
	match group:
		"prey":
			if d < radius * 1.2:
				_start_flee(pos, randf_range(4.0, 8.0))
		"stalker":
			if d < radius * float(cfg.get("hearing", 1.0)) and state != CHASE and state != ATTACK and state != HARASS:
				_set_state(INVESTIGATE, 15.0)
				goal = pos
				last_known = pos
		"predator":
			if d < radius * 0.5 and state == WANDER:
				goal = pos


# ---------- per-frame behaviour
func _act(delta: float) -> void:
	var tp := _target()
	want_speed = float(cfg["walk"])
	stop_at = 0.6
	if state != STALK and _tree != Vector3.INF:
		_leave_tree()
	match state:
		IDLE:
			want_speed = 0.0
			goal = global_position
		WANDER:
			want_speed = float(cfg["walk"]) * (3.5 if _hurry else (2.0 if lure != Vector3.INF else 1.0))
		FLEE:
			want_speed = float(cfg["run"]) * 1.05
			if stagger_t <= 0.0:
				face_point = Vector3.INF   # (a tumbling grey faces the shooter until it lands)
			if _flat_dist(goal) < 1.5:
				st = state_len + 0.01
			if st > state_len:
				_set_state(WANDER, 4.0)   # a leaving night creature flees again next frame
		INVESTIGATE:
			want_speed = float(cfg["walk"]) * 1.4
		SEARCH:
			want_speed = float(cfg["walk"]) * 1.2
			# follow the scent trail unless it was broken by running water
			if _flat_dist(goal) < 2.0 or goal == Vector3.ZERO:
				var crumb := game.trail_after(target_id, last_seen_t)
				if not crumb.is_empty():
					goal = crumb["pos"]
					last_seen_t = float(crumb["t"])
				else:
					var rp := game.world.random_point(last_known, 3.0, 12.0)
					goal = rp if rp != Vector3.INF else last_known
		STALK:
			if tp:
				want_speed = float(cfg["walk"]) * 1.3
				# unseen, it snaps twigs and creaks branches out in the dark
				_creak_t -= delta
				if _creak_t <= 0.0 and group == "stalker":
					_creak_t = randf_range(4.0, 9.0)
					_event("creak")
				var side := Vector3(cos(cid * 1.7 + t * 0.15), 0, sin(cid * 1.7 + t * 0.15))
				var dist := 16.0 if group == "stalker" else (13.0 if group == "witch" else 10.0)
				goal = tp.global_position + (side - tp.look_dir() * 0.8).normalized() * dist
				face_point = tp.global_position
				if group == "stalker":
					_stalk(delta, tp)
		CHASE:
			if tp and tp.alive():
				want_speed = float(cfg["run"]) * (0.92 + 0.08 * game.aggression)
				if group == "stalker" and game.now - last_seen_t > 0.5:
					goal = last_known
				else:
					goal = tp.global_position
					last_known = goal
				var d := _reach_dist(tp.global_position)
				# (the blind Grafton Monster only swings at someone it heard a moment ago: keep still and it misses you)
				if _iron_safe(tp):
					_set_state(STALK, 4.0)
				elif d < float(cfg["attack_range"]) and atk_cd <= 0.0 and not tp.in_building and (type != "grafton" or game.now - heard_t < 0.8):
					_set_state(ATTACK, 0.45)
					pose = POSE_ATTACK
					pose_t = 0.5
					_event("attack")
			else:
				_set_state(WANDER, 4.0)
		ATTACK:
			want_speed = 0.6
			if tp:
				face_point = tp.global_position
				goal = tp.global_position
			if st >= 0.35 and atk_cd <= 0.0:
				atk_cd = float(cfg["attack_cd"])
				if tp and tp.alive() and not tp.in_building and not _iron_safe(tp) and _reach_dist(tp.global_position) < float(cfg["attack_range"]) + 0.9:
					game.damage_player(target_id, float(cfg["damage"]) * game.difficulty, global_position, float(cfg.get("knockback", 0.0)), cid)
					if finishing:
						return
				if group == "witch":
					_vanish()
					return
				_set_state(CHASE, 15.0)
		PERIMETER:
			if tp:
				var fz := game.fire_zone_at(tp.global_position, 3.0)
				if not fz.is_empty():
					var c: Vector3 = fz["pos"]
					# round the edge of the light it goes, and every few seconds it stops there and looks at you
					var ang := atan2(global_position.z - c.z, global_position.x - c.x) + (0.35 if fmod(st, 7.0) < 3.5 else 0.0)
					var r := float(fz["r"]) + 5.0
					goal = c + Vector3(cos(ang) * r, 0, sin(ang) * r)
					face_point = tp.global_position
		HARASS:
			_harass_tick(delta)
		LEAP:
			_leap_tick(delta)
	# swarms keep circling at a distance while they lure
	if group == "swarm" and state == STALK and tp:
		var ang2 := t * 0.6 + cid
		goal = tp.global_position + Vector3(cos(ang2), 0, sin(ang2)) * (4.5 if _iron_safe(tp) else 11.0)
	if sound_cd <= 0.0:
		sound_cd = randf_range(12.0, 30.0)
		if group == "stalker" and (state == STALK or state == WANDER) and randf() < 0.6:
			_event("howl" if type == "wendigo" else "growl")
		elif type == "grey" and state != FLEE and randf() < 0.7:
			_event("chitter")


# ---------- stalking from tree to tree
## Works out where a stalker goes while it's watching someone: behind a tree, out to one side for a look, and
## back when they look at it. With no tree about it stands at the edge of their flashlight's beam. How long it
## stalks and when it attacks are unchanged (_think_stalker).
func _stalk(delta: float, tp: Player) -> void:
	_tree_cd -= delta
	if _tree != Vector3.INF:
		var far := Vector2(_tree.x - tp.global_position.x, _tree.z - tp.global_position.z).length()
		if far < 9.5 or far > 26.0:
			_leave_tree()
	if _tree == Vector3.INF and _tree_cd <= 0.0:
		_tree_cd = 1.2
		_find_tree(tp)
	if _tree == Vector3.INF:
		# not one step into the beam: it stands just outside it, looking in
		if tp.light_on() and not lit:
			var to := global_position - tp.eye_pos()
			if to.length() < 34.0 and tp.look_dir().dot(to.normalized()) > 0.8:
				want_speed = 0.0
		return
	var away := _tree - tp.global_position
	away.y = 0.0
	away = away.normalized()
	var side := Vector3(-away.z, 0.0, away.x) * _tree_side
	var r := float(cfg["radius"])
	goal = _tree + away * (_tree_r + r + 0.12)
	if _peek_out:
		goal = _tree + away * (_tree_r * 0.5 + r) + side * (_tree_r + r * 0.7)
	goal.y = global_position.y
	stop_at = 0.14
	var d := _flat_dist(goal)
	goal = _round_tree(goal, r)
	_slip_t -= delta
	if _slip_t > 0.0:   # ducking back, fast, light on it or not
		want_speed = float(cfg["walk"]) * (2.2 if not lit else 5.0)
	if d < stop_at:
		want_speed = 0.0
	_peek_t -= delta
	_seen_cd -= delta
	if _peek_out or d < 0.3:
		_hide_t = 0.0
	else:   # not behind it yet: no looking out before it's hidden (unless something keeps it from getting there)
		_hide_t += delta
		if d > 1.6 or _hide_t < 3.0:
			_peek_t = maxf(_peek_t, 1.0)
			return
	if _peek_out:
		if _seen_cd <= 0.0:   # does anyone see it? (ten times a second)
			_seen_cd = 0.1
			_peek_seen = _peek_seen + 0.1 if _hb_seen_at(global_position) else maxf(0.0, _peek_seen - 0.05)
		if _peek_seen > 0.7:   # looked at for a moment: back it goes
			slips += 1
			_peek_out = false
			_peek_seen = 0.0
			_peek_t = randf_range(1.2, 2.6)
			_slip_t = 0.8
			_event("caught", tp.peer_id)
		elif _peek_t <= 0.0:
			_peek_out = false
			_peek_t = randf_range(0.8, 2.0)
			_event("lean", 0.0)
	elif _peek_t <= 0.0:   # and out again, often on the other side
		_tree_side = _a_side()
		peeks += 1
		_peek_out = true
		_peek_seen = 0.0
		_peek_t = randf_range(2.5, 5.0)
		_event("lean", _tree_side)


## Its own trunk stands between it and where it's going: a point beside the trunk to go by first.
func _round_tree(to: Vector3, r: float) -> Vector3:
	var a := Vector2(global_position.x, global_position.z)
	var b := Vector2(to.x, to.z)
	var c := Vector2(_tree.x, _tree.z)
	var way := b - a
	var l := way.length()
	if l < 0.05:
		return to
	way /= l
	var along := (c - a).dot(way)
	if along <= 0.0 or along >= l:
		return to
	var off := a + way * along - c   # from the trunk to the nearest point of the way there
	var clear := _tree_r + r + 0.06
	if off.length() >= clear:
		return to
	var n := off.normalized() if off.length() > 0.03 else Vector2(-way.y, way.x)
	var by := c + n * (clear + 0.3)
	return Vector3(by.x, to.y, by.y)


func _leave_tree() -> void:
	_tree = Vector3.INF
	_tree_cd = 0.6
	_peek_seen = 0.0
	if _peek_out:
		_peek_out = false
		_event("lean", 0.0)


static var _tree_q: PhysicsShapeQueryParameters3D


## The best tree to watch `tp` from: 11-19 m from them, not far to go, and rather out of the way they're looking.
func _find_tree(tp: Player) -> void:
	if deep_born or game.ride_on:
		return
	if _tree_q == null:
		_tree_q = PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 11.0
		_tree_q.shape = ball
		_tree_q.collision_mask = GameData.L_WORLD
	_tree_q.transform = Transform3D(Basis.IDENTITY, global_position.lerp(goal, 0.4) + Vector3.UP * 1.5)
	var best := INF
	var r := float(cfg["radius"])
	var look := tp.look_dir()
	for hit in get_world_3d().direct_space_state.intersect_shape(_tree_q, 48):
		var b := hit["collider"] as StaticBody3D
		if b == null:
			continue
		var cs := b.shape_owner_get_owner(b.shape_find_owner(int(hit["shape"]))) as CollisionShape3D
		var trunk := cs.shape as CylinderShape3D if cs else null
		if trunk == null or trunk.height < 5.0 or trunk.radius < 0.16:   # (only trees are tall cylinders)
			continue
		if absf(cs.global_basis.y.normalized().y) < 0.9:   # (... and long fallen logs: nothing hides behind one)
			continue
		var at := cs.global_position
		var to := at - tp.global_position
		to.y = 0.0
		var d := to.length()
		if d < 11.0 or d > 19.0 or game.world.in_town(at, 3.0) or not game.fire_zone_at(at, 2.0).is_empty():
			continue
		var score := _flat_dist(at) + (5.0 if look.dot(to / d) > 0.8 else 0.0) - minf(trunk.radius, 0.6) * 8.0
		if score >= best:
			continue
		# from which side of it can it look at you (and you at it)? A tree with neither is a poor one
		var away := to / d
		var sees := 0
		for s: int in [1, 2]:
			var out := at + away * (trunk.radius * 0.5 + r) + Vector3(-away.z, 0.0, away.x) * (trunk.radius + r * 0.7) * (1.0 if s == 1 else -1.0)
			out.y = game.world.terrain.sample(out.x, out.z) + float(cfg["height"]) * 0.75
			if game.line_of_sight(tp.eye_pos(), out):
				sees |= s
		if sees == 0:
			score += 12.0
		if score < best:
			best = score
			_tree = at
			_tree_r = trunk.radius
			_tree_sees = sees
	if _tree != Vector3.INF:
		_tree_side = _a_side()
		_peek_out = false
		_peek_t = randf_range(0.3, 1.2)


## Which side of its tree to lean out of: one with a clear view of you, if it has any.
func _a_side() -> float:
	if _tree_sees == 1 or _tree_sees == 2:
		return 1.0 if _tree_sees == 1 else -1.0
	return 1.0 if randf() < 0.5 else -1.0


# ---------- harassing a building
func _start_harass(b: Building) -> void:
	var kinds: Array = cfg.get("harass", ["door"])
	if group == "swarm":
		kinds = ["window"]
	elif group == "small_monster" and not cfg.has("harass"):
		kinds = ["door", "door", "window"]
	var kind: String = kinds[randi() % kinds.size()]
	if b.windows.is_empty() and kind == "window":
		kind = "door"
	harass = {"b": b, "kind": kind, "phase": "approach", "t": 0.0, "act": 0.0}
	match kind:
		"window":
			var spot := b.window_spot(randi() % b.windows.size())
			harass["spot"] = spot
			goal = spot["stand"]
		"door":
			var spot := b.door_spot()
			harass["spot"] = spot
			goal = spot["stand"]
		"roof":
			var spot := b.roof_spot()
			harass["spot"] = spot
			goal = spot["approach"]
	_set_state(HARASS, 40.0)


func _harass_tick(delta: float) -> void:
	if harass.is_empty():
		_set_state(WANDER, 4.0)
		return
	if trapped_t > 0.0:   # caught in a steel trap on the way to the cabin: no peeking, scratching or roof
		return
	var b: Building = harass["b"]
	var spot: Dictionary = harass["spot"]
	harass["t"] = float(harass["t"]) + delta
	want_speed = float(cfg["walk"]) * 1.5
	match str(harass["phase"]):
		"approach":
			if _flat_dist(goal) < 1.0 or float(harass["t"]) > 16.0:
				harass["phase"] = "act"
				harass["act"] = 0.0
				harass["tick"] = 0.0
				match str(harass["kind"]):
					"window":
						global_position = spot["peek"]
						face_point = global_position + (spot["face"] as Vector3) * 3.0
						peek_head_y = float(spot["head_y"])
						pose = POSE_PEEK
						pose_t = 6.0
						_event("peek", [b.bid, peek_head_y])
					"door":
						face_point = global_position + (spot["face"] as Vector3) * 3.0
					"roof":
						_start_leap(spot["top"], 0.9, "roof")
		"act":
			want_speed = 0.0
			harass["act"] = float(harass["act"]) + delta
			harass["tick"] = float(harass["tick"]) - delta
			match str(harass["kind"]):
				"window":
					if float(harass["act"]) > 5.5:
						pose = POSE_NONE
						_end_harass_act()
				"door":
					if float(harass["tick"]) <= 0.0:
						harass["tick"] = 1.2
						_event("scratch", b.bid)
						pose = POSE_ATTACK
						pose_t = 0.4
					if float(harass["act"]) > 6.0:
						_end_harass_act()
		"roof":
			want_speed = 0.0
			harass["act"] = float(harass["act"]) + delta
			harass["tick"] = float(harass["tick"]) - delta
			if float(harass["tick"]) <= 0.0:
				harass["tick"] = randf_range(0.7, 1.1)
				_event("thump", b.bid)
				global_position += b.global_basis * Vector3(randf_range(-0.3, 0.3), 0, 0)
			if float(harass["act"]) > 6.5:
				_start_leap(spot["down"], 0.8, "cool")
		"cool":
			want_speed = float(cfg["walk"])
			harass["act"] = float(harass["act"]) + delta
			if float(harass["act"]) > 2.5:
				var tp := _target()
				if tp and tp.in_building:
					_start_harass(game.world.building_at(tp.global_position + Vector3.UP * 0.5) if game.world.building_at(tp.global_position + Vector3.UP * 0.5) else b)
				else:
					harass = {}
					_set_state(SEARCH if group == "stalker" else CHASE, 10.0)


func _end_harass_act() -> void:
	harass["phase"] = "cool"
	harass["act"] = 0.0
	var away := global_position + (global_position - (harass["b"] as Building).global_position).normalized() * 4.0
	goal = away


func _start_leap(to: Vector3, dur: float, after: String) -> void:
	leap = {"from": global_position, "to": to, "k": 0.0, "dur": dur, "after": after}
	var prev := state
	state = LEAP
	leap["prev"] = prev
	_event("leap")


func _leap_tick(delta: float) -> void:
	if leap.is_empty():
		_set_state(WANDER, 3.0)
		return
	leap["k"] = float(leap["k"]) + delta / float(leap["dur"])
	var k := clampf(float(leap["k"]), 0.0, 1.0)
	var a: Vector3 = leap["from"]
	var b: Vector3 = leap["to"]
	var arc := maxf(1.5, absf(b.y - a.y) + 1.0)
	global_position = a.lerp(b, k) + Vector3(0, 4.0 * arc * k * (1.0 - k), 0)
	face_point = b if k < 0.95 else Vector3.INF
	if k >= 1.0:
		var after := str(leap["after"])
		leap = {}
		velocity = Vector3.ZERO
		state = HARASS
		if harass.is_empty():
			_set_state(WANDER, 3.0)
			return
		harass["phase"] = after
		harass["act"] = 0.0
		harass["tick"] = 0.3
		if after == "cool":
			goal = global_position


# ---------- movement
func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## How far a melee swing has to reach to land on someone standing at `p`. Anyone up to REACH_UP above the
## creature's feet (riding a train flatcar, on a porch or a boulder) counts as level, and when they're
## clearly raised it gets an extra half metre for clawing up at them. Level ground and targets below are
## measured as before (straight-line distance).
func _reach_dist(p: Vector3) -> float:
	var dy := p.y - global_position.y
	var flat := _flat_dist(p)
	if dy > 0.6 and dy <= REACH_UP:
		return maxf(0.0, flat - 0.5)
	var excess := maxf(0.0, dy - REACH_UP) if dy > 0.0 else -dy
	return Vector2(flat, excess).length()


func _move(delta: float) -> void:
	if trapped_t > 0.0:   # a leg in a steel trap: it can turn and swing at you, but not walk
		trapped_t -= delta
		velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - GRAVITY * delta, 0.0)
		move_and_slide()
		_face(delta, Vector3.ZERO)
		return
	if _hb_frozen:   # the Hidebehind can't move (or turn) while anyone is looking at it (it still drops to the ground)
		velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - GRAVITY * delta, 0.0)
		move_and_slide()
		return
	if state == LEAP or (state == HARASS and (harass.get("phase", "") == "act" or harass.get("phase", "") == "roof")):
		velocity = Vector3.ZERO
		_face(delta, Vector3.ZERO)
		return
	if _duck_t > 0.0:
		_duck_t -= delta
		if _duck_t <= 0.0:
			_size_cap()
	if game.world.gorge and _climb_out(delta):
		return
	var spd := want_speed * (0.35 if lit else 1.0)
	if type == "grafton" and global_position.y < Terrain.WATER + 0.3:
		spd *= 0.6   # it wades slowly too: a kid running through the river keeps ahead
	if stagger_t > 0.0:
		spd = 0.0
	var dest := goal
	if unstick_t > 0.0:
		unstick_t -= delta
		dest = unstick
	else:
		dest = game.world.route_around(global_position, _past_gorge(delta)) if not (deep_born and game.world.deep) \
			else game.world.deep.route(global_position, goal, float(cfg["radius"]) >= game.world.deep.BIG_R or float(cfg["height"]) > game.world.deep.BIG_H)
	var to := dest - global_position
	to.y = 0.0
	var dir := Vector3.ZERO
	if to.length() > stop_at and spd > 0.05:
		dir = to.normalized()
		if stop_at >= 0.6 or to.length() > 3.0:   # (the last step round its own tree needs no way round)
			dir = _avoid(dir)
		else:
			spd = minf(spd, maxf(to.length() * 5.0, 0.4))
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(dir * spd, 1.0 - exp(-8.0 * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	if flying:
		var ground := _floor_y()
		if game.world.gorge and not deep_born and game.world.gorge.inside(global_position.x, global_position.z) and not game.world.gorge.down_in(goal):
			ground = game.world.gorge.rim(game.world.terrain.to_uv(global_position.x, global_position.z).y, game.world.gorge.side_of(global_position)).y   # (straight across)
		var want_y := (ground if deep_born else maxf(ground, Terrain.WATER)) + 1.4 + sin(t * 1.7 + cid) * 0.4
		velocity.y = (want_y - global_position.y) * 3.0
	elif is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	# slipped through the ground somehow (a robot run once lost a Tailypo 7 km down): back on top of it
	var floor_y := _floor_y()
	if global_position.y < floor_y - 4.0:
		global_position.y = floor_y + 0.5
		velocity = Vector3.ZERO
	if deep_born and game.world.deep:
		if group == "swarm":   # the dancing lights never come near the iron rails
			global_position = game.world.deep.keep_off_iron(global_position)
		if not game.world.deep.contains(global_position):   # (slipped out through a wall somehow: back inside)
			global_position = game.world.deep.nearest_open(global_position)
			velocity = Vector3.ZERO
	if game.ride_on:   # the rolling train isn't solid: don't let it hide under (or in) the cars
		var out: Vector3 = game.world.off_train(global_position, float(cfg["radius"]), group == "swarm")
		if out != global_position:
			global_position = out
	_face(delta, hv)
	# stuck? side-step for a moment. (The clock starts when it sets off: a stalker that had stood behind its tree and
	# then took a step used to count as stuck, and ran off to one side.)
	if spd <= 0.05 or to.length() <= stop_at:
		stuck_t = 0.0
		last_pos = global_position
	stuck_t += delta
	if stuck_t > 1.2:
		var moved := global_position.distance_to(last_pos)
		# (only one tall enough to get any lower, and if stooping didn't free it, it side-steps like the rest)
		var can_stoop := float(cfg["height"]) * 0.8 > _cap.radius * 2.0 + 0.1 and _duck_t <= 0.0
		if can_stoop and moved < 0.1 and is_on_ceiling() and to.length() > stop_at:
			_duck_t = 2.5   # too tall for where it is (a porch, a ledge): it stoops and walks out
			_size_cap()
		elif spd > 0.8 and moved < 0.25 * spd and to.length() > stop_at:
			var sgn := 1.0 if randf() < 0.5 else -1.0
			var side := Vector3(-dir.z, 0, dir.x) * sgn
			unstick = global_position + side * 4.0 - dir * 1.5
			unstick_t = 1.0
			if _depart_t >= 0.0 and state == FLEE:
				# leaving: don't keep running into the same rock, swing the escape route round
				goal = global_position + (goal - global_position).rotated(Vector3.UP, sgn * 1.2)
		stuck_t = 0.0
		last_pos = global_position


# ---------- Cinder Gap's gorge (gorge.gd)
var _past := Vector3.INF      # where it's heading next...
var _past_goal := Vector3.INF # ... to get to this
var _past_t := 0.0
var _down_t := 0.0            # how long it's been down in the gorge
var _climb_to := Vector3.INF  # climbing out: the spot on the rim it's making for


## At the edge of town, but only on its way over the gorge to someone who isn't in town: it may pass. (In some valleys
## the footbridge starts right at the town's edge, and everything that came for you over there turned back at it.)
func _passing_town() -> bool:
	var g = game.world.gorge
	var p := _target()
	if g == null or p == null or not p.alive() or game.world.in_town(p.global_position):
		return false
	return g.by_footbridge(global_position) or (g.inside(global_position.x, global_position.z, 12.0) and g.blocked(global_position, p.global_position))


## `goal`, or the next step of the way there when the gorge is in between (worked out four times a second).
func _past_gorge(delta: float) -> Vector3:
	if game.world.gorge == null or flying or type == "grafton":   # (the creek down there is the Grafton Monster's)
		return goal
	_past_t -= delta
	if _past_t <= 0.0 or _past_goal.distance_squared_to(goal) > 9.0:
		_past_t = randf_range(0.2, 0.3)
		_past_goal = goal
		_past = game.world.gorge.route(global_position, goal)
		if _past == goal:
			_past = Vector3.INF
	return goal if _past == Vector3.INF else _past


## Something that did end up down in the gorge (knocked off, or it was there before you) climbs back up the rocks on
## its own side, hand over hand. True while it's at it.
func _climb_out(delta: float) -> bool:
	if deep_born or flying or type == "grafton":
		return false
	if _climb_to == Vector3.INF:
		var g = game.world.gorge
		if not is_on_floor() or not g.down_in(global_position) or not g._on(global_position).is_empty() or stagger_t > 0.0:
			_down_t = 0.0
			return false
		_down_t += delta
		if _down_t < 0.7:
			return false
		_down_t = 0.0
		_climb_to = game.saga._rim_near(global_position) if game.saga else g.rim(game.world.terrain.to_uv(global_position.x, global_position.z).y, g.side_of(global_position))
	var t2: Terrain = game.world.terrain
	var to := Vector3(_climb_to.x - global_position.x, 0.0, _climb_to.z - global_position.z)
	if to.length() < 0.3:
		_climb_to = Vector3.INF
		velocity = Vector3.ZERO
		return false
	if stagger_t > 0.0:
		return true   # (shot: it clings on)
	var d := to.normalized()
	var here := t2.sample(global_position.x, global_position.z)
	var rise := (t2.sample(global_position.x + d.x * 0.4, global_position.z + d.z * 0.4) - here) / 0.4
	var step := clampf(float(cfg["run"]) * 0.6, 2.5, 4.5) * delta / sqrt(1.0 + rise * rise)
	var p := global_position + d * minf(step, to.length())
	p.y = lerpf(global_position.y, maxf(t2.sample(p.x, p.z), Terrain.WATER - 0.7), 1.0 - exp(-14.0 * delta))
	global_position = p
	velocity = Vector3.ZERO
	_face(delta, d * 2.0)
	return true


var _slope := 0.0          # how the ground lies where it died
var _slope_cd := 0.0


## The ground under part of a body (never a floor or a roof far above or below it).
func _lie_y(p: Vector3) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		p + Vector3.UP * 2.6, p + Vector3.DOWN * 2.6, GameData.L_WORLD))
	return (hit["position"] as Vector3).y if not hit.is_empty() else global_position.y


var _duck_t := 0.0         # stooping: it was wedged under something


## The shape it walks about in: lower on all fours, and while it stoops.
func _size_cap() -> void:
	var h := float(cfg["height"]) * (lerpf(1.0, 0.68, motion.fours) if type == "wendigo" else 1.0) * (0.8 if _duck_t > 0.0 else 1.0)
	h = maxf(h, _cap.radius * 2.0 + 0.01)
	if absf(_cap.height - h) > 0.05:
		_cap.height = h
		_cap_at.position.y = h * 0.5


## The floor under this creature: the Deep Line's for one born down there, the ground for everyone else (so
## one that somehow fell through the valley floor is put back on top, never into the tunnels).
func _floor_y() -> float:
	if deep_born:
		return game.world.deep.ground_y(global_position) if game.world.deep else World.DEEP_Y   # (a cave's floors are at different heights)
	return game.world.terrain.sample(global_position.x, global_position.z)


func _avoid(dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.5, 0)
	var mask := GameData.L_WORLD | GameData.L_BARRIER | GameData.L_GLASS | (0 if flying else GameData.L_RAIL)
	var look := 1.6 + float(cfg["radius"])
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * look, mask)
	q.exclude = [get_rid()]
	if space.intersect_ray(q).is_empty():
		return dir
	for ang: float in [0.6, -0.6, 1.2, -1.2]:
		var d2 := dir.rotated(Vector3.UP, ang)
		var q2 := PhysicsRayQueryParameters3D.create(origin, origin + d2 * look, mask)
		q2.exclude = [get_rid()]
		if space.intersect_ray(q2).is_empty():
			return d2
	return dir


func _face(delta: float, hv: Vector3) -> void:
	var want := yaw
	if face_point != Vector3.INF:
		var to := face_point - global_position
		if Vector2(to.x, to.z).length() > 0.1:
			want = atan2(to.x, to.z)
	elif hv.length() > 0.3:
		want = atan2(hv.x, hv.z)
	yaw = lerp_angle(yaw, want, 1.0 - exp(-7.0 * delta))
	rotation.y = yaw


# ------------------------------------------------------------ damage & death
func take_hit(dmg: float, attacker: int, fire: bool, dir: Vector3 = Vector3.ZERO, shots: Array = [], silver: bool = false) -> void:
	if state == DEAD:
		return
	if bool(cfg.get("silver_only", false)) and not silver:
		# lead, blades and fire go right through her: she laughs, the lights flicker, and she's gone
		if finishing:   # (she has hold of someone: a friend's shot makes her let go, and that's when she vanishes)
			if attacker != finish_pid:
				_event("phase", attacker)
				game._finisher_stop.rpc(cid)
				game.announce("She let go!", Color(0.6, 1.0, 0.6))
			return
		_event("phase", attacker)
		_vanish()
		return
	if group == "tailypo":
		if finishing:
			game._finisher_stop.rpc(cid)
		# nothing hurts the Tailypo: the first shot takes its tail clean off, after that it just runs
		var shooter: Player = game.players.get(attacker)
		var from := shooter.global_position if shooter else global_position - dir
		if not tailless and not game.flags.has("tail_at") and not game.flags.has("tailypo_tail"):
			tailless = true
			_event("lose_tail")
			game.on_tail_lost(self, attacker)
			_start_flee(from, 10.0)
			depart()   # off into the dark, crying
		else:
			_event("shriek")
			_start_flee(from, 6.0)
		return
	if group == "witch" and silver and multiplayer.is_server():
		game.on_witch_wounded(hit_region(shots), _crone, attacker)   # tomorrow, someone in town wears a bandage there
	hp -= dmg
	if attacker != finish_pid:
		_shot_off(dmg)
	_event("hurt", {"dir": dir, "shots": shots, "dmg": dmg / maxf(shots.size(), 1)} if not shots.is_empty() else dir)
	if dir != Vector3.ZERO and state != LEAP:
		# heavy hits knock things back and make them stagger; small things fly
		var shove := clampf(dmg / maxf(max_hp, 1.0) * 30.0, 0.6, 7.0)
		var push := Vector3(dir.x, 0.0, dir.z).normalized() * shove
		velocity += push + Vector3(0, minf(shove * 0.3, 2.5), 0)
		stagger_t = clampf(dmg / 60.0, 0.15, 0.6)
	if hp <= 0.0:
		_die(attacker)
		return
	if fire:
		ignite(4.0, attacker)
	target_id = attacker
	awareness[attacker] = 1.5
	var ap: Player = game.players.get(attacker)
	if ap:
		last_known = ap.global_position
		last_seen_t = game.now
	if type == "mothman":
		_moth_hurt(ap, fire)
		return
	# "they keep coming back": the first bad wound flips a grey over backwards; it scurries off, then returns
	if type == "grey" and not _tumbled and hp < max_hp * 0.35:
		_tumbled = true
		_grey_tumble(ap.global_position if ap else global_position - dir)
		return
	if fire and group != "prey":
		_start_flee(ap.global_position if ap else global_position, 5.0)
		_event("shriek")
		return
	match group:
		"prey":
			_start_flee(ap.global_position if ap else global_position, 8.0)
		"witch":
			# silver: she screams and runs, bleeding (follow the trail), and turns to face you again later
			_event("shriek")
			_start_flee(ap.global_position if ap else global_position, 7.0)
		"hidebehind":
			# shot (you can only hit it while you're looking at it): it shrieks and slips off into the trees
			_event("shriek")
			_hb_cd = randf_range(8.0, 14.0)
			_hb_slip(22.0, 32.0)
		"predator":
			if bool(cfg.get("skittish", false)) or hp < max_hp * 0.3:
				_start_flee(ap.global_position if ap else global_position, 12.0)
			elif state != ATTACK:
				_set_state(CHASE, 15.0)
		"stalker":
			exposure += 0.3
			if hp < max_hp * 0.25:
				_start_flee(ap.global_position if ap else global_position, 15.0)
				_event("shriek")
			elif state != ATTACK and state != HARASS:
				_set_state(CHASE, 20.0)
		_:
			if state != ATTACK:
				_set_state(CHASE, 20.0)


## Host: give up and leave. Stops hunting, runs (or flies) away from the nearest person for ~6 s, then is
## removed everywhere through game.remove_creature. Works for every kind; a corpse is left alone.
func depart() -> void:
	if state == DEAD or not multiplayer.is_server() or _depart_t >= 0.0:
		return
	leaving = true
	frozen = false
	_depart_t = DEPART_TIME
	target_id = 0
	var from := _nearest_player_pos()
	if type == "mothman":
		if perch != Vector3.INF and not _sighting:
			_moth_takeoff(from)
		else:
			_moth_flee(from, 30.0)
		return
	_start_flee(from, 30.0)


func _grey_tumble(from: Vector3) -> void:
	_start_flee(from, 6.5)
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3(-sin(yaw), 0.0, -cos(yaw))
	goal = global_position + away * 40.0
	velocity = away * 4.0
	face_point = from   # keep facing the shooter so the flip goes over backwards
	stagger_t = TUMBLE_LEN
	pose = POSE_TUMBLE
	pose_t = TUMBLE_LEN + 0.1
	_event("tumble")


func _die(attacker: int) -> void:
	flying = false   # fairies drop to the ground when killed
	_airborne = false
	_depart_t = -1.0   # a corpse stays to be skinned even if it was leaving
	state = DEAD
	dead_t = 0.0
	velocity = Vector3.ZERO
	harass = {}
	leap = {}
	pose = POSE_DEAD
	if group == "witch":
		_set_form(false, true)   # dead, she's a white doe again: her hide is what Mae pays for
	_hitbox_off()
	_event("die")
	game.on_creature_died(self, attacker)


func _dead_tick(delta: float) -> void:
	dead_t += delta
	if _roll != Vector3.INF:   # off the roof it landed on
		var to := Vector3(_roll.x, global_position.y, _roll.z)
		global_position = global_position.move_toward(to, delta * 5.0)
		if global_position.distance_to(to) < 0.05:
			_roll = Vector3.INF
			settled = false
	elif not settled:
		velocity.y -= GRAVITY * delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		settled = is_on_floor() or dead_t > 30.0
		if not World.is_deep(global_position) and global_position.y < game.world.ground_y(global_position) - 3.0:
			global_position.y = game.world.ground_y(global_position) + 0.3   # (it slipped through the ground)
			velocity = Vector3.ZERO
	# A body with something to take waits for you, however long that is (if far too many pile up, the game clears
	# the small ones first: Game._too_many_bodies). One that landed where nobody can get at it (on a roof, on the
	# water tank) rolls off. One with nothing on it goes after a few minutes.
	if harvested:
		harv_t += delta
		if dead_t > 3.0 and harv_t > 8.0:
			game.remove_creature(cid)
	elif not has_loot():
		if dead_t > 240.0:
			game.remove_creature(cid)
	elif settled and not _looked and dead_t > 1.5:
		_looked = true
		if not game.world.can_walk_to(global_position):
			_roll = game.world.ground_beside(global_position)


## Host: one that was already dead when the game was saved (Game._bodies_back). Nobody is paid for it again.
func lie_dead(face: float) -> void:
	state = DEAD
	pose = POSE_DEAD
	dead_t = 10.0
	hp = 0.0
	flying = false
	_airborne = false
	yaw = face
	net_yaw = face
	rotation.y = face
	if group == "witch":
		_set_form(false, true)
	_hitbox_off()


## Still has something to skin or take (and so stays, glowing, with an arrow over it).
func has_loot() -> bool:
	return not harvested and not (cfg.get("loot", {}) as Dictionary).is_empty()


## What the harvest from this body sells for at Mae's, for whoever is looking (their Hunter skill gets more
## hides and meat out of it, the same as `Game._harvest`).
func loot_worth() -> int:
	var hunter := Profile.skill_rank("hunter")
	var total := 0
	var loot: Dictionary = cfg.get("loot", {})
	for k in loot:
		var id := str(k)
		var n := int(loot[k])
		if id == "raw_meat" or id.begins_with("fur") or id.begins_with("hide") or id.begins_with("pelt"):
			n += hunter
		total += n * int((GameData.ITEMS.get(id, {}) as Dictionary).get("sell", 0))
	return total


# ------------------------------------------------------------ puppets & presentation
func apply_net(pos: Vector3, y: float, s: int, flags: int) -> void:
	net_pos = pos
	net_yaw = y
	if s == DEAD and state != DEAD:
		pose = POSE_DEAD
		if group == "witch":
			_set_form(false, true)
		_hitbox_off()   # clients raycast against their own copy
	state = s
	lit = flags & 1 != 0
	burning = flags & 16 != 0
	_airborne = flags & 32 != 0
	if group == "witch" and (flags & 64 != 0) != _crone and s != DEAD:
		_set_form(flags & 64 != 0)
	if group == "tailypo" and (flags & 128 != 0) != tailless:
		tailless = flags & 128 != 0
		(rig["tail"] as Node3D).visible = not tailless
	var p := (flags >> 1) & 7
	if state != DEAD:
		# a grey's flip normally starts from its "tumble" event; this catches it if that came late
		if p == POSE_TUMBLE and pose != POSE_TUMBLE and not _tumbled:
			_start_tumble_anim()
		pose = p
	has_net = true


## bit 0 lit by a flashlight, bits 1-3 pose, bit 4 burning, bit 5 wings spread (mothman airborne),
## bit 6 the witch in her old-woman shape, bit 7 the Tailypo without its tail
func net_flags() -> int:
	return (1 if lit else 0) | (pose << 1) | (16 if burn_t > 0.0 else 0) | (32 if _airborne else 0) | (64 if _crone else 0) | (128 if tailless else 0)


func _start_tumble_anim() -> void:
	_tumbled = true
	_tumble_t = TUMBLE_LEN


## Set alight. The wendigo's heart is ice: fire hurts it twice as much and it burns longer.
func ignite(secs: float, by: int) -> void:
	if bool(cfg.get("silver_only", false)) or group == "tailypo":
		return
	if state == DEAD or not multiplayer.is_server():
		return
	# ground fires test flat distance: a high flyer passing over burning brush doesn't catch
	if by == 0 and flying and global_position.y - game.world.ground_y(global_position) > 3.0:
		return
	var was := burn_t > 0.0
	burn_t = maxf(burn_t, secs * (1.5 if type == "wendigo" else 1.0))
	if by != 0:
		burn_by = by
	if not was:
		_event("ignite")
		_start_flee(global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), burn_t)


func _burn(delta: float) -> void:
	burn_t -= delta
	var dps := GameData.BURN_DPS_CREATURE * (2.0 if type == "wendigo" else 1.0)
	hp -= dps * delta
	if hp <= 0.0:
		_die(burn_by)
		return
	if game.world.is_water(global_position):
		burn_t = 0.0
	_burn_tick -= delta
	if _burn_tick <= 0.0:
		_burn_tick = 0.7
		# runs screaming in random directions, lighting the brush it passes through
		pose = POSE_COWER
		pose_t = 0.8
		if randf() < 0.6:
			_event("burnscream")
		game.fire.ignite_area(global_position, 1.4, burn_by, false, true)
		if state == FLEE:
			goal = global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 14.0
			st = 0.0
			state_len = maxf(burn_t, 1.0)
		elif state != LEAP:
			_start_flee(global_position, maxf(burn_t, 1.0))
	if burn_t <= 0.0:
		burn_t = 0.0
		_event("extinguish")


func _puppet(delta: float) -> void:
	if not has_net:
		return
	var k := 1.0 - exp(-12.0 * delta)
	if global_position.distance_to(net_pos) > 8.0:
		global_position = net_pos
		prev_pos = net_pos
	else:
		global_position = global_position.lerp(net_pos, k)
	yaw = lerp_angle(yaw, net_yaw, k)
	rotation.y = yaw


func on_event(ev: String, data: Variant) -> void:
	var pos := global_position + Vector3(0, float(cfg["height"]) * 0.7, 0)
	if type == "grafton" and _grafton_event(ev, data, pos):
		return
	match ev:
		"attack":
			pose = POSE_ATTACK
			pose_t = 0.5
			match type:
				"bear", "bigfoot": Sfx.play_at(Sfx.own("attack", "roar"), pos, 2.0, randf_range(1.3, 1.5) if type == "bear" else 1.0, 60.0)
				"bobcat": Sfx.play_at(Sfx.own("attack", "hiss"), pos, 0.0, 1.2, 30.0)
				"bladenboro":
					Sfx.play_at(Sfx.own("attack", "hiss"), pos, 3.0, 0.75, 40.0)
					Sfx.play_at("growl", pos, 0.0, 1.1, 40.0)
				"coyote": Sfx.play_at(Sfx.own("attack", "growl"), pos, -3.0, 1.6, 30.0)
				"chupacabra":
					Sfx.play_at(Sfx.own("attack", "hiss"), pos, 3.0, 0.7, 40.0)
					Sfx.play_at("growl", pos, 0.0, 1.25, 40.0)
				"wendigo": Sfx.play_at(Sfx.own("attack", "shriek"), pos, 0.0, 0.6, 60.0)
				"dwarf": Sfx.play_at(Sfx.own("attack", "cackle"), pos, -2.0, randf_range(0.8, 1.0), 30.0)
				"fairy": Sfx.play_at("chime", pos, -6.0, randf_range(1.2, 1.6), 20.0)
				"grey": Sfx.play_at(Sfx.own("attack", "grey_warble"), pos, -1.0, randf_range(1.35, 1.6), 30.0)
				"mothman":
					Sfx.play_at("swing", pos, 4.0, 0.55, 40.0)
					Sfx.play_at(Sfx.own("attack", "moth_screech"), pos, 2.0, randf_range(1.15, 1.3), 120.0)
				_: Sfx.play_at(Sfx.own("attack", "growl"), pos, 0.0, 1.0, 40.0)
		"shriek":
			pose = POSE_COWER
			pose_t = 0.8
			match type:
				"mothman": Sfx.play_at("moth_screech", pos, 7.0, randf_range(0.95, 1.05), 260.0)
				"grey":
					Sfx.play_at("grey_warble", pos, 2.0, 1.9, 60.0)
					Sfx.play_at("shriek", pos, -4.0, 2.1, 50.0)
				_:
					var pitch := {"wendigo": 0.8, "bigfoot": 0.5, "dwarf": 1.3, "bobcat": 1.6, "bear": 0.45, "coyote": 2.0, "chupacabra": 1.35, "bladenboro": 1.15}
					Sfx.play_at("shriek", pos, 2.0, float(pitch.get(type, 1.0)), 90.0)
		"howl":
			if type == "coyote":   # yips and a thin, high howl
				Sfx.play_at("howl", pos, 0.0, randf_range(1.7, 1.9), 220.0)
			else:
				Sfx.play_at("howl", pos, 6.0, randf_range(0.9, 1.05), 320.0)
		"roar":
			pose = POSE_ROAR
			pose_t = 1.2
			Sfx.play_at("roar", pos, 6.0, 1.45 if type == "bear" else randf_range(0.85, 1.0), 220.0)
		"growl":
			Sfx.play_at("growl", pos, 2.0, randf_range(0.8, 1.0), 60.0)
		"hiss":
			Sfx.play_at("hiss", pos, 0.0, randf_range(1.0, 1.3), 30.0)
		"cackle":
			if type == "grey":
				Sfx.play_at("grey_warble", pos, 0.0, randf_range(0.9, 1.15), 50.0)
			elif type == "witch":   # an old woman's laugh from the trees
				if not Voices.say_at("witch_%d" % (randi() % 2), pos, 6.0, 80.0):
					Sfx.play_at("cackle", pos, 2.0, randf_range(1.25, 1.4), 70.0)
			else:
				Sfx.play_at("cackle", pos, 0.0, randf_range(0.8, 1.1), 50.0)
		"chitter":
			Sfx.play_at("grey_warble", pos, -3.0, randf_range(0.75, 1.25), 45.0)
		"tumble":
			if _tumble_t <= 0.0:
				_start_tumble_anim()
			Sfx.play_at("grey_warble", pos, 2.0, 1.7, 45.0)
			Sfx.play_at("swing", pos, -2.0, 0.8, 20.0)
		"dive":
			# the swoop: a screech from above, and a jolt for whoever it's diving at
			Sfx.play_at("moth_screech", pos, 6.0, randf_range(1.05, 1.15), 220.0)
			game.on_lunge(int(data))
		"call":
			Sfx.play_at("moth_screech", pos, 0.0, randf_range(0.7, 0.8), 300.0)
		"chime":
			Sfx.play_at("chime", pos, -4.0, randf_range(0.9, 1.3), 60.0)
		"phase":
			# the shot went right through her: a shimmer, a laugh, and every light nearby gutters
			Mats.spark(game, pos, Color(0.85, 0.95, 1.0), 14)
			Sfx.play_at("cackle", pos, 4.0, 1.35, 90.0)
			var lp: Player = game.local_player
			if lp and lp.global_position.distance_to(global_position) < 45.0:
				lp.hex(1.6)
			if int(data) == multiplayer.get_unique_id():
				game.hud.message("It went right through her! Only SILVER hurts the Hollow Witch. Hank sells a silver derringer (key 9).", Color(0.8, 0.9, 1.0), 7.0)
		"vanish":
			var from: Vector3 = data if data is Vector3 else global_position
			Mats.dust(game, from + Vector3.UP * 0.8, Vector3(0.6, 0.8, 0.6))
			Mats.spark(game, from + Vector3.UP * 0.9, Color(0.8, 0.9, 0.85), 10)
			Sfx.play_at("breath", from, 0.0, 0.6, 30.0)
		"change":
			Mats.dust(game, global_position + Vector3.UP * 0.8, Vector3(0.7, 0.9, 0.7))
			Sfx.play_at("shriek", pos, -2.0, 1.5, 80.0)
		"rear":
			Sfx.play_at("breath", pos, -2.0, 0.8, 25.0)
		"bolt":
			if type == "deer":
				Sfx.play_at("snort", pos, -2.0, 1.0, 35.0)
			else:
				Sfx.play_at("chirp", pos, -6.0, 1.3, 20.0)
		"spotted":
			if int(data) == multiplayer.get_unique_id():
				Sfx.play("sting", -4.0)
		"peek":
			pose = POSE_PEEK
			pose_t = 6.0
			var arr: Array = data
			peek_head_y = float(arr[1])
			if type == "grey":
				Sfx.play_at("grey_warble", pos, -2.0, 0.7, 18.0)
			else:
				Sfx.play_at("breath", pos, 2.0, 0.7 if type != "fairy" else 1.6, 18.0)
			game.on_peek(int(arr[0]), self)
		"slip":
			# gone behind the trees in a rustle
			var from: Vector3 = data if data is Vector3 else global_position
			Mats.dust(game, from + Vector3.UP * 0.6, Vector3(0.5, 1.0, 0.5))
			Sfx.play_at("snap", from + Vector3.UP, 0.0, randf_range(0.6, 0.8), 40.0)
		"behind":
			game.on_hidebehind_near(int(data))
		"grab":
			game.on_hidebehind_grab(int(data), global_position)
		"lose_tail":
			tailless = true
			Sfx.play_at("shriek", pos, 4.0, 2.1, 70.0)
			if rig.has("tail"):
				(rig["tail"] as Node3D).visible = false
		"get_tail":
			tailless = false
			Sfx.play_at("chirp", pos, 2.0, 1.4, 40.0)
			if rig.has("tail"):
				(rig["tail"] as Node3D).visible = true
		"chant":
			# a thin, sad wail, and (for whoever is near) the words
			Sfx.play_at("howl", pos, -4.0, randf_range(2.2, 2.5), 60.0)
			game.on_tailypo_chant(global_position)
		"scratch":
			Sfx.play_at("scratch", global_position + Vector3.UP, 4.0, randf_range(0.85, 1.1), 35.0)
			var b: Building = game.world.buildings[int(data)]
			b.rattle()
		"thump":
			Sfx.play_at("thump", global_position, 8.0, randf_range(0.8, 1.0), 45.0)
			game.on_roof_thump(int(data))
		"leap":
			Sfx.play_at("swing", pos, 0.0, 0.5, 30.0)
		"hurt":
			if voice_cd <= 0.0:
				voice_cd = 0.6
				match type:
					"grey": Sfx.play_at(Sfx.own("pain", "grey_warble"), pos, 0.0, randf_range(1.5, 1.8), 40.0)
					"mothman": Sfx.play_at(Sfx.own("pain", "hiss"), pos, 2.0, randf_range(0.55, 0.7), 50.0)
					_: Sfx.play_at(Sfx.own("pain", "growl" if group != "prey" else "snort"), pos, -2.0, randf_range(1.1, 1.4), 40.0)
			if type != "fairy" and Settings.blood:
				var spray: Vector3 = data if data is Vector3 else Vector3.ZERO
				var wounded := false
				if data is Dictionary:
					spray = data.get("dir", Vector3.ZERO)
					for sh in (data.get("shots", []) as Array):
						var hit := _add_wound(sh[0], sh[1], float(data.get("dmg", 40.0)))
						if not hit.is_empty():
							Mats.bleed(game, hit[0], hit[1], blood_color(), clampf(float(data.get("dmg", 40.0)) / 60.0, 0.5, 1.4))
							wounded = true
				if not wounded:
					Mats.gore(game, pos, spray, clampf(float(cfg["height"]) * 0.6, 0.5, 1.5), blood_color())
		"die":
			pose = POSE_DEAD
			Sfx.play_at("death", pos, 2.0, {"wendigo": 0.7, "bigfoot": 0.55, "bear": 0.5, "squirrel": 2.2, "fairy": 2.5, "grey": 1.9, "mothman": 0.6}.get(type, 1.1), 80.0)
			if type == "mothman":
				Sfx.play_at("moth_screech", pos, 4.0, 0.6, 200.0)
			if type != "fairy":
				Mats.gore(game, pos, Vector3.ZERO, clampf(float(cfg["height"]), 0.8, 2.6), blood_color())
				var at := global_position + Vector3.UP * 0.2
				if flying or type == "mothman":   # killed in the air: the stain goes on the ground below
					at.y = game.world.ground_y(at) + 0.2
				if Settings.blood:
					Mats.decal(game, at, Vector3.UP, clampf(float(cfg["height"]) * 1.2, 1.0, 3.2), blood_color(), 900.0, true)
		"ignite":
			Sfx.play_at("ignite", pos, 4.0, 0.9, 60.0)
			if type == "mothman":
				Sfx.play_at("moth_screech", pos, 6.0, 0.9, 200.0)
			else:
				Sfx.play_at("shriek", pos, 6.0, {"wendigo": 0.7, "bigfoot": 0.5, "bear": 0.45, "dwarf": 1.3, "grey": 1.9}.get(type, 1.1), 120.0)
		"burnscream":
			if type == "mothman":
				Sfx.play_at("moth_screech", pos, 4.0, randf_range(0.8, 1.0), 200.0)
			else:
				Sfx.play_at("shriek", pos, 4.0, {"wendigo": 0.65, "bigfoot": 0.5, "bear": 0.45, "dwarf": 1.4, "deer": 1.6, "squirrel": 2.4, "grey": 2.0}.get(type, 1.1) * randf_range(0.9, 1.1), 120.0)
		"extinguish":
			Sfx.play_at("hiss", pos, 0.0, 0.6, 30.0)
		"lunge":
			game.on_lunge(int(data))
		"revealed":
			game.on_revealed(int(data))
		"creak":
			var me: Player = game.local_player
			if me and me.global_position.distance_to(global_position) < 24.0 and randf() < 0.4:
				# right behind you, where there's nothing (each computer decides for itself: it's only a noise)
				var back := -me.look_dir()
				back.y = 0.0
				Sfx.play_at("snap", me.global_position + back.normalized().rotated(Vector3.UP, randf_range(-0.7, 0.7)) * randf_range(4.0, 7.0), -5.0, randf_range(0.75, 1.1), 30.0)
			else:
				Sfx.play_at("snap", global_position + Vector3.UP, -3.0, randf_range(0.7, 1.2), 45.0)
		"lean":
			lean_side = float(data)
		"caught":
			# you looked straight at it, and it slid back behind its tree. Now and then that's worth a scare
			lean_side = 0.0
			Sfx.play_at("snap", global_position + Vector3.UP * 0.4, -8.0, randf_range(0.5, 0.65), 30.0)
			if int(data) == multiplayer.get_unique_id() and Time.get_ticks_msec() - _stung_ms > STING_EVERY * 1000.0:
				_stung_ms = Time.get_ticks_msec()
				Sfx.play("mon_sting", -5.0)


const STING_EVERY := 150.0        # seconds between the big ones, so they stay big
static var _stung_ms := -1000000

const MAX_WOUNDS := 14


## This creature's blood: dark red, near black for the wendigo, green for the grey visitors.
func blood_color() -> Color:
	return BLOODS.get(type, BLOODS[""])


const BLOODS := {"grey": Color(0.13, 0.42, 0.08, 0.92), "mothman": Color(0.11, 0.06, 0.13, 0.92),
	"wendigo": Color(0.14, 0.01, 0.01, 0.95), "": Color(0.32, 0.012, 0.012, 0.92)}


## A shot that hit this creature, as a line in the creature's own frame (`lo` + t `ld`: every computer
## turns it back with its own copy, so the wound lands on the same part everywhere). Finds where it went
## into the visible body, testing each part's real shape (ball, capsule, cylinder or box), and leaves a
## wound there: a wet dark hole in a ring of blood with a streak running down, stuck to that part so it
## moves with it and stays on the body. A shot that only clipped the hit capsule (Easy's aim help aims at
## its middle, which on a deer is between the legs) goes to the part it passed closest to, on the side
## facing the shooter. Returns where it went in (world), and the shot's world direction, or [] if nothing.
func _add_wound(lo: Vector3, ld: Vector3, dmg: float) -> Array:
	var best := _shot_part(lo, ld)
	if best.is_empty():
		return []
	var part: MeshInstance3D = best["part"]
	var at: Vector3 = best["at"]
	var d: Vector3 = best["d"]
	if _wounds >= MAX_WOUNDS:
		return [at, d]
	_wounds += 1
	_since_wound = 0.0
	_drops_left = 45
	var up := (part.global_basis.inverse().transposed() * Vector3(best["n"])).normalized()
	if up.length() < 0.5 or up.dot(-d) < 0.0:
		up = -d
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := up.cross(ref).normalized()
	var z := x.cross(up).normalized()
	var size := clampf(0.022 + dmg / 2600.0, 0.022, 0.07) * clampf(float(cfg["height"]) / 1.6, 0.6, 1.4)
	var w := Node3D.new()
	w.set_meta("wound", true)
	var col := blood_color()
	var ring := _wound_disc(w, col, false, Vector3(size * 3.0, 1.0, size * 3.0), Vector3.ZERO)
	ring.name = "Ring"
	# blood running down from it, along the body
	var down := Vector3.DOWN - up * Vector3.DOWN.dot(up)
	if down.length() > 0.2:
		down = down.normalized()
		var dl := Vector3(down.dot(x), 0.0, down.dot(z))   # "down" in the wound's own flat axes
		var streak := _wound_disc(w, col, false, Vector3(size * 1.1, 1.0, size * randf_range(4.0, 7.0)), dl * size * randf_range(2.2, 3.2) + Vector3(0, 0.001, 0))
		streak.rotation.y = atan2(dl.x, dl.z)
	_wound_disc(w, col, true, Vector3(size * 1.1, 1.4, size * 1.1), Vector3(0, 0.003, 0))
	w.visible = Settings.blood
	part.add_child(w)
	w.transform = part.global_transform.affine_inverse() * Transform3D(Basis(x, up, z), at + up * 0.004)
	_mat_fur(part, at, size, down if down.length() > 0.2 else Vector3.ZERO)
	return [at, d]


## Where a shot (lo + t ld, in the creature's own frame) went into the visible body: {part, t, n, at (world),
## d (world direction)}, or {} if it missed. A shot that only clipped the hit capsule goes to the part it
## passed closest to (see _add_wound).
func _shot_part(lo: Vector3, ld: Vector3) -> Dictionary:
	var o := global_transform * lo
	var d := (global_transform.basis * ld).normalized()
	var parts := _body_parts()
	var best := {}
	for m in parts:
		var h := _part_hit(m, o, d)
		if not h.is_empty() and (best.is_empty() or float(h["t"]) < float(best["t"])):
			best = h
	if best.is_empty():
		var near: MeshInstance3D = null
		var gap := INF
		for m in parts:
			var c: Vector3 = m.global_transform * m.mesh.get_aabb().get_center()
			var along := (c - o).dot(d)
			var miss := (c - o - d * along).length()
			if along > 0.0 and miss < gap:
				gap = miss
				near = m
		if near == null or gap > 0.9:
			return {}
		d = ((near.global_transform * near.mesh.get_aabb().get_center()) - o).normalized()   # straight at its middle
		best = _part_hit(near, o, d)
		if best.is_empty():
			return {}
	best["at"] = o + d * float(best["t"])
	best["d"] = d
	return best


## Which part of the Hollow Witch a silver shot went into, for Granny Nell's bandage (game.WITCH_PARTS):
## "head", "neck", "arm_l" / "arm_r" (the doe's front legs), "leg_l" / "leg_r" (her back legs, or the old
## woman's legs under her skirt) or "side". She faces +Z, so her left is +X.
func hit_region(shots: Array) -> String:
	if shots.is_empty() or model == null:
		return "side"
	var sh: Array = shots[0]
	var hit := _shot_part(sh[0], sh[1])
	if hit.is_empty():
		return "side"
	var part: MeshInstance3D = hit["part"]
	var legs: Array = rig.get("legs", [])
	var arms: Array = rig.get("arms", [])
	var n: Node = part
	while n != null and n != model:
		if n == rig.get("head"):
			return "head"
		var i := legs.find(n)
		if i >= 0:
			var side := "l" if i % 2 == 1 else "r"
			return ("arm_" if str(rig.get("kind", "")) == "quad" and i < 2 else "leg_") + side
		i = arms.find(n)
		if i >= 0:
			return "arm_" + ("l" if i % 2 == 1 else "r")
		n = n.get_parent()
	var key := str(part.mesh.get_meta("key", "")) if part.mesh else ""
	var lx := (global_transform.affine_inverse() * (hit["at"] as Vector3)).x
	if key.ends_with("_neck"):
		return "neck"
	if key == "cr_skirt":
		return "leg_l" if lx > 0.0 else "leg_r"
	if key == "cr_shawl" and absf(lx) > 0.13:   # the shawl over her shoulder: that arm
		return "arm_l" if lx > 0.0 else "arm_r"
	return "side"


## A furry part: the hair round the wound is soaked dark and lies flat, with the hole showing through
## and blood running down the coat. The part's fur gets its own copy of the coat material for this.
func _mat_fur(part: MeshInstance3D, at: Vector3, size: float, down: Vector3) -> void:
	var mat: ShaderMaterial = null   # the near and far fur share one wounded copy of the coat
	for f in part.get_children():
		if not f.has_meta("fur"):
			continue
		var fm := f as MeshInstance3D
		var list: Array = fm.get_meta("wounds", [])
		if list.size() >= 8:
			return
		if list.is_empty():
			if mat == null:
				mat = (fm.material_override as ShaderMaterial).duplicate()
				mat.set_shader_parameter("blood_col", blood_color())
			fm.material_override = mat
		var inv := part.global_transform.affine_inverse()
		var sc := part.global_basis.get_scale().x
		list.append([inv * at, size * 1.6 / maxf(sc, 0.01), inv.basis * (down * size * 6.0)])
		fm.set_meta("wounds", list)
		_fur_wounds(fm, Settings.blood)


static func _fur_wounds(fm: MeshInstance3D, on: bool) -> void:
	var list: Array = fm.get_meta("wounds", [])
	var at := PackedVector4Array()
	var runs := PackedVector4Array()
	for e: Array in list:
		var p: Vector3 = e[0]
		var rv: Vector3 = e[2]
		at.append(Vector4(p.x, p.y, p.z, float(e[1])))
		runs.append(Vector4(rv.x, rv.y, rv.z, 0.0))
	while at.size() < 8:
		at.append(Vector4.ZERO)
		runs.append(Vector4.ZERO)
	var m := fm.material_override as ShaderMaterial
	m.set_shader_parameter("wounds", at)
	m.set_shader_parameter("runs", runs)
	m.set_shader_parameter("wound_n", list.size() if on else 0)


func _wound_disc(w: Node3D, col: Color, hole: bool, scl: Vector3, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _disc_mesh()
	mi.material_override = _wound_mat(col, hole)
	mi.scale = scl
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("wound_part", true)
	w.add_child(mi)
	return mi


## The visible parts a shot can go into (not the eyes, claws or wounds already there).
func _body_parts() -> Array:
	var out: Array = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree() or m.has_meta("wound_part") or m.has_meta("fur"):
			continue
		if m.mesh.get_aabb().size.length() < 0.12 or m.mesh == SCULPT.eye_mesh():   # (an eyeball turns: a wound on it would too)
			continue
		out.append(m)
	return out


## Where the line o + t d enters part m: {part, t, n (normal in the mesh's own space)} or {}. Each kind
## of mesh is tested as itself: a ball (a stretched sphere), a capsule, a cylinder or cone, a box;
## anything else as the ball inside its box.
func _part_hit(m: MeshInstance3D, o: Vector3, d: Vector3) -> Dictionary:
	var inv := m.global_transform.affine_inverse()
	var lo := inv * o
	var ld := inv.basis * d
	var mesh := m.mesh
	var r := {}
	if mesh is CapsuleMesh:
		r = _hit_capsule(lo, ld, (mesh as CapsuleMesh).radius, (mesh as CapsuleMesh).height)
	elif mesh is CylinderMesh:
		var cm := mesh as CylinderMesh
		r = _hit_frustum(lo, ld, cm.bottom_radius, cm.top_radius, cm.height)
	elif mesh is BoxMesh:
		r = _hit_box(lo, ld, (mesh as BoxMesh).size * 0.5)
	elif mesh is SphereMesh:
		var sm := mesh as SphereMesh
		r = _hit_ellipsoid(lo, ld, Vector3.ZERO, Vector3(sm.radius, sm.height * 0.5, sm.radius))
	elif SCULPT.is_sculpt(mesh):
		r = SCULPT.ray(mesh, lo, ld)
	else:
		var ab := mesh.get_aabb()
		r = _hit_ellipsoid(lo, ld, ab.get_center(), (ab.size * 0.5).max(Vector3(0.01, 0.01, 0.01)))
	if r.is_empty():
		return {}
	r["part"] = m
	return r


static func _hit_ellipsoid(lo: Vector3, ld: Vector3, c: Vector3, h: Vector3) -> Dictionary:
	var so := (lo - c) / h
	var sd := ld / h
	var a := sd.dot(sd)
	var b := so.dot(sd)
	var disc := b * b - a * (so.dot(so) - 1.0)
	if a <= 0.0 or disc < 0.0:
		return {}
	var t := (-b - sqrt(disc)) / a
	if t < 0.0:
		return {}
	var p := lo + ld * t
	return {"t": t, "n": (p - c) / (h * h)}


## A capsule along Y: `height` from end to end, `radius` round it.
static func _hit_capsule(lo: Vector3, ld: Vector3, radius: float, height: float) -> Dictionary:
	var hh := maxf(height * 0.5 - radius, 0.0)
	var best := {}
	# the side: x^2 + z^2 = r^2 between the two caps
	var a := ld.x * ld.x + ld.z * ld.z
	if a > 1e-8:
		var b := lo.x * ld.x + lo.z * ld.z
		var disc := b * b - a * (lo.x * lo.x + lo.z * lo.z - radius * radius)
		if disc >= 0.0:
			var t := (-b - sqrt(disc)) / a
			var y := lo.y + ld.y * t
			if t >= 0.0 and absf(y) <= hh:
				best = {"t": t, "n": Vector3(lo.x + ld.x * t, 0.0, lo.z + ld.z * t)}
	for cy: float in [hh, -hh]:   # the two round ends
		var h := _hit_ellipsoid(lo, ld, Vector3(0, cy, 0), Vector3(radius, radius, radius))
		if not h.is_empty() and (best.is_empty() or float(h["t"]) < float(best["t"])):
			var p := lo + ld * float(h["t"])
			if (cy > 0.0 and p.y >= cy) or (cy < 0.0 and p.y <= cy):
				best = h
	return best


## A cylinder or cone along Y, `height` tall, radius r0 at the bottom and r1 at the top, with flat ends.
static func _hit_frustum(lo: Vector3, ld: Vector3, r0: float, r1: float, height: float) -> Dictionary:
	var hh := height * 0.5
	var k := (r1 - r0) / maxf(height, 0.0001)
	var rm := (r0 + r1) * 0.5   # the radius at y = 0
	var best := {}
	var q := rm + k * lo.y
	var a := ld.x * ld.x + ld.z * ld.z - k * k * ld.y * ld.y
	var b := lo.x * ld.x + lo.z * ld.z - k * ld.y * q
	var c := lo.x * lo.x + lo.z * lo.z - q * q
	if absf(a) > 1e-8:
		var disc := b * b - a * c
		if disc >= 0.0:
			var sq := sqrt(disc)
			for t: float in [(-b - sq) / a, (-b + sq) / a]:
				var y := lo.y + ld.y * t
				if t >= 0.0 and absf(y) <= hh and rm + k * y >= 0.0 and (best.is_empty() or t < float(best["t"])):
					var p := lo + ld * t
					best = {"t": t, "n": Vector3(p.x, -k * (rm + k * p.y), p.z)}
	if absf(ld.y) > 1e-8:   # the flat ends
		for cy: float in [hh, -hh]:
			var t := (cy - lo.y) / ld.y
			var p := lo + ld * t
			var rr := r1 if cy > 0.0 else r0
			if t >= 0.0 and p.x * p.x + p.z * p.z <= rr * rr and (best.is_empty() or t < float(best["t"])):
				best = {"t": t, "n": Vector3(0, signf(cy), 0)}
	return best


static func _hit_box(lo: Vector3, ld: Vector3, h: Vector3) -> Dictionary:
	var tmin := -INF
	var tmax := INF
	var axis := 0
	var sgn := 1.0
	for i in range(3):
		if absf(ld[i]) < 1e-8:
			if absf(lo[i]) > h[i]:
				return {}
			continue
		var t1 := (-h[i] - lo[i]) / ld[i]
		var t2 := (h[i] - lo[i]) / ld[i]
		var s := -1.0
		if t1 > t2:
			var tmp := t1
			t1 = t2
			t2 = tmp
			s = 1.0
		if t1 > tmin:
			tmin = t1
			axis = i
			sgn = s
		tmax = minf(tmax, t2)
	if tmin > tmax or tmin < 0.0:
		return {}
	var n := Vector3.ZERO
	n[axis] = sgn
	return {"t": tmin, "n": n}


## How far a point (in the part's own space) is from the part's real surface: the robot checks that
## wounds sit on the skin, not inside it.
static func surface_gap(m: MeshInstance3D, lp: Vector3) -> float:
	var mesh := m.mesh
	if SCULPT.is_sculpt(mesh):
		return SCULPT.gap(mesh, lp)
	if mesh is CapsuleMesh:
		var cm := mesh as CapsuleMesh
		var hh := maxf(cm.height * 0.5 - cm.radius, 0.0)
		return (lp - Vector3(0, clampf(lp.y, -hh, hh), 0)).length() - cm.radius
	if mesh is SphereMesh:
		var sm := mesh as SphereMesh
		var h := Vector3(sm.radius, sm.height * 0.5, sm.radius)
		return ((lp / h).length() - 1.0) * minf(h.x, h.y)
	if mesh is BoxMesh:
		var hb := (mesh as BoxMesh).size * 0.5
		return maxf(maxf(absf(lp.x) - hb.x, absf(lp.y) - hb.y), absf(lp.z) - hb.z)
	if mesh is CylinderMesh:
		var cy := mesh as CylinderMesh
		var rr := lerpf(cy.bottom_radius, cy.top_radius, clampf(lp.y / cy.height + 0.5, 0.0, 1.0))
		return maxf(Vector2(lp.x, lp.z).length() - rr, absf(lp.y) - cy.height * 0.5)
	return 0.0


## Someone is skinning it: the body comes apart as their bar fills (`at` 0 to 1), on every computer with Blood on.
func butchering() -> Node3D:
	if butcher == null and Settings.blood and state == DEAD and type != "fairy" and model != null and is_inside_tree():
		set_detail(0, true)      # (one from underneath a heap: all of it again)
		butcher = BUTCHER.new()
		add_child(butcher)
		butcher.setup(self)
	return butcher


## It's been taken. With Blood on, what's left lies there a few seconds and sinks away; with it off it just goes.
func taken() -> void:
	harvested = true
	if _bundle:
		_bundle.visible = false
	var b = butchering()
	if b:
		b.finish()
		if not Settings.blood:
			return
		var tw := create_tween()
		tw.tween_interval(5.5)
		tw.tween_property(model, "position:y", model.position.y - 0.7 * float(cfg["height"]), 2.0)
		tw.parallel().tween_property(b, "position:y", -0.7 * float(cfg["height"]), 2.0)
		return
	var tw2 := create_tween()
	tw2.tween_property(model, "scale", Vector3(1.0, 0.2, 1.0), 0.6)
	tw2.tween_callback(func() -> void: model.visible = false)


## The Blood setting turned off (or on): hide (or show) the wounds already on this body. One that's partly skinned
## lies there as a tied-up bundle instead, while Blood is off.
func show_wounds(on: bool) -> void:
	if butcher:
		butcher.visible = on
		model.visible = on
		if _bundle == null and not on and not harvested:
			_bundle = Node3D.new()
			add_child(_bundle)
			var s := clampf(float(cfg["height"]) * 0.22, 0.12, 0.42)
			Mats.ball(_bundle, s, Vector3(0, s * 0.55, 0), Mats.solid(Color(0.42, 0.34, 0.22), 1.0), Vector3(1.5, 0.75, 1.0), 12)
			for x: float in [-0.5, 0.5]:
				Mats.cyl(_bundle, s * 0.82, s * 0.82, s * 0.09, Vector3(x * s, s * 0.55, 0), Mats.solid(Color(0.2, 0.14, 0.08), 1.0), Vector3(0, 0, PI * 0.5), 14)
		if _bundle:
			_bundle.visible = not on and not harvested
	SCULPT.show_blood(on)   # the old blood round their mouths and on their claws
	for n in model.find_children("*", "Node3D", true, false):
		if n.has_meta("wound"):
			(n as Node3D).visible = on
		elif n.has_meta("wounds"):
			_fur_wounds(n as MeshInstance3D, on)


static var _disc: CylinderMesh
static var _wound_mats := {}


static func _disc_mesh() -> CylinderMesh:
	if _disc == null:
		_disc = CylinderMesh.new()
		_disc.top_radius = 0.5
		_disc.bottom_radius = 0.5
		_disc.height = 0.006
		_disc.radial_segments = 12
		_disc.rings = 1
	return _disc


## Wet and glossy: the ring is the blood around the wound, the hole is nearly black.
static func _wound_mat(col: Color, hole: bool) -> StandardMaterial3D:
	var key := "%s%s" % [col.to_html(), str(hole)]
	if not _wound_mats.has(key):
		var m := StandardMaterial3D.new()
		# fresh blood is a bright, wet red (greys: green); the hole itself is nearly black
		var wet := Color(minf(col.r * 1.7, 1.0), minf(col.g * 1.7, 1.0), minf(col.b * 1.7, 1.0))
		m.albedo_color = Color(col.r * 0.2, col.g * 0.2, col.b * 0.2) if hole else wet
		m.roughness = 0.35 if hole else 0.42
		m.metallic_specular = 0.45
		_wound_mats[key] = m
	return _wound_mats[key]


## A body with loot on it glows softly and has a bouncing golden arrow with what it's worth over it, so
## it's easy to find again (at night, through the trees) and nobody walks off without the harvest.
func _loot_marker() -> void:
	var want := has_loot() and model.scale.y > 0.5
	if want and _loot_mark == null:
		_loot_mark = Node3D.new()
		_loot_mark.name = "LootMark"
		add_child(_loot_mark)
		_loot_mark.top_level = true   # upright and unturned, whatever the body does
		var gold := StandardMaterial3D.new()
		gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gold.albedo_color = Color(1.0, 0.82, 0.2)
		gold.no_depth_test = true    # seen through trees and grass
		gold.render_priority = 10
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.24
		cone.bottom_radius = 0.0
		cone.height = 0.42
		cone.radial_segments = 12
		tip.mesh = cone
		tip.material_override = gold
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tip.visibility_range_end = 140.0
		_loot_mark.add_child(tip)
		var shaft := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.08
		cyl.bottom_radius = 0.08
		cyl.height = 0.4
		cyl.radial_segments = 8
		shaft.mesh = cyl
		shaft.material_override = gold
		shaft.position = Vector3(0, 0.4, 0)
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.visibility_range_end = 140.0
		_loot_mark.add_child(shaft)
		var lbl := Label3D.new()
		lbl.name = "Worth"
		lbl.text = "%s\n$%d at Mae's" % [str(cfg["name"]), loot_worth()]
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.render_priority = 11
		lbl.outline_render_priority = 10
		lbl.font_size = 44
		lbl.outline_size = 12
		lbl.pixel_size = 0.005
		lbl.modulate = Color(1.0, 0.92, 0.6)
		lbl.outline_modulate = Color(0.1, 0.06, 0.0, 0.9)
		lbl.position = Vector3(0, 1.0, 0)
		lbl.visibility_range_end = 45.0
		_loot_mark.add_child(lbl)
		_set_glow(true)
	elif not want and _loot_mark:
		_loot_mark.queue_free()
		_loot_mark = null
		_set_glow(false)
	if _loot_mark:
		_bob_mark()


var _detail := 0


## A body among very many (Game._body_detail): 0 = all of it, 1 = its thinner fur only, 2 = no fur, glow or shadow, 3 = not
## drawn (under a heap of others). `mark`: the arrow over it shows (one is enough for a heap).
func set_detail(level: int, mark: bool) -> void:
	if _loot_mark:
		_loot_mark.visible = mark
		(_loot_mark.get_node("Worth") as Node3D).visible = level == 0
	if level == _detail or butcher != null or harvested:
		return
	model.visible = level < 3
	if level == 3:
		_detail = 3
		return
	_detail = level
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("fur"):
			var near := not mi.has_meta("far_fur")
			mi.visible = level == 0 or (level == 1 and not near)
			if not near:
				mi.visibility_range_begin = SCULPT.FUR_NEAR if level == 0 else 0.0
		else:
			if not mi.has_meta("shadow"):
				mi.set_meta("shadow", mi.cast_shadow)
			mi.cast_shadow = mi.get_meta("shadow") if level < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if not mi.has_meta("wound_part"):
				mi.material_overlay = _glow_mat if _glowing and level < 2 else null


func _bob_mark() -> void:
	var lie := clampf(float(cfg["height"]) * 0.55, 0.35, 1.4)   # how high the body lies on the ground
	_loot_mark.global_position = global_position + Vector3(0, lie + 0.75 + sin(t * 3.0) * 0.15, 0)
	_loot_mark.rotation.y = t * 1.6


static var _glow_mat: ShaderMaterial


## A soft golden rim on every part of the body, pulsing, so it stands out in the dark.
func _set_glow(on: bool) -> void:
	if on == _glowing:
		return
	_glowing = on
	if on and _glow_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec3 rim : source_color = vec3(1.0, 0.78, 0.25);
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float pulse = 0.55 + 0.45 * sin(TIME * 3.0);
	ALBEDO = rim * (0.12 + f * 0.9) * pulse;
}
"""
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = sh
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if not mi.has_meta("wound_part") and not mi.has_meta("fur"):   # the body glows, not its wounds or fur
			(mi as MeshInstance3D).material_overlay = _glow_mat if on else null


func _animate(delta: float) -> void:
	# flames on anything that's burning (the host knows burn_t, everyone else gets the flag)
	var on_fire := burn_t > 0.0 if multiplayer.is_server() else burning
	if on_fire and state != DEAD and _burn_fx == null:
		_burn_fx = Mats.fire(self, clampf(float(cfg["height"]) * 0.7, 0.5, 2.2), true)
		_burn_fx.position = Vector3(0, float(cfg["height"]) * 0.45, 0)
	elif _burn_fx and (not on_fire or state == DEAD):
		_burn_fx.queue_free()
		_burn_fx = null
	if _burn_fx:
		Mats.flicker(_burn_fx, t * 1.3)
	var flat := global_position - prev_pos
	_vis_vy = lerpf(_vis_vy, flat.y / maxf(delta, 0.001), 0.15)
	flat.y = 0.0
	vis_speed = lerpf(vis_speed, flat.length() / maxf(delta, 0.001), 0.15)
	prev_pos = global_position
	anim_phase += vis_speed * delta * (6.0 if float(cfg["height"]) < 1.0 else 3.0)
	voice_cd -= delta
	if not multiplayer.is_server() and pose_t > 0.0:
		pose_t -= delta
	# a wounded creature leaves drops of blood behind it: follow them, even in the dark
	_since_wound += delta
	if _wounds > 0 and state != DEAD and type != "fairy" and Settings.blood and _since_wound < 75.0 and _drops_left > 0:
		_trail_d += vis_speed * delta
		if _trail_d > _next_drip:
			_trail_d = 0.0
			_next_drip = randf_range(1.6, 3.0) / minf(float(_wounds), 3.0)
			var lp: Player = game.local_player
			if lp and lp.global_position.distance_to(global_position) < 80.0 \
					and Mats.drip(game, global_position + Vector3.UP * 0.3, blood_color()):
				drips += 1
				_drops_left -= 1
	if _finishing():
		return   # (a kill scene is posing it: pose_finisher)
	if state == DEAD or pose == POSE_DEAD:
		_lain += delta
		_loot_marker()
		if motion.gape < 0.35:   # its mouth falls open
			motion.gape += delta
			motion.set_gape(motion.gape)
		if butcher == null:   # (its legs may not be on it any more)
			motion.lie_down(delta)
		_slope_cd -= delta
		if _slope_cd <= 0.0:   # (along the ground it lies on: level on a hillside, its head was in the hill)
			_slope_cd = 0.4
			var l := float(cfg["height"]) * 0.75 if rig["kind"] == "biped" else float(cfg["height"]) * 0.6
			var f := Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * l
			var here := _lie_y(global_position)
			if rig["kind"] == "biped":   # on its back, its head behind it
				_slope = clampf(atan2(_lie_y(global_position - f) - here, l), -0.9, 0.9)
			else:
				_slope = clampf(atan2(_lie_y(global_position - f) - _lie_y(global_position + f), l * 2.0), -0.9, 0.9)
		if harvested and butcher:
			pass   # (sinking away: taken())
		elif rig["kind"] == "biped":
			model.rotation.x = lerpf(model.rotation.x, -PI * 0.5 + _slope, 1.0 - exp(-5.0 * delta))
			model.position.y = lerpf(model.position.y, 0.2, 1.0 - exp(-5.0 * delta))
		else:
			model.rotation.z = lerpf(model.rotation.z, PI * 0.5, 1.0 - exp(-5.0 * delta))
			model.rotation.x = lerpf(model.rotation.x, _slope, 1.0 - exp(-5.0 * delta))
		var eyes0: StandardMaterial3D = rig["eyes"]
		eyes0.emission_energy_multiplier = lerpf(eyes0.emission_energy_multiplier, 0.0, delta)
		if rig.has("light"):
			(rig["light"] as OmniLight3D).light_energy = lerpf((rig["light"] as OmniLight3D).light_energy, 0.0, delta)
		return
	if type == "mothman":
		_moth_visuals(delta)
	Models.animate_creature(rig, anim_phase, vis_speed, t, pose)
	if motion.ok:
		_pose_body(delta)
	if rig.has("tail"):
		var tl: Node3D = rig["tail"]
		tl.rotation.y = sin(t * 1.3 + cid) * 0.25
		tl.rotation.x = sin(t * 0.9) * 0.08 + minf(vis_speed, 4.0) * 0.06
	# lean in so the face sits at the window
	if pose == POSE_PEEK:
		# (where its head really is: it stoops now, and stands with its knees bent)
		var head_y: float = model.to_local((rig["head"] as Node3D).global_position).y * model.scale.y
		var want := clampf(peek_head_y - global_position.y - head_y, -1.6, 1.2)
		model.position.y = lerpf(model.position.y, want, 1.0 - exp(-4.0 * delta))
	elif group == "witch" and not _crone:
		_rear_anim(delta)
	else:
		model.position.y = lerpf(model.position.y, 0.0, 1.0 - exp(-6.0 * delta))
	if _tumble_t > 0.0:
		# a backflip about the belly, with a little hop, landing on its feet
		_tumble_t -= delta
		var k := 1.0 - clampf(_tumble_t / TUMBLE_LEN, 0.0, 1.0)
		var ang := -TAU * k * k * (3.0 - 2.0 * k)
		var c := float(cfg["height"]) * 0.45
		model.rotation.x = ang
		model.position = Vector3(0.0, c - c * cos(ang) + 0.45 * sin(PI * k), -c * sin(ang))
	elif type == "grey":
		model.rotation.x = 0.0
		model.position.z = 0.0
	var eyes: StandardMaterial3D = rig["eyes"]
	if type == "mothman":
		# faint red eyes that flare when a flashlight catches them
		eyes.emission_energy_multiplier = lerpf(eyes.emission_energy_multiplier, 14.0 if lit else (3.0 if state == CHASE else 1.6), 1.0 - exp(-(12.0 if lit else 3.0) * delta))
		var el: OmniLight3D = rig["light"]
		el.light_energy = lerpf(el.light_energy, 1.8 if lit else 0.0, 1.0 - exp(-8.0 * delta))
		el.visible = el.light_energy > 0.02
		return
	var chasing := state == CHASE or state == ATTACK or pose == POSE_PEEK
	# close up you see the eye itself, and its pupil; from far off, only the shine (more of it in a flashlight)
	var cam := get_viewport().get_camera_3d()
	var far := smoothstep(2.5, 13.0, cam.global_position.distance_to(global_position)) if cam else 1.0
	var base := 4.0 if group == "stalker" or type == "dwarf" else 1.5
	if type == "fairy":
		base = 5.0
	eyes.emission_energy_multiplier = lerpf(eyes.emission_energy_multiplier, maxf(base * (2.2 if chasing else 1.0), 18.0 if _shine and far > 0.3 and group != "prey" else 0.0) * lerpf(0.22, 1.0, far), 1.0 - exp(-6.0 * delta))


## Everyone: how it stands and moves, where it looks, and its breathing when it's close (monster_motion.gd).
func _pose_body(delta: float) -> void:
	_watch_cd -= delta
	if _watch_cd <= 0.0:
		_watch_cd = 0.25
		_watcher = null
		var best := 45.0 if state == STALK or state == CHASE or state == ATTACK or state == HARASS or pose == POSE_PEEK else (12.0 if group == "prey" else 18.0)
		for id in game.players:
			var p: Player = game.players[id]
			var d := p.global_position.distance_to(global_position) * (1.0 if p.alive() else 1.6)
			if d < best:
				best = d
				_watcher = p
		var me: Player = game.local_player
		_shine = me != null and me.light_on() and me.light_hits((rig["head"] as Node3D).global_position) > 0.0
	var look := Vector3.INF
	if _watcher and is_instance_valid(_watcher):
		look = _watcher.eye_pos()
	motion.chasing = state == CHASE or state == ATTACK
	motion.stalking = state == STALK or state == PERIMETER or state == HARASS
	motion.wounds = _wounds
	motion.tree_lean = lean_side if state == STALK and vis_speed < 2.0 else 0.0
	motion.update(delta, t, vis_speed, POSE_NONE if pose == POSE_REAR else pose, look)
	if type == "wendigo":   # on all fours it's a lower target
		_size_cap()
	if group == "stalker" or group == "hidebehind" or group == "witch":
		_breathing(delta)


## How much the woods hold their breath for the local player because of this one: 0..1. Game quietens the
## crickets, the wind and the owls by it (Game._update_threat).
func hush() -> float:
	if state != STALK and state != PERIMETER and state != SEARCH and state != INVESTIGATE and state != HARASS:
		return 0.0
	if (group != "stalker" and group != "hidebehind" and group != "witch") or type == "mothman" or (group == "witch" and not _crone):
		return 0.0
	var lp: Player = game.local_player
	if lp == null:
		return 0.0
	return 1.0 - smoothstep(16.0, 27.0, lp.global_position.distance_to(global_position))


## Once it has been quiet for a few seconds: something breathing, out there.
func _breathing(delta: float) -> void:
	_near_t = _near_t + delta if hush() > 0.6 else 0.0
	_breath_cd -= delta
	if _near_t > 3.5 and _breath_cd <= 0.0:
		_breath_cd = randf_range(4.5, 8.0)
		Sfx.play_at("mon_breath", global_position + Vector3.UP * float(cfg["height"]) * 0.8, 3.0,
			{"bigfoot": 0.72, "wendigo": 0.9, "grafton": 0.62, "witch": 1.25, "hidebehind": 1.1}.get(type, 1.0) * randf_range(0.95, 1.05), 34.0)
		if type == "wendigo" or type == "hidebehind" or group == "witch":
			Sfx.play_at("mon_click", global_position + Vector3.UP * float(cfg["height"]) * 0.8, -4.0, randf_range(0.8, 1.2), 24.0)


# ------------------------------------------------------------ killing someone (death_scene.gd plays it)
## Poses the body for a kill, `at` seconds in (4 s: 0-0.7 it lunges and grabs, to 1.6 it lifts or pins them, to
## 3.2 it tears at them, then it drops them and roars). Runs on every computer: no AI, no physics, no sounds. While
## this is called every frame nothing else moves the body; when the calls stop it goes back to normal by itself.
func pose_finisher(at: float) -> void:
	_fin_ms = Time.get_ticks_msec()
	_fin_frame = Engine.get_physics_frames()
	_fin_t = at
	if motion == null or rig.is_empty():
		return
	if not _fin_was:
		_fin_was = true
		model.position = Vector3.ZERO
		model.rotation = Vector3.ZERO
	motion.finisher(at)
	(rig["eyes"] as StandardMaterial3D).emission_energy_multiplier = 1.4 + (2.5 if at > 3.2 else 0.0)


## Where the victim's chest is held right now (global): Y from their hips to their head, Z out of their chest
## (they face it). When it lets go at 3.2 s this falls to the ground in front of it and lies on its back.
func finisher_hold() -> Transform3D:
	if motion == null:
		return global_transform
	return motion.hold(_fin_t)


## "maul": pinned to the ground and torn. "lift": held up and torn. "carry": taken up into the air and dropped.
## "quiet": no wound at all, only something eerie.
func finisher_style() -> String:
	return MOTION.style_of("witch_crone" if _crone else type)


## Being posed by a kill scene right now?
func _finishing() -> bool:
	# (both: one long, stuttering frame in the middle of a kill mustn't let go of it)
	var on := finishing or Time.get_ticks_msec() - _fin_ms < 400 or Engine.get_physics_frames() - _fin_frame < 10
	if _fin_was and not on:
		_fin_was = false
		motion.reset()
	return on


# ------------------------------------------------------------ the Hidebehind
## Is anyone looking at this spot (at chest height)? In their view, close enough to make it out in the
## dark (or in a flashlight's reach), with nothing in the way.
func _hb_seen_at(pos: Vector3) -> bool:
	var at := pos + Vector3.UP * float(cfg["height"]) * 0.6
	for id in game.players:
		var p: Player = game.players[id]
		if not p.alive() or p.in_building:
			continue
		var to := at - p.eye_pos()
		var d := to.length()
		var reach := 40.0 * clampf(game.visibility, 0.6, 1.25)
		if p.light_on():
			reach = maxf(reach, 45.0)
		# a friend's look straight from the network, not the smoothed copy (that trails it by a moment)
		var look := p.look_dir() if p.is_local else Basis.from_euler(Vector3(p.net_pitch, p.net_yaw, 0.0)) * Vector3.FORWARD
		if d > reach or d < 0.01 or look.dot(to / d) < 0.6:
			continue
		if game.line_of_sight(p.eye_pos(), at):
			return true
	return false


## Every frame (host): frozen while anyone looks at it; stared at for long, it slips away behind the trees.
func _hb_frame(delta: float) -> void:
	# burning, it just runs (no freezing, no slipping away behind you with the fire)
	_hb_frozen = state != DEAD and burn_t <= 0.0 and _hb_seen_at(global_position)
	_hb_unseen = 0.0 if _hb_frozen else _hb_unseen + delta
	if _hb_frozen:
		_hb_watch += delta
		if _hb_watch > 1.3:
			_hb_slip(18.0, 28.0)
	else:
		_hb_watch = maxf(0.0, _hb_watch - delta * 0.5)


## The Hidebehind (a lumberjack tall tale). At night it creeps up behind whoever is nearest, fast, but only
## while nobody is looking (_hb_frame). Close behind you, twigs snap. If it reaches your back unseen it grabs
## you, and is gone for a while. Watch each other's backs.
func _think_hidebehind() -> void:
	if game.ride_on:   # the train ride brings its own monsters
		depart()
		return
	if state == FLEE:
		return
	_hb_cd -= 0.2
	if burn_t > 0.0:
		_hurry = false
		var fp := game.nearest_player(global_position, false)
		_start_flee(fp.global_position if fp else global_position, 4.0)
		return
	var p := game.nearest_player(global_position, true)
	if p == null or p.in_building or p.global_position.distance_to(global_position) > 120.0:
		_hurry = false
		_wander_tick(10.0, 25.0)
		return
	target_id = p.peer_id
	var back := p.look_dir()
	back.y = 0.0
	back = back.normalized() if back.length() > 0.01 else Vector3.FORWARD
	var d := p.global_position.distance_to(global_position)
	if _hb_cd > 0.0:
		# hanging back, well behind them, out of sight
		_hurry = false
		if state != WANDER or st > state_len or _flat_dist(goal) < 2.0:
			_set_state(WANDER, 5.0)
			goal = p.global_position - back * 26.0
		return
	_hurry = true
	_set_state(WANDER, 3.0)
	goal = p.global_position - back * 0.9
	if d < 14.0 and game.now > _hb_snap:
		_hb_snap = game.now + randf_range(3.0, 6.0)
		_event("creak")
	# the first moment it's close behind someone, they hear it (and are told to look back)
	if d < 10.0 and game.now - _hb_hinted > 20.0:
		_hb_hinted = game.now
		_event("creak")
		_event("behind", p.peer_id)
	# a grab needs a moment unseen (a friend who just spun round isn't grabbed), and nothing in between
	if d < float(cfg["attack_range"]) and atk_cd <= 0.0 and not _hb_frozen and _hb_unseen > 0.35 \
			and game.line_of_sight(global_position + Vector3.UP * 1.4, p.eye_pos()):
		atk_cd = float(cfg["attack_cd"])
		grabs += 1
		game.damage_player(p.peer_id, float(cfg["damage"]) * game.difficulty, global_position, float(cfg.get("knockback", 0.0)), cid)
		if finishing:
			return
		_event("grab", p.peer_id)
		_hb_cd = randf_range(15.0, 25.0)
		_hb_slip(25.0, 35.0)


## Gone behind the trees: back somewhere behind whoever is nearest, out of everyone's sight.
func _hb_slip(rmin: float, rmax: float) -> void:
	var p := game.nearest_player(global_position, false)
	var from := global_position
	var spot := Vector3.INF
	if p:
		var back := p.look_dir()
		back.y = 0.0
		back = back.normalized() if back.length() > 0.01 else Vector3.FORWARD
		var t: Terrain = game.world.terrain
		for i in range(14):
			var c := p.global_position - back.rotated(Vector3.UP, randf_range(-0.9, 0.9)) * randf_range(rmin, rmax)
			if not t.in_bounds(c.x, c.z, 30.0):
				continue
			c.y = t.sample(c.x, c.z)
			if c.y < Terrain.WATER + 0.3 or (game.world.gorge and game.world.gorge.inside(c.x, c.z, 3.0)) or game.world.in_town(c, 10.0) or game.world.building_at(c + Vector3.UP) != null or _hb_seen_at(c):
				continue
			spot = c
			break
	if spot == Vector3.INF:
		for i in range(4):
			var rp := game.world.random_point(p.global_position if p else global_position, rmin, rmax)
			if rp != Vector3.INF and not _hb_seen_at(rp):
				spot = rp
				break
	if spot == Vector3.INF:
		# nowhere out of sight (in the middle of town, say): it gives up for tonight
		_hb_watch = 0.0
		_hb_frozen = false
		depart()
		return
	_event("slip", from)
	global_position = Vector3(spot.x, game.world.terrain.sample(spot.x, spot.z) + 0.3, spot.z)
	prev_pos = global_position
	velocity = Vector3.ZERO
	_hb_watch = 0.0
	_hb_frozen = false
	_set_state(WANDER, 2.0)
	goal = global_position


# ------------------------------------------------------------ the Tailypo
## The Tailypo (an Appalachian tale). With its tail it's a shy night critter that runs from people. Once
## someone has taken its tail it comes every night for it: it scratches at the door and peers in at the
## windows of wherever you are, crying for its tail, and outside it creeps right up to you (it never
## bites). Give the tail back (E when it's close) and it goes off happy.
func _think_tailypo() -> void:
	if state == FLEE or state == LEAP:
		return
	if not tailless:
		_think_prey()
		return
	var p := game.nearest_player(global_position, true)
	if game.now > _howl_at:
		_howl_at = game.now + randf_range(8.0, 14.0)
		_event("chant")
	if state == HARASS:
		if p == null or not p.in_building:
			harass = {}
			_set_state(WANDER, 2.0)
		return
	if p == null:
		_wander_tick(8.0, 20.0)
		return
	if p.in_building:
		var b := game.world.building_at(p.global_position + Vector3.UP * 0.5)
		if b:
			# hurry to the house first (it can come from far off), then scratch at the door
			var door: Vector3 = b.door_spot()["stand"]
			if _flat_dist(door) > 6.0:
				_hurry = true
				_set_state(WANDER, 3.0)
				goal = door
				return
			_hurry = false
			_start_harass(b)
			return
	_hurry = false
	target_id = p.peer_id
	face_point = p.global_position
	var to := global_position - p.global_position
	to.y = 0.0
	if to.length() > 2.0:   # (close enough to hand its tail back, even with you a little uphill)
		_set_state(WANDER, 3.0)
		goal = p.global_position + to.normalized() * 1.4
	elif state != IDLE:
		_set_state(IDLE, 2.0)


# ------------------------------------------------------------ the Hollow Witch
## By day, a white doe that's wrong: she doesn't run from people, she stands and stares at them, now and
## then rises up on her back legs, and only walks (never runs) away from someone who comes right up to
## her. By night, an old woman who keeps 12-16 m off whoever is nearest, among the trees, cackling, and
## lashes out at anyone who gets within reach, then is gone (_vanish). A flashlight held on her makes
## her shriek and vanish too.
func _think_witch() -> void:
	if state == FLEE:
		return
	var p := game.nearest_player(global_position, true)
	var d := p.global_position.distance_to(global_position) if p else INF
	if not _crone:
		if p and d < 7.0:
			if state != WANDER or _flat_dist(goal) < 1.5:
				var away := global_position - p.global_position
				away.y = 0.0
				_set_state(WANDER, 6.0)
				goal = global_position + away.normalized() * 12.0
			return
		if p and d < 32.0:
			if state != IDLE or st > state_len:
				_set_state(IDLE, randf_range(3.0, 6.0))
			face_point = p.global_position
			_rear_cd -= 0.2
			if _rear_cd <= 0.0 and d > 8.0 and pose == POSE_NONE:
				_rear_cd = randf_range(7.0, 14.0)
				pose = POSE_REAR
				pose_t = 2.8
				_event("rear")
			return
		_wander_tick(8.0, 20.0)
		return
	if p == null or d > 60.0 or p.in_building:
		_wander_tick(10.0, 25.0)
		return
	target_id = p.peer_id
	if game.now > _howl_at:
		_howl_at = game.now + randf_range(10.0, 22.0)
		_event("cackle")
	if state == CHASE or state == ATTACK:
		if st > 5.0:
			_set_state(STALK, 20.0)
		return
	if d < 3.0 and atk_cd <= 0.0:
		_set_state(CHASE, 5.0)
	elif state != STALK:
		_set_state(STALK, 20.0)


## Swap between the white doe and the old woman (everyone does this: the host at dusk and dawn, the
## others from its net flags). Wounds on the old shape go with it. `force` rebuilds it anyway (at death:
## a fresh doe, not one still standing up on her back legs).
func _set_form(crone: bool, force: bool = false) -> void:
	if crone == _crone and not force:
		return
	_crone = crone
	var glowing := _glowing
	if glowing:
		_set_glow(false)
	head_hit = null
	skull = null
	if model:
		model.queue_free()
	rig = Models.creature("witch_crone" if crone else "witch")
	Mats.off_decals(rig["root"])
	model = rig["root"]
	add_child(model)
	motion = MOTION.new(rig, "witch_crone" if crone else type, cid)
	motion.settle()
	_add_head_hitbox()
	_add_body_hitboxes()
	if state == DEAD:
		_hitbox_off()
	_rear_a = 0.0
	_wounds = 0
	if glowing:
		_set_glow(true)


## Host: gone in a breath of mist, and back somewhere out of sight 35-60 m from whoever is nearest.
func _vanish() -> void:
	var np := game.nearest_player(global_position, false)
	var to := game.world.random_point(np.global_position if np else global_position, 35.0, 60.0)
	if to == Vector3.INF:
		return
	_event("vanish", global_position)
	to.y = game.world.terrain.sample(to.x, to.z) + 0.3
	global_position = to
	prev_pos = to
	velocity = Vector3.ZERO
	pose = POSE_NONE
	_set_state(WANDER, 4.0)
	goal = to


## The white doe rising up on her back legs (POSE_REAR): she pivots at the hips, the hind legs stay
## straight down, the front legs hang and her head stays level, watching you.
const REAR_HIP := Vector3(0, 1.02, -0.45)


func _rear_anim(delta: float) -> void:
	_rear_a = lerpf(_rear_a, 0.95 if pose == POSE_REAR else 0.0, 1.0 - exp(-4.0 * delta))
	var r := Basis(Vector3.RIGHT, -_rear_a)
	model.basis = r
	model.position = REAR_HIP - r * REAR_HIP
	if _rear_a < 0.01:
		return
	var legs: Array = rig["legs"]
	var shins: Array = rig.get("shins", [])
	for i in range(legs.size()):
		var lg: Node3D = legs[i]
		lg.rotation.x = (-0.4 * _rear_a) if i < 2 else _rear_a
		if i < 2 and i < shins.size():
			(shins[i] as Node3D).rotation.x = 1.5 * _rear_a
	(rig["head"] as Node3D).rotation.x = 0.75 * _rear_a


# ------------------------------------------------------------ mothman
## PERCH (perch set): sits exactly there with its wings folded, turning to watch the nearest person. Someone
## within PERCH_SPOOK (flat distance), a flashlight on it, a shot or a flame: it shrieks, spreads its wings,
## flies up and away and is removed a few seconds later. It never attacks from a perch.
## HUNT (no perch): circles 8-14 m above the ground around its target (STALK), swoops at them (CHASE),
## strikes and climbs back up (ATTACK). A flashlight held on it ~1.5 s drives it off for ~8 s (FLEE).
## Flight is kinematic (no collisions) so trees can't snag it; it pulls up over buildings and terrain.
func _moth_ai(delta: float) -> void:
	var lo := _moth_light()
	lit = int(lo["count"]) > 0
	if lit and not _was_lit and _reveal_cd <= 0.0:
		_reveal_cd = 20.0
		_event("revealed", int(lo["pid"]))
	_was_lit = lit
	if perch != Vector3.INF and not _sighting:
		_moth_perch(delta)
		return
	_airborne = true
	if _home == Vector3.INF:
		_home = global_position
	if leaving:
		if state != FLEE:
			_moth_flee(_nearest_player_pos(), 30.0)
		_moth_flee_tick(delta)
		return
	var aggro := float(cfg["aggro"])
	var tp := _target()
	if tp == null or not tp.alive() or _flat_dist(tp.global_position) > aggro * 1.5:
		var old := target_id
		var p := game.nearest_player(global_position, true)
		target_id = p.peer_id if p and _flat_dist(p.global_position) < aggro else 0
		tp = _target()
		if target_id != old:
			_tgt_prev = Vector3.INF
	_track_target(tp, delta)
	# a flashlight held on it drives it off for a while
	var fear := float(cfg.get("light_fear", 0.0)) * float(game.diff.get("light_fear", 1.0))
	if lit and state != FLEE:
		exposure += delta * fear * int(lo["count"])
		if exposure >= 1.0:
			_moth_flee(lo["from"], float(cfg.get("flee_time", 8.0)))
			_event("shriek")
	elif not lit:
		exposure = maxf(0.0, exposure - delta * 0.5)
	if sound_cd <= 0.0:
		sound_cd = randf_range(14.0, 30.0)
		if state == STALK:
			_event("call")
	var can_dive := tp != null and tp.alive() and not tp.in_building and not game.world.in_town(tp.global_position) \
		and game.fire_zone_at(tp.global_position, 1.0).is_empty() and not game.world.under_cover(tp.global_position)
	match state:
		FLEE:
			_moth_flee_tick(delta)
			if st > state_len:
				_moth_circle_start()
		CHASE:
			_moth_dive_tick(delta, tp, can_dive)
		ATTACK:
			# climbing back up out of the swoop
			_moth_fly(delta, _climb_dir * float(cfg["walk"]) * 0.9 + Vector3(0, 7.0, 0) + Vector3(_tgt_vel.x, 0.0, _tgt_vel.z) * 0.5, 22.0)
			if st > state_len or global_position.y - _ground_y(global_position) > _alt - 2.0:
				_moth_circle_start()
		STALK:
			_moth_circle(delta)
			if st > state_len:
				# only swoop from the circle, never from way out (coming back after being driven off)
				if can_dive and _flat_dist(tp.global_position) < _orbit_r + 8.0:
					_moth_dive_start(tp)
				elif st > state_len * 2.0:
					_moth_circle_start()
		_:
			_moth_circle_start()
			_moth_circle(delta)


## Like game.light_on, but out to the flashlight's full 34 m reach: up a water tower or circling overhead,
## the mothman is often past the 24 m that counts for ground monsters.
func _moth_light() -> Dictionary:
	var count := 0
	var who := 0
	var from := Vector3.ZERO
	var chest := global_position + Vector3(0, float(cfg["height"]) * 0.65, 0)
	for id in game.players:
		var p: Player = game.players[id]
		if not p.light_on():
			continue
		var eye := p.eye_pos()
		var to := chest - eye
		var d := to.length()
		if d > 34.0 or d < 0.1:
			continue
		if p.look_dir().dot(to / d) < 0.92:
			continue
		if not game.line_of_sight(eye, chest):
			continue
		count += 1
		from = eye
		who = int(id)
	if game.world.cinder and game.world.cinder.more and game.world.cinder.more.beam_on(game, chest):   # the fire tower's searchlight
		count += 3
		from = game.world.cinder.more.tower["cab"]
	return {"count": count, "from": from, "pid": who}


func _ground_y(p: Vector3) -> float:
	return maxf(game.world.terrain.sample(p.x, p.z), Terrain.WATER)


## The target's velocity, measured from where it actually is (riders on a moving train are moved
## kinematically, and remote players arrive in network steps), so swoops lead it properly.
func _track_target(tp: Player, delta: float) -> void:
	if tp == null:
		_tgt_prev = Vector3.INF
		_tgt_vel = _tgt_vel.lerp(Vector3.ZERO, 1.0 - exp(-3.0 * delta))
		return
	if _tgt_prev == Vector3.INF:
		_tgt_prev = tp.global_position
		_tgt_dt = 0.0
		return
	_tgt_dt += delta
	if _tgt_dt >= 0.2:
		var v := (tp.global_position - _tgt_prev) / _tgt_dt
		_tgt_prev = tp.global_position
		_tgt_dt = 0.0
		_tgt_vel = _tgt_vel.lerp(v, 0.6) if v.length() < 25.0 else Vector3.ZERO


func _moth_perch(delta: float) -> void:
	_airborne = false
	velocity = Vector3.ZERO
	global_position = perch
	var p := game.nearest_player(perch, true)
	if p:
		face_point = p.global_position
	_face(delta, Vector3.ZERO)
	if lit or burn_t > 0.0 or hp < max_hp or (p and _flat_dist(p.global_position) < PERCH_SPOOK):
		_moth_takeoff(p.global_position if p else perch + Vector3(1, 0, 0))


## Off the perch with a shriek, away from `from` and up, then removed (a sighting).
func _moth_takeoff(from: Vector3) -> void:
	_sighting = true
	_airborne = true
	leaving = true
	if _depart_t < 0.0:
		_depart_t = 7.0
	_moth_flee(from, 30.0)
	velocity = Vector3(0.0, 5.0, 0.0)
	_event("shriek")


func _moth_flee(from: Vector3, dur: float) -> void:
	flee_from = from
	exposure = 0.0
	harass = {}
	leap = {}
	_set_state(FLEE, dur)


func _moth_flee_tick(delta: float) -> void:
	var away := global_position - flee_from
	away.y = 0.0
	if away.length() < 0.5:
		away = Vector3(sin(yaw), 0.0, cos(yaw))
	var climb := clampf((_ground_y(global_position) + 26.0 - global_position.y) * 0.8, -2.0, 8.0)
	_moth_fly(delta, away.normalized() * float(cfg["walk"]) + Vector3(0, climb, 0), 14.0)


func _moth_circle_start() -> void:
	_set_state(STALK, randf_range(4.5, 8.0) / game.aggression)
	_alt = randf_range(8.0, 14.0)
	_orbit_r = randf_range(12.0, 17.0)
	var c := _orbit_center()
	_orbit_a = atan2(global_position.z - c.z, global_position.x - c.x)
	if randf() < 0.3:
		_orbit_dir = -_orbit_dir


func _orbit_center() -> Vector3:
	var tp := _target()
	return tp.global_position + Vector3(_tgt_vel.x, 0.0, _tgt_vel.z) * 0.8 if tp else _home


func _moth_circle(delta: float) -> void:
	var c := _orbit_center()
	var w := _orbit_dir * 0.45
	_orbit_a = wrapf(_orbit_a + w * delta, -PI, PI)
	var want_pos := c + Vector3(cos(_orbit_a), 0.0, sin(_orbit_a)) * _orbit_r
	# over town it never swoops: it hangs higher up, a shape against the sky
	var extra := 10.0 if game.world.in_town(c) else 0.0
	want_pos.y = maxf(_ground_y(want_pos) + _alt + extra, c.y + 6.0)
	goal = want_pos
	var tangent := Vector3(-sin(_orbit_a), 0.0, cos(_orbit_a)) * (w * _orbit_r)
	var carry := Vector3(_tgt_vel.x, 0.0, _tgt_vel.z)   # keep pace with a moving target (a train)
	var want := (want_pos - global_position) * 0.8 + tangent + carry
	_moth_fly(delta, want.limit_length(float(cfg["walk"]) + carry.length()), 12.0)


func _moth_dive_start(tp: Player) -> void:
	_set_state(CHASE, 4.5)
	target_id = tp.peer_id
	_event("dive", tp.peer_id)


func _moth_dive_tick(delta: float, tp: Player, can_dive: bool) -> void:
	if not can_dive or st > state_len:
		_moth_climb_out()
		return
	var chest := tp.global_position + Vector3(0, 1.0, 0)
	var d := (global_position + Vector3(0, 1.15, 0)).distance_to(chest)
	if d < float(cfg["attack_range"]):
		_moth_strike(tp)
		return
	var spd := float(cfg["run"])
	var aim := tp.global_position + Vector3(0, 0.35, 0) + _tgt_vel * clampf(d / spd, 0.0, 1.2)
	goal = aim
	var dir := (aim - global_position).normalized()
	# far out it banks round onto the line; the last few metres it comes straight in, so it can't overshoot
	_moth_fly(delta, dir * spd, 0.0 if d < 7.0 else 40.0)
	if d < 9.0:
		pose = POSE_ATTACK   # talons out
		pose_t = 0.3


func _moth_strike(tp: Player) -> void:
	var dir := Vector3(velocity.x, 0.0, velocity.z)
	if dir.length() < 0.5:
		dir = tp.global_position - global_position
		dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	# knocked along the line of the swoop
	game.damage_player(tp.peer_id, float(cfg["damage"]) * game.difficulty, tp.global_position - dir * 2.0, float(cfg.get("knockback", 0.0)), cid)
	if finishing:
		return
	pose = POSE_ATTACK
	pose_t = 0.6
	_event("attack")
	_moth_climb_out()


func _moth_climb_out() -> void:
	var f := Vector3(velocity.x, 0.0, velocity.z)
	if f.length() < 1.0:
		f = Vector3(sin(yaw), 0.0, cos(yaw))
	_climb_dir = f.normalized()
	_set_state(ATTACK, 2.0)


func _moth_hurt(ap: Player, fire: bool) -> void:
	var from := ap.global_position if ap else global_position + Vector3(randf() - 0.5, 0.0, randf() - 0.5)
	if perch != Vector3.INF and not _sighting:
		_moth_takeoff(from)
		return
	if leaving:
		return
	if fire:
		_moth_flee(from, 5.0)
		_event("shriek")
	elif hp < max_hp * 0.25 and not _low_fled:
		_low_fled = true
		_moth_flee(from, 15.0)
		_event("shriek")
	elif state == STALK and st > 1.0 and ap and ap.alive() and randf() < 0.35:
		_moth_dive_start(ap)   # shoot at it and it may come straight for you


## Steer toward `want` (accel 0 = take it at once), move without colliding, stay above the ground and
## out of buildings, and face along the flight.
func _moth_fly(delta: float, want: Vector3, accel: float) -> void:
	if accel <= 0.0:
		velocity = want
	else:
		velocity = velocity.move_toward(want, accel * delta)
	var np := global_position + velocity * delta
	var gy := _ground_y(np)
	if np.y < gy + 0.4:
		np.y = gy + 0.4
		velocity.y = maxf(velocity.y, 0.0)
	if game.world.building_at(np + Vector3.UP * 0.6) or game.world.building_at(np + Vector3.UP * 1.8):
		np = Vector3(global_position.x, global_position.y + 6.0 * delta, global_position.z)
		velocity = Vector3(velocity.x * 0.5, maxf(velocity.y, 5.0), velocity.z * 0.5)
	global_position = np
	_face(delta, Vector3(velocity.x, 0.0, velocity.z))


## Everyone: wings, lean and wingbeat sounds from what's replicated (airborne flag + movement).
func _moth_visuals(delta: float) -> void:
	var air := _airborne
	var diving := air and _vis_vy < -3.5
	var want_k := (0.5 if diving else 1.0) if air else 0.0
	_wing_k = move_toward(_wing_k, want_k, delta * 3.5)
	var amp := 0.0
	if air and not diving:
		amp = clampf(0.45 + _vis_vy * 0.12 - vis_speed * 0.012, 0.15, 0.95)
	_flap_amp = lerpf(_flap_amp, amp, 1.0 - exp(-4.0 * delta))
	var before := sin(_flap_ph)
	_flap_ph = wrapf(_flap_ph + delta * TAU * (1.1 + _flap_amp * 0.9), 0.0, TAU)
	if air and _flap_amp > 0.3 and before > 0.0 and sin(_flap_ph) <= 0.0:
		Sfx.play_at("wingflap", global_position + Vector3.UP * 1.7, 1.0 + _flap_amp * 5.0, randf_range(0.85, 1.05), 70.0)
	var want_p := 0.12
	if air:
		want_p = lerpf(0.25, 0.95, clampf(vis_speed / 14.0, 0.0, 1.0)) + clampf(-_vis_vy * 0.04, -0.25, 0.45)
	_pitch = lerpf(_pitch, want_p, 1.0 - exp(-5.0 * delta))
	rig["air"] = air
	rig["wing_k"] = _wing_k
	rig["flap_amp"] = _flap_amp
	rig["flap_ph"] = _flap_ph
	rig["pitch"] = _pitch


# ------------------------------------------------------------ the Grafton Monster
## The Grafton Monster (Grafton, WV, 1964): a tall, white, headless thing that keeps to one stretch of the
## river at night. With no head it has no eyes, so it never sees anyone and a flashlight means nothing to
## it: it hunts by sound alone. Standing still is silent, crouch-walking (C) is very quiet; walking,
## running and above all splashing through the river are not. A gunshot brings it at a run; a thrown
## rock, a swing or a bow shot close by sends it over to listen there. So the river, which washes your
## scent away from the other monsters, is no escape from this one. It only goes after sounds near its
## river (GRAFTON_LEASH) and then walks back to it: anyone well away from the water is safe.
##   WANDER      - walking its riverbank, up to GRAFTON_BEAT m either way, wading across now and then
##   IDLE        - standing still, listening
##   INVESTIGATE - heard something: turns to it and walks over to listen there
##   CHASE       - heard someone long enough (or a gunshot, or got hurt): runs at where it last heard
##                 them, and swings at whoever is in reach when it gets there
const GRAFTON_LEASH := 38.0   # it never goes after anything further than this from the middle of the river
const GRAFTON_BEAT := 35.0    # how far up and down the river from its spot it walks
## How far off it hears someone moving (m), times the difficulty's "sight" (its one sense: Easy 0.7, Hard
## 1.15), its "hearing" and the Woodsman skill. Someone standing still (under 0.4 m/s) it can't hear at all.
const GRAFTON_EARS := {"crouch": 1.5, "walk": 8.0, "run": 22.0, "wade_crouch": 4.0, "wade": 14.0, "wade_run": 24.0}
static var _grafton_told := false   # the "it hunts by sound" tip has been shown on this computer


## How far away it hears `p` right now (0: it can't hear them at all).
func grafton_ear_range(p: Player) -> float:
	if p == null or not p.alive() or p.in_building:
		return 0.0
	# (being shoved by its own swing isn't a footstep: not the knock, and not just after it swung at you)
	if p.peer_id == target_id and atk_cd > float(cfg["attack_cd"]) - 0.9:
		return 0.0
	var spd := p._speed if not p.is_local else Vector2(p.velocity.x - p.knock.x, p.velocity.z - p.knock.z).length()
	if spd < 0.4:
		return 0.0
	var k := "crouch" if p.crouching else ("run" if p.sprinting else "walk")
	if p.in_water:
		k = "wade" if k == "walk" else "wade_" + k
	return float(GRAFTON_EARS[k]) * float(cfg.get("hearing", 1.0)) * float(game.diff.get("sight", 1.0)) * GameData.stealth_mult(p.summary)


## How loud `p` is to it: 0 (can't hear them) up to 1 (right beside it).
func _grafton_hear(p: Player) -> float:
	var r := grafton_ear_range(p)
	if r <= 0.0:
		return 0.0
	var d := p.global_position.distance_to(global_position)
	return 0.0 if d >= r else 1.0 - d / r


func _river_dist(p: Vector3) -> float:
	return game.world.terrain.river_dist(p.x, p.z)


func _think_grafton() -> void:
	if game.ride_on:   # the railway runs along the river: the ride brings its own monsters
		depart()
		return
	if state == FLEE or state == LEAP:
		return
	if river_v == INF:
		river_v = game.world.terrain.to_uv(global_position.x, global_position.z).y
	# listening: it gets surer with every sound, and forgets in a few seconds of quiet
	var best_id := 0
	var best := 0.0
	var heard := {}
	for id in game.players:
		var p: Player = game.players[id]
		var a := float(awareness.get(id, 0.0))
		var h := _grafton_hear(p)
		if h > 0.0 and _river_dist(p.global_position) < GRAFTON_LEASH:
			a += 0.15 + 0.45 * h
			heard[id] = p.global_position
		else:
			a -= 0.05
		a = clampf(a, 0.0, 1.5)
		awareness[id] = a
		if a > best:
			best = a
			best_id = id
	if best_id != 0 and best >= 0.3:
		target_id = best_id
	var fresh := heard.has(target_id) and best >= 0.3
	if fresh:
		last_known = heard[target_id]
		last_seen_t = game.now   # (for a thing with no eyes, "seen" is "heard": the chase runs at the sound)
		heard_t = game.now
	var tp := _target()
	match state:
		WANDER, IDLE:
			if fresh and best >= 1.0 and tp:
				_grafton_charge(tp)
			elif fresh:
				_grafton_listen(last_known, target_id)
			else:
				_grafton_beat()
		INVESTIGATE:
			if fresh and best >= 1.0 and tp:
				_grafton_charge(tp)
			elif fresh:
				goal = last_known
				face_point = last_known
			elif _flat_dist(goal) < 2.0 or st > state_len:
				_set_state(IDLE, randf_range(3.0, 5.0))   # nothing there now: it stands and listens
		CHASE:
			if tp == null or not tp.alive() or tp.in_building or not game.fire_zone_at(tp.global_position, 3.0).is_empty():
				_set_state(IDLE, randf_range(3.0, 5.0))
			elif _river_dist(tp.global_position) > GRAFTON_LEASH + 4.0 or _river_dist(global_position) > GRAFTON_LEASH + 8.0:
				awareness[target_id] = 0.0   # it won't leave its river for long: back to the water
				_grafton_patrol()
			elif game.now - last_seen_t > 2.5 and (_flat_dist(last_known) < 2.0 or st > state_len):
				_set_state(IDLE, randf_range(4.0, 6.0))   # lost you: it stops dead and listens
		ATTACK:
			pass
		_:
			_grafton_beat()


## Walking its stretch of riverbank, stopping now and then to listen. With nobody anywhere near for a
## while, it moves (unseen) to the stretch of river nearest someone.
func _grafton_beat() -> void:
	var np := game.nearest_player(global_position, false)
	if np and relocate_cd <= 0.0 and _flat_dist(np.global_position) > 170.0:
		relocate_cd = 40.0
		var to := game.grafton_spot(np.global_position)
		if to != Vector3.INF:
			global_position = to + Vector3.UP * 0.3
			prev_pos = global_position
			velocity = Vector3.ZERO
			river_v = game.world.terrain.to_uv(to.x, to.z).y
			_grafton_patrol()
			return
	if state == IDLE:
		if st > state_len:
			_grafton_patrol()
	elif state != WANDER or st > state_len or _flat_dist(goal) < 1.5 or goal == Vector3.ZERO or _river_dist(goal) > GRAFTON_LEASH:
		if state == WANDER and _river_dist(global_position) < GRAFTON_LEASH and randf() < 0.6:
			_set_state(IDLE, randf_range(2.0, 5.0))   # it stops to listen
		else:
			_grafton_patrol()


## Somewhere new on its stretch of river: up or down the bank, often the other side (it wades straight
## through), never into town.
func _grafton_patrol() -> void:
	var ter := game.world.terrain
	_set_state(WANDER, randf_range(12.0, 20.0))
	goal = global_position
	for i in range(10):
		var v := river_v + randf_range(-GRAFTON_BEAT, GRAFTON_BEAT)
		var at := ter.from_uv(ter.river_u(v) + (randf_range(3.0, 11.0) if not ter.cinder() else randf_range(0.0, 4.0)) * (1.0 if randf() < 0.5 else -1.0), v)
		if not ter.in_bounds(at.x, at.z, 35.0) or game.world.in_town(at, 25.0):
			continue
		var near_crossing := false   # (it keeps clear of the footbridge and Silas's place, as it spawns)
		for key in ["bridge", "silas"]:
			var lc: Vector3 = game.world.locations.get(key, Vector3.INF)
			if lc != Vector3.INF and Vector2(at.x - lc.x, at.z - lc.z).length() < 32.0:
				near_crossing = true
		if near_crossing:
			continue
		at.y = ter.sample(at.x, at.z)
		goal = at
		return


## It heard something at `at` (someone, `pid`, or a rock, a swing...: pid 0): it stops, turns to it and
## walks over to listen there.
func _grafton_listen(at: Vector3, pid: int) -> void:
	_set_state(INVESTIGATE, 12.0)
	goal = at
	last_known = at
	face_point = at
	_event("heard", pid)


## It has heard enough: it runs at the sound, arms wide.
func _grafton_charge(tp: Player) -> void:
	_gf_charged = game.now
	target_id = tp.peer_id
	_set_state(CHASE, 20.0)
	_event("charge", tp.peer_id)
	if tp.global_position.distance_to(global_position) < 14.0:
		_event("lunge", tp.peer_id)


## A sound somewhere (Game._noise, a rock landing) near its river: a gunshot brings it at a run, anything
## else it goes to listen to. Even charging, once it has lost the sound of you for a second, a rock thrown
## the other way turns it off after the new sound.
func _grafton_noise(pos: Vector3, radius: float) -> void:
	if state == ATTACK or (state == CHASE and game.now - last_seen_t < 1.0):
		return
	if pos.distance_to(global_position) > radius * float(cfg.get("hearing", 1.0)):
		return
	if _river_dist(pos) > GRAFTON_LEASH:
		return
	heard_t = game.now
	var who := game.nearest_player(pos, true)
	if radius >= 40.0 and who and who.global_position.distance_to(pos) < 3.0 and state == CHASE and game.now - _gf_charged < 6.0:
		last_known = pos   # already coming: it just runs on toward the shots
		last_seen_t = game.now
		return
	if radius >= 40.0 and who and who.global_position.distance_to(pos) < 3.0 and not who.in_building:
		# a gunshot: now it knows just where you are
		awareness[who.peer_id] = maxf(float(awareness.get(who.peer_id, 0.0)), 1.0)
		last_known = pos
		last_seen_t = game.now
		_grafton_charge(who)
	else:
		_grafton_listen(pos, 0)


## Its sounds (on every computer, from on_event). No mouth: deep breaths and a hollow moan. True when
## that's all the event does.
func _grafton_event(ev: String, data: Variant, pos: Vector3) -> bool:
	match ev:
		"growl":   # walking its riverbank: a slow, wet breath from somewhere in its chest
			Sfx.play_at("breath", pos, 4.0, randf_range(0.42, 0.5), 50.0)
			return true
		"heard", "charge":
			if ev == "heard":   # it stops dead with a sharp breath and turns to the sound
				Sfx.play_at("breath", pos, 6.0, 0.72, 45.0)
			else:   # it comes at a run, arms wide, moaning
				pose = POSE_ROAR
				pose_t = 1.0
				Sfx.play_at("howl", pos, 6.0, randf_range(0.42, 0.48), 160.0)
				Sfx.play_at("breath", pos, 6.0, 0.55, 40.0)
			if data is int and int(data) != 0 and int(data) == multiplayer.get_unique_id():
				Sfx.play("sting", -6.0)
				if not _grafton_told:
					_grafton_told = true
					game.hud.message("It heard you! The Grafton Monster has no eyes, so your light means nothing to it: it hunts by SOUND. Crouch (C) and creep away, or throw a rock (T) the other way. Splashing in the river draws it.",
						Color(0.88, 0.9, 1.0), 9.0)
			return true
		"attack":   # a heavy, slow swing of a long arm
			pose = POSE_ATTACK
			pose_t = 0.5
			Sfx.play_at("swing", pos, 6.0, 0.45, 40.0)
			Sfx.play_at("breath", pos, 3.0, 0.6, 30.0)
			return true
		"hurt":
			if voice_cd <= 0.0:
				voice_cd = 0.6   # its own voice; the wounds and blood still go on as usual
				Sfx.play_at(Sfx.own("pain", "growl"), pos, 0.0, randf_range(0.5, 0.6), 40.0)
		"shriek", "die", "burnscream":
			Sfx.play_at("howl", pos, 4.0, randf_range(0.5, 0.56), 120.0)   # a deep moan under the scream
	return false
