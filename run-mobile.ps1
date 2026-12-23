# Run Flutter mobile app against the always-on public API.
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Mobile = Join-Path $Root "mobile"

if (-not (Test-Path (Join-Path $Mobile "pubspec.yaml"))) {
    Write-Host "Error: pubspec.yaml not found in $Mobile" -ForegroundColor Red
    exit 1
}

$env:PATH = "C:\src\flutter\bin;" + $env:PATH
$env:ANDROID_HOME = Join-Path $env:LOCALAPPDATA "Android\sdk"
Set-Location $Mobile

$apiUrl = "http://149.102.159.253/sportsanalyzer/api/v1"

Write-Host "Running Flutter from: $Mobile" -ForegroundColor Cyan
Write-Host "API: $apiUrl" -ForegroundColor Green
Write-Host "API should stay online via deploy\install-public-api.ps1 (no need to start it each time)." -ForegroundColor Gray
Write-Host ""

if ($args.Count -gt 0) {
    flutter @args
} else {
    flutter pub get
    flutter run --dart-define=API_BASE_URL=$apiUrl
}
