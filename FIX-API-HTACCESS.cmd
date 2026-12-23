@echo off
REM Run ON THE VPS from C:\wamp64\www\sportsanalyzer to repair the API gateway .htaccess
setlocal
cd /d "%~dp0"

if not exist "api" mkdir api

(
echo # Route all /sportsanalyzer/api/* traffic through the PHP gateway to FastAPI.
echo # IMPORTANT ^(WAMP^): do NOT add AllowMethods / php_value here — they cause HTTP 500.
echo ^<IfModule mod_rewrite.c^>
echo   RewriteEngine On
echo   RewriteCond %%{REQUEST_FILENAME} !-f
echo   RewriteRule ^^(.*^)$ proxy.php [QSA,L]
echo ^</IfModule^>
) > api\.htaccess

echo.
echo Fixed api\.htaccess
echo Open: http://127.0.0.1/sportsanalyzer/api/health
echo Public: http://149.102.159.253/sportsanalyzer/api/health
echo.
type api\.htaccess
echo.
pause
