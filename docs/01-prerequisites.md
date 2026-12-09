# 01 - Prerequisites and the backup

Do this before anything else. The whole project is reversible, but only because
this step exists.

## 1. Know what you have

```powershell
Get-ComputerInfo | Select-Object WindowsProductName, OsBuildNumber, OsArchitecture
```

Windows 10 1809+ is required. The classic-theme mods target `uxtheme` internals
that change between builds; 19044 is the build this was verified on.

## 2. Run the backup script

```powershell
pwsh .\scripts\01-Backup.ps1
```

It does four things:

1. **A System Restore checkpoint** named `Pre-Win98Mod`. This needs
   `Checkpoint-Computer`, which only exists in Windows PowerShell 5.1, so the
   script calls `powershell.exe` explicitly. Windows rate-limits restore points
   to one per 24 h; the script temporarily clears
   `SystemRestorePointCreationFrequency` and puts it back afterwards.
2. **Registry export** of every key this project touches (the exact list lives in
   `scripts\01-Backup.ps1`): `HKCU\Control Panel`, `HKCU\...\Themes`, `DWM`,
   `Explorer\Advanced`, `Wallpapers`, `Run`, `Policies`, `AppEvents\Schemes`,
   `Software\OpenShell`, `Explorer\Shell Icons`, `Explorer\CLSID`,
   `Software\Classes\{Folder,Directory,txtfile,.txt}`;
   `HKLM\...\Themes`, `Policies`, `Winlogon`, `Run`, `Run32`,
   `FontSubstitutes`, `Fonts`, `Explorer\Advanced`, `Explorer\Shell Icons`,
   `Explorer\DriveIcons`, `Image File Execution Options\taskmgr.exe`.
3. **Files**: the theme folders, the current wallpaper, installed programs,
   scheduled tasks and the autostart entries.
4. **A manifest** with SHA256 of everything it wrote, in
   `backup\YYYY-MM-DD_HHMMSS\manifest.json`, plus a pointer in
   `backup\LATEST.txt`.

## 3. Keep the restore point

Write the name down somewhere outside the machine:

```powershell
Get-ComputerRestorePoint | Select-Object CreationTime, Description
```

If the machine stops booting into a usable desktop after the theme is enabled,
this point is the way back: *System Properties -> System Protection -> System
Restore*, or from WinRE.

## 4. Expect a sign-out

Several settings - window metrics, non-client colours, the icon cache - are read
by Windows when the session starts. You will sign out at least once during the
setup. Do not fight it; it is not a bug and no registry change can avoid it.

Next: [02 - The classic theme](02-classic-theme.md)
