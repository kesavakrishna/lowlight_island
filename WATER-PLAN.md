# The water update: plan

The next big version of Lowlight Island: an island shaped by water, with beautiful seas, reefs, rivers and waterfalls, swimming and diving, and a coast and foliage rebuilt to match.

## Reference look

The owner's reference pictures (inspiration only: our own designs, no copied characters, creatures or places):

| Reference | What to match |
|---|---|
| Lagoon at sunset | Shallow turquoise flats over reef with dark coral patches, white sand rings round islets, deep blue channels, plant-draped rock towers, mangrove roots arching into water, a glitter path toward the sun, distant haze |
| Rock-shelf coast | Smooth grey rock terraces stepping into the sea, pale turquoise tide pools on each step, palm-lined beach, calm clear shallows |
| Mangrove shallows | Crystal-clear water showing sand and caustics, fading clear to green-turquoise to deeper blue, huge mangrove roots |
| Night stream | Glowing green moss on a fallen-log bridge, glowing purple flower clusters, blue-lit waterfalls, pink-purple glow on the water |
| Underwater | Deep blue light, coral and plant pillars, fish schools, light shafts |
| Night sea | Deep moonlit blue, glowing foam and wakes where anything moves |
| Aerial | Stepped turquoise pools and cascading waterfalls winding between stone towers and forest, rising mist |

## Owner's decisions (28 November 2026)

| Question | Decision |
|---|---|
| World shape | **Hybrid.** The jungle interior, the mountains and the story sites stay. The coast is rebuilt as lagoons, reefs, sand bars, sea stacks, mangroves and rock shelves with tide pools. A real river system is added |
| Renderer | **Switch to Forward+** for reflections, underwater light, glow and fog |
| Underwater | **Full diving:** reefs, coral forests, caves, items to find |
| Game modes | **Remove the six-minute Rescue entirely.** The Expedition is the game |
| Rescue landmarks | **Replace** the treehouse, cave and crash clearing (for example, the plane comes down in the lagoon shallows) |
| Creatures and water | **Water is a refuge:** Hollows, Veilcaps and Thornbacks can't swim. Water has its own hunters (Mire Stalker, a new reef predator) |
| Wildlife | **Plenty:** fish schools, rays, glowing jellyfish and plankton, birds. Fish scatter from danger |
| Sound | **Add world sounds** (waves, rivers, waterfalls, rain, thunder, splashes, underwater muffling) from **CC0** libraries. Creature howls stay rare and frightening |
| Target PC | **GTX 1650 at 60 fps, 1080p, Medium preset**, with Low, High and Ultra presets |

## Phases

Each phase is playable, tested, screenshotted and pushed before the next.

| Phase | Content |
|---|---|
| 0. Foundations | Forward+ renderer. Remove the Rescue. Settings menu with Low/Medium/High/Ultra presets, mouse sensitivity, volume and FPS display. A frame-rate measurement script |
| 1. An island shaped by water | New terrain generation on a height grid. Hydrology: springs, streams, stepped pools and cascades on steep rock, lakes in basins, a main river, an estuary. Coast types: beaches with a real profile, rock shelves with tide pools, mangroves, sea stacks and arches. Lagoon, then reef, then open sea, with channels through the reef. A new crash site in the lagoon. Reachability checks on every island. Story sites and creature territories refit |
| 2. Beautiful water | Real waves (calm lagoon, swells beyond the reef, storms). Colour from depth and seabed. Foam, surf, glitter, reflections, caustics. River flow, white water, waterfalls with sheet, spray and mist. Night: moonlit blue, glowing plankton, glowing stream-side plants |
| 3. Underwater and physics | Swimming and diving with breath, currents, drowning. Underwater fog, light shafts, caustics, the surface from below. Reefs, coral forests, caves, hidden pages. Buoyant drifting objects, possibly a raft |
| 4. Reactive water and sound | Local ripple simulation (steps, swimming, creatures, rain), splashes, wakes, glowing wakes at night. Positional surf, river and waterfall sounds, rain, thunder, underwater muffling |
| 5. Models and art | Coral types, sea grass, kelp-like pillars, mangroves, sea stacks, rock shelves, beach details. A full rock overhaul across the map. Shoreline and riverbank planting, jungle variety, night-glowing moss, flowers and roots without flicker. Sea life: fish schools, rays, jellyfish, birds |
| 6. Creatures and story | Land creatures stop, wait and search at the waterline. Mire Stalker upgraded, new reef predator. Story sites refit: the flooded lab becomes a real dive, some pages go underwater, the ship comes in through the reef channel. Tests for swimming, drowning, currents, buoyancy, refuge and reachability |
| 7. Speed and polish | Medium holds 60 fps (estimated for a GTX 1650 from the owner's RTX 2060). Reference-matched screenshots by day, sunset, night, storm and underwater |

## Progress

**Phase 0: done.**

* The renderer is Forward+.
* The six-minute rescue is removed: Play.cmd starts the Expedition, Expedition.cmd and the X switch are gone.
* `ui/settings.gd` gives Esc a pause menu: Low, Medium, High and Ultra presets, mouse sensitivity, volume, full screen and an FPS display (F3), saved to `user://settings.cfg`.
* `world/profile_expedition.gd` measures every preset at five heavy views.

Measured on the owner's RTX 2060 at 1080p (average fps, before the water work):

| View | Low | Medium | High | Ultra |
|---|---|---|---|---|
| Crash | 134 | 90 | 87 | 67 |
| Jungle | 144 | 111 | 87 | 69 |
| Lake | 161 | 121 | 95 | 73 |
| Summit | 149 | 110 | 102 | 74 |
| Lighthouse at night | 325 | 265 | 204 | 161 |

A GTX 1650 is roughly 55% of an RTX 2060. That puts Medium at about 50 fps at the crash, and Low above 60 everywhere. Phase 7 must bring Medium up to the target. Some 1% lows are one-time shader compiles on the first view of each preset.

## Notes

* "Real physics" means the techniques games use: wave functions the game can sample, flow maps, a local ripple simulation, buoyancy, particles. There is no full fluid simulation.
* Old saves stop loading after Phase 1, because the island generation changes.
* The model work uses the project's code-built approach (`world/karst.gd`, the flora generator and bake scripts).
