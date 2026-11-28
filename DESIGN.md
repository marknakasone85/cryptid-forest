# Cryptid Forest — Design Document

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
  the lit town.
- **Cabins and dwellings:** monsters **won't come inside**, but they stalk them: faces at the windows,
  scratching at the door, thumping on the roof.
- **Rivers:** drink, refill a canteen, and break your scent trail so stalkers lose you.

## Creatures

| Type | Examples | Behaviour |
|---|---|---|
| Prey | squirrel, deer | Flee. Hunt them for meat and fur. |
| Predators | bobcat, black bear | Attack if you get close. Bears are very strong. |
| Small monsters | dwarfs, fairies (later: chupacabra) | Attack in groups or swarms. |
| Large cryptids | wendigo, bigfoot (later: grey aliens, mothman, more) | Hunt you across the map with sight, hearing and scent. |

- **Everything fears fire and light.** Shine a flashlight in their eyes, wave a torch, light a flare.
- **Deceive the big ones:** they hunt by sight, sound and scent. Go dark (flashlight off), crouch, hide
  in bushes, break line of sight, throw a rock to make a noise somewhere else, or cross a river to break
  your scent trail. You can also outrun them, if your stamina lasts.

## Economy, gear and crafting

- **Money** from selling **fur, meat and trophies** at the trading post or to traders.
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

- **Structure:** stages that each last about a **week of in-game days**. Each stage is a new region,
  with story chapters handed out through dialogue.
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
twig snaps from unseen stalkers. Plus a Mac app build (`tools/build_mac.sh`).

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

### Milestone 2 — "Deeper Woods"
More regions (high ridges, mines, hollows), stages 2–3 (weeks), wandering traders, traps, campfire
cooking, sickness from untreated water, rain and storms. New creatures, in the researched priority
order from [CRYPTIDS.md](CRYPTIDS.md):
1. **Grey alien siege night** (inspired by the 1955 Kelly–Hopkinsville farmhouse siege): small glowing-eyed
   greys besiege a cabin and keep coming back through gunfire.
2. **Mothman**: red eyeshine that only flares in your light; dread rises the longer you look. Later it
   paces the train in the finale.
3. **Tailypo**: scratches at cabin walls every night, chanting for its severed tail.
4. **Tommyknocker rework of the dwarfs**: they knock before a cave-in, steal unwatched tools and break lamps,
   and you can leave them a crust of bread as an offering.
5. **Flatwoods mist event**: a choking mist hazard with one tall boss.
6. **Grafton Monster**: a headless river creature that hunts by sound, so the river is no longer a free escape.
7. **Hidebehind**: only ever behind you, so friends must watch each other's backs.
8. **Mangy chupacabra** (a canine rig that feeds the sickness system), 9. **Snallygaster** (screeches like a
   locomotive whistle), 10. **Beast of Bladenboro** (a bobcat reskin).

### Milestone 3 — "Realism pass"
Replace placeholder shapes with real 3D models, textures and animations (free CC0 asset libraries or
commissioned art), recorded sound effects and music, realistic weapon models and animations, and
quality presets tuned for M-series MacBooks.

### Milestone 4 — "The Station"
Discovery of the abandoned station, the repair quest (wood, coal, tools, parts), fueling the train.

### Milestone 5 — "Last Train Out"
The moving-train finale with cryptids boarding and attacking, the arrival in the city, the ending.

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
