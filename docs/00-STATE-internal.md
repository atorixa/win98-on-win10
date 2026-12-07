# Windows 98 look on Windows 10 IoT LTSC 21H2 (19044.7846)

State as of 2026-12-07, 16:45. Everything here is reversible; each item lists how.

## What is installed and active

### 1. Classic theme (the real one)
- Mechanism: `classic-theme-enable` Windhawk mod hooks `winlogon.exe` and closes
  access to the session's ThemeSection. Nothing on disk is patched.
- Windhawk 1.7.3, service `Windhawk`, `InjectIntoCriticalProcesses = 1`.
- Active mods (HKLM\SOFTWARE\Windhawk\Engine\Mods, Disabled=0):
  - classic-theme-enable 1.2.9
  - classic-theme-explorer-lite 1.3
  - classic-theme-transparency-fix 1.5
  - classic-theme-uifile-fix 1.2.1
  - classic-uwp-fix 0.3
  - disable-immersive-context-menus 1.0.0
  - classic-taskbar-context-menu-lite 1.0.0
  - win7-command-bar
  - invisible-borders
  - classic-maximized-windows-fix
- **Undo:** disable/remove the mods in the Windhawk UI, restart Explorer.

### 2. Taskbar — RetroBar (portable, no installer)
- `C:\Users\atorixa\AppData\Local\Programs\RetroBar\RetroBar.exe`
- Settings: `%LOCALAPPDATA%\RetroBar\settings.json`
  - Theme "Windows 95-98", AllowBlurBehind false
  - ShowMultiMon true, MultiMonMode 1 (= SameAsWindow)
  - QuickLaunchPath `C:\System\panel1` (her icon panel)
  - `NotifyIconBehaviors`: `Behavior: 3` = Remove (the only value that really
    hides a tray icon in RetroBar; 1 = AlwaysHide comes back). Used to drop
    "Meet Now" and the duplicate Windows volume icon.
- Backups of settings: `backup\retrobar-settings-*.json`
- **Undo:** exit the process; delete the folder.

### 3. Start menu — Open-Shell, local fork with a multi-monitor fix
- Source: `src\Open-Shell-Menu` (upstream `Open-Shell/Open-Shell-Menu`, commit 729c368, 2026-11-07)
- Local patches (only these two files were touched):
  - `Src\StartMenu\StartMenuDLL\StartMenuDLL.cpp` — added `FindRetroBarTaskbar()`
    and `FindRetroBarTaskbarUnderCursor()`: they enumerate windows of class
    `HwndWrapper[RetroBar...]` with title `RetroBar Taskbar` and pick the one on a
    given monitor.
  - `Src\StartMenu\StartMenuDLL\MenuContainer.cpp` — two places:
    (a) `initialMonitor` now prefers the monitor of the RetroBar bar under the
    cursor, so the menu never flashes on the wrong screen; (b) in `ShowMenu`,
    when a RetroBar bar exists on `s_MenuMonitor`, the menu limits / start rect are
    computed from that bar instead of the hidden native taskbar, and `s_TaskBar`
    is cleared.
- Build: VS 2022 Community + ATL/ATLMFC (installed for this), Windows SDK 26100.
  `msbuild Src\OpenShell.sln /t:StartMenuDLL /p:Configuration=Release /p:Platform=x64`
  → `build\bin\Release64\StartMenuDLL.dll`
- Deployed over the official 4.4.198 install in `C:\Program Files\Open-Shell\`
  via `scripts\deploy-openshell-patch.cmd` (needs elevation, **kills Explorer**
  because Explorer itself has the DLL loaded and the file is locked otherwise).
- Original 4.4.198 binaries: `backup\openshell-installed-4.4.198`
- Verified by Open-Shell's own log (`%LOCALAPPDATA%\OpenShell\StartMenuLog.txt`,
  `LogCategories = 0xFFF`):
  `Taskbar Rect: 1918,1060,3842,1082` (hidden native bar, note it overflows the
  monitor) vs `RetroBar taskbar: 1920,1052,3840,1080`.
- Startup: `HKLM\...\Run\Open-Shell Start Menu = "C:\Program Files\Open-Shell\StartMenu.exe" -autorun`
- Skin settings: `MenuStyle=Classic1`, `SkinC1="Classic Skin"`, `StartButtonType=ClasicButton`
- **Undo:** `msiexec /X{E7FAF594-3859-4121-9030-EDB2880E562F}` or restore the folder from backup.

### 4. Task Manager -> Process Explorer
- `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe`
  `Debugger = "C:\Users\atorixa\AppData\Local\Programs\ProcExp\procexp64.exe"`
- **Undo:** `pwsh 07-TaskManager.ps1 -Remove`

### 5. Alt+Tab
- `HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\AltTabSettings = 1`
- **Undo:** delete the value, restart Explorer.

### 6. Colour scheme — automatic, derived from the wallpaper
- `scripts\17-AutoPalette.ps1`
  - reads `HKCU\Control Panel\Desktop\WallPaper`
  - samples it 48x48, builds a weighted hue of the saturated pixels
    (circular mean, so reds and violets don't average into grey)
  - generates a full Win98 scheme from that hue with fixed lightness targets,
    so the UI stays light grey with one tint
  - writes `HKCU\Control Panel\Colors` (persistent) **and** calls `SetSysColors`
    (live — no logoff needed) + broadcasts `ImmersiveColorSet`
  - remembers what it applied in `state\autopalette.json`
  - `-Watch` polls every 5 s and re-applies when the wallpaper changes
  - log: `logs\autopalette.log`
- Autostart: `HKCU\...\Run\Win98AutoPalette` runs the watcher hidden at logon.
- Cost measured, not guessed: 15.6 ms CPU per 10 s = 0.16 % of one core,
  0.013 % of the whole 12-thread CPU; 85 MB working set.
- The older `06-Colors.ps1` (fixed `plum` / `original` palettes) still exists as a
  manual fallback; it is no longer part of the normal flow.

### 7. Icons
- **Important:** the shell does not render PNG-compressed frames inside .ico
  below 256x256. Icons built as "PNG in ICO" are silently ignored and Windows
  quietly falls back to its own icons. All shipped icons are DIB (BMP) frames now.
  - `scripts\13b-IcoToDib.ps1` converts any .ico into DIB frames
    (`state\ico-dib\`) and can repoint the registry (`-Apply`).
- `scripts\13-Icons.ps1` — general icon slots:
  - `HKCU\...\Explorer\Shell Icons` slots 0,1,2,3,6,8,9,10,11
  - same values mirrored in `HKLM\...\Explorer\Shell Icons` (HKCU alone proved
    unreliable on this build)
  - `HKCU\...\Explorer\CLSID\{...}\DefaultIcon` — This PC, Recycle Bin, Network,
    Control Panel
- `scripts\18-FolderIcons.ps1` — the special folders in the navigation pane:
  - Desktop, Documents, Downloads, Music, Pictures, Videos
  - Desktop/Documents/Videos reuse the pack's own variants
    (`directory_open_file_mydocs`, `directory_movie`, `desktop`);
    Pictures/Music/Downloads are composed from `directory_closed` + a glyph,
    the way Windows 98 did it for My Pictures / My Music
  - written to both `HKCU\...\Explorer\CLSID\{...}\DefaultIcon` and
    `HKCU\Software\Classes\CLSID\{...}\DefaultIcon`
- `HKCU\...\Explorer\DriveIcons\{C,F}\DefaultIcon` — the system drive uses its own
  icon, not the generic drive slot; without this key C: keeps the Windows 10 logo.
- **Known caveat:** `%LOCALAPPDATA%\Microsoft\Windows\Explorer\iconcache_32.db` and
  `iconcache_idx.db` cannot be deleted even from an elevated prompt (open handle,
  access denied). New items pick up the new icons immediately, previously cached
  items may keep the old picture until the cache is rebuilt by Windows itself.

### 8. Sounds
- `scripts\14-Sounds.ps1` converts the Win9x pack to 22050 Hz mono WAV into
  `state\sounds\` and assigns them under `HKCU\AppEvents\Schemes\Apps\...`
- **Undo:** `14-Sounds.ps1 -Undo`

### 9. Registry tweaks required by the classic theme
- `HKCU\Control Panel\Desktop\UserPreferencesMask = 9E 1E 05 80 12 01 00 00`
- `HKLM\...\Themes\DefaultColors\Standard` renamed to `Standard_orig`
- **Undo:** `10-Win98Tweaks.ps1 -Undo`

### 10. Window frames
- A classic-theme window with `WS_THICKFRAME` always draws a 3px bevel
  (`SM_CXSIZEFRAME`); `BorderWidth`/`PaddedBorderWidth` are read by DWM at logon,
  so registry edits do nothing until the next sign-in. 3px is the floor — no mod
  makes it 1px.
- `invisible-borders` mod removes the band entirely on DWM-drawn windows
  (Chrome, Electron apps, Explorer); classic windows keep 3px.
- `classic-maximized-windows-fix` stops maximized windows from spilling their
  frame onto the neighbouring monitor.
- `scripts\15-Frames.ps1` (strip `WS_THICKFRAME`) exists but is **not** used: it
  removes the frame completely and kills edge drag-resize. Explicitly rejected.

## Autostart inventory (relevant entries only)
- `HKCU\...\Run\RetroBar` — the taskbar
- `HKCU\...\Run\Win98AutoPalette` — wallpaper watcher (hidden powershell)
- `HKLM\...\Run\Open-Shell Start Menu` — menu host
- service `Windhawk` — classic theme + mods

## Known limitations (verified, not guesses)
- App windows that draw their own chrome (Chrome, Discord, OpenCode, Cubase)
  keep modern title bars; `titlebar-for-everyone` would change that, not installed.
- Icon cache caveat above: some already-cached icons may lag behind.
- The Open-Shell menu opens on the monitor of the **cursor**, not of the clicked
  button. That was a deliberate choice (RetroBar's own Start button belongs to
  Windows, not to Open-Shell).

## Rollback
- `scripts\99-Rollback.ps1` — restores the pre-mod registry, theme files and
  wallpaper, stops RetroBar, restarts Explorer.
- Full backup from before any change: `backup\2026-12-07_014930`
  (registry exports, theme folder, wallpaper, installed apps, scheduled tasks,
  System Restore checkpoint "Pre-Win98Mod").
- `backup\openshell-installed-4.4.198` — untouched official Open-Shell binaries.

## Files

```
C:\Users\atorixa\Win98Mod
  backup\      registry/theme/wallpaper/retrobar/openshell snapshots
  installers\  downloaded setup files
  logs\        logs + screenshots of every step
  scripts\     01-Backup 05-Theme 06-Colors 07-TaskManager 08-ShellFixes
               09-WindhawkSystemInjection 10-Win98Tweaks 11-RestoreHighContrast
               12-OpenShell 13-Icons 13b-IcoToDib 14-Sounds 15-Frames
               16-Tray 17-AutoPalette 18-FolderIcons 99-Rollback
               + deploy-openshell-patch.cmd, install-atl.cmd, install-openshell.cmd,
                 clear-icon-cache*.cmd, write-hklm-shellicons.cmd
  src\         Open-Shell-Menu fork (git clone, local patches)
  state\       ico\, ico-dib\, folder-icons\, sounds\, palettes, autopalette.json
  staging\     extracted packs (icons, sounds)
```
