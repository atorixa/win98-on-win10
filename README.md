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
| Tray icons from 98, dynamic volume | [RetroBar fork](retrobar-fork/README.md) | clear the overrides |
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
| The bar is 28 px tall, the clock is a bitmap font, the wallpaper tint drives the whole colour scheme. | Cubase gets the classic caption and frame while keeping its own dark UI; the VST windows inside it (Serum, StandardCLIP) paint themselves entirely. |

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

## Install

Two ways: one command, or by hand. Both do the same thing - the installer just
runs the scripts in order and downloads what they need.

### What you need

| | |
| --- | --- |
| OS | Windows 10 x64, 1809 or newer. Verified on 19044 (LTSC 21H2). Windows 11 works with caveats |
| Rights | Administrator. The installer asks once, at the start |
| PowerShell | 7.x - `winget install --id Microsoft.PowerShell -e` |
| Disk | ~2 GB of downloads and converted assets, 3 GB free on `C:` is comfortable |
| Time | 30-60 minutes, plus one sign-out |

### 1. Get the files

Green **Code** button -> **Download ZIP**, unpack anywhere, for example
`C:\Win98Theme`. Keep `Setup.ps1` next to the `scripts\` folder - the installer
refuses to run from anywhere else.

Nothing else needs editing: every script derives the repository folder from its
own location, so the theme works from any path and any drive.

### 2. Run the installer

Open PowerShell 7 in that folder and run:

```powershell
pwsh -ExecutionPolicy Bypass -File .\Setup.ps1
```

Add `-DryRun` first if you want to see the whole plan without touching the
machine. Accept the UAC prompt: the script re-launches itself elevated.

### 3. The one manual step: Windhawk mods

Windhawk compiles mods only from its own window, so the installer cannot add
them silently. It opens Windhawk and prints the list - install these ten by
name through the search box, then press Enter in the console:

| mod | what it does |
| --- | --- |
| `classic-theme-enable` | the theme itself |
| `classic-theme-explorer-lite` | Explorer fixes |
| `classic-theme-transparency-fix` | transparency artefacts |
| `classic-theme-uifile-fix` | dialogs that use uifiles |
| `classic-uwp-fix` | lets UWP windows draw |
| `disable-immersive-context-menus` | kills the white XAML context menu |
| `classic-taskbar-context-menu-lite` | classic taskbar right-click menu |
| `win7-command-bar` | the command bar in Explorer |
| `invisible-borders` | no 8 px band around Chromium windows |
| `classic-maximized-windows-fix` | maximized windows stop spilling to the next monitor |

Do **not** install `classic-theme-metrics-fix` - it is for Windows 11 24H2+.

The installer then verifies all ten, checks that the theme mod includes
`winlogon.exe` (the single most common reason "nothing happened") and adds it
if it is missing. If something is still absent, it tells you which one; fix it
and run the script again.

### 4. Sign out and back in

The theme is applied when the session starts: the mod hooks `winlogon`. Window
metrics, the non-client colours and the icon cache are read at logon for the
same reason. No registry trick avoids this.

### 5. Check that it worked

- right-click the desktop - the classic grey menu, not the white column;
- `Ctrl+Esc` - the classic Start menu (RetroBar's own button opens the Windows
  menu, which is invisible under the theme, so the keyboard is the way);
- open Chrome - no 8 px frame around the window;
- Task Manager - it is Process Explorer now, because the modern one crashes.

### What Setup.ps1 does, in order

1. checks the OS, architecture and free space;
2. repoints the scripts at their new folder;
3. runs `01-Backup.ps1` - restore point and registry export;
4. installs Windhawk silently, enables `InjectIntoCriticalProcesses`;
5. the mod wizard described above;
6. installs RetroBar, writes its `settings.json`, adds it to autostart;
7. installs Open-Shell 4.4.198, swaps in the patched `StartMenuDLL.dll` from
   the release, verifies its SHA256, applies the classic skin;
8. installs Process Explorer and redirects `taskmgr.exe` to it;
9. applies the shell tweaks (classic Alt+Tab, menu borders);
10. builds the colour scheme from your wallpaper and starts its watcher;
11. downloads the icon pack, converts it to DIB frames, applies icons to
    Explorer, drives and special folders;
12. downloads the sound pack and assigns the 12 events (needs ffmpeg, the
    installer tries `winget` first);
13. cleans the tray icon list;
14. offers to restart Explorer.

Everything is logged to `logs\setup.log`. Re-running is safe: finished stages
are skipped. Useful flags:

```powershell
pwsh .\Setup.ps1 -DryRun                 # print the plan, change nothing
pwsh .\Setup.ps1 -SkipMods               # no mod wizard this time
pwsh .\Setup.ps1 -NoRestart              # do not restart Explorer at the end
pwsh .\Setup.ps1 -Only icons,sounds      # run selected stages only
```

Stage names: `preflight, paths, backup, windhawk, mods, retrobar, openshell,
tools, tweaks, colors, icons, sounds, tray, finish`.

### Installing by hand

Every step above is a script, and the `docs\` guides explain each one:

```
docs\00-adapting-paths.md   where the scripts expect things (nothing to edit)
docs\01-prerequisites.md    backup first, always
docs\02-classic-theme.md    Windhawk and the ten mods
docs\03-taskbar.md          RetroBar
docs\04-start-menu.md       Open-Shell and the patch
docs\05-colors.md           palette from the wallpaper
docs\06-icons.md            icon pack, DIB frames, cached icons
docs\07-sounds.md           sound pack and ffmpeg
docs\08-frames.md           why 3 px is the floor
docs\09-troubleshooting.md  every failure that actually happened
docs\10-rollback.md         three levels of undo
```

Install in that order. The only difference from the installer: you download the
packs, install Windhawk, RetroBar and Open-Shell yourself.

### Uninstall

```powershell
pwsh .\scripts\RESET-ALL.ps1 -Yes
```

Removes the autostart entries, the mods, RetroBar, Open-Shell, every registry
key this project writes, restores the original colours and restarts Explorer.
Without `-Yes` it only prints the plan. Details: [docs/10-rollback.md](docs/10-rollback.md).

## Repository layout

```
Setup.ps1           one-command installer - start here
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
the cursor. It is 114 lines in three files - see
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
