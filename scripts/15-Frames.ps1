<#
  15-Frames.ps1  —  remove the thick Classic-theme window frame
  ---------------------------------------------------------------
  Under the Classic theme every resizable window gets a frame of
  SM_CXSIZEFRAME + SM_CXPADDEDBORDER pixels (8px on a default Win10,
  3-4px after the metrics are zeroed). Windows will not draw a thinner
  one: the minimum is ~3px.

  This script removes the frame completely instead of shrinking it:
  it clears WS_THICKFRAME on top-level windows. What is left is the
  caption plus a 1px outline — no side/bottom band at all.

  Consequence: dragging a window edge no longer resizes it. Windows can
  still be resized with Win+arrows, maximise/restore, or Alt+Space > Size.

  Usage:
    pwsh 15-Frames.ps1            # strip frames on all windows now
    pwsh 15-Frames.ps1 -Undo      # give frames back on all windows
    pwsh 15-Frames.ps1 -Watch     # keep stripping as windows appear
#>

[CmdletBinding()]
param(
    [switch]$Undo,
    [switch]$Watch,
    [int]$WatchSeconds = 900
)

$ErrorActionPreference = 'Continue'
$LogFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'logs\frames.log'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null
function Say {
    param([string]$Message, [string]$Color = 'Gray')
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message
    Add-Content -Path $LogFile -Value $line
    if (-not $Watch) { Write-Host $line -ForegroundColor $Color }
}

Add-Type @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public class FrameTool {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lp);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetWindowLongPtr(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern IntPtr SetWindowLongPtr(IntPtr h, int i, IntPtr v);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);

    const int GWL_STYLE = -16;
    const long WS_THICKFRAME = 0x00040000;
    const uint SWP_NOSIZE = 0x0001, SWP_NOMOVE = 0x0002, SWP_NOZORDER = 0x0004, SWP_FRAMECHANGED = 0x0020;

    public static List<IntPtr> Targets() {
        var list = new List<IntPtr>();
        EnumWindows((h, l) => {
            if (!IsWindowVisible(h)) return true;
            if (IsIconic(h)) return true;
            var cls = new StringBuilder(256);
            GetClassName(h, cls, 256);
            string c = cls.ToString();
            if (c == "Progman" || c == "WorkerW" || c == "Shell_TrayWnd" || c.StartsWith("HwndWrapper[RetroBar")) return true;
            var txt = new StringBuilder(512);
            GetWindowText(h, txt, 512);
            if (txt.Length == 0) return true;
            list.Add(h);
            return true;
        }, IntPtr.Zero);
        return list;
    }

    public static string Apply(IntPtr h, bool strip) {
        long style = (long)GetWindowLongPtr(h, GWL_STYLE);
        bool has = (style & WS_THICKFRAME) != 0;
        if (strip && !has) return "skip";
        if (!strip && has) return "skip";
        long ns = strip ? (style & ~WS_THICKFRAME) : (style | WS_THICKFRAME);
        SetWindowLongPtr(h, GWL_STYLE, (IntPtr)ns);
        SetWindowPos(h, IntPtr.Zero, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
        return strip ? "stripped" : "restored";
    }

    public static string Title(IntPtr h) { var sb = new StringBuilder(512); GetWindowText(h, sb, 512); return sb.ToString(); }
}
"@

function Invoke-Pass {
    param([bool]$Strip)
    $count = 0
    foreach ($h in [FrameTool]::Targets()) {
        try {
            $r = [FrameTool]::Apply($h, $Strip)
            if ($r -eq 'stripped' -or $r -eq 'restored') {
                $count++
                Say ("{0,-9} {1}" -f $r, [FrameTool]::Title($h))
            }
        } catch { }
    }
    return $count
}

if ($Watch) {
    Say "watching, stripping new windows for $WatchSeconds s"
    $deadline = (Get-Date).AddSeconds($WatchSeconds)
    while ((Get-Date) -lt $deadline) {
        Invoke-Pass -Strip $true | Out-Null
        Start-Sleep -Seconds 2
    }
    Say 'watch finished'
    exit
}

$n = Invoke-Pass -Strip (-not $Undo)
Say ("windows changed: {0}" -f $n)
Say ("=== DONE ({0}) ===" -f $(if ($Undo) { 'frames restored' } else { 'frames removed' })) 'Cyan'
