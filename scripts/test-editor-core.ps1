#requires -Version 7.0
# No GUI, model evaluation, bake or frame output. Fixture is only a motion
# document, numbers and an intentionally invalid source that must never execute.
[CmdletBinding()]
param([string]$Binary='')
$ErrorActionPreference='Stop'
if (!$IsWindows -and !$IsMacOS) { throw 'Use Windows x64 or macOS arm64.' }
$root=Split-Path -Parent $PSScriptRoot
if (!$Binary) { $Binary=Join-Path $root ('build/bin/vbuilder-cli'+$(if ($IsWindows) {'.exe'} else {''})) }
$cli=(Resolve-Path -LiteralPath $Binary).Path
$previous=$env:VBUILDER_HOME
$script:passed=0
function Check([bool]$ok,[string]$label) {
    if (!$ok) { throw "Failed: $label" }
    $script:passed++
}
function Run([string[]]$a, [string]$expected='') {
    $raw=& $cli @a --json
    $code=$LASTEXITCODE
    $r=($raw -join [Environment]::NewLine) | ConvertFrom-Json -Depth 32 -AsHashtable
    if ($expected) {
        Check ($code -ne 0 -and $r.ok -eq $false -and ($expected -in @($r.error.code,$r.code,$r.state))) "expected $expected for $a -> $raw"
    } else { Check ($code -eq 0 -and $r.ok -ne $false) "$a -> $raw" }
    return $r
}
Push-Location $root
try {
    $dir='build/test-out/editor-core-'+[guid]::NewGuid().ToString('N')
    $null=New-Item -ItemType Directory -Path $dir
    $env:VBUILDER_HOME="$root/$dir/preferences"
    $spec=Run @('spec','cli')
    foreach($cmd in 'timeline','delivery','region','review','views','project compose','project status') { Check ($cmd -in $spec.cli.commands.name) "registered $cmd" }
    $t="$dir/test.timeline.json"
    '{"schema":"vbuilder.timeline/1","name":"timing","fps":30,"duration":4,"strips":[{"clip":"idle","start":0,"duration":4}],"markers":[{"name":"cue","time":2}]}' | Set-Content -Encoding utf8 -LiteralPath $t
    $linked="$dir/links.vproject"
    $params=@('project','compose',$linked,'--entry','slot.vbuilder','--timeline','test.timeline.json','--views','art.views.json')
    $plan=Run ($params+@('--dry-run'))
    Check ($plan.dry_run -and !(Test-Path -LiteralPath $linked)) 'compose dry run creates nothing'
    $null=Run $params
    $null=Run $params 'E_EXISTS'
    $null=Run @('project','compose',"$dir/unsafe.vproject",'--entry','slot.vbuilder','--views','../bad.views.json') 'E_USAGE'
    $layout=Run @('project','status',$linked)
    Check (!$layout.checked -and $layout.export.state -eq 'missing_source' -and $layout.timeline.state -eq 'linked') 'inventory of planned assets'
    Check ($layout.referenceViews.state -eq 'invalid' -and !(Test-Path "$dir/slot.vbuilder")) 'reference not fabricated'
    'this is not valid source' | Set-Content -LiteralPath "$dir/slot.vbuilder"
    $status=Run @('project','status',$linked)
    Check ($status.export.state -eq 'unchecked' -and $status.source_sha256.Length -eq 64 -and $status.next -eq 'project.check') 'no implicit evaluation'
    Check (!$status.actions.Where({ $_.writes }).Count -and !(Test-Path "$dir/dist")) 'no writes proposed before checks'
    $clock=Run @('timeline','check',$t)
    Check ($clock.frames -eq 120 -and $clock.fps -eq 30) 'frame count'
    $probe=Run @('timeline','sample',$t,'--frame','60','--bone','head','--since','1.98')
    Check ($probe.crossed.Count -eq 1 -and $probe.crossed[0].name -eq 'cue') 'event'
    $out="$dir/edited.timeline.json"
    $edit=@('timeline','key',$t,'--bone','head','--frame','60','--axis','z','--degrees','-5','--radius-frames','6')
    $null=Run ($edit+@('--expect-source',('0'*64),'-o',$out)) 'E_CONFLICT'
    $plan=Run ($edit+@('--expect-source',$probe.source_sha256,'--dry-run'))
    Check ($plan.dry_run -and !(Test-Path $out) -and $plan.changed_keys -eq 11 -and $plan.unchanged_keys -eq 2530) 'limited time window and no output'
    $change=Run ($edit+@('--expect-source',$probe.source_sha256,'-o',$out))
    Check ($change.after_sha256 -eq $plan.after_sha256) 'planned and applied document hashes'
    $null=Run ($edit+@('-o',$out)) 'E_WRITE'
    $after=Run @('timeline','sample',$out,'--frame','60','--bone','head')
    Check ($after.pose[0].rotation[2] -eq -5 -and $after.source_sha256 -eq $plan.after_sha256) 'local delta and readback'
    foreach($f in 54,66) {
        $held=Run @('timeline','sample',$out,'--frame',"$f",'--bone','head')
        Check ($held.pose[0].rotation[2] -eq 0) "zero guard key at $f"
    }
    $null=Run @('timeline','key',$out,'--bone','head','--frame','60','--erase','--radius-frames','2','--dry-run') 'E_SPILL'
    $reset=Run @('timeline','key',$out,'--bone','head','--frame','60','--erase','--dry-run')
    Check ($reset.after[0].rotation[2] -eq 0) 'erase the local layer'
    $null=Run @('timeline','sample',$out,'--time','1e999') 'E_USAGE'
    $null=Run @('timeline','key',$out,'--bone','head','--frame','60','--degrees','5','--axis','w','--dry-run') 'E_USAGE'
    $prj="$dir/check.vproject"
    'THIS IS INTENTIONALLY INVALID AND MUST NOT BE EVALUATED' | Set-Content -LiteralPath "$dir/never.vbuilder"
    '{"schema":"vbuilder.project/1","sceneSources":["never.vbuilder"],"timeline":"test.timeline.json","artReview":"first.review.json"}' | Set-Content -LiteralPath $prj
    $null=Run @('review','check',$prj) 'invalid'
    $null=Run @('timeline','render',$prj,'-o',"$dir/reel.gif") 'E_USAGE'
    $null=Run @('timeline','render',$prj,'--start','10','--end','20','-o',"$dir/frames") 'E_USAGE'
    $null=Run @('timeline','render',$prj,'--sequence','-o',"$dir/reel.gif") 'E_ART_REVIEW'
    $null=Run @('timeline','bake',$prj,'-o',"$dir/test.glb") 'E_ART_REVIEW'
    $null=Run @('project','build',$prj) 'E_ART_REVIEW'
    Check (!(Test-Path "$dir/dist") -and !(Test-Path "$dir/frames") -and !(Test-Path "$dir/reel.gif") -and !(Test-Path "$dir/test.glb")) 'blocked before outputs'
    "Editor core: $script:passed checks passed, no model evaluation or image output"
} finally {
    $env:VBUILDER_HOME=$previous
    Pop-Location
}
