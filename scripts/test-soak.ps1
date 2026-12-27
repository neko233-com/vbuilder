#requires -Version 7.0
<#
.SYNOPSIS
  Long-session stability soak for the shipped headless CLI (VB-049).
.DESCRIPTION
  Repeatedly opens/checks, edits/reverts (undo), switches between projects, installs/unloads an extension and
  exits via separate CLI processes. Records elapsed median/P95, per-invocation peak working set and verifies
  there are no residual locks, pending staging files, temp files or failed commands.
#>
[CmdletBinding()]
param(
    [string]$Binary = "",
    [int]$Iterations = 12,
    [string]$WorkDir = ""
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Binary)) { $Binary = Join-Path $repoRoot 'build/bin/vbuilder-cli.exe' }
if (!(Test-Path -LiteralPath $Binary -PathType Leaf)) { Write-Error "CLI binary not found: $Binary"; exit 1 }
$Binary = (Resolve-Path -LiteralPath $Binary).Path
if ($Iterations -lt 1 -or $Iterations -gt 500) { Write-Error "Iterations must be 1..500"; exit 1 }
if ([string]::IsNullOrWhiteSpace($WorkDir)) { $WorkDir = Join-Path $repoRoot ("build/soak-" + [guid]::NewGuid().ToString('N')) }
$WorkDir = [IO.Path]::GetFullPath($WorkDir)
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
$homeDir = Join-Path $WorkDir 'home'
New-Item -ItemType Directory -Force -Path $homeDir | Out-Null
$env:VBUILDER_HOME = $homeDir
$env:WANG_HOME = Join-Path $repoRoot 'build/wang-home'
function Invoke-Timed([string[]]$Arguments) {
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Binary
    foreach ($a in $Arguments) { $psi.ArgumentList.Add($a) }
    $psi.WorkingDirectory = $repoRoot
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    $psi.UseShellExecute = $false
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $proc = [System.Diagnostics.Process]::Start($psi)
    $proc.StandardInput.Close()
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    $peak = [int64]0
    while (-not $proc.HasExited) {
        try {
            $proc.Refresh()
            $ws = [int64]$proc.WorkingSet64
            if ($ws -gt $peak) { $peak = $ws }
        } catch { }
        Start-Sleep -Milliseconds 2
    }
    $proc.WaitForExit()
    $sw.Stop()
    $stdout = $outTask.GetAwaiter().GetResult()
    $stderr = $errTask.GetAwaiter().GetResult()
    if ($peak -le 0) { $peak = 0 }
    return [ordered]@{ exit = $proc.ExitCode; ms = [double]$sw.Elapsed.TotalMilliseconds; peak_bytes = $peak; stdout = $stdout; stderr = $stderr }
}
function Write-Utf8([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false)) }
$projA = Join-Path $WorkDir 'a.vbuilder'; $projB = Join-Path $WorkDir 'b.vbuilder'
$sourceA = "part `"plate`" = box(4,4,2) |> translate(dx=1)`npart `"cap`" = box(2,2,2) |> translate(dx=10)`n"
$sourceB = "part `"body`" = sphere(3,segments=12,rings=8)`n"
Write-Utf8 $projA $sourceA; Write-Utf8 $projB $sourceB
$motion = Join-Path $WorkDir 'loop_motion.json'
Write-Utf8 $motion '{"schema":"vbuilder.motion/1","name":"Soak loop","duration":1.0,"loop":true,"tracks":{"head":[[0,0,0,0],[0.5,5,0,0],[1,0,0,0]]}}'
$times = New-Object System.Collections.Generic.List[double]
$peaks = New-Object System.Collections.Generic.List[int64]
$failures = New-Object System.Collections.Generic.List[string]
$edits = 0; $undos = 0; $switches = 0; $installs = 0; $unloads = 0; $edits_ok = 0; $undos_ok = 0; $switches_ok = 0; $installs_ok = 0; $unloads_ok = 0
for ($i = 0; $i -lt $Iterations; $i++) {
    $active = if ($i % 2 -eq 0) { $projA } else { $projB }
    $r = Invoke-Timed @('verify', $active, '--json')
    $times.Add($r.ms); $peaks.Add($r.peak_bytes)
    try { $j = $r.stdout | ConvertFrom-Json -AsHashtable -Depth 20; if ($r.exit -ne 0 -or $j.ok -ne $true) { $failures.Add("check iteration $i exit=$($r.exit)") } } catch { $failures.Add("check parse iteration $i") }
    $switches += 1; if ($r.exit -eq 0) { $switches_ok += 1 }
    if ($i % 2 -eq 0) {
        $before = [IO.File]::ReadAllText($projA)
        $edited = $before.Replace('translate(dx=1)','translate(dx=2)')
        Write-Utf8 $projA $edited
        $r = Invoke-Timed @('verify', $projA, '--json')
        $times.Add($r.ms); $peaks.Add($r.peak_bytes); $edits += 1
        if ($r.exit -eq 0) { $edits_ok += 1 } else { $failures.Add("edit iteration $i exit=$($r.exit)") }
        Write-Utf8 $projA $before
        $r2 = Invoke-Timed @('verify', $projA, '--json')
        $times.Add($r2.ms); $peaks.Add($r2.peak_bytes); $undos += 1
        if ($r2.exit -eq 0) { $undos_ok += 1 } else { $failures.Add("undo iteration $i exit=$($r2.exit)") }
    }
    $tag = "soak_$i"
    $r = Invoke-Timed @('studio','install','motion',$tag,$motion,'--json')
    $times.Add($r.ms); $peaks.Add($r.peak_bytes); $installs += 1
    if ($r.exit -eq 0) { $installs_ok += 1 } else { $failures.Add("install iteration $i exit=$($r.exit)") }
    $r = Invoke-Timed @('studio','remove','motion',$tag,'--json')
    $times.Add($r.ms); $peaks.Add($r.peak_bytes); $unloads += 1
    if ($r.exit -eq 0) { $unloads_ok += 1 } else { $failures.Add("unload iteration $i exit=$($r.exit)") }
}
# Long-lived MCP session: sample memory/handles across repeated requests in one process.
$memSamples = New-Object System.Collections.Generic.List[int64]
$handleSamples = New-Object System.Collections.Generic.List[int]
$mcpRequests = 0
try {
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Binary
    $psi.ArgumentList.Add('mcp')
    $psi.WorkingDirectory = $repoRoot
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
    $psi.StandardErrorEncoding = [Text.UTF8Encoding]::new($false)
    $psi.UseShellExecute = $false
    $srv = [System.Diagnostics.Process]::Start($psi)
    $srv.StandardInput.WriteLine('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"vbuilder-soak","version":"1"}}}')
    $srv.StandardInput.Flush()
    $initLine = $srv.StandardOutput.ReadLine()
    if ([string]::IsNullOrWhiteSpace($initLine) -or -not $initLine.Contains('serverInfo')) { $failures.Add('mcp initialize failed') }
    for ($k = 0; $k -lt ($Iterations * 4); $k++) {
        $id = $k + 2
        $req = '{"jsonrpc":"2.0","id":' + $id + ',"method":"tools/call","params":{"name":"spec","arguments":{"topic":"cli"}}}'
        $srv.StandardInput.WriteLine($req); $srv.StandardInput.Flush()
        $line = $srv.StandardOutput.ReadLine()
        if ([string]::IsNullOrWhiteSpace($line) -or -not $line.Contains('"result"')) { $failures.Add("mcp request $k failed") }
        $mcpRequests += 1
        $srv.Refresh()
        $memSamples.Add([int64]$srv.WorkingSet64)
        try { $handleSamples.Add([int]$srv.HandleCount) } catch { }
    }
    $srv.StandardInput.Close()
    if (-not $srv.WaitForExit(5000)) { try { $srv.Kill() } catch {}; $failures.Add('mcp server did not exit on EOF') }
    if ($srv.HasExited -and $srv.ExitCode -ne 0) { $failures.Add("mcp server exit=$($srv.ExitCode)") }
} catch { $failures.Add("mcp session error: $($_.Exception.Message)") }
$memFirst = if ($memSamples.Count -gt 0) { $memSamples[0] } else { 0 }
$memLast = if ($memSamples.Count -gt 0) { $memSamples[$memSamples.Count - 1] } else { 0 }
$memMax = if ($memSamples.Count -gt 0) { ($memSamples | Measure-Object -Maximum).Maximum } else { 0 }
$handFirst = if ($handleSamples.Count -gt 0) { $handleSamples[0] } else { 0 }
$handLast = if ($handleSamples.Count -gt 0) { $handleSamples[$handleSamples.Count - 1] } else { 0 }
$sorted = @($times | Sort-Object)
$median = if ($sorted.Count -gt 0) { $sorted[[int][Math]::Floor(($sorted.Count - 1) / 2)] } else { 0 }
$p95 = if ($sorted.Count -gt 0) { $sorted[[int][Math]::Floor(($sorted.Count - 1) * 0.95)] } else { 0 }
$residual = @(Get-ChildItem -LiteralPath $WorkDir -Recurse -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(\.pending-|\.tmp$|\.lock$|agent\.publish\.lock$|partial)' })
foreach ($f in $residual) { $failures.Add("residual: " + $f.FullName.Substring($WorkDir.Length).TrimStart('\/')) }
$positivePeaks = @($peaks | Where-Object { $_ -gt 0 })
$peakMax = if ($positivePeaks.Count -gt 0) { ($positivePeaks | Measure-Object -Maximum).Maximum } else { 0 }
$peakMin = if ($positivePeaks.Count -gt 0) { ($positivePeaks | Measure-Object -Minimum).Minimum } else { 0 }
$report = [ordered]@{
    schema = 'vbuilder.soak/1'
    ok = [bool]($failures.Count -eq 0)
    iterations = $Iterations
    invocations = $times.Count
    failures = @($failures)
    timing_ms = [ordered]@{ median = [Math]::Round($median, 3); p95 = [Math]::Round($p95, 3); max = [Math]::Round(($(if ($sorted.Count) { $sorted[-1] } else { 0 })), 3) }
    memory = [ordered]@{ sampled_invocations = $positivePeaks.Count; peak_bytes_max = [int64]$peakMax; peak_bytes_min_sampled = [int64]$peakMin; long_session_samples = $memSamples.Count; long_session_first_bytes = [int64]$memFirst; long_session_last_bytes = [int64]$memLast; long_session_max_bytes = [int64]$memMax; handles_first = [int]$handFirst; handles_last = [int]$handLast; mcp_requests_ok = $mcpRequests }
    operations = [ordered]@{ opens = $switches; edits = $edits; edits_ok = $edits_ok; undos = $undos; undos_ok = $undos_ok; switches = $switches; switches_ok = $switches_ok; installs = $installs; installs_ok = $installs_ok; unloads = $unloads; unloads_ok = $unloads_ok }
    residual_files = @($residual | ForEach-Object { $_.FullName.Substring($WorkDir.Length).TrimStart('\/') })
    workdir = $WorkDir
}
$reportPath = Join-Path $WorkDir 'report.json'
$report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $reportPath -Encoding utf8
Write-Host ($report | ConvertTo-Json -Depth 10 -Compress)
if (!$report.ok) { exit 1 } else { exit 0 }
