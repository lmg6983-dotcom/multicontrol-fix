# Dry-runs the watcher in six situations at the same time. Never touches the real radios.
$ErrorActionPreference = 'Stop'
$exe = Join-Path (Split-Path $PSScriptRoot -Parent) 'dist\MultiControlFix.exe'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mcf-test-' + [guid]::NewGuid())
New-Item -ItemType Directory $tmp | Out-Null
$cases = @(
    @{ n = 'idle-hang';       audio = 'idle';  radio = 'dead';  err = 'Success';           loop = $false; resets = 1; asks = 0 }
    @{ n = 'earphones-wait';  audio = 'busy';  radio = 'dead';  err = 'Success';           loop = $true;  resets = 0; asks = 1 }
    @{ n = 'earphones-click'; audio = 'click'; radio = 'dead';  err = 'Success';           loop = $false; resets = 1; asks = 1 }
    @{ n = 'still-receiving'; audio = 'idle';  radio = 'alive'; err = 'Success';           loop = $false; resets = 0; asks = 0 }
    @{ n = 'bluetooth-off';   audio = 'idle';  radio = 'dead';  err = 'RadioNotAvailable'; loop = $false; resets = 0; asks = 0 }
    @{ n = 'keeps-hanging';   audio = 'idle';  radio = 'dead';  err = 'Success';           loop = $true;  resets = 3; asks = 0 }
)
$failed = 0
try {
    $procs = foreach ($c in $cases) {
        'start' | Out-File "$tmp\$($c.n).in" -Encoding ascii
        Start-Process $exe -PassThru -ArgumentList 'sim', "`"$tmp\$($c.n).in`"", $c.audio, $c.radio, '24', "`"$tmp\$($c.n).out`""
    }
    Start-Sleep 2
    for ($i = 0; $i -lt 6; $i++) {
        $t = Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'
        foreach ($c in $cases) {
            if ($i -eq 0 -or $c.loop) { "$t [INFO] Advertisement Publisher Status: Started, Error: $($c.err)" | Out-File "$tmp\$($c.n).in" -Append -Encoding ascii }
        }
        Start-Sleep 3
    }
    $procs | Wait-Process -Timeout 20
    foreach ($c in $cases) {
        $o = @(Get-Content "$tmp\$($c.n).out")
        $r = @($o -match 'SIM RESET').Count; $a = @($o -match 'ASK:').Count; $e = @($o -match 'ERROR').Count
        $ok = $r -eq $c.resets -and $a -eq $c.asks -and $e -eq 0
        if (-not $ok) { $failed++ }
        '{0} {1}: resets {2}/{3}, questions {4}/{5}, errors {6}' -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $c.n, $r, $c.resets, $a, $c.asks, $e
    }
} finally { Remove-Item $tmp -Recurse -Force -Confirm:$false }
if ($failed) { throw "$failed case(s) failed" }
