@echo off
chcp 65001 >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0_tools\sb-changelog.ps1" -Menu
pause
