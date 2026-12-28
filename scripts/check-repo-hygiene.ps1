#requires -Version 7.0
<#
.SYNOPSIS
  Repository hygiene gates (pure PowerShell 7):
  1. Zero tracked Python scripts (.py/.pyc) — scripts must be pwsh 7 or Wang.
  2. Zero binary 3D meshes (.glb/.obj/.stl/.ply/.blend/.blend1) outside demo/ (external models live in Releases).
  3. demo/ binary meshes and any tracked file stay within size caps.
  4. Embedded scripts/fetch-assets.ps1 inside src/ProjectTemplates.wang matches the canonical file.
#>
$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot
try {
    $failures = New-Object System.Collections.Generic.List[string]
    $files = @(git ls-files --cached --others --exclude-standard)
    if ($LASTEXITCODE) { throw 'Cannot enumerate repository files' }
    # Tracked files bypass ignore rules (e.g. git add -f). Check repository
    # rules only: a developer's global excludes must not affect this gate.
    $ignoredTracked = @(git ls-files --cached --ignored --exclude-per-directory=.gitignore)
    if ($LASTEXITCODE) { throw 'Cannot check tracked files against .gitignore' }
    if ($ignoredTracked.Count) { $failures.Add("tracked files matching repository ignore rules: " + ($ignoredTracked -join ', ')) }
    $localState = @($files | Where-Object {
        $_ -match '(^|/)(\.vbuilder/|\.vbuilder-film\.lock$)|\.partial-\d' -or
        ($_ -match '(^|/)\.env($|\.)' -and $_ -notmatch '\.(example|sample|template)$')
    })
    if ($localState.Count) { $failures.Add("project state or local settings in repository: " + ($localState -join ', ')) }
    $privateData = @($files | Where-Object { $_ -match '\.(particles\.jsonl|zdict|zstd\.dict|zstd-dict)$' })
    if ($privateData.Count) { $failures.Add("particle caches or private dictionaries in repository: " + ($privateData -join ', ')) }
    $py = @($files | Where-Object { $_ -match '\.py$' -or $_ -match '\.pyc$' })
    if ($py.Count -gt 0) { $failures.Add("tracked Python files: " + ($py -join ', ')) }

    $extModels = @($files | Where-Object { $_ -match '\.(glb|obj|stl|ply|blend|blend1)$' -and $_ -notlike 'demo/*' })
    if ($extModels.Count -gt 0) { $failures.Add("binary meshes outside demo/: " + ($extModels -join ', ')) }

    $maxDemoBytes = 5MB
    $maxAnyBytes = 10MB
    foreach ($f in $files) {
        $full = Join-Path $repoRoot $f
        if (-not [System.IO.File]::Exists($full)) { continue }
        $sz = ([System.IO.FileInfo]::new($full)).Length
        if ($f -like 'demo/models/*' -and $sz -gt $maxDemoBytes) { $failures.Add("demo model too large: $f ($sz bytes)") }
        if ($sz -gt $maxAnyBytes) { $failures.Add("tracked file > 10 MB: $f ($sz bytes)") }
    }

    # Embedded fetch script sync
    $canon = (Get-Content scripts/fetch-assets.ps1 -Raw) -replace "`r`n", "`n"
    $tpl = (Get-Content src/ProjectTemplates.wang -Raw) -replace "`r`n", "`n"
    $m1 = $tpl.IndexOf('pub fn fetch_ps1_text() -> string { return r###"')
    $synced = $false
    if ($m1 -ge 0) {
        $start = $m1 + 'pub fn fetch_ps1_text() -> string { return r###"'.Length
        $end = $tpl.IndexOf('"###; }', $start)
        if ($end -gt $start) { $synced = ($tpl.Substring($start, $end - $start) -ceq $canon) }
    }
    if (-not $synced) { $failures.Add("src/ProjectTemplates.wang fetch_ps1_text is out of sync with scripts/fetch-assets.ps1") }

    $demoFiles = @($files | Where-Object { $_ -like 'demo/*' })
    $demoBytes = 0L
    foreach ($f in $demoFiles) { $full = Join-Path $repoRoot $f; if ([System.IO.File]::Exists($full)) { $demoBytes += ([System.IO.FileInfo]::new($full)).Length } }

    $ok = ($failures.Count -eq 0)
    $res = [ordered]@{ ok = $ok; tracked_files = $files.Count; demo_files = $demoFiles.Count; demo_bytes = $demoBytes; failures = @($failures) }
    Write-Host ("HYGIENE-RESULT " + ($res | ConvertTo-Json -Compress))
    if (-not $ok) { exit 1 }
    exit 0
} finally { Pop-Location }
