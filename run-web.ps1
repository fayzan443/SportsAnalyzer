# EkkoU — start API + Flutter web app in Chrome
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Mobile = Join-Path $Root "mobile"
$env:PATH = "C:\src\flutter\bin;C:\Program Files\nodejs;" + $env:PATH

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

Write-Host "Starting EkkoU API..." -ForegroundColor Cyan
Start-Process powershell -ArgumentList @(
    "-NoExit", "-Command",
    "cd '$Root\backend'; Get-Content '$Root\.env' | ForEach-Object { if (`$_ -match '^\s*([^#=]+)=(.*)$') { Set-Item -Path ('Env:' + `$matches[1].Trim()) -Value `$matches[2].Trim() } }; if (Test-Path '$bundledFfmpeg\ffmpeg.exe') { `$env:PATH='$bundledFfmpeg;' + `$env:PATH }; `$env:USE_SQLITE='true'; `$env:CELERY_TASK_ALWAYS_EAGER='true'; `$env:USE_LOCAL_STORAGE='true'; `$env:API_PUBLIC_URL='http://127.0.0.1:8000'; python -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --reload"
) -WindowStyle Normal

Write-Host "Waiting for API..." -ForegroundColor Gray
$ready = $false
for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Seconds 1
    try {
        $h = Invoke-RestMethod "http://127.0.0.1:8000/health" -TimeoutSec 2
        if ($h.status -eq "healthy") { $ready = $true; break }
    } catch {}
}
if (-not $ready) {
    Write-Host "API did not start in time. Check the API window for errors." -ForegroundColor Red
    exit 1
}

Write-Host "Starting EkkoU web app (Chrome)..." -ForegroundColor Cyan
Set-Location $Mobile
flutter pub get
flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=http://127.0.0.1:8000/v1
