#requires -Version 7.0
# Translate source identities only in a build/ copy. Never edit the package cache.
[CmdletBinding(DefaultParameterSetName='Gui')]
param([string]$WangExe,
      [Parameter(ParameterSetName='Engine',Mandatory)][string[]]$EngineFiles)
$ErrorActionPreference='Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Core
$repo=Split-Path -Parent $PSScriptRoot
$wang=& "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
if (!$env:WANG_HOME) { $env:WANG_HOME=Join-Path $repo 'build/wang-home' }
Push-Location $repo
$scratch = 'build/import-stage-' + [guid]::NewGuid().ToString('N')
$created=$null
try {
    $created = New-Item -ItemType Directory -Path $scratch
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
            $path="$scratch/$name"
            $source=git -C $pkg show "$($commit):src/$name"
            if ($LASTEXITCODE) { throw "Cannot read $name from Gui" }
            [IO.File]::WriteAllText((Join-Path $repo $path),($source -join "`n")+"`n")
            $files+=$path
        }
    }
    $out="$scratch/bin"
    & $wang build-bin scripts/StageImports.wang --backend native --no-plugins -o $out
    if ($LASTEXITCODE) { throw 'Failed to build dependency import adapter' }
    $exe=if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
    & (Join-Path $out $exe) @files
    if ($LASTEXITCODE) { throw 'Failed to stage dependency imports' }
    if (!$EngineFiles) {
        Copy-Item -LiteralPath src/Tablet.wang -Destination "$scratch/VBuilderPen.wang"
        $files+="$scratch/VBuilderPen.wang"
        # Keep raw upstream imports out of the active module tree. Publish
        # the entry last so a cold reader cannot observe missing siblings.
        foreach ($file in ($files | Sort-Object { [int]($_ -ceq "$scratch/gui.wang") })) {
            $target=Join-Path $folder.FullName ([IO.Path]::GetFileName($file))
            $sourcePath=Join-Path $repo $file
            if (Test-Path -LiteralPath $target) {
                if ((Get-Item -LiteralPath $target -Force).LinkType) { throw "Refusing linked file $target" }
                if ((Get-FileHash -LiteralPath $sourcePath).Hash -eq (Get-FileHash -LiteralPath $target).Hash) { continue }
            }
            [IO.File]::Move($sourcePath,$target,$true)
        }
    }
} finally {
    try { if ($created) { Remove-Item -LiteralPath $created.FullName -Recurse -Force } }
    finally { Pop-Location }
}
} finally { $env:CWANG = $previousWangMode }
