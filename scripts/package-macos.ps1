#requires -Version 7.0
<#
.SYNOPSIS
  Creates and verifies a local arm64 drag-to-Applications installer from built binaries.
#>
[CmdletBinding()]
param(
    [string]$Binary = 'build/bin/vbuilder-cli',
    [string]$GuiBinary = 'build/bin/vbuilder',
    [string]$OutputDirectory = 'build/dist'
)
$ErrorActionPreference = 'Stop'
if (!$IsMacOS -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
    throw 'Creating the disk image requires Apple Silicon macOS.'
}
$repo = Split-Path -Parent $PSScriptRoot
$output = [IO.Path]::GetFullPath($OutputDirectory, $repo)
if (!$output.StartsWith("$repo/build/", [StringComparison]::Ordinal)) { throw 'Use an output directory under build/.' }
$version = [regex]::Match((Get-Content -Raw -LiteralPath "$repo/wang.toml"), '(?m)^version\s*=\s*"(\d+\.\d+\.\d+)"').Groups[1].Value
if (!$version) { throw 'Expected a numeric package version in wang.toml.' }
$fileName = "VBuilder-$version-macos-arm64.dmg"
$work = "$repo/build/dmg-$([guid]::NewGuid().ToString('N'))"
$stage = "$work/image"
$contents = "$stage/VBuilder.app/Contents"
$mac = "$contents/MacOS"
$mount = "$work/mounted"
$tempImage = "$work/$fileName"
$mounted = $false
$priorTmp = $env:TMPDIR
$priorProfile = $env:VBUILDER_HOME

function Invoke-MacTool([string]$Tool, [string[]]$Options) {
    & $Tool @Options | Out-Host
    if ($LASTEXITCODE) { throw "$Tool failed with exit code $LASTEXITCODE" }
}

try {
    foreach ($dir in @($mac,"$contents/Resources","$work/tmp","$work/profile","$work/App.iconset",$mount,$output)) {
        [void][IO.Directory]::CreateDirectory($dir)
    }
    $env:TMPDIR = "$work/tmp/"
    $env:VBUILDER_HOME = "$work/profile"
    Copy-Item -LiteralPath ([IO.Path]::GetFullPath($GuiBinary,$repo)) -Destination "$mac/vbuilder"
    Copy-Item -LiteralPath ([IO.Path]::GetFullPath($Binary,$repo)) -Destination "$mac/vbuilder-cli"
    Copy-Item -LiteralPath "$repo/THIRD_PARTY_NOTICES.md" -Destination "$contents/Resources/"
    foreach ($exe in @("$mac/vbuilder","$mac/vbuilder-cli")) {
        Invoke-MacTool /usr/bin/lipo @('-verify_arch','arm64',$exe)
        Invoke-MacTool /bin/chmod @('755',$exe)
    }
    $plist = @"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>vbuilder</string>
  <key>CFBundleIdentifier</key><string>com.neko233.vbuilder</string>
  <key>CFBundleName</key><string>VBuilder</string>
  <key>CFBundleDisplayName</key><string>VBuilder</string>
  <key>CFBundleIconFile</key><string>VBuilder.icns</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.graphics-design</string>
</dict></plist>
"@
    [IO.File]::WriteAllText("$contents/Info.plist",$plist)
    Invoke-MacTool /usr/bin/plutil @('-lint', "$contents/Info.plist")
    foreach ($size in 16,32,128,256,512) {
        foreach ($scale in 1,2) {
            $pixels = $size * $scale
            $suffix = if ($scale -eq 2) { '@2x' } else { '' }
            $png = "$work/App.iconset/icon_${size}x$size$suffix.png"
            & /usr/bin/sips -s format png -z $pixels $pixels "$repo/editors/vscode/icon.svg" --out $png | Out-Null
            if ($LASTEXITCODE) { throw "Could not generate $png" }
        }
    }
    Invoke-MacTool /usr/bin/iconutil @('-c','icns',"$work/App.iconset",'-o',"$contents/Resources/VBuilder.icns")
    # Sign only the staged copies, inside out. The local installer uses an ad hoc identity.
    Invoke-MacTool /usr/bin/codesign @('--force','--sign','-','--timestamp=none',"$mac/vbuilder-cli")
    Invoke-MacTool /usr/bin/codesign @('--force','--sign','-','--timestamp=none',"$stage/VBuilder.app")
    Invoke-MacTool /bin/ln @('-s','/Applications',"$stage/Applications")
    Invoke-MacTool /usr/bin/hdiutil @('create','-quiet','-volname','VBuilder','-srcfolder',$stage,'-fs','HFS+','-format','UDZO',$tempImage)
    Invoke-MacTool /usr/bin/hdiutil @('verify','-quiet',$tempImage)
    Invoke-MacTool /usr/bin/hdiutil @('attach','-readonly','-nobrowse','-quiet','-mountpoint',$mount,$tempImage)
    $mounted = $true
    try {
        if ((Get-Item -LiteralPath "$mount/Applications").LinkTarget -cne '/Applications') {
            throw 'Missing Applications link in disk image.'
        }
        # Simulate the Finder copy and test the installed bundle from an empty working directory.
        $app = "$work/Installed Apps/VBuilder.app"
        Invoke-MacTool /usr/bin/ditto @("$mount/VBuilder.app",$app)
        Invoke-MacTool /usr/bin/codesign @('--verify','--deep','--strict',$app)
        Push-Location "$work/profile"
        try {
            $installed = "$app/Contents/MacOS"
            $guiVersion = & "$installed/vbuilder" --version
            if ($LASTEXITCODE -or $guiVersion -cne "vbuilder $version") { throw 'Installed editor version mismatch.' }
            $spec = & "$installed/vbuilder-cli" spec --json | ConvertFrom-Json
            if ($LASTEXITCODE -or $spec.schema -cne 'vbuilder.spec/1' -or $spec.version -cne $version) {
                throw 'Installed CLI spec or version mismatch.'
            }
        } finally { Pop-Location }
    } finally {
        Invoke-MacTool /usr/bin/hdiutil @('detach','-quiet',$mount)
        $mounted = $false
    }
    $digest = (Get-FileHash -Algorithm SHA256 -LiteralPath $tempImage).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$tempImage.sha256","$digest  $fileName`n")
    $path = Join-Path $output $fileName
    [IO.File]::Move($tempImage,$path,$true)
    [IO.File]::Move("$tempImage.sha256","$path.sha256",$true)
    [pscustomobject]@{path=$path; version=$version; sha256=$digest; bytes=(Get-Item -LiteralPath $path).Length; signature='adhoc'; verified=$true}
} finally {
    $env:TMPDIR = $priorTmp
    $env:VBUILDER_HOME = $priorProfile
    if (!$mounted -and (Test-Path -LiteralPath $work)) {
        [IO.File]::Delete("$stage/Applications")
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
