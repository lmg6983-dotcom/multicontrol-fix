# Dry-runs the watcher in eight situations at the same time. Never touches the real radios.
#   radio: hang  = goes silent when advertising starts, a reset revives it
#          dead  = stays silent, also after a reset
#          alive = always hears something
#   resets = before the 30-minute pause (6 s here), after = at least this many once the pause is over
#   back / silent = results reported after the resets; -1 = any number
$ErrorActionPreference = 'Stop'
$exe = Join-Path (Split-Path $PSScriptRoot -Parent) 'dist\MultiControlFix.exe'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mcf-test-' + [guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
$cases = @(
    @{ n = 'idle-hang';       audio = 'idle';  radio = 'hang';  err = 'Success';           loop = $false; resets = 1; after = 0; asks = 0; back = 1;  silent = 0;  pauses = 0 }
    @{ n = 'earphones-wait';  audio = 'busy';  radio = 'hang';  err = 'Success';           loop = $true;  resets = 0; after = 0; asks = 1; back = 0;  silent = 0;  pauses = 0 }
    @{ n = 'earphones-click'; audio = 'click'; radio = 'hang';  err = 'Success';           loop = $false; resets = 1; after = 0; asks = 1; back = 1;  silent = 0;  pauses = 0 }
    @{ n = 'still-receiving'; audio = 'idle';  radio = 'alive'; err = 'Success';           loop = $true;  resets = 0; after = 0; asks = 0; back = 0;  silent = 0;  pauses = 0 }
    @{ n = 'bluetooth-off';   audio = 'idle';  radio = 'dead';  err = 'RadioNotAvailable'; loop = $false; resets = 0; after = 0; asks = 0; back = 0;  silent = 0;  pauses = 0 }
    @{ n = 'reset-fails';     audio = 'idle';  radio = 'dead';  err = 'Success';           loop = $false; resets = 1; after = 0; asks = 0; back = 0;  silent = 1;  pauses = 0 }
    @{ n = 'keeps-hanging';   audio = 'idle';  radio = 'dead';  err = 'Success';           loop = $true;  resets = 3; after = 1; asks = 0; back = 0;  silent = -1; pauses = 1 }
    @{ n = 'hangs-again';     audio = 'idle';  radio = 'hang';  err = 'Success';           loop = $true;  resets = 3; after = 1; asks = 0; back = -1; silent = 0;  pauses = 1 }
)
$failed = 0
try {
    $procs = foreach ($c in $cases) {
        'start' | Out-File "$tmp\$($c.n).in" -Encoding ascii
        Start-Process $exe -PassThru -ArgumentList 'sim', "`"$tmp\$($c.n).in`"", $c.audio, $c.radio, '32', "`"$tmp\$($c.n).out`""
    }
    Start-Sleep 2
    for ($i = 0; $i -lt 6; $i++) {
        $t = Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'
        foreach ($c in $cases) {
            if ($i -eq 0 -or $c.loop) { "$t [INFO] Advertisement Publisher Status: Started, Error: $($c.err)" | Out-File "$tmp\$($c.n).in" -Append -Encoding ascii }
        }
        Start-Sleep 3
    }
    $procs | Wait-Process -Timeout 30
    foreach ($c in $cases) {
        $o = @(Get-Content "$tmp\$($c.n).out" -Encoding UTF8)
        $at = 0
        while ($at -lt $o.Count -and $o[$at] -notmatch 'pause is over') { $at++ }
        $resets = @(@($o | Select-Object -First $at) -match 'SIM RESET').Count
        $after = @(@($o | Select-Object -Skip $at) -match 'SIM RESET').Count
        $pauses = @($o -match 'pause is over').Count
        $asks = @($o -match 'ASK:').Count
        $back = @($o -match 'reset result: signal is back').Count
        $silent = @($o -match 'reset result: still no signal').Count
        $ok = $resets -eq $c.resets -and $after -ge $c.after -and $pauses -eq $c.pauses -and $asks -eq $c.asks -and
              $c.back -in -1, $back -and $c.silent -in -1, $silent -and @($o -match 'ERROR').Count -eq 0
        '{0} {1}: resets {2} (+{3} after a pause), questions {4}, signal back {5}, still silent {6}' -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $c.n, $resets, $after, $asks, $back, $silent
        if (-not $ok) { $failed++; $o | ForEach-Object { "     $_" } }
    }
} finally { Remove-Item $tmp -Recurse -Force -Confirm:$false }
if ($failed) { throw "$failed case(s) failed" }
