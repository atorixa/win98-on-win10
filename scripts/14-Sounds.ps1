<#
  14-Sounds.ps1  —  Windows 98 style sound scheme
  ------------------------------------------------
  Converts the Win9x sound pack (Ogg) to WAV with ffmpeg and assigns the
  files to Windows sound events through HKCU\AppEvents\Schemes.

  Nothing is copied into C:\Windows\Media and no system files are touched;
  the .wav files live in the mod folder and are referenced by path.

  Usage:  pwsh 14-Sounds.ps1
          pwsh 14-Sounds.ps1 -Undo
#>

[CmdletBinding()]
param([switch]$Undo)

$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot
$PackSrc  = Join-Path $Root 'staging\sounds'
$WavDir   = Join-Path $Root 'state\sounds'
$LogFile  = Join-Path $Root 'logs\sounds.log'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null

function Say {
    param([string]$Message, [string]$Color = 'Gray')
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message
    Add-Content -Path $LogFile -Value $line
    Write-Host $line -ForegroundColor $Color
}

# event -> source file in the pack
$map = [ordered]@{
    'SystemAsterisk'    = 'dialog-information.oga'
    'SystemExclamation' = 'dialog-warning.oga'
    'SystemHand'        = 'dialog-error-critical.oga'
    'SystemQuestion'    = 'dialog-question.oga'
    'SystemStart'       = 'desktop-login.oga'
    'SystemExit'        = 'desktop-logout.oga'
    'AppGPFault'        = 'dialog-error.oga'
    'MenuCommand'       = 'button-pressed.oga'
    'MenuPopup'         = 'button-pressed.oga'
    'Notify'            = 'message-attention.oga'
    'MailBeep'          = 'youve-got-mail-101soundboards.oga'
}

if ($Undo) {
    Say '--- clearing sound assignments ---' 'Cyan'
    foreach ($ev in $map.Keys) {
        $p = "HKCU:\AppEvents\Schemes\Apps\.Default\$ev\.Current"
        if (Test-Path $p) { Remove-ItemProperty -Path $p -Name '(default)' -ErrorAction SilentlyContinue }
    }
    $rb = 'HKCU:\AppEvents\Schemes\Apps\Explorer\EmptyRecycleBin\.Current'
    if (Test-Path $rb) { Remove-ItemProperty -Path $rb -Name '(default)' -ErrorAction SilentlyContinue }
    Say 'sound events reset to (None)' 'Yellow'
    Say '=== DONE (Undo) ===' 'Cyan'
    exit
}

if (-not (Test-Path $PackSrc)) { Say "sound pack missing at $PackSrc" 'Red'; exit 1 }
New-Item -ItemType Directory -Path $WavDir -Force | Out-Null

$ffmpeg = (Get-Command ffmpeg -ErrorAction SilentlyContinue).Source
if (-not $ffmpeg) { Say 'ffmpeg not found in PATH' 'Red'; exit 1 }

$converted = @{}
foreach ($ev in $map.Keys) {
    $srcName = $map[$ev]
    $srcFile = Join-Path $PackSrc $srcName
    if (-not (Test-Path $srcFile)) { Say "missing source: $srcName" 'Yellow'; continue }
    $outFile = Join-Path $WavDir ("{0}.wav" -f $ev)
    & $ffmpeg -y -loglevel error -i $srcFile -ar 22050 -ac 1 -c:a pcm_s16le $outFile 2>&1 | Out-Null
    if ((Test-Path $outFile) -and (Get-Item $outFile).Length -gt 1000) {
        Say ("converted {0,-18} <- {1}" -f "$ev.wav", $srcName) 'Green'
        $converted[$ev] = $outFile
    } else {
        Say "conversion failed: $srcName" 'Red'
    }
}

# recycle bin sound lives under the Explorer app
$trash = Join-Path $PackSrc 'trash-empty.oga'
if (Test-Path $trash) {
    $outFile = Join-Path $WavDir 'EmptyRecycleBin.wav'
    & $ffmpeg -y -loglevel error -i $trash -ar 22050 -ac 1 -c:a pcm_s16le $outFile 2>&1 | Out-Null
    if ((Test-Path $outFile) -and (Get-Item $outFile).Length -gt 1000) {
        Say 'converted EmptyRecycleBin.wav' 'Green'
        $converted['EmptyRecycleBin'] = $outFile
    }
}

if ($converted.Count -eq 0) { Say 'nothing converted - aborting' 'Red'; exit 1 }

# ---------------------------------------------------------------- assign
foreach ($ev in $converted.Keys) {
    $app = if ($ev -eq 'EmptyRecycleBin') { 'Explorer' } else { '.Default' }
    $key = "HKCU:\AppEvents\Schemes\Apps\$app\$ev\.Current"
    if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
    Set-ItemProperty -Path $key -Name '(default)' -Value $converted[$ev] -Type String -Force
    Say ("assigned {0}\{1} -> {2}" -f $app, $ev, (Split-Path $converted[$ev] -Leaf)) 'Green'
}

# make sure sound events are actually enabled
$sp = 'HKCU:\AppEvents\Schemes'
Say ("active scheme value: " + (Get-ItemProperty $sp -ErrorAction SilentlyContinue).'(default)')

Say '=== DONE ===' 'Cyan'
Say 'Play a test: pwsh -c "[console]::beep(800,150)"  /  open Windows sound settings'
