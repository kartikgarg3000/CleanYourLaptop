# Core tweaks shared by Clean / Fast / Mac-ish profiles.
# Dot-source after common.ps1

function Get-ActiveBackupDir {
    $pointer = Join-Path (Get-BackupsRoot) 'LATEST.txt'
    if (Test-Path $pointer) {
        $dir = (Get-Content -Raw $pointer).Trim()
        if (Test-Path $dir) { return $dir }
    }
    return (Get-LatestBackupDir)
}

function Require-FreshBackup {
    $dir = Get-ActiveBackupDir
    if (-not $dir) {
        throw "No backup found. Run .\scripts\backup.ps1 before applying a profile."
    }
    return $dir
}

function Get-ChangeLogFromManifest {
    param([string]$BackupDir)
    $manifest = Read-Manifest -BackupDir $BackupDir
    $log = @{}
    if ($manifest.changes) {
        foreach ($p in $manifest.changes.PSObject.Properties) {
            $log[$p.Name] = @{
                path    = $p.Value.path
                name    = $p.Value.name
                before  = $p.Value.before
                after   = $p.Value.after
                type    = $p.Value.type
                existed = $p.Value.existed
            }
        }
    }
    return @{ Manifest = $manifest; Log = $log }
}

function Save-ChangeLog {
    param(
        [string]$BackupDir,
        $Manifest,
        [hashtable]$Log,
        [string]$ProfileName
    )
    # Rebuild as ordered hashtable — ConvertFrom-Json PSCustomObjects reject new properties
    $out = [ordered]@{}
    if ($Manifest -is [System.Collections.IDictionary]) {
        foreach ($k in $Manifest.Keys) { $out[$k] = $Manifest[$k] }
    } else {
        foreach ($p in $Manifest.PSObject.Properties) { $out[$p.Name] = $p.Value }
    }
    $out['changes'] = $Log
    $out['profileApplied'] = $ProfileName
    $out['appliedUtc'] = (Get-Date).ToUniversalTime().ToString('o')
    Write-Manifest -BackupDir $BackupDir -Manifest $out
}

function Apply-CleanTweaks {
    param(
        [hashtable]$ChangeLog,
        [switch]$DisableWidgets,
        [switch]$DisableCopilotEntry
    )

    Write-Step "Applying Clean (ads / suggestions / tips)..."

    # Content Delivery / suggestions (per-user)
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    $cdmFlags = @(
        'SubscribedContent-338393Enabled',  # tips
        'SubscribedContent-353694Enabled',
        'SubscribedContent-353696Enabled',
        'SubscribedContent-338387Enabled',
        'SubscribedContent-338388Enabled',  # Start suggestions
        'SubscribedContent-338389Enabled',
        'SubscribedContent-310093Enabled',
        'SystemPaneSuggestionsEnabled',
        'SoftLandingEnabled',
        'RotatingLockScreenOverlayEnabled',
        'SilentInstalledAppsEnabled',
        'PreInstalledAppsEnabled',
        'OemPreInstalledAppsEnabled',
        'ContentDeliveryAllowed'
    )
    foreach ($name in $cdmFlags) {
        Set-RegistryDword -Path $cdm -Name $name -Value 0 -ChangeLog $ChangeLog
    }

    # Start: show fewer recommendations (Win11)
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
        -Name 'Start_IrisRecommendations' -Value 0 -ChangeLog $ChangeLog
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
        -Name 'Start_AccountNotifications' -Value 0 -ChangeLog $ChangeLog

    # Search highlights / tips
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' `
        -Name 'IsDynamicSearchBoxEnabled' -Value 0 -ChangeLog $ChangeLog
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' `
        -Name 'BingSearchEnabled' -Value 0 -ChangeLog $ChangeLog

    # Tailored experiences
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' `
        -Name 'TailoredExperiencesWithDiagnosticDataEnabled' -Value 0 -ChangeLog $ChangeLog

    # Occasionally show suggestions in Start (legacy)
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' `
        -Name 'ScoobeSystemSettingEnabled' -Value 0 -ChangeLog $ChangeLog

    if ($DisableWidgets) {
        Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
            -Name 'TaskbarDa' -Value 0 -ChangeLog $ChangeLog
        Set-RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' `
            -Name 'AllowNewsAndInterests' -Value 0 -ChangeLog $ChangeLog
    }

    if ($DisableCopilotEntry) {
        Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
            -Name 'ShowCopilotButton' -Value 0 -ChangeLog $ChangeLog
        Set-RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' `
            -Name 'TurnOffWindowsCopilot' -Value 1 -ChangeLog $ChangeLog
    }

    # Machine policy: cloud-optimized content / consumer experiences (needs admin)
    if (Test-IsAdmin) {
        Set-RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' `
            -Name 'DisableWindowsConsumerFeatures' -Value 1 -ChangeLog $ChangeLog
        Set-RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' `
            -Name 'DisableSoftLanding' -Value 1 -ChangeLog $ChangeLog
        Set-RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' `
            -Name 'DisableCloudOptimizedContent' -Value 1 -ChangeLog $ChangeLog
        Set-RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' `
            -Name 'AllowTelemetry' -Value 1 -ChangeLog $ChangeLog  # Security/Basic-ish; not 0 on all SKUs
        Set-RegistryDword -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' `
            -Name 'AllowTelemetry' -Value 1 -ChangeLog $ChangeLog
    } else {
        Write-Warning "Not elevated: skipped HKLM policy keys. Re-run as Administrator for full Clean."
    }
}

function Apply-FastTweaks {
    param([hashtable]$ChangeLog)

    Write-Step "Applying Fast (snappiness)..."

    # Visual effects: let Windows decide vs custom — set to "best performance" feel for animations
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' `
        -Name 'VisualFXSetting' -Value 2 -ChangeLog $ChangeLog  # 2 = custom commonly used; 3 = best performance on some builds

    # MinAnimate is a REG_SZ on real systems ("0"/"1"), not a DWORD
    try {
        Ensure-RegistryPath -Path 'HKCU:\Control Panel\Desktop\WindowMetrics'
        $beforeAnim = Get-RegistryValueSafe -Path 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name 'MinAnimate'
        New-ItemProperty -Path 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name 'MinAnimate' -PropertyType String -Value '0' -Force -ErrorAction Stop | Out-Null
        $ChangeLog['HKCU:\Control Panel\Desktop\WindowMetrics::MinAnimate'] = @{
            path = 'HKCU:\Control Panel\Desktop\WindowMetrics'; name = 'MinAnimate'; before = $beforeAnim
            after = '0'; type = 'String'; existed = ($null -ne $beforeAnim)
        }
    } catch {
        Write-Warning "Skipped MinAnimate — $($_.Exception.Message)"
    }

    # Faster menus (REG_SZ)
    try {
        Ensure-RegistryPath -Path 'HKCU:\Control Panel\Desktop'
        $before = Get-RegistryValueSafe -Path 'HKCU:\Control Panel\Desktop' -Name 'MenuShowDelay'
        New-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name 'MenuShowDelay' -PropertyType String -Value '100' -Force -ErrorAction Stop | Out-Null
        $ChangeLog['HKCU:\Control Panel\Desktop::MenuShowDelay'] = @{
            path = 'HKCU:\Control Panel\Desktop'; name = 'MenuShowDelay'; before = $before
            after = '100'; type = 'String'; existed = ($null -ne $before)
        }
    } catch {
        Write-Warning "Skipped MenuShowDelay — $($_.Exception.Message)"
    }

    # Storage Sense off by default change? Skip — preference-heavy.

    Write-Step "Listing startup Run keys (not removing automatically):"
    foreach ($runPath in @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
            'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
        )) {
        if (Test-Path $runPath) {
            Get-ItemProperty $runPath | Out-String | Write-Host
        }
    }
    Write-Host "Review Task Manager → Startup apps to disable what you do not need." -ForegroundColor Yellow
}

function Apply-MacIshTweaks {
    param([hashtable]$ChangeLog)

    Write-Step "Applying Mac-ish (light polish only)..."

    # Dark mode
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' `
        -Name 'AppsUseLightTheme' -Value 0 -ChangeLog $ChangeLog
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' `
        -Name 'SystemUsesLightTheme' -Value 0 -ChangeLog $ChangeLog

    # Taskbar alignment center feels closer to a dock for some users (Win11)
    Set-RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
        -Name 'TaskbarAl' -Value 1 -ChangeLog $ChangeLog

    # Show desktop icons sparingly — leave icons alone; only hint
    Write-Host @"

Mac-ish sets dark mode, centered taskbar, and an original mac-style wallpaper
  (not Apple's copyrighted MacBook wallpaper).
  For a TV-like Mac UI (menu bar + magnification dock), run:
    .\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload

"@ -ForegroundColor Yellow
}
