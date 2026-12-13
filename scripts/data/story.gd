class_name Story
extends RefCounted
## Story chapters, goals and all NPC dialogue.
##
## Written for young players: every line that tells you what to do is short and plain. Characters keep
## their flavour in the rest.
##
## Goal types:
##   talk    - talk to an NPC (just walking up and pressing E does it)
##   visit   - walk within `radius` of a named location
##   give    - hand an item to an NPC through dialogue ("give:<item>:<count>:<goal id>")
##   search  - the hikers' journal (a world spot)
##   pickup  - press E on a glowing thing at location `at`, which gives you `item`
##   use     - press E at location `at` (optionally needing items in `needs`, which get used up; items in
##             `consume` are taken if you carry them, but a friend who left with them can't block you)
##   deliver - bring `count` of `item` to location `at` (everyone's loads add up)
##   light   - light `count` signal fires
##   survive - live until the next morning (counts only once every goal before it is done)
##   day     - reach day `count`
##   siege   - stay near `location` until the timer runs out while the greys attack
##   ride    - ride the train out through the tunnel
## Optional goal keys: after (another goal that must be done first), hint / hint_easy (the NEXT line),
## easy_auto (Easy: done just by talking to `npc`), count_easy, then (what happens when it's done).
##
## Dialogue node: {speaker, text, text_easy, choices:[{text, next, do:[...], if:"cond"}], next, do}
## Actions: obj:<goal>  give:<item>:<n>:<goal>  get:<item>:<n> (only if you have none)  gift:<item>:<n> (always)
##          shop:<id>  xp:<n>  flag:<name>
## Conditions (joined with "&"): ch=N  ch>=N  ch<N  has:item  done:goal  !done:goal  flag:name  easy  p2 (Cryptid Forest 2)

const NPCS := {
	"sheriff": {"name": "Sheriff Ada Calloway", "color": Color(0.85, 0.7, 0.4), "role": "County Sheriff"},
	"mae": {"name": "Mae Tolliver", "color": Color(0.9, 0.55, 0.6), "role": "Trading Post", "shop": "trading_post"},
	"hank": {"name": "Hank Pruitt", "color": Color(0.55, 0.7, 0.85), "role": "Guns & Tackle", "shop": "gun_store"},
	"silas": {"name": "Old Silas Ward", "color": Color(0.6, 0.8, 0.5), "role": "Trapper"},
	"jo": {"name": "Trooper Jo Reyes", "color": Color(0.5, 0.75, 1.0), "role": "Helicopter Pilot"},
	"earl": {"name": "Earl Bishop", "color": Color(0.85, 0.6, 0.35), "role": "Hunter"},
	"maya": {"name": "Maya", "color": Color(0.95, 0.75, 0.4), "role": "Hiker"},
	"ben": {"name": "Ben", "color": Color(0.6, 0.85, 0.7), "role": "Hiker"},
	"leo": {"name": "Leo", "color": Color(0.75, 0.65, 0.95), "role": "Hiker"},
	"ruth": {"name": "Ruth Hatcher", "color": Color(0.9, 0.7, 0.75), "role": "Pike Hollow Farm"},
	"dell": {"name": "Dell Hatcher", "color": Color(0.7, 0.8, 0.55), "role": "Pike Hollow Farm"},
	"nell": {"name": "Granny Nell", "color": Color(0.82, 0.76, 0.95), "role": "Herb Woman"},
}

# Where each story NPC stands, first match wins. "" means not in the world yet. NPCs not listed stay
# at home. "seat" means riding in the train's coach.
const NPC_PLACES := {
	"sheriff": [["flag:aboard", "seat"], ["ch>=9", "st_sheriff"]],
	"mae": [["flag:aboard", "seat"], ["ch>=9", "st_mae"]],
	"hank": [["flag:aboard", "seat"], ["ch>=9", "st_hank"]],
	"silas": [["flag:aboard", "seat"], ["ch>=9", "st_silas"]],
	"jo": [["flag:aboard", "seat"], ["ch>=9", "st_jo"], ["done:help_jo", "town_jo"], ["ch>=5", "town_jo"], ["ch=4", "pilot_wreck"], ["", ""]],
	"earl": [["flag:aboard", "seat"], ["ch>=9", "st_earl"], ["ch>=5", "station"], ["", ""]],
	"maya": [["p2", ""], ["flag:aboard", "seat"], ["ch>=9", "st_maya"], ["ch>=7", "town_maya"], ["done:leave_bread", "mine_maya"], ["", ""]],
	"ben": [["p2", ""], ["flag:aboard", "seat"], ["ch>=9", "st_ben"], ["ch>=7", "town_ben"], ["done:leave_bread", "mine_ben"], ["", ""]],
	"leo": [["p2", ""], ["flag:aboard", "seat"], ["ch>=9", "st_leo"], ["ch>=7", "town_leo"], ["done:leave_bread", "mine_leo"], ["", ""]],
	"ruth": [["flag:aboard", "seat"], ["ch>=9", "st_ruth"], ["ch>=8", "town_ruth"], ["ch=7", "ruth_farm"], ["", ""]],
	"dell": [["flag:aboard", "seat"], ["ch>=9", "st_dell"], ["ch>=8", "town_dell"], ["ch=7", "dell_farm"], ["", ""]],
	"nell": [["flag:witch_skin&!flag:witch_free", ""]],
}

const CHAPTERS := [
	{"title": "Welcome to Hollow Creek",
		"intro": "A rockslide took the road, and the bus broke down. The phones died the same night. You walked the last miles into Hollow Creek as the sun went down.",
		"objectives": [
			{"id": "talk_sheriff", "type": "talk", "text": "Talk to the Sheriff", "npc": "sheriff",
				"hint": "Walk to the yellow light and press E to talk to the Sheriff."},
			{"id": "visit_mae", "type": "talk", "text": "Visit Mae's trading post", "npc": "mae",
				"hint": "Go into the trading post (yellow light) and press E to talk to Mae."},
			{"id": "visit_hank", "type": "talk", "text": "See Hank at the gun store", "npc": "hank",
				"hint": "Go into the gun store (yellow light) and press E to talk to Hank."},
		]},
	{"title": "The Missing Hikers",
		"intro": "The Sheriff needs your help. Three hikers camped on Brushy Ridge and never came back. Their journal is still up there. Find it and bring it to her.",
		"objectives": [
			{"id": "reach_camp", "type": "visit", "text": "Find the hikers' camp on Brushy Ridge", "location": "hiker_camp", "radius": 14.0,
				"hint": "Follow the yellow light up the hill to the hikers' camp."},
			{"id": "find_journal", "type": "search", "text": "Search the camp", "location": "hiker_camp", "item": "journal",
				"hint": "At the camp, find the glowing book and press E on it."},
			{"id": "return_sheriff", "type": "give", "text": "Bring the journal to the Sheriff", "npc": "sheriff",
				"hint": "Take the journal back to the Sheriff (yellow light) and press E."},
		]},
	{"title": "What Silas Knows",
		"intro": "The hikers' journal says: \"It walks like a man... and it knew our names.\" Old Silas lives across the river. He might know what that means.",
		"objectives": [
			{"id": "talk_silas", "type": "talk", "text": "Find Old Silas across the river", "npc": "silas",
				"hint": "Cross the footbridge, find Old Silas (yellow light) and press E."},
			{"id": "hunt_deer", "type": "give", "text": "Bring Silas a deer hide", "npc": "silas", "easy_auto": true, "keep": ["hide_deer"],
				"hint": "Follow the yellow light to a deer. Shoot it, walk up to it and press E to skin it.",
				"hint_easy": "Talk to Old Silas again (yellow light)."},
			{"id": "survive_1", "type": "survive", "text": "Survive the night",
				"hint": "Go into a cabin (yellow light), walk to the bed and press E to sleep until morning."},
		]},
	{"title": "Signal Fires",
		"intro": "Three big woodpiles sit up on the hills. Light all three, and anyone flying over will know people are still alive down here.",
		"objectives": [
			{"id": "light_fires", "type": "light", "text": "Light the 3 signal fires", "count": 3,
				"hint": "Buy lamp oil from Mae, then walk to each signal fire (yellow light) and press E.",
				"hint_easy": "Walk to each signal fire on the hills (yellow light) and press E to light it."},
			{"id": "report_fires", "type": "talk", "text": "Tell the Sheriff the fires are lit", "npc": "sheriff",
				"hint": "Go back to the Sheriff (yellow light) and press E."},
		]},
	{"title": "The Crash",
		"intro": "A helicopter saw your fires and flew over the valley! Then something knocked it out of the sky. It came down on the east ridge. Maybe the pilot is still alive.",
		"objectives": [
			{"id": "reach_wreck", "type": "visit", "text": "Find the crashed helicopter", "location": "wreck", "radius": 16.0,
				"hint": "Follow the yellow light up the east ridge to the crash."},
			{"id": "help_jo", "type": "give", "text": "Help the pilot", "npc": "jo", "easy_auto": true,
				"hint": "The pilot is hurt. Walk up to her, press E and give her a bandage.",
				"hint_easy": "Walk up to the pilot (yellow light) and press E."},
			{"id": "find_map", "type": "pickup", "text": "Find the pilot's map case", "at": "wreck_case", "item": "rail_map",
				"prompt": "Press E  Pick up the map case", "after": "help_jo",
				"hint": "Look by the helicopter for an orange case that glows, and press E on it."},
		]},
	{"title": "Big Laurel Station",
		"intro": "Jo's map shows an old train station up the valley, with a train still on the tracks. A train could carry everyone out of these mountains!",
		"objectives": [
			{"id": "reach_station", "type": "visit", "text": "Find Big Laurel Station", "location": "station", "radius": 18.0, "then": "mothman",
				"hint": "Follow the yellow light up the valley to the old train station."},
			{"id": "talk_earl", "type": "talk", "text": "Talk to the man in the station", "npc": "earl",
				"hint": "Someone is hiding in the station house. Go inside (yellow light) and press E."},
			{"id": "check_engine", "type": "use", "text": "Look at the old train", "at": "engine_cab", "hold": 1.0,
				"prompt": "Press E  Look at the engine",
				"hint": "Walk up to the front of the train (yellow light) and press E."},
		]},
	{"title": "Knockers in the Mine",
		"intro": "The train needs the railroad crew's toolbox. Earl says it was left in the old coal mine, where the little ones live. Silas says they like bread.",
		"objectives": [
			{"id": "get_bread", "type": "talk", "text": "Get bread from Mae", "npc": "mae",
				"hint": "Go to Mae's trading post (yellow light) and press E. She has bread for the little ones."},
			{"id": "leave_bread", "type": "use", "text": "Leave the bread at the mine", "at": "mine_stone", "needs": ["bread"],
				"prompt": "Press E  Leave the bread on the flat stone", "lack": "Bring bread from Mae first.", "then": "truce",
				"hint": "Walk to the old mine (yellow light) and press E at the flat stone by the door."},
			{"id": "talk_maya", "type": "talk", "text": "Talk to the hikers", "npc": "maya",
				"hint": "Someone came out of the mine! Walk up to them and press E."},
			{"id": "find_toolbox", "type": "pickup", "text": "Find the toolbox in the mine", "at": "mine_toolbox", "item": "toolbox",
				"prompt": "Press E  Take the toolbox", "after": "leave_bread",
				"hint": "Walk into the mine and press E on the red toolbox (it glows)."},
		]},
	{"title": "Little Grey Men",
		"intro": "Jo remembers a bright white light over Pike Hollow farm, just before her helicopter fell. The Hatcher family lives there. Their granddad drove the old train, and nobody has seen them for weeks.",
		"objectives": [
			{"id": "reach_farm", "type": "visit", "text": "Go to Pike Hollow farm", "location": "farm", "radius": 22.0,
				"hint": "Follow the yellow light down the river, past Silas's place, to the farm."},
			{"id": "talk_ruth", "type": "talk", "text": "Talk to Ruth Hatcher", "npc": "ruth",
				"hint": "Go inside the farmhouse (yellow light) and press E."},
			{"id": "siege", "type": "siege", "text": "Hold the farmhouse until the lights leave", "location": "farmhouse",
				"radius": 32.0, "secs": 100.0, "secs_easy": 70.0, "after": "talk_ruth",
				"hint": "Stay inside the farmhouse! Shine your light and shoot through the windows."},
			{"id": "get_valve", "type": "talk", "text": "Get the steam valve from Ruth", "npc": "ruth",
				"hint": "Talk to Ruth again (press E)."},
		]},
	{"title": "Fuel for Number 9",
		"intro": "You have the toolbox and the steam valve. Now fix Old Number 9 and fill her up: wood and coal for the fire, and water for the steam.",
		"objectives": [
			{"id": "fix_engine", "type": "use", "text": "Fix the engine", "at": "engine_cab", "consume": ["toolbox", "brass_valve"], "hold": 2.0,
				"prompt": "Press E  Fix the engine with the toolbox and valve",
				"hint": "Walk up to the front of the train (yellow light) and press E to fix it."},
			{"id": "load_wood", "type": "deliver", "text": "Load wood into the train", "at": "tender_hatch", "item": "wood",
				"count": 8, "count_easy": 4, "prompt": "Press E  Load your wood",
				"lack": "The train needs wood. Gather some from a woodpile, or buy it from Mae.",
				"hint": "Bring wood to the coal car behind the engine (yellow light) and press E."},
			{"id": "load_coal", "type": "deliver", "text": "Load coal into the train", "at": "tender_hatch", "item": "coal",
				"count": 6, "count_easy": 3, "prompt": "Press E  Load your coal",
				"lack": "The train needs coal. Dig some from the black coal heaps.",
				"hint": "Bring coal to the coal car behind the engine (yellow light) and press E."},
			{"id": "fill_water", "type": "use", "text": "Fill the train with water", "at": "water_spout", "hold": 2.0,
				"prompt": "Press E  Fill the engine with water",
				"hint": "Walk to the water tower next to the train (yellow light) and press E."},
		]},
	{"title": "Last Train Out",
		"intro": "Number 9 is ready, and everyone from Hollow Creek is waiting at the station. It's time to go home.",
		"objectives": [
			{"id": "talk_hank", "type": "talk", "text": "Talk to Hank at the station", "npc": "hank",
				"hint": "Hank is waiting at the station (yellow light). Walk up to him and press E."},
			{"id": "whistle", "type": "use", "text": "Blow the whistle: all aboard!", "at": "engine_cab", "all_near": 45.0, "hold": 1.0, "after": "talk_hank",
				"prompt": "Press E  Blow the whistle", "then": "ride",
				"hint": "When everyone is at the train, walk to the front and press E."},
			{"id": "ride", "type": "ride", "text": "Keep the monsters off the train",
				"hint": "Shoot the monsters! Throw molotovs (V) at the wendigo: fire melts its heart."},
		]},
	{"title": "The End", "ending": true,
		"intro": "Old Number 9 roared into the tunnel and out the other side. By morning you were in the city, safe.",
		"objectives": []},
]

# ---------------------------------------------------------- Cryptid Forest 2
# Its chapters come after Part 1's in one numbering (P2 is the first), so everything Part 1 left behind
# (the fixed train, the truce, "ch>=9" places on the platform) still holds, and "ch=N" lines for Part 1's
# chapters never fire. Goal type "flag": done when the flag is set (by deep.gd, a conversation...); the yellow
# light goes to location `at` or to `npc`. "guide": "deep" hands NEXT and the yellow light to the Deep Line's own
# step-by-step guide (World.deep.guide). "map": which valley the chapter is in (only "hollow" so far).
const P2 := 11

const CHAPTERS_2 := [
	{"title": "The Long Dark", "map": "hollow", "guide": "deep",
		"intro": "Weeks later. Everyone from Hollow Creek got home safe, all but Wade, Earl's hunting buddy. So Earl brought Old Number 9 back up to Big Laurel with a search party. Inside the big railway tunnel, a little red lamp glows in an iron cage: a lift down to the Deep Line under the mountain. Step in and press E.",
		"objectives": [
			{"id": "p2_down", "type": "flag", "flag": "deep_down", "text": "Ride the cage lift down to the Deep Line", "at": "deep_top_cage",
				"hint": "Walk into the big tunnel past the station. Step into the iron cage by the red lamp and press E."},
			{"id": "p2_kit", "type": "flag", "flag": "deep_kit", "text": "Take a miner's headlamp and Pip the canary", "at": "deep_lamp",
				"hint": "In the lamp room, press E at the shelf of headlamps and at Pip's hook."},
			{"id": "p2_trail", "type": "flag", "flag": "wade_cap", "text": "Find out where Wade went", "at": "deep_cap",
				"hint": "Follow the old rails north into the dark."},
			{"id": "p2_tell", "type": "flag", "flag": "earl_told", "text": "Tell Earl that Wade is alive", "npc": "earl",
				"hint": "Ride the cage lift back up and talk to Earl at the station."},
		]},
	{"title": "A Knock on the Line", "map": "hollow",
		"intro": "Down in the lamp room under the mountain, the old railroad phone is ringing. That phone hasn't rung in forty years. Go and answer it!",
		"objectives": [
			{"id": "wade_phone", "type": "flag", "flag": "wade_phone", "text": "Answer the old phone in the lamp room", "at": "deep_phone",
				"hint": "Ride the cage lift down to the lamp room and press E on the ringing phone."},
			{"id": "tell_earl", "type": "talk", "text": "Tell Earl what Wade said", "npc": "earl",
				"hint": "Ride the cage lift back up and talk to Earl at the station (yellow light)."},
			{"id": "gate_key", "type": "talk", "after": "tell_earl", "text": "Get the gate key from Ruth", "npc": "ruth",
				"hint": "Ruth Hatcher is at the station (yellow light). Walk up to her and press E."},
			{"id": "get_dynamite", "type": "talk", "after": "tell_earl", "text": "Get dynamite from Hank", "npc": "hank",
				"hint": "Hank is at the station (yellow light). Walk up to him and press E."},
			{"id": "rockfall", "type": "flag", "flag": "rockfall_clear", "text": "Blow open the cave-in on the way to the main line", "at": "deep_rockfall",
				"hint": "Ride the cage lift down. Just south of the lamp room, a side tunnel on the right is caved in. Press E there to light the dynamite, then RUN back to the lamp room!"},
		]},
	{"title": "Down the Deep Line", "map": "hollow", "ending": true, "soon": true,
		"intro": "The way is open. Old Number 9 can go down the Deep Line to Cinder Gap, and to Wade.",
		"objectives": []},
]


## A chapter of either game by its number (Part 2's start at P2).
static func chapter_at(i: int) -> Dictionary:
	if i >= P2:
		return CHAPTERS_2[mini(i - P2, CHAPTERS_2.size() - 1)]
	return CHAPTERS[clampi(i, 0, CHAPTERS.size() - 1)]


## Every chapter of both games, in order (index = chapter number).
static func all_chapters() -> Array:
	return CHAPTERS + CHAPTERS_2


## The last chapter of this game.
static func last_chapter(part2: bool) -> int:
	return P2 + CHAPTERS_2.size() - 1 if part2 else CHAPTERS.size() - 1


## "Chapter 3: ..." numbering as each game counts it.
static func chapter_number(i: int) -> int:
	return i - P2 + 1 if i >= P2 else i + 1


# Which conversation an NPC starts with, first match wins.
const ENTRIES := {
	"sheriff": [
		["p2&ch>=12", "sheriff_p2_line"],
		["p2", "sheriff_p2"],
		["ch=0&!done:talk_sheriff", "sheriff_intro"],
		["ch=0", "sheriff_ch0_idle"],
		["ch=1&has:journal", "sheriff_journal"],
		["ch=1", "sheriff_hikers"],
		["ch=2", "sheriff_ch2"],
		["ch=3&done:light_fires", "sheriff_fires_lit"],
		["ch=3", "sheriff_fires"],
		["ch=4", "sheriff_crash"],
		["ch=5", "sheriff_station"],
		["ch=6", "sheriff_mine"],
		["ch=7", "sheriff_farm"],
		["ch=8", "sheriff_fuel"],
		["ch=9", "sheriff_go"],
		["", "sheriff_end"],
	],
	"mae": [
		["p2", "mae_p2"],
		["!done:visit_mae", "mae_intro"],
		["ch=3", "mae_oil"],
		["ch=6&!done:leave_bread", "mae_bread"],
		["ch>=10", "mae_end"],
		["", "mae_default"],
	],
	"hank": [
		["p2&ch=12&done:tell_earl&!done:get_dynamite", "hank_dynamite"],
		["p2&ch=12&done:tell_earl&!flag:rockfall_clear&!has:dynamite", "hank_dynamite"],   # (lost it, or a friend left with it)
		["p2&ch=12&!done:tell_earl", "hank_p2_wait"],
		["p2", "hank_p2"],
		["!done:visit_hank", "hank_intro"],
		["ch=9&has:lunchbox", "hank_lunchbox"],
		["ch=9", "hank_station"],
		["", "hank_default"],
	],
	"silas": [
		["ch=2&!done:talk_silas", "silas_intro"],
		["ch=2&!done:hunt_deer&has:hide_deer", "silas_hide"],
		["flag:witch_skin&!flag:witch_free", "silas_skin"],
		["p2", "silas_p2"],
		["ch<2", "silas_early"],
		["ch=2&!done:hunt_deer", "silas_waiting"],
		["ch=2", "silas_night"],
		["ch=3", "silas_fires"],
		["ch=4", "silas_crash"],
		["ch=5", "silas_rail"],
		["ch=6", "silas_knockers"],
		["ch=7", "silas_greys"],
		["ch=8", "silas_lights"],
		["ch=9", "silas_go"],
		["", "silas_lore"],
	],
	"jo": [
		["p2", "jo_p2"],
		["ch=4&!done:help_jo&easy", "jo_story"],
		["ch=4&!done:help_jo&has:bandage", "jo_bandage"],
		["ch=4&!done:help_jo&has:medkit", "jo_medkit"],
		["ch=4&!done:help_jo", "jo_hurt"],
		["ch=4", "jo_map"],
		["ch>=9", "jo_go"],
		["", "jo_town"],
	],
	"earl": [
		["p2&flag:wade_cap&!flag:earl_told", "earl_wade_p2"],
		["p2&ch=12&!flag:wade_phone", "earl_phone_go"],
		["p2&ch=12&!done:tell_earl", "earl_mudsoup"],
		["p2&ch=12&!flag:rockfall_clear", "earl_p2_blast"],
		["p2&flag:rockfall_clear", "earl_p2_open"],
		["p2&flag:earl_told", "earl_p2_after"],
		["flag:wade_cap&!flag:earl_told&done:talk_earl", "earl_wade"],   # (after he's told you who Wade is)
		["flag:earl_told&ch>=9", "earl_go_hope"],
		["p2&!flag:wade_cap", "earl_p2"],
		["ch=5&!done:talk_earl", "earl_intro"],
		["ch=5", "earl_engine"],
		["ch=6", "earl_mine"],
		["ch=7", "earl_farm"],
		["ch=8", "earl_fuel"],
		["", "earl_go"],
	],
	"maya": [
		["ch=6&!done:talk_maya", "maya_intro"],
		["ch=6", "maya_toolbox"],
		["", "maya_town"],
	],
	"ben": [["", "ben_line"]],
	"leo": [["", "leo_line"]],
	"ruth": [
		["p2&ch=12&done:tell_earl&!done:gate_key", "ruth_key"],
		["p2", "ruth_p2"],
		["ch=7&!done:talk_ruth", "ruth_intro"],
		["ch=7&!done:siege", "ruth_wait"],
		["ch=7", "ruth_valve"],
		["", "ruth_town"],
	],
	"dell": [
		["p2", "dell_p2"],
		["ch=7&!done:siege", "dell_siege"],
		["", "dell_town"],
	],
	"nell": [
		["flag:witch_free", "nell_free"],
		["flag:nell_clue", "nell_after"],
		["flag:nell_hurt", "nell_hurt"],
		["", "nell_default"],
	],
}

const NODES := {
	# ---------------------------------------------------------- Sheriff Ada Calloway
	"sheriff_intro": {"speaker": "sheriff",
		"text": "Well. You must be the folks off the bus. I'm Ada Calloway, the Sheriff here.",
		"choices": [
			{"text": "What happened to the road?", "next": "sheriff_intro2"},
			{"text": "Where are we?", "next": "sheriff_intro2"}]},
	"sheriff_intro2": {"speaker": "sheriff",
		"text": "This is Hollow Creek, an old coal town. Three hundred people lived here once. Now about forty. A rockslide took the road, and the phones died the same night. Nobody can get in or out.",
		"next": "sheriff_intro3"},
	"sheriff_intro3": {"speaker": "sheriff",
		"text": "People have gone missing. Two hunters. A family out at Pike Hollow farm. Three hikers on Brushy Ridge. Something is out there in the woods. It doesn't like light.",
		"next": "sheriff_intro4"},
	"sheriff_intro4": {"speaker": "sheriff",
		"text": "So stay in town after dark, and keep the lights on. Go see Mae at the trading post, then Hank at the gun store. Then come back. I'll have a job for you.",
		"do": ["obj:talk_sheriff"]},
	"sheriff_ch0_idle": {"speaker": "sheriff",
		"text": "Mae first, then Hank. Get some food and something that goes bang. Then come see me."},
	"sheriff_hikers": {"speaker": "sheriff",
		"text": "I need your help. Three hikers camped on Brushy Ridge. I saw their tent from the trail, but it got dark before I could climb up. Their journal is still up there. Bring it to me.",
		"choices": [
			{"text": "We'll find it.", "next": ""},
			{"text": "Which way is the ridge?", "next": "sheriff_ridge"}]},
	"sheriff_ridge": {"speaker": "sheriff",
		"text": "Follow the yellow light. The yellow diamond at the top of your screen points there too. Go in daylight if you can."},
	"sheriff_journal": {"speaker": "sheriff",
		"text": "You found it. (She reads for a long time.) \"It walks like a man... and it knew our names.\" Old Silas lives across the river. Some folks think he's crazy. I think he knows things. Go talk to him.",
		"do": ["give:journal:1:return_sheriff"]},
	"sheriff_ch2": {"speaker": "sheriff",
		"text": "Silas lives across the river. Cross the footbridge. Take a light."},
	"sheriff_fires": {"speaker": "sheriff",
		"text": "If a helicopter flies over, it needs to see us. There are three big woodpiles up on the hills. Light all three. Mae sells lamp oil to get them burning.",
		"text_easy": "If a helicopter flies over, it needs to see us. There are three big woodpiles up on the hills. Walk up to each one and press E to light it."},
	"sheriff_fires_lit": {"speaker": "sheriff",
		"text": "I saw them from my porch. Three fires! Anyone flying over will see them now. Here, take this first-aid kit. I have a feeling somebody's going to need it.",
		"do": ["obj:report_fires", "get:medkit:1"]},
	"sheriff_crash": {"speaker": "sheriff",
		"text": "I heard it come down on the east ridge. If the pilot is alive, they'll be hurt. Take bandages. Go!"},
	"sheriff_station": {"speaker": "sheriff",
		"text": "A train? Big Laurel Station hasn't seen a train in forty years. But if Jo saw one, go look. Follow the tracks up the valley."},
	"sheriff_mine": {"speaker": "sheriff",
		"text": "The old coal mine is up the west hill. Kids used to dare each other to touch the door. Nobody ever went in twice."},
	"sheriff_farm": {"speaker": "sheriff",
		"text": "The Hatchers! Ruth and Dell. They stopped coming to town weeks ago. If they're alive, bring them home. The farm is down the river, past Silas's place."},
	"sheriff_fuel": {"speaker": "sheriff",
		"text": "Wood and coal for the fire, water for the steam. Get that engine ready. I'll get the town packed up."},
	"sheriff_go": {"speaker": "sheriff",
		"text": "Everyone's here. Every last one. When you're ready, blow that whistle. Take these molotovs. If the hungry one comes, fire melts its heart.",
		"do": ["get:molotov:3"]},
	"sheriff_end": {"speaker": "sheriff",
		"text": "We made it out. All of us. I won't forget what you did."},

	# ---------------------------------------------------------- Mae Tolliver
	"mae_intro": {"speaker": "mae",
		"text": "Well, look who the storm dragged in! I'm Mae Tolliver. I buy furs, hides and meat, anything you bring out of the woods. And I sell what keeps you alive.",
		"choices": [
			{"text": "Let's trade.", "do": ["obj:visit_mae", "shop:trading_post"]},
			{"text": "Any advice?", "next": "mae_advice"}]},
	"mae_advice": {"speaker": "mae",
		"text": "Cook your meat at a workbench before you eat it. And if you hear somebody call your name from the trees at night... (she whispers) ...it isn't somebody.",
		"choices": [
			{"text": "Let's trade.", "do": ["obj:visit_mae", "shop:trading_post"]},
			{"text": "Thanks, Mae.", "do": ["obj:visit_mae"]}]},
	"mae_default": {"speaker": "mae",
		"text": "Back again, and in one piece! Let's see what you've got.",
		"choices": [
			{"text": "Let's trade.", "do": ["shop:trading_post"]},
			{"text": "How do I get money?", "next": "mae_money"},
			{"text": "Heard anything lately?", "next": "mae_rumor"},
			{"text": "Bye, Mae.", "next": ""}]},
	"mae_money": {"speaker": "mae",
		"text": "Hunt! Skin what you shoot: walk up to it and press E. Bring me the furs, hides and anything strange from the monsters, and I'll pay cash. And the Sheriff pays a reward for every monster you stop.",
		"choices": [{"text": "Let's trade.", "do": ["shop:trading_post"]}, {"text": "Thanks, Mae.", "next": ""}]},
	"mae_rumor": {"speaker": "mae", "rumors": true,
		"text": "Dell Hatcher saw a man with antlers on the Pike Hollow road. Then his whole family stopped coming to town.",
		"choices": [{"text": "Let's trade.", "do": ["shop:trading_post"]}, {"text": "Bye, Mae.", "next": ""}]},
	"mae_oil": {"speaker": "mae",
		"text": "Signal fires? You'll want lamp oil, one can for each fire. I'll give you a good price.",
		"text_easy": "Signal fires? Good idea! Just walk up to each woodpile and press E. Need anything else?",
		"choices": [{"text": "Let's trade.", "do": ["shop:trading_post"]}, {"text": "Later.", "next": ""}]},
	"mae_bread": {"speaker": "mae",
		"text": "Bread for the little ones? My granddad left them a crust every day, and the mine never fell on him. Here, a fresh loaf. Put it on the flat stone by the mine door, then wait for three knocks.",
		"do": ["get:bread:1"],
		"choices": [{"text": "Thanks, Mae!", "next": ""}, {"text": "Let's trade.", "do": ["shop:trading_post"]}]},
	"mae_end": {"speaker": "mae",
		"text": "A city store! Lord, the prices they'll charge. Still... better than the woods.",
		"choices": [{"text": "Let's trade.", "do": ["shop:trading_post"]}, {"text": "Bye, Mae.", "next": ""}]},

	# ---------------------------------------------------------- Hank Pruitt
	"hank_intro": {"speaker": "hank",
		"text": "Hank Pruitt. (He doesn't shake your hand.) The revolver is for things that bite. The shotgun is for lots of things that bite. The rifle is for things you never want to see up close.",
		"choices": [
			{"text": "Show me what you've got.", "do": ["obj:visit_hank", "shop:gun_store"]},
			{"text": "How do I get money for a gun?", "do": ["obj:visit_hank"], "next": "hank_money"},
			{"text": "What's out there?", "next": "hank_things"}]},
	"hank_things": {"speaker": "hank",
		"text": "I don't know. It's not a man, and it's not a bear. Light hurts it. Fire hurts it more. I shot it three times last week. It ran away. It didn't fall down.",
		"choices": [
			{"text": "Show me what you've got.", "do": ["obj:visit_hank", "shop:gun_store"]},
			{"text": "Got it.", "do": ["obj:visit_hank"]}]},
	"hank_default": {"speaker": "hank",
		"text": "Back. Need bullets? The rifle's on the wall if you've got the money. The vest is in the back if you've got the sense.",
		"choices": [
			{"text": "Let's do business.", "do": ["shop:gun_store"]},
			{"text": "How do I get money for a gun?", "next": "hank_money"},
			{"text": "Any tips?", "next": "hank_tips"},
			{"text": "Mae said a Pruitt boy got lost in the woods...", "next": "hank_brother", "if": "ch>=1&ch<9"},
			{"text": "Not today.", "next": ""}]},
	"hank_money": {"speaker": "hank",
		"text": "Two ways. The Sheriff pays a reward for every monster you stop, so wait for dark and go hunting. And skin what you kill (press E on it) and sell it to Mae. Come back with cash.",
		"choices": [{"text": "Let's do business.", "do": ["shop:gun_store"]}, {"text": "Thanks.", "next": ""}]},
	"hank_brother": {"speaker": "hank",
		"text": "That was my little brother, Danny. 1979. He saw lights dancing in the woods and went to look. We never found him. (He looks away.) Don't ask me again."},
	"hank_tips": {"speaker": "hank", "rumors": true,
		"text": "Hold the right mouse button to aim. Then shoot.",
		"choices": [{"text": "Let's do business.", "do": ["shop:gun_store"]}, {"text": "Thanks.", "next": ""}]},
	"hank_station": {"speaker": "hank",
		"text": "I packed every bullet in the store. If anything follows this train, it's going to have a bad day.",
		"choices": [{"text": "Let's do business.", "do": ["shop:gun_store"]}, {"text": "Ready to go.", "next": ""}]},
	"hank_lunchbox": {"speaker": "hank",
		"text": "What's that you've got? (He goes very still.) That's Danny's lunchbox. My little brother. You found it in the mine?",
		"do": ["give:lunchbox:1:"],
		"next": "hank_lunchbox2"},
	"hank_lunchbox2": {"speaker": "hank",
		"text": "Forty years I wondered where he went. The little ones kept this safe all that time. (He holds it tight.) Thank you. Now let's go home."},

	# ---------------------------------------------------------- Old Silas Ward
	"silas_early": {"speaker": "silas",
		"text": "(An old man in a coat of patched furs stares at you.) The Sheriff hasn't sent you to me yet. She will. Everybody ends up on my porch sooner or later."},
	"silas_intro": {"speaker": "silas",
		"text": "Took you long enough. You read the journal. \"It knew our names.\" Of course it did. It listens. Out there in the dark, it listens and it learns.",
		"choices": [
			{"text": "What is it?", "next": "silas_what"},
			{"text": "How do we stay alive?", "next": "silas_how"}]},
	"silas_what": {"speaker": "silas",
		"text": "My granddaddy called it the hungry one. Some say wendigo. There's a big hairy fellow too, who just wants his woods left alone. Little ones in the old mine. And lights that dance in the woods at night.",
		"next": "silas_how"},
	"silas_how": {"speaker": "silas",
		"text": "The hungry one finds you by seeing, hearing and smelling you.",
		"next": "silas_how2"},
	"silas_how2": {"speaker": "silas",
		"text": "So turn your light off (F). Crouch (C). Hide in the bushes. Throw a rock (T) and it goes to look. Walk through the river and it can't smell you.",
		"next": "silas_how3"},
	"silas_how3": {"speaker": "silas",
		"text": "If it gets close, shine your light in its eyes, or use fire. It hates fire.",
		"next": "silas_deal"},
	"silas_deal": {"speaker": "silas",
		"text": "I'll teach you more. But I'm old and hungry, and the deer don't come near me any more. Bring me a deer hide.",
		"text_easy": "I'll teach you more. Now listen: tonight it will come close. Get inside before dark. It won't come through a door.",
		"do": ["obj:talk_silas"]},
	"silas_waiting": {"speaker": "silas",
		"text": "Deer live in the woods. Shoot one, walk up to it and press E to take the hide."},
	"silas_hide": {"speaker": "silas",
		"text": "That's a fine hide. You'll do. Now listen: tonight it will come close. Get inside before dark. It won't come through a door. But it will want you to think it might.",
		"do": ["give:hide_deer:1:hunt_deer", "xp:120"]},
	"silas_night": {"speaker": "silas",
		"text": "Get inside before dark. It will scratch at the walls. It will press its face to the glass and smile. Let it. Then sleep in the bed till morning."},
	"silas_fires": {"speaker": "silas",
		"text": "Fires on the hills? Everything out there will see them. Not just helicopters. Go in pairs."},
	"silas_crash": {"speaker": "silas",
		"text": "Saw it go down. Something big with red eyes flew right up to it. Red eyes up high mean trouble is coming."},
	"silas_rail": {"speaker": "silas",
		"text": "A way out. (He almost smiles.) The old Big Laurel railroad runs out of these mountains, all the way to the city. Old Number 9 is still up there. Hasn't moved in forty years. (He leans in.) And inside the big tunnel past the station there's an iron cage lift with a little red lamp. The Deep Line, down under the mountain. Take a good light if you ever go down."},
	"silas_knockers": {"speaker": "silas",
		"text": "The little ones were miners once. Leave them bread and they'll be friends. Hear knocking in the rocks? That's them saying hello."},
	"silas_greys": {"speaker": "silas",
		"text": "Little grey men at Pike Hollow? That's not the hungry one. Those come from the sky. They peek and poke, and they leave when the sun comes up. Stay inside."},
	"silas_lights": {"speaker": "silas",
		"text": "At night the dancing lights will copy the train lamp, to trick you into the woods. Don't follow them! Fire scares them off."},
	"silas_go": {"speaker": "silas",
		"text": "Me? On a train? (He grumbles.) Fine. Somebody has to tell you what's chasing you."},
	"silas_lore": {"speaker": "silas", "rumors": true,
		"text": "The little ones were miners once. They dug too deep."},
	"silas_skin": {"speaker": "silas",
		"text": "(Silas goes pale.) You've got her skin, child. The Hollow Witch's own. She takes it off to walk about as an old woman, and puts it on to run as the white doe. Throw it on my fire, and she can never wear it again.",
		"choices": [
			{"text": "Burn it.", "do": ["flag:witch_free"], "next": "silas_burned"},
			{"text": "Not yet.", "next": ""}]},
	"silas_burned": {"speaker": "silas",
		"text": "(The white skin curls up in the flames, and the wind lets out a long, long sigh.) There. Hear that? She's free of it. No more white doe, no more old woman in the trees. Just Nell. Go and see her."},

	# ---------------------------------------------------------- Granny Nell, the herb woman (the Hollow Witch)
	"nell_default": {"speaker": "nell",
		"text": "Hello, dearie. Herbs for whatever ails you. Mint for a sore belly, willow bark for a headache, and a good bandage for everything else.",
		"choices": [
			{"text": "Can I have a bandage?", "next": "nell_bandage", "if": "!has:bandage&!flag:nell_bandages"},
			{"text": "Have you seen the white doe?", "next": "nell_doe"},
			{"text": "Where do you live?", "next": "nell_where"},
			{"text": "Bye, Granny Nell.", "next": ""}]},
	"nell_bandage": {"speaker": "nell", "do": ["get:bandage:2", "flag:nell_bandages"],
		"text": "Here, two of them. Wrap them tight. Folks get hurt in these woods. (She smiles.) Even old folks."},
	"nell_doe": {"speaker": "nell",
		"text": "(Her eyes go very still.) Plenty of deer in these hills, dearie. Best leave the white one be."},
	"nell_where": {"speaker": "nell",
		"text": "Oh, way up the hollow, past Silas Ward's place. Nobody visits. Nobody should."},
	"nell_hurt": {"speaker": "nell", "do": ["flag:nell_clue"],
		"text": "Oh! This? I caught it on the stove door. Silly old Nell. (She pulls her shawl over the bandage, and won't look at you.)",
		"choices": [
			{"text": "Where do you live, Granny Nell?", "next": "nell_home"},
			{"text": "Get well soon.", "next": ""}]},
	"nell_home": {"speaker": "nell",
		"text": "Way up the hollow, past Silas Ward's place. Nobody visits. (She leans close.) Nobody SHOULD visit, dearie. Not after dark."},
	"nell_after": {"speaker": "nell",
		"text": "(She holds her bandage and watches you.) Run along home now, dearie. It'll be dark soon."},
	"nell_free": {"speaker": "nell",
		"text": "I feel light as a feather. That old skin had hold of me for sixty years, and you set me free. Thank you, dearie.",
		"choices": [
			{"text": "Are you all right now?", "next": "nell_gift", "if": "!flag:nell_gift"},
			{"text": "Can I have a bandage?", "next": "nell_bandage", "if": "flag:nell_gift&!has:bandage"},
			{"text": "Bye, Granny Nell.", "next": ""}]},
	"nell_gift": {"speaker": "nell", "do": ["gift:medkit:2", "flag:nell_gift"],
		"text": "Right as rain. Here, take these, and come by whenever you need patching up. I'll never hurt a soul again. Cross my heart."},

	# ---------------------------------------------------------- Trooper Jo Reyes
	"jo_hurt": {"speaker": "jo",
		"text": "(A pilot sits by the wreck, holding her arm.) You found me! My arm's cut bad. Have you got a bandage? Mae sells them, or you can make two at a workbench."},
	"jo_bandage": {"speaker": "jo",
		"text": "(She sees your bandage.) Oh, thank you!",
		"do": ["give:bandage:1:help_jo"],
		"next": "jo_story"},
	"jo_medkit": {"speaker": "jo",
		"text": "(She sees your first-aid kit.) Oh, thank you!",
		"do": ["give:medkit:1:help_jo"],
		"next": "jo_story"},
	"jo_story": {"speaker": "jo",
		"text": "I'm Jo Reyes, State Police. I saw your fires and flew down to look. Then a white light rose out of Pike Hollow, and my engine died. Something with red eyes flew at my window.",
		"next": "jo_story2"},
	"jo_story2": {"speaker": "jo",
		"text": "My map case flew out in the crash. It's orange. Find it! I circled an old train station on it. I'll walk to town and wait for you there."},
	"jo_map": {"speaker": "jo",
		"text": "My orange map case is somewhere by the wreck. It has the train station on it."},
	"jo_town": {"speaker": "jo",
		"text": "My arm's getting better. I keep thinking about those red eyes. And that white light over Pike Hollow."},
	"jo_go": {"speaker": "jo",
		"text": "I've flown over a lot of mountains. Never left one by train. Let's go!"},

	# ---------------------------------------------------------- Earl Bishop, the hunter
	"earl_intro": {"speaker": "earl",
		"text": "(A man jumps up with a rifle, then lowers it.) People! Real people! I'm Earl Bishop. My friend Wade and I came up here hunting.",
		"next": "earl_intro2"},
	"earl_intro2": {"speaker": "earl",
		"text": "One night Wade heard me calling him from the trees. But I never called. He walked out into the dark, and he never came back. I've hidden in here ever since.",
		"next": "earl_intro3"},
	"earl_intro3": {"speaker": "earl",
		"text": "That old train out there is Number 9. Go take a look at her. Press E at the front."},
	"earl_engine": {"speaker": "earl",
		"text": "Go look at the engine. Walk up to the front of the train and press E."},
	"earl_mine": {"speaker": "earl",
		"text": "The railroad crew's toolbox is in the old coal mine, up the west hill. And the steam valve is broken. Ruth Hatcher's granddad drove this train. Maybe her family kept spare parts."},
	"earl_farm": {"speaker": "earl",
		"text": "We still need a steam valve. Try the Hatchers' farm at Pike Hollow."},
	"earl_fuel": {"speaker": "earl",
		"text": "Wood and coal go in the coal car behind the engine. Water comes from the tower. Then she'll run!"},
	"earl_wade": {"speaker": "earl", "do": ["flag:earl_told"],
		"text": "(Earl stares at the orange cap.) That's Wade's. He's ALIVE? Down under the mountain, with the little ones? (He grips your arm.) First we get everybody home. Then I'm coming back for him, every day, till I find him."},
	"earl_go_hope": {"speaker": "earl",
		"text": "A real steam train. Wade's going to love this. (He pats the orange cap in his pocket.) First we get everybody home. Then I'm coming back for him."},
	# ---------- Cryptid Forest 2: the Deep Line
	"earl_p2": {"speaker": "earl",
		"text": "We brought Number 9 back up here for one reason. Listen. At night I hear knocking from under the mountain, and once... I'd swear it was Wade, calling my name for real. There's an old cage lift in the big tunnel past the station. The Deep Line. Find him. Please. Take a good light.",
		"choices": [{"text": "We'll find him, Earl.", "next": ""}, {"text": "Where's the big tunnel?", "next": "earl_p2_where"}]},
	"earl_wade_p2": {"speaker": "earl", "do": ["flag:earl_told"],
		"text": "(Earl turns the orange cap over in his hands.) That's Wade's. You found it down there? On an iron gate, going on toward Cinder Gap? (He laughs, and wipes his eyes.) He's ALIVE. Thank you. Thank you. Now we know where to look.",
		"next": "earl_password"},
	"earl_password": {"speaker": "earl",
		"text": "But listen. The hungry one copies voices. So if you ever hear Wade, ask him what we call my camp coffee. Only Wade knows that."},
	"earl_phone_go": {"speaker": "earl",
		"text": "Hear that? Ringing, way down under the tunnel. That old phone in the lamp room hasn't rung in forty years. Go and answer it! Ride the cage lift down."},
	"earl_mudsoup": {"speaker": "earl",
		"text": "Mud soup? He said MUD SOUP? (Earl laughs till he cries.) That's what Wade calls my camp coffee. Nobody else knows that, not even the hungry one. That was really him!",
		"next": "earl_mudsoup2"},
	"earl_mudsoup2": {"speaker": "earl",
		"text": "Ruth's granddad drove Number 9 down the Deep Line to Cinder Gap, every week till '79. Ruth has his logbook, and the key to that iron gate. Hank has dynamite for the cave-in on the tunnel up to the main line. Blow it open, and we take the train to Wade!"},
	"earl_p2_blast": {"speaker": "earl",
		"text": "Get the gate key from Ruth and dynamite from Hank. Then blow open the caved-in side tunnel, just south of the lamp room, so Number 9 can come down."},
	"earl_p2_open": {"speaker": "earl",
		"text": "The way is open! (He pats Number 9's big wheel.) Hold on, Wade. We're coming."},
	"sheriff_p2_line": {"speaker": "sheriff",
		"text": "We got everybody home. Now we bring Wade home too. Nobody gets left behind in these mountains again."},
	"hank_p2_wait": {"speaker": "hank",
		"text": "Earl says the phone down there is ringing. Go on and answer it. I'll be here.",
		"choices": [{"text": "Let's do business.", "do": ["shop:gun_store"]}, {"text": "Thanks, Hank.", "next": ""}]},
	"hank_dynamite": {"speaker": "hank", "do": ["get:dynamite:1"],
		"text": "Dynamite. Old mining stuff, but it's still good. Set it at the cave-in, light it, and then RUN, back up the line to the lamp room. Don't you stand anywhere near it."},
	"ruth_key": {"speaker": "ruth", "do": ["get:gate_key:1"],
		"text": "Granddad's logbook. \"Big Laurel to Cinder Gap, every Tuesday, 1951 to 1979.\" And this was tucked in the back: the key to the iron gate on the Deep Line. (She presses it into your hand.) He always said that gate was to keep things IN."},
	"ruth_p2": {"speaker": "ruth",
		"text": "My granddad drove Number 9 down the Deep Line every week. I never thought I'd ride it myself."},
	"dell_p2": {"speaker": "dell",
		"text": "Grandma wasn't going to let Number 9 go without a Hatcher aboard. So here I am."},
	"mae_p2": {"speaker": "mae",
		"text": "Somebody has to feed a search party. I've got the boxcar stocked. What do you need?",
		"choices": [{"text": "Let's trade.", "do": ["shop:trading_post"]}, {"text": "Thanks, Mae.", "next": ""}]},
	"earl_p2_after": {"speaker": "earl",
		"text": "Cinder Gap. Four miles of dark tunnel past that gate. (He pats the cap in his pocket.) We'll need the old train for that. Rest up. We're going after him."},
	"earl_p2_where": {"speaker": "earl",
		"text": "Follow the railroad past the water tower, all the way up the valley to where it goes into the mountain. Look for a little red lamp inside. Press E in the cage."},
	"sheriff_p2": {"speaker": "sheriff",
		"text": "We got everybody home. Now we bring Wade home too. Earl thinks he's down that old cage lift in the big tunnel. Take lights, stay together, and come back safe."},
	"hank_p2": {"speaker": "hank",
		"text": "Down the Deep Line? Take bullets. And a light. Mostly a light.",
		"choices": [{"text": "Let's do business.", "do": ["shop:gun_store"]}, {"text": "Thanks, Hank.", "next": ""}]},
	"silas_p2": {"speaker": "silas",
		"text": "The Deep Line. The company's mine caught fire in '79, clear over at Cinder Gap. Everybody got out, but nobody's ridden that lift since. Mind the bad air, child. And if a light comes at you in the dark, it isn't always what it looks like. Iron, child. Stay near the iron."},
	"jo_p2": {"speaker": "jo",
		"text": "Under the mountain? I'd fly you over it if I still had a helicopter. Keep your light on, and stay together."},
	"earl_go": {"speaker": "earl",
		"text": "Wade would've loved this. A real steam train. (He wipes his eyes.) Let's go."},

	# ---------------------------------------------------------- the hikers
	"maya_intro": {"speaker": "maya",
		"text": "You found us! I'm Maya. That's Ben and Leo. We're the hikers. We hid in the mine.",
		"next": "maya_intro2"},
	"maya_intro2": {"speaker": "maya",
		"text": "The big hairy one tore our tent. We were camping on his ridge. Then the hungry one called to us in each other's voices. We ran. The little ones knocked on the rocks and showed us inside. They kept us safe.",
		"next": "maya_intro3"},
	"maya_intro3": {"speaker": "maya",
		"text": "We found this deep in the mine. An old lunchbox. It says D. PRUITT. Somebody must miss it. Oh, and the toolbox you want is just inside the door!",
		"do": ["get:lunchbox:1"]},
	"maya_toolbox": {"speaker": "maya",
		"text": "The red toolbox is just inside the mine door. Then we'll go to town with you!"},
	"maya_town": {"speaker": "maya",
		"text": "A real bed in town! And nobody calling our names at night."},
	"ben_line": {"speaker": "ben",
		"text": "Don't ever answer the voices in the trees. Not even if it sounds like your mom."},
	"leo_line": {"speaker": "leo",
		"text": "The little ones shared their mushrooms with us. They taste like dirt. Still, they saved our lives."},

	# ---------------------------------------------------------- the Hatchers
	"ruth_intro": {"speaker": "ruth",
		"text": "Get inside, quick! The little grey men come every night now. They came in 1955 too, when my granddad was a boy.",
		"next": "ruth_intro2"},
	"ruth_intro2": {"speaker": "ruth",
		"text": "They peek in the windows and poke at the roof. They can't come in. Stay inside till they leave. Shine your light at them. They hate it."},
	"ruth_wait": {"speaker": "ruth",
		"text": "Stay inside! Shine your light at the windows. They'll leave soon."},
	"ruth_valve": {"speaker": "ruth",
		"text": "They're gone. Thank you. My granddad drove Number 9 long ago. He kept this steam valve on the mantel his whole life. Take it, and take us with you!",
		"do": ["get:brass_valve:1"]},
	"ruth_town": {"speaker": "ruth",
		"text": "Granddad always said Number 9 would run again someday."},
	"dell_siege": {"speaker": "dell",
		"text": "I told Mae I saw a man with antlers on our road. Then the little grey men came. We've been hiding in here for weeks."},
	"dell_town": {"speaker": "dell",
		"text": "Nobody believed me about the man with antlers. They believe me now."},
}

const RUMORS := {
	"mae_rumor": [
		"Dell Hatcher saw a man with antlers on the Pike Hollow road. Then his whole family stopped coming to town.",
		"Little folk live in the old mine. Granddad left them a crust of bread every day. The mine never fell on him.",
		"Lights dance in the woods at night. Pretty. Don't follow them. That's how the Pruitt boy got lost in 1979.",
		"Bears are bold this year. Something is pushing them down off the hills.",
		"Ruth Hatcher's granddad swore little grey men came to the farm in 1955. Big black eyes, he said.",
		"There's a white doe in the hollow with a woman's eyes. Mama called her the Hollow Witch. Lead goes right through her. Only silver hurts her.",
		"Something's been getting into the Hatchers' chickens. Grey, no hair, spines down its back. They say chupacabra.",
		"Bring me a white deer hide and I'll pay you more than for anything else in this store. Nobody ever has.",
		"Granny Nell comes down from the hollow for salt and thread. Been old as long as anyone can remember. Funny, that.",
		"Old Jack Hollis shot the tail off some critter once and kept it. It came scratching at his door every night after. Give it back, I always say.",
		"The loggers had a saying: walk the woods at night, look behind you now and then. Something called a hidebehind gets the ones who never look back.",
		"A newspaper man over in Grafton saw it by the Tygart River in '64. Taller than a door, white as a bedsheet, and no head at all. Fishermen say it walks our river now, after dark.",
	],
	"hank_tips": [
		"Hold the right mouse button to aim. Then shoot. Shooting from the hip is for movies.",
		"Make a molotov at a workbench: lamp oil and cloth. Throw it with V, then step back. Fire burns you too.",
		"Dry bushes burn fast. Set them on fire between you and a monster. But mind the wind.",
		"The shotgun loads one shell at a time. Reload when it's quiet, not when it's close.",
		"The rifle has a scope. It's slow, so make every shot count.",
		"Monsters hear gunshots from far away. Sometimes the knife is smarter.",
		"My granddad's silver derringer is for the white doe. Lead won't touch her. Silver bullets, or melt a silver dollar at a workbench.",
	],
	"silas_lore": [
		"The little ones were miners once. They dug too deep. Hear knocking in the rocks? Get out, or bring bread.",
		"The big hairy fellow jumps on rooftops to scare you outside. Don't go out.",
		"The dancing lights don't fear your flashlight. They are light. Fire, though...",
		"Running water. Always remember running water. And the hungry one? It has a heart of ice. Only fire melts it.",
		"Red eyes up high, on a roof or a tower. When you see them, trouble is coming.",
		"A deer that doesn't run, and stands up like a person? That's no deer. That's the old woman of the hollow. Silver, child. Only silver.",
		"At night she walks as an old woman in a shawl and calls to you from the trees. Keep your light on her and she'll be gone.",
		"Hurt the white doe with silver, then look about town the next day. Whoever is hurt in the same spot... that's her.",
		"Hear a twig snap behind you, and nothing's there when you turn? That's a hidebehind. It can't move while anybody's looking at it. Out in the woods, watch each other's backs.",
		"Long bushy tail, big yellow eyes, comes scratchin' at your walls at night? That's a tailypo. Take its tail and it'll come for it every night. Give it back, child, and it'll leave you be.",
		"There's an iron cage lift inside the big tunnel at the end of the line. The Deep Line. The company's mine caught fire in '79, clear over at Cinder Gap. Everybody got out, but nobody's ridden that lift since... and its little red lamp still glows. Knockers' doing, I'd say.",
		"The white thing on the riverbank has no head, so it has no eyes. Your light means nothing to it, but it hears every step and every splash, so the river won't save you from that one. Crouch low and creep on by, or toss a stone the other way.",
	],
}


static func check(cond: String, ctx: Dictionary) -> bool:
	if cond == "":
		return true
	for part in cond.split("&"):
		var p: String = part.strip_edges()
		var neg := p.begins_with("!")
		if neg:
			p = p.substr(1)
		var ok := false
		if p.begins_with("ch>="):
			ok = int(ctx["chapter"]) >= int(p.substr(4))
		elif p.begins_with("ch<"):
			ok = int(ctx["chapter"]) < int(p.substr(3))
		elif p.begins_with("ch="):
			ok = int(ctx["chapter"]) == int(p.substr(3))
		elif p.begins_with("has:"):
			var items: Dictionary = ctx["items"]
			ok = int(items.get(p.substr(4), 0)) > 0
		elif p.begins_with("done:"):
			var prog: Dictionary = ctx["progress"]
			ok = prog.get(p.substr(5), false) == true
		elif p.begins_with("flag:"):
			var flags: Dictionary = ctx["flags"]
			ok = flags.has(p.substr(5))
		elif p == "easy":
			ok = bool(ctx.get("easy", false))
		elif p == "p2":
			ok = bool(ctx.get("part2", false))
		if neg:
			ok = not ok
		if not ok:
			return false
	return true


static func entry_for(npc: String, ctx: Dictionary) -> String:
	for e in ENTRIES.get(npc, []):
		if check(str(e[0]), ctx):
			return str(e[1])
	return ""


## Where an NPC should stand right now ("" = not here yet). NPCs without rules stay home ("home").
static func place_for(npc: String, ctx: Dictionary) -> String:
	if not NPC_PLACES.has(npc):
		return "home"
	for e in NPC_PLACES[npc]:
		if check(str(e[0]), ctx):
			return str(e[1])
	return "home"
