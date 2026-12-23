# Deploy always-on EkkoU API for production at https://ekkou.tech/sportsanalyzer/api/v1
# Run as Administrator on the WAMP server that hosts ekkou.tech.
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
if (-not (Test-Path (Join-Path $Root "backend\app\main.py"))) {
    $Root = "D:\wamp\www\sportsanalyzer"
}

Write-Host "EkkoU production API setup for ekkou.tech" -ForegroundColor Cyan
Write-Host "Repo: $Root" -ForegroundColor Gray

# 1. Install / restart always-on FastAPI + Apache proxy (same as public API installer)
& (Join-Path $Root "deploy\install-public-api.ps1")

# 2. Run DB migrations (Google Play billing columns, etc.)
$Backend = Join-Path $Root "backend"
Push-Location $Backend
try {
    if (Test-Path ".venv\Scripts\alembic.exe") {
        & .\.venv\Scripts\alembic.exe upgrade head
    } elseif (Get-Command alembic -ErrorAction SilentlyContinue) {
        alembic upgrade head
    } else {
        Write-Host "Run manually: cd backend && alembic upgrade head" -ForegroundColor Yellow
    }
} finally {
    Pop-Location
}

Write-Host ""
Write-Host "=== Manual steps on this server ===" -ForegroundColor Yellow
Write-Host "1. Copy deploy\production-ekkou-tech.env.example → backend\.env and fill secrets"
Write-Host "2. Configure SSL + vhost using deploy\ekkou-tech-apache.conf"
Write-Host "3. Ensure DNS: ekkou.tech → this server IP"
Write-Host "4. Verify: .\scripts\verify-ekkou-tech-api.ps1"
Write-Host ""
Write-Host "Expected production URLs:" -ForegroundColor Cyan
Write-Host "  API:     https://ekkou.tech/sportsanalyzer/api/v1"
Write-Host "  Health:  https://ekkou.tech/sportsanalyzer/api/health"
Write-Host "  Privacy: https://ekkou.tech/privacy.html"
