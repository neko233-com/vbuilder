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
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$isWindowsHost = [System.Runtime.InteropServices.RuntimeInformation]::IsOSPlatform([System.Runtime.InteropServices.OSPlatform]::Windows)
$hostExeExt = if ($isWindowsHost) { '.exe' } else { '' }

# Resolve the Wang Release compiler. Never fall back to PATH or a debug build.
$wang = $WangExe
if ([string]::IsNullOrEmpty($wang)) { $wang = $env:WANG_EXE }
if (!$wang -and $IsWindows) { $wang = [Environment]::GetEnvironmentVariable("WANG_EXE", "User") }
if (!$wang) {
    $wang = Join-Path $PSScriptRoot '..' '..' 'wang' 'target' 'release' ('wang' + $hostExeExt)
}
if (-not (Test-Path -LiteralPath $wang -PathType Leaf)) {
    Write-Error "Wang Release compiler not found at $wang; pass -WangExe or set WANG_EXE"
    exit 1
}

$wang = (Resolve-Path -LiteralPath $wang).Path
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
    if (!$env:WANG_HOME) { $env:WANG_HOME = Join-Path $repoRoot 'build/wang-home' }
    # The only package dependency belongs to the desktop. A CLI-only build is offline.
    if ($buildGui) { $get = & $wang get . 2>&1 }
    if ($buildGui -and $LASTEXITCODE -ne 0) {
        if ("$get" -notmatch 'missing typed Git cache') { throw "wang get . failed: $get" }
        # A cold typed Git cache needs materialization before a locked get can succeed.
        # Resolve the locked tag in an isolated scratch dir, verify the exact commit
        # matches wang.lock (never drifting the real lock), then retry once.
        $lockText = Get-Content -Raw -Path (Join-Path $repoRoot 'wang.lock')
        $guiBlock = ($lockText -split '\[\[packages\]\]' | Where-Object { $_ -match 'name\s*=\s*"gui"' } | Select-Object -First 1)
        if (-not $guiBlock) { Write-Error 'Could not find gui block in wang.lock'; exit 1 }
        $gmRepo = [regex]::Match($guiBlock, 'git\s*=\s*"([^"]+)"')
        $gmTag = [regex]::Match($guiBlock, 'tag\s*=\s*"([^"]+)"')
        $gmCommit = [regex]::Match($guiBlock, 'commit\s*=\s*"([0-9a-f]{40})"')
        if (-not ($gmRepo.Success -and $gmTag.Success -and $gmCommit.Success)) {
            Write-Error 'Could not parse gui git/tag/commit fields from wang.lock'; exit 1
        }
        $guiRepo = $gmRepo.Groups[1].Value
        $guiTag = $gmTag.Groups[1].Value
        $guiCommit = $gmCommit.Groups[1].Value

        $bootDir = Join-Path $repoRoot 'build/.gui-dep-bootstrap'

        New-Item -ItemType Directory -Force -Path (Join-Path $bootDir 'src') | Out-Null
        @"
[package]
name = "vb-gui-bootstrap"
version = "0.2.3"
entry = "src/main.wang"

[dependencies]
gui = { git = "$guiRepo", tag = "$guiTag" }
"@ | Set-Content -Encoding UTF8 -Path (Join-Path $bootDir 'wang.toml')
        Set-Content -Encoding UTF8 -Path (Join-Path $bootDir 'src/main.wang') -Value 'fn main() -> int { return 0; }'
        Push-Location $bootDir
        try {
            & $wang get --update .
            if ($LASTEXITCODE -ne 0) { Write-Error 'GUI dependency bootstrap get failed'; exit 1 }
        } finally {
            Pop-Location
        }
        $bootLock = Get-Content -Raw -Path (Join-Path $bootDir 'wang.lock')
        $bm = [regex]::Match($bootLock, 'commit\s*=\s*"([0-9a-f]{40})"')
        if (-not $bm.Success -or $bm.Groups[1].Value -cne $guiCommit) {
            Write-Error "Bootstrapped gui commit '$($bm.Groups[1].Value)' != locked commit '$guiCommit'; refusing drift"
            exit 1
        }
        Write-Host "Bootstrapped typed git cache for gui @ $guiCommit (wang.lock unchanged)"
        & $wang get .
        if ($LASTEXITCODE -ne 0) { throw 'Locked dependency resolution failed' }
    }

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

    $status = @{
        ok = $true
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
