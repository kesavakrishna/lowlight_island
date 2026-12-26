# Build the game as a standalone Windows program, plus a zip to send to friends (they don't need Godot).
# Needs the Godot 4.5.1 export templates: in the Godot editor, Editor > Manage Export Templates > Download,
# or extract the windows_*_x86_64 files from Godot_v4.5.1-stable_export_templates.tpz into
# %APPDATA%\Godot\export_templates\4.5.1.stable\.
# Usage (from this folder):  powershell -ExecutionPolicy Bypass -File Build-Windows.ps1
# Uses engine\Godot_console.exe, or the GODOT_EXE environment variable.
# Don't run it while world\run_checks.ps1 is running: it re-imports the project's models and data, and checks
# loading islands at that moment can fail (a canopy stealth check did).
$ErrorActionPreference = "Stop"
$project = $PSScriptRoot
$engine = if ($env:GODOT_EXE) { $env:GODOT_EXE } else { Join-Path $project "engine\Godot_console.exe" }
if (-not (Test-Path $engine)) { throw "Godot 4.5.1 not found: put it in engine\ or set GODOT_EXE." }
$out = Join-Path $project "build\windows"
New-Item -ItemType Directory -Force $out | Out-Null
$exe = Join-Path $out "LowlightIsland.exe"
if (Test-Path $exe) { Remove-Item $exe }

foreach ($try in 1..3) {   # the first import after new assets can crash: it goes on where it stopped
    & $engine --headless --path "$project" --import | Out-Null
    if ($LASTEXITCODE -eq 0) { break }
}
if ($LASTEXITCODE -ne 0) { throw "Import failed three times: run the engine with --import and read its last lines." }
& $engine --headless --path "$project" --export-release "Windows Desktop" $exe
if (-not (Test-Path $exe)) { throw "Export failed: no LowlightIsland.exe. Are the 4.5.1 export templates installed?" }

Copy-Item (Join-Path $project "CO-OP.md") $out -Force
@"
LOWLIGHT ISLAND

Run LowlightIsland.exe. Windows may say the app is unrecognised (it isn't signed): choose
"More info", then "Run anyway". Building the island takes a little while at the start.

Solo: NEW GAME on the main menu (or LOAD GAME to continue).

With friends (2-4 players, everyone on this same version):
1. Click MULTIPLAYER on the main menu.
2. One player clicks Host. Allow the game through the Windows firewall if asked.
3. The others type the host's address and click Join.
   - Same Wi-Fi: the local address the host's lobby shows.
   - Different homes: install Tailscale (free) on every PC and use the host's Tailscale address.
4. The host clicks Start Expedition.
A caught player goes down; hold E beside them to help them up. More in CO-OP.md.
H shows How to play, with every key.

After each run the game asks what you'd do differently and writes a report to
%APPDATA%\Godot\app_userdata\Lowlight Island\runs\. Please send those, and anything that felt
wrong, to whoever gave you the game.

Saves are in %APPDATA%\Godot\app_userdata\Lowlight Island\.
"@ | Set-Content -Encoding utf8 (Join-Path $out "PLAYING.txt")

$zip = Join-Path $project "build\LowlightIsland-windows.zip"
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path (Join-Path $out "*") -DestinationPath $zip
Write-Output "Built $zip"
