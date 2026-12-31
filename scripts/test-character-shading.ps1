#requires -Version 7.0
# Exercise the same authored corner layer on the same frame of a head turn.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Binary,
    [ValidateSet('cpu','gpu')][string]$Device='gpu'
)
$ErrorActionPreference='Stop'
$cli=(Resolve-Path $Binary).Path
$stem="build/test-out/turn-$([Guid]::NewGuid().ToString('N'))"
$null=New-Item -ItemType Directory -Force -Path (Split-Path $stem)
$src='examples/characters/lune.vbuilder'
$old=& $cli agent inspect $src --json|ConvertFrom-Json
if ($LASTEXITCODE -or !$old.ok) { throw 'Could not inspect Lune' }
$part='lune_head_porcelain'
$ops=@(
  @{op='rig.create';kind='humanoid';method='capture'}
  @{op='material.set';part='lune_body_gold';npr_style='cel';metallic=0.85;clearcoat=0.42}
  @{op='material.set';part='lune_body_velvet';npr_style='halftone';sheen=0.35}
  @{op='material.set';part='lune_skirt_midnight';npr_style='ink';roughness=0.73}
  @{op='material.set';part='lune_body_jade';npr_style='flat';emission=@(0.08,0.22,0.16);emission_strength=1.4}
  @{op='anim.create';name='turn';fps=24;frames=24}
  @{op='anim.key';id='look';bone='head';frame=0;rotation=@(0,0,0)}
  @{op='anim.key';id='look';bone='head';frame=24;rotation=@(0,0,30)}
)
foreach ($kind in 'base','guided') {
    if ($kind -eq 'guided') {
        $ops+=@{op='face.normals';part=$part;weight='area_angle';ellipsoid=@{center=@(0,0,1547);radii=@(108,105,113);strength=0.75}}
    }
    $prefix="$stem-$kind"
    @{schema='vbuilder.agent-edit/1';base_sha256=$old.revision_sha256;ops=$ops}| ConvertTo-Json -Depth 7 | Set-Content "$prefix.plan.json"
    $project="$prefix.vproject"
    $result=& $cli agent apply $src --plan "$prefix.plan.json" -o $project --json|ConvertFrom-Json
    if($LASTEXITCODE -or !$result.ok) { throw "Apply failed $($result.error | ConvertTo-Json -Compress)" }
    $shot=& $cli agent viewport $project --frame 12 --shading cel --device $device --ortho --width 320 --height 640 --yaw 0 --pitch 0 --part $part --dry-run --json|ConvertFrom-Json
    if($LASTEXITCODE -or !$shot.ok) { throw "Preview failed $($shot.error | ConvertTo-Json -Compress)" }
    $pixels=$shot.result.visible_pixels
    $digest=$shot.result.rgba_sha256
    $backend=$shot.result.viewport_gpu.screen_lighting
    if ($pixels -lt 750 -or $digest -notmatch '^[0-9a-f]{64}$') { throw 'Missing character or frame digest' }
    if ($Device -eq 'gpu' -and $backend -notin 'metal-compute','d3d11-compute') { throw "Unexpected GPU path $backend" }
    if ($kind -eq 'base') {
        $area=$pixels
        $before=$digest
    } elseif ($pixels -ne $area -or $digest -eq $before) {
        throw 'Expected a shading difference at fixed character coverage'
    }
    "$kind $pixels $backend $digest"
}
$r=& $cli agent bake $project -o "$prefix.glb" --step 12 --json | ConvertFrom-Json
if($LASTEXITCODE -or !$r.ok) { throw "Bake failed $($r.error | ConvertTo-Json -Compress)" }
foreach ($mode in 'material','cel') {
    $frame=& $cli agent viewport $project --frame 12 --shading $mode --device $Device --ortho --width 320 --height 640 --yaw 0 --pitch 0 --dry-run --json | ConvertFrom-Json
    if ($LASTEXITCODE -or !$frame.ok -or $frame.result.shading -ne $mode) { throw "Failed $mode preview" }
    if ($mode -eq 'material') {
        $basePixels=$frame.result.visible_pixels
        $baseHash=$frame.result.rgba_sha256
    } elseif ($basePixels -le 0 -or $basePixels -ne $frame.result.visible_pixels -or $baseHash -eq $frame.result.rgba_sha256) {
        throw 'Shading must change only the appearance of the opaque character'
    }
    "$mode $($frame.result.visible_pixels) $($frame.result.rgba_sha256)"
}
$check=& $cli anim check "$prefix.glb" --json | ConvertFrom-Json
if ($LASTEXITCODE -or !$check.ok -or $check.clips -ne 1 -or $check.joints -ne 25 -or
    $check.badWeightVertices -ne 0 -or $check.badQuaternions -ne 0) { throw 'Invalid guided GLB' }
$check | ConvertTo-Json -Compress
