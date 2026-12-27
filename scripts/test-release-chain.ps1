#requires -Version 7.0
<#
.SYNOPSIS
  VB-046 pure-AOT release-chain verification.
.DESCRIPTION
  Verifies the built CLI + GUI binaries, copies them into a self-contained release folder
  (with a manifest), and exercises spec / verify / eval+render / export / GUI capture from an
  isolated working directory with a minimal environment (no WANG_EXE, no WANG_HOME, minimal PATH,
  no source-tree references). Optionally runs a CLI-only cross build when -Target and a verified
  Wang compiler are available (no network). Writes a JSON report and exits non-zero on any broken
  check in the executed host chain.
#>
[CmdletBinding()]
param(
    [string]$Binary = '',
    [string]$GuiBinary = '',
    [string]$ReportPath = '',
    [string]$WorkDir = '',
    [string]$Target = '',
    [string]$WangExe = '',
    [int]$TimeoutSec = 120,
    [int]$MinBinaryBytes = 1048576,
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }
$hostOs = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'other' }
$hostArch = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
$hostId = "$hostOs-$($hostArch.ToLowerInvariant())"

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
    param([string]$Text, [int]$Max = 1200)
    if ($null -eq $Text) { return '' }
    if ($Text.Length -le $Max) { return $Text }
    return $Text.Substring(0, $Max) + '...[truncated]'
}
function ConvertFrom-JsonText {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    try { return ($Text | ConvertFrom-Json -AsHashtable -Depth 60) } catch { }
    $lines = @($Text -split "\r?\n" | Where-Object { $_.Trim().Length -gt 0 })
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        $line = $lines[$i].Trim()
        if ($line.StartsWith('{')) { try { return ($line | ConvertFrom-Json -AsHashtable -Depth 60) } catch { } }
    }
    return $null
}
function Get-FileHeaderInfo {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return [pscustomobject]@{ exists = $false; bytes = 0; sha256 = ''; magic = ''; kind = 'missing'; head = (New-Object byte[] 0); head_len = 0 } }
    $fi = [IO.FileInfo]::new($Path)
    $buf = New-Object byte[] 64
    $n = 0
    $fs = [IO.File]::OpenRead($Path)
    try { $n = $fs.Read($buf, 0, $buf.Length) } finally { $fs.Dispose() }
    $kind = 'unknown'; $magic = ''
    if ($n -ge 12 -and [Text.Encoding]::ASCII.GetString($buf, 0, 4) -eq 'glTF') {
        $kind = 'glb'; $magic = 'glTF'; $ver = [BitConverter]::ToUInt32($buf, 4)
        $magic = "glTF:v$ver"
    } elseif ($n -ge 2 -and $buf[0] -eq 0x42 -and $buf[1] -eq 0x4D) {
        $kind = 'bmp'; $magic = 'BM'
    } elseif ($n -ge 8 -and $buf[0] -eq 0x89 -and $buf[1] -eq 0x50 -and $buf[2] -eq 0x4E -and $buf[3] -eq 0x47) {
        $kind = 'png'; $magic = 'PNG'
    }
    return [pscustomobject]@{ exists = $true; bytes = [int64]$fi.Length; sha256 = (Get-Sha256File $Path); magic = $magic; kind = $kind; head = $buf; head_len = $n }
}
function Get-BmpDimensions {
    param([byte[]]$Head, [int]$HeadLen)
    if ($HeadLen -lt 26) { return $null }
    return [pscustomobject]@{ width = [BitConverter]::ToInt32($Head, 18); height = [BitConverter]::ToInt32($Head, 22); bpp = $(if ($HeadLen -ge 30) { [BitConverter]::ToUInt16($Head, 28) } else { 0 }) }
}
function New-IsolatedEnvironmentMap {
    param([string]$IsolatedRoot)
    $map = [ordered]@{}
    $homeDir = Join-Path $IsolatedRoot 'home'
    $tmpDir = Join-Path $IsolatedRoot 'tmp'
    $profileDir = Join-Path $IsolatedRoot 'profile'
    if ($IsWindows) {
        $map['SystemRoot'] = $env:SystemRoot
        $map['windir'] = $(if ($env:windir) { $env:windir } else { $env:SystemRoot })
        $map['SystemDrive'] = $(if ($env:SystemDrive) { $env:SystemDrive } else { 'C:' })
        $map['ComSpec'] = $(if ($env:ComSpec) { $env:ComSpec } else { Join-Path $env:SystemRoot 'System32\cmd.exe' })
        $map['PATHEXT'] = $(if ($env:PATHEXT) { $env:PATHEXT } else { '.COM;.EXE;.BAT;.CMD' })
        $map['OS'] = 'Windows_NT'
        $map['PROCESSOR_ARCHITECTURE'] = $(if ($env:PROCESSOR_ARCHITECTURE) { $env:PROCESSOR_ARCHITECTURE } else { 'AMD64' })
        $map['PATH'] = "$(Join-Path $env:SystemRoot 'System32');$env:SystemRoot"
        $map['TEMP'] = $tmpDir
        $map['TMP'] = $tmpDir
        $map['USERPROFILE'] = $homeDir
        $map['HOME'] = $homeDir
        $map['APPDATA'] = Join-Path $homeDir 'AppData\Roaming'
        $map['LOCALAPPDATA'] = Join-Path $homeDir 'AppData\Local'
    } else {
        $map['PATH'] = '/usr/bin:/bin:/usr/sbin:/sbin'
        $map['HOME'] = $homeDir
        $map['USER'] = if ($env:USER) { $env:USER } else { 'vbuilder' }
        $map['LOGNAME'] = if ($env:LOGNAME) { $env:LOGNAME } else { 'vbuilder' }
        $map['TMPDIR'] = $tmpDir + '/'
        $map['LANG'] = 'C'
    }
    $map['VBUILDER_HOME'] = $profileDir
    return $map
}
function Invoke-ProcessCapture {
    param(
        [string]$Exe,
        [string[]]$Arguments,
        [string]$WorkingDirectory,
        [int]$TimeoutSec = 120,
        [hashtable]$EnvMap = $null,
        [switch]$ClearEnvironment
    )
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Exe
    foreach ($a in $Arguments) { $psi.ArgumentList.Add([string]$a) }
    $psi.WorkingDirectory = $WorkingDirectory
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = $true
    if ($ClearEnvironment) { $psi.Environment.Clear() }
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

if ($SelfTest) {
    $checks = [ordered]@{}
    $tmpRoot = Join-Path $repoRoot ('build/release-chain/selftest-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $tmpRoot | Out-Null
    try {
        $glb = Join-Path $tmpRoot 'fake.glb'
        [IO.File]::WriteAllBytes($glb, [byte[]]@(0x67, 0x6C, 0x54, 0x46, 0x02, 0x00, 0x00, 0x00, 0x0C, 0x00, 0x00, 0x00))
        $ginfo = Get-FileHeaderInfo $glb
        $checks['glb_signature'] = ($ginfo.kind -eq 'glb' -and $ginfo.magic -eq 'glTF:v2')
        $bmp = Join-Path $tmpRoot 'fake.bmp'
        $bytes = New-Object byte[] 54
        $bytes[0] = 0x42; $bytes[1] = 0x4D
        [BitConverter]::GetBytes([int]640).CopyTo($bytes, 18)
        [BitConverter]::GetBytes([int]480).CopyTo($bytes, 22)
        [IO.File]::WriteAllBytes($bmp, $bytes)
        $binfo = Get-FileHeaderInfo $bmp
        $dims = Get-BmpDimensions $binfo.head $binfo.head_len
        $checks['bmp_signature_and_dims'] = ($binfo.kind -eq 'bmp' -and $dims.width -eq 640 -and $dims.height -eq 480)
        $envMap = New-IsolatedEnvironmentMap $tmpRoot
        $checks['isolated_env_has_no_wang'] = (-not $envMap.Contains('WANG_EXE')) -and (-not $envMap.Contains('WANG_HOME')) -and ($envMap['VBUILDER_HOME'].StartsWith($tmpRoot, [StringComparison]::OrdinalIgnoreCase))
        $checks['isolated_path_minimal'] = ($envMap['PATH'] -notmatch 'wang') -and ($envMap['PATH'] -notmatch [regex]::Escape($repoRoot))
        $checks['normalized_path'] = ((Get-NormalizedPath (Join-Path $repoRoot 'build/bin/vbuilder-cli.exe') $repoRoot) -eq 'build/bin/vbuilder-cli.exe')
    } finally {
        Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    $ok = -not ($checks.Values -contains $false)
    $out = [ordered]@{ schema = 'vbuilder.release-chain.selftest/1'; ok = $ok; checks = $checks; passed = @($checks.Values | Where-Object { $_ }).Count; failed = @($checks.Values | Where-Object { -not $_ }).Count }
    Write-Host ('RELEASE-CHAIN-SELFTEST ' + ($out | ConvertTo-Json -Depth 8 -Compress))
    if ($ok) { exit 0 } else { exit 1 }
}

if ([string]::IsNullOrWhiteSpace($Binary)) { $Binary = Join-Path $repoRoot ('build/bin/vbuilder-cli' + $exeExt) }
if ([string]::IsNullOrWhiteSpace($GuiBinary)) { $GuiBinary = Join-Path $repoRoot ('build/bin/vbuilder' + $exeExt) }
foreach ($pair in @(@('CLI', $Binary), @('GUI', $GuiBinary))) {
    if (-not (Test-Path -LiteralPath $pair[1] -PathType Leaf)) {
        Write-Error "$($pair[0]) binary not found: $($pair[1]) (build it first: pwsh -NoProfile -File scripts/build.ps1)"
        exit 1
    }
}
$binaryFull = (Resolve-Path -LiteralPath $Binary).Path
$guiFull = (Resolve-Path -LiteralPath $GuiBinary).Path

$runId = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6)
if ([string]::IsNullOrWhiteSpace($WorkDir)) {
    $workFull = Join-Path $repoRoot "build/release-chain/work-$runId"
} else {
    $workFull = Resolve-RepoPath $WorkDir
    if (Test-Path -LiteralPath $workFull) {
        $existing = @(Get-ChildItem -LiteralPath $workFull -Force -ErrorAction SilentlyContinue)
        if ($existing.Count -gt 0) { Write-Error "WorkDir must be empty or new: $workFull"; exit 1 }
    }
}
if ([string]::IsNullOrWhiteSpace($ReportPath)) { $ReportPath = Join-Path $repoRoot 'build/release-chain/release-chain.json' }
else { $ReportPath = Resolve-RepoPath $ReportPath }
New-Item -ItemType Directory -Force -Path $workFull | Out-Null
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ReportPath) | Out-Null

$releaseDir = Join-Path $workFull 'release'
$isolatedRoot = Join-Path $workFull 'isolated'
$isolatedWork = Join-Path $isolatedRoot 'work'
$isolatedOut = Join-Path $isolatedWork 'out'
foreach ($dir in @($releaseDir, (Join-Path $isolatedRoot 'home'), (Join-Path $isolatedRoot 'tmp'), (Join-Path $isolatedRoot 'profile'), $isolatedOut)) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
}
$profileAtStart = @(Get-ChildItem -LiteralPath (Join-Path $isolatedRoot 'profile') -Force -ErrorAction SilentlyContinue).Count

$checks = [System.Collections.Generic.List[object]]::new()
$commands = [System.Collections.Generic.List[object]]::new()
function Add-Check {
    param([string]$Name, [bool]$Ok, [string]$Detail = '')
    $script:checks.Add([ordered]@{ name = $Name; ok = [bool]$Ok; detail = $Detail })
    Write-Host ("  [{0}] {1}{2}" -f $(if ($Ok) { 'PASS' } else { 'FAIL' }), $Name, $(if ($Detail) { " - $Detail" } else { '' }))
}
function Get-DisplayText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    $t = $Text
    foreach ($pair in @(@($workFull, '<work>'), @(($workFull -replace '\\', '/'), '<work>'), @($repoRoot, '<repo>'), @(($repoRoot -replace '\\', '/'), '<repo>'))) {
        if ($pair[0]) { $t = $t.Replace([string]$pair[0], [string]$pair[1]) }
    }
    return $t
}

$relCli = Join-Path $releaseDir ('vbuilder-cli' + $exeExt)
$relGui = Join-Path $releaseDir ('vbuilder' + $exeExt)
Copy-Item -LiteralPath $binaryFull -Destination $relCli -Force
Copy-Item -LiteralPath $guiFull -Destination $relGui -Force
if (-not $IsWindows) {
    & chmod +x $relCli $relGui
    if ($LASTEXITCODE -ne 0) { Add-Check 'release_executable_bits' $false 'chmod +x failed' }
}
$cliInfo = Get-FileHeaderInfo $relCli
$guiInfo = Get-FileHeaderInfo $relGui
Add-Check 'release_cli_exists' ($cliInfo.exists -and $cliInfo.bytes -gt 0) "$($cliInfo.bytes) bytes"
Add-Check 'release_gui_exists' ($guiInfo.exists -and $guiInfo.bytes -gt 0) "$($guiInfo.bytes) bytes"
Add-Check 'release_cli_min_size' ($cliInfo.bytes -ge $MinBinaryBytes) "$($cliInfo.bytes) >= $MinBinaryBytes"
Add-Check 'release_gui_min_size' ($guiInfo.bytes -ge $MinBinaryBytes) "$($guiInfo.bytes) >= $MinBinaryBytes"
Add-Check 'release_binaries_distinct' ($cliInfo.sha256 -ne $guiInfo.sha256) 'CLI and GUI hashes differ'

$envMap = New-IsolatedEnvironmentMap $isolatedRoot
foreach ($sub in @((Join-Path $isolatedRoot 'home'), (Join-Path $isolatedRoot 'tmp'), (Join-Path $isolatedRoot 'profile'))) {
    New-Item -ItemType Directory -Force -Path $sub | Out-Null
}
$smokeScript = Join-Path $isolatedWork 'smoke.vbuilder'
@'
part "body" = box(40, 40, 40) |> material("steel")
check watertight
check min_volume=1000
'@ | Set-Content -Encoding utf8 -LiteralPath $smokeScript
$pathEntries = @($envMap['PATH'] -split [IO.Path]::PathSeparator)
$compilerInPath = @($pathEntries | Where-Object { $_ -match '(?i)wang|target[\\/]release|vbuilder' -or $_.StartsWith($repoRoot, [StringComparison]::OrdinalIgnoreCase) })
Add-Check 'isolated_env_no_compiler_vars' ((-not $envMap.Contains('WANG_EXE')) -and (-not $envMap.Contains('WANG_HOME'))) 'WANG_EXE/WANG_HOME absent from child environment'
Add-Check 'isolated_path_minimal' ($compilerInPath.Count -eq 0) ("PATH=$($envMap['PATH'])")
Add-Check 'isolated_is_under_build' ((Get-NormalizedPath $isolatedRoot).StartsWith('build/')) (Get-NormalizedPath $isolatedRoot)

function Invoke-Isolated {
    param([string]$Exe, [string[]]$Arguments, [string]$Name, [string]$WorkingDirectory = $isolatedWork)
    $r = Invoke-ProcessCapture -Exe $Exe -Arguments $Arguments -WorkingDirectory $WorkingDirectory -TimeoutSec $TimeoutSec -EnvMap $envMap -ClearEnvironment
    $displayArgs = @($Arguments | ForEach-Object { Get-DisplayText ([string]$_) })
    $rec = [ordered]@{
        name = $Name
        command = ((Get-DisplayText ([IO.Path]::GetFileName($Exe))) + ' ' + ($displayArgs -join ' ')).Trim()
        exit = [int]$r.exit
        timed_out = [bool]$r.timed_out
        ms = [int64]$r.ms
        stdout = Limit-Text (Get-DisplayText $r.stdout)
        stderr = Limit-Text (Get-DisplayText $r.stderr)
    }
    $script:commands.Add($rec)
    return [pscustomobject]@{ result = $r; json = (ConvertFrom-JsonText $r.stdout) }
}

$specRun = Invoke-Isolated $relCli @('spec', '--json') 'spec'
$specOk = ($specRun.result.exit -eq 0) -and ($null -ne $specRun.json) -and ($specRun.json['schema'] -eq 'vbuilder.spec/1') -and ([bool]$specRun.json['ok'])
Add-Check 'spec_bare' $specOk $(if ($specRun.json) { "version=$($specRun.json['version']) language=$($specRun.json['language'])" } else { 'no JSON' })
$specCliRun = Invoke-Isolated $relCli @('spec', 'cli', '--json') 'spec-cli'
$cmdNames = if ($specCliRun.json -and $specCliRun.json['cli']) { @($specCliRun.json['cli']['commands'] | ForEach-Object { [string]$_['name'] }) } else { @() }
$specCliOk = ($specCliRun.result.exit -eq 0) -and ($null -ne $specCliRun.json) -and ($specCliRun.json['schema'] -eq 'vbuilder.spec/1') -and ($cmdNames.Count -ge 35)
Add-Check 'spec_cli' $specCliOk "commands=$($cmdNames.Count)"

$verifyRun = Invoke-Isolated $relCli @('verify', 'smoke.vbuilder', '--json') 'verify'
$verifyOk = ($verifyRun.result.exit -eq 0) -and ($null -ne $verifyRun.json) -and ([bool]$verifyRun.json['ok']) -and ($verifyRun.json['mesh_hash'])
Add-Check 'verify_smoke' $verifyOk $(if ($verifyRun.json) { "mesh_hash=$($verifyRun.json['mesh_hash'])" } else { 'no JSON' })

$evalPng = Join-Path $isolatedOut 'eval.png'
$evalRun = Invoke-Isolated $relCli @('eval', 'smoke.vbuilder', '--render', $evalPng, '--size', '200x150', '--json') 'eval-render'
$pngInfo = Get-FileHeaderInfo $evalPng
$evalOk = ($evalRun.result.exit -eq 0) -and ($null -ne $evalRun.json) -and ([bool]$evalRun.json['ok']) -and $pngInfo.exists -and ($pngInfo.kind -eq 'png') -and ($pngInfo.bytes -gt 100)
Add-Check 'eval_render_png' $evalOk $(if ($pngInfo.exists) { "$($pngInfo.bytes) bytes $($pngInfo.kind)" } else { 'missing PNG' })

$exportGlb = Join-Path $isolatedOut 'smoke.glb'
$exportRun = Invoke-Isolated $relCli @('export', 'smoke.vbuilder', '--out', $exportGlb, '--json') 'export'
$glbInfo = Get-FileHeaderInfo $exportGlb
$manifestPath = "$exportGlb.asset.json"
$manifestJson = if (Test-Path -LiteralPath $manifestPath -PathType Leaf) { ConvertFrom-JsonText (Get-Content -Raw -LiteralPath $manifestPath) } else { $null }
$exportOk = ($exportRun.result.exit -eq 0) -and ($null -ne $exportRun.json) -and ([bool]$exportRun.json['ok']) -and $glbInfo.exists -and ($glbInfo.kind -eq 'glb') -and ($glbInfo.bytes -gt 100) -and ($null -ne $manifestJson) -and ([int]$manifestJson['triangles'] -eq 12)
Add-Check 'export_glb_and_manifest' $exportOk $(if ($glbInfo.exists) { "$($glbInfo.bytes) bytes $($glbInfo.magic) triangles=$($manifestJson['triangles'])" } else { 'missing GLB' })

$guiCapture = Join-Path $isolatedOut 'gui.bmp'
$guiArgs = @($smokeScript, '--capture', $guiCapture, '--json')
$guiRun = Invoke-Isolated $relGui $guiArgs 'gui-capture'
$bmpInfo = Get-FileHeaderInfo $guiCapture
$dims = if ($bmpInfo.kind -eq 'bmp') { Get-BmpDimensions $bmpInfo.head $bmpInfo.head_len } else { $null }
$guiJsonOk = ($null -ne $guiRun.json) -and ([bool]$guiRun.json['ok'])
$guiOk = ($guiRun.result.exit -eq 0) -and (-not $guiRun.result.timed_out) -and $guiJsonOk -and $bmpInfo.exists -and ($bmpInfo.kind -eq 'bmp') -and ($bmpInfo.bytes -gt 1000) -and ($dims -and $dims.width -gt 0 -and $dims.height -gt 0)
Add-Check 'gui_capture_bmp' $guiOk $(if ($bmpInfo.exists) { "$($bmpInfo.bytes) bytes $($dims.width)x$($dims.height)" } else { 'missing BMP' })
Add-Check 'gui_capture_json_backend' ($guiRun.json -and $guiRun.json['schema'] -eq 'vbuilder.gui.capture/1' -and $guiRun.json['backend']) $(if ($guiRun.json) { "backend=$($guiRun.json['backend'])" } else { 'no JSON' })
Add-Check 'profile_started_empty' ($profileAtStart -eq 0) "entries=$profileAtStart"

$manifest = [ordered]@{
    schema = 'vbuilder.release-package/1'
    package = 'vbuilder release drop'
    created_at = (Get-Date).ToUniversalTime().ToString('o')
    host = $hostId
    cli = [ordered]@{ file = [IO.Path]::GetFileName($relCli); bytes = $cliInfo.bytes; sha256 = $cliInfo.sha256 }
    gui = [ordered]@{ file = [IO.Path]::GetFileName($relGui); bytes = $guiInfo.bytes; sha256 = $guiInfo.sha256 }
    runtime = [ordered]@{ wang_compiler_required = $false; source_tree_required = $false; gate = 'spec/verify/eval/export/gui capture in isolated env' }
}
$releaseManifestPath = Join-Path $releaseDir 'release-manifest.json'
$manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $releaseManifestPath -Encoding utf8
Add-Check 'release_manifest_written' (Test-Path -LiteralPath $releaseManifestPath -PathType Leaf) (Get-NormalizedPath $releaseManifestPath)

$crossInfo = [ordered]@{ requested = $false; target = ''; status = 'not_requested'; compiler = ''; reason = ''; artifact = ''; bytes = 0; sha256 = ''; notes = @() }
if (-not [string]::IsNullOrWhiteSpace($Target)) {
    $crossInfo.requested = $true
    $crossInfo.target = $Target
    $allowedTargets = @('windows', 'windows-x64', 'win32', 'x86_64-pc-windows-msvc', 'x86_64-pc-windows-gnu', 'macos', 'macos-arm64', 'aarch64-apple-darwin')
    if ($allowedTargets -notcontains $Target) {
        $crossInfo.status = 'failed'; $crossInfo.reason = "unsupported target '$Target'"
        Add-Check 'cross_build_target_valid' $false $crossInfo.reason
    } else {
        $compiler = ''
        if (-not [string]::IsNullOrWhiteSpace($WangExe)) {
            if (Test-Path -LiteralPath $WangExe -PathType Leaf) { $compiler = (Resolve-Path -LiteralPath $WangExe).Path }
            else {
                $crossInfo.status = 'failed'; $crossInfo.reason = "explicit -WangExe not found: $WangExe"
                Add-Check 'cross_build_compiler' $false $crossInfo.reason
            }
        } else {
            $candidates = @()
            if ($env:WANG_EXE) { $candidates += $env:WANG_EXE }
            $candidates += (Join-Path $repoRoot ('build/wang-toolchain/release/wang' + $exeExt))
            $candidates += (Join-Path $repoRoot ('../wang/target/release/wang' + $exeExt))
            foreach ($cand in $candidates) {
                if (Test-Path -LiteralPath $cand -PathType Leaf) { $compiler = (Resolve-Path -LiteralPath $cand).Path; break }
            }
        }
        if ($compiler) {
            $crossInfo.compiler = Get-NormalizedPath $compiler
            $pwshExe = Join-Path $PSHOME $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })
            $buildArgs = @('-NoProfile', '-File', (Join-Path $repoRoot 'scripts/build.ps1'), '-CliOnly', '-SkipTests', '-Target', $Target, '-WangExe', $compiler)
            $buildRun = Invoke-ProcessCapture -Exe $pwshExe -Arguments $buildArgs -WorkingDirectory $repoRoot -TimeoutSec 300
            $targetIsWin = $Target -match '^(windows|win32|x86_64-pc-windows-(msvc|gnu))$'
            $targetExt = if ($targetIsWin) { '.exe' } else { '' }
            $targetOut = Join-Path $repoRoot ("build/$Target/bin/vbuilder-cli$targetExt")
            $crossInfo['build_output_tail'] = Limit-Text (Get-DisplayText ($buildRun.stdout + [Environment]::NewLine + $buildRun.stderr))
            if ($buildRun.exit -eq 0 -and (Test-Path -LiteralPath $targetOut -PathType Leaf)) {
                $outInfo = Get-FileHeaderInfo $targetOut
                $crossInfo.status = 'built'
                $crossInfo.artifact = Get-NormalizedPath $targetOut
                $crossInfo.bytes = $outInfo.bytes
                $crossInfo.sha256 = $outInfo.sha256
                $crossInfo['execution'] = if ($targetExt -eq $exeExt) { 'built-on-host-not-re-executed-here' } else { 'unverified_cross_target' }
                $crossInfo.notes = @('CLI-only cross build used no package fetch/network; produced binary was not executed on the target OS.')
                Add-Check 'cross_build_cli_only' ($outInfo.bytes -ge $MinBinaryBytes) "target=$Target artifact=$($crossInfo.artifact) bytes=$($outInfo.bytes)"
            } else {
                $crossInfo.status = 'failed'
                $crossInfo.reason = "build.ps1 exit=$($buildRun.exit), artifact exists=$(Test-Path -LiteralPath $targetOut -PathType Leaf)"
                Add-Check 'cross_build_cli_only' $false $crossInfo.reason
            }
        } elseif ($crossInfo.status -ne 'failed') {
            $crossInfo.status = 'untested'
            $crossInfo.reason = 'no Wang compiler found (checked -WangExe, WANG_EXE, build/wang-toolchain and ../wang); cross build skipped without failing host chain'
            Add-Check 'cross_build_compiler' $true 'untested: compiler unavailable (no network used)'
        }
    }
}

$passedCount = @($checks | Where-Object { $_.ok }).Count
$failedCount = $checks.Count - $passedCount
$overallOk = ($failedCount -eq 0)
$releaseTotal = 0L
foreach ($f in @(Get-ChildItem -LiteralPath $releaseDir -File -ErrorAction SilentlyContinue)) { $releaseTotal += $f.Length }
$report = [ordered]@{
    schema = 'vbuilder.release-chain/1'
    generated_at = (Get-Date).ToUniversalTime().ToString('o')
    ok = [bool]$overallOk
    environment = [ordered]@{
        id = $hostId
        os = $hostOs
        arch = $hostArch
        os_description = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        powershell = $PSVersionTable.PSVersion.ToString()
        supported_target = ($hostId -in @('windows-x64', 'macos-arm64'))
    }
    source_binaries = [ordered]@{
        cli = [ordered]@{ path = Get-NormalizedPath $binaryFull; bytes = (Get-Item -LiteralPath $binaryFull).Length; sha256 = (Get-Sha256File $binaryFull) }
        gui = [ordered]@{ path = Get-NormalizedPath $guiFull; bytes = (Get-Item -LiteralPath $guiFull).Length; sha256 = (Get-Sha256File $guiFull) }
    }
    package = [ordered]@{
        release_dir = Get-NormalizedPath $releaseDir
        manifest = Get-NormalizedPath $releaseManifestPath
        cli = [ordered]@{ file = [IO.Path]::GetFileName($relCli); bytes = $cliInfo.bytes; sha256 = $cliInfo.sha256 }
        gui = [ordered]@{ file = [IO.Path]::GetFileName($relGui); bytes = $guiInfo.bytes; sha256 = $guiInfo.sha256 }
        total_bytes = $releaseTotal
        min_binary_bytes = $MinBinaryBytes
        self_contained = [bool]$overallOk
    }
    isolated_execution = [ordered]@{
        root = Get-NormalizedPath $isolatedRoot
        working_directory = Get-NormalizedPath $isolatedWork
        profile = Get-NormalizedPath (Join-Path $isolatedRoot 'profile')
        profile_entries_at_start = $profileAtStart
        environment = [ordered]@{
            PATH = $envMap['PATH']
            VBUILDER_HOME = Get-DisplayText $envMap['VBUILDER_HOME']
            WANG_EXE_present = $envMap.Contains('WANG_EXE')
            WANG_HOME_present = $envMap.Contains('WANG_HOME')
            source_tree_on_path = ($compilerInPath.Count -gt 0)
            environment_cleared = $true
        }
        artifacts = [ordered]@{
            eval_png = [ordered]@{ path = Get-NormalizedPath $evalPng; bytes = $pngInfo.bytes; sha256 = $pngInfo.sha256; kind = $pngInfo.kind }
            export_glb = [ordered]@{ path = Get-NormalizedPath $exportGlb; bytes = $glbInfo.bytes; sha256 = $glbInfo.sha256; magic = $glbInfo.magic; triangles = $(if ($manifestJson) { $manifestJson['triangles'] } else { $null }) }
            gui_bmp = [ordered]@{ path = Get-NormalizedPath $guiCapture; bytes = $bmpInfo.bytes; sha256 = $bmpInfo.sha256; kind = $bmpInfo.kind; width = $(if ($dims) { $dims.width } else { 0 }); height = $(if ($dims) { $dims.height } else { 0 }); backend = $(if ($guiRun.json) { $guiRun.json['backend'] } else { '' }) }
        }
    }
    checks = @($checks)
    commands = @($commands)
    cross_build = $crossInfo
    summary = [ordered]@{ checks_total = $checks.Count; checks_passed = $passedCount; checks_failed = $failedCount }
    limits = @(
        'Host-chain execution verifies the host platform only; cross-built binaries are not executed on the target OS.',
        'GUI capture is a smoke/first-frame aid (D3D12 on Windows / Metal on macOS), not a real-engine runtime or GPU conformance test.',
        'No network access is used; cross-build requires a locally installed Wang release compiler and is reported untested when absent.',
        'Unity/Unreal/BlackEngine runtime import remains untested here.'
    )
}
$report | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $ReportPath -Encoding utf8
$summaryOut = [ordered]@{
    schema = 'vbuilder.release-chain.summary/1'
    ok = [bool]$overallOk
    checks_total = $checks.Count
    checks_passed = $passedCount
    checks_failed = $failedCount
    package = Get-NormalizedPath $releaseDir
    report = Get-NormalizedPath $ReportPath
    cross_build_status = $crossInfo.status
}
Write-Host ('RELEASE-CHAIN-RESULT ' + ($summaryOut | ConvertTo-Json -Depth 8 -Compress))
if ($overallOk) { exit 0 } else { exit 1 }
