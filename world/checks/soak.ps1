# Soak test: a host and two clients on this PC, all chaos bots (--bot=chaos) pressing random keys, walking
# in random directions and jumping around the island, in the Expedition. Creatures
# can catch them, so downs, revives and the end of the run all happen for real. Fails on any script or
# engine error. The host also writes a run report (--reports), which is checked for its fields.
# Takes about 5 minutes. Results in world\soak.log.
param([int]$Seconds = 120)
$v = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$engine = Join-Path $v "engine\Godot_console.exe"
$project = @("--path", $v)
$folder = $v
# An exported LowlightIsland.exe: test that build instead, from its own folder. Started in the project's, it
# quietly uses the files lying there, and an asset missing from the export goes unnoticed.
if ($env:LOWLIGHT_GAME) { $engine = (Resolve-Path $env:LOWLIGHT_GAME).Path; $project = @(); $folder = Split-Path $engine }
$out = Join-Path $v "world\soak.log"
$runs = Join-Path $env:APPDATA "Godot\app_userdata\Lowlight Island\runs"
$report = @()
$failed = 0
function Check($ok, $name) {
	if ($ok) { $script:report += "PASS $name" } else { $script:report += "FAIL $name"; $script:failed++ }
}
foreach ($mode in @("expedition")) {
	$before = @(Get-ChildItem $runs -Filter *.json -ErrorAction SilentlyContinue).Count
	$common = @("--headless") + $project + @("--", "--bot=chaos", "--test-saves")
	$logs = @()
	$procs = @()
	$hostLog = Join-Path $v "world\soak_$mode`_host.log"
	$logs += $hostLog
	$procs += Start-Process -FilePath $engine -WorkingDirectory $folder -PassThru -NoNewWindow -RedirectStandardOutput $hostLog -RedirectStandardError "$hostLog.err" `
		-ArgumentList ($common + @("--host", "--name=Chaos1", "--autostart=3", "--mode=$mode", "--reports", "--quit-after=$Seconds"))
	Start-Sleep -Seconds 4
	foreach ($n in 2..3) {
		$log = Join-Path $v "world\soak_$mode`_client$n.log"
		$logs += $log
		$procs += Start-Process -FilePath $engine -WorkingDirectory $folder -PassThru -NoNewWindow -RedirectStandardOutput $log -RedirectStandardError "$log.err" `
			-ArgumentList ($common + @("--join=127.0.0.1", "--name=Chaos$n", "--quit-after=$($Seconds - 6 - 10*(3-$n))"))  # 10 s apart: two players never leave in the same instant (then the engine itself sends to the second)
		Start-Sleep -Seconds 1
	}
	Wait-Process -Id ($procs | ForEach-Object { $_.Id }) -Timeout ($Seconds + 360) -ErrorAction SilentlyContinue
	foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
	$text = ($logs | ForEach-Object { (Get-Content $_, "$_.err" -ErrorAction SilentlyContinue) -join "`n" }) -join "`n"
	$errors = ($text -split "`n") | Where-Object { $_ -match "SCRIPT ERROR|^ERROR:|Parse Error" }
	Check (($text -split "SMOKE ").Count -ge 4) "$mode`: all three games ran to the end"
	Check ($errors.Count -eq 0) "$mode`: no script or engine errors ($($errors.Count))"
	$errors | Select-Object -First 8 | ForEach-Object { $script:report += "    $_" }
	$after = @(Get-ChildItem $runs -Filter *.json -ErrorAction SilentlyContinue | Sort-Object LastWriteTime)
	if ($text -match "\[coop\] end") {
		$ok = $after.Count -gt $before
		if ($ok) {
			$data = Get-Content $after[-1].FullName -Raw | ConvertFrom-Json
			$ok = ($data.seed -ne $null) -and ($data.timeline.Count -gt 0) -and ($data.stats.metres_walked -ge 0)
		}
		Check $ok "$mode`: the run ended and the host wrote a run report with a timeline"
	}
}
$report += "pass $($report.Count - $failed - @($report | Where-Object { $_ -like '    *' }).Count) fail $failed"
$report | Set-Content $out
$report | ForEach-Object { Write-Output $_ }
if ($failed -gt 0) { exit 1 }
