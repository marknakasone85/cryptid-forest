extends Node
## Keeps the game at a smooth 60 pictures a second. On a sharp (Retina) screen the 3D world is drawn at a
## sensible size and Apple's MetalFX sharpens it up to the full screen (words and menus are always drawn full
## size). If it still dips under 60 it draws a little smaller, and a little bigger again when there's room.
## Only the graphics chip is helped by this: when drawing smaller changes nothing, it goes back.
## (Metal doesn't tell Godot how long the chip took, so it has to try and see.)
## --gfx-scale=0.75 holds one size (for comparing pictures and speeds).

const STEPS := [1.0, 0.86, 0.75, 0.67, 0.59, 0.5]
const START_PIXELS := 2.45e6      # about 1920 x 1275
const START_OLDER := 1.75e6       # on a plain M1, M2 or M3 (no Pro or Max): smooth from the first second
const LOOK := 2.5                 # seconds of play it judges by

var world
var step := 0
var fps := 0.0
var _start := 0                   # never bigger than this screen's own starting size
var _t := 0.0
var _frames := 0
var _wait := 5.0                  # (the first seconds are always uneven)
var _before := 0.0                # the speed before the last step down
var _rest := 0.0                  # seconds to leave it alone
var _good := 0.0
var _raised := false
var _patience := 25.0
var _lighter := false
var _temporal := false
var _spatial := false


func _ready() -> void:
	var rd := RenderingServer.get_rendering_device()
	if DisplayServer.get_name() == "headless" or rd == null:
		set_process(false)
		return
	_temporal = rd.has_feature(RenderingDevice.SUPPORTS_METALFX_TEMPORAL)
	_spatial = rd.has_feature(RenderingDevice.SUPPORTS_METALFX_SPATIAL)
	get_window().size_changed.connect(_fit)
	_fit()


## The size to start from on this screen.
func _fit() -> void:
	var px := Vector2(get_window().size)
	var want := sqrt((START_OLDER if older_chip(RenderingServer.get_video_adapter_name()) else START_PIXELS) / maxf(px.x * px.y, 1.0))
	step = 0
	while step < STEPS.size() - 1 and float(STEPS[step]) > want + 0.03:
		step += 1
	_start = step
	_before = 0.0
	_raised = false
	_apply()


static func older_chip(chip: String) -> bool:
	return (chip.contains("M1") or chip.contains("M2") or chip.contains("M3")) and not (chip.contains("Pro") or chip.contains("Max") or chip.contains("Ultra"))


## Is there anything left to try before the game has to switch to Low graphics?
func can_do_more() -> bool:
	if _rest > 0.0:   # (it tried a smaller picture and that didn't help: something else is slow)
		return false
	return is_processing() and not Settings.has_arg("gfx-scale") and (step < STEPS.size() - 1 or (not _lighter and Settings.quality >= 1))


func scale_now() -> float:
	return float(Settings.arg("gfx-scale")) if Settings.has_arg("gfx-scale") else float(STEPS[step])


func _apply() -> void:
	var vp := get_viewport()
	var k := scale_now()
	var nice := Settings.quality >= 1
	if k > 0.99:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.use_taa = nice
	elif nice and _temporal:
		vp.use_taa = false   # (it does its own)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	else:
		vp.use_taa = nice
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL if _spatial else Viewport.SCALING_3D_MODE_FSR
	vp.scaling_3d_scale = k
	_t = 0.0
	_frames = 0
	_wait = 1.0


## The graphics quality changed while playing (Settings, or the slow-computer safety net).
func refresh() -> void:
	if is_processing():
		_apply()


func _process(delta: float) -> void:
	if _wait > 0.0 or get_tree().paused or not get_window().has_focus():
		_wait = maxf(_wait - delta, 0.0)
		_t = 0.0
		_frames = 0
		return
	_t += delta
	_frames += 1
	if _t < LOOK:
		return
	fps = _frames / _t
	_t = 0.0
	_frames = 0
	if Settings.has_arg("gfx-scale"):
		return
	var hz := DisplayServer.screen_get_refresh_rate(get_window().current_screen)
	var goal := minf(60.0, hz if hz > 1.0 else 60.0)
	if _before > 0.0:   # it was just made smaller: did that help?
		var helped := fps > _before * 1.04 or fps >= goal * 0.95
		_before = 0.0
		if not helped:   # no: something else is slow, so the sharper picture costs nothing
			step -= 1
			_rest = 45.0
			_apply()
			return
	_rest = maxf(_rest - LOOK, 0.0)
	if fps < goal * 0.93:
		_good = 0.0
		if _raised:   # that size was too much after all: back down, and wait longer before trying again
			_raised = false
			_patience *= 2.0
			step = mini(step + 1, STEPS.size() - 1)
			_apply()
		elif not _lighter and float(STEPS[step]) < 0.7 and Settings.quality >= 1:
			# first the things that cost a lot and you hardly see: bounced light, the furthest shadows
			_lighter = true
			world.apply_lighter()
			_wait = 1.5
		elif step < STEPS.size() - 1 and _rest <= 0.0:
			_before = fps
			step += 1
			_apply()
	else:
		_good += LOOK
		if _raised and _good > 10.0:
			_raised = false   # it holds
		if step > _start and _good >= _patience:   # try the next size up again
			_good = 0.0
			_raised = true
			step -= 1
			_apply()
