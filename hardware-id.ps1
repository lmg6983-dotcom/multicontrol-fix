# Lets Galaxy Connect recognise the TP-Link Archer TX10UB Nano (USB VID_3625 PID_010B) as the Realtek RTL8851B it contains.
# It adds USB\VID_0BDA&PID_B851... in front of the HardwareID list of the three device entries. The original IDs stay in the list.
#
#   -Action Status    show the current state (default, changes nothing)
#   -Action Apply     add the IDs, and add them again at startup or when the dongle starts if Windows resets them
#   -Action Restore   remove the added IDs and the scheduled task
#
# Apply and Restore ask for administrator rights. Windows normally lets only SYSTEM write these values, so a scheduled
# task does the writing. Its script is kept in Program Files, where programs without administrator rights cannot change it.
param(
    [ValidateSet('Status', 'Apply', 'Restore')][string]$Action = 'Status',
    [switch]$Worker,
    [string]$Root = 'HKLM:\SYSTEM\CurrentControlSet\Enum\USB'
)
$ErrorActionPreference = 'Stop'
$task = 'MultiControlFix HardwareId'
$dir = Join-Path $env:ProgramFiles 'MultiControlFix'
$log = Join-Path $dir 'hardware-id.log'

function Get-DongleEntry {
    foreach ($suffix in '', '&MI_00', '&MI_02') {
        $key = Join-Path $Root "VID_3625&PID_010B$suffix"
        if (-not (Test-Path -LiteralPath $key)) { continue }
        foreach ($i in Get-ChildItem -LiteralPath $key) {
            $ids = @($i.GetValue('HardwareID'))
            $added = "USB\VID_0BDA&PID_B851$suffix"
            [pscustomobject]@{ Name = "VID_3625&PID_010B$suffix"; Path = $i.PSPath; Ids = $ids; Added = $added; Applied = $ids -contains $added }
        }
    }
}

function Set-DongleId([bool]$Apply) {
    foreach ($e in Get-DongleEntry) {
        if ($e.Applied -eq $Apply) { continue }
        # Never touch an entry that does not hold the expected original ID.
        if ($e.Ids -notcontains "USB\$($e.Name)") { "skipped $($e.Name): unexpected IDs"; continue }
        $new = @($e.Ids | Where-Object { $_ -ne $e.Added })
        if ($Apply) { $new = @($e.Added) + $new }
        Set-ItemProperty -LiteralPath $e.Path -Name HardwareID -Value ([string[]]$new) -Type MultiString
        "$(if ($Apply) { 'applied' } else { 'restored' }) $($e.Name)"
    }
}

if ($Worker) {
    try { $out = @(Set-DongleId ($Action -eq 'Apply')) } catch { $out = @("ERROR $($_.Exception.Message)") }
    if ($Root -like 'HKLM:*') { $out | ForEach-Object { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $_" } | Out-File $log -Append -Encoding utf8 } else { $out }
    return
}

# Without administrator rights Windows hides a SYSTEM task, but it answers "access denied" (0x80070005) instead of "not found".
function Test-KeepTask {
    $service = New-Object -ComObject Schedule.Service
    $service.Connect()
    try { $null = $service.GetFolder('\').GetTask($task); return $true } catch {
        $e = $_.Exception
        while ($e.InnerException) { $e = $e.InnerException }
        return $e.HResult -eq -2147024891
    }
}

function Show-Status {
    $entries = @(Get-DongleEntry)
    if (-not $entries) { Write-Host 'TP-Link Archer TX10UB Nano (VID_3625 PID_010B) was not found on this PC.'; return }
    foreach ($e in $entries) { Write-Host ('{0,-24} {1}' -f $e.Name, $(if ($e.Applied) { 'applied' } else { 'not applied' })) }
    Write-Host ('Kept applied by task:    {0}' -f (Test-KeepTask))
}

if ($Action -eq 'Status') { Show-Status; return }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$ps = Join-Path $env:windir 'System32\WindowsPowerShell\v1.0\powershell.exe'
if (-not $admin) {
    $p = Start-Process $ps -Verb RunAs -WindowStyle Hidden -PassThru -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Action $Action"
    Show-Status
    if ($p.ExitCode -ne 0) { throw "$Action failed (exit code $($p.ExitCode))" }
    return
}

if (-not @(Get-DongleEntry)) { throw 'The dongle was not found on this PC.' }
New-Item -ItemType Directory $dir -Force | Out-Null
$copy = Join-Path $dir 'hardware-id.ps1'
if ($PSCommandPath -ne $copy) { Copy-Item $PSCommandPath $copy -Force }

function Register-Worker([string]$Name, [string]$WorkerAction, [string]$Triggers) {
    $arguments = [Security.SecurityElement]::Escape("-NoProfile -ExecutionPolicy Bypass -File `"$copy`" -Worker -Action $WorkerAction")
    $xml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>Keeps the Realtek hardware ID of the TP-Link dongle registered for Galaxy Connect.</Description></RegistrationInfo>
  <Triggers>$Triggers</Triggers>
  <Principals><Principal id="Author"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal></Principals>
  <Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><ExecutionTimeLimit>PT2M</ExecutionTimeLimit></Settings>
  <Actions Context="Author"><Exec><Command>$ps</Command><Arguments>$arguments</Arguments></Exec></Actions>
</Task>
"@
    Register-ScheduledTask -TaskName $Name -Xml $xml -Force | Out-Null
}

function Invoke-Worker([string]$Name, [bool]$Wanted) {
    Start-ScheduledTask -TaskName $Name
    for ($i = 0; $i -lt 40; $i++) {
        Start-Sleep -Milliseconds 500
        if ((Get-ScheduledTask -TaskName $Name).State -ne 'Running' -and -not @(Get-DongleEntry | Where-Object { $_.Applied -ne $Wanted })) { return }
    }
    throw "The hardware IDs were not changed. See $log"
}

if ($Action -eq 'Apply') {
    $backup = Join-Path $dir 'hardware-id-backup.json'
    if (-not (Test-Path $backup)) { ConvertTo-Json @(Get-DongleEntry | Select-Object Name, Path, Ids) -Depth 4 | Out-File $backup -Encoding utf8 }
    # BTHUSB event 18 is logged each time the Bluetooth part of the dongle starts.
    Register-Worker $task 'Apply' '<BootTrigger/><EventTrigger><Subscription>&lt;QueryList&gt;&lt;Query Id="0" Path="System"&gt;&lt;Select Path="System"&gt;*[System[Provider[@Name=''BTHUSB''] and EventID=18]]&lt;/Select&gt;&lt;/Query&gt;&lt;/QueryList&gt;</Subscription></EventTrigger>'
    Invoke-Worker $task $true
} else {
    if (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue) { Unregister-ScheduledTask -TaskName $task -Confirm:$false }
    Register-Worker "$task Restore" 'Restore' ''
    try { Invoke-Worker "$task Restore" $false } finally { Unregister-ScheduledTask -TaskName "$task Restore" -Confirm:$false }
    foreach ($f in 'hardware-id.ps1', 'hardware-id.log', 'hardware-id-backup.json') {
        $p = Join-Path $dir $f
        if (Test-Path $p) { Remove-Item $p -Force -Confirm:$false }
    }
    if (-not (Get-ChildItem $dir -Force)) { Remove-Item $dir -Confirm:$false }
}
Show-Status
