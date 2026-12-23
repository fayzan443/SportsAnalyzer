# Build EkkoU Android APK against the always-on public API.
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Mobile = Join-Path $Root "mobile"
$env:PATH = "C:\src\flutter\bin;" + $env:PATH

$apiUrl = "http://149.102.159.253/sportsanalyzer/api/v1"
# Web OAuth client ID from Google Cloud Console (same value as GOOGLE_CLIENT_ID on the API server).
$googleServerClientId = $env:GOOGLE_SERVER_CLIENT_ID
if (-not $googleServerClientId) { $googleServerClientId = "" }

Write-Host "Building EkkoU debug APK with API: $apiUrl" -ForegroundColor Cyan
if ($googleServerClientId) {
  Write-Host "Google Sign-In: serverClientId set" -ForegroundColor Cyan
} else {
  Write-Host "Google Sign-In: set env GOOGLE_SERVER_CLIENT_ID (Web client ID) to enable Continue with Google" -ForegroundColor Yellow
}
Write-Host "Ensure the always-on API is running on the server (deploy\install-public-api.ps1)." -ForegroundColor Yellow

Set-Location $Mobile
flutter pub get
$defines = @(
  "--dart-define=API_BASE_URL=$apiUrl"
)
if ($googleServerClientId) {
  $defines += "--dart-define=GOOGLE_SERVER_CLIENT_ID=$googleServerClientId"
}
flutter build apk --debug @defines

$apk = Join-Path $Mobile "build\app\outputs\flutter-apk\app-debug.apk"
Write-Host ""
Write-Host "APK ready: $apk" -ForegroundColor Green
Write-Host "Test API in phone browser: http://149.102.159.253/sportsanalyzer/api/health" -ForegroundColor Gray
