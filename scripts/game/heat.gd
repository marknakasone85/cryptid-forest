extends Node
## The scope helmet's thermal view (Hank's army surplus, L switches the lens): the woods go cold and dark, and
## whatever is warm glows, through fog and leaves but never through a hill or a wall. Only on your own screen.
## Warm bodies are painted in a colour nothing in the woods has (pure magenta, brighter = warmer) and the screen's
## filter turns that into heat; everything else becomes cold blue by its brightness, and flames come out white.
## Made by Hud; `set_on` is called from there.

## How warm a living thing is, 0..1 (0 = no heat at all: it looks like the cold woods, and you'd better listen).
const WARMTH := {"wendigo": 0.14, "hidebehind": 0.0, "witch": 0.0, "grey": 0.34, "grafton": 0.5, "fairy": 0.6,
	"dwarf": 0.72, "mothman": 0.66, "squirrel": 0.78, "snallygaster": 0.95, "bear": 0.95, "bigfoot": 0.95}
const USUAL := 0.86
const COOL_SECS := 420.0     # a fresh body cools for about this long...
const COOL_TO := 0.3         # ...to this much of its warmth, and no colder while there's something on it to take
const FAR := 170.0

static var _mat: ShaderMaterial

var game
var on := false
var screen: CanvasLayer
var _t := 0.0
var _next := 0
var _looked := {}            # cid: when a body was last painted
var _died := {}              # cid: seconds since it died, as seen here (friends aren't told)
var _painted: Array = []     # [MeshInstance3D, the overlay it had]
var _hidden: Array = []      # fur, hidden while the thermal is on (it would cover the glow)


func _ready() -> void:
	screen = CanvasLayer.new()
	screen.layer = 5
	screen.visible = false
	add_child(screen)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
vec3 iron(float h) {   // dark violet, magenta, orange, yellow, white
	vec3 c = mix(vec3(0.16, 0.03, 0.36), vec3(0.68, 0.08, 0.5), smoothstep(0.0, 0.3, h));
	c = mix(c, vec3(1.0, 0.42, 0.08), smoothstep(0.25, 0.55, h));
	c = mix(c, vec3(1.0, 0.86, 0.3), smoothstep(0.5, 0.78, h));
	return mix(c, vec3(1.0, 0.99, 0.9), smoothstep(0.76, 1.0, h));
}
void fragment() {
	vec2 uv = (floor(SCREEN_UV * vec2(960.0, 540.0)) + 0.5) / vec2(960.0, 540.0);   // (a sensor is coarser than an eye)
	vec3 c = mix(texture(screen_tex, uv).rgb, texture(screen_tex, SCREEN_UV).rgb, 0.5);
	float body = clamp(min(c.r, c.b) - c.g * 1.4, 0.0, 1.0);
	float flame = smoothstep(0.55, 0.95, c.r) * smoothstep(0.12, 0.4, c.r - c.b) * step(c.b, c.g + 0.1);
	float heat = max(body, flame);
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	l = (1.0 - exp(-l * 2.8)) * 0.62;
	float n = fract(sin(dot(floor(SCREEN_UV * vec2(640.0, 360.0)) + floor(TIME * 20.0) * 5.3, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 cold = vec3(0.2, 0.42, 0.72) * l + vec3(0.006, 0.01, 0.028) + (n - 0.5) * 0.018;
	vec3 o = mix(cold, iron(heat), smoothstep(0.05, 0.13, heat));
	vec2 d = (SCREEN_UV - 0.5) * vec2(1.5, 1.0);
	o *= smoothstep(0.84, 0.46, length(d)) * (0.96 + 0.04 * sin(SCREEN_UV.y * 540.0));
	COLOR = vec4(o, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	screen.add_child(r)


static func _warm_mat() -> ShaderMaterial:
	if _mat:
		return _mat
	var head := "shader_type spatial;\nrender_mode unshaded, fog_disabled, shadows_disabled, %s;\ninstance uniform float heat = 0.8;\ninstance uniform float through = 0.0;\n"
	# warmest where it faces you, cooler round the edges
	var warm := "	float f = heat * mix(0.5, 1.0, pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.1));\n"
	var sh := Shader.new()
	sh.code = head % "cull_back" + "void fragment() {\n" + warm + "	ALBEDO = vec3(f * f * 0.62, 0.0, f * f * 0.62);\n}\n"
	# and the part of it behind leaves, grass or a bush: fainter (only when nothing solid is in the way: _see)
	var sh2 := Shader.new()
	sh2.code = head % "cull_back, blend_mix, depth_test_disabled, depth_draw_never" + """uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
void fragment() {
	if (through < 0.5) { discard; }
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float near = -p.z / p.w;
	if (-VERTEX.z < near + 0.25 || near < 1.3) { discard; }   // (nor through your own hands and gun)
""" + warm + "	f *= 0.72;\n	ALBEDO = vec3(f * f * 0.62, 0.0, f * f * 0.62);\n	ALPHA = 0.8;\n}\n"
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	var m2 := ShaderMaterial.new()
	m2.shader = sh2
	_mat.next_pass = m2
	return _mat


func set_on(v: bool) -> void:
	if v == on:
		return
	on = v
	screen.visible = v
	if v:
		_look()
	else:
		_unpaint()


func _process(delta: float) -> void:
	if game == null:
		return
	_t -= delta
	if _t <= 0.0:
		_t += 0.2
		_cool(0.2)
		if _t <= 0.0:
			_t = 0.2
	if on:
		_look(maxi(1, ceili(_all().size() * delta / 0.2)))


func _exit_tree() -> void:
	_unpaint()


## Bodies cool from when they fell, whether you're looking or not.
func _cool(dt: float) -> void:
	for cid in game.creatures:
		var c = game.creatures[cid]
		if is_instance_valid(c) and c.state == Creature.DEAD:
			_died[cid] = float(_died.get(cid, 0.0)) + dt
	for cid in _died.keys():
		if not game.creatures.has(cid):
			_died.erase(cid)
			_looked.erase(cid)


func warmth(c: Creature) -> float:
	var h := float(WARMTH.get(c.type, USUAL))
	if c.type == "witch" and c.state == Creature.DEAD:
		return 0.0
	if c.state == Creature.DEAD:
		h *= lerpf(1.0, COOL_TO, clampf(float(_died.get(c.cid, 0.0)) / COOL_SECS, 0.0, 1.0))
	if c.burning or c.burn_t > 0.0:
		h = 1.0
	return h


func _all() -> Array:
	return game.creatures.values() + game.players.values() + game.world.npcs.values()


## Paint what's warm: everyone at once, or the next `n` of them (so each gets a look about five times a second,
## and no frame has to do them all).
func _look(n: int = 9999) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var all := _all()
	for i in range(mini(n, all.size())):
		_next = (_next + 1) % all.size()
		var who = all[_next]
		if not is_instance_valid(who) or who.global_position.distance_to(eye) > FAR:
			continue
		if who is Creature:
			var c: Creature = who
			if c.model == null or not c.model.is_visible_in_tree():   # (only the top of a heap is drawn)
				continue
			if c.state == Creature.DEAD and n < 9999:      # a body lies still and cools slowly: once a second will do
				var now := Time.get_ticks_msec()
				if now - int(_looked.get(c.cid, -9999)) < 1000:
					continue
				_looked[c.cid] = now
			var tall := clampf(float(c.cfg["height"]), 0.3, 2.6) * (0.3 if c.state == Creature.DEAD else 0.6)
			var clear := _see(eye, c.global_position + Vector3.UP * maxf(tall, 0.35))
			_paint(c.model, warmth(c), clear)
			if is_instance_valid(c.butcher):   # (being skinned: these are the parts you see)
				_paint(c.butcher, warmth(c), clear)
		elif who is Player:
			if who.is_local:
				if who.vm.get("root") is Node3D:
					for h in (who.vm["root"] as Node3D).find_children("Hand*", "", true, false):
						_paint(h, 0.62, false)
						if h.has_node("Arm"):      # (your sleeves keep the heat in)
							_paint(h.get_node("Arm"), 0.36, false)
			elif who.body_root:
				_paint(who.body_root, USUAL, _see(eye, who.global_position + Vector3.UP * 1.2))
		elif who.is_visible_in_tree():
			_paint(who, USUAL, _see(eye, who.global_position + Vector3.UP * 1.2))


## Nothing solid between: then its heat comes through leaves and grass.
func _see(eye: Vector3, at: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(eye, at, GameData.L_WORLD | GameData.L_DOOR | GameData.L_GLASS)
	return game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _paint(root: Node3D, h: float, clear: bool) -> void:
	if h <= 0.01:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.has_meta("fur"):
			if mi.visible:
				mi.visible = false
				_hidden.append(mi)
			continue
		if mi.material_overlay != _warm_mat():
			_painted.append([mi, mi.material_overlay])
			mi.material_overlay = _warm_mat()
		mi.set_instance_shader_parameter("heat", h)
		mi.set_instance_shader_parameter("through", 1.0 if clear else 0.0)


func _unpaint() -> void:
	for e: Array in _painted:
		if is_instance_valid(e[0]) and (e[0] as MeshInstance3D).material_overlay == _mat:
			(e[0] as MeshInstance3D).material_overlay = e[1]
	for f in _hidden:
		if is_instance_valid(f):
			(f as MeshInstance3D).visible = true
	_painted.clear()
	_hidden.clear()
	# a body that was skinned, or fell, while it was on: its golden glow as it should be now
	if game and is_instance_valid(game):
		for cid in game.creatures:
			var c = game.creatures[cid]
			if is_instance_valid(c) and c.model:
				var g: bool = c._glowing
				c._glowing = not g
				c._set_glow(g)
