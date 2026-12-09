<#
.SYNOPSIS
    IntuneWin Packager: one-click graphical front end for Microsoft's Win32 Content Prep Tool
    (IntuneWinAppUtil.exe).

.DESCRIPTION
    Drop a setup file (or a folder, or several at once) on the window and the .intunewin package is
    built straight away. No other fields to fill in:
      - the setup file is found automatically inside a dropped folder (PSADT, install.cmd, setup.exe, one MSI...)
      - a setup file sitting in a busy folder such as Downloads is packaged on its own, not with the whole folder
      - the package is named "<App> <Version>.intunewin"
      - the install and uninstall commands for Intune are written out for you (MSI product code included)
      - IntuneWinAppUtil.exe is downloaded from Microsoft's official GitHub repository if it is missing,
        and its Microsoft signature is checked before use
      - packaging runs in the background with a live log, several files are queued one after another
      - "Add to right-click menu" puts the packager under Send to, so a right-click on any installer packages it

    Works as a .ps1 and when compiled to an .exe with PS2EXE. Files or folders given on the command line
    are packaged as soon as the window opens:
        IntuneWinAppUtilGUI.exe "C:\Installers\7z2409-x64.msi"

.NOTES
    Author:   Mohammed AlAttar - https://github.com/mozalattar
    Version:  3.0.0
    Requires: Windows PowerShell 5.1 (recommended) or PowerShell 7 on Windows.
#>

$StartupItems = @($args | Where-Object { $_ })
$SelfScript = $PSCommandPath

# --- WinForms needs a single-threaded apartment (STA) ---
# A compiled PS2EXE build already runs in STA; only a .ps1 started from an MTA host is relaunched.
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
    Add-Type -Namespace IntuneWinGui -Name Native -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
    [void][IntuneWinGui.Native]::SetProcessDPIAware()
} catch { Write-Verbose 'DPI awareness not available.' }

$AppTitle   = 'IntuneWin Packager'
$AppVersion = '3.0.0'
$RepoUrl    = 'https://github.com/mozalattar/it-automation-toolkit'
$ToolUrl    = 'https://raw.githubusercontent.com/microsoft/Microsoft-Win32-Content-Prep-Tool/master/IntuneWinAppUtil.exe'
$DataDir    = Join-Path $env:APPDATA 'IntuneWinAppUtilGUI'
$ToolCache  = Join-Path $env:LOCALAPPDATA 'IntuneWinAppUtilGUI'
$WorkRoot   = Join-Path $env:TEMP 'IntuneWinAppUtilGUI'
$SettingsFile = Join-Path $DataDir 'settings.json'
$SetupExtensions = @('.msi', '.exe', '.cmd', '.bat', '.ps1')

# ==================== Helpers ====================

function Get-BaseDir {
    # Compiled with PS2EXE: the folder of the running EXE. As a script: the script's folder.
    try {
        $exePath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $leaf = [System.IO.Path]::GetFileName($exePath)
        if ($exePath -and $leaf -notin @('powershell.exe', 'pwsh.exe', 'powershell_ise.exe')) { return (Split-Path -Parent $exePath) }
    } catch { Write-Verbose 'Process path not available.' }
    if ($PSScriptRoot) { return $PSScriptRoot }
    return (Get-Location).Path
}

function Test-CompiledExe {
    try {
        $leaf = [System.IO.Path]::GetFileName([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
        return ($leaf -notin @('powershell.exe', 'pwsh.exe', 'powershell_ise.exe'))
    } catch { return $false }
}

function Read-AppSetting {
    $desktop = [Environment]::GetFolderPath('Desktop')
    if (-not $desktop) { $desktop = $env:USERPROFILE }
    $defaults = [ordered]@{
        OutputFolder   = (Join-Path $desktop 'IntuneWin packages')
        RenameOutput   = $true
        OpenWhenDone   = $true
        StartOnDrop    = $true
        IsolateSetup   = $true
    }
    if (Test-Path -LiteralPath $SettingsFile) {
        try {
            $saved = Get-Content -LiteralPath $SettingsFile -Raw | ConvertFrom-Json
            foreach ($key in @($defaults.Keys)) {
                if ($null -ne $saved.$key -and "$($saved.$key)" -ne '') { $defaults[$key] = $saved.$key }
            }
        } catch { Write-Verbose 'Settings file unreadable; using defaults.' }
    }
    return $defaults
}

function Save-AppSetting {
    try {
        if (-not (Test-Path -LiteralPath $DataDir)) { [void](New-Item -ItemType Directory -Path $DataDir -Force) }
        $script:Settings | ConvertTo-Json | Set-Content -LiteralPath $SettingsFile -Encoding UTF8
    } catch { Write-Verbose 'Could not save settings.' }
}

function Test-MicrosoftSigned([string]$Path) {
    try {
        $sig = Get-AuthenticodeSignature -LiteralPath $Path
        return ($sig.Status -eq 'Valid' -and $sig.SignerCertificate.Subject -match 'O=Microsoft Corporation')
    } catch { return $false }
}

function Find-IntuneUtil {
    foreach ($dir in @((Get-BaseDir), $ToolCache)) {
        if (-not $dir) { continue }
        $candidate = Join-Path $dir 'IntuneWinAppUtil.exe'
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    $onPath = Get-Command 'IntuneWinAppUtil.exe' -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    return $null
}

function Install-IntuneUtil {
    # Built in: Microsoft's licence does not allow IntuneWinAppUtil.exe to be shipped inside this app, so the
    # app fetches it once from Microsoft's official GitHub repository into %LOCALAPPDATA%\IntuneWinAppUtilGUI,
    # checks its Microsoft signature, and reuses it from then on. Nothing for the user to do.
    if ($script:Status) { Show-Status "Getting Microsoft's packaging tool (one time, 60 KB)..." 'Busy'; $script:Form.Refresh() }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        if (-not (Test-Path -LiteralPath $ToolCache)) { [void](New-Item -ItemType Directory -Path $ToolCache -Force) }
        $temp = Join-Path $ToolCache ('download-' + [guid]::NewGuid().ToString('N') + '.exe')
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $ToolUrl -OutFile $temp -UseBasicParsing
        if (-not (Test-MicrosoftSigned $temp)) {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
            throw 'The downloaded file is not signed by Microsoft, so it was deleted.'
        }
        $final = Join-Path $ToolCache 'IntuneWinAppUtil.exe'
        Move-Item -LiteralPath $temp -Destination $final -Force
        if ($script:Status) { Show-Status "Microsoft's packaging tool is ready." 'Ok' }
        return $final
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Could not get Microsoft's packaging tool (IntuneWinAppUtil.exe):`n$($_.Exception.Message)`n`n" +
            "Download it yourself from https://github.com/microsoft/Microsoft-Win32-Content-Prep-Tool and put it next to this app.",
            $AppTitle, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
        return $null
    }
}

function Get-MsiProperty([string]$Path, [string[]]$Names) {
    $result = @{}
    $installer = $null; $database = $null
    try {
        $installer = New-Object -ComObject WindowsInstaller.Installer
        $database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($Path, 0))
        foreach ($name in $Names) {
            $view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @("SELECT Value FROM Property WHERE Property = '$name'"))
            $view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
            $record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
            if ($record) { $result[$name] = $record.GetType().InvokeMember('StringData', 'GetProperty', $null, $record, @(1)) }
            $view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null)
            [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($view)
        }
    } catch { Write-Verbose "MSI properties unreadable: $($_.Exception.Message)" }
    finally {
        if ($database) { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($database) }
        if ($installer) { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($installer) }
    }
    return $result
}

function Get-InstallerFamily([string]$Path) {
    # Reads the start of an EXE to recognise common installer builders and their silent switches.
    try {
        $stream = [System.IO.File]::OpenRead($Path)
        try {
            $buffer = New-Object byte[] ([Math]::Min($stream.Length, 6MB))
            [void]$stream.Read($buffer, 0, $buffer.Length)
        } finally { $stream.Dispose() }
        $text = [System.Text.Encoding]::ASCII.GetString($buffer)
        if ($text -match 'Inno Setup')                  { return @{ Name = 'Inno Setup';   Silent = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' } }
        if ($text -match 'Nullsoft|NSIS Error')         { return @{ Name = 'NSIS';         Silent = '/S' } }
        if ($text -match '\.wixburn|WixBundle')         { return @{ Name = 'WiX bundle';   Silent = '/quiet /norestart' } }
        if ($text -match 'InstallShield')               { return @{ Name = 'InstallShield'; Silent = '/s /v"/qn"' } }
        if ($text -match 'SquirrelSetup|Squirrel\.Windows') { return @{ Name = 'Squirrel';  Silent = '--silent' } }
    } catch { Write-Verbose 'Installer type not readable.' }
    return $null
}

function Get-SetupInfo([string]$SetupPath) {
    $leaf = Split-Path -Leaf $SetupPath
    $ext  = [System.IO.Path]::GetExtension($SetupPath).ToLowerInvariant()
    $info = [ordered]@{ Name = [System.IO.Path]::GetFileNameWithoutExtension($SetupPath); Version = ''; Publisher = ''; Type = ''
                        ProductCode = ''; Install = ''; Uninstall = ''; Detection = '' }
    switch ($ext) {
        '.msi' {
            $p = Get-MsiProperty $SetupPath @('ProductName', 'ProductVersion', 'Manufacturer', 'ProductCode')
            if ($p.ProductName) { $info.Name = $p.ProductName }
            $info.Version = "$($p.ProductVersion)"; $info.Publisher = "$($p.Manufacturer)"; $info.ProductCode = "$($p.ProductCode)"
            $info.Type = 'MSI'
            $info.Install = "msiexec /i `"$leaf`" /qn /norestart"
            if ($info.ProductCode) {
                $info.Uninstall = "msiexec /x $($info.ProductCode) /qn /norestart"
                $info.Detection = "MSI product code $($info.ProductCode)" + $(if ($info.Version) { " (version $($info.Version) or later)" } else { '' })
            }
        }
        '.exe' {
            $vi = (Get-Item -LiteralPath $SetupPath).VersionInfo
            $productName = ("$($vi.ProductName)" -replace '[\u00AE\u2122\u00A9]', '').Trim()
            if ($productName) { $info.Name = $productName }
            # Keep the plain number (1.2.3.4) when vendors add build text to the version
            foreach ($v in @($vi.ProductVersion, $vi.FileVersion)) {
                if ("$v" -match '^\s*(\d+(\.\d+){0,3})') { $info.Version = $Matches[1]; break }
            }
            $info.Publisher = "$($vi.CompanyName)".Trim()
            if ($leaf -match '^(Deploy-Application|Invoke-AppDeployToolkit)\.exe$') {
                $info.Type = 'PSAppDeployToolkit'
                $info.Install = "$leaf -DeploymentType Install -DeployMode Silent"
                $info.Uninstall = "$leaf -DeploymentType Uninstall -DeployMode Silent"
                $folderName = Split-Path -Leaf (Split-Path -Parent $SetupPath)
                if ($folderName) { $info.Name = $folderName }
            } else {
                $family = Get-InstallerFamily $SetupPath
                if ($family) {
                    $info.Type = "$($family.Name) installer"
                    $info.Install = "`"$leaf`" $($family.Silent)"
                } else {
                    $info.Type = 'EXE installer'
                    $info.Install = "`"$leaf`"  (add the vendor's silent switch)"
                }
                $info.Uninstall = 'Use the app''s uninstall command from the registry (Apps & features)'
            }
            $info.Detection = 'File or registry rule for the installed app' + $(if ($info.Version) { " (version $($info.Version))" } else { '' })
        }
        '.ps1' {
            $info.Type = 'PowerShell script'
            $info.Install = "powershell.exe -ExecutionPolicy Bypass -NoProfile -File .\$leaf"
        }
        default {
            $info.Type = 'Batch script'
            $info.Install = $leaf
        }
    }
    return $info
}

function Find-SetupInFolder([string]$Folder) {
    $files = @(Get-ChildItem -LiteralPath $Folder -File -ErrorAction SilentlyContinue | Where-Object { $SetupExtensions -contains $_.Extension.ToLowerInvariant() })
    if ($files.Count -eq 0) { return $null }
    if ($files.Count -eq 1) { return $files[0].FullName }
    foreach ($preferred in @('Invoke-AppDeployToolkit.exe', 'Deploy-Application.exe', 'install.cmd', 'install.bat', 'install.ps1', 'setup.exe', 'setup.msi')) {
        $hit = $files | Where-Object { $_.Name -ieq $preferred } | Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }
    $msis = @($files | Where-Object { $_.Extension -ieq '.msi' })
    if ($msis.Count -eq 1) { return $msis[0].FullName }
    return (Show-SetupPicker $Folder $files)
}

function Show-SetupPicker([string]$Folder, $Files) {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Which file installs the app?'
    $dlg.Font = $script:BaseFont
    $dlg.StartPosition = 'CenterParent'; $dlg.FormBorderStyle = 'FixedDialog'; $dlg.MinimizeBox = $false; $dlg.MaximizeBox = $false
    $dlg.ClientSize = New-Object System.Drawing.Size(460, 300)
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = "Several setup files were found in`n$Folder"; $lbl.SetBounds(12, 10, 436, 40)
    $list = New-Object System.Windows.Forms.ListBox
    $list.SetBounds(12, 54, 436, 190)
    foreach ($f in $Files) { [void]$list.Items.Add($f.Name) }
    $list.SelectedIndex = 0
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Use this file'; $ok.SetBounds(238, 256, 110, 32); $ok.DialogResult = 'OK'
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancel'; $cancel.SetBounds(356, 256, 92, 32); $cancel.DialogResult = 'Cancel'
    $list.Add_DoubleClick({ $dlg.DialogResult = 'OK'; $dlg.Close() })
    $dlg.Controls.AddRange(@($lbl, $list, $ok, $cancel))
    $dlg.AcceptButton = $ok; $dlg.CancelButton = $cancel
    $picked = $null
    if ($dlg.ShowDialog($script:Form) -eq 'OK' -and $list.SelectedItem) { $picked = Join-Path $Folder $list.SelectedItem }
    $dlg.Dispose()
    return $picked
}

function Test-BusyFolder([string]$Folder) {
    # Packaging a setup file from Downloads or the Desktop would pull every other file into the package.
    $busy = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'),
              (Join-Path $env:USERPROFILE 'Downloads'), $env:USERPROFILE, $env:TEMP) | ForEach-Object { "$_".TrimEnd('\') }
    if ($busy -contains $Folder.TrimEnd('\')) { return $true }
    if ($Folder -match '^[A-Za-z]:\\?$') { return $true }
    $count = @(Get-ChildItem -LiteralPath $Folder -Force -ErrorAction SilentlyContinue | Select-Object -First 61).Count
    return ($count -gt 60)
}

function Get-ToolArgument([string]$Source, [string]$SetupLeaf, [string]$Output) {
    # Each path is quoted so folders with spaces work; a trailing backslash would escape the closing quote
    return ('-c "{0}" -s "{1}" -o "{2}" -q' -f $Source.TrimEnd('\'), $SetupLeaf, $Output.TrimEnd('\'))
}

function Get-ToolCommandLine([string]$Tool, [string]$ToolArgs, [string]$LogFile) {
    # cmd.exe runs the tool hidden and writes its console output to a log the window reads live
    return ('/d /s /c ""{0}" {1} > "{2}" 2>&1"' -f $Tool, $ToolArgs, $LogFile)
}

# ==================== Queue ====================

$script:Queue   = New-Object System.Collections.ArrayList
$script:Current = $null
$script:Done    = 0
$script:Failed  = 0

function Add-PackageJob([string]$Path) {
    $Path = $Path.Trim().Trim('"')
    if (-not (Test-Path -LiteralPath $Path)) { Add-LogLine "Not found: $Path"; return }
    $item = Get-Item -LiteralPath $Path
    if ($item.PSIsContainer) {
        $setup = Find-SetupInFolder $item.FullName
        if (-not $setup) { Add-LogLine "No setup file (.msi .exe .cmd .bat .ps1) in: $($item.FullName)"; return }
        $job = @{ Source = $item.FullName.TrimEnd('\'); Setup = $setup; Isolate = $false }
    } else {
        if ($SetupExtensions -notcontains $item.Extension.ToLowerInvariant()) { Add-LogLine "Skipped (not a setup file): $($item.Name)"; return }
        $parent = $item.DirectoryName.TrimEnd('\')
        $job = @{ Source = $parent; Setup = $item.FullName; Isolate = ([bool]$script:Settings.IsolateSetup -and (Test-BusyFolder $parent)) }
    }
    [void]$script:Queue.Add($job)
    Show-QueueState
}

function Invoke-NextJob {
    if ($script:Current -or $script:Queue.Count -eq 0) { return }
    if (-not $script:IntuneUtil) {
        $script:IntuneUtil = Find-IntuneUtil
        if (-not $script:IntuneUtil) { $script:IntuneUtil = Install-IntuneUtil }
        if (-not $script:IntuneUtil) { $script:Queue.Clear(); Show-QueueState; Show-Status 'IntuneWinAppUtil.exe is needed to build packages.' 'Error'; return }
    }
    $job = $script:Queue[0]; $script:Queue.RemoveAt(0)
    $script:Current = $job
    $setupLeaf = Split-Path -Leaf $job.Setup
    $job.Info = Get-SetupInfo $job.Setup
    $job.Output = "$($script:Settings.OutputFolder)".TrimEnd('\')
    $job.Started = Get-Date
    try {
        if (-not (Test-Path -LiteralPath $job.Output)) { [void](New-Item -ItemType Directory -Path $job.Output -Force) }
        $job.Work = Join-Path $WorkRoot ([guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $job.Work -Force)
        $job.RawOut = Join-Path $job.Work 'out'
        [void](New-Item -ItemType Directory -Path $job.RawOut -Force)
        if ($job.Isolate) {
            Show-Status "Copying $setupLeaf on its own (it sits in a busy folder)..." 'Busy'
            $script:Form.Refresh()
            $stage = Join-Path $job.Work 'source'
            [void](New-Item -ItemType Directory -Path $stage -Force)
            Copy-Item -LiteralPath $job.Setup -Destination $stage -Force
            $job.Source = $stage
        }
        $job.Log = Join-Path $job.Work 'tool.log'
        $toolArgs = Get-ToolArgument $job.Source $setupLeaf $job.RawOut
        $cmdLine = Get-ToolCommandLine $script:IntuneUtil $toolArgs $job.Log
        Add-LogLine ''
        Add-LogLine "=== $($job.Info.Name) $($job.Info.Version) ==="
        Add-LogLine "IntuneWinAppUtil.exe $toolArgs"
        $job.Process = Start-Process -FilePath "$env:ComSpec" -ArgumentList $cmdLine -WindowStyle Hidden -PassThru
        $null = $job.Process.Handle   # keeps the handle so the exit code can be read later
        $job.LogPos = 0
        Show-Status "Packaging $($job.Info.Name)..." 'Busy'
        $script:Progress.Style = 'Marquee'
        $script:Progress.Visible = $true
        $script:Timer.Start()
    } catch {
        Complete-Job $false $_.Exception.Message
    }
}

function Read-NewLogText($job) {
    if (-not $job.Log -or -not (Test-Path -LiteralPath $job.Log)) { return }
    try {
        $fs = New-Object System.IO.FileStream($job.Log, 'Open', 'Read', 'ReadWrite')
        try {
            if ($fs.Length -le $job.LogPos) { return }
            [void]$fs.Seek($job.LogPos, 'Begin')
            $reader = New-Object System.IO.StreamReader($fs)
            $text = $reader.ReadToEnd()
            $job.LogPos = $fs.Length
        } finally { $fs.Dispose() }
        foreach ($line in ($text -split "`r?`n")) { if ($line.Trim()) { Add-LogLine $line.TrimEnd() } }
    } catch { Write-Verbose 'Log busy; will read again.' }
}

function Complete-Job([bool]$Success, [string]$Message) {
    $job = $script:Current
    $script:Timer.Stop()
    if ($Success) {
        $raw = Join-Path $job.RawOut ([System.IO.Path]::GetFileNameWithoutExtension((Split-Path -Leaf $job.Setup)) + '.intunewin')
        $name = [System.IO.Path]::GetFileName($raw)
        if ($script:Settings.RenameOutput -and $job.Info.Name) {
            $nice = "$($job.Info.Name)".Trim()
            # Add the version unless the name already carries it ("7-Zip 24.09 (x64 edition)")
            $shortVersion = ("$($job.Info.Version)" -split '\.')[0..1] -join '.'
            if ($job.Info.Version -and $nice -notmatch [regex]::Escape($shortVersion)) { $nice = "$nice $($job.Info.Version)" }
            foreach ($c in [System.IO.Path]::GetInvalidFileNameChars()) { $nice = $nice.Replace([string]$c, '') }
            if ($nice) { $name = "$nice.intunewin" }
        }
        $final = Join-Path $job.Output $name
        try {
            Move-Item -LiteralPath $raw -Destination $final -Force
            $job.Final = $final
            $script:Done++
            $size = '{0:N1} MB' -f ((Get-Item -LiteralPath $final).Length / 1MB)
            $secs = [int]((Get-Date) - $job.Started).TotalSeconds
            Add-LogLine "Saved: $final ($size, $secs s)"
            Show-Result $job $size
        } catch { $Success = $false; $Message = "Package built but could not be saved: $($_.Exception.Message)" }
    }
    if (-not $Success) {
        $script:Failed++
        Add-LogLine "FAILED: $Message"
        $script:ShowLog.Checked = $true
    }
    if ($job.Work) { Remove-Item -LiteralPath $job.Work -Recurse -Force -ErrorAction SilentlyContinue }
    $script:Current = $null
    Show-QueueState
    if ($script:Queue.Count -gt 0) { Invoke-NextJob; return }

    $script:Progress.Visible = $false
    if ($script:Failed -eq 0) {
        Show-Status ("Done: {0} package{1} ready." -f $script:Done, $(if ($script:Done -eq 1) { '' } else { 's' })) 'Ok'
        if ($script:Settings.OpenWhenDone -and $job.Final) { Start-Process explorer.exe -ArgumentList "/select,`"$($job.Final)`"" }
    } else {
        Show-Status ("{0} done, {1} failed. See the log below." -f $script:Done, $script:Failed) 'Error'
    }
    $script:Done = 0; $script:Failed = 0
}

# ==================== UI ====================

$script:Settings  = Read-AppSetting
$script:IntuneUtil = Find-IntuneUtil
$script:BaseFont  = New-Object System.Drawing.Font('Segoe UI', 10)
$accent  = [System.Drawing.Color]::FromArgb(0, 120, 212)
$muted   = [System.Drawing.Color]::FromArgb(96, 96, 96)

$form = New-Object System.Windows.Forms.Form
$script:Form = $form
$form.Text = "$AppTitle $AppVersion"
$form.Font = $script:BaseFont
$form.AutoScaleMode = 'Dpi'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object System.Drawing.Size(720, 690)
$form.MinimumSize = New-Object System.Drawing.Size(640, 600)
$form.AllowDrop = $true
$form.BackColor = [System.Drawing.Color]::White
try { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName) } catch { Write-Verbose 'No icon.' }

# Drop zone
$drop = New-Object System.Windows.Forms.Label
$drop.SetBounds(16, 16, 688, 130)
$drop.Anchor = 'Top, Left, Right'
$drop.TextAlign = 'MiddleCenter'
$drop.BorderStyle = 'FixedSingle'
$drop.BackColor = [System.Drawing.Color]::FromArgb(243, 248, 253)
$drop.ForeColor = [System.Drawing.Color]::FromArgb(32, 32, 32)
$drop.Font = New-Object System.Drawing.Font('Segoe UI', 13)
$drop.Text = "Drop setup files or folders here`n`n(.msi .exe .cmd .bat .ps1, or a folder; or click to browse)"
$drop.Cursor = [System.Windows.Forms.Cursors]::Hand
$drop.AllowDrop = $true
$form.Controls.Add($drop)

$browseFolder = New-Object System.Windows.Forms.LinkLabel
$browseFolder.Text = 'Pick a folder instead'
$browseFolder.SetBounds(16, 150, 200, 22)
$form.Controls.Add($browseFolder)

$sendTo = New-Object System.Windows.Forms.LinkLabel
$sendTo.Text = 'Add to right-click menu (Send to)'
$sendTo.TextAlign = 'TopRight'
$sendTo.SetBounds(404, 150, 300, 22)
$sendTo.Anchor = 'Top, Right'
$form.Controls.Add($sendTo)

# Output folder
$outLabel = New-Object System.Windows.Forms.Label
$outLabel.Text = 'Save packages to:'
$outLabel.SetBounds(16, 186, 130, 24)
$form.Controls.Add($outLabel)

$outBox = New-Object System.Windows.Forms.TextBox
$outBox.SetBounds(150, 183, 370, 26)
$outBox.Anchor = 'Top, Left, Right'
$outBox.ReadOnly = $true
$outBox.BackColor = [System.Drawing.Color]::White
$outBox.Text = $script:Settings.OutputFolder
$outBox.AllowDrop = $true
$form.Controls.Add($outBox)

$outChange = New-Object System.Windows.Forms.Button
$outChange.Text = 'Change...'
$outChange.SetBounds(528, 181, 86, 30)
$outChange.Anchor = 'Top, Right'
$form.Controls.Add($outChange)

$outOpen = New-Object System.Windows.Forms.Button
$outOpen.Text = 'Open'
$outOpen.SetBounds(620, 181, 84, 30)
$outOpen.Anchor = 'Top, Right'
$form.Controls.Add($outOpen)

# Options
function Add-OptionBox([string]$Text, [int]$Y, [string]$Key) {
    $cb = New-Object System.Windows.Forms.CheckBox
    $cb.Text = $Text
    $cb.SetBounds(16, $Y, 688, 24)
    $cb.Anchor = 'Top, Left, Right'
    $cb.Checked = [bool]$script:Settings[$Key]
    $cb.Tag = $Key
    $cb.Add_CheckedChanged({ $script:Settings[$this.Tag] = $this.Checked; Save-AppSetting })
    $script:Form.Controls.Add($cb)
    return $cb
}
[void](Add-OptionBox 'Start packaging as soon as files are dropped' 220 'StartOnDrop')
[void](Add-OptionBox 'Name packages "<App> <Version>.intunewin" (read from the installer)' 246 'RenameOutput')
[void](Add-OptionBox 'Package only the setup file when it sits in a busy folder (Downloads, Desktop...)' 272 'IsolateSetup')
[void](Add-OptionBox 'Open the folder when done' 298 'OpenWhenDone')

# Action row
$go = New-Object System.Windows.Forms.Button
$go.Text = 'Package'
$go.SetBounds(16, 334, 150, 40)
$go.BackColor = $accent
$go.ForeColor = [System.Drawing.Color]::White
$go.FlatStyle = 'Flat'
$go.FlatAppearance.BorderSize = 0
$go.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($go)

$status = New-Object System.Windows.Forms.Label
$status.SetBounds(178, 335, 526, 22)
$status.Anchor = 'Top, Left, Right'
$status.Text = 'Ready. Drop an installer to start.'
$form.Controls.Add($status)
$script:Status = $status

$queueLabel = New-Object System.Windows.Forms.Label
$queueLabel.SetBounds(178, 357, 300, 20)
$queueLabel.ForeColor = $muted
$form.Controls.Add($queueLabel)

$progress = New-Object System.Windows.Forms.ProgressBar
$progress.SetBounds(484, 359, 220, 12)
$progress.Anchor = 'Top, Right'
$progress.MarqueeAnimationSpeed = 30
$progress.Visible = $false
$form.Controls.Add($progress)
$script:Progress = $progress

# Result
$resultLabel = New-Object System.Windows.Forms.Label
$resultLabel.Text = 'Intune app details (for the Win32 app in Intune)'
$resultLabel.SetBounds(16, 388, 420, 22)
$resultLabel.ForeColor = $muted
$form.Controls.Add($resultLabel)

$result = New-Object System.Windows.Forms.TextBox
$result.Multiline = $true
$result.ReadOnly = $true
$result.ScrollBars = 'Vertical'
$result.BackColor = [System.Drawing.Color]::FromArgb(250, 250, 250)
$result.Font = New-Object System.Drawing.Font('Consolas', 9.5)
$result.SetBounds(16, 412, 688, 176)
$result.Anchor = 'Top, Left, Right'
$result.Text = 'After packaging, the app name, version and the install / uninstall commands appear here.'
$form.Controls.Add($result)

$copyInstall = New-Object System.Windows.Forms.Button
$copyInstall.Text = 'Copy install command'
$copyInstall.SetBounds(16, 596, 180, 30)
$copyInstall.Enabled = $false
$form.Controls.Add($copyInstall)

$copyUninstall = New-Object System.Windows.Forms.Button
$copyUninstall.Text = 'Copy uninstall command'
$copyUninstall.SetBounds(202, 596, 190, 30)
$copyUninstall.Enabled = $false
$form.Controls.Add($copyUninstall)

$showFile = New-Object System.Windows.Forms.Button
$showFile.Text = 'Show package'
$showFile.SetBounds(398, 596, 130, 30)
$showFile.Enabled = $false
$form.Controls.Add($showFile)

$showLog = New-Object System.Windows.Forms.CheckBox
$showLog.Text = 'Show log'
$showLog.SetBounds(610, 600, 94, 24)
$showLog.Anchor = 'Top, Right'
$form.Controls.Add($showLog)
$script:ShowLog = $showLog

$log = New-Object System.Windows.Forms.TextBox
$log.Multiline = $true
$log.ReadOnly = $true
$log.ScrollBars = 'Vertical'
$log.WordWrap = $false
$log.Font = New-Object System.Drawing.Font('Consolas', 9)
$log.SetBounds(16, 634, 688, 0)
$log.Anchor = 'Top, Bottom, Left, Right'
$log.Visible = $false
$form.Controls.Add($log)

$footer = New-Object System.Windows.Forms.LinkLabel
$footerPrefix = "IntuneWin Packager $AppVersion  -  "
$footer.Text = $footerPrefix + 'github.com/mozalattar/it-automation-toolkit'
$footer.LinkArea = New-Object System.Windows.Forms.LinkArea($footerPrefix.Length, 43)
$footer.SetBounds(16, 662, 688, 20)
$footer.Anchor = 'Bottom, Left, Right'
$footer.ForeColor = $muted
$form.Controls.Add($footer)

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 300
$script:Timer = $timer

# ==================== UI helpers ====================

function Add-LogLine([string]$Line) {
    $log.AppendText("$Line`r`n")
}

function Show-Status([string]$Text, [string]$Kind) {
    $status.Text = $Text
    $status.ForeColor = switch ($Kind) {
        'Ok'    { [System.Drawing.Color]::FromArgb(16, 124, 16) }
        'Error' { [System.Drawing.Color]::FromArgb(196, 43, 28) }
        'Busy'  { $accent }
        default { [System.Drawing.Color]::Black }
    }
}

function Show-QueueState {
    $waiting = $script:Queue.Count
    $queueLabel.Text = if ($waiting -gt 0) { "$waiting more waiting" } else { '' }
    $go.Enabled = -not $script:Current
}

function Show-Result($job, [string]$Size) {
    $i = $job.Info
    $lines = @(
        "Package     : $($job.Final)  ($Size)",
        "Name        : $($i.Name)",
        "Version     : $($i.Version)",
        "Publisher   : $($i.Publisher)",
        "Type        : $($i.Type)",
        "Install     : $($i.Install)",
        "Uninstall   : $($i.Uninstall)"
    )
    if ($i.ProductCode) { $lines += "Product code: $($i.ProductCode)" }
    if ($i.Detection)   { $lines += "Detection   : $($i.Detection)" }
    $result.Text = ($lines | Where-Object { $_ -notmatch ':\s*$' }) -join "`r`n"
    $script:LastJob = $job
    $copyInstall.Enabled = [bool]$i.Install
    $copyUninstall.Enabled = [bool]($i.Uninstall -and $i.Uninstall -notmatch '^Use the app')
    $showFile.Enabled = $true
}

function Show-FilePicker {
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = 'Choose setup files'
    $dlg.Multiselect = $true
    $dlg.Filter = 'Setup files (*.msi;*.exe;*.cmd;*.bat;*.ps1)|*.msi;*.exe;*.cmd;*.bat;*.ps1|All files (*.*)|*.*'
    if ($dlg.ShowDialog($script:Form) -eq 'OK') { Add-PathToQueue $dlg.FileNames ([bool]$script:Settings.StartOnDrop) }
}

function Add-PathToQueue([string[]]$Paths, [bool]$AutoStart) {
    foreach ($p in $Paths) { Add-PackageJob $p }
    if ($AutoStart) { Invoke-NextJob }
    elseif ($script:Queue.Count -gt 0) { Show-Status "$($script:Queue.Count) ready. Press Package." 'Busy' }
}

# ==================== Events ====================

$onDragEnter = {
    if ($_.Data.GetDataPresent([System.Windows.Forms.DataFormats]::FileDrop)) { $_.Effect = 'Copy' } else { $_.Effect = 'None' }
}
$onDrop = {
    $items = @($_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop))
    Add-PathToQueue $items ([bool]$script:Settings.StartOnDrop)
}
# The whole window accepts drops, not just the drop zone
foreach ($target in @($form) + @($form.Controls | Where-Object { $_ -ne $outBox -and $_ -ne $log })) {
    $target.AllowDrop = $true
    $target.Add_DragEnter($onDragEnter); $target.Add_DragDrop($onDrop)
}

# Dropping a folder on the output box changes where packages are saved
$outBox.Add_DragEnter($onDragEnter)
$outBox.Add_DragDrop({
    $items = @($_.Data.GetData([System.Windows.Forms.DataFormats]::FileDrop))
    if ($items -and (Test-Path -LiteralPath $items[0] -PathType Container)) {
        $script:Settings.OutputFolder = $items[0]; $outBox.Text = $items[0]; Save-AppSetting
    }
})

$drop.Add_MouseEnter({ $drop.BackColor = [System.Drawing.Color]::FromArgb(229, 241, 251) })
$drop.Add_MouseLeave({ $drop.BackColor = [System.Drawing.Color]::FromArgb(243, 248, 253) })
$drop.Add_Click({ Show-FilePicker })

$browseFolder.Add_LinkClicked({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Choose the folder that holds the installer and its files'
    if ($dlg.ShowDialog($form) -eq 'OK') { Add-PathToQueue @($dlg.SelectedPath) ([bool]$script:Settings.StartOnDrop) }
})

$outChange.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Where should the .intunewin packages be saved?'
    if (Test-Path -LiteralPath $outBox.Text) { $dlg.SelectedPath = $outBox.Text }
    if ($dlg.ShowDialog($form) -eq 'OK') { $script:Settings.OutputFolder = $dlg.SelectedPath; $outBox.Text = $dlg.SelectedPath; Save-AppSetting }
})

$outOpen.Add_Click({
    $dir = $outBox.Text
    if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    Start-Process explorer.exe -ArgumentList "`"$dir`""
})

$go.Add_Click({
    if ($script:Queue.Count -gt 0) { Invoke-NextJob; return }
    Show-FilePicker
})

$copyInstall.Add_Click({ if ($script:LastJob) { [System.Windows.Forms.Clipboard]::SetText($script:LastJob.Info.Install); Show-Status 'Install command copied.' 'Ok' } })
$copyUninstall.Add_Click({ if ($script:LastJob) { [System.Windows.Forms.Clipboard]::SetText($script:LastJob.Info.Uninstall); Show-Status 'Uninstall command copied.' 'Ok' } })
$showFile.Add_Click({ if ($script:LastJob -and $script:LastJob.Final) { Start-Process explorer.exe -ArgumentList "/select,`"$($script:LastJob.Final)`"" } })

$showLog.Add_CheckedChanged({
    if ($showLog.Checked) {
        $log.Visible = $true
        $form.ClientSize = New-Object System.Drawing.Size($form.ClientSize.Width, 860)
        $log.Height = $form.ClientSize.Height - $log.Top - 36
    } else {
        $log.Visible = $false
        $form.ClientSize = New-Object System.Drawing.Size($form.ClientSize.Width, 690)
    }
})

$sendTo.Add_LinkClicked({
    try {
        $shell = New-Object -ComObject WScript.Shell
        $link = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('SendTo')) 'Intune package (.intunewin).lnk'))
        $self = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if (Test-CompiledExe) {
            $link.TargetPath = $self
        } else {
            $link.TargetPath = (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
            $link.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$SelfScript`""
            $link.IconLocation = 'imageres.dll,-174'
        }
        $link.Description = 'Package with IntuneWin Packager'
        $link.Save()
        [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
        [System.Windows.Forms.MessageBox]::Show("Done. Right-click any installer or folder, then Send to > Intune package (.intunewin).`n`n" +
            "(On Windows 11, Send to is under 'Show more options'.)", $AppTitle) | Out-Null
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Could not add the shortcut: $($_.Exception.Message)", $AppTitle) | Out-Null
    }
})

$footer.Add_LinkClicked({ Start-Process $RepoUrl })

$timer.Add_Tick({
    $job = $script:Current
    if (-not $job) { $timer.Stop(); return }
    Read-NewLogText $job
    $secs = [int]((Get-Date) - $job.Started).TotalSeconds
    $status.Text = "Packaging $($job.Info.Name)... $secs s"
    if ($job.Process.HasExited) {
        Read-NewLogText $job
        $code = $job.Process.ExitCode
        $raw = Join-Path $job.RawOut ([System.IO.Path]::GetFileNameWithoutExtension((Split-Path -Leaf $job.Setup)) + '.intunewin')
        if ($code -eq 0 -and (Test-Path -LiteralPath $raw)) { Complete-Job $true '' }
        else { Complete-Job $false "IntuneWinAppUtil.exe exit code $code" }
    }
})

$form.Add_Shown({
    Show-QueueState
    # Make sure Microsoft's tool is in place before the first package, so packaging starts instantly
    if (-not $script:IntuneUtil) { $script:IntuneUtil = Install-IntuneUtil; if ($script:IntuneUtil -and $StartupItems.Count -eq 0) { Show-Status 'Ready. Drop an installer to start.' 'Ok' } }
    if ($StartupItems.Count -gt 0) { Add-PathToQueue $StartupItems $true }
})

$form.Add_FormClosing({
    if ($script:Current -and $script:Current.Process -and -not $script:Current.Process.HasExited) {
        $answer = [System.Windows.Forms.MessageBox]::Show('A package is still being built. Stop it and close?', $AppTitle, 'YesNo', 'Warning')
        if ($answer -ne 'Yes') { $_.Cancel = $true; return }
        try { Start-Process -FilePath taskkill.exe -ArgumentList "/PID $($script:Current.Process.Id) /T /F" -WindowStyle Hidden -Wait } catch { Write-Verbose 'Process already gone.' }
        if ($script:Current.Work) { Remove-Item -LiteralPath $script:Current.Work -Recurse -Force -ErrorAction SilentlyContinue }
    }
})

[void]$form.ShowDialog()
$form.Dispose()
