@echo off
reg import "C:\Users\atorixa\Win98Mod\logs\drive-c.reg"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons\C\DefaultIcon"
exit /b 0