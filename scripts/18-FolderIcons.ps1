<#
  18-FolderIcons.ps1
  ------------------------------------------------------------------
  Gives the Windows 10 navigation pane the Windows 98 icons for the
  special folders: Desktop, Documents, Downloads, Music, Pictures, Videos.

  The pack only ships folder+documents and folder+movie variants, so the
  missing two (pictures, music) and Downloads are composed from the closed
  folder plus a small glyph, like Windows 98 did for My Pictures/My Music.

  Icons are written with DIB frames - the shell does not render
  PNG-compressed frames below 256x256.

  Usage:
    pwsh 18-FolderIcons.ps1           # build + apply
    pwsh 18-FolderIcons.ps1 -Build    # build only, no registry changes
#>

[CmdletBinding()]
param(
    [string]$PackRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) 'staging\win98icons\Win98-Icons-main\icons'),
    [string]$OutDir = (Join-Path (Split-Path -Parent $PSScriptRoot) 'state\folder-icons'),
    [switch]$Build
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# ---------------------------------------------------------------- png lookup

function Get-PngBySize {
    param([string]$Base, [int]$Size)
    $candidates = Get-ChildItem -LiteralPath $PackRoot -Filter "$Base-*.png" -File -ErrorAction Stop
    $best = $null
    foreach ($c in $candidates) {
        try {
            $img = [System.Drawing.Image]::FromFile($c.FullName)
            $w = $img.Width
            $img.Dispose()
            if ($w -eq $Size) { return $c.FullName }
            if (-not $best) { $best = $c.FullName }
        }
        catch { }
    }
    return $best
}

function New-Canvas {
    param([int]$Size)
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    return @($bmp, $g)
}

function Draw-Png {
    param([System.Drawing.Graphics]$G, [string]$Path, [int]$X, [int]$Y, [int]$Size)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return }
    $img = [System.Drawing.Image]::FromFile($Path)
    try { $G.DrawImage($img, $X, $Y, $Size, $Size) }
    finally { $img.Dispose() }
}

# ---------------------------------------------------------------- ico writing

function Convert-BitmapToDib {
    param([System.Drawing.Bitmap]$Bitmap)
    $w = $Bitmap.Width; $h = $Bitmap.Height
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    $bw.Write([int]40); $bw.Write([int]$w); $bw.Write([int]($h * 2))
    $bw.Write([int16]1); $bw.Write([int16]32); $bw.Write([int]0)
    $bw.Write([int]($w * $h * 4))
    $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0)
    for ($y = $h - 1; $y -ge 0; $y--) {
        for ($x = 0; $x -lt $w; $x++) {
            $c = $Bitmap.GetPixel($x, $y)
            $bw.Write([byte]$c.B); $bw.Write([byte]$c.G); $bw.Write([byte]$c.R); $bw.Write([byte]$c.A)
        }
    }
    $rowBytes = [int]([math]::Ceiling($w / 32.0) * 4)
    for ($y = $h - 1; $y -ge 0; $y--) {
        $row = New-Object byte[] $rowBytes
        for ($x = 0; $x -lt $w; $x++) {
            if ($Bitmap.GetPixel($x, $y).A -lt 128) {
                $row[[int][math]::Floor($x / 8)] = $row[[int][math]::Floor($x / 8)] -bor (1 -shl (7 - ($x % 8)))
            }
        }
        $bw.Write($row)
    }
    $bw.Flush()
    return $ms.ToArray()
}

function Write-Ico {
    param([System.Collections.Generic.List[object]]$Frames, [string]$Path)
    $out = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($out)
    $bw.Write([int16]0); $bw.Write([int16]1); $bw.Write([int16]$Frames.Count)
    $offset = 6 + 16 * $Frames.Count
    foreach ($f in $Frames) {
        $bw.Write([byte]($(if ($f.Size -ge 256) { 0 } else { $f.Size })))
        $bw.Write([byte]($(if ($f.Size -ge 256) { 0 } else { $f.Size })))
        $bw.Write([byte]0); $bw.Write([byte]0)
        $bw.Write([int16]1); $bw.Write([int16]32)
        $bw.Write([int]$f.Data.Length); $bw.Write([int]$offset)
        $offset += $f.Data.Length
    }
    foreach ($f in $Frames) { $bw.Write([byte[]]$f.Data) }
    $bw.Flush()
    [System.IO.File]::WriteAllBytes($Path, $out.ToArray())
    $bw.Dispose(); $out.Dispose()
}

# ---------------------------------------------------------------- builders

function New-PlainIcon {
    param([string]$Base, [string]$OutPath)
    $frames = New-Object System.Collections.Generic.List[object]
    foreach ($size in 16, 32, 48) {
        $png = Get-PngBySize -Base $Base -Size $size
        if (-not $png) { continue }
        $canvas = New-Canvas -Size $size
        Draw-Png -G $canvas[1] -Path $png -X 0 -Y 0 -Size $size
        $canvas[1].Dispose()
        $frames.Add([pscustomobject]@{ Size = $size; Data = (Convert-BitmapToDib -Bitmap $canvas[0]) })
        $canvas[0].Dispose()
    }
    Write-Ico -Frames $frames -Path $OutPath
}

function New-CompositeIcon {
    param([string]$GlyphBase, [string]$OutPath, [string]$GlyphPath)
    $frames = New-Object System.Collections.Generic.List[object]
    foreach ($size in 16, 32, 48) {
        $base = Get-PngBySize -Base 'directory_closed' -Size $size
        if (-not $base) { continue }
        $canvas = New-Canvas -Size $size
        Draw-Png -G $canvas[1] -Path $base -X 0 -Y 0 -Size $size

        $g = [int][Math]::Round($size * 0.58)
        $gx = $size - $g
        $gy = $size - $g
        $glyph = $null
        if ($GlyphPath) { $glyph = $GlyphPath }
        else {
            foreach ($s in $size, 32, 48, 16) {
                $glyph = Get-PngBySize -Base $GlyphBase -Size $s
                if ($glyph) { break }
            }
        }
        if ($glyph) { Draw-Png -G $canvas[1] -Path $glyph -X $gx -Y $gy -Size $g }

        $canvas[1].Dispose()
        $frames.Add([pscustomobject]@{ Size = $size; Data = (Convert-BitmapToDib -Bitmap $canvas[0]) })
        $canvas[0].Dispose()
    }
    Write-Ico -Frames $frames -Path $OutPath
}

function New-DownloadsIcon {
    param([string]$OutPath)
    $frames = New-Object System.Collections.Generic.List[object]
    foreach ($size in 16, 32, 48) {
        $base = Get-PngBySize -Base 'directory_closed' -Size $size
        if (-not $base) { continue }
        $canvas = New-Canvas -Size $size
        Draw-Png -G $canvas[1] -Path $base -X 0 -Y 0 -Size $size

        # green download arrow, bottom-right
        $g = [Math]::Max(6, [int][Math]::Round($size * 0.52))
        $x0 = $size - $g
        $y0 = $size - $g
        $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 32, 120, 40)), ([Math]::Max(1, [int][Math]::Round($size / 16.0)))
        $gfx = $canvas[1]
        $cx = $x0 + [int]($g / 2)
        $gfx.DrawLine($pen, $cx, $y0 + 1, $cx, $y0 + [int]($g * 0.55))
        $gfx.DrawLine($pen, $cx - [int]($g * 0.28), $y0 + [int]($g * 0.42), $cx, $y0 + [int]($g * 0.62))
        $gfx.DrawLine($pen, $cx + [int]($g * 0.28), $y0 + [int]($g * 0.42), $cx, $y0 + [int]($g * 0.62))
        $pen.Dispose()

        $gfx.Dispose()
        $frames.Add([pscustomobject]@{ Size = $size; Data = (Convert-BitmapToDib -Bitmap $canvas[0]) })
        $canvas[0].Dispose()
    }
    Write-Ico -Frames $frames -Path $OutPath
}

# ---------------------------------------------------------------- main

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

New-PlainIcon      -Base 'directory_open_file_mydocs' -OutPath (Join-Path $OutDir 'mydocs.ico')
New-PlainIcon      -Base 'directory_movie'            -OutPath (Join-Path $OutDir 'videos.ico')
New-PlainIcon      -Base 'desktop'                    -OutPath (Join-Path $OutDir 'desktop.ico')
New-CompositeIcon  -GlyphBase 'wia_img_color'         -OutPath (Join-Path $OutDir 'pictures.ico')
New-CompositeIcon  -GlyphBase 'note'                  -OutPath (Join-Path $OutDir 'music.ico')
New-DownloadsIcon                                     -OutPath (Join-Path $OutDir 'downloads.ico')

Write-Host 'built:'
Get-ChildItem -LiteralPath $OutDir -Filter *.ico | ForEach-Object {
    $b = [System.IO.File]::ReadAllBytes($_.FullName)
    $n = [BitConverter]::ToUInt16($b, 4)
    $sizes = @()
    for ($i = 0; $i -lt $n; $i++) {
        $o = 6 + $i * 16
        $w = [int]$b[$o]; if ($w -eq 0) { $w = 256 }
        $sizes += $w
    }
    Write-Host ("  {0,-16} {1}  ({2} bytes)" -f $_.Name, ($sizes -join '/'), $_.Length)
}

if ($Build) { return }

$map = [ordered]@{
    '{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}' = 'desktop.ico'    # Desktop
    '{d3162b92-9365-467a-956b-92703aca08af}' = 'mydocs.ico'     # Documents
    '{088e3905-0323-4b02-9826-5d99428e115f}' = 'downloads.ico'  # Downloads
    '{3dfdf296-dbec-4fb4-81d1-6a3438bcf4de}' = 'music.ico'      # Music
    '{24ad3ad4-a569-4530-98e1-ab02f9417aa8}' = 'pictures.ico'   # Pictures
    '{f86fa3ab-70d2-4fc7-9c99-fcbf05467f3a}' = 'videos.ico'     # Videos
}

Write-Host ''
Write-Host 'writing registry:'
foreach ($g in $map.Keys) {
    $path = Join-Path $OutDir $map[$g]
    foreach ($root in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID',
                      'HKCU:\Software\Classes\CLSID') {
        $key = Join-Path $root "$g\DefaultIcon"
        if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
        Set-ItemProperty -Path $key -Name '(default)' -Value $path -Type String -Force
    }
    Write-Host ("  {0} -> {1}" -f $g, $path)
}

Write-Host ''
Write-Host 'done. restart explorer to see it.'
