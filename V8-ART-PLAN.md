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
