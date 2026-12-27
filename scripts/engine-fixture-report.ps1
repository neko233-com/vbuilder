#requires -Version 7.0
<#
.SYNOPSIS
  VB-189 / VB-190 engine fixture probe and optional adapter execution report.
.DESCRIPTION
  Probes for BlackEngine / Unity / Unreal fixture roots, executables, env vars, versions and
  existing logs. If a fixture command is configured (parameters or
  VBUILDER_<ENGINE>_FIXTURE_CMD), it runs that command once, captures stdout/stderr to a log and
  records the actual exit code/result. Without a configured command every engine stays explicitly
  untested/unverified. This script never invents a real-engine pass from a local CPU/software
  adapter or from file presence alone.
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
    [int]$TimeoutSec = 120,
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }
$hostOs = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'other' }
$hostArch = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
$hostId = "$hostOs-$($hostArch.ToLowerInvariant())"
$repoParent = Split-Path -Parent $repoRoot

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
    $r = Invoke-ProcessCapture -Exe $git.Source -Arguments @('-C', $Root, 'describe', '--tags', '--always', '--dirty') -WorkingDirectory $repoRoot -TimeoutSec 15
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
        @('Editor/Unity.exe', 'Editor/Unity.app/Contents/MacOS/Unity', 'Unity.app/Contents/MacOS/Unity', 'Unity.exe')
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
function Invoke-EngineFixtureCommand {
    param(
        [string]$Engine,
        [string]$Command,
        [string]$Root = '',
        [string]$RunId,
        [int]$CmdTimeoutSec = 120
    )
    $cmd = $Command.Trim()
    if (-not $cmd) { return $null }
    $logDir = Join-Path $repoRoot 'build/release-fixtures/engine-logs'
    New-Item -ItemType Directory -Force -Path $logDir | Out-Null
    $workDir = Join-Path $repoRoot "build/release-fixtures/engine-work/$Engine-$RunId"
    $homeDir = Join-Path $workDir 'home'
    $tmpDir = Join-Path $workDir 'tmp'
    New-Item -ItemType Directory -Force -Path $homeDir, $tmpDir | Out-Null
    $logPath = Join-Path $logDir "$Engine-$RunId.log"
    $pwshExe = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
    $envOverrides = @{
        VBUILDER_HOME = $homeDir
        VBUILDER_ENGINE = $Engine
        VBUILDER_FIXTURE_ENGINE = $Engine
        TEMP = $tmpDir
        TMP = $tmpDir
        TMPDIR = $tmpDir
    }
    if ($Root) { $envOverrides['VBUILDER_ENGINE_ROOT'] = $Root }
    $r = Invoke-ProcessCapture -Exe $pwshExe -Arguments @('-NoProfile', '-NonInteractive', '-Command', $cmd) -WorkingDirectory $repoRoot -TimeoutSec $CmdTimeoutSec -EnvOverrides $envOverrides
    $logLines = @("engine: $Engine", "command: $cmd", "exit: $($r.exit)", "timed_out: $($r.timed_out)", "ms: $($r.ms)", '--- stdout ---', $r.stdout, '--- stderr ---', $r.stderr, '')
    Set-Content -LiteralPath $logPath -Value $logLines -Encoding utf8
    $passed = ($r.exit -eq 0) -and (-not $r.timed_out) -and (-not $r.start_error)
    return [ordered]@{
        configured = $true
        command = $cmd
        executed = $true
        exit_code = [int]$r.exit
        timed_out = [bool]$r.timed_out
        start_error = [bool]$r.start_error
        ms = [int64]$r.ms
        status = $(if ($passed) { 'passed' } else { 'failed' })
        runtime_verified = [bool]$passed
        log = Get-NormalizedPath $logPath
        log_sha256 = (Get-Sha256File $logPath)
        stdout_tail = Limit-Text $r.stdout 400
        stderr_tail = Limit-Text $r.stderr 400
    }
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
        status = 'untested'
        runtime_verified = $false
        execution = $null
        existing_logs = @()
        reason = ''
    }
    if ($result.fixture_command_configured) {
        $exec = Invoke-EngineFixtureCommand -Engine $Engine -Command $ConfiguredCommand -Root $Root -RunId $RunId -CmdTimeoutSec $CmdTimeoutSec
        $result.execution = $exec
        $result.status = $exec.status
        $result.runtime_verified = [bool]$exec.runtime_verified
        $result.reason = if ($exec.status -eq 'passed') { 'configured fixture command executed and exited 0 (actual adapter result; not inferred from files)' }
                        else { "configured fixture command failed (exit=$($exec.exit_code), timed_out=$($exec.timed_out))" }
    } else {
        $result.reason = if ($result.detected) { 'engine installation/root detected but no fixture command configured; runtime remains untested/unverified' }
                        else { 'no engine root/executable detected and no fixture command configured; runtime unavailable/untested' }
    }
    return $result
}

if ($SelfTest) {
    $checks = [ordered]@{}
    $tmpRoot = Join-Path $repoRoot ('build/release-fixtures/selftest-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path (Join-Path $tmpRoot 'Engine/Build') | Out-Null
    try {
        '{"MajorVersion":5,"MinorVersion":4,"PatchVersion":1,"BranchName":"++UE5+Release","Changelist":12345}' | Set-Content -LiteralPath (Join-Path $tmpRoot 'Engine/Build/Build.version') -Encoding utf8
        $uv = Get-VersionInfoForEngine 'unreal' $tmpRoot ''
        $checks['unreal_build_version_parse'] = ($uv.version -match '^5\.4\.1' -and $uv.source -eq 'Engine/Build/Build.version')
        '1.2.3' | Set-Content -LiteralPath (Join-Path $tmpRoot 'VERSION') -Encoding utf8
        $bv = Get-VersionInfoForEngine 'blackengine' $tmpRoot ''
        $checks['version_file_parse'] = ($bv.version -eq '1.2.3' -and $bv.source -eq 'version_file:VERSION')
        $okRun = Invoke-EngineFixtureCommand -Engine 'selftest' -Command "Write-Output 'fixture-ok'; exit 0" -RunId 'selftest'
        $checks['fixture_command_pass_recorded'] = ($okRun.status -eq 'passed' -and $okRun.exit_code -eq 0 -and $okRun.runtime_verified -and (Test-Path -LiteralPath (Join-Path $repoRoot $okRun.log) -PathType Leaf))
        $failRun = Invoke-EngineFixtureCommand -Engine 'selftest' -Command "Write-Output 'fixture-fail'; exit 7" -RunId 'selftest'
        $checks['fixture_command_fail_recorded'] = ($failRun.status -eq 'failed' -and $failRun.exit_code -eq 7 -and -not $failRun.runtime_verified)
        $probe = New-EngineProbeResult -Engine 'unreal' -Root $tmpRoot -Exe '' -DetectionSource 'selftest' -ConfiguredCommand '' -RunId 'selftest'
        $checks['no_command_is_untested'] = ($probe.status -eq 'untested' -and -not $probe.runtime_verified -and $probe.detected)
        $checks['display_path_sibling'] = ((Get-DisplayPath (Join-Path $repoParent 'BlackEngine')) -eq '<siblings>/BlackEngine')
    } finally {
        Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
        foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'build/release-fixtures/engine-logs') -Filter 'selftest-*.log' -File -ErrorAction SilentlyContinue)) {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath (Join-Path $repoRoot 'build/release-fixtures/engine-work/selftest-selftest') -Recurse -Force -ErrorAction SilentlyContinue
    }
    $ok = -not ($checks.Values -contains $false)
    $out = [ordered]@{ schema = 'vbuilder.engine-fixtures.selftest/1'; ok = $ok; checks = $checks; passed = @($checks.Values | Where-Object { $_ }).Count; failed = @($checks.Values | Where-Object { -not $_ }).Count }
    Write-Host ('ENGINE-FIXTURE-SELFTEST ' + ($out | ConvertTo-Json -Depth 8 -Compress))
    if ($ok) { exit 0 } else { exit 1 }
}

if ([string]::IsNullOrWhiteSpace($ReportPath)) { $ReportPath = Join-Path $repoRoot 'build/release-fixtures/engine-fixtures.json' }
else {
    if ([IO.Path]::IsPathRooted($ReportPath)) { $ReportPath = [IO.Path]::GetFullPath($ReportPath) }
    else { $ReportPath = [IO.Path]::GetFullPath((Join-Path $repoRoot $ReportPath)) }
}
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ReportPath) | Out-Null
$runId = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6)

$engines = [System.Collections.Generic.List[object]]::new()

# --- BlackEngine ---
$beCandidateTexts = [System.Collections.Generic.List[string]]::new()
if ($BlackEngineRoot) { $beCandidateTexts.Add($BlackEngineRoot) }
foreach ($n in @('VBUILDER_BLACKENGINE_ROOT', 'BLACKENGINE_ROOT', 'BLACKENGINE_HOME')) { if ([Environment]::GetEnvironmentVariable($n)) { $beCandidateTexts.Add([Environment]::GetEnvironmentVariable($n)) } }
$beDefault = Join-Path $repoRoot '../BlackEngine'
$beCandidateTexts.Add($beDefault)
$beRoot = Resolve-FirstExisting @($beCandidateTexts.ToArray())
$beSource = if (-not $beRoot) { 'none' } elseif ($BlackEngineRoot -and ((Resolve-RepoOrAbsolutePath $BlackEngineRoot) -eq $beRoot)) { 'parameter' } elseif ($beRoot -eq (Resolve-RepoOrAbsolutePath $beDefault)) { 'sibling_default' } else { 'environment' }
$beExplicitExe = ''
foreach ($n in @('VBUILDER_BLACKENGINE_EXE', 'BLACKENGINE_EXE')) { if ([Environment]::GetEnvironmentVariable($n)) { $beExplicitExe = [Environment]::GetEnvironmentVariable($n); break } }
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
$beResult['adapter_hint'] = 'scripts/test-engine-handoff.ps1 requires explicit -ReviewedFixture and art review; not executed automatically'
$engines.Add($beResult)

# --- Unity ---
$unityTexts = [System.Collections.Generic.List[string]]::new()
if ($UnityRoot) { $unityTexts.Add($UnityRoot) }
foreach ($n in @('VBUILDER_UNITY_ROOT', 'UNITY_ROOT', 'UNITY_EDITOR', 'UNITY_PATH')) {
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
if (-not $unityRoot) {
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
        if ((Split-Path -Leaf $p) -match 'Binaries') { $unrealRoot = Split-Path -Parent (Split-Path -Parent $p) } else { $unrealRoot = $p }
        break
    }
    if (Test-Path -LiteralPath $full -PathType Container) {
        $found = Find-EngineExecutable -Engine 'unreal' -Root $full
        if ($found) { $unrealRoot = $full; $unrealExe = $found; break }
    }
}
$unrealSource = $unrealExplicitSource
if (-not $unrealRoot) {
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
$ok = ($failed.Count -eq 0)

$report = [ordered]@{
    schema = 'vbuilder.engine-fixtures/1'
    generated_at = (Get-Date).ToUniversalTime().ToString('o')
    ok = [bool]$ok
    environment = [ordered]@{
        id = $hostId
        platform = $hostOs
        arch = $hostArch
        os_description = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        powershell = $PSVersionTable.PSVersion.ToString()
    }
    probe = [ordered]@{
        timeout_sec = $TimeoutSec
        fixture_command_env_vars = @('VBUILDER_BLACKENGINE_FIXTURE_CMD', 'VBUILDER_UNITY_FIXTURE_CMD', 'VBUILDER_UNREAL_FIXTURE_CMD')
        contract = 'configured command runs once via pwsh 7 from the repo root; exit 0 = passed (executed adapter evidence), non-zero/timeout = failed; no command = untested/unverified'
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
        fixture_commands_configured = @($engines | Where-Object { $_.fixture_command_configured }).Count
    }
    limits = @(
        'File/root/version detection is not a real-engine import or runtime test.',
        'Unity/Unreal/BlackEngine runtime remains unverified unless a configured fixture command actually ran and exited 0.',
        'A passed result reflects the user-supplied fixture command contract (exit code + captured log); this script does not supply or fake engine adapters.',
        'VB-190 independent game frame comparison is not implied by this report; real runtime frame capture remains untested without an engine fixture.'
    )
}
$report | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $ReportPath -Encoding utf8
$summaryOut = [ordered]@{
    schema = 'vbuilder.engine-fixtures.summary/1'
    ok = [bool]$ok
    passed = $passed
    failed = $failed
    untested = $untested
    detected = $report.summary.detected
    report = Get-NormalizedPath $ReportPath
}
Write-Host ('ENGINE-FIXTURE-RESULT ' + ($summaryOut | ConvertTo-Json -Depth 8 -Compress))
if ($ok) { exit 0 } else { exit 1 }
