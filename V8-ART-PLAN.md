# v8 art pass: plan

The owner's decisions after the island tour (1 December 2026). Tour pictures: `world/review/tour/1057/` (run `world/capture_tour.gd -- <seed>`).

## Next session: start here

Step 1 (terrain) is done. **The work now is steps 2, 3 and 4, in that order:** rocks and cliffs, then trees and forest, then sky and light. Each step ends with tour pictures for the owner, the checks below, and a progress note in this file. Wait for the owner's go before starting the next step.

How each step was done so far (keep doing it this way):

1. Read the relevant code and this plan's tour findings, then capture the current state (`world/capture_tour.gd -- 1057`).
2. When something looks wrong, isolate it before fixing. Hide parts, switch effects off one at a time, or render one shader mask on its own with a temporary `debug_mode` uniform. Then fix the real cause. Delete temporary scripts afterwards.
3. Check after every change: `test-water.gd` (24), `test-expedition.gd` (57), `test-water-fit.gd -- 1057` (about 1% hanging) and `test-stuck.gd`. A failing check that also fails on the last commit isn't yours; compare with a `git worktree` of HEAD before deciding.
4. Report briefly with picture paths. Ask multiple-choice questions when a decision is the owner's.

## Done before this plan

* Water fit: fresh water no longer hangs over dry ground or overhangs banks (`build_fresh_water`, `worldgen.edge_water`); check with `world/checks/test-water-fit.gd`.
* The old build's look is back (694412c, Compatibility renderer): its leaf, foliage and terrain shaders, its 179 flora models, sparse grass tufts, its sky colours and haze. Colours authored for that renderer are converted for Forward+ (`pow(albedo, 2.2)` in the custom shaders, `vertex_color_is_srgb` on flora materials).
* The island is about 1.5 km across, with 13-20 rivers and 3-6 lakes; rivers flow slowly.
* No preset uses MSAA (it caused green specks on plants at night); FXAA instead.

## Owner's decisions

| Topic | Decision |
|---|---|
| Style | **Polished stylized**: the old matte, hand-modelled look, no photo textures, finished to a top stylized game's standard |
| Cliffs | **Layered limestone walls**: sheer faces with strata, ledges, cracks and moss, fallen rock at the foot; bare rock patches on steep slopes |
| Rocks | **Code-built, sculpted**: fractured clusters with chipped edges, strata and moss, matte |
| Rock work | More rocks on the ground and terrain everywhere (outcrops, stones, scree), not only cliffs |
| Fantasy plants | **Keep as they are** (glow mushrooms, shelf fungi, glow ferns, bromeliads) |
| Sky | **Layered painted sky**: several cloud layers, sun glare and haze toward the sun, warmer horizons and sunsets (no volumetric clouds) |
| Night | **Dark but readable**: moonlit blue, trunks, paths and silhouettes visible without the flashlight |
| Trees | Fuller, softer crowns; more trunk variety (shapes, leans, roots, sizes); better distant forest; ground clutter (logs, branches, litter, roots, stones) |
| Wetland | **Lush marsh**: dark mud and moss between pools, dense reeds, lily pads, mangrove roots; soft shorelines with only a little white at the rim |
| Trails | **Subtle worn trails** linking the crash, story sites and river crossings |
| Props | Story pickups (white boxes) are **later**, not this pass |
| Budget | **Beauty first** on the owner's RTX 2060; optimise for the GTX 1650 afterwards |

## Order (pictures and tests after each step)

1. **Terrain**: smooth the faceted 4 m shapes (no pyramid peaks or tent ridges), erosion-like detail, soft normals; the waterfall and river banks.
2. **Rocks and cliffs** (next): limestone walls on real cliffs, sculpted boulders and outcrops, scree and stones over the terrain, better towers and sea stacks. Leads:
   * Rocks come from `world/karst.gd`: `place_karst` (towers), `skin_steep` (cliff skins, now dark rounded blobs), boulders and `flush_boulders`, cobbles and `flush_cobbles` (the flat black discs on sand). Sea stacks come from `place_sea_stacks` (one is mushroom-shaped).
   * Rock material: `world/limestone.gdshader` and `surface.gdshader` (`stone`). Both may still use the old value noise that made the ground faceted; give them the terrain's gradient noise (`terrain.gdshader` `noise2`).
   * Steep terrain paints strata and crack lines on grass (`cliff`, `layers`, `fissure` in `terrain.gdshader`). That should become bare rock only where walls stand.
   * Keep collision convex for rocks (the player got stuck inside trimesh rocks before), and keep `karst.in_rock` and the `tree_sites` reservations, so trees and story sites avoid rocks.
3. **Trees and forest**: fuller crowns, trunk variety, distant forest, ground clutter, wetland planting, trails. Leads:
   * Leaves: `leaves.gdshader` (spray leaves, `add_leaves`), `habitat_wind.gdshader` (habitat plants) and the flora models' own `Foliage` materials.
   * Distant trees: `world/impostors.gd` and `build_far_forest` (`world/far_canopy.gdshader`).
   * Clutter: `ecology` (`world/ecosystem.gd`) already places some fallen wood.
   * Wetland: marsh ground is the bank cobble from `terrain.gdshader` (`bank`, `cobble`). The marsh water's edge is drawn in `build_fresh_water`; the white rims come from `water.gdshader` shore foam.
   * Trails: none exist yet. The old `forest_walk` path is a starting point.
   * `capture_tour.gd` sometimes places the camera inside a trunk; check `tree_clearance` there.
4. **Sky and light**: layered clouds, sun glare, sunsets, readable night, ambient occlusion on the forest floor, the waterfall and the wetland water's rims. Leads:
   * Sky: `sky.gdshader`, with its colours set in `update_light`.
   * Night: moon energy and ambient in `update_light`. The forest at night is pitch black now.
   * The waterfall sheet: `world/waterfall.gdshader` and the curtain in `build_fresh_water`.
   * Ambient occlusion: SSAO is off on Medium (`ui/settings.gd`).

## Progress

**Step 1, terrain: done.**

* Heights between grid points follow a smooth curve (`worldgen.smooth_height`, Catmull-Rom clamped to the cell's corners) instead of straight lines, in the terrain mesh and every height query.
* `worldgen.soften_land()` rounds the creases valley carving left between channels (dry land away from water; steep risers kept for the limestone walls).
* `raise_banks()` builds sloped embankments (full height on the straight neighbours, falling 1 m per cell out to 3 cells) instead of one-cell spikes.
* `terrain.gdshader`: gradient noise with a sine-free hash replaces the value noise whose cells showed as square and diamond facets; bare patches use two warped octaves; forest floor and bank masks use broad vertex ramps cut by noise; the per-cell "water here" override on terrain colours is gone (it drew 4 m squares).
* Checks: test-water 24/24, test-expedition 57/57, test-stuck passes, water fit 0.9% hanging.

**Step 2, rocks and cliffs: done.**

* Causes found: `limestone.gdshader` multiplied the stone by a photo texture and declared its colours `source_color` before the `pow(2.2)` (near-black rock); the karst models' `material_override` painted their trees grey; the slope "contour lines" were `fissure`/`layers` in `terrain.gdshader`.
* `world/rock_mesh.gd` (new) builds all rock: chipped, bedded boulders, pebble clusters, and towers/sea stacks with stacked convex collision.
* `karst.skin_steep` stands a layered shell over steep terrain (grade 1.1 and up): beds at island-wide heights, ledges, jointed blocks, convex collision where a walker can reach, fallen rock at the foot. It keeps clear of water, waterfalls, fords, story sites and rope climbs.
* `karst.scatter_stones` (own RNG) adds outcrops and loose stones. Flora "Stone"/"Rock" surfaces use the limestone material.
* `limestone.gdshader`: matte, no photo textures, gradient noise. Terrain rock paint matches it.
* Checks: test-water 24/24, test-expedition 57/57, test-stuck passes (3 walks freed, same as the previous commit), water fit 0.91% hanging. Loading is about 5 s longer. Frame rate not yet measured.
* Left for step 4: the waterfall sheet, now fully visible (the old blobs hid it).

**Step 3, trees and forest: done.**

* Cause of the flat leaf cards: `make_flora.gd` built each leaf as a rectangle for a photo texture to cut out, and v8 removed the textures. Leaves are now modelled (pointed blades; sprays of 11 small leaves with soft crown normals and shading), trunks bend, vary in girth and have surface roots, and `flora/` is rebuilt.
* `world/bark.gdshader` on every "Wood" surface: furrows, lichen, moss, a tint per tree.
* `world/trails.gd`: worn trails (AStarGrid2D on the generator grid) from the crash to the story sites and nearby fords; a 1 m mask read by `terrain.gdshader`; trees, plants, grass and stones keep off.
* `world/clutter.gd` (own RNG, no collision): logs, branches, litter, surface roots; reed beds, lily pads and mangrove root spikes.
* Marsh ground is mud and moss (terrain UV.x = wetland weight); fresh-water shore foam is much fainter.
* Far forest: per-tree tint and top-to-bottom shading on the impostors, 192 px frames. The mushroom-shaped beach rock model is swapped out.
* `capture_tour.gd`: keeps region spots out of trunks, picks a real boulder, adds a Trail view.
* Checks: test-water 24/24, test-expedition 57/57, test-new-trees 3/3 (14/14 climbs), test-stuck passes, water fit 0.91% hanging. test-expedition-threats 30 pass, 1 fail ("the lit lamp brings hunters and wakes the Lowlight"), the same as commit 8a49920.
* Frame rate, RTX 2060, 1080p Medium, commit 8a49920 → after steps 2 and 3: Crash 108→99, Jungle 105→107, Lake 179→146, Summit 119→106, Lighthouse night 227→208, Lagoon 188→167, Plain 110→99. Crash, Summit and Plain are below the ~110 target; optimising comes after the art pass (owner's budget decision).
* Left for step 4: the dark forest floor, black nights and the haze over the far forest.

**Step 4, sky and light: done.**

* `sky.gdshader`: three cloud layers (warped cirrus, cumulus overhead, a heaped bank round the horizon), broader sun glare and haze toward the sun, gold/rose/violet sunsets, a `overcast` input from storms.
* Night (`update_light`): brighter moonlit-blue ambient and moon, more fill and a bluer mist under the canopy, thinner night fog, so trunks, paths and silhouettes show without the flashlight. Creature sight rules are unchanged.
* Day: less dimming under the canopy, a lighter forest-floor colour, thinner haze with a bluer distance and `fog_sun_scatter`.
* Contact shade round trunks is painted into a map (`island.paint_ground_shade`, read by `terrain.gdshader`); SSAO presets are unchanged.
* Waterfall: ragged strands with spray at the foot, fuller mist, and steep river water drawn as streaks that run down the fall and thin out over rock. The sheet's underlying 4 m geometry is unchanged.
* Checks: test-water 24/24, test-expedition 57/57, test-stuck passes, water fit 0.91% hanging, test-expedition-threats 30 pass, 1 fail (the same one as 8a49920).
* Frame rate, RTX 2060, 1080p Medium, after step 3 → after step 4: Crash 99→98, Jungle 107→106, Lake 146→141, Summit 106→105, Lagoon 167→163, Plain 99→96.

## Forest pass: decisions (3 December 2026)

References: Frontiers of Pandora forest shots by day and night, plus a painted night forest. Owner's decisions:

| Topic | Decision |
|---|---|
| Leaves | **Painted leaf cut-outs**: leaf clusters drawn by our own code into small alpha cards (original, no photos): soft dense masses, light through them |
| Overgrowth | **Heavy in forest**: moss on trunks, logs and rock tops, epiphytes on branches, vine curtains, aerial roots; lighter in open country |
| Tree shapes | **New giant forms**: code-built giants with wide horizontal limbs, banyan root arches, leaning giants, mossy fallen logs; existing species stay |
| Night glow | **Plants, trees and air**: glowing fronds, flowers on trunks and branches, glowing vines, floating spores; on the ground only a soft pool hugging each plant (the patterned moss glow is rejected: hard blobs and threads, reaching too far) |
| Floor | **Full cover near the player** (about 40 m), thinning to painted moss and colour further out; trails stay worn earth |
| Look | **Rich stylized**: between the painting and the game shots; matte, dense, saturated, layered, well lit |
| Order | **Fix all now** |
| Budget | **Beauty first** (High on the RTX 2060), fit Medium to the GTX 1650 at the end |

Progress (4 December 2026; pictures `look/light-before`, `look/light-after2`, `look/leaves-after5`, `look/floor-after2`, `tour/1057-v9-forest2/`):

* **Ground glow**: one soft pool under each glowing plant, gone within 1.4 m, no pattern (`night_glow.paint_ground`, 1 m map); none under plants up in trees.
* **Sun, fill and tone (lighting step 1)**: the sky is the fill light (`AMBIENT_SOURCE_SKY`; `sky.gdshader`'s cubemap pass leaves out the sun and moon discs and puts the ground's green bounce, `ground_bounce`, in the lower half); fill energy 0.5 by day (was a flat 0.72 grey), sun 2.4 and warmer (was 1.2), AgX tone curve, exposure 1.1, saturation 1.3, deeper sky blue, bluer haze.
* **Leaves**: `world/make_leaf_atlas.gd` draws `flora/leaf_atlas.res` (16 sprays: broad, narrow, small, fern); `make_flora.gd` crowns use two crossed cut-out cards per spray ("Spray" surface, light through the leaves; `leaf_card_weight` keeps tree hiding the same); habitat leaves show sprays (`habitat_wind.gdshader`); the baked canopy models (no leaf coordinates) are cut into small leaves per pixel (`world/leaf_cut.gdshader`), near and distant models alike, fading solid far away. Tree shadows are now dappled.
* **Floor**: `world/floor_cover.gd` + `.gdshader`: a 40 m carpet of ferns, broad-leaved herbs and seedlings (atlas cards) that follows the camera, keyed to world cells; forest and marsh only, off trails, water and steep ground; drifts of pink and violet ferns; the forest floor colour is now mostly moss.
* **Overgrowth**: `world/overgrowth.gd` puts epiphytes on top of and vines, moss strands and root veils under every climbable tree's branches (seed 1057: ~10,800 epiphytes, ~9,000 hanging); `bark.gdshader` moss higher and all round the foot with streaks; rock moss x1.6.
* **Glow in trees and air**: glowing bromeliads, ferns, roots and lantern fungus on ~22% of forest branches; `world/spores.gdshader` (~14,000 drifting spores round the glow plants, night only).
* **Shafts and shadows**: volumetric fog on every preset (thicker under the canopy and at low sun), 4 shadow cascades, reach Medium 100 m, High 170, Ultra 240.
* Frame rate, RTX 2060, 1080p Medium (before → now): Crash 98→62, Jungle 106→56, Lake 141→101, Summit 105→57, Lighthouse night 203→146, Lagoon 163→122, Plain 96→94. To optimise later (budget: beauty first).
* **Giant forms** (done): `make_flora.gd` builds Great Limb Giant (5-6 near-level limbs 15-21 m long from 9-14 m, root curtains), Banyan Arch (limbs with prop roots to the ground) and Leaning Giant (one long low limb); `world/giants.gd` plants them about every 70 m in forest before the forest grows (sites reserved, own seed; seed 1057: 25 giants, 28 mossy fallen logs with convex collision), collision from their skeletons, overgrowth on their limbs (`overgrowth.decorate`). Not in `tree_kinds()`, so the forest mix is unchanged. `capture_tour.gd` has a Giant view.
* **Polish**: limestone and the terrain's rock paint ~13% darker (pale rock read white under the stronger sun); spores larger.
* **Frame rate** (profiled by switching each new piece off; no single culprit, the overgrowth's heavy models were the biggest): the fern basket (~10,000 triangles) and root veil (~8,600) are out of the branch overgrowth, which is also thinner and drawn to 60-70 m; Medium and Low use 2 shadow cascades (High/Ultra 4; `ui/settings.gd` "splits") and a coarser light-shaft volume ("fog_volume" 32/48/64/96); a little less floor carpet. RTX 2060, 1080p Medium, before the forest pass → after it → now: Crash 98→62→82, Jungle 106→56→86, Lake 141→101→120, Summit 105→57→85, Lighthouse night 203→146→185, Lagoon 163→122→158, Plain 96→94→123. Still under the ~110 target in the forest.

Why our forest differs: crowns are a few big modelled triangles per spray (dark shards, sky between); the floor is bare earth with single plants; trunks, rocks and logs are clean; trunks are straight with thin branches at similar heights, nothing frames the view; one dark green everywhere; flat fill light and no shafts; few streams with bare banks; night glow mostly on the ground.

## Scenery pass: plan (3 December 2026)

Goal (owner): the whole island full of beautiful views like the Frontiers of Pandora references (waterfall walls, arches, lookouts over braided rivers, clearings with pools, drifts of colour, overgrown rock, glowing nights). No fixed number of set pieces: **rules so that the entire island is scenic**. Ground: **lush in forest and by water** (open plains keep clumped grass). Night: **Pandora-level glow**, the main night light. Order: scenery steps 6 and 7 first (owner, 3 December).

Why our map doesn't make such views: landforms only arise by chance (falls 3-10 m where a river steps; nothing places landmarks or keeps views open); planting is even scatter with no clearings, edges or framing; plants are singletons, not drifts; the ground is bare; rocks, cliffs and logs carry no overgrowth; 2-3 similar tree layers with shard-like crowns; water is narrow and on the 4 m grid, with no mist; haze ignores the terrain; night glow is sparse, small and flat white, with no bloom.

Steps:
1. Scenic landform rules (spread across the island, not a fixed count): big waterfall walls into basins, gorges, arches, lookout ridges over river plains.
2. Composed planting: clearings with a feature, dense forest edges, colour drifts, fern and moss carpets, emergent giants.
3. Overgrowth: moss and plants on rock tops and ledges, vines down cliffs and arches, giant fallen logs across streams.
4. Water landscapes: pools in clearings, braided gravel streams, marsh flats, mist on still water and low valleys.
5. Crown quality: denser, softer crowns, more varied distant shapes.
6. Night glow, Pandora-level: dense, large, saturated glowing plants along paths, water and forest, glowing ground, bloom on emissive light only.
7. Beauty check: a script that finds and scores views over the whole island and captures the best and worst, day and night.

Progress:

* **Step 6, night glow: done** (`tour/v9-night-glow-before-after.jpg`, `scenery/1057/`). Causes found: glow colours were greyish (`748aa9`, `856bbd`), all at 2.2x under a linear curve with no bloom (pastel white); mushroom caps didn't glow; every plant surface has emission switched on, mostly black, and the plant's light colour was its last surface, so the mushrooms' glow lights were black; only ~340 groups. Now: `ecosystem.NIGHT_COLOURS` (saturated colour and night strength per surface, glowing caps; light colour = brightest glow), the other glow plants saturated; `world/night_glow.gd` (own seed, shared rng restored) plants clusters along every trail (`trails.lines`), on river and lake banks and through the forest, with giant mushrooms in about a third (seed 1057: 503 clusters, ~2,300 plants), and paints glowing moss under them (`glow_map` in `terrain.gdshader`: dots and threads, night only); bloom at night only (HDR threshold 1, levels 3-6, screen blend); 8 brighter, wider glow lights near the player; violet-indigo haze and shade under the canopy at night; fresh water's night shimmer and the moon path toned down (bloom made them slabs).
* **Step 7, beauty check: done.** `world/capture_scenery.gd -- <seed> [spots]` scores views from 400 spots in 8 directions (near/middle/far/sky layering, water in view, relief), prints the scenic coverage (seed 1057: 73% of spots have a view scoring 0.95 or more) and captures the best 8 by day and night and the worst 4. It is the yardstick for steps 1-5.
* Left: orange shelf fungi on trunks read as flat bright paint at night; plains and meadows have little glow (by choice: forest and water).

## Lighting pass: plan (3 December 2026)

Goal (owner): the best light through the whole day and night; sunny days must read as sunny (now every day looks overcast). Reference: Avatar: Frontiers of Pandora screenshots (jungle with falls, sunbeams through the canopy, blue moonlit night). Same models, textures and matte style; only light and colour change.

Owner's decisions: **faked sky and ground fill** (no SDFGI); **real volumetric light shafts on every preset**; **film tone curve with soft bloom** (sun and the brightest highlights only, never leaf gaps); **beauty first**, fit Medium to the GTX 1650 at the end.

Diagnosis (code and tour pictures):
* Fill vs sun: a flat ambient of 0.72 (`cfdde6`) against a sun of 1.2, so shade is ~60% of sunlight (sunny is 10-20%): low contrast reads as overcast.
* Fill has no direction or colour (`AMBIENT_SOURCE_COLOR`): no blue sky from above, no green bounce from below; neutral-white sun, so no warm-cool contrast. No bounce light; reflections off.
* `TONE_MAPPER_LINEAR` at exposure 1 and no glow: highlights clip, the sun can't be brighter, colours stay flat.
* Fog takes the pale horizon colour evenly at every distance: greens fade grey-white.
* Light shafts are a few additive ribbons, not volumetric fog through canopy shadows.
* Medium: 2 shadow cascades to 65 m, no AO; distant land unshadowed; big leaf triangles cast hard shapes.
* Leaves are opaque: no light through backlit leaves.
* Compatibility-era colours under a pale fill, no grading by time of day.

Order (pictures and checks after each step):
1. Light balance and tone: warm, strong sun; sky/ground fill much lower; film curve with exposure per time of day; soft bloom on the sun and highlights.
2. Shadows: more and longer cascades, softer edges, contact shade under rocks and plants, cheap AO on Medium.
3. Leaves: light through backlit leaves, brighter leaf tips against the sky.
4. Atmosphere: volumetric fog for real shafts in forests and canyons (every preset); layered blue-green haze with depth.
5. Colour by time of day: golden morning, bright noon, warm evening, blue moonlit night (retune night against the reference).
6. Frame rate: profile and set the presets.

**Review step 1, water and grass: done (pictures `tour/v9-water-before-after.jpg`, `tour/v9-grass-before-after.jpg`, `tour/water-final/`, `tour/1057-v9-water-after/`).**

* Banks (owner: no sharp edges): `worldgen.raise_banks` now shapes both sides of every fresh-water shore from one smooth signed distance (the water mask blurred over two cells, wandered by noise, own seed): wet margins shelve up, dry ground rises 6 cm/m then falls 25 cm/m behind. The waterline follows a curve, not the 4 m grid, and the 0.25 m lip is gone. Waterfall pools and lips keep their beds.
* `build_fresh_water` drops triangles pulled down to dry ground more than 0.6 m below the water (slanted "fins" over banks).
* `island.paint_fresh_levels` writes the fresh-water level (4 m grid, spread 3 cells) to `terrain.gdshader` (`fresh_map`): a damp, darker margin above every waterline, bank gravel only near the water, the pale plunge-pool bed only under the pool (it painted whole hillsides).
* Fresh water fades into the bed at its edge (vertical depth) and has no white rim; white water at fall feet churns in soft clouds.
* Rapids: steep stream reaches shade as tumbling white water; `karst.dress_water` stands boulders on every 1 m step (own seed, shared rng restored).
* Waterfall curtain (`world/waterfall.gdshader`): its streaks multiplied time by a speed that changed down the sheet, so after a minute they became fine horizontal bands and the fall read as flat water; it was also see-through and sorted behind the river above the lip. Now distance-based acceleration, a precision-safe hash, a full body of water and alpha-scissor (opaque pass).
* Sea: beaches started 1.5 m above the sea (`worldgen.build_height`), a step at every shore. The shore now starts at sea level and rejoins the old profile 25 m inland; the first 20 m offshore shelve gently. Surf (a breathing swash band with a lacy front, by vertical depth) and wet sand (`terrain.gdshader`). Grass keeps 0.75 m above the base sea level (the tide covers the rest).
* Coral is only planted where it stays under the troughs at low tide (`reef.gd`, after the draws).
* Stuck fix: every test-stuck case stood at a Moss Titan's or Cloud Crown's own origin, inside the trunk. `skeleton_collision` builds open tubes of one-sided faces whose winding depends on how each ring turns, so some walls faced inwards: a player walked through them and was trapped inside (the test reported only the floor, "terrain"). The tubes now collide on both sides (`backface_collision`). The bank changes had only made the walks reach these trees more often.
* Checks: test-stuck seeds 1057/2024/77: 1/0/0 freed (was 6/2/5; the last commit 1/0/2), test-new-trees 3/3, test-water 24/24, test-expedition 57/57. Frame rate not re-measured.
* Grass (owner: fuller clumps, no carpet): `grass_tuft_mesh` = three clumps of arched, tapering blades of mixed heights; a seeding variant with straw stalks on open ground and banks; taller, lusher clumps along river and lake banks (drawn after every other draw).

## Review after the v8 pass (1 December 2026, seed 1057, `tour/1057-step4-after/`)

Owner's decisions: **water first**; grass becomes **fuller clumps** (bent blades, mixed heights, seed heads, thicker by water and in sun; still no carpet); **keep the island's shape** (polish surfaces only); **beauty first**, optimise afterwards. No new art direction.

* Water: the waterfall is the river mesh laid over steep cells (a tilted streaked sheet, wedge bank, thin real drop); needs a vertical curtain, rocks splitting the flow, white water and a plunge pool. Marsh pools have 4 m straight outlines and pale rims. Rivers show white blotches on jagged banks. The sea has no surf, swash or wet-sand band; coral planted at 0.45 m depth (`reef.gd`) breaks the surface in wave troughs.
* Coast and ground: some shores are grass straight into the sea; sand turns olive inland; no driftwood, shells or wrack. Forest floor is bare flat earth (no moss, seedlings, small ferns or relief). Trails repeat one pebble stamp.
* Rocks: boulders too pale and smooth, not bedded (no contact shade, moss skirt or grass round the base). Cliff tops cut sharply against grass; large flat faces stretch the pattern; black wavy cracks read as drawn lines.
* Trees and plants: the distant forest repeats the same umbrella crowns; trunks are near-straight columns with little flare, branches poke through, aerial roots end in mid-air; crowns read as separate triangle shards against the sky; mangroves grow on dry grass (`spawn_rules` "Mangrove" allows 10 m from water and grass/beach regions) with angular roots; plants stand alone instead of in drifts; forest edges are a hard wall; strays (floating shelf fungus, floating vine leaf, red stick, camouflage box in Forest 1).
* Light: hard polygon leaf shadows and sawtooth edges (big leaf triangles, two cascades); no AO on Medium; flat grey-green forest interior (no shafts or warm sunlit patches); night mushroom caps blow out white, shelf fungi glow orange.
* Not judged from stills: wind, birds, insects, falling leaves, world sounds.

## Tour findings (1 December 2026, seed 1057)

* Terrain: faceted pyramid hills and sharp creases from the 4 m generator grid; sharp "tent" ridges at the waterfall banks; no erosion detail.
* Cliffs: "cliff" cells are mostly steep grass; real drops are lined with dark, untextured blobs.
* Rocks: towers are smooth grey extrusions; a mushroom-shaped sea stack; boulders dark and blocky; no scattered stones (flat black discs on sand).
* Ground: wetland is flat cobble pattern; beaches bare; forest floor dark and flat, no clutter; no trails.
* Trees: flat triangle leaf cards; trunks repeat as straight columns; the distant forest dissolves into haze.
* Sky: flat gradient, one cloud layer smeared near the horizon, no glare.
* Water: harsh white rims on wetland pools; the waterfall is a flat pale sheet.
* Light: no ambient occlusion on Medium; the forest at night is pitch black.
* Props: plain white boxes with labels (later).
