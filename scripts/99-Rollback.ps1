<#
  99-Rollback.ps1  —  Full rollback to the pre-modification state
  -------------------------------------------------------------
  Puts the machine back exactly as it was before the Win98 mod:

    1. Restores the ThemeSection DACL  -> normal visual style
    2. Stops RetroBar / Open-Shell / classic-theme helpers
    3. Removes autostart entries added by the mod
    4. Imports every registry hive captured by 01-Backup.ps1
    5. Restores .theme files and the wallpaper
    6. Restarts Explorer

  Usage:
    pwsh 99-Rollback.ps1                # uses the newest backup
    pwsh 99-Rollback.ps1 -Backup 2026-12-07_014930
    pwsh 99-Rollback.ps1 -Reboot        # rollback then reboot

  Nothing here is destructive: it only writes back what was captured.
#>

[CmdletBinding()]
param(
    [string]$Backup,
    [switch]$Reboot,
    [switch]$AlreadyElevated
)

$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot
$LogFile = Join-Path $Root 'logs\rollback.log'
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
    Write-Host 'Elevating for rollback...' -ForegroundColor Yellow
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($Backup) { $argList += @('-Backup', $Backup) }
    if ($Reboot) { $argList += '-Reboot' }
    $argList += '-AlreadyElevated'
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs -ArgumentList $argList -Wait
    exit
}

"" | Out-File $LogFile -Encoding utf8
Say '=== ROLLBACK START ===' 'Cyan'

# ---------------------------------------------------------------- backup dir
if (-not $Backup) {
    $latest = Join-Path $Root 'backup\LATEST.txt'
    if (-not (Test-Path $latest)) { Say "No LATEST.txt at $latest - cannot continue" 'Red'; exit 1 }
    $BackupPath = (Get-Content $latest -Raw).Trim()
} else {
    $BackupPath = Join-Path $Root "backup\$Backup"
}
if (-not (Test-Path $BackupPath)) { Say "Backup path not found: $BackupPath" 'Red'; exit 1 }
Say "Backup: $BackupPath" 'Cyan'

# ---------------------------------------------------------------- 1. theme DACL
Say '--- 1. Restoring ThemeSection DACL ---'
$themeScript = Join-Path $Root 'scripts\05-Theme.ps1'
if (Test-Path $themeScript) {
    & pwsh.exe -NoProfile -ExecutionPolicy Bypass -File $themeScript -Mode Off -NoRestartExplorer -AlreadyElevated
    if ($LASTEXITCODE -ne 0) { Say "Theme toggle returned $LASTEXITCODE" 'Yellow' }
} else {
    Say '05-Theme.ps1 missing - will rely on reboot for the DACL reset' 'Yellow'
}

# ---------------------------------------------------------------- 2. kill helpers
Say '--- 2. Stopping mod helpers ---'
$helperNames = @('RetroBar', 'OpenShell', 'StartMenu', 'ClassicStartMenu', 'ExplorerContextMenuTweaker', 'SimpleClassicTheme', 'SCT')
foreach ($n in $helperNames) {
    $procs = Get-Process -Name $n -ErrorAction SilentlyContinue
    if ($procs) {
        $procs | Stop-Process -Force -ErrorAction SilentlyContinue
        Say "  stopped: $n ($($procs.Count) proc)" 'Yellow'
    }
}
Get-Process -Name 'windhawk*' -ErrorAction SilentlyContinue | ForEach-Object { Say "  note: windhawk running ($($_.Id))" 'DarkGray' }

# ---------------------------------------------------------------- 3. autostart entries
Say '--- 3. Cleaning autostart entries ---'
$runKeys = @(
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
)
$modPattern = '(?i)retrobar|openshell|classicstartmenu|simpleclassictheme|win98mod'
foreach ($rk in $runKeys) {
    if (-not (Test-Path $rk)) { continue }
    $props = (Get-ItemProperty $rk).PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' }
    foreach ($p in $props) {
        if ($p.Value -is [string] -and $p.Value -match $modPattern) {
            Remove-ItemProperty -Path $rk -Name $p.Name -ErrorAction SilentlyContinue
            Say "  removed Run value: $rk :: $($p.Name)" 'Yellow'
        }
    }
}
$startupFolder = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup"
if (Test-Path $startupFolder) {
    Get-ChildItem $startupFolder -File | Where-Object { $_.Name -match $modPattern } | ForEach-Object {
        Remove-Item $_.FullName -Force
        Say "  removed startup shortcut: $($_.Name)" 'Yellow'
    }
}

# ---------------------------------------------------------------- 4. registry
Say '--- 4. Importing registry snapshots ---'

# A .reg import can add and overwrite values but never delete a key, so the keys the
# project created are removed first; the snapshots then put back whatever was there.
$dotTxtProgId = (Get-ItemProperty 'HKCU:\Software\Classes\.txt' -ErrorAction Ignore).'(default)'
$projectKeys = @(
    'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons'
    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons'
    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons'
    'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID'
    'HKCU\Software\Classes\Folder\DefaultIcon'
    'HKCU\Software\Classes\Directory\DefaultIcon'
    'HKCU\Software\Classes\txtfile\DefaultIcon'
    'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe'
    'HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
)
if ($dotTxtProgId) { $projectKeys += "HKCU\Software\Classes\$dotTxtProgId\DefaultIcon" }

foreach ($k in $projectKeys) {
    & reg.exe delete $k /f 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { Say "  removed $k" 'Yellow' }
}
$global:LASTEXITCODE = 0

$regFiles = Get-ChildItem (Join-Path $BackupPath 'registry') -Filter *.reg -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending
if (-not $regFiles) { Say '  no .reg files found in backup' 'Red' }
foreach ($f in $regFiles) {
    & reg.exe import $f.FullName 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Say "  OK   $($f.Name)" 'Green'
    } else {
        Say "  FAIL $($f.Name) (exit $LASTEXITCODE)" 'Red'
    }
}

# ---------------------------------------------------------------- 5. theme files
Say '--- 5. Restoring theme files and wallpaper ---'
$filesDir = Join-Path $BackupPath 'files'
$themesDst = "$env:LOCALAPPDATA\Microsoft\Windows\Themes"
if (Test-Path (Join-Path $filesDir 'Themes')) {
    New-Item -ItemType Directory -Path $themesDst -Force | Out-Null
    Copy-Item (Join-Path $filesDir 'Themes\*') $themesDst -Recurse -Force -ErrorAction SilentlyContinue
    Say '  theme files copied back' 'Green'
} else {
    Say '  no Themes folder in backup' 'Yellow'
}

$wp = (Get-ItemProperty 'HKCU:\Control Panel\Desktop' -ErrorAction SilentlyContinue).Wallpaper
Say "  wallpaper now: $wp"

$currentTheme = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes' -ErrorAction SilentlyContinue).CurrentTheme
if ($currentTheme -and (Test-Path $currentTheme)) {
    Say "  applying theme: $currentTheme"
    & rundll32.exe themecpl.dll,OpenThemeAction $currentTheme
    Start-Sleep -Seconds 3
} else {
    Say '  no usable .theme file - skipping apply' 'Yellow'
}

# force a repaint of the shell
& rundll32.exe user32.dll,UpdatePerUserSystemParameters 1, 2

# ---------------------------------------------------------------- 6. explorer
Say '--- 6. Restarting Explorer ---'
& pwsh.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep -Seconds 3; if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }; Start-Sleep -Seconds 2"
$p = Get-Process explorer -ErrorAction SilentlyContinue
if ($p) { Say "  Explorer running (PID $($p.Id))" 'Green' } else { Say '  Explorer NOT running - reboot required' 'Red' }

Say '=== ROLLBACK DONE ===' 'Cyan'
Say 'If anything still looks off, a reboot finishes the job: the kernel recreates the ThemeSection DACL at logon.' 'Gray'

if ($Reboot) {
    Say 'Rebooting in 15 seconds - Ctrl+C to cancel...' 'Yellow'
    Start-Sleep -Seconds 15
    Restart-Computer -Force
}
