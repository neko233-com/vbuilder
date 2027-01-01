#requires -Version 7.0
# Run the real BlackEngine MacMetalPlayer development client. The game archive,
# worker lanes, window, scene pages and presentation all stay in the Player.
# Automated replay feeds controls at 60 Hz simulation time and checks the
# posed triangles and window readback. Its wall time includes diagnostics.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Character,
    [ValidateSet('patrol','storm','both')][string]$Scene='both',
    [switch]$Preview,
    [switch]$Play,
    [string]$EngineRoot='../BlackEngine',
    [string]$GameCache='build/wanxi-game',
    [string]$WangExe=$env:WANG_EXE,
    [string]$Cli='./build/bin/vbuilder-cli'
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'Wanxi MacMetalPlayer acceptance requires a native macOS arm64 host'
}
if ($Play -and ($Preview -or $Scene -eq 'both')) { throw 'Use -Play with one -Scene and omit -Preview' }

function Get-ClientDigest([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

# Resolve the native Player import closure from the actual checkout, including
# the package locations used by BlackEngine's per-platform staging.
function Copy-ClientSources([string]$Engine,[string]$Target,[string]$Compiler) {
    $overrides=@{
        'src/MacMetalPlayer.wang'='tools/apple/MacMetalPlayer.wang'
        'src/WangEmbedHost.wang'='tools/apple/WangEmbedHost.wang'
        'src/animation/Animator.wang'='packages/BlackEngine-Animator/src/Animator.wang'
        'KnitPull.wang'='src/physics/KnitPull.wang'
        'StockingMaterial.wang'='src/render/StockingMaterial.wang'
        'Water.wang'='packages/BlackEngine-Water/src/Water.wang'
    }
    $queue=[Collections.Generic.Queue[string]]::new()
    foreach($entry in $overrides.Keys+@(
        'src/animation/Locomotion.wang','src/animation/LegIK.wang','src/animation/SkeletalAnimator.wang',
        'src/core/GameObject.wang','src/scene/SceneStack.wang','src/physics/Physics3d.wang','src/physics/StaticSweep.wang'
    )){ $queue.Enqueue($entry) }
    $inputs=[Collections.Generic.List[string]]::new()
    $hashes=@{}
    while($queue.Count){
        $path=$queue.Dequeue()
        if($path -in @('src/metal_host.wang','src/MacPlayerConfig.wang') -or $hashes.ContainsKey($path)){ continue }
        if($path -cnotmatch '^[a-zA-Z0-9_/-]+\.wang$'){throw "Unexpected engine path $path"}
        $source=if($overrides.ContainsKey($path)){$overrides[$path]}else{$path}
        $dst=Join-Path $Target $path
        New-Item -Type Directory -Force (Split-Path -Parent $dst) | Out-Null
        Copy-Item -LiteralPath "$Engine/$source" -Destination $dst
        $inputs.Add($dst)
        $hashes[$path]=[ordered]@{source=$source;sha256=Get-ClientDigest $dst}
        foreach($m in [regex]::Matches([IO.File]::ReadAllText($dst),'(?m)^[ \t]*import\s+"([^"\s]+\.wang)"')){
            $next=[IO.Path]::GetFullPath($m.Groups[1].Value,(Split-Path -Parent $dst))
            $queue.Enqueue([IO.Path]::GetRelativePath($Target,$next).Replace('\','/'))
        }
    }
    & ./scripts/stage-imports.ps1 -WangExe $Compiler -EngineFiles $inputs.ToArray() | Out-Host
    if($LASTEXITCODE){throw 'Cannot stage BlackEngine imports'}
    Copy-Item build/gui-source/metal_host.wang,build/gui-source/VBuilderPen.wang "$Target/src"
    '@Version("1")
pub const width:int64 = 1280;
pub const height:int64 = 720;' |Set-Content "$Target/src/MacPlayerConfig.wang" -Encoding utf8NoBOM
    foreach($file in 'WanxiRuntime','WanxiHost','WanxiScene','PaletteSkin','KnitFit','KnitChecks','Yard'){
        Copy-Item "integration/$file.wang" $Target
    }
    foreach($file in 'WanxiRoom','WanxiPages','WanxiClient'){Copy-Item "integration/client/$file.wang" $Target}
    $hashes
}

function Test-ClientFrames([string]$Folder,[string]$Outfit,[bool]$Video,[long]$Triangles) {
    $stem="$Folder/$Outfit.client"
    $receipt=Get-Content "$stem.json" -Raw | ConvertFrom-Json
    $rows=Get-Content "$stem.ticks.json" -Raw | ConvertFrom-Json
    if($receipt.ok -isnot [bool] -or !$receipt.ok -or !$receipt.triangle_checks -or !$receipt.replay -or $receipt.player -cne 'MacMetalPlayer' -or
       !$receipt.device -or !$receipt.compute -or $receipt.actor_triangles -ne $Triangles -or $receipt.wbc_frame_api -ne 2 -or $receipt.lanes -lt 1 -or
       $receipt.pick_hits -ne 4 -or !$receipt.released -or $receipt.shots -ne 6 -or $receipt.ticks -ne 270 -or
       $receipt.draws -ne 270 -or $receipt.presented -ne 270 -or $rows.Count -ne 270 -or
       $receipt.movie_frames -ne $(if($Video){90}else{0}) -or $receipt.max_skin_error_cm -gt 0.001) {
        throw "Incomplete client replay for $Outfit"
    }
    for($i=0;$i -lt 270;$i++){
        if($rows[$i].tick -ne $i+1 -or $rows[$i].pointer_down -ne ($rows[$i].grip -gt 0)){
            throw "Inconsistent input at tick $($i+1)"
        }
    }
    foreach($state in 'run','jump','land','crouch','reverse'){
        $held=@($rows | Where-Object { $_.state -ceq $state -and $_.pointer_down -and
            (($_.left_held -and $_.left_cm -gt 0.1) -or ($_.right_held -and $_.right_cm -gt 0.1)) })
        if($held.Count -lt 3 -or $held.Count -ne $receipt.held_ticks.$state){throw "Missing drag in $state"}
    }
    foreach($side in $receipt.left,$receipt.right){
        if(!$side.clean -or $side.paired_samples -ne 270 -or $side.returning -lt 1 -or
            $side.max_displacement_cm -le 1 -or $side.max_anchor_error_cm -gt 0.000001 -or
            $side.max_inactive_error_cm -gt 0.000001){throw "Invalid cloth response in $Outfit"}
    }
    $images=@(foreach($state in 'run','jump','land','crouch','reverse','idle'){Get-ClientDigest "$stem.$state.png"})
    if(@($images|Sort-Object -Unique).Count -ne 6){throw "Repeated Player frame in $Outfit"}
    if($Video -and !(Test-Path "$stem.webm")){throw "No readback movie for $Outfit"}

    # Replay the same WBC, native controls, pointer picking and skin with
    # only the live renderer. Exclude capture, VP8 and the CPU geometry audit.
    $display=Get-Content "$stem.display.json" -Raw | ConvertFrom-Json
    if(!$display.ok -or $display.triangle_checks -or $display.shots -ne 0 -or $display.movie_frames -ne 0 -or
       $display.device -cne $receipt.device -or $display.wbc_frame_api -ne 2 -or $display.draws -ne 270 -or
       $display.presented -ne 270 -or $display.pick_hits -ne 4 -or $display.submit_intervals_ms.Count -ne 269 -or
       $display.window_ms -lt 1 -or !$display.released) { throw "Missing live rendering replay for $Outfit" }
    $digest=Get-ClientDigest "$stem.ticks.json"
    if((Get-ClientDigest "$stem.display.ticks.json") -cne $digest){
        throw "Player inputs, pose or cuff response changed between checked and live rendering for $Outfit"
    }
    $intervals=@($display.submit_intervals_ms|Sort-Object)
    [ordered]@{
        trace=$digest; frames=$display.presented; window_ms=$display.window_ms
        submissions_per_second=[math]::Round(1000*$display.presented/$display.window_ms,2)
        median_ms=$intervals[134]; p95_ms=$intervals[255]; slowest_ms=$intervals[-1]
    }
}

$save=@{}
foreach($name in 'CWANG','TMPDIR','TEMP','TMP','WANG_HOME'){
    $save[$name]=[Environment]::GetEnvironmentVariable($name,'Process')
}
$repo=Split-Path -Parent $PSScriptRoot
Push-Location $repo
try {
    $requested=& ./scripts/wang-mode.ps1 -Profile Application
    if($requested -ne '1'){throw 'The MacMetalPlayer dynamic Ptr.Call* interfaces require CWANG=1 with Wang 1.1.0'}
    $w=& ./scripts/resolve-wang.ps1 -WangExe $WangExe
    $e=(Resolve-Path -LiteralPath $EngineRoot).Path
    $rev=git -C $e rev-parse HEAD
    if($LASTEXITCODE){throw 'Cannot identify BlackEngine revision'}
    $Cli=(Resolve-Path -LiteralPath $Cli).Path
    $actor=[IO.Path]::GetRelativePath($repo,(Resolve-Path -LiteralPath $Character).Path)
    $run="build/wanxi-client-$([guid]::NewGuid().ToString('N'))"
    $target=(New-Item -ItemType Directory -Path $run).FullName
    $env:TMPDIR=$env:TMP=$env:TEMP=$target
    if(!$env:WANG_HOME){$env:WANG_HOME=Join-Path $repo 'build/wang-home'}
    $env:CWANG=$requested
    $mode=if($Play){'play'}elseif($Preview){'preview'}else{'qa'}
    Write-Host "BlackEngine $rev  MacMetalPlayer CWANG=$requested  $mode  $run"
    $jobs=if($Scene -eq 'both'){@('patrol','storm')}else{$Scene.ToLowerInvariant()}
    $models=@{}
    foreach($style in $jobs){
        $src="$actor/$style"
        $inputJson=@{scene="$src.vbuilder"; project="$src.vproject"; glb="$src.glb"}|ConvertTo-Json -Compress
        $glb=Get-ClientDigest "$src.glb"
        $project=Get-ClientDigest "$src.vproject"
        & $Cli code execute integration/client/WanxiPreflight.vbcode --input $inputJson --json > "$target/$style.preflight.json"
        if($LASTEXITCODE){throw "Code Mode preflight failed for $style. See $run/$style.preflight.json"}
        $doc=Get-Content "$target/$style.preflight.json" -Raw|ConvertFrom-Json
        if(!$doc.ok -or $doc.committed -or $doc.result.bank -cne (Get-ClientDigest "$src.actions.json") -or
            $doc.result.scene -cne (Get-ClientDigest "$src.vbuilder")){throw "Invalid project snapshot for $style"}
        $models[$style]=[ordered]@{source=$doc.result;glb=$glb;project=$project}
    }
    $game=& ./scripts/stage-wanxi-game.ps1 -Engine $e -Output $GameCache -WangExe $w
    $env:CWANG='0'
    & ./scripts/stage-imports.ps1 -WangExe $w |Out-Host
    if($LASTEXITCODE){throw 'Cannot stage the locked wang-gui release'}
    $sources=Copy-ClientSources $e $target $w
    $entry="$run/src/MacMetalPlayer.wang"
    & $w check integration/client/StagePlayer.wang | Out-Host
    if($LASTEXITCODE){throw 'Player hook check failed'}
    & $w run integration/client/StagePlayer.wang -- $entry | Out-Host
    if($LASTEXITCODE){throw 'Cannot stage the client extension'}
    $env:CWANG=$requested
    $contents="$target/Contents"
    $resources="$contents/Resources"
    $frames="$target/frames"
    $null=New-Item -ItemType Directory -Path "$contents/Frameworks",$resources,$frames
    # This is a development directory layout for AppBundlePaths, not a package.
    $null=New-Item -ItemType HardLink -Path "$contents/Frameworks/libwang_embed.dylib" -Target $game.library
    $null=New-Item -ItemType HardLink -Path "$resources/gameplay.wanglib" -Target $game.archive
    if((Get-ClientDigest "$resources/gameplay.wanglib") -cne $game.archiveSha256 -or
       (Get-ClientDigest "$contents/Frameworks/libwang_embed.dylib") -cne $game.librarySha256){throw 'Game changed while staging'}
    & $w check $entry --strip-editor | Out-Host
    if($LASTEXITCODE){throw 'Client ownership check failed'}
    & $w build-bin $entry --backend native --no-plugins --strip-editor -o "$contents/MacOS" | Out-Host
    if($LASTEXITCODE){throw 'Client AOT build failed'}
    $exe="$contents/MacOS/vbuilder"
    & $exe --cook "$resources/default.bemesh" | Out-Host
    if($LASTEXITCODE){throw 'Cannot cook BlackEngine yard'}
    $proof=[ordered]@{
        engine=$rev; sources=$sources; game=$game; cli=Get-ClientDigest $Cli
        wang=(& $w --version); cwang=$requested; mode=$mode; host=[Runtime.InteropServices.RuntimeInformation]::OSDescription
        gui=Get-ClientDigest "$target/src/metal_host.wang"; player=Get-ClientDigest $entry
        native=Get-ClientDigest $exe; room=Get-ClientDigest "$resources/default.bemesh"; actors=$models
        drivers=@{}; artifacts=@{}; display=@{}
    }
    foreach($file in Get-ChildItem -LiteralPath $target -Filter '*.wang'){
        $proof.drivers[$file.Name]=Get-ClientDigest $file.FullName
    }
    foreach($style in $jobs){
        $src="$actor/$style"
        Copy-Item "$src.glb" "$resources/actor.glb"
        if((Get-ClientDigest "$resources/actor.glb") -cne $models[$style].glb){throw "GLB changed for $style"}
        $modes=if($Play){$mode}else{@($mode,'display')}
        foreach($pass in $modes){
            @{outfit=$style;mode=$pass;followDisplay=$false;applicationId='com.neko233.wanxi';debugConsole=$false} |
                ConvertTo-Json -Compress|Set-Content "$resources/player.json" -Encoding utf8NoBOM
            if($Play){Write-Host 'W / S move, R stop, Q crouch, Space jump, drag a cuff with the mouse, Esc quit'}
            & $exe 2>&1 | Tee-Object -FilePath "$target/$style.$pass.log" |Out-Host
            if($LASTEXITCODE){throw "MacMetalPlayer failed for $style. See $run/$style.$pass.log"}
        }
        if((Get-ClientDigest "$src.glb") -cne $models[$style].glb -or
           (Get-ClientDigest "$src.vproject") -cne $models[$style].project -or
           (Get-ClientDigest "$src.vbuilder") -cne $models[$style].source.scene -or
           (Get-ClientDigest "$src.actions.json") -cne $models[$style].source.bank){throw "Project changed during $style"}
        if(!$Play){
            $proof.display[$style]=Test-ClientFrames $resources $style $Preview.IsPresent $models[$style].source.triangles
            foreach($file in Get-ChildItem -LiteralPath $resources -Filter "$style.client.*"){
                $proof.artifacts[$file.Name]=Get-ClientDigest $file.FullName
                Move-Item -LiteralPath $file.FullName -Destination $frames
            }
            Remove-Item -LiteralPath "$resources/actor.glb"
        }
    }
    $proof | ConvertTo-Json -Depth 10|Set-Content -LiteralPath "$frames/run.json" -Encoding utf8NoBOM
    Write-Output "$run/frames"
} finally {
    foreach($name in $save.Keys){[Environment]::SetEnvironmentVariable($name,$save[$name],'Process')}
    Pop-Location
}
