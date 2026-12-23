# Download portable ffmpeg into <repo>/backend/tools/ffmpeg/bin
# Script lives in <repo>/scripts/ — repo root is always the parent of scripts/.
$ErrorActionPreference = "Stop"

if ($PSScriptRoot) {
    $ScriptsDir = $PSScriptRoot
} else {
    $ScriptsDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}

# Always: .../sportsanalyzer/scripts -> .../sportsanalyzer
$Root = Split-Path -Parent $ScriptsDir
$Target = Join-Path $Root "backend\tools\ffmpeg"
$Bin = Join-Path $Target "bin"

# If an older broken run installed under scripts\backend\..., move it.
$WrongBin = Join-Path $ScriptsDir "backend\tools\ffmpeg\bin"
if ((Test-Path (Join-Path $WrongBin "ffmpeg.exe")) -and -not (Test-Path (Join-Path $Bin "ffmpeg.exe"))) {
    Write-Host "Moving misplaced ffmpeg from scripts\backend\... to backend\tools\..." -ForegroundColor Yellow
    New-Item -ItemType Directory -Path $Bin -Force | Out-Null
    Copy-Item (Join-Path $WrongBin "ffmpeg.exe") (Join-Path $Bin "ffmpeg.exe") -Force
    Copy-Item (Join-Path $WrongBin "ffprobe.exe") (Join-Path $Bin "ffprobe.exe") -Force -ErrorAction SilentlyContinue
    if (Test-Path (Join-Path $WrongBin "ffplay.exe")) {
        Copy-Item (Join-Path $WrongBin "ffplay.exe") (Join-Path $Bin "ffplay.exe") -Force
    }
}

New-Item -ItemType Directory -Path $Bin -Force | Out-Null

if ((Test-Path (Join-Path $Bin "ffmpeg.exe")) -and (Test-Path (Join-Path $Bin "ffprobe.exe"))) {
    Write-Host "ffmpeg OK at $Bin" -ForegroundColor Green
    & (Join-Path $Bin "ffmpeg.exe") -version | Select-Object -First 1
    exit 0
}

$ZipUrl = "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip"
$ZipPath = Join-Path $env:TEMP "ffmpeg-btbn.zip"
$ExtractRoot = Join-Path $env:TEMP "ffmpeg-extract"

Write-Host "Downloading portable ffmpeg from GitHub (about 160MB)..." -ForegroundColor Cyan
Write-Host "Install target: $Bin"
$curl = Get-Command curl.exe -ErrorAction SilentlyContinue
if ($curl) {
    & curl.exe -L --retry 3 --connect-timeout 30 -o $ZipPath $ZipUrl
    if ($LASTEXITCODE -ne 0) { throw "curl download failed ($LASTEXITCODE)" }
} else {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $ZipUrl -OutFile $ZipPath -UseBasicParsing
}

if (-not (Test-Path $ZipPath) -or (Get-Item $ZipPath).Length -lt 1000000) {
    throw "Download failed or zip too small"
}

if (Test-Path $ExtractRoot) { Remove-Item $ExtractRoot -Recurse -Force }
Expand-Archive -Path $ZipPath -DestinationPath $ExtractRoot -Force

$ff = Get-ChildItem -Path $ExtractRoot -Recurse -Filter "ffmpeg.exe" | Select-Object -First 1
$fp = Get-ChildItem -Path $ExtractRoot -Recurse -Filter "ffprobe.exe" | Select-Object -First 1
if (-not $ff -or -not $fp) { throw "ffmpeg.exe/ffprobe.exe not found inside zip" }

Copy-Item $ff.FullName (Join-Path $Bin "ffmpeg.exe") -Force
Copy-Item $fp.FullName (Join-Path $Bin "ffprobe.exe") -Force

Remove-Item $ZipPath -Force -ErrorAction SilentlyContinue
Remove-Item $ExtractRoot -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "Installed ffmpeg to $Bin" -ForegroundColor Green
& (Join-Path $Bin "ffmpeg.exe") -version | Select-Object -First 1
Write-Host "Restart START-API-HERE.cmd then check /sportsanalyzer/api/health" -ForegroundColor Yellow
