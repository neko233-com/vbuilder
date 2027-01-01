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
    foreach($file in 'WanxiRoom','WanxiLight','WanxiPages','WanxiPony','WanxiClient'){Copy-Item "integration/client/$file.wang" $Target}
    $hashes
}

function Get-PonyStep([object[]]$Rows,[string]$Field) {
    $peak=0.0
    for($i=1;$i -lt $Rows.Count;$i++){
        $a=$Rows[$i-1].$Field
        $b=$Rows[$i].$Field
        for($k=0;$k -lt 24;$k+=3){
            $x=$b[$k]-$a[$k]
            $y=$b[$k+1]-$a[$k+1]
            $z=$b[$k+2]-$a[$k+2]
            $peak=[math]::Max($peak,[math]::Sqrt($x*$x+$y*$y+$z*$z))
        }
    }
    if(![double]::IsFinite($peak)){throw "Invalid ponytail trajectory $Field"}
    $peak
}

function Test-PlayerHair($Rows,$Checked,$Display) {
    $rootStep=Get-PonyStep $Rows 'pony_root_drift_cm'
    $tipStep=Get-PonyStep $Rows 'pony_tip_delta_cm'
    $audit=$Checked.pony
    if($Checked.cel_hair_vertices -lt 1 -or $Display.cel_hair_vertices -ne $Checked.cel_hair_vertices -or
       $audit.frames -ne 270 -or $Display.pony.frames -ne 270 -or $audit.mapping.Count -ne 8 -or
       ($audit.mapping.name -join ',') -cne (([char[]](97..104) |ForEach-Object {"hair_tail_$_"}) -join ',') -or
       ($audit.mapping|ConvertTo-Json -Compress) -cne ($Display.pony.mapping|ConvertTo-Json -Compress) -or
       $audit.max_skin_error_cm -ge 0.001 -or $Display.pony.max_skin_error_cm -ge 0.001 -or
       $audit.max_root_drift_cm -gt 0.8 -or $audit.min_tie_inset_cm -le 0 -or
       $rootStep -gt 0.35 -or $tipStep -gt 12 -or
       $audit.tie_plane_tests -lt 8*270 -or $audit.edge_tests -lt 8*270 -or
       $audit.max_edge_ratio -gt 1.5 -or $audit.min_edge_ratio -lt 0.5) {
        throw "Ponytail attachment, mesh or skin failed. See $($audit | ConvertTo-Json -Depth 3 -Compress)"
    }
    # Exclude the six ticks of crossfade. Compare each tip with its own
    # settled location in the same state, after removing rigid head motion.
    $states=[ordered]@{}
    foreach($state in 'run','jump','land','crouch','reverse'){
        $segment=@($Rows | Where-Object state -CEQ $state | Select-Object -Skip 6)
        if($segment.Count -lt 4){throw "Short ponytail sample in $state"}
        $start=$segment[0]
        $excursions=@(for($k=0;$k -lt 24;$k+=3){
            $peak=0.0
            for($i=1;$i -lt $segment.Count;$i++){
                $f=$segment[$i]
                if($f.tick -ne $start.tick+$i){throw "Discontinuous ponytail sample in $state"}
                $x=$f.pony_tip_delta_cm[$k]-$start.pony_tip_delta_cm[$k]
                $y=$f.pony_tip_delta_cm[$k+1]-$start.pony_tip_delta_cm[$k+1]
                $z=$f.pony_tip_delta_cm[$k+2]-$start.pony_tip_delta_cm[$k+2]
                $peak=[math]::Max($peak,[math]::Sqrt($x*$x+$y*$y+$z*$z))
            }
            if(![double]::IsFinite($peak) -or $peak -lt 0.01){throw "Rigid ponytail in $state at lock $($k/3)"}
            [math]::Round($peak,6)
        })
        $states[$state]=[ordered]@{first=$start.tick;frames=$segment.Count;excursion_cm=$excursions}
    }
    [ordered]@{
        locks=$audit.mapping.name; max_tip_delta_cm=$audit.max_tip_delta_cm
        max_root_step_cm=$rootStep; max_tip_step_cm=$tipStep
        max_root_drift_cm=$audit.max_root_drift_cm; min_tie_inset_cm=$audit.min_tie_inset_cm
        min_edge_ratio=$audit.min_edge_ratio; max_edge_ratio=$audit.max_edge_ratio; states=$states
    }
}

function Test-ClientLighting([string]$Stem,$Checked,$Display,$Rows) {
    $map=$Checked.hair_light.mapping
    $hash=Get-ClientDigest "$Stem.light.json"
    if($Checked.hair_light.shader -cne 'metal.be2.skin.cel_hair' -or $map.Count -lt 2 -or
       $Checked.hair_light.changed_by_view -le 0 -or $Checked.hair_light.changed_by_sun -le 0 -or
       $Checked.skin_dispatches -ne 273 -or $Display.skin_dispatches -ne 270 -or
       ($map|ConvertTo-Json -Compress) -cne ($Display.hair_light.mapping|ConvertTo-Json -Compress) -or
       $hash -cne (Get-ClientDigest "$Stem.display.light.json")){
        throw 'Missing view, sun or deterministic Metal hair response'
    }
    foreach($pass in $Checked,$Display){
        if($pass.hair_light.max_normal_error -gt 0.0001 -or $pass.hair_light.samples -ne 270*$map.Count){
            throw 'Invalid hair normal or sample count'
        }
    }
    $samples=Get-Content "$Stem.light.json" -Raw | ConvertFrom-Json
    if($samples.Count -ne 270){throw 'Missing lighting frames'}
    $changed=0
    $crest=0
    $picks=@()
    for($i=0;$i -lt 270;$i++){
        $f=$samples[$i]
        if($f.tick -ne $i+1 -or $f.rgb.Count -ne $map.Count -or $f.shine_x10000.Count -ne $map.Count){
            throw "Invalid light frame $i"
        }
        if($f.pick_rgb -ge 0){
            $red=[int]$f.pick_rgb -shr 16
            if($red -notin 252,253 -or $red-251 -ne $Rows[$i].grip -or !$Rows[$i].pointer_down){
                throw "Hair lighting changed fabric selection at tick $($f.tick)"
            }
            $picks+=$f.tick
        }
        $colour=$false
        $shine=$false
        for($k=0;$k -lt $map.Count;$k++){
            if($f.rgb[$k] -ge 251*65536){throw 'Hair intruded into the cuff selection codes'}
            if($i -eq 0 -or $map[$k].name -cnotlike 'hair_tail_*'){continue}
            if($f.rgb[$k] -ne $samples[$i-1].rgb[$k]){$colour=$true}
            if($f.shine_x10000[$k] -ne $samples[$i-1].shine_x10000[$k]){$shine=$true}
        }
        if($colour){$changed++}
        if($shine){$crest++}
    }
    if(($picks -join ',') -cne '22,61,127,180'){throw 'Unexpected pick pass result'}
    if($changed -lt 100 -or $crest -lt 100){throw 'Static ponytail colour or highlights'}
    [ordered]@{
        trace=$hash; samples=$Checked.hair_light.samples; batches=$map.Count; cuff_pick_ticks=$picks
        tail_colour_changes=$changed; tail_highlight_changes=$crest
        changed_by_view=$Checked.hair_light.changed_by_view; changed_by_sun=$Checked.hair_light.changed_by_sun
        max_normal_error=$Checked.hair_light.max_normal_error
    }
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
        if($rows[$i].tick -ne $i+1 -or $rows[$i].pointer_down -ne ($rows[$i].grip -gt 0) -or
           $rows[$i].pony_tip_delta_cm.Count -ne 24 -or $rows[$i].pony_root_drift_cm.Count -ne 24){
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
        throw "Player inputs, pose, cuffs or ponytail changed between checked and live rendering for $Outfit"
    }
    $intervals=@($display.submit_intervals_ms|Sort-Object)
    [ordered]@{
        trace=$digest; frames=$display.presented; window_ms=$display.window_ms
        pony=Test-PlayerHair $rows $receipt $display
        lighting=Test-ClientLighting $stem $receipt $display $rows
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
    $guideHash=if($Play){''}else{Get-ClientDigest "$actor/hair.guides.json"}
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
        $parts=if($Play){''}else{Get-ClientDigest "$src.parts.json"}
        $models[$style]=[ordered]@{source=$doc.result;glb=$glb;project=$project;parts=$parts}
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
    if(!$Play){
        Copy-Item -LiteralPath "$actor/hair.guides.json" -Destination "$resources/hair.guides.json"
        if((Get-ClientDigest "$resources/hair.guides.json") -cne $guideHash){throw 'Hair guides changed while staging'}
    }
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
        drivers=@{}; artifacts=@{}; display=@{}; hair_guides=$guideHash
    }
    foreach($file in Get-ChildItem -LiteralPath $target -Filter '*.wang'){
        $proof.drivers[$file.Name]=Get-ClientDigest $file.FullName
    }
    foreach($style in $jobs){
        $src="$actor/$style"
        Copy-Item "$src.glb" "$resources/actor.glb"
        if(!$Play){
            Copy-Item -LiteralPath "$src.parts.json" -Destination "$resources/actor.parts.json"
            if((Get-ClientDigest "$resources/actor.parts.json") -cne $models[$style].parts){throw "Part mapping changed for $style"}
        }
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
            if((Get-ClientDigest "$src.parts.json") -cne $models[$style].parts){throw "Part mapping changed during $style"}
            Remove-Item -LiteralPath "$resources/actor.glb","$resources/actor.parts.json"
        }
    }
    if(!$Play -and (Get-ClientDigest "$actor/hair.guides.json") -cne $guideHash){throw 'Hair guides changed during replay'}
    $proof | ConvertTo-Json -Depth 10|Set-Content -LiteralPath "$frames/run.json" -Encoding utf8NoBOM
    Write-Output "$run/frames"
} finally {
    foreach($name in $save.Keys){[Environment]::SetEnvironmentVariable($name,$save[$name],'Process')}
    Pop-Location
}
