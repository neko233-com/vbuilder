#requires -Version 7.0
# Drive the public stdio endpoint. Run inside a disposable project so both
# the journal and every scene lock stay out of the user's workspace.
[CmdletBinding()]
param([string]$Binary, [string]$Character, [ValidatePattern('^[A-Za-z0-9_-]+$')][string]$RunGroup)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path -Parent $PSScriptRoot
if (!(($IsMacOS -and [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'Arm64') -or
      ($IsWindows -and [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'X64'))) {
    throw 'Use macOS arm64 or Windows x64.'
}
if (!$Binary) {
    $Binary = Join-Path $root 'build/bin/vbuilder-cli'
    if ($IsWindows) { $Binary += '.exe' }
}
$Binary = (Resolve-Path -LiteralPath $Binary).Path
if ($Character) { $Character = (Resolve-Path -LiteralPath $Character).Path }
$runRoot = Join-Path $root 'build'
if ($RunGroup) { $runRoot = Join-Path $runRoot $RunGroup }
$dir = Join-Path $runRoot ('code-mode-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir | Out-Null
$homeBefore = $env:VBUILDER_HOME
$script:passed = 0

function Confirm-CodeMode([bool]$Condition, [string]$Description) {
    if (!$Condition) { throw "Code Mode check failed ($Description)" }
    $script:passed++
}
function New-CodeRequest([int]$Id, [string]$Name, [hashtable]$Arguments) {
    $q = @{ jsonrpc = '2.0'; id = $Id; method = 'tools/call'; params = @{ name = $Name; arguments = $Arguments } }
    return ($q | ConvertTo-Json -Depth 40 -Compress -EscapeHandling EscapeNonAscii)
}
function Invoke-CodeStream([string[]]$Lines, [switch]$Full) {
    $options = @('mcp','--stdio')
    if (!$Full) { $options += '--code-mode' }
    $responses = @($Lines | & $Binary @options)
    Confirm-CodeMode ($LASTEXITCODE -eq 0 -and $responses.Count -eq $Lines.Count) 'one reply per request'
    return $responses
}
function Read-CodeResult([string]$Line, [int]$Id, [switch]$Failed) {
    $response = $Line | ConvertFrom-Json -Depth 100
    Confirm-CodeMode ($response.id -eq $Id -and $response.result.isError -eq $Failed.IsPresent) "RPC $Id"
    return ($response.result.content[0].text | ConvertFrom-Json -Depth 100)
}
function Measure-CodeBytes([string]$Text) {
    return [Text.Encoding]::UTF8.GetByteCount($Text)
}

Push-Location $dir
try {
    $env:VBUILDER_HOME = Join-Path $dir 'home'
    Copy-Item (Join-Path $root 'examples/bracket.vbuilder') 'model.vbuilder'
    $list = '{"jsonrpc":"2.0","method":"tools/list","id":1}'
    $full = Invoke-CodeStream @($list) -Full
    $direct = New-CodeRequest 2 'scene_state' @{path='model.vbuilder'}
    $bad = New-CodeRequest 3 'code_execute' @{code='return vb.plugin_call({});'}
    $search = New-CodeRequest 4 'code_search' @{name='patch'}
    $preview = @'
const s=vb.scene_state({path:input.path});
const before=vb.verify({path:input.path});
assert(len(before.checks)>0);
const p=vb.patch({path:input.path,base_sha256:s.sha256,edits:[{op:"set_let",name:"w",value:"64"}]});
assert(p.parts==len(s.parts));
return {count:p.parts,name:s.parts[0].name};
'@
    $params = @{code=$preview;input=@{path='model.vbuilder'}}
    $initial = (Get-FileHash 'model.vbuilder').Hash.ToLowerInvariant()
    $lines = Invoke-CodeStream @($list,$direct,$bad,$search,(New-CodeRequest 5 'code_execute' $params))
    $names = ($lines[0] | ConvertFrom-Json -Depth 60).result.tools.name
    Confirm-CodeMode (($names -join ',') -ceq 'code_search,code_execute') 'compact tool list'
    Confirm-CodeMode (($lines[1] | ConvertFrom-Json).result.isError -eq $true) 'direct tool rejected'
    $null = Read-CodeResult $lines[2] 3 -Failed
    $method = Read-CodeResult $lines[3] 4
    Confirm-CodeMode ($method.method.effect -ceq 'stage') 'patch effect'
    $r = Read-CodeResult $lines[4] 5
    Confirm-CodeMode ($r.ok -and !$r.committed -and $r.preview.base_sha256 -ceq $initial -and $r.result.name -ceq 'base') 'source identity'
    Confirm-CodeMode (!(Test-Path '.vbuilder') -and (Get-FileHash 'model.vbuilder').Hash -eq $initial) 'preview has no writes'
    $params.commit = $r.commit_token
    $reject = $params.Clone()
    $reject.code = $preview.Replace('assert(p.parts==len(s.parts))','assert(false)')
    $write = New-CodeRequest 7 'code_execute' $params
    $lines2 = Invoke-CodeStream @((New-CodeRequest 6 'code_execute' $reject),$write,$write,(New-CodeRequest 8 'code_execute' @{code='return "万汐";'}))
    $aborted = Read-CodeResult $lines2[0] 6 -Failed
    Confirm-CodeMode (!$aborted.committed) 'later assertion rolls back'
    $posted = Read-CodeResult $lines2[1] 7
    Confirm-CodeMode ($posted.committed -and $posted.receipt.rev -gt 0 -and $posted.receipt.after_sha256 -ceq $r.preview.after_sha256) 'publish'
    $null = Read-CodeResult $lines2[2] 7 -Failed
    Confirm-CodeMode ((Read-CodeResult $lines2[3] 8).result -ceq '万汐') 'stream recovers with Unicode'
    Confirm-CodeMode ((Get-FileHash 'model.vbuilder').Hash -eq $r.preview.after_sha256) 'stored bytes'
    $journal = @(Get-Content '.vbuilder/journal.ndjson' | ConvertFrom-Json | Where-Object source -eq 'patch')
    Confirm-CodeMode ($journal.Count -eq 1) 'only one recorded patch'
    $report = [ordered]@{ full_list_bytes=Measure-CodeBytes $full; compact_list_bytes=Measure-CodeBytes $lines[0] }
    $selection = New-CodeRequest 12 'code_execute' @{
        code='return vb.scene_state({path:input.path,expect_sha256:input.digest,compact:true,part:"base",stages:true});'
        input=@{path='model.vbuilder';digest=$r.preview.after_sha256}
    }
    $page = Read-CodeResult (Invoke-CodeStream @($selection)) 12
    Confirm-CodeMode ($page.result.matches -eq 1 -and $page.result.parts[0].stages.Count -eq 3) 'page selected pipeline only'
    $bakeTool = Read-CodeResult (Invoke-CodeStream @((New-CodeRequest 13 'code_search' @{name='motion_bake'}))) 13
    Confirm-CodeMode ($bakeTool.method.effect -ceq 'stage' -and !$bakeTool.method.inputSchema.properties.out) 'bake has a write barrier'
    if ($Character) {
        $project = Join-Path $Character 'patrol.vproject'
        $recipe = Get-Content (Join-Path $Character 'patrol.performance.json') -Raw | ConvertFrom-Json -AsHashtable
        $program = Get-Content (Join-Path $root 'examples/code/wanxi.vbcode') -Raw
        $library = New-CodeRequest 9 'motion_compose' @{project=$project;list=$true}
        $take = New-CodeRequest 10 'motion_compose' @{project=$project;recipe=$recipe}
        $single = New-CodeRequest 11 'code_execute' @{code=$program;input=@{project=$project;recipe=$recipe}}
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $pair = Invoke-CodeStream @($library,$take) -Full
        $report.direct_ms = $clock.ElapsedMilliseconds
        $clock.Restart()
        $one = Invoke-CodeStream @($single)
        $report.compact_ms = $clock.ElapsedMilliseconds
        $bank = Read-CodeResult $pair[0] 9
        $motion = Read-CodeResult $pair[1] 10
        $summary = Read-CodeResult $one 11
        Confirm-CodeMode ($summary.calls -eq 2 -and $summary.result.project_clips -eq $bank.project_clips -and $summary.result.expressions.Count -eq 12) 'Wanxi inventory'
        Confirm-CodeMode ($summary.result.timeline_sha256 -ceq $motion.timeline_sha256 -and $summary.result.keys -eq $motion.keys -and $summary.result.active_layers -eq 9) 'identical take'
        $report.direct_reply_bytes = Measure-CodeBytes ($pair -join "`n")
        $report.compact_reply_bytes = Measure-CodeBytes $one
        $report.performance = $summary.result
        $transfer = New-CodeRequest 14 'code_execute' @{
            code=Get-Content (Join-Path $root 'examples/code/wanxi-transfer.vbcode') -Raw
            input=@{
                target=Join-Path $root 'examples/hero_champion.vbuilder'
                donor=$project
                project_revision=$bank.project_revision
                bank_sha256=$bank.bank_sha256
            }
        }
        $other = Read-CodeResult (Invoke-CodeStream @($transfer)) 14
        Confirm-CodeMode ($other.calls -eq 2 -and $other.result.source_bones -eq $bank.bones -and
            $other.result.target_bones -eq 21 -and $other.result.matched -eq 21 -and $other.result.rise_m -gt 0.1) 'retarget character jump and sample root'
        $report.transfer = $other.result
        $output = 'watch-quay.glb'
        $bake = @{
            code=Get-Content (Join-Path $root 'examples/code/wanxi-bake.vbcode') -Raw
            input=@{project=$project;recipe=$recipe;path=$output}
        }
        $plan = Read-CodeResult (Invoke-CodeStream @((New-CodeRequest 15 'code_execute' $bake))) 15
        Confirm-CodeMode ($plan.calls -eq 5 -and !$plan.committed -and $plan.preview.dry_run -and
            !(Test-Path $output) -and $plan.commit_token.Length -eq 64) 'preview leaves no model'
        Confirm-CodeMode ($plan.result.tracks -eq ($motion.tracks+1) -and
            [Math]::Abs($plan.result.head_turn_deg - 8.0) -lt 0.001) 'bounded head correction'
        $bake.commit = $plan.commit_token
        $posted = Read-CodeResult (Invoke-CodeStream @((New-CodeRequest 16 'code_execute' $bake))) 16
        Confirm-CodeMode ($posted.committed -and !$posted.receipt.dry_run -and
            $posted.receipt.sha256 -ceq $plan.preview.sha256 -and
            (Get-FileHash $output).Hash -eq $posted.receipt.sha256 -and
            (Get-Item $output).Length -eq $posted.receipt.bytes) 'GLB matches its preview'
        $check = & $Binary anim check $output --json | ConvertFrom-Json
        Confirm-CodeMode ($LASTEXITCODE -eq 0 -and $check.ok -and $check.clips -eq 1 -and
            $check.joints -eq $bank.bones -and $check.channels -eq $posted.receipt.channels -and
            $check.badWeightVertices -eq 0 -and $check.badQuaternions -eq 0) 'animated GLB readback'
        $report.bake = $posted.result
        $report.readback = $check
    }
    $report.passed = $script:passed
    $report | ConvertTo-Json -Depth 20 | Tee-Object -FilePath 'report.json'
    Write-Host $dir
} finally {
    Pop-Location
    $env:VBUILDER_HOME = $homeBefore
}
