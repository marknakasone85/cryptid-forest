extends Node3D
## Cryptid Forest 2's gear that everyone sees (game.gear, made in Game._ready on every computer):
##   - glow sticks (B): thrown like a flare, a green light for a few minutes. No fire, so fine in gas.
##     Light-hating eyes close to one see it as a weak light (Game.light_on), and the dancing lights back off it.
##   - cold-iron rail spikes (Z, crouch+Z at your feet): where one lands is a little cold-iron spot the dancing
##     lights and fairies can't cross. deep.gd's iron rules ask on_spike() / keep_off_spikes(). Thrown at a fairy
##     or a dancing light it hurts it a lot.
##   - glow bolts from the crossbow: they stick in the ground or a creature and glow for a while; skinning the
##     kill gives them back (Game._harvest) and pulls them out of the body here.
##   - the gas mask's view, and handing gear to a player from the story (give / give_local).
## Host authoritative: players ask the host (@rpc any_peer), the host picks ids and tells everyone
## (@rpc authority, call_local). Friends who join late get everything still lying about (send_state).

const GM := preload("res://scripts/game/gear_models.gd")
const GLOW_SECS := 180.0       # a glow stick glows this long
const GLOW_FADE := 25.0        # and dims over its last seconds
const BOLT_SECS := 120.0       # a glow bolt glows this long where it sticks
const SPIKE_SECS := 300.0      # a spike stays in the ground this long
const SPIKE_R := 1.6           # this close to a spike you're on cold iron (like the rails' IRON_SAFE)
const SPIKE_KEEP := 2.1        # the dancing lights never come closer to a spike than this
const GLOW_SCARE_R := 2.5      # dancing lights that come this close to a glow stick back off for a moment
const GLOW_DAZZLE_R := 5.0     # light-hating eyes this close to a glow stick see it as a (weak) light
const MAX_BOLT_LIGHTS := 20    # more glow bolts than this still glow, but only the newest light things up
const MAX_SPIKES := 16
const SPIKE_DMG := 25.0
const SPIKE_WISP_X := 5.0      # thrown at a fairy or a dancing light: this many times the damage

## A miner's pick hit rock (on every computer): for story spots that react to the pick.
signal rock_struck(pid: int, pos: Vector3)

var game
var glows := {}     # id -> {pos, lands, until, node, light, tube}
var bolts := {}     # id -> {pos, dir, cid, until, node, light}  (pos/dir in the creature's own frame when cid > 0)
var spikes := {}    # id -> {pos, lands, until, node}
var _next := 1
var _host_t := 0.0
var _mask_view: CanvasLayer
var _mask_on := false
var _breath_t := 0.0


func setup(g) -> void:
	game = g


# ------------------------------------------------------------ glow sticks
func request_glow(path: PackedVector3Array) -> void:
	_glow_req.rpc_id(1, path)


@rpc("any_peer", "call_local", "reliable")
func _glow_req(path: PackedVector3Array) -> void:
	if not multiplayer.is_server() or path.size() < 2:
		return
	var id := _next
	_next += 1
	_glow.rpc(id, path, GLOW_SECS)


@rpc("authority", "call_local", "reliable")
func _glow(id: int, path: PackedVector3Array, secs: float) -> void:
	var node := GM.glow_stick()
	add_child(node)
	node.global_position = path[0]
	var l := OmniLight3D.new()
	l.light_color = GM.GLOW
	l.light_energy = 1.7
	l.omni_range = 7.5
	l.omni_attenuation = 1.3
	l.light_volumetric_fog_energy = 1.2
	l.position = Vector3(0, 0.25, 0)
	node.add_child(l)
	var travel := (path.size() - 1) * 0.05
	var tw := node.create_tween()
	for i in range(1, path.size()):
		tw.tween_property(node, "global_position", path[i], 0.05)
		tw.parallel().tween_property(node, "rotation:z", node.rotation.z + 0.9, 0.05)
	var land := path[path.size() - 1]
	tw.tween_callback(func() -> void:
		node.rotation = Vector3(0, randf() * TAU, 0)
		Sfx.play_at("rock", land, -10.0, 2.2, 25.0))
	glows[id] = {"pos": land, "lands": game.now + travel, "until": game.now + travel + secs, "node": node, "light": l,
		"tube": (node.get_node("Tube") as MeshInstance3D).material_override}
	if travel > 0.0:
		Sfx.play_at("glow_snap", path[0], -4.0, 1.0, 25.0)


## The glow stick lighting up `p` for light-hating eyes (Game.light_on), or Vector3.INF.
func glow_near(p: Vector3, r: float = GLOW_DAZZLE_R) -> Vector3:
	for id in glows:
		var g: Dictionary = glows[id]
		var gp: Vector3 = g["pos"]
		if game.now >= float(g["lands"]) and gp.distance_to(p) < r and game.line_of_sight(gp + Vector3.UP * 0.2, p):
			return gp
	return Vector3.INF


## How many glow sticks are glowing (landed and not gone out).
func glow_count() -> int:
	var n := 0
	for id in glows:
		if game.now >= float(glows[id]["lands"]):
			n += 1
	return n


# ------------------------------------------------------------ cold-iron rail spikes
func request_spike(path: PackedVector3Array) -> void:
	_spike_req.rpc_id(1, path)


@rpc("any_peer", "call_local", "reliable")
func _spike_req(path: PackedVector3Array) -> void:
	if not multiplayer.is_server() or path.size() < 2:
		return
	var by: int = game._sender()
	# what it hits: a creature it passes close by on the way (kids throw at darting wisps: a little leeway).
	# The spike stops there and drops.
	var hit: Creature = null
	for i in range(1, path.size()):
		var best := INF
		for cid in game.creatures:
			var c: Creature = game.creatures[cid]
			if c.state == Creature.DEAD:
				continue
			var mid := c.global_position + Vector3.UP * float(c.cfg.get("height", 1.0)) * 0.5
			var d := Geometry3D.get_closest_point_to_segment(mid, path[i - 1], path[i]).distance_to(mid)
			if d < float(c.cfg.get("radius", 0.3)) + 0.5 and d < best:
				best = d
				hit = c
		if hit:
			path = path.slice(0, i + 1)
			path[i] = Geometry3D.get_closest_point_to_segment(hit.global_position + Vector3.UP * float(hit.cfg.get("height", 1.0)) * 0.5, path[i - 1], path[i])
			break
	var end := path[path.size() - 1]
	var dir := (end - path[path.size() - 2]).normalized()
	# it drops to the ground where it ends (thrown at a flying fairy: under it)
	var rest := end
	var q := PhysicsRayQueryParameters3D.create(end + Vector3.UP * 0.3, end + Vector3.DOWN * 40.0, GameData.L_WORLD | GameData.L_DOOR)
	var g: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if not g.is_empty():
		rest = g["position"]
	var id := _next
	_next += 1
	_spike.rpc(id, path, rest, SPIKE_SECS)
	# too many lying about: the oldest one sinks away
	if spikes.size() > MAX_SPIKES:
		var oldest := -1
		for sid in spikes:
			if oldest < 0 or int(sid) < oldest:
				oldest = int(sid)
		_gone.rpc("spike", oldest)
	if hit:
		var hcid := hit.cid
		var dmg := SPIKE_DMG * (SPIKE_WISP_X if hit.group == "swarm" else 1.0)
		get_tree().create_timer((path.size() - 1) * 0.05).timeout.connect(func() -> void:
			var c: Creature = game.creatures.get(hcid)
			if c and c.state != Creature.DEAD:
				c.take_hit(dmg, by, false, dir))


@rpc("authority", "call_local", "reliable")
func _spike(id: int, path: PackedVector3Array, rest: Vector3, secs: float) -> void:
	var node := GM.spike()
	add_child(node)
	node.global_position = path[0]
	var travel := (path.size() - 1) * 0.05
	var drop := clampf(sqrt(2.0 * maxf(path[path.size() - 1].y - rest.y, 0.0) / 9.8), 0.0, 1.5)
	var tw := node.create_tween()
	for i in range(1, path.size()):
		tw.tween_property(node, "global_position", path[i], 0.05)
		tw.parallel().tween_property(node, "rotation:x", node.rotation.x - 1.1, 0.05)
	if drop > 0.01:
		tw.tween_property(node, "global_position", rest, drop).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	spikes[id] = {"pos": rest, "lands": game.now + travel + drop, "until": game.now + travel + drop + secs, "node": node}
	tw.tween_callback(func() -> void:
		if not spikes.has(id):
			return
		# stuck in the ground, leaning a little, with its frost ring round it
		var stuck := GM.spike(SPIKE_R)
		add_child(stuck)
		stuck.global_position = rest + Vector3.DOWN * 0.05
		stuck.rotation = Vector3(randf_range(-0.2, 0.2), randf() * TAU, randf_range(-0.2, 0.2))
		(stuck.get_node("Ring") as Node3D).global_transform = Transform3D(Basis().scaled(Vector3(1.0, 0.15, 1.0)), rest + Vector3.UP * 0.03)   # (flat on the floor)
		spikes[id]["node"] = stuck
		node.queue_free()
		Sfx.play_at("spike", rest, 0.0, randf_range(0.9, 1.1), 45.0)
		Mats.spark(self, rest + Vector3.UP * 0.1, GM.IRON_GLOW, 6))


## Standing on a cold-iron spot (a spike in the ground): the dancing lights can't touch you. deep.gd's on_iron asks.
func on_spike(p: Vector3) -> bool:
	for id in spikes:
		var s: Dictionary = spikes[id]
		var sp: Vector3 = s["pos"]
		if game.now >= float(s["lands"]) and absf(p.y - sp.y) < 3.0 and Vector2(p.x - sp.x, p.z - sp.z).length() < SPIKE_R:
			return true
	return false


## A dancing light pushed back out of any spike's cold-iron spot. deep.gd's keep_off_iron asks.
func keep_off_spikes(p: Vector3) -> Vector3:
	for id in spikes:
		var s: Dictionary = spikes[id]
		var sp: Vector3 = s["pos"]
		if game.now < float(s["lands"]) or absf(p.y - sp.y) > 4.0:
			continue
		var flat := Vector2(p.x - sp.x, p.z - sp.z)
		if flat.length() < SPIKE_KEEP:
			if flat.length() < 0.05:
				flat = Vector2(1.0, 0.0).rotated(randf() * TAU)
			flat = flat.normalized() * SPIKE_KEEP
			p = Vector3(sp.x + flat.x, p.y, sp.z + flat.y)
	return p


## Where the landed spikes are (cold-iron points).
func iron_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for id in spikes:
		if game.now >= float(spikes[id]["lands"]):
			out.append(spikes[id]["pos"])
	return out


# ------------------------------------------------------------ glow bolts
## The shooter: a glow bolt stuck at `at` flying along `dir`, in creature `cid` (0: the ground or a wall).
func request_bolt(at: Vector3, dir: Vector3, cid: int) -> void:
	var lp := at
	var ld := dir
	var c: Creature = game.creatures.get(cid) if cid > 0 else null
	if c:
		var inv: Transform3D = c.global_transform.affine_inverse()
		lp = inv * at
		ld = (inv.basis * dir).normalized()
	_bolt_req.rpc_id(1, lp, ld, cid if c else 0)


@rpc("any_peer", "call_local", "reliable")
func _bolt_req(at: Vector3, dir: Vector3, cid: int) -> void:
	if not multiplayer.is_server():
		return
	var id := _next
	_next += 1
	_bolt.rpc(id, at, dir, cid, BOLT_SECS)


@rpc("authority", "call_local", "reliable")
func _bolt(id: int, at: Vector3, dir: Vector3, cid: int, secs: float) -> void:
	var c: Creature = game.creatures.get(cid) if cid > 0 else null
	if cid > 0 and c == null:
		return   # (gone on this computer already)
	var wp := at
	var wd := dir
	if c:
		wp = c.global_transform * at
		wd = (c.global_transform.basis * dir).normalized()
	var node := GM.stuck_bolt(Vector3.FORWARD)
	add_child(node)
	node.global_position = wp
	if absf(wd.dot(Vector3.UP)) < 0.99:
		node.look_at(wp + wd, Vector3.UP)
	else:
		node.look_at(wp + wd, Vector3.RIGHT)
	if c:
		node.reparent(c.model if c.model else c, true)
	var l := OmniLight3D.new()
	l.light_color = GM.GLOW
	l.light_energy = 1.0
	l.omni_range = 4.5
	l.light_volumetric_fog_energy = 0.8
	l.position = Vector3(0, 0, 0.12)   # (just out of the hole, back along the shaft)
	node.add_child(l)
	bolts[id] = {"pos": at, "dir": dir, "cid": cid, "until": game.now + secs, "node": node, "light": l}
	# only the newest ones light things up
	var lit: Array = []
	for bid in bolts:
		if is_instance_valid(bolts[bid]["light"]):
			lit.append(int(bid))
	lit.sort()
	while lit.size() > MAX_BOLT_LIGHTS:
		var old: OmniLight3D = bolts[lit.pop_front()]["light"]
		if is_instance_valid(old):
			old.queue_free()


## How many glow bolts are stuck in creature `cid` (0: in the ground and walls).
func bolts_in(cid: int) -> int:
	var n := 0
	for id in bolts:
		if int(bolts[id]["cid"]) == cid and is_instance_valid(bolts[id]["node"]):
			n += 1
	return n


## Host: the bolts come out of a body as it's skinned (Game._harvest gives them back).
func pull_bolts(cid: int) -> void:
	_pull.rpc(cid)


@rpc("authority", "call_local", "reliable")
func _pull(cid: int) -> void:
	for id in bolts.keys():
		if int(bolts[id]["cid"]) == cid:
			_free(bolts[id])
			bolts.erase(id)


# ------------------------------------------------------------ the miner's pick on rock
## The swinger's computer: sparks and a clink where the pick hit rock (everyone sees and hears it).
func pick_spark(at: Vector3, normal: Vector3) -> void:
	_pick_fx(at, normal, multiplayer.get_unique_id())
	_pick_fx_remote.rpc(at, normal)


@rpc("any_peer", "call_remote", "unreliable")
func _pick_fx_remote(at: Vector3, normal: Vector3) -> void:
	_pick_fx(at, normal, multiplayer.get_remote_sender_id())


func _pick_fx(at: Vector3, normal: Vector3, pid: int) -> void:
	Mats.spark(self, at + normal * 0.05, Color(1.0, 0.75, 0.35), 14)
	Sfx.play_at("clink", at, 2.0, randf_range(0.9, 1.1), 40.0)
	rock_struck.emit(pid, at)


# ------------------------------------------------------------ giving gear (the story's rewards)
## Host (or anyone): give player `pid` an item, or a weapon if `id` is one (then `n` is ignored).
func give(pid: int, id: String, n: int = 1, why: String = "") -> void:
	_give.rpc_id(pid, id, n, why)


@rpc("any_peer", "call_local", "reliable")
func _give(id: String, n: int, why: String) -> void:
	give_local(id, n, why)


## This computer's player gets `id` (a weapon or `n` of an item) and is told so.
func give_local(id: String, n: int = 1, why: String = "") -> void:
	if GameData.WEAPONS.has(id):
		if Profile.weapons.has(id):
			return
		Profile.give_weapon(id)
		var k := GameData.weapon_key(id)
		var shared := GameData.weapons_on_key(k).size() > 1
		game.hud.message("Got the %s! Press %d%s to hold it.%s" % [str(GameData.WEAPONS[id]["name"]), k, " (again)" if shared else "",
			("  (" + why + ")") if why != "" else ""], Color(0.95, 0.8, 0.4), 6.0)
	else:
		Profile.add_item(id, n)
		game.hud.message("Got %s x%d%s" % [str(GameData.ITEMS.get(id, {"name": id})["name"]), n, ("  (" + why + ")") if why != "" else ""], Color(0.95, 0.8, 0.4), 5.0)
	Sfx.play("coin", -6.0, 1.2)
	Profile.save_profile()
	if game.local_player:
		game.local_player.refresh_loadout()


# ------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if game == null:
		return
	var now: float = game.now
	for id in glows:
		var g: Dictionary = glows[id]
		var k := clampf((float(g["until"]) - now) / GLOW_FADE, 0.0, 1.0)
		var l = g["light"]
		if is_instance_valid(l):
			(l as OmniLight3D).light_energy = 1.7 * k
		var m: StandardMaterial3D = g["tube"]
		if m:
			m.emission_energy_multiplier = 0.4 + 4.6 * k
	for id in bolts:
		var b: Dictionary = bolts[id]
		var l = b["light"]
		if is_instance_valid(l):
			(l as OmniLight3D).light_energy = 1.0 * clampf((float(b["until"]) - now) / 15.0, 0.0, 1.0)
	_mask_tick(delta)


func _physics_process(delta: float) -> void:
	if game == null or not multiplayer.is_server() or not game.started:
		return
	_host_t -= delta
	if _host_t > 0.0:
		return
	_host_t = 0.25
	var now: float = game.now
	for id in glows.keys():
		if now > float(glows[id]["until"]):
			_gone.rpc("glow", id)
	for id in bolts.keys():
		var b: Dictionary = bolts[id]
		if now > float(b["until"]) or not is_instance_valid(b["node"]):
			_gone.rpc("bolt", id)
	for id in spikes.keys():
		if now > float(spikes[id]["until"]):
			_gone.rpc("spike", id)
	# the dancing lights don't like a glow stick close up: they back off for a moment
	if glows.is_empty():
		return
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.group != "swarm" or c.state == Creature.DEAD or c.state == Creature.FLEE:
			continue
		var gp := glow_near(c.global_position, GLOW_SCARE_R)
		if gp != Vector3.INF:
			c._start_flee(gp, 2.0)


@rpc("authority", "call_local", "reliable")
func _gone(kind: String, id: int) -> void:
	var d: Dictionary = {"glow": glows, "bolt": bolts, "spike": spikes}.get(kind, {})
	if d.has(id):
		_free(d[id])
		d.erase(id)


func _free(e: Dictionary) -> void:
	var n = e.get("node")
	if n != null and is_instance_valid(n):
		(n as Node).queue_free()


## A friend who joins late sees the glow sticks, spikes and bolts still about.
func send_state(pid: int) -> void:
	var now: float = game.now
	for id in glows:
		var g: Dictionary = glows[id]
		var p: Vector3 = g["pos"]
		_glow.rpc_id(pid, id, PackedVector3Array([p, p]), maxf(float(g["until"]) - now, 1.0))
	for id in spikes:
		var s: Dictionary = spikes[id]
		var p: Vector3 = s["pos"]
		_spike.rpc_id(pid, id, PackedVector3Array([p + Vector3.UP * 0.2, p + Vector3.UP * 0.2]), p, maxf(float(s["until"]) - now, 1.0))
	for id in bolts:
		var b: Dictionary = bolts[id]
		_bolt.rpc_id(pid, id, b["pos"], b["dir"], int(b["cid"]), maxf(float(b["until"]) - now, 1.0))


# ------------------------------------------------------------ the gas mask's view
func _mask_tick(delta: float) -> void:
	var me = game.local_player
	var on: bool = me != null and is_instance_valid(me) and me.alive() and me.has_gas_mask() and me.in_bad_air()
	if on != _mask_on:
		_mask_on = on
		if on:
			game.hud.message("You pull on your gas mask. The bad air can't hurt you now. (Still NO fire here!)", Color(0.6, 0.95, 0.55), 6.0)
			Sfx.play("click", -8.0, 0.7)
		if _mask_view == null and on:
			_mask_view = _make_mask_view()
		if _mask_view:
			_mask_view.visible = on
	if on:
		_breath_t -= delta
		if _breath_t <= 0.0:
			_breath_t = 3.4
			Sfx.play("breath", -15.0, 0.62)


func _make_mask_view() -> CanvasLayer:
	var cl := CanvasLayer.new()
	cl.layer = 0   # (under the HUD, so NEXT and the messages stay readable)
	add_child(cl)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
// looking out through a gas mask's two round eye pieces
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	uv.x *= 1.7;
	float d = min(length(uv - vec2(-0.78, -0.08)), length(uv - vec2(0.78, -0.08)));
	float edge = smoothstep(0.86, 0.95, d);
	float rim = smoothstep(0.8, 0.86, d) * (1.0 - edge);
	vec4 glass = vec4(0.25, 0.35, 0.25, 0.07);
	vec4 rubber = vec4(0.02, 0.025, 0.02, 0.95);
	COLOR = mix(mix(glass, vec4(0.12, 0.13, 0.12, 0.85), rim), rubber, edge);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	cl.add_child(r)
	return cl
