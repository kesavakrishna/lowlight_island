# Lowlight Island: change log of past handoffs

This was CLAUDE.md until 1 December 2026. It records each version's work and decisions in the order they were made; much of it is out of date (the Compatibility renderer, the six-minute rescue, the 2 km island, photo textures and the grass carpet were all replaced). The current guide is CLAUDE.md.

**New session? Read `D:\Lowlight\START-HERE.md` first** (folders, current state, tests, known issues, how to push, owner preferences). The project now lives on D: (moved off OneDrive on 28 November 2026).

**World v7 (27 November 2026, folder `lowlight_island-v7`, branch `world-v7`). Read WORLD-V7.md first.** The island comes from `world/generator/worldgen.gd`, a Rust-style pipeline: island mask, regions, height, hydrology and topology on a 4 m grid.

* The island is about 2 km across.
* Land mix: 35% grassland, 30% forest, 10% wetland, 15% highland and 10% beach.
* island.gd keeps its old terrain functions as adapters over `gen`. `river_origin()` returns INF, so use `river_points()` for river positions.
* The generator also handles erosion (`carve_valleys`), stepped falls, fords, lake islands, deltas, and a coast that varies by region.
* `world/spawn_rules.gd` gives each plant family soft rules that `add_jungle_plant` obeys.
* `world/critters.gd` adds butterflies, fish and frogs.
* The night glow comes from moss patches in `terrain.gdshader` and the glow groups in `plant_karst_jungle`.
* Check with `world/generator/_t.gd -- <seed>` (stats and walkability) and `world/map_terrain.gd -- <seed>` (map).
* Speed pass and fixes (28 Nov): see the end of WORLD-V7.md and SPEED-PASS-NOTES.md. New since then:
  * `world/impostors.gd`: far-tree impostors.
  * `world/palette.gdshaderinc`: one grass palette for blades and ground.
  * `world/clouds.gdshaderinc`: cloud shadows (global `cloud_light`).
  * `world/waterfall.gdshader`: waterfall sheets.
  * `"plants"` reach per preset in ui/settings.gd.
* The older notes below describe the world this version replaced.

**World update (27 November 2026, this folder `lowlight_island-world`, branch `world-update`).** The original `../lowlight_island` is the previous version, untouched. Goal: the look of the owner's Avatar: Frontiers of Pandora reference shots. Owner's decisions:

* Each island is a karst core with plains and a coast.
* Balanced mix: about 40% karst jungle, 25% grassland, 15% highlands, 20% coast.
* CC0 photo textures.
* A new island every run, about 1.2 km.
* Towers 60–120 m.
* Plains mix short meadow with tall grass.
* Medium favours long views and haze.
* Highlands walkable except at real cliff edges.
* Mixed coasts.
* Wetland valleys.
* All colour accents, massed naturally.
* Story sites kept and refitted to the land.

What is built:

* Look:
  * `world/detail.gdshaderinc` shares the Poly Haven textures (`world/textures`, see CREDITS.md) through `[shader_globals]`.
  * `terrain.gdshader` uses them only where each layer shows, with normal maps within 90 m.
  * `world/limestone.gdshader` and `surface.gdshader` carry the rock and bark detail.
  * `dress_flora_materials()` applies photo bark and stone to the baked models and leaf backlight to their foliage.
  * Lighting: AgX tone mapping, aerial-perspective and sun-scatter fog, and thin height fog.
  * Volumetric fog was tried and dropped: it darkened the far sea seen through the water, and it is too costly.
* Terrain: `karst_lift()` in `elevation()`.
  * Flat-topped mesas 30–60 m, some with a second tier, in a karst region in the middle of the island.
  * Mesa edges are cliffs or walkable ramps (`ramp_noise`).
  * Mesas are kept off rivers, lakes, the crash site, plains, the gorge, the waterfall shelf and the coast.
  * `world/map_terrain.gd` draws a quick top-down map without building the world.
  * `karst.place_karst` builds 4–7 towers of 60–120 m with limestone and a 2.5 km reach, and `place_sea_stacks()` 3–6 stacks in the shallows.
* Water: `plan_cascades()` and `build_cascades()` add 3–6 waterfalls off mesa cliffs, each with a plunge pool. Pools are carved in `elevation()` by `cascade_pool()`. They are type POOL in `water.body_at` and the water map, and count in `freshwater_distance`. A clearing is reserved round each one.
* Forest:
  * `grow_continuous_forest` covers the whole island; `forest_cut` is at the 36th percentile.
  * Batched gap fillers make a closed canopy: young trees, tree ferns, palms, bamboo and young habitat trees.
  * Mossy fallen trunks, and moss curtains or root veils on forest trees.
  * Larger colour drifts. Shore bands of plume grass and purple ferns, and orange fans standing in the shallows.
  * Tall plains grass in bands; you can hide in it (`tall_grass` cells in `foliage_hidden`).
* Far forest: `build_far_forest()` turns every tree with a distant model into merged crown blobs per 64 m cell (`world/far_canopy.gdshader`), from the preset's `far` distance (90/120/170/220 m) out to 2.6 km. The batched fillers hand over at 100 m. Tree shadows come from the coarse model, drawn as a shadow-only stand-in.
* Presets: Medium uses FXAA instead of MSAA, no SSAO, and an 80 m shadow reach.
* Checks:
  * `world/capture_look.gd` writes the review views and a contact sheet to `world/review/look/<name>/`. The views are stream, forest, marsh, overlook, lagoon, night, aerial, plain, cascade and valley.
  * `world/profile_parts.gd` switches parts off to see what costs the frame rate.
  * After this work, `test-expedition` passes 57/57 and `test-water` passes 23/23. The full suite has not been re-run yet.
* Speed on the RTX 2060 at 1080p, Medium: Crash 85, Jungle 80, Lake 125 (before the world update: about 100, 101, 107). The remaining cost is about 30,000 drawable objects to cull; merging batches belongs to phase 7.
* Owner's playtest feedback, and the fixes made:
  * The previous ground and grass were better. `terrain.gdshader` and `grass.gdshader` are the previous version's again. They keep only the photo limestone on steep ground, plus a dark mud bed under lakes and marshes; the pale bed lit by moonlight made ugly night water.
  * Tone mapping is linear again (AgX washed out the old ground colours).
  * Plankton glow is cut to 15% in fresh water.
  * Far crowns are lumpier and lower, and the waterfall sheet starts at the lip.
  * Photo leaves. `world/bake_leaves.gd` gives every Foliage surface in `flora/*.res` its own leaf coordinates and saves the models: UV runs across the blade and stalk to tip, UV2 is (random, width/length). The model levels of detail are dropped there, because they read back unusable. `habitat_wind.gdshader` is now the leaf shader for all foliage, using the CC0 ambientCG LeafSet022 (broad) and LeafSet013 (slim) atlases in `world/textures/leaves_*.png`, with leaf rectangles in `leaves.json`. Rerun the bake after any flora rebake.
  * Getting stuck:
    * Boulders, towers, stacks and ecosystem rocks use convex collision. The hollow trimesh let you end up inside them. Logs, palms and the fall cliff keep trimesh.
    * `island.unstick()` frees a player boxed in on at least 6 of 8 sides after 1.2 s of no progress.
    * `scripted_move` lets tests walk the player.
    * `world/checks/test-stuck.gd` walks the player and lists every place they get wedged.

**Ground, grass and new flora (27 November 2026, second world-update pass, owner's choices).** The look is inspired by the Isle's ground and grass.

Grass:
* Mixed by place: short carpet near water, trails and hilltops; knee-to-waist grass on slopes and plains.
* The forest floor is a herb carpet with grass mixed in, and worn trails.
* About 45 m of real grass on Medium, blending into grass-coloured ground.
* Grass is looks only and does not hide you (the plains tall-grass hiding was removed).
* It bends round the player and creatures.

`world/grass.gd` and `world/grass.gdshader`:
* Three instanced layers follow the player: near grass, outer grass and herbs. The GPU places them from two baked island maps, `grass_height` and `grass_mask` (r grass, g tall, b herbs, a trail). Both are global shader textures.
* `terrain.gdshader` reads the mask for the sward colour and the bare trails.
* Blades come from ambientCG Foliage001/006/008, herbs from LeafSet022 (`world/bake_leaves.gd -- <zips folder> --atlases`). Rectangles are in `leaves.json`.
* The reach per preset is `grass` in ui/settings.gd: 30, 45, 65 and 85 m.

Terrain and the ripple fix:
* Rolling ground is `roll_noise` / `roll_mask_noise` in `elevation()`. It is kept flat along rivers and the gorge.
* Ripple simulation bug fixed: the buffers began with undefined memory, which showed as white foam round the player. `ripple_sim.gdshader` `reset` now clears them for the first steps.

New flora (`world/make_flora.gd` builds them in code, `world/preview_flora.gd` shows a gallery):
* 11 trees in `NEW_TREES`. Seven are climbable: Moss Titan, Cloud Crown A/B, Terrace Tree, Bonsai Cedar, Shelf Giant and Strangler Fig; the rest are palms and mangrove.
* Four fillers in `NEW_FILLERS`: tree ferns and bamboo.
* The Arch Root, placed by `place_arch_roots()`.
* 20 plants in `NEW_PLANTS`. They feed `NEW_FLOOR`, `NEW_COLOUR` and `NEW_BANK`.
* Crowns are leafy spray cards: `leaves_spray.png`, made by `bake_leaves.gd -- --sprays`, and shown when UV2.y > 2.5 in `habitat_wind.gdshader`.
* `tree_kinds()` is the species list. `new_tree_for()` chooses a new tree by habitat for half the forest, so they replace old trees rather than add to them.
* The new trees collide as smooth skeleton tubes (`skeleton_collision`).

Checks:
* `world/checks/test-new-trees.gd`: every species planted; climb and descend the climbable ones.
* `world/checks/test-stuck.gd`: no longer starts inside trunks.
* Story 57/57.
* Medium on the RTX 2060: crash 74, lake 99.

**Water update (from 28 November 2026). Read WATER-PLAN.md first.** The owner's decisions there override older notes below:

* The six-minute rescue is **removed**. The Expedition is the game: Play.cmd, no mode switch.
* The renderer is **Forward+**.
* Water is a refuge from land creatures.
* World sounds are allowed (CC0).
* The target is 60 fps on a GTX 1650 at the Medium preset.

Phase 0 is done:

* `ui/settings.gd` is the pause menu, with presets, sensitivity, volume and FPS display (F3).
* `world/profile_expedition.gd` measures the presets in a window.
* `island.story_enabled` (off in the forest walk) replaces the old mode flags.
* The rescue's radio, dock and battery are gone. Their positions (`field`, `radio`, `dock`, `tree`, `cave`) remain generator anchors until phase 1 rebuilds the island.
* The fuel can sets `carrying` (slower, hop only, no sprinting or tree climbing).

Phases 2 and 3 are done (see WATER-PLAN.md).

* `world/water.gd` is the single source for water: `body_at`, `surface_at`, `depth_at`, `too_deep` and flow. Swimming, currents, the refuge and the breath meter all go through it.
* Its wave constants must match `water_common.gdshaderinc`.
* `island.elevation` calls `water.shape_seabed`: the deep shelf and the showcase lagoon.
* Global shader parameters are declared in project.godot `[shader_globals]` and set from `update_light` and `water._process`.
* `world/floaters.gd` holds the buoyant bodies and the raft. Its `action`, `label` and `interact` run ahead of the story's.
* `world/reef.gd` builds the coral.
* Check with `world/checks/test-water.gd`. Review with `world/capture_water.gd`.
* In capture scripts that use the player's camera, move the player first and then the camera; the camera rides on the player.

**Expedition mode (27 November 2026).** `story/expedition.gd` adds "The Last Signal" (story stages 1 and 2 in STORY.md) as a separate mode: Expedition.cmd passes `-- --expedition`, and X on the title screen toggles it. The mode is a static var on island.gd, so R keeps it. island.gd only hooks in when `story != null`, so the six-minute rescue and its checks are unchanged. The hooks:

* `story.plan()` runs after `place_karst()` and reserves sites through `karst.reserve`/`tree_sites`.
* `story.build()` runs at the end of `build_world()`, and `story.populate()` runs after the population is set up.
* `story.action()`, `story.interact()` and `story.label()` run ahead of the usual actions.
* `story.step()` runs in `step_world`.
* The HUD gets an objective with guidance, plus extra lines.
* `foliage_hidden()` counts the cabin as cover.
* `indoor` dims the ambient light in the mine and the cabin.
* The clock runs at `EXPEDITION_PACE` and wraps at `NIGHT-2` back to `FIRST_DAWN`. The sun, moon and glow match there.

Check with `world/checks/test-expedition.gd`, and review the sites with `world/capture_expedition.gd`.

Stages 3–5 (STORY.md) are split into three modules, each `setup(game, story)` and driven from expedition.gd:

* `story/threats.gd`: island alert, hunters, lighthouse siege, flares, Mire Stalkers, Canopy Gliders, the Lowlight.
* `story/weather.gd`: storms, lightning, flash flood, landslides, fog, blood moon, tides.
* `story/sites.gd`: shipwreck, sunken plane, village, watchtower, sinkhole.

Their island.gd hooks:

* `weather_dim`, `fog_extra`, `moon_tint`, `flash` in `update_light`.
* `sea_offset` in the sea fall-off check.
* `story.speed_factor()` and `story.heavy()` in movement.
* `alert_boost()`, which population.gd's `noticing()` multiplies by.
* Keys 1, 2, H.
* `static var resume` and C on the title screen.

Saves and lore go to `user://`. Tests point `expedition.gd`'s static `save_path` and `lore_path` at test files so a real save is never touched. `world/checks/test-expedition-threats.gd` runs with the full population and covers stages 3–5. Co-op is not built.

**v4 update.** Read README.md for the current playable version. The 64 new environment models are integrated. The v3 handoff below records earlier work.

# Lowlight Island | Claude project handoff

Updated 19 November 2026. Work in this folder to change the playable game. The owner wants a first-person island escape game that friends can eventually beat together in about six hours. The working build today is a complete **solo, six-minute escape prototype**. Preserve that playable loop when developing a requested feature. Read the current scripts before changing behavior. This handoff records decisions and context; it does not authorize implementing the whole roadmap at once.

## Open and run

- The active project for this version is `outputs/LowlightIsland-v2`. It uses **Godot 4.5.1, GDScript, and the Compatibility renderer** on Windows. Unreal and a Claude-driven Unreal workflow were discussed. The playable island in this folder is Godot.
- Double-click `Play.cmd` to launch fullscreen. It finds the portable engine under `../../work/godot/` or uses the `GODOT_EXE` environment variable. The project also opens through `project.godot`. Game code and assets can be edited from VS Code or Claude Desktop’s Code tab.
- Open the workspace two levels above this file when a task needs the game, original model generator, and test scripts together. Paths below are relative to this file unless specified otherwise.
- `../ForestStudy-v2/` is the standalone model gallery for this version. Its launcher is `View Models.cmd`. It has orbit, zoom, daylight/moonlight, and a first-person canopy walk. Gameplay edits belong here in LowlightIsland. When working alongside Codex, read the latest on-disk files before editing.

## Playable loop and controls

| Elapsed time | What players experience |
|---|---|
| 0–32 s | Click to begin at the crash in darkness. A creature patrols the clearing. Face the hanging roots for the rainforest; the open ground leads toward the objective. |
| 32–145 s | First dawn, daylight, then dusk. Collect wood, scout shelters, and move the battery. |
| 145–245 s | The second night. Continue the rescue objective or hide, relocate, and use a decoy. |
| 245–365 s | The pickup window opens at the second dawn. A powered radio and boarding at the dock complete the run. The deadline or a creature catching the player ends it. |

The battery starts in the clearing. Carry it to the radio mast, power the radio, then reach the dock. Carrying it prevents sprinting and climbing. It can be set down and recovered. A new run generates a fresh island.

| Input | Action |
|---|---|
| Mouse / WASD / Shift | Look, move, sprint using stamina |
| C / F / G | Toggle crouch, toggle flashlight, throw a night decoy (v2: decoy moved from Q to G) |
| Space | v2: jump (`JUMP`, a smaller `JUMP_CARRYING` hop with the battery) |
| E | Context action: gather, carry, install, drop, climb, descend, use a door, place a screen, or board |
| Q / V | v2: Q climbs to the higher fork (near the trunk; was Space); V builds a small platform where you stand for two planks |
| B / T / E | Preview a one-plank lookout screen, rotate, then place it at a valid aimed location on dry ground or a platform |
| Esc / F11 / R | Pause and release mouse, toggle fullscreen, generate a new island after the results screen |

## Stealth, climbing, and shelter

- **Hiding drives the game.** The creature is a threatening humanoid. It checks distance, facing, stance, light, and line of sight. The flashlight helps navigation and increases exposure. Sprinting and moving through the swamp can draw investigation. A decoy can draw a searching patrol away.
- Crouch in a bush, tall grass, reeds, or on a leafy perch. An exposed treehouse balcony is dangerous. The player can watch through a gap or behind a screen; height alone offers no guarantee. A creature that witnesses a climb can pursue the player to a lower deck or the upper canopy.
- Substantial trees use climb anchors and perches. Trees under **5 m** are too small to climb. The landmark tree has a ladder and deck. The cave has a usable interior and a buildable door that can be breached. Solid rocks, walls, and screens should block movement or sight according to their role.
- **Creature howls are the only audible game sound.** Hearing is also a gameplay system. Maintain visual cues and stealth behavior when game audio is muted.
- Future stealth ideas include true prone crawling, evidence accumulating near repeatedly occupied shelters, a short rest under watch, traps and temporary distractions, repairable defenses, player-built ladders, trunk entrances on selected trees, and alternate exits. Let a patrol discover evidence locally and give the crew a chance to react. These ideas go beyond the current crouch, cover, door, and pursuit systems.

## World layout and traversal

The island is about **420 m across**. It currently uses a finite polar terrain mesh, a randomized world axis, seeded terrain noise, variable vegetation, and landmark placement rules. Several landmark relationships and biome positions remain structured. The long-term goal is a genuinely different geography and route choice on each new game.

- Open grassland provides long, dangerous sightlines and fast travel. A central corridor keeps the battery route possible on foot. Keep open land broad and readable.
- Rainforest belts near the crash combine giant trees, understory, hanging roots, and ground plants. Preserve room to weave through them. A solid canopy trunk connects two climbable giants as an optional route.
- Two swamps have reeds, shallow water, and heavier fog. Two flowing streams drain toward the coast and can be waded across.
- Three major rock escarpments have a steep fractured face, mineral seams, fallen rock at the foot, and a gentler rear approach the player can walk up. The owner prefers broad lowlands over frequent small hills. Keep caves enterable and solid rock impassable.
- Preserve clear space for the crash, cave mouth, radio, treehouse ladder, river crossings, and dock. Generating more trees must account for their roots and the player's collision capsule as well as trunk spacing.

## Visual direction — Canopy Realism

**Walk the Canopy in ForestStudy is the visual reference for the whole game.** The desired look is natural forms with clean silhouettes, matte materials, restrained surface grain, and soft shading. A folded leaf should read as a three-dimensional leaf at arm’s length, visibly attached to its twig. Overlapping sprays and the layers between foreground, canopy, and mist create depth. Apply the same visual language to rocks, caves, shelters, creatures, and water while preserving the colors and visibility appropriate to each biome.

- Draw on the Avatar-inspired references for buttressed giants, banyans, fern crowns, hanging vines, occasional shelf fungi, and layered vegetation. Keep flowers and pink growth sparse on trunks. Favor moss, algae-green bark streaks, subdued mineral bands, and plants on wet banks.
- Use moving sun and moon, white daylight clouds, warmer low sunlight, lower night visibility, and readable moonlight across open ground. Keep light and shadow movement smooth. The water uses ripples, current, shallow edges, and sky or bank reflections.
- The game has **480** drifting light motes spread along the crash trail, battery route, landmarks, jungle and wet banks. They fade in over roughly 18 seconds after the later night begins, fade out before dawn, and disappear in daylight. The opening night already has visible motes.
- Optimize against the playable scene. Reuse model resources and materials, batch repeated grass and leaves, simplify distant foliage, and profile the crash site, forest, and swamp with the camera at player height. Earlier benchmarks used an RTX 2060 at 1080p on individual generated islands. Measure a new change on comparable views before making a performance claim.

### Models and the latest root fix

| Original model | Role |
|---|---|
| Shelfwood | Tall canopy tree, compact buttresses, occasional shelves |
| Veil Banyan | Broad crown and hanging aerial roots |
| Crown Fern | Multi-stem tree with a fern crown |
| Tide Fern | Dense understory and cover |
| Amethyst Rosette | Broad-leaved accent on the forest floor |
| Lantern Shelves | Small groups of shelf fungi |
| Canopy Crossing | Solid, walkable trunk linking tree canopies |
| Curtain Vine | Drapes along branches and the crossing |
| Lantern Orchid | Occasional flowers along wet banks |
| Young Shelfwood | 4.6 m sapling filling gaps in jungle patches; below the climb threshold |
| Arch Palm | Leaning 8.4 m palm at jungle edges; solid trunk, not climbable |
| Elephant Ear | Waist-to-head-high broad leaves; counts as cover |
| Creeper Mat | Low ground cover; the only plant allowed on jungle trails |

### Dense jungle patches (v2 copy only)

This folder (`LowlightIsland-v2`) is the owner's working copy; `../LowlightIsland` is the untouched original. `build_jungle()` adds randomly sized and counted dense patches per seed (lushness varies a lot between islands), inspired by the ForestStudy Mixed grove: layered giants, a packed mid canopy, palms at edges, saplings in gaps, vines between crowns, a dense floor batched as MultiMesh per 28 m cell, and natural trails where only creepers grow. Each larger patch gets 1–2 walkable Canopy Crossings via `add_crossing()`, anchored on Shelfwoods turned with `add_tree(..., facing)`. Bridges keep clear of each other and of standing trees along the whole span, and `crossing_clear()` sweeps a player capsule along each planned span against the anchor giants' branches before building it. Patches stay clear of landmarks and the first grove tree. The four new models come from `../../work/forest-models-v2.cjs --new-only` (writes to `../ForestStudy-v2/models`) and `../../work/bake-canopy-v2.gd` (run with `--path` set to this folder). `../../work/test-jungle-v2.gd` reports patch variety and walks every jungle crossing. Under the joined canopy (`canopy_cover()`, eased into `canopy_shade` in `_process`), `update_light` dims sun, moon and ambient light, tints them green and thickens the haze; `update_creature` cuts sight range by 42% there (15% with the flashlight on). Creature patrol and chase are unchanged. `../../work/test-canopy-stealth-v2.gd` checks that a creature 15 m away spots the player in the open but not deep in the jungle. The smoke test's "aim and place a screen" check fails about one run in six in the original game too; that flake predates the jungle.

### Free climbing on real branches (v2, stage A of 3)

The hand-added climbing limbs and their leaf tufts are gone. `forest-models-v2.cjs --skeletons` records each climbable species' trunk axis and 20 main branches into `flora/<kind>.skeleton.json` (the regenerated GLBs were verified byte-identical, so the skeleton matches the shipped meshes). Each Shelfwood/Veil Banyan of 5 m or more gets: an invisible flat footing shape along the trunk-side two thirds of every main branch (`footing_shape`), so big and medium branches are walkable while tips and side twigs keep only round bark collision; two forks (`TreePerch`) whose seats sit on real branches (`branch_perch`) with a hidden footpad; and climbing routes that wrap round the trunk (`trunk_at`, `trunk_arc`). E at the foot climbs to the low fork; from there the player walks freely. Q (near the trunk) climbs to the high fork; E (near the trunk) climbs down; Space jumps. Standing on any wood tagged `climbable` sets `perch` to that tree's nearest fork (`tree_perch_at`). A small step-up (`step_over_twig`) lifts the player over twigs crossing a branch. `refit_blocked_forks()` runs after the island is built and moves any seat that later trees grew into onto another branch. Hiding up a tree uses the crown's own foliage density around the head (`leaf_cover`, `LEAFY_COVER`). Bridge anchors (landmark, first grove tree, jungle `facing` trees) still use a computed high seat with a hidden pad until stage C. `../../work/test-branch-climb-v2.gd` checks settling, branch walking and the up/down cycle. Stage B is done: on ordinary trees `creature_branch_goal()` drives the pursuit (up the climbing side to the player's height, round the bark to their branch, out along it; back to the trunk for a different branch; down and give up when the player leaves the tree). The treehouse tree keeps the original pursuit. V builds a platform wherever the player stands up a tree (`platform_spot`, `branch_platforms`), not within 1.8 m of another; screens fit on any platform or the deck under both feet. `../../work/test-branch-pursuit-v2.gd` covers all of this.

Stage C is done: bridge anchors no longer use hidden pads. The crossing log runs into the crown opening right up to the bark (seat at bark + 0.8 m); `align_crossing_tree` now measures the opening from 1 m out, and `crossing_clear` samples every 0.3 m so thin branches can't slip between samples. Arch Palms of 5 m or more are climbable (`palm_perch`, skeleton from `forest-models-v2.cjs --palm-skeleton`, again verified byte-identical): one fork in the crown on a hidden pad, climbed up the side of the leaning trunk; palms have no `higher` fork. Climb and descent routes follow the bending trunk (`trunk_line`). Building an island takes about 5 s at startup (was 3.4 s). Tree LOD (`place_flora`): the coarse distant mesh now takes over at clamp(24×scale, 10, 30) m (was 13×scale, 5–17 m), with a 2 m hysteresis margin, and it casts shadows, so leaves and their shadows no longer pop beside the player up in the canopy. At 1080p on the RTX 2060 it ran at 113 fps in the densest jungle view and 170–200 fps elsewhere.

The last reported gameplay issue was floating trees and huge exposed roots blocking travel. Outer buttresses now taper underground close to the bole. Fewer banyan aerial roots reach the ground. `ground_surface_height()` interpolates the actual rendered and collidable terrain triangles. `rooted_height()` checks basal vertices across each rotated, scaled woody mesh; `add_tree()` uses the resulting transform for both the render mesh and woody collider. Unsuitable sloped sites can be skipped. Keep the climb entrance on the ground and the canopy crossing aligned with its tree perches. The latest grounding check sampled **1,912 trees across three generated islands** and walked a player through each tested giant's outer root zone without jumping.

## Where to make changes

| File or function | Responsibility |
|---|---|
| `project.godot`, `island.tscn`, `island.gd` | Project settings, main scene, runtime-generated game |
| `build_world`, `build_terrain`, `elevation`, `reserved_lowland`, `build_stream` | Island generation, clear routes, terrain and water geometry |
| `build_rainforest`, `place_flora`, `add_tree`, `rooted_height`, `add_tree_perches`, `dress_grove` | Forest placement, distance detail, physical tree placement, climb anchors, canopy crossing |
| `build_cliff_faces`, `add_talus`, `solid_rock` | Cliff appearance, rubble, rock collision |
| `action`, `interact`, `update_screen_preview`, `_physics_process` | Interactions, build placement, movement, phase changes |
| `update_creature`, `pursue_tree`, `creature_ground_step`, `foliage_hidden` | Detection, pursuit, navigation, cover |
| `update_light`, `build_motes`, `update_howl` | Day/night lighting, particle visibility, audio |
| `terrain.gdshader`, `surface.gdshader`, `water.gdshader`, `sky.gdshader`, `grass.gdshader`, `leaves.gdshader`, `motes.gdshader` | Materials for the corresponding environment features |
| `flora/*.res`, `weather_noise.res`, `audio/howl.wav` | Game-ready models, baked weather texture, howl |

**Asset pipeline.** Editable model geometry is generated by `../../work/forest-models.cjs`. Node writes the original GLBs to `../ForestStudy/models/`. Godot runs `../../work/bake-canopy.gd` to convert the GLBs to the game-ready meshes in `flora/`, including distant versions where applicable. A gallery-only change becomes visible in the game after baking and using the asset in the game scene. Review both near and distant models. Verify that a visual change to roots, rocks, perches, or bridge geometry still matches collision.

## Verification from this folder

PowerShell examples use the portable engine that ships alongside this workspace.

~~~powershell
$engine = "../../work/godot/Godot_v4.5.1-stable_win64_console.exe"
& $engine --headless --fixed-fps 60 --path . --script ../../work/smoke_island.gd
& $engine --headless --fixed-fps 60 --path . --script ../../work/check-tree-ground.gd
& $engine --headless --fixed-fps 60 --path . --script ../../work/test-island-bridge.gd
~~~

The smoke script exercises multiple generated islands, including terrain and solid rock, cave access, supplies, climbing, placement, creature pursuit, and escape. The ground and bridge scripts use player physics. Repeat seed-sensitive checks on several runs. Use `../../work/river-check.gd` for wading and the night fade; it also uses the renderer. The rendered checks `../../work/playable-canopy-check.gd` and `../../work/profile_island.gd` measure views in the running game. Read their output and exit status. For art, also inspect the actual scene from a player camera in both daylight and darkness.

## Full game direction and open work

**Campaign and story.** The desired finished experience is a roughly six-hour escape for 2–4 friends. Early discussions used a 15–20 minute slice to prove one loop. The current 365-second clock belongs to the solo prototype. Six-hour pacing, chapter count, progression, persistence, and save/resume design are open. The intent is to earn duration through new places, clues, changing routes, shelter decisions, and cooperative problems. Simply stretching the clock would leave long periods with nothing to decide.

The story proposal opens with a storm bringing down a charter plane. An abandoned lighthouse flashes three times. A keeper’s log warns survivors to stay below the windows after dark; damage near a floodlight teaches what the creatures follow. The keeper moved rescue equipment after losing the dock. Notes, sketches, and landmarks can reveal the route while the crew scavenges its way toward a working transmitter. The keeper’s fate can remain uncertain. The existing game implements the crash, battery, radio, and boat loop. The lighthouse mystery and keeper’s narrative are design material for expansion.

**Replayability.** Generate islands that change where the crew explores, which shelter makes sense, and how it carries an objective home. A fuller generator would vary coastlines, regions, clue and supply placement, and shelter approaches, then validate player and battery routes before accepting a world. Test with repeatable seeds, multiple viable approaches to the radio, and clear landings for any planned alternate exits.

**Co-op proposal.** Godot high-level multiplayer with ENet and a player host is the earlier architecture proposal. Start with two local clients and a private direct-address LAN session; expand to four after the shared loop works. The host should own accepted world data, clock, inventory, battery ownership, structure state, detection, and extraction. Clients send movement and interaction intent. Proposed later features include down/revive, safe battery drops, reconnecting to a slot, map pings, and results showing who escaped. The present build is single-player.

**Player roles and combat.** The interesting choices are who carries the battery, scouts, builds, watches the patrol, or spends a decoy. A short stamina-costing defensive shove was proposed for a future iteration. Weapons, permanent character classes, traits, hunger meters, and large crafting trees remain optional ideas. The established fantasy is surviving through concealment and cooperation.

## Working agreement

Use the owner's Ponytail coding rules. Make the smallest correct change, reuse native Godot features and existing helpers first, preserve validation and error handling, protect accessibility and data, and trace the actual flow before editing. Respect the zero-budget tooling preference. Test through the normal game entry point and keep the current design decisions intact when implementing an unrelated request.

The earlier long-form proposal is in `../LOWLIGHT_ISLAND.md`. Use it for story, co-op, and design exploration. Later owner decisions documented here take precedence on opening at night, the six-hour campaign goal, Canopy Realism, howl-only audio, the small-tree climbing exception, aimed screen placement, and the low, grounded roots.

## River collection and island layouts (v2)

Each new run chooses a lake basin, pond wetland, gorge, or open grassland. Basin positions and sizes drive the terrain, water, reeds and stream outlets. Gorge islands feed one stream from an elevated basin over a drop. The six-minute rescue route and landmark crossing remain in place. Dawn has warm backlight, midday shade has more fill, and open ground receives stronger moonlight than the jungle floor.

The gallery and game include 30 river-forest models. Umbrella Fig, Tiered Copperwood and Leaning River Myrtle use branch routes recorded from their geometry. Crest Palm has a single crown landing. Bamboo is vegetation. Habitat plants share batched meshes. Cliff rubble uses the new stone models. Palm planting reserves crown clearance, and branch ownership checks the supporting collider where crowns overlap.

Regenerate only this collection with `node work/forest-models-v2.cjs --river-only` from the workspace, then run the v2 bake from the game folder with `--script ../../work/bake-canopy-v2.gd -- --river-only`. The older `--new-only` selection includes Arch Palm and Young Shelfwood. The new selection bypasses those models. `work/test-landscapes-v2.gd` checks the four landscape types and new tree landings; pass `-- --pictures` on a graphical run for player-height lighting captures.

### Opening view and canopy light

The crash trail frames an Umbrella Fig with bamboo and layered understory. The rainforest belts and jungle mid-canopy now use the river collection, with grasses along open routes and weathered rock shelves on dry ground. Low sunlight reveals soft sun-aligned shafts in canopy openings. Night motes are drawn in one batch and fade before dawn. Run work/test-crash-visuals-v2.gd to check the opening composition and lighting phases.

### Coastal island preview

Open `../ForestStudy-v2/View Models.cmd` and select **Walk the coastal island**. The standalone seeded world has a forest trail, river crossing, climbing approach to a coastal overlook, and two islets reached over shoals. Across the river, a small basin contains ground-level night flora. Use **N** for day or night and the seed field to revisit an island. The gallery's coastal selector opens each of the 23 coastal models individually. Regenerate this collection with `node work/forest-models-v2.cjs --coast-only` from the workspace. All 23 coastal models are now baked into the playable v2. Bake them from the game folder with `--script ../../work/bake-canopy-v2.gd -- --coast-only`. The four coastal trees have fitted climbing routes and separate distant meshes.

### Larger playable islands

Each seed builds roughly 1.2 km of mainland, with irregular headlands, narrow necks, offshore islets joined by shallow shoals, upland ridges, forest groves, grassland and a lake outlet. The six-minute rescue occupies a shorter route near the crash. Terrain, tree roots, coastal rock, waterways and crossings share the generated geography. The suspended rock is excluded. Run `../../work/test-open-world-v2.gd` with Godot to check three seeds for span, models, shoal depth, and a player-capsule walk from crash to boarding. The test advances the clock at the dock to check the dawn interaction.

The standalone coastal preview now varies headlands, ridgelines, grassy lake or pond basins, and forest density by seed. Map / walk switches between the overhead island view and the current player position. Dense stands can join figs using their recorded branch joints. The preview walk check visits the bank, returns to the woods, then crosses the river and continues to the overlook and both islets. The six-seed comparison is in ../ForestStudy-v2/Island geography review.jpg.

## Creatures (v3 only)

`LowlightIsland-v3` is a copy of v2 with three rigged, animated creature types; v2 is unchanged. Everything lives in `creatures/`:

| File | Role |
|---|---|
| `creature_kit.gd`, `build_creatures.gd` | Build `Hollow.scn`, `Veilcap.scn`, `Thornback.scn` in code: a skeleton with world-aligned rest bones plus one skinned mesh (lofted tubes and ellipsoids, envelope weights). Shader `creature.gdshader`: vertex colour, rest-pose skin detail, alpha 0 mottled / 0.1 clean / above 0.1 luminous, `glow` 0 by day to 1 at night. |
| `animate_creatures.gd` | Builds `<Name>_anims.res` (Hollow: idle walk run scan listen pounce howl climb break_door kill; Veilcap: dormant wake idle walk flinch spore_burst root_snare kill; Thornback: idle walk look_around sleep wake charge ram_warning ram stun swipe smash kill). Rotation tracks by bone name only, so a replacement mesh on the same skeleton reuses them. Trunk bones are authored +X = lean forward. |
| `MODEL-SWAP-SPEC.md`, `templates/`, `export_templates.gd` | Rules and rigged GLB templates for replacing the models with more realistic ones. |
| `population.gd` | Every creature except the crash-site Hollow: spawning by region (Hollows on open ground in two night waves, Veilcap clusters in jungle and by marshes, Thornback territories at ridges, the lake outlet, the gorge pool and big jungle patches), behaviour, at most two chasers, a 20 s calm-down after a chase, distance tiers (full AI under 80 m, 5 Hz to 250 m, asleep beyond). |
| `test_creatures.gd` | Population size, Hollow movement-only sight, F9, Veilcap ground sense and spores, Thornback charge stun, tree ram, kill. |
| `preview_*.gd`, `capture_ingame.gd` | Turnarounds, pose sheets and in-game pictures into `previews/`. |

In `island.gd`, the crash-site creature keeps its original AI and full tree climbing but shows the Hollow model and plays its clips (`creature_anim`). `catch_player()` ends the run immediately (tests read `ended` and "caught" at once) and the kill plays afterwards while the camera turns to the creature. New player effects: `spore_time` (glow, seen farther, no stamina regen, water washes it off), `snare_time` (half speed), `tree_rammed()` (below 10 m a ram throws a standing player out unless crouched near the trunk). **F9 is a test-only invisibility toggle**; remove it with the HUD line and controls hint before release. Only the crash-site Hollow climbs; other Hollows wait at the foot of the tree. Fall damage does not exist yet.

The older v2 checks stage one creature and one player; the population can legitimately interrupt them (a Thornback ram, another Hollow). Run them with `LOWLIGHT_SOLO_CREATURE=1` set, which leaves only the crash-site Hollow. Rebuild the creatures with `--script creatures/build_creatures.gd`, then `creatures/animate_creatures.gd`, both headless from this folder.

## Habitat forest (merged into v3 from the ChatGPT build, 19 November 2026)

v3's world comes from the ChatGPT forest build (`C:/Users/Uer/Documents/Codex/2026-11-19/new-chat-4`), with the creatures re-wired on top. The pre-merge v3 is kept in `../LowlightIsland-v3-premerge`. That build added 48 habitat models (6 climbable trees, 9 shrubs, 9 ground/host plants, each with a "- spreading" twin), 2 m terrain tiles with matching collision and root sampling, a seed-specific forest mask with a connected dry-cell forest walk, distant crown proxies (`canopy_horizon` group), `habitat_wind.gdshader` and `waterfall_mist.gdshader`, and `Forest-Walk.cmd`. Its generator and bake scripts and its own tests live in that build's `work/` folder (`forest-models-v2.cjs --habitat-only`, `bake-canopy-v2.gd -- --habitat-only`, `test-habitat-pack-v2.gd`, `test-forest-walk-v2.gd`, `test-forest-metrics-v2.gd`, and an updated `test-jump-lod-v2.gd` that skips the crown proxies; use that copy).

## Karst jungle world (v3)

Target look: the "Insane Open World" Frontiers of Pandora free roam (`WORLD-REFERENCE-VIDEO.md`); the diagnosis of the old world is `WORLD-DIAGNOSIS.md`. Models still to be made by ChatGPT are listed with exact names in `MODEL-LIST.md`.

| Piece | Where |
|---|---|
| Landmark towers, boulders, cobbles, bedded cliff walls, limestone blocks on near-vertical cliffs | `world/karst.gd` (built in code; material `world/limestone.gdshader`, beds drawn in world height so neighbouring rocks line up). Owner's choice after playtesting: only **2–4 landmark towers** per island (forest edges or uplands, 160 m apart; no domes or outcrops), rock blocks only where a slope is about 58° or steeper and continues to both sides (`skin_steep`), and `terrain.gdshader` paints bare rock only above about 50°. `place_karst()` runs right after `build_terrain()` and reserves each footprint in `tree_sites` and `karst.in_rock()`, which `add_tree`, `add_jungle_tree`, `add_jungle_plant` and `vegetation_ground` respect. |
| Land mix and open plains | Forest planting is the ChatGPT build's own (`grow_continuous_forest`, unchanged). `forest_cut` is fixed at the 45th percentile, so about 55% of land is forest. 2–3 open **plains** (radius 45–150 m, `plains`, `plain_weight`) are cut out of the forest mask on fairly level mainland beyond the rescue area; they keep only a few lone trees and a scatter of mossy boulders. |
| Fireflies and night specks | 480 fireflies (`build_motes`, `motes.gdshader`): warm yellow-green, slow drift and blink, placed in open air over trails, water and clearings (`open_air`), fading out beyond 18–35 m. The "lights on plants" the owner saw were mostly shimmer on very thin foliage: Needle Cushion's needles caught moonlight individually and flickered with the wind. Needle Cushion is out of the palettes and the ground mix, the habitat foliage flutter is gentler (`habitat_wind.gdshader`), and MSAA is 4x. |
| Ground | `terrain.gdshader` uses the earlier build's ground colours with patchy dry/lush variation; `add_grass` places about 1.5x more grass, more of it under forest. |
| Mountains you can climb | The range rises over ~115 m on its front and its ledges are soft steps (`elevation`, `u_far>160`), the lake outlet gorge sides widen with height, and `player.floor_max_angle` is 48°. On three seeds about 87–91% of land above 15 m is walkable; the rest are real cliffs. |
| Tree and plant variety | `grow_continuous_forest` picks 55% of trees from `MIXED_TREES` (every climbable model) instead of the habitat's few families; `habitat_plant` picks 35% of ground plants from `ALL_GROUND`. |
| Waterfall on every island | `fall_height` 7.5–10.5 m. The second marsh sits on an upland shelf (`plateau_weight`), walkable from the sides and the crash side; the stream drops over `build_fall_cliff()` (cliff with a notch) into `plunge_pool` (carved in `elevation`, own water disc, boulder rim). |
| Irregular lake shores | `shore_scale(i, angle)` in `elevation` and `swamp_weight`; `water.gdshader` repeats it (`shore_phase`, `shore_wander`). |
| Clear water, cobble banks, mossy ground | `water.gdshader` (clearer, greener), `terrain.gdshader` (moss floor, cobble/gravel band at the waterline, tan limestone on steep ground). `karst.dress_water()` adds cobble beds, pebble beaches, boulders and slabs along streams, the outlet and shores; fords, river crossings, the dock and the forest walk stay open (`karst.keep_open`). |
| Banks, groves, colour, glow | `plant_karst_jungle`: planted stream and shore banks, lily pads, bamboo groves, colour beds (`ACCENTS`), night-glowing groups (`GLOWING`, also along the forest walk), ferns round every rock. |
| Model slots | `MODEL_SLOTS` maps MODEL-LIST names to existing stand-ins. A baked `flora/<exact name>.res` replaces its stand-in automatically (`slot()`); rock models from the list are not wired yet (rocks are still the code-built kit). |
| Night | No bloom and no added glowing-plant groups: in playtesting both made flickering specks on leaves and bushes (bloom on sky gaps between swaying leaves; the stand-in glow models are clusters of tiny glowing buds). The ChatGPT build's single night grove is unchanged. The glowing jungle waits for the glow models in MODEL-LIST.md. |

Review pictures: `world/capture_world.gd` (windowed, seed as argument) writes Waterfall, Tower, Stream, Lake, Forest, Night, Plain, Overview and Map views to `world/review/<seed>/`. Run every check with `world/run_checks.ps1` (writes `world/checks.log`). Not done yet: a second waterfall/gorge set piece, model-based rocks, fauna, and a frame-rate measurement on the GTX 1650.

## From the old README (versions 4 and 5)

### Lowlight Island v5

Forest-Walk.cmd opens exploration. The v5 island distributes fireflies and small luminous colonies across walkable regions, lights the ground near emissive plants, mixes adjacent tree families, and keeps winding routes open on the rear shoulders of ridges.

### Lowlight Island v4

**Forest-Walk.cmd** opens daytime exploration on seed 1057. Use **1** for the forest interior, **2** for the river, **3** for the glow grove and **N** for day or night. Both launchers look for a portable Godot 4.5.1 at `engine/Godot.exe` (not stored in the repository because it exceeds GitHub's file size limit; download it from godotengine.org) or use the `GODOT_EXE` environment variable. The project also opens in Godot 4.5.1 through project.godot.

#### Ecosystem rules

* Use locally dominant plants in irregular patches. Shade pockets carry broad leaves, moss and quiet ground cover. Sunny gaps favor grasses and occasional flowers. Rocky ground gets litter, fractured chips and low shrubs. Two broadened Needle Cushion variants occupy small rocky pockets.
* Follow the actual terrain height at the waterline. Group wet pebbles and flat stones with gaps of exposed mud. Plant fiddleheads and low ferns at the edge, broad leaves higher up, then tree ferns, palms and figs beyond. Some bends open into gravel or a plain.
* Place fallen wood where the ground can support its length. Fit limestone to the waterfall, cliff and pool. Keep fords, the dock, the rescue corridor and walking trails available. Place understory on trail shoulders and position vines from branch coordinates.
* Concentrate glowing plants around mature host trees near the night grove. The established light cycle drives their emission and the island retains its drifting fireflies.
* Batch small plants and rocks spatially. The new catalogue includes 32 distant meshes. Use detailed geometry near the player and reduced silhouettes beyond it. Substantial trunks, logs and limestone provide collision. Both new giant fan palm forms have crown landings.

#### Files

The playable scene is island.tscn. The new placement and habitat rules are in world/ecosystem.gd, with bank and forest batching in island.gd and landmark placement in world/karst.gd. The 64 additions and their 32 distant alternatives are baked into flora and listed in flora/ecosystem.json. The three creature rigs and animations are in creatures. The earlier design documents describe the project's history. See this file first for v4 integration status.
