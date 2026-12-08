# OEM bloat checklists

These lists help you (or a coding assistant) spot **vendor preinstalls** and **trialware**. Nothing here is removed automatically.

## How to use

```powershell
# Detect brand + show what is actually installed
.\scripts\list-oem-bloat.ps1

# Force a brand catalog (if WMI manufacturer string is odd)
.\scripts\list-oem-bloat.ps1 -Brand hp

# After you approve exact IDs from the report:
.\scripts\remove-oem-apps.ps1 -IApproveTheseRemovals -PackageIds @(
  'AD2F1837.HPJumpStarts',
  'AD2F1837.HPRegistration'
)
```

Win32 apps (classic .exe installers): uninstall from **Settings → Apps**. This repo never runs `UninstallString` from the registry.

## Risk labels

| Risk | Meaning |
|---|---|
| **promo** | Registration, welcome, games, shopping trials — usually fine to remove |
| **ask** | Real tools some people need (Support Assistant, Vantage, MyASUS, gaming hubs) |
| **keep** | Battery / diagnostics / ScreenPad-class tools — default keep unless you know you do not need them |

## Brands

| Brand | Checklist | Catalog JSON |
|---|---|---|
| Any PC | [common-trials.md](common-trials.md) | `profiles/oem/_common-trials.json` |
| Dell | [dell.md](dell.md) | `profiles/oem/dell.json` |
| HP | [hp.md](hp.md) | `profiles/oem/hp.json` |
| Lenovo | [lenovo.md](lenovo.md) | `profiles/oem/lenovo.json` |
| ASUS | [asus.md](asus.md) | `profiles/oem/asus.json` |
| Acer | [acer.md](acer.md) | `profiles/oem/acer.json` |
| MSI | [msi.md](msi.md) | `profiles/oem/msi.json` |
| Samsung | [samsung.md](samsung.md) | `profiles/oem/samsung.json` |
| LG | [lg.md](lg.md) | `profiles/oem/lg.json` |
| Microsoft / Surface | [microsoft.md](microsoft.md) | `profiles/oem/microsoft.json` |

## Safety

- Removing an Appx package does **not** delete your Documents/Photos.
- Some OEM hubs control fans, battery charge limits, or Fn-key features — prefer **ask** over silent wipe.
- Reinstall many Store apps later; Win32 OEM tools may need the vendor support site.
- See [../SAFETY.md](../SAFETY.md).
