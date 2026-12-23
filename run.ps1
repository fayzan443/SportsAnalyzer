# EkkoU — start API + Admin (assumes dependencies already installed)
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$env:PATH = "C:\Program Files\nodejs;C:\src\flutter\bin;" + $env:PATH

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

$lanIp = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notmatch '^127\.' -and $_.IPAddress -notmatch '^169\.' } |
    Select-Object -First 1).IPAddress
if ($lanIp) {
    $env:API_PUBLIC_URL = "http://${lanIp}:8000"
}

Write-Host "Starting EkkoU..." -ForegroundColor Cyan
Write-Host "  API public URL: $($env:API_PUBLIC_URL)" -ForegroundColor Gray

Start-Process powershell -ArgumentList @(
    "-NoExit", "-Command",
    "cd '$Root\backend'; Get-Content '$Root\.env' | ForEach-Object { if (`$_ -match '^\s*([^#=]+)=(.*)$') { Set-Item -Path ('Env:' + `$matches[1].Trim()) -Value `$matches[2].Trim() } }; if ('$lanIp') { `$env:API_PUBLIC_URL='http://${lanIp}:8000' }; if (Test-Path '$bundledFfmpeg\ffmpeg.exe') { `$env:PATH='$bundledFfmpeg;' + `$env:PATH }; `$env:USE_SQLITE='true'; `$env:CELERY_TASK_ALWAYS_EAGER='true'; `$env:USE_LOCAL_STORAGE='true'; python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload"
) -WindowStyle Normal

Start-Sleep -Seconds 2

Start-Process powershell -ArgumentList @(
    "-NoExit", "-Command",
    "cd '$Root\admin'; `$env:PATH='C:\Program Files\nodejs;' + `$env:PATH; `$env:NEXT_PUBLIC_API_URL='http://localhost:8000/v1'; npm run dev"
) -WindowStyle Normal

Write-Host ""
Write-Host "  API:   http://localhost:8000/docs" -ForegroundColor Green
Write-Host "  Admin: http://localhost:3000/dashboard" -ForegroundColor Green
Write-Host "  Login: admin@ekkou.com / Admin123!" -ForegroundColor Green
Write-Host ""
Write-Host "Mobile: cd mobile && flutter run" -ForegroundColor Yellow
