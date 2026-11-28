# Speed pass and fixes: progress notes (working file)

These notes track the fix and speed pass in `lowlight_island-v7`. Nothing is committed.

## Baseline before the pass

- Medium preset on the RTX 2060, `profile_expedition` (average / 1% low fps):

  | View | fps |
  |---|---|
  | Crash | 100 / 87 |
  | Jungle | 87 / 73 |
  | Lake | 138 / 122 |
  | Summit | 96 / 82 |
  | Lighthouse at night | 120 / 95 |
  | Lagoon | 162 / 132 |
  | Underwater | 109 / 91 |
  | Plain | 108 / 86 |

- Load time: 48.5 s headless (seed 1057). The real windowed start took about 63 s.
- The scene had about 73,500 MultiMesh nodes (plant batches per 28 m cell, averaging about 4 instances each), 25,700 MeshInstance3D nodes and 18,200 StaticBody3D nodes.
  - Each tree was 3 MeshInstances: detail, distant, and a shadow-only caster.
  - The 1,909 boulders were single meshes visible out to 260 m.

## Done so far

- Plant batches now use 56 m cells, with 20 m added to their reach.
- Tree shadow casters are batched by species and 64 m cell (`flush_tree_casters`).
- Boulders are drawn as MultiMeshes per 64 m cell, with collision bodies only (`karst.flush_boulders`).
  - Medium after these three batching changes: Crash 91, Jungle 78, Lake 126, Summit 88, Lighthouse 110, Lagoon 166, Underwater 107, Plain 108. This is no better overall: the draw calls fell, but the fps didn't.
- `world/profile_parts.gd` now prints draw calls, objects and triangles, and restores each node's visibility after a test.
- Crash pad: `worldgen.crash_pad()` runs after all carving, so the start area is at least 2.5 m high and dry. Seeds 77, 1057 and 4242 are fine.
- Delta white patches: river cells lying over the sea at sea level are no longer drawn (`build_fresh_water`).
- Region borders are now decided per 4 m cell, among the 3x3 coarse owners, with a finer warp.
- Cliff stone is grey limestone in both `terrain.gdshader` and `limestone.gdshader`, and ledges are mossier.
- Cliff skinning uses irregular boulder meshes, turned, tilted and overlapping, instead of boxes. The box mesh is removed.
- Night glow:
  - Terrain glow is limited to forest stream banks.
  - Moss on rocks glows (`limestone.gdshader`).
  - Shelf fungi grow on 30% of forest trunks.
- Waterfalls: wider curtains, foam cells at the foot, and a pale pool bed (terrain `COLOR.a`, which makes the water turquoise).

## Still to do

See the coordinator's list: grass on slopes, lagoon at a river mouth, removing old code, the grass palette, far views (impostors, macro colour, hill shading, cloud shadows, aerial perspective), the speed pass, tests and the report.

## Done in round 2 (28 Nov)

- `tree_clearance` uses a 16 m grid over the append-only `tree_sites`, which took grow_continuous_forest from 9.5 s to 5.7 s.
- `build_fresh_water` loops use plain index math.
- The grass bake reads the generator arrays directly, and the grass MultiMesh buffer is filled in one call.
- The generator's noises are typed members (`nz_*`) instead of dictionary lookups, which saved 1.6 s.
- The load is now 39.5 s headless (seed 1057), down from 53.2 s.
- The lagoon prefers a river mouth (`water.plan_lagoon`).
- Removed the dead code: build_cascades, build_fall_cliff, build_stream, build_lake_outlet and ecology.fall_landforms.
  - **Careful:** the line-range deletes also removed the next function headers (loading_screen, batch_forest, on_ridge_path). These are restored.
- The shared grass palette `world/palette.gdshaderinc` is used by both grass.gdshader and terrain.gdshader.
- Impostors (`world/impostors.gd` and `impostor.gdshader`) render 8 frames per species after the build and replace the blobs. They are untested so far.

## Round 3 (28 Nov)

- Impostors work: 58 species. They are grouped into 256 m regions, 45 batches in all (64 m cells gave 707 draws).
- Cloud shadows (`world/clouds.gdshaderinc`, global `cloud_light`), terrain hollow shading (from the grass_height map), a blue-green day haze, and day valley fog are in.
- Waterfalls have their own shader (`world/waterfall.gdshader`).
- `raise_banks` keeps dry cells 0.25 m above the fresh water beside them.
- Medium preset: shadow atlas 2048, shadow reach 65 m, grass reach 40 m, plants at 0.8 of full reach. Low: plants 0.65.
- Medium fps (RTX 2060): Crash 96, Jungle 108, Lake 132, Summit 101, Lighthouse 150, Lagoon 163, Underwater 107, Plain 122.
- **Shell pitfall:** never use `\t` in a grep pattern. The resulting empty line number made sed edit every line. Use awk to find line numbers.
- 28 Nov: Medium fps measured after the shadow, grass and plant cuts (see Round 3). Load time 39.7 s. WORLD-V7.md has the speed-pass section. Waiting on the four tests.
- 28 Nov: tests. Expedition 57/57, water 24/24 (the test now finds a spot 3.5 m deep and a wading point with a real current), stuck passed (50 walks, 3 freed), new-trees passed (14/14). The game is in a runnable state.
- 28 Nov: grass blades toned down (1.12, 1.18, 0.86) to sit with the sward. Final contact sheet in world/review/look/v7-final2, grass check in v7-grass, map in world/review/map.png. Water test 24/24 after its fix.
