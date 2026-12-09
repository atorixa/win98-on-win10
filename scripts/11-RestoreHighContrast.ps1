<#
  11-RestoreHighContrast.ps1
  --------------------------
  Only DefaultColors\Standard has to be renamed for the Classic theme.
  HighContrast was renamed by mistake in 10-Win98Tweaks.ps1 and has to go
  back, otherwise the High Contrast colour schemes lose their definitions.

  The Themes keys are owned by TrustedInstaller, so this needs elevation.
#>

[CmdletBinding()]
param([switch]$AlreadyElevated)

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
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs `
        -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$PSCommandPath`"",'-AlreadyElevated') -Wait
    exit
}

$dc  = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\DefaultColors'
$src = "$dc\HighContrast_orig"
$dst = "$dc\HighContrast"

& reg.exe query $src | Out-Null
if ($LASTEXITCODE -ne 0) { Say 'HighContrast_orig not present - nothing to do' 'Green'; exit 0 }

& reg.exe copy $src $dst /s /f | Out-Null
if ($LASTEXITCODE -ne 0) { Say "reg copy failed (exit $LASTEXITCODE)" 'Red'; exit 1 }
Say "copied HighContrast_orig -> HighContrast" 'Green'

& reg.exe delete $src /f | Out-Null
if ($LASTEXITCODE -eq 0) { Say 'removed HighContrast_orig' 'Green' } else { Say 'could not delete HighContrast_orig' 'Yellow' }

Say '--- DefaultColors now contains ---'
& reg.exe query $dc
Say '=== DONE ===' 'Cyan'
