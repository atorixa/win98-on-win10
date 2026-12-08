@echo off
setlocal EnableExtensions
title Open-Shell + RetroBar multi-monitor fix - installer

rem ---------------------------------------------------------------- elevate
fltmc >nul 2>&1
if errorlevel 1 (
    echo Requesting administrator rights...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set "DST=%ProgramFiles%\Open-Shell"
set "DLL=%DST%\StartMenuDLL.dll"
set "BAK=%DST%\StartMenuDLL.original.dll"
set "SRC=%~dp0StartMenuDLL.dll"
set "EXPECTED=0E9FAF5F84B03F198088FBCA6BE038A97DD1DCB0685BB5DEE54B8AE9EC1F14C9"

echo.
echo  Windows 98 look on Windows 10 - Start menu patch
echo  ================================================
echo.

if not exist "%SRC%" (
    echo [X] StartMenuDLL.dll is missing next to this script.
    goto :fail
)

if not exist "%DLL%" (
    echo [X] Open-Shell not found in:
    echo     %DST%
    echo.
    echo     Install Open-Shell 4.4.198 first, run it once, then run this
    echo     script again. Download: https://github.com/Open-Shell/Open-Shell-Menu/releases
    goto :fail
)

set "VER="
for /f "delims=" %%v in ('powershell -NoProfile -Command "(Get-Item '%DST%\StartMenu.exe').VersionInfo.FileVersion"') do set "VER=%%v"

if not "%VER%"=="4.4.198" (
    echo [!] Installed Open-Shell version: %VER%
    echo     This build is made for 4.4.198. Mixing files from different
    echo     versions can break the menu.
    echo.
    choice /c YN /m "Continue anyway"
    if errorlevel 2 goto :cancel
)

echo [i] Open-Shell %VER% found in %DST%

if not exist "%BAK%" (
    copy /Y "%DLL%" "%BAK%" >nul
    if errorlevel 1 (
        echo [X] Could not back up the installed DLL.
        goto :fail
    )
    echo [+] Original DLL saved as StartMenuDLL.original.dll
) else (
    echo [i] A backup already exists, left untouched.
)

echo [i] Stopping StartMenu.exe
taskkill /f /im StartMenu.exe >nul 2>&1

rem Explorer keeps the DLL mapped. A loaded DLL cannot be overwritten, but it
rem can be renamed - so rename the old one out of the way and copy the new one.
rem The new name is unique: a leftover .old from an earlier run may still be
rem mapped by Explorer, and a fixed name would make the rename fail for no reason.
set "OLDNAME=StartMenuDLL.dll.old-%RANDOM%%RANDOM%"
ren "%DLL%" "%OLDNAME%" >nul 2>&1
if errorlevel 1 (
    echo [X] Could not rename the installed DLL.
    echo     Something besides Explorer is blocking it. Reboot and retry.
    goto :fail
)
set "OLD=%DST%\%OLDNAME%"

copy /Y "%SRC%" "%DLL%" >nul
if errorlevel 1 (
    echo [X] Copy failed, rolling back.
    ren "%OLD%" "StartMenuDLL.dll" >nul 2>&1
    goto :fail
)

rem certutil, not Get-FileHash: a PowerShell started from an environment with
rem an inherited PSModulePath may fail to autoload its own modules.
set "HASH="
for /f "delims=" %%h in ('certutil -hashfile "%DLL%" SHA256 ^| findstr /r /c:"^[0-9a-f][0-9a-f]*$"') do set "HASH=%%h"

if /i not "%HASH%"=="%EXPECTED%" (
    echo [X] The new DLL does not match the expected hash, rolling back.
    echo     got: %HASH%
    del /f /q "%DLL%" >nul 2>&1
    ren "%OLD%" "StartMenuDLL.dll" >nul 2>&1
    goto :fail
)

echo [+] Patched StartMenuDLL.dll installed and verified.
echo.

choice /c YN /m "Restart Explorer now to load it"
if errorlevel 2 goto :signout

echo [i] Restarting Explorer
taskkill /f /im explorer.exe >nul 2>&1
powershell -NoProfile -Command "Start-Sleep -Seconds 5; if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }"
echo [+] Done.
goto :end

:signout
echo.
echo [i] Sign out and back in (or reboot) to load the new menu.

:end
echo.
echo  What changed: the Start menu now positions itself against the visible
echo  RetroBar taskbar instead of the hidden Windows 10 one, so it opens on
echo  the monitor under the cursor instead of flashing on another screen.
echo.
echo  Uninstall: run Uninstall.cmd in this folder.
echo.
pause
exit /b 0

:cancel
echo Cancelled.
pause
exit /b 1

:fail
echo.
echo Installation failed. Nothing was left half-installed.
pause
exit /b 1
