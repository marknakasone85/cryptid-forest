extends Node
## Dev tool (--census): counts how many monsters actually reach a player during a night.
## The local player stands still and can't be hurt (hits are counted, then healed).
## --census-until=<hour> stops the run (default 23). Prints a line every game hour and a RESULT line.
var _met := {}      # cid -> type: hostile creatures that came within 12 m
var _seen := {}     # cid -> type: every hostile creature that existed
var _near := {}     # cid -> type: hostile creatures that came within 45 m (in sight, e.g. at the town edge)
var _hits := 0
var _dmg := 0.0
var _last_hour := -1
var _t := 0.0
var _start := -1.0


func _process(delta: float) -> void:
	var g = get_tree().current_scene
	if g == null or not g.has_method("clock_text") or not g.started or g.local_player == null:
		return
	var lp = g.local_player
	if lp.hp < lp.max_hp - 0.01:
		_hits += 1
		_dmg += lp.max_hp - lp.hp
	lp.hp = lp.max_hp
	lp.downed = false
	_t += delta
	if _t < 0.25:
		return
	_t = 0.0
	for cid in g.creatures:
		var c = g.creatures[cid]
		if c.group == "prey" or c.state == Creature.DEAD:
			continue
		_seen[cid] = c.type
		var d: float = c.global_position.distance_to(lp.global_position)
		if d < 45.0:
			_near[cid] = c.type
		if d < 12.0:
			_met[cid] = c.type
	var h := int(g.hour)
	if h != _last_hour:
		_last_hour = h
		print("CENSUS ", g.clock_text(), " day=", g.day, " ch=", g.chapter, " in_town=", g.world.in_town(lp.global_position, 25.0),
			" spawned=", _tally(_seen), " near=", _tally(_near), " met=", _tally(_met), " hits=", _hits, " dmg=", roundi(_dmg))
	var until := float(Settings.arg("census-until")) if Settings.has_arg("census-until") else 23.0
	if _start < 0.0:
		_start = g.hour
	var span := fposmod(until - _start, 24.0)
	if fposmod(g.hour - _start, 24.0) >= (span if span > 0.0 else 24.0) - 0.01:
		print("CENSUS RESULT spawned=", _tally(_seen), " near=", _tally(_near), " met=", _tally(_met), " hits=", _hits, " dmg=", roundi(_dmg))
		get_tree().quit()


func _tally(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[d[k]] = int(out.get(d[k], 0)) + 1
	return out
