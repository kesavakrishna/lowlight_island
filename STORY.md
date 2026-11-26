# Lowlight: The Last Signal (expedition story)

The long-form campaign that uses the whole generated island. The six-minute rescue (Play.cmd) stays as it is; the expedition is a separate mode (Expedition.cmd, or **X** on the title screen).

## Premise

A storm brings down your plane at night. Far off, a lighthouse flashes three times and goes dark. Three groups were stranded here before you: a 1950s weather-station crew, a 1980s research team and the lighthouse keeper. Each left something behind. The creatures follow light and noise, and every earlier group was caught by the signal it built to escape. To leave, you have to send a signal big enough to bring a ship, knowing it will wake everything on the island.

## One run

| Act | Where | What happens |
|---|---|---|
| 1. The crash coast | Wreck | Survive the first night, find the keeper's page by the wreck |
| 2. The keeper's cabin | Forest | The journal names the three lighthouse parts and where they are |
| 3. Three expeditions, any order | Mine, lake, summit | Recover the Power Core, the Lens and the Fuel |
| 4. The lighthouse | Coastal headland | Fit the parts, light the lamp, survive the night it draws, board the ship at dawn |

## Build stages

| Stage | Content | Status |
|---|---|---|
| 1 | Keeper's cabin, lighthouse, Power Core in the mine | **Done** |
| 2 | Lens (flooded lab, diving), Fuel (summit station, rope climbs) | **Done** |
| 3 | Island alert meter; a full final night at the lighthouse | Not started (lighting the lamp already calls creatures towards it every 15 s at night) |
| 4 | New creatures: Mire Stalker (water ambush), Canopy Gliders, the Lowlight (boss) | Not started |
| 5 | Weather and tides, random events, optional sites (shipwreck, sunken plane, ruins, sinkhole), saving, co-op | Not started |

## What stages 1 and 2 contain

All in `story/expedition.gd`, with small hooks in `island.gd`.

| Site | Placement | Contents and rules |
|---|---|---|
| Wreck | Beside the crash | Page 1 points to the cabin |
| Keeper's cabin | Forest, 140–320 m inland, level ground | Journal (page 2) unlocks the part guidance. Inside counts as cover when crouched with the light off. It is darker inside |
| Lighthouse | Low coastal headland 420+ m out, away from the dock | Fit parts at the door, light the lamp. A rotating lamp and beam. A jetty runs out to deep water, and the ship docks there at the first dawn after a lit night |
| Old mine (Power Core) | Foot of a karst tower: a rock-roofed tunnel winding into a chamber | Very dark. Three Hollows sleep around the core. A flashlight in their line of sight, sprinting, or walking upright close by wakes them, and they chase and kill. Crouched, dark and slow is safe. Lifting the core stirs them |
| Fisherman's hut (diving mask) | Lake shore at the walkway | Mask raises breath from 5 s to 45 s |
| Flooded lab (Lens) | Deepest reachable part of the lake, plank walkway from the shore | The locker is under water. Pry it crouched (head under) for 6 s without letting go. Running out of air ends the run. Veilcaps wait on the shore, but the boards carry no footsteps |
| Gorge camp (rope and grapple) | Beside the waterfall's plunge pool | Unlocks the rope climbs |
| Rope climbs | The waterfall cliff, and a cliff on the way to the summit | E at the foot (or top) with the grapple |
| Weather station (Fuel, binoculars) | Highest level ground on the island | Two Thornbacks guard the slopes. The fuel can is heavy (no sprinting). Binoculars zoom with Z |

Days repeat in the expedition (no six-minute deadline). The clock runs at half speed, so a day and night take about 7 minutes. The HUD shows the day number, the objective, distance and direction to each remaining site, gear, breath, and how close the nest is to waking. J opens the journal (7 pages).

## Tests and review

- `world/checks/test-expedition.gd` (in `world/run_checks.ps1`, solo creature) covers three seeds: dry sites, walking into the cabin, through the mine and down the lab walkway with player physics, every pickup, the underwater locker, each rope climb, fitting and lighting, the day wrap, the ship, and boarding. It also covers the nest waking and killing, the nest staying asleep for a crouched dark player, and drowning without the mask.
- `world/capture_expedition.gd` (windowed) writes pictures of every site to `world/review/<seed>/expedition/`.

## Known limits

- The opening three flashes are mostly hidden by forest from the crash (the lighthouse is about 1 km away). The message tells the story.
- Grass grows on the mine floor.
- No saving yet: an expedition is one sitting.
