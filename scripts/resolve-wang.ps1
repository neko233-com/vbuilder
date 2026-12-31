#requires -Version 7.0
# Resolve an explicit pin first. An invalid pin must never select another compiler.
[CmdletBinding()]
param([string]$WangExe, [switch]$Optional)
$ErrorActionPreference = 'Stop'
# Resolve the executable only. The calling job owns its ABI selection.
if (!$WangExe) { $WangExe = $env:WANG_EXE }
if (!$WangExe -and $IsWindows) { $WangExe = [Environment]::GetEnvironmentVariable('WANG_EXE','User') }
if ($WangExe) {
    if (!(Test-Path -LiteralPath $WangExe -PathType Leaf)) { throw "Invalid Wang compiler path: $WangExe" }
    return (Resolve-Path -LiteralPath $WangExe).Path
}
$name = if ($IsWindows) { 'wang.exe' } else { 'wang' }
$compiler = Get-Command -Name $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($compiler) { return $compiler.Source }
if (!$Optional) { throw "No global $name on PATH. Install the latest Wang or set -WangExe or WANG_EXE." }
