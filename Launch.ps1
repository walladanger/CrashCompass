param([switch]$NoBrowser)
$ErrorActionPreference='Stop'
$info=Get-Content -LiteralPath "$PSScriptRoot/install.json" -Raw | ConvertFrom-Json
$env:CRASH_COMPASS_DATA=$info.data_path
New-Item -ItemType Directory -Force $env:CRASH_COMPASS_DATA | Out-Null
$address='http://127.0.0.1:8876'
$desiredPort=8876
try {$running=Get-Content -LiteralPath (Join-Path $info.data_path 'running.json') -Raw | ConvertFrom-Json;if($running.port -ge 1024 -and $running.port -le 65535){$desiredPort=[int]$running.port};$address="http://127.0.0.1:$desiredPort"}catch{}
try { $existing=Invoke-RestMethod "$address/api/health" -TimeoutSec 2 } catch {$existing=$null}
if ($existing -and $existing.app -eq 'Crash Compass' -and $existing.data_path -eq $info.data_path) { if(-not $NoBrowser){Start-Process $address};exit }
# Select an available loopback port rather than opening another app using the same port.
$listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,$desiredPort)
try {$listener.Start()}catch{$listener=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0);$listener.Start()}
$port=$listener.LocalEndpoint.Port;$listener.Stop()
$address="http://127.0.0.1:$port"
$exe=Join-Path $PSScriptRoot 'runtime/python.exe'
$args=@(('"'+(Join-Path $PSScriptRoot 'server.py')+'"'),'--no-browser','--port',"$port")
$process=Start-Process -FilePath $exe -ArgumentList $args -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $info.data_path 'server-output.log') -RedirectStandardError (Join-Path $info.data_path 'server-error.log')
@{pid=$process.Id;port=$port;data_path=$info.data_path} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $info.data_path 'running.json') -Encoding UTF8
for($attempt=0;$attempt -lt 40;$attempt++) {try {$health=Invoke-RestMethod "$address/api/health" -TimeoutSec 1;if($health.app -eq 'Crash Compass'){if(-not $NoBrowser){Start-Process $address};exit}}catch{};Start-Sleep -Milliseconds 250}
Add-Type -AssemblyName System.Windows.Forms
[void][Windows.Forms.MessageBox]::Show("Crash Compass could not start. See $($info.data_path)\server-error.log.",'Crash Compass')
