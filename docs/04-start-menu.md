# 04 - Start menu: Open-Shell, forked to survive RetroBar

Windows 10's own Start menu does not render under the classic theme. Open-Shell
draws a real Win32 menu, which does. Out of the box, however, it has a
multi-monitor bug that makes it unusable with any third-party taskbar - this
repository ships the fix.

## The bug

Open-Shell asks the shell where the taskbar is:

```cpp
GetTaskbarPosition(s_TaskBar, NULL, &initialMonitor, NULL);   // MenuContainer.cpp
```

`GetTaskbarPosition` answers from the **native** taskbar window - `Shell_TrayWnd`
or `Shell_SecondaryTrayWnd`. RetroBar hides those windows but does not delete
them, and they keep their original rectangles: 40 px tall, 2 px wider than the
monitor, and on their own monitor. So Open-Shell:

1. creates the menu on the monitor of the *hidden* native bar,
2. measures against a rectangle the user cannot see,
3. and, when the bar the user actually clicked lives elsewhere, the menu is
   moved - hence the one-frame flash on the wrong screen, then the jump.

You can see it in Open-Shell's own log with `LogCategories = 0xFFF`:

```
Taskbar Rect: 1918, 1060, 3842, 1082     <- hidden Windows 10 bar, note 3842 > 3840
Main Rect:    1920, 0, 3840, 1052
```

## The fix

114 lines added across three files. See `openshell-fork/patches/0001-retrobar-multimonitor.patch`.

1. `StartMenuDLL.cpp` / `.h` - two helpers:
   - `FindRetroBarTaskbar(HMONITOR)` enumerates top-level windows of class
     `HwndWrapper[RetroBar...]` with the title `RetroBar Taskbar` and returns
     the one whose rectangle belongs to the requested monitor.
   - `FindRetroBarTaskbarUnderCursor()` resolves the monitor from the cursor and
     calls the above.
2. `MenuContainer.cpp`:
   - `initialMonitor` prefers the RetroBar bar under the cursor, so the menu is
     created on the right screen from the first frame;
   - in `ShowMenu`, if a RetroBar bar exists on `s_MenuMonitor`, the menu limits
     and the start rectangle are computed from that bar instead of the native
     one, and `s_TaskBar` is cleared.

Result, same log:

```
RetroBar taskbar: 1920, 1052, 3840, 1080
Main Rect:        1920, 0, 3840, 1052
Start Rect:       1920, 1052, 1948, 1080
```

## Building

```powershell
git clone https://github.com/Open-Shell/Open-Shell-Menu.git
cd Open-Shell-Menu
git checkout 729c368
git apply ..\0001-retrobar-multimonitor.patch
```

Requirements: Visual Studio 2022 with **C++ ATL and ATLMFC**, Windows SDK.
If `atlbase.h` is missing, add the components with the VS installer:

```powershell
"C:\Program Files (x86)\Microsoft Visual Studio\Installer\setup.exe" modify `
  --installPath "C:\Program Files\Microsoft Visual Studio\2022\Community" `
  --add Microsoft.VisualStudio.Component.VC.ATL `
  --add Microsoft.VisualStudio.Component.VC.ATLMFC --quiet --norestart
```

NuGet restores do not work for the `packages.config` project, download the
package by hand:

```powershell
Invoke-WebRequest https://www.nuget.org/api/v2/package/nlohmann.json/3.11.2 -OutFile j.nupkg
Expand-Archive j.nupkg -DestinationPath Src\packages\nlohmann.json.3.11.2
```

Then:

```powershell
msbuild Src\OpenShell.sln /t:StartMenuDLL /p:Configuration=Release /p:Platform=x64 /m
# -> build\bin\Release64\StartMenuDLL.dll
```

## Deploying

1. Install the official Open-Shell 4.4.198 and run it once - it registers the
   shell hook and drops `StartMenuHelper64.dll` into `System32`.
2. Replace the DLL:
   - prebuilt: unpack the release archive and run `Install.cmd` (elevates
     itself, verifies the hash, rolls back on failure);
   - your own build: `.\scripts\deploy-openshell-patch.cmd`, elevated.
3. Restart Explorer or sign out, then `Ctrl+Esc` to check the menu.

**Explorer keeps `StartMenuDLL.dll` mapped**, so the file cannot be overwritten
while the shell runs - `copy` fails with *"being used by another process"*. But a
loaded DLL cannot be replaced, and it *can* be renamed. Both installers do
exactly that: rename the old file aside, copy the new one in. No need to kill
Explorer in the middle of the install.

The renamed file stays as `StartMenuDLL.dll.old` until the next install or a
reboot, because Explorer still holds a handle to it. That is expected - deleting
it by hand fails and is pointless.

A backup of the untouched 4.4.198 files is kept in
`backup\openshell-installed-4.4.198`.

## Settings that give the 98 look

```
HKCU\Software\OpenShell\StartMenu\Settings
  MenuStyle       = Classic1
  SkinC1          = "Classic Skin"
  StartButtonType = ClasicButton      (the typo is upstream's)
```

## How to open it

Open-Shell's own Start button is drawn on the native taskbar, which RetroBar
hides, so the button is invisible. Use the keyboard:

- `Ctrl+Esc` - toggles the menu.
- The Win key belongs to PowerToys Run in this setup; leave it there.

RetroBar's Start button opens the **Windows** menu, not this one.

## Known behaviour

The menu opens on the monitor **under the cursor**, not on the monitor of the
button you clicked - RetroBar's button is not Open-Shell's. If you prefer the
other rule, `FindRetroBarTaskbarUnderCursor()` is the one function to change.

Next: [05 - Colours](05-colors.md)
