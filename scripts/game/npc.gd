class_name Npc
extends Node3D
## A townsperson you can talk to. Turns to face whoever comes near and idles.

const LOOKS := {
	"sheriff": [Color(0.52, 0.44, 0.3), Color(0.2, 0.22, 0.28), Color(0.78, 0.6, 0.48), Color(0.8, 0.65, 0.2), "sheriff"],
	"mae": [Color(0.55, 0.2, 0.25), Color(0.28, 0.24, 0.3), Color(0.82, 0.66, 0.55), Color(0.85, 0.8, 0.7), "bun"],
	"hank": [Color(0.3, 0.33, 0.22), Color(0.18, 0.18, 0.2), Color(0.66, 0.48, 0.38), Color(0.6, 0.15, 0.1), "cap"],
	"silas": [Color(0.38, 0.29, 0.2), Color(0.25, 0.2, 0.15), Color(0.7, 0.55, 0.45), Color(0.4, 0.3, 0.2), "fur"],
	"jo": [Color(0.18, 0.24, 0.4), Color(0.15, 0.17, 0.22), Color(0.62, 0.45, 0.34), Color(0.9, 0.9, 0.92), "cap"],
	"earl": [Color(0.55, 0.3, 0.12), Color(0.24, 0.22, 0.16), Color(0.8, 0.62, 0.5), Color(0.95, 0.5, 0.1), "cap"],
	"maya": [Color(0.75, 0.3, 0.15), Color(0.2, 0.22, 0.3), Color(0.72, 0.56, 0.44), Color(0.2, 0.2, 0.2), "bun"],
	"ben": [Color(0.2, 0.45, 0.35), Color(0.22, 0.2, 0.18), Color(0.4, 0.27, 0.2), Color(0.6, 0.6, 0.6), ""],
	"leo": [Color(0.4, 0.3, 0.6), Color(0.2, 0.2, 0.25), Color(0.85, 0.68, 0.55), Color(0.9, 0.8, 0.3), "cap"],
	"ruth": [Color(0.5, 0.35, 0.45), Color(0.3, 0.25, 0.3), Color(0.82, 0.68, 0.58), Color(0.85, 0.85, 0.85), "bun"],
	"dell": [Color(0.3, 0.38, 0.5), Color(0.28, 0.25, 0.2), Color(0.74, 0.58, 0.46), Color(0.5, 0.35, 0.2), "fur"],
	"nell": [Color(0.2, 0.17, 0.2), Color(0.14, 0.12, 0.14), Color(0.86, 0.66, 0.58), Color(0.34, 0.2, 0.3), "granny"],
	# Cryptid Forest 2
	"opal": [Color(0.3, 0.26, 0.2), Color(0.2, 0.18, 0.16), Color(0.84, 0.68, 0.58), Color(0.85, 0.85, 0.82), "bun"],
	"wade": [Color(0.42, 0.3, 0.18), Color(0.22, 0.2, 0.16), Color(0.72, 0.55, 0.44), Color(0.55, 0.12, 0.1), "cap"],
	"danny": [Color(0.75, 0.45, 0.15), Color(0.25, 0.3, 0.45), Color(0.86, 0.7, 0.58), Color(0.6, 0.4, 0.2), ""],
}

## Hair and beards.
const FACES := {
	"sheriff": {"hair": Color(0.3, 0.27, 0.24), "beard": Color(0, 0, 0, 0), "stubble": 0.7}, "hank": {"beard": Color(0.2, 0.13, 0.08)},
	"silas": {"hair": Color(0.55, 0.53, 0.5), "beard": Color(0.6, 0.58, 0.55)}, "jo": {"long": true, "stubble": 0.0, "hair": Color(0.05, 0.035, 0.03)},
	"earl": {"beard": Color(0.42, 0.22, 0.1), "hair": Color(0.4, 0.21, 0.1)}, "maya": {"hair": Color(0.07, 0.05, 0.04)}, "ben": {"hair": Color(0.03, 0.025, 0.02)},
	"dell": {"beard": Color(0.35, 0.3, 0.26), "hair": Color(0.35, 0.3, 0.26)}, "wade": {"beard": Color(0.3, 0.2, 0.12)}, "danny": {"stubble": 0.0, "hair": Color(0.32, 0.2, 0.1)},
	"leo": {"stubble": 0.0, "hair": Color(0.3, 0.2, 0.1)},
}

## Where Granny Nell's bandage goes for each place a silver bullet can hit the Hollow Witch
## (game.WITCH_PARTS): [rig part, centre in that part, ring size (inner, outer radius), height scale].
const BANDAGE := {
	"head": ["head", Vector3(0, 0.175, 0.0), Vector2(0.125, 0.152), 1.5],
	"neck": ["root", Vector3(0, 1.63, 0.0), Vector2(0.06, 0.095), 2.2],
	"arm_l": ["arm_l", Vector3(0, -0.42, 0.0), Vector2(0.055, 0.088), 2.6],
	"arm_r": ["arm_r", Vector3(0, -0.42, 0.0), Vector2(0.055, 0.088), 2.6],
	"leg_l": ["leg_l", Vector3(0, -0.76, 0.0), Vector2(0.075, 0.108), 2.4],
	"leg_r": ["leg_r", Vector3(0, -0.76, 0.0), Vector2(0.075, 0.108), 2.4],
	"side": ["torso", Vector3(0, -0.1, 0.0), Vector2(0.19, 0.232), 2.6],
}

var npc_id := ""
const FOLK := preload("res://scripts/game/folk.gd")
var rig: Dictionary
var life: Node3D                  # their eyes, lids and mouth (folk_rig.gd)
var _near: Node3D                 # who they're looking at
var bandage_region := ""          # Granny Nell: where she's wearing a bandage ("" = none)
var bandage_nodes: Array = []
var escort                        # walking along with someone (escort.gd)
var _stride := 0.0
var _gait := 0.0                  # 0: standing, 1: walking
var _rest: Array = []             # knees and elbows as they stand
var _t := 0.0
var _base_yaw := 0.0


func setup(id: String) -> void:
	npc_id = id
	var look: Array = LOOKS.get(id, LOOKS["sheriff"])
	if FOLK.has(id):
		rig = FOLK.person(id)
		add_child(rig["root"])
		life = rig["life"]
		if id == "nell":
			_basket()
	else:
		rig = Models.human(look[0], look[1], look[2], look[3], str(look[4]), FACES.get(id, {}))
		add_child(rig["root"])
	var info: Dictionary = Story.NPCS[id]
	var tag := Label3D.new()
	tag.text = "%s\n%s" % [info["name"], info["role"]]
	tag.font_size = 40
	tag.pixel_size = 0.0045   # smaller, so it doesn't fill the screen when you stand next to them
	tag.outline_size = 8
	tag.modulate = info["color"]
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0, float(FOLK.info(id)["top"]) + 0.36 if life else 2.15, 0)
	tag.visibility_range_end = 14.0
	add_child(tag)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 0.5
	lamp.omni_range = 2.5
	lamp.position = Vector3(0, 2.0, -0.6)
	add_child(lamp)
	_base_yaw = rotation.y
	_t = randf() * 10.0


## Granny Nell's basket of herbs.
func _basket() -> void:
	var hand := Node3D.new()
	(rig["arms"][1] as Node3D).add_child(hand)
	hand.scale = Vector3.ONE * 0.84
	var basket := Mats.cyl(hand, 0.12, 0.09, 0.13, Vector3(0, -0.74, -0.06), Mats.wood(Color(0.55, 0.42, 0.24)), Vector3.ZERO, 10)
	basket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in range(4):
		Mats.ball(hand, 0.045, Vector3(-0.05 + k * 0.035, -0.66, -0.06 + (k % 2) * 0.04), Mats.solid(Color(0.25, 0.42, 0.18)), Vector3(1, 0.7, 1), 6)


## A white cloth bandage wound round one part of her, with a little blood showing through
## (region: a key of BANDAGE, or "" to take it off).
func set_bandage(region: String) -> void:
	if region == bandage_region:
		return
	bandage_region = region
	for b in bandage_nodes:
		if is_instance_valid(b):
			(b as Node).queue_free()
	bandage_nodes.clear()
	if region == "" or not BANDAGE.has(region):
		return
	var spec: Array = BANDAGE[region]
	var arms: Array = rig["arms"]
	var legs: Array = rig["legs"]
	# she faces -Z, so her left side is -X: arms[0] and legs[0]
	var parent: Node3D = {"head": rig["head"], "root": rig["root"], "torso": rig["torso"], "arm_l": arms[0], "arm_r": arms[1],
		"leg_l": legs[0], "leg_r": legs[1]}[spec[0]]
	var cloth := Mats.solid(Color(0.93, 0.91, 0.86), 0.95)
	var seep := Mats.solid(Color(0.55, 0.06, 0.05), 0.7)
	var at: Vector3 = spec[1]
	var ring: Vector2 = spec[2]
	var tall: float = spec[3]
	for k in range(2):   # two turns of cloth, the second a little crooked
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = ring.x
		tm.outer_radius = ring.y
		tm.rings = 16
		tm.ring_segments = 8
		mi.mesh = tm
		mi.material_override = cloth
		mi.position = at + Vector3(0, (float(k) - 0.5) * (ring.y - ring.x) * tall * 0.7, 0)
		mi.rotation = Vector3(0.12 * float(k), 0, -0.1 * float(k))
		mi.scale = Vector3(1.0, tall, 1.0)   # (the torso is already flattened front to back)
		mi.set_meta("bandage", region)
		parent.add_child(mi)
		bandage_nodes.append(mi)
	# blood seeping through on the front, toward the outside
	var out := -1.0 if region.ends_with("_l") else 1.0
	var spot := Mats.ball(parent, (ring.y - ring.x) * 0.9, at + Vector3(out * ring.y * 0.45, 0, -ring.y * 0.85), seep, Vector3(1.0, 1.3, 0.45), 8)
	spot.set_meta("bandage", region)
	bandage_nodes.append(spot)


## They say something `secs` long: the mouth moves.
func speak(secs: float) -> void:
	if life:
		life.talking = secs


## Stand somewhere new, facing `yaw` when nobody is near.
func move_to(pos: Vector3, yaw: float) -> void:
	global_position = pos
	global_rotation.y = yaw
	_base_yaw = yaw


func _process(delta: float) -> void:
	_t += delta
	var pace := 0.0
	if escort:
		escort.tick(delta)
		pace = escort.speed
		if escort.done:
			escort = null
	var target_yaw := _base_yaw
	var best := 9.0
	for p in get_tree().get_nodes_in_group("players"):
		var n: Node3D = p
		var d := n.global_position.distance_to(global_position)
		if d < best:
			best = d
			var to := n.global_position - global_position
			target_yaw = atan2(-to.x, -to.z)
			_near = n
	if best >= 9.0:
		_near = null
	# world-space turning, so it also works for townsfolk sitting in the moving train
	if pace > 0.25:   # walking: they look where they're going
		target_yaw = atan2(-escort.dir.x, -escort.dir.z)
		_base_yaw = target_yaw
	global_rotation.y = lerp_angle(global_rotation.y, target_yaw, 1.0 - exp((-9.0 if pace > 0.25 else -3.0) * delta))
	var torso: Node3D = rig["torso"]
	torso.scale.y = 1.0 + sin(_t * 1.8) * 0.012
	var head: Node3D = rig["head"]
	var nod := Vector2(sin(_t * 0.5) * 0.05, sin(_t * 0.31) * 0.06)
	if life:
		var eye := Vector3.INF
		if _near and is_instance_valid(_near):   # the head turns before the body does, the eyes before the head
			eye = _near.global_position + Vector3.UP * 1.6
			var lo := (rig["root"] as Node3D).to_local(eye) - head.position - Vector3(0, 0.12, 0)
			nod += Vector2(clampf(atan2(lo.y, Vector2(lo.x, lo.z).length()), -0.35, 0.35) * 0.7, clampf(atan2(-lo.x, -lo.z), -0.9, 0.9) * 0.75)
		life.look_at_pos = eye
		if life.talking > 0.0:
			nod.x += sin(_t * 5.1) * 0.035
	head.rotation.x = lerpf(head.rotation.x, nod.x, 1.0 - exp(-6.0 * delta))
	head.rotation.y = lerpf(head.rotation.y, nod.y if life else 0.0, 1.0 - exp(-6.0 * delta))
	var arms: Array = rig["arms"]
	_gait = lerpf(_gait, 1.0 if pace > 0.1 else 0.0, 1.0 - exp(-8.0 * delta))
	if _gait > 0.01:
		_walk(delta, pace)
		return
	if not _rest.is_empty():
		for i in range(2):
			(rig["legs"][i] as Node3D).rotation.x = 0.0
			(rig["knees"][i] as Node3D).rotation.x = _rest[i]
			(rig["elbows"][i] as Node3D).rotation.x = _rest[2 + i]
		(rig["root"] as Node3D).position.y = 0.0
		_rest = []
	(arms[0] as Node3D).rotation.x = sin(_t * 0.9) * 0.05
	(arms[1] as Node3D).rotation.x = sin(_t * 0.9 + 1.0) * 0.05


## Legs and arms as they walk or run with you (the same steps as the players', shorter legs taking more of them).
func _walk(delta: float, pace: float) -> void:
	if _rest.is_empty():
		for part: String in ["knees", "elbows"]:
			for i in range(2):
				_rest.append((rig[part][i] as Node3D).rotation.x)
	var size := (float(FOLK.info(npc_id)["top"]) if life else 1.78) / 1.78
	_stride += pace * delta * 2.4 / size
	Models.animate_human(rig, _stride, minf(pace / size, 3.4), 0.0, _t)
	# (legs apart don't reach as far down: without this they'd float at the widest of each step)
	(rig["root"] as Node3D).position.y -= 0.85 * size * (1.0 - cos((rig["legs"][0] as Node3D).rotation.x))
	if _gait < 0.99:
		for i in range(2):
			(rig["legs"][i] as Node3D).rotation.x *= _gait
			(rig["arms"][i] as Node3D).rotation.x *= _gait
			(rig["knees"][i] as Node3D).rotation.x = lerpf(_rest[i], (rig["knees"][i] as Node3D).rotation.x, _gait)
			(rig["elbows"][i] as Node3D).rotation.x = lerpf(_rest[2 + i], (rig["elbows"][i] as Node3D).rotation.x, _gait)
