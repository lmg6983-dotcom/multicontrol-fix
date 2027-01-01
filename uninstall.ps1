# Removes the scheduled tasks, the watcher and the files that install.ps1 and the program created.
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'MultiControlFix'),
    [string]$TaskName = 'MultiControlFix'
)
$exe = Join-Path $InstallDir 'MultiControlFix.exe'
foreach ($t in "$TaskName Watch", "$TaskName Auto") {
    if (Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue) { Unregister-ScheduledTask -TaskName $t -Confirm:$false }
}
Get-Process MultiControlFix -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Stop-Process -Force -Confirm:$false
Start-Sleep -Milliseconds 500
# Stopping the watcher in the middle of a reset would leave Bluetooth and Wi-Fi off.
if ((Test-Path "$InstallDir\reset-pending.txt") -and (Test-Path $exe)) { Start-Process $exe -ArgumentList 'finish' -Wait }
foreach ($f in 'MultiControlFix.exe', 'log.txt', 'log.txt.old', 'reset-pending.txt') {
    $p = Join-Path $InstallDir $f
    if (Test-Path $p) { Remove-Item $p -Force -Confirm:$false }
}
# The folder goes only if nothing else is in it.
if ((Test-Path $InstallDir) -and -not (Get-ChildItem $InstallDir -Force)) { Remove-Item $InstallDir -Confirm:$false }
Write-Host 'Uninstalled.'
