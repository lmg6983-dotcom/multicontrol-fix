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
foreach ($f in 'MultiControlFix.exe', 'log.txt', 'log.txt.old') {
    $p = Join-Path $InstallDir $f
    if (Test-Path $p) { Remove-Item $p -Force -Confirm:$false }
}
# The folder goes only if nothing else is in it.
if ((Test-Path $InstallDir) -and -not (Get-ChildItem $InstallDir -Force)) { Remove-Item $InstallDir -Confirm:$false }
Write-Host 'Uninstalled.'
