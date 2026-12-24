extends Node
## --death-reel[=bear,bigfoot]: a show of how each monster kills you, one after the other, with its name on a
## card first. Right arrow: the next one. Left arrow: that one again. Works with Godot's --write-movie too.

const SHOW := [
	["bear", "Black Bear", "Knocks you flat and mauls you", "farm", 17.0],
	["coyote", "Coyote", "Small, but it goes for the throat", "hiker_camp", 18.2],
	["bobcat", "Bobcat", "Pounces, and doesn't let go", "beacon_0", 16.5],
	["chupacabra", "Chupacabra", "Pins you down to drink", "cabin_1", 19.0],
	["bladenboro", "Beast of Bladenboro", "The big cat of Part 2", "silas", 18.4],
	["bigfoot", "Bigfoot", "Picks you up and pulls you apart", "cabin_1", 17.5],
	["wendigo", "Wendigo", "Holds you up to its teeth", "hiker_camp", 19.2],
	["grafton", "Grafton Monster", "No head. The mouth is in its chest", "farm", 18.8],
	["sheepsquatch", "Sheepsquatch", "Part 2. Those claws are for you", "beacon_0", 18.6],
	["hidebehind", "Hidebehind", "You never saw it coming", "silas", 19.0],
	["mothman", "Mothman", "Carries you up into the dark", "hiker_camp", 19.6],
	["snallygaster", "Snallygaster", "Part 2. Snatches you off the ground", "farm", 17.8],
	["witch", "The Hollow Witch", "Her mouth opens, and goes on opening", "cabin_1", 21.5],
	["dwarf", "Dwarf", "Takes you down under the hill", "beacon_0", 19.0],
	["grey", "The Grey", "Lifts you without a touch", "farm", 21.0],
]

var game
var _card: ColorRect
var _name: Label
var _sub: Label
var _jump := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var ui := CanvasLayer.new()
	ui.layer = 130
	add_child(ui)
	_card = ColorRect.new()
	_card.color = Color(0.01, 0.01, 0.012)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(_card)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_child(box)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 64)
	_name.add_theme_color_override("font_color", Color(0.82, 0.12, 0.08))
	box.add_child(_name)
	_sub = Label.new()
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.add_theme_font_size_override("font_size", 28)
	_sub.add_theme_color_override("font_color", Color(0.85, 0.84, 0.8))
	box.add_child(_sub)
	_name.text = "How it ends"
	_sub.text = "Cryptid Forest 0.16"
	while not game.started or game.local_player == null:
		await get_tree().process_frame
	await _wait(1.5)
	var only := Settings.arg("death-reel").split(",")
	var list: Array = SHOW.filter(func(e: Array) -> bool: return GameData.CREATURES.has(e[0]) and (Settings.arg("death-reel") in ["", "1", "true"] or e[0] in only))
	var i := 0
	while i < list.size():
		_jump = 0
		await _play(list[i], i + 1, list.size())
		if _jump != 1:   # (left arrow: the same one again)
			i += 1
	_name.text = "That's all of them"
	_sub.text = "Sleep well"
	_card.visible = true
	await _wait(2.5)
	get_tree().quit()


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.physical_keycode == KEY_RIGHT:
			_jump = 2
		elif ev.physical_keycode == KEY_LEFT:
			_jump = 1


func _wait(s: float) -> void:
	var t := 0.0
	while t < s and _jump == 0:
		await get_tree().process_frame
		t += get_process_delta_time()


func _play(e: Array, n: int, of: int) -> void:
	var me: Player = game.local_player
	_name.text = str(e[1])
	_sub.text = "%s\n%d of %d" % [e[2], n, of]
	_card.visible = true
	game.hud.visible = false
	game._t_spawn = 99999.0
	for c0 in game.creatures.keys():
		game.remove_creature(c0)
	me.revive()
	me.hp = me.max_hp
	Profile.give_weapon("shotgun")
	Profile.give_weapon("rifle")
	me.refresh_loadout()
	me.equip_weapon("shotgun" if n % 2 else "rifle")
	game.hour = float(e[4])
	game._update_env(true)
	var at: Vector3 = game.world.locations.get(e[3], me.global_position)
	at = _open_ground(at)
	me.global_position = at + Vector3.UP * 0.3
	me.velocity = Vector3.ZERO
	var way := _open_way(at)
	me.yaw = atan2(-way.x, -way.z)
	me.pitch = 0.0
	me.flashlight_on = float(e[4]) > 18.9
	await _wait(2.0)   # (read the card, and let the grass grow in)
	var far := at + way * 8.0
	far.y = game.world.terrain.sample(far.x, far.z)
	var c: Creature = game.spawn_creature(str(e[0]), far)
	if c == null:
		return
	c.frozen = true
	c.yaw = atan2(-way.x, -way.z)
	c.rotation.y = c.yaw
	await _wait(0.3)
	_card.visible = false
	await _wait(0.8)   # there it is
	var t := 0.0
	while t < 1.5 and _jump == 0:   # and here it comes
		t += get_process_delta_time()
		var p := at + way * lerpf(8.0, 2.2, pow(minf(t / 1.5, 1.0), 1.5))
		p.y = game.world.terrain.sample(p.x, p.z)
		c.global_position = p
		await get_tree().process_frame
	me.hp = 1.0
	game.damage_player(me.peer_id, 999.0, c.global_position, 0.0, c.cid)
	await get_tree().process_frame
	await get_tree().process_frame
	var d = game.death_scenes.get(me.peer_id)
	print("REEL %s %s" % [e[0], "ok" if is_instance_valid(d) else "NO SCENE"])
	while is_instance_valid(d) and not d.ended and _jump == 0:
		await get_tree().process_frame
	if is_instance_valid(d) and not d.ended:
		d._close()
	_card.visible = true
	_name.text = ""
	_sub.text = ""


## Somewhere level near the place, out in the open.
func _open_ground(p: Vector3) -> Vector3:
	var best := p
	var score := -INF
	for k in range(60):
		var a := k * 2.4
		var q := p + Vector3(cos(a), 0, sin(a)) * (2.0 + k * 0.28)
		q.y = game.world.terrain.sample(q.x, q.z)
		if q.y < Terrain.WATER + 0.4 or game.world.building_at(q + Vector3.UP) != null:
			continue
		var s := -absf(q.y - p.y) * 0.3
		for b in range(8):
			var o := q + Vector3(cos(b * PI / 4.0), 0, sin(b * PI / 4.0)) * 4.0
			s -= absf(game.world.terrain.sample(o.x, o.z) - q.y) * 0.5
			if not _free(q, o):
				s -= 2.0
		if s > score:
			score = s
			best = q
	return best


func _free(a: Vector3, b: Vector3) -> bool:
	var sp: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	b.y = game.world.terrain.sample(b.x, b.z)
	return sp.intersect_ray(PhysicsRayQueryParameters3D.create(a + Vector3.UP * 1.3, b + Vector3.UP * 1.3, GameData.L_WORLD | GameData.L_DOOR)).is_empty()


func _open_way(at: Vector3) -> Vector3:
	var best := Vector3.FORWARD
	var score := -INF
	for k in range(16):
		var w := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
		var s := -absf(game.world.terrain.sample(at.x + w.x * 8.0, at.z + w.z * 8.0) - at.y)
		if not _free(at, at + w * 9.0):
			s -= 6.0
		if s > score:
			score = s
			best = w
	return best
