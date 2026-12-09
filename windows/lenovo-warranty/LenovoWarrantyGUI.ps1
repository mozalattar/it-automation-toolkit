<#
.SYNOPSIS
    Lenovo Warranty Checker: a window for checking the warranty of many Lenovo devices at once.

.DESCRIPTION
    Paste serial numbers, drop a .txt or .csv list on the window, or click "This PC". Press Check and the
    results fill a coloured table as they arrive: warranty status, days left, end date, model, purchase year
    and device age. Save the table as a CSV that opens straight in Excel.

    Lookups use the community Get-LenovoInfo script (PowerShell Gallery), which reads Lenovo's public
    warranty service. It is installed for the current user the first time, nothing else is needed.
    The window stays responsive while checking, and a check can be stopped at any time.

    Works as a .ps1 and compiled to an .exe with PS2EXE. Serial numbers or a list file given on the
    command line are loaded and checked straight away:
        LenovoWarrantyGUI.exe C:\Audit\serials.txt

.NOTES
    Author:   Mohammed AlAttar - https://github.com/mozalattar
    Version:  3.0.0
    Requires: Windows PowerShell 5.1 (recommended) or PowerShell 7 on Windows, internet access.
#>

$StartupItems = @($args | Where-Object { $_ })

if ([System.Threading.Thread]::CurrentThread.ApartmentState -ne 'STA' -and $PSCommandPath) {
    $relaunch = "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`""
    foreach ($item in $StartupItems) { $relaunch += " `"$item`"" }
    Start-Process -FilePath 'powershell.exe' -ArgumentList $relaunch
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
try {
    Add-Type -Namespace LenovoWarrantyGui -Name Native -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
    [void][LenovoWarrantyGui.Native]::SetProcessDPIAware()
} catch { Write-Verbose 'DPI awareness not available.' }

$AppTitle   = 'Lenovo Warranty Checker'
$AppVersion = '3.0.0'
$RepoUrl    = 'https://github.com/mozalattar/it-automation-toolkit'

# ==================== Helpers (no window needed) ====================

function Get-SerialFromText([string]$Text) {
    # Lenovo serials are 7 to 12 letters and digits with at least one digit (e.g. PF2ABCDE, MP1XYZ12).
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $list = New-Object System.Collections.Generic.List[string]
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line.Trim().StartsWith('#')) { continue }
        foreach ($m in [regex]::Matches($line.ToUpperInvariant(), '(?<![A-Z0-9])[A-Z0-9]{7,12}(?![A-Z0-9])')) {
            $s = $m.Value
            if ($s -match '\d' -and $s -match '[A-Z]' -and $seen.Add($s)) { $list.Add($s) }
        }
    }
    return $list.ToArray()
}

function Get-LocalSerial {
    try { return "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber)".Trim() } catch { return '' }
}

function ConvertTo-WarrantyRow([string]$Serial, $Info, [string]$ErrorText) {
    if ($ErrorText -or -not $Info) {
        # "Not found" = Lenovo has no record for that serial (typo, or not a Lenovo device); "Error" = the lookup failed
        return [PSCustomObject]@{ Serial = $Serial; Product = ''; Model = ''; Status = $(if ($ErrorText) { 'Error' } else { 'Not found' }); 'Days left' = ''; 'Warranty ends' = ''
                                  'Age (years)' = ''; 'Year purchased' = ''; 'Warranty type' = ''; Note = $(if ($ErrorText) { $ErrorText } else { 'Lenovo has no warranty record for this serial. Check it is typed correctly.' }) }
    }
    # Several warranty lines can exist (base, upgrades); keep the one that lasts longest
    $best = @($Info) | Sort-Object { $d = 0; [void][int]::TryParse("$($_.DaysLeft)", [ref]$d); $d } -Descending | Select-Object -First 1
    $days = 0; [void][int]::TryParse("$($best.DaysLeft)", [ref]$days)
    $years = 0.0; try { if ("$($best.YearsSinceBought)" -ne '') { $years = [double]$best.YearsSinceBought } } catch { $years = 0.0 }
    return [PSCustomObject]@{
        Serial            = $Serial
        Product           = "$($best.ProductName)"
        Model             = "$($best.Model)"
        Status            = $(if ("$($best.Status)") { "$($best.Status)" } elseif ($days -gt 0) { 'Active' } else { 'Expired' })
        'Days left'       = $days
        'Warranty ends'   = (Get-Date).Date.AddDays($days).ToString('yyyy-MM-dd')
        'Age (years)'     = [math]::Round($years, 1)
        'Year purchased'  = (Get-Date).AddDays(-$years * 365.25).Year
        'Warranty type'   = "$($best.Name) $($best.DeliveryType)".Trim()
        Note              = ''
    }
}

# Runs in a background runspace so the window never freezes
$Worker = {
    param($Sync, [string[]]$Serials, [string]$RowFunction)
    . ([scriptblock]::Create($RowFunction))
    $ProgressPreference = 'SilentlyContinue'
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $lookup = $null
        $installed = Get-InstalledScript -Name Get-LenovoInfo -ErrorAction SilentlyContinue
        if (-not $installed) {
            $Sync.Status = 'One-time setup: installing Get-LenovoInfo from the PowerShell Gallery...'
            if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue | Where-Object { $_.Version -ge [version]'2.8.5.201' })) {
                Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force | Out-Null
            }
            Install-Script -Name Get-LenovoInfo -Scope CurrentUser -Force -ErrorAction Stop
            $installed = Get-InstalledScript -Name Get-LenovoInfo -ErrorAction Stop
        }
        $lookup = Join-Path $installed.InstalledLocation 'Get-LenovoInfo.ps1'
        if (-not (Test-Path -LiteralPath $lookup)) { throw "Get-LenovoInfo.ps1 not found in $($installed.InstalledLocation)" }
    } catch {
        $Sync.Fatal = "Could not set up the warranty lookup: $($_.Exception.Message)"
        $Sync.Finished = $true
        return
    }
    for ($i = 0; $i -lt $Serials.Count; $i++) {
        if ($Sync.Cancel) { break }
        $sn = $Serials[$i]
        $Sync.Status = "Checking $sn ($($i + 1) of $($Serials.Count))..."
        try {
            $info = & $lookup -Serialnumber $sn -Brief -ErrorAction Stop
            $row = ConvertTo-WarrantyRow $sn $info ''
        } catch {
            $row = ConvertTo-WarrantyRow $sn $null $_.Exception.Message
        }
        [void]$Sync.Rows.Add($row)
        if ($i -lt $Serials.Count - 1) { Start-Sleep -Milliseconds 700 }
    }
    $Sync.Finished = $true
}

# ==================== Window ====================

$script:BaseFont = New-Object System.Drawing.Font('Segoe UI', 10)
$accent = [System.Drawing.Color]::FromArgb(0, 120, 212)
$muted  = [System.Drawing.Color]::FromArgb(96, 96, 96)
$green  = [System.Drawing.Color]::FromArgb(223, 246, 221)
$red    = [System.Drawing.Color]::FromArgb(253, 231, 233)
$amber  = [System.Drawing.Color]::FromArgb(255, 244, 206)

$form = New-Object System.Windows.Forms.Form
$form.Text = "$AppTitle $AppVersion"
$form.Font = $script:BaseFont
$form.AutoScaleMode = 'Dpi'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object System.Drawing.Size(1080, 680)
$form.MinimumSize = New-Object System.Drawing.Size(900, 560)
$form.BackColor = [System.Drawing.Color]::White
$form.AllowDrop = $true
try { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName) } catch { Write-Verbose 'No icon.' }

$intro = New-Object System.Windows.Forms.Label
$intro.Text = 'Serial numbers (paste, drop a .txt or .csv list, or click This PC):'
$intro.SetBounds(16, 14, 300, 44)
$form.Controls.Add($intro)

$serialBox = New-Object System.Windows.Forms.TextBox
$serialBox.Multiline = $true
$serialBox.ScrollBars = 'Vertical'
$serialBox.AcceptsReturn = $true
$serialBox.Font = New-Object System.Drawing.Font('Consolas', 10)
$serialBox.SetBounds(16, 60, 300, 420)
$serialBox.Anchor = 'Top, Bottom, Left'
$serialBox.AllowDrop = $true
$form.Controls.Add($serialBox)

$countLabel = New-Object System.Windows.Forms.Label
$countLabel.SetBounds(16, 484, 300, 22)
$countLabel.Anchor = 'Bottom, Left'
$countLabel.ForeColor = $muted
$countLabel.Text = '0 serial numbers'
$form.Controls.Add($countLabel)

$openList = New-Object System.Windows.Forms.Button
$openList.Text = 'Open list...'
$openList.SetBounds(16, 510, 96, 32)
$openList.Anchor = 'Bottom, Left'
$form.Controls.Add($openList)

$thisPc = New-Object System.Windows.Forms.Button
$thisPc.Text = 'This PC'
$thisPc.SetBounds(118, 510, 96, 32)
$thisPc.Anchor = 'Bottom, Left'
$form.Controls.Add($thisPc)

$clear = New-Object System.Windows.Forms.Button
$clear.Text = 'Clear'
$clear.SetBounds(220, 510, 96, 32)
$clear.Anchor = 'Bottom, Left'
$form.Controls.Add($clear)

$check = New-Object System.Windows.Forms.Button
$check.Text = 'Check warranty'
$check.SetBounds(16, 552, 300, 44)
$check.Anchor = 'Bottom, Left'
$check.BackColor = $accent
$check.ForeColor = [System.Drawing.Color]::White
$check.FlatStyle = 'Flat'
$check.FlatAppearance.BorderSize = 0
$check.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($check)

$status = New-Object System.Windows.Forms.Label
$status.SetBounds(332, 14, 732, 22)
$status.Anchor = 'Top, Left, Right'
$status.Text = 'Ready.'
$form.Controls.Add($status)

$summary = New-Object System.Windows.Forms.Label
$summary.SetBounds(332, 38, 560, 20)
$summary.Anchor = 'Top, Left, Right'
$summary.ForeColor = $muted
$form.Controls.Add($summary)

$progress = New-Object System.Windows.Forms.ProgressBar
$progress.SetBounds(900, 42, 164, 12)
$progress.Anchor = 'Top, Right'
$progress.Visible = $false
$form.Controls.Add($progress)

$grid = New-Object System.Windows.Forms.DataGridView
$grid.SetBounds(332, 60, 732, 482)
$grid.Anchor = 'Top, Bottom, Left, Right'
$grid.ReadOnly = $true
$grid.AllowUserToAddRows = $false
$grid.AllowUserToDeleteRows = $false
$grid.RowHeadersVisible = $false
$grid.SelectionMode = 'FullRowSelect'
$grid.AutoSizeColumnsMode = 'DisplayedCells'
$grid.BackgroundColor = [System.Drawing.Color]::White
$grid.BorderStyle = 'FixedSingle'
$grid.ClipboardCopyMode = 'EnableAlwaysIncludeHeaderText'
$grid.AllowDrop = $true
$Columns = @('Serial', 'Status', 'Days left', 'Warranty ends', 'Product', 'Model', 'Age (years)', 'Year purchased', 'Warranty type', 'Note')
foreach ($c in $Columns) { [void]$grid.Columns.Add($c, $c) }
$form.Controls.Add($grid)

$save = New-Object System.Windows.Forms.Button
$save.Text = 'Save as CSV (Excel)...'
$save.SetBounds(332, 552, 190, 34)
$save.Anchor = 'Bottom, Left'
$save.Enabled = $false
$form.Controls.Add($save)

$copy = New-Object System.Windows.Forms.Button
$copy.Text = 'Copy table'
$copy.SetBounds(528, 552, 120, 34)
$copy.Anchor = 'Bottom, Left'
$copy.Enabled = $false
$form.Controls.Add($copy)

$footer = New-Object System.Windows.Forms.LinkLabel
$footerPrefix = "$AppTitle $AppVersion  -  "
$footer.Text = $footerPrefix + 'github.com/mozalattar/it-automation-toolkit'
$footer.LinkArea = New-Object System.Windows.Forms.LinkArea($footerPrefix.Length, 43)
$footer.SetBounds(16, 652, 1048, 20)
$footer.Anchor = 'Bottom, Left, Right'
$footer.ForeColor = $muted
$form.Controls.Add($footer)

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 250

# ==================== Behaviour ====================

$script:Run = $null
$script:Results = New-Object System.Collections.Generic.List[object]

function Show-SerialCount {
    $n = @(Get-SerialFromText $serialBox.Text).Count
    $countLabel.Text = "$n serial number" + $(if ($n -eq 1) { '' } else { 's' })
}

function Add-SerialText([string]$Text) {
    $existing = @(Get-SerialFromText $serialBox.Text)
    $new = @(Get-SerialFromText $Text | Where-Object { $existing -notcontains $_ })
    if ($new.Count) {
        $joined = ($existing + $new) -join "`r`n"
        $serialBox.Text = $joined
    }
    Show-SerialCount
}

function Add-SerialFile([string[]]$Paths) {
    foreach ($p in $Paths) {
        if (Test-Path -LiteralPath $p -PathType Leaf) { Add-SerialText (Get-Content -LiteralPath $p -Raw) }
        else { Add-SerialText $p }
    }
}

function Add-GridRow($row) {
    $values = foreach ($c in $Columns) { $row.$c }
    $i = $grid.Rows.Add([object[]]$values)
    $color = switch ($row.Status) { 'Active' { $green } 'Expired' { $red } default { $amber } }
    $grid.Rows[$i].DefaultCellStyle.BackColor = $color
    $script:Results.Add($row)
}

function Show-Summary {
    $all = $script:Results
    $active = @($all | Where-Object Status -eq 'Active').Count
    $expired = @($all | Where-Object Status -eq 'Expired').Count
    $errors = @($all | Where-Object { $_.Status -eq 'Error' -or $_.Status -eq 'Not found' }).Count
    $ages = @($all | Where-Object { "$($_.'Age (years)')" -ne '' } | ForEach-Object { [double]$_.'Age (years)' })
    $avg = if ($ages.Count) { ' - average age {0:N1} years' -f (($ages | Measure-Object -Average).Average) } else { '' }
    $soon = @($all | Where-Object { $_.Status -eq 'Active' -and "$($_.'Days left')" -ne '' -and [int]$_.'Days left' -le 90 }).Count
    $soonText = if ($soon) { " - $soon ending within 90 days" } else { '' }
    $summary.Text = "Active $active - Expired $expired - Not found or failed $errors$avg$soonText"
}

function Complete-Check([string]$Message, [string]$Kind) {
    $timer.Stop()
    if ($script:Run) {
        try { $script:Run.PowerShell.Stop() } catch { Write-Verbose 'Already stopped.' }
        $script:Run.PowerShell.Dispose(); $script:Run.Runspace.Dispose()
        $script:Run = $null
    }
    $progress.Visible = $false
    $check.Text = 'Check warranty'
    $status.Text = $Message
    $status.ForeColor = if ($Kind -eq 'Error') { [System.Drawing.Color]::FromArgb(196, 43, 28) } else { [System.Drawing.Color]::FromArgb(16, 124, 16) }
    $save.Enabled = $copy.Enabled = ($script:Results.Count -gt 0)
    if ($script:Results.Count -gt 0) {
        # Keep a copy automatically, so nothing is lost if the window is closed
        try {
            $dir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Lenovo warranty'
            if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
            $auto = Join-Path $dir ('warranty-' + (Get-Date -Format 'yyyy-MM-dd-HHmm') + '.csv')
            $script:Results | Select-Object $Columns | Export-Csv -LiteralPath $auto -NoTypeInformation -Encoding UTF8
            $status.Text = "$Message Saved a copy to $auto"
        } catch { Write-Verbose 'Auto-save failed.' }
    }
}

function Invoke-Check {
    $serials = @(Get-SerialFromText $serialBox.Text)
    if ($serials.Count -eq 0) { $status.Text = 'Add at least one serial number first.'; return }
    $grid.Rows.Clear(); $script:Results.Clear(); $summary.Text = ''
    $sync = [hashtable]::Synchronized(@{ Rows = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList)); Status = 'Starting...'; Finished = $false; Cancel = $false; Fatal = '' })
    $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = 'STA'; $rs.Open()
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    $rowFunction = 'function ConvertTo-WarrantyRow {' + ${function:ConvertTo-WarrantyRow}.ToString() + '}'
    [void]$ps.AddScript($Worker).AddArgument($sync).AddArgument([string[]]$serials).AddArgument($rowFunction)
    $script:Run = @{ PowerShell = $ps; Runspace = $rs; Handle = $ps.BeginInvoke(); Sync = $sync; Total = $serials.Count; Shown = 0 }
    $progress.Maximum = $serials.Count; $progress.Value = 0; $progress.Visible = $true
    $check.Text = 'Stop'
    $status.ForeColor = $accent
    $timer.Start()
}

$timer.Add_Tick({
    $run = $script:Run
    if (-not $run) { $timer.Stop(); return }
    $sync = $run.Sync
    while ($run.Shown -lt $sync.Rows.Count) {
        Add-GridRow $sync.Rows[$run.Shown]
        $run.Shown++
        $progress.Value = [Math]::Min($run.Shown, $progress.Maximum)
    }
    $status.Text = $sync.Status
    Show-Summary
    if ($sync.Finished) {
        if ($sync.Fatal) { Complete-Check $sync.Fatal 'Error' }
        elseif ($sync.Cancel) { Complete-Check "Stopped after $($run.Shown) of $($run.Total)." 'Ok' }
        else { Complete-Check "Done: $($run.Total) checked." 'Ok' }
    }
})

$check.Add_Click({
    if ($script:Run) { $script:Run.Sync.Cancel = $true; $status.Text = 'Stopping after the current serial...'; return }
    Invoke-Check
})

$serialBox.Add_TextChanged({ Show-SerialCount })
$clear.Add_Click({ $serialBox.Clear(); Show-SerialCount })
$thisPc.Add_Click({
    $sn = Get-LocalSerial
    if ($sn) { Add-SerialText $sn; $status.Text = "Added this PC's serial: $sn" } else { $status.Text = "Could not read this PC's serial number." }
})
$openList.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = 'Serial lists (*.txt;*.csv)|*.txt;*.csv|All files (*.*)|*.*'
    $dlg.Multiselect = $true
    if ($dlg.ShowDialog($form) -eq 'OK') { Add-SerialFile $dlg.FileNames }
})

$onDragEnter = { if ($_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop) -or $_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::Text)) { $_.Effect = 'Copy' } else { $_.Effect = 'None' } }
$onDrop = {
    if ($_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) { Add-SerialFile @($_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop)) }
    else { Add-SerialText ([string]$_.Data.GetData([System.Windows.Forms.DataFormats]::Text)) }
}
foreach ($t in @($form, $serialBox, $grid)) { $t.Add_DragEnter($onDragEnter); $t.Add_DragDrop($onDrop) }

$save.Add_Click({
    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Filter = 'CSV (opens in Excel) (*.csv)|*.csv'
    $dlg.FileName = 'lenovo-warranty-' + (Get-Date -Format 'yyyy-MM-dd') + '.csv'
    if ($dlg.ShowDialog($form) -eq 'OK') {
        $script:Results | Select-Object $Columns | Export-Csv -LiteralPath $dlg.FileName -NoTypeInformation -Encoding UTF8
        $status.Text = "Saved: $($dlg.FileName)"
    }
})
$copy.Add_Click({
    $grid.SelectAll()
    $data = $grid.GetClipboardContent()
    if ($data) { [System.Windows.Forms.Clipboard]::SetDataObject($data); $status.Text = 'Table copied. Paste it into Excel or an email.' }
    $grid.ClearSelection()
})
$footer.Add_LinkClicked({ Start-Process $RepoUrl })

$form.Add_Shown({
    Show-SerialCount
    # Started with a list (command line or right-click): load it and check straight away
    if ($StartupItems.Count) { Add-SerialFile $StartupItems; Invoke-Check }
})
$form.Add_FormClosing({ if ($script:Run) { $script:Run.Sync.Cancel = $true; Complete-Check 'Closing.' 'Ok' } })

[void]$form.ShowDialog()
$form.Dispose()
