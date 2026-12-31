#requires -Version 7.0
# Choose a provider before invoking Wang. Never retry failed builds under a
# different ABI. A stock surface is an isolated target, even in an FFI build.
[CmdletBinding()]
param(
    [ValidateSet('Core','Application','Surface')][string]$Profile='Core',
    [string]$Requested=$env:CWANG,
    [string]$TestFile=''
)
if ($Requested -and $Requested -notin '0','1') { throw "CWANG must be 0 or 1. Received '$Requested'." }
if ($Profile -eq 'Surface' -or $TestFile -in 'stock_mask.test.wang','video_blend.test.wang') { return '0' }
if ($Requested) { return $Requested }
if ($Profile -eq 'Application') { return '1' }
return '0'
