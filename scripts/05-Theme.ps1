<#
  05-Theme.ps1  —  Classic Theme ON / OFF / STATUS
  ------------------------------------------------
  Mechanism (the same one Simple Classic Theme uses):
    The object manager section \Sessions\<sid>\Windows\ThemeSection holds the
    session's visual-style mapping. The logon session normally has CC|LC|RC
    (query + map + read control). Drop that ACE to RC only and every process
    started afterwards cannot attach to the section; uxtheme has nothing to
    apply and Windows renders the classic (Win95/98/2000) look.

  Why this is safe:
    * Nothing is patched on disk - no files replaced, uxtheme.dll untouched.
    * The kernel recreates the DACL at logon/reboot, so a reboot alone always
      returns the machine to the normal themed state.
    * The pre-change DACL is saved verbatim and restored exactly as a string.

  The original DACL of this machine (before any change):
    D:(A;;CCLCRC;;;S-1-5-5-0-1089490)(A;;CCLCRC;;;S-1-5-5-0-1089490)
      (A;;CCDCLCSWRPSDRCWDWO;;;SY)(A;;CCLCRC;;;S-1-5-90-0)(A;;CCLCRC;;;AC)
      (A;;CCLCRC;;;S-1-15-3-1024-1502825166-...)

  Usage:
    pwsh 05-Theme.ps1 -Mode Status
    pwsh 05-Theme.ps1 -Mode On
    pwsh 05-Theme.ps1 -Mode Off
#>

[CmdletBinding()]
param(
    [ValidateSet('On', 'Off', 'Status')]
    [string]$Mode = 'Status',
    [switch]$NoRestartExplorer,
    [switch]$AlreadyElevated
)

$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot
$StateDir = Join-Path $Root 'state'
$LogFile  = Join-Path $Root 'logs\theme.log'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null

New-Item -ItemType Directory -Path $StateDir -Force | Out-Null

function Say {
    param([string]$Message, [string]$Color = 'Gray')
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message
    Add-Content -Path $LogFile -Value $line
    Write-Host $line -ForegroundColor $Color
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if ($Mode -ne 'Status' -and -not $isAdmin) {
    if ($AlreadyElevated) { throw 'Elevation failed.' }
    Write-Host 'Elevating for theme change...' -ForegroundColor Yellow
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Mode', $Mode)
    if ($NoRestartExplorer) { $argList += '-NoRestartExplorer' }
    $argList += '-AlreadyElevated'
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs -ArgumentList $argList -Wait
    exit
}

Import-Module NtObjectManager -ErrorAction Stop

$sessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
$target    = "\Sessions\$sessionId\Windows\ThemeSection"
$sddlFile  = Join-Path $StateDir 'themesection-original.sddl'
$logonAcePattern = '\((A;;)([^;]*)(;;;S-1-5-5-[0-9-]+)\)'

function Get-CurrentSddl {
    (Get-NtSecurityDescriptor -Path $target -Type Section -SecurityInformation Dacl -ErrorAction Stop).ToSddl()
}

function ConvertTo-ClassicSddl {
    param([string]$Sddl)
    [regex]::Replace($Sddl, $logonAcePattern, { param($m) "($($m.Groups[1].Value)RC$($m.Groups[3].Value))" })
}

function Test-IsClassicSddl {
    param([string]$Sddl)
    $total = ([regex]::Matches($Sddl, $logonAcePattern)).Count
    $rc    = ([regex]::Matches($Sddl, '\(A;;RC;;;S-1-5-5-[0-9-]+\)')).Count
    return ($total -gt 0 -and $rc -eq $total)
}

function Get-LogonAces {
    param([string]$Sddl)
    [regex]::Matches($Sddl, $logonAcePattern) | ForEach-Object { $_.Value }
}

function Restart-Explorer {
    Say 'Restarting Explorer...'
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 3
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) {
        Start-Process explorer.exe
        Start-Sleep -Seconds 3
    }
    $p = Get-Process explorer -ErrorAction SilentlyContinue
    if ($p) { Say "Explorer running (PID $($p.Id))" 'Green' } else { Say 'Explorer did NOT come back' 'Red' }
}

Say "=== MODE: $Mode ===" 'Cyan'
Say "Target : $target"

$current = $null
try { $current = Get-CurrentSddl } catch { Say "Cannot read ThemeSection: $($_.Exception.Message)" 'Red'; exit 1 }
Say "Current: $current"

switch ($Mode) {

    'Status' {
        if (Test-IsClassicSddl $current) { Say 'STATE: CLASSIC' 'Yellow' } else { Say 'STATE: NORMAL THEME' 'Green' }
        Get-LogonAces $current | ForEach-Object { "   logon ACE: $_" }
    }

    'On' {
        if (-not (Test-Path $sddlFile)) {
            $current | Out-File $sddlFile -Encoding ascii
            Say "Original DACL saved -> $sddlFile" 'Green'
        } else {
            Say 'Original DACL already saved (kept as-is)' 'DarkGray'
        }

        if (Test-IsClassicSddl $current) {
            Say 'Already classic - nothing to change' 'Yellow'
        } else {
            $newSddl = ConvertTo-ClassicSddl $current
            if ($newSddl -eq $current) { Say 'Rewrite produced no change - aborting' 'Red'; exit 1 }
            Say "New    : $newSddl"
            Set-NtSecurityDescriptor -Path $target -SecurityDescriptor $newSddl -SecurityInformation Dacl -ErrorAction Stop
        }

        $after = Get-CurrentSddl
        Say "After  : $after"
        if (Test-IsClassicSddl $after) { Say 'DACL confirms CLASSIC' 'Yellow' } else { Say 'DACL does not look classic - investigate' 'Red' }
        'CLASSIC' | Out-File (Join-Path $StateDir 'theme-state.txt') -Encoding ascii

        if (-not $NoRestartExplorer) { Restart-Explorer }
        Say 'Classic theme ENABLED' 'Yellow'
    }

    'Off' {
        if (Test-Path $sddlFile) {
            $original = (Get-Content $sddlFile -Raw).Trim()
            Say "Restoring saved DACL: $original"
            Set-NtSecurityDescriptor -Path $target -SecurityDescriptor $original -SecurityInformation Dacl -ErrorAction Stop
        } else {
            Say 'No saved DACL found - granting default section rights back' 'Yellow'
            $fixed = [regex]::Replace($current, $logonAcePattern, { param($m) "($($m.Groups[1].Value)CCLCRC$($m.Groups[3].Value))" })
            Set-NtSecurityDescriptor -Path $target -SecurityDescriptor $fixed -SecurityInformation Dacl -ErrorAction Stop
        }

        $after = Get-CurrentSddl
        Say "After  : $after"
        if (Test-IsClassicSddl $after) { Say 'Still classic?! investigate' 'Red' } else { Say 'DACL confirms NORMAL' 'Green' }
        'NORMAL' | Out-File (Join-Path $StateDir 'theme-state.txt') -Encoding ascii

        if (-not $NoRestartExplorer) { Restart-Explorer }
        Say 'Classic theme DISABLED' 'Green'
    }
}

Say "=== DONE ($Mode) ===" 'Cyan'
