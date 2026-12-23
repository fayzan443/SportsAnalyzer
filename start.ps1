# EkkoU — local Windows startup (no Docker required)
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $Root

# Ensure Node is on PATH
$env:PATH = "C:\Program Files\nodejs;C:\src\flutter\bin;" + $env:PATH

Write-Host "=== EkkoU Local Setup ===" -ForegroundColor Cyan

# Backend venv optional — use system Python
Write-Host "`n[1/4] Installing Python dependencies..." -ForegroundColor Yellow
Set-Location "$Root\backend"
python -m pip install -q aiosqlite numpy scipy fastdtw opencv-python-headless mediapipe 2>$null
python -m pip install -q -r requirements.txt 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Installing core backend packages..." -ForegroundColor DarkYellow
    python -m pip install -q fastapi "uvicorn[standard]" sqlalchemy alembic pydantic pydantic-settings `
        python-jose bcrypt python-multipart httpx email-validator python-dotenv aiofiles `
        greenlet aiosqlite redis celery stripe boto3 openai google-auth numpy scipy fastdtw opencv-python-headless
}

Write-Host "[2/4] Initializing database..." -ForegroundColor Yellow
$env:USE_SQLITE = "true"
$env:CELERY_TASK_ALWAYS_EAGER = "true"
python scripts/init_db.py

Write-Host "[3/4] Installing admin dependencies..." -ForegroundColor Yellow
Set-Location "$Root\admin"
if (-not (Test-Path "node_modules")) {
    npm install --silent
}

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

$lanIp = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notmatch '^127\.' -and $_.IPAddress -notmatch '^169\.' } |
    Select-Object -First 1).IPAddress
if ($lanIp) {
    $env:API_PUBLIC_URL = "http://${lanIp}:8000"
}

Write-Host "[4/4] Starting services..." -ForegroundColor Yellow
Set-Location "$Root\backend"
Start-Process powershell -ArgumentList @(
    "-NoExit", "-Command",
    "cd '$Root\backend'; Get-Content '$Root\.env' | ForEach-Object { if (`$_ -match '^\s*([^#=]+)=(.*)$') { Set-Item -Path ('Env:' + `$matches[1].Trim()) -Value `$matches[2].Trim() } }; if ('$lanIp') { `$env:API_PUBLIC_URL='http://${lanIp}:8000' }; `$env:USE_SQLITE='true'; `$env:CELERY_TASK_ALWAYS_EAGER='true'; `$env:USE_LOCAL_STORAGE='true'; python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload"
) -WindowStyle Normal

Start-Sleep -Seconds 3

Set-Location "$Root\admin"
Start-Process powershell -ArgumentList @(
    "-NoExit", "-Command",
    "cd '$Root\admin'; `$env:PATH='C:\Program Files\nodejs;' + `$env:PATH; `$env:NEXT_PUBLIC_API_URL='http://localhost:8000/v1'; npm run dev"
) -WindowStyle Normal

Write-Host "`n=== EkkoU is starting ===" -ForegroundColor Green
Write-Host "  API:   http://localhost:8000/docs"
Write-Host "  Admin: http://localhost:3000"
Write-Host "  Login: admin@ekkou.com / Admin123!"
if ($lanIp) { Write-Host "  LAN API: http://${lanIp}:8000 (for phone APK testing)" -ForegroundColor Gray }
Write-Host "`nMobile: cd mobile && flutter pub get && flutter run"
