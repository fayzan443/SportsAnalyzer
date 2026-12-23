@echo off
REM Install portable ffmpeg into backend\tools\ffmpeg\bin (correct path).
setlocal EnableExtensions
cd /d "%~dp0"

echo ============================================
echo  EkkoU portable ffmpeg installer
echo ============================================
echo.

set "BIN=%~dp0backend\tools\ffmpeg\bin"
set "WRONG=%~dp0scripts\backend\tools\ffmpeg\bin"

REM Fix previous bad install under scripts\backend\...
if exist "%WRONG%\ffmpeg.exe" if not exist "%BIN%\ffmpeg.exe" (
  echo Moving misplaced ffmpeg to the correct folder...
  if not exist "%BIN%" mkdir "%BIN%"
  copy /Y "%WRONG%\ffmpeg.exe" "%BIN%\ffmpeg.exe" >nul
  if exist "%WRONG%\ffprobe.exe" copy /Y "%WRONG%\ffprobe.exe" "%BIN%\ffprobe.exe" >nul
  if exist "%WRONG%\ffplay.exe" copy /Y "%WRONG%\ffplay.exe" "%BIN%\ffplay.exe" >nul
)

if exist "%BIN%\ffmpeg.exe" if exist "%BIN%\ffprobe.exe" (
  echo OK — ffmpeg is at:
  echo   %BIN%
  "%BIN%\ffmpeg.exe" -version 2>nul | more +0
  echo.
  echo Close API windows and run START-API-HERE.cmd
  echo Then open: http://127.0.0.1/sportsanalyzer/api/health
  pause
  exit /b 0
)

echo Downloading into:
echo   %BIN%
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install-ffmpeg.ps1"
if errorlevel 1 (
  echo Download/install failed.
  pause
  exit /b 1
)

if not exist "%BIN%\ffmpeg.exe" (
  echo ERROR: still missing %BIN%\ffmpeg.exe
  pause
  exit /b 1
)

echo.
echo OK — installed at %BIN%
echo Restart START-API-HERE.cmd and check health for ffmpeg available:true
pause
