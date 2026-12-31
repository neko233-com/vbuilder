#requires -Version 7.0
<#
.SYNOPSIS
    Run one explicitly chosen final acceptance tier; never builds the desktop implicitly.
.EXAMPLE
    pwsh -NoProfile -File scripts/test-tier.ps1 -Tier Quick
.EXAMPLE
    pwsh -NoProfile -File scripts/test-tier.ps1 -Tier Geometry
.EXAMPLE
    pwsh -NoProfile -File scripts/test-tier.ps1 -Tier Native
.EXAMPLE
    pwsh -NoProfile -File scripts/test-tier.ps1 -Tier Engine -ReviewedFixture
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Quick','Geometry','Native','Engine')][string]$Tier,
    [string]$Binary = '',
    [string]$GuiBinary = '',
    [string]$WangExe = $env:WANG_EXE,
    [string]$BlackEngineRoot = (Join-Path $PSScriptRoot '../../BlackEngine'),
    [switch]$ReviewedFixture
)
$ErrorActionPreference='Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Application
$arch=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
if (!(($IsWindows -and $arch -eq 'X64') -or ($IsMacOS -and $arch -eq 'Arm64'))) { throw 'Use Windows x64 or macOS arm64.' }
if ($Tier -eq 'Engine' -and !$ReviewedFixture) { throw 'Engine requires explicit authorization for the reviewed character fixture (-ReviewedFixture).' }
$repo=Split-Path -Parent $PSScriptRoot
$ext=if ($IsWindows) { '.exe' } else { '' }
if ($Tier -in 'Quick','Geometry') {
    if (!$Binary) { $Binary=Join-Path $repo "build/bin/vbuilder-cli$ext" }
    $Binary=(Resolve-Path -LiteralPath $Binary).Path
}
if ($Tier -eq 'Native') {
    if (!$GuiBinary) { $GuiBinary=Join-Path $repo "build/bin/vbuilder$ext" }
    $GuiBinary=(Resolve-Path -LiteralPath $GuiBinary).Path
}
if ($Tier -in 'Geometry','Engine') {
    $WangExe = & "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
}
$work=Join-Path $repo ('build/tiers/'+$Tier+'-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $work -Force
$old=@{}
foreach ($key in 'TEMP','TMP','TMPDIR','VBUILDER_HOME','WANG_HOME') { $old[$key]=[Environment]::GetEnvironmentVariable($key) }
$results=[Collections.Generic.List[object]]::new()
function Run-Step([string]$Name,[string]$Executable,[string[]]$Arguments) {
    $log=Join-Path $work "$Name.log"
    $watch=[Diagnostics.Stopwatch]::StartNew()
    & $Executable @Arguments *>&1 | Out-File -FilePath $log -Encoding utf8
    $rc=$LASTEXITCODE
    $watch.Stop()
    $results.Add([ordered]@{ name=$Name; exit_code=$rc; ms=$watch.ElapsedMilliseconds; log=$log })
    Write-Host "$Name exit=$rc [$log]"
    if ($rc) { throw "$Name failed; inspect $log" }
}
function Run-Suite([string]$Name,[string[]]$Arguments) {
    Run-Step $Name (Join-Path $PSHOME "pwsh$ext") (@('-NoProfile','-File',"scripts/$Name.ps1")+$Arguments)
}
$success=$false
Push-Location $repo
try {
    $env:TMP=$env:TEMP=$env:TMPDIR=$work
    $env:VBUILDER_HOME=Join-Path $work 'profile'
    $env:WANG_HOME=Join-Path $repo 'build/wang-home'
    switch ($Tier) {
        Quick {
            Run-Step spec $Binary @('spec','cli','--json')
            Run-Step verify $Binary @('verify','examples/quad_plate.vbuilder','--json')
            Run-Suite test-editor-core @('-Binary',$Binary)
            Run-Suite test-editor-lsp @('-Binary',$Binary)
        }
        Geometry {
            foreach ($test in Get-ChildItem -LiteralPath tests -Filter '*.test.wang' -File | Sort-Object Name) {
                $applicationMode=$env:CWANG
                try {
                    $env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Application -TestFile $test.Name
                    Write-Host "$($test.Name) CWANG=$env:CWANG"
                    Run-Step $test.BaseName $WangExe @('test',$test.FullName,'--native')
                } finally { $env:CWANG=$applicationMode }
            }
            Run-Suite test-production @('-Binary',$Binary)
            Run-Suite test-project @('-Binary',$Binary)
            Run-Suite test-cli-matrix @('-Binary',$Binary,'-SkipGui','-SkipGitFixture','-Label','geometry')
        }
        Native {
            $capture=Join-Path $work 'plate.bmp'
            Run-Step native $GuiBinary @('examples/quad_plate.vbuilder','--capture',$capture,'--json')
            if (!(Test-Path -LiteralPath $capture -PathType Leaf) -or (Get-Item -LiteralPath $capture).Length -le 54) { throw 'No usable native screenshot' }
            $header=Get-Content -LiteralPath $capture -AsByteStream -TotalCount 2
            if ($header[0] -ne 66 -or $header[1] -ne 77) { throw 'Invalid native BMP signature' }
        }
        Engine {
            Run-Suite test-engine-handoff @('-ReviewedFixture','-WangExe',$WangExe,'-BlackEngineRoot',$BlackEngineRoot)
        }
    }
    $success=$true
} finally {
    Pop-Location
    foreach ($key in $old.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key]) }
    $report=Join-Path $work 'result.json'
    [ordered]@{ schema='vbuilder.test-tier/1'; tier=$Tier; ok=[bool]$success; steps=$results.ToArray() } |
        ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $report -Encoding utf8
    Write-Host $report
}
} finally { $env:CWANG = $previousWangMode }
