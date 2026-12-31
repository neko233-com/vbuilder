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
$previousWangMode = $env:CWANG
try {
$env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Application

$repoRoot = Split-Path -Parent $PSScriptRoot
$wang = & "$PSScriptRoot/resolve-wang.ps1" -WangExe $WangExe
Write-Host "Wang: $wang (application CWANG=$env:CWANG)"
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
        [version]$Matches[1] -lt [version]'1.1.0') {
        throw "Expected a global Wang release >= 1.1.0 at $wang. Found '$reported'."
    }
    if (!$env:WANG_HOME) { $env:WANG_HOME = Join-Path $repoRoot 'build/wang-home' }
    $env:WANG_HOME = [IO.Path]::GetFullPath($env:WANG_HOME, $repoRoot)
    if (!$buildGui) { & "$PSScriptRoot/resolve-packages.ps1" -WangExe $wang | Out-Null }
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
            $applicationMode=$env:CWANG
            try {
                $env:CWANG = & "$PSScriptRoot/wang-mode.ps1" -Profile Application -TestFile $tf.Name
                Write-Host "test $($tf.Name) CWANG=$env:CWANG"
                & $wang test $tf.FullName --native
            } finally { $env:CWANG=$applicationMode }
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
} finally { $env:CWANG = $previousWangMode }
