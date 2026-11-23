# Lowlight Island — project handoff
19 November 2026 · Windows · Godot 4.5.1 · GDScript · Compatibility renderer

## Start here in a new project

Lowlight Island v2 is a playable solo survival game with a six-minute rescue loop on a procedurally generated island about 1.2 km across. The latest development decision was **to keep the large continuous forest redesign as a design brief**. The playable build still generates relatively small dense groves. The owner tried it and described the result as individual tree and plant models standing next to one another. Showing that all species spawned did not answer that feedback.

Carry this document and the actual game files into the new workspace. Keep the following folder relationship if you want the existing launchers, generator and tests to work. Paths below are relative to the workspace root. The previous root was C:/Users/Uer/Documents/Codex/2026-11-15/giv.

| Bring along | Purpose |
|---|---|
| outputs/LowlightIsland-v2/ | Playable project, scenes, shaders, audio, baked models, climbing data, Play.cmd and CLAUDE.md |
| outputs/ForestStudy-v2/ | Individual model gallery, editable generated GLBs, manifests, walkable seeded preview and visual comparisons |
| work/ | Generator and bake scripts, regression checks and the portable engine under work/godot/ |
| outputs/LOWLIGHT_ISLAND.md | Original full-game proposal. A copy of its text is included below. |

Open the v2 project.godot in Godot 4.5.1 and press F5, or run Play.cmd. For the individual models and walkable preview use ForestStudy-v2/View Models.cmd. The game already contains the baked assets. The model-generation and bake steps are for asset development.

The owner identified the GitHub repository as [kesavakrishna/lowlight_island](https://github.com/kesavakrishna/lowlight_island). The recorded results below refer to the local v2 build. Check the checkout and commit before assuming a newly cloned copy contains that build or these notes.

## Latest forest design decisions

**Scale and distribution.** Generate large, contiguous forest regions across roughly half the island, often around 50–60%. Treat percentages as flexible, seed-dependent shares of the whole island. One forest might occupy 40% on one seed. Another seed could have three forests at roughly 20% each. Favor at least one substantial forest per map. A river or small clearing can interrupt the canopy and still belong to the same forest when trees resume across it. Small groves in open grasslands are part of grassland acreage. Count ponds, lakes and rivers within their surrounding regions when budgeting the landscape.

**Depth at walking speed.** A winding ground route through the largest forest should take more than three minutes at ordinary walking speed, roughly 850 m of travel at the current 4.7 m/s. This is a route-length target. The island itself measures about 1.2 km across. Give that journey terrain to traverse and a genuinely deep interior where turning around reveals forest in every direction.

**Daytime appearance.** The primary reference shows a small person beneath high, asymmetric limbs spanning between immense trunks. There is open space under the branches, sunlight in gaps between crowns, and vegetation at several distances. Give the eye a close leaf edge or textured trunk, a middle layer of branches and saplings, and more crowns fading into haze beyond. Attach moss to upper wood, ferns and rosettes to forks, and hanging growth to visible supports. Reserve strong flower colors for occasional accents. The second reference shows dark trunks framing a brighter opening. Use that mood for occasional sheltered pockets within a predominantly bright, high canopy.

**Movement and orientation.** Players can usually weave through trunks and ferns off-trail. Root buttresses taper into the ground and climb approaches stay accessible. Curving terrain, overlapping foliage and scarce ground-level landmarks should make it easy to lose one's bearings. Climbing can reveal a ridge, river bend or clearing for orientation. In old-growth stands, several substantial walkable limbs can connect trees before a gap brings the player down again. Footing should match the visible wood.

**Rescue pacing.** Give the player continuous overhead canopy early on the normal rescue route and then a readable way back to open ground. The longest interior crossing is optional exploration. Keep the battery route possible on foot within the current rescue window.

**Review before calling this done.** Compare several seeds. Measure connected forest coverage independently of grassland groves. Record an uninterrupted player-height walk from open grassland through the edge into deep forest. Leave the trail, turn a full circle, look up, climb, and check what landmarks become visible. Time a winding interior crossing and check ground traversal, canopy crossings, rescue timing, and frame rate in the densest view. Review the same route in daylight and darkness. A top-down map is useful for acreage, while the walk establishes the player's experience.

The proposed implementation touches build_world(), build_jungle(), plant_outer_island(), grow_jungle() and canopy_cover() in island.gd, with verification in work/test-open-world-v2.gd and notes in CLAUDE.md. The owner selected **design brief only** when asked to approve that work. Discuss the plan and get an explicit OK before editing.

## Island and lighting direction

Use all of the landscape references as inspiration across seeds. Vary the coastline, major land shapes, bays, peninsulas and the orientation of watercourses. The nine hand-drawn island outlines illustrate the desired range. Give some islands many grassy ponds and narrow streams, others a dominant lake and broad forest river. Waterfalls are occasional where flowing water crosses a drop. Let a river open the view between two forests, with a narrow walkable bank, then increasingly dense growth inland. Keep broad grassy valleys with grasses, stones and small groves. Use steep cliff faces, a skyline ridge and gentler approaches around or behind them. Reachable offshore islets can use shallow shoals.

Apply Canopy Realism throughout. Strong warm backlight at dawn, soft readable shade by midday, cool moonlit clearings and dark forest interiors are the established lighting goals. Flying lights become frequent along routes at night and fade before dawn. Rare extraordinary night groves may feature luminous plants. The owner rejected the suspended rock model everywhere, including future generated maps.

## Playable baseline and evidence

The game opens at night at a crash site. The player collects a battery, carries it to the radio, powers the radio, and boards at the dock after the second dawn. There is climbing on substantial trees, branch footing and platforms, canopy bridges, a treehouse, cave shelter, screen placement, concealment, creature pursuit, jumping, and a night decoy. Controls, costs, timing and the relevant code are recorded in the engineering appendix below.

The local three-seed check recorded these results. Walking time covers the crash, battery, radio and dock with player collision enabled. The test then advanced the clock to verify boarding at dawn.

| Seed | Measured span | Rescue walking time | Coastal models present |
|---|---:|---:|---:|
| 1057 | 1,155 m | 85.4 s | 23/23 |
| 80313 | 1,195 m | 96.9 s | 23/23 |
| 92745 | 1,150 m | 93.9 s | 23/23 |

All eight required checks passed in the previous local build. World generation took about 14–15 seconds on the machine used for that graphical review. The playable screenshots are in outputs/ForestStudy-v2/Playable island review.jpg. The gallery preview has a separate Island geography review.jpg. The owner found the playable forests too small and visually disconnected despite those passing checks.

## Asset inventory

The base forest kit includes Shelfwood, Veil Banyan, Crown Fern, Tide Fern, Amethyst Rosette, Lantern Shelves, Canopy Crossing, Curtain Vine, Lantern Orchid, Young Shelfwood, Arch Palm, Elephant Ear and Creeper Mat. The following inventories come from the v2 gallery manifests.

### river collection (30 models)

Umbrella Fig, Tiered Copperwood, Leaning River Myrtle, Crest Palm, Giant Reed Bamboo, Brush Bamboo, Meadow Hairgrass, Rose Plume Grass, Bronze Seed Sedge, Marsh Rush, Silver Bank Grass, Forest Carpet, River Elephant Ear, Copper Bromeliad, Violet Shieldleaf, Lime Strapleaf, Blue Ripple Lily, Sword Fern, Bank Maidenhair, Tower Fern, Bedded Cliff Face, Moss Table Ledge, Fractured Twin Block, River Stair Outcrop, Shale Overhang, Waterworn Boulder, Mossback Boulder, Ford Stepping Slab, River Gravel Fan, Broken Talus

### coast collection (23 models)

Wave-cut Sea Arch, Split Sea Stack, Undercut Headland, Tidal Rock Shelf, Shoal Ridge, Tide-pool Rim, Stilt-root Mangrove, Windswept Coastal Tree, Forked Rainforest Giant, Salt Palm, Fallen Trunk Crossing, Braided Canopy Limb, Hanging Fern Basket, Trailing Moss Curtain, Branch Rosette, Understory Fan Palm, Tidal Sedge, Floating Leaf Raft, Hanging Lantern Fungus, Luminous Shelf Fan, Blue Bud Colony, Amber Cup Cluster, Hanging Root Veil


## Working agreement and checks

Edit only outputs/LowlightIsland-v2, outputs/ForestStudy-v2 and work scripts whose filenames include -v2. Protect the original game, gallery, forest-models.cjs and bake-canopy.gd. Read the v2 CLAUDE.md fully, trace the functions and callers, present the file/function plan and wait for approval. The owner prefers clickable multiple-choice questions for design decisions. Use the smallest correct change, existing helpers and native Godot features. Preserve input validation, error handling and the existing gameplay mechanics.

New models belong in work/forest-models-v2.cjs with a collection-specific generation option that leaves prior models intact. Bake with work/bake-canopy-v2.gd into the playable flora folder. Never regenerate Shelfwood, Veil Banyan, Arch Palm or Young Shelfwood. Preserve mesh and skeleton alignment. Lighting changes belong in update_light() and/or sky.gdshader. Keep creature detection behavior intact. Add a short note to CLAUDE.md after an approved change.

Run these checks from outputs/LowlightIsland-v2. Inspect PASS/FAIL output and exit codes. A historically intermittent smoke check is “aim and place a screen on a branch platform.” Investigate any new regression.

~~~powershell
$engine = "../../work/godot/Godot_v4.5.1-stable_win64_console.exe"
$checks = @(
    "smoke_island", "test-branch-climb-v2", "test-branch-pursuit-v2",
    "test-jungle-v2", "test-canopy-stealth-v2", "test-jump-lod-v2",
    "test-island-bridge", "check-tree-ground"
)
foreach ($check in $checks) {
    & $engine --headless --fixed-fps 60 --path . --script "../../work/$check.gd"
    Write-Output "$check exit $LASTEXITCODE"
}
~~~

Use work/test-open-world-v2.gd for seeded world and rescue checks. The three-minute forest walk is a future acceptance check.

## Longer-term game direction

The long-term ambition is a roughly six-hour escape experience for 2–4 friends. Co-op, campaign chapters, player recovery, progression, saving, and the main-menu/new-game/continue experience are future design work. The current game launches into the solo crash sequence. Agree on the scope of those systems separately before implementing them.

## Source appendices

These are historical project documents included for portability. The latest decisions and measured build status above take precedence. In particular, earlier references to a 420 m island, original folder names, previous decoy or jump bindings, and old model regeneration commands describe earlier builds. Use the v2-only working agreement above.

## Appendix A — existing engineering handoff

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


## Appendix B — original game design and build brief

# Lowlight Island — Game Design and Build Brief

This is the design reference for building **Lowlight Island** with Claude Code. Implement it in playable milestones. The complete v1 scope is below. Treat example timings and balancing suggestions as starting points to playtest, and keep deferred ideas out of the first release.

## 1. The game

Lowlight Island is a **first-person 3D online co-op survival horror game for 2–4 friends**. Aim for grounded, modest-detail environments and flashlight-driven horror inspired by Phasmophobia. The crew crashes on an unfamiliar island and must get off it. By day, players scout terrain, read clues, gather wood, build shelter, and recover the battery needed to call for rescue. At dusk, creatures emerge from underground. They see exposed players and bright lights, investigate noises, and can follow traces to places the crew has occupied. They climb trees and break into shelters. At dawn, the crew must reach the rescue boat.

The signature moment comes just before sunset. One friend thinks the team can still reach the radio, another wants to barricade the cave, and the player carrying the battery knows they can't climb to the canopy with it. Make all three positions reasonable. During the night, reward players for reading the danger, preparing an exit, and helping each other improvise when a plan goes wrong.

**v1:** One complete run with one day, one night, and a short dawn extraction phase. Aim for **15–20 minutes** after tuning. Each new run generates a new island. Start testing with two players and a small area, then support up to four for the complete release. Target a native Windows build with keyboard and mouse first. Use first person so players can peek from a cave, crawl at grass height, and look down from a treehouse. Give camera shake a setting and let players adjust mouse sensitivity and field of view.

## 2. Story and delivery

A storm forces the crew's charter plane down on a remote island. An abandoned lighthouse flashes three times as the survivors leave the wreck. At the keeper's cottage, a logbook warns: “If you see the lamp flash after dark, get below the windows.” The keeper learned that the creatures emerge at dusk and track steady light. After losing the main dock, she moved the rescue transmitter to a tidal cave and wired it to signal ships. Her log ends partway through the repairs.

For v1, use the **radio shed** as the playable transmitter site and an **old dock** as the pickup point. The lighthouse, cottage, and tidal transmitter can appear in notes or scenery as scope allows. A later version can turn the keeper's full route into a longer story. Keep her fate unresolved in v1.

Tell the story through things players can use. A keeper's note can explain why covering a window matters. A broken floodlight and gouges in the wood can hint at what light attracts. A sketch at the wreck points to the live battery location on that seed. Show the active objective clearly even if the crew skips optional notes. Keep the opening short enough to rematch without friction.

## 3. Match flow and escape

| Phase | What happens | Decision to preserve |
|---|---|---|
| Lobby | A host opens a private session, friends join by address in v1, and the host starts with 2–4 players. | Get into a run quickly. |
| Daylight | Spawn at the crash with a rough map, a battery clue, and access to a limited supply of wood. Scout, salvage, build, and carry the battery to the radio. | Take the direct route or spend time finding a safer crossing, more wood, or a fallback shelter. |
| Dusk | The sun and shared clock warn the crew. Creatures emerge as night starts. | Push on or commit to a hiding place while there is time to prepare. |
| Night | Continue the objective when safe, listen for patrols, rest, relocate, and help stranded teammates. | Trust the current shelter a little longer or leave while the escape route is still clear. |
| Dawn | If the crew called ahead, the boat arrives at dawn. If they haven't called, they can still do it in the morning, with a short deadline to complete the call and board. | Get everyone aboard or leave while at least one player can still escape. |

The required objective chain is **crash → battery → radio shed → dock**. Installing the battery powers the radio, then a player uses the radio to call for pickup. Use a clearly shown end to the dawn window so the run can't stall indefinitely. Boarding with at least one player counts as a crew win. The results screen shows who escaped and offers a rematch with a fresh seed. If everyone is down at once, or the pickup window closes and nobody escaped, the run ends in a loss.

The terrain, not an unrelated hunger or crafting timer, should make players feel pressed for time. Give them enough daylight to make meaningful progress and reach cover on a direct route. Extra salvage and safer approaches can cost time. Night should still contain decisions, even after a good shelter is built.

## 4. Procedurally generated island

**Generate the actual land and biome layout anew for every normal start and rematch.** Earlier ideas about rotating several authored maps or rearranging fixed areas were superseded. A seed can be replayed intentionally for debugging and playtests. Reuse hand-drawn assets and landmark structures while generating the coastline, terrain regions, routes, shelters, and landmark positions around them.

### Generation pipeline

1. **Build the land.** Use a seeded random generator and low-frequency elevation variation with a falloff toward the edges. Form a main island surrounded by water. Use connected ridges, valleys, and broad flats so the result reads as geography rather than scattered terrain tiles. Make open land wide enough to feel exposed and forests deep enough to change navigation.
2. **Assign biomes.** Use elevation and moisture to create large, mostly contiguous regions. Include open grassland, dense forest, mountains, and swamp in normal v1 worlds, with coast around the island. Vary their size, shape, and positions. Leave walkable corridors through dense vegetation.
3. **Add routes and cover.** Use passes through mountain ridges, dry banks and crossings through swamps, climbable trees, patches of tall grass and bushes, rocks, fallen trunks, and caves along cliff edges. Optional blocked or flooded shortcuts must be visible before players commit and must leave viable routes around them. Designate valid build slots and safe rope landings as part of shelter placement.
4. **Place readable landmarks.** Put the crash and old dock on usable coastline. Place a radio shed on a ridge or another suitable plot with enough room for approaches. Choose a battery site from viable generated spots, such as a beached skiff or salvage near a distinctive tree. Put supplies and a matching battery clue at the wreck. Generate landmarks people can describe to each other.
5. **Validate before spawning.** Check a walkable route from the crash to the battery, from the battery to the radio, and from the radio to the dock. Use carrying restrictions and terrain speeds for the leg that requires the battery. Check that a reasonable direct route allows meaningful progress and access to shelter before dusk. Keep two materially different approaches to the radio viable. Make sure caves have reachable entrances, the rope lands on traversable ground, and objective sites and drops never depend on climbing or crossing impassable terrain. Reject bad seeds before the crew spawns. Use a bounded number of attempts and surface a retry if generation fails.

| Biome | Gameplay |
|---|---|
| **Open grassland** | Fast ground with long sightlines and gaps between cover. Tall grass and fallen logs are valuable during a crossing. |
| **Dense forest** | Short sightlines, many climbable trees, bushes, and breaks in line of sight. Players can lose a creature quickly or get surprised at close range. |
| **Mountains** | Ridges help players orient themselves. Cliffs block movement and sight. Caves, ledges, and narrow passes create strong shelters and risky bottlenecks. |
| **Swamp** | Shallow water makes travel slower and louder. Dry banks and reed beds give a longer but quieter route. Deep water blocks travel. |
| **Coast** | Open beaches offer fast travel, while dunes, wreckage, and grass provide occasional concealment. The coast anchors the crash and escape. |

The server generates one complete world for each room and sends the accepted world data to all clients. Keep the world size small enough for the match length and expand visual scale through broad regions. Start with a seed preview that shows colored terrain, objectives, shelter locations, route checks, and estimated travel times. Inspect a range of seeds, including ones with terrain that could cut a route in two. Show a rough starting sketch in play, with known objectives and landmarks revealed as the group finds them. Support silent map pings for **hold**, **move**, and **danger here**.

Generate a finite height grid and convert it into continuous 3D terrain meshes in sections. Shape slopes, ridges, and cliffs with believable silhouettes and use terrain material changes to make biomes legible. Use separate cave scenes at cliff edges with actual interior space. The height grid is the source for generation and route checks, but the traversability check must also account for height differences, collision, and blocked paths in the placed 3D scenes. Keep terrain fixed during play and allow construction at shelter slots. Mining, deformable voxels, and infinite streaming are outside v1.

## 5. Movement, carry limits, and supplies

- **Movement:** Walk, sprint, crouch, go prone, and climb. Sprint spends stamina and is louder than walking. Crouching or going prone makes sense near cover. Allow a player to sprint behind an obstacle, drop prone, and crawl into grass without a clumsy interaction sequence.
- **Inventory:** Start with two small tool slots and a separate carry state for the radio battery. Store wood as a simple tracked resource so construction doesn't compete with both tool slots. Make small item and wood availability tunable. Put enough wood near the wreck for an early build choice and spare supplies farther out.
- **Heavy battery:** The carrier cannot sprint or climb. They can put the battery down quickly or hand it off by dropping it for a teammate. A valid drop lands on reachable ground and remains findable. If the carrier goes down, drop the battery where the crew can get it back. Keep one authoritative battery state from spawn to pickup, drop, and installation.
- **Rest:** Let players take a short rest in a dark shelter to recover stamina while someone else keeps watch. An emergency branch perch is for concealment and gives no special rest benefit. Avoid forcing everyone to sleep through the night.

## 6. Hiding and creature behavior

Ship **one creature type**. Start with one individual in the first scene. Use additional patrols in the full island only if playtesting shows they add pressure without making escapes unreadable.

| Cue | Creature response | Player response |
|---|---|---|
| **Sight or bright light** | A visible player triggers pursuit. A visible light draws the creature to its source. If it sees someone enter a cave or climb a tree, remember that entrance or trunk and commit to checking or breaching it. | Shutter the lantern, use terrain to break sight, then change direction before entering a hide. |
| **Sound** | Investigates footsteps, splashes, branches, building, or a noisemaker at the source. A second sound nearby can prolong or focus the search. | Wait quietly, move during an opening, or send it toward a decoy. A creature that still sees a player keeps pursuing. |
| **Traces** | Finds fresh trails when a patrol passes close enough, follows them, and checks likely hiding places. Repeated approaches and multiple occupants build more traces. Quiet occupation builds them slowly, and they fade when the site is vacant. | Avoid reusing the same approach, choose a sheltered spot away from patrols, or leave while it is still checking. |

Use readable states: **patrol → investigate → search → chase or breach**. A creature can go straight to chase or climb on confirmed sight. On lost sight, search from the last known position before resuming patrol. A trace or an empty ladder is reason to investigate, while direct sight of an entry, strong evidence during the search, or a branch shaking above an investigating creature can trigger a committed climb. Keep traces local and tunable. A creature needs to encounter evidence. A well-chosen shelter can last the full night, and lingering increases risk without forcing an automatic breach at a fixed time.

| Hide | Strength | How it fails |
|---|---|---|
| **Prone in tall grass** | Lets you crawl between patches when a patrol looks away. | Close movement rustles. A creature can check the patch if it saw you enter. |
| **Bush** | Conceals a still player from several directions. | Entry and exit shake the leaves. A nearby searching creature can inspect it. |
| **Rock or fallen trunk** | Quickly breaks line of sight. | Protects from one direction. The creature can circle it. |
| **Tree perch or canopy** | Gets players out of a passing creature's direct path. | Movement shakes branches. A witnessed climb points the creature to the trunk. |
| **Built shelter** | Conceals a group, offers a place to rest, and buys time against a breach. | Evidence can draw the creature to the site. Cover degrades if attacked. |

In first person, terrain and walls naturally block the view. Use server-side 3D sight checks from the creature's eye position to player exposure points, taking stance, authored grass or bush cover, and visible light into account. Use simple, explicit light detection rules so changing a graphics setting doesn't change stealth. Keep nearby terrain and cover readable after dark. Concealment feedback should say whether cover applies without promising safety from a search. Give distinct cues for passing footsteps, changes in the search, bark scraping, a door under pressure, and the final moments before a breach. Pair critical audio cues with a visible directional cue or animation. Let friends use their own voice chat. Only in-game actions affect creature hearing.

## 7. Trees, shelters, and building

**Every tree is climbable.** Some trees have an obvious hand-climb entrance such as a low branch, forked root, or rough section of trunk. A player can attempt a climb from any accessible side. Tree shape determines how far they can get by hand. A built ladder can reach the top of **any** tree from a usable base position. Only sufficiently sturdy trees support permanent built platforms.

| Tree type | Hand climb | Ladder |
|---|---|---|
| Low branches | Quick scramble to a lower perch. | Opens a route to the canopy. |
| Rough trunk | Reaches the canopy, with more time and stamina than a ladder. | Gives the crew a quicker shared route. |
| Tall bare trunk | Can grab and climb partway, with no lower perch to stay on. | Reaches the canopy for temporary hiding. |

Trees have real 3D height. Keep climbs manageable with authored anchors for **ground, lower perch when present, and canopy**. Move players and creatures along short, authored paths between anchors. Each spawned tree uses a reusable model with handhold positions, ladder placements, a trunk route for the creature, and a deck socket for sturdy variants. Use separate trunk, canopy, and deck pieces. A platform at the canopy adds room for two to rest or watch. A rope exit requires a valid landing away from the trunk. A creature climbs the trunk independently of any ladder, so removing or pulling up a ladder, if added later, can't make a tree safe. From below it can scrape the bark, shake the deck, reach an exposed player, or attack an upgrade. Give the crew time to commit to the rope, a lower branch where available, or another exit after the first clear warning.

**Caves** conceal light and break sight. A shallow cave gives a view of the approach. A deep cave hides lamps better but restricts your view outside. Put a door at a short entrance and allow an inner low wall in valid slots. Some sites have a second crawl exit. Keep that exit usable on foot while restricting the bulky battery if the passage is too narrow. A one-exit cave is a real risk, so give its occupants time to read the breach and options such as moving behind the inner wall, sending a decoy, or slipping by after a shove.

| Build piece | Purpose | Tradeoff |
|---|---|---|
| **Ladder** | Reaches the canopy on any tree. | Costs wood and placement time. A patrol can stop to investigate it. |
| **Tree platform** | Adds a place for two to rest and scout at a sturdy tree. | Exposed from some angles until screened. Can be damaged. |
| **Screen** | Blocks sight and light in one direction. | Other angles can still expose players. A torn screen leaks light. |
| **Rope exit** | Gives occupants a fast way down away from the trunk. | Uses resources and needs a clear landing. |
| **Cave door** | Conceals the entrance when closed and delays a breach. | Opening it makes noise. Damage reduces how long it can hold. |
| **Low wooden wall** | Hides crouched players and catches sight through a breached door. | Creatures can see standing players over it or break it during a breach. |

Build at fixed slots for v1. Preview what a placement covers, require a valid spot and available wood, and make placement take a short, readable amount of time. A structure that delays a creature should show **intact, damaged, and broken** states. Preserve concealment on a cracked closed door if it still covers the opening. Show torn screens and unstable platforms clearly. Keep repairs cheaper than replacing the piece. For the first pass, use simple damage stages and allow blocking or concealment to change only at defined stages.

## 8. Tools, fighting, and recovery

- **Shuttered lantern:** Helps with navigation and scouting. The visible light can attract creatures. Allow fast shuttering while moving.
- **Throwable noisemaker:** Pulls a searching creature toward the sound. It can create a short window to reach the grass or move a downed friend. It won't reliably cancel confirmed pursuit or a climb the creature has committed to.
- **Shove:** Your one close-range defense. It makes a creature recoil briefly and costs most of your stamina. Tune the recovery so a player cannot hold a doorway indefinitely by repeatedly shoving. Use it to get past or rescue someone. Creatures have no killable combat loop in v1.
- **Down and revive:** A creature that catches a player downs them. A teammate can revive them once there's an opening. If left downed overnight, that player returns at dawn near the last occupied shelter or a safe fallback if at least one teammate survived. Leave dropped gear where it fell. Keep player positions and item drops valid even during a climb or breach.
- **Reconnect:** Give a disconnected player a short opportunity to rejoin their existing slot using a reconnect token. Preserve the slot's server state and inventory, with the avatar still subject to the match. Validate the token and room membership on the server.

Example: the crew sets up a screened platform above a patch of grass. The battery is stashed below because the carrier can't climb with it. A late teammate is spotted climbing, and the creature goes straight for the trunk. One player takes the rope into the grass, another waits for a clear chance to retrieve the battery, and a third throws a decoy to distract a searching patrol that hasn't seen them. They can abandon the battery for the moment if the route to it is compromised. The breach changes the plan and leaves the crew with choices.

## 9. Technology and multiplayer architecture

Build a native 3D desktop game with **Godot 4 and GDScript**. Prototype lighting in **Forward+** and profile on the weakest available playtest PC before committing to the effects budget. Keep one Godot project that can run as a player client, a host who also plays, or a headless server if remote tests need one. [Godot renderer comparison](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html)

| Part | Choice |
|---|---|
| Engine and game code | **Godot 4 + GDScript**. Use Godot's 3D physics, rendering, audio, and UI. Start with `CharacterBody3D` for movement and simple collision shapes for players, props, and shelters. [Godot](https://godotengine.org/) |
| Coding | **VS Code + the official Godot extension**, with Claude Code working in the same project folder. Use VS Code for GDScript, generator code, tests, and project files. Use the Godot editor for visual scene layout, collision previews, lighting, and animation. [External editor setup](https://docs.godotengine.org/en/stable/tutorials/editor/external_editor.html) |
| Multiplayer | **Godot's high-level multiplayer API + ENet**. Begin with direct IP and port. The host runs the authoritative simulation. [Godot multiplayer](https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html) |
| World data | A seeded GDScript terrain generator and reusable Godot scenes for trees, caves, and landmarks. Use a top-down grid for generation and path validation, then instantiate 3D geometry and collision. |
| Storage | Run state lives in server memory. A server restart ends active matches. Seed replay recreates the world layout for debugging. |

Keep the project in one repository. Keep world generation independent of rendering so it can run in headless tests. Use typed inputs and a fixed simulation step. Clients send input or action intent. The host validates it and owns player positions, stamina, climb state, timers, detection, structures, inventory, rescue, and results. Interpolate remote movement as needed. Sync the accepted world data and current match state to reconnecting players. For creature movement, start with ground waypoints or the validated walkable grid, and handle climbing and breaching with explicit traversal points. Never let a client award itself an item, place a structure through a wall, act for another player, or advance a match phase.

Keep tuned settings in one obvious place. Use shared terrain classifications for collision, movement cost, and route validation. Keep visibility distinct from collision, and separate authored art layers from gameplay markers for sight blockers, cover, build slots, climb positions, and exits. Use simple debug overlays during development to show what the creature can see, the last known target, and a build slot's coverage.

Run two local game instances first, then test on two computers on the same Wi-Fi. Remote friends need a reachable UDP host. Use an available private network, a forwarded game port where feasible, or a reachable headless server. A short join code alone cannot connect peers across the internet. Ship Host and Join by Address for the first build. Add shareable room codes only if you choose infrastructure that can resolve them to a reachable host. Preserve private access separately from reconnect tokens. Hosting may cost money. Avoid accounts, persistent profiles, and public matchmaking in v1. [Godot command line and headless options](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html)

## 10. Asset production on a zero tooling budget

Start with primitive placeholders in Godot. For finished assets, use modest geometry, believable proportions, and a small set of shared materials for soil, rock, bark, wet ground, and worn wood. Put finer surface detail in textures. Prioritize what a light reveals at arm's length: tree bark, the cave entrance, a damaged door, the player's tool, and the creature's silhouette.

- **Make modular pieces in Godot first.** Build a tree from a trunk and canopy, a platform from boards, and a character from simple limb shapes. Use simple poses and keyframed movement for climbing and crouching. Make intact, damaged, and broken pieces visually distinct.
- **Use Blender only when a custom model needs it.** Blender is free. Export custom meshes as `.glb` and assemble their gameplay collision and attachment points in Godot. Track source and license information for borrowed models and sounds. [Blender](https://www.blender.org/)
- **Assemble reusable Godot scenes.** Create the crash, radio shed, dock, and cave from a small shared set of meshes. Add entrances, collision, interaction points, and clearance markers. Generate terrain in code. Use simple collision and batch repeated scenery when measured performance calls for it.
- **Record inexpensive sound effects.** Use a phone to record leaves rustling, wood scraping, a door rattling, and simple footfalls. Trim and edit in Audacity. Add ambience for the wind, water, and approaching night when the important cues are clear. Pair bark scrapes and breaches with visible feedback. [Audacity](https://www.audacityteam.org/faq/)

For the first art pass, make a ground palette for the five terrain types, a recognizable model for each tool and the battery, three variations of the climbable tree, and clear damage states for structures. Spend time on readability under dusk lighting before working on extra characters or decorative variants.

### Night lighting prototype

- **Portable light:** Give the existing shutterable light a flashlight-like beam using `SpotLight3D`. Let the center reach farther than the edge. Enable shadows so trunks, rocks, and closed doors stop the beam. Teammates should see where the light is pointed. The host checks visibility of the source or exposed spill at openings with gameplay raycasts. Graphics settings never change what creatures detect.
- **Darkness:** Use low ambient light and a dim directional moonlight outdoors. Keep minimum close-range silhouettes readable. Tune the cave interior separately so it feels sheltered and darker. Start with fixed exposure. Later, test a slow, bounded adjustment when a player enters darkness, inspired by Phasmophobia's eye adaptation. Exposure changes are cosmetic. [Godot environment settings](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html)
- **Fog and performance:** Use distance fog first. Try optional local volumetric fog in a swamp pocket or near a cave mouth. Limit shadow distance and the number of shadow-casting lights. Test with four lights turned on in the same clearing. Keep a lower preset that reduces fog and shadow cost while preserving the cues and basic beam occlusion. Generated worlds and player-built shelters rely on runtime lighting. Full-island light baking and real-time indirect lighting are outside the first pass. [Godot volumetric fog](https://docs.godotengine.org/en/stable/tutorials/3d/volumetric_fog.html)
- **Playtest:** Light one clearing with a tree, a patch of grass, and a cave door. Check that a player can find the rope with the light on, read nearby cover with it off, and tell when light leaks through a damaged shelter. Judge the look and frame rate at player eye level before building assets for the other biomes.

## 11. Implementation order for Claude Code

1. **Create the smallest connected test.** Build a 3D first-person test clearing with a tree, a cave, and grass. Run two Godot game instances locally with host-controlled movement, direct-address join, a shared clock, and placeholder geometry.
2. **Prove the night.** Add line of sight, lost-sight search, tall-grass hiding, a climbable tree, a rope, a cave door, and one creature that follows a witnessed climb. Add a decoy, a visible climb cue, and a clear breach window. Test whether a player can evade the creature, whether both clients agree on damage, and whether an unseen climb plays out differently from a witnessed one.
3. **Prove that seeds make new worlds.** Build the colored tile preview and route validator. Generate whole islands with all four core biomes and different coastlines and objectives. Add reusable landmarks and verify lots of seeds before spending time on art. The fixed test clearing can stay as a development fixture.
4. **Connect one full escape run.** Add gathering, battery carry and drop, radio activation, day and night pacing, dawn boarding, and win or loss. Have the host generate and share a fresh world when starting or rematching. Make shortcuts, route costs, and shelter placements matter to a crew carrying the battery.
5. **Finish the co-op systems.** Add all tree types and ladders, the remaining construction and damage states, trace-based investigations, shove, rest, down and revive, rejoin, silent pings, and rematch. Keep asset states aligned with the server's rules.
6. **Replace placeholders and playtest.** Add final core art and sound, teach the controls through the lobby and first run, test 2–4 players across separate devices, and tune travel, exposure, and night pressure. Fix objective and extraction blockers before polishing optional content.

Keep changes small and reuse platform features first. Preserve input validation, accessibility, readable failure states, and the ability to recover dropped objective items. Write focused tests for world generation and hard-to-reproduce multiplayer or objective regressions. Use hands-on playtests for tension and pacing.

## 12. v1 acceptance checks

- **Fresh world:** Starting a new run or rematch changes the layout, not just the positions of loot. Test several seeds and check that they change where players travel and spend the night. A replayed seed reproduces the same world layout.
- **Fair objective:** A crew can reach the battery, carry it to the radio without a climb, and reach the boat. A downed carrier, rough terrain, or a narrow entrance never leaves the battery permanently inaccessible. The game has a clear deadline and outcome.
- **Fair detection:** An unseen player in cover can let a patrol pass. A creature can follow a witnessed climb, investigate a lantern or a noise, and eventually find a frequently used shelter through nearby evidence. Players can read the difference between patrol, search, and imminent breach.
- **Useful shelters:** Every tree can be climbed at least partway by hand and all the way with a ladder. Only sturdy trees take a platform. A compromised platform with a rope offers a practical exit. A cave door shows damage and buys time. A missed build still leaves grass, bushes, and opportunistic perches useful.
- **Recoverable mistakes:** Test a witnessed climb, a breached cave door, a dropped battery, and a player briefly disconnecting. Each has a credible recovery when the rest of the crew acts in time. A fully downed crew can restart from results.
- **Complete session:** Two to four friends can open the desktop build, connect to the host, learn the controls and objective, see the shared time, call the boat, understand who escaped, and rematch without a developer explaining it. Verify LAN play and test the chosen remote connection method before a remote playtest. Critical creature cues also work with audio muted.
- **Reason to replay:** After a run, ask what players would do differently. Look for concrete answers such as taking the dry bank, putting the ladder up early, saving wood for the rope, or leaving the battery under cover before dark.

## 13. Ideas to defer

- A 25–35 minute mode with three or four nights, persistent shelter choices within a run, more of the keeper's story, and a longer coastal finale.
- A second escape route with a repairable fishing skiff. Gathering its parts changes the crew's route, and the engine attracts creatures during the launch.
- Additional creature types, richer tide changes, and more build parts, such as door braces or a timed decoy lamp. Add them when they create decisions the existing tools can't support.
- Player traits, permanent classes, weapon trees, hunger, extensive recipes, and free-form construction. v1 roles arise from who carries the battery, watches an entrance, builds, or spends the last decoy. Let player knowledge carry between runs.

## Island art and traversal preferences

Use sparse flying lights around marshes and damp forest, with a gradual fade after nightfall and complete darkness of the particles by sunrise. Favor moss, algae-green streaks, and weathered bark over pink trunk growth. Keep occasional flowers on the banks. Preserve open grassland beside dense forest, shallow flowing water, steep exposed cliff faces with grassy rear approaches, and a clear ground route between objectives. Canopy crossings provide an optional route. The current solo prototype island is 420 meters across.

## Canopy Realism

“Canopy Realism” is the project's name for the rendering style of the Walk the Canopy forest preview. When requested, use that preview as the visual reference for models, materials, and lighting across the island. Use natural forms with clean silhouettes, matte surfaces, restrained texture grain, and soft shading. On foliage, give individual leaves a visible fold and let overlapping sprays build depth. Apply the same treatment to rocks, structures, and other assets in their own biome palettes.
Canopy Realism is now the default direction for the whole playable game. The crash-site forest uses the original Forest Study species and canopy crossing.
