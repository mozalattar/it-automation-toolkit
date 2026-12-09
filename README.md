# IT Automation Toolkit

**Practical IT automation for macOS and Windows: one-click apps and MDM-ready scripts for Intune packaging, asset audits and clean app removal.**

[![Lint](https://github.com/mozalattar/it-automation-toolkit/actions/workflows/lint.yml/badge.svg)](https://github.com/mozalattar/it-automation-toolkit/actions/workflows/lint.yml) [![Release](https://github.com/mozalattar/it-automation-toolkit/actions/workflows/release.yml/badge.svg)](https://github.com/mozalattar/it-automation-toolkit/releases/latest)

**Platforms:** macOS · Windows  |  **Languages:** Bash · PowerShell  |  **Latest release:** [v3.0.0](https://github.com/mozalattar/it-automation-toolkit/releases/latest)

Written and used in real enterprise environments (Microsoft Intune, macOS fleets, IT audits). Each tool comes as a **ready-to-run app** for people who just want it done, and as a **plain script** for MDM and command-line use. Everything that removes something shows a preview first.

## Download the apps

| App | For | Download |
|---|---|---|
| **IntuneWin Packager** | Windows | [`IntuneWinAppUtilGUI.exe`](https://github.com/mozalattar/it-automation-toolkit/releases/latest) |
| **Lenovo Warranty Checker** | Windows | [`LenovoWarrantyChecker.exe`](https://github.com/mozalattar/it-automation-toolkit/releases/latest) |
| **Mac IT Toolkit** (Defender removal, AnyDesk removal, cache cleaner) | macOS | [`Mac-IT-Toolkit.zip`](https://github.com/mozalattar/it-automation-toolkit/releases/latest) |

No installation: download and double-click. Each app is built from the scripts in this repository and tested on real Windows and macOS machines by GitHub Actions on every change.

---

## Tools

| Tool | Platform | What it does |
|---|---|---|
| [**IntuneWin Packager**](windows/intunewin-gui) | Windows | One-click `.intunewin` packages for Intune: drop an installer (or right-click it) and get the package plus its install and uninstall commands. |
| [**Lenovo Warranty Checker**](windows/lenovo-warranty) | Windows | Paste or drop hundreds of Lenovo serials and see warranty status, end date, model, purchase year and age in a coloured table; export to Excel. |
| [**Mac IT Toolkit app**](macos/mac-it-toolkit-app) | macOS | One double-click app for the three macOS tools below, with a preview before anything changes. |
| [**Microsoft Defender Removal**](macos/defender-removal) | macOS | Removes Microsoft Defender for Endpoint with Microsoft's own uninstaller first, then cleans the leftovers. Other Microsoft apps are untouched. |
| [**AnyDesk Removal**](macos/anydesk-removal) | macOS | Removes AnyDesk, its background services and the settings of every user. MDM-friendly. |
| [**macOS Cache Cleaner**](macos/cache-cleaner) | macOS | Clears the user's app caches safely and shows how much space was freed. |

## Quick start

**macOS**

```bash
git clone https://github.com/mozalattar/it-automation-toolkit.git
cd it-automation-toolkit/macos/anydesk-removal
chmod +x uninstall_anydesk.sh
sudo ./uninstall_anydesk.sh --dry-run   # preview first
sudo ./uninstall_anydesk.sh             # then run it
```

**Windows (PowerShell)**

```powershell
git clone https://github.com/mozalattar/it-automation-toolkit.git
cd it-automation-toolkit\windows\lenovo-warranty
Copy-Item serials.example.txt serials.txt   # then add your serials
.\Run-WarrantyCheck.ps1
```

The apps above are on the [Releases](https://github.com/mozalattar/it-automation-toolkit/releases) page.

## Using them safely

- **Preview first.** The macOS scripts support `--dry-run`, which lists everything they would remove and changes nothing.
- **Test on one machine** before deploying through an MDM.
- **MDM deployments:** the removal scripts accept `--yes` (no prompts) and clean every user account when run as root, so they work as Intune or Jamf scripts.
- **Managed software:** if an MDM installed the app, remove its assignment and profiles in the MDM first, or the MDM will reinstall it.

## Repository layout

```
it-automation-toolkit/
├── macos/
│   ├── anydesk-removal/      uninstall_anydesk.sh
│   ├── cache-cleaner/        clear_caches.sh
│   ├── defender-removal/     uninstall_defender.sh
│   └── mac-it-toolkit-app/   Mac IT Toolkit app (AppleScript + build script)
├── windows/
│   ├── intunewin-gui/        IntuneWin Packager (IntuneWinAppUtilGUI.ps1)
│   └── lenovo-warranty/      Lenovo Warranty Checker (LenovoWarrantyGUI.ps1) and Run-WarrantyCheck.ps1
├── tests/                    Windows tests run by GitHub Actions
└── .github/workflows/        lint, Windows and macOS tests, release builds
```

Every push is checked automatically: **ShellCheck** and **PSScriptAnalyzer**, a real MSI packaged with Microsoft's tool on Windows, both Windows apps opened and used, and the macOS scripts dry-run on a real Mac.

## About the author

**Mohammed AlAttar** is an IT manager and systems engineer with 19+ years across fintech, media and enterprise IT in the UAE and abroad. He specialises in endpoint management (Microsoft Intune, macOS), Microsoft 365 and Azure, security operations and automation.

Certifications: CISM · PMP · ITIL 4 · AWS Solutions Architect – Associate · CompTIA Security+ · Microsoft 365 Endpoint Administrator · Azure Administrator · Apple Certified Support Professional · Google IT Support.
Education: Master's in Computer Security Engineering & Artificial Intelligence.

- Website: [mohammedalattarai.com](https://mohammedalattarai.com)
- LinkedIn: [Mohammed AlAttar](https://www.linkedin.com/in/mohammed-z-alattar/)
- Email: [mozalattar@gmail.com](mailto:mozalattar@gmail.com)

## Feedback and security

Found a bug or have an idea? [Open an issue](https://github.com/mozalattar/it-automation-toolkit/issues). For security problems, see [SECURITY.md](SECURITY.md).

## License

Free for personal and internal use; commercial use, redistribution and modified versions need written permission. See [LICENSE](LICENSE).

These scripts are provided as is, without warranty. They are not affiliated with or endorsed by Microsoft, Lenovo, AnyDesk Software GmbH or Apple.
