# Tests driver-swap.ps1 on made-up files in a temporary folder. The device commands are replaced, so the real dongle and
# the Windows folder are not touched.
$ErrorActionPreference = 'Stop'
$script = Join-Path (Split-Path $PSScriptRoot -Parent) 'driver-swap.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ('mcf-swap-' + [guid]::NewGuid())
$failed = 0
function Assert($name, $ok) { if (-not $ok) { $script:failed++ }; '{0} {1}' -f $(if ($ok) { 'PASS' } else { 'FAIL' }), $name }

# Replacements for the commands that would touch the device.
$state = @{}
function Get-PnpDevice { [CmdletBinding()] param($InstanceId, [switch]$PresentOnly) if ($state.Device) { [pscustomobject]@{ InstanceId = 'USB\VID_3625&PID_010B&MI_00\TEST'; Status = $state.Status } } }
function Get-PnpDeviceProperty { [CmdletBinding()] param($InstanceId, $KeyName) [pscustomobject]@{ Data = $state.Inf } }
function Disable-PnpDevice { [CmdletBinding()] param($InstanceId, [switch]$Confirm) if ($state.Veto) { throw 'in use' }; $state.Calls += 'off ' }
function Enable-PnpDevice { [CmdletBinding()] param($InstanceId, [switch]$Confirm) $state.Calls += 'on ' }
function Get-CimInstance { [CmdletBinding()] param($ClassName, $Filter) [pscustomobject]@{ State = 'Stopped' } }
function Get-AuthenticodeSignature { [CmdletBinding()] param($LiteralPath) [pscustomobject]@{ Status = $state.Signature } }
function Start-Sleep { }

$files = [ordered]@{ 'RtkBtfilter.sys' = 'System32\drivers\RtkBtfilter.sys'; 'rtl8851b_bt_fw_rom_patch.dat' = 'rtl8851b_mp_chip_bt40_fw_asic_rom_patch_new'; 'PidVid_List.dat' = 'PidVid_List' }
function Reset-Test {
    if (Test-Path $root) { Remove-Item -LiteralPath $root -Recurse -Force -Confirm:$false }
    foreach ($d in 'win\System32\drivers', 'win\INF', 'store\rtkfilter.inf_tp', 'store\rtkfilter.inf_ug', 'store\rtkfilter.inf_old') { New-Item -ItemType Directory "$root\$d" -Force | Out-Null }
    foreach ($s in 'tp', 'ug', 'old') { foreach ($n in $files.Keys) { Set-Content "$root\store\rtkfilter.inf_$s\$n" "$s $n" } }
    Set-Content "$root\store\rtkfilter.inf_tp\Rtkfilter.inf" 'USB\VID_3625&PID_010B&MI_00'
    Set-Content "$root\store\rtkfilter.inf_old\rtkfilter.inf" 'USB\VID_3625&PID_010B&MI_00 older'
    Set-Content "$root\store\rtkfilter.inf_ug\Rtkfilter.inf" 'USB\VID_0BDA&PID_B851&MI_00'
    Copy-Item "$root\store\rtkfilter.inf_tp\Rtkfilter.inf" "$root\win\INF\oem1.inf"
    Copy-Item "$root\store\rtkfilter.inf_ug\Rtkfilter.inf" "$root\win\INF\oem2.inf"
    foreach ($n in $files.Keys) { Copy-Item "$root\store\rtkfilter.inf_tp\$n" "$root\win\$($files[$n])" }
    $state.Device = $true; $state.Status = 'OK'; $state.Inf = 'oem1.inf'; $state.Veto = $false; $state.Signature = 'Valid'; $state.Calls = ''; $state.Firmware = $null
}
# By default the running firmware follows the firmware file, as on a dongle that was plugged in again.
$firmware = {
    if ($null -ne $state.Firmware) { return $state.Firmware }
    if ((Get-Content "$root\win\$($files['rtl8851b_bt_fw_rom_patch.dat'])") -like 'ug*') { '01E7/2405' } else { '01A2/654C' }
}
function Invoke-Swap($action) {
    $hash = @{}
    foreach ($n in 'RtkBtfilter.sys', 'rtl8851b_bt_fw_rom_patch.dat') { $hash[$n] = (Get-FileHash "$root\store\rtkfilter.inf_ug\$n").Hash }
    if ($state.OtherUgreen) { $hash['RtkBtfilter.sys'] = '0' * 64 }
    $state.Error = ''
    try { $state.Output = (& $script -Action $action -Mock @{ Store = "$root\store"; Windows = "$root\win"; Hash = $hash; Firmware = $firmware } 6>&1 | Out-String) } catch { $state.Error = $_.Exception.Message; $state.Output = '' }
}
function Live { ($files.Values | ForEach-Object { (Get-Content "$root\win\$_").Split(' ')[0] }) -join ',' }

try {
    Reset-Test; Invoke-Swap Status
    Assert 'status changes nothing' ((Live) -eq 'tp,tp,tp' -and $state.Calls -eq '' -and $state.Output -match 'RtkBtfilter.sys\s+TP-Link')
    Invoke-Swap Apply
    Assert 'apply replaces driver and firmware, keeps the device list' ((Live) -eq 'ug,ug,tp' -and -not $state.Error)
    Assert 'apply restarts the device' ($state.Calls -eq 'off on ')
    Assert 'no replug needed when the firmware runs' ($state.Output -notmatch 'Unplug')
    Invoke-Swap Apply
    Assert 'apply twice' ((Live) -eq 'ug,ug,tp' -and -not $state.Error)
    Invoke-Swap Restore
    Assert 'restore' ((Live) -eq 'tp,tp,tp' -and -not $state.Error)
    Assert 'no leftover files' (-not (Get-ChildItem "$root\win" -Recurse -Filter '*.mcf-old'))

    Reset-Test; Set-Content "$root\win\PidVid_List" 'ug PidVid_List.dat'; Invoke-Swap Apply
    Assert 'a wrong device list is corrected' ((Live) -eq 'ug,ug,tp')
    Reset-Test; $state.Firmware = '01A2/654C'; Invoke-Swap Apply
    Assert 'asks to unplug when the old firmware still runs' ((Live) -eq 'ug,ug,tp' -and $state.Output -match 'Unplug')
    Reset-Test; $state.Veto = $true; Invoke-Swap Apply
    Assert 'device in use: files placed, asks to unplug' ((Live) -eq 'ug,ug,tp' -and $state.Calls -eq '' -and $state.Output -match 'Unplug')
    Reset-Test; $state.Firmware = '000B/8851'; Invoke-Swap Apply
    Assert 'no firmware: goes back to TP-Link' ((Live) -eq 'tp,tp,tp' -and $state.Error -match 'put back')
    Reset-Test; $state.Status = 'Error'; Invoke-Swap Apply
    Assert 'device error: goes back to TP-Link' ((Live) -eq 'tp,tp,tp' -and $state.Error -match 'put back')

    Reset-Test; Remove-Item "$root\store\rtkfilter.inf_ug" -Recurse -Force -Confirm:$false
    New-Item -ItemType Directory "$root\store\rtkfilter.inf_ug" | Out-Null; foreach ($n in $files.Keys) { Set-Content "$root\store\rtkfilter.inf_ug\$n" "ug $n" }
    Invoke-Swap Apply
    Assert 'incomplete UGREEN driver is refused' ((Live) -eq 'tp,tp,tp' -and $state.Calls -eq '' -and $state.Error -match 'driver store')
    Reset-Test; $state.OtherUgreen = $true; Invoke-Swap Apply; $state.OtherUgreen = $false
    Assert 'an untested UGREEN version is refused' ((Live) -eq 'tp,tp,tp' -and $state.Calls -eq '' -and $state.Error -match 'driver store')
    Reset-Test; $state.Signature = 'NotSigned'; Invoke-Swap Apply
    Assert 'an unsigned driver is refused' ((Live) -eq 'tp,tp,tp' -and $state.Calls -eq '' -and $state.Error -match 'signature')
    Reset-Test; $state.Inf = 'oem2.inf'; Invoke-Swap Apply
    Assert 'refused while Windows uses another driver' ((Live) -eq 'tp,tp,tp' -and $state.Calls -eq '' -and $state.Error -match 'not using the TP-Link driver')
    Reset-Test; $state.Device = $false; Invoke-Swap Apply
    Assert 'refused without the dongle' ((Live) -eq 'tp,tp,tp' -and $state.Error -match 'not found')
} finally { if (Test-Path $root) { Remove-Item -LiteralPath $root -Recurse -Force -Confirm:$false } }
if ($failed) { throw "$failed check(s) failed" }
