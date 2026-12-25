extends Node3D
## Moves one person's skin and clothes with the game's joints (people.gd makes them), every frame: hips, chest, neck,
## head, arms, hands and legs. Also their eyes, eyelids and mouth. Rests while nobody can see them.

const BLINK := 0.16

var bones: Skeleton3D
var nodes: Array = []          # the joint each bone follows (null: the body itself)
var rests: Array = []          # where that bone is at rest, in the joint's own space
var hands: Array = []          # [bone, the hand's node, wrist in the elbow's space]
var root: Node3D
var head: Node3D
var face: MeshInstance3D
var body: MeshInstance3D
var eyes: Array = []           # two MeshInstance3D under the head
var alive := true              # blinks, breathes and looks about
var talking := 0.0             # seconds of talking left
var look_at_pos := Vector3.INF # what they're looking at (the world), or INF: straight ahead
var _t := 0.0
var _blink := 2.0
var _mouth := 0.0
var _gaze := Vector2.ZERO
var _dart := Vector2.ZERO
var _dart_t := 0.0
var _neck := -1
var _head := -1
var _chest := -1
var _seen := true
var always := false            # (your own body: only its shadow shows)


func _ready() -> void:
	process_priority = 100     # after whoever turns the joints
	_t = randf() * 20.0
	_blink = randf_range(0.5, 4.0)
	_neck = bones.find_bone("neck")
	_head = bones.find_bone("head")
	_chest = bones.find_bone("chest")
	var vis := VisibleOnScreenNotifier3D.new()
	vis.aabb = AABB(Vector3(-0.8, -0.2, -0.8), Vector3(1.6, 2.3, 1.6))
	add_child(vis)
	vis.screen_entered.connect(func() -> void: _seen = true)
	vis.screen_exited.connect(func() -> void: _seen = false)
	pose()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not (_seen or always):
		return
	_t += delta
	if alive:
		_life(delta)
	pose()


## Mouth and eyes held open (being caught by a monster).
func fright(on: bool) -> void:
	alive = not on
	if face and on:
		face.set_blend_shape_value(0, 0.0)
		face.set_blend_shape_value(1, 0.75)
		face.set_blend_shape_value(3, 1.0)


## Every bone goes where its joint is.
func pose() -> void:
	var inv := bones.global_transform.affine_inverse()
	for i in range(nodes.size()):
		var n: Node3D = nodes[i]
		if n == null or not is_instance_valid(n):
			continue
		var t := inv * n.global_transform.orthonormalized() * (rests[i] as Transform3D)
		if i == _neck and head:   # the neck shares the head's turn
			var q := head.quaternion.slerp(Quaternion.IDENTITY, 0.5)
			t.basis = t.basis * Basis(q)
		bones.set_bone_pose_position(i, t.origin)
		bones.set_bone_pose_rotation(i, t.basis.get_rotation_quaternion())
	for h: Array in hands:   # a hand that holds something is drawn with that thing instead
		bones.set_bone_pose_scale(h[0], Vector3.ONE if (h[1] as Node3D).visible else Vector3.ONE * 0.001)
	if _chest >= 0 and alive:
		var b := sin(_t * 1.7)
		bones.set_bone_pose_scale(_chest, Vector3(1.0 + b * 0.006, 1.0 + b * 0.003, 1.0 + b * 0.014))


func _life(delta: float) -> void:
	_blink -= delta
	var lid := 0.0
	if _blink <= 0.0:
		var k := -_blink / BLINK
		lid = sin(PI * clampf(k, 0.0, 1.0))
		if k >= 1.0:
			_blink = randf_range(0.12, 0.3) if randf() < 0.12 else randf_range(2.2, 6.0)
	# eyes: on whoever they're looking at, with the little jumps real eyes make
	_dart_t -= delta
	if _dart_t <= 0.0:
		_dart_t = randf_range(0.4, 2.2)
		_dart = Vector2(randf_range(-1, 1), randf_range(-0.6, 0.6)) * (0.035 if look_at_pos.is_finite() else 0.16)
	var want := Vector2.ZERO
	if look_at_pos.is_finite() and head:
		var to := (head.global_transform.affine_inverse() * look_at_pos - Vector3(0, 0.1185, -0.06)).normalized()
		want = Vector2(clampf(atan2(-to.x, -to.z), -0.5, 0.5), clampf(asin(clampf(to.y, -1.0, 1.0)), -0.35, 0.35))
		if to.z > 0.3:
			want = Vector2.ZERO
	_gaze = _gaze.lerp(want + _dart, 1.0 - exp(-22.0 * delta))
	for e: Node3D in eyes:
		e.rotation = Vector3(_gaze.y, _gaze.x, 0)
	# talking: the jaw opens and shuts about as fast as syllables do
	var open := 0.0
	if talking > 0.0:
		talking -= delta
		open = clampf(0.28 + 0.32 * sin(_t * 17.0) + 0.22 * sin(_t * 10.3 + 1.7), 0.0, 0.7) * (0.35 + 0.65 * absf(sin(_t * 2.3)))
	_mouth = lerpf(_mouth, open, 1.0 - exp(-24.0 * delta))
	if face:
		face.set_blend_shape_value(0, clampf(lid + maxf(0.0, -_gaze.y) * 0.5, 0.0, 1.0))
		face.set_blend_shape_value(1, _mouth)
		face.set_blend_shape_value(3, 0.25 + 0.35 * sin(_t * 0.9) if talking > 0.0 else 0.0)
