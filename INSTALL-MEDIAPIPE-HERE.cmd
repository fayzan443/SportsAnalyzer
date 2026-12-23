@echo off
REM Install MediaPipe + pose model for EkkoU AI analysis (run on VPS).
setlocal EnableExtensions
cd /d "%~dp0"

echo ============================================
echo  Install MediaPipe (pose extraction)
echo ============================================

set "PY="
where python >nul 2>&1 && set "PY=python"
if not defined PY where py >nul 2>&1 && set "PY=py -3"
if not defined PY if exist "%LocalAppData%\Programs\Python\Python312\python.exe" set "PY=%LocalAppData%\Programs\Python\Python312\python.exe"

if not defined PY (
  echo ERROR: Python not found
  pause
  exit /b 1
)

echo Using: %PY%
echo Installing mediapipe + opencv...
%PY% -m pip install "mediapipe>=0.10.35" "opencv-python-headless>=4.10.0"
if errorlevel 1 (
  echo pip install failed
  pause
  exit /b 1
)

set "MODEL=%~dp0backend\ai\models\pose_landmarker_lite.task"
if not exist "%~dp0backend\ai\models" mkdir "%~dp0backend\ai\models"

if exist "%MODEL%" (
  echo Pose model already present:
  dir "%MODEL%"
) else (
  echo Downloading pose_landmarker_lite.task ...
  curl.exe -L --retry 3 --connect-timeout 30 -o "%MODEL%" "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task"
  if not exist "%MODEL%" (
    echo Download failed. Copy backend\ai\models\pose_landmarker_lite.task from your PC.
    pause
    exit /b 1
  )
)

echo.
%PY% -c "import mediapipe; print('mediapipe OK', mediapipe.__version__)"
echo.
echo Restart START-API-HERE.cmd then retry analysis.
pause
