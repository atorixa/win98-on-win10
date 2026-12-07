<#
  06-Colors.ps1  —  apply a wallpaper-derived classic colour scheme
  ---------------------------------------------------------------
  Writes HKCU\Control Panel\Colors, then broadcasts WM_SETTINGCHANGE
  and restarts Explorer so every window picks it up.

  Palettes are stored in state\palettes\*.ps1 so switching back is one call:
      pwsh 06-Colors.ps1 -Palette plum
      pwsh 06-Colors.ps1 -Palette original      (restores Win10 defaults)

  Original colours are already captured in the registry backup and can also
  be restored with 99-Rollback.ps1.
#>

[CmdletBinding()]
param(
    [string]$Palette = 'plum',
    [switch]$NoRestartExplorer
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$StateDir = Join-Path $Root 'state'

# ---------------------------------------------------------------- palettes
$palettes = @{

    # Derived from the wallpaper this project was tuned on
    #   dominant: #302040 #403050 #504060  | light: #E0D0E0 #D0C0D0 | accent: #F0B0C0
    'plum' = [ordered]@{
        ActiveTitle           = '74 58 92'      # #4A3A5C
        InactiveTitle         = '58 47 71'      # #3A2F47
        TitleText             = '247 244 248'   # #F7F4F8
        InactiveTitleText     = '200 190 208'   # #C8BED0
        GradientActiveTitle   = '74 58 92'
        GradientInactiveTitle = '58 47 71'
        ButtonFace            = '217 210 222'   # #D9D2DE
        ButtonText            = '26 20 31'      # #1A141F
        ButtonShadow          = '140 130 148'   # #8C8294
        ButtonDkShadow        = '58 47 71'
        ButtonHilight         = '255 255 255'
        ButtonLight           = '236 230 240'   # #ECE6F0
        ButtonAlternateFace  = '217 210 222'
        Window                = '251 249 252'   # #FBF9FC
        WindowText            = '26 20 31'
        WindowFrame           = '74 58 92'
        Menu                  = '228 221 232'   # #E4DDE8
        MenuBar               = '228 221 232'
        MenuText              = '26 20 31'
        MenuHilight           = '122 84 152'    # #7A5498
        Hilight               = '122 84 152'
        HilightText           = '255 255 255'
        HotTrackingColor      = '160 80 140'    # #A0508C
        GrayText              = '138 128 144'   # #8A8090
        Scrollbar             = '217 210 222'
        InfoWindow            = '255 243 214'   # #FFF3D6
        InfoText              = '26 20 31'
        AppWorkspace          = '58 47 71'
        Background            = '42 31 53'      # #2A1F35
        ActiveBorder          = '217 210 222'
        InactiveBorder        = '200 190 208'
    }

    # Values Windows 10 shipped with on this machine (captured 2026-12-07)
    'original' = [ordered]@{
        ActiveTitle           = '153 180 209'
        InactiveTitle         = '191 205 219'
        TitleText             = '0 0 0'
        InactiveTitleText     = '0 0 0'
        GradientActiveTitle   = '185 209 234'
        GradientInactiveTitle = '215 228 242'
        ButtonFace            = '240 240 240'
        ButtonText            = '0 0 0'
        ButtonShadow          = '160 160 160'
        ButtonDkShadow        = '105 105 105'
        ButtonHilight         = '255 255 255'
        ButtonLight           = '227 227 227'
        ButtonAlternateFace  = '0 0 0'
        Window                = '255 255 255'
        WindowText            = '0 0 0'
        WindowFrame           = '100 100 100'
        Menu                  = '240 240 240'
        MenuBar               = '240 240 240'
        MenuText              = '0 0 0'
        MenuHilight           = '0 120 215'
        Hilight               = '0 120 215'
        HilightText           = '255 255 255'
        HotTrackingColor      = '0 102 204'
        GrayText              = '109 109 109'
        Scrollbar             = '200 200 200'
        InfoWindow            = '255 255 225'
        InfoText              = '0 0 0'
        AppWorkspace          = '171 171 171'
        Background            = '0 0 0'
        ActiveBorder          = '180 180 180'
        InactiveBorder        = '244 247 252'
    }
}

if (-not $palettes.ContainsKey($Palette)) {
    "Unknown palette '$Palette'. Available: " + ($palettes.Keys -join ', ')
    exit 1
}

$colors = $palettes[$Palette]
$key = 'HKCU:\Control Panel\Colors'
New-Item -ItemType Directory -Path (Join-Path $StateDir 'palettes') -Force | Out-Null

# remember what was there before the first switch
$snapshot = Join-Path $StateDir "colors-before-$Palette.json"
if (-not (Test-Path $snapshot)) {
    Get-ItemProperty $key | Select-Object * -ExcludeProperty PS* |
        ConvertTo-Json -Depth 3 | Out-File $snapshot -Encoding utf8
}

foreach ($name in $colors.Keys) {
    New-ItemProperty -Path $key -Name $name -Value $colors[$name] -PropertyType String -Force | Out-Null
}
"Applied palette '$Palette' ($($colors.Count) colours)"

# save the palette definition next to the script for reuse
$colors | ConvertTo-Json | Out-File (Join-Path $StateDir "palettes\$Palette.json") -Encoding utf8

# broadcast the change to every running process
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class SettingChange {
  [DllImport("user32.dll", CharSet=CharSet.Auto, SetLastError=true)]
  public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
}
"@
$HWND_BROADCAST = [IntPtr]0xffff
$WM_SETTINGCHANGE = 0x1A
$result = [UIntPtr]::Zero
[void][SettingChange]::SendMessageTimeout($HWND_BROADCAST, $WM_SETTINGCHANGE, [UIntPtr]::Zero, 'ImmersiveColorSet', 2, 300, [ref]$result)
"Broadcast WM_SETTINGCHANGE"

if (-not $NoRestartExplorer) {
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 3
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    Start-Sleep -Seconds 2
    $p = Get-Process explorer -ErrorAction SilentlyContinue
    if ($p) { "Explorer restarted (PID $($p.Id))" } else { "Explorer did not restart" }
}

