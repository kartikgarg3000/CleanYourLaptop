<#
.SYNOPSIS
  Adblock profile: force-install uBlock Origin (Edge/Firefox) / uBO Lite (Chrome),
  optional AdGuard DNS. Auto-elevates to Administrator (UAC prompt).
#>
[CmdletBinding()]
param(
    [switch]$IApproveAdblock,
    [switch]$SkipDns,
    [switch]$DnsOnly,
    [switch]$SkipAdminCheck,
    [switch]$ElevatedRelaunch
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\apply-core.ps1"
. "$PSScriptRoot\lib\adblock.ps1"

if (-not $IApproveAdblock) {
    throw @"
Adblock changes browser policies and optional system DNS.

Re-run:

  .\scripts\backup.ps1
  .\scripts\apply-adblock.ps1 -IApproveAdblock

Accept the UAC prompt when Windows asks (Admin is required).
Then fully quit and reopen your browser and test youtube.com.
"@
}

# Auto-elevate: policies/DNS cannot work without Admin (this was why adblock "did nothing")
if (-not $SkipAdminCheck -and -not (Test-IsAdmin) -and -not $ElevatedRelaunch) {
    Write-Host "Adblock needs Administrator. Requesting elevation (UAC)..." -ForegroundColor Yellow
    $argList = @(
        '-NoProfile'
        '-ExecutionPolicy', 'Bypass'
        '-File', ("`"{0}`"" -f $MyInvocation.MyCommand.Path)
        '-IApproveAdblock'
        '-ElevatedRelaunch'
    )
    if ($SkipDns) { $argList += '-SkipDns' }
    if ($DnsOnly) { $argList += '-DnsOnly' }

    $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList -Wait -PassThru
    if ($p.ExitCode -ne 0) {
        Write-Warning "Elevated adblock exited with code $($p.ExitCode)."
        Write-AdblockManualFallback
        throw "Adblock elevation failed or was cancelled. Re-run as Admin, or install uBlock manually from the links above."
    }
    Write-Host "Elevated adblock finished. Fully restart Edge/Chrome/Firefox, then open youtube.com." -ForegroundColor Green
    exit 0
}

if (-not (Test-IsAdmin)) {
    Write-AdblockManualFallback
    throw "Still not Administrator after elevation. Open PowerShell as Admin and re-run apply-adblock.ps1 -IApproveAdblock"
}

$backupDir = Require-FreshBackup

$dnsSnapshot = Get-DnsBackupSnapshot
$browser = $null
$dnsApplied = $false

if (-not $DnsOnly) {
    Write-Step "Installing browser adblock policies (uBlock Origin / Lite)..."
    $browser = Install-UblockOriginBrowserPolicies
    if (-not ($browser.edge -or $browser.chrome -or $browser.firefox)) {
        Write-AdblockManualFallback
        throw "No browser policies were written. See manual links above."
    }
}

if (-not $SkipDns) {
    $dnsApplied = Set-AdGuardDns
}

$state = [ordered]@{
    appliedUtc   = (Get-Date).ToUniversalTime().ToString('o')
    dnsApplied   = [bool]$dnsApplied
    dnsSnapshot  = $dnsSnapshot
    skipDns      = [bool]$SkipDns
    dnsOnly      = [bool]$DnsOnly
    browsers     = $browser
    elevated     = $true
}
Save-AdblockState -BackupDir $backupDir -State $state

try {
    $m = Get-ChangeLogFromManifest -BackupDir $backupDir
    Save-ChangeLog -BackupDir $backupDir -Manifest $m.Manifest -Log $m.Log -ProfileName 'adblock'
} catch {
    Write-Warning "Could not update manifest profileApplied: $($_.Exception.Message)"
}

# Verify registry landed
Write-Step "Verifying policies..."
$edgeList = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge\ExtensionInstallForcelist'
$chromeList = 'HKLM:\SOFTWARE\Policies\Google\Chrome\ExtensionInstallForcelist'
if (Test-Path $edgeList) { Get-ItemProperty $edgeList | Out-String | Write-Host } else { Write-Warning "Edge policy key missing" }
if (Test-Path $chromeList) { Get-ItemProperty $chromeList | Out-String | Write-Host } else { Write-Warning "Chrome policy key missing" }

Write-UserNote -BackupDir $backupDir -Text @"
CleanYourLaptop -- profile: Adblock
Backup: $backupDir

Browser policies: Edge=$($browser.edge) ChromeLite=$($browser.chrome) Firefox=$($browser.firefox)
AdGuard DNS applied: $dnsApplied

IMPORTANT: Fully quit Edge/Chrome/Firefox (tray too), reopen, wait ~30s for extension install,
then open https://youtube.com

Restore:
  .\scripts\restore.ps1 -BackupDir "$backupDir"
"@

Write-Host ""
Write-Host "Adblock policies written." -ForegroundColor Green
Write-Host "1) Quit ALL browser windows (check system tray)" -ForegroundColor Cyan
Write-Host "2) Reopen Edge (best for YouTube) or Firefox / Chrome" -ForegroundColor Cyan
Write-Host "3) Open youtube.com and check edge://extensions for uBlock" -ForegroundColor Cyan
Write-Host "Restore: .\scripts\restore.ps1" -ForegroundColor Yellow
exit 0
