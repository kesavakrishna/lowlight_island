# World v7: the island generator, rebuilt

The v7 folder is a copy of `lowlight_island-world`, made on branch `world-v7`. The old analytic world was replaced: elevation formulas, landforms, swamps, the single stream, the outlet and the gorge. The new generator is a fixed pipeline, in the style of Rust's world generation, in [world/generator/worldgen.gd](world/generator/worldgen.gd). Story, grass, the far forest, karst rocks and sea water all run on top of it unchanged or through thin adapters.

## Owner decisions (November 2026)

The target look is Pandora / The Isle: big grasslands, rich forest, rivers across the map, and one art style.

| Question | Answer |
|---|---|
| Size | About 2 km across |
| Shape | One big island, plus a few small islets |
| Regions | Distinct regions with natural borders |
| Land mix | Grassland 35%, forest/jungle 30%, wetland 10%, highlands/rock 15%, beach/coast 10% |
| Terrain | Mixed by region: grassland gently rolling, forest in river valleys, highlands with plateaus, cliffs and a few karst towers, wetland flat and low |
| Rocks | Mossy outcrops and boulder clusters on the plains; pale layered limestone cliffs, plateaus and a few giant towers in the highlands; rocky river gorges with rapids, boulders in the water and stepped waterfalls; coastal shelves, sea stacks and headlands |
| Erosion | Light: rivers carve real valleys and gullies (10–20 s extra generation is acceptable) |
| Walkability | Walkable slopes with real cliffs: there is a walking route up every plateau, and true cliffs must be walked around or climbed with the grapple |
| Rivers | A network everywhere: 2–3 main rivers from the highlands to the sea, each fed by many streams |
| Depth | Mixed: streams knee-deep to wade, main rivers deep in the middle (swim, or find a ford or log bridge), pools under waterfalls |
| Water features | Lakes in basins (some with islands); waterfalls and stepped pools where rivers leave the highlands; swamp and marsh; sandy deltas, lagoons and reefs at the river mouths |
| Coast | Sandy beaches by grassland, mangroves by wetland, cliffs and sea stacks by highland, lagoons at river mouths |
| Art direction | Lush realism with alien accents, one consistent look |
| Grasslands | Isle plains: meadow carpet, knee-high grass, lone big trees, rock outcrops, flower drifts, streams |
| Forests | Layered by region: jungle valleys along the rivers, open woodland at plain edges, cloud forest up high, mangrove and swamp forest in wetlands |
| Night glow | Strong glow everywhere in the forests, from broad, stable glowing surfaces (no tiny specks, no bloom) |
| Ecosystem | Rust-style spawn rules per model (region, slope, height, wetness, shade, near water), natural clusters with soft edges |
| Wildlife | Ambient only: butterflies, glowing insects at night, frogs by water, fish in rivers |
| Speed | Beauty first; a speed pass comes later. Loading may take up to about 40 s |

### How rounds 3–5 are built

**Water network**
- The stream threshold is accumulation 80 (it was 180), which gives 80–100 rivers per island.
- Width runs from 2.4 m to 18 m. Depth runs from 0.4 m for streams to 3 m in the middle of main rivers.
- Every river deeper than 1.3 m gets two knee-deep fords, a third and two thirds of the way down (`r.fords`).

**Waterfalls**
- Where each of the three longest rivers leaves the highlands, it drops in three steps of 3.5, 3 and 3 m, 16 m apart, each with a pool below.

**Lakes**
- About 65% of the big lakes (120 cells or more) get a low island.
- No lake may form within 90 m of the crash. The crash site is a gentle 3 m rise, so water flows round it.

**Coast**
- `carve_deltas()` turns the mouth of each river 8 m wide or more into sand flats with braided channels the sea fills.
- Beach width follows the region behind it: 30–44 m by grassland, 18 m by forest, 8 m by wetland and 4 m by highland.
- One coastal region cell is always highland, a headland whose land drops to the sea at a slope of up to 1.6.
- Sea stacks prefer coasts within 90 m of highland (`karst.highland_near`).

**Mangroves**
- `plant_mangroves()` places up to 260 Stilt Mangroves in stands along wetland coasts and marsh pools.
- They may stand in shallow marsh or lake water, but never in a river.

**Forests and grasslands**
- `regional_cover` closes the canopy along rivers in the forest regions.
- `new_tree_for` picks mangroves in wetland and cloud forest species above 20 m.
- Every grassland cell gets 1–3 lone big trees (17–25 m), 3–6 flower drifts of Star Lily, Pink Bract Plant or Meadow Hairgrass, and a mossy outcrop (see round 2).

**Night glow**
- `terrain.gdshader` lights broad luminous moss patches on the forest floor, teal with violet drifts, scaled by `night_amount`.
- 340 glow groups grow across forest, wetland and highland: 1–3 Giant Glow Mushrooms ringed by Glow Fan Bromeliads and Magenta Glow Ferns.
- The fireflies now cover the whole island and are denser in forest and over marsh.

**Spawn rules**
- `world/spawn_rules.gd` maps plant families (by a word in the model's name) to soft rules for region, slope, height, distance to water and shade.
- `add_jungle_plant()` keeps each ground plant with a probability equal to its fitness, so every planting pass follows the same rules and keeps its own clusters.

**Critters**
- `world/critters.gd` adds butterflies over the grasslands (day only), up to 2,200 fish in rivers and lakes, and frogs on the banks.
- They are MultiMeshes per 128 m tile with 40–70 m visibility ranges, animated in their vertex shaders.

### How round 2 is built

- **Erosion.**
  - While a river is traced, it cuts down into the highlands, by 4–13 m depending on its size, which forms gorges.
  - `carve_valleys()` then builds a nearest-river field (two chamfer passes that carry the nearest river sample). Each valley rises from a flood plain at a slope set by the region: about 6° in grassland and wetland, about 11° in forest, and a 60° gorge wall in the highlands. A soft minimum rounds off the valley rims.
  - This step takes about 1.5 s.
- **Cliffs and routes.** Plateau risers are sharp (`smoothstep(0.93, 0.985)`) except where the ramp noise opens a walkable slope.
- **Waterfalls.** If the plateau risers produce fewer than three falls, the biggest rivers get a two-step fall partway down: 4 m, then 3.5 m, 24 m apart. The gorge below the fall follows from the drop.
  - `carve_fall()` keeps the rock up at the lip, leaves walls on both sides of the curtain and opens a pool below it.
  - Falls that a later river cut through are dropped.
  - `build_fresh_water()` draws a curved white curtain for each fall.
- **Rapids.** Flow speed grows with the river's gradient, up to 3 m/s. `karst.dress_water()` puts 1–3 boulders in the channel on steep reaches and in highland gorges, and scales the cobble beds and bank rocks to each river's width.
- **Towers.** There are 3–5 karst towers, placed only where the highland weight is above 0.45.
- **Plains.** Every grassland cell gets a mossy outcrop (2–4 big rocks of 2.8–5.2 m with a ring of smaller ones), with 80% chance, plus 3–6 lone boulders.
- **Coast.** The sea stacks are unchanged.
- **Trees.** No tree trunk is planted within 4.5 m of fresh water.

`world/generator/_t.gd -- <seed>` measures the result: generation time, land mix, falls, cliff cells, and how much of the land can be walked from the crash (slopes of 48° or less).

## Pipeline (`gen.build(seed)`)

Everything is on one 4 m grid: 640 × 640 cells, origin -1280 m. Hydrology runs on an 8 m grid.

1. **Island.** An irregular outline with radius about 840 m, plus noise and lobes for headlands and bays. Its centre is offset about 230 m, so the crash at the origin sits in the lowlands. There are 2 or 3 islets. The signed coast distance comes from a chamfer distance transform.
2. **Regions.** Voronoi cells about 150 m apart, with warped borders. Each cell is ranked by elevation, coast and noise scores, and regions are handed out to meet `MIX`. A beach band runs round the edge. The region weights are blurred, so neighbouring placers blend at borders.
3. **Height.** The terrain is shaped per region: rolling grassland, forest valleys, flat low wetland, and stepped highland plateaus with cliff risers. The coast shelves into the sea. The crash area is flattened within 60 m.
4. **Water.**
   - A priority flood with a binary heap, then D8 flow and accumulation.
   - Lakes form in hollows that are at least 2.5 m deep and 30 cells big.
   - Rivers form where accumulation is 180 or more. Each is traced to the sea or a lake, Chaikin-smoothed, and given monotonic levels.
   - A waterfall forms where the raw path drops 4 m or more, at least 60 m from the coast. `carve_fall` cuts a plunge pool.
   - Channels and lake beds are carved.
   - Wetland gets marsh pools.
   - Every island has one guaranteed **great lake** (level -0.23) in the lowlands, 260 m or more from the crash. The story uses it for the flooded lab.
   - Finally a distance-to-fresh-water field is computed.
5. **Topology.** Each cell gets a bitmask: ocean, beach, coast, river, lake, marsh, grass, forest, wetland, highland, cliff, steep and bank. Placers ask `gen.has(p, flag)`.

The queries are `height_at`, `coast_at`, `weight`, `water_level_at`, `water_kind_at`, `flow_at`, `fresh_distance_at`, `slope_at` and `has`. Each one samples bilinearly unless it is marked as a nearest-cell lookup.

## How island.gd uses it

- `generate_layout()` calls `gen.build(world_seed)` and derives the old layout variables from the result:
  - `swamps` and `basin_sizes` come from the lakes and marsh pools. The great lake is always last, as `lake_outlet`.
  - `plunge_pool` is the foot of the biggest waterfall.
  - `plains` come from the grassland seeds.
  - `landforms[7]` and `[8]` are the islets.
- `elevation()` is `gen.height_at` plus fine noise on dry ground. The coast still goes through `water.shape_seabed`, which keeps the showcase lagoon.
- `river_origin()` returns INF, which disables the old stream code. Rivers for gameplay come from `river_points(fractions, count)`, which returns points along the biggest rivers with y set to the water level. Fords, crossing logs, floaters and Mire Stalker homes use it.
- `build_terrain()` samples the generator arrays directly, which is fast. `build_fresh_water()` draws one water mesh per 128 m tile and per kind (lake, marsh, river). River vertex colours carry speed, white water and flow direction, and `water.gdshader` reads that direction.
- `water.body_at()` asks the generator first for fresh water, so swimming, currents and the refuge all work in the new rivers and lakes.
- Planting loops run over ±1100 m. `regional_cover` and `plain_weight` read the region weights.

## Tools

- `world/map_terrain.gd -- <seed>`: a top-down map of the generator alone, written to `world/review/map.png`. It runs in seconds.
- `world/generator/_t.gd`: generator timing and stats. `world/generator/_load.gd`: a full island load with site positions.
- Set `LOWLIGHT_TIMING=1` to print step timings during `build_world`.
- `world/capture_look.gd` now includes a Waterfall view.

## Known issues

- Load time is about 48 s (seed 1057, headless) against the owner's 40 s. The biggest steps are the generator (10 s: island 2.1, regions 2.1, height 0.9, water 4.1, topology 1.0), `grow_continuous_forest` (8.7 s), `build_terrain` (8 s), grass (6.4 s) and the reef (3.6 s). This is left for the speed pass.
- Waterfalls are simple: a curved white sheet over a carved notch, with mist. They are 3–9 m drops in steps. Most seeds now get 3–4.
- Region borders follow a 16 m grid, so a few forest edges look blocky on the map.
- There are about 1,900 boulders, most of them solid bodies, and 21,000 batched cobbles.
- Old cascade and fall-cliff builders are disabled, not deleted.
- The terrain moss glow shows mainly where the grass is thin (trails, bare forest floor), because the grass covers the ground elsewhere.

## Speed pass and fixes (28 November 2026)

### Fixes

- **Delta white patches.** River cells that lie over the sea at about sea level are no longer drawn; the sea draws them (since 25 December 2026 only within 4 m of the coast). The two surfaces had fought, and the sea's foam showed through.
- **Organic region borders.** The nearest region seed is now found per 4 m cell, among the owners of the 3x3 coarse cells, with a second, finer warp.
- **Slopes and cliffs.**
  - Grass and herbs grow up to about 47°, where the rock begins.
  - Cliff stone is grey limestone in both `terrain.gdshader` and `limestone.gdshader` (it was tan), and ledges are mossier.
  - Cliffs are skinned with irregular boulder meshes, turned, tilted and overlapping (`karst.skin_steep`); the boxes are gone.
- **Night glow.**
  - The terrain glows only on mossy forest stream banks.
  - Moss on rocks and cliffs glows in broad patches.
  - Glowing shelf fungi grow on 30% of forest trunks.
  - The glow groups from round 4 stay.
- **Waterfalls.**
  - Each fall has its own double-sided streaming sheet (`world/waterfall.gdshader`), wider than before.
  - The water at the foot is white with foam, the plunge pool has a pale limestone bed (terrain `COLOR.a`) so its water reads turquoise, and boulders ring the fall.
- **Banks.** Dry cells beside fresh water stand 0.25 m above it (`worldgen.raise_banks`), so shorelines follow the ground, not the 4 m cell edges.
- **Crash pad.** After all carving, the start area is at least 2.5 m above sea within 22 m, with no water on it (`worldgen.crash_pad`). Seed 77 had been below sea level.
- **Lagoon.** The showcase lagoon prefers a river mouth (`water.plan_lagoon`).
- **Dead code removed.** build_cascades, build_fall_cliff, build_stream, build_lake_outlet and ecosystem.fall_landforms are gone.

### Look

- **Grass palette.** `world/palette.gdshaderinc` gives the grass blades and the ground under and beyond them the same island-wide drifts, from warm sunlit yellow-green to deeper green.
- **Impostors.** `world/impostors.gd` and `world/impostor.gdshader` handle the far trees.
  - After the build, each species' distant model is rendered from 8 directions into one layer of a Texture2DArray (58 species).
  - Beyond the far distance, trees are camera-facing quads in 45 batches of 256 m regions. They replace the blob crowns, which remain the fallback when nothing renders (headless).
- **Cloud shadows.** `world/clouds.gdshaderinc`, scaled by the global `cloud_light`, darkens terrain, grass, leaves, bark and impostors.
- **Hill shading.** The terrain shader shades hollows and ridges for the distance, from the 2 m height map.
- **Aerial perspective.** The day haze is blue-green, with a little valley fog.

### Speed

| | Before | After |
|---|---|---|
| Load time (headless, seed 1057) | 53.2 s | 39.7 s |

Load-time changes:
- `tree_clearance` uses a spatial grid.
- The generator's noises are typed members.
- The fresh-water and grass-bake loops read arrays by index.
- The grass MultiMesh buffer is filled in one call.

Medium preset, RTX 2060 at 1920×1080 (average fps):

| View | Before | After |
|---|---|---|
| Crash | 100 | 96 |
| Jungle | 87 | 108 |
| Lake | 138 | 132 |
| Summit | 96 | 101 |
| Lighthouse at night | 120 | 150 |
| Lagoon | 162 | 163 |
| Underwater | 109 | 107 |
| Plain | 108 | 122 |

"After" includes the new impostors, cloud shadows and the other visual additions.

Scene changes:
- Plant batches use 56 m cells (they were about 70,000 tiny MultiMeshes).
- Tree shadow casters and boulders are per-cell MultiMeshes.
- The impostors are 45 batches.
- Medium: shadow atlas 2048, shadow reach 65 m, grass reach 40 m, plants at 0.8 of full reach (`"plants"` in ui/settings.gd). Low: plants at 0.65.

Tools:
- `world/profile_parts.gd` prints draw calls, objects and triangles per switch.
- `world/generator/_census.gd` lists what the scene is made of.
