#requires -Version 7.0
# Local editor transport only. Run with -ValidateOnly for an offline FBX check.
# The Wang validator owns source and registry validation. This adapter never
# changes editor settings, starts a listener or executes arbitrary editor code.
[CmdletBinding(DefaultParameterSetName='Send')]
param(
    [Parameter(Mandatory)][string]$Asset,
    [Parameter(Mandatory)][ValidateSet('StaticMesh','SkeletalMesh')][string]$Kind,
    [Parameter(ParameterSetName='Validate',Mandatory)][switch]$ValidateOnly,
    [Parameter(ParameterSetName='Send',Mandatory)][string]$Project,
    [Parameter(ParameterSetName='Send',Mandatory)][ValidatePattern('^[A-Za-z][A-Za-z0-9_]{0,47}$')][string]$Name,
    [Parameter(ParameterSetName='Send')][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$ExpectedSha256,
    [Parameter(ParameterSetName='Send')][ValidateRange(1024,65535)][int]$Port=30010,
    [Parameter(ParameterSetName='Send')][ValidateRange(2,600)][int]$TimeoutSec=90,
    [string]$WangExe=$env:WANG_EXE
)
$ErrorActionPreference='Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Core
if (!$IsWindows -and !$IsMacOS) { throw 'Requires macOS arm64 or Windows x64.' }
$repo=Split-Path -Parent $PSScriptRoot
function Assert-PlainPath([string]$Path) {
    $p=[IO.Path]::GetFullPath($Path)
    while ($p) {
        $item=Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked path refused: $p" }
        $p=[IO.Path]::GetDirectoryName($p)
    }
}
function Get-Sha([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Invoke-Validator([string]$Mode,[string]$Path) {
    $raw=& $validator $Mode $Path
    $code=$LASTEXITCODE
    $answer=$raw | ConvertFrom-Json -AsHashtable
    if ($code -or $answer.ok -ne $true) { throw "FBX transfer rejected: $($answer.error)" }
    return $answer
}
function Invoke-EditorRead([string]$Route,$Request) {
    $content=$Request | ConvertTo-Json -Compress -Depth 10
    $response=Invoke-WebRequest -Uri "http://127.0.0.1:$Port/remote/$Route" -Method Put -NoProxy -MaximumRedirection 0 -TimeoutSec 5 -ContentType 'application/json' -Body ([Text.Encoding]::UTF8.GetBytes($content))
    if ($response.StatusCode -ne 200 -or $response.RawContentLength -gt 1MB) { throw 'Invalid editor response.' }
    return ($response.Content | ConvertFrom-Json -AsHashtable -Depth 24)
}
function Assert-OpenProject {
    $result=Invoke-EditorRead 'object/call' @{
        objectPath='/Script/Engine.Default__KismetSystemLibrary'
        functionName='GetProjectDirectory'; parameters=@{}; generateTransaction=$false
    }
    $path=[string]$result.ReturnValue
    if ($path -and ![IO.Path]::IsPathFullyQualified($path)) {
        $resolved=Invoke-EditorRead 'object/call' @{
            objectPath='/Script/Engine.Default__BlueprintPathsLibrary'
            functionName='ConvertRelativePathToFull'; parameters=@{InPath=$path;InBasePath=''}; generateTransaction=$false
        }
        $path=[string]$resolved.ReturnValue
    }
    if (![IO.Path]::IsPathFullyQualified($path)) { throw 'Editor did not identify an absolute project directory.' }
    $actual=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($path))
    if ($actual -cne $root -and (!$IsWindows -or $actual -ne $root)) { throw 'The open editor belongs to another project.' }
}
function Get-MeshRows {
    $found=Invoke-EditorRead 'search/assets' @{Query='';Filter=@{PackagePaths=@($folder);RecursivePaths=$false}}
    if ($found.Assets -isnot [array] -or $found.Assets.Count -gt 256) { throw 'Invalid or over-budget registry listing.' }
    foreach ($row in $found.Assets) {
        if ($row.Class -notin 'StaticMesh','SkeletalMesh','/Script/Engine.StaticMesh','/Script/Engine.SkeletalMesh') { continue }
        if ($row.Name -cnotmatch '^[a-zA-Z0-9_]+$' -or $row.Path -cne "$folder/$($row.Name).$($row.Name)") { throw 'Unexpected asset path.' }
        $tags=Invoke-EditorRead 'object/call' @{
            objectPath='/Script/EditorScriptingUtilities.Default__EditorAssetLibrary'
            functionName='GetTagValues'; parameters=@{AssetPath=$row.Path}; generateTransaction=$false
        }
        $source=$tags.ReturnValue.SourceFile
        if ($source -isnot [string] -or !$source.StartsWith('[')) { throw 'No SourceFile tag in registry.' }
        $records=$source | ConvertFrom-Json -AsHashtable -NoEnumerate
        if ($records -isnot [array]) { throw 'Invalid SourceFile registry tag.' }
        @{Name=$row.Name;Path=$row.Path;Class=($row.Class -split '\.')[-1];source_files=$records}
    }
}
function Confirm-Registry([string]$File) {
    $rows=@(Get-MeshRows)
    if (!$rows.Count) { throw 'Waiting for editor mesh registration.' }
    $proof=@{folder=$folder;file="$Name.fbx";class=$Kind;assets=$rows;md5=(Get-FileHash -LiteralPath $File -Algorithm MD5).Hash}
    $proof | ConvertTo-Json -Depth 16 -Compress | Set-Content -LiteralPath $registry -Encoding utf8 -NoNewline
    return Invoke-Validator 'registry' $registry
}
$inputFile=(Get-Item -LiteralPath $Asset)
if ($inputFile.PSIsContainer -or $inputFile.Extension -ne '.fbx' -or $inputFile.Length -lt 1 -or $inputFile.Length -gt 32MB) {
    throw 'Expected a nonempty FBX up to 32 MiB.'
}
if (!$ValidateOnly) {
    if ($Name -cnotmatch '\A[A-Za-z][A-Za-z0-9_]{0,47}\z') { throw 'Invalid UE asset name.' }
    $descriptor=Get-Item -LiteralPath $Project
    if ($descriptor.PSIsContainer -or $descriptor.Extension -ne '.uproject' -or $Name -match '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])$') { throw 'Invalid project or asset name.' }
    $root=$descriptor.DirectoryName
    $content=Join-Path $root 'Content'
    Assert-PlainPath $descriptor.FullName
    if (!(Test-Path -LiteralPath $content -PathType Container)) { throw 'Missing project Content directory.' }
    $folder="/Game/VBuilder/$Name"
    $targetDir=Join-Path $content "VBuilder/$Name"
    $target=Join-Path $targetDir "$Name.fbx"
    Assert-PlainPath $target
}
$run=Join-Path $repo ('build/ue-send/'+[guid]::NewGuid().ToString('N'))
Assert-PlainPath $run
New-Item -ItemType Directory -Path $run | Out-Null
$registry=Join-Path $run 'registry.json'
$staged=Join-Path $run 'source.fbx'
$gate=$null
$oldHome=$env:WANG_HOME; $oldTmp=$env:TMPDIR; $oldTemp=$env:TEMP; $oldWinTmp=$env:TMP
Push-Location -LiteralPath $repo
try {
    $env:WANG_HOME=Join-Path $repo 'build/wang-home'
    $env:TMPDIR=$run; $env:TEMP=$run; $env:TMP=$run
    $wang=& "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
    $entry='integration/UnrealTransfer.wang'
    $check=& $wang check $entry 2>&1 | Out-String
    if ($LASTEXITCODE -or $check -notmatch 'ownership: ok \(single-owner model\)') { throw $check }
    & $wang build-bin $entry --backend native --no-plugins -o (Join-Path $run 'bin') 2>&1 | Out-Null
    if ($LASTEXITCODE) { throw 'Unable to build transfer validator.' }
    $validator=Join-Path $run $(if ($IsWindows) {'bin/vbuilder.exe'} else {'bin/vbuilder'})
    Copy-Item -LiteralPath $inputFile.FullName -Destination $staged
    $receipt=Invoke-Validator $Kind $staged
    if ($receipt.sha256 -ne (Get-Sha $staged) -or $receipt.sha256 -ne (Get-Sha $inputFile.FullName)) { throw 'Source changed during validation.' }
    $receipt.schema='vbuilder.unreal-transfer/1'
    $receipt.live_verified=$false
    $receipt.operation='validate'
    if ($ValidateOnly) { $receipt | ConvertTo-Json -Compress; return }

    Assert-OpenProject
    $key=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($target.ToLowerInvariant())))
    $gate=[IO.File]::Open((Join-Path $repo "build/ue-send/$key.lock"),'OpenOrCreate','ReadWrite','None')
    Assert-PlainPath $target
    $prior=@()
    if (Test-Path -LiteralPath $target) {
        $old=Get-Sha $target
        if (!$ExpectedSha256 -or $old -ne $ExpectedSha256) { throw "Existing FBX requires its prior -ExpectedSha256. Current SHA256 $old" }
        if ($old -eq $receipt.sha256) {
            $receipt.operation='inspect'
        } else {
            $prior=@((Confirm-Registry $target).packages)
            Assert-OpenProject
            Assert-PlainPath $target
            if ((Get-Sha $target) -ne $old -or (Get-Sha $staged) -ne $receipt.sha256) { throw 'Transfer revision changed.' }
            [IO.File]::Replace($staged,$target,[NullString]::Value)
            $receipt.operation='reimport'
            $receipt.previous_sha256=$old
        }
    } else {
        if ($ExpectedSha256 -or (Test-Path -LiteralPath $targetDir) -or @(Get-MeshRows).Count) { throw 'First import requires an unused asset folder.' }
        if ((Get-Sha $staged) -ne $receipt.sha256) { throw 'Staged FBX changed.' }
        New-Item -ItemType Directory -Path $targetDir | Out-Null
        Assert-PlainPath $target
        [IO.File]::Move($staged,$target)
        $receipt.operation='import'
    }
    $deadline=[DateTime]::UtcNow.AddSeconds($TimeoutSec)
    $problem='Waiting for editor import'
    do {
        Start-Sleep -Milliseconds 500
        Assert-OpenProject
        if ((Get-Sha $target) -ne $receipt.sha256) { throw 'Watched source changed after publication.' }
        try { $confirmed=Confirm-Registry $target }
        catch { $problem=$_.Exception.Message; continue }
        if ($prior.Count -and (Compare-Object $prior $confirmed.packages -CaseSensitive)) { $problem='Reimport changed asset identities.'; continue }
        if ((Get-Sha $target) -ne $receipt.sha256) { throw 'Watched source changed during verification.' }
        $receipt.live_verified=$true
        $receipt.packages=$confirmed.packages
        $receipt.source=$target
        $receipt | ConvertTo-Json -Depth 6 -Compress
        return
    } while ([DateTime]::UtcNow -lt $deadline)
    throw "Source at $target remains unverified ($($receipt.sha256)). $problem"
} finally {
    if ($gate) { $gate.Dispose() }
    $env:WANG_HOME=$oldHome; $env:TMPDIR=$oldTmp; $env:TEMP=$oldTemp; $env:TMP=$oldWinTmp
    Pop-Location
    Remove-Item -LiteralPath $run -Force -Recurse
}
} finally { $env:CWANG = $previousWangMode }
