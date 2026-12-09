<#
  13-Icons.ps1  -  Windows 98 shell icons
  ----------------------------------------
  Builds real multi-size .ico files (16/32/48, PNG-compressed) from the
  Windows 98 icon pack, then points the shell at them through per-user
  registry keys. No system files are patched, no resources rewritten.

  What actually drives the icons on this build (verified on 19044):

    1. HKCU\...\Explorer\CLSID\{GUID}\DefaultIcon
       -> the key's DEFAULT value ("(default)"), not a value named "Default".
       Used by This PC, Recycle Bin, Network, Control Panel and the known
       folders. This is the one that works for namespace icons.

    2. HKCU\Software\Classes\{Folder,Directory,txtfile}\DefaultIcon
       -> class overrides. Unlike Shell Icons these are honoured by the
       shell; they change every folder / .txt file icon in the session.

    3. HKCU\...\Explorer\Shell Icons  (legacy)
       -> still written for slots 0..11, but 19044 ignores it: a probe with
       SHGetFileInfo returns imageres.dll even after an Explorer restart.
       Kept because it is the documented legacy path and costs nothing.

  IMPORTANT: icon overrides are invisible until iconcache_*.db is rebuilt.
  The script stops Explorer, deletes the cache, runs ie4uinit -ClearIconCache,
  restarts Explorer and broadcasts ie4uinit -show.
  Use -NoRestart to write the registry without touching Explorer (the icons
  then appear on the next Explorer restart / reboot).

  Usage:  pwsh 13-Icons.ps1
          pwsh 13-Icons.ps1 -NoRestart
          pwsh 13-Icons.ps1 -Undo
          pwsh 13-Icons.ps1 -Undo -NoRestart
#>

[CmdletBinding()]
param(
    [switch]$Undo,
    [switch]$NoRestart
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$Root = Split-Path -Parent $PSScriptRoot
$PackDir   = Join-Path $Root 'staging\win98icons'
$IcoDir    = Join-Path $Root 'state\ico'
$LogFile   = Join-Path $Root 'logs\icons.log'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null
$StateFile = Join-Path $Root 'state\icons-backup.json'

function Say {
    param([string]$Message, [string]$Color = 'Gray')
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message
    Add-Content -Path $LogFile -Value $line
    Write-Host $line -ForegroundColor $Color
}

$shellIconsKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons'
$clsidKey      = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID'
$classesKey    = 'HKCU:\Software\Classes'

# ---------------------------------------------------------------- helpers

function Read-KeyValues {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $h = [ordered]@{}
    $item = Get-Item -LiteralPath $Path
    foreach ($n in $item.GetValueNames()) {
        $name = if ($n -eq '') { '(default)' } else { $n }
        $h[$name] = $item.GetValue($n)
    }
    return $h
}

function Write-DefaultIcon {
    param([string]$Path, [string]$Value)
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    Set-ItemProperty -LiteralPath $Path -Name '(default)' -Value $Value -Type String
    # older builds of this script wrote a value *named* "Default"; it does
    # nothing but confuses later inspections, so drop it.
    if ((Get-Item -LiteralPath $Path).GetValueNames() -contains 'Default') {
        Remove-ItemProperty -LiteralPath $Path -Name 'Default'
    }
}

function Restore-Path {
    param([string]$Path, $Values)
    if ($null -eq $Values) {
        if (Test-Path -LiteralPath $Path) {
            Remove-Item -LiteralPath $Path -Recurse -Force
            Say "removed $Path"
        }
        return
    }
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    foreach ($vn in $Values.PSObject.Properties.Name) {
        Set-ItemProperty -LiteralPath $Path -Name $vn -Value $Values.$vn -Type String
    }
    Say "restored $Path"
}

function Reset-IconCache {
    $procs = @()
    try { $procs = @(Get-Process -Name explorer -ErrorAction Stop) } catch { $procs = @() }
    if ($procs.Count -gt 0) {
        $procs | Stop-Process -Force
        Say "stopped $($procs.Count) explorer process(es)"
    }
    Start-Sleep -Seconds 3

    $cacheDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'
    $failed = 0
    $cacheFiles = @(Get-ChildItem -LiteralPath $cacheDir -Filter 'iconcache*.db' -Force -ErrorAction Stop)
    foreach ($f in $cacheFiles) {
        try {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
            Say ("deleted {0}" -f $f.Name)
        } catch {
            Say ("FAILED to delete {0}: {1}" -f $f.Name, $_.Exception.Message) 'Red'
            $failed++
        }
    }
    $legacy = Join-Path $env:LOCALAPPDATA 'IconCache.db'
    if (Test-Path -LiteralPath $legacy) { Remove-Item -LiteralPath $legacy -Force }

    $ie4uinit = Join-Path $env:SystemRoot 'System32\ie4uinit.exe'
    if (Test-Path -LiteralPath $ie4uinit) {
        $p = Start-Process -FilePath $ie4uinit -ArgumentList '-ClearIconCache' -Wait -PassThru -NoNewWindow
        Say "ie4uinit -ClearIconCache exit=$($p.ExitCode)"
    }
    Start-Process -FilePath 'explorer.exe'
    Start-Sleep -Seconds 4
    if (Test-Path -LiteralPath $ie4uinit) {
        $p = Start-Process -FilePath $ie4uinit -ArgumentList '-show' -Wait -PassThru -NoNewWindow
        Say "ie4uinit -show exit=$($p.ExitCode)"
    }
    Start-Sleep -Seconds 2
    if ($failed -gt 0) { Say "$failed cache file(s) could not be deleted (locked by another shell process)" 'Red' }
}

function Show-ShellIcons {
    if ($NoRestart) {
        $ie4uinit = Join-Path $env:SystemRoot 'System32\ie4uinit.exe'
        if (Test-Path -LiteralPath $ie4uinit) {
            $p = Start-Process -FilePath $ie4uinit -ArgumentList '-show' -Wait -PassThru -NoNewWindow
            Say "ie4uinit -show exit=$($p.ExitCode)  (-NoRestart: Explorer untouched)"
        }
        return
    }
    Reset-IconCache
}

# ---------------------------------------------------------------- targets

$clsidTargets = [ordered]@{
    '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' = 'This PC'
    '{645FF040-5081-101B-9F08-00AA002F954E}' = 'Recycle Bin'
    '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}' = 'Network'
    '{21EC2020-3AEA-1069-A2DD-08002B30309D}' = 'Control Panel'
}
$knownFolders = [ordered]@{
    '{088e3905-0323-4b02-9826-5d99428e115f}' = 'Desktop'
    '{d3162b92-9365-467a-956b-92703aca08af}' = 'Documents'
    '{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}' = 'Downloads'
    '{f86fa3ab-70d2-4fc7-9c99-fcbf05467f3a}' = 'Music'
    '{24ad3ad4-a569-4530-98e1-ab02f9417aa8}' = 'Pictures'
    '{3dfdf296-dbec-4fb4-81d1-6a3438bcf4de}' = 'Videos'
}
$classTargets = [ordered]@{
    "$classesKey\Folder\DefaultIcon"    = 'every folder'
    "$classesKey\Directory\DefaultIcon" = 'every filesystem directory'
    "$classesKey\txtfile\DefaultIcon"   = '.txt files'
}

$managedPaths = [ordered]@{ $shellIconsKey = 'Shell Icons (legacy)' }
foreach ($g in $clsidTargets.Keys)  { $managedPaths[(Join-Path (Join-Path $clsidKey $g) 'DefaultIcon')] = $clsidTargets[$g] }
foreach ($g in $knownFolders.Keys)  { $managedPaths[(Join-Path (Join-Path $clsidKey $g) 'DefaultIcon')] = $knownFolders[$g] }
foreach ($p in $classTargets.Keys)  { $managedPaths[$p] = $classTargets[$p] }

# .txt is owned by a per-user handler here (UserChoice -> Applications\notepad++.exe),
# and that ProgId's icon beats txtfile\DefaultIcon. Override the ProgId too.
$userChoice = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.txt\UserChoice'
$txtProgIdPath = $null
if (Test-Path -LiteralPath $userChoice) {
    $progId = (Get-ItemProperty -LiteralPath $userChoice).ProgId
    if ($progId) {
        $txtProgIdPath = "$classesKey\$progId\DefaultIcon"
        $managedPaths[$txtProgIdPath] = ".txt handler ($progId)"
    }
}

# ---------------------------------------------------------------- undo

if ($Undo) {
    Say '--- removing icon overrides ---' 'Cyan'
    if (Test-Path -LiteralPath $StateFile) {
        $saved = Get-Content -LiteralPath $StateFile -Raw | ConvertFrom-Json
        $restored = 0
        if ($saved.PSObject.Properties.Name -contains 'values') {
            foreach ($path in $saved.values.PSObject.Properties.Name) {
                Restore-Path -Path $path -Values $saved.values.$path
                $restored++
            }
            foreach ($path in $managedPaths.Keys) {
                if ($saved.values.PSObject.Properties.Name -notcontains $path) {
                    Restore-Path -Path $path -Values $null
                }
            }
        } else {
            Say 'legacy snapshot format - falling back to blind removal' 'Yellow'
            if (Test-Path $shellIconsKey) { Remove-Item $shellIconsKey -Recurse -Force }
            foreach ($path in $managedPaths.Keys) {
                if ($path -ne $shellIconsKey) { Restore-Path -Path $path -Values $null }
            }
        }
        Say "restored $restored path(s) from snapshot" 'Green'
    } else {
        Say 'no state\icons-backup.json - deleting keys blind' 'Yellow'
        foreach ($path in $managedPaths.Keys) { Restore-Path -Path $path -Values $null }
    }
    Show-ShellIcons
    Say '=== DONE (Undo) ===' 'Cyan'
    exit
}

# ---------------------------------------------------------------- build

$PackRoot = Join-Path $PackDir 'Win98-Icons-main\icons'
if (-not (Test-Path -LiteralPath $PackRoot)) {
    if (-not (Test-Path -LiteralPath $PackDir)) { Say "icon pack missing at $PackDir" 'Red'; exit 1 }
    $PackRoot = $PackDir
}
New-Item -ItemType Directory -Path $IcoDir -Force | Out-Null

$pngs = @(Get-ChildItem -LiteralPath $PackRoot -Filter *.png -Recurse -ErrorAction Stop)
Say "icon pack: $PackRoot ($($pngs.Count) png)"

function New-IcoFromPngs {
    param([string[]]$Paths, [string]$OutPath)
    $paths = @($Paths | Where-Object { $_ })
    if ($paths.Count -eq 0) { return $false }

    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    $bw.Write([UInt16]0)
    $bw.Write([UInt16]1)
    $bw.Write([UInt16]$paths.Count)

    $offset = 6 + 16 * $paths.Count
    $blobs = @()
    foreach ($p in $paths) {
        $bytes = [System.IO.File]::ReadAllBytes($p)
        if (-not ($bytes[0] -eq 0x89 -and $bytes[1] -eq 0x50 -and $bytes[2] -eq 0x4E -and $bytes[3] -eq 0x47)) {
            throw "not a PNG: $p"
        }
        $img = [System.Drawing.Image]::FromFile($p)
        $w = [int]$img.Width; $h = [int]$img.Height
        $img.Dispose()

        $bw.Write([byte]($(if ($w -ge 256) { 0 } else { $w })))
        $bw.Write([byte]($(if ($h -ge 256) { 0 } else { $h })))
        $bw.Write([byte]0)   # palette
        $bw.Write([byte]0)   # reserved
        $bw.Write([UInt16]1) # planes
        $bw.Write([UInt16]32)
        $bw.Write([UInt32]$bytes.Length)
        $bw.Write([UInt32]$offset)
        $offset += $bytes.Length
        $blobs += , $bytes
    }
    foreach ($b in $blobs) { $bw.Write($b) }
    $bw.Flush()
    [System.IO.File]::WriteAllBytes($OutPath, $ms.ToArray())
    $bw.Dispose(); $ms.Dispose()
    return $true
}

function Test-IcoFile {
    param([string]$Path, [int]$Expected)
    $b = [System.IO.File]::ReadAllBytes($Path)
    if ($b.Length -lt 22) { return "too small ($($b.Length) bytes)" }
    $n = [BitConverter]::ToUInt16($b, 4)
    if ($n -ne $Expected) { return "entry count $n, expected $Expected" }
    $sizes = @()
    for ($i = 0; $i -lt $n; $i++) {
        $o = 6 + 16 * $i
        $w = if ($b[$o] -eq 0) { 256 } else { $b[$o] }
        $len = [BitConverter]::ToUInt32($b, $o + 8)
        $off = [BitConverter]::ToUInt32($b, $o + 12)
        if ($off + $len -gt $b.Length) { return "entry $i points outside the file" }
        if (-not ($b[$off] -eq 0x89 -and $b[$off + 1] -eq 0x50)) { return "entry $i is not PNG data" }
        $sizes += $w
    }
    return "ok ($($sizes -join '/'))"
}

# name in pack -> ico file we produce
$sources = [ordered]@{
    'folder_closed' = 'directory_closed'
    'computer'      = 'computer_explorer'   # Win98 "My Computer": monitor + keyboard + window on screen
    'hdd'           = 'hard_disk_drive'
    'cdrom'         = 'cd_drive'
    'floppy'        = 'floppy_drive_3_5'
    'network'       = 'network_normal_two_pcs'
    'recycle_empty' = 'recycle_bin_empty'
    'recycle_full'  = 'recycle_bin_full'
    'controlpanel'  = 'directory_control_panel'
    'document'      = 'document'
    'exe'           = 'executable'
    'textfile'      = 'notepad_file'
}

$built = @{}
foreach ($target in $sources.Keys) {
    $base = $sources[$target]
    $variants = @($pngs | Where-Object { $_.BaseName -match "^$([regex]::Escape($base))(-\d+)?$" } | Sort-Object Name)
    if ($variants.Count -eq 0) {
        Say "skip $target (no files for '$base')" 'Yellow'
        continue
    }
    # prefer one icon per size: 16, 32, 48
    $bySize = @{}
    foreach ($v in $variants) {
        $img = [System.Drawing.Image]::FromFile($v.FullName)
        $sz = "$($img.Width)"
        $img.Dispose()
        if (-not $bySize.ContainsKey($sz)) { $bySize[$sz] = $v.FullName }
    }
    $pick = @()
    foreach ($sz in '16', '32', '48') { if ($bySize.ContainsKey($sz)) { $pick += $bySize[$sz] } }
    if ($pick.Count -eq 0) { $pick = @($variants[0].FullName) }

    $out = Join-Path $IcoDir "$target.ico"
    if (New-IcoFromPngs -Paths $pick -OutPath $out) {
        $check = Test-IcoFile -Path $out -Expected $pick.Count
        if ($check -like 'ok*') {
            Say ("built {0,-16} {1}  {2}" -f "$target.ico", $pick.Count, $check) 'Green'
            $built[$target] = $out
        } else {
            Say ("BAD  {0,-16} {1}" -f "$target.ico", $check) 'Red'
        }
    }
}

if ($built.Count -eq 0) { Say 'nothing built - aborting' 'Red'; exit 1 }

# ---------------------------------------------------------------- backup

if (-not (Test-Path -LiteralPath $StateFile)) {
    $snap = [ordered]@{ createdUtc = (Get-Date).ToString('o'); values = [ordered]@{} }
    foreach ($path in $managedPaths.Keys) { $snap.values[$path] = Read-KeyValues -Path $path }
    $snap | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $StateFile -Encoding UTF8
    Say "saved pre-change registry snapshot -> $StateFile"
}

$BackupDir = Join-Path $Root ('backup\icons-' + (Get-Date -Format 'yyyy-MM-dd_HHmmss'))
New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
& reg.exe export 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID' (Join-Path $BackupDir 'Explorer-CLSID.reg') /y | Out-Null
& reg.exe export 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons' (Join-Path $BackupDir 'ShellIcons.reg') /y | Out-Null
Say "registry exported -> $BackupDir"

# ---------------------------------------------------------------- apply

# 1. legacy Shell Icons (inert on 19044, kept for completeness)
if (-not (Test-Path $shellIconsKey)) { New-Item -Path $shellIconsKey -Force | Out-Null }
$slots = [ordered]@{
    '0'  = 'document'
    '1'  = 'document'
    '2'  = 'exe'
    '3'  = 'folder_closed'
    '6'  = 'floppy'
    '8'  = 'hdd'
    '9'  = 'network'
    '10' = 'cdrom'
    '11' = 'hdd'
}
foreach ($slot in $slots.Keys) {
    if (-not $built.ContainsKey($slots[$slot])) { continue }
    Set-ItemProperty -Path $shellIconsKey -Name $slot -Value $built[$slots[$slot]] -Type String
}
Say "Shell Icons written ($($slots.Count) slots, legacy)"

# 2. CLSID icons - (Default) is the value name the shell reads
$clsidMap = [ordered]@{
    '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' = [ordered]@{ '(default)' = 'computer' }
    '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}' = [ordered]@{ '(default)' = 'network' }
    '{21EC2020-3AEA-1069-A2DD-08002B30309D}' = [ordered]@{ '(default)' = 'controlpanel' }
    '{645FF040-5081-101B-9F08-00AA002F954E}' = [ordered]@{
        '(default)' = 'recycle_empty'
        'Empty'     = 'recycle_empty'
        'Full'      = 'recycle_full'
    }
}
foreach ($g in $clsidMap.Keys) {
    $p = Join-Path (Join-Path $clsidKey $g) 'DefaultIcon'
    $wrote = @()
    foreach ($vn in $clsidMap[$g].Keys) {
        $iconName = $clsidMap[$g][$vn]
        if (-not $built.ContainsKey($iconName)) { continue }
        if ($vn -eq '(default)') {
            Write-DefaultIcon -Path $p -Value $built[$iconName]
        } else {
            if (-not (Test-Path -LiteralPath $p)) { New-Item -Path $p -Force | Out-Null }
            Set-ItemProperty -LiteralPath $p -Name $vn -Value $built[$iconName] -Type String
        }
        $wrote += $vn
    }
    Say ("{0,-16} {1} -> {2}" -f $clsidTargets[$g], $g, ($wrote -join ', '))
}

# 3. known folders
foreach ($g in $knownFolders.Keys) {
    if (-not $built.ContainsKey('folder_closed')) { break }
    Write-DefaultIcon -Path (Join-Path (Join-Path $clsidKey $g) 'DefaultIcon') -Value $built['folder_closed']
}
Say "known folders written ($($knownFolders.Count))"

# 4. class overrides - this is what replaces Shell Icons for folders / .txt
if ($built.ContainsKey('folder_closed')) {
    Write-DefaultIcon -Path "$classesKey\Folder\DefaultIcon"    -Value $built['folder_closed']
    Write-DefaultIcon -Path "$classesKey\Directory\DefaultIcon" -Value $built['folder_closed']
    Say 'class Folder + Directory -> folder_closed.ico' 'Green'
}
if ($built.ContainsKey('textfile')) {
    Write-DefaultIcon -Path "$classesKey\txtfile\DefaultIcon" -Value $built['textfile']
    Say 'class txtfile -> textfile.ico' 'Green'
    if ($txtProgIdPath) {
        Write-DefaultIcon -Path $txtProgIdPath -Value $built['textfile']
        Say "class $($txtProgIdPath.Split('\')[-2]) -> textfile.ico (.txt handler)" 'Green'
    }
}

# ---------------------------------------------------------------- verify

foreach ($path in $managedPaths.Keys) {
    $label = $managedPaths[$path]
    if ($path -eq $shellIconsKey) { continue }
    $v = $null
    try { $v = (Get-ItemProperty -LiteralPath $path).'(default)' } catch { $v = $null }
    $ok = $v -and (Test-Path -LiteralPath $v)
    Say ("verify {0,-30} {1} [{2}]" -f $label, $v, $(if ($ok) { 'exists' } else { 'MISSING' })) $(if ($ok) { 'Green' } else { 'Red' })
}

Show-ShellIcons
Say '=== DONE ===' 'Cyan'
