class_name GameData
extends RefCounted
## Every tunable number in the game: weapons, armor, items, prices, recipes, skills and creatures.
## Add an entry here and the rest of the game picks it up.

const MAX_PLAYERS := 8
const GAME_VERSION := "0.21.1"   # both computers need the same version to play together
## Shown on the main menu under the version, so you can see at a glance which update you have.
const WHATS_NEW := "New: Hank has a thermal scope helmet, what you shoot waits until morning, and you carry on right where you stood."
const WHATS_NEW_2 := "New: a thermal scope helmet at Hank's, bodies that wait for you, and a bed, searchlight and siren in the fire tower!"

# Collision layers (bit values).
const L_WORLD := 1
const L_PLAYER := 2
const L_BARRIER := 4   # invisible walls only creatures bump into (doorways, town edge)
const L_CREATURE := 8
const L_GLASS := 16
const L_DOOR := 32
const L_RAIL := 64   # rope rails, rail fences: you can't walk through them, but shots, throws and looks go through

const PLAYER_COLORS := [
	Color(0.91, 0.77, 0.28), Color(0.37, 0.72, 0.9), Color(0.9, 0.4, 0.37), Color(0.48, 0.88, 0.48),
	Color(0.76, 0.55, 0.91), Color(0.94, 0.63, 0.31), Color(0.38, 0.88, 0.78), Color(0.91, 0.44, 0.69),
]

# ---------------------------------------------------------------- weapons
# kind: melee | gun | bow | torch.  Damage is per hit / per pellet.
# noise: how far (m) monsters hear it.  spread values are radians.
const WEAPONS := {
	"knife": {"name": "Hunting Knife", "kind": "melee", "damage": 24.0, "rate": 0.42, "range": 2.0,
		"noise": 2.0, "price": 0, "desc": "Skins game. Quiet. Always on your belt."},
	"hatchet": {"name": "Hatchet", "kind": "melee", "damage": 38.0, "rate": 0.7, "range": 2.3,
		"noise": 3.0, "price": 45, "desc": "Heavy chop. Good against small things that bite."},
	"spear": {"name": "Hunting Spear", "kind": "melee", "damage": 46.0, "rate": 0.95, "range": 3.0,
		"noise": 2.0, "price": 0, "desc": "Crafted. Long reach keeps teeth away from you."},
	"torch": {"name": "Torch", "kind": "torch", "damage": 14.0, "rate": 0.8, "range": 2.2,
		"noise": 1.0, "price": 0, "burn": 150.0, "desc": "Crafted. Fire. Everything out there hates fire."},
	"revolver": {"name": ".357 Revolver", "kind": "gun", "ammo": "ammo_357", "damage": 48.0, "pellets": 1,
		"mag": 6, "rate": 0.32, "reload": 2.3, "reload_each": false, "hip_spread": 0.03, "ads_spread": 0.005,
		"recoil": 0.05, "ads_fov": 56.0, "range": 80.0, "noise": 75.0, "price": 220,
		"desc": "Six rounds of .357 Magnum. Kicks hard, hits hard."},
	"shotgun": {"name": "Pump Shotgun", "kind": "gun", "ammo": "ammo_12ga", "damage": 12.0, "pellets": 9,
		"mag": 5, "rate": 0.85, "reload": 0.55, "reload_each": true, "hip_spread": 0.065, "ads_spread": 0.045,
		"recoil": 0.1, "ads_fov": 60.0, "range": 35.0, "noise": 85.0, "price": 380,
		"desc": "12 gauge, pump action. Loads one shell at a time. Devastating up close."},
	"rifle": {"name": "Bolt-Action Rifle", "kind": "gun", "ammo": "ammo_3006", "damage": 125.0, "pellets": 1,
		"mag": 5, "rate": 1.35, "reload": 3.0, "reload_each": false, "hip_spread": 0.025, "ads_spread": 0.0012,
		"recoil": 0.12, "ads_fov": 22.0, "range": 250.0, "noise": 95.0, "price": 560, "scope": true,
		"desc": ".30-06 with a 4x scope: right click (two-finger click) or Q to look through it. Hits hard and far. Aim for the head."},
	# Grandpa Pruitt's: the only gun that hurts the Hollow Witch (silver: "silver": true)
	"derringer": {"name": "Silver Derringer", "kind": "gun", "ammo": "ammo_silver", "damage": 55.0, "pellets": 1,
		"mag": 2, "rate": 0.45, "reload": 2.0, "reload_each": false, "hip_spread": 0.035, "ads_spread": 0.008,
		"recoil": 0.06, "ads_fov": 58.0, "range": 45.0, "noise": 55.0, "price": 150, "silver": true,
		"desc": "Two shots of silver. The only thing that hurts the Hollow Witch. Hank sells silver bullets, or melt a silver dollar at a workbench."},
	"bow": {"name": "Recurve Bow", "kind": "bow", "ammo": "arrows", "damage": 85.0, "pellets": 1,
		"mag": 1, "rate": 0.4, "reload": 0.0, "hip_spread": 0.02, "ads_spread": 0.004, "recoil": 0.02,
		"ads_fov": 60.0, "range": 90.0, "noise": 4.0, "price": 90, "draw_time": 0.9,
		"desc": "Silent. Hold to draw, release to loose. Mae sells it, or make one at a workbench."},
	# ---- Cryptid Forest 2 only (WEAPON_ORDER_2): never in Part 1's order, shops or loot
	# The miner's pick: a heavy, slow swing that's also a tool (Player.has_tool("pick")); it sparks on rock.
	"pick": {"name": "Miner's Pick", "kind": "melee", "damage": 60.0, "rate": 1.15, "range": 2.4,
		"noise": 6.0, "price": 110, "tool": true,
		"desc": "A heavy swing that hits hard. Also a tool: breaks rubble and digs coal."},
	# .30-30 lever-action: six rounds loaded one at a time, quicker than the bolt-action, a good iron sight.
	"lever": {"name": "Lever-Action Rifle", "kind": "gun", "ammo": "ammo_3030", "damage": 95.0, "pellets": 1,
		"mag": 6, "rate": 0.55, "reload": 0.5, "reload_each": true, "hip_spread": 0.022, "ads_spread": 0.0018,
		"recoil": 0.09, "ads_fov": 48.0, "range": 180.0, "noise": 90.0, "price": 420, "cycle_snd": "lever",
		"desc": "Six .30-30 rounds, loaded one at a time. Quicker than the bolt-action, with good iron sights."},
	# The crossbow: slow to crank, strong and silent. Its glow bolts ("bolt": arrow-like ammo) stick and glow
	# (gear.gd), and skinning a kill gives them back like arrows.
	"crossbow": {"name": "Crossbow", "kind": "gun", "bolt": true, "ammo": "glow_bolts", "damage": 120.0, "pellets": 1,
		"mag": 1, "rate": 0.5, "reload": 2.4, "reload_each": false, "hip_spread": 0.014, "ads_spread": 0.002,
		"recoil": 0.03, "ads_fov": 50.0, "range": 110.0, "noise": 3.0, "price": 320, "reload_snd": "crank",
		"desc": "Strong and silent, but slow to crank. Its glow bolts light up where they stick."},
	# The searchlight: held in your hands like the torch. Very bright and narrow, eats batteries.
	"searchlight": {"name": "Searchlight", "kind": "lamp", "damage": 0.0, "rate": 0.25, "range": 70.0,
		"noise": 0.0, "price": 160,
		"desc": "A huge, bright lamp. Click to switch it on or off. It eats batteries fast."},
}
const WEAPON_ORDER := ["knife", "hatchet", "spear", "torch", "revolver", "shotgun", "rifle", "bow", "derringer"]
## Cryptid Forest 2's new weapons and their number keys. 0 is the pick's own key; the others share a key with
## the weapon they're like, and pressing that key again swaps between the two (4 torch / searchlight,
## 7 bolt-action / lever-action, 8 bow / crossbow). Part 1's keys never change.
const WEAPON_ORDER_2 := ["pick", "lever", "crossbow", "searchlight"]
const WEAPON_KEYS_2 := {"pick": 0, "lever": 7, "crossbow": 8, "searchlight": 4}
## A bullet, a shotgun pellet or an arrow in the head does this many times the damage. With the rifle,
## two head shots stop a wendigo or Bigfoot on Easy for the first several days (monsters get tougher each day
## and with more players; on day 1 alone, one stops a wendigo).
const HEAD_SHOT := 3.0


## Every weapon has its own number key that never changes: 1 knife ... 5 revolver ... 8 bow.
static func weapon_key(id: String) -> int:
	if WEAPON_KEYS_2.has(id):
		return int(WEAPON_KEYS_2[id])
	return WEAPON_ORDER.find(id) + 1


## The weapons in this game, in number-key order (the weapon bar, the mouse wheel, the guide): Part 1's nine, and in
## Cryptid Forest 2 each new one right after the weapon that shares its key, with the pick (0) last.
static func weapon_order() -> Array:
	if not Settings.part2:
		return WEAPON_ORDER
	var out: Array = []
	for w in WEAPON_ORDER:
		out.append(w)
		for w2 in WEAPON_ORDER_2:
			if int(WEAPON_KEYS_2[w2]) == weapon_key(str(w)):
				out.append(w2)
	for w2 in WEAPON_ORDER_2:
		if not out.has(w2):
			out.append(w2)
	return out


## The weapons a number key holds (0-9), in the order pressing it again goes through them.
static func weapons_on_key(k: int) -> Array:
	var out: Array = []
	for w in weapon_order():
		if weapon_key(str(w)) == k:
			out.append(w)
	return out

# ---------------------------------------------------------------- armor
const ARMORS := {
	"canvas": {"name": "Canvas Jacket", "reduction": 0.08, "speed": 1.0, "price": 0, "level": 1,
		"color": Color(0.42, 0.36, 0.22)},
	"duster": {"name": "Leather Duster", "reduction": 0.2, "speed": 1.0, "price": 160, "level": 1,
		"color": Color(0.3, 0.18, 0.1)},
	"kevlar": {"name": "Kevlar Vest", "reduction": 0.35, "speed": 0.95, "price": 480, "level": 3,
		"color": Color(0.16, 0.18, 0.15)},
}
const ARMOR_ORDER := ["canvas", "duster", "kevlar"]

# ---------------------------------------------------------------- items
# use: what happens when you use it from the inventory.
const ITEMS := {
	"ammo_357": {"name": ".357 rounds", "sell": 1},
	"ammo_12ga": {"name": "12ga shells", "sell": 1},
	"ammo_3006": {"name": ".30-06 rounds", "sell": 2},
	"arrows": {"name": "Arrows", "sell": 1},
	"ammo_silver": {"name": "Silver bullets", "sell": 4},
	"silver_coin": {"name": "Silver dollar", "sell": 10},
	"battery": {"name": "Battery", "sell": 2, "use": "battery"},
	"medkit": {"name": "First-aid kit", "sell": 15, "use": "heal", "amount": 55.0},
	"bandage": {"name": "Bandage", "sell": 3, "use": "heal", "amount": 22.0},
	"flare": {"name": "Road flare", "sell": 5},
	"molotov": {"name": "Molotov cocktail", "sell": 6},
	"beans": {"name": "Canned beans", "sell": 2, "use": "eat", "food": 35.0, "heal": 4.0},
	"jerky": {"name": "Beef jerky", "sell": 3, "use": "eat", "food": 22.0, "heal": 6.0, "thirst": -8.0},
	"raw_meat": {"name": "Raw meat", "sell": 5, "use": "eat", "food": 14.0, "heal": -4.0},
	"cooked_meat": {"name": "Cooked meat", "sell": 9, "use": "eat", "food": 38.0, "heal": 16.0},
	"water_bottle": {"name": "Bottled water", "sell": 2, "use": "drink", "water": 45.0},
	"lamp_oil": {"name": "Lamp oil", "sell": 6},
	"wood": {"name": "Wood", "sell": 1},
	"cloth": {"name": "Cloth", "sell": 1},
	"scrap": {"name": "Scrap metal", "sell": 2},
	"fur_squirrel": {"name": "Squirrel fur", "sell": 8, "trophy": true},
	"hide_deer": {"name": "Deer hide", "sell": 32, "trophy": true},
	"pelt_bobcat": {"name": "Bobcat pelt", "sell": 48, "trophy": true},
	"pelt_bear": {"name": "Bear pelt", "sell": 130, "trophy": true},
	"pelt_coyote": {"name": "Coyote pelt", "sell": 30, "trophy": true},
	"hide_chupacabra": {"name": "Chupacabra hide", "sell": 150, "trophy": true},
	"dwarf_pick": {"name": "Dwarf's pick", "sell": 26, "trophy": true},
	"fairy_dust": {"name": "Fairy dust", "sell": 34, "trophy": true},
	"antler_wendigo": {"name": "Wendigo antler", "sell": 320, "trophy": true},
	"hair_bigfoot": {"name": "Bigfoot hair", "sell": 260, "trophy": true},
	"hide_witch": {"name": "White deer hide", "sell": 400, "trophy": true},
	"hide_grafton": {"name": "Grafton Monster's white hide", "sell": 180, "trophy": true},
	"wool": {"name": "Sheepsquatch wool", "sell": 120, "trophy": true},            # Cryptid Forest 2
	"snally_scale": {"name": "Snallygaster scale", "sell": 450, "trophy": true},   # Cryptid Forest 2
	"journal": {"name": "Torn journal", "sell": 0, "quest": true},
	# gear: bought once at Hank's, never sold
	"goggles": {"name": "Night-vision goggles", "sell": 0, "price": 200,
		"desc": "See in the dark without a light, so the monsters don't see you coming. Press N when it's dark."},
	"scope_helmet": {"name": "Four-eye scope helmet", "sell": 0, "price": 1000, "surplus": true,
		"desc": "Press N: helmet on (10% less damage), again: night vision, again: thermal, again: off."},
	"alien_tech": {"name": "Alien gizmo", "sell": 90, "trophy": true},
	"moth_scale": {"name": "Mothman wing scale", "sell": 200, "trophy": true},
	"coal": {"name": "Coal", "sell": 1},
	"rail_map": {"name": "Pilot's map", "sell": 0, "quest": true},
	"bread": {"name": "Loaf of bread", "sell": 0, "quest": true},
	"toolbox": {"name": "Engine toolbox", "sell": 0, "quest": true},
	"brass_valve": {"name": "Brass steam valve", "sell": 0, "quest": true},
	"lunchbox": {"name": "Old lunchbox (D. Pruitt)", "sell": 0, "quest": true},
	"witch_skin": {"name": "The witch's white doe skin", "sell": 0, "quest": true},
	"tailypo_tail": {"name": "The Tailypo's long tail", "sell": 0, "quest": true},
	"claw_hidebehind": {"name": "Hidebehind's twig finger", "sell": 55, "trophy": true},
	"trap": {"name": "Steel trap", "sell": 8, "use": "trap",
		"desc": "Press Y to set it on the ground in front of you. A monster that steps on it is stuck for a few seconds. Look at it and tap E to pick it up."},
	# the Deep Line (Part 2 preview)
	"pelt_bladenboro": {"name": "Black cat pelt (the Beast of Bladenboro)", "sell": 90, "trophy": true},
	"headlamp": {"name": "Miner's headlamp", "sell": 0,
		"desc": "From the Deep Line's lamp room. Your flashlight is a headlamp now: a wider beam, and batteries last twice as long."},
	"canary": {"name": "Pip the canary (in a cage)", "sell": 0,
		"desc": "Pip sings while the air is good. If Pip goes quiet down the mine, the air is bad: no fire, and get out."},
	"chalk": {"name": "Chalk", "sell": 0,
		"desc": "Press X to draw a glowing arrow on the ground the way you're looking, so you can find your way back. Everyone sees it."},
	# Cryptid Forest 2
	"dynamite": {"name": "Dynamite", "sell": 0, "quest": true,
		"desc": "From Hank. For the rockfall at the south end of the Deep Line: press E there to light it, then RUN."},
	"gate_key": {"name": "Key to the Deep Line's iron gate", "sell": 0, "quest": true,
		"desc": "From Ruth's granddad's logbook. It opens the iron gate at the north end of the Deep Line."},
	# Cryptid Forest 2, Cinder Gap (story items)
	"wade_knife": {"name": "Wade's hunting knife", "sell": 0, "quest": true,
		"desc": "Earl gave it to Wade. Found in Cinder Gap's company store."},
	"tour_key": {"name": "Key to the cave stair house", "sell": 0, "quest": true,
		"desc": "Opal's key. It opens the stair house by her lodge, over the big stairs down into the cave."},
	"plank": {"name": "Plank", "sell": 1,
		"desc": "A good stout plank. For bridges, boats and broken trestles."},
	"oars": {"name": "Oars", "sell": 0, "quest": true, "desc": "For the old tour boat."},
	"boat_lantern": {"name": "Boat lantern", "sell": 0, "quest": true, "desc": "From Mae. For the old tour boat."},
	"pitch": {"name": "Tar", "sell": 0, "quest": true, "desc": "From Hank. To patch the hole in the old tour boat."},
	"map_piece": {"name": "Piece of the mine map", "sell": 0, "quest": true,
		"desc": "A torn piece of the coal company's map of the No. 3 mine."},
	"big_searchlight": {"name": "Number 9's searchlight", "sell": 0, "quest": true,
		"desc": "Hank's big searchlight from the station. Bolt it to the front of Number 9."},
	# Cryptid Forest 2's gear (gear.gd); only in Part 2's shops (SHOPS_2) and story
	"gas_mask": {"name": "Gas mask", "sell": 0, "price": 80,
		"desc": "Bad air can't hurt you while you carry it. Pip still warns you, and there's still no fire in gas."},
	"glow_stick": {"name": "Glow sticks", "sell": 2,
		"desc": "Press B to throw one. It glows green for a few minutes. No fire, so it's safe in gas."},
	"rail_spike": {"name": "Cold-iron rail spikes", "sell": 2,
		"desc": "Press Z to throw one (crouch and press Z to push it in at your feet). The dancing lights can't cross cold iron."},
	"ammo_3030": {"name": ".30-30 rounds", "sell": 2},
	"glow_bolts": {"name": "Glow bolts", "sell": 2},
}

# ---------------------------------------------------------------- shops
# buy: [item, count per purchase, price].  weapons/armor are sold by id.
const SHOPS := {
	"trading_post": {"name": "Tolliver's Trading Post", "buys_all": true,
		"buy": [["beans", 1, 6], ["jerky", 1, 9], ["water_bottle", 1, 4], ["battery", 2, 10], ["bandage", 1, 12],
			["medkit", 1, 40], ["flare", 2, 18], ["cloth", 2, 6], ["lamp_oil", 1, 14], ["wood", 3, 6], ["arrows", 6, 12]],
		"weapons": ["hatchet", "bow"], "armor": []},
	"gun_store": {"name": "Pruitt Guns & Tackle", "buys_all": false,
		"buy": [["ammo_357", 12, 18], ["ammo_12ga", 8, 22], ["ammo_3006", 10, 32], ["ammo_silver", 4, 30], ["arrows", 6, 12], ["molotov", 2, 30], ["scrap", 2, 8], ["trap", 1, 25]],
		"weapons": ["revolver", "shotgun", "rifle", "derringer"], "gear": ["goggles", "scope_helmet"], "armor": ["duster", "kevlar"]},
}
## Cryptid Forest 2 adds these to Mae's and Hank's (see shop()). Part 1's shops never change.
const SHOPS_2 := {
	"trading_post": {"buy": [["glow_stick", 3, 15]], "weapons": ["searchlight"], "gear": ["gas_mask"]},
	"gun_store": {"buy": [["ammo_3030", 12, 26], ["glow_bolts", 6, 24], ["rail_spike", 3, 20]],
		"weapons": ["pick", "lever", "crossbow"]},
}


## A shop as it is in this game: Part 1's, plus Cryptid Forest 2's new gear in Part 2.
static func shop(id: String) -> Dictionary:
	var s: Dictionary = SHOPS.get(id, {})
	if not Settings.part2 or not SHOPS_2.has(id) or s.is_empty():
		return s
	s = s.duplicate(true)
	for k in SHOPS_2[id]:
		s[k] = (s.get(k, []) as Array) + (SHOPS_2[id][k] as Array)
	return s

# ---------------------------------------------------------------- crafting (workbench)
const RECIPES := [
	{"id": "torch", "name": "Torch", "needs": {"wood": 1, "cloth": 1}, "gives": {"weapon": "torch"}},
	{"id": "spear", "name": "Hunting spear", "needs": {"wood": 2, "scrap": 1}, "gives": {"weapon": "spear"}},
	{"id": "bow", "name": "Recurve bow", "needs": {"wood": 3, "hide_deer": 1, "cloth": 1}, "gives": {"weapon": "bow"}},
	{"id": "arrows", "name": "Arrows x6", "needs": {"wood": 2, "scrap": 1}, "gives": {"arrows": 6}},
	{"id": "bandage", "name": "Bandages x2", "needs": {"cloth": 2}, "gives": {"bandage": 2}},
	{"id": "cook", "name": "Cook meat", "needs": {"raw_meat": 1}, "gives": {"cooked_meat": 1}},
	{"id": "flare", "name": "Flare", "needs": {"lamp_oil": 1, "cloth": 1}, "gives": {"flare": 2}},
	{"id": "molotov", "name": "Molotov cocktail", "needs": {"lamp_oil": 1, "cloth": 1}, "gives": {"molotov": 1}},
	{"id": "silver", "name": "Melt a silver dollar into bullets", "needs": {"silver_coin": 1}, "gives": {"ammo_silver": 3}},
	{"id": "trap", "name": "Steel trap", "needs": {"scrap": 2}, "gives": {"trap": 1}},
]

# ---------------------------------------------------------------- skills
const SKILLS := {
	"tough": {"name": "Toughness", "desc": "+15 max health per rank", "max": 3},
	"endurance": {"name": "Endurance", "desc": "+25% stamina per rank", "max": 3},
	"marksman": {"name": "Marksman", "desc": "+12% damage, steadier aim per rank", "max": 3},
	"hunter": {"name": "Hunter", "desc": "+1 meat and fur from every kill per rank", "max": 3},
	"medic": {"name": "Medic", "desc": "Heal and revive 25% faster per rank", "max": 3},
	"woodsman": {"name": "Woodsman", "desc": "Monsters spot you 15% later per rank", "max": 3},
	"firekeeper": {"name": "Firekeeper", "desc": "Flashlight, torches and flares last 25% longer per rank", "max": 3},
	# Cryptid Forest 2 only (SKILL_ORDER_2). The numbers: CAVER_* and ENGINEER_SPEED below.
	"caver": {"name": "Caver", "desc": "Underground, per rank: your light lasts 25% longer and shines 15% further, you climb 25% faster, and bad air hurts 20% slower", "max": 3},
	"engineer": {"name": "Engineer", "desc": "Fix and build things 25% faster per rank", "max": 3},
}
const SKILL_ORDER := ["tough", "endurance", "marksman", "hunter", "medic", "woodsman", "firekeeper"]
const SKILL_ORDER_2 := ["caver", "engineer"]
const CAVER_BATTERY := 0.25   # per rank, underground: batteries last this much longer
const CAVER_REACH := 0.15     # per rank, underground: lights shine this much further
const CAVER_CLIMB := 0.25     # per rank: ladders and ropes this much faster
const CAVER_GAS := 0.2        # per rank, without a gas mask: bad air hurts this much slower
const ENGINEER_SPEED := 0.25  # per rank: repairs and building this much faster


## The skills in this game (Part 1's seven; Cryptid Forest 2 adds Caver and Engineer).
static func skill_order() -> Array:
	return SKILL_ORDER + SKILL_ORDER_2 if Settings.part2 else SKILL_ORDER

# ---------------------------------------------------------------- creatures
# group: prey | predator | small_monster | swarm | stalker
# light_fear: how fast a flashlight beam scares it off (0 = never).
# bounty: dollars the Sheriff pays EVERY player when one is stopped (times the difficulty's "bounty").
const CREATURES := {
	"squirrel": {"name": "Squirrel", "group": "prey", "hp": 8.0, "walk": 1.6, "run": 5.5, "radius": 0.18,
		"height": 0.3, "xp": 6, "loot": {"fur_squirrel": 1, "raw_meat": 1}, "flee_range": 9.0},
	"deer": {"name": "White-tailed deer", "group": "prey", "hp": 70.0, "walk": 1.5, "run": 9.5, "radius": 0.45,
		"height": 1.5, "xp": 18, "loot": {"hide_deer": 1, "raw_meat": 3}, "flee_range": 22.0},
	"bobcat": {"name": "Bobcat", "group": "predator", "hp": 55.0, "walk": 1.8, "run": 7.6, "radius": 0.35,
		"height": 0.6, "damage": 9.0, "attack_range": 1.5, "attack_cd": 0.8, "aggro": 11.0, "light_fear": 1.2,
		"xp": 28, "loot": {"pelt_bobcat": 1, "raw_meat": 1}, "bounty": 12},
	"bear": {"name": "Black bear", "group": "predator", "hp": 320.0, "walk": 1.6, "run": 7.2, "radius": 0.75,
		"height": 1.3, "damage": 34.0, "attack_range": 2.2, "attack_cd": 1.6, "aggro": 13.0, "light_fear": 0.35,
		"knockback": 8.0, "xp": 90, "loot": {"pelt_bear": 1, "raw_meat": 5}, "bounty": 35},
	# A loner: keeps its distance, only snaps at someone who walks right up to it, runs the moment it's
	# hurt or a light is on it. Yips and howls at night.
	"coyote": {"name": "Coyote", "group": "predator", "hp": 40.0, "walk": 1.7, "run": 8.8, "radius": 0.32,
		"height": 0.7, "damage": 6.0, "attack_range": 1.4, "attack_cd": 0.9, "aggro": 6.0, "light_fear": 2.2,
		"skittish": true, "xp": 20, "loot": {"pelt_coyote": 1, "raw_meat": 1}, "bounty": 6},
	# The goat-sucker: one at a time, at night only. A hairless, spined, red-eyed hunter that charges
	# anyone in reach. Its hide is worth a lot at Mae's.
	# The Tailypo (an Appalachian tale): a shy night critter. Nothing hurts it: a shot takes its tail off,
	# and then it comes every night for it, scratching at the door and peeking in at the windows (it never
	# bites) until someone gives it back.
	"tailypo": {"name": "Tailypo", "group": "tailypo", "hp": 60.0, "walk": 1.7, "run": 8.0, "radius": 0.3,
		"height": 0.6, "damage": 0.0, "attack_range": 0.0, "attack_cd": 1.0, "aggro": 0.0, "light_fear": 1.2,
		"flee_range": 14.0, "xp": 0, "loot": {}, "bounty": 0, "night_only": true, "harass": ["door"]},
	# The Hidebehind (a lumberjack tall tale): at night it creeps up behind you, and it can only move while
	# nobody is looking at it. Watched, it freezes; stared at, it slips away behind the trees. Reach your back
	# unseen and it grabs you, then it's gone. Friends: watch each other's backs.
	"hidebehind": {"name": "Hidebehind", "group": "hidebehind", "hp": 90.0, "walk": 2.0, "run": 7.0, "radius": 0.3,
		"height": 2.25, "damage": 12.0, "attack_range": 1.9, "attack_cd": 2.0, "aggro": 0.0, "light_fear": 0.0,
		"knockback": 3.0, "xp": 70, "loot": {"claw_hidebehind": 1}, "bounty": 30, "night_only": true},
	"chupacabra": {"name": "Chupacabra", "group": "predator", "hp": 130.0, "walk": 2.0, "run": 8.4, "radius": 0.38,
		"height": 0.85, "damage": 13.0, "attack_range": 1.6, "attack_cd": 0.85, "aggro": 17.0, "light_fear": 1.0,
		"xp": 70, "loot": {"hide_chupacabra": 1}, "bounty": 45, "night_only": true},
	"dwarf": {"name": "Hollow dwarf", "group": "small_monster", "hp": 48.0, "walk": 1.8, "run": 4.3, "radius": 0.32,
		"height": 1.05, "damage": 10.0, "attack_range": 1.5, "attack_cd": 1.0, "aggro": 40.0, "light_fear": 1.6,
		"xp": 30, "loot": {"dwarf_pick": 1}, "bounty": 15, "night_only": true, "pack": 3},
	"fairy": {"name": "Wisp fairy", "group": "swarm", "hp": 12.0, "walk": 3.0, "run": 6.8, "radius": 0.2,
		"height": 0.3, "damage": 4.0, "attack_range": 1.2, "attack_cd": 0.6, "aggro": 30.0, "light_fear": 0.0,
		"xp": 12, "loot": {"fairy_dust": 1}, "bounty": 8, "night_only": true, "pack": 5, "flying": true},
	"wendigo": {"name": "Wendigo", "group": "stalker", "hp": 480.0, "walk": 2.4, "run": 7.3, "radius": 0.45,
		"height": 2.9, "damage": 40.0, "attack_range": 2.1, "attack_cd": 1.5, "aggro": 0.0, "light_fear": 0.9,
		"sight": 34.0, "hearing": 1.0, "xp": 220, "loot": {"antler_wendigo": 1}, "bounty": 150, "night_only": true,
		"harass": ["window", "window", "door", "roof"]},
	"bigfoot": {"name": "Bigfoot", "group": "stalker", "hp": 620.0, "walk": 2.2, "run": 6.3, "radius": 0.65,
		"height": 2.6, "damage": 46.0, "attack_range": 2.3, "attack_cd": 2.0, "aggro": 0.0, "light_fear": 0.45,
		"sight": 28.0, "hearing": 1.3, "knockback": 10.0, "xp": 240, "loot": {"hair_bigfoot": 1}, "bounty": 120,
		"night_only": true, "harass": ["roof", "roof", "door", "window"]},
	# The Grafton Monster (Grafton, WV, 1964): 2.5 m, white and headless, by the river. One at a time, at
	# night, from day 3. No eyes, so no sight and no fear of a flashlight: it hunts by sound alone (see
	# Creature._think_grafton), so splashing through the river near it is no escape. A heavy, slow swing.
	"grafton": {"name": "Grafton Monster", "group": "stalker", "hp": 300.0, "walk": 1.4, "run": 5.0, "radius": 0.5,
		"height": 2.5, "damage": 22.0, "attack_range": 2.2, "attack_cd": 2.0, "aggro": 0.0, "light_fear": 0.0,
		"sight": 0.0, "hearing": 1.0, "blind": true, "headless": true, "knockback": 5.0, "xp": 120,
		"loot": {"hide_grafton": 1}, "bounty": 60, "night_only": true},
	# The Hollow Witch (Appalachian and Ozark tales): by day a white doe that's wrong (she doesn't run, she
	# stares with a woman's eyes and stands up on her back legs); at night an old woman in a shawl who
	# follows you through the trees. Lead, blades and fire pass right through her: only silver hurts her.
	# Only ever one, from day 2.
	"witch": {"name": "Hollow Witch", "group": "witch", "hp": 150.0, "walk": 1.3, "run": 8.0, "radius": 0.45,
		"height": 1.5, "damage": 9.0, "attack_range": 1.6, "attack_cd": 1.4, "aggro": 0.0, "light_fear": 0.8,
		"silver_only": true, "xp": 200, "loot": {"hide_witch": 1}, "bounty": 0},
	# Story-only (never in the random spawns), and they work at any hour once spawned.
	# The 1955 Kelly-Hopkinsville visitors: a pack that stalks, peers in at the windows and climbs on the
	# roof, bolts from a flashlight, and the first time it's badly hurt it flips over backwards, scurries
	# off and comes right back.
	"grey": {"name": "Grey visitor", "group": "small_monster", "hp": 60.0, "walk": 2.2, "run": 5.6, "radius": 0.28,
		"height": 1.1, "damage": 8.0, "attack_range": 1.5, "attack_cd": 1.0, "aggro": 45.0, "light_fear": 3.5,
		"flee_time": 4.0, "xp": 35, "loot": {"alien_tech": 1}, "bounty": 20, "pack": 4,
		"harass": ["window", "window", "roof", "window", "roof", "door"]},
	# Perches high up as a sighting, or hunts: circles 8-14 m up, swoops, strikes and climbs away.
	# walk = cruising flight speed, run = swoop speed. A flashlight held on it ~1.5 s drives it off for 8 s.
	# The Beast of Bladenboro (North Carolina, 1953-54): a big, sleek black cat. Only down in the Deep Line (the
	# Part 2 preview), where all you see of it is its eyes. Light in its eyes drives it off fast.
	"bladenboro": {"name": "Beast of Bladenboro", "group": "predator", "hp": 150.0, "walk": 1.9, "run": 7.0, "radius": 0.42,
		"height": 0.9, "damage": 11.0, "attack_range": 1.7, "attack_cd": 1.0, "aggro": 15.0, "light_fear": 2.6,
		"flee_time": 7.0, "xp": 80, "loot": {"pelt_bladenboro": 1}, "bounty": 40},
	"mothman": {"name": "Mothman", "group": "stalker", "hp": 380.0, "walk": 13.0, "run": 19.0, "radius": 0.5,
		"height": 2.3, "damage": 18.0, "attack_range": 2.4, "attack_cd": 2.0, "aggro": 160.0, "light_fear": 0.67,
		"flee_time": 8.0, "knockback": 9.0, "xp": 260, "loot": {"moth_scale": 1}, "bounty": 150, "flying": true},
	# ---- Cryptid Forest 2's new monsters (their brains: scripts/game/cf2_creature.gd; the rest: cf2_monsters.gd).
	# danger: the level on its name tag. keep_far: never cleared away for being far from everyone.
	# The Sheepsquatch (West Virginia): white, woolly, ram's horns, upright. In the smoke round Cinder Gap at
	# night. Lowers its horns, then charges in a straight line and butts you (a big knock-back). Fire scares it.
	"sheepsquatch": {"name": "Sheepsquatch", "group": "sheepsquatch", "hp": 360.0, "walk": 1.5, "run": 9.0, "radius": 0.5,
		"height": 2.5, "damage": 18.0, "attack_range": 2.0, "attack_cd": 1.6, "aggro": 24.0, "light_fear": 0.35,
		"flee_time": 5.0, "knockback": 11.0, "xp": 150, "loot": {"wool": 1}, "bounty": 70, "danger": 7},
	# The Snallygaster (the finale boss): a huge flying reptile-bird with one big eye that screams like a steam
	# whistle. walk = cruising flight, run = swoop. A searchlight in its eye drives it off; a steam blast knocks
	# it out of the sky. Story-only.
	"snallygaster": {"name": "Snallygaster", "group": "snallygaster", "hp": 1100.0, "walk": 11.0, "run": 19.0, "radius": 0.85,
		"height": 2.6, "damage": 22.0, "attack_range": 3.4, "attack_cd": 2.0, "aggro": 220.0, "light_fear": 0.45,
		"knockback": 9.0, "xp": 600, "loot": {"snally_scale": 1}, "bounty": 300, "flying": true, "boss": true,
		"danger": 12, "keep_far": true},
}

# ---------------------------------------------------------------- difficulty
# survival: hunger and thirst drain (and can hurt you) only when this is on.
# monster_damage / monster_hp scale every hostile creature; spawn scales how often night monsters appear.
const DIFFICULTIES := {
	"easy": {"name": "Easy", "survival": false, "monster_damage": 0.6, "monster_hp": 0.75, "aggression": 0.8,
		"spawn": 0.7, "bounty": 1.5, "bleed": 90.0, "blackout_loss": 0.0, "light_fear": 1.7, "sight": 0.7,
		"desc": "No hunger or thirst. Weaker monsters, lots of time to revive friends, nothing lost if you black out."},
	"normal": {"name": "Normal", "survival": false, "monster_damage": 1.0, "monster_hp": 1.0, "aggression": 1.0,
		"spawn": 1.0, "bounty": 1.0, "bleed": 45.0, "blackout_loss": 0.2, "light_fear": 1.0, "sight": 1.0,
		"desc": "No hunger or thirst. The forest as intended."},
	"hard": {"name": "Hard", "survival": true, "monster_damage": 1.35, "monster_hp": 1.3, "aggression": 1.25,
		"spawn": 1.3, "bounty": 1.0, "bleed": 30.0, "blackout_loss": 0.35, "light_fear": 0.85, "sight": 1.15,
		"desc": "Hunger and thirst are on: hunt, cook, eat and drink to stay alive. Stronger, bolder monsters."},
}
const DIFFICULTY_ORDER := ["easy", "normal", "hard"]


## Real animals (not monsters): they don't get tougher with the days or with more players.
const ANIMALS := ["squirrel", "deer", "bobcat", "bear", "coyote"]


static func is_animal(kind: String) -> bool:
	return ANIMALS.has(kind)


static func difficulty(id: String) -> Dictionary:
	return DIFFICULTIES.get(id, DIFFICULTIES["normal"])


# ---------------------------------------------------------------- player
const PLAYER_WALK := 3.6
const BURN_DPS_CREATURE := 16.0   # the wendigo takes double (heart of ice)
const BURN_DPS_PLAYER := 7.0
const PLAYER_SPRINT := 6.6
const PLAYER_CROUCH := 1.8
const START_MONEY := 60
const CHAPTER_PAY := 40   # the Sheriff pays every player this much for each chapter finished
const START_ITEMS := {"ammo_357": 0, "battery": 1, "bandage": 2, "beans": 1, "water_bottle": 1, "flare": 1, "molotov": 1}
const START_WEAPONS := ["knife"]


static func rank(summary: Dictionary, skill: String) -> int:
	var sk: Dictionary = summary.get("skills", {})
	return int(sk.get(skill, 0))


static func max_hp(summary: Dictionary) -> float:
	return 100.0 + 15.0 * rank(summary, "tough")


static func stamina_max(summary: Dictionary) -> float:
	return 100.0 * (1.0 + 0.25 * rank(summary, "endurance"))


const HELMET_REDUCTION := 0.1     # the scope helmet, on top of whatever you wear


static func armor_reduction(summary: Dictionary) -> float:
	var a: Dictionary = ARMORS.get(str(summary.get("armor", "canvas")), ARMORS["canvas"])
	return float(a["reduction"]) + (HELMET_REDUCTION if bool(summary.get("helmet", false)) else 0.0)


static func armor_speed(summary: Dictionary) -> float:
	var a: Dictionary = ARMORS.get(str(summary.get("armor", "canvas")), ARMORS["canvas"])
	return float(a["speed"])


static func xp_for_level(level: int) -> int:
	return 200 + (level - 1) * 150


static func stealth_mult(summary: Dictionary) -> float:
	return 1.0 - 0.15 * rank(summary, "woodsman")
