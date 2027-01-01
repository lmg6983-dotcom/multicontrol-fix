# Installs MultiControlFix for the current user: copies the program and registers two scheduled tasks.
#   <TaskName> Watch  starts the watcher at logon
#   <TaskName> Auto   makes sure the watcher runs when Windows logs a dongle timeout (BTHUSB event 3)
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'MultiControlFix'),
    [string]$TaskName = 'MultiControlFix',
    [switch]$NoStart
)
$ErrorActionPreference = 'Stop'
$source = @("$PSScriptRoot\dist\MultiControlFix.exe", "$PSScriptRoot\MultiControlFix.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $source) { throw 'MultiControlFix.exe not found. Run build.ps1 first or use the installer from the releases page.' }

$exe = Join-Path $InstallDir 'MultiControlFix.exe'
# An earlier installation may run from another folder, and only one watcher can run at a time.
if (Get-ScheduledTask -TaskName "$TaskName Watch" -ErrorAction SilentlyContinue) { Stop-ScheduledTask -TaskName "$TaskName Watch" }
Get-Process MultiControlFix -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Stop-Process -Force -Confirm:$false
New-Item -ItemType Directory $InstallDir -Force | Out-Null
Start-Sleep -Milliseconds 500
if ($source -ne $exe) { Copy-Item $source $exe -Force }
Unblock-File $exe

$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$command = [Security.SecurityElement]::Escape($exe)
function New-TaskXml($trigger, $arguments, $limit) {
@"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>Recovers Samsung Multi Control when the Bluetooth dongle hangs.</Description></RegistrationInfo>
  <Triggers>$trigger</Triggers>
  <Principals><Principal id="Author"><UserId>$sid</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>
  <Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy><DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries><RestartOnFailure><Interval>PT1M</Interval><Count>3</Count></RestartOnFailure><ExecutionTimeLimit>$limit</ExecutionTimeLimit></Settings>
  <Actions Context="Author"><Exec><Command>$command</Command><Arguments>$arguments</Arguments></Exec></Actions>
</Task>
"@
}
$logon = "<LogonTrigger><UserId>$sid</UserId></LogonTrigger>"
$timeout = '<EventTrigger><Subscription>&lt;QueryList&gt;&lt;Query Id="0" Path="System"&gt;&lt;Select Path="System"&gt;*[System[Provider[@Name=''BTHUSB''] and EventID=3]]&lt;/Select&gt;&lt;/Query&gt;&lt;/QueryList&gt;</Subscription><Delay>PT5S</Delay></EventTrigger>'
Register-ScheduledTask -TaskName "$TaskName Watch" -Xml (New-TaskXml $logon 'watch' 'PT0S') -Force | Out-Null
Register-ScheduledTask -TaskName "$TaskName Auto" -Xml (New-TaskXml $timeout 'auto' 'PT2M') -Force | Out-Null
if (-not $NoStart) { Start-ScheduledTask -TaskName "$TaskName Watch" }
Write-Host "Installed to $InstallDir"
Write-Host "Scheduled tasks: '$TaskName Watch', '$TaskName Auto'"
