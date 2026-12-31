#requires -Version 7.0
# Generate an original moving edge with the portable writer. The two system
# transcodes can also be supplied from a Mac for a Windows hardware test.
[CmdletBinding()]
param([string]$WangExe, [string]$FixtureDirectory)
$ErrorActionPreference='Stop'
$old=$env:VB_TEST_MOVIES
$mode=$env:CWANG
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $w=& "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
    $env:CWANG=& "$PSScriptRoot/wang-mode.ps1" -Profile Application
    $test='tests/system_video.test.wang'
    if ($FixtureDirectory) {
        $dir=[IO.Path]::GetRelativePath("$PWD",(Resolve-Path $FixtureDirectory).Path).Replace('\','/')
        if (!$dir.StartsWith('build/')) { throw 'Use a fixture directory under build/' }
        $env:VB_TEST_MOVIES=$dir
    } else {
        if (!$IsMacOS) { throw 'Supply -FixtureDirectory with the two avconvert outputs under build/' }
        $dir='build/test-out/video-'+[guid]::NewGuid().ToString('N')
        New-Item -ItemType Directory -Path $dir | Out-Null
        $env:VB_TEST_MOVIES=$dir
        & $w build-bin $test --backend native --no-plugins -o "$dir/bin"
        if ($LASTEXITCODE) { throw 'Build fixture generator failed' }
        & "./$dir/bin/vbuilder"
        if ($LASTEXITCODE) { throw 'Generate moving edge failed' }
        & /usr/bin/afconvert -f m4af -d aac -b 128000 "$dir/clicks.wav" "$dir/clicks.m4a"
        if ($LASTEXITCODE) { throw 'AAC fixture creation failed' }
        foreach ($name in 'HighestQuality','HEVCHighestQuality') {
            & /usr/bin/avconvert --source "$dir/pattern.mp4" --preset "Preset$name" --output "$dir/$name.mp4"
            if ($LASTEXITCODE) { throw "avconvert failed for $name" }
        }
        Write-Host "Reader fixtures under $dir"
    }
    & $w test $test --native --verbose
    if ($LASTEXITCODE) { throw 'System MP4 motion test failed' }
} finally {
    $env:VB_TEST_MOVIES=$old
    $env:CWANG=$mode
    Pop-Location
}
