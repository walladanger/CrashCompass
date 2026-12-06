$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
$info=Get-Content -LiteralPath "$PSScriptRoot/install.json" -Raw | ConvertFrom-Json
$answer=[Windows.Forms.MessageBox]::Show("Remove Crash Compass application files and shortcuts? Your collected data and journal will remain in $($info.data_path).",'Uninstall Crash Compass','YesNo')
if($answer -ne 'Yes'){exit}
try {
 $running=Get-Content -LiteralPath (Join-Path $info.data_path 'running.json') -Raw | ConvertFrom-Json
 $process=Get-CimInstance Win32_Process -Filter "ProcessId=$($running.pid)"
 if($process.CommandLine -like "*$PSScriptRoot*server.py*"){Stop-Process -Id $running.pid}
}catch{}
foreach($link in @((Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'Crash Compass.lnk'),(Join-Path ([Environment]::GetFolderPath('Programs')) 'Crash Compass/Crash Compass.lnk'),(Join-Path ([Environment]::GetFolderPath('Programs')) 'Crash Compass/Uninstall Crash Compass.lnk'))) {if(Test-Path -LiteralPath $link){Remove-Item -LiteralPath $link}}
# Named app files only; no recursive deletion, data folder is retained.
$manifest=Get-Content -LiteralPath "$PSScriptRoot/app-files.json" -Raw | ConvertFrom-Json
foreach($relative in $manifest.files){$path=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot $relative));if($path.StartsWith($PSScriptRoot.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)-and(Test-Path -LiteralPath $path)){Remove-Item -LiteralPath $path -Force}}
[void][Windows.Forms.MessageBox]::Show('Application files removed. Your local evidence and notes were kept.','Crash Compass')
