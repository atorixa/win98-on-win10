<#
  17-AutoPalette.ps1
  ------------------------------------------------------------------
  Derives the Windows 98 colour scheme from the current wallpaper and
  applies it live (SetSysColors) and persistently (Control Panel\Colors).

  The UI stays recognisably 98: light grey surfaces, dark title bar,
  one accent hue taken from the picture. Only the tint changes.

  Usage:
    pwsh 17-AutoPalette.ps1                 # apply once, from current wallpaper
    pwsh 17-AutoPalette.ps1 -Watch          # keep watching for wallpaper changes
    pwsh 17-AutoPalette.ps1 -Status         # what is active right now
    pwsh 17-AutoPalette.ps1 -FromFile <img> # derive from a specific image
#>

[CmdletBinding()]
param(
    [switch]$Watch,
    [switch]$Status,
    [string]$FromFile,
    [int]$IntervalSeconds = 5,
    [string]$StateFile = (Join-Path (Split-Path -Parent $PSScriptRoot) 'state\autopalette.json'),
    [string]$LogFile = (Join-Path (Split-Path -Parent $PSScriptRoot) 'logs\autopalette.log')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null

# ---------------------------------------------------------------- helpers

function Write-Log {
    param([string]$Message)
    $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -LiteralPath $LogFile -Value $line
    if (-not $Watch) { Write-Host $line }
}

function Convert-RgbToHsl {
    param([double]$R, [double]$G, [double]$B)
    $r = $R / 255.0; $g = $G / 255.0; $b = $B / 255.0
    $max = [Math]::Max($r, [Math]::Max($g, $b))
    $min = [Math]::Min($r, [Math]::Min($g, $b))
    $l = ($max + $min) / 2.0
    if ($max -eq $min) { return @(0.0, 0.0, $l) }
    $d = $max - $min
    $s = if ($l -gt 0.5) { $d / (2.0 - $max - $min) } else { $d / ($max + $min) }
    if ($max -eq $r) { $h = (($g - $b) / $d + $(if ($g -lt $b) { 6 } else { 0 })) }
    elseif ($max -eq $g) { $h = (($b - $r) / $d + 2) }
    else { $h = (($r - $g) / $d + 4) }
    return @(($h * 60.0), $s, $l)
}

function Convert-HslToRgb {
    param([double]$H, [double]$S, [double]$L)
    $H = (($H % 360) + 360) % 360
    if ($S -le 0) {
        $v = [int][Math]::Round($L * 255)
        return @($v, $v, $v)
    }
    $c = (1 - [Math]::Abs(2 * $L - 1)) * $S
    $x = $c * (1 - [Math]::Abs((($H / 60.0) % 2) - 1))
    $m = $L - $c / 2
    $r = 0.0; $g = 0.0; $b = 0.0
    if ($H -lt 60) { $r = $c; $g = $x }
    elseif ($H -lt 120) { $r = $x; $g = $c }
    elseif ($H -lt 180) { $g = $c; $b = $x }
    elseif ($H -lt 240) { $g = $x; $b = $c }
    elseif ($H -lt 300) { $r = $x; $b = $c }
    else { $r = $c; $b = $x }
    return @(
        [int][Math]::Round(($r + $m) * 255),
        [int][Math]::Round(($g + $m) * 255),
        [int][Math]::Round(($b + $m) * 255)
    )
}

function Get-Wallpaper {
    if ($FromFile) { return $FromFile }
    return (Get-ItemProperty 'HKCU:\Control Panel\Desktop' -ErrorAction Stop).WallPaper
}

function Get-ImageProfile {
    param([string]$Path)

    $img = [System.Drawing.Image]::FromFile($Path)
    try {
        $tw = 48; $th = 48
        $small = New-Object System.Drawing.Bitmap $tw, $th
        $g = [System.Drawing.Graphics]::FromImage($small)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.DrawImage($img, 0, 0, $tw, $th)
        $g.Dispose()

        $sx = 0.0; $sy = 0.0; $weight = 0.0; $sumL = 0.0; $n = 0
        for ($y = 0; $y -lt $th; $y++) {
            for ($x = 0; $x -lt $tw; $x++) {
                $c = $small.GetPixel($x, $y)
                $hsl = Convert-RgbToHsl $c.R $c.G $c.B
                $h = $hsl[0]; $s = $hsl[1]; $l = $hsl[2]
                $sumL += $l; $n++
                if ($s -lt 0.12) { continue }          # ignore near-grey
                if ($l -lt 0.06 -or $l -gt 0.96) { continue }
                # weight: saturated and mid-light colours matter most
                $w = $s * (1.0 - [Math]::Abs($l - 0.45) * 1.4)
                if ($w -le 0) { continue }
                $rad = $h * [Math]::PI / 180.0
                $sx += [Math]::Cos($rad) * $w
                $sy += [Math]::Sin($rad) * $w
                $weight += $w
            }
        }
        $small.Dispose()

        $hue = 270.0
        if ($weight -gt 0.05) {
            $hue = [Math]::Atan2($sy / $weight, $sx / $weight) * 180.0 / [Math]::PI
            if ($hue -lt 0) { $hue += 360 }
        }
        $avgL = if ($n -gt 0) { $sumL / $n } else { 0.5 }

        return [pscustomobject]@{
            Hue      = [Math]::Round($hue, 1)
            AvgLight = [Math]::Round($avgL, 3)
            SaturationWeight = [Math]::Round($weight, 3)
        }
    }
    finally { $img.Dispose() }
}

function New-Palette {
    param([double]$Hue, [double]$AvgLight)

    # A Win98 scheme is light grey with one tint. Keep luminance fixed so the
    # UI stays readable whatever the wallpaper looks like.
    $c = @{}
    $c['ActiveTitle']         = Convert-HslToRgb $Hue 0.26 0.30
    $c['InactiveTitle']       = Convert-HslToRgb $Hue 0.20 0.22
    $c['GradientActiveTitle'] = Convert-HslToRgb $Hue 0.26 0.36
    $c['GradientInactiveTitle'] = Convert-HslToRgb $Hue 0.20 0.28
    $c['TitleText']           = @(247, 244, 248)
    $c['InactiveTitleText']   = @(214, 208, 218)
    $c['ButtonFace']          = Convert-HslToRgb $Hue 0.10 0.855
    $c['ButtonShadow']        = Convert-HslToRgb $Hue 0.12 0.62
    $c['ButtonDkShadow']      = Convert-HslToRgb $Hue 0.20 0.34
    $c['ButtonLight']         = Convert-HslToRgb $Hue 0.10 0.93
    $c['ButtonHilight']       = @(255, 255, 255)
    $c['ButtonText']          = @(20, 18, 24)
    $c['Window']              = Convert-HslToRgb $Hue 0.06 0.985
    $c['WindowText']          = Convert-HslToRgb $Hue 0.22 0.10
    $c['WindowFrame']         = Convert-HslToRgb $Hue 0.26 0.30
    $c['Menu']                = Convert-HslToRgb $Hue 0.10 0.885
    $c['MenuBar']             = Convert-HslToRgb $Hue 0.10 0.885
    $c['MenuText']            = @(20, 18, 24)
    $c['Hilight']             = Convert-HslToRgb $Hue 0.44 0.45
    $c['MenuHilight']         = Convert-HslToRgb $Hue 0.44 0.45
    $c['HilightText']         = @(255, 255, 255)
    $c['HotTrackingColor']    = Convert-HslToRgb $Hue 0.60 0.42
    $c['GrayText']            = Convert-HslToRgb $Hue 0.08 0.55
    $c['Scrollbar']           = Convert-HslToRgb $Hue 0.10 0.855
    $c['ActiveBorder']        = Convert-HslToRgb $Hue 0.10 0.855
    $c['InactiveBorder']      = Convert-HslToRgb $Hue 0.09 0.80
    $c['AppWorkspace']        = Convert-HslToRgb $Hue 0.22 0.26
    $c['Background']          = Convert-HslToRgb $Hue 0.30 0.18
    $c['InfoWindow']          = Convert-HslToRgb $Hue 0.55 0.93
    $c['InfoText']            = @(20, 18, 24)

    return $c
}

# System colour indices for SetSysColors, mapped to our names.
# String keys on purpose: an ordered dictionary with integer keys is indexed
# positionally by PowerShell, which silently returns the wrong entry.
$sysColorMap = @{
    '0'  = 'Scrollbar'
    '1'  = 'Background'
    '2'  = 'ActiveTitle'
    '3'  = 'InactiveTitle'
    '4'  = 'Menu'
    '5'  = 'Window'
    '6'  = 'WindowFrame'
    '7'  = 'MenuText'
    '8'  = 'WindowText'
    '9'  = 'TitleText'
    '10' = 'ActiveBorder'
    '11' = 'InactiveBorder'
    '12' = 'AppWorkspace'
    '13' = 'Hilight'
    '14' = 'HilightText'
    '15' = 'ButtonFace'
    '16' = 'ButtonShadow'
    '17' = 'GrayText'
    '18' = 'ButtonText'
    '19' = 'InactiveTitleText'
    '20' = 'ButtonHilight'
    '21' = 'ButtonDkShadow'
    '22' = 'ButtonLight'
    '23' = 'InfoText'
    '24' = 'InfoWindow'
    '26' = 'HotTrackingColor'
    '27' = 'GradientActiveTitle'
    '28' = 'GradientInactiveTitle'
    '29' = 'MenuHilight'
    '30' = 'MenuBar'
}

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class SysColors {
    [DllImport("user32.dll")] public static extern bool SetSysColors(int count, int[] indices, int[] colors);
    [DllImport("user32.dll", CharSet=CharSet.Auto)] public static extern IntPtr SendMessageTimeout(IntPtr h, uint m, UIntPtr w, string l, uint f, uint t, out UIntPtr r);
}
"@

function ConvertTo-ColorRef {
    param($Triple)
    return [int]($Triple[0] -bor ($Triple[1] -shl 8) -bor ($Triple[2] -shl 16))
}

function Save-ColorsSnapshotOnce {
    # RESET-ALL restores the pre-project colours from state\colors-before-*.json.
    # Nothing created that file on a normal install, so the reset silently kept the
    # wallpaper palette. Take the snapshot the first time we are about to change them.
    param([string]$Dir)

    if (-not (Test-Path $Dir)) { New-Item -ItemType Directory -Path $Dir -Force | Out-Null }

    if (Get-ChildItem $Dir -Filter 'colors-before-*.json' -ErrorAction Ignore) { return }

    $props = Get-ItemProperty 'HKCU:\Control Panel\Colors'
    $data = [ordered]@{}
    foreach ($p in $props.PSObject.Properties) {
        if ($p.Name -like 'PS*') { continue }
        $data[$p.Name] = [string]$p.Value
    }

    $file = Join-Path $Dir ('colors-before-{0}.json' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $data | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $file -Encoding utf8
    Write-Log "colour snapshot -> $file"
}

function Apply-Palette {
    param([hashtable]$Palette)

    Save-ColorsSnapshotOnce -Dir (Join-Path (Split-Path -Parent $PSScriptRoot) 'state')

    # 1. persist
    foreach ($name in $Palette.Keys) {
        $t = $Palette[$name]
        $val = "{0} {1} {2}" -f $t[0], $t[1], $t[2]
        Set-ItemProperty -Path 'HKCU:\Control Panel\Colors' -Name $name -Value $val -Type String -Force
    }

    # 2. live
    $indices = New-Object System.Collections.Generic.List[int]
    $colors = New-Object System.Collections.Generic.List[int]
    foreach ($k in $sysColorMap.Keys) {
        $name = $sysColorMap[$k]
        if ($Palette.ContainsKey($name)) {
            $indices.Add([int]$k)
            $colors.Add((ConvertTo-ColorRef $Palette[$name]))
        }
    }
    $ok = [SysColors]::SetSysColors($indices.Count, $indices.ToArray(), $colors.ToArray())

    $res = [UIntPtr]::Zero
    [void][SysColors]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'ImmersiveColorSet', 2, 400, [ref]$res)

    return $ok
}

function Invoke-Cycle {
    $wp = Get-Wallpaper
    if (-not $wp -or -not (Test-Path -LiteralPath $wp)) {
        Write-Log "wallpaper not found: $wp"
        return
    }
    $info = Get-Item -LiteralPath $wp
    $signature = "{0}|{1}|{2}" -f $wp, $info.Length, $info.LastWriteTimeUtc.Ticks

    $previous = $null
    if (Test-Path -LiteralPath $StateFile) {
        try { $previous = Get-Content -LiteralPath $StateFile -Raw | ConvertFrom-Json } catch { }
    }

    if ($previous -and $previous.signature -eq $signature -and -not $FromFile) {
        if ($Watch) { return }
        Write-Log "palette already matches this wallpaper (hue $($previous.hue))"
        return
    }

    $profile = Get-ImageProfile -Path $wp
    $palette = New-Palette -Hue $profile.Hue -AvgLight $profile.AvgLight
    $ok = Apply-Palette -Palette $palette

    $record = [ordered]@{
        signature     = $signature
        wallpaper     = $wp
        hue           = $profile.Hue
        avgLightness  = $profile.AvgLight
        appliedUtc    = (Get-Date).ToUniversalTime().ToString('o')
        liveApplied   = [bool]$ok
    }
    [System.IO.File]::WriteAllText($StateFile, ($record | ConvertTo-Json -Depth 4))
    Write-Log ("applied palette from '{0}'  hue={1}  avgL={2}  live={3}" -f (Split-Path $wp -Leaf), $profile.Hue, $profile.AvgLight, $ok)
}

# ---------------------------------------------------------------- main

if ($Status) {
    $cur = Get-ItemProperty 'HKCU:\Control Panel\Colors'
    "ActiveTitle   : $($cur.ActiveTitle)"
    "ButtonFace    : $($cur.ButtonFace)"
    "Hilight       : $($cur.Hilight)"
    "Background    : $($cur.Background)"
    if (Test-Path -LiteralPath $StateFile) {
        $st = Get-Content -LiteralPath $StateFile -Raw | ConvertFrom-Json
        "wallpaper     : $($st.wallpaper)"
        "hue           : $($st.hue)"
        "applied (UTC) : $($st.appliedUtc)"
    }
    return
}

if ($Watch) {
    Write-Log "watching wallpaper, interval ${IntervalSeconds}s"
    while ($true) {
        try { Invoke-Cycle } catch { Write-Log ("error: {0}" -f $_.Exception.Message) }
        Start-Sleep -Seconds $IntervalSeconds
    }
}

Invoke-Cycle
