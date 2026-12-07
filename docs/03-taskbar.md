# 03 - Taskbar: RetroBar

Windows 10 has no way to make its taskbar look like the 95/98 one. RetroBar
draws its own window over where the taskbar used to be, hides the native one,
and talks to the same shell interfaces, so the icons, the clock and the window
buttons are real, not a screenshot.

Repository: <https://github.com/dremin/RetroBar> - MIT, portable, no installer.

## Install

```powershell
# portable build, no admin needed
Expand-Archive RetroBar-Portable.zip -DestinationPath "$env:LOCALAPPDATA\Programs\RetroBar"
```

Add it to the user autostart:

```powershell
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name RetroBar `
  -Value '"%LOCALAPPDATA%\Programs\RetroBar\RetroBar.exe"'
```

## Settings that matter

Settings live in `%LOCALAPPDATA%\RetroBar\settings.json`. The interesting keys,
with the reason they matter:

| key | value | why |
| --- | --- | --- |
| `Theme` | `Windows 95-98` | the classic bar |
| `AllowBlurBehind` | `false` | **true makes the bar render black** over a dark wallpaper - DWM blurs, RetroBar's WPF surface does not composite |
| `ShowMultiMon` | `true` | one bar per monitor |
| `MultiMonMode` | `1` | enum, not a name: `1` = same as window's monitor, `0` = all windows everywhere, `2` = primary only |
| `ShowQuickLaunch` | `true` | the little icon panel next to Start |
| `QuickLaunchPath` | your folder | the standard `%APPDATA%\Microsoft\Internet Explorer\Quick Launch`, or any folder filled with `.lnk` files |
| `ShowClock` | `true` | |
| `AllowFontSmoothing` | `false` | ClearType makes 8px text look modern |
| `ShowTaskThumbnails` | `false` | the Aero peek thumbnails belong to the wrong decade |
| `CheckForUpdates` | `false` | |
| `TaskbarScale` | `1.0` | |

A working example is in `configs\retrobar\settings.example.json`.

## Tray icons: Hide does not mean hide

RetroBar stores a behaviour per tray icon in `NotifyIconBehaviors`:

| value | meaning | actually hides? |
| --- | --- | --- |
| `0` | HideWhenInactive | no |
| `1` | AlwaysHide | **no** - the icon comes back as soon as its app signals it |
| `2` | AlwaysShow | - |
| `3` | **Remove** | yes, the icon is dropped entirely |

If a tray icon refuses to go away after *right click -> Hide*, set its entry to
`3` instead. `scripts\16-Tray.ps1` does this, and documents how the identifiers
are built (GUID for system icons, `path:index` for application icons).

Two common cases:

- **Meet Now** (Skype). It is a system icon that re-registers itself; `3` in
  RetroBar plus the group policy `HideSCAMeetNow = 1` removes it for good.
- **Two volume icons** when a replacement like EarTrumpet is installed: set the
  Windows volume entry to `3`, keep EarTrumpet's.

## Known quirks

- The native taskbar still exists, hidden, on its original monitor and 16 px
  taller than the visible bar. Anything that reads the *native* taskbar
  rectangle gets the wrong answer - this is exactly what breaks Open-Shell (see
  [04](04-start-menu.md)).
- RetroBar's own Start button opens the **Windows** menu, not Open-Shell's.
  Under the classic theme that menu does not render, so either use the
  keyboard shortcut from [04](04-start-menu.md) or hide the button.
- Maximized windows still think the taskbar is 40 px tall until something
  updates the work area; `classic-maximized-windows-fix` handles the visual
  half of that problem.

![taskbar](../screenshots/desktop.jpg)

*28 px bar, bitmap clock, quick launch on the left - and the colour scheme following the wallpaper.*

Next: [04 - Start menu](04-start-menu.md)
