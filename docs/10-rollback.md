# 10 - Rollback

Two levels, both tested.

## Level 1 - remove the look, keep the files

```powershell
pwsh .\scripts\RESET-ALL.ps1 -Yes
```

What it does, in order:

1. stops the background watchers (wallpaper, frames);
2. removes the autostart entries this project created
   (`RetroBar`, `Win98AutoPalette`, `Win98Frames`, `Open-Shell Start Menu`);
3. sets `Disabled = 1` on every Windhawk mod, stops and disables the
   `Windhawk` service;
4. stops RetroBar and Open-Shell;
5. uninstalls Open-Shell via `msiexec /X`, or deletes its folder;
6. deletes the registry keys: `Shell Icons` (HKCU and HKLM), `DriveIcons`,
   and every `CLSID\...\DefaultIcon` that points into the project folder;
7. removes the `taskmgr.exe` IFEO redirect;
8. restores `HKCU\Control Panel\Colors` from `state\colors-before-*.json`
   (the snapshot is taken by `17-AutoPalette.ps1` the first time it changes the
   colours), resets `UserPreferencesMask`, renames `DefaultColors\Standard_orig`
   back;
9. clears the sound assignments that point into the project;
10. restarts Explorer and refreshes the icon cache.

Without `-Yes` it prints the plan and touches nothing. `-DryRun` does the same
with more detail. `-RestoreFromBackup` additionally imports every `.reg` from the
newest backup folder.

## Level 2 - put the registry back exactly

```powershell
pwsh .\scripts\99-Rollback.ps1
```

Imports `backup\<newest>\registry\*.reg`, restores the theme folder and the
wallpaper, stops RetroBar, restarts Explorer. Use it when the theme itself is
broken and you want the machine's original state, not just "without the skin".

The backups are never deleted by either script.

## Level 3 - the nuclear option

The System Restore point created by `01-Backup.ps1`:

```powershell
Get-ComputerRestorePoint | Select-Object SequenceNumber, Description, CreationTime
# System Properties -> System Protection -> System Restore
```

It exists only if you ran step 0. If the machine boots into a black desktop with
no taskbar, that is not a broken theme - it is Explorer failing to load the
Open-Shell DLL after a bad copy. `Ctrl+Shift+Esc`, *File -> Run*,
`explorer.exe` brings it back, then restore the original DLL from
`backup\openshell-installed-4.4.198`.

## What is not covered

- Files you deleted by hand.
- The icon cache (`iconcache_32.db` cannot be deleted while the shell runs; it
  rebuilds itself eventually).
- Anything done by the packs' own installers.

Back to [README](../README.md)
