@echo off
setlocal

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0GenerateReport.ps1" %*
set "EXIT_CODE=%ERRORLEVEL%"

if not "%EXIT_CODE%"=="0" (
  echo.
  echo ERROR: no se pudieron generar las notas de la Release.
  pause
  exit /b %EXIT_CODE%
)

echo.
pause
exit /b 0
