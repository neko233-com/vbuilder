#requires -Version 7.0
<#
.SYNOPSIS
  VB-189 / VB-190 engine fixture probe and optional adapter execution report.
.DESCRIPTION
  Probe only unless -ReviewedFixture. For approved fixtures, bake a fresh walk clip, run
  the detected host or a trusted override, validate the adapter receipt and independently
  compare its first frame. Import, CPU readback and GPU execution are distinct results.
#>
[CmdletBinding()]
param(
    [string]$ReportPath = '',
    [string]$BlackEngineRoot = '',
    [string]$UnityRoot = '',
    [string]$UnrealRoot = '',
    [string]$BlackEngineFixtureCommand = '',
    [string]$UnityFixtureCommand = '',
    [string]$UnrealFixtureCommand = '',
    [ValidateSet('all','blackengine','unity','unreal')]
    [string]$OnlyEngine = 'all',
    [switch]$ReviewedFixture,
    [switch]$BlackEngineImportOnly,
    [switch]$BlackEngineMasks,
    [switch]$UnityPipeline,
    [string]$UnrealLevel = '',
    [string]$UnrealLevelSha256 = '',
    [switch]$RequireComplete,
    [switch]$SourceCli,
    [string]$Binary = '',
    [string]$WangExe = $env:WANG_EXE,
    [ValidateRange(1,3600)][int]$TimeoutSec = 360,
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile $(if ($BlackEngineImportOnly) { "Surface" } else { "Application" })

$repoRoot = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }
$hostOs = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'other' }
$hostArch = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
$hostId = "$hostOs-$($hostArch.ToLowerInvariant())"
$repoParent = Split-Path -Parent $repoRoot
. "$PSScriptRoot/engine-fixture-adapter.ps1"
if ($hostId -notin @('windows-x64','macos-arm64')) { throw 'Use Windows x64 or macOS arm64.' }
if ($UnityPipeline -and !$ReviewedFixture) { throw '-UnityPipeline requires -ReviewedFixture.' }
if ($BlackEngineMasks -and !$BlackEngineImportOnly) { throw '-BlackEngineMasks requires -BlackEngineImportOnly.' }
if ($BlackEngineImportOnly -and (!$ReviewedFixture -or $OnlyEngine -ne 'blackengine' -or $BlackEngineFixtureCommand -or $env:VBUILDER_BLACKENGINE_FIXTURE_CMD)) {
    throw '-BlackEngineImportOnly requires -ReviewedFixture -OnlyEngine blackengine and the built-in adapter.'
}
if ($UnrealLevel -or $UnrealLevelSha256) {
    if (!$ReviewedFixture -or $OnlyEngine -notin @('all','unreal') -or $UnrealFixtureCommand -or $env:VBUILDER_UNREAL_FIXTURE_CMD) {
        throw '-UnrealLevel requires -ReviewedFixture and the built-in Unreal adapter.'
    }
    if (!$UnrealLevel -or $UnrealLevel -match '^[\\/]{2}' -or $UnrealLevelSha256 -notmatch '^[a-fA-F0-9]{64}$') {
        throw 'Specify both -UnrealLevel and the independently reviewed -UnrealLevelSha256.'
    }
    $UnrealLevel = (Resolve-Path -LiteralPath $UnrealLevel).Path
    $levelItem = Get-Item -LiteralPath $UnrealLevel -Force
    if ($levelItem.PSIsContainer -or $levelItem.Name -cne 'VBFirst.umap' -or $levelItem.Length -gt 16MB -or
        $levelItem.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
        throw 'Expected an explicitly approved, standalone local VBFirst.umap fixture.'
    }
    if ((Get-FileHash -LiteralPath $UnrealLevel -Algorithm SHA256).Hash -ne $UnrealLevelSha256) {
        throw 'Unreal level digest mismatch.'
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
function Get-DisplayPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $full = [IO.Path]::GetFullPath($Path)
    $norm = Get-NormalizedPath $full
    if (-not [IO.Path]::IsPathRooted($norm)) { return $norm }
    $parentPrefix = ($repoParent -replace '\\', '/').TrimEnd('/') + '/'
    $fullSlash = $full -replace '\\', '/'
    if ($fullSlash.StartsWith($parentPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        return '<siblings>/' + $fullSlash.Substring($parentPrefix.Length)
    }
    if ($env:USERPROFILE) {
        $homePrefix = ($env:USERPROFILE -replace '\\', '/').TrimEnd('/') + '/'
        if ($fullSlash.StartsWith($homePrefix, [StringComparison]::OrdinalIgnoreCase)) {
            return '~/' + $fullSlash.Substring($homePrefix.Length)
        }
    }
    return $fullSlash
}
function Resolve-RepoOrAbsolutePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    if ([IO.Path]::IsPathRooted($Path)) { return [IO.Path]::GetFullPath($Path) }
    return [IO.Path]::GetFullPath((Join-Path $repoRoot $Path))
}
function Assert-BuildOutput {
    param([string]$Path)
    $rel = [IO.Path]::GetRelativePath($repoRoot,$Path)
    if ($rel -notmatch '^build[\\/]' -or $rel.Contains(':')) { throw 'Expected a path under build/.' }
    $current = $repoRoot
    foreach ($part in ($rel -split '[\\/]')) {
        if (!$part -or $part -in @('.', '..')) { throw 'Invalid output path.' }
        $current = Join-Path $current $part
        if ((Test-Path -LiteralPath $current) -and
            (Get-Item -LiteralPath $current -Force).Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
            throw 'Refusing a linked fixture directory or output file.'
        }
    }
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
    param([string]$Text, [int]$Max = 1200)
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
function Read-VersionFile {
    param([string]$Root)
    foreach ($name in @('VERSION', 'version.txt', 'version')) {
        $f = Join-Path $Root $name
        if (Test-Path -LiteralPath $f -PathType Leaf) {
            $line = @(Get-Content -LiteralPath $f | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -gt 0 } | Select-Object -First 1)
            if ($line.Count -gt 0) { return [pscustomobject]@{ version = [string]$line[0]; source = "version_file:$name" } }
        }
    }
    return $null
}
function Get-GitDescribe {
    param([string]$Root)
    if (-not (Test-Path -LiteralPath (Join-Path $Root '.git') -PathType Container)) { return $null }
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { return $null }
    $r = Invoke-ProcessCapture -Exe $git.Source -Arguments @('--no-optional-locks','-C', $Root, 'describe', '--tags', '--always', '--dirty') -WorkingDirectory $repoRoot -TimeoutSec 15
    if ($r.exit -eq 0 -and -not $r.start_error -and $r.stdout.Trim()) {
        return [pscustomobject]@{ version = $r.stdout.Trim(); source = 'git_describe' }
    }
    return $null
}
function Get-FileVersionString {
    param([string]$ExePath)
    if (-not $ExePath -or -not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { return $null }
    try {
        $vi = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($ExePath)
        if ($vi.ProductVersion) { return $vi.ProductVersion }
        if ($vi.FileVersion) { return $vi.FileVersion }
    } catch { }
    return $null
}
function Test-RepoFile {
    param([string]$Path)
    return (Test-Path -LiteralPath $Path -PathType Leaf)
}
function Get-ExistingEngineLogs {
    param([string]$Engine, [string[]]$ExtraPaths = @())
    $logs = [System.Collections.Generic.List[string]]::new()
    foreach ($p in $ExtraPaths) {
        if ([string]::IsNullOrWhiteSpace($p)) { continue }
        $full = Resolve-RepoOrAbsolutePath $p
        if (Test-RepoFile $full) { $logs.Add((Get-DisplayPath $full)) }
    }
    $logDir = Join-Path $repoRoot 'build/release-fixtures/engine-logs'
    if (Test-Path -LiteralPath $logDir -PathType Container) {
        $recent = @(Get-ChildItem -LiteralPath $logDir -Filter "$Engine-*.log" -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 5)
        foreach ($f in $recent) { $logs.Add((Get-NormalizedPath $f.FullName)) }
    }
    return @($logs | Select-Object -Unique)
}
function Resolve-FirstExisting {
    param([string[]]$Candidates, [switch]$File)
    foreach ($c in $Candidates) {
        if ([string]::IsNullOrWhiteSpace($c)) { continue }
        $full = Resolve-RepoOrAbsolutePath $c
        if ($File) { if (Test-RepoFile $full) { return $full } }
        else { if (Test-Path -LiteralPath $full -PathType Container) { return $full } }
    }
    return ''
}
function Get-StandardRootCandidates {
    param([string]$Engine)
    $list = [System.Collections.Generic.List[string]]::new()
    if ($Engine -eq 'unity') {
        if ($IsWindows) {
            if ($env:ProgramFiles) {
                $hub = Join-Path $env:ProgramFiles 'Unity\Hub\Editor'
                if (Test-Path -LiteralPath $hub -PathType Container) {
                    foreach ($d in @(Get-ChildItem -LiteralPath $hub -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) { $list.Add($d.FullName) }
                }
                $list.Add((Join-Path $env:ProgramFiles 'Unity\Editor'))
            }
            $x86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
            if ($x86) { $list.Add((Join-Path $x86 'Unity\Editor')) }
        } elseif ($IsMacOS) {
            $hub = '/Applications/Unity/Hub/Editor'
            if (Test-Path -LiteralPath $hub -PathType Container) {
                foreach ($d in @(Get-ChildItem -LiteralPath $hub -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) { $list.Add($d.FullName) }
            }
            $list.Add('/Applications/Unity/Unity.app')
        }
    } elseif ($Engine -eq 'unreal') {
        if ($IsWindows) {
            if ($env:ProgramFiles) {
                $epic = Join-Path $env:ProgramFiles 'Epic Games'
                if (Test-Path -LiteralPath $epic -PathType Container) {
                    foreach ($d in @(Get-ChildItem -LiteralPath $epic -Directory -Filter 'UE_*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) { $list.Add($d.FullName) }
                }
            }
        } elseif ($IsMacOS) {
            $epic = '/Users/Shared/Epic Games'
            if (Test-Path -LiteralPath $epic -PathType Container) {
                foreach ($d in @(Get-ChildItem -LiteralPath $epic -Directory -Filter 'UE_*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) { $list.Add($d.FullName) }
            }
        }
    }
    return @($list)
}
function Find-EngineExecutable {
    param([string]$Engine, [string]$Root, [string]$ExplicitPath = '')
    if ($ExplicitPath) {
        $p = Resolve-RepoOrAbsolutePath $ExplicitPath
        if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
    }
    if (-not $Root -or -not (Test-Path -LiteralPath $Root -PathType Container)) { return '' }
    $cands = if ($Engine -eq 'blackengine') {
        @('build/bin/blackengine.exe', 'build/bin/be.exe', 'build/bin/blackengine', 'build/bin/be', 'target/release/be.exe', 'target/release/be', 'be.exe', 'bin/blackengine.exe', 'bin/be.exe')
    } elseif ($Engine -eq 'unity') {
        @('Editor/Unity.exe', 'Editor/Unity.app/Contents/MacOS/Unity', 'Unity.app/Contents/MacOS/Unity', 'Contents/MacOS/Unity', 'Unity.exe')
    } else {
        @('Engine/Binaries/Win64/UnrealEditor-Cmd.exe', 'Engine/Binaries/Win64/UnrealEditor.exe', 'Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor', 'Engine/Binaries/Mac/UnrealEditor', 'UnrealEditor-Cmd.exe', 'UnrealEditor.exe')
    }
    foreach ($rel in $cands) {
        $full = Join-Path $Root $rel
        if (Test-Path -LiteralPath $full -PathType Leaf) { return $full }
    }
    return ''
}
function Get-VersionInfoForEngine {
    param([string]$Engine, [string]$Root, [string]$ExePath = '')
    $result = [ordered]@{ version = ''; source = 'unavailable' }
    if ($Root -and (Test-Path -LiteralPath $Root -PathType Container)) {
        if ($Engine -eq 'unreal') {
            $bj = Join-Path $Root 'Engine/Build/Build.version'
            if (Test-Path -LiteralPath $bj -PathType Leaf) {
                try {
                    $v = Get-Content -Raw -LiteralPath $bj | ConvertFrom-Json
                    $parts = @($v.MajorVersion, $v.MinorVersion, $v.PatchVersion) | Where-Object { $null -ne $_ }
                    if ($parts.Count -ge 3) {
                        $num = ($parts | ForEach-Object { [string]$_ }) -join '.'
                        $extra = @()
                        if ($v.BranchName) { $extra += [string]$v.BranchName }
                        if ($v.Changelist) { $extra += "CL$($v.Changelist)" }
                        $result.version = if ($extra.Count -gt 0) { "$num ($($extra -join ', '))" } else { $num }
                        $result.source = 'Engine/Build/Build.version'
                        return $result
                    }
                } catch { }
            }
        }
        $vf = Read-VersionFile $Root
        if ($vf) { $result.version = $vf.version; $result.source = $vf.source; return $result }
        if ($Engine -eq 'blackengine' -or $Engine -eq 'unity' -or $Engine -eq 'unreal') {
            $gd = Get-GitDescribe $Root
            if ($gd) { $result.version = $gd.version; $result.source = $gd.source; return $result }
        }
        if ($Engine -eq 'unity') {
            $hubVersion = Split-Path -Leaf $Root
            if ($hubVersion -match '^\d') { $result.version = "hub:$hubVersion"; $result.source = 'folder_name' }
        }
    }
    if ($ExePath) {
        $fv = Get-FileVersionString $ExePath
        if ($fv) { $result.version = $fv; $result.source = 'file_version_info'; return $result }
    }
    return $result
}
function Read-EngineEvidence {
    param($Fixture)
    $work = $Fixture.work
    Assert-BuildOutput $work
    $record = Get-EngineArtifact $work 'evidence.json'
    $path = Join-Path $work $record.path
    if ((Get-Item -LiteralPath $path).Length -gt 1MB) { throw 'Oversized fixture evidence.' }
    $e = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable -Depth 20
    foreach ($key in @('schema','engine','nonce','version','asset_sha256','reason')) {
        if ($e[$key] -isnot [string]) { throw "Expected string evidence: $key." }
    }
    if ($e -isnot [System.Collections.IDictionary] -or $e.schema -cne 'vbuilder.engine-evidence/1' -or
        $e.engine -cne $Fixture.engine -or $e.nonce -cne $Fixture.nonce -or $e.version -cne $Fixture.version -or
        $e.asset_sha256 -cne $Fixture.sha256 -or (Get-Sha256File $Fixture.asset) -cne $Fixture.sha256) {
        throw 'Unbound, stale or modified engine fixture evidence.'
    }
    if ($e.imported -isnot [bool] -or $e.runtime -isnot [bool] -or
        $e.metrics -isnot [System.Collections.IDictionary] -or $e.reason -isnot [string] -or !$e.reason.Trim()) {
        throw 'Malformed engine fixture claims.'
    }
    if ($e.imported -and (!$Fixture.version -or !$e.engine_log)) { throw 'Import requires version and a new engine log.' }
    if (($e.runtime -or $e.cpu_frame -or $e.frame) -and !$e.imported) { throw 'Frame claimed without an import.' }
    if ($e.runtime -ne [bool]$e.frame -or ($e.runtime -and
        ($e.backend -isnot [string] -or $e.backend -notin @('vulkan','d3d12','metal','d3d11')))) {
        throw 'Only a fresh GPU frame can verify runtime execution.'
    }
    $seen = @($Fixture.sha256, $record.sha256)
    foreach ($field in @('engine_log','play_log','hierarchy','animation','cpu_frame','frame')) {
        $claim = if ($field -in @('play_log','hierarchy','animation')) { $e.metrics[$field] } else { $e[$field] }
        if ($null -eq $claim) { continue }
        if ($claim -isnot [System.Collections.IDictionary] -or $claim.path -isnot [string] -or $claim.sha256 -isnot [string]) { throw "Invalid $field claim." }
        $actual = Get-EngineArtifact $work $claim.path
        if ($actual.sha256 -cne $claim.sha256 -or $actual.sha256 -in $seen) { throw "Duplicate or modified artifact: $field" }
        if ($field -in @('cpu_frame','frame') -and $actual.path -notmatch '\.png$') { throw 'Expected a PNG frame.' }
        $seen += $actual.sha256
    }
    $e['evidence_sha256'] = $record.sha256
    return $e
}

function Invoke-FixtureCli {
    param($Fixture, [string[]]$CliArgs)
    $program = $Binary
    if ($SourceCli) {
        $program = $WangExe
        $CliArgs = @('run','src/main.wang','--') + $CliArgs
    }
    $r = Invoke-ProcessCapture -Exe $program -Arguments ($CliArgs + '--json') -WorkingDirectory $repoRoot -TimeoutSec 60 -EnvOverrides $Fixture.env
    if ($r.exit -ne 0) { throw ('Fixture CLI failed: ' + (Limit-Text ($r.stderr + $r.stdout) 450)) }
    $j = $r.stdout | ConvertFrom-Json -AsHashtable -Depth 20
    if ($j.ok -ne $true) { throw 'Invalid CLI fixture response.' }
    return $j
}

function Compare-EngineFrame {
    param($Fixture, $Claim, [string]$Name, [string]$Reference)
    $actual = Join-Path $Fixture.work $Claim.path
    $diff = Join-Path $Fixture.work "$Name-diff.png"
    # Compare without silently retuning thresholds for different engine shaders.
    # The first-frame gate measures errors. It does not issue visual approval.
    $j = Invoke-FixtureCli $Fixture @('delivery','compare',$Reference,$actual,'--max-fraction','1','--tolerance','8','--heatmap',$diff)
    if ($j.schema -ne 'vbuilder.delivery.compare/1' -or $j.width -ne 640 -or $j.height -ne 960 -or
        (Get-Sha256File $actual) -cne $Claim.sha256) { throw 'Invalid or changed first frame.' }
    $j.reference = Get-NormalizedPath $Reference
    $j.actual = Get-NormalizedPath $actual
    $j.heatmap = Get-NormalizedPath $diff
    $j['reference_sha256'] = Get-Sha256File $Reference
    $j['actual_sha256'] = $Claim.sha256
    $j['heatmap_sha256'] = Get-Sha256File $diff
    $j['within_profile'] = ($j.mae -le 1.0 -and $j.fraction -le 0.01)
    if ($Name -eq 'gpu' -and $j.reference_sha256 -ceq $j.actual_sha256) {
        throw 'Identical GPU and CLI reference files are not independent evidence.'
    }
    if ($Name -eq 'gpu') {
        $wang = & "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
        $dest = Join-Path $Fixture.work 'iou'
        $build = Invoke-ProcessCapture $wang @('build-bin','integration/EngineIou.wang','--backend','native','--no-plugins','-o',$dest) $repoRoot 120 $Fixture.env
        if ($build.exit -ne 0) { throw ('Cannot build frame checker: ' + (Limit-Text ($build.stderr + $build.stdout))) }
        $measure = Invoke-ProcessCapture (Join-Path $dest "vbuilder$exeExt") @($j.reference,$j.actual) $repoRoot 60 $Fixture.env
        if ($measure.exit -ne 0) { throw ('Invalid frame silhouette: ' + (Limit-Text ($measure.stderr + $measure.stdout))) }
        $mask = $measure.stdout | ConvertFrom-Json -AsHashtable -Depth 6
        if (!$mask.ok -or $null -eq $mask.silhouette_iou -or $mask.reference_pixels -le 0 -or $mask.actual_pixels -le 0) {
            throw 'Empty or invalid silhouette result.'
        }
        $j['silhouette'] = $mask
    }
    return $j
}

function Invoke-EngineFixtureCommand {
    param($Fixture, [string]$Command, [int]$CmdTimeoutSec)
    $engineName = $Fixture.engine
    $logDir = Join-Path $repoRoot 'build/release-fixtures/engine-logs'
    Assert-BuildOutput $logDir
    New-Item -ItemType Directory -Force -Path $logDir | Out-Null
    $logPath = Join-Path $logDir "$engineName-$($Fixture.nonce).log"
    $pwshExe = Join-Path $PSHOME ("pwsh" + $exeExt)
    $arguments = @('-NoProfile','-NonInteractive')
    if ($Command) { $arguments += @('-Command',$Command) }
    else { $arguments += @('-File',(Join-Path $PSScriptRoot "invoke-$engineName-fixture.ps1")) }
    if (!$Command -and $engineName -eq 'blackengine' -and $BlackEngineImportOnly) {
        $arguments += '-ImportOnly'
        if ($BlackEngineMasks) { $arguments += '-Masks' }
    }
    $r = Invoke-ProcessCapture -Exe $pwshExe -Arguments $arguments -WorkingDirectory $repoRoot -TimeoutSec $CmdTimeoutSec -EnvOverrides $Fixture.env
    $logLines = @("engine: $engineName", "exit: $($r.exit)", "timed_out: $($r.timed_out)", "ms: $($r.ms)", '--- stdout ---', $r.stdout, '--- stderr ---', $r.stderr, '')
    $logLines | Out-File -LiteralPath $logPath -Encoding utf8 -NoClobber
    return [ordered]@{
        adapter = $(if ($Command) { 'operator' } else { "scripts/invoke-$engineName-fixture.ps1" })
        executed = !$r.start_error
        exit_code = [int]$r.exit
        timed_out = [bool]$r.timed_out
        start_error = [bool]$r.start_error
        ms = [int64]$r.ms
        log = Get-NormalizedPath $logPath
        log_sha256 = Get-Sha256File $logPath
    }
}

function Invoke-ReviewedFixture {
    param($Result, [string]$Root, [string]$Exe, [string]$Command, [string]$RunId, [int]$CmdTimeoutSec)
    $engineName = $Result.engine
    $work = Join-Path $repoRoot "build/engine/$RunId/$engineName"
    $homeDir = Join-Path $work 'home'
    $tmpDir = Join-Path $work 'tmp'
    Assert-BuildOutput $work
    if (Test-Path -LiteralPath $work) { throw 'Fixture directory must be new.' }
    New-Item -ItemType Directory -Path $homeDir, $tmpDir -Force | Out-Null
    $glb = Join-Path $work 'walk.glb'
    $asset = if ($engineName -eq 'blackengine') { $glb } else { Join-Path $work 'walk.fbx' }
    $nonce = [guid]::NewGuid().ToString('N')
    $f = @{
        engine = $engineName; version = $Result.version; nonce = $nonce; work = $work; asset = $asset
        env = @{
            VBUILDER_HOME = $homeDir; TEMP = $tmpDir; TMP = $tmpDir; TMPDIR = $tmpDir
            VBUILDER_ENGINE = $engineName; VBUILDER_ENGINE_ROOT = $Root; VBUILDER_ENGINE_EXE = $Exe
            VBUILDER_ENGINE_VERSION = $Result.version; VBUILDER_FIXTURE_NONCE = $nonce
            VBUILDER_FIXTURE_ENGINE = $engineName; VBUILDER_FIXTURE_WORK = $work
            VBUILDER_FIXTURE_ASSET = $asset; VBUILDER_FIXTURE_CLI = $Binary
            VBUILDER_UNITY_PIPELINE = $(if ($UnityPipeline) { '1' } else { '0' })
            VBUILDER_UNREAL_LEVEL = $(if ($engineName -eq 'unreal') { $UnrealLevel } else { $null })
            VBUILDER_UNREAL_LEVEL_SHA256 = $(if ($engineName -eq 'unreal') { $UnrealLevelSha256.ToLowerInvariant() } else { $null })
        }
    }
    if ($WangExe) { $f.env.WANG_EXE = $WangExe }
    if (!$env:WANG_HOME) { $f.env.WANG_HOME = Join-Path $repoRoot 'build/wang-home' }
    $model = 'examples/characters/human_180.vbuilder'
    $modelPath = Join-Path $repoRoot $model
    $sourceHash = Get-Sha256File $modelPath
    $bakeArgs = @('anim','bake',$model,'--anim','walk','--out')
    $bake = Invoke-FixtureCli $f ($bakeArgs + $glb)
    if ($bake.bones -lt 1 -or $bake.clips -ne 1 -or $bake.triangles -lt 1) { throw 'Missing rig, clip or geometry.' }
    if ($asset -ne $glb) {
        $fbx = Invoke-FixtureCli $f ($bakeArgs + $asset)
        if ($fbx.bones -ne $bake.bones -or $fbx.triangles -ne $bake.triangles -or $fbx.clips -ne 1) {
            throw 'FBX does not describe the matching GLB fixture.'
        }
    }
    $f.sha256 = Get-Sha256File $asset
    $result.fixture = [ordered]@{
        work = Get-NormalizedPath $work; source = $model; source_sha256 = $sourceHash
        asset = Get-NormalizedPath $asset; sha256 = $f.sha256; glb_sha256 = Get-Sha256File $glb
        clip = 'walk'; time_seconds = 0; view = 'blackengine'; size = '640x960'
        bones = $bake.bones; triangles = $bake.triangles
    }
    $exec = Invoke-EngineFixtureCommand $f $Command $CmdTimeoutSec
    $result.execution = $exec
    if ((Get-Sha256File $modelPath) -cne $sourceHash -or (Get-Sha256File $glb) -cne $result.fixture.glb_sha256) {
        throw 'Fixture source or reference GLB changed during execution.'
    }
    if ($exec.exit_code -ne 0 -or $exec.timed_out -or !$exec.executed) {
        # A later runtime failure need not erase a successfully proven import.
        if (!$exec.timed_out -and $exec.executed -and (Test-Path -LiteralPath (Join-Path $work 'evidence.json') -PathType Leaf)) {
            $partial = Read-EngineEvidence $f
            if ($partial.imported -and !$partial.runtime) {
                $result.import_verified = $true
                $result.evidence = $partial
            }
        }
        throw "Fixture failed (exit=$($exec.exit_code), timed_out=$($exec.timed_out)); see $($exec.log)"
    }
    $receipt = Read-EngineEvidence $f
    $result.evidence = $receipt
    $result.reason = $receipt.reason
    if (!$receipt.imported) { return }
    $result.import_verified = $true
    $metrics = $receipt.metrics
    if ($engineName -eq 'unreal' -and $UnrealLevel -and $receipt.runtime -and
        ($metrics.level_sha256 -ne $UnrealLevelSha256 -or (Get-Sha256File $UnrealLevel) -ne $UnrealLevelSha256)) {
        throw 'Unreal level changed or game receipt does not identify the reviewed level.'
    }
    $missing = @()
    foreach ($key in @('height_m','bones','materials','root_motion','events')) {
        if ($null -eq $metrics[$key] -or "$($metrics[$key])".Trim() -in @('','unknown','unverified','untested','n/a')) {
            $missing += $key
        }
    }
    $result.missing_metrics = $missing
    if ($receipt.cpu_frame -or $receipt.frame) {
        # Do not supply the expected image to the adapter: render after it exits.
        $reference = Join-Path $work 'reference.png'
        if (Test-Path -LiteralPath $reference) { throw 'Adapter left a reference frame behind.' }
        $null = Invoke-FixtureCli $f @('anim','preview',$glb,'--anim','walk','--time','0','--view','blackengine','--size','640x960','--render',$reference)
        if ($receipt.cpu_frame) { $result.cpu_comparison = Compare-EngineFrame $f $receipt.cpu_frame 'cpu' $reference }
        if ($receipt.frame) {
            $result.frame_comparison = Compare-EngineFrame $f $receipt.frame 'gpu' $reference
            $result.runtime_verified = $true
            $result.frame_compared = $true
        }
    }
    if ($null -ne $metrics.height_m -and !([double]$metrics.height_m -ge 1.75 -and [double]$metrics.height_m -le 2.05)) {
        throw 'Unexpected meter scale for the human_180 fixture (includes sockets).'
    }
    if ($null -ne $metrics.bones -and $metrics.bones -ne $bake.bones) { throw 'Imported bone count differs from baked rig.' }
    if ($null -ne $metrics.materials -and !([double]$metrics.materials -ge 1)) { throw 'No imported materials.' }
    if ($result.cpu_comparison -and !$result.cpu_comparison.within_profile) { throw 'Engine CPU reference drift.' }
    if ($null -ne $metrics.silhouette_iou -and !([double]$metrics.silhouette_iou -ge 0.95 -and [double]$metrics.silhouette_iou -le 1)) {
        throw 'First-frame silhouette mismatch.'
    }
    if ($result.frame_compared -and $result.frame_comparison.silhouette.silhouette_iou -lt 0.95) {
        throw 'GPU frame silhouette disagrees with the matching GLB preview.'
    }
    if ($result.runtime_verified -and $missing.Count -eq 0) { $result.status = 'passed' }
}

function New-EngineProbeResult {
    param([string]$Engine, [string]$Root, [string]$Exe, [string]$DetectionSource, [string]$ConfiguredCommand, [string]$RunId, [int]$CmdTimeoutSec)
    $versionInfo = Get-VersionInfoForEngine $Engine $Root $Exe
    $result = [ordered]@{
        engine = $Engine
        detected = [bool]($Root -or $Exe)
        root = $(if ($Root) { Get-DisplayPath $Root } else { '' })
        executable = $(if ($Exe) { Get-DisplayPath $Exe } else { '' })
        detection_source = $DetectionSource
        version = $versionInfo.version
        version_source = $versionInfo.source
        fixture_command_configured = [bool]($ConfiguredCommand -and $ConfiguredCommand.Trim())
        selected = ($OnlyEngine -in @('all',$Engine))
        status = 'untested'
        import_verified = $false
        runtime_verified = $false
        frame_compared = $false
        missing_metrics = @()
        execution = $null
        fixture = $null
        evidence = $null
        cpu_comparison = $null
        frame_comparison = $null
        existing_logs = @()
        reason = ''
    }
    if (!$result.selected) { $result.reason = 'Not selected.' }
    elseif (!$ReviewedFixture) { $result.reason = 'Probe only: -ReviewedFixture was not supplied.' }
    elseif (!$result.detected -or (!$Exe -and $Engine -ne 'blackengine')) { $result.reason = 'Engine installation not detected.' }
    elseif (!$result.version) { $result.reason = 'Engine version unavailable.' }
    else {
        try { Invoke-ReviewedFixture $result $Root $Exe (([string]$ConfiguredCommand).Trim()) $RunId $CmdTimeoutSec }
        catch { $result.status = 'failed'; $result.reason = $_.Exception.Message }
    }
    return $result
}

if ($SelfTest) {
    $checks = [ordered]@{}
    $nonce = [guid]::NewGuid().ToString('N')
    $tmpRoot = Join-Path $repoRoot "build/engine/selftest-$nonce"
    Assert-BuildOutput $tmpRoot
    New-Item -ItemType Directory -Force -Path (Join-Path $tmpRoot 'Engine/Build') | Out-Null
    '{"MajorVersion":5,"MinorVersion":4,"PatchVersion":1,"BranchName":"++UE5+Release","Changelist":12345}' | Set-Content -LiteralPath (Join-Path $tmpRoot 'Engine/Build/Build.version') -Encoding utf8
    $uv = Get-VersionInfoForEngine 'unreal' $tmpRoot ''
    $checks.unreal_build_version_parse = ($uv.version -match '^5\.4\.1' -and $uv.source -eq 'Engine/Build/Build.version')
    '1.2.3' | Set-Content -LiteralPath (Join-Path $tmpRoot 'VERSION') -Encoding utf8
    $bv = Get-VersionInfoForEngine 'blackengine' $tmpRoot ''
    $checks.version_file_parse = ($bv.version -eq '1.2.3' -and $bv.source -eq 'version_file:VERSION')
    $asset = Join-Path $tmpRoot 'input.txt'
    'synthetic self-test only' | Set-Content -LiteralPath $asset
    $f = @{
        work = $tmpRoot; asset = $asset; engine = 'selftest'; version = '1.2.3'; nonce = $nonce; sha256 = Get-Sha256File $asset
        env = @{
            VBUILDER_FIXTURE_NONCE = $nonce; VBUILDER_FIXTURE_ENGINE = 'selftest'; VBUILDER_ENGINE_VERSION = '1.2.3'
            VBUILDER_FIXTURE_WORK = $tmpRoot; VBUILDER_FIXTURE_ASSET = $asset
            TEMP = $tmpRoot; TMP = $tmpRoot; TMPDIR = $tmpRoot
        }
    }
    function Test-Rejected($fixture) {
        try { $null = Read-EngineEvidence $fixture; return $false } catch { return $true }
    }
    $exec = Invoke-EngineFixtureCommand $f 'exit 0' 15
    $checks.exit_zero_alone_is_rejected = ($exec.exit_code -eq 0 -and (Test-Rejected $f))
    $f.nonce = [guid]::NewGuid().ToString('N')
    $exec = Invoke-EngineFixtureCommand $f 'exit 7' 15
    $checks.nonzero_exit_recorded = ($exec.exit_code -eq 7)
    $f.nonce = [guid]::NewGuid().ToString('N')
    $f.env.VBUILDER_FIXTURE_NONCE = $f.nonce
    $cmd = '. ./scripts/engine-fixture-adapter.ps1; "synthetic engine log" | Set-Content (Join-Path $env:VBUILDER_FIXTURE_WORK "actual.log"); Write-EngineEvidence -Imported -EngineLog actual.log -Reason "synthetic self-test"'
    $exec = Invoke-EngineFixtureCommand $f $cmd 15
    $e = Read-EngineEvidence $f
    $checks.import_does_not_verify_runtime = ($exec.exit_code -eq 0 -and $e.imported -and !$e.runtime)
    $doc = Join-Path $tmpRoot 'evidence.json'
    $base = Get-Content -Raw -LiteralPath $doc
    foreach ($key in @('engine','version','nonce','asset_sha256','runtime','imported')) {
        $bad = $base | ConvertFrom-Json -AsHashtable
        $bad[$key] = if ($key -eq 'runtime') { $true } else { 'invalid' }
        $bad | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $doc
        $checks["reject_wrong_$key"] = Test-Rejected $f
    }
    $bad = $base | ConvertFrom-Json -AsHashtable
    $bad.engine_log.path = 'Engine/../actual.log'
    $bad | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $doc
    $checks.reject_traversal = Test-Rejected $f
    $base | Set-Content -LiteralPath $doc
    'changed' | Set-Content -LiteralPath $asset
    $checks.reject_asset_drift = Test-Rejected $f
    'synthetic self-test only' | Set-Content -LiteralPath $asset
    'changed' | Set-Content -LiteralPath (Join-Path $tmpRoot 'actual.log')
    $checks.reject_engine_log_drift = Test-Rejected $f
    $checks.display_path_sibling = ((Get-DisplayPath (Join-Path $repoParent 'BlackEngine')) -eq '<siblings>/BlackEngine')
    $ok = -not ($checks.Values -contains $false)
    $out = [ordered]@{ schema = 'vbuilder.engine-fixtures.selftest/1'; ok = $ok; checks = $checks; passed = @($checks.Values | Where-Object { $_ }).Count; failed = @($checks.Values | Where-Object { -not $_ }).Count }
    Write-Host ('ENGINE-FIXTURE-SELFTEST ' + ($out | ConvertTo-Json -Depth 8 -Compress))
    if ($ok) { exit 0 } else { exit 1 }
}

if ($SourceCli) {
    if (!$ReviewedFixture -or $RequireComplete -or $Binary) {
        throw 'Development source checks require -ReviewedFixture and cannot attest a native release binary.'
    }
    $WangExe = & "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
    if (!$ReportPath) { $ReportPath = 'build/engine-dev/source-cli.json' }
} elseif ($ReviewedFixture) {
    if (!$Binary) { $Binary = Join-Path $repoRoot ("build/bin/vbuilder-cli" + $exeExt) }
    $Binary = (Resolve-Path -LiteralPath $Binary).Path
    if (!$WangExe -and $IsWindows) { $WangExe = [Environment]::GetEnvironmentVariable('WANG_EXE','User') }
    if ($WangExe) { $WangExe = (Resolve-Path -LiteralPath $WangExe).Path }
}

if ([string]::IsNullOrWhiteSpace($ReportPath)) { $ReportPath = Join-Path $repoRoot 'build/release-fixtures/engine-fixtures.json' }
else {
    if ([IO.Path]::IsPathRooted($ReportPath)) { $ReportPath = [IO.Path]::GetFullPath($ReportPath) }
    else { $ReportPath = [IO.Path]::GetFullPath((Join-Path $repoRoot $ReportPath)) }
}
Assert-BuildOutput $ReportPath
if ($ReportPath -notmatch '\.json$') { throw 'ReportPath must be a JSON file under build/.' }
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ReportPath) | Out-Null
$runId = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6)

$engines = [System.Collections.Generic.List[object]]::new()

# --- BlackEngine ---
$beCandidateTexts = [System.Collections.Generic.List[string]]::new()
$beDefault = Join-Path $repoRoot '../BlackEngine'
if ($BlackEngineRoot) { $beCandidateTexts.Add($BlackEngineRoot) }
else {
    foreach ($n in @('VBUILDER_BLACKENGINE_ROOT', 'BLACKENGINE_ROOT', 'BLACKENGINE_HOME')) { if ([Environment]::GetEnvironmentVariable($n)) { $beCandidateTexts.Add([Environment]::GetEnvironmentVariable($n)) } }
    $beCandidateTexts.Add($beDefault)
}
$beRoot = Resolve-FirstExisting @($beCandidateTexts.ToArray())
$beSource = if (-not $beRoot) { 'none' } elseif ($BlackEngineRoot -and ((Resolve-RepoOrAbsolutePath $BlackEngineRoot) -eq $beRoot)) { 'parameter' } elseif ($beRoot -eq (Resolve-RepoOrAbsolutePath $beDefault)) { 'sibling_default' } else { 'environment' }
$beExplicitExe = ''
if (!$BlackEngineRoot) {
    foreach ($n in @('VBUILDER_BLACKENGINE_EXE', 'BLACKENGINE_EXE')) { if ([Environment]::GetEnvironmentVariable($n)) { $beExplicitExe = [Environment]::GetEnvironmentVariable($n); break } }
}
$beExe = Find-EngineExecutable -Engine 'blackengine' -Root $beRoot -ExplicitPath $beExplicitExe
$beCmd = if ($BlackEngineFixtureCommand) { $BlackEngineFixtureCommand } else { [Environment]::GetEnvironmentVariable('VBUILDER_BLACKENGINE_FIXTURE_CMD') }
$beResult = New-EngineProbeResult -Engine 'blackengine' -Root $beRoot -Exe $beExe -DetectionSource $beSource -ConfiguredCommand $beCmd -RunId $runId -CmdTimeoutSec $TimeoutSec
$beLogs = [System.Collections.Generic.List[string]]::new()
foreach ($p in @(([Environment]::GetEnvironmentVariable('VBUILDER_BLACKENGINE_LOG')), (([Environment]::GetEnvironmentVariable('BLACKENGINE_LOG'))))) {
    if ($p) { if (Test-RepoFile (Resolve-RepoOrAbsolutePath $p)) { $beLogs.Add((Get-DisplayPath (Resolve-RepoOrAbsolutePath $p))) } }
}
if ($beRoot) {
    foreach ($f in @(Get-ChildItem -LiteralPath $beRoot -Filter '*.log' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3)) { $beLogs.Add((Get-DisplayPath $f.FullName)) }
}
foreach ($l in @(Get-ExistingEngineLogs -Engine 'blackengine')) { $beLogs.Add($l) }
if ($beResult.execution -and $beResult.execution.log) { $beLogs.Add($beResult.execution.log) }
$beResult.existing_logs = @($beLogs | Select-Object -Unique)
$engines.Add($beResult)

# --- Unity ---
$unityTexts = [System.Collections.Generic.List[string]]::new()
if ($UnityRoot) { $unityTexts.Add($UnityRoot) }
foreach ($n in @('VBUILDER_UNITY_ROOT', 'UNITY_ROOT', 'UNITY_EDITOR', 'UNITY_PATH')) {
    if ($UnityRoot) { break }
    $v = [Environment]::GetEnvironmentVariable($n)
    if ($v) { $unityTexts.Add($v) }
}
$unityExplicitSource = if ($UnityRoot) { 'parameter' } elseif ($unityTexts.Count -gt 0) { 'environment' } else { '' }
$unityRoot = ''
$unityExe = ''
foreach ($t in $unityTexts) {
    $full = Resolve-RepoOrAbsolutePath $t
    if (Test-Path -LiteralPath $full -PathType Leaf) {
        $unityExe = $full
        $parent = Split-Path -Parent $full
        $unityRoot = if ((Split-Path -Leaf $parent) -eq 'Editor') { Split-Path -Parent $parent } else { $parent }
        break
    }
    if (Test-Path -LiteralPath $full -PathType Container) {
        $found = Find-EngineExecutable -Engine 'unity' -Root $full
        if ($found) { $unityRoot = $full; $unityExe = $found; break }
    }
}
$unitySource = $unityExplicitSource
if (-not $unityRoot -and $unityExplicitSource -ne 'parameter') {
    foreach ($cand in @(Get-StandardRootCandidates -Engine 'unity')) {
        $full = Resolve-RepoOrAbsolutePath $cand
        if (Test-Path -LiteralPath $full -PathType Container) {
            $found = Find-EngineExecutable -Engine 'unity' -Root $full
            if ($found) { $unityRoot = $full; $unityExe = $found; $unitySource = 'standard_path'; break }
        } elseif (Test-Path -LiteralPath $full -PathType Leaf) {
            $unityExe = $full; $unityRoot = Split-Path -Parent $full; $unitySource = 'standard_path'; break
        }
    }
}
if (-not $unitySource) { $unitySource = 'none' }
$unityCmd = if ($UnityFixtureCommand) { $UnityFixtureCommand } else { [Environment]::GetEnvironmentVariable('VBUILDER_UNITY_FIXTURE_CMD') }
$unityResult = New-EngineProbeResult -Engine 'unity' -Root $unityRoot -Exe $unityExe -DetectionSource $unitySource -ConfiguredCommand $unityCmd -RunId $runId -CmdTimeoutSec $TimeoutSec
$unityLogs = [System.Collections.Generic.List[string]]::new()
$unityLogEnv = [Environment]::GetEnvironmentVariable('VBUILDER_UNITY_LOG')
if ($unityLogEnv) { $full = Resolve-RepoOrAbsolutePath $unityLogEnv; if (Test-RepoFile $full) { $unityLogs.Add((Get-DisplayPath $full)) } }
if ($IsWindows -and $env:LOCALAPPDATA) {
    $editorLog = Join-Path $env:LOCALAPPDATA 'Unity\Editor\Editor.log'
    if (Test-RepoFile $editorLog) { $unityLogs.Add((Get-DisplayPath $editorLog)) }
} elseif ($IsMacOS) {
    $editorLog = Join-Path $env:HOME 'Library/Logs/Unity/Editor.log'
    if (Test-RepoFile $editorLog) { $unityLogs.Add((Get-DisplayPath $editorLog)) }
}
foreach ($l in @(Get-ExistingEngineLogs -Engine 'unity')) { $unityLogs.Add($l) }
if ($unityResult.execution -and $unityResult.execution.log) { $unityLogs.Add($unityResult.execution.log) }
$unityResult.existing_logs = @($unityLogs | Select-Object -Unique)
$engines.Add($unityResult)

# --- Unreal ---
$unrealTexts = [System.Collections.Generic.List[string]]::new()
if ($UnrealRoot) { $unrealTexts.Add($UnrealRoot) }
foreach ($n in @('VBUILDER_UNREAL_ROOT', 'UNREAL_ENGINE_ROOT', 'UE_ROOT', 'UNREAL_EDITOR')) {
    if ($UnrealRoot) { break }
    $v = [Environment]::GetEnvironmentVariable($n)
    if ($v) { $unrealTexts.Add($v) }
}
$unrealExplicitSource = if ($UnrealRoot) { 'parameter' } elseif ($unrealTexts.Count -gt 0) { 'environment' } else { '' }
$unrealRoot = ''; $unrealExe = ''
foreach ($t in $unrealTexts) {
    $full = Resolve-RepoOrAbsolutePath $t
    if (Test-Path -LiteralPath $full -PathType Leaf) {
        $unrealExe = $full
        $p = Split-Path -Parent $full
        if ($p -match '^(.*)[\\/]Engine[\\/]Binaries[\\/]') { $unrealRoot = $Matches[1] } else { $unrealRoot = $p }
        break
    }
    if (Test-Path -LiteralPath $full -PathType Container) {
        $found = Find-EngineExecutable -Engine 'unreal' -Root $full
        if ($found) { $unrealRoot = $full; $unrealExe = $found; break }
    }
}
$unrealSource = $unrealExplicitSource
if (-not $unrealRoot -and $unrealExplicitSource -ne 'parameter') {
    foreach ($cand in @(Get-StandardRootCandidates -Engine 'unreal')) {
        $full = Resolve-RepoOrAbsolutePath $cand
        if (Test-Path -LiteralPath $full -PathType Container) {
            $found = Find-EngineExecutable -Engine 'unreal' -Root $full
            if ($found) { $unrealRoot = $full; $unrealExe = $found; $unrealSource = 'standard_path'; break }
        }
    }
}
if (-not $unrealSource) { $unrealSource = 'none' }
$unrealCmd = if ($UnrealFixtureCommand) { $UnrealFixtureCommand } else { [Environment]::GetEnvironmentVariable('VBUILDER_UNREAL_FIXTURE_CMD') }
$unrealResult = New-EngineProbeResult -Engine 'unreal' -Root $unrealRoot -Exe $unrealExe -DetectionSource $unrealSource -ConfiguredCommand $unrealCmd -RunId $runId -CmdTimeoutSec $TimeoutSec
$unrealLogs = [System.Collections.Generic.List[string]]::new()
$unrealLogEnv = [Environment]::GetEnvironmentVariable('VBUILDER_UNREAL_LOG')
if ($unrealLogEnv) { $full = Resolve-RepoOrAbsolutePath $unrealLogEnv; if (Test-RepoFile $full) { $unrealLogs.Add((Get-DisplayPath $full)) } }
if ($unrealRoot) {
    $savedLogs = Join-Path $unrealRoot 'Saved/Logs'
    if (Test-Path -LiteralPath $savedLogs -PathType Container) {
        foreach ($f in @(Get-ChildItem -LiteralPath $savedLogs -Filter '*.log' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3)) { $unrealLogs.Add((Get-DisplayPath $f.FullName)) }
    }
}
foreach ($l in @(Get-ExistingEngineLogs -Engine 'unreal')) { $unrealLogs.Add($l) }
if ($unrealResult.execution -and $unrealResult.execution.log) { $unrealLogs.Add($unrealResult.execution.log) }
$unrealResult.existing_logs = @($unrealLogs | Select-Object -Unique)
$engines.Add($unrealResult)

$passed = @($engines | Where-Object { $_.status -eq 'passed' } | ForEach-Object { $_.engine })
$failed = @($engines | Where-Object { $_.status -eq 'failed' } | ForEach-Object { $_.engine })
$untested = @($engines | Where-Object { $_.status -eq 'untested' } | ForEach-Object { $_.engine })
$complete = @($engines | Where-Object { $_.selected -and $_.status -ne 'passed' }).Count -eq 0
$ok = ($failed.Count -eq 0) -and (!$RequireComplete -or $complete)

$report = [ordered]@{
    schema = $(if ($SourceCli) { 'vbuilder.engine-fixtures.development/1' } else { 'vbuilder.engine-fixtures/1' })
    generated_at = (Get-Date).ToUniversalTime().ToString('o')
    ok = [bool]$ok
    run_id = $runId
    complete = $complete -and !$SourceCli
    environment = [ordered]@{
        id = $hostId
        platform = $hostOs
        arch = $hostArch
        os_description = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        powershell = $PSVersionTable.PSVersion.ToString()
    }
    probe = [ordered]@{
        timeout_sec = $TimeoutSec
        selection = $OnlyEngine
        reviewed_fixture = [bool]$ReviewedFixture
        source_cli = [bool]$SourceCli
        blackengine_import_only = [bool]$BlackEngineImportOnly
        blackengine_masks = [bool]$BlackEngineMasks
        require_complete = [bool]$RequireComplete
        unity_pipeline = [bool]$UnityPipeline
        unreal_level_requested = [bool]$UnrealLevel
        unreal_level_sha256 = $UnrealLevelSha256.ToLowerInvariant()
        fixture_command_env_vars = @('VBUILDER_BLACKENGINE_FIXTURE_CMD', 'VBUILDER_UNITY_FIXTURE_CMD', 'VBUILDER_UNREAL_FIXTURE_CMD')
        contract = 'vbuilder.engine-evidence/1: bind nonce, version, input and log; require imported metrics and independent GPU PNG comparison for passed.'
        external_engine_pass_is_never_inferred = $true
    }
    engines = @($engines)
    passed = $passed
    failed = $failed
    untested = $untested
    summary = [ordered]@{
        total = $engines.Count
        passed = $passed.Count
        failed = $failed.Count
        untested = $untested.Count
        detected = @($engines | Where-Object { $_.detected }).Count
        imported = @($engines | Where-Object { $_.import_verified }).Count
        runtime_verified = @($engines | Where-Object { $_.runtime_verified }).Count
        frames_compared = @($engines | Where-Object { $_.frame_compared }).Count
        fixture_commands_configured = @($engines | Where-Object { $_.fixture_command_configured }).Count
    }
    limits = @(
        'File/root/version detection is not a real-engine import or runtime test.',
        'Adapter implementations are trusted; replay and artifact drift checks do not authenticate a malicious host.',
        'A verified GPU frame is a single fixed-view geometry comparison, not visual approval, material equivalence or interactive game playback.',
        'Without -RequireComplete, ok means only that no attempted check failed; see complete and individual stages.'
    )
}
$report | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $ReportPath -Encoding utf8
$summaryOut = [ordered]@{
    schema = 'vbuilder.engine-fixtures.summary/1'
    ok = [bool]$ok
    complete = $report.complete
    passed = $passed
    failed = $failed
    untested = $untested
    detected = $report.summary.detected
    report = Get-NormalizedPath $ReportPath
}
Write-Host ('ENGINE-FIXTURE-RESULT ' + ($summaryOut | ConvertTo-Json -Depth 8 -Compress))
if ($ok) { exit 0 } else { exit 1 }
} finally { $env:CWANG = $previousWangMode }
