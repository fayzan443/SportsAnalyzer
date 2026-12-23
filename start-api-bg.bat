@echo off
REM Start EkkoU FastAPI in the background (keeps running after this window closes).
cd /d "%~dp0"
start "EkkoU-API" /MIN powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0run-api-service.ps1"
echo Started EkkoU API on port 8000.
echo Health: http://127.0.0.1:8000/health
echo Gateway: http://127.0.0.1/sportsanalyzer/api/health
timeout /t 3 >nul
