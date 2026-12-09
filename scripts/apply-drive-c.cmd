@echo off
setlocal
rem Re-applies the system drive icon on its own. write-driveicons.cmd already
rem covers C: along with the other drives; this is the one-line repair for when
rem only C: lost its icon (for example after the icon cache was rebuilt).
set LOG=%~dp0..\logs\driveicons.log
if not exist "%~dp0..\logs" mkdir "%~dp0..\logs"
set ICON=%~dp0..\state\ico-dib\hdd.ico

echo ===== %DATE% %TIME% ===== >> "%LOG%"
if not exist "%ICON%" (
  echo [X] %ICON% not found - run 13b-IcoToDib.ps1 first >> "%LOG%"
  exit /b 1
)

reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons\C\DefaultIcon" /ve /t REG_SZ /d "%ICON%" /f >> "%LOG%" 2>&1
if errorlevel 1 exit /b 1

reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons\C\DefaultIcon" >> "%LOG%" 2>&1
exit /b 0
