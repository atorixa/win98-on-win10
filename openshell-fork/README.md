# Open-Shell fork: RetroBar-aware menu positioning

Stock Open-Shell cannot place its menu correctly when a third-party taskbar
(RetroBar) replaces the Windows one. This is the patch that fixes it.

```
patches\0001-retrobar-multimonitor.patch    +114 lines, 3 files
```

## What the patch changes

### `Src/StartMenu/StartMenuDLL/StartMenuDLL.cpp` / `.h`

Two new functions:

```cpp
HWND FindRetroBarTaskbar( HMONITOR monitor );
HWND FindRetroBarTaskbarUnderCursor( void );
```

They enumerate top-level windows of class `HwndWrapper[RetroBar...]` with the
window title `RetroBar Taskbar`, take each window's rectangle, and match it to
the requested monitor with `MonitorFromRect(..., MONITOR_DEFAULTTONEAREST)`.

### `Src/StartMenu/StartMenuDLL/MenuContainer.cpp`

1. At the start of `ToggleStartMenu` / `ShowMenu`, `initialMonitor` is taken from
   the native taskbar. The patch overrides it with the monitor of the RetroBar
   bar under the cursor, so the menu window is created on the right screen
   instead of being moved there a frame later.

2. In the positioning block, when a RetroBar bar is found on `s_MenuMonitor`:

   - `taskbarRect` becomes the RetroBar window rectangle;
   - the edge (`ABE_BOTTOM` / `ABE_TOP` / `ABE_LEFT` / `ABE_RIGHT`) is derived
     from where the bar sits inside the monitor;
   - `s_MenuLimits` becomes the monitor minus the bar;
   - `s_StartRect` becomes a bar-height square at the bar's start-button end;
   - `s_TaskBar` and `s_StartButton` are cleared, because those native windows
     are hidden and their rectangles are meaningless.

## Verification

Open-Shell writes its decisions to `%LOCALAPPDATA%\OpenShell\StartMenuLog.txt`
when `LogCategories` is set (bitmask, `0xFFF` = everything) under
`HKCU\Software\OpenShell\StartMenu\Settings`.

Before the patch (monitor 3, 1440x900 at -1440,175):

```
Taskbar Rect: 1918, 1060, 3842, 1082
```

Note `3842 > 3840`: the hidden native taskbar of the third monitor is two pixels
wider than the screen and 40 px tall while the visible bar is 28 px.

After:

```
RetroBar taskbar: 1920, 1052, 3840, 1080
Main Rect:        1920, 0, 3840, 1052
Start Rect:       1920, 1052, 1948, 1080
```

## Building

Do not want to build? Every release carries a prebuilt x64 `StartMenuDLL.dll`
with an installer - the sources of that package are in
[`release/`](release/). Building yourself is only needed to track upstream or
change the patch.

```powershell
git clone https://github.com/Open-Shell/Open-Shell-Menu.git
cd Open-Shell-Menu
git checkout 729c368
git apply ..\patches\0001-retrobar-multimonitor.patch
```

Prerequisites: Visual Studio 2022 with **C++ ATL and ATLMFC**, Windows SDK 10.

The `packages.config` restore does not work with `msbuild -t:Restore` on this
project; fetch the one NuGet package by hand:

```powershell
Invoke-WebRequest https://www.nuget.org/api/v2/package/nlohmann.json/3.11.2 -OutFile j.nupkg
Expand-Archive j.nupkg -DestinationPath Src\packages\nlohmann.json.3.11.2
```

Build only the menu DLL:

```powershell
msbuild Src\OpenShell.sln /t:StartMenuDLL /p:Configuration=Release /p:Platform=x64 /m
```

Result: `build\bin\Release64\StartMenuDLL.dll`.

## Deploying

1. Install the official Open-Shell 4.4.198 (it registers the shell hook and puts
   `StartMenuHelper64.dll` into `System32`).
2. Back up `C:\Program Files\Open-Shell`.
3. Replace the DLL. Explorer has it mapped, so `copy` fails while the shell
   runs - but a loaded DLL *can* be renamed, so rename the old file aside and
   copy the new one in. No Explorer kill needed.
4. Restart Explorer (or sign out) so the old image unloads, then `Ctrl+Esc`.

The helper script for steps 2-3 is `..\scripts\deploy-openshell-patch.cmd`
(it must run elevated because of Program Files). The release installer in
[`release/`](release/) does the same thing with version and hash checks.

## Why not just change the taskbar rectangle?

Because the menu also uses it for the work area, the start-button anchor and the
"behind the taskbar" z-order. Teaching one function about RetroBar keeps all
three consistent, and stays correct if RetroBar is not running at all - then the
original path is used unchanged.
