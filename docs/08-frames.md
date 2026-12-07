# 08 - Window frames, and why 1 px is impossible

Under the classic theme every resizable window draws a non-client frame, and it
is **8 px wide by default**:

```
#E3E3E3  ButtonLight
#FFFFFF  ButtonHilight
#F4F7FC  InactiveBorder  x5
#F0F0F0  ButtonFace
```

That is not a bug. It is Windows sizing a resize grip for a mouse that mostly
does not exist any more.

## What actually controls it

`HKCU\Control Panel\Desktop\WindowMetrics`:

```
BorderWidth       -60 = 4 px   (per side of the sizing frame)
PaddedBorderWidth -60 = 4 px   (the extra "grab" area Windows 10 adds)
```

Both are twips: -15 = 1 px. Set them to -15 / -15 and the frame collapses to
about 3 px - **the floor**. `SM_CXSIZEFRAME` cannot go to zero for a window with
`WS_THICKFRAME`; Win32 clamps the bevel.

**And it is only read at logon.** DWM caches these metrics per session. You can
edit the registry, restart Explorer, call `SystemParametersInfo`, run
`rundll32 user32.dll,UpdatePerUserSystemParameters` - the frame stays 8 px until
you sign out. This is the single most common "your script does nothing" report
on every classic-theme forum.

## What to do about it

1. Zero the padding, sign out, sign back in:

```powershell
Set-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name PaddedBorderWidth -Value '-15'
Set-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name BorderWidth -Value '-15'
```

2. Install the Windhawk mod **`invisible-borders`**. It works at the DWM level
   and removes the visible band from windows that DWM composites - Chrome,
   Electron apps, Explorer. It does not touch the window style, so dragging and
   resizing keep working.

3. Install **`classic-maximized-windows-fix`**. A maximized window is positioned
   at `-8,-8` and is 16 px wider than the monitor. On a single screen you never
   notice; on three screens the frame paints over the neighbour. The mod clips
   it with `SetWindowRgn`.

## The thing that does not work

`scripts\15-Frames.ps1` clears `WS_THICKFRAME` from every top-level window. The
frame disappears **completely** - 0 px, exactly what the demo video shows - and
the window stops being resizable by dragging its edges. The title bar still
moves it, `Win+arrow` still snaps it, that is all.

It was tried on the machine this project was built on and rejected for that
reason: losing the edge drag is worse than 3 px. The script and its watcher are
kept in the repository as an experiment, but nothing installs them and nothing
autostarts them. 3 px is the honest answer; 0 px costs you the edge drag.

## Window border and colour of the bevel

The bevel picks its colours from the scheme (`ButtonLight`, `ButtonHilight`,
`InactiveBorder`, `ButtonFace`). Because `17-AutoPalette.ps1` keeps those
values light and tinted, the 3 px frame ends up matching the rest of the UI
instead of glowing white.

Next: [09 - Troubleshooting](09-troubleshooting.md)
