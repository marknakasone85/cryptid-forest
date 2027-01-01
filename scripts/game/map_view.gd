extends Control
## The Map tab (Tab > Map, or M): the whole valley drawn from the terrain itself (no picture files), with
## the river, roads, railway, buildings, signal fires and named places, plus where you are (an arrow), your
## friends, the yellow NEXT goal and every body still waiting to be skinned. North is up, like the compass.

const PLACES := {"town": "Hollow Creek", "station": "Big Laurel Station", "farm": "Pike Hollow Farm",
	"mine": "Old mine", "wreck": "Crash site", "hiker_camp": "Hikers' camp", "silas": "Silas's shack",
	"tunnel": "Tunnel", "tower_deck": "Water tower"}
const PLACES_GAP := {"town": "Cinder Gap Station", "company_town": "Company town", "mine": "No. 3 mine", "tipple": "Coal tipple", "lodge": "Opal's lodge",
	"fire_tower": "Fire tower", "hunt_cabin": "Hunting cabin", "ramshorn_sign": "Ramshorn Woods", "gap_farm": "Farm", "trapper": "Trapper's shack", "section_house": "Section house",
	"creek_trail_top": "Creek trail", "tunnel": "Tunnel", "far_tunnel": "Way home"}
const STANDS := "Deer stand"
const GOLD := Color(1.0, 0.82, 0.25)

var game
var _tex: ImageTexture
var _seed := -999999


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func open(g) -> void:
	game = g
	if _tex == null or _seed != int(game.campaign_seed):
		_build()
	queue_redraw()


func _process(_d: float) -> void:
	if is_visible_in_tree():
		queue_redraw()   # the arrow turns as you look round; NEXT pulses


## The ground, one pixel per 2 m of the terrain grid: green valley, dark forested slopes, grey peaks,
## blue water and pale clearings, shaded as if lit from the north-west so hills stand out.
func _build() -> void:
	var t: Terrain = game.world.terrain
	var n: int = t.n
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var half := Terrain.SIZE * 0.5
	var light := Vector3(-1.0, 1.5, -1.0).normalized()   # from the north-west, as maps are drawn
	for j in range(n):
		for i in range(n):
			var hw := t.heights[j * n + i]
			var h := hw - (Terrain.CINDER_LIFT if t.cinder() else 0.0)   # (Cinder Gap's valley sits higher)
			var c: Color
			if hw < Terrain.WATER - 0.05:
				c = Color(0.22, 0.42, 0.6)
			elif h < 8.0:
				c = Color(0.36, 0.48, 0.26)
			elif h < 30.0:
				c = Color(0.36, 0.48, 0.26).lerp(Color(0.16, 0.3, 0.16), (h - 8.0) / 22.0)
			elif h < 55.0:
				c = Color(0.16, 0.3, 0.16).lerp(Color(0.4, 0.38, 0.3), (h - 30.0) / 25.0)
			else:
				c = Color(0.4, 0.38, 0.3).lerp(Color(0.62, 0.6, 0.56), clampf((h - 55.0) / 25.0, 0.0, 1.0))
			var hx := t.heights[j * n + mini(i + 1, n - 1)] - t.heights[j * n + maxi(i - 1, 0)]
			var hz := t.heights[mini(j + 1, n - 1) * n + i] - t.heights[maxi(j - 1, 0) * n + i]
			var nrm := Vector3(-hx, 2.0 * Terrain.RES, -hz).normalized()
			var shade := clampf(nrm.dot(light), 0.0, 1.0)
			img.set_pixel(i, j, c * (0.55 + 0.6 * shade))
	# clearings (town, cabins, the farm) a paler meadow colour: only the pixels inside each one
	for pd in t.pads:
		var cpx := (Vector2(pd[0]) + Vector2(half, half)) / Terrain.RES
		var rr := float(pd[1]) / Terrain.RES
		for j in range(maxi(0, int(cpx.y - rr)), mini(n, int(cpx.y + rr) + 1)):
			for i in range(maxi(0, int(cpx.x - rr)), mini(n, int(cpx.x + rr) + 1)):
				if Vector2(i, j).distance_to(cpx) < rr and t.heights[j * n + i] >= Terrain.WATER:
					img.set_pixel(i, j, img.get_pixel(i, j).lerp(Color(0.62, 0.6, 0.4), 0.45))
	_tex = ImageTexture.create_from_image(img)
	_seed = int(game.campaign_seed)


func _map_rect() -> Rect2:
	var s := minf(size.x, size.y)
	return Rect2((size.x - s) * 0.5, (size.y - s) * 0.5, s, s)


func _px(p: Vector3) -> Vector2:
	var r := _map_rect()
	var half := Terrain.SIZE * 0.5
	return r.position + Vector2((p.x + half) / Terrain.SIZE, (p.z + half) / Terrain.SIZE) * r.size.x


func _text(at: Vector2, s: String, fs: int, col: Color, centered := true) -> void:
	var f := get_theme_default_font()
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := at - Vector2(w * 0.5 if centered else 0.0, 0.0)
	draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.85))
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw() -> void:
	if game == null or _tex == null:
		return
	var w = game.world
	var r := _map_rect()
	var k := r.size.x / Terrain.SIZE   # pixels per metre
	draw_texture_rect(_tex, r, false)
	draw_rect(r, Color(0.0, 0.0, 0.0, 0.6), false, 2.0)
	# roads and the railway
	for rd in w.terrain.roads:
		var a: Vector2 = rd[0]
		var b: Vector2 = rd[1]
		draw_line(_px(Vector3(a.x, 0, a.y)), _px(Vector3(b.x, 0, b.y)), Color(0.78, 0.68, 0.48), maxf(2.0, float(rd[2]) * k))
	if w.track_pts.size() > 1:
		var line := PackedVector2Array()
		for p in w.track_pts:
			if absf(p.x) < Terrain.SIZE * 0.5 and absf(p.z) < Terrain.SIZE * 0.5:
				line.append(_px(p))
		if line.size() > 1:
			draw_polyline(line, Color(0.12, 0.08, 0.06), 4.0)
			draw_polyline(line, Color(0.55, 0.5, 0.45), 1.5)
	if w.locations.has("bridge_a") and w.locations.has("bridge_b"):
		draw_line(_px(w.locations["bridge_a"]), _px(w.locations["bridge_b"]), Color(0.6, 0.42, 0.25), 4.0)
	# buildings
	for b in w.buildings:
		var bl: Building = b
		var pts := PackedVector2Array()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			pts.append(_px(bl.to_global(Vector3(c.x * bl.w * 0.5, 0.0, c.y * bl.d * 0.5))))
		draw_colored_polygon(pts, Color(0.45, 0.3, 0.2) if not bl.has_bed else Color(0.62, 0.4, 0.24))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.1, 0.06, 0.04), 1.0)
	# named places and cabins
	var places: Dictionary = PLACES_GAP if w.map == "cinder" else PLACES
	for id in places:
		if w.locations.has(id):
			_text(_px(w.locations[id]) + Vector2(0, -8), str(places[id]), 15, Color(1.0, 0.96, 0.86))
	for i in range(1, 4):
		for q: Array in [["creek_cabin_%d" % i, "Cabin"], ["tour_cabin_%d" % i, "Cabin"], ["deer_stand_%d" % i, STANDS]]:
			if w.map == "cinder" and w.locations.has(q[0]):
				_text(_px(w.locations[q[0]]) + Vector2(0, -8), q[1], 12, Color(0.95, 0.88, 0.75))
	for i in range(8):
		var cid := "cabin_%d" % i
		if w.locations.has(cid):
			_text(_px(w.locations[cid]) + Vector2(0, -8), "Cabin", 13, Color(0.95, 0.88, 0.75))
	# signal fires: orange once lit (and you can rest there), grey until then
	for bc in w.beacons:
		var bp := _px(bc["pos"])
		var lit := bool(bc["lit"])
		draw_circle(bp, 6.0, Color(0, 0, 0, 0.7))
		draw_circle(bp, 4.5, Color(1.0, 0.55, 0.15) if lit else Color(0.55, 0.55, 0.55))
		_text(bp + Vector2(0, 18), "Signal fire", 12, Color(1.0, 0.75, 0.45) if lit else Color(0.8, 0.8, 0.8))
	# bodies still waiting to be skinned
	for cid2 in game.creatures:
		var c: Creature = game.creatures[cid2]
		if c.state == Creature.DEAD and c.has_loot():
			var cp := _px(c.global_position)
			draw_circle(cp, 4.0, Color(0, 0, 0, 0.7))
			draw_circle(cp, 3.0, GOLD)
	# steel traps: a small steel ring (red while something is caught in it)
	for tp in game.traps.map_points():
		var trp := _px(tp[0])
		draw_circle(trp, 4.0, Color(0, 0, 0, 0.7))
		draw_arc(trp, 3.0, 0.0, TAU, 12, Color(0.95, 0.3, 0.25) if tp[1] else Color(0.8, 0.84, 0.9), 1.6)
	var t := Time.get_ticks_msec() / 1000.0
	# Granny Nell's cabin, once you know where she lives, and the side quest's purple dot
	if game.flags.has("nell_clue") and w.locations.has("nell_cabin"):
		_text(_px(w.locations["nell_cabin"]) + Vector2(0, -8), "Granny Nell's cabin", 13, Color(0.85, 0.75, 1.0))
	var ss: Dictionary = game.side_step()
	var sgoal: Vector3 = ss.get("pos", Vector3.INF)
	if sgoal != Vector3.INF:
		var sp := _px(sgoal)
		var sr := 6.0 + 2.0 * sin(t * 4.0 + 1.5)
		draw_circle(sp, sr + 2.0, Color(0, 0, 0, 0.6))
		draw_circle(sp, sr, Color(0.8, 0.66, 1.0, 0.9))
		_text(sp + Vector2(0, sr + 16.0), "SIDE QUEST", 13, Color(0.85, 0.75, 1.0))
	# the NEXT goal
	var ns: Dictionary = game.next_step()
	var goal: Vector3 = ns.get("pos", Vector3.INF)
	if goal != Vector3.INF:
		var gp := _px(goal)
		var pulse := 7.0 + 3.0 * sin(t * 4.0)
		draw_circle(gp, pulse + 2.0, Color(0, 0, 0, 0.6))
		draw_circle(gp, pulse, Color(1.0, 0.82, 0.25, 0.9))
		var dist := ""
		if game.local_player:
			dist = "  %d m" % int(Vector2(goal.x - game.local_player.global_position.x, goal.z - game.local_player.global_position.z).length())
		_text(gp + Vector2(pulse + 6.0, 5.0), "NEXT" + dist, 15, GOLD, false)   # beside the dot, clear of place names
	# friends, then you on top
	for pid in game.players:
		var pl: Player = game.players[pid]
		if pl == game.local_player:
			continue
		var pp := _px(pl.global_position)
		draw_circle(pp, 6.0, Color(0, 0, 0, 0.8))
		draw_circle(pp, 4.5, Net.player_color(int(pid)))
		_text(pp + Vector2(0, -10), Net.player_name(int(pid)), 13, Net.player_color(int(pid)))
	var me: Player = game.local_player
	if me:
		var c0 := _px(me.global_position)
		var fwd := -me.global_basis.z
		var d := Vector2(fwd.x, fwd.z).normalized() if Vector2(fwd.x, fwd.z).length() > 0.01 else Vector2(0, -1)
		var side := Vector2(-d.y, d.x)
		var tri := PackedVector2Array([c0 + d * 13.0, c0 - d * 8.0 + side * 8.0, c0 - d * 4.0, c0 - d * 8.0 - side * 8.0])
		var rim := PackedVector2Array([c0 + d * 16.0, c0 - d * 10.0 + side * 10.5, c0 - d * 5.0, c0 - d * 10.0 - side * 10.5])
		draw_colored_polygon(rim, Color(0, 0, 0, 0.85))
		draw_colored_polygon(tri, Color(1, 1, 1))
		_text(c0 + Vector2(0, 26), "You", 14, Color(1, 1, 1))
	# north and a scale bar
	var np := r.position + Vector2(22, 34)
	draw_colored_polygon(PackedVector2Array([np + Vector2(0, -16), np + Vector2(7, 2), np + Vector2(-7, 2)]), Color(1, 1, 1))
	_text(np + Vector2(0, 20), "N", 16, Color(1, 1, 1))
	var sb := r.position + Vector2(r.size.x - 20 - 100.0 * k, r.size.y - 18)
	draw_line(sb, sb + Vector2(100.0 * k, 0), Color(1, 1, 1), 3.0)
	_text(sb + Vector2(50.0 * k, -8), "100 m", 13, Color(1, 1, 1))
