@echo off
setlocal
set LOG=C:\Users\atorixa\Win98Mod\logs\driveicons.log
set ICON=C:\Users\atorixa\Win98Mod\state\ico-dib\hdd.ico

echo ===== %DATE% %TIME% ===== > "%LOG%"
echo icon: %ICON% >> "%LOG%"

echo writing HKLM DriveIcons... >> "%LOG%"
for %%D in (C D E F G) do (
  reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons\%%D\DefaultIcon" /ve /t REG_SZ /d "%ICON%" /f >> "%LOG%" 2>&1
)

echo reading back: >> "%LOG%"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons" /s >> "%LOG%" 2>&1
exit /b 0
