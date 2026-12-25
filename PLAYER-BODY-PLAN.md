# Player body and arms: plan (December 2026)

> **24 December 2026 (Kesav): the arms and the co-op body are done, with a new model.** He chose "something more worn and scary" than the passenger below: the survivor in `player/survivor/`, used by `player/arms.gd` and `player/teammate.gd` (see CLAUDE.md). What this plan decided still holds: one person, one skin and one outfit for your hands and the body your friends see. **Still open from it:** your own body and legs when you look down, and your own shadow (stage 4). Both can use `Survivor.glb` as it is. The passenger (`build_passenger.gd`, `player/passenger/`) is not used by the game.

## The owner's decisions (5 December 2026)

* The arms in `player/arms.gd` look like cartoon tubes. They should become realistic arms that match the game's look: true-to-life shapes and proportions, matte and softly shaded (the Canopy Realism rule for trees).
* **Option B:** the shapes start from a free, open-licence human base mesh. Our own code does all the rigging and animation: IK, climbing holds, swim strokes, gestures and walking.
* **Full-body awareness:** your body and legs show when you look down.
* **The player is a passenger** (for now): ordinary travel clothes, no uniform.
* **Your own shadow is on.**

## Licence

* The source is the MakeHuman assets: the base mesh, shape targets, the default skeleton and its weights, the system skins and system clothes.
* Since 2020 these are CC0. Exported models are CC0 and allowed in commercial and closed-source games:
  * https://static.makehumancommunity.org/oldsite/faq/what_changed_regarding_the_license_in_2020.html
  * https://static.makehumancommunity.org/makehuman/faq/are_makehuman_files_free.html
  * https://static.makehumancommunity.org/assets/assetpacks/index.html
* The MakeHuman program is AGPL. We use only its asset files (`.obj`, `.target`, weights), never its code.
* User-contributed community assets can be CC-BY or other licences. Use **CC0 only**. Check each file before using it and log it in a CREDITS file, the way `audio/CREDITS.md` does.

## How it fits together

* **What you see:** the body without its head, plus the current first-person arms on a separate camera layer. The body's own arms are hidden from your camera, so the hands stay clean and controllable.
* **What friends see, and the shadow:** the full body with head and arms, from the same model and skeleton. Later, the multiplayer model is this same body.
* **One skeleton, one skin, one outfit:** the first-person arms come from the same mesh and wear the same sleeves, so they always match the body.

## Stages

1. **Base character from the CC0 assets** (a tool script in code, no MakeHuman app needed):
   * read `base.obj`, apply shape targets for an adult passenger of average build, and simplify the mesh (about 12–18k triangles for the body, more detail in the hands);
   * keep MakeHuman's default skeleton weights where they help;
   * add 3-joint fingers and a 3-joint thumb.
2. **Skin and outfit:**
   * Skin: a matte shader with painted colour variation (knuckles, fingertips, palms, creases), baked shading between fingers and in creases, soft fine detail, light subsurface scattering, and survivor dirt and scratches.
   * Outfit: rolled-up shirt sleeves, travel trousers and shoes, from CC0 system clothes or built in code. Optionally a watch showing the game time.
   * Wet and mud states later.
3. **Arms onto the new model:**
   * The arms in `player/arms.gd` switch to the new mesh with the same IK, climbing holds, swim and gesture logic. `test-arms.gd` keeps passing.
   * The arms get their own narrower view angle (about 60°), so they don't stretch.
4. **Body and legs in first person:**
   * Code-driven walking, running, crouching and strafing, in step with `sound.stride_left`, with feet planted on slopes, roots and rocks by checking the ground.
   * Turning on the spot, jumping and landing, feet on the bark while climbing, legs kicking while swimming, feet on branches up a tree.
   * The body is offset so your feet sit where you expect them, and the torso bends with your view.
   * The body uses the same depth pull as the arms to stay out of trunks and rocks.
   * Your own shadow from the full body.
   * Fallback if code walking looks robotic: CC0 motion-capture cycles, licence checked, blended and planted by code.
5. **Animation polish:** left and right never mirror exactly, fingers close one after another, small springs and settling, palms turned to the curve of the trunk.
6. **Later:** multiplayer reuses the full body.

### Status (5 December 2026)

Stages 1 and 2 are built and waiting for the owner's approval of the look. Stage 3 starts only after that.

* Build with `engine/Godot_console.exe --headless --path . --script player/build_passenger.gd`, about 3 s. It writes `player/passenger/Passenger.scn` (8.4 MB, textures compressed inside).
* Review with `player/preview_passenger.gd` (windowed). It writes 10 pictures to `world/review/passenger/`.
* Details: 74 bones, with MakeHuman's own 3-joint fingers. The body skin under the clothes is removed, leaving 7,746 of 13,378 body faces, so no mesh simplification was needed.
* Different from the plan, for the owner to decide:
  * The shirt (`male_casualsuit03`) has long sleeves. Rolled-up sleeves would need a different shirt or a cut in code.
  * There is no watch.
* Known look issues:
  * The hair has a hard cut-out hairline. It is not seen in first person, but matters for co-op.
  * Seen from the eyes, the legs are mostly hidden by the chest. The stage 4 camera offset and torso bend handle that.
* Godot details:
  * The shaders write `POSITION` unconditionally. A conditional write leaves it unset.
  * Headless builds need `PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)`, or the textures are saved empty.

### Survivor look (5 December 2026, paused)

**Paused:** the owner found the result of steps 1–2 ugly and will come back to it later. Nothing below is used in the game.

The owner's target is `player/reference/survivor.png`, an image the owner made, so copying it is fine. It shows a red quilted puffer jacket open over a dark top, a dark ribbed beanie, a short beard, a backpack with a bedroll, a belt with pouches and a flashlight, dark jeans and brown hiking boots. Everything in the CC0 pack that doesn't match is built in code. The steps:

1. **Head (done, in review):**
   * About 38 years old, with MakeHuman's middle-aged skin.
   * Beard, side hair and eyebrows grown as strand shells (`player/fur.gdshader`, `shell_mesh`). There is no hair card any more.
   * A ribbed knit beanie fitted to the scalp, with a cuff (`beanie_mesh`, `player/knit.gdshader`).
   * Fine skin relief from the skin photo (a normal map made at build time).
2. **Hands (done, in review):** per-pixel detail drawn from the finger joints in `player/skin.gdshader`:
   * wrinkles over the knuckles;
   * creases on the palm side;
   * tendons on the back of the hand;
   * reddened knuckles.
   The mesh's CUSTOM0 holds the rest position so the detail moves with the skinning.
3. Jacket, dark top, jeans and boots.
4. Backpack, bedroll, straps, belt, pouches and flashlight.

## Review and checks

* Each stage ends with a review sheet:
  * close-ups of the model from the side, the front and the palm;
  * the same poses in the game: daylight, under the canopy, at night with the flashlight, under water;
  * looking down while walking, climbing and swimming.
* The owner approves the look of stages 1–2 before stage 3 starts.
* Measure the frame rate against 60 fps on a GTX 1650 (Medium preset) after stage 4.
* Checks: `world/checks/test-arms.gd`, extended for the body (feet on the ground, no clipping, shadow present), plus sound, water, expedition and creatures.
