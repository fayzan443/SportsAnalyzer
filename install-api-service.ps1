# Install EkkoU API as an always-on Windows Scheduled Task (starts at logon, keeps running).
# Run PowerShell as Administrator once:
#   .\install-api-service.ps1
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$TaskName = "EkkoU-API"
$Runner = Join-Path $Root "run-api-service.ps1"
$PublicHost = "149.102.159.253"

if (-not (Test-Path $Runner)) {
    Write-Host "Missing $Runner" -ForegroundColor Red
    exit 1
}

$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).
    IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "Please run this script as Administrator." -ForegroundColor Red
    exit 1
}

# Open Windows Firewall for inbound TCP 8000 (so phones / internet can reach the API).
$fwName = "EkkoU API 8000"
Get-NetFirewallRule -DisplayName $fwName -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName $fwName -Direction Inbound -Action Allow -Protocol TCP -LocalPort 8000 | Out-Null
Write-Host "Firewall: allowed inbound TCP 8000" -ForegroundColor Green

# Remove previous task if present.
Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue

$action = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Runner`"" `
    -WorkingDirectory $Root

$triggerLogon = New-ScheduledTaskTrigger -AtLogOn
$triggerStartup = New-ScheduledTaskTrigger -AtStartup

$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -RestartCount 999 `
    -RestartInterval (New-TimeSpan -Minutes 1) `
    -ExecutionTimeLimit ([TimeSpan]::Zero)

$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Highest

Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $action `
    -Trigger @($triggerLogon, $triggerStartup) `
    -Settings $settings `
    -Principal $principal `
    -Description "Always-on EkkoU FastAPI on port 8000 ($PublicHost)" | Out-Null

Start-ScheduledTask -TaskName $TaskName
Write-Host ""
Write-Host "Installed and started Scheduled Task: $TaskName" -ForegroundColor Green
Write-Host "  Public API: http://${PublicHost}:8000/v1" -ForegroundColor Cyan
Write-Host "  Health:     http://${PublicHost}:8000/health" -ForegroundColor Cyan
Write-Host "  Logs:       $Root\logs\api-service.log" -ForegroundColor Gray
Write-Host ""
Write-Host "If this PC is behind a router, port-forward TCP 8000 -> this PC," -ForegroundColor Yellow
Write-Host "or deploy on the VPS that owns $PublicHost (see deploy/ekkou-api.service)." -ForegroundColor Yellow
Write-Host ""
Write-Host "Stop later with:  Unregister-ScheduledTask -TaskName $TaskName -Confirm:`$false" -ForegroundColor Gray
