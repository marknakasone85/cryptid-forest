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

enum { IDLE, WANDER, FLEE, STALK, CHASE, ATTACK, SEARCH, INVESTIGATE, HARASS, LEAP, PERIMETER, DEAD }
enum { POSE_NONE, POSE_ATTACK, POSE_PEEK, POSE_COWER, POSE_DEAD, POSE_ROAR }

const GRAVITY := 20.0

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
var awareness := {}
var last_known := Vector3.ZERO
var last_seen_t := -100.0
var exposure := 0.0
var flee_from := Vector3.ZERO
var atk_cd := 0.0
var think_t := 0.0
var harvested := false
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


func _ready() -> void:
	collision_layer = GameData.L_CREATURE
	collision_mask = GameData.L_WORLD | GameData.L_BARRIER | GameData.L_GLASS | GameData.L_DOOR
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
	rig = Models.creature(type)
	model = rig["root"]
	add_child(model)
	net_pos = global_position
	prev_pos = global_position
	last_pos = global_position
	yaw = randf() * TAU


func _physics_process(delta: float) -> void:
	t += delta
	if multiplayer.is_server():
		if state == DEAD:
			_dead_tick(delta)
		elif not frozen:
			_ai(delta)
	else:
		_puppet(delta)
	_animate(delta)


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
	# daylight burns the night creatures off: keep running from people until out of sight and despawned
	if bool(cfg.get("night_only", false)) and game.daylight > 0.55 and state != FLEE:
		if not leaving:
			leaving = true
			game.despawn_later(self)
		_start_flee(_nearest_player_pos(), 30.0)
	var hostile := group != "prey"
	if not hostile and state != FLEE and game.fire.burning_at(global_position, 8.0).size() > 0:
		_start_flee(game.fire.burning_at(global_position, 8.0)["pos"], 6.0)
	if hostile and state != LEAP and state != FLEE:
		var fz := game.fire_zone_at(global_position, 1.0)
		if not fz.is_empty():
			_start_flee(fz["pos"], 3.5)
		elif game.world.in_town(global_position, 2.0):
			# run all the way out past the edge of town, not just a few steps
			var tc := game.world.town_center
			var out := global_position - tc
			out.y = 0.0
			_start_flee(tc, 12.0)
			goal = tc + out.normalized() * (World.TOWN_RADIUS + 16.0)
	# a flashlight in the eyes
	var fear := float(cfg.get("light_fear", 0.0)) * float(game.diff.get("light_fear", 1.0))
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
	if type == "deer" or type == "squirrel":
		_event("bolt")


func _nearest_player_pos() -> Vector3:
	var p := game.nearest_player(global_position, false)
	return p.global_position if p else global_position + Vector3(1, 0, 0)


func _target() -> Player:
	return game.players.get(target_id) as Player


func _think() -> void:
	match group:
		"prey": _think_prey()
		"predator": _think_predator()
		"small_monster", "swarm": _think_pack()
		"stalker": _think_stalker()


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
		if tp == null or not tp.alive() or tp.in_building or st > 18.0 or tp.global_position.distance_to(global_position) > float(cfg["aggro"]) * 3.0:
			_set_state(WANDER, randf_range(5.0, 10.0))
		return
	var aggro := float(cfg["aggro"])
	if p:
		aggro *= GameData.stealth_mult(p.summary)
		if p.crouching:
			aggro *= 0.6
		if p.sprinting:
			aggro *= 1.3
	if p and d < aggro and not p.in_building:
		target_id = p.peer_id
		_set_state(CHASE, 18.0)
		_event("roar" if type == "bear" else "hiss")
		return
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
		_wander_tick(10.0, 30.0)
		return
	target_id = p.peer_id
	if p.in_building:
		var b := game.world.building_at(p.global_position + Vector3.UP * 0.5)
		if b:
			_start_harass(b)
			return
	if group == "swarm" and d > 9.0 and state != CHASE:
		if state != STALK:
			_set_state(STALK, randf_range(6.0, 14.0))
			if randf() < 0.5:
				_event("chime")
		elif st > state_len:
			_set_state(CHASE, 12.0)
		return
	if state != CHASE and state != ATTACK:
		_set_state(CHASE, 25.0)
		if group == "small_monster":
			_event("cackle")


func _wander_tick(rmin: float, rmax: float) -> void:
	if state != WANDER and state != IDLE:
		_set_state(WANDER, randf_range(6.0, 12.0))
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
	if type == "wendigo" and d > 70.0 and relocate_cd <= 0.0:
		relocate_cd = 40.0
		var behind := p.global_position - p.look_dir() * 38.0
		var rp := game.world.random_point(behind, 0.0, 8.0)
		if rp != Vector3.INF and game.nearest_player(rp, true).global_position.distance_to(rp) > 25.0:
			global_position = rp
			return
	var around := game.world.random_point(p.global_position, 22.0, 45.0)
	goal = around if around != Vector3.INF else p.global_position


## A sound somewhere: gunshot, thrown rock, footsteps on a porch...
func hear_noise(pos: Vector3, radius: float) -> void:
	if state == DEAD or state == FLEE:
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
	match state:
		IDLE:
			want_speed = 0.0
			goal = global_position
		WANDER:
			want_speed = float(cfg["walk"])
		FLEE:
			want_speed = float(cfg["run"]) * 1.05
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
				var dist := 16.0 if group == "stalker" else 10.0
				goal = tp.global_position + (side - tp.look_dir() * 0.8).normalized() * dist
				face_point = tp.global_position
		CHASE:
			if tp and tp.alive():
				want_speed = float(cfg["run"]) * (0.92 + 0.08 * game.aggression)
				if group == "stalker" and game.now - last_seen_t > 0.5:
					goal = last_known
				else:
					goal = tp.global_position
					last_known = goal
				var d := tp.global_position.distance_to(global_position)
				if d < float(cfg["attack_range"]) and atk_cd <= 0.0 and not tp.in_building:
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
				if tp and tp.alive() and not tp.in_building and tp.global_position.distance_to(global_position) < float(cfg["attack_range"]) + 0.9:
					game.damage_player(target_id, float(cfg["damage"]) * game.difficulty, global_position, float(cfg.get("knockback", 0.0)))
				_set_state(CHASE, 15.0)
		PERIMETER:
			if tp:
				var fz := game.fire_zone_at(tp.global_position, 3.0)
				if not fz.is_empty():
					var c: Vector3 = fz["pos"]
					var ang := atan2(global_position.z - c.z, global_position.x - c.x) + 0.35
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
		goal = tp.global_position + Vector3(cos(ang2), 0, sin(ang2)) * 11.0
	if sound_cd <= 0.0:
		sound_cd = randf_range(12.0, 30.0)
		if group == "stalker" and (state == STALK or state == WANDER) and randf() < 0.6:
			_event("howl" if type == "wendigo" else "growl")


# ---------- harassing a building
func _start_harass(b: Building) -> void:
	var kinds: Array = cfg.get("harass", ["door"])
	if group == "swarm":
		kinds = ["window"]
	elif group == "small_monster":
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


func _move(delta: float) -> void:
	if state == LEAP or (state == HARASS and (harass.get("phase", "") == "act" or harass.get("phase", "") == "roof")):
		velocity = Vector3.ZERO
		_face(delta, Vector3.ZERO)
		return
	var spd := want_speed * (0.35 if lit else 1.0)
	if stagger_t > 0.0:
		spd = 0.0
	var dest := goal
	if unstick_t > 0.0:
		unstick_t -= delta
		dest = unstick
	else:
		dest = game.world.route_around(global_position, goal)
	var to := dest - global_position
	to.y = 0.0
	var dir := Vector3.ZERO
	if to.length() > 0.6 and spd > 0.05:
		dir = to.normalized()
		dir = _avoid(dir)
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(dir * spd, 1.0 - exp(-8.0 * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	if flying:
		var ground := game.world.terrain.sample(global_position.x, global_position.z)
		var want_y := maxf(ground, Terrain.WATER) + 1.4 + sin(t * 1.7 + cid) * 0.4
		velocity.y = (want_y - global_position.y) * 3.0
	elif is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	_face(delta, hv)
	# stuck? side-step for a moment
	stuck_t += delta
	if stuck_t > 1.2:
		var moved := global_position.distance_to(last_pos)
		if spd > 0.8 and moved < 0.25 * spd:
			var side := Vector3(-dir.z, 0, dir.x) * (1.0 if randf() < 0.5 else -1.0)
			unstick = global_position + side * 4.0 - dir * 1.5
			unstick_t = 1.0
		stuck_t = 0.0
		last_pos = global_position


func _avoid(dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.5, 0)
	var mask := GameData.L_WORLD | GameData.L_BARRIER | GameData.L_GLASS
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
func take_hit(dmg: float, attacker: int, fire: bool, dir: Vector3 = Vector3.ZERO) -> void:
	if state == DEAD:
		return
	hp -= dmg
	_event("hurt", dir)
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
	if fire and group != "prey":
		_start_flee(ap.global_position if ap else global_position, 5.0)
		_event("shriek")
		return
	match group:
		"prey":
			_start_flee(ap.global_position if ap else global_position, 8.0)
		"predator":
			if hp < max_hp * 0.3:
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


func _die(attacker: int) -> void:
	flying = false   # fairies drop to the ground when killed
	state = DEAD
	dead_t = 0.0
	velocity = Vector3.ZERO
	harass = {}
	leap = {}
	pose = POSE_DEAD
	collision_layer = 0   # bodies don't soak up bullets or swings meant for the monster behind them
	_event("die")
	game.on_creature_died(self, attacker)


func _dead_tick(delta: float) -> void:
	dead_t += delta
	if not is_on_floor() and not flying:
		velocity.y -= GRAVITY * delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
	if dead_t > 240.0 or (harvested and dead_t > 3.0):
		game.remove_creature(cid)


# ------------------------------------------------------------ puppets & presentation
func apply_net(pos: Vector3, y: float, s: int, flags: int) -> void:
	net_pos = pos
	net_yaw = y
	if s == DEAD and state != DEAD:
		pose = POSE_DEAD
		collision_layer = 0   # clients raycast against their own copy
	state = s
	lit = flags & 1 != 0
	burning = flags & 16 != 0
	var p := (flags >> 1) & 7
	if state != DEAD:
		pose = p
	has_net = true


func net_flags() -> int:
	return (1 if lit else 0) | (pose << 1) | (16 if burn_t > 0.0 else 0)


## Set alight. The wendigo's heart is ice: fire hurts it twice as much and it burns longer.
func ignite(secs: float, by: int) -> void:
	if state == DEAD or not multiplayer.is_server():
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
	match ev:
		"attack":
			pose = POSE_ATTACK
			pose_t = 0.5
			match type:
				"bear", "bigfoot": Sfx.play_at("roar", pos, 2.0, randf_range(1.3, 1.5) if type == "bear" else 1.0, 60.0)
				"bobcat": Sfx.play_at("hiss", pos, 0.0, 1.2, 30.0)
				"wendigo": Sfx.play_at("shriek", pos, 0.0, 0.6, 60.0)
				"dwarf": Sfx.play_at("cackle", pos, -2.0, randf_range(0.8, 1.0), 30.0)
				"fairy": Sfx.play_at("chime", pos, -6.0, randf_range(1.2, 1.6), 20.0)
				_: Sfx.play_at("growl", pos, 0.0, 1.0, 40.0)
		"shriek":
			pose = POSE_COWER
			pose_t = 0.8
			var pitch := {"wendigo": 0.8, "bigfoot": 0.5, "dwarf": 1.3, "bobcat": 1.6, "bear": 0.45}
			Sfx.play_at("shriek", pos, 2.0, float(pitch.get(type, 1.0)), 90.0)
		"howl":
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
			Sfx.play_at("cackle", pos, 0.0, randf_range(0.8, 1.1), 50.0)
		"chime":
			Sfx.play_at("chime", pos, -4.0, randf_range(0.9, 1.3), 60.0)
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
			Sfx.play_at("breath", pos, 2.0, 0.7 if type != "fairy" else 1.6, 18.0)
			game.on_peek(int(arr[0]), self)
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
				Sfx.play_at("growl" if group != "prey" else "snort", pos, -2.0, randf_range(1.1, 1.4), 40.0)
			if type != "fairy":
				var spray: Vector3 = data if data is Vector3 else Vector3.ZERO
				Mats.gore(game, pos, spray, clampf(float(cfg["height"]) * 0.6, 0.5, 1.5))
		"die":
			pose = POSE_DEAD
			Sfx.play_at("death", pos, 2.0, {"wendigo": 0.7, "bigfoot": 0.55, "bear": 0.5, "squirrel": 2.2, "fairy": 2.5}.get(type, 1.1), 80.0)
			if type != "fairy":
				Mats.gore(game, pos, Vector3.ZERO, clampf(float(cfg["height"]), 0.8, 2.6))
				Mats.decal(game, global_position + Vector3.UP * 0.2, Vector3.UP, clampf(float(cfg["height"]) * 1.2, 1.0, 3.2), Color(0.26, 0.01, 0.01, 0.95), 240.0)
		"ignite":
			Sfx.play_at("ignite", pos, 4.0, 0.9, 60.0)
			Sfx.play_at("shriek", pos, 6.0, {"wendigo": 0.7, "bigfoot": 0.5, "bear": 0.45, "dwarf": 1.3}.get(type, 1.1), 120.0)
		"burnscream":
			Sfx.play_at("shriek", pos, 4.0, {"wendigo": 0.65, "bigfoot": 0.5, "bear": 0.45, "dwarf": 1.4, "deer": 1.6, "squirrel": 2.4}.get(type, 1.1) * randf_range(0.9, 1.1), 120.0)
		"extinguish":
			Sfx.play_at("hiss", pos, 0.0, 0.6, 30.0)
		"lunge":
			game.on_lunge(int(data))
		"revealed":
			game.on_revealed(int(data))
		"creak":
			Sfx.play_at("snap", global_position + Vector3.UP, -3.0, randf_range(0.7, 1.2), 45.0)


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
	flat.y = 0.0
	vis_speed = lerpf(vis_speed, flat.length() / maxf(delta, 0.001), 0.15)
	prev_pos = global_position
	anim_phase += vis_speed * delta * (6.0 if float(cfg["height"]) < 1.0 else 3.0)
	voice_cd -= delta
	if not multiplayer.is_server() and pose_t > 0.0:
		pose_t -= delta
	if state == DEAD or pose == POSE_DEAD:
		var fall := -PI * 0.5 if rig["kind"] == "biped" else PI * 0.5
		if rig["kind"] == "biped":
			model.rotation.x = lerpf(model.rotation.x, fall, 1.0 - exp(-5.0 * delta))
			model.position.y = lerpf(model.position.y, 0.2, 1.0 - exp(-5.0 * delta))
		else:
			model.rotation.z = lerpf(model.rotation.z, fall, 1.0 - exp(-5.0 * delta))
		var eyes0: StandardMaterial3D = rig["eyes"]
		eyes0.emission_energy_multiplier = lerpf(eyes0.emission_energy_multiplier, 0.0, delta)
		if rig.has("light"):
			(rig["light"] as OmniLight3D).light_energy = lerpf((rig["light"] as OmniLight3D).light_energy, 0.0, delta)
		return
	Models.animate_creature(rig, anim_phase, vis_speed, t, pose)
	# lean in so the face sits at the window
	if pose == POSE_PEEK:
		var want := clampf(peek_head_y - global_position.y - float(rig["head_h"]), -1.6, 1.2)
		model.position.y = lerpf(model.position.y, want, 1.0 - exp(-4.0 * delta))
	else:
		model.position.y = lerpf(model.position.y, 0.0, 1.0 - exp(-6.0 * delta))
	var eyes: StandardMaterial3D = rig["eyes"]
	var chasing := state == CHASE or state == ATTACK or pose == POSE_PEEK
	var base := 4.0 if group == "stalker" or type == "dwarf" else 1.5
	if type == "fairy":
		base = 5.0
	eyes.emission_energy_multiplier = lerpf(eyes.emission_energy_multiplier, base * (2.2 if chasing else 1.0) * (0.3 if lit else 1.0), 1.0 - exp(-6.0 * delta))
