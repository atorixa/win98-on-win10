<#
  07-TaskManager.ps1  —  replace Task Manager with Process Explorer
  ---------------------------------------------------------------
  The modern Task Manager cannot render without a visual style and
  silently fails to open under the Classic theme. Process Explorer is
  a native Win32 app and works fine.

  Method: an Image File Execution Options "Debugger" entry for taskmgr.exe.
  Anything that launches taskmgr.exe (Ctrl+Shift+Esc, Win+X, right-click
  taskbar) starts procexp64.exe instead. Fully reversible: -Remove.

  Usage:
    pwsh 07-TaskManager.ps1
    pwsh 07-TaskManager.ps1 -Remove
#>

[CmdletBinding()]
param(
    [switch]$Remove,
    [switch]$AlreadyElevated
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$LogFile = Join-Path $Root 'logs\fixes.log'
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
    Write-Host 'Elevating...' -ForegroundColor Yellow
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($Remove) { $argList += '-Remove' }
    $argList += '-AlreadyElevated'
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs -ArgumentList $argList -Wait
    exit
}

$procExp = (Join-Path $env:LOCALAPPDATA 'Programs\ProcExp\procexp64.exe')
$ifeo    = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe'

if ($Remove) {
    if (Test-Path $ifeo) {
        $val = (Get-ItemProperty $ifeo -ErrorAction SilentlyContinue).Debugger
        if ($val) {
            Remove-ItemProperty -Path $ifeo -Name 'Debugger' -Force
            Say "Removed IFEO debugger for taskmgr.exe (was: $val)" 'Green'
        } else {
            Say 'IFEO key present but no Debugger value' 'Yellow'
        }
        $left = (Get-ItemProperty $ifeo -ErrorAction SilentlyContinue).PSObject.Properties |
                Where-Object { $_.Name -notlike 'PS*' }
        if (-not $left) {
            Remove-Item $ifeo -Force
            Say 'IFEO key removed entirely' 'Green'
        }
    } else {
        Say 'IFEO key not present - nothing to remove' 'Yellow'
    }
    Say '=== DONE (Remove) ===' 'Cyan'
    exit
}

if (-not (Test-Path $procExp)) { Say "procexp64.exe not found at $procExp" 'Red'; exit 1 }

if (-not (Test-Path $ifeo)) { New-Item -Path $ifeo -Force | Out-Null }
Set-ItemProperty -Path $ifeo -Name 'Debugger' -Value "`"$procExp`"" -Type String -Force
Say "taskmgr.exe -> $procExp" 'Green'

$check = (Get-ItemProperty $ifeo).Debugger
Say "Verify: $check"

Say '=== DONE ===' 'Cyan'
