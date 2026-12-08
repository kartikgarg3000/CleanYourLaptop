<#
.SYNOPSIS
  Snapshot settings CleanYourLaptop may change so restore.ps1 can undo them.
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\common.ps1"
. "$PSScriptRoot\lib\desktop.ps1"

Write-Step "Creating backup..."

$id = New-BackupId
$backupDir = Join-Path (Get-BackupsRoot) $id
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $backupDir 'registry') -Force | Out-Null

$keys = @(
    'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager',
    'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced',
    'HKCU\Software\Microsoft\Windows\CurrentVersion\Search',
    'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize',
    'HKCU\Software\Policies\Microsoft\Windows\Explorer',
    'HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent',
    'HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection',
    'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection',
    'HKCU\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement',
    'HKCU\Software\Microsoft\Windows\CurrentVersion\Privacy',
    'HKCU\Software\Microsoft\Windows\CurrentVersion\Feeds',
    'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
)

$exported = @()
foreach ($key in $keys) {
    $safeName = ($key -replace '[\\/:*?\"<>|]', '_') + '.reg'
    $out = Join-Path $backupDir "registry\$safeName"
    if (Export-RegistryKey -RegPath $key -OutFile $out) {
        $exported += $key
        Write-Step "Exported $key"
    } else {
        Write-Step "Skip (missing): $key"
    }
}

# Startup listing (informational; restore does not auto-recreate removed Run keys)
$startup = @()
foreach ($runPath in @(
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
    )) {
    if (Test-Path $runPath) {
        $props = Get-ItemProperty -Path $runPath
        $props.PSObject.Properties |
            Where-Object { $_.Name -notmatch '^PS' } |
            ForEach-Object {
                $startup += [pscustomobject]@{ hive = $runPath; name = $_.Name; value = [string]$_.Value }
            }
    }
}
$startup | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $backupDir 'startup-run-keys.json') -Encoding UTF8

$manifest = [ordered]@{
    id            = $id
    createdUtc    = (Get-Date).ToUniversalTime().ToString('o')
    computerName  = $env:COMPUTERNAME
    userName      = $env:USERNAME
    isAdmin       = [bool](Test-IsAdmin)
    os            = [System.Environment]::OSVersion.VersionString
    exportedKeys  = $exported
    changes       = @{}
    profileApplied = $null
}

Write-Manifest -BackupDir $backupDir -Manifest $manifest

# Always snapshot desktop icon visibility (so restore can bring icons back)
$deskSnap = Snapshot-DesktopStateForBackup
Save-DesktopState -BackupDir $backupDir -State $deskSnap
Write-Step "Saved desktop-state.json (HideIcons=$($deskSnap.hideIcons))"

# Pointer for apply scripts / restore default
$latestPointer = Join-Path (Get-BackupsRoot) 'LATEST.txt'
Set-Content -Path $latestPointer -Value $backupDir -Encoding UTF8

Write-UserNote -BackupDir $backupDir -Text @"
CleanYourLaptop backup $id
Created: $(Get-Date)
PC: $env:COMPUTERNAME / $env:USERNAME

Restore with (this brings desktop icons / settings back):
  .\scripts\restore.ps1
or:
  .\scripts\restore.ps1 -BackupDir "$backupDir"

Note: backup.ps1 only SAVES state. Use restore.ps1 to undo Mac/desktop changes.
"@

Write-Host ""
Write-Host "Backup ready: $backupDir" -ForegroundColor Green
Write-Output $backupDir
