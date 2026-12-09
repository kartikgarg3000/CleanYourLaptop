# The prompt

Paste this into Cursor, Claude Code, Codex, Gemini CLI, or another coding assistant **with shell access on this Windows PC**. Work only on this machine. If you cloned this repo, stay inside it and reuse `scripts/` and `profiles/` — do not invent your own debloat/Mac install from scratch.

---

I want to vibecode my Windows laptop with **CleanYourLaptop** (same idea as CleanYourTV / tv-vibehack): quieter Windows, faster feel, Mac-style desktop, and browser YouTube/web ad blocking — all reversible.

- Windows version: **[Windows 10 / Windows 11]**
- Goal: **[full stack = Mac-shell + Adblock]** (or name: Clean / Fast / Mac-ish / Mac-shell / Adblock only)
- OEM / brand if known: **[Dell / HP / Lenovo / ASUS / unknown]**

Work step by step on the real PC. Ask before preference-sensitive changes. Prefer this repo’s scripts over one-off registry hacks. If `scripts\` or `docs\` files are missing, stop and tell me to open/clone this repo first.

## Safety rules (never skip)

- Run `.\scripts\backup.ps1` **before** any change. Refuse to continue if backup fails.
- Do **not** delete user Documents/Photos, wipe `System32`, disable Windows Update, or turn off Microsoft Defender permanently.
- Be honest about ads:
  - **Clean** = Windows Start/Lock/Settings *suggestion* junk
  - **Adblock** = youtube.com / websites in Edge, Firefox, Chrome (uBlock). **Not** the YouTube app / Smart TV apps / “every ad on Earth”
- **No Apple IP:** do not download Apple fonts, icons, sounds, or official MacBook wallpapers. Mac-shell may download **only** `gadgetcue/MacDock` from GitHub Releases (SHA256 verified). Wallpaper = repo `assets\wallpapers\` only.
- If the PC is work/school managed (Domain / Intune / MDM), detect and ask before fighting policy.
- After each batch, summarize what changed and what did **not**.

## Discover

- Confirm OS / edition.
- Check admin; for Adblock the script auto-elevates (UAC) — tell me to click Yes.
- `Set-ExecutionPolicy -Scope Process Bypass -Force` if needed.
- Run OEM scan (read-only) and use `docs\oem\` checklists:

```powershell
.\scripts\list-oem-bloat.ps1
```

Never remove OEM apps until I approve exact IDs. `promo` default remove; `ask` one-by-one; `keep` stay.

## Backup first

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\scripts\backup.ps1
```

Confirm `backups\<id>\` has `manifest.json`, registry exports, and `desktop-state.json`. If backup fails, stop.

## Checklist (ask me)

1. Keep **OneDrive**? (default: yes)
2. Keep **Edge** installed? (default: yes)
3. Keep **Widgets**? (default: no for full stack)
4. Keep **Copilot** entry? (default: ask)
5. **OEM promo** removals if listed? (default: yes for `promo` only)
6. **Mac-shell**: OK to download MacDock (SHA256) + silent `/S` install + hide taskbar + hide desktop icons + set repo wallpaper? (required for Mac UI)
7. MacDock **start at logon / survive reboot**? (default: **yes** — Mac look must persist until `restore.ps1`; silent MacDock `/S` leaves login start OFF so scripts must re-enable it)
8. **Adblock**: OK to elevate + force-install uBlock + optional AdGuard DNS? (required for YouTube-in-browser)
9. Remind me: not real macOS; restore with `.\scripts\restore.ps1` (backup does **not** undo)

## Apply (full stack default)

Run in order unless I asked for a single profile:

```powershell
.\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload
.\scripts\apply-adblock.ps1 -IApproveAdblock
```

Optional OEM after I approve package names:

```powershell
.\scripts\remove-oem-apps.ps1 -IApproveTheseRemovals -PackageIds @('Exact.Name')
```

Single profiles if requested:

- Clean → `.\scripts\apply-clean.ps1`
- Fast → `.\scripts\apply-fast.ps1`
- Mac-ish → `.\scripts\apply-mac-ish.ps1` (no MacDock download)
- Mac-shell / Adblock → commands above with ack switches

MacDock install is **silent** (`/S`). If SmartScreen blocks once: More info → Run anyway → re-run Mac-shell. Do not fake-click UIs.

## Verify

- **Mac-shell:** menu bar + dock visible; Windows taskbar auto-hidden; desktop icons hidden; wallpaper from repo; `%LOCALAPPDATA%\MacDock\bin\MacDock.exe` exists.
- **Adblock:** policies under `HKLM:\SOFTWARE\Policies\Microsoft\Edge\ExtensionInstallForcelist` (and Chrome if present). Tell me to **fully quit** browsers (tray too), reopen **Edge**, check `edge://extensions` for uBlock, open youtube.com.
- If Start/Search/Explorer break or taskbar is gone with no dock: run `.\scripts\restore.ps1` immediately.

## Finish

- Point me to `.\scripts\restore.ps1` (icons/wallpaper/taskbar/MacDock/adblock/settings).
- Say clearly: **`backup.ps1` only saves; `restore.ps1` undoes.**
- Remind Windows Update may reset some tweaks; re-run the same profile if needed.
- Leave a short note in `backups\<id>\README-FOR-USER.txt`.

---

Expect a short checklist. Prefer the **full stack** when I want the viral before→after Mac look plus YouTube-in-browser relief. Everything applied through these scripts should be reversible via `scripts\restore.ps1`.
