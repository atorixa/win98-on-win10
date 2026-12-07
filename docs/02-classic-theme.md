# 02 - The classic theme

This is not a theme file. Windows 98 looked the way it did because Windows drew
its own controls; the closest thing Windows 10 still has is the *classic theme*,
which it keeps for compatibility and refuses to expose. Enabling it means
preventing `uxtheme` from loading a visual style at all.

## How it actually works

Each logon session owns a kernel object called a `Section`:

```
\Sessions\<session id>\Windows\ThemeSection
```

`winlogon.exe` creates it and grants the session's logon SID
(`S-1-5-5-...`) access. Any process that wants a visual style has to open that
section. If it cannot, `uxtheme` falls back to the classic look - the same code
path Windows 2000 used.

There are two ways to use this:

1. **The old way, hand-rolled**: edit the DACL so the logon SID only keeps
   `ReadControl`, then restart Explorer. `scripts\05-Theme.ps1` does exactly
   that, using NtObjectManager. It is educational and it works, but the DACL is
   rebuilt on every logon, and some builds re-create it mid-session. **Do not
   run it while the Windhawk mod is enabled** - two mechanisms fighting over the
   same section produce a broken half-theme; turn the mod off first.
2. **The way this project uses**: the Windhawk mod `classic-theme-enable`
   hooks `winlogon.exe` and blocks the section creation itself. No ACL games,
   survives reboots, and it is one toggle to undo.

Use option 2. Option 1 stays in the repository because it is useful when
Windhawk is not an option.

## Steps

1. Install Windhawk 1.7 or newer:
   <https://windhawk.net/> - silent install works:
   ```powershell
   .\windhawk_setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
   ```
   Check that the service exists and runs (`Get-Service Windhawk`). A broken
   install shows up as a `C:\Program Files\Windhawk\Engine` folder with no
   `windhawk.exe` and no service.

2. Allow injection into critical processes. Without this the mod cannot touch
   `winlogon.exe` and the theme will not be applied at logon:
   ```
   HKLM\SOFTWARE\Windhawk\Engine\Settings\InjectIntoCriticalProcesses = 1 (DWORD)
   ```
   `scripts\09-WindhawkSystemInjection.ps1` writes it.

3. Install these mods from the Windhawk catalogue (GUI, one click each):

   | mod | why |
   | --- | --- |
   | `classic-theme-enable` | the theme itself - **set its Include list to `winlogon.exe`** |
   | `classic-theme-explorer-lite` | Explorer fixes |
   | `classic-theme-transparency-fix` | removes transparency artefacts |
   | `classic-theme-uifile-fix` | dialogs that use uifiles |
   | `classic-uwp-fix` | lets UWP windows draw |
   | `disable-immersive-context-menus` | **kills the XAML context menu** |
   | `classic-taskbar-context-menu-lite` | classic taskbar menu |
   | `win7-command-bar` | the command bar in Explorer |
   | `invisible-borders` | no 8 px band around Chromium windows |
   | `classic-maximized-windows-fix` | maximized windows stop spilling over |

   The `winlogon.exe` entry is not optional: without it the mod never sees the
   process that creates the theme section, and nothing happens at logon.
   `Setup.ps1` adds it for you; by hand it is *Settings* on the mod → *Include*.

   Do **not** install `classic-theme-metrics-fix`: it is for Windows 11 24H2+.

4. Sign out and back in. The theme is applied when the session starts.

## The context menu bug, and why it is mods

Without `disable-immersive-context-menus`, right-clicking gives you a white
column with two arrows - the Windows 10 XAML context menu, drawn by a
compositor that no longer has a visual style to draw with.

The usual registry workaround
(`HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32 = ""`)
only works on Windows 11. On 19044 it does nothing. The pre-alpha injector
"ExplorerContextMenuTweaker" works but is not maintainable. The Windhawk mod is
the only clean fix.

## What breaks, and its workaround

| thing | what happens | fix |
| --- | --- | --- |
| Task Manager | crashes on start | `scripts\07-TaskManager.ps1` -> Process Explorer |
| Alt+Tab | XAML switcher never appears | `scripts\10-Win98Tweaks.ps1` sets `AltTabSettings=1` |
| Start menu | the Windows 10 menu does not open | Open-Shell, see [04](04-start-menu.md) |
| Action Center, notifications | mostly blank | not fixed, avoid |
| UWP apps | some draw without decorations | `classic-uwp-fix` covers most |

![classic theme on a real app](../screenshots/apps.jpg)

*The classic caption, menu bar and scrollbars apply to ordinary Win32 applications - this one is a DAW with its own dark UI.*

Next: [03 - Taskbar](03-taskbar.md)
