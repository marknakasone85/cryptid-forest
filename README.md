# Survive Cryptid Forest

A first-person, co-op survival horror game set in the Appalachian mountains, played over the local
network. Built with **Godot 4.7** (free, open source) for Mac, with downloads for Windows and Linux too.

See [DESIGN.md](DESIGN.md) for the full vision and the milestone roadmap.

![A molotov sets a Wendigo alight on a hillside at night](docs/screenshots/molotov-on-the-wendigo.jpg)

<table>
  <tr>
    <td><img src="docs/screenshots/mothman-lightning.jpg" alt="The Mothman's red eyes in a lightning storm at the hikers' camp"></td>
    <td><img src="docs/screenshots/bigfoot-at-the-cabin.jpg" alt="Bigfoot in the flashlight beam beside a log cabin"></td>
  </tr>
  <tr>
    <td align="center"><sub>The Mothman, in a thunderstorm</sub></td>
    <td align="center"><sub>Bigfoot, outside your cabin</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/wendigo-at-dusk.jpg" alt="A Wendigo steps out of the trees at dusk"></td>
    <td><img src="docs/screenshots/bear-at-dusk.jpg" alt="A black bear on a hilltop under a red sky"></td>
  </tr>
  <tr>
    <td align="center"><sub>A Wendigo at dusk, rifle up</sub></td>
    <td align="center"><sub>Not every monster is a cryptid</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/death-scene-bigfoot.jpg" alt="Bigfoot lifts a hunter off the ground"></td>
    <td><img src="docs/screenshots/death-scene-wendigo.jpg" alt="A Wendigo grabs a hunter by a cabin at night"></td>
  </tr>
  <tr>
    <td align="center"><sub>When something catches you, you see how it ends</sub></td>
    <td align="center"><sub>The Wendigo's turn</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/night-vision.jpg" alt="Night-vision goggles show a Wendigo in the trees"></td>
    <td><img src="docs/screenshots/deer-hunting.jpg" alt="The game screen: hunting deer with the bolt-action rifle"></td>
  </tr>
  <tr>
    <td align="center"><sub>Night-vision goggles: what's out there at 1 a.m.</sub></td>
    <td align="center"><sub>Hunting for food by day</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/thermal.jpg" alt="The scope helmet's thermal view: animals and monsters glow orange in the cold blue woods"></td>
    <td><img src="docs/screenshots/scope-helmet.jpg" alt="Three hunters wearing the four-eye scope helmet, each with two orange scopes and two green ones"></td>
  </tr>
  <tr>
    <td align="center"><sub>Thermal: whatever is warm glows, and some things aren't warm</sub></td>
    <td align="center"><sub>The scope helmet, army surplus from Hank's</sub></td>
  </tr>
</table>

**Part 2:** Cinder Gap, the Deep Line and the monsters under the mountain.

<table>
  <tr>
    <td><img src="docs/screenshots/sheepsquatch.jpg" alt="The Sheepsquatch caught in the flashlight in Cinder Gap"></td>
    <td><img src="docs/screenshots/cinder-gap-burning-streets.jpg" alt="Glowing cracks and smoke in the streets of Cinder Gap"></td>
  </tr>
  <tr>
    <td align="center"><sub>The Sheepsquatch, by the Gap School</sub></td>
    <td align="center"><sub>Cinder Gap, where the coal still burns under the streets</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/cinder-gap-trestle.jpg" alt="The old railway trestle into Cinder Gap in the haze"></td>
    <td><img src="docs/screenshots/deep-line-searchlight.jpg" alt="The searchlight on the walls of the Deep Line"></td>
  </tr>
  <tr>
    <td align="center"><sub>The old trestle into Cinder Gap</sub></td>
    <td align="center"><sub>The Deep Line, by searchlight</sub></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/mothman-on-the-fire-tower.jpg" alt="Mothman's red eyes on the roof of the fire watch tower at dusk"></td>
    <td><img src="docs/screenshots/cinder-gap-school.jpg" alt="Junie and Danny outside the red school in Cinder Gap"></td>
  </tr>
  <tr>
    <td align="center"><sub>Ramshorn Woods: somebody's on the fire tower</sub></td>
    <td align="center"><sub>Once the Snallygaster is dead, the people come home</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td><img src="docs/screenshots/sheriff-on-her-porch.jpg" alt="Sheriff Ada Calloway on her porch, in a ranger hat with a gold star"></td>
    <td><img src="docs/screenshots/hank-at-his-counter.jpg" alt="Hank Pruitt in red plaid behind the counter of his gun shop"></td>
  </tr>
  <tr>
    <td align="center"><sub>Everyone in town has their own face, and looks up when you walk in</sub></td>
    <td align="center"><sub>Hank sells you the rifle. And the advice</sub></td>
  </tr>
</table>

## Play

There are two games from this one project: **Survive Cryptid Forest** (Hollow Creek) and **Part 2** (the
sequel, starting with the Deep Line). They have their own names, icons, saves and network games.

Part 2: weeks after the escape, Earl brings Number 9 back with a search party to find Wade. Thirteen
chapters across two valleys: the Deep Line under Hollow Creek's mountain (the cage lift, the phone call, the
dynamite), the ride down the Deep Line, and **Cinder Gap**, a dead coal town over the mountain with a gorge, an
old trestle, Opal Fenwick's Cavern Tours lodge and a big cave underneath (the tour lights, the Pit, a boat on the
river under the hill, the burning coal workings and the knockers' hall). New monsters (the Sheepsquatch, the
Rawhead, the Snallygaster), new gear (crossbow, lever-action, miner's pick, glow sticks, gas mask, searchlight,
rail spikes), and a secret: Danny. Over the gorge lie **Ramshorn Woods**, a hunting ground with a fire watch tower,
deer stands and a hunting cabin, where Sheepsquatch are common and Mothman hunts at night; a trail leads from there
down to the creek. Bring down the Snallygaster and the town's people come home. The chapters are in [DESIGN.md](DESIGN.md); the story events live in
`scripts/game/saga.gd`, Cinder Gap in `scripts/game/cinder.gd` and `cinder_more.gd`, the hunting in `hunt.gd`, the cave layouts in `scripts/data/caves.gd`.
Robot: `--part2 --chapter=13 --playthrough --pt-cf2` plays the whole story from "All Aboard" to the end.

**Easiest:** download the game for your computer from the
[Releases page](https://github.com/marknakasone85/cryptid-forest/releases) and follow [INSTALL.md](INSTALL.md). No Godot
needed. For Mac it's `SurviveCryptidForest-Part1-mac.zip` (and `SurviveCryptidForest-Part2-mac.zip` for the sequel); for Windows and Linux the
names end in `-windows.zip` and `-linux.zip`. The game is made and tested on Macs: the
Windows and Linux versions haven't been tried on a real PC yet, or in a game together with a Mac.

**From this folder:**

- **Double-click `Play Cryptid Forest.command`** (first time: right-click > Open, because macOS asks
  about scripts downloaded or created on this Mac), or
- run `godot --path .` in this folder, or
- open the folder in the Godot editor (Import > select `project.godot`) and press Play (F5).

Godot is installed with Homebrew (`brew install --cask godot`).

### Playing on your own

Click the big **Play** button. In **Your camp**, pick **Easy**, **Normal** or **Hard** and click **Play**.
"Loading Hollow Creek..." shows while the woods are built (the first time on a computer can take a minute).
Your story is saved on this computer, all by itself (every 20 seconds, when you pause and when you quit), and **Play**
carries on right where you stood. On an older Mac, if the
game runs slowly it switches to simpler graphics by itself (Settings on the home screen changes it back).

### Monsters & dangerous animals

![The monster page: Bigfoot in the woods, what it is, how it gets you and how to beat it](docs/screenshots/monster-guide.jpg)

A button on the home screen: every monster and dangerous animal, alive in the woods, with what it is, how it gets you
(press **Watch**), how to beat it, and the legend behind it or what to do if you meet a real one. Nothing there touches
your save.

### Blood and gore: on or off

The switch is on the first screen, top right (and in the **Esc** menu while you play). Off for the little ones: no
blood, no wounds and no kill scenes, also on the monster page. If something gets you, you're simply back in town a moment
later. Each computer has its own switch: with yours off you don't see a friend's kill scene either.
With it on, an animal or monster is skinned and cut up piece by piece while the **E** bar fills (it takes no longer).

### Playing together on the same Wi-Fi

1. One person clicks **Host a game for friends**. Their lobby shows the address others can use.
2. Everyone else waits a moment for the game to appear under **Games on your network** and clicks
   **Join**, or types the host's address and clicks **Join**.
3. The host picks a **difficulty** and clicks **Start**. Up to 8 players. People can also join a night that's
   already running.
4. The first time you host, macOS may ask whether Godot can accept incoming network connections:
   click **Allow**.

The host's computer keeps the shared world (day counter, story, signal fires, where everyone stood, bodies still to skin)
and saves it. Each computer has its own saves: a story started on one isn't on the other.
Each player's character (level, skills, money, gear, inventory) is saved on their own computer.

## Controls

| Key | Action |
|---|---|
| W A S D | Move |
| Mouse | Look |
| Shift | Sprint (uses stamina) |
| C | Crouch (quieter, harder to spot; crouch in thick brush to hide) |
| Space | Jump |
| Left mouse | Fire / swing (hold longer to shoot the bow harder) |
| Right click (two-finger click on a trackpad) or Q | Aim: click once to zoom in (the rifle: its 4x scope), then shoot with a normal click; click again to zoom out. Mouse players can choose "Hold right click to aim" in Settings |
| R | Reload |
| 1-8, mouse wheel | Weapons. Each one always has the same number, shown under its picture at the top right: 1 knife, 2 hatchet, 3 spear, 4 torch, 5 revolver, 6 shotgun, 7 rifle, 8 bow. The wheel goes through the ones you own |
| F | Flashlight (swaps in a fresh battery when it's dead) |
| N | Night-vision goggles, if you bought them ($200 at Hank's): a green view that sees in the dark, no light needed |
| N, N, N, N | The four-eye scope helmet, if you bought it ($1000, army surplus at Hank's), one step a press: helmet on (10% less damage), night vision, thermal (what's warm glows, by day too), all off |
| E | Interact: talk, open doors, search, skin a kill, sleep in a bed or by a lit signal fire, climb the water tower's ladder, drink from the creek, revive a friend, load the train. Tap it once: the bar fills by itself while you stay close |
| G | Throw a road flare (fire: monsters keep away) |
| V | Throw a molotov (sets monsters and dry brush alight) |
| T | Throw a rock (a noise that draws monsters away from you) |
| H | Quick heal (bandage or first-aid kit) |
| X | Draw a glowing chalk arrow on the ground the way you're looking (in the Deep Line; take chalk from its lamp room) |
| Y | Set a steel trap on the ground in front of you (Hank sells them, or make one from 2 scrap metal); look at it and tap E to pick it up |
| 0, and 4 / 7 / 8 again | Part 2's new gear: 0 the miner's pick; press 4 again for the searchlight, 7 again for the lever-action, 8 again for the crossbow (once more goes back) |
| B | Part 2: throw a glow stick (green light, no fire, safe in gas) |
| Z | Part 2: throw a cold-iron rail spike (the dancing lights can't cross it); crouch + Z pushes it in at your feet |
| Tab / I | Pack: inventory, gear, skills. Tabs along the top for the Map and the Weapon guide |
| M | Map: the whole valley, where you are, your friends, NEXT, signal fires, and bodies still to skin |
| Esc | Menu |

## Difficulty

| | Easy | Normal | Hard |
|---|---|---|---|
| Hunger and thirst | off | off | **on** |
| Monster damage / health | 60% / 75% | 100% | 135% / 130% |
| Time to revive a downed friend | 90 s | 45 s | 30 s |
| Starting gun from the Sheriff | revolver + 2 molotovs | revolver | none |
| Money lost if you black out | none | 20% | 35% |

Easy is also extra forgiving: signal fires need no lamp oil, Silas doesn't need a deer hide, you can sleep
from noon, searching is quicker, and monsters spot you later and flee your flashlight faster. Playing alone,
if you go down you wake up back in town after 10 seconds.

The host picks it in the lobby. It's saved with the campaign and can be changed between sessions.

## The story

Eleven short chapters. Find the missing hikers' journal, learn from Old Silas, light the signal fires,
rescue the crashed helicopter pilot, find the old Big Laurel train station, make friends with the
knockers in the mine, hold Pike Hollow farmhouse against the little grey men, fix and fuel Old Number 9,
and ride the last train out while the monsters chase it to the tunnel. Each chapter rescues someone.

## Never lost

- **NEXT:** (top left) always says what to do in plain words, with the distance.
- A **yellow column of light** marks where to go: the person to talk to, the next signal fire, the nearest
  deer when Silas wants a hide, Mae's shop when you need lamp oil, the nearest woodpile or coal heap when
  the train needs fuel, or the nearest cabin bed at night. The yellow diamond on the compass points there too.
- **Every creature shows its name, a danger level and a health bar** when you can see it up close.
  Green: easy for your level. Yellow: a fair fight. Red: run, or use fire.
- **No waiting around:** in a cabin, walk to the bed and press **E**. In the daytime pick **Wait until
  dark** (the monsters come out at night); in the evening (Easy: from noon) pick **Sleep until morning**
  to skip the night and heal up. After waiting for the dark you can sleep from 10 at night. You can also rest by any
  signal fire you've lit. With friends, everyone has to be indoors or by a lit fire first.
- Just walking up to someone and pressing **E** completes "talk to" goals; click anywhere or press Space to
  read on.
- **The Map** (press **M**) shows the whole valley: you, your friends, the NEXT goal, the signal fires and
  every place in the story.
- **Nothing you hunt goes to waste:** a body you haven't skinned waits for you with a golden arrow over it
  saying what it's worth at Mae's (and a gold dot on the map), even if you go away for a while.
- **Which weapon for what?** Tab > **Weapon guide** shows each weapon's damage, range, speed and noise, and
  how many hits stop each creature today. Hank's shop says what each gun is best for.
- **The water tower** by the station has a ladder: press **E** at the bottom and hold **W** to climb to the
  deck, a safe lookout for sniping.
- **Wounded animals bleed:** follow the blood trail to find where they ran. (Blood can be turned off in the
  Esc menu.)
- **The Hollow Witch:** a white deer that doesn't run away, stares at you with a woman's eyes and stands up
  on her back legs. At night she's an old woman in a shawl who follows you through the trees. Ordinary
  bullets, arrows, blades and fire go right through her. Only **silver** hurts her: Hank sells a **Silver
  Derringer** (key **9**) and silver bullets, or melt a silver dollar (found in scrap heaps and crates) at a
  workbench. Her white hide is worth more at Mae's than anything else.
- **Side quest: who is the witch?** Hurt the Hollow Witch with silver and remember where you hit her. The
  next morning, someone in Hollow Creek is wearing a bandage in the same spot. Talk to her, follow the
  **purple light** (the side quest's own light, next to the story's yellow one) up the old trail past
  Silas's place to her cabin in the hollow, and take what hangs on her wall. Then run to Old Silas.
- **Stormy nights:** every few days a storm rolls in at night: rain, thunder and lightning. Get inside and
  listen to it drum on the roof. Grass fires don't spread far in the rain.
- **The Grafton Monster:** a tall, white, headless thing walks the river at night. It can't see you, not even
  with your flashlight, but it hears you: running, shooting, splashing through the water. Crouch (C) and creep
  past it, or throw a rock (T) the other way.
- **The Hidebehind:** at night, something tall and thin creeps up behind you. It can only move while nobody is
  looking at it. Hear a twig snap behind you? Turn round! With friends, watch each other's backs.
- **The Tailypo:** a shy, dark critter with huge yellow eyes and a long bushy tail, out at night. Nothing
  hurts it: a shot only takes its tail off. Pick the tail up and it will come for it every night,
  scratching at your door and crying for its tail. Let it come close and press **E** to give it back.
- **Other new animals:** a coyote now and then (always alone; it runs as soon as it's hurt) and, at night,
  the chupacabra: hairless, spiny and red-eyed, and it charges anyone who comes near.
- **Stuck?** Press **Esc** and click **I'm stuck!** It moves you a few steps to open ground you can walk
  from. Indoors it keeps you inside. Only if there's nowhere open nearby does it take you back to where you
  were walking, or to town. Nothing is lost.

## Chapter select

In **Camp**, the host can click **Chapters** to replay any chapter already reached. Replays never change
the main campaign.

## How to survive

- **Hunger and thirst** (Hard only) drain over time. Hunt deer and squirrels, skin them with E, cook the meat at a
  workbench stove, and drink from the creek (E at the water's edge).
- **Money**: the Sheriff pays a **reward** to everyone for every monster stopped (half as much again on
  Easy) and $40 for every chapter finished. Skin what you kill (E) and sell the furs, hides and monster
  parts to Mae: her **Sell them all** button does it in one click. Buy guns, ammo and armor from Hank, and
  a hatchet or a bow from Mae. A price you can't pay yet says how much more you need. Ask Hank or Mae
  "How do I get money?" any time.
- **Several at once:** in the shops and at the workbench, **-** and **+** set how many (hold them to go fast) and **Max**
  picks the most you can pay for or make. Then one click on Buy, Sell or Craft does it all.
- **Workbenches** in cabins craft torches, spears, a bow, arrows, bandages, flares and silver bullets, and cook meat.
- **Arrows come back:** the arrows that hit a creature stay in it. Skin the body (hold E) and you pull them back out, though now and then one snaps. Arrows that miss are lost.
- **Aim for the head.** A bullet, shotgun pellet or arrow in the head does triple damage: a gold X and
  "HEAD SHOT!" show it, in the rifle scope too. Two rifle head shots stop a wendigo or Bigfoot on Easy.
- **Fire is your best weapon, and it doesn't take sides.** Craft molotovs (lamp oil + cloth) and throw
  them with V, or press E with a torch to set a thicket alight. Burning monsters run screaming (the
  wendigo's heart of ice makes fire hurt it twice as much). Dry brush spreads the flames, which keeps
  monsters back but burns you too. Jump in the creek to put yourself out.
- **At night the trees may call to you**, out loud, sometimes in a friend's voice. It isn't them.
- **Everyone in the story speaks.** The words are always on the screen too. To switch the voices off: Settings (or Esc), then
  untick Voices. Listen in the woods: every animal and monster has its own sound, so you can hear what's coming.
- **Monsters fear light and fire.** Hold your flashlight beam on their face, carry a torch, throw a
  flare, or stay near the town's lights and lit signal fires.
- **Fool the big ones.** They hunt by sight, sound and scent. Turn your light off, crouch, hide in the
  rhododendron thickets, throw a rock, or wade through the river to break your scent trail.
- **Buildings and the town are safe.** Monsters never come inside, but they'll press their faces to the
  glass, scratch at the door and pound on the roof. At night they gather at the edge of town: step out
  to hunt them for the Sheriff's reward.
- If you go down, a friend can revive you. If not, you'll wake up back in town, a little poorer.

## Project layout

```
autoload/       always-loaded systems: settings, player profile, sounds, voices, music, LAN networking
art/            woods, people and monsters, and the recordings (sounds.bin, voices.bin: made by tools/)
scenes/         menu.tscn (main menu & lobby) and game.tscn (the world)
scripts/data/   game_data.gd (all numbers: weapons, items, prices, creatures...), story.gd (dialogue)
scripts/game/   world building, terrain, buildings, player, creatures, HUD, models
scripts/menu/   main menu, lobby, character and settings screens
scripts/dev/    test helpers
```

Most balancing happens in `scripts/data/game_data.gd`, and all dialogue and chapters live in
`scripts/data/story.gd`. The guns, people and monsters are built by code (`gun_models.gd`, `people.gd`,
`beasts.gd` in `scripts/game/`), and every sound and model is looked up by name so it can be swapped.

## Testing flags

Put these after `--`, e.g. `godot --path . -- --solo --hour=22 --spawn=wendigo`:

`--solo` (press Play and start), `--menu-camp` (press Play and stay in the camp, for screenshots), `--host`, `--join=IP`, `--autostart=N`, `--name=X`, `--profile=X` (separate
save), `--hour=H`, `--hour-seconds=S` (faster clock), `--chapter=N`, `--teleport=cabin_0|hiker_camp|silas|beacon_0|wreck|station|mine|farm|tunnel`,
`--spawn=wendigo,bear,...`, `--showcase` (every creature lined up), `--flashlight`, `--rich`,
`--difficulty=easy|normal|hard`, `--playthrough` (a robot plays the whole campaign and every feature with real key presses, prints PASS/FAIL; add `--follow` on a second computer's robot to have it tag along), `--search-test` (taps E once at each kind of search spot), `--port=N` (test beside a game that's already hosting), `--probe` (prints game state), `--screenshot=path.png --shot-delay=S` (with `--no-hud`: no words on screen; `--weapon=shotgun`: this in your hands; `--lit`: every lamp underground already on; the README's pictures in `docs/screenshots/`, which has a `.gdignore` so they aren't packed into the apps), `--open-panel=shop:gun_store|shop:trading_post|rest` (opens a menu after 4 s, for screenshots), `--goggles` (start with night-vision goggles on), `--face=<place>` (start looking at a place, for screenshots), `--pt-features` (with `--playthrough`: skip the story, only check the features and the shooting range), `--pt-trap` (only the steel trap checks), `--pt-map` (the whole valley: level buildings, nowhere you get stuck, everything reachable; try many `--seed=N`), `--no-blood` (start with Blood and gore off), `--pt-ride` (with `--chapter=9`, or `--part2 --chapter=13` or `22`: the train ride, its stops and who comes after it; `--pt-ride=mine` with `--part2 --chapter=12` or `20`: the Blackdamp gang), `--pt-rim` (bullet holes, people who walk with you and, with `--part2 --chapter=19`, the gorge: shots off the bridges, monsters that keep out of it; `--pt-rim=look`, `=walk` or `=gorge` only that part), `--pt-butcher` and `--pt-butcher-lan` (skinning, and gun smoke that clears), `--butcher=deer,smoke-rifle --butcher-sheet=FILE` (pictures of both), `--pt-monsters` (how they move, stalk and go quiet), `--pt-cf2-monsters=eye` (with `--part2`: ten shots at the downed Snallygaster's eye), `--pt-guns` (hands, moving parts, sights and spent cases on every weapon), `--pt-death` (every monster's way of finishing you off; `=a` or `=b` for half of them), `--pt-death-lan` (with `--host --autostart=2`, and `--join=IP --follow` on the second computer: death scenes with a friend), `--death=bear --death-sheet=file.png` (pictures of one death scene; `--death-friend`: with a friend still up), `--show=bear` (the home screen's monster page, open at that one; with `--pt-show` the robot tries all of it, `--pt-show=pages` or `=keys` half of it each, `--show-shots=/folder` saves a picture of every page), `--meet=hank` (walk right up to someone; `--meet-dist=1.5`, `--meet-talk` opens the conversation), `--monkey=SEED` (with `--profile=t_x`: mashes random keys and buttons for `--monkey-secs=45`, looking for crashes; use it on the finished apps), `--death-reel` (a show of every monster's kill, one after the other; right arrow: next, left arrow: again; `=bear,bigfoot`: just these), `--fire-at=S`, `--reload-at=S`, `--aim-at=S` (the weapon in your hands does that after S seconds, for screenshots), `--bench=SECS` (turns on the spot and prints how fast the game draws; `--uncapped`: past the screen's own speed), `--gfx-scale=0.75` (holds one drawing size), `--slow-load=SECS` (pretends to be a very slow computer while loading), `--slow-start=SECS` (and stalls once more just after), `--trap-demo` (an open and a sprung trap at your feet, for screenshots), `--pt-walk` (only walk over the footbridge, into the station house and up the trail to Granny Nell's cabin), `--pt-snipe=N` (only the head-shot sniping checks, N times over), `--showcase=bigfoot,deer --showcase-dist=4` (just these, this close; `--showcase-turn=90` side on, `--showcase-gap=M`, `--showcase-pose=7` the white doe standing up) with `--wound-test` (shots into every creature, for wound screenshots), `--gfx-tonemap=filmic|agx --gfx-exposure=X --gfx-sdfgi=0|1 --gfx-ssil=0|1` (compare looks), `--grass` (grass in headless runs), `--storm` (a thunderstorm now; `--strike-at=S` times the first lightning), `--witch-wound=arm_l` (Granny Nell already bandaged there), `--pt-stuck` (drop the player on every spot round the parked train and check they can walk away; `--stuck-ahead=M --stuck-behind=M --stuck-wide=M --stuck-step=M` set the area, and Godot's `--fixed-fps 30` before `--` makes it run faster than real time), `--exact` (with `--teleport`: right on the spot), `--census` (the player stands still and can't be hurt; prints how many monsters spawned, came within 45 m and within 12 m each game hour, then quits at `--census-until=H`, default 23), `--day=N`, `--exit-after=S`, `--seed=N`, `--pt-deep` (with `--playthrough`: only the Deep Line: the lift, the lamp room, chalk, the gas, the Beast, the iron rails, the fake train light, real walks through it; with `--part2` it also plays Part 2's first two chapters, the phone and the dynamite; `--pt-trace` prints each walk), `--start-at=deep` (start by the Deep Line's cage lift), `--part2` (run as Part 2: its own new campaign, menus, goals and network games; its own save folder only in the built app). `tools/build_mac.sh` builds both apps. Deep Line places for `--teleport`/`--face`: `deep_top`, `deep_top_view`, `deep_top_cage`, `deep_lamp`, `deep_cage`, `deep_junction`, `deep_gas`, `deep_cavern`, `deep_lunch`, `deep_cap`, `deep_gate`, `deep_phone`, `deep_rockfall`. `--cave=cinder` (a test: Hollow Creek's cage lift goes down to the cave under Cinder Gap instead of the Deep Line; its sinkhole and mine-shaft ways up come out in front of the big tunnel) with `--pt-cave` (with `--playthrough`: the robot walks the cave: the generator and the tour lights, the big stairs, the squeeze, the rope bridge over the Pit, the ladder, the boat ride, the burning workings, the knockers' hall, a Beast hunting across levels, frame times; `--follow` on a second computer checks the lights, the bridge and the boat there too). (Start `--pt-cave` with `--start-at=deep`.) Cave places for `--teleport`/`--face`: `cave_entry`, `cave_stairs`, `cave_ballroom`, `cave_longhall`, `cave_squeeze`, `cave_pit_e`, `cave_pit_w`, `cave_shaft`, `cave_landing`, `cave_overlook`, `cave_beach`, `cave_danny`, `cave_workings`, `cave_seam`, `cave_gas`, `cave_breakthrough`, `cave_hall`.

## License

[MIT](LICENSE): free to play, share and modify. Made as a family project.

The people are shaped and dressed from [MakeHuman](https://static.makehumancommunity.org/)'s free human, clothes and hair
(CC0), with our own faces, colours and movement. Thank you!

## Licences

The games are free and open source: [MIT licence](LICENSE). They're made with [Godot Engine](https://godotengine.org)
(MIT licence), and the people are made from the MakeHuman project's free CC0 data. Many sounds are cut from free recordings of
real animals and weather (public domain and CC0), and the voices are made by a computer with Kokoro: [CREDITS.md](CREDITS.md)
thanks everyone. Everything else (the monsters, woods, music and guns) is our own, made by the scripts in this project. The licences of Godot and all the parts inside it are in
[THIRD_PARTY_LICENSES.txt](THIRD_PARTY_LICENSES.txt), and come with every download.
