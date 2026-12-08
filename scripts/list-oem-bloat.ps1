<#
.SYNOPSIS
  Detect OEM brand and list matching bloat/trial candidates that are actually installed.
  Does not remove anything.
#>
[CmdletBinding()]
param(
    [string]$Brand,
    [switch]$IncludeAbsent,
    [string]$OutJson
)

. "$PSScriptRoot\lib\common.ps1"

function Test-WildcardMatch {
    param([string]$Text, [string]$Pattern)
    if ([string]::IsNullOrWhiteSpace($Text) -or [string]::IsNullOrWhiteSpace($Pattern)) { return $false }
    return $Text -like $Pattern
}

function Get-Manufacturer {
    try {
        $bios = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        return [pscustomobject]@{
            Manufacturer = $bios.Manufacturer
            Model        = $bios.Model
        }
    } catch {
        return [pscustomobject]@{ Manufacturer = 'Unknown'; Model = 'Unknown' }
    }
}

function Get-InstalledAppx {
    # Current user + provisioned-ish names via Get-AppxPackage
    Get-AppxPackage -ErrorAction SilentlyContinue | ForEach-Object {
        [pscustomobject]@{
            Source = 'appx'
            Id     = $_.Name
            Title  = $_.Name
            Version = [string]$_.Version
        }
    }
}

function Get-InstalledWin32 {
    $paths = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($path in $paths) {
        Get-ItemProperty $path -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.DisplayName) {
                [pscustomobject]@{
                    Source  = 'win32'
                    Id      = $_.DisplayName
                    Title   = $_.DisplayName
                    Version = [string]$_.DisplayVersion
                    # UninstallString intentionally not captured/executed (see docs/AUDIT.md)
                }
            }
        }
    }
}

function Select-BrandFiles {
    param([string]$Manufacturer, [string]$ForcedBrand)
    $oemDir = Join-Path (Get-RepoRoot) 'profiles\oem'
    $files = Get-ChildItem -Path $oemDir -Filter *.json | Where-Object { $_.Name -ne '_common-trials.json' }

    $common = Join-Path $oemDir '_common-trials.json'
    $selected = @()
    if (Test-Path $common) { $selected += $common }

    if ($ForcedBrand) {
        $match = $files | Where-Object { $_.BaseName -eq $ForcedBrand.ToLowerInvariant() }
        if (-not $match) { throw "Unknown -Brand '$ForcedBrand'. Expected one of: $($files.BaseName -join ', ')" }
        $selected += $match.FullName
        return $selected
    }

    foreach ($f in $files) {
        $cat = Get-Content -Raw $f.FullName | ConvertFrom-Json
        foreach ($pat in $cat.matchManufacturer) {
            if (Test-WildcardMatch -Text $Manufacturer -Pattern $pat) {
                $selected += $f.FullName
                break
            }
        }
    }
    return $selected
}

function Test-AppMatch {
    param($Candidate, $Installed)
    $kind = $Candidate.kind
    $pattern = $Candidate.id
    foreach ($app in $Installed) {
        $okKind = $true
        if ($kind -eq 'appx' -and $app.Source -ne 'appx') { $okKind = $false }
        if ($kind -eq 'win32' -and $app.Source -ne 'win32') { $okKind = $false }
        # win32-or-appx matches either
        if (-not $okKind) { continue }
        if (Test-WildcardMatch -Text $app.Id -Pattern $pattern) {
            return $app
        }
    }
    return $null
}

Write-Step "Scanning installed apps (read-only)..."
$sys = Get-Manufacturer
Write-Host "Manufacturer: $($sys.Manufacturer)"
Write-Host "Model:        $($sys.Model)"

$catalogFiles = Select-BrandFiles -Manufacturer $sys.Manufacturer -ForcedBrand $Brand
if (-not $catalogFiles -or $catalogFiles.Count -eq 0) {
    Write-Warning "No brand catalog matched. Showing common trials only. Pass -Brand dell|hp|lenovo|asus|acer|msi|samsung|lg|microsoft"
    $catalogFiles = @(Join-Path (Get-RepoRoot) 'profiles\oem\_common-trials.json')
}

$installed = @()
$installed += Get-InstalledAppx
$installed += Get-InstalledWin32

$hits = @()
$absents = @()

foreach ($file in $catalogFiles) {
    $cat = Get-Content -Raw $file | ConvertFrom-Json
    foreach ($app in $cat.apps) {
        $found = Test-AppMatch -Candidate $app -Installed $installed
        $row = [pscustomobject]@{
            Catalog = $cat.name
            Risk    = $app.risk
            Title   = $app.title
            Pattern = $app.id
            Kind    = $app.kind
            Note    = $app.note
            Present = [bool]$found
            InstalledId = if ($found) { $found.Id } else { $null }
            Source  = if ($found) { $found.Source } else { $null }
            Version = if ($found) { $found.Version } else { $null }
            Doc     = $cat.doc
        }
        if ($found) { $hits += $row } else { $absents += $row }
    }
}

Write-Host ""
Write-Host "=== Installed matches (review these) ===" -ForegroundColor Cyan
if (-not $hits) {
    Write-Host "None of the catalog patterns matched installed software."
} else {
    $hits | Sort-Object Risk, Title | Format-Table Risk, Title, Source, InstalledId, Note -AutoSize -Wrap
}

$promo = @($hits | Where-Object { $_.Risk -eq 'promo' })
$ask = @($hits | Where-Object { $_.Risk -eq 'ask' })
$keep = @($hits | Where-Object { $_.Risk -eq 'keep' })

Write-Host ""
Write-Host "Checklist summary for the coding assistant / user:" -ForegroundColor Yellow
Write-Host "  promo (usually remove): $($promo.Count)"
Write-Host "  ask   (confirm each):   $($ask.Count)"
Write-Host "  keep  (default keep):   $($keep.Count)"
Write-Host ""
Write-Host "Suggested questions:"
if ($promo) {
    Write-Host "  [ ] Remove all promo matches? ($(($promo | ForEach-Object Title) -join ', '))"
}
foreach ($a in $ask) {
    Write-Host "  [ ] Keep or remove: $($a.Title)? — $($a.Note)"
}
foreach ($k in $keep) {
    Write-Host "  [ ] KEEP recommended: $($k.Title) — $($k.Note)"
}

if ($IncludeAbsent) {
    Write-Host ""
    Write-Host "=== Catalog entries not installed (informational) ===" -ForegroundColor DarkGray
    $absents | Sort-Object Catalog, Title | Format-Table Catalog, Risk, Title, Pattern -AutoSize
}

$docs = $hits.Doc | Where-Object { $_ } | Select-Object -Unique
foreach ($d in $docs) {
    Write-Host "Checklist doc: $d"
}

if ($OutJson) {
    $payload = [ordered]@{
        manufacturer = $sys.Manufacturer
        model        = $sys.Model
        brandArg     = $Brand
        matches      = $hits
        generatedUtc = (Get-Date).ToUniversalTime().ToString('o')
    }
    $payload | ConvertTo-Json -Depth 6 | Set-Content -Path $OutJson -Encoding UTF8
    Write-Step "Wrote $OutJson"
}

# Also drop a copy under latest backup if present
$backup = Get-LatestBackupDir
if ($backup) {
    $copy = Join-Path $backup 'oem-bloat-report.json'
    [ordered]@{
        manufacturer = $sys.Manufacturer
        model        = $sys.Model
        matches      = $hits
        generatedUtc = (Get-Date).ToUniversalTime().ToString('o')
    } | ConvertTo-Json -Depth 6 | Set-Content -Path $copy -Encoding UTF8
    Write-Step "Also saved report to $copy"
}

Write-Host ""
Write-Host "Nothing was removed. After approval, run scripts\remove-oem-apps.ps1 with explicit -PackageIds." -ForegroundColor Green
