# Runs every v3 check from the game folder and writes world/checks.log.
# Population-aware checks run with the full creature population; the older single-creature checks
# run with LOWLIGHT_SOLO_CREATURE=1 (see CLAUDE.md).
$v = Split-Path -Parent $PSScriptRoot
$engine = Join-Path $v "engine\Godot_console.exe"
$failed = $false
Set-Location $v
$out = Join-Path $v "world\checks.log"
"" | Set-Content $out
function Run-Check($script, $solo) {
	if ($solo) { $env:LOWLIGHT_SOLO_CREATURE = "1" } else { Remove-Item Env:LOWLIGHT_SOLO_CREATURE -ErrorAction SilentlyContinue }
	"== $script" + ($(if ($solo) { " (solo)" } else { "" })) | Add-Content $out
	$lines = & $engine --headless --fixed-fps 60 --path . --script $script 2>&1 | ForEach-Object { "$_" }
	$lines | Where-Object { $_ -match "FAIL|SCRIPT ERROR|Parse Error" } | Select-Object -First 12 | Add-Content $out
	$pass = ($lines | Where-Object { $_ -match "PASS" }).Count
	$fail = ($lines | Where-Object { $_ -match "FAIL" }).Count
	"pass $pass fail $fail exit $LASTEXITCODE" | Add-Content $out
	if ($LASTEXITCODE -ne 0 -or $fail -gt 0 -or ($lines -match "SCRIPT ERROR|Parse Error")) { $script:failed = $true }
}
Run-Check "creatures/test_creatures.gd" $false
Run-Check "world/checks/smoke_island.gd" $false
Run-Check "world/checks/test-open-world-v2.gd" $false
Run-Check "world/checks/test-branch-pursuit-v2.gd" $true
Run-Check "world/checks/test-branch-climb-v2.gd" $true
Run-Check "world/checks/test-jump-lod-v2.gd" $true
Run-Check "world/checks/test-island-bridge.gd" $true
Run-Check "world/checks/check-tree-ground.gd" $true
Run-Check "world/checks/test-jungle-v2.gd" $true
Run-Check "world/checks/test-canopy-stealth-v2.gd" $true
Run-Check "world/checks/test-habitat-pack-v2.gd" $true
Run-Check "world/checks/test-forest-walk-v2.gd" $true
Run-Check "world/checks/test-ecosystem.gd" $false
Run-Check "world/checks/test-expedition.gd" $true
Run-Check "world/checks/test-expedition-threats.gd" $false
Run-Check "world/checks/test-water.gd" $false
"done" | Add-Content $out
if ($failed) { exit 1 }

