<#
.SYNOPSIS
  Download HTML + screenshot images from Google Stitch project screens.

.DESCRIPTION
  Requires STITCH_API_KEY from https://stitch.withgoogle.com/settings
  Set in environment or in .env at repo root:
    STITCH_API_KEY=your-key-here

.USAGE
  .\scripts\fetch-stitch-screens.ps1
  .\scripts\fetch-stitch-screens.ps1 -ApiKey "YOUR_KEY"
#>
param(
    [string]$ApiKey = $env:STITCH_API_KEY,
    [string]$ProjectId = "8188201043462620423",
    [string]$OutputDir = "docs/stitch/player-analyzer-ai"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)

# Load .env if key not set
if (-not $ApiKey -and (Test-Path "$Root\.env")) {
    Get-Content "$Root\.env" | ForEach-Object {
        if ($_ -match '^\s*STITCH_API_KEY\s*=\s*(.+)\s*$') {
            $ApiKey = $Matches[1].Trim().Trim('"').Trim("'")
        }
    }
}

if (-not $ApiKey) {
    Write-Host "ERROR: STITCH_API_KEY not set." -ForegroundColor Red
    Write-Host "Get your key from https://stitch.withgoogle.com/settings"
    Write-Host "Then run: `$env:STITCH_API_KEY='your-key'; .\scripts\fetch-stitch-screens.ps1"
    exit 1
}

$screens = @(
    @{ slug = "01-splash-ekkou";           id = "a7bd6d49df1540daadce709f1185a16e"; title = "Splash Screen - EkkoU Branding" },
    @{ slug = "02-welcome";                id = "f5ce41f53d964da3a14a4f85d2d96918"; title = "Welcome Screen" },
    @{ slug = "03-login";                  id = "baf9f6419f114becad6ac4ecdb06cad3"; title = "Login Screen" },
    @{ slug = "04-sign-up";                id = "37d9bf58cc654fc983bfc54642decf8f"; title = "Sign Up Screen" },
    @{ slug = "05-goals-selection";        id = "8444e590d6234b1d8b7bcbeb64a305fc"; title = "Goals Selection Screen" },
    @{ slug = "06-sport-selection";        id = "39f93e16d4ca44f1ae00ed2b0bf08868"; title = "Sport Selection Screen" },
    @{ slug = "07-upload-user-video";      id = "6ef4f6e81d004f1b8c2226aa557d76ef"; title = "Upload User Video" },
    @{ slug = "08-video-processing";       id = "e39ffb83905845019a736f513eaf8d73"; title = "Video Processing Screen" }
)

$outPath = Join-Path $Root $OutputDir
New-Item -ItemType Directory -Force -Path $outPath | Out-Null

function Invoke-StitchMcp {
    param([string]$ToolName, [hashtable]$Arguments)
    $body = @{
        jsonrpc = "2.0"
        id      = 1
        method  = "tools/call"
        params  = @{
            name      = $ToolName
            arguments = $Arguments
        }
    } | ConvertTo-Json -Depth 6 -Compress

    $headers = @{
        "Content-Type"  = "application/json"
        "X-Goog-Api-Key" = $ApiKey
    }

    $response = Invoke-RestMethod -Uri "https://stitch.googleapis.com/mcp" -Method POST -Headers $headers -Body $body
    return $response
}

function Download-File {
    param([string]$Url, [string]$Dest)
    if (-not $Url) { return $false }
    curl.exe -L -s -S -o $Dest $Url
    return (Test-Path $Dest) -and ((Get-Item $Dest).Length -gt 0)
}

$manifest = @()

Write-Host "Fetching Stitch screens for project $ProjectId..." -ForegroundColor Cyan

foreach ($screen in $screens) {
    $screenId = $screen.id
    $slug = $screen.slug
    $screenDir = Join-Path $outPath $slug
    New-Item -ItemType Directory -Force -Path $screenDir | Out-Null

    Write-Host "  [$slug] $($screen.title)..." -NoNewline

    try {
        $result = Invoke-StitchMcp -ToolName "get_screen" -Arguments @{
            name      = "projects/$ProjectId/screens/$screenId"
            projectId = $ProjectId
            screenId  = $screenId
        }

        # Parse response — MCP may nest under result.content or result
        $screenData = $null
        if ($result.result.content) {
            $text = ($result.result.content | Where-Object { $_.type -eq "text" } | Select-Object -First 1).text
            if ($text) { $screenData = $text | ConvertFrom-Json }
        }
        if (-not $screenData -and $result.result) {
            $screenData = $result.result
        }

        $htmlUrl = $screenData.htmlCode.downloadUrl
        $imgUrl  = $screenData.screenshot.downloadUrl

        $htmlPath = Join-Path $screenDir "screen.html"
        $imgPath  = Join-Path $screenDir "screenshot.png"

        $htmlOk = Download-File -Url $htmlUrl -Dest $htmlPath
        $imgOk  = Download-File -Url $imgUrl -Dest $imgPath

        $entry = @{
            slug       = $slug
            title      = $screen.title
            screenId   = $screenId
            htmlPath   = if ($htmlOk) { $htmlPath.Replace($Root + "\", "") } else { $null }
            imagePath  = if ($imgOk) { $imgPath.Replace($Root + "\", "") } else { $null }
            width      = $screenData.width
            height     = $screenData.height
            deviceType = $screenData.deviceType
        }
        $manifest += $entry

        if ($htmlOk -and $imgOk) {
            Write-Host " OK" -ForegroundColor Green
        } else {
            Write-Host " partial (html=$htmlOk img=$imgOk)" -ForegroundColor Yellow
        }
    }
    catch {
        Write-Host " FAILED: $($_.Exception.Message)" -ForegroundColor Red
        $manifest += @{ slug = $slug; title = $screen.title; screenId = $screenId; error = $_.Exception.Message }
    }
}

$manifestPath = Join-Path $outPath "manifest.json"
$manifest | ConvertTo-Json -Depth 5 | Set-Content $manifestPath -Encoding UTF8

Write-Host ""
Write-Host "Done. Output: $outPath" -ForegroundColor Green
Write-Host "Manifest: $manifestPath"
