<#
.SYNOPSIS
  Mac-ish profile: Fast + light dark/dock-ish polish. No Apple assets installed.
#>
[CmdletBinding()]
param(
    [switch]$KeepWidgets,
    [switch]$DisableCopilot,
    [switch]$SkipAdminCheck
)

. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\apply-core.ps1"
. "$PSScriptRoot\lib\wallpaper.ps1"
. "$PSScriptRoot\lib\desktop.ps1"

if (-not $SkipAdminCheck -and -not (Test-IsAdmin)) {
    Write-Warning "Not running as Administrator. HKCU tweaks will apply; HKLM policies will be skipped."
}

$backupDir = Require-FreshBackup
$state = Get-ChangeLogFromManifest -BackupDir $backupDir
$log = $state.Log
$manifest = $state.Manifest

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

Save-ChangeLog -BackupDir $backupDir -Manifest $manifest -Log $log -ProfileName 'mac-ish'

Write-UserNote -BackupDir $backupDir -Text @"
CleanYourLaptop -- profile: Mac-ish
Backup: $backupDir

Applied: Clean + Fast + dark mode + centered taskbar + original mac-style wallpaper.
Wallpaper is NOT Apple's MacBook default (copyright) -- CleanYourLaptop original art.
Did NOT install Apple icons, fonts, or a dock binary.

Restore:
  .\scripts\restore.ps1 -BackupDir "$backupDir"
"@

Write-Host ""
Write-Host "Mac-ish profile applied (light polish + wallpaper)." -ForegroundColor Green
Write-Host "Restore anytime: .\scripts\restore.ps1"
