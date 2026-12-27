#requires -Version 7.0
# Optional UE -game proof. The operator must first review the exact local
# content-only map. The binary checks below reject known incompatible layouts;
# they are neither a sandbox nor a way to approve an untrusted map.
# https://dev.epicgames.com/documentation/en-us/unreal-engine/command-line-arguments-in-unreal-engine
# https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-shortcuts-and-tips-unreal-engine
# https://dev.epicgames.com/documentation/en-us/unreal-engine/taking-screenshots-in-unreal-engine

function Assert-UELevelContent([byte[]]$Data, [string]$Mesh, [string]$Clip) {
    $record = Get-UERecord $Data 'VBFirst'
    if ($record.type -ne 'World') { throw 'Expected a single uncooked VBFirst World package.' }
    $names = [Text.Encoding]::ASCII.GetString($Data)
    if ($names -match 'BlueprintGeneratedClass|LevelScriptBlueprint|K2Node|ExecuteUbergraph|ScriptPlugin|LevelSequenceActor|LevelStreamingDynamic|WorldPartitionRuntimeCell|__ExternalActors__') {
        throw 'Map has scripting, streaming or external actor markers.'
    }
    $allowed = @('/Game/VBFirst', "/Game/VBuilder/$Mesh", "/Game/VBuilder/$Clip")
    foreach ($name in $allowed) {
        if (!$names.Contains($name + [char]0)) { throw "Missing map package reference $name." }
    }
    foreach ($match in [regex]::Matches($names, '/Game/[A-Za-z0-9_/]+')) {
        if ($match.Value -cnotin $allowed) { throw 'Map references additional project content.' }
    }
    foreach ($match in [regex]::Matches($names, '/Script/([A-Za-z0-9_]+)')) {
        if ($match.Groups[1].Value -cnotin @('CoreUObject','Engine','UnrealEd','PhysicsCore','NavigationSystem','AIModule','InputCore','SlateCore')) {
            throw 'Map references a module outside the native fixture allowlist.'
        }
    }
}

function Read-UEPlayProof([string]$Log, [string]$Mesh, [string]$Clip) {
    if ($Log -match '(?im)\b(?:Fatal error|Error):|Failed to load /Game/|Failed to find object .*?/Game/|LogRHI:.*(?:NullRHI|WARP|Basic Render Driver)') {
        throw 'Map, asset or hardware initialization failed.'
    }
    if ($Log -match '(?im)LogRHI:.*(?:RHI Selected:\s*D3D12|Using D3D12)' -and
        $Log -match '(?im)Log(?:D3D12RHI|RHI):.*(?:Name|Chosen Adapter):\s*(?:AMD|ATI|NVIDIA|Intel|Radeon)') {
        $backend = 'd3d12'
    } elseif ($Log -match '(?im)Log(?:Metal|MetalRHI|RHI):.*Metal.*(?:device|GPU).*Apple') {
        $backend = 'metal'
    } else { throw 'No hardware RHI proof in the game log.' }
    $start = [regex]::Match($Log, '(?im)LogWorld:\s*Bringing World /Game/VBFirst\.VBFirst up for play')
    if (!$start.Success) { throw 'No game-world startup for /Game/VBFirst.' }
    # Verify responses, not the command line echoed at launch. Require one
    # live component and bind all fields to the same object in this level.
    $active = $Log.Substring($start.Index)
    $component = '/Game/VBFirst\.VBFirst:PersistentLevel\.[\w.]+'
    $prop = '(?im)\bSkeletalMeshComponent\s+(' + $component + ')[.:\s]+(SkeletalMeshAsset|AnimationMode|AnimationData)\s*=\s*([^\r\n]+)'
    $values = @{}
    $actor = ''
    foreach ($m in [regex]::Matches($active, $prop)) {
        $key = $m.Groups[2].Value
        if (($actor -and $m.Groups[1].Value -cne $actor) -or $values.ContainsKey($key)) {
            throw 'Ambiguous mesh components in the active level.'
        }
        $actor = $m.Groups[1].Value
        $values[$key] = $m.Groups[3].Value
    }
    $asset = [regex]::Escape("/Game/VBuilder/$Mesh.$Mesh")
    $animation = [regex]::Escape("/Game/VBuilder/$Clip.$Clip")
    if ($values.SkeletalMeshAsset -cnotmatch "$asset(?![\w.])" -or
        $values.AnimationMode -notmatch '\bAnimationSingleNode\b' -or
        $values.AnimationData -cnotmatch "\bAnimToPlay=[^,]*$animation(?![\w.])" -or
        $values.AnimationData -notmatch '\bbSavedPlaying=(?:False|0)\s*[,)]' -or
        $values.AnimationData -notmatch '\bSavedPosition=0(?:\.0+)?\s*[,)]') {
        throw 'Imported mesh, animation or paused frame zero not proven on the same component.'
    }
    $view = [regex]::Matches($active, '(?im)\bPlayerCameraManager\s+' + $component + '[.:\s]+ViewTarget\s*=\s*([^\r\n]+)')
    if ($view.Count -ne 1) { throw 'No unique active player camera.' }
    $pov = $view[0].Groups[1].Value
    if ($pov -notmatch '\bPOV=\(' -or $pov -notmatch '\bProjectionMode=Orthographic\b' -or
        $pov -notmatch '\bLocation=\(X=-300(?:\.0+)?,Y=-?0(?:\.0+)?,Z=90(?:\.0+)?\)' -or
        $pov -notmatch '\bRotation=\(Pitch=-?0(?:\.0+)?,Yaw=-?0(?:\.0+)?,Roll=-?0(?:\.0+)?\)' -or
        $pov -notmatch '\bOrthoWidth=(\d+\.\d+)\b' -or [Math]::Abs([double]$Matches[1] - (205 * 640 / 960)) -gt 0.01) {
        throw 'Active camera does not prove the reference framing.'
    }
    $shots = [regex]::Matches($active, '(?im)(?:Screenshot (?:captured|taken|saved)|HighResScreenshot.*saved).*\.png')
    if ($shots.Count -ne 1 -or $shots[0].Index -le $view[0].Index) {
        throw 'No screenshot confirmation after world startup.'
    }
    return $backend
}

function Invoke-UEPlayFrame($Stage, $Exe, $Project, $Records, $Metrics) {
    $level = $env:VBUILDER_UNREAL_LEVEL
    $hash = $env:VBUILDER_UNREAL_LEVEL_SHA256
    if (![IO.Path]::IsPathFullyQualified($level) -or $level -match '^(\\\\|//)' -or
        [IO.Path]::GetFileName($level) -cne 'VBFirst.umap' -or $hash -notmatch '^[a-f0-9]{64}$') {
        throw 'Supply the explicitly reviewed local VBFirst.umap and its SHA-256.'
    }
    $file = Get-Item -LiteralPath $level -Force
    if ($file.PSIsContainer -or $file.Length -gt 16MB -or $file.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or
        (Get-FileHash -LiteralPath $level).Hash -ne $hash) { throw 'Not a pinned, standalone content-only map.' }
    if ($Metrics.skeletal_meshes -ne 1 -or $Metrics.animations -ne 1) { throw 'One mesh and one clip required.' }
    $mesh = ($Records | Where-Object type -eq SkeletalMesh).name
    $clip = ($Records | Where-Object type -eq AnimSequence).name
    $packages = @{}
    foreach ($name in @($mesh,$clip)) {
        $pkg = Get-EngineArtifact $env:VBUILDER_FIXTURE_WORK "UE/Content/VBuilder/$name.uasset"
        $packages[$pkg.path] = $pkg.sha256
    }
    $copy = Join-Path $Stage 'Content/VBFirst.umap'
    [IO.File]::Copy($level, $copy, $false)
    if ((Get-FileHash -LiteralPath $copy).Hash -ne $hash) { throw 'Level changed during staging.' }
    Assert-UELevelContent ([IO.File]::ReadAllBytes($copy)) $mesh $clip
    $Metrics.level_sha256 = $hash.ToLowerInvariant()
    $log = Join-Path $Stage 'Play.log'
    if ((Test-Path -LiteralPath $log) -or (Get-ChildItem -LiteralPath $Stage -Filter '*.png' -File -Recurse)) {
        throw 'Play stage must start with no prior game log or PNG.'
    }
    $psi = [Diagnostics.ProcessStartInfo]::new($Exe)
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.WindowStyle = 'Hidden'
    $psi.WorkingDirectory = $Stage
    $psi.Environment['UE-LocalDataCachePath'] = Join-Path $Stage 'DDC'
    $psi.Environment['UE-SharedDataCachePath'] = 'None'
    $gpu = if ($IsWindows) { '-d3d12' } else { '-metal' }
    $commands = @('GetAll SkeletalMeshComponent SkeletalMeshAsset','GetAll SkeletalMeshComponent AnimationMode',
        'GetAll SkeletalMeshComponent AnimationData','GetAll PlayerCameraManager ViewTarget','HighResShot 640x960')
    foreach ($arg in @($Project, '/Game/VBFirst', '-game', $gpu, '-Windowed', '-ResX=640', '-ResY=960', '-ForceRes',
            '-NoSplash', '-NoSound', '-Unattended', '-NoP4', '-NoCrashDialog', '-DDC=VBFixtureDDC', '-seconds=8',
            "-UserDir=$Stage/User", "-AbsLog=$log", ('-ExecCmds=' + ($commands -join ',')))) {
        $psi.ArgumentList.Add($arg)
    }
    $process = [Diagnostics.Process]::Start($psi)
    try {
        if (!$process.WaitForExit(120000)) { $process.Kill($true); throw 'Game timeout.' }
        if ($process.ExitCode -ne 0) { throw 'UE game process failed.' }
    } finally { $process.Dispose() }
    if ((Get-FileHash -LiteralPath $copy).Hash -ne $hash -or (Get-FileHash -LiteralPath $level).Hash -ne $hash) {
        throw 'Level changed during play.'
    }
    $Metrics.play_log = Get-EngineArtifact $env:VBUILDER_FIXTURE_WORK 'UE/Play.log'
    foreach ($path in $packages.Keys) {
        if ((Get-EngineArtifact $env:VBUILDER_FIXTURE_WORK $path).sha256 -cne $packages[$path]) {
            throw 'An imported package changed during game playback.'
        }
    }
    $Metrics.play_packages = $packages
    $backend = Read-UEPlayProof (Get-Content -LiteralPath $log -Raw) $mesh $clip
    $frames = @(Get-ChildItem -LiteralPath $Stage -Filter '*.png' -File -Recurse |
        Where-Object DirectoryName -Match '[\\/]Screenshots[\\/]')
    if ($frames.Count -ne 1) { throw 'One fresh game screenshot is required.' }
    $frame = [IO.Path]::GetRelativePath($env:VBUILDER_FIXTURE_WORK, $frames[0].FullName)
    return @{ backend = $backend; frame = $frame }
}

function Test-UEPlayProof {
    $buffer = [IO.MemoryStream]::new()
    $writer = [IO.BinaryWriter]::new($buffer)
    $writer.Write(0x9e2a83c1u)
    foreach ($s in 'VBFirst','/Script/Engine.World',0,'/Game/VBFirst','/Game/VBuilder/walk','/Game/VBuilder/clip') {
        if ($s -is [int]) { $writer.Write($s); continue }
        $writer.Write([int]($s.Length + 1))
        $writer.Write([Text.Encoding]::ASCII.GetBytes($s + [char]0))
    }
    $data = $buffer.ToArray()
    $writer.Dispose()
    Assert-UELevelContent $data walk clip
    foreach ($marker in @('BlueprintGeneratedClass','/Game/Other','/Script/UnapprovedModule')) {
        $rejected = $false
        try { Assert-UELevelContent ($data + [Text.Encoding]::ASCII.GetBytes($marker)) walk clip } catch { $rejected = $true }
        if (!$rejected) { throw "Invalid level content accepted: $marker" }
    }
    $log = @'
LogRHI: RHI Selected: D3D12
LogRHI: Name: NVIDIA GeForce
LogWorld: Bringing World /Game/VBFirst.VBFirst up for play
0) SkeletalMeshComponent /Game/VBFirst.VBFirst:PersistentLevel.Actor.Mesh.SkeletalMeshAsset = SkeletalMesh'/Game/VBuilder/walk.walk'
0) SkeletalMeshComponent /Game/VBFirst.VBFirst:PersistentLevel.Actor.Mesh.AnimationMode = AnimationSingleNode
0) SkeletalMeshComponent /Game/VBFirst.VBFirst:PersistentLevel.Actor.Mesh.AnimationData = (AnimToPlay=AnimSequence'/Game/VBuilder/clip.clip',bSavedPlaying=False,SavedPosition=0.000000)
0) PlayerCameraManager /Game/VBFirst.VBFirst:PersistentLevel.PCM.ViewTarget = (POV=(Location=(X=-300,Y=0,Z=90),Rotation=(Pitch=0,Yaw=0,Roll=0),OrthoWidth=136.6667,ProjectionMode=Orthographic))
Screenshot taken: HighRes.png
'@
    if ((Read-UEPlayProof $log walk clip) -ne 'd3d12') { throw 'No parsed device.' }
    foreach ($bad in @('D3D12','up for play','walk.walk','clip.clip','AnimationSingleNode','SavedPosition=0',
            'Actor.Mesh.AnimationData','bSavedPlaying=False','136.6667','Screenshot taken')) {
        $rejected = $false
        try { $null = Read-UEPlayProof ($log.Replace($bad,'invalid')) walk clip } catch { $rejected = $true }
        if (!$rejected) { throw "Unverified UE input accepted: $bad" }
    }
}
