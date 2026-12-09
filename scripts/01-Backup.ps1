<#
  01-Backup.ps1  —  Full pre-modification snapshot
  ------------------------------------------------
  Creates a timestamped backup folder with:
    * registry exports (Control Panel, Themes, Explorer, Run, Policies, fonts, sounds)
    * copy of current .theme files, wallpaper, cursor settings
    * scheduled tasks dump, startup folder listing, installed apps list
    * a System Restore checkpoint (if System Protection is available)
    * manifest.json with OS build + file hashes

  Self-elevates. Writes everything to <repository>\backup\<timestamp>\
  Log: <repository>\logs\backup.log
  The repository folder is taken from the script location, so it can live anywhere.
#>

[CmdletBinding()]
param(
    [switch]$NoRestorePoint,
    [switch]$AlreadyElevated
)

$ErrorActionPreference = 'Continue'

# ---------------------------------------------------------------- self-elevate
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($AlreadyElevated) { throw 'Elevation failed, still not admin.' }
    Write-Host 'Not elevated - requesting UAC...' -ForegroundColor Yellow
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($NoRestorePoint) { $argList += '-NoRestorePoint' }
    $argList += '-AlreadyElevated'
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs -ArgumentList $argList -Wait
    exit
}

# ---------------------------------------------------------------- setup
$Root = Split-Path -Parent $PSScriptRoot
$Stamp   = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$Dest    = Join-Path $Root "backup\$Stamp"
$LogFile = Join-Path $Root 'logs\backup.log'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null

New-Item -ItemType Directory -Path $Dest -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $Dest 'registry') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $Dest 'files') -Force | Out-Null

function Say {
    param([string]$Message, [string]$Color = 'Gray')
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message
    Add-Content -Path $LogFile -Value $line
    Write-Host $line -ForegroundColor $Color
}

"" | Out-File $LogFile -Encoding utf8
Say "=== BACKUP START ===" 'Cyan'
Say "Dest: $Dest"
Say "Elevated: $($principal.IsInRole('Administrators'))"

$results = [ordered]@{}
$errors  = New-Object System.Collections.Generic.List[string]

# ---------------------------------------------------------------- OS info
$os   = Get-CimInstance Win32_OperatingSystem
$cv   = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$osInfo = [ordered]@{
    Caption        = $os.Caption
    Version        = $os.Version
    Build          = "$($cv.CurrentBuild).$($cv.UBR)"
    DisplayVersion = $cv.DisplayVersion
    Arch           = $os.OSArchitecture
    BackupTime     = (Get-Date).ToString('o')
}
Say ("OS: {0} {1} build {2}" -f $osInfo.Caption, $osInfo.DisplayVersion, $osInfo.Build)

# ---------------------------------------------------------------- registry exports
# HKCU\Control Panel wholesale covers Colors, Desktop, Cursors, Appearance, WindowMetrics.
$regKeys = @(
    @{ Hive = 'HKCU'; Key = 'Control Panel';                            Name = 'HKCU_ControlPanel' },
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows\CurrentVersion\Themes';       Name = 'HKCU_Themes' },
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows\DWM';                          Name = 'HKCU_DWM' },
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'HKCU_ExplorerAdvanced' },
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Wallpapers'; Name = 'HKCU_Wallpapers' },
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows\CurrentVersion\Run';           Name = 'HKCU_Run' },
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows\CurrentVersion\Policies';      Name = 'HKCU_Policies' },
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows NT\CurrentVersion\FontSubstitutes'; Name = 'HKCU_FontSubstitutes' },
    @{ Hive = 'HKCU'; Key = 'AppEvents\Schemes';                                       Name = 'HKCU_SoundSchemes' },
    @{ Hive = 'HKCU'; Key = 'Software\OpenShell';                                      Name = 'HKCU_OpenShell' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Themes';        Name = 'HKLM_Themes' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Policies';      Name = 'HKLM_Policies' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon';   Name = 'HKLM_Winlogon' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run';           Name = 'HKLM_Run' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Name = 'HKLM_Run32' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\FontSubstitutes'; Name = 'HKLM_FontSubstitutes' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts';      Name = 'HKLM_Fonts' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'HKLM_ExplorerAdvanced' },
    # Everything the project writes outside Control Panel. Without these the rollback
    # could not put back the icon keys and the Task Manager redirect.
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons'; Name = 'HKCU_ShellIcons' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons';   Name = 'HKLM_ShellIcons' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons';    Name = 'HKLM_DriveIcons' },
    @{ Hive = 'HKCU'; Key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID';         Name = 'HKCU_ExplorerCLSID' },
    @{ Hive = 'HKCU'; Key = 'Software\Classes\Folder';    Name = 'HKCU_ClassFolder' },
    @{ Hive = 'HKCU'; Key = 'Software\Classes\Directory'; Name = 'HKCU_ClassDirectory' },
    @{ Hive = 'HKCU'; Key = 'Software\Classes\txtfile';   Name = 'HKCU_ClassTxtfile' },
    @{ Hive = 'HKCU'; Key = 'Software\Classes\.txt';      Name = 'HKCU_ClassDotTxt' },
    @{ Hive = 'HKLM'; Key = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe'; Name = 'HKLM_IFEOTaskmgr' }
)

$exported = @()
foreach ($k in $regKeys) {
    $full = "$($k.Hive)\$($k.Key)"
    $file = Join-Path (Join-Path $Dest 'registry') ($k.Name + '.reg')
    $probe = switch ($k.Hive) {
        'HKCU' { "HKCU:\$($k.Key)" }
        'HKLM' { "HKLM:\$($k.Key)" }
    }
    if (-not (Test-Path -LiteralPath $probe)) {
        Say ("SKIP  {0} (does not exist)" -f $full) 'DarkGray'
        continue
    }
    & reg.exe export $full $file /y 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0 -and (Test-Path $file)) {
        $size = (Get-Item $file).Length
        Say ("OK    {0,-32} {1,9:N0} bytes" -f $k.Name, $size) 'Green'
        $exported += $k.Name
    } else {
        Say ("FAIL  {0} (reg export exit {1})" -f $full, $LASTEXITCODE) 'Red'
        $errors.Add("reg export failed: $full")
    }
}
$results['registryExports'] = $exported

# ---------------------------------------------------------------- files
function Copy-IfExists {
    param([string]$Source, [string]$TargetDir)
    if (Test-Path -LiteralPath $Source) {
        $item = Get-Item -LiteralPath $Source
        if ($item.PSIsContainer) {
            $target = Join-Path $TargetDir $item.Name
            Copy-Item -LiteralPath $Source -Destination $target -Recurse -Force
        } else {
            Copy-Item -LiteralPath $Source -Destination $TargetDir -Force
        }
        Say ("FILE  {0}" -f $Source) 'Green'
        return $true
    }
    Say ("MISS  {0}" -f $Source) 'DarkGray'
    return $false
}

$filesDir = Join-Path $Dest 'files'
Copy-IfExists "$env:LOCALAPPDATA\Microsoft\Windows\Themes" $filesDir | Out-Null
Copy-IfExists "$env:APPDATA\Microsoft\Windows\Themes" $filesDir | Out-Null

$wallpaper = (Get-ItemProperty 'HKCU:\Control Panel\Desktop' -ErrorAction SilentlyContinue).Wallpaper
if ($wallpaper) {
    Say "Wallpaper in use: $wallpaper"
    Copy-IfExists $wallpaper $filesDir | Out-Null
}
$results['wallpaper'] = $wallpaper

# ---------------------------------------------------------------- misc dumps
$dumpDir = Join-Path $Dest 'dumps'
New-Item -ItemType Directory -Path $dumpDir -Force | Out-Null

& schtasks.exe /query /fo CSV /v | Out-File (Join-Path $dumpDir 'scheduled-tasks.csv') -Encoding utf8
Say 'OK    scheduled tasks dump'

$startupDirs = @(
    "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup",
    "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup"
)
$startup = foreach ($d in $startupDirs) {
    if (Test-Path $d) { Get-ChildItem $d -File | Select-Object @{n='Dir';e={$d}}, Name, Length }
}
$startup | Export-Csv (Join-Path $dumpDir 'startup-folder.csv') -NoTypeInformation -Encoding utf8
Say 'OK    startup folder dump'

$uninstallKeys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
Get-ItemProperty $uninstallKeys -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName } |
    Select-Object DisplayName, DisplayVersion, Publisher, InstallLocation |
    Sort-Object DisplayName |
    Export-Csv (Join-Path $dumpDir 'installed-apps.csv') -NoTypeInformation -Encoding utf8
Say 'OK    installed apps dump'

# ---------------------------------------------------------------- restore point
# NOTE: Checkpoint-Computer / Enable-ComputerRestore only exist in Windows PowerShell 5.1,
# not in PowerShell 7. They are invoked through powershell.exe below.
$srInfo = @{ Attempted = $false; Created = $false; Message = ''; ExistingPoints = 0 }
if (-not $NoRestorePoint) {
    $srInfo.Attempted = $true
    try {
        $srRegPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
        $srReg = Get-ItemProperty -Path $srRegPath -ErrorAction SilentlyContinue

        if ($srReg.DisableSR -eq 1) {
            Say 'System Restore is administratively disabled (DisableSR=1) - skipping checkpoint' 'Yellow'
            $srInfo.Message = 'System Restore disabled by policy'
        } else {
            $origFreq = $srReg.SystemRestorePointCreationFrequency
            if ($null -eq $origFreq) { $origFreq = -1 }
            Set-ItemProperty -Path $srRegPath -Name 'SystemRestorePointCreationFrequency' -Value 0 -Type DWord -ErrorAction Stop

            # Enable System Protection on C: (no-op if already enabled) and take the checkpoint.
            $psCommand = @'
$ErrorActionPreference = 'Stop'
try { Enable-ComputerRestore -Drive 'C:\' } catch { Write-Output "enable-warn: $($_.Exception.Message)" }
$before = @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue).Count
Write-Output "existing-points: $before"
Checkpoint-Computer -Description 'Pre-Win98Mod' -RestorePointType 'MODIFY_SETTINGS'
$after = @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue).Count
Write-Output "after-points: $after"
'@
            $psOut = & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $psCommand 2>&1
            foreach ($line in $psOut) { Say ("  ps51| $line") 'DarkGray' }

            $afterLine = $psOut | Where-Object { $_ -match '^after-points:\s*(\d+)' } | Select-Object -First 1
            if ($afterLine -and [int]([regex]::Match($afterLine, '\d+').Value) -gt 0) {
                $srInfo.Created = $true
                $srInfo.Message = 'Checkpoint created'
                $srInfo.ExistingPoints = [int]([regex]::Match($afterLine, '\d+').Value)
                Say 'OK    restore point created' 'Green'
            } else {
                $srInfo.Message = ($psOut -join ' | ')
                Say 'Restore point NOT confirmed - see ps51 log lines above' 'Yellow'
                $errors.Add("restore point unconfirmed: $($srInfo.Message)")
            }

            if ($origFreq -eq -1) {
                Remove-ItemProperty -Path $srRegPath -Name 'SystemRestorePointCreationFrequency' -ErrorAction SilentlyContinue
            } else {
                Set-ItemProperty -Path $srRegPath -Name 'SystemRestorePointCreationFrequency' -Value $origFreq -Type DWord
            }
        }
    } catch {
        $srInfo.Message = $_.Exception.Message
        Say "Restore point failed: $($_.Exception.Message)" 'Yellow'
        $errors.Add("restore point: $($_.Exception.Message)")
    }
} else {
    $srInfo.Message = 'skipped by flag'
}
$results['restorePoint'] = $srInfo

# ---------------------------------------------------------------- manifest
$manifest = [ordered]@{
    os            = $osInfo
    backupPath    = $Dest
    registryFiles = (Get-ChildItem (Join-Path $Dest 'registry') -File | ForEach-Object {
        [ordered]@{ name = $_.Name; bytes = $_.Length; sha256 = (Get-FileHash $_.FullName -Algorithm SHA256).Hash }
    })
    files         = (Get-ChildItem (Join-Path $Dest 'files') -Recurse -File | ForEach-Object {
        [ordered]@{ path = $_.FullName.Replace($Dest + '\', ''); bytes = $_.Length; sha256 = (Get-FileHash $_.FullName -Algorithm SHA256).Hash }
    })
    restorePoint  = $srInfo
    errors        = $errors
}
$manifest | ConvertTo-Json -Depth 6 | Out-File (Join-Path $Dest 'manifest.json') -Encoding utf8

# pointer for later scripts
$Dest | Out-File (Join-Path $Root 'backup\LATEST.txt') -Encoding utf8 -NoNewline
Say "Pointer written: $Root\backup\LATEST.txt"

Say ("=== BACKUP DONE. Errors: {0} ===" -f $errors.Count) 'Cyan'
if ($errors.Count -gt 0) {
    $errors | ForEach-Object { Say "  ! $_" 'Red' }
}

# signal for the calling process
"OK $Dest" | Out-File (Join-Path $Root 'logs\backup.result.txt') -Encoding utf8
