@echo off
setlocal
cd /d "%~dp0"

set "ADMIN_URL=http://localhost/sportsanalyzer/admin/"

echo.
echo EkkoU Admin is PHP (no Node required).
echo.
echo 1) Start WAMP (Apache)
echo 2) Start the FastAPI backend on port 8000
echo 3) Open: %ADMIN_URL%
echo.
echo Login: admin@ekkou.com / Admin123!
echo.

start "" "%ADMIN_URL%"
echo Opened admin in your browser.
pause
