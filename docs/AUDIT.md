# Safety audit (CleanYourLaptop)

Date of review: 2026-12-08 (repo self-audit).

## Verdict

| Question | Answer |
|---|---|
| Will running profiles delete user documents/photos/downloads? | **No** |
| Do scripts phone home / download payloads / steal credentials? | **No** user data upload. **Mac-shell only** downloads MacDock from GitHub Releases (SHA256 verified, user ack required). |
| Can profiles brick Windows by design? | **No** — registry polish + optional MacDock overlay; restore quits/uninstalls shell and restores taskbar |
| Can OEM removal delete data files? | **No** — Appx uninstall removes the app; it does not wipe Documents |
| Residual risk? | User (or an assistant) could still approve removing an app they later miss; Win32 trials need manual Settings uninstall |

## What the code is allowed to touch

| Area | Behavior |
|---|---|
| User files (`Documents`, `Desktop`, `Pictures`, …) | Never listed, deleted, or moved |
| Microsoft Defender / Windows Update | Never disabled |
| Network | No upload of user data. Mac-shell may `Invoke-RestMethod`/`Invoke-WebRequest` only against GitHub for `gadgetcue/MacDock` releases |
| Credentials / SAM / SECURITY hives | Not read for secrets; restore blocks those paths in `.reg` files |
| Registry | Suggestion, privacy, visual, taskbar, cloud-content policy keys — backed up first |
| Appx | Only exact names + `-IApproveTheseRemovals`; system/Store/Shell packages refused |
| Win32 uninstallers | **Not executed** (removed after audit — was a command-injection risk) |

## Issues found and fixed in this audit

1. **Win32 `UninstallString` via `cmd.exe`** — could run arbitrary commands from a malicious/odd registry entry. **Removed**; Settings → Apps only.
2. **Appx wildcard matching** (`-like *`) — could remove many packages. **Removed**; exact `Name` only.
3. **Missing acknowledgement switch** — added `-IApproveTheseRemovals`.
4. **Thin deny-list** — expanded (Store, Shell, Terminal, Edge, OneDrive, frameworks, SecHealthUI, …).
5. **`MinAnimate` as DWORD** — corrected to REG_SZ `"0"` (matches Windows).
6. **Restore from arbitrary folders / odd `.reg`** — must live under `backups\` (unless `-AllowExternalBackup`); skips non-v5 exports; blocks SAM/SECURITY/Winlogon/WinDefend paths.

## What still can “go wrong” (not data loss)

- Start/Lock tips or Widgets look different until restore/sign-out.
- Removing an OEM hub (Vantage, MyASUS, MSI Center) may remove fan/battery UI the user liked — mitigated by `ask`/`keep` labels + approval.
- Windows feature updates may reset some policies — re-apply profile.
- A coding assistant that **ignores** `PROMPT.md` could still run dangerous shell commands outside this repo — trust the human to refuse; this repo’s scripts themselves refuse the worst paths.

## Mac-shell addendum

- Engine: [gadgetcue/MacDock](https://github.com/gadgetcue/MacDock) → `%LOCALAPPDATA%\MacDock`
- State file: `backups\<id>\mac-shell-state.json`
- Restore stops MacDock, removes CleanYourLaptop autostart, uninstalls/removes install dir when `installedByUs`, restores StuckRects3 taskbar blob

## How to verify on a machine

```powershell
# 1) Read-only OEM scan
.\scripts\list-oem-bloat.ps1

# 2) Backup then subtle profile
.\scripts\backup.ps1
.\scripts\apply-clean.ps1

# 3) Optional Mac-shell (downloads ~70MB installer)
.\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload

# 4) Undo settings + MacDock
.\scripts\restore.ps1
```
