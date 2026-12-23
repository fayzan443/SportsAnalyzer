# Create the EkkoU Android upload keystore for Google Play signing.
# Non-interactive when EKKOU_KEYSTORE_PASSWORD is set; otherwise generates a password.
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$KeystorePath = Join-Path $Root "mobile\android\ekkou-upload-keystore.jks"
$KeyPropsPath = Join-Path $Root "mobile\android\key.properties"
$Alias = "ekkou"

if (Test-Path $KeystorePath) {
  Write-Host "Keystore already exists: $KeystorePath" -ForegroundColor Yellow
  Write-Host "SHA fingerprints: .\scripts\print-release-sha.ps1" -ForegroundColor Cyan
  exit 0
}

$keytool = Get-Command keytool -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $keytool) {
  $candidates = @(
    "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe",
    "C:\Program Files\Java\*\bin\keytool.exe"
  )
  foreach ($pattern in $candidates) {
    $found = Get-Item $pattern -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
    if ($found) { $keytool = $found; break }
  }
}
if (-not $keytool) {
  Write-Error "keytool not found. Install JDK or Android Studio."
}

$password = $env:EKKOU_KEYSTORE_PASSWORD
if (-not $password) {
  $password = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 24 | ForEach-Object { [char]$_ })
  Write-Host "Generated keystore password (saved to key.properties - back this up securely)." -ForegroundColor Yellow
}

Write-Host "Creating upload keystore for EkkoU (alias: $Alias)" -ForegroundColor Cyan

& $keytool -genkey -v `
  -keystore $KeystorePath `
  -storepass $password `
  -keypass $password `
  -keyalg RSA -keysize 2048 -validity 10000 `
  -alias $Alias `
  -dname "CN=EkkoU, OU=Mobile, O=EkkoU, L=Unknown, ST=Unknown, C=US"

$props = @(
  "storePassword=$password"
  "keyPassword=$password"
  "keyAlias=$Alias"
  "storeFile=../ekkou-upload-keystore.jks"
)
$props | Set-Content -Path $KeyPropsPath -Encoding ASCII

Write-Host "Keystore: $KeystorePath" -ForegroundColor Green
Write-Host "Properties: $KeyPropsPath" -ForegroundColor Green
Write-Host ""
Write-Host "Next: .\scripts\print-release-sha.ps1" -ForegroundColor Cyan
Write-Host "Then: .\build-aab.ps1" -ForegroundColor Cyan
