extends Node
## Dev tool (--probe): prints a summary of the running game to the console every few seconds.
var t := 0.0
func _process(delta: float) -> void:
	t += delta
	if t < 4.0:
		return
	t = 0.0
	var g = get_tree().current_scene
	if g == null or not g.has_method("clock_text"):
		print("PROBE scene=", g.name if g else "none")
		return
	var counts := {}
	var states := {}
	for cid in g.creatures:
		var c = g.creatures[cid]
		counts[c.type] = counts.get(c.type, 0) + 1
		states[c.type + ":" + str(c.state)] = states.get(c.type + ":" + str(c.state), 0) + 1
	var lp = g.local_player
	print("PROBE ", g.clock_text(), " started=", g.started, " players=", g.players.size(), " creatures=", counts, " states=", states,
		" me=", (lp.global_position if lp else Vector3.ZERO), " hp=", (lp.hp if lp else 0), " fps=", Engine.get_frames_per_second(), " ch=", g.chapter, " replay=", g.get("replay"), " next=[", (g.next_step()["text"] if g.has_method("next_step") else ""), "]", " fire=", (g.fire.burning.size() if g.get("fire") else -1), "/", (g.fire.ground.size() if g.get("fire") else -1))
	if Settings.has_arg("probe-detail"):
		for cid in g.creatures:
			var c = g.creatures[cid]
			print("   C", cid, " ", c.type, " st=", c.state, " pos=", c.global_position.snapped(Vector3(0.1, 0.1, 0.1)),
				" d=", snappedf(c.global_position.distance_to(lp.global_position), 0.1) if lp else -1.0,
				" goal=", c.goal.snapped(Vector3(0.1, 0.1, 0.1)), " hp=", c.hp, " lit=", c.lit, " burn=", snappedf(c.get("burn_t") if c.get("burn_t") != null else 0.0, 0.1), " st_t=", snappedf(c.st, 0.1), "/", snappedf(c.state_len, 0.1), " leave=", c.leaving, " town=", g.world.in_town(c.global_position))
