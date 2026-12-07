# Windhawk mods used by this setup

Install Windhawk 1.7+ from https://windhawk.net, then add these mods from the mod catalogue.

| mod id | version | purpose |
| --- | --- | --- |
| `classic-maximized-windows-fix` | 2.2 | stops maximized windows from spilling over to the next monitor |
| `classic-taskbar-context-menu-lite` | 1.0.0 | classic context menu for the taskbar |
| `classic-theme-enable` | 1.2.9 | the actual classic theme (closes the session ThemeSection for winlogon) |
| `classic-theme-explorer-lite` | 1.3 | Explorer fixes under classic theme |
| `classic-theme-transparency-fix` | 1.5 | removes modern transparency artefacts |
| `classic-theme-uifile-fix` | 1.2.1 | fixes uifile-based dialogs |
| `classic-uwp-fix` | 0.3 | lets UWP windows draw under classic theme |
| `disable-immersive-context-menus` | 1.0.0 | kills the XAML context menu (the empty white column bug) |
| `invisible-borders` | 1.0.0 | removes the DWM border band around modern windows |
| `win7-command-bar` | 1.0.0 | restores the Windows 7 style command bar in Explorer |

## Required Windhawk settings

```
HKLM\SOFTWARE\Windhawk\Engine\Settings\InjectIntoCriticalProcesses = 1  (DWORD)
```

`classic-theme-enable` hooks `winlogon.exe`. Without injection into critical processes the theme is not applied at logon and the start menu / taskbar render broken.

**Do not install** `classic-theme-metrics-fix`: it targets Windows 11 24H2+ only.
