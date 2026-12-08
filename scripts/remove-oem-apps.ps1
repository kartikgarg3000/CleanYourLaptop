<#
.SYNOPSIS
  Remove only explicitly approved Appx package names.
  Does not delete Documents/Photos/Downloads. Does not run arbitrary uninstallers.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    # Exact Appx package Name values (e.g. AD2F1837.HPJumpStarts). No wildcards.
    [string[]]$PackageIds = @(),

    # Required acknowledgement so assistants/scripts cannot wipe apps "by accident".
    [switch]$IApproveTheseRemovals
)

. "$PSScriptRoot\lib\common.ps1"

if ($PackageIds.Count -eq 0) {
    throw @"
Pass exact Appx package names you approved after list-oem-bloat.ps1, for example:

  .\scripts\remove-oem-apps.ps1 -IApproveTheseRemovals -PackageIds @(
    'AD2F1837.HPJumpStarts',
    'AD2F1837.HPRegistration'
  )

Preview without removing:

  .\scripts\remove-oem-apps.ps1 -IApproveTheseRemovals -PackageIds @('...') -WhatIf

Win32 desktop programs (McAfee.exe style) are NOT uninstalled by this script.
Remove those via Settings → Apps → Installed apps (safer than running registry UninstallString).
"@
}

if (-not $IApproveTheseRemovals) {
    throw "Refusing to remove apps without -IApproveTheseRemovals. Re-run with that switch after the user approves the exact IDs."
}

# Exact names only — wildcards could match hundreds of packages
foreach ($id in $PackageIds) {
    if ([string]::IsNullOrWhiteSpace($id)) {
        throw "Empty package id is not allowed."
    }
    if ($id -match '[\*\?]' ) {
        throw "Wildcards are not allowed in -PackageIds ('$id'). Pass exact Get-AppxPackage Name values only."
    }
    if ($id -match '[\\/]|[\x00-\x1F]') {
        throw "Invalid package id characters: $id"
    }
}

# Protected / high-impact packages — refuse even if someone lists them
$denyExact = @(
    'Microsoft.WindowsStore',
    'Microsoft.Windows.ShellExperienceHost',
    'Microsoft.WindowsTerminal',
    'Microsoft.DesktopAppInstaller',
    'Microsoft.XboxIdentityProvider',
    'Microsoft.XboxSpeechToTextOverlay',
    'Microsoft.ECApp',
    'Microsoft.Win32WebViewHost',
    'Microsoft.MicrosoftEdge',
    'Microsoft.MicrosoftEdge.Stable',
    'Microsoft.OneDrive',
    'Microsoft.OneDriveSync',
    'Microsoft.Paint',
    'Microsoft.WindowsCalculator',
    'Microsoft.Windows.Photos',
    'Microsoft.ScreenSketch',
    'Microsoft.WindowsNotepad',
    'Microsoft.WindowsStore',
    'MicrosoftCorporationII.WindowsSubsystemForLinux',
    'Microsoft.Services.Store.Engagement',
    'Microsoft.StorePurchaseApp',
    'Microsoft.AccountsControl',
    'Microsoft.LockApp',
    'Microsoft.UI.Xaml.2.8',
    'Microsoft.VCLibs.140.00',
    'Microsoft.NET.Native.Framework.2.2',
    'Microsoft.NET.Native.Runtime.2.2',
    'windows.immersivecontrolpanel',
    'Microsoft.Windows.StartMenuExperienceHost',
    'Microsoft.Windows.Search',
    'Microsoft.SecHealthUI',
    'Microsoft.Windows.CloudExperienceHost',
    'Microsoft.AAD.BrokerPlugin',
    'Microsoft.BioEnrollment',
    'Microsoft.CredDialogHost',
    'Microsoft.Windows.AssignmentManagerWebHost'
)

$denyPrefix = @(
    'Microsoft.Windows.',
    'Microsoft.UI.Xaml',
    'Microsoft.VCLibs',
    'Microsoft.NET.Native',
    'Microsoft.Advertising',
    'Microsoft.Services.Store',
    'Microsoft.XboxGameCallableUI',
    'Microsoft.XboxSpeech',
    'Windows.',
    'Microsoft.Web'
)

foreach ($id in $PackageIds) {
    foreach ($d in $denyExact) {
        if ($id -eq $d) { throw "Refusing protected package: $id" }
    }
    foreach ($p in $denyPrefix) {
        # Allow known-safe Microsoft promo hubs explicitly listed by OEM microsoft.json if needed —
        # but never anything under Windows.* shell prefixes above except curated allow below.
        if ($id.StartsWith($p, [System.StringComparison]::OrdinalIgnoreCase)) {
            $allowMicrosoftPromo = @(
                'Microsoft.Getstarted',
                'Microsoft.MicrosoftOfficeHub',
                'Microsoft.XboxApp',
                'Microsoft.GamingApp',
                'Microsoft.YourPhone',
                'MicrosoftWindows.Client.WebExperience',
                'Microsoft.WidgetsPlatformRuntime',
                'Microsoft.BingNews',
                'Microsoft.BingWeather',
                'Microsoft.MicrosoftSolitaireCollection',
                'Microsoft.WindowsFeedbackHub',
                'Microsoft.GetHelp',
                'Microsoft.Todos',
                'Microsoft.ZuneMusic',
                'Microsoft.ZuneVideo',
                'Microsoft.SkypeApp',
                'Microsoft.Microsoft3DViewer',
                'Microsoft.MixedReality.Portal',
                'Microsoft.People',
                'Microsoft.windowscommunicationsapps',
                'Microsoft.BingSearch',
                'Microsoft.549981C3F5F10',
                'Microsoft.SurfaceHub'
            )
            if ($allowMicrosoftPromo -notcontains $id) {
                throw "Refusing protected/system-like package prefix for: $id"
            }
        }
    }
}

$backupDir = Get-LatestBackupDir
if (-not $backupDir) {
    Write-Warning "No CleanYourLaptop backup found. Removals will still not touch documents, but run .\scripts\backup.ps1 first for settings undo on profiles."
}

Write-Step "Appx removals requested: $($PackageIds -join ', ')"
$removed = @()
$failed = @()

foreach ($id in $PackageIds) {
    # Exact Name match only (Get-AppxPackage -Name is exact for the Name property)
    $pkgs = @(Get-AppxPackage -Name $id -ErrorAction SilentlyContinue)
    if ($pkgs.Count -eq 0) {
        Write-Warning "No Appx package with exact Name '$id' for this user."
        continue
    }
    foreach ($pkg in $pkgs) {
        if ($pkg.Name -ne $id) {
            Write-Warning "Skipping unexpected match $($pkg.Name)"
            continue
        }
        if ($pkg.IsFramework -or $pkg.SignatureKind -eq 'System') {
            Write-Warning "Skipping framework/system package $($pkg.Name)"
            continue
        }
        if ($PSCmdlet.ShouldProcess($pkg.PackageFullName, 'Remove-AppxPackage')) {
            try {
                Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
                Write-Host "Removed Appx: $($pkg.Name) ($($pkg.PackageFullName))" -ForegroundColor Green
                $removed += $pkg.Name
            } catch {
                Write-Warning "Failed to remove $($pkg.Name): $($_.Exception.Message)"
                $failed += $pkg.Name
            }
        }
    }
}

if ($backupDir) {
    $logPath = Join-Path $backupDir 'oem-removals.json'
    $entry = [ordered]@{
        utc      = (Get-Date).ToUniversalTime().ToString('o')
        removed  = $removed
        failed   = $failed
        requested = $PackageIds
    }
    $entry | ConvertTo-Json -Depth 5 | Set-Content -Path $logPath -Encoding UTF8
    Write-Step "Logged removals to $logPath"
}

Write-Host ""
Write-Host "Done. Documents/Photos/Downloads were not targeted." -ForegroundColor Green
Write-Host "Win32 trialware (if any) must be removed manually: Settings → Apps." -ForegroundColor Yellow
if ($failed.Count -gt 0) {
    Write-Warning "Some removals failed: $($failed -join ', ')"
}
