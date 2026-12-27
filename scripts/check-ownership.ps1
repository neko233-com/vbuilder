#requires -Version 7.0
<#
.SYNOPSIS
  Ownership diagnostic baseline for the main CLI, desktop and seven legacy kernel modules (VB-041/042).
.DESCRIPTION
  Runs wang check on each target, archives per-target function/struct counts and ownership diagnostic
  categories, and fails when new diagnostics appear. Use -UpdateBaseline after an intentional elimination.
#>
[CmdletBinding()]
param(
    [string]$WangExe = "",
    [string]$BaselinePath = "",
    [switch]$UpdateBaseline
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrEmpty($WangExe)) { $WangExe = $env:WANG_EXE }
if ([string]::IsNullOrEmpty($WangExe)) { $WangExe = Join-Path $PSScriptRoot '..' 'build' 'wang-toolchain' 'release' 'wang.exe' }
if (!(Test-Path -LiteralPath $WangExe -PathType Leaf)) { Write-Error "Wang compiler not found: $WangExe"; exit 1 }
$WangExe = (Resolve-Path -LiteralPath $WangExe).Path
if ([string]::IsNullOrEmpty($BaselinePath)) { $BaselinePath = Join-Path $PSScriptRoot 'ownership-baseline.json' }
$env:WANG_HOME = Join-Path $repoRoot 'build/wang-home'
$targets = @(
    'src/main.wang','src/gui.wang',
    'src/Csg.wang','src/CsgKernel.wang','src/Bvh.wang',
    'src/Modeling.wang','src/PolyMesh.wang','src/Unwrap.wang','src/Subdiv.wang'
)
function Get-Category([string]$line) {
    $m = [regex]::Match($line, '\[(E_[A-Z0-9_]+)\]')
    if ($m.Success) { return $m.Groups[1].Value }
    if ($line -match 'ownership check failed') { return 'OWNERSHIP_FAILED' }
    if ($line -match 'ownership:') { return 'OWNERSHIP' }
    if ($line -match 'error:') { return 'COMPILE_ERROR' }
    return 'DIAGNOSTIC'
}
Push-Location $repoRoot
try {
    $report = [ordered]@{ schema = 'vbuilder.ownership-baseline/1'; compiler = (& $WangExe version 2>$null | Select-Object -First 1); targets = [ordered]@{} }
    $failed = $false
    foreach ($target in $targets) {
        $out = (& $WangExe check $target 2>&1 | Out-String)
        $rc = $LASTEXITCODE
        $lines = $out -split "\r?\n"
        $counts = [regex]::Match($out, '^ok:\s+(\d+) module\(s\),\s+(\d+) function\(s\),\s+(\d+) struct\(s\)', [System.Text.RegularExpressions.RegexOptions]::Multiline)
        $ownershipOk = ($out -match 'ownership: ok \(single-owner model\)')
        $cats = [ordered]@{}
        $diagLines = @($lines | Where-Object { $_ -match '^\s*error:' })
        foreach ($dl in $diagLines) {
            $cat = Get-Category $dl
            if ($cats.Contains($cat)) { $cats[$cat] = [int]$cats[$cat] + 1 } else { $cats[$cat] = 1 }
        }
        if (-not $ownershipOk -and $diagLines.Count -eq 0) { $cats['OWNERSHIP'] = 1 }
        $entry = [ordered]@{
            modules = if ($counts.Success) { [int]$counts.Groups[1].Value } else { 0 }
            functions = if ($counts.Success) { [int]$counts.Groups[2].Value } else { 0 }
            structs = if ($counts.Success) { [int]$counts.Groups[3].Value } else { 0 }
            ownership_ok = [bool]$ownershipOk
            diagnostics = [ordered]@{ total = $diagLines.Count; categories = $cats }
        }
        $report.targets[$target] = $entry
        if (!$ownershipOk -or $diagLines.Count -gt 0) { $failed = $true }
    }
    if ($UpdateBaseline -or !(Test-Path -LiteralPath $BaselinePath)) {
        $report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $BaselinePath -Encoding utf8
        Write-Host "Ownership baseline written: $BaselinePath"
    } else {
        $baseline = Get-Content -Raw -LiteralPath $BaselinePath | ConvertFrom-Json -AsHashtable -Depth 10
        $newDiagnostics = @()
        $eliminated = @()
        foreach ($target in $targets) {
            $cur = $report.targets[$target]
            $old = $baseline.targets[$target]
            if (!$cur.ownership_ok) { $newDiagnostics += "$target ownership not ok" }
            if ($null -eq $old) { if ($cur.diagnostics.total -gt 0) { $newDiagnostics += "$target new target with $($cur.diagnostics.total) diagnostic(s)" }; continue }
            if ($cur.diagnostics.total -gt [int]$old.diagnostics.total) { $newDiagnostics += "$target diagnostics $($old.diagnostics.total) -> $($cur.diagnostics.total)" }
            $oldCats = if ($old.diagnostics.categories) { $old.diagnostics.categories } else { @{} }
            foreach ($k in $cur.diagnostics.categories.Keys) {
                $oldCount = if ($oldCats.ContainsKey($k)) { [int]$oldCats[$k] } else { 0 }
                if ([int]$cur.diagnostics.categories[$k] -gt $oldCount) { $newDiagnostics += "$target $k diagnostics $oldCount -> $($cur.diagnostics.categories[$k])" }
            }
            foreach ($k in $oldCats.Keys) {
                $curCount = if ($cur.diagnostics.categories.Contains($k)) { [int]$cur.diagnostics.categories[$k] } else { 0 }
                if ($curCount -lt [int]$oldCats[$k]) { $eliminated += "$target $k $($oldCats[$k]) -> $curCount" }
            }
        }
        if ($newDiagnostics.Count -gt 0) { $failed = $true }
        $summary = [ordered]@{ schema = 'vbuilder.ownership-result/1'; ok = [bool](-not $failed); new_diagnostics = $newDiagnostics; eliminated = $eliminated; targets = $report.targets }
        Write-Host ($summary | ConvertTo-Json -Depth 10 -Compress)
    }
    if ($failed) { exit 1 } else { exit 0 }
} finally { Pop-Location }
