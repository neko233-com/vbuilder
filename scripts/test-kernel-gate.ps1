#requires -Version 7.0
<#
.SYNOPSIS
  CSG kernel gate: degenerate/closed corpus, strict boolean correctness, and a performance
  baseline comparing the BVH kernel path against the legacy BSP fallback.
.DESCRIPTION
  Generates a small native Wang probe under build/kernel-gate/<run>/ (pure Wang, no Python),
  runs the same corpus with the default BVH kernel (per-case state reset) and with
  VB_CSG_KERNEL=bsp, compares strict watertightness, volume parity and elapsed time, and
  writes vbuilder.kernel-gate/1 JSON. It never retires or modifies the BSP fallback; the
  report says honestly whether the retirement gate currently passes.
.PARAMETER WangExe
  Wang release compiler (default build/wang-toolchain/release/wang[.exe]).
.PARAMETER AllowGateFailure
  Exit 0 even when the gate criteria fail (the report still records gate_passed=false).
#>
[CmdletBinding()]
param(
    [string]$WangExe = "",
    [switch]$AllowGateFailure
)
$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$ext = if ($IsWindows) { ".exe" } else { "" }
if ([string]::IsNullOrWhiteSpace($WangExe)) {
    $cand = Join-Path $repoRoot "build/wang-toolchain/release/wang$ext"
    if (-not (Test-Path -LiteralPath $cand -PathType Leaf)) {
        $cand = Join-Path $repoRoot "../wang/target/release/wang$ext"
    }
    $WangExe = $cand
}
if (-not (Test-Path -LiteralPath $WangExe -PathType Leaf)) { throw "Wang compiler not found: $WangExe" }
$WangExe = (Resolve-Path -LiteralPath $WangExe).Path
$stamp = Get-Date -Format "yyyyMMddHHmmssfff"
$work = Join-Path $repoRoot "build/kernel-gate/$stamp"
New-Item -ItemType Directory -Force -Path $work | Out-Null
$probeSrc = Join-Path $work "probe.wang"
$probeBinDir = Join-Path $work "probe-bin"
New-Item -ItemType Directory -Force -Path $probeBinDir | Out-Null
$probeExe = ""
$reportPath = Join-Path $work "kernel-gate-report.json"

$probe = @'
import os;
import "../../../src/Core.wang" as core;
import "../../../src/Primitives.wang" as prim;
import "../../../src/Ops.wang" as ops;
import "../../../src/Csg.wang" as csg;
import "../../../src/Diagnostics.wang" as diag;

fn measure_case(name: string, op: string, a: core.Mesh, b: core.Mesh, expect_empty: bool, expected: float64, tol: float64) -> json {
    let reps = 6;
    var m = core.new_mesh("");
    var dt = 0;
    for r in 0..reps {
        csg.reset_kernel_state();
        let t0 = os.monotonic_ms();
        if (op == "union") { m = csg.union(a, b); }
        else if (op == "cut") { m = csg.cut(a, b); }
        else { m = csg.intersect(a, b); }
        dt += os.monotonic_ms() - t0;
    }
    let d = diag.diagnose(m);
    let log = csg.kernel_fallback_log();
    let seam = Json.Get(log, "seam");
    var ok = false;
    if (expect_empty) {
        ok = m.tcount() == 0;
    } else {
        ok = d.watertight && d.boundary_edges == 0 && d.non_manifold_edges == 0 && d.inconsistent_edges == 0 && d.degenerate == 0 && d.finite && Math.Abs(d.volume - expected) <= tol;
    }
    var last_reason = "";
    let evs = Json.Get(log, "events");
    if (Json.Len(evs) > 0) {
        last_reason = Json.AsString(Json.Get(Json.Get(evs, "[0]"), "reason"));
    }
    let row = Json.Object();
    Json.Set(row, "name", Json.FromString(name));
    Json.Set(row, "op", Json.FromString(op));
    Json.Set(row, "expected_empty", Json.FromBool(expect_empty));
    Json.Set(row, "ok", Json.FromBool(ok));
    Json.Set(row, "watertight", Json.FromBool(d.watertight));
    Json.Set(row, "finite", Json.FromBool(d.finite));
    Json.Set(row, "boundary_edges", Json.FromI64(d.boundary_edges as int64));
    Json.Set(row, "non_manifold_edges", Json.FromI64(d.non_manifold_edges as int64));
    Json.Set(row, "inconsistent_edges", Json.FromI64(d.inconsistent_edges as int64));
    Json.Set(row, "degenerate", Json.FromI64(d.degenerate as int64));
    Json.Set(row, "volume", Json.FromF64(d.volume));
    Json.Set(row, "tris", Json.FromI64(m.tcount() as int64));
    Json.Set(row, "ms", Json.FromI64(dt as int64));
    Json.Set(row, "fallback_total", Json.FromI64(Json.AsI64(Json.Get(log, "total_fallbacks"))));
    Json.Set(row, "fallback_last_reason", Json.FromString(last_reason));
    Json.Set(row, "seam_points", Json.FromI64(Json.AsI64(Json.Get(seam, "shared_points"))));
    Json.Set(row, "seam_propagations", Json.FromI64(Json.AsI64(Json.Get(seam, "topological_propagations"))));
    return row;
}

fn degenerate_cutter() -> core.Mesh {
    let m = core.new_mesh("degenerate_cutter");
    m.add_vert(0.0, 0.0, 0.0);
    m.add_vert(1.0, 0.0, 0.0);
    m.add_vert(2.0, 0.0, 0.0);
    m.add_tri(0, 1, 2);
    return m;
}

fn main() {
    let cases = Json.Array();
    let b2 = prim.box(2.0, 2.0, 2.0);
    let b2x = ops.translate(b2, 1.0, 0.5, 0.3);
    Json.Push(cases, measure_case("box_box_union", "union", b2, b2x, false, 13.45, 0.01));
    let b2s = ops.translate(b2, 1.0, 0.0, 0.0);
    Json.Push(cases, measure_case("box_box_cut", "cut", b2, b2s, false, 4.0, 0.0001));
    let b2i = ops.translate(b2, 0.8, 0.0, 0.0);
    Json.Push(cases, measure_case("box_box_intersect", "intersect", b2, b2i, false, 4.8, 0.0001));
    let c1 = prim.cyl(1.0, 2.0, 24);
    let c2 = prim.cyl(0.5, 3.0, 24);
    Json.Push(cases, measure_case("cyl_hole_cut", "cut", c1, c2, false, 4.71239, 0.1));
    let b2c = prim.box(2.0, 2.0, 2.0);
    let hole = prim.cyl(0.5, 4.0, 24);
    Json.Push(cases, measure_case("box_cyl_cut", "cut", b2c, hole, false, 6.42920, 0.05));
    let b2touch = ops.translate(b2, 2.0, 0.0, 0.0);
    Json.Push(cases, measure_case("coplanar_face_union", "union", b2, b2touch, false, 16.0, 0.0001));
    Json.Push(cases, measure_case("touching_bar_cut", "cut", b2, b2touch, false, 8.0, 0.0001));
    let far = ops.translate(prim.box(1.0, 1.0, 1.0), 10.0, 0.0, 0.0);
    Json.Push(cases, measure_case("disjoint_union", "union", prim.box(1.0, 1.0, 1.0), far, false, 2.0, 0.0001));
    let sliver = prim.box(0.02, 2.2, 2.2);
    Json.Push(cases, measure_case("sliver_cut", "cut", b2, sliver, false, 7.92, 0.02));
    Json.Push(cases, measure_case("empty_intersect", "intersect", prim.box(1.0, 1.0, 1.0), far, true, 0.0, 0.0));
    Json.Push(cases, measure_case("coincident_intersect", "intersect", b2, b2, false, 8.0, 0.0001));
    let big = prim.box(4.0, 4.0, 4.0);
    let cavity = prim.box(2.0, 2.0, 2.0);
    Json.Push(cases, measure_case("nested_cut", "cut", big, cavity, false, 56.0, 0.001));
    let overlap = ops.translate(b2, 1.99, 0.0, 0.0);
    Json.Push(cases, measure_case("thin_overlap_union", "union", b2, overlap, false, 15.96, 0.01));
    Json.Push(cases, measure_case("degenerate_cutter_cut", "cut", b2, degenerate_cutter(), false, 8.0, 0.001));
    var total_ms = 0;
    var fallback_total = 0;
    var all_ok = true;
    for i in 0..Json.Len(cases) {
        let row = Json.Get(cases, "[" + ToString(i) + "]");
        total_ms += Json.AsI64(Json.Get(row, "ms")) as int32;
        fallback_total += Json.AsI64(Json.Get(row, "fallback_total")) as int32;
        if (!Json.AsBool(Json.Get(row, "ok"))) { all_ok = false; }
    }
    let root = Json.Object();
    Json.Set(root, "schema", Json.FromString("vbuilder.kernel_gate_probe/1"));
    var envk = os.env("VB_CSG_KERNEL");
    if (envk == "") { envk = "default"; }
    Json.Set(root, "mode", Json.FromString(envk));
    Json.Set(root, "cases", cases);
    Json.Set(root, "total_ms", Json.FromI64(total_ms as int64));
    Json.Set(root, "fallback_total", Json.FromI64(fallback_total as int64));
    Json.Set(root, "all_cases_ok", Json.FromBool(all_ok));
    os.stdio_write("stdout", Json.Stringify(root) + "\n");
}
'@
Set-Content -LiteralPath $probeSrc -Value $probe -Encoding utf8

$buildLog = Join-Path $work "build.log"
& $WangExe build-bin $probeSrc --backend native --no-plugins -o $probeBinDir *> $buildLog
if ($LASTEXITCODE -ne 0) {
    Get-Content -LiteralPath $buildLog | Write-Host
    throw "probe build failed (exit $LASTEXITCODE); log: $buildLog"
}
$builtExe = Get-ChildItem -LiteralPath $probeBinDir -Filter "*.exe" -File | Select-Object -First 1
if ($null -eq $builtExe) {
    Get-Content -LiteralPath $buildLog | Write-Host
    throw "probe build produced no executable in $probeBinDir"
}
$probeExe = $builtExe.FullName

$oldEnv = $env:VB_CSG_KERNEL
$oldDebug = $env:VB_CSG_DEBUG
$env:VB_CSG_DEBUG = "0"
function Invoke-Probe([string]$Mode) {
    if ($Mode -eq "bsp") { $env:VB_CSG_KERNEL = "bsp" } else { Remove-Item Env:VB_CSG_KERNEL -ErrorAction SilentlyContinue }
    $outPath = Join-Path $work "probe-$Mode.out.json"
    $errPath = Join-Path $work "probe-$Mode.err.log"
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $probeExe
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $psi.WorkingDirectory = $repoRoot
    $p = [System.Diagnostics.Process]::new()
    $p.StartInfo = $psi
    [void]$p.Start()
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $p.WaitForExit()
    $rc = $p.ExitCode
    $out = $outTask.GetAwaiter().GetResult()
    $err = $errTask.GetAwaiter().GetResult()
    $p.Dispose()
    Set-Content -LiteralPath $outPath -Value $out -Encoding utf8
    Set-Content -LiteralPath $errPath -Value $err -Encoding utf8
    if ($rc -ne 0) { throw "probe mode $Mode exited $rc; stderr: $err" }
    return ($out | ConvertFrom-Json -Depth 30)
}
try {
    $kernel = Invoke-Probe "kernel"
    $bsp = Invoke-Probe "bsp"
} finally {
    if ($null -eq $oldEnv) { Remove-Item Env:VB_CSG_KERNEL -ErrorAction SilentlyContinue } else { $env:VB_CSG_KERNEL = $oldEnv }
    if ($null -eq $oldDebug) { Remove-Item Env:VB_CSG_DEBUG -ErrorAction SilentlyContinue } else { $env:VB_CSG_DEBUG = $oldDebug }
}

$bspByName = @{}
foreach ($c in $bsp.cases) { $bspByName[[string]$c.name] = $c }
$rows = New-Object System.Collections.Generic.List[object]
$strictAll = [bool]$kernel.all_cases_ok
$bspBaselineOk = $true
$volumeParity = $true
$finiteAll = $true
$maxDiff = 0.0
$logK = New-Object System.Collections.Generic.List[double]
$logB = New-Object System.Collections.Generic.List[double]
foreach ($kc in $kernel.cases) {
    $bc = $bspByName[[string]$kc.name]
    if ($null -eq $bc) { throw "BSP probe missing case $($kc.name)" }
    $volDiff = [Math]::Abs([double]$kc.volume - [double]$bc.volume)
    $volTol = [Math]::Max(1e-5, 1e-5 * [Math]::Abs([double]$bc.volume))
    if (-not [bool]$bc.ok) { $bspBaselineOk = $false }
    if ([bool]$bc.ok -and $volDiff -gt $maxDiff) { $maxDiff = $volDiff }
    if ([bool]$bc.ok -and $volDiff -gt $volTol) { $volumeParity = $false }
    if (-not [bool]$kc.finite) { $finiteAll = $false }
    $logK.Add([Math]::Max([double]$kc.ms, 0.001))
    $logB.Add([Math]::Max([double]$bc.ms, 0.001))
    $rows.Add([ordered]@{
        name = $kc.name
        op = $kc.op
        kernel_ok = [bool]$kc.ok
        bsp_ok = [bool]$bc.ok
        bsp_baseline_valid = [bool]$bc.ok
        kernel_watertight = [bool]$kc.watertight
        bsp_watertight = [bool]$bc.watertight
        kernel_tris = [int]$kc.tris
        bsp_tris = [int]$bc.tris
        kernel_ms = [double]$kc.ms
        bsp_ms = [double]$bc.ms
        volume_kernel = [double]$kc.volume
        volume_bsp = [double]$bc.volume
        volume_diff = [Math]::Round($volDiff, 9)
        volume_parity_ok = ($volDiff -le $volTol)
        fallback_total = [int]$kc.fallback_total
        fallback_last_reason = [string]$kc.fallback_last_reason
        seam_points = [int]$kc.seam_points
        seam_propagations = [int]$kc.seam_propagations
    })
}
function GeoMean([System.Collections.Generic.List[double]]$vals) {
    if ($vals.Count -eq 0) { return 0.0 }
    $sum = 0.0
    foreach ($v in $vals) { $sum += [Math]::Log([Math]::Max($v, 1e-9)) }
    return [Math]::Round([Math]::Exp($sum / $vals.Count), 4)
}
$geoK = GeoMean $logK
$geoB = GeoMean $logB
$fallbacksZero = ([int]$kernel.fallback_total -eq 0)
$perfOk = ($geoK -le $geoB)
$criteria = [ordered]@{
    all_cases_strict = $strictAll
    all_outputs_finite = $finiteAll
    bsp_baseline_all_ok = $bspBaselineOk
    'volume_parity_1e-5_vs_bsp_valid_cases' = $volumeParity
    max_volume_diff = [Math]::Round($maxDiff, 9)
    kernel_fallbacks_zero = $fallbacksZero
    kernel_fallback_total = [int]$kernel.fallback_total
    geomean_not_slower_than_bsp = $perfOk
    kernel_geomean_ms = $geoK
    bsp_geomean_ms = $geoB
    kernel_total_ms = [int]$kernel.total_ms
    bsp_total_ms = [int]$bsp.total_ms
    total_not_slower_than_bsp = ([int]$kernel.total_ms -le [int]$bsp.total_ms)
}
$gatePassed = $strictAll -and $finiteAll -and $volumeParity -and $fallbacksZero -and $perfOk
$report = [ordered]@{
    schema = "vbuilder.kernel-gate/1"
    timestamp = (Get-Date).ToString("o")
    platform = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
    arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    wang_exe = $WangExe
    bsp_retired = $false
    gate_passed = [bool]$gatePassed
    note = $(if ($gatePassed) { "All gate criteria met; BSP fallback still retained by policy until an explicit retirement decision." } else { "Gate NOT met; legacy BSP fallback must remain. See failing criteria and per-case rows." })
    criteria = $criteria
    cases = $rows.ToArray()
    artifacts = @{ probe_source = $probeSrc; probe_binary = $probeExe; kernel_probe_json = (Join-Path $work "probe-kernel.out.json"); bsp_probe_json = (Join-Path $work "probe-bsp.out.json") }
}
$report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $reportPath -Encoding utf8

Write-Host ("kernel-gate: strict={0} finite={1} bsp_baseline_ok={2} volume_parity={3} fallbacks={4} geomean_ms kernel={5} bsp={6} total_ms kernel={7} bsp={8}" -f $strictAll, $finiteAll, $bspBaselineOk, $volumeParity, $kernel.fallback_total, $geoK, $geoB, $kernel.total_ms, $bsp.total_ms)
foreach ($r in $rows) {
    if (-not $r.kernel_ok -or -not $r.bsp_ok -or -not $r.volume_parity_ok -or $r.fallback_total -gt 0) {
        Write-Host ("  case {0}: kernel_ok={1} bsp_ok={2} vol_diff={3} fallback={4} {5} kernel_tris={6} bsp_tris={7}" -f $r.name, $r.kernel_ok, $r.bsp_ok, $r.volume_diff, $r.fallback_total, $r.fallback_last_reason, $r.kernel_tris, $r.bsp_tris)
    }
}
Write-Host ("gate_passed={0} report={1}" -f $gatePassed, $reportPath)
if (-not $gatePassed -and -not $AllowGateFailure) { exit 1 }
exit 0