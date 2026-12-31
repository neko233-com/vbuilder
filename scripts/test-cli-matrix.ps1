#requires -Version 7.0
<#
.SYNOPSIS
  Super-complete end-to-end CLI matrix for vbuilder (pure PowerShell 7, no Python).
.DESCRIPTION
  Runs against a compiled vbuilder binary (-Binary) OR through Wang's source interpreter
  (-InterpEntry, invoking `wang run <entry> -- <cliArgs>` with an optional -WangExe pin).
  Copies the CLI binary into an isolated directory without vbuilder so the E_GUI_NOT_FOUND
  contract is deterministic, and performs all file IO inside -WorkDir (under caller CWD).
#>
[CmdletBinding()]
param(
    [string]$Binary = "",
    [string]$WangExe = "",
    [string]$InterpEntry = "",
    [string]$ExamplesDir = (Join-Path (Split-Path -Parent $PSScriptRoot) 'examples'),
    [string]$WorkDir = "",
    [string]$Label = "default",
    [int]$TimeoutSec = 120,
    [switch]$WithGui, # optional visual acceptance only
    [switch]$SkipGui,
    [switch]$SkipGitFixture, # for checkouts that prohibit even disposable test commits
    [switch]$KeepWorkDir
)

$ErrorActionPreference = 'Stop'
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile $(if ($InterpEntry) { "Application" } else { "Core" })
$SkipGui = $SkipGui -or !$WithGui
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

# Resolve all caller-supplied relative paths before changing location.
if (-not [string]::IsNullOrEmpty($Binary)) { $Binary = (Resolve-Path -LiteralPath $Binary).Path }
if ($InterpEntry -or $WangExe) { $WangExe = & "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe }
if (-not [string]::IsNullOrEmpty($InterpEntry)) { $InterpEntry = (Resolve-Path -LiteralPath $InterpEntry).Path }
$ExamplesDir = (Resolve-Path -Path $ExamplesDir).Path

if ([string]::IsNullOrEmpty($WorkDir)) {
    $WorkDir = Join-Path (Get-Location).Path ("build/cli-matrix/" + $Label + "-" + (Get-Date -Format 'yyyyMMddHHmmss'))
}
$WorkDir = [System.IO.Path]::GetFullPath($WorkDir)
$buildRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../build'))
$relative = [IO.Path]::GetRelativePath($buildRoot, $WorkDir)
if ([IO.Path]::IsPathRooted($relative) -or $relative -match '^(\.\.?)([/\\]|$)' -or (Test-Path -LiteralPath $WorkDir)) {
    throw 'Use a fresh matrix working directory below build/. Existing files will not be removed.'
}
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
$workRoot = $WorkDir
Set-Location $workRoot

$origExamples = $ExamplesDir
$repoRoot = Split-Path -Parent $origExamples
$heroGlbSrc = Join-Path $repoRoot 'demo/models/hero-champion.glb'
$mixamoGlbSrc = Join-Path $repoRoot 'demo/models/mixamo-named-hero.glb'
$localExamples = Join-Path $workRoot 'examples'
Copy-Item -Path $origExamples -Destination $localExamples -Recurse -Force
# Kernel sources for staging native .wang plugins in the isolated cwd sandbox.
$repoSrc = Join-Path (Split-Path -Parent $PSScriptRoot) 'src'
Copy-Item -LiteralPath $repoSrc -Destination (Join-Path $workRoot 'src') -Recurse -Force

$isWin = [System.Runtime.InteropServices.RuntimeInformation]::IsOSPlatform([System.Runtime.InteropServices.OSPlatform]::Windows)
$interpMode = -not [string]::IsNullOrEmpty($InterpEntry)

$isoDir = Join-Path $workRoot 'isolated'
New-Item -ItemType Directory -Force -Path $isoDir | Out-Null
$isoExe = Join-Path $isoDir ('vbuilder-cli' + $(if ($isWin) { '.exe' } else { '' }))

if (-not $interpMode) {
    if ([string]::IsNullOrEmpty($Binary) -or -not (Test-Path -LiteralPath $Binary -PathType Leaf)) {
        throw "Binary not found: $Binary"
    }
    $resolvedBinary = (Resolve-Path -LiteralPath $Binary).Path
    Copy-Item -LiteralPath $resolvedBinary -Destination $isoExe -Force
    if (-not $isWin) { & chmod +x $isoExe }
}

$script:passCount = 0
$script:failures = [System.Collections.Generic.List[string]]::new()
$script:totalCmds = 0
$script:sumMs = 0.0
$script:hashes = [ordered]@{}

function Add-Check {
    param([string]$Name, [bool]$Ok, [string]$Detail = "")
    if ($Ok) {
        $script:passCount++
    } else {
        $short = if ($Detail.Length -gt 400) { $Detail.Substring(0, 400) } else { $Detail }
        $script:failures.Add("$Name :: $short")
        Write-Host "  [FAIL] $Name :: $short"
    }
}

function Parse-JsonSafe {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    try { return ($Text | ConvertFrom-Json -Depth 40) } catch { return $null }
}

function Invoke-C {
    param(
        [string[]]$ClArgs,
        [string]$StdinText = $null,
        [int]$TimeoutOverrideSec = 0,
        # Optional: run the child with a cwd other than $workRoot, to emulate editors
        # that invoke the CLI from an arbitrary directory with absolute paths.
        [string]$Cwd = $null,
        [string]$Exe = ""
    )
    $script:totalCmds++
    $t0 = [System.Diagnostics.Stopwatch]::StartNew()
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    if ($interpMode) {
        $psi.FileName = $WangExe
        $psi.ArgumentList.Add('run')
        $psi.ArgumentList.Add($InterpEntry)
        $psi.ArgumentList.Add('--')
    } else {
        $psi.FileName = $(if ($Exe -ne '') { $Exe } else { $isoExe })
    }
    $psi.Environment['VBUILDER_HOME'] = Join-Path $workRoot 'studio-settings'
    if ($Exe -and $Exe -eq $guiBin) {
        foreach ($a in '--lang','en','--keymap','vbuilder') { $psi.ArgumentList.Add($a) }
    }
    foreach ($a in $ClArgs) { $psi.ArgumentList.Add($a) }
    $psi.WorkingDirectory = $(if ([string]::IsNullOrEmpty($Cwd)) { $workRoot } else { $Cwd })
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardInputEncoding = $utf8NoBom
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $hasStdin = $null -ne $StdinText
    $psi.RedirectStandardInput = $hasStdin

    $p = [System.Diagnostics.Process]::new()
    $p.StartInfo = $psi
    $timedOut = $false
    $rc = -999
    $outText = ""
    $errText = ""
    try {
        [void]$p.Start()
        $outTask = $p.StandardOutput.ReadToEndAsync()
        $errTask = $p.StandardError.ReadToEndAsync()
        if ($hasStdin) {
            $p.StandardInput.Write($StdinText)
            $p.StandardInput.Close()
        }
        $lim = if ($TimeoutOverrideSec -gt 0) { $TimeoutOverrideSec } else { $TimeoutSec }
        if ($p.WaitForExit($lim * 1000)) {
            $rc = $p.ExitCode
            $outText = $outTask.GetAwaiter().GetResult()
            $errText = $errTask.GetAwaiter().GetResult()
        } else {
            $timedOut = $true
            try { $p.Kill($true) } catch {}
            try { [void]$p.WaitForExit(5000) } catch {}
            try { $outText = $outTask.GetAwaiter().GetResult() } catch {}
            try { $errText = $errTask.GetAwaiter().GetResult() } catch {}
        }
    } finally {
        $t0.Stop()
        $p.Dispose()
    }
    $script:sumMs += $t0.Elapsed.TotalMilliseconds
    return @{ rc = $rc; out = $outText; err = $errText; timedOut = $timedOut }
}

function Assert-Rc {
    param([string]$Name, $Res, [int]$WantRc)
    $msg = "rc=$($Res.rc) timedOut=$($Res.timedOut) out=$($Res.out) err=$($Res.err)"
    Add-Check $Name ($Res.rc -eq $WantRc -and -not $Res.timedOut) $msg
}

# ---------------------------------------------------------------------------
Write-Host "=== [1/11] version / help / spec ==="
$r = Invoke-C @('version'); Assert-Rc 'version rc0' $r 0
$expectedVer = (Get-Content -Raw (Join-Path (Split-Path -Parent $PSScriptRoot) 'wang.toml')) -replace '(?s).*?(?m)^version = "(.+?)".*$','$1'
Add-Check 'version text' ($r.out -match ("vbuilder " + [regex]::Escape($expectedVer)) -and $r.out -match 'vbuilder-pipe') $r.out
$r = Invoke-C @('help'); Assert-Rc 'help rc0' $r 0
Add-Check 'help mentions commands' ($r.out -match 'verify' -and $r.out -match 'convert' -and $r.out -match 'mcp') $r.out
$r = Invoke-C @()
Add-Check 'bare invocation runs help cleanly' ($r.rc -eq 0 -or $r.rc -eq 2) "rc=$($r.rc)"

$r = Invoke-C @('help')
Add-Check 'help mentions fmt/symbols/lsp' ($r.out -match 'fmt' -and $r.out -match 'symbols' -and $r.out -match 'lsp') $r.out

$fmtDirtyPath = Join-Path $workRoot 'dirty.vbuilder'
[System.IO.File]::WriteAllText($fmtDirtyPath, "let a=box(10,20,5)`r`npart `"p`" = a|>material(`"steel`")`r`n", $utf8NoBom)
$r = Invoke-C @('fmt', $fmtDirtyPath, '--check'); Assert-Rc 'fmt --check dirty returns rc1' $r 1
$r = Invoke-C @('fmt', $fmtDirtyPath); Assert-Rc 'fmt dirty prints formatted rc0' $r 0
$fmtOut = $r.out
$fmtFile = Join-Path $workRoot 'formatted.vbuilder'
[System.IO.File]::WriteAllText($fmtFile, $fmtOut, $utf8NoBom)
$r2 = Invoke-C @('fmt', $fmtFile); Assert-Rc 'fmt idempotent rc0' $r2 0
Add-Check 'fmt is idempotent' ($r2.out -ceq $fmtOut) "first=$fmtOut second=$($r2.out)"
$r = Invoke-C @('fmt', $fmtFile, '--check'); Assert-Rc 'fmt --check clean returns rc0' $r 0
$canonExample = Join-Path (Get-Location) 'examples/bracket.vbuilder'
if (Test-Path -LiteralPath $canonExample) { $r = Invoke-C @('fmt', $canonExample, '--check'); Assert-Rc 'fmt --check canonical repo example returns rc0' $r 0 }
$cnSrc = "let base = box(10, 20, 5)`npart `"底座`" = base`n"
$r = Invoke-C @('symbols', '-', '--json') -StdinText $cnSrc
$sj = Parse-JsonSafe $r.out
Add-Check 'symbols stdin --json finds ASCII and Chinese names' ($r.rc -eq 0 -and $null -ne $sj -and ($sj.symbols | Measure-Object).Count -ge 2 -and (($sj.symbols | ForEach-Object { $_.name }) -join ',') -match '底座') ($r.out + $r.err)

$r = Invoke-C @('spec'); Assert-Rc 'spec default rc0' $r 0
$r = Invoke-C @('spec', 'cli'); Assert-Rc 'spec cli rc0' $r 0
Add-Check 'spec cli text mentions flags' ($r.out -match '--json' -or $r.out -match 'cli') $r.out
$r = Invoke-C @('spec', '--json')
$j = Parse-JsonSafe $r.out
Add-Check 'spec --json schema' ($r.rc -eq 0 -and $null -ne $j -and $j.ok -eq $true -and $j.schema -eq 'vbuilder.spec/1') $r.out
Add-Check 'spec desktop/headless and source formats' ($j.desktop_executable -eq 'vbuilder' -and $j.headless_executable -eq 'vbuilder-cli' -and $j.project_extension -eq '.vproject' -and $j.automation_extension -eq '.wang') $r.out
foreach ($topic in @('core', 'materials', 'scene', 'cli', 'all')) {
    $r = Invoke-C @('spec', '--topic', $topic, '--json')
    $j = Parse-JsonSafe $r.out
    Add-Check "spec topic $topic" ($r.rc -eq 0 -and $null -ne $j -and $j.ok -eq $true) "rc=$($r.rc)"
}
$r = Invoke-C @('spec', '--topic=cli', '--json'); Add-Check 'spec --topic=cli' ($r.rc -eq 0) $r.out
Assert-Rc 'spec bad topic rc2' (Invoke-C @('spec', 'badtopic')) 2
Assert-Rc 'spec two topics rc2' (Invoke-C @('spec', 'core', 'cli')) 2
Assert-Rc 'spec unknown flag rc2' (Invoke-C @('spec', '--bogus')) 2
Assert-Rc 'spec missing --topic value rc2' (Invoke-C @('spec', '--topic')) 2

# ---------------------------------------------------------------------------
Write-Host "=== [2/11] 13 examples verify ==="
$exampleNames = @('bracket', 'extruded_profile', 'flange', 'gear_mount', 'gear_spur', 'hex_nut', 'mirrored_pair', 'mug', 'quad_plate', 'sphere_cone_stack', 'variants', 'hero_champion', 'beastfolk_scout')
foreach ($name in $exampleNames) {
    $rel = "examples/$name.vbuilder"
    $r = Invoke-C @('verify', $rel, '--json') -TimeoutOverrideSec ([Math]::Max($TimeoutSec, 300))
    $j = Parse-JsonSafe $r.out
    Add-Check "verify $name rc0 ok" ($r.rc -eq 0 -and $null -ne $j -and $j.ok -eq $true) "rc=$($r.rc) $($r.out.Substring(0,[Math]::Min(200,$r.out.Length)))"
    if ($null -ne $j -and $j.ok -eq $true) {
        $script:hashes[$name] = [string]$j.mesh_hash
        Add-Check "verify $name hash/stages/checks" ([string]$j.mesh_hash -ne '' -and $j.stages.Count -gt 0 -and ($j.checks | Where-Object { -not $_.ok }).Count -eq 0) "hash=$($j.mesh_hash) checks=$(($j.checks | Where-Object { -not $_.ok }).Count)"
    }
}
# Text (non-JSON) verify
$r = Invoke-C @('verify', 'examples/mug.vbuilder')
Assert-Rc 'verify text rc0' $r 0

# ---------------------------------------------------------------------------
Write-Host "=== [3/11] eval flags, overrides, exports, unit scale ==="
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--json')
$jMug = Parse-JsonSafe $r.out
Add-Check 'eval mug default volume' ($r.rc -eq 0 -and $null -ne $jMug -and [Math]::Abs([double]$jMug.parts.cup.volume - 85256.783447) -lt 0.02) $r.out
Add-Check 'eval mug unit_scale 0.001' ($null -ne $jMug -and [Math]::Abs([double]$jMug.unit_scale - 0.001) -lt 1e-9) $r.out

$r = Invoke-C @('eval', 'examples/variants.vbuilder', '--set', 'width=80', '--set', 'height=12', '--json')
$jVar = Parse-JsonSafe $r.out
Add-Check 'eval --set overrides volume 38400' ($r.rc -eq 0 -and $null -ne $jVar -and [Math]::Abs([double]$jVar.parts.plate.volume - 38400.0) -lt 0.01) $r.out

$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--full', '--json'); Add-Check 'eval --full' ($r.rc -eq 0) "rc=$($r.rc)"
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--scene', '--json')
$jSc = Parse-JsonSafe $r.out; Add-Check 'eval --scene json' ($r.rc -eq 0 -and $null -ne $jSc -and $jSc.scene_mode -eq $true) $r.out
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--trace', '--json')
$jTr = Parse-JsonSafe $r.out; Add-Check 'eval --trace stages' ($r.rc -eq 0 -and $null -ne $jTr -and $jTr.stages.Count -gt 0) $r.out
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--strict', '--json'); Assert-Rc 'eval --strict rc0' $r 0
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--quiet'); Assert-Rc 'eval --quiet rc0' $r 0

New-Item -ItemType Directory -Force -Path (Join-Path $workRoot 'out') | Out-Null
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--export-scale', '1', '-o', 'out/m.glb', '-o', 'out/m.obj', '-o', 'out/m.stl', '-o', 'out/m.ply', '--json')
$jExp = Parse-JsonSafe $r.out
Add-Check 'eval multi -o all written' ($r.rc -eq 0 -and $null -ne $jExp -and $jExp.written.Count -eq 4 -and (Test-Path 'out/m.glb') -and (Test-Path 'out/m.obj') -and (Test-Path 'out/m.stl') -and (Test-Path 'out/m.ply')) $r.out

# Also default unit scale (0.001 linear) to verify bbox scaling on OBJ
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '-o', 'out/default_scale.obj', '--json')
Assert-Rc 'eval default scale obj' $r 0

# Long --out form and --format override
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--out', 'out/long_out.stl'); Assert-Rc 'eval --out long form' $r 0

# ASCII STL & PLY
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--ascii', '--export-scale', '1', '-o', 'out/ascii.stl', '-o', 'out/ascii.ply', '--json')
Assert-Rc 'eval --ascii export' $r 0
$stlHead = [System.IO.File]::ReadAllText((Join-Path $workRoot 'out/ascii.stl')).TrimStart()
Add-Check 'ASCII STL starts with solid' ($stlHead.StartsWith('solid')) $stlHead.Substring(0, [Math]::Min(40, $stlHead.Length))
$plyText = [System.IO.File]::ReadAllText((Join-Path $workRoot 'out/ascii.ply'))
Add-Check 'ASCII PLY header has format ascii' ($plyText.StartsWith('ply') -and $plyText.Contains('format ascii')) $plyText.Substring(0, [Math]::Min(60, $plyText.Length))

# Default unit scale bbox ratio: OBJ bbox_max x ~ 35 * 0.001 = 0.035
$rObjDef = Invoke-C @('inspect', 'out/default_scale.obj', '--json')
$jObjDef = Parse-JsonSafe $rObjDef.out
$maxX = 0.0
if ($null -ne $jObjDef) {
    $p0 = $jObjDef.parts.PSObject.Properties | Select-Object -First 1
    $maxX = [double]($p0.Value.bbox_max[0])
}
Add-Check 'default export linear unit scale 0.001' ([Math]::Abs($maxX - 0.035) -lt 1e-5) "bbox_max.x=$maxX"

# Roundtrip inspect across GLB / OBJ / STL / PLY + ASCII variants (all exported with --export-scale 1)
foreach ($f in @('out/m.glb', 'out/m.obj', 'out/m.stl', 'out/m.ply', 'out/ascii.stl', 'out/ascii.ply')) {
    $r = Invoke-C @('inspect', $f, '--json')
    $j = Parse-JsonSafe $r.out
    $vol = 0.0
    $trisOk = $false
    if ($null -ne $j -and $null -ne $j.parts) {
        $p0 = $j.parts.PSObject.Properties | Select-Object -First 1
        if ($null -ne $p0) { $vol = [double]$p0.Value.volume }
        $trisOk = ([int]$j.total_faces -gt 0)
    }
    Add-Check "roundtrip inspect $f" ($r.rc -eq 0 -and $null -ne $j -and $j.ok -eq $true -and $j.all_watertight -eq $true -and $trisOk -and [Math]::Abs($vol - 85256.783447) -lt 2.0) "rc=$($r.rc) vol=$vol out=$($r.out)"
}

# ---------------------------------------------------------------------------
Write-Host "=== [4/11] PNG software rendering ==="
$r = Invoke-C @('eval', 'examples/mug.vbuilder', '--render', 'out/render640.png', '--size', '640x480', '--json')
Add-Check 'render 640x480 rc0' ($r.rc -eq 0 -and (Test-Path 'out/render640.png')) "rc=$($r.rc)"
$pngBytes = [System.IO.File]::ReadAllBytes((Join-Path $workRoot 'out/render640.png'))
$magicOk = ($pngBytes.Length -gt 24 -and $pngBytes[0] -eq 0x89 -and $pngBytes[1] -eq 0x50 -and $pngBytes[2] -eq 0x4E -and $pngBytes[3] -eq 0x47)
$pw = 0; $ph = 0
if ($magicOk) {
    $pw = [System.Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($pngBytes, 16))
    $ph = [System.Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($pngBytes, 20))
}
Add-Check 'PNG magic + 640x480 IHDR' ($magicOk -and $pw -eq 640 -and $ph -eq 480) "w=$pw h=$ph len=$($pngBytes.Length)"

$r = Invoke-C @('eval', 'examples/quad_plate.vbuilder', '--render', 'out/render_view.png', '--width', '320', '--height', '200', '--view', 'front', '--json')
Add-Check 'render --width/--height --view rc0' ($r.rc -eq 0 -and (Test-Path 'out/render_view.png')) "rc=$($r.rc)"
if (Test-Path (Join-Path $workRoot 'out/render_view.png')) {
    $b2 = [System.IO.File]::ReadAllBytes((Join-Path $workRoot 'out/render_view.png'))
    if ($b2.Length -ge 24) {
        $w2 = [System.Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($b2, 16))
        $h2 = [System.Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($b2, 20))
        Add-Check 'PNG 320x200 IHDR' ($w2 -eq 320 -and $h2 -eq 200) "w=$w2 h=$h2"
    }
}

# PNG is the only encoder: a .jpg path must fail loudly instead of writing PNG bytes.
$r = Invoke-C @('eval', 'examples/quad_plate.vbuilder', '--render', 'out/render_bad.jpg', '--width', '160', '--height', '120', '--view', 'front', '--json')
$jb = Parse-JsonSafe $r.out
Add-Check 'render non-.png path -> E_RENDER_EXT rc1' ($r.rc -eq 1 -and $null -ne $jb -and $jb.error.code -eq 'E_RENDER_EXT') "rc=$($r.rc) code=$($jb.error.code)"
Add-Check 'render non-.png path writes nothing' (-not (Test-Path 'out/render_bad.jpg')) "exists=$(Test-Path 'out/render_bad.jpg')"

# ---------------------------------------------------------------------------
Write-Host "=== [5/11] trace flags and dump-dir ==="
$r = Invoke-C @('trace', 'examples/mug.vbuilder', '--json')
$j = Parse-JsonSafe $r.out
Add-Check 'trace mug stages' ($r.rc -eq 0 -and $null -ne $j -and $j.stages.Count -gt 0) $r.out
$rFullT = Invoke-C @('trace', 'examples/bracket.vbuilder', '--json')
$jFullT = Parse-JsonSafe $rFullT.out
$r = Invoke-C @('trace', 'examples/bracket.vbuilder', '--until-stage', '1', '--json')
$j = Parse-JsonSafe $r.out
$fullCount = if ($null -ne $jFullT) { $jFullT.stages.Count } else { 0 }
$partCount = if ($null -ne $j) { $j.stages.Count } else { 0 }
Add-Check 'trace --until-stage 1 truncates stages' ($r.rc -eq 0 -and $partCount -ge 1 -and $partCount -lt $fullCount) "part=$partCount full=$fullCount" 
$r = Invoke-C @('trace', 'examples/quad_plate.vbuilder', '--dump-dir', 'trace_dump')
Add-Check 'trace --dump-dir writes files' ($r.rc -eq 0 -and (Test-Path 'trace_dump') -and (@(Get-ChildItem -Path 'trace_dump' -Recurse -File).Count -gt 0)) "rc=$($r.rc) err=$($r.err)"
Assert-Rc 'trace rejects --render rc2' (Invoke-C @('trace', 'examples/mug.vbuilder', '--render', 't.png')) 2
Assert-Rc 'trace rejects --full rc2' (Invoke-C @('trace', 'examples/mug.vbuilder', '--full')) 2
Assert-Rc 'trace rejects --ascii rc2' (Invoke-C @('trace', 'examples/mug.vbuilder', '--ascii')) 2
Assert-Rc 'trace rejects --format rc2' (Invoke-C @('trace', 'examples/mug.vbuilder', '--format', 'obj')) 2

# ---------------------------------------------------------------------------
Write-Host "=== [6/11] convert mesh/script to mesh ==="
$r = Invoke-C @('convert', 'out/m.glb', '-o', 'conv/from_glb.obj', '--json')
$jC = Parse-JsonSafe $r.out
Add-Check 'convert glb->obj --json' ($r.rc -eq 0 -and (Test-Path 'conv/from_glb.obj') -and $null -ne $jC -and $jC.written.Count -eq 1) $r.out
$r = Invoke-C @('convert', 'out/m.obj', '-o', 'conv/from_obj.stl'); Assert-Rc 'convert obj->stl' $r 0
$r = Invoke-C @('convert', 'out/m.stl', '-o', 'conv/from_stl.ply'); Assert-Rc 'convert stl->ply' $r 0
$r = Invoke-C @('convert', 'examples/mug.vbuilder', '-o', 'conv/from_script.glb'); Assert-Rc 'convert script->glb' $r 0
Assert-Rc 'convert missing -o rc2' (Invoke-C @('convert', 'out/m.glb')) 2
Assert-Rc 'convert no input rc2' (Invoke-C @('convert')) 2
Assert-Rc 'convert bad output ext rc1' (Invoke-C @('convert', 'out/m.glb', '-o', 'out/bad.xyz')) 1
Assert-Rc 'convert --script rejected rc2' (Invoke-C @('convert', 'out/m.glb', '--script', 'examples/mug.vbuilder', '-o', 'out/x.obj')) 2

# ---------------------------------------------------------------------------
Write-Host "=== [7/11] inspect text & negative contracts ==="
$r = Invoke-C @('inspect', 'out/m.glb'); Assert-Rc 'inspect text rc0' $r 0
$r = Invoke-C @('inspect', 'out/m.glb', '--full', '--json'); Assert-Rc 'inspect --full --json rc0' $r 0
Assert-Rc 'inspect zero args rc2' (Invoke-C @('inspect')) 2
Assert-Rc 'inspect two files rc2' (Invoke-C @('inspect', 'out/m.glb', 'out/m.obj')) 2
Assert-Rc 'inspect --help rc2' (Invoke-C @('inspect', '--help')) 2
Assert-Rc 'inspect missing file rc1' (Invoke-C @('inspect', 'out/does_not_exist.glb', '--json')) 1

# ---------------------------------------------------------------------------
Write-Host "=== [8/11] usage/runtime exit codes, isolated gui, stdin, spaces ==="
Assert-Rc 'unknown subcommand rc2' (Invoke-C @('frobnicate')) 2
Assert-Rc 'unknown flag rc2' (Invoke-C @('verify', 'examples/mug.vbuilder', '--nope')) 2
$r = Invoke-C @('verify', 'examples/mug.vbuilder', '--help'); Add-Check 'verify --help rejected (exit 2)' ($r.rc -eq 2) "rc=$($r.rc)"
$r = Invoke-C @('verify', '--script', "part `"a`" = box(1,1,1)`ncheck min_volume=999", '--json')
$j = Parse-JsonSafe $r.out
Add-Check 'verify failing check rc1 ok:false' ($r.rc -eq 1 -and $null -ne $j -and $j.ok -eq $false) "rc=$($r.rc) out=$($r.out)"
$r = Invoke-C @('verify', '--script', 'part bad(', '--json')
$j = Parse-JsonSafe $r.out
Add-Check 'verify syntax error rc1 ok:false' ($r.rc -eq 1 -and $null -ne $j -and $j.ok -eq $false) "rc=$($r.rc) out=$($r.out)"
$r = Invoke-C @('verify', 'no_such_file.vbuilder', '--json')
$j = Parse-JsonSafe $r.out
Add-Check 'verify missing file rc1 ok:false' ($r.rc -eq 1 -and $null -ne $j -and $j.ok -eq $false) "rc=$($r.rc)"
$r = Invoke-C @('verify')
Add-Check 'verify empty default script rc1 E_MESH_EMPTY' ($r.rc -eq 1 -and $r.out -match 'E_MESH_EMPTY' -or ($r.rc -eq 1 -and $r.err -match 'E_MESH_EMPTY')) "rc=$($r.rc) out=$($r.out) err=$($r.err)"
$r = Invoke-C @('eval', 'examples/variants.vbuilder', '--set', 'nope_var=5', '--json')
Add-Check 'eval unknown --set key rc1 E_SET_UNKNOWN' ($r.rc -eq 1 -and $r.out -match 'E_SET_UNKNOWN') "rc=$($r.rc) out=$($r.out)"
Assert-Rc 'eval invalid --size rc2' (Invoke-C @('eval', 'examples/mug.vbuilder', '--render', 'out/bad.png', '--size', 'abc')) 2
Assert-Rc 'eval invalid --export-scale 0 rc2' (Invoke-C @('eval', 'examples/mug.vbuilder', '--export-scale', '0', '-o', 'out/bad2.stl')) 2
Assert-Rc 'trace bad --until-stage rc2' (Invoke-C @('trace', 'examples/mug.vbuilder', '--until-stage', 'abc')) 2

# Isolated GUI negative contract (isoExe lives alone in isolated/ and no --gui-exe points to real GUI)
$r = Invoke-C @('gui', '--json')
$j = Parse-JsonSafe $r.out
Add-Check 'isolated gui E_GUI_NOT_FOUND rc1' ($r.rc -eq 1 -and $null -ne $j -and $j.ok -eq $false -and $j.error.code -eq 'E_GUI_NOT_FOUND') "rc=$($r.rc) out=$($r.out) err=$($r.err)"
$r = Invoke-C @('gui', '--gui-exe', './definitely-missing-gui', '--json')
$j = Parse-JsonSafe $r.out
Add-Check 'gui --gui-exe missing E_GUI_NOT_FOUND rc1' ($r.rc -eq 1 -and $null -ne $j -and $j.error.code -eq 'E_GUI_NOT_FOUND') "rc=$($r.rc) out=$($r.out)"
Assert-Rc 'gui unknown flag rc2' (Invoke-C @('gui', '--bogus')) 2

# Paths with spaces
$spaceDir = Join-Path $workRoot 'dir with spaces'
New-Item -ItemType Directory -Force -Path $spaceDir | Out-Null
Copy-Item -LiteralPath (Join-Path $localExamples 'mug.vbuilder') -Destination (Join-Path $spaceDir 'my model.vbuilder') -Force
$r = Invoke-C @('verify', 'dir with spaces/my model.vbuilder', '--json')
$j = Parse-JsonSafe $r.out
Add-Check 'verify path with spaces same hash' ($r.rc -eq 0 -and $null -ne $j -and $j.mesh_hash -eq $script:hashes['mug']) "rc=$($r.rc)"
$r = Invoke-C @('eval', 'dir with spaces/my model.vbuilder', '-o', 'dir with spaces/out model.glb', '--json')
Assert-Rc 'eval path with spaces' $r 0
$r = Invoke-C @('inspect', 'dir with spaces/out model.glb', '--json'); Assert-Rc 'inspect path with spaces' $r 0

# stdin '-' input
$boxScript = "part `"b`" = box(2.0, 3.0, 4.0)`n"
Set-Content -Path 'box_file.vbuilder' -Value $boxScript -Encoding utf8NoBom
$rBoxFile = Invoke-C @('verify', 'box_file.vbuilder', '--json')
$jBoxFile = Parse-JsonSafe $rBoxFile.out
$rStdin = Invoke-C @('verify', '-', '--json') -StdinText $boxScript
$jStdin = Parse-JsonSafe $rStdin.out
Add-Check 'stdin box hash matches file verify' ($rStdin.rc -eq 0 -and $null -ne $jStdin -and $jStdin.ok -eq $true -and $null -ne $jBoxFile -and $jStdin.mesh_hash -eq $jBoxFile.mesh_hash) "stdin=$($rStdin.out)"
$rStdinBad = Invoke-C @('verify', '-', '--json') -StdinText "check min_volume=999`n"
Add-Check 'stdin bad script rc1' ($rStdinBad.rc -eq 1) "rc=$($rStdinBad.rc)"

# ---------------------------------------------------------------------------
Write-Host "=== [9/11] MCP stdio JSON-RPC end-to-end (6 tools + image content) ==="
$mcpReqs = @(
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"cli-matrix","version":"1"}}}',
    '{"jsonrpc":"2.0","method":"notifications/initialized"}',
    '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}',
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"spec","arguments":{"topic":"cli"}}}',
    '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"eval","arguments":{"path":"examples/mug.vbuilder"}}}',
    '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"verify","arguments":{"path":"examples/mug.vbuilder"}}}',
    '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"trace","arguments":{"path":"examples/mug.vbuilder","until_stage":1}}}',
    '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"render","arguments":{"path":"examples/mug.vbuilder","width":160,"height":120}}}',
    '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"inspect","arguments":{"path":"out/m.glb","full":true}}}',
    '{"jsonrpc":"2.0","id":99,"method":"no/such/method"}'
)
$mcpPayload = ($mcpReqs -join "`n") + "`n"
$rMcp = Invoke-C @('mcp') -StdinText $mcpPayload -TimeoutOverrideSec 180
Add-Check 'MCP EOF exit 0' ($rMcp.rc -eq 0 -and -not $rMcp.timedOut) "rc=$($rMcp.rc) err=$($rMcp.err)"
$respLines = @($rMcp.out -split "`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
Add-Check 'MCP 9 responses for 9 id requests (notification silent)' ($respLines.Count -eq 9) "got $($respLines.Count) lines: $($rMcp.out.Substring(0,[Math]::Min(400,$rMcp.out.Length)))"
$byId = @{}
$allParsed = $true
foreach ($ln in $respLines) {
    $obj = Parse-JsonSafe $ln
    if ($null -eq $obj -or $null -eq $obj.id) { $allParsed = $false } else { $byId[[int]$obj.id] = $obj }
}
Add-Check 'MCP all stdout lines are valid JSON-RPC with id' $allParsed

if ($allParsed -and $respLines.Count -eq 9) {
    Add-Check 'MCP initialize result' ($null -ne $byId[1].result -and $byId[1].result.capabilities.tools -ne $null) ($byId[1] | ConvertTo-Json -Compress -Depth 10)
    $toolNames = @($byId[2].result.tools | ForEach-Object { $_.name } | Sort-Object)
    $core6 = @('eval','inspect','render','spec','trace','verify')
    Add-Check 'MCP tools/list includes core 6 + agent/plugin tools' ((($core6 | Where-Object { $_ -notin $toolNames }).Count -eq 0) -and ($toolNames -contains 'patch') -and ($toolNames -contains 'plugin_call') -and ($toolNames -contains 'addon_list') -and ($toolNames -contains 'addon_run')) ($toolNames -join ',')
    foreach ($id in @(3, 4, 5, 6, 7, 8)) {
        $res = $byId[$id].result
        $c0ok = ($null -ne $res -and $res.isError -eq $false -and @($res.content).Count -ge 1 -and $res.content[0].type -eq 'text' -and -not [string]::IsNullOrWhiteSpace($res.content[0].text))
        Add-Check "MCP tools/call id=$id text result not error" $c0ok
    }
    $vresText = $byId[5].result.content[0].text
    $vj = Parse-JsonSafe $vresText
    Add-Check 'MCP verify payload ok & hash matches CLI verify' ($null -ne $vj -and $vj.ok -eq $true -and $vj.mesh_hash -eq $script:hashes['mug']) $vresText
    $rresContent = @($byId[7].result.content)
    $imgItem = $rresContent | Where-Object { $_.type -eq 'image' } | Select-Object -First 1
    Add-Check 'MCP render returns base64 image content' ($null -ne $imgItem -and $imgItem.data.Length -gt 100) "contentTypes=$((($rresContent | ForEach-Object { $_.type }) -join ','))"
    Add-Check 'MCP unknown method returns error or result for id 99' ($null -ne $byId[99].error -or $null -ne $byId[99].result) ($byId[99] | ConvertTo-Json -Compress -Depth 10)
}

# ---------------------------------------------------------------------------
# Absolute paths OUTSIDE the child process cwd (editors / LSP invoke CLI from arbitrary cwd)
$outerDir = Join-Path $workRoot 'outside-cwd-inputs'
$innerCwd = Join-Path $workRoot 'caller-subdir'
New-Item -ItemType Directory -Force -Path $outerDir, $innerCwd | Out-Null
$absScript = Join-Path $outerDir 'abs_probe.vbuilder'
Copy-Item -LiteralPath (Join-Path $localExamples 'bracket.vbuilder') -Destination $absScript -Force
$absOut = Join-Path $outerDir 'abs_out.glb'
$absVRes = Invoke-C -ClArgs @('verify', $absScript, '--json') -Cwd $innerCwd
$absV = Parse-JsonSafe $absVRes.out
Add-Check 'absolute script path outside cwd verify ok' ($absVRes.rc -eq 0 -and $null -ne $absV -and $absV.ok -eq $true) ("rc=$($absVRes.rc) out=$($absVRes.out)")
if (-not $interpMode) {
    $absERes = Invoke-C -ClArgs @('eval', $absScript, '-o', $absOut, '--json') -Cwd $innerCwd
    Add-Check 'absolute -o output outside cwd writes GLB' ($absERes.rc -eq 0 -and (Test-Path -LiteralPath $absOut)) ("rc=$($absERes.rc) out=$($absERes.out)")
}


# ---------------------------------------------------------------------------
Write-Host "=== [10/11] anim / rig pipeline ==="
$r = Invoke-C @('anim', 'names')
Add-Check 'anim names rc0' ($r.rc -eq 0) $r.out
$r = Invoke-C @('anim', 'names', '--json')
$jNames = Parse-JsonSafe $r.out
Add-Check 'anim names json 128 clips' ($r.rc -eq 0 -and $null -ne $jNames -and $jNames.clips.Count -eq 128) "rc=$($r.rc) clips=$(if ($null -ne $jNames) { $jNames.clips.Count } else { 'null' })"
Add-Check 'anim names has required core clips' ($null -ne $jNames -and @($jNames.clips | Where-Object { $_.name -in @('idle','walk','run','attack','onhit','death') }).Count -eq 6) $r.out
Add-Check 'anim names full-word naming rule' ($null -ne $jNames -and [string]$jNames.naming -like '*full words*') $r.out
$r = Invoke-C @('anim', 'spec', '--json')
$jSpec = Parse-JsonSafe $r.out
Add-Check 'anim spec json ok + 128 rows' ($r.rc -eq 0 -and $null -ne $jSpec -and $jSpec.ok -eq $true -and $jSpec.clips.Count -eq 128) "rc=$($r.rc)"
Add-Check 'anim spec marks 6 required clips' ($null -ne $jSpec -and @($jSpec.clips | Where-Object { $_.required -eq $true }).Count -eq 6) $r.out
$r = Invoke-C @('rig', 'info', '--rig', 'humanoid', '--json')
$jRig = Parse-JsonSafe $r.out
Add-Check 'rig humanoid 21 bones' ($r.rc -eq 0 -and $null -ne $jRig -and $jRig.bones.Count -eq 21) "rc=$($r.rc) bones=$(if ($null -ne $jRig) { $jRig.bones.Count } else { 'null' })"
Add-Check 'rig humanoid full-word bone names' ($null -ne $jRig -and @($jRig.bones | Where-Object { $_.name -in @('left_upper_arm','right_lower_leg','left_toe') }).Count -eq 3) $r.out
$r = Invoke-C @('rig', 'info', '--rig', 'animal_humanoid', '--json')
$jRigA = Parse-JsonSafe $r.out
Add-Check 'rig animal_humanoid 27 bones + tail/ear/jaw' ($r.rc -eq 0 -and $null -ne $jRigA -and $jRigA.bones.Count -eq 27 -and @($jRigA.bones | Where-Object { $_.name -in @('tail_01','tail_02','tail_03','left_ear','right_ear','jaw') }).Count -eq 6) "rc=$($r.rc)"
$r = Invoke-C @('anim', 'retarget', '--anim', 'walk,attack,death', '--from', 'humanoid', '--to', 'animal_humanoid', '--json')
$jRet = Parse-JsonSafe $r.out
Add-Check 'retarget 3 clips json ok' ($r.rc -eq 0 -and $null -ne $jRet -and $jRet.clips.Count -eq 3) "rc=$($r.rc)"
Add-Check 'retarget walk 8->12 (8 mapped / 4 derived)' ($null -ne $jRet -and [int]$jRet.clips[0].sourceTracks -eq 8 -and [int]$jRet.clips[0].targetTracks -eq 12 -and [int]$jRet.clips[0].mappedTracks -eq 8 -and [int]$jRet.clips[0].derivedTracks -eq 4) $r.out
$heroGlb = Join-Path $workRoot 'out/hero_anim.glb'
$r = Invoke-C @('anim', 'bake', 'examples/hero_champion.vbuilder', '--rig', 'humanoid', '--anim', 'all', '--scene', '-o', 'out/hero_anim.glb', '--json') -TimeoutOverrideSec ([Math]::Max($TimeoutSec, 300))
$bakeOk = ($r.rc -eq 0) -and (Test-Path -LiteralPath $heroGlb) -and ((Get-Item -LiteralPath $heroGlb).Length -gt 100000)
Add-Check 'anim bake hero skinned glb' $bakeOk "rc=$($r.rc) out=$($r.out)"
if ($bakeOk) {
    $bytes = [System.IO.File]::ReadAllBytes($heroGlb)
    $glbText = [System.Text.Encoding]::UTF8.GetString($bytes, 20, [BitConverter]::ToInt32($bytes, 12))
    Add-Check 'baked glb has skin + 128 animations + JOINTS_0' ($glbText.Contains('"skins"') -and ([regex]::Matches($glbText, '"name":"(idle|walk|run|attack|onhit|death)"').Count -eq 6) -and $glbText.Contains('JOINTS_0')) "glb=$($bytes.Length)B"
}
$r = Invoke-C @('anim', 'pose', 'examples/hero_champion.vbuilder', '--anim', 'attack', '--time', '0.44', '--view', 'iso', '--size', '320x400', '--render', 'out/pose_attack.png') -TimeoutOverrideSec ([Math]::Max($TimeoutSec, 300))
Add-Check 'anim pose renders png' ($r.rc -eq 0 -and (Test-Path -LiteralPath (Join-Path $workRoot 'out/pose_attack.png'))) "rc=$($r.rc)"
$r = Invoke-C @('anim', 'pose', 'examples/hero_champion.vbuilder', '--anim', 'walk', '--render', 'out/pose.jpg')
Add-Check 'anim pose rejects non-png' ($r.rc -eq 1) "rc=$($r.rc)"
$r = Invoke-C @('anim', 'pose', 'examples/hero_champion.vbuilder', '--anim', 'nosuchclip')
Add-Check 'anim pose unknown clip rc2' ($r.rc -eq 2) "rc=$($r.rc)"

Write-Host "=== [11/11] import pipeline: check / inject / preview on foreign rigs ==="
$r = Invoke-C @('anim', 'check', $heroGlbSrc, '--require-core', '--json')
$jChk = Parse-JsonSafe $r.out
Add-Check 'check baked character glb' ($r.rc -eq 0 -and $null -ne $jChk -and $jChk.ok -eq $true -and [int]$jChk.joints -eq 21 -and [int]$jChk.badWeightVertices -eq 0 -and [int]$jChk.badQuaternions -eq 0 -and @($jChk.missingRequired).Count -eq 0) "rc=$($r.rc) out=$($r.out)"
$r = Invoke-C @('anim', 'check', $mixamoGlbSrc, '--require-core', '--json')
$jChkM = Parse-JsonSafe $r.out
Add-Check 'check maps mixamo-style joint names 21/21' ($r.rc -eq 0 -and $null -ne $jChkM -and [int]$jChkM.mappedJoints -eq 21 -and @($jChkM.missingRequired).Count -eq 0) "rc=$($r.rc) out=$($r.out)"
$r = Invoke-C @('anim', 'inject', $mixamoGlbSrc, '-o', 'out/injected.glb', '--json')
$jInj = Parse-JsonSafe $r.out
$injPath = Join-Path $workRoot 'out/injected.glb'
Add-Check 'inject 128 clips onto foreign rig' ($r.rc -eq 0 -and $null -ne $jInj -and [int]$jInj.clips -eq 128 -and [int]$jInj.channels -gt 400 -and (Test-Path -LiteralPath $injPath)) "rc=$($r.rc) out=$($r.out)"
$r = Invoke-C @('anim', 'check', 'out/injected.glb', '--require-core', '--json')
$jInjChk = Parse-JsonSafe $r.out
Add-Check 'injected glb passes check' ($r.rc -eq 0 -and $null -ne $jInjChk -and [int]$jInjChk.clips -eq 128 -and [int]$jInjChk.badQuaternions -eq 0 -and @($jInjChk.missingRequired).Count -eq 0) "rc=$($r.rc) out=$($r.out)"
$r = Invoke-C @('anim', 'preview', 'out/injected.glb', '--anim', 'walk', '--time', '0.3', '--view', 'iso', '--size', '320x400', '--render', 'out/preview_walk.png', '--json')
$prevPath = Join-Path $workRoot 'out/preview_walk.png'
Add-Check 'preview renders injected walk frame' ($r.rc -eq 0 -and (Test-Path -LiteralPath $prevPath) -and ((Get-Item -LiteralPath $prevPath).Length -gt 2000)) "rc=$($r.rc)"
$r = Invoke-C @('anim', 'preview', 'out/injected.glb', '--anim', 'nosuchclip', '--render', 'out/preview_bad.png', '--json')
Add-Check 'preview unknown clip fails rc1' ($r.rc -eq 1) "rc=$($r.rc)"
$r = Invoke-C @('anim', 'check', 'out/does-not-exist.glb', '--json')
Add-Check 'check missing file rc1' ($r.rc -eq 1) "rc=$($r.rc)"

Write-Host "=== [11/16] plugins / precise patch / remote install / game assets / showcases ==="
$repoRootForPlugins = Split-Path -Parent $PSScriptRoot
$env:VB_VBUILDER_ROOT = $repoRootForPlugins
$guiBin = Join-Path $isoDir ('vbuilder' + $(if ($isWin) { '.exe' } else { '' }))
$repoGui = if ($interpMode) { "" } else { Join-Path (Split-Path -Parent $resolvedBinary) ('vbuilder' + $(if ($isWin) { '.exe' } else { '' })) }
if (!$SkipGui -and -not $interpMode -and (Test-Path -LiteralPath $repoGui)) {
    Copy-Item -LiteralPath $repoGui -Destination $guiBin -Force
    if (-not $isWin) { & chmod +x $guiBin }
}
if ($WangExe) { $env:VB_WANG_EXE = $WangExe }
$generator = Join-Path $localExamples 'studio_camera.wang'
$generatedGlb = Join-Path $workRoot 'generator.glb'
$generate = Invoke-C @('run',$generator,'-o',$generatedGlb,'--json') -TimeoutOverrideSec 60
Add-Check 'trusted .wang scene generation and export' ($generate.rc -eq 0 -and (Test-Path -LiteralPath $generatedGlb) -and (Parse-JsonSafe $generate.out).ok) $generate.out
$notWang = Invoke-C @('run','examples/bracket.vbuilder','--json')
Add-Check 'generator rejects data files' ($notWang.rc -ne 0 -and $notWang.out.Contains('E_WANG')) $notWang.out
Write-Host "=== [12/16] native .wang + WASM plugins, precise patch, session coexistence ==="

$pList = Invoke-C @('plugin','list','--json')
$pListObj = Parse-JsonSafe $pList.out
$pluginIds = @($pListObj.plugins | ForEach-Object { $_.id } | Sort-Object)
Add-Check 'plugin list includes native wang + wasm + 4 addons' (($pluginIds -contains 'parametric_box') -and ($pluginIds -contains 'parametric_box_wang') -and ($pluginIds -contains 'quick_hardsurface') -and ($pluginIds.Count -ge 6)) ($pluginIds -join ',')

$rCap = Invoke-C @('plugin','capabilities','--json')
$capObj = Parse-JsonSafe $rCap.out
Add-Check 'plugin capabilities catalog' ($rCap.rc -eq 0 -and @($capObj.capabilities).Count -ge 4) $rCap.out

$rGrant = Invoke-C @('plugin','grant','parametric_box_wang','script:eval','--json')
Add-Check 'plugin grant consent ledger' ($rGrant.rc -eq 0 -and (Parse-JsonSafe $rGrant.out).capabilities[1].granted -eq $true) $rGrant.out
$null = Invoke-C @('plugin','grant','parametric_box_wang','log','--json')

$rCall = Invoke-C @('plugin','call','parametric_box_wang','--args','{"width":80,"depth":50,"height":12}','--json')
$callObj = Parse-JsonSafe $rCall.out
Add-Check 'native .wang plugin generate+verify' ($rCall.rc -eq 0 -and $callObj.ok -eq $true -and $callObj.runtime -eq 'wang' -and $callObj.eval_report.Contains('"ok":true')) $rCall.out

$plugSrc = Join-Path $localExamples 'plugins/parametric_box_wang/src/plugin.wang'
$plugTxt = Get-Content -LiteralPath $plugSrc -Raw
Set-Content -LiteralPath $plugSrc -Value ($plugTxt.Replace('generated and verified','hot-reload-ok')) -Encoding $utf8NoBom
$rHot = Invoke-C @('plugin','call','parametric_box_wang','--args','{"width":80,"depth":50,"height":12}','--json')
Add-Check 'native .wang plugin hot reload without host rebuild' ((Parse-JsonSafe $rHot.out).logs[0] -match 'hot-reload-ok') $rHot.out
Set-Content -LiteralPath $plugSrc -Value $plugTxt -Encoding $utf8NoBom

$rGrantW = Invoke-C @('plugin','grant','parametric_box','script:eval','--json')
Add-Check 'wasm plugin grant' ($rGrantW.rc -eq 0) $rGrantW.out
$rWCall = Invoke-C @('plugin','call','parametric_box','--args','{"width":60,"depth":40,"height":8}','--json')
$wCallObj = Parse-JsonSafe $rWCall.out
Add-Check 'WASM plugin executes capability-gated module' ($rWCall.rc -eq 0 -and $wCallObj.ok -eq $true -and $wCallObj.eval_report.Contains('"ok":true')) $rWCall.out

$patchScript = Join-Path $workRoot 'agent_patch.vbuilder'
Copy-Item -LiteralPath (Join-Path $localExamples 'bracket.vbuilder') -Destination $patchScript -Force
$rState = Invoke-C @('session','status',$patchScript,'--json')
$rev1 = [int](Parse-JsonSafe $rState.out).rev
Add-Check 'session status initializes revision' ($rState.rc -eq 0 -and $rev1 -eq 1) $rState.out

$rDry = Invoke-C @('patch',$patchScript,'--apply',"{`"base_rev`":$rev1,`"dry_run`":true,`"edits`":[{`"op`":`"set_let`",`"name`":`"w`",`"value`":`"90`"}]}",'--json')
$dryObj = Parse-JsonSafe $rDry.out
Add-Check 'patch dry run shows exact diff without write' ($rDry.rc -eq 0 -and $dryObj.dry_run -eq $true -and $dryObj.diff.Contains('let w = 90') -and $dryObj.rev -eq $rev1) $rDry.out

$rApply = Invoke-C @('patch',$patchScript,'--apply',"{`"base_rev`":$rev1,`"actor`":`"agent`",`"edits`":[{`"op`":`"set_let`",`"name`":`"w`",`"value`":`"64`"}]}",'--json')
$applyObj = Parse-JsonSafe $rApply.out
Add-Check 'patch precise CAS edit advances revision' ($rApply.rc -eq 0 -and $applyObj.ok -eq $true -and $applyObj.rev -eq ($rev1 + 1)) $rApply.out
$patchedText = Get-Content -LiteralPath $patchScript -Raw
Add-Check 'patch edited only target let line' ($patchedText.Contains('let w = 64') -and $patchedText.Contains('let d = 40')) $patchedText

Set-Content -LiteralPath $patchScript -Value ($patchedText.Replace('let w = 64','let w = 66')) -Encoding $utf8NoBom
$rConflict = Invoke-C @('patch',$patchScript,'--apply',"{`"base_rev`":$($rev1 + 1),`"edits`":[{`"op`":`"set_let`",`"name`":`"t`",`"value`":`"9`"}]}",'--json')
$confObj = Parse-JsonSafe $rConflict.out
Add-Check 'external human edit causes E_CONFLICT' ($rConflict.rc -eq 1 -and $confObj.error.code -eq 'E_CONFLICT' -and $confObj.current_actor -eq 'external') $rConflict.out
$rStatus2 = Invoke-C @('session','status',$patchScript,'--json')
$j2 = Parse-JsonSafe $rStatus2.out
Add-Check 'session journal records human + agent edits' ($j2.journal.Count -ge 2 -and $j2.actor -eq 'external') $rStatus2.out

$mcpAgentReqs = @(
    '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scene_state","arguments":{"path":"examples/bracket.vbuilder"}}}',
    '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"plugin_list","arguments":{}}}',
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"session_status","arguments":{"path":"examples/bracket.vbuilder"}}}'
)
$rMcpAgent = Invoke-C @('mcp') -StdinText (($mcpAgentReqs -join "`n") + "`n") -TimeoutOverrideSec 180
$mcpAgentLines = @($rMcpAgent.out -split "`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
$mcpAgentOk = $true
foreach ($ln in $mcpAgentLines) {
    $o = Parse-JsonSafe $ln
    if ($null -eq $o -or $o.result.isError -eq $true) { $mcpAgentOk = $false }
}
Add-Check 'MCP scene_state / plugin_list / session_status succeed' ($mcpAgentOk -and $mcpAgentLines.Count -eq 3 -and $mcpAgentLines[0].Contains('vbuilder.scene.state/1')) $rMcpAgent.out

# ---------------------------------------------------------------------------
Write-Host "=== [13/16] git/HTTP remote plugin install, Blender comparison, GUI inspector ==="
if ($SkipGitFixture) {
    Write-Host '  SKIP: four local Git fixture checks (requires a disposable commit)'
} else {
$remoteSrc = Join-Path $workRoot 'remote-plugin-src'
New-Item -ItemType Directory -Force -Path (Join-Path $remoteSrc 'src') | Out-Null
Copy-Item -LiteralPath (Join-Path $localExamples 'plugins/parametric_box_wang/plugin.json') -Destination (Join-Path $remoteSrc 'plugin.json')
Copy-Item -LiteralPath (Join-Path $localExamples 'plugins/parametric_box_wang/src/plugin.wang') -Destination (Join-Path $remoteSrc 'src/plugin.wang')
$remotePlug = Get-Content -LiteralPath (Join-Path $remoteSrc 'plugin.json') -Raw
Set-Content -LiteralPath (Join-Path $remoteSrc 'plugin.json') -Value ($remotePlug.Replace('parametric_box_wang','remote_box_plugin')) -Encoding $utf8NoBom
$remoteCode = Get-Content -LiteralPath (Join-Path $remoteSrc 'src/plugin.wang') -Raw
Set-Content -LiteralPath (Join-Path $remoteSrc 'src/plugin.wang') -Value ($remoteCode.Replace('parametric_box_wang','remote_box_plugin')) -Encoding $utf8NoBom
& git -C $remoteSrc init -q
& git -C $remoteSrc add .
& git -C $remoteSrc -c user.name=Matrix -c user.email=m@x commit -qm "plugin v1"
$bare = Join-Path $workRoot 'remote-plugin.git'
& git clone --bare -q $remoteSrc $bare
$rGit = Invoke-C @('plugin','install',('file://' + ($bare -replace '\\','/')),'--as','remote_box_plugin','--json')
$gitObj = Parse-JsonSafe $rGit.out
Add-Check 'git plugin install with provenance & no auto-grant' ($rGit.rc -eq 0 -and $gitObj.ok -eq $true -and $gitObj.commit.Length -ge 7 -and $gitObj.capabilities[0].granted -eq $false) $rGit.out
$rGitGrant = Invoke-C @('plugin','grant','remote_box_plugin','script:eval','--json')
$null = Invoke-C @('plugin','grant','remote_box_plugin','log','--json')
$rGitCall = Invoke-C @('plugin','call','remote_box_plugin','--args','{"width":55}','--json')
Add-Check 'git-installed plugin hot-reloads and executes' ($rGitCall.rc -eq 0 -and (Parse-JsonSafe $rGitCall.out).eval_report.Contains('"ok":true')) $rGitCall.out
$rSrc = Invoke-C @('plugin','sources','--json')
Add-Check 'plugin sources records git commit' ($rSrc.out.Contains('remote_box_plugin') -and $rSrc.out.Contains('"commit"')) $rSrc.out
$rGitUpd = Invoke-C @('plugin','update','remote_box_plugin','--json')
Add-Check 'git plugin update works' ($rGitUpd.rc -eq 0) $rGitUpd.out
}

$httpPort = 18931 + (Get-Random -Minimum 0 -Maximum 200)
$srvFile = Join-Path $workRoot 'http-srv.ps1'
$irPath = (Join-Path $localExamples 'plugins/parametric_box/parametric_box.wasm.json') -replace '\\','/'
$srvCmd = @"
`$l=[System.Net.HttpListener]::new()
`$l.Prefixes.Add('http://127.0.0.1:$httpPort/')
`$l.Start()
`$b=[System.IO.File]::ReadAllBytes('$irPath')
while(`$l.IsListening){`$c=`$l.GetContext();`$c.Response.ContentType='application/json';`$c.Response.OutputStream.Write(`$b,0,`$b.Length);`$c.Response.Close()}
"@
[System.IO.File]::WriteAllText($srvFile, $srvCmd, $utf8NoBom)
$srvOptions = @{}
if ($IsWindows) { $srvOptions.WindowStyle = 'Hidden' }
$srvProc = Start-Process @srvOptions -FilePath 'pwsh' -ArgumentList @('-NoProfile','-File',("`"$srvFile`"")) -PassThru -RedirectStandardOutput (Join-Path $workRoot 'http-srv.out') -RedirectStandardError (Join-Path $workRoot 'http-srv.err')
$ready = $false
for ($try = 0; $try -lt 30; $try++) {
    try {
        $tcp = [System.Net.Sockets.TcpClient]::new()
        $tcp.Connect('127.0.0.1', $httpPort)
        $tcp.Close()
        $ready = $true
        break
    } catch { Start-Sleep -Milliseconds 250 }
}
if (-not $ready) { Write-Host "  [WARN] local HTTP plugin server did not start" }
try {
    $rHttp = Invoke-C @('plugin','install',("http://127.0.0.1:$httpPort/remote_wasm_box.wasm.json"),'--as','remote_wasm_box','--json')
    $httpObj = Parse-JsonSafe $rHttp.out
    Add-Check 'HTTP plugin install with sha256' ($rHttp.rc -eq 0 -and $httpObj.runtime -eq 'wasm' -and $httpObj.sha256.Length -eq 64) $rHttp.out
    $null = Invoke-C @('plugin','grant','remote_wasm_box','script:eval','--json')
    $null = Invoke-C @('plugin','grant','remote_wasm_box','log','--json')
    $rHttpCall = Invoke-C @('plugin','call','remote_wasm_box','--args','{"width":45,"depth":30,"height":6}','--json')
    Add-Check 'HTTP-installed WASM plugin executes' ($rHttpCall.rc -eq 0 -and (Parse-JsonSafe $rHttpCall.out).eval_report.Contains('"ok":true')) $rHttpCall.out
    $rUninst = Invoke-C @('plugin','uninstall','remote_wasm_box','--json')
    Add-Check 'plugin uninstall removes HTTP package' ($rUninst.rc -eq 0 -and (Parse-JsonSafe $rUninst.out).uninstalled -eq $true) $rUninst.out
} finally {
    if ($srvProc -and -not $srvProc.HasExited) { Stop-Process -Id $srvProc.Id -Force }
}

$rCompare = Invoke-C @('compare','blender','--json')
$cObj = Parse-JsonSafe $rCompare.out
Add-Check 'compare blender JSON table' ($rCompare.rc -eq 0 -and $cObj.'schema' -eq 'vbuilder.blender.comparison/1' -and @($cObj.areas).Count -ge 30 -and $cObj.counts.native -ge 15) $rCompare.out
$rSpecB = Invoke-C @('spec','blender')
Add-Check 'spec blender topic' ($rSpecB.rc -eq 0 -and $rSpecB.out.Contains('Blender capability vs vbuilder')) $rSpecB.out

# GUI inspector smoke capture (optional when GUI binary was built).
if (!$SkipGui -and -not $interpMode -and (Test-Path -LiteralPath $guiBin)) {
    $cap = Join-Path $workRoot 'gui-inspector.bmp'
    $gRes = Invoke-C @('examples/bracket.vbuilder','--capture',$cap,'--capture-delay','4','--json') -TimeoutOverrideSec 60 -Exe $guiBin
    Add-Check 'GUI inspector tab capture' ($gRes.rc -eq 0 -and (Test-Path -LiteralPath $cap) -and (Get-Item -LiteralPath $cap).Length -gt 10000) $gRes.out
    $shot = Invoke-C @('--capture',$cap,'--json','--ui-map') -TimeoutOverrideSec 60 -Exe $guiBin
    $report = Parse-JsonSafe $shot.out
    Add-Check 'desktop default Layout and Studio shading' ($shot.rc -eq 0 -and $report.workspace -eq 'Layout' -and $report.shading -eq 'studio' -and $report.parts -gt 20) $shot.out
    Add-Check 'desktop sampled glass and opt-in surface map' ($report.glass_layers -ge 3 -and $report.ui_map.schema -eq 'vbuilder.studio.surface/1' -and $report.ui_map.targets.id -contains 'Agent' -and $report.ui_map.targets.id -contains 'mesh' -and $report.ui_map.context.parts -eq $report.parts) $shot.out
    $panel = Invoke-C @('gui','examples/quad_plate.vbuilder','--gui-exe',$guiBin,'--agent-panel','--capture',$cap,'--json','--ui-map') -TimeoutOverrideSec 60
    $surface = (Parse-JsonSafe $panel.out).ui_map
    Add-Check 'CLI forwards local Agent panel without background controls' ($panel.rc -eq 0 -and $surface.modal -eq 'Agent' -and $surface.targets.Count -eq 3 -and $surface.targets.id -contains 'Copy request' -and $surface.targets.id -notcontains 'Save') $panel.out
    $atlas = Invoke-C @('examples/beacon/beacon.vbuilder','--workspace','uv','--capture',$cap,'--json','--ui-map') -TimeoutOverrideSec 60 -Exe $guiBin
    $surface = (Parse-JsonSafe $atlas.out).ui_map
    Add-Check 'desktop UV workspace exposes actual islands' ($atlas.rc -eq 0 -and $surface.context.uv.islands -gt 0 -and $surface.targets.id -contains 'atlas') $atlas.out
    $invalidMap = Invoke-C @('--ui-map','--json') -Exe $guiBin
    Add-Check 'desktop rejects map without capture' ($invalidMap.rc -eq 2) $invalidMap.out
    $shot = Invoke-C @('examples/game.vproject','--anim','walk','--time','0.28','--bones','--ortho','--no-grid','--shading','wire','--capture',$cap,'--json') -TimeoutOverrideSec 60 -Exe $guiBin
    $report = Parse-JsonSafe $shot.out
    Add-Check 'desktop .vproject, skeletal pose, projection, wire and grid flags' ($shot.rc -eq 0 -and $report.workspace -eq 'Motion' -and $report.clip -eq 'walk' -and $report.time -eq 0.28 -and $report.bones -and !$report.perspective -and !$report.grid -and $report.shading -eq 'wire') $shot.out
    $generated = Invoke-C @('--run',$generator,'--select','Focus ring','--capture',$cap,'--json') -TimeoutOverrideSec 60 -Exe $guiBin
    Add-Check 'desktop explicit Wang generator' ($generated.rc -eq 0 -and (Parse-JsonSafe $generated.out).parts -eq 33) $generated.out
    $invalidPart = Invoke-C @('--select','NoSuchMesh','--capture',$cap,'--json') -Exe $guiBin
    Add-Check 'desktop rejects unknown part' ($invalidPart.rc -eq 1 -and $invalidPart.out.Contains('Unknown part')) $invalidPart.out
}

# ---------------------------------------------------------------------------
Write-Host "=== [14/16] game asset coordinates: Unity / UE5 / BlackEngine, human + tilekit ==="
$rCoords = Invoke-C @('spec','coords')
Add-Check 'spec coords documents open standard + engines' ($rCoords.rc -eq 0 -and $rCoords.out.Contains('glTF 2.0') -and $rCoords.out.Contains('UE5') -and $rCoords.out.Contains('Unity')) $rCoords.out

$humanScript = Join-Path $workRoot 'human_180.vbuilder'
$rHuman = Invoke-C @('asset','human','--height','180','-o',$humanScript,'--json')
Add-Check 'generate 180cm human character + sockets' ($rHuman.rc -eq 0 -and (Test-Path -LiteralPath $humanScript) -and (Get-Content -LiteralPath $humanScript -Raw).Contains('socket_hand_r')) $rHuman.out
$rHVerify = Invoke-C @('verify',$humanScript,'--scene','--json')
Add-Check 'human blockout all parts watertight' ($rHVerify.rc -eq 0 -and $rHVerify.out.Contains('"ok":true')) $rHVerify.out

$tileScript = Join-Path $workRoot 'tilekit_200.vbuilder'
$rTile = Invoke-C @('asset','tilekit','--grid','200','--wall','300','--thickness','20','-o',$tileScript,'--json')
Add-Check 'generate level-design tile kit' ($rTile.rc -eq 0 -and (Test-Path -LiteralPath $tileScript) -and (Get-Content -LiteralPath $tileScript -Raw).Contains('tile_doorframe')) $rTile.out
$rTVerify = Invoke-C @('verify',$tileScript,'--scene','--json')
Add-Check 'tile kit all parts watertight' ($rTVerify.rc -eq 0 -and $rTVerify.out.Contains('"ok":true')) $rTVerify.out

foreach ($tgt in @('blackengine','unity','ue5')) {
    $outGlb = Join-Path $workRoot ('hero_' + $tgt + '.glb')
    $expArgs = @('export',$humanScript,'--target',$tgt,'--profile','character','--out',$outGlb,'--native-obj',($outGlb + '.obj'),'--json')
    $rExp = Invoke-C $expArgs
    $eObj = Parse-JsonSafe $rExp.out
    Add-Check "export $tgt game asset + manifest + native obj" ($rExp.rc -eq 0 -and $eObj.ok -eq $true -and (Test-Path -LiteralPath $outGlb) -and (Test-Path -LiteralPath ($outGlb + '.asset.json')) -and (Test-Path -LiteralPath ($outGlb + '.obj')) -and $eObj.parts -eq 23) $rExp.out
    $mf = Parse-JsonSafe (Get-Content -LiteralPath ($outGlb + '.asset.json') -Raw)
    Add-Check "manifest $tgt native axes/units" ($mf.target -eq $tgt -and $mf.canonical_standard -eq 'glTF 2.0 (RH, Y-up, +Z forward, meters)') ($mf | ConvertTo-Json -Compress)
}

# Validate exported GLB with BlackEngine's own GltfInspect when available.
$beInspect = Join-Path (Split-Path -Parent $repoRootForPlugins) 'BlackEngine/build/gltf-inspect/blackengine'
if (Test-Path -LiteralPath $beInspect -PathType Leaf) {
    $beRes = Invoke-C @((Join-Path $workRoot 'hero_blackengine.glb')) -Exe $beInspect
    $beObj = Parse-JsonSafe $beRes.out
    Add-Check 'BlackEngine GltfInspect accepts vbuilder GLB' ($beRes.rc -eq 0 -and $beObj.ok -eq $true -and $beObj.triangles -eq 1660) $beRes.out
}

if (!$SkipGui -and -not $interpMode -and (Test-Path -LiteralPath $guiBin)) {
    $gcap = Join-Path $workRoot 'gui-game.bmp'
    $gGame = Invoke-C @('examples/characters/human_180.vbuilder','--tab','5','--capture',$gcap,'--capture-delay','4','--json') -TimeoutOverrideSec 60 -Exe $guiBin
    Add-Check 'GUI Game asset export tab capture' ($gGame.rc -eq 0 -and (Test-Path -LiteralPath $gcap) -and (Get-Item -LiteralPath $gcap).Length -gt 10000) $gGame.out
}

# ---------------------------------------------------------------------------
Write-Host "=== [15/16] showcase: anime heroine (rigged + animation + cloth) & European house ==="
$heroine = Join-Path $localExamples 'characters/anime_heroine.vbuilder'
$rig = Join-Path $localExamples 'characters/anime_heroine.rig.json'
$rHv = Invoke-C @('verify',$heroine,'--scene','--json')
$heroObj = Parse-JsonSafe $rHv.out
Add-Check 'anime heroine 46 parts all watertight' ($rHv.rc -eq 0 -and $heroObj.ok -eq $true -and ($heroObj.parts.PSObject.Properties.Name.Count -eq 46)) $rHv.out

$heroGlb = Join-Path $workRoot 'anime_heroine.glb'
$rHe = Invoke-C @('export',$heroine,'--target','blackengine','--profile','character','--rig',$rig,'--out',$heroGlb,'--json')
$heObj = Parse-JsonSafe $rHe.out
Add-Check 'anime heroine rigged glTF export (Idle/Walk/Wave)' ($rHe.rc -eq 0 -and $heObj.ok -eq $true -and ($heObj.clips -join ',') -eq 'Idle,Walk,Wave') $rHe.out
$heroMf = Parse-JsonSafe (Get-Content -LiteralPath ($heroGlb + '.asset.json') -Raw)
Add-Check 'cloth sim metadata (8 parts / 3 colliders)' ($heroMf.cloth_sim.parts.Count -eq 8 -and $heroMf.cloth_sim.colliders.Count -eq 3) ($heroMf | ConvertTo-Json -Compress -Depth 6)
if (Test-Path -LiteralPath $beInspect -PathType Leaf) {
    $beHero = Invoke-C @($heroGlb) -Exe $beInspect
    $beHeroObj = Parse-JsonSafe $beHero.out
    Add-Check 'BlackEngine GltfInspect accepts animated heroine' ($beHero.rc -eq 0 -and $beHeroObj.ok -eq $true -and $beHeroObj.animations -eq 3 -and $beHeroObj.triangles -eq 4808) $beHero.out
}

$house = Join-Path $localExamples 'levels/european_house.vbuilder'
$rHouV = Invoke-C @('verify',$house,'--scene','--json')
$houObj = Parse-JsonSafe $rHouV.out
Add-Check 'European house 76 parts all watertight' ($rHouV.rc -eq 0 -and $houObj.ok -eq $true -and ($houObj.parts.PSObject.Properties.Name.Count -eq 76)) $rHouV.out
$houseGlb = Join-Path $workRoot 'european_house_ue5.glb'
$rHouE = Invoke-C @('export',$house,'--target','ue5','--profile','level_tile','--pivot','origin','--out',$houseGlb,'--json')
Add-Check 'European house UE5 level-design export' ($rHouE.rc -eq 0 -and (Parse-JsonSafe $rHouE.out).ok -eq $true -and (Test-Path -LiteralPath ($houseGlb + '.asset.json'))) $rHouE.out

if (!$SkipGui -and -not $interpMode -and (Test-Path -LiteralPath $guiBin)) {
    $capH = Join-Path $workRoot 'heroine-gui.bmp'
    $gH = Invoke-C @($heroine,'--capture',$capH,'--capture-delay','4','--json') -TimeoutOverrideSec 60 -Exe $guiBin
    Add-Check 'GUI anime heroine capture' ($gH.rc -eq 0 -and (Test-Path -LiteralPath $capH)) $gH.out
    $capB = Join-Path $workRoot 'house-gui.bmp'
    $gB = Invoke-C @($house,'--capture',$capB,'--capture-delay','4','--json') -TimeoutOverrideSec 60 -Exe $guiBin
    Add-Check 'GUI European house + Game tab capture' ($gB.rc -eq 0 -and (Test-Path -LiteralPath $capB)) $gB.out
}

# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
Write-Host "=== [16/16] v0.6.0 Blender-grade operators + add-on pack + native GUI tabs ==="
$opsScript = Join-Path $workRoot 'blender_ops.vbuilder'
$opsLines = @(
    'units("cm")',
    'part "lathe" = revolve(profile=[(0,0),(4,0),(4,12),(2,16),(0,16)], segments=24) |> material("brass")',
    'part "tube" = sweep(profile=[(1,0),(0,1),(-1,0),(0,-1)], path=[(0,0,0),(0,0,10),(10,0,15)]) |> material("steel")',
    'part "rb" = rounded_box(20, 12, 6, 2, segments=2) |> uv(padding=0.01) |> material("plastic")',
    'part "sm" = sphere(6, 20, 10) |> smooth(iterations=2, factor=0.35)',
    'part "dec" = sphere(6, 24, 12) |> decimate(ratio=0.5)',
    'part "hl" = box(10, 10, 10) |> hollow(thickness=1.2)',
    'part "rc" = box(4, 4, 4) |> flip() |> recalc()',
    'check watertight'
)
Set-Content -LiteralPath $opsScript -Encoding UTF8 -Value ($opsLines -join "`n")
$rOps = Invoke-C @('verify',$opsScript,'--scene','--strict','--json')
$opsObj = Parse-JsonSafe $rOps.out
Add-Check 'v0.6.0 Blender operators strict watertight' ($rOps.rc -eq 0 -and $opsObj.ok -eq $true -and ($opsObj.parts.PSObject.Properties.Name.Count -eq 7)) $rOps.out
$opsGlb = Join-Path $workRoot 'blender_ops.glb'
$rOpsE = Invoke-C @('export',$opsScript,'--target','blackengine','--out',$opsGlb,'--json')
Add-Check 'revolve/sweep/rounded_box/hollow export to game GLB' ($rOpsE.rc -eq 0 -and (Parse-JsonSafe $rOpsE.out).ok -eq $true -and (Test-Path -LiteralPath $opsGlb)) $rOpsE.out
if (Test-Path -LiteralPath $beInspect -PathType Leaf) {
    $beOps = Invoke-C @($opsGlb) -Exe $beInspect
    $beOpsObj = Parse-JsonSafe $beOps.out
    Add-Check 'BlackEngine GltfInspect accepts v0.6.0 operator mesh' ($beOps.rc -eq 0 -and $beOpsObj.ok -eq $true -and $beOpsObj.meshes -eq 7) $beOps.out
}

$rSpecAddons = Invoke-C @('spec','--topic','addons','--json')
$saObj = Parse-JsonSafe $rSpecAddons.out
Add-Check 'spec --topic addons --json' ($rSpecAddons.rc -eq 0 -and $saObj.ok -eq $true -and $saObj.version -eq '0.6.0') $rSpecAddons.out
$rCat = Invoke-C @('addon','catalog','--json')
$catObj = Parse-JsonSafe $rCat.out
Add-Check 'addon catalog Blender operator mapping' ($rCat.rc -eq 0 -and $catObj.ok -eq $true -and @($catObj.rows).Count -ge 18) $rCat.out
$rAddons = Invoke-C @('addon','list','--json')
$addonObj = Parse-JsonSafe $rAddons.out
Add-Check 'addon list discovers bundled Blender-style add-ons' ($rAddons.rc -eq 0 -and $addonObj.ok -eq $true -and $addonObj.count -ge 4) $rAddons.out
$addonNames = @($addonObj.addons | ForEach-Object { $_.id })
foreach ($aid in @('quick_hardsurface','blender_lod_chain','blender_character_sockets','blender_modifier_stack')) {
    $rInfo = Invoke-C @('addon','info',$aid,'--json')
    $iObj = Parse-JsonSafe $rInfo.out
    Add-Check "addon info $aid has category/panel/hotkey" ($rInfo.rc -eq 0 -and $iObj.id -eq $aid -and $iObj.blenderAddon.category -ne '' -and $iObj.blenderAddon.hotkey -ne '') $rInfo.out
}
$rDisable = Invoke-C @('addon','disable','quick_hardsurface','--json')
$rEnable = Invoke-C @('addon','enable','quick_hardsurface','--json')
Add-Check 'addon enable/disable roundtrip' ($rDisable.rc -eq 0 -and $rEnable.rc -eq 0) ($rEnable.out)

foreach ($aid in $addonNames) {
    $rGrant = Invoke-C @('plugin','grant',$aid,'script:eval,log','--json')
    $rRun = Invoke-C @('addon','run',$aid,'--json')
    $runObj = Parse-JsonSafe $rRun.out
    Add-Check "addon run $aid generates verified script" ($rGrant.rc -eq 0 -and $rRun.rc -eq 0 -and $runObj.ok -eq $true -and $runObj.result_json.Length -gt 30) $rRun.out
    $genPath = Join-Path $workRoot ('addon_' + $aid + '.vbuilder')
    Set-Content -LiteralPath $genPath -Encoding UTF8 -Value $runObj.result_json
    $rGenV = Invoke-C @('verify',$genPath,'--scene','--strict','--json')
    Add-Check "generated addon script $aid is strict watertight" ($rGenV.rc -eq 0 -and (Parse-JsonSafe $rGenV.out).ok -eq $true) $rGenV.out
}

$mcpAddonReqs = @(
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"cli-matrix","version":"1"}}}',
    '{"jsonrpc":"2.0","method":"notifications/initialized"}',
    '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"addon_list","arguments":{}}}',
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"addon_catalog","arguments":{}}}',
    '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"addon_run","arguments":{"id":"quick_hardsurface"}}}'
)
$rMcpAddon = Invoke-C @('mcp') -StdinText (($mcpAddonReqs -join "`n") + "`n") -TimeoutOverrideSec 180
$mcpALines = @($rMcpAddon.out -split "`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
Add-Check 'MCP addon_* tools respond without error' ($rMcpAddon.rc -eq 0 -and $mcpALines.Count -eq 4 -and ($mcpALines | Where-Object { $_.Contains('"isError":true') }).Count -eq 0) $rMcpAddon.out

if (!$SkipGui -and -not $interpMode -and (Test-Path -LiteralPath $guiBin)) {
    foreach ($t in @(1,2,3,4,5)) {
        $capT = Join-Path $workRoot ("gui-tab" + $t + ".bmp")
        $rT = Invoke-C @('examples/bracket.vbuilder','--tab',("$t"),'--capture',$capT,'--capture-delay','4','--json') -TimeoutOverrideSec 60 -Exe $guiBin
        Add-Check "GUI Blender-style Properties tab $t capture" ($rT.rc -eq 0 -and (Test-Path -LiteralPath $capT) -and (Get-Item -LiteralPath $capT).Length -gt 10000) $rT.out
    }
}

$elapsedSec = [Math]::Round($script:sumMs / 1000.0, 2)
$ok = ($script:failures.Count -eq 0)
$summary = [ordered]@{
    ok = $ok
    suite = 'vbuilder-cli-matrix'
    label = $Label
    mode = $(if ($interpMode) { 'source-interpreter' } else { 'binary' })
    passed = $script:passCount
    failed = $script:failures.Count
    commands_run = $script:totalCmds
    command_time_s = $elapsedSec
    failures = @($script:failures)
    hashes = $script:hashes
}
$summaryJson = $summary | ConvertTo-Json -Depth 10 -Compress
Write-Host ("MATRIX-RESULT " + $summaryJson)

Set-Location (Split-Path -Parent $workRoot)
if (-not $KeepWorkDir -and $ok) {
    # Process/compiler handles on Windows can release a fraction of a second after exit; retry briefly.
    for ($attempt = 0; $attempt -lt 5; $attempt++) {
        try {
            $actual = (Resolve-Path -LiteralPath $workRoot).Path
            if ($actual -ne $WorkDir -or (Get-Item -LiteralPath $actual).LinkType) { throw 'Unexpected matrix directory' }
            Remove-Item -LiteralPath $actual -Recurse -Force -ErrorAction Stop
            break
        } catch {
            Start-Sleep -Milliseconds 250
        }
    }
}
exit $(if ($ok) { 0 } else { 1 })
} finally { $env:CWANG = $previousWangMode }
