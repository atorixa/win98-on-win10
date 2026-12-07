<#
.SYNOPSIS
    16-Tray.ps1 — убрать из трея RetroBar два лишних значка: "Meet Now" и системный значок громкости Windows.

.DESCRIPTION
    Разбор по исходникам (RetroBar 1.22 + ManagedShell), а не по догадкам.

    Как RetroBar фильтрует значки (RetroBar/Controls/NotifyIconList.xaml.cs):

        private bool NotifyIcons_Filter(object icon)
        {
            if (icon is Tray.NotifyIcon notifyIcon)
            {
                return (!IsCollapsed() || notifyIcon.IsPinned)
                    && !notifyIcon.IsHidden
                    && notifyIcon.GetBehavior() != NotifyIconBehavior.Remove;
            }
            return false;
        }

    Перечисление (RetroBar/Utilities/Settings.cs):

        public enum NotifyIconBehavior
        {
            HideWhenInactive,   // 0
            AlwaysHide,         // 1
            AlwaysShow,         // 2
            Remove              // 3
        }

    Ключевой вывод: из списка выкидывает ТОЛЬКО Remove (3). AlwaysHide (1) на видимость
    в трее не влияет вообще (он используется лишь для всплывающих уведомлений).
    Поэтому правый клик -> галочка -> значок остаётся: в settings.json уезжало не то значение
    (у значка громкости сейчас записано "Behavior": 2 = AlwaysShow, то есть "всегда показывать").

    Второй путь — политики HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer
    (HideSCAMeetNow / HideSCAVolume). ManagedShell их действительно читает
    (ManagedShell.Common.Helpers.GroupPolicyHelper, Registry.CurrentUser), НО на этой машине
    ключ закрыт: Owner = NT AUTHORITY\SYSTEM, у <machine>\<user> только ReadKey.
    Запись требует администратора и клика UAC — поэтому путь не используется.

    Что делает скрипт:
      1) копирует settings.json в <repo>\backup\
      2) останавливает RetroBar (иначе он перезапишет файл своей копией из памяти)
      3) ставит "Behavior": 3 (Remove) для
           7820ae83-23e3-4229-82c1-e41cb67d5b9c  = Meet Now
           7820ae73-23e3-4229-82c1-e41cb67d5b9c  = системная громкость Windows
      4) проверяет, что обязательные настройки RetroBar не поехали
      5) запускает RetroBar обратно

    EarTrumpet не трогается: его идентификатор — "путь к exe:UID", а не системный GUID,
    и значение Remove для него скрипт не пишет. Настройки звука EarTrumpet тоже не меняются.

.PARAMETER Undo
    Убрать записи Remove для этих двух GUID (значки вернутся к поведению по умолчанию)
    и перезапустить RetroBar.

.PARAMETER NoRestart
    Только править файл, RetroBar не перезапускать.

.PARAMETER NoBackup
    Не создавать резервную копию settings.json.

.NOTES
    Скрипт правит только два элемента массива NotifyIconBehaviors.
    Все остальные ключи settings.json переписываются как есть и проверяются после записи.
#>
[CmdletBinding()]
param(
    [switch]$Undo,
    [switch]$NoRestart,
    [switch]$NoBackup
)

$ErrorActionPreference = 'Stop'

# Системные GUID'ы, которые не нужны в трее.
$TargetIcons = [ordered]@{
    '7820ae83-23e3-4229-82c1-e41cb67d5b9c' = 'Meet Now'
    '7820ae73-23e3-4229-82c1-e41cb67d5b9c' = 'Системный значок громкости (EarTrumpet не трогаем)'
}

$RemoveBehavior = 3   # NotifyIconBehavior.Remove

$RetroBarExe  = Join-Path $env:LOCALAPPDATA 'Programs\RetroBar\RetroBar.exe'
$SettingsFile = Join-Path $env:LOCALAPPDATA 'RetroBar\settings.json'
$BackupDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'backup'
# Панель быстрого запуска: сохраняем уже настроенную, иначе - стандартная.
$QuickLaunchDefault = Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch'
if (Test-Path -LiteralPath $SettingsFile) {
    try {
        $existing = (Get-Content -LiteralPath $SettingsFile -Raw | ConvertFrom-Json).QuickLaunchPath
        if ($existing) { $QuickLaunchDefault = [string]$existing }
    } catch { }
}

# Ключи, которые обязаны остаться нетронутыми.
$RequiredSettings = [ordered]@{
    Theme                   = 'Windows 95-98'
    AllowBlurBehind         = $false
    ShowQuickLaunch         = $true
    QuickLaunchPath         = $QuickLaunchDefault
    ShowClock               = $true
    CheckForUpdates         = $false
    ShowTaskThumbnails      = $false
    AllowFontSmoothing      = $false
    ShowMultiMon            = $true
    MultiMonMode            = 1
    ShowStartButtonMultiMon = $true
    TaskbarScale            = 1.0
}

function Backup-RetroBarSettings {
    if ($NoBackup) { Write-Host '  backup: пропущен (-NoBackup)'; return }
    if (-not (Test-Path $BackupDir)) { throw "Нет папки бэкапов: $BackupDir" }

    $currentHash = (Get-FileHash -Path $SettingsFile -Algorithm SHA256).Hash
    $latest = Get-ChildItem -Path $BackupDir -Filter 'retrobar-settings-*.json' |
              Sort-Object LastWriteTime -Descending |
              Select-Object -First 1

    if ($latest -and (Get-FileHash -Path $latest.FullName -Algorithm SHA256).Hash -eq $currentHash) {
        Write-Host "  backup: содержимое уже сохранено ($($latest.Name))"
        return
    }

    $dest = Join-Path $BackupDir ("retrobar-settings-{0}.json" -f (Get-Date -Format 'yyyy-MM-dd-HHmmss'))
    Copy-Item -Path $SettingsFile -Destination $dest
    Write-Host "  backup: $dest"
}

function Test-RequiredSettings {
    param($Json)
    if ($null -eq $Json) { $Json = Get-Content -Path $SettingsFile -Raw | ConvertFrom-Json }
    $bad = 0
    foreach ($key in $RequiredSettings.Keys) {
        $want = $RequiredSettings[$key]
        $have = $Json.$key
        $same = if ($want -is [double] -or $want -is [int]) { [double]$have -eq [double]$want } else { $have -eq $want }
        if (-not $same) {
            Write-Warning ("settings.json: {0} = {1}, ожидалось {2}" -f $key, $have, $want)
            $bad++
        }
    }
    if ($bad -eq 0) { Write-Host '  обязательные ключи: все на месте' }
    return $bad
}

function Stop-RetroBar {
    $procs = @([System.Diagnostics.Process]::GetProcessesByName('RetroBar'))
    if ($procs.Count -eq 0) { Write-Host '  RetroBar не запущен'; return }
    Write-Host ("  останавливаю RetroBar (pid {0})" -f (($procs | ForEach-Object Id) -join ', '))
    foreach ($p in $procs) {
        $p.Kill()
        if (-not $p.WaitForExit(10000)) { throw "RetroBar (pid $($p.Id)) не завершился за 10 с" }
    }
    # ждём, пока процесс реально исчезнет
    $deadline = (Get-Date).AddSeconds(5)
    while (@([System.Diagnostics.Process]::GetProcessesByName('RetroBar')).Count -gt 0 -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 100
    }
}

function Start-RetroBar {
    if (-not (Test-Path $RetroBarExe)) { throw "Не найден RetroBar.exe: $RetroBarExe" }
    Start-Process -FilePath $RetroBarExe -WorkingDirectory (Split-Path -Parent $RetroBarExe) | Out-Null

    $deadline = (Get-Date).AddSeconds(20)
    do {
        Start-Sleep -Milliseconds 400
        $procs = @([System.Diagnostics.Process]::GetProcessesByName('RetroBar'))
        $bars  = @($procs | Where-Object { $_.MainWindowTitle -eq 'RetroBar Taskbar' })
    } until ($bars.Count -gt 0 -or (Get-Date) -gt $deadline)

    if ($bars.Count -eq 0) { throw "RetroBar не поднялся за 20 с (процессов: $($procs.Count))" }
    Start-Sleep -Milliseconds 800
    $procs = @([System.Diagnostics.Process]::GetProcessesByName('RetroBar'))
    $bars  = @($procs | Where-Object { $_.MainWindowTitle -eq 'RetroBar Taskbar' })
    Write-Host ("  RetroBar pid {0}, окон таскбара: {1}" -f (($procs | ForEach-Object Id) -join ','), $bars.Count)
}

Write-Host ("== 16-Tray.ps1  {0}" -f $(if ($Undo) { 'UNDO' } else { 'APPLY' }))

if (-not (Test-Path $SettingsFile)) { throw "Нет файла настроек RetroBar: $SettingsFile" }

$json = Get-Content -Path $SettingsFile -Raw | ConvertFrom-Json

Write-Host '-- текущее состояние NotifyIconBehaviors'
foreach ($id in $TargetIcons.Keys) {
    $entry = $json.NotifyIconBehaviors | Where-Object { $_.Identifier -eq $id } | Select-Object -First 1
    $shown = if ($entry) { $entry.Behavior } else { '<нет записи>' }
    Write-Host ("  {0}  {1}  Behavior = {2}" -f $id, $TargetIcons[$id], $shown)
}

Backup-RetroBarSettings

$list = [System.Collections.Generic.List[object]]::new()
if ($json.NotifyIconBehaviors) { foreach ($e in $json.NotifyIconBehaviors) { $list.Add($e) } }

foreach ($id in $TargetIcons.Keys) {
    $idx = -1
    for ($i = 0; $i -lt $list.Count; $i++) {
        if ($list[$i].Identifier -eq $id) { $idx = $i; break }
    }

    if ($Undo) {
        if ($idx -ge 0 -and $list[$idx].Behavior -eq $RemoveBehavior) {
            $list.RemoveAt($idx)
            Write-Host "  undo: убрал Remove у $($TargetIcons[$id])"
        } else {
            Write-Host "  undo: у $($TargetIcons[$id]) записи Remove нет, пропуск"
        }
    } else {
        if ($idx -ge 0) {
            $list[$idx].Behavior = $RemoveBehavior
        } else {
            $list.Add([pscustomobject]@{ Identifier = $id; Behavior = $RemoveBehavior })
        }
        Write-Host "  apply: $($TargetIcons[$id]) -> Remove (3)"
    }
}

$json.NotifyIconBehaviors = $list.ToArray()

# -- сохраняем через временный файл, с проверкой --
$tmp = "$SettingsFile.tmp"
$json | ConvertTo-Json -Depth 10 | Set-Content -Path $tmp -Encoding utf8

$check = Get-Content -Path $tmp -Raw | ConvertFrom-Json
foreach ($id in $TargetIcons.Keys) {
    $entry = $check.NotifyIconBehaviors | Where-Object { $_.Identifier -eq $id } | Select-Object -First 1
    $want = if ($Undo) { $null } else { $RemoveBehavior }
    $have = if ($entry) { $entry.Behavior } else { $null }
    if ($have -ne $want) { throw "Проверка перед записью не прошла: $id Behavior = '$have', ожидалось '$want'" }
}
Write-Host '-- обязательные ключи перед записью'
Test-RequiredSettings -Json $check | Out-Null

if (-not $NoRestart) {
    Write-Host '-- остановка RetroBar (чтобы не перезаписал файл из памяти)'
    Stop-RetroBar
}

try {
    Move-Item -Path $tmp -Destination $SettingsFile -Force
    Write-Host "  записано: $SettingsFile"
}
finally {
    if (Test-Path $tmp) { Remove-Item $tmp -Force }
    if (-not $NoRestart) {
        Write-Host '-- запуск RetroBar'
        Start-RetroBar
    }
}

$final = Get-Content -Path $SettingsFile -Raw | ConvertFrom-Json
Write-Host '-- итог в файле'
foreach ($id in $TargetIcons.Keys) {
    $entry = $final.NotifyIconBehaviors | Where-Object { $_.Identifier -eq $id } | Select-Object -First 1
    $shown = if ($entry) { $entry.Behavior } else { '<нет записи>' }
    Write-Host ("  {0}  Behavior = {1}" -f $TargetIcons[$id], $shown)
}
Write-Host '-- ожидаемо: в трее нет Meet Now и нет системного значка громкости, EarTrumpet на месте.'
