#requires -Version 7.0
# Process-level test: a real Git commit and a loopback HTTP endpoint, no external assets.
[CmdletBinding()]
param([string]$Binary = './build/bin/vbuilder-cli')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if ($IsWindows -and !$Binary.EndsWith('.exe')) { $Binary += '.exe' }
$cli = (Resolve-Path -LiteralPath $Binary).Path
$homeDir = (New-Item -ItemType Directory -Force -Path "$root/build/test-out/motion-import/$([guid]::NewGuid().ToString('N'))").FullName
$old = @{}
function Invoke-Fixture([string[]]$Options, [int]$Status = 0, [switch]$Fail) {
    $p = [Diagnostics.ProcessStartInfo]::new()
    $p.FileName = $cli
    $p.WorkingDirectory = $root
    $p.UseShellExecute = $false
    $p.RedirectStandardOutput = $p.RedirectStandardError = $true
    $p.StandardOutputEncoding = [Text.Encoding]::UTF8
    $p.Environment['NO_PROXY'] = $p.Environment['no_proxy'] = '127.0.0.1'
    $service = $null
    if ($Status) {
        $service = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
        $service.Start(1)
        $accept = $service.AcceptTcpClientAsync()
        $Options += "http://127.0.0.1:$($service.LocalEndpoint.Port)/motions.json"
    }
    foreach ($a in (@('anim','library') + $Options + @('--json'))) { $p.ArgumentList.Add($a) }
    $proc = $null
    try {
        $proc = [Diagnostics.Process]::Start($p)
        $out = $proc.StandardOutput.ReadToEndAsync()
        $err = $proc.StandardError.ReadToEndAsync()
        if ($service) {
            if (!$accept.Wait(8000)) { throw 'No loopback HTTP request.' }
            $client = $accept.GetAwaiter().GetResult()
            try {
                $stream = $client.GetStream()
                $stream.ReadTimeout = 5000
                $reader = [IO.StreamReader]::new($stream)
                if ($reader.ReadLine() -notlike 'GET /motions.json HTTP/*') { throw 'Unexpected request.' }
                while ($reader.ReadLine()) { }
                $bytes = [IO.File]::ReadAllBytes("$root/examples/motions/motions.json")
                $head = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 $Status Fixture`r`nConnection: close`r`nContent-Type: application/json`r`nContent-Length: $($bytes.Length)`r`n`r`n")
                $stream.Write($head)
                $stream.Write($bytes)
                $stream.Flush()
            } finally { $client.Dispose() }
        }
        if (!$proc.WaitForExit(60000)) { throw 'Transfer timed out.' }
        $text = $out.GetAwaiter().GetResult()
        $row = $text | ConvertFrom-Json -Depth 128
        if (!$row -or $row.ok -eq [bool]$Fail -or ($proc.ExitCode -eq 0) -eq [bool]$Fail) {
            throw "Unexpected result ($($proc.ExitCode)): $text $($err.GetAwaiter().GetResult())"
        }
        return $row
    } finally {
        if ($service) { $service.Stop() }
        if ($proc) {
            if (!$proc.HasExited) { $proc.Kill($true) }
            $proc.Dispose()
        }
    }
}

Push-Location $root
try {
    foreach ($k in 'VBUILDER_HOME','TEMP','TMP','TMPDIR') {
        $old[$k] = [Environment]::GetEnvironmentVariable($k)
        [Environment]::SetEnvironmentVariable($k,$homeDir)
    }
    $remote = @('import','--git','.','--path','examples/motions/motions.json','--group','git_group')
    $preview = Invoke-Fixture ($remote + '--dry-run')
    if (!$preview.dry_run -or $preview.exists -or $preview.commit -ne (git rev-parse HEAD) -or
        (Test-Path -LiteralPath "$homeDir/motion-groups/git_group.json")) { throw 'Git preview changed the user store or read a different ref.' }
    $git = Invoke-Fixture ($remote + @('--ref',$preview.commit,'--sha256',$preview.source_sha256))
    $sha = (Get-FileHash -LiteralPath examples/motions/motions.json -Algorithm SHA256).Hash
    $http = Invoke-Fixture @('import','--http','--group','http_group','--sha256',$sha) 200
    if ($git.transport -ne 'git' -or $http.transport -ne 'http' -or $http.source_sha256 -ne $sha -or
        $git.group.count -ne 3 -or $http.group.count -ne 3) { throw 'Transfer integrity mismatch.' }
    $null = Invoke-Fixture @('import','--group','no_http') 404 -Fail
    $null = Invoke-Fixture @('import','--group','wrong','--sha256',('a'*64)) 200 -Fail
    $null = Invoke-Fixture @('import','--git','.','--path','does_not_exist.json') -Fail
    $found = Invoke-Fixture @('search','转身 Head.001')
    if ($found.total -ne 2 -or $found.clips.key -notcontains 'git_group/look_back' -or $found.clips.key -notcontains 'http_group/look_back' -or
        (Get-ChildItem -Force -LiteralPath "$homeDir/motion-transfer") -or
        @(Get-ChildItem -LiteralPath "$homeDir/motion-groups" -Filter '*.json').Count -ne 2) { throw 'Failed isolation or cleanup.' }
    [pscustomobject]@{ Commit=$git.commit; Matches=$found.clips.key; Root=$homeDir }
} finally {
    foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k,$old[$k]) }
    Pop-Location
}
