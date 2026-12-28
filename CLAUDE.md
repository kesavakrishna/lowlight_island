# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Lowlight Island is a first-person survival game in **Godot 4.5.1 / GDScript, Forward+ renderer, Windows**. The game is the Expedition, "The Last Signal" (README.md, STORY.md): one procedurally generated tropical island per run, about 1.5 km across, with stealth, climbing, swimming, creatures, weather and a lighthouse finale. Everything in the world is generated at run time in code; there is no hand-built level.

**The v8 art pass: all four steps (terrain, rocks and cliffs, trees and forest, sky and light) are done.** Open items (frame rate, story props, the owner's feedback) are in the "Progress" section of V8-ART-PLAN.md.

**Co-op for 2–4 players is built** (CO-OP.md): MULTIPLAYER on the main menu opens the lobby; the host runs the clock, every creature and the shared story; a caught player goes down until a teammate helps them up; crew saves, reconnecting, pings, a shove, the island map, hints, options and run reports. It replaced the "walk together" stage 1 that `world-v7` had (MULTIPLAYER-PLAN.md is the history). Check with `world/checks/coop_smoke.ps1` and `world/checks/soak.ps1`.

Before changing anything, read in this order:

1. **V8-ART-PLAN.md**: the current work, the owner's decisions, leads for each step, and how to check the work.
2. **WATER-PLAN.md**: the water update's phases and decisions (still binding).
3. **STORY.md** for game rules; **CLAUDE-HISTORY.md** only for the reasoning behind older systems (much of it is out of date).

`D:\Lowlight\START-HERE.md` (outside the repo, on tanoojyt's PC) lists the sibling folders and owner preferences. **Everything is on `main`**; start new work from it. `living-world` and `horror-look` (merged on 27 and 26 December 2026), `world-v7`, `world-update`, `lowlight-boss-model`, `dev` and `dev-work` (an earlier take on the keeper's tools, replaced by horror-look's) are kept only as tags `archive/<name>`. `LOWLIGHT_ISLAND.md` is the original design brief.

## Commands

The engine is not in git: `engine/Godot.exe` (windowed) and `engine/Godot_console.exe` (headless). There is no build step, linter or package manager.

```bash
# Play (or double-click Play.cmd; Forest-Walk.cmd opens forest_walk.tscn)
engine/Godot.exe --path .

# Parse-check one script (a parse error in a script the game loads makes the engine hang, not exit)
engine/Godot_console.exe --headless --path . --check-only --script world/water.gd

# After pulling new assets (fonts, models, sounds), import them once before Play.cmd or any check: running a script
# never imports, and a missing import breaks every script that loads the asset. The first run can crash: run it again.
# It rewrites .import files with other line endings: if git lists them as changed with no diff, `git add -u -- '*.import'`
# clears them and stages nothing. Don't `git checkout --` them: Godot would then import everything again.
engine/Godot_console.exe --headless --path . --import

# Run one check (each prints PASS/FAIL lines; exit code 1 on failure)
engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-water.gd
engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-expedition.gd

# Every check, results in world/checks.log (PowerShell; each check stops after 45 min)
world/run_checks.ps1

# Co-op: two copies on this PC play scripted runs over the network (about 10 min); three chaos bots (about 5 min)
world/checks/coop_smoke.ps1
world/checks/soak.ps1
# Either one tests an exported build instead when $env:LOWLIGHT_GAME is its .exe (build\windows\LowlightIsland.exe)

# A Windows build friends can run without Godot (needs the 4.5.1 export templates): build/LowlightIsland-windows.zip
powershell -ExecutionPolicy Bypass -File Build-Windows.ps1

# Generator only, no scene (seconds): land mix, rivers/lakes/falls, walkability; and a top-down map
engine/Godot_console.exe --headless --path . --script world/generator/_t.gd -- <seed>
engine/Godot_console.exe --headless --path . --script world/map_terrain.gd -- <seed>   # world/review/map.png

# Pictures (need a window). The tour covers every region, cliffs, water, close-ups, dusk and night.
engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_tour.gd -- <seed>     # world/review/tour/<seed>/
engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_look.gd -- <seed> <folder> [view names]
engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_scenery.gd -- <seed> [spots]  # scenic coverage, best/worst views day and night: world/review/scenery/<seed>/

# Frame rate per quality preset (window, vsync off); target: Medium at 60 fps on a GTX 1650 (~110 on an RTX 2060)
# Measure-Speed.cmd runs it for Medium and Low and opens the results (world/speed.txt), for people without a terminal
# (this one switches the game step off; profile_costs.gd "play" keeps it running, as in play)
engine/Godot.exe --path . --resolution 1920x1080 --script world/profile_expedition.gd -- <seed> [preset] [views]

# Speed pass tools (window; --audio-driver Dummy keeps them quiet): what each part of the island costs at a
# view, by switching it off ("play": only the whole frame, with the game step; "split": drawing vs everything else)
engine/Godot.exe --path . --audio-driver Dummy --resolution 1920x1080 --script world/profile_costs.gd -- <seed> Medium [play] [split] [views]
# every per-frame script and the game step (step_world), timed call by call
engine/Godot.exe --path . --audio-driver Dummy --resolution 1920x1080 --script world/profile_scripts.gd -- <seed>

# Loading time: a digest of everything one build makes (generator, island data, every node, mesh, plant batch and
# collision shape). A speed change that keeps the island exactly as it was gives the same digest: diff two runs' files.
# LOWLIGHT_TIMING=1 prints each build stage's time. The shipped game is a release build, faster than the editor's:
# for its times, run a script with
# "$APPDATA/Godot/export_templates/4.5.1.stable/windows_release_x86_64_console.exe" in place of the engine.
engine/Godot_console.exe --path . --audio-driver Dummy --resolution 640x360 --script world/build_digest.gd -- <seed> <out.txt>
```

* A full island build takes a minute or more (about 65 s in a release build, 85 s in the editor's, on an 8-core laptop), so each check takes minutes. Use a long timeout, and run checks one at a time.
* Windowed capture scripts often segfault on exit after saving their pictures. That is harmless.
* Other important checks: `test-hud.gd` (what is on the screen and when), `test-coop-avatar.gd`, `test-water-fit.gd -- <seed>` (drawn water hanging over dry ground; should stay near 1%), `test-stuck.gd`, `test-new-trees.gd`, `test-expedition-threats.gd` (full population), `creatures/test_creatures.gd`, `test-speed.gd` (the speed and loading passes' faster lookups give the old answers, the threaded generator builds the same ground twice, the merged distant plants are the same plants, nothing within reach is ever switched off, and nothing is gone while you stand at its edge; run it in a window too: headless, plant batches have no places, tints or boxes).
* On about one branch seat in 200 (mostly Copper Coppice - spreading) the tree and the hidden footpad hold the player fast; `island.wriggle_free()` shifts them a few centimetres when they jump or walk. In such a spot `test_move` can miss the footpad: ask with a ray.
* The older checks in `run_checks.ps1` stage one creature: they run with `LOWLIGHT_SOLO_CREATURE=1`.
* Tests point `story/expedition.gd`'s static `save_path`/`lore_path` at test files so a real save in `user://` is never touched.
* Settings (quality preset etc.) are saved in `%APPDATA%/Godot/app_userdata/Lowlight Island/settings.cfg`, and captures use them.

## Architecture

### One scene, built in code

`island.tscn` + `island.gd` (about 4,400 lines) is the game. `_ready` → `build_world()` runs the whole pipeline; `stamp("…")` calls mark each stage and its timing. The order matters, because later stages read what earlier ones reserved:

1. **Generator** (`world/generator/worldgen.gd`, `gen`). On a 4 m grid (`N`=640, `CELL`=4): island mask and signed coast distance → regions (grass, forest, wet, high, beach) → height → hydrology (priority flood, flow accumulation, rivers, lakes, falls; channels and beds carved) → `soften_land` → `raise_banks` (embankments) → `crash_pad` → topology flags. Queries: `height_at` (smooth Catmull-Rom, clamped to the cell's corners), `coast_at`, `weight`, `water_kind_at`/`water_level_at` (nearest node), `edge_water`, `fresh_distance_at`, `has(p, flag)`. Its grid loops go through `each_row()`, written for worker threads (a loop body writes only its own row's cells, and through a local: writing a member or a list's element from several threads crashed a release build). They run on one thread because of a Godot bug (godotengine/godot#124010, in every release up to 4.8): when several threads run the same untyped operator for the first time at once (a `match` on named constants is one), one can call a null pointer, and about one threaded build in a hundred crashed (24 December 2026). Don't run GDScript on worker threads until a Godot release fixes it. `test-speed.gd` checks that two builds agree to the last bit.
2. **Adapters in island.gd.** Older code still calls `elevation()`, `coast_depth()`, `freshwater_distance()`, `swamps`/`basin_sizes`, `lake_outlet` and so on. They now wrap `gen`; several are stubs left from the old layout (`river_origin()` returns INF, so use `river_points()`). Placement code uses `ground_surface_height()`, which reads the real terrain triangles.
3. **Terrain** (`build_terrain`): 128 m tiles on a 2 m grid with matching collision. Vertex `COLOR` carries r = forest closure, g = near fresh water, b = beach band, a = plunge pool; `terrain.gdshader` reads these.
4. **Rocks** `world/karst.gd` (towers, boulders, cobbles, layered cliff walls, scattered stones; meshes from `world/rock_mesh.gd`; reserves footprints so trees avoid them) → **trails** `world/trails.gd` (planned after the story sites, before planting) → **giant trees** `world/giants.gd` → **forest and plants** (`grow_continuous_forest`, `plant_karst_jungle`, `world/ecosystem.gd`, `world/spawn_rules.gd`; models in `flora/*.res`, batched as MultiMeshes per cell) → grass tufts and reeds (`add_grass`) → water dressing → ground clutter and marsh planting (`world/clutter.gd`) → `refit_blocked_forks` → reef, critters, floaters, the crash-site creature, far forest and impostors.
5. **Story** (`story/expedition.gd` plus `threats.gd`, `weather.gd`, `sites.gd`) hooks in via `story.plan()` (after rocks, reserving sites), `story.build()`, `story.populate()`, `story.action()/interact()/label()` ahead of the island's own actions, and `story.step()` in `step_world`. `creatures/population.gd` runs every creature except the crash-site Hollow. `story/dressing.gd` furnishes the places: props, lamps and marks on the walls. It is only for the eye and ear, changes no rule and draws nothing from `rng`. (The doors it hangs do change play: `world/doors.gd`.)

**Shared random generator:** most placement draws from the island's single `rng`. Adding or removing draws shifts everything generated after it, including story sites, and can break seed-based tests. Give new scatter its own `RandomNumberGenerator` (as `add_grass` does).

### Water: one source of truth

`world/water.gd` answers every water question: `body_at`, `surface_at`, `depth_at`, `too_deep`, flow, swimming, breath and the creature refuge. The sea is its own wave grid there. Rivers, lakes and marshes are drawn by `island.build_fresh_water()` from the generator's cells.

* Rivers are drawn down to 4 m from the coast (`water.MOUTH`), where the sea takes over. Their last stretch follows the tide: `water.river_surface()`, and the same in `water.gdshader` (`UV.x`).
* Waterfalls are `world/falls.gd`.
* The small forest streams and puddles (`world/forest_features.gd`) are only to look at: no swimming, no creature knows them, and there is no mesh. `terrain.gdshader` draws their beds and their water from `brook_map`. The sky in any water is `mirrored_sky()` in `water_common.gdshaderinc`; the ground mirrors nothing by itself (reflections are off in the environment).
* Each grid node takes its own height: a wet node sits at its water level; a dry node beside water sits at min(the highest wet neighbour, ground − 0.15). So the surface dips under the banks.
* `worldgen.edge_water()` reproduces exactly that surface (same node rule, same triangle split), so swimming matches what's drawn. Change both together.
* The wave constants in `water.gd` (`WAVES`) must match `water_common.gdshaderinc`.
* `GLOOM` muddies all water: ask `water.clearness()` and `water.murk()`, not the constants. `water.light_left` dims the sun, the moon and the sky as you dive.
* `world/reef.gd` places everything on the seabed (kit `props/sea/`, drawn by `world/life/seabed.gdshader`), with its own random numbers. The drowned are Hollows with the clip "drowned"; no creature code knows them.
* Global shader parameters are declared in `project.godot [shader_globals]` and set from `update_light` and `water._process`.

### Look and colour conventions (owner's v8 direction)

* The look is the earlier build's **matte, hand-modelled style** (commit `694412c`), polished. There are no photo textures (the ground and the rocks are laid from our own painted pieces, below) and no grass carpet: `world/grass.gd` is not built, and `dress_flora_materials()` is not called.
* That style was authored for the Compatibility renderer. Under Forward+ its colours are converted:
  * custom shaders end with `ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(2.2))`;
  * flora `StandardMaterial3D`s get `vertex_color_is_srgb = true` (in island.gd after the flora materials are set up).
  * New materials in this style need the same conversion, or they come out pale.
* **Anti-aliasing:** Low uses FXAA; Medium and High use 2× MSAA and Ultra 4× (`ui/settings.gd`, since 8 December 2026; the owner's speed step keeps 2× MSAA, V8-ART-PLAN.md). MSAA once caused green specks at night, where edge samples outside leaf triangles took invalid values through the conversions above. If the specks come back, look there first.
* Environment: a film tone curve (AgX), the sky as fill light by day and almost none at night, and the old sky colours and haze (`update_light`). Cloud shadows are off (`cloud_light` = 0).
* **`GLOOM` in `island.gd` (0.85) sets how grim the island looks** (Kesav, 23 December 2026: horror, not holiday). 0 is v9's sunny tropics with neon nights, 1 a grey, dying jungle. It moves the sky, haze and sun (`update_light`) and the night glow (`foxfire`). Through the shader global `gloom` it also moves the plants (`nature_palette`), the water, the glowing moss and the butterflies.
* **Kesav's horror direction (24 December 2026): the feeling of Phasmophobia, never its assets.** Ordinary places where something went wrong, hardly any light but your own, and quiet warnings before anything happens (lamps falter, insects fall silent, doors creak). See "Horror look" in V8-ART-PLAN.md.
* **Props** are kits in `props/<kit>/`: one GLB of named meshes that share one colour, normal and ORM picture. Place one with `props.put("lantern", parent, position, turn)` (`world/props.gd`); a prop's front is -Z. The four buildings are kits too (`props/rooms/`, `props/lab/`): `dressing.building()` places the shell and a far plainer copy that throws its shadows, and `wall()` in expedition.gd is only what you bump into. Give anything that shines to `lamps.add()` so that it falters near creatures and dies in a hunt.
* **Night light (24 December 2026):** a creature is shown by the light behind it, not by light everywhere. Don't brighten the night to make something visible: put a lamp, the moon or mist behind it. See "Third pass" in V8-ART-PLAN.md.
* **The island's mood** (`world/mood.gd`) is how the game says a creature is after you: lamps die, mist and wind close in, doors slam (`world/doors.gd`), the flashlight cuts out. Never print it as a number. It reads the creatures' movements (`HUNTING`), so a new hunting movement must be added there. Check with `world/checks/test-mood.gd`.
* **Things that move by themselves** (check with `world/checks/test-alive.gd`): flames are `dressing.flame()`; a lamp on a hook goes to `hanging.add()` (`world/hanging.gd`), which rocks it in a storm or when something hunts nearby and takes its shadow away (a moving one makes every lamp nearby redraw); cloth and what hangs on strings is a prop named in `world/cloth.gd` (`LOOSE`), with a line in `freedom()` that says where it is tied. A material for something near a lamp must not use `TIME` (the lamp's shadow would be redrawn every frame): use the global `water_time`.
* **Lamp shadows are dear.** A lamp whose shadows include plants is redrawn every frame, because the plants sway: a dozen of them doubled the triangles drawn at night (22 million at the crash site, now 9). Make lamps with `dressing.glow_light()`: only what is on the `LAMP_BLOCKER` layer (walls, props, creatures) blocks their light. Anything a lamp shines on that moves redraws the lamp's shadow, on that layer or not: the weather station's swaying doors made its mast light redraw every frame (1 ms), so doors move in half-degree steps (`world/doors.gd`).
* **Don't write to a material every frame.** The engine rebuilds it each time, even for the value it had: write only when it changes (`shown_glow` in `update_light`). All water of one kind shares one material (`water.make_material`), so don't set anything on it for one stretch.
* **A draw distance counts from the middle of the box.** A mesh or batch with a `visibility_range_end` shorter than its own spread is gone while you stand at its edge: draw it in squares and add half its diagonal (`nature.fade`, `critters.see_from`).
* **A glow drawn with `blend_add` needs `fog_disabled`**, or the mist lights up its whole square, by day too (`world/spores.gdshader`).
* **Plants and stones out of reach are switched off** in 64 m squares (`world/out_of_reach.gd`), because the engine asks every batch for every picture. A batch whose place or reach changes during play must be left out (`set_meta("alive", true)`), and in `ui/settings.gd` whatever changes a reach must come before `out_of_reach.measure()`.
* **No floating labels, and nothing on the screen that you don't need right now** (24 December 2026). `ui/hud.gd` draws it all: a dot and what you can do in the middle, what is happening to you at the bottom, what you just took or used for a few seconds, and everything else while you hold Tab. `name_place()` shows a place's name once, the first time you walk up to it. `glint()` puts a speck of light on things you can take. How much a creature has noticed you is never a number: you hear it (your heartbeat) and see it (`world/mood.gd`).
* **Type and paper:** every menu gets its look from `ui/theme.tres`. The words are Aileron (CC0), the pages and the map are written in the keeper's hand (`ui/fonts/Keeper.ttf`, our own font). The journal's pages (`ui/journal.gd`) and the map (`ui/island_map.gd`, drawn by a shader straight from the generator's grid) lie on old paper.
* A `Color` given to a shader reaches it as linear light, even without `source_color`. A shader that ends with `pow(…, 2.2)` must turn it back first (see `surface.gdshader`), or the colour comes out nearly black.
* **The ground and the rocks** share `world/ground/ground.gdshaderinc`: painted materials in two texture arrays (`ground_colour.webp`; `ground_relief.webp` holds slope, roughness and height), read with `ground_at()` (from above) or `ground_on()` (from the sides too), and four soft noises in `noise.png` (`soft_noise()`), which replaced the computed ones. Give a new material that uses it `island.paint_ground(material)`. Derivatives are passed in, because they don't work inside an `if`. The global `soaked` (0 to 1) makes everything dark and shining in the rain. Both arrays are a grid of pictures, 5 by 2 (the last two are barks): the import setting `slices/` must match.
* **What lies on the ground** is `world/clutter.gd` with the kit `props/ground/` and its own shader `world/ground/debris.gdshader`. Collision layer 16 (`clutter.STEP_OVER`) is for low things only the player meets.
* **Leaves are worn:** every leaf shader reads `world/leaf_wear.gdshaderinc` (`plant_luck()`, `wear_at()`, `worn_leaf()`), one painted picture with holes, rot, veins and water marks. A new leaf material needs the uniform `leaf_wear` (`nature.LEAF_WEAR`). `world/bark.gdshader` draws all wood, `world/moss.gdshader` every "Moss" surface.
* **Storms** look like `world/storm.gd`; `story/weather.gd` says when and keeps the rules. `strike()` throws a bolt somewhere and returns how far off, for the thunder; at night `island.glimpse()` may put a Hollow that isn't there into the flash. The global `rain` (how hard) draws the rings on water, `soaked` (how wet) lags behind it.
* **The end of a run** is a short scene, `world/ending.gd` (`island.play_ending`): aboard the ship or the skiff, or where you fell. It plays only when somebody plays, never in a check. Check both with `world/checks/test-endings.gd`.

### Other systems

* `ui/settings.gd`: the pause menu and the Low/Medium/High/Ultra presets (`PRESETS`), mouse sensitivity, volume, head bob. Its How to play and Controls buttons open `ui/menus.gd` (H, O), whose options live in `ui/prefs.gd` (static, `user://options.cfg`): key bindings, invert, field of view, brightness, howl captions, hints. Read keys through `Prefs.pressed()` / `Prefs.action_for()`, not raw keycodes, so rebinding works.
* **Co-op** (CO-OP.md): `net/net.gd` (autoload `Net`: host, join, roster, start, reconnect tokens with a 120 s grace), `net/lobby.gd` (from the main menu), `net/coop.gd` (the match: teammates' bodies, 20 Hz player states, the host's 15 Hz creature snapshot and 5 Hz story snapshot, shared events, downs and revives, the end, the replay a reconnecting player gets), `net/survivor.gd` (a player as the creatures see them). Creature rules read `game.focus` (population) and `hunted` (the crash-site Hollow), chosen by `nearest_survivor()`, never the local player directly; `refresh_local()` fills the local player's record (including `noise` from `world/sound.gd`), so solo play is the same code. Every co-op hook in island.gd is behind `coop != null`. In the story, `host()` gates the shared parts (nest, threats, days, weather rolls, landslides, the ship) and `coop()` sends shared actions through `g.coop.request`; fatal moments call `g.lose()` (a down in co-op) and crew-wide lines go through `g.say_all()`. Crew saves: `save_crew` / `restore_crew`. Only the host advances the day (`advance_clock`). `keep_alive()` (called by `stage()`) keeps a co-op game answering the network during the build.
* **Player tools** (from the co-op work): `ui/island_map.gd` (M, drawn from the generator's grid), `ping()` (X), `shove()` / `shove_at()` (right mouse), `try_mantle()`, `update_lean()` (3/4), `prone` (Ctrl), `update_nerve()` / `update_phantom()` (Nerve and its private hallucinations), first-time hints (`check_hints`), howl captions (`show_caption`), `ui/playtest.gd` (run reports in `user://runs/`, F8 notes). Creatures have personalities, lessons and scars (`population.gd`: `learn`, `scar`, `hidden_from`).
* **The Lowlight** (boss): `creatures/build_lowlight.gd` turns `creatures/lowlight/Lowlight.glb` and its textures into `Lowlight.scn` (the Hollow's skeleton, plus an ember light on the chest bone); his movements are `lowlight_clips()` in `animate_creatures.gd`. Run it again after changing his model. His own howl is `audio/lowlight_howl.wav`; his footsteps and breathing are random takes from `audio/lowlight/`, on the speakers `StepLeft`, `StepRight` and `Breath` in his scene, played by `lowlight_presence()` in `story/threats.gd` each time a foot lands.
* **Main menu and loading screen** (`ui/main_menu.gd`, `ui/menu_background.gdshader`, picture `ui/menu_background.png`):
  * Shown only when the game runs itself, before the island is generated.
  * Buttons: Multiplayer (greyed), New Game, Load Game (continues the save), Settings, Quit.
  * Build progress: `build_world` is a coroutine and its stages are `await stage("…")` (fractions in `LOAD_PLAN`, measured in ms). Without the menu nothing waits, so tests still get the whole island at once.
  * The picture is the game's own lighthouse at night. Every half minute the shader flashes the lamp three times (`ui/menu_flash_1.jpg` to `_3.jpg`, the same view with the lamp lit), and in the second and third flash the Lowlight is there. To retake one, keep the size, the view and the clouds the same in all four.
  * Menu music: the first 13.5 s of Freesound 882819 by quatricise, **CC BY 4.0**. It is the one owner-approved non-CC0 sound and must stay credited (on the menu and in `audio/CREDITS.md`).
* **Sound** (sound pass, December 2026; read SOUND.md): `world/sound.gd` plays footsteps by surface, movement, ambience by land, hour and weather, rivers, waterfalls and thunder, and keeps `noise` (how far your sounds carry), which the Hollows hear. All recordings are CC0 from Freesound; `audio/tools/` fetches and cuts them, and `audio/CREDITS.md` lists them. Check with `world/checks/test-sound.gd`; listen with `Sound-Board.cmd`. What your hands do is played by `sound.act(what, db, carries)` from `audio/actions/`, which `audio/tools/make_actions.py` makes from recordings already in the game; `carries` is how far creatures hear it. Sounds are OGG: after cutting new ones, run `audio/tools/compress.py`.
* **Music and scares** (`world/score.gd`, table in SOUND.md): hardly any music, and every piece tells the player something true. A trick in the trees never plays with a creature about. Check with `world/checks/test-score.gd`.
* **Your hands and head motion:** `player/arms.gd` (a child of the camera) poses the two arms of the survivor model, `player/survivor/Arms.glb`, every frame with two-bone IK and finger curls. There are no animation clips. The right sleeve is in your own jacket's colour, the left hand is bandaged. The states:
  * climbing: each hand grips the real bark (`trunk_at`) hand over hand, with a pull-up at the top;
  * breaststroke and treading water;
  * one-off moves (`gesture_keys`): whatever your hands make a sound with (`sound.act()` calls `did()`, `MOVES` says which move), doors, flares, a hard landing;
  * hands up when caught.

  When your nerve goes, they shake. `step()` (from `step_world`) gives `head_offset` and `roll`: bob in step with `sound.stride_left`, a landing dip, a strafe lean and a sway in the water, scaled by the Head bob setting (`settings.head_bob`). `player/survivor.gdshader` draws the arms at 60% of their depth so they never sink into bark. In the water it draws them at full depth, so they stay under the surface. The water's screen-space reflection ignores hits nearer than 1.2 m (`water.gdshader`). Check with `world/checks/test-arms.gd`. Review with `player/capture_arms.gd` (in the game) and `player/preview_arms.gd` (the arms alone).
* **The survivor's body** (`player/survivor_body.gd`): the same person as your hands, `player/survivor/Survivor.glb`, unarmed, hood up, a rag over the mouth. It is drawn from a player's record (`net/survivor.gd`). Its movements are written in `player/animate_survivor.gd`, with the creatures' own tools. `pick()` chooses one; a new thing a player can do needs a movement and a line there. On slopes and rocks each foot goes to the ground it finds (`stand_on_ground`). **Outfits:** `outfit(slot)` gives each player their own hat, pack and scarf over the same body (`player/survivor/Outfits.glb`); a teammate wears it, and so does your own shadow.
* **Your own body** (`player/own_body.gd`): what you see when you look down, without the head and arms (the model's vertex colour says which points follow them), and a whole copy that only throws your shadow. The sun, the moon and the lamps throw it; your own flashlight shines past you. Its feet keep time with the steps you hear (`arms.walk_phase`). Check with `world/checks/test-own-body.gd`.
* **Teammates' bodies** (`player/teammate.gd`): the body, plus their lamp, raft, name and footsteps. The lamp hangs on the chest strap, so both hands are free, as in your own view. A name shows only while you hold Tab, look straight at them from close by, or when they are down. Check with `world/checks/test-coop-avatar.gd`, review with `player/preview_teammate.gd`. (The MakeHuman passenger in PLAYER-BODY-PLAN.md is not used.)
* **The four small helps** (`story/gear.gd`, `world/smoke.gd`, `story/zipline.gd`; rules in STORY.md): the lantern (it hangs from the left fist and swings: `player/lantern.gd`), smoke pots, bitter herbs, and the old cable down from the summit. Creatures' eyes go through `g.unseen()`, which knows about smoke; use it, not `blocked()`, for anything that looks. Their models are in the kit `props/gear/`. Check with `world/checks/test-gear.gd`.
* **Hiding places** (`world/hideouts.gd`): the cave by the crash and the lookout in the landmark tree. Both are chosen before anything is placed: `choose_cave()` levels its patch of ground (`gen.level()`) and keeps plants off it, so nothing buries it. What you build (screens, platforms, the cave door) comes from the kit `props/built/`.
* **The keeper's skiff** (STORY.md), the second way off: `story/skiff.gd`, checked by `world/checks/test-skiff.gd`; its motor is synthesised by `audio/tools/make_motor.py`.
* **The keeper's machete** (STORY.md): `story/machete.gd`; what it chops is `island.fallen_trunks` (the jungle's fallen trunks and the giants' fallen logs). Checked by `world/checks/test-machete.gd`.
* **Small animals:** `world/critters.gd` places the moths, frogs and fish of `props/life/`; the shaders in `world/life/` move them. At night moths circle the lamps, and scatter when something comes near: another quiet warning (`lamps.gd`). Decoys are alarm clocks (`world/decoy.gd`).
* **Crows, bats and crabs** (`world/wildlife.gd`, models `props/wild/`, sounds `audio/life/`): `send_up()` puts a flock in the air, `wake()` a roost of bats. The script only says when; the shaders `world/life/crow.gdshader`, `bat.gdshader` and `crab.gdshader` do all the moving, from the seconds since then (`fled`). Whatever can come near a flock is in `comers()`: a new creature must be added there. Check with `world/checks/test-wildlife.gd`.
* `creatures/`: every creature is a sculpted model, `creatures/<name>/<Name>.glb`. `build_creatures.gd` turns it into `<Name>.scn`, and `animate_creatures.gd` writes all its movements in code (`<Name>_anims.res`): poses in degrees, with hands and feet placed by position so that they don't slide. `voices.gd` gives each movement its sounds. `MODEL-SWAP-SPEC.md` has the rules for replacing models. **Clothes:** `creatures/wardrobe.gd` dresses every Hollow as one of five kinds of people (`Clothes.glb`, skinned to the Hollow's own skeleton); call `g.wardrobe.dress(body, "miner")` on any new Hollow you place.
* `world/make_flora.gd` / `world/bake_leaves.gd` / `flora/*.skeleton.json`: the flora pipeline. Climbable trees use their recorded skeletons for climbing routes and collision.
* v9 forest pass: `world/make_leaf_atlas.gd` draws `flora/leaf_atlas.res` (painted leaf sprays: crown cards in make_flora, habitat leaves, the floor carpet); `world/leaf_cut.gdshader` cuts the baked canopy models' leaves into small leaves; `world/floor_cover.gd` is the 40 m forest-floor carpet that follows the camera; `world/overgrowth.gd` dresses branches (epiphytes, vines, night glow); `world/night_glow.gd` plants the glowing clusters, ground glow pools and spores. These placements use their own seeds and put the island's shared rng back.

## Working with the owner

* Ask clickable multiple-choice questions before big changes. Show pictures after each step. Keep answers short and honest about time.
* Commit or push only when asked:
  * use your own git identity (tanoojyt and kesavakrishna both work here); don't change the global git config;
  * never commit `engine/` or the review pictures (`world/review/look/`, `world/review/tour/`, `world/review/scenery/`).
* Assets: free CC0 only, original designs only.
* F9 (test invisibility) must be removed before release.
* `AGENTS.md` is the handoff for Codex/ChatGPT working in the same folder. Read the latest files on disk before editing, and never edit at the same time as another agent.
