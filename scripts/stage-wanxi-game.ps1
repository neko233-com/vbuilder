#requires -Version 7.0
# Stage a real MacMetalPlayer returning-frame project and run the engine's
# unmodified EmbeddedGame loader (only import aliases are migrated in build/).
[CmdletBinding()]
param(
    [Alias('EngineRoot')][string]$Engine='../BlackEngine',
    [string]$Output='build/wanxi-game',
    [string]$WangExe=$env:WANG_EXE
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'WanxiGame requires a native macOS arm64 shell'
}

# Match the official wang-1.1.0-aarch64-apple-darwin.receipt.json. The
# platform-specific tag is the source of the installed executable and host.
$version='1.1.0'
$commit='bebbe160bc9efd292821e17ca1ce5c0285b776d4'
$compilerHash='c91f029a0c06ccb59a06b695a1cb67923c8db8f04a6536876f4df45727f9c72c'
$headerHash='ce1b54769201b4b2951e7bb287c717580cdd2f24e49252a1a76c8bd0b4f2c8ac'

function Get-WanxiDigest([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function New-WanxiDirectory([string]$Path) {
    $folder=[IO.Path]::GetFullPath($Path,$repo)
    $relative=[IO.Path]::GetRelativePath($repo,$folder)
    if ($relative -cnotmatch '^build/[^/]+') { throw "Expected a directory within build/ ($Path)" }
    $cursor=$repo
    foreach ($leaf in $relative.Split('/')) {
        $cursor=Join-Path $cursor $leaf
        if (!(Test-Path -LiteralPath $cursor)) { $null=New-Item -ItemType Directory -Path $cursor }
        $item=Get-Item -Force -LiteralPath $cursor
        if ($item.LinkType -or !$item.PSIsContainer) { throw "Expected a plain directory at $cursor" }
    }
    return $folder
}

function Get-WanxiEmbed {
    # Wang's Mac release includes libwang_host, a different API. Match the
    # BlackEngine apple/build-embed.ps1 standard ABI 2 SDK build. No Wang
    # compiler, publisher extension or project code is built by this step.
    $runtime="$out/libwang_embed.dylib"
    $receipt="$out/embed.receipt.json"
    if ((Test-Path -LiteralPath $runtime) -or (Test-Path -LiteralPath $receipt)) {
        $info=Get-Content -LiteralPath $receipt -Raw | ConvertFrom-Json
        if ($info.commit -cne $commit -or $info.compiler -cne $compilerHash -or
            $info.header -cne $headerHash -or $info.sha256 -cne (Get-WanxiDigest $runtime)) {
            throw "The SDK in $out does not match the selected Wang and ABI. Select a fresh -Output under build/."
        }
    } else {
        $sdk="$work/sdk"
        Write-Host "Building official wang-embed from v$version-macos-arm64, first run only"
        & git clone --quiet --depth 1 --single-branch --no-tags --branch "v$version-macos-arm64" https://github.com/neko233-com/wang-mig.git $sdk
        if ($LASTEXITCODE) { throw 'Cannot obtain the official Wang SDK source' }
        $revision=& git -C $sdk rev-parse HEAD
        if ($LASTEXITCODE -or $revision -cne $commit -or (Get-WanxiDigest "$sdk/examples/embed/wang_embed.h") -cne $headerHash) {
            throw 'Mac SDK source does not match the pinned Wang release and BlackEngine ABI'
        }
        $env:SDKROOT=& xcrun --sdk macosx --show-sdk-path
        if ($LASTEXITCODE) { throw 'The macOS SDK is required' }
        $env:MACOSX_DEPLOYMENT_TARGET='11.0'
        Push-Location $sdk
        try {
            & cargo build --locked --release --lib -p wang-embed --target aarch64-apple-darwin --target-dir "$work/target" -j 3 *> "$work/embed.log"
            if ($LASTEXITCODE) { Get-Content "$work/embed.log" -Tail 40 | Out-Host; throw 'Official Wang Embed SDK build failed' }
        } finally { Pop-Location }
        $library="$work/target/aarch64-apple-darwin/release/libwang_embed.dylib"
        $info=[ordered]@{commit=$commit;compiler=$compilerHash;header=$headerHash;sha256=(Get-WanxiDigest $library)}
        $info | ConvertTo-Json | Set-Content "$work/embed.receipt.json" -Encoding utf8NoBOM
        [IO.File]::Move($library,$runtime)
        [IO.File]::Move("$work/embed.receipt.json",$receipt)
    }
    $architecture=& xcrun lipo -archs $runtime
    if ($LASTEXITCODE -or $architecture -cne 'arm64') { throw "Invalid Mac Embed runtime at $runtime" }
    return $runtime
}

$save=@{}
foreach ($name in 'CWANG','TMPDIR','TEMP','TMP','WANG_HOME','SDKROOT','MACOSX_DEPLOYMENT_TARGET') {
    $save[$name]=[Environment]::GetEnvironmentVariable($name,'Process')
}
$repo=Split-Path -Parent $PSScriptRoot
Push-Location $repo
$scratch=$null
try {
    $requested=& ./scripts/wang-mode.ps1 -Profile Application
    if ($requested -ne '1') { throw 'Wang 1.1.0 dynamic Ptr.Call* in the BlackEngine loader requires CWANG=1. No provider switch attempted.' }
    $compiler=& ./scripts/resolve-wang.ps1 -WangExe $WangExe
    $engineRoot=(Resolve-Path -LiteralPath $Engine).Path
    $out=New-WanxiDirectory $Output
    $scratch=New-Item -ItemType Directory -Path "$out/probe-$([guid]::NewGuid().ToString('N'))"
    $work=$scratch.FullName
    $env:TMPDIR=$env:TMP=$env:TEMP=$work
    if (!$env:WANG_HOME) { $env:WANG_HOME=Join-Path $repo 'build/wang-home' }
    $actual=& $compiler --version
    if ($LASTEXITCODE -or $actual -cne "wang $version" -or (Get-WanxiDigest $compiler) -cne $compilerHash) {
        throw "Update the corresponding Mac Wang Embed pin before using $actual"
    }
    if ((Get-WanxiDigest "$engineRoot/tools/ios/WangEmbed.h") -cne $headerHash) {
        throw 'BlackEngine Embed ABI header differs from the pinned SDK'
    }

    # Pure WBC needs no native provider. Keep the application's mode independent.
    $env:CWANG='0'
    Write-Host "$actual  WBC CWANG=0  BlackEngine Embed loader CWANG=$requested"
    $library=Get-WanxiEmbed
    $archive="$work/gameplay.wanglib"
    & $compiler check integration/client/WanxiGame.wang | Out-Host
    if ($LASTEXITCODE) { throw 'WBC source ownership check failed' }
    # ModuleInventory.Target("macos") maps to server in BlackEngine.
    & $compiler build-lib integration/client/WanxiGame.wang --target server --strip-editor -o $archive | Out-Host
    if ($LASTEXITCODE) { throw 'WBC gameplay compilation failed' }
    $manifest=Get-Content -LiteralPath "$work/gameplay.pack.json" -Raw | ConvertFrom-Json
    if ($manifest.compiler_version -cne $version -or $manifest.archive -cne 'wanglib/1' -or
        !$manifest.execution.wbc_complete -or $manifest.execution.native_slab_present -or
        $manifest.stats.skipped -or $manifest.stats.aot_only -or $manifest.execution.unresolved_methods -or
        $manifest.image.sha256 -cne (Get-WanxiDigest $archive)) {
        throw 'Expected a complete, interpreter-only project archive'
    }

    $files=@(foreach ($relative in 'src/platform/EmbeddedGame.wang','src/graphics/DesktopGL.wang') {
        $null=New-Item -Type Directory -Force (Split-Path -Parent "$work/$relative")
        Copy-Item -LiteralPath "$engineRoot/$relative" -Destination "$work/$relative"
        "$work/$relative"
    })
    & ./scripts/stage-imports.ps1 -EngineFiles $files -WangExe $compiler | Out-Host
    $env:CWANG=$requested
    Copy-Item -LiteralPath integration/client/WanxiGameProbe.wang -Destination $work
    & $compiler check "$work/WanxiGameProbe.wang" | Out-Host
    if ($LASTEXITCODE) { throw 'BlackEngine loader ownership check failed' }
    & $compiler build-bin "$work/WanxiGameProbe.wang" --backend native --no-plugins -o "$work/bin" | Out-Host
    if ($LASTEXITCODE) { throw 'Cannot build the BlackEngine Embed test' }
    $result=& "$work/bin/vbuilder" $library ([IO.Path]::GetRelativePath($repo,$archive))
    if ($LASTEXITCODE) { throw "Wang Embed test failed ($result)" }
    $probe=$result | ConvertFrom-Json
    if ($probe.abi -ne 2 -or $probe.api -ne 2 -or $probe.masks -ne 256 -or
        $probe.slots -ne 68 -or $probe.last_tick -ne 265 -or !$probe.closed) {
        throw 'Embed test incomplete'
    }
    $proof=[pscustomobject]@{
        archive="$out/gameplay.wanglib"; archiveSha256=$manifest.image.sha256
        library=$library; librarySha256=(Get-WanxiDigest $library)
        compiler=$actual; source=$commit; lowered=$manifest.stats.lowered; probe=$probe
    }
    $proof | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath "$work/gameplay.receipt.json" -Encoding utf8NoBOM
    foreach ($leaf in 'gameplay.wanglib','gameplay.pack.json','gameplay.receipt.json') {
        [IO.File]::Move("$work/$leaf","$out/$leaf",$true)
    }
    $proof
} finally {
    try { if ($scratch) { Remove-Item -LiteralPath $scratch.FullName -Force -Recurse } }
    finally {
        foreach ($name in $save.Keys) { [Environment]::SetEnvironmentVariable($name,$save[$name],'Process') }
        Pop-Location
    }
}
