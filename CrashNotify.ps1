# Crash Compass: find crashes newer than the last one the user was shown, then surface them.
# Dot-sourced by AutoCollect.ps1. State file: <data>\last-notified.json, keyed by event time + record id.
# Crash signals: System 1001 (BugCheck / WER-SystemErrorReporting), Kernel-Power 41, EventLog 6008,
# and new files in %SystemRoot%\Minidump. All crash signals logged during one boot describe the single
# crash that preceded that boot, so once a boot's crash has been shown, later signals from the same boot
# (for example a late WER 1001) do not trigger another popup.

$script:CCStopNames = @{
  '1a'='MEMORY_MANAGEMENT'; '3b'='SYSTEM_SERVICE_EXCEPTION'; 'a'='IRQL_NOT_LESS_OR_EQUAL'; 'd1'='DRIVER_IRQL_NOT_LESS_OR_EQUAL'
  '7e'='SYSTEM_THREAD_EXCEPTION_NOT_HANDLED'; '7a'='KERNEL_DATA_INPAGE_ERROR'; '50'='PAGE_FAULT_IN_NONPAGED_AREA'; '1e'='KMODE_EXCEPTION_NOT_HANDLED'
  '124'='WHEA_UNCORRECTABLE_ERROR'; '133'='DPC_WATCHDOG_VIOLATION'; '139'='KERNEL_SECURITY_CHECK_FAILURE'; '9f'='DRIVER_POWER_STATE_FAILURE'
  '116'='VIDEO_TDR_FAILURE'; 'ef'='CRITICAL_PROCESS_DIED'; 'c2'='BAD_POOL_CALLER'; '19'='BAD_POOL_HEADER'; '154'='UNEXPECTED_STORE_EXCEPTION'
  '101'='CLOCK_WATCHDOG_TIMEOUT'; 'fc'='ATTEMPTED_EXECUTE_OF_NOEXECUTE_MEMORY'; 'c4'='DRIVER_VERIFIER_DETECTED_VIOLATION'; '1000007e'='SYSTEM_THREAD_EXCEPTION_NOT_HANDLED_M'
}

function ConvertFrom-CCTime($v) {
  if ($null -eq $v -or "$v" -eq '') { return $null }
  if ($v -is [datetime]) { return $v.ToLocalTime() }
  return [datetime]::Parse([string]$v, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToLocalTime()
}

function Get-CCBootTime { (Get-CimInstance Win32_OperatingSystem).LastBootUpTime }

function Get-CCDumps {
  @(Get-ChildItem -LiteralPath (Join-Path $env:SystemRoot 'Minidump') -Filter *.dmp -File -ErrorAction SilentlyContinue)
}

function Get-CCCrashSignals([datetime]$Since) {
  $events = @()
  try { $events = @(Get-WinEvent -FilterHashtable @{LogName='System'; Id=@(1001,41,6008); StartTime=$Since} -ErrorAction Stop) }
  catch { if ($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound') { throw } }
  foreach ($e in $events) {
    $kind = $null; $code = ''; $dump = ''
    if ($e.Id -eq 1001 -and $e.ProviderName -in @('BugCheck','Microsoft-Windows-WER-SystemErrorReporting')) {
      $kind = 'bugcheck'
      $text = "$($e.Message) $($e.ToXml())"
      if ($text -match 'bugcheck was:?\s*0x([0-9a-fA-F]+)' -or $text -match '>0x([0-9a-fA-F]{8,16}) \(') { $code = $Matches[1].TrimStart('0').ToLower() }
      if ($text -match '([A-Za-z]:\\[^\s<>"]+?\.dmp)') { $dump = $Matches[1] }
    } elseif ($e.Id -eq 41 -and $e.ProviderName -eq 'Microsoft-Windows-Kernel-Power') {
      $kind = 'unexpected-restart'
      try { $x = [xml]$e.ToXml(); $bc = ($x.Event.EventData.Data | Where-Object Name -eq 'BugcheckCode').'#text'; if ($bc -and [int64]$bc -ne 0) { $code = ('{0:x}' -f [int64]$bc) } } catch {}
    } elseif ($e.Id -eq 6008 -and $e.ProviderName -eq 'EventLog') {
      $kind = 'unexpected-shutdown'
    }
    if ($kind) {
      [pscustomobject]@{ time=$e.TimeCreated; record=[int64]$e.RecordId; provider=$e.ProviderName; id=$e.Id; kind=$kind; code=$code; dump=$dump
                         message=(($e.Message -split "`r?`n")[0]) }
    }
  }
}

function Get-CCStopName([string]$code) { if ($code -and $script:CCStopNames.ContainsKey($code)) { $script:CCStopNames[$code] } else { '' } }

function New-CCState($key, $crash, [datetime]$boot, $dumps, [string]$note) {
  # $key = newest crash-signal event seen (event time + record id are the comparison key).
  # $crash = the event that best describes the crash (bugcheck 1001 when there is one).
  if (-not $crash) { $crash = $key }
  [ordered]@{
    event_time  = if ($key) { $key.time.ToString('o') } else { (Get-Date).ToString('o') }
    record_id   = if ($key) { $key.record } else { 0 }
    key_event   = if ($key) { "$($key.provider) $($key.id)" } else { '' }
    crash_time  = if ($crash) { $crash.time.ToString('o') } else { '' }
    crash_event = if ($crash) { "$($crash.provider) $($crash.id) record $($crash.record)" } else { '' }
    stop_code   = if ($crash -and $crash.code) { '0x' + $crash.code.ToUpper() } else { '' }
    stop_name   = if ($crash) { Get-CCStopName $crash.code } else { '' }
    dump        = if ($crash -and $crash.dump) { Split-Path -Leaf $crash.dump } else { '' }
    boot_time   = $boot.ToString('o')
    known_dumps = @($dumps | ForEach-Object Name)
    notified_at = (Get-Date).ToString('o')
    note        = $note
  }
}
function Save-CCState($state, [string]$Path) {
  $tmp = "$Path.tmp"
  ($state | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $tmp -Encoding UTF8
  Move-Item -LiteralPath $tmp -Destination $Path -Force
}

# Returns $null when there is nothing new; otherwise a crash object (with .state ready to save).
function Get-CCNewCrash([string]$StatePath, [scriptblock]$Log = {}) {
  $boot  = Get-CCBootTime
  $dumps = Get-CCDumps
  if (-not (Test-Path -LiteralPath $StatePath)) {
    # First run: remember the newest existing crash without showing anything.
    $sig = @(Get-CCCrashSignals (Get-Date).AddDays(-30)) | Sort-Object time, record
    $latest = $sig | Select-Object -Last 1
    $bc = $sig | Where-Object kind -eq 'bugcheck' | Select-Object -Last 1
    Save-CCState (New-CCState $latest $bc $boot $dumps 'Seeded automatically; no notification shown.') $StatePath
    & $Log 'last-notified.json was missing; seeded with the newest existing crash (no popup).'
    return $null
  }
  $st = Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json
  $lastTime = ConvertFrom-CCTime $st.event_time
  $lastRec  = [int64]$st.record_id
  $lastBoot = ConvertFrom-CCTime $st.boot_time
  $known    = @($st.known_dumps)
  $sameBoot = $lastBoot -and ([math]::Abs(($boot - $lastBoot).TotalSeconds) -lt 30)

  $newEv = @(Get-CCCrashSignals $lastTime.AddSeconds(-2) | Where-Object { $_.time -gt $lastTime -or ($_.time -eq $lastTime -and $_.record -gt $lastRec) })
  $newDumps = @($dumps | Where-Object { $known -notcontains $_.Name -and $_.LastWriteTime -gt $lastTime.AddMinutes(-10) })
  if ($sameBoot) {
    # Signals logged during the boot we already notified about belong to that same crash.
    $newEv    = @($newEv | Where-Object { $_.time -lt $boot })
    $newDumps = @($newDumps | Where-Object { $_.LastWriteTime -lt $boot })
  }
  if (-not $newEv.Count -and -not $newDumps.Count) { return $null }

  $newest = $newEv | Sort-Object time, record | Select-Object -Last 1
  $primary = ($newEv | Where-Object kind -eq 'bugcheck' | Sort-Object time, record | Select-Object -Last 1)
  if (-not $primary) { $primary = ($newEv | Where-Object { $_.kind -eq 'unexpected-restart' -and $_.code } | Sort-Object time | Select-Object -Last 1) }
  if (-not $primary) { $primary = $newest }
  $dumpFile = $newDumps | Sort-Object LastWriteTime | Select-Object -Last 1
  $restarts = @($newEv | Where-Object kind -eq 'unexpected-restart').Count
  $count = [math]::Max(1, [math]::Max($restarts, @($newEv | Where-Object kind -eq 'bugcheck').Count))

  if ($primary) {
    $when = $primary.time; $code = $primary.code
    $dumpName = if ($primary.dump) { Split-Path -Leaf $primary.dump } elseif ($dumpFile) { $dumpFile.Name } else { '' }
  } else {
    $when = $dumpFile.LastWriteTime; $code = ''; $dumpName = $dumpFile.Name
  }
  if ($code) {
    $name = Get-CCStopName $code
    $what = 'blue screen 0x' + $code.ToUpper() + $(if ($name) { " ($name)" } else { '' })
  } elseif ($primary -and $primary.kind -ne 'bugcheck') {
    $what = 'unexpected shutdown/restart (no stop code recorded)'
  } else { $what = 'new crash dump ' + $dumpName }

  # Key the state on the newest event seen (time + record id) so the next run starts after it.
  $keySignal = if ($newest) { $newest } else { [pscustomobject]@{ time=$dumpFile.LastWriteTime; record=0; provider='Minidump'; id=0; kind='dump'; code=''; dump=$dumpFile.FullName } }
  $state = New-CCState $keySignal $primary $boot $dumps ("Notified: $what at " + $when.ToString('yyyy-MM-dd h:mm tt'))
  $state.crash_time = $when.ToString('o')
  if ($code) { $state.stop_code = '0x' + $code.ToUpper(); $state.stop_name = Get-CCStopName $code }
  if ($dumpName) { $state.dump = $dumpName }
  [pscustomobject]@{ time=$when; code=$code; what=$what; dump=$dumpName; count=$count; state=$state
                     summary=("{0} at {1}{2}" -f $what, $when.ToString('ddd MMM d, h:mm tt'), $(if ($count -gt 1) { " (+$($count-1) earlier unseen)" } else { '' })) }
}

function Open-CCDashboard([string]$AppDir) {
  # Same path as the desktop shortcut: Launch.vbs via wscript (no console window).
  $vbs = Join-Path $AppDir 'Launch.vbs'
  Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') -ArgumentList @('//B', '//Nologo', ('"' + $vbs + '"'))
}

function Show-CCToast($crash, [string]$DataPath) {
  $url = 'http://127.0.0.1:8876/'
  try { $r = Get-Content -LiteralPath (Join-Path $DataPath 'running.json') -Raw | ConvertFrom-Json; if ($r.port) { $url = "http://127.0.0.1:$($r.port)/" } } catch {}
  $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
  $null = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
  $esc = { param($s) [Security.SecurityElement]::Escape([string]$s) }
  $line1 = 'Crash detected at ' + $crash.time.ToString('h:mm tt, ddd MMM d')
  $line2 = $crash.what + $(if ($crash.dump) { ' - ' + $crash.dump } else { '' }) + $(if ($crash.count -gt 1) { " (+$($crash.count-1) earlier)" } else { '' })
  $xml = "<toast activationType=`"protocol`" launch=`"$(& $esc $url)`"><visual><binding template=`"ToastGeneric`"><text>Crash Compass</text><text>$(& $esc $line1)</text><text>$(& $esc $line2)</text></binding></visual></toast>"
  $doc = New-Object Windows.Data.Xml.Dom.XmlDocument
  $doc.LoadXml($xml)
  $toast = New-Object Windows.UI.Notifications.ToastNotification $doc
  [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe').Show($toast)
}

