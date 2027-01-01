# Builds dist\MultiControlFix.exe with the C# compiler that ships with Windows. No SDK needed.
$ErrorActionPreference = 'Stop'
$winmd = "$env:windir\System32\WinMetadata"
$fw = "$env:windir\Microsoft.NET\Framework64\v4.0.30319"
$dist = Join-Path $PSScriptRoot 'dist'
New-Item -ItemType Directory $dist -Force | Out-Null
$refs = "$winmd\Windows.Devices.winmd", "$winmd\Windows.Foundation.winmd", "$winmd\Windows.Storage.winmd",
        "$fw\System.Runtime.WindowsRuntime.dll", "$fw\System.Runtime.dll",
        "$fw\System.Runtime.InteropServices.WindowsRuntime.dll", "$fw\System.Core.dll" | ForEach-Object { "/r:$_" }
& "$fw\csc.exe" /nologo /target:winexe /platform:x64 "/out:$dist\MultiControlFix.exe" $refs "$PSScriptRoot\src\MultiControlFix.cs"
if ($LASTEXITCODE -ne 0) { throw "Build failed ($LASTEXITCODE)" }

# The installer carries the program and the scripts inside it.
$embed = @("/resource:$dist\MultiControlFix.exe,MultiControlFix.exe")
$embed += 'install.ps1', 'uninstall.ps1', 'hardware-id.ps1', 'LICENSE' | ForEach-Object { "/resource:$PSScriptRoot\$_,$_" }
& "$fw\csc.exe" /nologo /codepage:65001 /target:winexe /platform:x64 "/out:$dist\MultiControlFix-Setup.exe" $embed "$PSScriptRoot\src\Setup.cs"
if ($LASTEXITCODE -ne 0) { throw "Installer build failed ($LASTEXITCODE)" }
Get-Item "$dist\*.exe"
