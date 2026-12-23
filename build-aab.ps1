# Build EkkoU Android App Bundle (.aab) for Google Play release.
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Mobile = Join-Path $Root "mobile"
$env:PATH = "C:\src\flutter\bin;" + $env:PATH

# Production HTTPS API - override with env API_BASE_URL before running.
$apiUrl = $env:API_BASE_URL
if (-not $apiUrl) {
  $apiUrl = "https://ekkou.tech/sportsanalyzer/api/v1"
}

$privacyUrl = $env:PRIVACY_URL
if (-not $privacyUrl) { $privacyUrl = "https://ekkou.tech/privacy.html" }

$termsUrl = $env:TERMS_URL
if (-not $termsUrl) { $termsUrl = "https://ekkou.tech/terms.html" }

$googleServerClientId = $env:GOOGLE_SERVER_CLIENT_ID
if (-not $googleServerClientId) { $googleServerClientId = "" }

$playProductId = $env:GOOGLE_PLAY_PRODUCT_ID
if (-not $playProductId) { $playProductId = "ekkou_pro_lifetime" }

$keyProps = Join-Path $Mobile "android\key.properties"
if (-not (Test-Path $keyProps)) {
  Write-Host "WARNING: mobile/android/key.properties not found - release will use debug signing." -ForegroundColor Yellow
  Write-Host "Run scripts/create-android-keystore.ps1 first for Play Store upload." -ForegroundColor Yellow
}

Write-Host "Building EkkoU release AAB" -ForegroundColor Cyan
Write-Host "  API: $apiUrl" -ForegroundColor Gray
Write-Host "  Privacy: $privacyUrl" -ForegroundColor Gray
Write-Host "  Play product: $playProductId" -ForegroundColor Gray
if ($googleServerClientId) {
  Write-Host "  Google Sign-In: serverClientId set" -ForegroundColor Cyan
} else {
  Write-Host "  Google Sign-In: set env GOOGLE_SERVER_CLIENT_ID (Web client ID)" -ForegroundColor Yellow
}

Set-Location $Mobile
flutter pub get

$defines = @(
  "--dart-define=API_BASE_URL=$apiUrl",
  "--dart-define=PRIVACY_URL=$privacyUrl",
  "--dart-define=TERMS_URL=$termsUrl",
  "--dart-define=GOOGLE_PLAY_PRODUCT_ID=$playProductId"
)
if ($googleServerClientId) {
  $defines += "--dart-define=GOOGLE_SERVER_CLIENT_ID=$googleServerClientId"
}

flutter build appbundle --release @defines

$aab = Join-Path $Mobile "build\app\outputs\bundle\release\app-release.aab"
Write-Host ""
Write-Host "AAB ready: $aab" -ForegroundColor Green
Write-Host "Upload to Play Console > Internal testing track." -ForegroundColor Gray
