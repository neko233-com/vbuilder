#requires -Version 7.0
param([string]$WangExe=$env:WANG_EXE)
$ErrorActionPreference='Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $lock=Get-Content wang.lock -Raw
    if ($lock -notmatch '(?s)name = "Pdf"[^[]*?commit = "([a-f0-9]{40})"') { throw 'Missing Pdf dependency' }
    $pin=$Matches[1]
    $paths=& ./scripts/resolve-packages.ps1 -WangExe $WangExe
    foreach ($line in $paths) {
        $dir="$line".Trim()
        if (!(Test-Path -LiteralPath "$dir/scripts/setup.ps1")) { continue }
        if ((git -C $dir rev-parse HEAD) -ne $pin) { continue }
        if (git -C $dir status --porcelain -- scripts/setup.ps1) { throw 'Modified PDF provider installer' }
        & "$dir/scripts/setup.ps1" -Destination 'build/pdfium'
        return
    }
    throw 'Missing pinned wang-pdf installer'
} finally { Pop-Location }
