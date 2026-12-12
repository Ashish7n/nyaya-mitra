<#
.SYNOPSIS
    Launcher for running Nyaya Mitra in Web browser (Chrome/Edge) or Windows Desktop.

.DESCRIPTION
    ============================================================================
    NYAYA MITRA WEB & DESKTOP LAUNCHER: NETWORKING GUIDE
    ============================================================================

    1. WHY WEB AND DESKTOP USE 127.0.0.1:
       When running in Chrome, Edge, or as a native Windows desktop executable,
       the client is running directly on the development machine.
       Therefore, 'localhost' or '127.0.0.1' points directly to the machine's
       own loopback interface where FastAPI is listening.

    2. FASTAPI CORS REQUIREMENT FOR WEB:
       FastAPI must include CORSMiddleware with `allow_origins=["*"]` (which is
       already configured in backend/main.py) to allow cross-origin requests
       from Flutter Web running at http://localhost:$WebPort.

    3. FIXED PORT FOR GOOGLE SIGN-IN ON WEB:
       Google Identity Services checks Authorized JavaScript origins in Google
       Cloud Console (e.g. http://localhost:7357 and http://localhost). Using a
       fixed Web port avoids random ephemeral ports breaking Google OAuth.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $false, HelpMessage = "Target platform: chrome, edge, or windows")]
    [ValidateSet("chrome", "edge", "windows")]
    [string]$Platform = "chrome",

    [Parameter(Mandatory = $false, HelpMessage = "Backend port (default 8000)")]
    [int]$Port = 8000,

    [Parameter(Mandatory = $false, HelpMessage = "Fixed Flutter Web port (default 7357)")]
    [int]$WebPort = 7357,

    [Parameter(Mandatory = $false, HelpMessage = "Optional Google Web OAuth Client ID override")]
    [string]$GoogleServerClientId
)

$localUrl = "http://127.0.0.1:$Port"

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  Nyaya Mitra — Web & Desktop Launcher ($Platform)" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  * Target Platform: $Platform" -ForegroundColor Gray
Write-Host "  * Injected Backend URL: $localUrl" -ForegroundColor Cyan

$flutterArgs = @("run", "-d", $Platform, "--dart-define=API_BASE_URL=$localUrl")
if ($Platform -in @("chrome", "edge")) {
    $flutterArgs += @("--web-hostname", "localhost", "--web-port", "$WebPort")
    Write-Host "  * Web Origin: http://localhost:$WebPort" -ForegroundColor Cyan
}
if (-not [string]::IsNullOrWhiteSpace($GoogleServerClientId)) {
    $flutterArgs += "--dart-define=GOOGLE_SERVER_CLIENT_ID=$GoogleServerClientId"
}

Write-Host "`n>>> Starting interactive Flutter session (Hot Reload 'r', Hot Restart 'R') <<<\n" -ForegroundColor Green
& flutter @flutterArgs

