# 05 - Colours that follow the wallpaper

Windows 98 did not need this: people picked a scheme and lived with it. On a
modern machine the wallpaper changes constantly, and a fixed grey scheme starts
fighting the picture. `scripts\17-AutoPalette.ps1` derives the whole scheme from
whatever is on the desktop right now.

## What it does

1. Reads `HKCU\Control Panel\Desktop\WallPaper`.
2. Downscales the image to 48x48 and converts every pixel to HSL.
3. Ignores near-grey pixels (saturation < 0.12) and extremes of lightness - they
   carry no hue.
4. Builds a **circular** weighted mean of the hue (sin/cos, so reds at 350 deg
   and 10 deg average to 0, not 180). Weight is saturation times a bump that
   favours mid-lightness.
5. Generates the scheme from that hue with **fixed lightness targets**, so the
   UI stays a light grey with a tint, never a coloured mess:

| element | saturation | lightness |
| --- | --- | --- |
| ButtonFace | 10% | 85.5% |
| ButtonLight | 10% | 93% |
| ButtonShadow | 12% | 62% |
| Window | 6% | 98.5% |
| ActiveTitle | 26% | 30% |
| InactiveTitle | 20% | 22% |
| Hilight | 44% | 45% |
| Background | 30% | 18% |
| Menu | 10% | 88.5% |

`TitleText` stays near-white and `WindowText` near-black regardless of the
wallpaper, so contrast never collapses.

6. Applies it twice:
   - **persistently** into `HKCU\Control Panel\Colors` (this is what Windows
     reads at logon);
   - **live** with `SetSysColors()` plus a `WM_SETTINGCHANGE` broadcast. This is
     the part that matters: without it you would have to sign out to see any
     change.

## Usage

```powershell
pwsh .\scripts\17-AutoPalette.ps1            # apply once
pwsh .\scripts\17-AutoPalette.ps1 -Status    # what is active
pwsh .\scripts\17-AutoPalette.ps1 -Watch     # follow the wallpaper
pwsh .\scripts\17-AutoPalette.ps1 -FromFile D:\test.jpg
```

`-Watch` polls every 5 seconds, compares the wallpaper path + size + mtime, and
re-applies only when it changed. Measured cost on a 12-thread machine:
**15.6 ms of CPU per 10 s**, i.e. 0.16% of one core, 85 MB resident.

Autostart:

```powershell
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name Win98AutoPalette `
  -Value 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\Win98Theme\scripts\17-AutoPalette.ps1" -Watch'
```

## Things that will bite you

- **Colours are read at logon.** That is true for the non-client area, window
  metrics and the classic-theme palette. `SetSysColors` patches the current
  session, but some elements (title bar of already-open windows, metrics) only
  refresh at the next sign-in. Do not chase that: it is Windows, not a bug in
  the script.
- `HKCU\Control Panel\Colors` takes values as `"R G B"` strings.
- The system colour indices used by `SetSysColors` are **not** the same order as
  the registry names; the script keeps an explicit map.
- PowerShell indexes an `[ordered]@{}` **positionally** when the key is an
  integer. The map therefore uses string keys - a genuine bug in the first
  version of this script, worth remembering.

## Do I have to use it?

No. `scripts\06-Colors.ps1` applies two fixed palettes (`plum`, `original`) and
is easier to reason about if you want one look forever.

Next: [06 - Icons](06-icons.md)
