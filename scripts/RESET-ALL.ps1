<#
  RESET-ALL.ps1  —  откат всех внешних изменений проекта Win98Mod
  =================================================================
  Один запуск — Windows снова выглядит как обычная Windows 10:
  классик-тема выключена, моды сняты, служба Windhawk отключена,
  RetroBar и Open-Shell остановлены и убраны из автозапуска,
  все наши ключи реестра удалены, цвета и звуки восстановлены.

  ЗАПУСКАТЬ ТОЛЬКО ОСОЗНАННО:

      pwsh -File RESET-ALL.ps1 -Yes

  Без -Yes скрипт НИЧЕГО не делает, только показывает план.
  С -DryRun показывает план и подробности, тоже ничего не меняя.

  Бэкапы не трогаются: папка backup\ остаётся как есть.
#>

[CmdletBinding()]
param(
    [switch]$Yes,
    [switch]$DryRun,
    [switch]$RestoreFromBackup
)

$ErrorActionPreference = 'Continue'
$Root      = Split-Path -Parent $PSScriptRoot
$Stamp     = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$LogFile   = Join-Path $Root "logs\reset-$Stamp.log"
$ScriptsDir = Join-Path $Root 'scripts'

New-Item -ItemType Directory -Force -Path (Join-Path $Root 'logs') | Out-Null

function Say {
    param([string]$Text, [string]$Color = 'Gray')
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Text
    try { Add-Content -LiteralPath $LogFile -Value $line } catch { }
    Write-Host $line -ForegroundColor $Color
}

function Run-Step {
    param([string]$Name, [scriptblock]$Body)
    Say "--- $Name" 'Cyan'
    if ($DryRun -or -not $Yes) { return }
    try {
        & $Body
    }
    catch {
        Say ("    ! ошибка: {0}" -f $_.Exception.Message) 'Red'
    }
}

# ---------------------------------------------------------------- guard

if (-not $Yes -and -not $DryRun) {
    Write-Host ''
    Write-Host 'ПЛАН ОТКАТА (ничего не изменено, для запуска нужен -Yes):' -ForegroundColor Yellow
    Write-Host ''
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

Say "admin: $isAdmin   yes: $($Yes.IsPresent)   dryRun: $($DryRun.IsPresent)" 'DarkGray'

if ($Yes -and -not $DryRun -and -not $isAdmin) {
    Say 'запрашиваю права администратора...' 'Yellow'
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-Yes')
    if ($RestoreFromBackup) { $argList += '-RestoreFromBackup' }
    Start-Process -FilePath 'pwsh.exe' -ArgumentList $argList -Verb RunAs
    exit
}

# ---------------------------------------------------------------- 1. watchers

Run-Step 'Остановить свои фоновые наблюдатели (обои, рамки)' {
    foreach ($pattern in '*17-AutoPalette*', '*15-Frames*', '*Win98*') {
        Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
            Where-Object { $_.CommandLine -like $pattern } |
            ForEach-Object {
                Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
                Say ("    остановлен powershell pid {0}" -f $_.ProcessId)
            }
    }
}

# ---------------------------------------------------------------- 2. autostart

Run-Step 'Убрать наши записи из автозапуска' {
    $hklmRun = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
    $hkcuRun = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    foreach ($pair in @(
        @($hkcuRun, 'RetroBar'),
        @($hkcuRun, 'Win98AutoPalette'),
        @($hkcuRun, 'Win98Frames'),
        @($hkcuRun, 'Win98OpenShell'),
        @($hklmRun, 'Open-Shell Start Menu')
    )) {
        $key = $pair[0]; $name = $pair[1]
        if (Test-Path $key) {
            $v = (Get-ItemProperty $key -Name $name -ErrorAction SilentlyContinue).$name
            if ($null -ne $v) {
                Remove-ItemProperty -Path $key -Name $name -Force
                Say ("    удалено: {0} \ {1}" -f $key, $name)
            }
        }
    }
    # восстановить прежнее поведение Win-клавиши, если мы его трогали
    $explorer = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
    if (Test-Path $explorer) {
        foreach ($n in 'AltTabSettings') {
            if ((Get-ItemProperty $explorer -Name $n -ErrorAction SilentlyContinue).$n -ne $null) {
                Remove-ItemProperty -Path $explorer -Name $n -Force
                Say ("    удалено: Explorer\{0}" -f $n)
            }
        }
    }
}

# ---------------------------------------------------------------- 3. Windhawk

Run-Step 'Отключить моды Windhawk и саму службу' {
    $modsKey = 'HKLM:\SOFTWARE\Windhawk\Engine\Mods'
    if (Test-Path $modsKey) {
        Get-ChildItem $modsKey | ForEach-Object {
            Set-ItemProperty -Path $_.PSPath -Name 'Disabled' -Value 1 -Type DWord -Force
            Say ("    мод выключен: {0}" -f $_.PSChildName)
        }
    }
    $svc = Get-Service -Name 'Windhawk' -ErrorAction SilentlyContinue
    if ($svc) {
        Stop-Service -Name 'Windhawk' -Force -ErrorAction SilentlyContinue
        Set-Service -Name 'Windhawk' -StartupType Disabled -ErrorAction SilentlyContinue

    # Injection into winlogon.exe was switched on for classic-theme-enable. Leaving it
    # armed means a later "re-enable Windhawk" silently injects into critical processes
    # again, so put it back to the default.
    $whSettings = 'HKLM:\SOFTWARE\Windhawk\Engine\Settings'
    if (Test-Path $whSettings) {
        Set-ItemProperty -Path $whSettings -Name 'InjectIntoCriticalProcesses' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
        Say '    InjectIntoCriticalProcesses -> 0'
    }
        Say '    служба Windhawk остановлена и отключена'
    }
}

# ---------------------------------------------------------------- 4. apps

Run-Step 'Остановить RetroBar и Open-Shell' {
    foreach ($p in 'RetroBar', 'StartMenu') {
        Get-Process -Name $p -ErrorAction SilentlyContinue | ForEach-Object {
            Stop-Process -Id $_.Id -Force
            Say ("    остановлен {0} (pid {1})" -f $p, $_.Id)
        }
    }
}

Run-Step 'Удалить Open-Shell' {
    $msi = '{E7FAF594-3859-4121-9030-EDB2880E562F}'
    $pn = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{E7FAF594-3859-4121-9030-EDB2880E562F}'
    if (Test-Path $pn) {
        Start-Process 'msiexec.exe' -ArgumentList "/X$msi /qn /norestart" -Wait
        Say '    Open-Shell удалён через msiexec'
    }
    elseif (Test-Path 'C:\Program Files\Open-Shell') {
        Say '    удаляю папку C:\Program Files\Open-Shell'
        Remove-Item 'C:\Program Files\Open-Shell' -Recurse -Force -ErrorAction SilentlyContinue
    }
    foreach ($k in 'HKCU:\Software\OpenShell', 'HKLM:\SOFTWARE\OpenShell') {
        if (Test-Path $k) { Remove-Item $k -Recurse -Force -ErrorAction SilentlyContinue; Say "    удалён ключ $k" }
    }
}

# ---------------------------------------------------------------- 5. registry

Run-Step 'Убрать наши ключи иконок' {
    foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons',
                   'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons',
                   'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons',
                   'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons') {
        if (Test-Path $k) { Remove-Item $k -Recurse -Force -ErrorAction SilentlyContinue; Say "    удалён $k" }
    }
    # CLSID-иконки: убираем только те, что указывают в наш проект
    # File-class icons written by 13-Icons and 13b (folders, .txt) and the context-menu
    # tweak from 08-ShellFixes are not covered by the CLSID scan below.
    $classIcons = @(
        'HKCU:\Software\Classes\Folder\DefaultIcon'
        'HKCU:\Software\Classes\Directory\DefaultIcon'
        'HKCU:\Software\Classes\txtfile\DefaultIcon'
    )
    $txtProgId = (Get-ItemProperty 'HKCU:\Software\Classes\.txt' -ErrorAction Ignore).'(default)'
    if ($txtProgId) { $classIcons += "HKCU:\Software\Classes\$txtProgId\DefaultIcon" }

    foreach ($ci in $classIcons) {
        if (Test-Path $ci) {
            Remove-Item $ci -Recurse -Force -ErrorAction SilentlyContinue
            Say "    removed $ci"
        }
    }

    $ctxMenu = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'
    if (Test-Path $ctxMenu) {
        Remove-Item $ctxMenu -Recurse -Force -ErrorAction SilentlyContinue
        Say '    immersive context menu tweak removed'
    }

    foreach ($root in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID',
                      'HKCU:\Software\Classes\CLSID') {
        if (-not (Test-Path $root)) { continue }
        Get-ChildItem $root -ErrorAction SilentlyContinue | ForEach-Object {
            $di = Join-Path $_.PSPath 'DefaultIcon'
            if (Test-Path $di) {
                $v = (Get-ItemProperty $di -ErrorAction SilentlyContinue).'(default)'
                if ($v -like "*$Root*") {
                    Remove-Item $di -Recurse -Force -ErrorAction SilentlyContinue
                    Say ("    снят DefaultIcon {0}" -f $_.PSChildName)
                }
            }
        }
    }
}

Run-Step 'Вернуть Task Manager вместо Process Explorer' {
    $k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe'
    if (Test-Path $k) { Remove-Item $k -Recurse -Force -ErrorAction SilentlyContinue; Say '    IFEO taskmgr удалён' }
}

Run-Step 'Вернуть цвета Windows' {
    $snap = Get-ChildItem (Join-Path $Root 'state') -Filter 'colors-before-*.json' -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($snap) {
        $data = Get-Content -LiteralPath $snap.FullName -Raw | ConvertFrom-Json
        foreach ($p in $data.PSObject.Properties) {
            Set-ItemProperty -Path 'HKCU:\Control Panel\Colors' -Name $p.Name -Value $p.Value -Type String -Force
        }
        Say ("    цвета восстановлены из {0}" -f $snap.Name)
    }
    else { Say '    снимок colors-before-*.json не найдён, цвета оставлены как есть' 'Yellow' }
}

Run-Step 'Вернуть UserPreferencesMask и схему по умолчанию' {
    $mask = 'HKCU:\Control Panel\Desktop'
    Set-ItemProperty -Path $mask -Name 'UserPreferencesMask' -Value ([byte[]](0x9E,0x3E,0x07,0x80,0x12,0x00,0x00,0x00)) -Force
    Say '    UserPreferencesMask -> стандартный Win10'

    $colors = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\DefaultColors'
    if (Test-Path "$colors\Standard_orig") {
        Remove-Item "$colors\Standard" -Recurse -Force -ErrorAction SilentlyContinue
        Rename-Item -Path "$colors\Standard_orig" -NewName 'Standard' -Force
        Say '    DefaultColors\Standard восстановлен'
    }
}

Run-Step 'Вернуть звуковую схему' {
    $apps = 'HKCU:\AppEvents\Schemes\Apps'
    if (Test-Path $apps) {
        Get-ChildItem $apps -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
            $cur = Join-Path $_.PSPath '.Current'
            if (Test-Path $cur) {
                $v = (Get-ItemProperty $cur -ErrorAction SilentlyContinue).'(default)'
                if ($v -like "*$Root*") {
                    Remove-Item $cur -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
        }
        Say '    звуки, указывавшие на Win98Mod, сняты'
    }
}

# ---------------------------------------------------------------- 6. optional full registry restore

Run-Step 'Полный импорт реестра из свежего бэкапа (-RestoreFromBackup)' {
    if (-not $RestoreFromBackup) { Say '    пропущено (нужен -RestoreFromBackup)'; return }
    $bk = Get-ChildItem (Join-Path $Root 'backup') -Directory -ErrorAction SilentlyContinue |
          Where-Object { $_.Name -match '^\d{4}-\d{2}-\d{2}_' } |
          Sort-Object Name -Descending | Select-Object -First 1
    if (-not $bk) { Say '    бэкап не найден' 'Yellow'; return }
    $regs = Get-ChildItem $bk.FullName -Recurse -Filter *.reg -ErrorAction SilentlyContinue
    foreach ($r in $regs) {
        $out = & reg.exe import $r.FullName 2>&1
        Say ("    {0}: {1}" -f $r.Name, ($out -join ' '))
    }
}

# ---------------------------------------------------------------- 7. apply look

Run-Step 'Перезапустить Explorer и сбросить кэш иконок' {
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 3
    & ie4uinit.exe -show 2>$null
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    Say '    Explorer перезапущен'
}

# ---------------------------------------------------------------- summary

Say '=== ГОТОВО ===' 'Green'
Say 'Что сделать вручную:' 'Yellow'
Say '  - если Windhawk остался в трее — выйдет сам после перезагрузки'
Say '  - значки рабочего стола обновятся после следующего входа в систему'
Say ("лог: {0}" -f $LogFile)

if (-not $Yes -and -not $DryRun) {
    Write-Host ''
    Write-Host 'Ничего не изменено. Запуск:' -ForegroundColor Yellow
    Write-Host "  pwsh -File `"$Root\scripts\RESET-ALL.ps1`" -Yes" -ForegroundColor White
}
