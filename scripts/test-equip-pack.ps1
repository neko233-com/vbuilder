#requires -Version 7.0
# Actual native CLI equipment-pack fixture; never touch a user project or render.
[CmdletBinding()]param([Parameter(Mandatory)][string]$Binary)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$cli=(Resolve-Path -LiteralPath $Binary).Path
Push-Location $repo
$owned=Join-Path $repo "build/test-out/equip-pack-$([Guid]::NewGuid().ToString('N'))"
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
    $sourceDir=Join-Path $owned 'source';$null=New-Item -ItemType Directory -Path $sourceDir
    $src=Join-Path $sourceDir 'input.vbuilder'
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
    $recipe=Join-Path $sourceDir 'plan.json';$project=Join-Path $sourceDir 'bound.vproject'
    @{schema='vbuilder.agent-edit/1';base_sha256=$base.revision_sha256;ops=$ops}|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $recipe -Encoding utf8NoBOM
    $apply=Invoke-Report @('agent','apply',$src,'--plan',$recipe,'-o',$project,'--json')
    if(!$apply.ok -or !(Test-Path -LiteralPath $project)){throw 'Fixture publication failed'}
    $out=Invoke-Report @('equip','export',$project,'--out',(Join-Path $sourceDir 'delivery.glb'),'--json')
    $mf=Join-Path $sourceDir 'delivery.equip.json'
    $original=[IO.File]::ReadAllBytes($mf)
    $expected=(Get-FileHash -LiteralPath $mf -Algorithm SHA256).Hash.ToLower()
    Require ($out.ok -and $out.manifest_sha256 -ceq $expected -and $out.manifest_bytes -eq $original.Length -and @($out.segments).Count -eq 2) 'actual export includes exact manifest pin and two segments' $out
    $m=[Text.Encoding]::UTF8.GetString($original)|ConvertFrom-Json -AsHashtable -Depth 60
    $total=0L
    for($i=0;$i -lt 2;$i++){
        $row=$m.segments[$i];$name="delivery-seg$i.glb";$file=Join-Path $sourceDir $name
        $hash=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLower();$n=(Get-Item -LiteralPath $file).Length;$total+=$n
        Require ($row.glb_leaf -ceq $name -and $row.glb_bytes -eq $n -and $row.glb_sha256 -ceq $hash) "exact independent segment $i digest and size" $row
    }
    $snapshot=Snapshot $sourceDir
    $dest=Join-Path $owned 'release'
    $capDest=Join-Path $owned 'capped'
    $cap=Invoke-Report @('equip','pack',$mf,'--expect-sha256',$expected,'--out',$capDest,'--byte-limit','1','--json') 1
    Require (!$cap.ok -and !$cap.published -and $cap.code -eq 'E_LIMIT' -and !(Test-Path -LiteralPath $capDest)) 'budget refusal before staging' $cap
    $pinDest=Join-Path $owned 'badpin'
    $wrong=Invoke-Report @('equip','pack',$mf,'--expect-sha256',('0'*64),'--out',$pinDest,'--json') 1
    Require (!$wrong.ok -and !$wrong.published -and $wrong.code -eq 'E_PIN' -and !(Test-Path -LiteralPath $pinDest)) 'wrong pin before staging' $wrong
    $second=Join-Path $sourceDir 'delivery-seg1.glb';$raw=[IO.File]::ReadAllBytes($second)
    $tampered=[byte[]]$raw.Clone();$tampered[-1]=$tampered[-1] -bxor 1
    $badDest=Join-Path $owned 'tampered'
    try {
        [IO.File]::WriteAllBytes($second,$tampered)
        $bad=Invoke-Report @('equip','pack',$mf,'--expect-sha256',$expected,'--out',$badDest,'--json') 1
        Require (!$bad.ok -and !$bad.published -and $bad.code -eq 'E_CUSTODY' -and !(Test-Path -LiteralPath $badDest)) 'same-size tamper refused before staging' $bad
    } finally { [IO.File]::WriteAllBytes($second,$raw) }
    $forgedDest=Join-Path $owned 'forged'
    try {
        $forged=[Text.Encoding]::UTF8.GetString($original)|ConvertFrom-Json -AsHashtable -Depth 60
        $forged.segments[1].glb_leaf='../input.vbuilder';$forged.segments[1].glb='../input.vbuilder'
        $forged|ConvertTo-Json -Depth 60|Set-Content -LiteralPath $mf -Encoding utf8NoBOM
        $forgedPin=(Get-FileHash -LiteralPath $mf -Algorithm SHA256).Hash.ToLower()
        $bad=Invoke-Report @('equip','pack',$mf,'--expect-sha256',$forgedPin,'--out',$forgedDest,'--json') 1
        Require (!$bad.ok -and !$bad.published -and $bad.code -eq 'E_SCHEMA' -and !(Test-Path -LiteralPath $forgedDest)) 'forged leaf refused despite exact pin' $bad
    } finally { [IO.File]::WriteAllBytes($mf,$original) }
    $packed=Invoke-Report @('equip','pack',$mf,'--expect-sha256',$expected,'--out',$dest,'--json')
    Require ($packed.ok -and $packed.published -and $packed.no_replace_directory_promotion -and $packed.stage_roster_verified -and $packed.schema -eq 'vbuilder.equip-delivery-pack/1' -and $packed.files_copied -eq 3 -and $packed.segments_verified -eq 2 -and $packed.glb_bytes_verified -eq $total -and $packed.manifest_sha256 -ceq $expected) 'actual new directory publish' $packed
    $leaves=@(Get-ChildItem -LiteralPath $dest -Force | Sort-Object Name)
    Require ($leaves.Count -eq 3 -and (($leaves.Name -join '|') -ceq ((@('delivery-seg0.glb','delivery-seg1.glb','delivery.equip.json')|Sort-Object) -join '|')) -and @($leaves|Where-Object {$_.PSIsContainer -or $_.LinkType}).Count -eq 0) 'only three canonical regular files published' @{}
    foreach($name in $leaves.Name) {
        Require (((Get-FileHash -LiteralPath (Join-Path $dest $name)).Hash -ceq (Get-FileHash -LiteralPath (Join-Path $sourceDir $name)).Hash) -and (Get-Item -LiteralPath (Join-Path $dest $name)).Length -eq (Get-Item -LiteralPath (Join-Path $sourceDir $name)).Length) "exact copied bytes $name" @{}
    }
    $packedSnapshot=Snapshot $dest
    $collision=Invoke-Report @('equip','pack',$mf,'--expect-sha256',$expected,'--out',$dest,'--json') 1
    Require (!$collision.ok -and !$collision.published -and $collision.code -eq 'E_EXISTS' -and (Snapshot $dest) -ceq $packedSnapshot) 'existing destination untouched' $collision
    Require ((Snapshot $sourceDir) -ceq $snapshot) 'source remains byte-identical' @{}
    $relocated=Join-Path $owned 'relocated'
    Move-Item -LiteralPath $dest -Destination $relocated
    Move-Item -LiteralPath $sourceDir -Destination (Join-Path $owned 'source-away')
    $audit=Invoke-Report @('equip','audit',(Join-Path $relocated 'delivery.equip.json'),'--expect-sha256',$expected,'--json')
    Require ($audit.ok -and $audit.segments_verified -eq 2 -and $audit.glb_bytes_verified -eq $total -and !$audit.legacy_paths_authoritative) 'relocated package audits with original source unavailable' $audit
    Require (@(Get-ChildItem -LiteralPath $owned -Force|Where-Object Name -Like '*.equip-pending-*').Count -eq 0) 'no staging leftovers on success or preflight refusals' @{}
    $spec=Invoke-Report @('studio','ops','--id','equip pack','--json')
    Require ($spec.ok -and $spec.operation.effect -eq 'write') 'machine registry identifies write operation' $spec
    [ordered]@{schema='vbuilder.equip-pack-smoke/1';ok=$true;checks=$results;segments=2;covered_frames=3;verified_glb_bytes=$total;manifest_sha256=$expected}|ConvertTo-Json -Depth 10 -Compress
} finally {
    if($created -and (Test-Path -LiteralPath $owned)){Remove-Item -LiteralPath $owned -Recurse -Force}
    Pop-Location
}
