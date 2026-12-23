# Always-on EkkoU API runner (no --reload). Restarts automatically if the process exits.
# Prefer installing via: .\install-api-service.ps1
$ErrorActionPreference = "Continue"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$PublicHost = "149.102.159.253"
$Port = 8000
$LogDir = Join-Path $Root "logs"
$LogFile = Join-Path $LogDir "api-service.log"

New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function Write-Log([string]$Message) {
    $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    Add-Content -Path $LogFile -Value $line
    Write-Host $line
}

function Load-EnvFile([string]$Path) {
    if (-not (Test-Path $Path)) { return }
    Get-Content $Path | ForEach-Object {
        if ($_ -match '^\s*([^#=]+)=(.*)$') {
            Set-Item -Path ("Env:" + $matches[1].Trim()) -Value $matches[2].Trim()
        }
    }
}

Load-EnvFile (Join-Path $Root ".env")

$env:PATH = "$env:LocalAppData\Programs\Python\Python312;$env:LocalAppData\Programs\Python\Python312\Scripts;" + $env:PATH
$bundledFfmpeg = Join-Path $Root "backend\tools\ffmpeg\bin"
if (Test-Path (Join-Path $bundledFfmpeg "ffmpeg.exe")) {
    $env:PATH = "$bundledFfmpeg;" + $env:PATH
}

$env:API_PUBLIC_URL = "http://${PublicHost}/sportsanalyzer/api"
$env:ADMIN_URL = "http://${PublicHost}/sportsanalyzer/admin"
if (-not $env:USE_SQLITE) { $env:USE_SQLITE = "true" }
if (-not $env:CELERY_TASK_ALWAYS_EAGER) { $env:CELERY_TASK_ALWAYS_EAGER = "true" }
if (-not $env:USE_LOCAL_STORAGE) { $env:USE_LOCAL_STORAGE = "true" }
if (-not $env:APP_ENV) { $env:APP_ENV = "production" }
if (-not $env:DEBUG) { $env:DEBUG = "false" }

$Backend = Join-Path $Root "backend"
Set-Location $Backend

Write-Log "EkkoU API service starting on 0.0.0.0:${Port} (public $PublicHost)"
Write-Log "Health: http://${PublicHost}/sportsanalyzer/api/health"

while ($true) {
    try {
        Write-Log "Launching uvicorn..."
        & python -m uvicorn app.main:app --host 0.0.0.0 --port $Port --workers 1
        $code = $LASTEXITCODE
        Write-Log "uvicorn exited with code $code — restarting in 3s"
    } catch {
        Write-Log "uvicorn crashed: $($_.Exception.Message) — restarting in 3s"
    }
    Start-Sleep -Seconds 3
}
