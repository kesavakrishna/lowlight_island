# Lowlight: The Last Signal (expedition story)

The long-form campaign that uses the whole generated island. Since the water update it is the whole game (Play.cmd); the six-minute rescue was removed.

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
| 3 | Island alert meter; a full final night at the lighthouse | **Done** |
| 4 | New creatures: Mire Stalker (water ambush), Canopy Gliders, the Lowlight (boss) | **Done** (each has its own model and movements) |
| 5 | Weather and tides, nightly events, optional sites, saving, lore across runs, hidden ending | **Done**. Co-op for 2–4 players is done too (see CO-OP.md) |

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
| Gorge camp (rope and grapple, cable pulley) | Beside the waterfall's plunge pool | Unlocks the rope climbs, and the old cable down from the summit |
| Rope climbs | The waterfall cliff, and a cliff on the way to the summit | E at the foot (or top) with the grapple |
| Weather station (Fuel, binoculars) | Highest level ground on the island | Two Thornbacks guard the slopes. The fuel can is heavy (no sprinting). Binoculars zoom with Z |

Days repeat in the expedition (no six-minute deadline). The clock runs at half speed, so a day and night take about 7 minutes. The HUD shows the day number, the objective, distance and direction to each remaining site, gear, breath, and how close the nest is to waking. J opens the journal (7 pages).

## What stages 3, 4 and 5 contain

`story/threats.gd`, `story/weather.gd` and `story/sites.gd`, created and driven by `story/expedition.gd`.

| Feature | Rules |
|---|---|
| Island alert | 0–100%, and never shown as a number: as it climbs the insects thin out and lamps falter more often. At night it rises with the flashlight (0.6% a second; about two minutes of light bring the first hunter) and sprinting, with every new chase, and with each flare. Its floor climbs 12% a day (up to 45%) and a further 35% on a blood moon. Creatures notice you up to 80% faster as it climbs (`island.alert_boost()` in `population.noticing()`). Above 60% at night, a Hollow hunter is sent after you every 45 s (4 a night, 6 on a blood moon) |
| A hunt | While a creature hunts someone within 45 m of you, the island turns on you (`world/mood.gd`): lamps go out one by one, starting at the creature; mist and wind close in and the night gets darker; your flashlight cuts out for one to two seconds, 1.5–3 s into the hunt and then every 6–12 s (while it is dead it gives nobody away). The doors of the cabin and the weather station slam when you come within 6 m, and stay jammed for 4 s, for creatures too (`world/doors.gd`; never on anyone standing in the doorway, and not again for 25 s). When the creature gives up, it all comes back. The lighthouse lamp and door are left alone |
| Final night | The lit lamp holds the alert at 100% and wakes the Lowlight, who walks up out of the sea at the shore of the lighthouse's own small island. Two Hollows arrive every 30 s (6 in all), and every Hollow within 150 m heads for the door. The lighthouse room has a door (E to open or close from inside). Each plank nailed across it adds 40 (from 100 up to 340). At the door a Hollow does 1 damage/s and the Lowlight 2/s, four times that if you are standing or your light is on. A Hollow gives up after 20 s at the door. The Lowlight pounds for 25 s, stalks off for 35 s, then comes back. A quiet player behind a fully reinforced door holds until dawn (tested: 340 down to 70) |
| Mire Stalker | One per marsh and lake, and two along each river, never within 14 m of a ford. Out at night only. Stalks anyone wading within 28 m at 3.9 m/s (wading is 2.7) and lunges after a 0.9 s rise. Leave the water and it gives up |
| Canopy Gliders | Two or three appear when you are up a tree under the jungle canopy at night. One swoops every 6–9 s. Crouched at the trunk, or crouched and hidden in the leaves with the light off, you hold on. Otherwise you are knocked out, and the fall can injure or kill. On the ground they only rake your stamina |
| The Lowlight | Its own model on the Hollow's skeleton (`creatures/Lowlight.scn`), at 3.2x scale, with a light in its ribs and its own howl. Wakes once a night when the alert reaches 95%, and on the night the lamp is lit. Walks at 3.4 m/s and hears movement or light within 170 m (anything within 25 m). Only hiding loses it. Its wet footsteps carry about 70 m and its breathing about 30 m, and the ground shakes with each step. A flare stuns it for 7 s. It kills within 3.4 m and is gone at dawn |
| Falls and injury | Landing at about 5 m injures you (70% speed, no sprinting). About 12 m, or any hard landing while injured, ends the run. H uses a bandage (you start with one) |
| Flares and glow sticks | 1 fires a flare: creatures within 22 m break off and back away, Stalkers dive, gliders flee for 40 s, the Lowlight is stunned. It costs 12% alert. 2 drops a glow stick to mark a trail |
| Lantern | Hangs by the door inside the keeper's cabin; L lights it. It lights everything within about 13 m and steadies the Nerve of everyone within 9 m, but creatures see it 35% further off than a flashlight, from every side, and it raises the alert like one. It takes a free hand: it hangs shut while you climb, swim, lie flat or carry the fuel can, and water puts it out. A hunt can't put it out |
| Smoke pots | Three in the abandoned village. 5 sets one down: for 28 s nothing sees into, out of or across its smoke (about 5 m each way), and whatever was after you goes to look where it saw you last. A creature close enough to touch you still can |
| Bitter herbs | Two bunches in the cabin, two in the fisherman's hut. 6 rubs one into your clothes: for two minutes creatures notice you half as fast, and Veilcap spores come off |
| The old cable | From near the weather station down to lower ground, 60–175 m long, over water where it can (`story/zipline.gd` picks the place). Its pulley lies in the gorge camp. Fit it (E) and anyone can ride down, even with the fuel can. It is heard 30 m around all the way. Jump lets go early. The pulley takes some 15 s to come back up, so a crew goes one by one |
| Crows | Some 25 flocks sit on roofs, wrecks and open ground (`world/wildlife.gd`). Anything that comes near sends the whole flock up over the trees. They hear you as the creatures do: crouched you can pass 3 m from the nearest bird, walking about 7 m, sprinting 14 m or more. When you are the one, their alarm is heard 30 m around you (not the ones on your own wreck). When you aren't, something else is there; the Lowlight sends them up from 42 m. They settle again after a minute or more, when it is quiet and nobody is looking. By day others wheel over the places where people died |
| Machete | At the abandoned village. E at a fallen trunk, or a giant's fallen log, chops two planks out of it, once per trunk: for the lighthouse door, screens and platforms. Each blow carries a long way (`story/machete.gd`) |
| The keeper's skiff | A second, lesser way off. A skiff lies pulled up on a far sea beach, with the keeper's note in it (a page of the journal): he took the motor apart, and the note says where the pieces went. The motor head is at the old wreck, a can of petrol (heavy, like the lamp's fuel) on the roof of the plane in the marsh, the oars in the fisherman's hut. Fit all three at the skiff, then start it after dark, when the night tide floats it. The motor takes 45 s to warm up and brings every creature within 320 m; then it is afloat, and there are 40 s to climb aboard before it drifts out. Boarding ends the run with the skiff's own ending; in co-op each player boards for themselves, as on the ship, and whoever is left can still wait for the ship. The ship stays the true ending (`story/skiff.gd`) |
| Weather | Day 1 is clear. Later days roll storm (30%), fog (20%) or clear, and nights roll a blood moon (20%), fog (22%) or clear. Storms darken the sky and bring rain, wind and lightning; count the seconds to the thunder, and you know how far off it struck (340 m each). At night, when your Nerve is going, a flash can show someone standing there who isn't. Above 42 m in the open during a storm you have 10 s to get under canopy or indoors (the station hut counts) before lightning strikes. After 40 s of storm, anyone within 36 m of the plunge pool has 8 s to climb out before the flood sweeps them 45 m downstream, injured. Half of all storms bring a landslide that buries one rope climb for good |
| Tides | Two a day, ±0.3 m on the sea (`island.sea_offset`). The shoals to the islets can only be waded near low tide |
| Optional sites | **Shipwreck** on an islet: a case of 3 distress flares, 2 decoys, the keeper's last page. **Sunken plane** in the marsh nearest the crash: 2 bandages, the 1962 manifest. **Abandoned village** at a plain's edge: 6 planks, 6 glow sticks, a bandage, the village notice. **Watchtower** on a plain: climb it and hold Z with the binoculars to mark every creature within 300 m for 12 s. **Sinkhole** near the mine: a rope straight down into the chamber beside the nest, and back up |
| Saving | Autosaves at each dawn. "Rest and save" at the cabin bunk. C on the title screen continues (`user://expedition_save.json`): the island is rebuilt from its seed and the state restored |
| Lore and the hidden ending | Every page found is remembered across runs (`user://expedition_lore.json`) and listed in the journal. Boarding the ship with all 11 pages from this run gives the true ending: what happened to the keeper |

### Co-op

Built (CO-OP.md): 2–4 players over ENet with one player as host, from MULTIPLAYER on the main menu. The host owns the clock, every creature and the shared story (pickups, pages, fitted parts, the lamp, the lighthouse door, days, weather, the ship); each player's own breath, falls, injuries and gear stay in their game. A caught or fallen player goes down until a teammate helps them up; the crew's expedition saves on the host and continues from the lobby.

## Tests and review

- `world/checks/test-expedition-threats.gd` (full population, 32 checks) covers stages 3–5: alert, falls and bandages, flares, a whole final night at the lighthouse, Stalker, gliders, Lowlight, lightning, flood, landslide, tides, optional sites, sinkhole, watchtower, saving and resuming, and the hidden ending.
- `world/checks/test-gear.gd` (28 checks) covers the lantern, smoke pots, herbs and the old cable: finding them, what they do to creatures and to you, the ride, and saving.
- `world/checks/test-wildlife.gd` (32 checks) covers the crows, bats and crabs: where they are, what sends them up, who hears it, and that they come back only behind your back.
- `world/checks/test-expedition.gd` (in `world/run_checks.ps1`, solo creature) covers three seeds: dry sites, walking into the cabin, through the mine and down the lab walkway with player physics, every pickup, the underwater locker, each rope climb, fitting and lighting, the day wrap, the ship, and boarding. It also covers the nest waking and killing, the nest staying asleep for a crouched dark player, and drowning without the mask.
- `world/checks/test-skiff.gd` covers the skiff: where it and its parts lie, fitting, the motor only after dark, the noise bringing the creatures, floating, drifting off, boarding and its ending, saving.
- `world/checks/test-machete.gd` covers the machete: where it lies, chopping (two planks, once per trunk) and saving.
- `world/checks/test-endings.gd` covers what a storm looks like, and that every ending scene plays through and cleans up.
- `world/capture_expedition.gd` (windowed) writes pictures of every site to `world/review/<seed>/expedition/`.

## Known limits

- The lighthouse is about 1 km from the crash, behind the forest. What you see of its three opening flashes is the sky lighting up behind the trees (`loom` in `story/expedition.gd`); you wake up facing it.
- A siege Hollow that has got no nearer for 12 s pushes straight on, whatever is in its way, so that the siege always arrives.
- The sinkhole's shaft is painted on the ground (`world/pit.gdshader`): you can look into it, but only the rope takes you down.
