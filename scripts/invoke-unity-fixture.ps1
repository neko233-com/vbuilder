#requires -Version 7.0
# Unity's own ModelImporter, serialized asset dump and (opt-in) Play Mode.
# Never open an existing project or count the input FBX as an import result.
[CmdletBinding()]
param([switch]$SelfTest)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/engine-fixture-adapter.ps1"

function Start-UnityProcess {
    param([string]$Exe, [string[]]$Arguments)
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Exe
    $psi.WorkingDirectory = $work
    $psi.CreateNoWindow = $true
    $psi.UseShellExecute = $false
    $psi.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.Environment['UPM_CACHE_ROOT'] = Join-Path $work 'upm'
    foreach ($arg in $Arguments) { $psi.ArgumentList.Add($arg) }
    $process = [Diagnostics.Process]::Start($psi)
    # Do not propagate licensing / package manager console lines to CI.
    # Editor logs are separate, local files under this fixture directory.
    $process.BeginOutputReadLine()
    $process.BeginErrorReadLine()
    return $process
}

function Stop-UnityProcess([Diagnostics.Process]$Process) {
    # Only the process created by this adapter; never terminate a user's editor.
    if (!$Process.HasExited -and !$Process.WaitForExit(5000)) {
        $Process.Kill($true)
        $null = $Process.WaitForExit(5000)
    }
    $Process.Dispose()
}

function Read-UnityImportId([string]$Log, [string]$Guid) {
    # Unity 7 records a DataStore import result, not an on-disk SerializedFile.
    $guidPattern = [regex]::Escape($Guid)
    if ($Log -match "Importing 'GUID: $guidPattern - Path: Assets/Fixture\.fbx' with importer \(FBXImporter\)" -and
        $Log -match "Imported 'GUID: $guidPattern' -> \(Import Result ID: '([a-f0-9]{32})'\)") { return $Matches[1] }
    # ModelImporter may print FBX warnings between the start and the artifact.
    # Never associate the following asset's result with this model.
    $pattern = '(?is)Start importing Assets/Fixture\.fbx\s+using Guid\(' +
        [regex]::Escape($Guid) + '\)(?:(?!Start importing ).){0,65536}?artifact id:\s*([a-f0-9]{32})\b'
    $hits = [regex]::Matches($Log,$pattern)
    if (!$hits.Count) { throw 'Unity did not produce a matching FBX import artifact.' }
    return $hits[-1].Groups[1].Value.ToLowerInvariant()
}

function Use-UnityUrp([string]$Exe,[string]$Project,[hashtable]$Dependencies) {
    # Unity 7 removed Built-In rendering. Stage only the matching Editor's
    # official blank URP render settings, not scenes, templates or scripts.
    $packagePath = if ($IsWindows) { 'Data/Resources/PackageManager' } else { '../Resources/PackageManager' }
    $packages = Join-Path (Split-Path -Parent $Exe) $packagePath
    $template = Join-Path $packages 'ProjectTemplates/com.unity.template.urp-blank.tgz'
    $package = Join-Path $packages 'BuiltInPackages/com.unity.render-pipelines.universal/package.json'
    $urp = Get-Content -LiteralPath $package -Raw | ConvertFrom-Json
    if (!$urp.version -or $urp.name -ne 'com.unity.render-pipelines.universal') { throw 'Missing Unity URP package.' }
    $Dependencies[$urp.name] = $urp.version
    $files = @('ProjectSettings/GraphicsSettings.asset','ProjectSettings/QualitySettings.asset','Assets/Settings.meta')
    foreach ($name in 'PC_RPAsset','PC_Renderer','Mobile_RPAsset','Mobile_Renderer','DefaultVolumeProfile','UniversalRenderPipelineGlobalSettings') {
        $files += @("Assets/Settings/$name.asset","Assets/Settings/$name.asset.meta")
    }
    $allowed = @($files | ForEach-Object { "package/ProjectData~/$_" })
    & tar -xf $template -C $Project --strip-components=2 @allowed
    if ($LASTEXITCODE -ne 0) { throw 'Cannot load Unity blank URP settings.' }
    foreach ($f in $files) {
        if (!(Test-Path -LiteralPath (Join-Path $Project $f) -PathType Leaf)) { throw "Missing URP setting: $f" }
    }
}

function Read-UnityNumber([string]$GlobalId, [string]$Member) {
    $condition = @{target=@{globalId=$GlobalId}; member=$Member; op='greaterThan'; value=-1000} | ConvertTo-Json -Compress
    $observed = Invoke-Pipeline job wait @('--condition',$condition,'--timeout','1')
    if (!$observed.met -or $null -eq $observed.value -or ![double]::IsFinite($observed.value)) {
        throw "Unity did not report $Member."
    }
    return [double]$observed.value
}

function Read-UnityPipelineModel([string]$Guid,[string]$Fbx,[string[]]$RigNames) {
    $tree = Invoke-Pipeline scene get_hierarchy @('--root','{"path":"Assets/Fixture.fbx"}')
    if ($tree.assetPath -cne 'Assets/Fixture.fbx' -or $tree.roots.Count -ne 1 -or
        $tree.roots[0].components -notcontains 'Animator') { throw 'Unity did not create the skinned animation hierarchy.' }
    $children = $tree.roots[0].children
    $joints = @($children | Where-Object name -eq 'hips')
    if ($joints.Count -ne 1) { throw 'Unity hips root unavailable.' }
    for ($i=0; $i -lt $joints.Count; $i++) {
        if ($joints.Count -gt $RigNames.Count) { throw 'Unexpected imported skeleton.' }
        $joints += $joints[$i].children
    }
    if ($joints.Count -ne $RigNames.Count -or (Compare-Object $joints.name $RigNames -CaseSensitive)) {
        throw 'The imported Unity skeleton differs from the baked rig.'
    }
    $renderers = @($children | Where-Object { $_.components -contains 'SkinnedMeshRenderer' })
    if (!$renderers.Count -or $renderers.Count -ne [regex]::Matches($Fbx,'(?m)^\s*Geometry:').Count) {
        throw 'Unity did not retain all skinned geometry.'
    }
    $materials = @{}
    $meshes = @{}
    foreach ($node in $renderers) {
        $target = @{instanceId=$node.instanceId} | ConvertTo-Json -Compress
        $sm = (Invoke-Pipeline component get_properties @('--target',$target,'--type','SkinnedMeshRenderer')).properties
        if ($sm.m_Mesh.guid -ne $Guid -or $sm.m_Mesh.type -ne 'Mesh' -or $sm.m_RootBone.type -ne 'Transform' -or
            $sm.m_RootBone.guid -ne $Guid -or !$sm.m_Materials.Count) { throw "Invalid imported renderer: $($node.name)" }
        $meshes[$sm.m_Mesh.globalId] = $node.name
        foreach ($mat in $sm.m_Materials) {
            if ($mat.type -ne 'Material' -or $mat.guid -ne $Guid) { throw 'Unity substituted an external material.' }
            $materials[$mat.globalId] = $true
        }
    }
    if ($meshes.Count -ne $renderers.Count) { throw 'Unity collapsed fixture meshes.' }

    $controller = Invoke-Pipeline animation.animator get_controller @('--controller','{"path":"Assets/WalkFrameZero.controller"}')
    if ($controller.layers[0].states[0].motion -cne 'walk') { throw 'Unity did not resolve the imported walk motion.' }
    $id = @{globalId="GlobalObjectId_V1-1-$Guid-7400000-0"} | ConvertTo-Json -Compress
    $clip = Invoke-Pipeline animation.clip get @('--clip',$id,'--include-keys','true')
    if ($clip.assetPath -cne 'Assets/Fixture.fbx' -or [Math]::Abs($clip.length-1.1) -gt 0.001 -or $clip.frameRate -ne 30) {
        throw 'Unexpected Unity clip timing or source.'
    }
    $angles = @{}
    foreach ($side in 'left','right') {
        $path = "hips/${side}_upper_leg"
        $q = @{}
        foreach ($binding in $clip.bindings) {
            if ($binding.path -eq $path -and $binding.property -match '^m_LocalRotation\.([xw])$' -and
                $binding.keyCount -ge 2 -and $binding.keys[0].time -eq 0) {
                $q[$Matches[1]] = $binding.keys[0].value
            }
        }
        if ($q.Count -ne 2) { throw "Missing Unity rotation keys on $path" }
        $angles[$side] = [Math]::Atan2($q.x,$q.w)*360/[Math]::PI
    }
    if ([Math]::Abs($angles.left+22) -gt 0.5 -or [Math]::Abs($angles.right-20) -gt 0.5) { throw 'Unexpected Unity walk pose at 0 s.' }
    $rootCurve = @($clip.bindings | Where-Object { $_.path -ceq 'hips' -and $_.property -ceq 'm_LocalPosition.y' })
    if ($rootCurve.Count -ne 1 -or $rootCurve[0].keys.Count -lt 3) { throw 'Missing Unity hips translation keys.' }
    $keys = $rootCurve[0].keys.value | Measure-Object -Minimum -Maximum
    $hips = (Invoke-Pipeline component get_properties @('--target','{"path":"Assets/Fixture.fbx:Fixture/hips"}','--type','Transform')).properties
    $measuredY = $hips.m_LocalPosition[1]
    if ([Math]::Abs($measuredY-0.9) -gt 0.001 -or [Math]::Abs($rootCurve[0].keys[0].value-$measuredY) -gt 0.001) {
        throw 'Unexpected Unity bind or motion scale.'
    }
    $lo = [double]::PositiveInfinity
    $hi = [double]::NegativeInfinity
    $events = Read-UnityNumber "GlobalObjectId_V1-1-$Guid-7400000-0" 'events.Length'
    # The fixture's mesh transforms are identities. Query each imported
    # UnityEngine.Mesh value instead of inferring scale from the source FBX.
    foreach ($key in $meshes.Keys) {
        $lo = [Math]::Min($lo,(Read-UnityNumber $key 'bounds.min.y'))
        $hi = [Math]::Max($hi,(Read-UnityNumber $key 'bounds.max.y'))
    }
    $tree | ConvertTo-Json -Depth 64 | Set-Content -LiteralPath "$work/hierarchy.json" -Encoding utf8
    $clip | ConvertTo-Json -Depth 32 | Set-Content -LiteralPath "$work/clip.json" -Encoding utf8
    return [ordered]@{
        height_m = [Math]::Round($hi-$lo,6)
        height_source = 'Unity Mesh.bounds union in bind pose'
        bind_hips_y_m = $measuredY
        meshes = $meshes.Count; materials = $materials.Count; bones = $joints.Count
        skinned_renderers = $renderers.Count; clip = 'walk'; duration_s = $clip.length
        root_motion = "Unity hips Y: $($keys.Minimum)..$($keys.Maximum) m; Animator.applyRootMotion off"
        events = "Unity AnimationClip.events.Length: $events"
        leg_pitch_deg = $angles
        hierarchy = Get-EngineArtifact $work 'hierarchy.json'
        animation = Get-EngineArtifact $work 'clip.json'
    }
}

function Measure-UnityModel([string]$Dump, [string[]]$RigNames) {
    $objects = @{}
    $headers = [regex]::Matches($Dump,'(?im)^ID:\s*(-?\d+)\s*\(ClassID:\s*(\d+)\)')
    for ($i=0; $i -lt $headers.Count; $i++) {
        $start = $headers[$i].Index
        $stop = if ($i+1 -lt $headers.Count) { $headers[$i+1].Index } else { $Dump.Length }
        $classId = [int]$headers[$i].Groups[2].Value
        if (!$objects.ContainsKey($classId)) { $objects[$classId] = [Collections.Generic.List[object]]::new() }
        $body = $Dump.Substring($start,$stop-$start)
        $name = [regex]::Match($body,'(?m)^\s*m_Name\s+"([^"]*)"').Groups[1].Value
        $objects[$classId].Add(@{ id=$headers[$i].Groups[1].Value; name=$name; body=$body })
    }
    # 1 GameObject, 21 Material, 43 Mesh, 74 AnimationClip, 137 SkinnedMeshRenderer.
    foreach ($kind in 1,21,43,74,137) {
        if (!$objects.ContainsKey($kind)) { throw "Unity FBX missing serialized objects of class $kind." }
    }
    $clips = @($objects[74] | Where-Object { $_.name -ceq 'walk' })
    if ($clips.Count -ne 1) { throw 'Unity did not import a unique walk clip.' }
    $clip = $clips[0]
    $events = [regex]::Match($clip.body,'(?s)\bm_Events\b.{0,128}?\bsize\s+(\d+)')
    $root = [regex]::Matches($clip.body,'\b(m_Has(?:GenericRootTransform|MotionFloatCurves|RootCurves))\s+([01])\b')
    $names = @($objects[1] | ForEach-Object { $_.name })
    $bones = @($RigNames | Where-Object { $names -ccontains $_ })
    if (!$bones.Count -or $bones.Count -ne $RigNames.Count) { throw 'Unity did not retain the complete named skeleton.' }
    $bound = 0
    foreach ($renderer in $objects[137]) {
        if ($renderer.body -match '(?s)\bm_Bones\b.{0,128}?\bsize\s+[1-9]') { $bound++ }
    }
    if (!$bound) { throw 'Unity imported no bound skinned renderers.' }

    # The fixture has identity mesh transforms. Measure the union of Unity's
    # imported mesh-local boxes, not the FBX source bounds or the rig height.
    $lo = [double]::PositiveInfinity
    $hi = [double]::NegativeInfinity
    foreach ($mesh in $objects[43]) {
        $box = [regex]::Match($mesh.body,'(?s)\bm_LocalAABB\b.{0,100}?\bm_Center\b.{0,100}?\by\s+([-+0-9.eE]+).{0,180}?\bm_Extent\b.{0,100}?\by\s+([-+0-9.eE]+)')
        if (!$box.Success) { throw 'Unity mesh local bounds unavailable.' }
        $center = [double]$box.Groups[1].Value
        $extent = [double]$box.Groups[2].Value
        if (![double]::IsFinite($center) -or ![double]::IsFinite($extent) -or $extent -lt 0) { throw 'Invalid Unity mesh bounds.' }
        $lo = [Math]::Min($lo, $center-$extent)
        $hi = [Math]::Max($hi, $center+$extent)
    }
    return [ordered]@{
        height_m = [Math]::Round($hi-$lo,6)
        bones = $bones.Count
        materials = $objects[21].Count
        meshes = $objects[43].Count
        skinned_renderers = $bound
        clip = $clip.name
        clip_id = $clip.id
        root_motion = $(if ($root.Count) { ($root | ForEach-Object { $_.Value.Trim() }) -join ', ' })
        events = $(if ($events.Success) { "walk: $($events.Groups[1].Value) Unity AnimationEvents" })
    }
}

if ($SelfTest) {
    $id = 'a'*32
    $guid = 'b'*32
    $row = "Start importing Assets/Fixture.fbx using Guid($guid)"
    $trailer = " -> (artifact id: $id)"
    if ((Read-UnityImportId "$row$trailer" $guid) -ne $id) { throw 'Import id mismatch' }
    $uds = "Importing 'GUID: $guid - Path: Assets/Fixture.fbx' with importer (FBXImporter)`nImported 'GUID: $guid' -> (Import Result ID: '$id')"
    if ((Read-UnityImportId $uds $guid) -ne $id) { throw 'Unity DataStore import id mismatch' }
    $rejected = $false
    try { Read-UnityImportId "$row Start importing Assets/Other.fbx$trailer" $guid } catch { $rejected = $true }
    if (!$rejected) { throw 'Accepted the next asset id' }
    $dump = @'
ID: 1 (ClassID: 1) GameObject
 m_Name "hips"
ID: 2 (ClassID: 21) Material
ID: 3 (ClassID: 43) Mesh
 m_LocalAABB (AABB)
 m_Center (Vector3f)
 y 0.98 (float)
 m_Extent (Vector3f)
 y 0.98 (float)
ID: -4 (ClassID: 74) AnimationClip
 m_Name "walk"
 m_HasGenericRootTransform 0 (bool)
 m_Events (vector)
 size 0 (int)
ID: 5 (ClassID: 137) SkinnedMeshRenderer
 m_Bones (vector)
 size 1 (int)
'@
    $m = Measure-UnityModel $dump @('hips')
    if ($m.clip_id -ne '-4' -or $m.height_m -ne 1.96 -or !$m.events -or !$m.root_motion) { throw 'Unity metric parsing failed.' }
    $rejected = $false
    try { Measure-UnityModel ($dump.Replace('size 1','size 0')) @('hips') } catch { $rejected = $true }
    if (!$rejected) { throw 'Accepted empty skin.' }
    Write-Output 'Unity artifact parser self-test passed (not an Editor run).'
    return
}

$exe = $env:VBUILDER_ENGINE_EXE
$work = $env:VBUILDER_FIXTURE_WORK
$asset = $env:VBUILDER_FIXTURE_ASSET
if (!$work -or !$env:VBUILDER_FIXTURE_NONCE -or $env:VBUILDER_FIXTURE_ENGINE -ne 'unity' -or
    [IO.Path]::GetExtension($asset) -ne '.fbx') { throw 'Use engine-fixture-report.ps1 -ReviewedFixture with the Unity FBX fixture.' }
$build = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../build'))
$rel = [IO.Path]::GetRelativePath($build,$work)
if ($rel -eq '.' -or $rel.StartsWith('..') -or [IO.Path]::IsPathRooted($rel)) { throw 'Unity work directory must be inside build/.' }
$here = Split-Path -Parent $build
foreach ($part in (@('build') + ($rel -split '[\\/]'))) {
    $here = Join-Path $here $part
    if ((Get-Item -LiteralPath $here).Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) { throw 'Refusing linked Unity staging directory.' }
}
if ([IO.Path]::GetFullPath($asset) -ne (Join-Path $work 'walk.fbx')) { throw 'Expected the staged FBX inside this run.' }
if (!$exe -or !(Test-Path -LiteralPath $exe -PathType Leaf)) {
    Write-EngineEvidence -Reason 'Unity Editor unavailable.'
    return
}
$tools = if ($IsWindows) { 'Data/Tools/binary2text.exe' } else { '../Tools/binary2text' }
$dumper = Join-Path (Split-Path -Parent $exe) $tools
if (!(Test-Path -LiteralPath $dumper -PathType Leaf)) {
    Write-EngineEvidence -Reason 'Unity Editor binary2text unavailable; no serialized import proof.'
    return
}
$version = [regex]::Match($env:VBUILDER_ENGINE_VERSION,'\d+\.\d+\.\d+[abfp]\d+').Value
if (!$version) { throw 'Unknown Unity Editor version.' }

$project = Join-Path $work 'project'
$null = New-Item -ItemType Directory -Path $project
foreach ($name in 'Assets','Packages','ProjectSettings') {
    $null = New-Item -ItemType Directory -Path (Join-Path $project $name)
}
"m_EditorVersion: $version" | Set-Content -LiteralPath "$project/ProjectSettings/ProjectVersion.txt" -Encoding utf8
$deps = @{ 'com.unity.modules.animation'='1.0.0' }
$manifest = Join-Path $project 'Packages/manifest.json'
@{dependencies=$deps} | ConvertTo-Json | Set-Content -LiteralPath $manifest -Encoding utf8
$staged = Join-Path $project 'Assets/Fixture.fbx'
Copy-Item -LiteralPath $asset -Destination $staged
$sourceHash = (Get-FileHash -LiteralPath $asset).Hash
$importLog = Join-Path $work 'import.log'
$arguments = @('-batchmode','-projectPath',$project,'-upmLogFile',"$work/upm.log")
$editor = Start-UnityProcess $exe ($arguments + @('-nographics','-quit','-logFile',$importLog))
try {
    if (!$editor.WaitForExit(110000)) { throw 'Unity model import timed out.' }
    $exitCode = $editor.ExitCode
} finally { Stop-UnityProcess $editor }
$log = Get-Content -LiteralPath $importLog -Raw
if ($exitCode -ne 0) {
    if ($log -match '(?i)no valid .{0,30}license|license (?:is )?not (?:active|found|valid)|licensing client failed') {
        Write-EngineEvidence -EngineLog 'import.log' -Reason 'Unity license unavailable; no activation attempted.'
        return
    }
    throw "Unity exited $exitCode during FBX import; see import.log."
}
if ((Get-FileHash -LiteralPath $staged).Hash -ne $sourceHash) { throw 'Staged FBX changed during import.' }
$meta = Get-Content -LiteralPath "$staged.meta" -Raw
$guid = [regex]::Match($meta,'(?m)^guid: ([a-f0-9]{32})\b').Groups[1].Value
if (!$guid -or $meta -notmatch '(?m)^ModelImporter:') { throw 'Unity did not generate FBX ModelImporter metadata.' }
$artifactId = Read-UnityImportId $log $guid
$artifact = Join-Path $project "Library/Artifacts/$($artifactId.Substring(0,2))/$artifactId"
$fbx = [IO.File]::ReadAllText($staged)
$boneNames = [regex]::Matches($fbx,'Model::([^"]+)", "LimbNode"') | ForEach-Object { $_.Groups[1].Value }
$result = @{ EngineLog='import.log'; Imported=$false; Metrics=@{artifact_id=$artifactId; fbx_guid=$guid} }
if ($env:VBUILDER_UNITY_PIPELINE -ne '1') {
    if (!(Test-Path -LiteralPath $artifact -PathType Leaf)) {
        Write-EngineEvidence @result -Reason 'Unity FBXImporter logged an import result, but the DataStore does not expose a SerializedFile. Use -UnityPipeline to verify.'
        return
    }
    $dumpFile = Join-Path $work 'imported-model.txt'
    $convert = Start-UnityProcess $dumper @($artifact,$dumpFile,'-largebinaryhashonly')
    try {
        if (!$convert.WaitForExit(30000) -or $convert.ExitCode -ne 0) { throw 'Unity binary2text conversion failed.' }
    } finally { Stop-UnityProcess $convert }
    $metrics = Measure-UnityModel ([IO.File]::ReadAllText($dumpFile)) $boneNames
    $metrics.artifact_id = $artifactId
    $metrics.artifact_sha256 = (Get-FileHash -LiteralPath $artifact).Hash.ToLowerInvariant()
    $metrics.dump_sha256 = (Get-FileHash -LiteralPath $dumpFile).Hash.ToLowerInvariant()
    $metrics.fbx_guid = $guid
    Write-EngineEvidence -EngineLog 'import.log' -Imported -Metrics $metrics -Reason 'Unity ModelImporter and binary2text verified the imported FBX. Play Mode not requested.'
    return
}

# Play Mode is opt-in. Only the newly staged project may resolve the official
# pipeline package. Never invoke CLI script eval or install a global plugin.
$cli = (Get-Command unity -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (!$cli -or $cli -eq $exe) {
    Write-EngineEvidence @result -Reason 'Unity CLI unavailable for Play Mode.'
    return
}
. "$PSScriptRoot/unity-fixture-play.ps1"
$deps['com.unity.pipeline'] = '1.2.0'
if ([int]$version.Split('.')[0] -ge 7000) { Use-UnityUrp $exe $project $deps }
@{dependencies=$deps} | ConvertTo-Json | Set-Content -LiteralPath $manifest -Encoding utf8
# Request an explicit Generic Avatar, uncompressed curves and stable subasset
# ID for the one imported take. Do not rewrite any FBX bytes or pose data.
$clipSettings = @"
clipAnimations:
    - serializedVersion: 16
      name: walk
      takeName: walk
      internalID: 7400000
      firstFrame: 0
      lastFrame: 33
      loop: 1
      loopTime: 1
"@
$meta = $meta.Replace('internalIDToNameTable: []',"internalIDToNameTable:`n  - first:`n      74: 7400000`n    second: walk")
$meta = $meta.Replace('clipAnimations: []',$clipSettings).Replace('avatarSetup: 0','avatarSetup: 1').Replace('optimizeBones: 1','optimizeBones: 0')
$meta = $meta -replace 'animationCompression: \d+', 'animationCompression: 0' -replace 'fileIdsGeneration: \d+', 'fileIdsGeneration: 0'
$meta | Set-Content -LiteralPath "$staged.meta" -Encoding utf8
New-UnityPlayScene -Project $project -FbxGuid $guid -AnimationId '7400000'
$gpu = if ($IsWindows) { '-force-d3d12' } else { '-force-metal' }
$playLog = Join-Path $work 'play.log'
$timeout = 210
$watch = [Diagnostics.Stopwatch]::StartNew()
$editor = Start-UnityProcess $exe ($arguments + @($gpu,'-logFile',$playLog))
$ready = $false
try {
    try {
        $null = Invoke-Pipeline status
        $ready = $true
        $console = Invoke-Pipeline console status
        if ($console.groundTruth.consoleErrors -ne 0) { throw 'Unity Pipeline project reported console errors.' }
        $metrics = Read-UnityPipelineModel $guid $fbx $boneNames
        $metrics.fbx_guid = $guid
        $metrics.initial_import_id = $artifactId
        $result.Metrics = $metrics
        $result.Imported = $true
        $metrics.play = Invoke-UnityPlayFrame -Cli $cli -Project $project -Frame "$work/frame.png" -Timeout $timeout
    } finally {
        try {
            if ($ready -and !$editor.HasExited -and $watch.Elapsed.TotalSeconds -lt $timeout) {
                $null = Invoke-Pipeline editor quit @('--discard','true')
            }
        } finally { Stop-UnityProcess $editor }
    }
    $playback = Get-Content -LiteralPath $playLog -Raw
    $backend = if ($playback -match 'Version:\s+Direct3D 12') { 'd3d12' } elseif ($playback -match '(?i)Metal device|Initializing Metal') { 'metal' }
    if (!$backend -or $playback -match '(?i)Microsoft Basic Render Driver|WARP device|NullGfxDevice') { throw 'Unity did not report a hardware renderer.' }
    if ((Get-FileHash -LiteralPath $staged).Hash -ne $sourceHash) { throw 'FBX changed during Unity Play Mode.' }
    $metrics.play_log = Get-EngineArtifact $work 'play.log'
} catch {
    if ($result.Imported) { Write-EngineEvidence @result -Reason 'Unity FBX import verified; Play Mode capture or validation failed.' }
    throw
}
Write-EngineEvidence @result -Runtime -Backend $backend -Frame 'frame.png' -Reason 'Unity imported the FBX and captured the paused walk 0s pose in Editor Play Mode; not a standalone Player build.'
