# Co-op smoke test: two copies of the game on this PC play a scripted Rescue over the network (ENet on
# localhost). The host and a client both run as bots (--bot): they fetch the battery, the host knocks the
# client down on purpose (--test-down) and the host's bot helps it up, the radio is powered, the clock jumps
# to the pickup dawn (--test-skip-night) and both board. Checks that both built the same island, that
# snapshots and player states flowed, and that every shared event reached both games.
# Takes 2-4 minutes (each game builds the island twice). Results in world\coop_smoke.log.
$v = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$engine = Join-Path $v "engine\Godot_console.exe"
$hostLog = Join-Path $v "world\coop_host.log"
$clientLog = Join-Path $v "world\coop_client.log"
$out = Join-Path $v "world\coop_smoke.log"
$common = @("--headless", "--path", $v, "--")
$h = Start-Process -FilePath $engine -PassThru -NoNewWindow -RedirectStandardOutput $hostLog -RedirectStandardError "$hostLog.err" `
	-ArgumentList ($common + @("--host", "--name=Host", "--bot", "--invisible", "--autostart=2", "--seed=4242", "--test-down=10.5", "--test-skip-night", "--quit-after=45"))
Start-Sleep -Seconds 4
$c = Start-Process -FilePath $engine -PassThru -NoNewWindow -RedirectStandardOutput $clientLog -RedirectStandardError "$clientLog.err" `
	-ArgumentList ($common + @("--join=127.0.0.1", "--name=Bot", "--bot", "--invisible", "--quit-after=40"))
Wait-Process -Id $h.Id, $c.Id -Timeout 420 -ErrorAction SilentlyContinue
foreach ($p in @($h, $c)) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }

$hostText = (Get-Content $hostLog, "$hostLog.err" -ErrorAction SilentlyContinue) -join "`n"
$clientText = (Get-Content $clientLog, "$clientLog.err" -ErrorAction SilentlyContinue) -join "`n"
$failed = 0
$report = @()
function Check($ok, $name) {
	if ($ok) { $script:report += "PASS $name" } else { $script:report += "FAIL $name"; $script:failed++ }
}
function Value($text, $key) {
	if ($text -match "SMOKE \w+ .*?\b$key=(\S+)") { return $Matches[1] } else { return "" }
}
Check ($hostText -match "SMOKE host" -and $clientText -match "SMOKE client") "both games ran to the end"
Check ((Value $hostText "fingerprint") -ne "" -and (Value $hostText "fingerprint") -eq (Value $clientText "fingerprint")) "both built the same island and creatures"
Check ([int](Value $clientText "snapshots") -gt 100) "client drew the host's creatures and clock (snapshots: $(Value $clientText 'snapshots'))"
Check ([int](Value $hostText "inputs") -gt 100) "host received the client's state (states: $(Value $hostText 'inputs'))"
Check ([double](Value $hostText "remote_from_spawn") -gt 5) "host saw the client move"
foreach ($event in @("battery", "down", "revive", "power", "escaped", "end")) {
	Check (($hostText -match "\[coop\] $event") -and ($clientText -match "\[coop\] $event")) "both games saw '$event'"
}
Check ($hostText -match "whole crew reached the rescue boat" -and $clientText -match "whole crew reached the rescue boat") "the run ended with both aboard"
Check (-not ($hostText + $clientText -match "SCRIPT ERROR|Parse Error")) "no script errors"
$report += "pass $($report.Count - $failed) fail $failed"
$report | Set-Content $out
$report | ForEach-Object { Write-Output $_ }
if ($failed -gt 0) { exit 1 }
