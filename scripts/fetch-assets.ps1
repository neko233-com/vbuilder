#requires -Version 7.0
<#
.SYNOPSIS
  Fetch external binary test/asset models on demand with SHA-256 verification.
.DESCRIPTION
  Manifest schema: vbuilder.assets/1 (schema, items: [{name, url, sha256, bytes, ...}]).
  Binary files are written ONLY to -CacheDir (gitignored by convention), never into source folders.
  Supports https://, file:// and local relative paths. Works offline via -VerifyOnly / -Offline.
.PARAMETER Manifest
  Local path or https:// URL to an external asset manifest. Defaults to assets/external.json
  next to the current directory or next to the repository root.
.PARAMETER CacheDir
  Directory where verified files are cached. Defaults to .cache/assets next to the manifest.
.PARAMETER Only
  Optional item names to fetch (filters manifest items by name).
.PARAMETER VerifyOnly
  Do not download anything; only verify files already present in CacheDir.
.PARAMETER Offline
  Never touch the network; local file:// sources may still be copied unless -VerifyOnly is set.
.PARAMETER Retries`n  Download attempts per item on network or hash failure. Default 3.`n.PARAMETER IncludeBundle
  Also fetch the optional manifest "bundle" archive (if present).
.PARAMETER Json
  Emit JSON-only output (plus the single-line FETCH-ASSETS-RESULT summary).
#>
param(
    [string]$Manifest = "",
    [string]$CacheDir = "",
    [string[]]$Only = @(),
    [switch]$VerifyOnly,
    [switch]$Offline,
    [switch]$IncludeBundle,
    [int]$Retries = 3,
    [int]$TimeoutSec = 120,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$results = [System.Collections.Generic.List[object]]::new()
$overallOk = $true
$resolvedManifestDir = (Get-Location).Path

function Get-Sha256Lower([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-UrlFileName([string]$Url) {
    $clean = $Url.Split('?')[0].TrimEnd('/')
    $idx = $clean.LastIndexOfAny(@([char]'/', [char]'\'))
    if ($idx -ge 0) { return $clean.Substring($idx + 1) }
    return $clean
}

function Save-SourceToTemp([string]$Url, [string]$BaseDir, [string]$TempPath, [int]$TimeoutSec = 120) {
    if ($Url -match '^https?://') {
        Invoke-WebRequest -Uri $Url -OutFile $TempPath -UseBasicParsing -TimeoutSec $TimeoutSec | Out-Null
        return
    }
    $localSrc = $Url
    if ($Url.StartsWith('file://')) {
        $localSrc = ([System.Uri]$Url).LocalPath
    } elseif (-not [System.IO.Path]::IsPathRooted($Url)) {
        $localSrc = Join-Path $BaseDir $Url
    }
    if (-not (Test-Path -LiteralPath $localSrc -PathType Leaf)) {
        throw "source file not found: $localSrc"
    }
    Copy-Item -LiteralPath $localSrc -Destination $TempPath -Force
}

function Process-Entry([string]$Name, [string]$Url, [string]$ExpectedSha, [int64]$ExpectedBytes, [string]$FileNameOverride = "") {
    $fname = if ($FileNameOverride -ne '') { $FileNameOverride } else { Get-UrlFileName $Url }
    $dest = Join-Path $CacheDir $fname
    $sha = if ($ExpectedSha) { $ExpectedSha.ToLowerInvariant() } else { '' }
    $status = 'failed'
    $ok = $false
    $err = ''
    try {
        if (Test-Path -LiteralPath $dest -PathType Leaf) {
            $have = Get-Sha256Lower $dest
            $lenOk = ($ExpectedBytes -le 0) -or ((Get-Item -LiteralPath $dest).Length -eq $ExpectedBytes)
            if (($sha -eq '' -or $have -eq $sha) -and $lenOk) {
                $status = 'cached'
                $ok = $true
            } elseif ($VerifyOnly) {
                $status = 'hash_mismatch'
                $err = "cached file hash mismatch: $have != $sha"
            }
        } elseif ($VerifyOnly) {
            $status = 'missing'
            $err = "file missing in cache (run without -VerifyOnly to download)"
        }

        if (-not $ok -and -not $VerifyOnly) {
            if ($Offline -and ($Url -match '^https?://')) {
                $status = 'offline_skipped'
                $err = "network disabled by -Offline"
            } else {
                if (-not (Test-Path -LiteralPath $CacheDir)) {
                    New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
                }
                $tmp = "$dest.$PID.part"
                $maxAttempts = [Math]::Max(1, $Retries)
                for ($attempt = 1; $attempt -le $maxAttempts -and -not $ok; $attempt++) {
                    try {
                        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
                        Save-SourceToTemp -Url $Url -BaseDir $resolvedManifestDir -TempPath $tmp -TimeoutSec $TimeoutSec
                        $got = Get-Sha256Lower $tmp
                        $gotLen = (Get-Item -LiteralPath $tmp).Length
                        if ($sha -ne '' -and $got -ne $sha) {
                            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
                            $status = 'hash_mismatch'
                            $err = "downloaded SHA-256 mismatch: $got != $sha"
                        } elseif ($ExpectedBytes -gt 0 -and $gotLen -ne $ExpectedBytes) {
                            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
                            $status = 'size_mismatch'
                            $err = "size mismatch: $gotLen != $ExpectedBytes"
                        } else {
                            Move-Item -LiteralPath $tmp -Destination $dest -Force
                            $status = if (Test-Path -LiteralPath $dest) { 'downloaded' } else { 'failed' }
                            $ok = ($status -eq 'downloaded')
                        }
                    } catch {
                        $status = 'error'
                        $err = $_.Exception.Message
                        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
                    }
                    if (-not $ok -and $attempt -lt $maxAttempts) {
                        Start-Sleep -Seconds ([Math]::Min(5, [Math]::Pow(2, $attempt - 1)))
                    }
                }
            }
        }
    } catch {
        $status = 'error'
        $err = $_.Exception.Message
        $tmp = "$dest.$PID.part"
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
    if (-not $ok) { $script:overallOk = $false }
    $results.Add([pscustomobject]@{
        name = $Name
        file = $fname
        path = $dest
        status = $status
        ok = $ok
        error = $err
    })
    if (-not $Json) {
        Write-Host ("{0,-11} {1} {2}" -f $status, $fname, $(if ($err) { "($err)" } else { '' })).TrimEnd()
    }
}

# Resolve manifest location and content
try {
    if ([string]::IsNullOrWhiteSpace($Manifest)) {
        $candLocal = Join-Path (Get-Location).Path 'assets/external.json'
        $candRepo = Join-Path (Split-Path -Parent $PSScriptRoot) 'assets/external.json'
        if (Test-Path -LiteralPath $candLocal -PathType Leaf) { $Manifest = $candLocal }
        elseif (Test-Path -LiteralPath $candRepo -PathType Leaf) { $Manifest = $candRepo }
        else { throw "no external manifest found (pass -Manifest <path-or-url>)" }
    }

    $mObj = $null
    if ($Manifest -match '^https?://') {
        if ($Offline) { throw "cannot load remote manifest in -Offline mode" }
        if ([string]::IsNullOrWhiteSpace($CacheDir)) {
            $CacheDir = Join-Path (Get-Location).Path '.cache/assets'
        }
        $mText = (Invoke-WebRequest -Uri $Manifest -UseBasicParsing -TimeoutSec 60).Content
        $mObj = $mText | ConvertFrom-Json
        $resolvedManifestDir = (Get-Location).Path
    } else {
        $mPath = $Manifest
        if (-not [System.IO.Path]::IsPathRooted($mPath)) { $mPath = Join-Path (Get-Location).Path $mPath }
        if (-not (Test-Path -LiteralPath $mPath -PathType Leaf)) { throw "manifest not found: $mPath" }
        $mPath = (Resolve-Path -LiteralPath $mPath).Path
        $resolvedManifestDir = Split-Path -Parent $mPath
        $mObj = Get-Content -LiteralPath $mPath -Raw | ConvertFrom-Json
        if ([string]::IsNullOrWhiteSpace($CacheDir)) {
            # Default: <projectRoot>/.cache/assets when manifest lives in <root>/assets/
            $parentDir = Split-Path -Parent $resolvedManifestDir
            if ((Split-Path -Leaf $resolvedManifestDir) -eq 'assets') {
                $CacheDir = Join-Path $parentDir '.cache/assets'
            } else {
                $CacheDir = Join-Path $resolvedManifestDir '.cache/assets'
            }
        }
    }

    if ($null -eq $mObj.schema -or $mObj.schema -ne 'vbuilder.assets/1') {
        throw "unsupported manifest schema (expected vbuilder.assets/1)"
    }
    if (-not (Test-Path -LiteralPath $CacheDir)) {
        New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
    }
    $CacheDir = (Resolve-Path -LiteralPath $CacheDir).Path

    $items = @($mObj.items)
    foreach ($it in $items) {
        $nm = if ($null -ne $it.PSObject.Properties["name"] -and -not [string]::IsNullOrWhiteSpace([string]$it.name)) { [string]$it.name } else { [string]$it.id }
        if ($Only.Count -gt 0) {
            $idKey = if ($null -ne $it.PSObject.Properties["id"]) { [string]$it.id } else { "" }
            $hit = $false
            foreach ($pat in $Only) { if ($nm -like $pat -or ($idKey -ne '' -and $idKey -like $pat)) { $hit = $true; break } }
            if (-not $hit) { continue }
        }
        $url = [string]$it.url
        $bytes = 0L
        if ($null -ne $it.bytes) { $bytes = [int64]$it.bytes }
        Process-Entry -Name $nm -Url $url -ExpectedSha ([string]$it.sha256) -ExpectedBytes $bytes
    }

    if ($IncludeBundle -and $null -ne $mObj.bundle -and $null -ne $mObj.bundle.url) {
        $bUrl = [string]$mObj.bundle.url
        $bBytes = 0L
        if ($null -ne $mObj.bundle.bytes) { $bBytes = [int64]$mObj.bundle.bytes }
        $bName = if ($null -ne $mObj.bundle.name) { [string]$mObj.bundle.name } else { "" }
        Process-Entry -Name '__bundle__' -Url $bUrl -ExpectedSha ([string]$mObj.bundle.sha256) -ExpectedBytes $bBytes -FileNameOverride $bName
    }
} catch {
    $overallOk = $false
    $results.Add([pscustomobject]@{ name = '<manifest>'; file = ''; path = ''; status = 'manifest_error'; ok = $false; error = $_.Exception.Message })
    if (-not $Json) { Write-Host "manifest error: $($_.Exception.Message)" }
}

$downloaded = @($results | Where-Object { $_.status -eq 'downloaded' }).Count
$cached = @($results | Where-Object { $_.status -eq 'cached' }).Count
$failed = @($results | Where-Object { -not $_.ok }).Count
$summary = [ordered]@{
    schema = 'vbuilder.fetch-assets/1'
    ok = $overallOk
    cacheDir = $CacheDir
    total = $results.Count
    downloaded = $downloaded
    cached = $cached
    failed = $failed
    results = $results
}
if ($Json) {
    Write-Output ($summary | ConvertTo-Json -Depth 6 -Compress)
} else {
    $summaryJson = $summary | ConvertTo-Json -Depth 6 -Compress
    Write-Output "FETCH-ASSETS-RESULT $summaryJson"
}
exit $(if ($overallOk) { 0 } else { 1 })
