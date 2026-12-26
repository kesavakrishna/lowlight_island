# Sound pass (December 2026)

The owner's decisions (5 December 2026):

* **CC0 only.** The game goes to GitHub and maybe Steam, so no Sonniss, CC-BY or Pixabay sounds.
  * One exception, approved by the owner: the menu music (Freesound 882819, CC BY 4.0). It is credited on the main menu and in CREDITS.md.
  * `freesound.mjs get --allow-by <id>` fetches such a file only on purpose.
* Sources: Freesound (CC0 filter), Kenney, OpenGameArt CC0, or the owner's own recordings.
* **Your sounds matter for stealth.** Creatures hear loud movement.
* The first step covers footsteps, movement and ambience together.

## What is in

| Part | Where | What it does |
|---|---|---|
| Sound system | `world/sound.gd` (set up in `island._ready`, `step()` from `step_world`) | buses, the player's sounds, ambience, noise |
| Buses | `sound.ensure_buses()` | Master ← World ← Effects, Ambience, Creatures; UI and Music → Master. World holds the underwater low-pass and the indoor reverb |
| Volume | `ui/settings.gd` `mix` | sliders for Effects, Ambience, Creatures and Music under the main volume, saved in settings.cfg |
| Music | `world/score.gd`, `audio/music/`, `audio/scares/` | see "Music and scares" below |
| Footsteps | `sound.footstep`, `sound.surface` | one step per stride (by distance). Surfaces: grass, forest floor (plus dry leaves now and then), gravel banks, trail pebbles, mud (wetland), dry sand / wet sand (beach), rock (boulders, cliffs, steep highland), wood (trees, platforms, crossings), shallow splashes, wading. Crouch quiet, sprint loud with cloth rustle; a separate rock-run set |
| Movement | `sound.step` | jump, landing (by fall speed; rock has its own), brushing through bushes and tall grass (`bush_cells` from `bushes`/`cover`), climbing bark, swim strokes and raft paddling, the splash into deep water (`water.splash_pending`), a gasp after a long dive, breathing hard when stamina runs low, the flashlight click |
| Ambience beds | `BEDS`, `ambience_weights()` | forest by day, open land by day, night forest, crickets in the open at night, marsh frogs at night, cicadas at dawn and dusk, wind in the leaves, wind in the open, strong wind up high and in storms, surf and storm surf by the coast, rain on leaves, rain in the open, under water, drips in the mine. Weighted by the land around the player (`regional_cover`, wetland, coast distance, height), `daylight`, `weather_dim` and `indoor` |
| Water | `update_water()` | 3 emitters move to the nearest stretches of river (broad rivers rush, streams babble); 2 sit at the nearest waterfalls. The surf is all around you on the beach; further inland it comes from the nearest shore (`update_shore()`), so in the dark you can tell where the sea is |
| One-shots | `update_spots()` | bird calls in the trees by day, trunks creaking in the wind, thunder after each bolt, a second for every 340 m to where it struck (`thunder_after`) |
| Creatures | `creatures/voices.gd`, `audio/creatures/` | each sound belongs to a movement (`HEARD`: creature, clip, recording, loudness, moment), so the host and every teammate hear the same with nothing sent. Footsteps, breath, growls, wing beats, shrieks, fists on the lighthouse door. The warning ones have captions. The Lowlight's steps and breath are in `story/threats.gd` |
| Silence | `ambience_weights()` | crickets, frogs and cicadas go quiet when something that hunts is within 36 m, and thin out as the island's alert climbs (`lamps.danger_at`) |
| In the house | `story/dressing.gd` `_process` | indoors at night, now and then a knock in the wall or a whisper behind you |
| Doors and lamps | `world/doors.gd`, `world/lamps.gd` | doors left ajar creak, and slam during a hunt; a lamp that dies near you goes out with a soft puff |
| Your friends' steps | `sound.step_of()` | in co-op every teammate is heard walking, from where they are and on whatever they walk on. You can't tell them from anything else out there |
| Your hands | `sound.act()`, `audio/actions/` | taking, planks, hammering, prying, shoving, bandaging, a glow stick, a flare, the great lamp, and the alarm clock you throw. Hammering carries 14 m, a shove 6, planks and prying 4–5: creatures hear it. Teammates hear planks and hammering from where you are (`sound.spot()`) |
| Crows, bats, crabs | `world/wildlife.gd`, `audio/life/` | a flock going up, a caw now and then by day, bats pouring out, the tick of crabs by the water. Made by `make_animals.py`, without a recording of any of them |
| Your heart | `sound.fear` | beats faster the closer something is to noticing you. It replaced the number on the screen |
| Noise | `sound.noise` (metres, decays) | walking about 5 m (more on gravel, leaves, wood, water), crouching 1.5–2.5 m, sprinting 14+, bushes 7–16, landing 6–14, splashes 8–18. The crash-site Hollow (`update_creature`) and patrolling Hollows (`population.update_hollow`) come to look when you're inside it |
| Files | `audio/` | OGG, 25 MB (they were 200 MB of WAV until 24 December 2026). A folder of numbered takes is a set (random order without repeats, slight pitch and level changes) |
| Credits | `audio/CREDITS.md` | every source recording: link, author, licence, download date (written by process.mjs) |

## Music and scares (24 December 2026)

Kesav asked for low music and sudden sounds. There is hardly any music, because silence is worse, and every piece means something, so players learn to read it. `world/score.gd` says when each one plays:

| Piece | When |
|---|---|
| `night` | alone in the dark. It stays one or two minutes, then leaves you with nothing for a while |
| `near` | something is noticing you: a chord that rises and never arrives. It grows with your heartbeat |
| `hunt` | something is after you: drums in seven, which is always one beat too soon |
| `under` | in the mine and the nest |
| `signal` | the great lamp burns and everything is coming |
| `dusk`, `dawn` | once each, as the light goes and comes back |
| scare `seen` | a blow, as something starts to hunt you |
| scare `there` | you turn round, and it is standing there |
| scare `lost` | the chord sinks: it has lost you |
| `snap`, `fall`, `groan` | on a quiet night, something out in the trees. It is nothing, so it never happens with a creature within 45 m: what the insects and the lamps tell you has to stay true |

* One tune holds it together: three long notes (D, F, C sharp) for the lighthouse that flashes three times. It only finds its way home (D, F sharp, A) at dawn.
* `audio/tools/make_music.py` makes all of it from recordings already in the game, so it is CC0 like the rest. Loops are written on a ring, so they have no seam.
* Everything is worked out in each player's own game. In co-op, one of you may hear a branch snap that nobody else heard.
* Check: `world/checks/test-score.gd`.

## Tools (`audio/tools/`, Node, no dependencies)

* `freesound.mjs search "<query>" [count] [filter]`: CC0 search. `get <id> ...` downloads originals to `audio/raw/` (not in git) and logs them in `audio/raw/sources.json`.
  * The credentials stay outside the repo in `D:\Lowlight` (`freesound-key.txt`, `freesound-token.json`).
  * The token renews itself.
* `inspect.mjs <id> [seconds per row] [from] [to]`: loudness over time, for choosing loop regions and spotting bumps.
* `process.mjs [prefix]`: builds the game files from `recipe.json` and writes CREDITS.md. Its operations:
  * `slice` cuts single steps by onset detection;
  * `loop` cross-fades the tail into the head;
  * `cut` takes one piece.
  * Everything is high-passed at 40 Hz and levelled.
* `make_voices.py`: makes the creatures' voices from the recordings already in the game (Python, needs numpy and scipy). Change a recipe there and run it again; nothing in it keeps a beat, so nothing sounds like a machine.
* `make_actions.py`: makes `audio/actions/` in the same way, `make_animals.py` the crows, bats and crabs, and `make_music.py` the music and scares.
* `compress.py`: turns new WAVs into OGG and removes the WAVs. Run it after `process.mjs`, then open the project once.
* To audition: `Sound-Board.cmd` (`audio/sound_board.gd`).
* Check: `world/checks/test-sound.gd` (16 checks).

## Open

* **Mix:** the levels in `BEDS` and the footstep dBs are first guesses; the owner hasn't listened yet. The same goes for the music: it was made by eye (loudness and spectrograms), so listen before you trust it.
