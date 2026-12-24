extends Node
## --bench=SECS (with --teleport, --hour, --storm, --showcase...): turns on the spot for that long and prints
## how fast the game draws: average fps, the slowest hundredth, the graphics chip's time and how much is drawn.

var game
var _t := -9.0
var _times: Array = []
var _gpu := 0.0
var _cpu := 0.0
var _draws := 0.0
var _tris := 0.0


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if Settings.has_arg("uncapped"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func _process(delta: float) -> void:
	_t += delta
	var secs := float(Settings.arg("bench"))
	var me = game.local_player
	if me == null or _t < 0.0:
		return
	me.yaw += delta * TAU / secs
	_times.append(delta)
	var rid := get_viewport().get_viewport_rid()
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	_draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	if _t >= secs:
		var n := _times.size()
		_times.sort()
		var sum := 0.0
		for x: float in _times:
			sum += x
		var worst := 0.0
		var k := maxi(1, n / 100)
		for i in range(k):
			worst += _times[n - 1 - i]
		print("BENCH best quarter %.1f ms, middle %.1f ms (another program can only make a picture take longer, so on a busy computer go by these)" % [_times[n / 4] * 1000.0, _times[n / 2] * 1000.0])
		print("BENCH %.0f fps, slowest 1%% %.0f fps | gpu %.1f ms, cpu draw %.1f ms | %d draws, %.2f M triangles | %s at %.2f | video memory %d MB" % [
			n / sum, k / worst, _gpu / n, _cpu / n, _draws / n, _tris / n / 1e6, str(get_window().size), get_viewport().scaling_3d_scale,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576])
		get_tree().quit()
