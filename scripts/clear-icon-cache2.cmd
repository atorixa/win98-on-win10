@echo off
setlocal
set LOG=C:\Users\atorixa\Win98Mod\logs\icon-cache2.log
echo ===== %DATE% %TIME% ===== > "%LOG%"

echo killing explorer and shell hosts... >> "%LOG%"
taskkill /f /im explorer.exe >> "%LOG%" 2>&1
taskkill /f /im ShellExperienceHost.exe >> "%LOG%" 2>&1
taskkill /f /im StartMenuExperienceHost.exe >> "%LOG%" 2>&1
taskkill /f /im SearchApp.exe >> "%LOG%" 2>&1
timeout /t 8 /nobreak >nul

echo deleting caches... >> "%LOG%"
del /f /q "%LOCALAPPDATA%\Microsoft\Windows\Explorer\iconcache_*.db" >> "%LOG%" 2>&1
del /f /q "%LOCALAPPDATA%\Microsoft\Windows\Explorer\thumbcache_*.db" >> "%LOG%" 2>&1

echo verifying... >> "%LOG%"
if exist "%LOCALAPPDATA%\Microsoft\Windows\Explorer\iconcache_32.db" (
  echo STILL EXISTS >> "%LOG%"
) else (
  echo iconcache deleted OK >> "%LOG%"
)
dir "%LOCALAPPDATA%\Microsoft\Windows\Explorer\*.db" >> "%LOG%" 2>&1
exit /b 0
