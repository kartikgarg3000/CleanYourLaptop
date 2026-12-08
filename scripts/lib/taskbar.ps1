# Hide / restore Windows taskbar for Mac-shell profile.
# Dot-source after common.ps1

function Get-StuckRects3Settings {
    $path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3'
    if (-not (Test-Path $path)) { return $null }
    try {
        return (Get-ItemProperty -Path $path -Name Settings -ErrorAction Stop).Settings
    } catch {
        return $null
    }
}

function Set-StuckRects3Settings {
    param([byte[]]$Settings)
    $path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3'
    if (-not (Test-Path $path)) {
        throw "StuckRects3 key missing -- cannot change taskbar auto-hide on this build."
    }
    Set-ItemProperty -Path $path -Name Settings -Value $Settings -Type Binary
}

function Test-TaskbarAutoHideEnabled {
    $settings = Get-StuckRects3Settings
    if (-not $settings -or $settings.Length -lt 9) { return $false }
    return (($settings[8] -band 1) -eq 1)
}

function Enable-TaskbarAutoHide {
    $settings = Get-StuckRects3Settings
    if (-not $settings) { throw "Cannot read StuckRects3 Settings." }
    $copy = [byte[]]@($settings)
    $copy[8] = $copy[8] -bor 1
    Set-StuckRects3Settings -Settings $copy
}

function Disable-TaskbarAutoHide {
    $settings = Get-StuckRects3Settings
    if (-not $settings) { throw "Cannot read StuckRects3 Settings." }
    $copy = [byte[]]@($settings)
    $copy[8] = $copy[8] -band (-bnot 1)
    Set-StuckRects3Settings -Settings $copy
}

function Restart-ExplorerShell {
    Write-Step "Restarting Explorer to apply taskbar change..."
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
        Start-Process explorer
    }
    Start-Sleep -Seconds 1
}

function Hide-WindowsTaskbarForMacShell {
    <#
    .SYNOPSIS
      Turns on taskbar auto-hide (reversible) so MacDock can own the bottom edge.
    .OUTPUTS
      Hashtable with beforeAutoHide and settingsBase64 for restore.
    #>
    $before = Test-TaskbarAutoHideEnabled
    $raw = Get-StuckRects3Settings
    $blob = if ($raw) { [Convert]::ToBase64String([byte[]]$raw) } else { $null }

    if (-not $before) {
        Enable-TaskbarAutoHide
        Restart-ExplorerShell
    } else {
        Write-Step "Taskbar auto-hide already on."
    }

    return @{
        beforeAutoHide   = [bool]$before
        settingsBase64   = $blob
        method           = 'StuckRects3'
    }
}

function Restore-WindowsTaskbarFromMacShell {
    param(
        [hashtable]$TaskbarState
    )
    if (-not $TaskbarState) {
        Write-Warning "No taskbar state recorded; forcing auto-hide off."
        try {
            Disable-TaskbarAutoHide
            Restart-ExplorerShell
        } catch {
            Write-Warning "Taskbar restore failed: $($_.Exception.Message)"
        }
        return
    }

    if ($TaskbarState.settingsBase64) {
        try {
            $bytes = [Convert]::FromBase64String([string]$TaskbarState.settingsBase64)
            Set-StuckRects3Settings -Settings $bytes
            Restart-ExplorerShell
            Write-Step "Taskbar StuckRects3 settings restored from backup."
            return
        } catch {
            Write-Warning "StuckRects3 blob restore failed: $($_.Exception.Message)"
        }
    }

    if (-not $TaskbarState.beforeAutoHide) {
        try {
            Disable-TaskbarAutoHide
            Restart-ExplorerShell
        } catch {
            Write-Warning "Could not disable taskbar auto-hide: $($_.Exception.Message)"
        }
    }
}
