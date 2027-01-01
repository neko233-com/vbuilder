#requires -Version 7.0
# Actual native CLI custody fixture; never touch a user project or render.
[CmdletBinding()]param([Parameter(Mandatory)][string]$Binary,[string]$StockSourceWang)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$cli=(Resolve-Path -LiteralPath $Binary).Path
Push-Location $repo
$owned=Join-Path $repo "build/test-out/equip-audit-$([Guid]::NewGuid().ToString('N'))"
$created=$false
$results=[System.Collections.Generic.List[object]]::new()
function Invoke-Report([string[]]$argv,[int]$exit=0) {
    $raw=& $cli @argv; $actual=$LASTEXITCODE
    if($actual -ne $exit){throw "Unexpected exit $actual for $($argv[0..1] -join ' '): $($raw -join ' ')"}
    return ($raw -join "`n"|ConvertFrom-Json -Depth 60)
}
function Require([bool]$condition,[string]$name,[object]$r) {
    if(!$condition){throw "Failed $name : $($r|ConvertTo-Json -Depth 8 -Compress)"}
    $results.Add([ordered]@{name=$name;passed=$true})
}
function Snapshot([string]$directory) {
    return @(Get-ChildItem -LiteralPath $directory -File -Recurse | Sort-Object FullName | ForEach-Object {
        "$($_.FullName):$((Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash)"
    }) -join "`n"
}
try {
    if(Test-Path -LiteralPath $owned){throw 'Owned fixture collision'}
    $null=New-Item -ItemType Directory -Path $owned; $created=$true
    $src=Join-Path $owned 'input.vbuilder'
    @'
units("mm")
part "body" = box(6,6,6) |> material("steel")
part "gear" = box(4,4,4,at=(20,0,0)) |> material("rubber")
'@ | Set-Content -LiteralPath $src -Encoding utf8NoBOM
    $base=Invoke-Report @('agent','inspect',$src,'--json')
    if(!$base.ok -or $base.revision_sha256 -notmatch '^[a-f0-9]{64}$'){throw 'Source revision missing'}
    $ops=@(
        @{op='rig.create';method='rigid';bone='root';bones=@(@{name='root';head=@(0,0,0);tail=@(0,0,10)})}
        @{op='skin.set';part='body';all=$true;weights=@('root',1)}
        @{op='skin.set';part='gear';all=$true;weights=@('root',1)}
        @{op='anim.create';fps=24;frames=2;name='costume'}
        @{op='anim.key';bone='root';id='base';frame=0;translation=@(0,0,0);rotation=@(0,0,0)}
        @{op='anim.key';bone='root';id='base';frame=2;translation=@(1,0,0);rotation=@(0,0,0)}
        @{op='equip.events';action='costume';costume=@(@{part='gear';events=@(@{frame=0;visible=$true},@{frame=1;visible=$false})})}
    )
    $recipe=Join-Path $owned 'plan.json';$project=Join-Path $owned 'bound.vproject'
    @{schema='vbuilder.agent-edit/1';base_sha256=$base.revision_sha256;ops=$ops}|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $recipe -Encoding utf8NoBOM
    $apply=Invoke-Report @('agent','apply',$src,'--plan',$recipe,'-o',$project,'--json')
    if(!$apply.ok -or !(Test-Path -LiteralPath $project)){throw 'Fixture publication failed'}
    $out=Invoke-Report @('equip','export',$project,'--out',(Join-Path $owned 'delivery.glb'),'--json')
    $mf=Join-Path $owned 'delivery.equip.json'
    $original=[IO.File]::ReadAllBytes($mf)
    $expected=(Get-FileHash -LiteralPath $mf -Algorithm SHA256).Hash.ToLower()
    Require ($out.ok -and $out.manifest_sha256 -ceq $expected -and $out.manifest_bytes -eq $original.Length -and @($out.segments).Count -eq 2) 'actual export includes exact manifest pin and two segments' $out
    $m=[Text.Encoding]::UTF8.GetString($original)|ConvertFrom-Json -AsHashtable -Depth 60
    $total=0L
    for($i=0;$i -lt 2;$i++){
        $row=$m.segments[$i];$name="delivery-seg$i.glb";$file=Join-Path $owned $name
        $hash=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLower();$n=(Get-Item -LiteralPath $file).Length;$total+=$n
        Require ($row.glb_leaf -ceq $name -and $row.glb_bytes -eq $n -and $row.glb_sha256 -ceq $hash) "exact independent segment $i digest and size" $row
    }
    $snapshot=Snapshot $owned
    $clean=Invoke-Report @('equip','audit',$mf,'--expect-sha256',$expected,'--json')
    Require ($clean.schema -eq 'vbuilder.equip-delivery-audit/1' -and $clean.ok -and $clean.expected_sha256_bound -and
        $clean.segments_verified -eq 2 -and $clean.covered_frames -eq 3 -and $clean.glb_bytes_verified -eq $total -and
        !$clean.legacy_paths_authoritative -and !$clean.pose_reverified) 'held raw sibling audit with supplied manifest pin' $clean
    Require ((Snapshot $owned) -ceq $snapshot) 'clean audit is read-only' @{}
    $cap=Invoke-Report @('equip','audit',$mf,'--byte-limit','1','--json') 1
    Require (!$cap.ok -and $cap.code -eq 'E_LIMIT') 'total declared budget refused before asset read' $cap
    $second=Join-Path $owned 'delivery-seg1.glb';$raw=[IO.File]::ReadAllBytes($second)
    $tampered=[byte[]]$raw.Clone();$tampered[-1]=$tampered[-1] -bxor 1
    try{
        [IO.File]::WriteAllBytes($second,$tampered)
        $bad=Invoke-Report @('equip','audit',$mf,'--expect-sha256',$expected,'--json') 1
        Require (!$bad.ok -and $bad.code -eq 'E_CUSTODY') 'same-size segment tamper refused' $bad
    } finally { [IO.File]::WriteAllBytes($second,$raw) }
    $held="$second.held"
    try{
        Move-Item -LiteralPath $second -Destination $held
        $missing=Invoke-Report @('equip','audit',$mf,'--json') 1
        Require (!$missing.ok -and $missing.code -eq 'E_CUSTODY') 'missing segment refused' $missing
    } finally { if(Test-Path -LiteralPath $held){Move-Item -LiteralPath $held -Destination $second} }
    if($IsMacOS) {
        try {
            Move-Item -LiteralPath $second -Destination $held
            $null=New-Item -ItemType SymbolicLink -Path $second -Target $held
            $linked=Invoke-Report @('equip','audit',$mf,'--json') 1
            Require (!$linked.ok -and $linked.code -eq 'E_CUSTODY') 'symlink sibling refused' $linked
        } finally {
            if(Test-Path -LiteralPath $held) {
                if(Test-Path -LiteralPath $second) { Remove-Item -LiteralPath $second -Force }
                Move-Item -LiteralPath $held -Destination $second
            }
        }
    }
    function Rewrite($edit,[string]$code,[string]$name) {
        $doc=[Text.Encoding]::UTF8.GetString($original)|ConvertFrom-Json -AsHashtable -Depth 60
        $null=& $edit $doc
        try {
            $doc|ConvertTo-Json -Depth 60|Set-Content -LiteralPath $mf -Encoding utf8NoBOM
            $r=Invoke-Report @('equip','audit',$mf,'--json') 1
            Require (!$r.ok -and $r.code -eq $code) $name $r
        } finally { [IO.File]::WriteAllBytes($mf,$original) }
    }
    Rewrite {param($d);$d.segments[1].glb_leaf='../input.vbuilder';$d.segments[1].glb='../input.vbuilder'} 'E_SCHEMA' 'forged sibling leaf refused'
    Rewrite {param($d);$d.segments[1].from=2} 'E_COVERAGE' 'noncontiguous coverage refused'
    Rewrite {param($d);$d.segments[1].Remove('glb_sha256')} 'E_CUSTODY_UNSUPPORTED' 'legacy custody absent explicitly refused'
    $wrong=Invoke-Report @('equip','audit',$mf,'--expect-sha256',('0'*64),'--json') 1
    Require (!$wrong.ok -and $wrong.code -eq 'E_PIN') 'incorrect expected manifest pin refused' $wrong
    Require ((Snapshot $owned) -ceq $snapshot) 'all audit paths leave fixture exact after test restoration' @{}
    $spec=Invoke-Report @('studio','ops','--id','equip audit','--json')
    Require ($spec.ok -and $spec.operation.effect -eq 'read') 'machine registry identifies read-only audit' $spec
    if($StockSourceWang) {
        $w=(Resolve-Path -LiteralPath $StockSourceWang).Path;$priorMode=$env:CWANG
        try {
            $env:CWANG='0'
            $rawStock=& $w run src/main.wang -- equip audit $mf --expect-sha256 $expected --json
            if($LASTEXITCODE){throw "Stock source audit refused: $($rawStock -join ' ')"}
            $stock=($rawStock -join "`n"|ConvertFrom-Json -Depth 60)
            Require ($stock.ok -and $stock.segments_verified -eq 2 -and $stock.glb_bytes_verified -eq $total -and $stock.manifest_sha256 -ceq $expected) 'stock0 source audit same exact raw custody' $stock
            Require ((Snapshot $owned) -ceq $snapshot) 'stock source audit read-only' @{}
        } finally {$env:CWANG=$priorMode}
    }
    [ordered]@{schema='vbuilder.equip-audit-smoke/1';ok=$true;checks=$results;segments=2;covered_frames=3;verified_glb_bytes=$total;manifest_sha256=$expected}|ConvertTo-Json -Depth 10 -Compress
} finally {
    if($created -and (Test-Path -LiteralPath $owned)){Remove-Item -LiteralPath $owned -Recurse -Force}
    Pop-Location
}
