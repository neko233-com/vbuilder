#requires -Version 7.0
# Invoked by engine-fixture-report.ps1 in a separate process for a reviewed GLB.
# Build only the consumer and its engine modules, never the sibling checkout.
[CmdletBinding()]
param([switch]$ImportOnly,[switch]$Masks)
$ErrorActionPreference = 'Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile $(if ($ImportOnly) { "Surface" } else { "Application" })
. "$PSScriptRoot/engine-fixture-adapter.ps1"
Write-Host "BlackEngine consumer CWANG=$env:CWANG (import only: $ImportOnly, masks: $Masks)"
if (!$env:VBUILDER_FIXTURE_NONCE -or $env:VBUILDER_FIXTURE_ENGINE -ne 'blackengine' -or
    !$env:VBUILDER_FIXTURE_WORK -or !$env:VBUILDER_FIXTURE_ASSET) {
    throw 'Use engine-fixture-report.ps1 -ReviewedFixture.'
}
$repo = Split-Path -Parent $PSScriptRoot
$work = (Resolve-Path -LiteralPath $env:VBUILDER_FIXTURE_WORK).Path
$inside = [IO.Path]::GetRelativePath((Join-Path $repo 'build'),$work)
if ([IO.Path]::IsPathRooted($inside) -or $inside -eq '.' -or $inside -match '^\.\.([\\/]|$)') {
    throw 'BlackEngine staging must stay in build/.'
}
$segment = $repo
foreach ($part in (@('build') + ($inside -split '[\\/]'))) {
    $segment = Join-Path $segment $part
    if ((Get-Item -LiteralPath $segment).Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
        throw 'Refusing a linked BlackEngine work directory.'
    }
}
$engine = $env:VBUILDER_ENGINE_ROOT
if (!$engine -or !(Test-Path -LiteralPath (Join-Path $engine 'src/render/Skin.wang') -PathType Leaf)) {
    Write-EngineEvidence -Reason 'BlackEngine source checkout unavailable.'
    return
}
$engine = (Resolve-Path -LiteralPath $engine).Path
$ext = if ($IsWindows) { '.exe' } else { '' }
$wang = & "$PSScriptRoot/resolve-wang.ps1"
$asset = (Resolve-Path -LiteralPath $env:VBUILDER_FIXTURE_ASSET).Path
$env:WANG_HOME = Join-Path $work 'wang-home'
$modules = @('packages/wang-gltf/src/lib.wang','src/physics/StaticSweep.wang','src/physics/Physics3d.wang')
$metalPlayer = $IsMacOS -and !$ImportOnly
if ($metalPlayer) {
    $modules += 'src/graphics/MetalPages.wang','src/graphics/GeometryPages.wang','src/graphics/PageAssets.wang',
                'src/runtime/DesktopFrame.wang','src/runtime/ExecutionPlan.wang'
}
foreach ($name in 'Bmath','Scene','Image','Png','Deflate','Texture','TextureAstc','TextureAstcColor',
                  'TextureAstcWeights','TextureBc','TextureBc7','TextureEtc2') { $modules += "src/core/$name.wang" }
foreach ($name in 'Pipeline','Skin','Shade','Raster','Shadow','Post') { $modules += "src/render/$name.wang" }
foreach ($name in 'GpuScene','Device','Vulkan') { $modules += "src/graphics/$name.wang" }
foreach ($rel in 'src/core/TextureBc7Tables.wang','src/render/AutoGi.wang','src/graphics/DesktopGL.wang') {
    if (Test-Path -LiteralPath (Join-Path $engine $rel) -PathType Leaf) { $modules += $rel }
}

# Legacy upstream modules can build and run in pure AOT but still fail the
# single-owner checker. Reject driver errors, tool failures, and diagnostics
# outside the actually staged upstream sources. Preserve the full failed check.
function Get-ExternalDiagnostics([string]$Check, [int]$Code) {
    $errors = [regex]::Matches($Check, '(?m)^error:')
    if ($Code -eq 0 -and !$errors.Count -and $Check -match 'ownership: ok \(single-owner model\)') { return 0 }
    $summary = [regex]::Match($Check, '(?m)^ownership check failed: (\d+) violation\(s\)')
    $known = [regex]::Matches($Check, '(?m)^error: \[E_(?:BORROW_WRITE|BORROW_ESCAPE|MOVE_USE)\][^\n]*\n[ \t]+--> (.+\.wang):\d+:\d+\r?$')
    if ($Code -ne 1 -or $Check -notmatch '(?m)^ok: \d+ module' -or !$summary.Success -or !$known.Count -or
        $known.Count -ne $errors.Count -or $known.Count -ne [int]$summary.Groups[1].Value) {
        throw 'BlackEngine checker failed or returned an unknown diagnostic. See check.log.'
    }
    foreach ($diagnostic in $known) {
        $src = $diagnostic.Groups[1].Value
        if ($src -in @('<wang-stdlib>/baseenc.wang','<wang-stdlib>/stopwatch.wang')) { continue }
        $rel = [IO.Path]::GetRelativePath($work,$src) -replace '\\','/'
        if ($rel -notin $modules) { throw "Ownership diagnostic outside BlackEngine: $rel. See check.log." }
    }
    Write-Warning "wang check failed: $($known.Count) upstream ownership diagnostics. Testing execution separately; see check.log."
    return $known.Count
}

Push-Location -LiteralPath $work
try {
    # Do not allow output files or a compiler cache from an earlier adapter run.
    foreach ($file in 'reference','walk-reference.bin','engine-poses.bin','gpu-masks.json','masks','human_180.vbuilder','driver','src','packages','wang.toml','wang-home','bin','input.glb','import.json','metrics.json','cpu.png','frame.png') {
        if (Test-Path -LiteralPath $file) { throw "Expected a fresh engine work directory; found $file" }
    }
    $hashes = [ordered]@{}
    # Construct the reference directly from authored geometry, independent of
    # the GLB writer and the BlackEngine runtime. Run it in the isolated work dir.
    Push-Location -LiteralPath $repo
    try {
        foreach ($file in 'guard.glb','guard-reference.bin','guard-engine.bin','meridian.json','court.glb','court-reference.bin','court-reference.json','court-engine.bin') {
            if (Test-Path -LiteralPath (Join-Path $work $file)) { throw "Stale fixture $file" }
        }
        $hashes['integration/CourtReference.wang'] = (Get-FileHash 'integration/CourtReference.wang').Hash.ToLowerInvariant()
        if ($ImportOnly -or $metalPlayer) { Copy-Item -LiteralPath 'examples/levels/meridian.json' -Destination $work }
        $hashes['integration/GearReference.wang'] = (Get-FileHash 'integration/GearReference.wang').Hash.ToLowerInvariant()
        $source = 'integration/WalkReference.wang'
        $hashes[$source] = (Get-FileHash -LiteralPath $source).Hash.ToLowerInvariant()
        Copy-Item -LiteralPath 'examples/characters/human_180.vbuilder' -Destination $work
        $referenceCheck = & $wang check $source 2>&1 | Out-String
        if ($LASTEXITCODE -or $referenceCheck -notmatch 'ownership: ok \(single-owner model\)') { throw $referenceCheck }
        & $wang build-bin $source --backend native --no-plugins -o (Join-Path $work 'reference') 2>&1 |
            Set-Content -LiteralPath (Join-Path $work 'reference-build.log') -Encoding utf8
        if ($LASTEXITCODE) { throw 'Editor pose reference build failed. See reference-build.log.' }
        if ($Masks) {
            $probe='integration/BlackEngineMasks.wang'
            foreach ($file in $probe,'src/StockMask.wang') {
                $hashes[$file]=(Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
            }
            $checkMasks=& $wang check $probe 2>&1 | Out-String
            if ($LASTEXITCODE -or $checkMasks -notmatch 'ownership: ok \(single-owner model\)') { throw $checkMasks }
            & $wang build-bin $probe --backend native --no-plugins -o (Join-Path $work 'masks') 2>&1 |
                Set-Content -LiteralPath (Join-Path $work 'masks-build.log') -Encoding utf8
            if ($LASTEXITCODE) { throw 'GPU mask build failed. See masks-build.log.' }
        }
    } finally { Pop-Location }
    & (Join-Path $work "reference/vbuilder$ext")
    if ($LASTEXITCODE -or (Get-Item -LiteralPath 'walk-reference.bin').Length -ne 1015988) { throw 'Missing editor walk reference.' }
    foreach ($file in 'human_180.vbuilder','walk-reference.bin','guard.glb','guard-reference.bin',"reference/vbuilder$ext") {
        $hashes[$file] = (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
    }
    if ($ImportOnly -or $metalPlayer) {
        foreach ($file in 'meridian.json','court.glb','court-reference.bin','court-reference.json') {
            $hashes[$file] = (Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
        }
    }
    foreach ($rel in $modules) {
        $src = Join-Path $engine $rel
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $rel) | Out-Null
        Copy-Item -LiteralPath $src -Destination $rel
        $hashes[$rel] = (Get-FileHash -LiteralPath $rel).Hash.ToLowerInvariant()
    }
    $staged=@($modules | ForEach-Object { Join-Path $work $_ })
    & "$PSScriptRoot/stage-imports.ps1" -WangExe $wang -EngineFiles $staged
    foreach ($rel in $modules) { $hashes["compiled/$rel"]=(Get-FileHash -LiteralPath $rel).Hash.ToLowerInvariant() }
    New-Item -ItemType Directory -Path driver | Out-Null
    $driver = if ($ImportOnly) { 'driver/BlackEngineImport.wang' } else { 'driver/BlackEngineRuntime.wang' }
    if ($metalPlayer) {
        $driver='driver/BlackEngineMetal.wang'
        $savedHome=$env:WANG_HOME
        try {
            $env:WANG_HOME=Join-Path $repo 'build/wang-home'
            & "$PSScriptRoot/stage-imports.ps1" -WangExe $wang
        } finally { $env:WANG_HOME=$savedHome }
        Copy-Item -LiteralPath (Join-Path $repo 'build/gui-source/VBuilderPen.wang') -Destination driver
        Copy-Item -LiteralPath (Join-Path $repo 'build/gui-source/metal_host.wang') -Destination driver
        Copy-Item -LiteralPath (Join-Path $repo 'integration/BlackEngineMetal.wang') -Destination driver
        foreach ($file in $driver,'driver/metal_host.wang','driver/VBuilderPen.wang') {
            $hashes[$file]=(Get-FileHash -LiteralPath $file).Hash.ToLowerInvariant()
        }
        $hashes['vbuilder/wang.lock']=(Get-FileHash -LiteralPath (Join-Path $repo 'wang.lock')).Hash.ToLowerInvariant()
    }
    foreach ($entry in 'CourtPhysics.wang','CourtFrames.wang','BlackEngineImport.wang','BlackEngineRuntime.wang','BlackEngineRuntimeFrame.wang') {
        Copy-Item -LiteralPath (Join-Path $repo "integration/$entry") -Destination driver
        $hashes["driver/$entry"] = (Get-FileHash -LiteralPath "driver/$entry").Hash.ToLowerInvariant()
    }
    $hashes | ConvertTo-Json | Set-Content -LiteralPath 'sources.json' -Encoding utf8
    @('[package]','name = "befixture"','version = "0.1.0"',('entry = "'+$driver+'"')) |
        Set-Content -LiteralPath 'wang.toml' -Encoding utf8
    Copy-Item -LiteralPath $asset -Destination 'input.glb'
    $check = & $wang check $driver 2>&1 | Out-String
    $checkCode = $LASTEXITCODE
    $check | Set-Content -LiteralPath 'check.log' -Encoding utf8
    $diagnostics = Get-ExternalDiagnostics $check $checkCode
    & $wang build-bin $driver --backend native --no-plugins -o bin 2>&1 |
        Set-Content -LiteralPath 'build.log' -Encoding utf8
    if ($LASTEXITCODE -or (Get-Content -Raw 'bin/wang.pack.json' | ConvertFrom-Json).target -ne 'bin-aot') {
        throw "BlackEngine consumer build failed: $(Get-Content -Raw 'build.log')"
    }
    $program = Join-Path $work "bin/befixture$ext"
    & $program 2>&1 | Set-Content -LiteralPath 'runtime.log' -Encoding utf8
    $rc = $LASTEXITCODE
    if (!(Test-Path -LiteralPath 'import.json')) { throw "BlackEngine import failed ($rc): $(Get-Content -Raw 'runtime.log')" }
    $result = if ($rc -or $ImportOnly) { 'import.json' } else { 'metrics.json' }
    $metrics = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json -AsHashtable
    if ($metrics.source_sha256 -ne (Get-FileHash -LiteralPath $asset).Hash -or $metrics.clip -cne 'walk' -or
        $metrics.bones -ne 21 -or $metrics.triangles -ne 1660 -or $metrics.moved_vertices -le 0 -or
        $metrics.pose_keys -ne 17 -or $metrics.pose_corners -ne 84660 -or $metrics.socket_corners -ne 31212 -or
        $null -eq $metrics.max_position_error_m -or $null -eq $metrics.max_socket_error_m -or
        $metrics.max_position_error_m -ge 0.00001 -or $metrics.max_socket_error_m -ge 0.00001 -or
        $metrics.materials -le 0 -or $metrics.height_m -lt 1.9 -or $metrics.height_m -gt 2.0 -or
        $metrics.unit_scale -ne 0.01 -or $metrics.root_path_m -le 0 -or $metrics.root_net_m -gt 0.0001) {
        throw 'BlackEngine read a different asset or the imported walk fixture changed geometry, rig or scale.'
    }
    if ($metrics.engine_poses_sha256 -ne (Get-FileHash 'engine-poses.bin').Hash) { throw 'Pose buffer checksum mismatch.' }
    if ($metrics.guard.source_sha256 -ne $hashes['guard.glb'] -or $metrics.guard.reference_sha256 -ne $hashes['guard-reference.bin'] -or
        $metrics.guard.engine_sha256 -ne (Get-FileHash 'guard-engine.bin').Hash -or $metrics.guard.pose_corners -ne 2016 -or
        $metrics.guard.morph_targets -ne 6 -or $metrics.guard.udim_seam_vertices -ne 8 -or
        $null -eq $metrics.guard.max_error_m -or $metrics.guard.max_error_m -ge 0.000001) {
        throw 'Mixed-weight bracer or shape animation mismatch.'
    }
    $metrics.sources_sha256 = (Get-FileHash -LiteralPath 'sources.json').Hash.ToLowerInvariant()
    $metrics.executable_sha256 = (Get-FileHash -LiteralPath $program).Hash.ToLowerInvariant()
    $metrics.ownership_ok = ($checkCode -eq 0)
    $metrics.upstream_ownership_diagnostics = $diagnostics
    $metrics.check_log_sha256 = (Get-FileHash -LiteralPath 'check.log').Hash.ToLowerInvariant()
    if ($ImportOnly -or $metalPlayer) {
        $frames=$metrics.court_frames
        if ($frames.backend -cne 'BlackEngine Pipeline.RenderOrtho CPU' -or $frames.samples.Count -ne 17 -or
            $frames.checked_pixels -ne 783360 -or $frames.unique -lt 12 -or $frames.visible -lt 90000 -or
            $frames.occluded -lt 35000 -or @($frames.samples.rgb_sha256 | Sort-Object -Unique).Count -ne $frames.unique) {
            throw 'Missing courtyard actor samples or inadequate occlusion.'
        }
        [long]$shown=0
        [long]$hidden=0
        for ($i=0;$i -lt 17;$i++) {
            $frame=$frames.samples[$i]
            if ($frame.step -ne $i -or [Math]::Abs($frame.x_m+2.4-0.3*$i) -gt 1e-6 -or
                $frame.rgb_sha256 -cnotmatch '^[a-f0-9]{64}$' -or $frame.visible -le 0 -or $frame.occluded -lt 0 -or
                ($i%8 -eq 0 -and ($frame.visible -lt 7000 -or $frame.occluded -ne 0)) -or
                ($i%8 -eq 4 -and ($frame.visible -gt 1000 -or $frame.occluded -lt 7000))) {
                throw "Unexpected terrace or pillar visibility at step $i."
            }
            $shown+=$frame.visible
            $hidden+=$frame.occluded
        }
        if ($shown -ne $frames.visible -or $hidden -ne $frames.occluded) { throw 'Invalid actor coverage totals.' }
        $court=$metrics.court
        $p=$court.physics
        if ($p.bodies -ne 1007 -or $p.reachable -ne 27 -or $p.floor_rays -ne 98 -or $p.treads -ne 36 -or
            $null -eq $p.max_floor_error_m -or $p.max_floor_error_m -gt 0.00001 -or
            $p.landing_rays -ne 20 -or $p.sweeps -ne 202 -or $p.contacts -ne 32 -or $p.connected -ne 3 -or $p.open_edges -ne 7 -or $p.blocked -ne 4) {
            throw 'Meridian Court support, clearance or doorway classification mismatch.'
        }
        if ($court.source_sha256 -ne $hashes['court.glb'] -or $court.engine_sha256 -ne (Get-FileHash 'court-engine.bin').Hash -or
            $court.entities -ne 1277 -or $court.triangles -ne 23748 -or $court.collision_boxes -ne 1007 -or
            $court.stairs -ne 2 -or $court.doorways -ne 14 -or $court.walk_nodes -ne 27 -or $court.walk_links -ne 37 -or
            $null -eq $court.max_error_m -or $court.max_error_m -ge 0.00001) { throw 'Meridian Court geometry or metadata mismatch.' }
    }
    if ($ImportOnly) {
        if ($rc -or (Test-Path 'cpu.png') -or (Test-Path 'frame.png') -or (Test-Path 'metrics.json')) {
            throw 'Import-only execution failed or produced unexpected frame data.'
        }
        $reason='BlackEngine verified GLB import, CPU skin deformation, court physics and 17 CPU depth frames. GPU runtime remains unverified.'
        if ($Masks) {
            $maskProgram=Join-Path $work "masks/vbuilder$ext"
            & $maskProgram 2>&1 | Set-Content -LiteralPath 'masks.log' -Encoding utf8
            if ($LASTEXITCODE) { throw "GPU silhouette check failed: $(Get-Content -Raw 'masks.log')" }
            $mask=Get-Content -Raw 'gpu-masks.json' | ConvertFrom-Json -AsHashtable
            $wantedBackend=if ($IsMacOS) { 'Metal' } else { 'D3D12' }
            if ($mask.backend -cne $wantedBackend -or $mask.mode -cne 'offscreen_wgdl_v2' -or
                $mask.engine_sha256 -ne $metrics.engine_poses_sha256 -or $mask.engine_sha256 -ne (Get-FileHash 'engine-poses.bin').Hash -or
                $mask.guard.engine_sha256 -ne $metrics.guard.engine_sha256 -or $mask.guard.editor_sha256 -ne $hashes['guard-reference.bin'] -or
                $mask.guard.samples.Count -ne 21 -or $mask.guard.minimum_iou -lt 0.995 -or
                $mask.court.engine_sha256 -ne $court.engine_sha256 -or $mask.court.editor_sha256 -ne $hashes['court-reference.bin'] -or
                $mask.court.samples.Count -ne 3 -or $mask.court.minimum_iou -lt 0.995 -or
                @($mask.court.samples | Where-Object { $_.gpu_passes -lt 2 }).Count -gt 0 -or
                $mask.editor_sha256 -ne $hashes['walk-reference.bin'] -or $mask.samples.Count -ne 51 -or $mask.minimum_iou -lt 0.995) {
                throw 'GPU silhouette results do not match this import.'
            }
            $mask.executable_sha256=(Get-FileHash $maskProgram).Hash.ToLowerInvariant()
            $metrics.offscreen_masks=$mask
            $reason+=" VBuilder compared 51 walk, 21 bracer and 3 modular court $wantedBackend silhouette masks with the authoring reference."
        }
        Write-EngineEvidence -Imported -Metrics $metrics -EngineLog 'runtime.log' -Reason $reason
        return
    }
    if ($rc) {
        Write-EngineEvidence -Imported -Metrics $metrics -EngineLog 'runtime.log' -Reason "Imported and skinned; rendering failed ($rc)."
        throw "BlackEngine frame failed ($rc): $(Get-Content -Raw 'runtime.log')"
    }
    $proof = @{ Imported=$true; Metrics=$metrics; EngineLog='runtime.log'; CpuFrame='cpu.png' }
    if ($metalPlayer -and $metrics.runtime -eq $true) {
        if (!$metrics.device -or $metrics.renderer -cne 'BlackEngine MetalPages' -or $metrics.gpu_pixels -le 10000 -or
            $metrics.silhouette_iou -lt 0.98 -or $metrics.submitted_vertices -ne $metrics.triangles*3) {
            throw 'Incomplete Metal player readback.'
        }
        foreach ($key in 'walk_readbacks','guard_readbacks') {
            $rows=$metrics[$key]
            $walk=$key -eq 'walk_readbacks'
            $count=if ($walk) { 17 } else { 7 }
            $vertices=if ($walk) { 4980 } else { 288 }
            $unique=if ($walk) { 16 } else { 7 }
            if ($rows.Count -ne $count) { throw "Missing Metal pose for $key." }
            $hashesSeen=[Collections.Generic.HashSet[string]]::new()
            foreach ($row in $rows) {
                if ($row.vertices -ne $vertices -or $row.covered -le 10000 -or $row.covered -gt 614400 -or
                    !($row.iou -ge 0.98 -and $row.iou -le 1) -or $row.rgba_sha256 -cnotmatch '^[a-f0-9]{64}$') {
                    throw "Invalid Metal pose readback for $key."
                }
                [void]$hashesSeen.Add($row.rgba_sha256)
            }
            if ($hashesSeen.Count -ne $unique -or ($walk -and $rows[0].rgba_sha256 -cne $rows[-1].rgba_sha256)) {
                throw "Unexpected repeated poses or broken loop in $key."
            }
        }
        if ($metrics.court_readbacks.Count -ne 17) { throw 'Missing Metal courtyard poses.' }
        $overlap=0
        $combined=0
        $confirmed=0
        foreach ($i in 0..16) {
            $r=$metrics.court_readbacks[$i]
            $reference=$frames.samples[$i]
            if ($r.step -ne $i -or $r.interior_errors -ne 0 -or $r.submission_orders -ne 2 -or
                $r.mask_sha256 -cnotmatch '^[a-f0-9]{64}$' -or $r.confirmed_occluded -lt 0 -or
                $r.confirmed_occluded -gt $reference.occluded -or $r.intersection -le 0 -or
                $r.intersection -gt $reference.visible -or $r.intersection -gt $r.visible -or
                $r.union_pixels -ne ($reference.visible+$r.visible-$r.intersection) -or
                [math]::Abs($r.iou-$r.intersection/$r.union_pixels) -gt 1e-9) {
                throw "Invalid Metal courtyard visibility at step $i."
            }
            $overlap+=$r.intersection
            $combined+=$r.union_pixels
            $confirmed+=$r.confirmed_occluded
        }
        if ($overlap/$combined -lt 0.995 -or $confirmed -lt 0.98*$frames.occluded) {
            throw 'Insufficient agreement on the Metal courtyard path.'
        }
        Write-EngineEvidence @proof -Runtime -Backend 'metal' -Frame 'frame.png' -Reason 'BlackEngine MetalPages rendered 17 walk keys, seven bracer samples and both courtyard draw orders for 17 poses with engine CPU skinning.'
    } elseif ($metrics.runtime -eq $true) {
        Write-EngineEvidence @proof -Runtime -Backend 'vulkan' -Frame 'frame.png' -Reason 'BlackEngine Vulkan offscreen scene, CPU skinning; first-frame coverage only, not final PBR or interactive playback.'
    } else {
        Write-EngineEvidence @proof -Reason "Imported and skinned by BlackEngine; CPU reference only. $($metrics.reason)"
    }
} finally {
    Pop-Location
}
} finally { $env:CWANG = $previousWangMode }
