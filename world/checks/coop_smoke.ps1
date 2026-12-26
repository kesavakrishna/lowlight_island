# Co-op smoke test: two copies of the game on this PC play scripted runs over the network (ENet on localhost).
# Both play as bots (--bot) and creatures ignore them (--invisible); the host knocks the client down on purpose
# (--test-down) and its bot helps it up; --test-skip-night runs the clock on to the pickup.
#   1. Expedition: the host's bot takes the three lighthouse parts, the client's bot a page; the down and revive;
#      the parts are fitted, the lamp lit, the host rests (saving the crew's expedition); the ship; both board.
#   2. Continue: a new session resumes that crew save and plays on to the ship.
#   3. Reconnect: the client drops its connection early in the run, rejoins with its token, rebuilds the island,
#      catches up from the host's replay, and both board. Both bots also ping and shove once.
# Each scenario checks that both games built the same island, that snapshots and player states flowed, and that
# every shared event reached both games. Saves go to test files (--test-saves). Takes about 10 minutes.
# Results in world\coop_smoke.log.
$v = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$engine = Join-Path $v "engine\Godot_console.exe"
$project = @("--path", $v)
$folder = $v
# An exported LowlightIsland.exe: test that build instead, from its own folder. Started in the project's, it
# quietly uses the files lying there, and an asset missing from the export goes unnoticed.
if ($env:LOWLIGHT_GAME) { $engine = (Resolve-Path $env:LOWLIGHT_GAME).Path; $project = @(); $folder = Split-Path $engine }
$out = Join-Path $v "world\coop_smoke.log"
$failed = 0
$report = @()
function Check($ok, $name) {
	if ($ok) { $script:report += "PASS $name" } else { $script:report += "FAIL $name"; $script:failed++ }
}
function Value($text, $key) {
	if ($text -match "SMOKE \w+ .*?\b$key=(\S+)") { return $Matches[1] } else { return "" }
}
function Run-Pair($tag, $hostArgs, $clientArgs, $minSnapshots = 100) {
	$hostLog = Join-Path $v "world\coop_$tag`_host.log"
	$clientLog = Join-Path $v "world\coop_$tag`_client.log"
	$common = @("--headless") + $project + @("--")
	$h = Start-Process -FilePath $engine -WorkingDirectory $folder -PassThru -NoNewWindow -RedirectStandardOutput $hostLog -RedirectStandardError "$hostLog.err" `
		-ArgumentList ($common + @("--host", "--name=Host", "--bot", "--invisible", "--autostart=2", "--seed=4242", "--test-skip-night", "--test-saves") + $hostArgs)
	Start-Sleep -Seconds 4
	$c = Start-Process -FilePath $engine -WorkingDirectory $folder -PassThru -NoNewWindow -RedirectStandardOutput $clientLog -RedirectStandardError "$clientLog.err" `
		-ArgumentList ($common + @("--join=127.0.0.1", "--name=Bot", "--bot", "--invisible", "--test-saves") + $clientArgs)
	Wait-Process -Id $h.Id, $c.Id -Timeout 480 -ErrorAction SilentlyContinue
	foreach ($p in @($h, $c)) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
	$hostText = (Get-Content $hostLog, "$hostLog.err" -ErrorAction SilentlyContinue) -join "`n"
	$clientText = (Get-Content $clientLog, "$clientLog.err" -ErrorAction SilentlyContinue) -join "`n"
	Check ($hostText -match "SMOKE host" -and $clientText -match "SMOKE client") "$tag`: both games ran to the end"
	Check ((Value $hostText "fingerprint") -ne "" -and (Value $hostText "fingerprint") -eq (Value $clientText "fingerprint")) "$tag`: both built the same island and creatures"
	Check ([int](Value $clientText "snapshots") -gt $minSnapshots) "$tag`: client drew the host's creatures and clock (snapshots: $(Value $clientText 'snapshots'))"
	Check ([int](Value $hostText "inputs") -gt 100) "$tag`: host received the client's state (states: $(Value $hostText 'inputs'))"
	Check (-not ($hostText + $clientText -match "SCRIPT ERROR|Parse Error|above the MTU|Node not found")) "$tag`: no script errors, missing nodes or oversized packets"
	return @($hostText, $clientText)
}
function Both($texts, $pattern, $name) {
	Check (($texts[0] -match $pattern) -and ($texts[1] -match $pattern)) $name
}

Remove-Item (Join-Path $env:APPDATA "Godot\app_userdata\Lowlight Island\test_crew_save.json") -ErrorAction SilentlyContinue
$expedition = Run-Pair "expedition" @("--test-down=4", "--quit-after=60") @("--quit-after=56")
foreach ($event in @("take", "down", "revive", "install", "light", "ship", "escaped", "end")) { Both $expedition "\[coop\] $event" "expedition: both games saw '$event'" }
Both $expedition "take \[0, \d{3,}\]" "expedition: the client's page reached both games"
Both $expedition "\[coop\] door \[true, false, true\]" "expedition: the cave door the client shut is shut in both games"
Both $expedition "whole crew reached the ship" "expedition: the run ended with both aboard the ship"

# A resumed run with the lamp already lit reaches the ship within seconds, so fewer snapshots flow.
$resumed = Run-Pair "continue" @("--mode=continue", "--quit-after=40") @("--quit-after=36") 5
Both $resumed "\[coop\] resumed day \d+: 1 pages, 3 parts fitted, lamp lit true" "continue: both games restored the crew save (page, parts, lamp)"
Both $resumed "whole crew reached the ship" "continue: the resumed run ended with both aboard the ship"

# The client drops 5 s in, before the ship comes. By the time it has rebuilt the island the ship is waiting, so
# its bot boards at once and the run can end before any snapshot reaches the rebuilt game (-1: not checked).
$reconnect = Run-Pair "reconnect" @("--quit-after=170") @("--drop-after=5", "--quit-after=45") -1
Check ($reconnect[0] -match "\[net\] peer \d+ rejoined as \d+") "reconnect: the host gave the client its place back"
Both $reconnect "\[coop\] back" "reconnect: both games saw the client come back"
Both $reconnect "\[coop\] ping" "reconnect: pings reached both games"
Check ($reconnect[0] -match "\[shove\] hit=") "reconnect: the host resolved a shove"
Both $reconnect "whole crew reached the ship" "reconnect: the run ended with both aboard"

$report += "pass $($report.Count - $failed) fail $failed"
$report | Set-Content $out
$report | ForEach-Object { Write-Output $_ }
if ($failed -gt 0) { exit 1 }
