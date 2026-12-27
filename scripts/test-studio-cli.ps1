#requires -Version 7.0
# Run against the real headless executable; no installed packs or window needed.
[CmdletBinding()]
param([string]$Binary = '')
$ErrorActionPreference = 'Stop'
if (!$IsWindows -and !$IsMacOS) { throw 'Use Windows x64 or macOS arm64.' }
$root = Split-Path -Parent $PSScriptRoot
if (!$Binary) { $Binary = Join-Path $root ('build/bin/vbuilder-cli' + $(if ($IsWindows) {'.exe'} else {''})) }
$cli = (Resolve-Path -LiteralPath $Binary).Path
$previous = $env:VBUILDER_HOME
$script:passed = 0
function Check([bool]$Value, [string]$Name) {
    if (!$Value) { throw "Failed: $Name" }
    $script:passed++
}
function Invoke-Tool([string[]]$Arguments, [switch]$Reject) {
    $raw = & $cli @Arguments --json
    $code = $LASTEXITCODE
    $result = ($raw -join [Environment]::NewLine) | ConvertFrom-Json -AsHashtable -Depth 60
    if ($Reject) { Check ($code -ne 0 -and !$result.ok) "expected rejection of $Arguments" }
    elseif ($code -ne 0 -or $result.ok -eq $false) { throw "Command failed: $Arguments -> $raw" }
    return $result
}
Push-Location $root
try {
    $d = 'build/test-out/cli-studio-' + [guid]::NewGuid().ToString('N')
    $env:VBUILDER_HOME = Join-Path $root "$d/settings"
    $spec = Invoke-Tool @('spec','cli')
    Check ($spec.cli.mesh_exports.Count -eq 8 -and $spec.cli.animation_exports.Count -eq 4 -and 'fbx' -in $spec.cli.animation_exports -and 'studio' -in $spec.cli.commands.name) 'machine-readable export contract'
    $p = Invoke-Tool @('studio','resolve','--lang','en','--keymap','blender','--key','G')
    Check (!$p.configured -and $p.keymaps.Count -eq 7 -and $p.action -eq 'move') 'session-only Blender preset'
    $null = Invoke-Tool @('studio','use','--lang','en','--keymap','maya')
    $p = Invoke-Tool @('studio','resolve','--key','W')
    Check ($p.language -eq 'en' -and $p.keymap -eq 'maya' -and $p.action -eq 'move') 'persisted choice'
    foreach ($kind in 'locale','keymap','motion') {
        $template = Invoke-Tool @('studio','template',$kind,'--lang','en')
        Check ($template.schema -eq "vbuilder.$kind/1") "$kind template"
        $file = "$d/$kind.json"
        $template | ConvertTo-Json -Depth 15 | Set-Content -Encoding utf8 $file
        $p = Invoke-Tool @('studio','install',$kind,'sample',$file)
        Check ($p.extensions.kind -contains $kind) "install $kind"
    }
    $null = Invoke-Tool @('studio','install','motion','../bad','examples/studio/greet.json') -Reject
    $null = Invoke-Tool @('studio','remove','keymap','maya') -Reject
    $null = Invoke-Tool @('studio','install','motion','sample','examples/studio/greet.json') -Reject
    $null = Invoke-Tool @('studio','install','motion','greet','examples/studio/greet.json')
    $names = Invoke-Tool @('anim','names')
    Check ($names.clips.Count -eq 130 -and 'custom_greet' -in $names.clips.name) 'discover motions'
    $hero = 'examples/characters/human_180.vbuilder'
    $null = Invoke-Tool @('anim','pose',$hero,'--anim','custom_greet','--time','0.56','--render',"$d/pose.png",'--size','360x480')
    Check ((Get-Item "$d/pose.png").Length -gt 1000) 'headless motion preview'
    $null = Invoke-Tool @('anim','bake',$hero,'--anim','custom_greet','-o',"$d/greet.gltf")
    $g = Get-Content "$d/greet.gltf" -Raw | ConvertFrom-Json -Depth 40
    Check ($g.skins.Count -eq 1 -and $g.animations[0].name -eq 'custom_greet') 'skin and custom clip'
    Check ($g.buffers[0].byteLength -eq (Get-Item "$d/greet.gltf.bin").Length) 'animated BIN length'
    Check ($g.accessors[$g.animations[0].samplers[0].input].count -eq 4) 'authored key times'
    Check ([Math]::Abs($g.nodes[0].translation[1]-0.9) -lt 0.00001) 'millimetre rig on cm scene'
    foreach ($kind in 'locale','keymap','motion') {
        $p = Invoke-Tool @('studio','remove',$kind,'sample')
        Check (!(Test-Path "$env:VBUILDER_HOME/$($kind)s/sample.json")) "uninstall $kind"
    }
    $null = Invoke-Tool @('studio','remove','motion','greet')
    $p = Invoke-Tool @('studio','check')
    $catalog = Invoke-Tool @('anim','retarget','--anim','all','--from','humanoid','--to','animal_humanoid')
    Check ($catalog.clips.Count -eq 128) 'retarget all'
    Check ($p.extensions.Count -eq 0 -and $p.invalid.Count -eq 0) 'clean settings'
    $src = "$d/uv.vbuilder"
    @('units("cm") // mm in comments must not override this declaration.',
      'part "A & B" = box(10,20,30) |> uv(padding=0.01)',
      'part "Second" = box(4,4,4) |> translate(dx=20)') | Set-Content -Encoding utf8 $src
    foreach ($fmt in 'glb','gltf','fbx','dae','usda','obj','ply','stl') {
        $out = "$d/kit model.$fmt"
        $r = Invoke-Tool @('export',$src,'--target','godot','--out',$out)
        $mf = Get-Content "$out.asset.json" -Raw | ConvertFrom-Json -Depth 30
        Check ($r.ok -and $mf.format -eq $fmt -and $r.triangles -eq 24 -and (Get-Item $out).Length -gt 100) "game $fmt"
    }
    $g = Get-Content "$d/kit model.gltf" -Raw | ConvertFrom-Json -Depth 30
    Check ($g.buffers[0].uri -ceq 'kit~20model.gltf.bin' -and $g.buffers[0].byteLength -eq (Get-Item "$d/kit~20model.gltf.bin").Length) 'relative URI'
    Check ($g.meshes[0].primitives[0].attributes.TEXCOORD_0 -eq 2 -and $g.meshes[1].primitives[0].attributes.POSITION -eq 3) 'mixed UV accessors'
    Check ([math]::Abs($g.accessors[0].max[0]-$g.accessors[0].min[0]-0.1) -lt 0.000001) 'cm to m'
    $bin = [IO.File]::ReadAllBytes((Resolve-Path "$d/kit model.glb").Path)
    $j = [Text.Encoding]::UTF8.GetString($bin,20,[BitConverter]::ToInt32($bin,12)) | ConvertFrom-Json -Depth 30
    Check ($j.buffers.Count -eq 1 -and $j.buffers[0].byteLength -eq $g.buffers[0].byteLength) 'GLB buffers array'
    [xml]$dae = Get-Content "$d/kit model.dae" -Raw
    Check ($dae.COLLADA.library_geometries.geometry.Count -eq 2 -and $dae.COLLADA.library_visual_scenes.visual_scene.node[0].name -eq 'A & B') 'COLLADA document'
    $fbx = Get-Content "$d/kit model.fbx" -Raw
    Check ($fbx.Contains('FBXVersion: 7400') -and $fbx.Contains('LayerElementUV: 0') -and [regex]::Matches($fbx,'PolygonVertexIndex: \*36').Count -eq 2 -and [regex]::Matches($fbx,'C: "OO"').Count -eq 6) 'FBX geometry and connections'
    $usd = Get-Content "$d/kit model.usda" -Raw
    Check ($usd.StartsWith('#usda 1.0') -and $usd.Contains('faceVarying') -and [regex]::Matches($usd,'def Mesh').Count -eq 2) 'USDA mesh primitives'
    $null = Invoke-Tool @('anim','bake',$hero,'--anim','sprint_forward','-o',"$d/cycle.bvh")
    $rows = Get-Content "$d/cycle.bvh"
    $channels = ($rows | Where-Object {$_ -match 'CHANNELS'} | ForEach-Object {[int]($_.Trim().Split(' ')[1])} | Measure-Object -Sum).Sum
    $m = [Array]::IndexOf($rows,'MOTION')
    Check ($m -gt 0 -and $channels -ge 66 -and $rows[2] -eq '{' -and [math]::Abs([double]$rows[3].Trim().Split(' ')[2]-90) -lt 0.001) 'BVH hierarchy in cm'
    Check ($rows.Length-$m-3 -eq [int]$rows[$m+1].Split(' ')[1] -and $rows[-1] -ne $rows[-2]) 'BVH moving frames'
    foreach ($i in ($m+3)..($rows.Length-1)) { Check ($rows[$i].Split(' ').Count -eq $channels) "BVH row $i" }
    $null = Invoke-Tool @('anim','bake',$hero,'--anim','walk,run','-o',"$d/reject.bvh") -Reject
    $null = Invoke-Tool @('anim','bake',$hero,'--anim','walk','-o',"$d/skeletal.fbx")
    $fbxAnim = Get-Content "$d/skeletal.fbx" -Raw
    Check ($fbxAnim.Contains('FBXVersion: 7400') -and $fbxAnim.Contains('Deformer:') -and $fbxAnim.Contains('Cluster') -and $fbxAnim.Contains('AnimationStack:') -and $fbxAnim.Contains('AnimStack::walk') -and $fbxAnim.Contains('AnimationCurve:')) 'skeletal FBX export'
    $null = Invoke-Tool @('export',$src,'--out',"$d/reject.unknown") -Reject
    Check (!(Test-Path "$d/reject.*")) 'no mislabeled output'
    [ordered]@{ok=$true; suite='studio-cli'; passed=$script:passed; artifacts=$d} | ConvertTo-Json -Compress
} finally {
    $env:VBUILDER_HOME = $previous
    Pop-Location
}
