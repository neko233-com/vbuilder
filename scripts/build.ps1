[CmdletBinding()]
param(
    [string]$WangExe = "",
    [string]$Target = "",
    [ValidateSet('native','vm')]
    [string]$Backend = 'native',
    [switch]$Plugins,
    [switch]$WithGui,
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
if ([string]::IsNullOrEmpty($wang)) {
    $wang = Join-Path $PSScriptRoot '..' '..' 'wang' 'target' 'release' ('wang' + $hostExeExt)
}
if (-not (Test-Path -Path $wang -PathType Leaf)) {
    Write-Error "Wang Release compiler not found at $wang; pass -WangExe or set WANG_EXE"
    exit 1
}

$targetIsWindows = ($Target -match '^(windows|win32|x86_64-pc-windows.*|windows-arm64)$')
$exeExt = if ($targetIsWindows) { '.exe' } elseif ($Target -eq '') { $hostExeExt } else { '' }
$isCrossTarget = ($Target -ne '' -and -not ($Target -eq 'windows' -and $isWindowsHost))
$isLinuxHost = [System.Runtime.InteropServices.RuntimeInformation]::IsOSPlatform([System.Runtime.InteropServices.OSPlatform]::Linux)

# Wang's GUI loads X11/GLX at runtime via dlopen("libX11.so.6")/libGL. A static musl
# ELF cannot dlopen shared libraries, so musl GUI binaries would fail at startup.
if ($WithGui -and ($Target -eq 'linux' -or $Target -eq 'linux-arm64' -or $Target -match 'musl')) {
    Write-Error "Linux musl static GUI is not supported (static musl cannot dlopen libX11.so.6 / libGL.so.1). Use '-Target x86_64-unknown-linux-gnu -WithGui' for cross-compiled Linux GUI, or omit -WithGui for a static musl CLI."
    exit 1
}

if ($Plugins -and $Backend -ne 'native') {
    Write-Error "-Plugins (hybrid AOT with hot-plugin host) requires '-Backend native'."
    exit 1
}
if ($Plugins -and $isCrossTarget) {
    Write-Error "Hybrid AOT with plugin host (-Plugins) is only supported for native host builds; Wang cross builds require --no-plugins. Omit -Plugins for pure cross AOT."
    exit 1
}

# Output layout keeps the default pure AOT CLI at build/bin for compatibility;
# non-default local execution modes land in separate directories.
$defaultPureAot = ($Target -eq '' -and $Backend -eq 'native' -and -not $Plugins)
$binDir = if ($defaultPureAot) { 'build/bin' }
    elseif ($Target -eq '' -and $Plugins) { 'build/bin-hybrid' }
    elseif ($Target -eq '') { 'build/bin-vm' }
    elseif ($Backend -eq 'vm') { Join-Path 'build' ($Target + '-vm') 'bin' }
    else { Join-Path 'build' $Target 'bin' }
$guiDir = if ($Target -eq '') { 'build/gui' } else { Join-Path 'build' $Target 'gui' }

# Cross-compiling to Linux from a non-Linux host needs a real cross C compiler.
# If TARGET_CC / CC_<target> are not set, auto-wire zig cc (bundled musl/glibc
# sysroots) via a generated wrapper script so `cc` never hits missing musl headers.
if ($Target -match 'linux' -and -not $isLinuxHost -and $isCrossTarget) {
    $targetLabel = ($Target -replace '[^A-Za-z0-9]', '_')
    $envKey = "CC_$targetLabel"
    $hasCustomCc = -not [string]::IsNullOrWhiteSpace($env:TARGET_CC) -or -not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($envKey))
    if (-not $hasCustomCc) {
        $zigCmd = Get-Command zig -ErrorAction SilentlyContinue
        $zigPath = if ($zigCmd) { $zigCmd.Source } else { '' }
        if ([string]::IsNullOrEmpty($zigPath) -and (Test-Path '/opt/homebrew/bin/zig' -PathType Leaf)) {
            $zigPath = '/opt/homebrew/bin/zig'
        }
        if ([string]::IsNullOrEmpty($zigPath)) {
            Write-Error "Cross-compiling Linux target '$Target' requires zig on PATH (auto zig cc wrapper) or explicit TARGET_CC pointing to a cross C compiler. On macOS: brew install zig."
            exit 1
        }
        # zig cc expects arch-os-abi (e.g. x86_64-linux-gnu), not Rust 4-part triples.
        $triple = $Target -replace '-unknown-', '-'
        if ($Target -eq 'linux') { $triple = 'x86_64-linux-musl' }
        elseif ($Target -eq 'linux-arm64') { $triple = 'aarch64-linux-musl' }
        $wrapperDir = Join-Path $repoRoot 'build/.cross-cc'
        New-Item -ItemType Directory -Force -Path $wrapperDir | Out-Null
        $wrapper = Join-Path $wrapperDir "zig-$targetLabel"
        $escapedZig = $zigPath.Replace("'", "'\''")
        Set-Content -Encoding ASCII -NoNewline -Path $wrapper -Value "#!/bin/sh`nexec '$escapedZig' cc -target $triple `"`$@`"`n"
        & chmod +x $wrapper
        if ($LASTEXITCODE -ne 0) { Write-Error "chmod +x failed for cross wrapper $wrapper"; exit 1 }
        [Environment]::SetEnvironmentVariable('TARGET_CC', $wrapper, 'Process')
        [Environment]::SetEnvironmentVariable($envKey, $wrapper, 'Process')
        Write-Host "Linux cross CC: $wrapper ($triple)"
    }
}

Push-Location $repoRoot
try {
    # Resolve locked Git dependencies.
    & $wang get .
    if ($LASTEXITCODE -ne 0) { Write-Error "wang get . failed ($LASTEXITCODE)"; exit 1 }

    $cliOut = Join-Path $repoRoot $binDir
    if (Test-Path $cliOut) { Remove-Item -Recurse -Force $cliOut }
    $cliArgs = @('build-bin', 'src/main.wang', '--backend', $Backend)
    if ($Backend -eq 'native' -and -not $Plugins) { $cliArgs += '--no-plugins' }
    if ($Target -ne '') { $cliArgs += @('--target', $Target) }
    $cliArgs += @('-o', $cliOut)
    & $wang @cliArgs
    if ($LASTEXITCODE -ne 0) { Write-Error "CLI build failed ($LASTEXITCODE)"; exit 1 }

    $cliBin = Join-Path $cliOut ('vbuilder' + $exeExt)
    if (-not (Test-Path -Path $cliBin -PathType Leaf)) {
        Write-Error "CLI binary missing: $cliBin"; exit 1
    }

    $guiBuilt = $false
    if ($WithGui) {
        if ($Backend -ne 'native') { Write-Error "-WithGui requires '-Backend native'."; exit 1 }
        $guiOut = Join-Path $repoRoot $guiDir
        if (Test-Path $guiOut) { Remove-Item -Recurse -Force $guiOut }
        $guiArgs = @('build-bin', 'src/gui.wang', '--backend', 'native', '--no-plugins')
        if ($Target -ne '') { $guiArgs += @('--target', $Target) }
        $guiArgs += @('-o', $guiOut)
        & $wang @guiArgs
        if ($LASTEXITCODE -ne 0 -and -not $isWindowsHost) {
            # Non-Windows `wang get .` does not materialize a missing typed Git cache.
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
            if (Test-Path $bootDir) { Remove-Item -Recurse -Force $bootDir }
            New-Item -ItemType Directory -Force -Path (Join-Path $bootDir 'src') | Out-Null
            @"
[package]
name = "vb-gui-bootstrap"
version = "0.1.0"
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
            & $wang @guiArgs
            if ($LASTEXITCODE -ne 0) { Write-Error "GUI build failed after dep bootstrap ($LASTEXITCODE)"; exit 1 }
        } elseif ($LASTEXITCODE -ne 0) {
            Write-Error "GUI build failed ($LASTEXITCODE)"; exit 1
        }
        $guiSrc = Join-Path $guiOut ('vbuilder' + $exeExt)
        $guiDst = Join-Path $cliOut ('vbuilder-gui' + $exeExt)
        if (-not (Test-Path -Path $guiSrc -PathType Leaf)) {
            Write-Error "GUI binary missing: $guiSrc"; exit 1
        }
        Copy-Item -Path $guiSrc -Destination $guiDst -Force
        $guiBuilt = $true
        Write-Host "GUI binary: $guiDst"
    }

    if (-not $SkipTests -and -not $isCrossTarget) {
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
        & $cliBin spec
        if ($LASTEXITCODE -ne 0) { Write-Error "smoke: vbuilder spec failed ($LASTEXITCODE)"; exit 1 }
    }

    $status = @{
        ok = $true
        binary = $cliBin
        gui = $guiBuilt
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
    Pop-Location
}
