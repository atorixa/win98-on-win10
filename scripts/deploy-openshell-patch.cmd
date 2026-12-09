@echo off
setlocal
set LOG=%~dp0..\logs\deploy-openshell.log
if not exist "%~dp0..\logs" mkdir "%~dp0..\logs"
set SRC=%~dp0..\src\Open-Shell-Menu\build\bin\Release64
set DST=C:\Program Files\Open-Shell

echo ===== %DATE% %TIME% restart-explorer deploy ===== > "%LOG%"

echo killing explorer... >> "%LOG%"
taskkill /f /im explorer.exe >> "%LOG%" 2>&1
timeout /t 3 /nobreak >nul

echo copying dll... >> "%LOG%"
copy /Y "%SRC%\StartMenuDLL.dll" "%DST%\StartMenuDLL.dll" >> "%LOG%" 2>&1
echo copy errorlevel=%ERRORLEVEL% >> "%LOG%"

dir "%DST%\StartMenuDLL.dll" >> "%LOG%" 2>&1
exit /b 0
