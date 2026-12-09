@echo off
setlocal
set LOG=%~dp0..\logs\hklm-shellicons.log
if not exist "%~dp0..\logs" mkdir "%~dp0..\logs"
echo ===== %DATE% %TIME% ===== > "%LOG%"
set SRC=%~dp0..\state\ico-dib
set KEY=HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons

echo writing HKLM Shell Icons... >> "%LOG%"
reg add "%KEY%" /v 3 /t REG_SZ /d "%SRC%\folder_closed.ico" /f >> "%LOG%" 2>&1
reg add "%KEY%" /v 0 /t REG_SZ /d "%SRC%\document.ico" /f >> "%LOG%" 2>&1
reg add "%KEY%" /v 1 /t REG_SZ /d "%SRC%\document.ico" /f >> "%LOG%" 2>&1
reg add "%KEY%" /v 2 /t REG_SZ /d "%SRC%\exe.ico" /f >> "%LOG%" 2>&1
reg add "%KEY%" /v 6 /t REG_SZ /d "%SRC%\floppy.ico" /f >> "%LOG%" 2>&1
reg add "%KEY%" /v 8 /t REG_SZ /d "%SRC%\hdd.ico" /f >> "%LOG%" 2>&1
reg add "%KEY%" /v 9 /t REG_SZ /d "%SRC%\network.ico" /f >> "%LOG%" 2>&1
reg add "%KEY%" /v 10 /t REG_SZ /d "%SRC%\cdrom.ico" /f >> "%LOG%" 2>&1
reg add "%KEY%" /v 11 /t REG_SZ /d "%SRC%\hdd.ico" /f >> "%LOG%" 2>&1

echo reading back: >> "%LOG%"
reg query "%KEY%" >> "%LOG%" 2>&1

echo killing explorer... >> "%LOG%"
taskkill /f /im explorer.exe >> "%LOG%" 2>&1
exit /b 0
