#requires -Version 7.0
[CmdletBinding()]param([Parameter(Mandatory)][string]$Binary)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$cli=(Resolve-Path -LiteralPath $Binary).Path
Push-Location $repo
$owned=Join-Path $repo "build/test-out/project-cache-custody-$([Guid]::NewGuid().ToString('N'))"
$created=$false;$results=[System.Collections.Generic.List[object]]::new()
function Run([string[]]$argv,[int]$exit=0) {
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
    $src=Join-Path $owned 'cache.vbuilder'
    @'
units("mm")
part "crate" = box(6,6,6) |> uv() |> material("steel")
'@ | Set-Content -LiteralPath $src -Encoding utf8NoBOM
    $project=Join-Path $owned 'fixture.vproject'
    $compose=Run @('project','compose',$project,'--entry','cache.vbuilder','--json')
    if(!$compose.ok -or !(Test-Path -LiteralPath $project)){throw 'Fixture publication failed'}
    $out=Join-Path $owned 'dist';$argsBase=@('project','build',$project,'--out',$out,'--no-render','--gltf','--json')
    $built=Run $argsBase
    $mf=Join-Path $out 'vbuilder.build.json'
    $pin=(Get-FileHash -LiteralPath $mf).Hash.ToLower()
    $m=(Get-Content -LiteralPath $mf -Raw)|ConvertFrom-Json -Depth 60
    Require ($built.ok -and $built.delivery_audit.ok -and $built.delivery_audit.manifest_sha256 -ceq $pin -and $m.artifacts.Count -eq 3) 'genuine first build and shared held receipt' $built
    function Snapshot {
        return @(Get-ChildItem -LiteralPath $owned -File -Recurse -Force | Sort-Object FullName | ForEach-Object {
            "$($_.FullName):$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
        }) -join "`n"
    }
    $snapshot=Snapshot
    $dry=Run ($argsBase+@('--dry-run'))
    Require ($dry.ok -and @($dry.plan.outputs|Where-Object action -eq 'skip').Count -eq 3 -and $dry.plan.sha256 -ceq $built.plan.sha256) 'exact three cache hits preserve plan identity' $dry
    Require ((Snapshot) -ceq $snapshot) 'cache-hit dry run is read-only' @{}
    $a=$m.artifacts|Where-Object type -eq 'glb';if(@($a).Count -ne 1){throw 'GLB row'}
    $verDir=Join-Path (Join-Path $out '.vbuilder') $a.version;$ver=Join-Path $verDir $a.leaf
    $bytes=[IO.File]::ReadAllBytes($ver);$changed=[byte[]]$bytes.Clone();$changed[-1]=$changed[-1] -bxor 1
    try {
        [IO.File]::WriteAllBytes($ver,$changed)
        $stale=Run ($argsBase+@('--dry-run'))
        $g=$stale.plan.outputs|Where-Object type -eq 'glb'
        Require ($stale.ok -and $g.action -eq 'replace' -and @($stale.plan.outputs|Where-Object action -eq 'skip').Count -eq 2) 'same-size stale cache becomes ordinary miss' $stale
    } finally { [IO.File]::WriteAllBytes($ver,$bytes) }
    $held=Join-Path $owned 'held.glb'
    try {
        Move-Item -LiteralPath $ver -Destination $held
        $missing=Run ($argsBase+@('--dry-run'))
        $g=$missing.plan.outputs|Where-Object type -eq 'glb'
        Require ($missing.ok -and $g.action -eq 'replace' -and @($missing.plan.outputs|Where-Object action -eq 'skip').Count -eq 2) 'missing cached file remains ordinary miss' $missing
    } finally { if(Test-Path -LiteralPath $held){Move-Item -LiteralPath $held -Destination $ver} }
    if($IsMacOS) {
        try {
            Move-Item -LiteralPath $ver -Destination $held
            $null=New-Item -ItemType SymbolicLink -Path $ver -Target $held
            $bad=Run ($argsBase+@('--dry-run')) 1
            Require (!$bad.ok -and $bad.code -eq 'E_OUTPUT_CONFLICT' -and $bad.message -like '*Invalid cached publication file*') 'linked cache leaf refused during plan' $bad
        } finally {
            if(Test-Path -LiteralPath $held) {
                if(Test-Path -LiteralPath $ver){Remove-Item -LiteralPath $ver -Force}
                Move-Item -LiteralPath $held -Destination $ver
            }
        }
        $heldDir=Join-Path $owned 'held-version'
        $versionBefore=@(Get-ChildItem -LiteralPath (Join-Path $out '.vbuilder') -Directory -Force|Sort-Object Name|ForEach-Object Name)-join '|'
        try {
            Move-Item -LiteralPath $verDir -Destination $heldDir
            $null=New-Item -ItemType SymbolicLink -Path $verDir -Target $heldDir
            $bad=Run $argsBase 1
            Require (!$bad.ok -and $bad.code -eq 'E_OUTPUT_CONFLICT' -and $bad.message -like '*Invalid cached publication version directory*') 'real build rejects linked version during planning before publish' $bad
            Require ((Get-FileHash -LiteralPath $mf).Hash.ToLower() -ceq $pin -and (@(Get-ChildItem -LiteralPath (Join-Path $out '.vbuilder') -Directory -Force|Sort-Object Name|ForEach-Object Name)-join '|') -ceq $versionBefore) 'linked-version refusal leaves receipt and version roster unchanged' @{}
        } finally {
            if(Test-Path -LiteralPath $heldDir) {
                if(Test-Path -LiteralPath $verDir){Remove-Item -LiteralPath $verDir -Force}
                Move-Item -LiteralPath $heldDir -Destination $verDir
            }
        }
    }
    Require ((Snapshot) -ceq $snapshot) 'all read-only plans and refused real build leave exact fixture after deliberate restoration' @{}
    [ordered]@{schema='vbuilder.project-cache-custody-smoke/1';ok=$true;checks=$results;manifest_sha256=$pin;artifacts=3}|ConvertTo-Json -Depth 10 -Compress
} finally {
    if($created -and (Test-Path -LiteralPath $owned)){Remove-Item -LiteralPath $owned -Recurse -Force}
    Pop-Location
}
exit 0
