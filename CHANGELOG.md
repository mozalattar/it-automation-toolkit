# Changelog

## 3.0.0 (December 2026)

Every tool now comes as a ready-to-run app as well as a script.

### New: Lenovo Warranty Checker app (Windows)
- Paste serials, drop a .txt or .csv list, or click "This PC". Serials are picked out of any text and duplicates removed.
- Results fill a coloured table as they arrive (active, expired, not found), with end date, model, purchase year and age. The window never freezes and a check can be stopped.
- Summary with totals, average age and warranties ending within 90 days. Save as CSV for Excel or copy the table; a copy is saved automatically.
- `LenovoWarrantyChecker.exe` is built for every release. `Run-WarrantyCheck.ps1` stays for automation.

### New: Mac IT Toolkit app (macOS)
- One double-click app for Defender removal, AnyDesk removal and the cache cleaner. Shows a preview (dry run) before any change and asks for admin rights only when needed. `Mac-IT-Toolkit.zip` is built for every release.
- The macOS scripts are dry-run on a real Mac by GitHub Actions on every change.

### IntuneWin Packager (was IntuneWinAppUtil GUI): rebuilt as a one-click tool
- **Drop and done:** drop files or folders anywhere on the window and packaging starts at once. Several files are queued.
- **Right-click from Explorer:** one click adds "Send to > Intune package (.intunewin)". Files on the command line are packaged on start.
- **No fields to fill in:** the setup file is found inside a folder (PSADT, install.cmd, setup.exe, a single MSI); you are asked only when it is unclear.
- **Busy folders handled:** a setup file in Downloads or on the Desktop is packaged on its own instead of with the whole folder.
- **Named packages:** "<App> <Version>.intunewin", read from the installer.
- **Intune details:** name, version, publisher, install and uninstall commands, MSI product code and a detection hint, with copy buttons. Silent switches recognised for MSI, Inno Setup, NSIS, WiX bundles, InstallShield, Squirrel and PSAppDeployToolkit.
- **Microsoft's tool built in:** IntuneWinAppUtil.exe is fetched once from Microsoft's GitHub automatically on first start and its Microsoft signature is checked (Microsoft's licence does not allow shipping it inside the EXE). A copy next to the GUI is used if present.
- **No more freezing:** packaging runs in the background with a live log and timer. Settings are remembered.
- **Tested on Windows on every change:** GitHub Actions reads and packages a real MSI with Microsoft's tool, builds the EXE and opens the window.

## 2.0.1 (November 2026)
- The repository is renamed from `mozlattarscriptmaster` to **`it-automation-toolkit`**. Old links redirect automatically.
- New issue forms, social preview image and GitHub-hosted badges.

## 2.0.0 (November 2026)

A full clean-up of the repository.

### Repository
- New layout: `macos/` and `windows/`, with short folder names without spaces.
- New README with a tool overview, quick start and safety notes.
- One license and one security policy for the whole repository (the IntuneWinAppUtil GUI README wrongly said MIT).
- Automatic checks on every push: ShellCheck for Bash, PSScriptAnalyzer for PowerShell.
- The compiled `IntuneWinAppUtilGUI.exe` is no longer stored in the code. It is built automatically from the script and attached to each GitHub Release.
- Line endings fixed per platform (`.gitattributes`); personal input and output files ignored (`.gitignore`).

### Microsoft Defender Removal (macOS)
- **Fixed:** the script began with an empty line, so the `#!/bin/bash` line was ignored.
- **Fixed:** it deleted the whole `/Library/Application Support/Microsoft` folder and every `com.microsoft.*` preference, which broke Office, Teams, Edge and AutoUpdate. It now removes Defender files only.
- **Fixed:** Microsoft's own uninstaller now runs first. Before, its files were deleted before it could run.
- Removed `systemextensionsctl uninstall`, which only works with System Integrity Protection turned off.
- New: root check, `--dry-run`, `--yes`, `--no-restart`, MDM profile warning, log file at `/var/log/uninstall_defender.log`.

### AnyDesk Removal (macOS)
- Background services are now stopped properly before their files are removed.
- Cleans the settings of every user account, so it works when run by an MDM as root.
- Forgets the installer receipts.
- New: root check, `--dry-run`, `--yes`.

### macOS Cache Cleaner
- Shows the cache size before and after, and the largest caches.
- Refuses to run with `sudo`, which would have cleaned root's caches instead of yours.
- New: `--dry-run`, `--yes`, `--no-restart`; uses a normal macOS restart.

### IntuneWinAppUtil GUI (Windows)
- **Fixed:** folders with spaces broke the conversion, because the paths were not quoted.
- **Fixed:** the script no longer asks for administrator rights just to open its window.
- No more console window during conversion; the Convert button is disabled while it runs; the success message shows the package's location.
- Runs the Microsoft tool in quiet mode (`-q`) so it never waits on a hidden prompt.

### Lenovo Warranty Scanner (Windows)
- Paths are now parameters: `-SerialsFile`, `-OutputFile`, `-DelaySeconds`.
- Installs `Get-LenovoInfo` for the current user without needing administrator rights, and finds it straight away.
- Skips blank lines, `#` comments and duplicate serials; clear messages when the input file is missing.
- Adds a `DaysLeft` column and a short pause between lookups.
- The example serial file is now `serials.example.txt`, so your real list is never committed.

## 1.x (2025)
- First versions of the five scripts.
