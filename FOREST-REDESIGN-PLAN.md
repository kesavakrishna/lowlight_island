# Lowlight Island v2 — Forest, Terrain & Vegetation Redesign Plan

Written 19 November 2026. This merges two earlier reviews: a model and habitat plan worked out with ChatGPT, and a code audit of `island.gd`, its shaders and the asset pipeline done with Claude. Where the two disagreed, the better idea was kept, and section 11 notes which one.

**Status:** plan only. Nothing in the game has been changed yet. The owner is producing the new models (section 6) and will then hand this file to an AI coding assistant to build the next version.

---

## 0. Instructions for the implementing assistant

1. Read `CLAUDE.md` and `PROJECT-HANDOFF.md` in this folder first. Their working agreement applies:
   - edit only `outputs/LowlightIsland-v2`, `outputs/ForestStudy-v2`, and `work/` scripts with `-v2` in the name
   - never regenerate Shelfwood, Veil Banyan, Arch Palm or Young Shelfwood
   - keep mesh and skeleton alignment
   - smallest correct change, native Godot features, existing helpers first
2. The game is **Godot 4.5.1, GDScript, Compatibility renderer**. Nearly all world generation lives in `island.gd`. The line numbers below were taken on 19 Nov 2026. Search by function name if they have shifted.
3. Work **phase by phase** (section 9). Finish each phase's checks before starting the next. Show the owner the result of each phase (screenshots from fixed seeds, plus the metrics) and get approval to continue.
4. **Never break the playable loop:**
   - crash → battery → radio → dock within the 365 s clock
   - climbing, perches, canopy crossings
   - creature detection and pursuit
   - cave, treehouse, screens, platforms
5. Run the existing checks after every phase (section 10) and report PASS/FAIL honestly.

---

## 1. Goal in one paragraph

Every newly generated island should feel like a real tropical island:
- broad readable grassland
- steep cliffs and a mountain skyline
- rivers and lakes with lush banks
- at least one **large continuous forest** that feels endless from the inside: open walking beneath giant trees, dense growth where light reaches, daylight glimpsed ahead
- seen from outside, the forest reads as an **unbroken canopy with a wall-like edge**, not a park of separate trees

The visual references are the owner's Avatar: Frontiers of Pandora screenshots. The target is how the forest is **structured and placed**, not the art style. The art direction stays "Canopy Realism" (see `CLAUDE.md`).

---

## 2. Diagnosis: why the current build looks like a park

### 2.1 Placement and terrain causes, found in the code

| Symptom | Cause | Where |
|---|---|---|
| Trees evenly spread, savanna or park look | 940 trees at uniform random points with rejection. Outer island: 4,200 uniform samples, one noise threshold decides forest or not. | `build_world()` (~L397), `plant_outer_island()` (~L506) |
| Forests are small, separate blobs | Dense jungle only exists as 1–8 circular patches 15–46 m in radius (~20 s to cross) | `build_jungle()` (~L1076), `grow_jungle()` |
| No trees beside rivers | `reserved_lowland()` deliberately forbids vegetation within 8 m of river centres | `reserved_lowland()` (~L825) |
| Sand strips along rivers | The terrain shader paints sand on any ground below y = 0.5, which includes every river bed | `terrain.gdshader` L47 |
| Grass texture shows under forests | Leaf-litter colour is drawn only inside two hard-coded ellipses near the crash | `terrain.gdshader` L34–36 |
| Flat land, one big rock | Base relief is ±1.6 m noise. Only 3 fixed escarpments and one far ridge range exist. | `elevation()` (~L753), `_ready()` ridges |
| Cliffs can't be sharp | Polar terrain mesh: rings 1.28 m apart out to 210 m, then **5.2 m** apart | `ring_radius()` (~L858), `build_terrain()` |
| Each region follows different rules | Six separate planting passes (`build_rainforest`, the 940-tree scatter, `build_jungle`, `add_understory`, `plant_outer_island`, `add_grass`), each re-checking conditions in its own way. Nothing describes the island as a whole. | `build_world()` |
| Waterfalls are rare | Only the GORGE landscape (1 in 4) has a fall | `_ready()` landscape choice |

### 2.2 Species repetition (verified in the code)

- In `grow_jungle()` (~L1275), off-trail ground plants roll **Elephant Ear 32%, Creeper Mat 24%, Tide Fern 26% = 82%** from three models.
- On jungle trails, **Creeper Mat** is the only plant placed.
- When other tree choices fail, placement falls back to **Young Shelfwood** (~L1240).
- Rotating and scaling a distinctive shape such as Elephant Ear doesn't hide that it repeats.
- **Principle:** repetition is fine when it **signals habitat**, such as one species filling a sunny gap or lining a stream. It isn't fine as the same three assets everywhere.

---

## 3. Confirmed design decisions (owner)

- **Performance:** 50–60 FPS on a **GTX 1650 at 1080p** (provisional benchmark). Test while walking, turning and climbing in the densest forest. Keep the Compatibility renderer for the first comparisons.
- **Island:** a new island on every run (about 1.2 km of mainland, already implemented), with grassland, steep cliffs and mountains.
- **Forest footprint:**
  - about 50–60% of the island is forest; this varies by seed but there is always at least one large forest
  - one continuous forest offers a winding interior route of about **850 m** (about 3 minutes at the 4.7 m/s walk) where the player is surrounded by forest on every side
  - small groves standing in grassland count as grassland
- **Off-trail movement:** open walking beneath giant trees, occasional dense thickets to route around, and streambanks that force the player to find a crossing.
- **Forest floor:** leave visible earth, mud, roots, gravel and leaf litter in the deep interior. Do **not** cover every open square with bushes. Dense growth belongs where light reaches: gaps, edges and banks.
- **Landmarks:**
  - a **waterfall on about 70%** of islands
  - a **major canopy overlook** on most islands
  - varied approaches, with occasional surprise variations
- **Climbing:** make every substantial tree climbable if its silhouette supports it (readable forks, broad limbs, leaning trunks). Small saplings, bamboo and fragile forms stay scenery. The 5 m minimum stays.
- **Rescue loop:** keep a shorter viable route for the 6-minute loop (battery, radio, dock). The deep forest is optional but rewarding: shelter, overlooks, navigation, shortcuts.
- **Day:** believably tropical green with occasional unfamiliar forms.
- **Night:** small luminous pockets tied to moisture or surface, separated by dark stretches, never glowing everywhere. Forest structure stays recognisable at night.
- **Visual references:**
  - inside the forest: reference images **2** (shaded interior trail, tall trunks, hanging growth, daylight ahead) and **7** (stream corridor, leaning trees, roots, vegetated banks)
  - outside and panoramas: images **1, 3, 8, 10** (lakes, cliffs, overlooks, far shores)
  - good repetition: image **5** (pink-tipped plants confined to one sunny opening, backed by thin stems and a shaded trunk)

---

## 4. World generation architecture

### 4.1 Order of generation (strict)
1. **Terrain:** landmass, mountains, cliffs, lowlands.
2. **Water:** lakes and basins, rivers traced downhill, waterfalls, coast.
3. **World data grid:** height, slope, moisture, water distance, rock, shade (4.4).
4. **Biome zones and canopy density map** (4.5).
5. **Keep-clear masks:** landmarks, rescue route, crossings, trails.
6. **Canopy trees,** biggest first.
7. **Understory,** derived from the space and light the canopy actually left.
8. **Attached plants** on real branch forks, fallen wood and rock seams.
9. **Ground:** shader materials (litter, mud, roots, gravel, moss, rock) and small debris.
10. **Distant forest proxies, batching, collision** (section 7).

### 4.2 Terrain (rebuild, largest risk, do first)

- **Mesh:**
  - replace the polar mesh with an **even grid of about 2 m**, split into chunks (e.g. 128 × 128 m)
  - optionally coarsen the far ocean shelf
  - `ground_surface_height()` and `rooted_height()` must interpolate the new triangles exactly, because tree rooting and player collision depend on it
  - keep the terrain collision layer (9)
- **Height function:**
  - keep the `landforms` lobes for the island outline
  - add **ridged noise** for mountain crests in the interior or on far lobes, with domain warping
  - add **terracing** in seeded "cliff zones" so ledges and vertical drops form
  - keep **broad flat lowlands** (an owner preference); avoid many small hills
- **Cliffs:**
  - find steep terrace edges from the grid
  - place cliff face meshes (`Bedded Cliff Face`, `Shale Overhang`, `Undercut Headland`, `Fractured Twin Block`) along them
  - put talus and boulders at the foot
  - always give each cliff a gentler walkable rear approach
- **Keep working:**
  - landmark pads (crash, treehouse, cave, field, radio, dock)
  - the cave, the dock shoreline, islets and shoals
  - the rescue corridor along the island axis

### 4.3 Water

- **Rivers:**
  - trace each river **downhill** on the grid, from the lake or a spring to the coast
  - carve the bed
  - store it as a polyline with width and depth
  - rebuild `river_center()` / `river_level()` / `build_stream()` on top of that polyline so the existing wading and crossing logic still works
- **Waterfalls:**
  - where a traced river crosses a terrace drop, make a waterfall (water sheet mesh, plunge pool, rocks, mist cards)
  - aim for about 70% of seeds, retrying the river or cliff choice if needed
- **Lakes and ponds:** keep the current landscape types (lake, wetland, gorge, grassland), now placed in real basins.
- **One connected system:** each island has at least one connected stream–basin–ridge system that gives elevation changes, crossings and an overlook.

### 4.4 World data grid (new)

After terrain and water are built, compute one grid at **4 m cells** across the island and store it as packed arrays. Optionally also bake it into an `Image` for the terrain shader.

| Field | Meaning |
|---|---|
| `height`, `slope` | From the final terrain |
| `water_dist` | Distance to fresh water (rivers, lakes, ponds) |
| `coast_dist` | Distance to the ocean |
| `moisture` | Water distance + flow accumulation + noise; wet valleys high, ridges and plateaus low |
| `rock` | Steep slope or cliff mask |
| `zone` | Biome ID (4.5) |
| `canopy` | 0–1 canopy closure: how deep inside the forest a cell is |
| `light` | Estimated ground light after canopy trees are placed (filled in at step 7) |
| `keep_clear` | Landmarks, rescue corridor, crossings, trails |

All placement code reads this grid instead of calling `elevation()` and `coast_depth()` thousands of times. That should also cut generation time.

### 4.5 Biome zones

| Zone | Where | Character |
|---|---|---|
| Ocean beach | Low, near the ocean | Sand, coastal palms, Windswept Coastal Tree, coastal rocks |
| Grassland / meadow | Flat, drier, sunny: plateaus, dry sides of hills, broad valleys | Long sightlines, tall-grass clumps, sedges, stones, occasional lone trees and small groves |
| Forest edge | 0–12 m band inside each forest boundary | A **wall of vegetation**: dense shrubs, saplings, palms, trees leaning outward toward light |
| Old-growth interior | Deep inside large forests | Giants, overlapping crowns, open shaded floor, sparse ground cover |
| Sunlit gap | Openings inside forest, each with a cause | One abundant light-loving species, young trees leaning in |
| Riverbank / riparian | Along rivers, lakes and ponds | The **lushest** zone; vegetation overhangs the water |
| Lake / waterfall basin | Around major water | Framed long views, rock shelves, forested far slopes |
| Cliff / rock | Steep slopes | Bare rock, moss and vines on ledges, hanging growth over the cliff tops |
| Highland | High ground | Sparse, wind-bent trees, grass, rock |
| Rare night grove | 0–1 per island, in a wet hollow | Normal by day, luminous colonies at night |

- **Forest regions:** grow them from `moisture` plus low-frequency noise. Then flood-fill to check the forest share (40–60% depending on seed) and that at least one large connected forest exists. If a seed misses the targets, adjust the threshold or reseed that layer.
- **Rivers:** a river or small clearing may interrupt a forest. It still counts as one forest if trees continue on the other side.
- **Blending:** zones blend over a few metres. No hard lines.
- **`canopy_cover()`:** it currently loops over the circular `jungles` patches. Reimplement it as a lookup into the `canopy` grid, so canopy light (`update_light`) and creature sight reduction (`update_creature`, −42%) work in every forest. Keep the "above the canopy doesn't count" rule (`pos.y − ground > 12`).

---

## 5. Habitat and planting rules

### 5.1 One planting system in layers

Replace the six separate passes with one pass that runs layer by layer, largest plants first. Each layer reads the grid and the layers already placed.

| Layer | Rule | Existing models | New models (section 6) |
|---|---|---|---|
| 1. Emergents | Rare, 30–50 m apart, deep interior and ridge tops; visible landmarks | Shelfwood, Forked Rainforest Giant, Veil Banyan | Fluted column tree |
| 2. Canopy | **Cluster process:** parent trees seed children nearby. Spacing **smaller than crown diameter**, so crowns overlap by about 20–40%. | Umbrella Fig, Tiered Copperwood, Veil Banyan | Twin-stem, coppice, whorled, storm-broken |
| 3. Sub-canopy | In gaps and at edges, where `light` is high enough | Young Shelfwood, Arch Palm, Crest Palm, bamboo, Crown Fern | Gap sapling, pioneer scrub |
| 4. Shrubs | Dense at edges, in gaps and on banks. Rare in deep shade; thickets as obstacles to route around. | Elephant Ear, Tide Fern, Understory Fan Palm | Cane thicket, horizontal shrub, paired-leaf shade shrub, fine-leaf mound |
| 5. Ground | MultiMesh per chunk. Sparse in deep shade (show litter and earth), dense in light. | Forest Carpet, Sword Fern, Violet Shieldleaf, Lime Strapleaf, Tower Fern, Creeper Mat | Spear-leaf colony, shield runner, umbrella seedling, fan herb |
| 6. Attached | On real branch forks (skeleton points), fallen wood and rock seams | Branch Rosette, Hanging Fern Basket, Trailing Moss Curtain, Hanging Root Veil, Lantern Shelves, Curtain Vine | Ribbon climber, shingle-leaf, pendant plant |
| 7. Debris | Fallen trunks (with an exposed root plate where they make a gap), stumps, rocks, gravel | Fallen Trunk Crossing, Broken Talus, boulders, River Gravel Fan | — |

Keep these existing systems, unchanged:
- `add_tree()`, `rooted_height()`, `tree_clearance()` (trunk and root spacing plus the player capsule)
- climb perches, `refit_blocked_forks()`
- canopy crossings and `crossing_clear()`
- `bushes` / `cover` lists for hiding
- `batch_forest()`, `batch_jungle_plants()`

Add on top:
- **Per-instance variation:** scale about 0.6–1.5 by age class, random yaw, slight tilt (toward water or light), and a slight colour shift.
- **Age mix:** mature trees, young trees, dead snags and fallen logs together.
- **Vines between neighbouring crowns:** generalise the existing `grow_jungle()` vine logic to every forest.

### 5.2 Habitat rules (what the player experiences, and how to place it)

| Habitat | At walking height | Placement rule |
|---|---|---|
| **Old-growth interior** | Deeply textured trunks, walking under massive limbs, daylight visible ahead, room to move | Biggest trunks first; crowns overlap overhead. Sparse ground cover in deep shade, denser in light patches. Sightlines blocked at 20–40 m by trunks and mid-layer, not by bushes everywhere. |
| **Forest edge** | From outside, a solid wall; from inside, a bright band | 0–12 m band: dense shrubs and saplings, trees leaning outward. Avoid isolated trees standing in meadow next to a forest. |
| **Sunlit gap** | Bright ground after shade, one abundant species, young trees leaning in | Give each gap a **physical cause**: a fallen tree with exposed root plate, regrowth along the trunk, an irregular patch of light-loving plants. |
| **Narrow stream** | Water glimpsed through foliage, long channel views, forested opposite bank | Shape the streambed first. Exposed roots on eroded outer bends, gravel on inner bends, leaning bank trees, some bare stretches, stepping stones at crossings. |
| **Riverbank band** | The greenest place on the island | **0–2 m:** wet dark soil, rocks, reeds, roots; stones, gravel and lily pads **in** the water. **2–10 m:** densest ferns, broadleaf, palms, bank trees tilted toward the water so they overhang it. Mangroves near river mouths. No sand on rivers. |
| **Lake / waterfall basin** | Step from enclosed forest into a long view framed by a leaning near-shore trunk and a forested far hillside | Reserve water-edge openings. Give the far bank height, rock shelves and layered canopy. Keep foreground shrubs out of the key sightlines. Mist cards at the waterfall base. |
| **Grassland** | Wide, readable, dangerous sightlines, fast travel | Grass clumps of varying height, wildflower and sedge patches, scattered rocks and outcrops, rare lone trees, small groves. Keep it broad and open. |
| **Cliff** | Vertical rock rising out of forest or grassland | Rock faces along terrace edges, talus at the foot, vines and moss on ledges, hanging growth from the top edge, gentler rear approach. |
| **Rare night grove** | Recognisable by day; at night, luminous colonies with dark space between them | Tie luminous species to moisture or surface (wet hollows, rotting logs, rock seams). Use existing motes for motion and moonlight on trunks and routes. Concentrate the glow in pockets. |

### 5.3 Repeat control

- Each habitat has **a few common species and several occasional ones**. Define this in a data table (5.4), not scattered through code.
- Colonies of one species are allowed and encouraged where they signal habitat. **Never let the same conspicuous mesh be the two nearest bushes in view.**
- Within a colony, **mix both silhouette versions** of the form, vary age and posture, and leave irregular gaps.
- Enforce the rules **across generation-cell borders**; MultiMesh chunking must not reset them.
- Small carpet plants can repeat freely. Distinctive broken trees, bright shrubs and flowers need wide separation.
- Trails get a small mix of trample-tolerant plants and bare earth, not Creeper Mat only.
- Remove hard-coded fallbacks to a single species (e.g. "else → Young Shelfwood"). A failed placement picks another valid species for that habitat, or nothing.

### 5.4 Species table (data, not code)

Today species are chosen by hard-coded index arrays, for example `add_tree()` uses `(["Shelfwood","Veil Banyan","Crown Fern"]+CANOPY+COAST_TREES)[species]` with a matching `native_height` array. Replace this with a data file such as `flora/species.json`, one entry per model:

```json
{
  "name": "Fluted Column Tree A",
  "layer": "emergent",
  "native_height": 32.0,
  "height_range": [24, 36],
  "site_radius": 6.2,
  "crown_radius": 9.0,
  "climbable": true,
  "has_distant": true,
  "habitats": {"old_growth": "common", "ridge": "occasional"},
  "min_same_species_spacing": 25,
  "conspicuous": true,
  "luminous": false,
  "cover": false
}
```

The planting code reads habitat weights from this table, so adding the remaining 32 models later only needs data entries.

---

## 6. New models — production and delivery spec

### 6.1 Budget and phasing
- **48 new models:** 24 growth forms, each with **2 independently shaped silhouettes**. Recolouring, rotating, scaling and LODs don't count as a second silhouette.
- **Phase A:** 16 models (4 trees, 8 bushes/saplings, 4 small plants). Test them on a playable walk. Then build the remaining **32** based on which silhouettes are still missing or repeating.
- **Pre-production audit:** line up existing meshes at player height against the sketches. Replace any proposed form that reads too close to an existing asset (e.g. the ravine-edge tree versus Leaning River Myrtle).
- **Skip (already exist):** ordinary palm, bamboo clump, elephant ear, sword fern, rosette, curtain vine, forked rainforest giant, umbrella fig, shelf fungus. Reuse existing bamboo for straight-stem stands and existing rosettes on branch forks.

| Group | Count | Growth forms (2 silhouettes each) | Main visibility |
|---|---|---|---|
| **Trees** | 12 | Fluted column tree with high narrow crown · Twin-stem tree enclosing a walk-through gap · Storm-broken tree with living side crown · Many-stem coppice tree · Slender tree with foliage in widely spaced whorls · Ravine-edge tree with long one-sided crown | Looking up, climbing, landmarks, skyline across water |
| **Bushes & saplings** | 18 | Arching cane thicket · Woody shrub with broad horizontal branches · Narrow-leaf stream willow form · Shade shrub with leaves hanging in pairs · Dense fine-leaf mound · Low shrub spreading over rock · Upright gap sapling with sparse crown · Thicket of straight shoots from one fallen stem · Ragged pioneer scrub with exposed inner branches | Knee to head height (where clones are easiest to spot) |
| **Ground & host-growing** | 18 | Folded spear-leaf colony · Low chain of shield-shaped leaves on a runner · Umbrella-leaf seedling on a single stalk · Pleated fan herb with ground-level stems · Jointed stream-edge herb · Small paired floating leaves on a branching stem · Ribbon-leaf climber wrapping bark · Overlapping shingle-like leaves pressed against a trunk · Forked pendant plant hanging from a branch socket | Trail edges, streambanks, tree bases, climbable branches |

### 6.2 Technical delivery spec (required for the models to work in-game)

The game doesn't just display a mesh. Collision, rooting, climbing, hiding and LOD all read specific parts of each model. Every new model must meet these rules, whichever tool made it.

**File and location**
- One **GLB per model**: `outputs/ForestStudy-v2/models/<Name>.glb`. The name must be unique, and the two silhouettes are named e.g. `Fluted Column Tree A` / `... B`.
- Exactly **one MeshInstance3D** in the GLB (`bake-canopy-v2.gd` asserts this). Separate parts are separate **surfaces** of that one mesh.
- A new collection manifest, e.g. `outputs/ForestStudy-v2/models/habitat-collection.json` (a JSON array of names), plus a `--habitat-only` option in `work/bake-canopy-v2.gd`, modelled on the existing `--coast-only` branch.
- If the models are generated by code (like the existing ones), add them to `work/forest-models-v2.cjs` behind a new `--habitat-only` flag that leaves earlier collections untouched.

**Units and orientation**
- Metres, **Y up**, real-world size at a stated native height (the game scales by `height / native_height`).
- **Origin at the base of the trunk or stem, at ground level.** Roots and buttresses below the origin taper underground; nothing floats above it.
- No transforms baked into nodes. Apply them to the vertices.

**Surfaces and materials** (order matters)
- **Surface 0 = wood** (trunk, branches, roots, stems that should block). The game builds tree **collision** and **rooting** from surface 0 (`add_tree`, `add_jungle_tree`, `rooted_height`). Plants with no collision (ground cover, attached plants) can put leaves in surface 0.
- Leaf surfaces use a material named **`Foliage`** (flowers: **`Petals`**). Hiding in a tree counts `Foliage` vertices (`leaf_cover`, around L2228), and the bake treats these names specially.
- Wood material named **`Stems`** (or as existing models do). Matte, Canopy Realism.
- Vertex colours are allowed and used.

**Distant version (all trees and large shrubs)**
- Supply `<Name> distant.glb`: same origin and scale, coarse silhouette with crown gaps kept, about 10–15% of the near triangle count. The coast-collection bake already picks up `* distant.glb` automatically.
- The automatic coarse pass in the bake only works for leaves generated with the old 36-vertex spray layout. Don't rely on it for new models.

**Climbable trees: skeleton file**
- Supply `<Name>.skeleton.json` beside the GLB, in the same format as the existing ones, e.g. `flora/Umbrella Fig.skeleton.json`:
  - `height`: native height (m)
  - `trunk`: array of `[x,y,z]` points up the trunk axis, every 0.5 m, model units
  - `trunkRadii`: radius at each trunk point
  - `crownReach`: horizontal crown radius (m)
  - `branches`: up to about 20 main limbs, each `{ "t": 0–1 height fraction where it leaves the trunk, "points": [4 × [x,y,z] from trunk to tip], "radii": [4 radii] }`
- Skeleton points **must lie on the actual mesh** (within a few cm). Branch footing, perches, creature pursuit and platform building all use them. Verify alignment visually and with `work/test-branch-climb-v2.gd`.
- Climbable means: trunk ≥ 5 m, at least 2 limbs thick enough to stand on (radius ≥ about 0.18 m at the trunk end), reachable forks.

**Triangle budgets** (provisional for the GTX 1650; confirm by measuring existing models with `work/inspect-models.gd` and adjust)

| Type | Near mesh | Distant mesh |
|---|---|---|
| Large tree | ≤ 20k tris | ≤ 2.5k |
| Small tree / sapling | ≤ 8k | ≤ 1.2k |
| Shrub | ≤ 3k | optional ≤ 500 |
| Ground / attached plant | ≤ 1.2k (used in MultiMesh by the thousands) | — |

**Night variants**
- Luminous species put their glowing parts in a separate surface, so the game can drive an emission strength by time of day. The game has no time-driven plant glow yet; only the motes fade with the night (`update_light`, ~L2518), and the same `glow` value can drive plant emission. Check how the existing "Luminous Shelf Fan" / "Blue Bud Colony" materials are set up before copying them.

### 6.3 Integration checklist per model
1. GLB, plus distant GLB and skeleton where needed, in `ForestStudy-v2/models/`. Add the name to the collection manifest.
2. Run the bake with the new collection flag. Confirm `flora/<Name>.res` (and distant and skeleton) appear and the bake log reports the surfaces.
3. Add an entry to `flora/species.json` (5.4).
4. View it in the ForestStudy gallery at player height, in day and night.
5. For climbable trees: run `test-branch-climb-v2` and `test-branch-pursuit-v2` with it placed.
6. Run `check-tree-ground` (no floating plants, roots walkable).

---

## 7. Rendering, distance, atmosphere, performance

### 7.1 What must read at each distance

| Distance | Visual priority | Technique |
|---|---|---|
| 0–15 m | Leaf edges, branch attachments, eye-level bark, roots entering soil, underwater stones, contact shadows | Full meshes, shadows |
| 15–60 m | Recognisable bushes, thin trunks, climbing branches, hanging growth, walkable gaps, a trail you can follow through changing light | Full meshes. Ground MultiMesh fades out by type (e.g. 40–80 m). |
| 60–200 m | Trunk groups, overlapping crowns, river bends, clearings. Simplify leaves but keep the gaps between crowns. | `distant` meshes via `visibility_range` (existing `place_flora` LOD) |
| 200–600 m | Canopy masses, cliff faces, waterfall openings, tall landmark trees. Silhouettes stay stable when turning or climbing. | **Merged canopy proxy per 64 m cell:** one simplified mesh built from that cell's tree crowns at generation time, no collision |
| 600 m+ | Ridge and canopy outlines from high overlooks | Terrain plus the coarsest canopy proxies, atmospheric colour |

### 7.2 Fog and atmosphere
- Keep three separate effects:
  - **canopy shadow:** darkens the interior while foreground bark stays sharp; extends the existing `canopy_shade` in `update_light`
  - **distance haze:** separates far ridges
  - **local mist:** wet hollows, waterfall bases
- **Don't use global fog to hide distant vegetation.**
- **Renderer limit:** the Compatibility renderer has **no volumetric fog or FogVolume**. Local mist must be soft alpha cards, particles or a shader effect placed from the grid (`moisture` high, low ground, waterfall bases). Switching to Forward+ is a separate owner decision that would need a GTX 1650 performance comparison first.

### 7.3 Wind and motion
- Slow shared sway for crowns, quicker response for light leaves, minimal movement for sheltered ground plants.
- Implement it in `leaves.gdshader` / `grass.gdshader` using vertex height and a per-instance phase.
- Keep collision static. Sway is visual only.

### 7.4 Performance rules
- **Target:** 50–60 FPS at 1080p on a GTX 1650 in the densest forest view, while walking, turning and climbing. Frame times must be stable, without hitches at LOD swaps.
- **Reuse:**
  - one Mesh and Material resource per species
  - MultiMesh for every repeated small plant (the existing 28 m cell batching)
  - `batch_forest()` merging for static wood
- **Collision:**
  - trees keep their shared trimesh shapes
  - shrubs and ground plants get **no** collision; cover and hiding use the `bushes` / `cover` lists
  - distant proxies get no collision
- **Generation time:**
  - measure it (currently about 14–15 s on the review machine)
  - the world grid should offset the extra trees
  - if it grows past about 20 s, show a loading message and profile the slowest pass
- Measure before claiming any performance number. Use `work/profile_island.gd` and `work/playable-canopy-check.gd` at the same views.

---

## 8. Gameplay constraints the new world must keep

- **Rescue route:** crash → battery → radio → dock stays walkable while carrying the battery (no sprint, no climb, small hop only). It finishes comfortably inside the clock (current measured walks are 85–97 s). The early part of the route gives continuous canopy overhead, then a readable way back to open ground.
- **Keep clear:** crash site, cave mouth, radio, treehouse ladder, river crossings and fords, dock, first grove tree and the canopy-crossing span (`add_tree` checks `on_span`).
- **Roots:** giant roots stay grounded and walkable. Climb entrances stay on the ground. Canopy crossings stay aligned with perches.
- **Creature:** must still be able to patrol, path and pursue through forest and up trees. Dense thickets may block it, but no region may become unreachable.
- **Stealth:** canopy cover still reduces creature sight. Bushes, tall grass and reeds still hide a crouching player. Open grassland stays dangerous.
- **Swamps and streams:** stay wadeable at fords, and swamp movement still slows the player and draws attention.

---

## 9. Implementation phases

Each phase ends with the checks in section 10, before/after screenshots from fixed seeds, and owner approval.

### Phase 0 — Baseline
- **Fixed seeds:** choose 4, for example 1057, 80313, 92745 and one more.
- **Camera spots** for each seed: grassland → forest edge, deep interior, riverbank, cliff, overlook, top-down map.
- **Baseline walk:** record a walk on one seed (forward, off-trail, looking back) where repetition is worst.
- **New metrics script** `work/test-forest-metrics-v2.gd`, reporting:
  - forest coverage % and largest connected forest area
  - longest interior route estimate
  - trees within 10 m of fresh water
  - species count and top-3 share per habitat
  - generation time
  - FPS at the camera spots
- **Done when:** baseline numbers and images are saved.

### Phase 1 — Terrain, water, world grid
- **Changes:**
  - grid terrain mesh in chunks
  - new `elevation()`: ridges, terraces, lowlands
  - rivers traced downhill, with waterfalls on about 70% of seeds
  - world data grid (4.4)
  - `ground_surface_height` / `rooted_height` matched to the new mesh
- **Leave alone:** vegetation logic. Existing planting simply runs on the new terrain.
- **Functions:** `_ready` (layout), `elevation`, `build_terrain`, `ring_radius` (removed), `ground_surface_height`, `build_stream`, `river_*`, `build_lake_outlet`, `build_cliff_faces`, `add_talus`, plus new grid functions.
- **Done when:**
  - all existing checks pass
  - cliffs are sharp
  - rivers flow downhill to the sea
  - waterfall frequency is about 70% over 20 seeds
  - the rescue walk still works

### Phase 2 — Zones, canopy map, ground materials
- **Changes:**
  - zone and canopy classification with coverage and connectivity checks
  - `canopy_cover()` reads the grid
  - terrain shader takes a zone/canopy texture: litter under canopy, grass in the open, rock on steep slopes, mud and moss near fresh water, sand **only** on ocean beaches
  - remove the hard-coded litter ellipses and the "sand below y = 0.5" rule
- **Done when:**
  - a top-down map shows 40–60% forest with one large connected region
  - forest floors read as forest floor
  - the canopy-stealth test passes

### Phase 3 — Layered planting with existing models
- **Changes:**
  - one planting system (5.1)
  - habitat rules (5.2), repeat control (5.3), species table (5.4) filled with the **existing** models
  - remove the river tree ban, except at fords and crossings
  - riverbank band rules
  - forest edges, gaps with causes, grassland dressing
- **Replaces:** the 940-tree scatter, `build_rainforest`, `build_jungle` / `grow_jungle` patches (keep their crossing logic), `add_understory`, the tree and plant parts of `plant_outer_island`, and the grass distribution in `add_grass`.
- **Placement test:** build a connected 200–250 m test walk using **current** models: dark interior → treefall gap → stream → basin overlook. Review it at noon, dusk and night.
- **Done when:**
  - from outside, forests read as continuous canopy with wall-like edges
  - inside, there's open floor under giants and dense growth in the light
  - banks are lush and overhang the water
  - metrics show the top-3 species share fell well below 82%
  - all checks pass

### Phase 4 — Connecting detail, atmosphere, motion
- **Changes:**
  - vines between crowns everywhere
  - attached plants on skeleton forks
  - moss and vines on cliff ledges
  - local mist cards
  - layered wind sway
  - night grove (0–1 per island) with luminous pockets
- **Done when:** day and night walks read as designed, and night routes and landmarks are still recognisable.

### Phase 5 — Performance pass
- **Changes:**
  - canopy proxies per 64 m cell for 200 m and beyond
  - visibility-range tuning per type
  - shadow distance and caster review
  - generation-time profiling
- **Done when:** 50–60 FPS at 1080p on the GTX 1650 at the densest view while walking, turning and climbing (or the closest comparable measurement, clearly labelled).

### Phase 6 — New models, batch A (16)
- **Changes:**
  - integrate per the 6.3 checklist
  - add species entries
  - re-walk the test route on and off trail
  - list the silhouettes that still repeat or are missing, as input for batch B
- **Done when:** the models are in, climbable trees pass the climbing tests, and the walk is reviewed.

### Phase 7 — New models, batch B (32) and full-region testing
- **Changes:** integrate the remaining models.
- **Test across several seeds:**
  - from the ground, across water and from climbable trees
  - check for popping crowns, repeated landmarks, floating plants, blocked crossings, night readability, GTX 1650 frame-time stability and rescue-run viability
- **Acceptance walk:** open grassland → edge → deep forest → leave the trail → turn a full circle → look up → climb → identify a landmark. Time a winding interior crossing of 850 m or more.

---

## 10. Verification commands (run from `outputs/LowlightIsland-v2`)

```powershell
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
```

- Also run `work/test-open-world-v2.gd` (seeded world and rescue walk) and `work/test-landscapes-v2.gd` (`-- --pictures` for lighting captures).
- Use the renderer-based `work/profile_island.gd` and `work/playable-canopy-check.gd` for FPS.
- `test-jungle-v2` assumes the circular jungle patches. When Phase 3 replaces them, update it (keep the crossing walk) rather than deleting it.
- Known flake: "aim and place a screen on a branch platform" fails about 1 in 6 runs, and it did before these changes. Investigate any **new** failure.
- After each approved phase, add a short note to `CLAUDE.md`.

---

## 11. Where each idea came from

| Topic | Source kept | Why |
|---|---|---|
| Species repetition diagnosis (82% from 3 models) | ChatGPT; verified in code by Claude | Correct, and the most visible problem |
| Repeat control rules | ChatGPT | Fixes clones without new art |
| Open floor under giants, dense only where light reaches | ChatGPT (replaces Claude's "ground never visible") | Matches references 2 and 9 and keeps chases and battery carrying possible |
| Gaps with a physical cause, stream bend detail, lake framing | ChatGPT | More natural than generic zones |
| 48-model plan, 2 silhouettes per form, batches of 16 + 32 | ChatGPT | Kept unchanged |
| Placement test with existing models before production | ChatGPT | Shows which shapes are really missing |
| Distance priorities, fog separation, wind layers | ChatGPT | Kept. Claude added the Compatibility-renderer fog limit. |
| Code-level causes (river ban, sand shader, litter ellipses, 5.2 m mesh, uniform scatter) | Claude | New models alone wouldn't fix these |
| Terrain rebuild, downhill rivers, terraced cliffs, world data grid | Claude | Foundation for cliffs, mountains, waterfalls and all placement rules |
| Biome zones incl. grassland, forest edge wall, cliff, highland | Claude | The owner requires grassland, cliffs and mountains on every island |
| Cluster placement, spacing < crown width, age mix, lean toward water | Claude | Turns a park into a forest |
| Coverage and connectivity check with seed rejection | Claude | Makes the 50–60% and 850 m targets reliable on every seed |
| Species data table | Claude | Lets 48 models plug in without code changes |
| Model delivery spec (surface 0 = wood, `Foliage` name, skeleton JSON, distant GLB, origin, budgets) | Claude | Without it, new models break collision, rooting, hiding or climbing |
| Merged canopy proxies for far distance | Claude | Needed for the GTX 1650 target with a much larger forest |

---

## 12. Open questions for the owner (answer before or during the matching phase)

1. **How are the 48 models produced?** As GLBs from a 3D tool, or as code like `forest-models-v2.cjs`? This sets how 6.2 is met and who writes the skeleton files.
2. **Generation time limit:** what is acceptable at startup (e.g. ≤ 20 s with a loading message)?
3. **Renderer:** stay on Compatibility (no volumetric mist), or test Forward+ on the GTX 1650 later?
4. **Island size:** keep about 1.2 km of mainland, or change it?
5. **Grid terrain cost:** a full 2 m grid over 1.2 km is about 360k vertices plus collision. Approve it, or use a finer grid only within about 400 m of the playable core?
