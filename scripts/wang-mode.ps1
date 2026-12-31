#requires -Version 7.0
# CWANG selects a build mode. FFI alone does not imply 1. Wang 1.1.0 needs
# 1 for this application's dynamic Ptr.Call* and 0 for isolated Sys.Gui* probes.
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
