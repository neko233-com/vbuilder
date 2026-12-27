#requires -Version 7.0
# Shared by the local adapters and checked again by the parent process. Evidence
# is an operator-trusted statement with reproducible file bindings, not attestation.
function Get-EngineArtifact {
    param([string]$Work, [string]$Relative)
    if (!$Relative -or [IO.Path]::IsPathRooted($Relative) -or $Relative.Contains(':')) {
        throw 'Expected an engine-work relative artifact path.'
    }
    $item = $Work
    foreach ($segment in ($Relative -split '[\\/]')) {
        if (!$segment -or $segment -in @('.', '..')) { throw 'Invalid artifact path component.' }
        $item = Join-Path $item $segment
        $f = Get-Item -Force -LiteralPath $item -ErrorAction Stop
        if ($f.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) { throw 'Linked artifact refused.' }
    }
    if ($f.PSIsContainer -or $f.Length -le 0) { throw 'Missing or empty engine artifact.' }
    return [ordered]@{ path = $Relative -replace '\\','/'; sha256 = (Get-FileHash -LiteralPath $item -Algorithm SHA256).Hash.ToLowerInvariant() }
}

function Write-EngineEvidence {
    [CmdletBinding()]
    param(
        [string]$EngineLog, [switch]$Imported, [System.Collections.IDictionary]$Metrics = @{},
        [switch]$Runtime, [string]$Backend, [string]$Frame, [string]$CpuFrame,
        [Parameter(Mandatory)][string]$Reason
    )
    $work = $env:VBUILDER_FIXTURE_WORK
    if (!$work -or !$env:VBUILDER_FIXTURE_NONCE -or !$env:VBUILDER_FIXTURE_ASSET) {
        throw 'Run via scripts/engine-fixture-report.ps1 -ReviewedFixture.'
    }
    $doc = [ordered]@{
        schema = 'vbuilder.engine-evidence/1'
        nonce = $env:VBUILDER_FIXTURE_NONCE
        engine = $env:VBUILDER_FIXTURE_ENGINE
        version = $env:VBUILDER_ENGINE_VERSION
        asset_sha256 = (Get-FileHash -LiteralPath $env:VBUILDER_FIXTURE_ASSET -Algorithm SHA256).Hash.ToLowerInvariant()
        imported = [bool]$Imported
        runtime = [bool]$Runtime
        backend = $Backend
        metrics = $Metrics
        reason = $Reason
        engine_log = $(if ($EngineLog) { Get-EngineArtifact $work $EngineLog })
        cpu_frame = $(if ($CpuFrame) { Get-EngineArtifact $work $CpuFrame })
        frame = $(if ($Frame) { Get-EngineArtifact $work $Frame })
    }
    $doc | ConvertTo-Json -Depth 16 | Out-File -LiteralPath (Join-Path $work 'evidence.json') -NoClobber -Encoding utf8
}
