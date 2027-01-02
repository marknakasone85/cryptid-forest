# Survive Cryptid Forest — Design Document

*Called "Cryptid Forest" and "Cryptid Forest 2" until 0.17.1. Since 0.17.2 (28 December 2026) the games are Survive
Cryptid Forest, Part 1 and Part 2. What must keep the old name: `config/name` in project.godot (it names the save folders), the
bundle IDs, the network tag and this repository. Below, "Cryptid Forest 2" means Part 2.*

A first-person, co-op survival horror game set in the Appalachian mountains. Built in **Godot 4**
(runs natively on Apple Silicon / M5 MacBook via Metal). Players connect over the **local network**.

> This file is the single source of truth for what the game should become. Every idea goes here,
> and each milestone below says what is built and what is still to come.

---

## The pitch

You and your friends are stranded in the hollows around **Hollow Creek**, a dying coal town deep in
the mountains. Something has been taking people. The roads are washed out and the phones are dead.
To get home you must survive day after day — hunt, trade, craft and fight — until you find the
abandoned rail station, repair the old coal train, and ride it back to the city while the creatures
of the forest try to tear it apart.

## Core pillars

1. **First person, like a shooter.** Real-feeling weapon handling: aim down sights, recoil, sway,
   reloads, limited ammunition.
2. **Co-op over the local network.** One player hosts and up to 8 join from the same Wi-Fi. Games on
   the network are found automatically.
3. **Survival.** Health and stamina always; hunger and thirst on **Hard** difficulty. Hunt animals and eat
   them, drink from rivers. Difficulty modes: Easy, Normal, Hard (chosen by the host).
4. **Horror.** Darkness, fog and sound. Cryptids stalk you and only show themselves when it's too late.
   Dynamic music swells when monsters get close.
5. **Character and story.** On-screen dialogue with the townsfolk, a story told over the weeks, and
   your own character growing in level, skills, gear and money.

## The world

- **Terrain:** Appalachian-style: forested valleys, steep ridges and mountains, creeks and rivers,
  hollows that fill with fog.
- **Time of day and fog:** a full day/night cycle with a **day survived counter**. Dusk and night are
  dangerous; fog banks roll through the valleys and make it hard to see.
- **Small towns:** safe(ish) havens with cabins to rest in, shops and traders. Monsters don't come into
  the lit town, but at night they gather at its edge to be hunted.
- **Cabins and dwellings:** monsters **won't come inside**, but they stalk them: faces at the windows,
  scratching at the door, thumping on the roof.
- **Rivers:** drink, refill a canteen, and break your scent trail so stalkers lose you.

## Creatures

| Type | Examples | Behaviour |
|---|---|---|
| Prey | squirrel, deer | Flee. Hunt them for meat and fur. |
| Predators | coyote (always alone, shy), bobcat, black bear, chupacabra (one, at night) | Attack if you get close. Bears are very strong. |
| Small monsters | dwarfs, fairies | Attack in groups or swarms. |
| The Hollow Witch | a white doe by day, an old woman at night | Only silver hurts her; anything else passes through and she vanishes. |
| Large cryptids | wendigo, bigfoot, Mothman (later: more) | Hunt you across the map with sight, hearing and scent. The Mothman flies and swoops. |
| Visitors | grey aliens | Besiege a farmhouse in packs, hate light, tumble away when hurt and come back. |

- **Everything fears fire and light.** Shine a flashlight in their eyes, wave a torch, light a flare.
- **Deceive the big ones:** they hunt by sight, sound and scent. Go dark (flashlight off), crouch, hide
  in bushes, break line of sight, throw a rock to make a noise somewhere else, or cross a river to break
  your scent trail. You can also outrun them, if your stamina lasts.

## Economy, gear and crafting

- **Money** from the Sheriff's **reward** (paid to every player for every monster stopped, x1.5 on Easy),
  $40 a chapter (not in replays), and selling **fur, meat and trophies** at the trading post ("Sell them all").
- **Gun store:** guns, ammunition and armor.
- **General store / trading post:** food, water, batteries, medkits, flares, tools and equipment.
- **Workbench** (in cabins and town): craft weapons and tools from wood, hide, cloth, scrap, etc.
- **Weapons:** hunting knife, hatchet, .357 revolver, pump shotgun, bolt-action rifle, crafted
  bow/spear/torch, flares.
- **Armor:** canvas jacket → leather duster → kevlar vest.

## Character development

- XP from hunting, fighting, quests and surviving days → levels → skill points.
- Skills: Toughness, Endurance, Marksman, Hunter (more meat and fur), Medic, Woodsman (quieter,
  harder to spot), Firekeeper, Scavenger.
- The character (level, skills, money, inventory) is saved on each player's own computer.

## Story and the ending

- **Structure:** eleven short chapters, each one a rescue or a mystery solved, told through dialogue.
  The players are young kids, so the story moves on every hour or so of play instead of waiting out
  weeks of in-game days (the original plan). Every line that says what to do is short and plain.
- **Who goes missing, and what happened to them** (Act 1 asks, Act 2 answers):
  - the three hikers (Maya, Ben, Leo): bigfoot tore their tent, the wendigo called them in each other's
    voices, and the knockers hid them in the mine. Found alive in chapter 7.
  - the two hunters: Earl hid in the station house; Wade followed a voice into the dark (lost).
  - the Pike Hollow family (Ruth and Dell Hatcher): besieged by grey aliens, rescued in chapter 8.
  - the helicopter pilot (Jo Reyes): knocked down by the greys' light and the Mothman, rescued in chapter 5.
  - Danny Pruitt, Hank's little brother (1979): followed the fairy lights; his lunchbox turns up in the
    mine and comes home to Hank.
- **Cryptid threads:** the wendigo's heart of ice melts in fire (burn it on the train ride); bigfoot is
  territorial, not cruel (he watches the train leave his woods); the knockers become friends once you
  leave them bread (no dwarf attacks for the rest of that chapter); the fairy lights copy the train lamp to lure you; red eyes up
  high (the Mothman) mean trouble is coming.
- **Characters (Hollow Creek):** Sheriff Ada Calloway, Mae Tolliver (trading post), Hank Pruitt
  (gun store), and Old Silas Ward, the hermit trapper who knows the old stories.
- **Ending: the last train out.**
  1. After several weeks, the players discover an **abandoned rail station** with an old **steam coal train**.
  2. They explore the area to gather **wood, coal, tools and parts** to repair and fuel it.
  3. On the escape ride, **cryptids attack the train**, and the players must fight them off the cars.
  4. They arrive back in the city: the game is won.

---

## Milestones

### Milestone 1 — "Hollow Creek" (first playable)
- LAN co-op: host, join by IP or from the list of games found on the network, lobby.
- First-person controller: walk, sprint, crouch, aim down sights, recoil, flashlight.
- Appalachian valley: terrain with ridges, a river, dense forest, fog, day/night cycle, day counter.
- Hollow Creek town: trading post, gun store, sheriff, Silas; NPC dialogue with on-screen text.
- Shops: buy and sell. Cabins with workbenches: craft.
- Survival: health, hunger, thirst, stamina; eat meat, drink from the river.
- Wildlife: squirrel, deer, bobcat, black bear. Hunting and skinning.
- Monsters: wendigo, bigfoot, dwarfs, fairies. Stealth and deception, fear of light and fire, cabin
  harassment.
- Weapons: knife, hatchet, revolver, shotgun, rifle, bow, torch, flares, throwable rocks.
- XP, levels, skills; dynamic horror music and sound effects (synthesized for now).
- Week 1 story chapters.

### Update 1.1 — "Fire & Fear" (done)
Molotovs, monsters that burn and flee screaming, spreading brush fires that burn everyone, lasting blood
splatter on ground and walls, knockback and stagger on hits, voices calling players' names (sometimes a
friend's) from the trees, lunge jump-scares, lamps that stutter when something is at the window, and
twig snaps from unseen stalkers. Plus a Mac app build (`tools/build_mac.sh`); Windows and Linux
builds came with 0.17.1 (`tools/build_pc.sh`).

### Update 1.2 — "Easier to play" (done)
Plain-English NEXT hints and a column of light over the next goal; talking to someone completes "talk"
goals regardless of answers; click-anywhere dialogue; a truly easy Easy mode (starter revolver and molotovs,
no lamp oil or deer hide needed, monsters slower to spot you and quicker to flee light); chapter select to
replay any reached chapter without touching the main save. Strategy stays in Normal and Hard.

### Update 1.3 — "Tap to search" (done)
Searching, butchering, lighting signal fires, reviving and drinking were broken: the interaction scan
reset the hold timer ten times a second, so the bar never filled. Now you tap E once and the bar fills by
itself while you stay close (walking away cancels). Times are shorter (search 0.9 s, butcher 1.5 s, signal
fire 2 s, revive 3 s), Easy is 40% quicker, search reach is 3 m, and woodpiles are never placed on
slopes too steep to stand on. `--search-test` walks up to one of each and taps E once.

### Update 1.4 — "Everything works" (done)
A robot (`--playthrough`) now plays the whole campaign with real key presses and clicks on every
difficulty and over LAN, then tries every feature (pause, pack, flashlight, heal, throws, slots, buy, sell,
craft, doors, sleep). Three code reviews found and fixed: corpses blocking bullets and swings, molotovs
flying through close monsters, the bow showing "EMPTY - press R", healing while down wasting bandages,
the knife bumping weapons off their keys, a crate prompt reaching through cabin walls, level-up titles
hidden by chapter titles, messages hidden behind the pack, timers running while paused, and Ctrl+click
turning into right-click on a Mac (crouch is C only now). Added sleeping in cabin beds (skips the night,
heals; co-op needs everyone indoors), the Sheriff's revolver on Normal, smarter NEXT hints and beam
(nearest deer, Mae when you have no oil, nearest bed at night), a 10 s wake-up when downed alone, and
plainer wording everywhere.

### Update 1.5 — "The Way Out" (done)
The story now runs all the way to the ending, in six new chapters after Signal Fires:
5. **The Crash:** find the helicopter on the east ridge, bandage the pilot, find her map.
6. **Big Laurel Station:** the Mothman on the water tower, Earl the hunter, Old Number 9 on the siding.
7. **Knockers in the Mine:** bread from Mae on the knockers' stone; three knocks; the hikers come out;
   the crew's toolbox.
8. **Little Grey Men:** hold the Pike Hollow farmhouse while greys peek in the windows and a saucer
   hangs overhead (an on-screen timer); Ruth gives you her granddad's steam valve.
9. **Fuel for Number 9:** fix the engine, load wood and coal (everyone's loads add up), fill the water.
10. **Last Train Out:** the whole town on the platform, Hank gets Danny's lunchbox, the whistle, then the
    ride: players stand on the flatcar and shoot while the wendigo, fairies, greys and the Mothman chase
    the train up the valley into the tunnel. You can't lose the ride (you get back up after 6 s).
11. **The End:** an ending screen naming everyone saved and remembered.

New goal types (pickup, use, deliver, siege, ride), new places (the railway with a cut track bed, the
station, the mine and tipple, the wreck, Pike Hollow farm, the tunnel), seven new NPCs, two new
creatures (grey alien, Mothman), and **name tags with a danger level and a health bar over every
creature** (green = easy for your level, yellow = a fair fight, red = run or use fire). Story review
fixes: "survive the night" only counts once you've reached it, one compass diamond (where NEXT points),
chapter intros wait until you finish talking and stay up longer, no more Day 7 wait, plainer words.

### Update 1.6 — "No dead time" (done)
Playtest feedback (Dec 2026): the story is much easier to follow, but there was lots of waiting for
night, and guns were too hard to buy because nothing said how to get money.
- **Rest at a cabin bed:** "Wait until dark" (daytime, to go hunting) or "Sleep until morning". After
  waiting for the dark, sleep opens at 22:00, so you can't skip a whole day in seconds (each new day
  makes the monsters stronger).
- **The Sheriff's reward** for every monster, paid to everyone; $40 for each chapter.
- **Shops:** Hank and Mae always offer to trade, "Need $X" instead of a greyed-out Buy, a line saying
  how to earn money, Mae's "Sell them all", a bow and arrows at Mae's, ammo says which gun it fits,
  "How do I get money?" answers, a tip the first time you skin something worth selling. Items a goal
  still needs (Silas's deer hide) are never sold by "Sell them all".
- **Fall damage counts the real drop:** getting wedged between two steep banks no longer builds up
  "fall speed" that hurt you badly on a tiny landing (the test robot found it).
- **Monsters come to the edge of town at night (v0.5.2):** the next playtest found fewer monsters at
  night. The cause: monsters never come into town, and "Wait until dark" sends you to the nearest bed,
  which is a town house, so the kids stepped out into the one place monsters never go. Every 30-45 s at
  night, for a player in town, the night monsters nearby are called in to the edge of town (4 at a time
  on Easy, 6 otherwise, for the whole town), and if there are few, a small pack comes, never within 35 m
  of anyone. They give up once that player leaves town, and dwarves stay away after the truce. A message
  says they're at the edge and can't come in. The town stays safe; the woods are unchanged. `--census`
  measures it.
- **Night-vision goggles (v0.5.2, the user's idea):** $200 at Hank's (GEAR). Press N in the dark for a
  green, grainy view that lights up the woods without a flashlight, so monsters don't see you coming.
  No batteries (simple for kids); too bright to use by day, and they come off at dawn. Only your own
  screen changes.
- **Scope helmet (v0.21, the user's idea: "a helmet like thing with several scopes, switch between thermal and night
  vision", "also protection, like a guy selling milsurp"):** $1000 at Hank's, under ARMY SURPLUS, in both parts. One
  key, one step a press (the user's choice): N = helmet on, night vision (skipped by day: too bright), thermal, all off.
  While it's on: 10% less damage on top of any armour, and friends see it on your head (`helmet` in the profile summary). Thermal (`heat.gd`): cold things in a flat
  dark blue, warm bodies glow, through fog, grass and leaves but not through hills, trunks or walls. It works by day. Fresh
  bodies cool over 7 minutes to a dim glow, so a night's kills are easy to find. No heat at all: the Hidebehind and the
  Witch (also as a doe). The Wendigo: hardly any. The cost is the ground: edges and your own traps are cold and dark.
  How: warm meshes get a magenta overlay no real thing has, and the screen filter turns that into heat; their fur is
  hidden meanwhile. Test: `--pt-heat` (`=/folder` for pictures), with a friend too.
- **Weapon bar (v0.5.2):** the kids found keys 1-4 hard: switching was confusing and "programming"
  the slots in the Pack was harder. Now every weapon has a fixed number (1 knife, 2 hatchet, 3 spear,
  4 torch, 5 revolver, 6 shotgun, 7 rifle, 8 bow), and the top right shows a picture of each weapon you
  own (its 3D model drawn side-on as a silhouette) with its number; the one in your hands lights up.
  No slots to set up any more. The team list moved down under the bar. Each gun shows its ammo
  under its picture (red when out).
- **Guns that work (v0.5.2):** "the shotgun couldn't kill a squirrel at 5 m" and "the rifle scope
  shows nothing". An audit found no single bug but a stack of them, all fixed:
  - Clicks during the pump, bolt or a shell going in are remembered for 0.35 s instead of lost; an
    empty gun starts loading on the click (no dry click), reloads by itself when emptied, and the
    shotgun goes back to loading after a shot that cut its reload short. New guns come loaded.
  - Easy: half the spread, no walking penalty, and a small aim help (3.5 degrees, wider up close)
    for shots and swings. Rifle hip spread 0.05 -> 0.025. Bow quick-click power 0.3 -> 0.55. Melee
    reaches 0.4 m further (a squirrel at your feet is ~2 m from your eyes).
  - The rifle scope: zoom was right (4x) but the scope tube's eyepiece sat on the camera and filled
    the screen. Now the gun model hides when zoomed and the HUD draws a scope (black ring, crosshairs,
    red dot); recoil is halved and settles back on target.
  - Four-legged animals get a head hitbox (an Area3D only shots look for): head shots on deer used to
    pass straight through the upright capsule.
  - A clearer crosshair (a plus with a dot), kept while aiming, and a hit marker (red when it kills).
  - The robot has a shooting range: each gun must kill a still target in the expected shots.
- **Walking fixes (v0.5.2):** the robot used to teleport, so it never noticed things you can't walk.
  Now it walks over the footbridge both ways and in through the station door, in many worlds.
  - The footbridge to Silas: the end ramps were tilted the wrong way and the banks can be 2-4 m
    steeper than walkable. The deck height is now planned before the ground is built, and the ground
    at each end is graded into a 16-degree path to it.
  - The station house sat in the riverbank (track_side pointed at the river): in about one world in
    three its door was half buried and nobody could get in to talk to Earl. The station side now
    points away from the river, onto the flat yard.
  - Flattened areas (town, camp, cabins...) had 50-75 degree banks round their edges: walking straight
    at the yellow light hit a wall. Their edges now slope at most 35 degrees.
  - The station platform has steps and a ramp at both ends.
- **Clear shops (v0.5.2):** Hank's has a lit wall of rifles and shotguns behind him, revolvers on the
  counter, ammo boxes, and a "GUNS & AMMO" street sign with a rifle on top; Mae's has barrels and crates
  on the porch and a "FOOD & SUPPLIES / MAE BUYS FURS & HIDES" sign. Shop names moved to the front of
  the porch roofs, where they can be read. Molotovs are sold at Hank's (2 for $30).
- **Aiming on a trackpad (v0.5.2):** "two-finger click zooms the rifle, but how do I shoot?" You can't
  hold a two-finger click and click at the same time, so aiming is now a toggle: a right click (or Q)
  zooms in and stays in, a normal click shoots, another right click zooms out. Switching weapons,
  sprinting or opening a menu ends it. "Hold right click to aim" is a setting for mouse players.
- **Version shown (v0.5.2):** on the main menu (with a "New:" line), in the pause menu, and in the
  Mac's menu bar (Cryptid Forest > version, and a link to the latest download).
- **Head shots (v0.5.3, after "head shots on the bigfoot and wendigo would be good, I can snipe them"):**
  a bullet, shotgun pellet or arrow in the head does 3x damage (`GameData.HEAD_SHOT`), with a gold X,
  "HEAD SHOT!" above the crosshair and a "ting". Melee does normal damage to the head.
  - Bigfoot, the wendigo, the dwarf, the grey and the mothman: their heads sit inside their body
    capsules, so a shot at the head from the side or behind meets the capsule first. Any shot that hits
    one of them is also checked against the skull itself (the rig's "skull" mesh, its stretched ball
    grown 10%), at most a body's width past where it touched (`Creature.shot_in_head`). So the side you
    shoot from doesn't matter, and the antlers, shoulders and chest don't count. (From straight behind,
    Bigfoot's skull sits inside his shoulder hump, so the top middle of the hump counts: that's where
    his head is.)
  - Four-legged animals: their heads stick out, so only a hit on the head ball counts (a shot into a
    bear's rump mustn't come out at its head). The ball no longer covers antlers or ears.
  - Easy's aim help used to pull every near shot to the middle of the body, which would have turned
    head shots into body shots. Now aim that's on a head stays there, and aim that misses a monster's
    skull by up to 15 cm goes into it. Swings don't get pulled to heads.
  - The hit marker now also shows inside the rifle scope (it used to hide with the crosshair).
  - With the rifle, two head shots stop a wendigo or Bigfoot on Easy early on (one stops a wendigo on
    day 1 alone); chest shots take 3-4.
  - The robot snipes a wendigo and Bigfoot at 40 m from the front, side and behind, and checks that
    chest and shoulder shots stay normal and that Easy helps a near miss into the head.
  - An independent review caught the first version's mistakes: a ball sized from Bigfoot's skull
    swallowed his shoulder hump, the through-the-body check let a shot into a bear's rump count as its
    head, and Easy's pull reached the shoulders.
- **"I'm stuck!" (v0.5.4, after "I am somehow stuck in front of the train and can't move"):** the player
  couldn't walk, could still throw (so no menu was in the way), and molotovs weren't enough to black out
  and wake in town. The way out that day was Esc > Save & return to lobby > Start (you start in town).
  - New button in the Esc menu, under Resume: **I'm stuck! Get me out** (`Player.unstick`).
    Indoors it moves you to another free spot on the same floor, never out past the wall where the
    monsters wait. Outdoors it picks the nearest dry ground within 25 m with room to stand, nothing on
    top of it and at least two directions to walk off in: flat ground in plain view first, then
    steeper ground in view, then anything near. If there's none, it goes back to where you were last
    walking freely (the trail is cleared when you black out or get on or off the train), and only then
    to town (and says so). It does nothing while you're
    down or riding the train. Each use prints `STUCK button at <position>, chapter, day -> ...` to
    the game's log (`~/Library/Application Support/Godot/app_userdata/Cryptid Forest/logs/`), so the
    next trap can be found and fixed.
  - We couldn't find the trap itself. `--pt-stuck` drops the player on every spot (0.5 m apart, every
    floor level) from 30 m ahead of the engine to the end of the train, 12 m out each side, and
    checks they can walk 2.5 m away; then it sprints and jumps into the engine's nose from all round
    the front and into both sides of every car. On the user's world (seed 686556, chapter 8) and three
    others (including the kids' 665700), no spot on the ground traps you. The only traps are up on
    the train (the cab roof, the coal bunker), which you can't climb onto.
  - An independent review caught the first version's problems: indoors it threw you out through the
    wall, on steep hillsides it fell back to town (a free trip home), it could pick a spot on the far
    side of the train, and it didn't check the new spot had a way out. All fixed before release.
- **Monsters under the train (v0.5.4, after "on the last part monsters get stuck under the train and hard
  to shoot"):** the rolling train isn't solid (so riders and the train can't fight over who goes where),
  and monsters can claw up at anyone up to `REACH_UP` above them, so they ran in under the flatcar to the
  riders and stayed there, out of sight. Now `World.off_train` moves any monster that's under or in a
  car (below that car's top, so flyers over the deck are left alone) out beside it, or off the front of
  the engine, but never off the back: there it would trail behind the flatcar's end boards, out of sight.
  Beside the flatcar it keeps `flat_berth` out, where riders can see it over the edge: 0.6 m on Easy;
  0.3 m on Normal and Hard, so bobcats, greys and fairies can still reach someone in the middle of the
  deck. The robot's ride now checks that no monster stays under the train for a second or more. With the
  fix switched off it caught 6 on Easy and 12 on Hard (fairies and greys); with it on, none. A second
  review caught the trail-behind-the-flatcar spot, the middle of the deck being too safe on Hard, and a
  rounding wobble that could fail the robot's check.
- **Robot shooting checks (v0.5.4):** three rare misses turned out to be the tests, not the game:
  - The shooting range fired a one-shot test with an empty revolver (after the ride), which only
    started a reload. It now waits for a loaded gun.
  - The Bigfoot-shoulder shot aimed right at the edge of his rounded top, where normal spread could miss.
    It now aims inside the body.
  - A tree trunk stood where the 40 m sniping target spawned, so Easy's aim help couldn't see the head and
    pulled the shot to the body. That was v0.5.3's one unexplained miss. The lane check now also needs a
    clear line to head height and room for a Bigfoot at 40 m, and a failed sniping shot names what the
    line of sight meets first.

### v0.6 — "Map, loot and lookout" (done 2026-12-02)
Shipped first so the kids get them sooner (items 1-3, 9 and 10 below). Notes:
- **Bodies:** each unskinned body glows (a pulsing golden rim, `material_overlay`) under a spinning golden
  arrow and a label, "Bobcat / $53 at Mae's", seen through trees. The "press E" prompt shows the worth
  too. A body waits up to 30 minutes (16 at most, oldest out first). One out of reach (on a roof, the water
  tank) goes after 4 minutes as before. Unskinned bodies don't stop new deer coming (the prey count skips them).
- **Map (M, or Tab > Map):** `scripts/game/map_view.gd` draws the terrain grid (one pixel per 2 m), shaded
  from the north-west, with the river, clearings, roads, railway, footbridge, buildings (cabins with beds
  lighter), signal fires (orange once lit), places, gold dots for bodies to skin, NEXT with its distance,
  friends, and an arrow for you. It's preloaded (exports can miss new class names). The chapter's goals in
  the top-left corner now hide behind the wide panels.
- **Weapon guide (Tab > Weapon guide, and in the shops):** bars for damage, range, speed, magazine and
  reload, and noise. Hits to stop each creature today (monster HP grows each day and with more players;
  animals don't), with head shots for single-bullet guns and the bow (not the shotgun's spread). For the
  torch it counts the burning (Creature.ignite: 4 s at 16/s, the wendigo 6 s at double). Plus "best for".
- **Rest by a lit signal fire:** E there opens the bed's rest menu ("By the signal fire"). With friends,
  everyone must be indoors or within 8 m of a lit fire.
- **Water tower:** the deck is 6.2 m across (a 0.9 m walkway round the tank) with a solid railing all round.
  An invisible bar spans the ladder opening, so you only go up and down by E. Climbing is scripted (W up,
  S down, Space lets go, no weapons). You arrive facing the tank. Boarding the train, blacking out and
  "I'm stuck" all take you off the ladder. Monsters can't reach the deck (it's above `REACH_UP`).
- The review caught: being stuck "climbing" through the whole train ride, bodies out of reach staying
  forever, bodies blocking deer spawns, walking off the ladder opening, a monster's knock carried off the
  ladder, Space letting go with a menu open, and torch numbers 3 times too low.

### v0.7 — "Blood and weather" (done 2026-12-03)
- **Wounds:** each bullet, pellet (up to 4 per shot), arrow or swing that hits sends its line with the hit.
  Every computer works out where it entered the visible body, taking each mesh part as the ellipsoid of its
  box. A shot that only clipped the hit capsule (Easy's aim help aims at its middle, between a deer's
  legs) goes to the nearest part. The wound (a dark hole, a ring of wet blood and a streak running down) is
  stuck to that part, so it moves with the animation and stays on the body, up to 14 per creature.
  - Blood sprays out of the wound along the shot and splashes the ground and whatever is behind.
  - Greys bleed green, the wendigo nearly black, the mothman dark purple. Wisp fairies don't bleed.
  - A wounded creature leaves drops of blood as it runs (more wounds, more drops): follow the trail.
  - Esc > Blood turns all of it off (on by default).
- **Graphics** (the user: "most computers are fast"):
  - **Every quality:** drifting procedural clouds (moonlit at night), and a little more colour and
    contrast by day.
  - **High and Ultra:** nearby bounced light (SSIL), temporal anti-aliasing (no shimmering leaves), trees
    and bushes swaying in the wind, and grass. The grass is MultiMesh tufts in 8 m cells within 30 m of you,
    built as you walk, only on dry, flat-ish ground off the roads, railway and town.
  - **Ultra** (new, now the default; High moved up once): 4 shadow splits to 120 m, 4096 shadow map, soft
    shadows high.
  - About 114 fps on the M5 with all of it.
  - **Ground:** small bumps from the noise catch the light.
  - **Tried and rejected, side by side:**
    - AgX tone mapping: greyer and flatter.
    - SDFGI: dulled the river and put a blue cast under the trees.
    - A first bump 4x too strong ("leopard print").
    - More contrast at night: 30% darker. Night now measures the same as v0.6.
- **The review** of the first version caught:
  - Wounds buried inside capsule, cylinder and box parts (they were placed on each part's inscribed
    ellipsoid). Each part's real shape is now tested.
  - Easy's near-miss wounds landing on the deer's belly. They now go straight at the nearest part's middle,
    on the side facing you.
  - New wounds stacking on old ones.
  - Grass stutter. It's now built about 1.5 ms a frame, dropped only at 42 m, and works out what's near
    each cell once.
  - Wounds landing on different parts on each LAN computer. Shot lines now travel in the creature's own
    frame.
  - Grass over the chapter-1 journal. It now keeps clear of spots, locations, camps and fires, and the
    blades are shorter.
  - Blades dark from behind.
  - Endless blood trails. They now last 75 s, 45 drops at most, only within 80 m of a player.
  - Splats underground when shooting down from the tower.
  - Greys spraying red.
  - Gold glow on the wounds of loot bodies.
  - The Blood toggle not clearing blood already there.
  - The Ultra soft shadows sticking after choosing a lower setting. Only Apple-chip Macs move up to Ultra.
- **Quit crash fixed:** the app crashed on every quit (the "Cryptid Forest quit unexpectedly" report),
  because macOS freed our two menu-bar items after the engine was gone. They're tagged and removed while the
  game is still running (`Settings.drop_app_menu`).

### v0.8 — "Lifelike monsters and the Hollow Witch" (done 2026-12-03)
The user: "i want more realistic, more realistic monsters", "Yes, the witch", and on coyotes and the
chupacabra: "Packs are hard just single witch, chupacabra."
- **Sculpted bodies, built in code** (scripts/game/sculpt.gd, beasts.gd): every creature is made of smooth
  tubes through a few centre points with oval sections (a deer's deep chest and tucked belly, a bear's
  shoulder hump, Bigfoot's sloping shoulders and crested head, the wendigo's ribs over a sunken belly).
  Legs and arms have a second joint (knees, hocks, elbows) that bends as they walk. Hooves, paws, claws,
  ears and antlers. The download is the same size: nothing is downloaded or stored.
- **Fur** (shell fur: copies of each part pushed out a little at a time, each keeping only the hairs that
  reach that high) on the deer, coyote, bobcat, bear, squirrel (a bushy tail), Bigfoot, the wendigo's pelt,
  the mothman's ruff, the dwarf's beard and the witch's shawl and hair. All shells within 14 m, a few to
  45 m, none on Low. About 89 fps with 20 furry monsters close up on the M5 (120 without).
- **Wounds in fur:** the hair round a wound is soaked dark and lies flat, the hole shows through, and blood
  runs down the coat. The Blood setting hides it.
- **Shots** are tested against the parts' real triangles (in bands, so only a few are tried).
- **The chupacabra:** one at a time, at night, from day 2. Hairless, grey and wrinkled, a ridge of spines,
  fangs and red eyes. Charges anyone within 17 m. Its hide sells for $150. Danger 5.
- **The coyote:** always alone, day or night. Snaps only at someone who walks right up to it, runs the
  moment it's hurt, howls at night. Pelt $30.
- **The Hollow Witch** (plan item 8 below, without the bandage side quest):
  - By day a white doe with a woman's eyes. She doesn't run: she stares at you, rises up on her back legs,
    and only walks off when you come within 7 m.
  - By night an old woman in a long dark dress and a woollen shawl, with a crooked stick. She follows 13 m
    off through the trees, cackling. Up close she lashes out (9 damage on Normal) and is gone. A
    flashlight held on her makes her shriek and vanish.
  - Lead, arrows, blades and fire pass right through her: a shimmer, a laugh, every flashlight nearby
    gutters, she vanishes, and the shooter is told only silver works.
  - **Silver Derringer** (Hank's, $150, key 9): two silver shots, 55 damage. Silver bullets: Hank sells 4
    for $30, or melt a silver dollar (scrap heaps, crates) into 3 at a workbench.
  - Hit with silver she screams and runs, bleeding (follow the trail). Killed, she's a white doe. Her hide
    ($400) is the most valuable thing Mae buys. She doesn't come back for two days.
  - Told as tall tales by Mae, Silas and Hank.
  - One at a time, from day 2, about once every few minutes outdoors.
- **The review** of the first version caught:
  - Tubes running left-right (Bigfoot's brow, the witch's shawl, the mothman's ruff) twisted and pinched.
    Each ring's side axis is now carried along from the last one (parallel transport).
  - A doe killed while standing up stayed tilted up on the ground. Death now rebuilds her as a fresh doe,
    on the host in `_die` and on every other computer when the body arrives.
  - The witch's laugh flickering a flashlight that was off, hours later.
  - The chupacabra counting as a monster "coming to the edge of town" all night.
  - Wound positions passed to the fur shader as a plain Array (now PackedVector4Array).
  - Fur popping at the screen edges (cull margin), whole parts skipped by the shot test with one ball, and
    every body built once while the game loads (71 ms) so nothing stutters at the first spawn or at dusk.
  - Bucks and does picked at random on each computer: now from the creature's id, the same everywhere.
- **Still to do:** the bandage clue and her cabin (the side quest in item 8). Done in v0.8.1, below.

### v0.8.1 — "Who is the witch?" (done 2026-12-03)
The user said yes to the bandage side quest. The first side quest: it runs beside the story, never blocks it.
- **Granny Nell**, a new herb woman on the porch of the little house across the street, in a dark skirt and
  shawl with a basket of herbs. Kind and a little odd; she'll give you two bandages, once. Mae and Silas drop
  hints.
- **The clue:** a silver bullet into the witch remembers where it went in (her head, neck, a front leg =
  an arm, a back leg = a leg, or her side; the old woman's arms and legs the same). The next morning Nell
  wears a white bandage, with a little blood showing, on that exact spot. Talk to her: she says she burned it
  on the stove, and lets slip that she lives up the hollow past Silas's place.
- **Her cabin** up the hollow, reached by an old trail graded into one steady climb from Silas's yard (so
  nobody meets a bank too steep to climb): dark and mossy, a deer skull over the door, herbs drying, a
  cauldron glowing green in the yard, and her white doe skin stretched on the back wall.
- **Take the skin:** "GIVE IT BACK!" Nell is gone from town, and the witch comes after you as the old woman
  even by day (she can't be the doe without her skin). Take it to Old Silas, who burns it: the Hollow Witch
  is gone for good (no more spawns), everyone gets $250 and 300 XP, and Nell comes home, well, thanks you
  with two first-aid kits, and is in the ending.
- **A purple light** for the side quest (goal line, compass diamond, map dot and a column of light), so it's
  never mixed up with the story's yellow one.
- **The review** caught:
  - The skin was both an item in one player's pack and a campaign flag. A friend who took it and left would
    have stuck the quest for good, and a chapter replay could burn a skin from another campaign. The skin
    now belongs to the campaign (a flag): anyone can take Silas to it, and the host refuses a burn without it.
    The pack copy is only for show and goes once it's burned.
  - The trail's climb was worked out with a 3D pad height mixed into flat distances (an uneven climb, cutting
    into the yard). Now flat, ending at the pad's edge; the cabin faces the trail; the cauldron stands clear.
  - The skin's glow was switched on in a shared material (now its own copy).
  - The old woman's shoulders (under her shawl) counted as her side; now as that arm.
  - Nell handing out bandages every time you had none (now once, until the quest is done).
  - A second silver hit before anyone noticed moved Nell's bandage mid-day (now it stays put).
  - Test fixes: a check that always passed, a slope probe that only sampled half the trail, and flags the
    robot left in its campaign.
  - New places move the forest (trees are placed in order from the seed), so `--pt-walk` and `--pt-stuck` ran
    again on several seeds.
  - The walk test then caught, on one seed, a 46-degree step just below the trail's bend: two separate ramps
    meeting at a bend leave a flat landing with a steep step before it. `Terrain.add_path` grades a path
    through several points as one climb (the steepest bit on seven seeds is now 21-30 degrees), and big
    rocks and fallen logs keep 3.5 m off the trail.

### v0.10 — "Things behind you" (in progress 2026-12-03)
The user: "ok keep going". Next on Milestone 2: the Hidebehind (item 7) and the Grafton Monster (item 6),
built side by side (the Grafton Monster by a helper agent in its own worktree). The user on balance: one
rifle head shot drops most things and Bigfoot can take two: "it can take 2 head shots on bigfoot". Left as is.
- **The Hidebehind** (a lumberjack "fearsome critter", Cox 1910): always behind you, never seen.
  - Tall and thin as a sapling, bark for skin, twigs growing from its head and shoulders, long twig fingers,
    two tiny pale eyes. Night only, one at a time, from day 3 (or chapter 2).
  - It hurries to the spot just behind whoever is nearest, but only while **no player is looking at it**
    (in their view, within 40 m, or 45 m by flashlight, with nothing in the way). Looked at, it freezes on
    the spot. Stared at for over a second, it slips away 18-28 m behind you, out of everyone's sight.
  - Close behind you, twigs snap, and you're told to look back. If it reaches your back unseen it grabs you
    (7 damage on Easy, a jumpscare), then hangs back for a while. Shot while you watch it, it shrieks and
    slips off. It can be killed (Mae buys its twig finger, $55).
  - Friends watch each other's backs: anyone's look freezes it (their look straight from the network, not
    the smoothed copy, so a friend who just turned round isn't grabbed).
  - The review caught: the warning almost never coming before the grab, staying frozen in plain view when
    there was nowhere out of sight to slip to (it now leaves), following the train during the ride, rushing
    you while on fire, hovering when frozen in mid-air, and taking a town-edge "monster call" slot.

- **The Grafton Monster** (Grafton, West Virginia, 1964: tall, white and headless by the Tygart River), built
  by a helper agent:
  - Tall, smooth and pale, hunched shoulders, long arms, nothing above the shoulders. Night only, one at a
    time, from day 3 (or chapter 3), on the riverbank away from everyone; it patrols the river, wading
    across, and stops to listen.
  - Blind: flashlights and standing still in plain sight do nothing. It hunts by sound: walking (8 m),
    sprinting (22 m), crouch-walking (1.5 m), louder in the water (14 m walking), gunshots, rocks and
    molotovs (a rock thrown away from you sends it to listen there). So the river, which washes your scent
    away from the others, calls this one to you. Sneak past it (C).
  - A heavy swing (about 15 on Easy), 300 hp, no head shots (it has no head). It gives up 42 m from the river.
    Its white hide sells for $180.
  - A safety for every creature: one that has somehow fallen more than 4 m under the ground is put back on
    top (a robot run once lost a Tailypo 7 km down).
  - The review caught (kid-fairness first): it swung at kids who had frozen ("it can't see me"); its shove
    counted as a footstep, so it found them again; it out-ran kids wading the river and knocked them into it.
    Now it only swings at someone it heard a moment ago, its shove isn't a footstep, it wades at 60%, and the
    knockback is 5 (was 9). Also: it joined the train ride (the railway runs along the river: it now leaves
    when the ride starts), it whispered kids' names in friends' voices (it has no mouth: left out of the
    whispers), every missed shot started a fresh charge, and its walk came to the footbridge.

### Steel traps (built 2026-12-13, Milestone 2's "traps")
The user: "Just keep going" (Cryptid Forest 2 was being built in another session, so this Part 1 feature was
built on its own branch, part1-traps, and joins the next release). New tools are "always cool".
- **A steel leg-hold trap:** $25 at Hank's, or made at a workbench from 2 scrap metal. **Press Y** (or Set in
  the pack) and it's set open on the ground a step in front of you (not in the creek, not on a steep bank,
  never two on one spot, up to 6 each). The key hints show "Y trap" while you have one.
- **SNAP:** a monster or animal that steps on it is caught: the jaws slam shut (a clang, sparks, blood), it's
  bitten (35 on Easy, 30 Normal, 25 Hard) and **can't walk** for 8 s on Easy (6 Normal, 4.5 Hard; the big
  ones, 300 hp and up, tear free in 60% of that). It can still turn and swing at anyone who walks right up,
  and the message says so. The jaws close on its nearest leg; it yanks at it and the chain rattles.
  A deer can be caught too (then shoot it for its hide); squirrels are too light to set it off, so they
  don't use the traps up.
- Everyone hears "SNAP! Sam's trap caught the bear!" (and the owner gets 10 XP); a deer or squirrel is only
  told to whoever set it.
- **People are never caught**, and the Mothman (flies), the wisp fairies (float), the Hidebehind (it slips
  away the moment it's hurt), the Hollow Witch and the Tailypo (quests a trap mustn't spoil) never are.
- **Look at a trap and tap E** to pick it back up, sprung or not (it wins over the cabin door it guards; one
  right at your feet works without looking). Press Y to set it again.
- On the map: a small steel ring for each trap, red while something is caught. Traps stay in the save with
  the name of whoever set them (so "Your trap caught..." and the XP still work after a reload). Traps set in
  a chapter replay come back to your pack when it ends, and a new campaign gives back the old world's.
- The review caught: replays and new campaigns losing traps for good, the Hidebehind "caught" and gone in the
  same moment, a trap bite making a monster forget who it was after (and jump out at a kid all over again),
  owners forgotten after a reload, late joiners not seeing what a trap was holding, a glance at a trap
  cancelling a hold-E bar, picking traps up through walls, fast runners skipping over the pan, and squirrels
  using up every trap.
- Good places: the path to a cabin door (night monsters come that way to scratch and peek), round the
  farmhouse in the grey siege, by a river crossing for the Grafton Monster.
- **Released in v0.15.0**, merged on top of Cryptid Forest 2 (v0.14.0; every conflict was both sides adding a
  line). Hank sells traps in both games, so in Cryptid Forest 2 a charging Sheepsquatch that steps on one stops
  dead and can't start another charge until it's free (then it winds up and snorts first, a fair warning), and
  the Snallygaster (it flies) is never caught. The merge review caught: traps carried from Hollow Creek to Cinder
  Gap at the same spots after the valley reload (floating or buried, and duplicated in a replay); now a valley
  change gives everyone's traps back to their packs. And no setting traps while riding (the cave boat, the train).

### v0.9 — "Stormy nights" (done 2026-12-03)
The user: "ok keep going". Next on Milestone 2: the Tailypo (item 3) and rain and storms.
- **The Tailypo** (an Appalachian tale: a critter loses its tail and comes back every night for it):
  - A low, dark varmint the size of a big cat, with tall pointed ears, huge yellow eyes and a long bushy
    tail. A shy night critter, now and then, from day 2. It runs from people like a deer.
  - Nothing hurts it. The first shot takes its tail clean off; it shrieks and runs, and the tail lies in the
    grass, glowing a little (the purple side-quest light points at it). Left there, it's gone by morning.
  - Pick the tail up, and every night after the Tailypo comes for it. Indoors it scratches at the door and
    peeks in at the windows; outdoors it creeps right up to you. It cries "Tailypo, tailypo, all I want's my
    tailypo". It never bites, a flashlight doesn't scare it off, and it may follow you into town (it's
    harmless, and kids often sleep in the town's boarding house).
  - Let it come close and press E to give its tail back: it's whole again, chirps, leaves two silver dollars
    (melt them into silver bullets) and goes off happy.
  - The tail belongs to the campaign (a flag), so nobody leaving the game can lose it. Mae and Silas tell
    the tale. Danger 1; the weapon guide says nothing hurts it.
- **Side quests** can now run side by side (`Game.side_steps`); the purple light follows the first one that
  has somewhere to point.
- **Stormy nights** (scripts/game/weather.gd, built by a helper agent in its own worktree and merged):
  - One stormy evening in every three days from day 2 (never day 1, never two nights running), picked from
    the campaign seed, so every LAN computer has the same storm with no network messages. It starts between
    5:30 and 10 PM and lasts 3.5-6 game hours, building up, with heavier and lighter spells.
  - Rain streaks on the graphics card round the camera (4,000 drops on Low, 14,000 on Ultra), kept out of
    the nearest buildings and porches; indoors you hear it drumming on the roof.
  - Lightning from the same seed (the same strikes everywhere): the clouds flash, a bluish light, a bolt over
    the ridges, and thunder 1-6 s later (a sharp crack when it's close).
  - Heavy clouds hide the stars and moon, the ground gets wet and shiny, and nights stay as easy to see in.
  - Grass and thicket fires spread at a quarter of the rate and burn out sooner in full rain; molotovs,
    torches, burning monsters and signal fires are unchanged.
  - One message per storm: "A storm is coming. Thunder and rain tonight! Fires burn out sooner in the rain."
  - `--storm` forces one (with `--strike-at=S` for a lightning screenshot).
- **A clearer home screen** (the user: "just to get into a single player campaign locally... it's a little
  confusing", and a download that "couldn't seem to really load"): one big **Play** button (your own game on
  this computer: straight to "Your camp" with the difficulty and a big "Play: carry on, Day N"), and under
  it "Play with friends on the same Wi-Fi" (Host / Join). Playing alone isn't announced on the network and
  uses the next free port if the usual one is taken. **"Loading Hollow Creek..."** covers the screen from
  the moment you press Play until the game has drawn a few frames (building the valley holds the window
  still for a few seconds, longer the first time and on an older Mac, and that looked like it had hung).
  The log now says "Game ready in N ms" (about 1-3 s on the M5). (Making all 58 sounds the first time takes
  0.4 s on the M5: not it.) It was installed on the family's other Mac.
- **v0.9.1:** on the M3 the loading screen stayed up for good. Esc during loading paused the solo game, and
  the loading screen was taken away from the game's own (pausable) frame loop, so it stayed on top of the
  pause menu. Now a timer that runs while paused takes it away, and after two minutes it goes whatever.
  (`--open-pause=0.3` reproduces it: the pause menu shows, not "Loading".)
- **A safety net for older Macs:** if the game runs under 24 fps for 20 s of play (with its window in front,
  after the first 8 s), it switches to Low on the spot (no SSAO/SSIL, simpler shadows, no TAA, no grass),
  keeps Low for next time, and says so. Still slow on Low: no volumetric fog, and the 3D picture drawn at 70%
  and scaled up (FSR). `--fake-fps=N` pretends (nothing saved).
- **The reviews** caught:
  - Rain that would turn into flickering static a few minutes into a game: a speed that changed with the
    clock was multiplied by the clock. The drift is now steady, and the gusts sway on top. Screenshots
    taken right after launch hid it: a shader that uses TIME needs a look after minutes, not seconds.
  - Thunder timed at random: each strike now has a distance (150-1,800 m), the thunder takes as long as
    sound does, near ones crack, and the bolt is drawn that far away (up to 260 m).
  - A strike that could show twice on a friend's computer when its clock was set back; the moon's halo
    showing through storm clouds; every sound being made again on the first launch (the cache version
    bump wasn't needed).
  - The test only proved a forced strike: it now waits for a real one on the schedule and times its
    thunder, measures a thicket burning out sooner in the rain, and puts its test fire out.
  - The Tailypo floating a metre up at windows (now doors only), counting as a monster at the edge of town
    and setting the heartbeat going all night, its E taking a tap meant for the cabin door (now a short
    hold), scratching at a door it hadn't reached yet (now it scurries there first), and its missing tail
    not sent to a friend who joins (net flag bit 7).

### v0.6 plan — "Real and Raw" (planned 2026-12-02, from the user's requests in order; 1-3, 9, 10 done in v0.6)
1. **Bodies stay until looted** ("it's hard at night because if they go away you lose the harvest"). A
   body that hasn't been skinned survives the 4-minute timer, being far away (190 m), dawn despawns and
   sieges. It glows, with a bouncing arrow and a label ("Deer hide: $25 at Mae's, press E"). Only the
   oldest goes once about 16 pile up, and bodies don't count against spawn caps.
2. **A Map tab in the Tab menu.** Drawn by the game from the terrain (no image files): woods, river,
   railway, town, cabins, station, you (an arrow), friends, and the yellow NEXT marker.
3. **A weapon guide** in the Tab menu and Hank's shop. Bars for damage, range, fire rate, reload and noise;
   shots to stop each creature at your difficulty, worked out from the real numbers; and "best for" in
   plain words.
4. **Blood and wounds:** a spray where a shot lands, wound holes that stay on the body where it was hit, and
   blood on the ground. A Blood on/off setting, on by default. Hits must carry the hit point so every LAN
   computer shows it.
5. **Lighting and picture** (the user: "most computers are fast"): bounced light, TAA, more shadow
   detail, clouds, AgX tone mapping and colour grading by time of day. On by default, with a lower setting.
6. **Ground, grass and wind.**
7. **More realistic monsters** (done in v0.8): smooth sculpted bodies built in code, and fur (shell shader) on Bigfoot,
   the animals and the wendigo's pelt. Model files only if code can't get close (a few MB each).
8. **The Hollow Witch** (done in v0.8, and the bandage side quest in v0.8.1; the user asked for "a skin walker that changes between human and deer, some sort
   of witch"). The skinwalker itself is Diné belief and on the avoid list (CRYPTIDS.md section 9), so she
   comes from Appalachian and Ozark witch tales instead:
   - By day she's a deer that's wrong: she doesn't flee, sometimes stands on her back legs, and has
     human-looking eyes. Kids have to spot her among the normal deer.
   - Normal bullets pass through her (she laughs and vanishes, and flashlights flicker). Silver bullets
     hurt her: Hank sells a few, or you melt a silver coin at the workbench.
   - At night she walks as an old woman in a dark shawl, calling from the trees.
   - Wound the deer, and the next day someone in town wears a bandage in the same spot. That leads to her
     cabin deep in the hollow (a side quest, done in v0.8.1).
   - Her white deer hide is the most valuable thing Mae buys.
   - She's told as one of Hollow Creek's tall tales, by Silas and Mae.
   Also suggested, for later: the Sheepsquatch (a fog-day charger with trophy horns) and the Tailypo (a
   cabin-night scratcher).
9. **Rest at the signal fires:** the cabin bed's Sleep / Wait until dark menu at each lit signal fire, so
   nobody has to walk back to a cabin.
10. **Climb the water tower** by its ladder, to the top: a sniping perch.

### Milestone 2 — "Deeper Woods"
More regions (high ridges, mines, hollows), stages 2–3 (weeks), wandering traders, traps (steel traps done 2026-12-13), campfire
cooking, sickness from untreated water, rain and storms. New creatures, in the researched priority
order from [CRYPTIDS.md](CRYPTIDS.md):
1. **Grey alien siege night** (inspired by the 1955 Kelly–Hopkinsville farmhouse siege): small glowing-eyed
   greys besiege a cabin and keep coming back through gunfire.
2. **Mothman**: red eyeshine that only flares in your light; dread rises the longer you look. Later it
   paces the train in the finale.
3. **Tailypo** (done in v0.9): scratches at cabin walls every night, chanting for its severed tail.
4. **Tommyknocker rework of the dwarfs**: they knock before a cave-in, steal unwatched tools and break lamps,
   and you can leave them a crust of bread as an offering.
5. **Flatwoods mist event**: a choking mist hazard with one tall boss.
6. **Grafton Monster** (done in v0.10): a headless river creature that hunts by sound, so the river is no longer a free escape.
7. **Hidebehind** (done in v0.10): only ever behind you, so friends must watch each other's backs.
8. **Mangy chupacabra** (a canine rig that feeds the sickness system), 9. **Snallygaster** (screeches like a
   locomotive whistle), 10. **Beast of Bladenboro** (a bobcat reskin).

### v0.16 — "Up close" (built 2026-12-24)
The user: "Is there a way to make the graphics better, the monsters scarier, guns more real?" All three, at a
smooth 60 pictures a second ("we don't need super high resolution"). "The kids like being scared", so there is
no toned-down setting. And: "it's always good to show it, a few seconds before, and then the player dying, and
then the monster tearing them apart, kind of like Dead Space."
- **Guns in your hands** (scripts/game/gun_kit.gd, gun_models.gd, gun_fx.gd): every gun, bow and tool is built
  in code from lathe-turned and lofted steel, wood and brass, and held by real hands: fingerless gloves, a knit
  cuff and a red plaid sleeve. The parts move: the pump, bolt, lever, hammer and cylinder; shells pushed in one
  at a time; the empties fly out, bounce and lie there. Muzzle flash, a wisp of smoke, a spring kick. Aiming lines the
  real sights up with the crosshair, and your trigger hand drops out of the way. Shop and pack icons have no hands.
- **People, v0.17 (2026-12-25, the user: "Is there any way to improve the appearance of people? All the other graphics look
  amazing")** (scripts/game/folk.gd, folk_rig.gd): fifteen townsfolk and four player bodies, each with their own age, face,
  hair and clothes. They look at whoever comes near (eyes first, then head, then body), blink, breathe and move their
  mouths while their words are typed out. A player's coat is dyed by their armor; hat and scarf have their own colour.
  Made by `tools/people/bake.sh` from MakeHuman's free human (CC0 data, read by our own scripts; its code is never run) and
  kept in `art/people/` (15 MB). One skeleton each, moved by the same joints as before, so walking, holding guns,
  bandages and the death scenes work unchanged; for those `Folk.cut` ties every limb to its own joint, so it can come off.
  Lessons: my own sculpted faces (as for the monsters) were fine for old men and not for women or children; meshes that
  bend must not be stored compressed (they explode); every extra shader is a long wait on a Mac's first start, so all
  people share two. Tests: `scenes/folk_test.tscn` (`--crowd`, `--hold=rifle`), `--meet=hank [--meet-talk]`,
  `--old-people` to compare speed (no difference measured).
- **People before that** (scripts/game/people.gd; now only hats, scarf and shawl): shaped faces, hair, beards, coats and boots, knees and elbows that bend.
  Friends hold what they carry with both hands. Granny Nell has her shawl and long skirt.
- **Death scenes** (scripts/game/death_scene.gd): when the last one standing goes down to a monster, it grabs
  you (first your own eyes, then a film camera with black bars), lifts or pins you, tears you apart and drops
  you, about 4 seconds; "E skip" after one. The blackout says what got you. **Blood and gore off** (the
  switch on the home screen; the user, 2026-12-25): no kill scene at all, you're in town a second later, and a friend's
  scene doesn't show on your computer either (`gentle`). With **a friend still up** it only mauls you and lets go, so they can still get you back on
  your feet; they see it happen, and enough hurt (12% of its health) makes it let go early. Nobody can pull you
  up while it has hold of you, and your time doesn't run down meanwhile. The host decides; every computer plays it.
  The witch lets go and vanishes at any shot; the Snallygaster and the Hidebehind can be shot off too. Fire counts.
  No scene on the moving train or boat. The review caught: friends couldn't save each other from the witch or the
  Snallygaster, monsters that slip away after striking sliding back across the map, a Revive prompt that did
  nothing, and a friend who was still loading counting as help.
- **Three kills the user thought up** (death_kinds.gd, 2026-12-24): *the Hollow Witch* throws a green potion on you,
  and while you dissolve she drives both hands through you and pulls you in two; *the dwarf* bites your legs off, then
  hammers what's left of you into the ground with his axe, until one hand is sticking out; *the Grey* lifts you by
  telepathy, puts one finger through you, and you come apart round it in mid-air. They run a second longer than the
  others. With a friend up you stay in one piece. `--death-reel` shows all fifteen.
- **Monsters & dangerous animals** (the home screen; monster_show.gd, data in scripts/data/monster_guide.gd; the
  user, 2026-12-25: "it would be really informative in the menu ... showing the animal or monster, how they kill you
  with your scenes, and how you kill it"). Fifteen pages in the real woods: the monster alive and watching you, what
  it is, how it gets you, how to beat it (every weapon works, only silver for the witch), hits to stop it, and what's
  true: safety advice for the real animals (after the US National Park Service), the legend for the rest. "Watch"
  plays its kill, live, so there are no video files; with Blood off there's no Watch button. It runs in a throwaway valley
  (Net.start_show) and never writes your character or campaign (Profile.frozen). Robot: `--show=bear --pt-show`;
  pictures of every page: `--show-shots=/folder`.
- **Smooth 60** (scripts/game/smooth.gd): on a sharp screen the 3D world is drawn at a sensible size and Apple's
  MetalFX sharpens it to the full screen; words and menus stay full size. Under 60 it draws a little smaller,
  sees whether that helped (if not, it goes back: something else is slow), and grows again when there's room.
  From two thirds down it drops the bounced light and the furthest shadows first (a fifth of the work, hard to see). The older-Mac safety net (Low) still sits under it.
  Measured on a quiet M5 Air, full screen, the hardest scene (night storm, flashlight, by a cabin): v0.15.1 52 fps,
  v0.16.0 62 fps at two thirds size. The M3 hasn't been measured. (Numbers taken while the Mac is busy with something
  else are worth little: the same scenes read 27 and 57 then.)
- **v0.16.1 (2026-12-25): Esc on the monster page crashed the finished app.** The page left the game first and told
  the screen "this key is used up" after, when there was no screen any more (`get_viewport()` is null once a node is
  out of the tree). In the editor that's only a red line; a finished app doesn't check and dies. The robot had called
  `leave()` itself, so it never saw it. Now: say it first, leave after; robots press the real key and click the real
  button (`--pt-show=keys`), and `--monkey=SEED` mashes keys and buttons all over the finished apps. The log is
  written line by line now, so a crash leaves one.
- **v0.16.2 (2026-12-25): joining over Wi-Fi failed on a Mac with more than one of our games.** Every app exported from
  Godot's template has the template's Mach-O UUID, and macOS files the Local Network permission under it. Cryptid
  Forest was allowed, Cryptid Forest 2 had never been asked, they shared the ID, so both were refused ("Sending
  failed!" in the log, nothing on the screen). `tools/own_id.py` gives each app its own ID in the build. To test it, start
  the app with `open` (as Finder does), not from a terminal: a terminal's own permission hides the problem.
- **Known, small, and older than this version:** about one Tailypo visit in a hundred ends a few steps short of the
  door on a steep bank (after 16 s it scratches from where it is). Not fixed yet.
- **Friends aren't dropped while the game loads** (Net.be_patient): a computer that took over about 30 s to
  build the valley, or stalled for a few seconds just after, was taken for gone, and the friend fell out. Now it
  waits up to 3 minutes, for the first minute of play too. Tests: `--slow-load=SECS`, `--slow-start=SECS`.
- **No hitch when a monster first appears:** its hit shapes are worked out on the loading screen (Creature.warm_hulls).
- **A trap you look straight down at wins** over firewood or a crate close by.
- **Monsters.** The main ones are sculpted as digital clay by our own scripts (`tools/monsters/`, rebuilt with
  `bake.sh`) and stored in `art/monsters/` (1.6 MB). `monster_motion.gd` moves them on every computer: planted
  feet, breathing, twitches, a head and eyes that follow the nearest player, a jaw that opens, and a wendigo that
  charges on all fours. Stalkers hide behind a tree, lean out, and slip back when you look at them; near one, the
  night goes silent and then you hear it breathe. Scares never do damage, and the sting sound plays at most every
  150 seconds. Invisible hulls follow the pose, so bullets hit the body you see (93-100% of it; the deer was 49% at
  the worst angle); head shots still use the skull or head ball. `pose_finisher`, `finisher_hold` and
  `finisher_style` ("maul", "lift", "carry", "quiet") drive the death scenes. `--pt-monsters` checks all of this.
  The second review fixed: stalkers darting out from behind their tree, corpses frozen half sitting up, faces under
  the window sill, hiding behind fallen logs.
  Not resculpted yet: squirrel, deer, fairy, the coyote's body; the dwarf's beard is still a bit toy-like.
- **Realistic woods** (art/woods, woods.gd). Trees, bushes, ground and buildings use original pictures baked by
  `tools/bake_textures.py` (rerun it, then re-import, to change them). `_forest()` still makes the same random
  calls in the same order, so every computer builds the same world; it only fills lists, which `_plant()` turns
  into MultiMeshes per 36 m lot, detailed near you and simple far off. New decoration uses its own random numbers
  and never has collision. The ground shader reads only the pictures that show at each spot; keep it that way,
  since reading them all cost about 3 ms a frame. Buildings are one baked mesh each, with collision unchanged.
  `scenes/world_shots.tscn` takes pictures from fixed spots, `--dump=` writes every position so two versions can be
  compared, and `--costs=ground,plants,...` shows what each part costs per frame.
- Robot checks: `--pt-guns`, `--pt-death` (every monster), `--pt-death-lan` with a `--follow` friend. Speed:
  `--bench=SECS`. Pictures: scenes/gun_test.tscn, scenes/people_test.tscn, `--death=KIND --death-sheet=FILE`.

### v0.21 — "Right where you left off" (both games, built 2027-01-02)
The user: "your making the bodies disapear on me again, i shot them all night but can't get body in morning"; "in the fire
watch tower i can't use the bed… have a search light on front, light switch on wall, keep the bed, you can turn all of
these on and off. you can also use a siren to make noise"; "please make sure saves pick up in right spot or day"; and, to
the other session: "16 ? i can wast 100 cryptids in one night" (traps on the rope bridge, head shots for what they hold).
- **Bodies wait for you**, with no time limit. What took them: at most 16 of them, fairies and squirrels counted, the oldest
  (the best) first; half an hour at most; and anything more than 1.5 m above the ground below it, so everything on a
  bridge, a deck or a roof, went after 4 minutes. Now: `Game.MAX_BODIES` 220, and past that what's worth least goes first,
  never one from the last minute or near you (`_too_many_bodies`). `World.can_walk_to()` feels its way along
  what a body lies on (a bridge to the bank, a deck to its ladder); only one on a roof or a tank rolls off
  (`World.ground_beside`). They also stay through train rides, and they're in the save (`_body_list`, `_bodies_back`).
- **A heap of a hundred** costs about 5 ms a frame at most: a body at rest does next to nothing (`Creature._at_rest`), only the nearest
  have all their fur, of those lying on top of each other five are drawn, with one arrow for them all (`Game._body_detail`).
  E takes the one you're nearest to and looking at; hold it to go through a heap.
- **Saving.** Besides dawn and every goal: every 20 s, when you pause, switch to another program or close the game. In it: where
  everyone stood (`_where`, by name; never on a train, ladder or boat) and the bodies. Written to a new file first, and
  the one before stays as `.bak`, used if the newest is broken (`Settings.write_safely`, `read_safely`; the character
  too). "New campaign" keeps the old story as `campaign_before_new.json`. The lobby says when it was saved.
- **The fire tower's cab:** a bed to rest in (it counts as indoors), and on its posts a light switch, the searchlight's
  lever and the siren's button: look at one and press E, on and off (`cinder_more.tower_at`, flags `tower_lamp`, `tower_search`,
  `tower_siren`). The searchlight shines where the one who switched it on looks, 130 m; it doesn't scare the game or
  the monsters, except Mothman and the Snallygaster. The siren makes deer run and brings the monsters (`hunt.called`); it
  winds down after 90 s, and is never on in a loaded game.
- The background music is the one from the first version, the same in both places: the user likes it. Leave it as it is.
- Tests: `--pt-bodies[=night|odd|many|save|ride|bridge]` (and `=cost`, in a window), `--pt-gap=places`, and
  `--pt-save=quit|kill|pause` followed by `--pt-save=back` with the same HOME and `--profile`.

### v0.20 — "Blackdamp" (both games, built 2027-01-02)
The user: "i some how started the train to ceader gap without filling water"; "more monsters chasing the train would be
cool and having the train ride be longer"; "some animal or monster for the mine, not too many but something. maybe an evil
faction of the dwarf?"
- **The whistle waits** for coal and water (All Aboard) and coal (Over the Gorge), and says so. A goal's `"after"` can be a
  list now; with `"not_yet"` its spot stays and says what's missing. The host checks too.
- **Longer rides.** The line is short, so the train stops twice on each of the three big rides (`game.ride_stops`): a tree or
  rocks on the track, then out of steam, 26 s each (20 on Easy). Two and a quarter to three minutes, not one. All of it follows from the
  ride clock (`_ride_dist`), so every computer agrees without messages. At a stop a rush comes out of the woods
  (`_ride_rush`, `saga.ride_rush`), and Hank hands out bullets again. In between, more of them and more kinds
  (`ride_cap()` 6/9/12). "It can be a slower ride, the monsters don't get in but they are on the side and have to be shot or
  burned": 3.3 m/s (it was 4.4), so they run along beside it; nothing but the two big flyers comes over the deck, and a
  flashlight doesn't chase them off. It never stands on the trestle, and nothing that walks is sent near it.
- **The Blackdamp gang** (blackdamp: the bad air in old mines): the evil dwarfs, with a green lamp on the cap and green
  eyes. Not a new creature: a dwarf made so by `Creature.make_blackdamp()`, underground, on the rides, in all of Part 2,
  and in Part 1 once the bread has made friends of the others. Down the mines one group of 2 or 3, minutes apart, never with
  the Beast, in the lit rooms or in the friendly knockers' hall (`deep._blackdamp_tick`).
- Test: `--pt-ride` with `--chapter=9`, or `--part2 --chapter=13` or `22`; `--pt-ride=mine` with `--part2 --chapter=12` or `20`.

### Shops and the workbench: several at once, and turning pictures (both games, built 2027-01-02)
The user: "transacting and using the work bench is hard… option to buy a number of things or craft a number of things,
otherwise you are just clicking and clicking"; "animate the items… just an icon in the stores and work bench"; "in part 2
when i press tab… that menu does not seem to fit".
- **[-] 3 [+] [Max]** on every row you can want more than one of (`stepper.gd`). It only picks the number; the button
  beside it ("Buy 3", "Sell 4 ($128)", "Craft 3") does it. Hold + or - to run. Max is what you can pay for or make, 99 at
  most. The price, how many you get and what it uses follow the number. Afterwards, and at each visit, it's back to 1, so
  a double click never spends twice. Sell all stays. Weapons, gear and armor are one at a time.
- **Money machine rule:** nothing bought, crafted and sold again may make a profit (99 at a time would print money). Cloth
  into bandages did, so a bandage sells for $3, not $4. The test checks every recipe.
- **Turning pictures** (`item_icons.gd`, models in `item_models.gd`): all items stand in the cells of ONE small 3D picture,
  drawn 30 times a second, only the ones in sight in the list, and nothing while no shop is open. A new item needs a model
  in `item_models.gd` (else it's a little sack, and the test says so). The steel trap snaps, flares and molotovs burn.
- **The Tab menu** ran off both sides in Part 2: the Caver skill's long line didn't wrap. Long text in a column wraps now.
- **Dwarfs stay to the end** ("you can keep them, don't make them as fast, but groups of 3 ok"). The bread used to end them
  for good (chapter index 6 on); now the peace lasts that chapter (`game.truce()`), and the first ones after it say why.
  One group of three at a time on any day (it was six from day 4), and a chasing one does about 4.6 m/s, not 5.7: faster
  than a walk, slower than a run. `--pt-monsters=dwarfs`. The user wants **no more new monsters** for now.
- Test (seconds, no valley built, real mouse clicks): `godot --headless --path . res://scenes/trade_test.tscn --
  --profile=t_trade [--part2]`; it also checks that every menu fits a 1600 x 900 screen with everything in the pack.
  `--pics=FOLDER` in a window takes pictures.

### v0.19 — "Ramshorn Woods" (Part 2, built 2027-01-01)
The user: "version 2 needs more houses and cabins. the people should come back after the dragon thing is killed. that
wooded part of the map can be a cryptid hunting ground where you have a fire watch tower and cabin to hunt animals and
cryptids. the sheep saquatch and others can be common there. another way down into the gorge too." And: "can bring moth
man back for version 2 as well."
- **The hunting ground:** the empty woods across the gorge are Ramshorn Woods. A fire watch tower you climb (the walkway
  sees over the trees, the cab is safe from everything), two deer stands, and a hunting cabin with a bed, a workbench and
  a board that counts what you brought down. Deer all day. Sheepsquatch day and night, and after dark the rest of them.
  `scripts/game/hunt.gd` brings them (the host), and only for people who are in those woods.
- **Mothman:** hunts at night all over Part 2, often in Ramshorn Woods, now and then a pair of red eyes on the tower.
  A light held on him drives him off, he never comes into a town or the tower's cab, and he's gone by morning.
- **More houses and cabins:** a miners' row on the road up to the company town, Opal's three tour cabins, a section
  house by the tunnel, and over the gorge three creek cabins, a farm with a barn, a trapper's shack and the hunting cabin.
- **The people come home:** once the Snallygaster is dead the company town's windows light up and its people are back:
  Ida (the company store trades), Amos, Miss Cora, Reverend Boone, Junie, and Clay at the hunting cabin. The town is then
  a safe place like the station. After the ending the search party spreads out there too.
- **The creek trail:** a second way down into the gorge, cut into its east wall by the hunting ground, with a rope to hold
  and a fishing camp on the gravel at the bottom. The Grafton Monster is down there.
- **Also:** the gorge's mist thins out as you climb down into it, falls onto its walls are softened like falls to the
  bottom, the Snallygaster killed on its nest means the one that chases the train is its mate, and the map names Cinder
  Gap's own places (it used to say Hollow Creek).
- `--pt-gap` (with `--playthrough --part2 --chapter=15`) tries all of it. Nothing in Hollow Creek moves.

### Milestone 3 — "Realism pass"
Replace placeholder shapes with real 3D models, textures and animations (free CC0 asset libraries or
commissioned art), recorded sound effects and music, realistic weapon models and animations, and
quality presets tuned for M-series MacBooks.

Better graphics with no bigger download (asked 2026-12-02: "is there a way to improve the graphics without
making it larger file size?"). The game has no image or model files: everything is built by code, and the
~59 MB download is almost all the Godot engine. So shader and setting upgrades cost kilobytes, only
speed:
1. Lighting: bounced light (SDFGI) and screen-space indirect light, on a new "Ultra" quality level.
2. A steadier image: TAA (or FSR 2) instead of 2x MSAA (no shimmering leaves), 4 shadow splits, softer
   shadow edges.
3. Sky and colour: drifting clouds in the sky shader, AgX tone mapping, colour grading by time of day.
4. Ground: a shader blending grass, dirt, rock and mud by slope and height, with procedural detail.
5. Life: grass near the player and trees and bushes swaying in the wind (vertex shaders), fireflies,
   falling leaves, mist in the hollows.
Real creature models (the main exception) would add a few MB each.

### Milestone 4 — "The Station" (first version done in Update 1.5)
Later: a longer repair quest, monsters climbing onto the cars, shovelling coal during the ride.

### Milestone 5 — "Last Train Out" (first version done in Update 1.5)
Later: the arrival in the city as a scene, an epilogue for each rescued character.

### Part Two — "The Deep Line" (proposed 2026-12-12; a first slice built as the v0.11 preview)
The user: "a part two... the train can go somewhere, and maybe we can have more like scary tunnels and
flashlight and searching and different monsters". Then: "check to see if there's any holes in the story,
especially from the last one, so the sequels match... new weapons and things like that, new abilities."

#### Two games (v0.12, 2026-12-12, the user: "Make Cryptid Forest 2")
The same code builds two apps: **Cryptid Forest** and **Cryptid Forest 2** (export preset "macOS Part 2", custom
feature `part2`, `Settings.part2`; project.godot overrides its name and icon, so it has its own save folder).
Cryptid Forest 2 has its own network games (tag and ports), starts its own campaign at the end of Hollow Creek's
story (everyone waiting at the station, a morning) by the cage lift, shows the Deep Line's own goal list and
NEXT, and has no train whistle. Earl asks you to find Wade; the Sheriff, Hank, Silas and Jo have Deep Line lines.
On its first start it copies the character from Cryptid Forest's folder (read only). Part 1 lost the "Part 2
preview" button; its cage lift stays as a side quest that leads into the sequel. Shared code means every fix and
graphics improvement reaches both games. Next chapters of Cryptid Forest 2 come from the Part Two plan above.

#### Cryptid Forest 2, the whole game (draft 2, 2026-12-13, for the user to go over)
The user: "work on building part2 as a logical story and making it a full game as part1, but this time part2. i
can go over design changes, etc with you". Draft 1 joined the Part Two plan below with the cave-system shape
above; a story editor and a game designer/engineer then challenged it, and this draft takes their fixes. Where it
differs from the older notes below, this one wins.

**The one-line story.** Weeks after the escape, Earl brings Number 9 back to Big Laurel with a search party to
find Wade. Wade is alive, deep in the cave under Cinder Gap, a dead coal town over the mountain. Number 9 takes the
Deep Line, Ruth's granddad's old run, through the mountain to Cinder Gap, and she's the town while they search. The
kids learn what happened the night of the 1979 fire, bring Wade (and secretly Danny) out, fix the line, and ride
out over the gorge to the city.

**Why everything happens.**
- **When:** Part 1 ends with everyone safe in the city. Part 2 opens weeks later: "Everyone got home. Earl
  brought Number 9 back up to Big Laurel with a search party." The party: Earl, Hank, Silas, Ruth (with her
  granddad's logbook), Mae (her store in the boxcar), Jo, and Granny Nell if she was freed. Everyone else is home.
- **One coal company, one set of workings** under the whole mountain, from Hollow Creek's mine to Cinder Gap.
  Long, long ago some miners dug too deep into a natural cave, ate the little ones' bread down there, and stayed:
  the knockers. In '79 the workings caught fire at Cinder Gap, and that night the dancing lights came up out of
  every shaft under the mountain. Danny followed them into Hollow Creek's mine (he dropped his lunchbox on the way
  down). The Deep Line was sealed and Number 9 was left at Big Laurel. Nobody died in '79, and Danny was never
  found.
- **Wade:** weeks before Part 1, the hungry one called him in Earl's voice; the knockers led him to the cage lift
  and down (his note). He went on through the Deep Line, and the knockers took him straight down a sinkhole by
  the tunnel mouth at Cinder Gap. He never reached the town. He's eaten the little ones' bread ("the little ones
  share their bread", his note), so time runs slow for him: he thinks it's been three days. The same bread is why
  Pip still looks young.
- **The proof it's really Wade:** the hungry one never goes under the mountain, and Wade knows the password. At
  the end of chapter 1 Earl says: "If he's alive, ask him what we call camp coffee. Only Wade knows." On the
  phone: "...Earl? It's Wade. Tell 'em it's mud soup." The deep cave stays free of the wendigo.
- **Why not walk home:** Cinder Gap is a dead end until the line is fixed (the trestle over the gorge is down,
  the rails by town are warped by the heat), and the search party came on the train. The Deep Line rejoins the
  main line past the gorge, so the way out is the way home.
- **The whistle:** the fake train in the Deep Line (built) whistled. In chapter 5 the Snallygaster's screech is
  the same sound: "That's the whistle from the Deep Line! The lights made the lamp, but THAT made the whistle!"
  In the finale, Number 9's whistle wakes it.

**The places.** Two maps, with a loading screen between them:
- **Hollow Creek's mountain** (Part 1's valley, only the station, the big tunnel and the Deep Line) for
  chapters 1 and 2.
- **Cinder Gap**, a new valley over the mountain, for the rest. Built in code like Hollow Creek, with the same
  trees, weather, lighting, fire and sounds.
  - **The station yard** where Number 9 parks with her lamps lit. It's the safe place, like town: Mae's boxcar
    store, Hank's guns on the flatcar, and a section house with a bed and a workbench.
  - **The dead company town** on its hill: company houses, the company store, the school, the church. Smoke
    drifts from cracks in the town's ground, but no sinkholes there; those are only out in the limestone woods.
    The mine office and the coal tipple are up on the ridge.
  - **The Cavern Tours lodge.** Cinder Gap ran lantern tours on the side until the fire in '79 shut both. Opal
    lives there.
  - **Sinking Creek**, which runs into the hill and vanishes, with the old tour boat landing. Sinkholes in the
    woods. The gorge and the broken trestle. Tunnels at both ends of the line.
- **The cave under Cinder Gap.** Our own cave, with no copies of real caves' famous spots. Huge rooms you can't
  see across, an underground river with blind white fish, flowstone, a tight squeeze, and a pit the kids cross
  with a rope-and-plank bridge they build. Opal's family's old tour signs and dead tour lights, chalk marks,
  coal-company paint. Below it, the old coal workings, still burning, where they broke into the cave. At the
  bottom, the knockers' hall.

**The new character: Opal Fenwick,** Cinder Gap's last cave guide. She was the girl at the ticket window in '79 and
never left. She lives in the lodge with her lantern and her mule, who hauls planks. She's Part 2's Silas: tall
tales, warnings, the tour key. "Saw a lantern go down that sinkhole a while back. Nobody comes up from there."

**Chapters** (C = cave, W = woods and town, R = ride):
1. **The Long Dark** (C, built, plus a new end). The search party at Big Laurel. The cage lift, the lamp room, Pip,
   chalk, the gas, the Beast of Bladenboro, the fake train light, Wade's note and cap. Then: Earl's password line.
   The lamp room's phone rings: "...Earl? It's Wade. Tell 'em it's mud soup." Ruth's logbook holds the key to the
   iron gate. Hank's dynamite clears the rockfall on the old branch so Number 9 can come down.
2. **Down the Deep Line** (R, then W). Everyone aboard. On the ride, the dancing lights show a false lamp on a side
   spur to fool you into throwing the switch: keep Number 9 on the main line. Out into Cinder Gap at dusk. Light
   Number 9's and the station's lamps, and survive the first night.
3. **Cinder Gap** (W). Search the dead town: Wade's knife at the company store (he left it for Earl at the
   tunnel mouth, and something carried it into town), then a big W and an arrow pointing down, at a sinkhole in
   the woods. Meet Opal at the lodge: the tour cave is the way down. The Sheepsquatch in the smoke (wool on the
   barbed wire means it's close).
4. **The Lantern Tour** (C). Opal's key, the big stairs, the generator: the tour lights come on room by room, and
   lit rooms are safe. The Hidebehind in the long passages. Build the rope-and-plank bridge over the pit. A page of
   Wade's notebook: "gone round by the river".
5. **Sinking Creek** (W). Follow the creek to where it vanishes. Fix the tour boat (oars, a lantern, a patch for
   the hull). The Grafton Monster in the creek. Opal's mule hauls the first trestle planks. At night, the screech:
   "That's the whistle from the Deep Line!"
6. **The River Below** (C). The boat ride, the blind fish, the knockers knocking from the banks to show the way.
   The Rawhead: glowing eyes at the still water's edge and a big splash (on Easy it only rocks the boat). An old
   1979 newspaper: "the night the lights came up out of the mine." The river goes under the rock; the knockers
   knock, then point up: the only way on is through the old coal workings.
7. **The Mine Map** (W). The mine office by the tipple. The map was torn in four, the pieces are around the valley,
   and it shows the Breakthrough. Red eyes on the ridge at dusk: the Mothman warns of trouble. That night Hank
   follows a little light into the woods, sure it's Danny. Bring him back before he reaches the sinkhole. More
   planks.
8. **The Burning Seam** (C, the deepest). Down the old workings: gas, Pip, no fire, the knockers knocking before
   a cave-in. Through the Breakthrough to the knockers' hall. Wade is there, thin, sure it's been three days.
   The dancing lights' big attack: stand on the iron rails until they give up, then out.
9. **The Nest** (W, at night). Fix the line: the planks onto the trestle, the pick on the warped rails, and the
   searchlight fitted to Number 9. The Snallygaster's nest is in the tipple. If your Part 1 didn't burn the
   wendigo's heart, it's waiting in the cold gorge: a second chance.
10. **Over the Gorge** (R). Blow Number 9's whistle, and the Snallygaster answers. The fight is out in the open on
    the trestle: the searchlight dazzles its one eye, the steam blast knocks it off. The far tunnel mouth is the
    finish line.
11. **The End.** Wade and Earl on the footplate. Home.

**Secret side quest, Danny's lights** (from chapter 6 on; Hank's night in chapter 7 sets it up): carry cold iron,
follow the dancing lights to a hidden part of the cave, and bring Danny home. **The user to choose:** Danny still
nine (fairy time, the bread) or grown up.

**More to find:** Wade's W marks (a counter), Danny's things, old tour tickets, Opal's family's tour signs, the
blind fish (a photo for Opal).

**Monsters.** New: the Snallygaster (finale), the Sheepsquatch (the smoke), the Rawhead (still water; eyes and a
splash, never "Bloody Bones"), the Beast of Bladenboro (done). Back: the dancing lights, the knockers (friends),
the Hidebehind, the Grafton Monster, the Mothman (a warning, never near a bridge or the trestle), the wendigo (only
if not burned, and never in the cave), Bigfoot (a cameo shoving a tree off the track), and the woods' animals.

**New weapons and tools,** one or two a chapter: the headlamp and chalk (1), dynamite as a story item (1), the gas
mask (3), the miner's pick and glow sticks (4), the boat (5-6), the crossbow with glow bolts (6), the lever-action
rifle (7), cold-iron rail spikes (8), the searchlight and steam blast (9-10). Two new skills: Caver and Engineer.

**How it's built** (the engineer's review):
- **Chapters:** `Story.CHAPTERS_2` with a `Story.chapters()` accessor in place of today's `Settings.part2` shortcuts.
  A new `flag` goal type (done when a flag is set, the yellow light at `at`) lets scripted places (deep.gd, a new
  cinder.gd) finish goals. `siege`, `ride`, `deliver` hints and `light` read their details from the chapter data
  instead of Part 1's farmhouse, train waves, coal car and hill fires. Old CF2 saves (chapter 9 plus start_at
  "deep") move to the new chapter 1.
- **The second valley:** a `World.map` switch. Cinder Gap's layout lives in a new preloaded `cinder.gd`;
  terrain.gd's valley numbers become a profile. Hollow Creek's code isn't touched, so Part 1 can't break. The safe
  zone is the station yard. Part 1's side quests and robot checks are gated by map.
- **Map changes over LAN:** the map comes from the chapter (never stored on its own). When the next chapter is on
  the other map, the host saves and reloads everyone through the same path as "start chapter", with a loading
  screen. Late joiners load the right map from the chapter.
- **The cave:** deep.gd grows floors at different heights (ramps, shafts with ladders, water pieces), a grid lookup,
  piece lists in `scripts/data/caves.gd`, entrances as fade-and-teleport (the ground never needs holes), several
  lamp- or generator-lit safe rooms, and one mesh per region so far rooms aren't drawn.
- **The boat and the finale:** the train's ride code becomes "a vehicle on a path", shared by the train, the boat
  and mine carts. The boat steers itself.
- **Speed on the M3:** only the player's light casts shadows, a few shadowless lights per lit room, glowing
  bulbs in corridors, only the current map's cave built.

**Build order** (about a release a week, each with robot checks):
0. Engine work nobody sees: CHAPTERS_2, the flag goal, chapter 1 ported, old saves moved. A throwaway test of the
   bigger cave (3 levels, a ramp, a river, a boat on a path, creatures routing, frame time on the M3) runs
   alongside: it's the riskiest piece.
1. Chapter 1's new end (search party, password, phone, rockfall) and chapter 2's ride.
2. Cinder Gap, rough: the map switch, the valley, the station yard, both tunnels, the arrival, the first night.
   Proves map changes over LAN.
3. Chapter 3, then one chapter per release: 4 (cave v2), 5 (the creek), 6 (the boat), 7 (the map), 8 (Wade),
   9 (the nest), 10-11 (the finale, the ending). Then Danny.

**Changes to Part 1's text** (the same code serves both games): Silas's "the mine down there caught fire in '79"
becomes "the company's mine caught fire in '79, clear over at Cinder Gap"; CF2's Sheriff and Earl lines for the
search party.

#### Building: the whole of Cryptid Forest 2 (2026-12-13, the user: "build everything ... so it's a full part 2")
After v0.13 the user asked for all of Part 2 at once, not a chapter a week. Built in one go: three helpers in
parallel (the new monsters; the new weapons, tools and skills; the big cave engine) while the valley, the story and
the rides were built here. Where the user hadn't decided yet, these defaults (easy to change):
- **Danny** comes back still nine (the little ones' bread: time goes funny), found by following the dancing lights.
- **Opal's animal** is a mule, Clementine (she hauls planks to the trestle).
- **The Rawhead** is only glowing eyes and a big splash; on Easy it just rocks the boat.

**Cinder Gap** (scripts/game/cinder.gd; Terrain profile "cinder"; World.map; Story.map_of):
- The same ground, trees, water, sky, weather and fire as Hollow Creek. The whole valley sits 22 m higher, so
  Sinking Creek runs at the bottom of a deep gorge that ends where the creek runs into the hill (a dark mouth by
  the boat landing). A path goes down into the gorge's end; anyone who falls in gets "E: Climb up the rocks".
- The railway runs the other way: out of the Deep Line's tunnel (north), down the west side past the station
  yard (the safe place: Number 9's lamps, a fire barrel, the station house with a bed), over the gorge on the old
  timber trestle (broken in the middle until fixed: barriers, "DANGER: TRESTLE OUT"), and on to the far tunnel.
  The heat-bent rails by the station need a pick. A short spur by the Deep Line's tunnel holds the false lamp.
- Up the west hill: the dead company town (eight company houses, the COAL CO. STORE, the school, the church, all
  dark, smoke from glowing cracks). Up the ridge: the mine office, the coal tipple (the Snallygaster's nest) and
  No. 3 mine. By the gorge's end: Opal's Cavern Tours lodge (lit), the stair house over the big stairs, her mule's
  pen, plank piles, and the path down to the boat landing with the old tour boat. A rope-and-plank footbridge
  over the gorge, five sinkholes in the woods (Wade's has a painted W and an arrow), a barbed wire fence with wool.
- **Its own look** (the user: "we definitely want new areas to play that are different than part 1"): later in
  the fall (rust and brown leaves, a third of the hardwoods bare), burn scars of grey ash and black char round the
  dead town and the mine with charred snags and burnt pines, pale limestone on every steep face (the gorge walls,
  the ridges, the sinkholes) and white limestone ledges along the rims, black slag heaps by the tipple, and smoke
  haze over the whole valley (browner, thicker fog). A split-rail fence runs along both rims of the gorge.
- Moving between valleys: the map comes from the chapter. When the next chapter is in the other valley, the host
  saves and everyone reloads (with "Loading Cinder Gap..."). Late joiners load the right valley from the chapter.

**The chapters as built** (Story.CHAPTERS_2; Cryptid Forest 2 numbering; draft 2's chapter 2 became chapters 3-4):
1. The Long Dark (the Deep Line). 2. A Knock on the Line (the phone, the key, the dynamite).
3. **All Aboard**: coal and water for Number 9, the whistle, and the ride from Big Laurel into the mountain, with
   the dancing lights darting at the iron train (`route: deep_out`).
4. **Down the Deep Line**: the train comes down the last of the Deep Line into Cinder Gap at dusk and stops: a
   lamp is waving on a spur. Shine your light on it and it bursts into the dancing lights; stay on the iron train
   till they give up; roll into the yard; light the three yard lamps; survive the first night.
5. **Cinder Gap**: search the dead town, Wade's knife in the company store (Earl: it was left at the tunnel
   mouth; something carried it to town), Wade's W by the sinkhole, wool on the wire (the Sheepsquatch), and Opal.
   She gives the stair house key and planks.
6. **The Lantern Tour** (the cave): the big stairs, the generator (lit rooms are safe), planks across the pit,
   Wade's notebook page ("gone round by the river"), back to Opal.
7. **Sinking Creek**: down to the landing (the Grafton Monster in the creek), oars from Opal's porch, a lantern
   from Mae, tar from Hank, fix the boat, haul planks to the trestle, and the screech in the night ("That's the
   whistle from the Deep Line!").
8. **The River Below** (the cave): push off, the boat ride (the Rawhead, the knockers), the 1979 newspaper, follow
   the knocking, up through a sinkhole, tell Earl: the way on is the coal workings.
9. **The Mine Map**: the mine office, four torn pieces of the map round the valley (red eyes on the ridge), Hank
   follows a little light across the gorge calling for Danny (bring him back), put the map together with Earl.
10. **The Burning Seam** (the cave): down No. 3 mine, the Breakthrough, Wade at the little table of bread in the
   knockers' hall ("three days?"), the dancing lights' attack (stand on the iron rails), bring Wade up, Earl.
11. **The Nest**: the last planks on the trestle, the bent rails, Hank's searchlight bolted on Number 9, the nest
   on the tipple (the Snallygaster wakes and screams like a whistle), rest.
12. **Over the Gorge**: coal, the whistle, and the ride over the trestle with the Snallygaster after the train
   (searchlight in its eye, E on the flatcar for the steam). 13. **The End** (Danny too, if you found him).
- New people: Opal Fenwick, Wade Combs, Danny Pruitt. Earl, Hank, Mae, Ruth, Dell, the Sheriff, Silas and Jo all
  have lines for each chapter. Chapter select works in Cryptid Forest 2 (Net.part2_chapter sets up the flags).
- Story events live in scripts/game/saga.gd (the rides' routes and waits, the false lamp, the yard lamps, the
  gorge, the cave doors, the boat, "then" hooks, the ending).
- Robot: `--part2 --chapter=13 --playthrough --pt-cf2` plays the whole story from "All Aboard" to the end, across
  both valleys (the robot hands over through each reload).
- **The new monsters** (scripts/game/cf2_monsters.gd, cf2_creature.gd, cf2_beasts.gd; robot `--pt-cf2-monsters`):
  the Sheepsquatch (roams Cinder Gap at night, wool on the wire first; the story's fence sends one), the Rawhead
  (eyes and a splash at the boat's "rawhead" point), the Snallygaster (wakes on the tipple in "The Nest", chases the
  train in the finale with a boss bar; the train's searchlight swings onto it and dazzles it, E on the flatcar
  blasts steam), and the knockers (friends: they knock to show the way on the river and after it).
- **The new gear** (scripts/game/gear.gd, gear_models.gd; robot `--pt-cf2-gear`), handed out by the story and also
  for sale in Part 2 only: glow sticks (Opal, ch 5), the lever-action (Hank, ch 7), the crossbow and glow bolts
  (Hank, when you bring him back, ch 9), the gas mask, the miner's pick and cold-iron rail spikes (Hank, ch 10;
  the bent rails need the pick), the searchlight (Mae's shop). New skills: Caver and Engineer. Keys 1-9 as before,
  0 the pick; press 7, 8 or 4 again for the lever-action, the crossbow or the searchlight.
- **The cave under Cinder Gap** (deep.gd now builds from a layout in scripts/data/caves.gd; robot `--pt-cave` with
  `--cave=cinder`): mounted at (0, -48, -40) under the valley. Ways in: Opal's stair house (locked till her key),
  a sinkhole west of the gorge (the way up from the river's far beach), and No. 3 mine (boarded till chapter 10).
  The tour level (generator, the Ballroom, the Long Hall, the squeeze, the Pit and its rope bridge of 4 planks, a
  ladder down), the Whispering River (the boat from the landing to the beach; pushing off at the surface landing
  puts everyone in it), the beach (the 1979 newspaper, Danny's crack: cold iron lets you through), and the burning
  workings, the Breakthrough and the knockers' hall (Wade at the table of bread, iron rails for the lights' attack).

#### Built: v0.13, the groundwork and chapter 2 (2026-12-13, the user: "Yes, start building")
- Cryptid Forest 2 has its own chapter list, `Story.CHAPTERS_2`, numbered after Part 1's (`Story.P2` = 11, so
  Part 1's "ch>=9" world state holds and its "ch=N" lines never fire). `Story.chapter_at`, `all_chapters`,
  `last_chapter`, `chapter_number`. The old shortcuts (`Settings.part2` in objectives, next step, talk, story
  points) are gone. A new goal type, `flag`, is done when a flag is set. A chapter can hand NEXT to the Deep Line's
  own guide (`"guide": "deep"`). Saves from v0.12 (chapter 9) move to chapter 1 or 2.
- Chapter 1 "The Long Dark" is the built Deep Line with four flag goals; the search party (the Sheriff, Earl,
  Hank, Ruth, Dell, Mae, Silas, Jo) waits at the station and the hikers went home. Earl now plants the password.
- Chapter 2 "A Knock on the Line": the lamp room phone rings (heard down the shaft); Wade's call ("mud soup",
  bring the train, the branch is caved in); tell Earl; Ruth's gate key (only after Earl); Hank's dynamite; light it
  at the cave-in on the branch to the main line (a side tunnel west off the south line: the old south end is the
  valley's edge), a 6 s fuse, run, BOOM (dust, flash, shake; too close knocks you down, never hurts on Easy), and
  the branch is open with its own rails (iron for the lights too). Chapter 3 "Down the Deep Line" is a "to be
  continued" ending for now.
- When the goal is on the other level, NEXT and the yellow light go to the cage lift first.
- Robot: `--part2 --playthrough --pt-deep` plays both chapters (55 checks).

#### Arrows come back (2026-12-13, both games; the user asked whether skinning a bow kill returns the arrows)
The host counts the arrows that hit each creature (`Creature.arrows_in`, sent with `Game._hit`). Skinning the body
gives them to whoever skins it, each with an 80% chance it's still good (`Game.ARROW_KEEP`), and the message says
how many snapped. Misses are lost. Robot check: `_arrows_back` after the bow on the shooting range.
Also from the user (playing CF2 on the M5): "where is part 2 and all of the stuff? this is like a hybrid of a
mine from part 1?" Cryptid Forest 2 is only the Deep Line chapter so far, under Part 1's mountain. The next
chapters (where the train goes, new places and monsters) are the obvious next build.

#### Built: the cave engine (2026-12-13, build order step 0's "throwaway test of the bigger cave", kept)
deep.gd is data-driven now: a map has one deep level, built from a layout in `scripts/data/caves.gd`. Hollow Creek's
is the Deep Line ("deep_line", every number as before); Cinder Gap's will be the cave under the town ("cinder"),
mounted by the map with `deep.build_cave(world, "cinder", origin, {"tour": [lodge_door, face], ...})`.
- Pieces have their own floor heights, ramps and carved stairs, a ladder shaft (players climb it like the water
  tower's), ledges with invisible barriers (nobody falls into the Pit, the shaft or the river), a grid to find the
  piece under a point, and creature routes across levels (big monsters can't use the tight squeeze).
- The cave: the entrance hall (the "tour" door, the generator), the big stairs, the Ballroom, the Long Hall, the
  squeeze, the Pit and its rope bridge (8 planks, item "plank"), the shaft down to the boat landing, the Whispering
  River (blind fish, the tour boat "Lady Opal" riding a fixed path, named points for the story), the far beach (the
  "sinkhole" up, Danny's sealed passage), the burning coal workings ("mine" from the mine office, the incline, gas,
  the hot seam), the Breakthrough and the knockers' hall (tiny lights, the table of bread, Wade's spot).
- Tour lights on poles come on room by room from the generator; lit rooms keep monsters out like the lamp room.
- Lumpy rock (flat colliders), columns, flowstone, stalactites and stalagmites, mud and puddles; one merged mesh per
  region, and far regions aren't drawn.
- Not real Mammoth Cave names: the river is the "Whispering River" (not Echo River).
- Robot: `--part2 --cave=cinder --playthrough --pt-cave` (in Hollow Creek, entered by the cage lift).

#### The shape of Cryptid Forest 2 (the user, 2026-12-13)
"so its basically a cave exploration, that is good. it can be like going into mamouth cave system and through a
whole game for part2. it can alternate between the cave, searching for people and things down there, and stuff
in the woods, etc". So the whole of Part 2 is a big cave system in the spirit of Mammoth Cave (an original
one, not a copy of the real park): chapters go down and come back up, alternating cave chapters (searching for
missing people and things in the dark) with chapters in the woods above (new entrances, sinkholes, springs,
camps, weather, night hunts). Each trip down goes deeper and reaches a new part of the cave; each trip up comes
out somewhere new in the woods.

#### Built so far: the v0.11 "Part 2 preview" (2026-12-12, the user: "Build the tunnel slice")
scripts/game/deep.gd. The **Part 2 preview** button in the camp starts a throwaway copy (like a chapter replay:
the main save is never touched) on a morning in the last chapter, by the cage lift in the big tunnel. The lift is
also there in every normal game, so the kids can find it themselves (Silas tells of it).
- The level: 48 m down (World.DEEP_Y), below the lowest ground in any world, built in code from boxes joined by
  doorways (no world.rng: the forest doesn't move). The old railway with brick lining and rails, the lamp room,
  a junction, a gas stretch, a big cavern (the No. 2 switchyard), the north tunnel to an iron gate, and timbered
  mine galleries looping round through a lunch room and a caved-in spur. Anything below World.DEEP_TOP is "down
  there": up top and down there are separate (monsters only hunt players on their own level, shots aren't heard
  through the rock, no rain, wind or day music).
- Pitch dark (only your light, the lamp room's lamp and things that glow; a little more on Easy). The lamp keeps
  monsters out of the lamp room, like the lit town. "I'm stuck!" down there takes you back to the lamp room.
- Lamp room: a miner's headlamp (wider beam, batteries last twice as long) and spare batteries, Pip the canary
  (somebody's been feeding Pip... the little ones?), chalk (X draws a glowing arrow on the ground, everyone sees
  it, friends who join later too), the old railroad phone (three knocks down the line).
- Gas: Pip goes quiet, no torch, flares or molotovs, coughing and damage after 12 s (18 s on Easy).
- The Beast of Bladenboro: a big black cat, its eyes glowing in the dark; light in its eyes drives it off; it
  leaves the lamp room alone.
- The dancing lights copy a train lamp coming down the north tunnel, then burst into wisps; they can't cross
  the iron rails, so standing on them keeps you safe.
- Wade's trail: his note in a locker in the lunch room ("Something called me in Earl's voice... the little
  ones' knocking led me down here... I'm going on with them toward Cinder Gap"), and his orange cap on the iron
  gate, where two bars are bent apart, with a W scratched beside it. Earl reacts ("I'm coming back for him"),
  and the ending no longer lists Wade as only remembered.
- Tests: `--playthrough --pt-deep` (32 checks with real key presses: the lift both ways, the dark, every
  pickup, chalk, real walks up the line and back through the galleries, the gas, the lamp, the Beast, the iron,
  the fake light, "I'm stuck!"), on every difficulty, several seeds and over LAN (the follower sees the dark
  and the chalk). An independent review found and fixed: goggles refused "too bright" underground by day,
  surface creatures that fell through the ground being rescued into the tunnels, gunshots heard through the
  rock, chalk not shown to late joiners, the wheel sticking on the torch in the gas, the headlamp's brightness
  being overwritten, the preview dropping kids far from town in their real save, a lit room's Beast camping at
  the door, and story holes (how Wade got past the gate, why he wrote "light's nearly gone" in a room full of
  lamps, Earl still mourning him).
- A second round (the user: "use subagents to challenge the story itself and other design"): a story editor
  and a kid-playtest designer. Fixed: Silas now tells of the lift in chapter 5 (his tall tales were never heard
  during play); nobody died in the '79 fire; the hungry one no longer "knocks" (the knocks prove it's Wade);
  Wade's note says why he didn't ride back up (it calls down the shaft in Earl's voice every night); Earl
  introduces himself before reacting to the cap, and stops mourning Wade once he knows; the ending counts the
  note too; "Part 2 preview" and "To be continued" only in the preview (in a normal game it's a side quest that
  ends "Maybe one day you'll follow him"); the purple light leads to the cage (preview), the headlamp, Pip,
  the cap, then to Earl; the note and the cap stay on screen long enough to read; Pip "stopped singing (Pip is
  okay)"; a first-sighting hint for the Beast ("shine your light right in its eyes"); blacking out down there
  wakes you in the lamp room; the battery message points to the lamp room's shelf; "walk along the rails"; the
  Beast waits 3 minutes after a kill and its pelt sells for $90 (no money farm); a clearer gallery sign; "(That's
  for Part Two!)" at the gate.

#### What Part 1 leaves open (checked against scripts/data/story.gd)
- **Wade** walked off after a voice that sounded like Earl, and the ending lists him as "remembered".
  Part Two saves him.
- **Danny Pruitt** followed the dancing lights in 1979. His lunchbox turned up deep in the mine ("the little
  ones kept this safe"), but nobody found Danny. Part Two's secret side quest.
- **"The little ones were miners once. They dug too deep."** (Silas) Never explained. Part Two goes down
  to where they dug.
- **"Something is pushing the bears down off the hills."** (a Mae rumour) Never explained. Part Two: the
  Sheepsquatch, driven over the mountain by Cinder Gap's smoke.
- **"Forty years"** comes up three times: Danny (1979), Number 9 parked, no train at Big Laurel. Part Two
  makes it one night in 1979: Cinder Gap's mine caught fire, the Deep Line was sealed, Number 9 was left at
  Big Laurel, and Danny followed the lights. Finding out what happened that night is Part Two's mystery.
  Never name the current year (it would break "forty years").
- **Endings that differ:** the wendigo's heart is only melted if you threw fire at it on the ride
  (`wendigo_burned`), and the witch, the Tailypo and Nell are optional. Part Two reads the finished Part 1
  campaign when there is one. Without one (a new player, the other Mac), it assumes the full ending.
  - If the wendigo wasn't burned: "It never followed you out of the mountains", and Part Two goes back
    into them. It returns once, as a second chance to melt its heart.
  - If Nell was freed, she comes along as the train's healer. If not, the witch stays in Hollow Creek.
- **Holes in my first pitch, fixed below:**
  - **The voice.** Part 1 teaches "never answer the voices" (Mae, Ben, Earl's own story), so a voice saying
    "Earl?" would read as the hungry one's trick. The proof that it's really Wade: the knocks come from under
    the mountain, where the hungry one never goes, and Wade says something only Earl knows. (Silas's night
    warning no longer says the hungry one knocks.)
  - **The radio.** Wade has no radio. Instead, the Deep Line's old railroad phone in the city depot rings
    after forty years: Wade found a phone box down the line.
  - **Why nobody took the Deep Line before.** Its railway branched off the main line in the mountain and caved
    in after the fire in '79 (the "TO MAIN LINE (CLOSED)" rockfall in the preview). The miners' cage lift in the
    big tunnel, with its little red lamp the knockers keep lit, is the only way down. Number 9 rolled straight
    past it on the Part 1 ride.
  - **The Mothman and a bridge.** Never put the Mothman on the trestle or near a bridge collapse. That would
    echo the real Silver Bridge disaster (CRYPTIDS.md section 9). He only shows up as red eyes warning of
    trouble, elsewhere.
  - **The Snallygaster's moonshine vat.** Not for young kids. It comes to Number 9's whistle instead (it
    answers whistles), and "it fell in a big old vat" stays as one of Silas's tall tales.
  - **No fire in gas tunnels, but the dancing lights only fear fire.** The new counter is cold iron, from
    folklore: lights can't cross iron. That means the rails, the miner's pick and rail spikes.
  - **The Pope Lick goat-man** is a trestle legend, but real kids have died on that real trestle. Left out.
  - **"Out to a new valley"** didn't take anyone home. The Deep Line loops through the mountain and
    rejoins the main line near the city, so the ride ends at home.

#### The story
- **Why go back:** two openings, from the Part 1 save.
  - If the kids found Wade's cap (the v0.11 preview), Earl knows Wade is alive. Weeks later he still rides the
    cage lift down every evening, but he can't fit through the bent bars of the iron gate. Then the Deep Line's
    old phone rings in the lamp room: three knocks, and "...Earl?"
  - If not, the phone is the first news: three knocks along the rails at the city end of the line, then the
    phone, "...Earl?"
  - Either way the proof it's really Wade, not the hungry one copying voices: the knocks come from under the
    mountain, and Wade says something only Earl knows (their hunting-camp joke). Ruth brings her granddad's
    logbook: the Deep Line was Number 9's old run, to Cinder Gap, until 1979. Earl, Hank, Silas ("Me? On a
    train? AGAIN?"), Mae and Jo take Number 9 back in.
- **The train is the town:** Number 9 moves on each chapter. Parked with her lamps lit, she's the safe
  place, like town in Part 1: monsters won't come aboard, and at night they gather at the edge of her light.
  She has a bed in the caboose (the rest menu), a workbench, Hank's guns on the flatcar and Mae's supplies in
  the boxcar. Rides between stops use the Part 1 ride.
- **Places, down the line:** the big tunnel and the iron gate; the Deep Line tunnel; a broken wooden
  trestle over a gorge; **Cinder Gap**, a dead company town where the coal has burned underground since 1979
  (smoke from cracks, warm ground; made up, not Centralia); the deep mine under it; a flooded level with a
  black, still lake; the knockers' hall; then the long way round and home.
- **Chapters (about an hour each, each one a rescue or a mystery):**
  1. **A Knock from the Mountain:** the knocks, the phone, the logbook. Coal up Number 9 in the city yard.
  2. **The Long Dark:** the cage lift in the big tunnel down to the Deep Line (built: the v0.11 preview). A
     train light comes the other way: it's the dancing lights, copying a lamp as Silas warned. The kids clear the
     rockfall on the old branch so Number 9 can follow them down.
  3. **The Trestle:** replace the missing planks over the gorge. The Snallygaster's screech sounds just like
     a whistle: "That's the whistle we heard!"
  4. **Cinder Gap:** search the houses, the company store and the school. Find more of Wade's carved "W"
     marks and his hunting knife (his cap was on the iron gate). The Sheepsquatch is in the smoke.
  5. **The Canary:** Pip sings in the good air. Down into the mine, where the knockers knock before a
     cave-in.
  6. **The Mine Map:** four torn pieces in the mine office. A 1979 newspaper: "the night the lights came up
     out of the mine."
  7. **The Still Water:** cross the flooded level past the Rawhead. The Grafton Monster walks the
     underground river.
  8. **Wade:** found in the knockers' hall, alive. He thinks he's been gone a few days, not weeks. Down
     here, time runs slow (this foreshadows Danny, and Pip, who looks young after forty years).
  9. **The Nest:** the Snallygaster's nest up in the tipple. Fit Number 9 with the searchlight and the steam
     blast.
  10. **Through the Mountain:** the big ride out through the deep tunnels with the Snallygaster after the
      train. Shovel coal, blast steam, aim the searchlight.
  11. **The End:** Wade and Earl on the footplate ("Wade would've loved this", from Part 1, now he does).
      With Danny found too, the "Remembered" line is empty.
- **Secret side quest, Danny's lights:** carry cold iron, follow the dancing lights deep under the mine,
  and bring Danny home. **The user to choose:** Danny walks out still nine years old (fairy time; Wade's "one
  night" sets it up), or grown up, a bearded man the knockers raised. Either way Hank gets his brother back.

#### Monsters
- **New:**
  - **Snallygaster** (the big one): one-eyed and winged, its screech copies a train whistle. It made the
    "whistle" from the mountain. Its eye is the head shot, and the searchlight dazzles it. Finale boss.
    Use the creature, never the 1909 newspaper story.
  - **Sheepsquatch:** white, shaggy, ram horns; hides in Cinder Gap's smoke. Wool on barbed wire warns it's
    near. It charges in a straight line like a bull: step aside and it rams a tree and is dazed.
  - **Beast of Bladenboro:** a black cat in the tunnels, only its eyes showing. Light in its eyes drives it
    off.
  - **Rawhead:** the old bogeyman of still, deep water. Its eyes show in your light just before it lunges
    from the lake's edge. Stay off the edge, use the boat, and don't drink still water after dark.
  - **Flatwoods visitor** (optional mid-boss): a tall one in the smoke, the greys' big cousin, breathing a
    choking mist. A gas mask lets you push through to it.
- **Back from Part 1:**
  - the Hidebehind (perfect in long corridors)
  - the Grafton Monster (sound carries further underground)
  - the dancing lights (the fake train light; cold iron stops them)
  - the knockers (friends who warn and guide)
  - the Mothman (red eyes as a warning, never on a bridge)
  - the wendigo (only if your Part 1 didn't burn it)
  - Bigfoot in a cameo (he shoves a fallen tree off the track and watches the train go: "territorial, not
    cruel")

#### New weapons
The number keys 1-9 are full and the kids know them. Each new weapon shares a number with the one it's
like: press the number again to swap.
- **Miner's pick (2, with the hatchet):** a heavy swing; digs through small rockfalls and coal seams
  (coal for the train) and breaks boarded doors. Cold iron: the dancing lights scatter from it.
- **Lever-action rifle (7, with the rifle):** seven quick shots, no scope; the gun for close tunnel fights.
- **Crossbow (8, with the bow):** quiet and strong. **Glow bolts** stick in a wall and light the room with no
  flame, so they're safe in gas. Pick the bolts back up.
- **Flare gun (own key):** lights a whole cavern or the sky for a minute, and light-haters back off. It's
  fire, so not in gas.
- **Dynamite (own key):** clears rockfalls and blocked doors with a huge boom every monster hears. Not in
  gas, and the knockers grumble about it.
- **Number 9's steam blast:** a cord on the engine (Ruth's granddad's valve, from Part 1) blows steam out the
  sides and knocks monsters off the cars.
- **Number 9's searchlight:** aim it from the cab roof; it dazzles the Snallygaster and the Beast.

#### New abilities and tools
- **Headlamp:** light without using a hand, so two-handed guns and the pick work in the dark.
- **Chalk arrows** (draw one on the wall, they glow) and **glow sticks** (throw for light without fire).
- **Listen** (hold a key): nearby footsteps show as rings on screen. It's how you hear the Grafton Monster
  and the Beast before you see them.
- **Knock for the knockers** (after you help them): knock three times, and they knock back from the way
  out.
- **Pip the canary:** sings while the air is good. If Pip goes quiet, back out (no fire past that point).
- **Crawl** through low gaps and vents, and a **rope and grapple** to climb up and down shafts.
- **Mine carts** to ride, a **handcar** (two players pump it to scout a side line), and coal chutes to
  slide down.
- **Hand mirror:** look behind you without turning. It counts as looking, so the Hidebehind freezes.
- **Gas mask** for the smoke and the Flatwoods mist.
- **Shovel coal** on the ride for speed, and **throw switches** at junctions (choose the way).
- **Two new skills:** Caver (crawl and climb faster, chalk glows longer, hear further) and Engineer (repairs
  faster, a faster train, a stronger steam blast).

#### Plant it in Part 1 (small text changes, if wanted)
- A Silas rumour about the Deep Line.
- Ruth: "Granddad drove Number 9 to Cinder Gap, till the fire in '79."
- A dark iron gate glimpsed in the tunnel wall at the very end of the ride.
- An ending line: "Somewhere under the mountain, something knocked three times."

#### How to build it
A second campaign in the same game, not a new project: Play > Part 1 / Part 2. It keeps the same LAN play,
guns, creatures, HUD, story system and robot tests. Your level, skills, money and guns carry over (a starter
kit if you never played Part 1).

The big new piece is **underground spaces**. The ground is a height map, which can't have holes, so tunnels
are built in code from pieces (straight, bend, fork, room, shaft, rockfall) as their own spaces, entered
through portals. Build a small slice first, for the kids to try before the whole story: one tunnel stretch
with the headlamp, chalk, Pip, cold iron and the Beast of Bladenboro.

## Tools and assets (free, open source, no account needed)

- **Godot 4.7** – the engine (installed with Homebrew).
- **Blender** – 3D models and animation (already on this Mac). Used for Milestone 3, scriptable from the
  command line to import, clean up and export models as `.glb` for Godot.
- **Krita or GIMP** – textures and UI art (open-source Photoshop alternatives).
- **Audacity** – cleaning up and trimming recorded sound effects.
- **Asset libraries (CC0, free for commercial use):** Poly Haven and ambientCG (photo-real textures,
  rocks, trees), Kenney and Quaternius (characters, animals, props), Freesound (sounds; check each
  licence).
- Skipped for now: SpriteCook (community plugin, 2D-focused, sends your prompts to its own servers,
  limited free tier).

## Notes and decisions

- **Voices and real sounds (v0.18, 2027-01-01, the user: "would improve a lot with audio and sound effects ... audio of animals,
  maybe people speaking ... keep the subtitles though. The guns seem good").** *People talk:* every line in story.gd is recorded
  (tools/voices_make.py: Kokoro, and Whisper checks the words) in art/voices.bin, one voice each, played by autoload/voices.gd;
  the mouth moves as long as they speak and the music steps back. The words stay on the screen. Also out loud: the voices in the
  trees (your name only in the text), Wade on the phone, Danny, the Tailypo, the witch's laugh. A tick box turns voices off.
  A changed line without a new recording is only written: run the script again. *(In brackets)* = what they do, never spoken.
  *Recordings* (tools/sounds_make.py, art/sounds.bin, credits in CREDITS.md): a name there replaces the made-up sound of that
  name, "bear/growl" only for a bear (`Sfx.who`). Every animal and monster has its own; "attack" and "pain" are short, since they
  come fast. Left made up on purpose: the guns (the user likes them), thunder right overhead, the Grey's warble, and the Snallygaster's
  scream, which the story needs to sound like a train whistle. Only public domain and CC0: the repository is public, and Pixabay
  doesn't allow passing its files on as files. Check: `--playthrough --pt-sound`.
- **After the user's Part 1 playthrough (v0.17.1, 2026-12-25: "it feels really good").** *Gun smoke* hid the hits and the
  follow-up shot: it's thin now and gone in a third of a second (it hung for a second and a half). *Skinning* (Blood and
  gore on): the body comes apart while the bar fills (scripts/game/butcher.gd): a gash, the hide off, legs, arms, head,
  with the knife in your hand; the same 1.5 s as before, on every computer that has Blood on. Stop half-way and it
  stays half done. What's left lies there 8 s. With Blood off it's as it always was. The Sheepsquatch's haze is soft now
  (its puffs were hard dark balls), and blood on the ground is no longer painted onto smoke.
- **The gorge, bullet holes and people who walk with you** (v0.18.1; the user, 2027-01-01, playing Part 2: "you can't shoot off the
  bridge", "monsters seem to just drop down into the gorge", "no bullet holes outside of the animals and monsters",
  "Danny Pruitt sinks into the platform, no one really follows you"). *Rails* are on their own layer now
  (`GameData.L_RAIL`): they stop people, animals and monsters, while shots, throws and looks go through; the trestle's solid
  side boards became open rails. *The rim fence* runs right up to both bridges, and between the railway and the edge where
  the track runs along it (each was a gap 6 m or more wide). *Monsters know the gorge* (scripts/game/gorge.gd,
  `Creature._past_gorge`): they come over the footbridge, the mended trestle or round the south end, wait on the rim
  above someone who's down in it, never spawn in it, and climb out if they land there. Only the Grafton Monster lives down
  there, in the creek. *Bullet holes* (gun_fx.gd) in wood, dirt, stone and metal, on every computer, 70 at most. *The
  station's fire* moved into the open past the platform's end: it stood half in the platform, and so did everyone round
  it. *Walking with you* (scripts/game/escort.gd): Danny, Wade, Hank, the hikers, Jo and the Hatchers walk in your own
  footsteps, run when you run, come through doors after you, and go the last bit home by themselves; if you go somewhere
  else for 2.5 minutes they make their own way while you're not looking. Each computer moves its own copy. E picks them
  last. Checked by `--pt-rim`.
  **v0.21.1:** in some valleys (the user's own, seed 63492) the footbridge starts right at the edge of town, and the rule
  that keeps monsters out of town turned every one of them back there. One that is after somebody outside town may now pass
  along the rim and over the footbridge (`Creature._passing_town`); whoever stands in town is as safe as before. `--pt-rim=gorge`
  also checks that, and that traps set on the footbridge catch what comes over it.
- **The whole map, checked** (scripts/dev/pt_map.gd, v0.16.3; the user, 2026-12-25: "no places people get stuck ...
  buildings that are like not at the right level of the floor"). `--playthrough --pt-map --seed=N` (Cinder Gap: add
  `--part2 --chapter=16`; Godot's `--fixed-fps 60` before `--` makes it quicker): every building's floor against the
  ground under all of it, everyone's feet on the floor, and a map, metre by metre, of where you can walk, jump or fall
  to; anywhere you couldn't walk back from is tried with the real player. `--pt-map-look=PLACE` draws the ground there.
  It found the wool fence at the bottom of a 13 m pit, earth through the floors of the station house, store and school,
  and junk piles on the gorge's wall, each only on some valleys. **Rule:** a small level spot planned after a bigger one
  takes its height from `terrain.height()` (the ground by now), never `raw_height()`.
- **Every door and way in is walked for real (v0.15.1).** The robot used to jump from place to place, so a door
  1.75 m up a slope never showed. `--pt-doors` walks up to every building, presses E at "Open the door", walks
  in and out, and in Cinder Gap walks to every cave entrance and exit, the gorge path and the footbridge; run it
  on many seeds (`--seed=`), since each campaign's valley is different. `--pt-gorge` falls into the gorge all
  along both rims and climbs out, and walks out of every sinkhole. Rules that came out of it: in Cinder Gap
  every building gets its own level plot, added last, whose slope reaches only 10 m (`Terrain.add_pad`'s
  `reach`), and small places (wool fence, map pieces, sinkholes) reach only 8-12 m, so no place tilts another's
  level ground; the mine stays within a 35-degree slope of the company town; boulders and slag heaps keep off
  every keep-clear area; the footbridge sags only over the gorge; looking at a door beats talking to someone
  standing by it; a story point inside a building works only from inside. A fall into the gorge is softened
  (10/25/40 hp by difficulty, never knocked down) and E climbs out to a clear spot on the rim.
- "Monsters do enter houses… but stalk them" was read as **monsters don't enter houses** and harass them
  from outside instead.
- **The wendigo keeps its antlers** (a deliberate choice). Antlers are a modern pop-culture design, first
  drawn in 1944; the Algonquian windigo is gaunt, ash-grey and starving, with a heart of ice that fire
  destroys. Its lore in this game leans into hunger, greed and the mine, which is the respectful framing
  Indigenous writers describe and fits a coal town. See the cultural sensitivity section of CRYPTIDS.md:
  avoid sacred specifics, skinwalkers and Cherokee figures like the Raven Mocker, and don't base hostile
  monsters on the Cherokee Yunwi Tsunsdi.
- Visuals in Milestone 1 are built from simple shapes generated in code. A realistic look needs real
  art assets (Milestone 3).
