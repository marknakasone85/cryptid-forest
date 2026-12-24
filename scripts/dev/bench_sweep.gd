extends Node
## --bench-sweep: one run that switches things off one at a time and prints what each costs (milliseconds
## a picture), always going back to everything on in between, so a busy computer doesn't fool it.

var game
var _t := -4.0
var _i := -1
var _phase := 0        # 0 everything on, 1 with the change
var _n := 0
var _sum := 0.0
var _base := 0.0
var _undo: Callable
var _steps: Array = []


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0


func _begin() -> void:
	var w = game.world
	var e: Environment = w.env
	var vp := get_viewport()
	var s: DirectionalLight3D = w.sun
	var fl: Light3D = game.local_player.flashlight
	var prop := func(o: Object, p: String, v: Variant) -> Array:
		return ["%s=%s" % [p, str(v)], func() -> Callable:
			var was: Variant = o.get(p)
			o.set(p, v)
			return func() -> void: o.set(p, was)]
	_steps = [prop.call(e, "ssil_enabled", false), prop.call(e, "ssao_enabled", false), prop.call(e, "volumetric_fog_enabled", false),
		prop.call(e, "glow_enabled", false), prop.call(s, "shadow_enabled", false), prop.call(s, "directional_shadow_mode", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS),
		prop.call(fl, "shadow_enabled", false), prop.call(vp, "scaling_3d_scale", vp.scaling_3d_scale * 0.75), prop.call(vp, "mesh_lod_threshold", 4.0)]
	for n: String in ["grass", "woods", "terrain", "buildings_node"]:
		var o = w.get(n)
		if o is Node3D:
			_steps.append([n + " hidden", func() -> Callable:
				(o as Node3D).visible = false
				return func() -> void: (o as Node3D).visible = true])
	for c in w.get_children():
		if c is Node3D and not (c is Light3D) and (c as Node3D).visible and _steps.size() < 26 and _big(c):
			_steps.append(["%s hidden (%s, %d parts)" % [c.name, c.get_class(), c.get_child_count()], func() -> Callable:
				(c as Node3D).visible = false
				return func() -> void: (c as Node3D).visible = true])


func _big(n: Node) -> bool:
	return n.get_child_count() > 25 or (n is GeometryInstance3D and (n as GeometryInstance3D).get_aabb().size.length() > 60.0)


func _process(delta: float) -> void:
	_t += delta
	if game.local_player == null or not game.started or _t < 0.0:
		return
	if _i < 0:
		_begin()
		_i = 0
		_t = 0.0
		return
	if _t > 0.3:
		_n += 1
		_sum += delta
	if _t < 1.1:
		return
	var ms := _sum / maxi(_n, 1) * 1000.0
	if _phase == 0:
		_base = ms
		_undo = (_steps[_i][1] as Callable).call()
	else:
		_undo.call()
		print("SWEEP %5.1f ms of %4.1f  %s" % [_base - ms, _base, _steps[_i][0]])
		_i += 1
		if _i >= _steps.size():
			get_tree().quit()
			return
	_phase = 1 - _phase
	_t = 0.0
	_n = 0
	_sum = 0.0
