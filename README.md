# Lowlight Island

A first-person survival horror game for Windows, alone or with up to three friends. Your plane comes down in a storm on an island that hunts at night. The creatures go by sight, light and sound, and you can't fight them: you hide.

Every run grows a new island, about 1.5 km across, with jungle, rivers, caves, a flooded lab and a lighthouse. Made with Godot 4.5.1.

* [Run the game](#run-the-game)
* [How to play](#how-to-play)
* [Controls](#controls)
* [Play with friends](#play-with-friends)
* [Saving and settings](#saving-and-settings)
* [If something goes wrong](#if-something-goes-wrong)
* [For developers](#for-developers)

## Run the game

You need Windows 10 or 11 and a graphics card that supports Vulkan. The Medium setting is aimed at 60 fps at 1080p on a GTX 1650.

### The easy way: the finished game

Got `LowlightIsland-windows.zip` from someone? (It isn't on GitHub. [Build it yourself](#build-the-zip-for-friends) if nobody has one.)

1. Unpack the zip into its own empty folder.
2. Run **LowlightIsland.exe**. Windows may say that it doesn't recognise the app, because it isn't signed: choose **More info**, then **Run anyway**.
3. Click **NEW GAME**. Growing the island takes about a minute, and the window may not answer for a moment. Don't close it.

### From this repository

You need [Git](https://git-scm.com/download/win) and about 3 GB of free space.

1. **Get the files.** Open PowerShell in the folder where you want the game (the download is about 460 MB):

   ```powershell
   git clone --depth 1 https://github.com/kesavakrishna/lowlight_island.git
   cd lowlight_island
   ```

   To work on the game as well, leave out `--depth 1`: you then get the whole history.

2. **Get the engine.** It is too big for GitHub. Download **Godot 4.5.1** for Windows (64-bit, the standard version, not .NET) from the [Godot archive](https://godotengine.org/download/archive/4.5.1-stable/). Make a folder called `engine` inside `lowlight_island`, put the two files in it and rename them:

   | Downloaded file | Rename it to |
   |---|---|
   | `Godot_v4.5.1-stable_win64.exe` | `engine\Godot.exe` |
   | `Godot_v4.5.1-stable_win64_console.exe` | `engine\Godot_console.exe` |

   Use exactly this version. Already have it somewhere else? Set the environment variable `GODOT_EXE` to its full path instead.

3. **Prepare the files, once.** This takes a minute or more. Without it, the game can't find its models and sounds:

   ```powershell
   engine\Godot_console.exe --headless --path . --import
   ```

   If it crashes, run it again: it goes on where it stopped.

4. **Play:** double-click **Play.cmd**.

**To update later:** run `git pull`, then step 3 again, because there may be new models or sounds.

## How to play

1. **Survive the first night.** Look for a page by the wreck. It points to the keeper's cabin.
2. **Search the keeper's cabin.** The journal names three lighthouse parts and where they are.
3. **Find the three parts**, in any order:
   * the **Power Core**, in the old mine, past a nest of sleeping Hollows. Light and running wake them.
   * the **Lens**, in a flooded lab in the lake. The diving mask from the fisherman's hut gives you the breath for it.
   * the **Fuel**, at the weather station on the summit. The rope and grapple from the gorge camp open two cliff climbs.
4. **Fit the parts at the lighthouse and light the lamp.** The light wakes the whole island. Shut the door, nail planks across it and hold out.
5. **Board the ship at dawn.**

There is no deadline: days repeat, and a day and a night take about 7 minutes. There is a second way off, too: the keeper's skiff, on a far beach.

**To stay alive:**

* **Crouch** in bushes, tall grass or thick leaves up a tree. Keep your **flashlight off** when they're near, and don't run past them.
* **Watch the place itself.** Lamps falter when something is close. When it hunts you, they go out one by one, mist closes in and doors slam. When they burn again, it has lost you.
* **Crows** fly up when anything comes near, you included, and everything hears them.
* **Deep water** is a refuge from land creatures, but it has its own hunters at night.
* **Long falls** injure or kill. A bandage (**H**) heals an injury.
* **Take what others left:** a lantern, smoke pots, bitter herbs, a machete.

All rules, places and creatures are in [STORY.md](STORY.md) (it gives everything away).

## Controls

Hold **Tab** in the game to see where to go, what you carry and every key. You can change the keys under **Esc**, then **Controls**.

| Key | What it does |
|---|---|
| **Mouse**, **W A S D** | Look, move |
| **Shift** / **Space** | Sprint / jump, or climb onto a ledge |
| **C** / **Ctrl** | Crouch / lie flat |
| **3** / **4** (hold) | Peek left / right |
| **F** | Flashlight |
| **E** | Use: pick up, climb, open, fit, board, help a teammate up |
| **Q** / **V** | In a tree: climb higher / build a platform |
| **B** / **T** | Place / turn a screen to hide behind |
| **G** | Throw a decoy |
| **Tab** (hold) / **M** / **J** | What to do / map / journal |
| **Z** (hold) | Binoculars |
| **1** / **2** | Flare / glow stick |
| **5** / **6** / **L** | Smoke pot / bitter herbs / lantern |
| **H** | Bandage |
| **X** / **right mouse** | Mark a spot for your crew / shove a creature back |
| **Esc** | Free the mouse; alone, this pauses the game and opens the settings |
| **F11** / **F3** / **F8** | Full screen / frame rate / write a note for the developers |
| **R** | A new island, after a run has ended |

**In the water:** W A S D swims where you look, Space goes up, C dives, Shift is a fast stroke.
**On the raft:** E gets on or off, W / S paddles, A / D turns.

With the mouse free, **H** opens How to play and **O** the options.

## Play with friends

For 2 to 4 players. Everyone needs the same version of the game.

1. Everyone clicks **MULTIPLAYER** on the main menu.
2. One player clicks **Host**. If Windows asks, allow the game through the firewall.
3. The others type the host's address and click **Join**.
   * **Same Wi-Fi:** use the address that the host's lobby shows.
   * **Different homes:** everyone installs [Tailscale](https://tailscale.com/download) (free) and uses the host's Tailscale address.
4. The host clicks **Start Expedition**, or **Continue crew expedition** if the crew has a save.

A caught player goes down instead of losing. Hold **E** beside them to help them up. The island doesn't pause. If someone's connection drops, their place waits for two minutes. The game uses port 24680. More in [CO-OP.md](CO-OP.md).

## Saving and settings

* **Saving:** the game saves at every dawn, and when you rest at the cabin's bunk. **LOAD GAME** on the main menu continues.
* **Settings:** on the main menu, or **Esc** during the game: quality (Low, Medium, High, Ultra), mouse sensitivity, volume, full screen and head bob. Under **Controls**: key bindings, field of view, brightness and captions for howls.
* **Your files**, including saves, settings and run reports, are in `%APPDATA%\Godot\app_userdata\Lowlight Island\`.

## If something goes wrong

| What you see | What to do |
|---|---|
| "Godot 4 was not found" | The engine isn't at `engine\Godot.exe`. See step 2 above. |
| Errors about files it can't open or load, or a start that never ends | Run the import (step 3) again. It is also needed after every `git pull`. |
| The window doesn't answer while the island grows | Normal: it takes about a minute, longer on a slow PC. Wait. |
| It runs slowly | Choose **Low** in the settings and close other programs. **Measure-Speed.cmd** measures your PC in about five minutes. |
| Friends can't join | Check that everyone has the same version, the host's firewall allows the game, and you use the Tailscale address between homes. |
| Git lists hundreds of `.import` files as changed | Godot only rewrote their line endings. `git add -u -- '*.import'` clears them. |

## For developers

Everything is on the one branch, **`main`**. Older branches are kept as tags named `archive/...`. Read [CLAUDE.md](CLAUDE.md) before you change anything: it explains how the code is built and which rules to follow.

### Programs in this folder

| Double-click | What it does |
|---|---|
| **Play.cmd** | Starts the game |
| **Forest-Walk.cmd** | A quiet walk by day, without the story. **1**, **2**, **3** jump to the forest, the river and the glow grove; **N** switches day and night |
| **Sound-Board.cmd** | Plays every sound in the game |
| **Measure-Speed.cmd** | Measures the frame rate and opens the results |

### Build the zip for friends

They then don't need Godot. You need the 4.5.1 export templates once: open the project in Godot and choose **Editor > Manage Export Templates > Download**. Then:

```powershell
powershell -ExecutionPolicy Bypass -File Build-Windows.ps1
```

The result is `build\LowlightIsland-windows.zip`.

### Test it

```powershell
# The 30 main checks, one after another (hours); the results go to world\checks.log
powershell -ExecutionPolicy Bypass -File world\run_checks.ps1

# One check (a few minutes). The others are in world\checks, such as test-new-trees.gd and test-water-fit.gd
engine\Godot_console.exe --headless --fixed-fps 60 --path . --script world/checks/test-water.gd

# Co-op between copies on this PC (about 10 minutes), and a long run with three players (about 5)
powershell -ExecutionPolicy Bypass -File world\checks\coop_smoke.ps1
powershell -ExecutionPolicy Bypass -File world\checks\soak.ps1
```

Run the last two alone, because they play in real time.

### Where to read more

| File | About |
|---|---|
| [STORY.md](STORY.md) | The rules: places, creatures, weather, tools and endings |
| [CO-OP.md](CO-OP.md) | Playing together, and how it works inside |
| [CLAUDE.md](CLAUDE.md) | How the code is built, all commands, and the rules for changing it |
| [V8-ART-PLAN.md](V8-ART-PLAN.md), [WATER-PLAN.md](WATER-PLAN.md) | The current work on the look and the water |
| [SOUND.md](SOUND.md), [audio/CREDITS.md](audio/CREDITS.md) | The sounds, and who recorded them |
| [WHAT-WE-BUILT.md](WHAT-WE-BUILT.md) | What has been built, in order |
| [LOWLIGHT_ISLAND.md](LOWLIGHT_ISLAND.md) | The original design |

**Credits:** the sounds are CC0 recordings from Freesound, except the menu music, by quatricise ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). The full list is in [audio/CREDITS.md](audio/CREDITS.md).
