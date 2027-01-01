#requires -Version 7.0
# Copy just the BlackEngine world, scene and collision code for a trusted
# build. Return absolute paths for stage-imports.ps1 -EngineFiles.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$EngineRoot,
    [Parameter(Mandatory)][string]$Output
)
$ErrorActionPreference='Stop'
if($Output -notmatch '^build/[a-zA-Z0-9_-]+$'){throw 'Expected build/name'}
$root=(Resolve-Path -LiteralPath $EngineRoot).Path
$target=Get-Item -LiteralPath $Output
if(!$target.PSIsContainer -or $target.LinkType){throw 'Expected a plain stage directory'}
$files=@(
    'core/Bmath','core/Image','core/Png','core/Deflate','core/Texture',
    'core/TextureBc','core/TextureBc7','core/TextureBc7Tables','core/TextureEtc2',
    'core/TextureAstc','core/TextureAstcColor','core/TextureAstcWeights',
    'core/Scene','core/Component','core/GameObject','scene/SceneStack',
    'physics/StaticSweep','physics/Physics3d'
)
foreach($relative in $files){
    $path="src/$relative.wang"
    $out=Join-Path $target.FullName $path
    $null=New-Item -ItemType Directory -Force (Split-Path -Parent $out)
    if(Test-Path -LiteralPath $out){throw "Refusing to replace $out"}
    Copy-Item -LiteralPath "$root/$path" -Destination $out
    $out
}
