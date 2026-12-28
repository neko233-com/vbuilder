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
function Invoke-Fixture([string[]]$Options, [int]$Status = 0, [switch]$Fail, [string]$Body = 'examples/motions/motions.json') {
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
        $file = [IO.Path]::GetFileName($Body)
        $Options += "http://127.0.0.1:$($service.LocalEndpoint.Port)/$file"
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
                if ($reader.ReadLine() -notlike "GET /$file HTTP/*") { throw 'Unexpected request.' }
                while ($reader.ReadLine()) { }
                $bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Body).Path)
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
    # A repository without a root manifest. Use an independent index so staged changes
    # in vbuilder itself and the caller's autocrlf preference cannot affect the receipt.
    $repo = (New-Item -ItemType Directory -Path "$homeDir/captures").FullName
    Copy-Item -LiteralPath "$root/examples/motions/capture" -Destination "$repo/moves" -Recurse
    Copy-Item -LiteralPath "$root/examples/motions/gestures.gltf" -Destination "$repo/gestures.gltf"
    $glb = "$repo/travel.glb"
    & $cli anim bake examples/characters/human_180.vbuilder --anim walk,run -o $glb --json | Out-Null
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $glb)) { throw 'Failed to bake the two-action GLB.' }
    $cfg = @('-C',$repo,'-c','core.hooksPath=no-hooks','-c','core.autocrlf=false','-c','core.fsmonitor=false')
    git @cfg init --quiet --template= .
    if ($LASTEXITCODE) { throw 'Failed to initialize the motion fixture.' }
    git @cfg add -- moves travel.glb gestures.gltf
    if ($LASTEXITCODE) { throw 'Failed to stage motion fixtures.' }
    git @cfg -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false commit -q -m 'Motion samples'
    if ($LASTEXITCODE) { throw 'Failed to commit motion fixtures.' }
    $local = Invoke-Fixture @('import',"$repo/moves",'--dry-run')
    $entire = Invoke-Fixture @('import','--git',$repo,'--dry-run')
    if ($entire.sources[0].path -ne 'moves/greetings/bow.bvh' -or $entire.group.count -ne 2 -or
        $local.sources[1].id -ne 'wave' -or $entire.source_sha256 -eq $local.source_sha256) { throw 'Git folder discovery failed.' }
    $set = @('import','--git',$repo,'--ref',$entire.commit,'--path','moves/','--group','team')
    $null = Invoke-Fixture ($set + @('--sha256',$entire.source_sha256)) -Fail
    $batch = Invoke-Fixture ($set + @('--sha256',$local.source_sha256))
    $group = Invoke-Fixture @('search','--group','team')
    if ($batch.source_format -ne 'bvh-folder' -or $batch.sources[0].path -ne 'greetings/bow.bvh' -or
        $batch.sources[0].sha256 -ne (Get-FileHash "$repo/moves/greetings/bow.bvh").Hash -or
        $batch.sources[1].sha256 -ne (Get-FileHash "$repo/moves/wave.bvh").Hash -or
        $group.clips.key -notcontains 'team/wave' -or $group.total -ne 2 -or
        (Get-ChildItem -Force -LiteralPath "$homeDir/motion-transfer")) { throw 'Batch import or transfer cleanup mismatch.' }
    $digest = (Get-FileHash -LiteralPath $glb).Hash
    $skinned = Invoke-Fixture @('import','--git',$repo,'--ref',$entire.commit,'--path','travel.glb','--group','skin','--sha256',$digest)
    $remoteSkin = Invoke-Fixture @('import','--http','--group','ride','--sha256',$digest) 200 -Body $glb
    $nodeOnly = Invoke-Fixture @('import','--git',$repo,'--path','gestures.gltf','--group','acting','--fps','48')
    $null = Invoke-Fixture @('import','--http','--group','http_fail') 404 -Body $glb -Fail
    $null = Invoke-Fixture @('import','--group','wrong_pin','--sha256',('0'*64)) 200 -Body $glb -Fail
    $walk = Invoke-Fixture @('search','glTF walk')
    if ($skinned.source_format -ne 'glb' -or $skinned.group.count -ne 2 -or $remoteSkin.source_sha256 -ne $digest -or
        $walk.clips.key -notcontains 'skin/walk' -or $walk.clips.key -notcontains 'ride/walk' -or
        $nodeOnly.source_format -ne 'gltf' -or $nodeOnly.group.count -ne 3 -or $nodeOnly.sources[1].fps -ne 48 -or
        (Get-ChildItem -Force -LiteralPath "$homeDir/motion-transfer")) { throw 'Binary blob, action search or transfer cleanup mismatch.' }
    [pscustomobject]@{ Commit=$git.commit; Matches=$found.clips.key; Batch=$group.clips.key; GLB=$walk.clips.key; Root=$homeDir }
} finally {
    foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k,$old[$k]) }
    Pop-Location
}
