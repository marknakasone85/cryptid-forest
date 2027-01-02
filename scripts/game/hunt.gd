extends RefCounted
## Part 2's hunting (host only; saga.gd runs it): what walks in Ramshorn Woods while somebody is in them, Mothman's
## nights, and the count of what was brought down (the board in the hunting cabin: flags "bag_<kind>").
## The ordinary spawns (Game._spawn_tick) go on as everywhere; these come on top, only for people in those woods.

# what comes, and how often against each other: [by day, by night], and the most of it at once
const KINDS := {
	"sheepsquatch": [6.0, 5.0, 2], "bear": [2.0, 0.6, 2], "bobcat": [1.5, 0.5, 2],
	"bigfoot": [0.0, 1.6, 1], "chupacabra": [0.0, 1.6, 1], "hidebehind": [0.0, 1.2, 1], "bladenboro": [0.0, 1.4, 1], "wendigo": [0.0, 1.0, 1],
}
const CAP := {"easy": [2, 2], "normal": [3, 4], "hard": [4, 5]}   # how many of them at once, by day and by night (and one more for every two extra people)
const OTHERS := {"easy": 1, "normal": 2, "hard": 3}         # how many of those may be something other than a Sheepsquatch
const WAIT := {"easy": 26.0, "normal": 17.0, "hard": 11.0}  # seconds between one and the next
const DEER := 7
const MOTH_STAY := {"easy": 70.0, "normal": 110.0, "hard": 150.0}   # how long he hunts before he's off again
const NOT_COUNTED := ["fairy", "dwarf", "tailypo", "grey"]

var game
var w: World
var _t := 2.0
var _next := 6.0           # seconds until the next one may come
var _came := {}            # number -> seconds since it came (or was last near anyone)
var _moth := 0             # his number while he's here
var _moth_t := 0.0         # how long he stays yet
var _moth_cd := 40.0       # and how long he stays away
var _moth_night := -1      # the last night he came looking for someone outside Ramshorn Woods
var _in := false           # (each computer) you were in the woods a moment ago
var _told_at := -999.0


func setup(g) -> void:
	game = g
	w = g.world


func _woods() -> Variant:
	return w.cinder.more if w.cinder != null else null


func hunters() -> Array:
	var m = _woods()
	if m == null:
		return []
	return game._alive_players().filter(func(p: Player) -> bool: return m.in_hunt(p.global_position))


## Host, every frame.
func tick(delta: float) -> void:
	_next -= delta
	_moth_t -= delta
	_moth_cd -= delta
	_t -= delta
	if _t > 0.0:
		return
	_t = 2.0
	if game.ride_on or game._boss_cid != 0 or not game.started:
		return
	_moth_tick()
	_stragglers()
	var here := hunters()
	if here.is_empty() or game.creatures.values().filter(func(c: Creature) -> bool: return c.state != Creature.DEAD).size() > 50:
		return   # (bodies waiting to be skinned don't count: a good night's hunting mustn't stop it)
	_game_tick(here)
	if _next <= 0.0:
		_next = float(WAIT.get(game.diff_id, 17.0)) * randf_range(0.8, 1.3) if _cryptid(here) else 5.0


## The fire tower's siren: whatever is about in the woods comes sooner.
func called() -> void:
	_next = minf(_next, 5.0)


## Every computer: a word as you walk in.
func local_tick() -> void:
	var m = _woods()
	var me: Player = game.local_player
	if m == null or me == null:
		return
	var now_in: bool = m.in_hunt(me.global_position, 6.0 if _in else 0.0)
	if now_in and not _in and game.now > _told_at + 240.0:
		_told_at = game.now
		game.hud.message("Ramshorn Woods: hunting ground. " + ("Something is walking in there. Climb the fire tower to be safe." if game.daylight < 0.35 else "Deer all day, and Sheepsquatch. The fire tower is the safest seat."), Color(0.95, 0.85, 0.6), 7.0)
	_in = now_in


## Those that came for somebody and never got there (a cliff in between, or you moved on) go again, out of sight, so
## they don't take up the room of the next.
func _stragglers() -> void:
	for cid: int in _came.keys():
		var c: Creature = game.creatures.get(cid)
		if c == null or c.state == Creature.DEAD:
			_came.erase(cid)
			continue
		var p: Player = game.nearest_player(c.global_position, false)
		var d: float = p.global_position.distance_to(c.global_position) if p else INF
		_came[cid] = 0.0 if d < 34.0 else float(_came[cid]) + 2.0
		if float(_came[cid]) > 44.0 and (d > 90.0 or p == null or not game.line_of_sight(c.global_position + Vector3.UP * 1.6, p.eye_pos())):
			_came.erase(cid)
			game.remove_creature(cid)


# ------------------------------------------------------------ the woods
func _count(kind: String) -> int:
	var n := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.type == kind and c.state != Creature.DEAD and not c.leaving:
			n += 1
	return n


## Somewhere in the woods round one of them, out of sight if it can be, never close to anyone.
func _spot(p: Player, rmin: float, rmax: float) -> Vector3:
	var m = _woods()
	var some := Vector3.INF
	for i in range(14):
		var at: Vector3 = w.random_point(p.global_position, rmin, rmax)
		if at == Vector3.INF or not m.in_hunt(at, 18.0) or w.terrain.normal_at(at.x, at.z).y < 0.72:
			continue
		var near := false
		for id in game.players:
			near = near or (game.players[id] as Player).global_position.distance_to(at) < 36.0
		if near:
			continue
		some = at
		if not game.line_of_sight(at + Vector3.UP * 1.6, p.eye_pos()):
			return at
	return some


## Deer in twos and threes (the ordinary spawns bring the squirrels).
func _game_tick(here: Array) -> void:
	var p: Player = here[randi() % here.size()]
	var deer := 0
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.type == "deer" and c.state != Creature.DEAD and c.global_position.distance_to(p.global_position) < 130.0:
			deer += 1
	if deer < DEER and randf() < 0.35:
		var at := _spot(p, 45.0, 85.0)
		if at != Vector3.INF:
			for k in range(mini(randi_range(2, 3), DEER - deer)):
				game.spawn_creature("deer", at + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)))


## One more of them, if there is room. True if it came.
func _cryptid(here: Array) -> bool:
	var alive := 0
	var sheep := _count("sheepsquatch")
	for kind: String in KINDS:
		if kind != "bear" and kind != "bobcat":
			alive += _count(kind)
	var night: bool = game.daylight < 0.35
	if alive >= int((CAP.get(game.diff_id, CAP["normal"]) as Array)[int(night)]) + (here.size() - 1) / 2:
		return false
	var dusk: bool = game.daylight < 0.55
	var sum := 0.0
	var can := {}
	for kind: String in KINDS:
		var k: Array = KINDS[kind]
		var x: float = k[1] if night else k[0]
		if x <= 0.0 or not GameData.CREATURES.has(kind) or _count(kind) >= int(k[2]) or (bool(GameData.CREATURES[kind].get("night_only", false)) and not dusk):
			continue
		if kind == "sheepsquatch":
			x *= 2.0 if sheep == 0 else 1.0
		elif kind != "bear" and kind != "bobcat" and alive - sheep >= int(OTHERS.get(game.diff_id, 2)):
			continue   # (the rest never crowd the Sheepsquatch out)
		can[kind] = x
		sum += x
	var roll := randf() * sum
	for kind: String in can:
		roll -= float(can[kind])
		if roll > 0.0:
			continue
		var p: Player = here[randi() % here.size()]
		var at := _spot(p, 45.0, 80.0)
		if at == Vector3.INF:
			if Settings.has_arg("hunt-trace"):
				print("HUNT no spot for %s" % kind)
			return false
		if Settings.has_arg("hunt-trace"):
			print("HUNT %s at %s, %.0f m" % [kind, str(at.round()), at.distance_to(p.global_position)])
		var c: Creature = game.spawn_creature(kind, at)
		if c:   # it heads for somewhere near you, and then does what it always does
			var by: Vector3 = w.random_point(p.global_position, 9.0, 20.0)
			c.lure = by if by != Vector3.INF else p.global_position
			_came[c.cid] = 0.0
		return c != null
	return false


# ------------------------------------------------------------ Mothman
## At night he hunts whoever is outside: again and again in Ramshorn Woods, once a night anywhere else. Now and then
## he only sits on the fire tower and looks at you.
func _moth_tick() -> void:
	var c: Creature = game.creatures.get(_moth)
	if c != null and c.state != Creature.DEAD:
		if (game.daylight > 0.5 or _moth_t <= 0.0) and not c.leaving:
			c.depart()
		return
	if _moth != 0:
		_moth = 0
		_moth_cd = maxf(_moth_cd, randf_range(70.0, 130.0))
	if _moth_cd > 0.0 or game.daylight > 0.3 or _count("mothman") > 0 or (w.map == "cinder" and game.chapter <= Story.P2 + 3 and not game.flags.has("arrived")) or game.siege_left >= 0.0:
		return
	var here := hunters()
	var wild := not here.is_empty()
	if not wild:
		if _moth_night == game.day or game.hour < 21.0 and game.hour > 12.0:
			return
		here = game._alive_players().filter(func(p: Player) -> bool: return not World.is_deep(p.global_position) and not p.in_building and not w.in_town(p.global_position, 15.0))
	if here.is_empty() or randf() > (0.12 if wild else 0.03):
		return
	var p: Player = here[randi() % here.size()]
	_moth_night = game.day
	var m = _woods()
	if wild and m != null and randf() < 0.3 and p.global_position.distance_to(m.tower["top"]) > 45.0:
		moth_look()
		return
	moth_hunt(p)


## He comes for `p`, from high up and well away.
func moth_hunt(p: Player) -> Creature:
	var a := randf() * TAU
	var at := p.global_position + Vector3(cos(a), 0, sin(a)) * 58.0
	var c: Creature = game.spawn_creature("mothman", at)
	if c == null:
		return null
	c.global_position = Vector3(at.x, maxf(w.terrain.sample(at.x, at.z), p.global_position.y) + 16.0, at.z)
	c.net_pos = c.global_position
	_moth = c.cid
	_moth_t = float(MOTH_STAY.get(game.diff_id, 110.0))
	game.announce("Red eyes over the trees... Mothman is hunting tonight! Hold your light on him.", Color(1.0, 0.45, 0.4), 6.0)
	return c


## He sits on the fire tower's roof, watching, till someone comes near or puts a light on him.
func moth_look() -> Creature:
	var top: Vector3 = _woods().tower["perch"]   # (on the edge of the roof, not in front of the lamp)
	var c: Creature = game.spawn_creature("mothman", top)
	if c == null:
		return null
	c.set("perch", top)
	c.global_position = top
	_moth = c.cid
	_moth_t = 90.0
	game._tell.rpc("Something is sitting on top of the fire tower... red eyes, watching you.")
	return c


# ------------------------------------------------------------ the count
## Host: something was killed by one of you.
func killed(c: Creature) -> void:
	if c.type in NOT_COUNTED or (c.group == "prey" and c.type != "deer"):
		return
	var key := "bag_" + c.type
	game.flags[key] = int(game.flags.get(key, 0)) + 1
	game._story.rpc(game.chapter, game.progress, game.flags)
