#requires -Version 7.0
[CmdletBinding()]param([Parameter(Mandatory)][string]$Binary,[string]$StockSourceWang)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$cli=(Resolve-Path -LiteralPath $Binary).Path
Push-Location $repo
$owned=Join-Path $repo "build/test-out/loop-audit-$([Guid]::NewGuid().ToString('N'))"
$created=$false;$results=[System.Collections.Generic.List[object]]::new()
function Invoke-Report([string[]]$argv,[int]$exit=0) {
    $raw=& $cli @argv;$actual=$LASTEXITCODE
    if($actual -ne $exit){throw "Unexpected exit $actual for $($argv[0..1] -join ' '): $($raw -join ' ')"}
    return ($raw -join "`n"|ConvertFrom-Json -Depth 60)
}
function Require([bool]$condition,[string]$name,[object]$r) {
    if(!$condition){throw "Failed $name : $($r|ConvertTo-Json -Depth 8 -Compress)"}
    $results.Add([ordered]@{name=$name;passed=$true})
}
function Snapshot {
    return @(Get-ChildItem -LiteralPath $owned -File -Recurse | Sort-Object FullName | ForEach-Object {
        "$($_.FullName):$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
    }) -join "`n"
}
try {
    if(Test-Path -LiteralPath $owned){throw 'Owned fixture collision'}
    $null=New-Item -ItemType Directory -Path $owned;$created=$true
    $src=Join-Path $owned 'input.vbuilder'
    @'
units("mm")
part "body" = box(6,6,6) |> material("steel")
'@ | Set-Content -LiteralPath $src -Encoding utf8NoBOM
    $base=Invoke-Report @('agent','inspect',$src,'--json')
    $ops=@(
        @{op='rig.create';method='rigid';bone='root';bones=@(@{name='root';head=@(0,0,0);tail=@(0,0,10)})}
        @{op='skin.set';part='body';all=$true;weights=@('root',1)}
        @{op='anim.create';fps=10;frames=4;name='seam';loop=$false}
        @{op='anim.key';bone='root';id='motion';frame=0;translation=@(0,0,0);rotation=@(0,0,0)}
        @{op='anim.key';bone='root';id='motion';frame=4;translation=@(10,0,0);rotation=@(0,0,0)}
    )
    $recipe=Join-Path $owned 'plan.json';$project=Join-Path $owned 'bound.vproject'
    @{schema='vbuilder.agent-edit/1';base_sha256=$base.revision_sha256;ops=$ops}|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $recipe -Encoding utf8NoBOM
    $apply=Invoke-Report @('agent','apply',$src,'--plan',$recipe,'-o',$project,'--json')
    if(!$apply.ok -or !(Test-Path -LiteralPath $project)){throw 'Fixture publication failed'}
    $take=Join-Path $owned 'bound.timeline.json'
    if(!(Test-Path -LiteralPath $take)){throw 'Owned take absent'}
    function Write-Take([bool]$loop,[double]$first,[double]$beforeLast,[double]$last) {
        $doc=@{schema='vbuilder.timeline/1';name='seam';fps=10;duration=0.4;loop=$loop;tracks=@(
          @{id='motion';bone='root';mode='replace';curve='linear';keys=@(
              @(0,0,0,0,0,0,0),@(0.1,0,0,0,$first,0,0),@(0.3,0,0,0,$beforeLast,0,0),@(0.4,0,0,0,$last,0,0)
          )})
        }
        $doc|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $take -Encoding utf8NoBOM
    }
    function Audit([string]$parts='["body"]',[string]$cap='100000',[int]$exit=0) {
        return Invoke-Report @('timeline','loop-audit',$project,'--parts',$parts,'--position-m','0.001','--velocity-mps','0.005','--vertex-limit',$cap,'--json') $exit
    }
    Write-Take $true 2 8 10
    $snapshot=Snapshot
    $start=Invoke-Report @('timeline','sample',$project,'--frame','0','--json')
    $end=Invoke-Report @('timeline','sample',$project,'--frame','4','--json')
    Require (($start.pose|ConvertTo-Json -Depth 60 -Compress) -ceq ($end.pose|ConvertTo-Json -Depth 60 -Compress)) 'normal playback wraps endpoint to frame zero' @{}
    $hit=Audit
    Require ($hit.ok -and !$hit.passed -and !$hit.position_passed -and $hit.velocity_passed -and $hit.authored_endpoint_unwrapped -and !$hit.continuous_derivative_proven -and [Math]::Abs($hit.worst_position.value-0.01) -lt 1e-8 -and $hit.worst_velocity.value -lt 1e-8 -and $hit.frames -eq 4 -and $hit.surface_samples -eq 4*$hit.vertices) 'authored 10mm mismatch concealed by normal wrap' $hit
    Require ((Snapshot) -ceq $snapshot) 'mismatch audit is read-only' @{}
    if($StockSourceWang) {
        $w=(Resolve-Path -LiteralPath $StockSourceWang).Path;$priorMode=$env:CWANG
        try {
            $env:CWANG='0'
            $stockRaw=& $w run src/main.wang -- timeline loop-audit $project --parts '["body"]' --position-m 0.001 --velocity-mps 0.005 --json
            if($LASTEXITCODE){throw "Stock source loop audit refused: $($stockRaw -join ' ')"}
            $stock=($stockRaw -join "`n"|ConvertFrom-Json -Depth 60)
            Require ($stock.ok -and !$stock.passed -and $stock.authored_endpoint_unwrapped -and [Math]::Abs($stock.worst_position.value-$hit.worst_position.value) -lt 1e-8 -and $stock.worst_velocity.value -lt 1e-8) 'stock0 source reproduces authored gap' $stock
            Require ((Snapshot) -ceq $snapshot) 'stock source query is read-only' @{}
        } finally { $env:CWANG=$priorMode }
    }
    Write-Take $true 1 1 0
    $snapshot=Snapshot;$dv=Audit
    Require ($dv.ok -and !$dv.passed -and $dv.position_passed -and !$dv.velocity_passed -and $dv.worst_position.value -lt 1e-8 -and [Math]::Abs($dv.worst_velocity.value-0.02) -lt 1e-8) 'closed pose but 0.02 m/s finite-difference mismatch' $dv
    Require ((Snapshot) -ceq $snapshot) 'velocity audit is read-only' @{}
    Write-Take $true 0 0 0
    $snapshot=Snapshot;$clean=Audit
    Require ($clean.ok -and $clean.passed -and $clean.position_passed -and $clean.velocity_passed -and $clean.worst_position.value -lt 1e-8 -and $clean.worst_velocity.value -lt 1e-8) 'stationary closed loop passes both thresholds' $clean
    $cap=Audit '["body"]' '1' 1
    Require (!$cap.ok -and $cap.code -eq 'E_LIMIT') 'selected vertex budget refused' $cap
    $missing=Audit '["no-such-part"]' '100000' 1
    Require (!$missing.ok -and $missing.code -eq 'E_PART') 'unknown part refused' $missing
    $dup=Audit '["body","body"]' '100000' 1
    Require (!$dup.ok -and $dup.code -eq 'E_PART') 'duplicate part refused' $dup
    Require ((Snapshot) -ceq $snapshot) 'all clean and refused paths are read-only' @{}
    Write-Take $false 0 0 0
    $notLoop=Audit '["body"]' '100000' 1
    Require (!$notLoop.ok -and $notLoop.code -eq 'E_UNSUPPORTED') 'nonloop take refused' $notLoop
    $spec=Invoke-Report @('studio','ops','--id','timeline loop-audit','--json')
    Require ($spec.ok -and $spec.operation.effect -eq 'read') 'registry identifies read-only audit' $spec
    [ordered]@{schema='vbuilder.loop-audit-smoke/1';ok=$true;checks=$results;authored_gap_m=$hit.worst_position.value;velocity_jump_mps=$dv.worst_velocity.value;vertices=$clean.vertices;surface_samples=$clean.surface_samples}|ConvertTo-Json -Depth 8 -Compress
} finally {
    if($created -and (Test-Path -LiteralPath $owned)){Remove-Item -LiteralPath $owned -Recurse -Force}
    Pop-Location
}
