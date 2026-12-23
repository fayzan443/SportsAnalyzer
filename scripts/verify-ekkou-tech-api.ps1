# Verify ekkou.tech production API is reachable over HTTPS.
$ErrorActionPreference = "Stop"

$healthUrl = $env:EKKOU_HEALTH_URL
if (-not $healthUrl) {
    $healthUrl = "https://ekkou.tech/sportsanalyzer/api/health"
}

Write-Host "Checking: $healthUrl" -ForegroundColor Cyan
try {
    $resp = Invoke-WebRequest -Uri $healthUrl -UseBasicParsing -TimeoutSec 30
    Write-Host "HTTP $($resp.StatusCode)" -ForegroundColor Green
    $body = $resp.Content.Trim()
    if ($body -match "healthy") {
        Write-Host "API health OK" -ForegroundColor Green
        exit 0
    }
    if ($body -match "<html") {
        Write-Host "FAIL: Got HTML instead of JSON — check Apache path / SSL / proxy.php" -ForegroundColor Red
        exit 1
    }
    Write-Host "Response: $body" -ForegroundColor Yellow
    exit 0
} catch {
    Write-Host "FAIL: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Deploy API first: .\deploy\install-ekkou-tech-api.ps1" -ForegroundColor Yellow
    exit 1
}
