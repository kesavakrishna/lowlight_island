**v4 update.** Read README.md for the current playable version. The 64 new environment models are integrated. The v3 handoff below records earlier work.

# Lowlight Island v3: start here (for ChatGPT / Codex)

This folder is the current playable game: Godot 4.5.1, GDScript, Compatibility renderer, Windows. Run it with `Play.cmd`.

Read these before changing anything, in this order:

1. **CLAUDE.md**: the full project handoff. It covers:
   - controls and the Expedition
   - stealth and climbing
   - which file and function does what
   - the creatures (`creatures/`)
   - the karst world (`world/`)
   - every owner decision, and how to run the checks

   The latest sections (Creatures, Habitat forest, Karst jungle world) take precedence over older text above them.
2. **MODEL-LIST.md**: the models still to be made, with exact names. A model baked into `flora/` under one of these names replaces its stand-in automatically (`MODEL_SLOTS` in `island.gd`). Rock models are not wired yet.
3. **WORLD-REFERENCE-VIDEO.md**: the look the owner wants (Avatar: Frontiers of Pandora free roam, in first person).
4. **creatures/MODEL-SWAP-SPEC.md**: rules for replacing the three creature models while keeping their animations.
5. **WORLD-DIAGNOSIS.md**: background only. It diagnoses the forest build before v3's changes. Some of its fix plan was tried and then reverted by the owner (tree "stands", many towers, domes, strong glow). CLAUDE.md records what stayed.

## Rules

- Make the smallest change that does the job, and reuse existing helpers.
- Keep the Expedition, co-op, climbing, creatures and tests working.
- Read the latest files on disk before editing. Claude also works in this folder, so never edit at the same time.
- **Owner decisions not to undo without asking:**
  - Big forests at about 55% of land, with 2–3 open plains.
  - Only 2–4 landmark towers.
  - Rock only on steep cliffs.
  - Mountains mostly walkable.
  - 480 fireflies over open ground and water.
  - No bloom and no glowing stand-in plants.
  - The earlier ground colours, with dense grass.
- **After a change, run** `world\run_checks.ps1` (results in `world\checks.log`). For visual changes, render pictures with `world/capture_world.gd`; the command is in CLAUDE.md.
- **F9** (test invisibility) is for testing only. It works only in debug runs (the editor or engine\Godot.exe), not in builds made with Build-Windows.ps1.

