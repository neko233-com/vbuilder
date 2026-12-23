[CmdletBinding()]
param(
    [string]$WangExe = "",
    [switch]$WithGui,
    [switch]$SkipTests,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }

# Resolve the Wang Release compiler. Never fall back to PATH or a debug build.
$wang = $WangExe
if ([string]::IsNullOrEmpty($wang)) { $wang = $env:WANG_EXE }
if ([string]::IsNullOrEmpty($wang)) {
    $wang = Join-Path $PSScriptRoot '..' '..' 'wang' 'target' 'release' ('wang' + $exeExt)
}
if (-not (Test-Path -Path $wang -PathType Leaf)) {
    Write-Error "Wang Release compiler not found at $wang; pass -WangExe or set WANG_EXE"
    exit 1
}

Push-Location $repoRoot
try {
    # Resolve locked Git dependencies.
    & $wang get .
    if ($LASTEXITCODE -ne 0) { Write-Error "wang get . failed ($LASTEXITCODE)"; exit 1 }

    # Build the CLI native AOT binary. The build cache is content-addressed and
    # self-verifying; $Force is accepted but cache staleness is already rejected.
    & $wang build-bin src/main.wang --backend native --no-plugins -o build/bin
    if ($LASTEXITCODE -ne 0) { Write-Error "CLI build failed ($LASTEXITCODE)"; exit 1 }

    $cliBin = Join-Path $repoRoot ('build/bin/vbuilder' + $exeExt)
    if (-not (Test-Path -Path $cliBin -PathType Leaf)) {
        Write-Error "CLI binary missing: $cliBin"; exit 1
    }

    $guiBuilt = $false
    if ($WithGui) {
        & $wang build-bin src/gui.wang --backend native --no-plugins -o build/gui
        if ($LASTEXITCODE -ne 0) { Write-Error "GUI build failed ($LASTEXITCODE)"; exit 1 }
        $guiSrc = Join-Path $repoRoot ('build/gui/vbuilder' + $exeExt)
        $guiDst = Join-Path $repoRoot ('build/bin/vbuilder-gui' + $exeExt)
        if (-not (Test-Path -Path $guiSrc -PathType Leaf)) {
            Write-Error "GUI binary missing: $guiSrc"; exit 1
        }
        Copy-Item -Path $guiSrc -Destination $guiDst -Force
        $guiBuilt = $true
        Write-Host "GUI binary: $guiDst"
    }

    if (-not $SkipTests) {
        $testDir = Join-Path $repoRoot 'tests'
        $testFiles = Get-ChildItem -Path $testDir -Filter '*.test.wang' | Sort-Object Name
        $failed = 0
        foreach ($tf in $testFiles) {
            Write-Host "test $($tf.Name)"
            & $wang test $tf.FullName --native
            if ($LASTEXITCODE -ne 0) {
                $failed += 1
                Write-Host "  FAILED $($tf.Name)"
            }
        }
        if ($failed -gt 0) { Write-Error "$failed test file(s) failed"; exit 1 }
    }

    # Smoke check the headless spec command.
    & $cliBin spec
    if ($LASTEXITCODE -ne 0) { Write-Error "smoke: vbuilder spec failed ($LASTEXITCODE)"; exit 1 }

    $status = @{ ok = $true; binary = $cliBin; gui = $guiBuilt } | ConvertTo-Json -Compress
    Write-Host $status
    exit 0
}
finally {
    Pop-Location
}
