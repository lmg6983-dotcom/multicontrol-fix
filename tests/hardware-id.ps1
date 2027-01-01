# Tests hardware-id.ps1 on a throwaway key under HKCU. The real device entries are not touched.
$ErrorActionPreference = 'Stop'
$script = Join-Path (Split-Path $PSScriptRoot -Parent) 'hardware-id.ps1'
$root = 'HKCU:\Software\MultiControlFixTest-' + [guid]::NewGuid()
$failed = 0
function Assert($name, $ok) { if (-not $ok) { $script:failed++ }; '{0} {1}' -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $name }
function Ids($sub) { (Get-Item -LiteralPath "$root\$sub").GetValue('HardwareID') -join '|' }
try {
    $want = @{}; $orig = @{}
    foreach ($s in '', '&MI_00', '&MI_02') {
        $k = "VID_3625&PID_010B$s\1"
        New-Item "$root\$k" -Force | Out-Null
        $v = "USB\VID_3625&PID_010B&REV_0000$s", "USB\VID_3625&PID_010B$s"
        Set-ItemProperty -LiteralPath "$root\$k" -Name HardwareID -Value ([string[]]$v) -Type MultiString
        $orig[$k] = $v -join '|'; $want[$k] = (@("USB\VID_0BDA&PID_B851$s") + $v) -join '|'
    }
    New-Item "$root\VID_3625&PID_010B&MI_00\odd" -Force | Out-Null
    Set-ItemProperty -LiteralPath "$root\VID_3625&PID_010B&MI_00\odd" -Name HardwareID -Value ([string[]]@('USB\SOMETHING')) -Type MultiString
    New-Item "$root\VID_1111&PID_2222\1" -Force | Out-Null
    Set-ItemProperty -LiteralPath "$root\VID_1111&PID_2222\1" -Name HardwareID -Value ([string[]]@('USB\VID_1111&PID_2222')) -Type MultiString

    & $script -Worker -Action Apply -Root $root | Out-Null
    foreach ($k in $want.Keys) { Assert "apply $k" ((Ids $k) -eq $want[$k]) }
    & $script -Worker -Action Apply -Root $root | Out-Null
    foreach ($k in $want.Keys) { Assert "apply twice $k" ((Ids $k) -eq $want[$k]) }
    Assert 'still a multi-string' ((Get-Item -LiteralPath "$root\VID_3625&PID_010B\1").GetValueKind('HardwareID') -eq 'MultiString')
    & $script -Worker -Action Restore -Root $root | Out-Null
    foreach ($k in $orig.Keys) { Assert "restore $k" ((Ids $k) -eq $orig[$k]) }
    Assert 'unexpected entry untouched' ((Ids 'VID_3625&PID_010B&MI_00\odd') -eq 'USB\SOMETHING')
    Assert 'other device untouched' ((Ids 'VID_1111&PID_2222\1') -eq 'USB\VID_1111&PID_2222')
} finally { Remove-Item -LiteralPath $root -Recurse -Force -Confirm:$false }
if ($failed) { throw "$failed check(s) failed" }
