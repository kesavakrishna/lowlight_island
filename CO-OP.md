# Lowlight Island: co-op, and bringing the dev branch's work into this game

This branch adds online co-op for 2 to 4 players to both modes: the six-minute Rescue and the Expedition.
It is part of moving everything built on the `dev` branch (a separate co-op prototype) into this game.
The plan below lists what moves over, in what order, and everything else still open in this project.

## Playing co-op

1. Everyone runs the same version of the game.
2. On the title screen press **M** (play with friends).
3. One player clicks **Host**. The lobby shows the addresses friends can use.
4. The others type that address and click **Join**.
   - Same Wi-Fi or LAN: the host's local address.
   - Different homes: install Tailscale (free) on every PC and use the host's Tailscale address.
   - The host may need to allow the game through the Windows firewall when asked.
5. Once everyone is in, the host clicks **Start Rescue**, **Start Expedition** or **Continue crew expedition**
   (shown when the crew has a save). Every game builds the same island from a shared seed, and the clock
   starts once everyone has finished building it.

In the run:

- Everyone starts at the crash. The crew shares one battery, radio, cave door, wood caches and rescue boat.
- **The island doesn't pause.** Esc frees the mouse; click to take it back.
- **A creature that catches you knocks you down** instead of ending the run. You can't move. A teammate
  holds **E** beside you for 2.5 seconds to help you up. If you carried the battery, it drops where you fell.
- Players board the boat one at a time. The run ends when nobody is left on their feet, or when the pickup
  window closes. The results screen lists who made it.
- The host presses **R** for a rematch on a new island; **L** leaves the crew.

In the Expedition:

- The keeper's pages are shared. When a teammate finds one, everyone can read it in the journal (J).
- Gear is personal: the diving mask, rope and grapple, binoculars, flares, glow sticks, bandages and planks
  belong to whoever picked them up. The objective shows a lighthouse part as found when any of the crew
  carries it.
- Anyone carrying parts can fit them at the lighthouse, and anyone can light the lamp. The lighthouse door
  and its planks are shared, and the siege listens to everyone near it.
- A fall, drowning, lightning or a second injury knocks you down, like a catch. A teammate can help you up.
- Everyone boards the ship one by one. The ending counts the crew's pages.
- Resting at the cabin bunk, and every dawn, saves the crew's expedition on the host's PC, with every
  player's gear. **Continue crew expedition** in the lobby picks it up again. A player is matched to their
  gear by name, so join with the same name.

Solo play is unchanged: click to start, and a catch ends the run.

## How it works

| Part | Owner | Where |
|---|---|---|
| Moving, climbing, hiding, building screens and platforms | Each player's own game | `island.gd` (unchanged solo code) |
| What creatures know about a player (position, stance, light, cover, tree, spores) | Each player's game sends it 20 times a second | `net/survivor.gd`, `refresh_local()` |
| The clock, every creature, detection, catches | Host | `update_creature`, `creatures/population.gd` |
| Battery, radio, cave door, wood caches, downs, revives, boarding, the end | Host decides, then tells everyone | `net/coop.gd` (`request`, `world_event`) |
| Expedition: pickups, pages, fitted parts, the lamp, the lighthouse door, days and weather, rope landslides, the ship | Host decides, then tells everyone | `story/*.gd` (`host()`, `coop()`), `net/coop.gd` |
| Expedition: the nest, the alert meter, hunters, the siege, Mire Stalkers, Gliders, the Lowlight | Host; each hunts the nearest player | `story/threats.gd`, `update_sleepers` |
| Expedition: breath, falls, injuries, bandages, lightning and floods, gear | Each player's own game | `story/expedition.gd`, `story/weather.gd` |
| Lobby, connecting, starting a run | `Net` autoload | `net/net.gd`, `net/lobby.gd` |

- **Creatures hunt the nearest player.** `nearest_survivor()` picks one for each creature, and it stays
  on that player during a chase. The creature rules read a survivor record (`game.focus`, `hunted`)
  instead of the local player. In solo there is one record, so the rules behave exactly as before.
- **Clients don't simulate creatures.** They draw the host's creatures from a 15 Hz snapshot and keep the
  clock in step with it. Creature positions travel as packed number arrays, with animations as numbers,
  so a snapshot fits in one network packet. The Expedition's extra creatures (the nest, Stalkers, Gliders,
  the Lowlight) and the door's strength travel in a second, 5 Hz snapshot. Creature effects on a player (spores, roots, a tree ram, "It saw you!") are sent
  to that player's game.
- **The island is the same everywhere** because generation is seeded. The Veilcap placement used an
  unseeded shuffle; it now uses the population's seeded generator. `world_fingerprint()` checks it.
- **The connection survives the long island build.** `keep_alive()` polls the network between build
  stages, and the connection allows a 90 s timeout.

## Building for friends

`powershell -ExecutionPolicy Bypass -File Build-Windows.ps1` exports `build/windows/LowlightIsland.exe`
(the whole game in one file, about 200 MB) and zips it with PLAYING.txt and this file into
`build/LowlightIsland-windows.zip`. Friends unzip it and run the exe; they don't need Godot. It needs the Godot
4.5.1 export templates (Godot editor: Editor > Manage Export Templates). Exported builds leave out tests,
review pictures, model sources and notes. In a release build, F9 does nothing and isn't listed.

## Testing

- `world\checks\coop_smoke.ps1` runs two games on this PC as bots over the network, in three scenarios:
  - **Rescue:** battery, a forced down and a revive, the radio, a jump to the pickup dawn, both board.
  - **Expedition:** the parts and a page, a down and a revive, fitting, the lamp, a crew save, the ship, both board.
  - **Continue:** resuming that crew save, on to the ship.

  It checks the shared island, that snapshots and player states flow, that every event reached both games,
  and that nothing went over the packet size. It takes 8–12 minutes, and the results go to
  `world\coop_smoke.log`. Tests save to their own files (`--test-saves`), never over a real save.
- `world\run_checks.ps1` still covers solo play. All the original checks pass with the co-op changes.
- Launch options for testing (after `--`):
  - `--host`, `--join=ADDRESS`, `--name=NAME`, `--autostart=N`, `--mode=rescue|expedition|continue`, `--seed=N`, `--test-saves`
  - `--bot`, `--bot=idle`, `--invisible`
  - `--test-down=T`, `--test-skip-night`, `--start-time=T`
  - `--look-at-crew`, `--screenshot=PATH`, `--shot-delay=S`, `--quit-after=S`

## Porting the dev branch: plan

`dev` is a separate co-op build of this game with its own engine version, world and creatures. Its
systems are being rebuilt here on top of this game's world, creatures and Expedition, not copied
file for file.

| Phase | What comes over | Status |
|---|---|---|
| 1 | Online co-op for the Rescue: lobby, shared island, host-run creatures that hunt the nearest player, shared battery, radio, door and caches, downs and revives, boarding, results, rematch, the network smoke test | **Done** |
| 2 | A Windows build friends can run without installing Godot: `Build-Windows.ps1` makes `build/LowlightIsland-windows.zip` (the game, PLAYING.txt, this file). F9 works only in test builds. The two flaky checks are not looked at yet | **Done**, except the flaky checks |
| 3 | Co-op Expedition: shared pickups, pages, fitted parts, lamp, lighthouse door, days, weather and landslides; personal gear, breath and injuries. Every story threat hunts the nearest player. Crew saves and Continue | **Done** |
| 4 | Reconnecting to your slot after a dropped connection, silent pings, a shove to knock a creature off a teammate, an island map | Planned |
| 5 | Teaching and settings: first-time hints, a How to play card, mouse sensitivity, key rebinding, brightness, on-screen captions for howls with their direction | Planned |
| 6 | Playtest tools: a report of each run (seed, timeline, downs, revives, who escaped), a "What would you do differently?" question after the run, F8 quick notes, a soak test with bots pressing every key | Planned |
| 7 | Deeper creatures and moves: creatures that remember players across nights (scars, learned counters, personality), Nerve with private hallucinations, peeking round cover, mantling, lying prone, resting | Planned |

**Not coming over, because this project decided differently:**

- dev's full set of generated sound effects. Here, creature howls are the only sound (owner's rule). Captions in phase 5 still help.
- dev's four creature types. This game has its own six.
- dev's keeper's notes and skiff. The Expedition tells that story here.
- Git LFS. This repository stores models directly; switching would change everyone's setup.

## Other open work in this project

From README, STORY.md, WHAT-WE-BUILT.md, CLAUDE.md and MODEL-LIST.md:

- **Flaky checks:** the smoke test's cave check and one jungle bridge test each failed once on a random island.
- **Expedition rough edges:**
  - grass grows on the mine floor and through the sinkhole floor
  - the lighthouse's opening flashes are hidden by forest from the crash
  - siege Hollows can clip through a trunk
  - the Mire Stalker and the Gliders are simple shapes
- **Expedition items not built:** machete, lantern, smoke pots, scent herbs, a repairable zipline across the gorge.
- **World:**
  - a second waterfall or gorge set piece
  - model-based rocks
  - fauna
  - the 74 entries in MODEL-LIST.md, which are made by the model maker and drop in by name
- **Performance:** no frame-rate measurement yet on the GTX 1650.
- **Co-op visuals:** teammates are simple figures (jacket, legs, arms, pack, name tag), and nobody sees a teammate climb or hold a tool.
