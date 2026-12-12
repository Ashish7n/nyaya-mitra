<#
.SYNOPSIS
    Launcher for running Nyaya Mitra on the standard Android Emulator.

.DESCRIPTION
    ============================================================================
    NYAYA MITRA ANDROID EMULATOR LAUNCHER: NETWORKING GUIDE
    ============================================================================

    1. WHY ANDROID EMULATORS USE 10.0.2.2:
       The standard Android Studio emulator runs inside a QEMU virtual machine.
       The emulator is assigned a private virtual subnet (typically 10.0.2.15).
       The virtual network router automatically maps:
         10.0.2.2 -> 127.0.0.1 (Host machine's localhost loopback)

       Therefore, when code running inside the emulator connects to:
         http://10.0.2.2:8000
       the virtual router translates this to port 8000 on your host development PC.

    2. WHY 10.0.2.2 DOES NOT WORK FOR PHYSICAL PHONES:
       Physical Android devices are on the actual physical Wi-Fi or USB network.
       They do NOT have the QEMU virtual router and cannot reach 10.0.2.2.
       Physical devices must use `.\run-phone.ps1` to detect your PC's Wi-Fi IP.

    3. FASTAPI BINDING REQUIREMENT:
       The backend can be running on either:
         python -m uvicorn main:app --reload (bound to 127.0.0.1)
       or:
         python -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload
       Both are accessible via 10.0.2.2 in the emulator.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $false, HelpMessage = "Backend port (default 8000)")]
    [int]$Port = 8000,

    [Parameter(Mandatory = $false, HelpMessage = "Specific emulator device ID (e.g. emulator-5554)")]
    [string]$DeviceId,

    [Parameter(Mandatory = $false, HelpMessage = "Optional Google Web OAuth Client ID override")]
    [string]$GoogleServerClientId
)

$emulatorUrl = "http://10.0.2.2:$Port"

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  Nyaya Mitra — Android Emulator Launcher" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  * Target Environment: Android Emulator" -ForegroundColor Gray
Write-Host "  * Injected Backend URL: $emulatorUrl" -ForegroundColor Cyan

$flutterArgs = @("run", "--dart-define=API_BASE_URL=$emulatorUrl")
if (-not [string]::IsNullOrWhiteSpace($GoogleServerClientId)) {
    $flutterArgs += "--dart-define=GOOGLE_SERVER_CLIENT_ID=$GoogleServerClientId"
}
if ($DeviceId) {
    $flutterArgs += @("-d", $DeviceId)
}

Write-Host "`n>>> Starting interactive Flutter session (Hot Reload 'r', Hot Restart 'R') <<<\n" -ForegroundColor Green
& flutter @flutterArgs

