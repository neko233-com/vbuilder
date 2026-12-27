#requires -Version 7.0
<#
.SYNOPSIS
  VB-200 consolidated release-candidate acceptance runner.
.DESCRIPTION
  Runs the release-candidate acceptance suites from a fresh per-run work directory and fresh
  empty VBUILDER_HOME per suite: ownership baseline, build check (+ optional -Rebuild),
  Quick/Native/Geometry tiers, studio-cli, desktop-journey, capability docs, repo hygiene,
  short soak, engine fixtures, platform sample report and release chain.
  Writes build/release-candidate/<run>/report.json with explicit passed/failed/untested/non-target
  lists. Supply -ReviewedFixture only after review to run the engine adapters. Modes:
    Full     - every suite (can take several minutes; includes Geometry tier / all native tests).
    Limited  - bounded mode: same suites except the heavy Geometry tier (marked untested/skipped)
               and a short soak; ok means executed scope passed, not full acceptance.
    SelfTest - pure PowerShell self checks of the runner/report logic, no product suites.
#>
[CmdletBinding()]
param(
    [ValidateSet('Full', 'Limited', 'SelfTest')]
    [string]$Mode = 'Full',
    [string]$Binary = '',
    [string]$GuiBinary = '',
    [string]$WangExe = '',
    [switch]$Rebuild,
    [switch]$ReviewedFixture,
    [switch]$UnityPipeline,
    [string]$UnrealLevel = '',
    [string]$UnrealLevelSha256 = '',
    [string]$RunId = '',
    [string]$BaselinePath = '',
    [int]$SoakIterations = 0,
    [int]$TimeoutSec = 1200
)
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }
$hostOs = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'other' }
$hostArch = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
$hostId = "$hostOs-$($hostArch.ToLowerInvariant())"
$pwshExe = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
if ($hostId -notin @('windows-x64','macos-arm64')) { throw 'Use Windows x64 or macOS arm64.' }
if ($UnityPipeline -and !$ReviewedFixture) { throw '-UnityPipeline requires -ReviewedFixture.' }
if ($UnrealLevel -or $UnrealLevelSha256) {
    if (!$ReviewedFixture -or !$UnrealLevel -or $UnrealLevel -match '^[\\/]{2}' -or $UnrealLevelSha256 -notmatch '^[a-fA-F0-9]{64}$') {
        throw 'A reviewed level requires -ReviewedFixture, -UnrealLevel and -UnrealLevelSha256.'
    }
    $UnrealLevel = (Resolve-Path -LiteralPath $UnrealLevel).Path
    if ([IO.Path]::GetFileName($UnrealLevel) -cne 'VBFirst.umap' -or
        (Get-FileHash -LiteralPath $UnrealLevel -Algorithm SHA256).Hash -ne $UnrealLevelSha256) {
        throw 'Expected the reviewed .umap fixture with its matching digest.'
    }
}

function Get-NormalizedPath {
    param([string]$Path, [string]$Root = $repoRoot)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $full = [IO.Path]::GetFullPath($Path)
    $rootFull = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    $sep = [IO.Path]::DirectorySeparatorChar
    if ($full.StartsWith($rootFull + $sep, [StringComparison]::OrdinalIgnoreCase)) {
        return ($full.Substring($rootFull.Length + 1) -replace '\\', '/')
    }
    return ($full -replace '\\', '/')
}
function Resolve-RepoPath {
    param([string]$Path)
    if ([IO.Path]::IsPathRooted($Path)) { return [IO.Path]::GetFullPath($Path) }
    return [IO.Path]::GetFullPath((Join-Path $repoRoot $Path))
}
function Get-Sha256File {
    param([string]$Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $fs = [IO.File]::OpenRead($Path)
        try { $hash = $sha.ComputeHash($fs) } finally { $fs.Dispose() }
        return ([BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}
function Limit-Text {
    param([string]$Text, [int]$Max = 1500)
    if ($null -eq $Text) { return '' }
    if ($Text.Length -le $Max) { return $Text }
    return $Text.Substring(0, $Max) + '...[truncated]'
}
function Invoke-ProcessCapture {
    param(
        [string]$Exe,
        [string[]]$Arguments,
        [string]$WorkingDirectory,
        [int]$TimeoutSec = 120,
        [hashtable]$EnvMap = $null
    )
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Exe
    foreach ($a in $Arguments) { $psi.ArgumentList.Add([string]$a) }
    $psi.WorkingDirectory = $WorkingDirectory
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    if ($EnvMap) {
        foreach ($k in $EnvMap.Keys) {
            if ($null -eq $EnvMap[$k]) { [void]$psi.Environment.Remove($k) }
            else { $psi.Environment[$k] = [string]$EnvMap[$k] }
        }
    }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    try { $p = [System.Diagnostics.Process]::Start($psi) }
    catch {
        return [pscustomobject]@{ exit = -1; stdout = ''; stderr = $_.Exception.Message; ms = 0; timed_out = $false; start_error = $true }
    }
    try { $p.StandardInput.Close() } catch { }
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $exited = $p.WaitForExit($TimeoutSec * 1000)
    if (-not $exited) {
        try { $p.Kill($true) } catch { }
        try { [void]$p.WaitForExit(5000) } catch { }
    }
    $out = $outTask.GetAwaiter().GetResult()
    $err = $errTask.GetAwaiter().GetResult()
    $sw.Stop()
    return [pscustomobject]@{
        exit = $(if ($exited) { $p.ExitCode } else { -1 })
        stdout = $out
        stderr = $err
        ms = [int64]$sw.ElapsedMilliseconds
        timed_out = (-not $exited)
        start_error = $false
    }
}
function ConvertFrom-JsonAny {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    try { return ($Text | ConvertFrom-Json -AsHashtable -Depth 80) } catch { }
    $lines = @($Text -split "\r?\n" | Where-Object { $_.Trim().Length -gt 0 })
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        $line = $lines[$i].Trim()
        if ($line.StartsWith('{')) { try { return ($line | ConvertFrom-Json -AsHashtable -Depth 80) } catch { } }
    }
    return $null
}
function Get-MarkerJson {
    param([string]$Text, [string]$Marker)
    $lines = @($Text -split "\r?\n")
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        $line = $lines[$i].Trim()
        if ($line.StartsWith($Marker)) {
            $json = $line.Substring($Marker.Length).Trim()
            try { return ($json | ConvertFrom-Json -AsHashtable -Depth 80) } catch { return $null }
        }
    }
    return $null
}
function Get-LastJsonWithSchema {
    param([string]$Text, [string]$Schema)
    $lines = @($Text -split "\r?\n")
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        $line = $lines[$i].Trim()
        if ($line.StartsWith('{')) {
            try {
                $j = $line | ConvertFrom-Json -AsHashtable -Depth 80
                if ($j -and $j['schema'] -eq $Schema) { return $j }
            } catch { }
        }
    }
    return $null
}
function Get-LastLinePath {
    param([string]$Text)
    $lines = @($Text -split "\r?\n" | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -gt 0 })
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        $cand = $lines[$i]
        $full = if ([IO.Path]::IsPathRooted($cand)) { $cand } else { Join-Path $repoRoot $cand }
        if ($cand -match '\.json$' -and (Test-Path -LiteralPath $full -PathType Leaf)) { return [IO.Path]::GetFullPath($full) }
    }
    return ''
}
$fullSuites = @('ownership_baseline', 'build_check', 'tier_quick', 'tier_native', 'tier_geometry', 'studio_cli', 'desktop_journey', 'capability_docs', 'hygiene', 'soak', 'engine_fixture_report', 'platform_report', 'release_chain')
$limitedSuites = @('ownership_baseline', 'build_check', 'tier_quick', 'tier_native', 'studio_cli', 'desktop_journey', 'capability_docs', 'hygiene', 'soak', 'engine_fixture_report', 'platform_report', 'release_chain')

if ([string]::IsNullOrWhiteSpace($RunId)) {
    $RunId = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6)
}
if ($RunId -notmatch '^[A-Za-z0-9._-]+$' -or $RunId -in @('.', '..')) { Write-Error "RunId contains unsupported characters: $RunId"; exit 1 }
$runDir = Join-Path $repoRoot "build/release-candidate/$RunId"
if (Test-Path -LiteralPath $runDir) {
    $existing = @(Get-ChildItem -LiteralPath $runDir -Force -ErrorAction SilentlyContinue)
    if ($existing.Count -gt 0) { Write-Error "Run directory already exists and is not empty: $runDir"; exit 1 }
}

function New-UnverifiedEngines {
    param([string]$Reason)
    foreach ($name in @('blackengine','unity','unreal')) {
        [ordered]@{
            engine = $name; detected = $false; status = 'untested'; import_verified = $false
            runtime_verified = $false; frame_compared = $false; reason = $Reason
        }
    }
}

function Get-EngineSuiteStatus {
    param($Report, [int]$ExitCode)
    if ($ExitCode -ne 0 -or !$Report -or $Report.schema -cne 'vbuilder.engine-fixtures/1' -or
        $Report.ok -isnot [bool] -or !$Report.ok -or $Report.engines.Count -ne 3 -or $Report.complete -isnot [bool]) {
        return 'fail'
    }
    $incomplete = $false
    foreach ($name in @('blackengine','unity','unreal')) {
        $items = @($Report.engines | Where-Object { $_.engine -ceq $name })
        if ($items.Count -ne 1) { return 'fail' }
        $row = $items[0]
        if ($row.status -eq 'untested') { $incomplete = $true; continue }
        if ($row.status -ne 'passed' -or $row.missing_metrics.Count -gt 0) { return 'fail' }
        foreach ($flag in @('import_verified','runtime_verified','frame_compared')) {
            if ($row[$flag] -isnot [bool] -or !$row[$flag]) { return 'fail' }
        }
    }
    if ($incomplete -eq $Report.complete) { return 'fail' }
    if ($incomplete) { return 'untested' }
    return 'pass'
}

if ($Mode -eq 'SelfTest') {
    $startedAt = (Get-Date).ToUniversalTime()
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    New-Item -ItemType Directory -Force -Path (Join-Path $runDir 'work/empty-home'), (Join-Path $runDir 'reports'), (Join-Path $runDir 'logs') | Out-Null
    $checks = [ordered]@{}
    $checks['full_plan_has_required_suites'] = (@('ownership_baseline', 'build_check', 'tier_quick', 'tier_native', 'tier_geometry', 'studio_cli', 'desktop_journey', 'capability_docs', 'hygiene', 'soak', 'engine_fixture_report', 'platform_report', 'release_chain') | Where-Object { $fullSuites -notcontains $_ }).Count -eq 0
    $checks['limited_plan_omits_geometry_only'] = (($limitedSuites -notcontains 'tier_geometry') -and ($fullSuites.Count - $limitedSuites.Count -eq 1) -and (@($limitedSuites | Where-Object { $fullSuites -notcontains $_ }).Count -eq 0))
    $checks['normalized_run_path'] = ((Get-NormalizedPath (Join-Path $runDir 'x') $repoRoot).StartsWith('build/release-candidate/'))
    $selfEngines = @(New-UnverifiedEngines 'SelfTest mode only')
    $checks.engine_suite_in_both_plans = ($fullSuites -contains 'engine_fixture_report' -and $limitedSuites -contains 'engine_fixture_report')
    $checks.engine_entries_unverified = ($selfEngines.Count -eq 3 -and @($selfEngines | Where-Object { $_.status -ne 'untested' -or $_.runtime_verified -or $_.import_verified }).Count -eq 0)
    $checks.engine_adapters_present = @($selfEngines | Where-Object { !(Test-Path -LiteralPath (Join-Path $PSScriptRoot "invoke-$($_.engine)-fixture.ps1") -PathType Leaf) }).Count -eq 0
    $sample = @{ schema = 'vbuilder.engine-fixtures/1'; ok = $true; complete = $false; engines = $selfEngines }
    $checks.incomplete_engines_not_passed = (Get-EngineSuiteStatus $sample 0) -eq 'untested'
    $sample.complete = $true
    $checks.false_completion_rejected = (Get-EngineSuiteStatus $sample 0) -eq 'fail'
    $sample.engines = @(New-UnverifiedEngines 'Synthetic self-check')
    foreach ($row in $sample.engines) {
        $row.status = 'passed'; $row.import_verified = $true; $row.runtime_verified = $true; $row.frame_compared = $true
    }
    $checks.valid_complete_report = (Get-EngineSuiteStatus $sample 0) -eq 'pass'
    $sample.engines[1].frame_compared = $false
    $checks.missing_comparison_rejected = (Get-EngineSuiteStatus $sample 0) -eq 'fail'
    $checks['self_test_work_home_empty'] = (@(Get-ChildItem -LiteralPath (Join-Path $runDir 'work/empty-home') -Force -ErrorAction SilentlyContinue).Count -eq 0)
    $selfTestOk = -not ($checks.Values -contains $false)
    $suiteEntries = [System.Collections.Generic.List[object]]::new()
    $suiteEntries.Add([ordered]@{ name = 'self_test'; status = $(if ($selfTestOk) { 'pass' } else { 'fail' }); exit_code = 0; ms = [int64]$sw.ElapsedMilliseconds; log = ''; report = ''; summary = [ordered]@{ checks = $checks.Count }; details = $checks; reason = '' })
    foreach ($s in $fullSuites) {
        $suiteEntries.Add([ordered]@{ name = $s; status = 'untested'; exit_code = $null; ms = 0; log = ''; report = ''; summary = $null; details = $null; reason = 'not executed in SelfTest mode' })
    }
    $passedItems = [System.Collections.Generic.List[string]]::new()
    $failedItems = [System.Collections.Generic.List[string]]::new()
    $untestedItems = [System.Collections.Generic.List[string]]::new()
    if ($selfTestOk) { $passedItems.Add('suite:self_test') } else { $failedItems.Add('suite:self_test') }
    foreach ($s in $fullSuites) { $untestedItems.Add("suite:$($s):untested") }
    $untestedItems.Add('platform:windows-x64:untested')
    $untestedItems.Add('platform:macos-arm64:untested')
    $nonTarget = @('platform:linux-x64', 'platform:linux-arm64')
    $sw.Stop()
    $finishedAt = (Get-Date).ToUniversalTime()
    $report = [ordered]@{
        schema = 'vbuilder.release-candidate/1'
        generated_at = $finishedAt.ToString('o')
        started_at = $startedAt.ToString('o')
        finished_at = $finishedAt.ToString('o')
        duration_ms = [int64]$sw.ElapsedMilliseconds
        mode = 'SelfTest'
        run_id = $RunId
        ok = [bool]$selfTestOk
        full_suite_run_complete = $false
        environment = [ordered]@{ id = $hostId; platform = $hostOs; arch = $hostArch; os_description = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription; powershell = $PSVersionTable.PSVersion.ToString() }
        invocation = [ordered]@{ mode = 'SelfTest'; rebuild = [bool]$Rebuild; full_command = 'pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode Full' }
        isolation = [ordered]@{ run_dir = Get-NormalizedPath $runDir; empty_home_entries = 0; per_suite_fresh_home = $true }
        suites = @($suiteEntries)
        engines = $selfEngines
        platforms = [ordered]@{
            'windows-x64' = [ordered]@{ status = 'untested'; scope = 'self-test'; reason = 'SelfTest mode only' }
            'macos-arm64' = [ordered]@{ status = 'untested'; scope = 'self-test'; reason = 'SelfTest mode only' }
            non_target = @('linux-x64', 'linux-arm64')
        }
        self_test = [ordered]@{ ok = [bool]$selfTestOk; checks = $checks }
        passed = @($passedItems)
        failed = @($failedItems)
        untested = @($untestedItems)
        non_target = $nonTarget
        summary = [ordered]@{ suites_total = $suiteEntries.Count; suites_passed = $(if ($selfTestOk) { 1 } else { 0 }); suites_failed = $(if ($selfTestOk) { 0 } else { 1 }); suites_untested = $fullSuites.Count; self_test_checks = $checks.Count; self_test_passed = @($checks.Values | Where-Object { $_ }).Count }
        limits = @('SelfTest validates only runner/report logic; it is not product acceptance.', 'Platform and engine acceptance remain untested in SelfTest mode.')
    }
    $reportPath = Join-Path $runDir 'report.json'
    $report | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $reportPath -Encoding utf8
    $out = [ordered]@{ schema = 'vbuilder.release-candidate.summary/1'; mode = 'SelfTest'; ok = [bool]$selfTestOk; self_test_passed = $report.summary.self_test_passed; self_test_checks = $checks.Count; report = Get-NormalizedPath $reportPath }
    Write-Host ('RELEASE-CANDIDATE-RESULT ' + ($out | ConvertTo-Json -Depth 8 -Compress))
    if ($selfTestOk) { exit 0 } else { exit 1 }
}

$startedAt = (Get-Date).ToUniversalTime()
$totalSw = [System.Diagnostics.Stopwatch]::StartNew()
New-Item -ItemType Directory -Force -Path $runDir, (Join-Path $runDir 'logs'), (Join-Path $runDir 'reports'), (Join-Path $runDir 'work/empty-home') | Out-Null
$initialHomeEntries = @(Get-ChildItem -LiteralPath (Join-Path $runDir 'work/empty-home') -Force -ErrorAction SilentlyContinue).Count

if ([string]::IsNullOrWhiteSpace($Binary)) { $Binary = Join-Path $repoRoot ('build/bin/vbuilder-cli' + $exeExt) }
if ([string]::IsNullOrWhiteSpace($GuiBinary)) { $GuiBinary = Join-Path $repoRoot ('build/bin/vbuilder' + $exeExt) }
if (-not (Test-Path -LiteralPath $Binary -PathType Leaf)) { Write-Error "CLI binary not found: $Binary (build it first: pwsh -NoProfile -File scripts/build.ps1)"; exit 1 }
if (-not (Test-Path -LiteralPath $GuiBinary -PathType Leaf)) { Write-Error "GUI binary not found: $GuiBinary (build it first: pwsh -NoProfile -File scripts/build.ps1)"; exit 1 }
$cliFull = (Resolve-Path -LiteralPath $Binary).Path
$guiFull = (Resolve-Path -LiteralPath $GuiBinary).Path

$baselineFull = ''
if (-not [string]::IsNullOrWhiteSpace($BaselinePath)) {
    $baselineFull = Resolve-RepoPath $BaselinePath
    if (-not (Test-Path -LiteralPath $baselineFull -PathType Leaf)) { Write-Error "Baseline JSON not found: $baselineFull"; exit 1 }
}

$compilerFull = ''
if (!$WangExe) { $WangExe = $env:WANG_EXE }
if (!$WangExe -and $IsWindows) { $WangExe = [Environment]::GetEnvironmentVariable('WANG_EXE','User') }
if (-not [string]::IsNullOrWhiteSpace($WangExe)) {
    if (Test-Path -LiteralPath $WangExe -PathType Leaf) { $compilerFull = (Resolve-Path -LiteralPath $WangExe).Path }
    else { Write-Error "Wang compiler not found: $WangExe"; exit 1 }
} else {
    $cand = Join-Path $repoRoot ('../wang/target/release/wang' + $exeExt)
    if (Test-Path -LiteralPath $cand -PathType Leaf) { $compilerFull = (Resolve-Path -LiteralPath $cand).Path }
}
$compilerVersion = ''
if ($compilerFull) {
    $vr = Invoke-ProcessCapture -Exe $compilerFull -Arguments @('version') -WorkingDirectory $repoRoot -TimeoutSec 30
    if ($vr.exit -eq 0) {
        $vlines = @($vr.stdout -split "\r?\n" | Where-Object { $_.Trim().Length -gt 0 })
        if ($vlines.Count -gt 0) { $compilerVersion = $vlines[0].Trim() }
    }
}

$preflightHome = Join-Path $runDir 'work/env/preflight/vbuilder-home'
$preflightTmp = Join-Path $runDir 'work/env/preflight/tmp'
New-Item -ItemType Directory -Force -Path $preflightHome, $preflightTmp | Out-Null
$specPre = Invoke-ProcessCapture -Exe $cliFull -Arguments @('spec', '--json') -WorkingDirectory $repoRoot -TimeoutSec 60 -EnvMap @{ VBUILDER_HOME = $preflightHome; TEMP = $preflightTmp; TMP = $preflightTmp; TMPDIR = $preflightTmp }
$specPreJson = ConvertFrom-JsonAny $specPre.stdout
$cliVersion = if ($specPreJson -and $specPreJson['version']) { [string]$specPreJson['version'] } else { '' }

$script:repoRoot = $repoRoot
$script:pwshExe = $pwshExe
$script:runDir = $runDir
$script:cliFull = $cliFull
$script:guiFull = $guiFull
$script:compilerFull = $compilerFull
$script:TimeoutSec = $TimeoutSec
$script:suites = [System.Collections.Generic.List[object]]::new()

function New-SuiteEnv {
    param([string]$Name)
    $base = Join-Path $script:runDir "work/env/$Name"
    $homeDir = Join-Path $base 'vbuilder-home'
    $tmpDir = Join-Path $base 'tmp'
    New-Item -ItemType Directory -Force -Path $homeDir, $tmpDir | Out-Null
    return @{
        VBUILDER_HOME = $homeDir
        TEMP = $tmpDir
        TMP = $tmpDir
        TMPDIR = $tmpDir
    }
}
function Write-SuiteLog {
    param([string]$Name, [string]$Header, $Result)
    $logPath = Join-Path $script:runDir "logs/$Name.log"
    $lines = @("== $Header ==", "time: $(Get-Date -Format o)", "exit: $($Result.exit)", "ms: $($Result.ms)", "timed_out: $($Result.timed_out)", '--- stdout ---', $Result.stdout, '--- stderr ---', $Result.stderr)
    [IO.File]::WriteAllText($logPath, ($lines -join [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    return Get-NormalizedPath $logPath
}
function Add-SuiteResult {
    param([string]$Name, [string]$Status, [string]$Reason = '', $ExitCode = $null, [int64]$Ms = 0, [string]$LogRel = '', [string]$ReportRel = '', $Summary = $null, $Details = $null)
    $entry = [ordered]@{
        name = $Name
        status = $Status
        reason = $Reason
        exit_code = $ExitCode
        ms = [int64]$Ms
        log = $LogRel
        report = $ReportRel
        summary = $Summary
        details = $Details
    }
    $script:suites.Add($entry)
    $detailText = if ($Reason) { " - $Reason" } else { '' }
    Write-Host ("  [suite:$Status] $Name$detailText")
}
function Invoke-ScriptCommand {
    param([string]$Name, [string]$ScriptName, [string[]]$ScriptArgs, [int]$CommandTimeoutSec = 0)
    if ($CommandTimeoutSec -le 0) { $CommandTimeoutSec = $script:TimeoutSec }
    $envMap = New-SuiteEnv $Name
    $fullScript = Join-Path $script:repoRoot "scripts/$ScriptName"
    $argsList = @('-NoProfile', '-File', $fullScript) + $ScriptArgs
    $r = Invoke-ProcessCapture -Exe $script:pwshExe -Arguments $argsList -WorkingDirectory $script:repoRoot -TimeoutSec $CommandTimeoutSec -EnvMap $envMap
    $logRel = Write-SuiteLog $Name "$ScriptName $($ScriptArgs -join ' ')" $r
    return [pscustomobject]@{ result = $r; log = $logRel }
}
function Invoke-TierSuite {
    param([string]$Name, [string]$Tier)
    $argsList = @('-Tier', $Tier, '-Binary', $script:cliFull, '-GuiBinary', $script:guiFull)
    if ($script:compilerFull) { $argsList += @('-WangExe', $script:compilerFull) }
    $run = Invoke-ScriptCommand -Name $Name -ScriptName 'test-tier.ps1' -ScriptArgs $argsList
    $reportFull = Get-LastLinePath $run.result.stdout
    $j = if ($reportFull) { ConvertFrom-JsonAny (Get-Content -Raw -LiteralPath $reportFull) } else { $null }
    $ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok']
    $sum = if ($j) { [ordered]@{ tier = [string]$j['tier']; ok = [bool]$j['ok']; steps = @($j['steps']).Count } } else { $null }
    $reason = if ($ok) { '' } else { "test-tier exit=$($run.result.exit), result parsed=$([bool]$j)" }
    Add-SuiteResult -Name $Name -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $reason -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -ReportRel $(if ($reportFull) { Get-NormalizedPath $reportFull } else { '' }) -Summary $sum
}

# 1. ownership baseline
Write-Host '== ownership_baseline =='
if (-not $compilerFull) {
    Add-SuiteResult -Name 'ownership_baseline' -Status 'untested' -Reason 'Wang compiler not found (checked -WangExe, WANG_EXE, build/wang-toolchain, ../wang)'
} else {
    $run = Invoke-ScriptCommand -Name 'ownership_baseline' -ScriptName 'check-ownership.ps1' -ScriptArgs @('-WangExe', $compilerFull)
    $j = Get-LastJsonWithSchema $run.result.stdout 'vbuilder.ownership-result/1'
    $ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok']
    $sum = $null
    if ($j) {
        $targetsCount = 0; $diagTotal = 0
        foreach ($t in @($j['targets'].Values)) { $targetsCount++; $diagTotal += [int]$t['diagnostics']['total'] }
        $sum = [ordered]@{ targets = $targetsCount; diagnostics_total = $diagTotal; new_diagnostics = @($j['new_diagnostics']).Count; eliminated = @($j['eliminated']).Count }
    }
    Add-SuiteResult -Name 'ownership_baseline' -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $(if ($ok) { '' } else { "check-ownership exit=$($run.result.exit), report parsed=$([bool]$j)" }) -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -Summary $sum
}

# 2. build check (+ optional rebuild)
Write-Host '== build_check =='
$bcOk = $true
$bcReason = ''
$rebuildStatus = 'not_requested'
$rebuildLog = ''
if ($Rebuild) {
    if (-not $compilerFull) {
        $bcOk = $false
        $rebuildStatus = 'failed'
        $bcReason = 'rebuild requested but no Wang compiler found'
    } else {
        $rb = Invoke-ScriptCommand -Name 'build_check_rebuild' -ScriptName 'build.ps1' -ScriptArgs @('-SkipTests', '-WangExe', $compilerFull) -CommandTimeoutSec 900
        $rebuildLog = $rb.log
        if ($rb.result.exit -eq 0) { $rebuildStatus = 'passed' }
        else { $rebuildStatus = 'failed'; $bcOk = $false; $bcReason = 'rebuild failed' }
    }
}
$bcEnv = New-SuiteEnv 'build_check_spec'
$specR = Invoke-ProcessCapture -Exe $cliFull -Arguments @('spec', '--json') -WorkingDirectory $repoRoot -TimeoutSec 60 -EnvMap $bcEnv
$specLog = Write-SuiteLog 'build_check' 'spec --json' $specR
$specJ = ConvertFrom-JsonAny $specR.stdout
if (-not ($specR.exit -eq 0 -and $specJ -and $specJ['schema'] -eq 'vbuilder.spec/1' -and $specJ['ok'])) {
    $bcOk = $false
    $bcReason = if ($bcReason) { $bcReason + '; spec smoke failed' } else { 'spec smoke failed' }
}
$cliBytesBc = (Get-Item -LiteralPath $cliFull).Length
$guiBytesBc = (Get-Item -LiteralPath $guiFull).Length
if ($cliBytesBc -lt 1048576 -or $guiBytesBc -lt 1048576) {
    $bcOk = $false
    $bcReason = if ($bcReason) { $bcReason + '; binary below 1 MiB' } else { 'binary below 1 MiB' }
}
$bcSummary = [ordered]@{ cli_bytes = $cliBytesBc; gui_bytes = $guiBytesBc; min_bytes = 1048576; cli_version = $(if ($specJ) { [string]$specJ['version'] } else { '' }); rebuild_requested = [bool]$Rebuild; rebuild_status = $rebuildStatus }
$bcDetails = [ordered]@{ rebuild_log = $rebuildLog; spec_log = $specLog }
Add-SuiteResult -Name 'build_check' -Status $(if ($bcOk) { 'pass' } else { 'fail' }) -Reason $bcReason -ExitCode $specR.exit -Ms $specR.ms -LogRel $(if ($rebuildLog) { $rebuildLog } else { $specLog }) -Summary $bcSummary -Details $bcDetails

# 3. tiers
Write-Host '== tier_quick =='
Invoke-TierSuite -Name 'tier_quick' -Tier 'Quick'
Write-Host '== tier_native =='
Invoke-TierSuite -Name 'tier_native' -Tier 'Native'
if ($Mode -eq 'Full') {
    Write-Host '== tier_geometry =='
    Invoke-TierSuite -Name 'tier_geometry' -Tier 'Geometry'
} else {
    Add-SuiteResult -Name 'tier_geometry' -Status 'untested' -Reason 'skipped in Limited mode (run -Mode Full for all tiers)'
}

# 4. studio-cli
Write-Host '== studio_cli =='
$run = Invoke-ScriptCommand -Name 'studio_cli' -ScriptName 'test-studio-cli.ps1' -ScriptArgs @('-Binary', $cliFull)
$j = ConvertFrom-JsonAny $run.result.stdout
$ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok']
$studioArtifacts = [string]$j['artifacts']
if ($studioArtifacts) { $studioArtifacts = Get-NormalizedPath (Resolve-RepoPath $studioArtifacts) }
$sum = if ($j) { [ordered]@{ suite = [string]$j['suite']; passed = [int]$j['passed']; artifacts = $studioArtifacts } } else { $null }
Add-SuiteResult -Name 'studio_cli' -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $(if ($ok) { '' } else { "test-studio-cli exit=$($run.result.exit), result parsed=$([bool]$j)" }) -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -Summary $sum

# 5. desktop-journey (real GUI captures on host)
Write-Host '== desktop_journey =='
$run = Invoke-ScriptCommand -Name 'desktop_journey' -ScriptName 'test-desktop-journey.ps1' -ScriptArgs @('-Binary', $cliFull, '-GuiBinary', $guiFull) -CommandTimeoutSec 600
$j = ConvertFrom-JsonAny $run.result.stdout
$ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok'] -and ([int]$j['failed'] -eq 0)
$repRel = ''
if ($j -and $j['report']) {
    $repFull = Resolve-RepoPath ([string]$j['report'])
    if (Test-Path -LiteralPath $repFull -PathType Leaf) { $repRel = Get-NormalizedPath $repFull }
}
$sum = if ($j) { [ordered]@{ passed = [int]$j['passed']; failed = [int]$j['failed']; checks = [int]$j['checks']; captures = [int]$j['captures']; findings = [int]$j['findings'] } } else { $null }
Add-SuiteResult -Name 'desktop_journey' -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $(if ($ok) { '' } else { "test-desktop-journey exit=$($run.result.exit), result parsed=$([bool]$j)" }) -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -ReportRel $repRel -Summary $sum

# 6. capability docs audit
Write-Host '== capability_docs =='
$run = Invoke-ScriptCommand -Name 'capability_docs' -ScriptName 'check-capability-docs.ps1' -ScriptArgs @('-Cli', $cliFull)
$j = Get-MarkerJson $run.result.stdout 'CAPABILITY-DOCS-RESULT '
$ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok'] -and ([int]$j['checks_failed'] -eq 0)
$capArtifacts = [string]$j['artifacts']
if ($capArtifacts) { $capArtifacts = Get-NormalizedPath (Resolve-RepoPath $capArtifacts) }
$sum = if ($j) { [ordered]@{ checks_passed = [int]$j['checks_passed']; checks_failed = [int]$j['checks_failed']; warnings = @($j['warnings']).Count; artifacts = $capArtifacts } } else { $null }
Add-SuiteResult -Name 'capability_docs' -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $(if ($ok) { '' } else { "check-capability-docs exit=$($run.result.exit), report parsed=$([bool]$j)" }) -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -Summary $sum

# 7. repo hygiene
Write-Host '== hygiene =='
$run = Invoke-ScriptCommand -Name 'hygiene' -ScriptName 'check-repo-hygiene.ps1' -ScriptArgs @()
$j = Get-MarkerJson $run.result.stdout 'HYGIENE-RESULT '
$ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok']
$sum = if ($j) { [ordered]@{ tracked_files = [int]$j['tracked_files']; demo_files = [int]$j['demo_files']; demo_bytes = [int64]$j['demo_bytes']; failures = @($j['failures']).Count } } else { $null }
Add-SuiteResult -Name 'hygiene' -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $(if ($ok) { '' } else { "check-repo-hygiene exit=$($run.result.exit), report parsed=$([bool]$j)" }) -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -Summary $sum

# 8. soak (short)
Write-Host '== soak =='
$soakIters = if ($SoakIterations -gt 0) { $SoakIterations } elseif ($Mode -eq 'Full') { 4 } else { 2 }
$soakWork = Join-Path $runDir 'work/soak'
$run = Invoke-ScriptCommand -Name 'soak' -ScriptName 'test-soak.ps1' -ScriptArgs @('-Binary', $cliFull, '-Iterations', [string]$soakIters, '-WorkDir', $soakWork)
$soakReport = Join-Path $soakWork 'report.json'
$j = if (Test-Path -LiteralPath $soakReport -PathType Leaf) { ConvertFrom-JsonAny (Get-Content -Raw -LiteralPath $soakReport) } else { $null }
$ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok']
$sum = if ($j) {
    [ordered]@{
        iterations = [int]$j['iterations']
        invocations = [int]$j['invocations']
        failures = @($j['failures']).Count
        residual_files = @($j['residual_files']).Count
        handles_first = [int]$j['memory']['handles_first']
        handles_last = [int]$j['memory']['handles_last']
        mcp_requests_ok = [int]$j['memory']['mcp_requests_ok']
    }
} else { $null }
Add-SuiteResult -Name 'soak' -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $(if ($ok) { '' } else { "test-soak exit=$($run.result.exit), report parsed=$([bool]$j)" }) -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -ReportRel $(if ($j) { Get-NormalizedPath $soakReport } else { '' }) -Summary $sum

# 9. Keep the engine evidence even when the host is missing or one adapter fails.
Write-Host '== engine_fixture_report =='
$engineReportPath = Join-Path $runDir 'reports/engine-fixtures.json'
$eArgs = @('-Binary', $cliFull, '-ReportPath', $engineReportPath)
if ($ReviewedFixture) { $eArgs += '-ReviewedFixture' }
if ($UnityPipeline) { $eArgs += '-UnityPipeline' }
if ($UnrealLevel) { $eArgs += @('-UnrealLevel', $UnrealLevel, '-UnrealLevelSha256', $UnrealLevelSha256) }
if ($compilerFull) { $eArgs += @('-WangExe', $compilerFull) }
$run = Invoke-ScriptCommand -Name 'engine_fixture_report' -ScriptName 'engine-fixture-report.ps1' -ScriptArgs $eArgs -CommandTimeoutSec $TimeoutSec
$eReport = if (Test-Path -LiteralPath $engineReportPath -PathType Leaf) { ConvertFrom-JsonAny (Get-Content -Raw -LiteralPath $engineReportPath) } else { $null }
$enginesForReport = @(New-UnverifiedEngines 'No valid fixture report.')
$engineStatus = Get-EngineSuiteStatus $eReport $run.result.exit
$engineReason = "Invalid engine report or fixture failure (exit=$($run.result.exit))"
$engineSummary = $null
if ($eReport -and $eReport.schema -eq 'vbuilder.engine-fixtures/1' -and $eReport.engines.Count -eq 3) {
    $enginesForReport = @($eReport.engines)
    $engineSummary = $eReport.summary
    if ($engineStatus -eq 'pass') { $engineReason = '' }
    elseif ($engineStatus -eq 'untested') {
        $engineReason = 'Incomplete engine evidence: ' + ($eReport.untested -join ', ')
    }
}
Add-SuiteResult -Name 'engine_fixture_report' -Status $engineStatus -Reason $engineReason -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -ReportRel $(if ($eReport) { Get-NormalizedPath $engineReportPath } else { '' }) -Summary $engineSummary
# 10. platform sample report
Write-Host '== platform_report =='
$platformReportPath = Join-Path $runDir 'reports/platform-samples.json'
$pArgs = @('-Binary', $cliFull, '-ReportPath', $platformReportPath)
if ($baselineFull) { $pArgs += @('-BaselinePath', $baselineFull) }
$run = Invoke-ScriptCommand -Name 'platform_report' -ScriptName 'compare-platform-samples.ps1' -ScriptArgs $pArgs -CommandTimeoutSec 600
$j = if (Test-Path -LiteralPath $platformReportPath -PathType Leaf) { ConvertFrom-JsonAny (Get-Content -Raw -LiteralPath $platformReportPath) } else { $null }
$ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok']
$sum = if ($j) {
    [ordered]@{
        environment = [string]$j['environment']['id']
        samples_total = [int]$j['summary']['samples_total']
        samples_ok = [int]$j['summary']['samples_ok']
        samples_failed = [int]$j['summary']['samples_failed']
        baseline_provided = [bool]$j['summary']['baseline_provided']
        baseline_status = [string]$j['summary']['baseline_status']
        cross_platform_verified = [bool]$j['summary']['cross_platform_verified']
        unverified_environments = @($j['unverified_environment'] | ForEach-Object { [string]$_['environment'] })
    }
} else { $null }
Add-SuiteResult -Name 'platform_report' -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $(if ($ok) { '' } else { "compare-platform-samples exit=$($run.result.exit), report parsed=$([bool]$j)" }) -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -ReportRel $(if ($j) { Get-NormalizedPath $platformReportPath } else { '' }) -Summary $sum

# 11. release chain (self-contained CLI+GUI package + isolated capture)
Write-Host '== release_chain =='
$rcReportPath = Join-Path $runDir 'reports/release-chain.json'
$rcWork = Join-Path $runDir 'work/release-chain'
$run = Invoke-ScriptCommand -Name 'release_chain' -ScriptName 'test-release-chain.ps1' -ScriptArgs @('-Binary', $cliFull, '-GuiBinary', $guiFull, '-ReportPath', $rcReportPath, '-WorkDir', $rcWork) -CommandTimeoutSec 600
$j = if (Test-Path -LiteralPath $rcReportPath -PathType Leaf) { ConvertFrom-JsonAny (Get-Content -Raw -LiteralPath $rcReportPath) } else { $null }
$ok = ($run.result.exit -eq 0) -and $j -and [bool]$j['ok']
$sum = if ($j) {
    [ordered]@{
        checks_total = [int]$j['summary']['checks_total']
        checks_passed = [int]$j['summary']['checks_passed']
        checks_failed = [int]$j['summary']['checks_failed']
        package = [string]$j['package']['release_dir']
        cross_build_status = [string]$j['cross_build']['status']
    }
} else { $null }
Add-SuiteResult -Name 'release_chain' -Status $(if ($ok) { 'pass' } else { 'fail' }) -Reason $(if ($ok) { '' } else { "test-release-chain exit=$($run.result.exit), report parsed=$([bool]$j)" }) -ExitCode $run.result.exit -Ms $run.result.ms -LogRel $run.log -ReportRel $(if ($j) { Get-NormalizedPath $rcReportPath } else { '' }) -Summary $sum

# --- aggregate ---
$plan = if ($Mode -eq 'Full') { $fullSuites } else { $limitedSuites }
$passedSuites = @($script:suites | Where-Object { $_['status'] -eq 'pass' })
$failedSuites = @($script:suites | Where-Object { $_['status'] -eq 'fail' })
$untestedSuites = @($script:suites | Where-Object { $_['status'] -eq 'untested' })
$executedSuites = @($script:suites | Where-Object { $_['status'] -ne 'untested' })
$limited = ($Mode -eq 'Limited')
$ok = if ($Mode -eq 'Full') { ($failedSuites.Count -eq 0) -and ($untestedSuites.Count -eq 0) } else { ($failedSuites.Count -eq 0) }
$supportedHost = $hostId -in @('windows-x64', 'macos-arm64')
if (-not $supportedHost) { $ok = $false }
$fullSuiteRunComplete = ($Mode -eq 'Full') -and $ok

$platforms = [ordered]@{}
foreach ($target in @('windows-x64', 'macos-arm64')) {
    if ($target -eq $hostId) {
        $pStatus = if ($failedSuites.Count -gt 0) { 'failed' } elseif (!$limited -and $untestedSuites.Count -gt 0) { 'untested' } else { 'passed' }
        $pReason = if ($pStatus -eq 'failed') { "one or more acceptance suites failed on $hostId" }
                   elseif ($pStatus -eq 'untested') { 'Incomplete Full acceptance: see untested suites.' }
                   elseif ($limited) { 'executed suites passed on host in Limited mode; skipped suites and the other target platform remain untested' }
                   else { 'all suites executed and passed on host; other target platform remains separately listed' }
        $platforms[$target] = [ordered]@{
            status = $pStatus
            host = $true
            scope = $Mode.ToLowerInvariant()
            suites_executed = $executedSuites.Count
            suites_passed = $passedSuites.Count
            suites_failed = $failedSuites.Count
            reason = $pReason
        }
    } else {
        $platforms[$target] = [ordered]@{
            status = 'untested'
            host = $false
            scope = 'not_executed'
            suites_executed = 0
            suites_failed = 0
            reason = "no $target host available in this invocation (host is $hostId); platform sample baseline diffs do not replace target acceptance"
        }
    }
}
$nonTargetRaw = @('linux-x64', 'linux-arm64')
$platforms['non_target'] = $nonTargetRaw

$passedItems = [System.Collections.Generic.List[string]]::new()
$failedItems = [System.Collections.Generic.List[string]]::new()
$untestedItems = [System.Collections.Generic.List[string]]::new()
foreach ($s in $script:suites) {
    switch ([string]$s['status']) {
        'pass' { $passedItems.Add("suite:$($s['name'])") }
        'fail' { $failedItems.Add("suite:$($s['name'])") }
        default { $untestedItems.Add("suite:$($s['name']):untested") }
    }
}
foreach ($target in @('windows-x64', 'macos-arm64')) {
    $st = [string]$platforms[$target]['status']
    if ($st -eq 'passed') { $passedItems.Add("platform:$target") }
    elseif ($st -eq 'failed') { $failedItems.Add("platform:$target") }
    else { $untestedItems.Add("platform:$($target):untested") }
}
foreach ($entry in $enginesForReport) {
    $id = "engine:$($entry.engine)"
    if ($entry.status -eq 'passed') { $passedItems.Add($id) }
    elseif ($entry.status -eq 'failed') { $failedItems.Add($id) }
    else { $untestedItems.Add($id + ':untested') }
}
$nonTarget = @($nonTargetRaw | ForEach-Object { "platform:$_" })

$totalSw.Stop()
$finishedAt = (Get-Date).ToUniversalTime()
$cliBytes = (Get-Item -LiteralPath $cliFull).Length
$guiBytes = (Get-Item -LiteralPath $guiFull).Length
$hostPlatformStatus = if ($platforms.Contains($hostId)) { [string]$platforms[$hostId]['status'] } else { 'unsupported' }
$envDirs = @(Get-ChildItem -LiteralPath (Join-Path $runDir 'work/env') -Directory -ErrorAction SilentlyContinue)
$reportPath = Join-Path $runDir 'report.json'

$report = [ordered]@{
    schema = 'vbuilder.release-candidate/1'
    generated_at = $finishedAt.ToString('o')
    started_at = $startedAt.ToString('o')
    finished_at = $finishedAt.ToString('o')
    duration_ms = [int64]$totalSw.ElapsedMilliseconds
    mode = $Mode
    run_id = $RunId
    ok = [bool]$ok
    full_suite_run_complete = [bool]$fullSuiteRunComplete
    environment = [ordered]@{
        id = $hostId
        platform = $hostOs
        arch = $hostArch
        os_description = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        powershell = $PSVersionTable.PSVersion.ToString()
        supported_host = [bool]$supportedHost
        compiler = [ordered]@{ path = $(if ($compilerFull) { Get-NormalizedPath $compilerFull } else { '' }); available = [bool]$compilerFull; version = $compilerVersion }
        cli = [ordered]@{ path = Get-NormalizedPath $cliFull; bytes = $cliBytes; sha256 = (Get-Sha256File $cliFull); version = $cliVersion }
        gui = [ordered]@{ path = Get-NormalizedPath $guiFull; bytes = $guiBytes; sha256 = (Get-Sha256File $guiFull) }
    }
    invocation = [ordered]@{
        mode = $Mode
        rebuild_requested = [bool]$Rebuild
        reviewed_fixture = [bool]$ReviewedFixture
        unity_pipeline = [bool]$UnityPipeline
        unreal_level_requested = [bool]$UnrealLevel
        baseline_path = $(if ($baselineFull) { Get-NormalizedPath $baselineFull } else { '' })
        soak_iterations = $soakIters
        timeout_sec = $TimeoutSec
        plan = @($plan)
        skipped = @($fullSuites | Where-Object { $plan -notcontains $_ })
        full_command = 'pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode Full'
        limited_command = 'pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode Limited'
        self_test_command = 'pwsh -NoProfile -File ./scripts/release-candidate.ps1 -Mode SelfTest'
    }
    isolation = [ordered]@{
        run_dir = Get-NormalizedPath $runDir
        work_dir = Get-NormalizedPath (Join-Path $runDir 'work')
        empty_home = Get-NormalizedPath (Join-Path $runDir 'work/empty-home')
        empty_home_entries_at_start = $initialHomeEntries
        per_suite_fresh_home = $true
        per_suite_env_dirs = $envDirs.Count
        note = 'each child suite receives a new empty VBUILDER_HOME and TEMP/TMP/TMPDIR under build/release-candidate/<run>/work/env/<suite>'
    }
    suites = @($script:suites)
    engines = @($enginesForReport)
    platforms = $platforms
    passed = @($passedItems)
    failed = @($failedItems)
    untested = @($untestedItems)
    non_target = $nonTarget
    reports = [ordered]@{
        engine_fixtures = $(if (Test-Path -LiteralPath $engineReportPath -PathType Leaf) { Get-NormalizedPath $engineReportPath } else { '' })
        platform_samples = $(if (Test-Path -LiteralPath $platformReportPath -PathType Leaf) { Get-NormalizedPath $platformReportPath } else { '' })
        release_chain = $(if (Test-Path -LiteralPath $rcReportPath -PathType Leaf) { Get-NormalizedPath $rcReportPath } else { '' })
    }
    summary = [ordered]@{
        suites_total = $script:suites.Count
        suites_passed = $passedSuites.Count
        suites_failed = $failedSuites.Count
        suites_untested = $untestedSuites.Count
        suite_names_passed = @($passedSuites | ForEach-Object { $_['name'] })
        suite_names_failed = @($failedSuites | ForEach-Object { $_['name'] })
        suite_names_untested = @($untestedSuites | ForEach-Object { $_['name'] })
        passed_items = $passedItems.Count
        failed_items = $failedItems.Count
        untested_items = $untestedItems.Count
        non_target_items = $nonTarget.Count
        engines_detected = @($enginesForReport | Where-Object { $_['detected'] }).Count
        engine_imports_verified = @($enginesForReport | Where-Object { $_.import_verified }).Count
        engine_frames_compared = @($enginesForReport | Where-Object { $_.frame_compared }).Count
        engine_runtime_passed = @($enginesForReport | Where-Object { $_.status -eq 'passed' }).Count
        engine_runtime_failed = @($enginesForReport | Where-Object { $_.status -eq 'failed' }).Count
        engine_runtime_untested = @($enginesForReport | Where-Object { $_.status -eq 'untested' }).Count
        engine_runtime_skipped = 0
        platform_host_status = $hostPlatformStatus
        soak_iterations = $soakIters
    }
    limits = @(
        'ok in Limited mode means all executed suites passed; skipped suites and full acceptance remain untested.',
        'Only the host platform is executed; macOS arm64 (from Windows) or Windows x64 (from macOS) requires a run on that target and a platform sample baseline diff.',
        'Full acceptance requires all three approved engine fixtures and first-frame evidence. Detection, import-only and CPU-only results remain incomplete.',
        'GUI captures here are desktop smoke/journey evidence only.',
        'Linux is a non-target and is never built, released or validated by this runner.'
    )
}
$report | ConvertTo-Json -Depth 40 | Set-Content -LiteralPath $reportPath -Encoding utf8

$out = [ordered]@{
    schema = 'vbuilder.release-candidate.summary/1'
    mode = $Mode
    ok = [bool]$ok
    full_suite_run_complete = [bool]$fullSuiteRunComplete
    suites_total = $script:suites.Count
    suites_passed = $passedSuites.Count
    suites_failed = $failedSuites.Count
    suites_untested = $untestedSuites.Count
    passed = $passedItems.Count
    failed = $failedItems.Count
    untested = $untestedItems.Count
    non_target = $nonTarget.Count
    report = Get-NormalizedPath $reportPath
}
Write-Host ('RELEASE-CANDIDATE-RESULT ' + ($out | ConvertTo-Json -Depth 8 -Compress))
if ($ok) { exit 0 } else { exit 1 }
