# 00 - Paths

**There is nothing to adapt.** Every script takes the repository folder from its
own location:

```powershell
$Root = Split-Path -Parent $PSScriptRoot        # scripts\*.ps1
```

so the archive can be unpacked anywhere - `C:\Win98Theme`, `D:\tools\win98`,
a network share - and the theme still works. `Setup.ps1` only has one placement
rule: it must sit next to the `scripts\` folder.

This guide is kept for people installing by hand and for anyone curious about
the folder layout the scripts assume.

## Folder layout

```
<Root>\
  backup\        restore point exports, registry dumps, RetroBar settings copies
  installers\    downloaded installers (cached, safe to delete)
  logs\          per-script logs
  scripts\       the scripts themselves
  state\         generated icons (ico, ico-dib), folder icons, palette state
  staging\       extracted third-party packs (icons, sounds, StartMenu archive)
```

`logs\`, `state\`, `backup\` and `installers\` are created on demand.

## The only per-user paths that remain

These are derived at runtime, not stored in the scripts:

| what | where |
| --- | --- |
| Process Explorer | `%LOCALAPPDATA%\Programs\ProcExp\procexp64.exe` |
| RetroBar | `%LOCALAPPDATA%\Programs\RetroBar`, settings in `%LOCALAPPDATA%\RetroBar` |
| Start menu DLL | `%ProgramFiles%\Open-Shell\StartMenuDLL.dll` |
| Quick Launch folder | `%APPDATA%\Microsoft\Internet Explorer\Quick Launch` |
| wallpaper | read from `HKCU\Control Panel\Desktop\WallPaper` |

Override the generated artefacts with parameters if you want them elsewhere:

```powershell
.\scripts\13b-IcoToDib.ps1 -Source D:\icons -Target D:\icons-dib -Apply
.\scripts\17-AutoPalette.ps1 -StateFile D:\pal.json -LogFile D:\pal.log
.\scripts\18-FolderIcons.ps1 -OutDir D:\folder-icons
```

## If you have an older copy

Releases before v1.1.1 hard-coded one machine's folder. `Setup.ps1` still
rewrites those strings on first run, so old copies keep working, but the clean
fix is to download the current archive.
