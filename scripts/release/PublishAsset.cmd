@echo off
setlocal

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0PublishAsset.ps1" %*

echo.
pause
