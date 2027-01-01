#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Character,
    [switch]$Preview,
    [ValidateSet('patrol','storm')][string]$Knit,
    [ValidateRange(0,10000)][int]$WindowFrames=0,
    [string]$EngineRoot='../BlackEngine',
    [string]$WangExe=$env:WANG_EXE,
    [ValidateSet('patrol','storm')][string]$Scene,
    [switch]$Play,
    [switch]$Compose,
    [string]$Cli
)
$ErrorActionPreference='Stop'
if ($Compose -and ($Scene -or $Knit -or $Play -or $Preview -or $WindowFrames)) {
    throw 'Run -Compose separately from the scene and garment tests'
}
if ($Scene -and $Knit) { throw 'Run -Scene separately from -Knit' }
if ($Play -and (!$Scene -or $Preview -or $WindowFrames)) {
    throw 'Use -Play with -Scene alone. Omit -Preview and -WindowFrames for interactive play.'
}
function Assert-WanxiParts([string]$Base) {
    $data=[IO.File]::ReadAllBytes("$Base.glb")
    $size=[BitConverter]::ToInt32($data,12)
    if ($size -lt 2 -or $size -gt $data.Length-20) { throw "Bad scene length for $Base" }
    $doc=[Text.Encoding]::UTF8.GetString($data,20,$size) | ConvertFrom-Json -AsHashtable -Depth 64
    $parts=Get-Content "$Base.parts.json" -Raw | ConvertFrom-Json -AsHashtable
    $ends=[Collections.Generic.Dictionary[string,long]]::new([StringComparer]::Ordinal)
    foreach ($part in ($parts.Values | Sort-Object first_triangle)) {
        $name=$part.mesh
        if (!$ends.ContainsKey($name)) { $ends[$name]=0 }
        if ($part.first_triangle -ne $ends[$name] -or $part.triangles -le 0) {
            throw "Invalid part range in $Base / $name"
        }
        $ends[$name]+=$part.triangles
    }
    foreach ($mesh in $doc.meshes) {
        $name=$mesh.name
        if (!$ends.ContainsKey($name) -or $mesh.primitives.Count -ne 1 -or
            $ends[$name]*3 -ne $doc.accessors[$mesh.primitives[0].indices].count) {
            throw "Part map disagrees with $Base / $name"
        }
        [void]$ends.Remove($name)
    }
    if ($ends.Count) { throw "Dangling part map entries for $Base" }
    Write-Host "$Base  $($parts.Count) parts / $($doc.meshes.Count) meshes"
}

$previous=$env:CWANG
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    if (!(($IsMacOS -and [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'Arm64') -or
          ($IsWindows -and [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'X64'))) {
        throw 'Wanxi requires macOS arm64 or Windows x64'
    }
    $w=& ./scripts/resolve-wang.ps1 -WangExe $WangExe
    $profileName=if ($Compose) { 'Core' } else { 'Application' }
    $env:CWANG=& ./scripts/wang-mode.ps1 -Profile $profileName
    $e=(Resolve-Path -LiteralPath $EngineRoot).Path
    $rev=git -C $e rev-parse HEAD
    if ($LASTEXITCODE) { throw 'Cannot identify BlackEngine checkout' }
    $d='build/wanxi-engine-'+[guid]::NewGuid().ToString('N')
    Write-Host "BlackEngine $rev  CWANG=$env:CWANG  $d"
    New-Item -Type Directory -Path "$d/packages/wang-gltf/src","$d/src/animation" | Out-Null
    Copy-Item "$e/packages/wang-gltf/src/*.wang" "$d/packages/wang-gltf/src"
    $animator="$e/packages/BlackEngine-Animator/src/Animator.wang"
    $water="$e/packages/BlackEngine-Water/src/Water.wang"
    if (!(Test-Path $animator)) { $animator="$e/src/animation/Animator.wang" }
    if (!(Test-Path $water)) { $water="$e/src/physics/Water.wang" }
    Copy-Item $animator,"$e/src/animation/SkeletalAnimator.wang","$e/src/animation/Locomotion.wang","$e/src/animation/LegIK.wang" "$d/src/animation"
    Copy-Item "$e/src/render/StockingMaterial.wang","$e/src/physics/KnitPull.wang" $d
    Copy-Item $water $d
    if ($Scene) { & ./scripts/stage-wanxi-host.ps1 -EngineRoot $e -Output $d | Out-Null }
    $inputs=@((Get-ChildItem $d -Recurse -Filter '*.wang').FullName)
    $hashes=@($inputs | ForEach-Object { [ordered]@{
        source=[IO.Path]::GetRelativePath((Resolve-Path $d).Path,$_)
        sha256=(Get-FileHash -LiteralPath $_).Hash
    } })
    & ./scripts/stage-imports.ps1 -WangExe $w -EngineFiles $inputs
    if ($LASTEXITCODE) { throw 'Engine imports failed' }
    if ($Compose) {
        $exe=if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
        if (!$Cli) { $Cli=if ($IsWindows) { './build/bin/vbuilder-cli.exe' } else { './build/bin/vbuilder-cli' } }
        $Cli=(Resolve-Path -LiteralPath $Cli).Path
        $actor="$Character/patrol.vproject"
        $recipe="$Character/patrol.performance.json"
        $take="$d/harbour.timeline.json"
        $asset="$d/harbour.glb"
        Copy-Item integration/TakeCheck.wang $d
        & $w check "$d/TakeCheck.wang"
        if ($LASTEXITCODE) { throw 'Playback ownership check failed' }
        & $w build-bin "$d/TakeCheck.wang" --backend native --no-plugins -o "$d/check"
        if ($LASTEXITCODE) { throw 'Playback AOT build failed' }
        & $Cli anim compose $actor $recipe -o $take --json > "$d/composition.json"
        if ($LASTEXITCODE) { throw "Composition failed. See $d/composition.json" }
        $mix=Get-Content "$d/composition.json" -Raw | ConvertFrom-Json
        if (!$mix.ok -or $mix.project_clips -ne 43 -or $mix.active_layers -ne 9 -or
            $mix.timeline_sha256 -ne (Get-FileHash $take).Hash -or
            $mix.bank_sha256 -ne (Get-FileHash "$Character/patrol.actions.json").Hash) {
            throw 'Unexpected action bank, layer count or output digest'
        }
        & $Cli timeline bake $take --model $actor -o $asset --json > "$d/export.json"
        if ($LASTEXITCODE) { throw "Timeline export failed. See $d/export.json" }
        & "$d/check/$exe" $asset $take > "$d/playback.json"
        if ($LASTEXITCODE) { throw "BlackEngine did not reproduce the take in $asset" }
        $result=Get-Content "$d/playback.json" -Raw | ConvertFrom-Json
        if (!$result.ok -or $result.joint_samples -ne 5365) { throw 'Incomplete animation playback' }
        [ordered]@{
            engine=$rev; sources=$hashes; wang=(& $w --version | Out-String).Trim()
            host=[Runtime.InteropServices.RuntimeInformation]::OSDescription; cwang=$env:CWANG
            driver=(Get-FileHash "$d/TakeCheck.wang").Hash; cli=(Get-FileHash $Cli).Hash
            recipe=(Get-FileHash $recipe).Hash; bank=$mix.bank_sha256; project_revision=$mix.project_revision
            timeline=$mix.timeline_sha256; glb=(Get-FileHash $asset).Hash
            receipt=(Get-FileHash "$d/playback.json").Hash
        } | ConvertTo-Json -Depth 5 | Set-Content "$d/run.json"
        Write-Output $d
        return
    }
    Copy-Item integration/WanxiRuntime.wang,integration/KnitFit.wang $d
    if ($Scene) {
        $Scene=$Scene.ToLowerInvariant()
        $mode=if ($Play) { 'play' } elseif ($Preview) { 'preview' } else { 'qa' }
        $base="$Character/$Scene"
        Assert-WanxiParts $base
        $modelHash=(Get-FileHash -LiteralPath "$base.glb").Hash
        $partsHash=(Get-FileHash -LiteralPath "$base.parts.json").Hash
        & ./scripts/stage-imports.ps1 -WangExe $w
        if ($LASTEXITCODE) { throw 'GUI imports failed' }
        Copy-Item integration/WanxiScene.wang,integration/WanxiHost.wang,integration/KnitChecks.wang,integration/Yard.wang,integration/PaletteSkin.wang $d
        $drivers=[ordered]@{}
        foreach ($file in 'WanxiScene','WanxiHost','WanxiRuntime','KnitFit','KnitChecks','Yard','PaletteSkin') {
            $drivers[$file]=(Get-FileHash -LiteralPath "$d/$file.wang").Hash
        }
        & $w check "$d/WanxiScene.wang"
        if ($LASTEXITCODE) { throw 'Scene ownership check failed' }
        & $w build-bin "$d/WanxiScene.wang" --backend native --no-plugins -o "$d/scene"
        if ($LASTEXITCODE) { throw 'Scene AOT build failed' }
        $exe=if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
        New-Item -Type Directory -Path "$d/frames" | Out-Null
        & "$d/scene/$exe" "$base.glb" "$d/frames" $Scene $mode $WindowFrames
        if ($LASTEXITCODE) { throw "Scene $mode failed for $Scene" }
        $receipt="$d/frames/$Scene.scene.json"
        $report=Get-Content -LiteralPath $receipt -Raw | ConvertFrom-Json
        if ($report.ok -isnot [bool] -or !$report.ok) { throw "Scene did not pass. See $receipt" }
        if ((Get-FileHash -LiteralPath "$base.glb").Hash -ne $modelHash -or
            (Get-FileHash -LiteralPath "$base.parts.json").Hash -ne $partsHash) {
            throw "Scene inputs changed during playback for $Scene"
        }
        [ordered]@{
            engine=$rev; sources=$hashes; models=[ordered]@{ $Scene=$modelHash }; parts=$partsHash
            wang=(& $w --version | Out-String).Trim(); cwang=$env:CWANG
            host=[Runtime.InteropServices.RuntimeInformation]::OSDescription
            scene=$Scene; mode=$mode; window_frames=$WindowFrames; drivers=$drivers
            receipt=(Get-FileHash -LiteralPath $receipt).Hash
        } | ConvertTo-Json -Depth 5 | Set-Content "$d/frames/run.json"
        Write-Output "$d/frames"
        return
    }
    if ($Knit) {
        if ($Preview) { throw 'Run -Knit separately from -Preview' }
        if ($WindowFrames -gt 0 -and $WindowFrames -lt 3) { throw 'The window check needs at least 3 frames' }
        Assert-WanxiParts "$Character/$Knit"
        & ./scripts/stage-imports.ps1 -WangExe $w
        if ($LASTEXITCODE) { throw 'GUI imports failed' }
        Copy-Item integration/WanxiKnit.wang $d
        & $w check "$d/WanxiKnit.wang"
        if ($LASTEXITCODE) { throw 'Window ownership check failed' }
        & $w build-bin "$d/WanxiKnit.wang" --backend native --no-plugins -o "$d/knit"
        if ($LASTEXITCODE) { throw 'Window AOT build failed' }
        $exe=if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
        & "$d/knit/$exe" "$Character/$Knit.glb" $WindowFrames
        if ($LASTEXITCODE) { throw 'Knit window failed' }
        return
    }
    if ($WindowFrames) { throw 'Set -Knit or -Scene to use -WindowFrames' }
    & $w check "$d/WanxiRuntime.wang"
    if ($LASTEXITCODE) { throw 'Ownership check failed' }
    & $w build-bin "$d/WanxiRuntime.wang" --backend native --no-plugins -o "$d/player"
    if ($LASTEXITCODE) { throw 'AOT build failed' }
    $exe=if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
    Copy-Item integration/WanxiContact.wang $d
    & $w check "$d/WanxiContact.wang"
    if ($LASTEXITCODE) { throw 'Contact ownership check failed' }
    & $w build-bin "$d/WanxiContact.wang" --backend native --no-plugins -o "$d/contact"
    if ($LASTEXITCODE) { throw 'Contact probe build failed' }
    $models=[ordered]@{}
    foreach ($style in 'patrol','storm','workshop') {
        Assert-WanxiParts "$Character/$style"
        $models[$style]=(Get-FileHash "$Character/$style.glb").Hash
        & "$d/player/$exe" $Character $style "$d/frames"
        if ($LASTEXITCODE) { throw "Playback failed for $style" }
        $report=Get-Content "$d/frames/$style.json" -Raw | ConvertFrom-Json
        if ($report.style -ne $style -or $report.states.Count -ne 11 -or $report.expressions.Count -ne 12 -or
            $report.transition_pairs -ne 930 -or $report.transition_samples -ne 6510 -or
            $report.stride_samples -ne 11520 -or $report.ankle_samples -ne 1272 -or
            $report.ankle_max_error_m -ge 0.0001 -or @($report.directional_clips | Sort-Object -Unique).Count -ne 24 -or
            $report.raster -ne $(if ($IsMacOS) { 'metal-compute' } else { 'd3d11-compute' })) {
            throw "Unexpected playback receipt for $style"
        }
        foreach ($path in 'continuous_drive','continuous_measured') {
            $trace=$report.$path
            if ($trace.ticks -ne 465 -or $trace.max_planar_lock_error_m -gt 0.001 -or
                $trace.max_vertical_lock_error_m -gt 0.001 -or $trace.pelvis_attack_m_per_tick -gt 0.03) {
                throw "Unexpected lock error for $style / $path"
            }
        }
        if ($style -eq 'workshop') {
            if ($report.cloth_hits -ne 0 -or $report.knit_samples -ne 0 -or $report.wet) { throw "Wet control outfit" }
        } elseif (!$report.wet -or $report.dry -eq $report.wet -or $report.cloth_hits -lt 1 -or
                  $report.knit_oriented -lt 1 -or $report.max_sheen -le 0) {
            throw "Missing textile response for $style"
        } else {
            $height=if ($style -eq 'patrol') { 39.8 } else { 33.3 }
            if ([Math]::Abs($height-$report.cuff_cm) -gt 0.01) { throw "Unexpected cuff height for $style" }
            $rest=(Get-FileHash "$d/frames/${style}_rest.png").Hash
            foreach ($side in 1,2) {
                if ($report."pull_cm_$side" -le 1 -or $report."shifted_$side" -lt 1 -or
                    $report."return_ticks_$side" -notin (2..119) -or
                    (Get-FileHash "$d/frames/${style}_pull$side.png").Hash -eq $rest -or
                    (Get-FileHash "$d/frames/${style}_settled$side.png").Hash -ne $rest) {
                    throw "Unexpected knit response for $style / $side"
                }
            }
            $csv="$d/frames/$style-contact.csv"
            & "$d/contact/$exe" $Character 24 all $style > $csv
            if ($LASTEXITCODE) { throw "Garment contact check failed for $style. See $csv" }
            $rows=@(Import-Csv $csv)
            if ($rows.Count -ne 744 -or @($rows | Where-Object { $_.source -ne 'all' -or $_.target -ne 'all' -or $_.crossing_pairs -ne '0' }).Count) {
                throw "Unexpected garment coverage for $style"
            }
        }
    }
    if ($Preview) {
        & "$d/player/$exe" $Character preview "$d/frames"
        if ($LASTEXITCODE -or !(Test-Path "$d/frames/wanxi.webm") -or !(Test-Path "$d/frames/paired.webm")) {
            throw 'Preview failed'
        }
        $poses=Get-Content "$d/frames/paired.json" -Raw | ConvertFrom-Json -AsHashtable
        if ($poses.Count -ne 60) { throw 'Bad paired capture frame count' }
        for ($i=0; $i -lt $poses.Count; $i++) {
            if ($poses[$i].tick60 -ne 3*($i+1) -or $poses[$i].world_xyz_m.Count -ne 37) {
                throw "Invalid paired capture at frame $i"
            }
        }
    }
    [ordered]@{ engine=$rev; sources=$hashes; models=$models; wang=(& $w --version | Out-String).Trim()
        cwang=$env:CWANG; host=[Runtime.InteropServices.RuntimeInformation]::OSDescription
        fit=(Get-FileHash "$d/KnitFit.wang").Hash
        driver=(Get-FileHash "$d/WanxiRuntime.wang").Hash; contact=(Get-FileHash "$d/WanxiContact.wang").Hash
    } | ConvertTo-Json -Depth 5 | Set-Content "$d/frames/run.json"
    Write-Output "$d/frames"
} finally {
    $env:CWANG=$previous
    Pop-Location
}
