#requires -Version 7.0
# Compare the compiler's token-aware preview. Never rewrite the source tree.
[CmdletBinding()]
param([string]$WangExe, [string[]]$Path)
$ErrorActionPreference = 'Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Core
$root = Split-Path -Parent $PSScriptRoot
$compiler = & "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
if (!$Path) {
    $names = @(git -C $root -c core.quotepath=false ls-files --cached --others --exclude-standard -- '*.wang')
    if ($LASTEXITCODE) { throw 'Failed to enumerate Wang sources' }
    $Path = @($names | ForEach-Object { Join-Path $root $_ } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
}
if (!$Path.Count) { throw 'No Wang sources to check' }
$run = [Diagnostics.ProcessStartInfo]::new($compiler)
$run.UseShellExecute = $false
$run.RedirectStandardOutput = $true
$run.RedirectStandardError = $true
$run.StandardOutputEncoding = [Text.Encoding]::UTF8
$run.ArgumentList.Add('refactor')
$run.ArgumentList.Add('migrate-syntax')
$run.ArgumentList.Add('')
$changed = 0
foreach ($item in $Path) {
    $file = (Resolve-Path -LiteralPath $item).Path
    $before = [IO.File]::ReadAllText($file)
    $run.ArgumentList[2] = $file
    $proc = [Diagnostics.Process]::Start($run)
    try {
        $output = $proc.StandardOutput.ReadToEndAsync()
        $diagnostic = $proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        $preview = $output.GetAwaiter().GetResult()
        if ($proc.ExitCode) { throw "$file $($diagnostic.GetAwaiter().GetResult())" }
    } finally { $proc.Dispose() }
    if (![string]::Equals($before,$preview,[StringComparison]::Ordinal)) {
        Write-Warning "Legacy bindings or annotation spelling in $file"
        $changed++
    }
}
if ($changed) { throw "$changed files need migration. Review each with wang refactor migrate-syntax <file>." }
Write-Host "Wang syntax is current in $($Path.Count) files."
} finally { $env:CWANG = $previousWangMode }
