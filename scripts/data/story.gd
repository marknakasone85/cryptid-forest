class_name Story
extends RefCounted
## Story chapters, objectives and all NPC dialogue.
##
## Objective types:
##   talk  - finish a conversation that completes it (via a dialogue "do": "obj:<id>")
##   visit - walk within `radius` of a named location
##   give  - hand an item to an NPC through dialogue ("give:<item>:<count>:<obj id>")
##   light - light `count` signal fires
##   survive - live until the next dawn after the chapter starts
##   day   - reach day `count`
##   search - interact with something at a location (gives `item`)
##
## Dialogue node: {speaker, text, choices:[{text, next, do:[...], if:"cond"}], next, do}
## Conditions (joined with "&"): ch=N  ch>=N  has:item  done:obj  !done:obj  flag:name

const NPCS := {
	"sheriff": {"name": "Sheriff Ada Calloway", "color": Color(0.85, 0.7, 0.4), "role": "County Sheriff"},
	"mae": {"name": "Mae Tolliver", "color": Color(0.9, 0.55, 0.6), "role": "Trading Post", "shop": "trading_post"},
	"hank": {"name": "Hank Pruitt", "color": Color(0.55, 0.7, 0.85), "role": "Guns & Tackle", "shop": "gun_store"},
	"silas": {"name": "Old Silas Ward", "color": Color(0.6, 0.8, 0.5), "role": "Trapper"},
}

const CHAPTERS := [
	{"title": "Welcome to Hollow Creek",
		"intro": "The bus never made it over the pass. A rockslide took the Route 9 bridge, and the phones died the same night. You walked the last miles into Hollow Creek as the sun went down.",
		"objectives": [
			{"id": "talk_sheriff", "type": "talk", "text": "Talk to Sheriff Calloway", "npc": "sheriff",
				"hint": "Walk to the yellow light and press E to talk to the Sheriff."},
			{"id": "visit_mae", "type": "talk", "text": "Visit Tolliver's Trading Post", "npc": "mae",
				"hint": "Go into the trading post (yellow light) and press E to talk to Mae."},
			{"id": "visit_hank", "type": "talk", "text": "See Hank at the gun store", "npc": "hank",
				"hint": "Go into the gun store (yellow light) and press E to talk to Hank."},
		]},
	{"title": "The Missing Hikers",
		"intro": "Three hikers went up Brushy Ridge a week ago. Only their tent came back into view.",
		"objectives": [
			{"id": "reach_camp", "type": "visit", "text": "Find the hikers' camp on Brushy Ridge", "location": "hiker_camp", "radius": 14.0,
				"hint": "Follow the yellow light up the hill to the hikers' camp."},
			{"id": "find_journal", "type": "search", "text": "Search the camp", "location": "hiker_camp", "item": "journal",
				"hint": "At the camp, find the glowing book and press E on it."},
			{"id": "return_sheriff", "type": "give", "text": "Bring the journal to the sheriff", "npc": "sheriff",
				"hint": "Take the journal back to the Sheriff (yellow light) and press E."},
		]},
	{"title": "What Silas Knows",
		"intro": "\"It walks like a man until it doesn't. It knew our names.\"",
		"objectives": [
			{"id": "talk_silas", "type": "talk", "text": "Find Old Silas at his shack across the river", "npc": "silas",
				"hint": "Cross the bridge, find Old Silas (yellow light) and press E."},
			{"id": "hunt_deer", "type": "give", "text": "Bring Silas a deer hide", "npc": "silas", "easy_auto": true,
				"hint": "Follow the yellow light to a deer. Shoot it, walk up to it and press E to skin it.",
				"hint_easy": "Talk to Old Silas again (yellow light)."},
			{"id": "survive_1", "type": "survive", "text": "Survive the night",
				"hint": "Go into a cabin (yellow light), walk to the bed and press E to sleep until morning."},
		]},
	{"title": "Signal Fires",
		"intro": "If anyone is flying the ridges, three fires will tell them someone is still alive in Hollow Creek.",
		"objectives": [
			{"id": "light_fires", "type": "light", "text": "Light the 3 signal fires", "count": 3,
				"hint": "Buy lamp oil from Mae, then walk to each signal fire (yellow light) and press E.",
				"hint_easy": "Walk to each signal fire on the hills (yellow light) and press E to light it."},
			{"id": "report_fires", "type": "talk", "text": "Tell the sheriff the fires are lit", "npc": "sheriff",
				"hint": "Go back to the Sheriff (yellow light) and press E."},
		]},
	{"title": "No One Is Coming",
		"intro": "The helicopter came over at dawn. Something brought it down in the hollow.",
		"objectives": [
			{"id": "survive_week", "type": "day", "text": "Survive until Day 7", "count": 7,
				"hint": "Get to Day 7. Each evening, sleep in a cabin bed (press E) to skip the night."},
			{"id": "ask_way_out", "type": "talk", "text": "Ask Silas about another way out", "npc": "silas",
				"hint": "Go see Old Silas (yellow light) and press E."},
		]},
	{"title": "To be continued: The Station",
		"intro": "Somewhere up the gorge, an old coal engine waits on a forgotten siding. More story coming soon!",
		"objectives": []},
]

# Which conversation an NPC starts with, first match wins.
const ENTRIES := {
	"sheriff": [
		["ch=0&!done:talk_sheriff", "sheriff_intro"],
		["ch=0", "sheriff_ch0_idle"],
		["ch=1&has:journal", "sheriff_journal"],
		["ch=1", "sheriff_hikers"],
		["ch=2", "sheriff_ch2"],
		["ch=3&done:light_fires", "sheriff_fires_lit"],
		["ch=3", "sheriff_fires"],
		["ch>=4", "sheriff_nobody"],
	],
	"mae": [
		["!done:visit_mae", "mae_intro"],
		["ch=3", "mae_oil"],
		["", "mae_default"],
	],
	"hank": [
		["!done:visit_hank", "hank_intro"],
		["", "hank_default"],
	],
	"silas": [
		["ch<2", "silas_early"],
		["ch=2&!done:talk_silas", "silas_intro"],
		["ch=2&!done:hunt_deer&has:hide_deer", "silas_hide"],
		["ch=2&!done:hunt_deer", "silas_waiting"],
		["ch=2", "silas_night"],
		["ch=3", "silas_fires"],
		["ch=4&!done:ask_way_out&done:survive_week", "silas_rail"],
		["ch=4", "silas_wait_week"],
		["", "silas_lore"],
	],
}

const NODES := {
	# ---------------------------------------------------------- Sheriff Ada Calloway
	"sheriff_intro": {"speaker": "sheriff",
		"text": "Well. You'd be the ones off the bus. Ada Calloway, county sheriff. What's left of the county, anyway.",
		"choices": [
			{"text": "What happened to the road?", "next": "sheriff_intro2"},
			{"text": "Where exactly are we?", "next": "sheriff_intro2"}]},
	"sheriff_intro2": {"speaker": "sheriff",
		"text": "Hollow Creek. Old coal town. Three hundred souls once, forty-some now. A rockslide took the Route 9 bridge two nights back, and the phones went the same night. Nobody in, nobody out.",
		"next": "sheriff_intro3"},
	"sheriff_intro3": {"speaker": "sheriff",
		"text": "So here's how it is. You stay in town after dark. Lights stay on, doors stay shut. Mae's trading post buys and sells most anything, and Hank down the street has guns. Get yourselves supplied.",
		"choices": [
			{"text": "Why stay in after dark?", "next": "sheriff_why"},
			{"text": "We can manage.", "do": ["obj:talk_sheriff"]}]},
	"sheriff_why": {"speaker": "sheriff",
		"text": "Folks have gone missing. Two hunters. A family up Pike Hollow. Last week, three hikers on Brushy Ridge. (She looks past you at the treeline.) I don't know what it is. I know it doesn't like the lights.",
		"do": ["obj:talk_sheriff"]},
	"sheriff_ch0_idle": {"speaker": "sheriff",
		"text": "Mae first, then Hank. Get some food in you and something that goes bang. Come see me after."},
	"sheriff_hikers": {"speaker": "sheriff",
		"text": "You handle yourselves better than most. I need a favor I've got no right to ask. Those hikers' camp is up on Brushy Ridge. I found their tent, but not them. There was a journal I couldn't reach before dark. Bring it to me, whatever's in it.",
		"choices": [
			{"text": "We'll find it.", "next": ""},
			{"text": "Which way is the ridge?", "next": "sheriff_ridge"}]},
	"sheriff_ridge": {"speaker": "sheriff",
		"text": "Follow your compass to the camp marker. It's a steep climb through thick woods. Go in daylight if you can. If you can't, keep your light on and your head up."},
	"sheriff_journal": {"speaker": "sheriff",
		"text": "You found it. (She reads for a long time.) \"It walks like a man until it doesn't. It knew our names.\" ...Old Silas Ward lives across the river. Half this town thinks he's crazy. The other half thinks he's the only one who isn't. Go talk to him.",
		"do": ["give:journal:1:return_sheriff"]},
	"sheriff_ch2": {"speaker": "sheriff",
		"text": "Silas's shack is across the river, on the far bank. Take a light. And don't let him talk you into anything foolish."},
	"sheriff_fires": {"speaker": "sheriff",
		"text": "The state police will fly the ridges once this weather breaks. There are three old fire-watch piles up top. Light all three and they'll know someone's alive down here. Mae sells lamp oil to get them going."},
	"sheriff_fires_lit": {"speaker": "sheriff",
		"text": "I watched them from the porch. Three fires, plain as day. God help us, maybe somebody else saw them too.",
		"do": ["obj:report_fires"]},
	"sheriff_nobody": {"speaker": "sheriff",
		"text": "The helicopter came over at dawn and circled the north fire. Then something hit it, and I heard it go down in the hollow. Nobody's coming. Not soon. We hold on, and we find another way."},

	# ---------------------------------------------------------- Mae Tolliver
	"mae_intro": {"speaker": "mae",
		"text": "Well, look what the storm dragged in! Mae Tolliver. My store, my rules, my prices, and they're fair, whatever Hank tells you. I buy hides, furs, meat, anything you bring out of them woods. And I sell what keeps you breathing.",
		"choices": [
			{"text": "Let's trade.", "do": ["obj:visit_mae", "shop:trading_post"]},
			{"text": "Any advice for newcomers?", "next": "mae_advice"}]},
	"mae_advice": {"speaker": "mae",
		"text": "Drink from the creek if you must. Eat what you kill, and cook it at a workbench stove first, unless you like your insides on the outside. And if you hear somebody call your name from the trees at night... (she lowers her voice) ...it ain't somebody.",
		"choices": [
			{"text": "Let's trade.", "do": ["obj:visit_mae", "shop:trading_post"]},
			{"text": "Thanks, Mae.", "do": ["obj:visit_mae"]}]},
	"mae_default": {"speaker": "mae",
		"text": "Back again, and in one piece! Let's see what you've brought me.",
		"choices": [
			{"text": "Let's trade.", "do": ["shop:trading_post"]},
			{"text": "Heard anything lately?", "next": "mae_rumor"},
			{"text": "Just passing through.", "next": ""}]},
	"mae_rumor": {"speaker": "mae", "rumors": true,
		"text": "Dell Hatcher swears he saw a man with antlers on the Pike Hollow road. Dell also swears his truck runs on moonshine, so.",
		"choices": [{"text": "Let's trade.", "do": ["shop:trading_post"]}, {"text": "Goodbye, Mae.", "next": ""}]},
	"mae_oil": {"speaker": "mae",
		"text": "Signal fires? Ada's had that idea before. You'll want lamp oil: one can for each pile. I'll give you a neighbor's price.",
		"choices": [{"text": "Let's trade.", "do": ["shop:trading_post"]}, {"text": "Later.", "next": ""}]},

	# ---------------------------------------------------------- Hank Pruitt
	"hank_intro": {"speaker": "hank",
		"text": "Hank Pruitt. (He doesn't offer a hand.) You want a weapon, I've got some. Free advice: the revolver's for things that bite. The shotgun's for things that bite in groups. The rifle's for things you never want to see up close.",
		"choices": [
			{"text": "Show me what you've got.", "do": ["obj:visit_hank", "shop:gun_store"]},
			{"text": "What do you know about the... things?", "next": "hank_things"}]},
	"hank_things": {"speaker": "hank",
		"text": "Things. (He sets down the rag.) Two tours. I know what a man sounds like walking in the woods. Whatever's been circling this town at night isn't a man and it isn't a bear. Light hurts it. Fire hurts it more. I put three rounds in something last Tuesday. It ran. It didn't fall.",
		"choices": [
			{"text": "Show me what you've got.", "do": ["obj:visit_hank", "shop:gun_store"]},
			{"text": "Noted.", "do": ["obj:visit_hank"]}]},
	"hank_default": {"speaker": "hank",
		"text": "Back. Need ammo? Rifle's on the wall if you've got the money. Kevlar's in the back if you've got the sense.",
		"choices": [
			{"text": "Let's do business.", "do": ["shop:gun_store"]},
			{"text": "Any tips?", "next": "hank_tips"},
			{"text": "Not today.", "next": ""}]},
	"hank_tips": {"speaker": "hank", "rumors": true,
		"text": "Aim down the sights. Right mouse. Hip-firing is for movies. Breathe out, then squeeze.",
		"choices": [{"text": "Let's do business.", "do": ["shop:gun_store"]}, {"text": "Thanks.", "next": ""}]},

	# ---------------------------------------------------------- Old Silas Ward
	"silas_early": {"speaker": "silas",
		"text": "(An old man in a coat of patched furs watches you without blinking.) Ada hasn't sent you to me yet. She will. Everybody ends up on my porch eventually. Usually too late."},
	"silas_intro": {"speaker": "silas",
		"text": "Took you long enough. You read the journal. \"It knew our names.\" Course it did. It listens. That's all it does out there in the dark: listens, and learns.",
		"choices": [
			{"text": "What is it?", "next": "silas_what"},
			{"text": "How do we survive it?", "next": "silas_how"}]},
	"silas_what": {"speaker": "silas",
		"text": "My granddaddy called it the hungry one. You'd say wendigo, like a word makes it smaller. There's the big hairy fella too. He's not cruel, just territorial, but he'll kill you all the same. The little ones in the old mine. And the lights that dance in the hollow.",
		"next": "silas_how"},
	"silas_how": {"speaker": "silas",
		"text": "It hunts with eyes, ears and nose, so give it nothing. Put your light out and it can't see you so far. Crouch and go slow, and it can't hear you. Hide in the brush. Throw a stone (T) and it'll go and look. Cross running water and it loses your smell. And when it's close? Shine a light in its eyes. Burn it. Then it remembers it's afraid.",
		"next": "silas_deal"},
	"silas_deal": {"speaker": "silas",
		"text": "I'll teach you more. But I'm old and hungry, and the deer don't come near me anymore. Bring me a deer hide and we'll talk about what comes next.",
		"text_easy": "I'll teach you more. I've got a deer hide drying out back, so that's one less job for you. Now listen: tonight it'll come close. Find walls before dark. It won't come through a door.",
		"do": ["obj:talk_silas"]},
	"silas_waiting": {"speaker": "silas",
		"text": "Deer come down to drink at dusk. Downwind, crouched, light off. Shoot one, then walk up to it and press E to take the hide."},
	"silas_hide": {"speaker": "silas",
		"text": "That's a fine hide. Clean cut. You'll do. Now listen: tonight it'll come close. Find walls. It won't come through a door. Never has, never will. But it'll want you to think it might.",
		"do": ["give:hide_deer:1:hunt_deer", "xp:120"]},
	"silas_night": {"speaker": "silas",
		"text": "Find walls before dark. It'll scratch. It'll knock. It'll press its face to the glass and smile. Let it."},
	"silas_fires": {"speaker": "silas",
		"text": "Fires on the ridges. Ada's idea? It'll see them too. Everything will. Go in pairs."},
	"silas_wait_week": {"speaker": "silas",
		"text": "Still alive? Keep it that way a few more days. Then come see me. I've been thinking about a way out."},
	"silas_rail": {"speaker": "silas",
		"text": "A way out. (He laughs, without much in it.) There's the old Big Laurel spur, a coal line that runs east out of these mountains all the way to the city. Hasn't run in forty years. There's a station up the gorge, and an engine rusting on the siding. Old Number 9.",
		"next": "silas_rail2"},
	"silas_rail2": {"speaker": "silas",
		"text": "You'd need coal, wood, tools and parts. And you'd need to find the station first. That's a long walk through bad country.",
		"do": ["obj:ask_way_out", "flag:rail_hint"]},
	"silas_lore": {"speaker": "silas", "rumors": true,
		"text": "The little ones were miners once. Dug too deep. Forgot what daylight was for."},
}

const RUMORS := {
	"mae_rumor": [
		"Dell Hatcher swears he saw a man with antlers on the Pike Hollow road. Dell also swears his truck runs on moonshine, so.",
		"Little folk in the old mine. The Cornish men called them knockers. Knock before a cave-in, steal your tools if you turn your back. Granddaddy left them a crust of his lunch every day. He never got buried.",
		"Lights in the hollow at night, dancing. Pretty. Don't follow them. That's how the Pruitt boy got lost in '79. Folks say it's just the old train lamps reflecting. Train hasn't run in forty years.",
		"Bears are bold this year. Something's pushing them down off the ridges.",
	],
	"hank_tips": [
		"Aim down the sights with the right mouse button. Hip-firing is for movies. Breathe out, then squeeze.",
		"Lamp oil and a rag in a bottle. Light it, throw it (V), then back off. Fire doesn't care whose side you're on.",
		"Dry laurel goes up like paper. Set the brush alight between you and them, but mind the wind.",
		"Shotgun loads one shell at a time. Don't wait till it's empty. Top it off when it's quiet.",
		"The rifle has a scope. Work the bolt after every shot, so count your rounds.",
		"Things out there hear a gunshot from a long way off. Sometimes the knife is smarter.",
	],
	"silas_lore": [
		"The little ones were miners once. Dug too deep. Forgot what daylight was for. Hear knocking in the rock, you get out.",
		"The big fella throws himself on rooftops to scare you out. Don't go out.",
		"The lights in the hollow, the fairies, don't fear your flashlight. They are light. Fire, though...",
		"Running water. Always remember running water. And that hungry one? There is a heart of ice in it. Fire is the only thing that ever melted one.",
		"The more it eats, the bigger it gets, and the hungrier. Greed, that\'s what it is. Greed with antlers.",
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
