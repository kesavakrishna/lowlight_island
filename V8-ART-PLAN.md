# v8 art pass: plan

The owner's decisions after the island tour (1 December 2026). Tour pictures: `world/review/tour/1057/` (run `world/capture_tour.gd -- <seed>`).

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
2. **Rocks and cliffs**: limestone walls on real cliffs, sculpted boulders and outcrops, scree and stones over the terrain, better towers and sea stacks.
3. **Trees and forest**: fuller crowns, trunk variety, distant forest, ground clutter, wetland planting, trails.
4. **Sky and light**: layered clouds, sun glare, sunsets, readable night, ambient occlusion on the forest floor, the waterfall and the wetland water's rims.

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
