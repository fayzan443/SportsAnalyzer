# Print SHA-1 and SHA-256 for the release keystore (Google Cloud / Play Console).
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$KeystorePath = Join-Path $Root "mobile\android\ekkou-upload-keystore.jks"
$KeyPropsPath = Join-Path $Root "mobile\android\key.properties"
$OutFile = Join-Path $Root "store\google-play\release-sha-fingerprints.txt"

if (-not (Test-Path $KeystorePath)) {
  Write-Error "Keystore not found. Run scripts/create-android-keystore.ps1 first."
}

$keytool = Get-Command keytool -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $keytool) {
  $found = Get-Item "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -ErrorAction SilentlyContinue
  if ($found) { $keytool = $found.FullName }
}
if (-not $keytool) { Write-Error "keytool not found." }

$alias = "ekkou"
$storePass = ""
if (Test-Path $KeyPropsPath) {
  Get-Content $KeyPropsPath | ForEach-Object {
    if ($_ -match "^keyAlias=(.+)$") { $alias = $matches[1].Trim() }
    if ($_ -match "^storePassword=(.+)$") { $storePass = $matches[1].Trim() }
  }
}

Write-Host "Release certificate fingerprints (package: com.sportsanalyzer.sportsanalyzer)" -ForegroundColor Cyan
Write-Host "Add SHA-1 and SHA-256 to Google Cloud Console -> OAuth -> Android client." -ForegroundColor Yellow
Write-Host ""

$args = @("-list", "-v", "-keystore", $KeystorePath, "-alias", $alias)
if ($storePass) { $args += @("-storepass", $storePass) }
$output = & $keytool @args 2>&1 | Out-String
Write-Host $output

$output | Set-Content -Path $OutFile -Encoding UTF8
Write-Host "Saved to: $OutFile" -ForegroundColor Gray
