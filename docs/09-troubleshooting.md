# 09 - Troubleshooting

Every entry here is a problem that actually happened while building this, with
the diagnosis, not a guess.

## "I changed the registry and nothing happened"

Ninety percent of the time: **Windows reads it at logon**. Affected:

- `WindowMetrics` (frame width, caption height, scrollbar size)
- `HKCU\Control Panel\Colors` for the non-client area
- the classic-theme palette itself

Sign out and back in, then re-check. `SetSysColors` (used by
`17-AutoPalette.ps1`) is the one way to change colours without signing out, and
it does not cover window metrics.

## "Right-click gives a white column with arrows"

The XAML context menu is trying to render without a visual style. Fix:
Windhawk mod `disable-immersive-context-menus`. The
`{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}` registry tweak is Windows 11 only and
does nothing on 19044.

## "Task Manager closes immediately"

Expected. The modern Task Manager cannot draw without a style. Use
`07-TaskManager.ps1`, which redirects `taskmgr.exe` to Process Explorer via
Image File Execution Options.

## "Alt+Tab shows nothing"

Same cause. `AltTabSettings = 1` brings back the Win32 switcher, which draws
fine.

## "The Start menu opens on the wrong monitor and jumps"

You are running stock Open-Shell next to RetroBar. Read
[04-start-menu.md](04-start-menu.md); the fork in this repository fixes exactly
this.

## "The Start menu takes about 400 ms to appear"

Measured on the reference machine: click, `Win`, and `StartMenu.exe -toggle`
all take 350-410 ms before the menu window even exists, while explorer burns
only 50-60 ms of CPU in that time - so it is waiting, not computing. Posting
`OpenShellMenu.StartMenuMsg` (`MSG_TOGGLE`) straight to the RetroBar-owned
`Shell_TrayWnd` gives 17-19 ms, which pins the delay to everything that happens
*before* that message: the shell handles the Win key itself, tries to open the
modern Start menu, fails (the classic theme breaks it), and only then sends
`WM_SYSCOMMAND/SC_TASKLIST` to Progman.

Two things were tried and measured:

- `LogCategories = 4095` (the logging left over from debugging) writes a few
  hundred lines per open. Setting it to `0` saves ~40 ms. Worth doing.
- A low-level `WH_KEYBOARD_LL` hook that swallows a lone Win key up and posts
  `MSG_TOGGLE` itself does bring the menu to ~20 ms, **but on Windows 10 it
  leaves the shell in a retry loop** - the search host pops up every ~350 ms and
  explorer spins at ~100% of a core. It was reverted; do not ship it.

So ~400 ms is what a stock Windows 10 shell costs here. Killing
`StartMenuExperienceHost` does not change it, and a resident `StartMenu.exe` does
not either.

## "The new StartMenuDLL.dll will not copy"

Explorer has it mapped, so the file cannot be overwritten - but a loaded DLL
*can* be renamed. Rename it aside and copy the new one in, no need to kill the
shell:

```powershell
Rename-Item 'C:\Program Files\Open-Shell\StartMenuDLL.dll' 'StartMenuDLL.dll.old'
Copy-Item .\StartMenuDLL.dll 'C:\Program Files\Open-Shell\' -Force
```

Restart Explorer afterwards so the old image unloads. `StartMenuDLL.dll.old`
stays until the next install or a reboot; that is expected.

## "RetroBar's bar is black"

`AllowBlurBehind` is `true` and the wallpaper behind it is dark. Set it to
`false` in `settings.json` and restart RetroBar.

## "A tray icon will not hide"

RetroBar's "Hide" maps to `AlwaysHide`, which the owning application can undo.
Use `Remove` (`Behavior: 3`) instead - see [03-taskbar.md](03-taskbar.md).

## "My new icons do not show up"

Three candidates, in order:

1. the `.ico` has PNG frames instead of DIB frames ([06-icons.md](06-icons.md));
2. the icon cache still holds the old picture - point the registry at a new file
   name;
3. the key is in HKCU but the shell reads HKLM (true for `DriveIcons`, and on
   19044 it was true for `Shell Icons` as well).

## "The build fails with atlbase.h not found"

Visual Studio is installed without ATL. Add
`Microsoft.VisualStudio.Component.VC.ATL` and `...VC.ATLMFC`.

## "NuGet restore says Nothing to do"

The project uses `packages.config`, which `msbuild -t:Restore` does not handle
in this configuration. Download the package manually:

```powershell
Invoke-WebRequest https://www.nuget.org/api/v2/package/nlohmann.json/3.11.2 -OutFile j.nupkg
Expand-Archive j.nupkg -DestinationPath Src\packages\nlohmann.json.3.11.2
```

## "The installer exits with 1639 / 87"

- `1639` - that command line option does not exist. Open-Shell's bootstrapper
  takes `/quiet`, not `/S` or `/VERYSILENT`.
- `87` - the VS installer rejects an argument. `--wait` is not one of its
  options, and `--installPath` with spaces must be quoted inside a `.cmd`
  wrapper, not passed through `Start-Process -ArgumentList` as an array.

## "The bar and the menu disagree about the work area"

The native taskbar is still 40 px tall in the shell's model while RetroBar draws
28 px. `classic-maximized-windows-fix` handles the visual side; some maximized
windows may still reserve a few pixels too many.

## "Everything looks wrong after enabling the theme"

`scripts\99-Rollback.ps1` or `scripts\RESET-ALL.ps1 -Yes`. The latter removes
the whole setup, the former restores the pre-project registry.

Next: [10 - Rollback](10-rollback.md)
