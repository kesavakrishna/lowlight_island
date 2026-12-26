# Lowlight Island: co-op, and bringing the dev branch's work into this game

Lowlight Island has online co-op for 2 to 4 players in the Expedition (the only mode since the water update).
It is part of moving everything built on the `dev` branch (a separate co-op prototype) into this game.
The plan below lists what moves over, in what order, and everything else still open in this project.

## Playing co-op

1. Everyone runs the same version of the game.
2. On the main menu click **MULTIPLAYER** (or press **M** on the island's start screen).
3. One player clicks **Host**. The lobby shows the addresses friends can use.
4. The others type that address and click **Join**.
   - Same Wi-Fi or LAN: the host's local address.
   - Different homes: install Tailscale (free) on every PC and use the host's Tailscale address.
   - The host may need to allow the game through the Windows firewall when asked.
5. Once everyone is in, the host clicks **Start Expedition** or **Continue crew expedition**
   (shown when the crew has a save). Every game builds the same island from a shared seed, and the clock
   starts once everyone has finished building it.

In the run:

- Everyone starts at the crash. The crew shares the cave door, the wood caches and the story (below).
- **The island doesn't pause.** Esc frees the mouse; click to take it back.
- **A creature that catches you knocks you down** instead of ending the run. You can't move. A teammate
  holds **E** beside you for 2.5 seconds to help you up.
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
- When the run is over, each player sees their own last scene: the island from the boat they left on, or the place where
  they fell, and next morning everyone who was left behind standing there (`world/ending.gd`).
- Resting at the cabin bunk, and every dawn, saves the crew's expedition on the host's PC, with every
  player's gear. **Continue crew expedition** in the lobby picks it up again. A player is matched to their
  gear by name, so join with the same name.

Anywhere (solo or with friends):

- **M** opens the island map, with your crew, pings and the places that matter.
- **X** pings where you're looking, or the creature you're looking at, for 12 seconds. Pings are silent.
- **Right mouse** shoves whatever is right in front of you back (30 stamina): a creature on a teammate,
  or one that's about to reach you.
- **Ctrl** lies flat: slow, but hidden from farther away. **3** and **4** (held) peek left and right
  round cover. **Space** at a ledge between knee and chest height climbs onto it.
- **L** holds up the lantern, once you have it. It steadies the nerve of everyone near it, so a crew with one lantern stays together. **5** sets down a smoke pot, **6** rubs on bitter herbs (rules in STORY.md).
- **Nerve** (on the HUD) drains alone in the dark and near creatures, and recovers by day, near your
  crew, or lying still in cover. Low nerve darkens the edges of your screen; very low nerve shows you
  shadows at the edge of your view. They're only on your screen, never close, and never make a sound or a warning.
- **Esc** opens the pause menu (quality, mouse sensitivity, volume, head bob), with buttons for **How to play**
  (H) and **Controls** (O): key bindings, invert, field of view, brightness, captions for howls with their
  direction, and first-time hints.
- **F8** saves a quick note for the developers, with the time, seed and position (`feedback.log`).
- When a run ends, your game writes a report (`runs\*.json`) and asks what you'd do differently next time.

**Dropped connection:** your place in the crew waits two minutes. Your game reconnects by itself,
rebuilds the island and catches up. The run doesn't end while it waits. After two minutes, any lighthouse
parts you carried go back where they were found.

Solo play is unchanged: click to start, and a catch ends the run.

## How it works

| Part | Owner | Where |
|---|---|---|
| Moving, climbing, hiding, building screens and platforms, swimming, the raft | Each player's own game (a raft is in its builder's game; teammates see it under its rider) | `island.gd` (unchanged solo code), `world/water.gd`, `world/floaters.gd` |
| Floating logs and crates | Each game floats its own on the same waves; five times a second the host says where its are, and the others nudge theirs that way | `world/floaters.gd` (`places()`, `follow()`), `net/coop.gd` |
| What creatures and teammates know about a player (position, stance, light, cover, tree, spores, swimming, the raft) | Each player's game sends it 20 times a second | `net/survivor.gd`, `refresh_local()`, `pack_state()` |
| The clock, every creature, detection, catches | Host | `update_creature`, `creatures/population.gd` |
| Cave door, doors that slam in a hunt, wood caches, screens and platforms, downs, revives, boarding, the end | Host decides, then tells everyone | `net/coop.gd` (`request`, `world_event`) |
| Expedition: pickups, pages, fitted parts, the lamp, the lighthouse door, days and weather, rope landslides, the ship | Host decides, then tells everyone | `story/*.gd` (`host()`, `coop()`), `net/coop.gd` |
| Expedition: the nest, the alert meter, hunters, the siege, Mire Stalkers, Gliders, the Lowlight | Host; each hunts the nearest player | `story/threats.gd`, `update_sleepers` |
| Expedition: breath, falls, injuries, bandages, lightning and floods, gear | Each player's own game | `story/expedition.gd`, `story/weather.gd` |
| Lobby (from the main menu), connecting, starting a run | `Net` autoload | `net/net.gd`, `net/lobby.gd`, `ui/main_menu.gd` |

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
(the whole game in one file, about 800 MB) and zips it with PLAYING.txt and this file into
`build/LowlightIsland-windows.zip`. Friends unzip it and run the exe; they don't need Godot. It needs the Godot
4.5.1 export templates (Godot editor: Editor > Manage Export Templates). Exported builds leave out tests,
review pictures, model sources and notes. In a release build, F9 does nothing and isn't listed.

## Creature memory (phase 7)

Every island creature has a personality, fixed by the seed:

- **bold:** sees 15% farther and gives up a search sooner
- **wary:** sees 10% less and searches longer
- **patient:** searches longest

Within a run, creatures learn:

- **Cover:** a Hollow that loses you in cover checks bushes and grass up close next time. It sees through cover within 3 m, plus 3 m per lesson. Thornbacks learn the same way.
- **Decoys** are alarm clocks: the event `decoy` carries the throwing hand and the landing, so everyone sees it fly and hears it ring where it lies. A creature that has followed a decoy may ignore the next one (45% per lesson). The thrower is told.
- **Flares:** each flare a creature has seen makes it back off less.
- **Scars:** a shove, or a flare at close range, leaves a pale scar on its hide, up to three. Every game in a co-op run shows the same scars, so you can recognise a creature that has met you before.

The run report lists every creature's personality, lessons and scars.

## Testing

- `world\checks\coop_smoke.ps1` runs two games on this PC as bots over the network, in three scenarios:
  - **Expedition:** the parts and a page, a down and a revive, fitting, the lamp, a crew save, the ship, both board.
  - **Continue:** resuming that crew save, on to the ship.
  - **Reconnect:** the client drops its connection, rejoins and catches up; both bots ping and shove; both board.

  It checks the shared island, that snapshots and player states flow, that every event reached both games,
  and that nothing went over the packet size. It takes about 12 minutes, and the results go to
  `world\coop_smoke.log`. Tests save to their own files (`--test-saves`), never over a real save.
- `world\checks\soak.ps1` runs three chaos bots together, pressing random keys and jumping around the
  island in the Expedition. It fails on any script or engine error, and checks
  the host's run report. It takes about 8 minutes, and the results go to `world\soak.log`.
- `world\checks\scan-flaky.gd -- FIRST COUNT` builds fixed islands and checks the cave interior and
  every jungle crossing, printing the seed and the blocker for any failure.
- `world\run_checks.ps1` covers solo play. After the one-branch merge (23 December 2026), every check that passed on `world-v7` still passes, and the ones that fail failed the same way there (V8-ART-PLAN.md lists them).
- Launch options for testing (after `--`):
  - `--host`, `--join=ADDRESS`, `--name=NAME`, `--autostart=N`, `--mode=expedition|continue`, `--seed=N`, `--test-saves`
  - `--bot`, `--bot=idle`, `--bot=chaos`, `--invisible`, `--reports` (headless runs write reports only with this)
  - `--drop-after=S` (client: drop the connection on purpose), `--open=map|help|options`
  - `--test-down=T`, `--test-skip-night`, `--start-time=T`
  - `--look-at-crew`, `--screenshot=PATH`, `--shot-delay=S`, `--quit-after=S`

## One branch (23 December 2026)

Everything is on `main`. `world-v7` (tanoojyt's new world, water, sound, main menu, arms and player body) and
`lowlight-boss-model` (the Lowlight's model and sounds) were merged into it, and `world-update` and `dev` were
retired; each old branch is kept as a tag, `archive/<name>`. The co-op here replaced `world-v7`'s "walk together"
multiplayer (stage 1 in MULTIPLAYER-PLAN.md), and the game follows `world-v7` in being the Expedition only.

## Porting the dev branch: plan

`dev` is a separate co-op build of this game with its own engine version, world and creatures. Its
systems are being rebuilt here on top of this game's world, creatures and Expedition, not copied
file for file.

| Phase | What comes over | Status |
|---|---|---|
| 1 | Online co-op (first built for the six-minute Rescue, which the water update later removed): lobby, shared island, host-run creatures that hunt the nearest player, shared door and caches, downs and revives, boarding, results, rematch, the network smoke test | **Done** |
| 2 | A Windows build friends can run without installing Godot: `Build-Windows.ps1` makes `build/LowlightIsland-windows.zip` (the game, PLAYING.txt, this file). F9 works only in test builds. The flaky cave check is found and fixed | **Done** |
| 3 | Co-op Expedition: shared pickups, pages, fitted parts, lamp, lighthouse door, days, weather and landslides; personal gear, breath and injuries. Every story threat hunts the nearest player. Crew saves and Continue | **Done** |
| 4 | Reconnecting to your place after a dropped connection (token, 2-minute wait, catch-up replay), silent pings, a shove, the island map | **Done** |
| 5 | Teaching and settings: first-time hints, How to play, Options (mouse, field of view, brightness, captions for howls with direction, hints), key rebinding | **Done** |
| 6 | Playtest tools: run reports (seed, timeline, stats, creature memory), the post-run question, F8 notes, a chaos-bot soak test | **Done** |
| 7 | Deeper creatures and moves: personalities, lessons (checking cover up close, decoys, flares), scars you can recognise; Nerve with private hallucinations; peeking, mantling, lying flat, resting in cover | **Done** |

**Not coming over, because this project decided differently:**

- dev's generated sound effects. The game now has world-v7's recorded sound pass (footsteps, ambience, water, weather, menu music) and the Lowlight's own sounds instead; howl captions still help.
- dev's four creature types. This game has its own six.
- dev's keeper's notes. The Expedition tells that story here. (Its skiff was rebuilt for this game: `story/skiff.gd`.)
- Git LFS. This repository stores models directly; switching would change everyone's setup.

## Other open work in this project

From README, STORY.md, WHAT-WE-BUILT.md, CLAUDE.md and MODEL-LIST.md:

- **Flaky checks:** the cave check is fixed. On some islands the waterfall's upland shelf lifted the cave floor; it no longer lifts landmark pads. The jungle crossing check passed on 30 fixed islands and wasn't reproduced. `world/checks/scan-flaky.gd` re-checks both.
- **World:**
  - a second waterfall or gorge set piece
  - model-based rocks
  - the 74 entries in MODEL-LIST.md, which are made by the model maker and drop in by name
- **Performance:** not measured on a GTX 1650 yet. On an RTX 4060 laptop at 1080p (24 December 2026, seed 1057, Medium) the summit, the crash site and the jungle run at 69, 91 and 94 fps, under the ~110 that matches 60 on a GTX 1650; the other views 120 to 167. Since then nights draw about a tenth less (moon shadows to 55% of the sun's reach, and no prop is drawn once it is too small to see); the new ground, leaves and storms (26 December 2026) draw about a tenth less again, but cost the card 4 to 11% more (old and new measured in turn while the card was also busy with something else). Measure again with `Measure-Speed.cmd` on a free card.
- **Co-op visuals:** teammates are people now (`player/teammate.gd` and `player/survivor_body.gd`, checked by `world/checks/test-coop-avatar.gd`): a worn survivor in their own jacket colour and their own outfit (hood and pack, bush hat and cape, caver's helmet, or goggles and scarf) who stands, walks, sprints, crouches, crawls, swims, climbs, rides the raft, carries the battery and reaches for you when caught. Their hands make the same moves as yours (shoving, throwing, bandaging, helping someone up: `doing` in the player state).
