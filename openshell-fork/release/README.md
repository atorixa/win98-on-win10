# Open-Shell + RetroBar multi-monitor fix

> This file and the `.cmd` files next to it are the source of the release
> archive. The compiled `StartMenuDLL.dll` itself is attached to
> [Releases](https://github.com/atorixa/win98-on-win10/releases), not committed
> here - build it with `../README.md` if you want your own.

Prebuilt `StartMenuDLL.dll` for **Open-Shell 4.4.198 (x64)**, built from
[atorixa/win98-on-win10](https://github.com/atorixa/win98-on-win10) -
Open-Shell upstream `729c368` plus the patch in
`openshell-fork/patches/0001-retrobar-multimonitor.patch`.

No Visual Studio, no ATL, no build. One script.

## What it fixes

Open-Shell reads the taskbar rectangle from the **native** Windows 10 taskbar.
RetroBar hides that window but keeps it alive with its old geometry on its own
monitor, so with any third-party taskbar Open-Shell:

- creates its menu on the wrong monitor,
- shows it for a frame there,
- then jumps to the screen you actually clicked.

After the patch Open-Shell looks for the visible RetroBar window instead, so the
menu appears on the monitor under the cursor, on the first frame.

## Requirements

- Windows 10 x64 (verified on 19044) or Windows 11 x64.
- **Open-Shell 4.4.198** already installed and started once:
  https://github.com/Open-Shell/Open-Shell-Menu/releases/tag/v4.4.198
- RetroBar, if you want the multi-monitor behaviour to matter.
- Administrator rights for the file swap.

The DLL is built against the static CRT - no VC++ redistributable needed.

## Install

1. Extract the archive anywhere.
2. Right-click `Install.cmd` -> *Run as administrator*, or just double-click it
   and confirm the prompt.
3. Answer *Yes* to the Explorer restart, or sign out and back in afterwards.

The script:

- checks that Open-Shell is present and is version 4.4.198 (asks before
  continuing on a mismatch),
- saves the stock DLL as `StartMenuDLL.original.dll` (once),
- renames the in-use DLL aside and copies the patched one - Explorer keeps the
  old file mapped, and a loaded DLL cannot be replaced but *can* be renamed, so
  this avoids killing Explorer mid-install,
- verifies the SHA256 of the result and rolls back automatically on any failure.

Nothing else is touched: no registry, no services, no other Open-Shell files.

## Verify

Run `Verify.cmd`. It prints the SHA256 of the installed DLL:

```
77D3F8FB90CA6E754D3F9890E3A8DCD86F0CDD1C845F1260D8DE65F675DA1490
```

`StartMenuDLL.dll` in this archive has exactly that hash. Anything else is not
this build.

## Uninstall

Run `Uninstall.cmd` (also elevates itself). It puts `StartMenuDLL.original.dll`
back and asks you to restart Explorer. Alternatively, reinstall Open-Shell
4.4.198 over itself.

## Source and license

- Patch: https://github.com/atorixa/win98-on-win10/blob/main/openshell-fork/patches/0001-retrobar-multimonitor.patch
- Build notes: `openshell-fork/README.md` in the same repository.
- Open-Shell is MIT; this DLL is a modified build of it and is distributed under
  the same MIT terms. The full Open-Shell licence is in `LICENSE` here.
- No Microsoft binaries are included. Windows is a trademark of Microsoft.
