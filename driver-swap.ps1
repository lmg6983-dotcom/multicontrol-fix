# Runs the Bluetooth part of the TP-Link Archer TX10UB Nano (USB VID_3625 PID_010B, RTL8851B) with the driver and firmware
# of the UGREEN CM845, which has the same chip. Only two files under the TP-Link driver installation are replaced.
#
#   -Action Status    show which files and which firmware are in use (default, changes nothing)
#   -Action Apply     use the UGREEN driver and firmware files
#   -Action Restore   go back to the TP-Link files
#
# Run Apply and Restore in an administrator terminal. Both drivers must be in the Windows driver store: this script does not
# contain or download them. The UGREEN driver has to stay there, because its catalog holds the signature of the replaced file.
param(
    [ValidateSet('Status', 'Apply', 'Restore')][string]$Action = 'Status',
    [hashtable]$Mock    # used by tests/driver-swap.ps1 only
)
$ErrorActionPreference = 'Stop'
$store = Join-Path $env:windir 'System32\DriverStore\FileRepository'
$windows = $env:windir
# SHA-256 of the tested UGREEN files, Bluetooth driver 2.1071.2412.2702 (02/19/2025).
$ugreenHash = @{
    'RtkBtfilter.sys'              = 'F54600A9A70F4D199A84DDE752BB7ED65979D3131405C59686107F64D4414A26'
    'rtl8851b_bt_fw_rom_patch.dat' = '123C64D1B3640CA7AAFF3A29AA8632031A0DAC9B76B3D8FDF87E6F84989D5B6A'
}
if ($Mock) { $store = $Mock.Store; $windows = $Mock.Windows; $ugreenHash = $Mock.Hash }
$live = [ordered]@{
    'RtkBtfilter.sys'              = Join-Path $windows 'System32\drivers\RtkBtfilter.sys'
    'rtl8851b_bt_fw_rom_patch.dat' = Join-Path $windows 'rtl8851b_mp_chip_bt40_fw_asic_rom_patch_new'
    # The list of devices that get a firmware. UGREEN's does not contain 3625/010B, so TP-Link's is always used.
    'PidVid_List.dat'              = Join-Path $windows 'PidVid_List'
}

function Get-Hash($path) { if (Test-Path -LiteralPath $path) { (Get-FileHash -LiteralPath $path).Hash } }

# Reads HCI revision and LMP subversion of the running firmware from the Bluetooth driver (IOCTL_BTH_GET_LOCAL_INFO).
function Get-Firmware {
    if ($Mock) { return & $Mock.Firmware }
    if (-not ('McfFirmware' -as [type])) {
        Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class McfFirmware {
  [StructLayout(LayoutKind.Sequential)] struct Params { public int Size; }
  [DllImport("bthprops.cpl")] static extern IntPtr BluetoothFindFirstRadio(ref Params p, out IntPtr radio);
  [DllImport("bthprops.cpl")] static extern bool BluetoothFindRadioClose(IntPtr find);
  [DllImport("kernel32.dll")] static extern bool DeviceIoControl(IntPtr h, uint code, byte[] i, int il, byte[] o, int ol, out int n, IntPtr ov);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
  public static string Read() {
    var p = new Params(); p.Size = 4; IntPtr radio; IntPtr find = BluetoothFindFirstRadio(ref p, out radio);
    if (find == IntPtr.Zero) return "";
    // The handles must be closed: Windows does not disable a device that is in use.
    try {
      var o = new byte[400]; int n;
      if (!DeviceIoControl(radio, 0x410000, null, 0, o, o.Length, out n, IntPtr.Zero) || n < 20) return "";
      return BitConverter.ToUInt16(o, n - 16).ToString("X4") + "/" + BitConverter.ToUInt16(o, n - 3).ToString("X4");
    } finally { CloseHandle(radio); BluetoothFindRadioClose(find); }
  }
}
'@
    }
    [McfFirmware]::Read()
}

function Format-Firmware($code) {
    switch ($code) {
        '01E7/2405' { "UGREEN ($code)" }
        '01A2/654C' { "TP-Link ($code)" }
        '000B/8851' { "none loaded ($code), Bluetooth does not work" }
        '' { 'unknown, no Bluetooth radio' }
        default { "other ($code)" }
    }
}

$device = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -like 'USB\VID_3625&PID_010B&MI_00\*' } | Select-Object -First 1
if (-not $device) { throw 'TP-Link Archer TX10UB Nano (VID_3625 PID_010B) was not found on this PC.' }
$id = $device.InstanceId

# The driver store folder of the TP-Link driver is the one with the same INF as the driver Windows uses for the dongle now.
$infName = (Get-PnpDeviceProperty -InstanceId $id -KeyName 'DEVPKEY_Device_DriverInfPath').Data
$infHash = Get-Hash (Join-Path $windows "INF\$infName")
$tplink = $null; $ugreen = $null
foreach ($f in Get-ChildItem -LiteralPath $store -Directory | Where-Object { $_.Name -like 'rtkfilter.inf_*' }) {
    $inf = Get-ChildItem -LiteralPath $f.FullName -Filter '*.inf' | Select-Object -First 1
    $missing = @($live.Keys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $f.FullName $_)) })
    if (-not $inf -or $missing) { continue }
    if (-not @($ugreenHash.Keys | Where-Object { (Get-Hash (Join-Path $f.FullName $_)) -ne $ugreenHash[$_] })) { $ugreen = $f.FullName }
    elseif ((Get-Hash $inf.FullName) -eq $infHash -and (Select-String -LiteralPath $inf.FullName -SimpleMatch 'VID_3625&PID_010B&MI_00' -Quiet)) { $tplink = $f.FullName }
}

function Show-Status {
    foreach ($n in $live.Keys) {
        $h = Get-Hash $live[$n]
        $what = if (-not $h) { 'missing' }
            elseif ($ugreen -and $h -eq (Get-Hash (Join-Path $ugreen $n))) { 'UGREEN' }
            elseif ($tplink -and $h -eq (Get-Hash (Join-Path $tplink $n))) { 'TP-Link' } else { 'other' }
        Write-Host ('{0,-30} {1}' -f $n, $what)
    }
    Write-Host ('{0,-30} {1}' -f 'Running firmware', (Format-Firmware (Get-Firmware)))
    Write-Host ('{0,-30} {1}' -f 'UGREEN driver in driver store', [bool]$ugreen)
}

# A file in use cannot be overwritten, but it can be renamed.
function Set-LiveFile($from, $to) {
    if ((Get-Hash $from) -eq (Get-Hash $to)) { return }
    $old = "$to.mcf-old"
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $to) { Move-Item -LiteralPath $to -Destination $old -Force }
    try { Copy-Item -LiteralPath $from -Destination $to -Force }
    catch { if (Test-Path -LiteralPath $old) { Move-Item -LiteralPath $old -Destination $to -Force }; throw }
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue }
}

# Returns $true if the device was restarted with the new files, $false if the files are in place but it kept running.
function Switch-File($source) {
    $off = $false
    try { Disable-PnpDevice -InstanceId $id -Confirm:$false; $off = $true }
    catch { Write-Host "Windows did not stop the device: $($_.Exception.Message)" }
    try {
        for ($i = 0; $off -and $i -lt 10 -and (Get-CimInstance Win32_SystemDriver -Filter "Name='RtkBtFilter'").State -ne 'Stopped'; $i++) { Start-Sleep 1 }
        foreach ($n in $live.Keys) { Set-LiveFile (Join-Path $(if ($n -eq 'PidVid_List.dat') { $tplink } else { $source }) $n) $live[$n] }
    } finally {
        if ($off) { Enable-PnpDevice -InstanceId $id -Confirm:$false; Start-Sleep 8 }
    }
    $off
}

if ($Action -eq 'Status') { Show-Status; return }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin -and -not $Mock) { throw 'Run this in an administrator terminal. Nothing was changed.' }
if (-not $tplink) { throw "The dongle is not using the TP-Link driver now ($infName), or its files were not found. Restart the PC and try again. Nothing was changed." }
if ($Action -eq 'Apply') {
    if (-not $ugreen) { throw 'The tested UGREEN driver (2.1071.2412.2702) is not in the Windows driver store. See README. Nothing was changed.' }
    if ((Get-AuthenticodeSignature -LiteralPath (Join-Path $ugreen 'RtkBtfilter.sys')).Status -ne 'Valid') { throw 'The signature of the UGREEN driver is not valid. Nothing was changed.' }
}

try { $restarted = Switch-File $(if ($Action -eq 'Apply') { $ugreen } else { $tplink }) }
catch {
    if ($Action -eq 'Apply') { Write-Host 'Failed. Going back to the TP-Link files.'; $null = Switch-File $tplink }
    throw
}
$failed = $false
if ($restarted -and $Action -eq 'Apply' -and ((Get-PnpDevice -InstanceId $id).Status -ne 'OK' -or (Get-Firmware) -in '', '000B/8851')) {
    Write-Host 'Bluetooth did not start. Going back to the TP-Link files.'
    $null = Switch-File $tplink
    $failed = $true
}
Show-Status
if ($failed) { throw 'The UGREEN files did not work on this PC, so the TP-Link files were put back. If Bluetooth is off, unplug the dongle for 10 seconds.' }
# The dongle keeps its firmware while it has USB power.
$wanted = if ($Action -eq 'Apply') { '01E7/2405' } else { '01A2/654C' }
if (-not $restarted -or (Get-Firmware) -ne $wanted) { Write-Host 'The files are in place. Unplug the dongle, wait 10 seconds, and plug it into the same port to load the firmware.' }
