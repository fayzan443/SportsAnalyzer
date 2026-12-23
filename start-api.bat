@echo off
setlocal EnableExtensions
cd /d "%~dp0"

echo ============================================
echo  EkkoU - Starting Backend API
echo ============================================

set "PY="
where python >nul 2>&1 && set "PY=python"
if not defined PY where py >nul 2>&1 && set "PY=py -3"
if not defined PY if exist "%LocalAppData%\Programs\Python\Python312\python.exe" set "PY=%LocalAppData%\Programs\Python\Python312\python.exe"
if not defined PY if exist "%LocalAppData%\Programs\Python\Python311\python.exe" set "PY=%LocalAppData%\Programs\Python\Python311\python.exe"
if not defined PY if exist "C:\Python312\python.exe" set "PY=C:\Python312\python.exe"

if not defined PY (
  echo ERROR: Python not found. Install Python 3.12 from python.org
  echo IMPORTANT: check "Add python.exe to PATH"
  pause
  exit /b 1
)

if not exist "backend\data" mkdir backend\data
if not exist "backend\uploads" mkdir backend\uploads

set USE_SQLITE=true
set CELERY_TASK_ALWAYS_EAGER=true
set USE_LOCAL_STORAGE=true
set API_PUBLIC_URL=http://149.102.159.253/sportsanalyzer/api

cd backend

echo Using: %PY%
echo Installing Python dependencies...
%PY% -m pip install -r requirements-dev.txt -q

echo Starting API on http://localhost:8000
echo API Docs: http://localhost:8000/docs
echo Gateway: http://localhost/sportsanalyzer/api/health
echo.
echo Keep this window OPEN.
echo.

%PY% -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
pause
