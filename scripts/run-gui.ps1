[CmdletBinding()]
param(
    [string]$WangExe = "",
    [string]$Script = "",
    [string]$Capture = "",
    [switch]$Build
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }
$guiBin = Join-Path $repoRoot ('build/bin/vbuilder-gui' + $exeExt)

if ($Build -or -not (Test-Path -Path $guiBin -PathType Leaf)) {
    $buildArgs = @('-WithGui', '-SkipTests')
    if ($WangExe -ne "") { $buildArgs += @('-WangExe', $WangExe) }
    & (Join-Path $repoRoot 'scripts/build.ps1') @buildArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if (-not (Test-Path -Path $guiBin -PathType Leaf)) {
    Write-Error "GUI binary missing: $guiBin"
    exit 1
}

$argv = @()
if ($Script -ne "") { $argv += $Script }
if ($Capture -ne "") { $argv += @('--capture', $Capture) }

& $guiBin @argv
exit $LASTEXITCODE
