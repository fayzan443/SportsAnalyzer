# Pre-upload checklist for Google Play release.
$ErrorActionPreference = "Continue"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$ok = $true

function Test-Item($label, $pass, $hint) {
    if ($pass) {
        Write-Host "[OK]   $label" -ForegroundColor Green
    } else {
        Write-Host "[FAIL] $label" -ForegroundColor Red
        if ($hint) { Write-Host "       $hint" -ForegroundColor Yellow }
        $script:ok = $false
    }
}

Write-Host "EkkoU Google Play release checklist" -ForegroundColor Cyan
Write-Host ""

Test-Item "Upload keystore" (Test-Path "$Root\mobile\android\ekkou-upload-keystore.jks") "Run .\scripts\create-android-keystore.ps1"
Test-Item "key.properties" (Test-Path "$Root\mobile\android\key.properties") "Created by create-android-keystore.ps1"
Test-Item "Release AAB" (Test-Path "$Root\mobile\build\app\outputs\bundle\release\app-release.aab") "Run .\build-aab.ps1"

try {
    $health = Invoke-WebRequest -Uri "https://ekkou.tech/sportsanalyzer/api/health" -UseBasicParsing -TimeoutSec 15
    Test-Item "API health (ekkou.tech)" ($health.Content -match "healthy") "Run .\deploy\install-ekkou-tech-api.ps1 on server"
} catch {
    Test-Item "API health (ekkou.tech)" $false "Deploy API: .\deploy\install-ekkou-tech-api.ps1"
}

try {
    $privacy = Invoke-WebRequest -Uri "https://ekkou.tech/privacy.html" -UseBasicParsing -TimeoutSec 15
    Test-Item "Privacy policy URL" ($privacy.StatusCode -eq 200) ""
} catch {
    Test-Item "Privacy policy URL" $false "https://ekkou.tech/privacy.html must be public"
}

if (-not $env:GOOGLE_SERVER_CLIENT_ID) {
    Write-Host "[WARN] GOOGLE_SERVER_CLIENT_ID not set - Google Sign-In disabled in AAB" -ForegroundColor Yellow
} else {
    Write-Host "[OK]   GOOGLE_SERVER_CLIENT_ID set for this session" -ForegroundColor Green
}

Write-Host ""
Write-Host "Play Console: store\google-play\PLAY-CONSOLE-WALKTHROUGH.md" -ForegroundColor Cyan
Write-Host "Google Cloud: deploy\GOOGLE-CLOUD-SETUP.md" -ForegroundColor Cyan

if (-not $ok) { exit 1 }
