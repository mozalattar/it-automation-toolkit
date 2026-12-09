# IntuneWin Packager (IntuneWinAppUtil GUI)

**One-click `.intunewin` packages for Microsoft Intune.** Drop an installer on the window and the package is built, named and ready to upload, with the install and uninstall commands written out for you.

It is a front end for Microsoft's own [Win32 Content Prep Tool](https://github.com/microsoft/Microsoft-Win32-Content-Prep-Tool) (`IntuneWinAppUtil.exe`), so the packages are exactly what Microsoft's tool produces.

![IntuneWin Packager after packaging 7-Zip](gui-interface.png)

## What it does for you

| Step | Before (IntuneWinAppUtil.exe on its own) | Now |
|---|---|---|
| Start | Type `-c`, `-s`, `-o` paths in a console | **Drop** a file or folder anywhere on the window, or right-click it in Explorer |
| Setup file | Pick it by hand | **Found automatically** in a folder (PSADT, `install.cmd`, `setup.exe`, a single MSI...); asks only when it is unclear |
| Busy folders | A setup file in Downloads packs the whole of Downloads | **Only the setup file** is packaged when it sits in Downloads, the Desktop or another busy folder |
| Output | `setup.intunewin` | **`<App> <Version>.intunewin`**, read from the installer |
| Intune details | Look them up | **Name, version, publisher, install and uninstall commands**, MSI product code and a detection hint, with copy buttons |
| Silent switches | Search the web | **Recognised** for MSI, Inno Setup, NSIS, WiX bundles, InstallShield, Squirrel and PSAppDeployToolkit |
| Several apps | One at a time | **Queue**: drop many files at once and they are packaged one after another |
| The tool itself | Download it separately | **Built in:** fetched once from Microsoft automatically, signature checked |
| While it runs | The window freezes | Runs in the background with a **live log** and timer |

Your choices (output folder and options) are remembered for next time.

## Get it

1. Download **`IntuneWinAppUtilGUI.exe`** from the [latest release](https://github.com/mozalattar/it-automation-toolkit/releases/latest).
2. Double-click it. That's all.

Nothing else to download. Microsoft's packaging tool (`IntuneWinAppUtil.exe`) is built in: the first time the app opens it fetches the tool (60 KB) straight from [Microsoft's official repository](https://github.com/microsoft/Microsoft-Win32-Content-Prep-Tool), checks that it is signed by Microsoft, and keeps it in `%LOCALAPPDATA%\IntuneWinAppUtilGUI`. If you already have `IntuneWinAppUtil.exe` next to the GUI, that copy is used instead (handy on machines without internet).

> Why not inside the EXE? Microsoft's licence for the Win32 Content Prep Tool does not allow it to be republished, so the app gets it from Microsoft for you instead.

## Use it

- **Drop** one or more setup files (`.msi .exe .cmd .bat .ps1`) or app folders on the window. Packaging starts straight away.
- Or **click** the drop area to browse, or use **Pick a folder instead**.
- The package is saved to **Desktop\IntuneWin packages** (change it with **Change...**, or drop a folder on the box).
- Copy the **install** and **uninstall** commands into the Win32 app in Intune.

### One click from Explorer

Click **Add to right-click menu (Send to)** once. After that, right-click any installer or app folder and choose **Send to > Intune package (.intunewin)**. On Windows 11 it is under **Show more options**.

### Command line

Anything you pass on the command line is packaged as soon as the window opens:

```powershell
IntuneWinAppUtilGUI.exe "C:\Installers\7z2409-x64.msi" "C:\Apps\Contoso Agent"
```

## Run the script instead of the EXE

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\IntuneWinAppUtilGUI.ps1
```

Windows PowerShell 5.1 is recommended. The script relaunches itself in the right mode if needed.

## Good to know

- An **EXE installer's silent switch** is shown when the installer type is recognised. For other EXEs, use the vendor's documented switch.
- The **uninstall command** is filled in for MSI and PSAppDeployToolkit packages. For EXE installers, take it from the app's uninstall entry in the registry.
- Packages are tested on every change: GitHub Actions packages a real MSI with Microsoft's tool on Windows and opens the window (see `tests/`).

## Building the EXE yourself

The EXE is built automatically for every release. To build it locally with [PS2EXE](https://github.com/MScholtes/PS2EXE):

```powershell
Install-Module ps2exe -Scope CurrentUser
Invoke-ps2exe .\IntuneWinAppUtilGUI.ps1 .\IntuneWinAppUtilGUI.exe -noConsole -STA
```

## License and disclaimer

See the [LICENSE](../../LICENSE) in the repository root. This project is not affiliated with or endorsed by Microsoft.

## Contact

- **Mohammed AlAttar**: [mozalattar@gmail.com](mailto:mozalattar@gmail.com) · [LinkedIn](https://www.linkedin.com/in/mohammed-z-alattar/) · [mohammedalattarai.com](https://mohammedalattarai.com)
