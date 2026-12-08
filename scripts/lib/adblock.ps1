# Adblock helpers: browser uBlock Origin (YouTube/web) + optional AdGuard DNS.
# Dot-source after common.ps1
# Honest scope: strong in Chromium/Firefox browsers; not the YouTube desktop/app clients; DNS alone does not kill YouTube ads.

# Chrome Web Store no longer lists classic uBlock Origin (MV2 removed) -- use official Lite (MV3).
$script:CylUboChromeId = 'ddkjiahejlhfcafbddmgiahcphecmpfh'   # uBlock Origin Lite
$script:CylUboEdgeId   = 'odfafepnkmbhccpbejgmiehpchacaeak'   # uBlock Origin (Edge Add-ons)
$script:CylUboFirefoxId = 'uBlock0@raymondhill.net'           # uBlock Origin (AMO)
$script:CylAdGuardDns4 = @('94.140.14.14', '94.140.15.15')
$script:CylAdGuardDns6 = @('2a10:50c0::ded:ff', '2a10:50c0::dad:ff')

function Save-AdblockState {
    param(
        [Parameter(Mandatory)][string]$BackupDir,
        [Parameter(Mandatory)]$State
    )
    $path = Join-Path $BackupDir 'adblock-state.json'
    $State | ConvertTo-Json -Depth 8 | Set-Content -Path $path -Encoding UTF8
    Write-Step "Wrote $path"
}

function Read-AdblockState {
    param([Parameter(Mandatory)][string]$BackupDir)
    $path = Join-Path $BackupDir 'adblock-state.json'
    if (-not (Test-Path $path)) { return $null }
    return (Get-Content -Raw $path | ConvertFrom-Json)
}

function Get-DnsBackupSnapshot {
    $rows = @()
    Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.InterfaceAlias -and $_.ServerAddresses) {
            $rows += [ordered]@{
                InterfaceIndex = $_.InterfaceIndex
                InterfaceAlias = $_.InterfaceAlias
                AddressFamily  = 'IPv4'
                ServerAddresses = @($_.ServerAddresses)
            }
        }
    }
    Get-DnsClientServerAddress -AddressFamily IPv6 -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.InterfaceAlias -and $_.ServerAddresses) {
            $rows += [ordered]@{
                InterfaceIndex = $_.InterfaceIndex
                InterfaceAlias = $_.InterfaceAlias
                AddressFamily  = 'IPv6'
                ServerAddresses = @($_.ServerAddresses)
            }
        }
    }
    return $rows
}

function Set-AdGuardDns {
    if (-not (Test-IsAdmin)) {
        Write-Warning "Admin required to set system DNS. Skipping AdGuard DNS."
        return $false
    }
    Write-Step "Setting AdGuard DNS on active adapters (blocks many ad domains; limited vs YouTube)..."
    $changed = $false
    Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.ServerAddresses -and $_.InterfaceAlias -notmatch 'Loopback|vEthernet|WSL' } |
        ForEach-Object {
            try {
                Set-DnsClientServerAddress -InterfaceIndex $_.InterfaceIndex -ServerAddresses $script:CylAdGuardDns4 -ErrorAction Stop
                Write-Step "IPv4 DNS on $($_.InterfaceAlias) -> $($script:CylAdGuardDns4 -join ', ')"
                $changed = $true
            } catch {
                Write-Warning "DNS set failed on $($_.InterfaceAlias): $($_.Exception.Message)"
            }
        }
    return $changed
}

function Restore-DnsFromSnapshot {
    param($DnsRows)
    if (-not $DnsRows) { return }
    if (-not (Test-IsAdmin)) {
        Write-Warning "Admin required to restore DNS. Skipping."
        return
    }
    foreach ($row in $DnsRows) {
        try {
            $addrs = @($row.ServerAddresses)
            if ($addrs.Count -eq 0) {
                Set-DnsClientServerAddress -InterfaceIndex ([int]$row.InterfaceIndex) -ResetServerAddresses -ErrorAction Stop
            } else {
                Set-DnsClientServerAddress -InterfaceIndex ([int]$row.InterfaceIndex) -ServerAddresses $addrs -ErrorAction Stop
            }
            Write-Step "Restored DNS on $($row.InterfaceAlias) ($($row.AddressFamily))"
        } catch {
            Write-Warning "DNS restore failed on $($row.InterfaceAlias): $($_.Exception.Message)"
        }
    }
}

function Get-NextPolicyListIndex {
    param([string]$Path)
    if (-not (Test-Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
        return 1
    }
    $props = (Get-ItemProperty -Path $Path -ErrorAction SilentlyContinue).PSObject.Properties |
        Where-Object { $_.Name -match '^\d+$' }
    if (-not $props) { return 1 }
    $max = ($props | ForEach-Object { [int]$_.Name } | Measure-Object -Maximum).Maximum
    return ([int]$max + 1)
}

function Test-PolicyListContains {
    param([string]$Path, [string]$Needle)
    if (-not (Test-Path $Path)) { return $false }
    $props = (Get-ItemProperty -Path $Path -ErrorAction SilentlyContinue).PSObject.Properties |
        Where-Object { $_.Name -match '^\d+$' }
    foreach ($p in $props) {
        if ([string]$p.Value -like "$Needle*") { return $true }
    }
    return $false
}

function Add-ForceInstallExtension {
    param(
        [Parameter(Mandatory)][string]$PolicyRoot,
        [Parameter(Mandatory)][string]$ExtensionId,
        [Parameter(Mandatory)][string]$UpdateUrl,
        [Parameter(Mandatory)][string]$BrowserName
    )
    if (-not (Test-IsAdmin)) {
        Write-Warning "Admin required for $BrowserName extension policy (HKLM). Skipping $BrowserName force-install."
        return $false
    }
    $listPath = Join-Path $PolicyRoot 'ExtensionInstallForcelist'
    $value = "$ExtensionId;$UpdateUrl"
    if (Test-PolicyListContains -Path $listPath -Needle $ExtensionId) {
        Write-Step "${BrowserName}: uBlock Origin already in ExtensionInstallForcelist."
        return $true
    }
    Ensure-RegistryPath -Path $listPath
    $idx = Get-NextPolicyListIndex -Path $listPath
    New-ItemProperty -Path $listPath -Name "$idx" -PropertyType String -Value $value -Force | Out-Null
    Write-Step "${BrowserName}: force-install uBlock Origin ($ExtensionId) at index $idx."
    return $true
}

function Enable-ChromeMv2ForForceInstalled {
    # Helps classic uBlock Origin keep working while Chrome phases out MV2
    if (-not (Test-IsAdmin)) { return }
    $path = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
    Ensure-RegistryPath -Path $path
    New-ItemProperty -Path $path -Name 'ExtensionManifestV2Availability' -PropertyType DWord -Value 2 -Force | Out-Null
    Write-Step "Chrome: ExtensionManifestV2Availability=2 (allow force-installed MV2)."
}

function Install-UblockOriginBrowserPolicies {
    $result = [ordered]@{
        edge   = $false
        chrome = $false
        firefox = $false
        chromeMv2 = $false
        edgeId = $script:CylUboEdgeId
        chromeId = $script:CylUboChromeId
        firefoxId = $script:CylUboFirefoxId
    }

    $result.edge = Add-ForceInstallExtension `
        -PolicyRoot 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' `
        -ExtensionId $script:CylUboEdgeId `
        -UpdateUrl 'https://edge.microsoft.com/extensionwebstorebase/v1/crx' `
        -BrowserName 'Edge'

    $result.chrome = Add-ForceInstallExtension `
        -PolicyRoot 'HKLM:\SOFTWARE\Policies\Google\Chrome' `
        -ExtensionId $script:CylUboChromeId `
        -UpdateUrl 'https://clients2.google.com/service/update2/crx' `
        -BrowserName 'Chrome (uBO Lite)'

    # Classic MV2 uBO is gone from Chrome Web Store; Lite is MV3 -- no MV2 policy needed.
    $result.chromeMv2 = $false

    $result.firefox = Install-FirefoxUblockPolicy
    return $result
}

function Install-FirefoxUblockPolicy {
    if (-not (Test-IsAdmin)) {
        Write-Warning "Admin required for Firefox distribution policies. Skipping Firefox."
        return $false
    }
    $ffRoots = @(
        (Join-Path $env:ProgramFiles 'Mozilla Firefox'),
        (Join-Path ${env:ProgramFiles(x86)} 'Mozilla Firefox')
    ) | Where-Object { $_ -and (Test-Path $_) }

    if (-not $ffRoots) {
        Write-Step "Firefox not installed -- skip Firefox policy."
        return $false
    }

    $policyObj = [ordered]@{
        policies = [ordered]@{
            ExtensionSettings = [ordered]@{
                "$($script:CylUboFirefoxId)" = [ordered]@{
                    installation_mode = 'force_installed'
                    install_url = 'https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi'
                }
            }
        }
    }

    foreach ($root in $ffRoots) {
        $dist = Join-Path $root 'distribution'
        if (-not (Test-Path $dist)) { New-Item -ItemType Directory -Path $dist -Force | Out-Null }
        $policyPath = Join-Path $dist 'policies.json'
        $backupPath = Join-Path $dist 'policies.json.cyl-backup'
        if ((Test-Path $policyPath) -and -not (Test-Path $backupPath)) {
            Copy-Item $policyPath $backupPath -Force
        }
        # Merge lightly: overwrite with our force-install block (restore puts backup back)
        $policyObj | ConvertTo-Json -Depth 8 | Set-Content -Path $policyPath -Encoding UTF8
        Write-Step "Firefox: wrote $policyPath (uBlock Origin force_installed)."
    }
    return $true
}

function Remove-ForceInstallExtensionId {
    param([string]$ListPath, [string]$ExtensionId)
    if (-not (Test-Path $ListPath)) { return }
    $item = Get-ItemProperty -Path $ListPath -ErrorAction SilentlyContinue
    if (-not $item) { return }
    foreach ($p in $item.PSObject.Properties) {
        if ($p.Name -notmatch '^\d+$') { continue }
        if ([string]$p.Value -like "$ExtensionId*") {
            Remove-ItemProperty -Path $ListPath -Name $p.Name -ErrorAction SilentlyContinue
            Write-Step "Removed force-install entry $ListPath :: $($p.Name)"
        }
    }
}

function Undo-UblockOriginBrowserPolicies {
    param($BrowserState)
    if (-not $BrowserState) { return }
    if (-not (Test-IsAdmin)) {
        Write-Warning "Admin required to remove browser extension policies."
        return
    }

    if ($BrowserState.edge) {
        Remove-ForceInstallExtensionId -ListPath 'HKLM:\SOFTWARE\Policies\Microsoft\Edge\ExtensionInstallForcelist' -ExtensionId $script:CylUboEdgeId
    }
    if ($BrowserState.chrome) {
        Remove-ForceInstallExtensionId -ListPath 'HKLM:\SOFTWARE\Policies\Google\Chrome\ExtensionInstallForcelist' -ExtensionId $script:CylUboChromeId
        $chromePol = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
        if (Test-Path $chromePol) {
            Remove-ItemProperty -Path $chromePol -Name 'ExtensionManifestV2Availability' -ErrorAction SilentlyContinue
        }
    }
    if ($BrowserState.firefox) {
        $ffRoots = @(
            (Join-Path $env:ProgramFiles 'Mozilla Firefox'),
            (Join-Path ${env:ProgramFiles(x86)} 'Mozilla Firefox')
        ) | Where-Object { $_ -and (Test-Path $_) }
        foreach ($root in $ffRoots) {
            $dist = Join-Path $root 'distribution'
            $policyPath = Join-Path $dist 'policies.json'
            $backupPath = Join-Path $dist 'policies.json.cyl-backup'
            if (Test-Path $backupPath) {
                Copy-Item $backupPath $policyPath -Force
                Remove-Item $backupPath -Force -ErrorAction SilentlyContinue
                Write-Step "Restored Firefox policies from backup."
            } elseif (Test-Path $policyPath) {
                Remove-Item $policyPath -Force -ErrorAction SilentlyContinue
                Write-Step "Removed Firefox policies.json written by CleanYourLaptop."
            }
        }
    }
}

function Write-AdblockManualFallback {
    Write-Host @"

Manual fallback (no admin / policy blocked):
  Edge:    https://microsoftedge.microsoft.com/addons/detail/ublock-origin/$($script:CylUboEdgeId)
  Chrome:  https://chromewebstore.google.com/detail/ublock-origin-lite/$($script:CylUboChromeId)
  Firefox: https://addons.mozilla.org/firefox/addon/ublock-origin/

Restart the browser after install.
Best YouTube results: Edge or Firefox with full uBlock Origin.
Chrome uses uBlock Origin Lite (MV3) -- good, but not identical to classic uBO.
YouTube ads are blocked in the browser tab -- not in a separate YouTube app / Smart TV app.

"@ -ForegroundColor Yellow
}
