#requires -Version 7.0
<#
.SYNOPSIS
  VB-050 capability fact audit: cross-check help, spec, CLI, desktop panel data,
  capability docs and test evidence for IK / UV / CurveEdit / FBX / glTF / Morph.
.DESCRIPTION
  Runs the built vbuilder-cli in an isolated VBUILDER_HOME and writes temporary
  artifacts under build/test-out/. Pure PowerShell 7; no Python or network.
#>
[CmdletBinding()]
param([string]$Cli = '')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrEmpty($Cli)) {
    $Cli = Join-Path $root ('build/bin/vbuilder-cli' + $(if ($IsWindows) { '.exe' } else { '' }))
}
if (!(Test-Path -LiteralPath $Cli -PathType Leaf)) {
    Write-Error "vbuilder-cli not found: $Cli (build it first: pwsh -NoProfile -File scripts/build.ps1)"
    exit 1
}
$Cli = (Resolve-Path -LiteralPath $Cli).Path
$previousHome = $env:VBUILDER_HOME
$runId = [guid]::NewGuid().ToString('N')
$workDir = Join-Path $root "build/test-out/capability-docs-$runId"
New-Item -ItemType Directory -Force -Path $workDir | Out-Null
$env:VBUILDER_HOME = Join-Path $workDir 'home'

$script:passed = 0
$script:failures = New-Object System.Collections.Generic.List[string]
$script:warnings = New-Object System.Collections.Generic.List[string]
$script:facts = New-Object System.Collections.Generic.List[object]

function Check([bool]$Value, [string]$Name, [string]$Detail = '') {
    if ($Value) { $script:passed++ }
    else {
        $msg = $Name
        if ($Detail -ne '') { $msg = $Name + ' :: ' + $Detail }
        $script:failures.Add($msg)
    }
}
function Warn([string]$Message) { $script:warnings.Add($Message) }
function Invoke-Raw([string[]]$Arguments) {
    $raw = & $Cli @Arguments 2>&1
    $code = $LASTEXITCODE
    return [pscustomobject]@{ code = $code; text = (($raw | Out-String).Trim()) }
}
function Invoke-Json([string[]]$Arguments) {
    $full = @($Arguments)
    if ($full -notcontains '--json') { $full += '--json' }
    $r = Invoke-Raw $full
    if ($r.code -ne 0) { throw "command failed (exit $($r.code)): $($Arguments -join ' ') -> $($r.text)" }
    try { return ($r.text | ConvertFrom-Json -AsHashtable -Depth 100) }
    catch { throw "invalid JSON from $($Arguments -join ' '): $($r.text.Substring(0,[Math]::Min(240,$r.text.Length)))" }
}
function Read-RepoText([string]$Rel) {
    $full = Join-Path $root $Rel
    if (!(Test-Path -LiteralPath $full -PathType Leaf)) { return $null }
    return (Get-Content -Raw -LiteralPath $full)
}
function Count-Tests([string]$Rel) {
    $text = Read-RepoText $Rel
    if ($null -eq $text) { return -1 }
    return ([regex]::Matches($text, '@Test\s+fn\s+')).Count
}

$exitCode = 0
Push-Location $root
try {
    # 1. Help vs machine spec CLI surface
    $help = Invoke-Raw @('help')
    Check ($help.code -eq 0 -and $help.text.Contains('Commands:') -and $help.text.Contains('Common options:')) 'help prints command overview'
    $spec = Invoke-Json @('spec','cli')
    Check ($spec.schema -eq 'vbuilder.spec/1' -and $spec.ok) 'spec cli schema/ok'
    $commands = @($spec.cli.commands)
    Check ($commands.Count -ge 35) 'spec cli advertises command set' "count=$($commands.Count)"
    $top = @($commands | ForEach-Object { ([string]$_.name -split ' ')[0] } | Sort-Object -Unique)
    $missingHelp = @($top | Where-Object { $help.text -notmatch ('(?m)^\s*' + [regex]::Escape($_) + '\b') })
    $helpGaps = @('asset','compare','rig')
    $unexpectedHelp = @($missingHelp | Where-Object { $helpGaps -notcontains $_ })
    Check ($unexpectedHelp.Count -eq 0) 'help covers spec cli command groups (outside documented gaps)' ($unexpectedHelp -join ', ')
    if ($missingHelp.Count -gt 0) { Warn ('help omits standalone command entries: ' + ($missingHelp -join ', ') + ' (spec cli still advertises them; main.wang/help is outside this batch)') }
    $meshExports = @($spec.cli.mesh_exports)
    foreach ($fmt in @('glb','gltf','fbx','dae','usda','obj','stl','ply')) {
        Check ($meshExports -contains $fmt) "spec cli mesh export $fmt" ($meshExports -join ',')
    }
    $animExports = @($spec.cli.animation_exports)
    foreach ($fmt in @('glb','gltf','bvh')) {
        Check ($animExports -contains $fmt) "spec cli animation export $fmt" ($animExports -join ',')
    }
    if ($animExports -notcontains 'fbx') {
        Warn 'spec cli animation_exports does not list fbx yet; skeletal FBX export is verified by real anim bake below and docs/fbx-skel.md'
    }
    $specCore = Invoke-Json @('spec','core')
    $coreText = [string]$specCore.spec
    Check ($coreText.Contains('uv(') -and $coreText.Contains('sweep(') -and $coreText.Contains('profile_loft')) 'spec core declares uv/sweep/profile_loft'
    $specAll = Invoke-Json @('spec','all')
    Check ($specAll.ok -and $specAll.ContainsKey('cli') -and $specAll.ContainsKey('materials') -and $specAll.ContainsKey('scene')) 'spec all returns composed specification'
    $helpHasIk = $help.text -match '(?i)\bIK\b'
    Check $helpHasIk 'help mentions IK timeline support'

    # 2. Operation registry parity, metadata and generic validation surface
    $parity = Invoke-Json @('studio','ops','--parity','--json')
    Check ($parity.schema -eq 'vbuilder.operations.parity/1' -and $parity.ok) 'operation registry parity ok'
    Check (@($parity.missing_cli).Count -eq 0 -and @($parity.missing_keymap).Count -eq 0 -and @($parity.missing_agent).Count -eq 0 -and @($parity.missing_mcp).Count -eq 0) 'operation registry parity lists empty' ($parity | ConvertTo-Json -Compress -Depth 5)
    $catalog = Invoke-Json @('studio','ops','--json')
    Check ($catalog.schema -eq 'vbuilder.operations/1' -and $catalog.ok) 'operation catalog schema/ok'
    Check ([int]$catalog.count -ge 100) 'operation catalog covers merged channels' "count=$($catalog.count)"
    $counts = $catalog.counts
    Check ([int]$counts.cli -ge 35 -and [int]$counts.keymap -ge 35 -and [int]$counts.mcp -ge 30 -and [int]$counts.agent -ge 15) 'operation catalog channel counts' ($counts | ConvertTo-Json -Compress)
    $emptyParams = @()
    $missingExamples = @()
    $badRules = @()
    $missingDocs = @()
    foreach ($op in @($catalog.operations)) {
        $id = [string]$op.id
        $channels = @($op.channels)
        $isCli = $channels -contains 'cli'
        $isKey = $channels -contains 'keymap'
        $isTool = ([string]$op.category -eq 'tool')
        if ($null -eq $op.params -or $op.params -isnot [hashtable]) { $badRules += "${id}:params-not-object"; continue }
        $isAgent = ([string]$op.category -eq 'agent')
        $pkeys = @($op.params.Keys)
        $needsParams = (($isCli -and [string]$op.category -eq 'cli') -or $isKey -or $isTool)
        if ($needsParams -and $pkeys.Count -eq 0) { $emptyParams += $id }
        $examples = @($op.examples)
        if ($examples.Count -eq 0 -or [string]$examples[0] -eq '') { $missingExamples += $id }
        foreach ($pk in $pkeys) {
            $rule = $op.params[$pk]
            if ($null -eq $rule -or [string]$rule.type -eq '') { $badRules += "${id}.${pk}:no-type"; continue }
            if ((-not $isAgent) -and ($rule.type -in @('integer','number')) -and ($null -eq $rule.minimum -or $null -eq $rule.maximum)) { $badRules += "${id}.${pk}:no-range" }
            if ($null -ne $rule.enum -and @($rule.enum).Count -eq 0) { $badRules += "${id}.${pk}:empty-enum" }
        }
        $docs = [string]$op.docs
        if ($docs -ne '' -and !(Test-Path -LiteralPath (Join-Path $root $docs) -PathType Leaf)) { $missingDocs += "$id->$docs" }
    }
    Check ($emptyParams.Count -eq 0) 'CLI/keymap/tool entries publish non-empty params metadata' ($emptyParams -join ', ')
    Check ($missingExamples.Count -eq 0) 'every operation publishes a concrete example' ($missingExamples -join ', ')
    Check ($badRules.Count -eq 0) 'parameter rules carry type/range/enum metadata' (($badRules | Select-Object -First 8) -join ', ')
    Check ($missingDocs.Count -eq 0) 'operation docs paths exist' ($missingDocs -join ', ')
    $moveOp = Invoke-Json @('studio','ops','--id','move','--json')
    Check ($moveOp.ok -and $moveOp.operation.params.amount.unit -eq 'model_unit' -and $null -ne $moveOp.operation.params.amount.minimum -and $null -ne $moveOp.operation.params.amount.maximum) 'keymap move entry publishes unit/range metadata'
    $animOp = Invoke-Json @('studio','ops','--id','anim','--json')
    Check ($animOp.ok -and $animOp.operation.params.height.unit -eq 'mm' -and [int]$animOp.operation.params.fps.maximum -eq 120 -and (@($animOp.operation.required) -contains 'subcommand')) 'CLI anim entry publishes unit/range/required metadata'
    $toolOp = Invoke-Json @('studio','ops','--id','viewport.cache','--json')
    Check ($toolOp.ok -and $toolOp.operation.params.file.type -eq 'string' -and (@($toolOp.operation.required) -contains 'file') -and (Test-Path -LiteralPath (Join-Path $root ([string]$toolOp.operation.docs))) ) 'tool viewport.cache entry publishes file schema and docs'

    # 3. Desktop panels source vs registry and docs
    $panelSrc = Read-RepoText 'src/DesktopPanels.wang'
    $panelIds = @()
    if ($panelSrc) {
        $m = [regex]::Match($panelSrc, 'fn panel_ids\(\) -> List<string> \{[\s\S]*?const all=\[([^\]]+)\];')
        if ($m.Success) { $panelIds = @([regex]::Matches($m.Groups[1].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }) }
    }
    $docsMatch = [regex]::Match($panelSrc, 'fn tool_docs\(\) -> \[string\] \{[\s\S]*?return \[([^\]]+)\];')
    $panelDocs = @()
    if ($docsMatch.Success) { $panelDocs = @([regex]::Matches($docsMatch.Groups[1].Value, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }) }
    Check ($panelIds.Count -eq 16) 'DesktopPanels declares 16 tool panels' "count=$($panelIds.Count)"
    $studioDoc = Read-RepoText 'docs/studio.md'
    $panelDocText = Read-RepoText 'docs/desktop-panels.md'
    Check ($studioDoc -and $studioDoc.Contains('DesktopPanels') -and $studioDoc.Contains('delivery.model')) 'docs/studio.md describes DesktopPanels command-search tools' ''
    foreach ($panelId in $panelIds) {
        $op = $null
        foreach ($candidate in @($catalog.operations)) { if ([string]$candidate.id -eq $panelId) { $op = $candidate; break } }
        Check ($null -ne $op -and [string]$op.category -eq 'tool') "desktop panel $panelId registered as tool" ''
        if ($null -ne $op) {
            Check ((Test-Path -LiteralPath (Join-Path $root ([string]$op.docs)) -PathType Leaf)) "desktop panel $panelId docs exists" ([string]$op.docs)
        }
        Check ($null -ne $panelDocText -and $panelDocText.Contains($panelId)) "desktop panel $panelId listed in docs/desktop-panels.md" ''
    }
    foreach ($d in $panelDocs) {
        Check (Test-Path -LiteralPath (Join-Path $root $d) -PathType Leaf) "DesktopPanels tool doc exists: $d" ''
    }

    # 4. Compare table vs docs/blender-comparison.md
    $compare = Invoke-Json @('compare','blender','--json')
    Check ($compare.schema -eq 'vbuilder.blender.comparison/1' -and @($compare.areas).Count -ge 33) 'compare blender JSON available' "areas=$(@($compare.areas).Count)"
    $tableDoc = Read-RepoText 'docs/blender-comparison.md'
    $docRows = @{}
    if ($tableDoc) {
        $inTable = $false
        foreach ($line in ($tableDoc -split "\r?\n")) {
            if ($line -match '^\|\s*Domain\s*\|') { $inTable = $true; continue }
            if ($inTable) {
                if ($line -notmatch '^\|') { break }
                if ($line -match '^\|[-: ]+\|') { continue }
                $cells = @($line.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
                if ($cells.Count -ge 3) { $docRows[$cells[0]] = $cells[2] }
            }
        }
    }
    Check ($docRows.Count -eq @($compare.areas).Count) 'blender comparison doc row count matches CLI' "doc=$($docRows.Count) cli=$(@($compare.areas).Count)"
    $rowMismatch = @()
    foreach ($area in @($compare.areas)) {
        $name = [string]$area.area
        if (!$docRows.ContainsKey($name)) { $rowMismatch += "${name}:missing"; continue }
        if ($docRows[$name] -ne [string]$area.status) { $rowMismatch += "${name}:$($docRows[$name])!=$($area.status)" }
    }
    Check ($rowMismatch.Count -eq 0) 'blender comparison doc domains/statuses match CLI' ($rowMismatch -join ', ')

    # 5. Stale claim scan on capability docs + positive fact evidence
    $capabilityDocs = @('docs/operations.md','docs/studio.md','docs/blender-comparison.md','docs/ANIMATION.md','docs/IMPORT.md','docs/ik.md','docs/uv-tools.md','docs/curve-edit.md','docs/fbx-skel.md','docs/gltf-scene.md','docs/skin-import.md','docs/morph.md','docs/pose-constraints.md')
    foreach ($d in $capabilityDocs) { Check (Test-Path -LiteralPath (Join-Path $root $d) -PathType Leaf) "capability doc exists: $d" '' }
    $stalePatterns = @(
        '(?i)\bno IK\b',
        '(?i)\bno constraints\b',
        '(?i)\bno curve editor\b',
        '(?i)\bno UV unwrap\b',
        '(?i)\bno FBX\b',
        '(?i)\bno USD\b',
        '(?i)glTF 2\.0 binary \(.*glb.*\) only',
        '(?i)or skeletal FBX'
    )
    $staleHits = @()
    foreach ($d in @('docs/operations.md','docs/blender-comparison.md','docs/ANIMATION.md','docs/IMPORT.md','docs/studio.md')) {
        $text = Read-RepoText $d
        if ($null -eq $text) { continue }
        foreach ($pat in $stalePatterns) {
            if ($text -match $pat) { $staleHits += "$d / $pat" }
        }
    }
    Check ($staleHits.Count -eq 0) 'capability docs contain no stale capability claims' ($staleHits -join '; ')

    $factSpecs = @(
        @{ id='IK'; docs=@('docs/ik.md','docs/ANIMATION.md','docs/IMPORT.md'); sources=@('src/TwoBone.wang'); tests=@('tests/timeline_ik.test.wang'); terms=@('ik.md') },
        @{ id='UV'; docs=@('docs/uv-tools.md','docs/IMPORT.md'); sources=@('src/UvTools.wang'); tests=@('tests/uv_tools.test.wang'); terms=@('uv-tools.md') },
        @{ id='CurveEdit'; docs=@('docs/curve-edit.md','docs/ANIMATION.md','docs/IMPORT.md'); sources=@('src/CurveEdit.wang'); tests=@('tests/curve_edit.test.wang'); terms=@('curve-edit.md') },
        @{ id='SkeletalFBX'; docs=@('docs/fbx-skel.md','docs/ANIMATION.md','docs/IMPORT.md','docs/blender-comparison.md'); sources=@('src/FbxSkel.wang'); tests=@('tests/fbx_skel.test.wang'); terms=@('fbx-skel.md') },
        @{ id='GltfIntake'; docs=@('docs/skin-import.md','docs/gltf-scene.md','docs/IMPORT.md'); sources=@('src/GltfScene.wang'); tests=@('tests/gltf_scene_import.test.wang','tests/editable_import.test.wang'); terms=@('skin-import.md') },
        @{ id='Morph'; docs=@('docs/morph.md','docs/ANIMATION.md','docs/IMPORT.md'); sources=@('src/Morph.wang'); tests=@('tests/morph.test.wang'); terms=@('morph.md') },
        @{ id='PoseConstraints'; docs=@('docs/pose-constraints.md','docs/ANIMATION.md','docs/IMPORT.md'); sources=@('src/PoseConstraints.wang'); tests=@('tests/pose_constraints.test.wang'); terms=@('pose-constraints.md') }
    )
    foreach ($fact in $factSpecs) {
        foreach ($d in $fact.docs) {
            $text = Read-RepoText $d
            Check ($null -ne $text -and $text.Length -gt 80) "fact $($fact.id) doc exists: $d" ''
        }
        foreach ($s in $fact.sources) {
            $text = Read-RepoText $s
            Check ($null -ne $text -and $text.Length -gt 40) "fact $($fact.id) source exists: $s" ''
        }
        foreach ($t in $fact.tests) {
            $n = Count-Tests $t
            Check ($n -gt 0) "fact $($fact.id) test evidence: $t" "tests=$n"
        }
        $primary = Read-RepoText $fact.docs[0]
        $primaryOk = $false
        if ($primary) {
            if ($fact.id -eq 'IK') { $primaryOk = $primary -match 'timeline|TwoBone' }
            elseif ($fact.id -eq 'UV') { $primaryOk = $primary -match 'uv\.unwrap|uv\.pack|agent probe --uv' }
            elseif ($fact.id -eq 'CurveEdit') { $primaryOk = $primary -match 'CurveEdit|edit_curve|Bezier' }
            elseif ($fact.id -eq 'SkeletalFBX') { $primaryOk = $primary -match 'FbxSkel|anim bake|FBX 7\.4' }
            elseif ($fact.id -eq 'GltfIntake') { $primaryOk = $primary -match 'glTF|gltf|GLB' }
            elseif ($fact.id -eq 'Morph') { $primaryOk = $primary -match 'shape\.correct|Morph|shape animation' }
            elseif ($fact.id -eq 'PoseConstraints') { $primaryOk = $primary -match 'chain_ik|anim\.limit|constraint|IK' }
        }
        Check $primaryOk "fact $($fact.id) primary doc describes capability" $fact.docs[0]
        $linked = $false
        foreach ($d in @('docs/ANIMATION.md','docs/IMPORT.md')) {
            $text = Read-RepoText $d
            if ($text -and $text.Contains($fact.terms[0])) { $linked = $true }
        }
        Check $linked "fact $($fact.id) referenced from ANIMATION/IMPORT corrections" $fact.terms[0]
        $script:facts.Add([ordered]@{ id=$fact.id; docs=$fact.docs; sources=$fact.sources; tests=$fact.tests; status='verified' })
    }
    $studioText = Read-RepoText 'docs/studio.md'
    Check ($studioText -and $studioText.Contains('过时能力说明更正') -and $studioText.Contains('设计规范与英文标签适配') -and $studioText.Contains('快捷键冲突编辑器')) 'docs/studio.md appended VB-050/VB-092/VB-098 notes'
    Check ($studioText -and $studioText.Contains('[双骨 IK](ik.md)') -and $studioText.Contains('[uv-tools](uv-tools.md)') -and $studioText.Contains('[fbx-skel](fbx-skel.md)')) 'docs/studio.md corrections link IK/UV/FBX docs'

    # 6. Real CLI smoke evidence: anim names, skeletal FBX bake, context audit
    $names = Invoke-Json @('anim','names','--json')
    Check (@($names.clips).Count -ge 128) 'anim names lists built-in clip library' "clips=$(@($names.clips).Count)"
    $fbxOut = Join-Path $workDir 'walk.fbx'
    $bake = Invoke-Raw @('anim','bake','examples/characters/human_180.vbuilder','--anim','walk','-o',$fbxOut,'--json')
    Check ($bake.code -eq 0 -and (Test-Path -LiteralPath $fbxOut -PathType Leaf)) 'CLI anim bake writes skeletal FBX' $bake.text
    if (Test-Path -LiteralPath $fbxOut -PathType Leaf) {
        $fbxText = Get-Content -Raw -LiteralPath $fbxOut
        Check ($fbxText.Contains('FBXVersion: 7400') -and $fbxText.Contains('Deformer:') -and $fbxText.Contains('AnimStack::walk')) 'skeletal FBX contains header/Deformer/AnimStack' ''
    }
    $keymapPath = Join-Path $workDir 'probe.keymap.json'
    '{"schema":"vbuilder.keymap/1","name":"Probe","base":"vbuilder","bindings":{"move":"Space"}}' | Set-Content -LiteralPath $keymapPath -Encoding utf8
    $km = Invoke-Json @('studio','audit','keymap',$keymapPath,'--json')
    Check ($km.ok -and @($km.contexts).Count -eq 5) 'studio audit keymap publishes 5 contexts' "contexts=$(@($km.contexts).Count)"
    $fullContext = @($km.contexts | Where-Object { $_.id -eq 'full' })
    $layoutContext = @($km.contexts | Where-Object { $_.id -eq 'layout' })
    Check ($fullContext.Count -eq 1 -and [int]$fullContext[0].count -ge 1) 'context audit flags move/play conflict in full context' ''
    Check ($layoutContext.Count -eq 1 -and [int]$layoutContext[0].count -eq 0) 'context audit keeps layout free of motion-only conflict' ''
    $opsDoc = Read-RepoText 'docs/operations.md'
    Check ($opsDoc -and $opsDoc.Contains('params') -and $opsDoc.Contains('model_unit') -and $opsDoc.Contains('exclusive')) 'docs/operations.md documents params/units/validation'
    $tokenSrc = Read-RepoText 'src/DesignTokens.wang'
    $tokenTest = Count-Tests 'tests/registry_capabilities.test.wang'
    Check ($null -ne $tokenSrc -and $tokenTest -gt 0) 'DesignTokens module and registry_capabilities tests exist' "tests=$tokenTest"
}
catch {
    $script:failures.Add('unexpected exception: ' + $_.Exception.Message)
}
finally {
    $env:VBUILDER_HOME = $previousHome
    Pop-Location
}
$ok = ($script:failures.Count -eq 0)
$result = [ordered]@{}
$result['schema'] = 'vbuilder.capability-docs/1'
$result['ok'] = $ok
$result['cli'] = $Cli
$result['checks_passed'] = $script:passed
$result['checks_failed'] = $script:failures.Count
$result['failures'] = @($script:failures)
$result['warnings'] = @($script:warnings)
$result['facts'] = $script:facts.ToArray()
$result['artifacts'] = $workDir
Write-Host ('CAPABILITY-DOCS-RESULT ' + ($result | ConvertTo-Json -Compress -Depth 10))
if (!$ok) { exit 1 }
exit 0
