<#
  10-Win98Tweaks.ps1  —  registry bits required by Classic Theme
  --------------------------------------------------------------
  From the official classic-theme-enable guide, plus the two fixes for
  surfaces that stay broken under Classic theme:

    1. AltTabSettings = 1        classic Win32 Alt+Tab (the XAML one dies)
    2. DefaultColors\Standard    renamed away, otherwise the colour scheme
                                 resets every time you visit Ctrl+Alt+Del
    3. UserPreferencesMask       3D borders on menus
    4. taskmgr.exe -> procexp64  modern Task Manager crashes under Classic

  Everything is exported/backed up before being changed.
  Undo:  -Undo
#>

[CmdletBinding()]
param([switch]$Undo, [switch]$AlreadyElevated)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$Bak = Join-Path $Root "backup\tweaks-$Stamp"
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
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($Undo) { $argList += '-Undo' }
    $argList += '-AlreadyElevated'
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs -ArgumentList $argList -Wait
    exit
}

$explorerKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
$desktopKey  = 'HKCU:\Control Panel\Desktop'
$defaultCol  = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\DefaultColors'
$ifeo        = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe'
$procExp = (Join-Path $env:LOCALAPPDATA 'Programs\ProcExp\procexp64.exe')
if ($Undo) {
    Say '--- undoing tweaks ---' 'Cyan'

    Remove-ItemProperty -Path $explorerKey -Name 'AltTabSettings' -Force -ErrorAction SilentlyContinue
    Say 'AltTabSettings removed (back to modern switcher)'

    if (Test-Path $ifeo) {
        Remove-ItemProperty -Path $ifeo -Name 'Debugger' -Force -ErrorAction SilentlyContinue
        Say 'taskmgr IFEO removed'
    }

    # restore DefaultColors\Standard
    $restored = Get-ChildItem (Join-Path $Root 'backup') -Directory -Filter 'tweaks-*' -ErrorAction SilentlyContinue |
                Sort-Object Name -Descending | Select-Object -First 1
    if ($restored) {
        $reg = Join-Path $restored.FullName 'DefaultColors.reg'
        if (Test-Path $reg) {
            & reg.exe import $reg | Out-Null
            if ($LASTEXITCODE -eq 0) { Say "DefaultColors restored from $reg" 'Green' } else { Say 'DefaultColors import failed' 'Red' }
        } else { Say 'no DefaultColors.reg in backup' 'Yellow' }
    } else { Say 'no tweaks backup found' 'Yellow' }

    Say '=== DONE (Undo) ===' 'Cyan'
    exit
}

Say '=== APPLYING CLASSIC THEME TWEAKS ===' 'Cyan'

# The backup folder is created only on the forward path: creating it before the
# undo branch made -Undo pick an empty folder and skip the DefaultColors restore.
New-Item -ItemType Directory -Path $Bak -Force | Out-Null

# ---------------------------------------------------------------- 1. Alt+Tab
Set-ItemProperty -Path $explorerKey -Name 'AltTabSettings' -Value 1 -Type DWord -Force
Say "AltTabSettings = $((Get-ItemProperty $explorerKey).AltTabSettings)" 'Green'

# ---------------------------------------------------------------- 2. DefaultColors
if (Test-Path $defaultCol) {
    & reg.exe export 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\DefaultColors' (Join-Path $Bak 'DefaultColors.reg') /y | Out-Null
    if ($LASTEXITCODE -eq 0) { Say "DefaultColors exported -> $Bak\DefaultColors.reg" 'Green' }

    $src = Get-ItemProperty $defaultCol -ErrorAction SilentlyContinue
    $srcSub = Get-ChildItem $defaultCol -ErrorAction SilentlyContinue
    if ($srcSub) {
        foreach ($sub in $srcSub) {
            # Never touch the *copy* made by an earlier run: without this, a second
            # run turned Standard_orig into Standard_orig_orig and deleted the only
            # pristine copy, which broke the rollback.
            if ($sub.PSChildName -like '*_orig') { continue }

            $newName = "$($sub.PSChildName)_orig"
            if (-not (Test-Path (Join-Path $defaultCol $newName))) {
                Copy-Item $sub.PSPath (Join-Path $defaultCol $newName) -Recurse -Force
                Say "copied DefaultColors\$($sub.PSChildName) -> $newName" 'Green'
            }
            Remove-Item $sub.PSPath -Recurse -Force
            Say "removed DefaultColors\$($sub.PSChildName) (prevents colour reset on Ctrl+Alt+Del)" 'Yellow'
        }
    }
} else {
    Say 'DefaultColors key not present - nothing to rename' 'DarkGray'
}

# ---------------------------------------------------------------- 3. 3D menu borders
$mask = [byte[]](0x9E,0x1E,0x05,0x80,0x12,0x01,0x00,0x00)
Set-ItemProperty -Path $desktopKey -Name 'UserPreferencesMask' -Value $mask -Type Binary -Force
$now = (Get-ItemProperty $desktopKey).UserPreferencesMask
Say ("UserPreferencesMask = " + (($now | ForEach-Object { '{0:X2}' -f $_ }) -join ',')) 'Green'

# ---------------------------------------------------------------- 4. Task Manager
if (Test-Path $procExp) {
    if (-not (Test-Path $ifeo)) { New-Item -Path $ifeo -Force | Out-Null }
    Set-ItemProperty -Path $ifeo -Name 'Debugger' -Value "`"$procExp`"" -Type String -Force
    Say "taskmgr.exe -> $procExp" 'Green'
} else {
    Say 'Process Explorer not found, Task Manager left alone' 'Red'
}

# ---------------------------------------------------------------- restart explorer
Say 'Restarting Explorer...'
Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 3
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
Start-Sleep -Seconds 2
$p = Get-Process explorer -ErrorAction SilentlyContinue
if ($p) { Say "Explorer restarted (PID $($p.Id))" 'Green' } else { Say 'Explorer did not come back' 'Red' }

Say '=== DONE ===' 'Cyan'
