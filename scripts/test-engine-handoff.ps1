# Optional real BlackEngine consumer check. No engine checkout is needed for normal builds.
[CmdletBinding()]
param(
    [switch]$ReviewedFixture,
    [string]$WangExe = $env:WANG_EXE,
    [string]$BlackEngineRoot = (Join-Path $PSScriptRoot '../../BlackEngine')
)
$ErrorActionPreference = 'Stop'
if (!$ReviewedFixture) { throw 'Only run this multi-frame engine regression on an art-reviewed fixture (-ReviewedFixture).' }
if (!$IsWindows -and !$IsMacOS) { throw 'Use Windows x64 or macOS arm64.' }
$ext = if ($IsWindows) { '.exe' } else { '' }
if (!$WangExe -and $IsWindows) { $WangExe = [Environment]::GetEnvironmentVariable('WANG_EXE','User') }
if (!$WangExe) { $WangExe = Join-Path $PSScriptRoot ("../../wang/target/release/wang" + $ext) }
$wang = (Resolve-Path -LiteralPath $WangExe).Path
$engine = (Resolve-Path -LiteralPath $BlackEngineRoot).Path
$previousHome = $env:VBUILDER_HOME
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    # Stage the unmodified inspector, loader, pose and software render pipeline.
    # No source, lockfile, package cache or object file is written to the engine repo.
    $stage = 'build/engine-check'
    $env:VBUILDER_HOME = Join-Path $PWD $stage 'settings'
    $files = @('src/tools/GltfInspect.wang','packages/wang-gltf/src/lib.wang','src/render/Skin.wang')
    foreach ($module in @('Raster','Pipeline','Shadow','Shade')) { $files += "src/render/$module.wang" }
    foreach ($module in @('Bmath','Scene','Image','Png','Deflate','Texture','TextureAstc','TextureAstcColor',
                          'TextureAstcWeights','TextureBc','TextureBc7','TextureEtc2')) {
        $files += "src/core/$module.wang"
    }
    foreach ($file in $files) {
        $dest = Join-Path $stage $file
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
        Copy-Item -LiteralPath (Join-Path $engine $file) -Destination $dest -Force
    }
    foreach ($job in @(
        @{ source = "$stage/src/tools/GltfInspect.wang"; dir = "$stage/inspect" },
        @{ source = 'integration/BlackEnginePose.wang'; dir = "$stage/pose" }
    )) {
        & $wang build-bin $job.source --backend native --no-plugins -o $job.dir
        if ($LASTEXITCODE) { throw "AOT build failed: $($job.source)" }
    }
    $glb = "$stage/character.glb"
    & "$stage/pose/vbuilder$ext"
    if ($LASTEXITCODE) { throw 'BlackEngine pose mismatch' }
    $json = & "$stage/inspect/vbuilder$ext" $glb
    if ($LASTEXITCODE) { throw "Engine inspector rejected $glb" }
    $info = $json | ConvertFrom-Json
    if (!$info.ok -or $info.skins -ne 1 -or $info.animations -ne 128 -or $info.triangles -ne 56420 -or $info.meshes -ne 32 -or $info.vertices -lt 28000 -or $info.vertices -ge 65536) {
        throw 'Unexpected BlackEngine scene contents'
    }
    $cli = "build/bin/vbuilder-cli$ext"
    if (!(Test-Path -LiteralPath $cli)) { throw 'Build the pure AOT vbuilder-cli first.' }
    & "$PSScriptRoot/test-character-workflow.ps1" -ReviewedFixture -Binary $cli -EngineAdapter "$stage/pose/vbuilder$ext"
    if (Test-Path -LiteralPath $cli) {
        $pair = "$stage/hero walk.gltf"
        & $cli anim bake examples/characters/human_180.vbuilder --anim walk --out $pair --json | Out-Null
        if ($LASTEXITCODE) { throw 'glTF + BIN export failed' }
        $check = & "$stage/inspect/vbuilder$ext" $pair | ConvertFrom-Json
        if ($LASTEXITCODE -or !$check.ok -or $check.skins -ne 1 -or $check.animations -ne 1 -or $check.triangles -ne 1660) {
            throw 'BlackEngine rejected a split glTF character with a space in its filename'
        }
        $check | Select-Object format,ok,meshes,triangles,skins,animations | ConvertTo-Json -Compress
    }
    $json | Set-Content -Encoding utf8 -LiteralPath "$stage/inspect.json"
    $info | Select-Object format,ok,meshes,triangles,skins,animations | ConvertTo-Json -Compress
} finally {
    $env:VBUILDER_HOME = $previousHome
    Pop-Location
}
