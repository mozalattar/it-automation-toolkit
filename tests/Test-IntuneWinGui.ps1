<#
    Windows test for the IntuneWin Packager (run by GitHub Actions on windows-latest).
    Loads the GUI script's functions without opening the window, then checks against real files:
    a real MSI (7-Zip), Microsoft's IntuneWinAppUtil.exe and its signature, and a real .intunewin build
    through the exact command line the window uses, in folders with spaces.
#>
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot '..\windows\intunewin-gui\IntuneWinAppUtilGUI.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $script), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
    . ([scriptblock]::Create($f.Extent.Text))
}
$script:SetupExtensions = @('.msi', '.exe', '.cmd', '.bat', '.ps1')
$failures = 0
function Assert-That([bool]$Condition, [string]$Name) {
    if ($Condition) { Write-Host "PASS  $Name" } else { Write-Host "FAIL  $Name"; $script:failures++ }
}

$root = Join-Path $env:RUNNER_TEMP 'intune test'
$src  = Join-Path $root 'My App Source'
$out  = Join-Path $root 'Out Folder'
New-Item -ItemType Directory -Path $src, $out -Force | Out-Null
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# 1. Real MSI: name, version, publisher and product code are read
$msi = Join-Path $src '7z2409-x64.msi'
Invoke-WebRequest -Uri 'https://github.com/ip7z/7zip/releases/download/24.09/7z2409-x64.msi' -OutFile $msi -UseBasicParsing
$info = Get-SetupInfo $msi
Write-Host ($info | Out-String)
Assert-That ($info.Name -match '7-Zip') 'MSI product name read'
Assert-That ($info.Version -like '24.09*') 'MSI version read'
Assert-That ($info.ProductCode -match '^\{[0-9A-F-]{36}\}$') 'MSI product code read'
Assert-That ($info.Install -eq 'msiexec /i "7z2409-x64.msi" /qn /norestart') 'MSI install command'
Assert-That ($info.Uninstall -eq "msiexec /x $($info.ProductCode) /qn /norestart") 'MSI uninstall command'

# 2. Setup file found automatically in a folder
Assert-That ((Find-SetupInFolder $src) -eq $msi) 'Single MSI found in folder'

# 3. Microsoft's tool and its signature check
$tool = Join-Path $root 'IntuneWinAppUtil.exe'
Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/microsoft/Microsoft-Win32-Content-Prep-Tool/master/IntuneWinAppUtil.exe' -OutFile $tool -UseBasicParsing
Assert-That (Test-MicrosoftSigned $tool) 'IntuneWinAppUtil.exe signed by Microsoft'
Set-Content -Path (Join-Path $root 'unsigned.exe') -Value 'MZ'
Assert-That (-not (Test-MicrosoftSigned (Join-Path $root 'unsigned.exe'))) 'Unsigned file rejected'

# 4. Real package through the exact command line the window uses
$log = Join-Path $root 'tool.log'
$cmdLine = Get-ToolCommandLine $tool (Get-ToolArgument ($src + '\') '7z2409-x64.msi' ($out + '\')) $log
Write-Host "cmd.exe $cmdLine"
$p = Start-Process -FilePath $env:ComSpec -ArgumentList $cmdLine -WindowStyle Hidden -PassThru -Wait
$pkg = Join-Path $out '7z2409-x64.intunewin'
Assert-That ($p.ExitCode -eq 0) "Tool exit code 0 (got $($p.ExitCode))"
Assert-That (Test-Path -LiteralPath $pkg) '.intunewin package created'
Assert-That ((Get-Content -LiteralPath $log -Raw) -match 'intunewin') 'Tool output captured in the log'
if (Test-Path $pkg) { Write-Host ('Package size: {0:N1} MB' -f ((Get-Item $pkg).Length / 1MB)) }

# 5. Busy-folder detection
Assert-That (Test-BusyFolder (Join-Path $env:USERPROFILE 'Downloads')) 'Downloads counts as a busy folder'
Assert-That (-not (Test-BusyFolder $src)) 'A small app folder is not busy'

if ($failures) { Write-Host "$failures test(s) failed"; exit 1 }
Write-Host 'All tests passed'
