<#
.SYNOPSIS
  Clean profile: reduce Windows suggestion ads / tips. Requires a prior backup.
#>
[CmdletBinding()]
param(
    [switch]$KeepWidgets,
    [switch]$DisableCopilot,
    [switch]$SkipAdminCheck
)

. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\apply-core.ps1"

if (-not $SkipAdminCheck) {
    if (-not (Test-IsAdmin)) {
        Write-Warning "Not running as Administrator. HKCU tweaks will apply; HKLM policies will be skipped."
    }
}

$backupDir = Require-FreshBackup
$state = Get-ChangeLogFromManifest -BackupDir $backupDir
$log = $state.Log
$manifest = $state.Manifest

$disableWidgets = -not $KeepWidgets
Apply-CleanTweaks -ChangeLog $log -DisableWidgets:$disableWidgets -DisableCopilotEntry:$DisableCopilot
Save-ChangeLog -BackupDir $backupDir -Manifest $manifest -Log $log -ProfileName 'clean'

Write-UserNote -BackupDir $backupDir -Text @"
CleanYourLaptop — profile: Clean
Backup: $backupDir
Widgets disabled: $disableWidgets
Copilot entry disabled: $([bool]$DisableCopilot)

Restore:
  .\scripts\restore.ps1 -BackupDir "$backupDir"

Limits: shell suggestion ads only — not YouTube/web/game ads. See docs\LIMITS.md
Sign out or reboot if Start/Lock screen still shows tips.
"@

Write-Host ""
Write-Host "Clean profile applied." -ForegroundColor Green
Write-Host "Restore anytime: .\scripts\restore.ps1"
