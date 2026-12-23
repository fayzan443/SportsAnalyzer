# Start API for local debugging (reload). For always-on production use:
#   .\install-api-service.ps1
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$env:PATH = "$env:LocalAppData\Programs\Python\Python312;$env:LocalAppData\Programs\Python\Python312\Scripts;" + $env:PATH
$PublicHost = "149.102.159.253"

function Load-EnvFile([string]$Path) {
    if (Test-Path $Path) {
        Get-Content $Path | ForEach-Object {
            if ($_ -match '^\s*([^#=]+)=(.*)$') {
                Set-Item -Path ("Env:" + $matches[1].Trim()) -Value $matches[2].Trim()
            }
        }
    }
}
Load-EnvFile (Join-Path $Root ".env")

$bundledFfmpeg = Join-Path $Root "backend\tools\ffmpeg\bin"
if (Test-Path (Join-Path $bundledFfmpeg "ffmpeg.exe")) {
    $env:PATH = "$bundledFfmpeg;" + $env:PATH
}

$env:API_PUBLIC_URL = "http://${PublicHost}/sportsanalyzer/api"
$env:USE_SQLITE = "true"
$env:CELERY_TASK_ALWAYS_EAGER = "true"
$env:USE_LOCAL_STORAGE = "true"

Write-Host "Starting API on 0.0.0.0:8000 ..." -ForegroundColor Cyan
Write-Host "  Public API URL: http://${PublicHost}/sportsanalyzer/api/v1" -ForegroundColor Green
Write-Host "  Docs: http://localhost:8000/docs" -ForegroundColor Gray
Write-Host ""
Write-Host "For always-on (no manual start): .\install-api-service.ps1" -ForegroundColor Yellow
Write-Host ""

Set-Location (Join-Path $Root "backend")
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
