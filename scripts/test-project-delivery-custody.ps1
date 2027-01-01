#requires -Version 7.0
[CmdletBinding()]param([Parameter(Mandatory)][string]$Binary)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$cli=(Resolve-Path -LiteralPath $Binary).Path
Push-Location $repo
$owned=Join-Path $repo "build/test-out/project-delivery-custody-$([Guid]::NewGuid().ToString('N'))"
$created=$false;$results=[System.Collections.Generic.List[object]]::new()
function Invoke-Report([string[]]$argv,[int]$exit=0) {
    $raw=& $cli @argv;$actual=$LASTEXITCODE
    if($actual -ne $exit){throw "Unexpected exit $actual for $($argv[0..1] -join ' '): $($raw -join ' ')"}
    return ($raw -join "`n"|ConvertFrom-Json -Depth 60)
}
function Require([bool]$condition,[string]$name,[object]$r) {
    if(!$condition){throw "Failed $name : $($r|ConvertTo-Json -Depth 12 -Compress)"}
    $results.Add([ordered]@{name=$name;passed=$true})
}
try {
    if(Test-Path -LiteralPath $owned){throw 'Owned fixture collision'}
    $null=New-Item -ItemType Directory -Path $owned;$created=$true
    $src=Join-Path $owned ' lead.vbuilder'
    @'
units("mm")
part "crate" = box(6,6,6) |> material("steel")
'@ | Set-Content -LiteralPath $src -Encoding utf8NoBOM
    $project=Join-Path $owned 'fixture.vproject'
    $compose=Invoke-Report @('project','compose',$project,'--entry',' lead.vbuilder','--json')
    if(!$compose.ok -or !(Test-Path -LiteralPath $project)){throw 'Fixture publication failed'}
    $out=Join-Path $owned 'dist'
    $built=Invoke-Report @('project','build',$project,'--out',$out,'--no-render','--gltf','--json')
    $mf=Join-Path $out 'vbuilder.build.json'
    $raw=[IO.File]::ReadAllBytes($mf);$pin=(Get-FileHash -LiteralPath $mf -Algorithm SHA256).Hash.ToLower()
    $m=[Text.Encoding]::UTF8.GetString($raw)|ConvertFrom-Json -AsHashtable -Depth 60
    Require ($built.ok -and $built.delivery_audit.ok -and $built.delivery_audit.manifest_preflight -and $built.delivery_audit.manifest_sha256 -ceq $pin -and $built.success_count -eq 3 -and $m.artifacts.Count -eq 3) 'actual project build succeeds through hardened internal audit' $built
    $types=@($m.artifacts.type|Sort-Object)
    Require (($types -join '|') -ceq ((@('glb','gltf','bin')|Sort-Object)-join '|')) 'actual GLB glTF BIN cohort' $m
    $leaves=@($m.artifacts.leaf|Sort-Object)
    Require (($leaves -join '|') -ceq ((@(' lead.glb',' lead.gltf','~20lead.gltf.bin')|Sort-Object)-join '|') -and @($m.artifacts|Where-Object {$_.source -ceq ' lead.vbuilder'}).Count -eq 3) 'legacy leading-space source, primary leaves and encoded BIN preserved' $m
    $total=0L
    foreach($a in $m.artifacts) {
        $mirror=Join-Path $out $a.leaf;$ver=Join-Path (Join-Path (Join-Path $out '.vbuilder') $a.version) $a.leaf
        Require (((Get-Item -LiteralPath $mirror).Length -eq $a.bytes) -and ((Get-Item -LiteralPath $ver).Length -eq $a.bytes) -and ((Get-FileHash -LiteralPath $mirror).Hash.ToLower() -ceq $a.sha256) -and ((Get-FileHash -LiteralPath $ver).Hash.ToLower() -ceq $a.sha256)) "independent raw checks $($a.type)" $a
        $total+=2L*$a.bytes
    }
    function Snapshot {
        return @(Get-ChildItem -LiteralPath $owned -File -Recurse -Force | Sort-Object FullName | ForEach-Object {
            "$($_.FullName):$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
        }) -join "`n"
    }
    $snapshot=Snapshot
    $good=Invoke-Report @('project','delivery-audit',$mf,'--expect-sha256',$pin,'--byte-limit',"$total",'--json')
    Require ($good.ok -and $good.match -and $good.manifest_preflight -and $good.expected_sha256_bound -and $good.manifest_sha256 -ceq $pin -and $good.manifest_bytes -eq $raw.Length -and $good.declared_read_bytes -eq $total -and $good.artifact_checks_started -eq 6) 'pinned exact-budget delivery audit' $good
    $cap=Invoke-Report @('project','delivery-audit',$mf,'--byte-limit','1','--json') 1
    Require (!$cap.ok -and $cap.code -eq 'E_LIMIT' -and !$cap.manifest_preflight -and $cap.artifact_checks_started -eq 0) 'budget refusal before artifact checks' $cap
    $wrong=Invoke-Report @('project','delivery-audit',$mf,'--expect-sha256',('0'*64),'--json') 1
    Require (!$wrong.ok -and $wrong.code -eq 'E_PIN' -and $wrong.artifact_checks_started -eq 0) 'wrong raw manifest pin before artifact checks' $wrong
    $a=$m.artifacts[0];$mirror=Join-Path $out $a.leaf;$verDir=Join-Path (Join-Path $out '.vbuilder') $a.version;$ver=Join-Path $verDir $a.leaf
    $outside=Join-Path $owned 'outside-sentinel.bin'
    [IO.File]::WriteAllBytes($outside,[IO.File]::ReadAllBytes($mirror))
    try {
        function Rewrite($edit,[string]$kind,[string]$name) {
            $doc=[Text.Encoding]::UTF8.GetString($raw)|ConvertFrom-Json -AsHashtable -Depth 60
            $null=& $edit $doc
            try {
                $doc|ConvertTo-Json -Depth 60|Set-Content -LiteralPath $mf -Encoding utf8NoBOM
                $r=Invoke-Report @('project','verify-delivery',$mf,'--json') 1
                Require (!$r.ok -and !$r.manifest_preflight -and $r.artifact_checks_started -eq 0 -and @($r.mismatches.kind).Contains($kind)) $name $r
            } finally { [IO.File]::WriteAllBytes($mf,$raw) }
        }
        $outsideHash=(Get-FileHash -LiteralPath $outside).Hash
        Rewrite {param($d);$d.artifacts[0].published=$outside;$d.artifacts[0].path=$outside} 'invalid_artifact_path' 'forged matching-byte outside paths refused before artifact checks'
        Require ((Get-FileHash -LiteralPath $outside).Hash -ceq $outsideHash) 'outside sentinel unchanged' @{}
        Rewrite {param($d);$d.artifacts[0].version='../outside'} 'invalid_artifact' 'unsafe version refused'
        Rewrite {param($d);$d.artifacts+=@($d.artifacts[0]);$d.success_count=4} 'duplicate_artifact' 'duplicate published and mirror identity refused'
    } finally { Remove-Item -LiteralPath $outside -Force }
    $mirrorBytes=[IO.File]::ReadAllBytes($mirror)
    $badBytes=[byte[]]$mirrorBytes.Clone();$badBytes[-1]=$badBytes[-1] -bxor 1
    try {
        [IO.File]::WriteAllBytes($mirror,$badBytes)
        $tamper=Invoke-Report @('project','delivery-audit',$mf,'--expect-sha256',$pin,'--json') 1
        Require (!$tamper.ok -and $tamper.manifest_preflight -and $tamper.unique_readable -eq 2 -and @($tamper.mismatches.kind).Contains('mirror_hash_mismatch')) 'same-size compatibility tamper detected' $tamper
    } finally { [IO.File]::WriteAllBytes($mirror,$mirrorBytes) }
    $held=Join-Path $owned 'held-artifact'
    try {
        Move-Item -LiteralPath $ver -Destination $held
        $missing=Invoke-Report @('project','delivery-audit',$mf,'--json') 1
        Require (!$missing.ok -and $missing.unique_readable -eq 2 -and @($missing.mismatches.kind).Contains('missing_published')) 'missing version artifact reduces readable count' $missing
    } finally { if(Test-Path -LiteralPath $held){Move-Item -LiteralPath $held -Destination $ver} }
    if($IsMacOS) {
        $heldDir=Join-Path $owned 'held-version'
        try {
            Move-Item -LiteralPath $verDir -Destination $heldDir
            $null=New-Item -ItemType SymbolicLink -Path $verDir -Target $heldDir
            $linked=Invoke-Report @('project','delivery-audit',$mf,'--json') 1
            Require (!$linked.ok -and !$linked.manifest_preflight -and $linked.artifact_checks_started -eq 0 -and @($linked.mismatches.kind).Contains('invalid_output_directory')) 'symlink version directory refused before artifact checks' $linked
        } finally {
            if(Test-Path -LiteralPath $heldDir) {
                if(Test-Path -LiteralPath $verDir){Remove-Item -LiteralPath $verDir -Force}
                Move-Item -LiteralPath $heldDir -Destination $verDir
            }
        }
    }
    Require ((Snapshot) -ceq $snapshot) 'read-only audits leave exact fixture after deliberate restorations' @{}
    [ordered]@{schema='vbuilder.project-delivery-custody-smoke/1';ok=$true;checks=$results;artifacts=3;declared_read_bytes=$total;manifest_sha256=$pin}|ConvertTo-Json -Depth 10 -Compress
} finally {
    if($created -and (Test-Path -LiteralPath $owned)){Remove-Item -LiteralPath $owned -Recurse -Force}
    Pop-Location
}
exit 0
