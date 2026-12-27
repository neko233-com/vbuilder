#requires -Version 7.0
# Called only by invoke-unity-fixture.ps1, in its fresh build/ project. Never
# use the currently selected Editor, a script evaluator or a screen grab.
function New-UnityPlayScene {
    param([string]$Project, [string]$FbxGuid, [string]$AnimationId)
    if ($FbxGuid -notmatch '^[a-f0-9]{32}$' -or $AnimationId -notmatch '^-?[1-9][0-9]{0,18}$') {
        throw 'Unity walk clip GUID/local ID missing.'
    }
    # Unity Pipeline can add a state, but not set its speed. Pin the *clip*
    # at time zero while still requiring the engine frame counter to advance.
    # The IDs below refer to the imported FBX, not an authored pose copy.
    $controller = @"
%YAML 1.1
%TAG !u! tag:unity3d.com,2011:
--- !u!91 &9100000
AnimatorController:
  m_ObjectHideFlags: 0
  m_Name: WalkFrameZero
  serializedVersion: 5
  m_AnimatorParameters: []
  m_AnimatorLayers:
  - serializedVersion: 5
    m_Name: Base Layer
    m_StateMachine: {fileID: 110700000}
    m_Mask: {fileID: 0}
    m_Motions: []
    m_Behaviours: []
    m_BlendingMode: 0
    m_SyncedLayerIndex: -1
    m_DefaultWeight: 1
    m_IKPass: 0
    m_SyncedLayerAffectsTiming: 0
    m_Controller: {fileID: 9100000}
--- !u!1107 &110700000
AnimatorStateMachine:
  serializedVersion: 6
  m_ObjectHideFlags: 1
  m_Name: Base Layer
  m_ChildStates:
  - serializedVersion: 1
    m_State: {fileID: 110200000}
    m_Position: {x: 200, y: 100, z: 0}
  m_ChildStateMachines: []
  m_AnyStateTransitions: []
  m_EntryTransitions: []
  m_StateMachineTransitions: {}
  m_StateMachineBehaviours: []
  m_DefaultState: {fileID: 110200000}
--- !u!1102 &110200000
AnimatorState:
  serializedVersion: 6
  m_ObjectHideFlags: 1
  m_Name: walk
  m_Speed: 0
  m_CycleOffset: 0
  m_Transitions: []
  m_StateMachineBehaviours: []
  m_WriteDefaultValues: 1
  m_Motion: {fileID: $AnimationId, guid: $FbxGuid, type: 3}
"@
    $path = Join-Path $Project 'Assets/WalkFrameZero.controller'
    $scenePath = Join-Path $Project 'Assets/Review.unity'
    if ((Test-Path -LiteralPath $path) -or (Test-Path -LiteralPath $scenePath)) {
        throw 'Refusing to replace an existing Unity controller or scene.'
    }
    [IO.File]::WriteAllText($path, $controller + "`n")
    # Model prefabs are not .prefab assets accepted by "prefab instantiate".
    # Let Unity resolve the reference while loading a fresh fixture scene.
    $scene = @"
%YAML 1.1
%TAG !u! tag:unity3d.com,2011:
--- !u!1001 &100000
PrefabInstance:
  m_ObjectHideFlags: 0
  serializedVersion: 2
  m_Modification:
    serializedVersion: 3
    m_TransformParent: {fileID: 0}
    m_Modifications: []
    m_RemovedComponents: []
    m_RemovedGameObjects: []
    m_AddedGameObjects: []
    m_AddedComponents: []
  m_SourcePrefab: {fileID: 100100000, guid: $FbxGuid, type: 3}
--- !u!1660057539 &9223372036854775807
SceneRoots:
  m_ObjectHideFlags: 0
  m_Roots:
  - {fileID: 100000}
"@
    [IO.File]::WriteAllText($scenePath, $scene + "`n")
}

# The caller supplies the CLI path, project and shared timeout stopwatch.
# ArgumentList keeps JSON, quotes and paths intact on all pwsh 7 versions.
function Invoke-Pipeline([string]$Group, [string]$Action, [string[]]$Options = @()) {
    $left = [Math]::Floor($Timeout - $watch.Elapsed.TotalSeconds)
    if ($left -lt 1) { throw "Unity timed out before $Group $Action." }
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Cli
    $psi.WorkingDirectory = $Project
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $arguments = if ($Group -eq 'status') {
        'status', '--until-ready', '--project-path', $Project, '--timeout', $left, '--format', 'json'
    } else {
        'command', $Group, $Action, '--caller', 'plugin', '--skill', 'unity-pipeline',
        '--project-path', $Project, '--timeout', $left, '--result-only'
        if ($Options.Count) { '--'; $Options }
    }
    foreach ($arg in $arguments) { $psi.ArgumentList.Add([string]$arg) }
    $proc = [Diagnostics.Process]::Start($psi)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        if (!$proc.WaitForExit($left * 1000)) {
            $proc.Kill($true)
            throw "Unity CLI timed out at $Group $Action."
        }
        if ($proc.ExitCode -ne 0) {
            throw "Unity CLI $Group $Action failed ($($proc.ExitCode)): $($stderr.Result.Trim())"
        }
        if ($stdout.Result.Trim()) { $stdout.Result | ConvertFrom-Json -Depth 64 }
    } finally { $proc.Dispose() }
}

function Invoke-UnityPlayFrame {
    param([string]$Cli, [string]$Project, [string]$Frame, [int]$Timeout = 120)
    if (!$watch) { $watch = [Diagnostics.Stopwatch]::StartNew() }
    $shot = Join-Path $Project 'GameCamera.png'
    if ((Test-Path -LiteralPath $Frame) -or (Test-Path -LiteralPath $shot)) { throw 'Unity capture path already in use.' }
    function Assert-Console {
        $truth = (Invoke-Pipeline console status).groundTruth
        if ($null -eq $truth.consoleErrors -or $truth.consoleErrors -ne 0 -or $truth.compilationFailed) {
            throw 'Unity reported console errors, compilation failure or missing console counters.'
        }
    }
    $null = Invoke-Pipeline status
    $editor = Invoke-Pipeline editor status
    if ($editor.playMode -ne 'stopped' -or !$editor.projectPath -or
        [IO.Path]::GetFullPath($editor.projectPath) -ne [IO.Path]::GetFullPath($Project)) {
        throw 'Unity is not the expected idle fixture Editor.'
    }
    $playing = $false
    try {
        Assert-Console
        $null = Invoke-Pipeline scene open @('--path','Assets/Review.unity')
        $null = Invoke-Pipeline component set_properties @('--target','{"hierarchyPath":"/Fixture"}','--type','Animator',
            '--properties','{"m_Controller":{"path":"Assets/WalkFrameZero.controller"},"m_CullingMode":0,"m_ApplyRootMotion":false}')
        # Viewport.paint_engine_reuse: 2.05 m vertical, eye 3 m out, focus at
        # 0.9 m. Unity's FBX conversion reflects X relative to the Y-up file.
        $camera = '{"hierarchyPath":"/Main Camera"}'
        $null = Invoke-Pipeline gameobject create @('--name','Main Camera')
        $null = Invoke-Pipeline component add @('--target',$camera,'--type','Camera')
        $null = Invoke-Pipeline gameobject set_transform @('--target',$camera,'--position','[0,0.9,3]','--rotation','[0,180,0]')
        $null = Invoke-Pipeline component set_properties @('--target',$camera,'--type','Camera','--properties',
            '{"orthographic":true,"orthographic size":1.025,"near clip plane":0.01,"far clip plane":100,"m_ClearFlags":2,"m_BackGroundColor":[0.152941,0.172549,0.219608,1]}')
        $light = '{"hierarchyPath":"/Directional Light"}'
        $null = Invoke-Pipeline gameobject create @('--name','Directional Light')
        $null = Invoke-Pipeline component add @('--target',$light,'--type','Light')
        $null = Invoke-Pipeline component set_properties @('--target',$light,'--type','Light','--properties','{"m_Type":1}')
        $null = Invoke-Pipeline gameobject set_transform @('--target',$light,'--rotation','[31.59,-153.435,0]')
        $null = Invoke-Pipeline scene save
        $null = Invoke-Pipeline editor set_auto_tick @('--persist','false')
        $null = Invoke-Pipeline editor.playmode start
        $playing = $true
        $null = Invoke-Pipeline status
        $motion = Invoke-Pipeline job wait @('--condition','{"member":"UnityEngine.Time.frameCount","op":"changed"}','--timeout','10')
        if (!$motion.met -or $motion.framesObserved -lt 1 -or [long]$motion.value -le [long]$motion.initialValue -or
            (Invoke-Pipeline editor status).playMode -ne 'playing') {
            throw 'Unity Play Mode did not advance.'
        }
        # find-type only searches the live scene, not the imported FBX asset.
        $animator = Invoke-Pipeline job wait @('--condition',
            '{"find-type":"UnityEngine.Animator","member":"runtimeAnimatorController.name","op":"equals","value":"WalkFrameZero"}',
            '--timeout','5')
        if (!$animator.met -or $animator.value -cne 'WalkFrameZero' -or $animator.note) {
            throw 'Unity did not bind the expected walk controller to the live Animator.'
        }
        $capture = Invoke-Pipeline capture game_view @('--source','camera','--camera','Main Camera','--overlay','false',
            '--width','640','--height','960','--output-path','GameCamera.png')
        Assert-Console
        if ($capture.width -ne 640 -or $capture.height -ne 960 -or $capture.source -notlike 'camera*' -or
            !$capture.savedPath -or [IO.Path]::GetFullPath($capture.savedPath) -ne [IO.Path]::GetFullPath($shot) -or
            $capture.bytes -ne (Get-Item -LiteralPath $shot).Length) {
            throw 'Unity returned an invalid camera capture receipt.'
        }
        [IO.File]::Move($shot, $Frame)
        [pscustomobject]@{ source = 'Unity Editor Play Mode'; clip = 'walk'; time_s = 0
            frame_count = $motion.value; controller = $animator.value; camera = $capture.source }
    } finally {
        if ($playing) {
            $null = Invoke-Pipeline editor.playmode stop
            $null = Invoke-Pipeline status
        }
    }
}
