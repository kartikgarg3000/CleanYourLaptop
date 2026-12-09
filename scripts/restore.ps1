<#
.SYNOPSIS
  Restore registry keys from a CleanYourLaptop backup.
#>
[CmdletBinding()]
param(
    [string]$BackupDir,
    # Only needed if you intentionally point at a backup copied outside this repo's backups\ folder.
    [switch]$AllowExternalBackup
)

. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\taskbar.ps1"
. "$PSScriptRoot\lib\mac-shell.ps1"
. "$PSScriptRoot\lib\adblock.ps1"
. "$PSScriptRoot\lib\wallpaper.ps1"
. "$PSScriptRoot\lib\desktop.ps1"

if (-not $BackupDir) {
    $pointer = Join-Path (Get-BackupsRoot) 'LATEST.txt'
    if (Test-Path $pointer) {
        $BackupDir = (Get-Content -Raw $pointer).Trim()
    } else {
        $BackupDir = Get-LatestBackupDir
    }
}

if (-not $BackupDir -or -not (Test-Path $BackupDir)) {
    throw "No backup found. Run .\scripts\backup.ps1 first, or pass -BackupDir."
}

$BackupDir = (Resolve-Path $BackupDir).Path
$backupsRoot = (Resolve-Path (Get-BackupsRoot)).Path
if (-not $AllowExternalBackup) {
    if (-not $BackupDir.StartsWith($backupsRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to restore from outside $backupsRoot. Pass -AllowExternalBackup if you really mean it."
    }
}

$isAdmin = Test-IsAdmin
if (-not $isAdmin) {
    Write-Warning "Not Administrator: will restore HKCU settings only. Re-run elevated to restore HKLM policies."
}

Write-Step "Restoring from $BackupDir"

# Undo Mac-shell first (quit dock, remove autostart/install, restore taskbar)
# Always clear persistence (Run keys / Startup lnk / logon task / marker), even if state json is missing.
$macStateObj = Read-MacShellState -BackupDir $BackupDir
if (-not $macStateObj) {
    # Search newer→older backups for mac-shell-state (partial applies sometimes used a different backup id)
    $root = Get-BackupsRoot
    $dirs = Get-ChildItem -Path $root -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending
    foreach ($d in $dirs) {
        $macStateObj = Read-MacShellState -BackupDir $d.FullName
        if ($macStateObj) {
            Write-Step "Using mac-shell-state from backup $($d.Name)"
            break
        }
    }
}
if ($macStateObj) {
    Write-Step "Mac-shell state found — reversing MacDock + taskbar..."
    $macState = Convert-MacShellStateToHashtable -StateObj $macStateObj
    Stop-MacDockShell
    Disable-MacDockAutostart
    if ($macState.installedByUs) {
        Uninstall-MacDockShell -RemoveInstallDir -InstallDir $macState.installDir
    } else {
        Stop-MacDockShell
        Disable-MacDockAutostart
    }
    Restore-WindowsTaskbarFromMacShell -TaskbarState $macState.taskbar
} else {
    Write-Step "No mac-shell-state.json — clearing persistence + stopping MacDock if present..."
    Stop-MacDockShell
    Disable-MacDockAutostart
    if (Find-MacDockExe) {
        Uninstall-MacDockShell -RemoveInstallDir
    }
}

# Undo adblock (browser policies + DNS) if recorded
$adState = Read-AdblockState -BackupDir $BackupDir
if ($adState) {
    Write-Step "Adblock state found -- reversing browser policies / DNS..."
    Undo-UblockOriginBrowserPolicies -BrowserState $adState.browsers
    if ($adState.dnsApplied) {
        Restore-DnsFromSnapshot -DnsRows $adState.dnsSnapshot
    }
}

function Test-IsHkcuRegFile {
    param([string]$Path)
    $raw = Get-Content -Raw -Path $Path -ErrorAction SilentlyContinue
    if (-not $raw) { return $false }
    # HKCU exports use HKEY_CURRENT_USER
    return ($raw -match 'HKEY_CURRENT_USER') -and ($raw -notmatch 'HKEY_LOCAL_MACHINE')
}

$regDir = Join-Path $BackupDir 'registry'
if (Test-Path $regDir) {
    Get-ChildItem -Path $regDir -Filter *.reg | ForEach-Object {
        # Basic .reg sanity: must look like a Windows Registry Editor export
        $head = Get-Content -Path $_.FullName -TotalCount 2 -ErrorAction SilentlyContinue
        $text = ($head -join "`n")
        if ($text -notmatch 'Windows Registry Editor Version 5\.00') {
            Write-Warning "Skipping $($_.Name) — not a Version 5.00 .reg export."
            return
        }
        # Block obvious attempts to clobber sensitive hives via a tampered backup file
        $raw = Get-Content -Raw -Path $_.FullName
        foreach ($blocked in @(
                'HKEY_LOCAL_MACHINE\SAM',
                'HKEY_LOCAL_MACHINE\SECURITY',
                'HKEY_LOCAL_MACHINE\HARDWARE',
                'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\WinDefend',
                'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
            )) {
            if ($raw -match [regex]::Escape($blocked)) {
                throw "Refusing $($_.Name): contains blocked registry path $blocked (possible tamper)."
            }
        }
        if (-not $isAdmin) {
            if (-not (Test-IsHkcuRegFile -Path $_.FullName)) {
                Write-Warning "Skipping $($_.Name) (needs Administrator for HKLM)."
                return
            }
        }
        Write-Step "Importing $($_.Name)"
        & reg.exe import $_.FullName | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "reg import failed for $($_.Name) (exit $LASTEXITCODE)"
        }
    }
} else {
    Write-Warning "No registry folder in backup."
}

# Prefer replaying change log "before" values when present (handles keys created after backup)
$manifestPath = Join-Path $BackupDir 'manifest.json'
if (Test-Path $manifestPath) {
    $manifest = Read-Manifest -BackupDir $BackupDir
    if ($manifest.changes) {
        foreach ($prop in $manifest.changes.PSObject.Properties) {
            $c = $prop.Value
            $path = $c.path
            $name = $c.name
            if (-not $path -or -not $name) { continue }
            if (-not $isAdmin -and $path -like 'HKLM:*') {
                Write-Warning "Skip HKLM change (need Admin): $path :: $name"
                continue
            }
            if ($c.existed -eq $false -or $null -eq $c.before) {
                if (Test-Path $path) {
                    try {
                        Remove-ItemProperty -Path $path -Name $name -ErrorAction Stop
                        Write-Step "Removed added value $path :: $name"
                    } catch {
                        # value may already be gone
                    }
                }
            } else {
                Ensure-RegistryPath -Path $path
                if ($c.type -eq 'DWord') {
                    New-ItemProperty -Path $path -Name $name -PropertyType DWord -Value ([int]$c.before) -Force | Out-Null
                    Write-Step "Restored $path :: $name = $($c.before)"
                } elseif ($c.type -eq 'String') {
                    New-ItemProperty -Path $path -Name $name -PropertyType String -Value ([string]$c.before) -Force | Out-Null
                    Write-Step "Restored $path :: $name = $($c.before)"
                }
            }
        }
    }
}

# Wallpaper + desktop icons MUST run AFTER registry import.
# Otherwise Advanced.reg (taken while icons were hidden) re-hides them.
$wpState = Read-WallpaperState -BackupDir $BackupDir
if (-not $wpState) {
    # Fall back to newest backup that recorded a wallpaper change
    $dirs = Get-ChildItem -Path (Get-BackupsRoot) -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending
    foreach ($d in $dirs) {
        $wpState = Read-WallpaperState -BackupDir $d.FullName
        if ($wpState) { Write-Step "Using wallpaper-state from $($d.Name)"; break }
    }
}
if ($wpState) {
    Write-Step "Restoring previous desktop background..."
    Restore-DesktopWallpaper -WallpaperState $wpState
}

$deskState = Find-DesktopStateForRestore -PreferredBackupDir $BackupDir
if ($deskState -and $deskState.hideIcons) {
    Write-Step "Restoring desktop icons (undo Mac hide)..."
    # Force show when CleanYourLaptop hid them (beforeHideIcons was false)
    if (-not [bool]$deskState.beforeHideIcons) {
        Show-DesktopAppIcons
    } else {
        Restore-DesktopAppIcons -DesktopState $deskState
    }
} elseif (Get-DesktopIconsHidden) {
    # Safety net: icons still hidden and we have a hide record somewhere / or Mac was applied
    Write-Step "Desktop icons still hidden -- forcing them visible..."
    Show-DesktopAppIcons
}

Write-Host ""
Write-Host "Restore finished. Desktop icons should be visible again." -ForegroundColor Green
Write-Host "Sign out or reboot if Start / Lock screen still looks wrong." -ForegroundColor Yellow
Write-Host "Backup used: $BackupDir"
Write-Host "Note: use restore.ps1 to undo -- backup.ps1 only saves a snapshot." -ForegroundColor Cyan
