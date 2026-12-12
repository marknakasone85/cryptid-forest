class_name FireSystem
extends Node3D
## Brush fires. Every rhododendron / laurel thicket is fuel. A molotov, a flare, a torch or a burning
## monster can set one alight. Burning thickets spread to their neighbours, burn anything standing in
## them, keep monsters away, and leave charred stumps that can no longer hide you.
## Rain (a storm) damps them: they spread to fewer neighbours and burn out sooner. A molotov, a torch or a
## burning monster still sets a thicket alight in the rain, and the signal fires don't mind it at all.
## The host runs the simulation; everyone else just shows what the host says.

const SPREAD_RADIUS := 7.5
const SPREAD_CHANCE := 0.17      # per second, for each fuel cell next to a burning one
const BURN_MIN := 16.0
const BURN_MAX := 26.0
const MAX_BURNING := 45
const MAX_LIGHTS := 16
const GRID := 10.0

var game: Game
var cells: Array = []            # {pos, r, state (0 fuel, 1 burning, 2 burnt), until, fx}
var grid := {}                   # Vector2i -> Array of cell ids
var burning := {}                # cell id -> true
var ground: Array = []           # ground fires from molotovs: {pos, r, until, fx}
var _tick := 0.0
var _lights := 0
var _t := 0.0


func setup(g: Game) -> void:
	game = g
	name = "Fire"
	for i in range(g.world.bush_cells.size()):
		var b: Dictionary = g.world.bush_cells[i]
		var p: Vector3 = b["pos"]
		cells.append({"pos": p, "r": float(b["r"]), "state": 0, "until": 0.0, "fx": null})
		var k := _key(p)
		if not grid.has(k):
			grid[k] = []
		grid[k].append(i)


func _key(p: Vector3) -> Vector2i:
	return Vector2i(int(floorf(p.x / GRID)), int(floorf(p.z / GRID)))


func cells_near(p: Vector3, radius: float) -> Array:
	var out: Array = []
	if World.is_deep(p):
		return out   # no thickets down in the Deep Line (and never the ones growing over it)
	var k := _key(p)
	var span := int(ceilf(radius / GRID))
	var p2 := Vector2(p.x, p.z)
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var kk := Vector2i(k.x + dx, k.y + dz)
			if grid.has(kk):
				for id in grid[kk]:
					var c: Dictionary = cells[id]
					var cp: Vector3 = c["pos"]
					if p2.distance_to(Vector2(cp.x, cp.z)) <= radius + float(c["r"]):
						out.append(id)
	return out


## Is `p` inside flames? Returns {pos, r} of the fire, or {} if not.
func burning_at(p: Vector3, margin: float) -> Dictionary:
	var p2 := Vector2(p.x, p.z)
	for id in cells_near(p, margin + 2.0):
		var c: Dictionary = cells[id]
		if int(c["state"]) == 1:
			var cp: Vector3 = c["pos"]
			if p2.distance_to(Vector2(cp.x, cp.z)) < float(c["r"]) + margin:
				return {"pos": cp, "r": float(c["r"]) + 1.0}
	for gf in ground:
		var gp: Vector3 = gf["pos"]
		if World.is_deep(gp) != World.is_deep(p):
			continue
		if p2.distance_to(Vector2(gp.x, gp.z)) < float(gf["r"]) + margin:
			return {"pos": gp, "r": float(gf["r"])}
	return {}


## The nearest unburnt thicket within reach (for lighting it with a torch), or -1.
func fuel_near(p: Vector3, reach: float) -> int:
	var best := -1
	var bd := INF
	for id in cells_near(p, reach):
		var c: Dictionary = cells[id]
		if int(c["state"]) == 0:
			var d := (c["pos"] as Vector3).distance_to(p)
			if d < bd:
				bd = d
				best = id
	return best


# ------------------------------------------------------------ host side
## Sets everything within `radius` alight: thickets, and optionally creatures and players.
func ignite_area(p: Vector3, radius: float, by: int, hit_creatures: bool = true, hit_players: bool = true) -> void:
	if not multiplayer.is_server():
		return
	for id in cells_near(p, radius):
		if int(cells[id]["state"]) == 0 and burning.size() < MAX_BURNING:
			_set_cell(id, 1)
	if hit_creatures:
		for cid in game.creatures:
			var c: Creature = game.creatures[cid]
			if c.state != Creature.DEAD and c.global_position.distance_to(p) < radius + float(c.cfg["radius"]):
				c.ignite(6.0, by)
	if hit_players:
		for pid in game.players:
			var pl: Player = game.players[pid]
			if pl.global_position.distance_to(p) < radius:
				game.burn_player(pid, 3.0)


## How wet it is (0..1): the storm's rain, the same on every computer.
func wetness() -> float:
	return clampf(float(game.weather.rain), 0.0, 1.0) if game and game.weather else 0.0


## The chance each second that a burning thicket lights each of its neighbours (much lower in the rain).
func spread_chance() -> float:
	return SPREAD_CHANCE * (1.0 - 0.75 * wetness())


## Seconds of a thicket's burning used up each second (it burns out sooner in the rain).
func burn_rate() -> float:
	return 1.0 + 0.9 * wetness()


func add_ground_fire(p: Vector3, r: float, dur: float) -> void:
	if multiplayer.is_server():
		game._ground_fire.rpc(p, r, dur)


func _set_cell(id: int, state: int) -> void:
	var until := game.now + randf_range(BURN_MIN, BURN_MAX)
	game._fire_cell.rpc(id, state, until)


func _physics_process(delta: float) -> void:
	_t += delta
	if not multiplayer.is_server() or not game.started:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0
	# burn out, and spread to neighbours
	var chance := spread_chance()
	var extra := burn_rate() - 1.0
	for id in burning.keys():
		var c: Dictionary = cells[id]
		c["until"] = float(c["until"]) - extra   # (only the host's copy: it decides when a thicket is out)
		if game.now >= float(c["until"]):
			_set_cell(id, 2)
			continue
		for n in cells_near(c["pos"], SPREAD_RADIUS):
			if int(cells[n]["state"]) == 0 and burning.size() < MAX_BURNING and randf() < chance:
				_set_cell(n, 1)
	for gf in ground:
		for n in cells_near(gf["pos"], float(gf["r"]) + 1.0):
			if int(cells[n]["state"]) == 0 and burning.size() < MAX_BURNING and randf() < 0.5:
				_set_cell(n, 1)
	# anything standing in flames catches fire
	if burning.is_empty() and ground.is_empty():
		return
	for pid in game.players:
		var pl: Player = game.players[pid]
		if not burning_at(pl.global_position, 0.2).is_empty():
			game.burn_player(pid, 2.5)
	for cid in game.creatures:
		var cr: Creature = game.creatures[cid]
		if cr.state != Creature.DEAD and not burning_at(cr.global_position, 0.3).is_empty():
			cr.ignite(5.0, 0)


# ------------------------------------------------------------ everyone: visuals
func apply_cell(id: int, state: int, until: float) -> void:
	var c: Dictionary = cells[id]
	var prev := int(c["state"])
	c["state"] = state
	c["until"] = until
	if state == 1 and prev != 1:
		burning[id] = true
		var node := Node3D.new()
		add_child(node)
		node.global_position = (c["pos"] as Vector3) + Vector3(0, 0.3, 0)
		var f := Mats.fire(node, 1.8, _lights < MAX_LIGHTS)
		if f.has_meta("light"):
			_lights += 1
			(f.get_meta("light") as OmniLight3D).omni_range = 12.0
		Sfx.attach_loop("fire", node, -6.0, 30.0)
		if randf() < 0.5:
			Sfx.play_at("ignite", node.global_position, 0.0, randf_range(0.8, 1.1), 50.0)
		c["fx"] = node
	elif state == 2:
		burning.erase(id)
		_clear_fx(c)
		game.world.char_bush(id)
		Mats.scorch(game, c["pos"], 3.2)


func _clear_fx(c: Dictionary) -> void:
	var fx = c.get("fx")
	if fx and is_instance_valid(fx):
		var f: Node = (fx as Node3D).get_node_or_null("Fire")
		if f and f.has_meta("light"):
			_lights -= 1
		(fx as Node3D).queue_free()
	c["fx"] = null


func add_ground_visual(p: Vector3, r: float, dur: float) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = p
	for i in range(4):
		var a := TAU * i / 4.0
		var f := Mats.fire(node, 1.2, i == 0)
		f.position = Vector3(cos(a), 0.1, sin(a)) * r * 0.5
	Sfx.attach_loop("fire", node, -2.0, 35.0)
	Mats.scorch(game, p, r * 2.0)
	ground.append({"pos": p, "r": r, "until": game.now + dur, "fx": node})


func _process(_delta: float) -> void:
	for id in burning:
		var fx = cells[id].get("fx")
		if fx and is_instance_valid(fx):
			Mats.flicker((fx as Node3D).get_node_or_null("Fire"), _t + id)
	for i in range(ground.size() - 1, -1, -1):
		var gf: Dictionary = ground[i]
		if game.now >= float(gf["until"]):
			if is_instance_valid(gf["fx"]):
				(gf["fx"] as Node3D).queue_free()
			ground.remove_at(i)
