@echo off
setlocal EnableExtensions
title Open-Shell patch - verify

set "DST=%ProgramFiles%\Open-Shell"
set "DLL=%DST%\StartMenuDLL.dll"
set "EXPECTED=77D3F8FB90CA6E754D3F9890E3A8DCD86F0CDD1C845F1260D8DE65F675DA1490"

echo.
if not exist "%DLL%" (
    echo [X] No StartMenuDLL.dll in %DST%
    goto :end
)

set "HASH="
for /f "delims=" %%h in ('certutil -hashfile "%DLL%" SHA256 ^| findstr /r /c:"^[0-9a-f][0-9a-f]*$"') do set "HASH=%%h"

echo  Installed: %DLL%
echo  SHA256   : %HASH%
echo.

if /i "%HASH%"=="%EXPECTED%" (
    echo  [+] This is the patched build from the release.
) else (
    echo  [i] Not the release build - could be stock 4.4.198, a local build,
    echo      or a newer Open-Shell. Compare with the file in the archive.
)

:end
echo.
pause
exit /b 0
