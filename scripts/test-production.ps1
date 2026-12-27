#requires -Version 7.0
# Windows x64 / macOS arm64, offline mechanical QA. Never signs a review.
[CmdletBinding()]
param([string]$Binary = '')
$ErrorActionPreference='Stop'
$arch=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
if (!(($IsWindows -and $arch -eq 'X64') -or ($IsMacOS -and $arch -eq 'Arm64'))) { throw 'Use Windows x64 or macOS arm64.' }
$repo=Split-Path -Parent $PSScriptRoot
if (!$Binary) { $Binary=Join-Path $repo ('build/bin/vbuilder-cli'+$(if ($IsWindows) { '.exe' } else { '' })) }
$Binary=(Resolve-Path -LiteralPath $Binary).Path
$work=Join-Path $repo ('build/production/'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $work
$old=@{}
foreach ($key in 'TEMP','TMP','TMPDIR','VBUILDER_HOME') { $old[$key]=[Environment]::GetEnvironmentVariable($key) }
function Step([string]$Name,[string[]]$Arguments,[string]$Failure='') {
    $raw=& $Binary @Arguments --json
    $rc=$LASTEXITCODE
    $raw | Set-Content -LiteralPath "$work/$Name.json" -Encoding utf8
    $r=$raw | ConvertFrom-Json -Depth 100
    if ($Failure) {
        if ($rc -eq 0 -or $r.ok -ne $false -or $r.code -cne $Failure) { throw "Expected $Failure at $Name; see $work" }
    } elseif ($rc -ne 0 -or $r.ok -ne $true) { throw "$Name failed: $($r.message); see $work" }
    return $r
}
Push-Location $repo
try {
    $env:TMP=$env:TEMP=$env:TMPDIR=$work
    $env:VBUILDER_HOME=Join-Path $work 'profile'
    $src='examples/beacon/beacon.vbuilder'
    $proof="$work/stage"
    $null=Step source @('verify',$src,'--scene')
    $null=Step plan @('agent','apply',$src,'--plan','examples/beacon/beacon.plan.json','--dry-run')
    $result=Step prepare @('production','prepare','examples/beacon/beacon.production.json','-o',$proof)
    $receipt=Get-Content -Raw -LiteralPath $result.receipt | ConvertFrom-Json -Depth 100
    $frame=Get-Content -Raw -LiteralPath ($result.preview+'.frame.json') | ConvertFrom-Json
    if ($result.state -cne 'awaiting_review' -or $result.runtime_verified -ne $false -or
        $receipt.state -cne $result.state -or $receipt.runtime_verified -ne $false -or
        $receipt.preview_sha256 -cne $result.preview_sha256 -or $frame.png_sha256 -cne $result.preview_sha256 -or
        $frame.frame -ne 0 -or $frame.film_sha256 -cne $receipt.film_sha256 -or
        (Get-FileHash -LiteralPath $result.receipt).Hash.ToLowerInvariant() -cne $result.sha256 -or
        (Get-FileHash -LiteralPath $result.preview).Hash.ToLowerInvariant() -cne $result.preview_sha256) { throw 'Bad proof receipt' }
    $null=Step project @('project','check',"$proof/asset.vproject")
    $null=Step pose @('agent','sample',"$proof/asset.vproject",'--frame','24','--bone','drive','--expect-source',$receipt.project_revision)
    $sheet="$proof/cut.film.json"
    $null=Step sample @('film','particles',$sheet,'--frame','8','--expect-source',$receipt.film_sha256)
    $null=Step budget @('film','audit',$sheet,'--step','1','--max-particles','131') 'E_ASSERT'
    $null=Step pixels @('film','audit',$sheet,'--step','1','--max-particle-pixels','0') 'E_ASSERT'
    $null=Step blocked @('production','deliver',$proof,'--review',"$work/missing.json",'-o',"$work/not-approved") 'E_REVIEW'
    if ((Test-Path -LiteralPath "$work/not-approved") -or $receipt.audit.sampled_frames -ne 48 -or
        $receipt.audit.peak_particles -ne 132 -or $receipt.audit.offscreen_particle_samples -ne 0) { throw "Unexpected QA output; see $work" }
    $result | ConvertTo-Json -Depth 12
} finally {
    foreach ($key in $old.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key]) }
    Pop-Location
}
