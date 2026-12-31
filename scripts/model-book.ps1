#requires -Version 7.0
[CmdletBinding(DefaultParameterSetName='Collection')]
param(
    [Parameter(ParameterSetName='Collection')][string]$Collection='examples/model-book.json',
    [Parameter(ParameterSetName='Single',Mandatory)][string]$Scene,
    [Parameter(ParameterSetName='Single')][string]$Name='自定义模型',
    [Parameter(ParameterSetName='Single')][string]$Type='general',
    [Parameter(ParameterSetName='Single')][string]$Brief='先核对主轮廓和比例，再按部件编号逐项修订。',
    [Parameter(ParameterSetName='Single')][ValidateSet('cel','material')][string]$Look='material',
    [ValidateSet('5','7','9')][string]$Views='9',
    [string]$Output=('build/model-book-'+[guid]::NewGuid().ToString('N')),
    [string]$Binary='build/bin/vbuilder-cli',
    [string]$WangExe=$env:WANG_EXE,
    [string]$Browser
)
$ErrorActionPreference='Stop'
$old=$env:CWANG
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $arch=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture
    if (!(($IsMacOS -and $arch -eq 'Arm64') -or ($IsWindows -and $arch -eq 'X64'))) { throw 'Use macOS arm64 or Windows x64' }
    $env:CWANG=& ./scripts/wang-mode.ps1 -Profile Application
    $w=& ./scripts/resolve-wang.ps1 -WangExe $WangExe
    if ($IsWindows -and !$Binary.EndsWith('.exe')) { $Binary+='.exe' }
    $cli=(Resolve-Path -LiteralPath $Binary).Path
    if ($Output -cnotmatch '^build/[A-Za-z0-9_-]+$' -or (Test-Path -LiteralPath $Output)) { throw 'Choose a new build/name directory' }
    if ($PSCmdlet.ParameterSetName -eq 'Single') {
        $jobs=@([ordered]@{scene=$Scene;name=$Name;type=$Type;brief=$Brief;look=$Look})
    } else { $jobs=@(Get-Content -Raw -LiteralPath $Collection | ConvertFrom-Json) }
    if (!$jobs.Count) { throw 'No models supplied' }
    # Native GPU viewport uses Ptr.CallI32 on Wang 1.1.0.
    $tool='build/book-tool-'+[guid]::NewGuid().ToString('N')
    Write-Host "BookViews CWANG=$env:CWANG"
    & $w check scripts/BookViews.wang
    if ($LASTEXITCODE) { throw 'GPU helper checks failed' }
    & $w build-bin scripts/BookViews.wang --backend native --no-plugins -o $tool
    if ($LASTEXITCODE) { throw 'GPU helper compilation failed' }
    $exe=if ($IsWindows) { 'vbuilder.exe' } else { 'vbuilder' }
    $env:CWANG=& ./scripts/wang-mode.ps1 -Profile Core -Requested $old
    Write-Host "ModelBook CWANG=$env:CWANG"
    $folder=New-Item -ItemType Directory -Path $Output
    ConvertTo-Json -InputObject $jobs -Depth 6 | Set-Content "$Output/models.json"
    for ($i=0; $i -lt $jobs.Count; $i++) {
        $j=$jobs[$i]
        $source=$j.scene
        if (!$source -or !$source.EndsWith('.vbuilder') -or $source.StartsWith('-') -or
            $j.look -cnotin 'cel','material' -or $j.type -cnotmatch '^[a-z0-9_-]+$' -or
            !$j.name -or !$j.brief -or $j.name.Length -gt 20 -or $j.brief.Length -gt 120) { throw "Invalid model entry $i" }
        Write-Host "[$($i+1)/$($jobs.Count)] $source"
        $slot="$Output/M$($i+1)"
        $before=(Get-FileHash -LiteralPath $source).Hash
        & $w run skills/skill-character-3d/scripts/orbit.wang -- $cli $source $slot $Views $j.look
        if ($LASTEXITCODE) { throw "GPU views failed for $source" }
        & $cli eval $source --scene --out "$slot/model.glb" --json > "$slot/geometry.json"
        if ($LASTEXITCODE -or $before -ne (Get-FileHash -LiteralPath $source).Hash) { throw "Geometry check failed or source changed for $source" }
        & $cli inspect "$slot/model.glb" --json > "$slot/readback.json"
        if ($LASTEXITCODE) { throw "GLB readback failed for $source" }
        $j | ConvertTo-Json -Depth 6 | Set-Content "$slot/settings.json"
        & "$tool/$exe" $slot
        if ($LASTEXITCODE) { throw "Assembly views failed for $source" }
        foreach ($frame in (Get-Content "$slot/orbit.json" -Raw | ConvertFrom-Json).views) {
            if ((Get-FileHash -LiteralPath $frame.out).Hash -ne $frame.sha256) { throw "View mismatch for $source" }
        }
    }
    & $w check scripts/ModelBook.wang
    if ($LASTEXITCODE) { throw 'Book checks failed' }
    & $w run scripts/ModelBook.wang -- $Output
    if ($LASTEXITCODE) { throw 'Book generation failed' }
    & ./scripts/print-model-book.ps1 -Folder $folder.FullName -Browser $Browser
} finally {
    $env:CWANG=$old
    Pop-Location
}
