# Desktop icon hide/show for Mac-like clean home screen.
# Dot-source after common.ps1

function Get-DesktopIconsHidden {
    $v = Get-RegistryValueSafe -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'HideIcons'
    return ([int]$v -eq 1)
}

function Get-SystemDesktopIconSnapshot {
    $hidePath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
    $guids = @(
        '{20D04FE0-3AEA-1069-A2D8-08002B30309D}',
        '{645FF040-5081-101B-9F08-00AA002F954E}',
        '{59031a47-3f72-44a7-89c5-5595fe6b30ee}',
        '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}',
        '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}'
    )
    $snap = @{}
    foreach ($id in $guids) {
        $snap[$id] = Get-RegistryValueSafe -Path $hidePath -Name $id
    }
    return $snap
}

function Refresh-DesktopShell {
    param(
        # If set, write these registry values AFTER explorer exits (so Explorer cannot flush old HideIcons over them)
        [scriptblock]$AfterExplorerExit
    )
    try {
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
        if ($AfterExplorerExit) { & $AfterExplorerExit }
        if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
            Start-Process explorer
        }
        Start-Sleep -Seconds 1
    } catch {
        Write-Warning "Explorer refresh failed: $($_.Exception.Message)"
    }
}

function Hide-DesktopAppIcons {
    $before = Get-DesktopIconsHidden
    $guidBefore = Get-SystemDesktopIconSnapshot

    Refresh-DesktopShell -AfterExplorerExit {
        Ensure-RegistryPath -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        New-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
            -Name 'HideIcons' -PropertyType DWord -Value 1 -Force | Out-Null

        $hidePath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
        Ensure-RegistryPath -Path $hidePath
        foreach ($id in $guidBefore.Keys) {
            New-ItemProperty -Path $hidePath -Name $id -PropertyType DWord -Value 1 -Force | Out-Null
        }
    }

    Write-Step "Desktop app icons hidden (HideIcons=1)."
    return @{
        beforeHideIcons  = [bool]$before
        hideIcons        = $true
        systemIconBefore = $guidBefore
        capturedUtc      = (Get-Date).ToUniversalTime().ToString('o')
    }
}

function Show-DesktopAppIcons {
    <#
    .SYNOPSIS
      Force desktop icons visible (used by restore after Mac profiles).
      IMPORTANT: set registry AFTER Explorer exits, or Explorer flushes old HideIcons=1 back.
    #>
    Refresh-DesktopShell -AfterExplorerExit {
        Ensure-RegistryPath -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        New-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
            -Name 'HideIcons' -PropertyType DWord -Value 0 -Force | Out-Null

        $hidePath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
        Ensure-RegistryPath -Path $hidePath
        foreach ($id in @(
                '{20D04FE0-3AEA-1069-A2D8-08002B30309D}',
                '{645FF040-5081-101B-9F08-00AA002F954E}',
                '{59031a47-3f72-44a7-89c5-5595fe6b30ee}',
                '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}',
                '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}'
            )) {
            New-ItemProperty -Path $hidePath -Name $id -PropertyType DWord -Value 0 -Force | Out-Null
        }
    }

    Write-Step "Desktop icons restored (HideIcons=0)."
}

function Restore-DesktopAppIcons {
    param($DesktopState)

    # If we hid icons during Mac apply (hideIcons=true), always show them again on restore
    # unless they were already hidden before we touched them (beforeHideIcons=true).
    $wasHiddenBeforeUs = $false
    if ($DesktopState -and $null -ne $DesktopState.beforeHideIcons) {
        $wasHiddenBeforeUs = [bool]$DesktopState.beforeHideIcons
    }

    if ($wasHiddenBeforeUs) {
        Ensure-RegistryPath -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        New-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' `
            -Name 'HideIcons' -PropertyType DWord -Value 1 -Force | Out-Null
        Write-Step "Desktop icons left hidden (they were hidden before CleanYourLaptop)."
    } else {
        Show-DesktopAppIcons
    }

    $hidePath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
    if ($DesktopState -and $DesktopState.systemIconBefore) {
        Ensure-RegistryPath -Path $hidePath
        foreach ($p in $DesktopState.systemIconBefore.PSObject.Properties) {
            $name = $p.Name
            $val = $p.Value
            if ($null -eq $val -or "$val" -eq '') {
                Remove-ItemProperty -Path $hidePath -Name $name -ErrorAction SilentlyContinue
            } else {
                New-ItemProperty -Path $hidePath -Name $name -PropertyType DWord -Value ([int]$val) -Force | Out-Null
            }
        }
        Refresh-DesktopShell
    }
}

function Save-DesktopState {
    param([string]$BackupDir, $State)
    if (-not $BackupDir) { return }
    $path = Join-Path $BackupDir 'desktop-state.json'
    $State | ConvertTo-Json -Depth 6 | Set-Content -Path $path -Encoding UTF8
}

function Read-DesktopState {
    param([string]$BackupDir)
    if (-not $BackupDir) { return $null }
    $path = Join-Path $BackupDir 'desktop-state.json'
    if (-not (Test-Path $path)) { return $null }
    return (Get-Content -Raw $path | ConvertFrom-Json)
}

function Find-DesktopStateForRestore {
    param([string]$PreferredBackupDir)
    $state = Read-DesktopState -BackupDir $PreferredBackupDir
    if ($state -and $state.hideIcons) { return $state }

    # Search older backups (newest first) for a Mac hide record
    $root = Get-BackupsRoot
    $dirs = Get-ChildItem -Path $root -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending
    foreach ($d in $dirs) {
        $s = Read-DesktopState -BackupDir $d.FullName
        if ($s -and $s.hideIcons -eq $true) {
            Write-Step "Using desktop-state from backup $($d.Name)"
            return $s
        }
    }
    return $state
}

function Snapshot-DesktopStateForBackup {
    <#
    .SYNOPSIS
      Always written by backup.ps1 so restore knows icon visibility.
    #>
    $hidden = Get-DesktopIconsHidden
    return @{
        beforeHideIcons  = [bool]$hidden
        hideIcons        = [bool]$hidden
        systemIconBefore = (Get-SystemDesktopIconSnapshot)
        capturedUtc      = (Get-Date).ToUniversalTime().ToString('o')
        source           = 'backup.ps1'
    }
}
