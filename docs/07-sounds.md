# 07 - Sounds

Windows 98 sounds are 8-bit-ish, mono, and quiet. Modern sound packs are stereo
44.1 kHz, which sounds wrong in a way that is hard to name until you hear the
difference - the classic events were short, narrow and a little harsh.

## Steps

1. Get a Windows 9x sound pack (the events you need: `desktop-login`,
   `desktop-logout`, `dialog-information`, `dialog-warning`, `dialog-error`,
   `dialog-question`, `button-pressed`, `message-attention`, `youve-got-mail`,
   `trash-empty`, `dialog-error-critical`). Packs usually ship `.ogg` or `.oga`.

2. Put the `.oga` files into `staging\sounds\` - `14-Sounds.ps1` reads that
   folder and takes no `-SourcePack` switch. Then:

```powershell
pwsh .\scripts\14-Sounds.ps1
```

The script uses ffmpeg to produce `22050 Hz, mono, pcm_s16le` WAV in
`state\sounds\`, then wires them into the event scheme:

```
HKCU\AppEvents\Schemes\Apps\.Default\<Event>\.Current   = path to .wav
HKCU\AppEvents\Schemes\Apps\Explorer\EmptyRecycleBin\.Current
```

ffmpeg is not bundled. `choco install ffmpeg` or `winget install Gyan.FFmpeg`;
the script looks for `ffmpeg` on `PATH`.

3. Verify without logging out:

```powershell
(New-Object System.Media.SoundPlayer "$PWD\state\sounds\desktop-login.wav").PlaySync()
```

## Which event does what

| event | Windows 98 sound |
| --- | --- |
| SystemStart | the Windows 98 startup theme |
| SystemExit | the shutdown sound |
| SystemAsterisk | "ding" for information dialogs |
| SystemExclamation | warning |
| SystemHand | the hard error sound |
| SystemQuestion | question dialogs |
| AppGPFault | the general protection fault chime |
| MenuCommand / MenuPopup | the two menu clicks |
| Notify | the tray "you have something" |
| MailBeep | "You've got mail" |
| EmptyRecycleBin | trash |

## Undo

```powershell
pwsh .\scripts\14-Sounds.ps1 -Undo
```

It clears the `.Current` values that point into the project folder and lets
Windows fall back to the default scheme.

Next: [08 - Frames and mods](08-frames.md)
