#requires -Version 7.0
<#
.SYNOPSIS
  Pure PowerShell 7 packager for editors/vscode -> build/vsix/vbuilder-0.2.2.vsix (no npm/vsce/Python).
#>
[CmdletBinding()]
param(
    [string]$OutDir = ""
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$repoRoot = Split-Path -Parent $PSScriptRoot
$extSrc = Join-Path $repoRoot 'editors/vscode'
if ([string]::IsNullOrWhiteSpace($OutDir)) { $OutDir = Join-Path $repoRoot 'build/vsix' }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$pkgPath = Join-Path $extSrc 'package.json'
$pkg = Get-Content -Raw -Encoding UTF8 -LiteralPath $pkgPath | ConvertFrom-Json -Depth 40
$version = [string]$pkg.version
$vsixPath = Join-Path $OutDir ("vbuilder-$version.vsix")
if (Test-Path -LiteralPath $vsixPath) { Remove-Item -Force -LiteralPath $vsixPath }

$manifest = @"
<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011" xmlns:d="http://schemas.microsoft.com/developer/vsx-schema-design/2011">
  <Metadata>
    <Identity Language="en-US" Id="$($pkg.name)" Version="$version" Publisher="$($pkg.publisher)" />
    <DisplayName>vbuilder-pipe</DisplayName>
    <Description xml:space="preserve">$($pkg.description)</Description>
    <Categories>Programming Languages,Snippets</Categories>
  </Metadata>
  <Installation>
    <InstallationTarget Id="Microsoft.VisualStudio.Code" />
  </Installation>
  <Dependencies />
  <Assets>
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true" />
  </Assets>
</PackageManifest>
"@

$contentTypes = @"
<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="json" ContentType="application/json" />
  <Default Extension="js" ContentType="application/javascript" />
  <Default Extension="svg" ContentType="image/svg+xml" />
  <Default Extension="xml" ContentType="text/xml" />
  <Default Extension="vsixmanifest" ContentType="text/xml" />
</Types>
"@

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$fs = [System.IO.File]::Open($vsixPath, [System.IO.FileMode]::CreateNew)
try {
    $zip = [System.IO.Compression.ZipArchive]::new($fs, [System.IO.Compression.ZipArchiveMode]::Create, $false)
    try {
        foreach ($pair in @(@('extension.vsixmanifest', $manifest), @('[Content_Types].xml', $contentTypes))) {
            $e = $zip.CreateEntry($pair[0], [System.IO.Compression.CompressionLevel]::Optimal)
            $w = [System.IO.StreamWriter]::new($e.Open(), $utf8NoBom)
            try { $w.Write($pair[1]) } finally { $w.Dispose() }
        }
        $files = Get-ChildItem -LiteralPath $extSrc -File -Recurse | Sort-Object FullName
        foreach ($f in $files) {
            $rel = $f.FullName.Substring($extSrc.Length).TrimStart('\', '/') -replace '\\', '/'
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, "extension/$rel", [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    } finally { $zip.Dispose() }
} finally { $fs.Dispose() }

# Read-back verification from the produced VSIX archive.
$readFs = [System.IO.File]::OpenRead($vsixPath)
try {
    $rz = [System.IO.Compression.ZipArchive]::new($readFs, [System.IO.Compression.ZipArchiveMode]::Read, $false)
    try {
        $names = @($rz.Entries | ForEach-Object { $_.FullName })
        foreach ($required in @('[Content_Types].xml', 'extension.vsixmanifest', 'extension/package.json', 'extension/extension.js', 'extension/syntaxes/vbuilder-pipe.tmLanguage.json')) {
            if ($names -notcontains $required) { throw "VSIX missing required entry: $required" }
        }
        $pEntry = $rz.GetEntry('extension/package.json')
        $reader = [System.IO.StreamReader]::new($pEntry.Open())
        try { $pJson = $reader.ReadToEnd() | ConvertFrom-Json -Depth 40 } finally { $reader.Dispose() }
        if ($pJson.name -ne $pkg.name -or $pJson.version -ne $version) { throw 'Packaged package.json identity mismatch' }
        # Syntax JSON parse check inside archive.
        foreach ($j in @('extension/syntaxes/vbuilder-pipe.tmLanguage.json', 'extension/language-configuration.json', 'extension/snippets/vbuilder.json')) {
            $je = $rz.GetEntry($j)
            $jr = [System.IO.StreamReader]::new($je.Open())
            try { $null = $jr.ReadToEnd() | ConvertFrom-Json -Depth 60 } finally { $jr.Dispose() }
        }
        # JS syntax check via `node --check` when node is installed (optional, never fails for missing node).
        $nodeCmd = Get-Command node -ErrorAction SilentlyContinue
        if ($nodeCmd) {
            $tmpJs = Join-Path $OutDir '.extension-syntax-check.js'
            $fsEntry = $rz.GetEntry('extension/extension.js')
            $fr = [System.IO.StreamReader]::new($fsEntry.Open())
            try { [System.IO.File]::WriteAllText($tmpJs, $fr.ReadToEnd(), $utf8NoBom) } finally { $fr.Dispose() }
            & $nodeCmd.Source --check $tmpJs
            $nodeRc = $LASTEXITCODE
            Remove-Item -Force $tmpJs -ErrorAction SilentlyContinue
            if ($nodeRc -ne 0) { throw "extension.js failed node --check ($nodeRc)" }
        }
    } finally { $rz.Dispose() }
} finally { $readFs.Dispose() }

$sizeMb = [Math]::Round((Get-Item -LiteralPath $vsixPath).Length / 1MB, 2)
if ($sizeMb -lt 0.01) { $sizeMb = 0.01 }
Write-Host ("VSIX built: " + $vsixPath + " (" + $sizeMb.ToString('0.00') + " MB)")
exit 0
