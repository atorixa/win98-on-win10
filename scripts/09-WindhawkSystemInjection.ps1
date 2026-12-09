<#
  09-WindhawkSystemInjection.ps1
  ------------------------------
  classic-theme-enable hooks Winlogon.exe, which is a critical process.
  Windhawk refuses to inject into critical processes unless told to.

  Sets HKLM\SOFTWARE\Windhawk\Engine\Settings\InjectIntoCriticalProcesses = 1
  and restarts the Windhawk service so the engine picks it up.

  Usage:  pwsh 09-WindhawkSystemInjection.ps1
          pwsh 09-WindhawkSystemInjection.ps1 -Disable
#>

[CmdletBinding()]
param([switch]$Disable, [switch]$AlreadyElevated)

$ErrorActionPreference = 'Stop'
$LogFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'logs\fixes.log'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null
function Say {
    param([string]$Message, [string]$Color = 'Gray')
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message
    Add-Content -Path $LogFile -Value $line
    Write-Host $line -ForegroundColor $Color
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($AlreadyElevated) { throw 'Elevation failed.' }
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($Disable) { $argList += '-Disable' }
    $argList += '-AlreadyElevated'
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs -ArgumentList $argList -Wait
    exit
}

$key = 'HKLM:\SOFTWARE\Windhawk\Engine\Settings'
if (-not (Test-Path $key)) { Say "Windhawk settings key missing: $key" 'Red'; exit 1 }

$value = if ($Disable) { 0 } else { 1 }
Set-ItemProperty -Path $key -Name 'InjectIntoCriticalProcesses' -Value $value -Type DWord -Force
Say "InjectIntoCriticalProcesses = $((Get-ItemProperty $key).InjectIntoCriticalProcesses)" 'Green'

Say 'Restarting Windhawk service...'
try {
    Restart-Service -Name 'Windhawk' -Force -ErrorAction Stop
    Start-Sleep -Seconds 3
    $svc = Get-Service Windhawk
    Say "Windhawk service: $($svc.Status)" 'Green'
} catch {
    Say "Service restart failed: $($_.Exception.Message)" 'Red'
}

# make sure the UI process is alive too
if (-not (Get-Process windhawk -ErrorAction SilentlyContinue)) {
    Start-Process 'C:\Program Files\Windhawk\windhawk.exe' -ArgumentList '-tray-only'
    Say 'Windhawk UI restarted in tray' 'Yellow'
}

Say '=== DONE ===' 'Cyan'
