#requires -Version 7.0
<#
.SYNOPSIS
  VB-045 reproducible cross-platform project-sample comparison.
.DESCRIPTION
  Runs a fixed sample set (geometry / examples / characters / game project / project build) through
  the pure-AOT CLI, records artifact SHA-256 hashes, exact fields, float values with tolerances and
  normalized paths, and optionally diffs the result against a baseline JSON produced on another
  target (for example Windows x64 vs macOS arm64). Reports are written under build/release-fixtures.
  Missing other-platform evidence is recorded as an explicit unverified_environment entry; this
  script never teleports to another OS and never fakes a cross-platform pass.
#>
[CmdletBinding()]
param(
    [string]$Binary = '',
    [string]$ReportPath = '',
    [string]$BaselinePath = '',
    [string]$WorkDir = '',
    [double]$ToleranceAbs = 1e-6,
    [double]$ToleranceRel = 1e-6,
    [switch]$KeepWork,
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }
$arch = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
$osPlatform = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'other' }
$envId = "$osPlatform-$($arch.ToLowerInvariant())"
$supportedTargets = @('windows-x64', 'macos-arm64')
$hostSupported = $supportedTargets -contains $envId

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
function Test-HasKey {
    param($Dict, [string]$Key)
    if ($null -eq $Dict) { return $false }
    if ($Dict -is [System.Collections.IDictionary]) { return $Dict.Contains($Key) }
    return ($Dict.PSObject.Properties.Name -contains $Key)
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
function Get-TextSha256 {
    param([string]$Text)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))) -replace '-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Invoke-ProcessCapture {
    param(
        [string]$Exe,
        [string[]]$Arguments,
        [string]$WorkingDirectory,
        [int]$TimeoutSec = 120,
        [hashtable]$EnvOverrides = $null
    )
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Exe
    foreach ($a in $Arguments) { $psi.ArgumentList.Add([string]$a) }
    $psi.WorkingDirectory = $WorkingDirectory
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    if ($EnvOverrides) {
        foreach ($k in $EnvOverrides.Keys) {
            if ($null -eq $EnvOverrides[$k]) { [void]$psi.Environment.Remove($k) }
            else { $psi.Environment[$k] = [string]$EnvOverrides[$k] }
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
function ConvertFrom-CliJson {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    try { return ($Text | ConvertFrom-Json -AsHashtable -Depth 100) } catch { }
    $lines = @($Text -split "\r?\n" | Where-Object { $_.Trim().Length -gt 0 })
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        $line = $lines[$i].Trim()
        if ($line.StartsWith('{') -or $line.StartsWith('[')) {
            try { return ($line | ConvertFrom-Json -AsHashtable -Depth 100) } catch { }
        }
    }
    return $null
}
function Limit-Text {
    param([string]$Text, [int]$Max = 800)
    if ($null -eq $Text) { return '' }
    if ($Text.Length -le $Max) { return $Text }
    return $Text.Substring(0, $Max) + '...[truncated]'
}
function ConvertTo-NormalizedCommand {
    param([string[]]$Arguments, [string]$WorkRel)
    $parts = @()
    foreach ($a in $Arguments) {
        $v = [string]$a
        if ($WorkRel) {
            $v = $v -replace [regex]::Escape($WorkRel), '<work>'
            $v = $v -replace [regex]::Escape(($WorkRel -replace '/', '\')), '<work>'
        }
        $parts += ($v -replace '\\', '/')
    }
    return ($parts -join ' ')
}
function Add-MeshReportFields {
    param($Json, $Exact, $Floats, [string]$Prefix)
    if ($null -eq $Json) { return }
    $Exact["$Prefix.ok"] = [bool]$Json['ok']
    if ((Test-HasKey $Json 'schema')) { $Exact["$Prefix.schema"] = [string]$Json['schema'] }
    if ((Test-HasKey $Json 'unit')) { $Exact["$Prefix.unit"] = [string]$Json['unit'] }
    if ((Test-HasKey $Json 'unit_scale')) { $Floats["$Prefix.unit_scale"] = [double]$Json['unit_scale'] }
    if ((Test-HasKey $Json 'mesh_hash')) { $Exact["$Prefix.mesh_hash"] = [string]$Json['mesh_hash'] }
    if ((Test-HasKey $Json 'scene_parts')) { $Exact["$Prefix.scene_parts"] = [int]$Json['scene_parts'] }
    if ((Test-HasKey $Json 'strict')) { $Exact["$Prefix.strict"] = [bool]$Json['strict'] }
    if ((Test-HasKey $Json 'parts') -and $null -ne $Json['parts']) {
        $parts = $Json['parts']
        $names = @($parts.Keys | ForEach-Object { [string]$_ } | Sort-Object)
        $Exact["$Prefix.part_count"] = $names.Count
        $Exact["$Prefix.parts"] = ($names -join ',')
        foreach ($p in $names) {
            $part = $parts[$p]
            foreach ($k in @('watertight', 'boundary_edges', 'non_manifold_edges', 'tris', 'faces', 'verts', 'mesh_hash', 'material', 'components', 'genus')) {
                if ((Test-HasKey $part $k)) { $Exact["$Prefix.parts.$p.$k"] = $part[$k] }
            }
            foreach ($k in @('volume', 'area')) {
                if ((Test-HasKey $part $k)) { $Floats["$Prefix.parts.$p.$k"] = [double]$part[$k] }
            }
            foreach ($k in @('bbox_min', 'bbox_max')) {
                if ((Test-HasKey $part $k)) {
                    $arr = @($part[$k])
                    for ($i = 0; $i -lt $arr.Count; $i++) { $Floats["$Prefix.parts.$p.$k.$i"] = [double]$arr[$i] }
                }
            }
        }
    }
    if ((Test-HasKey $Json 'checks') -and $null -ne $Json['checks']) {
        $checks = @($Json['checks'])
        $Exact["$Prefix.check_count"] = $checks.Count
        $allOk = $true
        $idx = 0
        foreach ($c in $checks) {
            if ((Test-HasKey $c 'ok') -and -not $c['ok']) { $allOk = $false }
            $Exact["$Prefix.checks.$idx"] = ("{0}:{1}:{2}" -f $c['name'], $c['part'], $c['ok'])
            $idx++
        }
        $Exact["$Prefix.checks_ok"] = $allOk
    }
    if ((Test-HasKey $Json 'warnings') -and $null -ne $Json['warnings']) {
        $Exact["$Prefix.warning_count"] = @($Json['warnings']).Count
    }
    if ((Test-HasKey $Json 'error') -and $null -ne $Json['error']) {
        $Exact["$Prefix.error_code"] = [string]$Json['error']['code']
    }
}
function Add-ArtifactHash {
    param([string]$FilePath, [string]$LogicalName, $Hashes)
    if (Test-Path -LiteralPath $FilePath -PathType Leaf) { $Hashes[$LogicalName] = Get-Sha256File $FilePath }
    else { $Hashes[$LogicalName] = 'MISSING' }
}
function New-SampleResult {
    param([string]$Name, [string]$Category, [string]$Command, $Result, $Json, $Exact, $Floats, $Hashes)
    $ok = ($Result.exit -eq 0) -and (-not $Result.timed_out) -and ($null -ne $Json) -and ([bool]$Json['ok'])
    if (-not $Result.start_error -and $Result.exit -eq 0 -and $null -eq $Json) { $ok = $false }
    $errText = ''
    if (-not $ok) {
        $errText = Limit-Text (("exit=$($Result.exit) timed_out=$($Result.timed_out) stderr=$($Result.stderr) stdout=$($Result.stdout)").Trim())
    }
    return [ordered]@{
        name = $Name
        category = $Category
        command = $Command
        ok = [bool]$ok
        ms = [int64]$Result.ms
        exact = $Exact
        floats = $Floats
        artifact_hashes = $Hashes
        error = $errText
    }
}
function Compare-SampleSets {
    param($Current, $Baseline, [double]$AbsTol, [double]$RelTol)
    $missing = [System.Collections.Generic.List[string]]::new()
    $extra = [System.Collections.Generic.List[string]]::new()
    $sampleDiffs = [ordered]@{}
    $maxAbs = 0.0
    $maxRel = 0.0
    $diffCount = 0
    foreach ($name in @($Baseline.Keys | ForEach-Object { [string]$_ })) {
        if (-not (Test-HasKey $Current $name)) { $missing.Add($name) }
    }
    foreach ($name in @($Current.Keys | ForEach-Object { [string]$_ })) {
        if (-not (Test-HasKey $Baseline $name)) { $extra.Add($name) }
    }
    foreach ($name in @($Current.Keys | ForEach-Object { [string]$_ } | Sort-Object)) {
        if (-not (Test-HasKey $Baseline $name)) { continue }
        $cur = $Current[$name]
        $base = $Baseline[$name]
        $exactMismatch = [System.Collections.Generic.List[object]]::new()
        $floatDiffs = [System.Collections.Generic.List[object]]::new()
        $hashDiffs = [System.Collections.Generic.List[object]]::new()
        $curExact = if ($cur.Contains('exact') -and $null -ne $cur['exact']) { $cur['exact'] } else { @{} }
        $baseExact = if ($base.Contains('exact') -and $null -ne $base['exact']) { $base['exact'] } else { @{} }
        $exactKeys = @(@($curExact.Keys) + @($baseExact.Keys) | ForEach-Object { [string]$_ } | Sort-Object -Unique)
        foreach ($k in $exactKeys) {
            $hasCur = (Test-HasKey $curExact $k); $hasBase = (Test-HasKey $baseExact $k)
            if (-not ($hasCur -and $hasBase)) {
                $exactMismatch.Add([ordered]@{ key = $k; current = $(if ($hasCur) { $curExact[$k] } else { '<missing>' }); baseline = $(if ($hasBase) { $baseExact[$k] } else { '<missing>' }) })
                continue
            }
            $cv = $curExact[$k]; $bv = $baseExact[$k]
            if (($cv -is [bool]) -or ($bv -is [bool])) { $same = ([bool]$cv -eq [bool]$bv) }
            elseif (($cv -is [string]) -or ($bv -is [string])) { $same = ([string]$cv -ceq [string]$bv) }
            else { $same = ($cv -eq $bv) }
            if (-not $same) { $exactMismatch.Add([ordered]@{ key = $k; current = $cv; baseline = $bv }) }
        }
        $curFloats = if ($cur.Contains('floats') -and $null -ne $cur['floats']) { $cur['floats'] } else { @{} }
        $baseFloats = if ($base.Contains('floats') -and $null -ne $base['floats']) { $base['floats'] } else { @{} }
        $floatKeys = @(@($curFloats.Keys) + @($baseFloats.Keys) | ForEach-Object { [string]$_ } | Sort-Object -Unique)
        foreach ($k in $floatKeys) {
            $hasCur = (Test-HasKey $curFloats $k); $hasBase = (Test-HasKey $baseFloats $k)
            if (-not ($hasCur -and $hasBase)) {
                $floatDiffs.Add([ordered]@{ key = $k; current = $(if ($hasCur) { [double]$curFloats[$k] } else { $null }); baseline = $(if ($hasBase) { [double]$baseFloats[$k] } else { $null }); abs_diff = $null; allowed = $null; reason = 'missing_key' })
                $diffCount++
                continue
            }
            $cv = [double]$curFloats[$k]; $bv = [double]$baseFloats[$k]
            $absDiff = [Math]::Abs($cv - $bv)
            $relDiff = if ([Math]::Abs($bv) -gt 0) { $absDiff / [Math]::Abs($bv) } else { $absDiff }
            if ($absDiff -gt $maxAbs) { $maxAbs = $absDiff }
            if ($relDiff -gt $maxRel) { $maxRel = $relDiff }
            $allowed = [Math]::Max($AbsTol, $RelTol * [Math]::Abs($bv))
            if ($absDiff -gt $allowed) {
                $floatDiffs.Add([ordered]@{ key = $k; current = $cv; baseline = $bv; abs_diff = $absDiff; rel_diff = $relDiff; allowed = $allowed })
                $diffCount++
            }
        }
        $curHash = if ($cur.Contains('artifact_hashes') -and $null -ne $cur['artifact_hashes']) { $cur['artifact_hashes'] } else { @{} }
        $baseHash = if ($base.Contains('artifact_hashes') -and $null -ne $base['artifact_hashes']) { $base['artifact_hashes'] } else { @{} }
        $hashKeys = @(@($curHash.Keys) + @($baseHash.Keys) | ForEach-Object { [string]$_ } | Sort-Object -Unique)
        foreach ($k in $hashKeys) {
            $cv = if ((Test-HasKey $curHash $k)) { [string]$curHash[$k] } else { '<missing>' }
            $bv = if ((Test-HasKey $baseHash $k)) { [string]$baseHash[$k] } else { '<missing>' }
            if ($cv -cne $bv) { $hashDiffs.Add([ordered]@{ key = $k; current = $cv; baseline = $bv }); $diffCount++ }
        }
        $sampleOk = ($exactMismatch.Count -eq 0) -and ($floatDiffs.Count -eq 0) -and ($hashDiffs.Count -eq 0)
        $sampleDiffs[$name] = [ordered]@{
            ok = [bool]$sampleOk
            exact_mismatches = @($exactMismatch)
            float_diffs = @($floatDiffs)
            artifact_hash_diffs = @($hashDiffs)
        }
        if (-not $sampleOk) { $diffCount++ }
    }
    $ok = ($missing.Count -eq 0) -and ($extra.Count -eq 0) -and ($diffCount -eq 0)
    return [ordered]@{
        ok = [bool]$ok
        compared_samples = $sampleDiffs.Count
        missing_samples = @($missing)
        extra_samples = @($extra)
        samples = $sampleDiffs
        max_abs_diff = $maxAbs
        max_rel_diff = $maxRel
        mismatch_count = $diffCount
    }
}

if ($SelfTest) {
    $cur = [ordered]@{
        a = [ordered]@{ exact = [ordered]@{ x = 1; s = 'ok' }; floats = [ordered]@{ v = 1.0000001 }; artifact_hashes = [ordered]@{ 'a.glb' = 'aa' } }
        b = [ordered]@{ exact = [ordered]@{ x = 2 }; floats = [ordered]@{ v = 2.0 }; artifact_hashes = [ordered]@{} }
    }
    $base = [ordered]@{
        a = [ordered]@{ exact = [ordered]@{ x = 1; s = 'ok' }; floats = [ordered]@{ v = 1.0 }; artifact_hashes = [ordered]@{ 'a.glb' = 'aa' } }
        b = [ordered]@{ exact = [ordered]@{ x = 1 }; floats = [ordered]@{ v = 3.0 }; artifact_hashes = [ordered]@{ 'b.glb' = 'bb' } }
    }
    $cmp = Compare-SampleSets $cur $base 1e-6 1e-6
    $checks = [ordered]@{
        tolerant_float_passes = ($cmp['samples']['a']['ok'] -eq $true)
        exact_mismatch_detected = (@($cmp['samples']['b']['exact_mismatches']).Count -eq 1)
        float_mismatch_detected = (@($cmp['samples']['b']['float_diffs']).Count -eq 1)
        hash_mismatch_detected = (@($cmp['samples']['b']['artifact_hash_diffs']).Count -ge 1)
        overall_fails = (-not $cmp['ok'])
        normalized_path = ((Get-NormalizedPath (Join-Path $repoRoot 'examples/quad_plate.vbuilder') $repoRoot) -eq 'examples/quad_plate.vbuilder')
    }
    $missingCmp = Compare-SampleSets ([ordered]@{ a = $cur['a'] }) ([ordered]@{ a = $cur['a']; z = $cur['a'] }) 1e-6 1e-6
    $checks['missing_sample_detected'] = (-not $missingCmp['ok']) -and (@($missingCmp['missing_samples']) -contains 'z')
    $ok = -not ($checks.Values -contains $false)
    $out = [ordered]@{ schema = 'vbuilder.platform-samples.selftest/1'; ok = $ok; checks = $checks; passed = @($checks.Values | Where-Object { $_ }).Count; failed = @($checks.Values | Where-Object { -not $_ }).Count }
    Write-Host ('PLATFORM-SAMPLES-SELFTEST ' + ($out | ConvertTo-Json -Depth 8 -Compress))
    if ($ok) { exit 0 } else { exit 1 }
}

if ([string]::IsNullOrWhiteSpace($Binary)) { $Binary = Join-Path $repoRoot ('build/bin/vbuilder-cli' + $exeExt) }
if (-not (Test-Path -LiteralPath $Binary -PathType Leaf)) {
    Write-Error "CLI binary not found: $Binary (build it first: pwsh -NoProfile -File scripts/build.ps1)"
    exit 1
}
$binaryFull = (Resolve-Path -LiteralPath $Binary).Path
$binaryRel = Get-NormalizedPath $binaryFull

$runId = [guid]::NewGuid().ToString('N').Substring(0, 10)
if ([string]::IsNullOrWhiteSpace($WorkDir)) {
    $workFull = Join-Path $repoRoot "build/release-fixtures/work-$runId"
    $ownsWorkDir = $true
} else {
    $workFull = Resolve-RepoPath $WorkDir
    $ownsWorkDir = $false
}
$workRel = Get-NormalizedPath $workFull
New-Item -ItemType Directory -Force -Path $workFull | Out-Null

if ([string]::IsNullOrWhiteSpace($ReportPath)) {
    $ReportPath = Join-Path $repoRoot "build/release-fixtures/platform-samples-$envId.json"
} else { $ReportPath = Resolve-RepoPath $ReportPath }
$reportDir = Split-Path -Parent $ReportPath
if ($reportDir) { New-Item -ItemType Directory -Force -Path $reportDir | Out-Null }

$baselineFull = ''
if (-not [string]::IsNullOrWhiteSpace($BaselinePath)) {
    $baselineFull = Resolve-RepoPath $BaselinePath
    if (-not (Test-Path -LiteralPath $baselineFull -PathType Leaf)) {
        Write-Error "Baseline JSON not found: $baselineFull"
        exit 1
    }
}

$oldHome = $env:VBUILDER_HOME
$env:VBUILDER_HOME = Join-Path $workFull 'home'
New-Item -ItemType Directory -Force -Path $env:VBUILDER_HOME | Out-Null

$samples = [ordered]@{}
$cliVersion = ''
$cliSpecError = ''
function Invoke-SampleCli {
    param([string[]]$CliArguments)
    $r = Invoke-ProcessCapture -Exe $binaryFull -Arguments $CliArguments -WorkingDirectory $repoRoot -TimeoutSec 180
    $json = ConvertFrom-CliJson $r.stdout
    if ($null -eq $json -and $r.stderr) { $json = ConvertFrom-CliJson $r.stderr }
    return [pscustomobject]@{ result = $r; json = $json }
}
function Add-Sample {
    param([string]$Name)
    $s = $script:samples[$Name]
    Write-Host ("  [{0}] {1} ok={2} ({3} ms)" -f $(if ($s.ok) { 'PASS' } else { 'FAIL' }), $Name, $s.ok, $s.ms)
}
function Invoke-VerifySample {
    param([string]$Name, [string]$Category, [string]$InputRel)
    $argsList = @('verify', $InputRel, '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    Add-MeshReportFields $r.json $exact $floats 'verify'
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Invoke-EvalSample {
    param([string]$Name, [string]$Category, [string]$InputRel)
    $argsList = @('eval', $InputRel, '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    Add-MeshReportFields $r.json $exact $floats 'eval'
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Invoke-ExportSample {
    param([string]$Name, [string]$Category, [string]$InputRel, [string]$OutLeaf)
    $outFull = Join-Path $workFull $OutLeaf
    $outRel = Join-Path $workRel $OutLeaf
    $argsList = @('export', $InputRel, '--out', $outRel, '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    if ($r.json) {
        foreach ($k in @('ok', 'schema', 'format', 'target', 'profile', 'canonical', 'native_axes', 'native_handedness', 'native_units', 'output_space', 'canonical_hash', 'triangles', 'parts', 'winding_flipped')) {
            if ($r.json.ContainsKey($k)) { $exact["export.$k"] = $r.json[$k] }
        }
        foreach ($k in @('signed_volume_m3', 'forward_fix_deg')) {
            if ($r.json.ContainsKey($k)) { $floats["export.$k"] = [double]$r.json[$k] }
        }
    }
    $manifestPath = "$outFull.asset.json"
    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
        $mf = ConvertFrom-CliJson (Get-Content -Raw -LiteralPath $manifestPath)
        if ($mf) {
            foreach ($k in @('schema', 'format', 'target', 'source', 'native_units', 'native_axes', 'native_handedness', 'mesh_hash', 'triangles', 'parts', 'canonical_standard', 'native_winding_flip')) {
                if ((Test-HasKey $mf $k)) { $exact["manifest.$k"] = $mf[$k] }
            }
            foreach ($k in @('author_to_meters', 'native_to_meters', 'signed_volume_m3', 'grid_cm')) {
                if ((Test-HasKey $mf $k)) { $floats["manifest.$k"] = [double]$mf[$k] }
            }
            foreach ($k in @('canonical_bbox_min_m', 'canonical_bbox_max_m')) {
                if ((Test-HasKey $mf $k)) {
                    $raw = [string]$mf[$k]
                    $nums = [regex]::Matches($raw, '-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?')
                    $i = 0
                    foreach ($m in $nums) { $floats["manifest.$k.$i"] = [double]$m.Value; $i++ }
                }
            }
        }
    }
    Add-ArtifactHash $outFull "$OutLeaf" $hashes
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Invoke-BakeSample {
    param([string]$Name, [string]$Category, [string]$InputRel, [string]$Anim, [string]$OutLeaf)
    $outFull = Join-Path $workFull $OutLeaf
    $outRel = Join-Path $workRel $OutLeaf
    $argsList = @('anim', 'bake', $InputRel, '--anim', $Anim, '-o', $outRel, '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    if ($r.json) {
        foreach ($k in @('ok', 'schema', 'rig', 'bones', 'clips', 'parts', 'triangles', 'animated')) {
            if ($r.json.ContainsKey($k)) { $exact["bake.$k"] = $r.json[$k] }
        }
    }
    Add-ArtifactHash $outFull "$OutLeaf" $hashes
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Add-ProjectCheckFields {
    param($Json, $Exact, [string]$Prefix)
    if ($null -eq $Json) { return }
    foreach ($k in @('ok', 'allow_open', 'passed', 'failed', 'external_checked', 'external_failed', 'external_missing', 'project')) {
        if ((Test-HasKey $Json $k)) { $Exact["$Prefix.$k"] = $Json[$k] }
    }
    if ((Test-HasKey $Json 'results') -and $null -ne $Json['results']) {
        $res = @($Json['results'])
        $Exact["$Prefix.result_count"] = $res.Count
        foreach ($x in $res) {
            $p = [string]$x['path']
            foreach ($k in @('ok', 'kind', 'role', 'scene', 'mesh_hash', 'source')) {
                if ((Test-HasKey $x $k)) { $Exact["$Prefix.results.$p.$k"] = $x[$k] }
            }
        }
    }
}
function Invoke-ProjectCheckSample {
    param([string]$Name, [string]$Category, [string]$InputRel)
    $argsList = @('project', 'check', $InputRel, '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    Add-ProjectCheckFields $r.json $exact 'check'
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Invoke-TimelineCheckSample {
    param([string]$Name, [string]$Category, [string]$InputRel)
    $argsList = @('timeline', 'check', $InputRel, '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    if ($r.json) {
        foreach ($k in @('ok', 'schema', 'op', 'clip', 'rig', 'bones', 'frames', 'fps', 'strips', 'tracks', 'loop', 'shape_targets', 'shape_tracks', 'unit', 'source_sha256')) {
            if ($r.json.ContainsKey($k)) { $exact["timeline.$k"] = $r.json[$k] }
        }
        if ($r.json.ContainsKey('duration')) { $floats['timeline.duration'] = [double]$r.json['duration'] }
        if ($r.json.ContainsKey('markers') -and $null -ne $r.json['markers']) {
            $i = 0
            foreach ($m in @($r.json['markers'])) {
                $exact["timeline.markers.$i.name"] = [string]$m['name']
                $exact["timeline.markers.$i.frame"] = [int]$m['frame']
                $floats["timeline.markers.$i.time"] = [double]$m['time']
                $i++
            }
        }
    }
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Invoke-ProjectInitSample {
    param([string]$Name, [string]$Category, [string]$DirName)
    $dirFull = Join-Path $workFull $DirName
    $dirRel = Join-Path $workRel $DirName
    $argsList = @('project', 'init', $dirRel, '--name', 'Sample', '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    if ($r.json) {
        foreach ($k in @('ok', 'schema', 'name')) { if ($r.json.ContainsKey($k)) { $exact["init.$k"] = $r.json[$k] } }
        $files = @($r.json['files'] | ForEach-Object { [string]$_ } | Sort-Object)
        $exact['init.file_count'] = $files.Count
        $exact['init.files'] = ($files -join ',')
    }
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Invoke-ProjectBuildSample {
    param([string]$Name, [string]$Category, [string]$InputRel, [string]$OutDirName)
    $outFull = Join-Path $workFull $OutDirName
    $outRel = Join-Path $workRel $OutDirName
    $argsList = @('project', 'build', $InputRel, '--out', $outRel, '--no-render', '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    if ($r.json) {
        foreach ($k in @('ok', 'schema', 'dry_run', 'built', 'exported', 'failed', 'artifact_count', 'success_count', 'project')) {
            if ($r.json.ContainsKey($k)) { $exact["build.$k"] = $r.json[$k] }
        }
        if ($r.json.ContainsKey('delivery_audit') -and $null -ne $r.json['delivery_audit']) {
            $da = $r.json['delivery_audit']
            foreach ($k in @('ok', 'match', 'declared', 'readable', 'unique_declared', 'unique_readable', 'success_count')) {
                if ((Test-HasKey $da $k)) { $exact["build.delivery_audit.$k"] = $da[$k] }
            }
        }
        if ($r.json.ContainsKey('results') -and $null -ne $r.json['results']) {
            foreach ($x in @($r.json['results'])) {
                $p = [string]$x['path']
                foreach ($k in @('ok', 'faces', 'watertight', 'role')) {
                    if ((Test-HasKey $x $k)) { $exact["build.results.$p.$k"] = $x[$k] }
                }
            }
        }
        if ($r.json.ContainsKey('artifacts') -and $null -ne $r.json['artifacts']) {
            foreach ($a in @($r.json['artifacts'])) {
                $leaf = [string]$a['leaf']
                $exact["build.artifacts.$leaf.type"] = [string]$a['type']
                $exact["build.artifacts.$leaf.source"] = [string]$a['source']
                $filePath = Join-Path $outFull $leaf
                Add-ArtifactHash $filePath $leaf $hashes
            }
        }
    }
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Invoke-ScaffoldCheckSample {
    param([string]$Name, [string]$Category, [string]$DirName)
    $dirRel = Join-Path $workRel $DirName
    $argsList = @('project', 'check', $dirRel, '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    Add-ProjectCheckFields $r.json $exact 'check'
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}
function Invoke-ScaffoldBuildSample {
    param([string]$Name, [string]$Category, [string]$DirName, [string]$OutDirName)
    $outFull = Join-Path $workFull $OutDirName
    $outRel = Join-Path $workRel $OutDirName
    $argsList = @('project', 'build', (Join-Path $workRel $DirName), '--out', $outRel, '--no-render', '--json')
    $r = Invoke-SampleCli $argsList
    $exact = [ordered]@{}; $floats = [ordered]@{}; $hashes = [ordered]@{}
    if ($r.json) {
        foreach ($k in @('ok', 'schema', 'dry_run', 'built', 'exported', 'failed', 'artifact_count', 'success_count', 'project')) {
            if ($r.json.ContainsKey($k)) { $exact["build.$k"] = $r.json[$k] }
        }
        if ($r.json.ContainsKey('results') -and $null -ne $r.json['results']) {
            foreach ($x in @($r.json['results'])) {
                $p = [string]$x['path']
                foreach ($k in @('ok', 'faces', 'watertight', 'role')) {
                    if ((Test-HasKey $x $k)) { $exact["build.results.$p.$k"] = $x[$k] }
                }
            }
        }
        if ($r.json.ContainsKey('artifacts') -and $null -ne $r.json['artifacts']) {
            foreach ($a in @($r.json['artifacts'])) {
                $leaf = [string]$a['leaf']
                $exact["build.artifacts.$leaf.type"] = [string]$a['type']
                $filePath = Join-Path $outFull $leaf
                Add-ArtifactHash $filePath $leaf $hashes
            }
        }
    }
    $s = New-SampleResult $Name $Category (ConvertTo-NormalizedCommand $argsList $workRel) $r.result $r.json $exact $floats $hashes
    $script:samples[$Name] = $s; Add-Sample $Name
}

Write-Host "Platform samples on $envId (binary $binaryRel)"
Push-Location $repoRoot
try {
    # CLI version evidence
    $specRun = Invoke-ProcessCapture -Exe $binaryFull -Arguments @('spec', 'cli', '--json') -WorkingDirectory $repoRoot -TimeoutSec 60
    $specJson = ConvertFrom-CliJson $specRun.stdout
    if ($specRun.exit -eq 0 -and $specJson) { $cliVersion = [string]$specJson['version'] } else { $cliSpecError = Limit-Text $specRun.stdout }

    # 1. geometry: eval + verify samples (float values, topology checks)
    Invoke-EvalSample 'geometry/gear_mount.eval' 'geometry' 'examples/gear_mount.vbuilder'
    Invoke-VerifySample 'geometry/gear_mount.verify' 'geometry' 'examples/gear_mount.vbuilder'
    Invoke-VerifySample 'geometry/bracket.verify' 'geometry' 'examples/bracket.vbuilder'
    Invoke-VerifySample 'geometry/flange.verify' 'geometry' 'examples/flange.vbuilder'

    # 2. examples: verify + GLB export hashes
    Invoke-EvalSample 'examples/quad_plate.eval' 'examples' 'examples/quad_plate.vbuilder'
    Invoke-ExportSample 'examples/quad_plate.export' 'examples' 'examples/quad_plate.vbuilder' 'quad_plate.glb'
    Invoke-ExportSample 'examples/mug.export' 'examples' 'examples/mug.vbuilder' 'mug.glb'
    Invoke-VerifySample 'examples/sphere_cone_stack.verify' 'examples' 'examples/sphere_cone_stack.vbuilder'
    Invoke-ExportSample 'examples/hex_nut.export' 'examples' 'examples/hex_nut.vbuilder' 'hex_nut.glb'

    # 3. characters: skinned bake + export + eval
    Invoke-EvalSample 'characters/human_180.eval' 'characters' 'examples/characters/human_180.vbuilder'
    Invoke-VerifySample 'characters/lune.verify' 'characters' 'examples/characters/lune.vbuilder'
    Invoke-BakeSample 'characters/human_180.bake-walk' 'characters' 'examples/characters/human_180.vbuilder' 'walk' 'human_180_walk.glb'
    Invoke-ExportSample 'characters/sword_110.export' 'characters' 'examples/characters/sword_110.vbuilder' 'sword_110.glb'

    # 4. game project: check + timeline check
    Invoke-ProjectCheckSample 'game-project/check' 'game-project' 'examples/game.vproject'
    Invoke-TimelineCheckSample 'game-project/timeline-check' 'game-project' 'examples/game.vproject'

    # 5. project build: game project --no-render + scaffold init/check/build
    Invoke-ProjectBuildSample 'project-build/game' 'project-build' 'examples/game.vproject' 'game-dist'
    Invoke-ProjectInitSample 'project-build/scaffold-init' 'project-build' 'scaffold'
    Invoke-ScaffoldCheckSample 'project-build/scaffold-check' 'project-build' 'scaffold'
    Invoke-ScaffoldBuildSample 'project-build/scaffold-build' 'project-build' 'scaffold' 'scaffold-dist'
} finally {
    $env:VBUILDER_HOME = $oldHome
    Pop-Location
}

$samplesOk = @($samples.Keys | Where-Object { $samples[$_].ok }).Count
$samplesFailed = $samples.Count - $samplesOk

$baselineInfo = [ordered]@{ provided = $false; path = ''; sha256 = ''; environment = ''; status = 'not_supplied'; diff = $null }
$baselineEnvId = ''
$baselineDiffOk = $true
if ($baselineFull) {
    $baselineText = Get-Content -Raw -LiteralPath $baselineFull
    $baselineJson = $baselineText | ConvertFrom-Json -AsHashtable -Depth 100
    $baselineEnvId = if ((Test-HasKey $baselineJson 'environment') -and $baselineJson['environment']) { [string]$baselineJson['environment']['id'] } else { [string]$baselineJson['environment_id'] }
    if (-not (Test-HasKey $baselineJson 'samples') -or $null -eq $baselineJson['samples']) {
        Write-Error "Baseline JSON has no samples object: $baselineFull"
        exit 1
    }
    $diff = Compare-SampleSets $samples $baselineJson['samples'] $ToleranceAbs $ToleranceRel
    $baselineDiffOk = [bool]$diff['ok']
    $baselineInfo = [ordered]@{
        provided = $true
        path = Get-NormalizedPath $baselineFull
        sha256 = Get-TextSha256 $baselineText
        environment = $baselineEnvId
        status = $(if ($baselineDiffOk) { 'match' } else { 'diff' })
        diff = $diff
    }
}

$unverified = [System.Collections.Generic.List[object]]::new()
foreach ($t in $supportedTargets) {
    if ($t -eq $envId) { continue }
    if ($baselineFull -and $baselineEnvId -eq $t) { continue }
    $reason = if ($baselineFull) { "baseline environment is '$baselineEnvId', not '$t'; no run or baseline evidence for $t on this machine" }
              elseif ($t -eq 'macos-arm64') { "no macOS arm64 baseline JSON supplied; only $envId samples were collected (macOS arm64 remains unverified)" }
              else { "no $t baseline JSON supplied; only $envId samples were collected ($t remains unverified)" }
    $unverified.Add([ordered]@{ environment = $t; status = 'unverified_environment'; reason = $reason })
}
if (-not $hostSupported) {
    $unverified.Add([ordered]@{ environment = $envId; status = 'unverified_environment'; reason = "host '$envId' is not a supported target (Windows x64 or macOS arm64 only); results are recorded but not accepted as a target pass" })
}

$hostOk = $samplesFailed -eq 0
$overallOk = $hostOk -and $baselineDiffOk -and $hostSupported -and ($cliSpecError -eq '')
$crossPlatformVerified = [bool]($baselineFull -and $baselineDiffOk -and $baselineEnvId -and ($baselineEnvId -ne $envId) -and ($unverified.Count -eq 0))

$report = [ordered]@{
    schema = 'vbuilder.platform-samples/1'
    generated_at = (Get-Date).ToUniversalTime().ToString('o')
    ok = [bool]$overallOk
    host_samples_ok = [bool]$hostOk
    cross_platform_verified = $crossPlatformVerified
    environment = [ordered]@{
        id = $envId
        platform = $osPlatform
        arch = $arch
        os_description = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        framework = [System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription
        powershell = $PSVersionTable.PSVersion.ToString()
        supported_target = [bool]$hostSupported
        cli_version = $cliVersion
        cli_spec_error = if ($cliSpecError) { Limit-Text $cliSpecError } else { '' }
        binary = $binaryRel
        binary_sha256 = Get-Sha256File $binaryFull
    }
    paths = [ordered]@{
        convention = 'repo-relative paths with forward slashes; work outputs shown as <work>/...'
        repo_root = '<repo>'
        work_dir = $workRel
    }
    tolerances = [ordered]@{
        absolute = $ToleranceAbs
        relative = $ToleranceRel
        comparison = 'abs(current - baseline) <= max(absolute, relative * abs(baseline)); exact fields and artifact hashes require equality'
    }
    samples = $samples
    baseline = $baselineInfo
    unverified_environment = @($unverified)
    limits = @(
        'Only the host platform is executed by this process; other targets require their own run and a baseline JSON diff.',
        'Project build samples use --no-render so PNG rasterizer output is not part of the cross-platform hash baseline.',
        'Real engine runtime (Unity/Unreal/BlackEngine) is never executed or verified here.',
        'A baseline match compares recorded numbers and hashes; it is not a substitute for platform acceptance (GUI, desktop journey, real engine).'
    )
    summary = [ordered]@{
        samples_total = $samples.Count
        samples_ok = $samplesOk
        samples_failed = $samplesFailed
        baseline_provided = [bool]$baselineFull
        baseline_environment = $baselineInfo.environment
        baseline_status = $baselineInfo.status
        baseline_diff_ok = [bool]$baselineDiffOk
        unverified_environments = $unverified.Count
        cross_platform_verified = $crossPlatformVerified
    }
}

$report | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $ReportPath -Encoding utf8
$summaryOut = [ordered]@{
    schema = 'vbuilder.platform-samples.summary/1'
    ok = [bool]$overallOk
    environment = $envId
    samples_total = $samples.Count
    samples_ok = $samplesOk
    samples_failed = $samplesFailed
    baseline_provided = [bool]$baselineFull
    baseline_status = $baselineInfo.status
    cross_platform_verified = $crossPlatformVerified
    unverified_environments = @($unverified | ForEach-Object { $_.environment })
    report = Get-NormalizedPath $ReportPath
}
Write-Host ('PLATFORM-SAMPLES-RESULT ' + ($summaryOut | ConvertTo-Json -Depth 8 -Compress))

if ($ownsWorkDir -and -not $KeepWork) {
    try { Remove-Item -LiteralPath $workFull -Recurse -Force -ErrorAction SilentlyContinue } catch { }
}
if ($overallOk) { exit 0 } else { exit 1 }
