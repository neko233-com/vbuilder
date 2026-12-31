#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Character,
    [switch]$Preview,
    [string]$EngineRoot='../BlackEngine',
    [string]$WangExe=$env:WANG_EXE
)
$ErrorActionPreference='Stop'
$previous=$env:CWANG
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    if (!(($IsMacOS -and [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'Arm64') -or
          ($IsWindows -and [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'X64'))) {
        throw 'Wanxi requires macOS arm64 or Windows x64'
    }
    $w=& ./scripts/resolve-wang.ps1 -WangExe $WangExe
    $env:CWANG=& ./scripts/wang-mode.ps1 -Profile Application
    $e=(Resolve-Path -LiteralPath $EngineRoot).Path
    $rev=git -C $e rev-parse HEAD
    if ($LASTEXITCODE) { throw 'Cannot identify BlackEngine checkout' }
    $d='build/wanxi-engine-'+[guid]::NewGuid().ToString('N')
    Write-Host "BlackEngine $rev  CWANG=$env:CWANG  $d"
    New-Item -Type Directory -Path "$d/packages/wang-gltf/src","$d/src/animation" | Out-Null
    Copy-Item "$e/packages/wang-gltf/src/*.wang" "$d/packages/wang-gltf/src"
    $animator="$e/packages/BlackEngine-Animator/src/Animator.wang"
    $water="$e/packages/BlackEngine-Water/src/Water.wang"
    if (!(Test-Path $animator)) { $animator="$e/src/animation/Animator.wang" }
    if (!(Test-Path $water)) { $water="$e/src/physics/Water.wang" }
    Copy-Item $animator,"$e/src/animation/SkeletalAnimator.wang" "$d/src/animation"
    Copy-Item $water $d
    $inputs=@((Get-ChildItem $d -Recurse -Filter '*.wang').FullName)
    $hashes=@($inputs | ForEach-Object { [ordered]@{
        source=[IO.Path]::GetRelativePath((Resolve-Path $d).Path,$_)
        sha256=(Get-FileHash -LiteralPath $_).Hash
    } })
    & ./scripts/stage-imports.ps1 -WangExe $w -EngineFiles $inputs
    if ($LASTEXITCODE) { throw 'Engine imports failed' }
    Copy-Item integration/WanxiRuntime.wang $d
    & $w check "$d/WanxiRuntime.wang"
    if ($LASTEXITCODE) { throw 'Ownership check failed' }
    & $w build-bin "$d/WanxiRuntime.wang" --backend native --no-plugins -o "$d/player"
    if ($LASTEXITCODE) { throw 'AOT build failed' }
    $exe=if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
    $models=[ordered]@{}
    foreach ($style in 'patrol','storm','workshop') {
        $models[$style]=(Get-FileHash "$Character/$style.glb").Hash
        & "$d/player/$exe" $Character $style "$d/frames"
        if ($LASTEXITCODE) { throw "Playback failed for $style" }
        $report=Get-Content "$d/frames/$style.json" -Raw | ConvertFrom-Json
        if ($report.style -ne $style -or $report.states.Count -ne 11 -or $report.expressions.Count -ne 12 -or
            $report.raster -ne $(if ($IsMacOS) { 'metal-compute' } else { 'd3d11-compute' })) {
            throw "Unexpected playback receipt for $style"
        }
    }
    if ($Preview) {
        & "$d/player/$exe" $Character preview "$d/frames"
        if ($LASTEXITCODE -or !(Test-Path "$d/frames/wanxi.webm")) { throw 'Preview failed' }
    }
    [ordered]@{ engine=$rev; sources=$hashes; models=$models; wang=(& $w --version | Out-String).Trim()
        cwang=$env:CWANG; host=[Runtime.InteropServices.RuntimeInformation]::OSDescription
        driver=(Get-FileHash integration/WanxiRuntime.wang).Hash
    } | ConvertTo-Json -Depth 5 | Set-Content "$d/frames/run.json"
    Write-Output "$d/frames"
} finally {
    $env:CWANG=$previous
    Pop-Location
}
