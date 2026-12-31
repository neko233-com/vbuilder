#requires -Version 7.0
# Translate source identities only in a build/ copy. Never edit the package cache.
[CmdletBinding(DefaultParameterSetName='Gui')]
param([string]$WangExe,
      [Parameter(ParameterSetName='Engine',Mandatory)][string[]]$EngineFiles)
$ErrorActionPreference='Stop'
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Core
$repo=Split-Path -Parent $PSScriptRoot
$wang=& "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
if (!$env:WANG_HOME) { $env:WANG_HOME=Join-Path $repo 'build/wang-home' }
Push-Location $repo
try {
    if ($EngineFiles) {
        $files=@($EngineFiles | ForEach-Object { [IO.Path]::GetRelativePath($repo,$_).Replace('\','/') })
    } else {
        $report=& "$PSScriptRoot/resolve-packages.ps1" -WangExe $wang
        $slots=@($report | ForEach-Object { "$_".Trim() } | Where-Object { $_ -match '[/\\]selector-v2-[0-9a-f]{64}$' })
        $lock=Get-Content -Raw -LiteralPath wang.lock
        if ($lock -cnotmatch '(?s)name\s*=\s*"Gui"[^[]+?commit\s*=\s*"([a-f0-9]{40})"') { throw 'No locked Gui revision' }
        $commit=$Matches[1]
        $matching=@($slots | Where-Object { (git -C $_ rev-parse HEAD) -ceq $commit })
        if ($matching.Count -ne 1) { throw "Cannot identify locked Gui cache: $report" }
        $pkg=$matching[0]
        $paths=@(git -C $pkg ls-tree --name-only "$($commit):src")
        if ($LASTEXITCODE -or 'gui.wang' -cnotin $paths) { throw 'Missing Gui entry' }
        $folder=New-Item -ItemType Directory -Force build/gui-source
        if ($folder.LinkType) { throw 'Refusing linked Gui staging directory' }
        $files=@()
        foreach ($name in $paths) {
            if ($name -cnotmatch '^[A-Za-z0-9_]+\.wang$') { continue }
            $path="build/gui-source/$name"
            if ((Test-Path -LiteralPath $path) -and (Get-Item -LiteralPath $path).LinkType) { throw "Refusing linked file $path" }
            $source=git -C $pkg show "$($commit):src/$name"
            if ($LASTEXITCODE) { throw "Cannot read $name from Gui" }
            [IO.File]::WriteAllText((Join-Path $repo $path),($source -join "`n")+"`n")
            $files+=$path
        }
    }
    $out='build/import-stage'
    & $wang build-bin scripts/StageImports.wang --backend native --no-plugins -o $out
    if ($LASTEXITCODE) { throw 'Failed to build dependency import adapter' }
    $exe=if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
    & (Join-Path $out $exe) @files
    if ($LASTEXITCODE) { throw 'Failed to stage dependency imports' }
} finally { Pop-Location }
