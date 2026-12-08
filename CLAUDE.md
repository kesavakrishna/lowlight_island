# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Lowlight Island is a first-person survival game in **Godot 4.5.1 / GDScript, Forward+ renderer, Windows**. The game is the Expedition, "The Last Signal" (README.md, STORY.md): one procedurally generated tropical island per run, about 1.5 km across, with stealth, climbing, swimming, creatures, weather and a lighthouse finale. Everything in the world is generated at run time in code; there is no hand-built level.

**The v8 art pass: all four steps (terrain, rocks and cliffs, trees and forest, sky and light) are done.** Open items (frame rate, story props, the owner's feedback) are in the "Progress" section of V8-ART-PLAN.md.

**Multiplayer, stage 1 of 5 (walk together), is built** (MULTIPLAYER-PLAN.md): `net/session.gd`, the MULTIPLAYER panel in `ui/main_menu.gd`, and `island.session`. In a session, creatures and saving are off. Build the later stages only when the owner says so. Check with `world/checks/test-multiplayer.gd` (two copies, host first).

Before changing anything, read in this order:

1. **V8-ART-PLAN.md**: the current work, the owner's decisions, leads for each step, and how to check the work.
2. **WATER-PLAN.md**: the water update's phases and decisions (still binding).
3. **STORY.md** for game rules; **CLAUDE-HISTORY.md** only for the reasoning behind older systems (much of it is out of date).

`D:\Lowlight\START-HERE.md` (outside the repo) lists the sibling folders and owner preferences. The branch is `world-v7`; `origin/main` holds older co-op work that has not been merged (the owner decides whether to merge it).

## Commands

The engine is not in git: `engine/Godot.exe` (windowed) and `engine/Godot_console.exe` (headless). There is no build step, linter or package manager.

```bash
# Play (or double-click Play.cmd; Forest-Walk.cmd opens forest_walk.tscn)
engine/Godot.exe --path .

# Parse-check one script (a parse error in a script the game loads makes the engine hang, not exit)
engine/Godot_console.exe --headless --path . --check-only --script world/water.gd

# Run one check (each prints PASS/FAIL lines; exit code 1 on failure)
engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-water.gd
engine/Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-expedition.gd

# Every check, results in world/checks.log (PowerShell)
world/run_checks.ps1

# Generator only, no scene (seconds): land mix, rivers/lakes/falls, walkability; and a top-down map
engine/Godot_console.exe --headless --path . --script world/generator/_t.gd -- <seed>
engine/Godot_console.exe --headless --path . --script world/map_terrain.gd -- <seed>   # world/review/map.png

# Pictures (need a window). The tour covers every region, cliffs, water, close-ups, dusk and night.
engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_tour.gd -- <seed>     # world/review/tour/<seed>/
engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_look.gd -- <seed> <folder> [view names]
engine/Godot.exe --path . --windowed --resolution 1600x900 --script world/capture_scenery.gd -- <seed> [spots]  # scenic coverage, best/worst views day and night: world/review/scenery/<seed>/

# Frame rate per quality preset (window, vsync off); target: Medium at 60 fps on a GTX 1650 (~110 on an RTX 2060)
engine/Godot.exe --path . --resolution 1920x1080 --script world/profile_expedition.gd -- <seed> [preset] [views]
```

* A full island build takes about 40 s headless, so each check takes minutes. Use a long timeout, and run checks one at a time.
* Windowed capture scripts often segfault on exit after saving their pictures. That is harmless.
* Other important checks: `test-water-fit.gd -- <seed>` (drawn water hanging over dry ground; should stay near 1%), `test-stuck.gd`, `test-new-trees.gd`, `test-expedition-threats.gd` (full population), `creatures/test_creatures.gd`.
* The older checks in `run_checks.ps1` stage one creature: they run with `LOWLIGHT_SOLO_CREATURE=1`.
* Tests point `story/expedition.gd`'s static `save_path`/`lore_path` at test files so a real save in `user://` is never touched.
* Settings (quality preset etc.) are saved in `%APPDATA%/Godot/app_userdata/Lowlight Island/settings.cfg`, and captures use them.

## Architecture

### One scene, built in code

`island.tscn` + `island.gd` (about 4,400 lines) is the game. `_ready` → `build_world()` runs the whole pipeline; `stamp("…")` calls mark each stage and its timing. The order matters, because later stages read what earlier ones reserved:

1. **Generator** (`world/generator/worldgen.gd`, `gen`). On a 4 m grid (`N`=640, `CELL`=4): island mask and signed coast distance → regions (grass, forest, wet, high, beach) → height → hydrology (priority flood, flow accumulation, rivers, lakes, falls; channels and beds carved) → `soften_land` → `raise_banks` (embankments) → `crash_pad` → topology flags. Queries: `height_at` (smooth Catmull-Rom, clamped to the cell's corners), `coast_at`, `weight`, `water_kind_at`/`water_level_at` (nearest node), `edge_water`, `fresh_distance_at`, `has(p, flag)`.
2. **Adapters in island.gd.** Older code still calls `elevation()`, `coast_depth()`, `freshwater_distance()`, `swamps`/`basin_sizes`, `lake_outlet` and so on. They now wrap `gen`; several are stubs left from the old layout (`river_origin()` returns INF, so use `river_points()`). Placement code uses `ground_surface_height()`, which reads the real terrain triangles.
3. **Terrain** (`build_terrain`): 128 m tiles on a 2 m grid with matching collision. Vertex `COLOR` carries r = forest closure, g = near fresh water, b = beach band, a = plunge pool; `terrain.gdshader` reads these.
4. **Rocks** `world/karst.gd` (towers, boulders, cobbles, layered cliff walls, scattered stones; meshes from `world/rock_mesh.gd`; reserves footprints so trees avoid them) → **trails** `world/trails.gd` (planned after the story sites, before planting) → **giant trees** `world/giants.gd` → **forest and plants** (`grow_continuous_forest`, `plant_karst_jungle`, `world/ecosystem.gd`, `world/spawn_rules.gd`; models in `flora/*.res`, batched as MultiMeshes per cell) → grass tufts and reeds (`add_grass`) → water dressing → ground clutter and marsh planting (`world/clutter.gd`) → `refit_blocked_forks` → reef, critters, floaters, the crash-site creature, far forest and impostors.
5. **Story** (`story/expedition.gd` plus `threats.gd`, `weather.gd`, `sites.gd`) hooks in via `story.plan()` (after rocks, reserving sites), `story.build()`, `story.populate()`, `story.action()/interact()/label()` ahead of the island's own actions, and `story.step()` in `step_world`. `creatures/population.gd` runs every creature except the crash-site Hollow.

**Shared random generator:** most placement draws from the island's single `rng`. Adding or removing draws shifts everything generated after it, including story sites, and can break seed-based tests. Give new scatter its own `RandomNumberGenerator` (as `add_grass` does).

### Water: one source of truth

`world/water.gd` answers every water question: `body_at`, `surface_at`, `depth_at`, `too_deep`, flow, swimming, breath and the creature refuge. The sea is its own wave grid there. Rivers, lakes and marshes are drawn by `island.build_fresh_water()` from the generator's cells.

* Each grid node takes its own height: a wet node sits at its water level; a dry node beside water sits at min(the highest wet neighbour, ground − 0.15). So the surface dips under the banks.
* `worldgen.edge_water()` reproduces exactly that surface (same node rule, same triangle split), so swimming matches what's drawn. Change both together.
* The wave constants in `water.gd` (`WAVES`) must match `water_common.gdshaderinc`.
* Global shader parameters are declared in `project.godot [shader_globals]` and set from `update_light` and `water._process`.

### Look and colour conventions (owner's v8 direction)

* The look is the earlier build's **matte, hand-modelled style** (commit `694412c`), polished. There are no photo textures and no grass carpet: `world/grass.gd` is not built, and `dress_flora_materials()` is not called.
* That style was authored for the Compatibility renderer. Under Forward+ its colours are converted:
  * custom shaders end with `ALBEDO = pow(max(ALBEDO, vec3(0.0)), vec3(2.2))`;
  * flora `StandardMaterial3D`s get `vertex_color_is_srgb = true` (in island.gd after the flora materials are set up).
  * New materials in this style need the same conversion, or they come out pale.
* **No preset uses MSAA.** Its edge samples fall outside leaf triangles, where those conversions gave invalid values that showed as green specks at night. FXAA instead.
* Environment: linear tone mapping, flat tinted ambient, and the old sky colours and haze (`update_light`). Cloud shadows are off (`cloud_light` = 0).
* Terrain noise is gradient noise with a sine-free hash. The old value noise showed square and diamond facets; other old shaders (bark, rock) may still use it.

### Other systems

* `ui/settings.gd`: the pause menu and the Low/Medium/High/Ultra presets (`PRESETS`).
* **Main menu and loading screen** (`ui/main_menu.gd`, `ui/menu_background.gdshader`, picture `ui/menu_background.png`):
  * Shown only when the game runs itself, before the island is generated.
  * Buttons: Multiplayer (greyed), New Game, Load Game (continues the save), Settings, Quit.
  * Build progress: `build_world` is a coroutine and its stages are `await stage("…")` (fractions in `LOAD_PLAN`, measured in ms). Without the menu nothing waits, so tests still get the whole island at once.
  * The picture is temporary: it has a menu drawn into it, which the shader's shade covers. Replace it with a clean version (same size and layout).
  * Menu music: the first 13.5 s of Freesound 882819 by quatricise, **CC BY 4.0**. It is the one owner-approved non-CC0 sound and must stay credited (on the menu and in `audio/CREDITS.md`).
* **Sound** (sound pass, December 2026; read SOUND.md): `world/sound.gd` plays footsteps by surface, movement, ambience by land, hour and weather, rivers, waterfalls and thunder, and keeps `noise` (how far your sounds carry), which the Hollows hear. All recordings are CC0 from Freesound; `audio/tools/` fetches and cuts them, and `audio/CREDITS.md` lists them. Check with `world/checks/test-sound.gd`; listen with `Sound-Board.cmd`.
* **First-person arms and head motion** (December 2026, owner: arms built in code, bare, shown only while doing something): `player/arms.gd` (a child of the camera) builds two skinned arms with `creatures/creature_kit.gd` and poses them every frame with two-bone IK and finger curls, with no animation clips. The states:
  * climbing: each hand grips the real bark (`trunk_at`) hand over hand, with a pull-up at the top;
  * breaststroke and treading water;
  * gestures detected from the game state: planks picked up (`wood` up), building (`wood` down), a decoy thrown, a hard landing;
  * hands up when caught.

  `step()` (from `step_world`) gives `head_offset` and `roll`: bob in step with `sound.stride_left`, a landing dip, a strafe lean and a sway in the water, scaled by the Head bob setting (`settings.head_bob`). `player/arms.gdshader` draws the arms at 60% of their depth so they never sink into bark. In the water it draws them at full depth, so they stay under the surface. The water's screen-space reflection ignores hits nearer than 1.2 m (`water.gdshader`). Check with `world/checks/test-arms.gd`. Review with `player/capture_arms.gd` (in the game) and `player/preview_arms.gd` (the arms alone).
* **Player body, the passenger** (PLAYER-BODY-PLAN.md; stages 1–2 built, waiting for the owner's approval of the look). `player/build_passenger.gd` builds `player/passenger/Passenger.scn` (headless, about 3 s) from CC0 MakeHuman data kept in `../makehuman`, fetched with `player/tools/fetch-makehuman.mjs`; sources are in `player/CREDITS.md`. Shaders: `player/skin.gdshader`, `cloth.gdshader`, `hair.gdshader`. Review pictures: `player/preview_passenger.gd`. Not in the game yet: stage 3 moves `arms.gd` onto this mesh.
* `creatures/`: rigs and animations are built in code (`build_creatures.gd`, `animate_creatures.gd`); `MODEL-SWAP-SPEC.md` gives the rules for replacing models.
* `world/make_flora.gd` / `world/bake_leaves.gd` / `flora/*.skeleton.json`: the flora pipeline. Climbable trees use their recorded skeletons for climbing routes and collision.
* v9 forest pass: `world/make_leaf_atlas.gd` draws `flora/leaf_atlas.res` (painted leaf sprays: crown cards in make_flora, habitat leaves, the floor carpet); `world/leaf_cut.gdshader` cuts the baked canopy models' leaves into small leaves; `world/floor_cover.gd` is the 40 m forest-floor carpet that follows the camera; `world/overgrowth.gd` dresses branches (epiphytes, vines, night glow); `world/night_glow.gd` plants the glowing clusters, ground glow pools and spores. These placements use their own seeds and put the island's shared rng back.

## Working with the owner

* Ask clickable multiple-choice questions before big changes. Show pictures after each step. Keep answers short and honest about time.
* Commit or push only when asked:
  * identity `git -c user.name=tanoojyt -c user.email=tanoojyt@gmail.com commit …`; don't change the global git config;
  * never commit `engine/` or the review pictures (`world/review/look/`, `world/review/tour/`, `world/review/scenery/`).
* Assets: free CC0 only, original designs only.
* F9 (test invisibility) must be removed before release.
* `AGENTS.md` is the handoff for Codex/ChatGPT working in the same folder. Read the latest files on disk before editing, and never edit at the same time as another agent.
