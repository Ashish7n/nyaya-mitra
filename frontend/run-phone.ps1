
[CmdletBinding()]
param (
    [string]$IpOverride,
    [ValidateRange(1, 65535)]
    [int]$Port = 8000,
    [string]$DeviceId,
    [string]$GoogleServerClientId,
    [switch]$SkipBackendCheck,
    [switch]$Help
)

$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------------
# HELP
# ---------------------------------------------------------------------

if ($Help) {
    Write-Host "Nyaya Mitra Physical Android Launcher"
    Write-Host ""
    Write-Host "Usage:"
    Write-Host "  .\run-phone.ps1"
    Write-Host "  .\run-phone.ps1 -IpOverride 192.168.29.180"
    Write-Host "  .\run-phone.ps1 -Port 8080"
    Write-Host "  .\run-phone.ps1 -DeviceId <device-id>"
    Write-Host "  .\run-phone.ps1 -SkipBackendCheck"
    exit 0
}

Clear-Host
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "       Nyaya Mitra - Physical Android Launcher" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

# ---------------------------------------------------------------------
# STEP 1: CHECK FLUTTER
# ---------------------------------------------------------------------

Write-Host ""
Write-Host "[1/5] Checking Flutter and ADB..." -ForegroundColor Yellow

$flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue

if (-not $flutterCmd) {
    Write-Host "[ERROR] Flutter was not found in PATH." -ForegroundColor Red
    Write-Host "Check your Flutter SDK installation and PATH."
    exit 1
}

Write-Host "[OK] Flutter: $($flutterCmd.Source)" -ForegroundColor Green

# ---------------------------------------------------------------------
# STEP 2: FIND ADB
# ---------------------------------------------------------------------

$adbCmd = Get-Command adb -ErrorAction SilentlyContinue
$adbPath = $null

if ($adbCmd) {
    $adbPath = $adbCmd.Source
}
else {
    $candidateLocations = @()

    if ($env:LOCALAPPDATA) {
        $candidateLocations += Join-Path `
            $env:LOCALAPPDATA `
            "Android\Sdk\platform-tools\adb.exe"
    }

    if ($env:ANDROID_HOME) {
        $candidateLocations += Join-Path `
            $env:ANDROID_HOME `
            "platform-tools\adb.exe"
    }

    if ($env:ANDROID_SDK_ROOT) {
        $candidateLocations += Join-Path `
            $env:ANDROID_SDK_ROOT `
            "platform-tools\adb.exe"
    }

    foreach ($candidate in $candidateLocations) {
        if (Test-Path $candidate) {
            $adbPath = $candidate
            break
        }
    }
}

if ($adbPath) {
    $platformToolsDir = Split-Path -Parent $adbPath
    $env:PATH = $platformToolsDir + ";" + $env:PATH

    Write-Host "[OK] ADB: $adbPath" -ForegroundColor Green
}
else {
    Write-Host "[WARNING] ADB executable was not found." -ForegroundColor Yellow
    Write-Host "Flutter will attempt device discovery."
}

# ---------------------------------------------------------------------
# STEP 3: DETECT COMPUTER WI-FI IPV4
# ---------------------------------------------------------------------

Write-Host ""
Write-Host "[2/5] Detecting computer network address..." -ForegroundColor Yellow

$selectedIp = $null

if (-not [string]::IsNullOrWhiteSpace($IpOverride)) {
    $parsedIp = $null

    if (-not [System.Net.IPAddress]::TryParse($IpOverride, [ref]$parsedIp)) {
        Write-Host "[ERROR] Invalid IP address: $IpOverride" -ForegroundColor Red
        exit 1
    }

    if ($parsedIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
        Write-Host "[ERROR] Please provide an IPv4 address." -ForegroundColor Red
        exit 1
    }

    $selectedIp = $parsedIp.IPAddressToString
    Write-Host "[OK] Using specified IP: $selectedIp" -ForegroundColor Green
}
else {
    $allIps = @(
    Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object {
        $_.AddressState -eq "Preferred" -and
        $_.IPAddress -notlike "127.*" -and
        $_.IPAddress -notlike "169.254.*" -and
        $_.IPAddress -ne "0.0.0.0"
    }
    )

    if ($allIps.Count -eq 0) {
        Write-Host "[ERROR] No active IPv4 network address found." -ForegroundColor Red
        exit 1
    }

    # Prefer the interface used by the default network route.
    $defaultRoute = Get-NetRoute `
        -DestinationPrefix "0.0.0.0/0" `
        -ErrorAction SilentlyContinue |
        Sort-Object RouteMetric |
        Select-Object -First 1

    if ($defaultRoute) {
        $routeIp = $allIps |
            Where-Object {
                $_.InterfaceIndex -eq $defaultRoute.InterfaceIndex
            } |
            Select-Object -First 1

        if ($routeIp) {
            $selectedIp = $routeIp.IPAddress
        }
    }

    # If necessary, prefer a Wi-Fi adapter.
    if (-not $selectedIp) {
        $wifiIp = $allIps |
            Where-Object {
                $_.InterfaceAlias -match "Wi-Fi|Wireless|WLAN"
            } |
            Select-Object -First 1

        if ($wifiIp) {
            $selectedIp = $wifiIp.IPAddress
        }
    }

    # Use the only available address if there is just one.
    if (-not $selectedIp -and $allIps.Count -eq 1) {
        $selectedIp = $allIps[0].IPAddress
    }

    if (-not $selectedIp) {
        Write-Host "[ERROR] Could not determine the correct network interface." -ForegroundColor Red

        foreach ($entry in $allIps) {
            Write-Host "$($entry.InterfaceAlias): $($entry.IPAddress)"
        }

        Write-Host ""
        Write-Host "Run with an explicit IP:"
        Write-Host ".\run-phone.ps1 -IpOverride YOUR_PC_IP"
        exit 1
    }

    Write-Host "[OK] Detected computer IPv4: $selectedIp" -ForegroundColor Green
}

$backendUrl = "http://${selectedIp}:${Port}"

Write-Host "Backend URL: $backendUrl" -ForegroundColor Cyan

# ---------------------------------------------------------------------
# STEP 4: CHECK BACKEND
# ---------------------------------------------------------------------

Write-Host ""
Write-Host "[3/5] Checking FastAPI backend..." -ForegroundColor Yellow

if ($SkipBackendCheck) {
    Write-Host "[SKIPPED] Backend check disabled." -ForegroundColor Gray
}
else {
    $backendAvailable = Test-NetConnection `
        -ComputerName $selectedIp `
        -Port $Port `
        -InformationLevel Quiet `
        -WarningAction SilentlyContinue

    if ($backendAvailable) {
        Write-Host "[OK] Backend port $Port is accepting connections." -ForegroundColor Green
    }
    else {
        Write-Host "[WARNING] Cannot connect to $backendUrl" -ForegroundColor Red
        Write-Host ""
        Write-Host "Check that FastAPI is running with:"
        Write-Host "python -m uvicorn main:app --host 0.0.0.0 --port $Port --reload"
        Write-Host ""

        $choice = Read-Host "Continue launching Flutter anyway? (y/N)"

        if ($choice -notmatch "^[yY]") {
            Write-Host "Launch cancelled." -ForegroundColor Yellow
            exit 0
        }
    }
}

# ---------------------------------------------------------------------
# STEP 5: DETECT AND SELECT ANDROID DEVICE
# ---------------------------------------------------------------------

Write-Host ""
Write-Host "[4/5] Detecting Android device..." -ForegroundColor Yellow

$targetDevice = $DeviceId

if (-not $targetDevice -and $adbPath) {
    $adbOutput = & $adbPath devices -l

    if ($LASTEXITCODE -ne 0) {
        Write-Host "[WARNING] ADB device discovery failed." -ForegroundColor Yellow
    }
    else {
        $attachedDevices = @()

        foreach ($line in $adbOutput) {
            if ($line -match "^\s*(\S+)\s+device(?:\s|$)") {
                $attachedDevices += $Matches[1]
            }
        }

        if ($attachedDevices.Count -eq 1) {
            $targetDevice = $attachedDevices[0]
        }
        elseif ($attachedDevices.Count -gt 1) {
            Write-Host "Multiple Android devices found:" -ForegroundColor Yellow

            for ($i = 0; $i -lt $attachedDevices.Count; $i++) {
                Write-Host "[$($i + 1)] $($attachedDevices[$i])"
            }

            $selection = Read-Host "Select device number"

            if ($selection -match "^\d+$" -and
                [int]$selection -ge 1 -and
                [int]$selection -le $attachedDevices.Count) {

                $targetDevice = $attachedDevices[[int]$selection - 1]
            }
            else {
                Write-Host "[ERROR] Invalid device selection." -ForegroundColor Red
                exit 1
            }
        }
    }
}

if ($targetDevice) {
    Write-Host "[OK] Selected device: $targetDevice" -ForegroundColor Green
}
else {
    Write-Host "[INFO] Flutter will discover the connected device." -ForegroundColor Yellow
    flutter devices
}

# ---------------------------------------------------------------------
# STEP 6: LAUNCH FLUTTER
# ---------------------------------------------------------------------

Write-Host ""
Write-Host "[5/5] Starting Nyaya Mitra..." -ForegroundColor Yellow

Write-Host "Backend: $backendUrl" -ForegroundColor Cyan

$flutterArgs = @(
    "run",
    "--dart-define=API_BASE_URL=$backendUrl"
)

if (-not [string]::IsNullOrWhiteSpace($GoogleServerClientId)) {
    $flutterArgs += "--dart-define=GOOGLE_SERVER_CLIENT_ID=$GoogleServerClientId"
}

if ($targetDevice) {
    $flutterArgs += @("-d", $targetDevice)
}

Write-Host ""
Write-Host "Hot Reload: r" -ForegroundColor Green
Write-Host "Hot Restart: R" -ForegroundColor Green
Write-Host "Quit: q" -ForegroundColor Green
Write-Host ""

& flutter @flutterArgs

exit $LASTEXITCODE
