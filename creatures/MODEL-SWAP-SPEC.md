# Creature model swap spec (Lowlight Island v3)

> **24 December 2026:** all six creatures now have sculpted models: `creatures/<name>/<Name>.glb`, with a colour, a normal and an ORM picture beside it (the blue of the ORM is what glows). They open in Blender with their skeletons, so use those as the reference: the files in `templates/` and `previews/` show the old bodies. After changing a model, run `build_creatures.gd -- --only <Name>` and then `animate_creatures.gd -- <Name>`. The rules below still hold.

The game's creature animations are stored apart from the models, in `creatures/<Name>_anims.res`. They move **bones by name**. A new, more realistic model plays every existing animation unchanged if it follows the rules below. Give this file and the files in `creatures/templates/` to whoever makes the new models (for example ChatGPT, or an AI 3D generator plus Blender).

## Files to hand over
| File | What it is |
|---|---|
| `templates/Hollow.glb`, `templates/Veilcap.glb`, `templates/Thornback.glb` | The current models **with their skeletons**. Open them in Blender as the size and pose reference, and keep their armature. |
| `templates/<Name>.bones.json` | Every bone: name, parent, and joint position in metres |
| `previews/*-turnaround.png`, `previews/lineup-*.png` | The intended look and colours |
| `previews/*-poses-*.png` | What every animation does |

## The rules

1. **Same skeleton.**
   - Use the template's armature. Keep **every bone name and the parent/child hierarchy exactly**, including fingers, claws, jaw, cap and stalk bones, root-tendril bones and back-spine bones.
   - Adding extra bones is fine (the game ignores them). Renaming or removing a bone breaks the animations that use it.
2. **Same rest pose.** The model must be built in the template's pose:
   - standing upright
   - arms hanging down at the sides, palms facing the body
   - legs straight
   - the Hollow's forward hunch and the Thornback's crouch as in the template

   Don't use a T-pose or A-pose. The animations are rotations from this pose.
3. **Same proportions.**
   - Joints should sit within about 5 cm of the template's joints (see `bones.json`).
   - Small changes (a thicker body, sharper head, longer claws) are fine. Moving joints changes how the animations look.
   - If a joint must move, edit the armature's joint to match, and give me the new GLB. The animations will still play, but large changes need re-checking.
4. **Orientation and units:**
   - metres, +Y up, the creature **faces −Z**
   - the origin is at ground level between the feet
   - no scale or rotation left on objects (apply all transforms before export)
5. **Skinning:**
   - the mesh is weighted to the armature (in Blender: parent with automatic weights, then fix problem areas)
   - at most 4 bone influences per vertex
   - skin weights must follow the bone that should move each part: mushroom caps on `capN`, stalks on `stalkN`, root tendrils on `rootsNa/b`, back spines on `thornA/B_*`, claws on `claw*`, the jaw on `jaw`
6. **Glowing parts** (Veilcap gills, Thornback eyes):
   - put them on **their own material** named `Glow`, with an emission texture or colour
   - the game turns their glow up at night and down by day
7. **Textures** (for realism):
   - PBR set per material: base colour, normal map, roughness (optionally AO), 2048 px or smaller
   - embedded in the GLB
8. **Budget** (several creatures on screen, GTX 1650 target):
   - ≤ 30k triangles each, ≤ 3 materials
   - optionally a second, simplified copy (≤ 6k triangles) named `<Name> distant.glb` for far away
9. **Export:**
   - one GLB per creature, named `Hollow.glb`, `Veilcap.glb` or `Thornback.glb`
   - mesh and armature only; **no animations needed**, since the game's own are used

## What happens when you bring a new model
I import it, check the bone names and rest pose against the template, apply the game's materials (glow and day/night), and play every animation on it in the pose-sheet preview (`creatures/preview_animations.gd`). Anything that bends wrongly (usually skin weights) gets fixed before it goes into the game.

## If a new model can't follow the template skeleton
For example, it came from a generator with its own rig, or it has different body parts:
- **Humanoid** (Hollow, Veilcap): its bones can be renamed and lined up to this skeleton (retargeting). Some animations may need small corrections.
- **Anything else:** the mesh can be re-skinned onto this skeleton automatically, as long as it stands in the template pose with similar proportions. Body parts the skeleton doesn't have (extra limbs, more caps) won't animate until bones and animation for them are added.
