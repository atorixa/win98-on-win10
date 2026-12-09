<#
  12-OpenShell.ps1  —  configure Open-Shell as a Windows 98 Start menu
  -----------------------------------------------------------------
  Open-Shell ships a "Classic Skin" that is a faithful Win9x/2000 menu.
  Settings live in HKCU\Software\OpenShell\StartMenu\Settings and are read
  when StartMenu.exe starts.

    MenuStyle      Classic1    one-column classic menu
    SkinC1         Classic Skin
    StartButtonType ClasicButton (sic - that is the real enum value)

  Deliberately NOT enabling CustomTaskbar: RetroBar owns the taskbar, and
  two taskbar renderers fight each other.

  Usage: pwsh 12-OpenShell.ps1 [-Restart]
#>

[CmdletBinding()]
param([switch]$Restart)

$ErrorActionPreference = 'Continue'
$LogFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'logs\fixes.log'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null
function Say {
    param([string]$Message, [string]$Color = 'Gray')
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message
    Add-Content -Path $LogFile -Value $line
    Write-Host $line -ForegroundColor $Color
}

$key = 'HKCU:\Software\OpenShell\StartMenu\Settings'
if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }

$settings = [ordered]@{
    'EnableStartMenu'  = 1
    'MenuStyle'        = 'Classic1'
    'SkinC1'           = 'Classic Skin'
    'StartButtonType'  = 'ClasicButton'
    'ShowAllPrograms'  = 1
    'AllProgramsFlyout' = 0
    'JumpToDesktop'    = 1
    'ShowShutdownButton' = 1
    'ShutdownCommand'  = 0
    'LangOverride'     = 0
    'AutoStartMenu'    = 0
}
foreach ($name in $settings.Keys) {
    $value = $settings[$name]
    $type = if ($value -is [int]) { 'DWord' } else { 'String' }
    New-ItemProperty -Path $key -Name $name -Value $value -PropertyType $type -Force | Out-Null
    Say ("set {0} = {1}" -f $name, $value)
}

Say '--- current settings ---'
Get-ItemProperty $key | Select-Object * -ExcludeProperty PS* | Format-List | Out-String | Write-Host

if ($Restart) {
    Say 'Restarting Open-Shell and Explorer...'
    Get-Process StartMenu -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 2
    Start-Process 'C:\Program Files\Open-Shell\StartMenu.exe'
    Start-Sleep -Seconds 2
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 3
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    Start-Sleep -Seconds 2
    $p = Get-Process explorer -ErrorAction SilentlyContinue
    if ($p) { Say "Explorer restarted (PID $($p.Id))" 'Green' }
}

Say '=== DONE ===' 'Cyan'
