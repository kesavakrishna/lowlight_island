# Runs every v3 check from the game folder and writes world/checks.log.
# Population-aware checks run with the full creature population; the older single-creature checks
# run with LOWLIGHT_SOLO_CREATURE=1 (see CLAUDE.md).
$v = Split-Path -Parent $PSScriptRoot
$engine = Join-Path $v "engine\Godot_console.exe"
$failed = $false
Set-Location $v
$out = Join-Path $v "world\checks.log"
"" | Set-Content $out
$limit = 45   # minutes per check: a check that hits a script error never quits, so it is stopped
$log = Join-Path $env:TEMP "lowlight_check.log"
function Run-Check($script, $solo) {
	if ($solo) { $env:LOWLIGHT_SOLO_CREATURE = "1" } else { Remove-Item Env:LOWLIGHT_SOLO_CREATURE -ErrorAction SilentlyContinue }
	"== $script" + ($(if ($solo) { " (solo)" } else { "" })) | Add-Content $out
	$p = Start-Process -FilePath $engine -PassThru -NoNewWindow -RedirectStandardOutput $log -RedirectStandardError "$log.err" `
		-ArgumentList @("--headless", "--fixed-fps", "60", "--path", ".", "--script", $script)
	$null = $p.Handle   # keeps ExitCode readable once it ends
	if (-not $p.WaitForExit($limit*60000)) {
		taskkill /PID $p.Id /T /F | Out-Null   # /T: the console exe runs the game as a child process
		"FAIL timed out after $limit minutes" | Add-Content $out
	}
	$lines = @(Get-Content $log, "$log.err" -ErrorAction SilentlyContinue)
	$lines | Where-Object { $_ -cmatch "FAIL|SCRIPT ERROR|Parse Error" } | Select-Object -First 12 | Add-Content $out
	$pass = ($lines | Where-Object { $_ -cmatch "PASS" }).Count
	# -cmatch: case-sensitive, so a line such as "0 failures" is not a failure
	$fail = ($lines | Where-Object { $_ -cmatch "FAIL" }).Count
	"pass $pass fail $fail exit $($p.ExitCode)" | Add-Content $out
	if ($p.ExitCode -ne 0 -or $fail -gt 0 -or ($lines -cmatch "SCRIPT ERROR|Parse Error")) { $script:failed = $true }
}
# smoke_island.gd and test-open-world-v2.gd test the island from before world v7 (V8-ART-PLAN.md), so they are left out.
Run-Check "creatures/test_creatures.gd" $false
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
Run-Check "world/checks/test-skiff.gd" $false
Run-Check "world/checks/test-machete.gd" $false
Run-Check "world/checks/test-endings.gd" $false
Run-Check "world/checks/test-alive.gd" $false
Run-Check "world/checks/test-water.gd" $false
Run-Check "world/checks/test-sound.gd" $false
Run-Check "world/checks/test-score.gd" $false
Run-Check "world/checks/test-mood.gd" $false
Run-Check "world/checks/test-hud.gd" $false
Run-Check "world/checks/test-arms.gd" $false
Run-Check "world/checks/test-own-body.gd" $false
Run-Check "world/checks/test-gear.gd" $false
Run-Check "world/checks/test-wildlife.gd" $false
Run-Check "world/checks/test-stuck.gd" $false
Run-Check "world/checks/test-logs.gd" $false
Run-Check "world/checks/test-coop-avatar.gd" $false
Run-Check "world/checks/test-speed.gd" $false
"done" | Add-Content $out
if ($failed) { exit 1 }

