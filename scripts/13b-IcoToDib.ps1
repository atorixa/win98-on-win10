<#
  13b-IcoToDib.ps1
  ------------------------------------------------------------------
  Windows does NOT render PNG-compressed frames inside .ico files
  except for the 256x256 frame. The icon pack was assembled as
  "PNG in ICO", so the shell silently fell back to its own default
  icons: the registry pointed at the right files, the files existed,
  and nothing changed on screen.

  This script rewrites every .ico into the old DIB (BMP) format that
  the shell actually understands: 32bpp BGRA bitmap + 1bpp AND mask.

  Usage:
    pwsh 13b-IcoToDib.ps1                 # convert state\ico -> state\ico-dib
    pwsh 13b-IcoToDib.ps1 -Apply          # convert + point the registry at the result
#>

[CmdletBinding()]
param(
    [string]$Source = (Join-Path (Split-Path -Parent $PSScriptRoot) 'state\ico'),
    [string]$Target = (Join-Path (Split-Path -Parent $PSScriptRoot) 'state\ico-dib'),
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function Convert-FrameToDib {
    param([System.Drawing.Bitmap]$Bitmap, [int]$Width, [int]$Height)

    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)

    # BITMAPINFOHEADER
    $bw.Write([int]40)                 # biSize
    $bw.Write([int]$Width)             # biWidth
    $bw.Write([int]($Height * 2))      # biHeight (XOR + AND)
    $bw.Write([int16]1)                # biPlanes
    $bw.Write([int16]32)               # biBitCount
    $bw.Write([int]0)                  # biCompression = BI_RGB
    $bw.Write([int]($Width * $Height * 4))
    $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0)

    # XOR bitmap, bottom-up, BGRA
    for ($y = $Height - 1; $y -ge 0; $y--) {
        for ($x = 0; $x -lt $Width; $x++) {
            $c = $Bitmap.GetPixel($x, $y)
            $bw.Write([byte]$c.B); $bw.Write([byte]$c.G); $bw.Write([byte]$c.R); $bw.Write([byte]$c.A)
        }
    }

    # AND mask, 1bpp, rows padded to 4 bytes, bottom-up; 1 = transparent
    $maskRowBytes = [int]([math]::Ceiling($Width / 32.0) * 4)
    for ($y = $Height - 1; $y -ge 0; $y--) {
        $row = New-Object byte[] $maskRowBytes
        for ($x = 0; $x -lt $Width; $x++) {
            if ($Bitmap.GetPixel($x, $y).A -eq 0) {
                $idx = [int][math]::Floor($x / 8)
                $bit = 7 - ($x % 8)
                $row[$idx] = $row[$idx] -bor (1 -shl $bit)
            }
        }
        $bw.Write($row)
    }

    $bw.Flush()
    return $ms.ToArray()
}

function Convert-IcoFile {
    param([string]$InPath, [string]$OutPath)

    $bytes = [System.IO.File]::ReadAllBytes($InPath)
    if ($bytes.Length -lt 6) { throw "not an ico: $InPath" }
    $count = [BitConverter]::ToUInt16($bytes, 4)

    $frames = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $count; $i++) {
        $o = 6 + $i * 16
        $w = [int]$bytes[$o]; if ($w -eq 0) { $w = 256 }
        $h = [int]$bytes[$o + 1]; if ($h -eq 0) { $h = 256 }
        $size = [int][BitConverter]::ToUInt32($bytes, $o + 8)
        $off = [int][BitConverter]::ToUInt32($bytes, $o + 12)

        $isPng = ($bytes[$off] -eq 0x89 -and $bytes[$off + 1] -eq 0x50)
        if ($isPng) {
            $msIn = New-Object System.IO.MemoryStream($bytes, $off, $size)
            $src = [System.Drawing.Bitmap]::FromStream($msIn)
            $bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.Clear([System.Drawing.Color]::Transparent)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.DrawImage($src, 0, 0, $w, $h)
            $g.Dispose()
            $src.Dispose()
            $dib = Convert-FrameToDib -Bitmap $bmp -Width $w -Height $h
            $bmp.Dispose() | Out-Null
            $frames.Add([pscustomobject]@{ W = $w; H = $h; Data = $dib })
        }
        else {
            # already a DIB frame, keep as is
            $data = New-Object byte[] $size
            [Array]::Copy($bytes, $off, $data, 0, $size)
            $frames.Add([pscustomobject]@{ W = $w; H = $h; Data = $data })
        }
    }

    $out = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($out)
    $bw.Write([int16]0); $bw.Write([int16]1); $bw.Write([int16]$frames.Count)

    $dataOffset = 6 + 16 * $frames.Count
    foreach ($f in $frames) {
        $bw.Write([byte]($(if ($f.W -ge 256) { 0 } else { $f.W })))
        $bw.Write([byte]($(if ($f.H -ge 256) { 0 } else { $f.H })))
        $bw.Write([byte]0); $bw.Write([byte]0)
        $bw.Write([int16]1); $bw.Write([int16]32)
        $bw.Write([int]$f.Data.Length)
        $bw.Write([int]$dataOffset)
        $dataOffset += $f.Data.Length
    }
    foreach ($f in $frames) { $bw.Write([byte[]]$f.Data) }
    $bw.Flush()
    [System.IO.File]::WriteAllBytes($OutPath, $out.ToArray())
    $bw.Dispose(); $out.Dispose()
}

New-Item -ItemType Directory -Force -Path $Target | Out-Null
$files = Get-ChildItem -LiteralPath $Source -Filter *.ico -ErrorAction Stop
Write-Host "converting $($files.Count) icons in $Source -> $Target"

foreach ($f in $files) {
    Convert-IcoFile -InPath $f.FullName -OutPath (Join-Path $Target $f.Name)
    Write-Host ("  ok  {0}" -f $f.Name)
}

Write-Host ''
Write-Host 'resulting frames:'
foreach ($f in Get-ChildItem -LiteralPath $Target -Filter *.ico) {
    $b = [System.IO.File]::ReadAllBytes($f.FullName)
    $n = [BitConverter]::ToUInt16($b, 4)
    $desc = @()
    for ($i = 0; $i -lt $n; $i++) {
        $o = 6 + $i * 16
        $w = [int]$b[$o]; if ($w -eq 0) { $w = 256 }
        $h = [int]$b[$o + 1]; if ($h -eq 0) { $h = 256 }
        $sz = [int][BitConverter]::ToUInt32($b, $o + 8)
        $off = [int][BitConverter]::ToUInt32($b, $o + 12)
        $kind = if ($b[$off] -eq 0x89 -and $b[$off + 1] -eq 0x50) { 'PNG' } else { 'DIB' }
        $desc += ("{0}x{1}:{2}" -f $w, $h, $kind)
    }
    Write-Host ("  {0,-24} {1}" -f $f.Name, ($desc -join ' '))
}

if ($Apply) {
    Write-Host ''
    Write-Host 'repointing registry to the DIB icons...'
    $si = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons'
    if (Test-Path $si) {
        $props = Get-ItemProperty $si
        foreach ($p in $props.PSObject.Properties) {
            if ($p.Name -match '^PS') { continue }
            $val = [string]$p.Value
            $leaf = Split-Path $val -Leaf
            if (Test-Path (Join-Path $Target $leaf)) {
                $new = Join-Path $Target $leaf
                Set-ItemProperty -Path $si -Name $p.Name -Value $new -Type String -Force
                Write-Host ("  slot {0} -> {1}" -f $p.Name, $new)
            }
        }
    }
    $clsidRoot = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CLSID'
    foreach ($g in Get-ChildItem $clsidRoot -ErrorAction Ignore) {
        $di = Join-Path $g.PSPath 'DefaultIcon'
        if (-not (Test-Path $di)) { continue }
        $val = [string](Get-ItemProperty $di -ErrorAction Ignore).'(default)'
        $leaf = Split-Path $val -Leaf
        if ($leaf -and (Test-Path (Join-Path $Target $leaf))) {
            $new = Join-Path $Target $leaf
            Set-ItemProperty -Path $di -Name '(default)' -Value $new -Type String -Force
            Write-Host ("  {0} -> {1}" -f $g.PSChildName, $new)
        }
    }

    # 13-Icons also writes file-class icons (folders, .txt). Those keys point at the
    # PNG-in-ICO files, which the shell does not render, so they have to be repointed
    # here as well or every folder and text file keeps the modern icon.
    $classPaths = @(
        'HKCU:\Software\Classes\Folder\DefaultIcon'
        'HKCU:\Software\Classes\Directory\DefaultIcon'
        'HKCU:\Software\Classes\txtfile\DefaultIcon'
    )
    $txtProgId = (Get-ItemProperty 'HKCU:\Software\Classes\.txt' -ErrorAction Ignore).'(default)'
    if ($txtProgId) { $classPaths += "HKCU:\Software\Classes\$txtProgId\DefaultIcon" }

    foreach ($cp in $classPaths) {
        if (-not (Test-Path $cp)) { continue }
        $val = [string](Get-ItemProperty $cp -ErrorAction Ignore).'(default)'
        if (-not $val) { continue }
        $leaf = Split-Path $val -Leaf
        if ($leaf -and (Test-Path (Join-Path $Target $leaf))) {
            $new = Join-Path $Target $leaf
            Set-ItemProperty -Path $cp -Name '(default)' -Value $new -Type String -Force
            Write-Host ("  {0} -> {1}" -f ($cp -replace '^HKCU:\\Software\\Classes\\', ''), $new)
        }
    }
    Write-Host 'done. restart explorer to apply.'
}
