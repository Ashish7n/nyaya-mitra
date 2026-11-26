<#
.SYNOPSIS
    Launcher for running LexIndia-AI in Web browser (Chrome/Edge) or Windows Desktop.

.DESCRIPTION
    ============================================================================
    LEXINDIA-AI WEB & DESKTOP LAUNCHER: NETWORKING GUIDE
    ============================================================================

    1. WHY WEB AND DESKTOP USE 127.0.0.1:
       When running in Chrome, Edge, or as a native Windows desktop executable,
       the client is running directly on the development machine.
       Therefore, 'localhost' or '127.0.0.1' points directly to the machine's
       own loopback interface where FastAPI is listening.

    2. FASTAPI CORS REQUIREMENT FOR WEB:
       FastAPI must include CORSMiddleware with `allow_origins=["*"]` (which is
       already configured in backend/main.py) to allow cross-origin requests
       from Flutter Web running on random dev server ports (e.g., http://localhost:54321).
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $false, HelpMessage = "Target platform: chrome, edge, or windows")]
    [ValidateSet("chrome", "edge", "windows")]
    [string]$Platform = "chrome",

    [Parameter(Mandatory = $false, HelpMessage = "Backend port (default 8000)")]
    [int]$Port = 8000
)

$localUrl = "http://127.0.0.1:$Port"

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  LexIndia-AI — Web & Desktop Launcher ($Platform)" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  * Target Platform: $Platform" -ForegroundColor Gray
Write-Host "  * Injected Backend URL: $localUrl" -ForegroundColor Cyan

$flutterArgs = @("run", "-d", $Platform, "--dart-define=API_BASE_URL=$localUrl")

Write-Host "`n>>> Starting interactive Flutter session (Hot Reload 'r', Hot Restart 'R') <<<\n" -ForegroundColor Green
& flutter @flutterArgs

