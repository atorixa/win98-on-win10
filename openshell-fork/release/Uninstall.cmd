@echo off
setlocal EnableExtensions
title Open-Shell + RetroBar multi-monitor fix - uninstall

fltmc >nul 2>&1
if errorlevel 1 (
    echo Requesting administrator rights...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set "DST=%ProgramFiles%\Open-Shell"
set "DLL=%DST%\StartMenuDLL.dll"
set "BAK=%DST%\StartMenuDLL.original.dll"

echo.
echo  Restoring the stock Open-Shell DLL
echo  ==================================
echo.

if not exist "%BAK%" (
    echo [X] No backup found at:
    echo     %BAK%
    echo     Reinstall Open-Shell 4.4.198 instead.
    goto :fail
)

echo [i] Stopping StartMenu.exe
taskkill /f /im StartMenu.exe >nul 2>&1

if exist "%DLL%.patched" del /f /q "%DLL%.patched" >nul 2>&1

ren "%DLL%" "StartMenuDLL.dll.patched" >nul 2>&1
if errorlevel 1 (
    echo [X] Could not move the patched DLL aside.
    goto :fail
)

copy /Y "%BAK%" "%DLL%" >nul
if errorlevel 1 (
    echo [X] Could not restore the backup, rolling back.
    ren "%DLL%.patched" "StartMenuDLL.dll" >nul 2>&1
    goto :fail
)

del /f /q "%DLL%.patched" >nul 2>&1
echo [+] Stock DLL restored.
echo.
echo [i] Sign out and back in (or restart Explorer) to unload it.
echo.
pause
exit /b 0

:fail
echo.
pause
exit /b 1
