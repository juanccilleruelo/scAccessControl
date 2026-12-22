@echo off
setlocal

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0GenerateAsset.ps1" %*

echo.
pause
