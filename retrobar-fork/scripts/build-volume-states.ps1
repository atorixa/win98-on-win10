# Builds the volume ramp for the tray override:
#   volume.ico       three arcs (loud)
#   volume-low.ico   one arc
#   volume-muted.ico red prohibition sign
# The single-arc and two-arc icons are cut out of the 32px "rays" bitmap by clearing
# the zones where the outer arcs sit; the speaker itself is left untouched.

[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SourcePack,
    [Parameter(Mandatory)][string]$OutDir
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function Darken-Arcs {
    # The source artwork draws the sound arcs in #808080, which disappears on the
    # light grey classic taskbar. Repaint them dark, leaving the speaker untouched.
    param([Drawing.Bitmap]$Bitmap, [int]$FromX = 21, [Drawing.Color]$To = [Drawing.Color]::FromArgb(255, 64, 64, 64))

    for ($y = 0; $y -lt $Bitmap.Height; $y++) {
        for ($x = $FromX; $x -lt $Bitmap.Width; $x++) {
            $c = $Bitmap.GetPixel($x, $y)

            if ($c.A -gt 20 -and $c.R -eq 128 -and $c.G -eq 128 -and $c.B -eq 128) {
                $Bitmap.SetPixel($x, $y, [Drawing.Color]::FromArgb($c.A, $To.R, $To.G, $To.B))
            }
        }
    }
}

function Clear-Zone {
    param([Drawing.Bitmap]$Bitmap, [int]$X, [int]$Y, [int]$W, [int]$H)
    $g = [Drawing.Graphics]::FromImage($Bitmap)
    $brush = New-Object Drawing.SolidBrush ([Drawing.Color]::Transparent)
    $g.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceCopy
    $g.FillRectangle($brush, $X, $Y, $W, $H)
    $brush.Dispose(); $g.Dispose()
}

function Save-IcoFromBitmap {
    param([Drawing.Bitmap]$Bitmap, [string]$Path, [int[]]$Sizes)

    $payloads = @()
    foreach ($size in $Sizes) {
        $scaled = New-Object Drawing.Bitmap $size, $size, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [Drawing.Graphics]::FromImage($scaled)
        $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
        $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::Half
        $g.Clear([Drawing.Color]::Transparent)
        $g.DrawImage($Bitmap, 0, 0, $size, $size)
        $g.Dispose()

        $rect = New-Object Drawing.Rectangle 0, 0, $size, $size
        $data = $scaled.LockBits($rect, [Drawing.Imaging.ImageLockMode]::ReadOnly, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $stride = $data.Stride
        $raw = New-Object byte[] ($stride * $size)
        [Runtime.InteropServices.Marshal]::Copy($data.Scan0, $raw, 0, $raw.Length)
        $scaled.UnlockBits($data)
        $scaled.Dispose()

        $xor = New-Object byte[] ($size * $size * 4)
        $maskStride = [int]([Math]::Floor(($size + 31) / 32) * 4)
        $mask = New-Object byte[] ($maskStride * $size)

        for ($y = 0; $y -lt $size; $y++) {
            $srcRow = ($size - 1 - $y) * $stride
            $dstRow = $y * $size * 4
            for ($x = 0; $x -lt $size; $x++) {
                $s = $srcRow + ($x * 4)
                $d = $dstRow + ($x * 4)
                $xor[$d] = $raw[$s]; $xor[$d + 1] = $raw[$s + 1]; $xor[$d + 2] = $raw[$s + 2]; $xor[$d + 3] = $raw[$s + 3]
                if ($raw[$s + 3] -lt 128) {
                    $mask[$y * $maskStride + [int][Math]::Floor($x / 8)] = $mask[$y * $maskStride + [int][Math]::Floor($x / 8)] -bor (0x80 -shr ($x % 8))
                }
            }
        }

        $ms = New-Object IO.MemoryStream
        $bw = New-Object IO.BinaryWriter $ms
        $bw.Write([int]40); $bw.Write([int]$size); $bw.Write([int]($size * 2))
        $bw.Write([int16]1); $bw.Write([int16]32); $bw.Write([int]0)
        $bw.Write([int]($xor.Length + $mask.Length))
        $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0); $bw.Write([int]0)
        $bw.Write($xor); $bw.Write($mask); $bw.Flush()
        $payloads += , $ms.ToArray()
        $bw.Dispose(); $ms.Dispose()
    }

    $ms = New-Object IO.MemoryStream
    $bw = New-Object IO.BinaryWriter $ms
    $bw.Write([int16]0); $bw.Write([int16]1); $bw.Write([int16]$payloads.Count)
    $offset = 6 + 16 * $payloads.Count
    foreach ($p in $payloads) {
        $dim = if ($Sizes[$payloads.IndexOf($p)] -ge 256) { 0 } else { $Sizes[$payloads.IndexOf($p)] }
        $bw.Write([byte]$dim); $bw.Write([byte]$dim); $bw.Write([byte]0); $bw.Write([byte]0)
        $bw.Write([int16]1); $bw.Write([int16]32)
        $bw.Write([int]$p.Length); $bw.Write([int]$offset)
        $offset += $p.Length
    }
    foreach ($p in $payloads) { $bw.Write($p) }
    $bw.Flush()
    [IO.File]::WriteAllBytes($Path, $ms.ToArray())
    $bw.Dispose(); $ms.Dispose()
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$rays = [Drawing.Bitmap]::FromFile((Join-Path $SourcePack 'loudspeaker_rays-0.png'))
$muted = [Drawing.Bitmap]::FromFile((Join-Path $SourcePack 'loudspeaker_muted-0.png'))

Darken-Arcs -Bitmap $rays
Darken-Arcs -Bitmap $muted

$sizes = @(16, 32)
Save-IcoFromBitmap -Bitmap $rays -Path (Join-Path $OutDir 'volume.ico') -Sizes $sizes

# one arc: drop every original arc, then draw a single clean wave by hand so it reads
# as sound rather than as a dash
$one = [Drawing.Bitmap]::new($rays)
Clear-Zone -Bitmap $one -X 21 -Y 0 -W 11 -H 32
$g = [Drawing.Graphics]::FromImage($one)
$g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::None
$pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(255, 64, 64, 64)), 1
$g.DrawArc($pen, 20.5, 11.5, 9, 9, -52, 104)
$pen.Dispose(); $g.Dispose()
Save-IcoFromBitmap -Bitmap $one -Path (Join-Path $OutDir 'volume-low.ico') -Sizes $sizes

Save-IcoFromBitmap -Bitmap $muted -Path (Join-Path $OutDir 'volume-muted.ico') -Sizes $sizes

$rays.Dispose(); $muted.Dispose(); $one.Dispose()

foreach ($f in Get-ChildItem $OutDir -Filter 'volume*.ico') { "{0}  {1} bytes" -f $f.Name, $f.Length }
