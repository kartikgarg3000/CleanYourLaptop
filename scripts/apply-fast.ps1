<#
.SYNOPSIS
  Fast profile: Clean + light snappiness tweaks. Requires a prior backup.
#>
[CmdletBinding()]
param(
    [switch]$KeepWidgets,
    [switch]$DisableCopilot,
    [switch]$SkipAdminCheck
)

. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\apply-core.ps1"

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
Save-ChangeLog -BackupDir $backupDir -Manifest $manifest -Log $log -ProfileName 'fast'

Write-UserNote -BackupDir $backupDir -Text @"
CleanYourLaptop — profile: Fast
Backup: $backupDir

Includes Clean + menu delay / animation snappiness.
Review Task Manager → Startup apps manually.

Restore:
  .\scripts\restore.ps1 -BackupDir "$backupDir"
"@

Write-Host ""
Write-Host "Fast profile applied." -ForegroundColor Green
Write-Host "Restore anytime: .\scripts\restore.ps1"
