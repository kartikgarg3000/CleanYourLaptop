# Troubleshooting

## Scripts will not run

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
```

If SmartScreen blocks a downloaded zip, unblock the folder:

```powershell
Get-ChildItem -Recurse | Unblock-File
```

## “No backup found”

Always run `.\scripts\backup.ps1` before any `apply-*.ps1`. Apply scripts refuse to run without `backups\LATEST.txt`.

## Ads / tips still appear

1. Sign out and back in (or reboot).
2. Confirm you ran as Administrator if you wanted HKLM policies.
3. Some Insider / education SKUs ignore consumer policy keys.
4. Re-run the same profile after a major Windows feature update.

## Start menu or Search looks broken

```powershell
.\scripts\restore.ps1
```

Then reboot. If still broken, Windows built-in repair:

```powershell
Get-AppxPackage Microsoft.Windows.ShellExperienceHost | Foreach { Add-AppxPackage -DisableDevelopmentMode -Register "$($_.InstallLocation)\AppXManifest.xml" }
```

(Only if you know you need it — prefer restore first.)

## Managed work/school PC

If `dsregcmd /status` shows Azure AD joined / MDM, IT policy may override these tweaks. Stop and ask IT, or use only HKCU personal settings.

## Mac-ish does not look like a Mac

Correct — Mac-ish is light polish only. For a visible Mac-style desktop, use:

```powershell
.\scripts\backup.ps1
.\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload
```

## Mac-shell: looks like Windows again after reboot

Silent MacDock install leaves **start at sign-in OFF**, and MacDock may clear its own Run key. CleanYourLaptop installs a small launcher at `%LOCALAPPDATA%\CleanYourLaptop\start-mac-shell.cmd` plus Startup shortcut + logon task.

If reboot still drops the Mac look, re-enable (no Windows Update needed):

```powershell
.\scripts\ensure-mac-shell.ps1
# or:
.\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload -SkipIfMacDockPresent
```

Check Task Manager → Startup apps → **CleanYourLaptop-MacDock** is **Enabled**.

Mac-shell stays until you undo it on purpose:

```powershell
.\scripts\restore.ps1
```

(`backup.ps1` only saves — it does **not** undo.)

## Mac-shell: no dock / silent install failed

Install uses `MacDock-Setup.exe /S` (no wizard). If nothing appears:

1. Confirm `%LOCALAPPDATA%\MacDock\bin\MacDock.exe` exists.
2. **SmartScreen** (one-time): if Windows blocked the exe, open the downloaded setup → More info → Run anyway, then re-run `apply-mac-shell.ps1 -IApproveMacShellDownload`.
3. Run from a normal desktop PowerShell (sandboxed hosts can break per-user paths).
4. SHA256 mismatch → delete the downloaded exe and retry.

## Adblock: still see YouTube ads

**Most common cause:** script ran without Admin, so policies were never written.

1. Run `.\scripts\apply-adblock.ps1 -IApproveAdblock` and **Accept UAC** (it auto-elevates now).
2. Confirm policies exist:
   ```powershell
   Get-ItemProperty HKLM:\SOFTWARE\Policies\Microsoft\Edge\ExtensionInstallForcelist
   Get-ItemProperty HKLM:\SOFTWARE\Policies\Google\Chrome\ExtensionInstallForcelist
   ```
3. Fully quit browsers (tray icons too), wait 10s, reopen.
4. Prefer **Edge** for YouTube; check `edge://extensions` for uBlock Origin (managed).
5. YouTube **app** is out of scope -- use youtube.com in the browser.

## Mac-shell: taskbar gone and no dock

```powershell
.\scripts\restore.ps1
```

That should quit MacDock and restore StuckRects3 taskbar settings. If the taskbar is still missing, sign out/in or run `explorer.exe`.
