# Safety

Full audit notes: [AUDIT.md](AUDIT.md).

## Non-negotiables

1. **Backup before apply.** `scripts\backup.ps1` must succeed first.
2. **Restore must work.** Every apply script records what it changed into the active backup manifest when possible.
3. **No permanent Defender / Update kill.** Do not disable real-time protection or Windows Update as a “speed tip.”
4. **No silent OEM wipe.** Run `scripts\list-oem-bloat.ps1`, use `docs/oem/` checklists, and only remove packages the user explicitly approved via `scripts\remove-oem-apps.ps1 -IApproveTheseRemovals -PackageIds`. Never bulk-remove `keep` risk items (battery managers, ScreenPad, Surface app, hardware diagnostics) without an explicit override.
5. **No Apple IP.** Do not download or redistribute Apple trademarks, SF Pro, SF Symbols, macOS system sounds/icons, or Apple’s real MacBook/macOS default wallpapers. Use only the repo’s original `assets/wallpapers/` art.
6. **No user document deletion.** Scripts must never delete under user profile libraries.
7. **No arbitrary uninstallers.** Never execute registry `UninstallString` via `cmd`. Win32 apps → Settings → Apps. (MacDock’s own uninstaller is only run when restoring a Mac-shell install we recorded.)
8. **No wildcards** in Appx removal lists.
9. **Mac-shell network allowlist.** Only `api.github.com` + GitHub release assets for `gadgetcue/MacDock`. Require `-IApproveMacShellDownload`. Refuse install if SHA256 is missing or mismatched.
10. **Adblock.** Require `-IApproveAdblock`. Only install known uBlock Origin / Lite extension IDs via browser policy + optional AdGuard DNS IPs. Do not MITM HTTPS or install random “YouTube premium crack” tools. Do not promise system-wide zero ads.

## Hard deny list (scripts must refuse)

- Deleting or renaming folders under `%WINDIR%`
- `Remove-WindowsPackage` / disabling packaging services needed to boot
- Disabling `Winmgmt`, RPC, DHCP, DNS Client, Windows Audio (unless user explicitly insists after a warning — default refuse)
- Forcing uninstallation of Microsoft Edge via destructive community scripts
- Disabling BitLocker recovery paths

## Elevation

Most registry policy keys under `HKLM:\SOFTWARE\Policies\...` need Administrator. User-level `HKCU` tweaks can still help without admin; scripts should say what was skipped.

## After Windows feature updates

Major upgrades may reset Start/Search/Widgets behavior. Re-run the same profile or restore then re-apply.
