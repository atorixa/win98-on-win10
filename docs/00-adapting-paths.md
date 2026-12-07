# 00 - Adapting the paths

**You probably do not need this guide.** `Setup.ps1` in the repository root does
the find-and-replace below automatically on its first run, together with the
Process Explorer path. Read on only if you are installing by hand or debugging a
script that still points somewhere else.

Every script was written on one machine and keeps the original absolute paths
on purpose: it makes them easy to audit. Before using them elsewhere, change
the two variables that matter.

## What to change

Most scripts start with something like:

```powershell
$Root = 'C:\Users\atorixa\Win98Mod'
```

and the icon/sound scripts additionally have:

```powershell
[Parameter(Mandatory = $true)]
[string]$PackRoot = 'C:\Users\atorixa\Win98Mod\staging\win98icons\Win98-Icons-main\icons'
```

A global find-and-replace of `C:\Users\atorixa\Win98Mod` with your own folder
is enough for all of them:

```powershell
Get-ChildItem C:\Win98Theme\scripts\*.ps1 |
  ForEach-Object {
    (Get-Content $_.FullName -Raw) -replace 'C:\\Users\\atorixa\\Win98Mod', 'C:\Win98Theme' |
      Set-Content $_.FullName -Encoding utf8NoBOM
  }
```

Also search for hard-coded user paths that are not the project root:

```powershell
Select-String C:\Win98Theme\scripts\*.ps1 -Pattern 'C:\\Users\\'
```

The remaining hits are:
- `ProcExp` path in `07-TaskManager.ps1` (`%LOCALAPPDATA%\Programs\ProcExp\procexp64.exe`)
- `C:\System\panel1` quick-launch folder in the RetroBar settings
- the wallpaper path, which `17-AutoPalette.ps1` reads from the registry anyway

## Folder layout the scripts expect

```
<Root>\
  backup\
  installers\
  logs\
  scripts\
  state\        (built icons, converted sounds, palette state)
  staging\      (extracted packs)
```

All scripts create `logs\` and `state\` entries on demand, but `staging\` and
`installers\` are yours to fill.
