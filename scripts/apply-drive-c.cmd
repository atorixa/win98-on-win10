@echo off
reg import "%~dp0..\logs\drive-c.reg"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons\C\DefaultIcon"
exit /b 0