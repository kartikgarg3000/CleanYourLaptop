<#
.SYNOPSIS
  Full Mac-shell profile: Clean/Fast/Mac-ish polish + download/install MacDock + hide taskbar.
  Requires -IApproveMacShellDownload (downloads only from GitHub Releases for gadgetcue/MacDock).
#>
[CmdletBinding()]
param(
    [switch]$IApproveMacShellDownload,
    [switch]$KeepWidgets,
    [switch]$DisableCopilot,
    [switch]$SkipAdminCheck,
    [switch]$NoAutostart,
    [switch]$SkipIfMacDockPresent
)

. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\apply-core.ps1"
. "$PSScriptRoot\lib\taskbar.ps1"
. "$PSScriptRoot\lib\mac-shell.ps1"
. "$PSScriptRoot\lib\wallpaper.ps1"
. "$PSScriptRoot\lib\desktop.ps1"

if (-not $IApproveMacShellDownload) {
    throw @"
Mac-shell downloads MacDock-Setup.exe from GitHub (gadgetcue/MacDock).

Re-run with acknowledgement:

  .\scripts\backup.ps1
  .\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload

This does NOT download Apple fonts, icons, or wallpapers.
"@
}

if (-not $SkipAdminCheck -and -not (Test-IsAdmin)) {
    Write-Warning "Not Administrator: HKCU polish + MacDock still work; HKLM policies skipped."
}

$backupDir = Require-FreshBackup
$state = Get-ChangeLogFromManifest -BackupDir $backupDir
$log = $state.Log
$manifest = $state.Manifest

Write-Step "Applying polish (Clean + Fast + Mac-ish)..."
$disableWidgets = -not $KeepWidgets
Apply-CleanTweaks -ChangeLog $log -DisableWidgets:$disableWidgets -DisableCopilotEntry:$DisableCopilot
Apply-FastTweaks -ChangeLog $log
Apply-MacIshTweaks -ChangeLog $log

$wpState = Apply-CylMacStyleWallpaper
if ($wpState) {
    Save-WallpaperState -BackupDir $backupDir -State $wpState
}

$deskState = Hide-DesktopAppIcons
Save-DesktopState -BackupDir $backupDir -State $deskState

Save-ChangeLog -BackupDir $backupDir -Manifest $manifest -Log $log -ProfileName 'mac-shell'

$downloadDir = Join-Path $backupDir 'macdock-download'
$install = Install-MacDockShell -DownloadDir $downloadDir -SkipIfPresent:$SkipIfMacDockPresent

Write-Step "Configuring Windows taskbar for MacDock..."
$taskbarState = Hide-WindowsTaskbarForMacShell

Start-MacDockShell -ExePath $install.exePath

$autostart = -not $NoAutostart
if ($autostart) {
    # Critical: MacDock /S leaves start-at-login OFF. Also MacDock may clear its own "MacDock"
    # Run key when it starts with login-start disabled — so enable AFTER start, using our .cmd launcher.
    Start-Sleep -Seconds 2
    Enable-MacDockAutostart -ExePath $install.exePath -BackupDir $backupDir
} else {
    Disable-MacDockAutostart
    Write-Warning "Autostart disabled (-NoAutostart). Mac look will NOT survive reboot."
}

$shellState = [ordered]@{
    installedByUs = $true
    exePath         = $install.exePath
    installDir      = $(if ($install.installDir) { $install.installDir } else { Get-MacDockInstallDir })
    tag             = $install.tag
    sha256          = $install.sha256
    setupPath       = $install.setupPath
    downloaded      = [bool]$install.downloaded
    autostart       = $autostart
    taskbar         = $taskbarState
    appliedUtc      = (Get-Date).ToUniversalTime().ToString('o')
    engine          = 'gadgetcue/MacDock'
    persistsUntilRestore = $autostart
}
Save-MacShellState -BackupDir $backupDir -State $shellState

Write-UserNote -BackupDir $backupDir -Text @"
CleanYourLaptop -- profile: Mac-shell
Backup: $backupDir
Engine: gadgetcue/MacDock $($install.tag)
Exe: $($install.exePath)

You should see:
  • Top menu bar (MacDock)
  • Bottom magnification dock
  • Windows taskbar auto-hidden
  • Dark theme polish

Persists across reboot / shutdown (start at sign-in ON).
It does NOT undo itself. Only restore undoes it:

  .\scripts\restore.ps1

Not real macOS. No Apple fonts/icons shipped by this repo.
"@

Write-Host ""
Write-Host "Mac-shell applied. Look for the MacDock menu bar + dock." -ForegroundColor Green
Write-Host "This survives reboot until you restore. Undo: .\scripts\restore.ps1" -ForegroundColor Cyan
Write-Host "If the dock is missing now, open: $($install.exePath)" -ForegroundColor Yellow
