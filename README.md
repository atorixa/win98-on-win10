# Windows 98 look on Windows 10

[Русский](README.ru.md) | **English**

A complete, reversible way to make Windows 10 look and feel like Windows 98:
the real classic theme (not a skin), a working 95/98 taskbar with multiple
monitors, a classic Start menu that does not jump between screens when a
third-party taskbar is in use, an automatic colour scheme derived from your
wallpaper, Windows 98 icons, Windows 98 sounds, and a one-command rollback.

Everything here was built and verified on **Windows 10 IoT Enterprise LTSC 21H2
(build 19044)** with three monitors at 100% DPI. Windows 10 1809+ should work.
Windows 11 works differently in several places - see [docs](docs/).

![Windows 98 look on Windows 10](screenshots/overview.jpg)

*Classic Start menu, Windows 98 icons in Explorer, Process Explorer instead of
Task Manager, 95/98 taskbar - on Windows 10 21H2, three monitors.*

## What you get

| Piece | How | Reversible |
| --- | --- | --- |
| Classic theme (real, not a skin) | Windhawk mod `classic-theme-enable` | disable the mod |
| Windows 95/98 taskbar, per monitor | [RetroBar](https://github.com/dremin/RetroBar) | exit the app |
| Classic Start menu | local fork of [Open-Shell](https://github.com/Open-Shell/Open-Shell-Menu) | uninstall |
| Colour scheme from your wallpaper | `scripts/17-AutoPalette.ps1` | restore `colors-before-*.json` |
| Windows 98 icons | `scripts/13-Icons.ps1`, `13b-IcoToDib.ps1`, `18-FolderIcons.ps1` | delete the registry keys |
| Windows 98 sounds | `scripts/14-Sounds.ps1` | `-Undo` |
| Task Manager -> Process Explorer | `scripts/07-TaskManager.ps1` | `-Remove` |
| Classic Alt+Tab | one registry value | delete it |

## Screenshots

| | |
| --- | --- |
| ![desktop](screenshots/desktop.jpg) | ![apps](screenshots/apps.jpg) |
| The bar is 28 px tall, the clock is a bitmap font, the wallpaper tint drives the whole colour scheme. | Third-party apps keep their own chrome but inherit the classic caption, menu bar and scrollbars. |

## Requirements

- Windows 10 1809 or newer, x64. Verified on 19044.
- Administrator rights for a handful of registry writes and for the Open-Shell
  install. Everything else is per-user.
- PowerShell 7 (`pwsh`) for the scripts. Windows PowerShell 5.1 only has
  `Checkpoint-Computer`, which `01-Backup.ps1` needs.
- Visual Studio 2022 with the **ATL/ATLMFC** components and the Windows SDK,
  but only if you want to rebuild the Open-Shell fork. Everyone else takes the
  prebuilt DLL from Releases - see below.

## Ready-made Start menu patch

The only piece that needs a compiler is the Open-Shell fork. A prebuilt x64
`StartMenuDLL.dll` for Open-Shell 4.4.198 is attached to
[Releases](https://github.com/atorixa/win98-on-win10/releases/latest):

1. install Open-Shell 4.4.198 and run it once;
2. extract the archive anywhere;
3. run `Install.cmd` - it asks for administrator rights itself.

It checks the installed version, saves the stock DLL as
`StartMenuDLL.original.dll`, swaps the file without killing Explorer, verifies
the SHA256 of the result and rolls back on any failure. `Uninstall.cmd` restores
the original, `Verify.cmd` prints the hash of what is installed. The installer
sources are in `openshell-fork/release/`, the DLL is built from this repository's
patch and nothing else.

## Quick start

The scripts assume they live in `C:\Win98Theme`. Adjust the `$Root` /
`$PackRoot` variables if you put them somewhere else (see
[docs/00-adapting-paths.md](docs/00-adapting-paths.md)).

```powershell
# 0. back up first - creates a restore point and exports the registry
pwsh .\scripts\01-Backup.ps1

# 1. the classic theme itself
#    install Windhawk, then add the mods from configs\windhawk-mods.md
#    (InjectIntoCriticalProcesses must be 1)

# 2. taskbar
#    install RetroBar, drop configs\retrobar\settings.example.json in
#    %LOCALAPPDATA%\RetroBar\settings.json, edit QuickLaunchPath

# 3. colours - regenerates itself whenever the wallpaper changes
pwsh .\scripts\17-AutoPalette.ps1
pwsh .\scripts\17-AutoPalette.ps1 -Watch   # or leave it running

# 4. icons (needs the icon pack, see docs/06-icons.md)
pwsh .\scripts\13-Icons.ps1
pwsh .\scripts\13b-IcoToDib.ps1 -Apply
pwsh .\scripts\18-FolderIcons.ps1

# 5. sounds (needs the sound pack, see docs/07-sounds.md)
pwsh .\scripts\14-Sounds.ps1

# 6. Start menu (optional): install Open-Shell 4.4.198, then run
#    Install.cmd from the release archive
```

Restart Explorer once at the end, or sign out and back in: a few metrics and
the icon cache are only read at logon.

## Repository layout

```
docs\               the guides, in order
scripts\            every script, with the same numbering as the guides
configs\            RetroBar settings, Windhawk mod list, .reg examples
openshell-fork\     the multi-monitor fix: patch, build notes, release installer
screenshots\        put your own here before publishing
```

## The one thing that is not upstream

Open-Shell positions its menu from the native Windows taskbar rectangle. When
RetroBar replaces the taskbar, that rectangle belongs to an invisible window on
another monitor, so the menu opens on the wrong screen and jumps. The fork here
teaches Open-Shell to look for the actual RetroBar window on the monitor under
the cursor. It is 105 lines in three files - see
[openshell-fork/README.md](openshell-fork/README.md).

## Rollback

```powershell
pwsh .\scripts\RESET-ALL.ps1 -Yes
```

Stops the watchers, removes the autostart entries, disables the Windhawk mods
and service, uninstalls Open-Shell, deletes every registry key this project
writes, restores the original colours and sounds, restarts Explorer. Without
`-Yes` it only prints the plan.

## Credits

- [Windhawk](https://windhawk.net) and the authors of the classic-theme mods
- [RetroBar](https://github.com/dremin/RetroBar)
- [Open-Shell](https://github.com/Open-Shell/Open-Shell-Menu) (MIT)
- Windows 98 icon and sound recreations are third-party fan packs; their
  origins are documented in `docs/06-icons.md` and `docs/07-sounds.md`.
- Windows, Windows 98 and the Windows logo are trademarks of Microsoft. This
  project ships no Microsoft binaries and is not affiliated with Microsoft.

## License

MIT for the scripts and patches in this repository - see [LICENSE](LICENSE).
Third-party packs keep their own licenses.
