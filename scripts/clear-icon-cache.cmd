@echo off
setlocal
set LOG=%~dp0..\logs\icon-cache.log
if not exist "%~dp0..\logs" mkdir "%~dp0..\logs"
echo ===== %DATE% %TIME% ===== > "%LOG%"

echo killing explorer... >> "%LOG%"
taskkill /f /im explorer.exe >> "%LOG%" 2>&1
timeout /t 3 /nobreak >nul

echo deleting icon caches... >> "%LOG%"
del /f /q "%LOCALAPPDATA%\IconCache.db" >> "%LOG%" 2>&1
del /f /q "%LOCALAPPDATA%\Microsoft\Windows\Explorer\iconcache_*.db" >> "%LOG%" 2>&1
del /f /q "%LOCALAPPDATA%\Microsoft\Windows\Explorer\thumbcache_*.db" >> "%LOG%" 2>&1

echo remaining cache files: >> "%LOG%"
dir "%LOCALAPPDATA%\Microsoft\Windows\Explorer\*.db" >> "%LOG%" 2>&1
exit /b 0
