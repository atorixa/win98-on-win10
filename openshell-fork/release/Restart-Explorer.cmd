@echo off
setlocal EnableExtensions
title Restart Explorer

rem Deliberately not elevated: an Explorer started from an elevated process
rem would run with administrator rights, which is a bad idea for the shell.

fltmc >nul 2>&1
if not errorlevel 1 (
    echo This script must be run normally, not as administrator.
    echo Close this window and double-click the file instead.
    pause
    exit /b 1
)

echo Restarting Explorer...
taskkill /f /im explorer.exe >nul 2>&1
timeout /t 3 /nobreak >nul
if not defined SESSIONNAME set "SESSIONNAME=Console"
start "" explorer.exe
echo Done.
timeout /t 2 /nobreak >nul
exit /b 0
