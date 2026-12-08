<#
.SYNOPSIS
  One-shot viral path: backup (if needed) + Mac-shell + Adblock.
#>
[CmdletBinding()]
param(
    [switch]$IApproveMacShellDownload,
    [switch]$IApproveAdblock,
    [switch]$SkipAdblock,
    [switch]$SkipBackup
)

Set-Location (Split-Path $PSScriptRoot -Parent)
Set-ExecutionPolicy -Scope Process Bypass -Force

if (-not $IApproveMacShellDownload -or (-not $SkipAdblock -and -not $IApproveAdblock)) {
    throw @"
Full stack needs acknowledgements:

  .\scripts\apply-full.ps1 -IApproveMacShellDownload -IApproveAdblock

Or skip adblock:

  .\scripts\apply-full.ps1 -IApproveMacShellDownload -SkipAdblock
"@
}

if (-not $SkipBackup) {
    Write-Host "=== BACKUP ===" -ForegroundColor Cyan
    & "$PSScriptRoot\backup.ps1"
}

Write-Host "=== MAC-SHELL ===" -ForegroundColor Cyan
& "$PSScriptRoot\apply-mac-shell.ps1" -IApproveMacShellDownload

if (-not $SkipAdblock) {
    Write-Host "=== ADBLOCK (UAC) ===" -ForegroundColor Cyan
    & "$PSScriptRoot\apply-adblock.ps1" -IApproveAdblock
}

Write-Host ""
Write-Host "Full stack finished." -ForegroundColor Green
Write-Host "Restart Edge fully, then open youtube.com" -ForegroundColor Cyan
Write-Host "Undo: .\scripts\restore.ps1" -ForegroundColor Yellow
