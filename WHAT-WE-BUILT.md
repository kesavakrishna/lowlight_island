# Lowlight Island: what we have built

A first-person survival game in Godot 4.5.1. You crash on a randomly generated island and have to escape while creatures hunt you after dark. The game is the **Expedition** ("The Last Signal"), a long story campaign across the whole island. The original six-minute Rescue was removed at the start of the water update ([WATER-PLAN.md](WATER-PLAN.md)).

This file covers everything built so far, how to play it, and what is still missing. The detailed rules are in [STORY.md](STORY.md).

---

## How to play

| To play | Do this |
|---|---|
| The game | Double-click **Play.cmd** |
| Continue a saved Expedition | Press **C** on the title screen |
| Explore by day without a story | Double-click **Forest-Walk.cmd** |

The launchers look for Godot at `engine/Godot.exe`. That file is not on GitHub because it is too big (156 MB, over GitHub's limit). Anyone downloading the game needs [Godot 4.5.1](https://godotengine.org) placed in `engine/`, or the `GODOT_EXE` environment variable set to it.

### Controls

| Key | Action |
|---|---|
| Mouse, WASD, Shift | Look, move, sprint |
| Space | Jump |
| C | Crouch (the key to hiding) |
| F | Flashlight (helps you see, helps them see you) |
| E | Use: pick up, climb, open, fit, reinforce, board |
| Q / V | Climb higher in a tree / build a platform |
| B, T | Place and rotate a lookout screen |
| G | Throw a decoy: an alarm clock that rings where it lands |
| Tab (hold) | Where to go, what you carry, how your crew is doing, and every key |
| **J** | Journal (Expedition) |
| **Z** | Binoculars, hold (Expedition) |
| **1** | Fire a flare (Expedition) |
| **2** | Drop a glow stick (Expedition) |
| **H** | Bandage an injury (Expedition) |
| Esc | Pause and settings (quality, mouse sensitivity, volume), with How to play and Controls |
| In water | WASD swim where you look, Space up, C dive, Shift fast stroke |
| On the raft | E board or step off, W/S paddle where you look, A/D turn |
| F11, F3, R | Full screen, frame-rate display, new island after a run ends |
| M / X / Right mouse | Map / ping / shove |
| Ctrl, 3 / 4 (hold) | Lie flat, peek left / right |
| H / O / F8 | How to play / Controls (with the mouse free) / quick note for the developers |
| F9 | Test cheat: creatures can't see you (debug runs only; not in builds made with Build-Windows.ps1) |

---

## The Expedition: "The Last Signal"

### The story

A storm brings your plane down at night. Far off, a lighthouse flashes three times and goes dark. Three groups were stranded here before you: a 1950s weather-station crew, a 1980s research team, and the lighthouse keeper. Each left something behind. The creatures follow light and noise. To escape, you have to light the signal that brings a ship, knowing it will wake everything on the island.

### How a run goes

1. **The crash.** Survive the first night. A page by the wreck points to the keeper's cabin.
2. **The keeper's cabin.** The journal names the three missing lighthouse parts and where they are hidden.
3. **Three expeditions, in any order:**
   * **Power Core:** in an old mine under a stone tower, guarded by sleeping Hollows. Light or running wakes them.
   * **Lens:** in a flooded lab in the lake. Crouch underwater and pry a locker open. The diving mask from the fisherman's hut lets you hold your breath long enough.
   * **Fuel:** at the weather station on the summit, where Thornbacks patrol. A rope and grapple from the gorge camp opens two cliff shortcuts.
4. **The lighthouse.** Fit the parts and light the lamp. The light wakes the whole island. Shut yourself inside, nail planks across the door, stay quiet, and hold out until the ship docks at dawn.

Days repeat with no time limit. A full day and night lasts about 7 minutes.

### Places

| Place | What's there |
|---|---|
| Plane wreck | Start, first log page |
| Keeper's cabin | The journal. A safe place to hide, and a bunk to rest and save |
| Old mine | Dark tunnel, Hollow nest, the Power Core |
| Fisherman's hut | Diving mask |
| Flooded lab | Underwater locker with the Lens, reached by a plank walkway |
| Gorge camp | Rope and grapple, below the waterfall |
| Weather station | Fuel, binoculars. A shelter from lightning |
| Lighthouse | Fit the parts, light the lamp. A room with a door you can barricade. A jetty where the ship arrives |
| *Shipwreck* (optional) | On an islet, reachable at low tide: flare gun, decoys, the keeper's last page |
| *Sunken plane* (optional) | In a marsh: bandages, a 1962 flight manifest |
| *Abandoned village* (optional) | Planks, glow sticks, a bandage, a notice |
| *Watchtower* (optional) | Climb it and use the binoculars to mark every creature within 300 m |
| *Sinkhole* (optional) | A rope straight down into the mine, right beside the nest |

Every site is placed fresh on each new island.

### Creatures and dangers

| Threat | How it works | How to survive |
|---|---|---|
| **Hollows** | See movement and light from far away | Stay crouched, still and dark |
| **Veilcaps** | Feel footsteps through the ground. Spores make you glow | Walk on boards or through water. Wash spores off in water |
| **Thornbacks** | Guard territories and charge | Keep trees and rocks between you |
| **Hollow nest** (mine) | Wakes to light, running, or walking upright close by | Crouch, light off, move slowly |
| **Mire Stalker** (new) | Hunts anyone wading at night. Never near the fords | Cross at fords, or by day |
| **Canopy Gliders** (new) | Swoop at climbers in jungle trees at night | Crouch at the trunk to hold on |
| **The Lowlight** (new) | A giant drowned man with a light in his ribs, who wakes when the island is roused or the lamp is lit | Hide. A flare stuns it |
| **Island alert** (new) | Rises with light, noise and chases, and higher each day. Sends hunters after you | Keep quiet, use light sparingly |
| **Drowning** | 5 seconds of air without the mask, 45 with it | Get the mask first |
| **Falls** (new) | About 5 m injures, about 12 m kills | Bandage injuries (H) |
| **Storms** (new) | Lightning strikes anyone in the open above 42 m | Get under trees or indoors within 10 s |
| **Flash floods** (new) | The gorge floods 40 s into a storm | Climb out within 8 s |
| **Landslides** (new) | A storm can bury a rope climb for good | Find another way |

**Weather and nights.** Storms, fog, and blood moons (the moon turns red and more creatures hunt). Two tides a day decide when you can wade out to the islets.

### Items

* **Parts:** Power Core, Lens, Fuel (heavy, so no sprinting).
* **Tools:** diving mask, rope and grapple, binoculars, flare gun with flares, glow sticks, bandages, decoys, planks, and a machete that chops planks out of fallen trunks.
* **Pages:** 11 log pages. Found pages are remembered from one game to the next. Finding all 11 in one run unlocks the **hidden ending**: what happened to the keeper.
* **The keeper's skiff:** a second way off. Find its note, bring it the motor head, the petrol and the oars, start it after dark and survive the noise until it floats (STORY.md).

### Saving

The game saves automatically at each dawn, and when you rest at the cabin bunk. Press **C** on the title screen to continue.

---

## What was done, step by step

| Step | Work |
|---|---|
| 1 | Checked the ChatGPT-made project for errors. All scripts load, both scenes run, all tests pass. Kept the 156 MB engine out of GitHub, restored the ignore rules and fixed the README. First push |
| 2 | Wrote the story plan: "The Last Signal" |
| 3 | Stages 1–2: keeper's cabin, lighthouse, mine with the Hollow nest, flooded lab with diving, summit station, rope climbs, journal, looping days. Second push |
| 4 | Stages 3–5: alert meter and lighthouse siege, Mire Stalker, Canopy Gliders, the Lowlight, falls and bandages, flares, storms, floods, landslides, fog, blood moons, tides, five optional sites, saving, lore across runs, the hidden ending. Third push |
| 5 | Water update phase 0 ([WATER-PLAN.md](WATER-PLAN.md)): Forward+ renderer, six-minute Rescue removed, settings menu with quality presets, frame-rate measurement |
| 6 | Water update phases 2 and 3: real sea waves, depth-based water colour, reflections, caustics, glowing plankton, a showcase lagoon and coral reef, rivers with currents, ripples, swimming and diving, floating objects, the raft, deep water as a refuge from land creatures |
| 7 | Horror pass, 23–24 December 2026 ("Horror look" in [V8-ART-PLAN.md](V8-ART-PLAN.md)): grim light, dark misty nights, new models and movements for every creature, furnished places, an island that gets angry during a hunt, an empty screen with paper map and pages, sounds for what your hands do, the cave and lookout above ground, moths that warn you, and a worn survivor for your hands and your teammates |
| 8 | Christmas Eve, 24 December 2026: your own body and shadow (`player/own_body.gd`), music and scares ([SOUND.md](SOUND.md)), sound files a tenth of the size, and four items the story plan still owed: a lantern, smoke pots, bitter herbs and a cable to ride (rules in [STORY.md](STORY.md)). Also small things: the sky lights up behind the forest with the lighthouse's first flashes, the sinkhole has a shaft you can look into, Hollows walk round a trunk instead of through it, and a crew sees the same floating logs |
| 9 | Christmas Day, 25 December 2026 ("Fifth pass" in [V8-ART-PLAN.md](V8-ART-PLAN.md)): the cabin, weather station, hut and flooded lab rebuilt board by board; a dark sea with dead coral, kelp, a wreck, a whale and the drowned; Hollows in the clothes they died in, and four different players; crows that give you away and warn you, bats and crabs |
| 10 | Christmas night, 25 December 2026 ("Sixth pass" in [V8-ART-PLAN.md](V8-ART-PLAN.md)): painted ground, rocks and waterfalls; logs, roots and driftwood lying about; leaves full of holes and rot, and real bark; storms with rain you can see, wind that bends the trees and lightning that strikes somewhere; a proper model for the skiff; and a short scene at the end of every run |

---

## Testing

| Test | Covers | Result |
|---|---|---|
| Original game tests (creatures, smoke, open world, climbing, jungle, stealth, ecosystem…) | The island, climbing, creatures | Pass, except two checks that each failed once on a random island (below) |
| `world/checks/test-expedition.gd` | Stages 1–2 on three islands: sites, walking into each place, every pickup, the underwater locker, ropes, lighting, the ship. Also the nest killing you, and drowning without the mask | 57 of 57 |
| `world/checks/test-gear.gd` | The lantern, smoke pots, bitter herbs and the old cable | 28 of 28 |
| `world/checks/test-wildlife.gd` | Crows, bats and crabs: where they are, what sends them up, and who hears it | 32 of 32 |
| `world/checks/test-expedition-threats.gd` | Stages 3–5: alert, falls, flares, a whole night under siege at the lighthouse (survived), every new creature, lightning, flood, landslide, tides, optional sites, sinkhole, watchtower, save and resume, hidden ending | 32 of 32 |
| `world/checks/test-skiff.gd` | The keeper's skiff: where it and its parts lie, fitting, the motor only after dark, the noise bringing the creatures, floating, drifting off, boarding and its ending, saving | Pass |
| `world/checks/test-machete.gd` | The keeper's machete: where it lies, chopping, saving | Pass |
| `world/checks/test-endings.gd` | Storms (rain, wet ground, lightning) and the last scene of a run, in six places | 26 of 26 |

Run everything with `world/run_checks.ps1`. `world/capture_expedition.gd` saves screenshots of every site, each creature and the weather, for review.

**About the two failures (from the older terrain).** Before world v7, the cave check failed on 3 of 30 fixed islands, because the waterfall's upland shelf lifted the cave floor; that was fixed in the old terrain code, which world v7's generator has since replaced. The jungle crossing check passed on 30 islands then. `world/checks/scan-flaky.gd -- FIRST COUNT` repeats both checks over fixed islands.

---

## Not built yet

* **Co-op and the dev branch's systems are in** (see [CO-OP.md](CO-OP.md)): co-op for 2–4 players in the Expedition, reconnecting, pings, the shove, the map, hints, How to play, Options with key rebinding, run reports, notes, creature memory, Nerve, peeking, mantling and lying flat. What's left there needs people: playtests on separate PCs, and tuning from what they show.
* **Rough edge:** speed hasn't been measured on a GTX 1650. `Measure-Speed.cmd` measures it on any PC, in about five minutes.

---

## Where things are

| File | What it does |
|---|---|
| `island.gd`, `island.tscn` | The game: island generation, player, the original creature, HUD |
| `story/expedition.gd` | The Expedition: story, sites, items, journal, saving |
| `story/threats.gd` | Alert, hunters, siege, flares, Mire Stalker, Gliders, the Lowlight |
| `story/gear.gd`, `story/zipline.gd` | The lantern, smoke pots and bitter herbs, and the old cable you can ride |
| `story/skiff.gd`, `story/machete.gd` | The keeper's skiff (the second way off) and his machete |
| `story/weather.gd` | Storms, lightning, floods, landslides, fog, blood moon, tides |
| `story/sites.gd` | Shipwreck, sunken plane, village, watchtower, sinkhole |
| `creatures/` | Hollow, Veilcap and Thornback models, animations and behaviour |
| `world/` | Rocks and landmarks, plant placement, tests, screenshot tools |
| `world/ground/`, `terrain.gdshader` | The painted ground: dead leaves, mud, trodden earth, sand, gravel, rock and moss |
| `world/clutter.gd`, `world/falls.gd` | Logs, roots, leaves and driftwood; the waterfalls |
| `world/hanging.gd`, `world/cloth.gd` | Lamps that swing from their hooks; the tent, awning and nets in the wind |
| `world/storm.gd`, `world/ending.gd` | What a storm looks like; the scene at the end of a run |
| `STORY.md` | Full story design and exact rules |
| `CLAUDE.md` | Technical notes for continuing development |
