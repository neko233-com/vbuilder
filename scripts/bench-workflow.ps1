#requires -Version 7.0
<#
.SYNOPSIS
    Native headless load/edit budget report. Runtime outputs stay under build/.
.EXAMPLE
    pwsh -NoProfile -File scripts/bench-workflow.ps1 -Warmup 2 -Iterations 15
.EXAMPLE
    pwsh -NoProfile -File scripts/bench-workflow.ps1 -Baseline build/workflow-bench/previous/report.json -MaxRegressionPct 20
#>
[CmdletBinding()]
param(
    [string]$WangExe=$env:WANG_EXE,
    [ValidateRange(1,20)][int]$Warmup=2,
    [ValidateRange(3,100)][int]$Iterations=15,
    [ValidateRange(1,3600)][int]$TimeoutSec=180,
    [string]$Baseline='',
    [ValidateRange(0,1000)][double]$MaxRegressionPct=20
)
$ErrorActionPreference='Stop'
$arch=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
if ($IsWindows -and $arch -eq 'X64') { $platform='windows-x64'; $ext='.exe' }
elseif ($IsMacOS -and $arch -eq 'Arm64') { $platform='macos-arm64'; $ext='' }
else { throw 'Use Windows x64 or macOS arm64.' }
$repo=Split-Path -Parent $PSScriptRoot
if (!$WangExe -and $IsWindows) { $WangExe=[Environment]::GetEnvironmentVariable('WANG_EXE','User') }
if (!$WangExe) { $WangExe=Join-Path $repo "../wang/target/release/wang$ext" }
$WangExe=(Resolve-Path -LiteralPath $WangExe).Path
$fixture='scripts/workflow-fixture.wang'
$sourceHash=(Get-FileHash -LiteralPath (Join-Path $repo $fixture)).Hash
$previous=$null
if ($Baseline) {
    $previous=Get-Content -LiteralPath $Baseline -Raw | ConvertFrom-Json -Depth 16
    if ($previous.schema -ne 'vbuilder.workflow-bench/1' -or $previous.platform -ne $platform -or
        $previous.fixture_sha256 -ne $sourceHash -or $previous.stages.Count -ne 8 -or !$previous.complete) {
        throw 'Use a complete baseline for this OS, architecture and fixture.'
    }
}
$work=Join-Path $repo ('build/workflow-bench/'+$platform+'-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $work -Force
$binary=Join-Path $work "bin/vbuilder$ext"
$rows=[Collections.Generic.List[object]]::new()
$summary=[Collections.Generic.List[object]]::new()
$over=[Collections.Generic.List[object]]::new()
$old=@{}
foreach ($key in 'TEMP','TMP','TMPDIR','VBUILDER_HOME','WANG_HOME') { $old[$key]=[Environment]::GetEnvironmentVariable($key) }

function Sample-Workload([string]$Name,[int]$Iteration) {
    $start=[Diagnostics.ProcessStartInfo]::new()
    $start.FileName=$binary
    $start.ArgumentList.Add($Name)
    $start.WorkingDirectory=$repo
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardError=$start.RedirectStandardOutput=$start.RedirectStandardInput=$true
    $p=[Diagnostics.Process]::new()
    $p.StartInfo=$start
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $started=$false
    try {
        $started=$p.Start()
        $errors=$p.StandardError.ReadToEndAsync()
        $lastCpu=0.0
        foreach ($phase in 'ready','load','interaction') {
            $task=$p.StandardOutput.ReadLineAsync()
            $rss=0L
            do {
                if ($timer.Elapsed.TotalSeconds -gt $TimeoutSec) { throw "$Name/$phase timed out" }
                if (!$p.HasExited) {
                    $p.Refresh()
                    $rss=[Math]::Max($rss,$p.WorkingSet64)
                }
            } until ($task.Wait(2))
            $text=$task.GetAwaiter().GetResult()
            if (!$text -or $p.HasExited) {
                if (!$p.WaitForExit(1500)) { throw "$Name unexpected output closure" }
                throw "$Name failed: $($errors.GetAwaiter().GetResult())"
            }
            $row=$text | ConvertFrom-Json
            if ($row.phase -ne $phase -or $row.fixture -ne $Name -or $row.operations -lt 1 -or $row.input_sha256.Length -ne 64) {
                throw "Invalid fixture response: $text"
            }
            $p.Refresh()
            $rss=[Math]::Max($rss,$p.WorkingSet64)
            $cpu=$p.TotalProcessorTime.TotalMilliseconds
            if ($phase -ne 'ready' -and $Iteration -ge 0) {
                $rows.Add([pscustomobject]@{
                    fixture=$Name; phase=$phase; iteration=$Iteration; triangles=$row.triangles
                    input_sha256=$row.input_sha256; operations=$row.operations; signal=$row.signal
                    ms_per_op=$row.elapsed_ms/[double]$row.operations
                    cpu_ms_per_op=($cpu-$lastCpu)/[double]$row.operations
                    sampled_peak_bytes=$rss
                })
            }
            $lastCpu=$cpu
            $p.StandardInput.WriteLine('next')
            $p.StandardInput.Flush()
        }
        if (!$p.WaitForExit(5000) -or $p.ExitCode) { throw "$Name did not exit cleanly" }
    } finally {
        if ($started -and !$p.HasExited) { $p.Kill($true); $p.WaitForExit() }
        $p.Dispose()
    }
}

function Median([double[]]$Values) {
    $s=@($Values | Sort-Object)
    $lo=[int][Math]::Floor(($s.Count-1)/2)
    $hi=[int][Math]::Floor($s.Count/2)
    return ($s[$lo]+$s[$hi])/2
}

function P95([double[]]$Values) {
    $s=@($Values | Sort-Object)
    return $s[[int][Math]::Ceiling(0.95*$s.Count)-1]
}

$complete=$false
Push-Location $repo
try {
    $env:TEMP=$env:TMP=$env:TMPDIR=$work
    $env:VBUILDER_HOME=Join-Path $work 'settings'
    $env:WANG_HOME=Join-Path $repo 'build/wang-home'
    & $WangExe build-bin $fixture --backend native --no-plugins -o (Join-Path $work 'bin') *> (Join-Path $work 'compile.log')
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $binary)) { throw "AOT fixture build failed: $work/compile.log" }
    foreach ($name in 'prop','proxy','scene','take') {
        for ($i=-$Warmup; $i -lt $Iterations; $i++) { Sample-Workload $name $i }
        foreach ($phase in 'load','interaction') {
            $samples=@($rows.Where({$_.fixture -eq $name -and $_.phase -eq $phase}))
            if ($samples.Count -ne $Iterations -or @($samples.input_sha256 | Sort-Object -Unique).Count -ne 1 -or
                @($samples.signal | Sort-Object -Unique).Count -ne 1 -or $samples[0].triangles -le 0) {
                throw "$name/$phase incomplete or nondeterministic workload"
            }
            $stage=[pscustomobject]@{
                fixture=$name; phase=$phase; input_sha256=$samples[0].input_sha256
                triangles=$samples[0].triangles; operations=$samples[0].operations; signal=$samples[0].signal
                median_ms=Median $samples.ms_per_op; p95_ms=P95 $samples.ms_per_op
                cpu_median_ms=Median $samples.cpu_ms_per_op; cpu_p95_ms=P95 $samples.cpu_ms_per_op
                sampled_peak_bytes=($samples.sampled_peak_bytes | Measure-Object -Maximum).Maximum
            }
            $summary.Add($stage)
            if (!$previous) { continue }
            $prior=@($previous.stages.Where({$_.fixture -eq $name -and $_.phase -eq $phase}))
            if ($prior.Count -ne 1 -or $prior[0].input_sha256 -ne $stage.input_sha256 -or
                $prior[0].triangles -ne $stage.triangles -or $prior[0].operations -ne $stage.operations -or
                [Math]::Abs($prior[0].signal-$stage.signal) -gt 1e-6) { throw "$name/$phase baseline content mismatch" }
            foreach ($metric in 'median_ms','p95_ms','cpu_median_ms','cpu_p95_ms','sampled_peak_bytes') {
                # Ignore a single coarse timer tick; RSS is sampled, not a
                # platform peak counter and includes allocator-resident data.
                $floor=switch ($metric) { 'sampled_peak_bytes' { 1MB } { $_ -like 'cpu_*' } { 16/$stage.operations } default { 1/$stage.operations } }
                $oldValue=[double]$prior[0].$metric
                $budget=$oldValue+[Math]::Max([double]$floor,$oldValue*$MaxRegressionPct/100)
                if ($stage.$metric -gt $budget) {
                    $over.Add([ordered]@{ fixture=$name; phase=$phase; metric=$metric; baseline=$oldValue; limit=$budget; actual=$stage.$metric })
                }
            }
        }
    }
    $complete=$true
} finally {
    Pop-Location
    foreach ($key in $old.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key]) }
    $report=Join-Path $work 'report.json'
    [ordered]@{
        schema='vbuilder.workflow-bench/1'; complete=$complete; platform=$platform
        fixture_sha256=$sourceHash; compiler_sha256=(Get-FileHash -LiteralPath $WangExe).Hash
        iterations=$Iterations; warmup=$Warmup; baseline=$Baseline; max_regression_pct=$MaxRegressionPct
        stages=$summary.ToArray(); over_budget=$over.ToArray(); samples=$rows.ToArray()
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $report -Encoding utf8
    Write-Host $report
}
if ($over.Count) { throw "$($over.Count) stage budget regression(s): see over_budget in $report" }
