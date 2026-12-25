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
| Buses | `sound.ensure_buses()` | Master ← World ← Effects, Ambience, Creatures; UI → Master. World holds the underwater low-pass and the indoor reverb |
| Volume | `ui/settings.gd` `mix` | sliders for Effects, Ambience and Creatures under the main volume, saved in settings.cfg |
| Footsteps | `sound.footstep`, `sound.surface` | one step per stride (by distance). Surfaces: grass, forest floor (plus dry leaves now and then), gravel banks, trail pebbles, mud (wetland), sand / wet sand (beach), rock (boulders, cliffs, steep highland), wood (trees, platforms, crossings), shallow splashes, wading. Crouch quiet, sprint loud with cloth rustle; a separate rock-run set |
| Movement | `sound.step` | jump, landing (by fall speed; rock has its own), brushing through bushes and tall grass (`bush_cells` from `bushes`/`cover`), climbing bark, swim strokes and raft paddling, the splash into deep water (`water.splash_pending`), a gasp after a long dive, breathing hard when stamina runs low, the flashlight click |
| Ambience beds | `BEDS`, `ambience_weights()` | forest by day, open land by day, night forest, crickets in the open at night, marsh frogs at night, cicadas at dawn and dusk, wind in the leaves, wind in the open, strong wind up high and in storms, surf and storm surf by the coast, rain on leaves, rain in the open, under water, drips in the mine. Weighted by the land around the player (`regional_cover`, wetland, coast distance, height), `daylight`, `weather_dim` and `indoor` |
| Water | `update_water()` | 3 emitters move to the nearest stretches of river (broad rivers rush, streams babble); 2 sit at the nearest waterfalls |
| One-shots | `update_spots()` | bird calls in the trees by day, trunks creaking in the wind, thunder 0.5–4.5 s after each lightning flash |
| Creatures | `creatures/voices.gd`, `audio/creatures/` | each sound belongs to a movement (`HEARD`: creature, clip, recording, loudness, moment), so the host and every teammate hear the same with nothing sent. Footsteps, breath, growls, wing beats, shrieks, fists on the lighthouse door. The warning ones have captions. The Lowlight's steps and breath are in `story/threats.gd` |
| Silence | `ambience_weights()` | crickets, frogs and cicadas go quiet when something that hunts is within 36 m, and thin out as the island's alert climbs (`lamps.danger_at`) |
| In the house | `story/dressing.gd` `_process` | indoors at night, now and then a knock in the wall or a whisper behind you |
| Doors and lamps | `world/doors.gd`, `world/lamps.gd` | doors left ajar creak, and slam during a hunt; a lamp that dies near you goes out with a soft puff |
| Your friends' steps | `sound.step_of()` | in co-op every teammate is heard walking, from where they are and on whatever they walk on. You can't tell them from anything else out there |
| Your hands | `sound.act()`, `audio/actions/` | taking, planks, hammering, prying, shoving, bandaging, a glow stick, a flare, the great lamp, and the alarm clock you throw. Hammering carries 14 m, a shove 6, planks and prying 4–5: creatures hear it. Teammates hear planks and hammering from where you are (`sound.spot()`) |
| Your heart | `sound.fear` | beats faster the closer something is to noticing you. It replaced the number on the screen |
| Noise | `sound.noise` (metres, decays) | walking about 5 m (more on gravel, leaves, wood, water), crouching 1.5–2.5 m, sprinting 14+, bushes 7–16, landing 6–14, splashes 8–18. The crash-site Hollow (`update_creature`) and patrolling Hollows (`population.update_hollow`) come to look when you're inside it |
| Files | `audio/steps/`, `audio/move/`, `audio/amb/` | 16-bit WAV. A folder of numbered takes is a set (random order without repeats, slight pitch and level changes) |
| Credits | `audio/CREDITS.md` | every source recording: link, author, licence, download date (written by process.mjs) |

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
* `make_actions.py`: makes `audio/actions/` in the same way.
* To audition: `Sound-Board.cmd` (`audio/sound_board.gd`).
* Check: `world/checks/test-sound.gd` (16 checks).

## Open

* **Compression.** The WAVs are about 180 MB. OGG would be about 15 MB and use less memory.
  * ffmpeg is downloaded to `D:\Lowlight\tools\ffmpeg.zip`, but running it needs the owner's permission.
  * `sound.stream()` already prefers `.ogg` when it exists.
* **Mix:** the levels in `BEDS` and the footstep dBs are first guesses; the owner hasn't listened yet.
* Not built yet:
  * positional surf;
  * a dry-sand set (it uses wet sand for now);
  * music or stingers.
* **Export:** sounds load with `load_from_file`, so a Steam export must include `audio/*.wav` / `*.ogg` as non-resource files in the export filter.
