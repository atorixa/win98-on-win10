# 06 - Icons

Three traps, in the order they will hit you.

## Trap 1: PNG frames inside .ico

A `.ico` can hold either old DIB (BMP) frames or PNG-compressed frames. Windows
renders **PNG frames only at 256x256**. For 16, 32 and 48 px the shell silently
refuses the file and falls back to its built-in icon - no error, no log line,
nothing changes on screen.

The first version of this project built "PNG in ICO" files. The registry pointed
at them, the files were valid, `Shell Icons` was correct, and the desktop looked
exactly the same. Hours later:

```powershell
# how to tell
$b = [IO.File]::ReadAllBytes('folder.ico')
$off = [BitConverter]::ToUInt32($b, 6 + 12)
if ($b[$off] -eq 0x89 -and $b[$off+1] -eq 0x50) { 'PNG frame - will not render' }
```

`scripts\13b-IcoToDib.ps1` rewrites any .ico into 32bpp DIB frames plus the
1bpp AND mask:

```powershell
pwsh .\scripts\13b-IcoToDib.ps1 -Apply
```

`-Apply` repoints every registry value that still points at the old files: the
`Shell Icons` slots, the Explorer `CLSID` icons, and the file-class icons for
folders and `.txt` that `13-Icons.ps1` writes under `Software\Classes`.

## Trap 2: the system drive has its own icon

`Shell Icons` slot 8 covers hard disks `D:`, `E:`, ... but the drive Windows
booted from keeps the Windows logo. It is only overridable per drive:

```
HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons\C\DefaultIcon
```

Two details:

- it is read from **HKLM only**; the same key under HKCU is ignored;
- the icon is cached per item, so changing the *path* to a new file name forces
  the shell to re-read it. That is why the deployed icon is sometimes called
  `drive-c-<date>.ico`.

See `configs\registry\drive-icons-hklm.reg`.

## Trap 3: the icon cache cannot always be cleared

```
%LOCALAPPDATA%\Microsoft\Windows\Explorer\iconcache_32.db
%LOCALAPPDATA%\Microsoft\Windows\Explorer\iconcache_idx.db
```

`iconcache_16.db` and the thumbnail caches delete fine once Explorer is dead.
`iconcache_32.db` and `iconcache_idx.db` stay locked ("access denied") even from
an elevated prompt, because some shell host keeps a handle.

Consequence: **new** items pick up new icons immediately, **already cached**
items may keep the old picture until Windows rebuilds the cache on its own.
Workaround that always works: point the registry at a new file name.

## The icon sets

```powershell
pwsh .\scripts\13-Icons.ps1      # generic slots + core CLSIDs
pwsh .\scripts\13b-IcoToDib.ps1 -Apply
pwsh .\scripts\18-FolderIcons.ps1 # navigation pane special folders
```

`13-Icons.ps1` writes:

- `HKCU\...\Explorer\Shell Icons` slots 0,1,2,3,6,8,9,10,11
- **the same values in HKLM** - on 19044 the per-user key alone did not apply
- `HKCU\...\Explorer\CLSID\{...}\DefaultIcon` for This PC, Recycle Bin,
  Network, Control Panel

`18-FolderIcons.ps1` handles the navigation pane entries. The upstream icon pack
has Windows 98's "folder with documents" and "folder with movie", but no
My Pictures / My Music folders, so those two are composed the way Windows 98
did it - a closed folder plus a small glyph:

| folder | source |
| --- | --- |
| Desktop | `desktop` |
| Documents | `directory_open_file_mydocs` |
| Downloads | `directory_closed` + drawn green arrow |
| Music | `directory_closed` + `note` glyph |
| Pictures | `directory_closed` + `wia_img_color` glyph |
| Videos | `directory_movie` |

Writes go to both `HKCU\...\Explorer\CLSID` and `HKCU\Software\Classes\CLSID`,
because different parts of the shell read different ones.

## Where to get the art

The scripts expect a pack of PNGs named `<name>-0.png` ... `<name>-5.png`, where
the suffix is a size variant. The pack used here is a fan recreation of the
Windows 98 shell icons (16/32/48 px variants, ~450 base icons).

`13-Icons.ps1` has no `-PackRoot` switch: it reads the pack from
`staging\win98icons\Win98-Icons-main\icons` (or anything inside
`staging\win98icons\` when that subfolder is absent). So unpack the archive
there and run it without arguments. `18-FolderIcons.ps1` does take one:

```powershell
pwsh .\scripts\18-FolderIcons.ps1 -PackRoot D:\icons\Win98-Icons\icons
```

No icon art is shipped in this repository - it belongs to Microsoft and to
whoever re-drew it.

## What still looks modern, and why

- Shortcuts on the desktop take their icon from the target executable. Changing
  that means editing each `.lnk`, not a registry slot.
- Some UWP apps draw their own icons in their own window.

Next: [07 - Sounds](07-sounds.md)
