#requires -Version 7.0
[CmdletBinding(DefaultParameterSetName='Page')]
param(
    [string]$Pdf=$env:VBUILDER_REFERENCE_PDF,
    [string]$Binary,
    [Parameter(ParameterSetName='Original',Mandatory)][ValidateRange(1,129)][int]$OriginalPage,
    [Parameter(ParameterSetName='Entry',Mandatory)][ValidatePattern('^(N[0-9]{3}|X[0-9]{2,3}[A-Z]?)$')][string]$Id,
    [Parameter(ParameterSetName='Entry')][Parameter(ParameterSetName='Original')][string]$Index,
    [Parameter(ParameterSetName='Page')][ValidateRange(1,1000000)][int]$Page=1,
    [Parameter(ParameterSetName='Find',Mandatory)][ValidateNotNullOrEmpty()][string]$Query,
    [Parameter(ParameterSetName='Entry')][Parameter(ParameterSetName='Original')][Parameter(ParameterSetName='Page')][switch]$Boxes,
    [Parameter(ParameterSetName='Entry')][Parameter(ParameterSetName='Original')][Parameter(ParameterSetName='Page')][string]$Image,
    [Parameter(ParameterSetName='Entry')][Parameter(ParameterSetName='Original')][Parameter(ParameterSetName='Page')][ValidateRange(64,2048)][int]$Width=1200
)
$ErrorActionPreference='Stop'
if (!$IsMacOS -and !$IsWindows) { throw 'Use macOS arm64 or Windows x64' }
if (!$Pdf) { $Pdf='build/Nyxie-Plus/Nyxie-Plus.pdf' }
if (!(Test-Path -LiteralPath $Pdf -PathType Leaf)) { throw 'Missing PDF. Supply an authorized local file with -Pdf.' }
$Pdf=(Resolve-Path -LiteralPath $Pdf).Path
if ($PSCmdlet.ParameterSetName -in 'Original','Entry') {
    $digest=(Get-FileHash -LiteralPath $Pdf -Algorithm SHA256).Hash
    $master='a6a6413fe6e32dae85e2abcc2d560603d5052ee4238107c8e8aecb3a77787619'
    if ($digest -eq $master -and !$Id) {
        $Page=$OriginalPage
    } else {
        if (!$Index) { $Index=Join-Path (Split-Path -Parent $Pdf) 'index.json' }
        $book=Get-Content -LiteralPath $Index -Raw | ConvertFrom-Json
        if ($book.schema -cne 'vbuilder.pdf-index/1' -or $book.sha256 -ne $digest -or $book.original_sha256 -ne $master) {
            throw 'PDF and index differ. Verify the edition or use -Page with a physical page.'
        }
        $matchesByPage=@($book.pages | Where-Object { if ($Id) { $_.id -eq $Id } else { $_.original -eq $OriginalPage } })
        if ($matchesByPage.Count -ne 1 -or $matchesByPage[0].page -lt 1) { throw 'Missing or ambiguous PDF entry' }
        $Page=[int]$matchesByPage[0].page
    }
}
if (!$Binary) {
    $Binary=if ($IsWindows) { 'build/bin/vbuilder-cli.exe' } else { 'build/bin/vbuilder-cli' }
    if (!(Test-Path -LiteralPath $Binary)) { $Binary=(Get-Command vbuilder-cli -CommandType Application | Select-Object -First 1).Source }
}
$Binary=(Resolve-Path -LiteralPath $Binary).Path
$argv=@('agent','pdf',$Pdf,'--json')
if ($PSCmdlet.ParameterSetName -eq 'Find') {
    if (!$Query.Trim()) { throw 'Empty query' }
    $argv+=@('--last','0','--query',$Query)
} else {
    $argv+=@('--first',"$Page")
    if ($Boxes) { $argv+='--boxes' }
    if ($Image) {
        if ($Image -notmatch '^build[/\\][^/\\]+\.png$' -or (Test-Path -LiteralPath $Image)) { throw 'Choose a new build/name.png' }
        $argv+=@('-o',$Image,'--width',"$Width")
    }
}
# Never derive an executable or native provider from the document or its index.
$previous=$env:WANG_PDFIUM
try {
    if (!$previous) {
        $library=if ($IsWindows) { 'build/pdfium/bin/pdfium.dll' } else { 'build/pdfium/lib/libpdfium.dylib' }
        $env:WANG_PDFIUM=(Resolve-Path -LiteralPath $library).Path
    }
    $response=& $Binary @argv
    if ($LASTEXITCODE) { throw "agent pdf failed: $response" }
    $response
} finally { $env:WANG_PDFIUM=$previous }
