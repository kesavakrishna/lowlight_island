# Texture credits

All textures in this folder are CC0 (public domain) from [Poly Haven](https://polyhaven.com), 2K JPG, colour (`_diff`) and OpenGL normal (`_nor_gl`) maps. No attribution is required; this list records where they came from.

| File | Poly Haven asset | Used for |
|---|---|---|
| `brown_mud_leaves_01_*` | brown_mud_leaves_01 | forest floor (`tex_ground`) |
| `leafy_grass_*` | leafy_grass | open ground (`tex_grass`) |
| `rocky_terrain_02_*` | rocky_terrain_02 | moss (`tex_moss`) |
| `cliff_side_*` | cliff_side | limestone cliffs and rocks (`tex_cliff`), shown in greyscale |
| `mossy_rock_*` | mossy_rock | boulders and stone models (`tex_rock`) |
| `bark_brown_02_*` | bark_brown_02 | tree bark (`tex_bark`) |
| `river_small_rocks_*` | river_small_rocks | stream beds and banks (`tex_pebbles`) |
| `coast_sand_01_*` | coast_sand_01 | beaches and the sea bed (`tex_sand`) |

The `.import` files set VRAM compression with mipmaps. The global shader parameters are declared in `project.godot` under `[shader_globals]` and sampled through `world/detail.gdshaderinc`.
