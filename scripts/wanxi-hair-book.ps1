#requires -Version 7.0
# Build the local non-commercial hair plates, search index and print PDF.
[CmdletBinding()]
param(
    [string]$Output=('build/wanxi-hair-'+[guid]::NewGuid().ToString('N')),
    [string]$WangExe=$env:WANG_EXE,
    [string]$Browser,
    [string]$Scene='examples/characters/wanxi/wanxi.vbuilder'
)
$ErrorActionPreference='Stop'
$old=@{}
foreach($key in 'CWANG','TMP','TEMP','TMPDIR') { $old[$key]=[Environment]::GetEnvironmentVariable($key,'Process') }
Push-Location (Split-Path -Parent $PSScriptRoot)
$tool=$null
try {
    $arch=[Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture
    if (!(($IsMacOS -and $arch -eq 'Arm64') -or ($IsWindows -and $arch -eq 'X64'))) { throw 'Use macOS arm64 or Windows x64' }
    if ($Output -cnotmatch '^build/[A-Za-z0-9_-]+$' -or (Test-Path -LiteralPath $Output)) { throw 'Choose a new build/name folder' }
    $src='examples/characters/wanxi'
    $file=Get-Item -LiteralPath $Scene
    $Scene=[IO.Path]::GetRelativePath($PWD.Path,$file.FullName).Replace('\','/')
    if ($file.PSIsContainer -or $file.Extension -ne '.vbuilder' -or $Scene.StartsWith('../') -or [IO.Path]::IsPathRooted($Scene)) {
        throw 'Choose a Wanxi .vbuilder under the repository root'
    }
    $w=& ./scripts/resolve-wang.ps1 -WangExe $WangExe
    $provider=& ./scripts/wang-mode.ps1 -Profile Application
    $folder=New-Item -ItemType Directory -Path ('build/plate-tools-'+[guid]::NewGuid().ToString('N'))
    $tool='build/'+$folder.Name
    $env:TMPDIR=$env:TMP=$env:TEMP=$folder.FullName
    $exe=if ($IsWindows) {'vbuilder.exe'} else {'vbuilder'}
    Write-Host "HairBook CWANG=0, DetailViews CWANG=$provider"
    $env:CWANG='0'
    & $w check "$src/HairBook.wang" && & $w build-bin "$src/HairBook.wang" --backend native --no-plugins -o "$tool/book"
    if ($LASTEXITCODE) { throw 'Book compiler failed' }
    & "$tool/book/$exe" prepare $Output $Scene
    if ($LASTEXITCODE) { throw 'Cannot collect camera rows' }
    $env:CWANG=$provider
    & $w check scripts/DetailViews.wang && & $w build-bin scripts/DetailViews.wang --backend native --no-plugins -o "$tool/views"
    if ($LASTEXITCODE) { throw 'Detail view compiler failed' }
    & "$tool/views/$exe" $Scene "$Output/shots.txt" "$Output/plates"
    if ($LASTEXITCODE) { throw 'GPU capture failed' }
    $env:CWANG='0'
    & "$tool/book/$exe" index $Output $Scene
    if ($LASTEXITCODE) { throw 'Scene and plate index disagree' }
    & ./scripts/print-model-book.ps1 -Folder $Output -Browser $Browser
} finally {
    foreach ($key in $old.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key],'Process') }
    if ($tool -and (Test-Path -LiteralPath $tool)) { Remove-Item -LiteralPath $tool -Recurse -Force }
    Pop-Location
}
