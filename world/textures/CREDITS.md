# Texture credits

The photo textures in this folder are CC0 (public domain) from [Poly Haven](https://polyhaven.com), 2K JPG, colour (`_diff`) and OpenGL normal (`_nor_gl`) maps. No attribution is required; this list records where they came from. The game no longer shows any of them: ground, rock and bark are our own painting (`world/ground/`). These are the ones that some model or script still names; the others were removed on 25 December 2026, because every run loaded them for nothing (they are in git's history).

| File | Poly Haven asset | Named by |
|---|---|---|
| `rocky_terrain_02_diff` | rocky_terrain_02 | the "Moss" surfaces in `flora/` (`world/make_flora.gd`), replaced at load by `world/moss.gdshader` |
| `mossy_rock_*` | mossy_rock | `dress_flora_materials()` in island.gd, which is not called |
| `bark_brown_02_*` | bark_brown_02 | the same |
