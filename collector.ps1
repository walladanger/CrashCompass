param([int]$Days = 30, [string]$OutputPath = "$PSScriptRoot/data/collection.json")
$ErrorActionPreference = 'Stop'
if ($Days -lt 1 -or $Days -gt 365) { throw 'Days must be 1–365' }
$issues = [System.Collections.Generic.List[string]]::new()
$since = (Get-Date).AddDays(-$Days)
$events = @()
foreach ($log in @('System','Application')) {
  try {
    $events += @(Get-WinEvent -FilterHashtable @{LogName=$log; StartTime=$since} -ErrorAction Stop | ForEach-Object {
      $xml = $null
      if ($_.Level -le 3 -or $_.Id -eq 1001) { $xml = $_.ToXml() }
      [ordered]@{time=$_.TimeCreated.ToString('o'); log=$log; provider=$_.ProviderName; id=$_.Id; level=$_.LevelDisplayName; record=$_.RecordId; message=$_.Message; xml=$xml}
    })
  } catch { $issues.Add("${log}: $($_.Exception.Message)") }
}
$dumps = @()
foreach ($folder in @("$env:SystemRoot/Minidump","$env:SystemRoot/LiveKernelReports")) {
  try {
    $dumps += @(Get-ChildItem -LiteralPath $folder -Filter *.dmp -Recurse -ErrorAction Stop | Where-Object LastWriteTime -ge $since | ForEach-Object {
      @{name=$_.Name; path=$_.FullName; time=$_.LastWriteTime.ToString('o'); bytes=$_.Length}
    })
  } catch { $issues.Add("${folder}: $($_.Exception.Message)") }
}
$hardware = @{}
foreach ($class in @('Win32_OperatingSystem','Win32_ComputerSystem','Win32_BIOS','Win32_VideoController','Win32_DiskDrive','Win32_PhysicalMemory')) {
  try { $hardware[$class] = @(Get-CimInstance $class | Select-Object Caption,Manufacturer,Model,Version,BuildNumber,DriverVersion,DriverDate,Capacity,Speed,TotalPhysicalMemory) }
  catch { $issues.Add("${class}: $($_.Exception.Message)") }
}
$drivers = @()
try { $drivers = @(Get-CimInstance Win32_PnPSignedDriver | Select-Object DeviceName,DriverVersion,DriverDate,Manufacturer,InfName) } catch { $issues.Add($_.Exception.Message) }
$result = [ordered]@{schema_version=1; collected_at=(Get-Date).ToString('o'); timezone=[TimeZoneInfo]::Local.Id; since=$since.ToString('o'); events=$events; dumps=$dumps; hardware=$hardware; drivers=$drivers; limitations=@($issues); dump_contents_included=$false}
New-Item -ItemType Directory -Force (Split-Path -Parent $OutputPath) | Out-Null
$result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $OutputPath -Encoding UTF8
Write-Output "Collected $($events.Count) events and $($dumps.Count) dump records. $($issues.Count) collection notices. Saved to $OutputPath"
