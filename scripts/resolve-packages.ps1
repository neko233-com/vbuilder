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
        if ("$report" -notmatch 'missing typed Git cache|cannot restore pinned commit offline') { throw "Locked get failed: $report" }
        # Refresh only a scratch manifest. Never update the project lock.
        $boot=New-Item -ItemType Directory -Force build/.package-bootstrap
        if ($boot.LinkType) { throw 'Unexpected package staging directory' }
        foreach ($file in 'wang.toml','wang.lock') {
            $path=Join-Path $boot.FullName $file
            if ((Test-Path -LiteralPath $path) -and (Get-Item -LiteralPath $path -Force).LinkType) { throw "Refusing linked file $path" }
        }
        Copy-Item -LiteralPath wang.toml -Destination $boot.FullName -Force
        $fetch=& $wang get --update $boot.FullName 2>&1
        if ($LASTEXITCODE) { throw "Dependency bootstrap failed: $fetch" }
        $origins=@{}
        $root=Get-Item -LiteralPath "$env:WANG_HOME/pkg" -Force
        foreach ($line in $fetch) {
            $path="$line".Trim()
            if ($path -notmatch '[/\\]selector-v2-[0-9a-f]{64}$') { continue }
            $slot=Get-Item -LiteralPath $path -Force
            if (!$slot.PSIsContainer -or $slot.LinkType -or $slot.Parent.FullName -ne $root.FullName) { throw "Unexpected package cache $path" }
            $url=& git -C $path remote get-url origin
            if ($LASTEXITCODE -or $origins.ContainsKey($url)) { throw "Unexpected package origin $url" }
            $origins[$url]=$path
        }
        foreach ($block in ($locked -split '\[\[packages\]\]')) {
            if ($block -notmatch 'git\s*=\s*"([^"]+)"') { continue }
            $url=$Matches[1]
            if (!$origins.ContainsKey($url) -or $block -cnotmatch 'commit\s*=\s*"([a-f0-9]{40})"') { throw "Missing locked package $url" }
            $pin=$Matches[1]
            $path=$origins[$url]
            $head=& git -C $path rev-parse HEAD
            if ($LASTEXITCODE) { throw "Cannot verify $url" }
            if ($head -ceq $pin) { continue }
            if ($block -notmatch 'selector\s*=\s*"branch"') { throw "Tag drift for $url at $head, expected $pin" }
            & git -C $path cat-file -e "$pin^{commit}" 2>$null
            if ($LASTEXITCODE) {
                & git -C $path fetch --depth=1 --no-tags --no-recurse-submodules --no-write-fetch-head origin $pin
                if ($LASTEXITCODE) { throw "Cannot restore $pin from $url" }
            }
        }
        $report=& $wang get . 2>&1
        if ($LASTEXITCODE) { throw "Locked get failed after bootstrap: $report" }
    }
    if ((Get-Content -Raw -LiteralPath wang.lock) -cne $locked) { throw 'Dependency resolution changed wang.lock' }
    $report
} finally { Pop-Location }
} finally { $env:CWANG = $previousWangMode }
