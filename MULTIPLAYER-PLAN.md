# Multiplayer: plan and status (December 2026)

> **Status, 23 December 2026: superseded.** When `world-v7` was merged into `main`, the co-op built on `main`
> replaced this plan: stages 2–5 below (shared world, creatures that hunt every player, downs and revives, the
> shared story and crew saves, reconnecting, pings and results) already exist there. Stage 1's `net/session.gd`
> was replaced by `net/net.gd`, `net/lobby.gd` and `net/coop.gd`, which use port **24680**, not 7777. See CO-OP.md.
> The rest of this file is the history of stage 1.

Co-op for 2–4 friends. The plan has five stages. Each one is built only when the owner says so.

1. **Walk together** (built 8 December 2026): Host and Join on the title screen; everyone gets the same island and the same time of day, and sees the others moving with their names over their heads.
2. **Shared world**: items, wood, building, doors and the raft are the same for everyone.
3. **Creatures**: creatures come back, run by the host, and hunt every player. Downed players can be revived.
4. **Story and saves**: the expedition is shared, and the host's save holds the whole crew.
5. **Polish**: four players, reconnecting, map pings, and a results screen.

## How it works (stage 1)

* **The network:** Godot's high-level multiplayer over ENet (UDP port **7777**). One player hosts and plays at the same time (a listen server). Up to three friends join by address. All the code is in `net/session.gd`, which is the island's child node `Session` on every machine.
* **The island:**
  * The host sends only the world seed. Every generator draws from it, so each machine builds the same island itself.
  * `NET_VERSION` must match on both machines, so two different builds never meet on different islands.
  * `generate_layout` now keeps the seed non-negative. Before, a negative seed read as "no seed": a joiner, or a save with such a seed, would have grown a different island.
* **Players:**
  * Each machine sends its own player 20 times a second: position, facing, look, and the crouch, swim, flashlight and climbing flags.
  * The others are drawn as the passenger (`player/passenger/Passenger.scn`, the paused stand-in body). Their walk is driven by code (`Remote.pose`: legs, arms, crouch, swim stroke).
  * Each figure has a name label that shows through trees and gives the distance past 20 m. Their flashlight is drawn too.
  * Players don't collide with each other yet.
* **Time of day:**
  * The host's clock counts.
  * In a session the clock runs even while someone is paused (`island.advance_clock`, `world_running`).
  * The host sends its clock every second. A joiner eases toward it, or snaps when it is more than 3 s off.
* **Joining:**
  * The joiner connects, then says hello (version and name). The host welcomes it with the seed, its clock and the player list.
  * Then the joiner builds the island. Its `_ready` waits for this before `generate_layout`.
  * Building blocks the game for up to a minute. During the build, both ends allow a 3-minute ENet timeout (`patience`). They go back to the usual 30 s timeout 45 s after the joiner is in (`settle`).
* **Off in a session until later stages:**
  * Creatures: the population, the crash-site Hollow, the story's sleepers and threats.
  * Saving (`expedition.save_game`), so a session never touches a solo save. R (new island) and C (continue) on the title screen are off too.
  * The story and the weather still run on each machine by itself, so they can differ between players.
* **The menu (`ui/main_menu.gd`):**
  * MULTIPLAYER opens a panel: your name, HOST A GAME, the host's address and JOIN, and BACK.
  * Your name and the last address are remembered in `user://multiplayer.cfg`.
  * When a join fails, the panel says why: no answer, a different version, or the host never sent its island.
* **Starting without the menu:**
  * `-- --host` or `-- --join=ADDRESS`, with `--name=NAME`.
  * Tests set the static `island.net_request` instead.

## Playing with friends

1. **Reach each other.** The simplest way is **Tailscale** (free): everyone installs it and signs in. The host shares their machine with the friends, or all of you join one tailnet. Each machine then has an address that starts with `100.`. Port forwarding UDP 7777 on the host's router also works, but is harder and exposes the port to the internet.
2. **Everyone needs the same build.** Copy this whole folder, or a Windows export, to each friend.
3. **The host:** Play.cmd → MULTIPLAYER → name → HOST A GAME. When Windows Firewall asks, allow Godot. If friends can't connect over Tailscale, allow it on public networks as well. The start screen lists the addresses friends can use; the `100.` one is Tailscale's.
4. **Each friend:** Play.cmd → MULTIPLAYER → name → the host's address → JOIN. Building the island takes about a minute.
5. **On one PC** (for testing): start Play.cmd twice. Host in one window and join `127.0.0.1` in the other.

## Checks

* `world/checks/test-multiplayer.gd` runs two copies of the game on this PC. Start the host, wait for `HOST READY`, then start the joiner (commands at the top of the file). Each prints PASS/FAIL lines and an `ISLAND` fingerprint; the two must match. Add `--pictures` to a windowed host to save views of the friend.
* `net/preview_remote.gd` (windowed) writes pictures of a figure walking, running, crouching, standing, and walking at night with a flashlight to `world/review/multiplayer/`.
* Result on 8 December 2026:
  * Both copies passed every check: the same island, starting 1.6 m apart, each seeing the other walk, the clock within 0.02 s, no creatures, no save written.
  * A headless build takes about 50 s.
