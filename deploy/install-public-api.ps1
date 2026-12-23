# Install Apache /api reverse-proxy + always-on API on this Windows WAMP host.
# Run PowerShell as Administrator from the repo root:
#   .\deploy\install-public-api.ps1
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
if (-not (Test-Path (Join-Path $Root "run-api-service.ps1"))) {
    $Root = Split-Path -Parent $MyInvocation.MyCommand.Path
    if (-not (Test-Path (Join-Path $Root "run-api-service.ps1"))) {
        $Root = "D:\wamp\www\sportsanalyzer"
    }
}

$PublicHost = "149.102.159.253"
$WampRoot = $null
foreach ($c in @("D:\wamp", "C:\wamp", "C:\wamp64", "D:\wamp64")) {
    if (Test-Path (Join-Path $c "alias")) { $WampRoot = $c; break }
}
if (-not $WampRoot) {
    Write-Host "WAMP alias folder not found. Copy deploy\wamp-api-proxy.conf manually into your WAMP alias folder." -ForegroundColor Yellow
} else {
    $httpd = Get-ChildItem (Join-Path $WampRoot "bin\apache") -Recurse -Filter "httpd.conf" -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '\\original\\' } |
        Select-Object -First 1 -ExpandProperty FullName
    if ($httpd) {
        $conf = Get-Content $httpd -Raw
        $conf2 = $conf `
            -replace '(?m)^#LoadModule proxy_module ','LoadModule proxy_module ' `
            -replace '(?m)^#LoadModule proxy_http_module ','LoadModule proxy_http_module '
        if ($conf2 -ne $conf) {
            Copy-Item $httpd "$httpd.bak-ekkou" -Force
            Set-Content $httpd $conf2 -NoNewline
            Write-Host "Enabled mod_proxy + mod_proxy_http in httpd.conf" -ForegroundColor Green
        } else {
            Write-Host "Proxy modules already enabled (or markers not found)." -ForegroundColor Gray
        }
    }
    Copy-Item (Join-Path $Root "deploy\wamp-api-proxy.conf") (Join-Path $WampRoot "alias\ekkou-api.conf") -Force
    Write-Host "Installed alias: $WampRoot\alias\ekkou-api.conf" -ForegroundColor Green

    $httpdExe = Get-ChildItem (Join-Path $WampRoot "bin\apache") -Recurse -Filter "httpd.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName
    if ($httpdExe) {
        & $httpdExe -k restart
        Write-Host "Apache restarted" -ForegroundColor Green
    } else {
        Write-Host "Restart Apache from WAMP tray icon." -ForegroundColor Yellow
    }
}

# Firewall: allow 80 (usually open) and 8000 for local/proxy use.
foreach ($port in @(80, 8000)) {
    $name = "EkkoU Port $port"
    Get-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
    New-NetFirewallRule -DisplayName $name -Direction Inbound -Action Allow -Protocol TCP -LocalPort $port | Out-Null
}
Write-Host "Firewall allowed TCP 80 and 8000" -ForegroundColor Green

# Install / start always-on API task
& (Join-Path $Root "install-api-service.ps1")

Write-Host ""
Write-Host "Public API (via Apache): http://$PublicHost/api/v1" -ForegroundColor Cyan
Write-Host "Health:                 http://$PublicHost/api/health" -ForegroundColor Cyan
Write-Host "Direct (if port open):  http://$PublicHost:8000/v1" -ForegroundColor Gray
