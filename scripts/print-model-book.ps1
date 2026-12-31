#requires -Version 7.0
param([Parameter(Mandatory)][string]$Folder,[string]$Browser)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../build").Path
$folder=(Resolve-Path -LiteralPath $Folder).Path
if ((Split-Path $folder -Parent) -ne $root -or (Get-Item $folder).LinkType) { throw 'Expected a build subdirectory' }
if (!$Browser) {
    $browsers=if ($IsMacOS) {
        '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge'
        '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
    } elseif ($IsWindows) {
        "${env:ProgramFiles(x86)}/Microsoft/Edge/Application/msedge.exe"
        "$env:ProgramFiles/Google/Chrome/Application/chrome.exe"
    }
    $Browser=$browsers | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (!$Browser) { throw "HTML ready in $folder. Specify -Browser with the path to Edge or Chrome." }
$pdf=Join-Path $folder 'Model-Book.pdf'
if (Test-Path -LiteralPath $pdf) { throw 'PDF already exists' }
$profile=Join-Path $root ('book-browser-'+[guid]::NewGuid().ToString('N'))
$proc=[Diagnostics.ProcessStartInfo]::new()
$proc.FileName=(Resolve-Path -LiteralPath $Browser).Path
$proc.UseShellExecute=$false
$url=[uri]::new((Resolve-Path "$folder/index.html").Path)
foreach ($arg in '--headless=new','--no-first-run','--no-default-browser-check','--disable-background-networking',
    '--no-pdf-header-footer',"--user-data-dir=$profile","--print-to-pdf=$pdf",$url.AbsoluteUri) {
    $proc.ArgumentList.Add($arg)
}
try {
    $child=[Diagnostics.Process]::Start($proc)
    if (!$child.WaitForExit(120000)) { $child.Kill($true); throw 'PDF print timed out' }
    if ($child.ExitCode -or !(Test-Path $pdf) -or (Get-Item $pdf).Length -lt 1024) { throw 'PDF print failed' }
    $pdf
} finally {
    if (Test-Path -LiteralPath $profile) { Remove-Item -LiteralPath $profile -Force -Recurse -ErrorAction SilentlyContinue }
}
