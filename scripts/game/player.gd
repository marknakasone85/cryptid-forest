class_name Player
extends CharacterBody3D
## A survivor seen in first person. The local copy reads input, owns its own health, survival stats
## and inventory, and streams its state to everyone. Other copies are puppets driven by that stream.

const EYE_H := 1.62
const CROUCH_EYE := 1.0
const DOWNED_EYE := 0.45
const GRAVITY := 20.0
const BODY_LAYER := 2
const VIEW_LAYER := 1 << 9   # the weapon in your hands: your flashlight skips it (it would burn white this close)
const GUNS := preload("res://scripts/game/gun_models.gd")
const GUN_FX := preload("res://scripts/game/gun_fx.gd")
const SYNC_RATE := 0.05
const FLAG_LIGHT := 1
const FLAG_CROUCH := 2
const FLAG_SPRINT := 4
const FLAG_ADS := 8
const FLAG_HIDDEN := 16
const FLAG_WATER := 32
const FLAG_TORCH := 64
const FLAG_INSIDE := 128
const FLAG_BURN := 256
const FLAG_RIDE := 512   # standing on the train: the position sent is on the flatcar, not in the world
const FLAG_SEARCH := 1024   # Cryptid Forest 2: holding a lit searchlight
const FLAG_MASK := 2048     # Cryptid Forest 2: wearing the gas mask (in bad air)

var peer_id := 1
var game: Game
var player_name := "Survivor"
var color := Color.WHITE
var summary := {}
var is_local := false

# status (owned by the local client, mirrored to everyone)
var hp := 100.0
var max_hp := 100.0
var downed := false
var bleed := 0.0
var hunger := 90.0
var thirst := 90.0
var stamina := 100.0
var stamina_max := 100.0
var battery := 100.0
var flashlight_on := false
var goggles_on := false   # night vision (or the scope helmet's scopes down): only on this computer's screen
var thermal := true        # the scope helmet: looking through its thermal (else its night vision)
var crouching := false
var sprinting := false
var ads := false
var aim_toggled := false   # aiming switched on by a click (or Q), until the next click
const LONG_GUNS := ["rifle", "shotgun", "lever", "crossbow"]   # held to the shoulder
var scoped := false     # looking through the rifle scope: the HUD draws the scope, the gun model hides
var _fire_buf := 0.0    # a click a moment too early still fires as soon as the gun is ready
var _reload_more := false   # the shotgun goes back to loading shells after a shot that cut a reload short
var hidden := false
var in_water := false
var in_building := false
var torch_lit := false
var on_fire := false
var burn_t := 0.0
var _burn_fx: Node3D
var _burn_flash := 0.0
var weapon_id := "knife"
var slot := 0
var mag := 0
var reserve := 0
var reloading := false
var torch_burn := 0.0
var interact_text := ""
var interact_progress := 0.0
var riding := false           # on the train's flatcar during the last ride
var ride_local := Vector3.ZERO
var net_ride := false
var _ride_down_t := 0.0

# look
var yaw := 0.0
var pitch := 0.0

# puppet state
var net_pos := Vector3.ZERO
var climbing := false          # on a ladder (the water tower's): W up, S down, Space lets go
var _ladder: Dictionary = {}
var _climb_t := 0.0            # 0 at the foot of the ladder, 1 at the top
const CLIMB_SPEED := 2.2       # metres a second
var _trail: Array[Vector3] = []   # where you last walked freely: up to 7 spots, 1.5 s apart ("I'm stuck" falls back to it)
var _trail_t := 0.0
var net_yaw := 0.0
var net_pitch := 0.0
var net_weapon := ""
var _prev_pos := Vector3.ZERO
var _speed := 0.0

# nodes
var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var vm_root: Node3D
var vm: Dictionary = {}
var rig: Dictionary = {}
var body_root: Node3D
var held: Node3D
var name_tag: Label3D

# internals
var move_vel := Vector3.ZERO
var knock := Vector3.ZERO
var fire_cd := 0.0
var cycle_t := 0.0
var reload_t := 0.0
var draw_t := 0.0
var swing_t := 1.0
var recoil_vis := 0.0
var recoil_return := 0.0
var cycle_len := 0.6      # how long this pump, bolt or lever stroke takes (cycle_t counts down from it)
var since_shot := 9.0     # seconds since the last shot
var shots_fired := 0      # turns the revolver's cylinder
var _ejected := true      # this stroke's empty case is out
var _kick := Vector3.ZERO       # the gun's own recoil: back, up, twist (a spring)
var _kick_v := Vector3.ZERO
var _view_fill: OmniLight3D     # the flashlight's spill on your hands
var _idle_t := 0.0
var look_delta := Vector2.ZERO
var sway := Vector2.ZERO
var bob_t := 0.0
var shake := 0.0
var step_acc := 0.0
var sync_t := 0.0
var status_t := 0.0
var scan_t := 0.0
var env_t := 0.0
var cur_eye := EYE_H
var hold_t := 0.0
var hold_on := false
var _bow_tip := false
var _hold_key := ""
var target := {}
var fall_speed := 0.0
const GORGE_FALL := {"easy": 10.0, "normal": 25.0, "hard": 40.0}   # the most a fall into Cinder Gap's gorge hurts
var air_top_y := 0.0   # highest point since you last stood on the ground (fall damage counts the drop)
var stamina_lock := 0.0
var rock_cd := 0.0
var flicker_t := 0.0
var hex_t := 0.0   # the Hollow Witch's laugh: the flashlight gutters this many more seconds
var _anim_phase := 0.0
var _armor_shown := ""
var rng := RandomNumberGenerator.new()


func setup(id: int, g: Game) -> void:
	peer_id = id
	game = g
	name = str(id)
	set_multiplayer_authority(id)
	is_local = id == Net.my_id()
	summary = Net.players.get(id, Profile.summary())
	player_name = str(summary.get("name", "Survivor"))
	color = Net.player_color(id)


func _ready() -> void:
	add_to_group("players")
	GUN_FX.warm()
	rng.randomize()
	collision_layer = GameData.L_PLAYER
	collision_mask = GameData.L_WORLD | GameData.L_GLASS | GameData.L_DOOR | GameData.L_RAIL
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.6
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	head = Node3D.new()
	head.position = Vector3(0, EYE_H, 0)
	add_child(head)
	body_root = Node3D.new()
	add_child(body_root)
	_build_body()
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(1.0, 0.94, 0.82)
	flashlight.light_energy = 4.5
	flashlight.spot_range = 34.0
	flashlight.spot_angle = 23.0
	flashlight.spot_angle_attenuation = 1.1
	flashlight.spot_attenuation = 0.9
	flashlight.light_volumetric_fog_energy = 0.8
	flashlight.visible = false
	if is_local:
		camera = Camera3D.new()
		camera.fov = 75.0
		camera.near = 0.04
		camera.far = 600.0
		camera.cull_mask = 0xFFFFF & ~BODY_LAYER
		head.add_child(camera)
		camera.current = true
		vm_root = Node3D.new()
		camera.add_child(vm_root)
		flashlight.shadow_enabled = Settings.quality >= 1
		flashlight.position = Vector3(0.18, -0.15, -0.1)
		flashlight.light_cull_mask = 0xFFFFF & ~VIEW_LAYER
		camera.add_child(flashlight)
		_view_fill = OmniLight3D.new()
		_view_fill.light_cull_mask = VIEW_LAYER
		_view_fill.light_color = Color(1.0, 0.93, 0.82)
		_view_fill.omni_range = 1.6
		_view_fill.omni_attenuation = 0.8
		_view_fill.position = Vector3(-0.25, 0.3, -0.15)
		_view_fill.light_volumetric_fog_energy = 0.0
		camera.add_child(_view_fill)
		refresh_light()
		if Settings.has_arg("flashlight"):   # screenshots: start with the light on
			flashlight_on = true
		_load_survival()
		refresh_loadout()
	else:
		flashlight.position = Vector3(0.15, -0.12, -0.25)
		head.add_child(flashlight)
		name_tag = Label3D.new()
		name_tag.text = player_name
		name_tag.font_size = 48
		name_tag.pixel_size = 0.006
		name_tag.outline_size = 10
		name_tag.modulate = color
		name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_tag.position = Vector3(0, 2.15, 0)
		name_tag.visibility_range_end = 45.0
		add_child(name_tag)
	net_pos = global_position
	_prev_pos = global_position
	_gear_ready()


func _build_body() -> void:
	for c in body_root.get_children():
		c.queue_free()
	var armor := str(summary.get("armor", "canvas"))
	_armor_shown = armor
	var jacket: Color = GameData.ARMORS.get(armor, GameData.ARMORS["canvas"])["color"]
	var skin := Color(0.78, 0.6, 0.48).darkened(float(int(summary.get("color", peer_id)) % 4) * 0.12)
	rig = Models.you(int(summary.get("color", peer_id)), jacket, skin, color)
	body_root.add_child(rig["root"])
	_helmet_shown = bool(summary.get("helmet", false))
	if _helmet_shown and rig.has("head"):   # the scope helmet, in place of the woolly hat
		var hat := (rig["head"] as Node3D).get_node_or_null("Hat")
		if hat:
			hat.visible = false
		(rig["head"] as Node3D).add_child(GEAR_MODELS.helmet())
	if is_local and rig.has("life"):
		rig["life"].always = true
	if is_local:
		_set_layers(body_root, BODY_LAYER)
	else:
		Mats.off_decals(body_root)


func _set_layers(n: Node, layer: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = layer
	for c in n.get_children():
		_set_layers(c, layer)


func _no_shadows(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadows(c)


func apply_summary(s: Dictionary) -> void:
	summary = s
	player_name = str(s.get("name", player_name))
	if name_tag:
		name_tag.text = player_name
	if str(s.get("armor", "canvas")) != _armor_shown or bool(s.get("helmet", false)) != _helmet_shown:
		_build_body()


# ------------------------------------------------------------ queries used by the AI
func eye_pos() -> Vector3:
	return global_position + Vector3(0, head.position.y, 0)


func look_dir() -> Vector3:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD


func light_on() -> bool:
	return (flashlight_on or searchlight_on()) and not downed


func alive() -> bool:
	return not downed


# ------------------------------------------------------------ loadout & items
func refresh_loadout() -> void:
	if not is_local:
		return
	summary = Profile.summary()
	max_hp = GameData.max_hp(summary)
	stamina_max = GameData.stamina_max(summary)
	hp = minf(hp, max_hp)
	if not Profile.weapons.has(weapon_id):
		weapon_id = ""
		var owned := owned_weapons()
		if not owned.is_empty():
			_set_weapon(owned[0])
	else:
		# Same weapon still equipped: refresh counts without rebuilding it (keeps a reload or aim going).
		if vm.is_empty():
			var cur := weapon_id
			weapon_id = ""
			_set_weapon(cur)
		else:
			_update_ammo()
	Net.update_my_summary()


## The weapons you own, in number-key order (the weapon bar at the top right shows the same).
func owned_weapons() -> Array[String]:
	var out: Array[String] = []
	for w in GameData.weapon_order():
		if Profile.weapons.has(w):
			out.append(str(w))
	return out


func equip_weapon(id: String) -> bool:
	if not Profile.weapons.has(id):
		return false
	_set_weapon(id)
	return true


## Number key i+1: always the same weapon (1 knife ... 5 revolver ... 8 bow, 9 silver derringer).
func equip_slot(i: int) -> void:
	if i < 0 or i >= GameData.WEAPON_ORDER.size():
		return
	var id := str(GameData.WEAPON_ORDER[i])
	if not equip_weapon(id) and is_local:
		game.hud.message("You don't have the %s yet." % str(GameData.WEAPONS[id]["name"]), Color(1, 0.7, 0.4), 2.5)


func _cycle_weapon(dir: int) -> void:
	var owned := owned_weapons()
	if owned.is_empty():
		return
	if _in_gas():
		owned.erase("torch")   # (no fire in the gas: the wheel skips the torch instead of sticking on it)
		if owned.is_empty():
			return
	var i := owned.find(weapon_id)
	_set_weapon(owned[posmod((i if i >= 0 else 0) + dir, owned.size())])


func _set_weapon(id: String) -> void:
	if weapon_id == id and not vm.is_empty():
		return
	if id == "torch" and is_local and _in_gas() and not vm.is_empty():
		game.hud.message("No fire here! GAS! A torch down here could blow up the whole tunnel.", Color(1, 0.55, 0.35))
		return
	weapon_id = id
	ads = false
	aim_toggled = false
	reloading = false
	_fire_buf = 0.0
	_reload_more = false
	draw_t = 0.0
	swing_t = 1.0
	if vm.has("root"):
		(vm["root"] as Node3D).queue_free()
	vm = Models.weapon_view(id)
	vm_root.add_child(vm["root"])
	_no_shadows(vm["root"])
	_set_layers(vm["root"], VIEW_LAYER)
	# it comes up into view from your side
	vm_root.position = view_pos(id, false, 0.0) + Vector3(0.04, -0.3, 0.06)
	vm_root.rotation = view_rot(id, false) + Vector3(-0.7, 0.35, 0.0)
	_kick = Vector3.ZERO
	_kick_v = Vector3.ZERO
	_ejected = true
	_update_ammo()
	torch_burn = Profile.torch_burn
	Sfx.play("click", -12.0, 0.8)
	_gear_equipped(id)


func _update_ammo() -> void:
	var w: Dictionary = GameData.WEAPONS.get(weapon_id, {})
	mag = int(Profile.mags.get(weapon_id, 0))
	reserve = Profile.count(str(w.get("ammo", ""))) if w.has("ammo") else 0
	if str(w.get("kind", "")) == "bow":
		mag = 1 if reserve > 0 else 0   # an arrow is nocked whenever you have one


func use_item(id: String) -> void:
	if downed:
		game.hud.message("You can't do that while you're down.")
		return
	var info: Dictionary = GameData.ITEMS.get(id, {})
	var medic := 1.0 + 0.25 * Profile.skill_rank("medic")
	match str(info.get("use", "")):
		"battery":
			if Profile.take_item(id):
				battery = 100.0
				Sfx.play("click")
				game.hud.message("Fresh batteries in the flashlight.")
		"heal":
			if hp >= max_hp - 0.5:
				game.hud.message("You're not hurt.")
				return
			if Profile.take_item(id):
				hp = minf(max_hp, hp + float(info["amount"]) * medic)
				Sfx.play("pickup", -6.0, 0.8)
				game.hud.message("Patched up with a %s." % str(info["name"]).to_lower())
		"eat":
			if Profile.take_item(id):
				hunger = minf(100.0, hunger + float(info.get("food", 0.0)))
				thirst = clampf(thirst + float(info.get("thirst", 0.0)), 0.0, 100.0)
				hp = clampf(hp + float(info.get("heal", 0.0)), 1.0, max_hp)
				Sfx.play("eat")
				if id == "raw_meat":
					game.hud.message("Raw meat. Your stomach turns. Cook it at a workbench next time.", Color(0.9, 0.6, 0.5))
				else:
					game.hud.message("You ate the %s." % str(info["name"]).to_lower())
		"drink":
			if Profile.take_item(id):
				thirst = minf(100.0, thirst + float(info.get("water", 0.0)))
				Sfx.play("drink")
				game.hud.message("Ahh, water.")
		"trap":
			game.traps.try_set(self)   # (Set in the pack: in front of you, like Y)
	_send_status()
	Profile.save_profile()


func _quick_heal() -> void:
	if Profile.count("bandage") > 0:
		use_item("bandage")
	elif Profile.count("medkit") > 0:
		use_item("medkit")
	else:
		game.hud.message("No bandages or first-aid kits.")


func _load_survival() -> void:
	var s: Dictionary = Profile.get_meta("survival", {}) if Profile.has_meta("survival") else {}
	hunger = float(s.get("hunger", 90.0))
	thirst = float(s.get("thirst", 90.0))
	battery = float(s.get("battery", 100.0))


func save_survival() -> void:
	Profile.set_meta("survival", {"hunger": hunger, "thirst": thirst, "battery": battery})


# ------------------------------------------------------------ frame updates
func _unhandled_input(event: InputEvent) -> void:
	if not is_local:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := Settings.mouse_sensitivity * (camera.fov / 75.0)
		yaw -= mm.relative.x * sens
		pitch = clampf(pitch - mm.relative.y * sens, -1.45, 1.45)
		look_delta += mm.relative
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and game.hud and not game.hud.is_ui_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A miner's headlamp (from the Deep Line's lamp room): a wider beam, and batteries that last twice as long.
func refresh_light() -> void:
	var hl := is_local and Profile.count("headlamp") > 0
	flashlight.spot_angle = 33.0 if hl else 23.0
	flashlight.spot_range = 30.0 if hl else 34.0
	flashlight.light_energy = _light_energy()


func _light_energy() -> float:
	return 4.2 if is_local and Profile.count("headlamp") > 0 else 4.5   # (a wider beam spreads a little thinner)


## Somewhere else at once (the Deep Line's cage lift), facing `face_yaw`.
func teleport(to: Vector3, face_yaw: float) -> void:
	climbing = false
	global_position = to
	velocity = Vector3.ZERO
	move_vel = Vector3.ZERO
	knock = Vector3.ZERO
	fall_speed = 0.0
	air_top_y = to.y
	net_pos = to
	yaw = face_yaw
	pitch = 0.0
	_trail.clear()


## Standing in the Deep Line's bad air: no fire.
func _in_gas() -> bool:
	return game.world.deep != null and game.world.deep.in_gas(global_position)


func _physics_process(delta: float) -> void:
	if is_local:
		_local_physics(delta)
	else:
		_remote_physics(delta)


func _process(delta: float) -> void:
	if is_local:
		_local_view(delta)


func _can_act() -> bool:
	return game.started and not downed and not (game.hud and game.hud.is_ui_open())


func _local_physics(delta: float) -> void:
	var act := _can_act()
	fire_cd -= delta
	cycle_t -= delta
	_fire_buf -= delta
	rock_cd -= delta
	stamina_lock -= delta
	# menus (while a panel is open the HUD handles Esc / Tab itself)
	if game.started and not game.hud.is_ui_open():
		if in_scene:
			pass   # (Esc skips the scene)
		elif Input.is_action_just_pressed("pause"):
			game.hud.toggle_pause()
		elif not downed and Input.is_action_just_pressed("inventory"):
			game.hud.toggle_inventory()
		elif not downed and Input.is_action_just_pressed("map"):
			game.hud.toggle_map()
	# environment checks a few times a second
	env_t -= delta
	if env_t <= 0.0:
		env_t = 0.2
		in_water = game.world.is_water(global_position)
		in_building = game.world.building_at(global_position + Vector3.UP * 0.5) != null
		hidden = crouching and game.world.in_bush(global_position)
	# movement
	crouching = act and Input.is_action_pressed("crouch")
	var input := Vector2.ZERO
	if act:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var moving := input.length() > 0.1
	sprinting = act and moving and Input.is_action_pressed("sprint") and input.y < 0.2 and stamina > 1.0 \
		and not crouching and not ads and stamina_lock <= 0.0
	var spd := GameData.PLAYER_WALK
	if sprinting:
		spd = GameData.PLAYER_SPRINT
	elif crouching:
		spd = GameData.PLAYER_CROUCH
	if ads:
		spd *= 0.6
	spd *= GameData.armor_speed(summary)
	if in_water:
		spd *= 0.55
	if hunger < 8.0 or thirst < 8.0:
		spd *= 0.8
	rotation.y = yaw
	if climbing and (downed or riding):
		climbing = false
	if riding:
		_ride_move(delta, input, spd)
	elif climbing:
		_climb_step(delta, input, act)
	else:
		var wish := global_basis * Vector3(input.x, 0.0, input.y)
		wish.y = 0.0
		if wish.length() > 1.0:
			wish = wish.normalized()
		var accel := 11.0 if is_on_floor() else 2.5
		move_vel = move_vel.lerp(wish * spd, 1.0 - exp(-accel * delta))
		knock = knock.lerp(Vector3.ZERO, 1.0 - exp(-5.0 * delta))
		velocity.x = move_vel.x + knock.x
		velocity.z = move_vel.z + knock.z
		if is_on_floor():
			# hurt only by a real drop: wedged between two steep banks you keep "falling" without going
			# anywhere, and the speed alone would do huge damage on a tiny landing
			var drop := maxf(air_top_y - global_position.y, 0.0)
			var v := minf(fall_speed, sqrt(2.0 * GRAVITY * drop))
			if v > 12.5:
				var fdmg := (v - 12.5) * 9.0
				if game.saga and (game.saga.gorge_floor(global_position) or game.saga.gorge_wall(global_position)):
					# Cinder Gap's gorge: the creek and its gravel break the fall. It hurts, but you stay on your
					# feet to climb out (knocked down at the bottom, nobody could reach you)
					fdmg = minf(minf(fdmg, float(GORGE_FALL.get(game.diff_id, 25.0))), maxf(hp - 5.0, 0.0))
					game.hud.message("Ow! You fell down into the gorge. Hold E to climb up the rocks.", Color(0.95, 0.85, 0.6), 5.0)
				_hurt_self(fdmg)
			fall_speed = 0.0
			air_top_y = global_position.y
			if act and Input.is_action_just_pressed("jump") and stamina > 8.0:
				velocity.y = 5.2
				stamina -= 8.0
		else:
			velocity.y -= GRAVITY * delta
			fall_speed = maxf(fall_speed, -velocity.y)
			air_top_y = maxf(air_top_y, global_position.y)
		if in_water:
			velocity.y = maxf(velocity.y, -2.5)
			fall_speed = 0.0
		move_and_slide()
		_trail_t -= delta
		if _trail_t <= 0.0:
			_trail_t = 1.5
			if is_on_floor() and not in_water and not in_building and Vector2(velocity.x, velocity.z).length() > 1.5:
				_trail.push_front(global_position)
				if _trail.size() > 7:
					_trail.pop_back()
	# survival
	_survival(delta)
	_gear_tick(delta)
	# actions
	if act:
		if not climbing:   # both hands on the ladder
			_weapons(delta)
		if Input.is_action_just_pressed("flashlight"):
			_toggle_flashlight()
		if Input.is_action_just_pressed("night_vision"):
			_toggle_goggles()
		if not climbing and Input.is_action_just_pressed("throw_flare"):
			_throw_flare()
		if not climbing and Input.is_action_just_pressed("throw_rock"):
			_throw_rock()
		if not climbing and Input.is_action_just_pressed("throw_molotov"):
			_throw_molotov()
		if Input.is_action_just_pressed("quick_heal"):
			_quick_heal()
		if Input.is_action_just_pressed("chalk") and game.world.deep:
			game.world.deep.draw_chalk(self)
		if not climbing:
			_gear_input()
			if Input.is_action_just_pressed("set_trap"):
				game.traps.try_set(self)
		for k in range(10):
			if Input.is_action_just_pressed("slot_%d" % k):
				_number_key(k)
		if Input.is_action_just_pressed("next_weapon"):
			_cycle_weapon(1)
		elif Input.is_action_just_pressed("prev_weapon"):
			_cycle_weapon(-1)
	else:
		ads = false
		draw_t = 0.0
		_fire_buf = 0.0   # a click made just before a menu opened (or you went down) doesn't fire later
		aim_toggled = false
	_interaction(delta, act)
	_butcher_tick()
	_footsteps(delta)
	# network
	sync_t -= delta
	if sync_t <= 0.0 and game.started:
		sync_t = SYNC_RATE
		_state.rpc(ride_local if riding else global_position, yaw, pitch, _flags(), weapon_id)
	status_t -= delta
	if status_t <= 0.0:
		_send_status()


## On the train: walk about the flatcar's deck (no falling off), carried along by the train.
func _ride_move(delta: float, input: Vector2, spd: float) -> void:
	var w := game.world
	if w.flat_car == null:
		return
	var wish := global_basis * Vector3(input.x, 0.0, input.y)
	var local := w.flat_car.global_basis.inverse() * wish
	local.y = 0.0
	if local.length() > 1.0:
		local = local.normalized()
	ride_local += local * minf(spd, GameData.PLAYER_WALK) * delta
	var hw := float(w.flat_info.get("half_w", 1.1))
	var hl := float(w.flat_info.get("half_l", 5.6))
	ride_local.x = clampf(ride_local.x, -hw, hw)
	ride_local.z = clampf(ride_local.z, -hl, hl)
	ride_local.y = float(w.flat_info.get("deck_y", 1.25))
	global_position = w.flat_to_world(ride_local)
	velocity = Vector3.ZERO
	move_vel = Vector3.ZERO
	fall_speed = 0.0


func board_train() -> void:
	var ids: Array = game.players.keys()
	ids.sort()
	var idx := maxi(ids.find(peer_id), 0)
	var hw := float(game.world.flat_info.get("half_w", 1.1))
	var hl := float(game.world.flat_info.get("half_l", 5.6))
	ride_local = Vector3((1.0 if idx % 2 == 0 else -1.0) * hw * 0.5, float(game.world.flat_info.get("deck_y", 1.25)),
		clampf(-hl * 0.6 + float(idx / 2) * 2.0, -hl, hl))
	riding = true
	climbing = false
	_trail.clear()
	_ride_down_t = 0.0
	if downed:
		revive()
	global_position = game.world.flat_to_world(ride_local)


func leave_train() -> void:
	if not riding:
		return
	riding = false
	climbing = false
	_trail.clear()
	# off on the station side, away from the cars, each player in their own spot
	var ids: Array = game.players.keys()
	ids.sort()
	var idx := maxi(ids.find(peer_id), 0)
	var w := game.world
	var s := w.park_s - 30.0 + float(idx % 4) * 2.2
	var at := w.track_at(s) + w.track_side(s) * (4.6 + float(idx / 4) * 1.2)
	global_position = Vector3(at.x, w.terrain.sample(at.x, at.z) + 1.4, at.z)
	velocity = Vector3.ZERO
	if downed:
		revive()


func _survival(delta: float) -> void:
	var exertion := 1.5 if sprinting else 1.0
	if game.survival_on:
		hunger = maxf(0.0, hunger - delta * 100.0 / 1500.0 * exertion)
		thirst = maxf(0.0, thirst - delta * 100.0 / 960.0 * exertion)
	else:
		# Easy and Normal: no hunger or thirst. Food still heals.
		hunger = 100.0
		thirst = 100.0
	if not downed:
		if hunger <= 0.0 or thirst <= 0.0:
			_hurt_self(0.6 * delta)
		elif hunger > 45.0 and thirst > 45.0:
			hp = minf(max_hp, hp + delta * (1.3 if in_building else 0.12))
	if sprinting:
		stamina -= 22.0 * delta
		if stamina <= 0.0:
			stamina = 0.0
			stamina_lock = 1.5
	else:
		stamina = minf(stamina_max, stamina + 16.0 * delta * (0.5 if hunger < 20.0 else 1.0))
	if flashlight_on:
		battery -= delta * 100.0 / 240.0 / (1.0 + 0.25 * Profile.skill_rank("firekeeper")) * (0.5 if Profile.count("headlamp") > 0 else 1.0) / caver_battery()
		if battery <= 0.0:
			battery = 0.0
			flashlight_on = false
			game.hud.message("Flashlight battery is dead. Press F with spare batteries to swap.", Color(1, 0.7, 0.4))
	if goggles_on and is_local and (downed or (_too_bright() and not (thermal and has_helmet()))):
		set_goggles(false)
		if not downed and has_helmet():
			game.hud.message("It's light now: too bright for night vision. Press N for thermal, it works by day too.", Color(0.6, 0.95, 0.55))
		elif not downed:
			game.hud.message("It's light now. You take off the night-vision goggles.", Color(0.6, 0.95, 0.55))
	torch_lit = weapon_id == "torch" and not downed
	if torch_lit:
		Profile.torch_burn -= delta
		torch_burn = Profile.torch_burn
		if torch_burn <= 0.0:
			Profile.remove_weapon("torch")
			game.hud.message("Your torch sputters out.")
			refresh_loadout()
	if burn_t > 0.0:
		burn_t -= delta
		_hurt_self(GameData.BURN_DPS_PLAYER * delta * (1.0 - GameData.armor_reduction(summary) * 0.5))
		_burn_flash -= delta
		if _burn_flash <= 0.0:
			_burn_flash = 0.5
			game.hud.hurt_flash(0.25)
			shake = minf(1.0, shake + 0.1)
		if in_water:
			burn_t = 0.0
			Sfx.play("hiss", -2.0, 0.6)
			game.hud.message("The creek puts the flames out.", Color(0.6, 0.85, 1.0))
	on_fire = burn_t > 0.0
	if downed:
		if riding:
			# nobody blacks out on the last ride: you get back up on the train
			_ride_down_t += delta
			if _ride_down_t > 6.0:
				_ride_down_t = 0.0
				revive()
			return
		if in_scene:
			return   # (it's got you: the seconds your friends have start when it lets go)
		bleed -= delta
		if bleed <= 0.0:
			_black_out()


## Wearing the scope helmet (a friend's copy too).
func has_helmet() -> bool:
	return Profile.count("scope_helmet") > 0 and Profile.helmet_on if is_local else bool(summary.get("helmet", false))


func _too_bright() -> bool:   # (never down the Deep Line: it's always dark there)
	return game.daylight > 0.55 and not World.is_deep(global_position)


## Put the scope helmet on or take it off: its protection, and friends see it on your head.
func wear_helmet(on: bool) -> void:
	Profile.helmet_on = on
	Profile.save_profile()
	Net.update_my_summary()
	refresh_loadout()


## What N does next with the scope helmet, one step a press: on, night vision (not by day), thermal, all off.
func next_lens() -> String:
	if not has_helmet():
		return "helmet on"
	if not goggles_on and not _too_bright():
		return "night vision"
	return "thermal" if not goggles_on or not thermal else "helmet off"


func _toggle_goggles() -> void:
	if Profile.count("scope_helmet") > 0:
		var to := next_lens()
		match to:
			"helmet on":
				wear_helmet(true)
				Sfx.play("click", -6.0, 0.8)
				game.hud.message("HELMET ON: 10%% less damage.   (N again: %s)" % next_lens(), Color(0.85, 0.85, 0.65), 3.0)
			"night vision":
				thermal = false
				set_goggles(true)
				game.hud.message("NIGHT VISION   (N again: thermal)", Color(0.6, 0.95, 0.55), 3.0)
			"thermal":
				thermal = true
				set_goggles(true)
				game.hud.message("THERMAL: what's warm glows. Mind the edges and your own traps: they're cold.   (N again: helmet off)", Color(1.0, 0.66, 0.3), 3.5)
			"helmet off":
				set_goggles(false)
				wear_helmet(false)
				game.hud.message("HELMET OFF   (N: helmet on)", Color(0.8, 0.8, 0.8), 2.5)
		return
	thermal = false
	if Profile.count("goggles") <= 0:
		game.hud.message("You don't have night-vision goggles. Hank sells them for $200.", Color(1, 0.7, 0.4))
		return
	if not goggles_on and _too_bright():
		game.hud.message("It's too bright for night vision. Put them on when it gets dark.", Color(1, 0.7, 0.4))
		return
	set_goggles(not goggles_on)


func set_goggles(on: bool) -> void:
	goggles_on = on
	Sfx.play("click", -6.0, 1.5 if on else 1.2)
	game.refresh_night_vision()


func _toggle_flashlight() -> void:
	if battery <= 1.0:
		if Profile.count("battery") > 0:
			use_item("battery")
			flashlight_on = true
		else:
			if World.is_deep(global_position):
				game.hud.message("No batteries! There are more on the shelf in the lamp room. Lost in the dark? Esc > I'm stuck! takes you back to the lamp.", Color(1, 0.7, 0.4), 8.0)
			else:
				game.hud.message("No batteries left. Mae sells them.", Color(1, 0.7, 0.4))
			Sfx.play("click", -6.0, 0.6)
		return
	flashlight_on = not flashlight_on
	Sfx.play("click", -6.0)


func _flags() -> int:
	var f := 0
	if light_on():
		f |= FLAG_LIGHT
	if crouching:
		f |= FLAG_CROUCH
	if sprinting:
		f |= FLAG_SPRINT
	if ads:
		f |= FLAG_ADS
	if hidden:
		f |= FLAG_HIDDEN
	if in_water:
		f |= FLAG_WATER
	if torch_lit:
		f |= FLAG_TORCH
	if in_building:
		f |= FLAG_INSIDE
	if on_fire:
		f |= FLAG_BURN
	if riding:
		f |= FLAG_RIDE
	if searchlight_on():
		f |= FLAG_SEARCH
	if has_gas_mask() and in_bad_air():
		f |= FLAG_MASK
	return f


# ------------------------------------------------------------ weapons
func _weapons(delta: float) -> void:
	var w: Dictionary = GameData.WEAPONS.get(weapon_id, {})
	if w.is_empty():
		return
	var kind := str(w["kind"])
	# Right click (two fingers on a trackpad) or Q: zoom in, and again to zoom out. Holding is a setting.
	if Input.is_action_just_pressed("aim_toggle") or (Input.is_action_just_pressed("aim") and not Settings.hold_to_aim):
		aim_toggled = not aim_toggled
	if sprinting:
		aim_toggled = false
	var want_aim := aim_toggled or (Settings.hold_to_aim and Input.is_action_pressed("aim"))
	ads = want_aim and (kind == "gun" or kind == "bow") and not sprinting and not reloading
	match kind:
		"gun":
			# Kids click fast: remember a click for a moment, so one made while the pump or bolt is still
			# working (or a shell is going in) fires the instant the gun is ready instead of being lost.
			if Input.is_action_just_pressed("fire"):
				_fire_buf = 0.35
			if reloading:
				reload_t -= delta
				if reload_t <= 0.0:
					_reload_step(w)
				if _fire_buf > 0.0 and bool(w.get("reload_each", false)) and mag > 0:
					reloading = false   # stop loading shells and shoot; loading carries on after the shot
					_reload_more = true
			if not reloading and _fire_buf > 0.0 and fire_cd <= 0.0 and cycle_t <= 0.0:
				_fire_buf = 0.0
				if mag > 0:
					_shoot(w)
				elif reserve > 0:
					_start_reload(w)   # empty: start loading straight away, no wasted click
				else:
					Sfx.play("empty", -4.0)
					fire_cd = 0.25
					game.hud.message("Out of ammo for the %s. Hank sells it." % str(w["name"]), Color(1, 0.7, 0.4), 3.0)
			# empty after a shot, or a shell reload was cut short: carry on loading by itself
			if not reloading and fire_cd <= 0.0 and cycle_t <= 0.0 and _fire_buf <= 0.0 and reserve > 0 \
					and (mag == 0 or (_reload_more and mag < int(w["mag"]))):
				_start_reload(w)
			if Input.is_action_just_pressed("reload") and not reloading and mag < int(w["mag"]) and reserve > 0:
				_start_reload(w)
		"bow":
			reserve = Profile.count("arrows")
			mag = 1 if reserve > 0 else 0
			if Input.is_action_pressed("fire") and reserve > 0 and fire_cd <= 0.0:
				draw_t = minf(draw_t + delta, float(w["draw_time"]) * 1.4)
			elif draw_t > 0.0:
				# a quick click still shoots (a bit weaker) so the bow never feels broken
				_shoot(w, clampf(draw_t / float(w["draw_time"]), 0.55, 1.0))
				if draw_t < 0.4 and not _bow_tip:
					_bow_tip = true
					game.hud.message("Tip: hold the mouse button longer to shoot the bow harder.", Color(0.85, 0.85, 0.8), 5.0)
				draw_t = 0.0
			elif Input.is_action_just_pressed("fire") and reserve <= 0:
				game.hud.message("No arrows. Hank sells them, or craft them at a workbench.")
		"lamp":
			_lamp_input()   # (Cryptid Forest 2's searchlight: click switches it on and off)
		_:
			if Input.is_action_just_pressed("fire") and fire_cd <= 0.0:
				_melee(w)


func _start_reload(w: Dictionary) -> void:
	reloading = true
	_reload_more = false
	ads = false
	if bool(w.get("reload_each", false)):
		reload_t = float(w["reload"])
		Sfx.play("shell", -3.0)
	else:
		reload_t = float(w["reload"])
		Sfx.play(str(w.get("reload_snd", "reload")), -2.0)


func _reload_step(w: Dictionary) -> void:
	var ammo := str(w["ammo"])
	var size := int(w["mag"])
	if bool(w.get("reload_each", false)):
		if mag < size and Profile.take_item(ammo, 1):
			mag += 1
		_update_reserve(w)
		if mag < size and reserve > 0:
			reload_t = float(w["reload"])
			Sfx.play("shell", -3.0, rng.randf_range(0.95, 1.05))
		else:
			reloading = false
			Sfx.play(str(w.get("cycle_snd", "pump")), -3.0)
			cycle_t = 0.3
			cycle_len = 0.3
	else:
		var take := mini(size - mag, Profile.count(ammo))
		if take > 0:
			Profile.take_item(ammo, take)
			mag += take
		_update_reserve(w)
		reloading = false
	Profile.mags[weapon_id] = mag


func _update_reserve(w: Dictionary) -> void:
	reserve = Profile.count(str(w.get("ammo", "")))


func _shoot(w: Dictionary, power: float = 1.0) -> void:
	var kind := str(w["kind"])
	if kind == "gun":
		mag -= 1
		Profile.mags[weapon_id] = mag
	else:
		Profile.take_item("arrows", 1)
		reserve = Profile.count("arrows")
	fire_cd = float(w["rate"])
	if weapon_id == "shotgun":
		cycle_t = 0.6
		get_tree().create_timer(0.28).timeout.connect(func() -> void: Sfx.play("pump", -4.0))
	elif weapon_id == "rifle":
		cycle_t = 1.05
		get_tree().create_timer(0.35).timeout.connect(func() -> void: Sfx.play("bolt", -4.0))
	elif weapon_id == "lever":   # (Cryptid Forest 2) the lever works the next round in quicker than a bolt
		cycle_t = LEVER_CYCLE
		get_tree().create_timer(0.18).timeout.connect(func() -> void: Sfx.play("lever", -4.0))
	cycle_len = maxf(cycle_t, 0.01)
	_ejected = cycle_t <= 0.0
	since_shot = 0.0
	shots_fired += 1
	var marks := Profile.skill_rank("marksman")
	var easy := game.diff_id == "easy"
	var spread := float(w["ads_spread"] if ads else w["hip_spread"])
	if move_vel.length() > 2.0 and not easy:
		spread *= 1.7
	if not is_on_floor() and not riding:
		spread *= 2.0
	spread *= 1.0 - 0.1 * marks
	if easy:
		spread *= 0.5
	var origin := camera.global_position
	var b := camera.global_basis
	var dmg := float(w["damage"]) * (1.0 + 0.12 * marks) * power
	var hits := {}
	var ends: Array = []
	var space := get_world_3d().direct_space_state
	var range_m := float(w["range"]) * (0.5 + 0.5 * power)
	# Easy: a shot that's nearly on a creature goes to it (a few degrees, more up close)
	var fwd := _assist(origin, -b.z, range_m, 3.5, true) if easy else -b.z
	var right := fwd.cross(b.y).normalized()
	var up := right.cross(fwd).normalized()
	var rays := {}   # cid -> [[origin, dir], ...] of what hit it
	var lethal := false
	var any_head := false   # some pellet, the bullet or the arrow went into a head
	for i in range(int(w["pellets"])):
		var dir := (fwd + right * rng.randf_range(-spread, spread) + up * rng.randf_range(-spread, spread)).normalized()
		var to := origin + dir * range_m
		var q := PhysicsRayQueryParameters3D.create(origin, to, GameData.L_WORLD | GameData.L_CREATURE | GameData.L_DOOR)
		q.exclude = [get_rid()]
		q.collide_with_areas = true   # the head hitboxes
		var hit := space.intersect_ray(q)
		var end := to
		if not hit.is_empty():
			end = hit["position"]
			var col: Object = hit["collider"]
			var on_ball := false
			if col is Area3D:
				var owner_c: Object = (col as Area3D).get_meta("creature", null)
				on_ball = owner_c is Creature and col == (owner_c as Creature).head_hit
				col = owner_c
			if col is Creature:
				var c := col as Creature
				var falloff := 1.0
				if weapon_id == "shotgun":
					falloff = clampf(1.3 - origin.distance_to(end) / 25.0, 0.25, 1.0)
				if c.shot_in_head(on_ball, origin, dir, origin.distance_to(end)):
					falloff *= GameData.HEAD_SHOT
					any_head = true
				hits[c.cid] = float(hits.get(c.cid, 0.0)) + dmg * falloff
				if float(hits[c.cid]) >= c.hp:
					lethal = true
				if not rays.has(c.cid):
					rays[c.cid] = []
				if (rays[c.cid] as Array).size() < 4:
					# where the wounds go (Creature._add_wound), in the creature's own frame so every computer
					# puts them on the same part of its own copy
					var inv := c.global_transform.affine_inverse()
					(rays[c.cid] as Array).append([inv * origin, inv.basis * dir])
			else:
				if i < 3:
					GUN_FX.impact(game, end, hit["normal"])
				if kind == "gun":
					GUN_FX.hole(hit["collider"], end, hit["normal"], weapon_id)
		ends.append(end)
	if bool(w.get("bolt", false)) and not ends.is_empty():
		_bolt_lands(origin, ends[0])   # (Cryptid Forest 2's glow bolts stick and glow; before the hit, while it still stands)
	for cid in hits:
		game.request_hit(int(cid), float(hits[cid]), false, -b.z, rays.get(cid, []), bool(w.get("silver", false)),
			"arrows" if kind == "bow" else (str(w["ammo"]) if bool(w.get("bolt", false)) else ""))
	if not hits.is_empty():
		Sfx.play("hit", -9.0, rng.randf_range(1.1, 1.3))
		if any_head:
			Sfx.play("headshot", -7.0)
		game.hud.hit_marker(lethal, any_head)
	var kick := float(w["recoil"]) * (0.6 if ads else 1.0) * (1.0 - 0.15 * marks) * (0.5 if scoped else 1.0)
	pitch = clampf(pitch + kick, -1.45, 1.45)
	yaw += rng.randf_range(-0.35, 0.35) * kick * (0.3 if scoped else 1.0)
	recoil_return += kick * (1.0 if scoped else 0.55)   # the scope settles back on the target
	recoil_vis = 1.0
	var hard := float(w["recoil"]) * (0.7 if ads else 1.0)
	_kick_v += Vector3(hard * 26.0, hard * 46.0 * rng.randf_range(0.85, 1.15), hard * rng.randf_range(-22.0, 26.0))
	shake = minf(1.0, shake + kick * 1.5)
	var muzzle: Vector3 = (vm["muzzle"] as Node3D).global_position
	if kind == "gun" and not bool(w.get("bolt", false)):
		Sfx.play("gun_" + weapon_id, -1.0, rng.randf_range(0.96, 1.04))
		GUN_FX.shot(game, weapon_id, muzzle, -b.z, vm["muzzle"])
	else:
		Sfx.play("crossbow" if bool(w.get("bolt", false)) else "bow", -2.0)
	for i in range(mini(ends.size(), 3)):
		Mats.tracer(game, muzzle, ends[i])
	game.make_noise(global_position, float(w["noise"]))
	_shot_fx.rpc(muzzle, ends, weapon_id)


## Easy mode aim help: if the aim is within `deg` degrees of a creature it can see (a wider cone up
## close, so a squirrel at your feet counts), aim at that creature's middle instead.
## `heads` (shots, not swings): aim that's already in a head stays there, and aim that just misses a
## monster's skull (by up to 15 cm) goes into it, so kids get head shots too.
func _assist(origin: Vector3, fwd: Vector3, range_m: float, deg: float, heads: bool = false) -> Vector3:
	var space := get_world_3d().direct_space_state
	if heads:
		var q0 := PhysicsRayQueryParameters3D.create(origin, origin + fwd * range_m,
			GameData.L_WORLD | GameData.L_CREATURE | GameData.L_DOOR)
		q0.exclude = [get_rid()]
		q0.collide_with_areas = true
		var h0 := space.intersect_ray(q0)
		if not h0.is_empty():
			var col: Object = h0["collider"]
			var on_ball := false
			if col is Area3D:
				var owner_c: Object = (col as Area3D).get_meta("creature", null)
				on_ball = owner_c is Creature and col == (owner_c as Creature).head_hit
				col = owner_c
			if col is Creature and (col as Creature).state != Creature.DEAD \
					and (col as Creature).shot_in_head(on_ball, origin, fwd, origin.distance_to(h0["position"])):
				return fwd
	var best := fwd
	var best_ang := INF
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if not is_instance_valid(c) or c.state == Creature.DEAD:
			continue
		# [point, min cone (radians), half-width (m) that widens the cone up close]
		var pts: Array = [[c.global_position + Vector3.UP * float(c.cfg.get("height", 1.0)) * 0.5, deg_to_rad(deg), 0.45]]
		if heads and c.skull and c.head_hit.collision_layer != 0:
			pts.append([c.head_center(), 0.0, c.skull_mean + 0.15])
		for p: Array in pts:
			var pt: Vector3 = p[0]
			var to := pt - origin
			var d := to.length()
			if d < 0.3 or d > range_m:
				continue
			var ang := fwd.angle_to(to / d)
			if ang > maxf(float(p[1]), atan2(float(p[2]), d)) or ang >= best_ang:
				continue
			var q := PhysicsRayQueryParameters3D.create(origin, pt, GameData.L_WORLD | GameData.L_DOOR)
			q.exclude = [get_rid()]
			if not space.intersect_ray(q).is_empty():
				continue   # behind a tree or a wall
			best_ang = ang
			best = to / d
	return best


func _melee(w: Dictionary) -> void:
	fire_cd = float(w["rate"])
	swing_t = 0.0
	Sfx.play("swing", -4.0, rng.randf_range(0.9, 1.1))
	_melee_fx.rpc()
	var dmg := float(w["damage"]) * (1.0 + 0.12 * Profile.skill_rank("marksman"))
	var is_fire := weapon_id == "torch"
	var reach := float(w["range"]) + 0.4   # from eye height: a squirrel by your feet is ~2 m away
	get_tree().create_timer(0.12).timeout.connect(func() -> void:
		if not is_instance_valid(self) or camera == null:
			return
		var space := get_world_3d().direct_space_state
		var origin := camera.global_position
		var fwd := -camera.global_basis.z
		if game.diff_id == "easy":
			fwd = _assist(origin, fwd, reach, 14.0)
		var basis_f := Basis.looking_at(fwd, Vector3.UP) if absf(fwd.y) < 0.99 else camera.global_basis
		for ang: float in [0.0, -0.2, 0.2]:
			var dir := (basis_f * Vector3(sin(ang), 0.0, -cos(ang))).normalized()
			var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, GameData.L_WORLD | GameData.L_CREATURE)
			q.exclude = [get_rid()]
			q.collide_with_areas = true
			var hit := space.intersect_ray(q)
			var col: Object = null if hit.is_empty() else hit["collider"]
			if col is Area3D:
				col = (col as Area3D).get_meta("creature", null)
			if col is Creature:
				var c: Creature = col
				game.hud.hit_marker(dmg >= c.hp)
				var inv := c.global_transform.affine_inverse()
				game.request_hit(c.cid, dmg, is_fire, dir, [[inv * origin, inv.basis * dir]])
				Sfx.play("hit", -2.0, rng.randf_range(0.9, 1.1))
				shake = minf(1.0, shake + 0.15)
				return
		if weapon_id == "pick":   # (Cryptid Forest 2) the miner's pick sparks and clinks on rock
			_pick_strike(origin, fwd, reach)
	)
	game.make_noise(global_position, float(w["noise"]))


## Simulates a thrown arc against the world so every player sees the same landing spot.
func _throw_path(speed: float, hit_creatures: bool = false) -> PackedVector3Array:
	var p := camera.global_position + (-camera.global_basis.z) * 0.5
	var v := (-camera.global_basis.z) * speed + Vector3(0, 2.5, 0) + velocity * 0.5
	var pts := PackedVector3Array([p])
	var space := get_world_3d().direct_space_state
	for i in range(80):
		var np := p + v * 0.05
		v.y -= 9.8 * 0.05
		var q := PhysicsRayQueryParameters3D.create(p, np, GameData.L_WORLD | GameData.L_DOOR | GameData.L_GLASS
			| (GameData.L_CREATURE if hit_creatures else 0))
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			pts.append(hit["position"] + hit["normal"] * 0.06)
			return pts
		p = np
		pts.append(p)
	return pts


func _throw_flare() -> void:
	if _in_gas():
		game.hud.message("No fire here! GAS! A flare down here could blow up the whole tunnel.", Color(1, 0.55, 0.35))
		return
	if not Profile.take_item("flare", 1):
		game.hud.message("No flares. Mae sells them, or craft them.")
		return
	Sfx.play("swing", -6.0, 0.8)
	game.request_flare(_throw_path(13.0))


func _throw_molotov() -> void:
	if _in_gas():
		game.hud.message("No fire here! GAS! A molotov down here could blow up the whole tunnel.", Color(1, 0.55, 0.35))
		return
	if not Profile.take_item("molotov", 1):
		game.hud.message("No molotovs. Craft them at a workbench: lamp oil + cloth.")
		return
	Sfx.play("ignite", -10.0, 1.6)
	Sfx.play("swing", -4.0, 0.7)
	game.request_molotov(_throw_path(14.0, true))   # the bottle breaks on a monster, not past it


func _throw_rock() -> void:
	if rock_cd > 0.0:
		return
	rock_cd = 1.2
	Sfx.play("swing", -8.0, 1.2)
	game.request_rock(_throw_path(17.0))


# ------------------------------------------------------------ interaction
func _interaction(delta: float, act: bool) -> void:
	scan_t -= delta
	if scan_t <= 0.0:
		scan_t = 0.1
		_scan()
	if target.is_empty() or not act:
		_cancel_hold()
		if downed:
			interact_text = ""
		return
	var key := str(target.get("key", ""))
	if key != _hold_key:
		_cancel_hold()
	if target.has("hold"):
		# Tap E once and the bar fills by itself while you stay close. Walking away cancels it.
		if Input.is_action_pressed("interact"):
			hold_on = true
			_hold_key = key
		if hold_on:
			hold_t += delta
			interact_progress = clampf(hold_t / float(target["hold"]), 0.0, 1.0)
			if hold_t >= float(target["hold"]):
				_cancel_hold()
				_do_interact()
				scan_t = 0.0
	elif Input.is_action_just_pressed("interact"):
		_do_interact()
		scan_t = 0.0


## Skinning an animal with Blood on: it comes apart as the bar fills, and your knife does the work.
var _cutting := 0            # the body you're on
var _chop: Node3D            # the knife in your hand meanwhile (whatever you were holding is put away)
var _chop_t := 1.0


func _butcher_tick() -> void:
	var on := int(target["id"]) if hold_on and str(target.get("kind", "")) == "harvest" else 0
	if on != _cutting:
		if _cutting != 0 and game.creatures.has(_cutting) and not (game.creatures[_cutting] as Creature).harvested:
			game._butchering.rpc(_cutting, 0.0)
		_cutting = on
		if on != 0:
			game._butchering.rpc(on, float(target["hold"]))
	if on == 0 or not Settings.blood or not game.creatures.has(on):
		return
	var b = (game.creatures[on] as Creature).butchering()
	if b:
		if not b.stroke.is_connected(_on_stroke):
			b.stroke.connect(_on_stroke)
		b.to(maxf(interact_progress, 0.0))


func _on_stroke(_k: int) -> void:
	if _cutting != 0:
		_chop_t = 0.35   # (the blade is already coming down as it lands)
		shake = maxf(shake, 0.12)


## The knife, chopping. True while it's in your hand.
func _chop_view(delta: float) -> bool:
	var on := _cutting != 0 and Settings.blood and not in_scene and not downed
	if not on:
		if _chop:
			_chop.queue_free()
			_chop = null
		return false
	if _chop == null:
		_chop = Node3D.new()
		camera.add_child(_chop)
		var v: Node3D = Models.weapon_view("knife")["root"]
		_chop.add_child(v)
		_no_shadows(v)
		_set_layers(v, VIEW_LAYER)
		_chop.position = view_pos("knife", false, 0.0) + Vector3(0.0, -0.25, 0.05)
		_chop_t = 1.0
	_chop_t = minf(_chop_t + delta / 0.24, 1.0)
	var s := sin(_chop_t * PI)
	var saw := sin(Time.get_ticks_msec() * 0.03) * 0.012 * (1.0 - s)
	var pos := view_pos("knife", false, 0.0) + Vector3(-0.11, 0.035 - 0.09 * s, -0.1 - 0.1 * s + saw)
	var rot := view_rot("knife", false) + Vector3(0.1 - 0.62 * s, 0.05, 0.05)
	_chop.position = _chop.position.lerp(pos, 1.0 - exp(-26.0 * delta))
	_chop.rotation = _chop.rotation.lerp(rot, 1.0 - exp(-26.0 * delta))
	return true


func _cancel_hold() -> void:
	hold_on = false
	_hold_key = ""
	hold_t = 0.0
	interact_progress = 0.0


## How long a "press E" action takes. Easy mode is quicker.
func _hold(secs: float) -> float:
	return secs * (0.6 if game.diff_id == "easy" else 1.0)


func _set_target(t: Dictionary, text: String) -> void:
	# The scan clears the target ten times a second, so never reset the progress here:
	# _interaction compares keys and only cancels when you've moved to something else.
	target = t
	interact_text = text


## What E would do here. Someone walking along with you (escort.gd) comes last: they're always at your heels, and must
## never be what E picks over a door, a find or an animal to skin.
func _scan() -> void:
	_heel = ""
	_scan_all()
	if target.is_empty() and interact_text == "" and _heel != "":
		_set_target({"key": "npc" + _heel, "kind": "npc", "id": _heel}, "E  Talk to %s" % Story.NPCS[_heel]["name"])


var _heel := ""


func _scan_all() -> void:
	target = {}
	interact_text = ""
	if downed or not game.started:
		return
	var pos := global_position
	var medic := 1.0 - 0.2 * Profile.skill_rank("medic")
	for id in game.players:
		var p: Player = game.players[id]
		if p != self and p.downed and not p.in_scene and p.global_position.distance_to(pos) < 2.4:
			_set_target({"key": "rev%d" % id, "kind": "revive", "id": id, "hold": _hold(3.0 * medic)}, "Press E  Revive %s" % p.player_name)
			return
	# the person you're looking at wins when several stand close together (the station platform)
	var best_npc := ""
	var best_score := INF
	var look := look_dir()
	for nid in game.world.npcs:
		var n: Npc = game.world.npcs[nid]
		var d := n.global_position.distance_to(pos)
		if n.visible and d < 2.8:
			var to := (n.global_position + Vector3.UP * 1.4 - eye_pos()).normalized()
			if n.escort:
				if look.dot(to) > 0.75:
					_heel = str(nid)
				continue
			var score := d + (1.0 - look.dot(to)) * 4.0
			if score < best_score:
				best_score = score
				best_npc = str(nid)
	# ...but someone standing by a door mustn't keep it shut: looking at the door rather than at them, E opens it
	if best_npc != "":
		var bn: Npc = game.world.npcs[best_npc]
		var to_npc := (bn.global_position + Vector3.UP * 1.4 - eye_pos()).normalized()
		for bd in game.world.buildings:
			var db: Building = bd
			if db.near_door(pos + Vector3.UP, 2.0) and look.dot((db.door_world() - eye_pos()).normalized()) > look.dot(to_npc) + 0.05:
				best_npc = ""
				break
	if best_npc != "":
		_set_target({"key": "npc" + best_npc, "kind": "npc", "id": best_npc}, "E  Talk to %s" % Story.NPCS[best_npc]["name"])
		return
	# the Tailypo come for its tail: hand it back
	if game.flags.has("tailypo_tail"):
		for cid in game.creatures:
			var tc: Creature = game.creatures[cid]
			if tc.type == "tailypo" and tc.tailless and tc.state != Creature.DEAD and tc.global_position.distance_to(pos) < 3.2:
				# held, so a tap meant for the cabin door doesn't hand it over
				_set_target({"key": "typo%d" % cid, "kind": "tailypo", "id": cid, "hold": _hold(0.8)}, "Press E  Give the Tailypo its tail back")
				return
	# of several bodies in reach: the one you're already on, or else the one you're nearest to and looking at
	var body: Creature = null
	var body_k := -INF
	for cid in game.creatures:
		var c: Creature = game.creatures[cid]
		if c.state != Creature.DEAD or c.harvested:
			continue
		var d := c.global_position.distance_to(pos)
		if d >= 2.8:
			continue
		var k := look_dir().dot((c.global_position + Vector3.UP * 0.3 - eye_pos()).normalized()) * 1.5 - d + (9.0 if _hold_key == "c%d" % cid else 0.0) - (2.0 if c._detail == 3 else 0.0)
		if k > body_k:
			body_k = k
			body = c
	if body:
		_set_target({"key": "c%d" % body.cid, "kind": "harvest", "id": body.cid, "hold": _hold(1.5)}, "Press E  Skin and butcher the %s ($%d at Mae's)" % [str(body.cfg["name"]).to_lower(), body.loot_worth()])
		return
	# the water tower's ladder: E at the foot climbs up, E on the deck by the opening climbs down
	if not climbing:
		for lad in game.world.ladders:
			var bot: Vector3 = lad["bottom"]
			if Vector2(pos.x - bot.x, pos.z - bot.z).length() < 1.4 and absf(pos.y - bot.y) < 1.3:
				_set_target({"key": "ladder_up", "kind": "ladder", "ladder": lad, "from": 0.0}, "E  Climb the ladder  (W up, S down)")
				return
			if pos.distance_to(lad["deck"]) < 1.3:
				_set_target({"key": "ladder_down", "kind": "ladder", "ladder": lad, "from": 1.0}, "E  Climb down the ladder")
				return
	# Cryptid Forest 2: the yard lamps, the cave doors, the boat, the gorge, the steam (scripts/game/saga.gd)
	if game.saga:
		var st: Dictionary = game.saga.interact_at(pos)
		if not st.is_empty():
			if st.has("hold"):
				st["hold"] = _hold(float(st["hold"]))
			_set_target(st, str(st["text"]))
			return
	# the Deep Line: the cage lift, and the things in the lamp room and down the line
	if game.world.deep:
		var dt: Dictionary = game.world.deep.interact_at(pos)
		if not dt.is_empty():
			if dt.has("hold"):
				dt["hold"] = _hold(float(dt["hold"])) / _engineer(dt)
			_set_target(dt, str(dt["text"]))
			return
	var inside := game.world.building_at(pos + Vector3.UP * 0.5)
	# by a lit signal fire: rest there like in a cabin bed (sleep, or wait for the dark)
	if inside == null and game.world.by_lit_fire(pos, 3.5):
		var fopts: Array[String] = []
		if game.can_wait_dark():
			fopts.append("wait until dark")
		if game.can_sleep():
			fopts.append("sleep until morning")
		_set_target({"key": "fire", "kind": "rest", "where": "fire"}, "E  Rest by the fire" + (": " + ", or ".join(fopts) if not fopts.is_empty() else ""))
		return
	# standing at the bed: rest wins over the crate beside it
	if inside and inside.has_bed and inside.bed_world().distance_to(pos + Vector3.UP * 0.5) < 2.0:
		var opts: Array[String] = []
		if game.can_wait_dark():
			opts.append("wait until dark")
		if game.can_sleep():
			opts.append("sleep until morning")
		_set_target({"key": "bed", "kind": "rest"}, "E  Rest" + (": " + ", or ".join(opts) if not opts.is_empty() else ""))
		return
	# something you can do wins over "you need X first" (wood and coal share the coal car)
	var lack_text := ""
	for sp in game.story_points():
		var o: Dictionary = sp["o"]
		if (sp["pos"] as Vector3).distance_to(pos) < float(o.get("reach", 3.4)):
			# something inside a building (Wade's knife on the store counter) only from inside: not through the
			# wall, and not instead of "Open the door"
			var sb := game.world.building_at((sp["pos"] as Vector3) + Vector3.UP * 0.3)
			if sb != null and sb != inside:
				continue
			var lack := game.point_lack(o)
			if lack == "":
				_set_target({"key": "sp_" + str(sp["id"]), "kind": "story", "id": sp["id"], "hold": _hold(float(o.get("hold", 0.9))) / _engineer(o)}, str(o["prompt"]))
				return
			if lack_text == "":
				lack_text = lack
	if lack_text != "":
		_set_target({"key": "sp_lack", "kind": "none"}, lack_text)
		return
	# a steel trap you're looking straight down at wins over firewood or a crate close by (not in the middle of
	# holding E on something: a glance down doesn't stop that)
	if _hold_key == "":
		var ts: Dictionary = game.traps.interact_at(pos, eye_pos(), look, true, 0.97)
		if not ts.is_empty():
			_set_target(ts, str(ts["text"]))
			return
	# a door or a trap close by wins over a pile you're looking at less (a junk pile beside the station's door kept E
	# to itself, and the door never opened)
	var other := -1.0
	for bd in game.world.buildings:
		if (bd as Building).near_door(pos + Vector3.UP, 2.0):
			other = maxf(other, look.dot(((bd as Building).door_world() - eye_pos()).normalized()) - 0.05)
	var near_trap: Dictionary = game.traps.interact_at(pos, eye_pos(), look, true)
	if near_trap.has("id"):
		other = maxf(other, look.dot(((game.traps.traps[near_trap["id"]]["pos"] as Vector3) - eye_pos()).normalized()))
	for s in game.world.spots:
		# a crate inside a cabin only counts when you're inside too (not through the wall at the door)
		if s["available"] and (s["pos"] as Vector3).distance_to(pos) < 3.0 \
				and game.world.building_at((s["pos"] as Vector3) + Vector3.UP * 0.5) == inside:
			if _hold_key != "s%d" % s["id"] and other > look.dot(((s["pos"] as Vector3) + Vector3.UP * 0.2 - eye_pos()).normalized()):
				continue   # (once you're holding E on the pile, a glance away doesn't stop it)
			var texts := {"wood": "Press E  Gather firewood", "crate": "Press E  Search the supply crate", "coal": "Press E  Dig coal",
				"scrap": "Press E  Scavenge the junk pile", "journal": "Press E  Search the hikers' camp", "planks": "Press E  Take some planks"}
			_set_target({"key": "s%d" % s["id"], "kind": "spot", "id": s["id"], "hold": _hold(0.9)}, texts.get(s["kind"], "Press E  Search"))
			return
	for i in range(game.world.beacons.size()):
		var b: Dictionary = game.world.beacons[i]
		if not b["lit"] and (b["pos"] as Vector3).distance_to(pos) < 3.6:
			if Profile.count("lamp_oil") > 0 or game.diff_id == "easy":
				var fk := 1.0 - 0.2 * Profile.skill_rank("firekeeper")
				_set_target({"key": "b%d" % i, "kind": "beacon", "id": i, "hold": _hold(2.0 * fk)}, "Press E  Light the signal fire")
			else:
				_set_target({"key": "bx", "kind": "none"}, "A signal fire pile. It needs lamp oil to catch (Mae's).")
			return
	# a steel trap you're looking at (after things with a hold bar, so a glance down doesn't stop one; before
	# the cabin door it guards, so it can still be picked up there)
	var tt: Dictionary = game.traps.interact_at(pos, eye_pos(), look, true)
	if not tt.is_empty():
		_set_target(tt, str(tt["text"]))
		return
	if weapon_id == "torch":
		var fuel := game.fire.fuel_near(pos, 1.6)
		if fuel >= 0:
			_set_target({"key": "burn%d" % fuel, "kind": "ignite", "id": fuel, "hold": _hold(0.5)}, "Press E  Set the brush alight")
			return
	if inside and inside.has_workbench and inside.workbench_world().distance_to(pos + Vector3.UP) < 2.2:
		_set_target({"key": "wb", "kind": "workbench"}, "E  Use the workbench")
		return
	for bd in game.world.buildings:
		var bl: Building = bd
		if bl.near_door(pos + Vector3.UP, 2.0):
			_set_target({"key": "d%d" % bl.bid, "kind": "door", "id": bl.bid}, "E  %s the door" % ("Close" if bl.door_open else "Open"))
			return
	# a steel trap right at your feet, even if you aren't looking at it
	var tf: Dictionary = game.traps.interact_at(pos, eye_pos(), look, false)
	if not tf.is_empty():
		_set_target(tf, str(tf["text"]))
		return
	if game.survival_on and game.world.near_water(pos):
		_set_target({"key": "water", "kind": "drink", "hold": _hold(0.6)}, "Press E  Drink from the creek")


func _do_interact() -> void:
	match str(target.get("kind", "")):
		"revive": game.request_revive(int(target["id"]))
		"npc":
			game.hud.open_dialogue(str(target["id"]))
			game.on_talk(str(target["id"]))
		"harvest": game.request_harvest(int(target["id"]))
		"spot": game.request_spot(int(target["id"]))
		"story": game.use_point(str(target["id"]))
		"tailypo": game.request_give_tail(int(target["id"]))
		"trap": game.traps.request_take(int(target["id"]))
		"deep": game.world.deep.use(str(target["what"]))
		"saga": game.saga.use(str(target["what"]))
		"beacon":
			if game.diff_id == "easy" or Profile.take_item("lamp_oil", 1):
				game.request_beacon(int(target["id"]))
		"workbench": game.hud.open_workbench()
		"rest": game.hud.open_rest(str(target.get("where", "bed")))
		"ladder": _start_climb(target["ladder"], float(target["from"]))
		"ignite":
			game.request_ignite(game.fire.cells[int(target["id"])]["pos"])
		"door": game.request_door(int(target["id"]))
		"drink":
			thirst = minf(100.0, thirst + 30.0)
			Sfx.play("drink")
			_send_status()


# ------------------------------------------------------------ damage & status
## Called by the host when you're standing in flames (or a burning bear swiped you).
func ignite(secs: float) -> void:
	if downed or not is_local:
		return
	if burn_t <= 0.0:
		Sfx.play("ignite", -2.0, 1.3)
		Sfx.play("hurt", 0.0, 1.2)
		game.hud.message("You're on fire! Get to the creek or wait it out.", Color(1.0, 0.45, 0.2), 4.0)
	burn_t = maxf(burn_t, secs)


func _update_burn_fx(parent: Node3D, at: Vector3, size: float) -> void:
	var want := on_fire and not downed
	if want and _burn_fx == null:
		_burn_fx = Mats.fire(parent, size, true)
		_burn_fx.position = at
	elif not want and _burn_fx:
		_burn_fx.queue_free()
		_burn_fx = null
	if _burn_fx:
		Mats.flicker(_burn_fx, Time.get_ticks_msec() * 0.001)


func take_damage(amount: float, from_pos: Vector3, knockback: float, by: int = 0) -> void:
	if downed or not is_local:
		return
	var dmg := amount * (1.0 - GameData.armor_reduction(summary))
	last_hurt = "hit for %.0f from %.0f m" % [dmg, from_pos.distance_to(global_position)]
	hp -= dmg
	shake = minf(1.0, shake + 0.35 + dmg / 60.0)
	game.hud.hurt_flash(clampf(dmg / 35.0, 0.2, 1.0))
	Mats.gore(game, global_position + Vector3.UP, (global_position - from_pos).normalized(), clampf(dmg / 30.0, 0.6, 1.5))
	Sfx.play("hurt", -2.0, rng.randf_range(0.9, 1.1))
	var away := global_position - from_pos
	away.y = 0.0
	if knockback > 0.0 and away.length() > 0.01:
		knock = away.normalized() * knockback
		velocity.y = 3.0
	if hp <= 0.0:
		_go_down()
		if by != 0 and not riding and not (game.world.deep and game.world.deep.aboard()):   # (not on the moving train or boat)
			var c: Creature = game.creatures.get(by)
			killer = str(c.cfg.get("name", "")) if c else ""
			if Settings.blood:
				game.request_finisher(by, global_position)
			elif not _friend_up():   # Blood off: no kill scene. Nobody can help, so you're back in town in a moment
				bleed = minf(bleed, 1.2)
	_send_status()


## Is anyone else still on their feet?
func _friend_up() -> bool:
	for id in game.players:
		if id != peer_id and not (game.players[id] as Player).downed:
			return true
	return false


var in_scene := false   # a monster is finishing you off (death_scene.gd): the camera is out of your hands
var killer := ""        # its name, for the words when you wake up


## The scene is over: with nobody left to help you, you wake up in town at once.
func scene_over(full: bool) -> void:
	if downed and full:
		_black_out()


var last_hurt := ""   # what hurt you last (the test robot prints it when it goes down)


func _hurt_self(amount: float) -> void:
	if downed:
		return
	last_hurt = "self %.1f (fall/hunger/fire)" % amount
	hp -= amount
	if hp <= 0.0:
		_go_down()


func _go_down() -> void:
	hp = 0.0
	downed = true
	killer = ""
	bleed = float(game.diff["bleed"])
	if game.players.size() <= 1:
		bleed = minf(bleed, 10.0)   # nobody is coming to revive you: don't make a kid wait
	ads = false
	reloading = false
	if game.hud.is_ui_open():
		game.hud.close_all()
	if riding:
		game.hud.message("You're down! Hold on, you'll get back up in a few seconds.", Color(1, 0.35, 0.3), 5.0)
	elif game.players.size() > 1:
		game.hud.message("You're down! A friend can revive you: they walk up to you and press E.", Color(1, 0.35, 0.3), 6.0)
	else:
		game.hud.message("You're down! You'll wake up back in town.", Color(1, 0.35, 0.3), 6.0)
	_send_status()
	# _status is call_remote, so the host never runs it for its own player: announce the host here.
	if multiplayer.is_server() and game.players.size() > 1:
		game.announce("%s is down! Revive them!" % player_name, Color(1, 0.4, 0.35))


func revive() -> void:
	if not downed:
		return
	downed = false
	hp = max_hp * 0.35
	game.hud.message("Back on your feet.", Color(0.6, 1.0, 0.6))
	_send_status()


func _black_out() -> void:
	var lost := int(Profile.money * float(game.diff["blackout_loss"]))
	Profile.money -= lost
	downed = false
	hp = max_hp * 0.5
	hunger = maxf(hunger, 40.0)
	thirst = maxf(thirst, 40.0)
	var deep := World.is_deep(global_position) and game.world.locations.has("deep_lamp")
	if deep:   # down the Deep Line: back in the lamp room (town is a long way up, and the preview would be over)
		var wake: Vector3 = game.world.locations["deep_lamp"]
		if game.saga and game.world.map == "cinder":
			wake = game.saga.cave_door(global_position, true)   # (the way out of the part of the cave you're in)
		global_position = wake + Vector3(rng.randf_range(-1, 1), 0.5, rng.randf_range(-1, 1))
	else:
		global_position = game.world.town_spawn + Vector3(rng.randf_range(-2, 2), 0.5, rng.randf_range(-2, 2))
	velocity = Vector3.ZERO
	climbing = false
	_trail.clear()
	var got := killer != ""
	game.hud.big_title(("Torn apart" if Settings.blood else "It got you") if got else "You blacked out", ((killer + ".  ") if got else "") + ("Something dragged you back to the lamp room." if deep else "Somebody dragged you back to %s." % ("the station yard" if game.world.map == "cinder" else "Hollow Creek")) + (" You lost $%d." % lost if lost > 0 else ""))
	Profile.save_profile()
	_send_status()


## The pause menu's "I'm stuck" button: moves you a few steps to somewhere you can walk from, so a kid
## wedged into a corner is never trapped. Indoors it keeps you inside (the monsters wait by the walls);
## outdoors it picks open, dry ground, flat and in plain view first. Returns where you went: "inside",
## "near", "back" (where you were walking a little while ago), "town", or "" if it can't help now.
func unstick() -> String:
	if downed or riding or not is_local:
		return ""
	var w = game.world
	var here := global_position
	var to := Vector3.INF
	var where := "near"
	if World.is_deep(here) and w.deep:
		# down in the Deep Line: back to the lamp room by the cage lift (lit, safe, and the way up)
		where = "deep"
		to = (w.locations["deep_lamp"] as Vector3) + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		if game.saga and w.map == "cinder":
			to = game.saga.cave_door(global_position, true) + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	var home: Building = w.building_at(here + Vector3.UP * 0.5)
	if home:
		where = "inside"
		var best := INF
		var x := -home.w * 0.5 + 0.6
		while x <= home.w * 0.5 - 0.6:
			var z := -home.d * 0.5 + 0.6
			while z <= home.d * 0.5 - 0.6:
				var p := _floor_at(home.to_global(Vector3(x, 0.0, z)), 1.6)
				var dd := Vector2(p.x - here.x, p.z - here.z).length()
				# on the floor itself (not up on the bed or the workbench), with room, and a way to walk off
				if p != Vector3.INF and home.to_local(p).y < 0.3 and dd >= 0.8 and dd < best and _room_at(p) and _ways_out(p) >= 2:
					best = dd
					to = p
				z += 0.5
			x += 0.5
		if to == Vector3.INF:
			var dl := home.door_center_local
			to = _floor_at(home.to_global(Vector3(dl.x, 0.0, dl.z - signf(dl.z) * 0.9)), 1.6)
	if to == Vector3.INF:
		where = "near"
		# 1: flat ground you can see from here; 2: steeper ground you can see; 3: anywhere close
		for pass_i in range(3):
			to = _open_ground_near(here, 0.6 if pass_i == 0 else 1.1, pass_i < 2)
			if to != Vector3.INF:
				break
	if to == Vector3.INF:
		where = "back"
		for p: Vector3 in _trail:
			if Vector2(p.x - here.x, p.z - here.z).length() >= 3.0 and w.building_at(p + Vector3.UP * 0.5) == null \
					and _room_at(p) and _ways_out(p) >= 2:
				to = p
				break
	if to == Vector3.INF:
		where = "town"
		to = w.town_spawn
	climbing = false   # off the ladder too, or the next frame would put you straight back on it
	print("STUCK button at %s, chapter %d, day %d -> %s %s" % [str(here.snapped(Vector3.ONE * 0.01)), game.chapter, game.day, where, str(to.snapped(Vector3.ONE * 0.01))])
	global_position = to + Vector3(0, 0.3, 0)
	velocity = Vector3.ZERO
	move_vel = Vector3.ZERO
	knock = Vector3.ZERO
	fall_speed = 0.0
	air_top_y = global_position.y
	net_pos = global_position
	_trail.clear()
	return where


## Open, dry ground within 25 m of `here` that isn't steeper than `rise` m per 1.5 m, with room to stand,
## nothing on it, a way to walk off, and (if `in_view`) a clear line from here. Nearest first.
func _open_ground_near(here: Vector3, rise: float, in_view: bool) -> Vector3:
	var w = game.world
	var space := get_world_3d().direct_space_state
	var rings := [3.0, 4.5, 6.0, 8.0, 10.0, 13.0, 16.0, 20.0, 25.0]
	for i in range(rings.size()):
		var r: float = rings[i]
		for k in range(16):
			var a := (float(k) + 0.5 * float(i % 2)) * TAU / 16.0   # every other ring turned half a step
			var p := here + Vector3(cos(a), 0.0, sin(a)) * r
			var g: float = w.terrain.sample(p.x, p.z)
			p.y = g
			if g < Terrain.WATER + 0.3 or w.building_at(p + Vector3.UP * 0.5) != null:
				continue
			var flat := true
			for d: Vector2 in [Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
				if absf(w.terrain.sample(p.x + d.x, p.z + d.y) - g) > rise:
					flat = false
					break
			if not flat or not _room_at(p):
				continue
			# nothing (a train car, a rock, a roof) standing on that patch of ground
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p + Vector3.DOWN, collision_mask)
			ray.exclude = [get_rid()]
			var hit := space.intersect_ray(ray)
			if not hit.is_empty() and float(hit["position"].y) > g + 0.3:
				continue
			if in_view:
				var look := PhysicsRayQueryParameters3D.create(here + Vector3.UP * 1.0, p + Vector3.UP * 1.0, collision_mask)
				look.exclude = [get_rid()]
				if not space.intersect_ray(look).is_empty():
					continue   # not through the train, a wall or a hill
			if _ways_out(p) < 2:
				continue
			return p
	return Vector3.INF


## The floor under p (searching from `up` metres above it down to 1 m below), or INF.
func _floor_at(p: Vector3, up: float) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * up, p + Vector3.DOWN, collision_mask)
	ray.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return Vector3.INF if hit.is_empty() else hit["position"]


## Is there room for you to stand on the floor at p (a little wider than you)?
func _room_at(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.8
	q.shape = cap
	q.collision_mask = collision_mask
	q.exclude = [get_rid()]
	q.transform = Transform3D(Basis(), p + Vector3(0, 1.2, 0))
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## How many of eight directions you could walk 1.5 m in from p without bumping into anything.
func _ways_out(p: Vector3) -> int:
	var n := 0
	for k in range(8):
		var a := k * TAU / 8.0
		if not test_move(Transform3D(global_basis, p + Vector3(0, 0.4, 0)), Vector3(cos(a), 0.0, sin(a)) * 1.5):
			n += 1
	return n


func _start_climb(lad: Dictionary, from: float) -> void:
	climbing = true
	_ladder = lad
	_climb_t = from
	ads = false
	aim_toggled = false
	knock = Vector3.ZERO
	_climb_step(0.0, Vector2.ZERO, false)


## On the ladder: W climbs, S goes down, Space lets go. Off the top you step onto the deck, off the
## bottom onto the ground. The body stays a hand's width out from the rungs.
func _climb_step(delta: float, input: Vector2, act: bool) -> void:
	var bot: Vector3 = _ladder["bottom"]
	var top: Vector3 = _ladder["top"]
	var out: Vector3 = _ladder["out"]
	var length := maxf(bot.distance_to(top), 0.1)
	_climb_t = clampf(_climb_t - input.y * climb_speed() * delta / length, 0.0, 1.0)
	velocity = Vector3.ZERO
	move_vel = Vector3.ZERO
	knock = Vector3.ZERO   # a swipe taken on the ladder mustn't shove you off the deck when you step onto it
	fall_speed = 0.0
	global_position = bot.lerp(top, _climb_t) + out * 0.45
	air_top_y = global_position.y
	if _climb_t >= 1.0 and input.y < -0.1:
		climbing = false
		global_position = _ladder["deck"] + Vector3(0, 0.05, 0)
		air_top_y = global_position.y
		yaw = atan2(out.x, out.z)   # facing the tank, not the drop
	elif _climb_t <= 0.0 and input.y > 0.1:
		climbing = false
		global_position = bot + out * 0.9 + Vector3(0, 0.05, 0)
		air_top_y = global_position.y
	elif act and Input.is_action_just_pressed("jump"):
		climbing = false   # let go (a long drop hurts, like any fall)
		knock = out * 2.0


func _send_status() -> void:
	status_t = 1.0
	if game.started:
		_status.rpc(hp, max_hp, downed, bleed)


@rpc("authority", "call_remote", "reliable")
func _status(h: float, mh: float, d: bool, b: float) -> void:
	var was_down := downed
	hp = h
	max_hp = mh
	downed = d
	bleed = b
	if d and not was_down and multiplayer.is_server():
		game.announce("%s is down! Revive them!" % player_name, Color(1, 0.4, 0.35))


@rpc("authority", "call_remote", "unreliable_ordered")
func _state(pos: Vector3, y: float, p: float, flags: int, wid: String) -> void:
	net_pos = pos
	net_yaw = y
	net_pitch = p
	flashlight_on = flags & FLAG_LIGHT != 0
	crouching = flags & FLAG_CROUCH != 0
	sprinting = flags & FLAG_SPRINT != 0
	ads = flags & FLAG_ADS != 0
	hidden = flags & FLAG_HIDDEN != 0
	in_water = flags & FLAG_WATER != 0
	torch_lit = flags & FLAG_TORCH != 0
	in_building = flags & FLAG_INSIDE != 0
	on_fire = flags & FLAG_BURN != 0
	net_ride = flags & FLAG_RIDE != 0
	search_lit = flags & FLAG_SEARCH != 0
	mask_on = flags & FLAG_MASK != 0
	if wid != net_weapon:
		net_weapon = wid
		_set_held(wid)


@rpc("authority", "call_remote", "unreliable")
func _shot_fx(muzzle: Vector3, ends: Array, wid: String) -> void:
	if wid == "bow" or wid == "crossbow":
		Sfx.play_at(wid, muzzle, -2.0, 1.0, 30.0)
	else:
		Sfx.play_at("gun_" + wid, muzzle, 2.0, rng.randf_range(0.96, 1.04), 300.0)
		var aim: Vector3 = ((ends[0] as Vector3) - muzzle) if not ends.is_empty() else -global_basis.z
		GUN_FX.shot(game, wid, muzzle, aim.normalized() if aim.length() > 0.05 else -global_basis.z)
	for i in range(mini(ends.size(), 12)):   # (a shotgun has nine pellets)
		if not ends[i] is Vector3:
			continue
		if i < 3:
			Mats.tracer(game, muzzle, ends[i])
		if wid != "bow" and wid != "crossbow":
			GUN_FX.friend_hit(game, muzzle, ends[i], wid, i < 3)


@rpc("authority", "call_remote", "unreliable")
func _melee_fx() -> void:
	swing_t = 0.0
	Sfx.play_at("swing", global_position + Vector3.UP, -4.0, 1.0, 20.0)


## Where a friend's weapon sits: long guns against the shoulder, the rest out in front.
static func held_at(wid: String) -> Vector3:
	return Vector3(0.17, 1.41, -0.14) if wid in ["shotgun", "rifle", "lever", "crossbow", "spear"] else Vector3(0.2, 1.33, -0.36)


func _set_held(wid: String) -> void:
	Models.human_unhold(rig)
	if held:
		held.queue_free()
		held = null
	if wid == "":
		return
	var v := Models.weapon_view(wid, true, false)
	held = v["root"]
	body_root.add_child(held)
	held.position = held_at(wid)
	held.scale = Vector3.ONE * 1.1


# ------------------------------------------------------------ puppets
func _remote_physics(delta: float) -> void:
	var k := 1.0 - exp(-14.0 * delta)
	var target := net_pos
	if net_ride and game.world.flat_car:
		target = game.world.flat_to_world(net_pos)   # they're on the moving train: follow it exactly
	if global_position.distance_to(target) > 6.0 or net_ride:
		global_position = target if not net_ride else global_position.lerp(target, 0.6)
	else:
		global_position = global_position.lerp(target, k)
	yaw = lerp_angle(yaw, net_yaw, k)
	rotation.y = yaw
	pitch = lerpf(pitch, net_pitch, k)
	head.rotation.x = pitch
	var flat := global_position - _prev_pos
	flat.y = 0.0
	_speed = lerpf(_speed, flat.length() / maxf(delta, 0.001), 0.2)
	_prev_pos = global_position
	flashlight.visible = flashlight_on
	_gear_remote()
	_update_burn_fx(body_root, Vector3(0, 1.0, 0), 1.0)
	head.position.y = lerpf(head.position.y, (CROUCH_EYE if crouching else EYE_H) if not downed else DOWNED_EYE, k)
	_anim_phase += _speed * delta * 2.4
	if downed:
		body_root.rotation.x = lerpf(body_root.rotation.x, PI * 0.5, k)
		body_root.position.y = 0.25
	else:
		body_root.rotation.x = lerpf(body_root.rotation.x, 0.0, k)
		body_root.position.y = 0.0
		Models.animate_human(rig, _anim_phase, _speed, 1.0 if crouching else 0.0, Time.get_ticks_msec() * 0.001)
		var sw := 0.0
		if swing_t < 1.0:
			swing_t += delta / 0.3
			sw = -1.1 * sin(PI * minf(swing_t, 1.0))
		if held:
			held.rotation.x = pitch * 0.8 + sw
			Models.human_hold(rig, held)
	if name_tag:
		name_tag.text = ("DOWN  " if downed else "") + player_name
		name_tag.modulate = Color(1, 0.3, 0.3) if downed else color
	_footsteps(delta)


func _footsteps(delta: float) -> void:
	var spd := _speed if not is_local else Vector2(velocity.x, velocity.z).length()
	if spd < 0.5 or downed:
		return
	if is_local and not is_on_floor():
		return
	step_acc += spd * delta
	var stride := 2.6 if spd > 5.0 else 1.9
	if step_acc >= stride:
		step_acc = 0.0
		var vol := -14.0 if crouching else (-6.0 if spd > 5.0 else -10.0)
		var pitch_s := rng.randf_range(0.85, 1.15) * (0.6 if in_water else 1.0)
		var ground := _step_sound()
		if is_local:
			Sfx.play(ground, vol, pitch_s)
		else:
			Sfx.play_at(ground, global_position, vol + 6.0, pitch_s, 25.0)


## What's underfoot: boards, rock, mud, the town's gravel or grass.
func _step_sound() -> String:
	if in_water:
		return "step_mud"
	if World.is_deep(global_position):
		return "step_stone"
	if in_building:
		return "step_wood"
	if game.world.in_town(global_position):
		return "step_gravel"
	return "step_mud" if game.weather and game.weather.rain > 0.5 else "step_grass"


# ------------------------------------------------------------ first-person view
func _local_view(delta: float) -> void:
	if recoil_return > 0.0:
		var r := minf(recoil_return, delta * 0.6)
		pitch -= r
		recoil_return -= r
	head.rotation.x = pitch
	var eye := EYE_H
	if downed:
		eye = DOWNED_EYE
	elif crouching:
		eye = CROUCH_EYE
	cur_eye = lerpf(cur_eye, eye, 1.0 - exp(-10.0 * delta))
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hspeed > 0.5:
		bob_t += delta * hspeed * 1.6
	var bob_amt := 0.0 if ads else clampf(hspeed / 6.0, 0.0, 1.0)
	head.position.y = cur_eye + sin(bob_t * 2.0) * 0.035 * bob_amt
	head.position.x = cos(bob_t) * 0.025 * bob_amt
	var w: Dictionary = GameData.WEAPONS.get(weapon_id, {})
	var fov := 75.0
	if ads:
		fov = float(w.get("ads_fov", 60.0))
	elif sprinting:
		fov = 81.0
	camera.fov = lerpf(camera.fov, fov, 1.0 - exp(-12.0 * delta))
	# The rifle's scope: once zoomed in, the HUD draws the scope and the gun model hides (its eyepiece
	# would otherwise sit right on the camera and fill the screen with dark metal).
	scoped = ads and bool(w.get("scope", false)) and camera.fov < 40.0
	shake = maxf(0.0, shake - delta * 1.8)
	camera.h_offset = rng.randf_range(-1.0, 1.0) * shake * 0.04
	camera.v_offset = rng.randf_range(-1.0, 1.0) * shake * 0.04
	if downed:
		camera.rotation.z = lerpf(camera.rotation.z, 0.35, delta * 2.0)
	else:
		camera.rotation.z = lerpf(camera.rotation.z, 0.0, delta * 6.0)
	hex_t = maxf(hex_t - delta, 0.0)
	# flashlight flicker when the battery is low
	_update_burn_fx(camera, Vector3(0.0, -0.75, -0.6), 0.7)
	flashlight.visible = flashlight_on and not in_scene
	if flashlight_on:
		var e := _light_energy()
		if hex_t > 0.0:
			e *= 0.05 if fmod(hex_t, 0.27) < 0.14 else 0.55
		elif battery < 20.0:
			flicker_t -= delta
			if flicker_t <= 0.0:
				flicker_t = rng.randf_range(0.05, 0.6)
			e *= 0.35 if flicker_t < 0.08 else (0.5 + battery / 40.0)
		flashlight.light_energy = e
	_viewmodel(delta, w, hspeed)


## Where the weapon sits in front of you, and how it's turned (gun_test.gd uses these too).
static func view_pos(id: String, aim: bool, sight_y: float) -> Vector3:
	var kind := str((GameData.WEAPONS.get(id, {}) as Dictionary).get("kind", "melee"))
	if aim:
		return Vector3(0.0, -sight_y, -0.2 if id in LONG_GUNS else (-0.42 if id in ["revolver", "derringer"] else (-0.52 if id == "bow" else -0.3)))
	match kind:
		"gun": return Vector3(0.13, -0.125, -0.37) if id in ["revolver", "derringer"] else Vector3(0.15, -0.155, -0.34)
		"bow": return Vector3(0.05, -0.08, -0.5)
		"torch": return Vector3(0.27, -0.26, -0.55)
		"lamp": return Vector3(0.2, -0.22, -0.44)
	return Vector3(0.2, -0.2, -0.4) if id in ["knife", "spear"] else Vector3(0.24, -0.2, -0.52)


static func view_rot(id: String, aim: bool) -> Vector3:
	if aim:
		return Vector3.ZERO
	match id:
		"bow": return Vector3(0.0, 0.07, -0.32)
		"knife": return Vector3(0.18, 0.32, -0.25)
		"hatchet", "pick": return Vector3(-0.42, 0.28, 0.1)
		"torch": return Vector3(-0.1, 0.0, 0.1)
		"spear": return Vector3(0.04, 0.1, 0.0)
		"revolver", "derringer", "shotgun", "rifle", "lever", "crossbow": return Vector3(0.015, 0.05, 0.0)
	return Vector3.ZERO


func _viewmodel(delta: float, w: Dictionary, hspeed: float) -> void:
	if vm.is_empty():
		return
	var kind := str(w.get("kind", "melee"))
	var pos := view_pos(weapon_id, ads, float(vm["sight_y"]))
	var rot := view_rot(weapon_id, ads)
	if sprinting:
		pos += Vector3(-0.05, -0.06, 0.06)
		rot += Vector3(-0.4, 0.6, 0.2)
	if reloading and not GUNS.has(weapon_id):
		pos += Vector3(0.0, -0.12, 0.05)
		rot += Vector3(-0.6, 0.2, 0.3)
	if downed:
		pos += Vector3(0.0, -0.4, 0.0)
	if swing_t < 1.0:
		swing_t += delta / 0.3
		var s := sin(clampf(swing_t, 0.0, 1.0) * PI)
		if weapon_id in ["knife", "spear"]:   # a thrust
			rot += Vector3(-0.15 * s, 0.25 * s, -0.4 * s)
			pos += Vector3(-0.13 * s, 0.05 * s, -0.3 * s)
		else:   # up over the shoulder, then down hard
			var up := sin(clampf(swing_t / 0.35, 0.0, 1.0) * PI) if swing_t < 0.35 else 0.0
			rot += Vector3(0.5 * up - 1.35 * s, 0.7 * s, -0.5 * s)
			pos += Vector3(-0.18 * s, 0.1 * up + 0.04 * s, -0.16 * s)
	recoil_vis = lerpf(recoil_vis, 0.0, 1.0 - exp(-11.0 * delta))
	since_shot += delta
	# the gun's own kick: a stiff spring, so it jumps back and up, twists and settles
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 0.008)
		_kick_v += (-_kick * 260.0 - _kick_v * 21.0) * h
		_kick += _kick_v * h
		left -= h
	sway = sway.lerp(look_delta * -0.0007, 1.0 - exp(-10.0 * delta))
	look_delta = Vector2.ZERO
	var bob := 0.0 if ads else clampf(hspeed / 6.0, 0.0, 1.0)
	pos += Vector3(sway.x + cos(bob_t) * 0.012 * bob, -sway.y + absf(sin(bob_t)) * 0.012 * bob, 0.0)
	rot += Vector3(-sway.y * 1.6, sway.x * 1.6, sway.x * 2.2 + cos(bob_t) * 0.02 * bob)   # it lags behind when you turn
	# breathing
	_idle_t += delta
	var still := 0.15 if ads else 1.0
	pos.y += sin(_idle_t * 1.5) * 0.0022 * still
	rot.x += sin(_idle_t * 1.5 + 0.7) * 0.004 * still
	rot.z += sin(_idle_t * 0.8) * 0.005 * still
	vm_root.position = vm_root.position.lerp(pos, 1.0 - exp(-16.0 * delta))
	vm_root.rotation = vm_root.rotation.lerp(rot, 1.0 - exp(-14.0 * delta))
	var chopping := _chop_view(delta)
	vm_root.visible = not scoped and not in_scene and not chopping
	var root: Node3D = vm["root"]
	var lean := [Vector3.ZERO, Vector3.ZERO]
	if GUNS.has(weapon_id):
		var cyc := clampf(1.0 - cycle_t / cycle_len, 0.0, 1.0) if cycle_t > 0.0 else -1.0
		var rl := maxf(float(w.get("reload", 1.0)), 0.01)
		var rel := clampf(1.0 - reload_t / rl, 0.0, 1.0) if reloading else -1.0
		lean = GUNS.animate(weapon_id, vm, {"cyc": cyc, "rel": rel, "since": since_shot, "shots": shots_fired, "mag": mag,
			"draw": clampf(draw_t / float(w.get("draw_time", 1.0)), 0.0, 1.0)})
		_empties(cyc, rel)
	# with a long gun up at your eye, your trigger hand is below where you're looking
	if not vm.has("hand_r"):
		vm["hand_r"] = root.find_child("HandR", true, false)
	if vm["hand_r"]:
		(vm["hand_r"] as Node3D).visible = not (ads and not reloading and weapon_id in LONG_GUNS and absf(vm_root.position.x) < 0.035)
	root.position = lean[0] + Vector3(_kick.z * 0.02, _kick.y * 0.02, _kick.x * 0.55)
	root.rotation = lean[1] + Vector3(_kick.y, _kick.z * 0.35, _kick.z)
	if _view_fill:
		var lit := 0.55 if flashlight.visible else (0.4 if searchlight and searchlight.visible else 0.0)
		_view_fill.light_energy = lerpf(_view_fill.light_energy, 0.06 + lit * _light_energy() / 4.5, 1.0 - exp(-12.0 * delta))
	if weapon_id == "torch" and vm["root"].has_meta("fire"):
		Mats.flicker(vm["root"].get_meta("fire"), Time.get_ticks_msec() * 0.001, clampf(torch_burn / 30.0, 0.4, 1.0))


## Throws out the empty case when the pump, bolt or lever is all the way back, and the revolver's six (the
## derringer's two) when you tip them out.
func _empties(cyc: float, rel: float) -> void:
	if reloading and weapon_id in ["revolver", "derringer"]:
		if rel < 0.2:
			_ejected = false
		elif rel >= 0.3 and not _ejected:
			_ejected = true
			_eject(6 if weapon_id == "revolver" else 2)
	elif cyc >= 0.52 and not _ejected:
		_ejected = true
		_eject(1)


func _eject(n: int) -> void:
	if not game:
		return
	var b := camera.global_basis
	GUN_FX.eject(game, weapon_id, (vm["root"] as Node3D).to_global(vm.get("eject", Vector3.ZERO)), b.x, b.y, Vector3(velocity.x, 0, velocity.z), n)


## The witch laughed: the flashlight flickers and nearly dies for `secs`.
func hex(secs: float) -> void:
	hex_t = maxf(hex_t, secs)


# ------------------------------------------------------------ Cryptid Forest 2's gear
# The gas mask, the miner's pick, glow sticks, the crossbow's glow bolts, the lever-action, cold-iron spikes, the
# searchlight, and the Caver and Engineer skills. What everyone sees goes through game.gear (gear.gd).
const GEAR_MODELS := preload("res://scripts/game/gear_models.gd")
const FLASH_REACH := 24.0      # a flashlight in a creature's eyes counts this far (Game.light_on)
const FLASH_COS := 0.92        # and this close to the middle of the beam
const SEARCH_REACH := 70.0     # the searchlight: much further...
const SEARCH_COS := 0.9877     # ...and much narrower (9 degrees)
const SEARCH_SECS := 60.0      # a full battery lasts this long in the searchlight (the flashlight: 240 s)
const LEVER_CYCLE := 0.38      # the lever-action between shots (the bolt-action: 1.05 s)

var search_lit := false        # the searchlight is switched on (and you're holding it)
var mask_on := false           # a friend's puppet: wearing their gas mask
var searchlight: SpotLight3D
var _mask_node: Node3D
var _helmet_shown := false
var _gear_cd := 0.0
var _search_told := false


func _gear_ready() -> void:
	searchlight = SpotLight3D.new()
	searchlight.name = "Searchlight"
	searchlight.light_color = Color(1.0, 0.96, 0.86)
	searchlight.light_energy = 16.0
	searchlight.spot_range = SEARCH_REACH
	searchlight.spot_angle = 9.0
	searchlight.spot_angle_attenuation = 0.6
	searchlight.spot_attenuation = 0.5
	searchlight.light_volumetric_fog_energy = 2.5
	searchlight.visible = false
	searchlight.set_meta("searchlight", true)   # creatures can tell this light is a searchlight
	searchlight.add_to_group("searchlights")
	if is_local:
		searchlight.shadow_enabled = Settings.quality >= 1
		searchlight.position = Vector3(0.2, -0.2, -0.6)
		camera.add_child(searchlight)
	else:
		searchlight.position = Vector3(0.22, -0.3, -0.5)
		head.add_child(searchlight)


## Carrying a gas mask: bad air can't hurt you (it goes on by itself in gas). A friend's copy: wearing it now.
func has_gas_mask() -> bool:
	return Profile.count("gas_mask") > 0 if is_local else mask_on


## Standing in bad air (the Deep Line's gas for now): no fire, and without a mask it makes you cough.
func in_bad_air() -> bool:
	return _in_gas()


## How fast bad air hurts you: 0 with a gas mask; slower with the Caver skill. deep.gd's gas uses it, and any new
## gas zone should too.
func gas_harm() -> float:
	if has_gas_mask():
		return 0.0
	return maxf(0.2, 1.0 - GameData.CAVER_GAS * _caver_rank())


## Carrying this tool (a weapon like the miner's pick, or an item): for "E  Break the rubble with the pick" spots.
func has_tool(id: String) -> bool:
	if is_local:
		return Profile.weapons.has(id) or Profile.count(id) > 0
	return net_weapon == id


## Holding the searchlight, switched on, with battery left.
func searchlight_on() -> bool:
	return search_lit and not downed


## How much this player's lights shine on `pos`, 0 (not at all) to 1 (a searchlight right on it, close): the
## flashlight's beam out to 24 m, the searchlight's narrow one out to 70 m, never through walls or hills.
## Game.light_on uses it for the Beast of Bladenboro and every other creature that hates light.
func light_hits(pos: Vector3) -> float:
	return maxf(_flash_hits(pos), searchlight_hits(pos))


## Just the searchlight's part of light_hits (0 when it's off or not on `pos`): what dazzles the Snallygaster.
func searchlight_hits(pos: Vector3) -> float:
	if not searchlight_on():
		return 0.0
	return _beam(pos, SEARCH_REACH * light_reach(), SEARCH_COS, 1.0)


func _flash_hits(pos: Vector3) -> float:
	if not flashlight_on or downed:
		return 0.0
	return _beam(pos, FLASH_REACH * light_reach(), FLASH_COS, 0.6)


func _beam(pos: Vector3, reach: float, cos_min: float, top: float) -> float:
	var eye := eye_pos()
	var to := pos - eye
	var d := to.length()
	if d > reach or d < 0.1:
		return 0.0
	var dot := look_dir().dot(to / d)
	if dot < cos_min:
		return 0.0
	if not game.line_of_sight(eye, pos):
		return 0.0
	var centre := clampf((dot - cos_min) / (1.0 - cos_min), 0.0, 1.0)
	return top * clampf(1.0 - d / reach, 0.1, 1.0) * (0.5 + 0.5 * centre)


func _caver_rank() -> int:
	return Profile.skill_rank("caver") if is_local else GameData.rank(summary, "caver")


## Underground (the Deep Line, the caves): where the Caver skill helps.
func in_dark_place() -> bool:
	return World.is_deep(global_position)


## Caver: underground your batteries last this many times as long.
func caver_battery() -> float:
	return 1.0 + GameData.CAVER_BATTERY * _caver_rank() if in_dark_place() else 1.0


## Caver: underground your lights shine this many times as far.
func light_reach() -> float:
	return 1.0 + GameData.CAVER_REACH * _caver_rank() if in_dark_place() else 1.0


## How fast you climb ladders (and ropes), in metres a second. Caver climbs faster.
func climb_speed() -> float:
	return CLIMB_SPEED * (1.0 + GameData.CAVER_CLIMB * _caver_rank())


## A story spot or a scripted place that's a repair or building ("engineer": true): the Engineer skill speeds it.
func _engineer(o: Dictionary) -> float:
	return Profile.engineer_speed() if bool(o.get("engineer", false)) else 1.0


## A number key: 1-9 are Part 1's weapons as always. In Cryptid Forest 2, 0 is the pick, and pressing 4, 7 or 8
## again swaps to the new weapon that shares it (GameData.WEAPON_KEYS_2).
func _number_key(k: int) -> void:
	var ids := GameData.weapons_on_key(k)
	if ids.is_empty():
		return
	if ids.size() == 1 and k >= 1 and GameData.WEAPON_ORDER.find(ids[0]) == k - 1:
		equip_slot(k - 1)   # (Part 1's way, exactly)
		return
	var owned: Array = ids.filter(func(w): return Profile.weapons.has(w))
	if _in_gas():
		owned.erase("torch")   # (no fire in the gas: 4 gives you the searchlight instead)
	if owned.is_empty():
		var want := str(ids[0])   # (the torch in the gas: it says why not)
		if not equip_weapon(want):
			game.hud.message("You don't have the %s yet." % str(GameData.WEAPONS[want]["name"]), Color(1, 0.7, 0.4), 2.5)
		return
	var i := owned.find(weapon_id)
	equip_weapon(str(owned[(i + 1) % owned.size()] if i >= 0 else owned[0]))


func _gear_equipped(id: String) -> void:
	search_lit = id == "searchlight" and battery > 1.0
	if id == "searchlight" and not _search_told and is_local:
		_search_told = true
		game.hud.message("The searchlight! Click to switch it on and off. It eats batteries fast (R puts in a fresh one).", Color(0.95, 0.85, 0.55), 6.0)


## Every frame on your own computer: the searchlight's battery and beam, the Caver's further light, and the
## new weapons' moving parts.
func _gear_tick(delta: float) -> void:
	_gear_cd -= delta
	if weapon_id != "searchlight" or downed:
		search_lit = false
	if search_lit:
		battery -= delta * 100.0 / SEARCH_SECS / (1.0 + 0.25 * Profile.skill_rank("firekeeper")) / caver_battery()
		if battery <= 0.0:
			battery = 0.0
			search_lit = false
			game.hud.message("The searchlight's battery is dead." + (" Click (or R) to put in a fresh one." if Profile.count("battery") > 0 else " Mae sells batteries."), Color(1, 0.7, 0.4), 4.0)
			Sfx.play("click", -6.0, 0.6)
	searchlight.visible = searchlight_on()
	if searchlight.visible:
		var e := 16.0
		if battery < 15.0:
			flicker_t -= delta
			if flicker_t <= 0.0:
				flicker_t = rng.randf_range(0.05, 0.5)
			e *= 0.3 if flicker_t < 0.07 else (0.5 + battery / 30.0)
		searchlight.light_energy = e
	var hl := Profile.count("headlamp") > 0
	flashlight.spot_range = (30.0 if hl else 34.0) * light_reach()
	if vm.is_empty():
		return
	var root: Node3D = vm["root"]
	if root.has_meta("lens"):
		(root.get_meta("lens") as StandardMaterial3D).emission_energy_multiplier = 6.0 if searchlight_on() else 0.4


## A friend's copy: their searchlight's beam and their gas mask.
func _gear_remote() -> void:
	searchlight.visible = searchlight_on()
	if mask_on and _mask_node == null and rig.has("head"):
		_mask_node = GEAR_MODELS.mask()
		(rig["head"] as Node3D).add_child(_mask_node)
	if _mask_node:
		_mask_node.visible = mask_on and not downed
	if held and held.has_meta("lens"):
		(held.get_meta("lens") as StandardMaterial3D).emission_energy_multiplier = 6.0 if searchlight_on() else 0.4


## B throws a glow stick, Z a cold-iron spike (crouching: pushed into the ground at your feet).
func _gear_input() -> void:
	if Input.is_action_just_pressed("throw_glow"):
		_throw_glow()
	if Input.is_action_just_pressed("throw_spike"):
		_throw_spike()


func _throw_glow() -> void:
	if _gear_cd > 0.0:
		return
	if not Profile.take_item("glow_stick", 1):
		if Settings.part2:
			game.hud.message("No glow sticks. Mae sells them.", Color(1, 0.7, 0.4), 3.0)
		return
	_gear_cd = 0.5
	Sfx.play("glow_snap", -6.0)
	Sfx.play("swing", -8.0, 1.1)
	game.gear.request_glow(_throw_path(11.0))


func _throw_spike() -> void:
	if _gear_cd > 0.0:
		return
	if not Profile.take_item("rail_spike", 1):
		if Settings.part2:
			game.hud.message("No cold-iron spikes. Pull them from the old rails, or Hank sells them.", Color(1, 0.7, 0.4), 3.0)
		return
	_gear_cd = 0.6
	if crouching:
		var ahead := look_dir()
		ahead.y = 0.0
		ahead = ahead.normalized() * 0.5 if ahead.length() > 0.01 else Vector3.ZERO
		var at := global_position + ahead + Vector3.UP * 0.4
		game.gear.request_spike(PackedVector3Array([camera.global_position, camera.global_position.lerp(at, 0.5), at]))
		Sfx.play("swing", -12.0, 0.7)
	else:
		Sfx.play("swing", -5.0, 0.8)
		game.gear.request_spike(_throw_path(15.0, true))   # (it can hit a fairy on the way)


## The searchlight in your hands: a click switches it on and off; with a dead battery, a click (or R) puts in a
## fresh one.
func _lamp_input() -> void:
	var click := Input.is_action_just_pressed("fire")
	if not click and not Input.is_action_just_pressed("reload"):
		return
	if battery <= 1.0 or (not click and battery < 100.0 and Profile.count("battery") > 0):
		if Profile.take_item("battery", 1):
			battery = 100.0
			search_lit = true
			Sfx.play("click", -4.0, 0.8)
			game.hud.message("Fresh batteries in the searchlight.")
		elif click:
			game.hud.message("No batteries left. Mae sells them.", Color(1, 0.7, 0.4), 3.0)
			Sfx.play("click", -6.0, 0.6)
		return
	if click:
		search_lit = not search_lit
		Sfx.play("click", -4.0, 0.7 if search_lit else 0.6)


## The miner's pick hit the world (rock, a wall): sparks and a clink that everyone sees and hears.
func _pick_strike(origin: Vector3, fwd: Vector3, reach: float) -> void:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * reach, GameData.L_WORLD | GameData.L_DOOR)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		game.gear.pick_spark(hit["position"], hit["normal"])
		shake = minf(1.0, shake + 0.12)


## A crossbow's glow bolt flew from `origin` to `end`: what it stuck in (a creature or the ground), for everyone.
func _bolt_lands(origin: Vector3, end: Vector3) -> void:
	var dir := (end - origin).normalized()
	var q := PhysicsRayQueryParameters3D.create(origin, end + dir * 0.3, GameData.L_WORLD | GameData.L_CREATURE | GameData.L_DOOR)
	q.exclude = [get_rid()]
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return   # off into the dark
	var col: Object = hit["collider"]
	if col is Area3D:
		col = (col as Area3D).get_meta("creature", null)
	game.gear.request_bolt(hit["position"], dir, (col as Creature).cid if col is Creature else 0)
