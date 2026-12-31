#requires -Version 7.0
# Run at the repository root. Supply the authorized master, a printed supplement
# and its HTML containing one <section id='Xnn'>...<h1>title</h1> per page.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Master,
    [Parameter(Mandatory)][string]$Supplement,
    [Parameter(Mandatory)][string]$Html,
    [Parameter(Mandatory)][ValidatePattern('^build/[\w-]+$')][string]$Output,
    [string]$Qpdf='qpdf',
    [string]$Binary='build/bin/vbuilder-cli'
)
$ErrorActionPreference='Stop'
$Qpdf=(Get-Command $Qpdf -CommandType Application).Source
if ($IsWindows -and $Binary -eq 'build/bin/vbuilder-cli') { $Binary+='.exe' }
$Binary=(Resolve-Path -LiteralPath $Binary).Path
$Master=(Resolve-Path -LiteralPath $Master).Path
$Supplement=(Resolve-Path -LiteralPath $Supplement).Path
$hash=(Get-FileHash -LiteralPath $Master).Hash
if ($hash -ne 'a6a6413fe6e32dae85e2abcc2d560603d5052ee4238107c8e8aecb3a77787619') { throw 'Unexpected master edition' }
if (!$env:WANG_PDFIUM) { throw 'Set WANG_PDFIUM to the trusted provider path' }
function Invoke-BookTool {
    & $Qpdf @args
    if ($LASTEXITCODE) { throw "qpdf failed ($LASTEXITCODE)" }
}
function Read-BookPages($File) {
    $doc=& $Binary agent pdf $File --last 0 --json | ConvertFrom-Json
    if ($LASTEXITCODE -or !$doc.result.ok) { throw "agent pdf failed for $File" }
    $doc.result.pages
}
$base=@(Read-BookPages $Master)
$extra=@(Read-BookPages $Supplement)
$outline=(Invoke-BookTool --json --json-key=outlines $Master | ConvertFrom-Json).outlines
if ($base.Count -ne 129 -or $outline.Count -ne $base.Count) { throw 'Unexpected outline' }
$plan=@{}
$ids=@{}
$i=0
foreach ($m in [regex]::Matches((Get-Content -LiteralPath $Html -Raw),"(?s)<section id='(X([0-9]+)[A-Z]?)'>.*?<h1>([^<]+)</h1>")) {
    $after=[int]$m.Groups[2].Value
    $id=$m.Groups[1].Value
    if ($after -lt 1 -or $after -gt $base.Count -or $ids.ContainsKey($id)) { throw "Invalid section $id" }
    $ids[$id]=$true
    $i++
    $plan[$after]+=,@{id=$id;title=[Net.WebUtility]::HtmlDecode($m.Groups[3].Value);insert=$i}
}
if (!$i -or $i -ne $extra.Count) { throw "Expected one page per section. HTML $i, PDF $($extra.Count)" }
$null=New-Item -Type Directory -Path $Output
$raw="$Output/raw.pdf"
$file="$Output/Nyxie-Plus.pdf"
$commands=@($Master,'--pages')
$labels=@('--set-page-labels','1:D/1')
$map=@()
$start=1
for ($n=1;$n -le $base.Count;$n++) {
    $map+=[ordered]@{page=$map.Count+1;original=$n;id=('N{0:D3}' -f $n);title=$outline[$n-1].title}
    if (!$plan[$n]) { continue }
    $commands+=@('.',"$start-$n")
    foreach ($entry in $plan[$n]) {
        $commands+=@($Supplement,"$($entry.insert)")
        $labels+="$($map.Count+1)://$($entry.id)"
        $map+=[ordered]@{page=$map.Count+1;original=0;id=$entry.id;title=$entry.title;after=$n;insert=$entry.insert}
    }
    $start=$n+1
    if ($start -le $base.Count) { $labels+="$($map.Count+1):D/$start" }
}
if ($start -le $base.Count) { $commands+=@('.',"$start-z") }
$commands+=@('--')+$labels+@('--',$raw)
Invoke-BookTool @commands
# qpdf keeps the primary document catalog. Restore named insert links and
# add child bookmarks without changing the original destinations or page streams.
$doc=Invoke-BookTool --json --json-key=pages --json-key=outlines $raw | ConvertFrom-Json
$refs=@('trailer')+$doc.outlines.object
$select=@($refs | ForEach-Object { '--json-object='+($_ -split ' ')[0] })
$trailer=Invoke-BookTool --json --json-key=qpdf --json-object=trailer $raw | ConvertFrom-Json
$root=$trailer.qpdf[1].trailer.value.'/Root'
$select+='--json-object='+($root -split ' ')[0]
$patch=Invoke-BookTool --json --json-key=qpdf @select $raw | ConvertFrom-Json -AsHashtable
$objs=$patch.qpdf[1]
$catalog=$objs["obj:$root"].value
$objs.Remove('trailer')
if ($catalog.ContainsKey('/Dests')) { throw 'Master already has named destinations' }
$catalog['/Dests']=@{}
$next=[int]$patch.qpdf[0].maxobjectid+1
foreach ($row in $map) {
    if ($row.original) { continue }
    $dest=@($doc.pages[$row.page-1].object,'/Fit')
    $catalog['/Dests']['/'+$row.id]=$dest
    $parent=$doc.outlines[$row.after-1].object
    $node=$objs["obj:$parent"].value
    $key="$next 0 R"
    $next++
    $child=@{'/Title'="u:$($row.id)  $($row.title)";'/Parent'=$parent;'/Dest'=$dest}
    if ($node['/Last']) {
        $prev=$node['/Last']
        $child['/Prev']=$prev
        $objs["obj:$prev"].value['/Next']=$key
    } else { $node['/First']=$key }
    $node['/Last']=$key
    $node['/Count']=[int]$node['/Count']-1
    $objs["obj:$key"]=@{value=$child}
}
$patch | ConvertTo-Json -Depth 40 -Compress | Set-Content "$Output/links.json" -Encoding utf8NoBOM
Invoke-BookTool $raw "--update-from-json=$Output/links.json" $file
Invoke-BookTool --check $file
$final=Invoke-BookTool --json --json-key=pages --json-key=outlines $file | ConvertFrom-Json
$all=@(Read-BookPages $file)
if ($all.Count -ne $map.Count -or $final.outlines.Count -ne $base.Count) { throw 'Page or outline count changed' }
$names=(Invoke-BookTool --json --json-key=qpdf "--json-object=$(($root -split ' ')[0])" $file | ConvertFrom-Json -AsHashtable).qpdf[1]["obj:$root"].value['/Dests']
$lines=foreach ($row in $map) {
    $p=$all[$row.page-1]
    if ($row.original) {
        $ref=$base[$row.original-1]
        $bookmark=$final.outlines[$row.original-1]
    } else {
        $ref=$extra[$row.insert-1]
        $bookmark=@($final.outlines[$row.after-1].kids | Where-Object { $_.title.StartsWith($row.id+'  ') })
        if ($bookmark.Count -ne 1 -or $names['/'+$row.id][0] -ne $final.pages[$row.page-1].object) { throw "Missing destination $($row.id)" }
    }
    if ($bookmark.destpageposfrom1 -ne $row.page -or !$ref.text.Equals($p.text)) { throw "Page mismatch $($row.id)" }
    [ordered]@{id=$row.id;page=$row.page;original=$row.original;title=$row.title;text=$p.text} | ConvertTo-Json -Compress
}
$lines | Set-Content "$Output/index.jsonl" -Encoding utf8NoBOM
[ordered]@{schema='vbuilder.pdf-index/1';pdf='Nyxie-Plus.pdf';sha256=(Get-FileHash $file).Hash.ToLowerInvariant()
    original_sha256=$hash.ToLowerInvariant();pages=$map} | ConvertTo-Json -Depth 6 | Set-Content "$Output/index.json" -Encoding utf8NoBOM
Remove-Item -LiteralPath "$Output/links.json",$raw
"Verified $($base.Count) original pages and $($extra.Count) inserts in $file"
