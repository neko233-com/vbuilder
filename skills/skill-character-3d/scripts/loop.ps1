#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory,Position=0)][string]$Scene,
    [ValidateSet('Headless','Gui')][string]$Mode='Headless',
    [string]$Patch, [string]$Publish, [string]$Focus, [string]$Views, [string]$Previous,
    [ValidateSet('None','Overlay','Front','Back','Left','Right','Iso','Quad')][string]$Image='None',
    [ValidateSet('Studio','Cel')][string]$Shading='Studio',
    [string]$Binary, [string]$Editor, [string]$WangExe=$env:WANG_EXE
)
$ErrorActionPreference='Stop'
if (!$IsWindows -and !$IsMacOS) { throw 'Windows x64 or macOS arm64 required' }
if (!(Test-Path -LiteralPath $Scene -PathType Leaf) -or $Scene -notmatch '\.(vproject|vbuilder)$') {
    throw 'Choose a saved .vproject or .vbuilder'
}
function Resolve-Tool([string]$Path,[string]$Name) {
    if ($Path) { return (Resolve-Path -LiteralPath $Path).Path }
    $local="build/bin/$Name"+$(if ($IsWindows) {'.exe'} else {''})
    if (Test-Path -LiteralPath $local -PathType Leaf) { return (Resolve-Path -LiteralPath $local).Path }
    return (Get-Command $Name -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
}
if ($Mode -eq 'Gui') {
    if ($Patch -or $Publish -or $Focus -or $Views -or $Previous -or $Image -ne 'None') { throw 'GUI opens the saved scene only; run edits in Headless mode.' }
    $app=Resolve-Tool $Editor 'vbuilder'
    $path=(Resolve-Path -LiteralPath $Scene).Path
    if ($path.Contains('"')) { throw 'Invalid editor path' }
    # Explicit interactive window; return the terminal to the headless worker.
    Start-Process -FilePath $app -ArgumentList ('"'+$path+'" --shading '+$Shading.ToLowerInvariant()) -WorkingDirectory $PWD.Path
    return
}
if ($Shading -eq 'Cel' -and $Image -in 'None','Overlay') { throw 'Choose a shaded -Image such as Front; measurements and overlays have no style.' }
if (!$WangExe -and $IsWindows) { $WangExe=[Environment]::GetEnvironmentVariable('WANG_EXE','User') }
$w = if ($WangExe) { (Resolve-Path -LiteralPath $WangExe).Path }
     else { (Get-Command wang -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source }
$cli=Resolve-Tool $Binary 'vbuilder-cli'
if ([IO.Path]::GetFileNameWithoutExtension($cli) -eq 'vbuilder') { throw 'Headless needs vbuilder-cli, not the desktop app' }
$folder='build/character-loop/'+[guid]::NewGuid().ToString('N')
function Project-File([string]$Path) {
    if (!$Path) { return '-' }
    $rel=(Resolve-Path -LiteralPath $Path -Relative).Replace('\','/')
    if (!$rel.StartsWith('./')) { throw 'Run from the project root; use files inside that project.' }
    return $rel
}
$inputs=@((Project-File $Scene),(Project-File $Patch),(Project-File $Publish),("focus="+$Focus),(Project-File $Views),$Image.ToLowerInvariant(),(Project-File $Previous))
New-Item -ItemType Directory -Path $folder | Out-Null
& $w run "$PSScriptRoot/loop.wang" -- $cli $folder @inputs $Shading.ToLowerInvariant()
if ($LASTEXITCODE) { throw "Character loop stopped. Check $folder" }
