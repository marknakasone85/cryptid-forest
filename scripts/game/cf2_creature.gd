extends "res://scripts/game/creature.gd"
## Cryptid Forest 2's two fighting monsters. Everything not here (burning, wounds, bodies to skin, the net
## puppets, depart()) is Creature's. Made by game._spawn_c through CF2Monsters.new_creature.
##
## The Sheepsquatch (the smoke round Cinder Gap): notices you, lowers its horns and paws the ground (STALK, a
## long wind-up on Easy), then charges in a straight line like a bull (CHASE). It butts whoever it reaches
## (ATTACK: a big knock-back) and catches its breath (SEARCH); step aside and it thunders past, or rams a tree
## and is dazed for a few seconds. Fire scares it off like every monster (a torch, a flare, a burning bush:
## it paces round and bellows), and a flashlight held on it a while. Its wool sells at Mae's.
##
## The Snallygaster (the finale boss): a huge flying reptile-bird with one big eye, screaming like a steam
## whistle. Its sg_mode:
##   "roost" - asleep on its nest (roost()): wakes on a loud noise or Number 9's whistle (wake()), someone
##             walking right up to it, a light held on it, being hurt or set alight
##   "hunt"  - circles 13-20 m up over its target (STALK), swoops (CHASE), strikes and climbs away (ATTACK)
##   "train" - the same, round the moving train's flatcar, keeping pace with it and going for the riders
##   "down"  - knocked out of the air by a steam blast (steam_hit()): falls, lies stunned (shoot its eye!),
##             then takes off again in its last mode
## A flashlight in its eye dazzles it a little (it pulls out of a swoop); a searchlight (CF2Monsters.
## searchlight_on) dazzles it a lot: it screams and veers off for a while (FLEE). Fire makes it fly off too.

const SG_DOWN := {"easy": 9.0, "normal": 7.0, "hard": 5.0}      # seconds it lies stunned after a steam blast
const SG_DAZZLE := {"easy": 8.0, "normal": 6.0, "hard": 4.5}    # seconds it veers off after a searchlight
const SQ_WINDUP := {"easy": 1.9, "normal": 1.3, "hard": 0.95}   # how long the Sheepsquatch paws before charging
const SQ_SPEED := {"easy": 0.82, "normal": 1.0, "hard": 1.1}    # times its "run"
const SQ_DAZED := {"easy": 4.5, "normal": 3.5, "hard": 2.5}     # seconds dizzy after ramming a tree

# ---- the Sheepsquatch
var butts := 0               # (host) times it butted someone (the robot checks it)
var rams := 0                # (host) times it ran into something solid
var _sq_charging := false
var _sq_dir := Vector3.ZERO
var _sq_left := 0.0
var _sq_t := 0.0
var _sq_check_t := 0.0
var _sq_last := Vector3.ZERO
var _sq_dazed := 0.0
var _sq_lean := 0.0
var _sq_head := 0.0
var _sq_star := 0.0
var _smoke: CPUParticles3D

# ---- the Snallygaster
var sg_mode := "hunt"
var strikes := 0             # (host) swoops that hit someone
var dazzles := 0             # (host) times a searchlight drove it off
var blinks := 0              # (host) times a flashlight made it blink
var downs := 0               # (host) times a steam blast knocked it down
var _sg_nest := Vector3.INF
var _sg_after := "hunt"      # what it does after waking or getting up again
var _sg_rise := 0.0          # seconds left climbing straight up (just woke, or got up)
var _sg_fall := 0.0
var _sg_landed := false
var _sg_lamp := 0.0          # flashlight exposure (dazzles a little at 1)
var _sg_dazzle := 0.0        # searchlight exposure (dazzles a lot at 1)
var _sg_dazzled_t := 0.0
var _sg_half := false
var _sg_train_prev := Vector3.INF
var _sg_train_vel := Vector3.ZERO
var _sg_scream_t := 0.0      # (everyone) its beak is open
var _sg_blink_t := 0.0       # (everyone) its eye shut for a blink
var _vis_flags := 0          # (clients) the host's net_flags, for the looks


func _ready() -> void:
	super._ready()
	if type == "snallygaster":
		# its long body lies along its length: a second, lying capsule from beak to tail so shots meet it
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.62
		cap.height = 4.4
		cs.shape = cap
		cs.position = Vector3(0, 1.4, 0.2)
		cs.rotation = Vector3(PI * 0.5, 0, 0)
		add_child(cs)
	elif type == "sheepsquatch":
		_smoke = _smoke_wisps()
		_smoke.layers = 4   # (blood on the ground isn't painted onto it: Mats.off_decals)
		add_child(_smoke)


## Grey smoke drifting round its feet: it lives in the smoke that seeps from the ground round Cinder Gap.
func _smoke_wisps() -> CPUParticles3D:
	var e := CPUParticles3D.new()
	e.amount = 14
	e.lifetime = 4.0
	var q := QuadMesh.new()
	q.size = Vector2(1.4, 1.4)
	q.material = preload("res://scripts/game/gun_fx.gd")._smoke_mat()   # (lit, and soft where it meets the ground)
	e.mesh = q
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	e.emission_box_extents = Vector3(1.2, 0.2, 1.2)
	e.direction = Vector3.UP
	e.spread = 30.0
	e.initial_velocity_min = 0.1
	e.initial_velocity_max = 0.35
	e.gravity = Vector3(0.15, 0.05, 0.0)
	var g := Gradient.new()   # (each puff comes and goes: they used to pop in as hard dark balls)
	g.set_color(0, Color(0.4, 0.38, 0.34, 0.0))
	g.add_point(0.3, Color(0.4, 0.38, 0.34, 0.12))
	g.set_color(g.get_point_count() - 1, Color(0.4, 0.38, 0.34, 0.0))
	e.color_ramp = g
	e.position = Vector3(0, 0.4, 0)
	e.local_coords = false
	return e


## The looks' state bits (the host's own, or the last ones it sent): 256 asleep (Snallygaster) or dazed
## (Sheepsquatch), 512 knocked down, 1024 dazzled.
func _vis_bits() -> int:
	return net_flags() if multiplayer.is_server() else _vis_flags


func net_flags() -> int:
	var f := super.net_flags()
	if type == "snallygaster":
		if sg_mode == "roost":
			f |= 256
		if sg_mode == "down":
			f |= 512
		if _sg_dazzled_t > 0.0 and state == FLEE:
			f |= 1024
	elif type == "sheepsquatch" and _sq_dazed > 0.0:
		f |= 256
	return f


func apply_net(pos: Vector3, y: float, s: int, flags: int) -> void:
	super.apply_net(pos, y, s, flags)
	_vis_flags = flags


## The boss health bar shows while it's awake (Hud._draw_boss_bar).
func boss_awake() -> bool:
	return type == "snallygaster" and state != DEAD and _vis_bits() & 256 == 0


# ============================================================ host brain
func _ai(delta: float) -> void:
	if type != "snallygaster":
		super._ai(delta)
		return
	st += delta
	atk_cd -= delta
	sound_cd -= delta
	think_t -= delta
	_reveal_cd -= delta
	stagger_t -= delta
	if pose_t > 0.0:
		pose_t -= delta
		if pose_t <= 0.0:
			pose = POSE_NONE
	if burn_t > 0.0:
		_burn(delta)
		if state == DEAD:
			return
	_sg_train_track(delta)
	match sg_mode:
		"roost":
			_sg_roost(delta)
			return
		"down":
			_sg_downed(delta)
			return
	_airborne = true
	if _home == Vector3.INF:
		_home = global_position
	if leaving:
		if state != FLEE:
			_moth_flee(_nearest_player_pos(), 30.0)
		_sg_flee_tick(delta)
		return
	if _sg_rise > 0.0:   # just woke or got up: straight up off the nest or the ground
		_sg_rise -= delta
		_moth_fly(delta, Vector3(sin(yaw), 0.0, cos(yaw)) * 3.0 + Vector3(0, 7.5, 0) + _sg_carry(), 25.0)
		if _sg_rise <= 0.0:
			_sg_circle_start()
		return
	if think_t <= 0.0:
		think_t = 0.4
		_sg_pick_target()
	var tp := _target()
	_track_target(tp, delta)
	_sg_lights(delta)
	if sound_cd <= 0.0:
		sound_cd = randf_range(16.0, 32.0)
		if state == STALK:
			_event("call")
	var can_dive := tp != null and tp.alive() and not tp.in_building and not game.world.in_town(tp.global_position) \
		and game.fire_zone_at(tp.global_position, 1.0).is_empty() and not game.world.under_cover(tp.global_position)
	match state:
		FLEE:
			_sg_flee_tick(delta)
			if st > state_len:
				_sg_dazzled_t = 0.0
				_sg_circle_start()
		CHASE:
			_sg_dive_tick(delta, tp, can_dive)
		ATTACK:   # climbing back up out of the swoop
			_moth_fly(delta, _climb_dir * float(cfg["walk"]) * 0.9 + Vector3(0, 7.0, 0) + _sg_carry(), 18.0)
			if st > state_len or global_position.y - _ground_y(global_position) > _alt - 3.0:
				_sg_circle_start()
		STALK:
			_sg_circle(delta)
			if st > state_len:
				if can_dive and _flat_dist(tp.global_position) < _orbit_r + 10.0:
					_sg_dive_start(tp)
				elif st > state_len * 2.0:
					_sg_circle_start()
		_:
			_sg_circle_start()
			_sg_circle(delta)


func _think() -> void:
	if type == "sheepsquatch":
		_think_sheep()
	elif type != "snallygaster":
		super._think()


func _act(delta: float) -> void:
	if type != "sheepsquatch":
		super._act(delta)
		return
	_sq_dazed = maxf(0.0, _sq_dazed - delta)
	var tp := _target()
	match state:
		STALK:   # the wind-up: it lowers its horns at you, paws the ground and snorts
			want_speed = 0.0
			goal = global_position
			if tp:
				face_point = tp.global_position
		CHASE:
			if not _sq_charging:
				if tp and tp.alive() and not tp.in_building:
					_start_charge(tp)
				else:
					_set_state(WANDER, 4.0)
		ATTACK:
			want_speed = 0.0
			goal = global_position
			if st > state_len:
				_set_state(SEARCH, randf_range(1.2, 1.8))
		SEARCH:   # getting its breath back after a charge, or dizzy after ramming a tree
			want_speed = 0.0
			goal = global_position
			if tp and _sq_dazed <= 0.0:
				face_point = tp.global_position
			if st > state_len and _sq_dazed <= 0.0:
				_set_state(WANDER, 1.0)
		_:
			super._act(delta)
	if sound_cd <= 0.0:
		sound_cd = randf_range(14.0, 30.0)
		if (state == WANDER or state == IDLE) and randf() < 0.6:
			_event("bleat")


func _move(delta: float) -> void:
	if _sq_charging and trapped_t > 0.0:   # a leg in a steel trap (scripts/game/traps.gd) stops a charge dead
		_end_charge()
	if type != "sheepsquatch" or not _sq_charging:
		super._move(delta)
		return
	if state != CHASE:   # fire, a light or a shot broke the charge off
		_sq_charging = false
		super._move(delta)
		return
	_sq_t += delta
	var spd := float(cfg["run"]) * float(SQ_SPEED.get(game.diff_id, 1.0)) * clampf(_sq_t / 0.35, 0.35, 1.0)
	velocity.x = _sq_dir.x * spd
	velocity.z = _sq_dir.z * spd
	velocity.y = -0.5 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if game.ride_on:
		var out: Vector3 = game.world.off_train(global_position, float(cfg["radius"]))
		if out != global_position:
			global_position = out
	yaw = atan2(_sq_dir.x, _sq_dir.z)
	rotation.y = yaw
	_sq_left -= spd * delta
	# butt whoever is in front of it
	for id in game.players:
		var p: Player = game.players[id]
		if not p.alive() or p.in_building:
			continue
		var rel := p.global_position - global_position
		rel.y = 0.0
		if _reach_dist(p.global_position) < float(cfg["attack_range"]) and (rel.length() < 0.3 or rel.normalized().dot(_sq_dir) > 0.1):
			_butt(p)
			return
	# ran head first into something solid (a tree, a rock, a wall): dazed
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var hit := col.get_collider()
		if _sq_t > 0.3 and col.get_normal().dot(-_sq_dir) > 0.55 and hit is CollisionObject3D \
				and (hit as CollisionObject3D).collision_layer & (GameData.L_WORLD | GameData.L_RAIL) != 0:
			_ram()
			return
	_sq_check_t += delta
	if _sq_check_t >= 0.25:
		var moved := Vector2(global_position.x - _sq_last.x, global_position.z - _sq_last.z).length()
		if _sq_t > 0.6 and moved < spd * _sq_check_t * 0.25:
			_end_charge()   # stuck on something soft (a slope, an invisible town edge): just stop
			return
		_sq_check_t = 0.0
		_sq_last = global_position
	if _sq_left <= 0.0:
		_end_charge()   # thundered past: skids to a stop


func hear_noise(pos: Vector3, radius: float) -> void:
	if type == "snallygaster":
		if state != DEAD and sg_mode == "roost" and radius >= 20.0 and pos.distance_to(global_position) < radius * 1.2:
			wake(pos)
		return
	if type == "sheepsquatch":
		if state == WANDER and pos.distance_to(global_position) < radius:
			goal = pos   # it comes to see
		return
	super.hear_noise(pos, radius)


func take_hit(dmg: float, attacker: int, fire: bool, dir: Vector3 = Vector3.ZERO, shots: Array = [], silver: bool = false) -> void:
	if type == "snallygaster":
		_sg_hit(dmg, attacker, fire, dir, shots)
		return
	super.take_hit(dmg, attacker, fire, dir, shots, silver)
	if type != "sheepsquatch" or state == DEAD or state == FLEE:
		return
	var ap: Player = game.players.get(attacker)
	if hp < max_hp * 0.25:
		_sq_charging = false
		_start_flee(ap.global_position if ap else global_position - dir, 12.0)
		_event("bellow")
	elif _sq_charging:
		state = CHASE   # (hit mid-charge: it keeps coming)
	elif _sq_dazed > 0.0:
		_set_state(SEARCH, _sq_dazed)
	elif ap:
		target_id = attacker
		_set_state(STALK, float(SQ_WINDUP.get(game.diff_id, 1.3)) * 0.6)
		face_point = ap.global_position


func lie_dead(face: float) -> void:
	sg_mode = "dead" if type == "snallygaster" else sg_mode
	super.lie_dead(face)


func _die(attacker: int) -> void:
	_sq_charging = false
	sg_mode = "dead" if type == "snallygaster" else sg_mode
	super._die(attacker)
	if game.cf2:
		game.cf2.on_killed(self, attacker)


# ------------------------------------------------------------ the Sheepsquatch
func _windup() -> float:
	return float(SQ_WINDUP.get(game.diff_id, 1.3)) * randf_range(0.9, 1.15)


func _think_sheep() -> void:
	if trapped_t > 0.0:   # a leg in a steel trap: no charging; a wind-up starts over once it's free (a fair warning)
		if state == STALK:
			_set_state(SEARCH, 0.5)
		return
	if state == FLEE or state == LEAP or state == ATTACK or _sq_charging or _sq_dazed > 0.0:
		return
	var tp := _target()
	var aggro := float(cfg["aggro"]) * (0.75 if game.diff_id == "easy" else 1.0)
	# the nearest person it can see and is in its reach (creeping and hiding shrink that, running and a light grow it)
	var best: Player = null
	var best_d := INF
	for id in game.players:
		var p: Player = game.players[id]
		if not p.alive() or p.in_building or _in_lamp_room(p) or World.is_deep(p.global_position) != World.is_deep(global_position):
			continue
		var r := aggro * GameData.stealth_mult(p.summary)
		if p.crouching:
			r *= 0.6
		if p.hidden:
			r *= 0.4
		if p.sprinting:
			r *= 1.25
		if p.light_on():
			r *= 1.2
		var d := p.global_position.distance_to(global_position)
		if d < r and d < best_d and game.line_of_sight(global_position + Vector3.UP * 2.0, p.eye_pos()):
			best = p
			best_d = d
	if best == null:
		if state == STALK or state == SEARCH or state == PERIMETER or state == CHASE:
			if tp == null or not tp.alive() or tp.global_position.distance_to(global_position) > aggro * 1.8 or st > 14.0:
				_set_state(WANDER, randf_range(5.0, 9.0))
			elif state == STALK and st > state_len:
				_start_charge(tp)   # lost sight of you behind something: charges where you were anyway
		if state == WANDER or state == IDLE:
			_wander_tick(12.0, 30.0)
		return
	target_id = best.peer_id
	last_known = best.global_position
	# fire round them (a torch, a flare, a burning bush): it won't charge into it, it paces round and bellows
	if not game.fire_zone_at(best.global_position, 3.0).is_empty():
		if state != PERIMETER:
			_set_state(PERIMETER, randf_range(6.0, 10.0))
			_event("bellow")
		return
	if state == SEARCH and st < state_len:
		return
	if state != STALK:
		_set_state(STALK, _windup())
		face_point = best.global_position
		_event("snort", best.peer_id)
	elif st >= state_len:
		_start_charge(best)


func _start_charge(tp: Player) -> void:
	var to := tp.global_position - global_position
	to.y = 0.0
	if to.length() < 0.5:
		to = Vector3(sin(yaw), 0.0, cos(yaw))
	_sq_dir = to.normalized()
	_sq_left = clampf(to.length() + 7.0, 10.0, 30.0)
	_sq_charging = true
	_sq_t = 0.0
	_sq_check_t = 0.0
	_sq_last = global_position
	target_id = tp.peer_id
	_set_state(CHASE, 6.0)
	yaw = atan2(_sq_dir.x, _sq_dir.z)
	_event("charge", tp.peer_id)


func _butt(p: Player) -> void:
	_sq_charging = false
	butts += 1
	# knocked along the line of the charge
	game.damage_player(p.peer_id, float(cfg["damage"]) * game.difficulty, p.global_position - _sq_dir * 2.0, float(cfg.get("knockback", 0.0)), cid)
	if finishing:
		return
	atk_cd = float(cfg["attack_cd"])
	velocity = Vector3.ZERO
	_set_state(ATTACK, 0.5)
	pose = POSE_ATTACK
	pose_t = 0.5
	_event("butt", p.peer_id)


func _ram() -> void:
	_sq_charging = false
	rams += 1
	_sq_dazed = float(SQ_DAZED.get(game.diff_id, 3.5))
	velocity = -_sq_dir * 2.0
	_set_state(SEARCH, _sq_dazed)
	pose = POSE_COWER
	pose_t = 0.8
	_event("ram")


func _end_charge() -> void:
	_sq_charging = false
	velocity = Vector3.ZERO
	_set_state(SEARCH, randf_range(1.0, 1.6))


# ------------------------------------------------------------ the Snallygaster: modes
## Put it asleep on its nest at `nest` (exactly there, facing `face_yaw`). When it wakes it does `then`:
## "hunt" (the nearest person) or "train" (the riders on Number 9's flatcar).
func roost(nest: Vector3, face_yaw: float = 0.0, then: String = "hunt") -> void:
	if type != "snallygaster" or state == DEAD:
		return
	sg_mode = "roost"
	_sg_nest = nest
	_sg_after = then if then == "train" else "hunt"
	global_position = nest
	velocity = Vector3.ZERO
	yaw = face_yaw
	rotation.y = yaw
	_airborne = false
	_sg_rise = 0.0
	target_id = 0
	_set_state(IDLE, 1.0e9)


## On (or off) after the train: it circles Number 9's flatcar, keeping pace with it, and swoops at whoever
## rides it. Asleep or knocked down, it does this once it's up.
func chase_train(on: bool = true) -> void:
	if type != "snallygaster" or state == DEAD:
		return
	var m := "train" if on else "hunt"
	if sg_mode == "roost" or sg_mode == "down":
		_sg_after = m
	else:
		sg_mode = m
		if state != FLEE:
			_sg_circle_start()


## Wake it on its nest (a whistle, a noise from `from`): it screams and takes off.
func wake(from: Vector3 = Vector3.INF) -> void:
	if type != "snallygaster" or state == DEAD or sg_mode != "roost":
		return
	sg_mode = _sg_after
	_sg_rise = 1.8
	_airborne = true
	_sg_lamp = 0.0
	if from != Vector3.INF:
		var to := from - global_position
		if Vector2(to.x, to.z).length() > 0.5:
			yaw = atan2(to.x, to.z)
	_set_state(STALK, 1.0)
	_event("wake")


## Number 9's steam blast caught it (CF2Monsters.steam_blast): knocked out of the air, it falls and lies
## stunned for a few seconds (SG_DOWN), then takes off again.
func steam_hit(_from: Vector3, dir: Vector3) -> void:
	if type != "snallygaster" or state == DEAD or sg_mode == "down":
		return
	if finishing:
		game._finisher_stop.rpc(cid)
	if sg_mode != "roost":
		_sg_after = sg_mode
	sg_mode = "down"
	downs += 1
	_airborne = false
	_sg_fall = 0.0
	_sg_landed = false
	_sg_rise = 0.0
	var push := Vector3(dir.x, 0.0, dir.z)
	velocity = push.normalized() * 7.0 if push.length() > 0.01 else Vector3.ZERO
	_sg_dazzled_t = 0.0
	_sg_dazzle = 0.0
	_sg_lamp = 0.0
	_set_state(IDLE, float(SG_DOWN.get(game.diff_id, 7.0)))
	pose = POSE_COWER
	pose_t = 1.0
	_event("downed")
	hp -= max_hp * 0.05
	if hp <= 0.0:
		_die(0)
		return
	if game.cf2:
		game.cf2.on_downed(self)


func _sg_hit(dmg: float, attacker: int, fire: bool, dir: Vector3, shots: Array) -> void:
	if state == DEAD:
		return
	var ap: Player = game.players.get(attacker)
	if sg_mode == "roost":
		wake(ap.global_position if ap else global_position - dir)
	hp -= dmg
	if attacker != finish_pid:
		_shot_off(dmg)
	_event("hurt", {"dir": dir, "shots": shots, "dmg": dmg / maxf(shots.size(), 1)} if not shots.is_empty() else dir)
	if hp <= 0.0:
		_die(attacker)
		return
	if fire:
		ignite(4.0, attacker)
	if ap:
		target_id = attacker
		awareness[attacker] = 1.5
		last_known = ap.global_position
		last_seen_t = game.now
	if sg_mode == "down" or _sg_rise > 0.0 or fire:
		return
	if not _sg_half and hp < max_hp * 0.5:
		_sg_half = true
		_event("scream")
		if game.cf2:
			game.cf2.on_half(self)
	elif state == STALK and st > 1.0 and ap and ap.alive() and randf() < 0.3:
		_sg_dive_start(ap)   # shoot at it and it may come straight for you


func _sg_roost(delta: float) -> void:
	_airborne = false
	velocity = Vector3.ZERO
	global_position = _sg_nest
	rotation.y = yaw
	lit = false
	# someone walking right up to it (creeping gets closer), or a light held on it a while: it wakes
	var eye := head_center() if head_hit else global_position + Vector3.UP * 2.0
	for id in game.players:
		var p: Player = game.players[id]
		if not p.alive():
			continue
		var d := p.global_position.distance_to(global_position)
		if d < (4.5 if p.crouching else 10.0):
			wake(p.global_position)
			return
		if p.light_on() and d < 30.0 and p.look_dir().dot((eye - p.eye_pos()).normalized()) > 0.95 and game.line_of_sight(p.eye_pos(), eye):
			_sg_lamp += delta * 0.4
			if _sg_lamp >= 1.0:
				wake(p.global_position)
				return
	if burn_t > 0.0:
		wake(global_position + Vector3(sin(yaw), 0.0, cos(yaw)))


func _sg_downed(delta: float) -> void:
	lit = false
	var gy := _ground_y(global_position)
	if global_position.y > gy + 0.05:
		_sg_fall -= 22.0 * delta
		velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-1.5 * delta))
		var np := global_position + Vector3(velocity.x, _sg_fall, velocity.z) * delta
		np.y = maxf(np.y, _ground_y(np))
		global_position = np
		st = 0.0   # the count starts when it hits the ground
	else:
		global_position.y = gy
		velocity = Vector3.ZERO
		if not _sg_landed:
			_sg_landed = true
			_event("land")
	if st > state_len:
		sg_mode = _sg_after
		_sg_rise = 1.6
		_airborne = true
		_set_state(STALK, 1.0)
		_event("wake")


# ------------------------------------------------------------ the Snallygaster: flying
## Keep up with the train in "train" mode (its flatcar's measured speed), or with a moving target.
func _sg_carry() -> Vector3:
	if sg_mode == "train" and game.world.flat_car:
		return Vector3(_sg_train_vel.x, 0.0, _sg_train_vel.z)
	return Vector3(_tgt_vel.x, 0.0, _tgt_vel.z)


func _sg_train_track(delta: float) -> void:
	if game.world.flat_car == null or delta <= 0.0:
		return
	var p: Vector3 = game.world.flat_to_world(Vector3.ZERO)
	if _sg_train_prev != Vector3.INF:
		var v := (p - _sg_train_prev) / delta
		_sg_train_vel = _sg_train_vel.lerp(v if v.length() < 40.0 else Vector3.ZERO, 0.15)
	_sg_train_prev = p


func _sg_has_rider() -> bool:
	for id in game.players:
		var p: Player = game.players[id]
		if p.alive() and (p.riding or p.net_ride):
			return true
	return false


func _sg_pick_target() -> void:
	if state == CHASE:
		return
	var aggro := float(cfg["aggro"])
	var tp := _target()
	var riders := sg_mode == "train" and _sg_has_rider()
	var keep := tp != null and tp.alive() and not tp.in_building and not World.is_deep(tp.global_position) \
		and _flat_dist(tp.global_position) < aggro * 1.3 and (not riders or tp.riding or tp.net_ride)
	if keep:
		return
	var old := target_id
	target_id = 0
	var best := INF
	for id in game.players:
		var p: Player = game.players[id]
		if not p.alive() or p.in_building or World.is_deep(p.global_position) or (riders and not (p.riding or p.net_ride)):
			continue
		var d := _flat_dist(p.global_position)
		if d < aggro and d < best:
			best = d
			target_id = p.peer_id
	if target_id != old:
		_tgt_prev = Vector3.INF


func _sg_orbit_center() -> Vector3:
	if sg_mode == "train" and game.world.flat_car:
		return game.world.flat_to_world(Vector3.ZERO) + Vector3(_sg_train_vel.x, 0.0, _sg_train_vel.z) * 0.8
	var tp := _target()
	if tp:
		return tp.global_position + Vector3(_tgt_vel.x, 0.0, _tgt_vel.z) * 0.8
	return _sg_nest if _sg_nest != Vector3.INF else _home


func _sg_circle_start() -> void:
	_set_state(STALK, randf_range(5.0, 9.0) / game.aggression)
	_alt = randf_range(13.0, 20.0)
	_orbit_r = randf_range(18.0, 26.0)
	var c := _sg_orbit_center()
	_orbit_a = atan2(global_position.z - c.z, global_position.x - c.x)
	if randf() < 0.3:
		_orbit_dir = -_orbit_dir


func _sg_circle(delta: float) -> void:
	var c := _sg_orbit_center()
	var w := _orbit_dir * float(cfg["walk"]) / _orbit_r
	_orbit_a = wrapf(_orbit_a + w * delta, -PI, PI)
	var want_pos := c + Vector3(cos(_orbit_a), 0.0, sin(_orbit_a)) * _orbit_r
	var extra := 8.0 if game.world.in_town(c) else 0.0   # over town it hangs higher: a shape against the sky
	want_pos.y = maxf(_ground_y(want_pos) + _alt + extra, c.y + 8.0)
	goal = want_pos
	var tangent := Vector3(-sin(_orbit_a), 0.0, cos(_orbit_a)) * (w * _orbit_r)
	var carry := _sg_carry()
	var want := (want_pos - global_position) * 0.6 + tangent + carry
	_moth_fly(delta, want.limit_length(float(cfg["walk"]) * 1.6 + carry.length()), 10.0)


func _sg_dive_start(tp: Player) -> void:
	_set_state(CHASE, 5.0)
	target_id = tp.peer_id
	_event("dive", tp.peer_id)


func _sg_dive_tick(delta: float, tp: Player, can_dive: bool) -> void:
	if tp == null or not can_dive or st > state_len:
		_sg_climb_out()
		return
	var chest := tp.global_position + Vector3(0, 1.0, 0)
	var d := (global_position + Vector3(0, 1.3, 0)).distance_to(chest)
	if d < float(cfg["attack_range"]):
		_sg_strike(tp)
		return
	var spd := float(cfg["run"])
	var aim := tp.global_position + Vector3(0, 0.5, 0) + _tgt_vel * clampf(d / spd, 0.0, 1.2)
	goal = aim
	var dir := (aim - global_position).normalized()
	# far out it banks round onto the line; the last stretch it comes straight in
	_moth_fly(delta, dir * spd, 0.0 if d < 9.0 else 32.0)
	if d < 12.0:
		pose = POSE_ATTACK   # talons out
		pose_t = 0.3


func _sg_strike(tp: Player) -> void:
	var dir := Vector3(velocity.x, 0.0, velocity.z)
	if dir.length() < 0.5:
		dir = tp.global_position - global_position
		dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	game.damage_player(tp.peer_id, float(cfg["damage"]) * game.difficulty, tp.global_position - dir * 2.0, float(cfg.get("knockback", 0.0)), cid)
	strikes += 1
	if finishing:
		return
	pose = POSE_ATTACK
	pose_t = 0.6
	_event("attack")
	_sg_climb_out()


func _sg_climb_out() -> void:
	var f := Vector3(velocity.x, 0.0, velocity.z) - _sg_carry()
	if f.length() < 1.0:
		f = Vector3(sin(yaw), 0.0, cos(yaw))
	_climb_dir = f.normalized()
	_set_state(ATTACK, 2.2)


func _sg_flee_tick(delta: float) -> void:
	var away := global_position - flee_from
	away.y = 0.0
	if away.length() < 0.5:
		away = Vector3(sin(yaw), 0.0, cos(yaw))
	var climb := clampf((_ground_y(global_position) + 26.0 - global_position.y) * 0.8, -2.0, 8.0)
	var wobble := Vector3(sin(t * 3.1), 0.0, cos(t * 2.3)) * (5.0 if _sg_dazzled_t > 0.0 else 0.0)   # flying blind
	_moth_fly(delta, away.normalized() * float(cfg["walk"]) + Vector3(0, climb, 0) + _sg_carry() + wobble, 14.0)
	_sg_dazzled_t = maxf(0.0, _sg_dazzled_t - delta)


## Lights in its one big eye. A flashlight (a few seconds held on it) dazzles it a little: it blinks and pulls
## out of a swoop, then keeps higher. A searchlight dazzles it a lot in well under a second: it screams and
## veers off, flying blind for a while (SG_DAZZLE).
func _sg_lights(delta: float) -> void:
	var eye := head_center() if head_hit else global_position + Vector3.UP * 2.0
	var lamps := 0
	for id in game.players:
		var p: Player = game.players[id]
		if not p.light_on():
			continue
		var to := eye - p.eye_pos()
		var d := to.length()
		if d > 42.0 or d < 0.1 or p.look_dir().dot(to / d) < 0.95 or not game.line_of_sight(p.eye_pos(), eye):
			continue
		lamps += 1
	lit = lamps > 0
	if state == FLEE and _sg_dazzled_t > 0.0:
		return   # still seeing spots
	var big: Vector3 = game.cf2.searchlight_on(eye) if game.cf2 else Vector3.INF
	if big != Vector3.INF:
		_sg_dazzle += delta * 3.0
		if _sg_dazzle >= 1.0:
			_sg_dazzled(big)
			return
	else:
		_sg_dazzle = maxf(0.0, _sg_dazzle - delta)
	if lamps > 0:
		_sg_lamp += delta * 0.5 * lamps * float(cfg.get("light_fear", 0.45)) / 0.45 * float(game.diff.get("light_fear", 1.0))
		if _sg_lamp >= 1.0:
			_sg_lamp = 0.0
			blinks += 1
			_event("blink")
			if state == CHASE:
				_sg_climb_out()
			else:
				_alt = minf(_alt + 4.0, 26.0)
	else:
		_sg_lamp = maxf(0.0, _sg_lamp - delta * 0.4)


func _sg_dazzled(from: Vector3) -> void:
	dazzles += 1
	_sg_dazzle = 0.0
	_sg_lamp = 0.0
	_sg_dazzled_t = float(SG_DAZZLE.get(game.diff_id, 6.0))
	_moth_flee(from, _sg_dazzled_t)
	_event("dazzled")
	if game.cf2:
		game.cf2.on_dazzled(self)


# ============================================================ looks and sounds (every computer)
func _animate(delta: float) -> void:
	var dead := state == DEAD or pose == POSE_DEAD
	var killing := _finishing()
	if type == "snallygaster" and not dead and not killing:
		_sg_visuals_pre(delta)
	super._animate(delta)
	if killing:
		return
	if dead:
		if _smoke:   # (just told to stop, it left one solid dark ball lying there for some seconds)
			_smoke.queue_free()
			_smoke = null
		return
	if type == "snallygaster":
		_sg_visuals_post(delta)
	elif type == "sheepsquatch":
		_sq_visuals(delta)


func _sg_visuals_pre(delta: float) -> void:
	var bits := _vis_bits()
	var down := bits & 512 != 0
	var air := _airborne and not down and bits & 256 == 0
	var diving := air and _vis_vy < -3.5
	var want_k := 0.0
	if air:
		want_k = 0.6 if diving else 1.0
	elif down:
		want_k = 0.85
	_wing_k = move_toward(_wing_k, want_k, delta * 2.5)
	var amp := 0.0
	if air and not diving:
		amp = clampf(0.55 + _vis_vy * 0.1 - vis_speed * 0.008, 0.25, 1.0)
	_flap_amp = lerpf(_flap_amp, amp, 1.0 - exp(-3.0 * delta))
	var before := sin(_flap_ph)
	_flap_ph = wrapf(_flap_ph + delta * TAU * (0.5 + _flap_amp * 0.45), 0.0, TAU)   # slow, huge wingbeats
	if air and _flap_amp > 0.3 and before > 0.0 and sin(_flap_ph) <= 0.0:
		Sfx.play_at("wingflap", global_position + Vector3.UP * 1.6, 5.0 + _flap_amp * 6.0, randf_range(0.42, 0.52), 160.0)
	var want_p := clampf(-_vis_vy * 0.035, -0.35, 0.5) if air else 0.0
	_pitch = lerpf(_pitch, want_p, 1.0 - exp(-4.0 * delta))
	rig["air"] = air
	rig["wing_k"] = _wing_k
	rig["flap_amp"] = _flap_amp
	rig["flap_ph"] = _flap_ph
	rig["pitch"] = _pitch


func _sg_visuals_post(delta: float) -> void:
	var bits := _vis_bits()
	var asleep := bits & 256 != 0
	var down := bits & 512 != 0
	var dazed := bits & 1024 != 0
	_sg_scream_t -= delta
	_sg_blink_t -= delta
	var wings: Array = rig["sg_wings"]
	for i in range(wings.size()):
		var w: Node3D = wings[i]
		var side := -1.0 if i == 0 else 1.0
		var flap := sin(_flap_ph) * _flap_amp * 0.8
		var folded := Vector3(0.0, side * 0.55, side * 1.15)   # bunched up along its back like a bat's
		var spread := Vector3(-_pitch * 0.3, side * 0.12, side * (0.06 + flap))
		if down:
			spread = Vector3(0.0, side * 0.2, -side * 0.12)   # sprawled on the ground
		w.rotation = folded.lerp(spread, _wing_k)
		w.scale = Vector3(lerpf(0.3, 1.0, _wing_k), 1.0, lerpf(0.5, 1.0, _wing_k))
	var head: Node3D = rig["head"]
	var body: Node3D = rig["body"]
	var k := 1.0 - exp(-4.0 * delta)
	motion.free_head = not asleep and not down and not dazed   # (awake, it follows you with its eye)
	if asleep:   # head tucked down, slow breathing
		head.rotation.x = lerpf(head.rotation.x, 0.65, k)
		body.scale.y = 1.0 + sin(t * 1.2) * 0.025
	elif down:
		head.rotation.x = lerpf(head.rotation.x, 0.4, k)
		body.rotation.z = lerpf(body.rotation.z, 0.45, k)
	else:
		body.rotation.z = lerpf(body.rotation.z, 0.0, k)
		body.scale.y = 1.0
		if dazed:
			head.rotation.y = sin(t * 7.0) * 0.35   # shaking its head
	var jaw: Node3D = rig["jaw"]
	jaw.rotation.x = lerpf(jaw.rotation.x, 0.6 if _sg_scream_t > 0.0 else 0.04, 1.0 - exp(-10.0 * delta))
	(rig["lid"] as Node3D).visible = asleep or dazed or _sg_blink_t > 0.0
	var eyes: StandardMaterial3D = rig["eyes"]
	var want := 3.0
	if asleep:
		want = 0.0
	elif dazed or down:
		want = 0.6
	elif lit:
		want = 10.0   # it flares in a flashlight
	elif state == CHASE:
		want = 6.0
	eyes.emission_energy_multiplier = lerpf(eyes.emission_energy_multiplier, want, 1.0 - exp(-8.0 * delta))
	var el: OmniLight3D = rig["light"]
	el.light_energy = lerpf(el.light_energy, 0.0 if asleep else (1.8 if lit else 0.8), 1.0 - exp(-6.0 * delta))
	el.visible = el.light_energy > 0.02


func _sq_visuals(delta: float) -> void:
	var head: Node3D = rig["head"]
	var dazed := _vis_bits() & 256 != 0
	var lean := 0.0
	var hd := 0.0
	var pawing := 0.0
	match state:
		STALK:   # horns down at you, pawing the ground
			lean = 0.1
			hd = 0.4
			pawing = 0.5 + 0.5 * sin(t * 9.0)
		CHASE:   # head down, horns first
			lean = 0.22
			hd = 0.5
	var k := 1.0 - exp(-8.0 * delta)
	_sq_lean = lerpf(_sq_lean, lean, k)
	_sq_head = lerpf(_sq_head, hd, k)
	motion.lean_add = _sq_lean   # (monster_motion.gd poses it from these next frame)
	motion.head_add = _sq_head
	motion.paw = lerpf(motion.paw, pawing, k * 2.0 if pawing > 0.0 else k)
	motion.free_head = not dazed
	if dazed:
		head.rotation = Vector3(0.2, sin(t * 3.0) * 0.3, sin(t * 5.0) * 0.3)
	if dazed:   # seeing stars
		_sq_star -= delta
		if _sq_star <= 0.0:
			_sq_star = 0.45
			Mats.spark(game, head.global_position + Vector3.UP * 0.45, Color(1.0, 0.95, 0.5), 4)
	if _smoke:
		_smoke.emitting = not World.is_deep(global_position)


func on_event(ev: String, data: Variant) -> void:
	var pos := global_position + Vector3(0, float(cfg["height"]) * 0.7, 0)
	if type == "snallygaster" and _sg_event(ev, data, pos):
		return
	if type == "sheepsquatch" and _sq_event(ev, data, pos):
		return
	super.on_event(ev, data)


func _beak_pos() -> Vector3:
	var head: Node3D = rig.get("head")
	return head.global_position + head.global_basis.z * 0.8 if head else global_position + Vector3.UP * 2.0


## A puff of white vapour from its beak when it screams: it looks like a steam whistle blowing.
func _steam_puff() -> void:
	var e := CPUParticles3D.new()
	e.one_shot = true
	e.emitting = true
	e.amount = 24
	e.lifetime = 1.4
	e.explosiveness = 0.6
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	q.material = Mats.particle_mat(false)
	e.mesh = q
	var head: Node3D = rig.get("head")
	e.direction = head.global_basis.z if head else Vector3.FORWARD
	e.spread = 18.0
	e.initial_velocity_min = 3.0
	e.initial_velocity_max = 6.0
	e.gravity = Vector3(0, 0.6, 0)
	e.damping_min = 2.0
	e.damping_max = 3.0
	e.color = Color(0.92, 0.93, 0.95, 0.45)
	game.add_child(e)
	e.global_position = _beak_pos()
	var tw := e.create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(e.queue_free)


func _sg_event(ev: String, data: Variant, pos: Vector3) -> bool:
	match ev:
		"wake", "scream", "call":
			_sg_scream_t = 1.6 if ev == "call" else 2.3
			Sfx.play_at("cf2_scream", _beak_pos(), 5.0 if ev == "call" else 9.0, randf_range(0.96, 1.04), 420.0)
			_steam_puff()
			if ev == "wake" and game.cf2:
				game.cf2.tell_near(global_position, 200.0, "sg_wake", "That screech... it's the whistle from the Deep Line! The Snallygaster is awake!", Color(1.0, 0.75, 0.4))
		"dive":
			_sg_scream_t = 1.2
			Sfx.play_at("cf2_scream", _beak_pos(), 7.0, 1.12, 300.0)
			game.on_lunge(int(data))
		"attack":
			pose = POSE_ATTACK
			pose_t = 0.5
			Sfx.play_at("swing", pos, 6.0, 0.45, 60.0)
			Sfx.play_at(Sfx.own("attack", "roar"), pos, 2.0, 0.7, 120.0)
		"dazzled":
			_sg_scream_t = 1.8
			Sfx.play_at("cf2_scream", _beak_pos(), 8.0, 1.25, 400.0)
			if game.cf2:
				game.cf2.tell_near(global_position, 200.0, "sg_dazzle", "The searchlight dazzled its big eye! It's flying off!", Color(1.0, 0.95, 0.6))
		"blink":
			_sg_blink_t = 0.4
			Sfx.play_at("hiss", pos, 0.0, 0.6, 40.0)
		"downed":
			_sg_scream_t = 1.5
			Sfx.play_at("cf2_scream", _beak_pos(), 8.0, 0.8, 400.0)
			if game.cf2:
				game.cf2.tell_near(global_position, 200.0, "sg_down", "The steam knocked the Snallygaster out of the sky! Quick, shoot its big eye!", Color(0.8, 0.95, 1.0))
		"land":
			Sfx.play_at("thump", global_position, 12.0, 0.5, 120.0)
			Mats.dust(game, global_position + Vector3.UP * 0.5, Vector3(2.5, 0.6, 2.5))
			var lp: Player = game.local_player
			if lp and lp.global_position.distance_to(global_position) < 30.0:
				lp.shake = minf(1.0, lp.shake + 0.5)
		"shriek", "burnscream":
			_sg_scream_t = 1.0
			Sfx.play_at("cf2_scream", _beak_pos(), 6.0, randf_range(1.15, 1.3), 300.0)
		"ignite":
			Sfx.play_at("ignite", pos, 4.0, 0.9, 60.0)
			_sg_scream_t = 1.5
			Sfx.play_at("cf2_scream", _beak_pos(), 8.0, 1.2, 400.0)
		"die":
			_sg_scream_t = 2.5
			Sfx.play_at("cf2_scream", _beak_pos(), 9.0, 0.7, 420.0)
			return false   # (and the usual: it falls, a stain under it)
		_:
			return false
	return true


func _sq_event(ev: String, data: Variant, pos: Vector3) -> bool:
	match ev:
		"snort":   # the warning: it paws the ground and snorts before it charges
			Sfx.play_at("snort", pos, 6.0, 0.55, 60.0)
			Mats.dust(game, global_position + Vector3(0, 0.15, 0), Vector3(0.4, 0.1, 0.4))
			if int(data) == multiplayer.get_unique_id() and game.cf2:
				game.cf2.tip("sq_charge", "It's lowering its horns at you! When it charges, jump out of the way to the side!", Color(1.0, 0.9, 0.6))
		"charge":
			Sfx.play_at("cf2_bellow", pos, 8.0, randf_range(0.9, 1.0), 160.0)
			Mats.dust(game, global_position + Vector3(0, 0.15, 0), Vector3(0.6, 0.1, 0.6))
		"butt":
			Sfx.play_at("thump", pos, 8.0, 0.7, 60.0)
			Sfx.play_at("hit", pos, 2.0, 0.6, 40.0)
		"ram":
			var front := global_position + Vector3(sin(yaw), 0.0, cos(yaw)) * 0.8 + Vector3.UP * 1.6
			Sfx.play_at("thump", front, 12.0, 0.45, 100.0)
			Sfx.play_at("snap", front, 6.0, 0.5, 90.0)
			Mats.dust(game, front, Vector3(0.8, 1.2, 0.8))
			if game.cf2:
				game.cf2.tell_near(global_position, 60.0, "sq_ram", "BONK! It ran smack into a tree. Now it's dizzy!", Color(1.0, 0.9, 0.6))
		"bellow", "attack":
			Sfx.play_at(Sfx.own("attack", "cf2_bellow") if ev == "attack" else "cf2_bellow", pos, 6.0, 0.85, 140.0)
		"bleat":
			Sfx.play_at(Sfx.own("pain", "cf2_bellow"), pos, -2.0, 1.2, 90.0)
		"shriek", "burnscream":
			Sfx.play_at("cf2_bellow", pos, 6.0, 1.45, 140.0)
		"ignite":
			Sfx.play_at("ignite", pos, 4.0, 0.9, 60.0)
			Sfx.play_at("cf2_bellow", pos, 6.0, 1.45, 140.0)
		_:
			return false
	return true
