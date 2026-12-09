<#
    Builds multi-size 32bpp DIB .ico files for the RetroBar tray-icon preset.

    PNG-in-ICO does not render below 256px on Windows shells, so every frame is
    written as a classic BITMAPINFOHEADER + XOR bitmap + AND mask.

    Usage:
        pwsh -File build-tray-icons.ps1 -SourcePack <icons dir> -OutDir <dir>
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SourcePack,
    [Parameter(Mandatory)][string]$OutDir,
    [int[]]$Sizes = @(16, 32)
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

if (-not (Test-Path $SourcePack)) { throw "Source pack not found: $SourcePack" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Get-IconFrames {
    param([string]$PngPath, [int[]]$TargetSizes)

    $src = [Drawing.Bitmap]::FromFile($PngPath)
    try {
        $frames = foreach ($size in $TargetSizes) {
            $bmp = New-Object Drawing.Bitmap $size, $size, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $g = [Drawing.Graphics]::FromImage($bmp)
            try {
                $g.Clear([Drawing.Color]::Transparent)
                $g.InterpolationMode = if ($src.Width -gt $size) {
                    [Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
                } else {
                    [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                }
                $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::Half
                $g.CompositingQuality = [Drawing.Drawing2D.CompositingQuality]::HighQuality
                $g.DrawImage($src, 0, 0, $size, $size)
            } finally { $g.Dispose() }
            $bmp
        }
        return $frames
    } finally { $src.Dispose() }
}

function Get-DibBytes {
    param([Drawing.Bitmap]$Bitmap)

    $w = $Bitmap.Width
    $h = $Bitmap.Height
    $rect = New-Object Drawing.Rectangle 0, 0, $w, $h
    $data = $Bitmap.LockBits($rect, [Drawing.Imaging.ImageLockMode]::ReadOnly, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try { $stride = $data.Stride; $ptr = $data.Scan0 } finally { }
    $raw = New-Object byte[] ($stride * $h)
    [Runtime.InteropServices.Marshal]::Copy($ptr, $raw, 0, $raw.Length)
    $Bitmap.UnlockBits($data)

    # AND mask: 1 bpp, rows padded to 4 bytes, 1 = transparent
    $maskStride = [int]([Math]::Floor(($w + 31) / 32) * 4)
    $mask = New-Object byte[] ($maskStride * $h)

    $xor = New-Object byte[] ($w * $h * 4)

    for ($y = 0; $y -lt $h; $y++) {
        $srcRow = ($h - 1 - $y) * $stride   # bottom-up
        $dstRow = $y * $w * 4
        for ($x = 0; $x -lt $w; $x++) {
            $s = $srcRow + ($x * 4)
            $d = $dstRow + ($x * 4)
            $b = $raw[$s]; $g = $raw[$s + 1]; $r = $raw[$s + 2]; $a = $raw[$s + 3]
            $xor[$d] = $b; $xor[$d + 1] = $g; $xor[$d + 2] = $r; $xor[$d + 3] = $a
            if ($a -lt 128) {
                $mask[$y * $maskStride + [int][Math]::Floor($x / 8)] = $mask[$y * $maskStride + [int][Math]::Floor($x / 8)] -bor (0x80 -shr ($x % 8))
            }
        }
    }

    $ms = New-Object IO.MemoryStream
    $bw = New-Object IO.BinaryWriter $ms
    # BITMAPINFOHEADER
    $bw.Write([int]40); $bw.Write([int]$w); $bw.Write([int]($h * 2))
    $bw.Write([int16]1); $bw.Write([int16]32); $bw.Write([int]0)
    $bw.Write([int]($xor.Length + $mask.Length))
    $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0)
    $bw.Write($xor); $bw.Write($mask)
    $bw.Flush()
    $bytes = $ms.ToArray()
    $bw.Dispose(); $ms.Dispose()
    # leading comma: keep the byte[] as a single object instead of unrolling it
    return ,$bytes
}

function Save-Ico {
    param([string]$OutPath, [string[]]$PngPaths, [int[]]$Sizes)

    $frames = @()
    foreach ($png in $PngPaths) {
        if (-not (Test-Path $png)) { throw "missing: $png" }
        $frames += Get-IconFrames -PngPath $png -TargetSizes $Sizes
    }
    # one frame per size: take the first source that yields each size
    $bySize = @{}
    foreach ($f in $frames) { if (-not $bySize.ContainsKey($f.Width)) { $bySize[$f.Width] = $f } }

    $payloads = @()
    foreach ($size in ($Sizes | Sort-Object)) {
        if (-not $bySize.ContainsKey($size)) { continue }
        $payloads += [pscustomobject]@{ Size = $size; Bytes = (Get-DibBytes -Bitmap $bySize[$size]) }
    }
    foreach ($f in $bySize.Values) { $f.Dispose() }

    $ms = New-Object IO.MemoryStream
    $bw = New-Object IO.BinaryWriter $ms
    $bw.Write([int16]0); $bw.Write([int16]1); $bw.Write([int16]$payloads.Count)

    $offset = 6 + (16 * $payloads.Count)
    foreach ($p in $payloads) {
        $dim = if ($p.Size -ge 256) { 0 } else { $p.Size }
        $bw.Write([byte]$dim); $bw.Write([byte]$dim)
        $bw.Write([byte]0); $bw.Write([byte]0)
        $bw.Write([int16]1); $bw.Write([int16]32)
        $bw.Write([int]$p.Bytes.Length); $bw.Write([int]$offset)
        $offset += $p.Bytes.Length
    }
    foreach ($p in $payloads) { $bw.Write($p.Bytes) }
    $bw.Flush()

    [IO.File]::WriteAllBytes($OutPath, $ms.ToArray())
    $bw.Dispose(); $ms.Dispose()

    "{0}  {1} bytes  frames={2}" -f (Split-Path $OutPath -Leaf), (Get-Item $OutPath).Length, $payloads.Count
}

$preset = @(
    @{ Out = 'network.ico';      Pkg = 'network_normal_two_pcs-0.png' }
    @{ Out = 'volume.ico';       Pkg = 'loudspeaker_rays-0.png' }
    @{ Out = 'volume-muted.ico'; Pkg = 'loudspeaker_muted-0.png' }
    @{ Out = 'power.ico';        Pkg = 'monitor_windows.png' }
    @{ Out = 'health.ico';       Pkg = 'certificate_seal_lock-0.png' }
    @{ Out = 'update.ico';       Pkg = 'windows_update_old-0.png' }
    @{ Out = 'monitorian.ico';   Pkg = 'display_properties-0.png' }
)

foreach ($item in $preset) {
    $png = Join-Path $SourcePack $item.Pkg
    $out = Join-Path $OutDir $item.Out
    Save-Ico -OutPath $out -PngPaths @($png) -Sizes $Sizes
}

"done: $OutDir"
