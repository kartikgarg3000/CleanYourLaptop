# Shared helpers for CleanYourLaptop scripts.
# Dot-source: . "$PSScriptRoot\lib\common.ps1"

$ErrorActionPreference = 'Stop'

# Captured at dot-source time (scripts\lib → repo root)
$script:CylLibDir = $PSScriptRoot
$script:CylRepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

function Get-RepoRoot {
    return $script:CylRepoRoot
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($id)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Assert-Admin {
    if (-not (Test-IsAdmin)) {
        throw "Administrator privileges required. Right-click PowerShell → Run as administrator, then retry."
    }
}

function Get-BackupsRoot {
    $root = Join-Path (Get-RepoRoot) 'backups'
    if (-not (Test-Path $root)) {
        New-Item -ItemType Directory -Path $root | Out-Null
    }
    return $root
}

function New-BackupId {
    return (Get-Date -Format 'yyyyMMdd-HHmmss')
}

function Get-LatestBackupDir {
    $root = Get-BackupsRoot
    $dirs = Get-ChildItem -Path $root -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path (Join-Path $_.FullName 'manifest.json') } |
        Sort-Object Name -Descending
    if (-not $dirs) { return $null }
    return $dirs[0].FullName
}

function Read-Manifest {
    param([Parameter(Mandatory)][string]$BackupDir)
    $path = Join-Path $BackupDir 'manifest.json'
    return (Get-Content -Raw -Path $path | ConvertFrom-Json)
}

function Write-Manifest {
    param(
        [Parameter(Mandatory)][string]$BackupDir,
        [Parameter(Mandatory)]$Manifest
    )
    $path = Join-Path $BackupDir 'manifest.json'
    $Manifest | ConvertTo-Json -Depth 8 | Set-Content -Path $path -Encoding UTF8
}

function Ensure-RegistryPath {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
}

function Get-RegistryValueSafe {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )
    if (-not (Test-Path $Path)) { return $null }
    try {
        return (Get-ItemProperty -Path $Path -Name $Name -ErrorAction Stop).$Name
    } catch {
        return $null
    }
}

function Set-RegistryDword {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][int]$Value,
        [hashtable]$ChangeLog
    )
    try {
        Ensure-RegistryPath -Path $Path
        $before = Get-RegistryValueSafe -Path $Path -Name $Name
        New-ItemProperty -Path $Path -Name $Name -PropertyType DWord -Value $Value -Force -ErrorAction Stop | Out-Null
        if ($null -ne $ChangeLog) {
            $key = "$Path::$Name"
            if (-not $ChangeLog.ContainsKey($key)) {
                $ChangeLog[$key] = @{
                    path     = $Path
                    name     = $Name
                    before   = $before
                    after    = $Value
                    type     = 'DWord'
                    existed  = ($null -ne $before)
                }
            }
        }
    } catch {
        Write-Warning "Skipped registry set $Path :: $Name — $($_.Exception.Message)"
    }
}

function Export-RegistryKey {
    param(
        [Parameter(Mandatory)][string]$RegPath,
        [Parameter(Mandatory)][string]$OutFile
    )
    # RegPath like HKCU\Software\...
    $dir = Split-Path -Parent $OutFile
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    # Missing keys are normal; do not let stderr + $ErrorActionPreference=Stop abort backup
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $null = & reg.exe export $RegPath $OutFile /y 2>&1
        return (($LASTEXITCODE -eq 0) -and (Test-Path $OutFile))
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Write-UserNote {
    param(
        [Parameter(Mandatory)][string]$BackupDir,
        [Parameter(Mandatory)][string]$Text
    )
    $path = Join-Path $BackupDir 'README-FOR-USER.txt'
    Set-Content -Path $path -Value $Text -Encoding UTF8
}

function Write-Step {
    param([string]$Message)
    Write-Host "[CleanYourLaptop] $Message" -ForegroundColor Cyan
}
