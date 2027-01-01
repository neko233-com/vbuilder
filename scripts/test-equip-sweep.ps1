#requires -Version 7.0
# Actual headless CLI fixture: a rigid box crosses another between clear
# integer poses. No user assets or rendering; every generated file is owned.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Binary, [string]$StockSourceWang)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$cli=(Resolve-Path -LiteralPath $Binary).Path
Push-Location $repo
$owned=Join-Path $repo "build/test-out/equip-sweep-$([Guid]::NewGuid().ToString('N'))"
$created=$false
$results=[System.Collections.Generic.List[object]]::new()
function Invoke-Report([string[]]$argv,[int]$exit=0) {
    $raw= & $cli @argv
    $actual=$LASTEXITCODE
    if ($actual -ne $exit) { throw "Unexpected exit $actual (expected $exit): $($argv[0..1] -join ' ') : $($raw -join ' ')" }
    return ($raw -join "`n" | ConvertFrom-Json -Depth 40)
}
function Require([bool]$condition,[string]$name,[object]$report) {
    if (!$condition) { throw "Failed $name : $($report|ConvertTo-Json -Depth 8 -Compress)" }
    $results.Add([ordered]@{name=$name;passed=$true})
}
function Snapshot([string]$directory) {
    return @(Get-ChildItem -LiteralPath $directory -File -Recurse | Sort-Object FullName | ForEach-Object {
        "$($_.FullName):$((Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash)"
    }) -join "`n"
}
try {
    if (Test-Path -LiteralPath $owned) { throw 'Owned fixture path collision' }
    $null=New-Item -ItemType Directory -Path $owned
    $created=$true
    $src=Join-Path $owned 'input.vbuilder'
    @'
units("mm")
part "moving" = box(6,6,6) |> material("steel")
part "fixed" = box(6,6,6) |> material("rubber")
'@ | Set-Content -LiteralPath $src -Encoding utf8NoBOM
    $base=Invoke-Report @('agent','inspect',$src,'--json')
    if (!$base.ok -or $base.revision_sha256 -notmatch '^[0-9a-f]{64}$') { throw 'Source revision missing' }
    $ops=@(
        @{op='rig.create';method='rigid';bone='back';bones=@(
            @{name='back';head=@(0,0,-4);tail=@(0,0,0)}
            @{name='hand';parent='back';head=@(0,0,0);tail=@(10,0,0)}
        )}
        @{op='skin.set';part='fixed';all=$true;weights=@('back',1)}
        @{op='skin.set';part='moving';all=$true;weights=@('hand',1)}
        @{op='anim.create';fps=24;frames=4;name='crossing'}
        @{op='anim.key';bone='hand';id='move';frame=0;translation=@(-30,0,0);rotation=@(0,0,0)}
        @{op='anim.key';bone='hand';id='move';frame=1;translation=@(30,0,0);rotation=@(0,0,0)}
        @{op='anim.key';bone='hand';id='move';frame=4;translation=@(30,0,0);rotation=@(0,0,0)}
        @{op='equip.events';action='costume';costume=@(@{part='fixed';events=@(
            @{frame=0;visible=$true;variant='shown'}
            @{frame=3;visible=$false}
        )})}
    )
    $recipe=Join-Path $owned 'plan.json'; $project=Join-Path $owned 'crossing.vproject'
    @{schema='vbuilder.agent-edit/1';base_sha256=$base.revision_sha256;ops=$ops} | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $recipe -Encoding utf8NoBOM
    $apply=Invoke-Report @('agent','apply',$src,'--plan',$recipe,'-o',$project,'--json')
    if (!$apply.ok -or !(Test-Path -LiteralPath $project)) { throw 'Fixture publication failed' }
    $snapshot=Snapshot $owned
    $pair='[["moving","fixed"]]'
    # Optional isolated stock source check only. The full native application
    # remains on its declared CWANG=1 provider until core-wide stock parity.
    if ($StockSourceWang) {
        $w=(Resolve-Path -LiteralPath $StockSourceWang).Path
        $priorMode=$env:CWANG
        try {
            $env:CWANG='0'
            $rawSource=& $w run src/main.wang -- equip sweep $project --from 0 --to 1 --pairs $pair --json
            $actual=$LASTEXITCODE
            if ($actual -ne 0) { throw "Stock source sweep refused (exit $actual): $($rawSource -join ' ')" }
            $stock=($rawSource -join "`n"|ConvertFrom-Json -Depth 40)
            Require ($stock.schema -eq 'vbuilder.equip-sweep/1' -and $stock.ok -and !$stock.passed -and $stock.coverage_complete -and
                $stock.contact_pair_intervals -eq 1 -and [Math]::Abs($stock.first_contact.alpha-0.4) -lt 0.0001 -and
                'cpu-direct' -in $stock.broadphase) 'stock0 source between-frame crossing' $stock
            Require ((Snapshot $owned) -ceq $snapshot) 'stock source query is read-only' @{}
            [ordered]@{schema='vbuilder.equip-sweep-stock-source/1';ok=$true;checks=$results;crossing_alpha=$stock.first_contact.alpha;broadphase=$stock.broadphase;pair_tests=$stock.pairs_tested;CWANG=0;native_application=$false}|ConvertTo-Json -Depth 10 -Compress
        } finally { $env:CWANG=$priorMode }
        return
    }
    $static=Invoke-Report @('equip','check',$project,'--pairs',$pair,'--step','1','--json')
    Require ($static.ok -and $static.passed -and $static.hits -eq 0) 'integer-frame control clear' $static
    $cross=Invoke-Report @('equip','sweep',$project,'--from','0','--to','1','--pairs',$pair,'--json')
    Require ($cross.schema -eq 'vbuilder.equip-sweep/1' -and $cross.ok -and !$cross.passed -and $cross.coverage_complete -and
        $cross.pair_intervals_checked -eq 1 -and $cross.contact_pair_intervals -eq 1 -and
        [Math]::Abs($cross.first_contact.alpha-0.4) -lt 0.0001 -and
        [Math]::Abs($cross.first_contact.seconds-(0.4/24)) -lt 0.00001 -and
        $cross.first_contact.part_a -eq 'moving' -and $cross.first_contact.face_a -ge 0 -and
        $cross.first_contact.face_b -ge 0 -and @($cross.first_contact.point_m).Count -eq 3 -and
        'cpu-direct' -in $cross.broadphase) 'actual between-frame crossing and time' $cross
    $clear=Invoke-Report @('equip','sweep',$project,'--from','1','--to','2','--pairs',$pair,'--json')
    Require ($clear.ok -and $clear.passed -and $clear.coverage_complete -and $clear.contact_pair_intervals -eq 0 -and $clear.pair_intervals_checked -eq 1) 'clear repeated pose' $clear
    $gap=Invoke-Report @('equip','sweep',$project,'--from','2','--to','3','--pairs',$pair,'--json')
    Require ($gap.ok -and !$gap.coverage_complete -and !$gap.passed -and $gap.discontinuous_pair_intervals -eq 1 -and $gap.pair_intervals_checked -eq 0) 'instant visibility switch not interpolated' $gap
    $hidden=Invoke-Report @('equip','sweep',$project,'--from','3','--to','4','--pairs',$pair,'--json')
    Require ($hidden.ok -and $hidden.passed -and $hidden.coverage_complete -and $hidden.hidden_pair_intervals -eq 1 -and $hidden.pair_intervals_checked -eq 0) 'hidden pair excluded' $hidden
    $limited=Invoke-Report @('equip','sweep',$project,'--from','0','--to','1','--pairs',$pair,'--limit','1','--json') 1
    Require (!$limited.ok -and !$limited.passed -and $limited.code -eq 'E_LIMIT' -and !$limited.PSObject.Properties['contacts']) 'global pair budget atomic refusal' $limited
    $duplicate=Invoke-Report @('equip','sweep',$project,'--from','0','--to','1','--pairs','[["moving","fixed"],["fixed","moving"]]','--json') 1
    Require (!$duplicate.ok -and $duplicate.code -eq 'E_USAGE') 'reversed duplicate rejected' $duplicate
    $bad=Invoke-Report @('equip','sweep',$project,'--from','0','--to','4294967297','--pairs',$pair,'--json') 1
    Require (!$bad.ok -and $bad.code -eq 'E_USAGE') 'overflow rejected before query' $bad
    $spec=Invoke-Report @('spec','cli','--json')
    Require ($spec.ok -and @($spec.cli.commands | Where-Object name -eq 'equip sweep').Count -eq 1) 'machine discoverable' $spec
    Require ((Snapshot $owned) -ceq $snapshot) 'read-only query leaves all fixture files exact' @{}
    [ordered]@{schema='vbuilder.equip-sweep-smoke/1';ok=$true;checks=$results;crossing_alpha=$cross.first_contact.alpha;first_contact_seconds=$cross.first_contact.seconds;broadphase=$cross.broadphase;pair_tests=$cross.pairs_tested} | ConvertTo-Json -Depth 10 -Compress
} finally {
    # Only this invocation's freshly created GUID directory.
    if ($created -and (Test-Path -LiteralPath $owned)) { Remove-Item -LiteralPath $owned -Recurse -Force }
    Pop-Location
}
