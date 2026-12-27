#requires -Version 7.0
<#
.SYNOPSIS
  Real child-process LSP stdio verification for `vbuilder lsp` (pure PowerShell 7, zero Python).
#>
[CmdletBinding()]
param(
    [string]$Binary = "",
    [string]$WangExe = "",
    [string]$InterpEntry = "",
    [string]$Label = "lsp"
)

$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)
$repoRoot = Split-Path -Parent $PSScriptRoot
if ($Binary -eq "" -and $InterpEntry -eq "") { $Binary = Join-Path $repoRoot ("build/bin/vbuilder-cli" + $(if ($IsWindows) { '.exe' } else { '' })) }

$script:passCount = 0
$script:failures = [System.Collections.Generic.List[string]]::new()
function Add-LspCheck {
    param([string]$Name, [bool]$Ok, [string]$Detail = "")
    if ($Ok) { $script:passCount++ ; Write-Host "  PASS $Name" }
    else { $script:failures.Add($Name) ; Write-Host "  FAIL $Name -- $Detail" }
}

$psi = [System.Diagnostics.ProcessStartInfo]::new()
if (-not [string]::IsNullOrWhiteSpace($InterpEntry)) {
    $psi.FileName = $WangExe
    $psi.ArgumentList.Add('run'); $psi.ArgumentList.Add($InterpEntry); $psi.ArgumentList.Add('--')
} else {
    $psi.FileName = (Resolve-Path -LiteralPath $Binary).Path
}
$psi.ArgumentList.Add('lsp'); $psi.ArgumentList.Add('--stdio')
$psi.WorkingDirectory = $repoRoot
$psi.UseShellExecute = $false
$psi.CreateNoWindow = $true
$psi.RedirectStandardInput = $true
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true

$p = [System.Diagnostics.Process]::new()
$p.StartInfo = $psi
[void]$p.Start()
$errTask = $p.StandardError.ReadToEndAsync()
$inStream = $p.StandardInput.BaseStream
$outStream = $p.StandardOutput.BaseStream

$script:buf = [System.Collections.Generic.List[byte]]::new()
$script:msgs = [System.Collections.Generic.List[object]]::new()

function Drain-Messages {
    param([int]$MinCount = 0, [int]$TimeoutMs = 8000)
    $deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMs)
    $tmp = New-Object byte[] 65536
    while ($true) {
        while ($true) {
            $all = $script:buf.ToArray()
            $txt = [System.Text.Encoding]::ASCII.GetString($all)
            $sep = $txt.IndexOf("`r`n`r`n", [StringComparison]::Ordinal)
            if ($sep -lt 0) { break }
            $m = [regex]::Match($txt.Substring(0, $sep), 'Content-Length:\s*(\d+)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            if (-not $m.Success) { $script:buf.RemoveRange(0, $sep + 4); continue }
            $len = [int]$m.Groups[1].Value
            $frameStart = $sep + 4
            if ($all.Length -lt $frameStart + $len) { break }
            $bodyBytes = New-Object byte[] $len
            [Array]::Copy($all, $frameStart, $bodyBytes, 0, $len)
            $script:buf.RemoveRange(0, $frameStart + $len)
            $body = $utf8.GetString($bodyBytes)
            $script:msgs.Add(($body | ConvertFrom-Json -Depth 60))
        }
        if ($script:msgs.Count -ge $MinCount) { return $true }
        if ([DateTime]::UtcNow -gt $deadline) { return $false }
        $cts = [System.Threading.CancellationTokenSource]::new($deadline - [DateTime]::UtcNow)
        try {
            $task = $outStream.ReadAsync($tmp, 0, $tmp.Length, $cts.Token)
            $n = $task.GetAwaiter().GetResult()
            if ($n -le 0) { return $false }
            for ($i = 0; $i -lt $n; $i++) { $script:buf.Add($tmp[$i]) }
        } catch {
            return $false
        } finally {
            $cts.Dispose()
        }
    }
}

function Send-Frame {
    param([hashtable]$Obj, [int]$FragmentSize = 7)
    $json = $Obj | ConvertTo-Json -Depth 60 -Compress
    $body = $utf8.GetBytes($json)
    $hdr = $utf8.GetBytes("Content-Length: $($body.Length)`r`n`r`n")
    $inStream.Write($hdr, 0, $hdr.Length)
    $inStream.Flush()
    if ($FragmentSize -le 1) {
        $inStream.Write($body, 0, $body.Length)
        $inStream.Flush()
    } else {
        for ($off = 0; $off -lt $body.Length; $off += $FragmentSize) {
            $n = [Math]::Min($FragmentSize, $body.Length - $off)
            $inStream.Write($body, $off, $n)
            $inStream.Flush()
            Start-Sleep -Milliseconds 1
        }
    }
}

function Invoke-LspExchange {
    param([hashtable]$Obj, [bool]$WaitResponse = $true, [int]$FragmentSize = 7)
    $before = $script:msgs.Count
    Send-Frame $Obj -FragmentSize $FragmentSize
    if ($WaitResponse) {
        [void](Drain-Messages -MinCount ($before + 1) -TimeoutMs 15000)
        $added = @()
        for ($i = $before; $i -lt $script:msgs.Count; $i++) { $added += $script:msgs[$i] }
        return ,$added
    }
    return @()
}

try {
    $uri = "file:///lsp-test.vbuilder"
    $r = Invoke-LspExchange @{ jsonrpc = '2.0'; id = 1; method = 'initialize'; params = @{ processId = $PID; capabilities = @{} } }
    $initMsg = $r | Where-Object { $_.id -eq 1 } | Select-Object -First 1
    Add-LspCheck 'LSP initialize responds with vbuilder-lsp capabilities' ($null -ne $initMsg -and $null -ne $initMsg.result.capabilities) ($r | ConvertTo-Json -Compress -Depth 10)
    Send-Frame @{ jsonrpc = '2.0'; method = 'initialized'; params = @{} } -FragmentSize 0

    $cleanText = "let b = box(10, 20, 5)`npart `"底座`" = b |> material(`"steel`")"
    $o = Invoke-LspExchange @{ jsonrpc = '2.0'; method = 'textDocument/didOpen'; params = @{ textDocument = @{ uri = $uri; languageId = 'vbuilder-pipe'; version = 1; text = $cleanText } } }
    $pub = $o | Where-Object { $_.method -eq 'textDocument/publishDiagnostics' } | Select-Object -Last 1
    Add-LspCheck 'LSP didOpen clean doc publishes 0 diagnostics (Chinese label)' ($null -ne $pub -and @($pub.params.diagnostics).Count -eq 0) ($pub | ConvertTo-Json -Compress -Depth 10)

    $r = Invoke-LspExchange @{ jsonrpc = '2.0'; id = 2; method = 'textDocument/documentSymbol'; params = @{ textDocument = @{ uri = $uri } } }
    $symMsg = $r | Where-Object { $_.id -eq 2 } | Select-Object -Last 1
    $symNames = @($symMsg.result | ForEach-Object { $_.name }) -join ','
    Add-LspCheck 'LSP documentSymbol returns b + Chinese part' ($symNames -match 'b' -and $symNames -match '底座') ($symMsg | ConvertTo-Json -Compress -Depth 10)

    $r = Invoke-LspExchange @{ jsonrpc = '2.0'; id = 3; method = 'textDocument/hover'; params = @{ textDocument = @{ uri = $uri }; position = @{ line = 0; character = 9 } } }
    $hovMsg = $r | Where-Object { $_.id -eq 3 } | Select-Object -Last 1
    Add-LspCheck 'LSP hover on box returns documentation' ($null -ne $hovMsg -and ($hovMsg.result | ConvertTo-Json -Compress -Depth 10) -match 'box') ($hovMsg | ConvertTo-Json -Compress -Depth 10)

    $r = Invoke-LspExchange @{ jsonrpc = '2.0'; id = 4; method = 'textDocument/completion'; params = @{ textDocument = @{ uri = $uri }; position = @{ line = 0; character = 2 } } }
    $cmMsg = $r | Where-Object { $_.id -eq 4 } | Select-Object -Last 1
    Add-LspCheck 'LSP completion returns non-empty items' ($null -ne $cmMsg -and ($cmMsg.result | ConvertTo-Json -Compress -Depth 10).Length -gt 50) ''

    $r = Invoke-LspExchange @{ jsonrpc = '2.0'; id = 5; method = 'textDocument/definition'; params = @{ textDocument = @{ uri = $uri }; position = @{ line = 1; character = 12 } } }
    $defMsg = $r | Where-Object { $_.id -eq 5 } | Select-Object -Last 1
    Add-LspCheck 'LSP definition returns location for local variable b' ($null -ne $defMsg -and $null -ne $defMsg.result -and $defMsg.result.range.start.line -eq 0) ($defMsg | ConvertTo-Json -Compress -Depth 10)

    $r = Invoke-LspExchange @{ jsonrpc = '2.0'; id = 6; method = 'textDocument/formatting'; params = @{ textDocument = @{ uri = $uri }; options = @{ tabSize = 2; insertSpaces = $true } } }
    $fmtMsg = $r | Where-Object { $_.id -eq 6 } | Select-Object -Last 1
    Add-LspCheck 'LSP formatting returns TextEdit with newText' ($null -ne $fmtMsg -and @($fmtMsg.result).Count -ge 1 -and $fmtMsg.result[0].newText -match 'box') ($fmtMsg | ConvertTo-Json -Compress -Depth 10)

    $errText = "let b = box(10, 20, 5)`nlet bad = box(`n"
    $c = Invoke-LspExchange @{ jsonrpc = '2.0'; method = 'textDocument/didChange'; params = @{ textDocument = @{ uri = $uri; version = 2 }; contentChanges = @(@{ text = $errText }) } }
    $pubErr = $c | Where-Object { $_.method -eq 'textDocument/publishDiagnostics' } | Select-Object -Last 1
    $errCount = if ($null -ne $pubErr) { @($pubErr.params.diagnostics).Count } else { -1 }
    Add-LspCheck 'LSP didChange with syntax error publishes severity-1 diagnostics' ($errCount -ge 1 -and $pubErr.params.diagnostics[0].severity -eq 1) ($pubErr | ConvertTo-Json -Compress -Depth 10)

    $r = Invoke-LspExchange @{ jsonrpc = '2.0'; id = 7; method = 'shutdown'; params = $null } -FragmentSize 0
    $sdMsg = $r | Where-Object { $_.id -eq 7 } | Select-Object -Last 1
    Add-LspCheck 'LSP shutdown returns response for id 7' ($null -ne $sdMsg) ($r | ConvertTo-Json -Compress)
    Send-Frame @{ jsonrpc = '2.0'; method = 'exit' } -FragmentSize 0
    $exited = $p.WaitForExit(10000)
    Add-LspCheck 'LSP exit after shutdown exits 0' ($exited -and $p.ExitCode -eq 0) "exited=$exited exitCode=$(if ($exited) { $p.ExitCode } else { -1 })"
} finally {
    if (-not $p.HasExited) { try { $p.Kill($true) } catch {} }
    $errTxt = ""
    try { $errTxt = $errTask.GetAwaiter().GetResult() } catch {}
    if ($script:failures.Count -gt 0 -and $errTxt) { Write-Host "STDERR: $errTxt" }
    $p.Dispose()
}

$ok = ($script:failures.Count -eq 0)
$summary = [ordered]@{ ok = $ok; suite = 'vbuilder-lsp-stdio'; label = $Label; passed = $script:passCount; failed = $script:failures.Count; failures = @($script:failures) }
Write-Host ("LSP-RESULT " + ($summary | ConvertTo-Json -Compress))
exit $(if ($ok) { 0 } else { 1 })
