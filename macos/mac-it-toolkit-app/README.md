# Mac IT Toolkit (app)

**One double-click app for the macOS tools in this repository**, for people who would rather not use Terminal:

- **Remove Microsoft Defender for Endpoint**: [details](../defender-removal)
- **Remove AnyDesk** (app, services and every user's settings): [details](../anydesk-removal)
- **Clear my app caches** to free disk space: [details](../cache-cleaner)

## How it works

1. Pick a task.
2. The app shows a **preview** of exactly what will be removed. Nothing has changed at this point.
3. Press **Run now**. macOS asks for an administrator password for the two removal tasks (the cache cleaner runs as you).
4. A summary is shown when it finishes.

The scripts are bundled inside the app (`Contents/Resources/scripts`), so it works offline and runs exactly the code in this repository.

## Download and first launch

1. Download **`Mac-IT-Toolkit.zip`** from the [latest release](https://github.com/mozalattar/it-automation-toolkit/releases/latest) and double-click it to unzip.
2. The app is not notarised by Apple, so the first time: **right-click the app > Open > Open**. On macOS 15 and later, if it is still blocked, go to **System Settings > Privacy & Security** and click **Open Anyway**.

## For MDM deployments

Deploy the plain scripts instead (Intune shell scripts, Jamf policies): they accept `--yes` for unattended runs. See each tool's page.

## Build it yourself (on a Mac)

```bash
./macos/mac-it-toolkit-app/build.sh
```

This compiles the AppleScript with `osacompile`, copies the scripts into the app and signs it ad hoc. The result is in `macos/mac-it-toolkit-app/build/`.
