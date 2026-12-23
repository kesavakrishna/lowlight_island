# Lowlight Island: co-op

Press **M** on the title screen to play the six-minute Rescue or the Expedition with 2–4 friends over the internet or your home network. One player hosts and the others join by address. A caught player goes down until a teammate helps them up with **E**. See [CO-OP.md](CO-OP.md) for setup, how it works, and what comes next.

To give friends the game without Godot: `powershell -ExecutionPolicy Bypass -File Build-Windows.ps1` builds `build/LowlightIsland-windows.zip`.

# Lowlight Island: Expedition

Double-click **Expedition.cmd** (or press **X** on the title screen) for **The Last Signal**, a long expedition across the whole island. Find the keeper's page by the wreck and the journal in the keeper's cabin. Then recover three lighthouse parts:

* the Power Core from the old mine, past a nest of sleeping Hollows
* the Lens from a flooded lab at the bottom of the lake (the diving mask is at the fisherman's hut)
* the Fuel from the weather station on the summit (a rope and grapple at the gorge camp opens two cliff climbs)

Fit the parts at the lighthouse and light the lamp. The light wakes the whole island. Shut yourself in the lighthouse, nail planks across the door, stay quiet and hold out until the ship docks at dawn. Days repeat; there is no six-minute deadline.

**Threats:**

* The island alert rises with light, noise and chases, and sends hunters after you.
* Mire Stalkers hunt anyone wading at night.
* Canopy Gliders knock climbers out of jungle trees.
* The Lowlight, a towering drowned man with a light in his ribs, wakes when the island is roused.
* Falls injure or kill.

**Weather and tides:**

* Storms bring lightning on the heights, flash floods in the gorge and landslides.
* Fog days and nights, and blood moons.
* Tides decide when the shoals to the islets can be waded.

**Optional sites:** a shipwreck, a sunken plane, an abandoned village, a watchtower and a sinkhole hold gear and the pages of a hidden ending.

**Saving:** the game autosaves at each dawn, or rest at the cabin bunk. Press **C** on the title screen to continue.

**Keys:** **J** journal, **Z** binoculars, **1** flare, **2** glow stick, **H** bandage.

See [STORY.md](STORY.md) for the full rules and what is built.

# Lowlight Island v5

Run Play.cmd for rescue or Forest-Walk.cmd for exploration. The v5 island distributes fireflies and small luminous colonies across walkable regions, lights the ground near emissive plants, mixes adjacent tree families, and keeps winding routes open on the rear shoulders of ridges.

# Lowlight Island v4

Double-click **Play.cmd** for the solo rescue game. Click to begin, find the battery, carry it to the radio and reach the dock at pickup. **Forest-Walk.cmd** opens daytime exploration on seed 1057. Use **1** for the forest interior, **2** for the river, **3** for the glow grove and **N** for day or night. Both launchers look for a portable Godot 4.5.1 at `engine/Godot.exe` (not stored in the repository because it exceeds GitHub's file size limit; download it from godotengine.org) or use the `GODOT_EXE` environment variable. The project also opens in Godot 4.5.1 through project.godot.

## Ecosystem rules

* Use locally dominant plants in irregular patches. Shade pockets carry broad leaves, moss and quiet ground cover. Sunny gaps favor grasses and occasional flowers. Rocky ground gets litter, fractured chips and low shrubs. Two broadened Needle Cushion variants occupy small rocky pockets.
* Follow the actual terrain height at the waterline. Group wet pebbles and flat stones with gaps of exposed mud. Plant fiddleheads and low ferns at the edge, broad leaves higher up, then tree ferns, palms and figs beyond. Some bends open into gravel or a plain.
* Place fallen wood where the ground can support its length. Fit limestone to the waterfall, cliff and pool. Keep fords, the dock, the rescue corridor and walking trails available. Place understory on trail shoulders and position vines from branch coordinates.
* Concentrate glowing plants around mature host trees near the night grove. The established light cycle drives their emission and the island retains its drifting fireflies.
* Batch small plants and rocks spatially. The new catalogue includes 32 distant meshes. Use detailed geometry near the player and reduced silhouettes beyond it. Substantial trunks, logs and limestone provide collision. Both new giant fan palm forms have crown landings.

## Files

The playable scene is island.tscn. The new placement and habitat rules are in world/ecosystem.gd, with bank and forest batching in island.gd and landmark placement in world/karst.gd. The 64 additions and their 32 distant alternatives are baked into flora and listed in flora/ecosystem.json. The three creature rigs and animations are in creatures. The earlier design documents describe the project's history. See this file first for v4 integration status.

