<p align="center">
  <img src="docs/images/og-banner.jpg" alt="CleanYourLaptop" width="720" />
</p>

# CleanYourLaptop

**Vibecode your Windows laptop in ~15 minutes.**  
Fewer Windows ads. Faster feel. YouTube/web ad blocking. Optional full Mac-style desktop - with one-command restore.

Inspired by [CleanYourTV / tv-vibehack](https://github.com/Gathin23/cleanyourtv): clone → paste one prompt → answer a short checklist → done.

<p align="center">
  <img src="docs/images/hero-banner.jpg" alt="Your Laptop, minus the bloat" width="100%" />
</p>

<p align="center">
  <img src="docs/images/before.jpg" alt="Before: stock Windows 11" width="48%" />
  <img src="docs/images/after.png" alt="After: Mac-style CleanYourLaptop" width="48%" />
</p>

<p align="center"><b>Before</b> stock Windows &nbsp;&nbsp;→&nbsp;&nbsp; <b>After</b> Mac-style shell, clean desktop, dark wallpaper</p>

---

## What you get

| | |
|---|---|
| **Mac-style UI** | Menu bar + magnification dock + Launchpad/Spotlight (via open-source [MacDock](https://github.com/gadgetcue/MacDock)), Windows taskbar auto-hidden, desktop icons cleared, dark mac-style wallpaper |
| **Block YouTube / web ads** | Force-installs uBlock Origin (Edge/Firefox) and uBlock Origin Lite (Chrome); optional AdGuard DNS |
| **Quiet Windows** | Turns off Start / Lock / Settings suggestion ads, tips, and silent junk installs |
| **Faster feel** | Snappier menus/animations + startup visibility |
| **OEM cleanup** | Per-brand checklists (Dell, HP, Lenovo, ASUS, Acer, MSI, Samsung, LG, Surface) — ask before remove |
| **Full undo** | `restore.ps1` brings back settings, desktop icons, wallpaper, taskbar, and uninstalls MacDock/adblock policies we applied. Mac-shell **survives reboot** until you restore — it does not undo itself |

> Not a real MacBook and not “zero ads on every app forever.” It *feels* like the viral TV makeover: dramatic UI + quieter system + browser YouTube relief — reversible.

---

## Quick start (coding assistant - viral path)

| Step | Do this |
|---|---|
| **1** | On the laptop: clone/open this repo in **Cursor**, Claude Code, Codex, or any assistant with shell access |
| **2** | Paste [`PROMPT.md`](PROMPT.md). Fill in Windows 10/11 and ask for the **full stack** (Mac-shell + Adblock) |
| **3** | Answer the checklist (OneDrive? MacDock download? Adblock UAC?). Accept SmartScreen / UAC once if asked |

About fifteen minutes when things go smoothly.

---

## Quick start (PowerShell by hand)

Open **PowerShell** in this folder (`cd` into the repo first):

```powershell
cd "path\to\CleanYourLaptop"
Set-ExecutionPolicy -Scope Process Bypass -Force

# One-shot (Mac UI + YouTube/web adblock) — accept UAC when asked
.\scripts\apply-full.ps1 -IApproveMacShellDownload -IApproveAdblock

# Or step-by-step:
# .\scripts\backup.ps1
# .\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload
# .\scripts\apply-adblock.ps1 -IApproveAdblock
```

Then **fully quit and reopen Edge** (best for YouTube) and open `https://youtube.com`.

### Undo everything

```powershell
.\scripts\restore.ps1
```

`backup.ps1` only **saves**. `restore.ps1` **undoes**.

---

## Profiles

| Profile | Command | Result |
|---|---|---|
| **Clean** | `.\scripts\apply-clean.ps1` | Windows suggestion ads / tips quieter |
| **Fast** | `.\scripts\apply-fast.ps1` | Clean + snappiness |
| **Mac-ish** | `.\scripts\apply-mac-ish.ps1` | Fast + dark mode + wallpaper + hide desktop icons (no dock download) |
| **Mac-shell** | `.\scripts\apply-mac-shell.ps1 -IApproveMacShellDownload` | Full Mac-style shell (the “wow”) |
| **Adblock** | `.\scripts\apply-adblock.ps1 -IApproveAdblock` | Browser adblock + optional DNS |
| **Restore** | `.\scripts\restore.ps1` | Undo recorded changes |

### OEM bloat (optional)

```powershell
.\scripts\list-oem-bloat.ps1
.\scripts\remove-oem-apps.ps1 -IApproveTheseRemovals -PackageIds @('Exact.Package.Name')
```

See [`docs/oem/README.md`](docs/oem/README.md).

---

## How it works

<p align="center">
  <img src="docs/images/how-it-works.jpg" alt="One prompt. Your coding agent does the rest." width="100%" />
</p>

| Step | What happens |
|---|---|
| **Backup** | Registry + desktop icon + wallpaper pointers saved under `backups\` |
| **Debloat / polish** | Suggestion ads off, performance feel, optional OEM cleanup |
| **Shell** | Downloads MacDock from GitHub Releases, verifies **SHA256**, silent install `/S`, hides taskbar + desktop icons |
| **Adblock** | Writes Edge/Chrome/Firefox policies for uBlock; optional AdGuard DNS (elevates via UAC) |
| **Restore** | Quits MacDock, restores taskbar/icons/wallpaper/settings/policies |

Nothing is rooted. User documents are not deleted. Apple fonts/icons/official wallpapers are **not** shipped (copyright).

---

## Honest limits

| Works | Does not claim |
|---|---|
| Mac-*style* desktop overlay | Real macOS / Apple IP |
| youtube.com ads in **Edge/Firefox/Chrome** | YouTube **apps**, Smart TV apps, every game launcher |
| Windows Start/Lock suggestion junk | “All ads on the entire PC forever” |
| Reversible via `restore.ps1` | Survives every Windows feature update without re-run |

Details: [`docs/LIMITS.md`](docs/LIMITS.md) · [`docs/SAFETY.md`](docs/SAFETY.md) · [`docs/AUDIT.md`](docs/AUDIT.md) · [`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md)

---

## Requirements

- Windows 10 (22H2+) or **Windows 11** (recommended)
- PowerShell 5.1+ (included) or PowerShell 7+
- Admin / UAC for Adblock + some policies
- Internet once for MacDock + extension install
- Optional: Cursor / Claude Code / Codex with shell access

---

## Repo layout

```
PROMPT.md                 ← paste into your coding assistant
README.md
LICENSE
assets/wallpapers/        ← default mac-style wallpaper (not Apple’s)
docs/images/before.jpg    ← stock Windows
docs/images/after.png     ← Mac-style result
docs/oem/                 ← brand bloat checklists
profiles/                 ← clean, fast, mac-ish, mac-shell, adblock
scripts/                  ← backup, apply-*, restore, helpers
backups/                  ← created on your PC (gitignored)
```

---

## Safety

- Backup before apply; restore after
- MacDock download: GitHub only + SHA256 check + `-IApproveMacShellDownload`
- Adblock: `-IApproveAdblock` + UAC; known uBlock extension IDs only
- OEM removals: exact Appx names + `-IApproveTheseRemovals` — no wildcards, no `UninstallString` execution
- No Defender / Windows Update kill scripts

---

## Credits

- Flow inspired by [Gathin23/cleanyourtv](https://github.com/Gathin23/cleanyourtv)
- Mac-style shell engine: [gadgetcue/MacDock](https://github.com/gadgetcue/MacDock)
- Browser filtering: [uBlock Origin](https://github.com/gorhill/uBlock) / Lite

## License

MIT — see [LICENSE](LICENSE).  
MacDock and uBlock are separate projects with their own licenses. This repo does not redistribute Apple trademarks or Apple system assets.
