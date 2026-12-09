# Lenovo Warranty Checker

**Check the warranty of hundreds of Lenovo devices in one go.** Paste the serial numbers (or drop a list), press **Check warranty**, and watch a coloured table fill in: status, days left, end date, model, purchase year and device age. Export it to Excel for your asset register or audit.

Built for enterprise asset management and audit readiness, and used on 750+ devices during an IT General Controls review.

![Lenovo Warranty Checker](lenovo-gui.png)

## The app (Windows)

1. Download **`LenovoWarrantyChecker.exe`** from the [latest release](https://github.com/mozalattar/it-automation-toolkit/releases/latest) and double-click it.
2. Add serial numbers in any of these ways:
   - paste them (one per line, or straight from an Excel column or an email)
   - drop a `.txt` or `.csv` file on the window, or use **Open list...** (serials are picked out automatically, duplicates removed)
   - click **This PC** to add the computer you are on
3. Press **Check warranty**. Results appear as they arrive: green = active, red = expired, yellow = not found or failed. **Stop** at any time.
4. **Save as CSV (Excel)** or **Copy table** to paste into Excel or an email. A copy is also saved automatically to `Documents\Lenovo warranty`.

The summary line shows totals, the average device age and how many warranties end within 90 days.

Starting the app with a list checks it straight away: `LenovoWarrantyChecker.exe C:\Audit\serials.txt`

The first check installs the community **Get-LenovoInfo** script from the PowerShell Gallery for your user (no admin rights). It reads Lenovo's public warranty service; this project is not affiliated with Lenovo.

## The script (for automation)

The original command-line script, `Run-WarrantyCheck.ps1`, is still here for scheduled tasks and automation. It reads `serials.txt` and writes `warranty_results.csv`.

### What the script does

- Loads a list of serial numbers from a text file (`serials.txt`)
- Queries the **Lenovo Warranty API** for each serial
- Returns:
  - ✅ Purchase year
  - ✅ Device age in years
  - ✅ Warranty status (Active / Expired / Unknown)
  - ✅ Model name
- Exports results to a structured CSV (`warranty_results.csv`)
- Progress shown in real-time with color-coded output

---

## Requirements

- Windows PowerShell 5.1+ or PowerShell 7+
- Internet access (queries Lenovo's warranty API)
- PowerShell Gallery access (to install `Get-LenovoInfo`)
- A `serials.txt` file with one serial number per line

---

## Usage

### Step 1 — Required script (installed automatically)

The first run installs `Get-LenovoInfo` from the PowerShell Gallery for your user account; no administrator rights needed. To install it yourself beforehand:

```powershell
Install-Script -Name Get-LenovoInfo -Scope CurrentUser
```

---

### Step 2 — Set execution policy

```powershell
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process -Force
```

> This allows the script to run in the current PowerShell session without changing your system-wide policy.

---

### Step 3 — Prepare your serial list

Navigate to the script folder:

```powershell
cd C:\LenovoWarrantyScanner
```

Copy the example file, then add your Lenovo serial numbers to `serials.txt`, one per line (blank lines, duplicates and lines starting with `#` are skipped):

```powershell
Copy-Item serials.example.txt serials.txt
```


```
PFXXXXXX
LRXXXXXX
MPXXXXXX
```

> Supports all Lenovo serial formats (ThinkPad, ThinkBook, Legion, IdeaPad, LOQ, etc.)

---

### Step 4 — Run the script

```powershell
.\Run-WarrantyCheck.ps1
```

Optional parameters:

```powershell
.\Run-WarrantyCheck.ps1 -SerialsFile C:\Audit\serials.txt -OutputFile C:\Audit\results.csv -DelaySeconds 2
```

---

### Step 5 — Sample Output

```
Loaded 500 serials from serials.txt

  [  1/500]  2ZXXXXX                 Age: 0 yrs  Purchased: 2026
  [ 11/500]  PFXXXXX     Expired     Age: 7.1 yrs  Purchased: 2019  E590
  [ 23/500]  PFXXXXX     Expired     Age: 2.6 yrs  Purchased: 2023  E16 Gen 1
  [ 95/500]  PFXXXXX     Active      Age: 2 yrs   Purchased: 2024  E16 Gen 1
  [120/500]  PFXXXXX     Active      Age: 1.2 yrs Purchased: 2025  E16 Gen 2
```

---

### Step 6 — CSV Output

Results are automatically saved to `warranty_results.csv` in the same folder:

| Serial | Status | Year Purchased | Laptop Age (Yrs) | Model |
|--------|--------|----------------|------------------|-------|
| PFXXXXX | Expired | 2019 | 7.1 | ThinkPad E590 |
| PFXXXXX | Active  | 2024 | 2.0 | ThinkPad E16 Gen 1 |
| PFXXXXX | Active  | 2025 | 1.2 | ThinkPad E16 Gen 2 |

---

## File Structure

```
C:\LenovoWarrantyScanner\
├── Run-WarrantyCheck.ps1       # Main warranty lookup script
├── serials.example.txt         # Example input: copy to serials.txt
├── serials.txt                 # Your serial numbers (not committed to Git)
└── warranty_results.csv        # Output — auto-generated after run
```

---

## Use Case — IT Asset Audit

This tool was purpose-built to support IT General Control Reviews and asset audits covering:

| Scope | Coverage |
|-------|----------|
| Asset Inventory | Serial, model, purchase year |
| Asset Classification | Device age, warranty status |
| Asset Acquisition | Year purchased from Lenovo API |
| Asset Deployment | Laptop age calculation |
| Asset Maintenance | Warranty active / expired status |

750+ Lenovo devices processed in a single run. Results cross-validated against terminal output with **zero errors**.

---

## Supported Lenovo Series

| Series | Examples |
|--------|---------|
| ThinkPad E Series | E590, E15 Gen 2/4, E16 Gen 1/2/3 |
| ThinkPad T Series | T14 Gen 4/6, T15 Gen 2, T16 Gen 2 |
| ThinkPad X Series | X1 Carbon, X270, X13 Gen 5 |
| ThinkPad P Series | P14s Gen 5, P16s Gen 3/4, P16v Gen 2 |
| ThinkBook | ThinkBook 15, ThinkBook 16 G8 |
| Legion | Legion 5, Legion 9, Legion Pro 5/7 |
| LOQ | LOQ 15IRX9, LOQ 15IRX10 |
| IdeaPad | IdeaPad 5 2-in-1 |
| Yoga | Yoga Slim 7, Yoga Pro 7 |
| V Series | Lenovo V15 G4 |
| L Series | L14 Gen 4/6 |
| E Series (Commercial) | E14, E15, E16 |

---

## Notes

- Serials with spaces (e.g. `PFXXX XX`) are handled automatically — the script removes all spaces before querying
- Duplicate serials in the input list are checked only once
- Devices with no Lenovo warranty record return `Age: 0 yrs  Purchased: 2026` — these require manual verification
- Non-Lenovo serials (HP, Dell, Mac, etc.) return no data and are safely skipped

---

## Author

Built by **Mohammed AlAttar**, IT manager and systems engineer with 19+ years of IT experience. More about the author, other tools and contact details in the [main README](../../README.md#about-the-author).

---
Part of [IT Automation Toolkit](../../README.md) · See the [LICENSE](../../LICENSE)
