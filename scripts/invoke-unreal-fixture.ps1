#requires -Version 7.0
<#
.SYNOPSIS
    Run UE5's FBX importer in an empty content-only project, not a user's project.
.DESCRIPTION
    Invoked by engine-fixture-report.ps1. An import needs both an engine log and
    fresh typed packages. NullRHI commandlets provide no game/frame evidence.
    -SelfTest exercises evidence parsing in memory; it never invokes Unreal.
    https://dev.epicgames.com/documentation/unreal-engine/API/Editor/UnrealEd/UImportAssetsCommandlet
    https://dev.epicgames.com/documentation/unreal-engine/API/Editor/UnrealEd/UFbxImportUI
    https://dev.epicgames.com/documentation/unreal-engine/asset-registry-in-unreal-engine
#>
[CmdletBinding()]
param([switch]$SelfTest)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/unreal-fixture-play.ps1"

# Read only the asset-registry row of an uncooked package, not its object
# payload. A package name, file extension or class-name substring alone is
# insufficient: the package may just reference an asset of that class.
function Read-UEString([IO.BinaryReader]$Reader) {
    $n = $Reader.ReadInt32()
    if ($n -eq 0) { return '' }
    if ($n -lt -65536 -or $n -gt 65536) { throw 'Invalid FString size' }
    $size = if ($n -lt 0) { -2 * $n } else { $n }
    if ($size -gt $Reader.BaseStream.Length - $Reader.BaseStream.Position) { throw 'Truncated FString' }
    $encoding = if ($n -lt 0) { [Text.Encoding]::Unicode } else { [Text.Encoding]::UTF8 }
    $s = $encoding.GetString($Reader.ReadBytes($size))
    if ($s.IndexOf([char]0) -ne $s.Length - 1) { throw 'Invalid FString terminator' }
    return $s.Substring(0, $s.Length - 1)
}

function Get-UERecord([byte[]]$Data, [string]$Name) {
    if ($Data.Length -lt 32 -or [BitConverter]::ToUInt32($Data, 0) -ne 0x9e2a83c1u) { return }
    $reader = [IO.BinaryReader]::new([IO.MemoryStream]::new($Data, $false))
    try {
        # UE5 has several FPackageFileSummary layouts. Locate the length-prefixed
        # object name and verify the adjacent class path and complete tag table.
        $header = [Text.Encoding]::ASCII.GetString($Data, 0, [Math]::Min(4MB, $Data.Length))
        $needle = $Name + [char]0
        $pos = 4
        for ($candidate = 0; $candidate -lt 512; $candidate++) {
            $p = $header.IndexOf($needle, $pos, [StringComparison]::Ordinal)
            if ($p -lt 0) { break }
            $pos = $p + $needle.Length
            if ([BitConverter]::ToInt32($Data, $p - 4) -ne $needle.Length) { continue }
            $reader.BaseStream.Position = $pos
            try {
                $type = Read-UEString $reader
                if ($type -cnotmatch '^(?:/Script/Engine\.)?(SkeletalMesh|Skeleton|AnimSequence|Material|MaterialInstanceConstant|World)$') { continue }
                $kind = $Matches[1]
                $count = $reader.ReadInt32()
                if ($count -lt 0 -or $count -gt 512) { continue }
                $tags = @{}
                for ($i = 0; $i -lt $count; $i++) {
                    $key = Read-UEString $reader
                    if (!$key -or $tags.ContainsKey($key)) { throw 'Invalid registry key' }
                    $tags[$key] = Read-UEString $reader
                }
                return [pscustomobject]@{ name = $Name; type = $kind; tags = $tags }
            } catch { continue }
        }
    } finally { $reader.Dispose() }
}

function Get-UEMetrics([object[]]$Records) {
    $meshes = @($Records | Where-Object type -eq SkeletalMesh)
    $skeletons = @($Records | Where-Object type -eq Skeleton)
    $animations = @($Records | Where-Object type -eq AnimSequence)
    if (!$meshes.Count -or !$skeletons.Count -or !$animations.Count) {
        throw 'UE import did not prove all three package types: SkeletalMesh, Skeleton, AnimSequence.'
    }
    $metrics = @{
        height_m = $null; bones = $null; materials = $null; root_motion = $null; events = $null
        skeletal_meshes = $meshes.Count; skeletons = $skeletons.Count; animations = $animations.Count
        material_packages = @($Records | Where-Object type -in @('Material','MaterialInstanceConstant')).Count
    }
    # Only surface tags actually emitted by this UE version. Never substitute
    # the source FBX's authored values, or one part's bounds for a whole rig.
    if ($meshes.Count -eq 1) {
        $t = $meshes[0].tags
        if ($t.ApproxSize -match '^\s*\d+\s*x\s*\d+\s*x\s*([1-9]\d{0,5})\s*$') {
            $metrics.height_m = [int]$Matches[1] / 100.0
        }
        foreach ($key in 'Materials','NumMaterials','MaterialCount') {
            if ($t[$key] -match '^[1-9]\d{0,5}$') { $metrics.materials = [int]$t[$key]; break }
        }
    }
    if ($skeletons.Count -eq 1) {
        foreach ($key in 'Bones','NumBones','BoneCount') {
            $v = $skeletons[0].tags[$key]
            if ($v -match '^[1-9]\d{0,5}$') { $metrics.bones = [int]$v; break }
        }
    }
    if ($animations.Count -eq 1) {
        $t = $animations[0].tags
        if ($t.bEnableRootMotion -match '^(true|false|0|1)$') {
            $metrics.root_motion = "AnimSequence.bEnableRootMotion=$($t.bEnableRootMotion) (import setting, not playback)"
        }
        if ($t.NumNotifies -match '^\d{1,6}$') { $metrics.events = "AnimSequence.NumNotifies=$($t.NumNotifies)" }
    }
    return $metrics
}

if ($SelfTest) {
    $buffer = [IO.MemoryStream]::new()
    $writer = [IO.BinaryWriter]::new($buffer)
    $writer.Write(0x9e2a83c1u)
    foreach ($s in 'Model','/Script/Engine.SkeletalMesh',1,'ApproxSize','70x40x180') {
        if ($s -is [int]) { $writer.Write($s); continue }
        $writer.Write([int]($s.Length + 1))
        $writer.Write([Text.Encoding]::ASCII.GetBytes($s + [char]0))
    }
    $data = $buffer.ToArray()
    $writer.Dispose()
    $mesh = Get-UERecord $data Model
    if ($mesh.type -ne 'SkeletalMesh' -or (Get-UERecord $data Other)) { throw 'UE object identity' }
    if (Get-UERecord $data[0..($data.Length-2)] Model) { throw 'Truncated UE tags' }
    $rejected = $false
    try { Get-UEMetrics @($mesh) } catch { $rejected = $true }
    if (!$rejected) { throw 'Static-only evidence' }
    $m = Get-UEMetrics @($mesh, [pscustomobject]@{type='Skeleton'; tags=@{Bones='25'}}, [pscustomobject]@{type='AnimSequence'; tags=@{}})
    if ($m.height_m -ne 1.8 -or $m.bones -ne 25 -or $null -ne $m.events) { throw 'UE tag measurements' }
    Test-UEPlayProof
    Write-Host 'UE import and frame evidence self-test passed (in memory; no engine invoked).'
    return
}

. "$PSScriptRoot/engine-fixture-adapter.ps1"
$work = $env:VBUILDER_FIXTURE_WORK
$asset = $env:VBUILDER_FIXTURE_ASSET
$build = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../build'))
if (!$env:VBUILDER_FIXTURE_NONCE -or $env:VBUILDER_FIXTURE_ENGINE -ne 'unreal' -or
    ![IO.Path]::IsPathFullyQualified($work) -or ![IO.Path]::IsPathFullyQualified($asset)) {
    throw 'Run via scripts/engine-fixture-report.ps1 -ReviewedFixture.'
}
foreach ($path in $work, $asset) {
    $rel = [IO.Path]::GetRelativePath($build, $path)
    if ([IO.Path]::IsPathRooted($rel) -or $rel -match '^\.\.?([\\/]|$)') { throw 'Expected staged paths under build/.' }
    $cur = $build
    foreach ($part in ($rel -split '[\\/]')) {
        $cur = Join-Path $cur $part
        if ((Get-Item -LiteralPath $cur -Force).Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
            throw 'Refusing linked fixture input.'
        }
    }
}
$exe = $env:VBUILDER_ENGINE_EXE
if (!$exe -or !(Test-Path -LiteralPath $exe -PathType Leaf)) {
    Write-EngineEvidence -Reason 'No Unreal Editor executable available for ImportAssets.'
    return
}
if ([IO.Path]::GetExtension($asset) -ne '.fbx' -or !(Test-Path -LiteralPath $asset -PathType Leaf)) {
    throw 'Unreal requires the staged skeletal FBX.'
}
$ue = Join-Path $work 'UE'
if (Test-Path -LiteralPath $ue) { throw 'Refusing to reuse an Unreal project.' }
$content = Join-Path $ue 'Content'
foreach ($dir in $content, "$ue/Config", "$ue/User", "$ue/DDC") {
    [void][IO.Directory]::CreateDirectory($dir)
}
$project = Join-Path $ue 'VBFixture.uproject'
$settings = Join-Path $ue 'Import.json'
$log = Join-Path $ue 'Import.log'
'{"FileVersion":3,"Category":"Tests","Description":"Isolated vbuilder FBX import"}' |
    Set-Content -LiteralPath $project -Encoding utf8
@'
[ConsoleVariables]
Interchange.FeatureFlags.Import.FBX=False

[VBFixtureDDC]
Root=(Type=KeyLength, Length=120, Inner=AsyncPut)
AsyncPut=(Type=AsyncPut, Inner=Local)
Local=(Type=FileSystem, ReadOnly=false, Clean=false, Path=%GAMEDIR%DDC)
'@ | Set-Content -LiteralPath "$ue/Config/DefaultEngine.ini" -Encoding utf8
@{ ImportGroups = @(@{
    GroupName = 'VBuilderSkeletal'; Filenames = @(($asset -replace '\\','/'))
    FactoryName = 'FbxFactory'; DestinationPath = '/Game/VBuilder'; bReplaceExisting = $false
    ImportSettings = @{
        bImportAsSkeletal = $true; MeshTypeToImport = 'FBXIT_SkeletalMesh'; bImportMesh = $true
        bImportMaterials = $true; bImportTextures = $false; bImportAnimations = $true
        bAutomatedImportShouldDetectType = $false; bCreatePhysicsAsset = $false
    }
}) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $settings -Encoding utf8
$psi = [Diagnostics.ProcessStartInfo]::new($exe)
$psi.UseShellExecute = $false
$psi.CreateNoWindow = $true
$psi.WindowStyle = 'Hidden'
$psi.WorkingDirectory = $ue
$psi.Environment['UE-LocalDataCachePath'] = Join-Path $ue 'DDC'
$psi.Environment['UE-SharedDataCachePath'] = 'None'
foreach ($arg in @($project, '-run=ImportAssets', "-importsettings=$settings", "-AbsLog=$log",
        "-UserDir=$ue/User", '-DDC=VBFixtureDDC', '-nosourcecontrol', '-NoP4', '-NoSplash',
        '-Unattended', '-NoSound', '-NullRHI', '-NoShaderCompile', '-NoCrashDialog')) {
    $psi.ArgumentList.Add($arg)
}
$process = [Diagnostics.Process]::Start($psi)
try {
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw "Unreal ImportAssets failed ($($process.ExitCode)); see UE/Import.log." }
} finally { $process.Dispose() }
$text = Get-Content -LiteralPath $log -Raw
if (!$text -or $text -match '(?im)\b(?:Fatal error|Error):' -or
    !$text.Contains([IO.Path]::GetFileName($asset), [StringComparison]::OrdinalIgnoreCase)) {
    throw 'UE/Import.log does not confirm clean processing of this FBX.'
}
$packages = @(Get-ChildItem -LiteralPath "$content/VBuilder" -Recurse -File -Filter '*.uasset')
if (!$packages.Count -or $packages.Count -gt 256) { throw 'Unexpected number of UE packages.' }
$records = @(foreach ($p in $packages) {
    if ($p.Length -gt 32MB) { throw 'Unexpected UE fixture package size.' }
    Get-UERecord ([IO.File]::ReadAllBytes($p.FullName)) $p.BaseName
})
$metrics = Get-UEMetrics $records
$result = @{ EngineLog = 'UE/Import.log'; Imported = $true; Metrics = $metrics }
if (!$env:VBUILDER_UNREAL_LEVEL) {
    Write-EngineEvidence @result -Reason 'UE saved skeletal mesh, skeleton and animation packages. Registry tags only; no approved game level.'
    return
}
try {
    $play = Invoke-UEPlayFrame $ue $exe $project $records $metrics
} catch {
    Write-EngineEvidence @result -Reason "UE import verified; game frame unverified: $($_.Exception.Message)"
    throw
}
Write-EngineEvidence @result -Runtime -Backend $play.backend -Frame $play.frame -Reason (
    'UE standalone game: pinned level, imported mesh and frozen walk at zero, orthographic camera, single hardware screenshot.')
