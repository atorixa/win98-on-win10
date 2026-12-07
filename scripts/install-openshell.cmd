@echo off
setlocal
"%~dp0..\installers\OpenShellSetup_4_4_198.exe" /quiet /norestart
echo EXITCODE=%ERRORLEVEL%
