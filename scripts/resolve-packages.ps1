#requires -Version 7.0
# Wang's typed cache must contain the locked revisions before an offline get.
[CmdletBinding()]
param([string]$WangExe)
$ErrorActionPreference='Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Core
$repo=Split-Path -Parent $PSScriptRoot
$wang=& "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
if (!$env:WANG_HOME) { $env:WANG_HOME=Join-Path $repo 'build/wang-home' }
Push-Location $repo
try {
    $locked=Get-Content -Raw -LiteralPath wang.lock
    $report=& $wang get . 2>&1
    if ($LASTEXITCODE) {
        if ("$report" -notmatch 'missing typed Git cache|cannot restore pinned commit offline') {
            throw "Locked get failed: $report"
        }
        # Preinstall transitive branch snapshots before the tagged packages
        # that require them. Never advance a ref to satisfy a cold checkout.
        $boot=New-Item -ItemType Directory -Path ("build/package-install-"+[guid]::NewGuid().ToString('N'))
        $priorPackageHome=$env:WANG_HOME
        try {
            $leaf=New-Item -ItemType Directory -Path (Join-Path $boot 'branches')
            $direct=New-Item -ItemType Directory -Path (Join-Path $boot 'direct')
            $env:WANG_HOME=Join-Path $boot 'cache'
            $header=(Get-Content -Raw -LiteralPath wang.toml).Split('[dependencies]')[0]
            $manifest=@($header.TrimEnd(),'[dependencies]')
            $branches=@()
            $tags=@()
            foreach ($block in ($locked -split '\[\[packages\]\]' | Select-Object -Skip 1)) {
                if ($block -cnotmatch '(?s)^\s*name = "([A-Za-z][A-Za-z0-9_]*)"\s+git = "(https://github.com/neko233-com/wang-[a-z0-9-]+)"\s+selector = "(branch|tag)"\s+tag = "([A-Za-z0-9._/-]+)"\s+commit = "([a-f0-9]{40})"\s*$') { throw 'Invalid package pin' }
                $aliasName,$url,$selector,$ref,$pin=$Matches[1..5]
                if ($selector -eq 'branch') {
                    $manifest+="$aliasName = { git = ""$url"", branch = ""$ref"" }"
                    $branches+=@('--install',$aliasName,'--commit',$pin)
                } else {
                    $tags+=@('--install',$aliasName,'--commit',$pin)
                }
            }
            if ($branches.Count) {
                [IO.File]::WriteAllText((Join-Path $leaf 'wang.toml'),($manifest -join [Environment]::NewLine))
                $fetch=& $wang get $leaf.FullName @branches --reachable 2>&1
                if ($LASTEXITCODE) { throw "Branch installation failed: $fetch" }
            }
            Copy-Item -LiteralPath wang.toml -Destination $direct.FullName
            # Supply exact direct branch identities so Wang can look up their
            # installed slots without using --reachable on a tag.
            [IO.File]::WriteAllText((Join-Path $direct 'wang.lock'),($locked -replace '^version = 2','version = 3'))
            $fetch=& $wang get $direct.FullName @tags 2>&1
            if ($LASTEXITCODE) { throw "Direct dependency installation failed: $fetch" }
            $fresh=Get-Content -Raw -LiteralPath (Join-Path $direct 'wang.lock')
            if (($fresh -replace '^version = 3','version = 2').Replace([string][char]13,'') -cne $locked.Replace([string][char]13,'')) { throw 'Resolved dependency graph differs from wang.lock' }
            # Wang records a typed selector on every verified checkout.
            # Publish those repositories intact, never rewrite the stamps.
            $root=New-Item -ItemType Directory -Force -Path (Join-Path $priorPackageHome 'pkg')
            if ($root.LinkType) { throw 'Refusing linked package directory' }
            foreach ($line in $fetch) {
                $src="$line".Trim()
                if ($src -notmatch '[/\\]installed-v1[/\\][a-f0-9]{64}[/\\]repo$') { continue }
                $source=Get-Item -LiteralPath $src -Force
                if ($source.LinkType -or $source.Parent.Parent.Parent.FullName -ne (Join-Path $env:WANG_HOME 'pkg')) { throw "Unexpected package path $src" }
                $stamp=git -C $src config --local --no-includes --get wang.selector-tip
                if ($LASTEXITCODE -or $stamp -cnotmatch '^(selector-v2-[0-9a-f]{64}):([0-9a-f]{40})$') { throw "Invalid selector in $src" }
                $dest=Join-Path $root $Matches[1]
                $pin=$Matches[2]
                if ((git -C $src rev-parse HEAD) -cne $pin) { throw "Unexpected package revision in $src" }
                if (!(Test-Path -LiteralPath $dest)) {
                    try { [IO.Directory]::Move($src,$dest); continue }
                    catch [IO.IOException] { if (!(Test-Path -LiteralPath $dest)) { throw } }
                }
                $slot=Get-Item -LiteralPath $dest -Force
                if ($slot.LinkType -or !$slot.PSIsContainer -or (git -C $dest remote get-url origin) -cne (git -C $src remote get-url origin)) { throw "Unexpected package origin in $dest" }
                git -C $dest cat-file -e "$pin^{commit}" 2>$null
                if ($LASTEXITCODE) {
                    git -C $dest fetch --no-tags --no-recurse-submodules --no-write-fetch-head $src $pin
                    if ($LASTEXITCODE) { throw "Cannot restore $pin" }
                }
            }
        } finally {
            $env:WANG_HOME=$priorPackageHome
            Remove-Item -LiteralPath $boot.FullName -Recurse -Force
        }
        $report=& $wang get . 2>&1
        if ($LASTEXITCODE) { throw "Locked get failed after bootstrap: $report" }
    }
    if ((Get-Content -Raw -LiteralPath wang.lock) -cne $locked) { throw 'Dependency resolution changed wang.lock' }
    $report
} finally { Pop-Location }
} finally { $env:CWANG = $previousWangMode }
