[CmdletBinding()]
param(
    [string]$WangExe = "",
    [string]$Target = "",
    # 'native' -> AOT machine code (Wang pure AOT by default; add -Plugins for hybrid AOT with hot-plugin host).
    # 'vm'     -> Wang WBC bytecode bundle (--backend vm). Host-only (no -Target) and requires complete WBC
    #             scalar-register-graph lowering; general OOP programs such as vbuilder are not WBC-lowering-complete.
    #             For source interpreter execution run: wang run src/main.wang -- <args>
    [ValidateSet('native','vm')]
    [string]$Backend = 'native',
    [switch]$Plugins,
    [switch]$WithGui, # retained for older callers; native builds already include the editor
    [switch]$CliOnly,
    [switch]$SkipTests,
    [switch]$SkipPackage,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$env:CWANG = '0'

$repoRoot = Split-Path -Parent $PSScriptRoot
$wang = & "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
Write-Host "Wang: $wang"
$env:WANG_EXE = $wang
$targetIsWindows = $Target -match '^(windows|win32|x86_64-pc-windows-(msvc|gnu))$'
$targetIsApple = $Target -in @('macos', 'aarch64-apple-darwin')
if (($Target -and !$targetIsWindows -and !$targetIsApple) -or (!$IsWindows -and !$IsMacOS)) {
    throw 'Supported platforms: Windows x64 and macOS arm64.'
}
$isCrossTarget = ($Target -ne '' -and !(($targetIsWindows -and $IsWindows) -or ($targetIsApple -and $IsMacOS)))
$windowsOutput = $targetIsWindows -or (!$Target -and $IsWindows)
$exeExt = if ($windowsOutput) { '.exe' } else { '' }
if ($WithGui -and ($CliOnly -or $Backend -ne 'native')) { throw '-WithGui conflicts with -CliOnly / -Backend vm.' }
$buildGui = !$CliOnly -and $Backend -eq 'native'
if ($Backend -eq 'vm' -and $Target) { throw 'WBC bytecode is host-only.' }
if ($Plugins -and $Backend -ne 'native') {
    Write-Error "-Plugins (hybrid AOT with hot-plugin host) requires '-Backend native'."
    exit 1
}
if ($Plugins -and $isCrossTarget) {
    Write-Error "Hybrid AOT with plugin host (-Plugins) is only supported for native host builds; Wang cross builds are pure AOT by default. Omit -Plugins for pure cross AOT."
    exit 1
}

# Keep the package name vbuilder for direct src/main.wang builds by BlackEngine.
# Stage each entry separately so a CLI build cannot overwrite the desktop executable.
$base = if ($Target) { Join-Path $repoRoot 'build' $Target } else { Join-Path $repoRoot 'build' }
$flavour = if ($Plugins) { '-hybrid' } elseif ($Backend -eq 'vm') { '-vm' } else { '' }
$binDir = Join-Path $base ('bin' + $flavour)
$cliOut = Join-Path $base ('cli' + $flavour)
$guiOut = Join-Path $base 'gui'
$cliBin = Join-Path $binDir ('vbuilder-cli' + $exeExt)
$guiBin = Join-Path $binDir ('vbuilder' + $exeExt)
$targetArgs = @()
if ($Target) { $targetArgs = @('--target', $Target) }

$priorStudioHome = $env:VBUILDER_HOME
Push-Location $repoRoot
try {
    New-Item -ItemType Directory -Force -Path $binDir | Out-Null
    $reported = & $wang --version
    if ($LASTEXITCODE -ne 0 -or "$reported" -notmatch '^wang (\d+\.\d+\.\d+)$' -or
        [version]$Matches[1] -lt [version]'1.0.11') {
        throw "Expected a global Wang release >= 1.0.11 at $wang. Found '$reported'."
    }
    if (!$env:WANG_HOME) { $env:WANG_HOME = Join-Path $repoRoot 'build/wang-home' }
    $env:WANG_HOME = [IO.Path]::GetFullPath($env:WANG_HOME, $repoRoot)
    # The only package dependency belongs to the desktop. A CLI-only build is offline.
    if ($buildGui) { $get = & $wang get . 2>&1 }
    if ($buildGui -and $LASTEXITCODE -ne 0) {
        if ("$get" -notmatch 'missing typed Git cache|cannot restore pinned commit offline for dependency gui') { throw "wang get . failed: $get" }
        # A cold typed Git cache needs materialization before a locked get can succeed.
        # Populate the named slot in a scratch package. Locked get restores
        # the pinned revision even when the branch has advanced.
        $lockText = Get-Content -Raw -Path (Join-Path $repoRoot 'wang.lock')
        $guiBlock = ($lockText -split '\[\[packages\]\]' | Where-Object { $_ -match 'name\s*=\s*"Gui"' } | Select-Object -First 1)
        if (-not $guiBlock) { Write-Error 'Could not find gui block in wang.lock'; exit 1 }
        $gmRepo = [regex]::Match($guiBlock, 'git\s*=\s*"([^"]+)"')
        $gmTag = [regex]::Match($guiBlock, 'tag\s*=\s*"([^"]+)"')
        $gmSelector = [regex]::Match($guiBlock, 'selector\s*=\s*"(tag|branch)"')
        $gmCommit = [regex]::Match($guiBlock, 'commit\s*=\s*"([0-9a-f]{40})"')
        if (-not ($gmRepo.Success -and $gmSelector.Success -and $gmTag.Success -and $gmCommit.Success)) {
            Write-Error 'Could not parse gui git/tag/commit fields from wang.lock'; exit 1
        }
        $guiRepo = $gmRepo.Groups[1].Value
        $guiTag = $gmTag.Groups[1].Value
        $guiSelector = $gmSelector.Groups[1].Value
        $guiCommit = $gmCommit.Groups[1].Value

        $bootDir = Join-Path $repoRoot 'build/.gui-dep-bootstrap'

        New-Item -ItemType Directory -Force -Path (Join-Path $bootDir 'src') | Out-Null
        @"
[package]
name = "vb-gui-bootstrap"
version = "0.2.3"
entry = "src/main.wang"

[dependencies]
Gui = { git = "$guiRepo", $guiSelector = "$guiTag" }
"@ | Set-Content -Encoding UTF8 -Path (Join-Path $bootDir 'wang.toml')
        Set-Content -Encoding UTF8 -Path (Join-Path $bootDir 'src/main.wang') -Value 'fn main() -> int { return 0; }'
        Push-Location $bootDir
        try {
            $bootReport = & $wang get --update . 2>&1
            if ($LASTEXITCODE -ne 0) { Write-Error 'GUI dependency bootstrap get failed'; exit 1 }
        } finally {
            Pop-Location
        }
        $bootLock = Get-Content -Raw -Path (Join-Path $bootDir 'wang.lock')
        $bm = [regex]::Match($bootLock, 'commit\s*=\s*"([0-9a-f]{40})"')
        if (-not $bm.Success -or ($guiSelector -eq 'tag' -and $bm.Groups[1].Value -cne $guiCommit)) {
            Write-Error "Bootstrapped gui commit '$($bm.Groups[1].Value)' != locked commit '$guiCommit'; refusing drift"
            exit 1
        }
        if ($bm.Groups[1].Value -cne $guiCommit) {
            # Branch checkouts are shallow. Fetch only the locked object into
            # this exact Wang cache slot and let Wang perform the checkout.
            $slots = @($bootReport | ForEach-Object { "$_".Trim() } |
                Where-Object { $_ -match '[/\\]selector-v2-[0-9a-f]{64}$' })
            if ($slots.Count -ne 1) { throw "Cannot identify gui cache directory: $bootReport" }
            $slot = Get-Item -LiteralPath $slots[0] -Force
            $pkg = Get-Item -LiteralPath (Join-Path $env:WANG_HOME 'pkg') -Force
            if (!$slot.PSIsContainer -or $slot.LinkType -or $slot.Parent.FullName -ne $pkg.FullName) {
                throw 'Unexpected gui cache directory'
            }
            $origin = & git -C $slot.FullName remote get-url origin
            if ($LASTEXITCODE -or $origin -cne $guiRepo) { throw 'Unexpected gui cache origin' }
            & git -C $slot.FullName cat-file -e "$guiCommit^{commit}" 2>$null
            if ($LASTEXITCODE) {
                & git -C $slot.FullName fetch --depth=1 --no-tags --no-recurse-submodules --no-write-fetch-head origin $guiCommit
                if ($LASTEXITCODE) { throw "Cannot fetch pinned gui commit $guiCommit" }
            }
        }
        & $wang get .
        if ($LASTEXITCODE -ne 0) { throw 'Locked dependency resolution failed' }
        if ((Get-Content -Raw -LiteralPath 'wang.lock') -cne $lockText) { throw 'Locked GUI resolution changed wang.lock' }
        Write-Host "Bootstrapped typed git cache for gui @ $guiCommit (wang.lock unchanged)"
    }

    if ($buildGui) { & "$PSScriptRoot/stage-imports.ps1" -WangExe $wang }
    $cliArgs = @('build-bin', 'src/main.wang', '--backend', $Backend)
    if ($Backend -eq 'native') { if ($Plugins) { $cliArgs += '--plugins' } else { $cliArgs += '--no-plugins' } }
    & $wang @cliArgs @targetArgs -o $cliOut
    if ($LASTEXITCODE -ne 0) { throw "CLI build failed ($LASTEXITCODE)" }
    Copy-Item -LiteralPath (Join-Path $cliOut ('vbuilder' + $exeExt)) -Destination $cliBin -Force
    if ($buildGui) {
        $guiArgs = @('build-bin', 'src/gui.wang', '--backend', 'native', '--no-plugins')
        if ($windowsOutput) { $guiArgs += @('--mode','app') }
        & $wang @guiArgs @targetArgs -o $guiOut
        if ($LASTEXITCODE -ne 0) { throw "Desktop build failed ($LASTEXITCODE)" }
        Copy-Item -LiteralPath (Join-Path $guiOut ('vbuilder' + $exeExt)) -Destination $guiBin -Force
        Write-Host "Editor: $guiBin"
    }
    Write-Host "Headless: $cliBin"
    $env:VB_CLI_EXE = $cliBin
    if (-not $SkipTests -and -not $isCrossTarget) {
        # A user-installed motion must not change the shipped catalog contract.
        $env:VBUILDER_HOME = Join-Path $base 'test-out/clean-profile'
        $testDir = Join-Path $repoRoot 'tests'
        $testFiles = Get-ChildItem -Path $testDir -Filter '*.test.wang' | Sort-Object Name
        $failed = 0
        foreach ($tf in $testFiles) {
            Write-Host "test $($tf.Name)"
            & $wang test $tf.FullName --native
            if ($LASTEXITCODE -ne 0) {
                $failed += 1
                Write-Host "  FAILED $($tf.Name)"
            }
        }
        if ($failed -gt 0) { Write-Error "$failed test file(s) failed"; exit 1 }
    }

    if (-not $isCrossTarget) {
        & $cliBin spec --json | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Error "smoke: vbuilder-cli spec failed ($LASTEXITCODE)"; exit 1 }
    }

    $installer = $null
    if ($IsMacOS -and !$isCrossTarget -and $buildGui -and !$Plugins -and !$SkipPackage) {
        $installer = & "$PSScriptRoot/package-macos.ps1" -Binary $cliBin -GuiBinary $guiBin
        Write-Host "Installer: $($installer.path)"
    }
    $status = @{
        ok = $true
        compiler = $wang
        installer = $installer
        binary = $(if ($buildGui) { $guiBin } else { $cliBin })
        cli = $cliBin
        gui = $buildGui
        target = $(if ($Target -eq '') { 'host' } else { $Target })
        backend = $Backend
        plugins = [bool]$Plugins
        mode = $(if ($Backend -eq 'vm') { 'vm-bundle' } elseif ($Plugins) { 'hybrid-aot' } else { 'pure-aot' })
        smoke = $(if ($isCrossTarget) { 'skipped-cross-target' } else { 'passed' })
    } | ConvertTo-Json -Compress
    Write-Host $status
    exit 0
}
finally {
    $env:VBUILDER_HOME = $priorStudioHome
    Pop-Location
}
