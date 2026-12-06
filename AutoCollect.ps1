# Crash Compass headless auto-collect (no 180 s server cutoff). Run hidden by CollectHidden.vbs from the
# "Crash Compass Auto Collect" task (at logon + every 4 hours).
# 1. Runs collector.ps1 (30 days) and updates collection.json and, if it holds a prior collector run, workspace.json
#    (what the dashboard displays). Keeps one previous copy of each as *.prev.json.
# 2. Checks for a crash newer than the last one the user was shown (CrashNotify.ps1, state in last-notified.json).
#    If there is one: makes sure workspace.json shows the fresh collection (a manually imported workspace is first
#    backed up to workspace.manual-backup-<timestamp>.json), opens the dashboard via Launch.vbs and shows a toast.
#    Normal boots and runs with no new crash open nothing.
param([switch]$NoNotify)
$ErrorActionPreference = 'Stop'
$info = Get-Content -LiteralPath "$PSScriptRoot\install.json" -Raw | ConvertFrom-Json
$data = $info.data_path
$log  = Join-Path $data 'auto-collect.log'
function Log($m){ Add-Content -LiteralPath $log -Value ("{0}  {1}" -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $m) -Encoding UTF8 }
$lockPath = Join-Path $data 'auto-collect.lock'
$lock = $null
try { $lock = [IO.File]::Open($lockPath,'OpenOrCreate','ReadWrite','None') } catch { Log 'Another auto-collect is running; skipped.'; exit 0 }
try {
  if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 1MB) { Move-Item -LiteralPath $log -Destination "$log.old" -Force }
  $tmp = Join-Path $data 'collection.autotmp.json'
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $msg = & (Join-Path $PSScriptRoot 'collector.ps1') -Days 30 -OutputPath $tmp
  $sw.Stop()
  $msg = ($msg | Out-String).Trim()
  $n = 0; if ($msg -match 'Collected (\d+) events') { $n = [int]$Matches[1] }
  if ($n -eq 0) { Log "No events collected; existing evidence kept. $msg"; Remove-Item -LiteralPath $tmp -Force; exit 1 }
  $col = Join-Path $data 'collection.json'
  $ws  = Join-Path $data 'workspace.json'

  # Crash check (never fatal to the collection).
  $crash = $null
  $statePath = Join-Path $data 'last-notified.json'
  if (-not $NoNotify) {
    try {
      . (Join-Path $PSScriptRoot 'CrashNotify.ps1')
      $crash = Get-CCNewCrash -StatePath $statePath -Log { param($m) Log $m }
    } catch { Log "Crash check failed: $($_.Exception.Message)" }
  }

  # Decide whether workspace.json is a collector bundle (not a manual import) before replacing anything.
  $updateWs = $true
  if (Test-Path -LiteralPath $ws) {
    $head = Get-Content -LiteralPath $ws -TotalCount 40 -Encoding UTF8 | Out-String
    if ($head -notmatch '"collected_at"') {
      if ($crash) {
        $bak = Join-Path $data ('workspace.manual-backup-{0}.json' -f (Get-Date).ToString('yyyyMMdd-HHmmss'))
        Copy-Item -LiteralPath $ws -Destination $bak -Force
        Log "Manual workspace backed up to $(Split-Path -Leaf $bak) so the new crash can be shown."
      } else { $updateWs = $false }
    }
  }
  if (Test-Path -LiteralPath $col) { Copy-Item -LiteralPath $col -Destination (Join-Path $data 'collection.prev.json') -Force }
  if ($updateWs) {
    if (Test-Path -LiteralPath $ws) { Copy-Item -LiteralPath $ws -Destination (Join-Path $data 'workspace.prev.json') -Force }
    Copy-Item -LiteralPath $tmp -Destination "$ws.autotmp" -Force
    Move-Item -LiteralPath "$ws.autotmp" -Destination $ws -Force
  }
  Move-Item -LiteralPath $tmp -Destination $col -Force
  Log ("OK in {0:n0}s. {1} Dashboard workspace updated: {2}. " -f $sw.Elapsed.TotalSeconds, $msg, $updateWs)

  if ($crash) {
    # Record first, so a browser/launch problem can never cause repeated popups for the same crash.
    Save-CCState $crash.state $statePath
    Log "NEW CRASH: $($crash.summary). Opening dashboard."
    try { Open-CCDashboard -AppDir $PSScriptRoot } catch { Log "Dashboard launch failed: $($_.Exception.Message)" }
    try { Start-Sleep -Seconds 3; Show-CCToast $crash $data } catch { Log "Toast skipped: $($_.Exception.Message)" }
  }
} catch {
  Log "FAILED: $($_.Exception.Message)"
  exit 1
} finally { if ($lock) { $lock.Close() } }
