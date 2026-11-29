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
}

var npc_id := ""
var rig: Dictionary
var _t := 0.0
var _base_yaw := 0.0


func setup(id: String) -> void:
	npc_id = id
	var look: Array = LOOKS.get(id, LOOKS["sheriff"])
	rig = Models.human(look[0], look[1], look[2], look[3], str(look[4]))
	add_child(rig["root"])
	var info: Dictionary = Story.NPCS[id]
	var tag := Label3D.new()
	tag.text = "%s\n%s" % [info["name"], info["role"]]
	tag.font_size = 40
	tag.pixel_size = 0.0045   # smaller, so it doesn't fill the screen when you stand next to them
	tag.outline_size = 8
	tag.modulate = info["color"]
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0, 2.15, 0)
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


## Stand somewhere new, facing `yaw` when nobody is near.
func move_to(pos: Vector3, yaw: float) -> void:
	global_position = pos
	global_rotation.y = yaw
	_base_yaw = yaw


func _process(delta: float) -> void:
	_t += delta
	var target_yaw := _base_yaw
	var best := 9.0
	for p in get_tree().get_nodes_in_group("players"):
		var n: Node3D = p
		var d := n.global_position.distance_to(global_position)
		if d < best:
			best = d
			var to := n.global_position - global_position
			target_yaw = atan2(-to.x, -to.z)
	# world-space turning, so it also works for townsfolk sitting in the moving train
	global_rotation.y = lerp_angle(global_rotation.y, target_yaw, 1.0 - exp(-3.0 * delta))
	var torso: Node3D = rig["torso"]
	torso.scale.y = 1.0 + sin(_t * 1.8) * 0.012
	(rig["head"] as Node3D).rotation.x = sin(_t * 0.5) * 0.05
	var arms: Array = rig["arms"]
	(arms[0] as Node3D).rotation.x = sin(_t * 0.9) * 0.05
	(arms[1] as Node3D).rotation.x = sin(_t * 0.9 + 1.0) * 0.05
