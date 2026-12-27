#requires -Version 7.0
# End-to-end acceptance through the shipped CLI. One new directory per run;
# never modify the demo, user settings, source project or a competing edit.
[CmdletBinding()]
param([string]$Binary='', [string]$EngineAdapter='', [switch]$Reel, [switch]$ReviewedFixture)
$ErrorActionPreference='Stop'
if (!$IsWindows -and !$IsMacOS) { throw 'Use Windows x64 or macOS arm64.' }
if (!$ReviewedFixture) { throw 'This multi-frame regression is opt-in. Review the first image and the independent reference before using -ReviewedFixture.' }
$root=Split-Path -Parent $PSScriptRoot
if (!$Binary) { $Binary=Join-Path $root ('build/bin/vbuilder-cli'+$(if ($IsWindows) {'.exe'} else {''})) }
$cli=(Resolve-Path -LiteralPath $Binary).Path
if ($EngineAdapter) { $EngineAdapter=(Resolve-Path -LiteralPath $EngineAdapter).Path }
$previous=$env:VBUILDER_HOME
$script:passed=0
function Test-Result([bool]$Value,[string]$Label) {
    if (!$Value) { throw "Failed: $Label" }
    $script:passed++
}
function Invoke-Cli([string[]]$Arguments,[switch]$Reject) {
    $raw=& $cli @Arguments --json
    $code=$LASTEXITCODE
    $result=($raw -join [Environment]::NewLine) | ConvertFrom-Json -AsHashtable -Depth 64
    if ($Reject) { Test-Result ($code -ne 0 -and $result.ok -eq $false) "expected rejection: $Arguments" }
    elseif ($code -ne 0 -or $result.ok -eq $false) { throw "Command failed: $Arguments -> $raw" }
    return $result
}
Push-Location $root
try {
    $d='build/character-'+[guid]::NewGuid().ToString('N')
    $env:VBUILDER_HOME="$root/$d/settings"
    $null=New-Item -Path $d -ItemType Directory
    $src='examples/characters/lune.vbuilder'
    $project='examples/game.vproject'
    $model="$d/variant.vbuilder"
    $glb="$d/voyage.glb"
    $recipe=@('--recipe','examples/characters/lune.region.json','--max-vertices','64')
    $spec=Invoke-Cli @('spec','cli')
    foreach($cmd in 'region','timeline','delivery'){ Test-Result ($cmd -in $spec.cli.commands.name) "spec: $cmd" }
    $probe=Invoke-Cli (@('region','probe',$src,'--vertices')+$recipe)
    Test-Result ($probe.selected_vertices -eq 57 -and $probe.part -eq 'lune_head_hairSilk') 'white feather selection'
    $apply=@('region','apply',$src)+$recipe+@('--expect',$probe.mesh_hash,'--expect-source',$probe.source_sha256)
    $null=Invoke-Cli (@('region','apply',$src,'--expect','999','-o',$model)+$recipe) -Reject
    $null=Invoke-Cli (@('region','apply',$src,'--expect-source',('0'*64),'-o',$model)+$recipe) -Reject
    $null=Invoke-Cli @('region','apply',$src,'--recipe',$recipe[1],'--max-vertices','56','-o',$model) -Reject
    $plan=Invoke-Cli ($apply+@('--dry-run'))
    Test-Result ($plan.dry_run -and $plan.moved_vertices -eq 57 -and !(Test-Path $model)) 'conflict and dry-run write nothing'
    $change=Invoke-Cli ($apply+@('-o',$model))
    Test-Result ($change.after_sha256 -eq $plan.after_sha256 -and $change.after_mesh_hash -ne $probe.mesh_hash) 'plan equals applied edit'
    Test-Result ($change.topology_unchanged -and $change.uv_unchanged -and $change.unchanged_vertices -eq 763 -and $change.unchanged_parts -eq 73) 'bounded geometry'
    $null=Invoke-Cli ($apply+@('-o',$model)) -Reject
    $null=Invoke-Cli @('verify',$model,'--scene')
    $check=Invoke-Cli @('project','check',$project)
    Test-Result ($check.ok -and $check.results[-1].kind -eq 'timeline') 'project check includes the take'
    $source=Invoke-Cli @('timeline','check',$project)
    Test-Result ($source.bones -eq 25 -and $source.frames -eq 120 -and $source.strips -eq 4) 'project-relative motion binding'
    $take=@($project,'--model',$model)
    $sample=Invoke-Cli (@('timeline','sample')+$take+@('--frame','60','--since','1.9','--bone','left_upper_arm'))
    Test-Result ($sample.crossed.Count -eq 1 -and $sample.crossed[0].name -eq 'cast' -and $sample.pose[0].rotation[0] -eq -128) 'mask, pose and cross-frame event'
    $ik=Invoke-Cli @('timeline','sample','examples/characters/lune.ik.timeline.json','--model',$model,'--frame','30','--bone','right_hand')
    $p=$ik.pose[0].world
    Test-Result ([Math]::Abs($p[0]-260) -lt 0.01 -and [Math]::Abs($p[1]+320) -lt 0.01 -and [Math]::Abs($p[2]-1180) -lt 0.01) 'two-bone hand target'
    $null=Invoke-Cli (@('timeline','sample')+$take+@('--frame','121')) -Reject
    $null=Invoke-Cli (@('timeline','sample')+$take+@('--time','1e999')) -Reject
    $baked=Invoke-Cli (@('timeline','bake')+$take+@('-o',$glb,'--events',"$d/voyage.events.json"))
    $events=Get-Content -Raw -LiteralPath "$d/voyage.events.json"|ConvertFrom-Json
    Test-Result ($events.clip -eq $baked.clip -and $events.markers[1].frame -eq 60) 'event sidecar follows the bake'
    $audit=Invoke-Cli @('delivery','audit',$glb,'--max-triangles','60000','--max-vertices','55000','--max-joints','32','--max-influences','4','--max-materials','32','--max-primitives','32','--max-degenerate-uv','0','--max-bytes','4194304')
    Test-Result ($audit.triangles -eq 56420 -and $audit.joints -eq 25 -and $audit.clips -eq 1 -and $audit.channels -ge 25) 'skinned model budget'
    $null=Invoke-Cli @('delivery','audit',$glb,'--max-triangles','56419') -Reject
    $null=Invoke-Cli @('delivery','audit',$glb,'--min-clips','2') -Reject
    $frames=@('timeline','render','--sequence')+$take+@('--view','blackengine','--start','30','--end','90','--step','30','--size','640x960','-o',"$d/live")
    $render=Invoke-Cli $frames
    Test-Result ($render.written.Count -eq 3 -and $render.rendered -eq 3) 'frame range and step'
    $null=Invoke-Cli $frames -Reject
    if ($EngineAdapter) {
        & $EngineAdapter --sequence $d
        if ($LASTEXITCODE) { throw 'Independent engine adapter failed' }
    }
    $comparisons=@()
    foreach ($at in 1..3) {
        $preview="$d/readback-$at.png"
        $null=Invoke-Cli @('anim','preview',$glb,'--anim',$baked.clip,'--time',"$at",'--view','blackengine','--size','640x960','--render',$preview)
        $pairs=@(@{name='author-to-glb';ref=$render.written[$at-1];dst=$preview})
        if ($EngineAdapter) {
            $pairs+=@{name='author-to-engine';ref=$render.written[$at-1];dst="$d/engine-$at.png"}
            $pairs+=@{name='glb-to-engine';ref=$preview;dst="$d/engine-$at.png"}
        }
        foreach ($pair in $pairs) {
            $diff=Invoke-Cli @('delivery','compare',$pair.ref,$pair.dst,'--max-delta','1','--max-mae','0.001','--heatmap',"$d/$($pair.name)-$at.png")
            Test-Result ($diff.ok -and $diff.width -eq 640 -and $diff.height -eq 960) "$($pair.name) @ $at s"
            $comparisons+=$diff
        }
    }
    $negative=Invoke-Cli @('delivery','compare',"$d/readback-1.png","$d/readback-2.png",'--heatmap',"$d/changed.png") -Reject
    Test-Result ($negative.changed -gt 1000 -and $negative.code -eq 'E_FRAME_DIFF') 'different pose is not a match'
    $reelOpts=@('--size','144x216','--start','28','--end','32','--step','2')
    if ($Reel) { $reelOpts=@('--size','384x576','--step','2') }
    $movie=Invoke-Cli (@('timeline','render','--sequence')+$take+$reelOpts+@('-o',"$d/voyage.gif"))
    $gif=[IO.File]::ReadAllBytes("$PWD/$d/voyage.gif")
    Test-Result ([Text.Encoding]::ASCII.GetString($gif,0,6) -eq 'GIF89a' -and $gif[-1] -eq 59 -and $movie.rendered -ge 3) 'animated playblast'
    $report=[ordered]@{schema='vbuilder.workflow/1';ok=$true;checks=$script:passed;root=$d;change=$change;timeline=$baked;audit=$audit;blackengine=[bool]$EngineAdapter;comparisons=$comparisons;preview=$movie}
    $report|ConvertTo-Json -Depth 16|Set-Content -Encoding utf8 -LiteralPath "$d/report.json"
    "Character workflow: $script:passed passed. BlackEngine: $([bool]$EngineAdapter). $d/report.json"
} finally {
    $env:VBUILDER_HOME=$previous
    Pop-Location
}
