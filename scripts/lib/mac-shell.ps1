# MacDock full-shell helpers for CleanYourLaptop.
# Dot-source after common.ps1
# Network: only api.github.com + github.com release assets for gadgetcue/MacDock.

$script:CylMacDockRepo = 'gadgetcue/MacDock'
$script:CylMacDockInstallDir = Join-Path $env:LOCALAPPDATA 'MacDock'
# Native MacDock Settings uses "MacDock"; we also keep a CleanYourLaptop-named entry.
$script:CylMacDockRunName = 'CleanYourLaptop-MacDock'
$script:CylMacDockNativeRunName = 'MacDock'
$script:CylMacDockStartupLnkName = 'CleanYourLaptop-MacDock.lnk'
$script:CylPersistDir = Join-Path $env:LOCALAPPDATA 'CleanYourLaptop'
$script:CylPersistMarker = Join-Path $script:CylPersistDir 'active-mac-shell.json'
$script:CylScheduledTaskName = 'CleanYourLaptop-MacShell'

function Get-MacDockInstallDir {
    return $script:CylMacDockInstallDir
}

function Find-MacDockExe {
    $dir = Get-MacDockInstallDir
    # Official layout (v3+): %LOCALAPPDATA%\MacDock\bin\MacDock.exe
    $candidates = @(
        (Join-Path $dir 'bin\MacDock.exe'),
        (Join-Path $dir 'MacDock.exe'),
        (Join-Path $dir 'macdock.exe'),
        (Join-Path $dir 'MacDock\MacDock.exe')
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { return (Resolve-Path $c).Path }
    }
    if (Test-Path $dir) {
        $hit = Get-ChildItem -Path $dir -Filter 'MacDock.exe' -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }
    return $null
}

function Get-MacDockLatestRelease {
    $uri = "https://api.github.com/repos/$($script:CylMacDockRepo)/releases/latest"
    Write-Step "Fetching release metadata: $uri"
    $headers = @{
        'User-Agent' = 'CleanYourLaptop'
        'Accept'     = 'application/vnd.github+json'
    }
    try {
        return Invoke-RestMethod -Uri $uri -Headers $headers -TimeoutSec 60
    } catch {
        throw "Cannot reach GitHub Releases for MacDock. Check network. $($_.Exception.Message)"
    }
}

function Get-FileSha256Hex {
    param([Parameter(Mandatory)][string]$Path)
    return (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Resolve-MacDockSetupAsset {
    param($Release)
    $setup = $Release.assets | Where-Object { $_.name -eq 'MacDock-Setup.exe' } | Select-Object -First 1
    if (-not $setup) {
        $setup = $Release.assets | Where-Object { $_.name -like '*Setup*.exe' -or $_.name -like 'MacDock*.exe' } |
            Where-Object { $_.name -notlike '*SHA*' } |
            Select-Object -First 1
    }
    if (-not $setup) {
        throw "No MacDock installer asset found on latest release $($Release.tag_name)."
    }
    return $setup
}

function Resolve-ExpectedSha256 {
    param($Release, $SetupAsset)
    # Prefer GitHub asset digest field when present (sha256:...)
    if ($SetupAsset.digest -and $SetupAsset.digest -match '^sha256:([a-fA-F0-9]{64})$') {
        return $Matches[1].ToLowerInvariant()
    }
    $sums = $Release.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' } | Select-Object -First 1
    if (-not $sums) { return $null }
    $tmp = Join-Path $env:TEMP ("cyl-macdock-sha256-{0}.txt" -f [guid]::NewGuid().ToString('n'))
    try {
        Invoke-WebRequest -Uri $sums.browser_download_url -OutFile $tmp -UseBasicParsing -TimeoutSec 60
        $lines = Get-Content $tmp
        foreach ($line in $lines) {
            if ($line -match '(?i)^([a-f0-9]{64})\s+\*?MacDock-Setup\.exe\s*$') {
                return $Matches[1].ToLowerInvariant()
            }
            if ($line -match '(?i)^([a-f0-9]{64})\s+\*?(\S*Setup\S*\.exe)\s*$') {
                return $Matches[1].ToLowerInvariant()
            }
        }
    } finally {
        Remove-Item -Path $tmp -Force -ErrorAction SilentlyContinue
    }
    return $null
}

function Install-MacDockShell {
    <#
    .SYNOPSIS
      Download MacDock-Setup.exe from GitHub Releases, verify SHA256, run installer, locate MacDock.exe.
    #>
    param(
        [Parameter(Mandatory)][string]$DownloadDir,
        [switch]$SkipIfPresent
    )

    if ($SkipIfPresent) {
        $existing = Find-MacDockExe
        if ($existing) {
            Write-Step "MacDock already present: $existing"
            return @{
                exePath     = $existing
                tag         = $null
                setupPath   = $null
                downloaded  = $false
                sha256      = (Get-FileSha256Hex -Path $existing)
            }
        }
    }

    if (-not (Test-Path $DownloadDir)) {
        New-Item -ItemType Directory -Path $DownloadDir -Force | Out-Null
    }

    $release = Get-MacDockLatestRelease
    $asset = Resolve-MacDockSetupAsset -Release $release
    $expected = Resolve-ExpectedSha256 -Release $release -SetupAsset $asset
    if (-not $expected) {
        throw "No SHA256 available for MacDock installer -- refusing to run an unverified download."
    }

    $setupPath = Join-Path $DownloadDir 'MacDock-Setup.exe'
        $sizeMb = [math]::Round($asset.size / 1MB, 1)
    Write-Step ("Downloading {0} ({1} MB) tag {2}..." -f $asset.name, $sizeMb, $release.tag_name)
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $setupPath -UseBasicParsing -TimeoutSec 600

    $actual = Get-FileSha256Hex -Path $setupPath
    if ($actual -ne $expected) {
        Remove-Item -Path $setupPath -Force -ErrorAction SilentlyContinue
        throw "SHA256 mismatch for MacDock-Setup.exe. Expected $expected, got $actual. Installer deleted."
    }
    Write-Step "SHA256 OK ($actual)"

    # Official silent flag: MacDock-Setup.exe /S (no wizard UI; start-at-login LEFT OFF).
    # We re-enable persistence ourselves after install via Enable-MacDockAutostart.
    Write-Step "Silent-installing MacDock (MacDock-Setup.exe /S) -- no setup wizard..."
    Write-Host "Tip: run from a normal desktop PowerShell (not a sandboxed host) so per-user paths resolve." -ForegroundColor Yellow
    Write-Host "If Windows SmartScreen blocks once, click More info > Run anyway, then re-run apply-mac-shell." -ForegroundColor Yellow
    $proc = Start-Process -FilePath $setupPath -ArgumentList '/S' -PassThru -Wait
    if ($null -ne $proc.ExitCode -and $proc.ExitCode -ne 0) {
        Write-Warning "Silent installer exit code $($proc.ExitCode). Will still look for MacDock.exe."
    }

    # Poll for exe (silent setup may take a few seconds after process exit)
    $exe = $null
    for ($i = 0; $i -lt 30; $i++) {
        $exe = Find-MacDockExe
        if ($exe) { break }
        Start-Sleep -Seconds 1
    }
    if (-not $exe) {
        throw @"
MacDock.exe not found under $($script:CylMacDockInstallDir) after silent setup (/S).
If SmartScreen blocked the installer, approve Run anyway and re-run:
  .\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload -SkipIfMacDockPresent
Manual download: $($asset.browser_download_url)
"@
    }

    return @{
        exePath    = $exe
        tag        = [string]$release.tag_name
        setupPath  = $setupPath
        downloaded = $true
        sha256     = $actual
        installDir = Get-MacDockInstallDir
    }
}

function Start-MacDockShell {
    param([Parameter(Mandatory)][string]$ExePath)
    $running = Get-Process -Name 'MacDock' -ErrorAction SilentlyContinue
    if ($running) {
        Write-Step "MacDock already running (PID $($running.Id -join ','))."
        return
    }
    Write-Step "Starting MacDock: $ExePath"
    Start-Process -FilePath $ExePath
}

function Stop-MacDockShell {
    $procs = Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match '^(?i)MacDock$' -or $_.Path -like "*\MacDock\*"
    }
    if (-not $procs) {
        Write-Step "MacDock is not running."
        return
    }
    foreach ($p in $procs) {
        Write-Step "Stopping MacDock PID $($p.Id)"
        Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 1
}

function Get-MacDockStartupFolder {
    return (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup')
}

function Set-StartupApprovedEnabled {
    param([Parameter(Mandatory)][string]$RunValueName)
    # 0x02 = enabled in StartupApproved\Run (0x03 = disabled by user/Windows)
    $approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
    if (-not (Test-Path $approved)) {
        New-Item -Path $approved -Force | Out-Null
    }
    $enabled = [byte[]](0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00)
    New-ItemProperty -Path $approved -Name $RunValueName -PropertyType Binary -Value $enabled -Force | Out-Null
}

function Remove-StartupApprovedEntry {
    param([Parameter(Mandatory)][string]$RunValueName)
    $approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
    if (Get-ItemProperty -Path $approved -Name $RunValueName -ErrorAction SilentlyContinue) {
        Remove-ItemProperty -Path $approved -Name $RunValueName -ErrorAction SilentlyContinue
    }
}

function Get-MacShellLauncherCmd {
    return (Join-Path $script:CylPersistDir 'start-mac-shell.cmd')
}

function Install-MacShellLauncherCmd {
    param([Parameter(Mandatory)][string]$ExePath)
    if (-not (Test-Path $script:CylPersistDir)) {
        New-Item -ItemType Directory -Path $script:CylPersistDir -Force | Out-Null
    }
    $cmdPath = Get-MacShellLauncherCmd
    # Tiny ASCII launcher in LOCALAPPDATA so reboot does not depend on the repo path / UTF-16 scripts.
    $lines = @(
        '@echo off'
        'REM CleanYourLaptop Mac-shell launcher - removed by restore.ps1'
        "set `"MACDOCK=$ExePath`""
        'if not exist "%MACDOCK%" set "MACDOCK=%LOCALAPPDATA%\MacDock\bin\MacDock.exe"'
        'if not exist "%MACDOCK%" exit /b 0'
        'timeout /t 12 /nobreak >nul'
        'start "" "%MACDOCK%"'
        'exit /b 0'
    )
    [System.IO.File]::WriteAllLines($cmdPath, $lines, [System.Text.UTF8Encoding]::new($false))
    Write-Step "Launcher cmd: $cmdPath"
    return $cmdPath
}

function Remove-MacShellLauncherCmd {
    $cmdPath = Get-MacShellLauncherCmd
    if (Test-Path $cmdPath) {
        Remove-Item -Path $cmdPath -Force -ErrorAction SilentlyContinue
    }
}

function Set-MacDockStartupShortcut {
    param(
        [Parameter(Mandatory)][string]$ExePath,
        [string]$LauncherCmd
    )
    $folder = Get-MacDockStartupFolder
    if (-not (Test-Path $folder)) {
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
    }
    $target = if ($LauncherCmd -and (Test-Path $LauncherCmd)) { $LauncherCmd } else { $ExePath }
    $lnkPath = Join-Path $folder $script:CylMacDockStartupLnkName
    $wsh = New-Object -ComObject WScript.Shell
    $shortcut = $wsh.CreateShortcut($lnkPath)
    $shortcut.TargetPath = $target
    $shortcut.WorkingDirectory = Split-Path -Parent $ExePath
    $shortcut.WindowStyle = 7
    $shortcut.Description = 'CleanYourLaptop Mac-shell (MacDock) - persists until restore.ps1'
    $shortcut.Save()
    Write-Step "Startup shortcut: $lnkPath -> $target"
}

function Remove-MacDockStartupShortcut {
    $lnkPath = Join-Path (Get-MacDockStartupFolder) $script:CylMacDockStartupLnkName
    if (Test-Path $lnkPath) {
        Remove-Item -Path $lnkPath -Force -ErrorAction SilentlyContinue
        Write-Step "Startup shortcut removed."
    }
}

function Register-MacShellLogonTask {
    param(
        [Parameter(Mandatory)][string]$ExePath,
        [string]$LauncherCmd
    )
    # Prefer ASCII .cmd launcher (repo path / UTF-16 .ps1 broke logon start before).
    if ($LauncherCmd -and (Test-Path $LauncherCmd)) {
        $action = New-ScheduledTaskAction -Execute $LauncherCmd
    } else {
        $action = New-ScheduledTaskAction -Execute $ExePath
    }
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
    # Delay so Explorer finishes first
    try { $trigger.Delay = 'PT20S' } catch { }
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::FromMinutes(5))
    $principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited
    try {
        Register-ScheduledTask -TaskName $script:CylScheduledTaskName -Action $action -Trigger $trigger `
            -Settings $settings -Principal $principal -Force | Out-Null
        Write-Step "Logon task registered: $script:CylScheduledTaskName"
    } catch {
        Write-Warning "Could not register logon task (non-fatal): $($_.Exception.Message)"
    }
}

function Unregister-MacShellLogonTask {
    try {
        if (Get-ScheduledTask -TaskName $script:CylScheduledTaskName -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $script:CylScheduledTaskName -Confirm:$false -ErrorAction Stop
            Write-Step "Logon task removed: $script:CylScheduledTaskName"
        }
    } catch {
        Write-Warning "Could not remove logon task: $($_.Exception.Message)"
    }
}

function Save-MacShellPersistMarker {
    param(
        [Parameter(Mandatory)][string]$ExePath,
        [string]$BackupDir
    )
    if (-not (Test-Path $script:CylPersistDir)) {
        New-Item -ItemType Directory -Path $script:CylPersistDir -Force | Out-Null
    }
    $marker = [ordered]@{
        active     = $true
        exePath    = $ExePath
        backupDir  = $BackupDir
        appliedUtc = (Get-Date).ToUniversalTime().ToString('o')
        note       = 'Mac-shell stays until .\scripts\restore.ps1 — reboot must not undo it.'
    }
    $marker | ConvertTo-Json -Depth 4 | Set-Content -Path $script:CylPersistMarker -Encoding UTF8
    Write-Step "Persist marker: $script:CylPersistMarker"
}

function Clear-MacShellPersistMarker {
    if (Test-Path $script:CylPersistMarker) {
        Remove-Item -Path $script:CylPersistMarker -Force -ErrorAction SilentlyContinue
        Write-Step "Persist marker cleared."
    }
}

function Test-MacShellShouldPersist {
    if (Test-Path $script:CylPersistMarker) {
        try {
            $m = Get-Content -Raw $script:CylPersistMarker | ConvertFrom-Json
            if ($m.active) { return $true }
        } catch { }
    }
    $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    foreach ($name in @($script:CylMacDockRunName, $script:CylMacDockNativeRunName)) {
        if (Get-ItemProperty -Path $run -Name $name -ErrorAction SilentlyContinue) { return $true }
    }
    return $false
}

function Enable-MacDockAutostart {
    <#
    .SYNOPSIS
      Make MacDock survive reboot/sign-in until restore.ps1.
      Silent MacDock /S leaves start-at-login OFF — this turns persistence back on.
    #>
    param(
        [Parameter(Mandatory)][string]$ExePath,
        [string]$BackupDir
    )
    if (-not (Test-Path $ExePath)) {
        throw "Cannot enable MacDock autostart; exe missing: $ExePath"
    }

    $launcher = Install-MacShellLauncherCmd -ExePath $ExePath

    $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    # Use OUR Run value name only. MacDock often clears the native "MacDock" Run entry when
    # its own "start at sign-in" setting is off (silent /S default).
    New-ItemProperty -Path $run -Name $script:CylMacDockRunName -PropertyType String -Value "`"$launcher`"" -Force | Out-Null
    Set-StartupApprovedEnabled -RunValueName $script:CylMacDockRunName
    # Best-effort native key (may get cleared again by MacDock — Startup lnk + task still cover reboot)
    New-ItemProperty -Path $run -Name $script:CylMacDockNativeRunName -PropertyType String -Value "`"$ExePath`"" -Force | Out-Null
    Set-StartupApprovedEnabled -RunValueName $script:CylMacDockNativeRunName
    Write-Step "HKCU Run autostart enabled (CleanYourLaptop launcher cmd)"

    Set-MacDockStartupShortcut -ExePath $ExePath -LauncherCmd $launcher
    Register-MacShellLogonTask -ExePath $ExePath -LauncherCmd $launcher
    Save-MacShellPersistMarker -ExePath $ExePath -BackupDir $BackupDir

    $ok = $true
    foreach ($name in @($script:CylMacDockNativeRunName, $script:CylMacDockRunName)) {
        $v = (Get-ItemProperty -Path $run -Name $name -ErrorAction SilentlyContinue).$name
        if (-not $v) { $ok = $false; Write-Warning "Autostart Run value missing after write: $name" }
    }
    if ($ok) {
        Write-Step "Mac-shell will return after reboot until you run .\scripts\restore.ps1"
    }
}

function Disable-MacDockAutostart {
    $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    foreach ($name in @($script:CylMacDockRunName, $script:CylMacDockNativeRunName)) {
        if (Get-ItemProperty -Path $run -Name $name -ErrorAction SilentlyContinue) {
            Remove-ItemProperty -Path $run -Name $name -ErrorAction SilentlyContinue
            Write-Step "Autostart removed: $name"
        }
        Remove-StartupApprovedEntry -RunValueName $name
    }
    Remove-MacDockStartupShortcut
    Unregister-MacShellLogonTask
    Remove-MacShellLauncherCmd
    Clear-MacShellPersistMarker
}

function Uninstall-MacDockShell {
    param(
        [switch]$RemoveInstallDir,
        [string]$InstallDir
    )
    Stop-MacDockShell
    Disable-MacDockAutostart

    $dir = if ($InstallDir) { $InstallDir } else { Get-MacDockInstallDir }

    # Official silent uninstall: %LOCALAPPDATA%\MacDock\Setup.exe /uninstall /S
    $setupUninstall = Join-Path $dir 'Setup.exe'
    if (Test-Path $setupUninstall) {
        Write-Step "Silent-uninstalling MacDock (Setup.exe /uninstall /S)..."
        try {
            Start-Process -FilePath $setupUninstall -ArgumentList '/uninstall', '/S' -Wait -ErrorAction Stop
        } catch {
            Write-Warning "Silent uninstall failed: $($_.Exception.Message)"
        }
    } else {
        $uninstaller = @(
            (Join-Path $dir 'Uninstall.exe'),
            (Join-Path $dir 'uninstall.exe'),
            (Join-Path $dir 'MacDock-Uninstall.exe')
        ) | Where-Object { Test-Path $_ } | Select-Object -First 1

        if ($uninstaller) {
            Write-Step "Running MacDock uninstaller: $uninstaller"
            try {
                Start-Process -FilePath $uninstaller -ArgumentList '/S' -Wait -ErrorAction Stop
            } catch {
                Write-Warning "Uninstaller failed: $($_.Exception.Message)"
            }
        }
    }

    if ($RemoveInstallDir -and (Test-Path $dir)) {
        Write-Step "Removing leftover install directory: $dir"
        try {
            Remove-Item -Path $dir -Recurse -Force -ErrorAction Stop
        } catch {
            Write-Warning "Could not fully remove $dir : $($_.Exception.Message). Delete it manually if needed."
        }
    }
}

function Save-MacShellState {
    param(
        [Parameter(Mandatory)][string]$BackupDir,
        [Parameter(Mandatory)]$State
    )
    $path = Join-Path $BackupDir 'mac-shell-state.json'
    $State | ConvertTo-Json -Depth 8 | Set-Content -Path $path -Encoding UTF8
    Write-Step "Wrote $path"
}

function Read-MacShellState {
    param([Parameter(Mandatory)][string]$BackupDir)
    $path = Join-Path $BackupDir 'mac-shell-state.json'
    if (-not (Test-Path $path)) { return $null }
    return (Get-Content -Raw $path | ConvertFrom-Json)
}

function Convert-MacShellStateToHashtable {
    param($StateObj)
    if (-not $StateObj) { return $null }
    $tb = $null
    if ($StateObj.taskbar) {
        $tb = @{
            beforeAutoHide = [bool]$StateObj.taskbar.beforeAutoHide
            settingsBase64 = [string]$StateObj.taskbar.settingsBase64
            method         = [string]$StateObj.taskbar.method
        }
    }
    return @{
        installedByUs = [bool]$StateObj.installedByUs
        exePath         = [string]$StateObj.exePath
        installDir      = [string]$StateObj.installDir
        tag             = [string]$StateObj.tag
        sha256          = [string]$StateObj.sha256
        autostart       = [bool]$StateObj.autostart
        taskbar         = $tb
        appliedUtc      = [string]$StateObj.appliedUtc
    }
}
