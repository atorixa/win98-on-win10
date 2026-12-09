<#
  08-ShellFixes.ps1  —  make the shell use classic Win32 surfaces
  -------------------------------------------------------------
  The Classic theme only paints Win32 controls. Windows 10/11 routes two
  hot surfaces through XAML (DirectUI) instead:

    1. Context menus (right click anywhere)  -> blank white column with
       stray submenu arrows under Classic theme.
    2. Alt+Tab task switcher                 -> never appears.

  Both have supported fall-backs that Microsoft left in:

    1. Empty InprocServer32 for the XAML context-menu CLSID
       {86ca1aa0-34aa-4e8b-a509-50c905bae2a2}  -> classic Win32 context menu.
    2. HKCU\...\Explorer\AltTabSettings = 1   -> classic Alt+Tab switcher.

  No files touched, no injection, no admin. Reversible with -Undo.

  Usage:
    pwsh 08-ShellFixes.ps1
    pwsh 08-ShellFixes.ps1 -Undo
#>

[CmdletBinding()]
param(
    [switch]$Undo,
    [switch]$NoRestartExplorer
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

$ctxClsid = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'
$altTab   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'

if ($Undo) {
    if (Test-Path $ctxClsid) { Remove-Item $ctxClsid -Recurse -Force; Say 'Removed XAML context-menu override' 'Yellow' }
    $v = (Get-ItemProperty $altTab -ErrorAction SilentlyContinue).AltTabSettings
    if ($null -ne $v) { Remove-ItemProperty -Path $altTab -Name 'AltTabSettings' -Force; Say 'Removed AltTabSettings' 'Yellow' }
    Say '=== DONE (Undo) ===' 'Cyan'
    if (-not $NoRestartExplorer) {
        Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
        Start-Sleep -Seconds 3
        if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    }
    exit
}

# 1. classic Win32 context menus
if (-not (Test-Path $ctxClsid)) { New-Item -Path $ctxClsid -Force | Out-Null }
Set-ItemProperty -Path $ctxClsid -Name '(default)' -Value '' -Type String -Force
$check = (Get-ItemProperty $ctxClsid).'(default)'
Say "Context menu override written (default value = '$check')" 'Green'

# 2. classic Alt+Tab
New-ItemProperty -Path $altTab -Name 'AltTabSettings' -Value 1 -PropertyType DWord -Force | Out-Null
Say "AltTabSettings = $((Get-ItemProperty $altTab).AltTabSettings)" 'Green'

if (-not $NoRestartExplorer) {
    Say 'Restarting Explorer to apply...'
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 3
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    Start-Sleep -Seconds 2
    $p = Get-Process explorer -ErrorAction SilentlyContinue
    if ($p) { Say "Explorer restarted (PID $($p.Id))" 'Green' } else { Say 'Explorer did not come back' 'Red' }
}

Say '=== DONE ===' 'Cyan'
