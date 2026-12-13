extends RefCounted
## Cave layouts for scripts/game/deep.gd (preloaded, no class_name). A map has one "deep" level built from one
## of these: Hollow Creek's valley has the Deep Line, Cinder Gap's valley the cave under Cinder Gap.
##
## Everything is in metres from the layout's origin (world axes, no turn). Up is +y, so a floor at y = -8 is
## 8 m lower than the origin. The map puts the origin somewhere below its lowest ground (World.DEEP_Y), and
## everything below World.DEEP_TOP counts as "down there" (World.is_deep), so keep every ceiling under that.
##
## "pieces": [name, x0, x1, z0, z1, headroom, kind, extras (optional)]. Each piece is an axis-aligned box with
## its floor at extras.y (default 0). Pieces whose faces touch leave a doorway where their spaces overlap: a
## walkable doorway if the floors meet (creatures route through those), a ledge if one floor is much lower (a
## barrier stops anyone falling; players climb the ledges that have a ladder). Kinds:
##   room | line (brick railway) | gallery (timbered mine) | cave (natural, lumpy rock) | cage | stairs (carved
##   steps on a ramp) | squeeze (a tight crack) | pit (a drop nobody walks in) | bridge (a strip across a pit:
##   its floor is the pit's, you walk on extras.deck once it's built) | shaft (a ladder shaft) | water (deep
##   river: nobody walks in it; the boat floats on extras.water)
## extras:
##   y: floor height. ramp: "x" or "z", y1: floor height at the high-coordinate end (y is at the low end).
##   deck: walking height (bridge). water: the water's surface (water). region: draw region (one merged mesh
##   each, hidden when far away). lit: tour-light group (lit by the generator; "always" is lit from the start).
##   seal: a flag; the piece is closed off (a plug in each doorway) until the flag is set. small: only small
##   creatures fit through (the squeeze). huge: a big room (taller lumps, stalactites, columns).
##
## Other keys (all optional): "use" {spot: [standing spot, reach]}, "gas" [[x0, x1, z0, z1(, y0, y1)]],
## "hot" [[x0, x1, z0, z1, y0, y1]] (burning coal), "safe" [[x0, x1, z0, z1]] (always lit: monsters keep
## out), "crates" [spot], "entrances" {name: [cave spot, facing]}, "ladders" [[bottom, top, deck, out]],
## "iron" [[x0, z0, y0, x1, z1, y1]] (rails the dancing lights can't cross), "docks" [[x0, x1, z0, z1]]
## (gaps in the water's edge barrier where the boat ties up), "boat" {path, speed, points, half},
## "lights" {group: [pole spots]}, "columns" [[x, z, radius]], "light_order" [groups], "signs" [[text, spot, yaw, size, style]],
## "locations" {name: spot} (for --teleport / --face), "bridge" {planks}, "spots_off" [USE spots that start off].

const LAYOUTS := {
	# ------------------------------------------------------------------ Hollow Creek: the Deep Line
	# (v0.11-v0.13; every number as it was when it lived in deep.gd, so the robot checks still pass)
	"deep_line": {
		"pieces": [
			["lamp", -6.0, 6.0, -6.0, 6.0, 5.5, "room"],
			["cage", 6.0, 8.6, -1.4, 1.4, 3.0, "cage"],
			["south", -3.0, 3.0, 6.0, 25.0, 5.0, "line"],
			["main1", -3.0, 3.0, -36.0, -6.0, 5.0, "line"],
			["junc", -5.0, 5.0, -46.0, -36.0, 5.5, "room"],
			["gas", -3.0, 3.0, -84.0, -46.0, 5.0, "line"],
			["cavern", -14.0, 14.0, -110.0, -84.0, 9.0, "cave"],
			["north", -3.0, 3.0, -132.0, -110.0, 5.0, "line"],
			["gal1", -33.0, -5.0, -42.8, -39.2, 3.2, "gallery"],
			["g1", -39.0, -33.0, -44.0, -38.0, 3.6, "gallery"],
			["spur", -60.0, -39.0, -42.6, -39.4, 3.0, "gallery"],
			["gal2", -37.8, -34.2, -66.0, -44.0, 3.2, "gallery"],
			["lunch", -41.0, -31.0, -76.0, -66.0, 3.6, "room"],
			["gal3", -37.8, -34.2, -94.0, -76.0, 3.2, "gallery"],
			["g3", -39.0, -33.0, -100.0, -94.0, 3.6, "gallery"],
			["gal4", -33.0, -14.0, -98.8, -95.2, 3.2, "gallery"],
			# the branch up to the main line, west off the south line, behind a rockfall (Cryptid Forest 2 blows it
			# open). Listed last so every piece above keeps its number. Nothing goes there while it's sealed.
			["south2", -34.0, -3.0, 9.0, 15.0, 5.0, "line"],
		],
		"sealed_piece": "south2",
		"gas": [[-3.0, 3.0, -74.0, -56.0]],   # bad air on the line between the junction and the cavern
		"safe": [[-6.0, 8.6, -6.0, 6.0]],     # the lamp room and its cage
		# Things you press E on: what -> [standing spot, reach]
		"use": {
			"lift_up": [Vector3(7.3, 0.0, 0.0), 1.5],
			"headlamp": [Vector3(-4.9, 0.0, -3.0), 1.7],
			"canary": [Vector3(-4.9, 0.0, 1.5), 1.7],
			"chalk": [Vector3(-4.7, 0.0, 4.4), 1.7],
			"phone": [Vector3(4.9, 0.0, -3.6), 1.6],
			"note": [Vector3(-39.6, 0.0, -71.0), 1.8],
			"cap": [Vector3(1.2, 0.0, -126.6), 1.9],
			"rockfall": [Vector3(-1.3, 0.0, 12.0), 2.0],
		},
		"crates": [Vector3(10.0, 0.0, -88.5), Vector3(-10.5, 0.0, -101.0), Vector3(-54.0, 0.0, -40.8), Vector3(-38.6, 0.0, -73.6)],
	},

	# ------------------------------------------------------------------ Cinder Gap: the cave under the town
	# Three parts that don't join on foot (the story moves between them by the boat and the entrances):
	#   the tour cave: the entrance hall (the "tour" door from the Cavern Tours lodge, the generator), the big
	#     stairs, the Ballroom, the Long Hall, the tight squeeze, the Pit (the rope bridge), a ladder shaft down
	#     to the boat landing, and a ramp from the Ballroom down to the river overlook;
	#   the river: the Whispering River from the landing to the far beach (the boat), the "sinkhole" up to the
	#     woods, and Danny's hidden passage (sealed until "danny_open");
	#   the old coal workings, still burning: the "mine" shaft from the mine office, timbered galleries, the
	#     incline, the burning seam, the Breakthrough into the natural cave, and the knockers' hall at the bottom.
	# Origin: the middle of the entrance hall's floor. Spread: x -122..104, z -10..144, floors from y 0 down to
	# y -30 (the knockers' hall), the highest ceiling at y +8 (the Ballroom).
	"cinder": {
		"pieces": [
			# the tour cave, upper level (y 0) and the tour level (y -8)
			["entry", -7.0, 7.0, -6.0, 6.0, 6.0, "room", {"region": "top", "lit": "always"}],
			["stairs", -3.0, 3.0, 6.0, 30.0, 5.0, "stairs", {"y": 0.0, "y1": -8.0, "ramp": "z", "region": "top", "lit": "stairs"}],
			["ballroom", -26.0, 26.0, 30.0, 70.0, 16.0, "cave", {"y": -8.0, "region": "ballroom", "lit": "ballroom", "huge": true}],
			["longhall", -66.0, -26.0, 44.0, 50.0, 6.0, "cave", {"y": -8.0, "region": "longhall", "lit": "longhall"}],
			["neck_e", -70.0, -66.0, 45.5, 48.5, 3.0, "cave", {"y": -8.0, "region": "longhall"}],
			["squeeze", -80.0, -70.0, 46.575, 47.425, 1.95, "squeeze", {"y": -8.0, "region": "pit", "small": true}],
			["neck_w", -84.0, -80.0, 45.5, 48.5, 3.0, "cave", {"y": -8.0, "region": "pit"}],
			["pit_e", -96.0, -84.0, 38.0, 56.0, 9.0, "cave", {"y": -8.0, "region": "pit", "lit": "pit"}],
			["pit_n", -104.0, -96.0, 38.0, 46.0, 21.0, "pit", {"y": -20.0, "region": "pit"}],
			["bridge", -104.0, -96.0, 46.0, 48.0, 21.0, "bridge", {"y": -20.0, "deck": -8.0, "region": "pit", "seal": "cave_bridge"}],
			["pit_s", -104.0, -96.0, 48.0, 56.0, 21.0, "pit", {"y": -20.0, "region": "pit"}],
			["pit_w", -116.0, -104.0, 38.0, 56.0, 9.0, "cave", {"y": -8.0, "region": "pit", "lit": "pit"}],
			["shaft", -122.0, -116.0, 44.0, 50.0, 19.0, "shaft", {"y": -18.0, "region": "pit"}],
			# down at the river (y -18)
			["riverpass", -121.0, -117.0, 50.0, 66.0, 4.0, "cave", {"y": -18.0, "region": "river"}],
			["riverpass2", -121.0, -70.0, 66.0, 70.0, 4.0, "cave", {"y": -18.0, "region": "river"}],
			["landing", -78.0, -62.0, 70.0, 80.0, 7.0, "cave", {"y": -18.0, "region": "river", "lit": "river"}],
			["river1", -82.0, -30.0, 80.0, 88.0, 10.0, "water", {"y": -21.0, "water": -18.5, "region": "river"}],
			["river2", -30.0, -22.0, 80.0, 112.0, 10.0, "water", {"y": -21.0, "water": -18.5, "region": "river"}],
			["river3", -22.0, 30.0, 104.0, 112.0, 10.0, "water", {"y": -21.0, "water": -18.5, "region": "river"}],
			["riverramp", 10.0, 16.0, 70.0, 96.0, 5.0, "cave", {"y": -8.0, "y1": -18.0, "ramp": "z", "region": "river"}],
			["overlook", 4.0, 24.0, 96.0, 104.0, 8.0, "cave", {"y": -18.0, "region": "river", "lit": "river"}],
			["river4", 30.0, 38.0, 104.0, 130.0, 10.0, "water", {"y": -21.0, "water": -18.5, "region": "beach"}],
			["river5", 38.0, 74.0, 122.0, 130.0, 10.0, "water", {"y": -21.0, "water": -18.5, "region": "beach"}],
			["beach", 44.0, 66.0, 130.0, 142.0, 7.0, "cave", {"y": -18.0, "region": "beach"}],
			["danny", 66.0, 84.0, 134.0, 137.0, 2.6, "cave", {"y": -18.0, "region": "beach", "seal": "danny_open"}],
			["danny_room", 84.0, 96.0, 128.0, 144.0, 6.0, "cave", {"y": -18.0, "region": "beach"}],
			# the old coal workings (y -10 down to -20), the Breakthrough, and the knockers' hall (y -30)
			["mine_foot", 40.0, 52.0, -10.0, 2.0, 4.0, "gallery", {"y": -10.0, "region": "workings"}],
			["w_gal1", 52.0, 92.0, -6.2, -2.8, 3.2, "gallery", {"y": -10.0, "region": "workings"}],
			["w_turn", 92.0, 98.0, -8.0, 0.0, 3.6, "gallery", {"y": -10.0, "region": "workings"}],
			["w_incline", 93.3, 96.7, 0.0, 30.0, 3.2, "gallery", {"y": -10.0, "y1": -20.0, "ramp": "z", "region": "workings"}],
			["w_seam", 86.0, 104.0, 30.0, 44.0, 4.5, "gallery", {"y": -20.0, "region": "workings"}],
			["w_gal2", 64.0, 86.0, 35.3, 38.7, 3.2, "gallery", {"y": -20.0, "region": "workings"}],
			["breakthrough", 50.0, 64.0, 30.0, 46.0, 7.0, "cave", {"y": -20.0, "region": "workings"}],
			["hall_ramp", 54.0, 60.0, 46.0, 72.0, 5.0, "cave", {"y": -20.0, "y1": -30.0, "ramp": "z", "region": "hall"}],
			["hall", 34.0, 82.0, 72.0, 102.0, 14.0, "cave", {"y": -30.0, "region": "hall", "huge": true}],
		],
		"use": {
			"generator": [Vector3(4.6, 0.0, -3.6), 1.8],
			"pit_bridge": [Vector3(-94.8, -8.0, 47.0), 2.0],
			"boat": [Vector3(-70.0, -18.0, 78.4), 2.4],
			"notebook_page": [Vector3(-112.5, -8.0, 52.5), 1.7],
			"newspaper": [Vector3(47.5, -18.0, 139.6), 1.7],
			"danny_lights": [Vector3(64.8, -18.0, 135.5), 1.8],
			"breakthrough": [Vector3(55.5, -20.0, 38.0), 2.0],
			"bread_table": [Vector3(58.0, -30.0, 90.6), 1.8],
			"wade": [Vector3(66.0, -30.0, 96.5), 1.8],
		},
		"spots_off": ["wade", "danny_lights"],   # off until the story switches them on
		"entrances": {
			"tour": [Vector3(0.0, 0.0, -4.6), Vector3(0.0, 0.0, 1.0)],
			"sinkhole": [Vector3(60.0, -18.0, 139.8), Vector3(0.0, 0.0, -1.0)],
			"mine": [Vector3(43.0, -10.0, -8.4), Vector3(1.0, 0.0, 0.0)],
		},
		"ladders": [
			# up the shaft's east wall to the Pit's west bank: [bottom, top, deck, out (from the rungs to the climber)]
			[Vector3(-116.0, -18.0, 47.0), Vector3(-116.0, -7.8, 47.0), Vector3(-115.35, -7.84, 47.0), Vector3(-1.0, 0.0, 0.0)],
		],
		"gas": [[68.0, 80.0, 35.3, 38.7, -21.0, -15.0], [86.0, 92.0, 38.0, 44.0, -21.0, -14.5]],
		"hot": [[98.5, 104.0, 30.0, 44.0, -21.0, -14.5]],
		"crates": [Vector3(20.0, -8.0, 36.0), Vector3(-113.5, -8.0, 40.5), Vector3(96.5, -10.0, -6.8), Vector3(92.0, -18.0, 141.0)],
		"iron": [
			[52.5, -4.5, -10.0, 91.5, -4.5, -10.0],
			[95.0, 0.5, -10.0, 95.0, 29.5, -20.0],
			[86.0, 37.0, -20.0, 64.0, 37.0, -20.0],
			[64.0, 37.0, -20.0, 57.0, 40.0, -20.0],
			[57.0, 40.0, -20.0, 57.0, 46.0, -20.0],
			[57.0, 46.0, -20.0, 57.0, 72.0, -30.0],
			[57.0, 72.0, -30.0, 57.0, 100.0, -30.0],
		],
		"docks": [[-74.0, -66.0, 79.0, 81.5], [50.0, 60.0, 128.5, 131.0]],
		"boat": {
			# the boat's middle, along the Whispering River from the landing to the far beach
			"path": [Vector2(-70.0, 81.3), Vector2(-62.0, 83.6), Vector2(-31.0, 84.0), Vector2(-27.5, 85.8), Vector2(-26.0, 90.0),
				Vector2(-26.0, 103.0), Vector2(-24.2, 107.2), Vector2(-20.0, 108.0), Vector2(28.0, 108.0), Vector2(32.6, 109.6),
				Vector2(34.0, 114.0), Vector2(34.0, 121.5), Vector2(35.8, 125.4), Vector2(40.0, 126.2), Vector2(50.0, 128.0), Vector2(55.0, 128.7)],
			"speed": 3.5,
			"half": Vector2(1.05, 2.8),   # half width, half length
			"water": -18.5,
			# named spots along the ride (0..1): the story hears them (deep.boat_point)
			"points": {"fish": 0.08, "knockers": 0.3, "overlook": 0.55, "rawhead": 0.68, "sump": 0.9},
		},
		"bridge": {"planks": 4},
		# rock columns [x, z, radius], clear of the straight ways between the doorways
		"columns": [[16.0, 40.0, 1.3], [-16.0, 62.0, 1.6], [20.0, 56.0, 1.1], [-19.0, 35.5, 0.9], [44.0, 80.0, 1.4], [74.0, 82.0, 1.2], [42.0, 96.0, 1.6]],
		"lights": {
			"stairs": [Vector3(2.3, 0.0, 12.0), Vector3(-2.3, 0.0, 23.0)],
			"ballroom": [Vector3(-12.0, -8.0, 37.0), Vector3(13.0, -8.0, 47.0), Vector3(-6.0, -8.0, 60.0), Vector3(18.0, -8.0, 64.0)],
			"longhall": [Vector3(-34.0, -8.0, 45.0), Vector3(-48.0, -8.0, 49.0), Vector3(-62.0, -8.0, 45.0)],
			"pit": [Vector3(-85.0, -8.0, 41.0), Vector3(-85.0, -8.0, 53.0), Vector3(-115.0, -8.0, 40.0)],
			"river": [Vector3(-77.0, -18.0, 71.0), Vector3(23.0, -18.0, 97.0)],
		},
		"light_order": ["stairs", "ballroom", "longhall", "pit", "river"],
		"signs": [
			["CINDER GAP CAVERN TOURS", Vector3(-6.95, 3.7, 0.0), PI * 0.5, 0.34, "tour"],
			["EST. 1924  ·  LANTERN TOURS DAILY", Vector3(-6.95, 3.15, 0.0), PI * 0.5, 0.14, "tour"],
			["THIS WAY TO THE BIG STAIRS", Vector3(4.6, 2.7, 5.95), PI, 0.16, "tour"],
			["TOUR EXIT  (UP TO THE LODGE)", Vector3(-3.2, 2.7, -5.95), 0.0, 0.14, "tour"],
			["THE BALLROOM", Vector3(7.0, -4.4, 30.05), 0.0, 0.32, "tour"],
			["THE LONG HALL  >", Vector3(-25.95, -5.0, 41.5), PI * 0.5, 0.2, "tour"],
			["TO THE RIVER  >", Vector3(17.2, -5.2, 69.95), PI, 0.18, "tour"],
			["TIGHT SQUEEZE", Vector3(-65.95, -4.4, 47.0), PI * 0.5, 0.18, "chalk"],
			["TURN BACK!", Vector3(-40.0, -6.0, 49.95), PI, 0.16, "chalk"],
			["THE PIT", Vector3(-84.05, -5.2, 42.0), -PI * 0.5, 0.3, "tour"],
			["KEEP BACK FROM THE EDGE", Vector3(-84.05, -5.8, 42.0), -PI * 0.5, 0.12, "tour"],
			["WHISPERING RIVER", Vector3(-77.95, -15.4, 75.0), PI * 0.5, 0.26, "tour"],
			["TOUR BOAT LANDING", Vector3(-77.95, -16.0, 75.0), PI * 0.5, 0.14, "tour"],
			["OVERLOOK", Vector3(4.05, -15.6, 100.0), PI * 0.5, 0.22, "tour"],
			["X", Vector3(65.95, -16.4, 140.0), -PI * 0.5, 0.3, "chalk"],
			["C.G. COAL CO.  No. 4 SEAM", Vector3(86.05, -17.6, 32.5), PI * 0.5, 0.16, "paint"],
			["DANGER  FIRE  KEEP OUT", Vector3(103.95, -17.4, 37.0), -PI * 0.5, 0.16, "paint"],
			["NO OPEN FLAMES", Vector3(80.0, -17.6, 38.65), PI, 0.13, "paint"],
			["MINE SHAFT  UP", Vector3(40.05, -7.8, -4.0), PI * 0.5, 0.18, "paint"],
			["C.G. COAL CO.  KEEP OUT", Vector3(50.05, -16.0, 40.0), PI * 0.5, 0.18, "paint"],
			["THIS WAY  >", Vector3(63.95, -17.0, 44.0), -PI * 0.5, 0.14, "chalk"],
		],
		"locations": {
			"cave_entry": Vector3(-1.5, 0.0, 2.0),
			"cave_stairs": Vector3(0.0, -4.0, 18.0),
			"cave_ballroom": Vector3(0.0, -8.0, 50.0),
			"cave_longhall": Vector3(-46.0, -8.0, 47.0),
			"cave_squeeze": Vector3(-68.0, -8.0, 47.0),
			"cave_pit_e": Vector3(-90.0, -8.0, 47.0),
			"cave_pit_w": Vector3(-110.0, -8.0, 47.0),
			"cave_shaft": Vector3(-119.0, -18.0, 47.0),
			"cave_landing": Vector3(-70.0, -18.0, 75.0),
			"cave_overlook": Vector3(14.0, -18.0, 100.0),
			"cave_beach": Vector3(55.0, -18.0, 136.0),
			"cave_danny": Vector3(90.0, -18.0, 136.0),
			"cave_workings": Vector3(46.0, -10.0, -4.0),
			"cave_seam": Vector3(95.0, -20.0, 37.0),
			"cave_gas": Vector3(74.0, -20.0, 37.0),
			"cave_breakthrough": Vector3(57.0, -20.0, 38.0),
			"cave_hall": Vector3(58.0, -30.0, 86.0),
		},
	},
}


static func get_layout(id: String) -> Dictionary:
	return LAYOUTS.get(id, {})
