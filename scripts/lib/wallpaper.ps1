# Desktop wallpaper helpers for Mac-ish / Mac-shell.
# Ships an ORIGINAL mac-style image -- not Apple's copyrighted MacBook wallpapers.
# Dot-source after common.ps1

function Get-CylDefaultWallpaperPath {
    return (Join-Path (Get-RepoRoot) 'assets\wallpapers\mac-style-default.jpg')
}

function Get-CurrentWallpaperPath {
    try {
        $wp = (Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name Wallpaper -ErrorAction Stop).Wallpaper
        if ($wp) { return [string]$wp }
    } catch {}
    return $null
}

function Set-DesktopWallpaper {
    param(
        [Parameter(Mandatory)][string]$ImagePath,
        [ValidateSet('Fill', 'Fit', 'Stretch', 'Tile', 'Center', 'Span')]
        [string]$Style = 'Fill'
    )
    if (-not (Test-Path -LiteralPath $ImagePath)) {
        throw "Wallpaper file not found: $ImagePath"
    }
    $full = (Resolve-Path -LiteralPath $ImagePath).Path

    # WallpaperStyle / TileWallpaper
    $map = @{
        Fill    = @{ Style = '10'; Tile = '0' }
        Fit     = @{ Style = '6';  Tile = '0' }
        Stretch = @{ Style = '2';  Tile = '0' }
        Tile    = @{ Style = '0';  Tile = '1' }
        Center  = @{ Style = '0';  Tile = '0' }
        Span    = @{ Style = '22'; Tile = '0' }
    }
    $cfg = $map[$Style]
    Ensure-RegistryPath -Path 'HKCU:\Control Panel\Desktop'
    New-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -PropertyType String -Value $cfg.Style -Force | Out-Null
    New-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name TileWallpaper -PropertyType String -Value $cfg.Tile -Force | Out-Null
    New-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name Wallpaper -PropertyType String -Value $full -Force | Out-Null

    if (-not ('CylWallpaper' -as [type])) {
        Add-Type -Namespace Cyl -Name Wallpaper -MemberDefinition @"
[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true, CharSet=System.Runtime.InteropServices.CharSet.Auto)]
public static extern bool SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
"@
    }
    # SPI_SETDESKWALLPAPER = 20; SPIF_UPDATEINIFILE | SPIF_SENDWININICHANGE = 3
    $ok = [Cyl.Wallpaper]::SystemParametersInfo(20, 0, $full, 3)
    if (-not $ok) {
        Write-Warning "SystemParametersInfo returned false; wallpaper registry was still updated."
    }
    Write-Step "Desktop wallpaper set: $full"
}

function Apply-CylMacStyleWallpaper {
    <#
    .SYNOPSIS
      Sets the repo's original mac-style wallpaper. Returns previous path for restore.
    #>
    param(
        [string]$ImagePath
    )
    if (-not $ImagePath) {
        $ImagePath = Get-CylDefaultWallpaperPath
    }
    if (-not (Test-Path -LiteralPath $ImagePath)) {
        Write-Warning "Default wallpaper missing at $ImagePath -- skip."
        return $null
    }
    $before = Get-CurrentWallpaperPath
    Set-DesktopWallpaper -ImagePath $ImagePath -Style Fill
    return @{
        previousWallpaper = $before
        appliedWallpaper  = (Resolve-Path -LiteralPath $ImagePath).Path
        style             = 'Fill'
    }
}

function Restore-DesktopWallpaper {
    param($WallpaperState)
    if (-not $WallpaperState) { return }
    $prev = [string]$WallpaperState.previousWallpaper
    if ($prev -and (Test-Path -LiteralPath $prev)) {
        try {
            Set-DesktopWallpaper -ImagePath $prev -Style Fill
            Write-Step "Restored previous wallpaper."
            return
        } catch {
            Write-Warning "Could not restore previous wallpaper: $($_.Exception.Message)"
        }
    } else {
        Write-Warning "Previous wallpaper path missing or file gone; leaving current wallpaper."
    }
}

function Save-WallpaperState {
    param(
        [Parameter(Mandatory)][string]$BackupDir,
        [Parameter(Mandatory)]$State
    )
    $path = Join-Path $BackupDir 'wallpaper-state.json'
    $State | ConvertTo-Json -Depth 5 | Set-Content -Path $path -Encoding UTF8
}

function Read-WallpaperState {
    param([Parameter(Mandatory)][string]$BackupDir)
    $path = Join-Path $BackupDir 'wallpaper-state.json'
    if (-not (Test-Path $path)) { return $null }
    return (Get-Content -Raw $path | ConvertFrom-Json)
}
