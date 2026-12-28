#requires -Version 7.0
[CmdletBinding()]
param([string]$Binary='', [string]$WangExe=$env:WANG_EXE)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if (!$Binary) { $Binary="$root/build/bin/vbuilder-cli"+$(if ($IsWindows) {'.exe'} else {''}) }
if (!$WangExe) { $WangExe="$root/../wang/target/release/wang"+$(if ($IsWindows) {'.exe'} else {''}) }
$call=@{WangExe=(Resolve-Path -LiteralPath $WangExe).Path; Binary=(Resolve-Path -LiteralPath $Binary).Path}
$work="$root/build/character-loop-test-"+[guid]::NewGuid().ToString('N')
New-Item -ItemType Directory "$work/.agents/skills" | Out-Null
Copy-Item -LiteralPath "$root/skills/skill-character-3d" -Destination "$work/.agents/skills" -Recurse
$loop="$work/.agents/skills/skill-character-3d/scripts/loop.ps1"
function Check([bool]$Ok,[string]$Name) { if (!$Ok) { throw "Failed: $Name" } }
function Reject([hashtable]$Options,[string]$Why) {
    $before=(Get-FileHash -LiteralPath $scene).Hash
    $failed=$false
    try { $null=& $loop $project @call @Options 2>$null }
    catch { $failed=$true }
    Check ($failed -and (Get-FileHash -LiteralPath $scene).Hash -eq $before) $Why
}
Push-Location $work
try {
    $scene='unit hero.vbuilder'
    $project='unit hero.vproject'
    '{"schema":"vbuilder.project/1","name":"Live","sceneSources":["unit hero.vbuilder"]}' | Set-Content -LiteralPath $project
    'let w = 20','part "head" = box(w,20,20) |> color("#405066")','check watertight' | Set-Content -LiteralPath $scene
    $base=& $loop $project @call | ConvertFrom-Json
    Check ($base.parts -eq 1 -and !$base.published -and !(Get-ChildItem $base.reports -Filter '*.png')) 'default is data only'
    $edit=@{base_sha256=$base.base_sha256;edits=@(@{op='set_let';name='w';value='24'})}
    $edit | ConvertTo-Json -Depth 5 | Set-Content edit.json
    $try=& $loop $project @call -Patch edit.json -Image Front | ConvertFrom-Json
    Check ((Get-Item -LiteralPath $try.image).Length -gt 0 -and @(Get-ChildItem $try.reports -Filter '*.png').Count -eq 1) 'one requested preview'
    $cel=& $loop $project @call -Patch edit.json -Image Front -Shading Cel | ConvertFrom-Json
    Check ($cel.shading -eq 'cel' -and $try.shading -eq 'studio' -and $cel.after_sha256 -eq $try.after_sha256 -and
        (Get-FileHash $cel.image).Hash -ne (Get-FileHash $try.image).Hash) 'same draft, different look'
    Reject @{Shading='Cel'} 'never request implicit image'
    $review="$($try.reports)/summary.json"
    Check (!$try.published -and ($try.after_sha256 -ne $base.base_sha256) -and
        (Get-FileHash -LiteralPath $scene).Hash -eq $base.base_sha256 -and
        (Get-FileHash -LiteralPath "$($try.reports)/draft.vbuilder").Hash -eq $try.after_sha256) 'isolated draft'
    Reject @{Patch='edit.json';Publish="$($base.reports)/summary.json"} 'different candidate'
    Reject @{Patch='edit.json';Mode='Gui'} 'no mixed GUI edit'
    $manifest=Get-Content -Raw -LiteralPath $project
    $manifest.Replace('"Live"','"Other"') | Set-Content -NoNewline -LiteralPath $project
    Reject @{Patch='edit.json';Publish=$review} 'project changed since review'
    $manifest | Set-Content -NoNewline -LiteralPath $project
    $done=& $loop $project @call -Patch edit.json -Publish $review | ConvertFrom-Json
    Check ($done.published -and $done.rev -gt 1 -and (Get-FileHash $scene).Hash -eq $try.after_sha256) 'exact publication'
    Add-Content -LiteralPath $scene '# human'
    Reject @{Patch='edit.json';Publish=$review} 'stale human edit'
    $edit.base_sha256=(Get-FileHash $scene).Hash.ToLowerInvariant()
    $edit.edits[0].value='broken('
    $edit | ConvertTo-Json -Depth 5 | Set-Content edit.json
    Reject @{Patch='edit.json'} 'invalid candidate'
    "Character loop OK: $work"
} finally { Pop-Location }
