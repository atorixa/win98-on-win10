<#
  Setup.ps1 - install the whole Windows 98 look on this machine.

  Usage (normally):
      pwsh -ExecutionPolicy Bypass -File .\Setup.ps1

  Flags:
      -DryRun     print every step, change nothing
      -SkipMods   skip the Windhawk mod wizard (they are installed by hand)
      -NoRestart  do not restart Explorer at the end
      -Only       run selected stages, comma separated:
                  preflight, paths, backup, windhawk, mods, retrobar,
                  openshell, tools, tweaks, colors, icons, sounds, tray, finish

  The script is idempotent: it checks what is already done and skips it.
  Nothing here is destructive; rollback is scripts\RESET-ALL.ps1 -Yes.
#>

[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$SkipMods,
    [switch]$NoRestart,
    [string[]]$Only = @()
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

# -File hands "-Only paths,backup" over as ONE string, so split it here.
$Only = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

$Stages = 'preflight','paths','backup','windhawk','mods','retrobar','openshell',
          'tools','tweaks','colors','icons','sounds','tray','finish'
if ($Only.Count) {
    $unknown = @($Only | Where-Object { $_ -notin $Stages })
    if ($unknown.Count) {
        Write-Host ''
        Write-Host "  Unknown stage(s): $($unknown -join ', ')" -ForegroundColor Red
        Write-Host "  Valid stages:     $($Stages -join ', ')" -ForegroundColor Gray
        exit 1
    }
}

$Root    = Split-Path -Parent $PSCommandPath
$LogDir  = Join-Path $Root 'logs'
$LogFile = Join-Path $LogDir 'setup.log'
$Tools   = Join-Path $Root 'installers'
$Staging = Join-Path $Root 'staging'
$State   = Join-Path $Root 'state'

if (-not (Test-Path (Join-Path $Root 'scripts\01-Backup.ps1'))) {
    Write-Host ''
    Write-Host '  Setup.ps1 must stay in the repository root, next to scripts\.' -ForegroundColor Red
    Write-Host "  Looked in: $Root\scripts" -ForegroundColor DarkGray
    exit 1
}

$Repo        = 'https://github.com/atorixa/win98-on-win10'
$ReleaseZip  = "$Repo/releases/latest/download/win98-on-win10-startmenu-4.4.198.zip"
$DllHash     = '0E9FAF5F84B03F198088FBCA6BE038A97DD1DCB0685BB5DEE54B8AE9EC1F14C9'

$script:Changes = New-Object System.Collections.Generic.List[string]

# ------------------------------------------------------------------ helpers
function Say {
    param([string]$Message, [string]$Color = 'Gray')
    Write-Host "  $Message" -ForegroundColor $Color
    if (-not $DryRun -and (Test-Path $LogDir)) {
        "{0} {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message | Add-Content -LiteralPath $LogFile
    }
}

function Head {
    param([string]$Id, [string]$Title)
    Write-Host ''
    Write-Host ("=== {0} " -f $Title) -NoNewline -ForegroundColor Cyan
    Write-Host ('-' * [Math]::Max(0, 60 - $Title.Length)) -ForegroundColor DarkCyan
}

function Skipped {
    param([string]$Id)
    return ($Only.Count -gt 0 -and $Only -notcontains $Id)
}

function Note {
    param([string]$Message)
    $script:Changes.Add($Message)
}

function Invoke-Script {
    param([string]$Name, [string[]]$Arguments = @())
    $path = Join-Path $Root "scripts\$Name"
    if (-not (Test-Path $path)) { Say "missing $Name" 'Red'; return 1 }
    Say "run $Name $($Arguments -join ' ')" 'DarkGray'
    if ($DryRun) { return 0 }
    $global:LASTEXITCODE = 0
    & pwsh -NoProfile -ExecutionPolicy Bypass -File $path @Arguments
    $code = $LASTEXITCODE
    if ($null -eq $code) { $code = 0 }
    return $code
}

function Get-File {
    param([string]$Url, [string]$Path)
    if (Test-Path -LiteralPath $Path) {
        if ((Get-Item -LiteralPath $Path).Length -gt 0) {
            Say "cached  $(Split-Path $Path -Leaf)" 'DarkGray'
            return
        }
        # zero-length leftovers from an interrupted download are never valid
        Say "cached file is empty, downloading again: $(Split-Path $Path -Leaf)" 'Yellow'
        Remove-Item -LiteralPath $Path -Force
    }
    Say "download $Url"
    if ($DryRun) { return }

    # Download next to the target and only then move it into place, so a timeout
    # never leaves a half-written file that the next run would happily reuse.
    $partial = "$Path.part"
    if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial -Force }
    Invoke-WebRequest -Uri $Url -OutFile $partial -UseBasicParsing -MaximumRedirection 5
    if (-not (Test-Path -LiteralPath $partial) -or (Get-Item -LiteralPath $partial).Length -eq 0) {
        Say "download produced no data: $Url" 'Red'
        exit 1
    }
    Move-Item -LiteralPath $partial -Destination $Path -Force
    Say "saved   $Path  ($([math]::Round((Get-Item $Path).Length / 1MB, 1)) MB)" 'Green'
}

function Expand-Zip {
    param([string]$Path, [string]$To)
    if ($DryRun) { Say "would extract to $To"; return }
    if (Test-Path -LiteralPath $To) { Remove-Item -LiteralPath $To -Recurse -Force }
    Expand-Archive -LiteralPath $Path -DestinationPath $To -Force
}

function Get-Json {
    param([string]$Url)
    if ($DryRun) { return $null }
    return Invoke-RestMethod -Uri $Url -UseBasicParsing -Headers @{ 'User-Agent' = 'win98-on-win10-setup' }
}

# ------------------------------------------------------------------ elevation
$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin   = ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin -and -not $DryRun) {
    Write-Host ''
    Write-Host '  Administrator rights are needed for a few steps.' -ForegroundColor Yellow
    Write-Host '  Re-launching elevated; accept the prompt.' -ForegroundColor Yellow
    $cliArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($SkipMods)  { $cliArgs += '-SkipMods' }
    if ($NoRestart) { $cliArgs += '-NoRestart' }
    if ($Only.Count) { $cliArgs += @('-Only', ($Only -join ',')) }
    Start-Process -FilePath 'pwsh.exe' -Verb RunAs -ArgumentList $cliArgs
    exit 0
}

if (-not $DryRun) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}

# ------------------------------------------------------------------ stage: preflight
if (-not (Skipped 'preflight')) {
    Head 'preflight' 'Preflight'

    $os = Get-CimInstance Win32_OperatingSystem
    $build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
    Say "OS         $($os.Caption) build $build"
    Say "PowerShell $($PSVersionTable.PSVersion)"

    if ($build -lt 17763) {
        Say 'Windows 10 1809 or newer is required.' 'Red'
        exit 1
    }
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
        Say 'This project is x64 only.' 'Red'
        exit 1
    }
    if ($build -ge 22000) {
        Say 'Windows 11 detected: several mods behave differently. Expect fixes.' 'Yellow'
    }

    $free = [math]::Round((Get-PSDrive C).Free / 1GB, 1)
    Say "free space on C: $free GB"
    if ($free -lt 3) { Say 'Less than 3 GB free - downloads may fail.' 'Yellow' }
}

# ------------------------------------------------------------------ stage: paths
if (-not (Skipped 'paths')) {
    Head 'paths' 'Checking for hard-coded paths'

    $files = @(Get-ChildItem -LiteralPath (Join-Path $Root 'scripts') -Recurse -ErrorAction Stop |
               Where-Object { $_.Extension -in '.ps1', '.cmd' })
    $touched = 0

    foreach ($f in $files) {
        $text = Get-Content -LiteralPath $f.FullName -Raw
        $new  = $text

        # older copies of these scripts carried the working folder of the machine
        # they were written on: <drive>:\Users\<name>\Win98Mod. Match the shape,
        # not one literal account name.
        $new = [regex]::Replace($new, '[A-Za-z]:\\Users\\[^\\"'']+\\Win98Mod', [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $Root })

        # Process Explorer lives in the current user's profile, not a fixed one
        $new = [regex]::Replace($new, '(?m)^(\s*)\$procExp\s*=\s*''[A-Za-z]:\\Users\\[^\\"'']+\\AppData\\Local\\Programs\\ProcExp\\procexp64\.exe''',
                                 [System.Text.RegularExpressions.MatchEvaluator]{ param($m) "$($m.Groups[1].Value)`$procExp = (Join-Path `$env:LOCALAPPDATA 'Programs\ProcExp\procexp64.exe')" })

        if ($new -ne $text) {
            if (-not $DryRun) { Set-Content -LiteralPath $f.FullName -Value $new -Encoding utf8NoBOM }
            Say $(if ($DryRun) { "would patch $($f.Name)" } else { "patched $($f.Name)" })
            $touched++
        }
    }

    if ($touched -eq 0) { Say 'already path-clean' 'DarkGray' }
    Note "paths: $touched old script(s) repointed to $Root"
}

foreach ($d in @($Tools, $Staging, $State, (Join-Path $Root 'backup'))) {
    if (-not $DryRun) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

# ------------------------------------------------------------------ stage: backup
if (-not (Skipped 'backup')) {
    Head 'backup' 'Restore point and registry export'
    if (-not $DryRun -and -not (Test-Path (Join-Path $Root 'scripts\01-Backup.ps1'))) {
        Say 'scripts\01-Backup.ps1 not found - is Setup.ps1 in the repository root?' 'Red'
        exit 1
    }
    $rc = Invoke-Script '01-Backup.ps1' @('-AlreadyElevated')
    if ($rc -ne 0) { Say "backup failed (exit $rc). Continuing is your call." 'Yellow' }
    else { Note 'backup: restore point + registry export' }
}

# ------------------------------------------------------------------ stage: windhawk
if (-not (Skipped 'windhawk')) {
    Head 'windhawk' 'Windhawk'

    $engine = 'C:\Program Files\Windhawk\windhawk.exe'
    $svc    = Get-Service Windhawk -ErrorAction SilentlyContinue

    if ((Test-Path $engine) -and $svc) {
        Say 'already installed' 'DarkGray'
    } else {
        $setup = Join-Path $Tools 'windhawk_setup.exe'
        Get-File 'https://windhawk.net/windhawk_setup.exe' $setup
        if (-not $DryRun) {
            Say 'silent install...'
            Start-Process -FilePath $setup -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait
            Start-Sleep -Seconds 3
            $svc = Get-Service Windhawk -ErrorAction SilentlyContinue
            if (-not $svc) { Say 'Windhawk service did not appear - install it by hand from windhawk.net' 'Red'; exit 1 }
            Set-Service Windhawk -StartupType Automatic
            Start-Service Windhawk -ErrorAction SilentlyContinue
        }
        Note 'windhawk: installed'
    }

    # the theme mod hooks winlogon; without this it never fires
    $rc = Invoke-Script '09-WindhawkSystemInjection.ps1'
    if ($rc -ne 0) { Say "InjectIntoCriticalProcesses failed (exit $rc)" 'Yellow' }
    else { Note 'windhawk: InjectIntoCriticalProcesses = 1' }
}

# ------------------------------------------------------------------ stage: mods
$ModList = @(
    @{ Id = 'classic-theme-enable';              Ver = '1.2.9'; What = 'the classic theme itself (needs winlogon.exe, see below)' },
    @{ Id = 'classic-theme-explorer-lite';       Ver = '1.3';   What = 'Explorer fixes' },
    @{ Id = 'classic-theme-transparency-fix';    Ver = '1.5';   What = 'transparency artefacts' },
    @{ Id = 'classic-theme-uifile-fix';          Ver = '1.2.1'; What = 'dialogs that use uifiles' },
    @{ Id = 'classic-uwp-fix';                   Ver = '0.3';   What = 'lets UWP windows draw' },
    @{ Id = 'disable-immersive-context-menus';   Ver = '1.0.0'; What = 'kills the white XAML context menu' },
    @{ Id = 'classic-taskbar-context-menu-lite'; Ver = '1.0.0'; What = 'classic taskbar right-click menu' },
    @{ Id = 'win7-command-bar';                  Ver = '1.0.0'; What = 'classic Explorer command bar' },
    @{ Id = 'invisible-borders';                 Ver = '1.0.0'; What = 'removes the 8px band on Chromium windows' },
    @{ Id = 'classic-maximized-windows-fix';     Ver = '2.2';   What = 'maximized windows no longer spill to the next monitor' }
)

function Test-Mods {
    $missing = @()
    foreach ($m in $ModList) {
        $key = "HKLM:\SOFTWARE\Windhawk\Engine\Mods\$($m.Id)"
        if (-not (Test-Path $key)) { $missing += $m.Id; continue }
        $v = Get-ItemProperty $key
        if ($v.Disabled -ne 0) { $missing += "$($m.Id) (disabled)"; continue }
        $libName = [string]$v.LibraryFileName
        if (-not $libName) { $missing += "$($m.Id) (not compiled)"; continue }
        $dll = Join-Path 'C:\ProgramData\Windhawk\Engine\Mods\64' $libName
        if (-not (Test-Path -LiteralPath $dll)) { $missing += "$($m.Id) (not compiled)"; continue }
    }
    return $missing
}

function Repair-ThemeMod {
    $key = 'HKLM:\SOFTWARE\Windhawk\Engine\Mods\classic-theme-enable'
    if (-not (Test-Path $key)) { return }
    $v = Get-ItemProperty $key
    if ([string]$v.Include -notmatch 'winlogon') {
        Say 'classic-theme-enable: adding winlogon.exe to its process list' 'Yellow'
        if (-not $DryRun) {
            $inc = (@([string]$v.Include) + 'winlogon.exe' | Where-Object { $_ }) -join ';'
            Set-ItemProperty $key -Name Include -Value $inc -Type String
            Restart-Service Windhawk -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 4
        }
        Note 'mods: classic-theme-enable Include += winlogon.exe'
    }
}

if (-not (Skipped 'mods')) {
    Head 'mods' 'Windhawk mods (the only manual step)'

    $missing = @(Test-Mods)
    if ($missing.Count -eq 0) {
        Say 'all ten mods are installed and compiled' 'Green'
        Repair-ThemeMod
    } elseif ($SkipMods) {
        Say "missing: $($missing -join ', ')" 'Yellow'
    } else {
        Write-Host ''
        Write-Host '  Windhawk compiles mods only from its own window, so this part' -ForegroundColor Yellow
        Write-Host '  stays manual. Install these ten by name (search box in Windhawk):' -ForegroundColor Yellow
        Write-Host ''
        foreach ($m in $ModList) {
            Write-Host ("    {0,-38} {1}" -f $m.Id, $m.What) -ForegroundColor White
        }
        Write-Host ''
        Write-Host '  Do NOT install classic-theme-metrics-fix (Windows 11 24H2+ only).' -ForegroundColor DarkYellow
        Write-Host ''

        if ($DryRun) {
            Say 'dry run: the mod wizard is skipped' 'DarkGray'
        } else {
            Start-Process 'C:\Program Files\Windhawk\windhawk.exe' -ErrorAction SilentlyContinue

            for ($attempt = 1; $attempt -le 6; $attempt++) {
                Read-Host "  Press Enter when the ten mods are installed"
                $missing = @(Test-Mods)
                if ($missing.Count -eq 0) { break }
                Say "still missing: $($missing -join ', ')" 'Yellow'
            }
        }

        if ($missing.Count -eq 0) {
            Say 'all ten mods installed' 'Green'
            Note 'mods: all ten installed'
            Repair-ThemeMod
        } else {
            Say 'some mods are still missing - the theme will be incomplete.' 'Red'
            Say 'Finish them by hand and run this script again (it is idempotent).' 'Red'
        }
    }
}

# ------------------------------------------------------------------ stage: retrobar
if (-not (Skipped 'retrobar')) {
    Head 'retrobar' 'RetroBar taskbar'

    $dir = Join-Path $env:LOCALAPPDATA 'Programs\RetroBar'
    $exe = Join-Path $dir 'RetroBar.exe'

    # The fork ships the same taskbar plus tray icon overrides (Windows 98 icons,
    # state-aware volume icon). A stock build has no Icons\Win98 folder, which is
    # exactly the signal to replace it.
    $forkUrl = 'https://github.com/atorixa/RetroBar/releases/latest/download/RetroBar-tray-icons-win-x64.zip'
    $needsInstall = (-not (Test-Path $exe)) -or (-not (Test-Path (Join-Path $dir 'Icons\Win98\volume.ico')))

    if ($needsInstall) {
        $usedFork = $false
        $zip = Join-Path $Tools 'RetroBar-tray-icons.zip'

        try {
            Get-File $forkUrl $zip
            if (Test-Path $zip) {
                if (-not $DryRun) {
                    Expand-Zip $zip $dir
                    $nested = Get-ChildItem $dir -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'RetroBar.exe') } | Select-Object -First 1
                    if ($nested) {
                        Get-ChildItem $nested.FullName | Move-Item -Destination $dir -Force
                        Remove-Item $nested.FullName -Recurse -Force
                    }
                    if (-not (Test-Path $exe)) { throw 'the fork archive has no RetroBar.exe' }
                }
                $usedFork = $true
                Note 'retrobar: tray icon fork installed'
            }
        } catch {
            Say "fork download failed: $($_.Exception.Message.Trim())" 'Yellow'
            Say 'falling back to the official build - tray icon overrides stay off' 'Yellow'
        }

        if (-not $usedFork) {
            $rel = Get-Json 'https://api.github.com/repos/dremin/RetroBar/releases/latest'
            $asset = if ($rel) { $rel.assets | Where-Object { $_.name -like '*Portable*' } | Select-Object -First 1 } else { $null }
            $url = if ($asset) { $asset.browser_download_url } else { 'https://github.com/dremin/RetroBar/releases/latest/download/RetroBar.Portable.zip' }
            $zip = Join-Path $Tools 'RetroBar.Portable.zip'
            Get-File $url $zip
            if (-not $DryRun) {
                Expand-Zip $zip $dir
                $nested = Get-ChildItem $dir -Directory | Select-Object -First 1
                if ($nested -and -not (Test-Path $exe)) {
                    Get-ChildItem $nested.FullName | Move-Item -Destination $dir -Force
                    Remove-Item $nested.FullName -Recurse -Force
                }
            }
            Note 'retrobar: official build installed'
        }
    } else { Say 'already installed (tray icon fork)' 'DarkGray' }

    if (-not $DryRun) {
        $ql = Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch'
        if (-not (Test-Path $ql)) { New-Item -ItemType Directory -Path $ql -Force | Out-Null }

        $settingsPath = Join-Path $env:LOCALAPPDATA 'RetroBar\settings.json'
        New-Item -ItemType Directory -Path (Split-Path $settingsPath) -Force | Out-Null
        if (-not (Test-Path $settingsPath)) {
            $tpl = Get-Content (Join-Path $Root 'configs\retrobar\settings.example.json') -Raw | ConvertFrom-Json
            $tpl.QuickLaunchPath = $ql
            $tpl.QuickLaunchOrder = @()
            $tpl.InvertNotifyIcons = @()
            $tpl.NotifyIconBehaviors = @()

            # Tray icon preset: the fork draws Windows 98 icons instead of the ones
            # Windows sends. Only written for a fresh settings file - an existing one
            # belongs to the user and is left alone.
            $iconDir = Join-Path $dir 'Icons\Win98'
            if (Test-Path $iconDir) {
                $overrides = [ordered]@{
                    '7820ae74-23e3-4229-82c1-e41cb67d5b9c' = Join-Path $iconDir 'network.ico'
                    '7820ae75-23e3-4229-82c1-e41cb67d5b9c' = Join-Path $iconDir 'power.ico'
                    '7820ae76-23e3-4229-82c1-e41cb67d5b9c' = Join-Path $iconDir 'health.ico'
                    '7820ae81-23e3-4229-82c1-e41cb67d5b9c' = Join-Path $iconDir 'update.ico'
                    '7820ae73-23e3-4229-82c1-e41cb67d5b9c' = Join-Path $iconDir 'volume.ico'
                }
                $byProcess = [ordered]@{
                    'EarTrumpet.exe' = Join-Path $iconDir 'volume.ico'
                    'Volume2.exe'    = Join-Path $iconDir 'volume.ico'
                    '3RVX.exe'       = Join-Path $iconDir 'volume.ico'
                    'Monitorian.exe' = Join-Path $iconDir 'monitorian.ico'
                }
                $tpl | Add-Member -NotePropertyName 'TrayIconOverrides' -NotePropertyValue $overrides -Force
                $tpl | Add-Member -NotePropertyName 'TrayIconOverridesByProcess' -NotePropertyValue $byProcess -Force
            }

            $tpl | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $settingsPath -Encoding utf8NoBOM
            Say "settings written to $settingsPath"
            Note 'retrobar: settings.json created (with the tray icon preset)'
        } else {
            Say 'settings.json already exists, left untouched' 'DarkGray'
        }

        Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'RetroBar' -Value "`"$exe`"" -Type String -Force
        Say 'autostart: HKCU Run\RetroBar'
        if (-not (Get-Process RetroBar -ErrorAction SilentlyContinue)) { Start-Process $exe }
        Note 'retrobar: started + autostart'
    }
}

# ------------------------------------------------------------------ stage: openshell
if (-not (Skipped 'openshell')) {
    Head 'openshell' 'Open-Shell and the prebuilt patch'

    $pf    = Join-Path $env:ProgramFiles 'Open-Shell'
    $exe   = Join-Path $pf 'StartMenu.exe'
    $dll   = Join-Path $pf 'StartMenuDLL.dll'

    if (-not (Test-Path $exe)) {
        $setup = Join-Path $Tools 'OpenShellSetup_4_4_198.exe'
        Get-File 'https://github.com/Open-Shell/Open-Shell-Menu/releases/download/v4.4.198/OpenShellSetup_4_4_198.exe' $setup
        if (-not $DryRun) {
            Say 'installing Open-Shell 4.4.198...'
            Start-Process -FilePath $setup -ArgumentList '/quiet', '/norestart' -Wait
            Start-Sleep -Seconds 2
            if (-not (Test-Path $exe)) { Say 'Open-Shell did not install. Install it by hand and rerun.' 'Red'; exit 1 }
        }
        Note 'openshell: 4.4.198 installed'
    } else { Say 'Open-Shell present' 'DarkGray' }

    # Leftovers from earlier failed runs: 2.8 MB each and still mapped by Explorer.
    Get-ChildItem -LiteralPath $pf -Filter 'StartMenuDLL.dll.old-*' -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } |
        Remove-Item -Force -ErrorAction SilentlyContinue

    $current = if (Test-Path $dll) { (Get-FileHash $dll -Algorithm SHA256).Hash } else { '' }
    if ($current -ne $DllHash) {
        $zip = Join-Path $Tools 'win98-on-win10-startmenu.zip'
        Get-File $ReleaseZip $zip
        if (-not $DryRun) {
            $tmp = Join-Path $Staging 'startmenu'
            Expand-Zip $zip $tmp
            $src = Join-Path $tmp 'StartMenuDLL.dll'
            if (-not (Test-Path $src)) { Say 'the release archive has no StartMenuDLL.dll' 'Red'; exit 1 }

            if (-not (Test-Path (Join-Path $pf 'StartMenuDLL.original.dll'))) {
                Copy-Item $dll (Join-Path $pf 'StartMenuDLL.original.dll') -Force
            }

            Get-Process StartMenu -ErrorAction SilentlyContinue | Stop-Process -Force
            Get-Process StartMenu -ErrorAction SilentlyContinue | Wait-Process -Timeout 15 -ErrorAction SilentlyContinue

            # A loaded DLL cannot be overwritten but can be renamed. The target name
            # carries a timestamp: an earlier .old file may still be mapped by
            # Explorer, and a fixed name would then fail for no good reason.
            $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
            $old   = "$dll.old-$stamp"
            $moved = $false
            for ($try = 1; $try -le 5; $try++) {
                try {
                    Rename-Item -LiteralPath $dll -NewName "StartMenuDLL.dll.old-$stamp" -ErrorAction Stop
                    $moved = $true
                    break
                } catch {
                    Say "rename attempt $try failed: $($_.Exception.Message.Trim())" 'DarkYellow'
                    Start-Sleep -Seconds 2
                }
            }
            if (-not $moved) {
                Say 'could not move the installed DLL aside. Reboot and run this stage again.' 'Red'
                exit 1
            }

            Copy-Item $src $dll -Force

            $hash = (Get-FileHash $dll -Algorithm SHA256).Hash
            if ($hash -ne $DllHash) {
                Say 'hash mismatch after copy - rolling back' 'Red'
                Remove-Item $dll -Force
                Rename-Item $old -NewName 'StartMenuDLL.dll'
                exit 1
            }
            Say 'patched DLL installed and verified' 'Green'
            Note 'openshell: patched StartMenuDLL.dll'

            # Yesterday's .old copies are of no use once the new DLL is verified.
            Get-ChildItem -LiteralPath $pf -Filter 'StartMenuDLL.dll.old-*' -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }
    } else {
        Say 'patched DLL already in place' 'DarkGray'
    }

    $rc = Invoke-Script '12-OpenShell.ps1'
    if ($rc -eq 0) { Note 'openshell: classic skin settings' }

    if (-not $DryRun) {
        $runKey = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
        if (-not (Get-ItemProperty $runKey -Name 'Open-Shell Start Menu' -ErrorAction SilentlyContinue)) {
            Set-ItemProperty $runKey -Name 'Open-Shell Start Menu' -Value "`"$exe`"" -Type String -Force
            Say 'autostart: HKLM Run\Open-Shell Start Menu'
        }
    }
}

# ------------------------------------------------------------------ stage: tools
if (-not (Skipped 'tools')) {
    Head 'tools' 'Process Explorer instead of Task Manager'

    $dir = Join-Path $env:LOCALAPPDATA 'Programs\ProcExp'
    $exe = Join-Path $dir 'procexp64.exe'
    if (-not (Test-Path $exe)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        Get-File 'https://live.sysinternals.com/procexp64.exe' $exe
        if (-not $DryRun) {
            New-Item 'HKCU:\Software\Sysinternals\Process Explorer' -Force | Out-Null
            Set-ItemProperty 'HKCU:\Software\Sysinternals\Process Explorer' -Name EulaAccepted -Value 1 -Type DWord -Force
        }
        Note 'tools: Process Explorer'
    } else { Say 'already installed' 'DarkGray' }

    $rc = Invoke-Script '07-TaskManager.ps1' @('-AlreadyElevated')
    if ($rc -eq 0) { Note 'tools: taskmgr.exe redirected' }
}

# ------------------------------------------------------------------ stage: tweaks
if (-not (Skipped 'tweaks')) {
    Head 'tweaks' 'Shell tweaks (Alt+Tab, UserPreferencesMask)'
    $rc = Invoke-Script '10-Win98Tweaks.ps1' @('-AlreadyElevated')
    if ($rc -eq 0) { Note 'tweaks: AltTabSettings + UserPreferencesMask' }

    # 10 renames every DefaultColors subkey, including HighContrast; 11 puts the
    # High Contrast schemes back so the accessibility colour schemes keep working.
    $rc = Invoke-Script '11-RestoreHighContrast.ps1' @('-AlreadyElevated')
    if ($rc -eq 0) { Note 'tweaks: High Contrast schemes restored' }
}

# ------------------------------------------------------------------ stage: colors
if (-not (Skipped 'colors')) {
    Head 'colors' 'Palette from the wallpaper'
    $rc = Invoke-Script '17-AutoPalette.ps1'
    if ($rc -eq 0) {
        $watcherArgs = '-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File',
                        "`"$Root\scripts\17-AutoPalette.ps1`"", '-Watch'
        if (-not $DryRun) {
            Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Win98AutoPalette' `
                -Value ("powershell.exe " + ($watcherArgs -join ' ')) -Type String -Force
        }
        Say 'autostart: HKCU Run\Win98AutoPalette'
        Note 'colors: palette applied + watcher autostart'
    }
}

# ------------------------------------------------------------------ stage: icons
if (-not (Skipped 'icons')) {
    Head 'icons' 'Windows 98 icons'

    $packDir = Join-Path $Staging 'win98icons'
    $icons   = Join-Path $packDir 'Win98-Icons-main\icons'
    if (-not (Test-Path $icons)) {
        $zip = Join-Path $Tools 'Win98-Icons.zip'
        Get-File 'https://github.com/zhaotianff/Win98-Icons/archive/refs/heads/main.zip' $zip
        Expand-Zip $zip $packDir
        Note 'icons: pack downloaded'
    } else { Say 'icon pack present' 'DarkGray' }

    $rc = Invoke-Script '13-Icons.ps1' @('-NoRestart')
    if ($rc -ne 0) { Say "13-Icons failed (exit $rc)" 'Red' }

    $rc = Invoke-Script '13b-IcoToDib.ps1' @('-Apply')
    if ($rc -ne 0) { Say "13b-IcoToDib failed (exit $rc)" 'Red' }

    $rc = Invoke-Script '18-FolderIcons.ps1'
    if ($rc -ne 0) { Say "18-FolderIcons failed (exit $rc)" 'Red' }

    if (-not $DryRun) {
        foreach ($cmd in @('write-hklm-shellicons.cmd', 'write-driveicons.cmd', 'apply-drive-c.cmd')) {
            $p = Join-Path $Root "scripts\$cmd"
            if (Test-Path $p) {
                Say "run $cmd"
                $global:LASTEXITCODE = 0
                & cmd.exe /c "`"$p`"" | Out-Null
                if ($LASTEXITCODE -ne 0) { Say "$cmd exited with $LASTEXITCODE" 'Red' }
            }
        }
    }
    Note 'icons: shell, drives, special folders'
}

# ------------------------------------------------------------------ stage: sounds
if (-not (Skipped 'sounds')) {
    Head 'sounds' 'Windows 98 sound scheme'

    $ff = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if (-not $ff) {
        Say 'ffmpeg not found - trying winget' 'Yellow'
        if (-not $DryRun -and (Get-Command winget -ErrorAction SilentlyContinue)) {
            & winget install --id Gyan.FFmpeg -e --accept-package-agreements --accept-source-agreements --silent | Out-Null
            $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
            $ff = Get-Command ffmpeg -ErrorAction SilentlyContinue
        }
    }
    if (-not $ff) {
        Say 'ffmpeg is still missing - skipping sounds (finish it later and rerun)' 'Yellow'
    } else {
        $packDir = Join-Path $Staging 'sounds'
        $oga = @(Get-ChildItem $packDir -Filter *.oga -Recurse -ErrorAction SilentlyContinue)
        if (-not $oga.Count) {
            $zip = Join-Path $Tools 'PengWin98-Sound-Pack.zip'
            Get-File 'https://github.com/hidmush86/PengWin98-Sound-Pack/archive/refs/heads/main.zip' $zip
            Expand-Zip $zip $packDir
            if (-not $DryRun) {
                Get-ChildItem $packDir -Filter *.oga -Recurse | ForEach-Object {
                    Move-Item $_.FullName (Join-Path $packDir $_.Name) -Force
                }
            }
            Note 'sounds: pack downloaded'
        }
        $rc = Invoke-Script '14-Sounds.ps1'
        if ($rc -eq 0) { Note 'sounds: scheme assigned' }
    }
}

# ------------------------------------------------------------------ stage: tray
if (-not (Skipped 'tray')) {
    Head 'tray' 'Tray icons'
    $rc = Invoke-Script '16-Tray.ps1' @('-NoBackup')
    if ($rc -eq 0) { Note 'tray: duplicate volume / Meet Now removed' }
}

# ------------------------------------------------------------------ stage: finish
if (-not (Skipped 'finish')) {
    Head 'finish' 'Finishing up'

    if ($DryRun) {
        Say 'dry run - nothing was changed'
    } else {
        if (-not $NoRestart) {
            $answer = Read-Host '  Restart Explorer now? [Y/n]'
            if ($answer -notmatch '^[nN]') {
                Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
                Start-Sleep -Seconds 4
                if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
            }
        }

        Write-Host ''
        Write-Host '  Done. What still needs a sign-out:' -ForegroundColor Cyan
        Write-Host '    - the classic theme is applied at the next logon (winlogon hook)' -ForegroundColor Gray
        Write-Host '    - window metrics and the icon cache are read at logon too' -ForegroundColor Gray
        Write-Host ''
        Write-Host '  Start menu: Ctrl+Esc.  Task manager: redirected to Process Explorer.' -ForegroundColor Gray
        Write-Host "  Rollback:   pwsh `"$Root\scripts\RESET-ALL.ps1`" -Yes" -ForegroundColor Gray
    }

    Write-Host ''
    Write-Host '  Changes made in this run:' -ForegroundColor Cyan
    if ($script:Changes.Count -eq 0) { Write-Host '    (none)' -ForegroundColor DarkGray }
    foreach ($c in $script:Changes) { Write-Host "    - $c" -ForegroundColor Gray }
    Write-Host ''
}
