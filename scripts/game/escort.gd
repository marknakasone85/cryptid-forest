extends RefCounted
## Someone you found walks along with you: Danny out of the cave, Wade up through the mine, Hank back from the woods,
## the hikers, Jo, the Hatchers. They walk in your footsteps (so never through a wall or off a bridge), a few metres
## behind, and run when you run. Near where they belong (the fire, the platform, town) they go the last bit by
## themselves. Every computer moves its own copy: nothing in the story waits for where they are.

# who: [where they are when you find them, where they're going, what to call that]
const WHO := {
	"danny": [["cave_danny"], ["fire_danny"], "the fire by the station"],
	"wade": [["cave_wade", "lead_wade"], ["lead_wade", "fire_wade"], "the fire by the station"],
	"hank": [["hank_lost"], ["st_hank"], "the station"],
	"maya": [["mine_maya"], ["town_maya", "st_maya"], "town"],
	"ben": [["mine_ben"], ["town_ben", "st_ben"], "town"],
	"leo": [["mine_leo"], ["town_leo", "st_leo"], "town"],
	"jo": [["pilot_wreck"], ["town_jo", "st_jo"], "town"],
	"ruth": [["ruth_farm"], ["town_ruth", "st_ruth"], "town"],
	"dell": [["dell_farm"], ["town_dell", "st_dell"], "town"],
}
const END := {"lead_wade": "fire_wade"}   # (still to be led out: where they're going in the end)
const GAP := 2.3         # how far behind you the first one walks, and how much further back each other one
const ROW := 1.25
const MEET := 12.0       # they set off once you're this near
const NEAR := 18.0       # this near their place they walk over to it
const GIVE_UP := 150.0   # seconds of you going somewhere else before they make their own way there

var npc: Node3D
var w
var id := ""
var key := ""
var leader: Node3D
var speed := 0.0
var dir := Vector3.ZERO
var done := false
var homing := false
var _crumbs: Array[Vector3] = []   # where you walked, oldest first
var _len := 0.0                    # metres of it still to walk
var _best := INF
var _lost_t := 0.0
var _hid := false                  # just came through a door after you: unseen until you step clear
var _hid_t := 0.0
var _via := Vector3.INF


static func leads(who: String, from: String, to: String) -> bool:
	return WHO.has(who) and from in WHO[who][0] and to in WHO[who][1]


func setup(n: Node3D, world, to: String) -> void:
	npc = n
	w = world
	id = n.npc_id
	key = to


func place() -> Array:
	return w.npc_places.get(END.get(key, key), [])


## The one they walk behind: whoever is nearest, until that one's gone.
func _pick() -> void:
	if leader and is_instance_valid(leader) and leader.alive():
		return
	leader = null
	var best := INF
	for p in npc.get_tree().get_nodes_in_group("players"):
		var d: float = (p as Node3D).global_position.distance_to(npc.global_position)
		if d < best and p.alive():
			best = d
			leader = p


## How far back in the line this one walks.
func _slot() -> int:
	var k := 0
	for other in w.npcs:
		if other == id:
			break
		var e = w.npcs[other].escort
		if e and e.leader == leader and not e.homing:
			k += 1
	return k


func _ground(p: Vector3, up: float = 0.6, down: float = 1.3) -> float:
	var hit := npc.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		p + Vector3.UP * up, p + Vector3.DOWN * down, GameData.L_WORLD))
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


func tick(delta: float) -> void:
	if done:
		return
	var pl := place()
	if pl.is_empty():
		done = true
		return
	var home: Vector3 = pl[0]
	if homing:
		_walk_home(delta, home)
		return
	_pick()
	if leader == null:
		_ease(delta, 0.0)
		return
	var lp := leader.global_position
	if _crumbs.is_empty():
		# waiting where you found them, until you come (after a load, say)
		_ease(delta, 0.0)
		if lp.distance_to(npc.global_position) > MEET:
			return
		_crumbs.append(npc.global_position)
		_tell("%s coming with you. Lead the way to %s!" % ["are" if id in ["maya", "ruth"] else "is", WHO[id][2]])
	# your footsteps
	var last: Vector3 = _crumbs[-1]
	var d := lp.distance_to(last)
	if d > 0.35:
		var gy := _ground(lp)
		if d > 7.0 and lp.distance_to(npc.global_position) < 5.0:
			_crumbs = [npc.global_position]   # (you came back to them)
			_len = 0.0
		elif d > 7.0:
			if not is_nan(gy):   # a door, a shaft, a climb: they come out right after you
				lp.y = gy
				_crumbs = [lp]
				_len = 0.0
				npc.global_position = lp
				_hid = true
				_hid_t = 0.0
				npc.visible = false
		elif not is_nan(gy):
			lp.y = gy
			_crumbs.append(lp)
			_len += last.distance_to(lp)
	var back := GAP + _slot() * ROW
	if _hid:
		_hid_t += delta
		if leader.global_position.distance_to(npc.global_position) < 1.5 + _slot() * 0.9:
			if _hid_t < 0.35 + _slot() * 0.3 or not _beside():   # (you stay put: then they step out next to you)
				return
		_hid = false
		npc.visible = true
	while _len > 32.0 and _crumbs.size() > 2:   # left far behind: they catch up out of sight
		_len -= _crumbs[0].distance_to(_crumbs[1])
		_crumbs.remove_at(0)
		npc.global_position = _crumbs[0]
	var gap := _len - back
	var want := 0.0
	if gap > (0.5 if speed < 0.2 else 0.05):
		want = clampf(gap * 1.5, 1.3, 9.0)
	_ease(delta, want)
	_step(speed * delta)
	_lost(delta, home)


## Out beside you, where there's room: behind you if possible. False if there isn't any.
func _beside() -> bool:
	var at := leader.global_position
	var back: Vector3 = -leader.look_dir()
	back.y = 0.0
	back = back.normalized() if back.length() > 0.1 else Vector3.BACK
	for turn: float in [0.5, -0.5, 1.2, -1.2, 2.0, -2.0, 2.8]:
		var p := at + back.rotated(Vector3.UP, turn + _slot() * 0.4) * (1.5 + _slot() * 0.5)
		var gy := _ground(p)
		if is_nan(gy) or absf(gy - at.y) > 0.5:
			continue
		p.y = gy
		if _clear(at, p):
			npc.global_position = p
			_crumbs = [p, at]
			_len = p.distance_to(at)
			return true
	return false


## On along the footsteps.
func _step(m: float) -> void:
	while m > 0.0001 and _crumbs.size() > 1:
		var a := npc.global_position
		var b: Vector3 = _crumbs[1]
		var d := a.distance_to(b)
		if d <= m:
			npc.global_position = b
			_crumbs.remove_at(0)
			m -= d
			_len = maxf(0.0, _len - d)
		else:
			var to := (b - a) / d
			npc.global_position = a + to * m
			_len = maxf(0.0, _len - m)
			if Vector2(to.x, to.z).length() > 0.2:
				dir = Vector3(to.x, 0.0, to.z).normalized()
			m = 0.0


func _ease(delta: float, want: float) -> void:
	speed = lerpf(speed, want, 1.0 - exp(-6.0 * delta))
	if want == 0.0 and speed < 0.05:
		speed = 0.0


# ------------------------------------------------------------ there
func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _lost(delta: float, home: Vector3) -> void:
	var at := npc.global_position
	if World.is_deep(at) != World.is_deep(home) or END.has(key):
		_lost_t = 0.0
		return
	var d := _flat(at, home)
	if d < NEAR and _clear(at, home):
		homing = true
		_via = Vector3.INF
		var fire: Vector3 = w.locations.get("town_fire", Vector3.INF)
		if fire != Vector3.INF:   # round the fire barrel, not through it
			var ab := Vector2(home.x - at.x, home.z - at.z)
			var k := clampf(Vector2(fire.x - at.x, fire.z - at.z).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
			var near := at.lerp(home, k)
			if _flat(near, fire) < 1.3 and k > 0.05 and k < 0.95:
				var side := Vector3(-ab.y, 0.0, ab.x).normalized()
				_via = fire + side * (1.9 if side.dot(near - fire) >= 0.0 else -1.9)
		return
	if d < _best - 8.0:
		_best = d
		_lost_t = 0.0
	_lost_t += delta
	if (_lost_t > GIVE_UP or (d < 45.0 and _lost_t > 30.0)) and not _watched() and not _watched_at(home):
		_arrive()


## Nothing solid between here and there, at knee and chest height.
func _clear(a: Vector3, b: Vector3) -> bool:
	var space := npc.get_world_3d().direct_space_state
	for h: float in [0.5, 1.2]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, maxf(a.y, b.y) + h, a.z), b + Vector3.UP * h, GameData.L_WORLD | GameData.L_DOOR | GameData.L_RAIL)
		if not space.intersect_ray(q).is_empty():
			return false
	return true


func _watched() -> bool:
	return _watched_at(npc.global_position)


func _watched_at(p: Vector3) -> bool:
	var cam := npc.get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(p) < 70.0 and cam.is_position_in_frustum(p + Vector3.UP)


func _walk_home(delta: float, home: Vector3) -> void:
	var to := home if _via == Vector3.INF else _via
	var at := npc.global_position
	var d := _flat(at, to)
	if d < 0.12:
		if _via != Vector3.INF:
			_via = Vector3.INF
			return
		_arrive()
		return
	_ease(delta, clampf(d * 2.0, 0.9, 2.7))
	dir = Vector3(to.x - at.x, 0.0, to.z - at.z).normalized()
	var p := at + dir * minf(speed * delta, d)
	var gy := _ground(p, 1.3, 2.0)
	if not is_nan(gy):
		p.y = lerpf(at.y, gy, 1.0 - exp(-12.0 * delta))
	npc.global_position = p


func _arrive() -> void:
	var pl := place()
	npc.visible = true
	npc.move_to(pl[0], float(pl[1]))
	done = true
	speed = 0.0
	_tell("made it to %s." % WHO[id][2], Color(0.75, 0.95, 0.7))


func _tell(s: String, col: Color = Color(0.85, 0.95, 0.75)) -> void:
	if id in ["ben", "leo", "dell"]:
		return   # (one of them speaks for all)
	s = "%s %s" % [{"maya": "The hikers", "ruth": "Ruth and Dell"}.get(id, str(Story.NPCS[id]["name"]).split(" ")[0]), s]
	var me = npc.get_tree().get_first_node_in_group("players")
	if me and me.game and me.game.hud:
		me.game.hud.message(s, col, 6.0)
