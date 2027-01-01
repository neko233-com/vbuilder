#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Character,
    [switch]$Preview,
    [string]$EngineRoot='../BlackEngine',
    [string]$WangExe=$env:WANG_EXE
)
$ErrorActionPreference='Stop'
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
    $env:CWANG=& ./scripts/wang-mode.ps1 -Profile Application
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
    Copy-Item "$e/src/render/StockingMaterial.wang" $d
    Copy-Item $water $d
    $inputs=@((Get-ChildItem $d -Recurse -Filter '*.wang').FullName)
    $hashes=@($inputs | ForEach-Object { [ordered]@{
        source=[IO.Path]::GetRelativePath((Resolve-Path $d).Path,$_)
        sha256=(Get-FileHash -LiteralPath $_).Hash
    } })
    & ./scripts/stage-imports.ps1 -WangExe $w -EngineFiles $inputs
    if ($LASTEXITCODE) { throw 'Engine imports failed' }
    Copy-Item integration/WanxiRuntime.wang $d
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
        driver=(Get-FileHash "$d/WanxiRuntime.wang").Hash; contact=(Get-FileHash "$d/WanxiContact.wang").Hash
    } | ConvertTo-Json -Depth 5 | Set-Content "$d/frames/run.json"
    Write-Output "$d/frames"
} finally {
    $env:CWANG=$previous
    Pop-Location
}
