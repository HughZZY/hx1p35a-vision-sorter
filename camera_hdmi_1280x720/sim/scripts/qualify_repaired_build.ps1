param([Parameter(Mandatory=$true)][string]$Directory)
$ErrorActionPreference='Stop'
$project=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $project 'td_project/validate_final_timing.ps1')
$repair=(Resolve-Path -LiteralPath $Directory).Path
$snapshot=Split-Path $repair -Parent
$timing=Get-FinalTimingValidation -ReportPath (Join-Path $repair 'final_timing.rpt')
$bit=Join-Path $repair 'camera_integrated.bit'
$timing | Add-Member -NotePropertyName BitstreamSHA256 -NotePropertyValue (Get-FileHash -LiteralPath $bit -Algorithm SHA256).Hash -Force
$timing | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $repair 'timing_qualification.json')
$evidence=@('source_sha256.json','gate.db','td_project/camera.sdc') | ForEach-Object {
 $taskPath=Join-Path $snapshot $_
 [pscustomobject]@{Path=$taskPath;SHA256=(Get-FileHash -LiteralPath $taskPath -Algorithm SHA256).Hash}
}
$evidence+=@('repair.cmds','camera_integrated.bit','camera_integrated.bmk','final_timing.rpt','routed.db') | ForEach-Object {
 $taskPath=Join-Path $repair $_
 [pscustomobject]@{Path=$taskPath;SHA256=(Get-FileHash -LiteralPath $taskPath -Algorithm SHA256).Hash}
}
[pscustomobject]@{SourceSnapshot=$snapshot;Repair=$repair;InputsAndOutputs=$evidence} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $repair 'repair_provenance.json')
$timing | Format-List Qualified,SetupWNSns,HoldWNSns,SetupTNSns,HoldTNSns,Issues
if(-not $timing.Qualified){throw 'Repaired build still fails final timing.'}
