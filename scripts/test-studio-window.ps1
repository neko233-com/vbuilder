#requires -Version 7.0
# Opt in explicitly: this creates real native windows. No external assets or engines.
[CmdletBinding()]
param(
    [string]$WangExe = '',
    [ValidateSet('layout','hover','dock','rig','edit','library','settings','uv','action','value','save','project','project-open','pose','ik','graph','dope','strips','sources','mask','baked','onion','groups','group-import','group-preview','group-save','group-git','creatures','creature-orbit','group-gltf-form','group-gltf','group-gltf-edit','group-folder','group-git-folder','group-filter','group-bvh','group-http','group-cancel','group-wait','map','map-assign','map-save','map-edit','animal-spider','animal-scorpion','animal-shark','animal-koi','animal-manta','animal-orca','animal-eagle','animal-owl','animal-parrot','animal-raven','stag','foxtrot','horse','cat','tiger','snake','dragon','dragon-edit','dragon-open','wind','wind-progress','braid','gust','dynamics-edit','dynamics-save','dynamics-source')][string[]]$Scene = @('uv','action','save'),
    [ValidateSet('zh-CN','en')][string]$Language = 'zh-CN',
    [switch]$SkipBuild
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -and !$IsMacOS) { throw 'Use Windows x64 or macOS arm64.' }
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root 'build/test-out/studio-window'
$ext = if ($IsWindows) { '.exe' } else { '' }
$old = @{}
Push-Location $root
try {
    foreach ($k in 'VBUILDER_HOME','TEMP','TMP','TMPDIR','WANG_HOME') {
        $old[$k] = [Environment]::GetEnvironmentVariable($k)
    }
    $null = New-Item -ItemType Directory -Force -Path "$out/settings","$out/tmp"
    $env:VBUILDER_HOME = "$out/settings"
    $env:TEMP = $env:TMP = $env:TMPDIR = "$out/tmp"
    if (!$env:WANG_HOME) { $env:WANG_HOME = Join-Path $root 'build/wang-home' }
    if (!$SkipBuild) {
        if (!$WangExe) { $WangExe = $env:WANG_EXE }
        if (!$WangExe -and $IsWindows) { $WangExe = [Environment]::GetEnvironmentVariable('WANG_EXE','User') }
        if (!$WangExe) { $WangExe = "../wang/target/release/wang$ext" }
        $compiler = (Resolve-Path -LiteralPath $WangExe).Path
        $opts = @('build-bin','scripts/studio-window.wang','--backend','native','--no-plugins','-o','build/test-out/studio-window/bin')
        if ($IsWindows) { $opts += @('--mode','app') }
        & $compiler @opts
        if ($LASTEXITCODE) { throw 'Window harness build failed.' }
    }
    $binary = (Resolve-Path -LiteralPath "$out/bin/vbuilder$ext").Path
    foreach ($item in $Scene) {
        $base = Join-Path $out "$item-$Language"
        # A GUI-subsystem executable has no attached console on Windows.
        $info = [Diagnostics.ProcessStartInfo]::new()
        $info.FileName = $binary
        $info.WorkingDirectory = $root
        $info.UseShellExecute = $false
        $info.RedirectStandardOutput = $info.RedirectStandardError = $true
        $info.ArgumentList.Add($item)
        $info.ArgumentList.Add($Language)
        $process = $null
        $server = $null
        try {
            if ($item -in 'group-http','group-wait','group-cancel','group-bvh') {
                $server = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
                $server.Start(1)
                $accept = $server.AcceptTcpClientAsync()
                $info.Environment['VBUILDER_TEST_PORT'] = $server.LocalEndpoint.Port.ToString()
                $info.Environment['NO_PROXY'] = $info.Environment['no_proxy'] = '127.0.0.1'
            }
            $process = [Diagnostics.Process]::Start($info)
            $stderr = $process.StandardError.ReadToEndAsync()
            $prefix = ''
            if ($server) {
                $signal = $process.StandardOutput.ReadLineAsync()
                if (!$accept.Wait(10000)) { throw 'No preview request on the loopback port.' }
                $client = $accept.GetAwaiter().GetResult()
                try {
                    $stream = $client.GetStream()
                    $stream.ReadTimeout = 5000
                    $reader = [IO.StreamReader]::new($stream)
                    $file = if ($item -eq 'group-bvh') { 'wave.bvh' } else { 'motions.json' }
                    if ($reader.ReadLine() -notlike "GET /$file HTTP/*") { throw 'Unexpected motion request.' }
                    while ($reader.ReadLine()) {}
                    if (!$signal.Wait(15000)) { throw 'The editor blocked waiting for HTTP.' }
                    $line = $signal.GetAwaiter().GetResult()
                    if ($item -eq 'group-wait') {
                        $prefix = $line
                        if ('Stop transfer' -notin ($prefix | ConvertFrom-Json -Depth 96).ui_map.targets.id) {
                            throw 'No active cancel button while the server withheld the response.'
                        }
                    } elseif ($line -ne 'ready for response') { throw "Preview failed: $line" }
                    $source = if ($item -eq 'group-bvh') { 'capture/wave.bvh' } else { 'motions.json' }
                    $bytes = [IO.File]::ReadAllBytes("$root/examples/motions/$source")
                    $head = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nConnection: close`r`nContent-Length: $($bytes.Length)`r`n`r`n")
                    $stream.Write($head)
                    $stream.Write($bytes)
                    $stream.Flush()
                } finally { $client.Dispose() }
            }
            $stdout = $process.StandardOutput.ReadToEndAsync()
            if (!$process.WaitForExit(90000)) { $process.Kill($true); throw "Capture timed out: $item" }
            $raw = $prefix + $stdout.GetAwaiter().GetResult()
            if ($process.ExitCode -ne 0 -or !$raw) { throw "$item failed ($($process.ExitCode)): $raw $($stderr.GetAwaiter().GetResult())" }
        } finally {
            if ($server) { $server.Stop() }
            if ($process) {
                if (!$process.HasExited) { $process.Kill($true) }
                $process.Dispose()
            }
        }
        $receipt = $raw | ConvertFrom-Json -Depth 96
        if (!$receipt.ok -or $receipt.language -ne $Language -or !$receipt.ui_map.targets.Count -or
            !(Test-Path -LiteralPath "$base.bmp") -or (Get-Item -LiteralPath "$base.bmp").Length -lt 1024) {
            throw "$item produced no verifiable capture."
        }
        if ($item -eq 'action' -and ($receipt.clip -ne 'custom_walk_edit' -or $receipt.frame -ne 10)) {
            throw 'Action frame changed before capture.'
        }
        $raw | Set-Content -LiteralPath "$base.json" -Encoding utf8
        [pscustomobject]@{
            Scene = $item; Window = $receipt.backend; Viewport = $receipt.viewport_gpu.backend
            Targets = $receipt.ui_map.targets.Count; Capture = "$base.bmp"
        }
    }
} finally {
    foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k,$old[$k]) }
    Pop-Location
}
