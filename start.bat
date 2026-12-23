@echo off
cd /d "%~dp0"
start "EkkoU API" cmd /k start-api.bat
timeout /t 5 /nobreak >nul
start "EkkoU Admin" cmd /k start-admin.bat
echo.
echo EkkoU is starting...
echo   API:   http://localhost:8000/docs
echo   Admin: http://localhost:3000
echo   Login: admin@ekkou.com / Admin123!
