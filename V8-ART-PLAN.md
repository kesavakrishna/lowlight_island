# v8 art pass: plan

The owner's decisions after the island tour (1 December 2026). Tour pictures: `world/review/tour/1057/` (run `world/capture_tour.gd -- <seed>`).

## Next session: start here

**Speed pass, second part (26 December 2026; RTX 4060 laptop with nothing else running, release build, 1080p Medium, seed 1057).**

* **The frame rates of 24 December below are too good; don't compare with them.** `profile_costs.gd play` never ran the game step or the light update: its lambda kept the empty list it was made with. It does now.
* Before → after, as in play (averages of two runs before and four after; one run differs from the next by up to 0.5 ms):

  | View | Before | After | The card alone needs |
  |---|---|---|---|
  | Crash site | 16.7 ms (60 fps) | 12.5 ms (80 fps) | 10.5 ms |
  | Crash site, dusk | 19.2 (52) | 15.0 (67) | 10.1 |
  | Crash site, night | 17.9 (56) | 12.6 (80) | 10.1 |
  | Jungle | 14.1 (71) | 10.5 (95) | 8.9 |
  | Summit | 19.3 (52) | 15.9 (63) | 10.2 |
  | Beach | 8.9 (113) | 5.3 (188) | 3.7 |
  | Running 160 m, jungle to summit | 16.4 (61) | 12.1 (83) | not measured |

* The speed changes leave the look as it was: of 17 views at a fixed frame (day, dusk, night, on and under water, running) 13 are the same picture, and the other four differ in at most 148 of 1.4 million pixels, nearly all by 1 step of 255.
* What was slow:
  * **Rebuilding materials (about 3 ms).** The engine rebuilds a material when anything is written to it, even the value it had, and every material that reads a global picture when that picture is swapped. The night glow was written to 242 materials every frame, at noon too; now only when it changes (`update_light`). Each of the 84 stretches of water had its own copy of one material, and the ripple picture is swapped every frame; now there is one per kind of water (`water.make_material`), so don't set anything on it for one stretch.
  * **Asking what is in reach (0.3 to 1.2 ms).** Of the 44,000 batches of plants and stones, some 42,000 are always further off than they are drawn, but the engine asked each one for every picture. `world/out_of_reach.gd` switches whole 64 m squares of them off. It draws exactly as many things as before.
  * **Far bodies, lamps, stalkers (0.3 to 0.5 ms).** A creature more than 120 m away moves every fourth frame (`voices.gd`; the Lowlight always in full), the lamps look up what hunts once a frame, and the stalkers remember where the fords are.
* What limits the frame now: the processor hands over the draws, and the card is close behind. ~110 fps here (60 on a GTX 1650) is out of reach at the crash site and the summit with this look: the card alone allows 95 and 98.
* What a draw costs: about 4.4 µs for something you see (it is drawn twice: depth first, for SSAO, then colour), 1 to 1.8 µs in a shadow.
* Tried and dropped, all at the summit or the crash site:
  * boulders in 128 m cells and light plants over 2×2 cells: 2,494 → 2,376 draws, no clear gain;
  * each plant's shadow as one piece: 340 fewer shadow draws, but 1,300 more pieces to look through cost as much;
  * a simple stand-in for boulders beyond 110 m: at best 0.35 ms;
  * stones baked into one mesh per patch: over 500 MB of the card's memory;
  * one material for materials that are the same: under 0.1 ms.
* Left: bark, moss and leaves in one material could save 1 to 2 ms of processor time at the summit, but costs the card, which is the limit on a GTX 1650. Drawing on its own thread would help most, but Godot calls that experimental and it has known crashes: ask the owner first.

**Things that were gone while you stood beside them (26 December 2026).** The engine measures how far off a thing is from the middle of its box, so a mesh or batch that is bigger than its draw distance is gone at its own edges.

* **Fish, frogs, moths and crabs** are grouped in squares: 441 of 2,201 fish and 90 of 256 frogs could never be seen from 5 m away. Now a group's spread is added to its reach (`critters.see_from`), in squares of 64 m instead of 128. It costs less than 0.1 ms.
* **Small forest streams and puddles** were one mesh each for the whole island, drawn within 160 m of its middle. On seed 1057 not one of the 764 places along them showed its water to somebody there: you saw only the wet bed. Drawn everywhere, those sheets looked like plastic by day and like a pale footpath in the shade, so they are gone: `terrain.gdshader` draws the water itself, between the stones of the bed (`brook_map`), with ripples that run downhill and the sky mirrored in it. `test-speed.gd` now checks that nothing is gone while you stand at its edge (run it in a window: headless, batches have no box).
* **The drifting spores** round the glowing plants at night (`night_glow.build_spores`) were 13,500 in one batch, drawn within 70 m of its middle, so since v9 they had shown near one spot of the island only. They are drawn in 64 m squares now (Kesav's choice). By day each was a faint pale square: the mist is added to the whole quad of a glow, unless its shader says `fog_disabled`.

**Speed pass (24 December 2026; RTX 4060 laptop, 1080p Medium, seed 1057).** Tools: `world/profile_costs.gd` (what each part costs at a view, by switching it off; `play` keeps the game step and the light update running as in play; `split` splits the frame into drawing and everything else) and `world/profile_scripts.gd` (every per-frame script and the game step, timed call by call).

* Fixed, with the look unchanged (`world/checks/test-speed.gd` compares the new lookups with the old full scans):
  * The climb prompt (the HUD and the hints) and "which tree am I standing in" scanned all 2,500 trees every tick (1.7 + 1.1 ms). They now use an 8 m grid (`index_perches`): 0.02 ms.
  * The twelve water stalkers each asked whether the player was in the water every tick, by day too (0.7 ms). Now it is asked once per survivor.
  * The HUD set its text up to a dozen times a tick; now once.
  * Together: the game step (`step_world`) went from 4.0–4.7 ms to 1.2–2.1 ms a tick.
  * The shadow-only trees reach 60 m past the preset's shadows (`set_shadow_reach`: Low 130 m, Medium 160 m; High and Ultra keep 230 m). That is 54–111 fewer shadow draws and about 0.5 ms on Medium. Pictures at a low sun (game time 40 and 135, five views) are identical.
* Tried and dropped: batching sparse plants over 2×2 or 3×3 cells. It looked identical and cut 60% of the batches, but a bigger batch is drawn from further away with all its plants. That put 60% more triangles through the shadow pass, and the card went from 9.7 to 12.9 ms at the summit.
* What limits the frame here:
  * Drawing takes 9–15 ms: handing over 800–2,800 draw calls, then waiting for the card. (That everything else takes only about 2.5 ms was wrong: see the second part above.)
  * Half resolution, MSAA off or SSAO off make the card faster but not the frame. Sun shadows off saves 2.2 ms at the summit (1,263 shadow draws).
  * Direct3D 12 is five times slower than Vulkan here, and fullscreen is no faster than a window.
* Frame rate, before → after (old and new code run in alternation, twice, with the game step running, we thought: see the second part above): no measurable change on this laptop. Crash is about 13 ms (77 fps), Jungle 12.5 ms (80), Summit 16 ms (62) and Crash at night 13.5 ms (74). Here the frame is set by drawing and the card, so the processor time saved shows only where the processor is the limit. The next real gains are in drawing: plants are 3–6 ms and sun shadows 2 ms of the frame.

**Loading time (24 December 2026; same laptop, seed 1057, with another game running).** The island is exactly the same as before. `world/build_digest.gd` hashes everything a build makes (the generator, the island's data, every node, mesh, plant batch and collision shape). Seeds 1057 and 4242 give the same digests before and after, in the editor and in a release build.

* Build time, before → after: 71.6 → 53.4 s in a release build (the shipped game, `Build-Windows.ps1`), and 87.2 → 68.7 s in the editor.
* **Threads off again (24 December 2026, the owner's choice).** In the soak test one host crashed in a worker thread while it generated the island: a call through a null pointer, with no Godot crash report (that covers only the main thread). That was about one threaded build in a hundred that day; 45 stress builds did not repeat it, and reading the loops found no shared write. The loops now run on one thread (`each_row`), and the island is the same to the last bit (digest). A release build takes about 64 s (75 s against 63 s threaded, back to back on a busier laptop), so the loading work still saves about 8 of the 72 s. The threaded version is in commit 2d6abc8. **Cause found the same day:** a Godot bug, godotengine/godot#124010 (open, in every release up to 4.8; a fix is proposed in #124887). The first time an untyped operator runs, the engine caches the operand types and then the function to call, and a second thread arriving in between calls a null pointer. The Windows crash dump put the crash at that spot, in `build_topology`'s `match` on water kinds (a match on named constants compiles to untyped operators). A small script with such a match on every thread crashed in 5 runs of 5, and the same tests as typed `if`s ran 5,000 rounds without a crash. Builds repeated in one process could not show it, because only a process's first run fills the cache. The owner's choice: one thread until a Godot release fixes it.
* What changed:
  * The generator's grid loops (island, regions, height, topology, blur) and each terrain tile's ground run on worker threads (`gen.each_row`). A loop body writes only its own row's cells, through a local; writing a member or a list's element from several threads crashed the release build. `test-speed.gd` builds the ground twice and checks that the two agree to the last bit; a race planted on purpose made 55,000 cells differ.
  * In a debug build (the editor), every call into the engine takes one global lock. Loops that call noise get at most 4 threads there: with 8 they ran three times slower than with 6. A release build gives them every thread.
  * `smooth_height` (2.2× faster) and the coast, weight and fresh-water lookups are written out, with the same sums in the same order. `trails.bare()`, asked 180,000 times a build, looks only at the floors near it.
  * The loading bar's stage times (`LOAD_PLAN`) are measured again, with the loading screen showing.
* Where the time went with threads (release build, loading screen showing, in seconds): ground and water 7.1 (water 4.7), terrain 4.6, the forest 11.0, forest floor 2.8, grass 5.5, cliff skins 5.3, floor cover 2.2, clutter 3.0, far forest 3.0.
  * The renderer takes in the build's 70,000 meshes and plant batches as frames are drawn: about 5 s in all. Fewer, bigger batches (the drawing work) would cut this.
  * The forest, the cliff skins and the other placement draw from the island's shared `rng` in order, so they can't be threaded without changing the island.

**Drawing (24 December 2026; same laptop, release build, Medium, 1920×1080, with another game running).**

* The distant plant models (they cast no shadow) are batched over 3×3 cells: 2,593 batches instead of 6,327. Each plant still fades in and out at its own distance, so the pictures are the same: 7 views taken at a fixed frame differ in at most 0.04% of their pixels, by rounding. The main pass has 46–69 fewer draw calls (Crash 780 → 734, Summit 1,500 → 1,431), and the card's time is unchanged. `test-speed.gd` checks that they are the same plants. (Merging the batches that cast shadows was dropped in the speed pass: see above.)
* The weather station's mast light redrew its shadow every frame, because the station's ajar doors moved every frame. In Godot, anything a light shines on that moves redraws that light's shadow, even when the light's caster mask leaves it out. Doors now move in half-degree steps (8 mm at the edge), so the mast light redraws on 1 frame in 5: 1.0 → 0.3 ms at the summit.
* Not done: small plants (under 2 m) without sun shadows would save 0.4–1.4 ms per view, but the ground in the open looks flatter. The owner kept the shadows (24 December, from before/after pictures). Keeping small plants out of the torch's shadow saves nothing measurable: the torch's 3 ms at the crash site at night comes from the big plants and trees.
* Still the dearest views: Summit about 14.5 ms, Crash 11.6, Jungle 11.1, Crash at night 11.7 (with the torch, 12.9). (Without the game step: see the second part above.)
* Nights (late on 24 December 2026, made without a graphics card, so only the drawing was counted, not timed): the moon's shadows reach 55% of the preset's distance instead of 90%, and the shadow-only trees follow (`update_light`). A prop is drawn up to 80 times its own size away (`FAR` in `world/props.gd`), so a chair to about 100 m. At eight places at night, with the torch, that is 15,874 → 14,373 draw calls together (the marsh 1,293 → 936, the cabin 3,148 → 2,887). Side by side, the pictures look the same. **To do: run `Measure-Speed.cmd` on a real card.** It takes about five minutes and writes `world/speed.txt`: the frame rates, and what each part of the picture costs at the crash site at night and at the summit.
* Tried and left out: letting the hills hide what is behind them (occluders made from the ground). It drew 4–30% fewer things, but it costs processor time every frame, and whether that pays can only be seen on a real PC.

**Current state (4 December 2026, late).** Read this block first; the older notes below it describe how the work has been done.

* **Since 23 December 2026 everything goes to `main`** (CLAUDE.md). On 4 December nothing since `bd6b185` had been committed, and the work was meant for branch `world-v7`, now the tag `archive/world-v7`.
* **The latest work is the Verdant pass** (section below): 31 code-built models in the owner's favourite broad-leaf style, rocks and pebbles, grass instead of ferns, fewer trails, greener terrain and calm water below waterfalls. Play it with `Play.cmd`.
* **Checks after the Verdant pass, all passing:**
  * expedition 57/57
  * water 24/24
  * branch pursuit 7/7 (one sub-case 8/9, as before)
  * branch climb 4/4
  * tree ground
  * new trees (26/26 climbs, every species planted)
  * stuck (1 of 50 freed)
  * jump-lod 7
  * creatures 26/26

  The log is `world/checks-verdant.log`. In that log, test-jungle-v2 and test-water-fit exited 0 without printing PASS lines; their output wasn't inspected, so rerun them and read the output. `world/run_checks.ps1` used to hang forever in `smoke_island.gd`, which fails on the pre-v7 geography. Since 23 December 2026 it leaves out that check and `test-open-world-v2.gd`, and stops any check after 45 minutes.
* **Owner's review of the plains and forest edges** (pictures: `world/review/tour/1057/Plain low 1-2.jpg`, `Edge into forest 1-2.jpg`, `Edge along 1-2.jpg`; views added to `world/capture_tour.gd`, filter with `-- 1057 "Edge,Plain low"`):
  * Good: plains and forest share one grass and one palette, and the line where the near grass ends doesn't show.
  * Open:
    1. The plains still read as separate tufts on smooth green, not a full lush meadow. Next: double the short grass layer in `world/floor_cover.gd` and add a low ground-covering layer, then measure the frame rate.
    2. Small orange-brown diamond specks (likely falling leaves) float at grass height. Make them smaller and rarer.
* **Not done yet:** the frame-rate measurement after the Verdant pass (`world/profile_expedition.gd -- 1057 Medium`, windowed). Before the pass, Medium ran Crash 56, Jungle 60, Summit 63, Lake 95, Plain 99 fps on the RTX 2060. The extra grass layers, boulders and rock collisions may cost frames.
* **Still waiting on the owner:** the speed step (70+ fps in forest with 2x MSAA kept), the bug list and the swamp.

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

## Horror look (23 December 2026, Kesav)

Kesav wants the island to feel like a horror game. This goes against some of the decisions in this file, so **tanoojyt should see the pictures before it goes into `main`**:

| Before | Now |
|---|---|
| Sunny days must read as sunny | Overcast, misty days |
| Warmer horizons and sunsets | A dull, rusty dusk |
| Glowing nights, Pandora-level | Cold, dark nights with a faint, sickly glow |
| Fantasy plants: keep as they are | Same models, but faded leaves and dried, blood-brown petals |
| Signs floating over places and items | A place's name shows once, on arrival; item tags only from close by |

* To go back or meet in the middle, change `GLOOM` in `island.gd` (0 is the old look).
* Three fixes don't depend on it. The flashlight, flares and lamps are brighter, because their old values barely showed under Forward+. Wood built in code is brown again; its colour was being converted twice, which made it nearly black. Fireflies fade out right in front of your eyes.

**Second pass (24 December 2026).** Kesav asked for "a Phasmophobia type environment": ordinary places where something went wrong, hardly any light but your own, and quiet warnings before anything happens. The feeling is the reference, never the assets: every model here is original.

* **Every place is furnished** (`story/dressing.gd`): the two halves of your plane, cabin, station, lab, hut, camp, village, watchtower, lighthouse, shipwreck, sunken plane and mine. The props are six kits in `props/`, placed by name through `world/props.gd`. Pickups are models of what they are.
* **Quiet warnings.** Lamps and flashlights falter near a creature, the insects fall silent, doors left ajar sway and creak, the coat and the doll turn to you while you look away, and indoors at night there is sometimes a knock in the wall. None of it changes a rule.
* **Creatures:** all six are sculpted models with new movements, and all have voices (SOUND.md). The sleepers in the mine huddle and rock; Hollows and the Lowlight hammer on the lighthouse door.
* **The rescue ship** sails in at dawn and comes alongside the jetty.
* **Flashlight:** it fades more slowly with distance (`TORCH_LIGHT`, `TORCH_FALL`), so a pale face up close is no longer burnt white.
* **Main menu:** the lighthouse at night, from the game itself. The lamp flashes three times and goes dark, and something is out there when it does.
* Fixed on the way: the sunken plane with its medical kit and page was buried 8 m down; the village could stand in a lake; the Mire Stalker swam and the Glider flew backwards.
* Not measured: the frame rate, and how any of this looks on a real graphics card (it was made and checked with a software renderer).

**Third pass (24 December 2026): light in the dark, and an island that gets angry.** Kesav: in Phasmophobia it is not the ghost that scares you, it is the place around it. He chose this look from test pictures of the same cabin four ways: as it was, with only more realistic effects (hardly any difference), only darker (a black screen), and the mix below. **tanoojyt should see it too: it replaces the "dark but readable" night in the table above.**

* **What shows a creature is the light behind it.** At night the even fill light is nearly gone (`1.0-GLOOM` in `update_light`), and mist takes its place: thick among trees, thin in the open so that it doesn't hide the sky. It catches the moon, the lamps and your beam. At `GLOOM` 0 the readable night comes back.
* **Lamps** are strong enough to spill out of a doorway, and look dimmer from inside the room, as if your eyes had got used to it. Lantern posts (`dressing.lamp_post()`) light only their own patch of ground: a lamp in front of a creature puts it in plain view and spoils it.
* **The flashlight** has a narrower beam that reaches further, a little spill round your feet, and gets weaker the closer something is, which also keeps a pale face from being burnt white.
* **Skin:** light sinks into the creatures and comes out red where they are thin (`creature_skin.gdshader`). Off on the Low preset.
* **The island's mood** (`world/mood.gd`): during a hunt the lamps die one by one, mist and wind close in, doors slam and jam (`world/doors.gd`) and your flashlight cuts out. Rules in STORY.md. The alert number and the distance to the Lowlight are off the screen.
* From Kesav's list of effects, already in the game before this: procedural patterns, normal and roughness maps, ambient occlusion, soft shadows, caustics, volumetric fog, bloom, and a film tone curve. Left out on purpose: a rim light (an outline makes creatures easier to see), planar reflections (they draw the island a second time), and ACES (it turned twice as much of the cabin picture pure black as AgX does).

**Fourth pass (24 December 2026): what was left.** Kesav picked all three groups of a list of unfinished assets, and asked for the cave and the lookout to come up to the surface.

* **On the screen:** nothing you don't need right now, no floating labels (rules in CLAUDE.md). The map and the pages are ink on old paper. How close something is to noticing you is your own heartbeat, not a number.
* **Your hands make sounds**, and creatures hear the loud ones. The decoy is an alarm clock you can see, and you can throw it by day.
* **The cave and the lookout were buried** on most islands. Both stand on the ground now (`world/hideouts.gd`), furnished by whoever hid there before you. Screens, platforms and the cave door are weathered planks.
* **Moths circle the lamps at night and scatter when something comes near.** Frogs and fish are models; a frog's eyes shine back at your flashlight.
* **You and your friends are the same person:** worn, bandaged, hood up, a rag over the mouth. A friend is a hooded shape until your light finds the eyes. That moment of doubt is on purpose.
* An icon of its own.
* **You have a body** (`player/own_body.gd`): look down and there are your legs. Your shadow falls on the wall between you and every lamp, and at first you won't know it is yours. That is on purpose too.
* Seeds: the cave's levelled ground can shift a few trees (seed 7 has 27 fewer of 4,132). Every story site stays where it was.

**Fifth pass (25 December 2026): buildings, sea, faces, small animals.** Kesav picked all four.

* **Buildings:** the cabin, the weather station, the hut and the flooded lab were plain boxes. They are built board by board now (`props/rooms/`, `props/lab/`): peeling weatherboards, torn wallpaper, checkered lino, rusted iron, poured concrete. Boards are missing and windows are broken for real, so lamplight leaks out at night and you can look in. What you walk into is still the old boxes, so nothing changed in play. The wind gauge on the station's roof spins up when something hunts you.
* **The sea** is grey silt under dark water: a third as clear as before, and darker the deeper you dive. Dead coral and stands of kelp all round the island, a wooden wreck off the boat's beach, a whale, an anchor by the lighthouse, lost nets. **The drowned** stand tied to stones round the wreck and off the jetty; they turn to you when you look away and do nothing else, ever.
* **The Hollows were people.** Each one wears what is left of its clothes (`creatures/wardrobe.gd`): a miner of 1951, a passenger of the plane of 1962, a researcher of 1984, a climber, a fisherman. Which one you meet depends on where you are: miners by the mine, fishermen by the hut and the lighthouse. Their skin and height differ a little too. The clothes are cut to the body and moved by its bones, so every movement fits them, and they are only for the eye.
* **Four different players** (`survivor_body.outfit()`): bare hood and pack, a drifter in a bush hat and cape, a caver in a lamp helmet with a rope, a courier in goggles and a scarf with an old radio. You wear yours too: your shadow has the hat. Nobody carries a weapon.
* **Crows, bats and crabs** (`world/wildlife.gd`). Crows sit in flocks on roofs, wrecks and open ground. Nobody creeps up on them: run at them and the whole flock goes up, and everything nearby hears it; and when a flock goes up where you aren't, something else is there. By day they wheel over the places where people died. Fruit bats hang in the mine, the cabin and the cave, and pour out past you when you wake them; at nightfall they stream out of the mine. Crabs keep out of your way along the tide line. All of it moves in shaders, so it costs almost nothing.
* **The sea used to show inside lakes** whose bed is lower than the sea: the white foam on the lab's floor was the sea. `water.gdshader` now draws it only where the water map says sea.

**Sixth pass (25 December 2026, evening): ground, plants, storms, endings.** Kesav picked all four.

* **The ground** is laid from eight materials of our own painting (matted grass, dead leaves, mud, trodden earth, sand, gravel, cracked limestone, moss; no photos), in `world/ground/`. `terrain.gdshader` still decides what lies where from the terrain's vertices and the painted maps; where two materials meet, the higher one shows first, so grass stands out of mud. Mud and everything near water is dark and shines, and puddles stand in the hollows. The rocks use the same pieces (`limestone.gdshader`): cracks, lichen, dark streaks below the ledges, black slime up to the tide line, ragged moss.
* **What lies on it** is the kit `props/ground/`, placed by `world/clutter.gd`: rotten logs, branches, curled leaves, creeping roots; and along the beach driftwood, bits of boats, shells and a dead turtle. You step over a log instead of walking through it (its own collision layer, which only the player meets; the player moves with `clutter.walk()`, which lets you up its sides on any slope, checked by `world/checks/test-logs.gd`).
* **Waterfalls** (`world/falls.gd`) are still one full curtain (owner), but it falls as real water does: glassy at the lip, pulled longer and whiter as it speeds up. Real mist at the foot takes the light of the moon and your flashlight, and the rock round a fall is wet.
* **Rivers** run all the way to the sea, and their last stretch follows the tide. Where the tide fills a hollow behind the shore, it is still, dark water like the river's, not white surf.
* **Plants up close:** nothing out there is healthy any more. Every leaf is worn (`world/leaf_wear.gdshaderinc`, one painted picture): insect holes, rot, burnt tips, pale veins, water marks. Each plant has its own luck, so a green one stands beside a dying one, and straw stands in the grass. Trunks have two painted barks, furrowed cork and smooth grey skin with old scars (`world/bark.gdshader`), and moss grows on mounds and logs in the same cushions as on the ground (`world/moss.gdshader`).
* **Storms** (`world/storm.gd`): rain that your flashlight shows up, drops bursting on the ground, rings on the water, leaves torn loose, trees bending in a much harder wind, and everything dark and shining with wet for minutes after. Lightning strikes a real place: the whole island is lit from there, so whatever stands in the dark throws a shadow, and the thunder takes a second for every 340 m. The rules in STORY.md haven't changed.
* **The skiff** has a proper model (`props/skiff/`): a clinker-built boat with flaking paint, its outboard bolted on in two pieces.
* **Endings** (`world/ending.gd`): when a run ends you see it before you read it. From the stern of the ship you watch the island go down into the mist, with the Lowlight by its tower and those who couldn't leave along the shore. From the skiff, those in the water come after you for a while. If you didn't get away: your flashlight on the ground, and the feet that stop beside it. Then a grey morning, and who stands there now. Any key skips it; it never plays in the checks.
* **Smaller:** eleven photo textures that nothing showed any more are gone, with the globals that loaded them on every run; and a thin dark line no longer crosses the ground 12 m from some rivers (the map of fresh-water levels was blended with its own "none").

**Seventh pass (26 December 2026): the places people left don't stand still.** Kesav said yes to these.

* **Flames** (`world/life/flame.gdshader`, `dressing.flame()`) lick, lean in a draught and sink when something comes near. They replace the kit's solid `flame`.
* **Hanging lamps** (`world/hanging.gd`): a small pendulum on a hook. They hardly move when all is well, swing in a storm, and start to rock when something hunts close by: one more quiet warning. The cabin's and the weather station's lanterns now hang over the tables from the roof, and every lamp post has an arm with its lantern hanging from it. The lab's tube, the lookout's lantern and the keeper's own swing too. Within 13 m the light swings with the lamp, and so do the shadows; further off only the lamp moves, because each move of a light redraws its shadows.
* **Cloth** (`world/cloth.gd`, `world/life/cloth.gdshader`): the tent, the awning, the nets, the coat, the alarm lines and the herbs. While loading, each point gets how freely it moves and which way. The shader reads `water_time`, not `TIME`: a material that uses `TIME` makes the engine redraw every lamp's shadow each frame.
* **The skiff** rides the waves while it waits (`skiff.ride()`); the ship at the jetty, which only rolled, now lifts with the swell too (`water.swell()`).
* **Small streams and puddles:** this pass brought a second version of their water (squares of film with a mirror, `world/trickle.gdshader`, in the history at adce307). Kesav had already chosen the one that the ground draws, so that one stayed.
* Check: `world/checks/test-alive.gd`. **What it costs** (27 December 2026, RTX 4060): the swinging had cost 1 ms a frame near a lamp, because the keeper's lantern cast a shadow and every move made the cabin's lamp redraw all of its own. What hangs casts no shadow now, and swinging costs 0.1 to 0.4 ms.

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

## Verdant pass (4 December 2026)

Owner: new plants, trees, rocks and pebbles in the style of the hand-made models they like (Pink Bract Plant, Heliconia Clump, Split-Leaf Monstera, tree fern, broad rosette). That style uses broad, solid, folded leaves with a pale midrib and chevron veins, clean silhouettes, a matte finish, and crowns of soft leaf cushions. The owner also asked for more grass, fewer ferns, fewer trails, more terrain work, and calm water below the waterfalls. Removed earlier the same day: Brush Bamboo, Giant Reed Bamboo, Purple Bamboo Stand A/B, Bowcane, Terrace Myrtle, Pendant Coffee and Flood Willow. F7 names the models under the crosshair.

* **The Verdant set:** `world/make_stylized.gd` builds 31 models in code. Run it with `--headless --path . --script world/make_stylized.gd [-- Name ...]`.
  * Trees, each with a distant model and a skeleton: Canopy Monarch, Parasol Tree, Cloud Puff Tree, Tiered Glade Tree, Twin Fig and Blossom Tree are climbable. Fan Crown Palm is scenery.
  * Fillers: Broadleaf Tree Fern, Young Monarch.
  * Plants: Broad Banana, Taro Heart, Spoon Rosette, Velvet Calathea, Paddle Ginger, Bird of Paradise, Sunset Heliconia, Broadleaf Fern, Leaf Mound.
  * Grass: Meadow Tuft, Tall Tuft, Lush Grass Patch.
  * Bushes, with " - spreading" twins: Laurel Bush, Croton Bush, Blossom Bush, Dome Shrub.
  * Rocks: Round Boulder A/B/C, Flat Slab, Pebble Scatter, Cobble Cluster.
  * Materials: shared grey textures in `flora/style/` (leaf veins, bark, rock, moss) times vertex colour. Colours are written as `pow(c, 1.8)` to match the hand-made set's values.
* **Wiring in `island.gd`:**
  * The trees join `NEW_TREES` and lead `new_tree_for`, and the new-species share went from 50% to 70%.
  * Young Monarch and Broadleaf Tree Fern lead the gap fillers.
  * The bushes join `SHRUBS` (cover for hiding) but keep their own leaves, outside the breeze material.
  * The plants lead `HABITAT_PALETTES`, `FLOOR_POOL`, the bank mix and the colour beds.
  * Ferns and the older species stay in the mix, but rarer.
* **Rocks:** smooth mossy boulders and pebble scatters on the forest floor, drawn from their own random sequence so the rest of the layout doesn't shift. Big ones are solid (`karst.add_rock_collision`) and reserved, so plants keep off. Their Rock surface takes the shared limestone shader; the moss cap keeps its green.
* **Grass:** `world/floor_cover.gd` has two layers of modelled grass tufts (`grass_mesh`, solid, no atlas) that grow in soft drifts over all dry land, thinner under the forest. The fern layer is at 0.3 density (was 1.0), herbs at 0.55, seedlings at 0.8.
* **Terrain:** a warmer, livelier green, and fewer, fainter dry patches (olive, not orange).
* **Trails:** only the story sites are linked (no trails to the river fords), the paths are narrower (1.1 m, was 1.5 m), and they are drawn at 55% strength.
* **Water below waterfalls:** the sea mesh draws the fresh water at sea level below the coastal falls, and the sea's swell was heaving through those rivers and pools. `water.exposure_at` now interpolates the map, the fresh-water branch of `bake_map` sets exposure to 0, the shader's exposure respects the sea flag, and the tumble runs slower.
* **Checks:**
  * test-new-trees climbs the Verdant trees too: 26 of 26 up and down, with every species planted.
  * test-stuck: 1 of 50 walks needed freeing.
  * The other results are in `world/checks-verdant.log`; see "Current state" at the top. Don't use `world/checks.log`: it is from a run that hung in smoke_island.

## One art direction pass (4 December 2026)

Owner: "looks good but doesn't feel good: some models have a different art direction". Choices: the older trees set the style; a shared palette, matte shading and wind; the outliers' shapes smoothed; MSAA 2x with soft cut-outs; a dithered cross-fade instead of pop-in; the ground in the shared palette, calm in the distance, softer contrast; moss as a soft wet-side gradient on some trees only, placed by the land, not at random; calm motion.

How it works:
* `world/nature.gdshaderinc`, included by every plant, tree, rock, grass and ground shader: `nature_palette` (Oklab: greens gather round hue 150, a soft chroma knee, a lightness ceiling for bright leaves), `nature_wind` (one slow gust field; globals `wind_dir`, `wind_strength`), `nature_backlight`, `nature_moss` (the moss field), and the distance fade. Each model fades by its own distance with an ordered dither, measured the way the engine measures (camera `lod_eye` to the model's box centre `lod_centre`). A model that has wholly faded collapses to a point at the end of vertex(). A swap shows the coarse model whole and dissolves the fine one over it.
* `world/nature.gd` converts every StandardMaterial3D flora surface to `world/plant*.gdshader`. Colour, texture, cut-out, culling and glow carry over; the photo moss texture is dropped. It also builds the moss field (`build_moss_map`: thick by fresh water, in wetlands, in forest shade and in its own patches; none on the coast; less up high; the wet side faces the water). `fade(node, out_start, out_end, in_start, in_end)` sets the engine's culling from the node's box, so call it once the node is filled. The night glow goes through `nature.set_glow`.
* Moss: bark.gdshader paints an olive gradient up from the foot, higher on the wet side, plus branch tops on mossy trees. make_flora "Moss" sheaths show only on mossy trees. The overgrowth's moss strands hang only where the bark is mossy. Seed 1057: 32% of trees are mossy, 39% in forest. Tour view "Mossy grove".
* Back faces: Godot already turns NORMAL toward the viewer on a cull_disabled back face (tested in a scene), and a second flip blackens sunlit leaf backs. plant.gdshaderinc has no flip. habitat_wind, leaf_cut and floor_cover keep theirs from before, because their look was tuned with it.
* MSAA 2x from Medium up, with alpha to coverage on every cut-out (colours are clamped before conversion, which removes the old green specks). Low keeps FXAA. The instance uniform buffer is 1 MB (project.godot).
* make_flora tubes have more sides and Catmull-Rom smoothed paths. The skeletons are byte-identical.
* Checks: test-jump-lod-v2 is updated for the dither swap and the shadow-only casters. These pass: creatures 26, expedition 57, water 24, branch pursuit 7, branch climb 4, jungle 11, tree ground, new trees, stuck, water fit. These fail for older reasons:
  * smoke_island and test-open-world-v2 test the pre-v7 geography.
  * test-canopy-stealth-v2 fails because the v8 lighting dims less under the canopy.
  * test-ecosystem expects the karst set-piece models, which were never wired in.
  * test-forest-walk-v2 stops on terrain at waypoint 6.
  * test-expedition-threats: the tides are ±0.3 m by the owner's choice, and the Lowlight doesn't wake. (Both fixed on 23 December 2026, 32/32: the check expects ±0.3 m, and the Lowlight looks farther out when everything within 140 m of the lighthouse is sea or shore, which had stopped him waking on most islands.)
  * test-island-bridge (the canopy crossing can't be walked) and test-habitat-pack-v2 (three plant models missing) fail the same way on world-v7.
  * test-island-bridge fails because `refit_blocked_forks` moves the first grove tree's high seat about 3 m off the canopy crossing (the crossing's own log fills the seat). This is a real bug and is not fixed yet.
* Frame rate (RTX 2060, 1080p, average / 1% low):
  * Medium: Crash 56/44 (the low is a first-view shader compile), Jungle 60/57, Summit 63/61, Lake 95/86, Plain 99/95, Lagoon 131/105, Underwater 93/80.
  * Medium with FXAA instead of MSAA: Crash 63/60, Jungle 63/59, Summit 67/63.
  * High: Crash 45, Jungle 41, Summit 42.
  * The state just before this pass ran at about 71 fps at the crash site (this pass's features switched off). The 81 in the cohesion notes below predates the pop-in pass. This pass costs about 3 ms there: MSAA 1.5, palette, wind and moss 1.0, the rest 0.5. A 10 m culling margin beyond the fades cost another 1.3 ms and is fixed. In the crash view the shadow-only tree casters hold 4.1M triangles and each near Shelfwood about 300k (mostly leaves). Forest views don't reach 70 yet.
* Pictures: `world/review/tour/1057-cohesion-compare/` (before | after); the before set is `tour/1057-calm-before/`.

## Pop-in, water, vines, swamp pass (4 December 2026)

Owner's choices: one full waterfall curtain; calm streams in their bed (white only at real drops); small laps rolling in at lake and lagoon edges; keep vine loops only where both ends touch wood; Strangler Fig with a solid trunk; glow in the cap with a tight halo, a touch dimmer; the whole swamp rebuilt (flooded ground, mangroves rooted in water, softer colours and green mist, tall grass and reeds); all pop-in fixes.

* Pop-in: the floor carpet's instances sat on cell boundaries (half-cell grid offset), so plants flipped cell, species and colour as the grid moved; now whole cells and `round()`. Plant batches sit at their cell centre and reach their distance plus the cell's half diagonal, fading (dithered `VISIBILITY_RANGE_FADE_SELF`); species with a distant version batch in 24 m cells (a whole 56 m cell used to swap near/far at once, 28 m from its centre, trees beside the player included) and cross-fade at 26 m + half diagonal. `place_flora` trees swap at 26-46 m, cross-faded over 8 m. Grass and clutter batches fade.
* Water: river ripples are 2.8x finer at 0.3 strength (they read as ocean swell); white water from the per-vertex drop (`river_cell_colour`/`river_node_colour` blend each node's cells), plus near-vertical faces; the foam ring at a fall's foot is the width + 4 m (was + 9 m); the underside view only when the camera is under that water and never on steep faces (dark navy slabs). Surf: `shore_laps` lips only travel shoreward and fade on the sand; lakes and pools lap faintly; the sea's lace rim is narrower.
* Waterfall curtain: one full, self-lit sheet (lit as a solid it took only the blue sky ambient from behind and read as a flat blue slab), mostly white with tall streaks, glassy over the lip, white where it lands; it sinks into the pool. Mist card fainter with a depth fade.
* Vines: wide vines (Liana Loop, Curtain Vine) on branches are fitted end to end between two skeleton points of their branch; no loop on a short or steeply climbing stretch.
* Strangler Fig: a solid core under 20 thicker strands (`make_flora.gd -- "Strangler Fig"`; skeleton unchanged). Stilt Mangrove: bowed prop roots sunk 0.9 m.
* Glow: night strengths 1.7/0.45/2.1 (mushrooms) and 2.0 (plants), lights 1.3 with little fog scattering, bloom levels 0/0.5/0.8/0.45/0.12, intensity 0.7.
* Swamp: `worldgen.carve_marsh` lays one water table over the wetland with low mounds (own noise) and flat connected pools; olive mud and moss (`terrain.gdshader`), murky green water; mangrove stands wade in the water or stand at its edge; tall grass tufts, reeds and cattails round every pool; `build_swamp_mist` fog volumes.
* `make_flora.gd` takes model names to rebuild only those; `capture_tour.gd` takes a second argument (view names to keep) and has Fall pool, Fall night, River steep, Swamp water/dusk, mangrove, Glow night and Strangler fig views.

## Cohesion pass: plan (4 December 2026)

Owner: rivers too wild, tides out of place, the fern carpet doesn't match our art direction (minor changes only), vines out of place, models feel placed rather than solid, grassland should be more open, the forest needs rock formations and small streams and puddles, and everything should read as one ecosystem in one art direction. Decisions: **tide about ±0.3 m with shores rising a little sooner**; **shallow ribbon streams** (walk-through) and puddles; **half-resolution AO on Medium**; **forest rock formations every 60-100 m**.

Causes and fixes:
1. Rivers: v9 rapids shading fires on any surface steeper than ~10°, and every river's edge dips into its bank, so all banks churn white. Rapids only from real drops between water levels (`COLOR.g`); slower flow detail.
2. Tides: beaches start at sea level but the tide is ±0.5 m, so high tide floods a strip of shore and the river mouths over plants, carpet and rocks (the sea draws wherever the ground is low). Tide ±0.3 m, shores rise sooner, nothing planted below the high-tide line, wet sand marks it.
3. Fern carpet: high-contrast photographic-looking cards with dark leaf edges against our matte modelled style, and it grows on beaches. Flatter, softer shading, our grass palette, a little smaller and sparser, fewer pink drifts, off sand.
4. Vines: Curtain Vine (6 m wide) and Liana Loop (13 m) dropped at one branch point with a random turn stick out through the air; Hanging Glow Roots (9 m) hang into the ground. Align the wide vines along their branch and scale to it, small strands at points, roots sized to the branch's height.
5. Solidity: no contact shade under rocks, logs, bushes and flowers, no AO on Medium, rocks and logs sit on slopes instead of in them, nothing grows round their feet, every instance the same. Contact shade for everything, bedding and tilt to the slope with a moss skirt, plants round the feet, per-instance size and colour, AO on Medium.
6. Grassland: thin plains to wide clumped grass with single-flower drifts and a few lone trees on rises.
7. Forest rock: mossy outcrops, boulder piles, broken ledges on slopes, split rocks with ferns, stones along streams, every 60-100 m in forest, planted on and around.
8. Small water: 0.5-1.5 m ribbon streams from springs at rock feet down to the nearest river over a painted wet bed with pebbles, stones and ferns; puddles in hollows with damp ground.
9. One ecosystem, one look: shared matte shading, palette and backlight across the three foliage families; ferns and moss thicken toward water, drier ridges grassier, ferns and moss at rock feet, fungi on logs, glow plants by water.

Progress (4 December 2026; pictures `tour/1057-v9-cohesion4/`, views "Forest stream", "Forest rocks", "Puddle"):

* Rivers: rapids only from `COLOR.g` (real drops); flow detail slower (0.1-0.4 m/s).
* Tides: ±0.3 m (`weather.gd`); shores start at sea level + 0.34 m (`worldgen.build_height`), just above high tide.
* Fern carpet: matte (the drawn leaves blended 60% toward flat), our grass palette, a little smaller and sparser, pink drifts 3%; off beaches and 12 m from the coast.
* Vines: wide vines (Curtain Vine, Liana Loop) run along their branch and are sized to it; everything hanging ends at least a metre above the ground (glow roots too).
* Solidity: AO on Medium (half resolution); contact shade includes the rocks, with a moss skirt at the feet of trees and rocks (`terrain.gdshader`); boulders bedded by a third and tilted 70% toward the slope (`karst.add_boulder`); every batched plant has its own slight brightness and warmth (`batch_jungle_plants`).
* Grassland: a lone tree on about half the plains (was 1-3 each), two smaller single-flower drifts at most.
* `world/forest_features.gd`: forest rock formations every ~80 m (outcrops, boulder piles, split rocks, ledges along slopes; seed 1057: 33, 139 boulders, reserved through `karst.reserve`, so ferns crowd their feet and trees keep off); small streams from springs at formations and seeps on slopes downhill to the rivers (21), thin water ribbons over painted wet beds (`brook_map`) with stones and ferns along them; puddles in hollows (19) with damp ground and ferns. The floor carpet keeps off streams, puddles and formations.
* Frame rate, RTX 2060, 1080p Medium (avg / 1% low): Crash 81/74, Jungle 83/77, Lake 115/103, Summit 85/81, Lighthouse night 173/142, Lagoon 152/120, Underwater 100/84, Plain 117/110. Every profiled view stays above 70 fps on Medium.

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
