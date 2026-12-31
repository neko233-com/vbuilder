#requires -Version 7.0
# VB-100: end-to-end English desktop journey acceptance from an empty profile.
# Runs the shipped headless CLI and (unless -SkipGui) native GUI captures in an
# isolated VBUILDER_HOME / workdir under build/test-out, then writes a JSON report
# with checks, captures, observed UX findings and honest limits.
[CmdletBinding()]
param(
    [string]$Binary = '',
    [string]$GuiBinary = '',
    [string]$Report = '',
    [int]$CaptureDelay = 3,
    [int]$TimeoutSec = 120,
    [switch]$SkipGui
)
$ErrorActionPreference = 'Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Application
if (!$IsWindows -and !$IsMacOS) { throw 'Use Windows x64 or macOS arm64.' }

$root = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }
if (!$Binary) { $Binary = Join-Path $root ('build/bin/vbuilder-cli' + $exeExt) }
if (!$GuiBinary) { $GuiBinary = Join-Path $root ('build/bin/vbuilder' + $exeExt) }
$script:cli = (Resolve-Path -LiteralPath $Binary).Path
$script:gui = ''
if (!$SkipGui) { $script:gui = (Resolve-Path -LiteralPath $GuiBinary).Path }

$runId = [guid]::NewGuid().ToString('N').Substring(0, 12)
$workRel = "build/test-out/desktop-journey-$runId"
$workDir = Join-Path $root $workRel
$vbHome = Join-Path $workDir 'home'
$previousHome = $env:VBUILDER_HOME
$script:root = $root
$script:vbHome = $vbHome
$script:TimeoutSec = $TimeoutSec
$script:checks = [System.Collections.Generic.List[object]]::new()
$script:captures = [System.Collections.Generic.List[object]]::new()
$script:findings = [System.Collections.Generic.List[object]]::new()
$script:limits = [System.Collections.Generic.List[string]]::new()
$script:passed = 0
$script:failed = 0
$script:started = [DateTimeOffset]::UtcNow
$script:artifacts = [ordered]@{}
if (!$Report) { $Report = Join-Path $workDir 'report.json' }
elseif (![IO.Path]::IsPathRooted($Report)) { $Report = Join-Path $root $Report }
$script:reportPath = [IO.Path]::GetFullPath($Report)

function Add-Check {
    param([string]$Name, [bool]$Ok, [string]$Detail = '')
    $entry = [ordered]@{ name = $Name; ok = $Ok; detail = $Detail }
    $script:checks.Add($entry)
    if ($Ok) {
        $script:passed++
        Write-Host ("  [PASS] " + $Name + $(if ($Detail) { " - " + $Detail } else { '' }))
    } else {
        $script:failed++
        Write-Host ("  [FAIL] " + $Name + $(if ($Detail) { " - " + $Detail } else { '' }))
    }
    return $Ok
}

function Invoke-Process {
    param(
        [string]$Exe,
        [string[]]$Arguments,
        [string]$HomeOverride = '',
        [int]$ProcessTimeoutSec = 0
    )
    if ($ProcessTimeoutSec -le 0) { $ProcessTimeoutSec = $script:TimeoutSec }
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Exe
    foreach ($a in $Arguments) { $psi.ArgumentList.Add([string]$a) }
    $psi.WorkingDirectory = $script:root
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $homePath = if ($HomeOverride) { $HomeOverride } else { $script:vbHome }
    $psi.Environment['VBUILDER_HOME'] = $homePath
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $p = [System.Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $exited = $p.WaitForExit($ProcessTimeoutSec * 1000)
    if (!$exited) {
        try { $p.Kill($true) } catch { }
        try { [void]$p.WaitForExit(5000) } catch { }
    }
    $out = $outTask.GetAwaiter().GetResult()
    $err = $errTask.GetAwaiter().GetResult()
    $sw.Stop()
    return [ordered]@{
        rc = $(if ($exited) { $p.ExitCode } else { -1 })
        out = $out
        err = $err
        timed_out = (!$exited)
        ms = [int64]$sw.ElapsedMilliseconds
    }
}

function Convert-JsonLine {
    param([string]$Text)
    $trim = $Text.Trim()
    if ($trim -eq '') { return $null }
    try { return ($trim | ConvertFrom-Json -AsHashtable -Depth 64) } catch {
        $lines = $trim -split "?
"
        for ($i = $lines.Length - 1; $i -ge 0; $i--) {
            $candidate = $lines[$i].Trim()
            if ($candidate.StartsWith('{') -or $candidate.StartsWith('[')) {
                try { return ($candidate | ConvertFrom-Json -AsHashtable -Depth 64) } catch { }
            }
        }
    }
    return $null
}

function Invoke-CliJson {
    param([string[]]$CliArgs, [string]$HomeOverride = '', [switch]$AllowFailure)
    $res = Invoke-Process -Exe $script:cli -Arguments $CliArgs -HomeOverride $HomeOverride
    $json = Convert-JsonLine $res.out
    if (!$AllowFailure -and ($res.rc -ne 0 -or $null -eq $json)) {
        throw ("CLI failed: " + ($CliArgs -join ' ') + " rc=" + $res.rc + " out=" + $res.out + " err=" + $res.err)
    }
    return [ordered]@{ res = $res; json = $json }
}

function Invoke-GuiCapture {
    param([string]$Name, [string[]]$GuiArgs, [string]$HomeOverride = '', [string]$CapturePath = '')
    $res = Invoke-Process -Exe $script:gui -Arguments $GuiArgs -HomeOverride $HomeOverride
    $json = Convert-JsonLine $res.out
    $captureInfo = $null
    if ($CapturePath -and (Test-Path -LiteralPath $CapturePath)) {
        $bytes = [IO.File]::ReadAllBytes($CapturePath)
        $w = 0; $h = 0
        if ($bytes.Length -ge 26 -and $bytes[0] -eq 0x42 -and $bytes[1] -eq 0x4D) {
            $w = [BitConverter]::ToInt32($bytes, 18)
            $h = [Math]::Abs([BitConverter]::ToInt32($bytes, 22))
        }
        $captureInfo = [ordered]@{
            name = $Name
            path = $CapturePath
            bytes = $bytes.Length
            width = $w
            height = $h
            sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant()
        }
        $script:captures.Add($captureInfo)
    }
    return [ordered]@{ res = $res; json = $json; capture = $captureInfo }
}

Push-Location $root
try {
    New-Item -ItemType Directory -Force -Path $workDir, $vbHome | Out-Null
    $env:VBUILDER_HOME = $vbHome
    $projectPath = Join-Path $workDir 'journey.vproject'
    $scenePath = Join-Path $workDir 'scenes/main.vbuilder'
    $distDir = Join-Path $workDir 'dist'
    $prefsPath = Join-Path $vbHome 'preferences.json'

    Write-Host "=== [1/5] empty profile + first-run onboarding (CLI) ==="
    $emptyStart = Invoke-CliJson @('studio','resolve','--key','W','--json')
    $e = $emptyStart.json
    [void](Add-Check 'empty profile has no preferences.json' (!(Test-Path -LiteralPath $prefsPath)))
    [void](Add-Check 'empty profile resolves to zh-CN / vbuilder, not configured' (
        $emptyStart.res.rc -eq 0 -and $null -ne $e -and $e.ok -eq $true -and $e.configured -eq $false -and
        $e.language -eq 'zh-CN' -and $e.keymap -eq 'vbuilder' -and $e.action -eq 'move'
    ) ("rc=$($emptyStart.res.rc) language=$($e.language) keymap=$($e.keymap) configured=$($e.configured)"))

    $sessionOnboarding = Invoke-CliJson @('studio','resolve','--lang','en','--keymap','blender','--key','G','--label','Layout','--json')
    $so = $sessionOnboarding.json
    [void](Add-Check 'English + Blender onboarding resolves Move (G) session-only' (
        $sessionOnboarding.res.rc -eq 0 -and $so.configured -eq $false -and $so.language -eq 'en' -and
        $so.keymap -eq 'blender' -and $so.action -eq 'move' -and $so.label -eq 'Layout' -and
        @($so.keymaps).Count -eq 7
    ) ("configured=$($so.configured) keymaps=$(@($so.keymaps).Count) action=$($so.action)"))
    [void](Add-Check 'session-only onboarding does not create preferences.json' (!(Test-Path -LiteralPath $prefsPath)))

    $use = Invoke-CliJson @('studio','use','--lang','en','--keymap','blender','--json')
    $useDoc = $use.json
    [void](Add-Check 'studio use persists English + Blender' (
        $use.res.rc -eq 0 -and $useDoc.ok -eq $true -and $useDoc.configured -eq $true -and
        $useDoc.language -eq 'en' -and $useDoc.keymap -eq 'blender' -and (Test-Path -LiteralPath $prefsPath)
    ) ("configured=$($useDoc.configured) language=$($useDoc.language) keymap=$($useDoc.keymap)"))
    $savedPrefs = Get-Content -Raw -LiteralPath $prefsPath | ConvertFrom-Json -AsHashtable
    [void](Add-Check 'preferences.json stores en + blender' (
        $savedPrefs.schema -eq 'vbuilder.preferences/1' -and $savedPrefs.language -eq 'en' -and $savedPrefs.keymap -eq 'blender'
    ) ("schema=$($savedPrefs.schema) language=$($savedPrefs.language) keymap=$($savedPrefs.keymap)"))

    $persisted = Invoke-CliJson @('studio','resolve','--key','G','--label','Layout','--json')
    $pdoc = $persisted.json
    [void](Add-Check 'reloaded English profile resolves G to Move' (
        $persisted.res.rc -eq 0 -and $pdoc.configured -eq $true -and $pdoc.language -eq 'en' -and
        $pdoc.keymap -eq 'blender' -and $pdoc.action -eq 'move' -and $pdoc.label -eq 'Layout'
    ) ("action=$($pdoc.action) label=$($pdoc.label)"))

    Write-Host "=== [2/5] create project, GUI first-run captures ==="
    $init = Invoke-CliJson @('project','init',$projectPath,'--name','English Journey','--json')
    $initDoc = $init.json
    [void](Add-Check 'project init creates starter project' (
        $init.res.rc -eq 0 -and $initDoc.ok -eq $true -and $initDoc.name -eq 'English Journey' -and
        (Test-Path -LiteralPath $projectPath) -and (Test-Path -LiteralPath $scenePath) -and
        (Test-Path -LiteralPath (Join-Path $workDir 'models/prop.vbuilder')) -and
        @($initDoc.files) -contains 'scenes/main.vbuilder'
    ) ("dir=$($initDoc.dir) files=$(@($initDoc.files).Count)"))

    $check0 = Invoke-CliJson @('project','check',$projectPath,'--json')
    $c0 = $check0.json
    [void](Add-Check 'project check passes before edits' (
        $check0.res.rc -eq 0 -and $c0.ok -eq $true -and $c0.passed -eq 2 -and $c0.failed -eq 0
    ) ("passed=$($c0.passed) failed=$($c0.failed)"))

    $guiHomeEmpty = Join-Path $workDir 'gui-home-empty'
    $guiHomeSkip = Join-Path $workDir 'gui-home-skip'
    $guiOnboardingPath = Join-Path $workDir 'onboarding-preferences.bmp'
    $guiSkipPath = Join-Path $workDir 'onboarding-capture-skip.bmp'
    $guiOnboarding = $null
    $guiSkip = $null
    if (!$SkipGui) {
        $guiOnboarding = Invoke-GuiCapture -Name 'onboarding-preferences' -HomeOverride $guiHomeEmpty -CapturePath $guiOnboardingPath -GuiArgs @(
            '--lang','en','--keymap','blender','--preferences','--capture',$guiOnboardingPath,'--capture-delay',"$CaptureDelay",'--json'
        )
        $go = $guiOnboarding.json
        [void](Add-Check 'native GUI first-run Preferences renders in English' (
            $guiOnboarding.res.rc -eq 0 -and $null -ne $go -and $go.ok -eq $true -and
            $go.preferences -eq $true -and $go.language -eq 'en' -and $go.keymap -eq 'blender' -and
            $null -ne $guiOnboarding.capture -and $guiOnboarding.capture.bytes -gt 10000 -and
            $guiOnboarding.capture.width -gt 0 -and $guiOnboarding.capture.height -gt 0
        ) ("rc=$($guiOnboarding.res.rc) preferences=$($go.preferences) backend=$($go.backend) bmp=$($guiOnboarding.capture.width)x$($guiOnboarding.capture.height) bytes=$($guiOnboarding.capture.bytes)"))
        [void](Add-Check 'onboarding capture does not write preferences.json' (
            !(Test-Path -LiteralPath (Join-Path $guiHomeEmpty 'preferences.json'))
        ))
        $guiSkip = Invoke-GuiCapture -Name 'empty-profile-capture-without-preferences' -HomeOverride $guiHomeSkip -CapturePath $guiSkipPath -GuiArgs @(
            '--lang','en','--keymap','blender','--capture',$guiSkipPath,'--capture-delay',"$CaptureDelay",'--json'
        )
        $gs = $guiSkip.json
        [void](Add-Check 'capture mode on empty profile skips onboarding without --preferences (documented finding)' (
            $guiSkip.res.rc -eq 0 -and $null -ne $gs -and $gs.ok -eq $true -and $gs.preferences -eq $false -and
            $null -ne $guiSkip.capture
        ) ("preferences=$($gs.preferences) (expected false in capture mode)"))
    } else {
        [void](Add-Check 'native GUI captures skipped by -SkipGui' $true 'skipped by caller request')
        $script:limits.Add('Native GUI captures were skipped with -SkipGui.')
    }

    $guiBaselinePath = Join-Path $workDir 'project-baseline.bmp'
    if (!$SkipGui) {
        $guiBaseline = Invoke-GuiCapture -Name 'project-baseline' -CapturePath $guiBaselinePath -GuiArgs @(
            $projectPath,'--select','plate','--capture',$guiBaselinePath,'--capture-delay',"$CaptureDelay",'--json'
        )
        $gb = $guiBaseline.json
        [void](Add-Check 'native GUI opens project with persisted English profile' (
            $guiBaseline.res.rc -eq 0 -and $null -ne $gb -and $gb.ok -eq $true -and $gb.parts -eq 4 -and
            $gb.language -eq 'en' -and $gb.keymap -eq 'blender' -and $gb.preferences -eq $false -and
            $gb.workspace -eq 'Layout' -and $gb.shading -eq 'studio' -and $gb.tool -eq 'select' -and
            $null -ne $guiBaseline.capture -and $guiBaseline.capture.bytes -gt 10000
        ) ("rc=$($guiBaseline.res.rc) parts=$($gb.parts) lang=$($gb.language) keymap=$($gb.keymap) backend=$($gb.backend)"))
    }

    Write-Host "=== [3/5] modify + save + check + export (shipped CLI) ==="
    $sceneText = [IO.File]::ReadAllText($scenePath)
    $oldLine = 'part "plate" = box(width=120, depth=80, height=8) |> place_z0(z=0) |> material("plastic", color="#2c4f8c", roughness=0.5)'
    $newLine = $oldLine + "`n    |> translate(dx=12)`n    |> material(`"brass`")"
    $edited = $sceneText.Contains($oldLine)
    if ($edited) {
        $sceneText = $sceneText.Replace($oldLine, $newLine)
        [IO.File]::WriteAllText($scenePath, $sceneText, [Text.UTF8Encoding]::new($false))
    }
    [void](Add-Check 'edit plate geometry + material in project scene source' (
        $edited -and ([IO.File]::ReadAllText($scenePath)).Contains('translate(dx=12)') -and
        ([IO.File]::ReadAllText($scenePath)).Contains('material("brass")')
    ) 'plate translated +12 on X and material switched to brass')

    $verify = Invoke-CliJson @('verify',$scenePath,'--scene','--json')
    $v = $verify.json
    [void](Add-Check 'verify passes on edited scene' (
        $verify.res.rc -eq 0 -and $null -ne $v -and $v.ok -eq $true -and $v.schema -eq 'vbuilder.verify/1' -and
        @($v.parts.Keys).Count -eq 4
    ) ("schema=$($v.schema) parts=$(@($v.parts.Keys).Count) checks=$(@($v.checks).Count)"))

    $check1 = Invoke-CliJson @('project','check',$projectPath,'--json')
    $c1 = $check1.json
    [void](Add-Check 'project check passes after edits' (
        $check1.res.rc -eq 0 -and $c1.ok -eq $true -and $c1.passed -eq 2 -and $c1.failed -eq 0
    ) ("passed=$($c1.passed) failed=$($c1.failed)"))

    $build = Invoke-CliJson @('project','build',$projectPath,'--out',$distDir,'--size','160x120','--json')
    $b = $build.json
    $mainGlb = Join-Path $distDir 'main.glb'
    $mainPng = Join-Path $distDir 'main.png'
    [void](Add-Check 'project build exports scene + prop with previews' (
        $build.res.rc -eq 0 -and $b.ok -eq $true -and $b.built -eq 2 -and $b.exported -eq 2 -and
        $b.artifact_count -eq 4 -and $b.delivery_audit.ok -eq $true -and
        (Test-Path -LiteralPath $mainGlb) -and (Test-Path -LiteralPath $mainPng) -and
        (Test-Path -LiteralPath (Join-Path $distDir 'prop.glb'))
    ) ("built=$($b.built) exported=$($b.exported) artifacts=$($b.artifact_count)"))
    $pngBytes = [IO.File]::ReadAllBytes($mainPng)
    [void](Add-Check 'preview PNG is valid' (
        $pngBytes.Length -gt 1000 -and $pngBytes[0] -eq 0x89 -and $pngBytes[1] -eq 0x50 -and
        $pngBytes[2] -eq 0x4E -and $pngBytes[3] -eq 0x47
    ) ("bytes=$($pngBytes.Length)"))

    $inspect = Invoke-CliJson @('inspect',$mainGlb,'--json')
    $ins = $inspect.json
    $plate = $ins.parts.plate
    [void](Add-Check 'exported GLB preserves geometry + brass material' (
        $inspect.res.rc -eq 0 -and $ins.ok -eq $true -and $ins.all_watertight -eq $true -and
        @($ins.parts.Keys).Count -eq 4 -and $plate.material -eq 'brass' -and
        [Math]::Abs([double]$plate.bbox_min[0] - (-48.0)) -lt 0.05
    ) ("parts=$(@($ins.parts.Keys).Count) plate.material=$($plate.material) plate.bbox_min.x=$($plate.bbox_min[0])"))

    $status = Invoke-CliJson @('project','status',$projectPath,'--json')
    $st = $status.json
    [void](Add-Check 'reopen/status sees active scene and project identity' (
        $status.res.rc -eq 0 -and $st.ok -eq $true -and $st.project -eq 'English Journey' -and
        $st.activeScene -eq 'scenes/main.vbuilder' -and $st.manifest_sha256.Length -eq 64
    ) ("activeScene=$($st.activeScene) next=$($st.next)"))

    Write-Host "=== [4/5] native GUI final state captures ==="
    $guiFinalPath = Join-Path $workDir 'journey-final-move.bmp'
    $guiGamePath = Join-Path $workDir 'game-export-tab.bmp'
    if (!$SkipGui) {
        $guiFinal = Invoke-GuiCapture -Name 'journey-final-move' -CapturePath $guiFinalPath -GuiArgs @(
            $projectPath,'--select','plate','--tool','move','--tab','1','--capture',$guiFinalPath,'--capture-delay',"$CaptureDelay",'--json'
        )
        $gf = $guiFinal.json
        $baselineCapture = $script:captures | Where-Object { $_.name -eq 'project-baseline' } | Select-Object -First 1
        $visualChanged = ($null -ne $baselineCapture -and $null -ne $guiFinal.capture -and
            $guiFinal.capture.sha256 -ne $baselineCapture.sha256)
        [void](Add-Check 'native GUI reopens edited project with Move tool + final geometry/material' (
            $guiFinal.res.rc -eq 0 -and $null -ne $gf -and $gf.ok -eq $true -and $gf.parts -eq 4 -and
            $gf.tool -eq 'move' -and $gf.language -eq 'en' -and $gf.keymap -eq 'blender' -and
            $gf.workspace -eq 'Layout' -and $null -ne $guiFinal.capture -and
            $guiFinal.capture.bytes -gt 10000 -and $visualChanged
        ) ("rc=$($guiFinal.res.rc) tool=$($gf.tool) parts=$($gf.parts) visualChanged=$visualChanged"))

        $guiGame = Invoke-GuiCapture -Name 'game-export-tab' -CapturePath $guiGamePath -GuiArgs @(
            $projectPath,'--tab','5','--capture',$guiGamePath,'--capture-delay',"$CaptureDelay",'--json'
        )
        $gg = $guiGame.json
        [void](Add-Check 'native GUI Game export tab capture' (
            $guiGame.res.rc -eq 0 -and $null -ne $gg -and $gg.ok -eq $true -and $gg.parts -eq 4 -and
            $null -ne $guiGame.capture -and $guiGame.capture.bytes -gt 10000
        ) ("rc=$($guiGame.res.rc) parts=$($gg.parts) bytes=$($guiGame.capture.bytes)"))
    }

    Write-Host "=== [5/5] record findings + report ==="
    $skipEvidence = if ($guiSkip -and $guiSkip.json) { "preferences=$($guiSkip.json.preferences)" } else { 'not run (-SkipGui)' }
    $prefsEvidence = if ($guiOnboarding -and $guiOnboarding.json) { "preferences=$($guiOnboarding.json.preferences)" } else { 'not run (-SkipGui)' }
    $script:findings.Add([ordered]@{
        category = 'undiscoverable'
        area = 'first-run onboarding'
        detail = 'An empty profile defaults to zh-CN; reaching English requires the unlabeled < or > arrow beside Language (or cycling with Tab). The English label only becomes visible after switching.'
        evidence = "empty-profile studio resolve reported language=$($emptyStart.json.language) keymap=$($emptyStart.json.keymap) configured=$($emptyStart.json.configured); StudioUi.preferences_box renders the language title between '<' and '>' buttons and tests/desktop_journey.test.wang asserts the Chinese-first default."
    })
    $script:findings.Add([ordered]@{
        category = 'blocker'
        area = 'automated native onboarding capture'
        detail = 'GuiApp opens the first-run Preferences dialog only when capture == ""; a capture run on an empty profile skips onboarding unless --preferences is passed.'
        evidence = "empty-profile capture without --preferences: $skipEvidence; capture with --preferences: $prefsEvidence."
    })
    $script:findings.Add([ordered]@{
        category = 'misclick'
        area = 'header action bar'
        detail = 'New/Open/Save/Export GLB are 6-9 px apart at 1280x840; a quick click near Save or Export GLB can hit the neighboring action, and success is only shown in the footer status.'
        evidence = 'StudioUi.header geometry at w=1280: New x=970..1022, Open 1028..1088 (6 px gap), Save 1094..1154 (6 px gap), Export GLB 1163..1266 (9 px gap); pointer journeys click these coordinates in tests/desktop_journey.test.wang.'
    })
    $script:findings.Add([ordered]@{
        category = 'undiscoverable'
        area = 'export destinations'
        detail = 'Header Export GLB writes <scene>.glb only, while Game tab Export + manifest writes <scene>.blackengine.glb plus <scene>.blackengine.glb.asset.json. The two export paths are not explained side by side.'
        evidence = 'tests/desktop_journey.test.wang asserts both main.glb (header Export GLB) and main.blackengine.glb + .asset.json (Game tab Export + manifest).'
    })
    $script:limits.Add('Reopening a saved project resets transient selection to -1 and clears undo/redo history; the Wang test asserts this and re-selects the part through the outliner.')
    $script:limits.Add('tests/desktop_journey.test.wang drives StudioUi draw/pointer/shortcut plus EditorState, Project/ProjectFile, Render and Formats headlessly; it does not drive the native D3D12/Metal window event loop.')
    $script:limits.Add('Native interaction is verified by real GUI captures and isolated preferences, not by synthetic mouse input inside the native window.')
    $script:limits.Add('This acceptance uses the already-built shipped binaries; it does not rebuild, install, sign or test on a clean machine.')

    $script:artifacts = [ordered]@{
        workdir = $workDir
        vbuilder_home = $vbHome
        project = $projectPath
        scene = $scenePath
        dist = $distDir
        main_glb = $mainGlb
        main_png = $mainPng
        preferences = $prefsPath
    }

    $ok = ($script:failed -eq 0)
    $reportDoc = [ordered]@{
        schema = 'vbuilder.desktop-journey.report/1'
        ok = $ok
        platform = $(if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'other' })
        os = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        started_at = $script:started.ToString('o')
        duration_ms = [int64]([DateTimeOffset]::UtcNow - $script:started).TotalMilliseconds
        binaries = [ordered]@{
            cli = $script:cli
            gui = $(if ($SkipGui) { '' } else { $script:gui })
            gui_skipped = [bool]$SkipGui
        }
        workdir = $workDir
        vbuilder_home = $vbHome
        passed = $script:passed
        failed = $script:failed
        checks = $script:checks.ToArray()
        captures = $script:captures.ToArray()
        outputs = $script:artifacts
        findings = $script:findings.ToArray()
        limits = $script:limits.ToArray()
    }
    $reportDir = Split-Path -Parent $script:reportPath
    if ($reportDir) { New-Item -ItemType Directory -Force -Path $reportDir | Out-Null }
    $reportDoc | ConvertTo-Json -Depth 20 | Set-Content -Encoding utf8NoBOM -LiteralPath $script:reportPath
    $summary = [ordered]@{
        ok = $ok
        schema = 'vbuilder.desktop-journey.report/1'
        passed = $script:passed
        failed = $script:failed
        checks = $script:checks.Count
        captures = $script:captures.Count
        findings = $script:findings.Count
        report = $script:reportPath
        artifacts = $workDir
    } | ConvertTo-Json -Compress
    Write-Host $summary
    if (!$ok) { exit 1 }
} catch {
    [void](Add-Check 'acceptance run completed' $false $_.Exception.Message)
    $errDoc = [ordered]@{
        schema = 'vbuilder.desktop-journey.report/1'
        ok = $false
        platform = $(if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'macos' } else { 'other' })
        started_at = $script:started.ToString('o')
        duration_ms = [int64]([DateTimeOffset]::UtcNow - $script:started).TotalMilliseconds
        binaries = [ordered]@{ cli = $script:cli; gui = $script:gui; gui_skipped = [bool]$SkipGui }
        workdir = $workDir
        vbuilder_home = $vbHome
        passed = $script:passed
        failed = $script:failed
        checks = $script:checks.ToArray()
        captures = $script:captures.ToArray()
        outputs = $script:artifacts
        findings = $script:findings.ToArray()
        limits = $script:limits.ToArray()
        error = $_.Exception.Message
    }
    $reportDir = Split-Path -Parent $script:reportPath
    if ($reportDir) { New-Item -ItemType Directory -Force -Path $reportDir | Out-Null }
    $errDoc | ConvertTo-Json -Depth 20 | Set-Content -Encoding utf8NoBOM -LiteralPath $script:reportPath
    Write-Output ($errDoc | ConvertTo-Json -Depth 12 -Compress)
    exit 1
} finally {
    $env:VBUILDER_HOME = $previousHome
    Pop-Location
}
} finally { $env:CWANG = $previousWangMode }
