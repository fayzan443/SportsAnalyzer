@echo off
REM Double-click on the VPS (C:\wamp64\www\sportsanalyzer) to start EkkoU API.
setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0"

echo ============================================
echo  EkkoU API starting...
echo ============================================

set "PY="
where python >nul 2>&1 && set "PY=python"
if not defined PY where py >nul 2>&1 && set "PY=py -3"
if not defined PY if exist "%LocalAppData%\Programs\Python\Python312\python.exe" set "PY=%LocalAppData%\Programs\Python\Python312\python.exe"
if not defined PY if exist "%LocalAppData%\Programs\Python\Python311\python.exe" set "PY=%LocalAppData%\Programs\Python\Python311\python.exe"
if not defined PY if exist "C:\Python312\python.exe" set "PY=C:\Python312\python.exe"
if not defined PY if exist "C:\Program Files\Python312\python.exe" set "PY=C:\Program Files\Python312\python.exe"

if not defined PY (
  echo ERROR: Python is not installed on this server.
  echo Install Python 3.12 from python.org and ENABLE "Add python.exe to PATH"
  pause
  exit /b 1
)

echo Using: %PY%
%PY% --version

if not exist "backend\data" mkdir backend\data
if not exist "backend\uploads" mkdir backend\uploads

REM Portable ffmpeg the API always finds (no winget PATH needed)
set "FFMPEG_BIN=%~dp0backend\tools\ffmpeg\bin"
if not exist "%FFMPEG_BIN%\ffmpeg.exe" (
  echo Bundled ffmpeg missing — downloading portable copy now...
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install-ffmpeg.ps1"
)
if exist "%FFMPEG_BIN%\ffmpeg.exe" (
  set "PATH=%FFMPEG_BIN%;%PATH%"
  echo Using bundled ffmpeg:
  "%FFMPEG_BIN%\ffmpeg.exe" -version 2>nul | more +0
) else (
  echo ERROR: ffmpeg still missing at %FFMPEG_BIN%
  echo Run INSTALL-FFMPEG-HERE.cmd or copy ffmpeg.exe + ffprobe.exe there.
  echo.
)

REM CRITICAL: public URL must go through the PHP gateway (port 80), NOT :8000
set USE_SQLITE=true
set CELERY_TASK_ALWAYS_EAGER=true
set USE_LOCAL_STORAGE=true
set API_PUBLIC_URL=http://149.102.159.253/sportsanalyzer/api

cd backend

echo Installing Python packages (first run may take a few minutes)...
%PY% -m pip install -r requirements-dev.txt
if errorlevel 1 (
  echo ERROR: pip install failed.
  pause
  exit /b 1
)

REM Ensure MediaPipe pose model exists for analysis
if not exist "ai\models" mkdir "ai\models"
if not exist "ai\models\pose_landmarker_lite.task" (
  echo Downloading MediaPipe pose model...
  curl.exe -L --retry 3 --connect-timeout 30 -o "ai\models\pose_landmarker_lite.task" "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task"
)

echo.
echo ============================================
echo  Keep this window OPEN
echo  Local:   http://127.0.0.1:8000/health
echo  Gateway: http://127.0.0.1/sportsanalyzer/api/health
echo  Public:  http://149.102.159.253/sportsanalyzer/api/health
echo  Expect:  "ffmpeg":{"available":true,...}
echo ============================================
echo.

%PY% -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
pause
