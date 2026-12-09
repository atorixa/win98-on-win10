@echo off
setlocal
set LOG=%~dp0..\logs\driveicons.log
if not exist "%~dp0..\logs" mkdir "%~dp0..\logs"
set ICON=%~dp0..\state\ico-dib\hdd.ico

echo ===== %DATE% %TIME% ===== > "%LOG%"
echo icon: %ICON% >> "%LOG%"

echo writing HKLM DriveIcons... >> "%LOG%"
for %%D in (C D E F G) do (
  reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons\%%D\DefaultIcon" /ve /t REG_SZ /d "%ICON%" /f >> "%LOG%" 2>&1
)

echo reading back: >> "%LOG%"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons" /s >> "%LOG%" 2>&1
exit /b 0
