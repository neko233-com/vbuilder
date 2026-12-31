#requires -Version 7.0
<#
.SYNOPSIS
  Check the native PDF reader and the read-only MCP agent with a local PDF.
.DESCRIPTION
  Supply a PDF containing selectable Chinese text. The test derives its query
  from the input and keeps its PNG under a new build/ directory. No PDF or
  extracted text is copied to the repository sources or printed to the log.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PdfFile,
    [string]$Binary,
    [string]$Pdfium = $env:WANG_PDFIUM
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path -Parent $PSScriptRoot
if (!(($IsMacOS -and [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'Arm64') -or
      ($IsWindows -and [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'X64'))) {
    throw 'Use macOS arm64 or Windows x64.'
}
if (!$Binary) {
    $Binary = Join-Path $root 'build/bin/vbuilder-cli'
    if ($IsWindows) { $Binary += '.exe' }
}
if (!$Pdfium) { throw 'Provide -Pdfium or set WANG_PDFIUM.' }
$Binary = (Resolve-Path -LiteralPath $Binary).Path
$PdfFile = (Resolve-Path -LiteralPath $PdfFile).Path
$Pdfium = (Resolve-Path -LiteralPath $Pdfium).Path
$work = New-Item -ItemType Directory -Path (Join-Path $root ('build/pdf-test-' + [guid]::NewGuid().ToString('N')))
$original = $env:WANG_PDFIUM
$script:passed = 0

function Confirm-PdfCheck([bool]$Condition, [string]$Label) {
    if (!$Condition) { throw "PDF check failed ($Label)" }
    $script:passed++
}

function Invoke-PdfCheck([string[]]$Options, [string]$ExpectedError = '') {
    $raw = & $Binary agent pdf $PdfFile @Options --json
    $status = $LASTEXITCODE
    $reply = $raw | ConvertFrom-Json
    if ($ExpectedError) {
        Confirm-PdfCheck ($status -ne 0 -and $reply.ok -eq $false -and $reply.code -ceq $ExpectedError) "CLI error $ExpectedError"
        return $reply
    }
    Confirm-PdfCheck ($status -eq 0 -and $reply.ok -and $reply.result.ok -and $reply.result.schema -ceq 'wang.pdf/1') 'CLI success'
    return $reply.result
}

function Invoke-PdfRpc([string]$Method, [hashtable]$Parameters) {
    $request = @{ jsonrpc = '2.0'; id = 1; method = $Method; params = $Parameters }
    $raw = $request | ConvertTo-Json -Depth 8 -Compress -EscapeHandling EscapeNonAscii | & $Binary mcp --stdio
    $status = $LASTEXITCODE
    $reply = $raw | ConvertFrom-Json
    Confirm-PdfCheck ($status -eq 0 -and $reply.id -eq 1 -and $null -ne $reply.result) "RPC $Method"
    return $reply.result
}

try {
    $env:WANG_PDFIUM = $Pdfium
    $spec = & $Binary agent spec --json | ConvertFrom-Json
    $pdf = $spec.result.requests.pdf
    Confirm-PdfCheck ($pdf.examples[0].path -clike '*.pdf' -and $pdf.examples[0].action -ceq 'pdf') 'PDF example'
    Confirm-PdfCheck ($spec.ok -and $pdf.effect -ceq 'read_or_new_png' -and $pdf.mcp -ceq 'read') 'agent spec'
    $tools = Invoke-PdfRpc 'tools/list' @{}
    $agent = $tools.tools | Where-Object name -eq 'agent'
    $fields = $agent.inputSchema.properties
    Confirm-PdfCheck ('pdf' -cin $fields.action.enum -and !$fields.out -and $fields.boxes.type -ceq 'boolean') 'MCP schema'

    $first = Invoke-PdfCheck @()
    $count = $first.page_count
    Confirm-PdfCheck ($count -gt 0 -and $first.first -eq 1 -and $first.last -eq 1 -and $first.pages.Count -eq 1) 'default page'
    $last = Invoke-PdfCheck @('--first', $count, '--last', '0')
    Confirm-PdfCheck ($last.pages.Count -eq 1 -and $last.pages[0].page -eq $count -and $last.last -eq $count) 'last=0'
    $sample = $null
    for ($start = 1; $start -le $count; $start += 32) {
        $stop = [Math]::Min([int]$count, $start + 31)
        $range = Invoke-PdfCheck @('--first', $start, '--last', $stop)
        Confirm-PdfCheck ($range.pages.Count -eq ($stop - $start + 1) -and
            $range.pages[0].page -eq $start -and $range.pages[-1].page -eq $stop) 'inclusive page range'
        foreach ($page in $range.pages) {
            if ($page.characters -le 25000 -and $page.text -cmatch '[\u3400-\u9fff]{1,4}') {
                $sample = $page
                $term = $Matches[0]
                break
            }
        }
        if ($sample) { break }
    }
    if (!$sample) { throw 'Use a PDF with selectable Chinese text on a page of at most 25,000 characters.' }
    $found = Invoke-PdfCheck @('--first', $start, '--last', $stop, '--query', $term)
    $expected = @($range.pages | Where-Object { $_.text.Contains($term) })
    Confirm-PdfCheck ($found.matched_pages -eq $expected.Count -and
        ($found.pages.page -join ',') -ceq ($expected.page -join ',')) 'literal Chinese page matches'
    $number = $sample.page
    $boxes = Invoke-PdfCheck @('--first', $number, '--boxes')
    $row = $boxes.pages[0]
    Confirm-PdfCheck ($row.page -eq $number -and $row.text -ceq $sample.text -and
        $row.glyphs.Count -eq $sample.characters -and $row.width_pt -gt 0 -and $row.height_pt -gt 0) 'glyph count and dimensions'
    $decoded = [Text.StringBuilder]::new()
    $bounded = 0
    foreach ($g in $row.glyphs) {
        [void]$decoded.Append([char]::ConvertFromUtf32([int]$g[0]))
        if ($g.Count -eq 5 -and $g[1] -lt $g[3] -and $g[2] -lt $g[4]) { $bounded++ }
    }
    Confirm-PdfCheck ($bounded -gt 0 -and $decoded.ToString() -ceq $sample.text) 'glyph text round trip and nonempty bounds'
    $out = Join-Path $work.FullName 'page.png'
    $render = @('--first', $number, '--width', '480', '-o', $out)
    $image = (Invoke-PdfCheck $render).pages[0]
    $bytes = [IO.File]::ReadAllBytes($out)
    $height = [Math]::Round(480 * $row.height_pt / $row.width_pt)
    Confirm-PdfCheck ($image.width_px -eq 480 -and [Math]::Abs($image.height_px - $height) -le 1 -and
        [BitConverter]::ToString($bytes,0,8) -ceq '89-50-4E-47-0D-0A-1A-0A' -and
        [Buffers.Binary.BinaryPrimitives]::ReadInt32BigEndian([byte[]]$bytes[16..19]) -eq $image.width_px -and
        [Buffers.Binary.BinaryPrimitives]::ReadInt32BigEndian([byte[]]$bytes[20..23]) -eq $image.height_px) 'PNG header and aspect ratio'
    $digest = (Get-FileHash -LiteralPath $out).Hash
    $null = Invoke-PdfCheck $render 'E_PDF'
    Confirm-PdfCheck ((Get-FileHash -LiteralPath $out).Hash -ceq $digest) 'existing PNG preserved'
    $null = Invoke-PdfCheck @('--first', '0') 'E_USAGE'
    $null = Invoke-PdfCheck @('--first', ($count + 1)) 'E_PDF'
    $null = Invoke-PdfCheck @('--first', '2', '--last', '1') 'E_PDF'
    $null = Invoke-PdfCheck @('--width', '480') 'E_USAGE'

    $params = @{name = 'agent'; arguments = @{action = 'pdf'; path = $PdfFile; first = $number; boxes = $true}}
    $response = Invoke-PdfRpc 'tools/call' $params
    $body = $response.content[0].text | ConvertFrom-Json
    Confirm-PdfCheck (!$response.isError -and $body.ok -and
        ($body.result | ConvertTo-Json -Depth 10 -Compress) -ceq ($boxes | ConvertTo-Json -Depth 10 -Compress)) 'MCP and CLI page agreement'
    $params.arguments.out = Join-Path $work.FullName 'denied.png'
    $denied = Invoke-PdfRpc 'tools/call' $params
    $reason = $denied.content[0].text | ConvertFrom-Json
    Confirm-PdfCheck ($denied.isError -and $reason.code -ceq 'E_READ_ONLY' -and
        !(Test-Path -LiteralPath $params.arguments.out)) 'MCP rejects writes'
    $env:WANG_PDFIUM = $null
    $missing = Invoke-PdfCheck @() 'E_PDF'
    Confirm-PdfCheck ($missing.message.Contains('WANG_PDFIUM')) 'provider diagnostic'
    Write-Output "agent pdf passed $script:passed checks, $count pages, $($work.Name)"
} finally {
    $env:WANG_PDFIUM = $original
}
