#requires -Version 7.0
<#
.SYNOPSIS
  Reproducible vbuilder (and optional Bob v1.1.1 head-to-head) benchmark in pure PowerShell 7.
.DESCRIPTION
  Times full process wall-clock (start to exit) via System.Diagnostics.Process, excluding shell pipeline noise.
  Runs geometry timing on all 17 translated tasks in bench/tasks, plus optional preview render timing on 5 tasks.
  Reports strict watertight + volume-parity pass status honestly (failures are kept in the report, never dropped).
.PARAMETER Binary
  vbuilder binary path (default build/bin/vbuilder-cli or .exe on Windows).
.PARAMETER BobExe
  Optional path to Bob binary (Bndrwe/bob v1.1.1). Without it, only vbuilder timings are measured.
.PARAMETER Iterations
  Timed runs per task (median is reported). Default 15.
.PARAMETER Warmup
  Untimed warmup runs per task. Default 3.
.PARAMETER OutJson
  Output JSON path (default build/bench/results.json).
.PARAMETER SkipRender
  Skip preview render timing.
#>
[CmdletBinding()]
param(
    [string]$Binary = "",
    [string]$BobExe = "",
    [int]$Iterations = 15,
    [int]$Warmup = 3,
    [string]$WorkDir = "",
    [string]$OutJson = "",
    [switch]$SkipRender
)
$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Binary)) {
    $Binary = Join-Path $repoRoot "build/bin/vbuilder-cli"
    if ($IsWindows) { $Binary += ".exe" }
}
$Binary = (Resolve-Path $Binary).Path
if (-not [string]::IsNullOrWhiteSpace($BobExe)) { $BobExe = (Resolve-Path $BobExe).Path }
if ([string]::IsNullOrWhiteSpace($WorkDir)) { $WorkDir = Join-Path $repoRoot "build/bench" }
if ([string]::IsNullOrWhiteSpace($OutJson)) { $OutJson = Join-Path $WorkDir "results.json" }
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
$OutJsonDir = Split-Path -Parent $OutJson
if ($OutJsonDir) { New-Item -ItemType Directory -Force -Path $OutJsonDir | Out-Null }

function Invoke-Once([string]$Exe, [string[]]$Arguments) {
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Exe
    foreach ($a in $Arguments) { $psi.ArgumentList.Add($a) }
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $psi.WorkingDirectory = (Get-Location).Path
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $p = [System.Diagnostics.Process]::new()
    $p.StartInfo = $psi
    [void]$p.Start()
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $p.WaitForExit()
    $sw.Stop()
    $rc = $p.ExitCode
    $stdout = $outTask.GetAwaiter().GetResult()
    $stderr = $errTask.GetAwaiter().GetResult()
    $p.Dispose()
    return @{ rc = $rc; ms = $sw.Elapsed.TotalMilliseconds; out = $stdout; err = $stderr }
}

function Measure-Cmd([string]$Exe, [string[]]$Arguments, [int]$Count, [int]$Warm) {
    $samples = New-Object System.Collections.Generic.List[double]
    for ($i = 0; $i -lt ($Count + $Warm); $i++) {
        $r = Invoke-Once $Exe $Arguments
        if ($i -ge $Warm) { $samples.Add([Math]::Round($r.ms, 3)) }
    }
    $sorted = @($samples | Sort-Object)
    $median = $sorted[[int][Math]::Floor(($sorted.Count - 1) * 0.5)]
    $min = $sorted[0]
    return @{ median_ms = $median; min_ms = $min; samples_ms = @($samples) }
}

function Median-Of([double[]]$vals) {
    if ($vals.Count -eq 0) { return 0.0 }
    $s = @($vals | Sort-Object)
    return [double]$s[[int][Math]::Floor(($s.Count - 1) * 0.5)]
}

function GeoMean([double[]]$vals) {
    if ($vals.Count -eq 0) { return 0.0 }
    $sum = 0.0
    foreach ($v in $vals) { $sum += [Math]::Log($v) }
    return [Math]::Round([Math]::Exp($sum / $vals.Count), 3)
}

function Inspect-Glb([string]$Path) {
    if (-not (Test-Path $Path)) { return @{ ok = $false; tris = 0; watertight = $false; volume = 0.0 } }
    $r = Invoke-Once $Binary @("inspect", $Path, "--json")
    if ($r.rc -ne 0) { return @{ ok = $false; tris = 0; watertight = $false; volume = 0.0 } }
    $j = $r.out | ConvertFrom-Json
    $vol = 0.0
    if ($null -ne $j.parts) {
        foreach ($prop in $j.parts.PSObject.Properties) { $vol += [double]$prop.Value.volume }
    }
    return @{ ok = $true; tris = [int]$j.total_faces; watertight = [bool]$j.all_watertight; volume = $vol }
}

$arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
$osDesc = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
$proc = ""
if ($IsMacOS) { $proc = (sysctl -n machdep.cpu.brand_string 2>$null) }
elseif (-not $IsWindows) { $proc = (Get-Content /proc/cpuinfo -ErrorAction SilentlyContinue | Where-Object { $_ -match 'model name' } | Select-Object -First 1) -replace '.*:\s*', '' }
if ([string]::IsNullOrWhiteSpace($proc)) { $proc = $env:PROCESSOR_IDENTIFIER }
$machineLabel = "$osDesc ($arch) CPU=$proc"

$vbVer = (Invoke-Once $Binary @("--version")).out.Trim()
$bobVer = ""
$bobCold = $null
$vbCold = Measure-Cmd $Binary @("--version") $Iterations $Warmup
if ($BobExe) {
    $bobVer = (Invoke-Once $BobExe @("version")).out.Trim()
    $bobCold = Measure-Cmd $BobExe @("version") $Iterations $Warmup
}

$names = @(Get-Content (Join-Path $repoRoot "bench/tasks/tasks.json") -Raw | ConvertFrom-Json)
$taskRows = New-Object System.Collections.Generic.List[object]
foreach ($name in $names) {
    $vbScript = Join-Path $repoRoot "bench/tasks/vbuilder/$name.vbuilder"
    $bobPipe = Join-Path $repoRoot "bench/tasks/bob/$name.pipe"
    $vbGlb = Join-Path $WorkDir "$name.vb.glb"
    $vbArgs = @("eval", $vbScript, "-o", $vbGlb, "--json")
    $vbEval = Invoke-Once $Binary $vbArgs
    $vbTime = Measure-Cmd $Binary $vbArgs $Iterations $Warmup
    $vbInsp = Inspect-Glb $vbGlb
    $vbVerOut = Invoke-Once $Binary @("verify", $vbScript, "--json")
    $vbCheckOk = $false
    try { $vbCheckOk = [bool](($vbVerOut.out | ConvertFrom-Json).ok) } catch { $vbCheckOk = $false }

    $row = [ordered]@{
        task = $name
        vb_wall_ms = $vbTime.median_ms
        vb_min_ms = $vbTime.min_ms
        vb_verify_ok = $vbCheckOk
        vb_watertight = $vbInsp.watertight
        vb_tris = $vbInsp.tris
        vb_glb_bytes = if (Test-Path $vbGlb) { (Get-Item $vbGlb).Length } else { 0 }
        bob_wall_ms = $null
        bob_min_ms = $null
        bob_tris = $null
        vol_diff_pct = $null
        strict_match = $false
    }
    if ($BobExe) {
        $bobGlb = Join-Path $WorkDir "$name.bob.glb"
        $bobArgs = @("eval", $bobPipe, "--out", $bobGlb, "--json")
        Invoke-Once $BobExe $bobArgs | Out-Null
        $bobTime = Measure-Cmd $BobExe $bobArgs $Iterations $Warmup
        $bobInsp = Inspect-Glb $bobGlb
        $row.bob_wall_ms = $bobTime.median_ms
        $row.bob_min_ms = $bobTime.min_ms
        $row.bob_tris = $bobInsp.tris
        if ($vbInsp.ok -and $bobInsp.ok -and $bobInsp.volume -ne 0) {
            $diff = [Math]::Abs($vbInsp.volume - $bobInsp.volume) / [Math]::Abs($bobInsp.volume) * 100.0
            $row.vol_diff_pct = [Math]::Round($diff, 4)
        } else {
            $row.vol_diff_pct = 100.0
        }
        $row.strict_match = ($vbCheckOk -and $vbInsp.watertight -and $bobInsp.watertight -and $row.vol_diff_pct -lt 2.0)
    } else {
        $row.strict_match = ($vbCheckOk -and $vbInsp.watertight)
    }
    $taskRows.Add([pscustomobject]$row)
    Write-Host ("  {0,-16} vb={1,8:N2} ms" -f $name, $row.vb_wall_ms -replace $null, "") -NoNewline
    if ($BobExe) { Write-Host ("  bob={0,6:N2} ms  volDiff={1:N2}%  strict={2}" -f $row.bob_wall_ms, $row.vol_diff_pct, $row.strict_match) } else { Write-Host "" }
}

$renderRows = New-Object System.Collections.Generic.List[object]
if (-not $SkipRender) {
    foreach ($name in @("hollow_cube", "table_frame", "l_bracket", "bolt", "crossed_cyls")) {
        $vbScript = Join-Path $repoRoot "bench/tasks/vbuilder/$name.vbuilder"
        $bobPipe = Join-Path $repoRoot "bench/tasks/bob/$name.pipe"
        $vbPng = Join-Path $WorkDir "$name.vb.png"
        $vbRt = (Measure-Cmd $Binary @("eval", $vbScript, "--render", $vbPng, "--size", "640x480") 5 1).median_ms
        $bobRt = $null
        if ($BobExe) {
            $bobPng = Join-Path $WorkDir "$name.bob.png"
            $bobRt = (Measure-Cmd $BobExe @("eval", $bobPipe, "--render", $bobPng, "--size", "640x480", "--spp", "16", "-q") 3 1).median_ms
        }
        $renderRows.Add([pscustomobject]@{ task = $name; vb_render_ms = $vbRt; bob_render_spp16_ms = $bobRt })
    }
}

$strictCount = @($taskRows | Where-Object { $_.strict_match }).Count
$summary = [ordered]@{
    schema = "vbuilder.bench/1"
    generated_at = (Get-Date).ToUniversalTime().ToString("o")
    machine = $machineLabel
    iterations = $Iterations
    warmup = $Warmup
    vb_version = $vbVer
    bob_version = $bobVer
    vb_bin_bytes = (Get-Item $Binary).Length
    bob_bin_bytes = if ($BobExe) { (Get-Item $BobExe).Length } else { $null }
    vb_cold_ms = $vbCold
    bob_cold_ms = $bobCold
    strict_match_count = $strictCount
    total_tasks = $taskRows.Count
    tasks = $taskRows
    renders = $renderRows
}
$summary | ConvertTo-Json -Depth 6 | Set-Content -Path $OutJson -Encoding UTF8
Write-Host ("BENCH-RESULT " + (@{ strict = $strictCount; total = $taskRows.Count; vb_cold_ms = $vbCold.median_ms; out = $OutJson } | ConvertTo-Json -Compress))
