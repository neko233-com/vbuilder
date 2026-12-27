[CmdletBinding()]
param(
    [string]$WangExe = "",
    [string]$Script = "",
    [string]$Capture = "",
    [string]$Lang = "",
    [string]$Keymap = "",
    [switch]$Preferences,
    [switch]$Build
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$exeExt = if ($IsWindows) { '.exe' } else { '' }
$guiBin = Join-Path $repoRoot ('build/bin/vbuilder' + $exeExt)

if ($Build -or -not (Test-Path -Path $guiBin -PathType Leaf)) {
    $buildArgs = @('-SkipTests')
    if ($WangExe -ne "") { $buildArgs += @('-WangExe', $WangExe) }
    & (Join-Path $repoRoot 'scripts/build.ps1') @buildArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if (-not (Test-Path -Path $guiBin -PathType Leaf)) {
    Write-Error "GUI binary missing: $guiBin"
    exit 1
}

$argv = @()
if ($Lang) { $argv += @("--lang", $Lang) }
if ($Keymap) { $argv += @("--keymap", $Keymap) }
if ($Preferences) { $argv += "--preferences" }
if ($Script -like '*.wang') { $argv += @('--run', $Script) }
elseif ($Script -ne "") { $argv += $Script }
if ($Capture -ne "") { $argv += @('--capture', $Capture) }

& $guiBin @argv | Out-Host
exit $LASTEXITCODE
