# Guides

Read in order. Each one is self-contained, and every claim in them was verified
on the machine described in [01](01-prerequisites.md).

If you just want the result, run `Setup.ps1` from the repository root - it walks
through these guides for you. Read them when something fails or when you want to
know why a step exists.

| # | guide | what it covers |
| --- | --- | --- |
| 00 | [Paths](00-adapting-paths.md) | nothing to edit: the scripts find the repo themselves |
| 01 | [Prerequisites and backup](01-prerequisites.md) | restore point, registry export, expectations |
| 02 | [The classic theme](02-classic-theme.md) | how ThemeSection works, Windhawk mods, what breaks |
| 03 | [Taskbar](03-taskbar.md) | RetroBar, settings, tray behaviours, tray icon overrides |
| 04 | [Start menu](04-start-menu.md) | the Open-Shell multi-monitor bug and the fix |
| 05 | [Colours](05-colors.md) | palette derived from the wallpaper, applied live |
| 06 | [Icons](06-icons.md) | PNG-in-ICO trap, system drive, icon cache |
| 07 | [Sounds](07-sounds.md) | Win9x event scheme |
| 08 | [Frames](08-frames.md) | why 1 px is impossible and what to do instead |
| 09 | [Troubleshooting](09-troubleshooting.md) | every failure that actually happened |
| 10 | [Rollback](10-rollback.md) | three levels of undo |

`00-STATE-internal.md` is the original working state file from the machine this
was built on: it contains the exact versions, paths and log excerpts. Useful
when something behaves differently and you need to compare.
