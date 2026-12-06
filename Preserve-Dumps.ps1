param([string]$Destination = "$PSScriptRoot/data/preserved-dumps")
$ErrorActionPreference='Continue'
New-Item -ItemType Directory -Force $Destination | Out-Null
$manifest=@()
foreach ($folder in @("$env:SystemRoot/Minidump","$env:SystemRoot/LiveKernelReports")) {
  Get-ChildItem -LiteralPath $folder -Filter *.dmp -Recurse -ErrorAction Continue | ForEach-Object {
    $sourceFile=$_
    try {
      $hash=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
      $target=Join-Path $Destination ($hash.Substring(0,12)+'-'+$_.Name)
      if (-not (Test-Path -LiteralPath $target)) { Copy-Item -LiteralPath $_.FullName -Destination $target -ErrorAction Stop }
      $manifest+=@{source=$_.FullName; preserved=$target; sha256=$hash; bytes=$_.Length}
    } catch { Write-Warning "Could not preserve $($sourceFile.FullName): $($_.Exception.Message)" }
  }
}
$manifest | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $Destination 'manifest.json') -Encoding UTF8
Write-Output "Preserved $($manifest.Count) dumps. Memory dumps can contain private data; these remain local."
