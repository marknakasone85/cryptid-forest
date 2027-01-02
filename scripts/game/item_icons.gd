extends Node
## The turning icons in the shops and at the workbench. Every item stands in its own cell of ONE small 3D picture,
## and each icon on the screen shows its cell, so a shop full of things costs about as much as one. It draws 30
## times a second, only what's in sight in the list, and nothing at all while no shop or bench is open.

const MODELS := preload("res://scripts/game/item_models.gd")
const ACROSS := 9
const CELL := 104          # pixels; the icon is half that, sharp on a Retina screen too
const SIZE := 52.0         # the icon in a row

var sv: SubViewport
var _cells := {}           # id -> {pivot, spin, model, at (Vector2i)}
var _shown := []           # [icon TextureRect, id] of the panel that's open
var _t := 0.0
var _due := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	sv = SubViewport.new()
	sv.size = Vector2i(ACROSS, ACROSS) * CELL
	sv.transparent_bg = true
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sv)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	var sky := Sky.new()
	var pm := ProceduralSkyMaterial.new()
	pm.sky_top_color = Color(0.75, 0.8, 0.9)
	pm.sky_horizon_color = Color(0.9, 0.85, 0.78)
	pm.ground_bottom_color = Color(0.2, 0.17, 0.14)
	pm.ground_horizon_color = Color(0.5, 0.45, 0.4)
	sky.sky_material = pm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.93, 0.82)
	sv.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ACROSS
	cam.near = 0.1
	cam.far = 20.0
	cam.position = Vector3(0, 0, 10)
	sv.add_child(cam)
	cam.current = true


## A new icon for one row. It keeps turning until the panel it's in closes.
func icon(id: String) -> TextureRect:
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(SIZE, SIZE)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var cell := _cell(id)
	if not cell.is_empty():
		var at := AtlasTexture.new()
		at.atlas = sv.get_texture()
		at.region = Rect2(Vector2(cell["at"]) * CELL, Vector2(CELL, CELL))
		at.filter_clip = true
		r.texture = at
		_shown.append([r, id])
		_due = 0.0
	return r


func _cell(id: String) -> Dictionary:
	if _cells.has(id):
		return _cells[id]
	var i := _cells.size()
	if i >= ACROSS * ACROSS:
		return {}
	var at := Vector2i(i % ACROSS, i / ACROSS)
	var pivot := Node3D.new()
	pivot.position = Vector3(at.x - ACROSS * 0.5 + 0.5, ACROSS * 0.5 - 0.5 - at.y, 0)
	pivot.rotation.x = 0.3       # seen a little from above
	sv.add_child(pivot)
	var spin := Node3D.new()
	pivot.add_child(spin)
	var m := MODELS.build(id)
	spin.add_child(m)
	# as big as its cell allows, whichever way it's turned
	var box := Hud._model_box(m, Transform3D.IDENTITY)
	var wide := Vector2(box.size.x, box.size.z).length()
	var tall := box.size.y * 0.96 + wide * (0.15 if m.has_meta("sway") else 0.3)
	m.scale = Vector3.ONE * (0.9 / maxf(0.001, maxf(wide, tall)))
	m.position = -box.get_center() * m.scale.x
	_cells[id] = {"pivot": pivot, "spin": spin, "model": m, "at": at, "k": i * 0.7}
	return _cells[id]


func _process(delta: float) -> void:
	_t += delta
	_due -= delta
	if _shown.is_empty() or _due > 0.0:
		return
	_due = 1.0 / 30.0
	var want := {}
	var keep := []
	for e: Array in _shown:
		if not is_instance_valid(e[0]) or not (e[0] as Control).is_inside_tree():
			continue
		keep.append(e)
		if (e[0] as Control).is_visible_in_tree() and _in_sight(e[0]):
			want[e[1]] = true
	_shown = keep
	for id in _cells:
		var c: Dictionary = _cells[id]
		(c["pivot"] as Node3D).visible = want.has(id)
		if want.has(id):
			_turn(c)
	if not want.is_empty():
		sv.render_target_update_mode = SubViewport.UPDATE_ONCE


## Not scrolled out of the list.
func _in_sight(r: Control) -> bool:
	var p := r.get_parent()
	while p != null and not p is ScrollContainer:
		p = p.get_parent()
	return p == null or (p as Control).get_global_rect().grow(8.0).intersects(r.get_global_rect())


func _turn(c: Dictionary) -> void:
	var t: float = _t + float(c["k"])
	var spin: Node3D = c["spin"]
	var m: Node3D = c["model"]
	spin.rotation.y = sin(t * 1.3) * 0.75 if m.has_meta("sway") else fmod(t * 1.1, TAU)
	spin.position.y = sin(t * 2.0) * 0.02
	if m.has_meta("jaws"):
		# lies open, snaps shut, opens slowly again
		var p := fmod(t, 3.2)
		var k := 1.0 if p < 1.6 else (0.0 if p < 2.2 else (p - 2.2))
		if p >= 1.6 and p < 1.68:
			k = 1.0 - (p - 1.6) / 0.08
		for j: Node3D in m.get_meta("jaws"):
			j.rotation.x = signf(j.get_index() - m.get_child_count() + 1.5) * lerpf(0.06, 1.25, k)
	if m.has_meta("flame"):
		var f: Node3D = m.get_meta("flame")
		f.scale = Vector3(1.0 + 0.12 * sin(t * 17.0), 1.0 + 0.25 * sin(t * 11.0) + 0.1 * sin(t * 29.0), 1.0 + 0.12 * cos(t * 15.0))
	if m.has_meta("pulse"):
		(m.get_meta("pulse") as Node3D).scale = Vector3.ONE * (1.0 + 0.08 * sin(t * 4.0))
